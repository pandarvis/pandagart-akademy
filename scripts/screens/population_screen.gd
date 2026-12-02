extends "res://scripts/screens/screen.gd"

const Format = preload("res://scripts/ui_format.gd")


var _population_deposit_ids: Array = []
var _deposit_return_scroll := -1
var _opened_deposit := ""
var _staffing_focus := ""


func refresh() -> void:
	context.shell.heading("Population", "", "", Ui.RESOURCE_EMBLEMS["population"])
	var body: VBoxContainer = context.shell.options
	var summary := Ui.stack(4)
	body.add_child(summary)
	var inhabitants := Fiche.words("", "number")
	var housing := Fiche.words("", "caption", Fiche.SECONDARY)
	var available := Fiche.words("", "body", Fiche.GREEN)
	for label in [inhabitants, housing, available]:
		summary.add_child(label)
	var food := Fiche.fact("Solde de vivres", "")
	summary.add_child(food)
	var balance := food.get_node("Valeur") as Label
	var reserves := Fiche.words("", "caption", Fiche.RED)
	summary.add_child(reserves)
	var warning := Fiche.words("Sans vivres, des habitants partent toutes les 6 h.", "caption", Fiche.RED)
	summary.add_child(warning)
	var wounded := Fiche.words("")
	var recovery := Fiche.words("Chaque heure, la cité accueille les blessés selon les places libres et les vivres disponibles, à raison d’une unité de vivres par personne.",
		"caption", Fiche.SECONDARY)
	summary.add_child(wounded)
	summary.add_child(recovery)
	context.live_updates.append(func() -> void:
		inhabitants.text = "%s habitants" % game_world.population
		housing.text = "%s places de logement" % game_world.housing_capacity()
		available.text = "%s libre%s" % [Format.residents(game_world.free_workers()), "" if game_world.free_workers() == 1 else "s"]
		var net := game_world.food_balance_per_hour()
		balance.text = "%s vivres/h" % Format.signed(net)
		var waiting := int(game_world.strategy_data.get("convalescence", {}).get("count", 0))
		wounded.visible = waiting > 0
		recovery.visible = wounded.visible
		wounded.text = "1 blessé en convalescence" if waiting == 1 else "%s blessés en convalescence" % waiting
		balance.add_theme_color_override("font_color", Fiche.RED if net < 0 else (Fiche.GREEN if net > 0 else Fiche.INK))
		reserves.visible = net < 0
		warning.visible = net < 0 and game_world.population > World.MIN_POPULATION
		if net < 0:
			var hours := game_world.food_reserve_hours()
			var time := "< 0,1" if hours > 0.0 and hours < 0.1 else ("%.1f" % hours).replace(".", ",")
			reserves.text = "Réserves : %s h" % time)

	body.add_child(Fiche.words("Main-d’œuvre", "section"))
	for site in World.BUILDINGS.keys() + World.LOTS.keys():
		var slots := game_world.worker_slots(site)
		if slots > 0:
			_add_worker_row(body, site, slots)
	body.add_child(Fiche.rule())
	body.add_child(Fiche.words("Gisements", "section"))
	var deposits := _exploited_deposits()
	_population_deposit_ids = deposits.keys()
	_population_deposit_ids.sort()
	if deposits.is_empty():
		body.add_child(Fiche.words("Aucun gisement exploité.", "caption", Fiche.SECONDARY))
		action_button(body, "Voir les gisements sur la carte", open_deposit.bind(""), false, true)
	for id in _population_deposit_ids:
		context.deposit.refresh(id, deposits[id], true)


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
	var adding: bool = order[3] == "1" if territorial else order[0] == "assign_worker"
	_staffing_focus = ("Ajouter_" if adding else "Retirer_") + site.replace(":", "_")
	context.submit_order(order)


func has_staffing_focus() -> bool:
	return context._resource_open == "population" and not _staffing_focus.is_empty()


func reveal_staffing_control() -> void:
	if _staffing_focus.is_empty():
		return
	var button := context.shell.options.find_child(_staffing_focus, true, false) as Button
	if button != null:
		context.shell.scroll.ensure_control_visible(button)
	if not context._remote_order_pending:
		_staffing_focus = ""


func _exploited_deposits() -> Dictionary:
	return Territory.exploited_deposits(game_world, "", territory_data())


func _add_worker_row(body: VBoxContainer, site: String, slots: int) -> void:
	var spec: Dictionary = World.BUILDINGS.get(site, World.LOT_BUILDINGS.get(game_world.lots.get(site, ""), {}))
	var read_state := func() -> Dictionary:
		var workers: int = game_world.worker_assignments().get(site, 0)
		return post_state(workers, slots, _worker_production(site, spec, workers, slots))
	body.add_child(Fiche.post(site, spec["name"], ["release_worker", site], ["assign_worker", site],
		submit_staffing, read_state, context.live_updates, Ui.RESOURCE_EMBLEMS.get(spec.get("resource", ""))))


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
		outputs.append("%s %s/h" % [Format.rate(rate), World.RESOURCE_NAMES[id].to_lower()])
	if spec.has("food_per_worker"):
		var bonus: float = game_world.production_multipliers().get("vivres", 1.0)
		outputs.append("%s vivres/h" % Format.rate(workers * int(spec["food_per_worker"]) * factor * bonus))
	return " · ".join(outputs)
