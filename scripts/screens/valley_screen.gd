extends "res://scripts/screens/screen.gd"
## La vallée vue de la carte des territoires : l’autre cité, le projet de la semaine, les caravanes et
## l’activité de la vallée. Un seul monde : aucun choix de mode ni formulaire de connexion, chaque
## iPhone est relié à sa cité par le déploiement du Mac mini (scripts/valley_link.gd).
##
## L’écran d’attente « La vallée est hors de portée » couvre la partie tant que le serveur ne répond
## pas : au lancement avant le premier état reçu, puis en pleine partie après une coupure prolongée
## (game.gd). La session retente seule ; la partie reprend dès que le serveur répond.

const HexMap = preload("res://scripts/territory_map.gd")
const WarMap = preload("res://scripts/war_map.gd")
const Report = preload("res://scripts/absence_report.gd")
const Project = preload("res://scripts/valley_project.gd")
const Activity = preload("res://scripts/valley_activity.gd")
const Format = preload("res://scripts/ui_format.gd")
const SafeArea = preload("res://scripts/safe_area.gd")
const Link = preload("res://scripts/valley_link.gd")
const WAIT_SEAL = preload("res://assets/titre/sceau-lanterne.svg")
const Flight = preload("res://scripts/tutorial/title_flight.gd")
const ACTIVITY_LIMIT := 4
## Entrée des Réglages vers cette fiche (contenu de la vallée, jamais un choix de mode).
const ENTRY := "Voir l’autre cité et les caravanes"
const TIMEOUT_HELP := "Vérifiez que le Mac mini est éveillé et que Pandagart est autorisé à accéder au réseau local."
const WAIT_TITLE := "La vallée est hors de portée"
const WAIT_CONNECTING := "Connexion à la vallée…"
const WAIT_HELP := "Revenez à portée du Wi-Fi de la maison : la partie reprend toute seule dès que le serveur répond."
const WAIT_RETRY := "Réessayer maintenant"
const REFUSED_HELP := "Si le refus persiste, relancez le déploiement sur le Mac mini."

var opened := false:
	set(value):
		if value and not opened:
			_activity_before_visit = _seen_activity.duplicate()
			_activity_page = -1
		opened = value
var _seen_activity: Array = []
var _activity_before_visit: Array = []
var _activity_profile := ""
var _activity_page := -1
var _connection_timed_out := false
var _wait_overlay: Control
var _wait_margin: MarginContainer
var _wait_title: Label
var _wait_body: Label
var _wait_status: Label
var _wait_timeout: Label
var _wait_retry: Button
var _wait_ticker: Timer
var _wait_camera: Flight.Director
var _wait_city_parent: Node


func open_elsewhere() -> void:
	if is_instance_valid(context.settings) and context.settings.is_open():
		context.settings.close()
	if context.view != "territoires":
		context.navigate("territoires")
	open()


func open() -> void:
	context.map.selected_cell = ""
	context.caravan.opened = false
	opened = true
	context.render(false)


func refresh() -> void:
	var connected := session.state == "connected"
	context.shell.heading("La vallée",
		"Cité %s · votre progression est enregistrée sur le serveur." % context._valley_seat if connected
		else "Cité %s · le serveur de la maison est hors de portée." % context._valley_seat,
		"Cité %s" % context._valley_seat, Ui.NAV_EMBLEMS["territoires"])
	if context._remote_play and _activity_page >= 0:
		_show_activity_page()
		return
	context.shell.options.add_child(Fiche.words("En ligne" if connected else "Hors ligne", "body", Fiche.GREEN if connected else Fiche.RED))
	if session.state in ["connecting", "retrying"]:
		context.shell.options.add_child(Fiche.words("Reconnexion en cours…", "caption", Fiche.SECONDARY))
	if not session.message.is_empty() and session.state != "retrying":
		context.shell.options.add_child(Fiche.words(session.message, "caption", Fiche.RED))
	if _connection_timed_out:
		context.shell.options.add_child(Fiche.words(TIMEOUT_HELP, "caption", Fiche.SECONDARY))
	if context._remote_play and connected:
		var presence := "En ligne" if context._ally_summary.get("online", false) else "Hors ligne"
		var capital = context.caravan.ally_capital()
		context.shell.entry(context.caravan.city_name(capital), "%s · Académie niveau %s" % [presence, context._ally_summary.get("level", 1)], "academie")
	if context._remote_play:
		var threats := Ui.stack(5)
		context.shell.options.add_child(threats)
		context.live_updates.append(_update_ally_threats.bind(threats, {}))
		_show_project()
		var message = context.caravan._caravan_feedback_text()
		if message.is_empty() and context.caravan._caravan_result.get("ok", false):
			context.shell.options.add_child(Fiche.words("Envoi confirmé", "caption", Fiche.GREEN))
		context.caravan.add_send_button(context.shell.options)
		if not message.is_empty():
			context.shell.options.add_child(Fiche.words(message, "caption", Fiche.SECONDARY if context.caravan._caravan_waiting else Fiche.RED))
		_show_ally_activity()
		context.caravan._show_caravans()
	else:
		context.shell.options.add_child(Fiche.words("La vallée s’ouvre dès que cet appareil rejoint sa cité sur le serveur de la maison.",
			"caption", Fiche.SECONDARY))
	var back := Fiche.button("Retour aux territoires")
	back.pressed.connect(func() -> void:
		opened = false
		context.render(false))
	context.shell.options.add_child(back)


func fit_safe_area() -> void:
	if waiting_visible():
		SafeArea.apply(_wait_margin, context.safe_insets)


# --- Écran d’attente -------------------------------------------------------------------------------

func waiting_visible() -> bool:
	return is_instance_valid(_wait_overlay)


## Couvre la partie : cité 3D voilée, carte de parchemin, état de la connexion. Sans
## liaison, le même écran explique comment relier l’iPhone (aucun essai de connexion).
func show_waiting() -> void:
	if waiting_visible():
		note_connection_status()
		return
	_wait_overlay = Control.new()
	_wait_overlay.name = "AttenteVallee"
	_wait_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	context.add_child(_wait_overlay)
	_wait_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Même scène qu’en jeu, y compris si elle était rangée pendant la consultation de la carte.
	var stage: Flight.CityStage = context.city.stage if is_instance_valid(context.city.stage) else context.city.parked_stage
	if is_instance_valid(stage):
		_wait_city_parent = context.shell.parking() if stage == context.city.parked_stage else stage.get_parent()
		if stage.get_parent() != _wait_city_parent:
			stage.reparent(_wait_city_parent, false)
		if context._remote_play and stage.populate(context.world, context.city.production_factor()):
			stage.synchronize()
		stage.reparent(_wait_overlay, false)
		stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_wait_camera = Flight.Director.new(stage, true)
		stage.add_child(_wait_camera)
	var veil := ColorRect.new()
	veil.color = Color("#08141852")
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wait_overlay.add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wait_margin = MarginContainer.new()
	_wait_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wait_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wait_overlay.add_child(_wait_margin)
	fit_safe_area()
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wait_margin.add_child(center)
	var column := Ui.stack(14)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(column)
	# La lanterne du titre veille au-dessus de la carte, sur le fond voilé.
	var seal := Ui.texture_icon(WAIT_SEAL, 0)
	seal.name = "LanterneAttente"
	seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	seal.custom_minimum_size = Vector2(320, 76)
	column.add_child(seal)
	var paper := Ui.panel(Ui.parchment(26, 24))
	paper.name = "CarteAttente"
	paper.custom_minimum_size.x = minf(360.0, maxf(240.0, context.size.x - 40.0)) if context.size.x > 0.0 else 340.0
	column.add_child(paper)
	var layout := Ui.stack(10)
	paper.add_child(layout)
	_wait_title = Fiche.words("", "title")
	_wait_title.name = "TitreAttente"
	_wait_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(_wait_title)
	layout.add_child(Fiche.rule())
	var unlinked: bool = context.launch_mode.get("kind", "") == Link.UNLINKED
	_wait_body = Fiche.words(Link.UNLINKED_HELP if unlinked else _waiting_body(false))
	_wait_body.name = "TexteAttente"
	_wait_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(_wait_body)
	_wait_status = Fiche.words("", "caption", Fiche.SECONDARY)
	_wait_status.name = "EtatAttente"
	_wait_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(_wait_status)
	_wait_timeout = Fiche.words(TIMEOUT_HELP, "caption", Fiche.SECONDARY)
	_wait_timeout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(_wait_timeout)
	if not unlinked:
		_wait_retry = Fiche.button(WAIT_RETRY)
		_wait_retry.name = "ReessayerVallee"
		_wait_retry.pressed.connect(retry_now)
		layout.add_child(_wait_retry)
	# Le compte à rebours du prochain essai se met à jour chaque seconde.
	_wait_ticker = Timer.new()
	_wait_ticker.wait_time = 1.0
	_wait_ticker.timeout.connect(note_connection_status)
	_wait_overlay.add_child(_wait_ticker)
	_wait_ticker.start()
	note_connection_status()
	if is_instance_valid(_wait_retry) and context.get_viewport().gui_get_focus_owner() == null:
		_wait_retry.grab_focus.call_deferred()


## La cité attendue ; hors de portée, la consigne : revenir au Wi-Fi de la maison.
func _waiting_body(out_of_reach: bool) -> String:
	var city: String = session.city_name()
	var seat: int = session.requested_seat()
	var owner := city if not city.is_empty() else ("Votre cité (Cité %s)" % seat if seat in [1, 2] else "Votre cité")
	var waiting := "%s vous attend sur le serveur de la maison." % owner
	return waiting + " " + WAIT_HELP if out_of_reach else waiting


func close_waiting() -> void:
	if waiting_visible():
		if is_instance_valid(_wait_camera):
			var stage := _wait_camera.stage
			_wait_camera.release()
			_wait_camera.queue_free()
			stage.reparent(_wait_city_parent, false)
			stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		context.remove_child(_wait_overlay)
		_wait_overlay.queue_free()
	_wait_camera = null
	_wait_city_parent = null
	_wait_overlay = null
	_wait_margin = null
	_wait_title = null
	_wait_body = null
	_wait_status = null
	_wait_timeout = null
	_wait_retry = null
	_wait_ticker = null


func note_connection_status() -> void:
	if session.state in ["retrying", "connected"]:
		_connection_timed_out = session.state == "retrying"
	if not waiting_visible():
		return
	if context.launch_mode.get("kind", "") == Link.UNLINKED:
		_wait_title.text = Link.UNLINKED_TITLE
		_wait_status.hide()
		_wait_timeout.hide()
		return
	var status := ""
	match session.state:
		"connecting", "idle":
			_wait_title.text = WAIT_CONNECTING if not _connection_timed_out else WAIT_TITLE
			status = "Connexion en cours…"
		"retrying":
			_wait_title.text = WAIT_TITLE
			var seconds := ceili(maxi(0, session._retry_at - Time.get_ticks_msec()) / 1000.0)
			status = "Nouvel essai dans %d s…" % seconds if seconds > 0 else "Nouvel essai…"
		"failed":
			_wait_title.text = WAIT_TITLE
			status = session.message + ("\n" + REFUSED_HELP if not session.message.is_empty() else REFUSED_HELP)
		"paused":
			_wait_title.text = WAIT_TITLE
			status = "En pause."
		"connected":
			_wait_title.text = WAIT_CONNECTING
			status = ""
	_wait_status.text = status
	_wait_body.text = _waiting_body(_wait_title.text == WAIT_TITLE and session.state != "failed")
	_wait_status.visible = not status.is_empty()
	_wait_status.add_theme_color_override("font_color", Fiche.RED if session.state == "failed" else Fiche.SECONDARY)
	_wait_timeout.visible = _connection_timed_out or session.state == "failed"


## « Réessayer maintenant » (et l’essai automatique après un refus) : la session repart du premier délai.
func retry_now() -> void:
	session.retry_connection()
	note_connection_status()


func _update_ally_threats(parent: VBoxContainer, controls: Dictionary) -> void:
	var places := {}
	var wars: Dictionary = context.campaigns.wars
	for war: Dictionary in wars.values():
		places[war["target"]] = context.campaigns.war_place(war["target"])
	var rows := Report.ally_threats(wars, places, context.territory_seat(), context.campaigns._war_now())
	var actions := rows.map(func(row: Dictionary) -> Dictionary: return row["action"])
	if actions != controls.get("actions", []):
		for child in parent.get_children():
			child.free()
		controls["actions"] = actions
		controls["labels"] = []
		for row: Dictionary in rows:
			var card := Ui.panel(Ui.box(Fiche.CLEAR, Fiche.RED, 7, 9, 6))
			parent.add_child(card)
			var content := Ui.stack(4)
			card.add_child(content)
			var alert := Fiche.words("", "body", Fiche.RED)
			content.add_child(alert)
			var detail := Fiche.words("", "caption", Fiche.SECONDARY)
			content.add_child(detail)
			controls["labels"].append([alert, detail])
			action_button(content, row["action"]["label"], context.campaigns._open_campaigns.bind(row["action"]["target"]), false, true)
		context.shell.queue_sheet_fit(context.shell.scroll.scroll_vertical)
	for i in rows.size():
		controls["labels"][i][0].text = rows[i]["title"]
		controls["labels"][i][1].text = rows[i]["detail"]
		controls["labels"][i][1].visible = not rows[i]["detail"].is_empty()


func _show_project() -> void:
	var project: Dictionary = context._ally_summary.get("project", {})
	if project.is_empty():
		return
	var card := Ui.panel(Ui.box(Fiche.CLEAR, Fiche.RULE, 7, 10, 7))
	context.shell.options.add_child(card)
	var content := Ui.stack(4)
	card.add_child(content)
	content.add_child(Fiche.words("Projet de la semaine", "section", Fiche.GREEN))
	content.add_child(Fiche.words(Project.TITLE))
	var contributions: Dictionary = project["contributions"]
	var status := Fiche.words("", "caption", Fiche.SECONDARY)
	content.add_child(status)
	if contributions.size() == 2:
		status.text = "Projet accompli · Une mention dans vos deux chroniques."
	else:
		context.live_updates.append(func() -> void:
			status.text = "Facultatif · Fin dans %s" % Format.duration(int(project["ends_at"]) - context.campaigns._war_now()))
	var seat: String = context.territory_seat()
	for player in [str(3 - int(seat)), seat]:
		var city: String = context.capital_name() if player == seat else context.caravan.city_name(context.caravan.ally_capital())
		var contribution: Dictionary = contributions.get(player, {})
		if contribution.is_empty():
			content.add_child(Fiche.words(city + " · Geste à accomplir", "caption", Fiche.SECONDARY))
		else:
			var stamp := Time.get_datetime_dict_from_unix_time(int(contribution["at"]) + int(Time.get_time_zone_from_system()["bias"]) * 60)
			content.add_child(Fiche.words("%s · %02d/%02d à %02d h %02d" % [city, stamp["day"], stamp["month"], stamp["hour"], stamp["minute"]], "caption", Fiche.GREEN))
			content.add_child(Fiche.words(contribution["text"], "caption"))
	if contributions.size() < 2:
		content.add_child(Fiche.words("Chaque cité peut livrer au moins %s repas à un bourg de l’autre cité ou mener une expédition commune à la victoire."
			% Format.grouped(Project.SUPPLY_MIN), "caption", Fiche.SECONDARY))


func _show_ally_activity() -> void:
	context.shell.options.add_child(Fiche.words("Depuis votre dernière visite", "section"))
	var summary := Fiche.words("", "caption", Fiche.SECONDARY)
	context.shell.options.add_child(summary)
	var links := Ui.stack(4)
	context.shell.options.add_child(links)
	context.live_updates.append(_update_ally_activity.bind(summary, links, []))
	action_button(context.shell.options, "Voir l’activité de la vallée", _set_activity_page.bind(0), false, true)
	_track_activity_visit(summary)


func _track_activity_visit(control: Control) -> void:
	var sheet: Control = context.shell.sheet
	var finish_visit := func() -> void:
		if context.view != "territoires":
			_activity_page = -1
			_activity_before_visit = _seen_activity.duplicate()
	# Le support logique se ferme immédiatement, même si la surface finit son animation.
	sheet.visibility_changed.connect(finish_visit)
	control.tree_exiting.connect(func() -> void:
		finish_visit.call()
		if is_instance_valid(sheet) and sheet.visibility_changed.is_connected(finish_visit):
			sheet.visibility_changed.disconnect(finish_visit))


func _update_ally_activity(summary: Label, links: VBoxContainer, targets: Array) -> void:
	if session.state != "connected":
		summary.text = "Les nouvelles de l’autre cité seront actualisées à la reconnexion."
		return
	_load_seen_activity()
	var activity := _ally_activity()
	var unread := activity.filter(func(item: Dictionary) -> bool: return not _activity_before_visit.has(item["key"]))
	var preview := unread.slice(0, ACTIVITY_LIMIT)
	var lines := PackedStringArray()
	var bourgs: Array = []
	for item: Dictionary in preview:
		lines.append("• " + item["text"])
		var bourg: String = item.get("bourg", "")
		if context._remote_territory["cities"].has(bourg) and not bourgs.has(bourg):
			bourgs.append(bourg)
	var more := unread.size() - preview.size()
	if more > 0:
		lines.append("… et %s de plus." % more)
	summary.text = "Aucune nouvelle activité de l’autre cité." if lines.is_empty() else "\n".join(lines)
	if targets != bourgs:
		for child in links.get_children():
			child.free()
		targets.assign(bourgs)
		for bourg: String in bourgs:
			action_button(links, "Ouvrir le bourg · " + context.caravan.city_name(bourg), context.caravan.open_bourg.bind(bourg), false, true)
	_mark_activity_read(preview, activity)


func _set_activity_page(page: int) -> void:
	_activity_page = page
	if page < 0:
		_activity_before_visit = _seen_activity.duplicate()
	context.render(false)


func _show_activity_page() -> void:
	var parent: VBoxContainer = context.shell.options
	_track_activity_visit(parent)
	parent.add_child(Fiche.words("Activité de la vallée", "section"))
	_load_seen_activity()
	var activity := _ally_activity()
	_activity_page = mini(_activity_page, maxi(0, ceili(activity.size() / float(ACTIVITY_LIMIT)) - 1))
	var start := _activity_page * ACTIVITY_LIMIT
	var page := activity.slice(start, start + ACTIVITY_LIMIT)
	if page.is_empty():
		parent.add_child(Fiche.words("Aucune activité de l’autre cité.", "caption", Fiche.SECONDARY))
	for row: Dictionary in page:
		parent.add_child(Fiche.words(row["text"]))
		var bourg: String = row.get("bourg", "")
		if context._remote_territory["cities"].has(bourg):
			action_button(parent, "Ouvrir le bourg", context.caravan.open_bourg.bind(bourg), false, true)
		parent.add_child(Fiche.rule())
	if start + ACTIVITY_LIMIT < activity.size():
		action_button(parent, "Activité plus ancienne", _set_activity_page.bind(_activity_page + 1), false, true)
	if _activity_page > 0:
		action_button(parent, "Activité plus récente", _set_activity_page.bind(_activity_page - 1), false, true)
	action_button(parent, "Retour à votre vallée", _set_activity_page.bind(-1), false, true)
	_mark_activity_read(page, activity)


func _mark_activity_read(visible_rows: Array, activity: Array) -> void:
	var retained := activity.map(func(item: Dictionary) -> String: return item["key"])
	var seen := _seen_activity.filter(func(key: String) -> bool: return retained.has(key))
	for item: Dictionary in visible_rows:
		if not seen.has(item["key"]):
			seen.append(item["key"])
	if seen != _seen_activity:
		_seen_activity = seen
		if not _activity_profile.is_empty():
			var config := ConfigFile.new()
			config.set_value("vallee", "profil", _activity_profile)
			config.set_value("vallee", "activite_lue", _seen_activity)
			config.save(session.connection_path + ".activity")


func _load_seen_activity() -> void:
	if not _activity_profile.is_empty() or session.connection_path.is_empty():
		return
	var profile := ConfigFile.new()
	if profile.load(session.connection_path) != OK:
		return
	var device := String(profile.get_value("vallee", "device", ""))
	if device.is_empty():
		return
	_activity_profile = "%s:%s/%s/%s" % [profile.get_value("vallee", "address", ""),
		profile.get_value("vallee", "port", 0), context.territory_seat(), device]
	var config := ConfigFile.new()
	if config.load(session.connection_path + ".activity") == OK and config.get_value("vallee", "profil", "") == _activity_profile:
		var seen: Variant = config.get_value("vallee", "activite_lue", [])
		if seen is Array:
			for key in seen:
				if key is String:
					_seen_activity.append(key)
				elif key is Dictionary:
					_seen_activity.append(_activity_key(key))
			_activity_before_visit = _seen_activity.duplicate()


func _activity_key(event: Dictionary) -> String:
	var delivery: Dictionary = event.get("delivery", {})
	if delivery.has("request_id"):
		return "delivery/" + Activity.delivery_key(delivery)
	return "%s/%s/%s/%s/%s" % [event["category"], int(event["at"]), event["title"], event["detail"], event.get("war_id", "")]


func _ally_activity() -> Array:
	var seat: String = context.territory_seat()
	var cities: Dictionary = context._remote_territory["cities"]
	var city_seats := {}
	for city: Dictionary in cities.values():
		city_seats[city["name"]] = city["seat"]
	var ally_name: String = context.caravan.city_name(context.caravan.ally_capital())
	var ally_origin: String = context.caravan.CARAVAN_DELIVERY_PREFIX + ally_name
	var invitations := {}
	var joined_invitations := {}
	for campaign: Dictionary in context.campaigns.wars.values():
		var invited: String = campaign.get("invited", "")
		if invited.is_empty():
			continue
		var target := HexMap.title(campaign["target"])
		var expires_at: int = campaign.get("expires_at", 0)
		if campaign.get("result", {}).get("outcome") == "expired":
			expires_at = int(campaign["finished_at"])
		if expires_at > 0:
			if not invitations.has(target):
				invitations[target] = {}
			invitations[target][expires_at - WarMap.INVITATION_SECONDS] = invited
		elif not joined_invitations.has(target):
			joined_invitations[target] = invited
		elif joined_invitations[target] != invited:
			joined_invitations[target] = ""
	var activity: Array = []
	var keys := {}
	var departures := {}
	var published: Array = context._ally_summary.get("activity", [])
	for entry: Dictionary in game_world.chronicle + published:
		var key := _activity_key(entry)
		if keys.has(key):
			continue
		var title: String = entry["title"]
		var detail: String = entry["detail"]
		var payload: Dictionary = entry.get("delivery", {})
		var text := ""
		var bourg := ""
		if not payload.is_empty():
			if str(int(payload["to_seat"])) == seat:
				text = Activity.delivery_text(entry, cities)
				if Activity.is_bourg(payload):
					bourg = payload["destination"]
		elif context.caravan.is_arrival(entry):
			var delivery := detail.rsplit(" · ", true, 1)
			var destination := title.trim_prefix(context.caravan.CARAVAN_ARRIVAL_TITLE)
			var owner: String = city_seats.get(destination, "")
			# Si le bourg a changé de nom, la capitale alliée suffit à identifier l’expéditrice.
			if delivery.size() == 2 and (owner == seat or (owner.is_empty() and delivery[0] == ally_origin)):
				text = "Caravane reçue à %s · %s" % [destination, delivery[1]]
		elif entry["category"] == "guerre":
			var at := int(entry["at"])
			if title == "Départ de l’expédition commune":
				departures[detail] = at
			elif title == "Invitation expirée":
				text = Report.EXPIRED_INVITATION + " " + detail
			elif title == "Invitation à une expédition commune":
				var campaign: Dictionary = context.campaigns.wars.get(entry.get("war_id", ""), {})
				var invited: String = campaign.get("invited", invitations.get(detail, {}).get(at, ""))
				# L’expédition acceptée ne transmet plus l’échéance de l’invitation.
				if departures.has(detail) and int(departures[detail]) - at <= WarMap.INVITATION_SECONDS:
					if invited.is_empty():
						invited = joined_invitations.get(detail, "")
					departures.erase(detail)
				if invited == seat:
					text = "Expédition commune proposée · " + detail
		elif published.has(entry):
			if title.begins_with("Bourg fondé · "):
				var founded := title.trim_prefix("Bourg fondé · ")
				text = "%s a fondé le %s." % [ally_name, founded]
				for id: String in cities:
					if cities[id]["name"] == founded and cities[id]["seat"] != seat:
						bourg = id
						break
			elif title.begins_with("Recherche achevée · "):
				text = "%s a terminé une recherche · %s." % [ally_name, title.trim_prefix("Recherche achevée · ")]
		if not text.is_empty():
			activity.append({"key": key, "text": text, "bourg": bourg, "at": int(entry["at"])})
			keys[key] = true
	activity.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] > b["at"])
	return activity

func reset() -> void:
	close_waiting()
	opened = false
	_seen_activity.clear()
	_activity_before_visit.clear()
	_activity_profile = ""
	_activity_page = -1
	_connection_timed_out = false
