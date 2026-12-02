extends "res://scripts/screens/screen.gd"

const Strategy = preload("res://scripts/strategy.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Relics = preload("res://scripts/relic_catalog.gd")

var _unit := "garde"
var _weapons := {}


func refresh() -> void:
	context.shell.heading("Armurerie", "", "Académie", Fiche.FORGE)
	var body: VBoxContainer = context.shell.options
	var world := game_world
	var current := Strategy.unit_weapon(world, _unit)
	var compatible := PackedStringArray()
	for id: String in world.forged_items():
		if Relics.WEAPONS.has(id) and _unit in Relics.WEAPONS[id]["units"]:
			compatible.append(id)
	var card := context.workshop_controls.card(body, "Groupe_" + _unit, Catalog.UNITS[_unit]["name"]) as VBoxContainer
	if compatible.is_empty():
		card.add_child(Fiche.words("Aucune arme compatible dans la réserve."))
	else:
		var selected: String = _weapons.get(_unit, compatible[0] if current.is_empty() else current)
		if selected not in compatible:
			selected = compatible[0]
		_show_weapon(card, current, selected, compatible)
	body.add_child(Fiche.rule())
	for unit: String in Strategy.UNITS:
		context.workshop_controls.choice(body, "Arme_" + unit, Catalog.UNITS[unit]["name"], unit == _unit, _select_unit.bind(unit))


func _show_weapon(card: VBoxContainer, current: String, selected: String, compatible: PackedStringArray) -> void:
	var equipped: String = Relics.WEAPONS[current]["name"] if Relics.WEAPONS.has(current) else "Aucune"
	card.add_child(Fiche.fact("Arme affectée", equipped))
	for id: String in compatible:
		context.workshop_controls.choice(card, "Equipement_" + id, Relics.WEAPONS[id]["name"],
			id == selected, _select_weapon.bind(id))
	var spec: Dictionary = Relics.WEAPONS[selected]
	var names := PackedStringArray()
	for id: String in spec["units"]:
		names.append(Catalog.UNITS[id]["name"])
	card.add_child(Fiche.words("Compatibilité", "section"))
	card.add_child(Fiche.words(", ".join(names)))
	card.add_child(Fiche.words("Effet", "section"))
	card.add_child(Fiche.words(context.workshop_controls.bonuses(spec["modifier"]), "body", Fiche.GREEN))
	var target := "" if selected == current else selected
	var verb: String = "Retirer l’arme" if target.is_empty() else "Équiper " + spec["name"]
	context.workshop_controls.action(card, verb, ["equip_weapon", _unit, target],
		Strategy.weapon_blocker.bind(game_world, _unit, target))


func _select_unit(id: String) -> void:
	_unit = id
	context._feedback = ""
	context.render(false)


func _select_weapon(id: String) -> void:
	_weapons[_unit] = id
	context._feedback = ""
	context.render(false)
