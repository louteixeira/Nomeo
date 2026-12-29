"""Build the word lists the card checks a translation with, from Wiktionary as
it is: no chosen meanings, no corrections.

    python3 tool/glossary/build.py <dumps dir>

<dumps dir> holds kaikki.org-dictionary-<Language>.jsonl.gz (README.md).
Writes assets/glossary/<code>.tsv.gz for each language Mirage writes:

    Boden<TAB>ground|soil|floor|attic|#1k3|...    a noun and what it may mean
    =B\u00f6den<TAB>Boden                              a plural and its word

A meaning is an English word its definitions give (written as key() does), or
#n, a translation table that lists the noun: Wiktionary's own statement that
"floor" (the bottom of a room) is Boden, sol, pavimento... Two nouns mean the
same thing when they share one.

The data comes from Wiktionary via Kaikki.org and stays CC BY-SA 4.0.
"""
import collections
import gzip
import json
import os
import re
import sys

CODES = {"German": "de", "French": "fr", "Spanish": "es", "Italian": "it",
         "Dutch": "nl", "Polish": "pl", "English": "en"}
ASSETS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "glossary")

ARTICLE = re.compile(r"^(a|an|the|any|some)\s+")
PAREN = re.compile(r"\s*[\(\[][^\)\]]*[\)\]]")
SYNONYM = re.compile(r"^(?:synonym|alternative (?:form|spelling)|"
                     r"(?:former|obsolete|dated) spelling|clipping|"
                     r"short (?:form|for)|abbreviation) of ([^,;:(]+)", re.I)
# What splitting "a tablecloth, blanket, etc." leaves besides meanings.
NOISE = {"", "etc", "or", "and", "see", "of"}
# Cases whose plural isn't the one a name is written in.
OBLIQUE = {"genitive", "dative", "instrumental", "locative"}


def key(text):
    """How English words are compared: lowercase, no article, no spaces or
    hyphens (street light = streetlight). lib/glossary.dart's key() is the
    same."""
    return re.sub(r"[\s-]", "", ARTICLE.sub("", text.strip().lower()))


def clean(word):
    """A table's word without Wiktionary's markup ("bien-\u00eatre m|")."""
    word = re.sub(r"\s+[mfn]$", "", PAREN.sub("", word).split("|")[0].strip())
    return re.sub(r"\s+", " ", word)


def meanings(gloss):
    """The English words a definition gives: its short parts, between commas,
    semicolons and colons ("bench (seat); pew": bench, pew)."""
    parts = (p.strip().rstrip(".") for p in re.split(r"[;,:]", PAREN.sub("", gloss)))
    found = (key(p) for p in parts if len(ARTICLE.sub("", p.lower()).split()) <= 3)
    return [k for k in dict.fromkeys(found) if k not in NOISE]


def nouns(path):
    with gzip.open(path, "rt", encoding="utf-8") as f:
        for line in f:
            if line.startswith('{"pos": "noun"'):
                yield json.loads(line)


def read(entries):
    """({noun: [definition]}, {plural: noun}, {noun: [translation]})."""
    glosses, plurals, tables = {}, {}, collections.defaultdict(list)
    for d in entries:
        word = d["word"]
        for sense in d.get("senses", []):
            tags = sense.get("tags", [])
            if "form-of" in tags or "alt-of" in tags:
                if "plural" in tags:
                    for f in sense.get("form_of", []):
                        plurals.setdefault(word, f["word"])
                continue
            if sense.get("glosses"):
                glosses.setdefault(word, []).append(sense["glosses"][0])
            tables[word] += sense.get("translations", [])
        tables[word] += d.get("translations", [])
        for f in d.get("forms", []):
            tags = set(f.get("tags", []))
            if f.get("form") and f["form"] != word and "plural" in tags and not tags & OBLIQUE:
                plurals.setdefault(f["form"], word)
    return glosses, plurals, tables


def defined(glosses, word, seen=()):
    """[word]'s definitions, through "synonym of X" (at most twice)."""
    own = glosses.get(word, [])
    m = SYNONYM.match(own[0]) if len(own) == 1 and len(seen) < 2 else None
    target = m and m.group(1).strip()
    if target and target in glosses and target not in seen:
        return defined(glosses, target, seen + (word,))
    return own


def build(languages):
    """{code: lines} from {code: read()'s answer}."""
    means = {c: collections.defaultdict(dict) for c in languages}
    n = 0
    for word, translations in languages["en"][2].items():
        by_sense = collections.defaultdict(set)
        for t in translations:
            code = t.get("code") or t.get("lang_code")
            if code in means and code != "en" and clean(t.get("word") or ""):
                by_sense[t.get("sense") or ""].add((code, clean(t["word"])))
        for words in by_sense.values():
            n += 1
            for code, w in [("en", word), *sorted(words)]:
                means[code][w][f"#{n:x}"] = None
    out = {}
    for code, (glosses, plurals, _) in languages.items():
        mine = means[code]
        if code == "en":
            # An English word means itself; those in no table need no line.
            for word in mine:
                mine[word] = {key(word): None, **mine[word]}
        else:
            for word in glosses:
                found = [k for g in defined(glosses, word) if not SYNONYM.match(g) for k in meanings(g)]
                if found:
                    mine[word] = {**dict.fromkeys(found), **mine.get(word, {})}
        odd = re.compile(r"[\t\n]|^[=#]")
        out[code] = [f"{w}\t{'|'.join(mine[w])}" for w in sorted(mine) if not odd.search(w)]
        out[code] += [f"={p}\t{w}" for p, w in sorted(plurals.items())
                      if w in mine and p != w and not odd.search(p + w)]
    return out


def main():
    dumps = sys.argv[1]
    languages = {code: read(nouns(os.path.join(dumps, f"kaikki.org-dictionary-{name}.jsonl.gz")))
                 for name, code in CODES.items()}
    os.makedirs(ASSETS, exist_ok=True)
    for code, lines in build(languages).items():
        path = os.path.join(ASSETS, f"{code}.tsv.gz")
        with open(path, "wb") as f:
            # mtime=0: the same data gives the same bytes.
            f.write(gzip.compress(("\n".join(lines) + "\n").encode(), 9, mtime=0))
        print(code, len(lines), "lines", os.path.getsize(path), "bytes", file=sys.stderr)


if __name__ == "__main__":
    main()
