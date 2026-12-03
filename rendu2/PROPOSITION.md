# Pandagart Akademy · Les portes et les veillées

Je lancerais **la fête du passage d’âge en premier**. Elle donne un visage et un son à une progression attendue pendant des heures. La seconde priorité est le portail du titre, visible dès la première visite. Pour les visites quotidiennes, le meilleur retour vient du Marché. Le joueur voit les marchandises partir, suit leur trajet et retrouve le paiement dans ses réserves.

[Planche de cinq moments dans le jeu](cinq-moments.png) · [Lots classés par effet et effort](TICKETS.md)

## Ce que le joueur voit

| Moment | Situation sur main | Deuxième passe et preuve comparative |
|---|---|---|
| Atteindre le Bourg | L’onde montre déjà le quartier ouvert et le ruban nomme l’âge. Le regard reste en plongée sur la construction. | La caméra découvre le ciel derrière le clocher, deux guirlandes traversent le parvis et le carillon sonne. Le soir, les gerbes montent au-dessus des toits. [Passage d’âge](apres/fete-age.gif) · [Feux](apres/feux-magiques.gif) |
| Revenir un soir d’été | Le ciel étoilé de la première passe donne l’heure. Les berges et le parvis ont peu de signes de vie nocturne. | Des lucioles éclairent les bosquets. Le bouton **Ciel** du mode photo cadre les étoiles depuis les toits. Le ciel de la veillée se teinte d’une aurore après le passage d’âge de la cité. [Lucioles](apres/lucioles.gif) · [Étoiles](apres/constellations.gif) · [Aurore](apres/aurore.gif) |
| Ouvrir le jeu pour la première fois | Les nouveautés s’affichent pendant que la caméra commence son parcours derrière la fenêtre. | Le lecteur ferme l’invitation à son rythme. Deux panneaux de vitrail s’écartent sur la fondation sous le sceau de la lanterne. Le thème musical déjà publié continue sur le même lecteur. [Ouverture](apres/titre-portail.gif) |
| Croiser les habitants | Les trajets existent. Il faut souvent connaître la destination pour deviner le métier. | Le forgeron porte son tablier et son marteau. Les élèves ont une pèlerine et un livre. Le chat et le chien se distinguent par leurs oreilles, leur queue et leur démarche. Le marchand signale son étal par une bulle d’écus. [Élève et chat](apres/eleves-chat.gif) · [Forgeron et chien](apres/metier-chien.gif) · [Marchand](apres/marchand.gif) |
| Voir venir l’averse | L’eau et les toits réagissent déjà, les passants gardent la même silhouette. | Des parapluies safran et vert d’eau apparaissent sur les trajets. En hiver, ce sont les bonnets à pompon qui permettent de lire la saison dans la rue. [Pluie](apres/parapluies.gif) · [Hiver](apres/bonnets.gif) |
| Naviguer entre les activités | Marché, Expéditions et Chronique ont le même fond. Il faut lire le titre de la fiche pour se repérer. | Le comptoir, le sentier et le registre ont chacun leur gravure. La reliure du feuillet change d’encre. Les boutons de destination restent utilisables. [Navigation](apres/gestion-navigation.gif) |
| Vendre ou produire | Un délai annonce la livraison, et le solde d’une réserve donne la quantité disponible. | Le chariot suit le trajet du contrat. Lors de la vente d’essai, quatre bois deviennent 16 écus à 28 secondes sur les deux versions. Dans la réserve, une heure de production à +78 porte le bois de 104 à 182. [Contrat](apres/gestion-caravane.gif) · [Stock](apres/gestion-production.gif) |
| Surveiller les territoires | La règle d’influence de main signale déjà les cases instables. Le dernier avertissement change peu l’aspect du terrain. | La case pâlit lorsque commence le dernier délai de trois heures. Le motif, le délai et la demi-production restent lisibles. Le relief et la géographie de la carte sont ceux de main. [Instabilité](apres/gestion-instabilite.gif) |
| Consulter une fiche ou reprendre la partie | Le bâtiment, la case, le bilan et les réglages partagent une structure efficace mais peu différenciée. | Le filet de laiton, la texture du papier et les reliures distinguent les documents. Le bilan sépare les gains et pertes par leur signe et leur encre. Les commandes de réglages gardent leur fonctionnement, y compris les notifications. [Bâtiment](apres/gestion-batiment.png) · [Case](apres/gestion-case.png) · [Bilan](apres/gestion-bilan.png) · [Réglages](apres/gestion-reglages.png) |

Les autres prises, la méthode de chaque essai et les chemins des sources sont détaillés dans [Gestion](GESTION.md), [Habitants](HABITANTS.md), [Nuits et fête](NUITS-FETE.md) et [Titre](TITRE.md).

## Recette

**Référence.** Les images de gauche proviennent du jeu à la révision `85906dc` récupérée sur main. Celle-ci contient le premier prototype fusionné, les notifications et la capacité d’influence. Chaque pilote est exécuté sur les deux versions. L’horloge de démonstration et la simulation avancent aux mêmes étapes dans les deux parcours. Les captures sont rendues en GL Compatibility à 430 × 932. Les deux colonnes des GIF gardent leur définition native. Les prises de vue utilisent Godot 4.7.2 sur Windows et le pilote audio Dummy.

**Mouvement réduit.** Les vantaux et la caméra du titre passent directement à la pose finale. Les données de réserve et de contrat, les nombres du bilan et les avertissements restent disponibles avec le mouvement réduit. Les recettes de la rue exercent aussi le changement de saison et le passage en économie d’énergie.

**Reproduction.** Copier les quatre pilotes de cette passe dans une copie propre de `85906dc`. Donner à chaque version un profil temporaire distinct. Importer avec `godot --audio-driver Dummy --path <projet> --headless --import`, puis exécuter les pilotes avec `--audio-driver Dummy --rendering-method gl_compatibility --resolution 430x932 --fixed-fps 30`. Passer les dossiers absolus des PNG et des trames après `--`. Les pilotes habitants et nuits attendent en troisième argument `avant` ou `apres`. Assembler les paires avec `python tests/rendu_gif.py <trames-main> <trames-prototype> rendu2/apres --reference "Main 85906dc" --prototype "Deuxième passe"`.

## Performance et qualification iPhone

Le banc du lot 6 situe la cité V à **410 / 634** appels estimés au parvis, **536 / 763** en rue, **395 / 528** à mi-distance et **239 / 302** en plan. Sur la RTX 2080, la vue fixe passe de **549 à 552 appels réels** pour un plafond de 632.

Deux passages du banc graphique ont été exécutés pour chaque version. Au second passage, voici le temps sous lequel se trouvent 95 % des images, ainsi que l’image la plus lente. Chaque mesure est en millisecondes.

| Parcours | 95 % avant | 95 % après | Pire avant | Pire après |
|---|---:|---:|---:|---:|
| Cité V immobile | 4,56 | 3,02 | 6,89 | 5,88 |
| Glissement | 5,11 | 3,77 | 86,45 | 71,08 |
| Pincement | 7,18 | 5,46 | 894,77 | 826,95 |
| Passage d’âge IV → V | 16,22 | 15,96 | 45,40 | 135,49 |
| Livraison du chantier | 4,20 | 4,05 | 25,32 | 26,70 |

**Point à traiter avant livraison.** Au premier passage du banc, une image à l’ouverture du nouvel anneau a pris 1 675 ms, contre 47 ms sur le témoin. Le second passage conserve un écart de 135 contre 45 ms. Le premier pincement a également suspendu les deux versions pendant plus de deux secondes. Les percentiles masquent ces accrocs. Avant publication, isoler la première image de la fête sur iPhone 13 en distinguant reconstruction de la ville, changement de cadrage et première utilisation des effets. Refaire le trajet à froid puis après dix minutes de jeu, viser 16,7 ms par image et vérifier le son, les gestes et VoiceOver. [Premier banc témoin](avant/banc-premier.json) · [Premier banc prototype](apres/banc-premier.json) · [Deuxième banc témoin](avant/banc.json) · [Deuxième banc prototype](apres/banc.json)

**Vérifications effectuées.** Les 37 suites de la chaîne du projet et les deux suites de notifications et de préférences de présentation se terminent avec le code 0. Le dossier contient 24 paires de PNG, 15 GIF comparatifs et les quatre relevés bruts. Le pilote Dummy a permis de contrôler le routage et la sonie du carillon. L’écoute dans les haut-parleurs du téléphone et les mesures de chauffe restent à réaliser.

**Reprise du prototype.** Dans un dépôt qui possède le parent `85906dc`, importer le bundle avec `git fetch <chemin>/prototype-passe2.bundle refs/heads/prototype-rendu2`. Le commit disponible sous `FETCH_HEAD` contient à la fois le code, les pilotes, les captures et ce dossier de livraison.
