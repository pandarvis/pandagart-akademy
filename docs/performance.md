# Peaufinage 6 · Carte et cité sur iPhone

## Protocole reproductible

Le relevé compare la révision `1fb1f0f` à ce changement, le 2 décembre 2026,
sur Windows (Core i9-9900K, RTX 2080), avec Godot 4.7.2 et GL Compatibility.
Le viewport fait 390 × 844. La synchronisation verticale et le mode basse
consommation sont désactivés pendant les mesures graphiques.

```powershell
$godot = Join-Path $env:LOCALAPPDATA 'Temp/Pandagart-Godot/Godot_v4.7.2-stable_win64_console.exe'
& $godot --headless --path . --import
& $godot --path . --audio-driver Dummy --script res://tools/perf_probe.gd
& $godot --headless --path . --script res://tools/perf_probe.gd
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
