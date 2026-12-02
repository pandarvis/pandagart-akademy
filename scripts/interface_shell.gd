extends "res://scripts/screens/screen.gd"

const StrategyBackdrop = preload("res://scripts/strategy_backdrop.gd")
const Strategy = preload("res://scripts/strategy.gd")
const TechCatalog = preload("res://scripts/tech_catalog.gd")
const TABS := {"cité": "Cité", "territoires": "Territoires", "marché": "Marché", "expéditions": "Expéditions", "chronique": "Chronique"}
const Format = preload("res://scripts/ui_format.gd")


var frame: MarginContainer
var _stage: Control
var _stage_view := ""
var sheet: Ui.Motion.DetailSheet
var sheet_title: Label
var sheet_close: Button
var _sheet_feedback: Label
var sheet_context := ""
var sheet_ceiling := 0.0
var _sheet_scroll_restore := -1
var _nav_cursor: Panel
var _nav_cursor_target := Rect2()
var _nav_slide: Tween
var _activity: PanelContainer
var _activity_icon: TextureRect
var _activity_title: Label
var _activity_time: Label
var _activity_progress: ProgressBar
var _activity_open: Button
var reset_map_button: Button
var _status: Label
var _order_status: Label
var scroll: ScrollContainer
var options: VBoxContainer
var _summary: PanelContainer
var _summary_text: Label
var _tab_buttons: Dictionary = {}
var _stock_buttons: Dictionary = {}
var _stock_labels: Dictionary = {}
var _stock_flows: Dictionary = {}
var _stock_autonomy: Dictionary = {}
var _essence_row: HBoxContainer
var _secondary_counters: HBoxContainer
var _chronicle_badge: TextureRect
var _chronicle_seen: Array
var _chronicle_world_id := 0


func mount() -> void:
	var background := ColorRect.new()
	background.color = Ui.BG
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	context.add_child(background)

	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	context.add_child(_stage)
	_add_scrim()

	frame = MarginContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "top", "right", "bottom"]:
		frame.add_theme_constant_override("margin_" + side, 10)
	context.add_child(frame)
	var shell := Ui.stack(7)
	shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(shell)

	_build_resource_bar(shell)
	context.map.mount_header(shell)

	_status = Ui.label("Ville de démonstration" if context.demo_city else "", 12, Ui.MUTED if context.demo_city else Ui.ALERT, false, true)
	_status.name = "EtatVallee"
	shell.add_child(_status)
	_order_status = Ui.label("", 12, Ui.ALERT, false, true)
	_order_status.hide()
	shell.add_child(_order_status)

	context.caravan.mount_notice(shell)
	context.campaigns.mount_notices(shell)
	context.city.mount_next_step(shell)

	_summary = Ui.panel(Ui.parchment(24, 12))
	_summary.visible = false
	shell.add_child(_summary)
	var summary_row := Ui.row(7)
	_summary.add_child(summary_row)
	summary_row.add_child(Ui.icon("clock", 17, Ui.INK))
	_summary_text = Ui.label("La vallée a évolué", 14, Ui.INK, false, true)
	_summary_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	summary_row.add_child(_summary_text)
	var summary_button := Ui.button("Voir le bilan")
	summary_button.custom_minimum_size.y = 49
	summary_row.add_child(summary_button)
	summary_button.pressed.connect(context.navigate.bind("chronique"))

	var clear_space := Control.new()
	clear_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clear_space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(clear_space)

	reset_map_button = Ui.button("Recentrer", false, "focus")
	reset_map_button.custom_minimum_size.y = 49
	reset_map_button.add_theme_font_size_override("font_size", 13)
	reset_map_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	reset_map_button.hide()
	reset_map_button.pressed.connect(func() -> void:
		if is_instance_valid(context.city.stage):
			context.city.stage.reset_camera()
		elif is_instance_valid(context.map.atlas):
			if context.map.atlas.is_camera_offset():
				context.map.atlas.reset_camera()
			else:
				context.map.atlas.show_overview())
	shell.add_child(reset_map_button)

	_build_activity(shell)

	sheet = Ui.Motion.DetailSheet.new()
	sheet.mount(context, Ui.parchment(14, 12))
	shell.add_child(sheet)
	var sheet_content := Ui.stack(2)
	sheet.surface.add_child(sheet_content)
	var sheet_bar := Ui.row(8)
	sheet_content.add_child(sheet_bar)
	sheet_title = Ui.ribbon_title(27, Ui.INK)
	sheet_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sheet_bar.add_child(sheet_title)
	sheet_close = Ui.button("Fermer")
	sheet_close.custom_minimum_size.y = 49
	sheet_close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sheet_close.add_theme_font_size_override("font_size", 13)
	sheet_bar.add_child(sheet_close)
	sheet_close.pressed.connect(context.dismiss_details)
	# Le registre ardoise maintient le contraste des cartes et des tableaux existants.
	var register := Ui.panel(Ui.box(Ui.SHEET, Color.TRANSPARENT, 8, 10, 6))
	sheet_content.add_child(register)
	var register_content := Ui.stack(4)
	register.add_child(register_content)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	register_content.add_child(scroll)
	context.caravan.mount_footer(register_content)
	_sheet_feedback = Ui.label("", 14, Ui.ALERT)
	_sheet_feedback.hide()
	register_content.add_child(_sheet_feedback)
	frame.minimum_size_changed.connect(queue_sheet_fit)

	var nav_rail := Ui.panel(Ui.dock_surface(20, 5, 4))
	nav_rail.name = "NavigationRail"
	shell.add_child(nav_rail)
	var nav_layers := Control.new()
	nav_layers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav_layers.custom_minimum_size.y = 68
	nav_rail.add_child(nav_layers)

	_nav_cursor = Panel.new()
	_nav_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nav_cursor.add_theme_stylebox_override("panel", Ui.box(Ui.DOCK_SELECTED, Color.TRANSPARENT, 15))
	_nav_cursor.hide()
	nav_layers.add_child(_nav_cursor)

	var nav := Ui.row(2)
	nav.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav_layers.add_child(nav)
	nav.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	nav.resized.connect(func() -> void: _sync_nav_cursor.call_deferred())
	for id in TABS:
		var button := Ui.navigation_button(TABS[id], id)
		button.name = id
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nav.add_child(button)
		button.pressed.connect(context.navigate.bind(id))
		_tab_buttons[id] = button
		if id == "chronique":
			_chronicle_badge = Ui.texture_icon(Ui.NOTIFICATION, 23)
			_chronicle_badge.name = "NouvelleChronique"
			button.add_child(_chronicle_badge)
			_chronicle_badge.offset_left = 4
			_chronicle_badge.offset_right = 27
			_chronicle_badge.offset_top = 3
			_chronicle_badge.offset_bottom = 26
			_chronicle_badge.hide()
	context.settlement.mount()


func _build_resource_bar(parent: Container) -> void:
	var bar := Ui.panel(Ui.dock_surface(17, 5, 2))
	bar.name = "ResourceBar"
	parent.add_child(bar)
	var rows := Ui.stack(2)
	bar.add_child(rows)
	var counters := Ui.row(2)
	rows.add_child(counters)
	for id in ["bois", "herbes", "cristaux", "pierre"]:
		_add_resource_counter(counters, id)
	_secondary_counters = Ui.row(2)
	rows.add_child(_secondary_counters)
	for id in ["ecus", "fer", "vivres", "population"]:
		_add_resource_counter(_secondary_counters, id)
	_essence_row = Ui.row(4)
	_essence_row.hide()
	rows.add_child(_essence_row)
	for id in TechCatalog.ESSENCES:
		_add_resource_counter(_essence_row, id)


func _add_resource_counter(parent: HBoxContainer, id: String) -> void:
	var resource := Ui.button("Population" if id == "population" else game_world.resource_name(id))
	resource.clip_text = true
	resource.clip_contents = true
	resource.custom_minimum_size = Vector2(135 if id == "population" else 48, 60)
	resource.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if id == "population":
		resource.size_flags_stretch_ratio = 2.0
	resource.add_theme_font_size_override("font_size", 12)
	for state in Ui.BUTTON_TEXT_STATES:
		resource.add_theme_color_override(state, Color.TRANSPARENT)
	parent.add_child(resource)
	resource.pressed.connect(context._select_resource.bind(id))
	var face := Ui.stack(0)
	face.alignment = BoxContainer.ALIGNMENT_CENTER
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resource.add_child(face)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var emblem := Ui.texture_icon(Ui.RESOURCE_EMBLEMS[id], 20)
	emblem.name = "ResourceEmblem"
	face.add_child(emblem)
	var stock := Ui.label("", 12 if id == "population" else 13, Ui.TEXT, false, id == "population")
	stock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	face.add_child(stock)
	_stock_labels[id] = stock
	_stock_buttons[id] = resource
	if id != "population":
		var flow := Ui.label("", 12, Ui.MOSS)
		flow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		face.add_child(flow)
		_stock_flows[id] = flow
		var autonomy := Ui.label("", 11, Ui.ALERT, false, true)
		autonomy.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		autonomy.hide()
		face.add_child(autonomy)
		_stock_autonomy[id] = autonomy


func _add_scrim() -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.22, 0.73, 1.0])
	gradient.colors = PackedColorArray([Color("#12232b82"), Color("#12232b00"), Color("#12232b00"), Color("#12232bb3")])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_to = Vector2(0.0, 1.0)
	var scrim := TextureRect.new()
	scrim.texture = texture
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	context.add_child(scrim)


func _build_activity(parent: Container) -> void:
	_activity = Ui.panel(Ui.box(Ui.HUD, Ui.EDGE, 12, 10, 6))
	parent.add_child(_activity)
	var line := Ui.row(9)
	_activity.add_child(line)
	_activity_icon = Ui.icon("clock", 22, Ui.GOLD)
	line.add_child(_activity_icon)
	var status := Ui.stack(4)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(status)
	var title := Ui.row(5)
	status.add_child(title)
	_activity_title = Ui.label("", 14, Ui.TEXT)
	_activity_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_activity_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_child(_activity_title)
	_activity_time = Ui.label("", 13, Ui.GOLD)
	title.add_child(_activity_time)
	_activity_progress = Ui.progress_bar()
	status.add_child(_activity_progress)
	_activity_open = Ui.button("Suivre")
	_activity_open.custom_minimum_size.y = 49
	_activity_open.add_theme_font_size_override("font_size", 13)
	_activity_open.pressed.connect(_open_next_activity)
	line.add_child(_activity_open)


func detail_key() -> String:
	if not context._resource_open.is_empty():
		return context._resource_open
	if not context.campaigns.order_action.is_empty():
		return "armée/" + context.campaigns.order_action + "/" + context.campaigns.order_target
	if context.campaigns.opened:
		return "campagnes/" + context.campaigns.selected_campaign + ("/bataille" if context.campaigns.siege_battle_open else "")
	match context.view:
		"cité": return context.city.selected_site + "/" + context.city.academy_mode
		"territoires": return "caravane" if context.caravan.opened else ("vallée" if context.valley_screen.opened else context.map.selected_cell)
		"marché": return context.view + "/" + context.market.market_city
		"expéditions": return context.view + "/" + context.expedition.selected_expedition
	return context.view


func queue_sheet_fit(previous_scroll := -1) -> void:
	if not sheet.visible or not context.is_inside_tree():
		return
	if previous_scroll >= 0:
		_sheet_scroll_restore = previous_scroll
	# The wrapped labels report their real height once the scroll container has laid them out.
	var frame = context.get_tree().process_frame
	if not frame.is_connected(_fit_sheet):
		frame.connect(_fit_sheet, CONNECT_ONE_SHOT)


func _fit_sheet() -> void:
	var previous_scroll := _sheet_scroll_restore
	_sheet_scroll_restore = -1
	if not is_instance_valid(context) or not sheet.visible:
		return
	var chrome := frame.get_combined_minimum_size().y - scroll.get_combined_minimum_size().y
	var available := maxf(0.0, floorf(context.size.y - chrome))
	scroll.custom_minimum_size.y = minf(minf(available, sheet_ceiling), options.get_combined_minimum_size().y + 6.0)
	if previous_scroll >= 0:
		scroll.set_deferred("scroll_vertical", previous_scroll)


func update_stage() -> void:
	if _stage_view == context.view and is_instance_valid(context.city.stage):
		context.city.sync_stage()
		return
	if _stage_view == context.view and is_instance_valid(context.map.atlas):
		return
	context.city.remember_camera()
	context.map.remember_camera()
	for layer in _stage.get_children():
		_stage.remove_child(layer)
		layer.queue_free()
	_stage_view = context.view
	context.city.stage = null
	context.map.atlas = null
	if context.view == "cité":
		context.city.mount_stage(_stage)
		return
	if context.view == "territoires":
		context.map.mount_stage(_stage)
		return

	var map := StrategyBackdrop.new()
	map.expeditions = context.view == "expéditions"
	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(map)
	if context.campaigns.opened:
		return
	if context.view == "chronique":
		var paper := ColorRect.new()
		paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		paper.color = Color("#13263270")
		paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stage.add_child(paper)
		return

	_add_marker(map, "pandagart", context.capital_name(), false, Callable())
	if context.view == "expéditions":
		_add_marker(map, "foret", "Les Lanternes", context.expedition.selected_expedition == "foret", context.expedition.select_expedition.bind("foret"))
		_add_marker(map, "tour", "Tour du Voile", context.expedition.selected_expedition == "tour", context.expedition.select_expedition.bind("tour"))
	map.update_layout()


func _add_marker(map: Control, id: String, caption: String, active: bool, action: Callable) -> void:
	var marker := Ui.button(caption, active)
	marker.custom_minimum_size.y = 45
	marker.add_theme_font_size_override("font_size", 14)
	map.add_child(marker)
	marker.size = marker.get_combined_minimum_size()
	map.markers[id] = marker
	if action.is_valid():
		marker.pressed.connect(action)
	else:
		marker.focus_mode = Control.FOCUS_NONE
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE


func heading(title: String, text: String) -> void:
	sheet_title.text = title
	var headline := Ui.stack(1)
	if not text.is_empty():
		headline.add_child(Ui.label(text, 15, Ui.MUTED, false, true))
	if not context._feedback.is_empty() and not _uses_sheet_feedback():
		var feedback := Ui.label(context._feedback, 14, Ui.ALERT if context._order_failed else Ui.MOSS, false, true)
		if context._order_failed:
			Ui.single_line(feedback)
		headline.add_child(feedback)
	if headline.get_child_count() > 0:
		options.add_child(headline)
	else:
		headline.free()


func _uses_sheet_feedback() -> bool:
	return context._resource_open == "population" or (context._resource_open.is_empty()
		and (context.campaigns.opened or not context.campaigns.order_action.is_empty()))


func entry(title: String, note: String, symbol: String, parent: VBoxContainer = null) -> VBoxContainer:
	var entry := Ui.stack(5)
	(parent if parent != null else options).add_child(entry)
	var row := Ui.row(9)
	entry.add_child(row)
	var plaque := Ui.panel(Ui.box(Ui.PANEL, Ui.LINE, 8, 7, 7))
	plaque.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	plaque.add_child(Ui.icon(symbol, 20))
	row.add_child(plaque)
	var words := Ui.stack(0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	words.add_child(Ui.label(title, 27, Ui.TEXT, true, true))
	words.add_child(Ui.label(note, 13, Ui.MUTED, false, true))
	return entry


func priced_action(parent: VBoxContainer, title: String, price: Dictionary, duration: int, order: Array, blocker: Callable, feedback: String) -> void:
	var button := action_button(parent, title, context.submit_order.bind(order, feedback), true)
	button.set_meta("guide_order", order)
	button.custom_minimum_size.y = 51
	var command: String = order.front() if not order.is_empty() else ""
	if command == "territoire" and order.size() > 1:
		command = order[1]
	match command:
		"build", "upgrade": Ui.seal(button, "action")
		"start_battle": Ui.seal(button, "danger")
	gate_priced_button(parent, button, price, blocker, duration)


func gate_priced_button(parent: VBoxContainer, button: Button, price: Dictionary, blocker: Callable, duration := 0) -> void:
	var totals := {}
	if not price.is_empty() or duration > 0:
		var quote := HFlowContainer.new()
		quote.add_theme_constant_override("h_separation", 12)
		quote.add_theme_constant_override("v_separation", 3)
		parent.add_child(quote)
		parent.move_child(quote, button.get_index())
		for id: String in price:
			if float(price[id]) <= 0.0:
				continue
			var amount := Ui.label(Format.resource_amount(id, price[id]), 14)
			quote.add_child(amount)
			totals[id] = amount
		if duration > 0:
			var clock := Ui.row(4)
			quote.add_child(clock)
			clock.add_child(Ui.icon("clock", 15, Ui.MUTED))
			clock.add_child(Ui.label(Format.duration(duration), 14, Ui.MUTED))
		if options != null and (parent == options or options.is_ancestor_of(parent)):
			quote.minimum_size_changed.connect(queue_sheet_fit)
	var warning := Ui.label("", 14, Ui.ALERT, false, true)
	var shortage := Ui.label("", 14, Ui.ALERT, false, true)
	parent.add_child(warning)
	parent.add_child(shortage)
	var update := func() -> void:
		var missing := Format.missing_cost(price, game_world.resources)
		for id in totals:
			totals[id].add_theme_color_override("font_color", Ui.ALERT if missing.has(id) else Ui.TEXT)
		var reason: String = blocker.call() if blocker.is_valid() else ""
		button.disabled = not reason.is_empty() or not missing.is_empty()
		warning.text = reason
		warning.visible = not reason.is_empty() and (missing.is_empty() or reason != "Ressources insuffisantes.")
		shortage.text = "Il manque " + Format.cost(missing)
		shortage.visible = not missing.is_empty()
	update.call()
	context.live_updates.append(update)


func add_job(category: String, title: String) -> void:
	if not game_world.jobs.has(category):
		return
	var job: Dictionary = game_world.jobs[category]
	var panel := Ui.panel(Ui.box(Ui.PANEL, Ui.LINE, 8, 10, 8))
	options.add_child(panel)
	var stack := Ui.stack(4)
	panel.add_child(stack)
	var row := Ui.row(7)
	stack.add_child(row)
	row.add_child(Ui.icon("clock", 17))
	var task := title
	if category == "construction":
		task = game_world.construction_name(job["id"]) + " en chantier"
	var caption := Ui.label(task, 14, Ui.TEXT, false, true)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	var remaining := Ui.label("", 13, Ui.GOLD)
	row.add_child(remaining)
	var bar := Ui.progress_bar()
	stack.add_child(bar)
	bar.max_value = maxf(1.0, float(job["end"]) - float(job["start"]))
	context.live_updates.append(func() -> void:
		var left := maxi(0, int(job["end"]) - game_world.now)
		remaining.text = Format.duration(left)
		bar.value = bar.max_value - left)


func sync_navigation() -> void:
	if context.view == "chronique" and context._resource_open.is_empty() and not context.absence.is_empty():
		_style_absence_report()
	var animate_tabs := _nav_cursor.visible and Ui.Motion.has_movement()
	for id in _tab_buttons:
		var button: Ui.Motion.NavigationButton = _tab_buttons[id]
		button.set_current(id == context.view, animate_tabs)
	var idle_counter := Ui.box(Color.TRANSPARENT, Color.TRANSPARENT, 13, 4, 0)
	var selected_counter := Ui.box(Ui.DOCK_SELECTED, Color.TRANSPARENT, 13, 4, 0)
	for id in _stock_buttons:
		var counter: Button = _stock_buttons[id]
		var selected_counter_now: bool = id == context._resource_open
		Ui.button_surfaces(counter, selected_counter if selected_counter_now else idle_counter, selected_counter)
	_sync_nav_cursor.call_deferred()
	context.map.sync_header()
	var has_hex := is_instance_valid(context.map.atlas)
	reset_map_button.visible = not sheet.visible and ((is_instance_valid(context.city.stage) and context.city.stage.is_camera_offset()) or has_hex)
	reset_map_button.text = "Vue d’ensemble" if has_hex and not context.map.atlas.is_camera_offset() else "Recentrer"
	_summary.visible = not context.absence.is_empty() and not context._recap_read and context.view == "cité" and not sheet.visible
	if _summary.visible:
		var events: int = context.absence["finished"].size() + context.absence["rivals"].size()
		_summary_text.text = "Après %s d’absence" % Format.duration(context.absence["seconds"])
		if events > 0:
			_summary_text.text += " · %s événement%s" % [events, "s" if events > 1 else ""]


func _style_absence_report() -> void:
	# La Chronique reconstruit son bilan à chaque ouverture et en conserve le contenu.
	for child in options.get_children():
		if not child is PanelContainer or child.get_child_count() == 0:
			continue
		var receipt := child.get_child(0)
		var heading := receipt.get_child(0) as Label if receipt.get_child_count() > 0 else null
		if heading == null or not heading.text in ["Depuis votre dernière visite", "Pendant votre absence"]:
			continue
		child.add_theme_stylebox_override("panel", Ui.parchment(24, 15))
		for line: Label in receipt.find_children("*", "Label", true, false):
			line.add_theme_color_override("font_color", Ui.INK)
		break


func _sync_nav_cursor() -> void:
	if not is_instance_valid(context):
		return
	var button: Button = _tab_buttons.get(context.view)
	if button == null or not button.get_rect().has_area():
		return
	var rect := button.get_rect().grow(-1.0)
	if rect.is_equal_approx(_nav_cursor_target):
		return
	_nav_cursor_target = rect
	if _nav_slide != null:
		_nav_slide.kill()
	if not _nav_cursor.visible or not Ui.Motion.has_movement():
		_nav_cursor.position = rect.position
		_nav_cursor.size = rect.size
		_nav_cursor.show()
		return
	_nav_slide = context.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_nav_slide.tween_property(_nav_cursor, "position", rect.position, 0.25)
	_nav_slide.tween_property(_nav_cursor, "size", rect.size, 0.25)


func _next_activity() -> Dictionary:
	var jobs: Array[Dictionary] = []
	for category in game_world.jobs:
		var job: Dictionary = game_world.jobs[category].duplicate()
		job["category"] = category
		jobs.append(job)
	for training in game_world.strategy_data["training"]:
		jobs.append({"category": training["kind"], "id": training["id"],
			"start": training["started_at"], "end": training["due_at"]})
	for trip in game_world.strategy_data["shipments"]:
		jobs.append({"category": "caravane", "id": trip["city"], "start": trip["started_at"], "end": trip["due_at"]})
	jobs.append_array(Territory.activity_rows(game_world, Territory.seat_view(context.territory_map(), context.territory_seat())))
	var earliest := {}
	for job in jobs:
		if earliest.is_empty() or int(job["end"]) < int(earliest["end"]):
			earliest = job
	if not earliest.is_empty():
		earliest["count"] = jobs.size()
	elif context.battle.has_battle():
		earliest = {"category": "battle", "id": Strategy.battle(game_world)["site"]}
	return earliest


func _open_next_activity() -> void:
	var job := _next_activity()
	match job.get("category", ""):
		"construction":
			context.city.visit_site(game_world.construction_site(job["id"]))
		"formation":
			context.city.visit_site("academie", "bâtiment")
		"hero", "unit":
			context.city.visit_site("academie", "héros" if job["category"] == "hero" else "unités")
		"caravane":
			context.market.market_city = job["id"]
			context.navigate("marché")
		"expédition", "battle":
			context.expedition.selected_expedition = job["id"]
			context.navigate("expéditions")
		"territoires":
			if context.view != "territoires":
				context.navigate("territoires")
			context.valley_screen.opened = false
			context.map.atlas.focus_cell(job["id"])
			context.map.select_cell(job["id"])
		_:
			context.navigate("chronique")


func _update_activity() -> void:
	var job := _next_activity()
	var completed = game_world.now < context._completion_until
	_activity.visible = not sheet.visible and (not job.is_empty() or completed)
	if not _activity.visible:
		return
	if job.is_empty():
		_activity_title.text = context._latest_completion
		_activity_time.text = ""
		_activity_icon.texture = Ui.image("check")
		_activity_progress.hide()
		_activity_open.text = "Voir"
		return
	var category: String = job["category"]
	if category == "battle":
		var settled := Strategy.battle(game_world).has("report")
		_activity_title.text = World.EXPEDITIONS[job["id"]]["name"]
		_activity_time.text = "Terminée" if settled else "En cours"
		_activity_icon.texture = Ui.image("expéditions")
		_activity_progress.hide()
		_activity_open.text = "Bilan" if settled else "Suivre"
		return
	var titles := {"formation": "Formation d’un mage", "expédition": "Expédition des mages",
		"caravane": "Caravane", "hero": "Formation du héros", "unit": "Recrutement"}
	var symbols := {"construction": "hammer", "formation": "academie", "expédition": "expéditions",
		"caravane": "marché", "hero": "academie", "unit": "cité", "territoires": "territoires"}
	_activity_title.text = game_world.construction_name(job["id"]) if category == "construction" else job.get("title", titles.get(category, ""))
	if int(job["count"]) > 1:
		_activity_title.text += " · +%s" % (int(job["count"]) - 1)
	_activity_time.text = Format.duration(int(job["end"]) - game_world.now)
	_activity_icon.texture = Ui.image(symbols[category])
	_activity_progress.show()
	_activity_progress.max_value = maxi(1, int(job["end"]) - int(job["start"]))
	_activity_progress.value = int(game_world.now) - int(job["start"])
	_activity_open.text = "Suivre"


func refresh_live() -> void:
	_update_chronicle_badge()
	if context._resource_open == "population":
		var ids = context.population._exploited_deposits().keys()
		ids.sort()
		if ids != context.population._population_deposit_ids:
			context.render(true)
			return
	if is_instance_valid(context.map.atlas):
		context.map.atlas.sync(context.territory_map(), context.territory_seat(), context.map.selected_cell)
		context.map.atlas.sync_caravans(context.caravan.routes)
		context.map.atlas.sync_wars(context.campaigns.wars)
	var has_essences := false
	context.resource.update_rates()
	for id in _stock_labels:
		if id == "population":
			var census := Format.population(game_world.population, game_world.housing_capacity())
			_stock_labels[id].text = census
			_stock_buttons[id].accessibility_name = "Population, " + census
			continue
		var amount: float = game_world.resources[id]
		var rate: float = context.resource.net[id]
		if TechCatalog.ESSENCES.has(id):
			_stock_buttons[id].visible = amount > 0.0 or rate != 0.0 or context._resource_open == id
			has_essences = has_essences or _stock_buttons[id].visible
		var stock: String = context.resource.stock_text(id)
		var signed_rate := Format.signed(rate)
		var autonomy := Format.depletion(amount, rate)
		_stock_labels[id].text = stock
		_stock_labels[id].add_theme_color_override("font_color", Ui.ALERT if rate < 0.0 else Ui.TEXT)
		_stock_flows[id].text = "%s/h" % signed_rate
		_stock_flows[id].add_theme_color_override("font_color", Ui.ALERT if rate < 0.0 else (Ui.MOSS if rate > 0.0 else Ui.MUTED))
		_stock_autonomy[id].text = autonomy
		_stock_autonomy[id].visible = not autonomy.is_empty()
		_stock_buttons[id].custom_minimum_size.y = 84 if rate < 0.0 else 60
		_stock_buttons[id].accessibility_name = "%s, %s, %s par heure%s" % [
			_stock_buttons[id].text, stock, signed_rate, ", " + autonomy if not autonomy.is_empty() else ""]
	_essence_row.visible = has_essences
	# Une bataille ouverte a besoin de toute la hauteur de la fiche : la deuxième rangée de compteurs
	# (écus, fer, vivres, population) se range le temps de l'affrontement et revient ensuite.
	var battle_open: bool = sheet.visible and context.view == "expéditions" and context._resource_open.is_empty() \
			and not context.campaigns.opened and context.battle.has_battle()
	if _secondary_counters.visible == battle_open:
		_secondary_counters.visible = not battle_open
		queue_sheet_fit()
	context.city.update_next_step(context.resource.net["vivres"])
	_sheet_feedback.visible = _uses_sheet_feedback() and not context._feedback.is_empty()
	if _sheet_feedback.visible:
		_sheet_feedback.text = context._feedback
		_sheet_feedback.add_theme_color_override("font_color", Ui.ALERT if context._order_failed else Ui.MOSS)
		Ui.single_line(_sheet_feedback)
	update_status()
	for update in context.live_updates:
		update.call()
	context.caravan.update_footer()
	context.caravan.update_time()
	context.campaigns.update_notices()
	_update_activity()


func _update_chronicle_badge() -> void:
	var entries := game_world.chronicle
	var renames: Array = context.chronicle.valley_renames
	var latest := [entries.front() if not entries.is_empty() else {}, renames.front() if not renames.is_empty() else {}]
	var source := game_world.get_instance_id()
	var reading: bool = context.view == "chronique" and context._resource_open.is_empty() and context.goals._page.is_empty()
	if source != _chronicle_world_id or reading:
		_chronicle_world_id = source
		_chronicle_seen = latest
	var absence_unread: bool = not context._recap_read and not context.absence.is_empty()
	_chronicle_badge.visible = not reading and (latest != _chronicle_seen or absence_unread)
	context.goals._sync_badge()


func update_status() -> void:
	_order_status.visible = context._order_failed and not context._feedback.is_empty() and (context._remote_play or session.state != "idle") \
		and (not sheet.visible or (not context._resource_open.is_empty() and context._resource_open != "population"))
	_order_status.text = context._feedback
	if context._remote_play or session.state != "idle":
		var caption := "Hors ligne"
		var color := Ui.ALERT
		match session.state:
			"connected":
				caption = "En ligne"
				color = Ui.MOSS
			"connecting", "retrying":
				caption = "Reconnexion…"
				color = Ui.GOLD
		if not session.last_received_time.is_empty():
			caption += " · " + session.last_received_time
		if not session.message.is_empty() and session.state != "retrying":
			caption += "\n" + session.message
		_status.text = caption
		_status.visible = true
		_status.add_theme_color_override("font_color", color)
	elif not context.demo_city:
		_status.visible = not context._save_ok or context.store.recovered or not session.message.is_empty()
		_status.text = session.message
		if _status.text.is_empty():
			_status.text = "Sauvegarde précédente récupérée" if context.store.recovered else "Sauvegarde locale indisponible"
		_status.add_theme_color_override("font_color", Ui.ALERT)


func territory_clock(title: String, due: int, parent: VBoxContainer = null) -> void:
	var text := Ui.label("", 15, Ui.MOSS, false, true)
	if parent == null:
		parent = options
	parent.add_child(text)
	context.live_updates.append(func() -> void:
		text.text = title + " · " + Format.duration(due - game_world.now))


func countdown(parent: Container, title: String, end: int) -> void:
	var line := Ui.label("", 14, Ui.MOSS, false, true)
	parent.add_child(line)
	context.live_updates.append(func() -> void:
		line.text = "%s · %s" % [title, Format.duration(end - game_world.now)])
