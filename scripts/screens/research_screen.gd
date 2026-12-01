extends "res://scripts/screens/screen.gd"

const Tech = preload("res://scripts/tech_catalog.gd")
const BRANCHES := {"militaire": "Militaire", "economie": "Économie"}
const Format = preload("res://scripts/ui_format.gd")


var _branch := "militaire"


func show_territorial(parent: VBoxContainer = null) -> void:
	var world: World = game_world
	var data := territory_data()
	var rate := Territory.research_rate(world, data)
	if parent == null:
		parent = context.shell.options
	parent.add_child(Ui.rule())
	var entry: VBoxContainer = context.shell.entry("Cartographie runique",
		"Les caravanes de vivres mettent 20 % de temps en moins. Les bourgs savants accélèrent l’étude.", "academie", parent)
	if data["surveyed"]:
		entry.add_child(Ui.label("Étude achevée", 14, Ui.MOSS))
	elif not data["research"].is_empty():
		var text := Ui.label("", 14, Ui.MOSS)
		entry.add_child(text)
		context.live_updates.append(func() -> void:
			text.text = "En cours · " + Format.duration(ceili(float(territory_data()["research"]["remaining"]) / rate)))
	else:
		context.shell.priced_action(entry, "Financer la recherche", Territory.RESEARCH_PRICE,
			ceili(Territory.RESEARCH_EFFORT / rate), ["territoire", "research"], func() -> String: return "", "")


func refresh() -> void:
	context.shell.heading("Recherches", "")
	context.city.workshop_navigation()
	var world: World = game_world
	var current := world.research_in_progress()
	if not current.is_empty():
		_research_progress(current)
	var branches := Ui.row(5)
	context.shell.options.add_child(branches)
	for id in BRANCHES:
		context.workshop_controls.tab(branches, BRANCHES[id], id == _branch, _select_branch.bind(id))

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
		row.add_child(Ui.label(Format.duration(spec["duration"]), 14, Ui.MUTED))
		card.add_child(Ui.label(context.workshop_controls.cost(world, spec["cost"]), 15, Ui.TEXT, false, true))
		var acquired := id in world.acquired_technologies()
		var running: bool = current.get("id") == id
		if acquired or running:
			state.text = "Acquise" if acquired else "En cours"
			continue
		var button = context.workshop_controls.action(card, "Rechercher", ["research", id], world.research_blocker.bind(id), spec["cost"])
		context.live_updates.append(func() -> void:
			state.text = "Verrouillée" if button.disabled else "Disponible"
			state.add_theme_color_override("font_color", Ui.MUTED if button.disabled else Ui.MOSS))


func _technology_card(id: String, spec: Dictionary) -> VBoxContainer:
	var node := Ui.stack(0)
	context.shell.options.add_child(node)
	var world: World = game_world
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
	var card = context.workshop_controls.card(node, "Recherche_" + id, spec["name"])
	card.add_child(Ui.label(spec["description"], 14, Ui.MUTED, false, true))
	for effect: Dictionary in spec.get("economic_effects", []):
		card.add_child(Ui.label("%s +%s %% en production" % [world.resource_name(effect["resource"]), effect["percent"]],
			15, Ui.MOSS, false, true))
	for effect: Dictionary in spec.get("military_effects", []):
		card.add_child(Ui.label(context.workshop_controls.bonuses(effect), 15, Ui.MOSS, false, true))
	return card


func _select_branch(id: String) -> void:
	if _branch != id:
		_branch = id
		context.render(false)


func _open_prerequisite(id: String) -> void:
	_select_branch(Tech.TECHNOLOGIES[id]["branch"])
	await context.get_tree().process_frame
	await context.get_tree().process_frame
	var card = context.shell.options.find_child("Recherche_" + id, true, false) as Control
	if card != null:
		context.shell.scroll.ensure_control_visible(card)


func _research_progress(job: Dictionary) -> void:
	var spec: Dictionary = Tech.TECHNOLOGIES[job["id"]]
	var card = context.workshop_controls.card(context.shell.options, "RechercheEnCours", spec["name"])
	var remaining := Ui.label("", 15, Ui.GOLD)
	card.add_child(remaining)
	var bar := Ui.progress_bar()
	bar.name = "ProgressionRecherche"
	bar.accessibility_name = "Progression de " + String(spec["name"])
	bar.max_value = int(job["end"]) - int(job["start"])
	card.add_child(bar)
	context.live_updates.append(func() -> void:
		var left := maxi(0, int(job["end"]) - game_world.now)
		remaining.text = "En cours · " + Format.duration(left) + " restantes"
		bar.value = bar.max_value - left)
