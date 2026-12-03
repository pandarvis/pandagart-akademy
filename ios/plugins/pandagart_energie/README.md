# Plugin iOS « PandagartEnergie » (mode économie d’énergie)

Ville v2 · lot 5. Le jeu met l’ambiance de la cité au repos (passants, métiers, champs et serres) quand
le mode économie d’énergie d’iOS est actif. Côté GDScript, `scripts/ui_motion.gd` (`power_saving()`)
interroge le singleton `PandagartEnergie` s’il existe ; sans lui, le mode est réputé désactivé et rien
d’autre ne change.

Le dépôt livre les sources du pont UIKit et un descripteur modèle. Le déploiement Mac installe le
plugin dans sa copie d’export lorsque les bibliothèques de développement et de production sont prêtes.

## Construire et activer (sur le Mac mini)

Depuis la racine du jeu, avec Xcode, les SDK iPhoneOS et iPhoneSimulator, Python 3, SCons et les
sources du moteur au tag `4.7.2-stable`, lance la commande suivante.

```sh
python3 ios/plugins/pandagart_energie/prepare.py build /chemin/vers/godot-4.7.2-stable
```

Le script fait générer par SCons les en-têtes et les options de compilation de chaque cible, puis
construit deux XCFrameworks arm64 (iPhone et simulateur Apple Silicon) dans
`build/pandagart-ios-plugins/`. `tools/macos/deployer.sh` copie ces deux produits et leur descripteur
dans son projet temporaire, puis active `plugins/PandagartEnergie=true` dans le préréglage iOS local.
Pour l’export manuel d’une copie du projet, lance
`python3 ios/plugins/pandagart_energie/prepare.py install /chemin/vers/copie-du-jeu`.

## Photo

`share_photo(png)` reçoit les octets de la prise de vue Godot et remet l’URL du PNG à
`UIActivityViewController`. UIKit propose les destinations installées, dont l’enregistrement dans
Fichiers. La fermeture du partage, y compris par Annuler, libère le fichier temporaire.
Le jeu ne demande aucun accès en lecture à la photothèque et conserve les sauvegardes dans le bac
à sable. Le parcours et les contrôles sur appareil figurent dans [la fiche photo](../../../rendu/waouh/PHOTO.md).

## Contrôle

Active **Réglages → Batterie → Mode économie d’énergie** sur l’iPhone, ouvre la cité : les passants
disparaissent, la fumée et les étincelles s’arrêtent, la roue et les ailes se figent ; bâtiments et
enseignes restent en place, la navigation et la sélection restent disponibles. Désactive le mode : la rue
repart à l’image suivante.

Sans plugin, l’économie se simule au lancement avec `-- --eco-ville`.

## Réduire les animations (préférence du système)

Le singleton expose aussi `is_reduce_motion_enabled()` (`UIAccessibilityIsReduceMotionEnabled()`, d’où
`UIKit.framework` dans le `.gdip`). Le pilote iOS de Godot 4.7 renvoie -1 (préférence inconnue) à
`DisplayServer.accessibility_should_reduce_animation()` : sans plugin, le jeu anime donc normalement ;
avec le plugin, **Réglages → Accessibilité → Mouvement → Réduire les animations** met la cité au repos.
L’état lu s’affiche dans la section Affichage des Réglages, bouton ⚙ (« Animations : … ») et dans le relevé du banc.
