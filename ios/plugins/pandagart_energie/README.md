# Plugin iOS « PandagartEnergie » (mode économie d’énergie)

Ville v2 · lot 5. Le jeu met l’ambiance de la cité au repos (passants, métiers, champs et serres) quand
le mode économie d’énergie d’iOS est actif. Côté GDScript, `scripts/ui_motion.gd` (`power_saving()`)
interroge le singleton `PandagartEnergie` s’il existe ; sans lui, le mode est réputé désactivé et rien
d’autre ne change.

**État : sources seulement.** Le plugin n’est pas compilé et n’est pas activé dans le préréglage
d’export iOS (`export_presets.cfg`). Il n’a pas été essayé sur un iPhone.

## Construire et activer (sur le Mac mini)

1. Récupère les sources de Godot à la version des modèles d’export (`4.7.2-stable`) et génère les en-têtes
   (`scons platform=ios target=template_release`), comme pour tout plugin iOS de Godot 4.
2. Compile `pandagart_energie.mm` en bibliothèque statique pour `arm64` (appareil) et `arm64`/`x86_64`
   (simulateur), puis assemble `pandagart_energie.xcframework` avec `xcodebuild -create-xcframework`.
3. Place `pandagart_energie.xcframework` dans ce dossier, à côté de `pandagart_energie.gdip`.
4. Dans **Projet → Exporter → iOS → Options**, coche le plugin **PandagartEnergie** (ligne
   `plugins/PandagartEnergie=true` du préréglage), puis réexporte le projet Xcode.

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
