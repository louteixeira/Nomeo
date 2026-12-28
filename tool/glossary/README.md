# Offline glossaries

`assets/glossary/<lang>.tsv.gz` holds one file per learning language (de, fr, es, it, nl, pl, en). Each maps every Wiktionary noun of that language to one translation in each main language (en, de, fr, es, it, nl, pl: the languages Mirage writes). The word card looks up the exact name Mirage gave, so there's no model and no network. Plurals point at their word (`=Böden⇥Boden`), and each learning word lists its other Wiktionary sense words (`~Boden⇥ground|soil|…|attic`). Those are what the second scan's name may agree with (`lib/translation.dart`).

The data comes from the English Wiktionary via [Kaikki.org](https://kaikki.org) and is licensed **CC BY-SA 4.0**; the app shows the attribution under About and on the licence page. The app's code is unaffected.

The built files are not in git. Like the Mirage model, they're pinned by URL and sha256 in `tool/fetch_binaries.dart`, downloaded from a GitHub Release of this repository (`glossary-<YYYYMMDD>`, with a letter suffix for a second release the same day), and bundled in the APK, so the app stays offline. `dart run tool/fetch_binaries.dart` fetches them.

## Rebuild

Python 3, standard library only. Python because Kaikki's dumps are several GB of JSON lines that stream well, and the build runs on a dev machine, never in the app. `candidates.py` also needs `wordfreq`.

```sh
# 1. Download the dumps (~9 GB) outside the repo, e.g. WORK=~/glossary-work.
WORK=${WORK:-~/glossary-work}
mkdir -p $WORK/kaikki
for L in English German French Spanish Italian Dutch Polish; do
  curl -o $WORK/kaikki/kaikki.org-dictionary-$L.jsonl \
    https://kaikki.org/dictionary/$L/kaikki.org-dictionary-$L.jsonl
done
# 2. Keep only the nouns and translation tables (~1 min).
python3 tool/glossary/extract.py $WORK/kaikki $WORK/glossary-cache
# 3. Build the assets with the overrides applied (~20 s, ~1 GB RAM).
python3 tool/glossary/build.py $WORK/glossary-cache
# 4. Coverage of Mirage's real names, per language pair.
python3 tool/glossary/coverage.py
```

`build.py`'s docstring explains how each word gets its sense and translations. `python3 -m unittest discover tool/glossary` checks its choices on a few entries. The first Wiktionary sense is often wrong for a camera (Boden → "ground, soil" for a floor), so:

## Overrides

`overrides/<lang>.tsv` holds the checked rows. Each row has a word, its translation per main language, and a note naming the chosen sense. A non-empty cell replaces the generated one, and `-` clears a cell. The most frequent object nouns were checked by AI agents in batches: every name Mirage produced (`data/mirage_names.json`, 23 COCO photos × 7 languages), then what the COCO, LVIS, Objects365 and Open Images classes (`data/objects.txt`) translate to, ordered by word frequency (`candidates.py`).

Translations are strict: the whole name (tapis vert → grüne Matte, not Teppich), and a plural for a plural (sneakersy → Turnschuhe). The app shows nothing but "Look up" rather than part of a name.

To fix a word, edit its row (or add one), then rebuild, or apply just the overrides to the published files (no dumps needed, and no other row changes):

```sh
dart run tool/fetch_binaries.dart
python3 tool/glossary/patch.py
```

Then publish (below). Commit the TSV with the new pins.

## Publish a new glossary

```sh
python3 tool/glossary/build.py $WORK/glossary-cache   # or patch.py, above
TAG=glossary-$(date +%Y%m%d)
gh release create $TAG assets/glossary/*.tsv.gz --title "Glossary $(date +%F)" \
  --notes "Built by tool/glossary/build.py from Wiktionary via Kaikki.org. Wiktionary data, CC BY-SA 4.0 (https://creativecommons.org/licenses/by-sa/4.0/)."
sha256sum assets/glossary/*.tsv.gz
```

Then bump the pins in `tool/fetch_binaries.dart`: set `glossaryRelease` to the new tag and replace each language's sha256. `dart run tool/fetch_binaries.dart` should then say `ok` for every glossary. Keep old releases: older commits still point at them.
