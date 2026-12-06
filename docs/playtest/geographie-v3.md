# Vallée v3 — vraie géographie comparée à la vallée v2

Fichier produit par `tools/playtest/carte_v2.gd` : mêmes robots, mêmes scénarios et mêmes règles sur la vallée v2 (celle des parties créées jusqu’ici) et la vallée v3 (« vraie géographie », Kévin 2026-12-06 : régions naturelles et île plus grande). Aucun coefficient ne change entre les deux colonnes : seuls le terrain, la qualité des cases et la place des sites diffèrent. La lecture des écarts est dans [Équilibrage · Vallée v3](../equilibrage.md#vallée-v3--vraie-géographie).

**Repris de la vallée v2.** Sièges, fermes et royaumes aux mêmes cases (Lunargent à 11 cases de Pandagart, chaque rivale à 22–35 cases des deux sièges) ; option 1A (forêt et colline au premier anneau, fer au deuxième, pour les deux sièges) ; option 6B (ambre en qualité 1, givre et foudre en qualité 2) ; rôles et pas des sites du plan 14 (repaire 3, ambre 5, foudre 6, givre 7), exacts pour les deux sièges.

**Nouveau.** Terrain et qualité lus dans la carte figée `scripts/territory_v3_relief.gd` (générateur `tools/geography/valley_v3_generator.gd`) ; berceau et sites des deux sièges en symétrie centrale, chacun dans son arrière-pays ; sites des royaumes recalculés sur le nouveau terrain.

## 1. Chemins, délais et efforts sur la carte neuve

Carte neuve à deux sièges, sans défense ni possession hors capitale et ferme. Marches : coûts d’entrée de `war_march.gd` (1 h en plaine à 3 h en montagne, eau infranchissable, cités du jeu traversées seulement à l’arrivée). « Avec fortin » quadruple l’entrée de la cible et de ses six voisines. Rattachement : `claim_effort` et pression d’une capitale à l’Académie II avec la population de départ.

| Mesure | Siège | Vallée v2 | Vallée v3 | Écart |
|---|---|---|---|---|
| Capitale | 1 · Pandagart | `0:0` | `0:0` | — |
| Caravane vers l’autre cité, aller | 1 · Pandagart | 167 s | 167 s | +0 % |
| Retour du transporteur | 1 · Pandagart | immédiat | immédiat | le surplus refusé rentre sans délai, l’envoi suivant n’attend pas |
| Premier anneau · effort médian | 1 · Pandagart | 40 | 40 | +0 % |
| Premier anneau · durée médiane | 1 · Pandagart | 41 s | 41 s | +0 % |
| Pillards des premières minutes | 1 · Pandagart | Bois des Lanternes `1:0` (foret) | Bois des Lanternes `1:0` (foret) | effort 40 → 40 |
| Repaire le plus proche · pas / marche / effort | 1 · Pandagart | 3 pas · 3 h 30 · 44 | 3 pas · 4 h 30 · 44 | +0 pas |
| Ambre le plus proche · pas / marche / effort | 1 · Pandagart | 5 pas · 7 h 00 · 48 | 5 pas · 7 h 30 · 48 | +0 pas |
| Foudre le plus proche · pas / marche / effort | 1 · Pandagart | 6 pas · 9 h 00 · 50 | 6 pas · 12 h 00 · 50 | +0 pas |
| Givre le plus proche · pas / marche / effort | 1 · Pandagart | 7 pas · 10 h 15 · 64 | 7 pas · 13 h 00 · 64 | +0 pas |
| Vivres ordinaire · pas du plus proche / gisements à ≤ 3 pas | 1 · Pandagart | 1 pas `-1:1` · 7 | 1 pas `0:-1` · 7 | +0 pas |
| Bois ordinaire · pas du plus proche / gisements à ≤ 3 pas | 1 · Pandagart | 1 pas `1:0` · 11 | 1 pas `1:0` · 15 | +0 pas |
| Pierre ordinaire · pas du plus proche / gisements à ≤ 3 pas | 1 · Pandagart | 1 pas `1:-1` · 11 | 1 pas `1:-1` · 7 | +0 pas |
| Fer ordinaire · pas du plus proche / gisements à ≤ 3 pas | 1 · Pandagart | 2 pas `0:-2` · 4 | 2 pas `1:-2` · 4 | +0 pas |
| Cristaux ordinaire · pas du plus proche / gisements à ≤ 3 pas | 1 · Pandagart | 4 pas `4:0` · 0 | 4 pas `2:-4` · 0 | +0 pas |
| Herbes ordinaire · pas du plus proche / gisements à ≤ 3 pas | 1 · Pandagart | 2 pas `0:2` · 1 | 2 pas `0:-2` · 2 | +0 pas |
| Marche vers l’autre capitale | 1 · Pandagart | 11 pas · 12 h 30 (fortin 18 h 30) | 11 pas · 12 h 30 (fortin 21 h 30) | +0 % |
| Cité du jeu la plus proche par marche | 1 · Pandagart | Brumelac · 22 pas · 26 h 00 | Brumelac · 22 pas · 28 h 30 | +10 % |
| Influence de départ | 1 · Pandagart | 1 / 4 | 1 / 4 | — |
| Capitale | 2 · Lunargent | `-8:-3` | `-8:-3` | — |
| Caravane vers l’autre cité, aller | 2 · Lunargent | 167 s | 167 s | +0 % |
| Retour du transporteur | 2 · Lunargent | immédiat | immédiat | le surplus refusé rentre sans délai, l’envoi suivant n’attend pas |
| Premier anneau · effort médian | 2 · Lunargent | 40 | 40 | +0 % |
| Premier anneau · durée médiane | 2 · Lunargent | 41 s | 41 s | +0 % |
| Pillards des premières minutes | 2 · Lunargent | Plaine · -7, -3 `-7:-3` (plaine) | Forêt · -7, -3 `-7:-3` (foret) | effort 40 → 40 |
| Repaire le plus proche · pas / marche / effort | 2 · Lunargent | 3 pas · 3 h 30 · 44 | 3 pas · 4 h 30 · 44 | +0 pas |
| Ambre le plus proche · pas / marche / effort | 2 · Lunargent | 5 pas · 6 h 00 · 48 | 5 pas · 7 h 30 · 48 | +0 pas |
| Foudre le plus proche · pas / marche / effort | 2 · Lunargent | 6 pas · 8 h 30 · 50 | 6 pas · 11 h 00 · 50 | +0 pas |
| Givre le plus proche · pas / marche / effort | 2 · Lunargent | 7 pas · 11 h 15 · 64 | 7 pas · 12 h 00 · 64 | +0 pas |
| Vivres ordinaire · pas du plus proche / gisements à ≤ 3 pas | 2 · Lunargent | 1 pas `-7:-3` · 11 | 1 pas `-8:-4` · 7 | +0 pas |
| Bois ordinaire · pas du plus proche / gisements à ≤ 3 pas | 2 · Lunargent | 1 pas `-9:-3` · 1 | 1 pas `-7:-3` · 15 | +0 pas |
| Pierre ordinaire · pas du plus proche / gisements à ≤ 3 pas | 2 · Lunargent | 1 pas `-7:-4` · 1 | 1 pas `-7:-4` · 7 | +0 pas |
| Fer ordinaire · pas du plus proche / gisements à ≤ 3 pas | 2 · Lunargent | 2 pas `-8:-5` · 1 | 2 pas `-9:-1` · 4 | +0 pas |
| Cristaux ordinaire · pas du plus proche / gisements à ≤ 3 pas | 2 · Lunargent | 9 pas `-17:0` · 0 | 4 pas `-10:1` · 0 | -5 pas |
| Herbes ordinaire · pas du plus proche / gisements à ≤ 3 pas | 2 · Lunargent | 1 pas `-8:-4` · 21 | 2 pas `-7:-2` · 2 | +1 pas |
| Marche vers l’autre capitale | 2 · Lunargent | 11 pas · 13 h 30 (fortin 23 h 30) | 11 pas · 12 h 30 (fortin 21 h 30) | -7 % |
| Cité du jeu la plus proche par marche | 2 · Lunargent | Haut-Regain · 25 pas · 29 h 00 | Haut-Regain · 26 pas · 36 h 00 | +24 % |
| Influence de départ | 2 · Lunargent | 1 / 4 | 1 / 4 | — |

### Marches vers les six cités du jeu

| Depuis | Cité | Vallée v2 | Vallée v3 |
|---|---|---|---|
| Pandagart | Clairval | 36 pas · 43 h 00 · fortin 52 h 00 | 35 pas · 56 h 30 · fortin 62 h 30 |
| Pandagart | Cendrecime | 32 pas · 38 h 00 · fortin 47 h 00 | 30 pas · 45 h 00 · fortin 51 h 00 |
| Pandagart | Silexbourg | 29 pas · 38 h 45 · fortin 44 h 45 | 30 pas · 34 h 30 · fortin 40 h 30 |
| Pandagart | Brumelac | 22 pas · 26 h 00 · fortin 35 h 15 | 22 pas · 28 h 30 · fortin 34 h 30 |
| Pandagart | Val-du-Cerf | 33 pas · 34 h 30 · fortin 40 h 30 | 25 pas · 33 h 15 · fortin 39 h 15 |
| Pandagart | Haut-Regain | 32 pas · 37 h 30 · fortin 43 h 30 | 32 pas · 44 h 15 · fortin 50 h 15 |
| Lunargent | Clairval | 28 pas · 33 h 30 · fortin 42 h 30 | 25 pas · 45 h 30 · fortin 51 h 30 |
| Lunargent | Cendrecime | 22 pas · 33 h 15 · fortin 42 h 15 | 22 pas · 39 h 45 · fortin 45 h 45 |
| Lunargent | Silexbourg | 29 pas · 41 h 45 · fortin 47 h 45 | 30 pas · 42 h 00 · fortin 48 h 00 |
| Lunargent | Brumelac | 31 pas · 38 h 30 · fortin 47 h 45 | 32 pas · 40 h 30 · fortin 46 h 30 |
| Lunargent | Val-du-Cerf | 41 pas · 45 h 00 · fortin 51 h 00 | 36 pas · 45 h 45 · fortin 51 h 45 |
| Lunargent | Haut-Regain | 25 pas · 29 h 00 · fortin 35 h 00 | 26 pas · 36 h 00 · fortin 42 h 00 |

## 2. Cités du jeu sans joueur actif

Expansion quotidienne de `bot_cities.gd` sur la carte neuve, sièges limités à leur capitale et leur ferme. Cellule : terres hors capitale / essences tenues.

| Cité | Géographie | J1 | J7 | J14 | J30 | J45 | Premier contact avec un siège |
|---|---|---:|---:|---:|---:|---:|---|
| Brumelac | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 | aucun à J45 |
| Brumelac | Vallée v3 | 1 / 0 | 7 / 1 | 14 / 2 | 18 / 3 | 18 / 3 | aucun à J45 |
| Cendrecime | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 | aucun à J45 |
| Cendrecime | Vallée v3 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 | aucun à J45 |
| Clairval | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 2 | 18 / 3 | 18 / 3 | aucun à J45 |
| Clairval | Vallée v3 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 | aucun à J45 |
| Haut-Regain | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 | aucun à J45 |
| Haut-Regain | Vallée v3 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 | aucun à J45 |
| Silexbourg | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 | aucun à J45 |
| Silexbourg | Vallée v3 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 | aucun à J45 |
| Val-du-Cerf | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 | aucun à J45 |
| Val-du-Cerf | Vallée v3 | 1 / 0 | 7 / 1 | 14 / 2 | 18 / 3 | 18 / 3 | aucun à J45 |

## 3. Protocole J1 → J45

Mêmes robots, mêmes heures et même pas de simulation (×1000, sonde toutes les 15 min) sur les deux géographies. Scénarios :

- **miroir** — Les deux sièges jouent (profil Couple, visites à 0/4/10/14 h et 1/6/11/15 h).
- **absent-1** — Siège 1 absent de J7 à J30, serveur relancé depuis sa sauvegarde au retour.
- **absent-2** — Siège 2 absent de J7 à J30, serveur relancé depuis sa sauvegarde au retour.
- **solo** — Solo Prudent : un seul siège, les sites du second bassin restent libres.

### Bilan J30 — médiane [min–max] des trois parties à deux

Stocks à la capitale puis production horaire (gisements compris), par siège et par matière. Un tiret signale une matière jamais produite dans aucune des trois parties.

| Stock J30 | Siège | Vallée v2 | Vallée v3 | Écart des médianes |
|---|---|---|---|---:|
| Vivres | 1 | 4916 [3073–4916] | 4916 [3073–4916] | +0 % |
| Vivres | 2 | 4916 [3073–4916] | 4916 [3073–4916] | +0 % |
| Bois | 1 | 19661 [12289–19661] | 19661 [12289–19661] | +0 % |
| Bois | 2 | 19661 [12289–19661] | 19661 [12289–19661] | +0 % |
| Herbes | 1 | 15729 [9831–15729] | 15729 [9831–15729] | +0 % |
| Herbes | 2 | 15729 [9831–15729] | 15729 [9831–15729] | +0 % |
| Pierre | 1 | 12452 [7783–12452] | 12452 [7783–12452] | +0 % |
| Pierre | 2 | 12452 [7783–12452] | 12452 [7783–12452] | +0 % |
| Écus | 1 | 9176 [5735–9176] | 9176 [5735–9176] | +0 % |
| Écus | 2 | 9176 [5735–9176] | 9176 [5735–9176] | +0 % |
| Cristaux | 1 | 3933 [2458–3933] | 3933 [2458–3933] | +0 % |
| Cristaux | 2 | 3933 [2458–3933] | 3933 [2458–3933] | +0 % |
| Fer | 1 | 656 [410–656] | 656 [410–656] | +0 % |
| Fer | 2 | 656 [410–656] | 656 [410–656] | +0 % |
| Ambre | 1 | 11 [0–11] | 10 [0–10] | -5 % |
| Ambre | 2 | 9.76 [0.00–9.76] | 9.96 [0.00–9.96] | +2 % |
| Givre | 1 | 105 [0–105] | 105 [0–105] | -0 % |
| Givre | 2 | 104 [0–104] | 105 [0–105] | +1 % |
| Foudre | 1 | 101 [0–101] | 98 [0–98] | -3 % |
| Foudre | 2 | 105 [0–105] | 96 [0–96] | -8 % |

| Production J30 /h | Siège | Vallée v2 | Vallée v3 | Écart des médianes |
|---|---|---|---|---:|
| Vivres | 1 | 192 [132–192] | 180 [120–180] | -6 % |
| Vivres | 2 | 200 [140–200] | 210 [150–210] | +5 % |
| Bois | 1 | 732 [442–732] | 732 [442–732] | +0 % |
| Bois | 2 | 710 [421–710] | 732 [442–732] | +3 % |
| Herbes | 1 | 532 [276–532] | 532 [276–532] | +0 % |
| Herbes | 2 | 545 [286–545] | 532 [276–532] | -2 % |
| Pierre | 1 | 269 [195–269] | 306 [230–306] | +14 % |
| Pierre | 2 | 324 [230–324] | 269 [195–269] | -17 % |
| Écus | 1 | 131 [77–131] | 131 [77–131] | +0 % |
| Écus | 2 | 131 [77–131] | 131 [77–131] | +0 % |
| Cristaux | 1 | 90 [39–90] | 78 [39–78] | -13 % |
| Cristaux | 2 | 85 [39–85] | 90 [39–90] | +7 % |
| Fer | 1 | 10 [10–10] | 40 [20–40] | +300 % |
| Fer | 2 | 10 [10–10] | 25 [25–25] | +150 % |
| Ambre | 1 | 0.04 [0.00–0.04] | 0.04 [0.00–0.04] | +0 % |
| Ambre | 2 | 0.04 [0.00–0.04] | 0.04 [0.00–0.04] | +0 % |
| Givre | 1 | 0.24 [0.00–0.24] | 0.24 [0.00–0.24] | +0 % |
| Givre | 2 | 0.24 [0.00–0.24] | 0.24 [0.00–0.24] | +0 % |
| Foudre | 1 | 0.24 [0.00–0.24] | 0.24 [0.00–0.24] | +0 % |
| Foudre | 2 | 0.24 [0.00–0.24] | 0.24 [0.00–0.24] | +0 % |

### Terres, influence et filons à J30

| Mesure | Siège | Vallée v2 | Vallée v3 |
|---|---|---|---|
| Académie | 1 | 5.00 [4.00–5.00] | 5.00 [4.00–5.00] |
| Académie | 2 | 5.00 [4.00–5.00] | 5.00 [4.00–5.00] |
| Habitants | 1 | 106 [68–106] | 106 [68–106] |
| Habitants | 2 | 106 [68–106] | 106 [68–106] |
| Cases tenues | 1 | 33 [11–33] | 26 [11–26] |
| Cases tenues | 2 | 28 [13–28] | 33 [11–33] |
| Capacité d’influence | 1 | 150 [89–150] | 107 [81–107] |
| Capacité d’influence | 2 | 107 [86–107] | 107 [86–107] |
| Cases instables | 1 | 0.00 [0.00–0.00] | 0.00 [0.00–0.00] |
| Cases instables | 2 | 0.00 [0.00–0.00] | 0.00 [0.00–0.00] |
| Bourgs | 1 | 4.00 [4.00–4.00] | 4.00 [4.00–4.00] |
| Bourgs | 2 | 4.00 [4.00–4.00] | 4.00 [4.00–4.00] |
| Habitants sur les gisements | 1 | 27 [22–27] | 31 [22–31] |
| Habitants sur les gisements | 2 | 29 [22–29] | 27 [22–27] |

### Progression par scénario

| Géographie | Scénario | Siège | Recherches J30 / J45 | Académie 5 | Titre de Maître | Forge | Caravanes envoyées |
|---|---|---|---|---:|---:|---:|---:|
| Vallée v2 | miroir | 1 | 12 / 15 | J12.6 | J11.5 | 1 | 3 |
| Vallée v2 | miroir | 2 | 12 / 15 | J12.7 | J10.5 | 0 | 2 |
| Vallée v2 | absent-1 | 1 | 6 / 11 | J35.6 | J34.5 | 0 | 3 |
| Vallée v2 | absent-1 | 2 | 12 / 15 | J12.7 | J10.5 | 0 | 2 |
| Vallée v2 | absent-2 | 1 | 12 / 15 | J12.6 | J11.5 | 1 | 3 |
| Vallée v2 | absent-2 | 2 | 6 / 11 | J35.7 | J33.8 | 0 | 2 |
| Vallée v2 | solo | 1 | 12 / 15 | J12.6 | J11.8 | 1 | 0 |
| Vallée v3 | miroir | 1 | 12 / 15 | J12.6 | J12.3 | 1 | 2 |
| Vallée v3 | miroir | 2 | 12 / 15 | J12.7 | J12.4 | 1 | 2 |
| Vallée v3 | absent-1 | 1 | 6 / 11 | J35.6 | J35.3 | 0 | 2 |
| Vallée v3 | absent-1 | 2 | 12 / 15 | J12.7 | J12.4 | 1 | 2 |
| Vallée v3 | absent-2 | 1 | 12 / 15 | J12.6 | J12.3 | 1 | 2 |
| Vallée v3 | absent-2 | 2 | 6 / 11 | J35.7 | J35.4 | 0 | 2 |
| Vallée v3 | solo | 1 | 12 / 15 | J12.6 | J11.8 | 1 | 0 |

### Premières dates (jour simulé, médiane des trois parties à deux)

| Étape | Siège | Vallée v2 | Vallée v3 | Écart |
|---|---|---|---|---:|
| Premier rattachement | 1 | J0.00 | J0.00 | +0.00 j |
| Premier rattachement | 2 | J0.04 | J0.04 | +0.00 j |
| Première ferme construite | 1 | J6.01 | jamais | perdu en v3 |
| Première ferme construite | 2 | J8.26 | J5.47 | -2.79 j |
| Première scierie | 1 | J0.43 | J0.43 | +0.00 j |
| Première scierie | 2 | J0.64 | J0.64 | +0.00 j |
| Première carrière | 1 | J0.01 | J0.01 | +0.00 j |
| Première carrière | 2 | J0.47 | J0.47 | +0.00 j |
| Pillards au camp | 1 | J0.59 | J0.59 | +0.00 j |
| Pillards au camp | 2 | J1.26 | J1.26 | +0.00 j |
| Pillards chassés | 1 | jamais | jamais | — |
| Pillards chassés | 2 | jamais | jamais | — |
| Premier bourg | 1 | J1.01 | J1.59 | +0.58 j |
| Premier bourg | 2 | J2.47 | J2.05 | -0.42 j |
| Première caravane vers l’autre cité | 1 | J0.17 | J0.17 | +0.00 j |
| Première caravane vers l’autre cité | 2 | J0.04 | J0.04 | +0.00 j |
| Premier filon tenu | 1 | J6.59 | J7.43 | +0.83 j |
| Premier filon tenu | 2 | J7.05 | J7.26 | +0.21 j |
| Premier filon exploité | 1 | J7.01 | J7.59 | +0.58 j |
| Premier filon exploité | 2 | J7.26 | J7.47 | +0.21 j |
| Ambre exploité | 1 | J9.43 | J10.01 | +0.58 j |
| Ambre exploité | 2 | J10.47 | J10.26 | -0.21 j |
| Givre exploité | 1 | J7.01 | J7.59 | +0.58 j |
| Givre exploité | 2 | J7.64 | J7.47 | -0.17 j |
| Foudre exploitée | 1 | J9.59 | J10.18 | +0.58 j |
| Foudre exploitée | 2 | J7.26 | J10.47 | +3.21 j |
| Production de fer | 1 | J3.01 | J1.01 | -2.00 j |
| Production de fer | 2 | J1.26 | J0.47 | -0.79 j |
| Production d’ambre | 1 | J9.43 | J10.01 | +0.58 j |
| Production d’ambre | 2 | J10.47 | J10.26 | -0.21 j |
| Production de givre | 1 | J7.01 | J7.59 | +0.58 j |
| Production de givre | 2 | J7.64 | J7.47 | -0.17 j |
| Production de foudre | 1 | J9.59 | J10.18 | +0.58 j |
| Production de foudre | 2 | J7.26 | J10.47 | +3.21 j |

### Cités du jeu pendant la partie miroir

Terres hors capitale / essences tenues.

| Cité | Géographie | J1 | J7 | J14 | J30 | J45 |
|---|---|---:|---:|---:|---:|---:|
| Brumelac | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 |
| Brumelac | Vallée v3 | 1 / 0 | 7 / 1 | 14 / 2 | 18 / 3 | 18 / 3 |
| Cendrecime | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 |
| Cendrecime | Vallée v3 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 |
| Clairval | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 2 | 18 / 3 | 18 / 3 |
| Clairval | Vallée v3 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 |
| Haut-Regain | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 |
| Haut-Regain | Vallée v3 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 |
| Silexbourg | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 |
| Silexbourg | Vallée v3 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 |
| Val-du-Cerf | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 |
| Val-du-Cerf | Vallée v3 | 1 / 0 | 7 / 1 | 14 / 2 | 18 / 3 | 18 / 3 |

### Contacts, frontières et raids

| Géographie | Scénario | Premiers contacts (cité · siège · jour) | Raids des cités du jeu |
|---|---|---|---|
| Vallée v2 | miroir | aucun | aucun |
| Vallée v2 | absent-1 | aucun | aucun |
| Vallée v2 | absent-2 | aucun | aucun |
| Vallée v2 | solo | aucun | aucun |
| Vallée v3 | miroir | aucun | aucun |
| Vallée v3 | absent-1 | aucun | aucun |
| Vallée v3 | absent-2 | aucun | aucun |
| Vallée v3 | solo | aucun | aucun |

### Absence, reconnexion et reprise du serveur

| Géographie | Scénario | Siège absent | Bilan au retour | Reprise du serveur |
|---|---|---|---|---|
| Vallée v2 | absent-1 | 1 (J7 → J30) | Menaces et pénuries (10), Variation des réserves (1) · action proposée : Voir le bourg | J30 · vallee-2 · état identique |
| Vallée v2 | absent-2 | 2 (J7 → J30) | Menaces et pénuries (20), Variation des réserves (1), Territoires (5) · action proposée : Voir le bourg | J30 · vallee-2 · état identique |
| Vallée v3 | absent-1 | 1 (J7 → J30) | Menaces et pénuries (13), Variation des réserves (1), Territoires (4) · action proposée : Voir le bourg | J30 · vallee-3 · état identique |
| Vallée v3 | absent-2 | 2 (J7 → J30) | Menaces et pénuries (20), Variation des réserves (1), Territoires (5) · action proposée : Voir le bourg | J30 · vallee-3 · état identique |

### Relevés détaillés par scénario

#### Vallée v2 · miroir

Écarts de règles : 0.

| Siège | Jour | Acad. | Terres / capacité | Instables | Filons | Vivres | Bois | Herbes | Pierre | Écus | Cristaux | Fer | Ambre | Givre | Foudre |
|---|---:|---:|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1 | 2 | 4 / 16 | 0 | — | 844 | 2316 | 1785 | 462 | 5 | 165 | 0 | 0 | 0 | 0 |
| 1 | 7 | 4 | 11 / 89 | 0 | Givre | 3073 | 12289 | 9831 | 7783 | 5697 | 2458 | 410 | 0 | 0 | 0 |
| 1 | 14 | 5 | 25 / 101 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 7963 | 3933 | 656 | 3 | 29 | 9 |
| 1 | 30 | 5 | 33 / 150 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 11 | 105 | 101 |
| 1 | 45 | 5 | 33 / 151 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15741 | 10040 | 9176 | 3933 | 656 | 1 | 105 | 98 |
| 2 | 1 | 1 | 4 / 11 | 0 | — | 750 | 2090 | 1206 | 221 | 5 | 1 | 0 | 0 | 0 | 0 |
| 2 | 7 | 4 | 13 / 86 | 0 | — | 3073 | 12289 | 9831 | 7783 | 4852 | 2160 | 410 | 0 | 0 | 0 |
| 2 | 14 | 5 | 26 / 98 | 0 | Foudre, Givre, Ambre | 4916 | 19661 | 15729 | 12452 | 7983 | 3933 | 656 | 2 | 24 | 23 |
| 2 | 30 | 5 | 28 / 107 | 0 | Foudre, Givre, Ambre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 10 | 104 | 105 |
| 2 | 45 | 5 | 28 / 107 | 0 | Foudre, Givre, Ambre | 4916 | 19661 | 15735 | 11512 | 9176 | 3933 | 656 | 16 | 105 | 97 |

#### Vallée v2 · absent-1

Écarts de règles : 0.

| Siège | Jour | Acad. | Terres / capacité | Instables | Filons | Vivres | Bois | Herbes | Pierre | Écus | Cristaux | Fer | Ambre | Givre | Foudre |
|---|---:|---:|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1 | 2 | 4 / 16 | 0 | — | 844 | 2316 | 1785 | 462 | 5 | 165 | 0 | 0 | 0 | 0 |
| 1 | 7 | 4 | 11 / 89 | 0 | Givre | 3073 | 12289 | 9831 | 7783 | 5697 | 2458 | 410 | 0 | 0 | 0 |
| 1 | 14 | 4 | 11 / 89 | 0 | Givre | 3073 | 12289 | 9831 | 7783 | 5735 | 2458 | 410 | 0 | 0 | 0 |
| 1 | 30 | 4 | 11 / 89 | 0 | Givre | 3073 | 12289 | 9831 | 7783 | 5735 | 2458 | 410 | 0 | 0 | 0 |
| 1 | 45 | 5 | 33 / 147 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 3 | 75 | 55 |
| 2 | 1 | 1 | 4 / 11 | 0 | — | 750 | 2090 | 1206 | 221 | 5 | 1 | 0 | 0 | 0 | 0 |
| 2 | 7 | 4 | 13 / 86 | 0 | — | 3073 | 12289 | 9831 | 7783 | 4852 | 2160 | 410 | 0 | 0 | 0 |
| 2 | 14 | 5 | 26 / 98 | 0 | Foudre, Givre, Ambre | 4916 | 19661 | 15729 | 12452 | 7983 | 3933 | 656 | 2 | 24 | 23 |
| 2 | 30 | 5 | 28 / 107 | 0 | Foudre, Givre, Ambre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 10 | 104 | 105 |
| 2 | 45 | 5 | 28 / 107 | 0 | Foudre, Givre, Ambre | 4916 | 19661 | 15735 | 11512 | 9176 | 3933 | 656 | 16 | 105 | 97 |

#### Vallée v2 · absent-2

Écarts de règles : 0.

| Siège | Jour | Acad. | Terres / capacité | Instables | Filons | Vivres | Bois | Herbes | Pierre | Écus | Cristaux | Fer | Ambre | Givre | Foudre |
|---|---:|---:|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1 | 2 | 4 / 16 | 0 | — | 844 | 2316 | 1785 | 462 | 5 | 165 | 0 | 0 | 0 | 0 |
| 1 | 7 | 4 | 11 / 89 | 0 | Givre | 3073 | 12289 | 9831 | 7783 | 5697 | 2458 | 410 | 0 | 0 | 0 |
| 1 | 14 | 5 | 25 / 101 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 7963 | 3933 | 656 | 3 | 29 | 9 |
| 1 | 30 | 5 | 33 / 150 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 11 | 105 | 101 |
| 1 | 45 | 5 | 33 / 151 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15741 | 10040 | 9176 | 3933 | 656 | 1 | 105 | 98 |
| 2 | 1 | 1 | 4 / 11 | 0 | — | 750 | 2090 | 1206 | 221 | 5 | 1 | 0 | 0 | 0 | 0 |
| 2 | 7 | 4 | 13 / 86 | 0 | — | 3073 | 12289 | 9831 | 7783 | 4852 | 2160 | 410 | 0 | 0 | 0 |
| 2 | 14 | 4 | 13 / 86 | 0 | — | 3073 | 12289 | 9831 | 7783 | 5735 | 2458 | 410 | 0 | 0 | 0 |
| 2 | 30 | 4 | 13 / 86 | 0 | — | 3073 | 12289 | 9831 | 7783 | 5735 | 2458 | 410 | 0 | 0 | 0 |
| 2 | 45 | 5 | 28 / 105 | 0 | Foudre, Givre, Ambre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 2 | 66 | 68 |

#### Vallée v2 · solo

Écarts de règles : 0.

| Siège | Jour | Acad. | Terres / capacité | Instables | Filons | Vivres | Bois | Herbes | Pierre | Écus | Cristaux | Fer | Ambre | Givre | Foudre |
|---|---:|---:|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1 | 1 | 4 / 13 | 0 | — | 750 | 2390 | 1887 | 545 | 0 | 121 | 0 | 0 | 0 | 0 |
| 1 | 7 | 4 | 11 / 89 | 0 | Givre | 3073 | 12289 | 9843 | 7783 | 5620 | 2458 | 410 | 0 | 5 | 0 |
| 1 | 14 | 5 | 26 / 102 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 7824 | 3933 | 656 | 4 | 35 | 8 |
| 1 | 30 | 5 | 35 / 157 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 11 | 105 | 100 |
| 1 | 45 | 5 | 35 / 159 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 1 | 105 | 101 |

#### Vallée v3 · miroir

Écarts de règles : 0.

| Siège | Jour | Acad. | Terres / capacité | Instables | Filons | Vivres | Bois | Herbes | Pierre | Écus | Cristaux | Fer | Ambre | Givre | Foudre |
|---|---:|---:|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1 | 2 | 4 / 16 | 0 | — | 844 | 2316 | 1785 | 502 | 5 | 165 | 0 | 0 | 0 | 0 |
| 1 | 7 | 4 | 11 / 86 | 0 | — | 3073 | 12289 | 9831 | 7783 | 5697 | 2458 | 410 | 0 | 0 | 0 |
| 1 | 14 | 5 | 25 / 98 | 0 | Givre, Ambre, Foudre | 4913 | 19661 | 15729 | 12452 | 7824 | 3933 | 656 | 3 | 24 | 6 |
| 1 | 30 | 5 | 26 / 107 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 10 | 105 | 98 |
| 1 | 45 | 5 | 26 / 107 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15751 | 12452 | 9176 | 3933 | 656 | 1 | 105 | 105 |
| 2 | 1 | 1 | 4 / 11 | 0 | — | 750 | 1961 | 1075 | 522 | 5 | 1 | 100 | 0 | 0 | 0 |
| 2 | 7 | 4 | 11 / 86 | 0 | — | 3073 | 12289 | 9831 | 7783 | 4852 | 2160 | 410 | 0 | 0 | 0 |
| 2 | 14 | 5 | 24 / 98 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 7717 | 3933 | 656 | 3 | 26 | 4 |
| 2 | 30 | 5 | 33 / 107 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 10 | 105 | 96 |
| 2 | 45 | 5 | 33 / 107 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15732 | 11572 | 9176 | 3933 | 656 | 0 | 105 | 105 |

#### Vallée v3 · absent-1

Écarts de règles : 0.

| Siège | Jour | Acad. | Terres / capacité | Instables | Filons | Vivres | Bois | Herbes | Pierre | Écus | Cristaux | Fer | Ambre | Givre | Foudre |
|---|---:|---:|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1 | 2 | 4 / 16 | 0 | — | 844 | 2316 | 1785 | 502 | 5 | 165 | 0 | 0 | 0 | 0 |
| 1 | 7 | 4 | 11 / 86 | 0 | — | 3073 | 12289 | 9831 | 7783 | 5697 | 2458 | 410 | 0 | 0 | 0 |
| 1 | 14 | 4 | 11 / 86 | 0 | — | 3073 | 12289 | 9831 | 7783 | 5735 | 2458 | 410 | 0 | 0 | 0 |
| 1 | 30 | 4 | 11 / 81 | 0 | — | 3073 | 12289 | 9831 | 7783 | 5735 | 2458 | 410 | 0 | 0 | 0 |
| 1 | 45 | 5 | 26 / 105 | 0 | Givre, Ambre, Foudre | 4916 | 19676 | 15739 | 12452 | 9176 | 3933 | 656 | 2 | 69 | 50 |
| 2 | 1 | 1 | 4 / 11 | 0 | — | 750 | 1961 | 1075 | 522 | 5 | 1 | 100 | 0 | 0 | 0 |
| 2 | 7 | 4 | 11 / 86 | 0 | — | 3073 | 12289 | 9831 | 7783 | 4852 | 2160 | 410 | 0 | 0 | 0 |
| 2 | 14 | 5 | 24 / 98 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 7717 | 3933 | 656 | 3 | 26 | 4 |
| 2 | 30 | 5 | 33 / 107 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 10 | 105 | 96 |
| 2 | 45 | 5 | 33 / 107 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15732 | 11572 | 9176 | 3933 | 656 | 0 | 105 | 105 |

#### Vallée v3 · absent-2

Écarts de règles : 0.

| Siège | Jour | Acad. | Terres / capacité | Instables | Filons | Vivres | Bois | Herbes | Pierre | Écus | Cristaux | Fer | Ambre | Givre | Foudre |
|---|---:|---:|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1 | 2 | 4 / 16 | 0 | — | 844 | 2316 | 1785 | 502 | 5 | 165 | 0 | 0 | 0 | 0 |
| 1 | 7 | 4 | 11 / 86 | 0 | — | 3073 | 12289 | 9831 | 7783 | 5697 | 2458 | 410 | 0 | 0 | 0 |
| 1 | 14 | 5 | 25 / 98 | 0 | Givre, Ambre, Foudre | 4913 | 19661 | 15729 | 12452 | 7824 | 3933 | 656 | 3 | 24 | 6 |
| 1 | 30 | 5 | 26 / 107 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 10 | 105 | 98 |
| 1 | 45 | 5 | 26 / 107 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15751 | 12452 | 9176 | 3933 | 656 | 1 | 105 | 105 |
| 2 | 1 | 1 | 4 / 11 | 0 | — | 750 | 1961 | 1075 | 522 | 5 | 1 | 100 | 0 | 0 | 0 |
| 2 | 7 | 4 | 11 / 86 | 0 | — | 3073 | 12289 | 9831 | 7783 | 4852 | 2160 | 410 | 0 | 0 | 0 |
| 2 | 14 | 4 | 11 / 86 | 0 | — | 3073 | 12289 | 9831 | 7783 | 5735 | 2458 | 410 | 0 | 0 | 0 |
| 2 | 30 | 4 | 11 / 86 | 0 | — | 3073 | 12289 | 9831 | 7783 | 5735 | 2458 | 410 | 0 | 0 | 0 |
| 2 | 45 | 5 | 33 / 105 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 2 | 69 | 50 |

#### Vallée v3 · solo

Écarts de règles : 0.

| Siège | Jour | Acad. | Terres / capacité | Instables | Filons | Vivres | Bois | Herbes | Pierre | Écus | Cristaux | Fer | Ambre | Givre | Foudre |
|---|---:|---:|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1 | 1 | 4 / 13 | 0 | — | 750 | 2390 | 1887 | 545 | 0 | 121 | 0 | 0 | 0 | 0 |
| 1 | 7 | 4 | 12 / 86 | 0 | — | 3073 | 12289 | 9843 | 7783 | 5620 | 2458 | 410 | 0 | 0 | 0 |
| 1 | 14 | 5 | 26 / 98 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 7824 | 3933 | 656 | 3 | 26 | 8 |
| 1 | 30 | 5 | 26 / 107 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 11 | 105 | 100 |
| 1 | 45 | 5 | 26 / 107 | 0 | Givre, Ambre, Foudre | 4916 | 19673 | 15751 | 12452 | 9176 | 3933 | 656 | 1 | 105 | 98 |

## 4. Alertes par siège et par matière

- Siège 2 · Foudre exploitée : retard systématique en vallée v3 (médiane J10.5 contre J7.3).
- Siège 2 · Production de foudre : retard systématique en vallée v3 (médiane J10.5 contre J7.3).
