# Ville v2 · Lot 6 — Fluidité et qualification

Référence : lot 6 de `ville/TICKETS.md` et `ville/visibilite.gd`. Le code est porté dans `scripts/` ; le jeu
ne dépend pas de `res://ville/`. **Aucune règle de jeu ne change** : ce lot ne touche qu’à l’affichage de la
cité, au moment où il est préparé et à sa mesure.

## En bref

| Mesure (PC, cité V de démonstration, 430 × 932) | Avant (`9db1456`) | Après |
|---|---:|---:|
| Pire image à l’ouverture d’un anneau (IV → V) | 222,8 ms | **31,5 ms** |
| Retour à la capitale (Territoires → Cité, niveau V, headless) | 1 240 ms | **14 ms** |
| Appels de rendu, pincement de la rue jusqu’au plan (moyenne) | 606 | **346** |
| Appels de rendu, vue fixe au niveau V (rue, 16 unités) | 605 | **549** |
| Premier affichage de la cité V (construction) | 2 172 ms | 2 006 ms |
| Mémoire vidéo rapportée (vue fixe / après le plan) | 57,8 / 58,0 Mio | 71,6 / 87,4 Mio |

Sur ce PC, toutes les navigations tiennent largement 60 i/s (P95 ≤ 4,0 ms). Le chiffre qui compte reste celui
de l’iPhone 13 : la procédure est plus bas, le banc est intégré au jeu.

## Ce qui change

### 1. Niveaux de détail et rejet hors champ (`scripts/city_visibility.gd`, `scripts/city_kit.gd`)

Porté de `ville/visibilite.gd`. Trois distances selon la largeur de sol visible, avec hystérésis :

| Distance | Largeur | Affichage |
|---|---|---|
| Rue | < 17 (retour sous 15,5) | Modèles complets, ombres de tout le décor |
| Moyenne | 17 à 26 (retour sous 23) | Variantes réduites ; plus d’ombre pour le décor, la maçonnerie et les arbres. Les bâtiments jouables gardent la leur |
| Plan | ≥ 26 | Soleil sans ombre ; décor, réseau et parcelles en **lots assemblés de 32 unités** par matériau |

- **Variantes réduites cuites au chargement.** La cuisson du kit note les pièces « massives » (dimension
  médiane ≥ 0,14 et plus grande ≥ 0,32, comme `ville/assemblage.gd`). Chaque instance cuite reçoit une
  variante sans petits accessoires (ferrures, enseignes, pots, moulures), qui partage les sommets du modèle
  complet. Elle n’est gardée que si elle retire au moins 25 % des triangles d’une surface. Une instance faite
  seulement d’accessoires disparaît à distance moyenne.
- **Lots du plan** : assemblés une fois, hors de l’image (une pièce source puis un lot par étape, sous le
  budget de 6 ms), puis gardés tant que la cité ne change pas. Une livraison les invalide ; ils sont refaits
  au prochain passage sur le plan. Tant qu’ils ne sont pas prêts, la distance moyenne les remplace.
- **Rejet hors champ** : chaque boîte est projetée sur les trois axes de la caméra orthographique. Le calcul
  garde une marge de 1,5 unité : un glissement plus court ne le refait pas.
- **Ombres aux bords d’écran** : une pièce qui porte une ombre reste affichée jusqu’à 3 unités hors du
  cadre **du côté du soleil**, d’où son ombre peut entrer à l’écran (voir `captures/ombres-bord-ecran.png`).
  Le test le vérifie des deux côtés.
- **Végétation** : les bois restent groupés par secteurs de 32 unités (un MultiMesh par essence) ; ils sont
  rejetés par secteur et perdent leurs ombres dès la distance moyenne.
- **Habitants, métiers, cultures** : ils gardent leur propre rejet (lot 5) et ne sont pas indexés.
- Pendant un passage d’âge, tout reste complet et affiché (la caméra recule), puis le rejet reprend.

### 2. Pics à la livraison et au passage d’âge (`scripts/city_stage.gd`, `scripts/city_kit.gd`)

Le profil du banc montrait des images de 40 à 100 ms à l’ouverture d’un anneau, et une de 220 ms :
chaque case de décor du nouvel âge se construisait d’un bloc, et le réseau se cuisait en une étape.

- Une case de décor se construit **pièce par pièce** (dessin, puis versement dans la cuisson), hors de l’arbre,
  puis s’émet en une étape. Le passage d’âge enchaîne ces étapes sous le budget de l’image.
- L’**onde** du passage d’âge attend les cases encore en préparation : la caméra marque une pause plutôt que de
  construire une case dans l’image.
- La cuisson du réseau par secteurs est découpée en lots de 16 pièces, puis un secteur émis par étape.
  Le modèle de l’Académie se prépare en trois étapes.
- Le choix des pièces du nouvel âge se fait à l’image suivant la synchronisation, et l’ambiance (passants,
  métiers) se reconfigure après les préparations.
- La cuisson lit la **forme canonique** des boîtes et des cylindres (boîte unité, cylindre de même proportion)
  au lieu de générer chaque primitive et de l’envoyer au GPU pour rien, et les cases se dessinent hors de
  l’arbre : environ −20 % sur le dessin et la cuisson des quartiers (mesuré avec le profil du banc).
- La livraison d’un chantier reste synchrone : elle ne reconstruit que l’emprise du lot (≈ 12 ms sur PC, une
  image) et les tests de la recette lot 3 l’attendent ainsi.

### 3. Retour à la capitale (`scripts/interface_shell.gd`, `scripts/screens/city_screen.gd`)

La recette a mis au jour un gel : chaque retour sur la Cité reconstruisait toute la ville (1,24 s headless au
niveau V, ≈ 2 s fenêtré). La scène est désormais **mise de côté, cachée**, quand un autre écran s’ouvre
(aucun rendu, aucune saisie), puis remise en place et accordée à la partie au retour (14 ms). Une livraison ou
un nouveau rang survenus entre-temps se posent sans passage d’âge, comme avant.

### 4. Banc de mesure intégré (`scripts/city_bench.gd`)

Le banc pose sa propre cité de démonstration au rang V : il ne lit ni ne modifie la partie. Il enchaîne cinq
scénarios de 4 s après une chauffe de 0,8 s : **vue fixe au niveau V** (16 unités, ombres actives),
**glissement continu**, **pincement** (de la rue jusqu’au plan et retour), **ouverture d’un anneau** (IV → V)
et **livraison d’un chantier**. Les gestes passent par la même entrée que les doigts du joueur.

Pour chaque scénario : moyenne, P50, P95, pire image, temps CPU et GPU de rendu, appels de rendu réels et
estimés, mémoire statique et vidéo, pic de reconstruction et étapes de construction des images lentes.
Aussi : durée de construction de la cité V et profil par étape. Le relevé est écrit dans `user://perf/`
(`banc-<date>.json` et `.txt`) et affiché à l’écran.

### 5. Budgets et plafonds

- Cible : 60 i/s et P95 ≤ 16,7 ms en navigation au niveau V. Sur PC : P95 de 2,4 à 4,0 ms en navigation,
  13,9 ms pendant l’ouverture d’un anneau.
- **Plafond des appels de rendu** au niveau V, mesuré puis majoré de 15 % :
  - test `tests/ui_city_test.gd` (headless, appels estimés) : parvis 634, rue 763, distance moyenne 528, plan 302 ;
  - banc PC fenêtré (appels réels de la vue fixe) : 632 (`tools/city_bench.gd -- --plafond=632`) ;
  - banc PC headless (appels estimés de la vue fixe) : 763. Sans pilote graphique, le viewport 3D n’a pas la
    taille portrait : le cadrage diffère, d’où une estimation plus haute.
- Atlas d’ombres et voile : le banc PC ne montre aucun dépassement GPU (0,5 à 0,8 ms par image). L’atlas garde
  le réglage par défaut de Godot (4 096 px sur PC, 2 048 px sur mobile) ; ses passes ont baissé avec les ombres
  du décor coupées à distance moyenne et le rejet des pièces hors champ. Le voile reste un seul aplat plein
  écran et disparaît au niveau V. Si l’iPhone dépasse le budget, ce sont les deux premiers réglages à revoir.

### 6. Qualification (`tests/ui_city_test.gd`, `_verify_lot6`)

Rejoué à chaque `[verify]` :

- distances de détail, variantes réduites plus légères, hystérésis, plan assemblé, quatre repères de
  quartier, rejet hors champ, ombres aux deux bords d’écran, marge de rejet, plafonds des appels de rendu,
  lots du plan refaits hors de l’image après une livraison ;
- **parcours complet, deux fois** (animations, puis « Réduire les animations ») : fondation, chaque seuil de
  niveau II à V joué image par image (passage d’âge et préparations terminés, sites lisibles, rejet
  réappliqué), les **quinze identifiants** de sites (modèle, repère, état, fiche), un toucher sur chaque lot de
  la **dernière rangée** (Hauts-du-Val, Plateau des Tours) qui ouvre la bonne fiche, **chantier puis
  livraison** aux Tours, **retour à la capitale** (même scène, même cadrage) ;
- avec « Réduire les animations » : promeneurs et fumée au repos à chaque niveau, et le moteur se repose
  quand la cité est immobile ;
- le banc : quatre touchers ne lancent rien, le cinquième lance le banc ; relevé complet écrit dans
  `user://perf/` et affiché avec son bouton de fermeture.

`tests/city_lot6_capture.gd` rejoue la même recette en mode graphique et range les captures.

## Résultats du banc PC

Windows 11, Core i9-9900K, RTX 2080, Godot 4.7.1, GL Compatibility, 430 × 932, synchronisation verticale coupée.
Les deux colonnes utilisent le même banc ; « avant » est la révision `9db1456` (lots 1 à 5 fusionnés).
Relevés complets : `avant/banc-pc.txt` et `apres/banc-pc.txt` (et leurs `.json`).

| Scénario | Moyenne | P95 | Pire image | Appels de rendu |
|---|---:|---:|---:|---:|
| Vue fixe au niveau V | 1,99 → 1,99 ms | 2,35 → 2,36 ms | 4,24 → 5,12 ms | 605 → 549 |
| Glissement continu | 2,63 → 2,63 ms | 2,93 → 3,08 ms | 13,20 → 12,51 ms | 594 → 541 |
| Pincement (rue ↔ plan) | 2,96 → 3,33 ms | 3,37 → 4,04 ms | 12,87 → 26,70 ms | 606 → 346 |
| Ouverture d’un anneau | 3,51 → 3,69 ms | 2,94 → 13,86 ms | **222,84 → 31,52 ms** | 615 → 598 |
| Livraison d’un chantier | 2,00 → 2,06 ms | 2,38 → 2,45 ms | 14,58 → 18,37 ms | 606 → 550 |

- **Anneau** : le travail est désormais étalé sur ≈ 1 s d’images de 6 à 14 ms au lieu de cinq images de 40 à
  220 ms ; d’où un P95 plus haut, mais sous 16,7 ms. Pendant le passage, tout le décor reste affiché.
- **Pincement** : la pire image (26,7 ms) est la première arrivée sur le plan, quand les lots se préparent ;
  les passages suivants les réutilisent.
- **Livraison** : la synchronisation (≈ 12 ms) est inchangée ; la pire image gagne ≈ 4 ms, sans doute la
  réindexation de la visibilité à l’image suivante (non mesurée à part).
- **Premier affichage de la cité V** (au lancement) : 2 172 → 2 006 ms. Profil après : relief et bois
  187 ms, sites 131 ms, quartiers 1 621 ms (dessin 521 ms, cuisson 563 ms, reste : choix des pièces et
  réseau), palette et ambiance 51 ms ; la première image suit en 1,1 ms.
- **Mémoire vidéo** : +14 Mio pour les variantes réduites, +16 Mio quand les lots du plan existent.
  La mémoire statique ne bouge pas (60,7 → 60,9 Mio).

## Lancer le banc

Sur le PC de vérification, lance le banc avec Godot 4.7.2 standard. Le mode fenêtré mesure les appels de rendu et le temps GPU.

```powershell
& 'C:\Users\gilge\AppData\Local\Temp\Pandagart-Godot\Godot_v4.7.2-stable_win64_console.exe' --path . --audio-driver Dummy --script res://tools/city_bench.gd -- --plafond=632
& 'C:\Users\gilge\AppData\Local\Temp\Pandagart-Godot\Godot_v4.7.2-stable_win64_console.exe' --headless --path . --audio-driver Dummy --script res://tools/city_bench.gd -- --plafond=763
```

Options : `--captures=<dossier>` (une capture par scénario, plus le plan au plus loin du pincement),
`--vsync` (garde la synchronisation verticale), `--rapide` (scénarios dix fois plus courts). Le relevé
s’affiche dans la console et s’écrit dans `%APPDATA%\Godot\app_userdata\Pandagart Akademy\perf\`.

**Sur iPhone** (voir aussi `docs/ios.md`, section 6) :

1. Installe la version à mesurer et laisse l’app tourner une minute.
2. Bouton **⚙** → **Réglages** → **À propos** : touche cinq fois de suite la ligne **Version …** (en moins de 4 s).
3. Pose l’iPhone ≈ 25 s : le banc tourne seul au-dessus de la partie, qu’il ne touche pas.
4. Le relevé s’affiche : capture d’écran, puis **Fermer le banc**.
5. Les fichiers `banc-<date>.json` et `.txt` sont dans `Documents/perf/` de l’app : Xcode → **Window →
   Devices and Simulators** → l’iPhone → Pandagart Akademy → **Download Container…**. L’accès par l’app
   Fichiers n’est pas ouvert : il exposerait aussi `connexion-vallee.cfg`, qui contient le code de la cité.

## Captures

| Fichier | Ce qu’on y voit |
|---|---|
| `avant/banc-*.png`, `apres/banc-*.png` | Fin de chaque scénario du banc, avant et après (même caméra) ; `banc-3-pincement-plan.png` : le plan au plus loin du pincement |
| `captures/distance-rue.png` | Rue (14 unités) : modèles complets, ombres de tout le décor |
| `captures/distance-moyenne.png` | Distance moyenne (21 unités) : variantes réduites, seuls les bâtiments jouables portent une ombre |
| `captures/plan-lots-assembles.png` | Plan complet avec les lots assemblés et les quatre repères de quartier |
| `captures/ombres-bord-ecran.png` | Bords d’écran : les ombres des pièces hors cadre côté soleil entrent bien à l’écran |
| `captures/mouvement-reduit-livraison.png` | « Réduire les animations » : le bâtiment livré aux Tours, rue au repos |

Pour refaire les captures de la recette avec Godot 4.7.2 standard, lance la commande suivante.

```powershell
& 'C:\Users\gilge\AppData\Local\Temp\Pandagart-Godot\Godot_v4.7.2-stable_win64_console.exe' --audio-driver Dummy --path . --resolution 430x932 --script res://tests/city_lot6_capture.gd -- docs/ville-v2/lot-6/captures
```

## Limites et suite

- **Aucune mesure sur iPhone dans ce lot** : pas d’appareil ici. Le PC est limité par le processeur, pas par
  le GPU ; les appels de rendu et les pics de reconstruction sont les chiffres les plus transposables. La
  mesure sur les iPhone de Kévin et de sa femme reste le critère de sortie.
- Le premier affichage de la cité V reste ≈ 2 s sur PC. Piste suivante si l’iPhone le confirme : garder sur
  disque les quartiers cuits par rang et par tracé ouvert.
- L’estimation des appels de rendu ignore les couches mobiles et la passe du voile ; elle sert de garde-fou
  dans les tests sans pilote graphique, le banc fenêtré donnant le chiffre réel.
