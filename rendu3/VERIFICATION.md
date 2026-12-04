# Recette · Atlas v2

Les 39 suites de référence et les 2 suites supplémentaires terminent avec le code 0 sur Windows, Godot 4.7.2 headless et audio Dummy. Le pilote de suites contrôle également les erreurs de compilation et de script. L’avertissement de certificat Windows et les ressources audio Ogg signalées à la sortie du pilote Dummy sont visibles dans les journaux locaux.

## Rendu des écrans

La mesure GL Compatibility provient des compteurs de Godot dans Chromium WebGL 2 hors écran. Les 20 captures utilisent le jeu et le HUD complets. Les compteurs incluent le rendu de l’interface et de la scène visibles. Le maximum relevé sur les échantillons fixes est **227 appels**. Le maximum échantillonné pendant une ouverture de fiche est **183 appels**. Le plafond de comparaison le plus contraignant du lot 6 est de 302 pour la cité en plan.

| Vue | Appels de rendu |
| --- | ---: |
| Vallée entière | 227 |
| Région | 180 |
| Locale, filtres coupés | 159 |
| Locale, filtres actifs | 185 |
| Capitale, fiche ouverte | 113 |
| Frontière instable | 182 |
| Région en 390 × 844 | 204 |

Le test de la cité niveau V conserve les quatre plafonds du lot 6. Les estimations mesurées sur le banc sont 410/634 au parvis, 536/763 en rue, 395/528 à distance moyenne et 239/302 en plan.

## Carte dense et gestes

Le banc du dépôt utilise une sauvegarde de 1 311 terres et 48 villes avec deux campagnes. Chaque scénario compte huit images de chauffe et 90 images mesurées, en 390 × 844. Les mesures suivantes sont celles de la boucle headless sur le Core i9-9900K. Le temps inclut l’attente entre deux images de cette boucle.

| Geste | P50 | P95 | Pire image |
| --- | ---: | ---: | ---: |
| glissement à 0,80 | 13.80 ms | 13.82 ms | 14.09 ms |
| zoom continu | 13.80 ms | 15.97 ms | 24.33 ms |

Les secteurs de relief, frontières et bâtiments conservent leur géométrie pendant le déplacement. Le banc revient à 9 nœuds et zéro nœud orphelin après fermeture de la carte. La préparation CPU du diorama forestier a pris **6.4 ms** pendant sa recette. Vingt ouvertures et fermetures libèrent tous les viewports du diorama. Sa plus grande dimension de rendu est bornée à 600 pixels.

La cadence GPU, la consommation et la température sur un iPhone 13 physique restent à mesurer. La lecture VoiceOver est préparée par les noms accessibles et le retour du focus, avec une écoute sur appareil à prévoir.

## Suites exécutées

absence_report · army · audio · balance · battle · bot · bourg · city_progress · combat · deposit · exchange · feedback · forge · game · goals · map_city · next_step · notifications · playtest · population · presentation_preferences · reconnect · research · strategy · tech · territory · tile_diorama · tutorial · ui_army · ui_city · ui_fiche · ui_heroes · ui_map · ui_population · ui_research · ui_valley · valley_session · version · war · war_map · world
