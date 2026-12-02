extends "res://scripts/screens/screen.gd"

const Map = preload("res://scripts/territory_map.gd")
const Format = preload("res://scripts/ui_format.gd")


var _settlement_view: PanelContainer
var _settlement_scroll: ScrollContainer
var _settlement_body: VBoxContainer
var _settlement_id := ""
var _settlement_title: Label
var _settlement_kind: Label
var _settlement_feedback: Label
var _caravan_notice: Label
var _caravan_notice_link: Button
var _caravan_notice_target := ""
var _settlement_cell: Button
var _rename: Button
var _rename_row: HBoxContainer
var _rename_input: LineEdit
var _rename_submit: Button
var _rename_waiting := false


func mount() -> void:
	_settlement_view = Ui.panel(Ui.box(Color(Ui.SHEET, 1.0), Color.TRANSPARENT, 0, 16, 12))
	_settlement_view.name = "FicheBourg"
	_settlement_view.clip_contents = true
	_settlement_view.hide()
	context.add_child(_settlement_view)
	_settlement_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layout := Ui.stack(8)
	_settlement_view.add_child(layout)
	var navigation := Ui.row(8)
	layout.add_child(navigation)
	_settlement_kind = Ui.label("", 14, Ui.MOSS)
	_settlement_kind.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settlement_kind.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	navigation.add_child(_settlement_kind)
	_settlement_cell = Ui.button("Voir la case")
	_settlement_cell.pressed.connect(func() -> void: context.map.focus_cell_details(_settlement_id))
	navigation.add_child(_settlement_cell)
	var close := Ui.button("Fermer")
	close.pressed.connect(context.dismiss_details)
	navigation.add_child(close)
	var heading := Ui.row(8)
	layout.add_child(heading)
	_settlement_title = Ui.label("", 38, Ui.TEXT, true, true)
	_settlement_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settlement_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_child(_settlement_title)
	_rename = Ui.button("Renommer")
	_rename.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_rename.pressed.connect(_begin_rename)
	heading.add_child(_rename)
	layout.add_child(Ui.Motion.StemRule.new())

	_rename_row = Ui.row(6)
	layout.add_child(_rename_row)
	_rename_input = Ui.name_field()
	_rename_input.text_submitted.connect(_submit_rename)
	_rename_row.add_child(_rename_input)
	_rename_submit = Ui.button("Valider", true)
	_rename_submit.pressed.connect(func() -> void: _submit_rename(_rename_input.text))
	_rename_row.add_child(_rename_submit)
	var cancel := Ui.button("Annuler")
	cancel.pressed.connect(_cancel_rename)
	_rename_row.add_child(cancel)
	_rename_row.hide()
	_settlement_feedback = Ui.label("", 14, Ui.MOSS)
	layout.add_child(_settlement_feedback)
	_caravan_notice = Ui.label("", 14, Ui.MOSS, false, true)
	_caravan_notice.hide()
	layout.add_child(_caravan_notice)
	_caravan_notice_link = action_button(layout, "Ouvrir le bourg", func() -> void:
		context.caravan.open_bourg(_caravan_notice_target))
	_caravan_notice_link.hide()

	_settlement_scroll = ScrollContainer.new()
	_settlement_scroll.name = "ContenuBourg"
	_settlement_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_settlement_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_settlement_scroll.follow_focus = true
	layout.add_child(_settlement_scroll)


func is_open() -> bool:
	return _settlement_view.visible


func show_caravan_notice(message: String, bourg: String) -> void:
	_caravan_notice.text = message
	_caravan_notice.visible = not message.is_empty()
	_caravan_notice_target = bourg
	_caravan_notice_link.visible = not bourg.is_empty() and bourg != _settlement_id


func place_war_notice(notice: Control, home_anchor: Control) -> void:
	var anchor := _caravan_notice if is_open() else home_anchor
	var parent := anchor.get_parent()
	if notice.get_parent() != parent:
		notice.reparent(parent, false)
		parent.move_child(notice, anchor.get_index() + 1)


func fit_keyboard(height: int) -> void:
	if not is_open():
		return
	var scale_y = context.get_viewport().get_screen_transform().get_scale().y
	var inset := maxf(0.0, height / scale_y + context.offset_bottom)
	if _settlement_view.offset_bottom != -inset:
		_settlement_view.offset_bottom = -inset


func present(id: String, keep_scroll: bool) -> void:
	var changed := id != _settlement_id
	if changed:
		_reset_rename()
	_settlement_id = id
	_settlement_view.visible = not id.is_empty()
	if id.is_empty():
		return
	var old_scroll := _settlement_scroll.scroll_vertical if keep_scroll and not changed else 0
	var data := territory_data()
	var city: Dictionary = data["cities"][id]
	var mine: bool = city["seat"] == data["seat"]
	if not mine and _rename_row.visible:
		_reset_rename()
	var capital: bool = id == context.territory_map()["seats"][city["seat"]]["capital"]
	_settlement_kind.text = ("Capitale" if mine else "Capitale alliée") if capital else ("Bourg" if mine else "Bourg allié")
	_settlement_title.text = city["name"]
	_settlement_cell.visible = mine
	_rename.visible = mine and not _rename_row.visible
	_rename_input.editable = not _rename_waiting
	_rename_submit.disabled = _rename_waiting
	_settlement_feedback.text = context._feedback if mine else ""
	if mine and context._remote_play and session.state != "connected" and not context._order_failed:
		_settlement_feedback.text = "Vallée hors connexion"
	_settlement_feedback.visible = not _settlement_feedback.text.is_empty()
	_settlement_feedback.add_theme_color_override("font_color", Ui.ALERT if context._order_failed else Ui.MOSS)
	Ui.single_line(_settlement_feedback)
	if _settlement_body != null:
		_settlement_scroll.remove_child(_settlement_body)
		_settlement_body.queue_free()
	_settlement_body = Ui.stack(12)
	_settlement_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settlement_scroll.add_child(_settlement_body)
	_settlement_scroll.set_deferred("scroll_vertical", old_scroll)
	context.campaigns.add_war_actions(_settlement_body, id)
	if not mine:
		if capital:
			_settlement_body.add_child(Ui.label(Format.residents(city["population"]), 18))
		else:
			_settlement_overview(id, false, {}, city["seat"])
		if not capital and context._remote_play and session.state == "connected":
			context.caravan.add_send_button(_settlement_body, id)
		else:
			_settlement_body.add_child(Ui.label("Lecture seule", 14, Ui.MUTED))
		return

	var world: World = game_world
	var report := Territory.zone_report(world, id, data)
	_settlement_overview(id, capital, report, city["seat"])
	if capital:
		var enter := Ui.button("Entrer dans la cité", true)
		enter.pressed.connect(context.navigate.bind("cité"))
		_settlement_body.add_child(enter)
		context.research.show_territorial(_settlement_body)
	else:
		_specialty_controls(id, city)
		_show_advice(id, data)
		_supply_controls(id, data, _settlement_body)
		_show_zone_report(report, data)
	if changed:
		Ui.Motion.reveal_detail(_settlement_body)


func _begin_rename() -> void:
	_settlement_feedback.hide()
	_rename_input.text = _settlement_title.text
	_rename.hide()
	_rename_row.show()
	_rename_input.grab_focus()
	_rename_input.edit()
	_rename_input.select_all()


func _submit_rename(value: String) -> void:
	if not _rename_waiting and _rename_row.visible:
		context.submit_order(["territoire", "rename", _settlement_id, value])


func wait_for_rename() -> void:
	_rename_waiting = _rename_row.visible


func finish_rename(accepted: bool) -> void:
	if not _rename_waiting:
		return
	_rename_waiting = false
	if accepted:
		_reset_rename()
	else:
		_rename_input.editable = true
		_rename_input.grab_focus()


func _cancel_rename() -> void:
	_reset_rename()
	_rename.show()
	context._feedback = ""
	_settlement_feedback.hide()


func _reset_rename() -> void:
	if _rename_input.has_focus():
		_rename_input.release_focus()
	_rename_row.hide()
	_rename_waiting = false
	_settlement_view.offset_bottom = 0.0


func _settlement_overview(id: String, capital: bool, report: Dictionary, seat: String) -> void:
	var overview := Ui.panel(Ui.box(Ui.BG, Ui.EDGE, 12, 11, 9))
	_settlement_body.add_child(overview)
	var stats := Ui.stack(5)
	overview.add_child(stats)
	var people := Ui.row(8)
	stats.add_child(people)
	people.add_child(Ui.texture_icon(Ui.RESOURCE_EMBLEMS["population"], 24))
	var census := Ui.label("", 16, Ui.TEXT, false, true)
	census.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	people.add_child(census)
	stats.add_child(Ui.rule())
	var food_row := Ui.row(8)
	stats.add_child(food_row)
	food_row.add_child(Ui.texture_icon(Ui.RESOURCE_EMBLEMS["vivres"], 24))
	var granary := Ui.label("", 16, Ui.MOSS, false, true)
	granary.name = "VivresBourg"
	granary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	food_row.add_child(granary)
	context.live_updates.append(func() -> void:
		var data := Territory.seat_view(context.territory_map(), seat, false)
		var city: Dictionary = data["cities"][id]
		var remote_bourg: bool = context._remote_play and not capital
		var estimate: Dictionary = context._remote_territory.get("bourg_food", {}).get(id, {}) if remote_bourg else {}
		var rates := estimate
		if not remote_bourg or (estimate.is_empty() and seat == context.territory_seat()):
			rates = Territory.food(game_world, id, data)
		var balance: float = rates.get("balance", 0.0)
		var stock: float = game_world.resources["vivres"] if capital else rates.get("stock", city["food"])
		var residents: int = game_world.population if capital else city["population"]
		census.text = Format.residents(residents)
		if seat == context.territory_seat() and rates.has("housing"):
			census.text = Format.population(residents, rates["housing"])
		if not report.is_empty():
			census.text += " · %s postes occupés" % report["workers"]
		granary.text = "Vivres : %s" % Format.decimal(stock)
		if rates.has("balance"):
			granary.text += " · %s/h" % Format.signed(balance)
		if balance < 0.0:
			granary.text += " · " + Format.depletion(stock, balance).to_lower()
		if remote_bourg:
			granary.text += context.caravan.food_estimate_note(estimate)
		granary.add_theme_color_override("font_color", Ui.ALERT if balance < 0.0 else Ui.MOSS))


func _specialty_controls(id: String, city: Dictionary) -> void:
	var block := Ui.stack(5)
	_settlement_body.add_child(block)
	block.add_child(Ui.label("Spécialité · %s" % Territory.SPECIALTIES[city["specialty"]], 16, Ui.TEXT, false, true))
	var specialties := GridContainer.new()
	specialties.columns = 4
	specialties.add_theme_constant_override("h_separation", 5)
	block.add_child(specialties)
	for kind in Territory.SPECIALTIES:
		var choice := Ui.button(Territory.SPECIALTIES[kind], city["specialty"] == kind)
		choice.add_theme_font_size_override("font_size", 13)
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.pressed.connect(context.submit_order.bind(["territoire", "specialty", id, kind]))
		specialties.add_child(choice)


func _show_advice(id: String, data: Dictionary) -> void:
	var section := Ui.stack(6)
	section.name = "ConseilsBourg"
	_settlement_body.add_child(section)
	section.add_child(Ui.label("Conseils", 28, Ui.GOLD, true))
	var cards := Ui.stack(6)
	section.add_child(cards)
	var displayed: Array[Dictionary] = Territory.zone_advice(game_world, id, data)
	_fill_advice(cards, displayed)
	context.live_updates.append(func() -> void:
		var advice := Territory.zone_advice(game_world, id, territory_data())
		if displayed != advice:
			displayed.assign(advice)
			_fill_advice(cards, displayed))


func _fill_advice(cards: VBoxContainer, advice: Array[Dictionary]) -> void:
	for child in cards.get_children():
		cards.remove_child(child)
		child.queue_free()
	for item in advice:
		var card := Ui.panel(Ui.box(Ui.PANEL, Ui.LINE, 12, 9, 8))
		cards.add_child(card)
		var row := Ui.row(8)
		card.add_child(row)
		var text := Ui.label(item["text"], 14, Ui.TEXT, false, true)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(text)
		var action: Button
		if item.has("order"):
			var order: Array = item["order"]
			var captions := {"supply": "Ravitailler", "workers": "Affecter", "claim": "Rattacher", "specialty": "Spécialiser"}
			action = Ui.button(captions.get(order[0], "Appliquer"), true)
			action.pressed.connect(context.submit_order.bind(["territoire"] + order))
		else:
			action = Ui.button("Voir sur la carte")
			action.pressed.connect(context.map.focus_cell_details.bind(item["focus"]))
		action.add_theme_font_size_override("font_size", 13)
		action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(action)


func _show_zone_report(report: Dictionary, data: Dictionary) -> void:
	_settlement_body.add_child(Ui.Motion.StemRule.new())
	_settlement_body.add_child(Ui.label("Rapport de zone", 29, Ui.GOLD, true))
	var threats := Ui.stack(5)
	_settlement_body.add_child(threats)
	threats.add_child(Ui.label("Menaces connues", 18))
	var has_hostile := false
	var has_ally_border := false
	for threat: Dictionary in report["threats"]:
		if threat["kind"] == "border":
			has_ally_border = true
			continue
		has_hostile = true
		_show_threat(threats, threat)
	if has_ally_border and context._remote_play:
		_settlement_body.add_child(Ui.label("Territoire voisin", 18, Ui.MOSS))
		var ally: String = context.caravan.city_name(context.caravan.ally_capital())
		_settlement_body.add_child(Ui.label("Frontière avec %s, votre alliée" % ally, 14, Ui.TEXT, false, true))
	if not has_hostile:
		threats.add_child(Ui.label("Aucune menace repérée.", 14, Ui.MUTED))

	var essences := Ui.stack(5)
	_settlement_body.add_child(essences)
	essences.add_child(Ui.label("Essences proches", 18, Ui.GOLD))
	if report["essences"].is_empty():
		essences.add_child(Ui.label("Aucune essence repérée.", 14, Ui.MUTED))
	for id: String in report["essences"]:
		_report_deposit(essences, id, report["essences"][id], data, true)

	var deposits := Ui.stack(4)
	_settlement_body.add_child(deposits)
	deposits.add_child(Ui.label("Gisements", 18))
	var sites: Dictionary = report["deposits"]
	var ids: Array = sites.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return sites[a]["distance"] < sites[b]["distance"])
	for id: String in ids:
		if not report["essences"].has(id):
			_report_deposit(deposits, id, sites[id], data, false)


func _report_deposit(parent: VBoxContainer, id: String, site: Dictionary, data: Dictionary, essence: bool) -> void:
	var resource: String = site["resource"]
	var row := Ui.row(8)
	if essence:
		var highlight := Ui.panel(Ui.box(Ui.BG, Ui.GOLD, 10, 8, 6))
		parent.add_child(highlight)
		highlight.add_child(row)
	else:
		parent.add_child(Ui.rule())
		parent.add_child(row)
	row.add_child(Ui.texture_icon(Ui.RESOURCE_EMBLEMS[resource], 25))
	var details := Ui.stack(1)
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(details)
	var city: Dictionary = data["cities"].get(id, {})
	details.add_child(Ui.label(city.get("name", Map.title(id)), 15, Ui.TEXT, false, true))
	var name: String = game_world.resource_name(resource)
	details.add_child(Ui.label("%s · Richesse %s par habitant et par heure" % [name, Format.decimal(site["richness"])],
		13, Ui.GOLD if essence else Ui.MUTED, false, true))
	var owner: Dictionary = data["cities"].get(site["city"], {})
	if not owner.is_empty() and owner["seat"] != data["seat"]:
		details.add_child(Ui.label("Terres alliées · production privée", 13, Ui.MUTED, false, true))
	else:
		details.add_child(Ui.label("%s / %s postes · Production %s par heure" % [site["workers"], site["slots"],
			Format.decimal(site["production"])], 13, Ui.MOSS, false, true))


func _show_threat(parent: VBoxContainer, threat: Dictionary) -> void:
	var level := "Modéré"
	var kind := "Cité bot"
	var color := Ui.GOLD
	match threat["kind"]:
		"raid":
			kind = "Site de raid"
			if threat.get("protected", false):
				level = "Protégé"
				color = Ui.MOSS
			elif threat.has("raid_at"):
				level = "Élevé"
				color = Ui.ALERT
	var row := Ui.row(8)
	parent.add_child(row)
	var description := Ui.label("%s · %s" % [kind, threat["name"]], 14, Ui.TEXT, false, true)
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(description)
	row.add_child(Ui.label(level, 13, color))


func _supply_controls(id: String, data: Dictionary, parent: VBoxContainer) -> void:
	var home: Dictionary = data["cities"][data["capital"]]
	if data["supplies"].has(id):
		context.shell.territory_clock("Caravane de vivres", data["supplies"][id]["end"], parent)
	else:
		var shipment := Ui.stack(3)
		parent.add_child(shipment)
		var supply := Ui.button("Envoyer %s vivres" % Territory.SUPPLY_AMOUNT, false, "marché")
		supply.pressed.connect(context.submit_order.bind(["territoire", "supply", id]))
		shipment.add_child(supply)
		var source := Ui.label("Depuis le grenier de " + String(home["name"]), 13, Ui.MUTED, false, true)
		source.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		shipment.add_child(source)
		context.live_updates.append(func() -> void:
			supply.disabled = float(territory_data()["cities"][data["capital"]]["food"]) < Territory.SUPPLY_AMOUNT)
	if data["cities"][id]["specialty"] == "recherche":
		parent.add_child(Ui.label("Les savants accélèrent la recherche financée à " + String(home["name"]) + ".",
			14, Ui.MOSS, false, true))
