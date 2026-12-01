extends RefCounted

const Ui = preload("res://scripts/ui.gd")
const Text = preload("res://scripts/tutorial/texts.gd")
const Route = preload("res://scripts/tutorial/route.gd")
const Book = preload("res://scripts/tutorial/grimoire.gd")
const World = preload("res://scripts/world.gd")
const KEY := "premiere_lanterne"

var game: Control
var local_world: World
var state: Dictionary
var pending: Array = []
var shelf: HBoxContainer
var card: PanelContainer
var help_button: Button
var input: LineEdit
var error: Label
var book: Book
var normal_host: Container
var last_display: Array
var outline: Panel
var current_topic := "city"
var lesson_topic := ""
var return_focus: WeakRef
var naming := false


func setup(host: Control) -> void:
	game = host
	local_world = game.world
	state = local_world.strategy_data.get(KEY, {})
	if state.is_empty() and not game.demo_city and game.store.new_city:
		state = {"phase": "welcome", "step": 0, "visits": {}}
		local_world.strategy_data[KEY] = state


func mount() -> void:
	normal_host = game.shell._status.get_parent()
	shelf = Ui.row(5)
	shelf.name = "GuideAcademie"
	shelf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	normal_host.add_child(shelf)
	normal_host.move_child(shelf, game.shell._status.get_index())
	card = Ui.panel(Ui.box(Ui.SHEET, Ui.EDGE, 14, 10, 7))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shelf.add_child(card)
	help_button = _help_button()
	help_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	shelf.add_child(help_button)
	shelf.alignment = BoxContainer.ALIGNMENT_END
	help_button.pressed.connect(func() -> void: open_help(current_topic))


func _help_button() -> Button:
	var button := Ui.button("?")
	button.custom_minimum_size = Vector2(49, 49)
	button.accessibility_name = Text.HELP
	return button


func add_deposit_help(row: Container) -> void:
	var button := _help_button()
	button.accessibility_name = "%s · %s" % [Text.HELP, Text.PAGES.deposit[0]]
	button.pressed.connect(open_help.bind("deposit"))
	row.add_child(button)


func _persist(with_order := false) -> void:
	local_world.strategy_data[KEY] = state
	if game.demo_city:
		return
	if game._remote_play:
		# La vallée reste autoritaire sur sa cité. Le carnet appartient à cet appareil.
		game._save_ok = game.store.save(local_world)
	elif not with_order:
		game._save()


func clear_pending() -> void:
	pending.clear()
	naming = false


func receive_reply(result: Dictionary, caravan_reply: bool) -> void:
	if result.is_empty():
		return
	if caravan_reply:
		accept_result(["caravane"], result)
	else:
		accept_result(pending, result)
		clear_pending()


func accept_result(order: Array, result: Dictionary) -> void:
	if naming and order.slice(0, 2) == ["territoire", "rename"]:
		naming = false
		if not result.get("ok", false):
			if is_instance_valid(error):
				error.text = result.get("message", "")
			return
		state["phase"] = "guided"
		_persist(true)
		return
	if not result.get("ok", false) or not Route.matches(step_id(), order):
		return
	lesson_topic = current_topic
	if step_id() == "claim":
		state["claimed"] = order[2]
	if step_id() == "battle" and not game._remote_play:
		state["phase"] = "valley_later"
		state["notice"] = Text.DONE
	elif step_id() == "caravan":
		state["phase"] = "done"
		state["notice"] = Text.DELIVERED
	state["step"] = int(state["step"]) + 1
	_persist(true)


func step_id() -> String:
	var i := int(state.get("step", 0))
	if state.get("phase") == "guided" and i >= 0 and i < Text.STEPS.size():
		return Text.STEPS[i][0]
	return ""


func refresh() -> void:
	if shelf == null:
		return
	if not game._remote_play and local_world != game.world:
		local_world = game.world
		state = local_world.strategy_data.get(KEY, {})
	if state.get("phase") == "valley_later" and game._remote_play:
		state["phase"] = "guided"
		state.erase("notice")
		_persist()
	elif step_id() == "caravan" and not game._remote_play:
		state["phase"] = "valley_later"
		_persist()
	var next_topic := Route.topic(game)
	if next_topic != current_topic:
		lesson_topic = ""
	current_topic = next_topic
	help_button.accessibility_name = "%s · %s" % [Text.HELP, Text.PAGES[current_topic][0]]
	var host := normal_host
	if game.heroes._hero_gallery != null:
		host = game.heroes._hero_gallery._title.get_parent().get_parent()
	elif game.settlement.is_open():
		host = game.settlement._settlement_kind.get_parent().get_parent()
	if shelf.get_parent() != host:
		shelf.reparent(host, false)
		host.move_child(shelf, game.shell._status.get_index() if host == normal_host else 1)
	var display := _display()
	if display != last_display:
		last_display = display
		_draw_card(display)
	_place_help()
	_highlight(false)
	if is_instance_valid(book):
		game.move_child(book, -1)


func _place_help() -> void:
	var header: Container = shelf
	if not card.visible:
		if game.heroes._hero_gallery != null:
			header = game.heroes._hero_gallery._title.get_parent()
		elif game.settlement.is_open():
			header = game.settlement._settlement_kind.get_parent()
		elif game.shell.sheet.visible:
			header = game.shell.sheet_title.get_parent()
	if help_button.get_parent() != header:
		help_button.reparent(header, false)
	shelf.visible = card.visible or header == shelf


func release_gallery(gallery: Control) -> void:
	if gallery.is_ancestor_of(shelf):
		shelf.reparent(normal_host, false)
		normal_host.move_child(shelf, game.shell._status.get_index())
	if gallery.is_ancestor_of(help_button):
		help_button.reparent(shelf, false)


func _display() -> Array:
	var phase: String = state.get("phase", "")
	if phase == "welcome" and current_topic == "city" and not game.city.inspecting:
		return ["welcome"]
	if state.has("notice"):
		return ["notice", state["notice"]]
	var step := step_id()
	var page: Array = Text.PAGES[current_topic]
	var relevant := {"upgrade": "city", "assign": "population", "claim": "tile", "deposit": "tile",
		"research": "research", "recruit": "units", "battle": "expedition", "caravan": "caravan"}
	if phase in ["guided", "done", "valley_later"] and not state.get("skipped", false):
		var line := int(state.get("visits", {}).get(current_topic, 0))
		if line < 2 and lesson_topic != current_topic and relevant.get(step) != current_topic and not (step == "battle" and current_topic == "heroes"):
			return ["visit", current_topic, line, page[line + 1]]
	if not step.is_empty():
		var spec: Array = Text.STEPS[int(state["step"])]
		return ["step", step, Route.note(game, step, spec[2]), spec[1], game._remote_play]
	return ["idle"]


func _draw_card(display: Array) -> void:
	for child in card.get_children():
		card.remove_child(child)
		child.queue_free()
	card.visible = display[0] != "idle"
	if not card.visible:
		return
	var body := Ui.stack(4)
	card.add_child(body)
	if display[0] == "welcome":
		body.add_child(Ui.label(Text.WELCOME, 26, Ui.GOLD, true, true))
		body.add_child(Ui.label(Text.INTRO, 16, Ui.TEXT, false, true))
		input = Ui.name_field()
		input.name = "NomDeLaCite"
		input.accessibility_name = Text.NAME_LABEL
		input.placeholder_text = Text.NAME_LABEL
		input.custom_minimum_size.y = 49
		input.max_length = 24
		input.text = game.capital_name()
		input.focus_entered.connect(input.select_all)
		body.add_child(input)
		error = Ui.label("", 15, Ui.ALERT, false, true)
		body.add_child(error)
		input.text_submitted.connect(_found)
		var actions := Ui.row(5)
		body.add_child(actions)
		_button(actions, Text.FOUND, func() -> void: _found(input.text), true)
		_button(actions, Text.SKIP, skip)
		return
	var heading := Text.GUIDE
	if display[0] == "step":
		var total := Text.STEPS.size() if game._remote_play else Text.STEPS.size() - 1
		heading += " · %d/%d" % [int(state["step"]) + 1, total]
	elif display[0] == "visit":
		heading = "%s · %s" % [Text.VISIT, Text.PAGES[current_topic][0]]
	body.add_child(Ui.label(heading, 16, Ui.GOLD, true, true))
	var words: String = display.back() if display[0] == "visit" else display[1]
	if display[0] == "step":
		words = display[2]
	body.add_child(Ui.label(words, 16, Ui.TEXT, false, true))
	var row := Ui.row(5)
	body.add_child(row)
	match display[0]:
		"step":
			_button(row, display[3], guide_to_action, true)
			_button(row, Text.SKIP, skip)
		"notice": _button(row, Text.GOT_IT, _dismiss_notice)
		"visit":
			_button(row, Text.NEXT if display[2] == 0 else Text.GOT_IT, _next_visit)
			if not step_id().is_empty():
				_button(row, Text.STEPS[int(state["step"])][1], guide_to_action)
				_button(row, Text.SKIP, skip)


func _button(parent: Container, caption: String, action: Callable, primary := false) -> void:
	var button := Ui.button(caption, primary)
	button.custom_minimum_size = Vector2(49, 49)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	button.pressed.connect(action)


func _found(value: String) -> void:
	if naming:
		return
	naming = true
	var seat: Dictionary = game.territory_map()["seats"][game.territory_seat()]
	game.submit_order(["territoire", "rename", seat["capital"], value])
	if game._order_failed and is_instance_valid(error):
		naming = false
		error.text = game._feedback


func _dismiss_notice() -> void:
	state.erase("notice")
	_persist()
	refresh()


func _next_visit() -> void:
	var visits: Dictionary = state["visits"]
	visits[current_topic] = int(visits.get(current_topic, 0)) + 1
	_persist()
	refresh()


func guide_to_action() -> void:
	Route.visit(game, step_id(), state.get("claimed", ""))
	var frame := game.get_tree().process_frame
	if not frame.is_connected(_reveal_action):
		frame.connect(_reveal_action, CONNECT_ONE_SHOT)


func _reveal_action() -> void:
	_highlight.call_deferred(true)


func _highlight(reveal: bool) -> void:
	if not is_instance_valid(game) or not game.is_inside_tree():
		return
	if is_instance_valid(outline):
		outline.free()
	var step := step_id()
	if step.is_empty():
		return
	var scope: Control = game.heroes._hero_gallery if game.heroes._hero_gallery != null else game.shell.sheet.surface
	if not scope.is_visible_in_tree() or scope.get_meta("exiting", false):
		return
	var fallback: Button
	var prepare: Button
	for node in scope.find_children("*", "Button", true, false):
		var button := node as Button
		if not button.is_visible_in_tree():
			continue
		var order: Array = button.get_meta("guide_order", [])
		if prepare == null and not button.disabled:
			if step == "caravan" and button.get_meta("guide_cargo", false):
				prepare = button
			elif step == "assign" and order.slice(0, 1) == ["release_worker"] and game.world.worker_assignments().get(order[1], 0) > 0:
				prepare = button
		if not Route.matches(step, order) and not (step == "battle" and order.slice(0, 1) == ["train_hero"]):
			continue
		if fallback == null:
			fallback = button
		if button.disabled:
			continue
		if step == "assign" and (game.world.free_workers() == 0 or game.world.worker_slots(order[1]) <= int(game.world.worker_assignments().get(order[1], 0))):
			continue
		fallback = button
		prepare = null
		break
	if prepare != null:
		fallback = prepare
	if fallback == null:
		return
	outline = Panel.new()
	outline.name = "CibleDuGuide"
	outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outline.add_theme_stylebox_override("panel", Ui.box(Color.TRANSPARENT, Ui.GOLD, 10, 0, 0, 3))
	fallback.add_child(outline)
	outline.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if reveal and game.shell.scroll.is_ancestor_of(fallback):
		game.shell.scroll.ensure_control_visible(fallback)


func skip() -> void:
	clear_pending()
	lesson_topic = ""
	state = {"phase": "done", "skipped": true, "visits": {}}
	_persist()
	refresh()


func restart() -> void:
	clear_pending()
	lesson_topic = ""
	close_book()
	state = {"phase": "guided", "step": 0, "visits": {}}
	_persist()
	guide_to_action()
	refresh()


func open_help(id: String) -> void:
	if not is_instance_valid(book):
		var focus := game.get_viewport().gui_get_focus_owner()
		if focus != null:
			return_focus = weakref(focus)
		book = Book.new()
		game.add_child(book)
		book.closed.connect(close_book)
		book.restart_requested.connect(restart)
	book.help(id)


func close_book() -> void:
	if is_instance_valid(book):
		game.remove_child(book)
		book.queue_free()
		book = null
	if return_focus != null:
		var former = return_focus.get_ref()
		if is_instance_valid(former) and former.is_visible_in_tree():
			former.grab_focus()
		return_focus = null
