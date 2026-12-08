extends RefCounted
## Les entrées « builds » associent un numéro de build à ses propres nouveautés.

const SETTINGS_PATH := "user://appareil.cfg"
const RELEASES := {
	# Prochaine version : notes ajoutées ticket après ticket, à compléter au moment de la publier.
	"0.11.0": {
		"notes": [
			"Les cités du jeu ont chacune leur caractère. Dans Diplomatie, voyez leur humeur envers vous et lisez leurs lettres.",
			"Votre cité s’anime en 3D sur l’écran d’accueil, de jour comme de nuit.",
			"Les champs autour de votre capitale nourrissent vos premiers habitants.",
			"Les héros se présentent dans une courte scène quand vous les débloquez.",
			"Dès l’Académie II, menez deux chantiers à la fois. Les niveaux IV et V prennent plus de temps et le tutoriel avance plus vite, même en vallée.",
			"Vos soldats touchent une solde. Sur la carte, dépensez des écus pour garder une case instable ou accélérer un rattachement.",
			"Le nouvel onglet Diplomatie rassemble vos relations, les guerres et leurs camps, les tributs et les blocus.",
			"Dans Diplomatie, donnez des écus à l’autre joueur ou proposez un subside à une cité du jeu pour faire la paix ou obtenir son aide en guerre.",
			"Gérez vos routes commerciales depuis le Marché des Halles ou en touchant une route sur la carte.",
			"Suivez le tutoriel de la cité jusqu’à votre première case rattachée. Dans Réglages → Aide, choisissez Surbrillance ou Zoom, ou revoyez le tutoriel.",
			"Après le tutoriel, maintenez le doigt sur un bâtiment ou un compteur de ressources pour en savoir plus.",
			"Vos soldats sont des habitants qui s’engagent : recrutez-les par centaines, puis par milliers, et rendez-les à la vie civile quand vous voulez.",
			"Un soldat mange deux repas par heure : gardez des vivres pour votre armée.",
			"Les cités du jeu se défendent mieux en grandissant : des milliers de soldats en milieu de partie, des dizaines de milliers à la fin.",
			"Dans Diplomatie, touchez une cité pour lui déclarer la guerre. Elle est prévenue et les attaques deviennent possibles 12 h plus tard.",
			"Déclarez la guerre à une cité déjà en guerre pour rejoindre le camp d’en face. En guerre, le commerce avec l’ennemi s’arrête.",
			"Si l’ennemi accepte votre offre de paix, vous quittez la guerre. Une capitale prise fait payer un tribut de cinq jours.",
			"En guerre, construisez un poste de blocus sur vos terres ou déployez vos troupes sur une case neutre. Les armées ennemies doivent se battre et les caravanes sans escorte font demi-tour.",
			"Après 6 h hors des terres de votre camp, des soldats rentrent à la cité. Plus votre armée est loin, plus elle s’use vite. Sa fiche indique le délai et la carte signale l’usure.",
		],
	},
	"0.10.0": {
		"notes": [
			"Découvrez la ville des Lanternes : rues courbes, places, marché, forges, cultures et faubourg des Hauts au-delà du pont.",
			"Votre ville grandit avec l’Académie : hameau, village, bourg, petite ville, puis cité à remparts.",
			"Reconnaissez chaque bâtiment de loin à son symbole de métier ; il se transforme nettement du niveau I au V.",
			"La rue s’anime : les habitants vont travailler, les ateliers s’activent, les champs et les serres poussent.",
			"Glissez et pincez pour visiter la cité. Le bouton Plan mène aux quartiers, Académie vous ramène au parvis.",
			"La cité est plus fluide, même à l’ouverture d’un quartier.",
			"La roue dentée en haut à droite ouvre les Réglages : coupez tout le son d’un geste, réduisez les animations, retrouvez l’aide.",
		],
	},
	"0.9.0": {
		"notes": [
			"Découvrez les nouveaux blasons, les parchemins et les familiers des héros.",
			"Iris vous guide jusqu’au premier combat et le Grimoire répond à vos questions.",
			"Relevez les objectifs du jour et progressez vers le titre de Grand Maître.",
			"À votre retour, retrouvez les travaux terminés et les urgences de votre cité dans un bilan.",
			"Dans la vallée à deux, combattez ensemble et retrouvez vos livraisons dans la Chronique.",
		],
	},
}

var _settings := ConfigFile.new()
var _path: String
var _releases: Dictionary


func _init(path := SETTINGS_PATH, releases := RELEASES) -> void:
	_path = path
	_releases = releases
	_settings.load(path)


func pending(marketing: String, build: String) -> Array:
	var seen_marketing := str(_settings.get_value("nouveautes", "marketing", ""))
	var seen_build := str(_settings.get_value("nouveautes", "build", ""))
	var specific := build_notes(marketing, build, _releases)
	if not specific.is_empty() and (marketing != seen_marketing or build != seen_build):
		return specific
	return release_notes(marketing, _releases) if marketing != seen_marketing else []


func remember(marketing: String, build: String) -> Error:
	_settings.set_value("nouveautes", "marketing", marketing)
	_settings.set_value("nouveautes", "build", build)
	return _settings.save(_path)


static func release_notes(marketing: String, releases := RELEASES) -> Array:
	return releases.get(marketing, {}).get("notes", [])


static func build_notes(marketing: String, build: String, releases := RELEASES) -> Array:
	return releases.get(marketing, {}).get("builds", {}).get(build, [])
