"""Benchmark: is a second Mirage scan in the main language worth it, next to
the glossary alone? See README.md.

    python3 tool/benchmark/bench.py --model assets/mirage.cact --work $WORK [step ...]

Steps (default: scan score):
  scan    every Mirage scan the pipelines need, cached under $WORK/cache/<model sha>/
  sheets  numbered photos and crops for labelling the reference set, in $WORK/sheets/
  todo    the objects reference.tsv has no label for, in $WORK/labels/todo-<model sha>-<photo set>.tsv
  score   results.json and RESULTS.md in $WORK/results/<model sha>-<photo set>/

$WORK holds img/ (the photos named in images.txt), glossary/ (the built
assets/glossary/*.tsv.gz) and glossary-cache/ (what tool/glossary/extract.py
writes). Needs Python 3.10+ with cactus-compute and Pillow.
"""
import argparse
import collections
import json
import os
import statistics
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lexicon  # noqa: E402
from scan import Scanner, best_match, iou  # noqa: E402

LEARN = ["de", "fr", "pl"]
# Main languages Mirage writes itself, so the second scan is in the main
# language and needs no glossary to read.
PAIRS = [("de", "en"), ("de", "fr"), ("fr", "en"), ("fr", "de"), ("pl", "en"), ("pl", "de")]
IOUS = [0.5, 0.7]
MATCH_IOU = 0.5  # what the pipelines use to pair boxes
CLUSTER_IOU = 0.85  # same physical object across the learning-language scans
REFERENCE = os.path.join(HERE, "reference.tsv")
PIPELINES = ["A", "B", "B-any", "C", "C-any", "D"]
DESCRIBE = {
    "A": "Glossary only (PR #12): exact → base → ≈ head → EN → Look up",
    "B": "Second scan in the main language, matched by box; its name only when it agrees with a sense, else A",
    "B-any": "Second scan; its name whenever a box matches, else A",
    "C": "Steered second scan (keywords = the photo's candidate senses); name when it agrees, else A",
    "C-any": "Steered second scan; its name whenever a box matches, else A",
    "D": "Tap-only: A, plus a steered scan (that word's senses) for ambiguous words; name when it agrees",
}


def fold(text):
    """Compare words without a simple plural ending (sneakers = sneaker,
    batatas = batata): the reference and the glossary often differ only in
    number, and the card shows the word Mirage gave, plural or not."""
    out = []
    for w in lexicon.norm(text).split():
        if len(w) > 3 and w.endswith("es") and w[:-2] + "e" != w[:-1]:
            w = w[:-1]
        if len(w) > 3 and w.endswith("s") and not w.endswith("ss"):
            w = w[:-1]
        out.append(w)
    return " ".join(out)


def images(work, listing):
    with open(os.path.join(HERE, listing)) as f:
        ids = [l.strip() for l in f if l.strip() and not l.startswith("#")]
    return [os.path.join(work, "img", i if "." in i else i + ".jpg") for i in ids]


class Bench:
    def __init__(self, args):
        self.work = os.path.abspath(os.path.expanduser(args.work))
        self.scanner = Scanner(os.path.abspath(args.model), self.work)
        self.set = os.path.splitext(args.photos)[0]
        self.images = images(self.work, args.photos)
        missing = [p for p in self.images if not os.path.exists(p)]
        if missing:
            sys.exit(f"{len(missing)} photos missing, e.g. {missing[0]}: see README.md")
        gdir = self.gdir = os.path.join(self.work, args.glossary)
        self.g = {l: lexicon.Glossary(l, os.path.join(gdir, f"{l}.tsv.gz"))
                  for l in ["de", "fr", "pl", "en"]}
        self.glossary_tag = os.path.basename(os.path.normpath(gdir))
        self.senses = lexicon.Senses(os.path.join(self.work, "glossary-cache"), self.g)

    def log(self, *a):
        print(*a, file=sys.stderr, flush=True)

    # --- scans -----------------------------------------------------------

    def plain(self, img, lang):
        return self.scanner.scan(img, lang)

    def photo_keywords(self, img, learn, into):
        """C's keywords: every candidate sense of every object in the photo."""
        kws = []
        for o in self.plain(img, learn)["objects"]:
            kws += self.senses.keywords(learn, o["name"], into)
        return sorted(dict.fromkeys(kws))

    def tap_keywords(self, learn, word, into):
        return sorted(self.senses.keywords(learn, word, into))

    def jobs(self):
        """Every scan, in the order the steps need them: plain, steered per
        photo, steered per tapped ambiguous word."""
        langs = sorted(set(LEARN) | {m for _, m in PAIRS})
        for img in self.images:
            for lang in langs:
                yield img, lang, None
        seconds = sorted(set(PAIRS))
        for img in self.images:
            for learn, into in seconds:
                yield img, into, self.photo_keywords(img, learn, into)
        for img in self.images:
            for learn, into in seconds:
                words = dict.fromkeys(o["name"] for o in self.plain(img, learn)["objects"])
                for w in words:
                    if self.senses.ambiguous(learn, w):
                        yield img, into, self.tap_keywords(learn, w, into)

    def scan_all(self):
        n = 0
        for img, lang, kws in self.jobs():
            fresh = self.scanner.cached(img, lang, kws) is None
            r = self.scanner.scan(img, lang, kws)
            n += 1
            if fresh:
                self.log(f"[{self.scanner.fresh}] {os.path.basename(img)} {lang}"
                         f"{' kw=' + str(len(kws)) if kws else ''}: {len(r['objects'])} objects, {r['ms']} ms")
        self.log(f"{n} scans, {self.scanner.fresh} new")

    # --- reference sheets -----------------------------------------------

    def clusters(self, img):
        """Physical objects of a photo: the learning-language scans' boxes,
        merged at IoU >= CLUSTER_IOU, at most one box per language each.
        [{"id", "bbox", "names": {lang: name}, "index": {lang: i}}]."""
        out = []
        for lang in LEARN:
            for i, o in enumerate(self.plain(img, lang)["objects"]):
                free = [{"bbox": c["bbox"], "c": c} for c in out if lang not in c["names"]]
                c, s = best_match(o["bbox"], free)
                if c and s >= CLUSTER_IOU:
                    c["c"]["names"][lang] = o["name"]
                    c["c"]["index"][lang] = i
                else:
                    out.append({"id": len(out) + 1, "bbox": o["bbox"],
                                "names": {lang: o["name"]}, "index": {lang: i}})
        return out

    def cluster_of(self, img, lang, i, cache={}):
        """The reference object id of [img]'s [i]th object in [lang]'s scan."""
        if img not in cache:
            cache[img] = {(l, j): c["id"] for c in self.clusters(img) for l, j in c["index"].items()}
        return cache[img].get((lang, i))

    def sheets(self):
        from PIL import Image, ImageDraw, ImageFont
        out = os.path.join(self.work, "sheets")
        os.makedirs(out, exist_ok=True)
        try:
            font = ImageFont.truetype("DejaVuSans-Bold.ttf", 22)
        except OSError:
            font = ImageFont.load_default()
        index = {}
        for img in self.images:
            stem = os.path.basename(img)[:-4]
            im = Image.open(img).convert("RGB")
            W, H = im.size
            cl = self.clusters(img)
            index[stem] = cl
            draw = ImageDraw.Draw(im)
            px = lambda b: (b[0] * W / 1000, b[1] * H / 1000, b[2] * W / 1000, b[3] * H / 1000)
            for c in cl:
                x0, y0, x1, y1 = px(c["bbox"])
                draw.rectangle((x0, y0, x1, y1), outline=(255, 0, 80), width=3)
                draw.rectangle((x0, y0, x0 + 34, y0 + 26), fill=(255, 0, 80))
                draw.text((x0 + 4, y0 + 1), str(c["id"]), fill="white", font=font)
            im.save(os.path.join(out, f"{stem}.png"))
            # One tile per object, padded, so small things are visible.
            src = Image.open(img).convert("RGB")
            tiles = []
            for c in cl:
                x0, y0, x1, y1 = px(c["bbox"])
                dx, dy = (x1 - x0) * 0.15, (y1 - y0) * 0.15
                t = src.crop((int(max(0, x0 - dx)), int(max(0, y0 - dy)),
                              int(min(W, x1 + dx)), int(min(H, y1 + dy))))
                t.thumbnail((240, 240))
                tile = Image.new("RGB", (250, 274), "white")
                tile.paste(t, (5, 29))
                ImageDraw.Draw(tile).text((6, 2), str(c["id"]), fill="black", font=font)
                tiles.append(tile)
            cols = 5
            rows = max(1, (len(tiles) + cols - 1) // cols)
            sheet = Image.new("RGB", (cols * 250, rows * 274), "white")
            for i, t in enumerate(tiles):
                sheet.paste(t, ((i % cols) * 250, (i // cols) * 274))
            sheet.save(os.path.join(out, f"{stem}-crops.png"))
        with open(os.path.join(out, "objects.json"), "w", encoding="utf-8") as f:
            json.dump(index, f, ensure_ascii=False, indent=1)
        self.log(f"sheets for {len(index)} photos, {sum(map(len, index.values()))} objects in {out}")

    # --- scoring --------------------------------------------------------

    def reference(self):
        """(photo, learning language, word) -> [{"bbox", "ok": y|vague|n,
        "pt"|"en"|"fr"|"de": {accepted translations}}], from reference.tsv."""
        ref = collections.defaultdict(list)
        if not os.path.exists(REFERENCE):
            return ref
        with open(REFERENCE, encoding="utf-8") as f:
            lines = [l.rstrip("\n") for l in f if l.strip() and not l.startswith("#")]
        head = lines[0].split("\t")
        for line in lines[1:]:
            r = dict(zip(head, line.split("\t")))
            ref[r["photo"], r["learn"], r["word"]].append({
                "bbox": [int(x) for x in r["bbox"].split(",")], "ok": r["ok"].strip(),
                **{m: {lexicon.norm(w) for w in r.get(m, "").split("|") if w.strip()}
                   for m in ["pt", "en", "fr", "de"]}})
        return ref

    def label(self, r, ref):
        """The reference row for a scanned object: same photo, language and
        word, its box at the same spot. Works across Mirage versions: a new
        model's rows that find none are counted "unlabelled" (see todo)."""
        lab, s = best_match(r["bbox"], ref.get((r["photo"], r["learn"], r["word"]), []))
        return lab if lab and s >= MATCH_IOU else None

    def todo(self):
        """Rows the reference lacks for this model, to label as in
        LABELLING.md and append to reference.tsv."""
        ref = self.reference()
        out = os.path.join(self.work, "labels", f"todo-{self.scanner.model_sha[:16]}-{self.set}.tsv")
        os.makedirs(os.path.dirname(out), exist_ok=True)
        n = 0
        with open(out, "w", encoding="utf-8") as f:
            f.write("photo\tobject\tbbox\tlearn\tword\tok\tpt\ten\tfr\tnote\tde\n")
            for img in self.images:
                stem = os.path.basename(img)[:-4]
                for c in self.clusters(img):
                    for l, w in c["names"].items():
                        o = self.plain(img, l)["objects"][c["index"][l]]
                        if not self.label({"photo": stem, "learn": l, "word": w, "bbox": o["bbox"]}, ref):
                            f.write(f"{stem}\t{c['id']}\t{','.join(map(str, o['bbox']))}\t{l}\t{w}\t\t\t\t\t\t\n")
                            n += 1
        self.log(f"{n} unlabelled rows in {out}")

    def agrees(self, learn, word, name, into):
        """Whether a second-scan name (in [into]) is one of [word]'s
        Wiktionary senses: the glossary is the referee. As referee() in
        lib/translation.dart: a name known only by its head is no agreement."""
        senses = self.senses.english(learn, word)
        if into == "en":
            return lexicon.norm(name) in senses
        # Another main language: the name's English, or the glossary's own
        # translation of the word into it.
        en, level = self.g[into].lookup(name, "en")
        mine, mine_level = self.g[learn].lookup(word, into)
        return bool((en and level != "head" and lexicon.norm(en) in senses)
                    or (mine and mine_level != "en" and lexicon.norm(mine) == lexicon.norm(name)))

    def app_rules(self):
        """A and B as the app decides them: lib/translation.dart run by
        rules.dart on every (pair, object) with the plain second scan."""
        jobs = []
        for img in self.images:
            for learn, into in PAIRS:
                second = [{"name": o["name"], "bbox": o["bbox"]} for o in self.plain(img, into)["objects"]]
                for o in self.plain(img, learn)["objects"]:
                    jobs.append(json.dumps({"learn": learn, "into": into, "word": o["name"],
                                            "bbox": o["bbox"], "second": second}, ensure_ascii=False))
        root = os.path.join(HERE, "..", "..")
        out = subprocess.run(["dart", "run", "tool/benchmark/rules.dart", self.gdir], cwd=root,
                             input="\n".join(jobs) + "\n", capture_output=True, text=True, check=True).stdout
        answers = [json.loads(l) for l in out.splitlines() if l.strip()]
        assert len(answers) == len(jobs), (len(answers), len(jobs))
        return iter(answers)

    def score(self):
        ref = self.reference()
        app = self.app_rules()
        rows = []  # one per (pair, photo, object)
        for img in self.images:
            stem = os.path.basename(img)[:-4]
            for learn, into in PAIRS:
                plain2 = self.plain(img, into)["objects"]
                steer2 = self.scanner.scan(img, into, self.photo_keywords(img, learn, into))["objects"]
                for i, o in enumerate(self.plain(img, learn)["objects"]):
                    w = o["name"]
                    rule = next(app)
                    a_text, a_level = rule["A"]
                    r = {"photo": stem, "learn": learn, "into": into, "word": w, "bbox": o["bbox"],
                         "object": self.cluster_of(img, learn, i), "A": (a_text, a_level)}
                    for t in IOUS:
                        r[f"box{t}"] = best_match(o["bbox"], plain2)[1] >= t
                        r[f"sbox{t}"] = best_match(o["bbox"], steer2)[1] >= t
                    amb = self.senses.ambiguous(learn, w)
                    r["ambiguous"] = amb
                    r["ambiguous_main"] = self.ambiguous_in(learn, w, into)
                    # B is the app's own answer (rules.dart); C is the
                    # same rule on the steered scan, in Python.
                    r["B"], r["B_name"], r["B_agree"] = tuple(rule["B"]), rule["B_name"], rule["B_agree"]
                    r["B-any"] = (r["B_name"], "scan") if r["B_name"] else (a_text, a_level)
                    m, s = best_match(o["bbox"], steer2)
                    name = m["name"] if m and s >= MATCH_IOU else None
                    ok = bool(name) and self.agrees(learn, w, name, into)
                    r["C_name"], r["C_agree"] = name, ok
                    r["C"] = (name, "scan") if ok else (a_text, a_level)
                    r["C-any"] = (name, "scan") if name else (a_text, a_level)
                    if amb:
                        tap = self.scanner.scan(img, into, self.tap_keywords(learn, w, into))
                        m, s = best_match(o["bbox"], tap["objects"])
                        name = m["name"] if m and s >= MATCH_IOU else None
                        ok = bool(name) and self.agrees(learn, w, name, into)
                        r["D"] = (name, "scan") if ok else (a_text, a_level)
                        r["D_name"], r["D_agree"] = name, ok
                    else:
                        r["D"] = (a_text, a_level)
                    rows.append(r)
        res = self.summarise(rows, ref)
        out = os.path.join(self.work, "results", f"{self.scanner.model_sha[:16]}-{self.set}-{self.glossary_tag}")
        os.makedirs(out, exist_ok=True)
        with open(os.path.join(out, "results.json"), "w", encoding="utf-8") as f:
            json.dump({**res, "objects": rows}, f, ensure_ascii=False, indent=1)
        md = self.markdown(res)
        with open(os.path.join(out, "RESULTS.md"), "w", encoding="utf-8") as f:
            f.write(md)
        print(md)
        self.log(f"wrote {out}/results.json and RESULTS.md")

    def ambiguous_in(self, learn, word, into):
        """Whether [word]'s senses give different words in [into] (Decke:
        cobertor / teto), not just different glosses (Hund: dog / scoundrel)."""
        outs = set()
        for s in self.senses.senses(learn, word)[:4]:
            t, level = self.g["en"].lookup(s[0], into) if into != "en" else (s[0], "exact")
            if t and level in ("exact", "base"):
                outs.add(lexicon.norm(t))
        return len(outs) > 1

    def verdict(self, r, key, ref):
        """correct | wrong | en (EN stand-in) | lookup (no answer) |
        misnamed (Mirage named the object wrong) | unlabelled."""
        lab = self.label(r, ref)
        if not lab or not lab.get(r["into"]):
            return "unlabelled"
        if lab["ok"] == "n":
            return "misnamed"
        text, level = r[key]
        if level == "lookup" or not text:
            return "lookup"
        if level == "en" and r["into"] != "en":
            return "en"
        want = {fold(w) for w in lab[r["into"]]}
        if fold(text) in want:
            return "correct"
        # "≈ frame" for a photo frame, or a scan's "helmet" for a racing
        # helmet: the right thing, said more generally.
        if level in ("head", "scan") and any(fold(text) in w.split() or fold(text) in w for w in want):
            return "partial"
        return "wrong"

    def summarise(self, rows, ref):
        by_pair = collections.defaultdict(list)
        for r in rows:
            by_pair[r["learn"] + "→" + r["into"]].append(r)
        pairs = list(by_pair)
        res = {"model_sha256": self.scanner.model_sha, "photos": len(self.images), "photo_set": self.set, "glossary": self.glossary_tag,
               "pairs": pairs, "match_iou": MATCH_IOU, "pipelines": DESCRIBE}
        res["objects"] = {p: len(v) for p, v in by_pair.items()}
        res["box_mismatch"] = {p: {f"{t}": [sum(not r[f"box{t}"] for r in v), len(v)] for t in IOUS}
                               for p, v in by_pair.items()}
        res["box_mismatch_steered"] = {p: {f"{t}": [sum(not r[f"sbox{t}"] for r in v), len(v)] for t in IOUS}
                                       for p, v in by_pair.items()}
        res["name_agreement"] = {p: {k: [sum(r[k + "_agree"] for r in v), sum(bool(r[k + "_name"]) for r in v)]
                                     for k in ["B", "C"]} for p, v in by_pair.items()}
        res["tap_agreement"] = {p: [sum(r.get("D_agree", False) for r in v),
                                    sum(bool(r.get("D_name")) for r in v if r["ambiguous"]),
                                    sum(r["ambiguous"] for r in v)] for p, v in by_pair.items()}
        levels = ["scan"] + lexicon.LEVELS
        res["fallback"] = {p: {k: {lv: sum(r[k][1] == lv for r in v) for lv in levels} for k in PIPELINES}
                           for p, v in by_pair.items()}
        cats = ["correct", "partial", "wrong", "en", "lookup", "misnamed", "unlabelled"]
        res["correctness"] = {p: {k: collections.Counter(self.verdict(r, k, ref) for r in v) for k in PIPELINES}
                              for p, v in by_pair.items()}
        res["correctness"] = {p: {k: {c: d[c] for c in cats} for k, d in v.items()}
                              for p, v in res["correctness"].items()}
        # Where B and A differ, who is right?
        res["b_vs_a"] = {}
        for p, v in by_pair.items():
            c = collections.Counter()
            for r in v:
                for k in ["B", "C", "D"]:
                    if r[k] != r["A"]:
                        c[k, self.verdict(r, "A", ref), self.verdict(r, k, ref)] += 1
            res["b_vs_a"][p] = {f"{k}: A {a} → {k} {b}": n for (k, a, b), n in sorted(c.items())}
        # Ambiguous words, per learning language (distinct names and objects).
        amb = {}
        for l in LEARN:
            v = [r for r in rows if r["learn"] == l and r["into"] == "en"]
            names = {r["word"] for r in v}
            amb[l] = {"names": len(names),
                      "ambiguous_names": len({r["word"] for r in v if r["ambiguous"]}),
                      "objects": len(v), "ambiguous_objects": sum(r["ambiguous"] for r in v),
                      "ambiguous_in_main": sum(self.ambiguous_in(l, r["word"], "de" if l != "de" else "fr") for r in v)}
        res["ambiguous"] = amb
        # Mirage's own misnamings, from the reference.
        mis = {}
        for l in LEARN:
            ok = collections.Counter()
            seen = set()
            for r in rows:
                if r["learn"] != l or (r["photo"], r["object"]) in seen:
                    continue
                seen.add((r["photo"], r["object"]))
                lab = self.label(r, ref)
                ok[(lab or {}).get("ok") or "unlabelled"] += 1
            mis[l] = dict(ok)
        res["mirage_naming"] = mis
        # The second (English) scan as a check on Mirage's first name: does
        # agreement predict that the name fits the object?
        sig = collections.Counter()
        for r in rows:
            lab = self.label(r, ref)
            if r["into"] != "en" or not lab:
                continue
            k = "agrees" if r["B_agree"] else "disagrees" if r["B_name"] else "no box"
            sig[k, lab["ok"]] += 1
        res["naming_check"] = {k: {o: sig[k, o] for o in ["y", "vague", "n"]}
                               for k in ["agrees", "disagrees", "no box"]}
        # Latency and cost.
        lat = collections.defaultdict(list)
        steered = collections.defaultdict(list)
        for img in self.images:
            for lang in sorted(set(LEARN) | {"en"}):
                lat[lang].append(self.plain(img, lang)["ms"])
            for learn, into in PAIRS:
                steered[into].append(self.scanner.scan(img, into, self.photo_keywords(img, learn, into))["ms"])

        def stats(xs):
            xs = sorted(xs)
            return {"n": len(xs), "median_ms": statistics.median(xs),
                    "p90_ms": xs[int(0.9 * (len(xs) - 1))], "mean_ms": round(statistics.mean(xs))}
        res["latency"] = {"plain": {l: stats(v) for l, v in lat.items()},
                          "steered": {l: stats(v) for l, v in steered.items()}}
        res["cost"] = {}
        for p, v in by_pair.items():
            photos = len({r["photo"] for r in v})
            taps = len({(r["photo"], r["word"]) for r in v if r["ambiguous"]})
            res["cost"][p] = {"photos": photos, "objects": len(v),
                              "B_C_extra_scans": photos, "D_extra_scans_if_every_ambiguous_word_tapped": taps,
                              "D_share_of_objects_needing_a_scan": [sum(r["ambiguous"] for r in v), len(v)]}
        return res

    def markdown(self, res):
        def pct(a, b):
            return f"{a / b:.0%} ({a}/{b})" if b else "–"
        L = [f"# Translation benchmark", "",
             f"Mirage `{res['model_sha256'][:16]}`, {res['photos']} photos (`{res['photo_set']}.txt`), glossary `{res['glossary']}`. "
             f"Boxes are paired at IoU ≥ {res['match_iou']}. Main languages are ones Mirage writes, "
             "so the second scan is in the main language itself.", ""]
        L += ["## Pipelines", ""] + [f"- **{k}:** {v}" for k, v in res["pipelines"].items()] + [""]
        L += ["## Box mismatch (objects with no box at the same spot in the second scan)", "",
              "| pair | objects | IoU 0.5 | IoU 0.7 | steered, IoU 0.5 | steered, IoU 0.7 |", "|---|---|---|---|---|---|"]
        for p in res["pairs"]:
            m, s = res["box_mismatch"][p], res["box_mismatch_steered"][p]
            L.append(f"| {p} | {res['objects'][p]} | {pct(*m['0.5'])} | {pct(*m['0.7'])} | {pct(*s['0.5'])} | {pct(*s['0.7'])} |")
        L += ["", "## Name agreement (matched boxes whose second-scan name is one of the word's senses)", "",
              "| pair | plain scan (B) | steered scan (C) | tap scan (D, ambiguous only) |", "|---|---|---|---|"]
        for p in res["pairs"]:
            a, t = res["name_agreement"][p], res["tap_agreement"][p]
            L.append(f"| {p} | {pct(*a['B'])} | {pct(*a['C'])} | {pct(t[0], t[1])} |")
        L += ["", "## Where each pipeline ends", "",
              "`scan` = the second scan's name was used; the rest are PR #12's fallback levels.", ""]
        levels = ["scan"] + lexicon.LEVELS
        L += ["| pair | pipeline | " + " | ".join(levels) + " |", "|---|---|" + "---|" * len(levels)]
        for p in res["pairs"]:
            n = res["objects"][p]
            for k, d in res["fallback"][p].items():
                L.append(f"| {p} | {k} | " + " | ".join(pct(d[lv], n) for lv in levels) + " |")
        L += ["", "## Correctness against the reference set", "",
              "Of objects Mirage named right or vaguely (`misnamed` are Mirage's own errors, scored apart). "
              "Plurals are folded (sneakers = sneaker); `≈ partial` is a head answer the card marks ≈. "
              "`EN` = the English stand-in where another language was wanted; `none` = only Look up.", "",
              "| pair | pipeline | correct | ≈ partial | wrong | EN | none | misnamed | unlabelled |", "|---|---|---|---|---|---|---|---|---|"]
        for p in res["pairs"]:
            for k, d in res["correctness"][p].items():
                n = d["correct"] + d["partial"] + d["wrong"] + d["en"] + d["lookup"]
                L.append(f"| {p} | {k} | **{pct(d['correct'], n)}** | {pct(d['partial'], n)} | {pct(d['wrong'], n)} | {pct(d['en'], n)} | "
                         f"{pct(d['lookup'], n)} | {d['misnamed']} | {d['unlabelled']} |")
        tot = collections.defaultdict(collections.Counter)
        for p in res["pairs"]:
            for k, d in res["correctness"][p].items():
                tot[k].update(d)
        L += ["", "**All pairs:**", "", "| pipeline | correct | ≈ partial | wrong | EN | none |", "|---|---|---|---|---|---|"]
        for k, d in tot.items():
            n = d["correct"] + d["partial"] + d["wrong"] + d["en"] + d["lookup"]
            L.append(f"| {k} | **{pct(d['correct'], n)}** | {pct(d['partial'], n)} | {pct(d['wrong'], n)} | {pct(d['en'], n)} | {pct(d['lookup'], n)} |")
        L += ["", "## Where a scan pipeline changed A's answer", "", "| pair | change | objects |", "|---|---|---|"]
        for p in res["pairs"]:
            for k, n in res["b_vs_a"][p].items():
                L.append(f"| {p} | {k} | {n} |")
        L += ["", "## Ambiguous words (several Wiktionary senses)", "",
              "| learning | names | ambiguous names | objects | ambiguous objects | senses differ in de (fr for de) |", "|---|---|---|---|---|---|"]
        for l, a in res["ambiguous"].items():
            L.append(f"| {l} | {a['names']} | {pct(a['ambiguous_names'], a['names'])} | {a['objects']} | "
                     f"{pct(a['ambiguous_objects'], a['objects'])} | {pct(a['ambiguous_in_main'], a['objects'])} |")
        L += ["", "## Mirage's own naming (reference)", "",
              "| learning | right (y) | vague | wrong (n) | unlabelled |", "|---|---|---|---|---|"]
        for l, d in res["mirage_naming"].items():
            n = sum(v for k, v in d.items() if k != "unlabelled")
            L.append(f"| {l} | {pct(d.get('y', 0), n)} | {pct(d.get('vague', 0), n)} | {pct(d.get('n', 0), n)} | {d.get('unlabelled', 0)} |")
        L += ["", "## The second scan as a check on Mirage's naming", "",
              "de, fr, pl objects; plain English second scan. How often the first name fits the object.", "",
              "| second scan | objects | right (y) | vague | wrong (n) |", "|---|---|---|---|---|"]
        for k, d in res["naming_check"].items():
            n = sum(d.values())
            L.append(f"| {k} | {n} | {pct(d['y'], n)} | {pct(d['vague'], n)} | {pct(d['n'], n)} |")
        L += ["", "## Latency per scan on the benchmark host", "", "| scan | language | n | median | p90 |", "|---|---|---|---|---|"]
        for kind, d in res["latency"].items():
            for l, s in d.items():
                L.append(f"| {kind} | {l} | {s['n']} | {s['median_ms'] / 1000:.1f} s | {s['p90_ms'] / 1000:.1f} s |")
        L += ["", "## Extra scan cost", "", "| pair | photos | B/C extra scans | D scans if every ambiguous word is tapped | objects needing D |", "|---|---|---|---|---|"]
        for p, c in res["cost"].items():
            L.append(f"| {p} | {c['photos']} | {c['B_C_extra_scans']} (one per photo) | "
                     f"{c['D_extra_scans_if_every_ambiguous_word_tapped']} | {pct(*c['D_share_of_objects_needing_a_scan'])} |")
        return "\n".join(L) + "\n"


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--model", required=True, help="path to mirage.cact")
    ap.add_argument("--work", default=os.environ.get("WORK", "~/translation-benchmark"))
    ap.add_argument("--photos", default="images.txt",
                    help="photo list in tool/benchmark/: images.txt (the glossary was checked on 30 of these) "
                         "or images-unseen.txt (never seen by the glossary)")
    ap.add_argument("--glossary", default="glossary",
                    help="folder under $WORK holding the built assets/glossary/*.tsv.gz to score")
    ap.add_argument("steps", nargs="*", default=["scan", "score"])
    args = ap.parse_args()
    b = Bench(args)
    for step in args.steps:
        {"scan": b.scan_all, "sheets": b.sheets, "todo": b.todo, "score": b.score}[step]()


if __name__ == "__main__":
    main()
