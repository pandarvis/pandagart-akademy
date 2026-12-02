extends "res://scripts/screens/screen.gd"

const Tech = preload("res://scripts/tech_catalog.gd")
const BRANCHES := {"militaire": "Militaire", "economie": "Économie"}
const Format = preload("res://scripts/ui_format.gd")


var _branch := "militaire"
var _selected := {}


func show_territorial(parent: VBoxContainer = null, in_settlement := false) -> void:
	var world: World = game_world
	var data := territory_data()
	var rate := Territory.research_rate(world, data)
	if parent == null:
		parent = context.shell.options
	var paper: bool = in_settlement or context.shell.on_paper
	parent.add_child(Fiche.rule() if paper else Ui.rule())
	var entry: VBoxContainer = context.shell.entry("Cartographie runique",
		"Les caravanes de vivres mettent 20 % de temps en moins. Les bourgs savants accélèrent l’étude.", "academie", parent, paper)
	if data["surveyed"]:
		entry.add_child(Fiche.words("Étude achevée", "body", Fiche.GREEN) if paper else Ui.label("Étude achevée", 14, Ui.MOSS))
	elif not data["research"].is_empty():
		var text := Fiche.words("", "number", Fiche.GREEN) if paper else Ui.label("", 14, Ui.MOSS)
		if paper and not in_settlement:
			entry = context.shell.footer
			entry.show()
			entry.add_child(Fiche.rule())
		entry.add_child(text)
		context.live_updates.append(func() -> void:
			text.text = "En cours · " + Format.duration(ceili(float(territory_data()["research"].get("remaining", 0)) / rate)))
	elif in_settlement:
		context.shell.folio_action(entry, entry, "Financer la recherche", Territory.RESEARCH_PRICE,
			ceili(Territory.RESEARCH_EFFORT / rate), ["territoire", "research"], Callable(), "", false)
	else:
		context.shell.priced_action(entry, "Financer la recherche", Territory.RESEARCH_PRICE,
			ceili(Territory.RESEARCH_EFFORT / rate), ["territoire", "research"], func() -> String: return "", "")


func refresh() -> void:
	context.shell.heading("Recherches", "", "Académie", Fiche.ACADEMY)
	var body: VBoxContainer = context.shell.options
	context.workshop_controls.tabs(body, BRANCHES, _branch, _select_branch)
	var current := game_world.research_in_progress()
	var selected: String = _selected.get(_branch, "")
	if selected.is_empty():
		for id: String in Tech.TECHNOLOGIES:
			if Tech.TECHNOLOGIES[id]["branch"] == _branch:
				selected = id
				break
	_show_technology(body, selected, current)
	body.add_child(Fiche.rule())
	for id: String in Tech.TECHNOLOGIES:
		var spec: Dictionary = Tech.TECHNOLOGIES[id]
		if spec["branch"] != _branch:
			continue
		var choice := context.workshop_controls.choice(body, "Recherche_" + id, "", id == selected,
			_open_prerequisite.bind(id)) as Button
		context.live_updates.append(func() -> void:
			choice.text = "%s · %s" % [spec["name"], _technology_state(id, current)]
			choice.accessibility_name = choice.text)
	action_button(body, "Cartographie runique", context.city.open_academy_detail.bind("recherche"), false, true)


func _technology_state(id: String, current: Dictionary) -> String:
	if id in game_world.acquired_technologies():
		return "Acquise"
	if current.get("id") == id:
		return "En cours"
	return "Disponible" if game_world.research_blocker(id).is_empty() else "Verrouillée"


func _show_technology(body: VBoxContainer, id: String, current: Dictionary) -> void:
	var spec: Dictionary = Tech.TECHNOLOGIES[id]
	var card := context.workshop_controls.card(body, "Etude_" + id, spec["name"]) as VBoxContainer
	card.add_child(Fiche.words(spec["description"]))
	for effect: Dictionary in spec.get("economic_effects", []):
		card.add_child(Fiche.fact(game_world.resource_name(effect["resource"]) + " · production",
			"+%s %%" % effect["percent"], Fiche.GREEN))
	for effect: Dictionary in spec.get("military_effects", []):
		card.add_child(Fiche.words(context.workshop_controls.bonuses(effect), "body", Fiche.GREEN))
	var missing := game_world.missing_research_prerequisites(id)
	for prerequisite: String in spec["prerequisites"]:
		var parent: Dictionary = Tech.TECHNOLOGIES[prerequisite]
		var title: String = parent["name"]
		if parent["branch"] != _branch:
			title += " · " + BRANCHES[parent["branch"]]
		var state := "manquant" if prerequisite in missing else "acquis"
		var link := action_button(card, "↳ " + title, _open_prerequisite.bind(prerequisite), false, true)
		link.alignment = HORIZONTAL_ALIGNMENT_LEFT
		link.accessibility_name = "Prérequis %s · %s" % [state, title]
		if prerequisite in missing:
			link.icon = Ui.image("lock")
			link.add_theme_constant_override("icon_max_width", 18)
	if current.get("id") == id:
		context.shell.show_progress(context.shell.footer, "Étude en cours", current["start"], current["end"], "ProgressionRecherche")
	elif id in game_world.acquired_technologies():
		card.add_child(Fiche.words("Étude acquise", "body", Fiche.GREEN))
		card.add_child(Fiche.words("Coût de l’étude · " + Format.cost(spec["cost"]), "caption", Fiche.SECONDARY))
	else:
		context.workshop_controls.action(card, "Rechercher", ["research", id], game_world.research_blocker.bind(id),
			spec["cost"], spec["duration"])
	if not current.is_empty() and current.get("id") != id:
		var active: String = current["id"]
		action_button(card, "Suivre · " + String(Tech.TECHNOLOGIES[active]["name"]), _open_prerequisite.bind(active), false, true)


func _select_branch(id: String) -> void:
	_branch = id
	context._feedback = ""
	context.render(false)


func select_study(id: String) -> void:
	_branch = Tech.TECHNOLOGIES[id]["branch"]
	_selected[_branch] = id


func _open_prerequisite(id: String) -> void:
	select_study(id)
	context._feedback = ""
	context.render(false)
