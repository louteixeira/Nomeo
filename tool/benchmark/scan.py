"""Mirage scans for the benchmark, cached on disk so re-runs are cheap.

Every scan is one `describe` call with the app's options (objects only;
boxes do not depend on the other sections). The cache key is the model's
sha256, the photo, the language and the keywords, so a new mirage.cact
scans again and an unchanged one never does. Scans run one at a time: the
engine is single-threaded per call and the dev host is small.
"""
import hashlib
import json
import os
import time

OPTIONS = {"sections": ["objects"], "fields": ["bbox", "score"], "max_objects": 24}


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


class Scanner:
    def __init__(self, model, work):
        self.model = model
        self.model_sha = sha256(model)
        self.dir = os.path.join(work, "cache", self.model_sha[:16])
        os.makedirs(self.dir, exist_ok=True)
        self._mirage = None
        self.fresh = 0

    def _path(self, image, lang, keywords):
        tag = lang
        if keywords:
            tag += "-kw" + hashlib.sha1("\n".join(keywords).encode()).hexdigest()[:12]
        return os.path.join(self.dir, os.path.basename(image).rsplit(".", 1)[0], tag + ".json")

    def cached(self, image, lang, keywords=None):
        p = self._path(image, lang, keywords)
        if os.path.exists(p):
            with open(p, encoding="utf-8") as f:
                return json.load(f)
        return None

    def scan(self, image, lang, keywords=None):
        """{"ms", "objects": [{"name", "bbox", "score"}], "keywords"}."""
        hit = self.cached(image, lang, keywords)
        if hit is not None:
            return hit
        if self._mirage is None:
            import cactus
            self._mirage = cactus.Mirage(weights=self.model)
        t = time.perf_counter()
        r = self._mirage.describe(image, language=lang, keywords=keywords or None, **OPTIONS)
        ms = round((time.perf_counter() - t) * 1000)
        out = {"ms": ms, "keywords": keywords or [],
               "objects": [{"name": o["name"], "bbox": o["bbox"], "score": o.get("score")}
                           for o in r.get("objects", [])]}
        p = self._path(image, lang, keywords)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p + ".tmp", "w", encoding="utf-8") as f:
            json.dump(out, f, ensure_ascii=False)
        os.replace(p + ".tmp", p)
        self.fresh += 1
        return out


def iou(a, b):
    ix = max(0, min(a[2], b[2]) - max(a[0], b[0]))
    iy = max(0, min(a[3], b[3]) - max(a[1], b[1]))
    i = ix * iy
    u = (a[2] - a[0]) * (a[3] - a[1]) + (b[2] - b[0]) * (b[3] - b[1]) - i
    return i / u if u else 0.0


def best_match(box, objects):
    """(object, IoU) of the box in [objects] that overlaps [box] most."""
    best, score = None, 0.0
    for o in objects:
        s = iou(box, o["bbox"])
        if s > score:
            best, score = o, s
    return best, score
