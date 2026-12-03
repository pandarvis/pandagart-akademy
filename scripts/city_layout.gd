extends RefCounted
## Plan du bourg des Lanternes (ville v2). X et Z en unités du château, nord vers −Z.
## La progression ne change pas le plan : elle ouvre des tronçons de rue et des clairières.
## Lot 1 bis : un bourg ancien qui a poussé avec le temps. Les rues sont des tracés lissés
## (Catmull-Rom) de largeurs variables, les places des contours irréguliers adoucis (Chaikin) ;
## carrefours en biais, ruelles et impasses. Toute la géométrie dérivée (axes, chaussées, distances,
## raccords) se calcule ici, une fois, puis reste en cache.

## Clés historiques des sauvegardes. « facade » est l’orientation en degrés de la porte :
## 0 regarde +Z, 180 regarde −Z, 90 regarde +X, −90 regarde −X ; les parcelles des rues courbes
## suivent la tangente de leur rue. « route » liste les tronçons qui relient la porte au parvis,
## du plus proche au plus lointain.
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
	"rives": {"position": Vector3(-10.55, 0.012, 3.61), "size": 0.85, "rank": 2, "facade": 11.7,
		"footprint": Vector2(2.37, 1.96), "route": ["parvis", "grande_rue", "traverse", "traverse_rives"]},
	"porte": {"position": Vector3(14.0, 0.012, 0.96), "size": 0.85, "rank": 2, "facade": 0,
		"footprint": Vector2(2.37, 1.96), "route": ["parvis", "grande_rue", "traverse", "traverse_marche", "place_marche"]},
	"belvedere": {"position": Vector3(18.9, 0.012, 5.29), "size": 0.85, "rank": 2, "facade": -90,
		"footprint": Vector2(2.37, 1.96), "route": ["parvis", "grande_rue", "traverse", "traverse_marche", "place_marche"]},
	"remparts": {"position": Vector3(-17.71, 0.012, 10.25), "size": 0.85, "rank": 3, "facade": 95.1,
		"footprint": Vector2(2.37, 1.96),
		"route": ["parvis", "grande_rue", "traverse", "traverse_rives", "traverse_ouest", "forges_est"]},
	"estacade": {"position": Vector3(-19.28, 0.012, 18.28), "size": 0.85, "rank": 3, "facade": 1.9,
		"footprint": Vector2(2.37, 1.96),
		"route": ["parvis", "grande_rue", "traverse", "traverse_rives", "traverse_ouest", "forges_est", "forges_retour"]},
	"halles": {"position": Vector3(11.9, 0.012, 9.38), "size": 0.85, "rank": 3, "facade": 180,
		"footprint": Vector2(2.37, 1.96), "route": ["parvis", "grande_rue", "traverse", "traverse_marche", "place_marche"]},
	"bosquet": {"position": Vector3(-10.69, 0.012, -23.35), "size": 0.85, "rank": 4, "facade": -176.2,
		"footprint": Vector2(2.37, 1.96),
		"route": ["parvis", "grande_rue", "traverse", "traverse_rives", "chemin_nord", "chemin_cultures"]},
	"coteau": {"position": Vector3(10.59, 0.012, -17.87), "size": 0.85, "rank": 4, "facade": -13.2,
		"footprint": Vector2(2.37, 1.96),
		"route": ["parvis", "grande_rue", "traverse", "traverse_rives", "chemin_nord", "traverse_coteau"]},
	"hauts": {"position": Vector3(-9.4, 0.012, 36.7), "size": 0.85, "rank": 5, "facade": 166.7,
		"footprint": Vector2(2.37, 1.96), "route": ["parvis", "grande_rue", "grande_rue_sud", "pont", "hauts_ouest"]},
	"tours": {"position": Vector3(10.74, 0.012, 33.28), "size": 0.85, "rank": 5, "facade": -8.0,
		"footprint": Vector2(2.37, 1.96), "route": ["parvis", "grande_rue", "grande_rue_sud", "pont", "hauts_est"]},
}

## Largeurs de chaussée : grande rue, rues secondaires, chemins de culture, ruelles et impasses.
const GRANDE := 1.8
const RUE := 1.34
const CHEMIN := 1.2
const RUELLE := 0.92
## Pas d’échantillonnage des axes lissés.
const SAMPLE := 0.5

## Rues et places, dans l’ordre du bourg. Une rue : rang d’ouverture, largeur et points de passage
## (« after » la fait partir du bout d’une autre rue, sans cassure de tracé ni de pavage).
## Une place : rang et contour, adouci au calcul ; « well », « tree », « bench » et « lantern »
## y posent le mobilier.
const STREETS := {
	# I · Parvis des Veilleurs, rue des Lanternes et traverse de fondation.
	"parvis": {"rank": 1, "outline": [Vector2(-2.4, -1.96), Vector2(2.45, -1.96), Vector2(2.96, -1.3),
		Vector2(3.02, 0.1), Vector2(2.96, 1.1), Vector2(2.3, 1.95), Vector2(1.0, 2.3), Vector2(-1.2, 2.2),
		Vector2(-2.7, 1.6), Vector2(-3.05, 0.5), Vector2(-2.98, -1.25)]},
	"grande_rue": {"rank": 1, "width": GRANDE, "path": [Vector2(0, 1.2), Vector2(0, 3.4), Vector2(0, 5.3)]},
	# La traverse court du quai des Forges au marché : rue des Forges, traverse de la Futaie,
	# traverse de fondation et rue du Marché se prolongent sans cassure.
	"forges_ouest": {"rank": 3, "width": 1.12, "path": [Vector2(-20.9, 19.9), Vector2(-21.8, 16.0),
		Vector2(-22.2, 12.0), Vector2(-21.9, 8.6)]},
	"traverse_ouest": {"rank": 3, "width": RUE, "after": "forges_ouest", "path": [Vector2(-20.5, 5.6),
		Vector2(-18.6, 4.9), Vector2(-16.3, 4.6), Vector2(-14.0, 5.0)]},
	"traverse_rives": {"rank": 2, "width": RUE, "after": "traverse_ouest", "path": [Vector2(-11.8, 5.6),
		Vector2(-9.6, 5.25), Vector2(-7.2, 6.0), Vector2(-5.0, 5.5)]},
	"traverse": {"rank": 1, "width": RUE, "after": "traverse_rives", "path": [Vector2(-2.2, 5.29),
		Vector2(0, 5.29), Vector2(2.2, 5.29), Vector2(4.4, 5.25)]},
	# II · Rue du Marché, place marchande, passage du Belvédère et ruelle du Puits.
	"traverse_marche": {"rank": 2, "width": RUE, "after": "traverse", "path": [Vector2(6.6, 4.85),
		Vector2(8.6, 4.4), Vector2(10.6, 4.7)]},
	"place_marche": {"rank": 2, "outline": [Vector2(10.3, 2.8), Vector2(11.6, 1.9), Vector2(13.0, 2.0),
		Vector2(15.4, 2.02), Vector2(16.9, 1.75), Vector2(17.9, 2.8), Vector2(17.95, 4.3), Vector2(17.93, 6.3),
		Vector2(17.3, 7.9), Vector2(15.6, 8.55), Vector2(13.0, 8.32), Vector2(10.9, 8.36), Vector2(10.05, 7.3),
		Vector2(9.8, 5.6), Vector2(9.9, 3.9)]},
	"passage_marche": {"rank": 2, "width": RUELLE, "path": [Vector2(16.9, 6.9), Vector2(19.0, 7.4),
		Vector2(20.7, 7.0)]},
	"ruelle_du_puits": {"rank": 2, "width": RUELLE, "path": [Vector2(7.6, 4.7), Vector2(7.9, 3.2),
		Vector2(7.3, 1.6), Vector2(7.7, 0.0)]},
	# III · Boucle des Forges, rue des Halles, rue des Lanternes jusqu’au quai, places et ruelles.
	"forges_est": {"rank": 3, "width": RUE, "path": [Vector2(-16.2, 4.9), Vector2(-16.05, 7.6),
		Vector2(-16.0, 10.1), Vector2(-15.4, 13.0), Vector2(-15.7, 16.5), Vector2(-15.8, 20.0)]},
	"forges_retour": {"rank": 3, "width": RUE, "path": [Vector2(-21.4, 19.85), Vector2(-19.3, 20.0),
		Vector2(-17.6, 19.9), Vector2(-15.4, 20.1)]},
	"rue_des_halles": {"rank": 3, "width": RUE, "path": [Vector2(-21.9, 12.6), Vector2(-18.5, 13.3),
		Vector2(-15.4, 13.4), Vector2(-11.5, 13.9), Vector2(-7.6, 13.8), Vector2(-3.6, 13.4), Vector2(0.4, 13.0),
		Vector2(4.2, 12.4), Vector2(8.5, 12.2), Vector2(12.0, 12.8), Vector2(14.6, 12.9)]},
	"grande_rue_sud": {"rank": 3, "width": GRANDE, "after": "grande_rue", "path": [Vector2(0, 8.2),
		Vector2(0.55, 11.0), Vector2(0.7, 14.2), Vector2(0.1, 17.6), Vector2(0, 20.6)]},
	"remontee_marche": {"rank": 3, "width": CHEMIN, "path": [Vector2(13.9, 7.8), Vector2(14.6, 10.0),
		Vector2(14.0, 11.8), Vector2(14.3, 13.3)]},
	"placette_halles": {"rank": 3, "outline": [Vector2(-2.2, 11.4), Vector2(1.2, 11.0), Vector2(3.0, 11.9),
		Vector2(2.9, 14.2), Vector2(1.0, 15.1), Vector2(-1.6, 14.9), Vector2(-2.6, 13.3)],
		"well": Vector2(2.15, 14.45), "tree": Vector2(-1.35, 11.95), "bench": [Vector2(-1.4, 14.45), 0.0],
		"lantern": Vector2(2.35, 11.85)},
	"placette_forges": {"rank": 3, "outline": [Vector2(-18.2, 3.6), Vector2(-14.9, 3.4), Vector2(-14.2, 5.2),
		Vector2(-15.0, 6.9), Vector2(-17.2, 7.1), Vector2(-18.6, 5.6)],
		"well": Vector2(-17.7, 6.3), "lantern": Vector2(-14.85, 6.2)},
	"ruelle_des_tanneurs": {"rank": 3, "width": RUELLE, "path": [Vector2(-6.4, 5.8), Vector2(-7.6, 8.2),
		Vector2(-9.6, 10.6), Vector2(-10.6, 13.6)]},
	"ruelle_du_marche": {"rank": 3, "width": RUELLE, "path": [Vector2(2.2, 12.6), Vector2(4.6, 10.7),
		Vector2(7.4, 9.2), Vector2(10.6, 7.7)]},
	"impasse_des_halles": {"rank": 3, "width": RUELLE, "path": [Vector2(7.0, 12.3), Vector2(7.4, 14.6),
		Vector2(6.8, 16.9)]},
	# IV · Route nord, chemins de culture, boucle du Coteau, rue de l’École et sa placette.
	"chemin_nord": {"rank": 4, "width": CHEMIN, "path": [Vector2(-6.2, 5.6), Vector2(-6.6, 2.0),
		Vector2(-5.8, -2.0), Vector2(-6.6, -5.8), Vector2(-6.4, -9.0), Vector2(-7.2, -13.0),
		Vector2(-6.4, -17.5), Vector2(-6.8, -22.0), Vector2(-6.3, -25.2)]},
	"chemin_cultures": {"rank": 4, "width": CHEMIN, "path": [Vector2(-19.0, -25.3), Vector2(-15.0, -24.95),
		Vector2(-10.8, -25.0), Vector2(-8.0, -25.25), Vector2(-5.7, -24.95)]},
	"chemin_moulin": {"rank": 4, "width": 1.1, "path": [Vector2(-14.1, -25.0), Vector2(-14.15, -28.4),
		Vector2(-13.95, -32.2)]},
	"chemin_lisiere": {"rank": 4, "width": 1.1, "path": [Vector2(-18.6, -32.2), Vector2(-16.0, -31.95),
		Vector2(-13.9, -32.15), Vector2(-11.2, -31.95), Vector2(-8.6, -31.8)]},
	"traverse_coteau": {"rank": 4, "width": RUE, "path": [Vector2(-6.6, -15.6), Vector2(-2.0, -16.6),
		Vector2(2.5, -17.2), Vector2(6.5, -17.0), Vector2(10.2, -16.2), Vector2(13.5, -15.4), Vector2(16.6, -14.8)]},
	"descente_marche": {"rank": 4, "width": RUE, "after": "traverse_coteau", "path": [Vector2(17.4, -11.5),
		Vector2(16.2, -7.5), Vector2(15.6, -4.0), Vector2(16.4, -0.6), Vector2(16.4, 2.3)]},
	"traverse_ecole": {"rank": 4, "width": CHEMIN, "path": [Vector2(-6.3, -8.6), Vector2(-3.0, -8.7),
		Vector2(1.0, -8.3), Vector2(5.0, -8.9), Vector2(9.0, -9.6), Vector2(12.5, -9.6), Vector2(16.6, -9.0)]},
	"placette_nord": {"rank": 4, "outline": [Vector2(-8.6, -10.4), Vector2(-6.0, -11.0), Vector2(-4.2, -10.0),
		Vector2(-4.1, -7.6), Vector2(-5.8, -6.7), Vector2(-8.2, -7.0)],
		"well": Vector2(-7.8, -7.6), "tree": Vector2(-4.7, -7.5), "lantern": Vector2(-7.9, -9.9)},
	"ruelle_coteau": {"rank": 4, "width": RUELLE, "path": [Vector2(0.8, -16.85), Vector2(2.6, -13.2),
		Vector2(5.6, -10.8), Vector2(7.6, -9.4)]},
	"impasse_du_verger": {"rank": 4, "width": RUELLE, "path": [Vector2(11.6, -9.6), Vector2(11.9, -11.6),
		Vector2(11.3, -13.4)]},
	# V · Ceinture des quais, pont, rue des Hauts et placette de la Porte.
	"ceinture_quais": {"rank": 5, "width": RUE, "path": [Vector2(-15.5, 20.1), Vector2(-11.0, 19.7),
		Vector2(-6.0, 20.0), Vector2(0.0, 21.0), Vector2(5.5, 22.0), Vector2(11.0, 21.8), Vector2(16.5, 20.6),
		Vector2(21.0, 19.8), Vector2(23.4, 19.9)]},
	"ceinture_est": {"rank": 5, "width": RUE, "path": [Vector2(23.3, 20.3), Vector2(23.6, 16.0),
		Vector2(23.1, 12.0), Vector2(23.5, 8.5), Vector2(23.3, 6.4)]},
	"passage_est": {"rank": 5, "width": RUELLE, "after": "passage_marche", "path": [Vector2(22.2, 6.8),
		Vector2(23.4, 7.0)]},
	"pont": {"rank": 5, "width": 1.72, "after": "grande_rue_sud", "path": [Vector2(0, 26.8), Vector2(0, 35.2)]},
	"hauts_ouest": {"rank": 5, "width": RUE, "path": [Vector2(-0.2, 35.0), Vector2(-3.8, 35.6),
		Vector2(-6.8, 35.4), Vector2(-9.1, 35.0), Vector2(-12.0, 34.1), Vector2(-15.2, 32.6)]},
	"hauts_est": {"rank": 5, "width": RUE, "path": [Vector2(0.2, 35.0), Vector2(3.6, 34.5),
		Vector2(7.0, 34.7), Vector2(10.6, 35.0), Vector2(14.0, 35.8), Vector2(18.2, 36.6)]},
	"placette_hauts": {"rank": 5, "outline": [Vector2(-2.2, 33.4), Vector2(1.9, 33.3), Vector2(2.7, 35.0),
		Vector2(1.8, 36.9), Vector2(-0.3, 37.3), Vector2(-2.3, 36.5), Vector2(-2.8, 34.6)],
		"tree": Vector2(1.3, 36.4), "bench": [Vector2(-0.4, 36.7), 0.0], "lantern": Vector2(-1.9, 36.0)},
	"impasse_du_quai": {"rank": 5, "width": RUELLE, "path": [Vector2(10.6, 21.8), Vector2(11.0, 23.0),
		Vector2(10.7, 23.9)]},
	"ruelle_des_hauts": {"rank": 5, "width": RUELLE, "path": [Vector2(5.6, 34.6), Vector2(6.0, 36.0),
		Vector2(5.5, 37.4)]},
	"ruelle_du_bac": {"rank": 5, "width": RUELLE, "path": [Vector2(-5.0, 35.5), Vector2(-4.4, 33.4),
		Vector2(-5.4, 31.2)]},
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
## Étals du parvis, côté ouest.
const PARVIS_STALLS := [Vector3(-3.95, -0.01, -1.15), Vector3(-3.95, -0.01, 1.40)]
## Le pont franchit la rivière sur l’axe de la grande rue.
const BRIDGE := Vector3(0, 0, 26.8)
const BRIDGE_PIERS := [23.86, 26.8, 29.74]
const GATEWAY := Vector2(0, 31.29)
const MILL := Vector2(-15.80, -22.72)
const SPINE_WIDTH := GRANDE
const LANE_WIDTH := RUE
const BOUNDS := Rect2(-26, -36, 52, 75)
const OVERVIEW_CENTER := Vector3(0, 0, 1.8)
const OVERVIEW_WIDTH := 58.0
## Distance maximale du seuil au bord de la chaussée.
const THRESHOLD_TOLERANCE := 0.15
const CURB_GAP := 0.48
## Profondeur minimale d’un axe dans la chaussée voisine pour qu’un carrefour soit franchissable.
const PASSAGE_DEPTH := 0.3
## Le même lit relie les cultures, le quai de l’Estacade et le pont des Hauts.
const RIVER := [Vector2(-54, -110), Vector2(-39, -69), Vector2(-27, -43), Vector2(-23, -34),
	Vector2(-21.8, -25), Vector2(-24.4, -15), Vector2(-27.3, -4), Vector2(-26.1, 8),
	Vector2(-26.6, 17), Vector2(-23.3, 22.9), Vector2(-16, 25.9), Vector2(-8, 25.1),
	Vector2(0, 26.8), Vector2(7.5, 28), Vector2(16.5, 26), Vector2(24, 25.4),
	Vector2(35, 28.7), Vector2(51, 26.1), Vector2(72, 32), Vector2(145, 42)]
## Rien de bâti ne s’approche du lit à moins de cette distance de son axe (berge basse comprise).
const RIVER_CLEARANCE := 2.5
## Le bourg tient sur le replat : au-delà, le relief monte vers les crêtes.
const FLAT_LAND := Rect2(-24.6, -35.3, 49.2, 73.8)
## Promenade des apprentis : perron, tour de la fontaine, grande rue et traverse.
const WALK_PATH := [
	Vector3(-1.25, 0, -1.25), Vector3(-2.35, 0, 0.10), Vector3(-1.35, 0, 1.55), Vector3(0, 0, 2.20),
	Vector3(0, 0, 5.29), Vector3(3.10, 0, 5.29),
]
## Jardins et cours, puis corridors entre quartiers ; un rang découvre plusieurs clairières.
const UNLOCK_ZONES := [
	[1, Rect2(-4.3, -7.0, 8.6, 15.8)],
	[2, Rect2(-13.6, 0.6, 27.2, 9.4)], [2, Rect2(8.6, -1.6, 13.6, 11.6)],
	[3, Rect2(-24.2, 1.4, 12.6, 21.6)], [3, Rect2(-12.0, 9.6, 28.6, 7.8)],
	[3, Rect2(-3.4, 6.8, 6.8, 14.6)], [3, Rect2(10.0, 6.6, 7.6, 9.0)],
	[4, Rect2(-10.4, -27.2, 7.8, 33.0)], [4, Rect2(-21.0, -35.2, 23.4, 20.0)],
	[4, Rect2(-8.4, -20.0, 28.0, 8.0)], [4, Rect2(-8.6, -12.4, 27.4, 7.2)], [4, Rect2(12.6, -16.6, 7.8, 19.4)],
	[5, Rect2(-19.0, 16.2, 45.0, 8.0)], [5, Rect2(-3.2, 18.0, 6.4, 18.2)],
	[5, Rect2(-17.0, 29.8, 38.2, 9.0)], [5, Rect2(19.6, 3.6, 7.0, 17.6)],
]

## Géométrie dérivée, calculée une fois : axes, abscisses, chaussées, boîtes et grille des segments.
static var _lines := {}
static var _arcs := {}
static var _surfaces := {}
static var _boxes := {}
static var _meets := {}
static var _grid := {}
static var _lamps: Array = []
const GRID_CELL := 4.0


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


## Emprise tournée de la parcelle (quatre coins sur le plan X/Z), réduite ou élargie de grow.
static func site_outline(id: String, grow := 0.0) -> PackedVector2Array:
	var center: Vector3 = SITES[id]["position"]
	var size: Vector2 = SITES[id]["footprint"]
	return rectangle(Vector2(center.x, center.z), yaw(id), size.x * 0.5 + grow, size.y * 0.5 + grow, size.y * 0.5 + grow)


## Rectangle tourné de yaw radians : demi-largeur, avant (vers la façade, +Z local) et arrière.
static func rectangle(center: Vector2, angle: float, half_width: float, front: float, rear: float) -> PackedVector2Array:
	var across := Vector2(cos(angle), -sin(angle))
	var ahead := Vector2(sin(angle), cos(angle))
	return PackedVector2Array([center - across * half_width - ahead * rear, center + across * half_width - ahead * rear,
		center + across * half_width + ahead * front, center - across * half_width + ahead * front])


## Boîte englobante de l’emprise (axes du plan) : caméra, voile et contrôles grossiers.
static func footprint(id: String) -> Rect2:
	return polygon_bounds(site_outline(id))


static func polygon_bounds(polygon: PackedVector2Array) -> Rect2:
	var area := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon:
		area = area.expand(point)
	return area


## Tronçon qui porte la porte du site : le dernier de sa route.
static func access_street(id: String) -> String:
	var route: Array = SITES[id]["route"]
	return route[route.size() - 1]


## Segment de desserte : du seuil jusqu’à l’axe du tronçon qui le dessert (dans la place pour une place).
static func access_segment(id: String) -> Array[Vector3]:
	var start := threshold(id)
	var name := access_street(id)
	var finish := start
	if id == "academie":
		finish = Vector3(PLAZA.x, 0, PLAZA.z)
	elif is_square(name):
		var inside := Vector2(start.x, start.z) + facing(id) * 1.0
		finish = Vector3(inside.x, 0, inside.y)
	else:
		var axis := closest_on_line(Vector2(start.x, start.z), centerline(name))
		finish = Vector3(axis.x, 0, axis.y)
	return [start, finish]


static func is_square(name: String) -> bool:
	return STREETS[name].has("outline")


static func street_rank(name: String) -> int:
	return int(STREETS[name]["rank"])


## Largeur de la chaussée d’une rue (0 pour une place).
static func street_width(name: String) -> float:
	return float(STREETS[name].get("width", 0.0))


## Rue qui prolonge celle-ci depuis son bout (« after »), ou "".
static func successor(name: String) -> String:
	for other: String in STREETS:
		if STREETS[other].get("after", "") == name:
			return other
	return ""


## Points de passage complets : une rue « after » commence au dernier point de sa devancière.
static func control_points(name: String) -> Array:
	var points: Array = STREETS[name]["path"].duplicate()
	var before: String = STREETS[name].get("after", "")
	if not before.is_empty():
		var previous: Array = STREETS[before]["path"]
		points.push_front(previous[previous.size() - 1])
	return points


## Axe lissé d’une rue (Catmull-Rom échantillonné) ; contour adouci d’une place (Chaikin), fermé.
static func centerline(name: String) -> PackedVector2Array:
	if not _lines.has(name):
		if is_square(name):
			_lines[name] = _smooth_outline(STREETS[name]["outline"])
		else:
			var points := control_points(name)
			var lead := Vector2.INF
			var before: String = STREETS[name].get("after", "")
			if not before.is_empty():
				var previous: Array = STREETS[before]["path"]
				lead = previous[previous.size() - 2] if previous.size() > 1 else control_points(before)[0]
			var trail := Vector2.INF
			var next := successor(name)
			if not next.is_empty():
				trail = STREETS[next]["path"][0]
			_lines[name] = _spline(points, lead, trail)
	return _lines[name]


static func _spline(points: Array, lead: Vector2, trail: Vector2) -> PackedVector2Array:
	var line := PackedVector2Array()
	var count := points.size()
	for i in count - 1:
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var before: Vector2 = points[i - 1] if i > 0 else (lead if lead != Vector2.INF else a * 2.0 - b)
		var after: Vector2 = points[i + 2] if i + 2 < count else (trail if trail != Vector2.INF else b * 2.0 - a)
		var steps := maxi(1, ceili(a.distance_to(b) / SAMPLE))
		for k in steps:
			line.append(a.cubic_interpolate(b, before, after, float(k) / steps))
	line.append(points[count - 1])
	return line


static func _smooth_outline(points: Array) -> PackedVector2Array:
	var ring := PackedVector2Array(points)
	for _pass in 1:
		var next := PackedVector2Array()
		for i in ring.size():
			var a := ring[i]
			var b := ring[(i + 1) % ring.size()]
			next.append(a.lerp(b, 0.25))
			next.append(a.lerp(b, 0.75))
		ring = next
	return ring


## Abscisses curvilignes cumulées le long de l’axe (contour fermé : jusqu’au retour au départ).
static func arcs(name: String) -> PackedFloat32Array:
	if not _arcs.has(name):
		var line := centerline(name)
		var total := PackedFloat32Array([0.0])
		var count := line.size() + (1 if is_square(name) else 0)
		for i in range(1, count):
			total.append(total[i - 1] + line[i - 1].distance_to(line[i % line.size()]))
		_arcs[name] = total
	return _arcs[name]


static func path_length(name: String) -> float:
	var total := arcs(name)
	return total[total.size() - 1]


## Abscisse du début de la rue dans la chaîne des rues qui se prolongent (pavage continu).
static func arc_offset(name: String) -> float:
	var before: String = STREETS[name].get("after", "")
	if before.is_empty():
		return 0.0
	return arc_offset(before) + path_length(before)


## Point et tangente de l’axe à l’abscisse s.
static func point_at(name: String, s: float) -> Vector2:
	var frame := _frame_at(name, s)
	return frame[0]


static func tangent_at(name: String, s: float) -> Vector2:
	var frame := _frame_at(name, s)
	return frame[1]


static func _frame_at(name: String, s: float) -> Array:
	var line := centerline(name)
	var total := arcs(name)
	var count := total.size()
	s = clampf(s, 0.0, total[count - 1])
	var low := 0
	var high := count - 1
	while high - low > 1:
		var mid := (low + high) >> 1
		if total[mid] <= s:
			low = mid
		else:
			high = mid
	var a := line[low % line.size()]
	var b := line[high % line.size()]
	var span := maxf(total[high] - total[low], 0.0001)
	return [a.lerp(b, (s - total[low]) / span), (b - a).normalized()]


## Normale à gauche de l’axe en chaque échantillon (tangente moyenne des deux segments voisins).
static func normals(name: String) -> PackedVector2Array:
	var line := centerline(name)
	var result := PackedVector2Array()
	var count := line.size()
	var closed := is_square(name)
	for i in count:
		var previous := line[(i - 1 + count) % count] if closed or i > 0 else line[i]
		var next := line[(i + 1) % count] if closed or i < count - 1 else line[i]
		var along := (next - previous).normalized()
		result.append(Vector2(along.y, -along.x))
	return result


## Chaussée d’une rue (bande de part et d’autre de l’axe) ou contour d’une place.
static func surface(name: String) -> PackedVector2Array:
	if not _surfaces.has(name):
		if is_square(name):
			_surfaces[name] = centerline(name)
		else:
			var line := centerline(name)
			var side := normals(name)
			var half := street_width(name) * 0.5
			var outline := PackedVector2Array()
			for i in line.size():
				outline.append(line[i] + side[i] * half)
			for i in range(line.size() - 1, -1, -1):
				outline.append(line[i] - side[i] * half)
			_surfaces[name] = outline
	return _surfaces[name]


static func street_bounds(name: String) -> Rect2:
	if not _boxes.has(name):
		_boxes[name] = polygon_bounds(surface(name))
	return _boxes[name]


## Distance signée au bord de la chaussée : négative dedans, positive dehors.
static func distance_to_street(point: Vector2, name: String) -> float:
	if is_square(name):
		var ring := centerline(name)
		var edge := _distance_to_polyline(point, ring, true)
		return -edge if Geometry2D.is_point_in_polygon(point, ring) else edge
	return _distance_to_polyline(point, centerline(name), false) - street_width(name) * 0.5


static func _distance_to_polyline(point: Vector2, line: PackedVector2Array, closed: bool) -> float:
	var nearest := INF
	var count := line.size()
	for i in range(1, count + (1 if closed else 0)):
		var a := line[i - 1]
		var b := line[i % count]
		nearest = minf(nearest, point.distance_to(Geometry2D.get_closest_point_to_segment(point, a, b)))
	return nearest


static func closest_on_line(point: Vector2, line: PackedVector2Array) -> Vector2:
	var best := line[0]
	var nearest := INF
	for i in range(1, line.size()):
		var candidate := Geometry2D.get_closest_point_to_segment(point, line[i - 1], line[i])
		var d := point.distance_squared_to(candidate)
		if d < nearest:
			nearest = d
			best = candidate
	return best


## Altitude du relief (distance : à l’axe de la rivière) : replat du bourg, berges basses et, au-delà
## de FLAT_LAND, collines puis crêtes. Partagée par le maillage du relief et la campagne.
static func elevation(x: float, z: float, distance: float) -> float:
	var edge := maxf(absf(x) - 24.4, maxf(-z - 35.3, z - 38.5))
	var hill := smoothstep(0.5, 11.0, edge)
	var undulation := 1.65 + 0.86 * sin(x * 0.21 + z * 0.13) + 0.79 * cos(z * 0.31 - x * 0.095)
	undulation += smoothstep(7.0, 32.0, edge) * (3.1 + 2.55 * sin(z * 0.13) + 2.35 * cos(x * 0.17))
	return lerpf(-0.87, hill * undulation - 0.065, smoothstep(0.83, 2.4, distance))


## Distance à l’axe de la rivière.
static func river_distance(p: Vector2) -> float:
	var nearest := INF
	for k in range(1, RIVER.size()):
		var a: Vector2 = RIVER[k - 1]
		var b: Vector2 = RIVER[k]
		# La boîte englobante évite les projections inutiles.
		if p.x < minf(a.x, b.x) - 5 or p.x > maxf(a.x, b.x) + 5 or p.y < minf(a.y, b.y) - 5 or p.y > maxf(a.y, b.y) + 5:
			continue
		var point := Geometry2D.get_closest_point_to_segment(p, a, b)
		nearest = minf(nearest, p.distance_to(point))
	return nearest


## Plus petite distance entre un polygone et l’axe de la rivière.
static func polygon_river_distance(polygon: PackedVector2Array) -> float:
	var nearest := INF
	for k in range(1, RIVER.size()):
		var a: Vector2 = RIVER[k - 1]
		var b: Vector2 = RIVER[k]
		for i in polygon.size():
			var points := Geometry2D.get_closest_points_between_segments(polygon[i], polygon[(i + 1) % polygon.size()], a, b)
			nearest = minf(nearest, points[0].distance_to(points[1]))
	return nearest


## Grille des segments d’axe de toutes les rues : les requêtes de voisinage ne parcourent que les cases utiles.
static func _segment_grid() -> Dictionary:
	if _grid.is_empty():
		for name: String in STREETS:
			var line := centerline(name)
			var count := line.size()
			var closed := is_square(name)
			for i in range(1, count + (1 if closed else 0)):
				var a := line[i - 1]
				var b := line[i % count]
				var low := Vector2i(floori(minf(a.x, b.x) / GRID_CELL), floori(minf(a.y, b.y) / GRID_CELL))
				var high := Vector2i(floori(maxf(a.x, b.x) / GRID_CELL), floori(maxf(a.y, b.y) / GRID_CELL))
				for cx in range(low.x, high.x + 1):
					for cz in range(low.y, high.y + 1):
						var cell := Vector2i(cx, cz)
						if not _grid.has(cell):
							_grid[cell] = []
						_grid[cell].append([name, a, b])
	return _grid


## Rues dont la chaussée s’approche d’un point à moins de reach : {nom: distance signée au bord}.
static func streets_near(point: Vector2, reach: float) -> Dictionary:
	var grid := _segment_grid()
	var found := {}
	var radius := maxf(reach, 0.0) + GRANDE * 0.5
	for cx in range(floori((point.x - radius) / GRID_CELL), floori((point.x + radius) / GRID_CELL) + 1):
		for cz in range(floori((point.y - radius) / GRID_CELL), floori((point.y + radius) / GRID_CELL) + 1):
			for segment: Array in grid.get(Vector2i(cx, cz), []):
				var name: String = segment[0]
				var d := point.distance_to(Geometry2D.get_closest_point_to_segment(point, segment[1], segment[2]))
				d -= street_width(name) * 0.5
				if d < found.get(name, INF):
					found[name] = d
	for name: String in found.keys():
		if is_square(name):
			found[name] = distance_to_street(point, name)
		if found[name] > reach:
			found.erase(name)
	return found


## Le polygone mord-il sur la chaussée (élargie de margin) d’une des rues données ?
static func polygon_hits_streets(polygon: PackedVector2Array, names: Array, margin := 0.0) -> bool:
	var box := polygon_bounds(polygon).grow(margin + 0.01)
	# Les places se testent par leur contour ; les rues par les seuls segments d’axe des cases voisines.
	for name: String in names:
		if is_square(name) and street_bounds(name).grow(margin).intersects(box):
			var ring := centerline(name)
			if margin > 0.0:
				var grown := Geometry2D.offset_polygon(ring, margin)
				ring = grown[0] if not grown.is_empty() else ring
			if not Geometry2D.intersect_polygons(polygon, ring).is_empty():
				return true
	var grid := _segment_grid()
	var reach := box.grow(GRANDE * 0.5)
	var seen := {}
	for cx in range(floori(reach.position.x / GRID_CELL), floori(reach.end.x / GRID_CELL) + 1):
		for cz in range(floori(reach.position.y / GRID_CELL), floori(reach.end.y / GRID_CELL) + 1):
			for segment: Array in grid.get(Vector2i(cx, cz), []):
				var name: String = segment[0]
				if is_square(name) or not names.has(name):
					continue
				var a: Vector2 = segment[1]
				var b: Vector2 = segment[2]
				var half := street_width(name) * 0.5 + margin
				if not Rect2(a, Vector2.ZERO).expand(b).grow(half).intersects(box):
					continue
				var key := Vector4(a.x, a.y, b.x, b.y)
				if seen.has(key):
					continue
				seen[key] = true
				if Geometry2D.is_point_in_polygon(a, polygon):
					return true
				for k in polygon.size():
					var points := Geometry2D.get_closest_points_between_segments(polygon[k], polygon[(k + 1) % polygon.size()], a, b)
					if points[0].distance_to(points[1]) < half:
						return true
	return false


## Deux tronçons communiquent si l’axe de l’un entre d’au moins PASSAGE_DEPTH dans la chaussée de l’autre.
static func streets_meet(a: String, b: String) -> bool:
	var key := "%s|%s" % ([a, b] if a < b else [b, a])
	if not _meets.has(key):
		var meet := false
		if street_bounds(a).grow(0.5).intersects(street_bounds(b)):
			meet = _enters(a, b) or _enters(b, a)
		_meets[key] = meet
	return _meets[key]


static func _enters(a: String, b: String) -> bool:
	var probes := centerline(a)
	if is_square(a):
		probes = probes.duplicate()
		var middle := Vector2.ZERO
		for point in probes:
			middle += point
		probes.append(middle / probes.size())
	var box := street_bounds(b).grow(0.5)
	for point in probes:
		if box.has_point(point) and distance_to_street(point, b) < -PASSAGE_DEPTH:
			return true
	return false


## Tronçons ouverts : ceux du rang de l’Académie, plus la route ponctuelle de chaque lot
## déjà accessible au-delà de ce rang (ancien terrain bâti, ancien chantier).
static func open_streets(level: int, accessible: Array) -> Array[String]:
	var names: Array[String] = []
	for name: String in STREETS:
		if street_rank(name) <= level:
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
		if street_rank(name) > level:
			spurs.append(name)
	return spurs


static func street_rects(names: Array) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for name: String in names:
		rects.append(street_bounds(name))
	return rects


## Tronçons atteints depuis le parvis en restant sur la chaussée.
static func reachable_streets(names: Array) -> Array[String]:
	var reached: Array[String] = []
	if not names.has("parvis"):
		return reached
	reached.append("parvis")
	var index := 0
	while index < reached.size():
		var here: String = reached[index]
		for name: String in names:
			if not reached.has(name) and streets_meet(here, name):
				reached.append(name)
		index += 1
	return reached


## Le seuil du site touche-t-il le bord (ou l’intérieur) d’un des tronçons donnés ?
static func threshold_served(id: String, names: Array) -> bool:
	var door := threshold(id)
	var point := Vector2(door.x, door.z)
	for name: String in names:
		if street_bounds(name).grow(THRESHOLD_TOLERANCE).has_point(point) \
				and distance_to_street(point, name) <= THRESHOLD_TOLERANCE:
			return true
	return false


## Réverbères le long des rues : un tous les 6,5 unités environ, en quinconce, au bord extérieur de la
## bordure ; jamais sur une autre chaussée, un seuil, une parcelle ou la berge. [position, rue].
static func lamp_spots() -> Array:
	if _lamps.is_empty():
		var doors: Array[Vector2] = []
		for id: String in SITES:
			var door := threshold(id)
			doors.append(Vector2(door.x, door.z))
		for name: String in STREETS:
			if is_square(name) or street_width(name) < RUE:
				continue
			var length := path_length(name)
			var count := floori((length - 1.5) / 6.5)
			for i in count + 1:
				var s := 1.6 + i * 6.5 + (1.0 if hash(name) % 2 == 0 else 0.0)
				if s > length - 1.2:
					continue
				var along := tangent_at(name, s)
				var side := 1.0 if i % 2 == 0 else -1.0
				var spot := point_at(name, s) + Vector2(along.y, -along.x) * side * (street_width(name) * 0.5 + 0.06)
				var clear := river_distance(spot) > RIVER_CLEARANCE + 0.3
				for other: String in streets_near(spot, -0.02):
					clear = false
				for door in doors:
					clear = clear and door.distance_to(spot) > 1.0
				for id: String in SITES:
					clear = clear and not Geometry2D.is_point_in_polygon(spot, site_outline(id, 0.35))
				if clear:
					_lamps.append([spot, name])
	return _lamps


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
