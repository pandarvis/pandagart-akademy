extends CanvasLayer
## La photo reprend le rendu de la vraie caméra et les précipitations du SubViewport.
## Le masque du viewport écarte aussi les contrôles créés pendant la prise de vue.

const Ui = preload("res://scripts/ui.gd")
const Stage = preload("res://scripts/city_stage.gd")
const PhotoShare = preload("res://scripts/photo_share.gd")
const PHOTO_LAYER := 1 << 19

signal closed
signal captured(path: String)
## Fin d’un partage natif (PhotoShare.DONE, CANCELLED, FAILED ou MISSING).
signal shared(outcome: String)

## Sur iOS, la photo part par la feuille de partage native (plugin PandagartPartage, voir scripts/photo_share.gd).
var native_share := OS.get_name() == "iOS"
var share := PhotoShare.new()
## Message système du repli iOS (remplaçable par les tests : OS.alert bloque).
var alert := func(text: String, title: String) -> void: OS.alert(text, title)
var _share_picture: Image
var _share_timer: Timer

var stage: Stage
var surface: Control
var controls: MarginContainer
var shutter: Button
var back: Button
var status: Button
var photo_directory := ""
var last_path := ""
var _window: Viewport
var _mask := 0
var _layers := {}
var _ring_layers := 0
var _offset: Vector3
var _zoom := 0.0
var _intent := {}
var _saved_focus: WeakRef
var _pending := false
var _open := false
var _frozen: TextureRect
var _touches := {}
var _mouse := false
var _dragged := false
var _start := Vector2.ZERO
var _insets := Vector4i.ZERO
var _host: Control
var _previous_focus_behavior: Control.FocusBehaviorRecursive
var _previous_mouse_behavior: Control.MouseBehaviorRecursive


func open(city: Stage, caller: Control, insets: Vector4i) -> void:
	stage = city
	_insets = insets
	layer = 90
	name = "ModePhoto"
	_saved_focus = weakref(caller)
	_host = get_parent() as Control
	_previous_focus_behavior = _host.focus_behavior_recursive
	_previous_mouse_behavior = _host.mouse_behavior_recursive
	_host.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_host.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_window = city.get_viewport()
	_mask = _window.canvas_cull_mask
	stage.cancel_gesture()
	stage.settle_camera()
	_offset = stage.camera_offset()
	_zoom = stage.camera.size
	_intent = stage._intent.duplicate(true)
	stage.set_camera_view(_offset, _zoom)
	var portal := stage.render_viewport().get_parent() as CanvasItem
	var ancestor := portal
	while ancestor != null:
		_retain(ancestor)
		ancestor = ancestor.get_parent() as CanvasItem
	_ring_layers = stage._selection_ring.layers
	stage._selection_ring.layers = 0
	_window.canvas_cull_mask = PHOTO_LAYER
	_open = true
	_make_controls()
	shutter.grab_focus()


func _retain(item: CanvasItem) -> void:
	_layers[item] = item.visibility_layer
	item.visibility_layer |= PHOTO_LAYER


func _make_controls() -> void:
	surface = Control.new()
	surface.theme = _host.theme
	add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface.mouse_filter = Control.MOUSE_FILTER_STOP
	surface.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_ENABLED
	surface.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_ENABLED
	surface.gui_input.connect(_gesture)
	surface.accessibility_name = "Cadrer la cité. Glisser pour déplacer, pincer pour zoomer."
	controls = MarginContainer.new()
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.add_child(controls)
	controls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	controls.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var column := Ui.stack(8)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.add_child(column)
	status = Ui.button("")
	status.name = "ResultatPhoto"
	status.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	status.pressed.connect(_show_result)
	status.hide()
	column.add_child(status)
	var rail := Ui.row(8)
	rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(rail)
	back = Ui.button("Retour")
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back.name = "FermerPhoto"
	back.accessibility_name = "Quitter le mode photo"
	back.pressed.connect(close)
	rail.add_child(back)
	var middle := CenterContainer.new()
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rail.add_child(middle)
	shutter = Button.new()
	shutter.name = "Declencheur"
	shutter.accessibility_name = "Prendre une photo de la cité"
	shutter.custom_minimum_size = Vector2(62, 62)
	shutter.add_theme_stylebox_override("normal", Ui.box(Color("#fff3d4"), Color("#45615c"), 40, 0, 0, 5))
	shutter.add_theme_stylebox_override("pressed", Ui.box(Ui.GOLD, Ui.INK, 40, 0, 0, 5))
	shutter.add_theme_stylebox_override("hover", shutter.get_theme_stylebox("normal"))
	shutter.add_theme_stylebox_override("focus", Ui.box(Color.TRANSPARENT, Ui.GOLD, 40, 0, 0, 2))
	shutter.pressed.connect(take_photo)
	middle.add_child(shutter)
	var sky := Ui.button("Ciel")
	sky.name = "CadrerCiel"
	sky.toggle_mode = true
	sky.accessibility_name = "Cadrer le ciel et les toits"
	sky.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sky.toggled.connect(func(enabled: bool) -> void:
		stage.set_sky_photo(enabled)
		sky.text = "Ville" if enabled else "Ciel")
	rail.add_child(sky)
	_fit()
	surface.resized.connect(_fit)
	for node in surface.find_children("*", "CanvasItem", true, false):
		(node as CanvasItem).visibility_layer = PHOTO_LAYER
	surface.visibility_layer = PHOTO_LAYER


func _fit() -> void:
	var points := Ui.point_scale(surface)
	controls.offset_bottom = -_insets.w - 14.0 / points
	controls.offset_left = _insets.x + 14.0 / points
	controls.offset_right = -_insets.z - 14.0 / points
	controls.offset_top = controls.offset_bottom - controls.get_combined_minimum_size().y


func fit_safe_area(insets: Vector4i) -> void:
	_insets = insets
	_fit()


func _gesture(event: InputEvent) -> void:
	if _pending:
		return
	if event is InputEventScreenTouch:
		if event.canceled:
			_touches.clear()
			return
		if event.pressed:
			if _touches.is_empty():
				_start = event.position
				_dragged = false
			_touches[event.index] = event.position
			if _touches.size() > 1:
				_dragged = true
		elif _touches.has(event.index):
			_touches.erase(event.index)
			if _touches.is_empty():
				stage.cancel_gesture()
				if not _dragged:
					_toggle_controls()
	elif event is InputEventScreenDrag and _touches.has(event.index):
		var before: Vector2 = _touches[event.index]
		_touches[event.index] = event.position
		if is_instance_valid(_frozen):
			return
		if _touches.size() == 1:
			_move(before, event.position)
		elif _touches.size() == 2:
			var other: Vector2 = _touches.values()[0] if _touches.keys()[1] == event.index else _touches.values()[1]
			var spread := other.distance_to(event.position)
			if spread > 4 and other.distance_to(before) > 4:
				stage._pinch((before + other) * 0.5, (event.position + other) * 0.5, other.distance_to(before) / spread)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_mouse = true
				_start = event.position
				_dragged = false
			elif _mouse:
				_mouse = false
				if not _dragged:
					_toggle_controls()
		elif not is_instance_valid(_frozen) and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			stage._zoom_at(stage.camera.size * (0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.14), event.position)
	elif event is InputEventMouseMotion and _mouse and not is_instance_valid(_frozen) and event.device != InputEvent.DEVICE_ID_EMULATION:
		_move(event.position - event.relative, event.position)
	surface.accept_event()


func _move(before: Vector2, after: Vector2) -> void:
	if not _dragged:
		if after.distance_to(_start) < 4.0:
			return
		before = _start
		_dragged = true
	if stage.sky_photo:
		stage.turn_sky_photo(after - before)
		return
	var drift := stage._ground_point(before) - stage._ground_point(after)
	stage.set_camera_view(stage.camera_offset() + drift, stage.camera.size)


func _toggle_controls() -> void:
	if is_instance_valid(_frozen):
		if controls.visible:
			controls.hide()
			return
		_frozen.hide()
		_frozen.queue_free()
		_frozen = null
		status.hide()
		controls.show()
	else:
		controls.visible = not controls.visible
	if controls.visible:
		shutter.grab_focus()


func take_photo() -> void:
	if _pending or not _open or is_instance_valid(_frozen):
		return
	_pending = true
	controls.hide()
	await RenderingServer.frame_post_draw
	if not _open:
		return
	var picture := _window.get_texture().get_image()
	controls.show()
	_pending = false
	if picture == null or picture.is_empty():
		_message("Prise de vue indisponible")
		return
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(picture.save_png_to_buffer(), _filename(), "image/png")
		_message("Photo téléchargée")
		return
	if native_share:
		share_picture(picture)
		return
	var directory := photo_directory
	if directory.is_empty():
		directory = OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join("Pandagart")
	var path := directory.path_join(_filename())
	if DirAccess.make_dir_recursive_absolute(directory) != OK or picture.save_png(path) != OK:
		_message("Enregistrement impossible")
		return
	last_path = path
	_message("Photo enregistrée · Ouvrir le dossier")
	captured.emit(path)


## iOS : feuille de partage native si le plugin s’est annoncé, sinon capture d’écran système.
func share_picture(picture: Image) -> void:
	if share.start(picture.save_png_to_buffer(), _filename()).is_empty():
		_freeze(picture)
		return
	_share_picture = picture
	_pending = true
	_message("Partage…")
	if _share_timer == null:
		_share_timer = Timer.new()
		_share_timer.name = "AttentePartage"
		_share_timer.wait_time = PhotoShare.POLL_INTERVAL
		_share_timer.timeout.connect(poll_share)
		add_child(_share_timer)
	_share_timer.start()


## Lit la réponse du plugin : « Photo partagée », rien si la feuille est fermée sans choix, repli en cas d’échec.
func poll_share() -> void:
	var outcome := share.poll()
	if outcome == PhotoShare.WAITING:
		return
	if _share_timer != null:
		_share_timer.stop()
	_pending = false
	var picture := _share_picture
	_share_picture = null
	match outcome:
		PhotoShare.DONE:
			_message("Photo partagée")
		PhotoShare.CANCELLED:
			status.hide()
			_fit()
			if controls.visible:
				shutter.grab_focus()
		_:
			if picture != null:
				_freeze(picture)
			else:
				status.hide()
	shared.emit(outcome)


## L’image réelle est figée pour la capture système, sans accès aux sauvegardes.
func _freeze(picture: Image) -> void:
	_frozen = Ui.texture_icon(ImageTexture.create_from_image(picture), 1)
	_frozen.visibility_layer = PHOTO_LAYER
	_frozen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frozen.stretch_mode = TextureRect.STRETCH_SCALE
	surface.add_child(_frozen)
	surface.move_child(_frozen, 0)
	_frozen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_message("Masquer les commandes")
	status.grab_focus()
	alert.call("Masquez les commandes, puis utilisez la capture d’écran de votre iPhone. Touchez ensuite la photo pour reprendre le cadrage.", "Enregistrer dans Photos")


func _filename() -> String:
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	return "Pandagart-%s-%s.png" % [stamp, Time.get_ticks_usec()]


func _message(caption: String) -> void:
	status.text = caption
	status.show()
	_fit()
	shutter.grab_focus()


func _show_result() -> void:
	if is_instance_valid(_frozen):
		controls.hide()
	elif not last_path.is_empty():
		OS.shell_show_in_file_manager(last_path)


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	if not _open:
		return
	_restore()
	closed.emit()
	queue_free()


func _restore() -> void:
	_open = false
	share.abandon()
	_window.canvas_cull_mask = _mask
	_host.focus_behavior_recursive = _previous_focus_behavior
	_host.mouse_behavior_recursive = _previous_mouse_behavior
	for item in _layers:
		if is_instance_valid(item):
			item.visibility_layer = _layers[item]
	_layers.clear()
	if is_instance_valid(stage) and is_instance_valid(stage.camera):
		stage._selection_ring.layers = _ring_layers
		stage.set_sky_photo(false)
		stage.cancel_gesture()
		stage.set_camera_view(_offset, _zoom)
		stage._intent = _intent
		stage.framing_changed.emit()
	if _saved_focus != null:
		var caller := _saved_focus.get_ref() as Control
		if is_instance_valid(caller) and caller.is_visible_in_tree():
			caller.grab_focus()


func _exit_tree() -> void:
	if _open:
		_restore()
