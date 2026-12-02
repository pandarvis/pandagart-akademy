extends RefCounted
## Relief, rivière, bois, chaussées et maçonnerie de rue du bourg des Lanternes.
## Porté de ville/paysage.gd : les rues sont des rectangles centimétriques fusionnés en une chaussée
## continue dont seules les arêtes extérieures reçoivent une bordure, interrompue aux seuils.

const Layout = preload("res://scripts/city_layout.gd")
const PAVING = preload("res://scripts/city_paving.gdshader")
const SECTOR_SIZE := 10.0
const WOODS_SECTOR := 32.0
# Le même lit relie les cultures, le quai de l’Estacade et le pont des Hauts.
const RIVER := [Vector2(-54, -110), Vector2(-39, -69), Vector2(-27, -43), Vector2(-23, -34),
	Vector2(-21.8, -25), Vector2(-24.4, -15), Vector2(-27.3, -4), Vector2(-26.1, 8),
	Vector2(-26.6, 17), Vector2(-23.3, 22.9), Vector2(-16, 25.9), Vector2(-8, 25.1),
	Vector2(0, 26.8), Vector2(7.5, 28), Vector2(16.5, 26), Vector2(24, 25.4),
	Vector2(35, 28.7), Vector2(51, 26.1), Vector2(72, 32), Vector2(145, 42)]
const WATER := "#426e76"
const CURB := ["#aba298", "#a59d93", "#b6ab98"]
const THRESHOLD_STONE := "#b9ad97"

var m: Control
var street := ShaderMaterial.new()
var square := ShaderMaterial.new()


func _init(stage: Control) -> void:
	m = stage
	street.shader = PAVING
	square.shader = PAVING
	square.set_shader_parameter("parvis", true)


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


static func _elevation(x: float, z: float, distance: float) -> float:
	var edge := maxf(absf(x) - 24.4, maxf(-z - 35.3, z - 38.5))
	var hill := smoothstep(0.5, 11.0, edge)
	var undulation := 1.65 + 0.86 * sin(x * 0.21 + z * 0.13) + 0.79 * cos(z * 0.31 - x * 0.095)
	undulation += smoothstep(7.0, 32.0, edge) * (3.1 + 2.55 * sin(z * 0.13) + 2.35 * cos(x * 0.17))
	return lerpf(-0.87, hill * undulation - 0.065, smoothstep(0.83, 2.4, distance))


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
	var water := Node3D.new()
	water.name = "Riviere"
	root.add_child(water)
	for i in range(1, RIVER.size()):
		var a: Vector2 = RIVER[i - 1]
		var b: Vector2 = RIVER[i]
		var mid := (a + b) * 0.5
		var bed: MeshInstance3D = m._box(water, Vector3(mid.x, -0.42, mid.y), Vector3(4.5, 0.04, a.distance_to(b) + 0.72), WATER)
		bed.rotation.y = atan2(b.x - a.x, b.y - a.y)
		bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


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
	for i in 920:
		var x := rng.randf_range(-48, 48)
		var z := rng.randf_range(-57, 57)
		var h := rng.randf_range(1.4, 3.8)
		var shade := rng.randi_range(0, 4)
		var p := Vector2(x, z)
		if river_distance(p) < 2.4:
			continue
		var reserve := absf(x) < 3.1 and z > -7 and z < 37
		for area in reserved:
			if area.has_point(p):
				reserve = true
				break
		if reserve:
			continue
		var clump := sin(x * 0.23 + z * 0.35) + cos(z * 0.31 - x * 0.17)
		if clump < -0.25 or (absf(x) < 23.5 and z > -32 and z < 36 and clump < 0.88):
			continue
		# Les silhouettes proches du bourg sont feuillues, les conifères marquent les crêtes.
		tree.call(Vector3(x, height_at(x, z), z), h, clump > 0.49, shade)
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
			if absf(p.x) < 1.5 and absf(p.y - Layout.BRIDGE.z) < 3:
				continue
			var y := height_at(p.x, p.y)
			if y > -0.48:
				place.call(5, Vector3(p.x, maxf(y, -0.39), p.y), Basis.from_scale(Vector3(0.41, 0.37, 0.48) * size))
	var meshes := [crown, crown, crown, stem, cone, boulder]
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
			for n in poses.size():
				batch.set_instance_transform(n, poses[n])
			var instance := MultiMeshInstance3D.new()
			instance.multimesh = batch
			instance.material_override = materials[kind]
			if kind == 5:
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			group.add_child(instance)


## Chaussée continue : la grille des arêtes de tous les rectangles ouverts est fusionnée en dalles.
func road_network(paving: Node3D, masonry: Node3D, names: Array, level: int, doors: Array[Vector3]) -> void:
	var paths: Array = []
	for name: String in names:
		paths.append([Layout.STREETS[name][0], Layout.STREETS[name][2]])
	var xs: Array[int] = []
	var zs: Array[int] = []
	for row: Array in paths:
		var r: Rect2 = row[0]
		for v in [roundi(r.position.x * 100), roundi(r.end.x * 100)]:
			if not xs.has(v):
				xs.append(v)
		for v in [roundi(r.position.y * 100), roundi(r.end.y * 100)]:
			if not zs.has(v):
				zs.append(v)
	xs.sort()
	zs.sort()
	var cells := {}
	for j in zs.size() - 1:
		for i in xs.size() - 1:
			var mid := Vector2(xs[i] + xs[i + 1], zs[j] + zs[j + 1]) * 0.005
			var kind := 0
			for row: Array in paths:
				if (row[0] as Rect2).has_point(mid):
					kind = maxi(kind, row[1])
			if kind:
				cells[Vector2i(i, j)] = kind
	var used := {}
	for cell: Vector2i in cells:
		if used.has(cell):
			continue
		var end_x := cell.x + 1
		while cells.get(Vector2i(end_x, cell.y), 0) == cells[cell] and not used.has(Vector2i(end_x, cell.y)):
			end_x += 1
		var end_z := cell.y
		var extend := true
		while extend:
			for i in range(cell.x, end_x):
				if cells.get(Vector2i(i, end_z), 0) != cells[cell] or used.has(Vector2i(i, end_z)):
					extend = false
					break
			if extend:
				for i in range(cell.x, end_x):
					used[Vector2i(i, end_z)] = true
				end_z += 1
		_deck(paving, xs[cell.x] * 0.01, zs[cell.y] * 0.01, (xs[end_x] - xs[cell.x]) * 0.01,
			(zs[end_z] - zs[cell.y]) * 0.01, cells[cell])
	# Bordures : seules les arêtes entre chaussée et terrain, interrompues aux seuils.
	for horizontal: bool in [true, false]:
		var across: Array[int] = xs if horizontal else zs
		var along: Array[int] = zs if horizontal else xs
		for j in along.size():
			var run := -1
			for i in across.size():
				var p := Vector2i(i, j) if horizontal else Vector2i(j, i)
				var previous := p - (Vector2i.DOWN if horizontal else Vector2i.RIGHT)
				var exposed := cells.has(p) != cells.has(previous)
				if exposed and run < 0:
					run = i
				if not exposed and run >= 0:
					_curb(masonry, along[j] * 0.01, across[run] * 0.01, across[i] * 0.01, horizontal, doors)
					run = -1
	parvis(masonry)
	_lamps(masonry, level)
	if names.has("pont"):
		bridge(masonry)


func _deck(root: Node3D, x: float, z: float, w: float, d: float, kind: int) -> void:
	var nx := ceili(w / 7.8)
	var nz := ceili(d / 7.8)
	for i in nx:
		for j in nz:
			var size := Vector3(w / nx, 0.13, d / nz)
			var pos := Vector3(x + (i + 0.5) * size.x, -0.012, z + (j + 0.5) * size.z)
			var part: MeshInstance3D = m._box(root, pos, size, "#958981")
			part.material_override = square if kind == 2 else street


## Positions des interruptions de bordure sur une arête : seuils des portes ouvertes.
static func curb_gaps(fixed: float, horizontal: bool, doors: Array[Vector3]) -> Array[float]:
	var gaps: Array[float] = []
	for door in doors:
		var across := door.z if horizontal else door.x
		if absf(across - fixed) < 0.32:
			gaps.append(door.x if horizontal else door.z)
	gaps.sort()
	return gaps


func _curb(root: Node3D, fixed: float, a: float, b: float, horizontal: bool, doors: Array[Vector3]) -> void:
	if b - a < 0.08:
		return
	var cursor := a
	for center in curb_gaps(fixed, horizontal, doors):
		if center + Layout.CURB_GAP <= cursor or center - Layout.CURB_GAP >= b:
			continue
		_curb_stones(root, fixed, cursor, center - Layout.CURB_GAP, horizontal)
		cursor = maxf(cursor, center + Layout.CURB_GAP)
	_curb_stones(root, fixed, cursor, b, horizontal)


func _curb_stones(root: Node3D, fixed: float, a: float, b: float, horizontal: bool) -> void:
	if b - a < 0.08:
		return
	var count := ceili((b - a) / 1.44)
	for i in count:
		var length := (b - a) / count
		var u := a + (i + 0.5) * length
		var p := Vector3(u, 0.057, fixed) if horizontal else Vector3(fixed, 0.057, u)
		var size := Vector3(length - 0.017, 0.087, 0.13) if horizontal else Vector3(0.13, 0.087, length - 0.017)
		var stone: MeshInstance3D = m._box(root, p, size, CURB[i % 3])
		stone.set_meta("curb", true)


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


func _lamps(root: Node3D, level: int) -> void:
	for p: Vector2 in [Vector2(-3.49, 4.53), Vector2(3.49, 6.05)]:
		lamp(root, p.x, p.y)
	var by_rank := {
		2: [Vector2(-10.9, 6.12), Vector2(6.6, 4.45), Vector2(10.21, 2.15), Vector2(17.55, 7.94)],
		3: [Vector2(-16.93, 6.21), Vector2(-15.1, 13.9), Vector2(-21.61, 19.11), Vector2(-0.99, 13.89), Vector2(12.99, 12.1)],
		4: [Vector2(-6.91, -8.85), Vector2(14.56, -15.08), Vector2(3.8, -8.81)],
	}
	for rank: int in by_rank:
		if rank <= level:
			for p: Vector2 in by_rank[rank]:
				lamp(root, p.x, p.y)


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
