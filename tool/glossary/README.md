# Offline glossaries

The word card shows the second scan's name for an object only when Wiktionary agrees it means the same as the word being learned (`lib/translation.dart`); otherwise it offers "Look up". These files are what it checks with: one per language Mirage writes (de, en, es, fr, it, nl, pl), holding Wiktionary's nouns with **everything** each may mean, and their plurals. Nothing in them is chosen or corrected by hand; `build.py`'s docstring has the format.

The data comes from the English Wiktionary via [Kaikki.org](https://kaikki.org) and is licensed **CC BY-SA 4.0**; the app shows the attribution under About and on the licence page. The app's code is unaffected.

The built files are not in git. Like the Mirage model, they're pinned by URL and sha256 in `tool/fetch_binaries.dart`, downloaded from a GitHub Release of this repository, and bundled in the APK, so the app stays offline.

## Rebuild

Python 3, standard library only (about 90 seconds; the dumps are 1 GB):

```sh
DUMPS=~/glossary-work/kaikki   # outside the repo
mkdir -p $DUMPS
for L in English German French Spanish Italian Dutch Polish; do
  curl -o $DUMPS/kaikki.org-dictionary-$L.jsonl.gz \
    https://kaikki.org/dictionary/$L/kaikki.org-dictionary-$L.jsonl.gz
done
python3 tool/glossary/build.py $DUMPS
python3 -m unittest discover tool/glossary
```

## Publish

```sh
TAG=glossary-$(date +%Y%m%d)
gh release create $TAG assets/glossary/*.tsv.gz --title "Glossary $(date +%F)" \
  --notes "Built by tool/glossary/build.py from Wiktionary via Kaikki.org. Wiktionary data, CC BY-SA 4.0 (https://creativecommons.org/licenses/by-sa/4.0/)."
sha256sum assets/glossary/*.tsv.gz
```

Then set `glossaryRelease` and each sha256 in `tool/fetch_binaries.dart`. Keep old releases: older commits still point at them.
