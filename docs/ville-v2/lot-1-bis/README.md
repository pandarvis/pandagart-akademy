# Ville v2 · Lot 1 bis — Une ville organique

Retour de Kévin : « Faudrait que ce soit plus organique une ville, pas tout aligné en mode perfection. »
Le bourg des Lanternes est maintenant un bourg ancien qui a poussé avec le temps. Il reste souple mais lisible.

Captures 430 × 932 produites par `tests/city_organic_capture.gd`, Godot 4.7.1 (rendu Compatibility), `--audio-driver Dummy` :

Commande avec le Godot 4.7.2 standard du poste de vérification.

```powershell
& 'C:\Users\gilge\AppData\Local\Temp\Pandagart-Godot\Godot_v4.7.2-stable_win64_console.exe' --audio-driver Dummy --path . --resolution 430x932 --script res://tests/city_organic_capture.gd -- docs/ville-v2/lot-1-bis
```

| Capture | Ce qu’on y voit | À comparer avec |
|---|---|---|
| `ville-niveau-1-perron.png` | Fondation : Académie, parvis au contour adouci, grande rue et traverse, quatre parcelles | `docs/ville-v2/lot-1/ville-niveau-1-perron.png` |
| `ville-niveau-3-plan.png` | Rang III : la traverse ondule, la ruelle du Marché coupe en biais, deux placettes | `docs/ville-v2/lot-1/ville-niveau-3-plan.png` |
| `ville-niveau-5-plan.png` | Rang V : îlots irréguliers, carrefours en biais, impasses, rue des Hauts en arc | `docs/ville-v2/lot-1/ville-niveau-5-plan.png` |
| `grande-cite.png`, `grande-cite-plan.png` | Grande cité : les maisons suivent les rues courbes ; vergers, potagers, appentis et haies dans les arrières d’îlots | `docs/ville-v2/lot-2/grande-cite.png`, `grande-cite-plan.png` |
| `gros-plan-rue-courbe.png` | Rue des Halles et ruelle des Tanneurs : pavés et bordures suivent la courbe, carrefour en biais | `ville/maquettes/rue.png` |
| `gros-plan-petite-place.png` | Placette de la Porte des Hauts : dallage, tilleul, banc et lanterne | — |

## Ce qui change

- **Rues courbes** (`scripts/city_layout.gd`). Chaque rue est un tracé lissé (Catmull-Rom). Les largeurs varient : grande rue 1,80 ; rues 1,34 ; chemins 1,10 à 1,20 ; ruelles et impasses 0,92. Les rues longent la rivière, et une rue peut en prolonger une autre (`after`) sans cassure. C’est le cas de la traverse, de la rue des Forges au marché, et de l’axe grande rue → pont.
- **Chaussées cuites** (`scripts/city_streets.gd`). Chaque rue est un ruban maillé qui suit son axe. Les pavés sont posés dans le sens de la rue (`city_paving.gdshader`, `along_street`). Les bordures sont continues et sont découpées aux carrefours et devant les seuils. Elles se referment au bout des impasses.
- **Îlots et places.** Les îlots ont des tailles et des formes différentes. Quatre petites places sont meublées : Halles, Forges, École et Porte des Hauts (puits, tilleul, banc, lanterne). Le parvis et la place marchande gardent leur rôle avec un contour adouci. Des réverbères jalonnent les rues.
- **Maisons qui suivent la rue** (`scripts/city_quarters.gd`). Une adresse est un point du front de rue : rue, côté et abscisse. La graine du tirage vient de cette adresse : la même ville revient à chaque chargement. Chaque maison s’oriente sur la tangente de sa rue, avec un recul tiré. Les maisons sont mitoyennes en rangée, isolées avec jardin, ou en léger biais. Les arrières d’îlots reçoivent vergers, potagers, appentis et haies. Rien ne chevauche une chaussée, une parcelle jouable, un repère, la rivière ou une voisine.
- **Ce qui ne bouge pas.** Les 15 clés de sites, les rangs d’ouverture I à V et les routes des sauvegardes ne changent pas. L’axe Académie → grande rue → pont reste droit. Sept parcelles ont glissé de 0,1 à 0,7 unité et suivent la tangente de leur rue : Rives, Remparts, Estacade, Bosquet, Coteau, Hauts et Tours. Leur seuil reste sur le bord de la chaussée. Champs, moulin, fours, grue, quai, pont et porte des Hauts restent dans leur quartier.

## Appels de rendu

Mesure avec la même caméra avant (commit `1ca8483`) et après, sur la vue 3D de la cité :

| Cadre | Avant | Après |
|---|---:|---:|
| Niveau I, perron | 299 | 222 |
| Niveau III, plan | 358 | 293 |
| Niveau V, plan | 632 | 518 |
| Grande cité | 951 | 705 |
| Grande cité, plan | 636 | 522 |
| Gros plan, rue courbe | 224 | 137 |
| Gros plan, petite place | 197 | 130 |

Les maillages restent cuits par secteur de 10 unités. Les chaussées utilisent deux matériaux (rue, place). Bordures, seuils, réverbères et mobilier passent au kit de matériaux partagé du lot 2 : cinq surfaces au plus par secteur.

## Contrôles automatiques (dans `[verify]`)

- `tests/city_progress_test.gd`
  - `_check_city_plan` : à chaque niveau, chaque porte ouverte est reliée au perron par la chaussée, y compris par une desserte ponctuelle. Chaque seuil touche le bord de sa rue. Aucune emprise ne mord sur une chaussée ni sur la rivière, et chaque parcelle reste dans son quartier. Aucune rue n’entre dans la rivière, sauf le pont.
  - `_check_organic_plan` : au moins 20 rues courbes, quatre largeurs, des impasses, deux à quatre placettes meublées, des carrefours en biais, un axe Académie → pont droit.
  - `_check_decor` : aucune maison ni aucun arrière d’îlot ne chevauche une rue, une parcelle, un repère ou la rivière. Les maisons regardent leur rue.
  - `_check_house_variety` : même tirage à deux chargements (gabarits, positions, orientations et cours). Une maison garde sa place quand la cité grandit. Aucune maison n’entre chez sa voisine (emprises tournées).
- `tests/ui_city_test.gd` : à chaque niveau, dans le jeu, chaque seuil ouvert touche sa rue et tombe dans une interruption de la bordure posée.
