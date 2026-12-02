extends "res://scripts/screens/screen.gd"

const Format = preload("res://scripts/ui_format.gd")


var _population_deposit_ids: Array = []


func refresh() -> void:
	context.shell.sheet_title.text = "Population"
	var panel := Ui.panel(Ui.box(Ui.SURFACE, Ui.LINE, 12, 10, 8))
	context.shell.options.add_child(panel)
	var summary := Ui.stack(4)
	panel.add_child(summary)
	var measures := Ui.row(8)
	summary.add_child(measures)
	var residents := Ui.stack(2)
	residents.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	measures.add_child(residents)
	var inhabitants := Ui.label("", 19)
	var housing := Ui.label("", 13, Ui.MUTED)
	var available := Ui.label("", 14, Ui.MOSS)
	for label in [inhabitants, housing, available]:
		residents.add_child(label)
	var food := Ui.stack(1)
	measures.add_child(food)
	food.add_child(Ui.label("Solde de vivres", 13, Ui.MUTED))
	var balance := Ui.label("", 19)
	var reserves := Ui.label("", 13, Ui.ALERT)
	food.add_child(balance)
	food.add_child(reserves)
	var warning := Ui.label("Sans vivres, des habitants partent toutes les 6 h.", 13, Ui.ALERT, false, true)
	summary.add_child(warning)
	var wounded := Ui.label("", 15, Ui.TEXT, false, true)
	var recovery := Ui.label("Chaque heure, la cité accueille les blessés selon les places libres et les vivres disponibles, à raison d’une unité de vivres par personne.",
		13, Ui.MUTED, false, true)
	summary.add_child(wounded)
	summary.add_child(recovery)
	context.live_updates.append(func() -> void:
		inhabitants.text = "%s habitants" % game_world.population
		housing.text = "%s places de logement" % game_world.housing_capacity()
		var free_workers := game_world.free_workers()
		available.text = "1 habitant libre" if free_workers == 1 else "%s habitants libres" % free_workers
		var net := game_world.food_balance_per_hour()
		balance.text = "%s vivres/h" % Format.signed(net)
		var waiting := int(game_world.strategy_data.get("convalescence", {}).get("count", 0))
		wounded.visible = waiting > 0
		recovery.visible = wounded.visible
		wounded.text = "1 blessé en convalescence" if waiting == 1 else "%s blessés en convalescence" % waiting
		balance.add_theme_color_override("font_color", Ui.ALERT if net < 0 else (Ui.MOSS if net > 0 else Ui.TEXT))
		reserves.visible = net < 0
		warning.visible = net < 0 and game_world.population > World.MIN_POPULATION
		if net < 0:
			var hours := game_world.food_reserve_hours()
			var time := "< 0,1" if hours > 0.0 and hours < 0.1 else ("%.1f" % hours).replace(".", ",")
			reserves.text = "Réserves : %s h" % time)

	context.shell.options.add_child(Ui.label("Main-d’œuvre", 24, Ui.TEXT, true))
	for site in World.BUILDINGS.keys() + World.LOTS.keys():
		var slots := game_world.worker_slots(site)
		if slots > 0:
			_add_worker_row(site, slots)
	context.shell.options.add_child(Ui.rule())
	context.shell.options.add_child(Ui.label("Gisements", 24, Ui.TEXT, true))
	var deposits := _exploited_deposits()
	_population_deposit_ids = deposits.keys()
	_population_deposit_ids.sort()
	if deposits.is_empty():
		context.shell.options.add_child(Ui.label("Aucun gisement exploité.", 13, Ui.MUTED))
		var visit := Ui.button("Voir les gisements sur la carte", false, "territoires")
		visit.pressed.connect(context.map.focus_cell_details.bind(""))
		context.shell.options.add_child(visit)
	for id in _population_deposit_ids:
		context.deposit.refresh(id, deposits[id], true)
		var deposit_row := context.shell.options.get_child(-1) as Control
		var assign := deposit_row.find_child("Ajouter_" + id.replace(":", "_"), true, false) as Button
		if assign != null:
			_add_assignment_reason(assign.get_parent().get_parent(), assign, id)


func _exploited_deposits() -> Dictionary:
	return Territory.exploited_deposits(game_world, "", Territory.seat_view(context.territory_map(), context.territory_seat()))


func _add_worker_row(site: String, slots: int) -> void:
	var spec: Dictionary = World.BUILDINGS.get(site, World.LOT_BUILDINGS.get(game_world.lots.get(site, ""), {}))
	var panel := Ui.panel(Ui.box(Ui.PANEL, Ui.LINE, 10, 8, 5))
	context.shell.options.add_child(panel)
	var line := Ui.row(6)
	panel.add_child(line)
	var description := Ui.stack(1)
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(description)
	description.add_child(Ui.label(spec["name"], 16, Ui.TEXT, false, true))
	var staffing := Ui.label("", 13, Ui.MUTED)
	description.add_child(staffing)
	var production := Ui.label("", 13, Ui.MOSS, false, true)
	description.add_child(production)
	var release := Ui.worker_button(site, spec["name"], -1)
	release.set_meta("guide_order", ["release_worker", site])
	release.pressed.connect(context.submit_order.bind(["release_worker", site]))
	var assign := Ui.worker_button(site, spec["name"], 1)
	assign.set_meta("guide_order", ["assign_worker", site])
	assign.pressed.connect(context.submit_order.bind(["assign_worker", site]))
	for button in [release, assign]:
		line.add_child(button)
	_add_assignment_reason(description, assign, site)
	context.live_updates.append(func() -> void:
		var workers: int = game_world.worker_assignments().get(site, 0)
		staffing.text = "%s / %s postes" % [workers, slots]
		release.disabled = workers == 0
		production.text = _worker_production(site, spec, workers, slots))


func _add_assignment_reason(parent: Container, assign: Button, site: String) -> void:
	var reason := Ui.label("", 13, Ui.MUTED, false, true)
	parent.add_child(reason)
	context.live_updates.append(func() -> void:
		var workers: int = game_world.worker_assignments().get(site, 0)
		reason.text = ""
		if workers >= game_world.worker_slots(site):
			reason.text = "Tous les postes sont occupés."
		elif game_world.free_workers() == 0:
			reason.text = "Aucun habitant libre."
		assign.disabled = not reason.text.is_empty()
		reason.visible = assign.disabled)


func _worker_production(site: String, spec: Dictionary, workers: int, slots: int) -> String:
	var outputs := PackedStringArray()
	if spec.has("resource"):
		var id: String = spec["resource"]
		# Ventile le rendement de World.production_rates() pour un seul site.
		var level := pow(game_world.building_level(site), World.PRODUCTION_LEVEL_EXPONENT)
		var staffing := pow(float(workers) / slots, World.PRODUCTION_STAFFING_EXPONENT)
		var rate: float = spec["rate"] * level * staffing
		rate *= game_world.production_multipliers().get(id, 1.0)
		outputs.append("%s %s/h" % [Format.rate(rate), World.RESOURCE_NAMES[id].to_lower()])
	if spec.has("food_per_worker"):
		outputs.append("%s vivres/h" % (workers * int(spec["food_per_worker"])))
	return " · ".join(outputs)
