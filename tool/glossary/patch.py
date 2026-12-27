"""Apply overrides/<lang>.tsv to the built glossaries in place, without
Wiktionary's dumps: for fixing single rows (README.md, "Overrides").

    dart run tool/fetch_binaries.dart
    python3 tool/glossary/patch.py [lang ...]

Only rows in the overrides change, so nothing else moves with a newer
Wiktionary. A cell the overrides leave empty keeps what the file has.
"""
import gzip
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build import ASSETS, LEARN, norm, read_overrides  # noqa: E402


def patch(lang):
    path = os.path.join(ASSETS, f"{lang}.tsv.gz")
    with open(path, "rb") as f:
        lines = gzip.decompress(f.read()).decode().splitlines()
    cols = lines[0].split("\t")[1:]
    rows, senses, forms = {}, [], []
    for line in lines[1:]:
        key, _, value = line.partition("\t")
        if key.startswith("~"):
            senses.append((key[1:], value.split("|")))
        elif key.startswith("="):
            forms.append((key[1:], value))
        else:
            rows[key] = (value.split("\t") + [""] * len(cols))[:len(cols)]
    changed = 0
    for word, override in read_overrides(lang).items():
        old = rows.get(word, [""] * len(cols))
        new = ["" if override.get(c) == "-" else override.get(c) or v for c, v in zip(cols, old)]
        if new != old:
            rows[word] = new
            changed += 1
    out = [lines[0]]
    out += ["\t".join([w] + rows[w]).rstrip("\t") for w in sorted(rows)]
    for word, words in senses:
        # As build.py: a word's own English is in its row.
        extra = [x for x in words if x != norm(rows[word][0])]
        if extra:
            out.append(f"~{word}\t" + "|".join(extra))
    out += [f"={f}\t{w}" for f, w in forms if f not in rows]
    with open(path, "wb") as f:
        f.write(gzip.compress(("\n".join(out) + "\n").encode(), 9, mtime=0))
    print(lang, changed, "rows changed", file=sys.stderr)


if __name__ == "__main__":
    for code in sys.argv[1:] or LEARN:
        patch(code)
