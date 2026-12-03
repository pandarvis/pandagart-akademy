extends RefCounted

# Académie 1 à 5. Les teintes s'appliquent à la lumière, au sol et aux matériaux de la cité.
const LEVELS := [
	{"density": 0.975, "mist": Color("#242c43"), "mist_highlight": Color("#66738d"),
		"soil": Color("#45583f"), "grass": Color("#80905c"), "ambient": Color("#a5adc8"),
		"sun": Color("#ffcf99"), "energy": 1.06, "roof": Color("#35465d"), "roof_trim": Color("#63778b"),
		"leaf": Color("#426957"), "leaf_highlight": Color("#5c7a62")},
	{"density": 0.78, "mist": Color("#27474d"), "mist_highlight": Color("#77a59a"),
		"soil": Color("#475c42"), "grass": Color("#85a36c"), "ambient": Color("#afc3c4"),
		"sun": Color("#ffdaaa"), "energy": 1.03, "roof": Color("#35585f"), "roof_trim": Color("#608582"),
		"leaf": Color("#39765a"), "leaf_highlight": Color("#7ca277")},
	{"density": 0.57, "mist": Color("#6a5a4b"), "mist_highlight": Color("#cdb38a"),
		"soil": Color("#65513c"), "grass": Color("#ae995c"), "ambient": Color("#b5b4c3"),
		"sun": Color("#ffc38a"), "energy": 1.11, "roof": Color("#62526c"), "roof_trim": Color("#947f95"),
		"leaf": Color("#72784b"), "leaf_highlight": Color("#b1a661")},
	{"density": 0.30, "mist": Color("#393455"), "mist_highlight": Color("#9990bc"),
		"soil": Color("#48564a"), "grass": Color("#84947a"), "ambient": Color("#ada7cb"),
		"sun": Color("#ffd1b0"), "energy": 1.00, "roof": Color("#584674"), "roof_trim": Color("#8978a2"),
		"leaf": Color("#47685e"), "leaf_highlight": Color("#729a95")},
	{"density": 0.18, "mist": Color("#53717b"), "mist_highlight": Color("#b2c9c1"),
		"soil": Color("#485d4b"), "grass": Color("#92a665"), "ambient": Color("#afc3cd"),
		"sun": Color("#ffd29a"), "energy": 1.12, "roof": Color("#365d73"), "roof_trim": Color("#7593a1"),
		"leaf": Color("#48815d"), "leaf_highlight": Color("#82a46a")},
]

const CLEAR_DENSITY := 0.035

## Valeur moyenne des pavés (city_paving.gdshader) : les façades s’en détachent nettement.
const ROAD_VALUE := 0.49
## Écart minimal de luminance entre un enduit de façade et la chaussée.
const FACADE_CONTRAST := 0.16

## Dominante, silhouette et signe de métier des 13 familles (Ville v2 · lot 2 bis). La dominante est la
## couleur de toit propre à la famille : douze teintes franches, réparties sur le cercle chromatique et
## distinctes des toitures des maisons de décor (HOUSE_ROOFS). « crown » nomme la couronne du niveau V
## (tour, flèche ou dôme qui domine le quartier), « anim » l’élément animé que le lot 5 branchera sur
## l’ancrage du modèle (nœud « Animation » de city_trades.gd).
const FAMILIES := {
	"academie": {"tone": "#354157", "roof": "#354157", "silhouette": "château à tours coniques",
		"emblem": "lanterne", "crown": "château à flèches"},
	"maison": {"tone": "#cc4a36", "roof": "#cc4a36", "silhouette": "logis à pignon sur rue",
		"emblem": "clef", "crown": "tour d’escalier en poivrière", "anim": "fumee"},
	"marche": {"tone": "#c8385e", "roof": "#c8385e", "silhouette": "maison de long pan sous auvent rayé",
		"emblem": "balance", "crown": "beffroi à horloge", "anim": "auvent"},
	"grenier": {"tone": "#e2b93f", "roof": "#e2b93f", "silhouette": "silo de planches au chapeau de paille",
		"emblem": "gerbe", "crown": "moulin à ailes", "anim": "ailes"},
	"bibliotheque": {"tone": "#7d4fb5", "roof": "#7d4fb5", "silhouette": "pavillon octogonal à étages",
		"emblem": "livre", "crown": "flèche octogonale", "anim": "pages"},
	"observatoire": {"tone": "#2f62c4", "roof": "#2f62c4", "silhouette": "rotonde à coupole et lunette",
		"emblem": "lune", "crown": "tour à coupole", "anim": "lunette"},
	"atelier": {"tone": "#21a08e", "roof": "#21a08e", "silhouette": "atelier à un pan et alambic",
		"emblem": "alambic", "crown": "tour à bulbe", "anim": "vapeur"},
	"forge": {"tone": "#2c2f37", "roof": "#2c2f37", "silhouette": "forge de brique à haute cheminée",
		"emblem": "enclume", "crown": "haut fourneau", "anim": "fumee"},
	"scierie": {"tone": "#d27a26", "roof": "#d27a26", "silhouette": "moulin de planches et roue à aubes",
		"emblem": "roue", "crown": "tour de charpente à pignon", "anim": "roue"},
	"carriere": {"tone": "#b9bec8", "roof": "#b9bec8", "silhouette": "loge de pierre et front de taille",
		"emblem": "pioche", "crown": "donjon crénelé et grue", "anim": "treuil"},
	"futaie": {"tone": "#2f7a45", "roof": "#2f7a45", "silhouette": "cabane de rondins et sapins",
		"emblem": "hache", "crown": "tour de guet sur pilotis", "anim": "hache"},
	"serre": {"tone": "#8ad8ea", "roof": "#8ad8ea", "silhouette": "nef de verre en berceau",
		"emblem": "feuille", "crown": "nef étagée et lanterne de verre", "anim": "brume"},
	"jardin": {"tone": "#93c63e", "roof": "#93c63e", "silhouette": "cabane d’herboriste et carrés de simples",
		"emblem": "fleur", "crown": "tonnelle à trois étages", "anim": "fleurs"},
}

## Maisons de décor : enduits, toitures, volets et portes tirés d’une palette commune. Chaque quartier
## privilégie trois enduits et trois toitures (indices) ; les autres teintes restent possibles, plus rares.
const HOUSE_PLASTERS := ["#e4cfa6", "#dcc39c", "#ead9bb", "#d9b48f", "#d3cab6", "#e3c4b0", "#cdd0c0", "#dcbba1", "#c9b9a6"]
const HOUSE_ROOFS := ["#984630", "#a65a3a", "#7e4b3d", "#45546d", "#3f5a66", "#5c6074", "#6b5a6e", "#4f6657", "#8a6a4e"]
const HOUSE_SHUTTERS := ["#53817b", "#6f8f6a", "#8a5a55", "#5f6f8e", "#9a7b4f", "#6b5b7b"]
const HOUSE_DOORS := ["#594b46", "#6b4a3a", "#4d5a66", "#5e4a5c", "#4f5f4f"]
const HOUSE_CHIMNEYS := ["#8c7873", "#9a6b58", "#857d78", "#a0705c"]
const QUARTER_STYLES := {
	2: {"plasters": [0, 3, 5], "roofs": [0, 1, 3]},
	3: {"plasters": [4, 8, 1], "roofs": [5, 2, 4]},
	4: {"plasters": [1, 0, 3], "roofs": [8, 0, 7]},
	5: {"plasters": [2, 6, 5], "roofs": [4, 3, 6]},
}


## Luminance perçue d’une teinte (0 à 1).
static func luminance(color: Color) -> float:
	return 0.2126 * color.r + 0.7152 * color.g + 0.0722 * color.b


## Couleur de toit propre à une famille (dominante du catalogue).
static func roof_of(kind: String) -> String:
	return String(FAMILIES.get(kind, {}).get("roof", "#40526c"))
