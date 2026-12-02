extends RefCounted

const Ui = preload("res://scripts/ui.gd")
const Fiche = preload("res://scripts/ui_fiche.gd")
const Text = preload("res://scripts/tutorial/texts.gd")
const Route = preload("res://scripts/tutorial/route.gd")
const Book = preload("res://scripts/tutorial/grimoire.gd")
const World = preload("res://scripts/world.gd")
const Format = preload("res://scripts/ui_format.gd")
const Strategy = preload("res://scripts/strategy.gd")
const KEY := "premiere_lanterne"
const BUBBLE_SIZE := Vector2(250, 52)

var game: Control
var local_world: World
var state: Dictionary
var pending: Array = []
var shelf: HBoxContainer
var card: PanelContainer
var help_button: Button
var _welcome_skip: Button
var _top_help: HBoxContainer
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
var _previous_topic := ""
var _visit_topic := ""
var _placement := ""
var _welcome_form := false


func setup(host: Control) -> void:
	game = host
	local_world = game.world
	state = local_world.strategy_data.get(KEY, {})
	if state.is_empty() and not game.demo_city and game.store.new_city:
		state = {"phase": "welcome", "step": 0, "visits": {}, "opening": true}
		local_world.strategy_data[KEY] = state


func mount() -> void:
	normal_host = game.shell._status.get_parent()
	_top_help = Ui.row(0)
	_top_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_help.alignment = BoxContainer.ALIGNMENT_END
	normal_host.add_child(_top_help)
	normal_host.move_child(_top_help, game.shell._status.get_index())
	_top_help.hide()
	shelf = Ui.row(5)
	shelf.name = "GuideAcademie"
	shelf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	normal_host.add_child(shelf)
	normal_host.move_child(shelf, game.shell._status.get_index())
	card = Ui.panel(Ui.parchment(24, 12))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shelf.add_child(card)
	_welcome_skip = Ui.button(Text.SKIP)
	_welcome_skip.add_theme_font_size_override("font_size", 13)
	Ui.button_surfaces(_welcome_skip, Ui.box(Ui.DOCK, Color.TRANSPARENT, 8, 6), Ui.box(Ui.DOCK_SELECTED, Color.TRANSPARENT, 8, 6))
	_welcome_skip.pressed.connect(skip)
	_welcome_skip.hide()
	shelf.add_child(_welcome_skip)
	help_button = _help_button()
	help_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	shelf.add_child(help_button)
	shelf.alignment = BoxContainer.ALIGNMENT_END
	help_button.pressed.connect(_tap_iris)


# Le lot D lit une seule phrase pour le site affiché dans sa fiche.
func consigne_pour(site: String) -> String:
	if state.get("minimized_step", "") == _step_key():
		return ""
	return Route.city_instruction(game.world, step_id(), site, state)


func _help_button() -> Button:
	var button := Ui.button("?")
	button.custom_minimum_size = Vector2(49, 49)
	button.accessibility_name = Text.HELP
	return button


func add_deposit_help(row: Container) -> void:
	add_context_help(row, "deposit", true)


func add_context_help(row: Container, topic: String, on_paper := false) -> void:
	var button := Fiche.icon_button("?", Text.HELP) if on_paper else _help_button()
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
		_welcome_form = false
		_persist(true)
		return
	if not result.get("ok", false):
		return
	var step := step_id()
	var target: String = state.get("deposit_target", "")
	if step == "assign":
		target = Route.assignment_site(game.world, state)
	if step == "assign" and order == ["release_worker", target]:
		if target == "futaie":
			state["futaie_released"] = true
		_persist(true)
		return
	if not Route.matches(step, order, target):
		return
	state.erase("notice")
	match step:
		"build_futaie": state["opening_job"] = Route.chosen_construction(game.world, order)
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
	var steps := _steps()
	if state.get("phase") == "guided" and i >= 0 and i < steps.size() \
			and (not state.get("battle_review", false) or _review_in_this_city()):
		return steps[i][0]
	return ""


func _steps() -> Array:
	return Text.STEPS if state.get("opening", false) else Text.LEGACY_STEPS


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
		_previous_topic = ""
		_visit_topic = ""
	if state.get("phase") == "valley_later" and game._remote_play and not state.get("battle_review", false):
		state["phase"] = "guided"
		state.erase("notice")
		_persist()
	elif step_id() == "caravan" and not game._remote_play:
		state["phase"] = "valley_later"
		_persist()
	current_topic = Route.topic(game)
	if not game.live_updates.has(_update_card):
		game.live_updates.append(_update_card)
	_update_card()
	_place_help()
	if is_instance_valid(book):
		game.move_child(book, -1)
	# Le cartouche guidé de la fondation (ville v2, lot 3) suit l’étape d’Iris.
	if game.get("city") != null:
		game.city.refresh_guide()


func _update_card() -> void:
	# La cité alliée ou une première construction libre peut avoir devancé Iris.
	var step := step_id()
	if step == "build_futaie":
		var job := Route.active_construction(game.world)
		if job.is_empty():
			job = Route.occupied_construction(game.world)
		if not job.is_empty():
			state["opening_job"] = job
			state["step"] = int(state["step"]) + 1
			_persist()
	if (step == "build_serre" and game.world.building_level("serre") > 0) \
			or (step == "research" and state.get("opening", false) and (Route.RESEARCH in game.world.acquired_technologies() \
				or game.world.research_in_progress().get("id") == Route.RESEARCH)):
		state["step"] = int(state["step"]) + 1
		_persist()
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
	var action_topic := _action_topic(display)
	var topic_changed := current_topic != _previous_topic
	if topic_changed:
		_visit_topic = ""
	var minimized: String = state.get("minimized_step", "")
	if not minimized.is_empty() and (minimized != _step_key()
			or (topic_changed and not _previous_topic.is_empty() and current_topic == action_topic)):
		state.erase("minimized_step")
		_persist()
		minimized = ""
	_previous_topic = current_topic
	var minimized_card: bool = not minimized.is_empty() and (display[0] != "idle" or state.get("phase") == "welcome")
	help_button.text = "Iris" if minimized_card else "?"
	help_button.accessibility_name = "Rouvrir le guide d’Iris" if minimized_card else "%s · %s" % [Text.HELP, Text.PAGES[current_topic][0]]
	if minimized_card:
		display = ["idle"]
	elif display[0] in ["step", "idle"]:
		_update_first_visit(action_topic)
		if display[0] == "step":
			display.append(_visit_topic)
		elif not _visit_topic.is_empty():
			display = ["visit", _visit_topic]
	else:
		_visit_topic = ""
	var placement := _shelf_placement()
	_place_shelf(placement == "bubble" or placement == "city_sheet")
	if display != last_display or placement != _placement:
		var appearing := _placement != "bubble" or not card.visible
		last_display = display
		_placement = placement
		_draw_card(display, appearing)
		_place_help()
		if game.shell.sheet.visible:
			game.shell.queue_sheet_fit()
	_highlight(false)


func _action_topic(display: Array) -> String:
	match display[0]:
		"welcome": return "city"
		"battle_review": return "battle"
		"step":
			if display[1] == "battle":
				return {"Voir Maëlys": "heroes", "Voir les unités": "units"}.get(display[3], "expedition")
			if display[1] == "assign" and display[3] in [Text.SEE_FREE_PLOT, Text.SEE_WORK]:
				return "city"
			if display[1] == "recruit" and display[3] == "Voir la population":
				return "population"
			return {"upgrade": "city", "build_futaie": "city", "build_serre": "city", "assign": "population", "claim": "tile", "deposit": "tile",
				"research": "research", "recruit": "units", "caravan": "caravan"}.get(display[1], "")
	return ""


func _update_first_visit(action_topic: String) -> void:
	if state.get("phase", "") not in ["guided", "done", "valley_later"] or state.get("skipped", false) \
			or current_topic == action_topic or (step_id() == "battle" and current_topic in ["heroes", "units"]):
		_visit_topic = ""
		return
	var visits: Dictionary = state.get("visits", {})
	if not visits.get(current_topic, false):
		_visit_topic = current_topic
		visits[current_topic] = true
		state["visits"] = visits
		_persist()


func _step_key() -> String:
	return "%s/%s/%s" % [state.get("phase", ""), state.get("step", 0), state.get("battle_review", false)]


func _dismiss_card() -> void:
	_welcome_form = false
	state["minimized_step"] = _step_key()
	_visit_topic = ""
	_persist()
	_update_card()
	if help_button.is_visible_in_tree():
		help_button.grab_focus()


func _tap_iris() -> void:
	if help_button.text != "Iris":
		open_help(current_topic)
		return
	state.erase("minimized_step")
	_persist()
	if state.get("phase") == "welcome":
		if game.view != "cité":
			game.navigate("cité")
		elif game.city.inspecting or game._resource_open == "population":
			game.dismiss_details()
	elif game.view == "cité" and game.city.inspecting and game._resource_open.is_empty() \
			and not consigne_pour(game.city.selected_site).is_empty():
		game.render(true)
	_update_card()


func _dismiss_visit() -> void:
	_visit_topic = ""
	_update_card()


func _shelf_placement() -> String:
	if not _in_city() or _welcome_form:
		return "full"
	if current_topic == "city" and game.city.inspecting and not consigne_pour(game.city.selected_site).is_empty():
		return "city_sheet"
	return "bubble"


func _in_city() -> bool:
	return game.view == "cité" and current_topic in ["city", "population"]


func _place_shelf(compact: bool) -> void:
	var host := normal_host
	if game.heroes._hero_gallery != null:
		host = game.heroes._hero_gallery.help_row.get_parent()
	elif game.settlement.is_open():
		host = game.settlement.help_row.get_parent().get_parent()
	if shelf.get_parent() != host:
		shelf.reparent(host, false)
	if host == normal_host:
		var neighbor: Control = game.shell._nav_rail if compact else game.shell._status
		var index := neighbor.get_index()
		if shelf.get_index() < index:
			index -= 1
		if shelf.get_index() != index:
			host.move_child(shelf, index)
	elif shelf.get_index() != 1:
		host.move_child(shelf, 1)
	shelf.alignment = BoxContainer.ALIGNMENT_BEGIN if compact else BoxContainer.ALIGNMENT_END


func _place_help() -> void:
	var header: Container = shelf
	if help_button.text != "Iris":
		if not card.visible:
			if game.heroes._hero_gallery != null:
				header = game.heroes._hero_gallery.help_row
			elif game.settlement.is_open():
				header = game.settlement.help_row
			elif game.shell.sheet.visible:
				header = game.shell.help_host()
		if header == shelf and _placement != "full":
			header = _top_help
	if help_button.get_parent() != header:
		help_button.reparent(header, false)
	_top_help.visible = header == _top_help
	shelf.visible = card.visible or header == shelf


func release_gallery(gallery: Control) -> void:
	if gallery.is_ancestor_of(shelf):
		shelf.reparent(normal_host, false)
		normal_host.move_child(shelf, game.shell._status.get_index())
		_placement = ""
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
	if not step.is_empty():
		var spec: Array = _steps()[int(state["step"])]
		var lesson := Route.lesson(game, spec, state)
		if _in_city() and lesson[1] == Text.SEE_WORK:
			# La durée se lit sur la fiche. Le compte à rebours ne redessine pas la bulle.
			lesson[0] = game.world.construction_name(Route.active_construction(game.world))
		return ["step", step, lesson[0], lesson[1], state.get("notice", "")]
	var notice: String = state.get("notice", "")
	if notice == Text.DONE and current_topic == "battle" and battle.has("report"):
		return ["idle"]
	if not notice.is_empty() and not notice.begins_with(Text.DELIVERED.get_slice("%s", 0)):
		return ["notice", notice]
	return ["idle"]


func _draw_card(display: Array, appearing: bool) -> void:
	Ui.Motion.cancel(card, &"_iris_bubble")
	card.modulate.a = 1.0
	for child in card.get_children():
		card.remove_child(child)
		child.queue_free()
	var compact := _placement != "full"
	_welcome_skip.visible = compact and display[0] == "welcome"
	card.add_theme_stylebox_override("panel", Ui.box(Color.TRANSPARENT) if compact else Ui.parchment(24, 12))
	card.custom_minimum_size = BUBBLE_SIZE if compact else Vector2.ZERO
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if compact else Control.SIZE_EXPAND_FILL
	card.visible = display[0] != "idle" and _placement != "city_sheet"
	if not card.visible:
		return
	if compact:
		_draw_bubble(display, appearing)
		return
	var body := Ui.stack(4)
	card.add_child(body)
	if display[0] == "welcome":
		_card_header(body, Text.WELCOME, 26, _dismiss_card, "FermerIris", "Réduire le guide d’Iris")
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
		if display[0] == "step" and (not state.get("opening", false) or display[1] != "caravan"):
			var count := Text.STEPS.size() - 1 if state.get("opening", false) else Text.LEGACY_STEPS.size()
			heading += " · %d/%d" % [int(state["step"]) + 1, count]
		_card_header(body, heading, 16, _dismiss_card, "FermerIris", "Réduire le guide d’Iris")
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


func _draw_bubble(display: Array, appearing: bool) -> void:
	var context := ""
	var caption := ""
	var activate := Callable()
	var close := _dismiss_card
	var close_name := "FermerIris"
	match display[0]:
		"welcome":
			context = Text.WELCOME
			caption = Text.NAME_CITY
			activate = _open_welcome
		"step":
			context = Text.CITY_CONTEXT.get(display[1], display[2])
			if display[3] == Text.SEE_WORK:
				context = display[2]
			elif display[1] == "assign" and display[3] == "Voir la population":
				var site := Route.assignment_site(game.world, state)
				if Route.assignment_order(game.world, site)[0] == "release_worker":
					context = Text.RELEASE_POST_SHORT
			elif display[1] == "recruit" and display[3] == "Voir la population":
				context = Text.STAFF_GROVE_SHORT
			caption = display[3]
			activate = guide_to_action if not caption.is_empty() else Callable()
		"battle_review":
			context = Text.BATTLE_FINISHED if display[1] else Text.BATTLE_IN_PROGRESS
			caption = Text.SEE_RESULT if display[1] else Text.REVIEW
			activate = game.expedition.visit_lanterns
		"notice":
			context = display[1]
			close = _dismiss_notice
		"visit":
			context = Text.VISIT
			caption = Text.READ_HELP
			activate = open_help.bind(display[1])
			close = _dismiss_visit
			close_name = "FermerPremiereVisite"

	var paint := Control.new()
	paint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(paint)
	var surface := Ui.panel(Ui.dock_surface(8, 0, 0))
	surface.name = "ArdoiseIris"
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paint.add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var row := Ui.row(0)
	surface.add_child(row)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var copy: Control
	if activate.is_valid():
		var action := Button.new()
		action.text = caption
		action.name = "ActionIris"
		action.accessibility_name = "Iris · " + caption
		action.accessibility_description = context
		action.alignment = HORIZONTAL_ALIGNMENT_LEFT
		action.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		action.add_theme_font_size_override("font_size", 14)
		var normal := Ui.box(Color.TRANSPARENT, Color.TRANSPARENT, 8, 12)
		normal.content_margin_top = 18
		Ui.button_surfaces(action, normal, Ui.box(Ui.DOCK_SELECTED, Color.TRANSPARENT, 8, 12))
		for style_id in ["hover", "pressed", "hover_pressed"]:
			action.get_theme_stylebox(style_id).content_margin_top = 18
		action.pressed.connect(activate)
		row.add_child(action)
		copy = action
	else:
		copy = Control.new()
		copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(copy)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var eyebrow := Ui.label("Iris · " + context, 13, Ui.MUTED)
	eyebrow.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	copy.add_child(eyebrow)
	eyebrow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	eyebrow.offset_left = 12
	eyebrow.offset_right = -4
	eyebrow.offset_top = 4 if activate.is_valid() else 0
	eyebrow.offset_bottom = -24 if activate.is_valid() else 0
	eyebrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var dismiss := Button.new()
	dismiss.text = "×"
	dismiss.name = close_name
	dismiss.accessibility_name = "Fermer le guide d’Iris"
	dismiss.custom_minimum_size = Vector2(49, 49)
	Ui.button_surfaces(dismiss, Ui.box(Color.TRANSPARENT), Ui.box(Ui.DOCK_SELECTED, Color.TRANSPARENT, 8))
	dismiss.pressed.connect(close)
	row.add_child(dismiss)

	var moving := Ui.Motion.has_movement()
	var offset := 6.0 if moving and appearing else 0.0
	var duration := (0.16 if appearing else 0.12) if moving else Ui.Motion.FADE_REDUCED
	var sample := func(progress: float) -> void:
		surface.position.y = lerpf(offset, 0.0, progress)
		card.modulate.a = progress
	sample.call(0.0)
	Ui.Motion.Transition.run(card, &"_iris_bubble", duration, sample, Callable(),
		Tween.TRANS_CUBIC if moving else Tween.TRANS_LINEAR)


func _open_welcome() -> void:
	_welcome_form = true
	_update_card()
	input.grab_focus()


func _draw_visit(body: VBoxContainer, topic: String) -> void:
	_card_header(body, Text.VISIT, 16, _dismiss_visit, "FermerPremiereVisite", "Fermer Première visite")
	body.add_child(Ui.label(Text.page(topic).get_slice(". ", 0).trim_suffix(".") + ".", 13, Ui.INK, false, true))
	_button(body, Text.READ_HELP, open_help.bind(topic))


func _card_header(body: VBoxContainer, caption: String, font_size: int, close: Callable,
		button_name: String, accessibility_caption: String) -> void:
	var row := Ui.row(4)
	body.add_child(row)
	var title := Ui.label(caption, font_size, Ui.INK, true, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(title)
	var dismiss := Ui.button("✕")
	dismiss.name = button_name
	dismiss.custom_minimum_size = Vector2(44, 44)
	dismiss.accessibility_name = accessibility_caption
	dismiss.pressed.connect(close)
	row.add_child(dismiss)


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


func resume_action_label() -> String:
	var battle := Strategy.battle(game.world)
	if _awaits_battle_result(battle.get("site", "")):
		return Text.SEE_RESULT if battle.has("report") else Text.REVIEW
	var step := step_id()
	if step.is_empty():
		return ""
	var lesson := Route.lesson(game, _steps()[int(state["step"])], state)
	match step:
		"upgrade":
			return "Améliorer la futaie"
		"build_futaie":
			return lesson[1]
		"build_serre":
			return "Construire la serre lunaire"
		"assign":
			if lesson[1] in [Text.SEE_WORK, Text.SEE_FREE_PLOT]:
				return lesson[1]
			var site := Route.assignment_site(game.world, state)
			var command := "Libérer un poste" if Route.assignment_order(game.world, site)[0] == "release_worker" \
				else "Affecter un habitant"
			return command + " à la futaie" if site == "futaie" else command + " · " + Route.site_name(game.world, site)
		"claim":
			return Route.claim_action_label(game)
		"deposit":
			return "Affecter un habitant au gisement" if lesson[1] == "Voir le gisement" else lesson[1]
		"research":
			return "Lancer la recherche Sylviculture"
		"recruit":
			return "Affecter un habitant à la futaie" if lesson[1] == "Voir la population" else "Former les gardes"
		"battle":
			match lesson[1]:
				"Voir les unités": return "Former les gardes"
				"Voir Maëlys": return "Choisir Maëlys comme chef" if Strategy.hero_status(game.world, Route.HERO)["trained"] else "Former Maëlys"
				"Aller aux Lanternes": return "Engager le combat des Lanternes"
				_: return "Suivre la préparation du combat"
		"caravan":
			return "Envoyer une caravane"
	return ""


func resume_action() -> void:
	if _awaits_battle_result(Strategy.battle(game.world).get("site", "")):
		game.expedition.visit_lanterns()
	else:
		guide_to_action()


func guide_to_action() -> void:
	var step := step_id()
	var action: String = Route.lesson(game, _steps()[int(state["step"])], state)[1] if not step.is_empty() else ""
	var dismissed_notice := state.erase("notice")
	if state.erase("minimized_step") or dismissed_notice:
		_persist()
	Route.visit(game, step, state.get("deposit_target", ""), action, state)
	_update_card()
	_reveal_action()


func _reveal_action() -> void:
	var tree := game.get_tree()
	# La fiche ajuste d’abord sa hauteur et restaure son défilement.
	await tree.process_frame
	await tree.process_frame
	if not is_instance_valid(game) or not game.is_inside_tree():
		return
	if step_id() == "deposit" and game.shell.sheet.visible:
		var caption: Control = game.shell.sheet.surface.find_child("SuiviDuRattachement", true, false)
		if caption != null and game.shell.scroll.is_ancestor_of(caption):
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
	var assignment: Array = []
	if step == "assign":
		var site := Route.assignment_site(game.world, state)
		assignment = ["upgrade", site] if last_display[3] == Text.SEE_FREE_PLOT else Route.assignment_order(game.world, site)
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
			"build_futaie":
				if game.view == "cité" and game._resource_open.is_empty() and Route.matches(step, order, "") \
						and order[1] == game.city.selected_site:
					return button
				continue
			"assign":
				if order == assignment:
					return button
				continue
			"recruit":
				if last_display[3] == "Voir la population":
					if order == ["assign_worker", "futaie"]:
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
	_welcome_form = false
	state = {"phase": "done", "skipped": true, "visits": state.get("visits", {})}
	_persist()
	refresh()


func restart() -> void:
	clear_pending()
	_caravan_delivery.clear()
	close_book()
	state = {"phase": "guided", "step": 0, "visits": state.get("visits", {}),
		"opening": game.world.building_level("serre") == 0 or game.world.building_level("futaie") == 0}
	_visit_topic = ""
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
		fit_safe_area()
		book.closed.connect(close_book)
		book.restart_requested.connect(restart)
		book.skip_requested.connect(skip)
		book.feedback_requested.connect(func() -> void: game.feedback.present(_feedback_draft))
	book.help(id)
	if state.has("visits") and not state["visits"].get(id, false):
		state["visits"][id] = true
		_persist()
	if id == _visit_topic:
		_dismiss_visit()


func fit_safe_area() -> void:
	if is_instance_valid(book):
		book.add_theme_stylebox_override("panel", Ui.parchment(24, 21, game.safe_insets))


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
