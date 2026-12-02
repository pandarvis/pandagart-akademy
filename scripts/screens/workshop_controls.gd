extends "res://scripts/screens/screen.gd"

const Catalog = preload("res://scripts/army_catalog.gd")
const BONUSES := {"attack": "Attaque", "defense": "Défense", "shield": "Bouclier", "initiative": "Initiative"}
const TARGETS := {"ligne": "Unités de ligne", "tireur": "Tireurs", "magique": "Unités magiques"}


func tabs(parent: Container, choices: Dictionary, active: String, select: Callable) -> void:
	var ids := choices.keys()
	parent.add_child(Fiche.tabs(PackedStringArray(choices.values()), ids.find(active),
		func(index: int) -> void: select.call(ids[index])))


func action(parent: VBoxContainer, caption: String, order: Array, blocker: Callable,
		price := {}, duration := 0, foot: VBoxContainer = null) -> Button:
	return context.shell.folio_action(parent, context.shell.footer if foot == null else foot,
		caption, price, duration, order, blocker)


func card(parent: VBoxContainer, id: String, title: String) -> VBoxContainer:
	var card := Ui.stack(4)
	card.name = id
	parent.add_child(card)
	card.add_child(Fiche.rule())
	card.add_child(Fiche.words(title, "section"))
	return card


func choice(parent: Container, id: String, title: String, active: bool, select: Callable) -> Button:
	var choice := Fiche.selection(title, id, active, select)
	parent.add_child(choice)
	return choice


func training_progress(foot: VBoxContainer, title: String, kind: String, id: String) -> void:
	for job: Dictionary in game_world.strategy_data["training"]:
		if job.get("kind") == kind and job.get("id") == id:
			context.shell.show_progress(foot, title, job["started_at"], job["due_at"])
			return


func bonuses(modifier: Dictionary) -> String:
	var parts := PackedStringArray()
	for key: String in BONUSES:
		for mode in ["flat", "percent"]:
			if modifier.get(mode, {}).has(key):
				var value: int = modifier[mode][key]
				parts.append("%s %s%s%s" % [BONUSES[key], "+" if value > 0 else "−", absi(value),
					" %" if mode == "percent" else ""])
	var conditions: Dictionary = modifier.get("conditions", {})
	if conditions.has("unit"):
		parts.append(Catalog.UNITS[conditions["unit"]]["name"])
	for key in ["role", "tag"]:
		if TARGETS.has(conditions.get(key)):
			parts.append(TARGETS[conditions[key]])
	if conditions.has("faction"):
		parts.append(Catalog.FACTIONS[conditions["faction"]]["name"])
	return " · ".join(parts)
