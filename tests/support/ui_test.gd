extends "res://tests/support/muted_scene_tree.gd"

class RecordingValley extends "res://scripts/valley_session.gd":
	var orders: Array = []
	var accept_orders := true

	func send_order(command: String, parameters: Array, _request_id := "", _guided := false) -> bool:
		if not accept_orders:
			return false
		orders.append([command, parameters])
		return true


var _failures := 0
var _test_folder := "user://game-test-%s" % Time.get_ticks_usec()


func _initialize() -> void:
	_run.call_deferred()


func _press_worker(game: Control, action: String, touch := false) -> void:
	var button := game.find_child(action, true, false) as Button
	_expect(button != null and button.is_visible_in_tree() and not button.disabled, "Action disponible · " + action)
	if button != null and not button.disabled:
		if touch:
			_touch_button(button)
		else:
			button.pressed.emit()


func _expect_war_layout(game: Control, screen: String) -> void:
	await process_frame
	await process_frame
	_expect(game.get_viewport_rect().size == Vector2(390, 844)
		and game.get_viewport_rect().encloses(game.shell.sheet.surface.get_global_rect())
		and game.shell.options.get_combined_minimum_size().x <= game.shell.scroll.size.x,
		screen + " tient en 390 × 844")


func _map_gestures(game: Control) -> void:
	var map = game.map.atlas
	var before: Vector3 = map.camera_state()
	var screen: Vector2 = map.screen_for_cell("0:0")
	var middle: Vector2 = map.get_global_transform_with_canvas() * screen
	_atlas_finger(0, true, middle - Vector2(35, 0))
	_atlas_finger(1, true, middle + Vector2(35, 0))
	var pinch := InputEventScreenDrag.new()
	pinch.index = 1
	pinch.position = middle + Vector2(73, 0)
	pinch.relative = Vector2(38, 0)
	root.push_input(pinch, true)
	_expect(map.camera_state().z > before.z, "Deux doigts peuvent zoomer sur la carte hexagonale")
	_atlas_finger(1, false, pinch.position)
	_atlas_finger(0, false, middle - Vector2(35, 0))
	var after_pinch: Vector3 = map.camera_state()
	_atlas_finger(0, true, middle)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = middle + Vector2(64, 7)
	drag.relative = Vector2(64, 7)
	root.push_input(drag, true)
	_atlas_finger(0, false, drag.position)
	_expect(absf(map.camera_state().x - after_pinch.x) > 10.0, "Le glissement déplace la carte hexagonale")


func _atlas_finger(index: int, pressed: bool, point: Vector2) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = index
	touch.pressed = pressed
	touch.position = point
	root.push_input(touch, true)


func _touch_button(button: Button) -> void:
	_touch_at(button.get_global_transform_with_canvas() * (button.size * 0.5))


func _double_tap_at(point: Vector2) -> void:
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.double_tap = true
	touch.position = point
	root.push_input(touch, true)
	_atlas_finger(0, false, point)


func _touch_at(point: Vector2) -> void:
	# Input.parse_input_event takes window coordinates, while GUI geometry uses the canvas.
	var window_point := root.get_final_transform() * point
	for down in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.position = window_point
		touch.window_id = root.get_window_id()
		touch.pressed = down
		Input.parse_input_event(touch)
		Input.flush_buffered_events()


func _expect_touch_style(button: Button) -> void:
	if button == null:
		return
	_expect(button.tooltip_text.is_empty(), "Aucune infobulle au survol · " + button.text)
	_expect(button.get_theme_stylebox("normal") == button.get_theme_stylebox("hover"),
		"Le survol ne change pas le style au repos · " + button.text)
	_expect(button.get_theme_stylebox("pressed") == button.get_theme_stylebox("hover_pressed"),
		"L’appui garde le même style avec ou sans survol · " + button.text)


func _select_hex(game: Control, id: String, screenshot_dir: String) -> void:
	if screenshot_dir.is_empty():
		game.map.select_cell(id)
		return
	await process_frame
	var map = game.map.atlas
	var point: Vector2 = map.get_global_transform_with_canvas() * map.screen_for_cell(id)
	_send_mouse_button(point, true)
	_send_mouse_button(point, false)
	_expect(game.map.selected_cell == id, "Un clic sélectionne la bonne case " + id)


func _capture(destination: String, name: String, include_letterbox := false) -> void:
	if destination.is_empty():
		return
	await create_timer(0.35).timeout
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	if include_letterbox and picture != null and picture.get_size() != root.size:
		var window := Image.create_empty(root.size.x, root.size.y, false, picture.get_format())
		window.fill(Color.BLACK)
		window.blit_rect(picture, Rect2i(Vector2i.ZERO, picture.get_size()), (root.size - picture.get_size()) / 2)
		picture = window
	_expect(picture != null and picture.save_png(destination.path_join(name + ".png")) == OK, "Capture " + name)


func _find_confirmation(node: Node) -> ConfirmationDialog:
	for child in node.get_children():
		if child is ConfirmationDialog:
			return child
	return null


func _press(node: Node, caption: String) -> void:
	var button := _find_button(node, caption)
	_expect(button != null and not button.disabled, "Action disponible · " + caption)
	if button != null and not button.disabled:
		button.pressed.emit()


## Entrée de la vallée, déplacée de la carte vers les Réglages (section Vallée) : ⚙, puis le lien.
func _open_valley_entry(game: Node, caption: String) -> void:
	game.shell.settings_button.pressed.emit()
	_press(game.settings.find_child("SectionVallee", true, false), caption)
	_expect(not game.settings.visible and game.view == "territoires" and game.valley_screen.opened,
		"Réglages · « %s » ouvre la fiche de la vallée sur la carte" % caption)


## Noms des anciennes cartes, cartouches et pastilles flottantes signées Iris (retirés).
const IRIS_FLOATING := ["ProchaineEtape", "GuideAcademie", "ArdoiseIris", "ActionIris", "FermerIris",
	"FermerPremiereVisite", "CartoucheGuide", "ConsigneIris"]


## Aucun élément flottant d’Iris : ni carte, ni cartouche, ni pastille « Iris ». Le « ? » reste l’aide.
func _expect_no_floating_iris(game: Control, where: String) -> void:
	var found: Array[String] = []
	for name: String in IRIS_FLOATING:
		if game.find_child(name, true, false) != null:
			found.append(name)
	for node in game.find_children("*", "Label", true, false) + game.find_children("*", "Button", true, false):
		var text: String = node.text
		if node.is_visible_in_tree() and (text == "Iris" or text.begins_with("Iris ·")):
			found.append(text)
	_expect(found.is_empty() and game.tutorial.help_button.text == "?",
		"Aucune carte ni pastille d’Iris · %s %s" % [where, found])


func _press_site(node: Node, id: String) -> void:
	var button := node.find_child("site_" + id, true, false) as Button
	_expect(button != null and button.is_visible_in_tree(), "Le lieu est accessible sur la carte · " + id)
	if button != null:
		button.pressed.emit()


func _send_mouse_button(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	root.push_input(event, true)


func _find_button(node: Node, caption: String) -> Button:
	if node.get_meta("exiting", false):
		return null
	for child in node.get_children():
		if child is Button and child.is_visible_in_tree() and (child.text == caption
			or (caption == "Fermer" and child.accessibility_name.begins_with("Fermer la fiche "))
			or (caption == "Retour" and child.accessibility_name.begins_with("Retour depuis "))):
			return child
		var result := _find_button(child, caption)
		if result != null:
			return result
	return null


func _find_label(node: Node, caption: String) -> Label:
	if node.get_meta("exiting", false):
		return null
	for child in node.get_children():
		if child is Label and child.text == caption and child.is_visible_in_tree():
			return child
		var result := _find_label(child, caption)
		if result != null:
			return result
	return null


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("ÉCHEC — ", message)


func _run() -> void:
	pass


func _screenshot_dir() -> String:
	var arguments := OS.get_cmdline_user_args()
	if arguments.is_empty() or DisplayServer.get_name() == "headless":
		return ""
	DirAccess.make_dir_recursive_absolute(arguments[0])
	return arguments[0]


func _finish(description: String, folders: Array) -> void:
	# Le pilote Dummy libère les dernières lectures sur son propre cycle de mixage.
	await create_timer(0.25).timeout
	for name: String in folders:
		_remove_saves(_test_folder.path_join(name))
	_remove_saves(_test_folder)
	if _failures == 0:
		print("OK — ", description)
	quit(_failures)


func _remove_saves(folder: String) -> void:
	for file in ["a.json", "b.json"]:
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
