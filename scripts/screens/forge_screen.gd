extends "res://scripts/screens/screen.gd"

const Strategy = preload("res://scripts/strategy.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Relics = preload("res://scripts/relic_catalog.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const Format = preload("res://scripts/ui_format.gd")


func refresh() -> void:
	context.shell.heading("Forge", "")
	context.city.workshop_navigation()
	var world: World = game_world
	var stock = context.workshop_controls.card(context.shell.options, "ReserveEssences", "Réserve d’essences")
	stock.add_child(Ui.label("Affectez des habitants aux gisements de la vallée pour récolter des essences.",
		14, Ui.MUTED, false, true))
	for id: String in Tech.ESSENCES:
		var label := Ui.label("", 15, Ui.MUTED, false, true)
		stock.add_child(label)
		context.live_updates.append(func() -> void:
			label.text = "%s · %s" % [world.resource_name(id), Format.decimal(world.resources[id])])
	var forged := world.forged_items()
	for kind in ["Artefacts", "Armes"]:
		context.shell.options.add_child(Ui.label(kind, 25, Ui.TEXT, true))
		var items: Dictionary = Relics.ARTIFACTS if kind == "Artefacts" else Relics.WEAPONS
		for id: String in items:
			var spec: Dictionary = items[id]
			var card = context.workshop_controls.card(context.shell.options, "Forge_" + id, spec["name"])
			card.add_child(Ui.label(_item_details(spec), 14, Ui.MOSS, false, true))
			card.add_child(Ui.label(context.workshop_controls.bonuses(spec["modifier"]), 15, Ui.TEXT, false, true))
			card.add_child(Ui.label(context.workshop_controls.cost(world, spec["cost"]), 15, Ui.GOLD, false, true))
			if id in forged:
				card.add_child(Ui.label("Forgé", 15, Ui.MOSS))
			else:
				context.workshop_controls.action(card, "Forger", ["forge", id], world.forge_blocker.bind(id), spec["cost"])


func _item_details(spec: Dictionary) -> String:
	var details := PackedStringArray([Relics.RARITIES[spec["rarity"]]])
	if spec.has("faction"):
		details.append(Catalog.FACTIONS[spec["faction"]]["name"])
	if spec.has("hero"):
		details.append(Catalog.HEROES[spec["hero"]]["name"])
	if spec.has("units"):
		var recruits := PackedStringArray()
		for unit: String in spec["units"]:
			if Strategy.UNITS.has(unit):
				recruits.append(Catalog.UNITS[unit]["name"])
		details.append("Aucun type recrutable en cité" if recruits.is_empty() else ", ".join(recruits))
	return " · ".join(details)
