extends "res://scripts/city_stage.gd"
## Le même décor que dans la partie, avec une caméra de générique et sans commandes.
##
## Démarrage : après l’écran de chargement, l’écran titre ne construit plus ce survol. Il emprunte la cité
## déjà préparée pour la partie et lui pose la même caméra de générique (Director, ci-dessous), puis la
## rend aux coulisses quand le joueur entre à l’Académie.

const TRAVEL := 9.0
var elapsed := 0.0
var _sample_time := 0.0


func populate(city: World) -> void:
	fill(self, city)


## Accorde une scène de cité à une partie chargée (survol, cité préparée par l’écran de chargement).
static func fill(stage: Control, city: World) -> void:
	stage.lots = city.lots
	stage.levels = city.levels
	stage.lot_levels = city.lot_levels
	stage.lot_requirements = World.LOT_REQUIREMENTS
	var access := {}
	for site: String in World.LOTS:
		access[site] = city.lot_unlocked(site)
	stage.lot_access = access
	for site: String in city.construction_jobs():
		stage.construction_due[site] = int(city.construction_at(site)["end"])
	stage.mages = city.mages
	stage.population = city.population
	stage.workers = city.worker_assignments()


func _ready() -> void:
	elapsed = first_pose()
	super._ready()
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	set_process_input(false)
	for decoration in get_children():
		if decoration is BaseButton:
			decoration.hide()
	_place_camera()


static func first_pose() -> float:
	return Director.first_pose()


func _orient_camera(_center: Vector3, _zoom: float) -> float:
	return pose(camera, elapsed)


static func pose(eye: Camera3D, at: float) -> float:
	return Director.pose(eye, at)


func _place_markers() -> void:
	# Les aides interactives appartiennent à la cité jouable.
	pass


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


## Caméra de générique posée sur une cité jouable (celle que la partie reprendra) : même trajet que le
## survol, mêmes aides cachées, aucun geste ; release() rend la cité dans l’état où elle était.
class Director extends Node:
	var stage: Control
	var elapsed := 0.0
	var _sample_time := 0.0
	var _hidden: Array[CanvasItem] = []
	var _mouse := Control.MOUSE_BEHAVIOR_INHERITED
	var _focus := Control.FOCUS_BEHAVIOR_INHERITED
	var _input := true

	static func first_pose() -> float:
		return 0.0 if Ui.Motion.has_movement() and not Ui.Motion.power_saving() else TRAVEL

	## Pose de la caméra de générique à l’instant at du trajet ; renvoie sa distance au sol visé.
	static func pose(eye: Camera3D, at: float) -> float:
		var phase := smoothstep(0.0, TRAVEL, at)
		var aim := Vector3(-0.7, 2.8, -1.6).lerp(Vector3(0.0, 2.3, -3.2), phase)
		var bearing := Vector3(0.43, 0.34, 1.0).lerp(Vector3(-0.16, 0.27, 1.0), phase)
		var distance := lerpf(26.0, 16.8, phase)
		eye.projection = Camera3D.PROJECTION_PERSPECTIVE
		eye.fov = lerpf(52.0, 45.0, phase)
		# Le rejet de la cité se sert de cette enveloppe orthographique élargie pour les lointains.
		eye.size = 46.0
		eye.position = aim + bearing.normalized() * distance
		eye.look_at(aim)
		eye.far = 185.0
		return distance

	func _init(target: Control) -> void:
		name = "CameraGenerique"
		stage = target
		elapsed = first_pose()
		_mouse = stage.mouse_behavior_recursive
		_focus = stage.focus_behavior_recursive
		_input = stage.is_processing_input()
		stage.cancel_gesture()
		stage.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		stage.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
		stage.set_process_input(false)
		for decoration in stage.get_children():
			if decoration is BaseButton and decoration.visible:
				decoration.hide()
				_hidden.append(decoration)
		stage.camera_director = func(eye: Camera3D) -> float: return pose(eye, elapsed)
		stage._place_camera()

	func _process(delta: float) -> void:
		if elapsed >= TRAVEL or not is_instance_valid(stage) or not stage.is_visible_in_tree() \
				or not RenderingServer.render_loop_enabled:
			return
		if not Ui.Motion.has_movement() or Ui.Motion.power_saving():
			elapsed = TRAVEL
		else:
			elapsed = minf(TRAVEL, elapsed + delta)
		_sample_time += delta
		if _sample_time >= 1.0 / 30.0 or elapsed >= TRAVEL:
			_sample_time = 0.0
			stage._place_camera()

	## La cité retrouve son cadrage d’accueil, ses aides et ses gestes.
	func release() -> void:
		if not is_instance_valid(stage):
			return
		stage.camera_director = Callable()
		stage.mouse_behavior_recursive = _mouse
		stage.focus_behavior_recursive = _focus
		stage.set_process_input(_input)
		for decoration: CanvasItem in _hidden:
			if is_instance_valid(decoration):
				decoration.show()
		_hidden.clear()
		stage.reset_camera()
		stage = null
