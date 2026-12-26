"""Merge checked batches into overrides/<lang>.tsv.

    python3 tool/glossary/merge_checked.py <lang> <out-NN.tsv> ...

Each batch file has the header `word en pt fr es it nl pl de note`, one
checked row per word. A cell the checker left empty becomes "-" (cleared):
they found no good word, so the card shows the English with its EN tag
rather than the generated guess. Rows already in the overrides file are
replaced; the file stays sorted by word.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
MAIN = ["en", "pt", "de", "fr", "es", "it", "nl", "pl"]


def main():
    lang, paths = sys.argv[1], sys.argv[2:]
    cols = [m for m in MAIN if m != lang]
    head = ["word"] + cols + ["note"]
    path = os.path.join(HERE, "overrides", f"{lang}.tsv")
    rows = {}
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            lines = [l.rstrip("\n").split("\t") for l in f if l.strip() and not l.startswith("#")]
        for cells in lines[1:]:
            rows[cells[0]] = cells
    for p in paths:
        with open(p, encoding="utf-8") as f:
            lines = [l.rstrip("\n").split("\t") for l in f if l.strip()]
        names = lines[0]
        for cells in lines[1:]:
            row = dict(zip(names, cells))
            word = row.get("word", "").strip()
            if not word:
                continue
            out = [word]
            for c in cols:
                v = row.get(c, "").strip()
                out.append(v or ("-" if c != "en" else ""))
            out.append(row.get("note", "").strip())
            rows[word] = out
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write("# Checked translations (see README.md). Empty cell: keep the\n"
                "# generated one; \"-\": no good word, show the English.\n")
        f.write("\t".join(head) + "\n")
        for word in sorted(rows, key=str.lower):
            f.write("\t".join(rows[word]) + "\n")
    print(lang, len(rows), "rows", file=sys.stderr)


if __name__ == "__main__":
    main()
