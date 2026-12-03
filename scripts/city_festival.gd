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
	# Passage d’âge avant la fin de la répétition : la fête prend la main, la répétition s’arrête.
	if rehearsal_pending():
		end_rehearsal()
	garlands = _garlands()
	add_child(garlands)
	if evening and moving:
		fireworks = _fireworks()
	started = -1.0
	age = 0
	_timer.start(8.0 if moving else 4.0)


## Guirlandes et mâts du parvis : une seule surface, couleurs aux sommets.
func _garlands() -> MeshInstance3D:
	var cloth := SurfaceTool.new()
	cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	_string(cloth, Vector3(-3.05, 2.90, -1.0), Vector3(3.10, 2.90, -1.0), 0)
	_string(cloth, Vector3(-3.05, 2.95, 2.5), Vector3(3.10, 2.95, 2.5), 2)
	var cloth_mesh := MeshInstance3D.new()
	cloth_mesh.name = "Pavoisement"
	cloth_mesh.mesh = cloth.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 0.87
	cloth_mesh.material_override = material
	cloth_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloth_mesh.set_meta(&"keep", true)
	return cloth_mesh


## Six salves de 34 éclats au-dessus des toits (horloge 0 : rien n’est encore lancé ni visible).
func _fireworks() -> MultiMeshInstance3D:
	var poses := PackedVector3Array()
	var data := PackedColorArray()
	var launch := [Vector3(-3.4, 0.4, -5.3), Vector3(3.1,0.5,-5.7), Vector3(-1.2,0.6,-7.2),
		Vector3(3.7,0.4,-3.6), Vector3(-3.1,0.4,-5.1), Vector3(0.4,0.5,-7.0)]
	for volley in launch.size():
		for ray in 34:
			poses.append(launch[volley])
			data.append(Color(volley / 6.0, ray / 34.0, fmod(ray * 0.618, 1.0), fmod(volley * 0.381, 1.0)))
	var sparks := _points(poses, data, preload("res://scripts/city_fireworks.gdshader"))
	sparks.name = "FeuxDuBourg"
	return sparks


# --- Répétition de la fête (performance du premier passage d’âge) ---------------------------------
# Sur un cache de shaders vide, la première image de la fête compilait les programmes des guirlandes,
# des gerbes et des lucioles, puis ceux de la vue en perspective du clocher et du ciel : 1,3 s puis
# 1,8 s de plus sur PC (RTX 2080), davantage sur iPhone. La cité les prépare au chargement, en deux
# images distinctes, dans un viewport hors écran qui partage son monde. Rien n’apparaît à l’écran :
# les accessoires de répétition vivent sur une couche que la caméra de la cité ne voit pas.

## Couche 20 : accessoires de répétition, exclus de la caméra de la cité (et du mode photo).
const REHEARSAL_LAYER := 1 << 19
## Étapes de la répétition : accessoires, puis cadrage de fête, puis terminé.
const REHEARSAL_PROPS := 0
const REHEARSAL_VIEW := 1
const REHEARSAL_DONE := 2
## Viewport hors écran : un quart de l’écran suffit, la définition ne change pas les programmes.
const REHEARSAL_SIZE := Vector2i(108, 233)

var rehearsal_step := REHEARSAL_PROPS
var _rehearsal: SubViewport
var _rehearsal_props: Array[Node3D] = []
## Image du moteur où la dernière image de répétition a été demandée (rendue à la fin de cette image).
var _rehearsal_frame := -1


## Il reste une étape à rendre, ou le viewport de répétition à libérer.
func rehearsal_pending() -> bool:
	return rehearsal_step != REHEARSAL_DONE or _rehearsal != null


## Une image de répétition est demandée et pas encore rendue. Le nœud garde UPDATE_ONCE après le rendu
## (seul le serveur repasse en veille) : l’image du moteur fait foi.
func rehearsal_rendering() -> bool:
	return _rehearsal != null and Engine.get_process_frames() <= _rehearsal_frame


## Une étape de répétition par appel, rendue à la fin de l’image en cours. Renvoie l’étape lancée
## (REHEARSAL_PROPS ou REHEARSAL_VIEW), ou -1 : image précédente pas encore rendue, ou fin et libération.
## with_view : prépare aussi le cadrage en perspective (seulement si la fête peut bouger la caméra).
func rehearse_step(city_camera: Camera3D, with_view: bool) -> int:
	if rehearsal_rendering():
		return -1
	var launched := rehearsal_step
	match rehearsal_step:
		REHEARSAL_PROPS:
			_rehearsal = SubViewport.new()
			_rehearsal.name = "RepetitionFete"
			_rehearsal.size = REHEARSAL_SIZE
			_rehearsal.msaa_3d = city_camera.get_viewport().msaa_3d
			_rehearsal.render_target_update_mode = SubViewport.UPDATE_DISABLED
			var eye := Camera3D.new()
			eye.name = "OeilRepetition"
			_rehearsal.add_child(eye)
			add_child(_rehearsal)
			var cloth := _garlands()
			var sparks := _fireworks()
			var glow := MultiMeshInstance3D.new()
			glow.multimesh = insects.multimesh
			glow.material_override = insects.material_override
			glow.custom_aabb = insects.custom_aabb
			glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(cloth)
			add_child(glow)
			_rehearsal_props = [cloth, sparks, glow]
			for prop: GeometryInstance3D in _rehearsal_props:
				prop.layers = REHEARSAL_LAYER
			# Les accessoires dans la cité telle qu’elle est affichée (ombres du soleil comprises).
			eye.cull_mask = city_camera.cull_mask | REHEARSAL_LAYER
			_pose(eye, city_camera.size)
			_render_rehearsal()
			rehearsal_step = REHEARSAL_VIEW if with_view else REHEARSAL_DONE
		REHEARSAL_VIEW:
			# La cité entière dans le cadrage de la fête, accessoires compris : clocher, toits lointains et ciel.
			var eye: Camera3D = _rehearsal.get_node("OeilRepetition")
			eye.cull_mask = city_camera.cull_mask | REHEARSAL_LAYER
			_pose(eye, city_camera.size)
			_render_rehearsal()
			rehearsal_step = REHEARSAL_DONE
		_:
			end_rehearsal()
			return -1
	return launched


## Libère le viewport et les accessoires de répétition (fin, ou cité rangée en cours de route).
func end_rehearsal() -> void:
	_clear_props()
	if is_instance_valid(_rehearsal):
		_rehearsal.queue_free()
	_rehearsal = null
	_rehearsal_frame = -1
	rehearsal_step = REHEARSAL_DONE


func _clear_props() -> void:
	for prop: Node3D in _rehearsal_props:
		if is_instance_valid(prop):
			prop.queue_free()
	_rehearsal_props.clear()


func _render_rehearsal() -> void:
	# Repasser par UPDATE_DISABLED : le nœud garde UPDATE_ONCE après la première image.
	_rehearsal.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_rehearsal.render_target_update_mode = SubViewport.UPDATE_ONCE
	_rehearsal_frame = Engine.get_process_frames()


## Pose finale de la caméra de fête (city_stage._orient_camera, lift = 1) pour un zoom donné.
func _pose(eye: Camera3D, zoom: float) -> void:
	var center := Layout.ACADEMY + Vector3.UP * 3.8
	var axis := Vector3(0.34, 0.055, 1.0).normalized()
	eye.projection = Camera3D.PROJECTION_PERSPECTIVE
	eye.fov = 51.0
	var distance := zoom * 0.5 / tan(deg_to_rad(eye.fov) * 0.5)
	eye.position = center + axis * distance
	eye.far = distance + 110.0
	eye.current = true
	eye.look_at(center)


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
	# Cité rangée pendant la répétition : elle reprendra au retour, depuis le début.
	if rehearsal_pending():
		end_rehearsal()
		rehearsal_step = REHEARSAL_PROPS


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
