# Rendu claquant, passe 2 · captures de contrôle

Captures 430 × 932 (GL Compatibility, Godot 4.7.1, Windows, RTX 2080, pilote audio Dummy, `--fixed-fps 30`)
prises sur la base intégrée (main `d5724aa` + `reference/rendu-passe2`), avec les pilotes de la passe :

| Pilote | Captures | Contrôles (tous passés) |
|---|---|---|
| `tests/title_portal_capture.gd` | `titre-invitation`, `titre-portail`, `titre-sceau` | Le lecteur ferme l’invitation à son rythme, les vantaux de vitrail s’écartent sur la vraie cité sous le sceau de la lanterne, le même flux musical continue, mouvement réduit : pose finale directe |
| `tests/nuits_fete_capture.gd … apres` | `lucioles`, `constellations`, `fete-age`, `feux-magiques`, `aurore` | Lucioles l’été, parvis pavoisé, gerbes, aurore et carillon (bus Effets) au passage d’âge confirmé, même rang non rejoué, aurore au retour le même soir et éteinte le lendemain, fondation neuve, lucioles arrêtées en mouvement réduit et en économie d’énergie |
| `tests/rendu2_habitants_capture.gd … apres` | `eleves-chat`, `metier-chien`, `marchand`, `parapluies`, `bonnets` | Tenues de métier, élèves, compagnons, bulle du marchand, parapluies sous l’averse, bonnets l’hiver, Météo coupée |
| `tests/gestion_capture.gd` | `gestion-*` | Gravures et reliures du Marché, des Expéditions et de la Chronique, chariot du contrat (4 bois → 16 écus à 28 s), réserve (bois 104 → 182 en une heure à +78), case instable, fiches, bilan d’absence, Réglages |

```sh
Godot --path . --audio-driver Dummy --rendering-method gl_compatibility --resolution 430x932 --fixed-fps 30 \
  --script res://tests/<pilote>.gd -- <dossier des PNG> <dossier des trames> [apres]
```

Lancer les pilotes avec un dossier utilisateur temporaire (voir plus bas, `override.cfg`) : ils écrivent des
préférences de présentation. Sur Godot 4.7.1, trois pilotes (nuits, habitants, gestion) se terminent par une
erreur de segmentation **après** leur « OK » ; elle se produit aussi sans la chauffe de la fête et ne touche
aucune suite de `[verify]`.

## Premier passage d’âge : pire image avant et après la chauffe

Le fil avait mesuré une image de **1 675 ms** au premier passage d’âge (banc du prototype). Cause : sur un
cache de shaders vide, la première image de la fête compile les programmes des guirlandes, des gerbes et des
lucioles ; puis la caméra de fête, en perspective sur le décor entier, en compile d’autres (toits lointains,
relief, ciel). La cité fait désormais une **répétition** au chargement (`scripts/city_festival.gd`,
« Répétition de la fête ») : deux images d’un viewport hors écran qui partage son monde, accessoires sur une
couche que la caméra de la cité ignore, décor entier affiché une seule image. Rien n’apparaît à l’écran.

Mesures « à froid » : cache de Godot vide (dossier utilisateur neuf) **et** cache du pilote NVIDIA
contourné (un réglage `rendering/limits/opengl/max_lights_per_object` différent à chaque essai change le
source GLSL). « À chaud » : même essai relancé.

| Mesure | Avant (sans chauffe) | Après |
|---|---:|---:|
| Banc, ouverture d’anneau IV → V un soir d’été, **premier passage à froid** | **1 272,9 ms** | **47,8 ms** |
| Banc, même scénario à chaud (second passage) | 53,1 ms | 48,1 ms |
| Cité IV jamais vue au rang V (`tools/premier_passage.gd`), à froid | 2 760 à 2 951 ms | 63,6 à 64,0 ms |
| Même outil, à chaud | 60,5 ms | 61,9 ms |
| Banc, glissement continu à froid (effet de bord) | 1 092,6 ms | 231,2 ms |
| Banc, vue fixe au niveau V : appels réels (estimés) | 552 (536) | 552 (536), plafond 632 |

Le coût de compilation passe au chargement, une fois par installation (le cache de shaders de Godot est
conservé dans `user://shader_cache`) : une image de 4,0 s à froid juste après la première image de la cité
(elle-même de 14 s à froid sur ce PC), 55 ms à chaud. Le pincement vers le plan garde son accroc à froid
(1,9 s, lots du plan) : il existait avant cette passe et ne dépend pas de la fête.

```sh
# override.cfg temporaire à la racine (ne pas le committer) :
#   [application]
#   config/use_custom_user_dir=true
#   config/custom_user_dir_name="pandagart-banc-<essai>"
#   [rendering]
#   limits/opengl/max_lights_per_object=<nombre différent à chaque essai>
Godot --path . --audio-driver Dummy --rendering-method gl_compatibility --resolution 430x932 \
  --script res://tools/city_bench.gd -- --plafond=632 [--sans-chauffe]
Godot --path . --audio-driver Dummy --rendering-method gl_compatibility --resolution 430x932 \
  --script res://tools/premier_passage.gd -- [--sans-chauffe] [--sans-fete] [--plafond=<ms>]
```

Reste à faire sur iPhone 13 : premier passage d’âge à froid (installation neuve) puis après dix minutes de
jeu, avec le banc intégré (Réglages, cinq touchers sur la version), écoute du carillon dans les haut-parleurs.
