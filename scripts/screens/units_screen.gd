extends "res://scripts/screens/screen.gd"

const Strategy = preload("res://scripts/strategy.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Format = preload("res://scripts/ui_format.gd")
const STATS := {"attack": "Attaque", "defense": "Défense", "shield": "Bouclier", "hp": "Vie",
	"morale": "Moral", "initiative": "Initiative", "efficiency": "Efficacité"}

var selected := "garde"
## Lot de recrutement choisi (indice dans les lots ouverts par l’Académie, le plus petit par défaut).
var lot := 0


func refresh() -> void:
	var body: VBoxContainer = context.shell.options
	var spec: Dictionary = Strategy.UNITS[selected]
	var troop: Dictionary = Catalog.UNITS[selected]
	var state := Strategy.unit_status(game_world, selected)
	var soldier := String(spec["name"]).to_lower()
	var detail := context.workshop_controls.card(body, "Unite_" + selected, spec["name"]) as VBoxContainer
	detail.add_child(Fiche.words(spec["role"], "caption", Fiche.SECONDARY))
	detail.add_child(Fiche.fact("Dans la troupe", Format.troops(int(state["count"]))))
	var payroll := Fiche.words(Format.payroll(game_world.daily_pay()), "caption", Fiche.SECONDARY)
	detail.add_child(payroll)
	context.live_updates.append(func() -> void: payroll.text = Format.payroll(game_world.daily_pay()))
	detail.add_child(Fiche.words(spec["description"]))
	# Armées de masse (P2) : on recrute par lots ; chaque soldat est un habitant qui s’engage.
	var lots: Array = state["lots"]
	lot = clampi(lot, 0, lots.size() - 1)
	var quantity := int(lots[lot])
	if lots.size() > 1:
		var names := PackedStringArray()
		for size: int in lots:
			names.append(Format.grouped(size))
		var picker := Fiche.tabs(names, lot, _select_lot)
		picker.name = "Lots"
		detail.add_child(picker)
	if state["training"]:
		context.workshop_controls.training_progress(context.shell.footer,
			"Recrutement de " + Format.soldiers(int(state["quantity"]), soldier), "unit", selected)
	else:
		var change := Strategy.enlistment(game_world, quantity)
		var left := Format.residents(int(change["left"]))
		if int(change["emptied"]) > 0:
			left += " · %s postes vidés" % Format.grouped(int(change["emptied"]))
		var remaining := Fiche.fact("Il restera", left, Fiche.RED if int(change["emptied"]) > 0 else Fiche.INK)
		remaining.name = "HabitantsRestants"
		detail.add_child(remaining)
		var order := ["train_unit", selected, quantity]
		context.shell.priced_action(detail, "Recruter " + Format.soldiers(quantity, soldier),
			Strategy.unit_price(selected, quantity), Strategy.unit_seconds(game_world, selected, quantity, context.guided_order(order)),
			order, _unit_blocker.bind(selected, quantity), "Le recrutement a commencé.")
	var count := int(state["count"])
	if count > 0:
		# Démobilisation : les soldats redeviennent habitants (logements libres), sans remboursement.
		var back := mini(quantity, count)
		var order := ["demobilize", selected, back]
		var release := action_button(detail, "Rendre %s à la vie civile" % Format.soldiers(back, soldier),
			context.submit_order.bind(order, "Les soldats rentrent chez eux."), false, true)
		release.name = "Demobiliser"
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


func _select_lot(index: int) -> void:
	lot = index
	context._feedback = ""
	context.render(false)


func _unit_blocker(id: String, quantity: int) -> String:
	var state := Strategy.unit_status(game_world, id)
	if not state["can_train"]:
		return state["message"]
	if quantity > int(state["recruits"]):
		return "Il ne reste que %s à engager." % Format.residents(int(state["recruits"]))
	if quantity > int(state["max_train"]):
		return "Ressources insuffisantes."
	return ""
