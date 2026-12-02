extends "res://scripts/screens/screen.gd"

const HexMap = preload("res://scripts/territory_map.gd")
const WarMap = preload("res://scripts/war_map.gd")
const ACTIVITY_LIMIT := 4

var opened := false:
	set(value):
		if value and not opened:
			_activity_before_visit = _seen_activity.duplicate()
		opened = value
var _valley_address := ""
var _valley_code := ""
var _seen_activity: Array = []
var _activity_before_visit: Array = []
var _activity_profile := ""


func open() -> void:
	context.map.selected_cell = ""
	context.caravan.opened = false
	opened = true
	context.render(false)


func refresh() -> void:
	var connected := session.state == "connected"
	context.shell.heading("Vallée à deux", "Cité %s · votre progression est enregistrée sur le serveur." % context._valley_seat if connected
		else "Rejoignez le serveur du foyer avec le code de votre cité.")
	context.shell.options.add_child(Ui.label("En ligne" if connected else "Hors ligne", 16, Ui.MOSS if connected else Ui.ALERT))
	if session.state in ["connecting", "retrying"]:
		context.shell.options.add_child(Ui.label("Reconnexion en cours…" if context._remote_play else "Connexion en cours…", 14, Ui.MUTED))
	if not session.message.is_empty() and session.state != "retrying":
		context.shell.options.add_child(Ui.label(session.message, 14, Ui.ALERT, false, true))
	if context._remote_play and connected:
		var presence := "Alliée en ligne" if context._ally_summary.get("online", false) else "Alliée hors ligne"
		var capital = context.caravan.ally_capital()
		context.shell.entry(context.caravan.city_name(capital), "%s · Académie niveau %s" % [presence, context._ally_summary.get("level", 1)], "academie")
	if context._remote_play:
		var message = context.caravan._caravan_feedback_text()
		if message.is_empty() and context.caravan._caravan_result.get("ok", false):
			context.shell.options.add_child(Ui.label("Envoi confirmé", 14, Ui.MOSS))
		context.caravan.add_send_button(context.shell.options)
		if not message.is_empty():
			context.shell.options.add_child(Ui.label(message, 14, Ui.MUTED if context.caravan._caravan_waiting else Ui.ALERT, false, true))
		context.caravan._show_caravans()
		_show_ally_activity()
	if not context._remote_play and session.state in ["idle", "failed"]:
		context.shell.options.add_child(Ui.label("Choisissez la cité indiquée avec votre code", 15, Ui.TEXT, false, true))
		var seats := Ui.row(8)
		context.shell.options.add_child(seats)
		for seat in [1, 2]:
			var choose := Ui.button("Cité %s" % seat, context._valley_seat == seat)
			choose.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			choose.pressed.connect(func() -> void:
				context._valley_seat = seat
				context.render(true))
			seats.add_child(choose)
		var address := _valley_field("Adresse IP du Mac mini", _valley_address, false, "par exemple 192.168.1.20")
		address.text_changed.connect(func(value: String) -> void: _valley_address = value)
		var code := _valley_field("Code de votre cité", _valley_code, true)
		code.text_changed.connect(func(value: String) -> void: _valley_code = value)
		var connect_button := Ui.button("Rejoindre la vallée", true)
		connect_button.pressed.connect(_join_valley)
		context.shell.options.add_child(connect_button)
	if context._remote_play or session.state != "idle":
		var leave := Ui.button("Changer de vallée / se déconnecter")
		leave.pressed.connect(context._leave_valley)
		context.shell.options.add_child(leave)
	var back := Ui.button("Retour aux territoires")
	back.pressed.connect(func() -> void:
		opened = false
		context.render(false))
	context.shell.options.add_child(back)


func _valley_field(caption: String, value: String, secret: bool, example := "") -> LineEdit:
	var field := Ui.stack(2)
	context.shell.options.add_child(field)
	field.add_child(Ui.label(caption, 15, Ui.TEXT, false, true))
	var input := LineEdit.new()
	input.placeholder_text = example
	input.accessibility_name = caption
	input.text = value
	input.secret = secret
	input.max_length = Valley.CODE_LIMIT if secret else 128
	input.custom_minimum_size.y = 46
	input.add_theme_stylebox_override("normal", Ui.box(Ui.HUD, Ui.EDGE, 8, 11, 6))
	field.add_child(input)
	return input


func _show_ally_activity() -> void:
	context.shell.options.add_child(Ui.label("Depuis votre dernière visite", 22, Ui.TEXT, true, true))
	var summary := Ui.label("", 14, Ui.MUTED, false, true)
	context.shell.options.add_child(summary)
	context.live_updates.append(_update_ally_activity.bind(summary))
	summary.tree_exiting.connect(func() -> void:
		if context.view != "territoires":
			_activity_before_visit = _seen_activity.duplicate())


func _update_ally_activity(summary: Label) -> void:
	if session.state != "connected":
		summary.text = "Les nouvelles de votre alliée seront actualisées à la reconnexion."
		return
	_load_seen_activity()
	var previously_seen := _activity_before_visit.duplicate()
	var lines := PackedStringArray()
	var more := 0
	for item: Dictionary in _ally_activity():
		if previously_seen.has(item["entry"]):
			previously_seen.erase(item["entry"])
		elif lines.size() < ACTIVITY_LIMIT:
			lines.append("• " + item["text"])
		else:
			more += 1
	if more > 0:
		lines.append("… et %s de plus." % more)
	summary.text = "Aucune nouvelle activité de votre alliée." if lines.is_empty() else "\n".join(lines)
	if _seen_activity != game_world.chronicle:
		_seen_activity = game_world.chronicle.duplicate(true)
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
			_seen_activity = seen
			_activity_before_visit = seen.duplicate()


func _ally_activity() -> Array:
	var seat: String = context.territory_seat()
	var city_seats := {}
	for city: Dictionary in context._remote_territory["cities"].values():
		city_seats[city["name"]] = city["seat"]
	var ally_origin: String = context.caravan.CARAVAN_DELIVERY_PREFIX + context.caravan.city_name(context.caravan.ally_capital())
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
	var departures := {}
	for entry: Dictionary in game_world.chronicle:
		var title: String = entry["title"]
		var detail: String = entry["detail"]
		var payload: Dictionary = entry.get("delivery", {})
		if not payload.is_empty():
			if str(int(payload["to_seat"])) == seat:
				activity.append({"entry": entry, "text": detail})
		elif context.caravan.is_arrival(entry):
			var delivery := detail.rsplit(" · ", true, 1)
			var destination := title.trim_prefix(context.caravan.CARAVAN_ARRIVAL_TITLE)
			var owner: String = city_seats.get(destination, "")
			# Si le bourg a changé de nom, la capitale alliée suffit à identifier l’expéditrice.
			if delivery.size() == 2 and (owner == seat or (owner.is_empty() and delivery[0] == ally_origin)):
				activity.append({"entry": entry, "text": "Caravane reçue à %s · %s" % [destination, delivery[1]]})
		elif entry["category"] == "guerre":
			var at := int(entry["at"])
			if title == "Départ de l’expédition commune":
				departures[detail] = at
			elif title == "Invitation à une expédition commune":
				var invited: String = invitations.get(detail, {}).get(at, "")
				# L’expédition acceptée ne transmet plus l’échéance de l’invitation.
				if departures.has(detail) and int(departures[detail]) - at <= WarMap.INVITATION_SECONDS:
					if invited.is_empty():
						invited = joined_invitations.get(detail, "")
					departures.erase(detail)
				if invited == seat:
					activity.append({"entry": entry, "text": "Expédition commune proposée · " + detail})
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
		context.render(true)
		return
	session.join(address, port, context._valley_seat, _valley_code)


func reset() -> void:
	_valley_address = ""
	_valley_code = ""
	opened = false
	_seen_activity.clear()
	_activity_before_visit.clear()
	_activity_profile = ""
