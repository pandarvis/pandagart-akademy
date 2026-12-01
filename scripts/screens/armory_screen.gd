extends "res://scripts/screens/screen.gd"

const Strategy = preload("res://scripts/strategy.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Relics = preload("res://scripts/relic_catalog.gd")


func refresh() -> void:
	context.shell.heading("Armurerie", "")
	context.city.workshop_navigation()
	var world: World = game_world
	var forged := world.forged_items()
	for unit: String in Strategy.UNITS:
		var card = context.workshop_controls.card(context.shell.options, "Arme_" + unit, Catalog.UNITS[unit]["name"])
		var current := Strategy.unit_weapon(world, unit)
		if Relics.WEAPONS.has(current):
			var equipped: Dictionary = Relics.WEAPONS[current]
			card.add_child(Ui.label("Arme affectée · " + String(equipped["name"]), 16, Ui.GOLD, false, true))
			card.add_child(Ui.label(context.workshop_controls.bonuses(equipped["modifier"]), 15, Ui.TEXT, false, true))
			context.workshop_controls.action(card, "Retirer l’arme", ["equip_weapon", unit, ""], Strategy.weapon_blocker.bind(world, unit, ""))
		var alternatives := false
		for id: String in Relics.WEAPONS:
			var spec: Dictionary = Relics.WEAPONS[id]
			if id == current or id not in forged or unit not in spec["units"]:
				continue
			alternatives = true
			card.add_child(Ui.label(context.workshop_controls.bonuses(spec["modifier"]), 15, Ui.TEXT, false, true))
			context.workshop_controls.action(card, "Équiper " + String(spec["name"]), ["equip_weapon", unit, id],
				Strategy.weapon_blocker.bind(world, unit, id))
		if current.is_empty() and not alternatives:
			card.add_child(Ui.label("Aucune arme compatible dans la réserve.", 15, Ui.MUTED, false, true))
