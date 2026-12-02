extends RefCounted

# Académie 1 à 5. Les teintes s'appliquent à la lumière, au sol et aux matériaux de la cité.
const LEVELS := [
	{"density": 0.975, "mist": Color("#242c43"), "mist_highlight": Color("#66738d"),
		"soil": Color("#3a4737"), "grass": Color("#556756"), "ambient": Color("#adb6cf"),
		"sun": Color("#d0cce0"), "energy": 0.69, "roof": Color("#354157"), "roof_trim": Color("#526079"),
		"leaf": Color("#426957"), "leaf_highlight": Color("#5c7a62")},
	{"density": 0.78, "mist": Color("#27474d"), "mist_highlight": Color("#77a59a"),
		"soil": Color("#414f37"), "grass": Color("#628267"), "ambient": Color("#bad6cd"),
		"sun": Color("#d9edce"), "energy": 0.76, "roof": Color("#35585f"), "roof_trim": Color("#577a79"),
		"leaf": Color("#39765a"), "leaf_highlight": Color("#7ca277")},
	{"density": 0.57, "mist": Color("#6a5a4b"), "mist_highlight": Color("#cdb38a"),
		"soil": Color("#544630"), "grass": Color("#8a7c4b"), "ambient": Color("#c5ba9e"),
		"sun": Color("#ffdb9e"), "energy": 0.87, "roof": Color("#62526c"), "roof_trim": Color("#827089"),
		"leaf": Color("#72784b"), "leaf_highlight": Color("#b1a661")},
	{"density": 0.30, "mist": Color("#393455"), "mist_highlight": Color("#9990bc"),
		"soil": Color("#41483a"), "grass": Color("#65716b"), "ambient": Color("#b0abd6"),
		"sun": Color("#ded0f4"), "energy": 0.75, "roof": Color("#584674"), "roof_trim": Color("#796896"),
		"leaf": Color("#47685e"), "leaf_highlight": Color("#729a95")},
	{"density": 0.18, "mist": Color("#53717b"), "mist_highlight": Color("#b2c9c1"),
		"soil": Color("#505940"), "grass": Color("#71815c"), "ambient": Color("#cce4da"),
		"sun": Color("#fff0c3"), "energy": 0.97, "roof": Color("#3a5f78"), "roof_trim": Color("#62839a"),
		"leaf": Color("#48815d"), "leaf_highlight": Color("#82a46a")},
]

const CLEAR_DENSITY := 0.035

## Valeur moyenne des pavés (city_paving.gdshader) : les façades s’en détachent nettement.
const ROAD_VALUE := 0.49
## Écart minimal de luminance entre un enduit de façade et la chaussée.
const FACADE_CONTRAST := 0.16

## Dominante, silhouette et signe de métier des 13 familles (Ville v2 · lot 2, catalogue I et V).
const FAMILIES := {
	"academie": {"tone": "#354157", "silhouette": "château à tours coniques", "emblem": "lanterne"},
	"maison": {"tone": "#984630", "silhouette": "pignon de terre cuite à colombages", "emblem": "clef"},
	"marche": {"tone": "#b44f63", "silhouette": "halle rayée à deux comptoirs", "emblem": "balance"},
	"grenier": {"tone": "#b39067", "silhouette": "deux silos coiffés", "emblem": "gerbe"},
	"bibliotheque": {"tone": "#654b77", "silhouette": "tour octogonale de lecture", "emblem": "livre"},
	"observatoire": {"tone": "#354f82", "silhouette": "rotonde à coupole bleue et lunette", "emblem": "lune"},
	"atelier": {"tone": "#b16e49", "silhouette": "abri à un pan de cuivre et alambic", "emblem": "alambic"},
	"forge": {"tone": "#a04e37", "silhouette": "foyer de brique et haute cheminée", "emblem": "enclume"},
	"scierie": {"tone": "#c29b61", "silhouette": "hangar blond et roue à aubes", "emblem": "roue"},
	"carriere": {"tone": "#9395a0", "silhouette": "gradins de pierre et chèvre de levage", "emblem": "pioche"},
	"futaie": {"tone": "#416b56", "silhouette": "abri vert, grumes et sapins", "emblem": "hache"},
	"serre": {"tone": "#80c5b2", "silhouette": "nef de verre en berceau", "emblem": "feuille"},
	"jardin": {"tone": "#738c60", "silhouette": "carrés de simples et treille", "emblem": "fleur"},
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
