extends Control

signal site_selected(id: String)
signal market_selected
signal ground_selected

const Ui = preload("res://scripts/ui.gd")
const SafeArea = preload("res://scripts/safe_area.gd")
const FRONTIER_LOCK := "res://assets/cadenas.svg"
const CONSTRUCTION_SIGN := "res://assets/chantier.svg"
const VALLEY_FOG = preload("res://scripts/valley_fog.gdshader")
const VALLEY_GROUND = preload("res://scripts/valley_ground.gdshader")
const Palette = preload("res://scripts/city_palette.gd")
const Architecture = preload("res://scripts/city_architecture.gd")
const World = preload("res://scripts/world.gd")
const Layout = preload("res://scripts/city_layout.gd")
const DEFAULT_ZOOM := 19.0
const FOUNDATION_ZOOM := 36.0
const FOUNDATION_CENTER := Vector3(-1.6, 0, 0)
const MIN_ZOOM := 12.5
const MAX_ZOOM := 38.0
const FOG_CAPACITY := 20 # Matches MAX_CLEARINGS in valley_fog.gdshader.
const SITES := Layout.SITES
const PATH := Layout.MAIN_STREET
const LEAF_DARK := "#426957"
const LEAF_LIGHT := "#5c7a62"
const LEAF_MID := "#4d6c61"
const VALLEY_FLOOR := -1.45


var selected := ""
var safe_insets := Vector4i.ZERO:
	set(value):
		safe_insets = value
		_place_markers()
var lots: Dictionary = {}
var lot_access: Dictionary = {}
var lot_requirements: Dictionary = {}
var levels: Dictionary = {}
var active_site := ""
var mages := 1
var home_center := Vector3.ZERO
var home_zoom := DEFAULT_ZOOM
var zoom_limit := MAX_ZOOM
var camera: Camera3D
var _viewport: SubViewport
var _field: Node3D
var _architecture: Architecture
var _street_stalls: Node3D
var _selection_ring: MeshInstance3D
var _fog_material: ShaderMaterial
var _visible_clearings: Dictionary = {}
var _fog_anim: Tween
var _fog_ready := false
var _ground_material: ShaderMaterial
var _atmosphere: Environment
var _sun: DirectionalLight3D
var _palette_level := -1
var _all_lots_open := false
var _palette_transition: Tween
var _markers: Dictionary = {}
var _settlement: Dictionary = {}
var _walkers: Array[Node3D] = []
var _magic: Array[Node3D] = []
var _materials: Dictionary = {}
var _offset := Vector3.ZERO
var _time := 0.0
var _gesture_start := Vector2.ZERO
var _dragging := false
var _pressed := false
var _double_tap := false
var _finger := -1
var _touch_points: Dictionary = {}
var _pinch_distance := 0.0


func _ready() -> void:
	clip_contents = true
	var portal := SubViewportContainer.new()
	portal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portal.stretch = true
	portal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(portal)
	_viewport = SubViewport.new()
	_viewport.name = "Monde3D"
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_viewport.msaa_3d = Viewport.MSAA_2X
	portal.add_child(_viewport)
	var fog := ColorRect.new()
	fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fog_material = ShaderMaterial.new()
	_fog_material.shader = VALLEY_FOG
	fog.material = _fog_material
	add_child(fog)
	_field = Node3D.new()
	_viewport.add_child(_field)
	_architecture = Architecture.new(self)
	_light_scene()
	_make_terrain()
	for id in SITES:
		var site := Node3D.new()
		site.position = SITES[id]["position"]
		_field.add_child(site)
		_settlement[id] = site
		_sync_site(site, id)
		_create_marker(id)
	for index in 4:
		_add_walker(index)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.92
	ring.outer_radius = 0.97
	ring.rings = 24
	ring.ring_segments = 8
	_selection_ring = _mesh(_field, Vector3.ZERO, ring, "#eed493", true)
	_selection_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_viewport.size_changed.connect(_place_markers)
	_viewport.size_changed.connect(_refresh_fog)
	resized.connect(_place_markers)
	resized.connect(_refresh_fog)
	synchronize()


func synchronize() -> void:
	if not is_node_ready() and _field == null:
		return
	for id in SITES:
		var point: Node3D = _settlement[id]
		_sync_site(point, id)
		var marker: Button = _markers[id]
		var is_empty_lot: bool = point.get_meta("building") == ""
		var locked := not _site_accessible(id)
		point.visible = not locked
		var icon: Texture2D
		var in_relief := false
		if id == active_site:
			icon = Ui.image("clock")
		elif locked and _next_frontier(id):
			icon = load(FRONTIER_LOCK)
			in_relief = true
		elif is_empty_lot and not locked:
			icon = load(CONSTRUCTION_SIGN)
			in_relief = true
		marker.icon = icon
		marker.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if in_relief else HORIZONTAL_ALIGNMENT_LEFT
		marker.add_theme_constant_override("icon_max_width", 42 if in_relief else 17)
		marker.add_theme_color_override("icon_normal_color", Color.WHITE if in_relief else Ui.GOLD)
		var face := Ui.box(Color.TRANSPARENT) if in_relief or icon == null else Ui.box(Ui.HUD, Ui.EDGE, 12, 5, 5)
		Ui.button_surfaces(marker, face, face)
		marker.accessibility_name = World.LOTS[id] if World.LOTS.has(id) else World.BUILDINGS[id]["name"]
	_selection_ring.visible = SITES.has(selected)
	if _selection_ring.visible:
		var center: Vector3 = SITES[selected]["position"]
		var broadness: float = maxf(0.91, float(SITES[selected]["size"]) * 0.52)
		_selection_ring.position = center + Vector3(0, 0.075, 0)
		_selection_ring.scale = Vector3(broadness, 1.0, broadness)
	_sync_palette()
	_sync_fog()
	_street_stalls.visible = int(levels.get("atelier", 1)) > 0
	_place_markers()
	for i in _walkers.size():
		_walkers[i].visible = i < mages + 1


func _sync_site(point: Node3D, id: String) -> void:
	var building: String = lots.get(id, id if levels.get(id, 1) > 0 else "")
	var is_building := building.is_empty() and id == active_site
	if point.get_meta("building", "?") == building and point.get_meta("building_work", false) == is_building:
		return
	for part in point.get_children():
		_magic.erase(part)
		point.remove_child(part)
		part.queue_free()
	point.set_meta("building", building)
	point.set_meta("building_work", is_building)
	if building.is_empty():
		_prepared_plot(point, is_building)
	else:
		_build_site(point, building)


func _prepared_plot(point: Node3D, in_progress: bool) -> void:
	_foundation(point, Vector3(1.7, 0.13, 1.36), "#807d74")
	_box(point, Vector3(0, 0.08, 0), Vector3(1.51, 0.12, 1.18), "#a68b69")
	for x in [-0.73, 0.73]:
		for z in [-0.54, 0.54]:
			_box(point, Vector3(x, 0.17, z), Vector3(0.10, 0.24, 0.10), "#614b38")
	if not in_progress:
		return
	for x in [-0.63, 0.63]:
		for z in [-0.42, 0.42]:
			_box(point, Vector3(x, 0.48, z), Vector3(0.12, 0.78, 0.12), "#71503a")
		_box(point, Vector3(x, 0.64, 0), Vector3(0.13, 0.12, 0.96), "#ad8458")
	_box(point, Vector3(0, 0.66, -0.42), Vector3(1.38, 0.10, 0.15), "#ad8458")
	for y in [0.19, 0.28, 0.37]:
		_box(point, Vector3(0.2, y, 0.12), Vector3(0.69, 0.08, 0.42), "#ae9781")


func _site_accessible(id: String) -> bool:
	return not lots.has(id) or bool(lot_access.get(id, false))


func _next_frontier(id: String) -> bool:
	return int(lot_requirements.get(id, 99)) == int(levels.get("academie", 1)) + 1


func _sync_fog() -> void:
	var revealed: Array[String] = []
	for id in lots:
		if not lot_access.get(id, false) or _visible_clearings.has(id):
			continue
		_visible_clearings[id] = 0.0 if _fog_ready else 1.0
		if _fog_ready:
			revealed.append(id)
	_fog_ready = true
	if not revealed.is_empty():
		_fog_anim = create_tween()
		_fog_anim.tween_method(func(amount: float) -> void:
			for id in revealed:
				_visible_clearings[id] = amount
			_refresh_fog(), 0.0, 1.0, 0.95).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_refresh_fog()


func _sync_palette() -> void:
	var level := clampi(int(levels.get("academie", 1)), 1, Palette.LEVELS.size()) - 1
	var all_open := lot_access.size() == World.LOTS.size() and not lot_access.values().has(false)
	if level == _palette_level and all_open == _all_lots_open:
		return
	var animate := _palette_level >= 0 and Ui.Motion.has_movement()
	_palette_level = level
	_all_lots_open = all_open
	var colors: Dictionary = Palette.LEVELS[level]
	var leaf: Color = colors["leaf"]
	var leaf_highlight: Color = colors["leaf_highlight"]
	var properties := [
		[_fog_material, "shader_parameter/density", Palette.CLEAR_DENSITY if all_open else colors["density"]],
		[_fog_material, "shader_parameter/mist_color", colors["mist"]],
		[_fog_material, "shader_parameter/mist_highlight", colors["mist_highlight"]],
		[_ground_material, "shader_parameter/soil_color", colors["soil"]],
		[_ground_material, "shader_parameter/grass_color", colors["grass"]],
		[_atmosphere, "ambient_light_color", colors["ambient"]],
		[_sun, "light_color", colors["sun"]],
		[_sun, "light_energy", colors["energy"]],
		[_material(Architecture.SLATE, false), "albedo_color", colors["roof"]],
		[_material(Architecture.SLATE_EDGE, false), "albedo_color", colors["roof_trim"]],
		[_material(LEAF_DARK, false), "albedo_color", leaf],
		[_material(LEAF_LIGHT, false), "albedo_color", leaf_highlight],
		[_material(LEAF_MID, false), "albedo_color", leaf.lerp(leaf_highlight, 0.44)],
	]
	if _palette_transition != null:
		_palette_transition.kill()
	if animate:
		_palette_transition = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for property in properties:
		if animate:
			_palette_transition.tween_property(property[0], property[1], property[2], 0.95)
		else:
			property[0].set_indexed(property[1], property[2])


func _refresh_fog() -> void:
	if camera == null or _fog_material == null or _viewport.size.x < 2 or _viewport.size.y < 2:
		return
	var origin := _ground_point(Vector2.ZERO)
	var side := _ground_point(Vector2(size.x, 0)) - origin
	var down := _ground_point(Vector2(0, size.y)) - origin
	var clearings := PackedVector4Array()
	for region in Layout.HOME_CLEARINGS:
		clearings.append(region * Layout.CLEARING_SPACING)
	for id in _visible_clearings:
		var site: Vector3 = SITES[id]["position"]
		var growth := sqrt(float(_visible_clearings[id]))
		var extent: Vector2 = SITES[id]["clearing"] * Layout.GROUND_SPACING * growth
		clearings.append(Vector4(site.x, site.z, extent.x, extent.y))
	var count := clearings.size()
	clearings.resize(FOG_CAPACITY)
	_fog_material.set_shader_parameter("ground_origin", Vector2(origin.x, origin.z))
	_fog_material.set_shader_parameter("ground_right", Vector2(side.x, side.z))
	_fog_material.set_shader_parameter("ground_down", Vector2(down.x, down.z))
	_fog_material.set_shader_parameter("clearings", clearings)
	_fog_material.set_shader_parameter("clearing_count", count)


func _light_scene() -> void:
	var stage_environment := WorldEnvironment.new()
	_atmosphere = Environment.new()
	_atmosphere.background_mode = Environment.BG_COLOR
	_atmosphere.background_color = Color("#152038")
	_atmosphere.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_atmosphere.ambient_light_energy = 0.64
	stage_environment.environment = _atmosphere
	_field.add_child(stage_environment)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-53, -44, 0)
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 37.0
	_field.add_child(_sun)
	camera = Camera3D.new()
	camera.name = "CameraVille"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = DEFAULT_ZOOM
	camera.far = 85.0
	_field.add_child(camera)
	camera.make_current()
	_place_camera()


func _place_camera() -> void:
	camera.position = _offset + Vector3(4.9, 19.0, 15.0)
	camera.look_at(_offset)
	_place_markers()
	_refresh_fog()


func is_camera_offset() -> bool:
	return camera != null and (_offset.distance_squared_to(home_center) > 0.001 or not is_equal_approx(camera.size, home_zoom))


func reset_camera() -> void:
	set_camera_view(home_center, home_zoom)


func camera_offset() -> Vector3:
	return _offset


func set_camera_view(center: Vector3, zoom: float) -> void:
	_offset = center
	_limit_pan()
	camera.size = clampf(zoom, MIN_ZOOM, zoom_limit)
	_place_camera()


func focus_site(id: String) -> void:
	var center: Vector3 = SITES[id]["position"]
	set_camera_view(center + Vector3(0, 0, 1.32), minf(camera.size, DEFAULT_ZOOM))


func _make_terrain() -> void:
	var ground := MeshInstance3D.new()
	var surface := PlaneMesh.new()
	surface.size = Vector2(100, 100)
	ground.mesh = surface
	ground.position.y = VALLEY_FLOOR
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ground_material = ShaderMaterial.new()
	_ground_material.shader = VALLEY_GROUND
	ground.material_override = _ground_material
	_field.add_child(ground)
	_terrace(Vector3(-0.72, -0.11, -8.70), Vector2(4.06, 4.14), "#455f56", 0.25)
	_terrace(Vector3(-0.45, 0.04, -5.25), Vector2(4.35, 3.65), "#4b655e", 0.27)
	_terrace(Vector3(-0.39, -0.10, -0.68), Vector2(5.23, 4.30), "#526b5c", 0.08)
	_terrace(Vector3(-0.05, -0.14, 4.10), Vector2(3.91, 3.19), "#546a57", 0.16)
	_terrace(Vector3(-6.49, -0.14, -1.08), Vector2(2.13, 2.70), "#516560", 0.12)
	_terrace(Vector3(-6.94, -0.10, 2.70), Vector2(2.37, 2.47), "#476752", 0.28)
	_terrace(Vector3(5.86, -0.16, 4.75), Vector2(2.31, 2.83), "#546e52", 0.17)
	_terrace(Vector3(5.67, -0.16, -2.85), Vector2(2.37, 2.91), "#4e6a60", 0.34)

	_road(PATH, 1.10)
	for street in Layout.TOWN_STREETS:
		_road(street, 0.81)
	for lane in Layout.COUNTRY_LANES:
		_road(lane, 0.70, true)
	_footbridge(Layout.WOODS_CROSSING)
	_footbridge(Layout.GARDEN_CROSSING)
	_architecture.square(_field, Layout.SQUARE * Layout.SPACING)
	_street_stalls = Node3D.new()
	_field.add_child(_street_stalls)
	_architecture.trader(_street_stalls)
	_architecture.stall(_street_stalls, Vector3(-1.52, -0.005, 1.83) * Layout.SPACING, 0.85, "#67547e")
	_architecture.stall(_street_stalls, Vector3(1.12, -0.09, 4.35) * Layout.SPACING, -0.29, "#73517a")
	for lantern in [Vector3(-2.48, 0.04, -3.49), Vector3(1.59, 0.04, -3.30),
			Vector3(-0.99, 0.055, -1.50), Vector3(0.59, 0.055, 1.51),
			Vector3(-3.83, -0.08, 1.69), Vector3(3.04, -0.10, 5.05), Vector3(5.91, -0.09, 5.26)]:
		_lantern(lantern * Layout.SPACING)
	_landscape()
	_bake_landscape()


func _bake_landscape() -> void:
	# Keep local bounds for frustum culling and nearby lights.
	var sectors := {}
	for part in _field.get_children():
		if not part is MeshInstance3D or not part.material_override is StandardMaterial3D:
			continue
		var sector := Vector2i(floori(part.position.x / 5.0), floori(part.position.z / 5.0))
		if not sectors.has(sector):
			sectors[sector] = []
		sectors[sector].append(part)
	for parts: Array in sectors.values():
		_architecture.bake_parts(_field, parts)


func _landscape() -> void:
	for location in [Vector3(-2.72, -0.11, -9.76), Vector3(-1.27, -0.11, -10.51), Vector3(1.71, -0.11, -9.62),
			Vector3(-2.97, -0.03, -6.11), Vector3(-3.45, -0.05, -5.18), Vector3(-2.94, -0.04, -7.18),
			Vector3(1.80, -0.03, -7.60), Vector3(2.72, -0.03, -7.06), Vector3(-3.78, -0.12, -2.48),
			Vector3(-4.29, -0.10, 0.65), Vector3(-8.35, -0.11, 1.70), Vector3(-7.90, -0.11, 2.57),
			Vector3(-7.74, -0.11, 3.30), Vector3(-8.42, -0.13, 3.51), Vector3(-7.31, -0.14, 4.45),
			Vector3(-7.02, -0.13, 0.81), Vector3(-7.45, -0.15, -0.25), Vector3(-7.83, -0.14, -1.33),
			Vector3(7.04, -0.16, 5.65), Vector3(5.52, -0.16, 6.82), Vector3(6.83, -0.16, 6.39),
			Vector3(7.28, -0.16, -4.25), Vector3(5.63, -0.16, -5.35), Vector3(6.96, -0.16, -3.08),
			Vector3(-2.41, -0.13, 5.63), Vector3(-1.89, -0.14, 6.12), Vector3(-0.80, -0.14, 6.82)]:
		_tree(location * Layout.SPACING, 0.80 + 0.51 * absf(sin(location.x * 4.3 + location.z)))
	for center in [Vector3(6.87, -0.14, 3.76), Vector3(5.47, -0.14, 3.29), Vector3(5.47, -0.14, 5.88)]:
		for i in 4:
			var pos: Vector3 = center * Layout.SPACING + Vector3(i * 0.14, 0.11, sin(i * 3.0) * 0.14)
			_solid(_field, pos, Vector3(0.25, 0.27, 0.27), "#63876a", 10)
			_solid(_field, pos + Vector3.UP * 0.14, Vector3(0.10, 0.10, 0.10), "#ad92be", 10)
	for stone in [Vector3(-7.43, -0.11, -2.55), Vector3(-6.57, -0.12, -3.23),
			Vector3(-5.46, -0.12, -2.98), Vector3(5.03, -0.15, -3.03), Vector3(6.71, -0.15, -4.44)]:
		_solid(_field, stone * Layout.SPACING + Vector3.UP * 0.23, Vector3(0.78, 0.67, 0.69), "#63727b", 10)

	var rng := RandomNumberGenerator.new()
	rng.seed = 74260
	for index in 24:
		var side := -1.0 if index % 2 == 0 else 1.0
		var edge := Vector3(side * rng.randf_range(4.3, 10.6), VALLEY_FLOOR + 0.10, rng.randf_range(-10.5, 9.0)) * Layout.SPACING
		var stone := _solid(_field, edge, Vector3(rng.randf_range(0.3, 1.0), rng.randf_range(0.28, 0.64), rng.randf_range(0.5, 1.1)), "#565b55", 10)
		stone.rotation.y = rng.randf() * TAU
	for index in 26:
		var tuft := Vector3(rng.randf_range(-12.0, 12.0), VALLEY_FLOOR + 0.11, rng.randf_range(-14.0, 13.0))
		var height := rng.randf_range(0.20, 0.43)
		_solid(_field, tuft, Vector3(0.32, height, 0.27), LEAF_DARK, 7)
		_solid(_field, tuft + Vector3(0.18, 0.04, -0.09), Vector3(0.22, height * 1.15, 0.22), LEAF_LIGHT, 7)


func _road(points: Array, width: float, country := false) -> void:
	for index in points.size() - 1:
		_path_segment(points[index] * Layout.SPACING, points[index + 1] * Layout.SPACING, width, country)


func _footbridge(ends: Array) -> void:
	var start: Vector3 = ends[0] * Layout.SPACING
	var finish: Vector3 = ends[1] * Layout.SPACING
	var center := (start + finish) * 0.5
	var direction := (finish - start).normalized()
	var crosswise := Vector3(direction.z, 0, -direction.x)
	var angle := atan2(direction.x, direction.z)
	var length := start.distance_to(finish)
	for row in 5:
		var pos := start.lerp(finish, (float(row) + 0.5) / 5.0)
		var plank := _box(_field, pos, Vector3(0.84, 0.087, length / 5.0 + 0.012), "#947861" if row % 2 == 0 else "#a58a6f")
		plank.rotation.y = angle
	for side in [-0.41, 0.41]:
		var handrail := _box(_field, center + crosswise * side + Vector3.UP * 0.27, Vector3(0.047, 0.050, length), "#715d58")
		handrail.rotation.y = angle
		for endpoint in ends:
			_box(_field, endpoint + crosswise * side + Vector3.UP * 0.12, Vector3(0.082, 0.31, 0.079), "#8c6d5d")



func _terrace(center: Vector3, width: Vector2, moss: String, rotation: float) -> void:
	center *= Layout.SPACING
	width *= Layout.GROUND_SPACING
	var cliff := _cylinder(_field, center + Vector3(0, -0.98, 0), width.x, width.x * 0.88, 1.48, "#494e50", 20)
	cliff.scale.z = width.y / width.x
	cliff.rotation.y = rotation
	var top := _cylinder(_field, center + Vector3(0, -0.24, 0), width.x * 0.94, width.x, 0.49, moss, 20)
	top.scale.z = width.y / width.x
	top.rotation.y = rotation


func _path_segment(a: Vector3, b: Vector3, width: float, country: bool) -> void:
	var length := a.distance_to(b)
	var angle := atan2(b.x - a.x, b.z - a.z)
	var route := _box(_field, (a + b) * 0.5 + Vector3(0, -0.005, 0), Vector3(width, 0.045, length + 0.12), "#87785d" if country else "#625d62")
	route.rotation.y = angle
	var stones := maxi(1, ceili(length / (0.66 if country else 0.40)))
	for index in stones:
		var center := a.lerp(b, (index + 0.5) / stones) + Vector3(0, 0.022, 0)
		var colors := ["#a28f6d", "#978664", "#aa9370"] if country else ["#8b817b", "#948578", "#83777a"]
		var flag := _box(_field, center, Vector3(width * (0.90 + 0.07 * (index % 2)), 0.038, length / stones - 0.035), colors[index % 3])
		flag.rotation.y = angle + (0.012 if index % 2 == 0 else -0.013)


func _build_site(root: Node3D, id: String) -> void:
	match id:
		"academie":
			_architecture.academy(root)
		"serre":
			_architecture.conservatory(root)
		"atelier":
			_architecture.shops(root)
		"futaie":
			_timber_yard(root, false)
		"jardin":
			_foundation(root, Vector3(1.65, 0.14, 1.35))
			for row in [-0.43, 0.0, 0.43]:
				_box(root, Vector3(row, 0.11, 0), Vector3(0.28, 0.15, 0.94), "#b19d78")
				for bed in [-0.32, 0.0, 0.32]:
					_solid(root, Vector3(row, 0.25, bed), Vector3(0.24, 0.29, 0.24), "#6a987a", 12)
		"observatoire":
			_foundation(root, Vector3(1.68, 0.24, 1.5))
			_cylinder(root, Vector3(0, 0.46, 0), 0.50, 0.67, 0.75, "#8791a4", 16)
			_cylinder(root, Vector3(0, 0.91, 0), 0.17, 0.64, 0.26, "#53677f", 16)
			_crystal(root, Vector3(0, 1.29, 0), "#9be2e7", 0.22)
		_: _district_building(root, id)
	var parts := []
	for part in root.get_children():
		if part is MeshInstance3D and part.material_override != null and not part.has_meta("height"):
			parts.append(part)
	_architecture.bake_parts(root, parts)


func _district_building(root: Node3D, building: String) -> void:
	_foundation(root, Vector3(1.82, 0.18, 1.54))
	match building:
		"mur":
			_box(root, Vector3(0, 0.47, 0), Vector3(1.78, 0.65, 0.37), "#8c909d")
			for x in [-0.78, -0.4, 0, 0.4, 0.78]:
				_box(root, Vector3(x, 0.84, 0), Vector3(0.20, 0.23, 0.35), "#a3a0a1")
			for x in [-0.88, 0.88]:
				_cylinder(root, Vector3(x, 0.48, 0), 0.21, 0.29, 0.88, "#777e91", 10)
		"scierie":
			_timber_yard(root, true)
		"carriere":
			for x in [-0.53, -0.06, 0.44]:
				_solid(root, Vector3(x, 0.33 + (0.12 if x < 0 else 0.0), 0.0),
					Vector3(0.58, 0.7, 0.67), "#8994a0", 9)
			_box(root, Vector3(0.20, 0.20, 0.64), Vector3(0.57, 0.24, 0.22), "#aaa099")
		"infirmerie":
			_cylinder(root, Vector3(0, 0.59, 0), 0.70, 0.76, 1.02, "#aaa5a0", 12)
			_solid(root, Vector3(0, 1.14, 0), Vector3(1.46, 0.70, 1.46), "#57767d", 16)
			_cylinder(root, Vector3(0, 1.04, 0), 0.74, 0.74, 0.09, "#b8ab9e", 12)
			for x in [-0.38, 0.0, 0.38]:
				_window(root, Vector3(x, 0.62, 0.75 - absf(x) * 0.48), 0.20, 0.49, "#a9ddcb")
			_crystal(root, Vector3(0, 1.67, 0), "#a6ddd1", 0.24)
		"caserne":
			_box(root, Vector3(0, 0.51, 0), Vector3(1.57, 0.82, 1.14), "#817d91")
			_roof(root, Vector3(0, 0.91, 0), 1.72, 1.25, 0.32, "#515670", "#898595")
			for x in [-0.56, 0.56]:
				_banner(root, Vector3(x, 0.51, 0.605), "#864f60")
			_window(root, Vector3(0, 0.33, 0.605), 0.29, 0.49, "#ca9672")
		"ecurie":
			_box(root, Vector3(0, 0.55, -0.46), Vector3(1.58, 0.93, 0.16), "#957a68")
			_roof(root, Vector3(0, 1.06, -0.20), 1.71, 1.04, 0.33, "#515969", "#987f66")
			for x in [-0.74, 0.0, 0.74]:
				_box(root, Vector3(x, 0.60, 0.27), Vector3(0.12, 1.03, 0.14), "#a58c73")
			for x in [-0.38, 0.38]:
				_box(root, Vector3(x, 0.31, 0.29), Vector3(0.58, 0.34, 0.07), "#9c8066")
				_box(root, Vector3(x, 0.40, 0.68), Vector3(0.44, 0.17, 0.25), "#b29269")
		"marche":
			for x in [-0.43, 0.43]:
				_cylinder(root, Vector3(x, 0.75, 0), 0.02, 0.46, 0.46,
					"#a76e78" if x < 0 else "#698e8a", 8)
				_box(root, Vector3(x, 0.25, 0.11), Vector3(0.54, 0.27, 0.42), "#b18f6b")
				for pole in [-0.30, 0.30]:
					_box(root, Vector3(x + pole, 0.31, 0.05), Vector3(0.048, 0.55, 0.048), "#796554")
		"bibliotheque":
			_cylinder(root, Vector3(0, 0.64, 0), 0.54, 0.62, 1.1, "#9b8ca0", 12)
			_cylinder(root, Vector3(0, 1.38, 0), 0.17, 0.67, 0.45, "#4e577c", 12)
			_window(root, Vector3(0, 0.79, 0.59), 0.30, 0.48, "#bbaddd")
			_banner(root, Vector3(0.32, 0.45, 0.54), "#635583")
		"grenier":
			for x in [-0.34, 0.34]:
				_cylinder(root, Vector3(x, 0.54, 0), 0.29, 0.32, 0.88, "#b39067", 10)
				_cylinder(root, Vector3(x, 1.09, 0), 0.04, 0.37, 0.33, "#77664f", 10)
				_cylinder(root, Vector3(x, 0.53, 0), 0.325, 0.33, 0.09, "#716477", 10)


func _foundation(root: Node3D, dimensions: Vector3, color := "#65707d") -> void:
	_box(root, Vector3(0, dimensions.y * 0.5 - 0.03, 0), dimensions, color)


func _timber_yard(root: Node3D, mill: bool) -> void:
	_foundation(root, Vector3(1.80, 0.15, 1.52), "#74736f")
	_box(root, Vector3(-0.29, 0.53, -0.50), Vector3(1.16, 0.78, 0.15), "#806b61")
	_roof(root, Vector3(-0.28, 0.97, -0.21), 1.25, 1.09, 0.30, "#475466", "#8c7364")
	for x in [-0.80, 0.25]:
		_box(root, Vector3(x, 0.56, 0.27), Vector3(0.145, 0.97, 0.15), "#a89172")
		_box(root, Vector3(x, 0.24, 0.27), Vector3(0.20, 0.22, 0.20), "#8a8890")
	for index in 4:
		var x := 0.42 + (index % 2) * 0.24
		var y := 0.22 + floori(index / 2.0) * 0.17
		var trunk := _cylinder(root, Vector3(x, y, 0.40), 0.098, 0.11, 0.75, "#ad8969", 10)
		trunk.rotation.x = PI / 2
		_cylinder(root, Vector3(x, y, 0.786), 0.069, 0.069, 0.016, "#d2ab7a", 10).rotation.x = PI / 2
	if mill:
		var wheel := _cylinder(root, Vector3(-0.25, 0.69, 0.33), 0.34, 0.34, 0.08, "#a2acac", 16)
		wheel.rotation.x = PI / 2
		for spoke in 4:
			var bar := _box(root, Vector3(-0.25, 0.69, 0.382), Vector3(0.035, 0.62, 0.019), "#4d5664")
			bar.rotation.z = float(spoke) * PI / 4
	else:
		_box(root, Vector3(-0.31, 0.43, 0.35), Vector3(0.59, 0.11, 0.41), "#a98866")
		_solid(root, Vector3(-0.30, 0.55, 0.38), Vector3(0.16, 0.20, 0.16), "#f3ba72", 12, true)


func _roof(root: Node3D, pos: Vector3, span: float, length: float, rise: float, roof: String, gable: String) -> void:
	var half := span * 0.5
	var depth := length * 0.5
	var pitch := atan2(rise, half)
	var run := sqrt(half * half + rise * rise)
	for side in [-1.0, 1.0]:
		var slope := _box(root, pos + Vector3(side * half * 0.5, rise * 0.5, 0), Vector3(run + 0.08, 0.07, length), roof)
		slope.rotation.z = -side * pitch
		for row in [0.25, 0.52, 0.79]:
			var bar := _box(root, pos + Vector3(side * half * row, rise * (1.0 - row) + 0.047, 0), Vector3(0.026, 0.024, length), roof)
			bar.rotation.z = -side * pitch
	var faces := SurfaceTool.new()
	faces.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sign_z in [-1.0, 1.0]:
		var start := Vector3(-half + 0.04, 0, sign_z * (depth - 0.04))
		var tip := Vector3(0, rise - 0.045, sign_z * (depth - 0.04))
		var end := Vector3(half - 0.04, 0, sign_z * (depth - 0.04))
		for vertex in ([start, tip, end] if sign_z > 0.0 else [end, tip, start]):
			faces.add_vertex(vertex)
	faces.generate_normals()
	_mesh(root, pos, faces.commit(), gable, false)
	_box(root, pos + Vector3(0, rise + 0.025, 0), Vector3(0.075, 0.069, length + 0.058), "#596276")


func _window(root: Node3D, pos: Vector3, width: float, height: float, color: String, lit := true) -> void:
	_box(root, pos, Vector3(width + 0.048, height * 0.88, 0.051), "#494856")
	var arch := _solid(root, pos + Vector3(0, height * 0.37, 0.0), Vector3(width + 0.052, width + 0.06, 0.055), "#716577", 16)
	arch.position.z += 0.01
	_box(root, pos + Vector3(0, 0, 0.031), Vector3(width, height * 0.84, 0.040), color, lit)
	_solid(root, pos + Vector3(0, height * 0.37, 0.051), Vector3(width * 0.91, width, 0.031), color, 16, lit)
	_box(root, pos + Vector3(0, 0.0, 0.060), Vector3(0.028, height * 0.97, 0.023), "#6e5866")
	_box(root, pos + Vector3(0, 0.05, 0.060), Vector3(width + 0.015, 0.027, 0.023), "#6e5866")


func _banner(root: Node3D, pos: Vector3, color: String) -> void:
	_box(root, pos, Vector3(0.19, 0.38, 0.035), color)
	_box(root, pos + Vector3(0, 0.19, 0.016), Vector3(0.23, 0.028, 0.034), "#be9a75")
	_box(root, pos + Vector3(0, 0.001, 0.024), Vector3(0.039, 0.083, 0.024), "#d3b187")


func _chimney(root: Node3D, pos: Vector3, color: String) -> void:
	_box(root, pos, Vector3(0.215, 0.77, 0.18), color)
	_box(root, pos + Vector3(0, 0.35, 0), Vector3(0.305, 0.11, 0.27), color)
	_box(root, pos + Vector3(0, 0.408, 0), Vector3(0.19, 0.025, 0.17), "#494752")


func _window_light(root: Node3D, pos: Vector3, tint: String, strength: float) -> void:
	var glow := OmniLight3D.new()
	glow.position = pos
	glow.light_color = Color(tint)
	glow.light_energy = strength
	glow.omni_range = 2.2
	root.add_child(glow)


func _tree(pos: Vector3, height: float) -> void:
	_cylinder(_field, pos + Vector3(0, height * 0.36, 0), 0.065, 0.14, height * 0.75, "#625357", 10)
	_solid(_field, pos + Vector3(-0.07, height * 0.89, 0), Vector3(0.77, 0.92, 0.74) * height, LEAF_DARK, 14)
	_solid(_field, pos + Vector3(0.15, height * 1.15, -0.06), Vector3(0.66, 0.86, 0.66) * height, LEAF_LIGHT, 14)
	_solid(_field, pos + Vector3(-0.19, height * 1.14, -0.02), Vector3(0.57, 0.62, 0.65) * height, LEAF_MID, 14)


func _lantern(pos: Vector3) -> void:
	_cylinder(_field, pos + Vector3(0, 0.20, 0), 0.042, 0.075, 0.44, "#5f596c", 10)
	_solid(_field, pos + Vector3(0, 0.49, 0), Vector3(0.16, 0.21, 0.16), "#ffd39a", 12, true)
	_cylinder(_field, pos + Vector3(0, 0.60, 0), 0.0, 0.122, 0.12, "#6d5e65", 8)
	_window_light(_field, pos + Vector3(0, 0.49, 0), "#ffbf79", 0.25)


func _crystal(parent: Node3D, pos: Vector3, color: String, height: float) -> void:
	var gem := _cylinder(parent, pos, 0.0, height * 0.37, height, color, 5, true)
	gem.set_meta("height", pos.y)
	_magic.append(gem)


func _add_walker(index: int) -> void:
	var person := Node3D.new()
	_field.add_child(person)
	_cylinder(person, Vector3(0, 0.17, 0), 0.10, 0.19, 0.34, ["#e3a475", "#7799c4", "#ac86b2", "#d5bb79"][index], 6)
	_solid(person, Vector3(0, 0.39, 0.02), Vector3(0.25, 0.24, 0.23), "#e3c5a1", 6)
	_cylinder(person, Vector3(0, 0.53, 0), 0.015, 0.17, 0.24, "#485b79", 6)
	_walkers.append(person)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or not RenderingServer.render_loop_enabled:
		return
	_time += delta
	var length := PATH.size() - 1
	for i in _walkers.size():
		var walker := _walkers[i]
		if not walker.visible:
			continue
		var step := length - absf(length - fposmod(_time * 0.31 + i * 2.1, length * 2.0))
		var segment := mini(floori(step), length - 1)
		walker.position = PATH[segment].lerp(PATH[segment + 1], step - segment) * Layout.SPACING \
			+ Vector3(i * 0.16 - 0.18, absf(sin(_time * 8.0 + i)) * 0.065, 0)
	var float_height := sin(_time * 1.9) * 0.09
	for gem in _magic:
		if gem.is_visible_in_tree():
			gem.rotation.y += delta
			gem.position.y = gem.get_meta("height") + float_height


func _create_marker(id: String) -> void:
	var marker := Ui.button("")
	marker.name = "site_" + id
	marker.custom_minimum_size = Vector2(43, 43)
	# Clicking and dragging both start on the scene, even directly over a site.
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.add_theme_font_size_override("font_size", 13)
	marker.add_theme_constant_override("h_separation", 4)
	marker.pressed.connect(func() -> void: site_selected.emit(id))
	add_child(marker)
	_markers[id] = marker


func _place_markers() -> void:
	if camera == null or _viewport.size.x < 2 or _viewport.size.y < 2:
		return
	var safe := SafeArea.bounds(size, safe_insets)
	for id in _markers:
		var marker: Button = _markers[id]
		var point: Vector3 = SITES[id]["position"] + Vector3.UP * float(SITES[id]["size"]) * 0.48
		if id == active_site:
			point += Vector3.UP * 0.57
		var screen := camera.unproject_position(point) * size / Vector2(_viewport.size)
		marker.size = marker.get_combined_minimum_size()
		var position_on_screen := (screen - marker.size * 0.5).round()
		marker.position = Vector2(clampf(position_on_screen.x, safe.position.x + 8.0,
			maxf(safe.position.x + 8.0, safe.end.x - marker.size.x - 8.0)), position_on_screen.y)
		marker.visible = (_site_accessible(id) or _next_frontier(id)) and screen.x >= 20.0 and screen.x <= size.x - 20.0 \
			and screen.y >= 68.0 and screen.y <= size.y - 70.0 and safe.encloses(marker.get_rect())


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_track_touch(event)
		accept_event()
	elif event is InputEventScreenDrag and _touch_points.has(event.index):
		_track_drag(event)
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var factor := 0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.14
		_zoom_at(camera.size * factor, event.position)
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.pressed:
			_start_pan(event.position, event.double_click)
		else:
			_end_pan(event.position)
		accept_event()
	elif event is InputEventMouseMotion and _pressed and _finger == -1:
		_pan(event.position, event.relative)
		accept_event()


func _input(event: InputEvent) -> void:
	# Keep a gesture that began on the map when a finger crosses a building badge.
	if event is InputEventScreenTouch:
		var joins_map: bool = event.pressed and not _touch_points.is_empty() and not _touch_points.has(event.index)
		var leaves_map: bool = not event.pressed and _touch_points.has(event.index)
		if joins_map or leaves_map:
			var touch := event.duplicate() as InputEventScreenTouch
			touch.position = get_global_transform_with_canvas().affine_inverse() * event.position
			# Selecting the trader can remove this stage from the viewport.
			get_viewport().set_input_as_handled()
			_track_touch(touch)
	elif event is InputEventScreenDrag and _touch_points.size() >= 2 and _touch_points.has(event.index):
		var drag := event.duplicate() as InputEventScreenDrag
		drag.position = get_global_transform_with_canvas().affine_inverse() * event.position
		_track_drag(drag)
		get_viewport().set_input_as_handled()


func _track_touch(event: InputEventScreenTouch) -> void:
	if event.canceled:
		cancel_gesture()
		return
	if event.pressed:
		_touch_points[event.index] = event.position
		if _touch_points.size() == 1:
			_finger = event.index
			_start_pan(event.position, event.double_tap)
		elif _touch_points.size() == 2:
			var points := _touch_points.values()
			_pinch_distance = points[0].distance_to(points[1])
			_dragging = true
		return
	if not _touch_points.has(event.index):
		return
	_touch_points.erase(event.index)
	_pinch_distance = 0.0
	if _touch_points.is_empty():
		_end_pan(event.position)
		_finger = -1
	else:
		_finger = _touch_points.keys()[0]
		_gesture_start = _touch_points[_finger]
		_dragging = true
		if _touch_points.size() >= 2:
			var points := _touch_points.values()
			_pinch_distance = points[0].distance_to(points[1])


func cancel_gesture() -> void:
	_touch_points.clear()
	_finger = -1
	_pinch_distance = 0.0
	_pressed = false
	_dragging = false


func _track_drag(event: InputEventScreenDrag) -> void:
	_touch_points[event.index] = event.position
	if _touch_points.size() >= 2:
		var points := _touch_points.values()
		var distance: float = points[0].distance_to(points[1])
		if _pinch_distance > 4.0 and distance > 4.0:
			var midpoint: Vector2 = (points[0] + points[1]) * 0.5
			_zoom_at(camera.size * _pinch_distance / distance, midpoint)
		_pinch_distance = distance
	elif event.index == _finger:
		_pan(event.position, event.relative)


func _zoom_at(wanted: float, midpoint: Vector2) -> void:
	var anchor := _ground_point(midpoint)
	camera.size = clampf(wanted, MIN_ZOOM, zoom_limit)
	_offset += anchor - _ground_point(midpoint)
	_limit_pan()
	_place_camera()


func _ground_point(screen: Vector2) -> Vector3:
	var pixel := screen * Vector2(_viewport.size) / size.maxf(1.0)
	var origin := camera.project_ray_origin(pixel)
	var direction := camera.project_ray_normal(pixel)
	return origin - direction * (origin.y / direction.y)


func _start_pan(at: Vector2, double_tap := false) -> void:
	_gesture_start = at
	_dragging = false
	_pressed = true
	_double_tap = double_tap


func _pan(at: Vector2, movement: Vector2) -> void:
	if at.distance_to(_gesture_start) > 9.0:
		_dragging = true
	if not _dragging:
		return
	var right := camera.basis.x
	var depth := camera.basis.y
	_offset -= (right * movement.x - depth * movement.y) * camera.size / maxf(size.y, 1.0)
	_limit_pan()
	_place_camera()


func _limit_pan() -> void:
	_offset = Vector3(clampf(_offset.x, -8.7 * Layout.SPACING.x, 8.7 * Layout.SPACING.x), 0,
		clampf(_offset.z, -8.0 * Layout.SPACING.z, 8.4 * Layout.SPACING.z))


func _end_pan(at: Vector2) -> void:
	if not _pressed:
		return
	_pressed = false
	if _dragging or camera == null:
		return
	if safe_insets != Vector4i.ZERO and not SafeArea.bounds(size, safe_insets).has_point(at):
		return
	if _double_tap:
		reset_camera()
		return
	var landmark := _landmark_at(at)
	if landmark == "comptoir":
		market_selected.emit()
		return
	if not landmark.is_empty():
		site_selected.emit(landmark)
		return
	var closest := ""
	var range_px := 47.0
	for id in SITES:
		if not _site_accessible(id) and not _next_frontier(id):
			continue
		var center: Vector3 = SITES[id]["position"] + Vector3.UP * SITES[id]["size"] * 0.49
		var screen := camera.unproject_position(center) * size / Vector2(_viewport.size)
		var distance: float = screen.distance_to(at)
		if distance < range_px:
			range_px = distance
			closest = id
	if closest.is_empty():
		ground_selected.emit()
	else:
		site_selected.emit(closest)


func _landmark_at(screen: Vector2) -> String:
	var pixel := screen * Vector2(_viewport.size) / size.maxf(1.0)
	var origin := camera.project_ray_origin(pixel)
	var direction := camera.project_ray_normal(pixel)
	var closest := ""
	var distance := INF
	var landmarks := {
		"academie": [SITES["academie"]["position"], Architecture.ACADEMY_OUTLINE],
		"atelier": [SITES["atelier"]["position"], Architecture.SHOP_OUTLINE],
		"comptoir": [Architecture.TRADER_POSITION, Architecture.TRADER_OUTLINE],
	}
	for id in landmarks:
		if id != "academie" and not _street_stalls.visible:
			continue
		var base: Vector3 = landmarks[id][0]
		for volume: AABB in landmarks[id][1]:
			var hit: Variant = volume.intersects_ray(origin - base, direction)
			if hit == null:
				continue
			var depth := origin.distance_squared_to(hit + base)
			if depth < distance:
				distance = depth
				closest = id
	return closest


func _material(color: String, glow: bool) -> StandardMaterial3D:
	var key := color + str(glow)
	if not _materials.has(key):
		var finish := StandardMaterial3D.new()
		finish.albedo_color = Color(color)
		finish.roughness = 0.92
		finish.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		if glow:
			finish.emission_enabled = true
			finish.emission = Color(color)
			finish.emission_energy_multiplier = 0.47
		_materials[key] = finish
	return _materials[key]


func _mesh(parent: Node3D, pos: Vector3, shape: Mesh, color: String, glow: bool) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.material_override = _material(color, glow)
	part.position = pos
	parent.add_child(part)
	return part


func _box(parent: Node3D, pos: Vector3, dimensions: Vector3, color: String, glow := false) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = dimensions
	return _mesh(parent, pos, shape, color, glow)


func _cylinder(parent: Node3D, pos: Vector3, top: float, bottom: float, height: float, color: String, facets: int, glow := false) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = top
	shape.bottom_radius = bottom
	shape.height = height
	shape.radial_segments = facets
	shape.rings = 0
	return _mesh(parent, pos, shape, color, glow)


func _solid(parent: Node3D, pos: Vector3, dimensions: Vector3, color: String, facets: int, glow := false) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radial_segments = facets
	shape.rings = 5
	var part := _mesh(parent, pos, shape, color, glow)
	part.scale = dimensions
	return part
