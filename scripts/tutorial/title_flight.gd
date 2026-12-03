extends "res://scripts/city_stage.gd"
## Le même décor que dans la partie, avec une caméra de générique et sans commandes.

const TRAVEL := 9.0
var elapsed := 0.0
var _sample_time := 0.0


func populate(city: World) -> void:
	lots = city.lots
	levels = city.levels
	lot_levels = city.lot_levels
	lot_requirements = World.LOT_REQUIREMENTS
	for site: String in World.LOTS:
		lot_access[site] = city.lot_unlocked(site)
	active_site = city.construction_site(city.jobs.get("construction", {}).get("id", ""))
	mages = city.mages
	population = city.population
	workers = city.worker_assignments()


func _ready() -> void:
	elapsed = 0.0 if Ui.Motion.has_movement() and not Ui.Motion.power_saving() else TRAVEL
	super._ready()
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	set_process_input(false)
	for decoration in get_children():
		if decoration is BaseButton:
			decoration.hide()
	_place_camera()


func _orient_camera(_center: Vector3, _zoom: float) -> float:
	var phase := smoothstep(0.0, TRAVEL, elapsed)
	var aim := Vector3(-0.7, 2.8, -1.6).lerp(Vector3(0.0, 2.3, -3.2), phase)
	var bearing := Vector3(0.43, 0.34, 1.0).lerp(Vector3(-0.16, 0.27, 1.0), phase)
	var distance := lerpf(26.0, 16.8, phase)
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = lerpf(52.0, 45.0, phase)
	# Le rejet de la cité se sert de cette enveloppe orthographique élargie pour les lointains.
	camera.size = 46.0
	camera.position = aim + bearing.normalized() * distance
	camera.look_at(aim)
	camera.far = 185.0
	return distance


func _place_markers() -> void:
	# Les aides interactives appartiennent à la cité jouable.
	pass


func _refresh_fog() -> void:
	if is_instance_valid(_fog_rect):
		_fog_rect.hide()


func _process(delta: float) -> void:
	super._process(delta)
	if elapsed >= TRAVEL or not is_visible_in_tree() or not RenderingServer.render_loop_enabled:
		return
	if not Ui.Motion.has_movement() or Ui.Motion.power_saving():
		elapsed = TRAVEL
	else:
		elapsed = minf(TRAVEL, elapsed + delta)
	_sample_time += delta
	if _sample_time >= 1.0 / 30.0 or elapsed >= TRAVEL:
		_sample_time = 0.0
		_place_camera()
