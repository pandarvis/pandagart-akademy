extends RefCounted
## Relief, rivière, bois, chaussées et maçonnerie de rue du bourg des Lanternes.
## Porté de ville/paysage.gd. Lot 1 bis : les rues sont des rubans lissés qui suivent leur axe
## (city_layout.gd), pavés dans le sens de la rue ; les places sont des dalles à contour irrégulier.
## Les bordures courent le long des bords et s’interrompent aux carrefours et aux seuils.
## Âges de la ville (city_ages.gd) : le sol passe de la terre battue (I) à l’empierrement (II), aux
## pavés (III), aux pavés réglés à caniveau (IV) et à la grande avenue dallée (V) ; les bordures passent
## des planches à la pierre blanche ; les réverbères arrivent avec le bourg, les bannières avec la cité.
## Au passage d’âge, une onde partie de l’Académie fait passer le sol de l’ancien âge au nouveau.

const Layout = preload("res://scripts/city_layout.gd")
const Ages = preload("res://scripts/city_ages.gd")
const Countryside = preload("res://scripts/city_countryside.gd")
const PAVING = preload("res://scripts/city_paving.gdshader")
const SECTOR_SIZE := 10.0
const WOODS_SECTOR := 32.0
# Le même lit relie les cultures, le quai de l’Estacade et le pont des Hauts.
const RIVER := Layout.RIVER
const WATER := "#426e76"
const THRESHOLD_STONE := "#b9ad97"
## Hauteur du dessus des chaussées ; chaque chaussée ouverte s’empile d’un cran au-dessus de la précédente.
const DECK_HEIGHT := 0.042
const DECK_STEP := 0.0012

var m: Control
var street := ShaderMaterial.new()
var square := ShaderMaterial.new()
var water := ShaderMaterial.new()
var morning_mist: MeshInstance3D
## Le parvis de l’Académie reste dallé à tout âge.
var forecourt := ShaderMaterial.new()
## Poses de bordure du dernier réseau construit (polylignes au sol), pour les contrôles.
var curb_runs: Array[PackedVector2Array] = []
## Âge du dernier réseau construit.
var age := 3


func _init(stage: Control) -> void:
	m = stage
	water.shader = preload("res://scripts/city_river.gdshader")
	street.shader = PAVING
	street.set_shader_parameter("along_street", true)
	square.shader = PAVING
	square.set_shader_parameter("parvis", true)
	forecourt.shader = PAVING
	forecourt.set_shader_parameter("parvis", true)
	forecourt.set_shader_parameter("academy", true)


## Sol des chaussées à l’âge donné. Pendant un passage d’âge, l’ancien âge reste au-delà de radius
## (distance à l’Académie) ; radius négatif : tout le réseau à l’âge donné.
func set_ground(to_age: int, from_age := -1, radius := -1.0) -> void:
	for material: ShaderMaterial in [street, square]:
		material.set_shader_parameter("age", Ages.age_of(to_age))
		material.set_shader_parameter("previous_age", Ages.age_of(to_age if from_age < 0 else from_age))
		material.set_shader_parameter("wave_origin", Vector2(Layout.ACADEMY.x, Layout.ACADEMY.z))
		material.set_shader_parameter("wave_radius", 100000.0 if radius < 0.0 else radius)


static func river_distance(p: Vector2) -> float:
	return Layout.river_distance(p)


static func _elevation(x: float, z: float, distance: float) -> float:
	return Layout.elevation(x, z, distance)


static func height_at(x: float, z: float) -> float:
	return _elevation(x, z, river_distance(Vector2(x, z)))


## Le relief porte le shader de sol de la cité ; la couleur de sommet ne teinte que berges et crêtes.
func ground(root: Node3D, land: Material) -> void:
	for sz in range(-4, 4):
		for sx in range(-3, 3):
			_ground_sector(root, land, Rect2i(sx * 16, sz * 16, 16, 16), 1)
	# Quatre bandes grossières couvrent les vues globales, sans centaines de petits lots lointains.
	for border: Rect2i in [Rect2i(-144, -160, 288, 96), Rect2i(-144, 64, 288, 96),
			Rect2i(-144, -64, 96, 128), Rect2i(48, -64, 96, 128)]:
		_ground_sector(root, land, border, 4)
	_river_surface(root)


## Un ruban continu : les UV suivent les méandres et repèrent la distance à la rive.
func _river_surface(root: Node3D) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var length_along := 0.0
	for i in RIVER.size():
		var center: Vector2 = RIVER[i]
		var before: Vector2 = RIVER[maxi(0, i - 1)]
		var after: Vector2 = RIVER[mini(RIVER.size() - 1, i + 1)]
		var incoming := before.direction_to(center)
		var outgoing := center.direction_to(after)
		var tangent := (incoming + outgoing).normalized()
		var across := tangent.orthogonal()
		var width := 2.25 / maxf(tangent.dot(outgoing if i + 1 < RIVER.size() else incoming), 0.5)
		length_along += center.distance_to(before)
		for side: float in [-1.0, 1.0]:
			var bank := center + across * (width * side)
			surface.set_normal(Vector3.UP)
			surface.set_uv(Vector2(side * 2.25, length_along))
			surface.add_vertex(Vector3(bank.x, -0.40, bank.y))
	var river := MeshInstance3D.new()
	river.name = "Riviere"
	river.mesh = surface.commit()
	river.material_override = water
	river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(river)
	morning_mist = MeshInstance3D.new()
	morning_mist.name = "BrumeDeRive"
	morning_mist.mesh = river.mesh
	morning_mist.position.y = 0.32
	var vapour := ShaderMaterial.new()
	vapour.shader = preload("res://scripts/city_river_mist.gdshader")
	morning_mist.material_override = vapour
	morning_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	morning_mist.hide()
	root.add_child(morning_mist)


func _ground_sector(root: Node3D, material: Material, patch: Rect2i, step: int) -> void:
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var cols := floori(float(patch.size.x) / step)
	var rows := floori(float(patch.size.y) / step)
	for iz in range(rows + 1):
		for ix in range(cols + 1):
			var x := float(patch.position.x + ix * step)
			var z := float(patch.position.y + iz * step)
			var near_water := river_distance(Vector2(x, z))
			var h := _elevation(x, z, near_water)
			# Raccorder les sommets de bordure au pas des quatre bandes lointaines.
			if step == 1 and (absf(x) == 48 or absf(z) == 64):
				if absf(x) == 48:
					var z0 := floorf(z / 4) * 4
					h = lerpf(height_at(x, z0), height_at(x, z0 + 4), (z - z0) * 0.25)
				else:
					var x0 := floorf(x / 4) * 4
					h = lerpf(height_at(x0, z), height_at(x0 + 4, z), (x - x0) * 0.25)
			verts.append(Vector3(ix * step, h, iz * step))
			var rock := smoothstep(1.0, 6.0, h) * 0.70
			var bank := 1.0 - smoothstep(1.05, 2.90, near_water)
			var tint := Color("#837987").lerp(Color("#a49d83"), bank / maxf(rock + bank, 0.001))
			tint.a = clampf(maxf(rock, bank), 0.0, 1.0)
			colors.append(tint)
			if iz < rows and ix < cols:
				var k := iz * (cols + 1) + ix
				indices.append_array(PackedInt32Array([k, k + 1, k + cols + 2, k, k + cols + 2, k + cols + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var surface := SurfaceTool.new()
	surface.create_from_arrays(arrays)
	surface.generate_normals()
	var tile := MeshInstance3D.new()
	tile.mesh = surface.commit()
	tile.material_override = material
	tile.position = Vector3(patch.position.x, 0, patch.position.y)
	tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(tile)


## Bois et ripisylve en lots instanciés par secteur de 32 unités. Les clairières futures restent libres.
func woods(root: Node3D, leaves: Array[Material], trunk: Material, stone: Material) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 28571
	var crown := SphereMesh.new()
	crown.radial_segments = 7
	crown.rings = 4
	var cone := CylinderMesh.new()
	cone.top_radius = 0.012
	cone.bottom_radius = 1.0
	cone.height = 1.0
	cone.radial_segments = 7
	cone.rings = 0
	var stem := CylinderMesh.new()
	stem.top_radius = 0.74
	stem.bottom_radius = 1.0
	stem.height = 1.0
	stem.radial_segments = 6
	stem.rings = 0
	var boulder := SphereMesh.new()
	boulder.radial_segments = 6
	boulder.rings = 3
	var sectors := {}
	var place := func(kind: int, p: Vector3, basis: Basis) -> void:
		var key := Vector2i(floori(p.x / WOODS_SECTOR), floori(p.z / WOODS_SECTOR))
		if not sectors.has(key):
			sectors[key] = [[], [], [], [], [], []]
		sectors[key][kind].append(Transform3D(basis, p))
	var tree := func(p: Vector3, h: float, fir: bool, shade: int) -> void:
		place.call(3, p + Vector3.UP * h * 0.29, Basis.from_scale(Vector3(0.087 * h, h * 0.59, 0.087 * h)))
		if fir:
			for j in 3:
				var radius := h * (0.35 - j * 0.072)
				place.call(4, p + Vector3.UP * h * (0.48 + j * 0.21),
					Basis(Vector3.UP, j * 0.53).scaled(Vector3(radius, h * (0.64 - j * 0.10), radius)))
		else:
			for j in 3:
				var angle := j * 2.1 + shade * 0.5
				var top := p + Vector3(cos(angle) * 0.17, 0.71 + j * 0.085, sin(angle) * 0.19) * h
				place.call((shade + j) % 3, top, Basis(Vector3.UP, angle).scaled(Vector3(0.62, 0.67, 0.67) * h))
	var reserved: Array[Rect2] = []
	for zone: Array in Layout.UNLOCK_ZONES:
		reserved.append((zone[1] as Rect2).grow(0.5))
	var wood := func(x: float, z: float, h: float, shade: int) -> void:
		var p := Vector2(x, z)
		if river_distance(p) < 2.4:
			return
		var reserve := absf(x) < 3.1 and z > -7 and z < 37
		for area in reserved:
			if area.has_point(p):
				reserve = true
				break
		# Aucun arbre sur une rue, même future, ni sur le front de ses maisons.
		if reserve or not Layout.streets_near(p, 2.6).is_empty():
			return
		var clump := sin(x * 0.23 + z * 0.35) + cos(z * 0.31 - x * 0.17)
		if Countryside.rank_at(p) == Countryside.COUNTRY:
			# Campagne : prés dégagés près de la cité, bosquets épars, puis la lisière des bois sur les
			# collines ; les chemins de terre restent libres.
			var height := height_at(x, z)
			var forest := Countryside.depth(p) > Countryside.FOREST_DEPTH or height > 1.9
			if Countryside.near_lane(p, 1.3) or (clump < 0.8 and not (forest and clump > -0.5)):
				return
			tree.call(Vector3(x, height, z), h, clump > 0.49 or height > 3.2, shade)
			return
		if clump < -0.25 or (absf(x) < 23.5 and z > -32 and z < 36 and clump < 0.88):
			return
		# Les silhouettes proches du bourg sont feuillues, les conifères marquent les crêtes.
		tree.call(Vector3(x, height_at(x, z), z), h, clump > 0.49, shade)
	for i in 920:
		var x := rng.randf_range(-48, 48)
		var z := rng.randf_range(-57, 57)
		var h := rng.randf_range(1.4, 3.8)
		wood.call(x, z, h, rng.randi_range(0, 4))
	# La lisière se prolonge jusqu’aux bords de ce que la caméra peut montrer (vue Plan comprise).
	var far := RandomNumberGenerator.new()
	far.seed = 40231
	var extent: Rect2 = Countryside.EXTENT
	for i in 1150:
		var x := far.randf_range(extent.position.x, extent.end.x)
		var z := far.randf_range(extent.position.y, extent.end.y)
		var h := far.randf_range(1.6, 3.9)
		var shade := far.randi_range(0, 4)
		if absf(x) < 48 and absf(z) < 57:
			continue
		wood.call(x, z, h, shade)
	# Haies et arbres de haie de la campagne lointaine (les autres rangs ont leurs groupes, city_stage.gd).
	for entry: Array in Countryside.plantings().get(Countryside.COUNTRY, []):
		place.call(int(entry[0]), (entry[1] as Transform3D).origin, (entry[1] as Transform3D).basis)
	for point: Vector2 in [Vector2(-3.3, -4.8), Vector2(-3.65, -3.3), Vector2(3.55, -4.1), Vector2(-3.37, 0), Vector2(3.45, -1.6)]:
		tree.call(Vector3(point.x, 0, point.y), rng.randf_range(1.5, 2.05), false, rng.randi_range(0, 2))
	for j in range(1, RIVER.size()):
		var a: Vector2 = RIVER[j - 1]
		var b: Vector2 = RIVER[j]
		if absf(a.x) > 48 or absf(a.y) > 55:
			continue
		var along := (b - a).normalized()
		var lateral := Vector2(-along.y, along.x)
		for i in ceili(a.distance_to(b) * 1.5):
			var p := a.lerp(b, rng.randf()) + lateral * rng.randf_range(-2.2, 2.2)
			var size := rng.randf_range(0.65, 1.4)
			if (absf(p.x) < 1.5 and absf(p.y - Layout.BRIDGE.z) < 3) or not Layout.streets_near(p, 0.3).is_empty():
				continue
			var y := height_at(p.x, p.y)
			if y > -0.48:
				place.call(5, Vector3(p.x, maxf(y, -0.39), p.y), Basis.from_scale(Vector3(0.41, 0.37, 0.48) * size))
	var meshes := [crown, crown, crown, stem, cone, boulder]
	# Formes locales (sphère de diamètre 1, cylindres de rayon 1 et de hauteur 1) : boîtes des lots.
	var shapes := [AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE), AABB(Vector3(-1, -0.5, -1), Vector3(2, 1, 2))]
	var bounds := [shapes[0], shapes[0], shapes[0], shapes[1], shapes[1], shapes[0]]
	var materials := [leaves[0], leaves[1], leaves[2], trunk, leaves[0], stone]
	for key: Vector2i in sectors:
		var group := Node3D.new()
		group.name = "Bois_%d_%d" % [key.x, key.y]
		root.add_child(group)
		for kind in 6:
			var poses: Array = sectors[key][kind]
			if poses.is_empty():
				continue
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = meshes[kind]
			batch.instance_count = poses.size()
			batch.custom_aabb = Countryside.batch_bounds(bounds[kind], poses)
			for n in poses.size():
				batch.set_instance_transform(n, poses[n])
			var instance := MultiMeshInstance3D.new()
			instance.multimesh = batch
			instance.material_override = materials[kind]
			if kind == 5:
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			group.add_child(instance)


## Chaussées lissées : chaque rue ouverte devient un ruban cuit qui suit son axe, pavé dans le sens de
## la rue (abscisse curviligne continue d’une rue à celle qui la prolonge) ; chaque place devient une
## dalle à son contour. Les bordures suivent les bords sans cassure, s’ouvrent aux carrefours, aux
## seuils et se referment au bout des impasses. level est l’âge de la ville (niveau de l’Académie).
func road_network(paving: Node3D, masonry: Node3D, names: Array, level: int, doors: Array[Vector3]) -> void:
	for step: Callable in road_network_steps(paving, masonry, names, level, doors):
		step.call()


## Le même réseau en étapes courtes (une chaussée, une bordure…), pour le préparer sur plusieurs
## images hors de l’arbre quand un anneau s’ouvre (lot 3 de la ville v2).
func road_network_steps(paving: Node3D, masonry: Node3D, names: Array, level: int, doors: Array[Vector3]) -> Array[Callable]:
	var thresholds: Array[Vector2] = []
	for door in doors:
		thresholds.append(Vector2(door.x, door.z))
	var layers := _layers(names)
	var steps: Array[Callable] = [func() -> void:
		curb_runs.clear()
		age = Ages.age_of(level)]
	for name: String in names:
		if Layout.is_square(name):
			steps.append(_square_deck.bind(paving, name, layers[name]))
		else:
			steps.append(_ribbon.bind(paving, name, layers[name]))
	for name: String in names:
		steps.append(_curbs.bind(masonry, name, names, thresholds))
	steps.append(parvis.bind(masonry))
	steps.append(func() -> void:
		if Ages.spec(age)["lamps"]:
			_lamps(masonry, names)
		_furniture(masonry, names)
		if names.has("pont"):
			bridge(masonry))
	return steps


## Hauteur de chaque chaussée : les places, puis les rues larges et longues passent au-dessus des
## rues qui viennent s’y raccorder (aucun scintillement là où deux rubans se recouvrent).
static func _layers(names: Array) -> Dictionary:
	var order := names.duplicate()
	order.sort_custom(func(a: String, b: String) -> bool:
		return _layer_key(a) < _layer_key(b))
	var layers := {}
	for i in order.size():
		layers[order[i]] = DECK_HEIGHT + DECK_STEP * i
	return layers


static func _layer_key(name: String) -> float:
	if Layout.is_square(name):
		return 1000.0 + Layout.path_length(name)
	return Layout.street_width(name) * 100.0 + Layout.path_length(name)


## Ruban d’une rue, par tronçons d’environ 6 unités (la cuisson les range par secteur), avec ses joues.
func _ribbon(root: Node3D, name: String, height: float) -> void:
	var line := Layout.centerline(name)
	var side := Layout.normals(name)
	var arcs := Layout.arcs(name)
	var half := Layout.street_width(name) * 0.5
	var offset := Layout.arc_offset(name)
	var start := 0
	while start < line.size() - 1:
		var finish := mini(start + 12, line.size() - 1)
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(start, finish):
			var a := i
			var b := i + 1
			var la := line[a] + side[a] * half
			var ra := line[a] - side[a] * half
			var lb := line[b] + side[b] * half
			var rb := line[b] - side[b] * half
			var ua := offset + arcs[a]
			var ub := offset + arcs[b]
			# UV2.x porte la demi-largeur : le shader y lit les ornières, le caniveau et la grande avenue.
			_quad(tool, [Vector3(la.x, height, la.y), Vector3(lb.x, height, lb.y), Vector3(rb.x, height, rb.y),
				Vector3(ra.x, height, ra.y)], Vector3.UP, [Vector2(ua, half), Vector2(ub, half), Vector2(ub, -half),
				Vector2(ua, -half)], Vector2(half, 0))
			# Joues : le ruban ne laisse jamais voir le sol sous son bord, même au droit d’un seuil.
			for edge: Array in [[la, lb, side[a]], [rb, ra, -side[a]]]:
				var p: Vector2 = edge[0]
				var q: Vector2 = edge[1]
				var out: Vector2 = edge[2]
				_quad(tool, [Vector3(p.x, height, p.y), Vector3(p.x, -0.08, p.y), Vector3(q.x, -0.08, q.y),
					Vector3(q.x, height, q.y)], Vector3(out.x, 0, out.y), [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO],
					Vector2(half, 0))
		var piece := MeshInstance3D.new()
		piece.mesh = tool.commit()
		piece.material_override = street
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(piece)
		start = finish


## Dalle d’une place à son contour adouci, posée en diagonale (shader du parvis).
func _square_deck(root: Node3D, name: String, height: float) -> void:
	var ring := Layout.centerline(name)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var triangles := Geometry2D.triangulate_polygon(ring)
	for i in range(0, triangles.size(), 3):
		var a := ring[triangles[i]]
		var b := ring[triangles[i + 1]]
		var c := ring[triangles[i + 2]]
		# Face avant dans le sens horaire vu du ciel.
		var rising := Vector3(b.x - a.x, 0, b.y - a.y).cross(Vector3(c.x - a.x, 0, c.y - a.y)).y > 0.0
		var order: Array = [0, 2, 1] if rising else [0, 1, 2]
		for k: int in order:
			var p := ring[triangles[i + k]]
			tool.set_normal(Vector3.UP)
			tool.set_uv(p)
			tool.add_vertex(Vector3(p.x, height, p.y))
	var outward := _outward_sign(name)
	var side := Layout.normals(name)
	for i in ring.size():
		var p := ring[i]
		var q := ring[(i + 1) % ring.size()]
		var out := side[i] * outward
		var wall := [Vector3(p.x, height, p.y), Vector3(p.x, -0.08, p.y), Vector3(q.x, -0.08, q.y), Vector3(q.x, height, q.y)]
		if out.dot(Vector2(-(q - p).y, (q - p).x)) < 0.0:
			wall.reverse()
		_quad(tool, wall, Vector3(out.x, 0, out.y), [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	var piece := MeshInstance3D.new()
	piece.mesh = tool.commit()
	piece.material_override = forecourt if name == "parvis" else square
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(piece)


## Quadrilatère plan ; l’ordre des sommets est corrigé pour que la face regarde normal.
static func _quad(tool: SurfaceTool, corners: Array, normal: Vector3, uvs: Array, uv2 := Vector2.INF) -> void:
	var a: Vector3 = corners[0]
	var b: Vector3 = corners[1]
	var c: Vector3 = corners[2]
	var order := [0, 1, 2, 0, 2, 3]
	# Godot dessine la face avant dans le sens horaire vu de face.
	if (b - a).cross(c - a).dot(normal) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	for k: int in order:
		tool.set_normal(normal)
		tool.set_uv(uvs[k])
		if uv2 != Vector2.INF:
			tool.set_uv2(uv2)
		tool.add_vertex(corners[k])


## Signe qui tourne la normale de Layout.normals vers l’extérieur d’une place.
static func _outward_sign(name: String) -> float:
	var ring := Layout.centerline(name)
	var normal: Vector2 = Layout.normals(name)[0]
	return -1.0 if Geometry2D.is_point_in_polygon(ring[0] + normal * 0.1, ring) else 1.0


## Bords d’une chaussée : polylignes orientées et signe de leur normale extérieure, perp(t) = (t.y, −t.x).
## Une rue a deux bords et deux bouts, une place son contour.
static func _edges(name: String) -> Array:
	var line := Layout.centerline(name)
	var edges := []
	if Layout.is_square(name):
		var ring := PackedVector2Array(line)
		ring.append(line[0])
		edges.append([ring, _outward_sign(name)])
		return edges
	var side := Layout.normals(name)
	var half := Layout.street_width(name) * 0.5
	for sign: float in [1.0, -1.0]:
		var edge := PackedVector2Array()
		for i in line.size():
			edge.append(line[i] + side[i] * half * sign)
		edges.append([edge, sign])
	var last := line.size() - 1
	edges.append([PackedVector2Array([line[0] - side[0] * half, line[0] + side[0] * half]), 1.0])
	edges.append([PackedVector2Array([line[last] + side[last] * half, line[last] - side[last] * half]), 1.0])
	return edges


static func _perp(along: Vector2) -> Vector2:
	return Vector2(along.y, -along.x)


## Bordures d’une chaussée : ses bords, découpés par les chaussées ouvertes qui la croisent ou la
## prolongent et par les seuils des portes ; chaque morceau restant devient une pose continue.
func _curbs(root: Node3D, name: String, names: Array, thresholds: Array[Vector2]) -> void:
	var box := Layout.street_bounds(name).grow(0.3)
	var cutters: Array[PackedVector2Array] = []
	for other: String in names:
		if other != name and Layout.street_bounds(other).intersects(box):
			cutters.append(Layout.surface(other))
	for door in thresholds:
		if box.grow(Layout.CURB_GAP).has_point(door):
			var disc := PackedVector2Array()
			for i in 12:
				disc.append(door + Vector2.from_angle(TAU * i / 12.0) * Layout.CURB_GAP)
			cutters.append(disc)
	for edge: Array in _edges(name):
		var source: PackedVector2Array = edge[0]
		var parts: Array = [source]
		for cutter in cutters:
			var kept: Array = []
			for part: PackedVector2Array in parts:
				kept.append_array(Geometry2D.clip_polyline_with_polygon(part, cutter))
			parts = kept
		for part: PackedVector2Array in parts:
			if part.size() < 2:
				continue
			# Le découpage peut rendre un morceau à l’envers : on le remet dans le sens du bord.
			var probe := Layout.closest_on_line(part[0], source)
			var index := 1
			var nearest := INF
			for i in range(1, source.size()):
				var d := probe.distance_squared_to(Geometry2D.get_closest_point_to_segment(probe, source[i - 1], source[i]))
				if d < nearest:
					nearest = d
					index = i
			if (part[1] - part[0]).dot(source[index] - source[index - 1]) < 0.0:
				part.reverse()
			_curb_run(root, _resample(part, 0.36), float(edge[1]))


## Redécoupe une polyligne au pas donné (au plus).
static func _resample(points: PackedVector2Array, step: float) -> PackedVector2Array:
	var dense := PackedVector2Array([points[0]])
	for i in range(1, points.size()):
		var count := maxi(1, ceili(points[i - 1].distance_to(points[i]) / step))
		for k in range(1, count + 1):
			dense.append(points[i - 1].lerp(points[i], float(k) / count))
	return dense


## Pose continue de pierres de bordure le long d’une polyligne, en tronçons de quelques unités ; trois
## teintes alternent sans joint visible dans les courbes. Gabarit et teintes suivent l’âge : planches au
## hameau, moellons au village, pierre au bourg, pierre de taille puis pierre blanche.
func _curb_run(root: Node3D, run: PackedVector2Array, sign: float) -> void:
	var style := Ages.curb(age)
	var tones: Array = style["colors"]
	var top: float = style["top"]
	var half: float = style["half"]
	var length := 0.0
	for i in range(1, run.size()):
		length += run[i - 1].distance_to(run[i])
	if length < 0.06:
		return
	curb_runs.append(run)
	var outs := PackedVector2Array()
	for i in run.size():
		var along := (run[mini(i + 1, run.size() - 1)] - run[maxi(i - 1, 0)]).normalized()
		outs.append(_perp(along) * sign)
	var buffers: Array = []
	for k in tones.size():
		buffers.append([PackedVector3Array(), PackedVector3Array()])
	var stone := 0
	var span := 0.0
	var i := 0
	while i < run.size() - 1:
		var j := mini(i + 2, run.size() - 1)
		_stone(buffers[stone % tones.size()], run, outs, i, j, top, half)
		span += run[i].distance_to(run[j])
		stone += 1
		i = j
		if span > 6.0 or i >= run.size() - 1:
			for k in tones.size():
				var vertices: PackedVector3Array = buffers[k][0]
				if vertices.is_empty():
					continue
				var arrays := []
				arrays.resize(Mesh.ARRAY_MAX)
				arrays[Mesh.ARRAY_VERTEX] = vertices
				arrays[Mesh.ARRAY_NORMAL] = buffers[k][1]
				var mesh := ArrayMesh.new()
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				var piece := MeshInstance3D.new()
				piece.mesh = mesh
				piece.material_override = m._material(tones[k], false)
				piece.set_meta("curb", true)
				root.add_child(piece)
				buffers[k] = [PackedVector3Array(), PackedVector3Array()]
			span = 0.0


## Une pierre : dessus et deux joues le long des points from..to, têtes aux deux bouts.
static func _stone(buffer: Array, run: PackedVector2Array, outs: PackedVector2Array, from: int, to: int,
		top := 0.10, half := 0.065) -> void:
	var bottom := -0.035
	var vertices: PackedVector3Array = buffer[0]
	var normals: PackedVector3Array = buffer[1]
	buffer[0] = null
	buffer[1] = null
	for k in range(from, to):
		var ia := run[k] - outs[k] * half
		var xa := run[k] + outs[k] * half
		var ib := run[k + 1] - outs[k + 1] * half
		var xb := run[k + 1] + outs[k + 1] * half
		var o := (outs[k] + outs[k + 1]).normalized()
		_face(vertices, normals, Vector3(ia.x, top, ia.y), Vector3(xa.x, top, xa.y), Vector3(xb.x, top, xb.y),
			Vector3(ib.x, top, ib.y), Vector3.UP)
		_face(vertices, normals, Vector3(xa.x, top, xa.y), Vector3(xa.x, bottom, xa.y), Vector3(xb.x, bottom, xb.y),
			Vector3(xb.x, top, xb.y), Vector3(o.x, 0, o.y))
		_face(vertices, normals, Vector3(ia.x, top, ia.y), Vector3(ia.x, bottom, ia.y), Vector3(ib.x, bottom, ib.y),
			Vector3(ib.x, top, ib.y), Vector3(-o.x, 0, -o.y))
	for end: Array in [[from, -1.0], [to, 1.0]]:
		var k: int = end[0]
		var along := (run[mini(k + 1, run.size() - 1)] - run[maxi(k - 1, 0)]).normalized() * float(end[1])
		var ip := run[k] - outs[k] * half
		var xp := run[k] + outs[k] * half
		_face(vertices, normals, Vector3(ip.x, top, ip.y), Vector3(xp.x, top, xp.y), Vector3(xp.x, bottom, xp.y),
			Vector3(ip.x, bottom, ip.y), Vector3(along.x, 0, along.y))
	buffer[0] = vertices
	buffer[1] = normals


## Quadrilatère plan ajouté aux tableaux, tourné pour faire face à normal (sens horaire de face).
static func _face(vertices: PackedVector3Array, normals: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3,
		d: Vector3, normal: Vector3) -> void:
	if (b - a).cross(c - a).dot(normal) > 0.0:
		vertices.append_array(PackedVector3Array([a, c, b, a, d, c]))
	else:
		vertices.append_array(PackedVector3Array([a, b, c, a, c, d]))
	for n in 6:
		normals.append(normal)


## Réverbères des rues ouvertes (positions tirées du plan, au bord de la bordure).
## À la cité, un réverbère sur deux porte une bannière.
func _lamps(root: Node3D, names: Array) -> void:
	var banners: bool = Ages.spec(age)["banners"]
	var count := 0
	for spot: Array in Layout.lamp_spots():
		if names.has(spot[1]):
			lamp(root, spot[0].x, spot[0].y)
			if banners and count % 2 == 0:
				var p := Vector3(spot[0].x, 0, spot[0].y)
				m._box(root, p + Vector3(-0.03, 0.74, 0), Vector3(0.2, 0.025, 0.025), "#38444d")
				m._box(root, p + Vector3(-0.1, 0.57, 0), Vector3(0.02, 0.3, 0.13), Ages.BANNERS[(count >> 1) % Ages.BANNERS.size()])
			count += 1


## Mobilier des petites places ouvertes : puits, arbre, banc et lanterne.
func _furniture(root: Node3D, names: Array) -> void:
	for name: String in names:
		if not Layout.is_square(name):
			continue
		var place: Dictionary = Layout.STREETS[name]
		if place.has("well"):
			well(root, place["well"])
		if place.has("tree"):
			square_tree(root, place["tree"])
		if place.has("bench"):
			bench(root, place["bench"][0], place["bench"][1])
		if place.has("lantern"):
			lamp(root, place["lantern"].x, place["lantern"].y)


## Puits de place : margelle de pierre, eau sombre, deux montants, treuil et petit toit.
func well(root: Node3D, at: Vector2) -> void:
	var p := Vector3(at.x, 0.09, at.y)
	m._cylinder(root, p + Vector3.UP * 0.17, 0.31, 0.34, 0.34, "#a1958b", 10)
	m._cylinder(root, p + Vector3.UP * 0.345, 0.33, 0.33, 0.04, "#b9ad97", 10)
	m._cylinder(root, p + Vector3.UP * 0.33, 0.24, 0.24, 0.02, WATER, 10)
	for side: float in [-1, 1]:
		m._box(root, p + Vector3(side * 0.27, 0.62, 0), Vector3(0.06, 0.62, 0.06), "#6b4f3d")
	m._cylinder(root, p + Vector3(0, 0.78, 0), 0.05, 0.05, 0.52, "#a28461", 7).rotation.z = PI * 0.5
	m._box(root, p + Vector3(0, 0.62, 0), Vector3(0.12, 0.13, 0.12), "#8a6a4e")
	for side: float in [-1, 1]:
		var roof: MeshInstance3D = m._box(root, p + Vector3(0, 1.0, side * 0.13), Vector3(0.72, 0.045, 0.32), "#984630")
		roof.rotation.x = side * 0.62


## Tilleul de place : tronc et trois houppiers dans les feuillages de la scène.
func square_tree(root: Node3D, at: Vector2) -> void:
	var p := Vector3(at.x, 0.09, at.y)
	m._cylinder(root, p + Vector3.UP * 0.12, 0.22, 0.25, 0.08, "#a1958b", 8)
	m._cylinder(root, p + Vector3.UP * 0.55, 0.06, 0.1, 1.1, "#665651", 7)
	m._solid(root, p + Vector3(-0.08, 1.25, 0), Vector3(0.95, 0.85, 0.9), "#426957", 7)
	m._solid(root, p + Vector3(0.16, 1.5, -0.05), Vector3(0.75, 0.7, 0.72), "#5c7a62", 7)
	m._solid(root, p + Vector3(-0.14, 1.48, 0.12), Vector3(0.62, 0.55, 0.6), "#4d6c61", 7)


## Banc de bois sur pieds de pierre, tourné de yaw degrés.
func bench(root: Node3D, at: Vector2, yaw: float) -> void:
	var seat := Node3D.new()
	seat.position = Vector3(at.x, 0.09, at.y)
	seat.rotation.y = deg_to_rad(yaw)
	root.add_child(seat)
	for side: float in [-1, 1]:
		m._box(seat, Vector3(side * 0.3, 0.1, 0), Vector3(0.08, 0.2, 0.22), "#a1958b")
	m._box(seat, Vector3(0, 0.22, 0), Vector3(0.8, 0.05, 0.26), "#a28461")
	m._box(seat, Vector3(0, 0.38, -0.12), Vector3(0.8, 0.16, 0.04), "#8a6a4e")


## Seuil en pierre entre la porte et le bord de la chaussée, tourné comme la façade.
func threshold_slab(root: Node3D, id: String) -> void:
	var door := Layout.threshold(id)
	var side := Layout.facing(id)
	var center := door - Vector3(side.x, 0, side.y) * 0.17
	var slab: MeshInstance3D = m._box(root, center + Vector3.UP * 0.035, Vector3(0.62, 0.07, 0.40), THRESHOLD_STONE)
	slab.rotation.y = Layout.yaw(id)
	slab.set_meta("threshold", id)


## Parvis des Veilleurs : trois marches au perron, jardinières, bannières et lanternes d’angle.
func parvis(root: Node3D) -> void:
	for step: Vector3 in Layout.STEPS:
		m._box(root, step, Layout.STEP_SIZE, "#b9ad9c").set_meta("step", true)
	for side: float in [-1, 1]:
		for i in 5:
			var x := side * (0.93 + i * 0.39)
			m._box(root, Vector3(x, 0.17, -1.69), Vector3(0.38, 0.31, 0.31), "#8f8985")
			m._box(root, Vector3(x, 0.33, -1.68), Vector3(0.40, 0.062, 0.36), "#b9ae98")
			for j in 2:
				m._solid(root, Vector3(x + j * 0.09, 0.36, -1.99), Vector3(0.41, 0.36, 0.33), "#526c61", 7)
				m._solid(root, Vector3(x + j * 0.11, 0.57, -1.98), Vector3(0.08, 0.15, 0.07), "#a78eae", 6)
		var x := side * 2.56
		m._cylinder(root, Vector3(x, 0.68, -1.71), 0.034, 0.058, 1.30, "#725c53", 8)
		m._box(root, Vector3(x + side * 0.17, 1.29, -1.71), Vector3(0.4, 0.055, 0.06), "#b7a079")
		m._box(root, Vector3(x + side * 0.24, 1.04, -1.71), Vector3(0.27, 0.44, 0.036), "#627d87")
		m._box(root, Vector3(x + side * 0.24, 0.92, -1.68), Vector3(0.10, 0.10, 0.018), "#e9c07d").rotation.z = 0.785
	for x: float in [-2.81, 2.81]:
		lamp(root, x, 1.79)


## Pont de la grande rue : tablier horizontal, parapets, piles et culées sur chaque berge.
func bridge(root: Node3D) -> void:
	var span: float = Layout.BRIDGE_PIERS[2] - Layout.BRIDGE_PIERS[0] + 0.09
	for side: float in [-1, 1]:
		var x := side * 0.94
		m._box(root, Vector3(x, 0.23, Layout.BRIDGE.z), Vector3(0.18, 0.45, span), "#8e8984").set_meta("parapet", true)
		m._box(root, Vector3(x, 0.49, Layout.BRIDGE.z), Vector3(0.25, 0.095, span), "#b9aa96").set_meta("parapet", true)
		for z: float in Layout.BRIDGE_PIERS:
			m._box(root, Vector3(x, -0.02, z), Vector3(0.39, 1.38, 0.40), "#a1958b").set_meta("pier", true)
			m._box(root, Vector3(x, 0.7, z), Vector3(0.44, 0.12, 0.43), "#c3b39a")
	# Les culées retiennent la berge sous le tablier, de part et d’autre du lit.
	for z: float in [Layout.BRIDGE_PIERS[0] - 0.35, Layout.BRIDGE_PIERS[2] + 0.35]:
		m._box(root, Vector3(0, -0.36, z), Vector3(2.12, 0.62, 0.72), "#9a8f86").set_meta("abutment", true)
	lamp(root, -0.98, 23.42)
	lamp(root, 0.98, 30.18)


func lamp(root: Node3D, x: float, z: float) -> void:
	var p := Vector3(x, 0, z)
	m._cylinder(root, p + Vector3.UP * 0.13, 0.105, 0.15, 0.26, "#8d8279", 8)
	m._cylinder(root, p + Vector3.UP * 0.54, 0.044, 0.061, 0.9, "#594e52", 8)
	m._box(root, p + Vector3(0.095, 0.92, 0), Vector3(0.25, 0.055, 0.06), "#5d5050")
	p.x += 0.18
	m._cylinder(root, p + Vector3.UP * 0.78, 0.118, 0.074, 0.20, "#ffcc7c", 4, true).rotation.y = PI / 4
	m._cylinder(root, p + Vector3.UP * 0.915, 0.036, 0.16, 0.095, "#524e5b", 4).rotation.y = PI / 4
	m._cylinder(root, p + Vector3.UP * 0.66, 0.108, 0.053, 0.055, "#605256", 4).rotation.y = PI / 4


## Regroupe toutes les pièces d’un nœud par secteur de 10 unités et par matériau.
static func bake_sectors(root: Node3D, sector := SECTOR_SIZE) -> void:
	var cells := {}
	_gather(root, Transform3D.IDENTITY, cells, sector)
	for child in root.get_children():
		root.remove_child(child)
		child.free()
	for cell: Vector2i in cells:
		var group := Node3D.new()
		group.name = "Secteur_%d_%d" % [cell.x, cell.y]
		root.add_child(group)
		var masonry := ArrayMesh.new()
		var ornaments := ArrayMesh.new()
		for tool: SurfaceTool in cells[cell].values():
			tool.commit(masonry if tool.get_meta("casts_shadow") else ornaments)
		for mesh in [masonry, ornaments]:
			if mesh.get_surface_count() == 0:
				continue
			var instance := MeshInstance3D.new()
			instance.mesh = mesh
			if mesh == ornaments:
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			group.add_child(instance)


static func _gather(parent: Node3D, from_root: Transform3D, cells: Dictionary, sector: float) -> void:
	for part: Node in parent.get_children():
		if not part is Node3D:
			continue
		var pose: Transform3D = from_root * (part as Node3D).transform
		if not part is MeshInstance3D or (part as MeshInstance3D).material_override == null:
			_gather(part, pose, cells, sector)
			continue
		var piece := part as MeshInstance3D
		var mid := pose * piece.mesh.get_aabb().get_center()
		var cell := Vector2i(floori(mid.x / sector), floori(mid.z / sector))
		if not cells.has(cell):
			cells[cell] = {}
		var shade := piece.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var key := piece.material_override.get_instance_id() * 2 + int(shade)
		if not cells[cell].has(key):
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			tool.set_material(piece.material_override)
			tool.set_meta("casts_shadow", shade)
			cells[cell][key] = tool
		(cells[cell][key] as SurfaceTool).append_from(piece.mesh, 0, pose)
