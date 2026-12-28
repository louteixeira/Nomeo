# Translation benchmark

The word card scans each photo a second time in the reader's main language and uses that scan's name for the same box when the glossary agrees it is one of the word's senses (pipeline B below); otherwise it falls back to the glossary alone (A). This tool measures both, and some alternatives, on real photos, so the choice can be checked again whenever Mirage improves.

It compares, per pair (learning → main language: de→en, de→fr, fr→en, fr→de, pl→en, pl→de; main languages are ones Mirage writes, so the second scan needs no glossary to read):

- **A. Glossary only:** the word's own translation → a plural's translation, as a plural → EN stand-in → Look up. Strict: never only part of a name (tapis vert is no Teppich), never a singular for a plural.
- **B. Second scan in the main language: what the app ships.** The order is (1) the normal scan in the learning language, (2) a second scan of the same photo in the main language, (3) each object paired with the second scan's box at the same spot (IoU ≥ 0.5), (4) the second scan's name shown when it is the glossary's own translation, or one of the learning word's Wiktionary senses in the same number (the glossary is the referee), (5) otherwise A. **B-any** shows the second name whenever a box matches, with no referee.

**Every pipeline runs the app's own code.** `bench.py score` hands every object and each second scan (plain, steered, tap) to `rules.dart`, which runs `lib/translation.dart` (box matching, agreement, fallback) and `lib/glossary.dart` (the chain) on the same glossary files the app bundles. The sense words the referee uses ship inside those files (`~word` lines, written by `tool/glossary/build.py`). C and D are experiments the app doesn't ship; `lexicon.py` only picks their keywords.
- **C. Steered second scan:** like B, with every candidate sense of the photo's words passed as Mirage `keywords`. **C-any** as B-any.
- **D. Tap-only:** A, plus a steered scan with only that word's senses, for words with several Wiktionary senses (what a tap would trigger).

Two photo sets: `images.txt` (50 COCO photos; 30 of them fed the checked glossary words, so the glossary has seen them) and `images-unseen.txt` (50 more, drawn after the glossary was checked; nothing from them went into it). Today's numbers, with the pinned `mirage.cact` (sha256 `4249a0f7…`) and glossary release `glossary-20261227`:

- `RESULTS-4249a0f7515272ff-images-unseen-glossary-20261227.md`: **the unbiased one**;
- `RESULTS-4249a0f7515272ff-images-glossary-20261227.md`: the first set.

Both files predate the strict rules (no `≈`, plurals as plurals, no name the glossary doesn't know whole) and 48 corrected glossary rows, most from a person's review. For de→fr, fr→de and pl→de, re-scored from the names and boxes in `reference.tsv`, over both photo sets (1,584 objects Mirage didn't misname):

| | correct | partial | wrong | EN | Look up only |
|---|---|---|---|---|---|
| B as in the files | 1,466 | 47 | 60 | 3 | 8 |
| B, strict rules | 1,464 | 0 | 38 | 3 | 79 |
| B, strict rules and corrected words | 1,522 | 0 | 18 | 1 | 43 |
| A, strict rules and corrected words | 1,531 | 0 | 9 | 1 | 43 |

Those corrections came from these very photos, so the last two rows flatter the glossary, and `images-unseen.txt` is no longer unseen: a fair number needs new photos. The labels also accept most singulars for plurals, so they don't show that part of the change. The next `bench.py` run updates the files.

Metrics: box mismatch at IoU 0.5 and 0.7; name agreement; which fallback level each pipeline ends at; correctness against a labelled reference; latency per scan on the host that ran it; extra scans.

## Run it

```sh
WORK=${WORK:-~/translation-benchmark}     # outside the repo
# Python 3.10+ with Mirage's Python package and Pillow
python3 -m venv $WORK/venv && $WORK/venv/bin/pip install cactus-compute pillow

# Photos: the COCO val2017 images listed in images.txt and images-unseen.txt
mkdir -p $WORK/img
while read id; do
  curl -sf -o $WORK/img/$id.jpg http://images.cocodataset.org/val2017/$id.jpg
done < <(grep -hv '^#' tool/benchmark/images*.txt)

# Glossaries: the built assets (dart run tool/fetch_binaries.dart), and the
# Wiktionary cache tool/glossary/README.md's extract.py step writes
mkdir -p $WORK/glossary && cp assets/glossary/*.tsv.gz $WORK/glossary/
ln -s "$GLOSSARY_CACHE" $WORK/glossary-cache   # the <cache dir> given to extract.py

# One command: every scan (cached), then the scores (needs `dart` on PATH:
# A and B run the app's rules through tool/benchmark/rules.dart)
$WORK/venv/bin/python tool/benchmark/bench.py --model assets/mirage.cact --work $WORK \
  --photos images-unseen.txt --glossary glossary   # defaults: images.txt, $WORK/glossary
```

`--work` defaults to `$WORK`. Results land in `$WORK/results/<model sha256[:16]>-<photo set>/`: `results.json` (every number and every object's answers) and `RESULTS.md` (one table per metric).

Scans run one at a time and are cached in `$WORK/cache/<model sha>/<photo>/<lang>[-kw<hash>].json`, so a re-run with the same model only scores (seconds). A new `mirage.cact` has another sha and scans again: about 1,250 scans per photo set, ~2 h each on a 2-core x86 machine. A new glossary changes the steered scans' keywords, so it scans those again too.

## The reference set

`reference.tsv` holds, for every object Mirage named in de, fr and pl on both photo sets (2,764 rows), whether the name fits the object (`ok`: `y`, `vague`, `n`) and the accepted translations of that word in en, fr (for de rows) and de (for fr and pl rows), `|`-separated. A pt column from the first round is kept but not scored. Rows are keyed by photo, learning language, word and box, so they still apply to a new model where it gives the same word at the same spot.

**How it was labelled:** `bench.py sheets` draws each photo with numbered boxes and a sheet of padded crops. AI agents (Claude, a vision model) labelled each row from those images and the word, following `LABELLING.md`, in batches of ten photos, without seeing the glossary's answer; for the first set, a second pass added de from the word, the chosen English sense and the crops. A human spot-check is still welcome: fix a row, and the next `score` uses it.

**Mirage's own errors** (`ok` = `n`: a cat called Hund, a bucket called Boden) are scored as `misnamed` and kept out of the translation correctness, since no translation step can fix them.

**A new model:** `bench.py todo` lists the objects the reference has no row for (new words or boxes) in `$WORK/labels/todo-<sha>-<photo set>.tsv`. Label them as in `LABELLING.md` and append them to `reference.tsv`. Until then they count as `unlabelled`.

## Phone latency

Latency is measured on the machine running the benchmark, not on a phone. On a phone, the debug build's timing line under the camera reads `scan N ms (frame … + Mirage M ms)`. Run it on 10 photos in a debug build and note the numbers. A second scan costs about the same again, and a steered one about the same or more.
