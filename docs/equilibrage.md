# Équilibrage de la capitale

La capitale est au maximum quand ses quinze bâtiments, académie comprise, sont au niveau 5. La cible est de 35 à 60 jours avec quatre ou six visites courtes par jour, avec une capitale encore inachevée à J30. Le chronomètre part de la fondation.

## Premières minutes

Le joueur ne commence pas au niveau II : il l’atteint en quatre à cinq minutes. Rien ne le dirige. Un contour discret marque l’action conseillée dans la fiche ouverte, et la Chronique affiche le prochain objectif pour qui veut le lire.

| Repère | Partie rapide (joueur simple qui regarde toutes les 5 s) |
|---|---|
| Camp de bûcherons livré, un bûcheron au travail | 0:20 |
| Serre lunaire livrée (herbes, vivres) | 0:50 |
| Camp de bûcherons II, première amélioration de 45 s | 1:35 |
| Académie II, chantier de 2 min | 3:35 |
| Maëlys et 50 gardes rejoignent l’Académie | 3:35 |
| Une bande de pillards campe sur une case voisine | 4:35 |
| Pillards battus en 1 min 11 s de combat | 5:46 |
| Case libérée rattachée, premier territoire | 6:20 |

- La première construction dure 20 s pour le Camp de bûcherons, 30 s pour la Serre lunaire et 35 s pour le Jardin des simples. Les améliorations gardent leur durée de base (Camp de bûcherons II : 45 s, Académie II : 2 min), puis la courbe s’allonge : Camp de bûcherons III dure 54 min, Académie III plus de 2 h.
- Le Camp de bûcherons et la Serre livrés emploient chacune un habitant : le bois et les vivres arrivent tout de suite.
- La fondation finance le Camp de bûcherons, la Serre, le Camp de bûcherons II et l’Académie II, cristaux compris. La production ne suffirait pas : elle se compte en unités par heure. Le Jardin reste possible, mais il faut alors attendre un peu de bois pour l’Académie. La demi-recrue de l’ancienne dotation est devenue la marge du Camp de bûcherons II. Une dotation plus large (Jardin et Camp de bûcherons II payés d’avance) avançait la première arme de J16 à J8 dans l’audit : celle-ci garde exactement les mesures de référence.
- Au passage au niveau II, Maëlys (héroïne de niveau I) rejoint l’Académie gratuitement avec 50 gardes (une petite troupe venue avec elle, sans prendre d’habitants à la cité), avec sa scène d’arrivée. Une seule fois par partie, et par joueur en vallée. Une formation de Maëlys déjà lancée est remboursée. Une partie qui avait déjà passé le niveau II ne reçoit rien. Les autres héros se forment normalement.
- Une minute plus tard, une bande de pillards (40 fusiliers et 10 tirailleurs) campe sur la première case libre voisine de la capitale. Elle ne détruit rien et reste tant qu’on ne la chasse pas. Maëlys et 50 gardes la battent en un peu plus d’une minute ; 50 gardes sans héros perdent. Le combat se lance depuis la case ou l’onglet **Pillards** des expéditions, sans frais ni crédit de butin. Victoire : 30 bois, 20 herbes et 3 cristaux, et la case peut être rattachée.

## Rythme des combats

Le tour de référence du moteur dure 300 s. Le rythme selon la taille joue ce tour en 12 s × (soldats / 90)^0,75, de 5 s à 18 min 20 s depuis le [test grandeur nature 3](playtest/tgn3.md). L’effectif total engagé à l’ouverture fixe la durée. Une expédition est plafonnée à 72 tours et une campagne sur la carte, d’un joueur comme d’une cité du jeu, à 36 tours (`BATTLE_LIMIT_TURNS`), avec guerre de zone après 12 tours (`ZONE_AFTER_TURNS`, `war_siege.gd`).

| Rencontre | Tour | Durée du combat |
|---|---:|---:|
| 50 gardes contre 40 | 12 s | 1 min 27 s |
| Maëlys et 50 gardes contre les pillards | 13 s | 1 min 11 s |
| 200 gardes contre 200 | 37 s | 7 min 51 s |
| 1 000 gardes contre 1 000 | 2 min 03 s | 26 min |
| 10 000 gardes contre 10 000 | 11 min 31 s | 2 h 58 |
| Maëlys et 30 000 gardes contre 30 000 fusiliers | 18 min 20 s | 1 h 47 |

Les batailles d’expédition enregistrées avant ce rythme gardent leur tour de 300 s jusqu’à leur fin. Depuis la guerre (2026-12-07), les attaques des cités du jeu suivent elles aussi le rythme selon la taille : le « rythme de siège » à part des raids (24 fois plus lent, jusqu’à 72 h) est retiré. Un siège en cours d’une ancienne sauvegarde passe au rythme normal au chargement, avec ses frappes et ses pertes ; son temps écoulé est converti et ses échéances recalculées.

## Guerre entre nations

Règles de Kévin du 2026-12-07 ; code dans [diplomacy.gd](../scripts/diplomacy.gd), présentation dans le [README](../README.md#guerre-entre-nations). La guerre est un état entre nations (sièges et cités du jeu) ; une bataille se joue à l’intérieur d’une guerre.

| Réglage | Valeur | Rôle |
|---|---:|---|
| `NOTICE_SECONDS` | 12 h | Préavis entre la déclaration et l’effet de la guerre (attaques, commerce coupé, interceptions). Une nation qui rejoint une guerre a son propre préavis. |
| `TRIBUTE_SHARE` | 20 % | Part des rentrées d’écus du camp vaincu versée aux vainqueurs après la capitulation. |
| `TRIBUTE_DAYS` | 5 jours | Durée du tribut : un versement par jour, puis arrêt. |
| `BOT_PEACE_QUIET_DAYS` | 4 jours | Un humain propose ou accepte la paix après ce nombre de jours sans bataille contre l’ennemi (ou tout de suite après une défaite nette). |
| `BATTLE_LIMIT_TURNS` · `ZONE_AFTER_TURNS` | 36 · 12 tours | Plafond d’une bataille de la carte et début de la guerre de zone, au rythme selon la taille. |

- **Tribut.** Montant fixé à la capitulation : 20 % × rentrées d’écus d’un jour × 5 jours. Les rentrées d’un jour sont la production d’écus de la cité (Marché des Halles) et les gains des routes commerciales en cours (gain d’un voyage rapporté à sa durée) ; une cité du jeu n’a que ses routes. Chaque jour, le payeur verse ce qui reste dû divisé par les jours restants, dans la limite de ses écus (jamais de stock ni de trésor négatif) ; un manque est reporté au jour suivant, puis effacé au dernier jour. Le versement est partagé à parts égales entre les nations du camp vainqueur (un siège le reçoit dans la limite de son entrepôt, comme le gain d’une route ; une cité du jeu dans son trésor). Chaque nation du camp vaincu verse son propre tribut.
- **Capitale prise.** Personne ne perd sa cité : une capitale ou un bourg ne change jamais de mains. La capitale du chef d’un camp termine la guerre ; celle d’un simple membre le fait capituler seul (il quitte la guerre et verse le tribut). Les autres cases se prennent comme avant.
- **Paix séparée.** Une proposition vise une nation du camp adverse ; acceptée, la nation qui l’a faite quitte la guerre. La guerre se termine quand un camp est vide. Une bataille déjà engagée va à son terme ; une armée en marche rentre si la paix est signée avant son arrivée.
- **Cités du jeu.** Fréquence d’attaque inchangée (voir [Cités du jeu](#cités-du-jeu-bots--une-base-saine)) : la décision d’attaquer devient une déclaration de guerre, l’armée part à la fin du préavis. Le répit du siège visé (10 jours) court depuis la déclaration.

## Héros : niveaux et rangs

Règles validées par Kévin le 2026-12-05. Réglages dans `scripts/hero_progress.gd`, mesures par `tools/playtest/heros_niveaux.gd` (rythme) et `tools/hero_levels_audit.gd` (apport). Les contrôles sont dans `tests/strategy_test.gd`, `tests/balance_test.gd`, `tests/war_map_test.gd`, `tests/valley_session_test.gd`, `tests/notifications_test.gd` et `tests/ui_heroes_test.gd`.

- **Expérience des batailles.** Le héros qui mène une bataille gagne de l’XP : expédition (Lanternes, tour, pillards), campagne sur la carte (seule ou commune : chaque héros gagne la sienne) et défense d’une case. Socle contre 60 soldats (6 combattants avant les armées de masse) : victoire 24 XP, issue indécise 12, défaite 8. La taille de l’adversaire (initiaux et renforts) multiplie ce socle par √(soldats / 60), borné de 0,5 à 5 : 20 cerfs-lanternes 14 XP, une garnison de 60 gardes 24, un raid de 240 soldats 48, au plus 120. Les adversaires étant dix fois plus nombreux, l’XP d’une même bataille ne change pas. Une armée rappelée sans combat ne gagne rien.
- **Aucune pénalité.** Une défaite rapporte un peu d’XP et n’en retire jamais ; le héros n’est ni blessé ni tué et reste disponible.
- **Étude à l’Académie.** Un héros formé qui ne mène pas la troupe peut être mis à l’étude depuis sa fiche (« Mettre à l’étude », « Rappeler »). Une seule place : un héros à la fois. Le chef mis à l’étude laisse la troupe à un autre héros libre. 1 XP toutes les 10 670 s de partie, soit 8,1 XP par jour : le rang I en 21 jours. Un héros au repos sans étude ne gagne rien. Une notification annonce le passage de rang d’un héros à l’étude.
- **Niveaux.** 20 niveaux ; chaque niveau coûte au moins autant que le précédent. XP cumulée : niveau 5 (rang I) 170, niveau 10 (rang II) 430, niveau 15 (rang III) 840, niveau 20 (rang IV) 1 290.
- **Renfort des effets.** Avancement de 0 (niveau 1) à 1 (niveau 20) : chaque niveau compte 1, chaque rang 2,5 niveaux de plus (un rang vaut 3,5 niveaux). Les passives sont multipliées par 1 + 1,7 × avancement sur les troupes ordinaires, par 1 + 0,45 × avancement sur les troupes de prédilection (visées par une passive conditionnelle, déjà favorisées au niveau 1), l’active (part, points de moral, percée) par 1 + 0,2 × avancement. La recharge ne change pas ; une retenue de riposte et une percée restent sous 100 %. Le niveau 1 garde exactement les effets du catalogue : les anciennes batailles, les héros des bots et des repaires ne changent pas.

| Niveau | Passives (troupes ordinaires) | Passives (prédilection) | Active | Apport mesuré, 20 et 80 combattants |
|---:|---:|---:|---:|---:|
| 1 | ×1,00 | ×1,00 | ×1,00 | +20 à +38 % |
| 5 · rang I | ×1,38 | ×1,10 | ×1,04 | +25 à +40 % |
| 10 · rang II | ×1,82 | ×1,22 | ×1,10 | +30 à +43 % |
| 15 · rang III | ×2,26 | ×1,33 | ×1,15 | +34 à +46 % |
| 20 · rang IV | ×2,70 | ×1,45 | ×1,20 | +35 à +50 % |

L’apport est le plus grand effectif de la même troupe, sans héros, que N combattants menés battent, en attaque ou en défense, avec des gardes et avec la troupe de prédilection de chaque héros (hors terrain et équipement). Au niveau 20, 80 gardes menés battent en moyenne 114 gardes (+43 %, de +38 % pour Orren à +49 % pour Liora et Izel) ; aucun héros ne dépasse +50 %, même avec sa troupe de prédilection (Maëlys avec 80 arcanistes : +50 % tout juste). L’apport ne recule jamais d’un rang à l’autre.

Une progression uniforme ne tenait pas les deux repères : multiplier toutes les passives et l’active par 1,6 au niveau 20 portait les troupes de prédilection, déjà à +35 à +38 % au niveau 1, à +65 %, et les gardes à +35 % seulement. D’où la progression plus faible des troupes de prédilection et de l’active.

### Rythme mesuré

Parties simulées de 75 jours (`tools/playtest/heros_niveaux.gd -- --days=75 --profiles=guerrier,prudent,occasionnel,couple`, horloge ×1000, géographie historique). Jour où le premier héros de la cité atteint le niveau ; XP du héros le plus avancé. « Étude seule » : un héros formé mis à l’étude le premier jour, sans aucune bataille, la cité avançant avec les règles du jeu.

| Parcours | Combats | XP J7 | XP J14 | XP J21 | XP J45 | XP J75 | Niveau 2 | Niveau 5 (rang I) | Niveau 10 (rang II) | Niveau 15 (rang III) | Niveau 20 (rang IV) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Guerrier (joueur actif) | 61 | 176 | 372 | 540 | 1 110 | 1 290 | J2,3 | J6,6 | J16,6 | J33,9 | J53,0 |
| Prudent | 21 | 28 | 70 | 140 | 252 | 280 | J7,0 | J31,5 | — | — | — |
| Joueur occasionnel | 24 | 14 | 70 | 154 | 280 | 322 | J9,0 | J24,2 | — | — | — |
| Couple coopératif, cité 1 | 12 | 42 | 70 | 98 | 126 | 154 | J6,0 | — | — | — | — |
| Couple coopératif, cité 2 | 19 | 56 | 70 | 140 | 224 | 252 | J5,6 | J30,5 | — | — | — |
| Étude seule | 0 | 56 | 113 | 170 | 364 | 607 | J4,4 | J21,0 | J53,1 | J103,8 | J159,4 |

Repères tenus : rang I dans la première semaine de combats réguliers (J6,6), niveau 10 vers deux semaines et demie (J16,6), niveau 20 seulement en fin de longue campagne, après J45 (J53,0) ; par l’étude seule, rang I en trois semaines (J21,0). Les autres profils ne combattent que pour l’objectif du jour « victoire » : leur héros atteint le rang I vers J24–J31.

**Écart au repère « étude environ 8 fois plus lente ».** Le joueur actif gagne 24,7 XP par jour jusqu’à J45 ; l’étude en donne 8,1, soit 3 fois moins. Les deux repères ne tiennent pas ensemble sur ce joueur : avec un rang I à J6,6 en combattant, une étude 8 fois plus lente donnerait le rang I vers J53, pas en trois semaines. Le réglage suit le repère chiffré (rang I en trois semaines d’étude). Pour une étude 8 fois plus lente, passer `STUDY_SECONDS_PER_XP` à environ 28 000 s (rang I vers J55). Le Guerrier ne combat presque plus après J60 (+20 XP de J60 à J90 avec la courbe précédente) : le niveau 20 est réglé pour tomber avant cet essoufflement.

## Héros d’événement

Décision de Kévin du 2026-12-05. Une partie des héros se forme à l’Académie au niveau requis ; Maëlys est offerte au niveau II ; Izel, Bastien, Ysée et Constance ne se forment plus et rejoignent l’Académie sur un exploit, une seule fois par partie (par joueur en vallée). Réglages et suivi dans `scripts/hero_events.gd`, contrôles dans `tests/strategy_test.gd`, `tests/bourg_test.gd`, `tests/war_map_test.gd`, `tests/exchange_test.gd`, `tests/battle_test.gd`, `tests/balance_test.gd`, `tests/notifications_test.gd`, `tests/goals_test.gd` et `tests/ui_heroes_test.gd`.

| Héros | Exploit | Progression affichée |
|---|---|---|
| Izel Lieverre | Une fièvre frappe un bourg : 60 herbes livrées depuis la capitale avant la fin de la fièvre (12 h). | Fièvre en cours et délai restant. |
| Bastien Rivet | Première victoire contre la Garnison du Voile (expédition de la tour) ou contre une case ou une cité d’un royaume humain (Haut-Regain, Silexbourg). Une victoire sur un repaire, les esprits des Lanternes ou les pillards ne compte pas. | — |
| Ysée Courteplume | 10 caravanes du joueur arrivées sans perte, en cumul : voyages des routes commerciales, ravitaillements de bourg, livraisons à l’autre cité (un surplus renvoyé n’est pas une perte), herbes contre la fièvre. | « Caravanes sans perte : 6 / 10 ». |
| Constance Delorme | Évacuation d’une case attaquée (ordre `evacuer`) qui met au moins un villageois à l’abri : l’évacuation rend tous les résidents et travailleurs à leur cité. | — |

- **Fièvre.** Rare : au plus tôt au niveau III de l’Académie, quand la cité a au moins un bourg. Elle frappe 8 à 24 h plus tard (tirage fixe par cité), le bourg le plus peuplé. La Chronique l’annonce et une notification prévient à son début, puis 3 h avant sa fin si les herbes ne sont pas parties. La caravane d’herbes suit le trajet d’un ravitaillement (environ une minute et demie pour un bourg voisin) : un envoi qui arriverait après la fin est refusé.
- **Fièvre manquée.** Petite conséquence : le bourg produit 25 % de vivres en moins pendant 24 h, sans perte d’habitant ni de bourg. Une autre fièvre revient 3 à 5 jours plus tard, jusqu’à ce qu’Izel soit venue. La baisse s’applique à l’heure exacte, même pendant un rattrapage hors ligne.
- **Anciennes sauvegardes.** Un héros d’événement déjà formé le reste, sans seconde arrivée ; Izel déjà formée dispense de la fièvre. Une formation d’Izel ou d’Ysée lancée avant la décision se termine ; si l’exploit arrive avant, elle est remboursée (540 herbes et 90 cristaux pour Izel, 315 herbes et 48 cristaux pour Ysée).
- **Constance retouchée.** Jamais accessible jusqu’ici, Constance ne tenait pas le repère des niveaux (80 gardes menés au niveau 20 battent au moins 8 gardes de plus qu’au niveau 1) : les gardes comptaient comme sa troupe de prédilection, qui progresse peu. « Rangs serrés » vise désormais les unités de ligne des Royaumes humains, et « Ordre du fanion » passe à +10 % d’attaque et +10 % de vie (au lieu de +8 % et +8 %). Mesures avec 80 combattants : gardes 96 au niveau 1 (+20 %), 112 au niveau 20 (+40 %) ; fusiliers 99 (+24 %) puis 107 (+34 %). Bastien tient les repères sans retouche (gardes 97 puis 113, servants de batterie 106 puis 109).

## Quêtes

Décision de Kévin du 2026-12-05 : certains héros se méritent par une **quête scénarisée**, plus dure qu’un exploit, en plusieurs étapes et avec un choix moral. Moteur piloté par des données dans `scripts/story_quests.gd` (table `QUESTS`) ; effets temporaires dans `scripts/quest_effects.gd`. Contrôles dans `tests/support/story_quest_cases.gd` (joués par `tests/strategy_test.gd`, ou seuls par `tests/quest_test.gd`) et `tests/ui_heroes_test.gd`. Les valeurs ci-dessous sont des **repères modestes, à ajuster en jouant** : chacune est une seule valeur dans `QUESTS`.

**Quête pilote : « Le cachot oublié » (Agathe Cléclose).** Agathe ne se forme plus (elle coûtait 270 herbes et 54 cristaux, 8 h, au niveau III) : elle ne s’obtient que par cette quête.

| Étape | Déclenchement ou action | Coût | Durée |
|---|---|---|---|
| 1. L’appel du soir | Académie niveau III atteinte (Chronique + notification « Trois élèves manquent à l’appel du soir. ») | — | — |
| 2. Enquête | « Ouvrir l’enquête » (fiche de l’Académie ou écran de récit) | — | 30 min |
| 3. Indice | « Fouiller la loge » (lanternes) | 40 herbes | 1 h |
| 4. Découverte | « Décider de son sort » : la sonnette murée, le cachot, Agathe et sa citation | — | immédiat |
| 5. Choix | « La dénoncer » ou « L’engager » | — | immédiat |

| Choix | Conséquences |
|---|---|
| La dénoncer | Agathe quitte l’Académie (galerie « A quitté l’Académie »). Jusqu’à 2 000 habitants arrivent immédiatement, selon les logements libres. Production hors repas +10 % pendant 24 h. |
| L’engager | Agathe rejoint l’Académie au niveau 1, avec sa scène d’arrivée. Pendant 24 h, le palier de croissance de 1 000 habitants passe de 60 min à 66 min 40 s. |

- **Durée totale.** 1 h 30 min d’actions, plus le temps de lecture ; 40 herbes en tout.
- **Effets temporaires.** Ils s’appliquent à la seconde près, même pendant un long rattrapage hors ligne (le calcul s’arrête à leur début et à leur fin), puis disparaissent de la sauvegarde. Plusieurs effets du même type s’additionnent.
- **Vallée.** Chaque joueur a sa quête, calculée par le serveur ; l’autre siège n’en voit rien.
- **Anciennes sauvegardes.** Sans état de quête, la quête démarre au retour si l’Académie est déjà au niveau III. Agathe déjà formée reste dans la troupe et la quête ne se déclenche pas ; une formation d’Agathe en cours se termine, sans quête.
- **Pistes de réglage.** Pour une quête plus dure : allonger la fouille (`seconds`), monter son coût (`cost`), ou demander une ressource plus rare. Pour un choix plus net : porter le bonus de production à +15 % ou le malus de croissance à −20 %, ou prolonger la durée (`seconds` des effets, 24 h aujourd’hui).

## Courbe des chantiers

Une cité ouvre sa deuxième file de construction dès l’Académie II. Construire ou améliorer l’Académie occupe une file. Une parcelle accueille un seul chantier à la fois. Chaque commande conserve son échéance dans la sauvegarde, y compris le chantier unique des anciennes parties.

Les durées normales des niveaux I à III restent celles du catalogue. Pour atteindre le niveau IV, `LEVEL_IV_TIME_FACTOR` passe de 420 à **800**. Pour le niveau V, `LEVEL_V_TIME_FACTOR` passe de 1 340 à **2 640**. Ces facteurs multiplient la durée de base du bâtiment. La bibliothèque applique toujours sa réduction à l’Académie. La borne basse passe de **35,84 à 34,33 jours de jeu**. Elle suppose les stocks illimités, une bibliothèque de niveau V disponible dès la fondation et les deux files occupées dès l’Académie II. Le calcul inclut les raccourcis du tutoriel. [Rejeu des profils](playtest/tgn3.md#deux-chantiers)

Les chantiers guidés du camp, de la serre, du jardin et de l’Académie II prennent **5 s**. Les premiers gardes de l’ancien parcours se forment en **5 s**. Maëlys arrive à la livraison de l’Académie II, les pillards apparaissent **2 s** après et le combat guidé de référence dure **15 s**. Les autres ordres utilisent les durées normales. Une attente du tutoriel laisse jouer et se ferme après **20 s** si l’événement manque.

| Niveau visé | Durée d’un chantier | Ordre de grandeur du prix de base |
|---|---:|---:|
| 1, première construction d’une parcelle | 35 s (Jardin) à 3 min 40 s | ×1 |
| 2 | 45 s à 5 min 48 s | ×1 pour les fondations, ×1,46 sur les parcelles |
| 3 | 54 min à 4 h 24 | ×7 |
| 4 | 5 h 15 à 25 h 40 | ×28 |
| 5 | 16 h 45 à 81 h 53 | ×145 |

L’académie commence par un chantier de 2 minutes. À partir du niveau 3, chaque amélioration demande aussi de la pierre et des écus. À partir du niveau 4, elle demande des cristaux. Ces suppléments sont calculés sur la durée de base du bâtiment et le multiplicateur de prix. Ils donnent du travail à la carrière, au marché et à l’atelier d’alchimie. Les meilleurs rendements libèrent ainsi des choix de dépense pendant les chantiers longs.

La réserve de production d’une cité augmente d’un facteur 1,6 à chaque niveau d’académie. À la fondation, elle contient au maximum 3 000 bois, 2 400 herbes, 1 900 pierres, 1 400 écus, 600 cristaux, 750 000 repas, 100 unités de fer et 16 unités de chaque essence. Ces plafonds freinent l’accumulation passive. Une ancienne partie garde ses bâtiments, ses stocks et les échéances des travaux payés. Les livraisons et le butin peuvent faire dépasser la réserve de production.

## Dépenses et approvisionnement

| Ressource | Dépenses principales |
|---|---|
| Bois et herbes | Bâtiments de la capitale, exploitations, troupes et expéditions |
| Pierre et écus | Travaux urbains à partir du niveau 3, exploitations avancées et recherches. Le Marché des Halles et les routes commerciales fournissent les écus. |
| Cristaux | Académie, travaux urbains à partir du niveau 4 et recherches |
| Vivres | Consommation des habitants, ravitaillement des bourgs, Signaux de lisière et Chartes des bourgs |
| Fer | Pavois de scories, Cadence des batteries et modernisation des fortins |
| Ambre, givre et foudre | Armes, artefacts et recherches. L’ambre et la foudre servent aussi aux tours de guet avancées, le givre aux fortins avancés. |

L’affectation aux fermes et à la serre passe en premier, avec une marge de vivres pour les blessés. Le bourg du Gué se spécialise en vivres, avec un ravitaillement si sa réserve se rapproche d’une journée d’autonomie.

Sur la carte, les améliorations de niveau 3 et plus ajoutent de la pierre et des écus. Leur coût croît comme le carré du niveau en cours. Les fortins de niveau 4 et 5 utilisent du fer et le niveau 5 demande aussi 3 givres. Les tours de guet de niveau 4 et 5 demandent de l’ambre, avec 2 foudres au niveau 5.

Le Marché des Halles fournit la production locale d’écus. Les routes commerciales ajoutent les recettes des caravanes. Les anciens comptoirs d’achat et de vente ont été retirés le 2026-12-06. [Commerce](#commerce)

### Solde et influence achetée

- **Solde.** `ArmyUnits.ECUS_PER_SOLDIER_DAY` vaut **0,10 écu** par soldat et par jour de jeu. Tous les soldats comptent, en formation, à la caserne, en expédition, en garnison, en campagne ou en escorte. La production et la solde sont réglées au prorata du temps écoulé, même en rattrapage. 50 gardes coûtent **5 écus/jour**, 300 coûtent **30 écus/jour**, et 20 000 coûtent **2 000 écus/jour**. En fin de partie, les Halles du Guerrier du TGN3 produisent environ 3 100 écus/jour bruts avec leurs bonus, auxquels s’ajoutent les caravanes. L’armée de 20 000 soldats absorbe environ 60 % de ces recettes.
- **Départ et impayés.** Les 12 écus de fondation (`World.STARTING_ECUS`) paient plus de deux jours pour les 50 gardes de Maëlys. Au relevé quotidien (`ArmyUnits.PAY_PERIOD`), si une part de la solde reste impayée et que le coffre est vide, 10 % des soldats (`ArmyUnits.UNPAID_DESERTION_SHARE`), arrondis au-dessus, quittent l’armée. Ils redeviennent habitants dans la limite des logements. La réserve et la formation sont touchées avant les troupes engagées. L’iPhone peut prévenir d’un risque de désertion sur la base de l’état connu, et le jeu signale les départs effectifs. Les anciennes sauvegardes gardent leur stock et leurs effectifs au chargement, et leur premier relevé se fait un jour de jeu après le dernier instant sauvegardé.
- **Cités du jeu.** Même tarif journalier, par garnison et par case tenue (capitale comprise), plus les escortes et les raids en cours au relevé. Leur trésor reçoit chaque jour 0,105 écu par poste de garnison prévu et par case (`Bots.ECUS_PER_GARRISON_POST`) et 12 écus par rang pour les escortes et raids (`Bots.ECUS_PER_RANK_FOR_AWAY`). Les garnisons du rang V restent finançables, y compris les 21 000 soldats par case des grandes cités humaines. Le commerce continue d’alimenter le même trésor.
- **Stabiliser.** La perte d’une case instable est repoussée de 24 h (`Influence.STABILIZE_PERIOD`). Le temps restant se fige pendant ces 24 h. La production reste à 50 %. Le paiement coûte **40 × n² écus** (`Influence.STABILIZE_BASE_PRICE`), où `n` est le numéro de l’achat pendant l’instabilité en cours (40, 160, 360, 640…). Le bouton revient quand la protection expire si la case est encore instable. Une case que la population suffit de nouveau à tenir repart au premier tarif en cas de nouvelle instabilité.
- **Accélérer.** Réduit de moitié l’effort restant (`Territory.CLAIM_ACCELERATION_SHARE`). Le bouton est proposé si le temps gagné atteint 10 s de jeu (`CLAIM_ACCELERATION_MIN_SECONDS`). Le prix est de **25 écus + 4 par case de distance à la ville qui rattache + 1 par tranche de 5 s gagnée**, arrondie au-dessus (`CLAIM_ACCELERATION_BASE_PRICE`, `CLAIM_ACCELERATION_PRICE_PER_HEX`, `CLAIM_ACCELERATION_SECONDS_PER_ECU`). Le serveur calcule le prix et le gain sur l’état courant. La file de travaux obligatoire pour Grand Maître garde son plancher de plus de 30 jours.

## Commerce

Règles validées par Kévin le 2026-12-06 ; réglages dans [commerce.gd](../scripts/commerce.gd). Le Marché d’achat et de vente aux comptoirs est retiré.

- **Marchés.** Le Marché des Halles de la cité (famille « marché ») et le marché bâti sur une case tenue (34 bois, 12 herbes, 55 s ; améliorations comme les autres bâtiments de case) sont des marchés de niveau I à V. Chaque cité du jeu a un marché à son cœur : niveau II pour l’Aube et les Cendres, qui l’agrandissent avec leur trésor (niveau V au plus), niveau I pour les humains (voir [Cités du jeu](#cités-du-jeu-bots--une-base-saine)). Une ancienne partie garde son Marché des Halles comme marché de capitale.
- **Routes tenues** = somme des niveaux des marchés du joueur (Halles I + marché de case II : trois routes). Une route relie la capitale à un marché : un des siens, le Marché des Halles de l’autre cité ou une cité du jeu, à 30 cases au plus. Une seule route par marché.
- **Voyage.** Une caravane fait l’aller-retour en boucle, sans rien transporter : chaque voyage rapporte **14 × distance^1,5 écus** (distance en cases entre la capitale et le marché, fixée au départ), sans dépenser de ressource. Le voyage dure **2 × (1 h de chargement + temps du chemin)**. Le chemin est le plus court en temps ; une case coûte la moitié du temps d’une armée (plaine 30 min, lande 37 min 30, forêt 45 min, colline 1 h, montagne 1 h 30). Comme le chargement est fixe et le gain plus que proportionnel à la distance, une route plus longue rapporte plus par voyage **et** par heure.
- **Terres étrangères.** Une case tenue par une autre civilisation (cité du jeu ou autre joueur) se traverse sans péage, **deux fois moins vite**. Point d’accroche des contrats de passage : `Commerce.passage_multiplier` lit `passage_contracts["hôte>invité"].speed` (1,0 rendra la vitesse normale, jusqu’à 0,5 plus rapide) ; la séance sur les accords le remplira.
- **Pillards.** Chaque case du chemin hors de ses terres expose la caravane : 1 en terre neutre, 0,5 en terre étrangère, 3 sur un repaire, multiplié par (1 + distance à ses terres / 6). Probabilité d’attaque = 1 − e^(−0,01 × exposition), au plus 50 %. La bande compte, en compagnies de 10 soldats, 2 fusiliers + 1 par 10 points d’exposition (12 au plus) et 1 tirailleur + 1 par 20 points (6 au plus) : de 30 à 180 soldats.
- **Guerre.** Une civilisation en guerre effective contre le propriétaire ([Guerre entre nations](#guerre-entre-nations) : préavis de 12 h écoulé, jusqu’à la paix) intercepte sur ses terres et à une case de ses armées : 30 % par case concernée, au plus 95 %. Une route vers le marché d’une nation du camp adverse est suspendue pendant la guerre et reprend au premier instant de paix ; aucune route ne s’ouvre vers une nation en guerre déclarée contre soi. Sa patrouille : 40 gardes + 20 par case et 20 fusiliers + 10 par case (10 cases comptées au plus).
- **Interception.** La caravane prise perd l’or de son voyage ; la route reprend **6 h** plus tard. Aucune perte définitive. Le tirage est déterministe (même résultat en solo, sur le serveur et hors ligne).
- **Escorte.** Des soldats de la réserve sont affectés à une route ; ils quittent la réserve (indisponibles pour les expéditions, campagnes et renforts) et la rejoignent à la fermeture de la route. Attaquée, l’escorte combat les assaillants avec le moteur de bataille (72 tours au plus, avec les technologies et armes de la cité) : victoire ou combat indécis, la caravane passe ; défaite, elle est prise. Les morts sont perdus, les blessés rentrent en convalescence à la capitale. Les cités du jeu escortent leurs caravanes de 2 gardes par rang (4 au rang II, ×1,5 chez les humains), remis à niveau chaque jour.
- **Cités du jeu.** Chaque jour, une cité trace les routes que son marché peut tenir vers le marché le plus rentable par heure, risque compris ; une cité de l’Aube ou des Cendres en garde une vers un marché de joueur quand il y en a un à portée. Leurs écus vont à leur trésor.
- **Absence.** Les voyages sont réglés à leur seconde exacte, même hors ligne. Le bilan d’absence résume les voyages, les écus gagnés, les caravanes défendues et interceptées (ces dernières parmi les menaces). Le journal des événements est supprimé : une interception, une défense, une route fermée ou bloquée n’écrit plus rien au journal. Elles apparaissent dans le bilan d’absence et dans l’activité ; la caravane perdue reste visible sur sa route (« Reprise · 3 h ») jusqu’à la reprise ; la notification de l’iPhone annonce à l’avance une caravane qui sera prise (tirage et combat d’escorte déterministes, sur l’état actuel). Les voyages ordinaires ne sont pas annoncés.
- **Interface.** Fiche du marché (Halles, marché de case, onglet Marché) : « Routes 1 / 2 », chaque route avec son gain par heure, « Nouvelle route ». Le tracé se fait sur la carte (marchés atteignables cerclés d’or) ; avant de valider : gain estimé par heure, aller-retour, cases étrangères, risque et bande à attendre, escorte. L’ordre « ouvrir » accepte l’escorte en troisième argument (une seule réponse du serveur).

### Repères (carte historique, depuis Pandagart)

| Route | Distance | Aller-retour | Gain d’un voyage | Écus par heure | Risque (pillards) | Après risque |
|---|---:|---:|---:|---:|---:|---:|
| Marché de case en plaine | 2 | 4 h | 40 | 10,0 | 0 % | 10,0 |
| Cendrecime | 2 | 6 h | 40 | 6,7 | 1 % | 6,6 |
| Clairval | 3 | 7 h 30 | 73 | 9,7 | 2 % | 9,5 |
| Haut-Regain | 12 | 19 h | 582 | 30,6 | 20 % | 24,6 |
| Silexbourg | 16 | 26 h 18 | 896 | 34,1 | 30 % | 24,1 |
| Val-du-Cerf | 19 | 23 h 30 | 1 159 | 49,3 | 35 % | 31,9 |
| Vallée v2 : Brumelac | 22 | 30 h | 1 445 | 48,2 | 45 % | 26,6 |

« Après risque » retire seulement l’or des caravanes prises, sans les 6 h d’arrêt. Une escorte de 120 gardes repousse la bande qui guette Haut-Regain (`tests/balance_test.gd`). Une route longue escortée rapporte donc 3 à 5 fois une route courte interne ; sans escorte, encore 2,5 à 3 fois en moyenne. Cendrecime, à 2 cases mais dont la halle est en terre étrangère (ralentie), rapporte moins qu’un marché de case à la même distance. Le coût de l’escorte est l’immobilisation des soldats et leurs pertes éventuelles.

Réglages à ajuster : `GAIN_BASE`, `GAIN_EXPONENT`, `LOAD_SECONDS`, `STEP_SECONDS`, `FOREIGN_SLOWDOWN`, `BANDIT_RATE`, `BANDIT_MAX`, `BANDIT_DISTANCE`, `WAR_TILE_CHANCE`, `HALT_SECONDS`, `BOT_MARKET_LEVEL`, `BOT_ESCORT`.

### Test grandeur nature (2026-12-06)

Mesuré avec `tools/playtest/run_all.gd` (60 jours, ×1000), avant (comptoirs d’achat et de vente) et après (routes commerciales), sur la même version par ailleurs. Les robots ouvrent la route la plus rentable par heure, risque compris, dès qu’un marché a une place libre ; le commerçant escorte ses routes exposées de 4 gardes. [Résultats complets](playtest/resultats.md)

| Profil | Maître avant | Maître après | Académie V avant | Académie V après | Routes à J60 | Voyages · écus · prises |
|---|---:|---:|---:|---:|---:|---|
| Prudent | J22,46 | J22,46 | J12,64 | J12,64 | 5 | 267 · 21 371 · 56 |
| Bâtisseur pressé | J10,67 | J10,67 | J6,64 | J5,93 | 5 | 256 · 26 154 · 47 |
| Guerrier | J13,25 | J13,25 | J6,64 | J6,64 | 5 | 231 · 22 572 · 67 |
| Commerçant | J17,75 | J17,75 | J6,22 | J6,22 | 5 | 261 · 29 356 · 53 |
| Couple, cité 1 | J11,50 | J11,50 | J12,64 | J12,64 | 5 | 141 · 26 993 · 66 |
| Couple, cité 2 | J10,50 | J10,50 | J12,68 | J12,68 | 5 | 101 · 18 542 · 76 |
| Joueur occasionnel | J28,25 | J28,25 | J15,18 | J15,18 | 5 | 256 · 24 732 · 55 |
| 24 h/24 | J2,87 | J3,05 | J9,66 | J7,11 | 5 | 267 · 32 134 · 57 |

- Le titre de Maître ne recule que pour le profil 24 h/24 (+6 %, sous la limite de 15 %) ; l’Académie V arrive au même jour ou plus tôt. Les écus ne limitaient pas ces paliers : le Marché des Halles et les routes en fournissent assez.
- Sur 60 jours, une cité gagne 18 500 à 32 000 écus par ses routes, soit 13 à 22 écus par heure en moyenne pour cinq routes (Marché des Halles V). Le manque d’écus du profil 24 h/24 passe de 2 775 à 1 234 relevés.
- Environ une caravane sur cinq est prise sans escorte (une sur deux pour la seconde cité du couple, dont les routes sont plus longues et plus exposées). L’escorte de 4 gardes du commerçant a toujours perdu : il en faut une douzaine contre une bande de route longue (voir les repères ci-dessus). Piste de réglage : plus de gardes pour le robot, ou une bande plus petite.
- Effet sur l’audit économique (`tests/balance_test.gd`) : sans vente de surplus, le bois n’a plus de débouché. Les ouvriers du bois passent plus tôt aux filons d’ambre et le Prisme arrive vers J8 au lieu de J16 ; la capitale complète garde ses dates (J50,68 et J47,68). Les repères du test suivent : première arme entre J7 et J16, et seule la pierre est exigée des gisements de fin de partie.

## Expéditions et blessés

Chaque capitale dispose d’un maximum de huit crédits de butin. Un départ récompensé réserve un crédit. La capitale le récupère si l’expédition échoue. La recharge commence dès le premier départ depuis un seau plein et ajoute un crédit toutes les trois heures, y compris pendant une absence. Une expédition engagée sans crédit reste sans butin jusqu’à son terme. L’écran des expéditions affiche le délai avant le prochain butin.

Au retour, les blessés occupent les logements disponibles. Les autres attendent en convalescence et figurent dans la chronique. Chaque heure, la cité accueille autant de blessés que les places libres et la réserve le permettent, au coût d’un repas par personne.

## Recherche et forge

L’arbre passe de 12 à 20 recherches. Les 12 premières conservent leurs effets, leurs prérequis, leur prix et leur durée de 90 secondes à 8 heures. Une seule étude avance à la fois, même en l’absence du joueur. Les nouveaux rangs prolongent les deux branches. Le Serment des compagnies demande la Trempe des trois veines et les Ententes des gisements.

| Branche | Recherche | Durée | Effet |
|---|---|---:|---|
| Économie | Ateliers de la vallée | 7 j | +5 % de bois |
| Militaire | Rondes des cols | 8 j | +2 de défense aux tireurs |
| Économie | Greniers de relais | 8 j | +6 % de vivres |
| Militaire | Gardes des convois | 9 j | +2 de bouclier aux unités de ligne |
| Économie | Alambics à contre-courant | 9 j | +8 % de cristaux |
| Militaire | Trempe des trois veines | 15 j | +8 % de défense à la cavalerie et accès à la Cuirasse des trois veines |
| Économie | Ententes des gisements | 17 j | +8 % de production pour les trois essences |
| Militaire | Serment des compagnies | 20 j | +1 d’initiative et +5 % de défense aux unités de ligne, accès à l’Étendard des compagnies |

La carte compte quatre filons d’ambre, six de givre et quatre de foudre, répartis à parts égales entre les deux capitales. Un poste produit 0,04 essence par heure et par point de qualité avant bonus. Sur un filon de qualité 2, un ouvrier extrait donc 1,92 unité par jour. Chaque filon propose autant de postes que sa qualité. Exploiter davantage de postes ou prendre un second filon accélère l’équipement et les recherches qui consomment les mêmes stocks.

Le Prisme d’ambre demande 8 ambres. Le Sceau des Lanternes en demande 15 ainsi que 9 givres. La Cuirasse des trois veines et l’Étendard des compagnies utilisent les trois essences et des ressources de la capitale. Les deux recettes s’ouvrent à la fin de leur recherche respective. Chaque objet peut être forgé une fois par cité.

Un héros formé porte un artefact à la fois et garde son équipement en campagne. Un artefact retiré revient aussitôt dans la réserve. L’armurerie affecte chaque arme à un seul type compatible parmi les unités recrutables de la cité. Les affectations et les technologies acquises sont prises en compte au départ d’une armée. Dans une expédition commune, les deux contingents combattent avec le contexte de l’armée de tête.

Au niveau 1, un héros vaut 20 à 40 % d’effectifs en plus, quelle que soit la taille de l’armée (ses niveaux portent cet apport jusqu’à +50 % au plus, voir [Héros : niveaux et rangs](#héros--niveaux-et-rangs)) : 5 gardes menés battent 6 gardes, 20 en battent 24 sans en battre 28, 80 en battent 96 sans en battre 112. Ses passives sont des pourcentages qui s’appliquent aux troupes de toutes les factions : une part générale (8 à 12 % d’attaque et de vie) et une part pour ses troupes de prédilection, affichée sur sa fiche sous « Brille avec ». Son pouvoir actif se mesure sur la troupe menée : dégâts bonus et percée en part de l’attaque totale, barrière et soin en part des PV debout (le soin relève aussi des blessés), ralliement en points de moral au-delà de 100, interruption en part de la frappe adverse retenue. `tests/balance_test.gd` vérifie ces repères pour chaque héros, avec des gardes et avec sa troupe de prédilection, en attaque comme en défense. Un héros se forme en 2 h au niveau I, 4 h au niveau II, 8 h au niveau III et 12 h au niveau IV, avant l’accélération de la bibliothèque. Une formation lancée avant ces durées garde son échéance.

## Joueur simulé

- Quatre visites à 8 h, 12 h 30, 19 h et 22 h. Le parcours à six visites joue à 8 h, 10 h 30, 13 h, 16 h, 19 h et 22 h. Les files tournent aussi pendant les dix heures sans visite la nuit.
- La visite commence par les affectations de la main-d’œuvre. Elle lance ensuite le premier chantier urbain abordable parmi l’académie, les parcelles ouvertes et les améliorations. La priorité va aux bâtiments de niveau inférieur, avec la carrière et le marché en tête de ce groupe.
- La ville rattache des cases proches, fonde le bourg du Gué et cherche le chemin libre le plus court vers le fer et les essences. Elle exploite un gisement par ressource rare avec un ouvrier, en fonction des études et des recettes accessibles ou sur le point de l’être. Les deux centres développent des exploitations utiles quand leurs files sont libres. Les habitants libres renforcent en particulier les scieries et les carrières les plus riches.
- Les études initiales abordables passent en premier, économie puis militaire. Pour les études avancées, le joueur suit l’ordre des rangs du catalogue dès que les prérequis sont acquis et attend d’avoir le budget de la prochaine étude. La visite lance au plus une étude et forge au plus un objet, avec le budget qui reste après le chantier prioritaire.
- Le joueur vise d’abord le Prisme d’ambre pour ses arcanistes, puis le Sceau des Lanternes pour Flamme. Il continue avec l’Arc de brume des éclaireurs, l’Estoc du relais des gardes et les artefacts compatibles, selon leur prix et leur disponibilité. Flamme passe du Sceau à la Montre des passes, puis au Vitrail des serments, à la Cuirasse ou à l’Étendard lorsqu’ils sont disponibles. Le joueur attend le retour du héros avant de changer son artefact.
- Chaque place libre de ses marchés reçoit la route la plus rentable par heure, risque compris. Aux Lanternes, une expédition mobilise six éclaireurs quand les cristaux peuvent servir et que la réserve de vivres permet d’accueillir les blessés.

- La ville ne rattache aucune case au-delà de sa capacité d’influence, rattachements en cours compris (voir ci-dessous).

## Population en personnes et vivres en repas (P1)

La fondation compte **4 000 habitants pour 10 000 logements**, avec **24 000 repas**. Chaque habitant consomme un repas par heure. Le logement ajoute 4 000 places par niveau d’Académie et une place par poste d’atelier. L’affectation manuelle déplace jusqu’à 500 personnes par pression, selon les places et les habitants libres.

Les champs de chaque capitale, y compris celles des cités du jeu, produisent **4 000 repas par heure** (`CAPITAL_FIELDS_FOOD_PER_HOUR = STARTING_POPULATION × FOOD_PER_RESIDENT`, dans `scripts/world.gd`). Cette récolte fixe couvre les habitants de départ sans parcelle ni poste de travail. La croissance et les soldats demandent des repas supplémentaires, fournis par les jardins, les serres et les gisements. Les champs prennent effet au chargement avec le stock déjà enregistré. La carte partagée utilise le protocole 21 pour les comptes de marché recalculés des cités du jeu.

Avec un solde positif et au moins 12 000 repas en réserve, la capitale gagne 1 000 habitants par heure, dans la limite des logements. Après six heures de pénurie, le départ représente 7 % de la population, arrondis au millier supérieur, avec un minimum de 2 000 habitants dans la capitale. Les bourgs gardent leurs propres réserves et leur cadence horaire. Leurs jardins familiaux couvrent les 8 % que l’ancien calcul déduisait de la consommation.

Une caravane alliée garde sa capacité de 100 unités de chargement, soit 100 000 repas si elle ne transporte que cette ressource. Un ravitaillement de bourg livre jusqu’à 30 000 repas. Les rendements à effectif équivalent des ressources non alimentaires, les revenus des routes commerciales, ainsi que les effectifs et les coûts militaires conservent leurs valeurs.

Les sauvegardes passent en v2 pour le solo et en v6 pour la vallée. Le chargement convertit les habitants, les affectations et les repas, y compris les stocks des bourgs, les cités du jeu et les cargaisons en transit. La vallée échange ces nombres avec le protocole 12.

### Mesures avant et après

Les quatre scénarios du [protocole vallée v3](playtest/geographie-v3.md) ont été joués jusqu’à J45, à ×1000, avec `tools/playtest/carte_v2.gd`. Les dates ci-dessous sont les durées exactes depuis le départ et sont identiques avant et après. Les populations relevées sont celles des capitales. Les absences commencent à J7 et s’achèvent avec une reprise du serveur à J30.

| Scénario et siège | Académie II avant et après | Académie V avant et après | Maître avant et après | Habitants J7 avant → après | Habitants J14 avant → après | Habitants J30 avant → après |
|---|---:|---:|---:|---:|---:|---:|
| Miroir · Pandagart | 14 h 02 | 12 j 15 h 18 min 24 s | 12 j 08 h | 68 → 68 000 | 89 → 89 000 | 106 → 106 000 |
| Miroir · Lunargent | 1 j 06 h 02 | 12 j 16 h 18 min 24 s | 12 j 09 h | 68 → 68 000 | 88 → 88 000 | 106 → 106 000 |
| Pandagart absent · Pandagart | 14 h 02 | 35 j 15 h 18 min 24 s | 35 j 08 h | 68 → 68 000 | 68 → 68 000 | 68 → 68 000 |
| Pandagart absent · Lunargent | 1 j 06 h 02 | 12 j 16 h 18 min 24 s | 12 j 09 h | 68 → 68 000 | 88 → 88 000 | 106 → 106 000 |
| Lunargent absent · Pandagart | 14 h 02 | 12 j 15 h 18 min 24 s | 12 j 08 h | 68 → 68 000 | 89 → 89 000 | 106 → 106 000 |
| Lunargent absent · Lunargent | 1 j 06 h 02 | 35 j 16 h 18 min 24 s | 35 j 09 h | 68 → 68 000 | 68 → 68 000 | 68 → 68 000 |
| Solo · Pandagart | 1 j 00 h 02 | 12 j 15 h 18 min 24 s | 11 j 19 h | 68 → 68 000 | 89 → 89 000 | 106 → 106 000 |

Aucun écart de règles sur les huit parties. Les capacités et le nombre de cases instables concordent aux relevés J7, J14 et J30. Les robots attendent leurs visites programmées. Dans la recette des premières minutes de `tests/balance_test.gd`, l’Académie II s’achève à **3 min 35 s** avant et après.

Les [captures 430 × 932](captures/population-reelle/) montrent le bandeau, la Serre lunaire et la Prairie des Halles.

## Armées de masse (P2)

Décisions de Kévin du 2026-12-07. Réglages dans [army_units.gd](../scripts/army_units.gd) (échelle, lots, vivres), [strategy.gd](../scripts/strategy.gd) (recrutement, démobilisation), [world.gd](../scripts/world.gd) (vivres et disette) et [battle_engine.gd](../scripts/battle_engine.gd) (compagnie, rythme). Migration dans [army_migration.gd](../scripts/army_migration.gd). Contrôles : `tests/support/mass_army_cases.gd` (joué par `tests/army_test.gd`) et `tests/battle_test.gd` (`_test_mass_battles`).

- **Échelle.** Un ancien effectif d’unité vaut une compagnie de 10 soldats. Maëlys arrive avec 50 gardes, les pillards sont 40 fusiliers et 10 tirailleurs, les repaires (20 cerfs-lanternes ; 40 fusiliers et 20 artilleurs au Voile), les bandes et patrouilles des routes, les garnisons, escortes et raids des cités du jeu sont multipliés par 10. Le rapport de force entre joueurs, cités du jeu et repaires ne change pas.
- **Un soldat est un habitant qui s’engage.** Recruter N soldats retire N habitants de la capitale dès le lancement de la formation. La capitale garde toujours `MIN_POPULATION` (2 000) habitants : on ne recrute que la population au-delà. Si les habitants sans poste ne suffisent pas, les recrues quittent leur poste (les postes vivriers en dernier, comme pour un départ). La fiche indique « Il restera N habitants », et en rouge le nombre de postes vidés. Les 50 gardes de Maëlys arrivent avec elle et ne prennent personne.
- **Lots et limite.** On recrute par lots : 50 et 100 à l’Académie I, puis un lot de plus par niveau (500, 1 000, 2 000, 5 000 à l’Académie V). La limite d’un recrutement est le plus petit de trois nombres : le plus grand lot ouvert, les habitants au-delà du minimum, ce que les ressources permettent. Elle remplace l’ancienne limite de 2 + 2 × niveau d’Académie. Une seule formation de troupes à la fois, comme avant.
- **Prix et durée.** Pour 100 soldats, soit le prix et la durée de dix anciennes unités : garde 80 bois et 40 herbes, 2 min 40 ; éclaireur 50 bois et 30 herbes, 2 min 10 ; arcaniste 50 herbes et 20 cristaux, 4 min ; élites 400 cristaux et 80 essences, 30 min. Le prix d’un lot est arrondi à l’unité supérieure ; la caserne raccourcit la durée comme avant (−12 % par niveau, 40 % au moins). Un lot de 5 000 gardes coûte 4 000 bois et 2 000 herbes et se forme en 2 h 13 sans caserne.
- **Vivres.** Un soldat mange deux repas par heure, deux fois un habitant : à la caserne, en formation, en expédition, en campagne sur la carte (marche, siège, retour, invitation en attente) et en escorte d’une route. Les soldats hors des murs sont relevés par l’horloge de la carte. Un soldat recruté remplace donc la consommation d’un habitant par deux repas.
- **Disette.** Pas de nouvelle règle : après six heures de pénurie, quand 7 % des habitants partent, 7 % des soldats de la réserve désertent aussi (arrondi au soldat supérieur), troupe par troupe dans l’ordre du catalogue ; la Chronique l’annonce (« Désertions »). Au minimum de population, une réserve qui mange encore plus que la cité ne produit continue de déserter.
- **Démobilisation.** « Rendre N gardes à la vie civile », sur la fiche de la troupe (même lot que le recrutement, au plus la réserve) : les soldats redeviennent habitants dans la limite des logements libres, les autres quittent la cité. La formation n’est pas remboursée.
- **Blessés.** Inchangé : un blessé rentré redevient habitant s’il trouve un logement, sinon il attend en convalescence (un repas par admission).
- **Moteur de bataille.** Défense et bouclier s’opposent à chaque frappe une fois par compagnie de 10 soldats engagés. À effectifs ×10, les dégâts, les pertes, les barrières, les soins et les dégâts bonus des héros sont ×10, l’initiative et le moral ne changent pas : le vainqueur est celui de l’ancienne échelle et les pertes sont ×10, à l’arrondi près (`tests/battle_test.gd` le vérifie sur dix rencontres, de 50 contre 40 à 3 000 contre 3 000). Le moteur garde par défaut une compagnie d’un combattant, utilisée par les mesures d’apport des héros (fiche « 200 gardes menés par Orren battent jusqu’à 250 gardes », mesurée sur 20 contre 25).
- **Rythme.** 12 s × (soldats / 90)^0,75 par tour, entre 5 s et 40 min (voir [Rythme des combats](#rythme-des-combats)). Une escarmouche de 90 soldats garde son tour de 12 s ; 10 000 contre 10 000 se joue en 3 h environ, des dizaines de milliers en quelques heures.
- **XP des héros.** Socle contre 60 soldats : une bataille rapporte la même XP qu’avant à rapport de force égal ; le plafond (120 XP) et la courbe sur 20 niveaux ne changent pas.
- **Choix d’effectif.** Les boutons − et + des expéditions, campagnes et escortes avancent par pas ronds : 1 jusqu’à 10 soldats, puis 10, 50, 100, 500… (dix pressions au plus pour toute la réserve). Les effectifs s’affichent en format court dès mille soldats (« 1,2 k », « 34 k »).
- **Parties en cours.** Au chargement (solo v3, vallée v7, protocole 13), chaque ancienne unité devient dix soldats : réserve, formations, expédition en cours (avec sa compagnie de 10 et ses reliquats de dégâts ×10 : elle se termine comme avant), bilans, campagnes de la carte, renforts, retours, escortes des routes et blessés en convalescence. Le rythme d’une bataille déjà commencée ne change pas.

### Échelle visée

| Moment | Population de la capitale | Armée possible |
|---|---:|---|
| Premières minutes (Académie II) | 4 000 à 14 000 | Maëlys et 50 gardes, puis des lots de 50 à 500 : quelques centaines |
| J7 (Académie IV) | 68 000 | lots de 2 000 : quelques milliers |
| J30 et après (Académie V) | 106 000 | lots de 5 000 : des dizaines de milliers, au prix de leurs vivres (20 000 soldats mangent 40 000 repas par heure) |

### Mesures avant et après (`tests/balance_test.gd`, Godot 4.7.2)

| Repère | Avant (main) | Après |
|---|---:|---:|
| Académie II (premières minutes) | 3 min 35 s | 3 min 35 s |
| Combat de Maëlys contre les pillards | 1 min 04 s | 1 min 11 s |
| Case libérée rattachée | 6 min 10 s | 6 min 20 s |
| Capitale complète, 4 et 6 visites par jour | J50,09 · J46,09 | J50,09 · J46,09 |
| Attente sans action utile (hors influence pleine) | 1,0 h | 1,0 h |
| Joueur parfait « combat sans carte » (trois scénarios) | J37,00 à J37,03 | J36,98 |

L’audit économique recrute ses 60 éclaireurs (6 avant) d’un seul lot : mêmes dates. Le joueur parfait recrute par lots de 50 au lieu d’une unité par ordre et gagne environ une heure. Personne ne finit plus vite.

## Capacité d’influence

Un territoire immense sans habitants ne tient pas. Valeurs retenues ([territory_influence.gd](../scripts/territory_influence.gd)) :

- capacité = ⌊habitants du siège / 2 000⌋ + 2 × niveau de l’Académie. Les habitants comptent la capitale et ses bourgs.
- le cœur de chaque ville (capitale, bourg) est gratuit ; chaque autre case tenue consomme une unité. Un gisement occupe en plus ses travailleurs ;
- au-delà, les cases en excès, les plus lointaines de leur ville d’abord (puis q et r décroissants), deviennent instables : production × 0,5, contour en tirets hachuré sur la carte, « Instable : il manque N habitants » dans la fiche ;
- alerte dans la Chronique à l’entrée en instabilité et 3 h avant la perte ; perte (case neutre, chantier abandonné, travailleurs rendus) après 24 h de jeu ; retour à la stabilité si la population remonte avant ;
- une ancienne sauvegarde déjà en excès reçoit le délai complet de 24 h à partir du chargement ; une case assiégée attend l’issue du siège ;
- les cités bots suivent la même formule avec leur rang à la place de l’Académie. Le rang suit l’Académie moyenne des joueurs et la population une part de la leur (voir [Cités du jeu](#cités-du-jeu-bots--une-base-saine)). Elles ne rattachent pas au-delà de leur capacité ; des terres en excès (prises par un raid, population en baisse) deviennent instables puis neutres, comme chez les joueurs.

À l’Académie I, 4 000 habitants tiennent 4 cases et 12 000 en tiennent 8. À l’Académie V, 106 000 habitants et un bourg de 26 000 en tiennent 76.

Conséquence sur l’audit : sans la règle, le joueur simulé rattachait une case à chaque visite jusqu’à 180 cases (quatre visites) ou 260 (six visites) à J120 avec 132 habitants. Ces rattachements gratuits comblaient les temps morts. Avec la règle, il plafonne à 76 cases vers J30–J60, et ses attentes sans action utile, influence pleine comprise, montent à environ 19 jours en fin de partie (attente de la dernière recherche). Le test d’équilibrage borne donc à 8 h les attentes hors influence pleine et rapporte les autres.

L’audit relève l’état avant la visite du matin à J1, J7, J30, J60, J90 et J120. Il sonde aussi la disponibilité des actions utiles au moins une fois par heure et après les visites. Une nuit de dix heures sans jouer laisse tourner l’économie. L’attente mesurée porte sur la disponibilité d’une action pendant cette période. Les manques comptent les ressources sous le prix du chantier prioritaire à une visite où la file urbaine est libre. Les investissements comptabilisent les débits de la visite hors ventes et hors entretien courant de la population.

## Cités du jeu (bots) — une base saine

Les cités s’étendent avec mesure et évoluent au rythme des joueurs. L’Aube et les Cendres misent sur la prospérité et le commerce. Les humains sont plus belliqueux. Le relevé du rythme est dans [bot_cities.gd](../scripts/bot_cities.gd), les décisions dans [bot_council.gd](../scripts/bot_council.gd). [Playtest de l’IA](playtest/ia-cites.md).

### Comportement

- **Rythme.** Chaque jour, l’horloge de la carte relève l’Académie des sièges (`observe_players`). Le **rang** de chaque cité vise l’Académie moyenne des sièges, arrondie, et monte d’un rang par jour au plus. La **population** vise 25 % de la population moyenne d’un siège (capitale et bourgs), arrondie au millier et bornée entre 12 000 et 120 000. Elle évolue de 3 000 habitants par jour au plus.
- **Influence.** Les bots calculent leur capacité avec ⌊habitants / 2 000⌋ + 2 × rang. Les terres en excès deviennent instables, produisent moitié moins, puis redeviennent neutres après 24 h.
- **Expansion modérée.** Une case tous les 2 jours au plus ; 2 cases par rang, 10 au plus, jamais au-delà de la capacité. La cité avance d’abord vers l’essence libre la plus proche (8 pas au plus). Sinon, elle prend le meilleur gisement à 3 pas de sa capitale : sa spécialité, puis les biens qui lui manquent.
- **Aube et Cendres (Clairval, Val-du-Cerf, Cendrecime, Brumelac).** Ces cités se défendent et privilégient la prospérité, le commerce et la paix. Leur marché part du niveau II et leur trésor paie les niveaux suivants (1 500, 4 000 puis 8 000 écus), jusqu’à rang + 1 (V au plus). Le conseil compare la rentabilité, le risque et la relation commerciale. Chaque niveau offre une route vers un marché à 30 cases au plus.
- **Garnisons.** Chaque case et la capitale d’une cité du jeu sont défendues par la garnison de son rang, qui suit l’échelle des armées des joueurs : 30, 60, 1 000, 4 000 puis 12 000 gardes du rang I au rang V. Elle ne dépasse jamais 40 % de la population de la cité, arrondie à la compagnie de 10. La garnison est recalculée à chaque relevé quotidien ; une carte enregistrée avant cette courbe garde l’ancienne garnison (30 gardes par rang) jusqu’à son prochain relevé.
- **Humains (Haut-Regain, Silexbourg).** Agressivité 0,8 ; marché de niveau I (une route). Garnison et escortes × 1,5 (arrondi à la compagnie de 10) ; leur garnison compte en plus 20, 40, 300, 1 000 puis 3 000 fusiliers du rang I au rang V. Un raid vise la case de joueur la plus menacée qui **touche** leurs terres : la cité déclare d’abord la guerre au siège (préavis de 12 h), puis son armée part au rythme normal des batailles ; déjà en guerre effective, elle part tout de suite. Il part de 60 gardes et 20 fusiliers par rang. Quatre jours sans bataille ou une défaite nette favorisent la paix. Une case prise devient humaine (influence comprise).
- **Garde-fous des raids.** Un siège est épargné tant que son Académie est sous le niveau **III**. Il l’est aussi s’il a 2 niveaux d’Académie de retard sur l’autre siège, si sa capitale a faim, s’il a des terres instables, ou pendant **10 jours** après un raid, quelle que soit la cité. Une même cité humaine attend 12 jours entre deux raids. Le conseil envisage un raid à partir d’une menace de 0,30.
- **Menace** (fiche de la cité et raids) = agressivité / (1 + production du siège / (200 × rang) + 0,5 × défenses). La production est la somme des productions par heure du siège. Chaque niveau de mur, de fortin ou de guet intact compte une défense. Repères avec un siège développé (1 500 à 2 000 /h au rang V) : menace 0,27 à 0,32 sans défense, 0,23 à 0,27 avec un fortin de niveau I.
- **Interceptions.** Une cité en guerre effective contre un joueur (déclarée par elle ou par lui) intercepte ses caravanes sur ses terres et près de ses armées, comme toute civilisation ([Commerce](#commerce)). Hors guerre, rien.
- **Parties en cours.** Au premier chargement, chaque cité reçoit sa personnalité et garde ses possessions. Les nouvelles relations commencent à zéro.

### Relevé historique avant le nouveau conseil (vallée v3, robots Couple)

Même protocole que [Vallée v3](playtest/geographie-v3.md) : 45 jours à ×1000. Valeurs identiques pour les six cités, sauf mention. « Avant » : code du 2026-12-06 avant ce lot (`carte_v2.gd --only=vallee-3:miroir`). « Après » : `tools/playtest/bots.gd`.

| | J7 | J14 | J30 | J45 |
|---|---:|---:|---:|---:|
| Sièges : Académie · terres | IV · 11 / 11 | V · 25 / 24 | V · 26 / 33 | V · 26 / 33 |
| **Terres hors capitale** — avant | 7 | 14 | 18 | 18 |
| — après | 4 | 7 | 10 | 10 |
| **Essences tenues** — avant | 1 | 2–3 | 3 | 3 |
| — après | 0 | 1 | 1–2 | 1–2 |
| **Rang** — avant | II (fixe) | II | II | II |
| — après | IV | V | V | V |
| **Population** — avant | 19 | 26 | 36 | 36 |
| — après | 27 | 44 | 49 | 49 |
| **Garnison** (soldats) — avant | 6 | 6 | 6 | 6 |
| — après, Aube et Cendres | 12 | 15 | 15 | 15 |
| — après, humains | 26 | 33 | 33 | 33 |
| **Marché** (routes) — avant | II (2) | II (2) | II (2) | II (2) |
| — après, Aube et Cendres | III–IV (2–3) | IV–V (2–4) | V (2–4) | V (2–4) |
| — après, humains | I (1) | I (1) | I (1) | I (1) |
| **Routes vers un joueur** — après | 1 à 2 par cité marchande | 1 à 2 | 1 à 2 | 1 à 2 |
| **Guerres lancées par une cité** | 0 → 0 | 0 → 0 | 0 → 0 | 0 → 0 |

- **Rythme.** Les robots atteignent l’Académie V à J12–J13 ; les cités suivent (rang IV à J7, V à J14). En solo Prudent, elles partent du rang I et suivent de même. Avec le siège 1 absent de J7 à J30, l’Académie moyenne (IV et V) s’arrondit à V : mêmes rangs.
- **Expansion.** 10 terres à J30 au lieu de 18, contre 26 à 33 pour un siège. Elles tiennent 1 à 2 essences à J30 au lieu de 3 : le premier filon arrive entre J7 et J14, au lieu d’avant J7.
- **Commerce.** Les quatre cités marchandes atteignent le marché V. Le nombre de routes dépend des marchés à 30 cases : Clairval n’en trouve que 2 dans la vallée à deux, 1 en solo. Leurs trésors montent à 17 000 – 58 000 écus à J45 et ne servent plus après le niveau V.
- **Raids.** Aucun en 45 jours. Les terres humaines restent à **14 pas** au moins de la case de joueur la plus proche à J45 (vallée v3, rivales à 22–35 cases). Elles doivent la toucher pour lancer un raid. Le premier contact viendra de l’expansion des joueurs vers les humains.

### Réglages (constantes de `scripts/bot_cities.gd`)

| Constante | Valeur | Effet |
|---|---:|---|
| `PACE_MARGIN` | 0 | Rang = Académie moyenne des sièges + marge (négatif : cités en retrait). |
| `RANK_STEP` | 1 | Rangs gagnés par jour au plus. |
| `POPULATION_SHARE` · `DAILY_GROWTH` | 0,25 · 3 000 | Part de la population d’un siège visée et variation journalière maximale en habitants. |
| `LANDS_PER_RANK` · `MAX_LAND` | 2 · 10 | Terres hors capitale par rang ; plafond. |
| `EXPANSION_DAYS` | 2 | Jours entre deux nouvelles cases. |
| `HOME_RADIUS` · `ESSENCE_RADIUS` | 3 · 8 | Portée des cases ordinaires ; des essences convoitées. |
| `GARRISON_BY_RANK` | 30 · 60 · 1 000 · 4 000 · 12 000 gardes | Garnison d’une case du rang I au rang V (3 et 6 aux rangs I–II avant P2 ; 30 gardes par rang avant la courbe). |
| `GARRISON_POPULATION_SHARE` | 0,4 | Part de la population de la cité que sa garnison ne dépasse jamais. |
| `ESCORT_PER_RANK` | 20 gardes | Escorte d’une caravane, par rang (2 avant P2). |
| `TRADER_MARKET_START` · `MARKET_OVER_RANK` · `MARKET_UPGRADE_COST` | II · +1 · 1 500 / 4 000 / 8 000 | Marché des cités marchandes. |
| `FACTION_AGGRESSIVENESS` | Aube 0 · Cendres 0 · humains 0,8 | 0 : jamais de guerre offensive. |
| `HUMAN_THREAT_ACADEMY` | III | Académie sous laquelle un siège n’est jamais visé. |
| `HUMAN_ARMY_FACTOR` · `HUMAN_FUSILIERS_BY_RANK` | 1,5 · 20 / 40 / 300 / 1 000 / 3 000 | Garnison et escortes humaines ; fusiliers de la garnison du rang I au rang V. |
| `HUMAN_RAID_PER_RANK` | 60 gardes · 20 fusiliers | Armée d’un raid (rang III : 180 gardes et 60 fusiliers). |
| `HUMAN_RAID_REACH` | 1 | Pas entre les terres humaines et la case visée (1 : frontière commune). |
| `RAID_MIN_THREAT` | 0,30 | Seuil de menace pour qu’un raid entre dans les choix du conseil. |
| `RAID_COOLDOWN` · `SEAT_RESPITE` · `LAGGING_GAP` | 12 j · 10 j · 2 | Délai entre deux raids d’une cité ; répit d’un siège ; retard d’Académie épargné. |
| `ECONOMY_RESPECT` · `DEFENSE_WEIGHT` | 200 · 0,5 | Poids de la production (par rang) et des défenses dans la menace. |

**Pistes pour « l’attention particulière » aux humains (Kévin tranche) :**

- **Contact plus tôt.** Porter `HUMAN_RAID_REACH` à 3 ou 4 : leurs raids traversent des cases neutres (chemin des campagnes). Autre option : un `MAX_LAND` propre aux humains. Pour toucher des terres de joueur à J30, il faut combler environ 14 pas ; à mesurer avec `tools/playtest/bots.gd`.
- **Trésor des humains.** 20 000 à 36 000 écus à J45 : ils pourraient payer des renforts de garnison ou de raid.
- **Trésor des cités marchandes.** Il ne sert plus après le marché V. Il pourrait payer des escortes plus fortes, des bourgs ou une population plus grande.

## Mesures de l’audit de référence

Ces relevés précèdent l’ajout des deux filons de proximité.

Les temps sont écoulés depuis la fondation. Dans les deux parcours, l’attente observée entre deux actions utiles est d’au plus une heure. Le minimum de vivres à la capitale est de 24 unités à quatre visites et de 17,1 à six visites. Aucun habitant n’est parti et le bourg n’a connu aucune pénurie.

| Jalon | 4 visites par jour | 6 visites par jour |
|---|---:|---:|
| Première arme, Prisme d’ambre | 12 j 11 h | 7 j |
| Premier artefact, Sceau des Lanternes | 24 j 11 h | 23 j 2 h 30 |
| Capitale au niveau maximum | 50 j 16 h 15 | 46 j 16 h 15 |
| Cuirasse des trois veines | 73 j 11 h | 72 j |
| Arbre complet et Étendard des compagnies | 110 j | 108 j 8 h |

Les valeurs doubles suivent l’ordre quatre puis six visites par jour. Le nombre d’objets regroupe les armes et les artefacts forgés depuis la fondation.

| Jour | Bâtiments niveau 5 | Recherches | Objets forgés | Ambre | Givre | Foudre |
|---|---:|---:|---:|---:|---:|---:|
| J1 | 0 | 4/20 (20 %) / 6/20 (30 %) | 0 | 0 | 0 | 0 |
| J7 | 1 | 7/20 (35 %) | 0 | 5,8 / 8,2 | 0,8 / 5,1 | 4,6 / 7,5 |
| J30 | 5 / 8 | 13/20 (65 %) | 3 | 5,5 / 8,2 | 22,8 / 25,7 | 3,4 / 6,0 |
| J60 | 15 | 17/20 (85 %) | 6 | 18,1 / 20,8 | 14,4 / 17,3 | 16,0 / 18,6 |
| J90 | 15 | 19/20 (95 %) | 7 | 18,4 / 3,2 | 24,3 / 3,4 | 20,2 / 3,2 |
| J120 | 15 | 20/20 (100 %) | 8 | 0,1 / 0,0 | 0,6 / 0,2 | 0,0 / 0,1 |

Le relevé de J7 précède la forge du matin à six visites. À J30, les deux cités ont forgé le Prisme, le Sceau et l’Estoc. À J60, elles ont ajouté l’Arc, la Montre et le Vitrail. La Cuirasse et l’Étendard suivent après la fin des chantiers urbains.

Chaque ressource finance au moins une action avant J60 et une autre après. Sur 120 jours, chaque parcours investit au total 4 600 vivres, 595 fers, 170 ambres, 168 givres et 159 foudres. Les stocks d’essences relevés restent sous un tiers du plafond de 105 unités de l’académie au niveau 5.

## Deuxième test grandeur nature

Les quatre filons de givre d’origine sont à 15 et 18 cases de la capitale la plus proche. Il faut relier une suite de cases libres et affecter des ouvriers. Les royaumes concurrents peuvent fermer une route. Les comptoirs ne vendent pas le givre. La Distillation des prismes en demande 5 et ouvre la branche économique longue. Le Pavois de scories en demande 6 et ouvre la branche militaire longue. L’arbre complet en coûte 95, auxquels peuvent s’ajouter le Vitrail des serments (16) et les travaux ou équipements facultatifs.

L’Éboulis du Givre et la Croupe des Scories ajoutent chacun un filon de qualité 2 à six cases de leur capitale. Les deux postes naturels fournissent ensemble 3,84 givres par jour. Il faut toujours rattacher le terrain, puis prélever des ouvriers sur le reste de l’économie. Une carrière augmente le nombre de postes. Les quatre filons d’origine, les coûts en givre et les durées des études sont conservés.

Les huit cités simulées ont 105 givres en réserve à J60, le plafond de production au niveau 5. Les journaux signalent encore des manques ponctuels avant que les filons soient exploités ou que le stock couvre le prochain achat.

Le robot 24 h/24 du premier passage trouvait peu d’ordres pendant les chantiers urbains et le manque de givre prolongeait l’attente après la fin des bâtiments. En rejouant sa politique sur 60 jours, la plus longue attente atteint 555 h 45. La politique actuelle exploite les files indépendantes de la carte. Quand ses ordres prioritaires sont bloqués, elle améliore une ferme, une scierie ou une carrière, répare une exploitation ou la protège par un fortin ou une tour. Quand les améliorations locales sont épuisées, la capitale ou un bourg peut rattacher un terrain productif pour le prochain projet. Le robot espace ces préparatifs d’au moins huit heures et journalise chaque ordre accepté.

Les préparatifs mobilisent les ressources et les files territoriales existantes. Ils ne donnent aucun crédit de recherche. Le titre de Grand Maître exige l’arbre complet, dont les huit études longues totalisent 93 jours sur la file unique de la capitale. Le seuil des 30 jours tient même si toutes les ressources sont disponibles dès la fondation.

Sur 60 jours, le profil 24 h/24 effectue 178 préparatifs. Quand les premiers chantiers territoriaux s’épuisent vers J41, le relais de la capitale fournit douze rattachements et 45 améliorations supplémentaires. La plus longue attente mesurée est de 7 h 55, sous le seuil de 12 h.

Avec les nouveaux filons, l’audit à quatre visites forge le Prisme d’ambre à J16 et 14 h, le Sceau des Lanternes à J25 et termine les recherches à J111. À six visites, ces jalons arrivent à J15 et 8 h, J23 et 5 h, puis J109 et 11 h. Les dates et les attentes de chacun des robots à J60 figurent dans les résultats. [Résultats du test grandeur nature](playtest/resultats.md)

Pour rejouer ces simulations sur le PC de vérification, utilise Godot 4.7.2 standard, build `4.7.2.stable.official.ed1daf0bf`, comme sur le Mac mini.

```powershell
$godot = 'C:\Users\gilge\AppData\Local\Temp\Pandagart-Godot\Godot_v4.7.2-stable_win64_console.exe'
& $godot --headless --audio-driver Dummy --path . --import
& $godot --headless --audio-driver Dummy --path . --script res://tools/economy_audit.gd
& $godot --headless --audio-driver Dummy --path . --script res://tests/balance_test.gd
```

## Carte v2 — écarts entre les deux géographies

Lot 6 de la carte v2. Aucun coefficient n’a changé : cette section liste les écarts mesurés entre la géographie historique et la vallée v2 (`vallee-2`) avec des propositions chiffrées. **Kévin tranche** ; un ticket séparé applique chaque réglage retenu. **Écart n° 1 tranché et appliqué (option A, 2026-12-05)** : les chiffres de la vallée v2 de cette section sont ceux mesurés après les trois exceptions de terrain. **Écart n° 6 tranché et appliqué (option B, 2026-12-05)** : depuis, les huit filons d’ambre de la vallée v2 sont en qualité 1 ; les chiffres des écarts n° 1 à 5 datent d’avant ce réglage, qui ne touche ni les chemins ni les efforts. Les tableaux complets (chemins, cités du jeu, relevés J1/J7/J14/J30/J45 par siège et par matière, premières dates, absences) sont dans [Carte v2 — équilibre comparé](playtest/carte-v2.md).

```text
Godot --headless --audio-driver Dummy --path . --script res://tools/playtest/carte_v2.gd
Godot … --script res://tools/playtest/carte_v2.gd -- --only=vallee-2:miroir   # une seule partie
Godot … --script res://tools/playtest/carte_v2.gd -- --report                 # relit les journaux
```

**Protocole.** Huit parties de 45 jours à ×1000, mêmes robots, mêmes heures de visite et même pas de simulation sur les deux géographies : *miroir* (les deux sièges jouent, profil Couple), *absent-1* et *absent-2* (un siège sans aucune visite de J7 à J30, puis le serveur de la vallée est relu depuis sa sauvegarde au retour) et *solo* (Prudent, sites du second bassin libres). Relevés complets à J1, J7, J14, J30 (bilan explicite) et J45. Médiane et extrêmes sur les trois parties à deux. Les chemins, délais d’envoi et efforts sont calculés par `tools/playtest/geography_audit.gd` avec les fonctions du jeu.

### Ce qui ne bouge pas

- **Règles et sauvegarde.** 0 écart de règles sur les huit parties (stocks, plafonds, population, horloge). La reprise du serveur à J30 restitue un état identique (cases, villes, royaumes, terres des bots, stocks, niveaux, affectations) sur les deux géographies, et la géographie reste `vallee-2` après relecture.
- **Calendrier de la capitale.** Académie 5 à J12,6 (siège 1) et J12,7 (siège 2) dans les deux géographies ; J35,6–35,7 pour un siège absent de J7 à J30. Premier rattachement J0,00 / J0,04, premier bourg J1,0 / J1,6 (historique) et J1,0 / J2,5 (v2), quatre bourgs dans toutes les parties.
- **Influence.** Aucune case instable à aucun relevé, dans aucune partie. En v2 les sièges tiennent moins de cases (33 et 28 à J30 contre 51 et 50) parce que les filons sont proches ; la marge d’influence passe de 41–71 à 79–118 cases. Un siège absent garde ses 11–13 cases.
- **Absence.** Le bilan de retour après 23 jours d’absence se limite à « Variation des réserves » dans les deux géographies : rien ne se perd, les stocks plafonnent.
- **Pillards des premières minutes.** Même case pour Pandagart (Bois des Lanternes `1:0`). Lunargent : `3:2` colline → `-7:-3` plaine, effort de rattachement après victoire 48 → 58 (mesuré avant l’écart n° 2 ; depuis, 40 dans les deux cartes, la case touchant la capitale). Les robots ne chassent pas les pillards (politique des robots, identique sur les deux cartes).
- **Raids.** Aucun raid de cité du jeu en 45 jours, dans aucune partie (menace sous 0,30).

### Écarts à arbitrer

| # | Sujet | Historique → Vallée v2 | Proposition chiffrée | Effet attendu |
|---:|---|---|---|---|
| 1 | **Lunargent sans bois, pierre ni fer proches** — **appliqué : option A** (Kévin, 2026-12-05) | Avant : forêt la plus proche 1 → 4 pas, colline 1 → 4, montagne à fer 3 → 5, cristaux 1 → 9 ; gisements de bois à ≤ 3 pas 13 → 0, de pierre 11 → 0 ; première scierie J0,6 → J6,5, premier fer J1,5 → J7,5 (trois parties sur trois) ; production J30 de pierre −25 % (332 → 250 /h), de fer −60 % (10 → 4 /h) ; absent dès J7, Lunargent revenait à J30 sans aucun fer. **Après option A** : bois et pierre à **1 pas** (`-9:-3`, `-7:-4`), fer à **2 pas** (`-8:-5`, historique 3) ; première scierie **J0,64** et premier fer **J1,47**, identiques à l’historique ; première carrière J1,05 → **J0,47** (historique J0,47) ; production J30 de pierre **324 /h** (−2 %), de fer **10 /h** (+0 %), de bois 710 /h (+14 %) ; absent de J7 à J30, Lunargent revient avec **410 fer**, comme en historique. Pandagart est inchangé. | **A (appliquée)** : trois exceptions de terrain dans le profil `vallee-2` (`V2_TERRAIN`, `scripts/territory_map.gd`), comme celles du relief historique : `-9:-3` lande → forêt q2, `-7:-4` lande → colline q2 (premier anneau), `-8:-5` lande → montagne q2 (fer, deuxième anneau). Les sites du plan 14, la ferme `-8:-2` et le camp `-7:-3` ne bougent pas ; la géographie historique ne change pas. **B** (écartée) : aucune modification, départ « plaines et herbes ». | Obtenu : même accès que Pandagart (forêt et colline à 1 pas, fer à 2), scierie et fer à J0,6 et J1,5 comme attendu. Effets de bord mesurés (avant l’écart n° 2) : la première ferme du robot de Lunargent passe de J0,05 à **J8,3** (historique J6,3) et le premier bourg de J1,5 à J2,5 (historique J1,6), car il bâtit d’abord scierie et carrière ; production de vivres J30 263 → 212 /h (historique 252) ; Académie 5 toujours J12,7. Parties existantes : les trois cases changent aussi dans une partie `vallee-2` déjà créée (le terrain n’est pas sauvegardé, il se lit dans le profil). Sans danger : sur une lande, seuls un guet ou un fortin pouvaient être bâtis et ils restent permis sur forêt, colline et montagne ; un habitant déjà posté y extrait désormais bois, pierre ou fer, dans la limite des postes de la case. |
| 2 | **Effort de rattachement calculé depuis l’origine `0:0`** — **appliqué** | Mesuré avant correction : premier anneau de Lunargent effort 46 → **60** (+30 %), 45 s → 62 s ; repaire 42 → 64. Pandagart : 40 dans les deux cartes. | **Appliqué (décision de Kévin, 2026-12-05)** : `claim_effort(case, ville)` mesure la distance depuis la ville qui rattache, capitale ou bourg (`data["claims"][ville]`), et plus depuis le centre de la carte. Base 38, +2 par pas (plafond 95), +12 en montagne : inchangés. Sans ville choisie (estimation), `estimated_claim_effort` retient la ville du joueur la plus proche qui peut rattacher la case. Même règle pour les deux sièges et les robots, en solo comme en vallée. | Premier anneau à 40 (52 en montagne) autour des deux capitales et de chaque bourg : Lunargent 60 → 40 en v2, 44–48 → 40 en historique ; une case loin du centre mais voisine d’un bourg coûte aussi 40. Une revendication déjà lancée garde son effort restant (pas de saut de barre ; la barre de la fiche englobe ce reste). Tests : `territory_test`, `bot_test`, `valley_session_test`. |
| 3 | **Caravanes entre joueurs** | Aller 104 s → **167 s** (+61 %) dans les deux sens. Le surplus refusé revient sans délai ; l’envoi suivant n’attend pas. Première caravane J0,17 / J0,04 dans les deux cartes. | Garder 68 + 9 × distance. Option : 9 → 6 s par case ramène l’aller à 134 s (+29 %). | Aucun objectif ni stock mesuré n’en dépend. Recommandation : garder. |
| 4 | **Marches entre les deux sièges** | 5 h → **12 h 30** (Pandagart → Lunargent) et **13 h 30** (retour) ; avec fortin autour de la cible 14 h → 18 h 30 et **23 h 30**. Asymétrie due aux collines de Pandagart (entrée 2 h, ×4 défendue). | Aucun coefficient. Signaler dans l’aide qu’un renfort de l’autre cité met une demi-journée. Option : un guet ou un fortin ne s’applique pas aux armées de l’autre siège (passage libre déjà permis par `_allows_passage`) : 23 h 30 → 13 h 30. | Les marches restent des calculs de chemin : aucune guerre entre sièges n’a eu lieu dans le protocole. |
| 5 | **Cités du jeu loin des joueurs** | Cité la plus proche par marche : Cendrecime 3 h → Brumelac **26 h** (Pandagart), Cendrecime 6 h 30 → Haut-Regain **29 h** (Lunargent). Premier contact de frontière J0,0 (Cendrecime) → **aucun avant J45**, en solo comme à deux. | **A (recommandée)** : garder ce début paisible, cohérent avec des civilisations libres. **B** : si un premier voisinage est voulu avant J30, porter `MAX_LAND` de 18 à 30 et `ESSENCE_RADIUS` de 8 à 12 pour les cités du jeu, puis rejouer `--only=vallee-2:miroir` avant de décider. | A : aucune frontière conflictuelle ni grief avant J45. B : à mesurer ; les capitales du jeu étant à 22–35 cases, un rayon de 12 seul ne suffit pas à toucher les terres des joueurs. |
| 6 | **Essences rapprochées : progression plus rapide** — **appliqué : option B** (Kévin, 2026-12-05) ; **écart encore ouvert** | Avant : les deux sièges exploitent ambre, givre et foudre entre J7 et J10 (historique : ambre jamais, foudre de Lunargent dans 1 partie sur 3, givre de Lunargent J18). Recherches à J30 : 10 / 8 → 12 / 13 ; titre de Maître J18,7 / jamais → J11,8 / J10,3 (solo J22,3 → J11,8) ; une forge légendaire avant J45 (aucune en historique). Cités du jeu : chacune tient 3 essences dès J14–J30 (historique : 0 à 5, 11 au total). **Après option B** (huit parties rejouées) : ambre exploité J9,4 / J9,6 comme avant, mais production J30 **0,04 /h** au lieu de 0,16 et stock J30 **11** au lieu de 54 / 52 ; givre et foudre inchangés (0,24 /h par siège, stocks J30 88–105) ; recherches à J30 **12 / 12**, à J45 15 / 15 ; titre de Maître **J11,5 / J10,5** (solo **J11,8**) ; Académie 5 toujours J12,6 / J12,7 ; la forge légendaire reste (Vitrail des serments, 16 ambre + 16 givre) à **J35,6 / J36,0** (solo J35,5). Absent de J7 à J30 : Maître J34,5 / J33,5. 0 écart de règles. | **B (appliquée)** : dans le profil `vallee-2`, les 8 filons d’ambre passent en qualité 1 (0,08 → 0,04 /h par poste, et un poste de base au lieu de deux) ; givre et foudre restent en qualité 2 (`V2_ESSENCE_GRADE` et `V2_PLACES`, `scripts/territory_map.gd`). Les trois exceptions de terrain de Lunargent (écart n° 1) et la géographie historique ne changent pas. **A** (écartée) : garder la qualité 2 des 24 filons. **Pourquoi B ne suffit pas** : le titre de Maître demande 10 recherches sur 19, l’Académie IV et 2 bourgs. Les robots l’atteignent avec les six recherches sans essence, Prismes de veille (**1 ambre**), Distillation des prismes et Pavois de scories (5 + 6 **givre**), Chartes des bourgs et Cadence des batteries (7 + 8 **foudre**). L’ambre ne freine donc que la forge et les recherches tardives (Ateliers de la vallée, Remparts de vitrail : 8 chacune) ; le givre et la foudre fixent la date du titre. **Proposition suivante (C, non appliquée)** : passer aussi les 16 filons de givre et de foudre en qualité 1. Mesurée hors protocole (`--only=vallee-2:miroir` et `--only=vallee-2:solo`, code remis en place ensuite) : Maître **J13,9 / J13,8**, solo **J14,3** ; production J30 de givre et de foudre 0,24 → **0,08 /h** par siège, stocks J30 ≈ 20–28 au lieu de 88–105 ; recherches 12 / 15 à J30 / J45 et forge légendaire J35,5–36,0 inchangées. C reste à environ **4 jours** de J18. Pour atteindre J18, il faudrait en plus que la foudre arrive vers J14 au lieu de J9,6, c’est-à-dire l’éloigner de 6 pas vers 12–14 pas (historique : foudre à 14 pas, exploitée J15,4, Maître J18,7), ce qui défait l’équité d’accès du plan 14 ; à mesurer avant toute décision. | Obtenu avec B : l’ambre est quatre fois plus lent à exploiter (un poste à 0,04 /h sans bâtiment), mais le titre de Maître avance encore de 7 à 8 jours sur l’historique (J11,5 / J10,5 contre J18,7) et la forge légendaire reste avant J45. L’écart n° 6 reste ouvert ; **Kévin tranche** entre garder B, appliquer C (Maître ≈ J14) ou faire mesurer un éloignement de la foudre. Parties `vallee-2` existantes : **réglage appliqué**, comme pour l’écart n° 1. La qualité d’une case n’est pas sauvegardée (elle se lit dans le profil) ; garder l’ancienne qualité demanderait une deuxième géographie `vallee-2` figée, et la vallée du serveur n’est pas encore recréée. Au chargement, un filon d’ambre sans bâtiment passe de 2 postes à 1 : le second habitant redevient libre (`sync_deposit_workers`), rien d’autre ne se perd (stocks, recherches et objets forgés restent acquis). Tests : `territory_test` (qualité des 24 filons, partie existante), `deposit_test`. |

### Recette portrait (affichage)

Recette jouée sur une nouvelle partie en vallée v2, en 430 × 932 et 390 × 844 (`tests/ui_map_test.gd`, `_verify_portrait_recipe`) :

- cibles d’au moins 44 × 44 pt pour « Jouer à deux », Lieux, les trois bascules, le sélecteur d’échelle et le dock. **Corrigé** : les cartouches de ville (20 pt) et les repères des filtres (23 pt) n’acceptaient que le toucher sur leur dessin ; ils répondent maintenant dans un carré de 44 pt autour de leur dessin (cible la plus proche) ;
- les trois bascules partagent une ligne et leurs libellés tiennent en entier ; un nom de capitale de 27 caractères garde un cartouche borné à l’écran et la liste Lieux donne les noms longs complets ;
- le sélecteur d’échelle donne les trois vues sans pince et « Revenir à ma capitale » recentre ;
- le toucher d’une case ouvre sa fiche au-dessus du dock et le retour restitue exactement le cadrage et le focus de la carte, y compris quand « Réduire les animations » est activé pendant la plongée ; en mode réduit, l’ouverture saute directement à la pose finale ;
- en niveaux de gris, la capitale du joueur garde un socle unique (anneau, double anneau pour le siège 2, losange pour les cités du jeu) et les cartouches restent lisibles ;
- **écart non corrigé** : la fiche compacte d’une case mesure 285 pt sur les deux tailles (la proposition visait 220–254 pt). Sa hauteur suit le contenu (poignée, nom, terrain, faits, action) ; elle reste sous la moitié de l’écran et laisse 440 pt (430) et 352 pt (390) à la maquette. Réduire le contenu du cran compact relève d’un choix de présentation.
- **mise à jour (Kévin, 2026-12-06, écran épuré)** : « Jouer à deux », Lieux, « ? » et les trois bascules ont quitté la carte. La recette vérifie maintenant ⚙ (au bout du bandeau), « Ma capitale » et le sélecteur d’échelle ; les barres des compteurs sont masquées sur la carte ; armées et caravanes apparaissent en vue régionale et locale, les gisements en vue locale (`hex_atlas.gd`, `filters_state`).
- **mise à jour (Kévin, 2026-12-06, repères de ressources)** : en vue locale, chaque case à ressource visible porte son repère (plus de budget de 8 repères triés par distance au centre, qui laissait une tache de 3 × 3 cases suivre le glissement). Le budget de 6 (région) et 8 (locale) ne vaut plus que pour les armées et les caravanes. Recette : `tests/ui_map_test.gd` (`_verify_local_markers`, 430 × 932 et 390 × 844) ; captures dans `docs/captures/carte-reperes/`.

Les textes du jeu ne nomment plus l’autre joueur « votre alliée » : bilan d’absence, objectif de caravane, aide, messages de caravane et d’expédition commune parlent de « l’autre cité ».

## Vallée v3 — vraie géographie

Décision de Kévin (2026-12-06) : une vraie géographie et une île plus grande pour les nouvelles parties ; les parties à deux repartiront de zéro. **Aucun coefficient n’a changé** : cette section consigne les écarts mesurés entre la vallée v2 (`vallee-2`, parties existantes) et la vallée v3 (`vallee-3`, nouvelles parties). Tableaux complets : [Vallée v3 — vraie géographie comparée à la vallée v2](playtest/geographie-v3.md). Captures : [docs/captures/geographie-v3](captures/geographie-v3/README.md).

```text
Godot … --script res://tools/playtest/carte_v2.gd -- --only=vallee-3:miroir           # une partie
Godot … --script res://tools/playtest/carte_v2.gd -- --report --pair=vallee-2:vallee-3 # le rapport
Godot … --script res://tools/geography/valley_v3_bake.gd                                # refige la carte
```

**Protocole.** Les huit parties v2 et v3 rejouées sur le même code (45 jours à ×1000, miroir, absent-1, absent-2, solo), audit statique `geography_audit.gd` sur une carte neuve à deux sièges. 0 écart de règles sur les huit parties ; la reprise du serveur à J30 restitue un état identique et garde `vallee-3`.

### La géographie

- **Île.** 3 585 → **5 344 cases de terre (+49 %)**, rayon des cases valides 42 → 52 (l’historique et la v2 n’ont que de l’eau au-delà de 42). Côte à au moins 3 cases du bord, haute mer autour, treize îlots au large.
- **Régions.** 90 % → **95 %** des cases de terre ont au moins 3 voisines du même terrain. Plus grande forêt : 506 cases ; plus longue chaîne : 120 cases de montagne ; huit chaînes d’au moins 12 cases ; six rivières continues (6 à 34 cases) jusqu’à la mer ou un lac ; sept lacs. Parts de terrain (plaine / forêt / colline / montagne / lande) : 37 / 27 / 14 / 8 / 13 % en v2, **33 / 27 / 17 / 9 / 14 %** en v3. Qualités 1 / 2 / 3 : 31 / 49 / 20 % → 25 / 56 / 19 %.
- **Engagements gardés.** Mêmes cases pour Pandagart, Lunargent (11 cases), leurs fermes et les six royaumes (22–35 cases des deux sièges) ; option 1A (forêt et colline au premier anneau, fer au deuxième) ; option 6B (ambre q1, givre et foudre q2) ; pillards sur la forêt `1:0` / `-7:-3` (même terrain, même qualité, effort 40) ; repaire 3, ambre 5, foudre 6, givre 7 pas pour les deux sièges. Sites des royaumes recalculés sur le nouveau terrain : rôles gardés, 21 sur 24 aux pas exacts, les autres à 1 ou 2 pas d’écart (ambre de Silexbourg et de Val-du-Cerf à 7 pas, givre de Brumelac à 8), tous dans le rayon de convoitise des cités du jeu.
- **Équité.** Le berceau (trois anneaux) et les sites des deux sièges sont en symétrie centrale, chacun dans son arrière-pays. À 3 pas ou moins, les deux sièges ont exactement les mêmes gisements : bois 15, pierre 7, vivres 7, fer 4, herbes 2 ; cristaux à 4 pas pour les deux (v2 : 4 et 9 pas). Marche entre les sièges **12 h 30 dans les deux sens** (v2 : 12 h 30 / 13 h 30) ; avec fortin 21 h 30 dans les deux sens (v2 : 18 h 30 / 23 h 30).

### Écarts mesurés (v2 → v3)

| Sujet | Vallée v2 → vallée v3 | Lecture |
|---|---|---|
| Titre de Maître | J11,5 / J10,5 → **J12,3 / J12,4** (solo J11,8 → J11,8) ; absent de J7 à J30 : J34,5 / J33,8 → J35,3 / J35,4 | Recul de 0,8 et 1,9 jour, et les deux sièges arrivent ensemble (écart 1,0 → 0,1 jour). Va dans le sens de l’écart n° 6 sans le fermer (cible J18). |
| Académie V | J12,6 / J12,7 → **J12,6 / J12,7** | Inchangée. Recherches 12 / 15 à J30 / J45 dans les deux cartes. |
| Accès aux essences | Givre J7,0 / J7,6 → J7,6 / J7,5 ; ambre J9,4 / J10,5 → J10,0 / J10,3 ; foudre J9,6 / **J7,3** → J10,2 / **J10,5** | Les dates des deux sièges se rejoignent. La foudre de Lunargent arrive 3,2 jours plus tard (alerte du rapport) : en v2 elle était plus près de lui (8 h 30 de marche) que celle de Pandagart (9 h). Stocks et production J30 d’essences inchangés (0,04 / 0,24 / 0,24 /h). |
| Trajets vers les sites | Marche vers repaire / ambre / foudre / givre : +1 h à +3 h (ex. givre de Pandagart 10 h 15 → 13 h, foudre 9 h → 12 h) ; Lunargent givre 11 h 15 → 12 h | Même nombre de pas, mais les sites des sièges sont dans la forêt et la chaîne du nord : entrées en colline et en montagne plus lentes. Il reste 1 h d’écart entre les deux sièges sur la foudre et le givre (12 h / 11 h, 13 h / 12 h) : le miroir couvre trois anneaux, pas tout le chemin. |
| Fer | Production J30 10 / 10 → **40 / 25 /h** ; premier fer J3,0 / J1,3 → J1,0 / J0,5 | Quatre gisements de fer à 3 pas pour chaque siège (v2 : 4 et 1). Le fer n’est plus le goulet du début ; stock J30 plafonné dans les deux cartes. |
| Pierre, cristaux, vivres | Pierre J30 269 / 324 → 306 / 269 /h ; cristaux 90 / 85 → 78 / 90 ; vivres 192 / 200 → 180 / 210 | Écarts de ±5 à ±17 % qui s’échangent entre les sièges selon les cases que les robots rattachent ; stocks J30 identiques (plafonds). |
| Terres et influence | Cases tenues J30 33 / 28 → 26 / 33 ; aucune case instable ; 4 bourgs partout | Pas de tension d’influence. Premier bourg J1,0 / J2,5 → J1,6 / J2,1. |
| Fermes construites | Première ferme J6,0 / J8,3 → jamais (siège 1) / J5,5 | Politique des robots : Pandagart rattache d’autres prés avant d’y bâtir ; vivres J30 −6 %, stocks plafonnés. |
| Cités du jeu | Cité la plus proche par marche : Brumelac 26 h → 28 h 30 (Pandagart), Haut-Regain 29 h → 36 h (Lunargent) ; chacune tient 18 terres et 3 essences à J30 dans les deux cartes | Toujours aucun contact de frontière ni raid avant J45 (écart n° 5 de la carte v2 inchangé). |
| Caravanes, rattachement | Aller 167 s, premier anneau à 40 (41 s) | Inchangés (mêmes sièges, même règle d’effort). |

Aucun écart n’appelle de réglage immédiat. **Kévin tranche** s’il veut aussi égaliser la dernière heure de marche vers la foudre et le givre (étendre le miroir au-delà du troisième anneau) ou rapprocher la foudre de Lunargent de sa date v2.
## Blocus

| Constante dans `scripts/blockades.gd` | Valeur |
|---|---:|
| `POST_PRICE` | 300 bois, 200 pierre, 600 écus |
| `POST_SECONDS` | 3 h de chantier |
| `DAILY_ECUS` | 2 000 écus par poste et par jour, en plus de la solde |
| `FORTIFICATION_DEFENSE` | +4 en défense pour la garnison du poste |
| `BOT_BUILD_ECUS` | 1 100 écus pour le chantier d’une cité du jeu (matériaux compris) |
| `BOT_RETRY_DAYS` | 10 jours entre deux chantiers d’une même cité du jeu |

Le poste est une installation militaire sur une case tenue. Il laisse la place à l’exploitation de la case. Le premier entretien est dû à la fin du chantier. À chaque échéance, si la caisse ne couvre pas le montant entier, le poste cesse de bloquer jusqu’à un versement ultérieur. Sans garnison, il ne bloque plus. Le détachement sur une case neutre reste à la solde de sa cité.

En fin de partie, les Halles et les caravanes rapportent environ 3 000 à 3 600 écus par jour. Un poste absorbe 56 à 67 % de ces rentrées. Avec 20 000 soldats à la solde, le poste et l’armée coûtent ensemble 4 000 écus par jour. Le Trésor doit financer la différence, en particulier quand la guerre coupe des routes. Voir le [rejeu TGN4](playtest/tgn4.md#recalage).

### Subsides

Les accords sont tarifés en écus par `scripts/diplomacy.gd`.

| Constante | Valeur | Usage |
|---|---:|---|
| `SUBSIDY_PEACE_PEACEFUL` | 500 | Paix avec l’Aube ou les Cendres au rang I. |
| `SUBSIDY_PEACE_HUMAN` | 1 800 | Paix avec une cité humaine au rang I. |
| `SUBSIDY_WAR_PEACEFUL` | 3 600 | Entrée de l’Aube ou des Cendres au rang I. |
| `SUBSIDY_WAR_HUMAN` | 1 000 | Entrée d’une cité humaine au rang I. |
| `SUBSIDY_PER_RANK` | 450 | Supplément par rang au-dessus du rang I. |
| `SUBSIDY_CAMP_PRESSURE` | 250 | Écus par membre d’écart entre les camps. Le prix augmente avec l’avance du camp adverse. |
| `SUBSIDY_MIN_PRICE` | 250 | Prix minimum d’un accord. |
| `BOT_SUBSIDY_PERIOD` | 60 jours | Une occasion de don par période et par cité du jeu, à un jour fixé par sa capitale. |
| `BOT_SUBSIDY_AMOUNT` | 300 | Don d’une cité du jeu, à un allié en priorité ou à une cité en paix avec elle. |
| `BOT_SUBSIDY_RESERVE_PER_RANK` | 2 500 | Écus gardés par rang dans le trésor du donateur pour la solde et les autres dépenses. |

Une paix payée fait sortir le payeur seul. La cité du jeu refuse si elle prépare une attaque contre lui. Un renfort payé est une déclaration au camp adverse avec le préavis habituel de 12 h. La cité refuse si le payeur est son ennemi ou si la déclaration ne la ferait pas rejoindre son camp. Le serveur compare le montant convenu au prix du moment avant de toucher aux écus. Un don entre joueurs arrive immédiatement à la capitale, si l’entrepôt peut recevoir la somme entière. Les caravanes d’aide continuent à transporter les autres ressources.

Au rang I, la paix à 500 écus représente la solde d’un jour de 5 000 soldats. Faire entrer une cité pacifique coûte 3 600 écus dès le rang I, près de deux jours de solde pour une armée de 20 000 soldats. Le trésor d’une cité du jeu reçoit les subsides comme les recettes du commerce.

## Attrition des armées

L’horloge de la carte applique la même règle en solo et en vallée, aux joueurs comme aux cités du jeu. Elle suit chaque armée sur sa case, en marche, en bataille, en garnison ou en escorte. Une case sous l’influence de sa nation ou d’une nation de son camp compte comme une terre amie. Dès qu’une armée y entre, elle retrouve ses 6 h de grâce.

| Constante dans `scripts/army_attrition.gd` | Valeur |
|---|---:|
| `GRACE` | 6 h continues hors territoire ami |
| `HOUR` | 3 600 s entre les prélèvements |
| `FIRST_RING_RATE` | 0,30 % des soldats à 1 case |
| `SECOND_RING_RATE` | 0,45 % à 2 cases |
| `EXTRA_RING_RATE` | +0,35 point par case à partir de la troisième |
| `MAX_RATE` | 3 % par heure |
| `RATE_SCALE` | 10 000 dix-millièmes par soldat |

La distance se compte en hexagones jusqu’à la case amie la plus proche. La première heure payante se termine après 7 h dehors. Les fractions de soldat s’ajoutent d’heure en heure jusqu’au départ d’un soldat entier. À effectif initial élevé, 48 h hors territoire ami coûtent environ 12 % à 1 case et 17 % à 2 cases. Après 72 h, ces chiffres passent à 18 % et 26 %. À 5 cases, le taux de 1,50 % par heure coûte environ 47 % en 48 h.

Les soldats reprennent la vie civile dans leur cité d’origine, dans la limite des places disponibles. Partis de l’armée, ils cessent de toucher la solde et de prendre deux repas par heure. À zéro soldat, l’armée est dissoute et le héros rentre. Les anciennes sauvegardes commencent la grâce au premier chargement.


## Conseil des cités du jeu

Le conseil statue une fois par jour après le relevé du rang et de la population des sièges. Les besoins du conseil tiennent compte du solde horaire de repas, du trésor, des conflits et de la place encore disponible. Aube et Cendres privilégient les routes et peuvent rejoindre un camp pour le défendre. Les humains ont davantage d’options offensives au voisinage de leurs terres.

| Réglage | Valeur et effet |
|---|---|
| `HUMAN_THREAT_ACADEMY` | Académie III du siège visé. Sous ce seuil, les humains ne déclarent pas la guerre contre lui, n’y lancent pas de raid et ne posent pas de nouveau blocus contre son camp. |
| `OFFENSIVE_WAR_LIMIT` | Une seule guerre initiée ou rejointe volontairement par cité, préavis compris. Les déclarations des adversaires restent libres. |
| `PEACE_RESPITE` | 14 jours après la paix séparée, la capitulation ou la fin du conflit, pour chacun des adversaires concernés. |
| `EXPANSION_DAYS`, `LANDS_PER_RANK`, `MAX_LAND` | Deux jours au moins entre rattachements, deux cases par rang hors capitale et dix au maximum. L’influence reste une limite supplémentaire. |
| `RAID_COOLDOWN`, `SEAT_RESPITE` | 12 jours entre raids d’une cité humaine, 10 jours de répit par siège. Le préavis reste de 12 h. |
| `MEMORY_HALF_LIFE`, `MOOD_HALF_LIFE` | 24 jours en moyenne pour réduire de moitié un souvenir, avec un ajustement selon la rancune. Quatre jours pour l’humeur générale. |
| `TRAIT_VARIATION`, `SCORE_WINDOW` | Traits tirés à ±0,24 autour du profil de faction, puis bornés entre 0,08 et 0,92. Les options à moins de 14 points de la meilleure gardent un poids proportionnel à leur marge. |
| `BETRAYAL_LOYALTY_MAX`, `BETRAYAL_CHANCE` | Au plus 0,42 de loyauté et 3,5 % de chance que le conseil envisage une trahison lorsque le reste de la situation le permet. Toute nouvelle déclaration suit le préavis et le répit. |
| `RELIEF_DAYS`, `SUBSIDY_MIN_TRUST` | 12 jours de repos diplomatique entre dons ou demandes. Une relation d’au moins 0,18, ou un même camp, ouvre l’entraide. |
| `ROUTE_CHANGE_DAYS`, `MOBILIZATION_DAYS` | Quatre jours entre ouvertures ou fermetures choisies, cinq entre changements d’effectif. L’arrêt du commerce en guerre s’applique immédiatement. |
| `GARRISON_STANCE_STEP`, `RECRUIT_ECUS_PER_GUARD` | L’effectif de gardes varie d’un quart autour de la garnison habituelle, dans la limite de la population. Un garde supplémentaire coûte un écu au recrutement, puis la solde habituelle. Les dépenses passent par le trésor disponible. |
