extends RefCounted
## Plan du bourg des Lanternes (ville v2). X et Z en unités du château, nord vers −Z.
## La progression ne change pas le plan : elle ouvre des tronçons de rue et des clairières.

## Clés historiques des sauvegardes. « facade » est l’orientation en degrés de la porte :
## 0 regarde +Z, 180 regarde −Z, 90 regarde +X, −90 regarde −X.
## « route » liste les tronçons qui relient la porte au parvis, du plus proche au plus lointain.
const SITES := {
	"academie": {"position": Vector3(0, 0.02, -3.72), "size": 2.35, "rank": 1, "facade": 0,
		"footprint": Vector2(5.0, 3.5), "route": ["parvis"]},
	"futaie": {"position": Vector3(-2.2, 0.012, 3.58), "size": 1.55, "rank": 1, "facade": 0,
		"footprint": Vector2(2.37, 1.96), "route": ["parvis", "grande_rue", "traverse"]},
	"serre": {"position": Vector3(-2.2, 0.012, 7.0), "size": 1.5, "rank": 1, "facade": 180,
		"footprint": Vector2(2.37, 1.96), "route": ["parvis", "grande_rue", "traverse"]},
	"atelier": {"position": Vector3(2.2, 0.012, 3.58), "size": 1.8, "rank": 1, "facade": 0,
		"footprint": Vector2(2.37, 1.96), "route": ["parvis", "grande_rue", "traverse"]},
	"clos": {"position": Vector3(2.2, 0.012, 7.0), "size": 0.85, "rank": 1, "facade": 180,
		"footprint": Vector2(2.37, 1.96), "route": ["parvis", "grande_rue", "traverse"]},
	"rives": {"position": Vector3(-10.2, 0.012, 3.58), "size": 0.85, "rank": 2, "facade": 0,
		"footprint": Vector2(2.37, 1.96), "route": ["parvis", "grande_rue", "traverse", "traverse_rives"]},
	"porte": {"position": Vector3(14.0, 0.012, 0.96), "size": 0.85, "rank": 2, "facade": 0,
		"footprint": Vector2(2.37, 1.96), "route": ["parvis", "grande_rue", "traverse", "traverse_marche", "place_marche"]},
	"belvedere": {"position": Vector3(18.9, 0.012, 5.29), "size": 0.85, "rank": 2, "facade": -90,
		"footprint": Vector2(2.37, 1.96), "route": ["parvis", "grande_rue", "traverse", "traverse_marche", "place_marche"]},
	"remparts": {"position": Vector3(-17.71, 0.012, 10.1), "size": 0.85, "rank": 3, "facade": 90,
		"footprint": Vector2(2.37, 1.96),
		"route": ["parvis", "grande_rue", "traverse", "traverse_rives", "traverse_ouest", "forges_est"]},
	"estacade": {"position": Vector3(-20.0, 0.012, 18.29), "size": 0.85, "rank": 3, "facade": 0,
		"footprint": Vector2(2.37, 1.96),
		"route": ["parvis", "grande_rue", "traverse", "traverse_rives", "traverse_ouest", "forges_est", "forges_retour"]},
	"halles": {"position": Vector3(11.9, 0.012, 9.38), "size": 0.85, "rank": 3, "facade": 180,
		"footprint": Vector2(2.37, 1.96), "route": ["parvis", "grande_rue", "traverse", "traverse_marche", "place_marche"]},
	"bosquet": {"position": Vector3(-10.8, 0.012, -23.29), "size": 0.85, "rank": 4, "facade": 180,
		"footprint": Vector2(2.37, 1.96),
		"route": ["parvis", "grande_rue", "traverse", "traverse_rives", "chemin_nord", "chemin_cultures"]},
	"coteau": {"position": Vector3(10.2, 0.012, -17.71), "size": 0.85, "rank": 4, "facade": 0,
		"footprint": Vector2(2.37, 1.96),
		"route": ["parvis", "grande_rue", "traverse", "traverse_rives", "chemin_nord", "traverse_coteau"]},
	"hauts": {"position": Vector3(-9.0, 0.012, 36.71), "size": 0.85, "rank": 5, "facade": 180,
		"footprint": Vector2(2.37, 1.96), "route": ["parvis", "grande_rue", "grande_rue_sud", "pont", "hauts_ouest"]},
	"tours": {"position": Vector3(10.5, 0.012, 33.29), "size": 0.85, "rank": 5, "facade": 0,
		"footprint": Vector2(2.37, 1.96), "route": ["parvis", "grande_rue", "grande_rue_sud", "pont", "hauts_est"]},
}

## Chaussées et places en rectangles centimétriques : [rectangle X/Z, rang d’ouverture, 2 = dallage de place].
const STREETS := {
	# I · Parvis des Veilleurs, rue des Lanternes et traverse de fondation.
	"parvis": [Rect2(-2.95, -1.96, 5.90, 3.98), 1, 2],
	"grande_rue": [Rect2(-0.86, 1.9, 1.72, 4.7), 1, 1],
	"traverse": [Rect2(-3.65, 4.62, 7.30, 1.34), 1, 1],
	# II · Traverse de la Futaie, place marchande et passage du Belvédère.
	"traverse_rives": [Rect2(-11.8, 4.62, 8.2, 1.34), 2, 1],
	"traverse_marche": [Rect2(3.6, 4.62, 6.9, 1.34), 2, 1],
	"place_marche": [Rect2(10.0, 2.0, 7.85, 6.25), 2, 2],
	"passage_marche": [Rect2(17.8, 6.58, 2.72, 0.96), 2, 1],
	# III · Boucle des Forges, rue des Halles et rue des Lanternes jusqu’au quai.
	"traverse_ouest": [Rect2(-22.5, 4.62, 12.0, 1.34), 3, 1],
	"forges_est": [Rect2(-16.67, 4.8, 1.34, 15.87), 3, 1],
	"rue_des_halles": [Rect2(-22.5, 12.33, 37.36, 1.34), 3, 1],
	"forges_retour": [Rect2(-22.5, 19.33, 7.17, 1.34), 3, 1],
	"forges_ouest": [Rect2(-22.5, 4.87, 1.12, 15.80), 3, 1],
	"grande_rue_sud": [Rect2(-0.86, 5.9, 1.72, 14.77), 3, 1],
	"remontee_marche": [Rect2(13.45, 8.15, 1.41, 5.52), 3, 1],
	# IV · Route nord, chemins de culture et boucle du Coteau.
	"chemin_nord": [Rect2(-6.62, -25.6, 1.24, 30.89), 4, 1],
	"chemin_cultures": [Rect2(-18.8, -25.60, 13.2, 1.20), 4, 1],
	"chemin_moulin": [Rect2(-14.55, -32.60, 1.10, 7.7), 4, 1],
	"chemin_lisiere": [Rect2(-18.5, -32.60, 10.15, 1.1), 4, 1],
	"traverse_coteau": [Rect2(-6.1, -16.67, 22.69, 1.34), 4, 1],
	"descente_marche": [Rect2(15.25, -16.50, 1.34, 18.65), 4, 1],
	"traverse_ecole": [Rect2(-6.1, -8.60, 21.6, 1.20), 4, 1],
	# V · Ceinture des quais, pont et rue des Hauts.
	"ceinture_quais": [Rect2(-16.4, 19.33, 40.86, 1.34), 5, 1],
	"ceinture_est": [Rect2(23.12, 5.0, 1.34, 15.5), 5, 1],
	"passage_est": [Rect2(17.80, 6.58, 6.66, 0.96), 5, 1],
	"pont": [Rect2(-0.86, 20.45, 1.72, 15.22), 5, 1],
	"hauts_ouest": [Rect2(-15.4, 34.33, 16.26, 1.34), 5, 1],
	"hauts_est": [Rect2(-0.86, 34.33, 19.31, 1.34), 5, 1],
}

const ACADEMY := Vector3(0, 0.02, -3.72)
const PLAZA := Vector3(0, 0.055, 0.10)
## Le perron de l’Académie : départ de toute desserte.
const PERRON := Vector3(0, 0, -1.70)
## Trois marches au nord du parvis, devant le perron.
const STEPS := [Vector3(0, 0.028, -1.64), Vector3(0, 0.062, -1.79), Vector3(0, 0.096, -1.94)]
const STEP_SIZE := Vector3(2.13, 0.08, 0.19)
## Le comptoir des caravanes ouvre sur le bord est du parvis.
const TRADER := Vector3(3.95, -0.01, 0.55)
const TRADER_ANGLE := -PI * 0.5
const TRADER_THRESHOLD := Vector3(2.95, 0, 0.55)
## Le pont franchit la rivière sur l’axe de la grande rue.
const BRIDGE := Vector3(0, 0, 26.8)
const BRIDGE_PIERS := [23.86, 26.8, 29.74]
const GATEWAY := Vector2(0, 31.29)
const MILL := Vector2(-15.80, -22.72)
const SPINE_WIDTH := 1.72
const LANE_WIDTH := 1.34
const BOUNDS := Rect2(-26, -36, 52, 75)
const OVERVIEW_CENTER := Vector3(0, 0, 1.8)
const OVERVIEW_WIDTH := 58.0
## Distance maximale du seuil au bord de la chaussée.
const THRESHOLD_TOLERANCE := 0.15
const CURB_GAP := 0.48
## Promenade des apprentis : perron, tour de la fontaine, grande rue et traverse.
const WALK_PATH := [
	Vector3(-1.25, 0, -1.25), Vector3(-2.35, 0, 0.10), Vector3(-1.35, 0, 1.55), Vector3(0, 0, 2.20),
	Vector3(0, 0, 5.29), Vector3(3.10, 0, 5.29),
]
## Jardins et cours, puis corridors entre quartiers ; un rang découvre plusieurs clairières.
const UNLOCK_ZONES := [
	[1, Rect2(-4.3, -7.0, 8.6, 15.8)],
	[2, Rect2(-12.4, 1.4, 25.9, 7.8)], [2, Rect2(9.4, -1.0, 11.6, 12.0)],
	[3, Rect2(-23.6, 1.3, 12.1, 22.0)], [3, Rect2(-17, 10.0, 32.7, 6.7)],
	[3, Rect2(-3, 6.8, 6, 14.4)], [3, Rect2(10.3, 7.0, 8.0, 8.4)],
	[4, Rect2(-9.4, -26.6, 6.8, 34.4)], [4, Rect2(-20.6, -35.0, 23.5, 19.5)],
	[4, Rect2(-7.8, -18.7, 27.8, 7.0)], [4, Rect2(-7.8, -11.7, 25.8, 6.2)], [4, Rect2(11.4, -16.3, 8.2, 18.3)],
	[5, Rect2(-24.4, 16.0, 49.5, 8.0)], [5, Rect2(-3.2, 18.0, 6.4, 18.2)],
	[5, Rect2(-16.5, 30.1, 35.6, 8.7)], [5, Rect2(20.3, 4.0, 6.8, 17.2)],
]


static func location(id: String) -> Vector3:
	return SITES[id]["position"]


## Direction unitaire de la façade sur le plan X/Z.
static func facing(id: String) -> Vector2:
	var angle := deg_to_rad(float(SITES[id]["facade"]))
	return Vector2(sin(angle), cos(angle)).snapped(Vector2(0.0001, 0.0001))


static func yaw(id: String) -> float:
	return deg_to_rad(float(SITES[id]["facade"]))


## Seuil en pierre : le point où la porte rejoint le bord de la chaussée.
static func threshold(id: String) -> Vector3:
	if id == "academie":
		return PERRON
	var center: Vector3 = SITES[id]["position"]
	var depth: float = SITES[id]["footprint"].y
	var side := facing(id)
	var point := Vector2(center.x, center.z) + side * (depth * 0.5 + 0.07)
	return Vector3(point.x, 0, point.y)


## Emprise au sol, axes alignés : la façade de référence regarde son accès.
static func footprint(id: String) -> Rect2:
	var center: Vector3 = SITES[id]["position"]
	var size: Vector2 = SITES[id]["footprint"]
	if absf(facing(id).x) > 0.5:
		size = Vector2(size.y, size.x)
	return Rect2(Vector2(center.x, center.z) - size * 0.5, size)


## Tronçon qui porte la porte du site : le dernier de sa route.
static func access_street(id: String) -> String:
	var route: Array = SITES[id]["route"]
	return route[route.size() - 1]


## Segment de desserte : du seuil jusqu’à l’axe du tronçon qui le dessert.
static func access_segment(id: String) -> Array[Vector3]:
	var start := threshold(id)
	var lane: Rect2 = STREETS[access_street(id)][0]
	var side := facing(id)
	var finish := start
	if id == "academie":
		finish = Vector3(PLAZA.x, 0, lane.get_center().y)
	elif absf(side.y) > 0.5:
		finish.z = clampf(start.z + side.y * minf(lane.size.y * 0.5, 1.2), lane.position.y, lane.end.y)
		if lane.size.y < 2.0:
			finish.z = lane.get_center().y
	else:
		finish.x = clampf(start.x + side.x * minf(lane.size.x * 0.5, 1.2), lane.position.x, lane.end.x)
		if lane.size.x < 2.0:
			finish.x = lane.get_center().x
	return [start, finish]


## Tronçons ouverts : ceux du rang de l’Académie, plus la route ponctuelle de chaque lot
## déjà accessible au-delà de ce rang (ancien terrain bâti, ancien chantier).
static func open_streets(level: int, accessible: Array) -> Array[String]:
	var names: Array[String] = []
	for name: String in STREETS:
		if int(STREETS[name][1]) <= level:
			names.append(name)
	for id in accessible:
		if not SITES.has(id):
			continue
		for name: String in SITES[id]["route"]:
			if not names.has(name):
				names.append(name)
	return names


## Tronçons de desserte ponctuelle : ouverts seulement pour un lot au-delà du rang courant.
static func spur_streets(level: int, accessible: Array) -> Array[String]:
	var spurs: Array[String] = []
	for name in open_streets(level, accessible):
		if int(STREETS[name][1]) > level:
			spurs.append(name)
	return spurs


static func street_rects(names: Array) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for name: String in names:
		rects.append(STREETS[name][0])
	return rects


## Deux tronçons communiquent s’ils se recouvrent ou partagent un bord sur une largeur de passage.
static func streets_meet(a: Rect2, b: Rect2, passage := 0.6) -> bool:
	var overlap_x := minf(a.end.x, b.end.x) - maxf(a.position.x, b.position.x)
	var overlap_z := minf(a.end.y, b.end.y) - maxf(a.position.y, b.position.y)
	if overlap_x < -0.01 or overlap_z < -0.01:
		return false
	return maxf(overlap_x, 0.0) >= passage or maxf(overlap_z, 0.0) >= passage


## Tronçons atteints depuis le parvis en restant sur la chaussée.
static func reachable_streets(names: Array) -> Array[String]:
	var reached: Array[String] = []
	if not names.has("parvis"):
		return reached
	reached.append("parvis")
	var index := 0
	while index < reached.size():
		var here: Rect2 = STREETS[reached[index]][0]
		for name: String in names:
			if not reached.has(name) and streets_meet(here, STREETS[name][0]):
				reached.append(name)
		index += 1
	return reached


## Le seuil du site touche-t-il le bord (ou l’intérieur) d’un des tronçons donnés ?
static func threshold_served(id: String, names: Array) -> bool:
	var door := threshold(id)
	var point := Vector2(door.x, door.z)
	for name: String in names:
		var lane: Rect2 = STREETS[name][0]
		if lane.grow(THRESHOLD_TOLERANCE).has_point(point):
			return true
	return false


## Clairières du voile ouvertes au rang donné.
static func open_zones(level: int) -> Array[Rect2]:
	var zones: Array[Rect2] = []
	for zone: Array in UNLOCK_ZONES:
		if int(zone[0]) <= level:
			zones.append(zone[1])
	return zones


## Limites de la caméra : le territoire ouvert, ses dessertes ponctuelles et les lots accessibles.
static func open_bounds(level: int, accessible: Array) -> Rect2:
	var bounds := Rect2()
	var first := true
	var areas: Array[Rect2] = open_zones(level)
	areas.append_array(street_rects(open_streets(level, accessible)))
	for id in accessible:
		if SITES.has(id):
			areas.append(footprint(id))
	for area in areas:
		bounds = area if first else bounds.merge(area)
		first = false
	return bounds
