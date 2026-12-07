extends "res://scripts/screens/screen.gd"
## Chronique : l’écran des quêtes (revue de Kévin du 2026-12-06). Deux sections, données par
## chronicle_quests.gd : « Quêtes des héros » (quête d’Agathe, héros d’un exploit, puis héros déjà obtenus,
## repliés) et « Quêtes du serveur » (objectifs du jour, quête de l’Académie, titre de Grand Maître, plus
## tard les quêtes-événements de la vallée). Une quête se touche pour aller à l’endroit utile.
## Le journal des événements n’est plus affiché : le joueur découvre ce qui s’est passé dans sa cité, sur
## sa carte et dans ses fiches. Le bilan d’absence reste inchangé ; ce script l’ouvre et suit ses actions.

const Format = preload("res://scripts/ui_format.gd")
const ReportView = preload("res://scripts/screens/absence_report_view.gd")
const Report = preload("res://scripts/absence_report.gd")
const Tracker = preload("res://scripts/absence_tracker.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Quests = preload("res://scripts/chronicle_quests.gd")
const Portraits = preload("res://scripts/hero_portraits.gd")


var report_view: ReportView
## Héros déjà obtenus dépliés (repliés par défaut).
var show_obtained := false


func mount_report() -> void:
	report_view = ReportView.new()
	report_view.add_help = context.tutorial.add_context_help.bind("chronicle", true)
	context.add_child(report_view)
	report_view.refresh_invitations = _refresh_report_invitations
	report_view.action_requested.connect(_follow_report_action)


func present_pending_report() -> void:
	if context.resume_report.pending:
		context.resume_report.pending = false
		open_last_report()


func open_last_report() -> void:
	if not context.resume_report.last_report.is_empty():
		var report := Report.refresh_saved_links(context.resume_report.last_report)
		var sections: Array = report["sections"]
		var lesson: String = context.tutorial.resume_action_label()
		if not lesson.is_empty() and (sections.is_empty() or sections[0]["id"] != "menaces"):
			report["recommendation"] = {"route": "iris", "label": lesson}
		elif report["recommendation"]["route"] in ["cité", "stock"]:
			var upgrade := _available_report_upgrade(sections)
			if not upgrade.is_empty():
				report["recommendation"] = upgrade
		report_view.present(_refresh_report_invitations(report))


func _available_report_upgrade(sections: Array) -> Dictionary:
	if not game_world.has_construction_capacity() or not context.shell.action_reason(["upgrade"]).is_empty():
		return {}
	for section: Dictionary in sections:
		if section["id"] != "chantiers":
			continue
		for row: Dictionary in section["rows"]:
			var action: Dictionary = row["action"]
			var target: String = action["target"]
			if action["route"] == "construction" and game_world.construction_at(target).is_empty() and game_world.upgrade_duration(target) > 0 \
					and game_world.building_level(target) < World.MAX_BUILDING_LEVEL \
					and game_world.can_afford(game_world.upgrade_cost(target)):
				var label: String = action["label"]
				label = "Relancer un chantier" if label == "Voir le chantier" else "Améliorer " + label.trim_prefix("Voir ")
				return action.merged({"label": label}, true)
	return {}


func _refresh_report_invitations(report: Dictionary) -> Dictionary:
	if not context._remote_play:
		return report
	return Report.refresh_invitations(report, context.campaigns.wars, context.territory_seat(), context.campaigns._war_now())


func refresh() -> void:
	if context.goals.refresh():
		return
	context.shell.heading("Chronique", "", "Quêtes des héros et du serveur", Ui.NAV_EMBLEMS["chronique"])
	var page: VBoxContainer = context.shell.options
	# Objectif des premières minutes, pour qui veut le lire : rien ne s’ouvre de lui-même.
	var lesson: String = context.tutorial.resume_action_label()
	if not lesson.is_empty():
		var objective := Ui.row(8)
		objective.name = "ObjectifDuParcours"
		page.add_child(objective)
		var words := Fiche.words("Prochain objectif · " + lesson, "caption", Fiche.SECONDARY)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		objective.add_child(words)
		action_button(objective, "Voir", context.tutorial.resume_action, false, true)
	_hero_section(page)
	_server_section(page)
	if not context.resume_report.last_report.is_empty():
		page.add_child(Fiche.rule())
		var again := destination_link(page, "Voir le bilan d’absence", open_last_report)
		again.name = "RevoirBilan"
	# Son, affichage, aide, retours et version : écran Réglages (bouton ⚙ du bandeau).


# --- Quêtes des héros ---------------------------------------------------------------------------------

func _hero_section(page: VBoxContainer) -> void:
	page.add_child(Fiche.chapter("Quêtes des héros", Fiche.RED))
	var section := Ui.stack(8)
	section.name = "QuetesDesHeros"
	page.add_child(section)
	var rows := Quests.hero_quests(game_world)
	for row: Dictionary in rows:
		_quest_card(section, row)
	if rows.is_empty():
		section.add_child(Fiche.words("Tous les héros de quête ont rejoint l’Académie.", "caption", Fiche.SECONDARY))
	var obtained := Quests.obtained_heroes(game_world)
	if obtained.is_empty():
		return
	var fold := Fiche.link("%s les héros déjà obtenus (%d)" % ["Replier" if show_obtained else "Voir", obtained.size()],
		_toggle_obtained, true)
	fold.name = "HerosObtenus"
	section.add_child(fold)
	if not show_obtained:
		return
	var list := Ui.stack(8)
	list.name = "ListeHerosObtenus"
	section.add_child(list)
	for row: Dictionary in obtained:
		_quest_card(list, row)


func _toggle_obtained() -> void:
	show_obtained = not show_obtained
	context.render(true)


# --- Quêtes du serveur --------------------------------------------------------------------------------

func _server_section(page: VBoxContainer) -> void:
	page.add_child(Fiche.chapter("Quêtes du serveur"))
	var section := Ui.stack(8)
	section.name = "QuetesDuServeur"
	page.add_child(section)
	for group: Dictionary in Quests.server_quests(game_world, context.territory_map(), context.territory_seat()):
		var heading := Fiche.words(group["title"], "caption", Fiche.SECONDARY)
		heading.name = "Groupe_" + String(group["id"])
		section.add_child(heading)
		for row: Dictionary in group["rows"]:
			_quest_card(section, row)


# --- Carte d’une quête --------------------------------------------------------------------------------

## Carte de quête : portrait (héros), titre, étape, but, état, progression et récompense. Toute la carte
## se touche et mène à l’endroit utile (route de chronicle_quests.gd).
func _quest_card(parent: Container, row: Dictionary) -> void:
	var ready: bool = row.get("ready", false)
	var card := Ui.panel(Ui.box(Color(Fiche.GREEN, 0.08) if ready else Fiche.CLEAR, Fiche.GREEN if ready else Fiche.RULE, 7))
	card.name = "Quete_" + String(row["id"])
	parent.add_child(card)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8 if side in ["top", "bottom"] else 10)
	card.add_child(margin)
	var line := Ui.row(10)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(line)
	var hero := String(row.get("hero", ""))
	if not hero.is_empty():
		var portrait := Portraits.icon(hero, 44)
		portrait.name = "PortraitQuete"
		portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		Portraits.set_grey(portrait, 0.0 if row.get("reveal", false) else 1.0)
		line.add_child(portrait)
	var text := Ui.stack(2)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(text)
	var spoken := PackedStringArray([row["title"]])
	text.add_child(Fiche.words(row["title"], "section"))
	if row.has("step"):
		text.add_child(Fiche.words("Étape · " + String(row["step"]), "caption", Fiche.SECONDARY))
		spoken.append("Étape " + String(row["step"]))
	var goal := Fiche.words(row["goal"], "caption", Fiche.GREEN if row["kind"] == "story" and row.has("step") else Fiche.INK)
	goal.name = "ConsigneQuete"
	goal.visible = not String(row["goal"]).is_empty() or row.has("due_at")
	text.add_child(goal)
	if goal.visible:
		spoken.append(row["goal"])
	if row.has("due_at"):
		var end := int(row["due_at"])
		var running := String(row["running"])
		goal.text = "%s : encore %s." % [running, Format.duration(maxi(0, end - game_world.now))]
		spoken[spoken.size() - 1] = goal.text
		context.live_updates.append(func() -> void:
			if is_instance_valid(goal):
				goal.text = "%s : encore %s." % [running, Format.duration(maxi(0, end - game_world.now))])
	if row.has("state"):
		var state := Fiche.words(row["state"], "caption", Fiche.GREEN if ready else Fiche.SECONDARY)
		state.name = "EtatQuete"
		text.add_child(state)
		spoken.append(row["state"])
	if row.has("target"):
		var count := "%d / %d" % [mini(int(row["value"]), int(row["target"])), int(row["target"])]
		var meter := Fiche.words(String(row.get("meter", count)), "caption", Fiche.SECONDARY)
		meter.name = "ProgressionQuete"
		text.add_child(meter)
		var bar := Ui.progress_bar()
		bar.max_value = int(row["target"])
		bar.value = int(row["value"])
		Fiche.style_progress(bar)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text.add_child(bar)
		spoken.append("Progression " + meter.text)
	if row.has("reward"):
		text.add_child(Fiche.words("Récompense · " + String(row["reward"]), "caption", Fiche.GREEN))
		spoken.append("Récompense " + String(row["reward"]))
	var arrow := Ui.texture_icon(Ui.image("arrow"), 14)
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arrow.modulate = Fiche.GREEN
	line.add_child(arrow)
	# Le bouton couvre la carte (dernier enfant du PanelContainer) : un toucher n’importe où l’ouvre.
	var touch := Button.new()
	touch.name = "OuvrirQuete"
	touch.flat = true
	touch.focus_mode = Control.FOCUS_ALL
	Ui.button_surfaces(touch, Ui.box(Fiche.CLEAR), Ui.box(Color(Fiche.SOFT, 0.55), Fiche.CLEAR, 7))
	touch.add_theme_stylebox_override("focus", Ui.box(Fiche.CLEAR, Color("#836234"), 7, 0, 0, 2))
	touch.accessibility_name = ". ".join(spoken) + ". " + _route_caption(row)
	touch.pressed.connect(open_quest.bind(row))
	card.add_child(touch)
	for child in card.find_children("*", "Control", true, false):
		if child != touch:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE


func _route_caption(row: Dictionary) -> String:
	match row["route"]:
		"academie": return "Ouvrir la fiche de l’Académie"
		"bourg": return "Ouvrir la fiche du bourg"
		"hero": return "Ouvrir la fiche du héros"
		"progress": return "Voir le chemin vers le titre"
	return "Voir l’objectif"


## Va à l’endroit utile d’une quête : fiche de l’Académie, du héros ou du bourg, objectifs du jour.
func open_quest(row: Dictionary) -> void:
	var target := String(row.get("target_id", ""))
	match row["route"]:
		"academie":
			context.city.visit_site("academie")
		"hero":
			context.heroes.open_hero(target)
		"bourg":
			context.caravan.open_bourg(target)
		"daily":
			context.goals.open_daily(target)
		"progress":
			context.goals.open_progress()


# --- Bilan d’absence ----------------------------------------------------------------------------------
func _follow_report_action(action: Dictionary) -> void:
	var target: String = action.get("target", "")
	match action["route"]:
		"iris":
			context.tutorial.resume_action()
		"bourg":
			context.caravan.open_bourg(target)
		"tile":
			context.map.focus_cell_details(target)
		"campaign":
			context.campaigns._open_campaigns(target if context.campaigns.wars.has(target) else "")
		"diplomatie":
			context.diplomacy.open(action)
		"construction":
			context.city.visit_site("academie" if target.is_empty() else target)
		"research":
			context.city.visit_site("academie", "technologies")
		"survey":
			context.city.visit_site("academie", "recherche")
		"training":
			context.city.visit_site("academie", "bâtiment" if target.is_empty() else target)
		"battle_result":
			_open_battle_result(action)
		"battle", "expéditions":
			# « battle » vient des bilans enregistrés avant le lien vers le résultat.
			if World.EXPEDITIONS.has(target):
				context.expedition.selected_expedition = target
			context.navigate("expéditions")
		"caravan":
			context.navigate("territoires")
			context.valley_screen.open()
		"population":
			context.shell.close_reserve()
			context._resource_open = "population"
			context.render(false)
		"stock":
			if context.settlement.is_open():
				context.dismiss_details()
			context.shell.select_reserve(target, false)
		"market":
			context.market.open_routes()
		"objective":
			context.goals.open_daily(target, action.get("earned_id", ""))
		"cité":
			context.navigate("cité")


func _open_battle_result(action: Dictionary) -> void:
	var site: String = action["target"]
	var at := int(action["at"])
	# Les bilans sauvegardés avant ce lien ne conservaient pas la date du combat.
	if at < 0:
		for event: Dictionary in game_world.chronicle:
			if (event["category"] == "combat" and event["title"] == action["title"]
					and Report.battle_casualties(event["detail"]) == action["detail"]):
				if at >= 0:
					at = -1
					break
				at = int(event["at"])
	var current := Tracker.battle_result(Strategy.battle(game_world))
	if at >= 0 and current.get("at") == at and current.get("site") == site:
		context.navigate("expéditions")
		context._resource_open = ""
		context.campaigns.clear_view()
		context.expedition.selected_expedition = site
		context.render(false)
		return
	var saved := Tracker.last_battle_result(game_world)
	var result: Dictionary = action.get("result", {})
	if at >= 0 and saved.get("at") == at and saved.get("site") == site:
		result = saved
	report_view.present_battle_result(action["title"], action["detail"], result)


