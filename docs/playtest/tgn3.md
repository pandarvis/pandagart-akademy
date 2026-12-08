# Test grandeur nature 3 — vraies personnes et armées de masse

Sept profils, huit cités, 60 jours de jeu à ×1000 à partir de `main` (`9c2be46`), sur la [géographie v3](geographie-v3.md) avec Godot 4.7.2. Les cinq profils à horaires fixes en solo ont 3 à 7 visites par jour, le Couple en a 4 par siège et le 24 h/24 tente un ordre toutes les 5 min. La sonde estime les périodes sans action utile à 15 min près. Les journaux détaillés sont générés sous `build/playtest`.

```powershell
& 'C:/Users/gilge/AppData/Local/Temp/Pandagart-Godot/Godot_v4.7.2-stable_win64_console.exe' --headless --audio-driver Dummy --path . --script res://tools/playtest/run_all.gd -- --days=60 --time-scale=1000 --geography=vallee-3 --output=tgn3
```

## Progression

| Profil | Acad. II | Acad. III | Acad. V | Capitale complète | Études à J60 |
|---|---:|---:|---:|---:|---:|
| 24 h/24 | J0,64 | J1,51 | J7,2 | J43 | 17/20 |
| Régulier · Prudent | J1 | J3,1 | J12,64 | J52 | 16/20 |
| Bâtisseur pressé | J0,67 | J1,68 | J5,93 | J47 | 17/20 |
| Occasionnel | J1,21 | J3,64 | J15,18 | J55 | 16/20 |
| Guerrier | J1,13 | J2,23 | J6,76 | J49 | 16/20 |
| Commerçant | J0,58 | J1,68 | J6,05 | J48 | 17/20 |
| Couple · siège 1 | J0,58 | J2,68 | J12,64 | J52 | 16/20 |
| Couple · siège 2 | J1,25 | J3,35 | J12,68 | J52 | 16/20 |

Le parcours guidé donne l’Académie II à **3 min 35 s**, puis **1 min 11 s** de combat contre les pillards. Le robot 24 h/24 a acheté un jardin, une carrière et des travaux de territoire avant le niveau II. Ses ressources de départ ont financé ces choix et son Académie II est arrivée à J0,64. Le plancher de construction du joueur parfait, chantiers financés d’avance, est de **35,84 jours**. Le titre de Grand Maître exige aussi les 20 recherches, dont les huit études longues cumulent 93 jours sur la file unique. Aucun robot n’est Grand Maître à J60. La capitale est dite complète au premier relevé quotidien où ses 15 bâtiments sont au niveau V.

## Population et armée

Habitants civils de la capitale / soldats nourris par la capitale, y compris les recrues, escortes et troupes en campagne. Le Guerrier exerce désormais les lots P2 par les ordres du jeu. Avant cette adaptation du profil, il totalisait 2 421 soldats à J60.

| Profil | J1 | J7 | J14 | J21 | J28 | J35 | J42 | J49 | J56 | J60 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 24 h/24 | 28 000 / 50 | 46 000 / 135 | 90 000 / 112 | 95 007 / 59 | 106 000 / 69 | 106 000 / 99 | 106 000 / 79 | 106 000 / 79 | 106 000 / 61 | 106 000 / 61 |
| Régulier · Prudent | 22 000 / 0 | 68 000 / 135 | 89 000 / 118 | 100 000 / 79 | 106 000 / 69 | 106 000 / 89 | 106 000 / 69 | 106 000 / 109 | 106 000 / 109 | 106 000 / 109 |
| Bâtisseur pressé | 28 000 / 50 | 52 000 / 118 | 86 000 / 99 | 90 000 / 89 | 102 000 / 99 | 106 000 / 109 | 106 000 / 99 | 106 000 / 90 | 106 000 / 90 | 106 000 / 72 |
| Occasionnel | 20 000 / 0 | 60 000 / 140 | 84 000 / 118 | 96 000 / 69 | 106 000 / 99 | 106 000 / 89 | 106 000 / 109 | 106 000 / 99 | 106 000 / 79 | 106 000 / 79 |
| Guerrier | 20 000 / 200 | 56 000 / 10 000 | 84 000 / 20 000 | 90 000 / 20 000 | 98 000 / 20 000 | 106 000 / 20 000 | 106 000 / 20 000 | 106 000 / 20 000 | 106 000 / 20 000 | 106 000 / 20 000 |
| Commerçant | 26 000 / 50 | 58 000 / 60 | 86 000 / 70 | 90 000 / 50 | 100 000 / 70 | 106 000 / 90 | 106 000 / 70 | 106 000 / 61 | 106 000 / 61 | 106 000 / 52 |
| Couple · siège 1 | 24 000 / 50 | 68 000 / 130 | 89 000 / 118 | 100 000 / 99 | 106 000 / 89 | 106 000 / 79 | 106 000 / 79 | 106 000 / 69 | 106 000 / 109 | 106 000 / 109 |
| Couple · siège 2 | 18 000 / 0 | 68 000 / 124 | 88 000 / 118 | 100 000 / 79 | 106 000 / 109 | 106 000 / 79 | 106 000 / 109 | 106 000 / 99 | 106 000 / 89 | 106 000 / 89 |

## Ressources, disettes et territoire

| Profil | Manques les plus signalés | Attentes > 8 h | Disettes capitale / bourgs | Cases perdues |
|---|---|---:|---:|---:|
| 24 h/24 | ambre 9 354, givre 1 110, pierre 1 035 | 0 | 0 / 0 | 0 |
| Régulier · Prudent | ambre 149, givre 51, foudre 8 | 0 | 0 / 8 | 0 |
| Bâtisseur pressé | ambre 260, givre 89, cristaux 12 | 0 | 0 / 0 | 0 |
| Occasionnel | ambre 118, givre 52, foudre 8 | 0 | 0 / 1 | 0 |
| Guerrier | ambre 253, givre 38, écus 7 | 0 | 0 / 6 | 1 |
| Commerçant | ambre 191, givre 66, foudre 9 | 0 | 0 / 0 | 0 |
| Couple · siège 1 | ambre 151, givre 56, foudre 9 | 0 | 0 / 0 | 0 |
| Couple · siège 2 | ambre 152, givre 51, foudre 11 | 0 | 0 / 2 | 0 |

Aucun robot bloqué plus de 8 h. La plus longue attente relevée est de 7 h 55 pour le 24 h/24. Les disettes sont les relevés quotidiens à zéro vivres en capitale et les pénuries signalées dans les bourgs. Les manques comptent les coûts identifiés aux visites.

Au plafond sur tous les relevés de J49 à J60 pour chaque cité : herbes, fer, vivres. Le fer est le surplus le plus net. Quelques études en dépensent 100 à 150 unités, et les stocks reviennent au plafond entre les relevés. Les vivres demeurent consommés par la population et les troupes. Les essences restent les principaux coûts manquants.

Les cités du jeu démarrent au rang II. Elles ont tenu au plus **10 cases hors capitale**. Du premier au dernier relevé quotidien, leur rang n’a jamais dépassé le niveau cible calculé à partir des Académies des joueurs.

## Batailles et commerce

| Profil | Routes à J60 | Voyages réussis / pris | Écus crédités | Combats | Durée min.–max. | Morts / blessés |
|---|---:|---:|---:|---:|---|---:|
| 24 h/24 | 4 | 65 / 60 | 25 312 | 23 | 5 s à 10 s | 148 / 501 |
| Régulier · Prudent | 4 | 73 / 57 | 27 237 | 18 | 5 s à 10 s | 113 / 388 |
| Bâtisseur pressé | 4 | 70 / 54 | 22 903 | 27 | 5 s à 10 s | 176 / 592 |
| Occasionnel | 4 | 69 / 58 | 21 229 | 21 | 5 s à 10 s | 134 / 457 |
| Guerrier | 4 | 59 / 64 | 19 120 | 22 | 5 s à 5 min 18 s | 709 / 2 711 |
| Commerçant | 4 | 70 / 62 | 23 540 | 26 | 5 s à 11 s | 180 / 593 |
| Couple · siège 1 | 5 | 136 / 60 | 28 014 | 13 | 5 s à 11 s | 78 / 273 |
| Couple · siège 2 | 5 | 117 / 64 | 25 033 | 20 | 5 s à 10 s | 127 / 434 |

Les pertes cumulent les deux camps. Les durées couvrent les combats d’expédition et de campagne, hors trajets. Les expéditions des robots affrontent surtout les 20 cerfs du Bois des Lanternes, souvent éliminés en 5 à 11 s. À J18,08 un raid a pris la Veine d’Azur au Guerrier alors que la case était sans garnison. Les autres cités n’ont perdu aucune case. Aucune case n’a été perdue faute d’influence. Les écus sont ceux effectivement crédités par les routes permanentes. Chaque siège du Couple a aussi envoyé deux caravanes d’aide.

## Combats de taille comparable

Sondes déterministes sur des gardes en plaine. Les pertes cumulent les deux camps. Le raccourcissement du tour conserve le vainqueur et les pertes dans ces sondes.

| Effectif par camp | Durée avant | Durée après | Morts / blessés |
|---:|---:|---:|---:|
| 50 | 3 min 09 s | 3 min 09 s | 20 / 49 |
| 1 000 | 26 min 05 s | 26 min 05 s | 518 / 1 419 |
| 10 000 | 2 h 58 | 2 h 58 | 5 275 / 14 595 |
| 30 000 | 7 h 33 | 5 h 17 | 15 862 / 43 941 |
| 60 000 | 12 h 07 | 5 h 33 | 31 750 / 87 987 |

## Recalage

- Plafond du tour selon l’effectif, `BattleEngine.MAX_TURN_SECONDS` — **2 400 → 1 100 s**. Deux armées de 60 000 gardes dépassaient 12 h. Le plafond donne au plus 11 h aux campagnes de joueurs et 22 h aux expéditions, selon leurs limites existantes de 36 et 72 tours. Les anciens rythmes enregistrés restent lisibles.

## Garnisons

Décision de Kévin : la montée en difficulté. Les garnisons des cités du jeu suivent désormais une courbe par rang (`GARRISON_BY_RANK`, `HUMAN_FUSILIERS_BY_RANK` dans `scripts/bot_cities.gd`). Une garnison ne dépasse jamais 40 % des habitants de la cité. Dans le rejeu, les cités du jeu comptent environ 21 000 habitants au rang III, 36 000 au rang IV et 45 000 à 57 000 au rang V. Les raids et leur rythme ne changent pas. Une partie en cours prend la nouvelle garnison au prochain tour quotidien des cités.

Soldats qui défendent une case ou une capitale :

| Rang | Aube et Cendres — avant → après | Humains — avant → après |
|---|---:|---:|
| I | 30 → 30 | 70 → 70 |
| II | 60 → 60 | 130 → 130 |
| III | 90 → 1 000 | 200 → 1 800 |
| IV | 120 → 4 000 | 260 → 7 000 |
| V | 150 → 12 000 | 330 → 21 000 (17 190 à 43 000 habitants) |

Les premières minutes ne changent pas : Maëlys et ses 50 gardes, les pillards et l’Académie II restent les mêmes. Le rejeu reprend le même protocole (60 jours, ×1000, vallée v3) avant et après, à partir de `2f4c8cf`. Les six autres profils n’attaquent pas les cités du jeu : leurs résultats sont identiques avant et après.

Résultat du Guerrier :

- **Avant :** 22 guerres gagnées contre 60 à 330 défenseurs. Il n’a perdu aucun soldat. Chaque bataille a duré 5 min 18 s au plus.
- **Après :** 12 guerres, toutes gagnées. À J5,86, il aligne 10 000 soldats contre 4 000 (rang IV). À J8,57, il aligne 20 000 soldats contre 12 000 dans une cité de paix au rang V : 155 morts, 303 blessés, 15 min de bataille. À J13,89, il attaque la Veine d’Azur, une case humaine, avec 20 000 soldats contre 17 190 : 887 morts, 1 603 blessés, 17 min de bataille. Au total, ses guerres lui coûtent 1 193 morts et 2 203 blessés. Il garde 20 000 soldats grâce au recrutement. Prendre une case en fin de partie demande donc une vraie armée, mais reste possible.
- **Pertes des deux camps** dans tous ses combats : 709 morts et 2 711 blessés avant, 25 854 morts et 94 989 blessés après. Le raid humain de J18 sur la Veine d’Azur garde 400 assaillants. Cette fois, ils affrontent 82 défenseurs et le combat dure 1 h 47 au rythme de siège. La case est perdue, avant comme après.
- **Plus de guerre après J38.** Cet arrêt vient de la politique du robot, pas des garnisons. Quand l’objectif du jour « Gagnez une expédition » est en cours, le robot garde son armée pour une expédition. Ses réserves pleines empêchent cette expédition. De J41 à J50, cet objectif est en cours dans 32 relevés sur 34, à raison d’un relevé toutes les 6 h. Les autres jours, le robot complète d’abord ses effectifs (19 992 → 20 000).

Les cibles restent tenues : aucun robot n’est Grand Maître à J60 (la cible demande au moins 30 jours). Les titres de Maître n’ont pas changé : ils arrivent entre J2,87 et J15,88. Les contrôles du rejeu ne relèvent aucune ressource négative ni aucun autre dépassement.

## Écus

Rejeu avec Godot 4.7.2 sur la vallée v3, 60 jours à ×1000, avant (`db01528`) et après la solde et l’influence achetée. Les relevés quotidiens de J1 à J60 donnent le stock moyen. La production brute des Halles est estimée à partir des débits relevés chaque jour, avant plafond de stockage. La colonne Caravanes compte les écus effectivement crédités. Tous les montants sont arrondis à l’écu.

| Profil | Halles brutes | Caravanes créditées | Solde versée | Influence achetée | Stock moyen avant → après |
|---|---:|---:|---:|---:|---:|
| 24 h/24 | 158 312 | 25 257 | 537 | 0 | 7 715 → 7 705 |
| Régulier · Prudent | 162 522 | 27 267 | 561 | 386 | 7 989 → 7 987 |
| Bâtisseur pressé | 156 346 | 23 431 | 552 | 587 | 8 274 → 8 254 |
| Occasionnel | 158 365 | 21 481 | 567 | 480 | 7 657 → 7 657 |
| Guerrier | 155 717 | 41 891 | 110 085 | 442 | 7 900 → 7 747 |
| Commerçant | 161 909 | 23 786 | 433 | 583 | 8 507 → 8 504 |
| Couple · siège 1 | 162 404 | 28 163 | 578 | 386 | 8 015 → 8 014 |
| Couple · siège 2 | 162 355 | 25 257 | 577 | 710 | 7 979 → 7 975 |

Entre J40 et J60, le Guerrier paie environ **2 000 écus par jour** pour 20 000 soldats. Ses Halles produisent environ **3 134 écus par jour** avant plafond et ses caravanes en créditent **438**, soit **56 %** de ces recettes consacrées à la solde. Il touche zéro à J1, avant sa première campagne, puis retrouve le plafond de 9 176 écus à J60. Sur les 60 jours, il crédite 20 002 → 41 891 écus de caravanes, avec davantage de place dans le coffre quand il paie l’armée.

Le parcours guidé donne toujours l’Académie II et l’arrivée de Maëlys à **3 min 35 s**, puis **1 min 11 s** de combat contre les pillards. La réserve de départ est de 12 écus. Les robots gardent une réserve d’au moins 100 écus ou deux jours de solde avant d’acheter de l’influence. Ils accélèrent au plus une fois chaque rattachement qu’ils lancent et ne stabilisent une case que dans les trois dernières heures de son délai.

Les robots ont payé **82 accélérations**. Ils n’ont acheté aucune stabilisation pendant ce passage. La suspension, sa reprise et le tarif croissant sont vérifiés dans la suite territoriale.

Le stock moyen des huit sièges passe de **8 005 à 7 981 écus**. Tous retrouvent le plafond de **9 176 écus à J60**. Les cités du jeu paient chaque jour et gardent un trésor positif aux relevés de J1 à J60. Les contrôles ne relèvent aucune ressource négative et aucun robot n’atteint Grand Maître à J60.

## Guerre

Mesures prises avant la solde des soldats : elles ne comptent pas cette dépense.

Rejeu après l’état de guerre entre nations ([README](../../README.md#guerre-entre-nations), [équilibrage](../equilibrage.md#guerre-entre-nations)) : même protocole (60 jours, ×1000, vallée v3), journaux sous `build/playtest/guerre`. Le Guerrier déclare d’abord la guerre à la cité qu’il vise, attend le préavis de 12 h, puis attaque ; tous les robots acceptent la paix qu’on leur propose, sauf le Guerrier envers la cité qu’il vise.

- **Six profils sans guerre** (Prudent, Bâtisseur pressé, Commerçant, Couple, Occasionnel, 24 h/24) : résultats identiques à ceux d’avant (progression, titres, routes, combats). Aucune cité du jeu ne leur a déclaré la guerre.
- **Guerrier** : 5 déclarations (Brumelac deux fois, Silexbourg, Cendrecime deux fois), 9 armées envoyées, toutes après le préavis, aucun ordre refusé. 7 victoires et 1 assaut repoussé (J3,27 : 500 soldats contre 1 000). Batailles de 4 min 30 à 16 min 32. 6 paix acceptées : l’Aube et les Cendres (Brumelac, Cendrecime) proposent la paix à leur conseil quotidien suivant la déclaration, Silexbourg après quatre jours sans bataille, puis après la défaite de son raid. Aucune capitale attaquée, donc aucune capitulation ni tribut dans ce rejeu (règles couvertes par `war_map_test`).
- **Cités du jeu** : Silexbourg déclare la guerre au Guerrier à J18,00 et son armée part à J18,50, exactement à la fin du préavis. Au rythme normal, son raid (400 soldats) est repoussé en 5 min 19 par 20 000 défenseurs ; avant, il durait 1 h 47 au rythme de siège et prenait la Veine d’Azur, défendue par 82 soldats. Le Guerrier ne perd aucune case. Silexbourg, battue, propose la paix à J19,00.
- **Commerce** : les routes du Guerrier vers les marchés de ses ennemis sont suspendues pendant ses guerres, puis reprennent : 54 voyages et 15 613 écus à J60, contre 59 voyages et 19 120 écus avant.
- **Cibles** : aucun robot n’est Grand Maître à J60 (la cible demande au moins 30 jours) ; titres de Maître inchangés, de J2,87 à J15,88. Aucune ressource négative ni autre écart de règles relevé.

## Blocus

Rejeu avec Godot 4.7.2 sur la vallée v3, 60 jours à ×1000. Les sept profils et les huit cités sont arrivés à J60. Les contrôles relèvent zéro écart de règles et aucune cité n’a atteint Grand Maître. Les journaux sont sous `build/playtest/blocus`.

La sonde du Guerrier relève zéro poste aux 61 pointages quotidiens de J0 à J60. Il a réglé huit batailles de guerre ordinaires et enregistré 67 voyages aboutis pour 43 970 écus à J60. Les scénarios ciblés ci-dessous mesurent les effets du blocus.

La suite `war_map_test` provoque les situations qui dépendent du placement d’un blocus. Elle vérifie la pose par une cité humaine sur le trajet d’une caravane ennemie, le refus des travaux hors influence ou en paix, la solde de la garnison, le démontage, et la fermeture du poste à zéro écu. Une armée adverse déclenche un combat que la partie peut reprendre après lecture de la sauvegarde. Sans escorte, une caravane revient et la route cherche un détour. Avec une escorte victorieuse, elle termine son voyage. Les cases bloquées restent franchissables pour les cités neutres ou alliées.

L’entretien de 900 écus par jour représente environ un quart à un tiers des rentrées brutes habituelles relevées lors du rejeu de la solde. Plusieurs postes engagent une part importante des recettes avant même de payer les garnisons.

## Attrition

Rejeu avec Godot 4.7.2 sur la vallée v3, 60 jours à ×1000. Les sept profils et les huit cités sont arrivés à J60. Les 488 pointages et les contrôles du rejeu ne relèvent aucune ressource négative ni aucun autre écart de règles. Les titres de Maître arrivent entre J2,87 et J15,88. Aucun profil n’atteint Grand Maître à J60, ce qui respecte la cible d’au moins 30 jours. Les journaux sont sous `build/playtest/attrition-final`.

Les scénarios de `war_map_test` tiennent une case neutre près de la capitale et une autre plus loin. Les 1 000 gardes proches restent au complet pendant les 6 h de grâce, puis 3 rentrent à la cité la première heure payante. Le détachement éloigné s’use davantage. Les logements libres se remplissent et les soldats en trop quittent la cité. La garnison du poste reste au complet. Les soldats d’une cité du jeu suivent la même règle.

La suite suit aussi une armée qui traverse les terres d’une cité de son camp, une escorte sur un trajet prolongé et deux chargements de sauvegarde. Le passage en territoire ami rend les 6 h de grâce. Quand le dernier soldat quitte une armée en marche, celle-ci se dissout et son héros rentre avec son expérience. Une ancienne sauvegarde démarre la grâce au chargement, et les chargements suivants reprennent le compteur enregistré sans répéter l’avis.

## Deux chantiers

Le plancher passe de **35,84 à 34,33 jours**. Le calcul du joueur parfait suppose les stocks illimités et applique aux travaux de l’Académie la réduction maximale de la bibliothèque dès le départ. Il compte le chantier d’Académie II sur la seule file disponible à la fondation, puis répartit le reste des durées sur deux files. Les coefficients IV et V passent respectivement de 420 à 800 et de 1 340 à 2 640.

Dans la recette guidée avec un geste toutes les cinq secondes, le camp est livré à **5 s**, la serre à **10 s**, le camp II à **15 s** et l’Académie II à **20 s**, contre **3 min 35 s** auparavant. Maëlys arrive à **20 s**, les pillards à **22 s** et le combat dure **15 s**, contre **1 min 11 s**. La case est rattachée à **1 min 10 s**. Les premières minutes en jeu libre gardent leurs durées de référence. Le scénario réseau avance le serveur sans requête du siège et vérifie que le client reçoit la case dans les **5 s** qui suivent l’Académie II.

Rejeu des sept profils sur la vallée v3 à J60 et ×1000 avec `tools/playtest/run_all.gd`. Les huit cités atteignent le niveau V pour leurs quinze bâtiments entre J39 et J48. Les contrôles ne relèvent aucun écart de règles. Le jour indiqué est le premier relevé quotidien où la capitale est complète. Les journaux du Prudent sont sous `build/playtest/deux-chantiers-final`, ceux des autres profils sous `build/playtest/deux-chantiers-profils`.

| Profil | Capitale complète avant | Capitale complète après |
|---|---:|---:|
| 24 h/24 | J43 | J39 |
| Régulier · Prudent | J52 | J45 |
| Bâtisseur pressé | J47 | J42 |
| Occasionnel | J55 | J48 |
| Guerrier | J49 | J43 |
| Commerçant | J48 | J42 |
| Couple · siège 1 | J52 | J43 |
| Couple · siège 2 | J52 | J44 |

## Champs

Rejeu avec Godot 4.7.2 sur la vallée v3, à **J60 et ×1000**, avec `tools/playtest/run_all.gd`. Les sept profils et les huit sièges arrivent à J60. Les quinze bâtiments passent au niveau V entre **J39 et J48**, aux mêmes jours que dans le rejeu « Deux chantiers ». Aucun profil n’atteint Grand Maître à J60. La cible d’au moins 30 jours est tenue et les contrôles ne relèvent aucune ressource négative.

Les six cités du jeu gagnent au plus un rang par jour dans chaque rejeu et gardent un trésor positif aux relevés de J1 à J60. Les journaux sont sous `build/playtest/champs-v3`. Les captures montrent les champs [de jour](../captures/champs-capitale/hameau-jour.png), [de nuit](../captures/champs-capitale/hameau-nuit.png) et [sous la neige au pied des remparts](../captures/champs-capitale/cite-remparts-neige.png).

## Décisions pour Kévin

- **Garnisons en fin de jeu.** Le Guerrier a engagé jusqu’à 20 000 soldats contre 330 défenseurs. Les garnisons des cités du jeu croissaient à raison d’un effectif fixe par rang. Leur faire suivre l’échelle des armées des joueurs tout en gardant les petites garnisons de départ demande une courbe distincte par rang. **Appliqué** : voir [Garnisons](#garnisons).
- **Temps de réaction aux raids.** Les raids des cités du jeu suivaient un rythme de siège dédié qui ménageait le temps des renforts et de l’évacuation (plafond de 72 h). **Tranché (2026-12-07)** : ce rythme est retiré ; la fenêtre de réaction est désormais le préavis de 12 h de la déclaration de guerre. Voir [Guerre](#guerre).

Aucun stock négatif ni autre dépassement relevé par les contrôles du rejeu. Les suites de reconnexion, d’échange et du Conseil contrôlent les crédits uniques après rejeu ou rechargement.

Vérification Mayhem avec Godot 4.7.2 — import et 42 suites réussis.
