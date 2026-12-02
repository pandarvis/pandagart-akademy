extends RefCounted
## Âges de la ville (Ville v2) : du hameau à la cité selon le niveau de l’Académie.
## L’âge ne change aucune règle du jeu : il habille le plan.
##   I   Hameau       chemins de terre battue, chaumières basses, clôtures de bois
##   II  Village      chemins empierrés, premiers commerces (boulangerie, auberge), puits du marché
##   III Bourg        rues pavées, maisons à étage, halle, lanternes, palissade de bois en lisière
##   IV  Petite ville maisons de pierre, tuile puis ardoise, places à statue, porte fortifiée
##   V   Cité         remparts et tours, grande avenue dallée, monument, bannières, fenêtres éclairées
## Une maison de décor garde son adresse, sa place et son orientation (city_quarters.gd) ; seul son
## habit change. Chaque adresse tire une fois ses seuils de modernité, puis chaque âge les compare à
## ses propres seuils, croissants d’un âge à l’autre : la même ville revient à chaque chargement et
## une maison ne régresse jamais (chaume → tuile → ardoise, bois → torchis → colombage → pierre,
## un puis deux niveaux).

const Layout = preload("res://scripts/city_layout.gd")
const Kit = preload("res://scripts/city_kit.gd")

const COUNT := 5
## Seuils de chaque âge (part des adresses, cumulée) : toitures, murs, étages, commerces, vitrages.
## « slate »/« tile » : sous le premier seuil l’ardoise, sous le second la tuile, au-delà le chaume.
## « stone »/« timber »/« plaster » : pierre, colombage, torchis ; au-delà le bois.
const AGES := [
	{"name": "Hameau", "ground": "terre", "slate": 0.0, "tile": 0.0, "stone": 0.0, "timber": 0.0,
		"plaster": 0.38, "upper": 0.0, "low": 0.84, "shops": 0.0, "extra_shops": 0.0, "lit": 0.18,
		"fence": true, "lamps": false, "banners": false, "enclosure": "", "path": "#9c8667"},
	{"name": "Village", "ground": "empierre", "slate": 0.0, "tile": 0.5, "stone": 0.0, "timber": 0.3,
		"plaster": 0.8, "upper": 0.22, "low": 0.94, "shops": 0.5, "extra_shops": 0.0, "lit": 0.25,
		"fence": true, "lamps": false, "banners": false, "enclosure": "", "path": "#a89b85"},
	{"name": "Bourg", "ground": "pave", "slate": 0.1, "tile": 0.9, "stone": 0.15, "timber": 0.7,
		"plaster": 0.97, "upper": 0.55, "low": 1.0, "shops": 0.8, "extra_shops": 0.06, "lit": 0.33,
		"fence": false, "lamps": true, "banners": false, "enclosure": "palissade", "path": "#b9ad97"},
	{"name": "Petite ville", "ground": "pave_regulier", "slate": 0.48, "tile": 1.0, "stone": 0.58,
		"timber": 0.9, "plaster": 1.0, "upper": 0.8, "low": 1.0, "shops": 1.0, "extra_shops": 0.14,
		"lit": 0.42, "fence": false, "lamps": true, "banners": false, "enclosure": "porte", "path": "#c0b5a2"},
	{"name": "Cité", "ground": "dallage", "slate": 0.8, "tile": 1.0, "stone": 0.88, "timber": 1.0,
		"plaster": 1.0, "upper": 0.95, "low": 1.0, "shops": 1.0, "extra_shops": 0.24, "lit": 0.62,
		"fence": false, "lamps": true, "banners": true, "enclosure": "remparts", "path": "#cbc2b2"},
]
## Bordures : planches (I), moellons (II), pierre (III), pierre de taille (IV), pierre blanche (V).
const CURBS := [
	{"colors": ["#7a5b45", "#8a6a4e", "#6b4f3d"], "top": 0.075, "half": 0.05},
	{"colors": ["#8f877c", "#9a8f80", "#857d74"], "top": 0.085, "half": 0.07},
	{"colors": ["#aba298", "#a59d93", "#b6ab98"], "top": 0.10, "half": 0.065},
	{"colors": ["#bdb4a6", "#c4baa9", "#b3aa9c"], "top": 0.11, "half": 0.07},
	{"colors": ["#d6cfc1", "#cfc6b6", "#ddd5c6"], "top": 0.12, "half": 0.075},
]
const ROOF_ORDER := ["chaume", "tuile", "ardoise"]
const WALL_ORDER := ["bois", "torchis", "colombage", "pierre"]
const THATCH := ["#c9a55a", "#bf9a50", "#d2b169", "#b48c4c"]
const TILES := ["#984630", "#a65a3a", "#7e4b3d", "#b0603f", "#8f4a33"]
const SLATES := ["#45546d", "#3f5a66", "#5c6074", "#4b5366", "#3e4c5f"]
## Planches de bardage (teintes du kit : matériau bardage) et pierres de façade.
const PLANKS := ["#8a6a4e", "#7a5b45", "#95764f", "#846b5b"]
const STONES := ["#b4ada2", "#b0aaa0", "#b8b0a2", "#aea89a", "#b5ab9b"]
const BANNERS := ["#8a3b45", "#35507a", "#c49b3d", "#4f6e4a"]
const BEAM := "#6b4f3d"
const IRON := "#38444d"
const BRONZE := "#ae813e"
const MARBLE := "#e2dccd"
const WALL_STONE := "#a8a092"
const WALL_CAP := "#c3b9a8"
## Centre du tracé radial de l’enceinte (entre l’Académie et la grande rue).
const CENTER := Vector2(0, 2.0)
const BINS := 160
## Demi-épaisseur réservée au tracé (mur, tours, portes) et recul au bâti, par sorte d’enceinte.
const CLEARANCE := {"palissade": 0.35, "porte": 0.9, "remparts": 0.8}
const MARGIN := {"palissade": 0.9, "porte": 1.35, "remparts": 1.3}
## Points d’appui des portes : la porte s’ouvre sur le tracé, au plus près de chaque appui.
const GATE_ANCHORS := {
	"palissade": [Vector2(0, 21.0)],
	"porte": [Vector2(0, 21.0)],
	"remparts": [Vector2(0, 41.0), Vector2(-6.5, -37.0), Vector2(26.0, 7.0)],
}
## En deçà de cette distance à l’axe de la rivière, l’enceinte s’interrompt (la rivière fait douve).
const WET := 2.25
const PIECE := 0.5
const TOWER_SPACING := 8.0
const TOWER_RADIUS := 0.6

## Dessinateur : le kit des modèles (city_kit.gd) ou la scène de la cité.
var m
var prism := PrismMesh.new()
static var _spots := {}


func _init(drawer) -> void:
	m = drawer
	prism.size = Vector3.ONE


static func age_of(level: int) -> int:
	return clampi(level, 1, COUNT)


static func spec(age: int) -> Dictionary:
	return AGES[age_of(age) - 1]


static func title(age: int) -> String:
	return spec(age)["name"]


## Sol des rues à cet âge : terre, empierre, pave, pave_regulier ou dallage.
static func ground(age: int) -> String:
	return spec(age)["ground"]


static func curb(age: int) -> Dictionary:
	return CURBS[age_of(age) - 1]


## Tirage stable (0 à 1) d’une clef d’adresse.
static func unit(key: String) -> float:
	return float(hash(key) & 0xFFFFFF) / 16777216.0


static func _among(key: String, tones: Array) -> String:
	return tones[int(unit(key) * tones.size()) % tones.size()]


## Habit d’une maison de décor à un âge : toiture, murs, étages, hauteur, commerce, vitrages, clôture.
static func dress(house: Dictionary, age: int) -> Dictionary:
	age = age_of(age)
	var cut: Dictionary = spec(age)
	var key: String = house["address"]
	var look: Dictionary = house["look"]
	var result := {"age": age}
	var u_roof := unit(key + "|toit")
	var roof_kind: String = "ardoise" if u_roof < float(cut["slate"]) else ("tuile" if u_roof < float(cut["tile"]) else "chaume")
	result["roof_kind"] = roof_kind
	var u_wall := unit(key + "|mur")
	var wall_kind := "bois"
	if u_wall < float(cut["stone"]):
		wall_kind = "pierre"
	elif u_wall < float(cut["timber"]):
		wall_kind = "colombage"
	elif u_wall < float(cut["plaster"]):
		wall_kind = "torchis"
	result["wall_kind"] = wall_kind
	# Une maison née haute (gabarit à deux niveaux) prend son étage plus tôt que les autres.
	var u_up := unit(key + "|etage") * (0.55 if int(look["storeys"]) == 2 else 1.0)
	var storeys := 2 if u_up < float(cut["upper"]) else 1
	result["storeys"] = storeys
	var u_height := unit(key + "|hauteur")
	var h := lerpf(0.86, 1.02, u_height) if storeys == 1 else lerpf(1.42, 1.60, u_height)
	result["h"] = h * float(cut["low"])
	result["rise"] = float(look["rise"]) * (1.12 if roof_kind == "chaume" else (1.06 if roof_kind == "ardoise" else 1.0))
	var roof: String = look["roof"]
	match roof_kind:
		"chaume":
			roof = _among(key + "|chaume", THATCH)
		"tuile":
			if not TILES.has(roof):
				roof = _among(key + "|tuile", TILES)
		_:
			if not SLATES.has(roof):
				roof = _among(key + "|ardoise", SLATES)
	result["roof"] = roof
	match wall_kind:
		"bois":
			result["wall"] = _among(key + "|planche", PLANKS)
		"pierre":
			result["wall"] = _among(key + "|pierre", STONES)
		_:
			result["wall"] = look["plaster"]
	result["timber"] = wall_kind == "colombage"
	var shop := ""
	if age >= 2:
		var u_shop := unit(key + "|commerce")
		if (bool(house["trade"]) and u_shop < float(cut["shops"])) \
				or (bool(house.get("main", false)) and u_shop < float(cut["extra_shops"])):
			var u_kind := unit(key + "|enseigne")
			shop = "auberge" if storeys == 2 and u_kind < 0.34 else ("boulangerie" if u_kind < 0.67 else "echoppe")
	result["shop"] = shop
	result["lit_rate"] = float(cut["lit"])
	result["fence"] = bool(cut["fence"]) and not bool(look.get("row", true)) and float(look.get("recul", 0.0)) > 0.36
	result["banner"] = bool(cut["banners"]) and storeys == 2 and unit(key + "|banniere") < 0.22
	result["banner_color"] = _among(key + "|couleur", BANNERS)
	result["path"] = cut["path"]
	return result


## Fenêtre allumée ? Tirage par adresse, par âge et par baie.
static func lit(dress_of: Dictionary, key: String, slot: int) -> bool:
	return unit("%s|%d|%d" % [key, int(dress_of["age"]), slot]) < float(dress_of["lit_rate"])


func _hint(finish: StringName) -> StringName:
	if not "finish_hint" in m:
		return &""
	var previous: StringName = m.finish_hint
	m.finish_hint = finish
	return previous


static func _darker(color: String, amount: float) -> String:
	return "#" + Color(color).darkened(amount).to_html(false)


static func _anchor(parent: Node3D, at: Vector3, yaw := 0.0) -> Node3D:
	var node := Node3D.new()
	node.position = at
	node.rotation.y = yaw
	parent.add_child(node)
	return node


# --- Toitures --------------------------------------------------------------------------------------

## Toit à deux pans dont le faîtage suit Z (pignons en ±Z) : chaume, tuile ou ardoise.
## p est le milieu de l’égout ; w la portée, d la longueur, h la hauteur du faîtage.
func roof(root: Node3D, p: Vector3, w: float, d: float, h: float, kind: String, color: String) -> void:
	if kind == "chaume":
		_thatch(root, p, w, d, h, color)
		return
	var previous := _hint(Kit.ARDOISE)
	var shell: MeshInstance3D = m._mesh(root, p + Vector3.UP * h * .5, prism, color, false)
	shell.scale = Vector3(w, h, d)
	var course := _darker(color, 0.22 if kind == "tuile" else 0.3)
	m._box(root, p + Vector3.UP * (h + .016), Vector3(.095, .06, d + .04), course if kind == "tuile" else "#596276")
	var pitch := atan2(h, w * .5)
	var rows: Array = [.34, .67] if kind == "tuile" else [.25, .5, .75]
	for side: float in [-1, 1]:
		var normal := Vector3(side * h, w * .5, 0).normalized()
		for f: float in rows:
			var strip: MeshInstance3D = m._box(root, p + Vector3(side * w * .5 * (1.0 - f), h * f, 0) + normal * .012,
				Vector3(.06 if kind == "tuile" else .035, .026 if kind == "tuile" else .018, d + .01), course)
			strip.rotation.z = -side * pitch
	_hint(previous)
	for side: float in [-1, 1]:
		m._box(root, p + Vector3(side * w * .495, 0, 0), Vector3(.07, .09, d + .04), BEAM)


## Chaume : un volume épais au débord généreux qui couvre les pignons, faîtage arrondi et lèvre d’égout.
func _thatch(root: Node3D, p: Vector3, w: float, d: float, h: float, color: String) -> void:
	var previous := _hint(Kit.ENDUIT)
	var shell: MeshInstance3D = m._mesh(root, p + Vector3.UP * (h * .5 - .03), prism, color, false)
	shell.scale = Vector3(w + .16, h + .1, d + .2)
	var deep := _darker(color, 0.2)
	var ridge: MeshInstance3D = m._cylinder(root, p + Vector3.UP * (h + .04), .08, .08, d + .24, deep, 7)
	ridge.rotation.x = PI * .5
	var pitch := atan2(h, w * .5)
	for side: float in [-1, 1]:
		var lip: MeshInstance3D = m._box(root, p + Vector3(side * (w + .16) * .47, .0, 0), Vector3(.12, .08, d + .22), deep)
		lip.rotation.z = -side * pitch
	_hint(previous)


# --- Murs ------------------------------------------------------------------------------------------

## Habit des murs sur rue et sur cour : bardage de planches (bois) ou pierre de taille (pierre :
## chaînes d’angle, assises et soubassement clair).
func wall_trim(body: Node3D, kind: String, w: float, h: float, front: float, wall: String) -> void:
	for face: float in [1, -1]:
		var z := face * (front + .006)
		match kind:
			"bois":
				var count := maxi(3, roundi(w / 0.26))
				for i in count + 1:
					var x := -w * .5 + .03 + (w - .06) * float(i) / count
					m._box(body, Vector3(x, h * .5 + .12, z), Vector3(.026, h - .04, .03), BEAM)
				m._box(body, Vector3(0, .2, z + face * .002), Vector3(w + .02, .06, .035), BEAM)
			"pierre":
				var light := "#" + Color(wall).lightened(0.2).to_html(false)
				var joint := _darker(wall, 0.16)
				# Chaînes d’angle : un montant clair et, une assise sur deux, une pierre longue en harpe.
				var stones := clampi(roundi(h / .2), 4, 8)
				for side: float in [-1, 1]:
					m._box(body, Vector3(side * (w * .5 - .065 + .012), h * .5 + .2, z), Vector3(.13, h - .1, .05), light)
					for j in range(0, stones, 2):
						var y := .3 + (h - .2) * (j + .5) / stones
						m._box(body, Vector3(side * (w * .5 - .1 + .012), y, z), Vector3(.2, .14, .05), light)
				for y: float in [.56, h * .82 + .12]:
					m._box(body, Vector3(0, y, z - face * .004), Vector3(w - .3, .025, .03), joint)
				m._box(body, Vector3(0, .25, z + face * .002), Vector3(w + .03, .05, .04), light)


## Rangée de chaînage à l’étage (pierre) ou sablière (bois et colombage).
func floor_band(body: Node3D, kind: String, w: float, d: float, y: float) -> void:
	m._box(body, Vector3(0, y, 0), Vector3(w + .07, .08, d + .05), "#c9bfae" if kind == "pierre" else BEAM)


# --- Commerces ------------------------------------------------------------------------------------

## Devanture d’un commerce de décor, dans le repère du corps de logis (façade en +Z).
func shop_front(body: Node3D, kind: String, w: float, front: float, door_x: float, door_side: float, tint: String, age: int) -> void:
	var arm_x := clampf(-door_x * .2 + w * .42 * door_side, -w * .5 + .1, w * .5 - .1)
	match kind:
		"boulangerie":
			_awning(body, w * .74, .9, front + .27, "#b9773f")
			# Étal de pains devant la vitrine.
			var stall_x := -door_x * .55
			m._box(body, Vector3(stall_x, .3, front + .2), Vector3(.5, .07, .26), "#a28461")
			for side: float in [-1, 1]:
				m._box(body, Vector3(stall_x + side * .21, .15, front + .2), Vector3(.05, .3, .2), BEAM)
			for i in 3:
				m._solid(body, Vector3(stall_x - .15 + i * .15, .37, front + .2), Vector3(.13, .08, .1), "#d39a52", 6)
			_hanging_sign(body, Vector3(arm_x, 1.02, front + .05), "#d39a52", "pain")
		"auberge":
			_hanging_sign(body, Vector3(arm_x, 1.1, front + .05), "#c49b66", "chope")
			# Lanterne de porte, banc et tonneau.
			m._box(body, Vector3(door_x + door_side * .28, .78, front + .06), Vector3(.03, .1, .1), IRON)
			m._cylinder(body, Vector3(door_x + door_side * .28, .7, front + .12), .045, .055, .1, "#ffcc7c", 4, true)
			var bench_x := -door_x * .6
			m._box(body, Vector3(bench_x, .2, front + .2), Vector3(.5, .05, .16), "#a28461")
			for side: float in [-1, 1]:
				m._box(body, Vector3(bench_x + side * .2, .1, front + .2), Vector3(.05, .2, .14), BEAM)
			m._cylinder(body, Vector3(door_x - door_side * .38, .15, front + .2), .11, .11, .3, "#a87c55", 8)
			if age >= 5:
				_banner(body, Vector3(-door_x * .5, 1.25, front + .03), "#8a3b45")
		_:
			_awning(body, w * .74, .91, front + .27, tint)
			_hanging_sign(body, Vector3(arm_x, .98, front + .05), tint, "")


func _awning(root: Node3D, w: float, y: float, z: float, color: String) -> void:
	for i in 5:
		var x := (i - 2) * w / 5.
		var cloth: String = color if i % 2 == 0 else "#bab29c"
		var panel: MeshInstance3D = m._box(root, Vector3(x, y, z), Vector3(w / 5. + .008, .052, .60), cloth)
		panel.rotation.x = .22
		m._box(root, Vector3(x, y - .09, z + .28), Vector3(w / 5. + .006, .17, .045), cloth)
	for side: float in [-1, 1]:
		m._box(root, Vector3(side * w * .48, y * .49, z + .24), Vector3(.042, y * .96, .05), BEAM)


## Potence de fer et enseigne pendue : planche peinte, pain doré ou chope.
func _hanging_sign(root: Node3D, at: Vector3, color: String, emblem: String) -> void:
	var arm := _anchor(root, at)
	m._box(arm, Vector3(0, 0, .14), Vector3(.04, .04, .3), "#505461")
	m._box(arm, Vector3(0, -.13, .24), Vector3(.035, .21, .2), color)
	match emblem:
		"pain":
			m._solid(arm, Vector3(0, -.13, .24), Vector3(.07, .1, .16), "#e8c67a", 6)
		"chope":
			m._cylinder(arm, Vector3(0, -.13, .24), .05, .05, .1, "#c49b66", 6)


func _banner(root: Node3D, at: Vector3, color: String) -> void:
	m._box(root, at + Vector3(0, .2, .02), Vector3(.3, .03, .03), IRON)
	m._box(root, at + Vector3(0, 0, .03), Vector3(.24, .38, .02), color)
	m._box(root, at + Vector3(0, -.2, .03), Vector3(.1, .06, .02), color)


## Bannière pendue sous l’égout d’une maison de la cité.
func house_banner(body: Node3D, x: float, y: float, front: float, color: String) -> void:
	_banner(body, Vector3(x, y, front), color)


## Clôture de bois devant une chaumière (deux travées, passage devant la porte).
func front_fence(local: Node3D, half_width: float, z: float, door_x: float) -> void:
	for span: Vector2 in [Vector2(-half_width, door_x - .32), Vector2(door_x + .32, half_width)]:
		var length := span.y - span.x
		if length < .25:
			continue
		var posts := maxi(1, ceili(length / .5))
		for i in posts + 1:
			m._box(local, Vector3(span.x + length * float(i) / posts, .16, z), Vector3(.05, .32, .05), BEAM)
		for y: float in [.12, .25]:
			m._box(local, Vector3((span.x + span.y) * .5, y, z), Vector3(length, .03, .025), "#a28461")


# --- Mobilier d’âge -------------------------------------------------------------------------------

## Puits du village : margelle de pierre, eau sombre, montants, treuil et petit toit de tuile.
func well(root: Node3D, at: Vector2) -> void:
	var p := Vector3(at.x, 0.06, at.y)
	m._cylinder(root, p + Vector3.UP * .17, .31, .34, .34, "#a1958b", 10)
	m._cylinder(root, p + Vector3.UP * .345, .33, .33, .04, "#b9ad97", 10)
	m._cylinder(root, p + Vector3.UP * .33, .24, .24, .02, "#426e76", 10)
	for side: float in [-1, 1]:
		m._box(root, p + Vector3(side * .27, .62, 0), Vector3(.06, .62, .06), BEAM)
	m._cylinder(root, p + Vector3(0, .78, 0), .05, .05, .52, "#a28461", 7).rotation.z = PI * .5
	for side: float in [-1, 1]:
		var top: MeshInstance3D = m._box(root, p + Vector3(0, 1.0, side * .13), Vector3(.72, .045, .32), "#984630")
		top.rotation.x = side * .62


## Halle du bourg : charpente sur poteaux, grand toit, bancs d’étal sous l’abri.
func halle(root: Node3D, at: Vector2, w: float, d: float, age: int) -> void:
	var hall := _anchor(root, Vector3(at.x, 0.05, at.y))
	m._box(hall, Vector3(0, .03, 0), Vector3(w + .1, .06, d + .1), "#b9ad97")
	for i in 4:
		var x := -w * .5 + .12 + (w - .24) * i / 3.0
		for side: float in [-1, 1]:
			m._box(hall, Vector3(x, .72, side * (d * .5 - .12)), Vector3(.13, 1.38, .13), BEAM)
			m._box(hall, Vector3(x, .06, side * (d * .5 - .12)), Vector3(.2, .12, .2), "#a1958b")
	for side: float in [-1, 1]:
		m._box(hall, Vector3(0, 1.42, side * (d * .5 - .12)), Vector3(w, .1, .1), BEAM)
	for i in 2:
		m._box(hall, Vector3(-w * .22 + i * w * .44, .4, 0), Vector3(w * .3, .08, .4), "#a28461")
		for k in 3:
			m._solid(hall, Vector3(-w * .22 + i * w * .44 - .3 + k * .3, .49, 0), Vector3(.2, .12, .2),
				["#b0916e", "#8d9b7c", "#c58868"][k], 6)
	var pivot := _anchor(hall, Vector3.ZERO, PI * .5)
	roof(pivot, Vector3(0, 1.47, 0), d + .35, w + .3, .75, "ardoise" if age >= 5 else "tuile", "#45546d" if age >= 5 else "#a65a3a")


## Statue de place : socle de pierre, piédestal et figure de bronze au bras levé.
func statue(root: Node3D, at: Vector2, yaw: float, age: int) -> void:
	var base := _anchor(root, Vector3(at.x, 0.05, at.y), yaw)
	m._box(base, Vector3(0, .1, 0), Vector3(.7, .2, .7), "#a1958b")
	m._box(base, Vector3(0, .42, 0), Vector3(.4, .5, .4), "#c3b9a8")
	m._box(base, Vector3(0, .69, 0), Vector3(.48, .06, .48), "#a1958b")
	var metal := BRONZE if age < 5 else "#d69a45"
	m._cylinder(base, Vector3(0, .98, 0), .09, .17, .55, metal, 8)
	m._solid(base, Vector3(0, 1.33, 0), Vector3(.17, .19, .17), metal, 7)
	var arm: MeshInstance3D = m._box(base, Vector3(.13, 1.36, .02), Vector3(.06, .38, .06), metal)
	arm.rotation.z = -.5
	m._box(base, Vector3(-.12, 1.0, .05), Vector3(.05, .3, .05), metal)


## Monument de la cité : degrés, colonne cannelée, chapiteau et figure dorée.
func monument(root: Node3D, at: Vector2) -> void:
	var base := _anchor(root, Vector3(at.x, 0.05, at.y))
	for i in 3:
		m._box(base, Vector3(0, .06 + i * .1, 0), Vector3(1.1 - i * .22, .12, 1.1 - i * .22), ["#b9ad97", "#c3b9a8", MARBLE][i])
	m._cylinder(base, Vector3(0, 1.45, 0), .14, .17, 2.1, MARBLE, 10)
	m._cylinder(base, Vector3(0, 2.55, 0), .24, .16, .14, "#c3b9a8", 10)
	m._cylinder(base, Vector3(0, 2.78, 0), .08, .13, .32, "#d69a45", 8)
	m._solid(base, Vector3(0, 3.0, 0), Vector3(.13, .14, .13), "#d69a45", 7)
	for side: float in [-1, 1]:
		var wing: MeshInstance3D = m._box(base, Vector3(side * .13, 2.98, 0), Vector3(.18, .05, .04), "#d69a45")
		wing.rotation.z = side * .5


## Bannière à la hampe d’un réverbère de la cité.
func lamp_banner(root: Node3D, at: Vector2, color: String) -> void:
	var p := Vector3(at.x, 0, at.y)
	m._box(root, p + Vector3(-.1, .76, 0), Vector3(.16, .025, .025), IRON)
	m._box(root, p + Vector3(-.17, .58, 0), Vector3(.02, .32, .13), color)


## Places de statue et de monument : un point libre de chaque petite place ouverte (hors rues,
## hors mobilier, loin du bord), au plus près de son centre. [place, point].
static func square_spots(level: int) -> Array:
	var key := level
	if _spots.has(key):
		return _spots[key]
	var found := []
	for name: String in Layout.STREETS:
		if not Layout.is_square(name) or name == "parvis" or Layout.street_rank(name) > level:
			continue
		var ring := Layout.centerline(name)
		var place: Dictionary = Layout.STREETS[name]
		var keep: Array[Vector2] = []
		for item: String in ["well", "tree", "lantern"]:
			if place.has(item):
				keep.append(place[item])
		if place.has("bench"):
			keep.append(place["bench"][0])
		if name == "place_marche":
			keep.append_array([Vector2(11.02, 3.55), Vector2(11.06, 6.83), Vector2(16.85, 3.59), Vector2(16.84, 6.99),
				Vector2(11.02, 2.95), Vector2(11.06, 7.43), Vector2(16.85, 2.99), Vector2(16.84, 7.59), MARKET_WELL])
		var hall := Rect2()
		if name == "place_marche":
			hall = Rect2(MARKET_HALL[0] - Vector2(MARKET_HALL[1], MARKET_HALL[2]) * 0.5, Vector2(MARKET_HALL[1], MARKET_HALL[2])).grow(0.85)
		var middle := Vector2.ZERO
		for point in ring:
			middle += point
		middle /= ring.size()
		var box := Layout.polygon_bounds(ring)
		var best := Vector2.INF
		var x := box.position.x
		while x <= box.end.x:
			var z := box.position.y
			while z <= box.end.y:
				var p := Vector2(x, z)
				z += 0.25
				if Layout.distance_to_street(p, name) > -0.5 or hall.has_point(p):
					continue
				var clear := true
				for item in keep:
					clear = clear and p.distance_to(item) > 0.85
				for other: String in Layout.streets_near(p, 0.45):
					clear = clear and other == name
				if clear and (best == Vector2.INF or p.distance_squared_to(middle) < best.distance_squared_to(middle)):
					best = p
			x += 0.25
		if best != Vector2.INF:
			found.append([name, best])
	_spots[key] = found
	return found


## Puits du marché (village) et emprise de la halle (bourg), sur la place marchande.
const MARKET_WELL := Vector2(12.35, 7.45)
const MARKET_HALL := [Vector2(14.0, 5.25), 3.4, 2.1]


# --- Enceinte -------------------------------------------------------------------------------------

## Tracé de l’enceinte d’un âge autour du bâti donné (polygones à garder dedans, jamais coupés).
## Rend {"kind", "ring" (tracé fermé), "pieces" ([a, b] le long du mur), "towers", "gates"
## ({"at", "yaw", "kind"}), "gaps" (passages de la rivière)}. Vide avant le bourg.
static func enclosure(age: int, solids: Array) -> Dictionary:
	var kind: String = spec(age)["enclosure"]
	if kind.is_empty() or solids.is_empty():
		return {}
	var clearance: float = CLEARANCE[kind]
	var reach := PackedFloat32Array()
	reach.resize(BINS)
	reach.fill(0.0)
	for polygon: PackedVector2Array in solids:
		for i in polygon.size():
			var a := polygon[i]
			var b := polygon[(i + 1) % polygon.size()]
			var steps := maxi(1, ceili(a.distance_to(b) / 0.5))
			for k in steps:
				var p := a.lerp(b, float(k) / steps) - CENTER
				var bin := int(fposmod(atan2(p.y, p.x), TAU) / TAU * BINS) % BINS
				reach[bin] = maxf(reach[bin], p.length())
	var radius := _smooth(reach)
	for i in BINS:
		radius[i] += MARGIN[kind]
	# Le tracé recule là où une pièce frôle le bâti, jusqu’à laisser partout la demi-épaisseur réservée.
	var grid := _solid_grid(solids)
	for _round in 24:
		var pushed := false
		var trial := _ring(radius)
		for i in BINS:
			var a := trial[i]
			var b := trial[(i + 1) % BINS]
			if Layout.river_distance((a + b) * 0.5) < WET:
				continue
			if _hits(_band(a, b, clearance), grid):
				radius[i] += 0.3
				radius[(i + 1) % BINS] += 0.3
				pushed = true
		if not pushed:
			break
	var ring := _ring(radius)
	var dense := _resample_closed(ring, PIECE)
	var count := dense.size()
	var state := PackedInt32Array()
	state.resize(count)
	state.fill(0)
	var gaps := 0
	for i in count:
		if Layout.river_distance((dense[i] + dense[(i + 1) % count]) * 0.5) < WET:
			state[i] = 1
			gaps += 1
	var gates := []
	var half_gate := 1.6 if kind != "palissade" else 1.0
	for anchor: Vector2 in GATE_ANCHORS[kind]:
		var best := -1
		for i in count:
			if state[i] == 0 and (best < 0 or dense[i].distance_squared_to(anchor) < dense[best].distance_squared_to(anchor)):
				best = i
		if best < 0:
			continue
		var at := dense[best]
		var along := (dense[(best + 1) % count] - dense[(best - 1 + count) % count]).normalized()
		for k in range(-8, 9):
			var j := (best + k + count) % count
			if dense[j].distance_to(at) < half_gate or dense[(j + 1) % count].distance_to(at) < half_gate:
				if state[j] == 0:
					state[j] = 2
		# Repère de la porte : X local le long du tracé, Z local à travers (le passage).
		gates.append({"at": at, "yaw": atan2(-along.y, along.x), "kind": "bois" if kind == "palissade" else "pierre"})
	var pieces := []
	for i in count:
		if state[i] == 0:
			pieces.append([dense[i], dense[(i + 1) % count]])
	var towers: Array[Vector2] = []
	if kind == "remparts":
		var travelled := TOWER_SPACING * 0.5
		for i in count:
			var open := state[i] == 0
			var before := state[(i - 1 + count) % count] == 0
			if open and not before:
				towers.append(dense[i])
				travelled = 0.0
			elif open:
				travelled += dense[i].distance_to(dense[(i + 1) % count])
				if travelled >= TOWER_SPACING:
					towers.append(dense[i])
					travelled = 0.0
			elif before and state[i] == 1:
				towers.append(dense[i])
				travelled = 0.0
		# Pas de tour collée à une porte : la porte a les siennes.
		var kept: Array[Vector2] = []
		for tower in towers:
			var near_gate := false
			for gate: Dictionary in gates:
				near_gate = near_gate or tower.distance_to(gate["at"]) < half_gate + 0.9
			if not near_gate:
				kept.append(tower)
		towers = kept
	return {"kind": kind, "ring": ring, "pieces": pieces, "towers": towers, "gates": gates, "gaps": gaps}


## Rayon lissé : chaque case prend le plus grand rayon de ses voisines, puis une moyenne glissante
## l’adoucit sans jamais redescendre sous le maximum de ses voisines immédiates.
static func _smooth(reach: PackedFloat32Array) -> PackedFloat32Array:
	var near := PackedFloat32Array()
	var wide := PackedFloat32Array()
	near.resize(BINS)
	wide.resize(BINS)
	for i in BINS:
		var close := 0.0
		var far := 0.0
		for k in range(-3, 4):
			var r := reach[(i + k + BINS) % BINS]
			far = maxf(far, r)
			if absi(k) <= 1:
				close = maxf(close, r)
		near[i] = close
		wide[i] = far
	var radius := PackedFloat32Array()
	radius.resize(BINS)
	for i in BINS:
		var total := 0.0
		for k in range(-4, 5):
			total += wide[(i + k + BINS) % BINS]
		radius[i] = maxf(total / 9.0, near[i])
	return radius


static func _ring(radius: PackedFloat32Array) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for i in BINS:
		ring.append(CENTER + Vector2.from_angle((i + 0.5) / BINS * TAU) * radius[i])
	return ring


static func _resample_closed(ring: PackedVector2Array, step: float) -> PackedVector2Array:
	var dense := PackedVector2Array()
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		var steps := maxi(1, ceili(a.distance_to(b) / step))
		for k in steps:
			dense.append(a.lerp(b, float(k) / steps))
	return dense


## Bande de demi-épaisseur half autour du segment a → b.
static func _band(a: Vector2, b: Vector2, half: float) -> PackedVector2Array:
	var along := (b - a).normalized()
	var side := Vector2(-along.y, along.x) * half
	var ends := along * half * 0.5
	return PackedVector2Array([a - ends + side, b + ends + side, b + ends - side, a - ends - side])


static func _disc(center: Vector2, radius: float) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for i in 10:
		ring.append(center + Vector2.from_angle(TAU * i / 10.0) * radius)
	return ring


static func _solid_grid(solids: Array) -> Dictionary:
	var grid := {}
	for polygon: PackedVector2Array in solids:
		var box := Layout.polygon_bounds(polygon)
		for cx in range(floori(box.position.x / 4.0), floori(box.end.x / 4.0) + 1):
			for cz in range(floori(box.position.y / 4.0), floori(box.end.y / 4.0) + 1):
				var cell := Vector2i(cx, cz)
				if not grid.has(cell):
					grid[cell] = []
				grid[cell].append([polygon, box])
	return grid


static func _hits(shape: PackedVector2Array, grid: Dictionary) -> bool:
	var box := Layout.polygon_bounds(shape)
	for cx in range(floori(box.position.x / 4.0), floori(box.end.x / 4.0) + 1):
		for cz in range(floori(box.position.y / 4.0), floori(box.end.y / 4.0) + 1):
			for entry: Array in grid.get(Vector2i(cx, cz), []):
				if (entry[1] as Rect2).intersects(box) and not Geometry2D.intersect_polygons(shape, entry[0]).is_empty():
					return true
	return false


## Emprises au sol des pièces posées de l’enceinte (murs, tours, portes), pour les contrôles.
static func enclosure_footprints(plan: Dictionary) -> Array[PackedVector2Array]:
	var shapes: Array[PackedVector2Array] = []
	if plan.is_empty():
		return shapes
	var half := 0.13 if plan["kind"] != "remparts" else 0.25
	for piece: Array in plan["pieces"]:
		shapes.append(_band(piece[0], piece[1], half))
	for tower: Vector2 in plan["towers"]:
		shapes.append(_disc(tower, TOWER_RADIUS))
	for gate: Dictionary in plan["gates"]:
		var half_length := 1.52 if gate["kind"] == "pierre" else 0.9
		shapes.append(Layout.rectangle(gate["at"], gate["yaw"], half_length, 0.7, 0.7))
	return shapes


## Une pièce de mur ou de palissade, de a à b.
func wall_piece(root: Node3D, a: Vector2, b: Vector2, kind: String) -> void:
	var delta := b - a
	var length := delta.length()
	if length < 0.01:
		return
	var mid := (a + b) * 0.5
	var piece := _anchor(root, Vector3(mid.x, 0, mid.y), atan2(delta.x, delta.y))
	# +X local : (d.y, −d.x) ; il regarde dehors si le milieu s’écarte du centre de ce côté.
	var outward := signf(Vector2(delta.y, -delta.x).dot(mid - CENTER))
	if kind == "remparts":
		m._box(piece, Vector3(0, .42, 0), Vector3(.48, 1.04, length + .05), WALL_STONE)
		m._box(piece, Vector3(0, .97, 0), Vector3(.54, .07, length + .05), WALL_CAP)
		var count := maxi(1, roundi(length / .46))
		for i in count:
			var z := -length * .5 + (i + .5) * length / count
			m._box(piece, Vector3(outward * .19, 1.1, z), Vector3(.13, .2, .2), WALL_STONE)
		return
	var stakes := maxi(1, roundi(length / .2))
	for i in stakes:
		var z := -length * .5 + (i + .5) * length / stakes
		var tall := .78 + .08 * float((i * 7 + int(absf(a.x * 3.0))) % 3) / 2.0
		m._box(piece, Vector3(0, tall * .5 - .05, z), Vector3(.15, tall, .17), "#8a6a4e" if i % 2 == 0 else "#7a5b45")
		var tip: MeshInstance3D = m._mesh(piece, Vector3(0, tall - .02, z), prism, "#95764f", false)
		tip.scale = Vector3(.15, .16, .17)
	m._box(piece, Vector3(-outward * .1, .52, 0), Vector3(.04, .06, length + .02), BEAM)


## Tour de rempart : fût de pierre, cordon, mâchicoulis, toit d’ardoise conique et flamme.
func tower(root: Node3D, at: Vector2, index: int, age: int) -> void:
	var base := _anchor(root, Vector3(at.x, 0, at.y))
	m._cylinder(base, Vector3(0, .85, 0), TOWER_RADIUS - .04, TOWER_RADIUS, 1.9, WALL_STONE, 8)
	m._cylinder(base, Vector3(0, 1.86, 0), TOWER_RADIUS + .08, TOWER_RADIUS + .02, .16, WALL_CAP, 8)
	m._cylinder(base, Vector3(0, 1.2, 0), TOWER_RADIUS + .01, TOWER_RADIUS + .01, .05, WALL_CAP, 8)
	var previous := _hint(Kit.ARDOISE)
	m._cylinder(base, Vector3(0, 2.38, 0), .02, TOWER_RADIUS + .14, .9, "#45546d", 8)
	_hint(previous)
	m._box(base, Vector3(0, 1.4, TOWER_RADIUS - .02), Vector3(.12, .24, .06), "#494856")
	if age >= 5 and index % 2 == 0:
		m._cylinder(base, Vector3(0, 3.0, 0), .012, .02, .4, IRON, 6)
		m._box(base, Vector3(.13, 3.08, 0), Vector3(.24, .13, .02), BANNERS[(index >> 1) % BANNERS.size()])


## Porte de l’enceinte : portail de bois de la palissade, ou porte fortifiée à deux tours.
func gate(root: Node3D, at: Vector2, yaw: float, kind: String, age: int) -> void:
	var frame := _anchor(root, Vector3(at.x, 0, at.y), yaw)
	if kind == "bois":
		for side: float in [-1, 1]:
			m._box(frame, Vector3(side * .75, .65, 0), Vector3(.18, 1.3, .18), BEAM)
			var leaf: MeshInstance3D = m._box(frame, Vector3(side * .55, .5, .25), Vector3(.03, .82, .5), "#8a6a4e")
			leaf.rotation.y = side * .35
		m._box(frame, Vector3(0, 1.32, 0), Vector3(1.8, .14, .2), BEAM)
		var shelter := _anchor(frame, Vector3.ZERO, PI * .5)
		roof(shelter, Vector3(0, 1.38, 0), .55, 1.95, .26, "tuile", "#7e4b3d")
		return
	# Porte fortifiée : deux tours carrées, arc de passage, chemin de ronde crénelé, vantaux ouverts.
	for side: float in [-1, 1]:
		m._box(frame, Vector3(side * 1.1, .95, 0), Vector3(.72, 2.1, .9), WALL_STONE)
		m._box(frame, Vector3(side * 1.1, 2.04, 0), Vector3(.82, .1, 1.0), WALL_CAP)
		for k in 2:
			for j in 2:
				m._box(frame, Vector3(side * 1.1 + (k - .5) * .5, 2.18, (j - .5) * .62), Vector3(.18, .2, .18), WALL_STONE)
		m._box(frame, Vector3(side * 1.1, 1.3, .46), Vector3(.1, .26, .03), "#494856")
		var leaf: MeshInstance3D = m._box(frame, Vector3(side * .5, .6, .42), Vector3(.05, 1.0, .5), "#7a5b45")
		leaf.rotation.y = side * .45
	m._box(frame, Vector3(0, 1.55, 0), Vector3(1.5, .7, .82), WALL_STONE)
	m._box(frame, Vector3(0, 1.93, 0), Vector3(1.55, .07, .9), WALL_CAP)
	for i in 3:
		m._box(frame, Vector3(-.45 + i * .45, 2.06, .34), Vector3(.2, .2, .14), WALL_STONE)
	m._box(frame, Vector3(0, 1.16, .41), Vector3(1.0, .1, .04), "#c9bfae")
	if age >= 5:
		for side: float in [-1, 1]:
			_banner(frame, Vector3(side * 1.1, 1.45, .45), BANNERS[0] if side < 0 else BANNERS[2])
