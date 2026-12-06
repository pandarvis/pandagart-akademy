extends Control
## Lentille de consultation. Le contrôleur de carte conserve le cadrage et le focus d'origine.
signal dismissed
const Ui = preload("res://scripts/ui.gd")
const Data = preload("res://scripts/tile_diorama_data.gd")
const Land = preload("res://scripts/tile_diorama_land.gd")
const Climate = preload("res://scripts/city_climate.gd")
const TURN_LIMIT := 18.0
const DEAD_ZONE := 8.0
var active_cell := ""
var rotation_angle := 0.0
var _info := {}
var _caller: WeakRef
var _viewport: SubViewport
var _picture: TextureRect
var _camera: Camera3D
var _model: Node3D
var _cover: Silhouette
var _coordinates: Label
var _back: Button
var _fade: Tween
var _entry: Tween
var _closed_callback := Callable()
var _generation := 0
var _pending_frame := false
var _opening := false
var _closing := false
var _origin := Vector2.ZERO
var _start_angle := 0.0
var _start_time := 0
var _gesture := ""
var _finger := -2
var _zoom_pose := 1.0

func _ready() -> void:
	name = "DioramaCase"
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	var backdrop := TextureRect.new()
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color("#3e5b57"),Color("#172b2e")])
	var paper := GradientTexture2D.new()
	paper.gradient = gradient
	paper.width = 128
	paper.height = 128
	paper.fill = GradientTexture2D.FILL_RADIAL
	paper.fill_from = Vector2(0.5,0.54)
	paper.fill_to = Vector2(1.09,0.89)
	backdrop.texture = paper
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_back = Ui.button("‹  Retour")
	_back.name = "RetourCarte"
	_back.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_back.position = Vector2(8,6)
	_back.custom_minimum_size = Vector2(80,44)
	_back.accessibility_name = "Retour à la carte"
	_back.pressed.connect(func() -> void: dismissed.emit())
	add_child(_back)
	_coordinates = Ui.label("",14,Color("#c3d1c6"))
	_coordinates.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coordinates.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_coordinates.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_coordinates)
	_coordinates.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_coordinates.offset_left = -103
	_coordinates.offset_right = -11
	_coordinates.offset_top = 7
	_coordinates.offset_bottom = 44
	_cover = Silhouette.new()
	_cover.name = "SilhouetteDeSecours"
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cover)
	_cover.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_cover.offset_left = -90
	_cover.offset_right = 90
	_cover.offset_top = -68
	_cover.offset_bottom = 68
	resized.connect(_fit)
	if active_cell.is_empty():
		hide()

func show_cell(context: Control, id: String) -> void:
	_caller = weakref(context)
	show_description(Data.read(context,id))

func show_description(info: Dictionary) -> void:
	if info.is_empty():
		hide_cell()
		return
	if _info == info and not _closing:
		return
	var same: bool = active_cell == info.id
	var needs_reveal: bool = not same or _pending_frame or _picture == null or _picture.modulate.a < 1.0
	_generation += 1
	var generation := _generation
	_stop_fade()
	_closed_callback = Callable()
	_closing = false
	_info = info.duplicate(true)
	active_cell = info.id
	rotation_angle = rotation_angle if same else 0.0
	_reset_gesture()
	show()
	modulate.a = 1.0
	if not same and DisplayServer.get_name() != "headless":
		var moving := Ui.Motion.has_movement()
		modulate.a = 0.0
		_entry = create_tween()
		_entry.tween_property(self,"modulate:a",1.0,0.12 if moving else 0.08).set_delay(0.12 if moving else 0.0)
	var city: Dictionary = info.city
	var name_of_place := String(city.get("name", Data.Map.title(active_cell)))
	accessibility_name = "Maquette · " + name_of_place
	_coordinates.text = "Case " + active_cell
	_cover.pigment = info.tint
	_cover.city = city
	_cover.texture = Ui.NAV_EMBLEMS["cité"] if not city.is_empty() else Ui.RESOURCE_EMBLEMS.get(info.resource, Ui.NAV_EMBLEMS["territoires"])
	_cover.queue_redraw()
	if _viewport == null:
		_create_viewport()
	if _model != null:
		_model.free()
	var miniature := Land.new()
	_model = miniature
	_viewport.add_child(miniature)
	miniature.build(info, _light(float(info.hour)))
	_model.rotation.y = deg_to_rad(rotation_angle)
	_zoom_pose = 1.0 if same or not Ui.Motion.has_movement() else 0.0
	_fit()
	if not needs_reveal:
		_opening = false
		return
	_opening = true
	_cover.show()
	_picture.modulate.a = 0.0
	_pending_frame = true
	# Dummy rendering cannot produce a first frame; the illustrated fallback stays visible.
	if DisplayServer.get_name() == "headless":
		_pending_frame = false
		_opening = false
		_set_pose(1.0)
		return
	await RenderingServer.frame_post_draw
	if generation == _generation and _pending_frame and is_inside_tree():
		_reveal()

func _wake_once() -> void:
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED if DisplayServer.get_name() == "headless" else SubViewport.UPDATE_ONCE

func _create_viewport() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "VolumeDeCase"
	_viewport.world_3d = World3D.new()
	_viewport.transparent_bg = true
	_wake_once()
	_viewport.gui_disable_input = true
	add_child(_viewport)
	_picture = TextureRect.new()
	_picture.name = "Volume"
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.texture = _viewport.get_texture()
	add_child(_picture)
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# « ‹ Retour » et « Case x:y » passent au-dessus du volume par l’ordre des enfants, sans z_index :
	# un z_index les dessinait aussi par-dessus les Réglages, la galerie ou le Grimoire ouverts
	# au-dessus de la carte (bouton « Retour » fantôme, retour de Kévin du 2026-12-06).
	move_child(_back, -1)
	move_child(_coordinates, -1)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.current = true
	_camera.near = 0.1
	_camera.far = 16.0
	_viewport.add_child(_camera)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_viewport.world_3d.environment = environment
	var sun := DirectionalLight3D.new()
	sun.name = "Soleil"
	_viewport.add_child(sun)

func _light(hour: float) -> float:
	var i := 1
	while i < Climate.LIGHT.size()-1 and hour > float(Climate.LIGHT[i][0]):
		i += 1
	var a: Array = Climate.LIGHT[i-1]
	var b: Array = Climate.LIGHT[i]
	var mix_value := smoothstep(float(a[0]), float(b[0]), hour)
	var moon := lerpf(a[7],b[7],mix_value)
	var sun: DirectionalLight3D = _viewport.get_node("Soleil")
	sun.light_color = Color(a[1]).lerp(Color(b[1]),mix_value)
	sun.light_energy = lerpf(0.61,0.37,moon)
	sun.rotation_degrees = Vector3(-lerpf(a[8],b[8],mix_value), -36, 0)
	var ambient := _viewport.world_3d.environment
	ambient.ambient_light_color = Color(a[2]).lerp(Color(b[2]),mix_value)
	ambient.ambient_light_energy = lerpf(0.47,0.60,moon)
	return moon

func _reveal() -> void:
	_pending_frame = false
	_cover.hide()
	var moving := Ui.Motion.has_movement()
	_fade = create_tween().set_parallel(true)
	_fade.tween_property(_picture, "modulate:a", 1.0, 0.12 if moving else 0.08)
	if moving:
		_fade.tween_method(_set_pose, _zoom_pose, 1.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(0.12)
	else:
		_set_pose(1.0)
	_fade.finished.connect(func() -> void: _opening = false)

func _fit() -> void:
	if _viewport == null or size.x < 2 or size.y < 2:
		return
	var density := minf(1.25, 600.0/maxf(size.x,size.y))
	_viewport.size = Vector2i((size*density).round()).maxi(2)
	_set_pose(_zoom_pose)

func _set_pose(amount: float) -> void:
	_zoom_pose = amount
	if _camera == null:
		return
	var elevation := deg_to_rad(lerpf(55.0,31.0,amount))
	var angle := deg_to_rad(-22.0)
	var goal := Vector3(0,0.30 if not _info.get("city", {}).is_empty() else 0.12,0)
	var distance := 4.5
	var location := goal + Vector3(sin(angle)*cos(elevation),sin(elevation),cos(angle)*cos(elevation))*distance
	_camera.transform = Transform3D(Basis.looking_at(goal-location,Vector3.UP),location)
	_camera.size = maxf(2.07, 2.54 * size.y / maxf(1, size.x)) * lerpf(1.18,1.0,amount)
	_wake_once()

func close_cell(done := Callable()) -> void:
	if not visible or active_cell.is_empty():
		if done.is_valid():
			done.call()
		return
	_generation += 1
	_pending_frame = false
	_reset_gesture()
	_stop_fade()
	_closing = true
	_opening = false
	_fade = create_tween()
	var motion := Ui.Motion.has_movement()
	_fade.tween_property(self,"modulate:a",0.0,0.23 if motion else 0.08).set_trans(Tween.TRANS_SINE if motion else Tween.TRANS_LINEAR)
	_closed_callback = done
	_fade.tween_callback(_complete_close)

func _complete_close() -> void:
	var done := _closed_callback
	hide_cell()
	if done.is_valid():
		done.call()

func hide_cell() -> void:
	_caller = null
	_closed_callback = Callable()
	_generation += 1
	_pending_frame = false
	_opening = false
	_closing = false
	_stop_fade()
	_reset_gesture()
	if is_instance_valid(_picture):
		_picture.free()
	if is_instance_valid(_viewport):
		_viewport.free()
	_picture = null
	_viewport = null
	_camera = null
	_model = null
	_info = {}
	active_cell = ""
	hide()

func _stop_fade() -> void:
	if _entry:
		_entry.kill()
		_entry = null
	if _fade:
		_fade.kill()
		_fade = null

func _reset_gesture() -> void:
	_finger = -2
	_gesture = ""

func _gui_input(event: InputEvent) -> void:
	if _closing or active_cell.is_empty():
		return
	if event is InputEventMagnifyGesture or event is InputEventPanGesture:
		_reset_gesture()
		if _opening:
			dismissed.emit()
	elif event is InputEventScreenTouch:
		if event.pressed and _finger == -2:
			_begin(event.index,event.position)
		elif event.pressed and event.index != _finger:
			_gesture = "cancel"
			if _opening:
				dismissed.emit()
		elif not event.pressed and event.index == _finger:
			if not event.canceled:
				_release(event.position)
			_reset_gesture()
	elif event is InputEventScreenDrag and event.index == _finger:
		_drag(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.pressed:
			_begin(-1,event.position)
		elif _finger == -1:
			_release(event.position)
			_reset_gesture()
	elif event is InputEventMouseMotion and _finger == -1:
		_drag(event.position)
	accept_event()

func _begin(index: int, point: Vector2) -> void:
	_origin = point
	_start_angle = rotation_angle
	_start_time = Time.get_ticks_msec()
	_finger = index
	_gesture = ""

func _drag(point: Vector2) -> void:
	var delta := point - _origin
	if _gesture.is_empty() and delta.length() > DEAD_ZONE:
		if _opening:
			_gesture = "cancel"
			dismissed.emit()
			return
		_gesture = "turn" if absf(delta.x) > 1.3*absf(delta.y) else "vertical"
	if _gesture == "turn" and Ui.Motion.has_movement() and _model:
		rotation_angle = clampf(_start_angle + delta.x*0.25, -TURN_LIMIT, TURN_LIMIT)
		_model.rotation.y = deg_to_rad(rotation_angle)
		_wake_once()

func _release(point: Vector2) -> void:
	_drag(point)
	if _gesture != "vertical":
		return
	var delta := point.y-_origin.y
	var speed := delta*1000.0/maxi(1,Time.get_ticks_msec()-_start_time)
	if delta >= minf(96.0,size.y*0.24) or (delta >= 16 and speed >= 700):
		var host: Object = _caller.get_ref() if _caller else null
		var shell = host.get("shell") if host else null
		if shell and shell.sheet.visible and shell.sheet.expanded:
			shell.toggle_drawer()
		else:
			dismissed.emit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and not active_cell.is_empty():
		_generation += 1
		_pending_frame = false
		_stop_fade()
		_reset_gesture()
		if _closing:
			_complete_close()
		else:
			_opening = false
			_set_pose(1.0)
			modulate.a = 1.0
			_picture.modulate.a = 1.0
			_cover.hide()

class Silhouette extends Control:
	var pigment := Color("#a49b85")
	var texture: Texture2D
	var city := {}
	func _draw() -> void:
		if not city.is_empty():
			Data.Cities.draw(self,city,size*Vector2(0.5,0.65),105.0)
			return
		var top := PackedVector2Array()
		var base := PackedVector2Array()
		for i in 6:
			var corner := Vector2.from_angle(PI/6+i*TAU/6) * Vector2(91,43)
			top.append(size*0.5 + corner)
			base.append(size*0.5 + corner + Vector2(0,11))
		draw_colored_polygon(base, Color("#6a6458"))
		draw_colored_polygon(top, pigment.lerp(Color("#aeb6a3"),0.45))
		if texture:
			draw_texture_rect(texture,Rect2(size*0.5-Vector2(34,48),Vector2(68,68)),false)
