extends "res://scripts/screens/screen.gd"

const Format = preload("res://scripts/ui_format.gd")
const ReportView = preload("res://scripts/screens/absence_report_view.gd")
const Report = preload("res://scripts/absence_report.gd")
const Tracker = preload("res://scripts/absence_tracker.gd")
const Strategy = preload("res://scripts/strategy.gd")


var valley_renames: Array[Dictionary] = []
var report_view: ReportView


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
	if game_world.jobs.has("construction") or not context.shell.action_reason(["upgrade"]).is_empty():
		return {}
	for section: Dictionary in sections:
		if section["id"] != "chantiers":
			continue
		for row: Dictionary in section["rows"]:
			var action: Dictionary = row["action"]
			var target: String = action["target"]
			if action["route"] == "construction" and game_world.upgrade_duration(target) > 0 \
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
	context.shell.heading("Chronique", "", "%s · %s" % [context.capital_name(), game_world.city_stage()],
		Ui.NAV_EMBLEMS["chronique"])
	var latest: Dictionary = context.resume_report.last_report
	if not latest.is_empty():
		_add_report_card(latest)
		context.shell.options.add_child(Fiche.rule())
	context.goals.add_chronicle_links(context.shell.options)
	# Quêtes scénarisées en cours : étape actuelle et ce qu’il faut faire (quests_screen.gd).
	context.quests.chronicle_section(context.shell.options)
	# Objectif des premières minutes, pour qui veut le lire : rien ne s’ouvre de lui-même.
	var lesson: String = context.tutorial.resume_action_label()
	if latest.is_empty() and not lesson.is_empty():
		var objective := Ui.row(8)
		objective.name = "ObjectifDuParcours"
		context.shell.options.add_child(objective)
		var words := Fiche.words("Prochain objectif · " + lesson, "caption", Fiche.SECONDARY)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		objective.add_child(words)
		action_button(objective, "Voir", context.tutorial.resume_action, false, true)
	context.shell.options.add_child(Fiche.chapter("Événements récents"))
	var events := game_world.chronicle
	if not valley_renames.is_empty():
		events = valley_renames + events
		events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] > b["at"])
	if events.is_empty():
		context.shell.options.add_child(Fiche.words("Aucun événement récent.", "caption", Fiche.SECONDARY))
	for i in events.size():
		var event: Dictionary = events[i]
		if i > 0:
			context.shell.options.add_child(Fiche.rule())
		var stamp := Time.get_datetime_dict_from_unix_time(int(event["at"]) + int(Time.get_time_zone_from_system()["bias"]) * 60)
		var date := "%02d/%02d · %02d:%02d" % [stamp["day"], stamp["month"], stamp["hour"], stamp["minute"]]
		var line := Ui.row(8)
		context.shell.options.add_child(line)
		line.add_child(Ui.texture_icon(Ui.NAV_EMBLEMS["chronique"], 23))
		var description := Ui.stack(2)
		description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(description)
		var title: String = "Fondation de " + context.capital_name() if World.is_foundation(event) else event["title"]
		description.add_child(Fiche.words(title, "section"))
		description.add_child(Fiche.words(event["detail"], "caption", Fiche.SECONDARY))
		var timestamp := Fiche.words(date, "caption", Fiche.SECONDARY)
		timestamp.autowrap_mode = TextServer.AUTOWRAP_OFF
		timestamp.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		line.add_child(timestamp)
	# Son, affichage, aide, retours et version : écran Réglages (bouton ⚙ du bandeau).


func _add_report_card(report: Dictionary) -> void:
	var recap := Ui.panel(Ui.parchment(18, 12))
	context.shell.options.add_child(recap)
	var receipt := Ui.stack(6)
	recap.add_child(receipt)
	receipt.add_child(Fiche.words("Pendant votre absence", "section"))
	receipt.add_child(Fiche.words("%s d’absence" % Format.duration(report["seconds"]), "caption"))
	var sections: Array = report["sections"]
	if not sections.is_empty():
		var section: Dictionary = sections[0]
		var rows: Array = section["rows"]
		receipt.add_child(Fiche.words(Report.prime_heading(rows.size()) if section["id"] == "objectifs" else rows[0]["title"]))
	action_button(receipt, "Voir le bilan d’absence", open_last_report, false, true)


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
			context.navigate("marché")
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


func note_valley_renames(atlas: Dictionary, timestamp: int) -> void:
	var previous: Dictionary = context._remote_territory.get("cities", {})
	for id in atlas["cities"]:
		var current: String = atlas["cities"][id]["name"]
		if previous.has(id) and previous[id]["name"] != current:
			# L’ancien nom dit à l’autre joueur quelle cité a changé (capitale ou bourg, les deux sièges).
			valley_renames.push_front({"title": "Ville renommée",
				"detail": "%s s’appelle désormais %s." % [previous[id]["name"], current], "at": timestamp})
	if valley_renames.size() > World.MAX_LOG:
		valley_renames.resize(World.MAX_LOG)
