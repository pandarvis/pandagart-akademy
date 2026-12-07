# Plugin iOS « PandagartNotifications » (notifications locales)

Prévient le joueur quand un chantier, une formation, une recherche, une expédition ou une caravane se
termine, même quand le jeu est fermé. Compte Apple gratuit : pas de push APNs, uniquement des
`UNNotificationRequest` programmées sur l’iPhone.

**Sans en-tête Godot.** `pandagart_notifications.mm` n’inclut que Foundation, UIKit et UserNotifications.
L’export iOS de Godot appelle `pandagart_notifications_init()` et `pandagart_notifications_deinit()`
(fonctions C++, pas `extern "C"`), déclarées dans `pandagart_notifications.gdip`.

## Contrat avec le jeu

Le jeu (`scripts/notifications.gd`) écrit `user://notifications.json`, soit `Documents/notifications.json` sur iOS :

```json
{
	"format": 1,
	"ecrit_a": 1800000000,
	"actives": true,
	"demander_autorisation": true,
	"notifications": [
		{"id": "pandagart.chantier.futaie.2", "date": 1800003600,
		 "titre": "Le Camp de bûcherons passe au niveau 2", "texte": "L’amélioration est achevée. Lancez le prochain chantier depuis la cité."}
	]
}
```

- `date` : date absolue (secondes Unix). Le regroupement, les heures calmes (22 h – 8 h) et le plafond de 6
  sont déjà appliqués par le jeu ; le plugin en programme au plus 6 par sécurité.
- `actives` faux ou liste vide : le plugin retire les notifications de Pandagart et n’en programme aucune.
- `demander_autorisation` : posé au premier chantier de plus de 10 minutes.
- Une notification avec un lien Diplomatie indique la nation (`diplomacy.nation`) ou la case
  (`diplomacy.cell`). Quand le joueur la touche, le plugin écrit la cible dans
  `Documents/notification-action.json`. Le jeu lit ce fichier une fois la partie prête et ouvre la ligne.

## Comportement natif

- **Entrée en arrière-plan** (`UIApplicationDidEnterBackgroundNotification`) : après l’écriture du fichier par
  Godot, retire les requêtes `pandagart.*` en attente et programme celles du fichier, si iOS a autorisé les
  notifications.
- **Retour au premier plan** (`UIApplicationWillEnterForegroundNotification`, et le premier passage à l’état
  actif après un lancement à froid) : retire les notifications `pandagart.*` déjà affichées ou passées ; si le
  fichier demande l’autorisation et qu’iOS ne l’a jamais demandée, affiche la demande.

## Construire et vérifier

`tools/macos/deployer.sh` compile ce plugin (`tools/macos/plugins-ios.sh`) et l’active dans la copie d’export.
Si la compilation échoue, l’app est exportée sans notifications et le résumé le signale. Vérification sur le Mac :
`bash tools/macos/plugins-ios.sh --verifier` (voir `docs/ios.md`, section 8).
