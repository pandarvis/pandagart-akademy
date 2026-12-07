# Ville v2 · Lot 2 bis — Niveaux bien visibles et signature visuelle forte

Retour de Kévin sur le lot 2 : « Les différences de niveau avec les bâtiments sont très faibles, et ça reste encore timide sur la signature visuelle. »

Captures 430 × 932 produites par `tests/city_levels_capture.gd`, Godot 4.7.1 (rendu Compatibility), `--audio-driver Dummy`, interface masquée :

Commande avec le Godot 4.7.2 standard du poste de vérification.

```powershell
& 'C:\Users\gilge\AppData\Local\Temp\Pandagart-Godot\Godot_v4.7.2-stable_win64_console.exe' --audio-driver Dummy --path . --resolution 430x932 --script res://tests/city_levels_capture.gd -- docs/ville-v2/lot-2-bis
```

Modes d’atelier du même script : `-- <dossier> planches` (les trois planches des familles seules) et `-- <dossier> famille forge serre …` (gros plan I à V d’une ou plusieurs familles).

| Capture | Ce qu’on y voit | À comparer avec |
|---|---|---|
| `atelier-niveaux.png` (+ `atelier-niveau-1.png` … `-5.png`) | L’atelier d’alchimie de I à V, même caméra que la planche du lot 2 (cadrage élargi pour que la tour du niveau V tienne dans la vignette) | `../lot-2/atelier-niveaux.png` |
| `catalogue-niveau-1.png`, `catalogue-niveau-5.png` | Les 13 familles au niveau I puis V (catalogue aéré : les monuments du niveau V ne débordent plus sur la rangée voisine) | `../lot-2/catalogue-niveau-1.png`, `../lot-2/catalogue-niveau-5.png` |
| `familles-1.png`, `familles-2.png`, `familles-3.png` | Les 12 familles de parcelle, niveaux I à V côte à côte (4 familles par planche) | — |
| `grande-cite.png` | Grande cité dézoomée, même caméra et mêmes lots que le lot 2 (rangs mêlés) | `../lot-2/grande-cite.png` |
| `place-marchande.png` | Place marchande : le marché au niveau V et son beffroi, le grenier au niveau IV | `../lot-2/place-marchande.png` |
| `rue-de-la-futaie.png` | Rue de la Futaie, cité V | `../lot-2/rue-de-la-futaie.png` |
| `appels-de-rendu.txt` | Appels de rendu relevés pendant les captures | voir ci-dessous |

## Ce qui change

**Niveaux lisibles d’un coup d’œil** (`scripts/city_trades.gd`). Le lot 2 agrandissait le même modèle (échelle de 1,10 à 1,22 en largeur) et ajoutait un tuyau, des fioles, une lucarne. Chaque modèle suit désormais la même grammaire, avec des volumes nets :

| Niveau | Règle | Hauteur typique (symbole exclu) |
|---|---|---|
| I | petit bâtiment simple, un seul volume | 0,8 à 1,4 |
| II | volume principal plus haut ou plus large, premier ajout net (appentis, auvent, cheminée, porche, pergola) | 1,0 à 1,8 |
| III | un étage de plus (colombages) et une annexe de cour (aile, kiosque, séchoir, grange, logis) | 1,5 à 2,4 |
| IV | pierre de taille et chaînes d’angle, laiton, seconde annexe, bannière et enseigne pendue (le volume gagne surtout en emprise) | 1,5 à 2,5 |
| V | monument du quartier : tour, flèche, dôme, bulbe ou moulin, bannières, fanions, lumière chaude | 2,8 à 4,2 |

Les maisons de décor mesurent environ 1,4 à 2,3 : le niveau V les domine nettement, le niveau I reste plus modeste qu’elles.

**Signature visuelle** :
- symbole de métier deux fois plus grand (`SIGN_SIZE`), posé au faîte sur un mât, tourné vers la caméra ; socle de fer allégé (`scripts/city_signs.gd`) ;
- une couleur de toit propre à chaque famille, rangée dans `Palette.FAMILIES` (`roof`, aussi dominante `tone`) : maison vermillon, marché framboise, grenier paille, bibliothèque violet, observatoire bleu roi, atelier vert-de-gris, forge fer noir à faîtage de braises, scierie ambre, carrière lauze claire, futaie vert forêt, serre verre cyan, jardin vert tendre ;
- une silhouette par famille et une couronne propre au niveau V (`Palette.FAMILIES[...]["crown"]`) : tour d’escalier en poivrière, beffroi à horloge, moulin à ailes, flèche octogonale, tour à coupole, tour à bulbe, haut fourneau, tour de charpente à pignon, donjon crénelé et grue, tour de guet sur pilotis, nef étagée et lanterne de verre, tonnelle à trois étages.

**Ancrage d’animation (lot 5)**. Chaque modèle porte un nœud `Animation` (méta `anim`, et `anchor` pour survivre à la cuisson, voir `_prune` dans `scripts/city_kit.gd`) : fumée (maison, forge), auvent (marché), ailes (grenier : éolienne de pompe puis ailes du moulin, déjà modélisées), pages (bibliothèque), lunette (observatoire), vapeur (alambic de l’atelier), roue (scierie), treuil (carrière : poulie de la chèvre puis roue de carrier), hache (futaie, sur le billot), brume (serre), fleurs (jardin). L’animation n’est pas branchée.

**Emprise**. Tout le bâtiment reste sur sa parcelle de 2,37 × 1,96 ; la porte et son seuil restent dégagés côté rue ; une allée de pas japonais relie une porte décalée au seuil de la parcelle. Le volume de sélection de l’atelier (`Architecture.SHOP_OUTLINE`) suit le nouveau modèle.

**Règles du jeu** : aucune ne change (modèles seulement).

## Performance

La cuisson par matériau du lot 2 est conservée : un modèle cuit compte au plus deux instances (opaque, vitrages) et une surface par matériau du kit. Appels de rendu relevés par `tests/city_levels_capture.gd`, mêmes caméras :

| Vue | Lot 2 | Lot 2 bis | Écart |
|---|---|---|---|
| Grande cité | 961 | 974 | +1,4 % |
| Place marchande | 413 | 421 | +1,9 % |
| Rue de la Futaie | 463 | 471 | +1,7 % |

## Contrôles automatiques (dans `[verify]`)

`tests/city_progress_test.gd`, `_check_level_readability`, pour les 12 familles de parcelle :
- le volume englobant du bâtiment (symbole exclu) croît strictement de I à V, et V dépasse I d’au moins 60 % en hauteur ou en emprise ; au niveau V, la silhouette mesure au moins 2,6 ;
- le bâtiment reste sur sa parcelle ; aucune pièce entre la porte et le bord de la parcelle ;
- le symbole est présent, deux fois plus grand qu’au lot 2, au faîte, sur un mât planté dans la parcelle ;
- l’ancrage d’animation est présent, du bon type, sur le modèle, et survit à la cuisson ;
- couleurs de toit distinctes deux à deux et distinctes des toitures des maisons de décor ; couronnes distinctes ; profils de hauteur du niveau V distincts deux à deux.

`_check_trade_models` (lot 2) continue de vérifier les 65 variantes : enseigne au faîte, dominante présente, cuisson au kit partagé, plus de géométrie à chaque rang.
