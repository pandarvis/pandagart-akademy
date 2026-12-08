extends "res://scripts/tutorial/spotlight.gd"
## Conduit les premières minutes avec les commandes ordinaires de la cité.
## Le carnet contient le dernier geste validé. Les vues et les délais viennent du jeu.

const FirstSteps = preload("res://scripts/first_steps.gd")
const Strategy = preload("res://scripts/strategy.gd")
const World = preload("res://scripts/world.gd")
const Link = preload("res://scripts/valley_link.gd")
const KEY := "tutoriel_guide"
const HOLD_SECONDS := 0.55
const WAIT_TIMEOUT_MS := 20_000
const NO_POINTER := -2
const CITY_STEPS := {
	"camp": ["futaie", 1],
	"serre": ["serre", 1],
	"jardin": ["clos", 0],
	"camp_ii": ["futaie", 2],
	"academy": ["academie", 2],
}
const AFTER := {"stock": "camp", "camp": "serre", "serre": "jardin", "jardin": "camp_ii",
	"camp_ii": "academy", "academy": "pillagers", "pillagers": "claim", "claim": "done"}

var game: Control
var _city_key := ""
var _carnet: Dictionary = {}
var _step := ""
var _camera_step := ""
var _map_zoom: Tween
var _pressed := ""
var _finger := NO_POINTER
var _start := Vector2.ZERO
var _resource := ""
var _long_resource := ""
var _hold_serial := 0
var _reserve_seen := false
var _target_serial := 0
var _revealed: Button
var _wait_deadline := 0


func mount(host: Control) -> void:
	game = host
	name = "TutorielGuide"
	mount_spotlight()
	_skip.pressed.connect(skip)
	_next.pressed.connect(_activate_target)
	set_process(false)


func sync_city() -> void:
	if game.valley_only and not game._remote_play:
		return
	var world: World = game.world
	var key := "solo"
	if game._remote_play:
		var seat: String = game.territory_seat()
		var capital: String = game.territory_map().get("seats", {}).get(seat, {}).get("capital", "")
		key = "%s/%s/%s" % [seat, capital, world.founded_at]
		var marker: Variant = world.strategy_data.get(Link.CITY_RESET_KEY)
		if marker is String and not marker.is_empty():
			key += "/" + marker
	var notebooks: Dictionary = game.tutorial.local_world.strategy_data.get(KEY, {})
	if _city_key == key and notebooks.get(key) == _carnet and not _carnet.is_empty():
		return
	_city_key = key
	_wait_deadline = 0
	_carnet = notebooks.get(key, {})
	if _carnet.is_empty():
		var fresh_city: bool = game._remote_play or (game.store != null and game.store.new_city
			and not game.tutorial.state.get("skipped", false))
		var new_opening: bool = not game.demo_city and world.building_level("academie") < 2 and fresh_city
		_carnet = {"phase": "stock" if new_opening else "done"}
		if new_opening:
			_save()
	set_process(active())


func active() -> bool:
	return _carnet.get("phase", "done") != "done"


func step() -> String:
	return _step if active() else ""


func expects_camp_upgrade() -> bool:
	return _carnet.get("phase") == "camp_ii"


func shortens_order(order: Array) -> bool:
	var phase: String = _carnet.get("phase", "")
	if phase == "jardin":
		return order == ["build", "clos", "jardin"]
	if CITY_STEPS.has(phase):
		return order == ["upgrade", CITY_STEPS[phase][0]]
	return phase == "pillagers" and order.slice(0, 2) == ["start_battle", Strategy.PILLAGERS]


func keeps_camera_still() -> bool:
	return active() and not Ui.Motion.preferences.tutorial_zoom


func restart() -> void:
	sync_city()
	game.tutorial.close_book()
	game.settings.close()
	game.navigate("cité")
	game.dismiss_details()
	_reserve_seen = false
	_wait_deadline = 0
	_camera_step = ""
	_carnet = {"phase": "stock"}
	_save()
	set_process(true)
	_refresh()


func skip() -> void:
	_finish(true)


func skip_from_old_carnet() -> void:
	if active():
		_finish(true, false)


func _save() -> void:
	var local: World = game.tutorial.local_world
	var notebooks: Dictionary = local.strategy_data.get(KEY, {})
	notebooks[_city_key] = _carnet
	local.strategy_data[KEY] = notebooks
	if game.demo_city:
		return
	if game._remote_play:
		game._save_ok = game.store.save(local)
	else:
		game._save()


func _finish(skipped := false, close_old_carnet := true) -> void:
	_carnet = {"phase": "done", "skipped": skipped}
	_save()
	if close_old_carnet:
		game.tutorial.skip()
	if _map_zoom != null:
		_map_zoom.kill()
	_clear_press()
	hide_spotlight()
	set_process(false)


func _advance(phase: String) -> void:
	_carnet["phase"] = AFTER[phase]
	_save()


func accept_result(order: Array, result: Dictionary) -> void:
	if not active() or not result.get("ok", false):
		return
	var phase: String = _carnet["phase"]
	if CITY_STEPS.has(phase) and CITY_STEPS[phase][1] > 0 and order == ["upgrade", CITY_STEPS[phase][0]]:
		_advance(phase)
		game.city.inspecting = false
	elif phase == "pillagers" and order.slice(0, 2) == ["start_battle", Strategy.PILLAGERS]:
		_advance(phase)
	elif phase == "claim" and order.slice(0, 3) == ["territoire", "claim", _camp_tile()]:
		_finish()


func _suspended() -> bool:
	return game._background or not game._built or game.valley_screen.waiting_visible() \
		or game.settings.is_open() or is_instance_valid(game.tutorial.book) \
		or is_instance_valid(game.heroes.arrival) or game.quests.story_open() \
		or game.chronicle.report_view.visible or game.feedback.visible \
		or is_instance_valid(game.city.photo)


func _process(_delta: float) -> void:
	if active() and not _suspended():
		_refresh()
	elif _card.visible:
		hide_spotlight()
		_clear_press()


func _safe() -> Rect2:
	var to_local := get_global_transform_with_canvas().affine_inverse()
	var bounds := SafeArea.bounds(get_viewport_rect().size, game.safe_insets)
	return (to_local * bounds).intersection(Rect2(Vector2.ZERO, size))


func _refresh() -> void:
	var phase: String = _carnet["phase"]
	var safe := _safe()
	var settings := _button_rect(game.shell.settings_button, safe)
	if phase == "stock":
		if _reserve_seen and game.shell._reserve_id == "bois":
			_button("stock_close", _named_button(game.shell._reserve_panel, "FermerReserve"), safe, settings,
				_close_stock)
		elif game.view == "cité":
			_button("stock", game.shell._counter_buttons["bois"], safe, settings, _open_stock)
		else:
			_button("return_city", game.shell._tab_buttons["cité"], safe, settings)
	elif CITY_STEPS.has(phase):
		_city_step(phase, safe, settings)
	else:
		_map_step(phase, safe, settings)


func _open_stock() -> void:
	_reserve_seen = true
	game.shell.select_reserve("bois", false)


func _close_stock() -> void:
	game.shell.close_reserve()
	_reserve_seen = false
	_advance("stock")


func _city_step(phase: String, safe: Rect2, settings: Rect2) -> void:
	var site: String = CITY_STEPS[phase][0]
	var level: int = CITY_STEPS[phase][1]
	var world: World = game.world
	if level > world.building_level(site) and not world.construction_blocker(site).is_empty():
		_show("wait_" + phase, safe, settings)
	elif game.view != "cité":
		_button("return_city", game.shell._tab_buttons["cité"], safe, settings)
	elif game.city.inspecting and game.city.selected_site == site and game._resource_open.is_empty():
		if level == 0 or world.building_level(site) >= level:
			_button(phase + "_close", game.shell.sheet_close, safe, settings, _close_city_step.bind(phase))
		else:
			_button("build_" + phase, _order_button(["upgrade", site]), safe, settings)
	else:
		var stage: Control = game.city.stage
		var marker: Button = stage._markers.get(site)
		if _new_camera_step(phase) and Ui.Motion.preferences.tutorial_zoom:
			stage.guide_focus_site(site)
		var target := _button_rect(marker, safe)
		var area: Rect2 = (get_global_transform_with_canvas().affine_inverse() * game.shell.stage_view_rect())
		var covered: bool = game.city.inspecting or not game._resource_open.is_empty()
		if game.shell.sheet.visible and area.size.y > 0 and not area.encloses(target):
			covered = true
		if covered:
			_button("close_sheet", game.shell.sheet_close, safe, settings)
		elif Ui.Motion.preferences.tutorial_zoom and stage.is_gliding():
			_show(phase, safe, settings)
		else:
			_show(phase, safe, settings, target, game.city.select_site.bind(site, "bâtiment"),
				"" if target.has_area() else Text.GUIDED_OPEN_PLOT)


func _close_city_step(phase: String) -> void:
	game.dismiss_details()
	_advance(phase)


func _camp_tile() -> String:
	return Strategy.pillagers(game.world).get("tile", "")


func _map_step(phase: String, safe: Rect2, settings: Rect2) -> void:
	var world: World = game.world
	var camp := Strategy.pillagers(world)
	var cell: String = camp.get("tile", "")
	var battle := Strategy.battle(world)
	var gift := FirstSteps.state(world)
	if phase == "pillagers" and world.building_level("academie") < 2:
		_show("wait_academy", safe, settings)
		return
	if phase == "pillagers" and cell.is_empty() and gift.has("academy_at"):
		_show("wait_pillagers", safe, settings)
		return
	if not battle.is_empty():
		if not battle.has("report"):
			_show("wait_battle", safe, settings)
		elif game.view != "expéditions":
			_button("return_battle", game.shell._tab_buttons["expéditions"], safe, settings)
		else:
			_button("battle_close", _named_button(game.shell.sheet.surface, "RetourCombat"), safe, settings)
		return
	if phase == "pillagers" and FirstSteps.threatening(world) and game.view == "expéditions" \
			and game.expedition.selected_expedition == Strategy.PILLAGERS:
		_button("send", _order_button(["start_battle", Strategy.PILLAGERS]), safe, settings)
		return
	if phase == "claim" and camp.get("status") == "threat":
		_carnet["phase"] = "pillagers"
		_save()
		phase = "pillagers"
	if game.view != "territoires":
		_button("map", game.shell._tab_buttons["territoires"], safe, settings, _open_map)
		return
	if cell.is_empty():
		cell = game.territory_map()["seats"][game.territory_seat()]["capital"]
	var atlas: Control = game.map.atlas
	if game.map.selected_cell == cell:
		if phase == "pillagers":
			if FirstSteps.threatening(world):
				_button("fight", _named_button(game.shell.options, "ChasserPillards"), safe, settings)
			else:
				_show("read_fight", safe, settings, Rect2(), _close_city_step.bind(phase), Text.GUIDED_NEXT)
		else:
			var claim := _order_button(["territoire", "claim", cell, game.territory_map()["seats"][game.territory_seat()]["capital"]])
			if camp.get("status") == "defeated" and claim != null:
				_button("claim", claim, safe, settings)
			else:
				_show("read_claim", safe, settings, Rect2(), _finish, Text.GUIDED_NEXT)
	elif not game.map.selected_cell.is_empty():
		_button("close_sheet", game.shell.sheet_close, safe, settings)
	elif is_instance_valid(atlas):
		var id := "pillagers" if phase == "pillagers" else "claim_tile"
		if _new_camera_step(id) and Ui.Motion.preferences.tutorial_zoom:
			_zoom_atlas(atlas, cell)
		if _map_zoom != null and _map_zoom.is_running():
			_show(id, safe, settings)
			return
		var transform := get_global_transform_with_canvas().affine_inverse() * atlas.get_global_transform_with_canvas()
		var center: Vector2 = transform * atlas.screen_for_cell(cell)
		var side := Vector2.ONE * maxf(44.0, atlas.cell_width_points()) / Ui.point_scale(self)
		var target := Rect2(center - side * 0.5, side)
		if not safe.encloses(target):
			target = Rect2()
		_show(id, safe, settings, target, game.map.focus_cell_details.bind(cell),
			"" if target.has_area() else Text.GUIDED_OPEN_CELL)


func _open_map() -> void:
	game.map.selected_cell = ""
	game.navigate("territoires")


func _new_camera_step(id: String) -> bool:
	var key := id + ("/zoom" if Ui.Motion.preferences.tutorial_zoom else "/halo")
	if _camera_step == key:
		return false
	_camera_step = key
	return true


func _zoom_atlas(atlas: Control, cell: String) -> void:
	if _map_zoom != null:
		_map_zoom.kill()
	var before: Vector3 = atlas.camera_state()
	var after: Vector3 = atlas.guide_camera(cell)
	if not Ui.Motion.has_movement():
		atlas.restore_camera(after)
		return
	game._wake_rendering()
	_map_zoom = atlas.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_map_zoom.tween_method(atlas.restore_camera, before, after, 0.32)


func _named_button(scope: Control, id: String) -> Button:
	return scope.find_child(id, true, false) as Button if is_instance_valid(scope) else null


func _order_button(prefix: Array) -> Button:
	if not game.shell.sheet.visible or game.shell.sheet.surface.get_meta("exiting", false):
		return null
	for node in game.shell.sheet.surface.find_children("*", "Button", true, false):
		var order: Array = node.get_meta("guide_order", [])
		if node.is_visible_in_tree() and order.slice(0, prefix.size()) == prefix:
			return node
	return null


func _button(id: String, button: Button, safe: Rect2, settings: Rect2, action := Callable()) -> void:
	if is_instance_valid(button) and button != _revealed:
		_revealed = button
		var scroll: ScrollContainer = game.shell.scroll
		if scroll.is_ancestor_of(button):
			scroll.ensure_control_visible(button)
	var callback := action
	var rect := _button_rect(button, safe)
	if is_instance_valid(button) and not callback.is_valid() and not button.disabled:
		callback = func() -> void:
			if is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled:
				button.pressed.emit()
	var surface: Control = game.shell.sheet.surface
	var avoid := settings
	if is_instance_valid(button) and surface.is_ancestor_of(button):
		var transform := get_global_transform_with_canvas().affine_inverse() * surface.get_global_transform_with_canvas()
		avoid = (transform * Rect2(Vector2.ZERO, surface.size)).intersection(safe)
	_show(id, safe, avoid, rect, callback)


func _show(id: String, safe: Rect2, avoid: Rect2, rect := Rect2(), action := Callable(), fallback := "") -> void:
	var waiting := id.begins_with("wait_")
	if waiting:
		var tick := Time.get_ticks_msec()
		if _step != id or _wait_deadline == 0:
			_wait_deadline = tick + WAIT_TIMEOUT_MS
		elif tick >= _wait_deadline:
			_finish(true)
			return
	else:
		_wait_deadline = 0
	if _step != id:
		cancel_pointer()
		_step = id
		_target_serial += 1
		if id not in CITY_STEPS and id not in ["pillagers", "claim_tile"]:
			_camera_step = ""
	var words: Array = Text.GUIDED_STEPS[id]
	if id == "claim":
		words = [words[0], words[1] % game.capital_name()]
	present_tip(words, rect, safe, true, action, fallback, avoid, not waiting and action.is_valid() and id != "jardin_close")


func _activate_target() -> void:
	var action := target_action
	if action.is_valid():
		action.call()
		if active() and not _suspended():
			_refresh()


func _input(event: InputEvent) -> void:
	if not game._built:
		return
	if _suspended():
		if _finger != NO_POINTER:
			cancel_pointer()
		if tip_visible():
			hide_spotlight()
	elif active():
		_guide_input(event)
	else:
		_tip_input(event)


func _guide_input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton:
		if event.is_action_pressed("ui_accept") and (_veil_visible or _skip.has_focus()):
			if _skip.has_focus():
				skip()
			elif game.shell.settings_button.has_focus():
				game.shell.settings_button.pressed.emit()
			else:
				_activate_target()
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouse):
		return
	var point: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
	var command := _hit(point)
	if not _veil_visible and _finger == NO_POINTER and (command in ["", "settings"] or not _pointer_event(event) or not event.pressed):
		return
	get_viewport().set_input_as_handled()
	game._wake_rendering()
	if not _pointer_event(event):
		_cancel_drag(event, point)
		return
	var finger: int = event.index if event is InputEventScreenTouch else -1
	if event.pressed and _finger == NO_POINTER and not command.is_empty():
		_finger = finger
		_start = point
		_pressed = command
	elif not event.pressed and finger == _finger:
		var confirmed := _pressed
		_clear_press()
		if command != confirmed or (event is InputEventScreenTouch and event.canceled):
			return
		match confirmed:
			"skip": skip()
			"settings": game.shell.settings_button.pressed.emit()
			_:
				_activate_target()
				var focus := get_viewport().gui_get_focus_owner()
				if focus != null:
					focus.release_focus()


func _hit(point: Vector2) -> String:
	var safe := _safe()
	if _button_rect(_skip, safe).has_point(point):
		return "skip"
	if target_action.is_valid() and target_rect.has_point(point):
		return str(_target_serial)
	if _button_rect(game.shell.settings_button, safe).has_point(point):
		return "settings"
	return ""


func _pointer_event(event: InputEvent) -> bool:
	return event is InputEventScreenTouch or (event is InputEventMouseButton \
		and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION)


func _cancel_drag(event: InputEvent, point: Vector2) -> void:
	if _finger != NO_POINTER and (event is InputEventScreenDrag or event is InputEventMouseMotion) \
			and _start.distance_to(point) * Ui.point_scale(self) > 10:
		_pressed = ""


func _clear_press() -> void:
	_finger = NO_POINTER
	_pressed = ""
	_resource = ""
	_hold_serial += 1


func cancel_pointer() -> void:
	_clear_press()
	_long_resource = ""


func _tip_input(event: InputEvent) -> void:
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouse):
		return
	var point: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
	if not _pointer_event(event):
		if _resource != "":
			_cancel_drag(event, point)
		return
	var finger: int = event.index if event is InputEventScreenTouch else -1
	if event.pressed:
		if tip_visible():
			hide_spotlight()
		if _finger == NO_POINTER:
			_long_resource = ""
		if _finger != NO_POINTER or is_instance_valid(game.heroes._hero_gallery):
			return
		var safe := _safe()
		var ids := ["diplomatie"]
		if game.view == "cité":
			ids.append_array(game.shell._counter_buttons.keys())
		for id: String in ids:
			if (Text.RESOURCE_TIPS.has(id) or id == "diplomatie") and _button_rect(_tip_button(id), safe).has_point(point):
				_resource = id
				_pressed = id
				_finger = finger
				_start = point
				_wait_resource(_hold_serial)
				return
	elif finger == _finger and _resource != "":
		_clear_press()
		_release_long_resource.call_deferred(_hold_serial)


func _wait_resource(serial: int) -> void:
	await get_tree().create_timer(HOLD_SECONDS).timeout
	if serial != _hold_serial or _pressed.is_empty() or _suspended() or active():
		return
	var safe := _safe()
	var button := _tip_button(_resource)
	var rect := _button_rect(button, safe)
	if rect.has_area():
		_long_resource = _resource
		var words: Array = Text.DIPLOMACY_TIP if _resource == "diplomatie" else Text.RESOURCE_TIPS[_resource]
		present_tip(words, rect, safe, false, Callable())


func _tip_button(id: String) -> Button:
	return game.shell._tab_buttons[id] if id == "diplomatie" else game.shell._counter_buttons[id]


func _release_long_resource(serial: int) -> void:
	if serial == _hold_serial:
		_long_resource = ""


func counter_held(id: String) -> bool:
	return _long_resource == id


func allow_building_tip() -> bool:
	return not active() and not _suspended() and game.shell._reserve_id.is_empty()


func building_tip(site: String) -> void:
	var world: World = game.world
	var id: String = world.lots.get(site, site)
	if World.LOTS.has(site) and id.is_empty():
		id = world.planned_building(site)
	if not Text.BUILDING_TIPS.has(id):
		return
	var safe := _safe()
	var marker: Button = game.city.stage._markers.get(site)
	present_tip(Text.BUILDING_TIPS[id], _button_rect(marker, safe), safe, false, Callable())
