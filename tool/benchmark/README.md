# Translation benchmark

Should the word card trust the glossary alone (PR #12), or also scan the photo a second time in the reader's main language and use that scan's name for the same box? This tool measures both on real photos, so the answer can be checked again whenever Mirage improves.

It compares, per pair (learning → main language: de→pt, de→en, de→fr, fr→pt, fr→en, pl→pt, pl→en):

- **A. Glossary only:** what the app does today: exact word → its plural's word → ≈ head (compound ending, phrase head) → EN stand-in → Look up.
- **B. Second scan in the main language:** match the boxes; if the second name is one of the learning word's Wiktionary senses, show it, else fall back to A. Mirage can't write Portuguese (its `pt` tag returns vague English: "person", "container"), so for pt the second scan is English mapped through the English glossary. **B-any** uses the second name whenever a box matches.
- **C. Steered second scan:** like B, with every candidate sense of the photo's words passed as Mirage `keywords`. **C-any** as B-any.
- **D. Tap-only:** A, plus a steered scan with only that word's senses, for words with several Wiktionary senses (what a tap would trigger).

The numbers for today's model are in `RESULTS-4249a0f7515272ff.md` (the sha256 prefix of the pinned `mirage.cact`).

Metrics: box mismatch at IoU 0.5 and 0.7; name agreement; which fallback level each pipeline ends at; correctness against a labelled reference; latency per scan on the host that ran it; extra scans.

## Run it

```sh
WORK=${WORK:-~/translation-benchmark}     # outside the repo
# Python 3.10+ with Mirage's Python package and Pillow
python3 -m venv $WORK/venv && $WORK/venv/bin/pip install cactus-compute pillow

# Photos: the COCO val2017 images listed in images.txt
mkdir -p $WORK/img
while read id; do
  curl -sf -o $WORK/img/$id.jpg http://images.cocodataset.org/val2017/$id.jpg
done < tool/benchmark/images.txt

# Glossaries: the built assets (dart run tool/fetch_binaries.dart), and the
# Wiktionary cache tool/glossary/README.md's extract.py step writes
mkdir -p $WORK/glossary && cp assets/glossary/*.tsv.gz $WORK/glossary/
ln -s "$GLOSSARY_CACHE" $WORK/glossary-cache   # the <cache dir> given to extract.py

# One command: every scan (cached), then the scores
$WORK/venv/bin/python tool/benchmark/bench.py --model assets/mirage.cact --work $WORK
```

`--work` defaults to `$WORK`. Results land in `$WORK/results/<model sha256[:16]>/`: `results.json` (every number and every object's answers) and `RESULTS.md` (one table per metric).

Scans run one at a time and are cached in `$WORK/cache/<model sha>/<photo>/<lang>[-kw<hash>].json`, so a re-run with the same model only scores (seconds). A new `mirage.cact` has another sha and scans again: about 900 scans, ~1.5 h on a 2-core x86 machine.

## The reference set

`reference.tsv` holds, for every object Mirage named in de, fr and pl on the 50 photos, whether the name fits the object (`ok`: `y`, `vague`, `n`) and the accepted translations of that word in pt, en and (for de) fr, `|`-separated. Rows are keyed by photo, learning language, word and box, so they still apply to a new model where it gives the same word at the same spot.

**How it was labelled:** `bench.py sheets` draws each photo with numbered boxes and a sheet of padded crops. AI agents (Claude, a vision model) labelled each row from those images and the word, following `LABELLING.md`, in five batches of ten photos, without seeing the glossary's answer. European Portuguese throughout. A human spot-check is still welcome: fix a row, and the next `score` uses it.

**Mirage's own errors** (`ok` = `n`: a cat called Hund, a bucket called Boden) are scored as `misnamed` and kept out of the translation correctness, since no translation step can fix them.

**A new model:** `bench.py todo` lists the objects the reference has no row for (new words or boxes) in `$WORK/labels/todo-<sha>.tsv`. Label them as in `LABELLING.md` and append them to `reference.tsv`. Until then they count as `unlabelled`.

## Phone latency

Latency is measured on the machine running the benchmark, not on a phone. On a phone, the debug build's timing line under the camera reads `scan N ms (frame … + Mirage M ms)`. Run it on 10 photos in a debug build and note the numbers. A second scan costs about the same again, and a steered one about the same or more.
