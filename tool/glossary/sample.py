"""A random sample of checked words per language, as markdown tables, for a
person to spot-check: word, chosen sense, and every translation.

    python3 tool/glossary/sample.py [n] [seed] [lang ...] > SPOTCHECK.md
"""
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
NAMES = {"de": "German", "fr": "French", "es": "Spanish", "it": "Italian",
         "nl": "Dutch", "pl": "Polish", "en": "English"}


def main():
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 50
    seed = int(sys.argv[2]) if len(sys.argv) > 2 else 2026
    langs = sys.argv[3:] or list(NAMES)
    print("# Glossary spot-check\n")
    print(f"{n} random checked words per learning language (seed {seed}), from "
          "`tool/glossary/overrides/`. Portuguese is European. Report a wrong "
          "cell by word and column.\n")
    for lang in langs:
        path = os.path.join(HERE, "overrides", f"{lang}.tsv")
        if not os.path.exists(path):
            continue
        with open(path, encoding="utf-8") as f:
            lines = [l.rstrip("\n").split("\t") for l in f if l.strip() and not l.startswith("#")]
        head, rows = lines[0], lines[1:]
        rows = [r for r in rows if "gibberish" not in r[-1]]
        pick = sorted(random.Random(seed).sample(rows, min(n, len(rows))), key=lambda r: r[0].lower())
        cols = head[1:-1]
        print(f"## {NAMES[lang]} ({len(rows)} checked)\n")
        print("| word | sense | " + " | ".join(cols) + " |")
        print("|---|---|" + "---|" * len(cols))
        for r in pick:
            row = dict(zip(head, r))
            sense = row.get("note", "").removeprefix("FIX:").strip()
            cells = [row.get(c, "") or "" for c in cols]
            if lang == "en":
                cells[0] = cells[0] or r[0]
            print(f"| **{r[0]}** | {sense} | " + " | ".join(c if c != "-" else "(EN)" for c in cells) + " |")
        print()


if __name__ == "__main__":
    main()
