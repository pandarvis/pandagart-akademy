extends RefCounted
## Livret de la première partie. Chaque page contient un titre et deux bulles.

const GUIDE := "Professeure Iris Brindelune"
const INTRO := "À l’ombre de l’Académie, deux jeunes mages plantent la première borne de leur cité. Iris y accroche une lanterne. « Pour que vous retrouviez toujours le chemin de chez vous. Quel nom dois-je graver ? »"
const WELCOME := "La première lanterne"
const NAME_LABEL := "Nom de votre cité"
const FOUND := "Fonder ma cité"
const SKIP := "Passer"
const HELP := "Aide"
const BOOK := "Grimoire"
const BACK := "Retour"
const CLOSE := "Revenir au jeu"
const SETTINGS := "Réglages du guide"
const RESTART := "Relancer le tutoriel"
const VISIT := "Première visite"
const NEXT := "Suite"
const GOT_IT := "Compris"
const DONE := "Votre troupe est partie. La lanterne brûle pour son retour. Vous retrouverez mes notes dans le Grimoire."
const DELIVERED := "La caravane a pris la route. Votre alliée retrouvera votre envoi dans sa chronique."
const HERO_TIP := "Il faut un chef pour partir. Ouvrez la fiche de Maëlys et formez-la. Le premier héros formé prend la tête de la troupe."
const WAIT_HERO := "Votre héros se prépare. À la fin de sa formation, retrouvez votre troupe aux Lanternes."
const WAIT_WORK := "Tous les postes sont occupés. Le chantier de la futaie en ouvre deux. Vous pouvez aussi retirer un habitant avec −, puis l’affecter avec +."
const RULES := "Règles de la vallée"
const ORDERS := "Les trois ordres"
const HEROES := "Héros"
const UNITS := "Unités"
const RESOURCES := "Ressources"

# Identifiant, appel à l’action, conseil du professeur.
const STEPS := [
	["upgrade", "Voir la futaie", "La place sent le bois frais. Touchez Améliorer à la futaie pour ouvrir deux postes de coupe."],
	["assign", "Voir la population", "Une paire de mains de plus fera la différence. Touchez + près du nom d’un bâtiment pour y affecter un habitant."],
	["claim", "Voir la frontière", "Au-delà des bornes dorées, un nouveau terrain vous attend. Touchez Rattacher sur sa fiche."],
	["deposit", "Voir le gisement", "Un filon se cache sous vos terres. Dans sa fiche, touchez + pour envoyer quelqu’un y travailler."],
	["research", "Voir les recherches", "Les forestiers ont une idée. Dans Économie, lancez la Sylviculture des futaies pour améliorer le rendement du bois."],
	["recruit", "Voir les unités", "La lisière s’assombrit. Recrutez un garde à l’Académie. Il rejoindra bientôt votre troupe."],
	["battle", "Préparer le départ", "Aux Lanternes, vérifiez le chef et les unités engagées. Touchez Engager le combat quand la troupe est prête."],
	["caravan", "Voir la caravane", "Votre alliée verra bientôt votre lanterne. Ajoutez une ressource avec +, puis touchez Envoyer."],
]

const PAGES := {
	"city": ["La cité", "Touchez un bâtiment pour découvrir son travail. Améliorer ouvre le chantier indiqué sur sa fiche.", "L’Académie dégage des parcelles à chaque palier. Touchez un terrain libre pour choisir ce que vous y bâtirez."],
	"population": ["Population et logement", "Comptez 1 vivre par habitant et par heure. Dans la serre, un poste occupé apporte 9 vivres par heure.", "Le signe + affecte une personne libre. Le signe − la libère. Gardez des vivres et des logements vacants pour accueillir de nouveaux habitants."],
	"resource": ["Les réserves", "Le compteur indique le stock actuel. La fiche donne le rendement horaire et les lieux de production.", "Le raccourci de la réserve mène au bâtiment. Vérifiez ses postes dans Population si la production baisse."],
	"map": ["L’atlas", "Faites glisser la carte pour suivre la frontière. Les points dorés indiquent les terres à portée de votre influence.", "Touchez une case pour la visiter. Vue d’ensemble permet de retrouver les bourgs et les cités lointaines."],
	"tile": ["Une case de la vallée", "Rattachez une terre voisine depuis la ville de votre choix. Une ville ne rattache qu’une case à la fois.", "Une fois la borne posée, consultez le gisement et les bâtiments possibles. Un fortin protège aussi les exploitations voisines."],
	"deposit": ["Les gisements", "La richesse indique ce que rapporte un travailleur en une heure. Une case rattachée ouvre des postes sur son gisement.", "Envoyez un habitant libre avec +. Les essences rares servent aux recherches et à la forge."],
	"settlement": ["Capitales et bourgs", "La maison du prévôt fonde un bourg. Sa fiche rassemble ses habitants, ses réserves et le rapport de sa zone.", "Lisez le conseil avant de choisir une spécialité. Un bourg savant accélère la cartographie. Une caravane de vivres soutient un bourg en pénurie."],
	"bot": ["Les cités des ordres", "Chaque cité rivale appartient à un ordre. Sa spécialité et ses excédents alimentent son marché.", "Consultez ses terres avant une marche. Une frontière disputée ou une essence convoitée peut nourrir un grief."],
	"valley": ["Votre vallée à deux", "Choisissez votre siège et entrez le code de votre cité. Le serveur conserve la vallée commune.", "Ouvrez la fiche de votre alliée pour préparer une caravane. Les campagnes permettent une expédition commune ou des renforts."],
	"caravan": ["Les caravanes alliées", "Choisissez une destination et chargez jusqu’à 100 unités de ressources. Un bourg reçoit uniquement des vivres.", "Le chargement quitte vos réserves au départ. Suivez son arrivée dans Votre vallée, même si votre alliée est hors ligne."],
	"research": ["La recherche", "Une étude mobilise l’Académie à la fois dans l’arbre des technologies. Lisez son coût et sa durée avant de la lancer.", "Touchez un prérequis pour retrouver son étude. La cartographie runique est une étude territoriale distincte."],
	"forge": ["La forge", "Consultez les matériaux requis avant de lancer une fabrication. Certaines pièces demandent une essence rare.", "Les objets terminés rejoignent votre réserve. Consultez l’armurerie ou la fiche d’un héros pour les équiper."],
	"armory": ["L’armurerie", "Choisissez une unité pour examiner ses armes et les pièces disponibles.", "Comparez les bonus avant d’équiper une arme. Les artefacts personnels se choisissent sur la fiche du héros."],
	"heroes": ["Les héros", "Ouvrez un portrait pour lire le pouvoir et les talents du héros. La formation se lance sur sa fiche.", "Le premier héros formé prend le commandement. Vous pouvez ensuite choisir un autre chef avant le départ."],
	"units": ["Les unités", "Un garde tient la ligne. Un éclaireur agit vite. Le recrutement prend du temps et consomme les ressources indiquées.", "Une fois la formation achevée, retrouvez les recrues dans Votre armée au moment de préparer une expédition."],
	"expedition": ["Les expéditions", "Choisissez un repaire, un chef et au moins une unité formée. Lisez les forces adverses et le butin annoncé.", "Ajustez les effectifs avant le départ. Les unités gardées en réserve pourront rejoindre le combat."],
	"battle": ["La bataille", "Chaque combattant frappe lorsque sa jauge d’initiative est pleine. Surveillez aussi le pouvoir de votre héros.", "Envoyez vos réserves au bon moment. Au retour, les survivants rejoignent l’armée et les blessés la population."],
	"campaigns": ["Marches et sièges", "Sur l’atlas, une armée marche jusqu’à sa cible. Une invitation permet de partir à deux. Elle reste ouverte 24 heures.", "Pendant un siège, envoyez des renforts ou évacuez la case menacée. L’évacuation sauve les résidents et sacrifie les bâtiments."],
	"market": ["Le marché", "Choisissez une cité et comparez le prix proposé. Une première vente rapporte les écus nécessaires aux achats.", "La caravane livre au prix convenu au départ. Consultez son trajet avant d’engager vos dernières réserves."],
	"chronicle": ["La chronique", "Le bilan résume ce qui a changé pendant votre absence. La chronique conserve les événements de la cité.", "Revenez ici pour retrouver un chantier achevé, un résultat de bataille ou une livraison."],
}

const GOODS := {
	"bois": "Les charpentes, les recrues et les premières recherches en demandent.",
	"herbes": "La serre fournit les plantes nécessaires aux formations et aux départs.",
	"cristaux": "L’atelier affine les cristaux utilisés par l’Académie.",
	"pierre": "Les carrières et les gisements alimentent vos chantiers.",
	"ecus": "Vendez un surplus au marché pour financer vos achats.",
	"vivres": "Chaque habitant en consomme un par heure.",
	"fer": "Affectez des travailleurs à un filon de fer pour approvisionner la forge.",
}
const ESSENCE := "Essence rare de la vallée. Rattachez son gisement et affectez-y des habitants."
