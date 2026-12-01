# Structure de l’interface

`scripts/game.gd` ouvre la partie, avance et sauvegarde le monde, reçoit les mises à jour de la vallée et choisit l’écran actif. `scripts/interface_shell.gd` construit le décor commun, le bandeau des ressources, la navigation et la fiche coulissante. Les écrans remplissent cette fiche ou montent une vue dédiée, comme la galerie des héros et la fiche de bourg.

## Ajouter un écran

Créez un script dans `scripts/screens/` qui hérite de `screen.gd`. Instanciez-le dans `game.gd` et ajoutez-le à la liste des composants initialisés par `setup(self)`. L’écran reçoit ainsi la scène comme contexte. Il peut lire `game_world` et `session`, qui suivent la partie active même après une connexion ou un retour au solo.

Implémentez `refresh()` et appelez-la depuis la branche de navigation concernée. Le corps de la fiche commune est disponible dans `context.shell.options`. Une fiche liée à une case ou un gisement reçoit son identifiant ou ses données en argument. Utilisez `context.navigate("cité")` pour changer d’onglet et `context.render(true)` pour actualiser la vue en conservant le défilement.

Les mises à jour en place, comme un compte à rebours, s’ajoutent à `context.live_updates`. La scène vide cette liste avant de reconstruire les fiches.

## Envoyer un ordre

Reliez le bouton à `context.submit_order.bind(["upgrade", "futaie"])`. La scène choisit le même chemin que le reste du jeu. Elle applique l’ordre au monde local en solo ou le transmet à la vallée en ligne, puis affiche le résultat. Les caravanes utilisent `caravan_screen.gd` pour conserver l’identifiant d’une demande si le joueur la réessaie.

## Tester un écran

Ajoutez le parcours à la suite `tests/ui_*_test.gd` qui couvre l’écran. Les suites héritent de `tests/support/ui_test.gd` et ouvrent la scène du jeu avec une sauvegarde de test. Utilisez les boutons et vérifiez le résultat dans l’interface ou dans l’état du monde. Les tests de démarrage, de navigation commune et de bilan d’absence sont dans `tests/game_test.gd`. Les commandes de test et de capture figurent dans la section [Vérifier du README](../README.md#vérifier).
