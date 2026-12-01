extends "res://scripts/screens/screen.gd"

var opened := false
var _valley_address := ""
var _valley_code := ""


func open() -> void:
	context.map.selected_cell = ""
	context.caravan.opened = false
	opened = true
	context.render(false)


func refresh() -> void:
	var connected := session.state == "connected"
	context.shell.heading("Vallée à deux", "Cité %s · votre progression est enregistrée sur le serveur." % context._valley_seat if connected
		else "Rejoignez le serveur du foyer avec le code de votre cité.")
	if not session.message.is_empty() and session.state != "retrying":
		context.shell.options.add_child(Ui.label(session.message, 14, Ui.ALERT, false, true))
	if context._remote_play and connected:
		var presence = "En ligne" if context._ally_summary.get("online", false) else "Hors connexion"
		var capital = context.caravan.ally_capital()
		context.shell.entry(context.caravan.city_name(capital), "%s · Académie niveau %s" % [presence, context._ally_summary.get("level", 1)], "academie")
		context.caravan.add_send_button(context.shell.options)
	if context._remote_play:
		var message = context.caravan._caravan_feedback_text()
		if not message.is_empty():
			var feedback := Ui.label(message, 14, Ui.MUTED if context.caravan._caravan_waiting else Ui.ALERT)
			Ui.single_line(feedback)
			context.shell.options.add_child(feedback)
		elif context.caravan._caravan_result.get("ok", false):
			context.shell.options.add_child(Ui.label("Envoi confirmé", 14, Ui.MOSS))
		context.caravan._show_caravans()
	if not context._remote_play and session.state in ["idle", "failed"]:
		var seats := Ui.row(8)
		context.shell.options.add_child(seats)
		for seat in [1, 2]:
			var choose := Ui.button("Cité %s" % seat, context._valley_seat == seat)
			choose.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			choose.pressed.connect(func() -> void:
				context._valley_seat = seat
				context.render(true))
			seats.add_child(choose)
		var address := _valley_field("Adresse du Mac mini", _valley_address, false)
		address.text_changed.connect(func(value: String) -> void: _valley_address = value)
		var code := _valley_field("Code de la cité", _valley_code, true)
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


func _valley_field(placeholder: String, value: String, secret: bool) -> LineEdit:
	var input := LineEdit.new()
	input.placeholder_text = placeholder
	input.accessibility_name = placeholder
	input.text = value
	input.secret = secret
	input.max_length = Valley.CODE_LIMIT if secret else 128
	input.custom_minimum_size.y = 46
	input.add_theme_stylebox_override("normal", Ui.box(Ui.HUD, Ui.EDGE, 8, 11, 6))
	context.shell.options.add_child(input)
	return input


func _join_valley() -> void:
	var address := _valley_address.strip_edges()
	var port := Valley.PORT
	if address.count(":") == 1:
		var parts := address.split(":")
		address = parts[0]
		port = parts[1].to_int()
	if address.is_empty() or port < 1 or port > 65535 or _valley_code.length() < 6 or _valley_code.length() > Valley.CODE_LIMIT:
		session.message = "Saisissez l’adresse du serveur et le code de votre cité."
		context.render(true)
		return
	session.join(address, port, context._valley_seat, _valley_code)


func reset() -> void:
	_valley_address = ""
	_valley_code = ""
	opened = false
