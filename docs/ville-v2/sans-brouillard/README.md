# Ville — Sans brouillard : une campagne neutre autour de la cité

Retour de Kévin : « Le brouillard, j’aime pas. Possible d’avoir un décor neutre ? Comme c’est la ville qui
grandit, pas besoin de brouillard. » **Aucune règle de jeu ne change** : seul l’affichage de la cité bouge.

## Ce qui change

1. **Plus de brouillard, à aucun niveau.** Le voile plein écran, ses clairières, les halos des bornes et la
   brume de lisière sont retirés. `scripts/valley_fog.gdshader` ne servait qu’à la cité (la carte du monde
   ne l’utilise pas) : il est supprimé. Les teintes de brume de `city_palette.gd` aussi.
2. **Une campagne neutre tout autour** (`scripts/city_countryside.gd`) :
   - **prés** en parcelles de teintes voisines (foin, herbe drue, pré fauché), dessinés par le shader du sol
     (`valley_ground.gdshader`) au-delà de l’emprise de la ville ;
   - **haies** sur les bords des parcelles, avec des passages et quelques arbres de haie ;
   - **bosquets** épars, et quelques arbres sur les terres que la ville gagnera ;
   - **six chemins de terre** : routes du sud, du nord et de l’est vers les portes de la cité V, un chemin
     des champs, un chemin du sud-ouest et un chemin de halage le long de la rivière ;
   - la **rivière** continue, les **collines** montent au loin et la **lisière des bois** les couvre ;
   - palette apaisée : les teintes suivent celles du niveau (sol, feuillage) ; le niveau III passe d’un ocre
     soutenu à un vert olive, pour ne pas concurrencer la ville. Les haies portent une ombre légère à
     hauteur de rue et plus aucune dès la distance moyenne, comme les bois.
3. **Quartiers pas encore ouverts : un terrain vierge.** Ni rue future, ni parcelle, ni cadenas : du pré,
   des haies et quelques arbres. Les **bornes** du prochain niveau restent, discrètes : un piquet et un
   petit panneau de bois (moins de 0,45 de haut), sans laiton, sans lueur, sans halo. Le repère 2D au
   cadenas est retiré ; un toucher sur la borne ouvre toujours la fiche « Terrain à venir » avec le niveau
   requis.
4. **La ville grandit sur la campagne.** Au passage de niveau, la transition est la même (la caméra recule,
   l’onde part de l’Académie, les cases du nouvel âge sortent de terre) ; l’onde couche en plus les haies,
   bosquets et chemins qu’elle atteint, et les prés reculent devant la ville. En « Réduire les animations »,
   tout bascule sous le fondu, comme avant.
5. **Limites de caméra.** Le joueur glisse jusqu’à 4 unités au-delà du territoire ouvert (au lieu de 1,5),
   plus le retour élastique. Le décor (bois, haies, prés, chemins) couvre tout ce que la caméra peut
   montrer, vue Plan comprise : aucun bord vide.

## Comment la campagne suit la ville

`city_countryside.gd` calcule une fois l’**emprise de la cité à chaque niveau** : un profil radial
(160 secteurs autour du centre des enceintes, comme `Ages.enclosure`) tiré du plan des quartiers — rues
avec leurs façades, parcelles, maisons et cours, clairières, repères —, élargi de 5 secteurs de part et
d’autre, plus un recul (1,6 à 1,8 unité au hameau et au village, 4,2 dès le bourg, où l’enceinte se pose).

Chaque haie, bosquet ou tronçon de chemin porte le **premier niveau dont l’emprise le couvre** : il reste
affiché tant que l’Académie est en dessous, puis s’efface. Ce qui n’est jamais atteint (la campagne
lointaine) se range avec les bois. Une ancienne partie qui a un lot ouvert en avance efface la campagne de
ce rang.

Performance (lot 6 conservé) :

- haies et bosquets en **lots instanciés par rang et par secteur de 32 unités** (trois feuillages et un fût,
  les matériaux des bois, teintés par la palette) ; les chemins en **un ruban cuit par groupe** ;
- la campagne lointaine rejoint les secteurs des bois existants (aucun appel de rendu en plus) ;
- tout est indexé par le rejet hors champ et les distances de détail (`Campagne` traitée comme `Bois`) ;
- les lots instanciés reçoivent une **boîte englobante explicite** (`MultiMesh.custom_aabb`). Sans pilote
  graphique, le serveur factice rendait une boîte vide : chaque secteur de bois était compté comme au
  centre de la cité, jamais rejeté. L’estimation des appels de rendu du test est donc plus juste (et plus
  basse) qu’avant.

## Appels de rendu

**Test lot 6** (headless, cité V de démonstration, appels estimés, plafonds inchangés) :

| Vue | Avant | Après | Plafond |
|---|---:|---:|---:|
| Parvis | 549 | 409 | 634 |
| Rue (vue fixe du banc) | 663 | 539 | 763 |
| Distance moyenne | 459 | 399 | 528 |
| Plan | 262 | 254 | 302 |

**Captures** (PC fenêtré, RTX 2080, GL Compatibility, 430 × 932, appels réels de la vue 3D ;
`appels-de-rendu-avant.txt` et `appels-de-rendu-apres.txt`) :

| Capture | Avant | Après |
|---|---:|---:|
| Niveau I, perron | 209 | 272 |
| Niveau I, plan | 212 | 286 |
| Niveau III, plan | 171 | 209 |
| Niveau III, bord de caméra | 87 | 85 |
| Niveau V, plan | 242 | 266 |

Les vues des niveaux I à III gagnent des appels : sous le brouillard, la campagne était presque nue ; elle
porte maintenant haies, bosquets et chemins (un groupe par rang et par secteur). Elles restent loin des
plafonds, fixés pour le niveau V.

**Banc PC fenêtré** (`tools/city_bench.gd -- --plafond=632`, cité V de démonstration). Les deux colonnes
ont tourné l’une après l’autre sur la même machine (« avant » : export de `2bba687`) ; relevés complets
dans `banc-pc-avant.txt` et `banc-pc-apres.txt`.

| Scénario | Avant : moy. / P95 / pire | Après : moy. / P95 / pire | Appels réels |
|---|---|---|---:|
| Vue fixe au niveau V | 2,65 / 3,75 / 6,20 ms | 2,66 / 3,75 / 6,31 ms | 549 → 552 (plafond 632) |
| Glissement continu | 3,98 / 5,75 / 13,91 ms | 3,22 / 4,64 / 19,25 ms | 541 → 543 |
| Pincement | 4,95 / 7,64 / 33,38 ms | 4,19 / 6,59 / 28,68 ms | 348 → 356 |
| Ouverture d’un anneau (IV → V) | 5,69 / 15,91 / 36,42 ms | 5,00 / 15,48 / 35,82 ms | 611 → 617 |
| Livraison d’un chantier | 2,35 / 3,08 / 19,33 ms | 2,56 / 3,58 / 21,96 ms | 550 → 553 |
| Premier affichage de la cité V | 2 220 ms | 2 417 ms | — |

Le premier affichage prend environ 200 ms de plus : plantations de campagne (≈ 70 ms, une fois par
lancement), lisière des bois étendue et pose des groupes. Le calcul du plan des quartiers (≈ 360 ms) n’est
pas nouveau : il a seulement lieu plus tôt, dans l’étape « relief et bois ». Le drapé des chemins sur le
relief lit une fois chaque sommet (1,5 s sans cache, 39 ms avec).

## Captures (430 × 932)

| Avant | Après | Vue |
|---|---|---|
| `avant-niveau-1-perron.png` | `apres-niveau-1-perron.png` | Niveau I, cadrage d’accueil (perron) |
| `avant-niveau-1-plan.png` | `apres-niveau-1-plan.png` | Niveau I, bouton Plan |
| `avant-niveau-3-plan.png` | `apres-niveau-3-plan.png` | Niveau III, bouton Plan |
| `avant-niveau-5-plan.png` | `apres-niveau-5-plan.png` | Niveau V, bouton Plan |
| `avant-niveau-3-bord-camera.png` | `apres-niveau-3-bord-camera.png` | Niveau III, caméra poussée au coin sud-ouest de ses limites |

Elles se refont avec (« avant » : la révision `2bba687`) :

```powershell
& 'C:\Users\gilge\AppData\Local\Temp\Pandagart-Godot\Godot_v4.7.2-stable_win64_console.exe' --audio-driver Dummy --path . --resolution 430x932 --script res://tests/city_countryside_capture.gd -- docs/ville-v2/sans-brouillard apres
```

## Recette

`tests/ui_city_test.gd` (joué par `[verify]`) :

- **nouvelle recette `_verify_countryside`** (aussi seule : `-- --campagne-only`) : aucun voile ni shader de
  brouillard ; campagne posée (haies, bosquets et chemins de chaque rang, campagne lointaine) ; niveau I
  sans rue future ; bornes discrètes et sans cadenas ; **à chaque niveau, aucune haie, aucun arbre ni
  chemin encore affiché ne touche le bâti, le mur ou les tours** (contrôle sur le plan réel des quartiers et
  l’enceinte) ; à chaque niveau, aux quatre coins des limites de caméra et à trois zooms, les coins de
  l’écran tombent dans le décor ; la vue Plan montre la ville sur sa campagne ;
- **lot 3** : l’état verrouillé devient « Terrain à venir » (borne discrète, site encore en campagne) ; au
  niveau V, plus de borne et seule la campagne lointaine reste ; l’ancienne partie efface la campagne autour
  de ses lots et de son chantier ;
- **lot 6** : chaque seuil du parcours complet (animé puis « Réduire les animations ») vérifie que la
  campagne gagnée s’est effacée et que le reste demeure ; plafonds inchangés ;
- **passage d’âge** : les haies et bosquets du nouvel anneau se couchent sous l’onde ;
- ambiances et ville finie : plus de densité de brume à vérifier, la campagne suit le palier.

`tests/game_test.gd` et `tests/ui_army_test.gd` lisaient la densité du voile : ils vérifient maintenant
la campagne.

## Fichiers

- `scripts/city_countryside.gd` (nouveau) : emprise par niveau, parcellaire, haies, bosquets, chemins.
- `scripts/city_stage.gd` : voile retiré ; campagne (`countryside()`, `countryside_rank()`), retrait des
  haies sous l’onde, bornes discrètes, limites de caméra (`COUNTRYSIDE_MARGIN`).
- `scripts/city_streets.gd` : la lisière des bois s’étend à tout ce que la caméra peut montrer ; prés
  dégagés près de la ville ; boîtes des lots d’arbres.
- `scripts/valley_ground.gdshader` : prés en parcelles au-delà de l’emprise de la ville.
- `scripts/city_layout.gd` : relief partagé (`elevation`) ; `scripts/city_quarters.gd` : `plan()`.
- `scripts/city_visibility.gd` : `Campagne` indexée comme les bois ; boîtes des lots instanciés.
- `scripts/city_palette.gd` : sans teintes de brume ; terre des chemins ; niveau III adouci.
- `scripts/screens/city_screen.gd` : fiche « Terrain à venir ».
- Supprimé : `scripts/valley_fog.gdshader`.

## Limites

- Pas de mesure sur iPhone ici. Sur PC, le premier affichage de la cité calcule en plus les plantations
  de campagne (une fois par lancement) et pose les groupes ; à confirmer avec le banc sur l’iPhone.
- Le chemin qui mène au bourg s’arrête à l’emprise du niveau (environ deux unités avant les premières
  maisons au hameau) : il « arrive » au village sans entrer dans les rues.
