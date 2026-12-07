# Carte v2 · lots 1 à 4 · captures de contrôle

Captures 430 × 932 (une en 390 × 844) prises sur la base intégrée : main `9023d96` (lot 5) + `reference/carte-v2` (`e3dbca2`)
\+ correction de l’entrée « Jouer à deux » / « Votre vallée ». Rendu GL Compatibility, Godot 4.7.1, Windows, RTX 2080,
pilote audio Dummy. Ce sont les framebuffers de `main.tscn`, onglet Territoires, HUD complet.

Commande avec le Godot 4.7.2 standard du poste de vérification.

```sh
PANDAGART_ATLAS_CAPTURES=build/captures/carte-v2 "C:/Users/gilge/AppData/Local/Temp/Pandagart-Godot/Godot_v4.7.2-stable_win64_console.exe" --audio-driver Dummy \
  --rendering-method gl_compatibility --resolution 430x932 --path . res://tests/atlas_integration_capture.tscn -- --atlas-capture
```

Le pilote termine avec le code 0 si le pic d’appels de rendu reste sous le plafond de comparaison (302).

| Capture | Contrôle | Appels (pic à l’ouverture) |
|---|---|---:|
| `01-vallee` | Vallée entière plein écran, sans hexagone flottant ; huit capitales avec leur niveau ; « Influence 15 / 14 · 1 case instable » | **229** |
| `02-region` | Terres du siège, frontières, routes ; neige de décembre | 182 |
| `03-local` | Vue locale, filtres coupés | 161 |
| `04-filtres` | Gisements, Armées et Commerce actifs ; case instable hachurée | 187 |
| `05-capitale` | Diorama 3D d’Aubefeuille (niveau 4) dans sa fiche | 113 (123) |
| `06-lunargent` | Seconde cité : « Capitale · La cité de Lunargent · Niveau 3 », anneau jade, aucune mention « alliée » | 69 (74) |
| `07-cite-du-jeu` | Royaume du jeu | 164 (170) |
| `08-bourg` | Bourg du Saule, parcelle centrale | 117 (122) |
| `09-instable` | Zoom 3D sur une case instable : diorama + fiche « Instable : il manque 2 habitants… » | 184 (185) |
| `10-armee` | Armée en marche avec le filtre Armées | 164 |
| `11-region-390` | Région en 390 × 844 avec le HUD | 206 |
| `decembre-07h/12h/17h/22h` | Cycle jour/nuit de décembre, neige | 182 à 186 |
| `rang-1` à `rang-5` | Même cadrage : la cité grandit du niveau I au niveau V | 113 (119) |

`mesures.json` donne le détail (primitives, géométrie des sièges et des royaumes, budget).

## Performance

- Pic mesuré : **229 appels** (vallée entière) pour un plafond de comparaison de **302**. Le fil graphique avait
  relevé 227 en WebGL 2 ; l’écart vient du pilote natif.
- Plafonds du lot 6 de la ville inchangés : `tests/ui_city_test.gd` (`LOT6_DRAW_CEILINGS` parvis 634, rue 763,
  moyenne 528, plan 302) n’est pas modifié par l’intégration, et la suite passe.

## Correction apportée à l’intégration

Les captures du fil graphique venaient d’une version web, où l’entrée « Jouer à deux » est masquée. Sur iPhone,
elle partage la rangée du titre ; le nouveau bouton de 44 pt à texte rogné la réduisait à « Vo ». Elle garde
désormais son libellé entier (le titre se resserre, la ligne d’influence finit par « … » si besoin). Contrôle ajouté
dans `tests/ui_map_test.gd`.

## « Réduire les animations »

Couvert par `tests/tile_diorama_test.gd` : en mouvement réduit, le diorama s’ouvre directement dans sa pose
finale et la rotation au doigt est coupée ; la lecture, les boutons et le retour du focus restent.
