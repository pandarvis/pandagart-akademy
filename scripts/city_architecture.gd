extends RefCounted
## Geometry for the public spaces and larger landmarks of the city.

const Layout = preload("res://scripts/city_layout.gd")
const STONE := "#a39b90"
const CUT_STONE := "#8a8a88"
const PALE_STONE := "#b6ac9a"
const DARK_STONE := "#676a72"
const SLATE := "#354157"
const SLATE_EDGE := "#526079"
const BRONZE := "#b58d60"
const AMBER := "#f3be75"
const SEA_GLASS := "#8dddc9"

const ACADEMY_OUTLINE := [
	AABB(Vector3(-2.45, 0, -1.55), Vector3(5.0, 0.9, 3.65)),
	AABB(Vector3(-1.9, 0.65, -1.6), Vector3(3.85, 2.8, 2.53)),
	AABB(Vector3(-0.84, 1.15, -0.85), Vector3(1.68, 2.95, 2.15)),
	AABB(Vector3(-2.15, 0.60, -0.92), Vector3(1.14, 3.20, 1.30)),
	AABB(Vector3(0.65, 0.60, -1.47), Vector3(1.40, 4.78, 1.43)),
	AABB(Vector3(-0.94, 0.65, 0.78), Vector3(1.88, 1.52, 0.95)),
]
const SHOP_OUTLINE := [
	AABB(Vector3(-0.93, 0, -0.67), Vector3(1.82, 1.55, 1.55)),
	AABB(Vector3(0.26, 0, -0.64), Vector3(0.80, 1.94, 1.44)),
]
const TRADER_POSITION := Vector3(-1.44, -0.03, 3.06) * Layout.SPACING
const TRADER_OUTLINE := [AABB(Vector3(-0.48, 0, -0.67), Vector3(0.97, 1.92, 1.54))]

var _stage: Control


func _init(stage: Control) -> void:
	_stage = stage


func academy(root: Node3D) -> void:
	var stonework := Node3D.new()
	stonework.name = "Chateau"
	root.add_child(stonework)
	_stage._box(stonework, Vector3(0, 0.08, -0.06), Vector3(4.88, 0.64, 3.44), DARK_STONE)
	_stage._box(stonework, Vector3(0, 0.42, -0.06), Vector3(4.98, 0.12, 3.53), CUT_STONE)
	for x in [-2.1, -1.66, 1.66, 2.1]:
		_stage._box(stonework, Vector3(x, 0.28, 1.70), Vector3(0.13, 0.53, 0.20), CUT_STONE)
	for index in 7:
		_stage._box(stonework, Vector3(0, 0.09 + index * 0.059, 2.04 - index * 0.105),
			Vector3(1.24 - index * 0.035, 0.115, 0.32), PALE_STONE if index % 2 == 0 else CUT_STONE)
	for side: float in [-1.0, 1.0]:
		_stage._box(stonework, Vector3(side * 1.57, 0.57, 1.70), Vector3(1.67, 0.23, 0.15), CUT_STONE)
		for index in 4:
			_stage._box(stonework, Vector3(side * (0.85 + index * 0.42), 0.75, 1.70),
				Vector3(0.21, 0.22, 0.17), PALE_STONE)

	_hall(stonework)
	_tower(stonework, Vector3(-1.62, 0.48, -0.28), 0.49, 2.29, 0.98)
	_tower(stonework, Vector3(1.34, 0.48, -0.79), 0.55, 3.17, 1.48)
	var spire := _stage._cylinder(stonework, Vector3(-0.59, 3.70, -0.95),
		0.015, 0.27, 0.95, SLATE, 12) as MeshInstance3D
	_stage._solid(stonework, spire.position + Vector3.UP * 0.50, Vector3.ONE * 0.11, BRONZE, 10)
	_gatehouse(stonework)
	_bake(stonework)
	_stage._window_light(root, Vector3(0.12, 1.08, 1.92), AMBER, 0.63)
	_stage._window_light(root, Vector3(0.35, 2.56, 1.00), "#efc59a", 0.29)


func _hall(root: Node3D) -> void:
	_stage._box(root, Vector3(0, 1.46, -0.40), Vector3(3.24, 1.99, 1.99), STONE)
	_stage._roof(root, Vector3(0, 2.47, -0.39), 3.38, 2.17, 0.76, SLATE, CUT_STONE)
	_stage._box(root, Vector3(0, 2.50, -0.48), Vector3(1.58, 1.22, 1.71), CUT_STONE)
	_stage._roof(root, Vector3(0, 3.11, -0.40), 1.80, 1.85, 0.96, SLATE, STONE)
	for floor_height: float in [0.57, 1.38, 2.36]:
		_stage._box(root, Vector3(0, floor_height, -0.40), Vector3(3.35, 0.105, 2.10), PALE_STONE)
	for x: float in [-1.39, -0.76, 0.76, 1.39]:
		_stage._box(root, Vector3(x, 1.42, 0.66), Vector3(0.15, 1.78, 0.17), PALE_STONE)
	for x: float in [-1.06, 1.06]:
		_lancet(root, Vector3(x, 1.96, 0.65), 0.29, 0.66, AMBER)
		_lancet(root, Vector3(x, 1.10, 0.65), 0.24, 0.48, "#d9ab7e")
	for x: float in [-0.46, 0.0, 0.46]:
		_lancet(root, Vector3(x, 2.81, 0.43), 0.23, 0.44, "#dccd92")
	var rose := _stage._cylinder(root, Vector3(0, 3.27, 0.72), 0.25, 0.25, 0.07, DARK_STONE, 16) as MeshInstance3D
	rose.rotation.x = PI / 2
	var glass := _stage._cylinder(root, Vector3(0, 3.27, 0.765), 0.195, 0.195, 0.026, "#c6b4e2", 16, true) as MeshInstance3D
	glass.rotation.x = PI / 2
	for ray in 6:
		var angle := float(ray) * PI / 3.0
		var spoke := _stage._box(root, Vector3(0, 3.27, 0.785), Vector3(0.023, 0.39, 0.012), "#615574") as MeshInstance3D
		spoke.rotation.z = angle
	var side := _anchor(root, Vector3(1.645, 0, -0.40), PI / 2)
	for x: float in [-0.65, 0.0, 0.65]:
		_lancet(side, Vector3(x, 1.90, 0), 0.27, 0.55, "#dbad83")
		_lancet(side, Vector3(x, 1.05, 0), 0.25, 0.41, "#c99b75")


func _tower(root: Node3D, base: Vector3, radius: float, height: float, roof_height: float) -> void:
	var tower := _anchor(root, base)
	_stage._cylinder(tower, Vector3.UP * height * 0.5, radius, radius * 1.14, height, CUT_STONE, 16)
	for fraction: float in [0.09, 0.38, 0.65, 0.95]:
		_stage._cylinder(tower, Vector3.UP * height * fraction, radius * 1.13, radius * 1.15, 0.085, PALE_STONE, 16)
	_stage._cylinder(tower, Vector3.UP * (height + 0.03), radius * 1.21, radius * 1.19, 0.14, SLATE_EDGE, 16)
	_stage._cylinder(tower, Vector3.UP * (height + roof_height * 0.5 + 0.08),
		0.016, radius * 1.27, roof_height, SLATE, 16)
	_stage._cylinder(tower, Vector3.UP * (height + roof_height * 0.20),
		radius * 0.94, radius * 1.0, 0.047, SLATE_EDGE, 16)
	var tip := height + roof_height + 0.08
	_stage._cylinder(tower, Vector3.UP * (tip + 0.10), 0.025, 0.035, 0.22, BRONZE, 10)
	_stage._solid(tower, Vector3.UP * (tip + 0.20), Vector3.ONE * 0.09, BRONZE, 10)
	for angle: float in [-0.86, 0.20, 1.23]:
		var facade := _anchor(tower, Vector3(sin(angle), 0, cos(angle)) * (radius + 0.026), angle)
		for floor_height: float in [0.28, 0.54, 0.80]:
			_lancet(facade, Vector3.UP * height * floor_height, 0.164, 0.34,
				"#b9b9df" if floor_height > 0.75 else AMBER)


func _gatehouse(root: Node3D) -> void:
	_stage._box(root, Vector3(0, 0.96, 0.99), Vector3(1.61, 0.98, 0.83), STONE)
	_stage._roof(root, Vector3(0, 1.46, 1.04), 1.82, 1.10, 0.64, SLATE, STONE)
	_lancet(root, Vector3(0, 0.97, 1.43), 0.57, 0.91, "#4c4050", false)
	_lancet(root, Vector3(0, 0.98, 1.477), 0.36, 0.65, AMBER)
	_lancet(root, Vector3(0, 1.72, 1.58), 0.19, 0.30, "#c4b9e6")
	for x: float in [-0.64, 0.64]:
		_stage._box(root, Vector3(x, 0.96, 1.49), Vector3(0.145, 0.96, 0.17), PALE_STONE)
		_stage._banner(root, Vector3(x, 1.11, 1.59), "#65406d")
	for x: float in [-0.42, 0.42]:
		_stage._solid(root, Vector3(x, 1.08, 1.53), Vector3(0.081, 0.113, 0.080), AMBER, 8, true)


func square(root: Node3D, origin: Vector3) -> void:
	var court := _anchor(root, origin)
	court.name = "PlaceDesVeilleurs"
	_stage._cylinder(court, Vector3(0, 0.004, 0), 1.72, 1.75, 0.135, CUT_STONE, 36)
	_stage._cylinder(court, Vector3(0, 0.068, 0), 1.60, 1.60, 0.025, "#7c777a", 36)
	for ring in 4:
		var radius := 0.60 + ring * 0.286
		var stones := 12 + ring * 5
		for i in stones:
			var angle := TAU * (float(i) + (0.5 if ring % 2 else 0.0)) / stones
			var tile := _stage._box(court, Vector3(sin(angle) * radius, 0.079, cos(angle) * radius),
				Vector3(TAU * radius / stones * 0.87, 0.027, 0.25),
				["#99918a", "#8e8991", "#9c9491", "#8d8583"][(i * 7 + ring * 5) % 4]) as MeshInstance3D
			tile.rotation.y = angle
	_stage._cylinder(court, Vector3.UP * 0.17, 0.61, 0.69, 0.15, PALE_STONE, 20)
	_stage._cylinder(court, Vector3.UP * 0.32, 0.54, 0.58, 0.22, CUT_STONE, 20)
	_stage._cylinder(court, Vector3.UP * 0.433, 0.48, 0.52, 0.027, "#529891", 20, true)
	_torus(court, Vector3.UP * 0.43, 0.48, 0.57, PALE_STONE, false)
	_torus(court, Vector3.UP * 0.448, 0.27, 0.288, SEA_GLASS, true)
	_stage._cylinder(court, Vector3.UP * 0.53, 0.12, 0.20, 0.26, DARK_STONE, 12)
	_stage._cylinder(court, Vector3.UP * 0.68, 0.28, 0.14, 0.15, PALE_STONE, 16)
	_stage._cylinder(court, Vector3.UP * 0.756, 0.222, 0.222, 0.026, "#75beb5", 16, true)
	for x: float in [-1.59, 1.59]:
		var bench := _anchor(court, Vector3(x, 0.096, 0.16), -signf(x) * PI * 0.40)
		_stage._box(bench, Vector3(0, 0.15, 0), Vector3(0.61, 0.09, 0.21), PALE_STONE)
		for offset: float in [-0.22, 0.22]:
			_stage._box(bench, Vector3(offset, 0.06, 0), Vector3(0.12, 0.15, 0.18), DARK_STONE)
	_bake(court)
	_stage._crystal(court, Vector3.UP * 1.02, SEA_GLASS, 0.33)
	_stage._window_light(court, Vector3.UP * 1.03, SEA_GLASS, 0.29)


func shops(root: Node3D) -> void:
	var block := Node3D.new()
	block.name = "RueDesOndes"
	root.add_child(block)
	_shop(_anchor(block, Vector3(-0.41, 0, -0.02), -0.14), 0.95, 1.41, "#a88979", "#5b4359", "#904d64")
	_shop(_anchor(block, Vector3(0.47, 0, 0.06), -0.23), 0.91, 1.73, "#84958a", "#344554", "#327a78")
	_bake(block)
	_stage._window_light(root, Vector3(0, 0.69, 0.89), AMBER, 0.43)


func trader(root: Node3D) -> void:
	var counter := _anchor(root, TRADER_POSITION, 0.21)
	counter.name = "ComptoirDesCaravanes"
	_shop(counter, 0.75, 1.49, "#a38974", "#544a64", "#9c5d57")
	_bake(counter)
	_stage._window_light(counter, Vector3(0, 0.60, 0.95), AMBER, 0.32)


func conservatory(root: Node3D) -> void:
	var ironwork := Node3D.new()
	ironwork.name = "Verriere"
	root.add_child(ironwork)
	_stage._box(ironwork, Vector3(0, 0.12, 0), Vector3(1.82, 0.23, 1.77), CUT_STONE)
	_stage._box(ironwork, Vector3(0, 0.42, 0), Vector3(1.49, 0.60, 1.46), "#46736c")
	_stage._box(ironwork, Vector3(0, 0.29, 0), Vector3(1.59, 0.095, 1.58), BRONZE)
	_stage._box(ironwork, Vector3(0, 0.70, 0), Vector3(1.58, 0.085, 1.53), BRONZE)
	for index in 10:
		var angle := PI * (index + 0.5) / 10.0
		var panel := _stage._box(ironwork, Vector3(0.76 * cos(angle), 0.69 + 0.77 * sin(angle), 0),
			Vector3(0.25, 0.046, 1.38), ["#587d79", "#477777", "#5b8e84"][index % 3]) as MeshInstance3D
		panel.rotation.z = angle + PI * 0.5
		for z: float in [-0.73, 0.0, 0.73]:
			var rib := _stage._box(ironwork, panel.position + Vector3(0.025 * cos(angle), 0.024 * sin(angle), z),
				Vector3(0.254, 0.050, 0.039), BRONZE) as MeshInstance3D
			rib.rotation.z = panel.rotation.z
	var glass_end := _stage._cylinder(ironwork, Vector3(0, 0.695, 0.68), 0.735, 0.735, 0.073, "#4b7676", 20) as MeshInstance3D
	glass_end.rotation.x = PI / 2
	_lancet(ironwork, Vector3(0, 0.80, 0.765), 0.37, 0.96, "#94d2ba")
	for x: float in [-0.47, 0.47]:
		_lancet(ironwork, Vector3(x, 0.57, 0.755), 0.24, 0.48, "#8abbac")
	var side := _anchor(ironwork, Vector3(0.759, 0, 0), PI / 2)
	for x: float in [-0.47, 0.0, 0.47]:
		_lancet(side, Vector3(x, 0.50, 0), 0.24, 0.35, "#78ad9f")
	_bake(ironwork)
	_stage._window_light(root, Vector3(0.15, 0.63, 0.94), SEA_GLASS, 0.31)


func stall(root: Node3D, origin: Vector3, angle: float, cloth: String) -> void:
	var stand := _anchor(root, origin, angle)
	for x: float in [-0.40, 0.40]:
		for depth: float in [-0.25, 0.23]:
			_stage._box(stand, Vector3(x, 0.49, depth), Vector3(0.065, 0.98, 0.065), "#624e52")
	_stage._box(stand, Vector3(0, 0.38, 0.10), Vector3(0.87, 0.27, 0.44), "#846b5b")
	_stage._box(stand, Vector3(0, 0.54, 0.10), Vector3(0.96, 0.075, 0.49), "#b08b69")
	_awning(stand, Vector3(0, 1.02, -0.33), 1.02, 0.73, cloth)
	for index in 3:
		_stage._solid(stand, Vector3(-0.30 + index * 0.26, 0.63, 0.15),
			Vector3(0.16, 0.17, 0.18), ["#d5b67b", "#88bfb3", "#c3889c"][index], 10)
	_bake(stand)


func _shop(root: Node3D, width: float, height: float, plaster: String, roof: String, cloth: String) -> void:
	_stage._box(root, Vector3(0, 0.06, 0.03), Vector3(width + 0.06, 0.14, 1.31), CUT_STONE)
	_stage._box(root, Vector3(0, height * 0.5, 0), Vector3(width, height, 1.02), plaster)
	_stage._box(root, Vector3(0, height - 0.25, 0.11), Vector3(width + 0.07, 0.46, 1.00), plaster)
	_stage._roof(root, Vector3(0, height, 0.02), width + 0.15, 1.24, 0.48, roof, plaster)
	_stage._chimney(root, Vector3(width * 0.30, height - 0.02, -0.20), "#776572")
	for x: float in [-0.47, 0.47]:
		_stage._box(root, Vector3(width * x, height * 0.51, 0.57), Vector3(0.066, height * 0.99, 0.12), "#524355")
	_stage._box(root, Vector3(0, 0.91, 0.57), Vector3(width + 0.10, 0.091, 0.17), "#584657")
	_lancet(root, Vector3(0, height - 0.25, 0.613), 0.24, 0.38, "#eecc9e")
	_lancet(root, Vector3(-width * 0.22, 0.48, 0.57), 0.30, 0.36, AMBER)
	_lancet(root, Vector3(width * 0.26, 0.38, 0.57), 0.23, 0.54, "#554958", false)
	_stage._box(root, Vector3(-width * 0.22, 0.27, 0.627), Vector3(0.39, 0.08, 0.22), DARK_STONE)
	_awning(root, Vector3(0, 0.88, 0.57), width * 1.06, 0.34, cloth)
	_stage._box(root, Vector3(width * 0.38, 1.06, 0.67), Vector3(0.049, 0.043, 0.29), BRONZE)
	var signboard := _stage._cylinder(root, Vector3(width * 0.38, 0.95, 0.81), 0.095, 0.095, 0.04, BRONZE, 8) as MeshInstance3D
	signboard.rotation.x = PI / 2


func _awning(root: Node3D, origin: Vector3, width: float, depth: float, color: String) -> void:
	for index in 7:
		var panel := _stage._box(root, origin + Vector3(width * ((float(index) + 0.5) / 7.0 - 0.5), -0.08, depth * 0.5),
			Vector3(width / 7.0 + 0.003, 0.044, Vector2(depth, 0.16).length()),
			color if index % 2 == 0 else "#b4a08b") as MeshInstance3D
		panel.rotation.x = atan2(0.16, depth)
		_stage._box(root, panel.position + Vector3(0, -0.104, depth * 0.47),
			Vector3(width / 7.0, 0.088, 0.031), color if index % 2 == 0 else "#b4a08b")


func _lancet(root: Node3D, center: Vector3, width: float, height: float, glass: String, lit := true) -> void:
	_pointed_panel(root, center, width + 0.092, height + 0.10, DARK_STONE, false)
	_pointed_panel(root, center + Vector3.BACK * 0.014, width, height, glass, lit)
	_stage._box(root, center + Vector3(0, -height * 0.11, 0.026), Vector3(0.022, height * 0.72, 0.018), "#6b5863")
	_stage._box(root, center + Vector3(0, -height * 0.12, 0.026), Vector3(width, 0.020, 0.018), "#6b5863")
	_stage._box(root, center + Vector3(0, -height * 0.51, 0.026), Vector3(width + 0.10, 0.044, 0.083), PALE_STONE)


func _pointed_panel(root: Node3D, center: Vector3, width: float, height: float, color: String, lit: bool) -> void:
	var outline := PackedVector2Array([Vector2(-0.5, -0.5), Vector2(-0.5, 0.12), Vector2(-0.31, 0.33),
		Vector2(0, 0.50), Vector2(0.31, 0.33), Vector2(0.5, 0.12), Vector2(0.5, -0.5)])
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		for point in [Vector3.ZERO, Vector3(a.x * width, a.y * height, 0), Vector3(b.x * width, b.y * height, 0)]:
			surface.set_normal(Vector3.BACK)
			surface.add_vertex(point)
	var panel := _stage._mesh(root, center, surface.commit(), color, lit) as MeshInstance3D
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _torus(root: Node3D, center: Vector3, inner: float, outer: float, color: String, lit: bool) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = inner
	ring.outer_radius = outer
	ring.rings = 24
	ring.ring_segments = 8
	_stage._mesh(root, center, ring, color, lit)


func _anchor(parent: Node3D, position: Vector3, angle := 0.0) -> Node3D:
	var anchor := Node3D.new()
	anchor.position = position
	anchor.rotation.y = angle
	parent.add_child(anchor)
	return anchor


func _bake(root: Node3D) -> void:
	# Share one mesh surface per material, instead of drawing every stone and sash separately.
	var groups := {}
	_collect_meshes(root, Transform3D.IDENTITY, groups)
	for part in root.get_children():
		root.remove_child(part)
		part.queue_free()
	_commit_meshes(root, groups)


func bake_parts(root: Node3D, parts: Array) -> void:
	if parts.size() < 2:
		return
	var groups := {}
	for part: MeshInstance3D in parts:
		_collect_part(part, part.transform, groups)
	for part: MeshInstance3D in parts:
		root.remove_child(part)
		part.queue_free()
	_commit_meshes(root, groups)


func _commit_meshes(root: Node3D, groups: Dictionary) -> void:
	var masonry := ArrayMesh.new()
	var ornaments := ArrayMesh.new()
	for group: SurfaceTool in groups.values():
		var shade: bool = group.get_meta("casts_shadow")
		group.index()
		group.commit(masonry if shade else ornaments)
	for mesh in [masonry, ornaments]:
		if mesh.get_surface_count() == 0:
			continue
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		if mesh == ornaments:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(instance)


func _collect_meshes(parent: Node3D, from_root: Transform3D, groups: Dictionary) -> void:
	for part: Node3D in parent.get_children():
		var transform := from_root * part.transform
		if not part is MeshInstance3D:
			_collect_meshes(part, transform, groups)
			continue
		_collect_part(part, transform, groups)


func _collect_part(part: MeshInstance3D, transform: Transform3D, groups: Dictionary) -> void:
	var material := part.material_override
	var shade := part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var key := material.get_instance_id() * 2 + int(shade)
	if not groups.has(key):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_material(material)
		tool.set_meta("casts_shadow", shade)
		groups[key] = tool
	var group: SurfaceTool = groups[key]
	var arrays := part.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: Variant = arrays[Mesh.ARRAY_INDEX]
	var normal_basis := transform.basis.inverse().transposed()
	var count: int = vertices.size() if indices == null else indices.size()
	for i in count:
		var index: int = i if indices == null else indices[i]
		group.set_normal((normal_basis * normals[index]).normalized())
		group.add_vertex(transform * vertices[index])
