extends RefCounted
## Stable axial coordinates and terrain for the valley.

const RADIUS := 42
const ORIGIN := "0:0"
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
	"-3:0": ["aube", "Clairval"], "2:-2": ["cendres", "Cendrecime"],
	"-12:10": ["regain", "Haut-Regain"], "16:-14": ["silex", "Silexbourg"],
	"14:6": ["brume", "Brumelac"], "-9:19": ["cerf", "Val-du-Cerf"],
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
}
const LEGACY_OUTPOSTS := {
	"futaies_basses": "1:0", "prairie_lunaire": "2:1", "guet_roses": "-1:1", "silex_noirs": "3:-1",
	"anse": "0:2", "tour_belette": "1:-2", "schiste": "2:-1", "pin": "-2:0", "pavot": "3:-2",
	"ancienne_route": "-3:1", "colerive": "-2:1", "grange": "-1:2", "lueurs": "4:-2", "verre": "4:-3",
	"vigie": "3:0", "mare": "2:3", "pont": "-1:4", "serres": "-2:5", "source": "-1:-3",
	"cloche": "1:-4", "ressac": "2:4", "cairn": "3:4",
}
const RAID_SITES := ["2:0", "-3:1"]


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


static func terrain(cell: Vector2i) -> String:
	var id := key(cell)
	if LANDMARKS.has(id):
		return LANDMARKS[id][1]
	if KINGDOMS.has(id):
		return "plaine"
	var q := float(cell.x)
	var r := float(cell.y)
	var offshore := atan2(r * 1.5, q + r * 0.5)
	var shoreline := 35.0 + sin(offshore * 3.0) * 4.2 + cos(offshore * 5.0 + 1.15) * 2.65
	if distance(cell) > shoreline:
		return "eau"
	var river := roundi(5.0 + sin(r * 0.21) * 4.6 + cos(r * 0.37) * 1.9)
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


static func title(id: String) -> String:
	if KINGDOMS.has(id):
		return KINGDOMS[id][1]
	if LANDMARKS.has(id):
		return LANDMARKS[id][0]
	return TERRAINS[terrain(coordinates(id))] + " · " + id.replace(":", ", ")
