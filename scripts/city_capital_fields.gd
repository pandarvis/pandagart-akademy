extends Node3D
## Cultures de la capitale, posées au-delà de l’emprise du rang courant.

const Country = preload("res://scripts/city_countryside.gd")
const Layout = preload("res://scripts/city_layout.gd")
const Kit = preload("res://scripts/city_kit.gd")
const Crops = preload("res://scripts/city_crops.gd")
const FINISH = preload("res://scripts/city_capital_fields.gdshader")
## Les deux premiers champs bordent le chemin du sud, dans le cadre du hameau.
const DIRECTIONS := [65.0, 115.0, 14.0, 165.0, 211.0, 253.0, 291.0, 333.0]
const PROFILE := [0.0, 0.045, 0.13, 0.15, 0.045, 0.0]
const GREEN := [0.0, 0.05, 0.81, 1.0, 0.12, 0.0]

static var _beds := {}
static var _meshes := {}
var _material := ShaderMaterial.new()
var _furrows := MeshInstance3D.new()
var _farmers: Array[Node3D] = []
var _torsos: Array[Node3D] = []
var _active_farmers := 0
var _daylight := true


func _ready() -> void:
	_material.shader = FINISH
	_furrows.name = "Sillons"
	_furrows.material_override = _material
	_furrows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_furrows)
	var kit := Kit.new()
	for coat: String in ["#a66149", "#65868c"]:
		var body := Crops.build_farmer(self, kit, coat)
		_farmers.append(body[0])
		_torsos.append(body[1])


func configure(rank: int) -> void:
	if not _meshes.has(rank):
		_beds[rank] = _layout(rank)
		_meshes[rank] = _build(_beds[rank])
	_furrows.mesh = _meshes[rank]
	var beds: Array = _beds[rank]
	_active_farmers = mini(_farmers.size(), beds.size())
	for i in _active_farmers:
		var bed: Transform2D = beds[i]
		var at := bed * Vector2(0.35, 0.25)
		_farmers[i].position = Vector3(at.x, Country.ground_height(at.x, at.y) + 0.04, at.y)
		_farmers[i].rotation.y = atan2(bed.y.x, bed.y.y)
	_update_farmers()


func weather(snow: float, autumn: float, summer: bool, night: float) -> void:
	_material.set_shader_parameter("snow", snow)
	_material.set_shader_parameter("autumn", autumn)
	_material.set_shader_parameter("summer", 1.0 if summer else 0.0)
	_daylight = night < 0.65 and snow < 0.5
	_update_farmers()


func _update_farmers() -> void:
	for i in _farmers.size():
		_farmers[i].visible = _daylight and i < _active_farmers


func sample(time: float, active: bool) -> void:
	if not active or not _daylight:
		return
	for i in _active_farmers:
		_torsos[i].rotation.x = 0.29 + 0.30 * sin(time * 2.4 + i * 1.7)


## Champs inscrits dans le parcellaire des prés, entre les haies existantes.
static func _layout(rank: int) -> Array[Transform2D]:
	var candidates: Array[Transform2D] = []
	var sites: Array[PackedVector2Array] = []
	for id: String in Layout.SITES:
		sites.append(Layout.site_outline(id, 1.1))
	var streets := Layout.STREETS.keys().filter(func(street: String) -> bool: return Layout.street_rank(street) <= rank)
	for row in range(-9, 10):
		var stagger := 0.5 * posmod(row, 2)
		for column in range(-8, 9):
			var at := Country.from_parcel(Vector2(column + 0.5 - stagger, row + 0.5) * Country.PARCEL)
			var gap := at.distance_to(Country.CENTER) - Country.edge_at(rank, at)
			if gap < 1.5 or gap > 11.0:
				continue
			var half := Vector2(2.35 + rank * 0.21, 1.45 + rank * 0.15)
			var bed := Transform2D(Country.PARCEL_ANGLE, half, 0.0, at)
			var bounds := PackedVector2Array([bed * Vector2(-1, -1), bed * Vector2(1, -1),
				bed * Vector2(1, 1), bed * Vector2(-1, 1)])
			if not _clear(bed, rank) or Layout.polygon_hits_streets(bounds, streets, 0.45):
				continue
			if sites.any(func(site: PackedVector2Array) -> bool: return not Geometry2D.intersect_polygons(bounds, site).is_empty()):
				continue
			candidates.append(bed)
	var beds: Array[Transform2D] = []
	for direction: float in DIRECTIONS:
		var ray := Vector2.from_angle(deg_to_rad(direction))
		var closest := -1
		var best := INF
		for i in candidates.size():
			var at := candidates[i].origin
			var offset := at - Country.CENTER
			var turn := absf(ray.angle_to(offset))
			var score := turn * 14.0 + offset.length() - Country.edge_at(rank, at)
			if turn < 0.8 and score < best:
				best = score
				closest = i
		if closest >= 0:
			beds.append(candidates[closest])
			candidates.remove_at(closest)
	return beds


static func _clear(bed: Transform2D, rank: int) -> bool:
	# Échantillons espacés de moins d’une unité ; le recul aux chemins dépasse ce pas.
	for across in range(-5, 6):
		for along in range(-4, 5):
			var at := bed * Vector2(across / 5.0, along / 4.0)
			if at.distance_to(Country.CENTER) < Country.edge_at(rank, at) \
					or Country.near_lane(at, 1.2) or Layout.river_distance(at) < 3.2 \
					or Country.depth(at) > Country.FOREST_DEPTH - 1.0:
				return false
	return true


static func _build(beds: Array[Transform2D]) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var offset := 0
	for index in beds.size():
		var bed := beds[index]
		var rows := roundi(bed.x.length() * 3.4)
		var columns := ceili(bed.y.length() * 4.0)
		var stride := PROFILE.size() - 1
		var steps := rows * stride
		var width := steps + 1
		var length := bed.y.length() * 2.0
		for y in columns + 1:
			var end := 0.35 if y == 0 or y == columns else 1.0
			for x in width:
				var uv := Vector2(float(x) / steps, float(y) / columns)
				var at := bed * (uv * 2.0 - Vector2.ONE)
				var height: float = Country.ground_height(at.x, at.y) + 0.035 + PROFILE[x % stride] * end
				tool.set_color(Color(GREEN[x % stride] * end, (index % 3) / 2.0, 0.0))
				tool.set_uv(Vector2(uv.x * rows, uv.y * length))
				tool.add_vertex(Vector3(at.x, height, at.y))
		for y in columns:
			for x in steps:
				var a := offset + y * width + x
				for vertex: int in [a, a + 1, a + width + 1, a, a + width + 1, a + width]:
					tool.add_index(vertex)
		offset += width * (columns + 1)
	tool.generate_normals()
	return tool.commit()
