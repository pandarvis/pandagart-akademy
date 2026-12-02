# Le bourg des Lanternes

**Explorer les cultures** · [Grande cité](maquettes/grande-ville.png) · [Quartier agricole](maquettes/quartier-cultures.png) · [Du semis à la coupe en 12 secondes](maquettes/quartier-cultures.gif) · [Croissance des Hauts](maquettes/croissance-residentielle.png)

**Voir la rue en mouvement** · [GIF de 7 secondes](maquettes/rue-vivante.gif) · [La traverse et son chantier](maquettes/rue-vivante.png) · [Le forgeron à l’enclume](maquettes/forge-en-activite.png)

Le perron de l’Académie ouvre sur une fontaine et une grande rue. À la première traverse, on distingue la scie sous les sapins, le verre menthe de la serre et le cuivre de l’alchimiste. Plus tard, on peut suivre les auvents jusqu’au marché, les chariots jusqu’aux fours et les champs jusqu’au moulin. Une seule rivière longe les cultures, contourne les ateliers et passe sous le pont qui dessert les maisons du sud. [Plan de la cité au niveau V](maquettes/vue-ensemble.png) · [Catalogue des silhouettes I et V](catalogue-hd.png)

## Visiter la cité

Ouvrir `res://ville/prototype.tscn` avec F6. Au départ, l’Académie est le seul bâtiment. Toucher un panneau pour lancer un chantier, puis le livrer depuis sa fiche. Le bouton de la fiche du bâtiment le fait progresser jusqu’à V. La fiche de l’école ouvre le rang de ville suivant. Les quatre onglets chargent de nouveaux instantanés de démonstration. Les interventions durent le temps de la visite.

| Action | Sur iPhone | Sur ordinateur |
|---|---|---|
| Explorer | Glisser d’un doigt. Au lâcher, la caméra ralentit. | Glisser au bouton gauche. |
| Changer d’échelle | Écarter ou rapprocher deux doigts autour du lieu visé. | Molette autour du pointeur. |
| Se repérer | Toucher **Plan**, puis le nom d’un quartier ouvert. | M ouvre le plan. R cadre une rue. |
| Revenir | Toucher **Académie** dans le bandeau, depuis tout quartier. | Début revient au parvis. Échap ferme la fiche. 1 à 4 rappellent les instantanés. |

Pour retrouver le cadre du GIF sur téléphone, charger **Bourg III**, toucher le bouton **Académie** du bandeau, puis la tour elle-même et **Voir la rue**. Au clavier, 3 puis R y conduisent directement. La fiche de la tour donne aussi accès au mode éco. Sur la traverse, toucher l’atelier puis **Suspendre la production** pour voir la vapeur cesser. Le chantier d’en face poursuit son travail.

Pour voir les champs et les maisons dans la même vue, charger **Cité V**. Toucher **Plan**, puis **Les Cultures** pour observer les paysans ou **Hauts-du-Val** pour faire varier la population à rang constant. Les boutons −32 et +32 du quartier résidentiel modifient la population de démonstration. Le compteur indique le nombre de maisons dans toute la cité.

Le centre navigable couvre **52 × 75 unités**, soit près de cinq largeurs d’écran au cadrage initial. À la fondation, la caméra orthographique vise (0 / 0,25 / 2,15) sur 10,9 unités de large, avec une plongée d’environ 44°. Les instantanés suivants ouvrent à 11,8, 20 puis 43 unités. Le zoom continu va de 4,7 à 58. En reculant, la vue se redresse pour dégager les rues au nord de l’école. Les limites se resserrent progressivement en vue générale et amortissent un dépassement de deux unités au plus. « Réduire les animations » supprime l’inertie et fige les mouvements d’ambiance.

En portrait, le parvis est dégagé entre le bandeau de 48 points et le dock de 48 points, dans les marges sûres. À la fondation, deux élèves parcourent le parvis. Les onglets de cette scène servent à comparer les étapes de croissance. Le feuillet et le dock du jeu sont traités dans le lot d’intégration de l’interface. [Départ](maquettes/depart.png) · [Trois bâtiments](maquettes/trois-batiments.png) · [Académie III](maquettes/ville-moyenne.png) · [Académie V et sa périphérie](maquettes/grande-ville.png)

## Quartiers et progression

| Académie | Territoire ouvert | Destination à chercher |
|---|---|---|
| I | Parvis et traverse de fondation. Quatre petites emprises desservies à pied. | Horloge de la tour, marches, bancs, fontaine et lanternes. |
| II | À l’est, la place marchande et les premières boutiques. À l’ouest, le charroi de la carrière. | Flèche de cuivre et cloche au centre du marché (14 / 5,25). |
| III | À l’ouest, les forges occupent une boucle reliant le quai de la scierie aux Halles. | Deux fours en terre cuite autour de (−12,5 / 9,7), grue du quai et racks de sciage. |
| IV | La route nord rejoint le Bosquet, les huit champs, les vergers et la lisière. L’observatoire ferme la boucle vers le marché. | Ailes du moulin (−15,8 / −22,72) et coupole du Coteau. |
| V | La grande rue franchit la rivière puis rejoint les deux fronts résidentiels des Hauts. La rue de ceinture rejoint le marché par l’est. | Pont (0 / 26,8), porte du faubourg (0 / 31,29) et jardins des Hauts. |

Les 14 parcelles sont les adresses jouables. Les fronts de rue à maturité réunissent 90 logis et 18 échoppes de décor. Le nombre de logis dépend de la population et des quartiers ouverts. Leur porte, leur dalle d’entrée et leur façade de cour leur donnent un sens même vues de dos. Les huit champs et les dépendances sont du décor dans ce prototype. Le joueur conserve ses choix de construction sur les parcelles. [Place du marché](maquettes/quartier-marche.png) · [Les Forges](maquettes/quartier-artisans.png) · [Les Cultures](maquettes/quartier-cultures.png)

### Habiter les Hauts

Le pont et les rues sont ouverts par le rang d’Académie. La population détermine quelles maisons bordent ces rues. Sur l’instantané de rang V, passer de 32 à 64 habitants fait passer le nombre de logis de 20 à 40. À 192 habitants, 90 logis sont occupés, dont 38 dans l’extension ouverte au dernier rang. Les échoppes et les adresses de jeu restent comptées séparément. La fondation conserve l’école seule.

| Population de démonstration | Académie III | Académie IV | Académie V |
|---:|---:|---:|---:|
| 32 habitants | 11 logis | 16 logis | 20 logis |
| 64 habitants | 17 logis | 29 logis | 40 logis |
| 192 habitants | 23 logis | 52 logis | 90 logis |

Les premiers foyers s’installent près du marché et des métiers. Plus loin, les rues des Hauts se remplissent autour de la porte. Une maison conserve à chaque palier son emplacement, ses volets et son jardinet. Les fenêtres éclairées changent doucement d’un foyer à l’autre. [Comparaison à cadrage constant](maquettes/croissance-residentielle.png) · [Vue jouable des Hauts](maquettes/quartier-residentiel.png)

### Cultiver la rive

Au rang IV, huit champs bordent le chemin rural et trois serres maraîchères ouvrent près du moulin. On distingue les épis blonds, les choux verts, les tournesols et la lavande à leur forme comme à leur couleur. Sur un cycle de démonstration de **48 secondes**, les pousses montent, prennent leur couleur mûre, puis la coupe avance d’un bout à l’autre de la parcelle. Chaque champ a son propre décalage. Le vent fait onduler les rangs, deux paysans travaillent en lisière et le rotor du moulin tourne au-dessus des meules. L’épouvantail garde le blé ouest, en (−18,55 / −27,03). [Quartier agricole à maturité](maquettes/quartier-cultures.png) · [Cycle filmé en accéléré ×4](maquettes/quartier-cultures.gif)

Les trois verrières agricoles sont en (−19,30 / −22,90), (−13,26 / −22,90) et (−2,95 / −26,01). Leurs nervures claires laissent lire les plantes, leurs reflets menthe et la brume du faîtage. La serre de fondation conserve sa feuille-enseigne et sa fiche de production. Ses feuillages et sa condensation suivent la mise en marche ou l’arrêt du poste.

Le cadrage de **Cité V** couvre l’école, les cultures au nord et les maisons au-delà du pont. La vue de quartier se resserre sur 14,4 unités avec le moulin entre les verrières. Sur le plan, cultures, moulin, fenêtres et verrières continuent à évoluer à six mises à jour par seconde. La circulation de rue se repose à cette distance. Le mode éco fige la pose et la teinte des cultures. [Plantations](cultures.gd) · [Verrières](serres.gd) · [Fenêtres habitées](logements.gd)

### Cadastre

Centres dans le plan Godot (X / Z), nord vers −Z. L’emprise type mesure 2,37 × 1,96. La façade de référence regarde +Z. Un seuil en pierre raccorde la porte au bord de la rue. Les clés et paliers reprennent la partie `db0becf`. [Coordonnées exécutées par la scène](plan.gd)

| Identifiant | Centre X / Z | Rang | Façade | Fonction dans la démo |
|---|---|---:|---|---|
| academie | 0 / −3,72 | I | Sud | École sur le parvis |
| futaie | −2,20 / 3,58 | I | Sud | Futaie de fondation |
| serre | −2,20 / 7,00 | I | Nord | Serre lunaire |
| atelier | 2,20 / 3,58 | I | Sud | Atelier d’alchimie |
| clos | 2,20 / 7,00 | I | Nord | Jardin des simples |
| rives | −10,20 / 3,58 | II | Sud | Carrière des Rives d’Argent |
| porte | 14,00 / 0,96 | II | Sud | Comptoir sur la place marchande |
| belvedere | 18,90 / 5,29 | II | Ouest | Maison de marchand |
| remparts | −17,71 / 10,10 | III | Est | Forge des Remparts |
| estacade | −20,00 / 18,29 | III | Sud | Scierie de l’Estacade |
| halles | 11,90 / 9,38 | III | Nord | Grenier des Halles |
| bosquet | −10,80 / −23,29 | IV | Nord | Bibliothèque au bord des cultures |
| coteau | 10,20 / −17,71 | IV | Sud | Observatoire du Coteau |
| hauts | −9,00 / 36,71 | V | Nord | Maison des Hauts-du-Val |
| tours | 10,50 / 33,29 | V | Sud | Maison du plateau des Tours |

### Rues et relief

| Voie ou place | Coordonnées au rang V | Largeur ou dimensions |
|---|---|---|
| Parvis des Veilleurs | Centre (0 / 0,03), fontaine (0 / 0,10), trois marches au nord | 5,90 × 3,98 |
| Rue des Lanternes | Axe X 0, du parvis à Z 35,67. Le pont est sur cet axe. | 1,72 |
| Traverse de la Futaie | Z 5,29, de X −22,50 à la place du marché à X 10,50 | 1,34 |
| Place du marché | Angle nord-ouest (10 / 2), angle sud-est (17,85 / 8,25) | 7,85 × 6,25 |
| Boucle des Forges | X −16 et −21,94 entre Z 5 et 20. Retours aux Z 13 et 20. | 1,34 et 1,12 |
| Rue des Halles | Z 13 de X −22,50 à 14,86. Remontée au marché par X 14,16. | 1,34 à 1,41 |
| Chemin des Cultures | X −6 jusqu’à Z −25, traverse vers X −18,80 puis chemin X −14 vers Z −32 | 1,10 à 1,24 |
| Boucle du Coteau | Traverses Z −16 et −8 reliant X −6 à la descente du marché en X 15,50 | 1,20 à 1,34 |
| Ceinture des quais | Axe Z 20, depuis l’Estacade jusqu’à X 24,46. Retour par X 23,79 au passage du marché (Z 7,06). | 1,34 et passage de 0,96 |
| Rue des Hauts | Z 35, de X −15,40 à 18,45. Deux rangées de portes tournées vers la voie. | 1,34 |

Une porte de 0,34 unité donne l’échelle. Les pavés font 0,30 × 0,23, soit près de six rangs en travers d’une rue secondaire. Sur les places, des dalles de 0,37 × 0,33 posées en diagonale dégagent le centre. La bordure de 0,13 s’interrompt à chaque intersection et aux seuils. Le shader atténue les joints avec le recul. Le relief s’abaisse sur les berges et ménage un tablier horizontal au franchissement. [Rue en gros plan](maquettes/rue.png) · [Comparaison avec la capture du joueur](maquettes/avant-apres.png) · [Géométrie des voies](paysage.gd)

### Voile, chantiers et sauvegardes

Chaque palier ouvre des îlots **et leurs corridors d’accès**. Les ouvertures successives donnent 4, 7, 10, 12 puis 14 lots accessibles. Le shader du voile épouse le relief et reçoit les rectangles d’ouverture de la scène. Les bornes à cadenas signalent le prochain palier, puis la brume se retire complètement au niveau V. Le parvis garde la même position à chaque extension. [Quatre états sur la même parcelle](maquettes/quatre-etats.png)

| État | Indice visible depuis la rue | Action |
|---|---|---|
| Verrouillée | Borne et cadenas en laiton dans la brume | Consulter le rang requis |
| Constructible | Sol préparé, piquets, cordeau et panneau | Lancer un chantier |
| Chantier | Socle, échafaudage contreventé, platelages, échelle et bois livré | Livrer le bâtiment |
| Bâtie | Façade de métier, fondation et seuil tournés vers la rue | Inspecter et améliorer de I à V |

Pour le portage, lire le niveau réel, le chantier et l’affectation du lot depuis `World`. Une ancienne partie peut posséder un lot occupé au-delà du rang courant. Reprendre le résultat de `World.lot_unlocked()` et découvrir alors la parcelle ainsi que son chemin jusqu’au réseau actif. Le choix économique du joueur et la clé historique de la carrière sont conservés. [Lots d’intégration](TICKETS.md)

## Architecture et matière

Le dessin part d’une masse et d’une pièce que l’on reconnaît au-dessus des toits. Chaque modèle croît aussi en largeur et en hauteur. À distance, le grand conduit rouge, la nef menthe et la roue de la scierie restent distincts. En se rapprochant, on découvre l’enclume, les plantes et le bois empilé. Les deux colonnes du catalogue montrent les vrais modèles dans la même pose. [Catalogue portrait](maquettes/catalogue.png) · [Planche haute définition](catalogue-hd.png)

| Famille et dominante | Silhouette et signe dès I | II | III | IV | V |
|---|---|---|---|---|---|
| Académie, ardoise et calcaire | Tours, horloge à deux cadrans et vitraux | Tourelle et vitrail latéral | Tourelle et vitrail opposés | Tourelle et horloge secondaire | Quatrième tourelle, bannières |
| Maison, ocre et sauge | Pignon à colombages, volets, jardinet et pot | Auvent rayé | Appentis et balcon de cour | Lucarne et balcon fleuri du pignon | Fanion |
| Futaie, vert sapin | Scie passe-partout, grumes à bouts blonds, abri entre les arbres | Sapin et grume supplémentaires | Billot et hache | Bois débité en réserve | Potence |
| Scierie, bois blond | Moulin de charpente, roue à aubes et planches | Grume engagée | Treuil | Débit sur tasseaux | Séchoir surélevé |
| Serre, menthe opaline | Nef vitrée cintrée, nervures de bronze et plantes | Lanterneau | Châssis de ventilation levé | Pots sur trois banquettes | Girouette en feuille |
| Atelier, cuivre et turquoise | Abri ouvert à un pan, établi, outils et alambic | Col de condensation | Second établi côté cour | Fioles sur le banc | Lanterneau vitré |
| Forge, brique rouge | Four lumineux traversant, cheminée large et enclume | Râtelier de lingots | Auvent de travail | Soufflet | Couronnement du conduit |
| Marché, framboise et crème | Halle ouverte à deux versants rayés, fruits, comptoirs et caisse | Caisse empilée | Fanions | Balance à plateaux | Pavillon rayé supérieur |
| Jardin, vert tendre et rose | Couches plantées et treillage | Pot fleuri | Grimpantes | Toile sur treille | Lanterne |
| Carrière, gris minéral | Front à gradins, grue à poulie et blocs équarris | Caisse d’outils | Wagonnet | Grue rehaussée | Abri du tailleur |
| Grenier, miel | Silos à ouïes et barriques | Caisse | Monte-charge | Auvent de chargement | Silo supplémentaire coiffé |
| Observatoire, indigo et laiton | Coupole et lunette inclinée | Lanterne | Objectif élargi | Anneau méridien | Cristal |
| Bibliothèque, prune | Rotonde octogonale surmontée d’un livre ouvert | Lutrin extérieur | Rayonnages latéraux | Lanternes de lecture | Couronne de fleurons |

Les façades habitables ont un socle de pierre, des encadrements en relief et des retours de menuiserie sur cour. Les rangs d’ardoises, gouttières, consoles de balcon, bois de charpente et auvents sont en géométrie à faces nettes. Les réserves de bois et de métal s’installent du côté de la livraison. Le commerce garde ses étals ouverts vers les passants. [École et savoirs](maquettes/catalogue-savoirs.png) · [Habiter et échanger](maquettes/catalogue-bourg.png) · [Métiers](maquettes/catalogue-metiers.png) · [Cultures](maquettes/catalogue-cultures.png)

Les comparatifs isolent la maison, la serre et la forge au niveau IV, sous un angle et un éclairage communs. La planche de l’alchimiste suit un seul atelier du niveau I au V. [Maison avant/après](maquettes/avant-apres-maison.png) · [Serre avant/après](maquettes/avant-apres-serre.png) · [Forge avant/après](maquettes/avant-apres-forge.png) · [Atelier I–V](maquettes/atelier-niveaux.png)

**Palette et éclairage.** Calcaire `#C4B498`, assise `#817F7D`, ardoise `#40526C`, chêne `#71554E`, laiton `#C9A477`. L’ambiance bleu gris `#AFB9D1` (0,61) garde les faces à l’ombre lisibles. La directionnelle mauve `#DFCEDC` (0,54) dessine les volumes. Deux lumières ambre de portée 2,2 soulignent le perron et une lanterne. Les autres fenêtres, lanternes et bouches du four utilisent l’émission du matériau commun. La brume de profondeur recule avec la caméra. Le verre des lanternes varie doucement et la fumée s’éclaircit en dérivant au-dessus des conduits. [Direction artistique du jeu](../docs/direction-artistique.md)

**Modèles à produire pour l’intégration.** Cuire les 65 variantes de la table, le kit de chantier et les bornes, puis les modules de voirie, les culées, les rangées de maisons avec cour, les étals, les fours, la grue, le moulin, les champs et la porte des Hauts. Réemployer le château, la fontaine et la verrière de `city_architecture.gd`. Les sources de modèles, de finitions et de quartier se trouvent dans [parcelles.gd](parcelles.gd), [details_bourg.gd](details_bourg.gd) et [faubourgs.gd](faubourgs.gd).

### Reconnaître ce que l’on peut toucher

Une enseigne en volume coiffe chacun des treize modèles jouables. Une hache sur le séchoir de la futaie, une feuille sur la serre, un flacon turquoise sur l’atelier, une enclume sur potence à la forge et une balance sur les halles marchandes répètent la couleur du bâtiment. La maison améliorable porte une clef en laiton. Les maisons de décor ont des faîtages nus, des enduits de terre et des ardoises grisées. Leurs corniches sont plus basses et leurs cours silencieuses laissent voir les portes des bâtiments jouables depuis la rue.

La parcelle garde son seuil. Le modèle de métier passe d’un facteur vertical de 1,27 au niveau I à 1,59 au niveau V, avec une croissance horizontale plus modeste pour préserver la chaussée. Le volume de sélection englobe la géométrie réelle du bâtiment, enseigne comprise. Toucher la cheminée ou le flacon ouvre la même fiche que toucher le seuil. [Enseignes modélisées](enseignes.gd) · [Comparaison des treize familles](catalogue-hd.png)

### Habitants, métiers et chantiers

| Ce qui se voit | Fonctionnement du prototype |
|---|---|
| Élèves en pèlerine, habitants en tablier et charretier | Les instantanés représentent 4, 12, 32 et 192 habitants, pour 2, 4, 9 et 16 acteurs au maximum. Le charretier compte dans ce total. Les départs, retours, changements de pas et arrêts aux portes sont décalés. |
| Charrette chargée | Dès que la population et les bâtiments le permettent, elle partage la chaussée avec les piétons. Ses roues tournent selon la distance parcourue. À la fondation, les premiers habitants restent sur le parvis. |
| Production | La scie tourne à la futaie. La serre pulse sous ses nervures. L’alambic fume, le tailleur lève sa charge et le forgeron frappe un lopin qui étincelle. Le moulin de la scierie et sa roue au quai suivent l’activité de l’Estacade. |
| Autres métiers | La balance du marché oscille, le sac du grenier monte, les abeilles visitent le jardin, une page du lutrin se tourne et l’alidade de l’observatoire pivote. La commande de pause se trouve dans la fiche de ces onze adresses de métier. |
| Chantier | Au rang III, le Clos des Lanternes est en travaux. Un ouvrier martèle près de l’échafaudage pendant qu’un palan monte et descend un paquet de planches. L’animation de chantier disparaît à la livraison. |
| Rive, fontaine et jardins | Les gouttes retombent dans le bassin. Quelques oiseaux passent, des rameaux fléchissent près du parvis et les lanternes vacillent. Les volutes domestiques suivent leur propre rythme. |

Le prototype accepte une population numérique et un état de production par site. Les valeurs des instantanés sont des données de démonstration. Au raccord au jeu, utiliser `World.population`, `World.worker_assignments()`, la production effective et les chantiers reçus de la simulation. Suspendre un métier ferme ses trajets de travail, arrête son outil et conserve le bâti. Le mode éco, « Réduire les animations », la mise en veille du rendu et le passage en arrière-plan arrêtent l’horloge d’ambiance. Depuis la carte, revenir dans une rue relance les trajets et gestes de métier. [Circulation](habitants.gd) · [Métiers et ambiance](animations_metiers.gd)

## Rendu mobile et mesures

Les couleurs et le masque d’émission sont portés par les sommets. Une famille bâtie occupe une surface et partage le matériau de toutes les autres. Le sol, la rivière, le voile et les chaussées conservent leurs matériaux propres. Une modification de bâtiment recuit sa parcelle. Un nouveau rang reconstruit les rues et les fronts de quartier.

| Échelle | Géométrie et visibilité |
|---|---|
| Rue, jusqu’à 17 unités en reculant | Détails complets. Décor et rues assemblés par secteurs de 10 unités. Les emprises statiques sont testées contre le volume de la caméra avant le rendu et les ombres. |
| Quartier, de 17 à 26 | La verrière, la cheminée, les grands auvents et les toits restent. Les petites pièces passent au modèle réduit. Les secteurs décoratifs cessent de projeter des ombres. |
| Plan, au-delà de 26 | Modèles réduits regroupés par matériau dans des secteurs de 32 unités, préparés au premier recul. Ombres directionnelles coupées. Le retour au niveau précédent se fait à 22 puis 15,5 pour éviter les oscillations. |

Le terrain proche compte 48 tuiles, prolongées par quatre bandes de relief lointain. Le GPU découpe les secteurs traversés par le bord de l’écran. La circulation teste la visibilité de chaque trajet puis de chaque silhouette. Les postes de travail et les éléments d’ambiance testent le champ avant le calcul des poses. Trois lots MultiMesh opaques partagent les pièces d’animation et un quatrième reçoit la fumée translucide. Les roues et les corps utilisent des transformations simples, sans physique. Les poses sont échantillonnées à 24 Hz en vue fixe, la visibilité est réévaluée au déplacement de la caméra. Les logements sont cuits une fois par rang et réunis par secteur et par seuil d’occupation. Les 71 groupes du rang V conservent leurs maillages quand la population varie. Le recensement commute les lots de rue et de plan, ainsi que les fenêtres correspondantes. À la livraison d’une parcelle de jeu, le cache de plan est invalidé. [Assemblage des maillages](assemblage.gd) · [Visibilité et changement de détail](visibilite.gd)

| Godot 4.7.2, GL Compatibility, 430 × 932 | Fondation | Trois bâtiments | Bourg III | Cité V | Plan V | Marché | Forges | Cultures |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Appels par image | 75 | 83 | 129 | 106 | 118 | 106 | 97 | 85 |
| Primitives soumises, toutes passes | 41 304 | 51 790 | 58 366 | 128 867 | 135 173 | 78 670 | 46 092 | 53 934 |

Enveloppe visée à ce format avec le HUD de démonstration : 150 appels et 150 000 primitives. Sur RTX 2080, VSync désactivée, les 300 intervalles stabilisés du plan donnent une médiane de 2,95 ms et un P95 de 3,83 ms. Sur 300 images en déplacement, entre le parvis, les Forges, les Cultures, le marché, les Hauts et l’école, la médiane est de 5,31 ms, le P95 de 6,84 ms et le P99 de 8,53 ms. Les pics du trajet atteignent 142 appels et 132 988 primitives. Au rang V, les changements 160 ↔ 192 habitants ont pris 1,22 à 1,53 ms de CPU dans la scène graphique. Le passage 32 ↔ 192 est resté sous 3,1 ms dans cet essai. Les coûts de cuisson des nouveaux quartiers et du premier passage en carte restent à mesurer séparément des images stabilisées.

La cible sur iPhone est de 60 i/s, soit 16,67 ms par image. Les tests de gestes et de sélection passent en fenêtres 430 × 932 et 390 × 844. La mesure thermique, la mémoire et le temps GPU restent à relever sur appareil avec le HUD de production. Le prototype lit le mode de repos du moteur et propose un interrupteur tactile. Le suivi automatique du réglage Batterie d’iOS relève du portage natif.

### Reproduire les captures et la recette

Depuis la racine du worktree, en PowerShell. Le pilote Dummy garde tous les lancements silencieux. L’option de projet `--serve` court-circuite la musique.

```powershell
$godot = 'C:\Users\gilge\AppData\Local\Temp\Pandagart-Godot\Godot_v4.7.2-stable_win64_console.exe'
& $godot --audio-driver Dummy --headless --path . --import
& $godot --audio-driver Dummy --path . --resolution 430x932 res://ville/prototype.tscn -- --serve
& $godot --audio-driver Dummy --path . --resolution 430x932 res://ville/prototype.tscn -- --serve --captures-ville
& $godot --audio-driver Dummy --path . --resolution 430x932 --script res://ville/capture_vie.gd -- --serve "--images-animation=$env:TEMP/ville-sequence-rue"
& $godot --audio-driver Dummy --path . --resolution 430x932 --script res://ville/capture_vie.gd -- --serve --cultures "--images-animation=$env:TEMP/ville-sequence-cultures"
& $godot --audio-driver Dummy --path . --script res://ville/catalogue.gd -- --serve
& $godot --audio-driver Dummy --path . --resolution 430x932 --disable-vsync --script res://ville/verifier.gd -- --serve --modeles-ville --mesurer-ville
& $godot --audio-driver Dummy --path . --resolution 390x844 --script res://ville/verifier.gd -- --serve --reduce-motion
```

Le dossier `maquettes/` contient 28 PNG en 430 × 932. Seize vues du moteur sont complétées par cinq planches de catalogue et sept comparaisons ou séquences. Le GIF de rue comprend 105 photogrammes sur 7 secondes. Le GIF agricole en comprend 180 sur 12 secondes et montre un cycle complet de 48 secondes. Le catalogue HD de 1 720 × 3 728 est livré à côté du prototype.
