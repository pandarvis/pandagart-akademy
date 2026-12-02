extends Node3D
## Ville v2 · lot 5 — habitants de la cité, portés de ville/habitants.gd.
## Les passants représentent la population (World.population) : leur nombre suit la population, les
## ouvriers vont aux ateliers où World.worker_assignments() les affecte, quelques élèves font le tour
## du parvis et une charrette relie la scierie (ou la futaie), les fours des Forges et le marché (ou le
## comptoir). Tous marchent sur les chaussées ouvertes : un graphe tiré des axes des rues et des places
## de city_layout.gd, parcouru par A*. Chacun garde sa droite (sens de marche), change de voie en
## chemin et s’arrête à la porte avant de repartir.
## Aucune horloge interne : sample() reçoit le temps d’ambiance de la scène. Un passant hors champ n’est
## ni placé ni dessiné ; la couche entière se cache au repos et sur le plan.

const Layout = preload("res://scripts/city_layout.gd")
const Kit = preload("res://scripts/city_kit.gd")

## Au-delà de cette largeur visible (plan général), la rue se met au repos.
const STREET_WIDTH := 26.0
const MAX_WALKERS := 30
## Distance de raccord entre deux rues qui se touchent, et rayon d’accroche des extrémités.
const LINK := 0.62
const END_LINK := 2.2
## Une place se parcourt sur un anneau intérieur, en retrait de son contour.
const SQUARE_RING := 0.68
const SQUARE_HALF := 0.7
const CLOTH := ["#657da4", "#974f61", "#517f77", "#b57342"]
const SKIN := ["#eac095", "#aa7558", "#dbab86", "#956349"]
const HAIR := ["#59434b", "#5a4039", "#8d604b", "#493b3b"]
const WHEEL_RADIUS := 0.153
## Fours des Forges (city_quarters.gd KILNS) : étape de la charrette.
const KILNS := Vector2(-12.35, 9.7)
## Tour des élèves autour de la fontaine du parvis (rayon du pavé de la cour : 1,72).
const PUPIL_RING := 1.24
const COURT_RADIUS := 1.74
const DWELL := 0.85

class Route extends RefCounted:
	var points := PackedVector2Array()
	var arcs := PackedFloat32Array()
	var half := PackedFloat32Array()
	var length := 0.0
	var loop := false
	var center := Vector3.ZERO
	var extent := Vector3.ZERO
	var in_view := false

	func _init(line: PackedVector2Array, widths: PackedFloat32Array, closed := false) -> void:
		points = line
		half = widths
		loop = closed
		if loop:
			points.append(points[0])
			half.append(half[0])
		arcs.append(0.0)
		for i in range(1, points.size()):
			arcs.append(arcs[i - 1] + points[i - 1].distance_to(points[i]))
		length = arcs[arcs.size() - 1]
		var bounds := Rect2(points[0], Vector2.ZERO)
		for p in points:
			bounds = bounds.expand(p)
		center = Vector3(bounds.get_center().x, 0.3, bounds.get_center().y)
		extent = Vector3(bounds.size.x, 0, bounds.size.y) * 0.5 + Vector3(0.9, 0.5, 0.9)

	## [point, direction unitaire, demi-largeur de chaussée] à l’abscisse s.
	func at(s: float) -> Array:
		s = clampf(s, 0.0, length)
		var low := 0
		var high := arcs.size() - 1
		while high - low > 1:
			var mid := (low + high) >> 1
			if arcs[mid] <= s:
				low = mid
			else:
				high = mid
		var span := maxf(arcs[high] - arcs[low], 0.0001)
		var k := (s - arcs[low]) / span
		var along := (points[high] - points[low]).normalized()
		return [points[low].lerp(points[high], k), along, lerpf(half[low], half[high], k)]

class Walker extends RefCounted:
	var node := Node3D.new()
	var body: MeshInstance3D
	var wheels: MeshInstance3D
	var poses: Array = []
	var route: Route
	var speed := 0.5
	var phase := 0.0
	var lane := 0.5
	var kind := "habitant"
	var site := ""

var routes: Array[Route] = []
var walkers: Array[Walker] = []
var population := 0
## Passants qui vont travailler, par site affecté.
var destinations := {}
## Mises à jour (placements) depuis la création : les tests vérifient qu’il n’y en a pas au repos.
var updates := 0
var visible_walkers := 0
var _last_view := Transform3D()
var _last_frame := Vector2.ZERO
var _last_tick := -2
var _graph: AStar2D
var _nodes := PackedVector2Array()
var _halves := PackedFloat32Array()
var _graph_key := ""
var _costumes: Array = []
var _cart_body: Mesh
var _cart_wheels: Mesh


## Nombre de passants pour une population : croît avec elle, plafonné pour l’iPhone.
static func count_for_population(people: int) -> int:
	if people <= 0:
		return 0
	return mini(MAX_WALKERS, 3 + ceili(sqrt(float(people)) * 1.9))


## Façades de maisons les plus proches d’un point : on loge près de son atelier, on flâne près du centre.
static func _near(homes: Array, at: Vector2, rank: int) -> Vector2:
	if homes.is_empty():
		return at
	var sorted := homes.duplicate()
	sorted.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(at) < b.distance_squared_to(at))
	return sorted[rank % mini(sorted.size(), 9)]


## streets : rues et places ouvertes. sites : {id: {"door": [seuil, axe], "producing": bool, "building"}}
## des sites bâtis et desservis. workers : affectations par site. homes : façades des maisons (Vector2).
## pupils : élèves à poser sur le parvis. cart : [départ, arrivée] de la charrette (Vector2), ou vide.
func configure(streets: Array, sites: Dictionary, workers: Dictionary, people: int, homes: Array,
		pupils: int, cart: Array) -> void:
	for child in get_children():
		child.free()
	walkers.clear()
	routes.clear()
	destinations.clear()
	population = people
	_last_tick = -2
	_last_frame = Vector2.ZERO
	var count := count_for_population(people)
	if count == 0:
		return
	if _costumes.is_empty():
		_prepare_meshes()
	_build_graph(streets)
	# Élèves du parvis : un tour de la cour de l’Académie, autour de la fontaine.
	var ring := PackedVector2Array()
	var ring_half := PackedFloat32Array()
	for i in 14:
		var a := TAU * i / 14.0
		ring.append(Vector2(Layout.PLAZA.x, Layout.PLAZA.z) + Vector2(sin(a) * PUPIL_RING * 1.08, cos(a) * PUPIL_RING))
		ring_half.append(0.32)
	var court := Route.new(ring, ring_half, true)
	routes.append(court)
	var used := 0
	for i in mini(pupils, mini(3, count)):
		var pupil := _walker(i % 2, "Eleve%d" % i)
		pupil.kind = "eleve"
		pupil.route = court
		pupil.phase = fposmod(0.17 + i * 0.37, 1.0)
		pupil.speed = 0.34 + 0.04 * i
		pupil.lane = 0.5
		used += 1
	# Charrette : scierie → fours → marché, puis retour.
	if cart.size() >= 2 and count - used >= 2:
		var path := _path_through(cart)
		if path != null:
			var wagon := Walker.new()
			wagon.kind = "charrette"
			wagon.node.name = "Charrette"
			wagon.body = _part(_cart_body)
			wagon.wheels = _part(_cart_wheels)
			wagon.wheels.position.y = WHEEL_RADIUS
			wagon.node.add_child(wagon.wheels)
			wagon.node.add_child(wagon.body)
			wagon.route = path
			wagon.speed = 0.62
			wagon.phase = 0.12
			wagon.lane = 0.42
			_install(wagon)
			used += 1
	# Ouvriers : chaque site affecté reçoit des passants à proportion de ses ouvriers.
	var working: Array[String] = []
	var total := 0
	for id: String in workers:
		if sites.has(id) and int(workers[id]) > 0 and bool(sites[id].get("producing", true)):
			working.append(id)
			total += int(workers[id])
	working.sort()
	var remaining := count - used
	var commuters := mini(remaining, total) if total > 0 else 0
	if commuters > 0:
		commuters = maxi(commuters, mini(remaining, working.size()))
	var shares := _shares(working, workers, commuters)
	var index := 0
	for id in working:
		for k in int(shares[id]):
			var door: Array = sites[id]["door"]
			var threshold: Vector3 = door[0]
			var home := _near(homes, Vector2(threshold.x, threshold.z), k * 2 + 1) if not homes.is_empty() else Vector2(0, 2.4)
			var path := _path_to(home, door)
			if path == null:
				continue
			var worker := _walker(2 + index % 2, "Ouvrier_%s_%d" % [id, k])
			worker.kind = "ouvrier"
			worker.site = id
			worker.route = path
			worker.phase = fposmod(0.29 + index * 0.394, 1.0)
			worker.speed = 0.44 + 0.05 * (index % 5)
			worker.lane = 0.35 + 0.12 * (index % 3)
			destinations[id] = int(destinations.get(id, 0)) + 1
			index += 1
			used += 1
	# Habitants qui flânent : du parvis vers une maison du quartier, puis retour.
	var stroll := 0
	while used < count:
		var home := _near(homes, Vector2(0, 4.5), stroll * 2) if not homes.is_empty() else Vector2(0, 5.29)
		var path := _path_between(Vector2(0, 2.6), home)
		if path == null:
			break
		var resident := _walker(stroll % CLOTH.size(), "Habitant%d" % stroll)
		resident.route = path
		resident.phase = fposmod(0.61 + stroll * 0.271, 1.0)
		resident.speed = 0.40 + 0.04 * (stroll % 4)
		resident.lane = 0.3 + 0.15 * (stroll % 3)
		stroll += 1
		used += 1


static func _shares(ids: Array[String], workers: Dictionary, count: int) -> Dictionary:
	var shares := {}
	var total := 0
	for id in ids:
		total += int(workers[id])
		shares[id] = 0
	if count <= 0 or total == 0:
		return shares
	# Un passant par site affecté d’abord, puis au plus fort reste.
	var left := count
	for id in ids:
		if left > 0:
			shares[id] = 1
			left -= 1
	while left > 0:
		var best := ids[0]
		var gap := -INF
		for id in ids:
			var wanted := float(workers[id]) * count / total - int(shares[id])
			if wanted > gap:
				gap = wanted
				best = id
		shares[best] = int(shares[best]) + 1
		left -= 1
	return shares


func _walker(costume: int, label: String) -> Walker:
	var actor := Walker.new()
	actor.poses = _costumes[costume % _costumes.size()]
	actor.body = _part(actor.poses[0])
	actor.node.name = label
	actor.node.scale = Vector3.ONE * ([0.87, 0.92, 1.06, 1.0][costume % 4] as float)
	actor.node.add_child(actor.body)
	_install(actor)
	return actor


func _install(actor: Walker) -> void:
	actor.node.visible = false
	add_child(actor.node)
	walkers.append(actor)


func _part(mesh: Mesh) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part


## Passants par rôle (tests et recette).
func count_of(kind: String) -> int:
	var total := 0
	for actor in walkers:
		if actor.kind == kind:
			total += 1
	return total


func walker_named(label: String) -> Node3D:
	for actor in walkers:
		if actor.node.name == label:
			return actor.node
	return null


## Itinéraire suivi par un passant (tests : il reste sur la chaussée et finit au seuil).
func route_of(label: String) -> Route:
	for actor in walkers:
		if actor.node.name == label:
			return actor.route
	return null


# --- Réseau de marche -------------------------------------------------------------------------------

func _build_graph(streets: Array) -> void:
	var names: Array = streets.duplicate()
	names.sort()
	var key := ",".join(names)
	if key == _graph_key and _graph != null:
		return
	_graph_key = key
	_graph = AStar2D.new()
	_nodes = PackedVector2Array()
	_halves = PackedFloat32Array()
	var owner := PackedInt32Array()
	var ends: Array[int] = []
	var rings := {}
	for s in names.size():
		var name: String = names[s]
		var line := Layout.centerline(name)
		var square := Layout.is_square(name)
		var first := _nodes.size()
		if square:
			var middle := Layout.polygon_bounds(line).get_center()
			var ring := PackedVector2Array()
			for i in range(0, line.size(), 2):
				ring.append(middle.lerp(line[i], SQUARE_RING))
			for p in ring:
				_add_node(p, SQUARE_HALF, s, owner)
			for i in ring.size():
				_graph.connect_points(first + i, first + (i + 1) % ring.size())
			rings[s] = [first, ring.size(), line]
		else:
			var half := Layout.street_width(name) * 0.5
			for p in line:
				_add_node(p, half, s, owner)
			for i in range(1, line.size()):
				_graph.connect_points(first + i - 1, first + i)
			ends.append(first)
			ends.append(first + line.size() - 1)
	# Raccords : points voisins de deux rues, extrémités vers la rue la plus proche, rues dans les places.
	var cells := {}
	for i in _nodes.size():
		var cell := Vector2i((_nodes[i] / LINK).floor())
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(i)
	for i in _nodes.size():
		var cell := Vector2i((_nodes[i] / LINK).floor())
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for j: int in cells.get(cell + Vector2i(dx, dy), []):
					if j > i and owner[j] != owner[i] and _nodes[i].distance_to(_nodes[j]) < LINK:
						_graph.connect_points(i, j)
	for e in ends:
		var nearest := -1
		var best := END_LINK
		for j in _nodes.size():
			if owner[j] == owner[e]:
				continue
			var d := _nodes[e].distance_to(_nodes[j])
			if d < best:
				best = d
				nearest = j
		if nearest >= 0:
			_graph.connect_points(e, nearest)
	for s: int in rings:
		var first: int = rings[s][0]
		var size: int = rings[s][1]
		var outline: PackedVector2Array = rings[s][2]
		for i in _nodes.size():
			if owner[i] == s or not Geometry2D.is_point_in_polygon(_nodes[i], outline):
				continue
			var best := -1
			var gap := INF
			for k in size:
				var d := _nodes[i].distance_to(_nodes[first + k])
				if d < gap:
					gap = d
					best = first + k
			_graph.connect_points(i, best)


func _add_node(p: Vector2, half: float, street: int, owner: PackedInt32Array) -> void:
	_graph.add_point(_nodes.size(), p)
	_nodes.append(p)
	_halves.append(half)
	owner.append(street)


func _nearest(p: Vector2) -> int:
	return _graph.get_closest_point(p) if _graph != null and _graph.get_point_count() > 0 else -1


func _walk(from: Vector2, to: Vector2) -> Array:
	var a := _nearest(from)
	var b := _nearest(to)
	if a < 0 or b < 0:
		return []
	var ids := _graph.get_id_path(a, b)
	if ids.is_empty():
		return []
	var line := PackedVector2Array()
	var widths := PackedFloat32Array()
	for id in ids:
		line.append(_nodes[id])
		widths.append(_halves[id])
	return [line, widths]


## Itinéraire d’une façade de maison jusqu’au seuil d’une porte (door : [seuil, point sur l’axe]).
func _path_to(home: Vector2, door: Array) -> Route:
	var threshold := Vector2((door[0] as Vector3).x, (door[0] as Vector3).z)
	var axis := Vector2((door[1] as Vector3).x, (door[1] as Vector3).z)
	var walk := _walk(home, axis)
	if walk.is_empty():
		return null
	var line: PackedVector2Array = walk[0]
	var widths: PackedFloat32Array = walk[1]
	for p: Vector2 in [axis, threshold]:
		if line[line.size() - 1].distance_to(p) > 0.05:
			line.append(p)
			widths.append(0.32)
	return _route(line, widths)


func _path_between(from: Vector2, to: Vector2) -> Route:
	var walk := _walk(from, to)
	if walk.is_empty() or (walk[0] as PackedVector2Array).size() < 2:
		return null
	return _route(walk[0], walk[1])


## Trajet par plusieurs étapes (charrette) : chaque étape rejoint la suivante par la chaussée.
func _path_through(stops: Array) -> Route:
	var line := PackedVector2Array()
	var widths := PackedFloat32Array()
	for i in range(1, stops.size()):
		var walk := _walk(stops[i - 1], stops[i])
		if walk.is_empty():
			return null
		var part: PackedVector2Array = walk[0]
		var part_widths: PackedFloat32Array = walk[1]
		for k in part.size():
			if not line.is_empty() and line[line.size() - 1].distance_to(part[k]) < 0.01:
				continue
			line.append(part[k])
			widths.append(part_widths[k])
	if line.size() < 2:
		return null
	return _route(line, widths)


func _route(line: PackedVector2Array, widths: PackedFloat32Array) -> Route:
	var road := Route.new(_smooth(line), _smooth_widths(line, widths))
	if road.length < 0.5:
		return null
	routes.append(road)
	return road


## Coins adoucis dans la largeur de la chaussée (ville/habitants.gd) : la marche garde une vitesse égale.
static func _smooth(line: PackedVector2Array) -> PackedVector2Array:
	if line.size() < 3:
		return line
	var out := PackedVector2Array([line[0]])
	for i in range(1, line.size() - 1):
		var before := line[i - 1] - line[i]
		var after := line[i + 1] - line[i]
		var radius := minf(0.3, minf(before.length(), after.length()) * 0.4)
		out.append(line[i] + before.normalized() * radius)
		out.append(line[i] + after.normalized() * radius)
	out.append(line[line.size() - 1])
	return out


static func _smooth_widths(line: PackedVector2Array, widths: PackedFloat32Array) -> PackedFloat32Array:
	if line.size() < 3:
		return widths
	var out := PackedFloat32Array([widths[0]])
	for i in range(1, line.size() - 1):
		out.append(widths[i])
		out.append(widths[i])
	out.append(widths[widths.size() - 1])
	return out


# --- Échantillonnage --------------------------------------------------------------------------------

## t : temps d’ambiance ; active : la rue s’anime (premier plan, mouvement permis, hors du plan).
func sample(t: float, camera: Camera3D, width: float, active: bool) -> void:
	visible = active and width < STREET_WIDTH and camera != null
	if not visible:
		visible_walkers = 0
		_last_tick = -2
		return
	if walkers.is_empty():
		return
	var view := camera.global_transform
	var frame := Vector2(width, camera.size)
	var tick := floori(t * 24.0)
	if tick == _last_tick and view == _last_view and frame == _last_frame:
		return
	_last_tick = tick
	if view != _last_view or frame != _last_frame:
		_last_view = view
		_last_frame = frame
		for road in routes:
			var delta := road.center - view.origin
			road.in_view = absf(delta.dot(view.basis.x)) <= width * 0.5 + road.extent.dot(view.basis.x.abs()) \
				and absf(delta.dot(view.basis.y)) <= frame.y * 0.5 + road.extent.dot(view.basis.y.abs())
	updates += 1
	visible_walkers = 0
	for actor in walkers:
		if not actor.route.in_view:
			actor.node.visible = false
			continue
		_place(actor, t, view, frame)
		if actor.node.visible:
			visible_walkers += 1


## Avancée d’un passant au temps t : [abscisse, retour, temps écoulé dans le trajet, durée du trajet].
static func _progress(actor: Walker, t: float) -> Array:
	var road := actor.route
	var duration := road.length / actor.speed
	if road.loop:
		var around := fposmod(t * actor.speed + actor.phase * road.length, road.length)
		return [around, false, around / actor.speed, duration]
	var half := duration + DWELL
	var phase := fposmod(t + actor.phase * 2.0 * half, 2.0 * half)
	var returning := phase >= half
	var elapsed := fmod(phase, half)
	var distance := minf(elapsed * actor.speed, road.length)
	return [road.length - distance if returning else distance, returning, elapsed, duration]


## Point de chaussée où se trouve un passant au temps t, même hors champ (caméra qui suit la charrette).
func spot(label: String, t: float) -> Vector2:
	for actor in walkers:
		if actor.node.name == label:
			return actor.route.at(_progress(actor, t)[0])[0]
	return Vector2.ZERO


func _place(actor: Walker, t: float, view: Transform3D, frame: Vector2) -> void:
	var road := actor.route
	var progress := _progress(actor, t)
	var distance: float = progress[0]
	var returning: bool = progress[1]
	var elapsed: float = progress[2]
	var duration: float = progress[3]
	var here := road.at(distance)
	var p: Vector2 = here[0]
	var along: Vector2 = here[1]
	var walk := -along if returning else along
	# Sens de marche : chacun tient sa droite ; la voie change doucement en chemin (dépassement, croisement).
	var room := maxf(0.06, float(here[2]) - 0.2)
	var weave := smoothstep(-0.6, 0.6, sin(distance * 0.41 + actor.phase * 9.0))
	var lane := room * lerpf(actor.lane * 0.45, minf(1.0, actor.lane + 0.35), weave)
	var settle := 1.0 - smoothstep(road.length - 1.2, road.length - 0.2, distance) if not road.loop else 1.0
	p += Vector2(-walk.y, walk.x) * lane * settle
	var ground := 0.025
	if p.distance_to(Vector2(Layout.PLAZA.x, Layout.PLAZA.z)) < COURT_RADIUS:
		ground = 0.09
	# Hors du cadre (à une silhouette près) : le passant n’est ni posé ni dessiné.
	var offset := Vector3(p.x, ground + 0.25, p.y) - view.origin
	actor.node.visible = absf(offset.dot(view.basis.x)) < frame.x * 0.5 + 0.6 \
		and absf(offset.dot(view.basis.y)) < frame.y * 0.5 + 0.6
	if not actor.node.visible:
		return
	actor.node.position = Vector3(p.x, ground, p.y)
	var heading := atan2(walk.x, walk.y)
	var moving := road.loop or elapsed < duration
	if not road.loop and not moving:
		# Arrêt à la porte (ou au départ) : le passant se retourne avant de repartir.
		heading += smoothstep(duration, duration + DWELL, elapsed) * PI
	actor.node.rotation.y = heading
	var travelled := minf(elapsed, duration) * actor.speed
	if actor.wheels != null:
		actor.wheels.rotation.x = travelled / WHEEL_RADIUS * (-1.0 if returning else 1.0)
		return
	var stride := travelled / 0.39
	var beat := floori(stride * 4.0) % 4
	var pose: Mesh = actor.poses[[1, 0, 2, 0][beat] if moving else 0]
	actor.body.mesh = pose
	actor.body.position.y = absf(sin(stride * TAU)) * 0.016 if moving else 0.0


# --- Modèles ----------------------------------------------------------------------------------------

func _prepare_meshes() -> void:
	var kit := Kit.new()
	for i in CLOTH.size():
		var poses := []
		for step: float in [0.0, 0.056, -0.056]:
			var body := Node3D.new()
			_person(kit, body, i, step)
			poses.append(_bake(kit, body))
		_costumes.append(poses)
	var wagon := Node3D.new()
	var driver := Node3D.new()
	driver.position = Vector3(0, 0, 0.53)
	wagon.add_child(driver)
	_person(kit, driver, 3, 0.035)
	kit._box(wagon, Vector3(0, 0.204, -0.09), Vector3(0.40, 0.078, 0.60), "#765340")
	for side: float in [-1, 1]:
		kit._box(wagon, Vector3(side * 0.203, 0.266, -0.09), Vector3(0.035, 0.12, 0.62), "#ad8059")
		kit._box(wagon, Vector3(side * 0.19, 0.22, 0.33), Vector3(0.033, 0.035, 0.61), "#795b42").rotation.x = -0.16
	for end_z: float in [-0.38, 0.20]:
		kit._box(wagon, Vector3(0, 0.266, end_z), Vector3(0.41, 0.14, 0.035), "#b48861")
	# Chargement de planches de la scierie.
	for x: float in [-0.103, 0.103]:
		kit._box(wagon, Vector3(x, 0.324, -0.11), Vector3(0.173, 0.15, 0.43), "#bf945c")
		for z: float in [-0.23, 0.03]:
			kit._box(wagon, Vector3(x, 0.402, z), Vector3(0.178, 0.012, 0.033), "#756247")
	_cart_body = _bake(kit, wagon)
	var axle := Node3D.new()
	for side: float in [-1, 1]:
		var x := side * 0.235
		kit._cylinder(axle, Vector3(x, 0, 0), WHEEL_RADIUS, WHEEL_RADIUS, 0.041, "#524845", 12).rotation.z = PI * 0.5
		kit._cylinder(axle, Vector3(x + side * 0.022, 0, 0), 0.127, 0.127, 0.013, "#845c43", 12).rotation.z = PI * 0.5
		for angle: float in [0, PI / 3, 2 * PI / 3]:
			kit._box(axle, Vector3(x + side * 0.035, 0, 0), Vector3(0.012, 0.245, 0.023), "#d0a578").rotation.x = angle
		kit._cylinder(axle, Vector3(x + side * 0.042, 0, 0), 0.033, 0.033, 0.022, "#d4b481", 8).rotation.z = PI * 0.5
	_cart_wheels = _bake(kit, axle)


static func _bake(kit: Kit, root: Node3D) -> Mesh:
	var made := kit.bake(root)
	var mesh: Mesh = made[0].mesh if not made.is_empty() else null
	root.free()
	return mesh


static func _person(m: Kit, root: Node3D, i: int, step: float) -> void:
	var coat: String = CLOTH[i]
	var skin: String = SKIN[i]
	var hair: String = HAIR[i]
	for side: float in [-1, 1]:
		var forward := side * step
		m._box(root, Vector3(side * 0.044, 0.09, forward * 0.55), Vector3(0.062, 0.15, 0.067), "#4c4652").rotation.x = -forward * 5.5
		m._box(root, Vector3(side * 0.045, 0.032, forward + 0.014), Vector3(0.068, 0.056, 0.104), "#514036")
	var tunic := m._cylinder(root, Vector3.UP * 0.243, 0.086, 0.131, 0.208, coat, 7)
	tunic.scale.z = 0.87
	m._cylinder(root, Vector3.UP * 0.321, 0.078, 0.117, 0.077, coat, 7)
	m._solid(root, Vector3(0, 0.413, 0.009), Vector3(0.162, 0.185, 0.157), skin, 7)
	m._solid(root, Vector3(0, 0.457, -0.006), Vector3(0.17, 0.115, 0.163), hair, 7)
	for side: float in [-1, 1]:
		var reach := -side * step
		m._box(root, Vector3(side * 0.098, 0.263, reach * 0.48), Vector3(0.06, 0.145, 0.066), coat).rotation.x = -reach * 4.6
		m._solid(root, Vector3(side * 0.098, 0.195, reach), Vector3(0.059, 0.073, 0.059), skin, 6)
	if i < 2:
		# Élève : pèlerine, chapeau d’école, ruban d’or et livre sous le bras.
		m._cylinder(root, Vector3.UP * 0.326, 0.068, 0.142, 0.077, coat, 7)
		m._cylinder(root, Vector3.UP * 0.478, 0.122, 0.13, 0.024, coat, 8)
		m._cylinder(root, Vector3(0.012, 0.531, 0), 0.009, 0.095, 0.135, coat, 7).rotation.z = -0.16
		m._cylinder(root, Vector3.UP * 0.487, 0.092, 0.098, 0.022, "#e7bb78", 7)
		m._box(root, Vector3(-0.106, 0.227, 0.029), Vector3(0.052, 0.109, 0.106), "#b48a5c").rotation.x = -0.16
	elif i == 2:
		# Artisane : tablier et chignon.
		m._cylinder(root, Vector3.UP * 0.294, 0.094, 0.1, 0.032, "#c0a472", 7)
		m._box(root, Vector3(0, 0.245, 0.095), Vector3(0.113, 0.173, 0.027), "#e2c29b")
		m._solid(root, Vector3(0, 0.464, -0.075), Vector3(0.107, 0.087, 0.088), hair, 7)
	else:
		# Ouvrier : chapeau de paille et outil à l’épaule.
		m._cylinder(root, Vector3.UP * 0.477, 0.124, 0.139, 0.028, "#cfab73", 8)
		m._cylinder(root, Vector3.UP * 0.505, 0.071, 0.091, 0.058, "#c79a65", 8)
		m._box(root, Vector3(0.027, 0.261, 0.093), Vector3(0.032, 0.176, 0.025), "#725441").rotation.z = -0.44
