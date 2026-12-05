# Carte v2 — équilibre comparé des deux géographies

Fichier produit par `tools/playtest/carte_v2.gd` (lot 6 de la carte v2). Les mesures lisent les règles actuelles sans en changer aucune. Les propositions chiffrées et les arbitrages attendus sont dans [Équilibrage · Carte v2](../equilibrage.md#carte-v2--écarts-entre-les-deux-géographies).

**Appliqué : écart n° 1, option A** (Kévin, 2026-12-05). Le profil `vallee-2` donne à Lunargent une forêt `-9:-3` et une colline `-7:-4` au premier anneau et une montagne à fer `-8:-5` au deuxième, toutes de qualité 2 (`V2_TERRAIN`, `scripts/territory_map.gd`). Tous les relevés de la vallée v2 ci-dessous les incluent ; la géographie historique ne change pas.

**Appliqué : écart n° 6, option B** (Kévin, 2026-12-05). Dans le profil `vallee-2`, les huit filons d’ambre passent en qualité 1 (0,04 /h par poste au lieu de 0,08, un poste de base au lieu de deux) ; givre et foudre restent en qualité 2 (`V2_ESSENCE_GRADE`, `scripts/territory_map.gd`). Tous les relevés de la vallée v2 ci-dessous l’incluent. Son effet sur le titre de Maître et la proposition suivante sont dans [Équilibrage · écart n° 6](../equilibrage.md#carte-v2--écarts-entre-les-deux-géographies).

## 1. Chemins, délais et efforts sur la carte neuve

Carte neuve à deux sièges, sans défense ni possession hors capitale et ferme. Marches : coûts d’entrée de `war_march.gd` (1 h en plaine à 3 h en montagne, eau infranchissable, cités du jeu traversées seulement à l’arrivée). « Avec fortin » quadruple l’entrée de la cible et de ses six voisines. Rattachement : `claim_effort` et pression d’une capitale à l’Académie II avec la population de départ.

| Mesure | Siège | Historique | Vallée v2 | Écart |
|---|---|---|---|---|
| Capitale | 1 · Pandagart | `0:0` | `0:0` | — |
| Caravane vers l’autre cité, aller | 1 · Pandagart | 104 s | 167 s | +61 % |
| Retour du transporteur | 1 · Pandagart | immédiat | immédiat | le surplus refusé rentre sans délai, l’envoi suivant n’attend pas |
| Premier anneau · effort médian | 1 · Pandagart | 40 | 40 | +0 % |
| Premier anneau · durée médiane | 1 · Pandagart | 41 s | 41 s | +0 % |
| Pillards des premières minutes | 1 · Pandagart | Bois des Lanternes `1:0` (foret) | Bois des Lanternes `1:0` (foret) | effort 40 → 40 |
| Repaire le plus proche · pas / marche / effort | 1 · Pandagart | 2 pas · 3 h 00 · 42 · partagé | 3 pas · 3 h 30 · 44 | +1 pas |
| Ambre le plus proche · pas / marche / effort | 1 · Pandagart | 8 pas · 10 h 15 · 54 · partagé | 5 pas · 7 h 00 · 48 | -3 pas |
| Foudre le plus proche · pas / marche / effort | 1 · Pandagart | 14 pas · 22 h 00 · 66 · partagé | 6 pas · 9 h 00 · 50 | -8 pas |
| Givre le plus proche · pas / marche / effort | 1 · Pandagart | 9 pas · 17 h 45 · 66 · partagé | 7 pas · 10 h 15 · 64 | -2 pas |
| Vivres ordinaire · pas du plus proche / gisements à ≤ 3 pas | 1 · Pandagart | 1 pas `-1:1` · 5 | 1 pas `-1:1` · 7 | +0 pas |
| Bois ordinaire · pas du plus proche / gisements à ≤ 3 pas | 1 · Pandagart | 1 pas `1:0` · 11 | 1 pas `1:0` · 11 | +0 pas |
| Pierre ordinaire · pas du plus proche / gisements à ≤ 3 pas | 1 · Pandagart | 1 pas `1:-1` · 11 | 1 pas `1:-1` · 11 | +0 pas |
| Fer ordinaire · pas du plus proche / gisements à ≤ 3 pas | 1 · Pandagart | 2 pas `0:-2` · 4 | 2 pas `0:-2` · 4 | +0 pas |
| Cristaux ordinaire · pas du plus proche / gisements à ≤ 3 pas | 1 · Pandagart | 4 pas `4:0` · 0 | 4 pas `4:0` · 0 | +0 pas |
| Herbes ordinaire · pas du plus proche / gisements à ≤ 3 pas | 1 · Pandagart | 2 pas `0:2` · 1 | 2 pas `0:2` · 1 | +0 pas |
| Marche vers l’autre capitale | 1 · Pandagart | 4 pas · 5 h 00 (fortin 14 h 00) | 11 pas · 12 h 30 (fortin 18 h 30) | +150 % |
| Cité du jeu la plus proche par marche | 1 · Pandagart | Cendrecime · 2 pas · 3 h 00 | Brumelac · 22 pas · 26 h 00 | +767 % |
| Influence de départ | 1 · Pandagart | 1 / 4 | 1 / 4 | — |
| Capitale | 2 · Lunargent | `2:2` | `-8:-3` | — |
| Caravane vers l’autre cité, aller | 2 · Lunargent | 104 s | 167 s | +61 % |
| Retour du transporteur | 2 · Lunargent | immédiat | immédiat | le surplus refusé rentre sans délai, l’envoi suivant n’attend pas |
| Premier anneau · effort médian | 2 · Lunargent | 40 | 40 | +0 % |
| Premier anneau · durée médiane | 2 · Lunargent | 41 s | 41 s | +0 % |
| Pillards des premières minutes | 2 · Lunargent | Colline · 3, 2 `3:2` (colline) | Plaine · -7, -3 `-7:-3` (plaine) | effort 40 → 40 |
| Repaire le plus proche · pas / marche / effort | 2 · Lunargent | 2 pas · 2 h 30 · 42 · partagé | 3 pas · 3 h 30 · 44 | +1 pas |
| Ambre le plus proche · pas / marche / effort | 2 · Lunargent | 8 pas · 11 h 30 · 54 · partagé | 5 pas · 6 h 00 · 48 | -3 pas |
| Foudre le plus proche · pas / marche / effort | 2 · Lunargent | 14 pas · 20 h 45 · 66 · partagé | 6 pas · 8 h 30 · 50 | -8 pas |
| Givre le plus proche · pas / marche / effort | 2 · Lunargent | 8 pas · 13 h 45 · 66 · partagé | 7 pas · 11 h 15 · 64 | -1 pas |
| Vivres ordinaire · pas du plus proche / gisements à ≤ 3 pas | 2 · Lunargent | 1 pas `2:1` · 3 | 1 pas `-7:-3` · 11 | +0 pas |
| Bois ordinaire · pas du plus proche / gisements à ≤ 3 pas | 2 · Lunargent | 1 pas `1:3` · 13 | 1 pas `-9:-3` · 1 | +0 pas |
| Pierre ordinaire · pas du plus proche / gisements à ≤ 3 pas | 2 · Lunargent | 1 pas `3:2` · 11 | 1 pas `-7:-4` · 1 | +0 pas |
| Fer ordinaire · pas du plus proche / gisements à ≤ 3 pas | 2 · Lunargent | 3 pas `4:-1` · 1 | 2 pas `-8:-5` · 1 | -1 pas |
| Cristaux ordinaire · pas du plus proche / gisements à ≤ 3 pas | 2 · Lunargent | 1 pas `3:1` · 4 | 9 pas `-17:0` · 0 | +8 pas |
| Herbes ordinaire · pas du plus proche / gisements à ≤ 3 pas | 2 · Lunargent | 2 pas `0:2` · 2 | 1 pas `-8:-4` · 21 | -1 pas |
| Marche vers l’autre capitale | 2 · Lunargent | 4 pas · 5 h 00 (fortin 14 h 00) | 11 pas · 13 h 30 (fortin 23 h 30) | +170 % |
| Cité du jeu la plus proche par marche | 2 · Lunargent | Cendrecime · 5 pas · 6 h 30 | Haut-Regain · 25 pas · 29 h 00 | +346 % |
| Influence de départ | 2 · Lunargent | 1 / 4 | 1 / 4 | — |

### Marches vers les six cités du jeu

| Depuis | Cité | Historique | Vallée v2 |
|---|---|---|---|
| Pandagart | Clairval | 3 pas · 4 h 30 · fortin 12 h 00 | 36 pas · 43 h 00 · fortin 52 h 00 |
| Pandagart | Cendrecime | 2 pas · 3 h 00 · fortin 12 h 00 | 32 pas · 38 h 00 · fortin 47 h 00 |
| Pandagart | Silexbourg | 16 pas · 23 h 15 · fortin 35 h 15 | 29 pas · 38 h 45 · fortin 44 h 45 |
| Pandagart | Brumelac | 23 pas · 24 h 45 · fortin 30 h 45 | 22 pas · 26 h 00 · fortin 35 h 15 |
| Pandagart | Val-du-Cerf | 19 pas · 20 h 30 · fortin 26 h 30 | 33 pas · 34 h 30 · fortin 40 h 30 |
| Pandagart | Haut-Regain | 12 pas · 16 h 00 · fortin 22 h 00 | 32 pas · 37 h 30 · fortin 43 h 30 |
| Lunargent | Clairval | 7 pas · 8 h 30 · fortin 16 h 00 | 28 pas · 33 h 30 · fortin 42 h 30 |
| Lunargent | Cendrecime | 5 pas · 6 h 30 · fortin 12 h 30 | 22 pas · 33 h 15 · fortin 42 h 15 |
| Lunargent | Silexbourg | 17 pas · 24 h 15 · fortin 36 h 15 | 29 pas · 41 h 45 · fortin 47 h 45 |
| Lunargent | Brumelac | 19 pas · 20 h 45 · fortin 26 h 45 | 31 pas · 38 h 30 · fortin 47 h 45 |
| Lunargent | Val-du-Cerf | 17 pas · 17 h 45 · fortin 23 h 45 | 41 pas · 45 h 00 · fortin 51 h 00 |
| Lunargent | Haut-Regain | 16 pas · 18 h 30 · fortin 24 h 30 | 25 pas · 29 h 00 · fortin 35 h 00 |

## 2. Cités du jeu sans joueur actif

Expansion quotidienne de `bot_cities.gd` sur la carte neuve, sièges limités à leur capitale et leur ferme. Cellule : terres hors capitale / essences tenues.

| Cité | Géographie | J1 | J7 | J14 | J30 | J45 | Premier contact avec un siège |
|---|---|---:|---:|---:|---:|---:|---|
| Brumelac | Historique | 1 / 0 | 7 / 0 | 14 / 1 | 18 / 1 | 18 / 1 | aucun à J45 |
| Brumelac | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 | aucun à J45 |
| Cendrecime | Historique | 1 / 0 | 7 / 1 | 14 / 1 | 18 / 1 | 18 / 1 | J9 · siège 1 |
| Cendrecime | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 | aucun à J45 |
| Clairval | Historique | 1 / 0 | 7 / 1 | 14 / 2 | 18 / 2 | 18 / 2 | aucun à J45 |
| Clairval | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 2 | 18 / 3 | 18 / 3 | aucun à J45 |
| Haut-Regain | Historique | 1 / 0 | 7 / 1 | 14 / 2 | 18 / 2 | 18 / 2 | aucun à J45 |
| Haut-Regain | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 | aucun à J45 |
| Silexbourg | Historique | 1 / 0 | 7 / 2 | 14 / 4 | 18 / 5 | 18 / 5 | aucun à J45 |
| Silexbourg | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 | aucun à J45 |
| Val-du-Cerf | Historique | 1 / 0 | 7 / 0 | 14 / 0 | 18 / 0 | 18 / 0 | aucun à J45 |
| Val-du-Cerf | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 | aucun à J45 |

## 3. Protocole J1 → J45

Mêmes robots, mêmes heures et même pas de simulation (×1000, sonde toutes les 15 min) sur les deux géographies. Scénarios :

- **miroir** — Les deux sièges jouent (profil Couple, visites à 0/4/10/14 h et 1/6/11/15 h).
- **absent-1** — Siège 1 absent de J7 à J30, serveur relancé depuis sa sauvegarde au retour.
- **absent-2** — Siège 2 absent de J7 à J30, serveur relancé depuis sa sauvegarde au retour.
- **solo** — Solo Prudent : un seul siège, les sites du second bassin restent libres.

### Bilan J30 — médiane [min–max] des trois parties à deux

Stocks à la capitale puis production horaire (gisements compris), par siège et par matière. Un tiret signale une matière jamais produite dans aucune des trois parties.

| Stock J30 | Siège | Historique | Vallée v2 | Écart des médianes |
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
| Ambre | 1 | 0.00 [0.00–0.00] | 11 [0–11] | nouveau |
| Ambre | 2 | 0.00 [0.00–0.00] | 11 [0–11] | nouveau |
| Givre | 1 | 88 [0–88] | 105 [0–105] | +20 % |
| Givre | 2 | 105 [0–105] | 104 [0–104] | -1 % |
| Foudre | 1 | 68 [0–68] | 101 [0–101] | +49 % |
| Foudre | 2 | 0 [0–35] | 105 [0–105] | nouveau |

| Production J30 /h | Siège | Historique | Vallée v2 | Écart des médianes |
|---|---|---|---|---:|
| Vivres | 1 | 180 [120–180] | 192 [132–192] | +7 % |
| Vivres | 2 | 252 [158–258] | 200 [140–200] | -21 % |
| Bois | 1 | 702 [442–702] | 732 [442–732] | +4 % |
| Bois | 2 | 623 [399–657] | 710 [421–710] | +14 % |
| Herbes | 1 | 532 [276–532] | 532 [276–532] | +0 % |
| Herbes | 2 | 517 [276–532] | 545 [286–545] | +5 % |
| Pierre | 1 | 299 [223–299] | 269 [195–269] | -10 % |
| Pierre | 2 | 332 [254–350] | 324 [230–324] | -2 % |
| Écus | 1 | 131 [77–131] | 131 [77–131] | +0 % |
| Écus | 2 | 122 [77–131] | 131 [77–131] | +7 % |
| Cristaux | 1 | 87 [39–87] | 90 [39–90] | +3 % |
| Cristaux | 2 | 72 [39–82] | 85 [39–85] | +18 % |
| Fer | 1 | 29 [20–29] | 10 [10–10] | -66 % |
| Fer | 2 | 10 [10–10] | 10 [10–10] | +0 % |
| Ambre | 1 | 0.00 [0.00–0.00] | 0.04 [0.00–0.04] | nouveau |
| Ambre | 2 | 0.00 [0.00–0.00] | 0.04 [0.00–0.04] | nouveau |
| Givre | 1 | 0.24 [0.00–0.24] | 0.24 [0.00–0.24] | +0 % |
| Givre | 2 | 0.48 [0.00–0.48] | 0.24 [0.00–0.24] | -50 % |
| Foudre | 1 | 0.24 [0.00–0.24] | 0.24 [0.00–0.24] | +0 % |
| Foudre | 2 | 0.00 [0.00–0.24] | 0.24 [0.00–0.24] | nouveau |

### Terres, influence et filons à J30

| Mesure | Siège | Historique | Vallée v2 |
|---|---|---|---|
| Académie | 1 | 5.00 [4.00–5.00] | 5.00 [4.00–5.00] |
| Académie | 2 | 5.00 [4.00–5.00] | 5.00 [4.00–5.00] |
| Habitants | 1 | 106 [68–106] | 106 [68–106] |
| Habitants | 2 | 106 [68–106] | 106 [68–106] |
| Cases tenues | 1 | 51 [12–55] | 33 [11–33] |
| Cases tenues | 2 | 50 [12–59] | 28 [13–28] |
| Capacité d’influence | 1 | 92 [71–92] | 150 [89–150] |
| Capacité d’influence | 2 | 121 [89–127] | 107 [86–107] |
| Cases instables | 1 | 0.00 [0.00–0.00] | 0.00 [0.00–0.00] |
| Cases instables | 2 | 0.00 [0.00–0.00] | 0.00 [0.00–0.00] |
| Bourgs | 1 | 4.00 [4.00–4.00] | 4.00 [4.00–4.00] |
| Bourgs | 2 | 4.00 [4.00–4.00] | 4.00 [4.00–4.00] |
| Habitants sur les gisements | 1 | 28 [22–28] | 27 [22–27] |
| Habitants sur les gisements | 2 | 30 [22–33] | 29 [22–29] |

### Progression par scénario

| Géographie | Scénario | Siège | Recherches J30 / J45 | Académie 5 | Titre de Maître | Forge | Caravanes envoyées |
|---|---|---|---|---:|---:|---:|---:|
| Historique | miroir | 1 | 10 / 10 | J12.6 | J18.7 | 0 | 2 |
| Historique | miroir | 2 | 8 / 8 | J12.7 | — | 0 | 2 |
| Historique | absent-1 | 1 | 6 / 8 | J35.6 | — | 0 | 2 |
| Historique | absent-1 | 2 | 10 / 10 | J12.7 | J24.3 | 0 | 2 |
| Historique | absent-2 | 1 | 10 / 10 | J12.6 | J18.7 | 0 | 2 |
| Historique | absent-2 | 2 | 6 / 6 | J35.7 | — | 0 | 2 |
| Historique | solo | 1 | 10 / 10 | J12.6 | J22.3 | 0 | 0 |
| Vallée v2 | miroir | 1 | 12 / 15 | J12.6 | J11.5 | 1 | 3 |
| Vallée v2 | miroir | 2 | 12 / 15 | J12.7 | J10.5 | 1 | 2 |
| Vallée v2 | absent-1 | 1 | 6 / 11 | J35.6 | J34.5 | 0 | 3 |
| Vallée v2 | absent-1 | 2 | 12 / 15 | J12.7 | J10.5 | 1 | 2 |
| Vallée v2 | absent-2 | 1 | 12 / 15 | J12.6 | J11.5 | 1 | 3 |
| Vallée v2 | absent-2 | 2 | 6 / 11 | J35.7 | J33.5 | 0 | 2 |
| Vallée v2 | solo | 1 | 12 / 15 | J12.6 | J11.8 | 1 | 0 |

### Premières dates (jour simulé, médiane des trois parties à deux)

| Étape | Siège | Historique | Vallée v2 | Écart |
|---|---|---|---|---:|
| Premier rattachement | 1 | J0.00 | J0.00 | +0.00 j |
| Premier rattachement | 2 | J0.04 | J0.04 | +0.00 j |
| Première ferme construite | 1 | J10.43 | J6.01 | -4.42 j |
| Première ferme construite | 2 | J6.26 | J8.26 | +2.00 j |
| Première scierie | 1 | J0.43 | J0.43 | +0.00 j |
| Première scierie | 2 | J0.64 | J0.64 | +0.00 j |
| Première carrière | 1 | J0.01 | J0.01 | +0.00 j |
| Première carrière | 2 | J0.47 | J0.47 | +0.00 j |
| Pillards au camp | 1 | J0.59 | J0.59 | +0.00 j |
| Pillards au camp | 2 | J1.26 | J1.26 | +0.00 j |
| Pillards chassés | 1 | jamais | jamais | — |
| Pillards chassés | 2 | jamais | jamais | — |
| Premier bourg | 1 | J1.01 | J1.01 | +0.00 j |
| Premier bourg | 2 | J1.64 | J2.47 | +0.83 j |
| Première caravane vers l’autre cité | 1 | J0.17 | J0.17 | +0.00 j |
| Première caravane vers l’autre cité | 2 | J0.04 | J0.04 | +0.00 j |
| Premier filon tenu | 1 | J12.43 | J6.59 | -5.83 j |
| Premier filon tenu | 2 | J17.64 (2/3) | J7.05 | -10.58 j |
| Premier filon exploité | 1 | J12.59 | J7.01 | -5.58 j |
| Premier filon exploité | 2 | J18.05 (2/3) | J7.26 | -10.79 j |
| Ambre exploité | 1 | jamais | J9.43 | atteint en v2 |
| Ambre exploité | 2 | jamais | J9.64 | atteint en v2 |
| Givre exploité | 1 | J12.59 | J7.01 | -5.58 j |
| Givre exploité | 2 | J18.05 (2/3) | J7.64 | -10.42 j |
| Foudre exploitée | 1 | J15.43 (2/3) | J9.59 | -5.83 j |
| Foudre exploitée | 2 | J21.05 (1/3) | J7.26 | -13.79 j |
| Production de fer | 1 | J2.18 | J3.01 | +0.83 j |
| Production de fer | 2 | J1.47 | J1.26 | -0.21 j |
| Production d’ambre | 1 | jamais | J9.43 | atteint en v2 |
| Production d’ambre | 2 | jamais | J9.64 | atteint en v2 |
| Production de givre | 1 | J12.59 | J7.01 | -5.58 j |
| Production de givre | 2 | J18.05 (2/3) | J7.64 | -10.42 j |
| Production de foudre | 1 | J15.43 (2/3) | J9.59 | -5.83 j |
| Production de foudre | 2 | J21.05 (1/3) | J7.26 | -13.79 j |

### Cités du jeu pendant la partie miroir

Terres hors capitale / essences tenues.

| Cité | Géographie | J1 | J7 | J14 | J30 | J45 |
|---|---|---:|---:|---:|---:|---:|
| Brumelac | Historique | 1 / 0 | 7 / 0 | 14 / 1 | 18 / 1 | 18 / 1 |
| Brumelac | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 |
| Cendrecime | Historique | 1 / 0 | 7 / 1 | 14 / 1 | 18 / 1 | 18 / 1 |
| Cendrecime | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 |
| Clairval | Historique | 1 / 0 | 7 / 1 | 14 / 2 | 18 / 2 | 18 / 2 |
| Clairval | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 2 | 18 / 3 | 18 / 3 |
| Haut-Regain | Historique | 1 / 0 | 7 / 1 | 14 / 2 | 18 / 2 | 18 / 2 |
| Haut-Regain | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 |
| Silexbourg | Historique | 1 / 0 | 7 / 2 | 14 / 4 | 18 / 5 | 18 / 5 |
| Silexbourg | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 |
| Val-du-Cerf | Historique | 1 / 0 | 7 / 0 | 14 / 0 | 18 / 0 | 18 / 0 |
| Val-du-Cerf | Vallée v2 | 1 / 0 | 7 / 1 | 14 / 3 | 18 / 3 | 18 / 3 |

### Contacts, frontières et raids

| Géographie | Scénario | Premiers contacts (cité · siège · jour) | Raids des cités du jeu |
|---|---|---|---|
| Historique | miroir | Cendrecime · 1 · J0.0, Clairval · 1 · J4.4, Brumelac · 2 · J8.0, Clairval · 2 · J10.3, Haut-Regain · 2 · J14.1 | aucun |
| Historique | absent-1 | Cendrecime · 1 · J0.0, Clairval · 1 · J4.4, Brumelac · 2 · J8.0, Clairval · 2 · J10.3, Haut-Regain · 2 · J14.1 | aucun |
| Historique | absent-2 | Cendrecime · 1 · J0.0, Clairval · 1 · J4.4, Brumelac · 2 · J10.0, Haut-Regain · 2 · J32.5 | aucun |
| Historique | solo | Cendrecime · 1 · J0.0, Clairval · 1 · J3.6, Haut-Regain · 1 · J16.0 | aucun |
| Vallée v2 | miroir | aucun | aucun |
| Vallée v2 | absent-1 | aucun | aucun |
| Vallée v2 | absent-2 | aucun | aucun |
| Vallée v2 | solo | aucun | aucun |

### Absence, reconnexion et reprise du serveur

| Géographie | Scénario | Siège absent | Bilan au retour | Reprise du serveur |
|---|---|---|---|---|
| Historique | absent-1 | 1 (J7 → J30) | Variation des réserves (1) · action proposée : Voir les réserves | J30 · historique · état identique |
| Historique | absent-2 | 2 (J7 → J30) | Variation des réserves (1) · action proposée : Voir les réserves | J30 · historique · état identique |
| Vallée v2 | absent-1 | 1 (J7 → J30) | Variation des réserves (1) · action proposée : Voir les réserves | J30 · vallee-2 · état identique |
| Vallée v2 | absent-2 | 2 (J7 → J30) | Variation des réserves (1) · action proposée : Voir les réserves | J30 · vallee-2 · état identique |

### Relevés détaillés par scénario

#### Historique · miroir

Écarts de règles : 0.

| Siège | Jour | Acad. | Terres / capacité | Instables | Filons | Vivres | Bois | Herbes | Pierre | Écus | Cristaux | Fer | Ambre | Givre | Foudre |
|---|---:|---:|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1 | 2 | 4 / 16 | 0 | — | 844 | 2316 | 1785 | 487 | 5 | 165 | 0 | 0 | 0 | 0 |
| 1 | 7 | 4 | 12 / 71 | 0 | — | 3073 | 12289 | 9831 | 7783 | 5697 | 2458 | 410 | 0 | 0 | 0 |
| 1 | 14 | 5 | 27 / 83 | 0 | Givre | 4916 | 19661 | 15729 | 12452 | 7947 | 3933 | 656 | 0 | 7 | 0 |
| 1 | 30 | 5 | 51 / 92 | 0 | Givre, Foudre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 0 | 88 | 68 |
| 1 | 45 | 5 | 51 / 92 | 0 | Givre, Foudre | 4916 | 19661 | 15737 | 12452 | 9176 | 3933 | 656 | 0 | 105 | 105 |
| 2 | 1 | 1 | 4 / 11 | 0 | — | 750 | 1851 | 1057 | 880 | 5 | 1 | 0 | 0 | 0 | 0 |
| 2 | 7 | 4 | 12 / 89 | 0 | — | 3073 | 12289 | 9831 | 7783 | 4852 | 2153 | 410 | 0 | 0 | 0 |
| 2 | 14 | 5 | 26 / 101 | 0 | — | 4916 | 19661 | 15729 | 12452 | 7847 | 3933 | 656 | 0 | 0 | 0 |
| 2 | 30 | 5 | 50 / 127 | 0 | Givre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 0 | 105 | 0 |
| 2 | 45 | 5 | 50 / 127 | 0 | Givre | 4916 | 19661 | 15733 | 12452 | 9176 | 3933 | 656 | 0 | 105 | 0 |

#### Historique · absent-1

Écarts de règles : 0.

| Siège | Jour | Acad. | Terres / capacité | Instables | Filons | Vivres | Bois | Herbes | Pierre | Écus | Cristaux | Fer | Ambre | Givre | Foudre |
|---|---:|---:|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1 | 2 | 4 / 16 | 0 | — | 844 | 2316 | 1785 | 487 | 5 | 165 | 0 | 0 | 0 | 0 |
| 1 | 7 | 4 | 12 / 71 | 0 | — | 3073 | 12289 | 9831 | 7783 | 5697 | 2458 | 410 | 0 | 0 | 0 |
| 1 | 14 | 4 | 12 / 71 | 0 | — | 3073 | 12289 | 9831 | 7783 | 5735 | 2458 | 410 | 0 | 0 | 0 |
| 1 | 30 | 4 | 12 / 71 | 0 | — | 3073 | 12289 | 9831 | 7783 | 5735 | 2458 | 410 | 0 | 0 | 0 |
| 1 | 45 | 5 | 43 / 90 | 0 | Givre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 0 | 42 | 0 |
| 2 | 1 | 1 | 4 / 11 | 0 | — | 750 | 1851 | 1057 | 880 | 5 | 1 | 0 | 0 | 0 | 0 |
| 2 | 7 | 4 | 12 / 89 | 0 | — | 3073 | 12289 | 9831 | 7783 | 4852 | 2153 | 410 | 0 | 0 | 0 |
| 2 | 14 | 5 | 26 / 101 | 0 | — | 4916 | 19661 | 15729 | 12452 | 7847 | 3933 | 656 | 0 | 0 | 0 |
| 2 | 30 | 5 | 59 / 121 | 0 | Givre, Foudre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 0 | 105 | 35 |
| 2 | 45 | 5 | 59 / 127 | 0 | Givre, Foudre | 4916 | 19661 | 15738 | 12452 | 9176 | 3933 | 656 | 0 | 105 | 105 |

#### Historique · absent-2

Écarts de règles : 0.

| Siège | Jour | Acad. | Terres / capacité | Instables | Filons | Vivres | Bois | Herbes | Pierre | Écus | Cristaux | Fer | Ambre | Givre | Foudre |
|---|---:|---:|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1 | 2 | 4 / 16 | 0 | — | 844 | 2316 | 1785 | 487 | 5 | 165 | 0 | 0 | 0 | 0 |
| 1 | 7 | 4 | 12 / 71 | 0 | — | 3073 | 12289 | 9831 | 7783 | 5697 | 2458 | 410 | 0 | 0 | 0 |
| 1 | 14 | 5 | 27 / 83 | 0 | Givre | 4916 | 19661 | 15729 | 12452 | 7947 | 3933 | 656 | 0 | 7 | 0 |
| 1 | 30 | 5 | 55 / 92 | 0 | Givre, Foudre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 0 | 88 | 68 |
| 1 | 45 | 5 | 55 / 92 | 0 | Givre, Foudre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 0 | 105 | 105 |
| 2 | 1 | 1 | 4 / 11 | 0 | — | 750 | 1851 | 1057 | 880 | 5 | 1 | 0 | 0 | 0 | 0 |
| 2 | 7 | 4 | 12 / 89 | 0 | — | 3073 | 12289 | 9831 | 7783 | 4852 | 2153 | 410 | 0 | 0 | 0 |
| 2 | 14 | 4 | 12 / 89 | 0 | — | 3073 | 12289 | 9831 | 7783 | 5735 | 2458 | 410 | 0 | 0 | 0 |
| 2 | 30 | 4 | 12 / 89 | 0 | — | 3073 | 12289 | 9831 | 7783 | 5735 | 2458 | 410 | 0 | 0 | 0 |
| 2 | 45 | 5 | 43 / 108 | 0 | — | 4916 | 19661 | 15743 | 12452 | 9176 | 3933 | 656 | 0 | 0 | 0 |

#### Historique · solo

Écarts de règles : 0.

| Siège | Jour | Acad. | Terres / capacité | Instables | Filons | Vivres | Bois | Herbes | Pierre | Écus | Cristaux | Fer | Ambre | Givre | Foudre |
|---|---:|---:|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1 | 1 | 4 / 13 | 0 | — | 750 | 2390 | 1887 | 545 | 0 | 121 | 0 | 0 | 0 | 0 |
| 1 | 7 | 4 | 13 / 71 | 0 | — | 3073 | 12289 | 9843 | 7783 | 5620 | 2458 | 410 | 0 | 0 | 0 |
| 1 | 14 | 5 | 28 / 83 | 0 | — | 4916 | 19661 | 15729 | 12452 | 7947 | 3933 | 656 | 0 | 0 | 0 |
| 1 | 30 | 5 | 61 / 92 | 0 | Givre, Foudre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 0 | 105 | 47 |
| 1 | 45 | 5 | 61 / 92 | 0 | Givre, Foudre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 0 | 105 | 105 |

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
| 2 | 14 | 5 | 28 / 98 | 0 | Foudre, Givre, Ambre | 4916 | 19661 | 15729 | 12452 | 7983 | 3933 | 656 | 3 | 24 | 23 |
| 2 | 30 | 5 | 28 / 107 | 0 | Foudre, Givre, Ambre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 11 | 104 | 105 |
| 2 | 45 | 5 | 28 / 107 | 0 | Foudre, Givre, Ambre | 4916 | 19661 | 15732 | 11052 | 9176 | 3933 | 656 | 1 | 105 | 98 |

#### Vallée v2 · absent-1

Écarts de règles : 0.

| Siège | Jour | Acad. | Terres / capacité | Instables | Filons | Vivres | Bois | Herbes | Pierre | Écus | Cristaux | Fer | Ambre | Givre | Foudre |
|---|---:|---:|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1 | 2 | 4 / 16 | 0 | — | 844 | 2316 | 1785 | 462 | 5 | 165 | 0 | 0 | 0 | 0 |
| 1 | 7 | 4 | 11 / 89 | 0 | Givre | 3073 | 12289 | 9831 | 7783 | 5697 | 2458 | 410 | 0 | 0 | 0 |
| 1 | 14 | 4 | 11 / 89 | 0 | Givre | 3073 | 12289 | 9831 | 7783 | 5735 | 2458 | 410 | 0 | 0 | 0 |
| 1 | 30 | 4 | 11 / 89 | 0 | Givre | 3073 | 12289 | 9831 | 7783 | 5735 | 2458 | 410 | 0 | 0 | 0 |
| 1 | 45 | 5 | 33 / 148 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 3 | 75 | 55 |
| 2 | 1 | 1 | 4 / 11 | 0 | — | 750 | 2090 | 1206 | 221 | 5 | 1 | 0 | 0 | 0 | 0 |
| 2 | 7 | 4 | 13 / 86 | 0 | — | 3073 | 12289 | 9831 | 7783 | 4852 | 2160 | 410 | 0 | 0 | 0 |
| 2 | 14 | 5 | 28 / 98 | 0 | Foudre, Givre, Ambre | 4916 | 19661 | 15729 | 12452 | 7983 | 3933 | 656 | 3 | 24 | 23 |
| 2 | 30 | 5 | 28 / 107 | 0 | Foudre, Givre, Ambre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 11 | 104 | 105 |
| 2 | 45 | 5 | 28 / 107 | 0 | Foudre, Givre, Ambre | 4916 | 19661 | 15732 | 11052 | 9176 | 3933 | 656 | 1 | 105 | 98 |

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
| 2 | 45 | 5 | 28 / 105 | 0 | Foudre, Givre, Ambre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 3 | 70 | 69 |

#### Vallée v2 · solo

Écarts de règles : 0.

| Siège | Jour | Acad. | Terres / capacité | Instables | Filons | Vivres | Bois | Herbes | Pierre | Écus | Cristaux | Fer | Ambre | Givre | Foudre |
|---|---:|---:|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1 | 1 | 4 / 13 | 0 | — | 750 | 2390 | 1887 | 545 | 0 | 121 | 0 | 0 | 0 | 0 |
| 1 | 7 | 4 | 11 / 89 | 0 | Givre | 3073 | 12289 | 9843 | 7783 | 5620 | 2458 | 410 | 0 | 5 | 0 |
| 1 | 14 | 5 | 26 / 102 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 7824 | 3933 | 656 | 4 | 35 | 8 |
| 1 | 30 | 5 | 35 / 157 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 11 | 105 | 100 |
| 1 | 45 | 5 | 35 / 159 | 0 | Givre, Ambre, Foudre | 4916 | 19661 | 15729 | 12452 | 9176 | 3933 | 656 | 1 | 105 | 101 |

## 4. Alertes par siège et par matière

- Historique · miroir · siège 1 : jamais produit ni stocké à J45 — Ambre.
- Historique · miroir · siège 2 : jamais produit ni stocké à J45 — Ambre, Foudre.
- Historique · absent-1 · siège 1 : jamais produit ni stocké à J45 — Ambre, Foudre.
- Historique · absent-1 · siège 2 : jamais produit ni stocké à J45 — Ambre.
- Historique · absent-2 · siège 1 : jamais produit ni stocké à J45 — Ambre.
- Historique · absent-2 · siège 2 : jamais produit ni stocké à J45 — Ambre, Givre, Foudre.
- Historique · solo · siège 1 : jamais produit ni stocké à J45 — Ambre.
- Siège 2 · Première ferme construite : retard systématique en vallée v2 (médiane J8.3 contre J6.3).
