extends "res://scripts/screens/screen.gd"

const Strategy = preload("res://scripts/strategy.gd")


func refresh() -> void:
	var world := game_world
	for id in Strategy.UNITS:
		var spec: Dictionary = Strategy.UNITS[id]
		var state := Strategy.unit_status(world, id)
		context.shell.options.add_child(Ui.rule())
		var details := "%s · %s dans la troupe. %s" % [spec["role"], state["count"], spec["description"]]
		var entry: VBoxContainer = context.shell.entry(spec["name"], details, "cité")
		for resource: String in spec["cost"]:
			if not World.RESOURCE_NAMES.has(resource):
				entry.add_child(Ui.label("%s · %s" % [world.resource_name(resource), spec["cost"][resource]], 15, Ui.GOLD))
		if state["training"]:
			context.shell.countdown(entry, "Recrutement", state["due_at"])
		else:
			context.shell.priced_action(entry, "Recruter un " + spec["name"].to_lower(), spec["cost"], state["seconds"],
				["train_unit", id], _unit_blocker.bind(id), "Le recrutement a commencé.")


func _unit_blocker(id: String) -> String:
	var state := Strategy.unit_status(game_world, id)
	return "" if state["can_train"] else state["message"]
