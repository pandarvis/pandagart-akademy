# Miniatures des cités

Les deux feuilles contiennent les mêmes 40 maquettes, sous un éclairage de jour et de nuit. Les rangs I à V se lisent de haut en bas. Les quatre premières colonnes montrent les capitales, les quatre suivantes les bourgs. Dans chaque groupe, les colonnes suivent l’ordre Aube, Cendres, Humains, puis architecture neutre. Cette dernière sert aux cités dont l’allégeance est absente ou inconnue.

Les flèches et la porte de l’Aube reprennent les volumes de [l’Académie du jeu](../../scripts/city_architecture.gd). Les fours des Cendres, les beffrois et les enclos des humains suivent les planches 09 à 13 et 16 de la proposition de carte. Le [modèle de case](../../scripts/map_city_model.gd) construit cette architecture avec le même kit pour le diorama. La terrasse est ajoutée au dessin selon le siège ou le royaume propriétaire. Elle conserve sa forme et sa couleur lorsque le joueur change d’allégeance.

## Prises de vue

Les 80 prises proviennent d’un `SubViewport` Godot transparent de 320 × 320 pixels, MSAA 4×, dans l’export WebGL 2 de Godot 4.7.2 lancé hors écran avec audio Dummy. Le modèle a été cadré en projection orthographique de taille 2,19. La caméra, placée à (3,2 ; 4,09 ; 5,5), regarde le point (0 ; 0,29 ; 0). Le rendu de jour utilise une lumière directe couleur ivoire. Le rendu de nuit garde le cadre et la géométrie, réduit la lumière directe et augmente l’émission des vitrages. Les textures alpha ont été réduites à 192 × 192 pixels par case avant assemblage. Les mipmaps sont activés sur les deux PNG.

Le [dessin de l’atlas](../../scripts/map_city_art.gd) aligne toutes les silhouettes sur le pivot (96 ; 117), au centre du socle. Le rang public reste affichable au-delà de cinq. Un ancien instantané sans niveau distant garde une petite silhouette neutre, un socle neutre et la mention « Niveau inconnu ». Les royaumes qui ne publient aucun niveau d’Académie ont un rang de développement aux seuils de 0, 4, 8, 12 et 16 terres annexées hors capitale.

## Recette

Après l’import du projet, lancer `godot --headless --audio-driver Dummy --path . --script res://tests/map_city_test.gd`. La recette vérifie les deux points de vue, les noms renommés, les niveaux distincts des sièges, les changements de niveau d’un bourg, les anciens instantanés, les seuils d’expansion, les textures et leurs mipmaps, puis les quarante architectures en trois dimensions.
