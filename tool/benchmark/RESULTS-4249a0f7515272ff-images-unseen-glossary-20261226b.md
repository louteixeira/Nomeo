# Translation benchmark

Mirage `4249a0f7515272ff`, 50 photos (`images-unseen.txt`), glossary `glossary-20261226b`. Boxes are paired at IoU ≥ 0.5. Main languages are ones Mirage writes, so the second scan is in the main language itself.

## Pipelines

- **A:** Glossary only (PR #12): exact → base → ≈ head → EN → Look up
- **B:** Second scan in the main language, matched by box; its name only when it agrees with a sense, else A
- **B-any:** Second scan; its name whenever a box matches, else A
- **C:** Steered second scan (keywords = the photo's candidate senses); name when it agrees, else A
- **C-any:** Steered second scan; its name whenever a box matches, else A
- **D:** Tap-only: A, plus a steered scan (that word's senses) for ambiguous words; name when it agrees

## Box mismatch (objects with no box at the same spot in the second scan)

| pair | objects | IoU 0.5 | IoU 0.7 | steered, IoU 0.5 | steered, IoU 0.7 |
|---|---|---|---|---|---|
| de→en | 453 | 15% (67/453) | 16% (74/453) | 20% (90/453) | 21% (95/453) |
| de→fr | 453 | 13% (59/453) | 14% (63/453) | 18% (81/453) | 19% (86/453) |
| fr→en | 441 | 13% (56/441) | 14% (60/441) | 18% (78/441) | 18% (81/441) |
| fr→de | 441 | 11% (48/441) | 12% (51/441) | 22% (99/441) | 23% (101/441) |
| pl→en | 450 | 15% (67/450) | 16% (72/450) | 22% (97/450) | 22% (101/450) |
| pl→de | 450 | 12% (54/450) | 12% (56/450) | 24% (106/450) | 24% (108/450) |

## Name agreement (matched boxes whose second-scan name is one of the word's senses)

| pair | plain scan (B) | steered scan (C) | tap scan (D, ambiguous only) |
|---|---|---|---|
| de→en | 59% (228/386) | 72% (262/363) | 68% (108/160) |
| de→fr | 66% (262/394) | 66% (247/372) | 83% (132/159) |
| fr→en | 60% (230/385) | 65% (237/363) | 79% (145/184) |
| fr→de | 66% (259/393) | 73% (249/342) | 80% (165/206) |
| pl→en | 62% (238/383) | 68% (239/353) | 73% (134/183) |
| pl→de | 67% (264/396) | 71% (243/344) | 79% (140/177) |

## Where each pipeline ends

`scan` = the second scan's name was used; the rest are PR #12's fallback levels.

| pair | pipeline | scan | exact | base | head | en | lookup |
|---|---|---|---|---|---|---|---|
| de→en | A | 0% (0/453) | 90% (407/453) | 3% (12/453) | 5% (24/453) | 0% (0/453) | 2% (10/453) |
| de→en | B | 50% (228/453) | 40% (182/453) | 2% (11/453) | 5% (22/453) | 0% (0/453) | 2% (10/453) |
| de→en | B-any | 85% (386/453) | 13% (61/453) | 0% (1/453) | 1% (4/453) | 0% (0/453) | 0% (1/453) |
| de→en | C | 58% (262/453) | 36% (162/453) | 1% (3/453) | 4% (16/453) | 0% (0/453) | 2% (10/453) |
| de→en | C-any | 80% (363/453) | 19% (84/453) | 0% (2/453) | 1% (3/453) | 0% (0/453) | 0% (1/453) |
| de→en | D | 24% (108/453) | 68% (308/453) | 1% (3/453) | 5% (24/453) | 0% (0/453) | 2% (10/453) |
| de→fr | A | 0% (0/453) | 89% (401/453) | 3% (12/453) | 5% (22/453) | 2% (8/453) | 2% (10/453) |
| de→fr | B | 58% (262/453) | 34% (152/453) | 1% (3/453) | 4% (18/453) | 2% (8/453) | 2% (10/453) |
| de→fr | B-any | 87% (394/453) | 12% (54/453) | 0% (0/453) | 0% (1/453) | 0% (2/453) | 0% (2/453) |
| de→fr | C | 55% (247/453) | 37% (169/453) | 1% (3/453) | 4% (16/453) | 2% (8/453) | 2% (10/453) |
| de→fr | C-any | 82% (372/453) | 17% (75/453) | 0% (0/453) | 0% (2/453) | 1% (3/453) | 0% (1/453) |
| de→fr | D | 29% (132/453) | 61% (278/453) | 1% (3/453) | 5% (22/453) | 2% (8/453) | 2% (10/453) |
| fr→en | A | 0% (0/441) | 84% (371/441) | 6% (25/441) | 8% (37/441) | 0% (0/441) | 2% (8/441) |
| fr→en | B | 52% (230/441) | 33% (144/441) | 5% (23/441) | 8% (36/441) | 0% (0/441) | 2% (8/441) |
| fr→en | B-any | 87% (385/441) | 10% (46/441) | 1% (3/441) | 1% (4/441) | 0% (0/441) | 1% (3/441) |
| fr→en | C | 54% (237/441) | 37% (162/441) | 1% (4/441) | 7% (30/441) | 0% (0/441) | 2% (8/441) |
| fr→en | C-any | 82% (363/441) | 15% (65/441) | 1% (4/441) | 2% (7/441) | 0% (0/441) | 0% (2/441) |
| fr→en | D | 33% (145/441) | 56% (246/441) | 1% (5/441) | 8% (37/441) | 0% (0/441) | 2% (8/441) |
| fr→de | A | 0% (0/441) | 84% (371/441) | 6% (25/441) | 8% (37/441) | 0% (0/441) | 2% (8/441) |
| fr→de | B | 59% (259/441) | 29% (128/441) | 3% (15/441) | 7% (31/441) | 0% (0/441) | 2% (8/441) |
| fr→de | B-any | 89% (393/441) | 8% (36/441) | 1% (4/441) | 1% (6/441) | 0% (0/441) | 0% (2/441) |
| fr→de | C | 56% (249/441) | 33% (145/441) | 2% (11/441) | 6% (28/441) | 0% (0/441) | 2% (8/441) |
| fr→de | C-any | 78% (342/441) | 17% (75/441) | 1% (6/441) | 4% (16/441) | 0% (0/441) | 0% (2/441) |
| fr→de | D | 37% (165/441) | 50% (220/441) | 2% (11/441) | 8% (37/441) | 0% (0/441) | 2% (8/441) |
| pl→en | A | 0% (0/450) | 87% (392/450) | 1% (5/450) | 10% (45/450) | 0% (0/450) | 2% (8/450) |
| pl→en | B | 53% (238/450) | 36% (161/450) | 1% (4/450) | 9% (39/450) | 0% (0/450) | 2% (8/450) |
| pl→en | B-any | 85% (383/450) | 12% (54/450) | 0% (2/450) | 2% (10/450) | 0% (0/450) | 0% (1/450) |
| pl→en | C | 53% (239/450) | 36% (162/450) | 1% (4/450) | 8% (37/450) | 0% (0/450) | 2% (8/450) |
| pl→en | C-any | 78% (353/450) | 17% (75/450) | 0% (2/450) | 4% (19/450) | 0% (0/450) | 0% (1/450) |
| pl→en | D | 30% (134/450) | 58% (259/450) | 1% (4/450) | 10% (45/450) | 0% (0/450) | 2% (8/450) |
| pl→de | A | 0% (0/450) | 87% (392/450) | 1% (5/450) | 10% (45/450) | 0% (0/450) | 2% (8/450) |
| pl→de | B | 59% (264/450) | 31% (138/450) | 1% (4/450) | 8% (36/450) | 0% (0/450) | 2% (8/450) |
| pl→de | B-any | 88% (396/450) | 9% (40/450) | 0% (0/450) | 3% (13/450) | 0% (0/450) | 0% (1/450) |
| pl→de | C | 54% (243/450) | 34% (155/450) | 1% (4/450) | 9% (40/450) | 0% (0/450) | 2% (8/450) |
| pl→de | C-any | 76% (344/450) | 19% (84/450) | 0% (2/450) | 4% (20/450) | 0% (0/450) | 0% (0/450) |
| pl→de | D | 31% (140/450) | 56% (253/450) | 1% (4/450) | 10% (45/450) | 0% (0/450) | 2% (8/450) |

## Correctness against the reference set

Of objects Mirage named right or vaguely (`misnamed` are Mirage's own errors, scored apart). Plurals are folded (sneakers = sneaker); `≈ partial` is a head answer the card marks ≈. `EN` = the English stand-in where another language was wanted; `none` = only Look up.

| pair | pipeline | correct | ≈ partial | wrong | EN | none | misnamed | unlabelled |
|---|---|---|---|---|---|---|---|---|
| de→en | A | **96% (273/283)** | 2% (5/283) | 1% (2/283) | 0% (0/283) | 1% (3/283) | 170 | 0 |
| de→en | B | **96% (273/283)** | 2% (5/283) | 1% (2/283) | 0% (0/283) | 1% (3/283) | 170 | 0 |
| de→en | B-any | **77% (218/283)** | 1% (3/283) | 22% (62/283) | 0% (0/283) | 0% (0/283) | 170 | 0 |
| de→en | C | **96% (271/283)** | 2% (5/283) | 1% (4/283) | 0% (0/283) | 1% (3/283) | 170 | 0 |
| de→en | C-any | **86% (242/283)** | 2% (6/283) | 12% (35/283) | 0% (0/283) | 0% (0/283) | 170 | 0 |
| de→en | D | **96% (272/283)** | 2% (5/283) | 1% (3/283) | 0% (0/283) | 1% (3/283) | 170 | 0 |
| de→fr | A | **96% (271/283)** | 1% (4/283) | 1% (3/283) | 1% (2/283) | 1% (3/283) | 170 | 0 |
| de→fr | B | **95% (270/283)** | 1% (3/283) | 2% (5/283) | 1% (2/283) | 1% (3/283) | 170 | 0 |
| de→fr | B-any | **83% (234/283)** | 0% (1/283) | 17% (48/283) | 0% (0/283) | 0% (0/283) | 170 | 0 |
| de→fr | C | **96% (271/283)** | 1% (3/283) | 1% (4/283) | 1% (2/283) | 1% (3/283) | 170 | 0 |
| de→fr | C-any | **83% (236/283)** | 1% (2/283) | 16% (45/283) | 0% (0/283) | 0% (0/283) | 170 | 0 |
| de→fr | D | **96% (271/283)** | 1% (4/283) | 1% (3/283) | 1% (2/283) | 1% (3/283) | 170 | 0 |
| fr→en | A | **94% (256/271)** | 4% (11/271) | 1% (4/271) | 0% (0/271) | 0% (0/271) | 170 | 0 |
| fr→en | B | **94% (255/271)** | 4% (11/271) | 2% (5/271) | 0% (0/271) | 0% (0/271) | 170 | 0 |
| fr→en | B-any | **81% (219/271)** | 1% (4/271) | 18% (48/271) | 0% (0/271) | 0% (0/271) | 170 | 0 |
| fr→en | C | **93% (252/271)** | 4% (12/271) | 3% (7/271) | 0% (0/271) | 0% (0/271) | 170 | 0 |
| fr→en | C-any | **76% (207/271)** | 3% (9/271) | 20% (55/271) | 0% (0/271) | 0% (0/271) | 170 | 0 |
| fr→en | D | **88% (239/271)** | 4% (11/271) | 8% (21/271) | 0% (0/271) | 0% (0/271) | 170 | 0 |
| fr→de | A | **89% (241/271)** | 4% (11/271) | 7% (19/271) | 0% (0/271) | 0% (0/271) | 170 | 0 |
| fr→de | B | **91% (246/271)** | 4% (12/271) | 5% (13/271) | 0% (0/271) | 0% (0/271) | 170 | 0 |
| fr→de | B-any | **82% (223/271)** | 2% (6/271) | 15% (42/271) | 0% (0/271) | 0% (0/271) | 170 | 0 |
| fr→de | C | **92% (249/271)** | 4% (11/271) | 4% (11/271) | 0% (0/271) | 0% (0/271) | 170 | 0 |
| fr→de | C-any | **85% (229/271)** | 3% (7/271) | 13% (35/271) | 0% (0/271) | 0% (0/271) | 170 | 0 |
| fr→de | D | **89% (242/271)** | 4% (12/271) | 6% (17/271) | 0% (0/271) | 0% (0/271) | 170 | 0 |
| pl→en | A | **94% (264/280)** | 3% (9/280) | 2% (7/280) | 0% (0/280) | 0% (0/280) | 170 | 0 |
| pl→en | B | **94% (264/280)** | 3% (9/280) | 2% (7/280) | 0% (0/280) | 0% (0/280) | 170 | 0 |
| pl→en | B-any | **80% (224/280)** | 1% (4/280) | 19% (52/280) | 0% (0/280) | 0% (0/280) | 170 | 0 |
| pl→en | C | **93% (261/280)** | 3% (9/280) | 4% (10/280) | 0% (0/280) | 0% (0/280) | 170 | 0 |
| pl→en | C-any | **76% (214/280)** | 2% (7/280) | 21% (59/280) | 0% (0/280) | 0% (0/280) | 170 | 0 |
| pl→en | D | **94% (264/280)** | 3% (9/280) | 2% (7/280) | 0% (0/280) | 0% (0/280) | 170 | 0 |
| pl→de | A | **90% (251/280)** | 2% (7/280) | 8% (22/280) | 0% (0/280) | 0% (0/280) | 170 | 0 |
| pl→de | B | **90% (253/280)** | 2% (7/280) | 7% (20/280) | 0% (0/280) | 0% (0/280) | 170 | 0 |
| pl→de | B-any | **80% (224/280)** | 2% (6/280) | 18% (50/280) | 0% (0/280) | 0% (0/280) | 170 | 0 |
| pl→de | C | **92% (257/280)** | 2% (7/280) | 6% (16/280) | 0% (0/280) | 0% (0/280) | 170 | 0 |
| pl→de | C-any | **82% (229/280)** | 1% (4/280) | 17% (47/280) | 0% (0/280) | 0% (0/280) | 170 | 0 |
| pl→de | D | **90% (251/280)** | 2% (7/280) | 8% (22/280) | 0% (0/280) | 0% (0/280) | 170 | 0 |

**All pairs:**

| pipeline | correct | ≈ partial | wrong | EN | none |
|---|---|---|---|---|---|
| A | **93% (1556/1668)** | 3% (47/1668) | 3% (57/1668) | 0% (2/1668) | 0% (6/1668) |
| B | **94% (1561/1668)** | 3% (47/1668) | 3% (52/1668) | 0% (2/1668) | 0% (6/1668) |
| B-any | **80% (1342/1668)** | 1% (24/1668) | 18% (302/1668) | 0% (0/1668) | 0% (0/1668) |
| C | **94% (1561/1668)** | 3% (47/1668) | 3% (52/1668) | 0% (2/1668) | 0% (6/1668) |
| C-any | **81% (1357/1668)** | 2% (35/1668) | 17% (276/1668) | 0% (0/1668) | 0% (0/1668) |
| D | **92% (1539/1668)** | 3% (48/1668) | 4% (73/1668) | 0% (2/1668) | 0% (6/1668) |

## Where a scan pipeline changed A's answer

| pair | change | objects |
|---|---|---|
| de→en | B: A correct → B correct | 189 |
| de→en | B: A misnamed → B misnamed | 38 |
| de→en | B: A partial → B partial | 1 |
| de→en | C: A correct → C correct | 198 |
| de→en | C: A correct → C wrong | 2 |
| de→en | C: A misnamed → C misnamed | 56 |
| de→en | C: A partial → C partial | 5 |
| de→en | C: A wrong → C wrong | 1 |
| de→en | D: A correct → D correct | 80 |
| de→en | D: A correct → D wrong | 1 |
| de→en | D: A misnamed → D misnamed | 27 |
| de→fr | B: A correct → B correct | 205 |
| de→fr | B: A correct → B wrong | 2 |
| de→fr | B: A misnamed → B misnamed | 54 |
| de→fr | B: A partial → B correct | 1 |
| de→fr | C: A correct → C correct | 198 |
| de→fr | C: A correct → C wrong | 2 |
| de→fr | C: A misnamed → C misnamed | 44 |
| de→fr | C: A partial → C correct | 1 |
| de→fr | C: A partial → C partial | 1 |
| de→fr | C: A wrong → C correct | 1 |
| de→fr | D: A correct → D correct | 99 |
| de→fr | D: A correct → D wrong | 1 |
| de→fr | D: A misnamed → D misnamed | 31 |
| de→fr | D: A wrong → D correct | 1 |
| fr→en | B: A correct → B correct | 181 |
| fr→en | B: A correct → B wrong | 1 |
| fr→en | B: A misnamed → B misnamed | 48 |
| fr→en | C: A correct → C correct | 173 |
| fr→en | C: A correct → C wrong | 4 |
| fr→en | C: A misnamed → C misnamed | 53 |
| fr→en | C: A partial → C partial | 5 |
| fr→en | C: A wrong → C partial | 1 |
| fr→en | C: A wrong → C wrong | 1 |
| fr→en | D: A correct → D correct | 91 |
| fr→en | D: A correct → D wrong | 17 |
| fr→en | D: A misnamed → D misnamed | 37 |
| fr→de | B: A correct → B correct | 201 |
| fr→de | B: A correct → B wrong | 1 |
| fr→de | B: A misnamed → B misnamed | 50 |
| fr→de | B: A wrong → B correct | 6 |
| fr→de | B: A wrong → B partial | 1 |
| fr→de | C: A correct → C correct | 191 |
| fr→de | C: A correct → C wrong | 1 |
| fr→de | C: A misnamed → C misnamed | 45 |
| fr→de | C: A partial → C partial | 2 |
| fr→de | C: A wrong → C correct | 9 |
| fr→de | C: A wrong → C wrong | 1 |
| fr→de | D: A correct → D correct | 103 |
| fr→de | D: A correct → D wrong | 2 |
| fr→de | D: A misnamed → D misnamed | 53 |
| fr→de | D: A wrong → D correct | 3 |
| fr→de | D: A wrong → D partial | 1 |
| fr→de | D: A wrong → D wrong | 3 |
| pl→en | B: A correct → B correct | 185 |
| pl→en | B: A correct → B wrong | 1 |
| pl→en | B: A misnamed → B misnamed | 47 |
| pl→en | B: A partial → B partial | 3 |
| pl→en | B: A wrong → B correct | 1 |
| pl→en | B: A wrong → B wrong | 1 |
| pl→en | C: A correct → C correct | 182 |
| pl→en | C: A correct → C wrong | 3 |
| pl→en | C: A misnamed → C misnamed | 49 |
| pl→en | C: A partial → C partial | 4 |
| pl→en | C: A wrong → C wrong | 1 |
| pl→en | D: A correct → D correct | 107 |
| pl→en | D: A correct → D wrong | 1 |
| pl→en | D: A misnamed → D misnamed | 25 |
| pl→en | D: A wrong → D correct | 1 |
| pl→de | B: A correct → B correct | 200 |
| pl→de | B: A correct → B wrong | 2 |
| pl→de | B: A misnamed → B misnamed | 51 |
| pl→de | B: A partial → B partial | 3 |
| pl→de | B: A wrong → B correct | 4 |
| pl→de | B: A wrong → B wrong | 4 |
| pl→de | C: A correct → C correct | 183 |
| pl→de | C: A correct → C wrong | 1 |
| pl→de | C: A misnamed → C misnamed | 45 |
| pl→de | C: A partial → C partial | 3 |
| pl→de | C: A wrong → C correct | 7 |
| pl→de | C: A wrong → C wrong | 4 |
| pl→de | D: A correct → D correct | 110 |
| pl→de | D: A misnamed → D misnamed | 30 |

## Ambiguous words (several Wiktionary senses)

| learning | names | ambiguous names | objects | ambiguous objects | senses differ in de (fr for de) |
|---|---|---|---|---|---|
| de | 152 | 40% (61/152) | 453 | 38% (174/453) | 32% (145/453) |
| fr | 145 | 42% (61/145) | 441 | 50% (221/441) | 44% (193/441) |
| pl | 149 | 39% (58/149) | 450 | 48% (215/450) | 39% (177/450) |

## Mirage's own naming (reference)

| learning | right (y) | vague | wrong (n) | unlabelled |
|---|---|---|---|---|
| de | 47% (214/453) | 15% (69/453) | 38% (170/453) | 0 |
| fr | 45% (200/441) | 16% (71/441) | 39% (170/441) | 0 |
| pl | 48% (217/450) | 14% (63/450) | 38% (170/450) | 0 |

## The second scan as a check on Mirage's naming

de, fr, pl objects; plain English second scan. How often the first name fits the object.

| second scan | objects | right (y) | vague | wrong (n) |
|---|---|---|---|---|
| agrees | 696 | 70% (486/696) | 11% (77/696) | 19% (133/696) |
| disagrees | 458 | 22% (103/458) | 24% (108/458) | 54% (247/458) |
| no box | 190 | 22% (42/190) | 9% (18/190) | 68% (130/190) |

## Latency per scan on the benchmark host

| scan | language | n | median | p90 |
|---|---|---|---|---|
| plain | de | 50 | 5.3 s | 8.5 s |
| plain | en | 50 | 5.2 s | 8.1 s |
| plain | fr | 50 | 5.3 s | 8.4 s |
| plain | pl | 50 | 5.6 s | 8.5 s |
| steered | en | 150 | 5.0 s | 8.1 s |
| steered | fr | 50 | 5.2 s | 8.4 s |
| steered | de | 100 | 5.1 s | 8.7 s |

## Extra scan cost

| pair | photos | B/C extra scans | D scans if every ambiguous word is tapped | objects needing D |
|---|---|---|---|---|
| de→en | 50 | 50 (one per photo) | 109 | 38% (174/453) |
| de→fr | 50 | 50 (one per photo) | 109 | 38% (174/453) |
| fr→en | 50 | 50 (one per photo) | 124 | 50% (221/441) |
| fr→de | 50 | 50 (one per photo) | 124 | 50% (221/441) |
| pl→en | 50 | 50 (one per photo) | 119 | 48% (215/450) |
| pl→de | 50 | 50 (one per photo) | 119 | 48% (215/450) |
