extends RefCounted
## Livret de la première partie et textes du Grimoire.

const World = preload("res://scripts/world.gd")
const Valley = preload("res://scripts/valley_session.gd")
const WarMap = preload("res://scripts/war_map.gd")
const Format = preload("res://scripts/ui_format.gd")

const GUIDE := "Professeure Iris Brindelune"
const INTRO := "Je suis Iris Brindelune. Cette lanterne veillera sur votre cité. Donnez-lui un nom et je vous montrerai comment la faire grandir."
const WELCOME := "La première lanterne"
const NAME_LABEL := "Nom de votre cité"
const NAME_CITY := "Nommer la cité"
const FOUND := "Fonder ma cité"
const SKIP := "Jouer sans le guide"
const HELP := "Aide"
const READ_HELP := "Aide sur cet écran"
const BOOK := "Grimoire"
const BACK := "Retour"
const CLOSE := "Revenir au jeu"
const SETTINGS := "Réglages du guide"
const RESTART := "Relancer le tutoriel"
const VISIT := "Première visite"
const GOT_IT := "Compris"
const UPGRADE_STARTED := "Futaie en chantier. Iris vous attend dans Population."
const RESEARCH_STARTED := "Étude lancée. Vous pouvez recruter pendant qu’elle avance."
const DONE := "Un dernier exercice vous attend si vous rejoignez la vallée à deux. Vous y enverrez une caravane à votre alliée."
const VALLEY_SWITCH := "En vallée, vous jouez la cité enregistrée sur le serveur. Votre cité solo est gardée sur cet appareil. Pour y revenir, ouvrez Votre vallée, puis touchez Revenir en solo."
const DELIVERED := "La caravane est en route vers %s. Livraison dans %s. Suivez-la dans Votre vallée."
const REVIEW := "Voir le bilan du combat"
const BATTLE_STARTED := "Le combat est lancé. Retrouvez son résultat ici avec le bouton Voir le bilan du combat."
const BATTLE_FINISHED := "Votre combat est terminé."
const BATTLE_IN_PROGRESS := "Combat en cours"
const SEE_RESULT := "Voir le résultat"
const FORM_GUARDS := "Formez %s gardes. Vous pouvez préparer Maëlys pendant leur formation."
const RETRY_LANTERNS := "Reformez votre troupe à l’Académie pour retenter les Lanternes."
const TRAIN_GUARDS := "Former des gardes"
const STAFF_GROVE := "Affectez un second habitant à la futaie pour financer les gardes."
const STAFF_GROVE_SHORT := "Affectez un bûcheron"
const HERO_TIP := "Maëlys mènera votre troupe. Touchez Former Maëlys."
const WAIT_HERO := "Maëlys se prépare. Encore %s. Vous pouvez fermer le jeu et revenir."
const WAIT_GUARD := "Formation des gardes en cours · %s/%s prêts. Encore %s."
const RETURN_WORKER := "Touchez + à la futaie pour remettre l’habitant au travail."
const WAIT_WORK := "À la futaie, touchez − pour libérer un poste, puis + pour y remettre l’habitant. Vous pourrez répartir le travail de la même façon dans les autres bâtiments."
const SEE_FREE_PLOT := "Voir la parcelle libre"
const SEE_WORK := "Voir le chantier"
const FIRST_WORK := "Votre premier chantier"
const CHOOSE_BUILDING := "Choisissez un bâtiment pour cette parcelle."
const CONFIRM_BUILD := "Confirmez la construction pour lancer le chantier."
const BUILD_GREENHOUSE_HINT := "Construisez la Serre lunaire pour produire des vivres."
const BUILD_GROVE_HINT := "Construisez la Futaie pour y ouvrir des postes."
const UPGRADE_GROVE_HINT := "Ouvrez %d postes de bûcherons."
const WATCH_WORK_HINT := "Retrouvez ce bâtiment à la fin du chantier."
const WAIT_WORK_AT := "%s en chantier · %s"
const ASSIGN_POST_HINT := "Affectez un habitant à ce bâtiment dans Population."
const RELEASE_POST_HINT := "Libérez un poste dans Population, puis réaffectez un habitant."
const RELEASE_POST_SHORT := "Libérez un poste"
const CLAIM_PENDING := "%s rejoint votre cité. Encore %s."
const CLAIM_FOLLOW := "Suivre le rattachement"
const CLAIM_HINT := "Ce terrain rejoindra votre cité dans environ %s."
const FIND_BORDER := "Choisissez d’abord une case libre qui touche vos terres. Repérez-la grâce à son point doré."
const MISSING_DEPOSIT := "Ce terrain n’est plus disponible. Retrouvez un gisement dans vos terres pour y faire travailler un habitant."
const RULES := "Comprendre le jeu"
const ORDERS := "Factions et ordres"
const HEROES := "Héros"
const UNITS := "Unités"
const RESOURCES := "Ressources"

const CITY_CONTEXT := {
	"upgrade": "Un chantier pour la Futaie",
	"build_futaie": FIRST_WORK,
	"build_serre": "Des vivres pour la cité",
	"assign": "Affecter un habitant",
	"claim": "Du terrain pour la cité",
	"deposit": "Exploiter un gisement",
	"research": "Étudier la sylviculture",
	"recruit": "Former les premiers gardes",
	"caravan": "Livrer du bois à votre alliée",
}

# Identifiant, appel à l’action, conseil du professeur.
const LEGACY_STEPS := [
	["upgrade", "Voir la Futaie", "La futaie fournit votre bois. Touchez Améliorer pour en récolter davantage et ouvrir %s postes. Les travaux durent %s."],
	["assign", "Voir la population", "Touchez + à la futaie pour affecter un habitant au poste libre."],
	["claim", "Voir la frontière", "Les points dorés signalent les terrains que votre cité peut gagner. Touchez Rattacher à %s pour ajouter celui-ci à vos terres."],
	["deposit", "Voir le gisement", "Ce terrain fournit %s. C’est son gisement. Touchez + pour y faire travailler un habitant et récolter %s."],
	["research", "Voir les recherches", "Sous %s, touchez Rechercher. Dans %s, vos lieux de production de bois rapporteront %s %% de plus."],
	["recruit", "Voir les unités", FORM_GUARDS],
	["battle", "Aller aux Lanternes", "Maëlys et %s gardes sont prêts. Choisissez les %s gardes et engagez le combat. Les frappes sont automatiques. Vous pouvez revenir voir le résultat plus tard."],
	["caravan", "Voir la caravane", "Votre alliée recevra ce bois. Touchez + à côté de Bois, puis Envoyer. Le bois quitte votre réserve au départ."],
]
const STEPS := [
	# « build_futaie » reste l’identifiant de la première étape dans les anciens carnets.
	["build_futaie", SEE_FREE_PLOT, CHOOSE_BUILDING],
	["assign", "Voir la population", "Touchez + à la futaie pour affecter un habitant."],
	["build_serre", "Voir la Serre lunaire", BUILD_GREENHOUSE_HINT],
	["claim", "Voir la frontière", "Touchez Rattacher à %s pour ajouter cette case à vos terres."],
	["deposit", "Voir le gisement", "Touchez + pour affecter un habitant à la récolte de ce terrain."],
	["research", "Voir les recherches", "Lancez l’étude Sylviculture des futaies."],
	["recruit", "Voir les unités", "Recrutez un premier garde."],
	["battle", "Aller aux Lanternes", "Engagez le combat avec Maëlys et vos %s gardes."],
	LEGACY_STEPS[7],
]

const PAGES := {
	"city": ["La cité", "Touchez une parcelle pour construire ou un bâtiment pour l’améliorer. Chaque nouveau niveau de l’Académie révèle d’autres terrains."],
	"population": ["Population et logement", "Les blessés de retour entrent en capitale ou au bourg selon les places libres. Les autres attendent en convalescence. Chaque heure, la ville en accueille selon ses places et ses vivres. Elle dépense 1 unité de vivres par blessé admis de cette façon.\n\nChaque habitant consomme %s unité de vivres par heure. Chaque habitant qui travaille à la serre en produit %s par heure. Touchez + pour affecter quelqu’un, ou − pour libérer son poste."],
	"resource": ["Les réserves", "Le compteur montre ce que vous avez en réserve. Le chiffre par heure indique ce que vos bâtiments et vos terrains produisent. Touchez un compteur pour en savoir plus."],
	"map": ["L’atlas", "Les points dorés signalent les cases libres que l’une de vos villes peut rattacher. Touchez une case pour voir ce qu’elle contient."],
	"tile": ["Une case de la vallée", "Rattacher ajoute cette case aux terres de votre ville. Une ville rattache un terrain à la fois. Un fortin protège son terrain et les cases voisines de la même ville."],
	"deposit": ["Les gisements", "Un gisement est ce qu’un terrain peut fournir, comme du bois ou de la pierre. Touchez + après avoir rattaché le terrain. Une essence est un matériau magique rare utilisé en recherche et à la forge."],
	"settlement": ["Capitales et bourgs", "Un bourg est une petite ville que vous fondez avec une Maison du prévôt. Il a sa propre réserve de nourriture. La spécialité Recherche aide votre capitale à terminer la Cartographie runique."],
	"bot": ["Les cités des ordres", "Un ordre est une alliance de cités. Les cités rivales mettent leurs surplus en vente. Un conflit peut naître si deux cités convoitent le même terrain."],
	"valley": ["Votre vallée à deux", "Choisissez Cité 1 ou Cité 2 selon le code qu’on vous a donné. Entrez l’adresse du Mac mini et le code de votre cité. Une fois dans la vallée, ouvrez la fiche de votre alliée pour lui envoyer une caravane."],
	"caravan": ["Les caravanes alliées", "Choisissez la destination, puis ajoutez des ressources avec +. Une caravane emporte jusqu’à %s unités. Vers un bourg, chargez uniquement des vivres."],
	"research": ["La recherche", "L’arbre des recherches débloque des bonus et des recettes. Vous pouvez y lancer une étude à la fois. Touchez le nom d’une étude requise pour la retrouver. La Cartographie runique se lance à part et accélère les caravanes de vivres."],
	"forge": ["La forge", "La forge fabrique des armes pour vos troupes et des artefacts pour vos héros. Après fabrication, équipez une arme dans l’Armurerie ou un artefact sur la fiche d’un héros."],
	"armory": ["L’armurerie", "Choisissez un type de troupe pour voir ses armes compatibles. Équiper une arme donne le bonus aux combattants de ce type."],
	"heroes": ["Les héros", "Un héros mène votre troupe et utilise son pouvoir pendant le combat. Touchez son portrait pour voir son pouvoir et lancer sa formation. Votre premier héros formé devient chef."],
	"units": ["Les unités", "Les unités sont vos combattants. Le garde protège la troupe. L’éclaireur frappe vite. Retrouvez vos recrues sous Votre armée à la fin de leur formation."],
	"expedition": ["Les expéditions", "Le butin d’un repaire exige une victoire et 1 crédit de butin réservé au départ. Vous pouvez stocker jusqu’à %s crédits par capitale. Vous récupérez 1 crédit toutes les %s. Sans crédit, la victoire compte quand même, sans butin. Le crédit réservé est rendu en cas de défaite ou de bataille indécise.\n\nChoisissez un repaire, un chef et vos combattants. Les troupes laissées en réserve peuvent entrer plus tard en renfort."],
	"battle": ["La bataille", "Les victoires contre un repaire et les victoires communes sur l’Atlas comptent pour le Conseil. Elles font avancer les objectifs du jour et les quêtes qui demandent une victoire.\n\nChaque camp frappe quand sa jauge de prochaine frappe se remplit. Quand sa jauge est pleine, le pouvoir du héros se déclenche à la prochaine frappe. Vous pouvez envoyer vos troupes en réserve en renfort."],
	"campaigns": ["Marches et sièges", "Votre alliée peut envoyer un renfort préventif pendant la marche ennemie, même si le site est sans garnison. Le jeu vous avertit si le renfort arrivera après l’assaut. Reprendre une case à un bot ne coûte aucun crédit de butin.\n\nUne marche est le trajet d’une armée. En vallée, votre alliée a %s pour accepter une invitation. Un siège arrête la production de la case attaquée. Évacuer protège les habitants et fait perdre les bâtiments de la case."],
	"market": ["Le marché", "Achetez avec des écus ou gagnez des écus en vendant vos surplus. Le total indiqué pour le lot est fixé au départ. Les ressources achetées ou les écus d’une vente arrivent avec la caravane."],
	"chronicle": ["La chronique", "Le bilan résume ce qui a changé pendant votre absence. La chronique garde les événements récents."],
}

const GOODS := {
	"bois": "Les charpentes, les recrues et les premières recherches en demandent.",
	"herbes": "La serre fournit les plantes nécessaires aux formations et aux départs.",
	"cristaux": "L’atelier affine les cristaux utilisés par l’Académie.",
	"pierre": "Les carrières et les gisements alimentent vos chantiers.",
	"ecus": "Vendez un surplus au marché pour financer vos achats.",
	"vivres": "Chaque habitant en consomme %s par heure.",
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
