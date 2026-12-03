extends "res://scripts/screens/screen.gd"

const Format = preload("res://scripts/ui_format.gd")
const ReportView = preload("res://scripts/screens/absence_report_view.gd")
const Report = preload("res://scripts/absence_report.gd")
const Tracker = preload("res://scripts/absence_tracker.gd")
const Strategy = preload("res://scripts/strategy.gd")
const AppVersion = preload("res://scripts/app_version.gd")
const CityBench = preload("res://scripts/city_bench.gd")
## Lot 6 : cinq touchers sur la version, en moins de BENCH_WINDOW ms, lancent le banc de mesure de la cité.
const BENCH_TAPS := 5
const BENCH_WINDOW := 4000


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
	context.shell.options.add_child(Fiche.words("Événements récents", "section"))
	var events := game_world.chronicle
	if not valley_renames.is_empty():
		events = valley_renames + events
		events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] > b["at"])
	if events.is_empty():
		context.shell.options.add_child(Fiche.words("Aucun événement récent.", "caption", Fiche.SECONDARY))
	for event in events:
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
		context.shell.options.add_child(Fiche.rule())
	var settings := Ui.row(8)
	context.shell.options.add_child(Fiche.words("Réglages", "section"))
	context.shell.options.add_child(settings)
	context.audio.add_settings_button(settings)
	var audio_settings := settings.get_child(-1) as Button
	if audio_settings != null:
		Fiche.style_button(audio_settings)
		audio_settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	context.feedback.add_launcher(settings)
	var reduce := CheckButton.new()
	reduce.name = "ReduireAnimations"
	reduce.text = "Réduire les animations"
	reduce.accessibility_name = reduce.text
	Fiche.style_button(reduce)
	reduce.set_pressed_no_signal(Ui.Motion.preferences.reduce_motion)
	context.shell.options.add_child(reduce)
	var vibrations := CheckButton.new()
	vibrations.name = "VibrationsRecompenses"
	vibrations.text = "Vibrations de récompense"
	vibrations.accessibility_name = vibrations.text
	Fiche.style_button(vibrations)
	vibrations.set_pressed_no_signal(Ui.Motion.preferences.vibrations)
	vibrations.disabled = Ui.Motion.Transition.reduced_by_system() or Ui.Motion.Transition.reduced_by_game()
	context.shell.options.add_child(vibrations)
	var version := Fiche.words("Version " + AppVersion.label(), "caption", Fiche.SECONDARY)
	version.name = "VersionJeu"
	_listen_bench_taps(version)
	context.shell.options.add_child(version)
	# Diagnostic en lecture seule : pourquoi la cité serait immobile sur cet appareil.
	var motion := Fiche.words(Ui.Motion.motion_status(), "caption", Fiche.SECONDARY)
	motion.name = "EtatAnimations"
	context.shell.options.add_child(motion)
	reduce.toggled.connect(func(value: bool) -> void:
		Ui.Motion.preferences.reduce_motion = value
		Ui.Motion.preferences.save()
		context.shell.refresh_motion_preference()
		vibrations.disabled = Ui.Motion.Transition.reduced_by_system() or Ui.Motion.Transition.reduced_by_game()
		motion.text = Ui.Motion.motion_status())
	vibrations.toggled.connect(func(value: bool) -> void:
		Ui.Motion.preferences.vibrations = value
		Ui.Motion.preferences.save())


## Réglage caché du lot 6 : cinq touchers rapprochés sur la version lancent le banc de mesure de la cité
## (city_bench.gd), au-dessus de la partie, sans rien changer à la sauvegarde. Le défilement des Réglages
## reste possible : la version laisse passer le geste.
func _listen_bench_taps(label: Label) -> void:
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	var taps: Array[int] = []
	label.gui_input.connect(func(event: InputEvent) -> void:
		# Un toucher iOS arrive aussi en clic émulé : seul le toucher (ou un vrai clic) compte.
		var tapped: bool = event is InputEventScreenTouch and event.pressed 			or event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT 				and event.device != InputEvent.DEVICE_ID_EMULATION
		if not tapped:
			return
		var now := Time.get_ticks_msec()
		taps.append(now)
		while not taps.is_empty() and now - taps[0] > BENCH_WINDOW:
			taps.pop_front()
		if taps.size() >= BENCH_TAPS:
			taps.clear()
			launch_city_bench())


## Lance le banc de mesure de la cité (un seul à la fois).
func launch_city_bench() -> CanvasLayer:
	if CityBench.running:
		return null
	return CityBench.launch(context.get_tree().root)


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
			valley_renames.push_front({"title": "Ville renommée",
				"detail": "La ville s’appelle désormais %s." % current, "at": timestamp})
	if valley_renames.size() > World.MAX_LOG:
		valley_renames.resize(World.MAX_LOG)
