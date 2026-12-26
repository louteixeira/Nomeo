# Labelling the reference set

The brief the labelling agents followed for `reference.tsv`; use it for new rows too.

Nomeo is a language-learning camera app. An on-device vision model (Mirage) names the
objects in a photo in the learning language (German `de`, French `fr`, Polish `pl`). The
app then shows a translation of that word in the user's main language. This
benchmark checks how often that translation is right, so it needs ground truth from
a person (you) who looks at the actual object.

## Your input

- `todo-<sha>.tsv` from `bench.py todo` (or a slice of it): one row per (photo, object, learning
  language) with the word Mirage gave. Columns: `photo object bbox learn word ok pt en fr note de`.
  The last six are empty. `bbox` is Mirage's box (0–1000), kept so the row matches later scans.
- For each photo `<photo>`, in `$WORK/sheets/`:
  - `<photo>.png`: the photo, each object's box drawn with its **object number**;
  - `<photo>-crops.png`: a tile per object number, cropped with some margin.

Look at **both** images for every photo (`bench.py sheets` draws them). Small boxes are hard to
see in the photo; use the crop. Several rows share an object number (the same box in
de, fr and pl). A word that isn't a word at all gets `n` and `-` in every translation column.

## What to fill per row

1. **ok**: does Mirage's word fit this object?
   - `y`: right (a fair name for it, also when it's general: "Fahrzeug" for a car, "Person" for a man);
   - `vague`: loosely right, a part or the surface around it, or a generic word that is
     acceptable but odd ("Boden" for a rug on the floor, "Text" for a sign);
   - `n`: wrong: another thing ("Hund" for a cat, "Boden" for a bucket, "Toilettenpapierrolle" for a pipe),
     or a box with nothing meaningful in it.
2. **en**, **fr**, **de** (and optionally **pt**): the translations of **the word**, in the sense that fits this
   object, that a learner should see in that language. Several acceptable answers are
   separated by `|`, best first, lower case, except German nouns, capitalised (`Stuhl`).
   - Translate the word, not a better name for the object: "Fahrzeug" on a car → en
     `vehicle`, pt `veículo` (not car). A specific word stays specific: "Wanduhr" → `wall clock`.
   - Be generous with real synonyms and the singular/plural of the same word
     (`chão|piso|pavimento`, `floor|flooring`), strict with other senses: Boden on a floor
     is `chão`, never `solo` (soil); Decke over a bed is `cobertor|manta|edredão`, never `teto`.
   - **Portuguese is European Portuguese** (Portugal): `autocarro`, `camião`, `frigorífico`,
     `ecrã`, `telemóvel`, `casa de banho`, `sanita` (the bowl), `comboio`.
   - Fill **fr only for `de` rows** and **de only for `fr` and `pl` rows**. pt is optional (not scored).
   - When ok is `n`, still fill en (and fr or de) with what the word means in its most likely sense
     here, and put the object's real name in `note` ("really a cat").
   - Two-word names (`lampa sufitowa`, `plafond en bois`): translate the whole phrase
     (`ceiling lamp|ceiling light`, `teto de madeira`).
3. **note**: optional, short (what the object really is when it matters, or why it's vague).

Don't consult or guess what any glossary or tool would answer: label what is correct.
Do not use web access. Tab-separated, no tabs inside cells, keep every row and its order.

## Output

Write the filled file next to the todo file as `done-….tsv` (same header, same rows), then
check it, and append its rows (without the header) to `tool/benchmark/reference.tsv`:

```sh
python3 -c "import csv,sys; r=list(csv.reader(open(sys.argv[1]),delimiter='\t')); bad=[x for x in r[1:] if len(x)!=11 or x[5] not in ('y','n','vague') or not x[7] or (x[3]=='de' and not x[8]) or (x[3]!='de' and not x[10])]; print(len(r)-1,'rows',len(bad),'incomplete'); [print(b) for b in bad[:10]]" done-….tsv
```

It must say 0 incomplete. Report the row count, how many `n` and `vague`, and 3–5
examples of hard calls you made.
