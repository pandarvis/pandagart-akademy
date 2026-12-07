extends RefCounted
## Livret de la première partie et textes du Grimoire.

const World = preload("res://scripts/world.gd")
const Valley = preload("res://scripts/valley_session.gd")
const WarMap = preload("res://scripts/war_map.gd")
const Format = preload("res://scripts/ui_format.gd")

const HELP := "Aide"
const BOOK := "Grimoire"
const BACK := "Retour"
const CLOSE := "Revenir au jeu"
const SETTINGS := "Réglages du guide"
const GUIDED_SKIP := "Passer le tutoriel"
const GUIDED_RESTART := "Revoir le tutoriel"
const GUIDED_NEXT := "Continuer"
const GUIDED_OPEN_PLOT := "Ouvrir la parcelle"
const GUIDED_OPEN_CELL := "Ouvrir la case"
const BUILDING_TIPS := {
	"academie": ["Académie", "Son niveau II ouvre un deuxième chantier. Vous y formez aussi vos héros et vos troupes."],
	"futaie": ["Camp de bûcherons", "Les bûcherons rapportent du bois pour les chantiers. Un habitant prend le premier poste dès l’ouverture."],
	"serre": ["Serre lunaire", "Les habitants y cultivent des herbes et préparent des repas pour la cité."],
	"jardin": ["Jardin des simples", "Ce jardin produit des herbes et des repas quand des habitants y travaillent."],
	"carriere": ["Carrière de pierre-lune", "Les tailleurs y récoltent la pierre pour vos chantiers."],
	"caserne": ["Caserne", "Ses instructeurs accélèrent le recrutement des soldats et la formation des mages."],
	"marche": ["Marché des Halles", "Les étals rapportent des écus. Touchez le bâtiment pour gérer vos routes commerciales."],
	"atelier": ["Atelier d’alchimie", "Les alchimistes y affinent les cristaux de magie brute."],
	"scierie": ["Scierie du Val", "Les scieurs débitent du bois pour la cité."],
	"observatoire": ["Étude des astres", "Les habitants y recueillent des cristaux."],
	"mur": ["Mur d’enceinte", "Ses sentinelles rapportent des cristaux supplémentaires de vos expéditions."],
	"grenier": ["Grenier enchanté", "Ses glyphes augmentent la production d’herbes de la cité."],
	"bibliotheque": ["Bibliothèque des arcanes", "Ses archives accélèrent les travaux de l’Académie et le recrutement des héros."],
	"infirmerie": ["Infirmerie", "Les soigneurs réduisent le coût en herbes de vos expéditions."],
	"ecurie": ["Écurie", "Ses montures raccourcissent les voyages des caravanes et des mages."],
}
const DIPLOMACY_TIP := ["Diplomatie", "Suivez vos relations, les guerres et les blocus. Touchez une cité pour traiter avec elle ou lui verser des écus."]
const RESOURCE_TIPS := {
	"bois": ["Bois", "Les bûcherons remplissent le stock au fil du temps. Le nombre du haut indique la quantité en réserve."],
	"herbes": ["Herbes", "La Serre lunaire et le Jardin des simples cultivent les herbes. Vous les utilisez pour les chantiers et les expéditions."],
	"cristaux": ["Cristaux", "Les cristaux servent notamment à agrandir l’Académie. L’Atelier d’alchimie en produit."],
	"pierre": ["Pierre", "La carrière et les gisements de la carte fournissent la pierre de vos chantiers."],
	"ecus": ["Écus", "Les marchés et les routes commerciales rapportent les écus de la cité."],
	"vivres": ["Champs de la capitale", "Les champs nourrissent vos premiers habitants. Pour grandir, construisez jardins et serres."],
	"fer": ["Fer", "Faites travailler des habitants sur un gisement de fer rattaché à votre cité."],
	"essences": ["Essences", "Les gisements de la carte fournissent des essences rares pour les recherches et la forge."],
	"population": ["Population", "Ce nombre compte les habitants de la cité. « 1,2 k » veut dire 1 200."],
	"troupes": ["Troupes", "Ce nombre indique les soldats de votre cité. « 1,2 k » veut dire 1 200."],
}
const GUIDED_STEPS := {
	"stock": ["Vos réserves", "Les chiffres du haut montrent vos stocks. Touchez le bois pour voir combien vous en avez et ce qui rentre chaque heure."],
	"stock_close": ["Récolter les ressources", "Les habitants remplissent les réserves en travaillant. « 1,2 k » veut dire 1 200."],
	"camp": ["Camp de bûcherons", "Le camp fournit le bois pour vos chantiers. Touchez sa parcelle."],
	"build_camp": ["Construire le camp", "Lancez les travaux. Un habitant prend le premier poste dès l’ouverture."],
	"camp_close": BUILDING_TIPS["futaie"],
	"wait_camp": ["Travaux en cours", "La cité termine son chantier. Le Camp de bûcherons vient ensuite."],
	"wait_serre": ["Le camp est en chantier", "La Serre lunaire vient ensuite. Le bois commence à rentrer dès la livraison du camp."],
	"serre": ["Serre lunaire", "Pour nourrir les nouveaux habitants et faire pousser des herbes, ouvrez la parcelle de la Serre lunaire."],
	"build_serre": ["Construire la serre", "Lancez le chantier de la Serre lunaire. Elle produit des repas et des herbes."],
	"serre_close": BUILDING_TIPS["serre"],
	"jardin": ["Jardin des simples", "Touchez la parcelle du Clos des Lanternes pour découvrir le jardin."],
	"jardin_close": BUILDING_TIPS["jardin"],
	"wait_camp_ii": ["Travaux en cours", "Vous pourrez agrandir le Camp de bûcherons dès la fin du chantier."],
	"camp_ii": ["Plus de bois", "Retournez au Camp de bûcherons pour le passer au niveau II."],
	"build_camp_ii": ["Agrandir le camp", "Le niveau II donne plus de place aux bûcherons. Touchez « Améliorer le Camp de bûcherons »."],
	"camp_ii_close": BUILDING_TIPS["futaie"],
	"wait_academy": ["Travaux en cours", "L’Académie II ouvre la suite du parcours."],
	"academy": ["Académie", "L’Académie ouvre de nouveaux quartiers et forme vos héros. Touchez son bâtiment."],
	"build_academy": ["Académie II", "Maëlys et ses gardes rejoindront la cité à la fin du chantier. L’Académie II ouvre un deuxième chantier."],
	"academy_close": BUILDING_TIPS["academie"],
	"wait_pillagers": ["Maëlys et ses gardes", "Vous pouvez maintenant mener deux chantiers à la fois. Les pillards apparaîtront sur une case voisine."],
	"map": ["Territoires", "Ouvrez la carte pour voir les terres autour de votre capitale."],
	"pillagers": ["La case voisine", "Touchez la case indiquée pour ouvrir sa fiche. C’est ici que vous voyez qui tient le terrain."],
	"fight": ["Chasser les pillards", "Les pillards bloquent le rattachement de la case. Ouvrez la préparation du combat."],
	"send": ["Envoyer la troupe", "Maëlys et les gardes sont prêts. Touchez « Engager le combat » pour les envoyer."],
	"return_battle": ["Reprendre l’expédition", "Ouvrez les Expéditions pour retrouver votre troupe et le résultat du combat quand il sera terminé."],
	"wait_battle": ["Combat en cours", "Votre troupe est au combat. Le résultat apparaîtra à la fin de la bataille."],
	"battle_close": ["Le bilan du combat", "Lisez le résultat, puis revenez aux expéditions pour reprendre la route."],
	"claim_tile": ["Revenir sur la case", "Touchez la case indiquée pour voir comment l’ajouter aux terres de votre cité."],
	"claim": ["Rattacher la case", "Touchez « Rattacher à %s » pour ajouter cette case à vos terres. Vous pourrez exploiter son gisement s’il y en a un."],
	"read_fight": ["Chasser les pillards", "Sur la fiche d’une case occupée, « Chasser les pillards » ouvre la préparation du combat."],
	"read_claim": ["Rattacher une case", "Une fois la case libre, « Rattacher » l’ajoute aux terres de votre cité. Vous pouvez ensuite y exploiter ses ressources."],
	"close_sheet": ["Revenir au terrain", "Fermez la fiche pour retrouver la parcelle ou la case indiquée."],
	"return_city": ["Revenir en cité", "Touchez l’onglet Cité pour retrouver vos bâtiments."],
}
const REVIEW := "Voir le bilan du combat"
const SEE_RESULT := "Voir le résultat"
const FORM_GUARDS := "Formez %s gardes. Vous pouvez préparer Maëlys pendant leur formation."
const RETRY_LANTERNS := "Reformez votre troupe à l’Académie pour retenter les Lanternes."
const TRAIN_GUARDS := "Former des gardes"
const STAFF_GROVE := "Affectez un second habitant à la futaie pour financer les gardes."
const HERO_TIP := "Maëlys mènera votre troupe. Sa formation dure %s : touchez Former Maëlys, puis revenez quand elle est prête."
const WAIT_HERO := "Maëlys se prépare. Encore %s. Vous pouvez fermer le jeu et revenir."
const WAIT_GUARD := "Formation des gardes en cours · %s/%s prêts. Encore %s."
const RETURN_WORKER := "Touchez + à la futaie pour remettre l’habitant au travail."
const WAIT_WORK := "À la futaie, touchez − pour retirer des travailleurs, puis + pour les réaffecter. Vous pourrez répartir le travail de la même façon dans les autres bâtiments."
const SEE_FREE_PLOT := "Voir la parcelle libre"
const SEE_WORK := "Voir le chantier"
const CHOOSE_BUILDING := "Choisissez un bâtiment pour cette parcelle."
const BUILD_GREENHOUSE_HINT := "Construisez la Serre lunaire pour produire les repas qui feront grandir la cité."
const BUILD_GROVE_HINT := "Construisez la Futaie pour y ouvrir des postes."
const WAIT_WORK_AT := "%s en chantier · %s"
const ASSIGN_POST_HINT := "Affectez des travailleurs à ce bâtiment dans Population."
const RELEASE_POST_HINT := "Retirez des travailleurs dans Population, puis réaffectez-les."
const CLAIM_PENDING := "%s rejoint votre cité. Encore %s."
const CLAIM_FOLLOW := "Suivre le rattachement"
const CLAIM_HINT := "Ce terrain rejoindra votre cité dans environ %s."
const FIND_BORDER := "Choisissez d’abord une case libre qui touche vos terres. Repérez-la grâce à son point doré."
const MISSING_DEPOSIT := "Ce terrain n’est plus disponible. Retrouvez un gisement dans vos terres pour y affecter des travailleurs."
const RULES := "Comprendre le jeu"
const ORDERS := "Factions et ordres"
const HEROES := "Héros"
const UNITS := "Unités"
const RESOURCES := "Ressources"

# Identifiant, appel à l’action, conseil du professeur.
const LEGACY_STEPS := [
	["upgrade", "Voir la Futaie", "La futaie fournit votre bois. Touchez Améliorer pour en récolter davantage et ouvrir %s postes. Les travaux durent %s."],
	["assign", "Voir la population", "Touchez + à la futaie pour affecter des travailleurs aux postes libres."],
	["claim", "Voir la frontière", "Les points dorés signalent les terrains que votre cité peut gagner. Touchez Rattacher à %s pour ajouter celui-ci à vos terres."],
	["deposit", "Voir le gisement", "Ce terrain fournit %s. C’est son gisement. Touchez + pour affecter des travailleurs et récolter %s."],
	["research", "Voir les recherches", "Sous %s, touchez Rechercher. Dans %s, vos lieux de production de bois rapporteront %s %% de plus."],
	["recruit", "Voir les unités", FORM_GUARDS],
	["battle", "Aller aux Lanternes", "Maëlys et %s gardes sont prêts. Choisissez les %s gardes et engagez le combat. Les frappes sont automatiques. Vous pouvez revenir voir le résultat plus tard."],
	["caravan", "Voir la caravane", "L’autre cité recevra ce bois. Touchez + à côté de Bois, puis Envoyer. Le bois quitte votre réserve au départ."],
]
## Parcours des premières minutes (carnets « route » 2) : des objectifs à lire dans la
## Chronique et un contour discret sur l’action conseillée, rien qui dirige. Chaque
## étape se valide aussi sur l’état réel de la cité.
const STEPS := [
	["build_futaie", "Voir la Futaie", "La Futaie fournit le bois de la cité. Son chantier est très court."],
	LEGACY_STEPS[0],
	["academy", "Voir l’Académie", "Agrandissez l’Académie : au niveau II, de nouveaux venus rejoignent la cité."],
	["pillagers", "Chasser les pillards", "Des pillards campent près de la capitale. Envoyez Maëlys et vos gardes : le combat dure environ une minute."],
	["claim", "Voir la frontière", "Touchez Rattacher à %s pour ajouter la case libérée à vos terres."],
	LEGACY_STEPS[7],
]
const PILLAGERS_WAIT := "Votre Académie attend de nouveaux venus."
# Parcours d’ouverture des carnets commencés avant les premières minutes rapides.
const OPENING_V1_STEPS := [
	# « build_futaie » reste l’identifiant de la première étape dans les anciens carnets.
	["build_futaie", SEE_FREE_PLOT, CHOOSE_BUILDING],
	["assign", "Voir la population", "Touchez + à la futaie pour affecter des travailleurs."],
	["build_serre", "Voir la Serre lunaire", BUILD_GREENHOUSE_HINT],
	["claim", "Voir la frontière", "Touchez Rattacher à %s pour ajouter cette case à vos terres."],
	["deposit", "Voir le gisement", "Touchez + pour affecter des travailleurs à la récolte de ce terrain."],
	["research", "Voir les recherches", "Lancez l’étude Sylviculture des futaies."],
	["recruit", "Voir les unités", "Recrutez vos premiers gardes."],
	["battle", "Aller aux Lanternes", "Engagez le combat avec Maëlys et vos %s gardes."],
	LEGACY_STEPS[7],
]

const PAGES := {
	"city": ["La cité", "Touchez une parcelle pour construire ou un bâtiment pour l’améliorer. Chaque nouveau niveau de l’Académie révèle d’autres terrains. Pincez pour voir toute la cité ; un double toucher sur un endroit vide vous ramène à l’Académie. Le mode photo s’ouvre depuis ⚙, section Affichage."],
	"population": ["Population et logement", "Les blessés de retour entrent en capitale ou au bourg selon les places libres. Les autres attendent en convalescence. Chaque heure, la ville en accueille selon ses places et ses vivres. Elle dépense 1 repas par blessé admis de cette façon.\n\nChaque habitant consomme %s repas par heure. Chaque habitant qui travaille à la serre en produit %s par heure. Touchez + ou − pour ajouter ou retirer jusqu’à 500 travailleurs à la fois."],
	"resource": ["Les réserves", "Le compteur montre votre stock et son solde par heure. Les champs de la capitale nourrissent vos premiers habitants. Touchez un compteur pour voir ce qui alimente ou dépense la réserve."],
	"map": ["L’atlas", "Les couleurs délimitent les territoires. Pincez pour changer d’échelle ou utilisez le bouton de vue. En vue régionale, les armées en marche et les caravanes apparaissent d’elles-mêmes ; en vue locale, les gisements aussi. « Ma capitale » vous ramène chez vous. Touchez une case pour l’inspecter, ou le tracé d’une route commerciale pour ouvrir sa fiche."],
	"tile": ["Une case de la vallée", "Rattacher ajoute cette case aux terres de votre ville. Une ville rattache un terrain à la fois. Un fortin protège son terrain et les cases voisines de la même ville."],
	"deposit": ["Les gisements", "Un gisement est ce qu’un terrain peut fournir, comme du bois ou de la pierre. Touchez + après avoir rattaché le terrain. Une essence est un matériau magique rare utilisé en recherche et à la forge."],
	"settlement": ["Capitales et bourgs", "Un bourg est une petite ville que vous fondez avec une Maison du prévôt. Il a sa propre réserve de nourriture. La spécialité Recherche aide votre capitale à terminer la Cartographie runique."],
	"bot": ["Les cités des ordres", "Un ordre est une alliance de cités. Les cités rivales mettent leurs surplus en vente. Un conflit peut naître si deux cités convoitent le même terrain."],
	"valley": ["La vallée", "Votre cité vit sur le serveur de la maison, avec l’autre cité et les ordres. Cet iPhone y est relié une fois pour toutes : ouvrez le jeu, vous êtes dans la vallée. Loin du Wi-Fi de la maison, un écran d’attente patiente et la partie reprend dès que le serveur répond. Ouvrez la fiche de l’autre cité pour lui envoyer une caravane."],
	"caravan": ["Les caravanes entre cités", "Choisissez la destination, puis ajoutez des ressources avec +. Une caravane emporte jusqu’à %s unités de chargement, soit 100 000 repas. Seuls les repas peuvent être livrés à un bourg."],
	"research": ["La recherche", "L’arbre des recherches débloque des bonus et des recettes. Vous pouvez y lancer une étude à la fois. Touchez le nom d’une étude requise pour la retrouver. La Cartographie runique se lance à part et accélère les caravanes de vivres."],
	"forge": ["La forge", "La forge fabrique des armes pour vos troupes et des artefacts pour vos héros. Après fabrication, équipez une arme dans l’Armurerie ou un artefact sur la fiche d’un héros."],
	"armory": ["L’armurerie", "Choisissez un type de troupe pour voir ses armes compatibles. Équiper une arme donne le bonus aux combattants de ce type."],
	"heroes": ["Les héros", "Un héros mène votre troupe et utilise son pouvoir pendant le combat. Touchez son portrait pour voir son pouvoir et lancer sa formation. Votre premier héros formé devient chef.\n\nIzel, Bastien, Ysée et Constance ne se forment pas : chacun rejoint l’Académie sur un exploit, une seule fois par partie. Leur fiche donne l’indice de l’exploit et sa progression.\n\nAgathe se mérite autrement : une quête de l’Académie, en plusieurs étapes, se termine par un choix. Selon votre décision, elle rejoint l’Académie… ou la quitte pour de bon."],
	"units": ["Les unités", "Les unités sont vos combattants. Le garde protège la troupe. L’éclaireur frappe vite. Retrouvez vos recrues sous Votre armée à la fin de leur formation."],
	"expedition": ["Les expéditions", "Le butin d’un repaire exige une victoire et 1 crédit de butin réservé au départ. Vous pouvez stocker jusqu’à %s crédits par capitale. Vous récupérez 1 crédit toutes les %s. Sans crédit, la victoire compte quand même, sans butin. Le crédit réservé est rendu en cas de défaite ou de bataille indécise.\n\nChoisissez un repaire, un chef et vos combattants. Les troupes laissées en réserve peuvent entrer plus tard en renfort."],
	"battle": ["La bataille", "Les victoires contre un repaire et les victoires communes sur l’Atlas comptent pour le Conseil. Elles font avancer les objectifs du jour et les quêtes qui demandent une victoire.\n\nChaque camp frappe quand sa jauge de prochaine frappe se remplit. Quand sa jauge est pleine, le pouvoir du héros se déclenche à la prochaine frappe. Vous pouvez envoyer vos troupes en réserve en renfort."],
	"campaigns": ["Marches et sièges", "L’autre cité peut envoyer un renfort préventif pendant la marche ennemie, même si le site est sans garnison. Le jeu vous avertit si le renfort arrivera après l’assaut. Reprendre une case à un bot ne coûte aucun crédit de butin.\n\nUne marche est le trajet d’une armée. En vallée, l’autre cité a %s pour accepter une invitation. Un siège arrête la production de la case attaquée. Évacuer protège les habitants et fait perdre les bâtiments de la case."],
	"market": ["Les routes commerciales", "Le Marché des Halles et les marchés bâtis sur vos cases ouvrent chacun une route par niveau. Une route relie votre capitale à un marché : le vôtre, celui de l’autre cité ou celui d’une cité bot. Ses caravanes font l’aller-retour toutes seules et chaque voyage rapporte des écus. Plus le marché est loin, plus la route rapporte, même par heure, mais plus elle est exposée aux pillards et aux ennemis en guerre. Les terres étrangères se traversent deux fois moins vite. Des soldats affectés en escorte protègent les caravanes et restent immobilisés. Dans la Cité, touchez le Marché des Halles, puis « Nouvelle route » et choisissez un marché cerclé d’or sur la carte. Dans Territoires, touchez le tracé ou sa caravane pour ouvrir la fiche de la route."],
	"chronicle": ["La chronique", "La Chronique rassemble vos quêtes : celles des héros et celles du serveur. Touchez une quête pour aller là où elle se joue. Le bilan résume ce qui a changé pendant votre absence ; le reste se découvre dans votre cité, sur la carte et dans les fiches."],
}

const GOODS := {
	"bois": "Les charpentes, les recrues et les premières recherches en demandent.",
	"herbes": "La serre fournit les plantes nécessaires aux formations et aux départs.",
	"cristaux": "L’atelier affine les cristaux utilisés par l’Académie.",
	"pierre": "Les carrières et les gisements alimentent vos chantiers.",
	"ecus": "Vos routes commerciales rapportent des écus à chaque retour de caravane.",
	"vivres": "Chaque habitant consomme %s repas par heure.",
	"fer": "Affectez des travailleurs à un filon de fer pour approvisionner la forge.",
}
const ESSENCES := {
	"ambre_de_lisiere": "Cette essence magique se récolte dans certains gisements forestiers. Elle sert à forger le Prisme d’ambre, à mener des recherches et à améliorer les tours de guet avancées.",
	"givre_de_scories": "Cette essence magique se récolte dans certains gisements de montagne. Elle sert à forger la Lame de braise, à mener des recherches et à améliorer les fortins avancés.",
	"foudre_de_veine": "Cette essence magique se récolte dans certains gisements de colline. Elle sert à forger l’Estoc du relais, à mener des recherches et à améliorer les tours de guet avancées.",
}

static func page(id: String) -> String:
	var words: String = PAGES[id][1]
	match id:
		"population":
			return words % [World.FOOD_PER_RESIDENT, World.BUILDINGS["serre"]["food_per_worker"]]
		"caravan":
			return words % Valley.CARAVAN_CAPACITY
		"expedition":
			return words % [World.EXPEDITION_CREDIT_LIMIT, Format.duration(World.EXPEDITION_RECHARGE)]
		"campaigns":
			var hours := Format.decimal(float(WarMap.INVITATION_SECONDS) / World.SECONDS_PER_HOUR)
			return words % (hours + " h")
	return words
