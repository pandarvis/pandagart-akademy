# Registre de gestion de la vallée

Le Marché ouvre sur le comptoir sous son auvent, les Expéditions sur le sentier des Lanternes, la Chronique sur un registre ouvert. Chaque planche est une illustration vectorielle du jeu. Les deux destinations de l’expédition restent des boutons tactiles posés sur la planche.

## Lecture avant et après

Sur le témoin `85906dc`, le Marché, les Expéditions et la Chronique partagent le même fond topographique. Le contrat en cours apparaît après les marchandises. Le stock, la capacité et le temps de route sont surtout lisibles en chiffres. Les hachures de la case instable restent identiques lorsque le délai de perte arrive dans ses trois dernières heures.

Les trois planches distinguent les activités dès l’arrivée. Les feuillets reprennent une fibre de papier, une reliure en cuir teint et un filet de laiton. Les gains et pertes dans le bilan ont chacun leur encre. Les réglages de son, d’affichage et de notifications conservent leurs interrupteurs et leurs gestes.

| Vue | Témoin | Travail |
| --- | --- | --- |
| Marché | [Avant](avant/gestion-marche.png) | [Après](apres/gestion-marche.png) |
| Contrat en route | [Avant](avant/gestion-contrat.png) | [Après](apres/gestion-contrat.png) |
| Réserve d’écus après livraison | [Avant](avant/gestion-stock.png) | [Après](apres/gestion-stock.png) |
| Réserve de bois après production | [Avant](avant/gestion-production.png) | [Après](apres/gestion-production.png) |
| Territoires et influence | [Avant](avant/gestion-territoires.png) | [Après](apres/gestion-territoires.png) |
| Fiche de case en alerte | [Avant](avant/gestion-case.png) | [Après](apres/gestion-case.png) |
| Fiche de la futaie | [Avant](avant/gestion-batiment.png) | [Après](apres/gestion-batiment.png) |
| Expéditions | [Avant](avant/gestion-expeditions.png) | [Après](apres/gestion-expeditions.png) |
| Chronique | [Avant](avant/gestion-chronique.png) | [Après](apres/gestion-chronique.png) |
| Bilan après une heure | [Avant](avant/gestion-bilan.png) | [Après](apres/gestion-bilan.png) |
| Réglages | [Avant](avant/gestion-reglages.png) | [Après](apres/gestion-reglages.png) |

## Quatre gestes et états

- **Produire.** La réserve de bois est ouverte à 104. Une heure de simulation ajoute 78 bois et porte le stock à 182 sur une capacité de 3 000. Le solde horaire, la jauge et la différence depuis l’ouverture sont calculés séparément. La différence disparaît quand on referme le détail. [Production, 24 trames](apres/gestion-production.gif)
- **Commercer.** La vente de quatre bois à Clairval rapporte 16 écus au prix conclu de quatre écus par bois. Pendant les 28 secondes du trajet, le chariot suit la progression du contrat. À livraison, le crédit passe de 0 à 16 sur une capacité de 1 400. La ligne de voyage se retire et le prochain prix peut différer. En vallée à deux, la même gravure lit le départ et l’échéance transmis par le serveur. [Caravane, 33 trames](apres/gestion-caravane.gif)
- **Surveiller une case.** Douze habitants et une Académie de niveau I occupent neuf cases pour une capacité de huit. L’Affleurement des Silex manque de deux habitants. Les terres pâlissent au premier état instable. Leur teinte se décolore davantage quand la simulation émet l’alerte des trois dernières heures. La fiche conserve le délai, la demi-production et les habitants manquants en toutes lettres. [Instabilité, 18 trames](apres/gestion-instabilite.gif)
- **Naviguer.** Deux touchers du rail passent du Marché aux Expéditions, puis à la Chronique. Le feuillet et le fond se rejoignent dans un fondu court. Le mouvement réduit et l’économie d’énergie conservent une ouverture lisible et le positionnement final des commandes. [Navigation, 35 trames](apres/gestion-navigation.gif)

## Fichiers

| Élément | Sources |
| --- | --- |
| Planches et fibres | [Illustrations](../assets/interface/gestion), [fond de gestion](../scripts/strategy_backdrop.gd) |
| Reliure, sections et navigation | [Composants de fiche](../scripts/ui_fiche.gd), [coque d’interface](../scripts/interface_shell.gd) |
| Stock et trajets | [Réserves](../scripts/screens/resource_screen.gd), [Marché](../scripts/screens/market_screen.gd), [caravane alliée](../scripts/screens/caravan_screen.gd), [dessin du chariot](../scripts/screens/route_illustration.gd) |
| État de la carte | [Atlas](../scripts/hex_atlas.gd), [en-tête Territoires](../scripts/screens/map_screen.gd), [fiche de case](../scripts/screens/tile_sheet.gd) |
| Documents du jeu | [Chronique](../scripts/screens/chronicle_screen.gd), [bilan](../scripts/screens/absence_report_view.gd), [Réglages](../scripts/screens/settings_screen.gd) |
| Pilote | [Scénario commun et assertions](../tests/gestion_capture.gd) |

## Reproduire les preuves

Le pilote charge la même partie de douze habitants avec une horloge fixe et une simulation locale. Il demande au moteur le contrat, le gain à livraison, l’alerte d’influence et le bilan. Les séquences d’état avancent le temps de campagne entre deux images. La navigation utilise les événements tactiles de Godot. Les PNG mesurent 430 × 932. À 30 images simulées par seconde, le pilote conserve une image sur deux.

Depuis chaque copie de la même base, lancer le pilote de la version de travail par son chemin absolu. Utiliser des dossiers temporaires distincts pour le profil, les PNG et les trames de chaque version.

```sh
godot --audio-driver Dummy --rendering-method gl_compatibility --resolution 430x932 --fixed-fps 30 --path . --script /chemin/atelier/tests/gestion_capture.gd -- /chemin/preuves /chemin/trames
```

La recette a été exécutée sous Godot 4.7.2 pour Windows. Les images en cadence fixe vérifient les états et les transitions. Les performances GPU, le toucher physique et VoiceOver restent à qualifier sur iPhone.
