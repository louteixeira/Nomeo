"""List the words most worth checking by hand in one learning language:
the nouns a camera is most likely to name, most frequent first.

    python3 tool/glossary/candidates.py <cache dir> <lang> <mirage names.json> <objects.txt> [n]

Where the words come from:
- every name Mirage produced in our scans (<mirage names.json>, {lang:
  {name: count}}): these are certain to be seen;
- the words Wiktionary's translation tables give for ~2,200 English object
  names, the union of the COCO, LVIS, Objects365 and Open Images classes
  (<objects.txt>, one per line): what detection datasets agree cameras see.
Mirage invents names freely, so its own vocabulary alone is too small (half
the photos covered only 30-45 % of the other half's names); the datasets add
the common objects it has not met yet. Mirage's own names come first, even those Wiktionary lacks,
then by how common the word is in the language (wordfreq's Zipf scale).
Prints word<TAB>source<TAB>zipf, n lines (default 1500).
"""
import json
import os
import sys

from wordfreq import zipf_frequency

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build import Tables, clean, load  # noqa: E402


def main():
    cache, lang, names_path, objects_path = sys.argv[1:5]
    n = int(sys.argv[5]) if len(sys.argv) > 5 else 1500
    data = load(cache, f"nouns-{lang}.json")
    nouns, forms = data["nouns"], data["forms"]

    def lemma(w):
        for v in (w, w[:1].upper() + w[1:], w.lower()):
            if v in nouns:
                return v
            if v in forms and forms[v] in nouns:
                return forms[v]
        return None

    picked = {}
    with open(names_path, encoding="utf-8") as f:
        for name in json.load(f).get(lang, {}):
            # Names Wiktionary lacks (lampa sufitowa, Toilettenpapierrolle)
            # are listed too: their checked row adds them to the glossary.
            picked.setdefault(lemma(name) or name, "mirage")
    tables = Tables(cache) if lang != "en" else None
    with open(objects_path, encoding="utf-8") as f:
        for en in (l.strip() for l in f):
            if not en:
                continue
            if lang == "en":
                w = lemma(en)
                if w:
                    picked.setdefault(w, "objects")
                continue
            for _, row in tables.by_en.get(en, []):
                for word, _ in row.get(lang, [])[:3]:
                    w = lemma(clean(word))
                    if w:
                        picked.setdefault(w, "objects")
    ranked = sorted(picked, key=lambda w: (picked[w] != "mirage",
                                           -zipf_frequency(w, lang)))
    for w in ranked[:n]:
        print(f"{w}\t{picked[w]}\t{zipf_frequency(w, lang):.2f}")


if __name__ == "__main__":
    main()
