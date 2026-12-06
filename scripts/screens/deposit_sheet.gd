extends "res://scripts/screens/screen.gd"

const PopulationUnits = preload("res://scripts/population_units.gd")
const Map = preload("res://scripts/territory_map.gd")
const Format = preload("res://scripts/ui_format.gd")


## Explique le « 0 / 3 000 » de la fiche : un poste, un habitant libre qui quitte la cité pour le gisement.
static func posts_help(slots: int) -> String:
	return "%s %s : chaque poste occupe un habitant libre, qui travaille ici au lieu de la cité. Plus de travailleurs, plus de production." \
		% [Format.grouped(slots), "poste" if slots == 1 else "postes"]


func refresh(id: String, site: Dictionary, in_population := false, ally_slots := -1) -> void:
	if site.is_empty():
		return
	var resource: String = site["resource"]
	var resource_name := game_world.resource_name(resource)
	var city: Dictionary = context.territory_map()["cities"].get(id, {})
	var cell_name: String = city.get("name", Map.title(id))
	var body: VBoxContainer = context.shell.options
	if not in_population:
		var panel := Ui.panel(Ui.box(Fiche.PAPER, Fiche.RULE, 8, 8, 6))
		body.add_child(panel)
		body = Ui.stack(4)
		panel.add_child(body)
		var title := Ui.row(7)
		title.add_child(Ui.texture_icon(Ui.RESOURCE_EMBLEMS[resource], 26))
		var caption := Fiche.words(resource_name, "section")
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.add_child(caption)
		context.tutorial.add_deposit_help(title)
		body.add_child(title)
		body.add_child(Fiche.words("Rendement · %s/h pour 1 000 travailleurs" % Format.resource_quantity(resource, site["richness"]),
			"caption", Fiche.SECONDARY))
	if ally_slots >= 0:
		body.add_child(Fiche.words("%s postes · Effectif et production privés" % Format.grouped(ally_slots), "caption", Fiche.SECONDARY))
		return
	if site["slots"] > 0:
		var read_state := func() -> Dictionary:
			var current := Territory.deposit(game_world, id, territory_data())
			return context.population.post_state(current["workers"], current["slots"],
				"%s %s/h" % [Format.resource_quantity(resource, current["production"]), resource_name.to_lower()])
		var step := PopulationUnits.STAFFING_STEP
		var submit := func(order: Array) -> void:
			var state := read_state.call() as Dictionary
			var count := mini(step, state.used) * -1 if int(order[3]) < 0 \
				else mini(step, mini(game_world.free_workers(), state.slots - state.used))
			if count != 0:
				var staffing := ["territoire", "workers", id, str(count)]
				if in_population:
					context.population.submit_staffing(staffing)
				else:
					context.submit_order(staffing)
		body.add_child(Fiche.post(id, cell_name,
			["territoire", "workers", id, str(-step)], ["territoire", "workers", id, str(step)],
			submit, read_state, context.live_updates, Ui.RESOURCE_EMBLEMS[resource] if in_population else null))
		if not in_population:
			var help := Fiche.words(posts_help(int(site["slots"])), "caption", Fiche.SECONDARY)
			help.name = "ExplicationPostes"
			body.add_child(help)
	if in_population:
		var visit := action_button(body, "Voir sur la carte", context.population.open_deposit.bind(id), false, true)
		visit.accessibility_name = "Voir %s sur la carte" % cell_name
	else:
		var staffing := Fiche.words("", "caption", Fiche.SECONDARY)
		staffing.visible = site["slots"] <= 0
		body.add_child(staffing)
		var free_workers := Fiche.words("", "caption", Fiche.GREEN)
		free_workers.visible = site["slots"] > 0
		body.add_child(free_workers)
		var empty := Fiche.words("Sans habitant affecté, ce gisement ne produit rien.", "caption", Fiche.SECONDARY)
		body.add_child(empty)
		context.live_updates.append(func() -> void:
			var current := Territory.deposit(game_world, id, territory_data())
			var workers: int = current["workers"]
			var free_slots := maxi(0, int(current["slots"]) - workers)
			staffing.text = "%s · %s/h · %s %s" % [Format.residents(workers), Format.decimal(current["production"]),
				Format.grouped(free_slots), "poste libre" if free_slots == 1 else "postes libres"]
			var free := game_world.free_workers()
			free_workers.text = Format.residents(free) + (" libre" if free == 1 else " libres")
			empty.visible = workers == 0 and current["slots"] > 0)
