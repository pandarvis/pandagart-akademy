# Val des Brumes · Atlas d’influence

[Ouvrir la planche](carte-v2.png) · [Vue entière](carte/01-vallee.png) · [Approche](carte/approche.gif) · [Plongée sur une case](carte/plongee.gif) · [Rotation de la capitale](carte/rotation.gif) · [Marche](carte/marche.gif) · [Une journée](carte/heures.gif)

## Parcours dans le jeu

Ouvrir **Territoires**. L’atlas cadre la région de la capitale du siège actif. Le bouton d’échelle parcourt les trois vues. Le menu **Lieux** ramène à la capitale, ouvre le grimoire ou sélectionne une ville par son nom. Les trois filtres fonctionnent indépendamment et restent en mémoire quand on change d’onglet.

Toucher une miniature ouvre sa fiche. **Voir la case** passe du registre de la cité à son sol. Sur une parcelle, le diorama domine les commandes de propriété, de construction ou de gisement. Faire glisser horizontalement la maquette pour la tourner. **Retour** restitue le cadrage et le focus d’entrée. L’option **Réduire les animations** conserve la lecture, les boutons et les ordres.

## Géographie et propriétaires

Le parent du commit contient le lot 5, `9023d963edb4aee7926e4961e7f24b1506409caf`. La scène lit le profil de l’atlas reçu ou chargé. Les sauvegardes historiques gardent leurs lieux. La recette photographiée emploie la nouvelle vallée et deux sièges nommés Aubefeuille et Lunargent. Les huit capitales sont présentes dans le panorama. La distance entre les deux sièges est de **11 cases**. Les six royaumes se trouvent chacun entre **22 et 35 cases des deux sièges**. Le détail par royaume figure dans les mesures.

Le premier siège porte un anneau ocre et le deuxième un double anneau jade, quel que soit le point de vue. Le nom public suit celui de la capitale. Le rang de la capitale distante vient du résumé du siège, celui d’un bourg de sa parcelle centrale. Une allégeance distante absente du protocole donne une architecture neutre et la mention « Ordre inconnu ». Une cité du jeu indique son propre développement. La fiche de la case reprend seulement les effectifs militaires que le siège peut connaître.

## Ce que montrent les images

| Vue | Lecture |
| --- | --- |
| [Région](carte/02-region.png) et [vue locale](carte/03-local.png) | Frontières partagées, routes, noms et relief dans le même référentiel axial |
| [Filtres](carte/04-filtres.png) et [armée](carte/10-armee.png) | Repères plafonnés, correspondance entre leur dessin et la sélection |
| [Aubefeuille](carte/05-capitale.png), [Lunargent](carte/06-lunargent.png) et [Clairval](carte/07-cite-du-jeu.png) | Capitale locale, seconde cité jade, royaume autonome |
| [Bourg du Saule](carte/08-bourg.png) et [frontière instable](carte/09-instable.png) | Parcelle centrale d’un bourg et terrain menacé avec durée et effet sur sa production |
| [Académie I](carte/rang-1.png) à [Académie V](carte/rang-5.png) | Même cadrage et même ordre. Les maisons, tours et fortifications progressent avec le rang |
| [Portrait 390 × 844](carte/11-region-390.png) | Second format avec le HUD et les commandes de navigation |

Les captures 430 × 932 et 390 × 844 sont les framebuffers de **main.tscn** dans l’onglet Territoires. Un pilote de recette transmet un instantané de démonstration par la même entrée que le client de vallée. Il varie l’heure locale pour les quatre lumières de décembre et les niveaux pour la série architecturale. Les GIF utilisent les images du moteur. La planche recadre les captures des heures et des rangs.

## Intégration et recette

Le bundle se place sur une copie de main contenant le parent indiqué. Depuis la racine du dépôt, ces commandes créent une branche de revue. La branche publiée dans le bundle contient un seul commit.

```powershell
git bundle verify rendu3/carte-v2.bundle
git fetch ./rendu3/carte-v2.bundle refs/heads/prototype-integration-atlas-v2:refs/heads/revue-atlas-v2
git log -1 --oneline revue-atlas-v2
```

Les tests spécifiques sont `tests/ui_map_test.gd`, `tests/ui_valley_test.gd`, `tests/map_city_test.gd` et `tests/tile_diorama_test.gd`. Les deux derniers vérifient les variantes, les données manquantes, les gestes et la libération du viewport sur les deux portraits.

Pour reproduire les captures sous Windows avec une fenêtre, utiliser **Godot 4.7.1**, une destination de test et l’audio Dummy. Le pilote quitte le jeu à la fin de la série. Sur cette machine, la série livrée a été rendue hors écran par Godot WebGL 4.7.2 Compatibility.

```powershell
$env:PANDAGART_ATLAS_CAPTURES = Join-Path $env:TEMP 'Pandagart-atlas-captures'
Godot_v4.7.1-stable_mono_win64_console.exe --headless --audio-driver Dummy --path . --import
Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --rendering-method gl_compatibility --resolution 430x932 --path . res://tests/atlas_integration_capture.tscn -- --atlas-capture
```

Une fois les captures terminées, `python rendu3/composer.py $env:PANDAGART_ATLAS_CAPTURES` assemble les GIF et la planche avec Pillow en utilisant les polices du jeu.

[Mesures du rendu](carte/mesures.json) · [Banc de la carte dense](carte/performance-dense.txt) · [Résultats de recette](VERIFICATION.md)
