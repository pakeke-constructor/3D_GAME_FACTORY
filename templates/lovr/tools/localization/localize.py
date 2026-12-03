"""
Translates the game's text with an LLM.

1. Extract text:  lovr . --loc-dump         (writes localization/strings.json)
2. Translate:     python tools/localization/localize.py [locale ...] [--fresh]

Writes `localization/<locale>.json` for each locale (all of DEFAULT_LANGUAGES by default).
Existing translations are reused; `--fresh` re-translates everything (use it after adding a keyword that existing strings use).
`--suggest-keywords` prints terms the model thinks should be keywords, without translating. Declare the ones you agree with.

The game's translator prompt is `localization/prompt.md` (must contain `{keywords}`).
Env: OPENAI_API_KEY, LOC_MODEL, optional OPENAI_BASE_URL (any OpenAI-compatible endpoint).
"""

import argparse
import json
import os
from pathlib import Path

from localization_api import localize, suggest_keywords, DEFAULT_LANGUAGES

LOC = Path(__file__).resolve().parents[2] / "localization"


def main() -> None:
	parser = argparse.ArgumentParser()
	parser.add_argument("locales", nargs="*", default=list(DEFAULT_LANGUAGES))
	parser.add_argument("--fresh", action="store_true", help="Ignore existing translations.")
	parser.add_argument("--suggest-keywords", action="store_true", help="Print suggested keywords instead of translating.")
	args = parser.parse_args()

	prompt = (LOC / "prompt.md").read_text(encoding="utf-8").strip()
	model = os.environ["LOC_MODEL"]
	data = json.loads((LOC / "strings.json").read_text(encoding="utf-8"))
	keywords, strings = data["keywords"], data["strings"]

	if args.suggest_keywords:
		for s in suggest_keywords(prompt, keywords, strings, model):
			print(f'loc.keyword("{s["keyword"]}", "{s["description"]}")')
			for text in s["used_in"]:
				print(f"\t{text!r}")
		return

	for locale in args.locales:
		output = LOC / f"{locale}.json"
		previous = None if args.fresh or not output.exists() else json.loads(output.read_text(encoding="utf-8"))
		print(f"Translating {locale} ({DEFAULT_LANGUAGES[locale]})...")
		result = localize(prompt, keywords, strings, DEFAULT_LANGUAGES[locale], model, previous)
		output.write_text(json.dumps(result, ensure_ascii=False, indent="\t", sort_keys=True) + "\n", encoding="utf-8")
		print(f"Wrote {len(result['keywords'])} keywords and {len(result['strings'])} strings to {output}")


if __name__ == "__main__":
	main()
