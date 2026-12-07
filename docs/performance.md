# Peaufinage 6 · Carte et cité sur iPhone

## Protocole reproductible

Le relevé compare la révision `1fb1f0f` à ce changement, le 2 décembre 2026,
sur Windows (Core i9-9900K, RTX 2080), avec Godot 4.7.2 et GL Compatibility.
Le viewport fait 390 × 844. La synchronisation verticale et le mode basse
consommation sont désactivés pendant les mesures graphiques.

```powershell
$godot = Join-Path $env:LOCALAPPDATA 'Temp/Pandagart-Godot/Godot_v4.7.2-stable_win64_console.exe'
& $godot --headless --audio-driver Dummy --path . --import
& $godot --path . --audio-driver Dummy --script res://tools/perf_probe.gd
& $godot --headless --audio-driver Dummy --path . --script res://tools/perf_probe.gd
```

Le profil crée une sauvegarde temporaire de 1 309 terres et 48 villes, avec
un siège et une armée en marche. Il mesure douze lectures via
`WorldStore.load_world()`. Le chargement couvre la lecture, le décodage et la
validation de la sauvegarde. Il est chronométré à part du montage de la carte.

Après huit images de chauffe, chaque scénario graphique mesure 90 images.
Le temps couvre la mise à jour éventuelle de la caméra et l’image rendue
jusqu’au début de la suivante. Le nombre d’appels de dessin est une moyenne
fournie par le moteur. En headless, la mesure porte sur la boucle CPU
et le pilote ne fournit aucun compteur GPU. L’argument
`-- --captures=res://.godot/perf-captures` en mode graphique enregistre une
image par scénario.

## Résultats avant et après

| Scénario | p50 avant → après | p95 avant → après | Max avant → après | Appels de dessin avant → après |
|---|---:|---:|---:|---:|
| Vue d’ensemble au repos | 6,43 → 0,60 ms | 8,89 → 0,95 ms | 12,90 → 1,59 ms | 1 511 → 75 |
| Zoom serré à 0,80 au repos | 33,90 → 1,00 ms | 41,24 → 2,05 ms | 51,53 → 2,46 ms | 7 383 → 158 |
| Glissement à 0,80 | 108,95 → 2,34 ms | 141,87 → 8,39 ms | 187,54 → 10,04 ms | 5 905 → 144,6 |
| Zoom continu de 0,23 à 1,28 | 138,34 → 4,05 ms | 286,18 → 9,97 ms | 340,23 → 160,92 ms | 8 411,9 → 221,6 |
| Cité développée animée | 2,77 → 1,81 ms | 3,48 → 3,58 ms | 6,84 → 5,30 ms | 1 330 → 724 |
| Chargement de la sauvegarde | 26,41 → 25,70 ms | 29,66 → 48,75 ms | 29,66 → 48,75 ms | — |

Le glissement et le zoom sont sous le budget de 16,67 ms au p95 sur ce PC.
Le zoom enregistre encore une pointe de 160,92 ms. Ce scénario commence par un
saut de caméra et inclut la première construction du relief aux seuils de
détail. Le chargement médian est voisin de la référence et le p95 varie sur
les douze lectures. Les 60 i/s et la consommation restent à mesurer sur
iPhone.

| Instant de mesure | Nœuds avant → après | Mémoire Godot avant → après | Mémoire vidéo avant → après |
|---|---:|---:|---:|
| Vue d’ensemble | 63 → 76 | 44,63 → 44,68 Mio | 13,26 → 11,92 Mio |
| Zoom serré | 63 → 76 | 48,74 → 45,01 Mio | 27,53 → 12,49 Mio |
| Fin du glissement | 63 → 76 | 49,33 → 45,04 Mio | 26,96 → 12,39 Mio |
| Fin du zoom continu | 63 → 76 | 55,41 → 45,53 Mio | 43,89 → 11,68 Mio |
| Carte fermée | 8 → 8 | 44,24 → 41,20 Mio | 40,29 → 10,17 Mio |
| Cité développée | 720 → 137 | 55,65 → 48,74 Mio | 51,70 → 25,04 Mio |
| Cité fermée | 8 → 8 | 49,15 → 46,03 Mio | 42,49 → 16,43 Mio |

Le compteur de mémoire Godot concerne son allocateur et la mémoire vidéo
rapportée comprend les allocations du moteur pour l’ensemble du processus.
Les mesures ont relevé zéro nœud orphelin.

## Carte, cité et repos

- La carte découpe le fond selon la fenêtre de caméra et conserve des bandes
  de relief, de décor et de constructions autour du portrait. Une marge
  couvre le débordement des silhouettes et permet de réutiliser les bandes
  pendant un glissement. La vue d’ensemble couvre les 5 419 cases et conserve
  les douze gisements d’essence. Les gisements ordinaires apparaissent au zoom
  rapproché. Les contours gardent une largeur à l’écran via un shader.
- Les marques de guerre et de caravane ont leurs propres couches. Une mise à
  jour de siège réutilise le terrain et les gisements. Les gisements partagent
  une texture d’icônes préparée à l’ouverture de la carte et les ressources des
  bandes sont libérées à leur sortie de la fenêtre ou à la fermeture.
- La cité regroupe les pièces statiques par matériau et par secteur ou
  bâtiment. La cité développée passe de 650 à 67 instances de maillage et de
  742 à 382 surfaces. Le compteur relève 155 matériaux dans les deux cas.
  Les lumières conservent leurs positions, les marcheurs et les cristaux
  visibles restent animés, et les textures de panneau sont chargées au
  besoin.
- Après 0,5 s sans geste ni animation, Godot attend jusqu’à 33 ms entre les
  passages de sa boucle au repos. Le premier événement de saisie rétablit le
  rythme normal. Le rendu est suspendu en arrière-plan et rétabli au retour.
  Les corps des fiches de carte et de cité sont libérés à leur fermeture.

Les captures Windows ont permis de comparer la vue d’ensemble, le relief
proche, les bordures, les gisements et la cité. Le lissage de certains
contours et halos peut différer localement avec le dessin par lots.

## Vérification

L’import et les 30 suites de `mayhem.toml` se terminent avec le code 0.
`ui_map` et `ui_population` passent également en mode graphique. Le
diagnostic audio observé à la sortie de `game_test` est également présent
sur la révision de référence.

## Rendu passe 2 · premier passage d’âge

La fête du passage d’âge (guirlandes, gerbes, aurore, caméra de fête en perspective) compilait ses shaders
dans l’image du passage : 1 273 ms à froid au banc. La cité les prépare désormais au chargement, hors écran
(`scripts/city_festival.gd`, « Répétition de la fête ») : 47,8 ms à froid, vue fixe toujours à 552 appels
pour un plafond de 632. L’ouverture d’anneau du banc se joue maintenant un soir d’été (fête complète) ;
`tools/city_bench.gd -- --sans-chauffe` donne le témoin et `tools/premier_passage.gd` isole le premier
passage. Protocole « à froid » et tableau : `docs/captures/rendu-passe2/README.md`.

## Démarrage · écran de chargement (6 décembre 2026)

Retour de Kévin : « Ça lag un peu au démarrage ». La scène principale est désormais `chargement.tscn`
(`scripts/boot/loading_screen.gd`) : le portail-vitrail fermé de l’écran titre, une barre de laiton et
des étapes (« Allumer les lanternes… », « Réveiller la vallée… », « Rassembler les héros… »). Tout ce qui
saccadait après le lancement est fait là, puis l’écran titre s’ouvre (fondu de 0,45 s, aucun en
mouvement réduit). Le logo de démarrage (`application/boot_splash/*`) et l’écran de lancement iOS ne
changent pas.

Ce qui est préparé (`scripts/boot/boot_preparation.gd` le garde pour la session) :

| Étape | Ce qui se passe |
|---|---|
| Allumer les lanternes | scripts de la cité chargés en tâche de fond (`load_threaded_request`) ; ceux du titre et de la partie suivent en tâche de fond pendant les étapes suivantes |
| Ouvrir le registre | lecture de la sauvegarde, comme la partie la lira (aucune écriture) |
| Réveiller la vallée | construction de **la** cité du joueur à son niveau, dans des coulisses cachées sous l’écran ; réseau et quartiers cuits case par case (40 ms par image) au lieu d’une seule image |
| Cuire les pierres | lots en attente, répétition de la fête (passage d’âge, aurores, gerbes, lucioles), pincement simulé de la rue au plan (lots du plan assemblés, distance moyenne, ombres) |
| Accorder les saisons | averse d’automne, neige d’hiver et nuit d’été une image chacune (voile de pluie, parapluies, bonnets, lucioles), puis le temps réel |
| Tracer le survol | cadrage en perspective du survol de l’écran titre, sur cette même cité |
| Préparer les salles | fin du chargement des scènes du titre et de la partie |
| Déplier la carte | atlas monté comme à l’ouverture de la carte : relief peint gardé en cache, programmes du paysage, des traits et des nuages |
| Rassembler les héros | illustrations et portraits chargés en tâche de fond et gardés, programme des vignettes arrondies |
| Encrer les grimoires | glyphes des trois polices aux tailles de l’interface et des fiches |

L’écran titre n’a plus de seconde cité : il pose la caméra de générique sur la cité préparée
(`title_flight.gd`, `Director`) et la rend aux coulisses quand le joueur entre ; la partie la reprend
(`city_screen.gd`, `mount_stage`) au lieu de la reconstruire. Sans écran de chargement (tests, outils),
le titre et la partie construisent leur cité comme avant. Une fois la partie ouverte, plus aucune
préparation n’est permise (`boot_preparation.gd`, `sealed`).

### Protocole

Même PC (Core i9-9900K, RTX 2080), Godot 4.7.1, GL Compatibility, 430 × 932, synchronisation verticale
coupée, pilote audio Dummy. « Avant » : révision `93b957c`. Le banc pose sa propre partie (Académie au rang
IV, ou aucune sauvegarde avec `--nouvelle`) dans `user://banc-demarrage`, lance la scène principale du
projet, attend l’écran titre prêt, touche « Entrer à l’Académie », puis enchaîne pincement, carte, retour,
seconde ouverture de la carte (témoin), passage d’âge et repos jusqu’à 30 s de jeu.

```sh
Godot --path . --audio-driver Dummy --resolution 430x932 --script res://tools/startup_bench.gd [-- --nouvelle] [--captures=<dossier>] [--json=<fichier>]
```

« À froid » : copie du projet avec un `override.cfg` (dossier utilisateur neuf, donc cache de shaders de
Godot vide, et `rendering/limits/opengl/max_lights_per_object` changé pour contourner le cache du pilote),
comme dans `docs/captures/rendu-passe2/README.md`.

### Résultats · Académie au rang IV, cache chaud (deux à trois essais)

| Mesure | Avant | Après |
|---|---:|---:|
| Lancement → écran titre prêt | 4,20 à 4,24 s | 4,55 à 4,80 s (dont chargement 4,5 à 4,7 s) |
| Pire image avant l’écran titre prêt | 2 202 à 2 319 ms (survol construit sur le titre) | 1 003 à 1 027 ms (sous la barre de chargement) |
| Pire image sur l’écran titre (3 s) | 211 à 242 ms | 4,8 à 7,0 ms |
| Entrée à l’Académie (toucher → partie prête) | 4 060 à 4 153 ms | 110 à 119 ms |
| Premier pincement (rue → plan → rue) | 137 à 827 ms | 9,9 à 15 ms |
| Ouverture de la carte | 230 à 253 ms | 81 à 89 ms |
| Seconde ouverture de la carte (témoin) | 97,6 ms (à froid) | 80 à 85 ms |
| Premier passage d’âge IV → V | 69 à 71 ms | 60 à 74 ms |
| **Pire image des 30 premières secondes de jeu** | **4 060 à 4 153 ms** | **110 à 119 ms** |
| Attente totale lancement → partie | ≈ 8,3 s | ≈ 4,7 à 4,9 s |

### Nouvelle partie (aucune sauvegarde), cache chaud

| Mesure | Avant | Après |
|---|---:|---:|
| Lancement → écran titre prêt | 2,91 s | 4,47 à 4,60 s |
| Pire image avant l’écran titre prêt | 1 895 ms | 812 à 840 ms (sous la barre) |
| Pire image sur l’écran titre | 192 ms | 4,7 à 5,1 ms |
| Entrée à l’Académie | 2 968 ms | 109 à 113 ms |
| Premier pincement | 10,0 ms | 9,9 à 13,7 ms |
| Ouverture de la carte | 323 ms | 85 à 119 ms |
| Premier passage d’âge I → II | 42,0 ms | 37 à 39 ms |
| **Pire image des 30 premières secondes** | **2 968 ms** | **109 à 119 ms** |

### Académie au rang IV, cache froid (première ouverture après installation)

| Mesure | Avant | Après |
|---|---:|---:|
| Lancement → écran titre prêt | 3,61 s | 5,40 s (chargement 5,26 s, pire image 1 082 ms) |
| Pire image sur l’écran titre | **16 166 ms** (compilation au premier survol) | 5,7 ms |
| Entrée à l’Académie | 3 613 ms | 115 ms |
| Premier pincement | 1 899 ms | 22,1 ms |
| Ouverture de la carte | 240 ms | 89,5 ms |
| Premier passage d’âge IV → V | 65,6 ms | 62,9 ms |

Étapes du chargement (rang IV, cache chaud) : lanternes 1 320 ms, registre 4 ms, vallée 2 385 ms,
cuisson 375 ms, saisons 30 ms, survol 26 ms, salles 0 ms (déjà chargées en tâche de fond), carte 172 ms,
héros 187 ms, grimoires 166 ms. La plus longue image du chargement (≈ 1 s sur ce PC) est la construction
de la cité elle-même (`city_stage.gd`, `_ready` : relief, bois, campagne et sites) ; la barre avance
avant et après.

### Ce qui reste

- **Entrée, ≈ 110 ms** : la mise en place de la partie (`game.gd`, `_ready` : lecture et enregistrement
  de la sauvegarde, coque, écrans, guide) en petites parts de 10 à 40 ms, sans réchauffage en cause. Elle
  tombe sur le toucher qui change de scène, pas au milieu d’une animation.
- **Carte, ≈ 85 ms à chaque ouverture** : l’atlas est reconstruit à chaque fois ; la seconde ouverture
  coûte autant que la première, ce n’est donc plus une première compilation.
- **Passage d’âge, 60 à 74 ms** : la synchronisation du nouvel anneau, identique à chaud (déjà relevée
  par la passe 2 du rendu).
- **Chargement à 4,5 à 5,4 s sur PC** (jusqu’à 5,6 s relevés quand d’autres tâches occupaient la machine) : sous le repère de 6 s. Il reste dominé par la compilation des
  scripts (≈ 1,3 s en tête, le reste en parallèle) et la construction de la cité.

### Relevé sur iPhone

Chaque lancement note la durée et les étapes du chargement, puis la pire image des 30 premières
secondes de jeu et de quatre moments : entrée dans la cité, premier pincement, première ouverture de la
carte, premier passage d’âge (`scripts/boot/startup_watch.gd`). Le banc de la cité (Réglages, cinq
touchers sur la version) affiche ces lignes « Démarrage » en tête de son relevé et les écrit dans
`user://perf/banc-*.json` (clé `demarrage`). Pour un relevé complet : lancer l’app, entrer, pincer,
ouvrir la carte, revenir, puis lancer le banc après 30 s. Au repos, Godot espace ses images jusqu’à
33 ms : seules les images plus longues sont des à-coups.
