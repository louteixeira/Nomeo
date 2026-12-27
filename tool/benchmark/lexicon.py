"""The raw glossary lookup and the Wiktionary senses of a word, for the
benchmark's own experiments: a steered scan's keywords and which words are
ambiguous. What the card shows comes from the app's code (rules.dart).

`Glossary.lookup` is looser than the app's: a plural gives its singular's
translation (Böden -> floor), and an unknown name its head's (a phrase's head
noun, a compound's ending).

`Senses` reads the glossary cache tool/glossary/extract.py writes and gives
each learning word's English sense words (Boden -> ground, soil, sea bottom,
floor, attic ...): what a second scan may agree with, and what a steered scan
is fed as keywords.
"""
import gzip
import json
import os
import re
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "glossary"))
from build import SYNONYM, candidates, norm, resolve  # noqa: E402

COMPOUNDING = {"de", "nl"}
HEAD_LAST = {"de", "nl", "en"}
LEVELS = ["exact", "base", "en", "lookup"]  # the app's, lib/glossary.dart


class Glossary:
    def __init__(self, lang, path):
        self.lang = lang
        lines = gzip.decompress(open(path, "rb").read()).decode().splitlines()
        self.columns = lines[0].split("\t")[1:]
        self.rows, self.forms = {}, {}
        for line in lines[1:]:
            k, _, v = line.partition("\t")
            if not k:
                continue
            if k.startswith("="):
                self.forms[k[1:]] = v
            elif k.startswith("~"):
                continue  # sense words: the app's referee; Senses reads them from the cache
            else:
                self.rows[k] = v

    def _cells(self, w):
        """(cells, via plural) for [w], as lib/glossary.dart's _cells."""
        for v in dict.fromkeys([w, w[:1].upper() + w[1:], w.lower()]):
            if v in self.rows:
                return self.rows[v].split("\t"), False
            lemma = self.forms.get(v)
            if lemma in self.rows:
                return self.rows[lemma].split("\t"), True
        return None

    def _head(self, w):
        words = w.split(" ")
        if len(words) > 1:
            last = self.lang in HEAD_LAST
            for from_end in [last] + ([not last] if self.lang == "pl" else []):
                for n in range(len(words) - 1, 0, -1):
                    part = words[len(words) - n:] if from_end else words[:n]
                    hit = self._cells(" ".join(part))
                    if hit:
                        return hit[0]
            return self._head(words[-1]) if self.lang in COMPOUNDING else None
        if self.lang in COMPOUNDING:
            for i in range(2, len(w) - 2):
                t = w[i:]
                hit = self._cells(t[:1].upper() + t[1:])
                if hit:
                    return hit[0]
        return None

    def lookup(self, word, into):
        """(text or None, level)."""
        w = " ".join(word.split())
        if not w:
            return None, "lookup"
        hit = self._cells(w)
        if hit:
            cells, level = hit[0], "base" if hit[1] else "exact"
        else:
            cells, level = self._head(w), "head"
        if cells is None:
            return None, "lookup"
        get = dict(zip(self.columns, cells)).get
        if get(into):
            return get(into), level
        if into != "en" and get("en"):
            return get("en"), "en"
        return None, "lookup"

    def lemma(self, word):
        """The row key [word] resolves to without the head fallback."""
        w = " ".join(word.split())
        for v in dict.fromkeys([w, w[:1].upper() + w[1:], w.lower()]):
            if v in self.rows:
                return v
            if self.forms.get(v) in self.rows:
                return self.forms[v]
        return None


class Senses:
    """English sense words per learning-language word, from Wiktionary."""

    def __init__(self, cache, glossaries):
        self.cache, self.glossaries, self.nouns = cache, glossaries, {}

    def _nouns(self, lang):
        if lang not in self.nouns:
            with open(os.path.join(self.cache, f"nouns-{lang}.json"), encoding="utf-8") as f:
                self.nouns[lang] = json.load(f)["nouns"]
        return self.nouns[lang]

    def senses(self, lang, word):
        """[[English words of one sense], ...] in Wiktionary's order, gloss
        chunks only (no topic labels), synonyms followed."""
        if lang == "en":
            return [[norm(word)]]
        nouns = self._nouns(lang)
        g = self.glossaries[lang]
        key = g.lemma(word) or " ".join(word.split())
        out = []
        for gloss, _ in resolve(nouns, key)[:8]:
            if SYNONYM.match(gloss):
                continue
            words = [norm(c) for c in candidates(gloss, [])]
            if words and words not in out:
                out.append(words)
        return out

    def ambiguous(self, lang, word):
        """Several Wiktionary senses whose first words differ."""
        return len({s[0] for s in self.senses(lang, word)}) > 1

    def keywords(self, lang, word, into):
        """What to feed a steered scan in [into] for [word]: the first two
        words of each of its first four senses, plus the glossary's choice,
        in English or (for another main language) through the English
        glossary into [into]."""
        en = []
        if lang != "en":
            chosen, _ = self.glossaries[lang].lookup(word, "en")
            if chosen:
                en.append(norm(chosen))
        for s in self.senses(lang, word)[:4]:
            en += s[:2]
        en = [w for w in dict.fromkeys(en) if w and len(w.split()) <= 3]
        if into == "en":
            return en
        out = []
        if lang != into:
            mine, _ = self.glossaries[lang].lookup(word, into)
            if mine:
                out.append(mine)
        for w in en:
            t, level = self.glossaries["en"].lookup(w, into)
            if t and level in ("exact", "base"):
                out.append(t)
        return list(dict.fromkeys(out))
