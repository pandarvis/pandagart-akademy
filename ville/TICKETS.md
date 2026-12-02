# Intégrer le bourg des Lanternes

Le prototype et ses images sont dans `ville/` à partir de la révision `db0becf`. La scène s’ouvre seule. Les instantanés, boutons de livraison immédiate et montées de niveau manuelles servent à la revue. Les lots suivants décrivent le raccordement au jeu.

## 1 · Remplacer le tracé et asseoir les parcelles

**Fichiers** — `scripts/city_layout.gd`, `scripts/city_stage.gd`. Reprendre les coordonnées de `ville/plan.gd` et les assemblages de `ville/paysage.gd` et `ville/faubourgs.gd`.

- Conserver les clés de sites utilisées par les sauvegardes. Donner à chaque site un centre, un axe de façade, une emprise, un seuil et un segment de desserte.
- Remplacer les segments rayonnants par le parvis, la grande rue, la place marchande, la boucle des Forges, les chemins de culture et la rue des Hauts. Poser les seuils dans les interruptions de bordure. Réserver les trois marches au parvis et les parapets au franchissement de la rivière.
- Placer le moulin et les huit champs sur la rive nord-ouest, les fours et la grue au quai, la porte et les jardinets au sud du pont. Cuire les façades de décor par secteur et vérifier les emprises des cours et des seuils. Les 14 adresses jouables et les fronts de maisons de décor ont des rôles distincts.
- Calculer les longueurs ouvertes à partir des lots accessibles. Tirer une desserte ponctuelle jusqu’à tout lot occupé au-delà du niveau courant dans une ancienne partie.

**Recette** — À chaque niveau I à V, partir du perron et rejoindre chaque porte ouverte en restant sur la chaussée ou le parvis. Vérifier les intersections, raccords de seuil et culées au zoom maximal. Comparer les cadres de fondation et de grande ville aux PNG.

## 2 · Porter le kit de matériaux et les silhouettes

**Fichiers** — `scripts/city_architecture.gd`, `scripts/city_stage.gd`, `scripts/city_palette.gd`. Sources de travail dans `ville/details_bourg.gd`, `ville/enseignes.gd`, `ville/atelier_modele.gd`, `ville/parcelles.gd`, `ville/assemblage.gd` et `ville/pavage.gdshader`. Prévoir les modules d’art sous `assets/ville/`.

- Garder le château, la fontaine et la verrière du jeu. Reprendre la halle rayée du prototype pour le comptoir. Partager le kit de bardages, ardoises, vitrages et pièces de laiton. Cuire les modules métier I à V du prototype et reprendre leurs ancrages de façade.
- Cuire les surfaces statiques par matériau et par secteur. Un seuil, une porte et les fenêtres de cour doivent rester visibles aux quatre orientations de façade. Les 13 familles ont chacune une dominante, une silhouette et un signe de métier dès I, qui s’enrichissent à chaque rang. Contrôler à l’aveugle l’alambic, l’enclume, la scie, la roue et les étals à la distance de rue. Utiliser le [catalogue I et V](catalogue-hd.png) comme référence.
- Installer la source chaude du perron et celle d’une lanterne. Employer le verre émissif pour les fenêtres éloignées. Respecter les palettes de progression existantes en gardant la valeur des chaussées distincte de celle des façades.

**Recette** — Comparer [le gros plan](maquettes/rue.png) et [l’atelier I à V](maquettes/atelier-niveaux.png) avec une même caméra. À chaque amélioration, reconnaître l’ajout de volume en masquant le HUD. Prendre pour références de détail les trois comparatifs à lumière identique de la [maison](maquettes/avant-apres-maison.png), de la [serre](maquettes/avant-apres-serre.png) et de la [forge](maquettes/avant-apres-forge.png). Rejouer `ville/verifier.gd` avec `-- --serve --modeles-ville` pour contrôler les 65 variantes et le matériau partagé. Les appentis, étals et toitures gardent le passage libre.

## 3 · Brancher les états sur la partie en cours

**Fichiers** — `scripts/screens/city_screen.gd` pour `sync_stage()`, `scripts/city_stage.gd` pour `synchronize()` et la sélection, `scripts/valley_fog.gdshader` pour les clairières. Relire les contrats de `scripts/world.gd` et `scripts/city_actions.gd`.

- Lire les niveaux des bâtiments de fondation, les affectations réelles des lots, les travaux actifs et `World.lot_unlocked()`. Employer `World.available_buildings()` pour la liste de choix. Les nouvelles silhouettes de maison et de forge peuvent habiller les services et dépendances existants. La création d’un nouvel ordre économique relève d’un ticket de règles distinct.
- Déclencher le chantier sur confirmation du modèle. En vallée, attendre l’instantané accepté. Au rechargement, reconstituer l’échafaudage, le niveau et les accès. Les états du laboratoire servent de références visuelles.
- Une borne signale chaque site de l’anneau suivant. Révéler les voies avec les îlots, puis retirer le voile au dernier niveau. Placer un seul cartouche guidé à la fondation.
- Invalider uniquement les emprises dont le modèle change. Pour un déblocage, préparer les nouveaux modules hors de l’image de transition si leur coût dépasse le budget.

**Recette** — Rejouer les quatre états sur une même adresse, puis une partie ancienne avec construction active. Tester ordre refusé, reprise après absence et livraison reçue à deux clients. Contrôler que la carrière des Rives et les anciens choix de construction restent desservis. [Référence des quatre états](maquettes/quatre-etats.png)

## 4 · Intégrer les gestes, le feuillet et le cadre portrait

**Fichiers** — `scripts/city_stage.gd`, `scripts/screens/city_screen.gd`, `scripts/interface_shell.gd`, `scripts/safe_area.gd`. S’appuyer sur les volumes de sélection de l’architecture et les coordonnées projetées par la caméra.

- Cadrer la fondation sur le perron, la place et les quatre emprises. Offrir un retour au parvis depuis le bandeau, un plan dézoomé et quatre raccourcis vers les quartiers ouverts. Le plan complet cible (0 / 0,2 / 1,8) à 58 unités de largeur. Mémoriser le cadrage manuel lors d’un aller-retour sur un autre écran.
- Accrocher le sol pendant le glissement, conserver le centre du pincement, annuler le toucher après un déplacement de 7 unités du canvas. Amortir la vitesse au lâcher et ramener doucement la caméra à ses limites. Recevoir la fin du geste même au-dessus du HUD. Respecter le mouvement réduit et garder le feuillet disponible au toucher.
- Raccorder le bandeau et les cinq onglets de production à l’audit UI. Réserver les 48 points du dock et les marges sûres. Recalculer le centre visible aux deux crans du feuillet. Rendre un site exigu accessible via la liste de noms en cas d’ambiguïté.

**Recette** — Vérifier à 430 × 932 et 390 × 844. Avec et sans feuillet, sélectionner les emprises voisines, viser la porte de l’Académie, pincer, déposer un doigt, poursuivre le glissement et revenir à la vue d’ensemble. Vérifier les gestes iOS au bord inférieur.

## 5 · Raccorder habitants et production

**Fichiers** — `scripts/city_stage.gd`, `scripts/screens/city_screen.gd`, `scripts/game.gd` et le point d’entrée natif de l’export iOS. Références dans [habitants.gd](habitants.gd), [animations_metiers.gd](animations_metiers.gd) et [prototype.gd](prototype.gd).

- Reprendre les trois verrières du nord et les huit champs de `ville/serres.gd` et `ville/cultures.gd`. Utiliser l’horloge d’ambiance pour le cycle de 48 secondes, le vent, les phases des paysans et les ailes du moulin. La pousse est une animation de décor. La serre de fondation continue de dépendre de l’état du poste de production.
- Alimenter les façades occupées depuis `World.population` et les paliers d’Académie. Cuire les logements par seuil et secteur à l’import. Conserver les fenêtres en un MultiMesh et commuter les lots de carte quand la population varie. Tester une partie qui passe de 32 à 192 puis à 64 habitants à rang constant, les maisons conservées restent à leur ancienne adresse. [Croissance des Hauts](maquettes/croissance-residentielle.png)
- Alimenter la densité depuis `World.population`, les destinations depuis `World.worker_assignments()` et les signes de travail depuis la production effective. La mise en pause manuelle de la fiche du prototype simule ces transitions. Les passants sont des représentations de la population.
- Désactiver la roue cuite de la scierie lorsque sa roue mobile est présente. Raccorder les pivots de scie, hotte, enclume, poulies, fontaine et verrière aux modèles livrés. Conserver les accessoires fixes au repos et retirer étincelles, fumée et gouttes à l’arrêt. À la livraison du chantier, retirer ouvriers et palan.
- Passer la préférence de mouvement du système, le mode de repos du moteur et le signal natif du mode économie iOS à la couche d’ambiance. Couper toutes les animations en arrière-plan et en économie d’énergie. Sur le plan général, conserver à six mises à jour par seconde les seules animations de paysage, moulin, cultures, vitrages et fenêtres. Garder la navigation et la sélection disponibles quand la rue est au repos.
- Vérifier le sens de marche, les arrêts aux portes, le changement de voie, les effets derrière les toits et l’absence de mouvement hors champ. Rejouer une affectation retirée puis restaurée. Les modèles et enseignes restent reconnaissables en économie d’énergie.

**Recette** — À Bourg III, suivre la charrette, observer la scie et le chantier, suspendre puis reprendre l’alchimie. Dans les Forges, regarder le marteau tomber avec les étincelles. Vérifier la roue de l’Estacade après une livraison, puis passer sur le plan. [Rue vivante en 7 secondes](maquettes/rue-vivante.gif) · [Frappe sur l’enclume](maquettes/forge-en-activite.png)

## 6 · Qualifier la livraison mobile

**Fichiers** — `tests/ui_city_test.gd`, `tests/city_progress_test.gd`, `tests/support/city_fixture.gd`. La recette autonome de référence se trouve dans `ville/verifier.gd`. Ajouter les captures de l’export réel aux preuves du ticket.

- Rejouer la fondation et les seuils successifs. Vérifier que le clic sur un lot de la dernière rangée atteint la bonne fiche. Vérifier les quinze identifiants, les transitions chantier/livraison et le retour à la capitale.
- Porter les trois distances de détail et le rejet hors champ de `ville/visibilite.gd`. Cuire les variantes réduites et les lots de 10 et 32 unités lors de l’import. Préparer la nouvelle carte lors de la livraison d’un chantier et profiler son premier affichage. Vérifier les ombres aux bords d’écran et les quatre repères de quartier.
- Sur iPhone, enregistrer les temps d’image pendant une vue fixe au niveau V, un glissement continu, un pincement et une ouverture d’anneau. Distinguer CPU, GPU, mémoire résidente et pic de reconstruction. Mesurer après échauffement avec la scène de jeu et son HUD.
- Viser 60 i/s et un P95 de 16,67 ms en navigation. En cas de dépassement GPU, examiner d’abord l’atlas d’ombres, la surface du voile en transparence et les groupes de végétation. En cas de pic CPU à la livraison, sortir la cuisson des maillages du chemin de synchronisation.
- Refaire le parcours avec « Réduire les animations ». Contrôler les silhouettes et les états avec les promeneurs et la fumée au repos.

**Preuves déjà disponibles** — Les seize vues du moteur et douze planches font 430 × 932. Les deux GIF contiennent 105 et 180 photogrammes. Le second permet de vérifier en douze secondes un cycle complet des champs. [Quartier agricole animé](maquettes/quartier-cultures.gif) Le catalogue HD mesure 1 720 × 3 728. La recette bureau injecte de vrais événements dans le viewport pour le chantier, la montée de niveau, les onglets, le pincement, le retour Académie, le bouton Plan et le voyage vers les Hauts. Le banc de défilement parcourt cinq trajets à travers la cité. Les compteurs de rendu par scénario et les temps du banc PC figurent dans [la proposition](PROPOSITION.md). La validation sur appareil et le raccordement aux commandes réelles sont les critères de sortie de l’intégration.
