"""How many of Mirage's real names each glossary translates, per language
pair, and how many come back only as English (the "EN" stand-in).

    python3 tool/glossary/coverage.py [mirage names.json] [assets dir]

Defaults: tool/glossary/data/mirage_names.json (every name Mirage gave for
23 COCO photos in all 7 languages) and assets/glossary/. Uses the same rules
as lib/glossary.dart: the exact word, its case variants, its plural's word,
and else the head: a phrase's head words, a German or Dutch compound's
longest known ending.
Prints a markdown table per language pair: exact word in the main
language / with the head fallback ("≈") / anything, the EN stand-in included.
"""
import gzip
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
MAIN = ["pt", "en", "de", "fr", "es", "it", "nl", "pl"]
LEARN = ["de", "fr", "es", "it", "nl", "pl", "en"]


def read(path):
    lines = gzip.decompress(open(path, "rb").read()).decode().splitlines()
    cols = lines[0].split("\t")[1:]
    rows, forms = {}, {}
    for line in lines[1:]:
        k, _, v = line.partition("\t")
        if k.startswith("="):
            forms[k[1:]] = v
        else:
            rows[k] = v.split("\t")
    return cols, rows, forms


def cells(rows, forms, w):
    for v in (w, w[:1].upper() + w[1:], w.lower()):
        r = rows.get(v) or rows.get(forms.get(v, ""))
        if r:
            return r
    return None


def head(lang, rows, forms, w):
    words = w.split(" ")
    if len(words) > 1:
        last = lang in ("de", "nl", "en")
        for from_end in [last] + ([not last] if lang == "pl" else []):
            for n in range(len(words) - 1, 0, -1):
                part = words[len(words) - n:] if from_end else words[:n]
                r = cells(rows, forms, " ".join(part))
                if r:
                    return r
        return head(lang, rows, forms, words[-1]) if lang in ("de", "nl") else None
    if lang in ("de", "nl"):
        for i in range(2, len(w) - 2):
            t = w[i:]
            r = cells(rows, forms, t[:1].upper() + t[1:])
            if r:
                return r
    return None


def translate(lang, table, word, into, partial=True):
    cols, rows, forms = table
    w = " ".join(word.split())
    r = cells(rows, forms, w)
    if r is None and partial:
        r = head(lang, rows, forms, w)
    if r is None:
        return None
    get = dict(zip(cols, r)).get
    if get(into):
        return "main"
    if into != "en" and get("en"):
        return "en"
    return None


def main():
    names = json.load(open(sys.argv[1] if len(sys.argv) > 1 else
                           os.path.join(HERE, "data", "mirage_names.json")))
    assets = sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, "..", "..", "assets", "glossary")
    print("| learning | names | " + " | ".join(MAIN) + " |")
    print("|---|---|" + "---|" * len(MAIN))
    for lang in LEARN:
        table = read(os.path.join(assets, f"{lang}.tsv.gz"))
        words = list(names[lang])
        cells_ = []
        for into in MAIN:
            if into == lang:
                cells_.append("–")
                continue
            exact = sum(translate(lang, table, w, into, partial=False) == "main"
                        for w in words)
            got = [translate(lang, table, w, into) for w in words]
            main_ = sum(g == "main" for g in got)
            any_ = sum(g is not None for g in got)
            n = len(words)
            cells_.append(f"{exact / n:.0%} / {main_ / n:.0%} / {any_ / n:.0%}")
        print(f"| {lang} | {len(words)} | " + " | ".join(cells_) + " |")


if __name__ == "__main__":
    main()
