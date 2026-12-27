# Translation benchmark

Mirage `4249a0f7515272ff`, 50 photos (`images.txt`), glossary `glossary-20261226b`. Boxes are paired at IoU ≥ 0.5. Main languages are ones Mirage writes, so the second scan is in the main language itself.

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
| de→en | 487 | 24% (115/487) | 25% (120/487) | 26% (126/487) | 27% (132/487) |
| de→fr | 487 | 15% (72/487) | 16% (76/487) | 21% (101/487) | 22% (106/487) |
| fr→en | 473 | 20% (96/473) | 22% (102/473) | 24% (112/473) | 26% (123/473) |
| fr→de | 473 | 11% (54/473) | 12% (57/473) | 23% (110/473) | 24% (115/473) |
| pl→en | 460 | 22% (100/460) | 22% (103/460) | 25% (115/460) | 26% (119/460) |
| pl→de | 460 | 15% (67/460) | 15% (68/460) | 26% (119/460) | 27% (124/460) |

## Name agreement (matched boxes whose second-scan name is one of the word's senses)

| pair | plain scan (B) | steered scan (C) | tap scan (D, ambiguous only) |
|---|---|---|---|
| de→en | 59% (219/372) | 65% (234/361) | 66% (109/164) |
| de→fr | 67% (277/415) | 66% (254/386) | 75% (132/175) |
| fr→en | 59% (224/377) | 60% (215/361) | 73% (132/182) |
| fr→de | 64% (268/419) | 63% (228/363) | 77% (158/204) |
| pl→en | 55% (197/360) | 66% (227/345) | 75% (135/180) |
| pl→de | 60% (237/393) | 54% (183/341) | 77% (150/194) |

## Where each pipeline ends

`scan` = the second scan's name was used; the rest are PR #12's fallback levels.

| pair | pipeline | scan | exact | base | head | en | lookup |
|---|---|---|---|---|---|---|---|
| de→en | A | 0% (0/487) | 88% (428/487) | 8% (40/487) | 4% (18/487) | 0% (0/487) | 0% (1/487) |
| de→en | B | 45% (219/487) | 44% (213/487) | 8% (38/487) | 3% (16/487) | 0% (0/487) | 0% (1/487) |
| de→en | B-any | 76% (372/487) | 22% (105/487) | 1% (7/487) | 1% (3/487) | 0% (0/487) | 0% (0/487) |
| de→en | C | 48% (234/487) | 43% (209/487) | 6% (29/487) | 3% (14/487) | 0% (0/487) | 0% (1/487) |
| de→en | C-any | 74% (361/487) | 23% (110/487) | 2% (11/487) | 1% (5/487) | 0% (0/487) | 0% (0/487) |
| de→en | D | 22% (109/487) | 67% (325/487) | 7% (34/487) | 4% (18/487) | 0% (0/487) | 0% (1/487) |
| de→fr | A | 0% (0/487) | 87% (426/487) | 8% (40/487) | 4% (18/487) | 0% (2/487) | 0% (1/487) |
| de→fr | B | 57% (277/487) | 35% (171/487) | 5% (23/487) | 3% (13/487) | 0% (2/487) | 0% (1/487) |
| de→fr | B-any | 85% (415/487) | 13% (61/487) | 1% (6/487) | 1% (5/487) | 0% (0/487) | 0% (0/487) |
| de→fr | C | 52% (254/487) | 39% (189/487) | 5% (24/487) | 3% (17/487) | 0% (2/487) | 0% (1/487) |
| de→fr | C-any | 79% (386/487) | 17% (82/487) | 3% (15/487) | 1% (3/487) | 0% (1/487) | 0% (0/487) |
| de→fr | D | 27% (132/487) | 65% (316/487) | 4% (18/487) | 4% (18/487) | 0% (2/487) | 0% (1/487) |
| fr→en | A | 0% (0/473) | 89% (421/473) | 4% (19/473) | 6% (30/473) | 0% (0/473) | 1% (3/473) |
| fr→en | B | 47% (224/473) | 42% (201/473) | 4% (18/473) | 6% (27/473) | 0% (0/473) | 1% (3/473) |
| fr→en | B-any | 80% (377/473) | 19% (91/473) | 1% (3/473) | 0% (2/473) | 0% (0/473) | 0% (0/473) |
| fr→en | C | 45% (215/473) | 45% (213/473) | 3% (16/473) | 5% (26/473) | 0% (0/473) | 1% (3/473) |
| fr→en | C-any | 76% (361/473) | 22% (106/473) | 1% (4/473) | 0% (2/473) | 0% (0/473) | 0% (0/473) |
| fr→en | D | 28% (132/473) | 62% (293/473) | 3% (15/473) | 6% (30/473) | 0% (0/473) | 1% (3/473) |
| fr→de | A | 0% (0/473) | 89% (421/473) | 4% (19/473) | 6% (30/473) | 0% (0/473) | 1% (3/473) |
| fr→de | B | 57% (268/473) | 36% (172/473) | 1% (4/473) | 5% (26/473) | 0% (0/473) | 1% (3/473) |
| fr→de | B-any | 89% (419/473) | 11% (54/473) | 0% (0/473) | 0% (0/473) | 0% (0/473) | 0% (0/473) |
| fr→de | C | 48% (228/473) | 44% (207/473) | 2% (8/473) | 6% (27/473) | 0% (0/473) | 1% (3/473) |
| fr→de | C-any | 77% (363/473) | 21% (98/473) | 1% (3/473) | 2% (9/473) | 0% (0/473) | 0% (0/473) |
| fr→de | D | 33% (158/473) | 59% (278/473) | 1% (4/473) | 6% (30/473) | 0% (0/473) | 1% (3/473) |
| pl→en | A | 0% (0/460) | 89% (409/460) | 3% (13/460) | 7% (33/460) | 0% (0/460) | 1% (5/460) |
| pl→en | B | 43% (197/460) | 47% (218/460) | 3% (12/460) | 6% (28/460) | 0% (0/460) | 1% (5/460) |
| pl→en | B-any | 78% (360/460) | 20% (90/460) | 1% (5/460) | 1% (5/460) | 0% (0/460) | 0% (0/460) |
| pl→en | C | 49% (227/460) | 43% (197/460) | 2% (10/460) | 5% (21/460) | 0% (0/460) | 1% (5/460) |
| pl→en | C-any | 75% (345/460) | 22% (103/460) | 1% (6/460) | 1% (4/460) | 0% (0/460) | 0% (2/460) |
| pl→en | D | 29% (135/460) | 61% (281/460) | 1% (6/460) | 7% (33/460) | 0% (0/460) | 1% (5/460) |
| pl→de | A | 0% (0/460) | 89% (409/460) | 3% (13/460) | 7% (33/460) | 0% (0/460) | 1% (5/460) |
| pl→de | B | 52% (237/460) | 40% (184/460) | 1% (6/460) | 6% (28/460) | 0% (0/460) | 1% (5/460) |
| pl→de | B-any | 85% (393/460) | 13% (62/460) | 0% (2/460) | 1% (3/460) | 0% (0/460) | 0% (0/460) |
| pl→de | C | 40% (183/460) | 51% (236/460) | 1% (6/460) | 7% (30/460) | 0% (0/460) | 1% (5/460) |
| pl→de | C-any | 74% (341/460) | 22% (100/460) | 1% (5/460) | 3% (13/460) | 0% (0/460) | 0% (1/460) |
| pl→de | D | 33% (150/460) | 59% (271/460) | 0% (1/460) | 7% (33/460) | 0% (0/460) | 1% (5/460) |

## Correctness against the reference set

Of objects Mirage named right or vaguely (`misnamed` are Mirage's own errors, scored apart). Plurals are folded (sneakers = sneaker); `≈ partial` is a head answer the card marks ≈. `EN` = the English stand-in where another language was wanted; `none` = only Look up.

| pair | pipeline | correct | ≈ partial | wrong | EN | none | misnamed | unlabelled |
|---|---|---|---|---|---|---|---|---|
| de→en | A | **95% (231/243)** | 2% (6/243) | 2% (6/243) | 0% (0/243) | 0% (0/243) | 244 | 0 |
| de→en | B | **95% (230/243)** | 3% (7/243) | 2% (6/243) | 0% (0/243) | 0% (0/243) | 244 | 0 |
| de→en | B-any | **77% (188/243)** | 3% (7/243) | 20% (48/243) | 0% (0/243) | 0% (0/243) | 244 | 0 |
| de→en | C | **94% (229/243)** | 2% (6/243) | 3% (8/243) | 0% (0/243) | 0% (0/243) | 244 | 0 |
| de→en | C-any | **74% (180/243)** | 2% (5/243) | 24% (58/243) | 0% (0/243) | 0% (0/243) | 244 | 0 |
| de→en | D | **94% (229/243)** | 2% (6/243) | 3% (8/243) | 0% (0/243) | 0% (0/243) | 244 | 0 |
| de→fr | A | **95% (231/243)** | 2% (6/243) | 2% (4/243) | 1% (2/243) | 0% (0/243) | 244 | 0 |
| de→fr | B | **94% (229/243)** | 2% (6/243) | 2% (6/243) | 1% (2/243) | 0% (0/243) | 244 | 0 |
| de→fr | B-any | **77% (186/243)** | 2% (6/243) | 21% (51/243) | 0% (0/243) | 0% (0/243) | 244 | 0 |
| de→fr | C | **93% (225/243)** | 2% (5/243) | 5% (11/243) | 1% (2/243) | 0% (0/243) | 244 | 0 |
| de→fr | C-any | **77% (188/243)** | 0% (1/243) | 22% (53/243) | 0% (1/243) | 0% (0/243) | 244 | 0 |
| de→fr | D | **93% (225/243)** | 2% (6/243) | 4% (10/243) | 1% (2/243) | 0% (0/243) | 244 | 0 |
| fr→en | A | **93% (240/258)** | 3% (9/258) | 2% (6/258) | 0% (0/258) | 1% (3/258) | 215 | 0 |
| fr→en | B | **93% (240/258)** | 3% (9/258) | 2% (6/258) | 0% (0/258) | 1% (3/258) | 215 | 0 |
| fr→en | B-any | **75% (194/258)** | 3% (9/258) | 21% (55/258) | 0% (0/258) | 0% (0/258) | 215 | 0 |
| fr→en | C | **91% (236/258)** | 3% (9/258) | 4% (10/258) | 0% (0/258) | 1% (3/258) | 215 | 0 |
| fr→en | C-any | **73% (189/258)** | 2% (4/258) | 25% (65/258) | 0% (0/258) | 0% (0/258) | 215 | 0 |
| fr→en | D | **87% (224/258)** | 3% (9/258) | 9% (22/258) | 0% (0/258) | 1% (3/258) | 215 | 0 |
| fr→de | A | **92% (237/258)** | 3% (8/258) | 4% (10/258) | 0% (0/258) | 1% (3/258) | 215 | 0 |
| fr→de | B | **90% (232/258)** | 3% (8/258) | 6% (15/258) | 0% (0/258) | 1% (3/258) | 215 | 0 |
| fr→de | B-any | **74% (192/258)** | 3% (7/258) | 23% (59/258) | 0% (0/258) | 0% (0/258) | 215 | 0 |
| fr→de | C | **92% (238/258)** | 3% (8/258) | 3% (9/258) | 0% (0/258) | 1% (3/258) | 215 | 0 |
| fr→de | C-any | **73% (188/258)** | 3% (7/258) | 24% (63/258) | 0% (0/258) | 0% (0/258) | 215 | 0 |
| fr→de | D | **91% (236/258)** | 3% (8/258) | 4% (11/258) | 0% (0/258) | 1% (3/258) | 215 | 0 |
| pl→en | A | **90% (225/249)** | 5% (12/249) | 4% (10/249) | 0% (0/249) | 1% (2/249) | 211 | 0 |
| pl→en | B | **90% (225/249)** | 5% (12/249) | 4% (10/249) | 0% (0/249) | 1% (2/249) | 211 | 0 |
| pl→en | B-any | **77% (192/249)** | 3% (8/249) | 20% (49/249) | 0% (0/249) | 0% (0/249) | 211 | 0 |
| pl→en | C | **90% (223/249)** | 5% (13/249) | 4% (11/249) | 0% (0/249) | 1% (2/249) | 211 | 0 |
| pl→en | C-any | **76% (190/249)** | 3% (8/249) | 20% (51/249) | 0% (0/249) | 0% (0/249) | 211 | 0 |
| pl→en | D | **90% (225/249)** | 5% (13/249) | 4% (9/249) | 0% (0/249) | 1% (2/249) | 211 | 0 |
| pl→de | A | **91% (226/249)** | 5% (12/249) | 4% (9/249) | 0% (0/249) | 1% (2/249) | 211 | 0 |
| pl→de | B | **91% (227/249)** | 4% (11/249) | 4% (9/249) | 0% (0/249) | 1% (2/249) | 211 | 0 |
| pl→de | B-any | **79% (196/249)** | 2% (5/249) | 19% (48/249) | 0% (0/249) | 0% (0/249) | 211 | 0 |
| pl→de | C | **92% (228/249)** | 5% (13/249) | 2% (6/249) | 0% (0/249) | 1% (2/249) | 211 | 0 |
| pl→de | C-any | **72% (180/249)** | 4% (9/249) | 24% (60/249) | 0% (0/249) | 0% (0/249) | 211 | 0 |
| pl→de | D | **90% (224/249)** | 5% (13/249) | 4% (10/249) | 0% (0/249) | 1% (2/249) | 211 | 0 |

**All pairs:**

| pipeline | correct | ≈ partial | wrong | EN | none |
|---|---|---|---|---|---|
| A | **93% (1390/1500)** | 4% (53/1500) | 3% (45/1500) | 0% (2/1500) | 1% (10/1500) |
| B | **92% (1383/1500)** | 4% (53/1500) | 3% (52/1500) | 0% (2/1500) | 1% (10/1500) |
| B-any | **77% (1148/1500)** | 3% (42/1500) | 21% (310/1500) | 0% (0/1500) | 0% (0/1500) |
| C | **92% (1379/1500)** | 4% (54/1500) | 4% (55/1500) | 0% (2/1500) | 1% (10/1500) |
| C-any | **74% (1115/1500)** | 2% (34/1500) | 23% (350/1500) | 0% (1/1500) | 0% (0/1500) |
| D | **91% (1363/1500)** | 4% (55/1500) | 5% (70/1500) | 0% (2/1500) | 1% (10/1500) |

## Where a scan pipeline changed A's answer

| pair | change | objects |
|---|---|---|
| de→en | B: A correct → B correct | 131 |
| de→en | B: A correct → B partial | 1 |
| de→en | B: A misnamed → B misnamed | 85 |
| de→en | B: A partial → B partial | 2 |
| de→en | C: A correct → C correct | 144 |
| de→en | C: A correct → C wrong | 2 |
| de→en | C: A misnamed → C misnamed | 86 |
| de→en | C: A partial → C partial | 2 |
| de→en | D: A correct → D correct | 66 |
| de→en | D: A correct → D wrong | 2 |
| de→en | D: A misnamed → D misnamed | 41 |
| de→fr | B: A correct → B correct | 157 |
| de→fr | B: A correct → B wrong | 2 |
| de→fr | B: A misnamed → B misnamed | 115 |
| de→fr | B: A partial → B partial | 2 |
| de→fr | B: A wrong → B wrong | 1 |
| de→fr | C: A correct → C correct | 143 |
| de→fr | C: A correct → C wrong | 7 |
| de→fr | C: A misnamed → C misnamed | 101 |
| de→fr | C: A partial → C wrong | 1 |
| de→fr | C: A wrong → C correct | 1 |
| de→fr | C: A wrong → C wrong | 1 |
| de→fr | D: A correct → D correct | 71 |
| de→fr | D: A correct → D wrong | 6 |
| de→fr | D: A misnamed → D misnamed | 54 |
| de→fr | D: A wrong → D wrong | 1 |
| fr→en | B: A correct → B correct | 138 |
| fr→en | B: A misnamed → B misnamed | 83 |
| fr→en | B: A partial → B partial | 2 |
| fr→en | B: A wrong → B wrong | 1 |
| fr→en | C: A correct → C correct | 141 |
| fr→en | C: A correct → C wrong | 4 |
| fr→en | C: A misnamed → C misnamed | 67 |
| fr→en | C: A partial → C partial | 2 |
| fr→en | C: A wrong → C wrong | 1 |
| fr→en | D: A correct → D correct | 75 |
| fr→en | D: A correct → D wrong | 16 |
| fr→en | D: A misnamed → D misnamed | 39 |
| fr→en | D: A wrong → D wrong | 2 |
| fr→de | B: A correct → B correct | 151 |
| fr→de | B: A correct → B wrong | 6 |
| fr→de | B: A misnamed → B misnamed | 105 |
| fr→de | B: A partial → B partial | 1 |
| fr→de | B: A partial → B wrong | 1 |
| fr→de | B: A wrong → B correct | 1 |
| fr→de | B: A wrong → B partial | 1 |
| fr→de | B: A wrong → B wrong | 2 |
| fr→de | C: A correct → C correct | 145 |
| fr→de | C: A misnamed → C misnamed | 80 |
| fr→de | C: A partial → C correct | 1 |
| fr→de | C: A partial → C partial | 1 |
| fr→de | C: A wrong → C partial | 1 |
| fr→de | D: A correct → D correct | 97 |
| fr→de | D: A correct → D wrong | 1 |
| fr→de | D: A misnamed → D misnamed | 59 |
| fr→de | D: A wrong → D wrong | 1 |
| pl→en | B: A correct → B correct | 140 |
| pl→en | B: A misnamed → B misnamed | 53 |
| pl→en | B: A partial → B partial | 4 |
| pl→en | C: A correct → C correct | 142 |
| pl→en | C: A correct → C partial | 1 |
| pl→en | C: A correct → C wrong | 1 |
| pl→en | C: A misnamed → C misnamed | 74 |
| pl→en | C: A partial → C partial | 7 |
| pl→en | C: A wrong → C wrong | 2 |
| pl→en | D: A correct → D correct | 88 |
| pl→en | D: A correct → D partial | 1 |
| pl→en | D: A correct → D wrong | 1 |
| pl→en | D: A misnamed → D misnamed | 43 |
| pl→en | D: A wrong → D correct | 2 |
| pl→de | B: A correct → B correct | 141 |
| pl→de | B: A correct → B wrong | 6 |
| pl→de | B: A misnamed → B misnamed | 81 |
| pl→de | B: A partial → B correct | 1 |
| pl→de | B: A partial → B partial | 2 |
| pl→de | B: A wrong → B correct | 6 |
| pl→de | C: A correct → C correct | 120 |
| pl→de | C: A correct → C partial | 1 |
| pl→de | C: A correct → C wrong | 2 |
| pl→de | C: A misnamed → C misnamed | 53 |
| pl→de | C: A partial → C partial | 2 |
| pl→de | C: A wrong → C correct | 5 |
| pl→de | D: A correct → D correct | 90 |
| pl→de | D: A correct → D partial | 1 |
| pl→de | D: A correct → D wrong | 1 |
| pl→de | D: A misnamed → D misnamed | 58 |

## Ambiguous words (several Wiktionary senses)

| learning | names | ambiguous names | objects | ambiguous objects | senses differ in de (fr for de) |
|---|---|---|---|---|---|
| de | 169 | 40% (67/169) | 487 | 40% (193/487) | 30% (147/487) |
| fr | 145 | 43% (63/145) | 473 | 51% (242/473) | 45% (215/473) |
| pl | 155 | 41% (63/155) | 460 | 48% (219/460) | 41% (190/460) |

## Mirage's own naming (reference)

| learning | right (y) | vague | wrong (n) | unlabelled |
|---|---|---|---|---|
| de | 37% (178/487) | 13% (65/487) | 50% (244/487) | 0 |
| fr | 38% (179/473) | 17% (79/473) | 45% (215/473) | 0 |
| pl | 37% (172/460) | 17% (77/460) | 46% (211/460) | 0 |

## The second scan as a check on Mirage's naming

de, fr, pl objects; plain English second scan. How often the first name fits the object.

| second scan | objects | right (y) | vague | wrong (n) |
|---|---|---|---|---|
| agrees | 640 | 50% (320/640) | 15% (99/640) | 35% (221/640) |
| disagrees | 469 | 29% (137/469) | 16% (74/469) | 55% (258/469) |
| no box | 311 | 23% (72/311) | 15% (48/311) | 61% (191/311) |

## Latency per scan on the benchmark host

| scan | language | n | median | p90 |
|---|---|---|---|---|
| plain | de | 50 | 5.1 s | 5.5 s |
| plain | en | 50 | 5.0 s | 5.3 s |
| plain | fr | 50 | 5.1 s | 5.5 s |
| plain | pl | 50 | 5.3 s | 5.5 s |
| steered | en | 150 | 5.2 s | 7.6 s |
| steered | fr | 50 | 5.4 s | 8.0 s |
| steered | de | 100 | 5.2 s | 6.1 s |

## Extra scan cost

| pair | photos | B/C extra scans | D scans if every ambiguous word is tapped | objects needing D |
|---|---|---|---|---|
| de→en | 50 | 50 (one per photo) | 116 | 40% (193/487) |
| de→fr | 50 | 50 (one per photo) | 116 | 40% (193/487) |
| fr→en | 50 | 50 (one per photo) | 140 | 51% (242/473) |
| fr→de | 50 | 50 (one per photo) | 140 | 51% (242/473) |
| pl→en | 50 | 50 (one per photo) | 128 | 48% (219/460) |
| pl→de | 50 | 50 (one per photo) | 128 | 48% (219/460) |
