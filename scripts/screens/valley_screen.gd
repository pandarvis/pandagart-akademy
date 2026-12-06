extends "res://scripts/screens/screen.gd"

const HexMap = preload("res://scripts/territory_map.gd")
const WarMap = preload("res://scripts/war_map.gd")
const Report = preload("res://scripts/absence_report.gd")
const Project = preload("res://scripts/valley_project.gd")
const Activity = preload("res://scripts/valley_activity.gd")
const Format = preload("res://scripts/ui_format.gd")
const SafeArea = preload("res://scripts/safe_area.gd")
const TutorialText = preload("res://scripts/tutorial/texts.gd")
const ACTIVITY_LIMIT := 4
const CONNECTION_HELP := "Sur le Wi-Fi de la maison, demandez à la personne qui héberge la vallée l'adresse du Mac mini et le code de votre cité."
const TIMEOUT_HELP := "Vérifiez que le Mac mini est éveillé et que Pandagart est autorisé à accéder au réseau local."

var opened := false:
	set(value):
		if value and not opened:
			_activity_before_visit = _seen_activity.duplicate()
			_activity_page = -1
		opened = value
var _valley_address := ""
var _valley_code := ""
var _seen_activity: Array = []
var _activity_before_visit: Array = []
var _activity_profile := ""
var _activity_page := -1
var _connection_timed_out := false
var _cold_overlay: ColorRect
var _cold_margin: MarginContainer
var _cold_keyboard_inset := 0
var _cold_status: Label
var _cold_scroll: ScrollContainer
var _cold_timeout: Label
var _correcting := false


## Entrée de la vallée hors de la carte (écran titre, Réglages · Vallée) : la fiche vit sur l’écran
## Territoires, on y passe puis on l’ouvre. Absente en démonstration et sur le web.
const JOIN := "Rejoindre la vallée à deux"
const YOURS := "Votre vallée"
## Demande posée par l’écran titre sur l’arbre de scènes ; la partie l’honore à son ouverture.
const TITLE_REQUEST := &"rejoindre_vallee"


static func available(demo_city: bool) -> bool:
	return not demo_city and not OS.has_feature("web")


func entry_label() -> String:
	return YOURS if context._remote_play else JOIN


func open_elsewhere() -> void:
	if is_instance_valid(context.settings) and context.settings.is_open():
		context.settings.close()
	if context.view != "territoires":
		context.navigate("territoires")
	open()


func open() -> void:
	context.map.selected_cell = ""
	context.caravan.opened = false
	if not context._remote_play and session.state == "idle":
		_prefill_saved_profile()
	opened = true
	context.render(false)


func refresh() -> void:
	var connected := session.state == "connected"
	context.shell.heading("Votre vallée" if context._remote_play else "Vallée à deux",
		"Cité %s · votre progression est enregistrée sur le serveur." % context._valley_seat if connected
		else "Rejoignez le serveur du foyer avec le code de votre cité.",
		"Cité %s" % context._valley_seat, Ui.NAV_EMBLEMS["territoires"])
	if context._remote_play and _activity_page >= 0:
		_show_activity_page()
		return
	context.shell.options.add_child(Fiche.words("En ligne" if connected else "Hors ligne", "body", Fiche.GREEN if connected else Fiche.RED))
	if session.state in ["connecting", "retrying"]:
		context.shell.options.add_child(Fiche.words("Reconnexion en cours…" if context._remote_play else "Connexion en cours…", "caption", Fiche.SECONDARY))
	if not session.message.is_empty() and session.state != "retrying":
		context.shell.options.add_child(Fiche.words(session.message, "caption", Fiche.RED))
	if _connection_timed_out:
		context.shell.options.add_child(Fiche.words(TIMEOUT_HELP, "caption", Fiche.SECONDARY))
	if context._remote_play:
		action_button(context.shell.options, "Revenir en solo", context._leave_valley, false, true)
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
	if not context._remote_play and session.state in ["idle", "failed"]:
		_add_form(context.shell.options, context.shell.footer)
	if not context._remote_play and session.state != "idle":
		var leave := Fiche.button("Changer de vallée / se déconnecter")
		leave.pressed.connect(context._leave_valley)
		context.shell.options.add_child(leave)
	var back := Fiche.button("Retour aux territoires")
	back.pressed.connect(func() -> void:
		opened = false
		context.render(false))
	context.shell.options.add_child(back)


func _add_form(parent: Container, foot: VBoxContainer) -> void:
	parent.add_child(Fiche.words(CONNECTION_HELP))
	# Les capitales portent le nom que chaque joueur leur donne (fiche de la capitale) : le formulaire
	# n’impose plus « Pandagart » ni « Lunargent ». Seule la cité déjà rejointe garde le nom reçu.
	var known: String = session._profile.get("city_name", "")
	var seats := []
	for seat in [1, 2]:
		seats.append("Cité %d" % seat + (" · " + known if not known.is_empty() and session.requested_seat() == seat else ""))
	parent.add_child(Fiche.tabs(seats, context._valley_seat - 1, func(index: int) -> void:
		context._valley_seat = index + 1
		if _correcting:
			_build_cold_reconnect()
		else:
			context.render(true)))
	var address := _valley_field(parent, "Adresse IP du Mac mini", _valley_address, false, "par exemple 192.168.1.20")
	address.text_changed.connect(func(value: String) -> void: _valley_address = value)
	address.name = "AdresseVallee"
	var code := _valley_field(parent, "Code de votre cité", _valley_code, true)
	code.name = "CodeVallee"
	code.text_changed.connect(func(value: String) -> void: _valley_code = value)
	parent.add_child(Fiche.words(TutorialText.VALLEY_SWITCH))
	Fiche.footer_button(foot, "Rejoindre la vallée", _join_valley)


func _valley_field(parent: Container, caption: String, value: String, secret: bool, example := "") -> LineEdit:
	var field := Ui.stack(2)
	parent.add_child(field)
	field.add_child(Fiche.words(caption))
	var input := LineEdit.new()
	input.placeholder_text = example
	input.accessibility_name = caption
	input.text = value
	input.secret = secret
	input.max_length = Valley.CODE_LIMIT if secret else 128
	Fiche.style_field(input)
	field.add_child(input)
	return input


func fit_keyboard(height: int) -> void:
	var inset := SafeArea.keyboard_inset(context.get_viewport(), height)
	var joining: bool = opened and not context._remote_play and session.state in ["idle", "failed"]
	context.shell.fit_keyboard(inset if joining and not cold_reconnect_visible() else 0)
	if not cold_reconnect_visible() or _cold_keyboard_inset == inset:
		return
	_cold_keyboard_inset = inset
	fit_safe_area()
	var focused: Control = context.get_viewport().gui_get_focus_owner()
	if inset > 0.0 and focused is LineEdit and _cold_scroll.is_ancestor_of(focused):
		_cold_scroll.ensure_control_visible.call_deferred(focused)


func fit_safe_area() -> void:
	if cold_reconnect_visible():
		var insets: Vector4i = context.safe_insets
		insets.w = maxi(insets.w, _cold_keyboard_inset)
		SafeArea.apply(_cold_margin, insets)


func cold_reconnect_visible() -> bool:
	return is_instance_valid(_cold_overlay)


func show_cold_reconnect() -> void:
	if not cold_reconnect_visible():
		_cold_overlay = ColorRect.new()
		_cold_overlay.color = Color("#081418fa")
		_cold_overlay.name = "ReconnexionVallee"
		context.add_child(_cold_overlay)
		_cold_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_cold_reconnect()


func close_cold_reconnect() -> void:
	if cold_reconnect_visible():
		context.remove_child(_cold_overlay)
		_cold_overlay.queue_free()
		_cold_overlay = null
		_cold_status = null
		_cold_scroll = null
		_cold_timeout = null
		_cold_margin = null
		_cold_keyboard_inset = 0
	_correcting = false


func _build_cold_reconnect() -> void:
	for child in _cold_overlay.get_children():
		_cold_overlay.remove_child(child)
		child.queue_free()
	_cold_margin = MarginContainer.new()
	_cold_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge: String in ["left", "right", "top", "bottom"]:
		_cold_margin.add_theme_constant_override("margin_" + edge, 18)
	_cold_overlay.add_child(_cold_margin)
	fit_safe_area()
	var paper := Ui.panel(Ui.parchment(24, 21))
	_cold_margin.add_child(paper)
	var layout := Ui.stack(8)
	paper.add_child(layout)
	var heading := Fiche.header("Vallée à deux", "Reconnexion", Ui.NAV_EMBLEMS["territoires"], Callable())
	heading.get_node("Fermer").hide()
	layout.add_child(heading)
	layout.add_child(Fiche.rule())
	var scroll := ScrollContainer.new()
	scroll.name = "ContenuReconnexion"
	_cold_scroll = scroll
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	layout.add_child(scroll)
	var content := Ui.stack(8)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	var help := Ui.row(0)
	help.alignment = BoxContainer.ALIGNMENT_END
	content.add_child(help)
	context.tutorial.add_context_help(help, "valley", true)
	var foot := Ui.stack(4)
	layout.add_child(foot)
	var seat := session.requested_seat()
	var city: String = session._profile.get("city_name", "")
	content.add_child(Fiche.words(("Reconnexion à la Cité %s." % seat if city.is_empty()
		else "Reconnexion à %s · Cité %s." % [city, seat]) + " Votre partie est enregistrée sur le Mac mini."))
	_cold_status = Fiche.words("", "caption", Fiche.SECONDARY)
	content.add_child(_cold_status)
	_cold_timeout = Fiche.words(TIMEOUT_HELP, "caption", Fiche.SECONDARY)
	content.add_child(_cold_timeout)
	note_connection_status()
	if _correcting:
		_add_form(content, foot)
		action_button(content, "Retour à la reconnexion", func() -> void:
			_correcting = false
			_build_cold_reconnect(), false, true)
	else:
		Fiche.footer_button(foot, "Réessayer", _retry_connection)
		action_button(content, "Corriger la connexion", _correct_connection, false, true)
	action_button(content, "Jouer en solo", _play_solo, false, true)
	var controls := layout.find_children("*", "Control", true, false).filter(func(control: Control) -> bool:
		return control.focus_mode == Control.FOCUS_ALL and control.is_visible_in_tree())
	for i in controls.size():
		controls[i].focus_next = controls[i].get_path_to(controls[(i + 1) % controls.size()])
		controls[i].focus_previous = controls[i].get_path_to(controls[posmod(i - 1, controls.size())])
	controls.front().grab_focus()


func note_connection_status() -> void:
	if session.state in ["retrying", "connected"]:
		_connection_timed_out = session.state == "retrying"
	if not is_instance_valid(_cold_status):
		return
	_cold_status.text = session.message if session.state == "failed" else ""
	if session.state == "connecting":
		_cold_status.text = "Connexion en cours…"
	_cold_status.visible = not _cold_status.text.is_empty()
	_cold_timeout.visible = _connection_timed_out


func _retry_connection() -> void:
	_connection_timed_out = false
	session._close_peer()
	session._retry_index = 0
	session._connect()


func _correct_connection() -> void:
	var port: int = session._profile["port"]
	_valley_address = session._profile["address"]
	if port != Valley.PORT:
		_valley_address += ":%s" % port
	_valley_code = session._profile["code"]
	context._valley_seat = session.requested_seat()
	session.fail(session.message if session.state == "failed" else "")
	_correcting = true
	_build_cold_reconnect()


func _prefill_saved_profile() -> void:
	var saved := ConfigFile.new()
	if not _valley_address.is_empty() or session.connection_path.is_empty() or saved.load(session.connection_path) != OK:
		return
	_valley_address = String(saved.get_value("vallee", "address", ""))
	var port := int(saved.get_value("vallee", "port", Valley.PORT))
	if port != Valley.PORT:
		_valley_address += ":%s" % port
	_valley_code = String(saved.get_value("vallee", "code", ""))
	context._valley_seat = clampi(int(saved.get_value("vallee", "seat", 1)), 1, 2)


func _play_solo() -> void:
	# Le choix solo conserve le profil de cet appareil pour une prochaine visite.
	var saved_path := session.connection_path
	session.connection_path = ""
	context._leave_valley()
	session.connection_path = saved_path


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
		content.add_child(Fiche.words("Chaque cité peut livrer au moins %s vivres à un bourg de l’autre cité ou mener une expédition commune à la victoire."
			% Project.SUPPLY_MIN, "caption", Fiche.SECONDARY))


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


func _join_valley() -> void:
	var address := _valley_address.strip_edges()
	var port := Valley.PORT
	if address.count(":") == 1:
		var parts := address.split(":")
		address = parts[0]
		port = parts[1].to_int()
	if address.is_empty() or port < 1 or port > 65535 or _valley_code.length() < 6 or _valley_code.length() > Valley.CODE_LIMIT:
		session.message = "Saisissez l’adresse IP du Mac mini et le code de votre cité."
		if _correcting:
			_cold_status.text = session.message
			_cold_status.show()
		else:
			context.render(true)
		return
	_connection_timed_out = false
	session.join(address, port, context._valley_seat, _valley_code)
	if cold_reconnect_visible():
		_correcting = false
		_build_cold_reconnect()


func reset() -> void:
	close_cold_reconnect()
	_valley_address = ""
	_valley_code = ""
	opened = false
	_seen_activity.clear()
	_activity_before_visit.clear()
	_activity_profile = ""
	_activity_page = -1
	_connection_timed_out = false
