extends "res://scripts/screens/screen.gd"

const Format = preload("res://scripts/ui_format.gd")
const ReportView = preload("res://scripts/screens/absence_report_view.gd")
const Report = preload("res://scripts/absence_report.gd")


var valley_renames: Array[Dictionary] = []
var report_view: ReportView


func mount_report() -> void:
	report_view = ReportView.new()
	context.add_child(report_view)
	report_view.refresh_invitations = _refresh_report_invitations
	report_view.action_requested.connect(_follow_report_action)
	report_view.dismissed.connect(_mark_report_read)


func present_pending_report() -> void:
	if context.resume_report.pending:
		context.resume_report.pending = false
		open_last_report()


func open_last_report() -> void:
	if not context.resume_report.last_report.is_empty():
		report_view.present(_refresh_report_invitations(context.resume_report.last_report))


func _refresh_report_invitations(report: Dictionary) -> Dictionary:
	if not context._remote_play:
		return report
	return Report.refresh_invitations(report, context.campaigns.wars, context.territory_seat(), context.campaigns._war_now())


func refresh() -> void:
	if context.goals.refresh():
		return
	context.shell.heading("Chronique", "%s · %s" % [context.capital_name(), game_world.city_stage()])
	context.goals.add_chronicle_links(context.shell.options)
	var latest: Dictionary = context.resume_report.last_report
	if not latest.is_empty():
		_add_report_card(latest)
		context.shell.options.add_child(Ui.rule())
	context.shell.options.add_child(Ui.label("Événements récents", 23, Ui.TEXT, true))
	var events := game_world.chronicle
	if not valley_renames.is_empty():
		events = valley_renames + events
		events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] > b["at"])
	if events.is_empty():
		context.shell.options.add_child(Ui.label("Aucun événement récent.", 14, Ui.MUTED))
	for event in events:
		var stamp := Time.get_datetime_dict_from_unix_time(int(event["at"]) + int(Time.get_time_zone_from_system()["bias"]) * 60)
		var date := "%02d/%02d · %02d:%02d" % [stamp["day"], stamp["month"], stamp["hour"], stamp["minute"]]
		var line := Ui.row(8)
		context.shell.options.add_child(line)
		line.add_child(Ui.icon("chronique", 17))
		var description := Ui.stack(2)
		description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(description)
		var title: String = "Fondation de " + context.capital_name() if World.is_foundation(event) else event["title"]
		description.add_child(Ui.label(title, 19, Ui.TEXT, true, true))
		description.add_child(Ui.label(event["detail"], 14, Ui.MUTED, false, true))
		line.add_child(Ui.label(date, 12, Ui.SOFT))
		context.shell.options.add_child(Ui.rule())
	context.audio.add_settings_button(context.shell.options)


func _add_report_card(report: Dictionary) -> void:
	var recap := Ui.panel(Ui.box(Color("#213934"), Color("#577a65"), 12, 12, 10))
	context.shell.options.add_child(recap)
	var receipt := Ui.stack(6)
	recap.add_child(receipt)
	receipt.add_child(Ui.label("Pendant votre absence", 25, Ui.TEXT, true, true))
	receipt.add_child(Ui.label("%s d’absence" % Format.duration(report["seconds"]), 14, Ui.MUTED))
	var sections: Array = report["sections"]
	if not sections.is_empty():
		var first: Dictionary = sections[0]["rows"][0]
		receipt.add_child(Ui.label(first["title"], 16, Ui.ALERT if sections[0]["id"] == "menaces" else Ui.TEXT, false, true))
	action_button(receipt, "Voir le bilan", open_last_report)


func _mark_report_read() -> void:
	context._recap_read = true
	context.shell.refresh_live()


func _follow_report_action(action: Dictionary) -> void:
	var target: String = action.get("target", "")
	match action["route"]:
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
		"battle", "expéditions":
			if World.EXPEDITIONS.has(target):
				context.expedition.selected_expedition = target
			context.navigate("expéditions")
		"caravan":
			context.navigate("territoires")
			context.valley_screen.open()
		"population", "stock":
			context._resource_open = "population" if action["route"] == "population" else target
			context.render(false)
		"market":
			context.navigate("marché")
		"objective":
			if context.has_method("open_daily_objective"):
				context.call("open_daily_objective", target)
		"cité":
			context.navigate("cité")


func note_valley_renames(atlas: Dictionary, timestamp: int) -> void:
	var previous: Dictionary = context._remote_territory.get("cities", {})
	for id in atlas["cities"]:
		var current: String = atlas["cities"][id]["name"]
		if previous.has(id) and previous[id]["name"] != current:
			valley_renames.push_front({"title": "Ville renommée",
				"detail": "La ville s’appelle désormais %s." % current, "at": timestamp})
	if valley_renames.size() > World.MAX_LOG:
		valley_renames.resize(World.MAX_LOG)
