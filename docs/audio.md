# Son de Pandagart Akademy

Dans **Chronique → Son**, les deux curseurs règlent la musique et les effets. L’ambiance suit le curseur des effets avec un gain de 55 %. **Tout couper** garde les positions des curseurs. Les préférences sont locales à l’appareil, dans `user://son.cfg`, et sont communes au solo et à la vallée.

## Musiques

Les sept thèmes sont écrits sur huit mesures. La colonne Durée donne la longueur d’un tour, ou celle de la cadence finale.

| Fichier dans `assets/audio/musique/` | Durée | Scène et instrumentation |
| --- | ---: | --- |
| `cite.wav` | 17,14 s | Sur la place de la cité, le célesta suspend une valse au-dessus des arpèges de harpe et des cordes chaudes. |
| `carte.wav` | 18,82 s | Un bois lance une phrase de marche, ponctuée de cordes et d’une cloche aux tournants de la route. |
| `academie.wav` | 20,00 s | Une boîte à musique fait sonner les secondes contre un chœur tenu, comme dans une galerie après les cours. |
| `recherche.wav` | 18,00 s | Une harpe égrène quatre notes inégalement espacées par mesure, tandis que les cordes font glisser l’harmonie. |
| `vallee.wav` | 16,36 s | Un bois et un célesta se répondent de mesure en mesure, sur un même balancement à trois temps. |
| `bataille.wav` | 16,27 s | Les cordes syncopées arrivent à contretemps d’une harpe obstinée et de frappes de peau brèves. |
| `siege.wav` | 23,13 s | Un tambour grave espace ses coups sous une ligne de bois tendue et un chœur dans le registre médian. |
| `victoire.wav` | 4,40 s | Le célesta s’élève par bonds puis rejoint les cordes sur un accord de ré majeur. |
| `defaite.wav` | 4,80 s | Le bois descend sur des cordes retenues et se pose sur un si mineur. |

La carte et la préparation d’expédition partagent le thème de voyage. La fiche de la vallée et la préparation d’une caravane partagent le duo. La forge conserve le thème de l’académie et ajoute le feu. Un verdict de bataille ou de siège joue sa cadence une fois, puis laisse revenir le thème de voyage.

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

À la notification iOS de mise en arrière-plan, le gestionnaire coupe les bus, suspend les pistes et arrête les effets ponctuels. Au retour, il reprend les pistes à leur position avec une remontée de 220 ms, en respectant les préférences enregistrées.

## Régénérer et vérifier

Depuis la racine du projet, avec Node.js 18 ou ultérieur et la version de Godot du projet, exécuter les commandes suivantes.

```sh
node tools/generate_audio.mjs
godot --headless --path . --editor --import
godot --headless --audio-driver Dummy --path . --script res://tests/audio_test.gd
```

Le générateur contient les partitions, les oscillateurs, les enveloppes d’attaque et de relâchement, les bruits filtrés et la réverbération à réflexions multiples. Toutes les sources sont synthétisées en mono à 22 050 Hz. La graine fixe permet de reproduire les fichiers. Les fins de notes et les réflexions qui débordent d’une boucle sont reportées au début. Le bloc `smpl` du WAV indique la boucle complète à l’importeur.

| Sources livrées | Fichiers | Octets |
| --- | ---: | ---: |
| Musique | 9 | 6 127 850 |
| Ambiance | 4 | 1 720 348 |
| Effets | 15 | 852 850 |
| **Total WAV PCM 16 bits** | **28** | **8 701 048 (8,30 Mio)** |

Les 28 ressources audio importées en Quite OK Audio (QOA) avec Godot 4.7.2 occupent **1 771 796 octets (1,69 Mio)** avant l’empaquetage de l’application. Les sources WAV restent dans le dépôt pour faciliter l’écoute et la régénération.
