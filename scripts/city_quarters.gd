extends RefCounted
## Décor des quartiers du bourg des Lanternes, porté de ville/faubourgs.gd.
## Les maisons de décor (logis et échoppes) bordent les rues ouvertes ; elles ne sont jamais des
## adresses jouables : les 14 parcelles et l’Académie restent gérées par la scène de la cité.
## Chaque maison garde son palier d’occupation (« band ») pour le raccord à la population (lot 5).
## Lot 2 : chaque maison tire son gabarit (un ou deux niveaux, pignon sur rue ou long pan), ses teintes,
## son jardinet, sa clôture, son appentis, ses cheminées et un léger décalage dans son emprise d’un
## générateur semé par son adresse : la même ville revient à chaque chargement.
## Lot 1 bis : les maisons suivent la rue. Chaque adresse est un point du front de rue (rue, côté,
## abscisse) ; la maison s’y tourne sur la tangente, avec un recul tiré : rangées mitoyennes, maisons
## isolées avec jardin, quelques-unes en léger biais. Les arrières d’îlots reçoivent vergers, potagers,
## appentis et haies. Rien ne chevauche une chaussée, une parcelle jouable, un repère ou la rivière.
## Âges de la ville : le plan des adresses (rangs II à V) ne dépend pas de l’âge ; il est calculé une
## fois puis partagé. Le niveau de l’Académie choisit les adresses posées (dès le hameau, quelques
## maisons du plan autour de l’Académie) et l’âge habille chacune (city_ages.gd) : la même adresse
## garde sa place et son orientation d’un âge à l’autre. L’âge pose aussi le mobilier (puits, halle,
## statues, monument) et l’enceinte, qui suit le contour du bâti sans couper rue ni parcelle.
const Layout = preload("res://scripts/city_layout.gd")
const Palette = preload("res://scripts/city_palette.gd")
const Kit = preload("res://scripts/city_kit.gd")
const Ages = preload("res://scripts/city_ages.gd")
## Hameau : les maisons du plan (rangs II et III) qui tombent ici entourent déjà l’Académie au niveau I.
const HAMLET := Rect2(-7.2, -9.5, 14.4, 21.5)
## Ancre de chaque repère de quartier (rang II à V) : la case où il est cuit.
const LANDMARK_ANCHORS := {2: Vector2(14.0, 5.25), 3: Vector2(-15.0, 13.0), 4: Vector2(-10.0, -26.0), 5: Vector2(0, 31.29)}
const BEAM := "#6b4f3d"
const WOOD := "#a28461"
const STONE := "#978c7c"
const PLANKS := "#8a6a4e"
const LIT_GLASS := "#f0b874"
const DARK_GLASS := "#7f8e99"
## Recul de cour admis derrière l’emprise d’une maison (appentis, couches, étendoir).
const YARD := 0.55
## Marge de contact : deux maisons mitoyennes se touchent sans se chevaucher.
const CONTACT := 0.03
enum Crop { WHEAT, CABBAGE, SUNFLOWER, LAVENDER }
## Huit champs de la rive nord-ouest : centre X/Z, largeur/profondeur, espèce, rangs transversaux.
const PLOTS := [
	[Vector2(-17.29,-28.49),Vector2(4.92,4.73),Crop.WHEAT,false],
	[Vector2(-10.65,-28.87),Vector2(4.36,5.27),Crop.CABBAGE,true],
	[Vector2(-4.40,-29.79),Vector2(4.78,5.17),Crop.WHEAT,false],
	[Vector2(0.08,-28.58),Vector2(2.65,7.19),Crop.LAVENDER,false],
	[Vector2(-17.48,-18.54),Vector2(5.10,5.13),Crop.SUNFLOWER,true],
	[Vector2(-11.64,-18.72),Vector2(4.95,4.67),Crop.LAVENDER,false],
	[Vector2(-2.36,-22.47),Vector2(5.14,4.78),Crop.WHEAT,true],
	[Vector2(-9.38,-33.95),Vector2(4.19,1.92),Crop.SUNFLOWER,false],
]
## Trois verrières maraîchères du nord (lot 5, city_crops.gd) : centre, emprise et orientation.
const GREENHOUSES := [[Vector2(-19.30,-22.90),Vector2(1.6,2.32),0.0], [Vector2(-13.26,-22.90),Vector2(1.6,2.32),0.0],
	[Vector2(-2.95,-26.01),Vector2(1.55,2.65),90.0]]
const KILNS := [Vector2(-13.4,9.6), Vector2(-11.3,9.85)]
const CRANE := Vector2(-18.95,15.2)
## Aires battues des Forges : centre, taille.
const PADS := [[Vector2(-12.8,9.9),Vector2(4.66,2.77)], [Vector2(-18.91,15.3),Vector2(4.39,2.42)],
	[Vector2(-13.9,17.04),Vector2(2.07,4.43)]]
## Râteliers de grumes : centre, orientation.
const RACKS := [[Vector2(-13.9,15.95),90.0], [Vector2(-13.9,18.55),90.0], [Vector2(-20.0,10.3),8.0]]
const WHARF := Vector2(-22.0,22.1)
const HAY := [Vector2(-17.31,-23.62), Vector2(-7.63,-29.6)]
const HEDGE := Vector2(-16.2,-33.25)
## Vergers : coin, colonnes, rangs (pas de 1,52 × 1,57).
const ORCHARDS := [[Vector2(-19.05,-33.93),2,1], [Vector2(-4.25,-33.9),4,2], [Vector2(-11.84,-14.5),3,2],
	[Vector2(13.72,30.77),3,1]]
## Clôtures de champs : centre, longueur, orientation.
const FENCES := [[Vector2(-17.43,-26.05),4.51,0.0], [Vector2(-11.1,-26.05),3.98,0.0], [Vector2(-7.42,-20.3),5.45,90.0],
	[Vector2(-19.64,-18.6),4.75,90.0], [Vector2(17.41,31.65),4.1,0.0]]
## Arbres du parc de l’Académie (posés par la scène) : les maisons les laissent libres.
const ACADEMY_TREES := [Vector2(-3.3,-4.8), Vector2(-3.65,-3.3), Vector2(3.55,-4.1), Vector2(-3.37,0), Vector2(3.45,-1.6)]
## Part d’échoppes sur chaque front de rue (les autres fronts : 6 %).
const TRADE_SHARE := {"place_marche": 1.0, "traverse_marche": 0.6, "grande_rue": 0.5, "grande_rue_sud": 0.45,
	"placette_halles": 0.6, "placette_forges": 0.5, "placette_nord": 0.4, "placette_hauts": 0.5,
	"rue_des_halles": 0.22, "remontee_marche": 0.3, "passage_marche": 0.3, "traverse": 0.4}
## Part de maisons en rangée mitoyenne : forte au cœur du bourg, faible sur les chemins.
const ROW_SHARE := {"place_marche": 0.85, "traverse_marche": 0.7, "grande_rue_sud": 0.7, "rue_des_halles": 0.6,
	"traverse_rives": 0.55, "hauts_ouest": 0.45, "hauts_est": 0.45, "ceinture_quais": 0.4}
## Dessinateur : le kit des modèles (city_kit.gd) ou, à défaut, la scène de la cité.
var m
var gable := PrismMesh.new()
var district_rank := 1
var lot_number := 0
## Maisons posées : {"position": Vector2, "yaw": degrés, "size": Vector2, "trade": échoppe, "band": palier,
## "look": gabarit tiré pour l’adresse, "street": rue de la façade, "district": rang du quartier,
## "address": clef d’adresse (rue|côté|abscisse), "slot": rang sur le front, "main": rue principale,
## "hamlet": déjà là au hameau, "dress": habit de l’âge (Ages.dress)}.
var houses: Array[Dictionary] = []
## Arrières d’îlots : {"position": Vector2, "kind": verger, potager, appentis ou haie, "outline", "district",
## "yaw", "size", et la taille du fruitier ou le toit de l’appentis}.
var yards: Array[Dictionary] = []
## Repères de quartier posés : moulin, champs, fours, grue, porte des Hauts, jardinets.
var landmarks := {}
## Emprises fixes que le décor laisse libres : parcelles jouables, repères, réverbères.
var _blocked: Array[PackedVector2Array] = []
var _blocked_boxes: Array[Rect2] = []
var _blocked_cells := {}
var _streets: Array = Layout.STREETS.keys()
## Maisons posées : [emprise avec cour, corps de logis, boîte] ; grille de voisinage par case de 4 unités.
var _placed: Array = []
var _cells := {}
## Bandes de tri des arrières d’îlots, par rang : [près des rues ouvertes, près des rues futures].
var _yard_reach := {}
## Habits, mobilier et enceinte de l’âge (city_ages.gd).
var _ages: Ages
## Niveau de l’Académie (adresses posées) et âge de la ville (habit) de la dernière sélection.
var level := 1
var age := 1
## Mobilier d’âge posé : {"kind": puits, statue ou monument, "position": Vector2, "place": place}.
var extras: Array[Dictionary] = []
## Enceinte posée (Ages.enclosure) : vide avant le bourg.
var enclosure := {}
## Plan complet partagé : {"houses", "yards"} des rangs II à V, dans l’ordre de pose.
static var _plan := {}

static func row_count(across: float) -> int:
	return maxi(2,floori(across / .57))

func _next_lot_band() -> int:
	var index := lot_number
	lot_number += 1
	# Les premières familles s'installent autour du marché et des métiers.
	# Les rues des Cultures puis des Hauts se remplissent sur une durée plus longue.
	var first_band: int = [1,1,2,3][district_rank-2]
	var spacing: float = [.85,.65,.60,.59][district_rank-2]
	return first_band + floori(index*spacing)

func _init(stage) -> void:
	m = stage
	gable.size = Vector3.ONE
	_ages = Ages.new(stage)


## Oublie le plan partagé (le prochain tirage le recalcule depuis les adresses).
static func forget_plan() -> void:
	_plan.clear()

func _mark(kind: String, value: Variant) -> void:
	if not landmarks.has(kind):
		landmarks[kind] = []
	landmarks[kind].append(value)

func _at(parent: Node3D,x: float,z: float,yaw:=0.) -> Node3D:
	var part := Node3D.new()
	part.position=Vector3(x,0,z)
	part.rotation.y=deg_to_rad(yaw)
	parent.add_child(part)
	return part

func _hint(finish: StringName) -> StringName:
	if not "finish_hint" in m:
		return &""
	var previous: StringName = m.finish_hint
	m.finish_hint = finish
	return previous

## Graine stable d’une adresse de décor : rue, côté et abscisse du front au dixième d’unité.
static func address_seed(street: String, side: float, along: float) -> int:
	return hash("%s|%d|%d" % [street, signi(roundi(side)), roundi(along * 10.0)])

## Rectangle au sol d’une emprise tournée (degrés) : demi-largeur, avant (côté rue) et arrière (côté cour).
static func outline(position: Vector2, yaw: float, half_width: float, front: float, rear: float) -> PackedVector2Array:
	return Layout.rectangle(position, deg_to_rad(yaw), half_width, front, rear)

## Emprise avec cour et corps de logis d’une maison posée, resserrés de la marge de contact.
static func house_outlines(house: Dictionary) -> Array[PackedVector2Array]:
	var half: Vector2 = house["size"] * 0.5 - Vector2.ONE * CONTACT
	return [outline(house["position"], house["yaw"], half.x, half.y, half.y + YARD),
		outline(house["position"], house["yaw"], half.x, half.y, half.y)]

static func overlaps(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	if not Layout.polygon_bounds(a).intersects(Layout.polygon_bounds(b)):
		return false
	return not Geometry2D.intersect_polygons(a, b).is_empty()

static func _disc(center: Vector2, radius: float) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for i in 8:
		ring.append(center + Vector2.from_angle(TAU * i / 8.0) * radius)
	return ring

static func _box2(center: Vector2, size: Vector2, yaw := 0.0) -> PackedVector2Array:
	return Layout.rectangle(center, deg_to_rad(yaw), size.x * 0.5, size.y * 0.5, size.y * 0.5)

## Emprises fixes que maisons et arrières d’îlots laissent libres : parcelles jouables (et leur seuil),
## parvis, comptoir, champs, moulin, Forges, quai, porte des Hauts, vergers, clôtures et réverbères.
static func reserved_areas() -> Array[PackedVector2Array]:
	var areas: Array[PackedVector2Array] = []
	for id: String in Layout.SITES:
		areas.append(Layout.site_outline(id, 0.12))
		var door := Layout.threshold(id)
		areas.append(_disc(Vector2(door.x, door.z), 0.5))
	areas.append(_box2(Vector2(Layout.TRADER.x + 0.2, Layout.TRADER.z), Vector2(2.2, 2.9)))
	for stall: Vector3 in Layout.PARVIS_STALLS:
		areas.append(_box2(Vector2(stall.x, stall.z), Vector2(1.6, 1.6)))
	for tree: Vector2 in ACADEMY_TREES:
		areas.append(_disc(tree, 0.9))
	for plot: Array in PLOTS:
		areas.append(_box2(plot[0], plot[1] + Vector2(0.2, 0.2)))
	areas.append(_disc(Layout.MILL, 1.15))
	for glasshouse: Array in GREENHOUSES:
		areas.append(_box2(glasshouse[0], glasshouse[1] + Vector2(0.3, 0.3), glasshouse[2]))
	for hay: Vector2 in HAY:
		areas.append(_disc(hay, 0.85))
	areas.append(_box2(HEDGE + Vector2(0.63, 0), Vector2(2.0, 0.8)))
	for orchard: Array in ORCHARDS:
		var size := Vector2((orchard[1] - 1) * 1.52 + 1.3, (orchard[2] - 1) * 1.57 + 1.3)
		areas.append(_box2(orchard[0] + Vector2((orchard[1] - 1) * 0.76, (orchard[2] - 1) * 0.785), size))
	for fence: Array in FENCES:
		areas.append(_box2(fence[0], Vector2(fence[1] + 0.2, 0.3), fence[2]))
	for kiln: Vector2 in KILNS:
		areas.append(_disc(kiln, 0.85))
	for pad: Array in PADS:
		areas.append(_box2(pad[0], pad[1]))
	for rack: Array in RACKS:
		areas.append(_box2(rack[0], Vector2(2.1, 1.2), rack[1]))
	areas.append(_box2(WHARF + Vector2(0, -0.3), Vector2(1.5, 3.8)))
	for side: float in [-1, 1]:
		areas.append(_disc(Layout.GATEWAY + Vector2(side * 1.13, 0), 0.65))
	for lamp: Array in Layout.lamp_spots():
		areas.append(_disc(lamp[0], 0.16))
	return areas

## Pignon d’enduit sous la rive (triangle), posé dans le plan XY du nœud.
func _gable_end(root: Node3D, center: Vector3, width: float, height: float, color: String) -> void:
	var end: MeshInstance3D = m._mesh(root,center,gable,color,false)
	end.scale = Vector3(width,height,.035)

func _window(root: Node3D,x: float,y: float,facade_z: float,shutters: String,lit:=false,flowers:=false) -> void:
	m._box(root,Vector3(x,y,facade_z),Vector3(.28,.39,.042),"#66584e")
	m._box(root,Vector3(x,y,facade_z+.026),Vector3(.19,.28,.028),LIT_GLASS if lit else DARK_GLASS,lit)
	m._box(root,Vector3(x,y,facade_z+.043),Vector3(.022,.28,.012),"#66584e")
	m._box(root,Vector3(x,y+.03,facade_z+.043),Vector3(.19,.02,.012),"#66584e")
	m._box(root,Vector3(x,y-.22,facade_z+.022),Vector3(.38,.057,.12),"#a89980")
	for side: float in [-1,1]:
		m._box(root,Vector3(x+side*.182,y,facade_z+.016),Vector3(.09,.35,.042),shutters)
	if flowers:
		m._box(root,Vector3(x,y-.27,facade_z+.09),Vector3(.30,.08,.11),PLANKS)
		for i in 3:
			m._solid(root,Vector3(x-.09+i*.09,y-.20,facade_z+.10),Vector3(.10,.09,.09),["#c8908a","#d9b45f","#b0789e"][i],5)

func _pick(rng: RandomNumberGenerator, all: Array, preferred: Array) -> String:
	if rng.randf() < .72:
		return all[preferred[rng.randi_range(0, preferred.size()-1)]]
	return all[rng.randi_range(0, all.size()-1)]

## Gabarit d’une adresse : tiré une fois, dans l’ordre, du générateur semé par l’adresse.
func _draw_look(rng: RandomNumberGenerator, trade: bool) -> Dictionary:
	var style: Dictionary = Palette.QUARTER_STYLES.get(district_rank, Palette.QUARTER_STYLES[2])
	var look := {}
	look["plaster"] = _pick(rng, Palette.HOUSE_PLASTERS, style["plasters"])
	look["roof"] = _pick(rng, Palette.HOUSE_ROOFS, style["roofs"])
	look["shutters"] = Palette.HOUSE_SHUTTERS[rng.randi_range(0, Palette.HOUSE_SHUTTERS.size()-1)]
	look["door"] = Palette.HOUSE_DOORS[rng.randi_range(0, Palette.HOUSE_DOORS.size()-1)]
	look["chimney_color"] = Palette.HOUSE_CHIMNEYS[rng.randi_range(0, Palette.HOUSE_CHIMNEYS.size()-1)]
	look["storeys"] = 2 if rng.randf() < (.62 if trade else .42) else 1
	look["long"] = rng.randf() < .42
	if look["long"]:
		look["w"] = rng.randf_range(1.55, 1.90)
		look["d"] = rng.randf_range(1.06, 1.24)
		look["rise"] = rng.randf_range(.46, .60)
	else:
		look["w"] = rng.randf_range(1.18, 1.46)
		look["d"] = rng.randf_range(1.22, 1.48)
		look["rise"] = rng.randf_range(.58, .80)
	look["h"] = rng.randf_range(.86, 1.02) if look["storeys"] == 1 else rng.randf_range(1.42, 1.60)
	look["shift"] = rng.randf_range(-.16, .16)
	look["setback"] = rng.randf_range(0.0, .12)
	look["tilt"] = rng.randf_range(-3.5, 3.5)
	look["timber"] = rng.randf() < .32
	look["door_side"] = -1.0 if rng.randf() < .5 else 1.0
	var chimneys := rng.randf()
	look["chimneys"] = 0 if chimneys < .18 else (1 if chimneys < .78 else 2)
	look["chimney_side"] = -1.0 if rng.randf() < .5 else 1.0
	look["dormer"] = look["long"] and rng.randf() < .45
	look["boxes"] = rng.randf() < .40
	look["lean"] = 0.0
	if rng.randf() < .38:
		look["lean"] = -1.0 if rng.randf() < .5 else 1.0
	var garden := rng.randf()
	look["garden"] = "side" if garden < .32 else ("rear" if garden < .58 else "none")
	look["garden_side"] = -look["lean"] if look["lean"] != 0.0 else (-1.0 if rng.randf() < .5 else 1.0)
	look["lit"] = rng.randi()
	look["shrub"] = rng.randi_range(0, 2)
	return look

## Implantation sur le front de rue, tirée à la suite du gabarit : rangée mitoyenne (petit recul, sans
## jour) ou maison isolée (recul et jour plus larges, parfois en léger biais).
func _draw_siting(rng: RandomNumberGenerator, look: Dictionary, street: String) -> void:
	look["row"] = rng.randf() < float(ROW_SHARE.get(street, 0.3))
	if look["row"]:
		look["recul"] = rng.randf_range(0.18, 0.32)
		look["gap"] = 0.0 if rng.randf() < 0.7 else rng.randf_range(0.05, 0.3)
		look["skew"] = 0.0
		if look["garden"] == "side":
			look["garden"] = "rear"
	else:
		look["recul"] = rng.randf_range(0.30, 0.95)
		look["gap"] = rng.randf_range(0.25, 1.1)
		look["skew"] = rng.randf_range(-8.0, 8.0) if rng.randf() < 0.35 else 0.0

## Demi-largeur et avant de l’emprise d’un gabarit (l’arrière vaut l’avant plus la cour).
func _extent(look: Dictionary) -> Vector2:
	var half: float = look["w"] * .5 + .05
	var left: float = half - look["shift"]
	var right: float = half + look["shift"]
	if look["lean"] < 0.0: left += .48
	elif look["lean"] > 0.0: right += .48
	if look["garden"] == "side":
		if look["garden_side"] < 0.0: left += .62
		else: right += .62
	var front: float = look["d"] * .5 + .09 - look["setback"]
	var rear: float = look["d"] * .5 + .09 + look["setback"] + (.50 if look["garden"] == "rear" else 0.0)
	return Vector2(maxf(left, right) + .04, maxf(front, rear - YARD))

## Variantes essayées dans l’ordre : le gabarit tiré, sans annexes, puis une variante compacte.
func _variants(look: Dictionary) -> Array[Dictionary]:
	var plain := look.duplicate()
	plain["lean"] = 0.0
	plain["garden"] = "none"
	var compact := plain.duplicate()
	compact["shift"] = 0.0
	compact["setback"] = 0.0
	compact["tilt"] = 0.0
	compact["skew"] = 0.0
	compact["long"] = false
	compact["dormer"] = false
	compact["w"] = 1.30
	compact["d"] = 1.28
	compact["rise"] = .65
	return [look, plain, compact]

func _cells_of(box: Rect2) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for cx in range(floori(box.position.x / 4.0), floori(box.end.x / 4.0) + 1):
		for cz in range(floori(box.position.y / 4.0), floori(box.end.y / 4.0) + 1):
			found.append(Vector2i(cx, cz))
	return found

## L’emprise (cour comprise) tient-elle sur le replat, hors chaussée, hors rivière, hors emprises fixes,
## sans entrer chez une voisine ? Deux cours peuvent se toucher ; un logis jamais dans la cour d’autrui.
func _fits(plot: PackedVector2Array, body: PackedVector2Array) -> bool:
	var box := Layout.polygon_bounds(plot)
	if not Layout.FLAT_LAND.encloses(box):
		return false
	var neighbours := {}
	for cell in _cells_of(box):
		for index: int in _cells.get(cell, []):
			neighbours[index] = true
	for index: int in neighbours:
		var other: Array = _placed[index]
		if (other[2] as Rect2).intersects(box) and (not Geometry2D.intersect_polygons(plot, other[1]).is_empty() \
				or not Geometry2D.intersect_polygons(body, other[0]).is_empty()):
			return false
	var tested := {}
	for cell in _cells_of(box):
		for i: int in _blocked_cells.get(cell, []):
			if tested.has(i):
				continue
			tested[i] = true
			if _blocked_boxes[i].intersects(box) and not Geometry2D.intersect_polygons(plot, _blocked[i]).is_empty():
				return false
	if Layout.river_distance(box.get_center()) < Layout.RIVER_CLEARANCE + box.size.length() \
			and Layout.polygon_river_distance(plot) < Layout.RIVER_CLEARANCE:
		return false
	return not Layout.polygon_hits_streets(plot, _streets, 0.04)

static func _inside_any(point: Vector2, areas: Array) -> bool:
	for area: Array in areas:
		if (area[1] as Rect2).has_point(point) and Geometry2D.is_point_in_polygon(point, area[0]):
			return true
	return false

## Le point tombe-t-il déjà dans une cour posée ou une emprise fixe ? (tri rapide des arrières d’îlots)
func _occupied(point: Vector2) -> bool:
	for index: int in _cells.get(Vector2i(floori(point.x / 4.0), floori(point.y / 4.0)), []):
		var other: Array = _placed[index]
		if (other[2] as Rect2).has_point(point) and Geometry2D.is_point_in_polygon(point, other[0]):
			return true
	for i: int in _blocked_cells.get(Vector2i(floori(point.x / 4.0), floori(point.y / 4.0)), []):
		if _blocked_boxes[i].has_point(point) and Geometry2D.is_point_in_polygon(point, _blocked[i]):
			return true
	return false

func _occupy(plot: PackedVector2Array, body: PackedVector2Array) -> void:
	var box := Layout.polygon_bounds(plot)
	_placed.append([plot, body, box])
	for cell in _cells_of(box):
		if not _cells.has(cell):
			_cells[cell] = []
		_cells[cell].append(_placed.size() - 1)

## Côté extérieur d’une place : signe à appliquer à la normale de Layout.normals.
func _outward(name: String) -> float:
	var ring := Layout.centerline(name)
	var normal: Vector2 = Layout.normals(name)[0]
	var probe := ring[0] + normal * 0.1
	return -1.0 if Geometry2D.is_point_in_polygon(probe, ring) else 1.0

## Front de rue : les adresses se suivent le long de l’axe, de chaque côté (autour d’une place, côté
## extérieur). Chaque maison se tourne vers la tangente au droit de sa façade. Le front ne fait que
## noter les maisons (plan) ; build_house les dessine ensuite, habillées par l’âge.
func _frontage(name: String) -> void:
	var square := Layout.is_square(name)
	var length := Layout.path_length(name)
	var half := Layout.street_width(name) * 0.5
	var sides: Array = [_outward(name)] if square else [1.0, -1.0]
	for side: float in sides:
		var s := 0.2 if square else 0.4
		var slot := 0
		var end := length - (0.6 if square else 0.4)
		while s < end:
			var rng := RandomNumberGenerator.new()
			rng.seed = address_seed(name, side, s)
			var trade := rng.randf() < float(TRADE_SHARE.get(name, 0.06))
			var drawn := _draw_look(rng, trade)
			_draw_siting(rng, drawn, name)
			if district_rank == 5 and not trade and drawn["garden"] == "rear" \
					and Layout.point_at(name, s).y > Layout.BRIDGE.z:
				# La cour des Hauts garde son étendoir ou ses couches : le potager passe sur le côté.
				drawn["garden"] = "side"
			var placed := false
			for look in _variants(drawn):
				var extent := _extent(look)
				var mid := s + extent.x
				if mid + extent.x > (length + 0.3 if square else length):
					break
				var along := Layout.tangent_at(name, fposmod(mid, length) if square else mid)
				var normal := Vector2(along.y, -along.x) * side
				var center := Layout.point_at(name, fposmod(mid, length) if square else mid) \
					+ normal * (half + float(look["recul"]) + extent.y)
				var facade := -normal
				var yaw := rad_to_deg(atan2(facade.x, facade.y)) + float(look["skew"])
				var plot := outline(center, yaw, extent.x - CONTACT, extent.y - CONTACT, extent.y + YARD - CONTACT)
				var body := outline(center, yaw, extent.x - CONTACT, extent.y - CONTACT, extent.y - CONTACT)
				if _fits(plot, body):
					_occupy(plot, body)
					_record_house(center, yaw, look, trade, slot, name, "%s|%d|%d" % [name, signi(roundi(side)), roundi(s * 10.0)])
					slot += 1
					s = mid + extent.x + float(look["gap"])
					placed = true
					break
			if not placed:
				s += 0.4

## Note une adresse du plan : place, orientation et gabarit tirés de l’adresse, rue, rang et palier.
func _record_house(at: Vector2, yaw: float, look: Dictionary, trade: bool, variant: int, street: String, address: String) -> void:
	var threshold := 0 if trade else _next_lot_band()
	var extent := _extent(look)
	houses.append({"position": at, "yaw": yaw, "size": Vector2(extent.x*2.0, extent.y*2.0), "trade": trade,
		"band": threshold, "district": district_rank, "look": look, "street": street, "address": address,
		"slot": variant, "main": TRADE_SHARE.has(street)})

## Dessine une maison du plan dans son habit d’âge (house["dress"], city_ages.gd) : même adresse, même
## place et même orientation à tout âge ; toiture, murs, étages, devanture et vitrages suivent l’âge.
func build_house(root: Node3D, house: Dictionary) -> void:
	var look: Dictionary = house["look"]
	var dress: Dictionary = house["dress"]
	var at: Vector2 = house["position"]
	var street: String = house["street"]
	var key: String = house["address"]
	var shop: String = dress["shop"]
	var local := _at(root,at.x,at.y,house["yaw"])
	var body := _at(local, look["shift"], -look["setback"], look["tilt"])
	var w: float = look["w"]
	var d: float = look["d"]
	var h: float = dress["h"]
	var storeys: int = dress["storeys"]
	var wall: String = dress["wall"]
	var wall_kind: String = dress["wall_kind"]
	var timber: bool = dress["timber"]
	var roof: String = dress["roof"]
	var roof_kind: String = dress["roof_kind"]
	var shutters: String = look["shutters"]
	var lit := func(slot: int) -> bool: return Ages.lit(dress, key, slot)
	var front := d*.5+.013
	# Socle, murs, sablière ; bandeau d’étage, colombages, bardage ou chaînages selon l’habit.
	m._box(body,Vector3.UP*.11,Vector3(w+.10,.22,d+.10),STONE)
	m._box(body,Vector3.UP*(h*.5+.12),Vector3(w,h,d),wall)
	m._box(body,Vector3(0,h+.075,0),Vector3(w+.08,.09,d+.079),"#c9bfae" if wall_kind == "pierre" else BEAM)
	var upper: float = h*.52+.10
	if storeys == 2:
		_ages.floor_band(body, wall_kind, w, d, upper)
	if wall_kind == "bois" or wall_kind == "pierre":
		_ages.wall_trim(body, wall_kind, w, h, front, wall)
	else:
		for side: float in [-1,1]:
			if timber:
				m._box(body,Vector3(side*(w*.5-.035),h*.51+.1,front),Vector3(.075,h,.07),BEAM)
			else:
				for j in 3:
					m._box(body,Vector3(side*(w*.5-.05),.30+j*.24,front+.004),Vector3(.12 if j%2==0 else .17,.10,.05),"#cfc3ad")
	if timber and storeys == 2:
		for u: float in [-.25,.25]:
			m._box(body,Vector3(u*w,(upper+h+.12)*.5,front+.004),Vector3(.06,h+.12-upper,.05),BEAM)
		for side: float in [-1,1]:
			var brace: MeshInstance3D = m._box(body,Vector3(side*w*.37,(upper+h+.12)*.5,front+.006),Vector3(.05,(h-upper)*1.15,.045),BEAM)
			brace.rotation.z = side*.55
	# Porte, seuil et fenêtres sur rue.
	var door_x: float = look["door_side"] * (w*.5-.34) if not look["long"] else look["door_side"] * .16
	m._box(body,Vector3(door_x,.44,front),Vector3(.38,.72,.066),"#5a4a40")
	m._box(body,Vector3(door_x,.42,front+.02),Vector3(.28,.62,.04),look["door"])
	m._box(body,Vector3(door_x,.82,front+.02),Vector3(.46,.07,.08),"#cfc3ad")
	m._box(body,Vector3(door_x,.095,front+.16),Vector3(.61,.12,.33),"#b9ad97")
	var ground: Array[float] = []
	if look["long"]:
		for u: float in [-.36,.36]:
			if absf(u*w-door_x) > .45: ground.append(u*w)
	else:
		ground.append(-door_x*.9 if absf(door_x) > .1 else -w*.27)
	for i in ground.size():
		_window(body,ground[i],h*.30+.28 if storeys == 2 else h*.56,front,shutters,lit.call(i),look["boxes"])
	if storeys == 2:
		var tops: Array[float] = []
		tops.assign([-.33,0.0,.33] if look["long"] else [-.24,.24])
		for i in tops.size():
			_window(body,tops[i]*w,upper+.36,front,shutters,lit.call(i+3),look["boxes"] and i != 1)
	# Toiture : pignon sur rue (faîtage perpendiculaire) ou long pan (faîtage parallèle à la rue).
	var rise: float = dress["rise"]
	var eave := h+.16
	if look["long"]:
		var pivot := _at(body,0,0,90)
		_ages.roof(pivot,Vector3(0,eave,0),d+.25,w+.23,rise,roof_kind,roof)
		var gable_h := rise*(d-.14)/(d+.25)
		for end: float in [-1,1]:
			_gable_end(pivot,Vector3(0,eave+gable_h*.5,end*(w*.5+.004)),d-.14,gable_h,wall)
			var flank := _at(body,end*(w*.5+.017),0,end*90)
			_window(flank,0,h*.56 if storeys == 1 else upper+.36,0,shutters,lit.call(6+int(end > 0)))
		if look["dormer"] and roof_kind != "chaume":
			var dormer := _at(body,-look["door_side"]*w*.22,(d+.25)*.5*.52-.06,0)
			dormer.position.y = eave+rise*.40
			m._box(dormer,Vector3.UP*.12,Vector3(.38,.28,.34),wall)
			_ages.roof(dormer,Vector3.UP*.27,.50,.44,.20,roof_kind,roof)
			m._box(dormer,Vector3(0,.13,.176),Vector3(.18,.17,.02),LIT_GLASS if lit.call(8) else DARK_GLASS,lit.call(8))
	else:
		_ages.roof(body,Vector3(0,eave,0),w+.23,d+.25,rise,roof_kind,roof)
		var gable_h := rise*(w-.14)/(w+.23)
		for end: float in [-1,1]:
			_gable_end(body,Vector3(0,eave+gable_h*.5,end*(d*.5+.004)),w-.14,gable_h,wall)
		if gable_h > .34 and roof_kind != "chaume":
			m._box(body,Vector3(0,eave+gable_h*.32,front+.012),Vector3(.15,.17,.03),BEAM)
			m._box(body,Vector3(0,eave+gable_h*.32,front+.03),Vector3(.10,.12,.02),LIT_GLASS if lit.call(6) else DARK_GLASS,lit.call(6))
		var flank := _at(body,w*.5+.017,0,90)
		_window(flank,0,h*.56 if storeys == 1 else upper+.36,0,shutters,lit.call(7))
	# Cheminées : elles sortent du pan, côté pignon ou au faîtage.
	for i in look["chimneys"]:
		var side: float = look["chimney_side"] * (1.0 if i == 0 else -1.0)
		var top := eave+rise+.32
		var cx: float
		var cz: float
		var base: float
		if look["long"]:
			cx = side*w*.30
			cz = -.08
			base = eave+rise*(1.0-absf(cz)/((d+.25)*.5))-.15
		else:
			cx = side*(w+.23)*.5*.42
			cz = -d*.18
			base = eave+rise*(1.0-absf(cx)/((w+.23)*.5))-.15
		var stack := top-base
		m._box(body,Vector3(cx,base+stack*.5,cz),Vector3(.21,stack,.19),look["chimney_color"])
		m._box(body,Vector3(cx,top+.02,cz),Vector3(.29,.08,.26),look["chimney_color"])
		m._box(body,Vector3(cx,top+.065,cz),Vector3(.17,.02,.15),"#494752")
	# Façade sur cour : fenêtre, porte basse et sablière, lisibles quand la rue tourne le dos à la caméra.
	var rear := _at(body,0,-front,180)
	_window(rear,.21*w,h*.56 if storeys == 1 else h*.30+.28,0,shutters,lit.call(9))
	if storeys == 2:
		_window(rear,-.22*w,upper+.36,0,shutters,lit.call(10))
	m._box(rear,Vector3(-.24*w,.40,.01),Vector3(.30,.58,.05),look["door"])
	m._box(rear,Vector3(0,.27,.005),Vector3(w+.035,.073,.065),BEAM)
	if look["lean"] != 0.0:
		_lean_to(body,look["lean"],w,d,roof)
	if look["garden"] == "side":
		_side_garden(local,look,w,d)
	elif look["garden"] == "rear":
		_rear_garden(local,look,w,d)
	if not shop.is_empty():
		_ages.shop_front(body,shop,w,front,door_x,look["door_side"],shutters,dress["age"])
	elif int(house["district"])==5 and at.y>Layout.BRIDGE.z:
		_garden(body,rear,front,w,house["slot"],shutters,at)
	if dress["banner"] and not look["long"]:
		_ages.house_banner(body,0.0,h-.05,front+.02,dress["banner_color"])
	if dress["fence"]:
		var extent := _extent(look)
		_ages.front_fence(local,extent.x-.12,extent.y+float(look["recul"])*.55,float(look["shift"])+door_x)
	_door_path(body,local.transform*body.transform,door_x,front,street,dress["path"])

## Appentis de planches contre un pignon, toit à un pan dans la teinte de la toiture.
func _lean_to(body: Node3D, side: float, w: float, d: float, roof: String) -> void:
	var shed := _at(body, side*(w*.5+.23), -d*.16, 0)
	m._box(shed,Vector3.UP*.33,Vector3(.42,.62,d*.60),PLANKS)
	for i in 3:
		m._box(shed,Vector3(side*.214,.33,-d*.2+i*d*.2),Vector3(.02,.60,.05),BEAM)
	m._box(shed,Vector3(side*.214,.28,d*.18),Vector3(.02,.46,.24),"#5a4a40")
	var previous := _hint(Kit.ARDOISE)
	var top: MeshInstance3D = m._box(shed,Vector3(0,.70,0),Vector3(.54,.05,d*.68),roof)
	top.rotation.z = side*.42
	_hint(previous)

## Jardinet de côté : palissade basse, carrés de légumes et arbuste ou petit fruitier.
func _side_garden(local: Node3D, look: Dictionary, w: float, d: float) -> void:
	var side: float = look["garden_side"]
	var edge: float = look["shift"] + side*(w*.5+.05)
	var cx := edge + side*.33
	var depth := d*.82
	var cz: float = -look["setback"] - d*.05
	var garden := _at(local, cx, cz, 0)
	_picket(garden, Vector3(side*.29,0,0), depth, 90)
	_picket(garden, Vector3(0,0,depth*.5), .58, 0)
	_picket(garden, Vector3(0,0,-depth*.5), .58, 0)
	m._box(garden,Vector3(0,.03,0),Vector3(.52,.05,depth-.06),"#7d6a52")
	match int(look["shrub"]):
		0:
			for j in 3:
				m._solid(garden,Vector3(-.08+(j%2)*.16,.13,-depth*.3+j*depth*.3),Vector3(.20,.16,.20),"#6f8a5e",6)
		1:
			m._cylinder(garden,Vector3(0,.28,0),.04,.055,.56,BEAM,6)
			m._solid(garden,Vector3(0,.66,0),Vector3(.46,.42,.46),"#6c8a60",7)
			for k in 3:
				m._solid(garden,Vector3(-.13+k*.13,.62+.06*(k%2),.18),Vector3.ONE*.08,"#c58868",5)
		_:
			for j in 2:
				m._box(garden,Vector3(-.12+j*.24,.08,0),Vector3(.14,.08,depth*.8),"#866d5b")
				for k in 3:
					m._solid(garden,Vector3(-.12+j*.24,.15,-depth*.27+k*depth*.27),Vector3(.13,.12,.13),"#7f9a63",5)

## Potager de cour derrière la maison, fermé d’une clôture basse.
func _rear_garden(local: Node3D, look: Dictionary, w: float, d: float) -> void:
	var back: float = -look["setback"] - d*.5 - .07
	var garden := _at(local, look["shift"], back - .26, 0)
	var width := w*.86
	_picket(garden, Vector3(0,0,-.24), width, 0)
	for side: float in [-1,1]:
		_picket(garden, Vector3(side*width*.5,0,0), .48, 90)
	for i in 3:
		var u := (i-1)*width*.3
		m._box(garden,Vector3(u,.05,0),Vector3(width*.22,.07,.36),"#866d5b")
		m._solid(garden,Vector3(u,.13,0),Vector3(width*.18,.13,.28),["#7f9a63","#93a35e","#6b8a62"][i],6)

## Clôture de piquets blonds, centrée sur at, tournée de yaw degrés.
func _picket(root: Node3D, at: Vector3, length: float, yaw: float) -> void:
	var fence := _at(root, at.x, at.z, yaw)
	var n := maxi(2, ceili(length/.16))
	for i in range(n+1):
		m._box(fence,Vector3(-length*.5+i*length/n,.13,0),Vector3(.035,.26,.035),"#c8b48f")
	m._box(fence,Vector3(0,.18,0),Vector3(length,.03,.025),"#b49b74")
func _garden(house: Node3D,rear: Node3D,front: float,w: float,variant: int,shutters: String,address := Vector2.ZERO) -> void:
	_mark("gardens",address)
	match posmod(variant,3):
		0:
			# Les draps pendent sur la corde tendue dans la cour, entre deux montants.
			for side: float in [-1,1]:
				m._box(rear,Vector3(side*w*.45,.54,.48),Vector3(.047,1.08,.05),WOOD)
			m._box(rear,Vector3(0,1.04,.48),Vector3(w*.93,.026,.027),"#a78d72")
			m._box(rear,Vector3(-.23,.81,.48),Vector3(.46,.45,.045),"#ead8b9").rotation.x=.09
			m._box(rear,Vector3(.21,.89,.49),Vector3(.27,.29,.045),shutters).rotation.x=.14
		1:
			# Les roses trémières encadrent la porte sans empiéter sur les dalles.
			m._box(house,Vector3(-w*.28,.14,front+.16),Vector3(.60,.23,.27),"#b48b6f")
			for i in 3:
				var stem := Vector3(-w*.28+(i-1)*.18,.34+.06*(i%2),front+.17)
				m._solid(house,stem,Vector3(.21,.35,.16),"#778465",6)
				m._solid(house,stem+Vector3.UP*.15,Vector3(.15,.16,.13),"#c8908a",6)
		2:
			var shade: MeshInstance3D = m._box(house,Vector3(.22,.91,front+.17),Vector3(.66,.09,.43),shutters)
			shade.rotation.x=.22
			for side: float in [-1,1]:
				m._box(house,Vector3(.22+side*.26,.78,front+.13),Vector3(.045,.23,.055),BEAM).rotation.x=.64

# Les dalles partent de la marche réelle et rejoignent le bord de la rue de façade, droit devant la porte :
# terre battue au hameau, pierre ensuite (teinte de l’âge).
func _door_path(house: Node3D, pose: Transform3D, door_x: float, front: float, street: String, tone := "#b9ad97") -> void:
	var start := pose*Vector3(door_x,0,front+.27)
	var distance := Layout.distance_to_street(Vector2(start.x, start.z), street)
	if distance>.015 and distance<4.2:
		m._box(house,Vector3(door_x,.054,front+.27+distance*.5),Vector3(.51,.084,distance+.04),tone)

func _stall(root: Node3D,x: float,z: float,yaw: float,color: String,wares: String) -> void:
	var t := _at(root,x,z,yaw)
	t.scale=Vector3(.84,.80,.85)
	m._box(t,Vector3(0,.39,.02),Vector3(1.48,.13,.68),"#b69066")
	for side: float in [-1,1]:
		for end: float in [-1,1]:
			m._box(t,Vector3(side*.62,.69,end*.30),Vector3(.075,1.37,.075),BEAM)
		m._box(t,Vector3(side*.64,.22,0),Vector3(.11,.40,.66),WOOD)
	for side: float in [-1,1]:
		m._box(t,Vector3(0,1.46,side*.239),Vector3(1.70,.065,.54),color).rotation.x=side*.37
		m._box(t,Vector3(0,1.31,side*.475),Vector3(1.70,.115,.042),"#c5b69a")
	for i in 3:
		m._box(t,Vector3((i-1)*.43,.50,.1),Vector3(.37,.13,.40),"#9a7354")
		m._solid(t,Vector3((i-1)*.43,.59,.12),Vector3(.31,.18,.33),wares,6)

## Place marchande : quatre étals ; la croix de halle du village, puis la halle couverte du bourg.
func _market(root: Node3D) -> void:
	_stall(root,11.02,3.55,87,"#a69080","#b0916e")
	_stall(root,11.06,6.83,91,"#879496","#8d9b7c")
	_stall(root,16.85,3.59,-90,"#939b83","#b19676")
	_stall(root,16.84,6.99,-88,"#ab9b80","#a89398")
	if age >= 3:
		_mark("halle", Ages.MARKET_HALL[0])
		_ages.halle(root, Ages.MARKET_HALL[0], Ages.MARKET_HALL[1], Ages.MARKET_HALL[2], age)
		return
	# La croix de halle abrite la cloche sous une flèche de cuivre patiné.
	var bell := _at(root,14,5.25,45)
	bell.scale=Vector3(.9,.85,.9)
	m._cylinder(bell,Vector3.UP*.10,.69,.79,.19,"#bbb09b",8)
	for s: float in [-1,1]:
		for t: float in [-1,1]:
			m._box(bell,Vector3(.33*s,.79,.33*t),Vector3(.10,1.29,.10),BEAM)
	m._box(bell,Vector3.UP*1.41,Vector3(.89,.15,.89),WOOD)
	m._cylinder(bell,Vector3.UP*1.78,.11,.80,.62,"#62847d",4).rotation.y=PI/4
	m._cylinder(bell,Vector3.UP*2.15,.011,.13,.24,"#ceab69",8)
	m._cylinder(bell,Vector3.UP*1.09,.11,.21,.30,"#be9765",8)

func _rack(root: Node3D,x: float,z: float,rotation: float) -> void:
	var t := _at(root,x,z,rotation)
	for side: float in [-1,1]:
		m._box(t,Vector3(side*.68,.12,0),Vector3(.15,.23,1.02),BEAM)
	for layer in 3:
		for j in 3-layer:
			var log_piece: MeshInstance3D = m._cylinder(t,Vector3(0,.27+layer*.20,(j-(2-layer)*.5)*.24),.135,.135,1.85+((j+layer)%2)*.16,"#9f805b",7)
			log_piece.rotation.z=PI*.5

func _kiln(root: Node3D,x: float,z: float) -> void:
	var k := _at(root,x,z,15)
	_mark("kilns",Vector2(x,z))
	k.scale=Vector3(.76,.72,.76)
	m._cylinder(k,Vector3.UP*.22,.91,.98,.44,"#968779",10)
	m._cylinder(k,Vector3.UP*.85,.51,.88,1.07,"#aa9382",10)
	m._cylinder(k,Vector3.UP*1.32,.37,.57,.53,"#9e877b",10)
	m._cylinder(k,Vector3.UP*1.84,.21,.30,.8,"#a28b7e",8)
	for y in [.49,.99,1.51,2.27]:
		var radius := .85 if y<.7 else (.66 if y<1.1 else (.34 if y<1.8 else .25))
		m._cylinder(k,Vector3.UP*y,radius,radius,.089,"#826c63",10)
	m._box(k,Vector3(0,.32,.84),Vector3(.60,.39,.09),"#504c50")
	m._box(k,Vector3(0,.24,.89),Vector3(.37,.17,.042),"#ba8962")

func _crane(root: Node3D,x: float,z: float) -> void:
	var g := _at(root,x,z,16)
	_mark("crane",Vector2(x,z))
	m._box(g,Vector3.UP*.12,Vector3(1.34,.24,1.16),STONE)
	m._box(g,Vector3.UP*1.38,Vector3(.22,2.58,.22),BEAM)
	m._box(g,Vector3(.45,2.54,0),Vector3(1.65,.18,.19),WOOD)
	m._box(g,Vector3(.42,2.09,0),Vector3(1.26,.12,.14),BEAM).rotation.z=.73
	m._cylinder(g,Vector3(.85,2.49,.02),.155,.155,.20,"#6a6057",9).rotation.x=PI*.5
	m._box(g,Vector3(.85,1.85,0),Vector3(.032,1.22,.032),"#d0b38b")
	m._box(g,Vector3(.85,1.05,0),Vector3(.62,.44,.55),WOOD)
	m._box(g,Vector3(.85,1.05,.284),Vector3(.69,.06,.045),BEAM).rotation.z=.49
	m._cylinder(g,Vector3(0,1.05,.18),.35,.35,.14,WOOD,12).rotation.x=PI*.5

func _workshops(root: Node3D) -> void:
	var tones := ["#a38c75", "#ad9577", "#9c8b73"]
	for i in PADS.size():
		var pad: Array = PADS[i]
		m._box(root,Vector3(pad[0].x,.003,pad[0].y),Vector3(pad[1].x,.102,pad[1].y),tones[i])
	for i in 3:
		m._box(root,Vector3(-12.45+i*.32,.15,10.96),Vector3(.27,.20,.29),"#bb8d71")
		m._cylinder(root,Vector3(-11.6+i*.23,.17,8.91),.11,.14,.27,"#bc9576",7)
	_kiln(root,KILNS[0].x,KILNS[0].y)
	_kiln(root,KILNS[1].x,KILNS[1].y)
	_crane(root,CRANE.x,CRANE.y)
	for rack: Array in RACKS:
		_rack(root,rack[0].x,rack[0].y,rack[1])
	var wharf := _at(root,WHARF.x,WHARF.y,0)
	for i in 12:
		m._box(wharf,Vector3(0,.10,(i-5.5)*.26),Vector3(1.34,.18,.247),WOOD)
	for x: float in [-.63,.63]:
		for z: float in [-1.4,0.,1.4]:
			m._cylinder(wharf,Vector3(x,-.11,z),.087,.10,1.23,BEAM,7)
		m._box(wharf,Vector3(x,.41,0),Vector3(.038,.041,2.82),"#c9ac85")

func _field(root: Node3D,x: float,z: float,w: float,d: float,crop: int,turn:=false) -> void:
	var local := _at(root,x,z,90 if turn else 0)
	_mark("fields",Rect2(Vector2(x,z)-Vector2(w,d)*.5,Vector2(w,d)))
	if turn:
		var old_w := w
		w=d
		d=old_w
	var soil: String = ["#9f865f","#806f59","#9c896b","#817058"][crop]
	m._box(local,Vector3.UP*.002,Vector3(w,.11,d),soil)
	var rows := row_count(w)
	for i in rows:
		var u := (float(i)+.5)*w/rows-w*.5
		var ridge: MeshInstance3D = m._mesh(local,Vector3(u,.095,0),gable,"#ae8e6a",false)
		ridge.scale=Vector3(w/rows*.67,.11,d-.27)
	for s: float in [-1,1]:
		m._box(local,Vector3(s*w*.5,.035,0),Vector3(.12,.12,d+.12),"#ad9b7c")

func _fence(root: Node3D,x: float,z: float,length: float,yaw:=0.) -> void:
	var f := _at(root,x,z,yaw)
	var n := ceili(length/1.26)
	for i in range(n+1):
		m._box(f,Vector3(-length*.5+i*length/n,.27,0),Vector3(.10,.56,.11),BEAM)
	for h: float in [.21,.42]:
		m._box(f,Vector3(0,h,0),Vector3(length,.063,.078),WOOD)

func _orchard(root: Node3D,x: float,z: float,nx: int,nz: int) -> void:
	for i in nx:
		for j in nz:
			_fruit_tree(root, Vector2(x+i*1.52, z+j*1.57), 1.0)

func _fruit_tree(root: Node3D, at: Vector2, size: float) -> void:
	var tree := _at(root,at.x,at.y,0)
	tree.scale = Vector3.ONE * size
	m._cylinder(tree,Vector3.UP*.49,.067,.095,.99,BEAM,7)
	m._solid(tree,Vector3(-.14,1.10,0),Vector3(.92,.90,.91),"#78926d",7)
	m._solid(tree,Vector3(.23,1.27,-.11),Vector3(.80,.77,.81),"#90a37a",7)
	for k in 3:
		m._solid(tree,Vector3(-.28+k*.18,.99+k*.11,.36),Vector3.ONE*.15,"#c58868",6)

func _windmill(root: Node3D,x: float,z: float) -> void:
	var mill := _at(root,x,z,29)
	_mark("mill",Vector2(x,z))
	m._cylinder(mill,Vector3.UP*.22,.91,.98,.44,STONE,10)
	m._cylinder(mill,Vector3.UP*1.73,.63,.91,2.97,"#dfcdb1",10)
	m._cylinder(mill,Vector3.UP*3.19,.74,.71,.18,BEAM,10)
	m._cylinder(mill,Vector3.UP*3.68,.04,.89,.86,"#557375",10)
	m._cylinder(mill,Vector3.UP*4.16,.025,.095,.24,"#bca065",8)
	m._box(mill,Vector3(0,.52,.79),Vector3(.38,.76,.10),BEAM)
	for y: float in [1.32,2.16]:
		m._box(mill,Vector3(-.69+(y-1.32)*.09,y,.28),Vector3(.13,.32,.23),"#685c53")
	m._cylinder(mill,Vector3(0,2.75,.71),.24,.25,.49,BEAM,10).rotation.x=PI*.5

func _hay(root: Node3D,x: float,z: float) -> void:
	var stack := _at(root,x,z,12)
	m._cylinder(stack,Vector3.UP*.39,.64,.76,.78,"#c39957",11)
	m._cylinder(stack,Vector3.UP*.76,.63,.70,.24,"#d9b469",11)
	m._cylinder(stack,Vector3.UP*1.00,.31,.66,.42,"#dfbb75",11)
	m._cylinder(stack,Vector3.UP*1.32,.07,.35,.30,"#e8c67f",11)
	m._box(stack,Vector3.UP*1.43,Vector3(.085,.45,.085),BEAM)
	for i in 8:
		var theta := TAU*i/8
		var stake := _at(stack,.69*cos(theta),.69*sin(theta),-rad_to_deg(theta))
		m._box(stake,Vector3.UP*.38,Vector3(.027,.58,.044),"#b48c56").rotation.z=-.11

func _scarecrow(root: Node3D,x: float,z: float) -> void:
	var figure := _at(root,x,z,19)
	m._box(figure,Vector3.UP*.94,Vector3(.10,1.88,.11),WOOD)
	m._box(figure,Vector3.UP*1.22,Vector3(1.33,.09,.09),WOOD).rotation.z=.09
	m._cylinder(figure,Vector3.UP*1.05,.16,.29,.45,"#607d83",7)
	for side: float in [-1,1]:
		var sleeve: MeshInstance3D = m._box(figure,Vector3(side*.31,1.23+side*.03,0),Vector3(.44,.19,.20),"#728b8a")
		sleeve.rotation.z=side*-.12+.09
	m._solid(figure,Vector3.UP*1.50,Vector3(.34,.36,.33),"#bd925d",7)
	m._cylinder(figure,Vector3.UP*1.67,.33,.41,.075,"#d9b571",9).rotation.z=.10
	m._cylinder(figure,Vector3.UP*1.78,.11,.21,.23,"#d2a35f",8).rotation.z=.10
	m._cylinder(figure,Vector3.UP*1.36,.16,.22,.11,"#ba6350",7)
	m._box(figure,Vector3(.14,1.18,.18),Vector3(.12,.34,.06),"#c66d55").rotation.z=.32

func _berry_hedge(root: Node3D,x: float,z: float) -> void:
	for i in 4:
		var bush := _at(root,x+i*.42,z,29*i)
		m._solid(bush,Vector3.UP*.36,Vector3(.66,.65,.58),"#677e5c",7)
		for p: Vector3 in [Vector3(.15,.55,.09),Vector3(-.17,.40,.19),Vector3(.12,.38,-.22)]:
			m._solid(bush,p,Vector3(.13,.14,.12),"#ae5860",6)

func _farms(root: Node3D) -> void:
	_windmill(root,Layout.MILL.x,Layout.MILL.y)
	for plot: Array in PLOTS:
		_field(root,plot[0].x,plot[0].y,plot[1].x,plot[1].y,plot[2],plot[3])
	_scarecrow(root,-16.80,-27.03)
	_berry_hedge(root,HEDGE.x,HEDGE.y)
	for orchard: Array in ORCHARDS:
		if orchard[0].y < 0.0:
			_orchard(root,orchard[0].x,orchard[0].y,orchard[1],orchard[2])
	for fence: Array in FENCES:
		if fence[0].y < 0.0:
			_fence(root,fence[0].x,fence[0].y,fence[1],fence[2])
	for hay: Vector2 in HAY:
		_hay(root,hay.x,hay.y)

func _gateway(root: Node3D,x: float,z: float) -> void:
	_mark("gateway",Vector2(x,z))
	for side: float in [-1,1]:
		var p := _at(root,x+side*1.13,z,0)
		m._cylinder(p,Vector3.UP*.23,.475,.54,.46,STONE,8)
		m._cylinder(p,Vector3.UP*1.18,.40,.45,1.91,"#bcaa94",8)
		m._cylinder(p,Vector3.UP*2.08,.48,.45,.16,"#95887a",8)
		m._cylinder(p,Vector3.UP*2.54,.02,.56,.87,"#5b7182",8)
		m._box(p,Vector3(0,1.35,.413),Vector3(.12,.42,.04),"#756750")
		m._box(p,Vector3(0,1.80,.43),Vector3(.29,.40,.04),"#98717c")
		m._cylinder(p,Vector3.UP*3.00,.011,.04,.20,"#c3a36a",7)

func _heights(root: Node3D) -> void:
	_gateway(root,Layout.GATEWAY.x,Layout.GATEWAY.y)
	for fence: Array in FENCES:
		if fence[0].y > 0.0:
			_fence(root,fence[0].x,fence[0].y,fence[1],fence[2])
	for orchard: Array in ORCHARDS:
		if orchard[0].y > 0.0:
			_orchard(root,orchard[0].x,orchard[0].y,orchard[1],orchard[2])

## Fronts de rue d’un rang : le rang II reprend aussi les rues de fondation (hors parvis).
func _ring_streets(ring: int) -> Array[String]:
	var names: Array[String] = []
	for name: String in Layout.STREETS:
		var rank := Layout.street_rank(name)
		if name != "parvis" and (rank == ring or (ring == 2 and rank < 2)):
			names.append(name)
	return names

## Arrières d’îlots du rang : sur une trame jitterée des clairières du rang, à l’écart des chaussées
## ouvertes mais près d’elles (derrière les maisons), jamais sur le front d’une rue future.
func _back_yards(ring: int) -> void:
	# Bandes autour des axes : à 5,2 du bord d’une rue ouverte du rang, à 4,6 du bord d’une rue future.
	var open: Array = []
	var future: Array = []
	for name: String in Layout.STREETS:
		var outline := Layout.centerline(name)
		var reach := (5.2 if Layout.street_rank(name) <= ring else 4.6) + Layout.street_width(name) * 0.5
		var grown: Array = Geometry2D.offset_polygon(outline, reach) if Layout.is_square(name) \
			else Geometry2D.offset_polyline(outline, reach)
		for polygon: PackedVector2Array in grown:
			if Geometry2D.is_polygon_clockwise(polygon):
				continue
			(open if Layout.street_rank(name) <= ring else future).append([polygon, Layout.polygon_bounds(polygon)])
	_yard_reach[ring] = [open, future]
	for zone: Array in Layout.UNLOCK_ZONES:
		if int(zone[0]) != ring:
			continue
		var area: Rect2 = zone[1]
		var x := area.position.x + 0.8
		while x < area.end.x - 0.4:
			var z := area.position.y + 0.8
			while z < area.end.y - 0.4:
				_back_yard(ring, Vector2(x, z))
				z += 1.35
			x += 1.35

func _back_yard(ring: int, cell: Vector2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(roundi(cell.x * 10.0), roundi(cell.y * 10.0)))
	var at := cell + Vector2(rng.randf_range(-0.55, 0.55), rng.randf_range(-0.55, 0.55))
	var roll := rng.randf()
	var kind := "verger" if roll < 0.34 else ("potager" if roll < 0.56 else ("appentis" if roll < 0.7 else ("haie" if roll < 0.84 else "")))
	if kind.is_empty() or _occupied(at):
		return
	# Tri rapide (polygones natifs) : près d’une rue ouverte, loin d’une rue future.
	var reach: Array = _yard_reach[ring]
	if not _inside_any(at, reach[0]) or _inside_any(at, reach[1]):
		return
	var open_gap := INF
	var future_gap := INF
	var nearest := ""
	var near := Layout.streets_near(at, 5.5)
	for name: String in near:
		var d: float = near[name]
		if Layout.street_rank(name) <= ring:
			if d < open_gap:
				open_gap = d
				nearest = name
		else:
			future_gap = minf(future_gap, d)
	if nearest.is_empty() or open_gap < 0.9 or open_gap > 5.2 or future_gap < 4.6:
		return
	# Le décor de cour s’aligne sur la rue la plus proche, à quelques degrés près.
	var line := Layout.centerline(nearest)
	var axis := Layout.closest_on_line(at, line)
	var away := (at - axis).normalized()
	var yaw := rad_to_deg(atan2(away.x, away.y)) + rng.randf_range(-12.0, 12.0)
	var size := {"verger": Vector2(1.0, 1.0), "potager": Vector2(1.3, 0.95), "appentis": Vector2(0.95, 0.75),
		"haie": Vector2(1.5, 0.55)}[kind] as Vector2
	var area := Layout.rectangle(at, deg_to_rad(yaw), size.x * 0.5, size.y * 0.5, size.y * 0.5)
	if not _fits(area, area):
		return
	_occupy(area, area)
	var yard := {"position": at, "kind": kind, "outline": area, "district": ring, "yaw": yaw, "size": size}
	# Les derniers tirages du générateur (taille du fruitier, toit de l’appentis) restent dans l’ordre.
	match kind:
		"verger":
			yard["scale"] = rng.randf_range(0.7, 0.95)
		"appentis":
			yard["roof"] = Palette.HOUSE_ROOFS[rng.randi_range(0, Palette.HOUSE_ROOFS.size() - 1)]
	yards.append(yard)

## Dessine un arrière d’îlot du plan (l’appentis prend le chaume au village).
func build_yard(root: Node3D, yard: Dictionary) -> void:
	var at: Vector2 = yard["position"]
	var size: Vector2 = yard["size"]
	var local := _at(root, at.x, at.y, yard["yaw"])
	match String(yard["kind"]):
		"verger":
			_fruit_tree(local, Vector2.ZERO, yard["scale"])
		"potager":
			_picket(local, Vector3(0, 0, -size.y * 0.5 + 0.03), size.x - 0.06, 0)
			_picket(local, Vector3(0, 0, size.y * 0.5 - 0.03), size.x - 0.06, 0)
			for side: float in [-1, 1]:
				_picket(local, Vector3(side * (size.x * 0.5 - 0.03), 0, 0), size.y - 0.06, 90)
			for i in 3:
				var u := (i - 1) * 0.36
				m._box(local, Vector3(u, .05, 0), Vector3(.26, .07, size.y - .25), "#866d5b")
				m._solid(local, Vector3(u, .13, 0), Vector3(.2, .13, size.y - .35), ["#7f9a63","#93a35e","#6b8a62"][i], 6)
		"appentis":
			m._box(local, Vector3.UP * .33, Vector3(.82, .62, .6), PLANKS)
			m._box(local, Vector3(.2, .28, .305), Vector3(.24, .46, .02), "#5a4a40")
			var previous := _hint(Kit.ARDOISE)
			var top: MeshInstance3D = m._box(local, Vector3(0, .70, 0), Vector3(.92, .05, .74),
				Ages.THATCH[0] if age <= 2 else String(yard["roof"]))
			top.rotation.x = -.32
			_hint(previous)
			for i in 3:
				m._cylinder(local, Vector3(-.2 + i * .2, .12, -.42), .09, .09, .24, "#9f805b", 7).rotation.z = PI * .5
		"haie":
			for i in 3:
				m._solid(local, Vector3(-.45 + i * .45, .3, 0), Vector3(.55, .55, .45), ["#677e5c", "#6f8a5e", "#5f7a58"][i], 7)

## Plan complet des quartiers (maisons et arrières d’îlots de chaque rang), calculé au premier besoin.
## La campagne (city_countryside.gd) en tire l’emprise de la cité à chaque niveau.
func plan() -> Dictionary:
	if _plan.is_empty():
		_compute_plan()
	return _plan

## Plan complet des rangs II à V (adresses, gabarits, cours), calculé une fois puis partagé.
func _compute_plan() -> void:
	houses.clear()
	yards.clear()
	_placed.clear()
	_cells.clear()
	_blocked = reserved_areas()
	_blocked_boxes.clear()
	for area in _blocked:
		_blocked_boxes.append(Layout.polygon_bounds(area))
	_blocked_cells.clear()
	for i in _blocked.size():
		for cell in _cells_of(_blocked_boxes[i]):
			if not _blocked_cells.has(cell):
				_blocked_cells[cell] = []
			_blocked_cells[cell].append(i)
	for ring in range(2, 6):
		district_rank = ring
		lot_number = 0
		for name in _ring_streets(ring):
			_frontage(name)
		_back_yards(ring)
	for house: Dictionary in houses:
		house["hamlet"] = int(house["district"]) <= 3 and HAMLET.has_point(house["position"])
	_plan = {"houses": houses.duplicate(), "yards": yards.duplicate()}

## Choisit le décor d’un niveau à un âge : adresses du plan ouvertes (rangs jusqu’au niveau, plus les
## maisons du hameau), habit de chaque maison, mobilier d’âge et enceinte. roads : tronçons ouverts
## (dont les dessertes d’une ancienne partie), que l’enceinte laisse dedans.
func select(rank: int, roads: Array = [], at_age := -1) -> void:
	level = clampi(rank, 1, 5)
	age = Ages.age_of(level if at_age < 0 else at_age)
	if _plan.is_empty():
		_compute_plan()
	houses.clear()
	yards.clear()
	landmarks.clear()
	extras.clear()
	for house: Dictionary in _plan["houses"]:
		if int(house["district"]) <= level or bool(house["hamlet"]):
			var entry := house.duplicate()
			entry["dress"] = Ages.dress(house, age)
			houses.append(entry)
	for yard: Dictionary in _plan["yards"]:
		if int(yard["district"]) <= level:
			yards.append(yard)
	if level >= 2 and age >= 2:
		extras.append({"kind": "puits", "position": Ages.MARKET_WELL, "place": "place_marche"})
	if age >= 4:
		for spot: Array in Ages.square_spots(level):
			var monument: bool = age >= 5 and spot[0] == "place_marche"
			extras.append({"kind": "monument" if monument else "statue", "position": spot[1], "place": spot[0]})
	enclosure = Ages.enclosure(age, enclosure_solids(roads)) if level >= 3 else {}

## Ce que l’enceinte garde dedans sans jamais le couper : chaussées ouvertes, parcelles ouvertes (et
## celles qu’une desserte relie), maisons avec leur cour, arrières d’îlots, repères et mobilier.
func enclosure_solids(roads: Array = []) -> Array:
	var solids := []
	var names: Array = Layout.open_streets(level, [])
	for name: String in roads:
		if Layout.STREETS.has(name) and not names.has(name):
			names.append(name)
	for name: String in names:
		solids.append(Layout.surface(name))
	for id: String in Layout.SITES:
		if int(Layout.SITES[id]["rank"]) <= level or names.has(Layout.access_street(id)):
			solids.append(Layout.site_outline(id, 0.1))
	for house: Dictionary in houses:
		solids.append(house_outlines(house)[0])
	for yard: Dictionary in yards:
		solids.append(yard["outline"])
	var zones := Layout.open_zones(level)
	for area: PackedVector2Array in reserved_areas():
		var center := Layout.polygon_bounds(area).get_center()
		for zone in zones:
			if zone.has_point(center):
				solids.append(area)
				break
	for extra: Dictionary in extras:
		solids.append(_disc(extra["position"], 0.7))
	return solids

## Pièces à poser, chacune avec son point d’ancrage (la case de cuisson) :
## [{"at": Vector2, "build": Callable(parent)}]. Repères, maisons, cours, mobilier et enceinte.
func items() -> Array:
	var list := []
	var builders := {2: _market, 3: _workshops, 4: _farms, 5: _heights}
	for ring in range(2, level + 1):
		list.append({"at": LANDMARK_ANCHORS[ring], "build": builders[ring]})
	for house: Dictionary in houses:
		list.append({"at": house["position"], "build": build_house.bind(house)})
	for yard: Dictionary in yards:
		list.append({"at": yard["position"], "build": build_yard.bind(yard)})
	for extra: Dictionary in extras:
		list.append({"at": extra["position"], "build": _build_extra.bind(extra)})
	if not enclosure.is_empty():
		var kind: String = enclosure["kind"]
		for piece: Array in enclosure["pieces"]:
			list.append({"at": (piece[0] + piece[1]) * 0.5, "build": _ages.wall_piece.bind(piece[0], piece[1], kind)})
		var towers: Array = enclosure["towers"]
		for i in towers.size():
			list.append({"at": towers[i], "build": _ages.tower.bind(towers[i], i, age)})
		for gate: Dictionary in enclosure["gates"]:
			list.append({"at": gate["at"], "build": _ages.gate.bind(gate["at"], gate["yaw"], gate["kind"], age)})
	return list

func _build_extra(root: Node3D, extra: Dictionary) -> void:
	_mark(extra["kind"], extra["position"])
	match String(extra["kind"]):
		"puits":
			_ages.well(root, extra["position"])
		"statue":
			var toward: Vector2 = Layout.polygon_bounds(Layout.centerline(extra["place"])).get_center() - (extra["position"] as Vector2)
			_ages.statue(root, extra["position"], atan2(toward.x, toward.y) if toward.length() > 0.2 else 0.0, age)
		"monument":
			_ages.monument(root, extra["position"])

## Pose le décor des quartiers ouverts jusqu’au rang donné, habillé à l’âge donné (par défaut l’âge
## du rang). Le rang n’agit que sur l’étendue : une maison ou une cour garde sa place et son gabarit
## quand la cité s’agrandit, et son adresse d’un âge à l’autre.
func populate(root: Node3D, rank: int, roads: Array = [], at_age := -1) -> void:
	select(rank, roads, at_age)
	for item: Dictionary in items():
		(item["build"] as Callable).call(root)
