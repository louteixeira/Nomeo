"""Stream the Kaikki (English Wiktionary) dumps once and keep only what the
glossary needs, as small JSON files in a cache directory.

    python3 tool/glossary/extract.py <kaikki dir> <cache dir> [Lang ...]

<kaikki dir> holds kaikki.org-dictionary-<Lang>.jsonl files downloaded from
https://kaikki.org/dictionary/<Lang>/ (several GB; keep them outside the
repo). Writes, per language code:

- nouns-<code>.json: {lemma: [[gloss, [English link targets]], ...]} in
  Wiktionary's sense order, plus {"forms": {inflected form: lemma}} for
  plurals (and, for English, the senses' own translation tables).
- en-tr.json (from English): every English noun sense with a translation
  table: [[english word, gloss, {code: [[word, region]]}], ...].
- nouns-pt.json too, though Portuguese is never learned: it tells
  which word of a translation table really means the English one.
- pt-regions.json (from Portuguese): spellings Wiktionary marks Brazilian
  or European, to prefer Portugal's forms.
"""
import json
import os
import re
import sys

CODES = {"English": "en", "German": "de", "French": "fr", "Spanish": "es",
         "Italian": "it", "Dutch": "nl", "Polish": "pl", "Portuguese": "pt"}
MAIN = {"pt", "en", "de", "fr", "es", "it", "nl", "pl"}


def entries(path):
    """Noun entries of a Kaikki JSONL file."""
    with open(path, encoding="utf-8") as f:
        for line in f:
            if not line.startswith('{"pos": "noun"'):
                continue
            d = json.loads(line)
            if d.get("pos") == "noun":
                yield d


def region(tags):
    if "Portugal" in tags or "European" in tags:
        return "PT"
    if any(t.startswith("Brazil") or t.endswith("Brazil") for t in tags):
        return "BR"
    return ""


def gloss(sense):
    gs = sense.get("glosses") or []
    return gs[0] if gs else ""


def is_form(sense):
    tags = sense.get("tags", [])
    return "form-of" in tags or "alt-of" in tags


def tables(word, translations, out):
    """Appends one row per translation table (Wiktionary's sense heading,
    like "item of furniture") with the words in our main languages."""
    by = {}
    for t in translations:
        c = t.get("code") or t.get("lang_code")
        if c in MAIN and t.get("word"):
            row = by.setdefault(t.get("sense") or "", {})
            row.setdefault(c, []).append([t["word"], region(t.get("tags", []))])
    for sense, row in by.items():
        out.append([word, sense, row])


def extract_lang(path, code, cache):
    nouns, forms, tr = {}, {}, []
    for d in entries(path):
        w = d["word"]
        senses = nouns.setdefault(w, [])
        for s in d.get("senses", []):
            if is_form(s):
                # "plural of Boden": the form points at its lemma.
                if "plural" in s.get("tags", []):
                    for f in s.get("form_of", []):
                        forms.setdefault(w, f["word"])
                continue
            g = gloss(s)
            if not g:
                continue
            links = [l[0] for l in s.get("links", []) if l]
            senses.append([g, links])
            if code == "en":
                tables(w, s.get("translations", []), tr)
        if code == "en":
            # Tables Kaikki could not attach to one sense.
            tables(w, d.get("translations", []), tr)
        if not senses:
            del nouns[w]
        for f in d.get("forms", []):
            t = f.get("form")
            tags = f.get("tags", [])
            if (t and t != w and "plural" in tags and "genitive" not in tags
                    and "dative" not in tags and "instrumental" not in tags
                    and "locative" not in tags):
                forms.setdefault(t, w)
    out = {"nouns": nouns, "forms": forms}
    with open(os.path.join(cache, f"nouns-{code}.json"), "w") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
    if code == "en":
        with open(os.path.join(cache, "en-tr.json"), "w") as f:
            json.dump(tr, f, ensure_ascii=False, separators=(",", ":"))
    print(code, "nouns", len(nouns), "forms", len(forms),
          "tr senses", len(tr), file=sys.stderr)


def extract_pt(path, cache):
    """Spellings Wiktionary marks as Brazilian or European Portuguese."""
    br, pt = set(), set()
    for d in entries(path):
        heads = " ".join(h.get("expansion", "") for h in d.get("head_templates", []))
        m = re.search(r"\(([^)]*Portuguese spelling[^)]*)\)", heads)
        if m:
            note = m.group(1)
            if note.startswith(("Brazilian", "chiefly Brazilian")) and "European Portuguese spelling" not in note:
                br.add(d["word"])
            elif note.startswith(("European", "only European", "chiefly European")) and "Brazilian Portuguese spelling" not in note:
                pt.add(d["word"])
        cats = {c["name"] for s in d.get("senses", []) for c in s.get("categories", [])}
        for s in d.get("senses", []):
            # "European Portuguese standard form of caminhão"
            g = gloss(s)
            if g.startswith("European Portuguese"):
                pt.add(d["word"])
                for f in s.get("form_of", []) + s.get("alt_of", []):
                    br.add(f["word"])
            elif g.startswith("Brazilian Portuguese"):
                br.add(d["word"])
                for f in s.get("form_of", []) + s.get("alt_of", []):
                    pt.add(f["word"])
        for f in d.get("forms", []):
            # caminhão lists camião as its Portugal alternative.
            if "alternative" in f.get("tags", []) and "Portugal" in f["tags"]:
                pt.add(f["form"])
                br.add(d["word"])
        senses = [s for s in d.get("senses", []) if not is_form(s)]
        if senses and all("Brazil" in s.get("tags", []) for s in senses):
            br.add(d["word"])
        elif senses and all("Portugal" in s.get("tags", []) for s in senses):
            pt.add(d["word"])
        elif "Brazilian Portuguese" in cats and "European Portuguese" not in cats and len(senses) == 1:
            br.add(d["word"])
    with open(os.path.join(cache, "pt-regions.json"), "w") as f:
        json.dump({"BR": sorted(br - pt), "PT": sorted(pt - br)}, f, ensure_ascii=False)
    print("pt BR", len(br - pt), "PT", len(pt - br), file=sys.stderr)


def main():
    src, cache = sys.argv[1], sys.argv[2]
    langs = sys.argv[3:] or list(CODES)
    os.makedirs(cache, exist_ok=True)
    for lang in langs:
        path = os.path.join(src, f"kaikki.org-dictionary-{lang}.jsonl")
        if not os.path.exists(path):
            path = os.path.join(src, f"kaikki-{lang}.jsonl")
        if CODES[lang] == "pt":
            extract_pt(path, cache)
        extract_lang(path, CODES[lang], cache)


if __name__ == "__main__":
    main()
