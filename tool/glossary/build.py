"""Build the offline glossaries the word card reads: one gzipped TSV per
learning language, mapping each Wiktionary noun to one translation in every
main language.

    python3 tool/glossary/build.py <cache dir> [lang ...]

<cache dir> is what extract.py wrote. Writes assets/glossary/<lang>.tsv.gz
and, for checking, <cache dir>/report-<lang>.tsv (word, chosen sense,
translations).

How a word gets its translations:
1. Its sense: the first Wiktionary sense, unless overrides/<lang>.tsv names
   the English word of the right one (Boden -> floor, not ground).
2. Its English word: the first word of that sense's gloss or links whose
   English translation table lists the learning word back (the table for
   "floor, interior bottom of a building" lists Boden), so the English word
   and the table agree.
3. Every other main language: that table's word whose own entry means the
   English one (Tasse for cup, not Pokal), else its first.
4. Overrides fill or replace single cells; "-" clears one.

The data comes from Wiktionary via Kaikki and stays CC BY-SA 4.0.
"""
import collections
import gzip
import json
import os
import re
import sys

MAIN = ["en", "de", "fr", "es", "it", "nl", "pl"]
LEARN = ["de", "fr", "es", "it", "nl", "pl", "en"]
HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(HERE, "..", "..", "assets", "glossary")

ARTICLE = re.compile(r"^(a|an|the|any|some)\s+", re.I)
PAREN = re.compile(r"\s*[\(\[][^\)\]]*[\)\]]")
SYNONYM = re.compile(r"^(?:synonym|alternative (?:form|spelling)|"
                     r"(?:former|obsolete|dated) spelling|clipping|"
                     r"short (?:form|for)|abbreviation) of ([^,;:(]+)", re.I)


# A gloss that says its word is the female form: "baker (female)".
FEMALE = re.compile(r"\bfemale\b", re.I)

NORM_ARTICLE = re.compile(r"^(a|an|the|der|die|das|le|la|les|l'|o|a|os|as)\s+")


def norm(text):
    """How sense words and scan names are compared: lowercase, no leading
    article, single spaces. lib/glossary.dart's norm() is the same."""
    return " ".join(NORM_ARTICLE.sub("", (text or "").strip().lower()).split())


def sense_words(nouns, word):
    """Every English word [word]'s Wiktionary senses offer (Boden: ground,
    soil, sea bottom, floor, attic...), in order: what a second scan's name
    may agree with. Glosses only, synonyms followed, at most 8 senses."""
    out = []
    for gloss, _ in resolve(nouns, word)[:8]:
        if SYNONYM.match(gloss):
            continue
        for c in candidates(gloss, []):
            c = norm(c)
            if c and "|" not in c and "\t" not in c and c not in out:
                out.append(c)
    return out


def load(cache, name):
    with open(os.path.join(cache, name), encoding="utf-8") as f:
        return json.load(f)


def clean(word):
    # Wiktionary's markup sometimes leaks in ("bien-\u00eatre m|").
    w = PAREN.sub("", word).split("|")[0].strip()
    w = re.sub(r"\s+[mfn]$", "", w)
    return re.sub(r"\s+", " ", w)


def candidates(gloss, links):
    """English words a gloss offers, best first: its comma or semicolon
    separated chunks (short ones), then the words it links to."""
    out = []
    for chunk in re.split(r"[;,:]", PAREN.sub("", gloss)):
        c = ARTICLE.sub("", chunk.strip().rstrip("."))
        if c and len(c.split()) <= 3:
            out.append(c)
    out += [l for l in links if l and l[0].islower() or l.isupper()]
    return list(dict.fromkeys(out))


class Tables:
    """English translation tables: who lists what in which language."""

    def __init__(self, cache):
        self.by_en = collections.defaultdict(list)
        for en, sense, row in load(cache, "en-tr.json"):
            self.by_en[en].append((sense, row))
        # Per main language: word -> the English words its first two
        # senses give, to tell "Hund" (dog) from "R\u00fcde" (male dog).
        # Not a female form's: B\u00e4ckerin is "baker (female)" where B\u00e4cker,
        # listed first, is only "one who bakes".
        self.means = {}
        for m in MAIN:
            if m == "en":
                continue
            nouns = load(cache, f"nouns-{m}.json")["nouns"]
            self.means[m] = {
                w: {c.lower() for g, _ in ss[:2] if not FEMALE.search(g)
                    for c in candidates(g, [])}
                for w, ss in nouns.items()}

    def says(self, lang, word, en):
        """Whether [word]'s own Wiktionary entry translates it as [en]."""
        return en.lower() in self.means.get(lang, {}).get(word, ())

    def back(self, en, lang, word):
        """The table of [en] that lists [word] in [lang]."""
        return self.best(en, [h for h in self.by_en.get(en, [])
                              if any(clean(w) == word for w in h[1].get(lang, []))])

    def best(self, en, hits=None):
        """Of [en]'s tables (or [hits]), the one whose words mean plainly
        [en] in the most languages, then the fullest: for dog, "animal"
        (Hund) rather than "male canine" (R\u00fcde); for bowl, the
        container rather than the salad dish."""
        if hits is None:
            hits = self.by_en.get(en, [])

        def score(hit):
            row = hit[1]
            plain = sum(1 for m, ws in row.items()
                        if ws and self.says(m, clean(ws[0]), en))
            return plain, len(row)
        return max(hits, key=score, default=None)

    def pick(self, row, lang, en):
        """The table's word in [lang]: the first whose own entry means
        [en] (Tasse for cup, not Pokal); else the first."""
        words = [clean(w) for w in row.get(lang, []) if clean(w)]
        for w in words:
            if self.says(lang, w, en):
                return w
        return words[0] if words else ""


def read_overrides(lang):
    """overrides/<lang>.tsv: a header naming its columns (word, en, then any
    main languages, then note), one row per checked word."""
    path = os.path.join(HERE, "overrides", f"{lang}.tsv")
    if not os.path.exists(path):
        return {}
    out = {}
    with open(path, encoding="utf-8") as f:
        lines = [l.rstrip("\n") for l in f if l.strip() and not l.startswith("#")]
    head = lines[0].split("\t")
    for line in lines[1:]:
        cells = line.split("\t")
        row = dict(zip(head, cells))
        out[row["word"]] = {k: v.strip() for k, v in row.items()
                            if k in MAIN and k != lang and v.strip()}
        if row.get("note", "").strip():
            out[row["word"]]["note"] = row["note"].strip()
    return out


def resolve(nouns, word, seen=()):
    """The senses of [word], following "synonym of X" once or twice."""
    senses = nouns.get(word, [])
    if senses and len(seen) < 2:
        m = SYNONYM.match(senses[0][0])
        if m and len(senses) == 1:
            target = m.group(1).strip()
            if target in nouns and target not in seen:
                return resolve(nouns, target, seen + (word,))
    return senses


def entry(lang, word, nouns, tables, override):
    """[chosen sense, {main lang: word}] for one lemma, or None."""
    cols = [m for m in MAIN if m != lang]
    want = override.get("en")
    senses = resolve(nouns, word) if lang != "en" else nouns.get(word, [])
    gloss, en, row = "", "", None
    if lang == "en":
        en = word
        hit = (tables.back(want, "en", word) if want else None) or tables.best(word)
        if hit:
            gloss, row = hit
        elif senses:
            gloss = senses[0][0]
    elif want:
        en = want
        hit = tables.back(want, lang, word)
        if hit:
            gloss, row = hit
        else:
            gloss, row = want, (tables.best(want) or ("", None))[1]
    else:
        for g, links in senses[:6]:
            if SYNONYM.match(g):
                continue
            for c in candidates(g, links):
                hit = tables.back(c, lang, word)
                if hit:
                    gloss, en, row = g, c, hit[1]
                    break
            if row:
                break
        if not row:
            # No table lists the word back (miska: "basin, bowl"): go
            # through the first sense's English words, to the first that
            # has a table.
            for g, links in senses[:1]:
                cs = candidates(g, links)
                if not cs or SYNONYM.match(g):
                    continue
                gloss, en = g, cs[0]
                for c in cs:
                    hit = tables.best(c)
                    if hit:
                        en, row = c, hit[1]
                        break
    if not en:
        return None
    out = {}
    for m in cols:
        if m == "en":
            out[m] = en
        elif row:
            out[m] = tables.pick(row, m, en)
        else:
            out[m] = ""
    if override.get("note"):
        # The checker's words for the sense, for the report.
        gloss = re.sub(r"^FIX:\s*", "", override["note"])
    for m, v in override.items():
        if m in out:
            out[m] = "" if v == "-" else v
    if not any(out.values()):
        return None
    return gloss, out


def build(lang, cache, tables):
    data = load(cache, f"nouns-{lang}.json")
    nouns, forms = data["nouns"], data["forms"]
    overrides = read_overrides(lang)
    cols = [m for m in MAIN if m != lang]
    rows, report = {}, []
    for word in sorted(set(nouns) | set(overrides)):
        if "\t" in word or "\n" in word:
            continue
        e = entry(lang, word, nouns, tables, overrides.get(word, {}))
        if not e:
            continue
        gloss, out = e
        rows[word] = [out[m] for m in cols]
        checked = "\u2713" if word in overrides else ""
        report.append("\t".join([word, checked, PAREN.sub("", gloss)[:80].strip()]
                                + rows[word]))
    lines = ["#\t" + "\t".join(cols)]
    lines += ["\t".join([w] + r).rstrip("\t") for w, r in rows.items()]
    # Each word's other Wiktionary senses, for the second scan's referee:
    # "~Boden\tground|soil|sea bottom|attic" (its own English is in the row).
    if lang != "en":
        for w, r in rows.items():
            extra = [x for x in sense_words(nouns, w) if x != norm(r[0])]
            if extra:
                lines.append(f"~{w}\t" + "|".join(extra))
    # Plurals point at their lemma: "=Böden\tBoden".
    for f, lemma in sorted(forms.items()):
        if lemma in rows and f not in rows and "\t" not in f:
            lines.append(f"={f}\t{lemma}")
    os.makedirs(ASSETS, exist_ok=True)
    raw = ("\n".join(lines) + "\n").encode()
    path = os.path.join(ASSETS, f"{lang}.tsv.gz")
    with open(path, "wb") as f:
        # mtime=0: the same data gives the same bytes.
        f.write(gzip.compress(raw, 9, mtime=0))
    with open(os.path.join(cache, f"report-{lang}.tsv"), "w") as f:
        f.write("word\tchecked\tsense\t" + "\t".join(cols) + "\n" + "\n".join(report) + "\n")
    filled = {m: sum(1 for r in rows.values() if r[i]) for i, m in enumerate(cols)}
    print(lang, "entries", len(rows), "overrides", len(overrides),
          "bytes", os.path.getsize(path), "filled", filled, file=sys.stderr)


def main():
    cache = sys.argv[1]
    tables = Tables(cache)
    for lang in sys.argv[2:] or LEARN:
        build(lang, cache, tables)


if __name__ == "__main__":
    main()
