extends Node3D
## Décor de case dérivé des silhouettes des planches 09–13 et 16 de l'atlas.
const Kit = preload("res://scripts/city_kit.gd")
const Academy = preload("res://scripts/city_architecture.gd")
const ROOFS := {"aube": "#525f82", "cendres": "#884e63", "humains": "#94644d", "": "#777b78"}
const BANNERS := {"aube": "#838fc9", "cendres": "#b86b7d", "humains": "#bb945d"}
const HOUSES := [Vector2(-1.85, 1.28), Vector2(1.70, 1.28), Vector2(2.15, -0.45),
	Vector2(-2.10, -1.60), Vector2(0.38, 2.37), Vector2(-1.53, 2.59),
	Vector2(1.16, -2.40), Vector2(2.54, 1.90), Vector2(-2.62, 0.39)]
const CAPITAL_COUNTS := [2, 3, 4, 6, 9]
const VILLAGE := [Vector2(0, -0.4), Vector2(-1.10, 0.65), Vector2(1.27, 0.38),
	Vector2(-1.42, -0.88), Vector2(0.38, 1.59)]

var _kit := Kit.new()
var _arch := Academy.new(_kit)
var _content: Node3D
var _foot: Node3D
var _key := []
var _glass := (Kit.MATERIALS[Kit.VITRAGE] as ShaderMaterial).duplicate() as ShaderMaterial


func build(info: Dictionary) -> void:
	var rank := clampi(int(info.get("visual_rank", 1)), 1, 5)
	var kind := str(info.get("kind", "capital"))
	var order := str(info.get("order", ""))
	var known := int(info.get("rank", 0)) > 0
	if not known:
		rank = 1
		order = ""
	var symbol := str(info.get("symbol", ""))
	var pigment: Color = info.get("tint", Color("#89928c")) if known else Color("#89928c")
	var key := [rank, kind, order, known, symbol, pigment]
	if _key == key:
		return
	_key = key
	if _foot != null:
		_foot.free()
		_foot = null
	if not symbol.is_empty():
		_foot = Node3D.new()
		add_child(_foot)
		_terrace(rank, kind, symbol, pigment)
	if _content != null:
		_content.free()
	_content = Node3D.new()
	_content.name = "Architecture"
	add_child(_content)
	_content.position.y = 0.036 if _foot != null else 0.0
	_content.scale = Vector3.ONE * (0.193 if kind == "bourg" else 0.212)
	if kind == "bourg":
		_bourg(rank, order)
	else:
		_capital(rank, order)
	for piece: MeshInstance3D in _kit.bake(_content):
		for index in piece.mesh.get_surface_count():
			if piece.mesh.surface_get_material(index) == Kit.MATERIALS[Kit.VITRAGE]:
				piece.set_surface_override_material(index, _glass)


func _terrace(rank: int, kind: String, symbol: String, tint: Color) -> void:
	var radius := 0.31 + rank * 0.075 if kind == "bourg" else 0.55 + rank * 0.071
	var facets := 4 if symbol == "diamond" else 16
	var bottom := tint.darkened(0.25).to_html(false)
	_kit._cylinder(_foot, Vector3.UP * 0.010, radius, radius * 0.98, 0.020, "#" + bottom, facets)
	_kit._cylinder(_foot, Vector3.UP * 0.025, radius, radius, 0.012, "#" + tint.to_html(false), facets)
	if symbol == "double":
		_kit._cylinder(_foot, Vector3.UP * 0.019, radius * 1.005, radius * 1.005, 0.005, "#e2e4c9", facets)
	_kit._cylinder(_foot, Vector3.UP * 0.032, radius * 0.96, radius * 0.98, 0.008, "#a9ac8a", facets)
	_kit.bake(_foot)


func climate(night: float) -> void:
	_glass.set_shader_parameter("glow", lerpf(0.16, 1.55, clampf(night, 0.0, 1.0)))


func _capital(rank: int, order: String) -> void:
	var core := _anchor(Vector2(-0.2, -0.49), 0.78 + rank * 0.085)
	match order:
		"aube":
			_kit._box(core, Vector3(0, 0.23, -0.04), Vector3(4.65, 0.46, 3.32), "#a1988f")
			_arch._hall(core)
			_arch._gatehouse(core)
			_arch._tower(core, Vector3(-1.62, 0.43, -0.28), 0.49, 2.29, 0.98)
			_arch._tower(core, Vector3(1.34, 0.43, -0.79), 0.55, 3.17, 1.48)
		"cendres":
			_house(core, 3.1, 2.3, "#713f53")
			for side: float in [-1, 1]:
				var yard := Node3D.new()
				core.add_child(yard)
				yard.position = Vector3(side * 1.3, 0, -0.56)
				_kiln(yard, 4.0 if side > 0 else 3.25)
		"humains":
			_house(core, 3.03, 1.95, ROOFS.humains)
			var belfry := Node3D.new()
			belfry.position = Vector3(-0.69, 0, -0.42)
			core.add_child(belfry)
			_lookout(belfry, 3.9)
		_:
			_house(core, 2.40, 2.02, ROOFS[""])
	for i in CAPITAL_COUNTS[rank - 1]:
		var home := _anchor(HOUSES[i], 0.83, -0.34 if i % 2 == 0 else 0.44)
		_house(home, 1.18, 1.15, ROOFS.get(order, ROOFS[""]))
	if rank >= 3:
		var outer := _anchor(Vector2(-2.05, -0.73), 0.65)
		if order == "cendres":
			_kiln(outer, 2.9)
		elif order == "aube":
			_arch._tower(outer, Vector3.ZERO, 0.57, 3.72, 1.12)
		else:
			_lookout(outer, 2.59)
	if rank >= 4:
		_wall(3.43, rank, order)
	if rank >= 4 and BANNERS.has(order):
		_flag(Vector2(-1.0, -1.2), 3.9, BANNERS[order])
	if rank == 5 and BANNERS.has(order):
		_flag(Vector2(1.42, -1.34), 4.42, BANNERS[order])
		_flag(Vector2(-2.40, 1.44), 2.15, BANNERS[order])


func _bourg(rank: int, order: String) -> void:
	for i in rank:
		var house := _anchor(VILLAGE[i], 1.16 if i == 0 else 0.88, 0.41 if i % 2 == 0 else -0.68)
		_house(house, 1.55 if i == 0 else 1.13, 1.35 if i == 0 else 1.05, ROOFS.get(order, ROOFS[""]))
	for i in 4:
		_kit._box(_content, Vector3(-1.05 + i * 0.3, 0.07, 1.53), Vector3(0.15, 0.14, 0.76), "#71814f")
	if rank >= 3:
		var tower := _anchor(Vector2(-0.62, -1.08), 0.67)
		if order == "cendres":
			_kiln(tower, 2.5)
		else:
			_lookout(tower, 2.48)
	if rank >= 4:
		_wall(2.73, rank, order)
	if rank == 5 and BANNERS.has(order):
		_flag(Vector2(0.84, -1.18), 2.8, BANNERS[order])


func _anchor(at: Vector2, factor := 1.0, yaw := 0.0) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(at.x, 0.0, at.y)
	root.rotation.y = yaw
	root.scale = Vector3.ONE * factor
	_content.add_child(root)
	return root


func _house(root: Node3D, width: float, height: float, roof: String) -> void:
	var depth := width * 0.80
	_kit._box(root, Vector3.UP * height * 0.50, Vector3(width, height, depth), "#d8c3a3")
	_kit._roof(root, Vector3.UP * height, width * 1.13, depth * 1.16, height * 0.62, roof, "#e4d1aa")
	_kit._box(root, Vector3(0, height * 0.29, depth * 0.505), Vector3(width * 0.24, height * 0.60, 0.05), "#674c41")
	for side: float in [-1, 1]:
		_kit._box(root, Vector3(side * width * 0.43, height * 0.51, depth * 0.5), Vector3(0.07, height, 0.074), "#795b49")
		_kit._window(root, Vector3(side * width * 0.30, height * 0.62, depth * 0.54), width * 0.14, height * 0.26, "#ffd090")


func _lookout(root: Node3D, height: float) -> void:
	_kit._box(root, Vector3.UP * height * 0.49, Vector3(1.02, height, 1.05), "#b39b7c")
	_kit._box(root, Vector3.UP * height * 0.85, Vector3(1.35, 0.72, 1.36), "#d5b999")
	for side: float in [-1, 1]:
		_kit._box(root, Vector3(side * 0.49, height * 0.85, 0.69), Vector3(0.095, 0.77, 0.08), "#634b40")
	_kit._window(root, Vector3(0, height * 0.86, 0.7), 0.30, 0.40, "#edc480")
	_kit._cylinder(root, Vector3.UP * (height + 0.49), 0.014, 0.99, 1.05, "#865849", 4).rotation.y = PI / 4


func _kiln(root: Node3D, height: float) -> void:
	_kit._cylinder(root, Vector3.UP * height * 0.45, 0.46, 0.72, height * 0.9, "#654b51", 8)
	for part: float in [0.20, 0.53, 0.82]:
		_kit._cylinder(root, Vector3.UP * height * part, 0.59, 0.62, 0.14, "#b47c60", 8)
	_kit._cylinder(root, Vector3.UP * height * 0.91, 0.56, 0.61, 0.24, "#854e58", 8)
	_kit._cylinder(root, Vector3.UP * (height * 0.91 + 0.13), 0.39, 0.39, 0.03, "#ffbc70", 8, true)


func _wall(radius: float, rank: int, order: String) -> void:
	for j in 8:
		if rank == 4 and j not in [1, 2, 5, 6]:
			continue
		var a := TAU * j / 8.0
		var b := TAU * (j + 1) / 8.0
		var p := Vector3(sin(a), 0, cos(a)) * radius
		var q := Vector3(sin(b), 0, cos(b)) * radius
		var block := _kit._box(_content, (p + q) * 0.5 + Vector3.UP * 0.33, Vector3(0.22, 0.66, p.distance_to(q)), "#a59886")
		block.rotation.y = atan2(q.x - p.x, q.z - p.z)
		_kit._cylinder(_content, p + Vector3.UP * 0.49, 0.27, 0.32, 0.98, "#ae9e89", 8)
		_kit._cylinder(_content, p + Vector3.UP * 1.18, 0.014, 0.38, 0.43, ROOFS.get(order, ROOFS[""]), 8)


func _flag(at: Vector2, height: float, pigment: String) -> void:
	_kit._cylinder(_content, Vector3(at.x, height * 0.5, at.y), 0.034, 0.045, height, "#91784d", 6)
	_kit._box(_content, Vector3(at.x + 0.29, height - 0.18, at.y), Vector3(0.60, 0.36, 0.04), pigment)
