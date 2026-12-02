extends "res://scripts/screens/screen.gd"

const Map = preload("res://scripts/territory_map.gd")
const Format = preload("res://scripts/ui_format.gd")


func refresh(id: String, site: Dictionary, in_population := false, ally_slots := -1) -> void:
	if site.is_empty():
		return
	var world: World = game_world
	var resource: String = site["resource"]
	var resource_name := world.resource_name(resource)
	var city: Dictionary = context.territory_map()["cities"].get(id, {})
	var cell_name: String = city.get("name", Map.title(id))
	var panel := Ui.panel(Ui.box(Ui.PANEL, Ui.LINE, 10, 8, 6))
	context.shell.options.add_child(panel)
	var content := Ui.stack(5)
	panel.add_child(content)
	var row := Ui.row(7)
	context.tutorial.add_deposit_help(row)
	content.add_child(row)
	row.add_child(Ui.texture_icon(Ui.RESOURCE_EMBLEMS[resource], 26))
	var info := Ui.stack(1)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	if in_population:
		info.add_child(Ui.label(cell_name, 16, Ui.TEXT, false, true))
	info.add_child(Ui.label(resource_name, 13 if in_population else 17, Ui.TEXT, false, true))
	if not in_population:
		info.add_child(Ui.label("Richesse · %s par habitant et par heure" % Format.decimal(site["richness"]),
			13, Ui.MUTED, false, true))
	if ally_slots >= 0:
		info.add_child(Ui.label("%s postes · Effectif et production privés" % ally_slots, 13, Ui.MUTED, false, true))
		return

	var staffing := Ui.label("", 13, Ui.MUTED, false, true)
	var output: Label
	info.add_child(staffing)
	if in_population:
		output = Ui.label("", 14, Ui.MOSS, false, true)
		info.add_child(output)
	var controlled: bool = site["slots"] > 0
	var release: Button
	var assign: Button
	var available: Label
	var empty: Label
	if controlled:
		release = Ui.worker_button(id, cell_name, -1)
		assign = Ui.worker_button(id, cell_name, 1)
		assign.set_meta("guide_order", ["territoire", "workers", id, "1"])
		for count in [-1, 1]:
			var button := assign if count > 0 else release
			button.pressed.connect(context.submit_order.bind(["territoire", "workers", id, str(count)]))
			row.add_child(button)
		if not in_population:
			available = Ui.label("", 13, Ui.MOSS)
			content.add_child(available)
			empty = Ui.label("Sans habitant affecté, ce gisement ne produit rien.", 13, Ui.MUTED, false, true)
			content.add_child(empty)
	if in_population:
		var visit := Ui.button("Voir sur la carte", false, "territoires")
		visit.accessibility_name = "Voir %s sur la carte" % cell_name
		visit.pressed.connect(context.map.focus_cell_details.bind(id))
		content.add_child(visit)
	context.live_updates.append(func() -> void:
		var current := Territory.deposit(world, id, territory_data())
		var workers: int = current["workers"]
		var slots: int = current["slots"]
		var production := Format.decimal(current["production"])
		if in_population:
			staffing.text = "%s / %s postes" % [workers, slots]
			output.text = "%s %s/h" % [production, resource_name.to_lower()]
		else:
			var free_slots := maxi(0, slots - workers)
			staffing.text = "%s · %s/h · %s %s" % [Format.residents(workers), production, free_slots,
				"poste libre" if free_slots == 1 else "postes libres"]
		if controlled:
			var free := world.free_workers()
			release.disabled = workers <= 0
			assign.disabled = workers >= slots or free <= 0
			if available != null:
				available.text = "1 habitant libre" if free == 1 else "%s habitants libres" % free
				empty.visible = workers == 0)
