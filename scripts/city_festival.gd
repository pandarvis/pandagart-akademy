extends Node3D
## Décor de fête temporaire. Une guirlande et ses mâts forment une seule surface,
## les insectes et les gerbes utilisent chacun un MultiMesh.

const Layout = preload("res://scripts/city_layout.gd")
const DYES := [Color("#cf665d"), Color("#e6b458"), Color("#6aadb0"), Color("#927bb5")]
const FIREFLY_GROVES := [Vector2(-3.1,-3.6), Vector2(3.1,-4.8), Vector2(-4.3,1.3),
	Vector2(3.2,0.5), Vector2(3.9,5.1), Vector2(-6.0,5.8), Vector2(-4.0,24.5),
	Vector2(3.5,29.3), Vector2(-13.0,-22.0), Vector2(12.0,5.7)]

var insects: MultiMeshInstance3D
var garlands: MeshInstance3D
var fireworks: MultiMeshInstance3D
var started := -1.0
var age := 0.0
var _timer: Timer


func _ready() -> void:
	name = "FeteEtNuits"
	var poses := PackedVector3Array()
	var data := PackedColorArray()
	var rng := RandomNumberGenerator.new()
	rng.seed = 18773
	for grove: Vector2 in FIREFLY_GROVES:
		for i in 12:
			var p := grove + Vector2(rng.randf_range(-1.35, 1.35), rng.randf_range(-1.1, 1.1))
			poses.append(Vector3(p.x, rng.randf_range(0.25, 1.4), p.y))
			data.append(Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	insects = _points(poses, data, preload("res://scripts/city_fireflies.gdshader"))
	insects.name = "Lucioles"
	insects.hide()
	_timer = Timer.new()
	_timer.one_shot = true
	add_child(_timer)
	_timer.timeout.connect(stop)


func celebrating() -> bool:
	return is_instance_valid(garlands)


func celebrate(evening: bool, moving: bool) -> void:
	stop()
	var cloth := SurfaceTool.new()
	cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	_string(cloth, Vector3(-3.05, 2.90, -1.0), Vector3(3.10, 2.90, -1.0), 0)
	_string(cloth, Vector3(-3.05, 2.95, 2.5), Vector3(3.10, 2.95, 2.5), 2)
	garlands = MeshInstance3D.new()
	garlands.name = "Pavoisement"
	garlands.mesh = cloth.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 0.87
	garlands.material_override = material
	garlands.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	garlands.set_meta(&"keep", true)
	add_child(garlands)
	if evening and moving:
		var poses := PackedVector3Array()
		var data := PackedColorArray()
		var launch := [Vector3(-3.4, 0.4, -5.3), Vector3(3.1,0.5,-5.7), Vector3(-1.2,0.6,-7.2),
			Vector3(3.7,0.4,-3.6), Vector3(-3.1,0.4,-5.1), Vector3(0.4,0.5,-7.0)]
		for volley in launch.size():
			for ray in 34:
				poses.append(launch[volley])
				data.append(Color(volley / 6.0, ray / 34.0, fmod(ray * 0.618, 1.0), fmod(volley * 0.381, 1.0)))
		fireworks = _points(poses, data, preload("res://scripts/city_fireworks.gdshader"))
		fireworks.name = "FeuxDuBourg"
	started = -1.0
	age = 0
	_timer.start(8.0 if moving else 4.0)


func sample(clock: float, active: bool, summer_night: bool) -> void:
	insects.visible = active and summer_night
	if insects.visible:
		insects.material_override.set_shader_parameter("clock", clock)
	if is_instance_valid(fireworks):
		if not active:
			fireworks.hide()
			return
		if started < 0:
			started = clock
		age = clock - started
		fireworks.material_override.set_shader_parameter("clock", age)


func _exit_tree() -> void:
	stop()
	if is_instance_valid(insects):
		insects.hide()


func stop() -> void:
	if is_instance_valid(garlands):
		garlands.hide()
		garlands.queue_free()
		garlands = null
	if is_instance_valid(fireworks):
		fireworks.hide()
		fireworks.queue_free()
		fireworks = null
	if is_instance_valid(_timer) and _timer.is_inside_tree():
		_timer.stop()


func _points(positions: PackedVector3Array, values: PackedColorArray, shader: Shader) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = QuadMesh.new()
	batch.instance_count = positions.size()
	var bounds := AABB(positions[0], Vector3.ZERO)
	for i in positions.size():
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY, positions[i]))
		batch.set_instance_custom_data(i, values[i])
		bounds = bounds.expand(positions[i])
	var cloud := MultiMeshInstance3D.new()
	cloud.multimesh = batch
	cloud.custom_aabb = bounds.grow(11.0)
	cloud.material_override = ShaderMaterial.new()
	cloud.material_override.shader = shader
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud.set_meta(&"keep", true)
	add_child(cloud)
	return cloud


func _string(tool: SurfaceTool, left: Vector3, right: Vector3, pattern: int) -> void:
	for end: Vector3 in [left, right]:
		var foot := Vector3(end.x, 0, end.z)
		for i in 4:
			var a := Vector3(cos(i * PI / 2), 0, sin(i * PI / 2)) * 0.047
			var b := a.rotated(Vector3.UP, PI / 2)
			_quad(tool, foot + a, foot + b, end + b, end + a, Color("#947451"))
	for i in 14:
		var u := i / 14.0
		var v := (i + 1) / 14.0
		var a := left.lerp(right, u) - Vector3.UP * sin(PI * u) * 0.48
		var b := left.lerp(right, v) - Vector3.UP * sin(PI * v) * 0.48
		_quad(tool, a, b, b - Vector3.UP * 0.024, a - Vector3.UP * 0.024, Color("#cfa974"))
		var tip := a.lerp(b, 0.52) + Vector3(0.035, -0.46 - 0.08 * (i % 2), 0.03)
		_triangle(tool, a.lerp(b, 0.09), b.lerp(a, 0.09), tip, DYES[(i + pattern) % DYES.size()])
		_triangle(tool, a.lerp(b, 0.24), a.lerp(b, 0.42), tip.lerp(a, 0.28), Color("#e1cc91"))


func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_triangle(tool, a, b, c, color)
	_triangle(tool, a, c, d, color)


func _triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var n := (c - a).cross(b - a).normalized()
	for p: Vector3 in [a, b, c]:
		tool.set_color(color)
		tool.set_normal(n)
		tool.add_vertex(p)
