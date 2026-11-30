extends RefCounted

# Académie 1 à 5. Les teintes s'appliquent à la lumière, à l'eau et aux matériaux de la cité.
const LEVELS := [
	{"density": 0.975, "mist": Color("#242c43"), "mist_highlight": Color("#66738d"),
		"water": Color("#274358"), "water_highlight": Color("#4b697e"), "ambient": Color("#adb6cf"),
		"sun": Color("#d0cce0"), "energy": 0.69, "roof": Color("#354157"), "roof_trim": Color("#526079"),
		"leaf": Color("#426957"), "leaf_highlight": Color("#5c7a62")},
	{"density": 0.78, "mist": Color("#27474d"), "mist_highlight": Color("#77a59a"),
		"water": Color("#285560"), "water_highlight": Color("#639b9b"), "ambient": Color("#bad6cd"),
		"sun": Color("#d9edce"), "energy": 0.76, "roof": Color("#35585f"), "roof_trim": Color("#577a79"),
		"leaf": Color("#39765a"), "leaf_highlight": Color("#7ca277")},
	{"density": 0.57, "mist": Color("#6a5a4b"), "mist_highlight": Color("#cdb38a"),
		"water": Color("#405650"), "water_highlight": Color("#a4966e"), "ambient": Color("#c5ba9e"),
		"sun": Color("#ffdb9e"), "energy": 0.87, "roof": Color("#62526c"), "roof_trim": Color("#827089"),
		"leaf": Color("#72784b"), "leaf_highlight": Color("#b1a661")},
	{"density": 0.30, "mist": Color("#393455"), "mist_highlight": Color("#9990bc"),
		"water": Color("#383d64"), "water_highlight": Color("#8087a9"), "ambient": Color("#b0abd6"),
		"sun": Color("#ded0f4"), "energy": 0.75, "roof": Color("#584674"), "roof_trim": Color("#796896"),
		"leaf": Color("#47685e"), "leaf_highlight": Color("#729a95")},
	{"density": 0.18, "mist": Color("#53717b"), "mist_highlight": Color("#b2c9c1"),
		"water": Color("#326d76"), "water_highlight": Color("#81babe"), "ambient": Color("#cce4da"),
		"sun": Color("#fff0c3"), "energy": 0.97, "roof": Color("#3a5f78"), "roof_trim": Color("#62839a"),
		"leaf": Color("#48815d"), "leaf_highlight": Color("#82a46a")},
]

const CLEAR_DENSITY := 0.035
