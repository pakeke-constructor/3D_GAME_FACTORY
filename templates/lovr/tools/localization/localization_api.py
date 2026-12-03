"""
Project-agnostic LLM translation of game text.

Translation happens in two phases:
1. Keywords are translated first, as a glossary.
   Keywords are game terms that must use the same word everywhere, (e.g. "pulse").
2. Normal strings are translated with that glossary inside the system prompt,
   so every string uses the same word for each keyword.

Each project supplies its own system prompt describing the game.
The prompt must contain `{keywords}`; it is replaced by the glossary (or by a note while the glossary is being made).

`previous` is the last output for this language. Entries it already contains are reused, not re-translated.
This keeps API costs low, and stops LLM randomness from churning every translation on each run.
Keys are the source text, so changed source text gets a new key and is translated again.

Any OpenAI-compatible endpoint: `OPENAI_API_KEY`, optional `OPENAI_BASE_URL` (read by the openai client itself).
"""

import json
import re
from collections import Counter
from concurrent.futures import ThreadPoolExecutor

from openai import OpenAI

KEYWORDS_PLACEHOLDER = "{keywords}"

# Placeholders (`%{n}`, `%{v:.2f}`), richtext tags (`{wavy}`, `{c r=1}`, `{/c}`) and `{{` escapes must survive unchanged.
PROTECTED_PATTERN = re.compile(r"%\{[^}]*\}|\{\{|\{[^{}]*\}")

BATCH_SIZE = 30
MAX_ATTEMPTS = 3
PARALLEL_REQUESTS = 8


# locale code -> language name given to the translator.
# Skipped: small markets whose players read English well (e.g. Irish, Maltese),
# or also read a bigger language we do have (e.g. Catalan -> Spanish, Belarusian -> Russian).
DEFAULT_LANGUAGES = {
	"fr": "French",
	"it": "Italian",
	"de": "German",
	"es": "Spanish (Spain)",
	"es_419": "Latin American Spanish",
	"pt_PT": "European Portuguese (Portugal)",
	"pt_BR": "Brazilian Portuguese",
	"ru": "Russian",
	"uk": "Ukrainian",
	"pl": "Polish",
	"cs": "Czech",
	"sk": "Slovak",
	"hu": "Hungarian",
	"ro": "Romanian",
	"bg": "Bulgarian",
	"hr": "Croatian",
	"sr": "Serbian (Cyrillic script)",
	"el": "Greek",
	"da": "Danish",
	"nl": "Dutch",
	"fi": "Finnish",
	"nb": "Norwegian (Bokmål)",
	"sv": "Swedish",
	"tr": "Turkish",
	"id": "Indonesian",
	"ms": "Malay",
	"vi": "Vietnamese",
	"ja": "Japanese",
	"zh_CN": "Simplified Chinese",
	"zh_TW": "Traditional Chinese (Taiwan)",
	"ko": "Korean",
	"th": "Thai",
}




def localize(
	sys_prompt: str,
	keywords: dict[str, str],
	strings: dict[str, dict],
	language: str,
	model: str,
	previous: dict | None = None,
) -> dict:
	"""
	keywords: {keyword: description}
	strings: {key: {"text": str, "context": str}}  ("context" is optional)
	language: target language name, e.g. "Brazilian Portuguese".
	Returns {"keywords": {keyword: translation}, "strings": {key: translation}}.
	Strings that fail validation are left out, so the game falls back to the source text.
	"""
	assert KEYWORDS_PLACEHOLDER in sys_prompt, f"System prompt must contain {KEYWORDS_PLACEHOLDER}"
	previous = previous or {}
	client = _client()

	keyword_translations = _translate_keywords(client, sys_prompt, keywords, language, model, previous.get("keywords", {}))
	glossary = _glossary(keywords, keyword_translations)
	string_translations = _translate_strings(client, sys_prompt.replace(KEYWORDS_PLACEHOLDER, glossary), strings, language, model, previous.get("strings", {}))
	return {"keywords": keyword_translations, "strings": string_translations}


def suggest_keywords(sys_prompt: str, keywords: dict[str, str], strings: dict[str, dict], model: str) -> list[dict]:
	"""
	Asks the model which terms should become keywords. This is only advice: a human picks which ones to declare.
	keywords: already-declared {keyword: description}, so they aren't suggested again.
	Returns [{"keyword": str, "description": str, "used_in": [source text, ...]}].
	"""
	assert KEYWORDS_PLACEHOLDER in sys_prompt, f"System prompt must contain {KEYWORDS_PLACEHOLDER}"
	declared = "\n".join(f'- "{k}" ({d})' for k, d in keywords.items()) or "(None declared yet.)"
	user = (
		"Before translation, we declare keywords: game terms that must be translated with the same word every time.\n"
		"Suggest keywords from the strings below. Good keywords are:\n"
		"- Game terms that appear in several strings, where a translator could pick different words each time.\n"
		"- In-world labels that instructions refer to, since the label and the instruction must match.\n"
		"Do not suggest ordinary words that a translator would naturally translate consistently anyway.\n"
		"Do not suggest already-declared keywords.\n\n"
		'Respond with ONLY a JSON object: {"suggestions": [{"keyword": str, "description": str, "used_in": [source text, ...]}]}.\n'
		"`description` explains the term's meaning in the game, for translators.\n\n"
		+ json.dumps([{f: v for f, v in s.items() if v} for s in strings.values()], ensure_ascii=False, indent=1)
	)
	response = _client().chat.completions.create(model=model, messages=[
		{"role": "system", "content": sys_prompt.replace(KEYWORDS_PLACEHOLDER, declared)},
		{"role": "user", "content": user},
	])
	return _parse_json(response.choices[0].message.content)["suggestions"]


def _client() -> OpenAI:
	return OpenAI()


def _translate_keywords(client, sys_prompt, keywords, language, model, previous) -> dict[str, str]:
	known = {k: previous[k] for k in keywords if previous.get(k)}
	todo = {k: d for k, d in keywords.items() if k not in known}
	if not todo:
		return known

	note = _glossary(keywords, known) if known else "(No keywords have been translated yet. You are creating the glossary now.)"
	instructions = (
		f"Translate these game keywords into {language}.\n"
		"They form a glossary: every later translation in the game will use the exact word you choose for each keyword.\n"
		"Choose words that read naturally in UI text and instructions, and that can be inflected (verb forms, plurals) where needed.\n"
		"Two different keywords must never get the same translation.\n"
		"Each keyword has a description of what it means in the game. Translate the meaning, not just the word."
	)
	items = {k: {"text": k, "description": d} for k, d in todo.items()}
	translated = _translate_items(client, sys_prompt.replace(KEYWORDS_PLACEHOLDER, note), instructions, items, model)
	return {k: (known.get(k) or translated.get(k)) for k in keywords if known.get(k) or translated.get(k)}


def _translate_strings(client, sys_prompt, strings, language, model, previous) -> dict[str, str]:
	known = {k: previous[k] for k in strings if previous.get(k)}
	todo = [k for k in strings if k not in known]
	instructions = (
		f"Translate these game strings into {language}.\n"
		"Use the glossary's translation whenever a keyword appears, including inflected forms.\n"
		"Use each item's context to understand where and how the text is shown.\n"
		"Keep every `%{...}` placeholder and every `{...}` tag exactly as written. Move them only if the grammar requires it."
	)
	batches = [todo[i:i + BATCH_SIZE] for i in range(0, len(todo), BATCH_SIZE)]

	def run(batch: list[str]) -> dict[str, str]:
		return _translate_items(client, sys_prompt, instructions, {k: strings[k] for k in batch}, model)

	translated: dict[str, str] = {}
	with ThreadPoolExecutor(PARALLEL_REQUESTS) as pool:
		for i, result in enumerate(pool.map(run, batches)):
			translated.update(result)
			print(f"  [{language}] batch {i + 1}/{len(batches)}")

	return {k: (known.get(k) or translated.get(k)) for k in strings if known.get(k) or translated.get(k)}


def _translate_items(client, sys_prompt: str, instructions: str, items: dict[str, dict], model: str) -> dict[str, str]:
	"""Translates `items` ({key: {"text", ...}}). Retries only the items whose translations failed validation."""
	result: dict[str, str] = {}
	pending = dict(items)

	for _ in range(MAX_ATTEMPTS):
		if not pending:
			break

		# Short numeric IDs keep the response compact and avoid the model rewriting long keys.
		ids = {str(i + 1): key for i, key in enumerate(pending)}
		payload = {i: {f: v for f, v in pending[key].items() if v} for i, key in ids.items()}
		user = (
			f"{instructions}\n\n"
			"Respond with ONLY a JSON object mapping each id to its translated text. No commentary.\n\n"
			+ json.dumps(payload, ensure_ascii=False, indent=1)
		)

		try:
			response = client.chat.completions.create(model=model, messages=[
				{"role": "system", "content": sys_prompt},
				{"role": "user", "content": user},
			])
			answer = _parse_json(response.choices[0].message.content)
		except Exception as e:
			print(f"  request failed, retrying: {e}")
			continue

		for i, key in ids.items():
			translation = answer.get(i)
			if isinstance(translation, str) and translation.strip() and _protected_match(pending[key]["text"], translation):
				result[key] = translation
				del pending[key]

	for key in pending:
		print(f"  WARNING: gave up translating {key!r}")
	return result


def _parse_json(content: str) -> dict:
	start, end = content.find("{"), content.rfind("}")
	return json.loads(content[start:end + 1])


def _protected_match(source: str, translation: str) -> bool:
	return Counter(PROTECTED_PATTERN.findall(source)) == Counter(PROTECTED_PATTERN.findall(translation))


def _glossary(keywords: dict[str, str], translations: dict[str, str]) -> str:
	return "\n".join(f'- "{k}" -> "{translations[k]}"  ({keywords[k]})' for k in keywords if k in translations)
