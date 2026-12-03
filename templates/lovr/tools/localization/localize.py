"""
Translates the game's text with an LLM.

1. Extract text:  lovr . --loc-dump         (writes localization/strings.json)
2. Translate:     python tools/localization/localize.py [locale ...] [--fresh]

Writes `localization/<locale>.json` for each locale (all of LANGUAGES by default).
Entries already translated there are reused: cheap, and no LLM churn on every run. Changed source text = new key.
`--fresh` re-translates everything (use it after adding a keyword that existing strings use).
Keywords are translated first, as a glossary; the strings are then translated with that glossary in the system prompt,
so every string uses the same word for each keyword. Strings that fail validation are left out (game shows English).

The game's translator prompt is `localization/prompt.md` (`{keywords}` is replaced by the glossary).
Env: OPENAI_API_KEY, LOC_MODEL, optional OPENAI_BASE_URL (any OpenAI-compatible endpoint).
"""

import argparse
import json
import os
import re
import urllib.request
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

LOC = Path(__file__).resolve().parents[2] / "localization"
# Placeholders (`%{n}`, `%{v:.2f}`), rich-text tags (`{wavy}`, `{c r=1}`, `{/c}`) and `{{` `}}` must survive unchanged.
PROTECTED = re.compile(r"%\{[^}]*\}|\{\{|\}\}|\{[^{}]*\}")
BATCH_SIZE, MAX_ATTEMPTS, PARALLEL_REQUESTS = 30, 3, 8

# locale code -> language name given to the translator.
# Skipped: small markets whose players read English well (e.g. Irish, Maltese),
# or also read a bigger language we do have (e.g. Catalan -> Spanish, Belarusian -> Russian).
LANGUAGES = {
	"fr": "French", "it": "Italian", "de": "German", "es": "Spanish (Spain)", "es_419": "Latin American Spanish",
	"pt_PT": "European Portuguese (Portugal)", "pt_BR": "Brazilian Portuguese", "ru": "Russian", "uk": "Ukrainian",
	"pl": "Polish", "cs": "Czech", "sk": "Slovak", "hu": "Hungarian", "ro": "Romanian", "bg": "Bulgarian",
	"hr": "Croatian", "sr": "Serbian (Cyrillic script)", "el": "Greek", "da": "Danish", "nl": "Dutch", "fi": "Finnish",
	"nb": "Norwegian (Bokmål)", "sv": "Swedish", "tr": "Turkish", "id": "Indonesian", "ms": "Malay", "vi": "Vietnamese",
	"ja": "Japanese", "zh_CN": "Simplified Chinese", "zh_TW": "Traditional Chinese (Taiwan)", "ko": "Korean", "th": "Thai",
}


def ask(system: str, user: str) -> dict:
	url = os.environ.get("OPENAI_BASE_URL", "https://api.openai.com/v1").rstrip("/") + "/chat/completions"
	body = {"model": os.environ["LOC_MODEL"], "messages": [{"role": "system", "content": system}, {"role": "user", "content": user}]}
	headers = {"Authorization": "Bearer " + os.environ["OPENAI_API_KEY"], "Content-Type": "application/json"}
	with urllib.request.urlopen(urllib.request.Request(url, json.dumps(body).encode(), headers), timeout=600) as r:
		content = json.load(r)["choices"][0]["message"]["content"]
	return json.loads(content[content.find("{"):content.rfind("}") + 1])


def translate(system: str, instructions: str, items: dict[str, dict], previous: dict[str, str]) -> dict[str, str]:
	"""items: {key: {"text": ..., "context" or "description": ...}}. Returns {key: translation}, reusing `previous`."""
	done = {k: previous[k] for k in items if previous.get(k)}
	todo = [k for k in items if k not in done]

	def run(batch: list[str]) -> dict[str, str]:
		result: dict[str, str] = {}
		for _ in range(MAX_ATTEMPTS):  # retries only the items that failed
			pending = [k for k in batch if k not in result]
			if not pending:
				break
			# Short numeric ids keep the answer compact and stop the model rewriting long keys.
			payload = {str(i): {f: v for f, v in items[k].items() if v} for i, k in enumerate(pending)}
			try:
				answer = ask(system, f"{instructions}\n\nRespond with ONLY a JSON object mapping each id to its translated text. "
					"No commentary.\n\n" + json.dumps(payload, ensure_ascii=False, indent=1))
			except Exception as e:
				print(f"  request failed, retrying: {e}")
				continue
			for i, k in enumerate(pending):
				t = answer.get(str(i))
				if isinstance(t, str) and t.strip() and Counter(PROTECTED.findall(items[k]["text"])) == Counter(PROTECTED.findall(t)):
					result[k] = t
		for k in batch:
			if k not in result:
				print(f"  WARNING: gave up translating {k!r}")
		return result

	with ThreadPoolExecutor(PARALLEL_REQUESTS) as pool:
		for result in pool.map(run, [todo[i:i + BATCH_SIZE] for i in range(0, len(todo), BATCH_SIZE)]):
			done.update(result)
	return done


def glossary(keywords: dict[str, str], translations: dict[str, str]) -> str:
	return "\n".join(f'- "{k}" -> "{translations[k]}"  ({d})' for k, d in keywords.items() if k in translations)


def main() -> None:
	parser = argparse.ArgumentParser()
	parser.add_argument("locales", nargs="*", default=list(LANGUAGES))
	parser.add_argument("--fresh", action="store_true", help="Ignore existing translations.")
	args = parser.parse_args()

	prompt = (LOC / "prompt.md").read_text(encoding="utf-8").strip()
	assert "{keywords}" in prompt, "localization/prompt.md must contain {keywords}"
	data = json.loads((LOC / "strings.json").read_text(encoding="utf-8"))
	keywords, strings = data["keywords"], data["strings"]

	for locale in args.locales:
		language, output = LANGUAGES[locale], LOC / f"{locale}.json"
		previous = {} if args.fresh or not output.exists() else json.loads(output.read_text(encoding="utf-8"))
		print(f"Translating {locale} ({language})...")

		known = glossary(keywords, previous.get("keywords", {})) or "(None yet: you are creating the glossary now.)"
		keyword_tr = translate(prompt.replace("{keywords}", known),
			f"Translate these game keywords into {language}.\n"
			"They form a glossary: every later translation in the game will use the exact word you choose for each keyword.\n"
			"Choose words that read naturally in UI text and instructions, and that can be inflected where needed.\n"
			"Two different keywords must never get the same translation.\n"
			"Each keyword has a description of what it means in the game. Translate the meaning, not just the word.",
			{k: {"text": k, "description": d} for k, d in keywords.items()}, previous.get("keywords", {}))
		string_tr = translate(prompt.replace("{keywords}", glossary(keywords, keyword_tr)),
			f"Translate these game strings into {language}.\n"
			"Use the glossary's translation whenever a keyword appears, including inflected forms.\n"
			"Use each item's context to understand where and how the text is shown.\n"
			"Keep every `%{...}` placeholder and every `{...}` tag exactly as written. Move them only if the grammar requires it.",
			strings, previous.get("strings", {}))

		result = {"keywords": keyword_tr, "strings": string_tr}
		output.write_text(json.dumps(result, ensure_ascii=False, indent="\t", sort_keys=True) + "\n", encoding="utf-8")
		print(f"Wrote {len(keyword_tr)} keywords and {len(string_tr)} strings to {output}")


if __name__ == "__main__":
	main()
