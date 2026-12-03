# Plugin iOS « PandagartEnergie » (économie d’énergie et réduction des animations)

Ville v2 · lot 5. La cité met son ambiance au repos (passants, métiers, champs et serres) quand le mode
économie d’énergie d’iOS est actif, et réduit ses animations quand iOS le demande.

**Sans en-tête Godot.** `pandagart_energie.mm` n’inclut que Foundation et UIKit. Il écrit
`Documents/appareil-ios.json` (`user://appareil-ios.json` côté jeu) :

```json
{"economie_energie": false, "reduire_animations": false}
```

au lancement, au retour au premier plan et à chaque changement signalé par iOS
(`NSProcessInfoPowerStateDidChangeNotification`, `UIAccessibilityReduceMotionStatusDidChangeNotification`).
`scripts/ui_motion.gd` le relit au plus une fois par seconde : `power_saving()` lit `economie_energie`, et
`system_preference()` lit `reduire_animations` quand Godot renvoie -1 (préférence inconnue sur iOS). Sans
fichier, le mode est réputé désactivé et la préférence reste inconnue : le jeu anime normalement.

L’ancienne version (singleton `GDCLASS` qui incluait `core/config/engine.h`) n’avait jamais pu être compilée
sur le Mac, faute des en-têtes du moteur. Elle est remplacée par ce fichier.

## Construire et activer

Rien à faire à la main : `tools/macos/deployer.sh` compile le plugin (`tools/macos/plugins-ios.sh`) et
l’active dans la copie d’export. Vérification sur le Mac : `bash tools/macos/plugins-ios.sh --verifier`
(voir `docs/ios.md`, section 8).

## Contrôle

Active **Réglages → Batterie → Mode économie d’énergie** sur l’iPhone, ouvre la cité : les passants
disparaissent, la fumée et les étincelles s’arrêtent, la roue et les ailes se figent ; bâtiments et
enseignes restent en place, la navigation et la sélection restent disponibles. Désactive le mode : la rue
repart dans la seconde.

Avec **Réglages → Accessibilité → Mouvement → Réduire les animations**, la ligne « Animations : … » en bas des
Réglages de la Chronique affiche « réduites (système) » et la préférence `1`.

Sans plugin, l’économie se simule au lancement avec `-- --eco-ville`.

## Réduire les animations (préférence du système)

Le singleton expose aussi `is_reduce_motion_enabled()` (`UIAccessibilityIsReduceMotionEnabled()`, d’où
`UIKit.framework` dans le `.gdip`). Le pilote iOS de Godot 4.7 renvoie -1 (préférence inconnue) à
`DisplayServer.accessibility_should_reduce_animation()` : sans plugin, le jeu anime donc normalement ;
avec le plugin, **Réglages → Accessibilité → Mouvement → Réduire les animations** met la cité au repos.
L’état lu s’affiche dans la section Affichage des Réglages, bouton ⚙ (« Animations : … ») et dans le relevé du banc.
