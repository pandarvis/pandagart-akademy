extends "res://scripts/screens/screen.gd"

const RouteDrawing = preload("res://scripts/screens/route_illustration.gd")
const HexMap = preload("res://scripts/territory_map.gd")
const CARAVAN_ARRIVAL_TITLE := "Caravane arrivée · "
const CARAVAN_DELIVERY_PREFIX := "Livraison depuis "
const PopulationUnits = preload("res://scripts/population_units.gd")
const Format = preload("res://scripts/ui_format.gd")
const Activity = preload("res://scripts/valley_activity.gd")


var routes: Array = []
var _caravan_countdowns: Dictionary = {}
var opened := false
var _caravan_destination := ""
var _caravan_cargo: Dictionary = {}
var _caravan_id := ""
var _caravan_manifest: Array = []
var _caravan_waiting := false
var _caravan_result: Dictionary = {}
var _caravan_transport_error := ""
var _caravan_arrivals: Array[Dictionary] = []
var _caravan_arrival_until := 0
var _caravan_arrival_bourg := ""
var arrival_notice: PanelContainer
var _caravan_notice_text: Label
var _caravan_notice_link: Button
var footer: VBoxContainer
var _caravan_total: Label
var _caravan_submit: Button
var _caravan_feedback: Label
var _caravan_tracking: Button


func ally_capital() -> String:
	return context._remote_territory["seats"][str(3 - context._valley_seat)]["capital"]


func city_name(id: String) -> String:
	return context._remote_territory["cities"].get(id, {}).get("name", id)


func add_send_button(parent: Container, destination := "", foot: VBoxContainer = null) -> void:
	var resuming := not _caravan_manifest.is_empty() and not _caravan_transport_error.is_empty()
	var title := "Reprendre le même envoi" if resuming else "Envoyer une caravane"
	var blocker := func() -> String: return "" if session.state == "connected" else "Vallée hors connexion"
	if foot != null:
		Fiche.footer_button(foot, title, _open_caravan.bind(destination))
	elif parent == context.shell.options:
		footer_action(title, _open_caravan.bind(destination), blocker)
	else:
		action_button(parent, title, _open_caravan.bind(destination), false, true)


func _open_caravan(destination: String) -> void:
	if not context._remote_play or session.state != "connected":
		return
	var resume: bool = (not _caravan_cargo.is_empty() and not _caravan_result.get("ok", true)
		and (destination.is_empty() or destination == _caravan_destination))
	if _caravan_manifest.is_empty() and not resume:
		_caravan_id = Crypto.new().generate_random_bytes(16).hex_encode()
		_caravan_destination = ally_capital() if destination.is_empty() else destination
		_caravan_cargo.clear()
		_caravan_result.clear()
		_caravan_transport_error = ""
	opened = true
	context.render(false)


func refresh() -> void:
	context.shell.heading("Envoyer une caravane", "", "La vallée", Ui.NAV_EMBLEMS["marché"])
	var capital := ally_capital()
	var allied_seat = str(3 - context._valley_seat)
	var cities: Dictionary = context._remote_territory["cities"]
	var destinations: Array[String] = [capital]
	var bourgs: Array[String] = []
	for id: String in cities:
		if id != capital and cities[id]["seat"] == allied_seat:
			bourgs.append(id)
	bourgs.sort_custom(func(a: String, b: String) -> bool:
		return String(cities[a]["name"]).naturalnocasecmp_to(cities[b]["name"]) < 0)
	destinations.append_array(bourgs)
	if _caravan_destination not in destinations:
		if _caravan_manifest.is_empty():
			_edit_caravan()
			_caravan_destination = capital
		else:
			destinations.append(_caravan_destination)

	var picker := OptionButton.new()
	picker.name = "DestinationCaravane"
	picker.accessibility_name = "Destination de la caravane"
	Fiche.style_picker(picker)
	picker.fit_to_longest_item = false
	picker.clip_text = true
	for id in destinations:
		picker.add_item(city_name(id) + (" · Capitale" if id == capital else ""))
	picker.select(destinations.find(_caravan_destination))
	picker.item_selected.connect(func(index: int) -> void: _choose_caravan_destination(destinations[index]))
	context.shell.options.add_child(picker)
	context.live_updates.append(func() -> void: picker.disabled = not _caravan_manifest.is_empty())

	var origin: String = context._remote_territory["seats"][context.territory_seat()]["capital"]
	var distance := HexMap.distance(HexMap.coordinates(origin), HexMap.coordinates(_caravan_destination))
	var duration := Valley.CARAVAN_BASE_SECONDS + distance * Valley.CARAVAN_SECONDS_PER_HEX
	context.shell.options.add_child(Fiche.fact("Trajet estimé", Format.duration(duration)))
	if _caravan_destination != capital:
		var reserve := Fiche.words("", "caption", Fiche.GREEN)
		context.shell.options.add_child(reserve)
		var bourg := _caravan_destination
		context.live_updates.append(func() -> void:
			reserve.text = _caravan_food_reserve(bourg, duration)
			reserve.visible = not reserve.text.is_empty())
		_add_caravan_resource("vivres")
	else:
		_add_caravan_resource("bois")
		_add_caravan_resource("vivres")
		for resource: String in game_world.resources:
			if resource not in ["bois", "vivres"]:
				_add_caravan_resource(resource)


func _choose_caravan_destination(destination: String) -> void:
	if not _caravan_manifest.is_empty() or destination == _caravan_destination:
		return
	_edit_caravan()
	_caravan_destination = destination
	if destination != ally_capital():
		var food: int = _caravan_cargo.get("vivres", 0)
		_caravan_cargo.clear()
		if food > 0:
			_caravan_cargo["vivres"] = food
	context.render(false)


func _caravan_food_reserve(id: String, travel_seconds: int) -> String:
	var food: Dictionary = context._remote_territory.get("bourg_food", {}).get(id, {})
	if food.is_empty():
		return ""
	var stock := float(food["stock"])
	var balance := float(food["balance"])
	var caption := city_name(id)
	var text: String
	if balance > 0.0:
		text = "Les réserves se reconstituent : %s repas/h." % Format.signed(snappedf(balance, 0.1))
	elif balance == 0.0:
		text = "Les réserves de %s se maintiennent" % caption
	else:
		var hours := Format.decimal(snappedf(stock / -balance, 0.1))
		var subject := "Le " + caption if caption.begins_with("Bourg ") else caption
		text = "%s a %s h de réserve" % [subject, hours]
		var cargo := int(_caravan_cargo.get("vivres", 0))
		if cargo > 0:
			var on_arrival := maxf(0.0, stock + balance * travel_seconds / World.SECONDS_PER_HOUR)
			var after := minf(food["capacity"], on_arrival + cargo)
			text += "\nAprès livraison, environ %s de réserve." % Format.duration(ceili(after / -balance * World.SECONDS_PER_HOUR))
	return text + food_estimate_note(food)


func food_estimate_note(estimate: Dictionary) -> String:
	if estimate.is_empty() or session.state == "connected":
		return ""
	var time: String = session.last_received_time
	if time.is_empty():
		var local_at := int(estimate["at"]) + int(Time.get_time_zone_from_system()["bias"]) * 60
		time = Time.get_time_string_from_unix_time(local_at)
	return "\nDernière estimation reçue à %s h %s." % [time.get_slice(":", 0), time.get_slice(":", 1)]


func _add_caravan_resource(resource: String) -> void:
	var section := Ui.stack(2)
	context.shell.options.add_child(section)
	section.add_child(Fiche.rule())
	var resource_name := game_world.resource_name(resource)
	var stock := Fiche.fact(resource_name, "", Fiche.INK, Ui.RESOURCE_EMBLEMS.get(resource))
	section.add_child(stock)
	var row := Ui.row(4)
	row.name = "Caravane_" + resource
	section.add_child(row)
	var step := PopulationUnits.resource_scale(resource)
	var less := _caravan_step(row, "−", resource, -step)
	var quantity := Fiche.words("", "body", Fiche.GREEN)
	quantity.custom_minimum_size.x = 34
	quantity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quantity.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quantity.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(quantity)
	var more := _caravan_step(row, "+", resource, step)
	var ten := _caravan_step(row, "+10" if step == 1 else "+10 k", resource, 10 * step)
	var twenty_five := _caravan_step(row, "+25" if step == 1 else "+25 k", resource, 25 * step)
	context.live_updates.append(func() -> void:
		var amount: int = _caravan_cargo.get(resource, 0)
		stock.get_node("Valeur").text = Format.resource_quantity(resource, game_world.resources.get(resource, 0.0)) + " en stock"
		quantity.text = Format.grouped(amount)
		quantity.accessibility_name = "%s unités de %s" % [amount, resource_name.to_lower()]
		var locked := not _caravan_manifest.is_empty()
		less.disabled = locked or amount == 0
		more.disabled = locked or _caravan_room(resource) == 0
		ten.disabled = more.disabled
		twenty_five.disabled = more.disabled)


func _caravan_step(parent: Container, caption: String, resource: String, step: int) -> Button:
	var button := Fiche.button(caption)
	button.set_meta("guide_cargo", step == PopulationUnits.resource_scale(resource))
	button.add_theme_font_size_override("font_size", 14)
	button.accessibility_name = "%s %s · %s" % [
		"Retirer" if step < 0 else "Ajouter", absi(step), game_world.resource_name(resource)]
	button.pressed.connect(_adjust_caravan_cargo.bind(resource, step))
	parent.add_child(button)
	return button


func _caravan_load() -> int:
	var total := 0
	for resource: String in _caravan_cargo:
		total += int(_caravan_cargo[resource]) * Valley.cargo_weight(resource)
	return total


func _caravan_room(resource: String) -> int:
	var available := floori(game_world.available_stock(resource) + 0.000001) - int(_caravan_cargo.get(resource, 0))
	var room := floori(float(Valley.CARAVAN_MEAL_CAPACITY - _caravan_load()) / Valley.cargo_weight(resource))
	return maxi(0, mini(available, room))


func _adjust_caravan_cargo(resource: String, step: int) -> void:
	if not _caravan_manifest.is_empty():
		return
	var current: int = _caravan_cargo.get(resource, 0)
	var amount := maxi(0, current + mini(step, _caravan_room(resource)))
	if amount == current:
		return
	_edit_caravan()
	if amount == 0:
		_caravan_cargo.erase(resource)
	else:
		_caravan_cargo[resource] = amount
	for update in context.live_updates:
		update.call()
	update_footer()
	context.tutorial.refresh()


func _edit_caravan() -> void:
	if not _caravan_result.is_empty():
		# Le serveur mémorise aussi les refus. Un autre chargement est une nouvelle demande.
		_caravan_id = Crypto.new().generate_random_bytes(16).hex_encode()
		_caravan_result.clear()
	_caravan_transport_error = ""


func _send_caravan() -> void:
	if not context._remote_play or _caravan_waiting or _caravan_cargo.is_empty():
		return
	if session.state != "connected":
		_caravan_transport_error = Valley.OFFLINE_ORDER
		update_footer()
		return
	var retry := not _caravan_manifest.is_empty()
	if not retry:
		_caravan_manifest = [_caravan_destination, _caravan_cargo.duplicate(), _caravan_id]
	_caravan_waiting = true
	_caravan_transport_error = ""
	if not session.send_order("caravane", _caravan_manifest):
		_caravan_waiting = false
		if session.state != "connected":
			_caravan_transport_error = _interrupted_caravan_message()
		else:
			if not retry:
				_caravan_manifest = []
			_caravan_transport_error = "L’envoi n’a pas abouti. Réessayez."
	for update in context.live_updates:
		update.call()
	update_footer()


func finish_order(result: Dictionary) -> bool:
	if _caravan_manifest.is_empty() or result["request_id"] != _caravan_id:
		return false
	_caravan_manifest = []
	_caravan_waiting = false
	_caravan_result = result
	_caravan_transport_error = ""
	if not result.get("ok", false):
		return false
	_caravan_cargo.clear()
	if not opened:
		return false
	opened = false
	context.map.selected_cell = ""
	context.valley_screen.opened = true
	return true


func _show_caravans() -> void:
	context.shell.options.add_child(Fiche.words("Caravanes en route", "section"))
	if routes.is_empty():
		context.shell.options.add_child(Fiche.words("Aucune caravane en route", "caption", Fiche.SECONDARY))
		return
	var sorted_routes := routes.duplicate()
	sorted_routes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["due_at"] < b["due_at"])
	for route: Dictionary in sorted_routes:
		var card := Ui.panel(Ui.box(Fiche.SOFT, Fiche.RULE, 6, 9, 6))
		context.shell.options.add_child(card)
		var row := Ui.row(8)
		card.add_child(row)
		var words := Ui.stack(2)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(words)
		var incoming: bool = int(route["to_seat"]) == context._valley_seat
		var destination: String = route["destination"]
		var bourg: bool = incoming and destination != context._remote_territory["seats"][context.territory_seat()]["capital"]
		var direction := "Envoyée · " + city_name(destination)
		if incoming:
			direction = "En route vers votre bourg" if bourg else "En route vers votre capitale"
		if route.get("returning", false):
			direction = "Retour en attente de place · " + city_name(destination)
		words.add_child(Fiche.words(direction))
		if bourg:
			words.add_child(Fiche.words(city_name(destination), "caption"))
		var goods := PackedStringArray()
		var cargo: Dictionary = route["cargo"]
		for resource: String in cargo:
			goods.append("%s %s" % [Format.resource_quantity(resource, cargo[resource]), game_world.resource_name(resource).to_lower()])
		words.add_child(Fiche.words(", ".join(goods), "caption", Fiche.SECONDARY))
		if not route.get("returning", false):
			var clock := Fiche.words("", "caption", Fiche.GREEN)
			words.add_child(clock)
			var trip := RouteDrawing.new()
			var start := int(route.get("started_at", 0))
			trip.visible = start > 0
			words.add_child(trip)
			_caravan_countdowns[clock] = {"start": start, "end": int(route["due_at"]), "drawing": trip}


func note_arrivals(previous: Array) -> void:
	var received_titles := {}
	for city: Dictionary in context._remote_territory["cities"].values():
		if city["seat"] == context.territory_seat():
			received_titles[CARAVAN_ARRIVAL_TITLE + String(city["name"])] = true
	for entry: Dictionary in game_world.chronicle:
		if previous.has(entry):
			previous.erase(entry)
			continue
		var delivery: Dictionary = entry.get("delivery", {})
		if not delivery.is_empty():
			if int(delivery["to_seat"]) == context._valley_seat:
				context.audio.play_effect("ressources")
				_caravan_arrivals.append({"text": Activity.delivery_text(entry, context._remote_territory["cities"]),
					"bourg": delivery["destination"] if Activity.is_bourg(delivery) else ""})
			continue
		if not received_titles.has(entry["title"]) or not is_arrival(entry):
			continue
		var detail: String = entry["detail"]
		var split := detail.rsplit(" · ", true, 1)
		if split.size() != 2:
			continue
		var goods := PackedStringArray()
		for item in split[1].trim_suffix(".").split(", "):
			var amount := item.split(" × ", false, 1)
			if amount.size() == 2:
				goods.append("%s %s" % [amount[0], amount[1].to_lower()])
		if not goods.is_empty():
			context.audio.play_effect("ressources")
			_caravan_arrivals.append({"text": "Caravane de %s arrivée : %s" % [
				split[0].trim_prefix(CARAVAN_DELIVERY_PREFIX), ", ".join(goods)]})


func is_arrival(event: Dictionary) -> bool:
	return event.get("category") == "commerce" and String(event.get("title", "")).begins_with(CARAVAN_ARRIVAL_TITLE) \
		and (event.get("delivery") is Dictionary or String(event.get("detail", "")).begins_with(CARAVAN_DELIVERY_PREFIX))


func update_time() -> void:
	var ticks := Time.get_ticks_msec()
	var server_now = game_world.now + floori((ticks - context._remote_snapshot_tick) / 1000.0)
	for clock: Label in _caravan_countdowns:
		var trip: Dictionary = _caravan_countdowns[clock]
		var remaining: int = trip.end - server_now
		clock.text = "Arrivée dans " + Format.duration(remaining) if remaining > 0 else "En attente de confirmation"
		if trip.start > 0:
			trip.drawing.set_journey(trip.start, trip.end, server_now)
	if ticks >= _caravan_arrival_until:
		var arrival := {}
		if not _caravan_arrivals.is_empty():
			arrival = _caravan_arrivals.pop_front()
			_caravan_arrival_until = ticks + 8000
		_caravan_notice_text.text = arrival.get("text", "")
		_caravan_arrival_bourg = arrival.get("bourg", "")
		arrival_notice.visible = not _caravan_notice_text.text.is_empty()
	var bourg := _caravan_arrival_bourg
	if not bourg.is_empty() and not context.territory_map()["cities"].has(bourg):
		bourg = ""
	_caravan_notice_link.visible = not bourg.is_empty()
	context.settlement.show_caravan_notice(_caravan_notice_text.text, bourg)


func open_bourg(id: String) -> void:
	context.valley_screen.opened = false
	context.caravan.opened = false
	context.navigate("territoires")
	if context.territory_map()["cities"].has(id):
		context.map.select_cell(id)


func _caravan_feedback_text() -> String:
	if _caravan_waiting:
		return "La vallée confirme l’envoi…"
	if not _caravan_transport_error.is_empty():
		return _caravan_transport_error
	if not _caravan_result.get("ok", true):
		return _caravan_result.get("message", "Cet envoi a été refusé.")
	return ""


func update_footer() -> void:
	if not footer.visible:
		return
	if game_world.resources.has("vivres") and _caravan_destination != context._remote_territory.get("seats", {}).get(str(3 - context._valley_seat), {}).get("capital", ""):
		_caravan_total.text = Format.people_pair(_caravan_load(), Valley.CARAVAN_MEAL_CAPACITY) + " repas"
	else:
		var weight := Valley.cargo_weight("bois")
		_caravan_total.text = "%s / %s" % [Format.decimal(float(_caravan_load()) / weight), Valley.CARAVAN_CAPACITY]
	_caravan_total.accessibility_name = "Chargement · " + _caravan_total.text
	_caravan_submit.text = "Renvoyer le même chargement" if not _caravan_manifest.is_empty() and not _caravan_waiting else "Envoyer"
	_caravan_submit.accessibility_name = _caravan_submit.text
	var blocker := ""
	if _caravan_waiting:
		blocker = "La vallée confirme l’envoi…"
	elif session.state != "connected":
		blocker = "Vallée hors connexion"
	elif session.busy:
		blocker = "Un autre ordre est en cours."
	elif _caravan_cargo.is_empty():
		blocker = "Ajoutez des marchandises."
	Fiche.availability(_caravan_submit, blocker)
	var feedback := _caravan_feedback_text()
	_caravan_feedback.text = feedback if not feedback.is_empty() else blocker
	_caravan_feedback.visible = not _caravan_feedback.text.is_empty()
	_caravan_feedback.add_theme_color_override("font_color", Fiche.SECONDARY if _caravan_waiting else Fiche.RED)
	_caravan_tracking.visible = not _caravan_waiting and not _caravan_manifest.is_empty()


func mount_notice(shell: VBoxContainer) -> void:
	arrival_notice = Ui.panel(Ui.box(Color("#233b38f6"), Color("#648771"), 11, 9, 6))
	arrival_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrival_notice.hide()
	shell.add_child(arrival_notice)
	var content := Ui.stack(4)
	arrival_notice.add_child(content)
	_caravan_notice_text = Ui.label("", 14, Ui.MOSS, false, true)
	content.add_child(_caravan_notice_text)
	_caravan_notice_link = action_button(content, "Ouvrir le bourg", func() -> void: open_bourg(_caravan_arrival_bourg))
	_caravan_notice_link.hide()


func mount_footer(sheet_content: VBoxContainer) -> void:
	footer = Ui.stack(4)
	footer.hide()
	sheet_content.add_child(footer)
	var caravan_actions := Ui.row(8)
	footer.add_child(Fiche.rule())
	footer.add_child(caravan_actions)
	_caravan_total = Fiche.words("", "number")
	_caravan_total.autowrap_mode = TextServer.AUTOWRAP_OFF
	_caravan_total.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caravan_actions.add_child(_caravan_total)
	_caravan_submit = Fiche.button("Envoyer", true)
	_caravan_submit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caravan_submit.set_meta("guide_order", ["caravane"])
	_caravan_submit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_caravan_submit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_caravan_submit.pressed.connect(_send_caravan)
	caravan_actions.add_child(_caravan_submit)
	_caravan_feedback = Fiche.words("", "caption", Fiche.RED)
	_caravan_feedback.hide()
	footer.add_child(_caravan_feedback)
	_caravan_tracking = Fiche.button("Voir les caravanes en route")
	_caravan_tracking.hide()
	_caravan_tracking.pressed.connect(func() -> void: context.valley_screen.open())
	footer.add_child(_caravan_tracking)


func reset() -> void:
	opened = false
	_caravan_waiting = false
	_caravan_manifest = []
	_caravan_result.clear()
	_caravan_transport_error = ""
	_caravan_arrivals.clear()
	_caravan_arrival_until = 0
	_caravan_arrival_bourg = ""
	routes.clear()


func connection_lost() -> void:
	if _caravan_waiting:
		_caravan_transport_error = _interrupted_caravan_message()
	_caravan_waiting = false


func _interrupted_caravan_message() -> String:
	return context.interrupted_order_message("« Caravanes en route »")


func matches_reply(result: Dictionary) -> bool:
	return not _caravan_manifest.is_empty() and result.get("request_id") == _caravan_id


func receive_routes(incoming: Array) -> void:
	routes = incoming.duplicate(true)
	if _caravan_transport_error == Valley.OFFLINE_ORDER:
		_caravan_transport_error = ""


func clear_countdowns() -> void:
	_caravan_countdowns.clear()
