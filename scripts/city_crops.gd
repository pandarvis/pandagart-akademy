extends Node3D
## Ville v2 · lot 5 — quartier des Cultures vivant, porté de ville/cultures.gd et ville/serres.gd.
## Les huit champs de city_quarters.gd (mêmes billons) reçoivent leurs plantations : chaque rang pousse,
## mûrit puis se récolte sur un cycle de 48 secondes, décalé d’un champ à l’autre. Le vent courbe les
## tiges, deux paysans binent, les ailes du moulin tournent. Les trois verrières maraîchères du nord
## portent des plantes mobiles, des reflets et un voile de buée.
## La pousse est une animation de décor : aucune règle de jeu n’en dépend. Le temps vient de l’horloge
## d’ambiance de la scène ; sur le plan, six mises à jour par seconde ; au repos, plus aucune.

const Kit = preload("res://scripts/city_kit.gd")
const Quarters = preload("res://scripts/city_quarters.gd")
const Layout = preload("res://scripts/city_layout.gd")
const WIND = preload("res://scripts/city_crops.gdshader")
const LEAVES = preload("res://scripts/city_greenhouse_leaves.gdshader")
const GLASS = preload("res://scripts/city_greenhouse_glass.gdshader")
const MIST = preload("res://scripts/city_mist.gdshader")
enum Crop { WHEAT, CABBAGE, SUNFLOWER, LAVENDER }
## Avance de chaque champ dans la saison : les récoltes se succèdent.
const SEASON := [0.34, 0.91, 0.70, 0.49, 0.23, 0.31, 0.36, 0.20]
const CYCLE := 48.0
## Rang de l’Académie qui ouvre les Cultures.
const RANK := 4
## Au-delà de cette largeur visible, la vue est un plan : six mises à jour par seconde.
const MAP_WIDTH := 22.0
const COLORS := ["#688953", "#95ad70", "#719661", "#b3b974", "#5a825b", "#86a66e"]
const WOOD := "#755744"
const STRAW := "#dfb674"
const FARMERS := [[Vector3(-19.40, 0.07, -28.1), -0.11, "#ab6752"], [Vector3(-9.53, 0.07, -18.75), 0.18, "#62828b"]]
## Centre et demi-taille du quartier, pour le rejet hors champ.
const AREA_CENTER := Vector3(-9.35, 1.8, -25.1)
const AREA_HALF := Vector3(11.9, 3.8, 11.0)

class Greenhouse:
	var root := Node3D.new()
	var foliage := ShaderMaterial.new()
	var glass := ShaderMaterial.new()
	var mist := ShaderMaterial.new()
	var condensation: MeshInstance3D
	var last_stamp := -1.0

var enabled := false
var plots: Array[MultiMesh] = []
var detailed: Array[ArrayMesh] = []
var distant: Array[ArrayMesh] = []
var leaves := ShaderMaterial.new()
var rotor: Node3D
var farmers: Array[Node3D] = []
var torsos: Array[Node3D] = []
var greenhouses: Array[Greenhouse] = []
var overview := false
## Mises à jour (temps d’ambiance réellement appliqué) depuis la création.
var updates := 0
var clock_time := 0.0
var _last_time := -1.0
var _last_view := Transform3D()
var _last_frame := Vector2(-1, -1)
var _last_active := true


func configure(rank: int) -> void:
	enabled = rank >= RANK
	visible = enabled
	_last_frame = Vector2(-1, -1)
	if not enabled or not plots.is_empty():
		return
	leaves.shader = WIND
	for crop in 4:
		detailed.append(_plant(crop, false))
		distant.append(_plant(crop, true))
	for i in Quarters.PLOTS.size():
		_sow(i)
	var kit := Kit.new()
	_mill(kit)
	for farmer: Array in FARMERS:
		_farmer(kit, farmer[0], farmer[1], farmer[2])
	var structure := _structure()
	var panes := _glazing()
	# Les emprises des verrières sont réservées par le décor des quartiers (Quarters.GREENHOUSES).
	for i in Quarters.GREENHOUSES.size():
		var p: Vector2 = Quarters.GREENHOUSES[i][0]
		var pose := Transform3D(Basis.IDENTITY, Vector3(p.x, 0, p.y))
		if i == 2:
			pose.basis = Basis(Vector3.UP, PI * 0.5).scaled_local(Vector3(0.97, 0.93, 1.14))
		_add_greenhouse(pose, structure, panes, i)


func _sow(index: int) -> void:
	var spec: Array = Quarters.PLOTS[index]
	var center: Vector2 = spec[0]
	var size: Vector2 = spec[1]
	var crop: int = spec[2]
	var turn: bool = spec[3]
	var width := size.y if turn else size.x
	var depth := size.x if turn else size.y
	var rows := Quarters.row_count(width)
	var count := maxi(2, floori((depth - 0.18) / (0.63 if crop == Crop.SUNFLOWER else 0.47)))
	var pool := MultiMesh.new()
	pool.transform_format = MultiMesh.TRANSFORM_3D
	pool.use_custom_data = true
	pool.mesh = detailed[crop]
	pool.instance_count = rows * count
	var rng := RandomNumberGenerator.new()
	rng.seed = 4721 + index
	for row in rows:
		var x := (row + 0.5) * width / rows - width * 0.5
		for i in count:
			var z := (i + 0.5) * (depth - 0.31) / count - (depth - 0.31) * 0.5
			var at := Vector3(x + rng.randf_range(-0.037, 0.037), 0.15, z + rng.randf_range(-0.048, 0.048))
			var yaw := rng.randf_range(-0.42, 0.42)
			var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * rng.randf_range(0.89, 1.08))
			var k := row * count + i
			pool.set_instance_transform(k, Transform3D(basis, at))
			pool.set_instance_custom_data(k, Color(crop / 3.0, SEASON[index], (row + 0.5) / rows, rng.randf()))
	var draw := MultiMeshInstance3D.new()
	draw.name = "Plantation_%d" % index
	draw.multimesh = pool
	draw.material_override = leaves
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	draw.extra_cull_margin = 0.42
	draw.position = Vector3(center.x, 0, center.y)
	draw.rotation.y = PI * 0.5 if turn else 0.0
	add_child(draw)
	plots.append(pool)


# UV.x repère le tissu végétal (tige, limbe, fleur). UV.y nuance les faces du pli.
func _face(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, pigment: float, shade := 1.0) -> void:
	var normal := (c - a).cross(b - a).normalized()
	for v: Vector3 in [a, b, c]:
		s.set_normal(normal)
		s.set_uv(Vector2(pigment, shade))
		s.add_vertex(v)


func _leaf(s: SurfaceTool, base: Vector3, tip: Vector3, side: Vector3, lift: float, pigment: float) -> void:
	var mid := base.lerp(tip, 0.53) + Vector3.UP * lift
	var ridge := mid + Vector3.UP * (0.023 + side.length() * 0.18)
	_face(s, base, mid + side, ridge, pigment, 0.92)
	_face(s, ridge, mid + side, tip, pigment, 0.96)
	_face(s, tip, mid - side, ridge, pigment, 1.07)
	_face(s, ridge, mid - side, base, pigment, 1.01)


func _bud(s: SurfaceTool, base: Vector3, top: Vector3, radius: float, pigment: float) -> void:
	var mid := base.lerp(top, 0.49)
	for i in 4:
		var a := mid + Vector3(cos(i * PI * 0.5), 0, sin(i * PI * 0.5)) * radius
		var b := mid + Vector3(cos((i + 1) * PI * 0.5), 0, sin((i + 1) * PI * 0.5)) * radius
		_face(s, base, b, a, pigment, 0.85 + i * 0.045)
		_face(s, top, a, b, pigment, 0.97 + i * 0.025)


# Feuillage à six pans : le couvert continu laisse lire le sillon à plusieurs dizaines d’unités.
func _canopy(s: SurfaceTool, width: float, depth: float, height: float, top_color: float) -> void:
	var ridge := Vector3(0.033, height, -depth * 0.38)
	var end := Vector3(-0.028, height * 0.94, depth * 0.48)
	for side: float in [-1, 1]:
		var front := Vector3(side * width, height * 0.60, -depth * 0.79)
		var flank := Vector3(side * width * 1.04, height * 0.70, depth * 0.44)
		var foot := Vector3(side * width * 0.58, 0, -depth * 0.55)
		_face(s, front, flank, ridge, top_color, 0.96 + side * 0.05)
		_face(s, ridge, flank, end, top_color, 0.96 + side * 0.06)
		_face(s, foot, flank, front, top_color * 0.55, 0.84)
		_face(s, foot, Vector3(side * width * 0.58, 0, depth * 0.57), flank, top_color * 0.55, 0.90)
		_face(s, ridge, Vector3(0, height * 0.44, -depth), front, top_color, 0.93)
		_face(s, end, flank, Vector3(0, height * 0.46, depth), top_color, 0.98)


func _plant(crop: int, coarse: bool) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	match crop:
		Crop.WHEAT, Crop.LAVENDER:
			var wheat := crop == Crop.WHEAT
			_canopy(s, 0.219, 0.31, 0.52 if wheat else 0.33, 0.55 if wheat else 0.69)
			if coarse:
				# Deux éventails pleins maintiennent une ligne lisible à la largeur du plan.
				var y := 0.78 if wheat else 0.56
				for k in 2:
					var dir := Vector3.RIGHT if k == 0 else Vector3.BACK
					var a := -dir * 0.235 + Vector3.UP * y * 0.65
					var b := dir * 0.235 + Vector3.UP * y * 0.65
					_face(s, Vector3.ZERO, a, b, 0.30, 0.90)
					_face(s, a, Vector3.UP * y, b, 0.96, 1.0)
			else:
				for k in 3:
					var dir := Vector3(cos(k * 2.39), 0, sin(k * 2.39))
					var base := dir * 0.053
					var ear := dir * (0.12 + k * 0.025) + Vector3.UP * ((0.48 + k * 0.068) if wheat else (0.33 + k * 0.045))
					_leaf(s, base, ear, dir.cross(Vector3.UP) * 0.018, 0, 0.16)
					_leaf(s, base + Vector3.UP * 0.075, dir * 0.285 + Vector3.UP * (0.39 + k * 0.03), dir.cross(Vector3.UP) * 0.069, 0.07, 0.36)
					var tip := ear + Vector3.UP * (0.24 if wheat else 0.19) + dir * 0.035
					_bud(s, ear, tip, 0.084 if wheat else 0.082, 0.97)
					if wheat:
						# Barbes dépassant les deux rangées de grains.
						var axis := dir.cross(Vector3.UP)
						for side: float in [-1, 1]:
							_face(s, ear.lerp(tip, 0.40), ear.lerp(tip, 0.65) + axis * side * 0.043, tip + axis * side * 0.085, 0.99)
		Crop.CABBAGE:
			var segments := 4 if coarse else 7
			for k in segments:
				var dir := Vector3(cos(k * TAU / segments), 0, sin(k * TAU / segments))
				_leaf(s, Vector3.UP * 0.10, dir * 0.276 + Vector3.UP * 0.18, dir.cross(Vector3.UP) * 0.145, 0.15, 0.46 + k * 0.034)
			_bud(s, Vector3.UP * 0.12, Vector3.UP * 0.41, 0.186, 0.98)
		Crop.SUNFLOWER:
			_canopy(s, 0.177, 0.344, 0.385, 0.38)
			var top := Vector3(0.045, 0.83, 0)
			_leaf(s, Vector3.ZERO, top, Vector3.RIGHT * 0.038, 0, 0.18)
			_leaf(s, Vector3.UP * 0.23, Vector3(-0.29, 0.50, 0.03), Vector3.BACK * 0.13, 0.09, 0.38)
			var up := Vector3(0, 0.68, -0.73)
			var normal := Vector3(0, 0.73, 0.68)
			var seg := 6 if coarse else 9
			for i in seg:
				var a := Vector3.RIGHT * cos(i * TAU / seg) + up * sin(i * TAU / seg)
				var b := Vector3.RIGHT * cos((i + 1) * TAU / seg) + up * sin((i + 1) * TAU / seg)
				_face(s, top + normal * 0.026, top + a * 0.091, top + b * 0.091, 1.0)
				var petal := top + (a + b).normalized() * 0.247
				_face(s, top + a * 0.091, top + a * 0.186, petal, 0.72)
				_face(s, top + a * 0.091, petal, top + b * 0.091, 0.77)
				_face(s, top + b * 0.091, petal, top + b * 0.186, 0.79)
	s.index()
	return s.commit()


static func _bake(kit: Kit, part: Node3D) -> void:
	for draw in kit.bake(part):
		draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Ailes du moulin de city_quarters.gd (même tour, même moyeu) : seules les ailes tournent.
func _mill(m: Kit) -> void:
	var frame := Node3D.new()
	frame.name = "Moulin"
	frame.position = Vector3(Layout.MILL.x, 0, Layout.MILL.y)
	frame.rotation.y = deg_to_rad(29)
	add_child(frame)
	rotor = Node3D.new()
	rotor.name = "Voiles"
	frame.add_child(rotor)
	rotor.position = Vector3(0, 2.75, 0.97)
	for i in 4:
		var arm := Node3D.new()
		arm.rotation.z = PI * 0.5 * i
		rotor.add_child(arm)
		m._box(arm, Vector3(0, 1.03, 0), Vector3(0.105, 2.16, 0.11), WOOD)
		m._box(arm, Vector3(0.47, 1.44, 0.012), Vector3(0.045, 1.28, 0.055), "#9c7851")
		for j in 6:
			var y := 0.83 + j * 0.246
			m._box(arm, Vector3(0.22, y, 0.038), Vector3(0.54, 0.048, 0.065), "#967449")
			if j < 5:
				var width := 0.36 if j == 0 else 0.44
				var sail := m._box(arm, Vector3(width * 0.54, y + 0.123, 0.012), Vector3(width, 0.211, 0.045), "#f3ddb0" if j % 2 == 0 else "#e2c795")
				sail.rotation.y = -0.12
	m._cylinder(rotor, Vector3(0, 0, 0.06), 0.20, 0.20, 0.27, "#a3784b", 10).rotation.x = PI * 0.5
	m._cylinder(rotor, Vector3(0, 0, 0.20), 0.084, 0.11, 0.08, "#715b4a", 8).rotation.x = PI * 0.5
	_bake(m, rotor)
	rotor.rotation.z = 0.51


func _farmer(m: Kit, origin: Vector3, yaw: float, coat: String) -> void:
	var body := build_farmer(self, m, coat)
	var feet: Node3D = body[0]
	feet.name = "Paysan_%d" % farmers.size()
	feet.position = origin
	feet.rotation.y = yaw
	feet.set_meta(&"centre", origin)
	farmers.append(feet)
	torsos.append(body[1])


static func build_farmer(parent: Node3D, m: Kit, coat: String) -> Array[Node3D]:
	var feet := Node3D.new()
	feet.name = "Paysan"
	parent.add_child(feet)
	for side: float in [-1, 1]:
		m._box(feet, Vector3(side * 0.10, 0.19, side * 0.075), Vector3(0.105, 0.32, 0.13), "#5d5753")
		m._box(feet, Vector3(side * 0.10, 0.073, 0.035 + side * 0.075), Vector3(0.14, 0.11, 0.21), WOOD)
	_bake(m, feet)
	var torso := Node3D.new()
	torso.position.y = 0.32
	feet.add_child(torso)
	m._cylinder(torso, Vector3.UP * 0.16, 0.16, 0.20, 0.33, coat, 7)
	m._solid(torso, Vector3(0, 0.48, 0.012), Vector3(0.235, 0.25, 0.23), "#c79570", 7)
	m._cylinder(torso, Vector3.UP * 0.59, 0.25, 0.29, 0.045, STRAW, 9)
	m._cylinder(torso, Vector3.UP * 0.655, 0.12, 0.166, 0.14, "#d4a15f", 8)
	m._cylinder(torso, Vector3.UP * 0.62, 0.155, 0.163, 0.035, coat, 8)
	m._box(torso, Vector3(0, 0.20, 0.143), Vector3(0.20, 0.25, 0.035), "#dec6a2")
	for side: float in [-1, 1]:
		var y := 0.25 + side * 0.044
		m._box(torso, Vector3(side * 0.159, y, 0.093), Vector3(0.107, 0.21, 0.115), coat).rotation.x = -0.59
		m._solid(torso, Vector3(side * 0.16, y - 0.068, 0.164), Vector3(0.087, 0.093, 0.092), "#ba8866", 6)
	var handle := m._box(torso, Vector3(0.09, 0.05, 0.22), Vector3(0.047, 0.89, 0.052), WOOD)
	handle.rotation.z = -0.51
	m._box(torso, Vector3(-0.13, -0.31, 0.24), Vector3(0.20, 0.055, 0.16), "#748084")
	_bake(m, torso)
	return [feet, torso]


# --- Verrières maraîchères ---------------------------------------------------------------------------

func _add_greenhouse(pose: Transform3D, structure: ArrayMesh, panes: ArrayMesh, index: int) -> void:
	var site := Greenhouse.new()
	site.root.transform = pose
	site.root.name = "VerriereAgricole%d" % (index + 1)
	add_child(site.root)
	site.foliage.shader = LEAVES
	site.glass.shader = GLASS
	site.mist.shader = MIST
	site.mist.render_priority = 1
	_draw(site.root, structure, site.foliage)
	_draw(site.root, panes, site.glass)
	site.condensation = _draw(site.root, QuadMesh.new(), site.mist)
	site.condensation.position = Vector3(0, 1.78, -0.17)
	site.condensation.scale = Vector3(1.15, 0.88, 1.0)
	site.condensation.extra_cull_margin = 1.0
	greenhouses.append(site)


func _draw(root: Node3D, mesh: Mesh, material: ShaderMaterial) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)
	return node


func _surface() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


func _box(tool: SurfaceTool, at: Vector3, size: Vector3, tint: String, tilt := 0.0) -> void:
	var arrays := BoxMesh.new().get_mesh_arrays()
	var basis := Basis(Vector3.BACK, tilt)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for k in indices:
		tool.set_normal(basis * normals[k])
		tool.set_color(Color(tint))
		tool.set_uv(Vector2.ZERO)
		tool.add_vertex(at + basis * (size * points[k]))


func _triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color, phase: float, weights: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var points := [a, b, c]
	for i in 3:
		tool.set_normal(normal)
		tool.set_color(tint)
		tool.set_uv(Vector2(phase, weights[i]))
		tool.add_vertex(points[i])


func _seedling(tool: SurfaceTool, base: Vector3, size: float, phase: float) -> void:
	# La nervure centrale forme un pli lumineux, les pointes retombent autour du cœur.
	for j in 6:
		var angle := phase * TAU + j * 2.40
		var direction := Vector3(cos(angle), 0, sin(angle))
		var side := Vector3(-direction.z, 0, direction.x)
		var shoulder := base + (direction * 0.14 + Vector3.UP * 0.27) * size
		var edge := side * 0.080 * size
		var rib := shoulder + Vector3.UP * 0.054 * size
		var tip := base + (direction * (0.28 + 0.03 * (j % 3)) + Vector3.UP * (0.33 + 0.14 * (j % 2))) * size
		var tint := Color(COLORS[(j + floori(phase * 6)) % COLORS.size()])
		_triangle(tool, base, shoulder - edge, rib, tint, phase, Vector3(0, 0.42, 0.49))
		_triangle(tool, rib, shoulder - edge, tip, tint, phase, Vector3(0.49, 0.42, 1))
		tint = tint.lightened(0.11)
		_triangle(tool, base, rib, shoulder + edge, tint, phase, Vector3(0, 0.49, 0.42))
		_triangle(tool, rib, tip, shoulder + edge, tint, phase, Vector3(0.49, 1, 0.42))


func _structure() -> ArrayMesh:
	var tool := _surface()
	_box(tool, Vector3(0, 0.045, 0), Vector3(1.56, 0.19, 2.28), "#a59a80")
	_box(tool, Vector3(0, 0.15, 0), Vector3(1.50, 0.075, 2.20), "#79765e")
	for side: float in [-1, 1]:
		_box(tool, Vector3(side * 0.39, 0.22, 0), Vector3(0.53, 0.13, 1.98), "#816b54")
		for i in 4:
			_seedling(tool, Vector3(side * 0.39, 0.29, (i - 1.5) * 0.49), 1.28, 0.52 + side * 0.12 + i * 0.094)
	# Vitrage à deux pans et châssis de bois sur un soubassement de pierre.
	for i in 4:
		var z := (i - 1.5) * 0.72
		for side: float in [-1, 1]:
			_box(tool, Vector3(side * 0.735, 0.55, z), Vector3(0.053, 0.84, 0.060), "#788577")
			_box(tool, Vector3(side * 0.3675, 1.175, z), Vector3(0.864, 0.056, 0.063), "#a9b5a2", side * -0.527)
	for side: float in [-1, 1]:
		_box(tool, Vector3(side * 0.735, 0.961, 0), Vector3(0.070, 0.069, 2.24), "#9ca99a")
		_box(tool, Vector3(0, 0.961, side * 1.08), Vector3(1.49, 0.066, 0.059), "#969e87")
		_box(tool, Vector3(side * 0.228, 0.51, 1.087), Vector3(0.055, 0.75, 0.062), "#8f937b")
	_box(tool, Vector3(0, 1.396, 0), Vector3(0.093, 0.066, 2.24), "#bcc3aa")
	_box(tool, Vector3(0, 1.425, -0.17), Vector3(0.18, 0.062, 0.36), "#798a7e")
	tool.index()
	return tool.commit()


func _pane(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	for p: Vector3 in [a, b, c, a, c, d]:
		tool.set_color(Color.WHITE)
		tool.set_normal(normal)
		tool.set_uv(Vector2(p.z, p.x + p.y))
		tool.add_vertex(p)


func _glazing() -> ArrayMesh:
	var tool := _surface()
	for side: float in [-1, 1]:
		var eave := Vector3(side * 0.735, 0.962, 0)
		var ridge := Vector3(0, 1.391, 0)
		var sill := Vector3(side * 0.735, 0.16, 0)
		var half := Vector3.BACK * 1.08
		_pane(tool, eave - half, eave + half, ridge + half, ridge - half)
		_pane(tool, sill - half, sill + half, eave + half, eave - half)
	for end: float in [-1, 1]:
		var z := 1.08 * end
		_pane(tool, Vector3(-0.735, 0.16, z), Vector3(0.735, 0.16, z), Vector3(0.735, 0.962, z), Vector3(-0.735, 0.962, z))
		_triangle(tool, Vector3(-0.735, 0.962, z), Vector3(0, 1.391, z), Vector3(0.735, 0.962, z), Color.WHITE, 0, Vector3.ZERO)
	tool.index()
	return tool.commit()


# --- Échantillonnage --------------------------------------------------------------------------------

## active : l’ambiance du paysage tourne (premier plan, mouvement permis). Sur le plan, la pousse, le vent,
## les ailes et les verrières avancent six fois par seconde ; au repos, le temps se fige.
func sample(t: float, camera: Camera3D, width: float, active: bool) -> void:
	if not enabled or camera == null:
		return
	var map := width >= MAP_WIDTH
	var hz := 6.0 if map else 24.0
	if active:
		clock_time = floorf(t * hz) / hz
	var view := camera.global_transform
	var frame := Vector2(width, camera.size)
	if clock_time == _last_time and view == _last_view and frame == _last_frame and active == _last_active:
		return
	_last_view = view
	_last_frame = frame
	var offset := AREA_CENTER - view.origin
	visible = absf(offset.dot(view.basis.x)) <= width * 0.5 + AREA_HALF.dot(view.basis.x.abs()) \
		and absf(offset.dot(view.basis.y)) <= camera.size * 0.5 + AREA_HALF.dot(view.basis.y.abs())
	if not visible:
		# Hors champ : rien n’est recalculé ; le temps reprendra où il en est.
		return
	if map != overview:
		overview = map
		for i in plots.size():
			plots[i].mesh = distant[Quarters.PLOTS[i][2]] if map else detailed[Quarters.PLOTS[i][2]]
	if active != _last_active:
		_last_active = active
		for site in greenhouses:
			site.condensation.visible = active
	if clock_time == _last_time:
		return
	_last_time = clock_time
	updates += 1
	leaves.set_shader_parameter(&"clock", clock_time)
	rotor.rotation.z = 0.51 + clock_time * 0.62
	for i in farmers.size():
		var beat := clock_time * 0.73 + i * 2.2
		var at: Vector3 = farmers[i].get_meta(&"centre")
		farmers[i].position = at + Vector3.BACK * sin(beat * 0.41) * 1.13
		farmers[i].rotation.y = 0.78 * sin(beat * 0.41 + PI * 0.5) + (-0.68 if i == 0 else 0.78)
		torsos[i].rotation.x = 0.33 + 0.31 * sin(beat * 2.4)
	for site in greenhouses:
		if site.last_stamp == clock_time:
			continue
		site.last_stamp = clock_time
		site.foliage.set_shader_parameter(&"clock", clock_time)
		site.glass.set_shader_parameter(&"clock", clock_time)
		site.mist.set_shader_parameter(&"clock", clock_time)


## Avance d’un champ dans sa saison (0 semis, 0,43 épis formés, 0,82 à 0,94 récolte), comme le shader.
func season_of(index: int) -> float:
	return fposmod(clock_time / CYCLE + float(SEASON[index]), 1.0)
