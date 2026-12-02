extends RefCounted

const Ui = preload("res://scripts/ui.gd")
const Text = preload("res://scripts/tutorial/texts.gd")
const Route = preload("res://scripts/tutorial/route.gd")
const Book = preload("res://scripts/tutorial/grimoire.gd")
const World = preload("res://scripts/world.gd")
const Format = preload("res://scripts/ui_format.gd")
const Strategy = preload("res://scripts/strategy.gd")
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
var _feedback_draft: Dictionary
var normal_host: Container
var last_display: Array
var outline: Panel
var current_topic := "city"
var return_focus: WeakRef
var naming := false
var _caravan_delivery: Dictionary = {}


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
	card = Ui.panel(Ui.parchment(24, 12))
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
	add_context_help(row, "deposit")


func add_context_help(row: Container, topic: String) -> void:
	var button := _help_button()
	button.accessibility_name = "%s · %s" % [Text.HELP, Text.PAGES[topic][0]]
	button.pressed.connect(open_help.bind(topic))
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


func leave_valley() -> void:
	clear_pending()
	_caravan_delivery.clear()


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
				_show_name_error(result.get("message", ""))
			return
		state["phase"] = "guided"
		_persist(true)
		return
	if not result.get("ok", false):
		return
	var step := step_id()
	if step == "assign" and order == ["release_worker", "futaie"]:
		state["futaie_released"] = true
		_persist(true)
		return
	if not Route.matches(step, order, state.get("deposit_target", "")):
		return
	state.erase("notice")
	match step:
		"upgrade": state["notice"] = Text.UPGRADE_STARTED
		"claim":
			state["claimed"] = order[2]
			state["deposit_target"] = order[2]
		"research": state["notice"] = Text.RESEARCH_STARTED
		"battle":
			state["battle_review"] = true
			state["battle_review_in_valley"] = game._remote_play
			_persist(true)
			return
		"caravan":
			state["phase"] = "done"
			var destination: String = game.caravan.city_name(game.caravan._caravan_destination)
			_caravan_delivery = {"destination": destination, "due_at": int(result["due_at"])}
	state["step"] = int(state["step"]) + 1
	_persist(true)


func step_id() -> String:
	var i := int(state.get("step", 0))
	if state.get("phase") == "guided" and i >= 0 and i < Text.STEPS.size() \
			and (not state.get("battle_review", false) or _review_in_this_city()):
		return Text.STEPS[i][0]
	return ""


func guides_lanterns() -> bool:
	return step_id() in ["recruit", "battle"]


func _review_in_this_city() -> bool:
	# Les anciens carnets passaient à « valley_later » dès le départ en solo.
	return state.get("battle_review_in_valley", state.get("phase") == "guided") == game._remote_play


func _awaits_battle_result(site: String) -> bool:
	return site == Route.ENCOUNTER and state.get("battle_review", false) \
		and _review_in_this_city()


func battle_result_opened(site: String) -> void:
	if not _awaits_battle_result(site):
		return
	if step_id() == "battle":
		state["step"] = int(state["step"]) + 1
	state.erase("battle_review")
	state.erase("battle_review_in_valley")
	if not game._remote_play and state.get("phase") != "done":
		state["phase"] = "valley_later"
		state["notice"] = Text.DONE
	_persist()


func refresh() -> void:
	if shelf == null:
		return
	if not game._remote_play and local_world != game.world:
		local_world = game.world
		state = local_world.strategy_data.get(KEY, {})
	if state.get("phase") == "valley_later" and game._remote_play and not state.get("battle_review", false):
		state["phase"] = "guided"
		state.erase("notice")
		_persist()
	elif step_id() == "caravan" and not game._remote_play:
		state["phase"] = "valley_later"
		_persist()
	current_topic = Route.topic(game)
	help_button.accessibility_name = "%s · %s" % [Text.HELP, Text.PAGES[current_topic][0]]
	var host := normal_host
	if game.heroes._hero_gallery != null:
		host = game.heroes._hero_gallery._title.get_parent().get_parent()
	elif game.settlement.is_open():
		host = game.settlement._settlement_kind.get_parent().get_parent()
	if shelf.get_parent() != host:
		shelf.reparent(host, false)
		host.move_child(shelf, game.shell._status.get_index() if host == normal_host else 1)
	if not game.live_updates.has(_update_card):
		game.live_updates.append(_update_card)
	_update_card()
	_place_help()
	if is_instance_valid(book):
		game.move_child(book, -1)


func _update_card() -> void:
	if step_id() == "recruit":
		var guard := Strategy.unit_status(game.world, Route.GUARD)
		if guard["training"] or int(guard["count"]) >= Strategy.GUIDED_GUARD_COUNT:
			state["step"] = int(state["step"]) + 1
			state.erase("notice")
			_persist()
	if step_id() == "deposit":
		var preferred: String = state.get("claimed", Route.FIRST_CELL)
		var target := Route.deposit_target(game.world, Route.territory(game), preferred)
		if target != state.get("deposit_target", ""):
			state["deposit_target"] = target
			_persist()
	var display := _display()
	if display != last_display:
		last_display = display
		_draw_card(display)
		_place_help()
		if game.shell.sheet.visible:
			game.shell.queue_sheet_fit()
	_highlight(false)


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
	var battle := Strategy.battle(game.world)
	if _awaits_battle_result(battle.get("site", "")):
		return ["battle_review", battle.has("report")]
	if game._remote_play and not _caravan_delivery.is_empty():
		var remaining: int = _caravan_delivery["due_at"] - game.world.now
		if remaining > 0:
			return ["notice", Text.DELIVERED % [_caravan_delivery["destination"], Format.duration(remaining)]]
	var step := step_id()
	var visit := ""
	var relevant := {"upgrade": "city", "assign": "population", "claim": "tile", "deposit": "tile",
		"research": "research", "recruit": "units", "battle": "expedition", "caravan": "caravan"}
	if phase in ["guided", "done", "valley_later"] and not state.get("skipped", false):
		if not state.get("visits", {}).get(current_topic, false) and relevant.get(step) != current_topic and not (step == "battle" and current_topic in ["heroes", "units"]):
			visit = current_topic
	if not step.is_empty():
		var spec: Array = Text.STEPS[int(state["step"])]
		var lesson := Route.lesson(game, spec, state)
		return ["step", step, lesson[0], lesson[1], state.get("notice", ""), visit]
	var notice: String = state.get("notice", "")
	if notice == Text.DONE and current_topic == "battle" and battle.has("report"):
		return ["idle"]
	if not notice.is_empty() and not notice.begins_with(Text.DELIVERED.get_slice("%s", 0)):
		return ["notice", notice]
	if not visit.is_empty():
		return ["visit", visit]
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
		body.add_child(Ui.label(Text.WELCOME, 26, Ui.INK, true, true))
		body.add_child(Ui.label(Text.INTRO, 16, Ui.INK, false, true))
		input = Ui.name_field()
		input.name = "NomDeLaCite"
		input.accessibility_name = Text.NAME_LABEL
		input.placeholder_text = Text.NAME_LABEL
		input.custom_minimum_size.y = 49
		input.text = game.capital_name()
		input.focus_entered.connect(input.select_all)
		body.add_child(Ui.label(Text.NAME_LABEL, 14, Ui.INK, false, true))
		body.add_child(input)
		error = Ui.label("", 15, Color("#803d49"), false, true)
		error.hide()
		body.add_child(error)
		input.text_submitted.connect(_found)
		_button(body, Text.FOUND, func() -> void: _found(input.text), true)
		_button(body, Text.SKIP, skip)
		return
	if display[0] != "visit":
		var heading := Text.GUIDE
		if display[0] == "step":
			heading += " · %d/%d" % [int(state["step"]) + 1, Text.STEPS.size()]
		body.add_child(Ui.label(heading, 16, Ui.INK, true, true))
	match display[0]:
		"step":
			if not String(display[4]).is_empty():
				body.add_child(Ui.label(display[4], 14, Color("#306359"), false, true))
			if not String(display[2]).is_empty():
				body.add_child(Ui.label(display[2], 16, Ui.INK, false, true))
			if not String(display[3]).is_empty():
				_button(body, display[3], guide_to_action)
			if not String(display[5]).is_empty():
				_draw_visit(body, display[5])
		"notice":
			body.add_child(Ui.label(display[1], 16, Ui.INK, false, true))
			_button(body, Text.GOT_IT, _dismiss_notice)
		"battle_review":
			body.add_child(Ui.label(Text.BATTLE_FINISHED if display[1] else Text.BATTLE_STARTED, 16, Ui.INK, false, true))
			_button(body, Text.SEE_RESULT if display[1] else Text.REVIEW, game.expedition.visit_lanterns, true)
		"visit": _draw_visit(body, display[1])


func _draw_visit(body: VBoxContainer, topic: String) -> void:
	body.add_child(Ui.label(Text.VISIT, 13, Ui.INK, true, true))
	body.add_child(Ui.label(Text.page(topic).get_slice(". ", 0).trim_suffix(".") + ".", 13, Ui.INK, false, true))
	_button(body, Text.READ_HELP, open_help.bind(topic))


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
		_show_name_error(game._feedback)


func _show_name_error(message: String) -> void:
	var prefix := "Le nom doit contenir de "
	error.text = "Choisissez un nom de " + message.trim_prefix(prefix) if message.begins_with(prefix) else message
	error.visible = not error.text.is_empty()


func _dismiss_notice() -> void:
	_caravan_delivery.clear()
	state.erase("notice")
	_persist()
	refresh()


func guide_to_action() -> void:
	var step := step_id()
	var action: String = Route.lesson(game, Text.STEPS[int(state["step"])], state)[1] if step == "battle" else ""
	if state.erase("notice"):
		_persist()
	Route.visit(game, step, state.get("deposit_target", ""), action)
	_reveal_action()


func _reveal_action() -> void:
	var tree := game.get_tree()
	# La fiche ajuste d’abord sa hauteur et restaure son défilement.
	await tree.process_frame
	await tree.process_frame
	if not is_instance_valid(game) or not game.is_inside_tree():
		return
	if step_id() == "deposit" and game.shell.sheet.visible:
		var caption: Control = game.shell.options.find_child("SuiviDuRattachement", true, false)
		if caption != null:
			game.shell.scroll.ensure_control_visible(caption)
	_highlight(true)


func _highlight(reveal: bool) -> void:
	if not is_instance_valid(game) or not game.is_inside_tree():
		return
	var target := _action_button()
	if is_instance_valid(outline) and outline.get_parent() != target:
		outline.free()
	if target == null:
		return
	if not is_instance_valid(outline):
		outline = Panel.new()
		outline.name = "CibleDuGuide"
		outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
		outline.add_theme_stylebox_override("panel", Ui.box(Color.TRANSPARENT, Ui.GOLD, 10, 0, 0, 3))
		target.add_child(outline)
		outline.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if reveal and game.shell.scroll.is_ancestor_of(target):
		game.shell.scroll.ensure_control_visible(target)


func _action_button() -> Button:
	var step := step_id()
	if step.is_empty() or last_display[0] != "step":
		return null
	var scope: Control = game.heroes._hero_gallery if game.heroes._hero_gallery != null else game.shell.sheet.surface
	if not scope.is_visible_in_tree() or scope.get_meta("exiting", false):
		return null
	var target: String = state.get("deposit_target", "")
	var assignment := Route.assignment_order(game.world) if step == "assign" else []
	if step == "caravan" and not game.caravan._caravan_cargo.is_empty():
		var send: Button = game.caravan._caravan_submit
		return send if is_instance_valid(send) and send.is_visible_in_tree() and not send.disabled else null
	var wood_row := scope.find_child("Caravane_bois", true, false) if step == "caravan" else null
	for node in scope.find_children("*", "Button", true, false):
		var button := node as Button
		if not button.is_visible_in_tree() or button.disabled:
			continue
		var order: Array = button.get_meta("guide_order", [])
		match step:
			"assign":
				if order == assignment:
					return button
				continue
			"caravan":
				if button.get_parent() == wood_row and button.get_meta("guide_cargo", false):
					return button
				continue
			"battle":
				if last_display[3] == "Voir Maëlys" and order in [["train_hero", Route.HERO], ["select_hero", Route.HERO]]:
					return button
				if last_display[3] == "Voir les unités" and order == ["train_unit", Route.GUARD]:
					return button
				if last_display[3] != "Aller aux Lanternes":
					continue
		if not Route.matches(step, order, target):
			continue
		return button
	return null


func skip() -> void:
	clear_pending()
	_caravan_delivery.clear()
	close_book()
	state = {"phase": "done", "skipped": true, "visits": {}}
	_persist()
	refresh()


func restart() -> void:
	clear_pending()
	_caravan_delivery.clear()
	close_book()
	state = {"phase": "guided", "step": 0, "visits": {}}
	_persist()
	guide_to_action()
	refresh()


func open_help(id: String) -> void:
	if not is_instance_valid(book):
		_feedback_draft = game.feedback.capture()
		var focus := game.get_viewport().gui_get_focus_owner()
		if focus != null:
			return_focus = weakref(focus)
		book = Book.new()
		game.add_child(book)
		book.closed.connect(close_book)
		book.restart_requested.connect(restart)
		book.skip_requested.connect(skip)
		book.feedback_requested.connect(func() -> void: game.feedback.present(_feedback_draft))
	book.help(id)
	if state.has("visits") and not state["visits"].get(id, false):
		state["visits"][id] = true
		_persist()
		_update_card()


func close_book() -> void:
	if is_instance_valid(book):
		game.remove_child(book)
		book.queue_free()
		book = null
	_feedback_draft.clear()
	if return_focus != null:
		var former = return_focus.get_ref()
		if is_instance_valid(former) and former.is_visible_in_tree():
			former.grab_focus()
		elif help_button.is_visible_in_tree():
			help_button.grab_focus()
		return_focus = null
