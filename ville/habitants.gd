extends Node3D
## Circulation déterministe. sample() reçoit le temps absolu de la visite en secondes.
const Plan = preload("res://ville/plan.gd")
const Model = preload("res://ville/atelier_modele.gd")
const Batch = preload("res://ville/assemblage.gd")
const CROSSING := Vector2(0, 5.29)
# Depuis la première traverse, axes des rues qui desservent chaque porte.
# Les deux détours sur les places contournent la fontaine et la halle.
const APPROACHES := {
	"academie": [Vector2(0, 1.65), Vector2(.94, .74), Vector2(.94, -.48), Vector2(.32, -1.32), Vector2(.23, -1.61)],
	"futaie": [], "serre": [], "atelier": [], "clos": [], "rives": [],
	"porte": [Vector2(12.38, 5.29), Vector2(12.38, 3.15), Vector2(14, 3.15)],
	"belvedere": [Vector2(12.38, 5.29), Vector2(13.13, 6.46), Vector2(15.15, 6.46), Vector2(16.0, 5.29)],
	"remparts": [Vector2(-16, 5.29)],
	"estacade": [Vector2(-16, 5.29), Vector2(-16, 20)],
	"halles": [Vector2(12.38, 5.29), Vector2(12.38, 7.7)],
	"bosquet": [Vector2(-6, 5.29), Vector2(-6, -25)],
	"coteau": [Vector2(-6, 5.29), Vector2(-6, -16)],
	"hauts": [Vector2(0, 35)], "tours": [Vector2(0, 35)]
}
const PARTNERS := {
	"rives":"futaie", "porte":"atelier", "belvedere":"porte", "estacade":"remparts",
	"halles":"porte", "remparts":"rives", "bosquet":"rives", "coteau":"bosquet",
	"hauts":"tours", "tours":"clos", "serre":"academie", "clos":"atelier"
}
const CLOTH := ["#657da4", "#974f61", "#517f77", "#b57342"]
const SKIN := ["#eac095", "#aa7558", "#dbab86", "#956349"]
const HAIR := ["#59434b", "#5a4039", "#8d604b", "#493b3b"]
const WHEEL_RADIUS := .153

class Route extends RefCounted:
	var path := Curve2D.new()
	var length := 0.0
	var center := Vector3.ZERO
	var extent := Vector3.ZERO
	var in_view := false

	func _init(points: PackedVector2Array) -> void:
		path.bake_interval = .12
		path.add_point(points[0])
		# Coins arrondis dans la largeur de la chaussée, à vitesse constante.
		for i in range(1, points.size() - 1):
			var before := points[i - 1] - points[i]
			var after := points[i + 1] - points[i]
			var radius := minf(.32, minf(before.length(), after.length()) * .4)
			var entry := points[i] + before.normalized() * radius
			var exit_point := points[i] + after.normalized() * radius
			path.add_point(entry, Vector2.ZERO, (points[i] - entry) * .67)
			path.add_point(exit_point, (points[i] - exit_point) * .67)
		path.add_point(points[-1])
		length = path.get_baked_length()
		var bounds := Rect2(points[0], Vector2.ZERO)
		for p in points: bounds = bounds.expand(p)
		center = Vector3(bounds.get_center().x, .36, bounds.get_center().y)
		extent = Vector3(bounds.size.x, 0, bounds.size.y) * .5 + Vector3(.9, .45, .9)

class Traveler extends RefCounted:
	var node := Node3D.new()
	var body: MeshInstance3D
	var wheels: MeshInstance3D
	var poses: Array
	var route: Route
	var speed := .52
	var phase := 0.0
	var lane := 0.0

var routes: Array[Route] = []
var travelers: Array[Traveler] = []
var costumes: Array = []
var cart_body: MeshInstance3D
var cart_wheels: MeshInstance3D
var last_camera := Transform3D()
var last_frame := Vector2.ZERO

func _branch(id: String) -> PackedVector2Array:
	var pts := PackedVector2Array([CROSSING])
	pts.append_array(PackedVector2Array(APPROACHES[id]))
	if id != "academie":
		var site: Array = Plan.SITES[id]
		var at: Vector2 = site[0]
		var facing := Vector2.DOWN.rotated(-deg_to_rad(float(site[2])))
		var corner := at + facing * 1.71
		if not pts[-1].is_equal_approx(corner): pts.append(corner)
		pts.append(at + facing * 1.12)
	return pts

func _connect(a: String, b: String) -> Route:
	var start := _branch(a)
	var end := _branch(b)
	var shared := 0
	while shared + 1 < mini(start.size(), end.size()) and start[shared + 1].is_equal_approx(end[shared + 1]):
		shared += 1
	var points := PackedVector2Array()
	for i in range(start.size() - 1, shared - 1, -1): points.append(start[i])
	for i in range(shared + 1, end.size()): points.append(end[i])
	# Deux branches peuvent rejoindre la même rue à des abscisses différentes.
	# Enlever alors l'aller-retour jusqu'à la croisée commune.
	var corner := 1
	while corner < points.size() - 1:
		var incoming := points[corner] - points[corner - 1]
		var outgoing := points[corner + 1] - points[corner]
		if absf(incoming.cross(outgoing)) < .0001:
			points.remove_at(corner)
			corner = maxi(1, corner - 1)
		else:
			corner += 1
	var route := Route.new(points)
	routes.append(route)
	return route

static func count_for_population(population: int) -> int:
	return mini(16, 1 + ceili(population * .25)) if population>0 else 0

func configure(rank: int, levels: Dictionary, population: int) -> void:
	for child in get_children(): child.free()
	travelers.clear()
	routes.clear()
	last_frame = Vector2.ZERO
	if population <= 0: return
	if costumes.is_empty(): _prepare_meshes()
	var open: Array[String] = ["academie"]
	for id: String in Plan.SITES:
		if int(Plan.SITES[id][1]) <= rank and int(levels.get(id, 0)) > 0: open.append(id)
	var local: Route
	if open.size() == 1:
		# Les premiers élèves font le tour de la cour de leur propre école.
		local = Route.new(PackedVector2Array([Vector2(-.27,-1.55), Vector2(-1.04,-.58),
			Vector2(-1.05,.72), Vector2(-.46,1.31), Vector2(.62,1.28), Vector2(1.05,.68)]))
		routes.append(local)
	elif open.has("futaie") and open.has("atelier"):
		local = _connect("futaie", "atelier")
	else:
		local = _connect("academie", open[1])
	var destinations: Array[Route] = []
	for id in open:
		if id == "academie": continue
		var partner: String = PARTNERS.get(id, "academie")
		if not open.has(partner): partner = "academie"
		destinations.append(_connect(partner, id))
	var count := count_for_population(population)
	var supply := open.size() > 1 and count >= 3
	for i in count:
		var actor := Traveler.new()
		actor.route = local
		if i >= 3 and not destinations.is_empty():
			var district := floori((i - 2.5) * destinations.size() / (count - 3))
			actor.route = destinations[district]
		actor.phase = fposmod(.31 + i * .394, 1.0)
		var margin := .18 if open.size() == 1 else .37
		actor.lane = -margin if i % 2 == 0 else margin
		actor.speed = .42 + .058 * (i % 5)
		if supply and i == 2:
			actor.node.name = "Charrette"
			actor.body = _copy_part(cart_body)
			actor.wheels = _copy_part(cart_wheels)
			actor.wheels.position.y = WHEEL_RADIUS
			actor.node.add_child(actor.wheels)
			actor.lane = .0
			actor.phase = .35
			actor.speed = .43
		else:
			var variant := i % CLOTH.size()
			actor.poses = costumes[variant]
			actor.body = _copy_part(actor.poses[0])
			actor.node.name = ("Eleve" if variant < 2 else "Habitant") + str(i)
			actor.node.scale = Vector3.ONE * ([.87, .92, 1.06, 1.0][variant] as float)
		actor.node.add_child(actor.body)
		actor.node.visible = false
		add_child(actor.node)
		travelers.append(actor)

func _copy_part(template: MeshInstance3D) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = template.mesh
	part.material_override = template.material_override
	part.add_to_group("mobile_city")
	return part

func sample(t: float, camera: Camera3D, width: float, active: bool) -> void:
	visible = active and width < 26.0
	if not visible or travelers.is_empty(): return
	var camera_pose := camera.global_transform
	var frame := Vector2(width, camera.size)
	if camera_pose != last_camera or frame != last_frame:
		last_camera = camera_pose
		last_frame = frame
		var horizontal := camera_pose.basis.x
		var vertical := camera_pose.basis.y
		for road in routes:
			var delta := road.center - camera_pose.origin
			road.in_view = absf(delta.dot(horizontal)) <= width * .5 + road.extent.dot(horizontal.abs()) and absf(delta.dot(vertical)) <= frame.y * .5 + road.extent.dot(vertical.abs())
	for actor in travelers:
		if not actor.route.in_view:
			actor.node.visible = false
			continue
		_place(actor, t, camera_pose, frame)

func _place(actor: Traveler, t: float, camera_pose: Transform3D, frame: Vector2) -> void:
	var road := actor.route
	var duration := road.length / actor.speed
	var dwell := .85
	var half := duration + dwell
	var phase := fposmod(t + actor.phase * 2.0 * half, 2.0 * half)
	var returning := phase >= half
	var elapsed := fmod(phase, half)
	var distance := minf(elapsed * actor.speed, road.length)
	if returning: distance = road.length - distance
	var p := road.path.sample_baked(distance)
	var offset := Vector3(p.x, .37, p.y) - camera_pose.origin
	actor.node.visible = absf(offset.dot(camera_pose.basis.x)) < frame.x * .5 + .83 and absf(offset.dot(camera_pose.basis.y)) < frame.y * .5 + .83
	if not actor.node.visible: return
	var direction := (road.path.sample_baked(minf(road.length, distance + .06)) - road.path.sample_baked(maxf(0, distance - .06))).normalized()
	p += Vector2(-direction.y, direction.x) * actor.lane
	var ground := .056 + .093 * (1.0 - smoothstep(1.55, 1.82, p.distance_to(Vector2(0, .1))))
	actor.node.position = Vector3(p.x, ground, p.y)
	var turn := smoothstep(duration, duration + dwell, elapsed)
	actor.node.rotation.y = atan2(direction.x, direction.y) + (PI if returning else 0.0) + turn * PI
	if actor.wheels:
		actor.wheels.rotation.x = minf(elapsed, duration) * actor.speed / WHEEL_RADIUS + (road.length / WHEEL_RADIUS if returning else 0.0)
	else:
		var stride := minf(elapsed, duration) * actor.speed / .39
		var beat := floori(stride * 4.0) % 4
		var pose: MeshInstance3D = actor.poses[[1, 0, 2, 0][beat] if elapsed < duration else 0]
		actor.body.mesh = pose.mesh
		actor.body.position.y = absf(sin(stride * TAU)) * .016 if elapsed < duration else 0.0

func _prepare_meshes() -> void:
	var model := Model.new()
	var batch := Batch.new()
	for i in CLOTH.size():
		var poses := []
		for step: float in [0.0, .056, -.056]:
			var body := Node3D.new()
			_person(model, body, i, step)
			poses.append(_bake(batch, body))
		costumes.append(poses)
	var wagon := Node3D.new()
	var driver := Node3D.new()
	driver.position = Vector3(0, 0, .53)
	wagon.add_child(driver)
	_person(model, driver, 3, .035)
	model._box(wagon, Vector3(0,.204,-.09), Vector3(.40,.078,.60), "#765340")
	for side: float in [-1, 1]:
		model._box(wagon, Vector3(side*.203,.266,-.09), Vector3(.035,.12,.62), "#ad8059")
		model._box(wagon, Vector3(side*.19,.22,.33), Vector3(.033,.035,.61), "#795b42").rotation.x = -.16
	for end_z: float in [-.38,.20]:
		model._box(wagon, Vector3(0,.266,end_z), Vector3(.41,.14,.035), "#b48861")
	for x: float in [-.103,.103]:
		model._box(wagon, Vector3(x,.324,-.11),Vector3(.173,.15,.43),"#bf945c")
		for z: float in [-.23,.03]:
			model._box(wagon, Vector3(x,.402,z), Vector3(.178,.012,.033), "#756247")
	cart_body = _bake(batch, wagon)
	var axle := Node3D.new()
	for side: float in [-1, 1]:
		var x := side * .235
		model._cylinder(axle, Vector3(x,0,0),WHEEL_RADIUS,WHEEL_RADIUS,.041,"#524845",12).rotation.z = PI*.5
		model._cylinder(axle, Vector3(x+side*.022,0,0),.127,.127,.013,"#845c43",12).rotation.z = PI*.5
		for angle: float in [0, PI/3, 2*PI/3]:
			model._box(axle, Vector3(x+side*.035,0,0),Vector3(.012,.245,.023),"#d0a578").rotation.x = angle
		model._cylinder(axle, Vector3(x+side*.042,0,0),.033,.033,.022,"#d4b481",8).rotation.z=PI*.5
	cart_wheels = _bake(batch, axle)
	model.free()

func _bake(batch: Batch, root: Node3D) -> MeshInstance3D:
	batch.combine(root)
	var instance := root.get_child(0) as MeshInstance3D
	root.remove_child(instance)
	root.free()
	return instance

func _person(m: Model, root: Node3D, i: int, step: float) -> void:
	var coat: String = CLOTH[i]
	var skin: String = SKIN[i]
	var hair: String = HAIR[i]
	for side: float in [-1, 1]:
		var forward := side * step
		m._box(root,Vector3(side*.044,.09,forward*.55),Vector3(.062,.15,.067),"#4c4652").rotation.x = -forward*5.5
		m._box(root,Vector3(side*.045,.032,forward+.014),Vector3(.068,.056,.104),"#514036")
	var tunic := m._cylinder(root,Vector3.UP*.243,.086,.131,.208,coat,7)
	tunic.scale.z = .87
	m._cylinder(root,Vector3.UP*.321,.078,.117,.077,coat,7)
	m._solid(root,Vector3(0,.413,.009),Vector3(.162,.185,.157),skin,7)
	m._solid(root,Vector3(0,.457,-.006),Vector3(.17,.115,.163),hair,7)
	for side: float in [-1, 1]:
		var reach := -side*step
		m._box(root,Vector3(side*.098,.263,reach*.48),Vector3(.06,.145,.066),coat).rotation.x = -reach*4.6
		m._solid(root,Vector3(side*.098,.195,reach),Vector3(.059,.073,.059),skin,6)
	if i < 2:
		# Pèlerine, chapeau d'école, ruban d'or et livre sous le bras.
		m._cylinder(root,Vector3.UP*.326,.068,.142,.077,coat,7)
		m._cylinder(root,Vector3.UP*.478,.122,.13,.024,coat,8)
		m._cylinder(root,Vector3(.012,.531,0),.009,.095,.135,coat,7).rotation.z=-.16
		m._cylinder(root,Vector3.UP*.487,.092,.098,.022,"#e7bb78",7)
		m._box(root,Vector3(-.106,.227,.029),Vector3(.052,.109,.106),"#b48a5c").rotation.x=-.16
	elif i == 2:
		m._cylinder(root,Vector3.UP*.294,.094,.1,.032,"#c0a472",7)
		m._box(root,Vector3(0,.245,.095),Vector3(.113,.173,.027),"#e2c29b")
		m._solid(root,Vector3(0,.464,-.075),Vector3(.107,.087,.088),hair,7)
	else:
		m._cylinder(root,Vector3.UP*.477,.124,.139,.028,"#cfab73",8)
		m._cylinder(root,Vector3.UP*.505,.071,.091,.058,"#c79a65",8)
		m._box(root,Vector3(.027,.261,.093),Vector3(.032,.176,.025),"#725441").rotation.z=-.44

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for poses: Array in costumes:
			for part: MeshInstance3D in poses: part.free()
		if is_instance_valid(cart_body): cart_body.free()
		if is_instance_valid(cart_wheels): cart_wheels.free()
