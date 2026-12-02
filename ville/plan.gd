extends RefCounted

# X et Z sont en unités du château. La façade des parcelles regarde son accès.
const SITES := {
	"futaie":   [Vector2(-2.2, 3.58), 1, 0, "Futaie", "bois"],
	"serre":    [Vector2(-2.2, 7.00), 1, 180, "Serre lunaire", "serre"],
	"atelier":  [Vector2(2.2, 3.58), 1, 0, "Atelier d’alchimie", "atelier"],
	"clos":     [Vector2(2.2, 7.00), 1, 180, "Clos des Lanternes", "jardin"],
	"rives":    [Vector2(-10.2, 3.58), 2, 0, "Rives d’Argent", "carriere"],
	"porte":    [Vector2(14.0, 0.96), 2, 0, "Porte de l’Aube", "marche"],
	"belvedere":[Vector2(18.9, 5.29), 2, -90, "Le Belvédère", "maison"],
	"estacade": [Vector2(-20.0, 18.29), 3, 0, "L’Estacade", "scierie"],
	"halles":   [Vector2(11.9, 9.38), 3, 180, "Hautes Halles", "grenier"],
	"remparts": [Vector2(-17.71, 10.1), 3, 90, "Promontoire des Remparts", "forge"],
	"bosquet":  [Vector2(-10.8, -23.29), 4, 180, "Bosquet du Savoir", "bibliotheque"],
	"coteau":   [Vector2(10.2, -17.71), 4, 0, "Coteau des Veilleurs", "observatoire"],
	"hauts":    [Vector2(-9.0, 36.71), 5, 180, "Hauts-du-Val", "maison"],
	"tours":    [Vector2(10.5, 33.29), 5, 0, "Plateau des Tours", "maison"],
}
const ACADEMY := Vector3(0, 0.02, -3.72)
const PLAZA := Vector3(0, 0.055, 0.10)
const SPINE_WIDTH := 1.72
const LANE_WIDTH := 1.34
const BOUNDS := Rect2(-26, -36, 52, 75)
const OVERVIEW_CENTER := Vector3(0, .2, 1.8)
const OVERVIEW_WIDTH := 58.0
const DISTRICT_VIEWS := {
	"marche": [Vector3(14, .2, 5), 10.8],
	"artisans": [Vector3(-16, .2, 10), 11.0],
	"cultures": [Vector3(-14.55, .40, -24.80), 14.4],
}
# Jardins et cours, puis corridors entre quartiers ; un rang découvre plusieurs clairières.
const UNLOCK_ZONES := [
	[1,Rect2(-4.3,-7.0,8.6,15.8)],
	[2,Rect2(-12.4,1.4,25.9,7.8)], [2,Rect2(9.4,-1.0,11.6,12.0)],
	[3,Rect2(-23.6,1.3,12.1,22.0)], [3,Rect2(-17,10.0,32.7,6.7)],
	[3,Rect2(-3,6.8,6,14.4)], [3,Rect2(10.3,7.0,8.0,8.4)],
	[4,Rect2(-9.4,-26.6,6.8,34.4)], [4,Rect2(-20.6,-35.0,23.5,19.5)],
	[4,Rect2(-7.8,-18.7,27.8,7.0)], [4,Rect2(-7.8,-11.7,25.8,6.2)], [4,Rect2(11.4,-16.3,8.2,18.3)],
	[5,Rect2(-24.4,16.0,49.5,8.0)], [5,Rect2(-3.2,18.0,6.4,18.2)],
	[5,Rect2(-16.5,30.1,35.6,8.7)], [5,Rect2(20.3,4.0,6.8,17.2)],
]

static func location(id: String) -> Vector3:
	if id == "academie":
		return ACADEMY
	var p: Vector2 = SITES[id][0]
	return Vector3(p.x, 0.012, p.y)
