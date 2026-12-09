# Son de Pandagart Akademy

Dans l’écran **Réglages** (bouton ⚙ en haut à droite, sur tous les écrans principaux), section **Son**, l’interrupteur **Son du jeu** coupe d’un geste la musique et les bruitages : il met le bus **Master** en sourdine sans toucher aux volumes. Les curseurs **Musique** et **Bruitages** règlent ensuite deux bus indépendants. **Couper les bruitages** met le bus Effets en sourdine et conserve le volume choisi. L’interrupteur, les deux volumes et la coupure sont mémorisés dans `user://son.cfg` sur l’appareil, pour le solo et la vallée. Si l’ancienne option **Tout couper** était cochée, **Couper les bruitages** est cochée au premier chargement.

## Musique

Musique : Willow Lane Waltz — turning_pages (Pixabay)

Le morceau est fourni sous la licence Pixabay Content License. Le fichier `assets/audio/musique/theme.ogg` est un OGG Vorbis stéréo à 44,1 kHz de 2,12 Mo, normalisé à −20 LUFS avec des fondus. Godot recommence le morceau depuis le début du flux à chaque tour (`loop=true`, `loop_offset=0`).

L’autoload `scripts/audio/audio_director.gd` démarre un seul lecteur sur le bus **Musique** dès le lancement du jeu. Le lecteur garde sa position entre l’écran titre, la cité, la carte, les combats et leurs résultats. Les verdicts conservent leurs signaux courts sur le bus **Effets**. Le serveur de vallée démarre sans lecteurs.

### Thème privé

Sur le PC ou le Mac mini, dépose un fichier Ogg Vorbis nommé `theme.ogg` dans `assets/audio/musique-privee/`, puis lance l’éditeur Godot pour l’importer. Le jeu le joue en boucle. Si le fichier est absent, le jeu utilise le thème fourni.

Git ignore tout ce dossier, y compris les fichiers d’import. Le déploiement iOS copie la piste dans son projet temporaire et l’importe avant de l’inclure dans l’app. Garde le fichier et les exports qui le contiennent pour ton usage privé.

## Bruitages

| Événement | WAV dans `assets/audio/effets/` |
| --- | --- |
| Appui sur un bouton, ouverture et fermeture de fiche | `bouton`, `ouverture`, `fermeture` |
| Chantier accepté, puis bâtiment achevé | `chantier_lance`, `chantier_termine` |
| Réception d’un chargement ou d’un butin, arrivée d’un habitant | `ressources`, `habitant` |
| Recherche achevée, objet forgé | `recherche_terminee`, `forge` |
| Arrivée d’une caravane, marche d’une armée bot | `caravane`, `alerte` |
| Frappe, activation d’une capacité | `frappe`, `sort` |
| Résultat d’une expédition ou d’un siège | `victoire`, `defaite` (signaux courts du bus Effets) |
| Passage d’âge de la cité (fête du Bourg) | `carillon` |

Les 16 bruitages utilisent des timbres de bois, de cloche douce et de corde pincée feutrée, avec des attaques de 8 à 14 ms et un passe-bas à un pôle autour de 3,8 kHz. Les WAV visent −24 LUFS et une crête maximale de −12 dBFS avant mixage. `bouton`, `ouverture` et `fermeture` durent respectivement 64, 107 et 102 ms, et visent −30 LUFS avec une crête maximale de −18 dBFS. La mesure utilise la pondération K sur le fichier entier pour ces sons de moins de 3 s, sans ajouter de silence.

Le `carillon` du passage d’âge (rendu passe 2) dure 2,1 s : trois cloches douces (sol, si, ré) frappées par un battant feutré, attaque de 24 ms, partiels aigus allégés et saturation légère. Il suit le même bus, le même passe-bas, le même plafond de crête et les mêmes réglages d’import que les autres effets. Comme il résonne plus longtemps qu’eux, sa sonie est réglée sur sa fenêtre de 400 ms la plus forte (−24 LUFS, comme l’instant le plus fort des autres effets) : −26,6 LUFS sur le fichier entier, crête à −16,2 dBFS. `node tools/generate_audio.mjs --carillon` le régénère seul.

## Mixage et lecture

Les bus **Musique** et **Effets** sont reliés au bus Master dans `assets/audio/bus_layout.tres`. Le Master et le lecteur musical sont à 0 dB. Les gains par défaut sont de 0,64 (−3,88 dB) pour **Musique** et 0,60 (−4,44 dB) pour **Effets**. Six voix d’effets à −6 dB permettent de superposer un clic et une action. Deux lectures d’un même bruitage sont espacées d’au moins 80 ms. La hauteur varie aléatoirement de ±3 % à chaque lecture.

À la notification iOS de mise en arrière-plan, le gestionnaire coupe les bus actifs, suspend le morceau et arrête les effets ponctuels. Au retour, le morceau reprend à la même position avec une remontée du volume de 220 ms, selon les préférences enregistrées.

## Régénérer les bruitages et vérifier

Depuis la racine du projet, le générateur Node.js accepte `--effets` pour produire les WAV des bruitages en mono à 22 050 Hz.

```sh
node tools/generate_audio.mjs --effets
godot --headless --path . --import
godot --headless --path . --script res://tests/audio_test.gd
```

La suite audio vérifie le flux importé, le passage de la boucle, la continuité entre les écrans, les réglages et les bruitages.
