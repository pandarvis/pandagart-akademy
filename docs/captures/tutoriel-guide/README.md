# Tutoriel guidé — captures à 400 × 868

Les images viennent du jeu en mode fenêtré. Les marges du haut et du bas simulent celles d’un iPhone en portrait.

| Écran | Avant | Après |
|---|---|---|
| Ouverture de la cité | [Le parvis](avant/00-00-ouverture.png) | [Les réserves](apres/guide-00-reserves.png), [la parcelle du camp](apres/guide-01-parcelle.png) |
| Camp de bûcherons | [Devis](avant/00-00-futaie-devis.png) | [Action de construction](apres/guide-02-construire.png) |
| Territoires | [Case des pillards](avant/04-55-pillards-case.png) | [Case en surbrillance](apres/guide-03-carte.png), [rattachement](apres/guide-04-rattacher.png) |

- En mode **Zoom**, la caméra cadre [le camp de jour](apres/guide-05-zoom.png), [le même camp sous la neige, de nuit](apres/guide-06-neige-nuit.png) et [la case sur la carte](apres/guide-07-carte-zoom.png).
- En jeu libre, l’appui long explique [le bois](apres/guide-08-appui-long-ressource.png) ou [le Camp de bûcherons](apres/guide-09-appui-long-batiment.png).

Pour refaire les captures du tutoriel avec Godot 4.7.2 en mode fenêtré, utilisez ces arguments.

~~~text
--audio-driver Dummy --path . --resolution 400x868 --script res://tests/tutorial_test.gd -- docs/captures/tutoriel-guide/apres --guide
~~~
