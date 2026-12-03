extends RefCounted
## Stable axial coordinates and terrain for the valley.

const RADIUS := 42
const ORIGIN := "0:0"
const SOLO_KEY := "territoires_hexagones"
const CAPITALS := {
	"1": [ORIGIN, "Pandagart", "0:1"],
	"2": ["2:2", "Lunargent", "2:3"],
}
const NEIGHBORS := [Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1),
	Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1)]
const TERRAINS := {
	"plaine": "Plaine", "foret": "Forêt", "colline": "Colline",
	"montagne": "Montagne", "lande": "Lande", "eau": "Eau",
}
const KINGDOMS := {
	"-3:0": ["aube", "Clairval", "aube"], "2:-2": ["cendres", "Cendrecime", "cendres"],
	"-12:10": ["regain", "Haut-Regain", "humains"], "16:-14": ["silex", "Silexbourg", "humains"],
	"14:6": ["brume", "Brumelac", "cendres"], "-9:19": ["cerf", "Val-du-Cerf", "aube"],
}
const LANDMARKS := {
	"0:0": ["Pandagart", "colline", 2], "1:0": ["Bois des Lanternes", "foret", 3],
	"1:-1": ["Col des Veilleurs", "colline", 2], "0:-1": ["Promontoire du Guet", "colline", 2],
	"0:1": ["Prairie des Halles", "plaine", 2], "1:1": ["Prés du Gué", "plaine", 3],
	"-1:1": ["Jardins de la Source", "plaine", 2], "-1:0": ["Vallon de la Mine", "colline", 3],
	"2:0": ["Lisière des Maraudeurs", "foret", 3], "2:1": ["Prairie Lunaire", "plaine", 3],
	"-3:1": ["Ancienne Route de Sel", "colline", 2], "2:-1": ["Crête des Schistes", "colline", 3],
	"-2:1": ["Colerive", "colline", 2], "-1:2": ["Terres des Granges", "plaine", 3],
	"0:2": ["Anse des Lucioles", "lande", 2], "1:-2": ["Tour de la Belette", "foret", 2],
	"-2:0": ["Pinède du Guet", "foret", 2], "3:-2": ["Champ de Pavots", "plaine", 3],
	"4:-2": ["Cavernes aux Lueurs", "montagne", 3], "4:-3": ["Landes de Verre", "lande", 3],
	"3:0": ["Vigie des Saules", "foret", 3], "2:3": ["Mare du Grand Hibou", "plaine", 3],
	"-1:4": ["Pont du Cerf", "foret", 2], "-2:5": ["Serres de l’Orage", "plaine", 3],
	"-1:-3": ["Source des Veilleurs", "colline", 3], "1:-4": ["Cloche du Nord", "lande", 2],
	"2:4": ["Ressac d’Argent", "lande", 2], "3:4": ["Cairn du Bout du Val", "montagne", 3],
	"3:-1": ["Affleurement des Silex", "colline", 2],
	# Deux anciennes cases d’eau pour préserver les gisements déjà exploitables.
	"-1:-7": ["Éboulis du Givre", "montagne", 2],
	"9:3": ["Croupe des Scories", "montagne", 2],
}
const RAID_SITES := ["2:0", "-3:1"]
# Deux ou trois paires terrestres par essence. Chaque paire a la même qualité et la
# même distance à la capitale la plus proche, avec une case de chaque côté.
# Les coordonnées fixes gardent les gisements visibles stables entre parties.
const ESSENCE_SITES := {
	"ambre_de_lisiere": ["8:-7", "-6:9", "-10:2", "12:-8"], # 8 et 10 cases, forêts
	"givre_de_scories": ["-1:-7", "9:3", "-5:-10", "17:-13", "-18:0", "20:-14"], # 8, 15 et 18 cases
	"foudre_de_veine": ["-14:12", "16:-10", "-7:-9", "18:-9"], # 14 et 16 cases, collines
}
# Une unité par jour et par poste sur un filon de qualité 1.
const ESSENCE_RATE := 0.04
const SPECIALTY_BONUS := 1.5
## Une case instable, au-delà de la capacité d’influence (territory_influence.gd), produit moitié moins.
const UNSTABLE_KEY := "unstable_since"
const UNSTABLE_YIELD := 0.5
const DEPOSIT_RICHNESS := {
	"bois": [9.0, 11.0, 13.0], "pierre": [6.0, 8.0, 10.0],
	"vivres": [8.0, 10.0, 12.0], "herbes": [5.0, 7.0, 9.0],
	"fer": [4.0, 5.0, 6.0], "cristaux": [2.0, 3.0, 4.0],
}


static func key(cell: Vector2i) -> String:
	return "%s:%s" % [cell.x, cell.y]


static func coordinates(id: String) -> Vector2i:
	return Vector2i(int(id.get_slice(":", 0)), int(id.get_slice(":", 1)))


static func distance(a: Vector2i, b := Vector2i.ZERO) -> int:
	var delta := a - b
	return maxi(maxi(absi(delta.x), absi(delta.y)), absi(delta.x + delta.y))


static func valid(id: String) -> bool:
	if id.count(":") != 1:
		return false
	var cell := coordinates(id)
	return id == key(cell) and distance(cell) <= RADIUS


## Abscisse du cours à une rangée axiale. Les lieux fixes priment sur ce tracé.
static func river_column(row: int) -> int:
	return roundi(5.0 + sin(row * 0.21) * 4.6 + cos(row * 0.37) * 1.9)


static func _offshore(cell: Vector2i) -> bool:
	var bearing := atan2(cell.y * 1.5, cell.x + cell.y * .5)
	var shoreline := 35.0 + sin(bearing * 3.0) * 4.2 + cos(bearing * 5.0 + 1.15) * 2.65
	return distance(cell) > shoreline


static func is_river(cell: Vector2i) -> bool:
	return cell.x == river_column(cell.y) and not LANDMARKS.has(key(cell)) and not KINGDOMS.has(key(cell)) and not _offshore(cell)


static func terrain(cell: Vector2i) -> String:
	var id := key(cell)
	if LANDMARKS.has(id):
		return LANDMARKS[id][1]
	if KINGDOMS.has(id):
		return "plaine"
	var q := float(cell.x)
	var r := float(cell.y)
	if _offshore(cell):
		return "eau"
	var river := river_column(cell.y)
	var moisture := cos((q + r) * 0.20) + sin(r * 0.42) * 0.63 + sin(q * 0.56 - r * 0.12) * 0.39
	var relief := cos(q * 0.3 - r * 0.12) * 0.66 + sin((q - r) * 0.24) * 0.76 + cos(r * 0.49) * 0.32
	if cell.x == river or (distance(cell) > 33 and moisture < -0.82):
		return "eau"
	if relief > 1.08:
		return "montagne"
	if relief > 0.57:
		return "colline"
	if moisture > 0.50:
		return "foret"
	return "lande" if moisture < -0.89 else "plaine"


static func quality(cell: Vector2i) -> int:
	var landmark: Array = LANDMARKS.get(key(cell), [])
	if not landmark.is_empty():
		return landmark[2]
	var richness := sin(cell.x * 0.58 + cell.y * 0.23) + cos(cell.y * 0.42 - cell.x * 0.31)
	return 3 if richness > 0.95 else (1 if richness < -0.45 else 2)


## Richesse par homme et par heure. Les essences remplacent le gisement ordinaire.
static func deposit(id: String) -> Dictionary:
	if not valid(id):
		return {}
	var cell := coordinates(id)
	var ground := terrain(cell)
	if ground == "eau":
		return {}
	var grade := quality(cell)
	for essence in ESSENCE_SITES:
		if id in ESSENCE_SITES[essence]:
			return {"resource": essence, "richness": grade * ESSENCE_RATE}
	var resource := ""
	match ground:
		"foret": resource = "bois"
		"colline": resource = "pierre"
		"montagne": resource = "cristaux" if grade == 3 else "fer"
		"plaine": resource = "herbes" if grade == 1 else "vivres"
		"lande": resource = "herbes"
	return {"resource": resource, "richness": DEPOSIT_RICHNESS[resource][grade - 1]}


static func essence_deposits() -> Dictionary:
	var result := {}
	for ids: Array in ESSENCE_SITES.values():
		for id: String in ids:
			result[id] = deposit(id)
	return result


static func deposit_slots(id: String, plot: Dictionary) -> int:
	if plot.is_empty() or deposit(id).is_empty():
		return 0
	var level := maxi(0, int(plot["level"])) if plot["building"] in ["ferme", "scierie", "carriere"] else 0
	return quality(coordinates(id)) + level


static func deposit_output(id: String, plot: Dictionary, specialty: String, workers: int) -> Dictionary:
	var site := deposit(id)
	if site.is_empty() or plot.is_empty() or plot.get("damaged", false):
		return {}
	var resource: String = site["resource"]
	var bonus := SPECIALTY_BONUS if resource == specialty else 1.0
	return {resource: mini(workers, deposit_slots(id, plot)) * float(site["richness"]) * bonus}


static func deposit_assignment_blocker(plot: Dictionary) -> String:
	if plot.get("damaged", false):
		return "Cette exploitation est endommagée. Réparez-la avant d'y affecter un habitant."
	return ""


static func production_multiplier(atlas: Dictionary, id: String) -> float:
	var steady := UNSTABLE_YIELD if atlas.get("tiles", {}).get(id, {}).has(UNSTABLE_KEY) else 1.0
	return float(atlas.get("war_effects", {}).get(id, 1.0)) * steady


static func title(id: String) -> String:
	if KINGDOMS.has(id):
		return KINGDOMS[id][1]
	if LANDMARKS.has(id):
		return LANDMARKS[id][0]
	return TERRAINS[terrain(coordinates(id))] + " · " + id.replace(":", ", ")
