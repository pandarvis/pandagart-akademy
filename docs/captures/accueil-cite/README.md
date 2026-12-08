# La cité à l’écran d’accueil

Captures de Godot en fenêtre de 400 × 868 pixels, avec le rendu GL Compatibility.

| Situation | Avant | Après |
| --- | --- | --- |
| Eresh, 13 h en juin | [Jour](avant/jour.png) | [Jour](apres/jour.png) |
| Eresh, 22 h en décembre, sous la neige | [Nuit](avant/nuit.png) | [Nuit](apres/nuit.png) |
| iPhone sans liaison | [Sans cité](avant/sans-cite.png) | [Cité de démonstration](apres/sans-cite.png) |

L’ancien fond fixe est identique de jour et de nuit. Les deux vues d’Eresh utilisent la même cité de test d’âge IV, reçue par le titre comme un instantané de la vallée. Dans le jeu, l’heure et la météo suivent le calendrier local.

Pour refaire les captures après le changement, lancer Godot avec ces arguments depuis le projet.

```text
--audio-driver Dummy --path . --resolution 400x868 --script res://tests/accueil_cite_capture.gd -- docs/captures/accueil-cite/apres
```
