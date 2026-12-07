# Ville v2 · Lot 5 — La rue vivante : habitants, métiers animés, champs et serres

Référence : lot 5 de `ville/TICKETS.md`, `ville/habitants.gd`, `ville/animations_metiers.gd`, `ville/cultures.gd`,
`ville/serres.gd` et `ville/prototype.gd`. Le code est porté dans `scripts/` ; le jeu ne dépend pas de `res://ville/`.
Aucune règle de jeu ne change : l’ambiance lit la partie, elle ne la modifie pas.

## Ce que voit le joueur

| GIF / capture | Ce qu’on y voit | À comparer avec |
|---|---|---|
| `rue-vivante.gif` (105 images, 15 i/s, 7 s) | Bourg III, traverse de la Futaie : la charrette de la scierie passe vers les fours et le marché, les ouvriers vont à la futaie, à la serre et à l’atelier, les élèves font le tour de la fontaine, la scie, la vapeur de l’alambic et les gouttes de la fontaine | `ville/maquettes/rue-vivante.gif` |
| `forge-en-activite.gif` (45 images) | Mur des Remparts (habit de forge) : le forgeron frappe le lopin rougi, les étincelles jaillissent à chaque coup | `ville/maquettes/forge-en-activite.png` |
| `quartier-cultures.gif` (90 images) | Cité V, les Cultures : un cycle complet de 48 s des huit champs en 6 s de film (pousse, maturité, récolte rang par rang, à rythmes décalés), vent, ailes du moulin, paysans qui binent, verrières | `ville/maquettes/quartier-cultures.gif` |
| `charrette-planche.png` | La charrette suivie de la scierie de l’Estacade vers les fours des Forges | — |
| `atelier-alambic.png`, `atelier-arret.png` | L’atelier qui produit (vapeur), puis le même atelier sans ouvrier : accessoires au repos, plus de vapeur | — |
| `scierie-roue.png` | La scierie : roue à aubes mobile (la roue cuite n’existe plus) et scie circulaire sur son chevalet | — |
| `forge-marteau.png`, `marche-auvent.png` | Forgeron à l’enclume ; marché et festons de son auvent | — |
| `chantier.png` | Chantier au Belvédère : ouvrier au marteau et palan qui lève les planches | — |
| `plan.png`, `grande-cite-plan.png` | Plan général de Bourg III et de la cité V : passants et métiers au repos | — |
| `cultures-verrieres.png` | Une verrière maraîchère : plantes, reflets, buée | — |
| `repos-scierie.png`, `economie-scierie.png` | « Réduire les animations », puis mode économie d’énergie : la rue au repos, la scierie reconnaissable, sa fiche ouverte au toucher | — |

### Habitants (`scripts/city_life.gd`)

- **Densité** : le nombre de passants suit `World.population` (`count_for_population` : 3 + ⌈1,9 √population⌉, plafonné à 30 pour l’iPhone). Aucune population, aucun passant.
- **Destinations** : les ouvriers vont aux ateliers où `World.worker_assignments()` les affecte, à proportion des ouvriers de chaque site (au moins un passant par site affecté). Ils partent d’une maison du décor voisine de leur atelier. Un site sans ouvrier, ou dont la production est arrêtée, ne reçoit personne ; une affectation restaurée ramène ses passants.
- **Marche** : un graphe tiré des axes des rues et places ouvertes (`city_layout.gd`), parcouru par A*. Chacun tient sa droite (sens de marche), change doucement de voie en chemin et revient au milieu de la chaussée à l’approche de la porte. Arrêt au seuil, demi-tour, retour.
- **Élèves** : jusqu’à trois (selon les mages formés) font le tour de la fontaine du parvis.
- **Charrette** : de la scierie (à défaut la futaie) au travail, par les fours des Forges (rang III), jusqu’au marché (à défaut le comptoir des caravanes), puis retour.

### Métiers animés selon la production effective (`scripts/city_trades_motion.gd`)

Chaque élément part de l’ancrage d’animation du modèle livré (lot 2 bis, nœud « Animation », méta `anim`) :

| Ancrage | Animation |
|---|---|
| `fumee` (maison, forge) | Volutes de fumée ; la forge a un panache plus haut et un forgeron (ancrage `AnimationEnclume`) : marteau, lopin rougi, étincelles |
| `vapeur` (atelier) | Vapeur de l’alambic |
| `roue` (scierie) | Roue à aubes mobile, et scie circulaire sur son chevalet (ancrage `AnimationScie`) |
| `treuil` (carrière) | Rangs II–IV : la poulie de la chèvre lève un bloc ; rang V : la roue de carrier tourne |
| `ailes` (grenier) | Éolienne de pompe, puis ailes du moulin (rang V) |
| `lunette`, `pages`, `hache` | Lunette qui balaie le ciel, page qui tourne, hache qui fend |
| `brume` (serre lunaire) | Reflets qui courent sur la nef et voile de buée |
| `fleurs` (jardin), `auvent` (marché) | Abeilles ; festons de l’auvent au vent |
| Fontaine du parvis | Quatre filets d’eau |
| Chantier en cours | Ouvrier au marteau et palan, retirés à la livraison |

- **Production effective** (`city_screen.gd`, `site_production()`) : un poste produit s’il a des ouvriers et si la guerre ne l’arrête pas ; un service bâti (mur, caserne, grenier, bibliothèque…) travaille dès sa livraison.
- **À l’arrêt** (sans ouvrier, production retirée) : les accessoires fixes restent au repos (roue, ailes, forgeron, chevalet), plus d’étincelles, de fumée, de vapeur ni de gouttes ; le lopin ne rougeoie plus.
- **Roue cuite désactivée** : la roue (comme les ailes, la lunette, la hache et la roue de carrier) est dessinée sous son ancrage ; la scène la cuit à part et la fait pivoter. Le reste du modèle est cuit d’un bloc, sans elle : aucune roue figée ne double la roue mobile.
- Les pièces ajoutées sont dessinées par quatre MultiMesh partagés (trois géométries opaques, une passe translucide pour les volutes).

### Champs et serres (`scripts/city_crops.gd`)

Dès le rang IV : les huit champs de `city_quarters.gd` reçoivent leurs plantations (blé, choux, tournesols, lavande) qui poussent, mûrissent et se récoltent rang par rang sur un cycle de 48 s, décalé d’un champ à l’autre ; vent dans les tiges ; deux paysans ; ailes du moulin (le moulin du décor garde sa tour et son moyeu). Les trois verrières maraîchères du nord portent des plantes mobiles, des reflets et de la buée ; le décor des quartiers réserve désormais leurs emprises (`Quarters.GREENHOUSES`). L’épouvantail reste celui du décor. La pousse est une animation de décor.

### Sobriété iPhone

L’ambiance tourne seulement si tout est réuni (`city_stage.gd`, `ambience_allowed()`) :

- application au premier plan (`NOTIFICATION_APPLICATION_PAUSED` / `RESUMED`) et rendu actif ;
- mouvement permis : préférence du système et « Réduire les animations » (`ui_motion.gd`, `has_movement()`) ;
- pas de mode économie d’énergie (`ui_motion.gd`, `power_saving()`) : singleton natif `PandagartEnergie` de l’export iOS s’il est présent, sinon `-- --eco-ville` au lancement ;
- scène affichée.

- **Plan général** (vue du plan, ou plus de 26 unités de large) : passants et métiers au repos ; seuls les champs, le moulin et les verrières avancent, à 6 mises à jour par seconde (le lot 5 de `ville/TICKETS.md` les garde sur le plan).
- **Hors champ** : un passant hors du cadre n’est ni posé ni dessiné ; un poste hors champ n’émet rien et ses pièces mobiles ne sont pas recalculées ; les Cultures hors champ ne sont pas mises à jour.
- **Arrière-plan, scène cachée** : aucune mise à jour, l’horloge d’ambiance s’arrête.
- **Repos du moteur** : une cité immobile dont l’ambiance est au repos (mouvement réduit, économie d’énergie, plan sans Cultures) ne réclame plus d’images ; `game.gd` laisse alors le moteur passer en basse consommation (`stage.wants_frames()`). Un toucher, un trajet de caméra ou le retour de l’ambiance le réveillent.
- **Toujours disponibles** : navigation, sélection et fiches. Bâtiments et enseignes restent en place au repos.
- Cadence : 24 échantillons par seconde dans la rue, 6 sur le plan.

## Fichiers

- `scripts/city_life.gd` (nouveau) : habitants, graphe de marche, charrette, élèves.
- `scripts/city_trades_motion.gd` (nouveau) : métiers animés, fontaine, chantiers.
- `scripts/city_crops.gd` (nouveau), `city_crops.gdshader`, `city_greenhouse_leaves.gdshader`, `city_greenhouse_glass.gdshader`, `city_mist.gdshader` : champs, moulin, paysans, verrières (shaders portés de `ville/`).
- `scripts/city_stage.gd` : horloge et cadence de l’ambiance, conditions de repos, relevé des ancrages (`_motion_entries()`), cuisson à part des pièces mobiles, `wants_frames()`. Les quatre anciens promeneurs du parvis sont remplacés par les habitants ; les cristaux ne tournent plus quand l’ambiance est au repos.
- `scripts/screens/city_screen.gd` : `sync_stage()` passe population, affectations et production effective (`site_production()`).
- `scripts/city_trades.gd` : ancrages `AnimationEnclume` et `AnimationScie`, roue de la scierie sous son ancrage, corde et bloc de la chèvre (rangs II–IV) laissés à l’animation, largeur de l’auvent et de la nef.
- `scripts/city_quarters.gd` : emprises réservées des trois verrières.
- `scripts/ui_motion.gd` : `power_saving()` et `set_power_saving_reader()`.
- `scripts/game.gd` : le moteur se repose quand la cité immobile n’a plus besoin d’images.
- `ios/plugins/pandagart_energie/` (nouveau) : sources du point d’entrée natif iOS (`NSProcessInfo.lowPowerModeEnabled`). **Non compilé, non activé dans le préréglage d’export, non essayé sur iPhone** (voir son README).

## Recette

Contrôles automatiques dans `tests/ui_city_test.gd` (`_verify_lot5`, joué par `[verify]`), partie « Bourg III » (Académie III, scierie, mur, marché, carrière, jardin, infirmerie, tous les postes pourvus) à 430 × 932. Le script `tests/city_lot5_capture.gd` les rejoue seul, prend les captures et les photogrammes des GIF :

```powershell
& 'C:\Users\gilge\AppData\Local\Temp\Pandagart-Godot\Godot_v4.7.2-stable_win64_console.exe' --audio-driver Dummy --path . --resolution 430x932 --script res://tests/city_lot5_capture.gd -- docs/ville-v2/lot-5
# puis, pour chaque séquence de docs/ville-v2/lot-5/images/ :
ffmpeg -framerate 15 -i images/rue-vivante/%03d.png -vf "split[a][b];[a]palettegen=max_colors=96:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" -loop 0 rue-vivante.gif
```

- **Densité** : autant de passants que `count_for_population(World.population)` ; 32 → 192 → 64 habitants : 14 → 30 → 19 passants ; aucune population, aucun passant.
- **Destinations** : chaque passant ouvrier va à un site qui a des ouvriers ; une charrette et des élèves ; tout itinéraire reste sur la chaussée et celui d’un ouvrier finit au seuil de son atelier ; au retour, l’ouvrier marche en sens inverse ; il s’arrête à la porte.
- **Suspendre puis reprendre l’alchimie** (ouvriers retirés puis rendus) : la vapeur s’arrête, plus personne ne va à l’atelier, le modèle reste dessiné ; à la reprise la vapeur et les ouvriers reviennent.
- **Scierie** : la roue est cuite à part sous son ancrage et tourne.
- **Forges** : le marteau frappe et les étincelles jaillissent.
- **Affectation retirée puis restaurée** (futaie) : les passants disparaissent puis reviennent.
- **Chantier** : ouvrier et palan pendant les travaux, retirés à la livraison.
- **Hors champ** : aucun passant posé hors du cadre ; une forge hors champ n’émet rien ; rien n’est posé loin de la rue.
- **Plan** : la rue s’arrête ; retour au parvis, elle reprend.
- **Arrière-plan** et **scène cachée** : aucune mise à jour, horloge arrêtée ; la rue reprend au premier plan.
- **« Réduire les animations »** puis **économie d’énergie** : rue au repos, roue au repos, modèles en place, moteur au repos, aucune mise à jour ; la fiche d’un site s’ouvre toujours.

## Mesures (PC, RTX 2080, Compatibility)

- Échantillon d’ambiance (trois couches) : environ 0,33 ms, 24 fois par seconde dans la rue.
- Synchronisation sans changement : 0,4 à 0,8 ms de plus par `synchronize()`.
- Reconfiguration des habitants (population ou affectations qui changent) : 8 à 30 ms selon le rang (graphe et A*), rare. À profiler sur iPhone au lot 6.

## Limites

- Le mode économie d’énergie n’est lu sur iPhone qu’une fois le plugin `PandagartEnergie` compilé et activé (sources fournies, voir plus haut). Sans lui, la préférence de mouvement, l’arrière-plan et le repos du moteur s’appliquent.
- Les fenêtres allumées des maisons selon la population et la cuisson des logements par seuil (`ville/logements.gd`) ne sont pas portées dans ce lot.
- Pas de vérification sur iPhone réel (lot 6).
