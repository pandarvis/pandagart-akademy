# Feuille de route · Pandagart Akademy

## Cap du projet

Pandagart est un jeu de gestion sur iPhone, en solo ou dans une vallée privée pour deux cités alliées. Une académie de magie se trouve au centre d’une cité que le joueur parcourt en déplaçant la caméra. L’académie forme des héros et rend des terres constructibles à mesure qu’elle progresse. La ville a le temps de vivre entre deux visites. Les voisins sont des cités autonomes qui peuvent fournir des biens, en demander et devenir des partenaires réguliers.

La tranche jouable suit un aller-retour complet. Améliorer l’académie, retrouver une parcelle dégagée, y poser un bâtiment, recruter ou commercer, puis prendre une décision tactique au cours d’une rencontre. La sauvegarde locale doit pouvoir reprendre à chaque étape.

## État des epics au 2 décembre 2026

| Epic | État | Périmètre |
| --- | --- | --- |
| 1 · Carte hexagonale partagée | Fait | Carte serveur, affichage à deux et migration des anciennes sauvegardes. |
| 2 · Jouer sur vos deux iPhones | Essai sur appareils attendu | Export iOS, installation du serveur et reconnexion préparés. Valider sur le Mac mini et les deux iPhone la connexion, la reprise après coupure et la persistance après redémarrage. |
| 3 · Population et main-d’œuvre | Fait | Population, logements, vivres et affectation aux postes de travail. |
| 4 · Gisements | Fait | Ressources des cases, essences et travailleurs envoyés sur les terrains. |
| 5 · Bourgs | Fait | Fondation, renommage, spécialités, rapport de zone et ravitaillement. |
| 6 · Caravanes entre alliées | Fait | Envoi de ressources, suivi, livraison et ravitaillement des bourgs. |
| 7 · Unités et héros | Fait | Recrutement, formation, statistiques, portraits et galerie. |
| 8 · Batailles | Fait | Initiative, frappes, renforts, pertes, blessés et bilan de combat. |
| 9 · Guerres et sièges | Fait | Marches sur la carte commune, sièges et expéditions alliées. |
| 10 · Cités bots | Fait | Trois factions, expansion, spécialités, comptoirs et menaces. |
| 11 · Recherche, forge et équipement | Fait | Arbre de recherches, bonus, artefacts et armurerie. |
| 12 · Équilibrage | Fait | Progression de la capitale sur plus d’un mois et mesures par profil. [Équilibrage](../equilibrage.md) · [Audit du joueur parfait](../audit-joueur-parfait.md) |
| 13 · Peaufinage V1 | Presque terminé | Tutoriel d’Iris, direction artistique, audio, gestes tactiles, objectifs et bilan d’absence intégrés. La passe de finition couvre la cohérence des écrans et de la documentation. |
| 14 · Test grandeur nature | Presque terminé | Horloge ×1000, robots et passages de 35 puis 60 jours disponibles. Le passage de 60 jours documente les attentes et la progression des profils. [Résultats](../playtest/resultats.md) |

L’essai de l’epic 2 doit vérifier deux sauvegardes distinctes, le retour au premier plan et la reconnexion après une coupure Wi‑Fi ou un redémarrage du Mac mini. Le parcours à deux a déjà été essayé sous Windows avec deux clients et un serveur. [Serveur Mac](../serveur-mac.md) · [Installation et essais iOS](../ios.md)

## Tutoriel actuel · La première lanterne

Le joueur touche **Entrer à l’Académie**, nomme sa cité avec Iris Brindelune et choisit **Fonder ma cité** ou **Jouer sans le guide**. Le parcours guidé commence à la futaie, passe par **Population**, le rattachement et l’exploitation d’un gisement, puis par la recherche, la formation et le combat aux Lanternes. En vallée à deux, un dernier exercice présente l’envoi d’une caravane à l’alliée. Les aides **?** et le **Grimoire** prolongent le guide. [Première partie](../../README.md#première-partie)

## Ressources validées

Le catalogue comprend six ressources courantes. Le bois sert aux constructions et aux véhicules, la pierre aux grands bâtiments et aux fortifications, les vivres à nourrir la population, à recruter et à préparer les expéditions, les herbes aux soins et aux potions, les cristaux aux rituels et aux recherches, et les écus au commerce et au transport.

Le fer sert aux outils et aux équipements. Les essences rares viennent de gisements singuliers ou de découvertes de terrain et ouvrent des recettes ou des enchantements précis. Leur registre présente chaque essence découverte, son usage, son lieu d’origine et la cité qui en contrôle la source. Un gisement peut être exploité depuis un territoire ou approvisionner d’autres cités par le commerce.

## Mesures et jalons historiques

Les sections qui suivent conservent les hypothèses, mesures et critères d’acceptation du prototype. Leur numérotation suit celle des jalons d’origine. Pour l’avancement des epics et la première partie jouable, se reporter aux sections d’état et de tutoriel ci-dessus.

### Point de départ mesuré

Le moteur démarre avec 105 bois, 72 herbes et 8 cristaux. La production initiale est de 78 bois, 58 herbes et 12 cristaux par heure. La pierre vient de la carrière ou du commerce. Les écus viennent des ventes et du marché une fois construit. Les niveaux 1 à 5 de l’académie donnent accès à 1, 4, 7, 9 puis 11 parcelles.

| Parcours simulé | Bâtiments à 10 min | À 1 h | À 8 h | À 7 jours | Quinze bâtiments |
| --- | ---: | ---: | ---: | ---: | --- |
| Construction | 5 | 7 | 14 | 15 | env. 8 h 33 |
| Commerce, avec une vente de bois et un achat de pierre | 5 | 7 | 14 | 15 | env. 8 h 43 |
| Académie et première victoire PvE | 4 | 6 | 14 | 15 | env. 8 h 43 |

Les trois parcours atteignaient l’académie niveau 2 à 2 min et rencontraient d’abord un manque de bois. La première vente à Clairval arrivait à 28 s. Maëlys terminait sa formation à 30 s, puis les ordres du combat étaient simulés sans temps de réflexion. La séquence de chantiers était identique après les premières actions. Ces temps correspondent aux valeurs du prototype et à la stratégie suivie lors de la mesure.

À 7 jours, la mesure donnait environ 20 700 bois en réserve dans les trois branches, une fois ces chantiers épuisés. L’audit d’origine utilisait `tools/economy_audit.gd`. Les mesures de la progression longue figurent dans l’[audit du joueur parfait](../audit-joueur-parfait.md) et les [résultats du test grandeur nature](../playtest/resultats.md).

### Méthode d’origine

On avance en solo, une feature jouable à la fois. Chaque epic décrit un parcours joueur, un critère d’acceptation et une preuve attendue. Cette structure reprend les jalons et les scénarios d’acceptation de Mayhem. Les références de jeux renseignent les décisions de conception. Le contenu et l’interface de Pandagart restent originaux.

**Reprise du multijoueur autour de 80 % de maturité du gameplay.** Le seuil se juge sur un parcours solo complet et testé. On construit et récolte, on développe l’académie, on recherche, on commerce et on part en expédition. Les actions principales, les règles de progression et les données à sauvegarder sont alors assez stables pour revoir les contrats client-serveur. Les coûts, durées et contenus peuvent encore évoluer. Le prototype réseau sert de base à cette reprise.

### Jalon 1 · Carte, brume et persistance

- **Parcours** — ouvrir la cité en portrait, glisser vers ses abords, toucher un bâtiment et retrouver son nom dans le panneau contextuel. Un terrain à la lisière indique le niveau d’académie requis. L’amélioration de l’académie fait reculer la brume aux endroits concernés.
- **Moteur** — le modèle décide quels terrains sont accessibles. Le rendu lit cet état en continu, y compris après un chargement. Le coût, la construction et le déverrouillage sont édités et enregistrés dans la même partie.
- **Acceptation** — niveaux 1 et 2 visuellement distincts, une parcelle préexistante reste utilisable, une parcelle masquée refuse un chantier, et un déverrouillage hors ligne apparaît dans la chronique. Une rotation ou un retour par un autre onglet conserve une caméra utilisable.
- **Preuve** — test de la simulation, test de relance et captures portrait avant et après une amélioration.
- **Plan de la ville** — le plan fixe l’emplacement final des onze parcelles. Le château, la place et la rue commerçante rassemblent sept terrains urbains. Deux passerelles relient les lisières de récolte où se trouvent la futaie, la serre et quatre autres parcelles. La première ouverture de l’académie révèle deux terrains de ville et l’emplacement de la carrière. Les sauvegardes qui contiennent une ancienne implantation gardent leurs bâtiments et davantage de liberté sur les terrains restants.

#### Carte hexagonale et influence

La carte du monde est prévue en cases hexagonales. Une case peut accueillir un centre de peuplement. La capitale a l’académie pour centre et un nouveau bourg se fonde en établissant une maison du prévôt. Chaque ville développe sa propre influence en grandissant. Dans la proposition actuelle, le joueur choisit une case neutre adjacente à son territoire et l’influence de la ville y progresse au fil du temps jusqu’au rattachement.

Une case rattachée relève d’une ville. Le joueur choisit entre une exploitation adaptée au terrain, un bâtiment défensif ou la fondation d’un bourg quand l’emplacement s’y prête. Chaque bâtiment extérieur en service apporte un peu d’influence à sa ville sur les cases voisines. Une implantation près de la frontière peut ainsi accélérer son extension locale. Une tour de guet signale les menaces à la frontière. Un fortin accueille une garnison et peut protéger les exploitations voisines. Un raid peut endommager un bâtiment. Une prise du territoire peut en transférer le contrôle.

Le premier parcours est jouable en solo sur la carte de 5 419 cases. Le Bois des Lanternes peut être rattaché à la capitale et exploité par une scierie. Le Col des Veilleurs peut accueillir le fortin qui la couvre. Sur deux zones signalées, les raids peuvent endommager puis détruire une exploitation exposée. Une réparation ou un fortin change l’issue de la seconde attaque. Un ancien avant-poste solo est repris comme case contrôlée.

### Jalon 2 · Cité et 15 bâtiments

- **Parcours** — démarrer avec les lieux essentiels et développer progressivement les terres. Un terrain et la spécialité du bâtiment sont des choix concrets. Le joueur voit le coût, le délai et l’effet de sa prochaine amélioration.
- **Catalogue** — académie, camp de bûcherons, serre lunaire, atelier d’alchimie, jardin des simples, étude des astres, mur, scierie, carrière, infirmerie, caserne, écurie, marché, bibliothèque et grenier. Chaque type a un rôle lisible dans la production, la logistique, la formation ou la défense.
- **Bâtiments validés dans la cité principale** — académie, atelier d’alchimie, bibliothèque des arcanes, marché des Halles, écuries, grenier, caserne, infirmerie et mur d’enceinte.
- **Acceptation** — quinze types atteignables sur une même partie, modèles reconnaissables directement dans la scène, chantier et coût validés par le modèle. Le catalogue masque les options déjà construites et explique les conditions d’accès.
- **Preuve** — test des quinze types, tests des coûts, puis parcours de la carte aux actions en jeu.

#### Niveaux des bâtiments de la capitale

Les neuf bâtiments de la capitale ont cinq niveaux dans la conception validée. L’académie fixe le niveau maximum des autres bâtiments. Les niveaux 1, 3 et 5 apportent les grands changements d’usage. Les niveaux 2 et 4 améliorent la capacité, la vitesse ou la protection. Le château évolue visiblement à chaque niveau.

| Bâtiment | Niveau 1 | Niveau 3 | Niveau 5 |
| --- | --- | --- | --- |
| Académie | Premiers mages et héros | Nouvelle aile et nouvelles parcelles | Château achevé et rituels avancés |
| Atelier d’alchimie | Potions simples | Fabrication en lots | Composants d’enchantement à partir d’essences rares |
| Bibliothèque | Un savant | Deux savants au service des recherches | Recherches avancées sur les essences |
| Marché | Achats et ventes | Contrats récurrents avec les royaumes | Échanges et caravanes supplémentaires en parallèle |
| Écuries | Trajets proches plus rapides | Relais entre les bourgs | Trajets lointains plus rapides |
| Grenier | Réserve de vivres de la capitale | Réserve pour les bourgs | Ravitaillement automatique des bourgs en déficit |
| Caserne | Recrutement de base | Entraînements spécialisés | Unités vétéranes |
| Infirmerie | Soins au retour des expéditions | Soins en parallèle pour un héros et des unités | Prise en charge des blessures graves |
| Mur d’enceinte | Protection des accès | Garnison aux portes et dans les tours | Protections runiques contre les raids |

#### Apparences des bâtiments par niveau

L’académie fixe le niveau que la capitale peut atteindre. Chaque bâtiment prend l’apparence de son propre niveau. Les volumes sont modélisés dans Godot. Chaque amélioration ajoute un élément visible depuis la caméra en portrait. Les niveaux 3 et 5 changent davantage la silhouette avec une aile, une cour, une tour ou un étage. Les accès et les chemins restent dégagés autour de la parcelle.

| Bâtiment | Niveau 1 | Niveau 2 | Niveau 3 | Niveau 4 | Niveau 5 |
| --- | --- | --- | --- | --- | --- |
| Académie | Grand hall et deux tours d’ardoise | Escalier à double volée et galerie d’entrée | Aile de cours et cloître | Haute tour d’étude reliée par une passerelle | Château à deux cours et grande salle des rituels |
| Atelier d’alchimie | Boutique étroite à cheminée de cuivre | Étage vitré avec séchoir | Deux ateliers reliés par un balcon | Verrière et rangée d’alambics visibles | Salle de distillation au dôme de verre |
| Bibliothèque | Salle de lecture adossée à une tourelle | Baie haute et annexe pour les savants | Aile d’archives et deux galeries de lecture | Passerelle couverte entre les archives | Rotonde haute à lanternon et salle des manuscrits rares |
| Marché | Étals autour d’un auvent | Rue de devantures à l’étage | Halle ouverte à arcades | Cour de chargement et porche pour caravanes | Grandes halles jumelles et beffroi des marchands |
| Écuries | Remise basse avec deux stalles | Abreuvoir et charrette sous appentis | Écuries en L autour d’une cour de relais | Grenier à fourrage et remise à charrettes | Grand relais avec quais de départ et cour pavée |
| Grenier | Grenier sur soubassement surélevé | Deuxième travée et monte-sacs | Deux réserves reliées autour d’un quai à vivres | Tour de stockage et galerie de manutention | Ensemble de silos et grande cour de ravitaillement |
| Caserne | Salle de garde et râteliers d’exercice | Cour clôturée avec cibles | Salle d’armes et terrain d’entraînement | Dortoir à étage et préau couvert | Caserne en U et place d’armes |
| Infirmerie | Pavillon bas aux vitraux verts | Galerie de convalescence | Deux pavillons reliés par un jardin de soins | Verrière dédiée aux préparations médicales | Grand pavillon de soins avec coupole et deux ailes |
| Mur d’enceinte | Muret de pierre et porte en bois | Courtine plus haute et créneaux | Porte fortifiée et tours de garde | Chemin de ronde couvert et contreforts | Deux tours runiques encadrant une porte fortifiée |

La silhouette du bâtiment aide à le reconnaître dans les deux factions de sorciers. Le Cercle de l’Aube emploie la pierre claire, l’ardoise et des vitraux ambrés. Le Pacte des Cendres utilise la pierre volcanique, le cuivre sombre et des vitraux couleur braise. Les bourgs humains privilégient les colombages, la pierre brute, les toitures en bardeaux et les enseignes de métiers.

#### Bourgs spécialisés hors de la cité

Un territoire peut accueillir un bourg autonome doté d’un bâtiment central, la maison du prévôt dans la proposition actuelle. Ses améliorations augmentent la capacité d’accueil. La population disponible et les ressources locales déterminent la production du bourg. Le joueur choisit une spécialité, par exemple les vivres, le bois ou la recherche. Le bourg répartit sa main-d’œuvre et fait tourner ses exploitations pendant l’absence.

Chaque ville consomme des vivres en fonction du nombre de ses habitants. La qualité des terres et des ressources, ainsi que la régularité des livraisons, influencent ses possibilités de croissance. En cas de déficit, le grenier fournit la différence. Une fois les réserves épuisées, une pénurie prolongée fait partir des habitants. La baisse de population réduit la main-d’œuvre et l’influence de la ville. Le panneau indique le solde de vivres et la durée estimée des réserves pour préparer un ravitaillement.

Un bourg agricole peut ravitailler par caravane un bourg forestier ou savant. Les exploitations extérieures peuvent être endommagées ou changer de propriétaire avec leur territoire. Un bourg spécialisé en recherche contribue automatiquement au chantier scientifique actif de l’académie.

Le premier bourg est jouable aux Prés du Gué ou sur un autre terrain adapté. Il peut étendre sa frontière et se spécialiser en vivres, en bois ou en recherche. Le prototype mesure les vivres par ville, permet un ravitaillement depuis la capitale et fait évoluer la population au fil du temps. Les bourgs savants accélèrent la Cartographie runique, première étude financée accessible dans l’académie. Le réglage des durées et la prise d’un territoire par une autre faction appartiennent aux jalons suivants.

### Jalon 3 · Académie, cinq héros et unités

- **Parcours** — ouvrir l’académie, comprendre ce que fait chaque héros, engager une formation, choisir qui emmener, puis compléter la troupe. Il existe cinq héros de même statut, associés à une capacité distincte. Les gardes, arcanistes et éclaireurs apportent chacun une contribution différente.
- **Acceptation** — un héros en formation devient disponible pendant l’absence. Chaque choix militaire a un effet vérifiable en combat. Les recrues et le héros sélectionné reviennent avec la sauvegarde.
- **Preuve** — test de recrutement et de persistance, puis un combat avec chaque capacité.
- **Suite** — définir une progression pour les héros et comparer la valeur de chaque capacité selon le type d’ennemi.

### Jalon 4 · Commerce entre cités

- **Parcours** — ouvrir le marché, choisir Clairval ou Cendrecime, comparer le prix d’achat, le prix de vente, les quantités disponibles et le temps de livraison. Acheter ou vendre un lot, suivre la caravane et retrouver sa livraison dans la chronique.
- **Moteur** — les deux cités ont des stocks et des spécialités. Une commande réserve sa quantité et fixe son prix. L’offre revient progressivement avec l’activité des voisins. Le marché augmente la capacité et l’écurie agit sur le transport.
- **Acceptation** — au moins une situation où comparer les deux villes change la décision. Une transaction invalide garde le solde intact. Une livraison terminée hors ligne arrive une seule fois et conserve son prix. Les deux sens sont jouables.
- **Preuve** — tests du devis, de la réservation, du manque de stock et du rattrapage, plus une transaction complète depuis l’interface.
- **Suite** — ajouter les contrats de fourniture et des événements publics qui déplacent l’offre et la demande. Mesurer les cycles d’achat-revente avant de régler les taxes.

### Jalon 5 · Combat PvE tactique

- **Parcours** — choisir une rencontre et un héros. L’ennemi annonce son intention. Le joueur arbitre entre assaut, garde, feinte et rituel à chaque tour. La composition change les options efficaces. Une rencontre peut être perdue, et une victoire paie son butin une fois.
- **Acceptation** — face à une charge, une garde ou une interruption améliore réellement le résultat. Face à une défense, la feinte crée une ouverture. Une partie fermée au milieu d’un tour reprend à la même décision.
- **Preuve** — tests de résultats opposés selon les ordres, des cinq rituels, de la reprise et du crédit du butin. Essai de lisibilité en portrait.
- **Suite** — jouer les rencontres avec trois styles d’ouverture, puis tester le ciblage par rangée et les effets persistants. La défense de la cité et les sièges constituent un jalon ultérieur à part entière.

### Jalon 6 · Recherches et connaissances

- **Recherche financée** — payer un coût et choisir un projet à l’académie. Exemple à tester : la cartographie runique améliore les livraisons. L’académie fait avancer le projet au fil du temps. Un savant affecté au projet et les bourgs spécialisés en recherche l’accélèrent, y compris pendant l’absence. La partie sauvegarde le projet et le travail accompli. La durée restante dépend des contributions en cours.
- **Connaissances de terrain** — un carnet de flore progresse par observations distinctes, par exemple cultiver une première plante lunaire, combiner deux ingrédients et identifier une espèce lors d’une exploration. Un carnet de faune récompense le pistage, l’observation et les rencontres résolues de plusieurs façons. Chaque découverte utile en jeu ouvre une entrée et contribue à un palier. Un exemple de récompense est un nouveau soin utilisable par les mages.
- **Acceptation** — à temps de jeu comparable, un joueur qui commerce et un joueur qui explore développent des compétences différentes. Un savant change le temps d’une recherche payée. Rouvrir une scène ou rejouer une découverte connue ne recrédite pas l’expérience.

### Jalon 7 · Équilibrage du temps et des ressources

- **Cap de durée** — amener l’ensemble des bâtiments de la capitale au niveau 5 doit prendre plus d’un mois. La première simulation vise un bâtiment au niveau 5 vers la cinquième à la septième semaine, puis la capitale au maximum vers le troisième ou le quatrième mois, avec environ une visite par jour. Les premières améliorations restent accessibles dès la première journée.
- **Coût des grands chantiers** — mesurer le prix des rangs 4 et 5 en jours de surplus net, après la consommation de vivres et les dépenses courantes. Diversifier les dépenses selon le bâtiment. Le château mobilise surtout la pierre et les cristaux. Les essences rares financent des rituels, des recettes et des enchantements spécialisés. L’exploitation d’un territoire, une meilleure production et les caravanes offrent des moyens de réunir les ressources.
- **Inventaire** — pour chaque ressource, relever le stock initial, les sources horaires, les gains d’expédition, l’offre des cités et chaque dépense. Pour chaque bâtiment, relever le niveau requis, le coût par niveau, la durée et l’effet produit.
- **Mesures** — faire tourner trois parcours sur 10 minutes, 1 heure, une nuit et 7 jours. Le premier privilégie la construction, le deuxième le commerce, le troisième le recrutement et le PvE. Mesurer le temps jusqu’au premier manque bloquant, au niveau 2 de l’académie, à la première caravane et à la première victoire.
- **Mesures de long terme** — suivre le premier bâtiment au niveau 5 et les neuf bâtiments au maximum à 30, 60, 90 et 120 jours. Comparer une visite quotidienne à trois visites par semaine et à un parcours optimisé. Vérifier que les décisions d’investissement restent régulières pendant la montée.
- **Calcul** — pour chaque ressource manquante, convertir le manque en temps au taux courant. Le plus long de ces délais donne l’attente si le joueur ne change rien. Comparer ensuite le temps d’un détour par le marché ou le PvE.
- **Hypothèses à tester** — une action utile dans la première minute, un premier choix d’expansion pendant la première session et une raison de revenir après une nuit. Le premier retour doit montrer un effet concret. Au fil des visites, plusieurs dépenses doivent rester intéressantes pour chaque ressource.
- **Acceptation** — les trois parcours passent le premier palier sans impasse. Si une seule ressource bloque systématiquement, corriger d’abord sa source ou le coût concerné. Ajuster le rythme en groupant les changements par hypothèse et mesurer de nouveau.
- **Preuve** — feuille d’équilibrage avec sources et utilisations par ressource, journal des réglages, parties courtes observées puis replay de progression.

### Jalon 8 · Qualité iPhone en solo et contenu de durée

- **iPhone** — vérifier les zones sûres, le déplacement à un et deux doigts et la taille des cibles. Mesurer temps de démarrage, images par seconde, chauffe et reprise après mise en arrière-plan sur le téléphone cible.
- **Interface** — vérifier une lecture rapide des ressources, des activités et des échecs. Faire jouer une personne qui découvre le projet et observer où elle hésite.
- **Contenu** — introduire d’autres quartiers, des contrats régis par les cités, des rencontres et des voies de progression diplomatique. Préserver un rythme de gestion calme sur la durée.
- **Acceptation** — une partie iPhone installée et rouverte après interruption, avec l’état exact enregistré et des visites qui restent utiles sur plusieurs jours.

#### Factions et IA des bots

- **Cercle de l’Aube** — faction de sorciers jouable. Ses académies soutiennent les bourgs et cherchent des alliances.
- **Pacte des Cendres** — faction de sorciers jouable. Elle revendique des gisements stratégiques et emploie une magie plus agressive.
- **Royaumes humains** — cités médiévales dirigées par le jeu. Leurs bourgs, forges, fermes et mines fournissent une partie des rencontres PvE et des partenaires marchands.

Le travail sur l’IA vient après la première boucle de développement territorial en solo. Les bots pourront alors choisir une spécialité, agrandir leur territoire et proposer des échanges selon leurs surplus et leurs pénuries. Le premier critère est qu’un royaume humain demande une ressource dont il manque et propose un bien qu’il produit réellement.

### Jalon 9 · Deux cités alliées

- **Reprise du réseau** — reprendre les commandes, les résultats et les états synchronisés à partir des mécaniques validées en solo. Vérifier la reprise des sauvegardes du prototype lors de l’évolution du contrat.

- **Jalon jouable** — deux joueurs rejoignent le serveur du foyer. Chacun développe sa cité et voit la présence et le niveau d’académie de son alliée. Le serveur valide les commandes et sauvegarde chaque cité séparément. Les sessions solo restent accessibles depuis le jeu.
- **Carte commune** — l’onglet Territoires ouvre cinq régions, six cités bots et vingt-deux sites de ressources. Les bots évoluent à des rythmes différents et certains occupent ensuite de nouveaux sites. Les joueurs peuvent occuper les lieux neutres et récolter par cycles. L’académie ouvre des sites plus avancés. Le contrôle apparaît chez les deux joueurs et survit à un redémarrage du serveur. Les avant-postes des joueurs sont à l’abri des prises directes.
- **Validation sur appareils** — démarrer le serveur sur le Mac mini, rejoindre depuis les deux iPhone, démarrer deux chantiers différents et retrouver leur état après fermeture des clients puis redémarrage du Mac. Le parcours et l’isolation des sauvegardes passent déjà avec deux clients Windows et un serveur lancé dans trois processus.
- **Échange entre joueurs** — A propose une cargaison et une contrepartie. Le serveur réserve les ressources au moment de chaque engagement, gère l’annulation et scelle l’échange au départ de la caravane. Test décisif : un retour en ligne ou une requête répétée crédite chaque réserve une seule fois.
- **Expédition commune** — chacun engage son héros et prend une décision tactique par tour. Les deux ordres sont résolus ensemble et les découvertes sont attribuées aux participants. Commencer par une rencontre courte où protéger l’autre crée une vraie ouverture, puis valider la reprise quand l’un ferme le jeu.

## Références étudiées

- Les moments d’exploration présentés par Lilith combinent une carte continue et une brume qui cache les découvertes. Dans Pandagart, l’académie règle le moment où une parcelle devient constructible. [Présentation de Rise of Kingdoms](https://apps.apple.com/us/app/rise-of-kingdoms/id1354260888)

- Age of Empires IV montre comment des rôles et contre-mesures explicites donnent une raison de varier sa composition. Pandagart applique ce principe aux intentions ennemies et aux ordres. [Conseils officiels sur les unités](https://staging.ageofempires.com/news/age-of-empires-iv-tips-to-help-you-get-started/)
- Le commerce d’Age of Empires IV lie la valeur au trajet et règle le moment où la cargaison paie. Pandagart fixe un devis au départ et enregistre la livraison à l’arrivée. [Notes officielles sur le commerce](https://staging.ageofempires.com/news/age-of-empires-iv-season-five-update-7-0-5861/)
- Pour équilibrer une économie, isoler les sources et les dépenses rend les changements testables. [Gameplay System Design for Indies](https://media.gdcvault.com/gdc2025/Slides/Fan_Monica_Gameplay%2BSystem%2BDesign.pdf) · [Balancing Your Game Economy](https://www.gdcvault.com/play/1015150/Balancing-Your-Game-Economy-Lessons)
- Godot fournit un espace local d’écriture et une notification de mise en arrière-plan sur iOS. Le jeu enregistre l’horodatage du dernier état simulé, puis reprend à l’ouverture. [Chemins de données](https://docs.godotengine.org/en/stable/tutorials/io/data_paths.html) · [Cycle de vie](https://docs.godotengine.org/en/stable/tutorials/inputs/handling_quit_requests.html)
