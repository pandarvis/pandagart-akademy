# Son de Pandagart Akademy

Dans **Chronique → Son**, les deux curseurs règlent la musique et les effets. L’ambiance suit le curseur des effets avec un gain de 55 %. **Tout couper** garde les positions des curseurs. Les préférences sont locales à l’appareil, dans `user://son.cfg`, et sont communes au solo et à la vallée.

## Musiques

Les **Musiques du crépuscule** sont sept compositions originales pour le jeu, livrées en OGG Vorbis stéréo à 44 100 Hz et mesurées à −20,5 LUFS-I avant les gains des bus.

| Écran | Titre et intention | Fichier | Durée d’un tour | Poids (Mo) |
| --- | --- | --- | ---: | ---: |
| Cité | **Quand s’allument les lanternes** — la harpe berce la place, puis flûte, alto et clavier feutré se relaient. | `cite.ogg` | 2 min 24 s | 2,043 |
| Académie et forge | **La galerie des heures bleues** — le célesta et l’alto se répondent à trois temps, avec une éclaircie de flûte. | `academie.ogg` | 2 min | 1,703 |
| Recherche | **En marge du grimoire** — de courtes figures de harpe et de clavier accompagnent la lecture. | `recherche.ogg` | 1 min | 0,854 |
| Carte et expédition | **Le sentier des bornes** — la harpe donne le pas et la flûte enjambe le temps fort. | `carte.ogg` | 1 min 04 s | 0,911 |
| Vallée et caravane | **Les prés sous la brume** — un appel de flûte descend vers les prés, où le célesta lui répond sur des cordes tenues. | `vallee.ogg` | 1 min 05,455 s | 0,931 |
| Bataille | **Les pas dans les fougères** — harpe et tambour se croisent à contretemps et laissent de la place aux frappes du jeu. | `bataille.ogg` | 53,333 s | 0,760 |
| Siège | **La veille aux remparts** — le tambour grave et les longues tenues d’alto rythment la veille. | `siege.ogg` | 1 min 20 s | 1,137 |

Godot lit chaque OGG de la trame zéro à la fin naturelle du flux (`loop=true`, `loop_offset=0`). Les fins de notes et la réverbération se prolongent au début du tour suivant. La forge ajoute le crépitement du feu. Un verdict de bataille ou de siège joue une fois `victoire.wav` (4,40 s) ou `defaite.wav` (4,80 s), puis le thème de la carte reprend.

## Ambiances et effets

Les quatre boucles de `assets/audio/ambiance/` sont `ville` (rumeur de la place et cloche lointaine), `vent` (souffle modulé sur la carte et au siège), `oiseaux` (appels espacés dans la vallée) et `feu` (braises et crépitements courts dans la forge).

| Événement | WAV dans `assets/audio/effets/` |
| --- | --- |
| Appui sur un bouton, ouverture et fermeture de fiche | `bouton`, `ouverture`, `fermeture` |
| Chantier accepté, puis bâtiment achevé | `chantier_lance`, `chantier_termine` |
| Réception d’un chargement ou d’un butin, arrivée d’un habitant | `ressources`, `habitant` |
| Recherche achevée, objet forgé | `recherche_terminee`, `forge` (marteau et étincelles) |
| Arrivée d’une caravane, marche d’une armée bot | `caravane`, `alerte` |
| Frappe, activation d’une capacité | `frappe`, `sort` |
| Résultat d’une expédition ou d’un siège | `victoire`, `defaite` (signaux courts du bus Effets) |

## Mixage et lecture

L’autoload `scripts/audio/audio_director.gd` distribue les lecteurs sur **Musique**, **Ambiance** et **Effets**, reliés au bus Master dans `assets/audio/bus_layout.tres`. Les thèmes et les ambiances entrent et sortent en 850 ms. Revenir sur une piste pendant son fondu réutilise le lecteur à sa position courante. Six voix d’effets à −6 dB permettent de superposer un clic et une action. Le serveur de vallée démarre sans lecteurs.

Le Master et le lecteur musical en fin de fondu sont à 0 dB. Les gains par défaut sont de 0,64 (−3,88 dB) pour **Musique**, 0,74 (−2,62 dB) pour **Effets** et 0,74 × 0,55 (−7,81 dB) pour **Ambiance**.

À la notification iOS de mise en arrière-plan, le gestionnaire coupe les bus, suspend les pistes et arrête les effets ponctuels. Au retour, il reprend les pistes à leur position avec une remontée de 220 ms, en respectant les préférences enregistrées.

## Régénérer et vérifier

Depuis la racine du projet, avec Node.js 18 ou ultérieur, générer les masters à partir des partitions de `tools/musique/partition.mjs`, puis les encoder et vérifier les raccords.

```sh
node tools/musique/compose.mjs
node tools/musique/encode.mjs
node tools/musique/verifier.mjs
```

Les fichiers générés se trouvent dans `.godot/audio-composition/`. Pour régénérer une sélection, passer les identifiants à `compose.mjs` et à `encode.mjs`. L’encodeur utilise FFmpeg avec libvorbis s’il est disponible, ou VLC 3, utilisé pour la livraison. Les exécutables peuvent être désignés par `FFMPEG` ou `VLC`. Le vérificateur utilise FFmpeg ou Playwright avec Chromium (`PLAYWRIGHT_PATH` et `CHROME_BIN` pour une installation locale).

Copier les OGG validés dans `assets/audio/musique/` en conservant leurs réglages d’import. Le script `node tools/generate_audio.mjs` régénère les deux cadences, les ambiances et les effets en WAV mono à 22 050 Hz. Réimporter puis lancer la suite audio.

```sh
godot --headless --path . --import
godot --headless --path . --script res://tests/audio_test.gd
```

| Audio dans le dépôt | Fichiers | Octets |
| --- | ---: | ---: |
| Thèmes OGG | 7 | 8 337 868 |
| Cadences WAV | 2 | 405 808 |
| Ambiances WAV | 4 | 1 720 348 |
| Effets WAV | 15 | 852 850 |
| **Total** | **28** | **11 316 874** |

Le profil **iOS** exporte toutes les ressources importées avec `all_resources` et exclut `tests/`, `tools/`, `docs/` et `build/`. Les thèmes sont empaquetés sous forme de flux Vorbis importés. La musique et les cadences occupent 8,74 Mo dans le dépôt, pour un budget de 15 Mo.
