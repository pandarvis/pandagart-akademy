extends "res://scripts/screens/screen.gd"

const PopulationUnits = preload("res://scripts/population_units.gd")
const Format = preload("res://scripts/ui_format.gd")


var _population_deposit_ids: Array = []
var _deposit_return_scroll := -1
var _opened_deposit := ""
var _staffing_focus := ""
var _staffing_had_focus := false
var _staffing_offset := NAN
var _canvas_scale := 1.0
var _show_empty_deposits := false


func refresh() -> void:
	context.shell.heading("Population", "", "", Ui.RESOURCE_EMBLEMS["population"])
	_canvas_scale = context.get_viewport().get_final_transform().get_scale().x
	if OS.has_feature("ios"):
		_canvas_scale /= DisplayServer.screen_get_scale()
	_canvas_scale = clampf(_canvas_scale, 0.1, 1.0)
	var body: VBoxContainer = context.shell.options
	body.add_theme_constant_override("separation", _units(4))
	_add_summary(body)
	body.add_child(Fiche.rule())
	body.add_child(_words("Main-d’œuvre", 17, "section"))
	var rows := Ui.stack(0)
	body.add_child(rows)
	for site: String in World.BUILDINGS.keys() + World.LOTS.keys():
		if game_world.worker_slots(site) > 0:
			_add_worker_row(rows, site)
	var has_workshops := rows.get_child_count() > 0
	if not has_workshops:
		_add_empty_workshops(rows)
	_add_deposits(body, has_workshops)


func _add_summary(body: VBoxContainer) -> void:
	var summary := Ui.stack(_units(4))
	body.add_child(summary)
	var metrics := Ui.row(_units(8))
	summary.add_child(metrics)
	var housing := Ui.stack(0)
	housing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	metrics.add_child(housing)
	var capacity := _words("", 13, "caption", Fiche.SECONDARY)
	capacity.autowrap_mode = TextServer.AUTOWRAP_OFF
	housing.add_child(capacity)
	var inhabitants := _words("", 16, "number")
	housing.add_child(inhabitants)
	var available := _metric(metrics, "Libres", Fiche.GREEN)
	var balance := _metric(metrics, "Solde de repas", Fiche.INK)
	var reserves := _words("", 13, "caption", Fiche.RED)
	summary.add_child(reserves)
	var warning := _words("Sans repas, des habitants partent toutes les 6 h.", 13, "caption", Fiche.RED)
	summary.add_child(warning)
	var wounded := _words("", 15)
	var recovery := _words("Chaque heure, la cité accueille les blessés selon les places libres et les repas disponibles, à raison d’un repas par personne.",
		13, "caption", Fiche.SECONDARY)
	summary.add_child(wounded)
	summary.add_child(recovery)
	context.live_updates.append(func() -> void:
		inhabitants.text = Format.people_pair(game_world.population, game_world.housing_capacity())
		inhabitants.accessibility_name = Format.population(game_world.population, game_world.housing_capacity())
		capacity.text = "Logements"
		var free := game_world.free_workers()
		available.text = Format.grouped(free)
		available.accessibility_name = "%s libre%s" % [Format.residents(free), "" if free == 1 else "s"]
		var net := game_world.food_balance_per_hour()
		balance.text = "%s repas/h" % Format.signed(net)
		var waiting := int(game_world.strategy_data.get("convalescence", {}).get("count", 0))
		wounded.visible = waiting > 0
		recovery.visible = wounded.visible
		wounded.text = "1 blessé en convalescence" if waiting == 1 else "%s blessés en convalescence" % Format.grouped(waiting)
		balance.add_theme_color_override("font_color", Fiche.RED if net < 0 else (Fiche.GREEN if net > 0 else Fiche.INK))
		reserves.visible = net < 0
		warning.visible = net < 0 and game_world.population > World.MIN_POPULATION
		if net < 0:
			var hours := game_world.food_reserve_hours()
			var time := "< 0,1" if hours > 0.0 and hours < 0.1 else ("%.1f" % hours).replace(".", ",")
			reserves.text = "Réserves : %s h" % time)


func _metric(metrics: HBoxContainer, caption: String, color: Color) -> Label:
	var column := Ui.stack(0)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	metrics.add_child(column)
	var label := _words(caption, 13, "caption", Fiche.SECONDARY)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	column.add_child(label)
	var value := _words("", 16, "number", color)
	column.add_child(value)
	return value


func _add_empty_workshops(body: VBoxContainer) -> void:
	body.add_child(_words("Aucun poste de production ouvert", 15))
	var construction: Dictionary = game_world.jobs.get("construction", {})
	var site := game_world.construction_site(construction.get("id", ""))
	if not site.is_empty():
		_destination(body, "Voir le chantier", context.city.visit_site.bind(site))
		return
	for building: String in World.FIRST_BUILDINGS:
		if game_world.building_level(building) == 0 and game_world.can_afford(game_world.upgrade_cost(building), building):
			_destination(body, "Voir la parcelle libre", context.city.visit_site.bind(building))
			return
	for lot: String in World.LOTS:
		for building in game_world.available_buildings(lot):
			if World.LOT_BUILDINGS[building].has("resource"):
				_destination(body, "Voir la parcelle libre", context.city.visit_site.bind(lot))
				return
	for building: String in World.FIRST_BUILDINGS:
		if game_world.building_level(building) == 0:
			_destination(body, "Voir la parcelle libre", context.city.visit_site.bind(building))
			return


func _add_deposits(body: VBoxContainer, has_workshops: bool) -> void:
	var deposits := _exploited_deposits()
	_population_deposit_ids = deposits.keys()
	_population_deposit_ids.sort()
	if deposits.is_empty() and not has_workshops:
		return
	body.add_child(Fiche.rule())
	if deposits.is_empty():
		var details := Ui.stack(_units(4))
		details.add_child(_words("Gisements", 17, "section"))
		details.add_child(_words("Aucun gisement exploité.", 15))
		_destination(details, "Voir les gisements sur la carte", open_deposit.bind(""))
		var toggle := _destination(body, "", Callable())
		toggle.name = "Gisements"
		var display := func() -> void:
			details.visible = _show_empty_deposits
			toggle.text = "Replier les gisements" if details.visible else "Afficher les gisements"
			toggle.accessibility_name = toggle.text
			_size_destination(toggle)
		toggle.pressed.connect(func() -> void:
			_show_empty_deposits = not _show_empty_deposits
			display.call())
		body.add_child(details)
		display.call()
		return
	body.add_child(_words("Gisements", 17, "section"))
	for id in _population_deposit_ids:
		context.deposit.refresh(id, deposits[id], true)


func _destination(body: VBoxContainer, title: String, press: Callable) -> Button:
	var button := Fiche.button(title)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.add_theme_font_size_override("font_size", _units(14))
	var normal := Ui.box(Fiche.CLEAR, Fiche.RULE, _units(6), _units(12), 0)
	_inset_button(normal, false)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", normal)
	_size_destination(button)
	if press.is_valid():
		button.pressed.connect(press)
	body.add_child(button)
	return button


func _size_destination(button: Button) -> void:
	var width := Fiche.face("action").get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _units(14)).x
	button.custom_minimum_size = Vector2(ceilf(width) + 2 * _units(12), _units(44))


func _inset_button(style: StyleBoxFlat, square: bool) -> void:
	var inset := (_units(44) - _units(36)) / 2.0
	if square:
		style.expand_margin_left = -inset
		style.expand_margin_right = -inset
	style.expand_margin_top = -inset
	style.expand_margin_bottom = -inset


func _words(value: String, points: int, role := "body", color := Fiche.INK) -> Label:
	var label := Fiche.words(value, role, color)
	label.add_theme_font_size_override("font_size", _units(points))
	label.add_theme_constant_override("line_spacing", 0)
	return label


func _units(points: int) -> int:
	return ceili(points / _canvas_scale)


func open_deposit(id: String) -> void:
	_deposit_return_scroll = context.shell.scroll.scroll_vertical
	_opened_deposit = id
	context.map.focus_cell_details(id)


func can_return_from_deposit() -> bool:
	return not _opened_deposit.is_empty() and context.view == "territoires" and context.map.selected_cell == _opened_deposit \
		and not context.caravan.opened and not context.campaigns.opened and context.campaigns.order_action.is_empty()


func take_scroll(fallback: int) -> int:
	if _deposit_return_scroll < 0:
		return fallback
	var saved := _deposit_return_scroll
	_deposit_return_scroll = -1
	_opened_deposit = ""
	return saved


func submit_staffing(order: Array) -> void:
	var territorial: bool = order[0] == "territoire"
	var site: String = order[2] if territorial else order[1]
	var adding: bool = int(order[3]) > 0 if territorial else order[0] == "assign_worker"
	_staffing_focus = ("Ajouter_" if adding else "Retirer_") + site.replace(":", "_")
	var focused := context.get_viewport().gui_get_focus_owner()
	_staffing_had_focus = focused != null and focused.name == _staffing_focus
	var button := context.shell.options.find_child(_staffing_focus, true, false) as Button
	var scroll: ScrollContainer = context.shell.scroll
	_staffing_offset = NAN
	if button != null:
		var bounds := scroll.get_global_rect()
		if bounds.intersects(button.get_global_rect()):
			_staffing_offset = button.get_global_rect().position.y - bounds.position.y
	context.submit_order(order)


func has_staffing_focus() -> bool:
	return context._resource_open == "population" and not _staffing_focus.is_empty()


func reveal_staffing_control() -> void:
	if _staffing_focus.is_empty():
		return
	var button := context.shell.options.find_child(_staffing_focus, true, false) as Button
	var scroll: ScrollContainer = context.shell.scroll
	if button != null and is_finite(_staffing_offset):
		# Le haut du contenu se déplace avec le scroll. Sa distance au poste reste mesurable
		# même si le conteneur n’a pas encore appliqué la valeur restaurée par la coque.
		var position: float = button.get_global_rect().position.y - context.shell.options.get_global_rect().position.y
		scroll.scroll_vertical = roundi(position - _staffing_offset)
	var focused := context.get_viewport().gui_get_focus_owner()
	if _staffing_had_focus and (focused == null or focused == button):
		var target := button
		if button == null:
			target = context.shell.options.find_child("Gisements", true, false) as Button
		elif button.disabled and not context._remote_order_pending:
			var prefix := "Retirer_" if _staffing_focus.begins_with("Ajouter_") else "Ajouter_"
			var site := _staffing_focus.substr(_staffing_focus.find("_") + 1)
			var sibling := button.get_parent().get_node_or_null(prefix + site) as Button
			if sibling != null and not sibling.disabled:
				target = sibling
		if target != null and target != focused:
			var follow := scroll.follow_focus
			scroll.follow_focus = false
			target.grab_focus()
			scroll.follow_focus = follow
	if not context._remote_order_pending:
		_staffing_focus = ""
		_staffing_had_focus = false
		_staffing_offset = NAN


func _exploited_deposits() -> Dictionary:
	return Territory.exploited_deposits(game_world, "", territory_data())


func _add_worker_row(body: VBoxContainer, site: String) -> void:
	var spec: Dictionary = World.BUILDINGS.get(site, World.LOT_BUILDINGS.get(game_world.lots.get(site, ""), {}))
	var row := Ui.row(_units(4))
	row.custom_minimum_size.y = _units(44)
	body.add_child(row)
	var emblem: Texture2D = Ui.RESOURCE_EMBLEMS.get(spec.get("resource", ""))
	if emblem != null:
		row.add_child(Ui.texture_icon(emblem, _units(16)))
	var copy := Ui.stack(0)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(copy)
	var heading := _inline_row(copy)
	_inline_label(heading, spec["name"], 14, "action", Fiche.INK)
	var staffing := _inline_label(heading, "", 12, "caption", Fiche.SECONDARY)
	var detail := _inline_row(copy)
	var output := _inline_label(detail, "", 12, "caption", Fiche.SECONDARY)
	var full := _inline_label(detail, "· Complet", 13, "caption", Fiche.SECONDARY)
	var reason := _words("", 13, "caption", Fiche.SECONDARY)
	copy.add_child(reason)
	var minus := _staffing_button(row, spec["name"], site, false)
	var plus := _staffing_button(row, spec["name"], site, true)
	context.live_updates.append(func() -> void:
		var workers: int = game_world.worker_assignments().get(site, 0)
		var slots := maxi(1, game_world.worker_slots(site))
		var state := post_state(workers, slots, _worker_production(site, spec, workers, slots))
		var complete: bool = workers >= slots
		full.visible = complete
		staffing.text = Format.people_pair(workers, slots) + " ·"
		output.text = state.output
		reason.text = state.reason
		reason.visible = state.pending or (not complete and not reason.text.is_empty())
		minus.disabled = workers <= 0 or state.pending
		plus.disabled = not state.reason.is_empty()
		plus.accessibility_description = "Complet" if complete and not state.pending else state.reason)


func _inline_row(parent: VBoxContainer) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", _units(4))
	row.add_theme_constant_override("v_separation", 0)
	parent.add_child(row)
	return row


func _inline_label(row: HFlowContainer, value: String, points: int, role: String, color: Color) -> Label:
	var label := _words(value, points, role, color)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(label)
	return label


func _staffing_button(row: HBoxContainer, title: String, site: String, adding: bool) -> Button:
	var caption := "Affecter à " if adding else "Retirer de "
	var button := Fiche.icon_button("+" if adding else "−", caption + title)
	button.accessibility_description = "Jusqu’à %d personnes par pression" % PopulationUnits.STAFFING_STEP
	var order := ["assign_worker" if adding else "release_worker", site]
	button.name = ("Ajouter_" if adding else "Retirer_") + site
	button.custom_minimum_size = Vector2.ONE * _units(44)
	button.add_theme_font_size_override("font_size", _units(18))
	var normal := Ui.box(Fiche.CLEAR, Fiche.RULE, _units(6), 0, 0)
	var pressed := Ui.box(Fiche.SOFT, Fiche.RULE, _units(6), 0, 0)
	for style in [normal, pressed]:
		_inset_button(style, true)
	Ui.button_surfaces(button, normal, pressed)
	button.add_theme_stylebox_override("disabled", pressed)
	button.set_meta("guide_order", order)
	button.pressed.connect(submit_staffing.bind(order))
	row.add_child(button)
	return button


func post_state(workers: int, slots: int, output: String) -> Dictionary:
	var reason := "Tous les postes sont occupés." if workers >= slots else ""
	if reason.is_empty() and game_world.free_workers() <= 0:
		reason = "Aucun habitant libre."
	var network_reason: String = context.shell.action_reason([])
	if not network_reason.is_empty():
		reason = network_reason
	return {"used": workers, "slots": slots, "output": output, "reason": reason,
		"pending": not network_reason.is_empty()}


func _worker_production(site: String, spec: Dictionary, workers: int, slots: int) -> String:
	var outputs := PackedStringArray()
	var factor: float = context.city.production_factor()
	if spec.has("resource"):
		var id: String = spec["resource"]
		var rate: float = context.city.production_rate(spec, game_world.building_level(site), float(workers) / slots, factor)
		outputs.append("%s %s/h" % [Format.rate(rate), game_world.resource_name(id).to_lower()])
	if spec.has("food_per_worker"):
		var bonus: float = game_world.production_multipliers().get("vivres", 1.0)
		outputs.append("%s repas/h" % Format.rate(workers * int(spec["food_per_worker"]) * factor * bonus))
	return " · ".join(outputs)
