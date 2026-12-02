extends "res://scripts/screens/screen.gd"

const Strategy = preload("res://scripts/strategy.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Relics = preload("res://scripts/relic_catalog.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const Format = preload("res://scripts/ui_format.gd")


const CATALOGS := {"artefacts": "Artefacts", "armes": "Armes"}

var _catalog := "artefacts"
var _selected := {}


func refresh() -> void:
	context.shell.heading("Forge", "", "Académie", Fiche.FORGE)
	var body: VBoxContainer = context.shell.options
	context.workshop_controls.tabs(body, CATALOGS, _catalog, _select_catalog)
	var items: Dictionary = Relics.ARTIFACTS if _catalog == "artefacts" else Relics.WEAPONS
	var selected: String = _selected.get(_catalog, items.keys()[0])
	var spec: Dictionary = items[selected]
	var forged := game_world.forged_items()
	var recipe := context.workshop_controls.card(body, "Recette_" + selected, spec["name"]) as VBoxContainer
	recipe.add_child(Fiche.words(_item_details(spec), "caption", Fiche.SECONDARY))
	recipe.add_child(Fiche.words(context.workshop_controls.bonuses(spec["modifier"]), "body", Fiche.GREEN))
	if spec.has("research"):
		var research: String = spec["research"]
		action_button(recipe, "Recherche requise · " + String(Tech.TECHNOLOGIES[research]["name"]),
			_open_research.bind(research), false, true)
	if selected in forged:
		recipe.add_child(Fiche.words("Forgé", "body", Fiche.GREEN))
		recipe.add_child(Fiche.words("Coût de fabrication · " + Format.cost(spec["cost"]), "caption", Fiche.SECONDARY))
	else:
		context.workshop_controls.action(recipe, "Forger", ["forge", selected], game_world.forge_blocker.bind(selected), spec["cost"])
	recipe.add_child(Fiche.words(spec["description"]))
	body.add_child(Fiche.rule())
	for id: String in items:
		var caption: String = items[id]["name"]
		if id in forged:
			caption += " · Forgé"
		context.workshop_controls.choice(body, "Forge_" + id, caption, id == selected, _select_recipe.bind(id))
	_show_reserves(body)


func _show_reserves(body: VBoxContainer) -> void:
	var stock := context.workshop_controls.card(body, "ReserveEssences", "Réserve d’essences") as VBoxContainer
	for id: String in Tech.ESSENCES:
		var line := Fiche.fact(game_world.resource_name(id), "", Fiche.INK, Ui.RESOURCE_EMBLEMS[id])
		stock.add_child(line)
		var total := line.get_node("Valeur") as Label
		context.live_updates.append(func() -> void: total.text = Format.decimal(game_world.resources[id]))
	stock.add_child(Fiche.words("Affectez des habitants aux gisements de la vallée pour récolter des essences.", "caption", Fiche.SECONDARY))


func _select_catalog(id: String) -> void:
	_catalog = id
	context._feedback = ""
	context.render(false)


func _select_recipe(id: String) -> void:
	_selected[_catalog] = id
	context._feedback = ""
	context.render(false)


func _open_research(id: String) -> void:
	context.research.select_study(id)
	context.city.open_academy_detail("technologies")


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
