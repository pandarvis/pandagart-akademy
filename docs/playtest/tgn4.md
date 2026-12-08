# Test grandeur nature 4 — guerre, solde, deux chantiers et champs

Sept profils, huit cités, 60 jours à ×1000 sur la [vallée v3](geographie-v3.md), à partir de `main` (`dde2394`), avec Godot 4.7.2. Les robots gardent leurs horaires de [TGN3](tgn3.md). Le scénario `--tgn4` déclenche à J6 la déclaration d’un partenaire commercial humain contre le Commerçant, sur une route en service. Le moteur applique ensuite le préavis, la coupure et la paix. Le Couple joue sur le serveur de vallée et utilise les caravanes et les dons d’écus. Les journaux détaillés sont générés sous `build/playtest/tgn4`. Le prix de l’entretien a été comparé sur deux passages du Guerrier.

```powershell
& $env:GODOT --headless --audio-driver Dummy --path . --script res://tools/playtest/run_all.gd -- --days=60 --time-scale=1000 --geography=vallee-3 --output=tgn4 --tgn4
```

## Progression

| Profil | Acad. II | Acad. III | Acad. V | Capitale complète (jour) | Études à J60 | Lancements avec l’autre file occupée |
|---|---:|---:|---:|---:|---:|---:|
| 24 h/24 | 0,64 | 1,50 | 7,28 | 39 | 17/20 | 60 |
| Régulier · Prudent | 1,00 | 2,10 | 10,69 | 45 | 16/20 | 50 |
| Bâtisseur pressé | 0,67 | 1,52 | 7,23 | 42 | 17/20 | 56 |
| Occasionnel | 1,21 | 2,64 | 12,77 | 48 | 16/20 | 48 |
| Guerrier | 0,63 | 2,10 | 7,35 | 43 | 16/20 | 49 |
| Commerçant | 0,58 | 1,68 | 6,81 | 42 | 17/20 | 55 |
| Couple · siège 1 | 0,58 | 2,10 | 10,64 | 43 | 16/20 | 55 |
| Couple · siège 2 | 1,25 | 2,35 | 11,27 | 44 | 16/20 | 56 |

La capitale est complète au premier relevé quotidien où ses quinze bâtiments sont au niveau V. Le plancher du joueur parfait, avec deux files et des stocks illimités, est de **34,33 jours**. Aucun titre de Grand Maître à J60.

Sur la vallée v3, le guide livre le camp à **5 s**, la serre à **10 s**, le camp II à **15 s** et l’Académie II à **20 s**, avec un geste toutes les cinq secondes. Maëlys arrive à 20 s et les pillards à 22 s. Le combat animé dure **14,7 s**. Le guide rend la main dès l’ordre de rattachement à 40 s. Le chantier finit à 70 s.

## Population et armée

Habitants civils de la capitale / soldats à sa charge, recrues, escortes et troupes en campagne comprises.

| Profil | J1 | J7 | J14 | J21 | J28 | J35 | J42 | J49 | J56 | J60 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 24 h/24 | 28 000 / 50 | 76 004 / 124 | 90 000 / 89 | 100 000 / 99 | 106 000 / 69 | 106 000 / 79 | 106 000 / 79 | 106 000 / 79 | 106 000 / 61 | 106 000 / 61 |
| Régulier · Prudent | 22 000 / 0 | 78 000 / 130 | 94 000 / 106 | 102 000 / 89 | 106 000 / 109 | 106 000 / 79 | 106 000 / 109 | 106 000 / 109 | 106 000 / 109 | 106 000 / 109 |
| Bâtisseur pressé | 28 000 / 50 | 70 000 / 130 | 90 000 / 106 | 98 000 / 69 | 106 000 / 89 | 106 000 / 69 | 106 000 / 109 | 106 000 / 109 | 106 000 / 109 | 106 000 / 100 |
| Occasionnel | 20 000 / 0 | 70 000 / 135 | 90 000 / 118 | 102 000 / 99 | 106 000 / 79 | 106 000 / 109 | 106 000 / 79 | 106 000 / 69 | 106 000 / 69 | 106 000 / 69 |
| Guerrier | 24 000 / 216 | 72 000 / 10 000 | 90 000 / 20 200 | 96 000 / 20 185 | 106 000 / 18 784 | 106 000 / 20 200 | 106 000 / 20 200 | 106 000 / 20 000 | 106 000 / 20 000 | 106 000 / 19 583 |
| Commerçant | 26 000 / 50 | 76 000 / 60 | 90 000 / 70 | 98 000 / 80 | 106 000 / 100 | 106 000 / 80 | 106 000 / 60 | 106 000 / 60 | 106 000 / 60 | 106 000 / 60 |
| Couple · siège 1 | 24 000 / 50 | 78 000 / 130 | 94 000 / 124 | 102 000 / 112 | 106 000 / 99 | 106 000 / 89 | 106 000 / 69 | 106 000 / 69 | 106 000 / 69 | 106 000 / 69 |
| Couple · siège 2 | 18 000 / 0 | 74 000 / 130 | 92 000 / 106 | 102 000 / 79 | 106 000 / 89 | 106 000 / 69 | 106 000 / 99 | 106 000 / 99 | 106 000 / 99 | 106 000 / 99 |

## Écus

Les Halles brutes sont estimées en extrapolant le débit de chaque relevé au jour suivant, avant plafond. Les caravanes comptent les gains effectivement crédités. Le stock moyen et les jours au plafond utilisent les relevés de J1 à J60. Les tributs et subsides se lisent versés / reçus.

| Profil | Halles brutes | Caravanes | Solde | Entretien des postes | Tributs | Subsides | Influence achetée | Stock moyen | Jours au plafond / 60 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 24 h/24 | 165 468 | 29 036 | 524 | 0 | 0 / 0 | 0 / 0 | 0 | 8 182 | 44 |
| Régulier · Prudent | 164 373 | 26 125 | 591 | 0 | 0 / 0 | 0 / 0 | 478 | 8 106 | 50 |
| Bâtisseur pressé | 162 220 | 22 168 | 594 | 0 | 0 / 0 | 0 / 0 | 338 | 8 127 | 44 |
| Occasionnel | 159 333 | 19 998 | 532 | 0 | 0 / 0 | 0 / 0 | 434 | 7 918 | 48 |
| Guerrier | 164 465 | 46 105 | 108 920 | 14 000 | 0 / 0 | 0 / 0 | 294 | 7 805 | 31 |
| Commerçant | 165 015 | 18 664 | 425 | 0 | 0 / 0 | 0 / 0 | 478 | 8 310 | 51 |
| Couple · siège 1 | 164 405 | 28 399 | 565 | 0 | 0 / 0 | 89 / 250 | 478 | 8 278 | 54 |
| Couple · siège 2 | 164 242 | 23 012 | 563 | 0 | 0 / 0 | 250 / 89 | 707 | 8 000 | 48 |

De J40 à J60, le Guerrier paie en moyenne **1 988 écus/j de solde**, soit **55 %** des recettes estimées (3 134 écus/j des Halles, 475 écus/j des caravanes). Sur 60 jours, la solde représente **0,23 à 0,32 %** des mêmes recettes chez les autres profils. Après recalage, le Guerrier finit à **8 715** écus au lieu de **9 176**. Son stock moyen passe de 7 918 à 7 805 écus.

Les sièges du Couple envoient chacun deux caravanes d’aide et se transfèrent 89 et 250 écus. Les débits et crédits se correspondent. Le 24 h/24 ne fait aucun achat dans ce parcours. Ses rattachements prioritaires arrivent avant qu’il puisse en financer l’accélération. `playtest_test` vérifie l’achat d’influence lorsque le robot lance un préparatif accélérable et dispose de la réserve nécessaire.

## Repas, territoire et attentes

Les champs donnent **4 000 repas/h** par capitale, soit **5 760 000 repas bruts** sur 60 jours. Ils couvrent les 4 000 habitants de départ. Le tableau compte les relevés à zéro repas en capitale et les pénuries signalées dans les bourgs. Les attentes sans action utile sont sondées toutes les 15 min, ou aux visites de 5 min pour le 24 h/24.

| Profil | Disettes capitale / bourgs | Cases perdues | Attentes > 8 h | Attente maximale | Manques les plus signalés |
|---|---:|---:|---:|---:|---|
| 24 h/24 | 0 / 0 | 0 | 0 | 7 h 55 | ambre 9 249, givre 1 003 |
| Régulier · Prudent | 0 / 8 | 0 | 0 | 7 h 45 | ambre 161, givre 64 |
| Bâtisseur pressé | 0 / 0 | 0 | 0 | 7 h 45 | ambre 255, givre 77 |
| Occasionnel | 0 / 2 | 0 | 0 | 7 h 45 | ambre 130, givre 67 |
| Guerrier | 0 / 7 | 0 | 0 | 7 h 45 | ambre 254, givre 36 |
| Commerçant | 0 / 0 | 0 | 0 | 7 h 45 | ambre 226, givre 66 |
| Couple · siège 1 | 0 / 7 | 0 | 0 | 7 h 45 | ambre 160, givre 64 |
| Couple · siège 2 | 0 / 2 | 0 | 0 | 7 h 45 | ambre 160, givre 63 |

Aucun robot bloqué plus de huit heures, et aucune case perdue. Au plus **10 cases hors capitale** par cité du jeu. Les cités du jeu gagnent au plus un rang par jour et restent au plus au rang cible calculé à partir des Académies des joueurs. Les relevés des trésors des cités du jeu de J1 à J60 restent positifs.

## Guerres, blocus et attrition

- **Guerrier.** Huit déclarations, huit paix, de 1 à 5 jours depuis la déclaration. Il engage cinq batailles après le préavis, toutes gagnées. Trois postes coûtent **14 000 écus** d’entretien, contre 6 300 au premier passage. Il active cinq blocus avec des détachements sur des cases neutres et les relève aux environs de deux jours ou à la paix. Treize avis d’usure sont relevés. Les baisses d’effectif entre deux sondes où l’échéance d’usure a avancé donnent une estimation de **69 départs** dans les détachements stationnés. Les cinq armées de 19 800 à 20 000 soldats au départ en comptent 11 772 à 15 278 à l’engagement.
- **Commerçant.** Silexbourg déclare la guerre à J6. La route est suspendue à J6,5 et repart au premier pas d’horloge après la paix de J11, 15 minutes plus tard. Le Commerçant reçoit aussi un avis d’attrition d’escorte.
- **Capitulations et tributs.** Aucun siège de capitale pendant le rejeu, donc aucun tribut. `war_map_test` vérifie le partage du tribut entre vainqueurs, sa dernière échéance, le siège d’une capitale et la paix séparée en présence d’alliés. La suite couvre aussi la caravane refoulée et le combat de blocus, y compris après relecture de la sauvegarde.

## Batailles et commerce

Les pertes cumulent les deux camps. Les durées couvrent les combats d’expédition et de campagne, hors trajets. Les voyages interceptés incluent les pillards.

| Profil | Expéditions / batailles de campagne | Durée min.–max. | Morts / blessés | Voyages réussis / interceptés |
|---|---:|---:|---:|---:|
| 24 h/24 | 23 / 0 | 5 s – 10 s | 148 / 501 | 73 / 61 |
| Régulier · Prudent | 18 / 0 | 5 s – 10 s | 113 / 388 | 83 / 52 |
| Bâtisseur pressé | 19 / 0 | 5 s – 10 s | 120 / 410 | 71 / 60 |
| Occasionnel | 17 / 0 | 5 s – 10 s | 106 / 365 | 67 / 63 |
| Guerrier | 7 / 5 | 5 s – 17 min 53 s | 15 207 / 52 534 | 77 / 45 |
| Commerçant | 19 / 0 | 5 s – 7 s | 133 / 437 | 65 / 66 |
| Couple · siège 1 | 12 / 0 | 6 s – 10 s | 71 / 250 | 138 / 61 |
| Couple · siège 2 | 19 / 0 | 5 s – 10 s | 120 / 411 | 116 / 67 |

Sur des gardes en plaine à effectif égal par camp, les sondes donnent 3 min 09 pour 50 soldats, 26 min 05 pour 1 000, 2 h 58 pour 10 000, 5 h 17 pour 30 000 et 5 h 33 pour 60 000.

## Recalage

- `Blockades.DAILY_ECUS` — **900 → 2 000 écus par poste et par jour**. Sur le premier passage du Guerrier, les Halles produisaient environ 3 134 écus/j de J40 à J60. Elles couvraient la solde de son armée de 20 000 soldats et l’entretien d’un poste, même si les caravanes ne rapportaient rien. Au nouveau tarif, ces dépenses atteignent environ 4 000 écus/j. Voir [Équilibrage](../equilibrage.md#blocus).
- L’horloge traite la coupure commerciale à l’heure exacte de la fin du préavis, y compris si le joueur se reconnecte après. La Chronique annonce le crédit effectivement reçu par chaque bénéficiaire d’un tribut partagé.

## Décisions pour Kévin

- **Écus des cités pacifiques.** Sept sièges sur huit sont au plafond à J60. Le Prudent y est à 50 relevés sur 60 malgré ses achats d’influence. Une fois les grands chantiers achevés, la solde pacifique représente une fraction des rentrées et les dépenses de rattachement s’espacent. Éviter durablement la saturation quand les dépenses ponctuelles sont terminées demanderait une dépense récurrente ou des recettes qui réagissent au stock.
- **Durée maximale d’un blocus.** Un poste peut durer tant que son propriétaire finance l’entretien. Un détachement neutre paie sa solde et s’use à partir de six heures. Garantir une durée maximale pour tous les budgets et effectifs demanderait une règle de durée ou d’usure supplémentaire.

L’import et les **42 suites Mayhem** passent sur la version finale. Sur les **488 relevés quotidiens**, de J0 à J60, et aux contrôles entre relevés, les huit sièges ne présentent aucun stock négatif ni autre écart de règles. Les suites de vallée et de guerre vérifient le crédit unique des dons, la reprise des routes après la paix et les échéances de tribut.
