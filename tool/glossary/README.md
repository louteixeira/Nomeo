# Offline glossaries

`assets/glossary/<lang>.tsv.gz` holds one file per learning language (de, fr, es, it, nl, pl, en). Each maps every Wiktionary noun of that language to one translation in each main language (pt, en, de, fr, es, it, nl, pl). The word card looks up the exact name Mirage gave, so there's no model and no network. Plurals point at their word (`=Böden⇥Boden`).

The data comes from the English Wiktionary via [Kaikki.org](https://kaikki.org) and is licensed **CC BY-SA 4.0**; the app shows the attribution under About and on the licence page. The app's code is unaffected.

## Rebuild

Python 3, standard library only. Python because Kaikki's dumps are several GB of JSON lines that stream well, and the build runs on a dev machine, never in the app. `candidates.py` also needs `wordfreq`.

```sh
# 1. Download the dumps (~9 GB) outside the repo.
mkdir -p ~/nomeo-work/kaikki && cd ~/nomeo-work/kaikki
for L in English German French Spanish Italian Dutch Polish Portuguese; do
  curl -O https://kaikki.org/dictionary/$L/kaikki.org-dictionary-$L.jsonl
done
# 2. Keep only the nouns and translation tables (~1 min).
python3 tool/glossary/extract.py ~/nomeo-work/kaikki ~/nomeo-work/glossary-cache
# 3. Build the assets with the overrides applied (~20 s, ~1 GB RAM).
python3 tool/glossary/build.py ~/nomeo-work/glossary-cache
# 4. Coverage of Mirage's real names, per language pair.
python3 tool/glossary/coverage.py
```

`build.py`'s docstring explains how each word gets its sense and translations. The first Wiktionary sense is often wrong for a camera (Boden → "ground, soil" for a floor), so:

## Overrides

`overrides/<lang>.tsv` holds the checked rows. Each row has a word, its translation per main language, and a note naming the chosen sense. A non-empty cell replaces the generated one, and `-` clears a cell. The most frequent object nouns were checked by AI agents in batches: every name Mirage produced (`data/mirage_names.json`, 23 COCO photos × 7 languages), then what the COCO, LVIS, Objects365 and Open Images classes (`data/objects.txt`) translate to, ordered by word frequency (`candidates.py`). Portuguese is European: camião, autocarro, frigorífico.

To fix a word, edit its row (or add one), rebuild, and commit both the TSV and the asset.
