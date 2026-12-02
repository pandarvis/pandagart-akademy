extends RefCounted
## Décor des quartiers du bourg des Lanternes, porté de ville/faubourgs.gd.
## Les maisons de décor (logis et échoppes) bordent les rues ouvertes ; elles ne sont jamais des
## adresses jouables : les 14 parcelles et l’Académie restent gérées par la scène de la cité.
## Chaque maison garde son palier d’occupation (« band ») pour le raccord à la population (lot 5).
## Lot 2 : chaque maison tire son gabarit (un ou deux niveaux, pignon sur rue ou long pan), ses teintes,
## son jardinet, sa clôture, son appentis, ses cheminées et un léger décalage dans son emprise d’un
## générateur semé par son adresse : la même ville revient à chaque chargement.
const Layout = preload("res://scripts/city_layout.gd")
const Palette = preload("res://scripts/city_palette.gd")
const Kit = preload("res://scripts/city_kit.gd")
const BEAM := "#6b4f3d"
const WOOD := "#a28461"
const STONE := "#978c7c"
const PLANKS := "#8a6a4e"
const LIT_GLASS := "#f0b874"
const DARK_GLASS := "#7f8e99"
## Recul de cour admis derrière l’emprise d’une maison (appentis, couches, étendoir).
const YARD := 0.55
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
const KILNS := [Vector2(-13.54,9.56), Vector2(-11.41,9.82)]
const CRANE := Vector2(-18.95,14.96)
## Dessinateur : le kit des modèles (city_kit.gd) ou, à défaut, la scène de la cité.
var m
var gable := PrismMesh.new()
var frontages: Array = []
var district_rank := 1
var lot_number := 0
## Maisons posées : {"position": Vector2, "yaw": degrés, "size": Vector2, "trade": échoppe, "band": palier,
## "look": gabarit tiré pour l’adresse}.
var houses: Array[Dictionary] = []
## Repères de quartier posés : moulin, champs, fours, grue, porte des Hauts, jardinets.
var landmarks := {}
## Emprises déjà prises (chaussées, adresses jouables, maisons posées) : un gabarit qui déborderait
## retombe sur une variante plus sobre.
var _blocked: Array[Rect2] = []
## Maisons posées : [emprise avec cour, corps de logis]. Deux cours peuvent se toucher en angle de rue,
## jamais un corps de logis et l’emprise d’une voisine.
var _placed: Array = []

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

## Graine stable d’une adresse de décor (centre de la maison au vingtième d’unité).
static func address_seed(x: float, z: float) -> int:
	return hash(Vector2i(roundi(x * 20.0), roundi(z * 20.0)))

## Rectangle au sol d’une emprise tournée : demi-largeur, avant (côté rue) et arrière (côté cour).
static func envelope(position: Vector2, yaw: float, half_width: float, front: float, rear: float) -> Rect2:
	var turn := Transform2D(-deg_to_rad(yaw), position)
	var area := Rect2(turn * Vector2(-half_width, -rear), Vector2.ZERO)
	for corner: Vector2 in [Vector2(half_width, -rear), Vector2(-half_width, front), Vector2(half_width, front)]:
		area = area.expand(turn * corner)
	return area

## Toit à deux pans (prisme), faîtage, rives et deux rangs de tuiles par pan. Le faîtage suit Z.
func _roof(root: Node3D,p: Vector3,w: float,d: float,h: float,color: String) -> void:
	var previous := _hint(Kit.ARDOISE)
	var shell: MeshInstance3D = m._mesh(root,p+Vector3.UP*h*.5,gable,color,false)
	shell.scale = Vector3(w,h,d)
	var course := "#" + Color(color).darkened(0.22).to_html(false)
	m._box(root,p+Vector3.UP*(h+.016),Vector3(.095,.06,d+.04),course)
	var pitch := atan2(h, w*.5)
	for side: float in [-1,1]:
		var normal := Vector3(side*h, w*.5, 0).normalized()
		for f: float in [.34,.67]:
			var strip: MeshInstance3D = m._box(root,p+Vector3(side*w*.5*(1.0-f),h*f,0)+normal*.012,Vector3(.06,.026,d+.01),course)
			strip.rotation.z = -side*pitch
	_hint(previous)
	for side: float in [-1,1]:
		m._box(root,p+Vector3(side*w*.495,0,0),Vector3(.07,.09,d+.04),BEAM)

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

func _awning(root: Node3D,w: float,y: float,z: float,color: String) -> void:
	for i in 5:
		var x := (i-2)*w/5.
		var cloth: String = color if i%2==0 else "#bab29c"
		var panel: MeshInstance3D = m._box(root,Vector3(x,y,z),Vector3(w/5.+.008,.052,.60),cloth)
		panel.rotation.x=.22
		m._box(root,Vector3(x,y-.09,z+.28),Vector3(w/5.+.006,.17,.045),cloth)
	for side: float in [-1,1]:
		m._box(root,Vector3(side*w*.48,y*.49,z+.24),Vector3(.042,y*.96,.05),BEAM)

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

func _fits(x: float, z: float, yaw: float, extent: Vector2) -> bool:
	var area := envelope(Vector2(x, z), yaw, extent.x, extent.y, extent.y + YARD).grow(-.05)
	for blocked in _blocked:
		if area.intersects(blocked):
			return false
	var body := envelope(Vector2(x, z), yaw, extent.x, extent.y, extent.y).grow(-.05)
	for other: Array in _placed:
		if area.intersects((other[1] as Rect2).grow(.02)) or body.intersects((other[0] as Rect2).grow(.02)):
			return false
	return true

## Le gabarit tiré s’il tient dans l’emprise ; sinon sans annexes, puis une variante compacte.
func _settle(x: float, z: float, yaw: float, look: Dictionary) -> Dictionary:
	if _fits(x, z, yaw, _extent(look)):
		return look
	var plain := look.duplicate()
	plain["lean"] = 0.0
	plain["garden"] = "none"
	if _fits(x, z, yaw, _extent(plain)):
		return plain
	plain["shift"] = 0.0
	plain["setback"] = 0.0
	plain["tilt"] = 0.0
	plain["long"] = false
	plain["dormer"] = false
	plain["w"] = 1.30
	plain["d"] = 1.28
	plain["rise"] = .65
	return plain

func _house(root: Node3D,x: float,z: float,yaw: float,variant: int,trade:=false) -> void:
	var threshold := 0 if trade else _next_lot_band()
	var rng := RandomNumberGenerator.new()
	rng.seed = address_seed(x, z)
	var drawn := _draw_look(rng, trade)
	if district_rank == 5 and z > Layout.BRIDGE.z and not trade and drawn["garden"] == "rear":
		# La cour des Hauts garde son étendoir ou ses couches : le potager passe sur le côté.
		drawn["garden"] = "side"
	var look := _settle(x, z, yaw, drawn)
	var extent := _extent(look)
	_placed.append([envelope(Vector2(x, z), yaw, extent.x, extent.y, extent.y + YARD),
		envelope(Vector2(x, z), yaw, extent.x, extent.y, extent.y)])
	var local := _at(root,x,z,yaw)
	houses.append({"position": Vector2(x,z), "yaw": yaw, "size": Vector2(extent.x*2.0, extent.y*2.0), "trade": trade,
		"band": threshold, "district": district_rank, "look": look})
	var body := _at(local, look["shift"], -look["setback"], look["tilt"])
	var w: float = look["w"]
	var d: float = look["d"]
	var h: float = look["h"]
	var wall: String = look["plaster"]
	var roof: String = look["roof"]
	var shutters: String = look["shutters"]
	var lit_bits: int = look["lit"]
	var lit := func(slot: int) -> bool: return (lit_bits >> slot) % 3 == 0
	var front := d*.5+.013
	# Socle, murs, sablière ; bandeau d’étage et colombages pour les maisons hautes.
	m._box(body,Vector3.UP*.11,Vector3(w+.10,.22,d+.10),STONE)
	m._box(body,Vector3.UP*(h*.5+.12),Vector3(w,h,d),wall)
	m._box(body,Vector3(0,h+.075,0),Vector3(w+.08,.09,d+.079),BEAM)
	var upper: float = h*.52+.10
	if look["storeys"] == 2:
		m._box(body,Vector3(0,upper,0),Vector3(w+.07,.08,d+.05),BEAM)
	for side: float in [-1,1]:
		if look["timber"]:
			m._box(body,Vector3(side*(w*.5-.035),h*.51+.1,front),Vector3(.075,h,.07),BEAM)
		else:
			for j in 3:
				m._box(body,Vector3(side*(w*.5-.05),.30+j*.24,front+.004),Vector3(.12 if j%2==0 else .17,.10,.05),"#cfc3ad")
	if look["timber"] and look["storeys"] == 2:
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
		_window(body,ground[i],h*.30+.28 if look["storeys"] == 2 else h*.56,front,shutters,lit.call(i),look["boxes"])
	if look["storeys"] == 2:
		var tops: Array[float] = []
		tops.assign([-.33,0.0,.33] if look["long"] else [-.24,.24])
		for i in tops.size():
			_window(body,tops[i]*w,upper+.36,front,shutters,lit.call(i+3),look["boxes"] and i != 1)
	# Toiture : pignon sur rue (faîtage perpendiculaire) ou long pan (faîtage parallèle à la rue).
	var rise: float = look["rise"]
	var eave := h+.16
	if look["long"]:
		var pivot := _at(body,0,0,90)
		_roof(pivot,Vector3(0,eave,0),d+.25,w+.23,rise,roof)
		var gable_h := rise*(d-.14)/(d+.25)
		for end: float in [-1,1]:
			_gable_end(pivot,Vector3(0,eave+gable_h*.5,end*(w*.5+.004)),d-.14,gable_h,wall)
			var flank := _at(body,end*(w*.5+.017),0,end*90)
			_window(flank,0,h*.56 if look["storeys"] == 1 else upper+.36,0,shutters,lit.call(6+int(end > 0)))
		if look["dormer"]:
			var dormer := _at(body,-look["door_side"]*w*.22,(d+.25)*.5*.52-.06,0)
			dormer.position.y = eave+rise*.40
			m._box(dormer,Vector3.UP*.12,Vector3(.38,.28,.34),wall)
			_roof(dormer,Vector3.UP*.27,.50,.44,.20,roof)
			m._box(dormer,Vector3(0,.13,.176),Vector3(.18,.17,.02),LIT_GLASS if lit.call(8) else DARK_GLASS,lit.call(8))
	else:
		_roof(body,Vector3(0,eave,0),w+.23,d+.25,rise,roof)
		var gable_h := rise*(w-.14)/(w+.23)
		for end: float in [-1,1]:
			_gable_end(body,Vector3(0,eave+gable_h*.5,end*(d*.5+.004)),w-.14,gable_h,wall)
		if gable_h > .34:
			m._box(body,Vector3(0,eave+gable_h*.32,front+.012),Vector3(.15,.17,.03),BEAM)
			m._box(body,Vector3(0,eave+gable_h*.32,front+.03),Vector3(.10,.12,.02),LIT_GLASS if lit.call(6) else DARK_GLASS,lit.call(6))
		var flank := _at(body,w*.5+.017,0,90)
		_window(flank,0,h*.56 if look["storeys"] == 1 else upper+.36,0,shutters,lit.call(7))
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
	_window(rear,.21*w,h*.56 if look["storeys"] == 1 else h*.30+.28,0,shutters,lit.call(9))
	if look["storeys"] == 2:
		_window(rear,-.22*w,upper+.36,0,shutters,lit.call(10))
	m._box(rear,Vector3(-.24*w,.40,.01),Vector3(.30,.58,.05),look["door"])
	m._box(rear,Vector3(0,.27,.005),Vector3(w+.035,.073,.065),BEAM)
	if look["lean"] != 0.0:
		_lean_to(body,look["lean"],w,d,roof)
	if look["garden"] == "side":
		_side_garden(local,look,w,d)
	elif look["garden"] == "rear":
		_rear_garden(local,look,w,d)
	if trade:
		_awning(body,w*.74,.91,front+.27,shutters)
		var arm := _at(body,-door_x*.2+w*.42*look["door_side"],front+.05,0)
		arm.position.y = .98
		m._box(arm,Vector3(0,0,.12),Vector3(.04,.04,.26),"#505461")
		m._box(arm,Vector3(0,-.12,.22),Vector3(.03,.20,.18),shutters)
	elif district_rank==5 and z>Layout.BRIDGE.z:
		_garden(body,rear,front,w,variant,shutters,Vector2(x,z))
	_door_path(body,local.transform*body.transform,door_x,front)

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

# Les dalles partent de la marche réelle et rejoignent la première chaussée devant la porte.
func _door_path(house: Node3D, pose: Transform3D, door_x: float, front: float) -> void:
	var start := pose*Vector3(door_x,0,front+.27)
	var axis := pose.basis*Vector3.BACK
	var along_x := absf(axis.x)>.5
	var cross := start.z if along_x else start.x
	var origin := start.x if along_x else start.z
	var direction := signf(axis.x if along_x else axis.z)
	var distance := INF
	for road: Array in frontages:
		var r: Rect2=road[0]
		var lo := r.position.y if along_x else r.position.x
		var hi := r.end.y if along_x else r.end.x
		if cross<lo or cross>hi: continue
		var a := ((r.position.x if along_x else r.position.y)-origin)*direction
		var b := ((r.end.x if along_x else r.end.y)-origin)*direction
		if maxf(a,b)<0: continue
		distance=minf(distance,maxf(0,minf(a,b)))
	if distance>.015 and distance<4.2:
		m._box(house,Vector3(door_x,.054,front+.27+distance*.5),Vector3(.51,.084,distance+.04),"#b9ad97")

func _row(root: Node3D, x: float,z: float,dx: float,dz: float,n: int,yaw: float,seed_value: int,trade:=false) -> void:
	for i in n:
		_house(root,x+i*dx,z+i*dz,yaw,seed_value+i,trade)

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

func _market(root: Node3D) -> void:
	_stall(root,11.02,3.55,87,"#a69080","#b0916e")
	_stall(root,11.06,6.83,91,"#879496","#8d9b7c")
	_stall(root,16.85,3.59,-90,"#939b83","#b19676")
	_stall(root,16.84,6.99,-88,"#ab9b80","#a89398")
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
	for p: Vector2 in [Vector2(10.98,.37),Vector2(17.39,.37)]:
		_house(root,p.x,p.y,0,int(p.x),true)
	_house(root,19.43,2.25,-90,4,true)
	_house(root,19.55,8.94,180,7,true)
	_house(root,16.77,9.87,180,4,true)
	_row(root,5.09,3.57,2.64,0,2,0,1,true)
	_row(root,5.09,7.19,2.64,0,2,180,4)
	_house(root,-7.77,3.48,0,2)
	_house(root,-9.42,7.15,180,5)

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
	_row(root,-19.7,3.47,2.70,0,3,0,3)
	_house(root,-12.1,7.32,180,0,true)
	_house(root,-19.55,7.32,180,1,true)
	m._box(root,Vector3(-12.97,.003,9.90),Vector3(4.66,.102,2.77),"#a38c75")
	m._box(root,Vector3(-18.91,.003,15.10),Vector3(4.39,.102,2.42),"#ad9577")
	m._box(root,Vector3(-14.11,.003,17.04),Vector3(2.07,.102,4.43),"#9c8b73")
	for i in 3:
		m._box(root,Vector3(-12.6+i*.32,.15,10.96),Vector3(.27,.20,.29),"#bb8d71")
		m._cylinder(root,Vector3(-11.78+i*.23,.17,8.91),.11,.14,.27,"#bc9576",7)
	_kiln(root,KILNS[0].x,KILNS[0].y)
	_kiln(root,KILNS[1].x,KILNS[1].y)
	_crane(root,CRANE.x,CRANE.y)
	_rack(root,-14.05,15.95,90)
	_rack(root,-14.02,18.55,90)
	_rack(root,-20.4,10.32,8)
	_house(root,-23.99,9.31,90,3)
	_house(root,-17.91,16.45,90,6)
	_house(root,-14.08,7.18,-90,8)
	_row(root,-10.51,14.93,2.8,0,3,180,6)
	_row(root,-8.25,11.10,2.74,0,3,0,0)
	_row(root,2.92,11.18,2.68,0,3,0,4)
	_row(root,2.65,14.94,2.72,0,4,180,2)
	_house(root,12.12,11.37,90,5,true)
	_house(root,16.57,12.12,-90,7,true)
	var wharf := _at(root,-22.0,21.92,0)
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
			var tree := _at(root,x+i*1.52,z+j*1.57,0)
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
	_berry_hedge(root,-17.99,-32.40)
	_orchard(root,-19.05,-33.93,2,1)
	_orchard(root,-4.25,-33.9,4,2)
	_orchard(root,-11.84,-14.5,3,2)
	_fence(root,-17.43,-25.90,4.51)
	_fence(root,-11.1,-25.9,3.98)
	_fence(root,-7.42,-20.3,5.45,90)
	_fence(root,-19.64,-18.6,4.75,90)
	_house(root,-8.13,-23.25,180,4)
	_house(root,-8.09,-11.84,90,7)
	_house(root,-13.21,-33.95,0,6)
	_house(root,-15.24,-33.97,0,8)
	_hay(root,-17.31,-23.62)
	_hay(root,-10.80,-31.85)
	_house(root,-4.14,-11.53,-90,3)
	_row(root,-2.49,-14.06,2.74,0,6,180,4)
	_row(root,-2.72,-17.92,2.65,0,4,0,1)
	_row(root,-2.75,-9.79,2.74,0,6,0,5)
	_row(root,4.60,-6.14,2.96,0,3,180,2)
	_row(root,17.42,-14.42,0,2.80,5,-90,5)
	_row(root,13.50,-5.07,0,2.78,2,90,3,true)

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
	for i in range(4,-1,-1):
		_house(root,-12.68+i*2.63,33.12,0,4+i)
	_row(root,-5.90,36.98,2.68,0,5,180,2)
	_row(root,2.63,33.16,2.64,0,3,0,0)
	_row(root,8.05,36.94,2.72,0,4,180,6)
	_house(root,14.01,33.13,0,2)
	_house(root,16.91,33.14,0,6)
	_house(root,-12.06,36.94,180,7)
	_row(root,4.0,18.16,2.90,0,6,0,3)
	_row(root,3.62,21.94,3.1,0,5,180,2,true)
	_row(root,-11.30,21.97,2.80,0,4,180,6)
	_row(root,21.68,9.85,0,2.70,4,90,8)
	_row(root,25.77,10.03,0,2.61,4,-90,5)
	_fence(root,17.41,31.65,4.1)
	_orchard(root,13.72,30.77,3,1)

## Pose le décor des quartiers ouverts jusqu’au rang donné, le long des tronçons fournis.
func populate(root: Node3D, rank: int, roads: Array) -> void:
	frontages = roads
	houses.clear()
	_placed.clear()
	_blocked.assign(Layout.street_rects(Layout.STREETS.keys()))
	for id: String in Layout.SITES:
		_blocked.append(Layout.footprint(id))
	landmarks.clear()
	for ring in range(2,mini(rank,5)+1):
		district_rank = ring
		lot_number = 0
		match ring:
			2: _market(root)
			3: _workshops(root)
			4: _farms(root)
			5: _heights(root)
