# Kit de matériaux du bourg (Ville v2 · lot 2)

Cinq matériaux partagés par tous les bâtiments, les maisons de décor et leurs secteurs cuits.
La teinte de chaque pièce est portée par le sommet : un modèle cuit compte au plus une surface par matériau.

| Fichier | Matériau | Pièces |
|---|---|---|
| `enduit.tres` | enduit | enduits, pierres, toiles, feuillages |
| `bardage.tres` | bardage | bardages, colombages, charpentes |
| `ardoise.tres` | ardoise | ardoises, tuiles, bardeaux |
| `laiton.tres` | laiton | laiton, cuivre, fer forgé |
| `vitrage.tres` + `vitrage.gdshader` | vitrage | verres, braises, cristaux (émissifs, plus lumineux de loin) |

Le code qui dessine et cuit les modules est dans `scripts/city_kit.gd`, `scripts/city_trades.gd` et `scripts/city_signs.gd`.
