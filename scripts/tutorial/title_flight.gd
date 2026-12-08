extends RefCounted
## Caméra de l’accueil, posée sur la même scène que la cité jouable.

const Ui = preload("res://scripts/ui.gd")
const CityStage = preload("res://scripts/city_stage.gd")
const Layout = preload("res://scripts/city_layout.gd")
const ORBIT_PERIOD := 96.0
const SAMPLE_INTERVAL := 1.0 / 30.0


class Director extends Node:
	var stage: CityStage
	var elapsed := 0.0
	var _sample_time := 0.0
	var _mouse: Control.MouseBehaviorRecursive
	var _focus: Control.FocusBehaviorRecursive
	var _input: bool
	var _center: Vector3
	var _zoom: float
	var _intent: Dictionary
	var _limit_fps: bool
	var _previous_fps := -1

	func _init(target: CityStage, limit_fps := false) -> void:
		name = "CameraGenerique"
		stage = target
		_limit_fps = limit_fps and OS.has_feature("ios")
		_mouse = stage.mouse_behavior_recursive
		_focus = stage.focus_behavior_recursive
		_input = stage.is_processing_input()
		stage.settle_camera()
		_center = stage.camera_offset()
		_zoom = stage.camera.size
		_intent = stage.camera_intent(true)
		stage.cancel_gesture()
		stage.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		stage.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
		stage.set_process_input(false)
		for decoration in stage.get_children():
			if decoration is BaseButton:
				decoration.hide()
		stage.camera_director = func(eye: Camera3D) -> float: return pose(eye, elapsed)
		stage._place_camera()

	func _enter_tree() -> void:
		if _limit_fps:
			_previous_fps = Engine.max_fps
			Engine.max_fps = 30

	func _exit_tree() -> void:
		_restore_fps()

	func _restore_fps() -> void:
		if _previous_fps >= 0:
			Engine.max_fps = _previous_fps
			_previous_fps = -1

	func _process(delta: float) -> void:
		if not stage.is_visible_in_tree() or not RenderingServer.render_loop_enabled \
				or not Ui.Motion.has_movement() or Ui.Motion.power_saving():
			return
		elapsed = fposmod(elapsed + delta, ORBIT_PERIOD)
		_sample_time += delta
		if _sample_time >= SAMPLE_INTERVAL:
			_sample_time = fposmod(_sample_time, SAMPLE_INTERVAL)
			stage._place_camera()

	## Arc lent devant l’Académie, avec le parvis et les rues au premier plan.
	static func pose(eye: Camera3D, at: float) -> float:
		var azimuth := 0.16 + sin(at / ORBIT_PERIOD * TAU) * 0.46
		var aim := Layout.ACADEMY + Vector3(0, 1.9, 1.7)
		var bearing := Vector3(0, 0.57, 1).normalized().rotated(Vector3.UP, azimuth)
		var distance := 32.0
		eye.projection = Camera3D.PROJECTION_PERSPECTIVE
		eye.fov = 54.0
		# Le rejet emploie une enveloppe un peu plus large que le cadre en perspective.
		eye.size = 42.0
		eye.position = aim + bearing * distance
		eye.look_at(aim)
		eye.far = 185.0
		return distance

	func release() -> void:
		set_process(false)
		_limit_fps = false
		_restore_fps()
		stage.camera_director = Callable()
		stage.mouse_behavior_recursive = _mouse
		stage.focus_behavior_recursive = _focus
		stage.set_process_input(_input)
		stage.restore_camera(_center, _zoom, _intent, true)
		stage._place_markers()
		stage = null
