# Routes commerciales · interface (430 × 932)

Captures produites par le scénario de recette de `tests/ui_map_test.gd` (`_verify_trade_routes`) :

```powershell
& 'C:\Users\gilge\AppData\Local\Temp\Pandagart-Godot\Godot_v4.7.2-stable_win64_console.exe' --audio-driver Dummy --path . --resolution 430x932 --script res://tests/commerce_capture.gd -- docs/captures/commerce
```

1. `1-fiche-du-marche` : marché bâti sur une case. Niveau, « Routes 0 / 2 » (Halles I + marché I), « Nouvelle route ».
2. `2-choisir-sur-la-carte` : tracé d’une route. Les marchés à portée sont cerclés d’or et la fiche propose les plus rentables par heure.
3. `3-route-vers-son-marche` : destination touchée sur la carte, chemin prévu en or. Gain estimé par heure, aller-retour, terres étrangères, risque et bande à attendre, escorte.
4. `4-route-cite-du-jeu-escorte` : vers Cendrecime, une case étrangère deux fois plus lente. Deux gardes affectés, avec le rappel qu’ils sont immobilisés.
5. `5-caravanes-sur-la-carte` : routes en sentier discret, caravanes en chemin. La caravane escortée porte son soldat et l’effectif.
6. `6-caravane-perdue` : caravane interceptée marquée sur sa route (« Reprise · 3 h »), fiche de la route.
7. `7-supprimer-la-route` : suppression en deux temps, après modification de l’escorte.
8. `8-marche-des-halles` : la même fiche des routes dans la cité.
9. `9-onglet-marche` : l’onglet Marché, avec la route et sa caravane perdue.
