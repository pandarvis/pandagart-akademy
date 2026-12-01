extends RefCounted
## Recherches, forge et affectations de la cité depuis l’académie.

const Ui = preload("res://scripts/ui.gd")
const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Loadout = preload("res://scripts/army_loadout.gd")
const Stats = preload("res://scripts/army_stats.gd")
const Relics = preload("res://scripts/relic_catalog.gd")
const Tech = preload("res://scripts/tech_catalog.gd")

const SCREENS := {"technologies": "Recherches", "forge": "Forge", "armurerie": "Armurerie"}
const BRANCHES := {"militaire": "Militaire", "economie": "Économie"}
const BONUSES := {"attack": "Attaque", "defense": "Défense", "shield": "Bouclier", "initiative": "Initiative"}
const TARGETS := {"ligne": "Unités de ligne", "tireur": "Tireurs", "magique": "Unités magiques"}

var _host: Control
var _branch := "militaire"


func _init(host: Control) -> void:
	_host = host


func navigation() -> void:
	var row := Ui.row(5)
	_host._options.add_child(row)
	for id in SCREENS:
		_tab(row, SCREENS[id], _host.academy_mode == id, _host._choose_site.bind("academie", id))


func show_screen(id: String) -> void:
	_host._heading(SCREENS[id], "")
	navigation()
	match id:
		"technologies": _show_research()
		"forge": _show_forge()
		"armurerie": _show_armoury()


func _tab(parent: Container, title: String, active: bool, action: Callable) -> void:
	var button := Ui.button(title, active)
	button.add_theme_font_size_override("font_size", 15)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)


func _show_research() -> void:
	var world: World = _host.world
	var current := world.research_in_progress()
	if not current.is_empty():
		_research_progress(current)
	var branches := Ui.row(5)
	_host._options.add_child(branches)
	for id in BRANCHES:
		_tab(branches, BRANCHES[id], id == _branch, _select_branch.bind(id))

	for id: String in Tech.TECHNOLOGIES:
		var spec: Dictionary = Tech.TECHNOLOGIES[id]
		if spec["branch"] != _branch:
			continue
		var card := _technology_card(id, spec)
		var row := Ui.row(6)
		card.add_child(row)
		var state := Ui.label("", 15, Ui.MOSS)
		state.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(state)
		row.add_child(Ui.label(_host._duration(spec["duration"]), 14, Ui.MUTED))
		card.add_child(Ui.label(_cost(world, spec["cost"]), 15, Ui.TEXT, false, true))
		var acquired := id in world.acquired_technologies()
		var running: bool = current.get("id") == id
		if acquired or running:
			state.text = "Acquise" if acquired else "En cours"
			continue
		var button := _action(card, "Rechercher", ["research", id], world.research_blocker.bind(id), spec["cost"])
		_host._live_updates.append(func() -> void:
			state.text = "Verrouillée" if button.disabled else "Disponible"
			state.add_theme_color_override("font_color", Ui.MUTED if button.disabled else Ui.MOSS))


func _technology_card(id: String, spec: Dictionary) -> VBoxContainer:
	var node := Ui.stack(0)
	_host._options.add_child(node)
	var world: World = _host.world
	var missing := world.missing_research_prerequisites(id)
	# Chaque liaison ouvre la carte parente, y compris dans l’autre branche.
	for prerequisite: String in spec["prerequisites"]:
		var parent: Dictionary = Tech.TECHNOLOGIES[prerequisite]
		var title: String = parent["name"]
		if parent["branch"] != _branch:
			title += " · " + BRANCHES[parent["branch"]]
		var link := Ui.button("↳ " + title, false, "lock" if prerequisite in missing else "")
		link.add_theme_font_size_override("font_size", 14)
		link.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		link.alignment = HORIZONTAL_ALIGNMENT_LEFT
		link.accessibility_name = "Prérequis %s · %s" % ["manquant" if prerequisite in missing else "acquis", title]
		link.pressed.connect(_open_prerequisite.bind(prerequisite))
		node.add_child(link)
	var card := _card(node, "Recherche_" + id, spec["name"])
	card.add_child(Ui.label(spec["description"], 14, Ui.MUTED, false, true))
	for effect: Dictionary in spec.get("economic_effects", []):
		card.add_child(Ui.label("%s +%s %% en production" % [world.resource_name(effect["resource"]), effect["percent"]],
			15, Ui.MOSS, false, true))
	for effect: Dictionary in spec.get("military_effects", []):
		card.add_child(Ui.label(_bonuses(effect), 15, Ui.MOSS, false, true))
	return card


func _select_branch(id: String) -> void:
	if _branch != id:
		_branch = id
		_host._render(false)


func _open_prerequisite(id: String) -> void:
	_select_branch(Tech.TECHNOLOGIES[id]["branch"])
	await _host.get_tree().process_frame
	await _host.get_tree().process_frame
	var card := _host._options.find_child("Recherche_" + id, true, false) as Control
	if card != null:
		_host._scroll.ensure_control_visible(card)


func _research_progress(job: Dictionary) -> void:
	var spec: Dictionary = Tech.TECHNOLOGIES[job["id"]]
	var card := _card(_host._options, "RechercheEnCours", spec["name"])
	var remaining := Ui.label("", 15, Ui.GOLD)
	card.add_child(remaining)
	var bar := Ui.progress_bar()
	bar.name = "ProgressionRecherche"
	bar.accessibility_name = "Progression de " + String(spec["name"])
	bar.max_value = int(job["end"]) - int(job["start"])
	card.add_child(bar)
	_host._live_updates.append(func() -> void:
		var left := maxi(0, int(job["end"]) - _host.world.now)
		remaining.text = "En cours · " + _host._duration(left) + " restantes"
		bar.value = bar.max_value - left)


func _show_forge() -> void:
	var world: World = _host.world
	var stock := _card(_host._options, "ReserveEssences", "Réserve d’essences")
	stock.add_child(Ui.label("Affectez des habitants aux gisements de la vallée pour récolter des essences.",
		14, Ui.MUTED, false, true))
	for id: String in Tech.ESSENCES:
		var label := Ui.label("", 15, Ui.MUTED, false, true)
		stock.add_child(label)
		_host._live_updates.append(func() -> void:
			label.text = "%s · %s" % [world.resource_name(id), _host._decimal(world.resources[id])])
	var forged := world.forged_items()
	for kind in ["Artefacts", "Armes"]:
		_host._options.add_child(Ui.label(kind, 25, Ui.TEXT, true))
		var items: Dictionary = Relics.ARTIFACTS if kind == "Artefacts" else Relics.WEAPONS
		for id: String in items:
			var spec: Dictionary = items[id]
			var card := _card(_host._options, "Forge_" + id, spec["name"])
			card.add_child(Ui.label(_item_details(spec), 14, Ui.MOSS, false, true))
			card.add_child(Ui.label(_bonuses(spec["modifier"]), 15, Ui.TEXT, false, true))
			card.add_child(Ui.label(_cost(world, spec["cost"]), 15, Ui.GOLD, false, true))
			if id in forged:
				card.add_child(Ui.label("Forgé", 15, Ui.MOSS))
			else:
				_action(card, "Forger", ["forge", id], world.forge_blocker.bind(id), spec["cost"])


func _show_armoury() -> void:
	var world: World = _host.world
	var forged := world.forged_items()
	for unit: String in Strategy.UNITS:
		var card := _card(_host._options, "Arme_" + unit, Catalog.UNITS[unit]["name"])
		var current := Strategy.unit_weapon(world, unit)
		if Relics.WEAPONS.has(current):
			var equipped: Dictionary = Relics.WEAPONS[current]
			card.add_child(Ui.label("Arme affectée · " + String(equipped["name"]), 16, Ui.GOLD, false, true))
			card.add_child(Ui.label(_bonuses(equipped["modifier"]), 15, Ui.TEXT, false, true))
			_action(card, "Retirer l’arme", ["equip_weapon", unit, ""], Strategy.weapon_blocker.bind(world, unit, ""))
		var alternatives := false
		for id: String in Relics.WEAPONS:
			var spec: Dictionary = Relics.WEAPONS[id]
			if id == current or id not in forged or unit not in spec["units"]:
				continue
			alternatives = true
			card.add_child(Ui.label(_bonuses(spec["modifier"]), 15, Ui.TEXT, false, true))
			_action(card, "Équiper " + String(spec["name"]), ["equip_weapon", unit, id],
				Strategy.weapon_blocker.bind(world, unit, id))
		if current.is_empty() and not alternatives:
			card.add_child(Ui.label("Aucune arme compatible dans la réserve.", 15, Ui.MUTED, false, true))


func show_hero_equipment(parent: VBoxContainer, hero: String) -> void:
	var world: World = _host.world
	var current := Strategy.hero_artifact(world, hero)
	if Relics.ARTIFACTS.has(current):
		var card := _card(parent, "ArtefactPorte", Relics.ARTIFACTS[current]["name"])
		_artifact_comparison(card, hero, "", current)
		_action(card, "Retirer l’artefact", ["equip_artifact", hero, ""],
			Strategy.artifact_blocker.bind(world, hero, ""))
	else:
		parent.add_child(Ui.label("Aucun artefact porté", 18))
	var forged := world.forged_items()
	var faction: String = Catalog.HEROES[hero]["faction"]
	var alternatives := false
	for id: String in Relics.ARTIFACTS:
		var spec: Dictionary = Relics.ARTIFACTS[id]
		if id == current or id not in forged or spec.get("faction", faction) != faction:
			continue
		alternatives = true
		var card := _card(parent, "Artefact_" + id, spec["name"])
		_artifact_comparison(card, hero, current, id)
		_action(card, "Équiper " + String(spec["name"]), ["equip_artifact", hero, id],
			Strategy.artifact_blocker.bind(world, hero, id))
	if current.is_empty() and not alternatives:
		parent.add_child(Ui.label("Aucun artefact compatible dans la réserve.", 16, Ui.MUTED, false, true))


func _artifact_comparison(parent: VBoxContainer, hero: String, from: String, to: String) -> void:
	var context := Strategy.combat_context(_host.world, hero)
	var prior := Loadout.context_for([], [from], {}, {"hero": hero, "technologies": context["technologies"],
		"weapons": context["weapons"]})
	var next := Loadout.context_for([], [to], {}, {"hero": hero, "technologies": context["technologies"],
		"weapons": context["weapons"]})
	parent.add_child(Ui.label("Par combattant · %s" % ("sans → avec" if from.is_empty() else "actuel → après"),
		14, Ui.MUTED, false, true))
	var changed := false
	for unit: String in Catalog.UNITS:
		var before := Stats.effective_unit(unit, prior)
		var after := Stats.effective_unit(unit, next)
		var values := PackedStringArray()
		for key: String in BONUSES:
			if not is_equal_approx(before[key], after[key]):
				values.append("%s %s → %s" % [BONUSES[key], _host._decimal(before[key]), _host._decimal(after[key])])
		if not values.is_empty():
			changed = true
			parent.add_child(Ui.label(Catalog.UNITS[unit]["name"], 15, Ui.MOSS, false, true))
			parent.add_child(Ui.label(" · ".join(values), 15, Ui.TEXT, false, true))
	if not changed:
		parent.add_child(Ui.label("Mêmes statistiques.", 15, Ui.MUTED))


func _action(parent: VBoxContainer, caption: String, order: Array, blocker: Callable, price := {}) -> Button:
	var button := Ui.button(caption, true)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size.y = 48
	button.pressed.connect(_host._apply.bind(order))
	parent.add_child(button)
	var warning := Ui.label("", 14, Ui.ALERT)
	parent.add_child(warning)
	var update := func() -> void:
		warning.text = blocker.call()
		if warning.text == "Ressources insuffisantes." and not price.is_empty():
			var world: World = _host.world
			var missing := {}
			for id: String in price:
				var amount := float(price[id]) - float(world.resources[id])
				if amount > 0.000001:
					missing[id] = _host._decimal(ceilf(amount * 100.0 - 0.000001) / 100.0)
			warning.text = "À réunir · " + _cost(world, missing)
		Ui.single_line(warning)
		button.disabled = not warning.text.is_empty()
		warning.visible = button.disabled
	update.call()
	_host._live_updates.append(update)
	return button


func _card(parent: VBoxContainer, id: String, title: String) -> VBoxContainer:
	var panel := Ui.panel(Ui.box(Ui.PANEL, Ui.LINE, 10, 12, 9))
	panel.name = id
	parent.add_child(panel)
	var card := Ui.stack(5)
	panel.add_child(card)
	card.add_child(Ui.label(title, 24, Ui.TEXT, true, true))
	return card


func _cost(world: World, price: Dictionary) -> String:
	var parts := PackedStringArray()
	for id: String in price:
		parts.append("%s ×%s" % [world.resource_name(id), price[id]])
	return " · ".join(parts)


func _item_details(spec: Dictionary) -> String:
	var details := PackedStringArray([Relics.RARITIES[spec["rarity"]]])
	if spec.has("faction"):
		details.append(Catalog.FACTIONS[spec["faction"]]["name"])
	if spec.has("units"):
		var recruits := PackedStringArray()
		for unit: String in spec["units"]:
			if Strategy.UNITS.has(unit):
				recruits.append(Catalog.UNITS[unit]["name"])
		details.append("Aucun type recrutable en cité" if recruits.is_empty() else ", ".join(recruits))
	return " · ".join(details)


func _bonuses(modifier: Dictionary) -> String:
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
