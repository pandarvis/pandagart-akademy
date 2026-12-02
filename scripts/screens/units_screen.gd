extends "res://scripts/screens/screen.gd"

const Strategy = preload("res://scripts/strategy.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Format = preload("res://scripts/ui_format.gd")
const STATS := {"attack": "Attaque", "defense": "Défense", "shield": "Bouclier", "hp": "Vie",
	"morale": "Moral", "initiative": "Initiative", "efficiency": "Efficacité"}

var selected := "garde"


func refresh() -> void:
	var body: VBoxContainer = context.shell.options
	var spec: Dictionary = Strategy.UNITS[selected]
	var troop: Dictionary = Catalog.UNITS[selected]
	var state := Strategy.unit_status(game_world, selected)
	var detail := context.workshop_controls.card(body, "Unite_" + selected, spec["name"]) as VBoxContainer
	detail.add_child(Fiche.words(spec["role"], "caption", Fiche.SECONDARY))
	detail.add_child(Fiche.fact("Dans la troupe", str(state["count"])))
	detail.add_child(Fiche.words(spec["description"]))
	if state["training"]:
		context.workshop_controls.training_progress(context.shell.footer, "Recrutement en cours", "unit", selected)
	else:
		context.shell.priced_action(detail, "Recruter un " + spec["name"].to_lower(), spec["cost"], state["seconds"],
			["train_unit", selected], _unit_blocker.bind(selected), "Le recrutement a commencé.")
	body.add_child(Fiche.rule())
	for id: String in Strategy.UNITS:
		context.workshop_controls.choice(body, "Troupe_" + id, Strategy.UNITS[id]["name"], id == selected, _select_unit.bind(id))
	detail = context.workshop_controls.card(body, "StatistiquesUnite", "Statistiques de base") as VBoxContainer
	for key: String in STATS:
		detail.add_child(Fiche.fact(STATS[key], Format.decimal(troop["stats"][key])))


func _select_unit(id: String) -> void:
	selected = id
	context._feedback = ""
	context.render(false)


func _unit_blocker(id: String) -> String:
	var state := Strategy.unit_status(game_world, id)
	return "" if state["can_train"] else state["message"]
