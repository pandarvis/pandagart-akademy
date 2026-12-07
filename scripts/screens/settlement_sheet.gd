extends "res://scripts/screens/screen.gd"

const Map = preload("res://scripts/territory_map.gd")
const Format = preload("res://scripts/ui_format.gd")
const SafeArea = preload("res://scripts/safe_area.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")


const DioramaData = preload("res://scripts/tile_diorama_data.gd")

var diorama_slot: Control
var _settlement_view: PanelContainer
var _settlement_scroll: ScrollContainer
var _settlement_body: VBoxContainer
var _settlement_id := ""
var _settlement_title: Label
var _settlement_kind: Label
var help_row: HBoxContainer
var _settlement_close: Button
var _settlement_footer: VBoxContainer
var _settlement_action: VBoxContainer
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
var _keyboard_inset := 0


func mount() -> void:
	_settlement_view = Ui.panel(Ui.parchment(24, 21))
	_settlement_view.name = "FicheBourg"
	_settlement_view.clip_contents = true
	_settlement_view.hide()
	context.add_child(_settlement_view)
	_settlement_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layout := Ui.stack(8)
	_settlement_view.add_child(layout)
	var header := Fiche.header("", "", Ui.NAV_EMBLEMS["cité"], context.dismiss_details)
	layout.add_child(header)
	_settlement_title = header.find_child("Titre", true, false)
	_settlement_kind = header.find_child("Contexte", true, false)
	_settlement_kind.show()
	_settlement_close = header.get_node("Fermer")
	layout.add_child(Fiche.rule())
	diorama_slot = Control.new()
	diorama_slot.name = "CadreDioramaBourg"
	diorama_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(diorama_slot)
	_settlement_view.resized.connect(_fit_diorama)
	_fit_diorama()
	var navigation := Ui.row(8)
	layout.add_child(navigation)
	_settlement_cell = Fiche.button("Voir la case")
	_settlement_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settlement_cell.pressed.connect(func() -> void: context.map.focus_cell_details(_settlement_id))
	navigation.add_child(_settlement_cell)
	_rename = Fiche.button("Renommer")
	_rename.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rename.pressed.connect(_begin_rename)
	navigation.add_child(_rename)
	help_row = Ui.row(0)
	help_row.alignment = BoxContainer.ALIGNMENT_END
	help_row.size_flags_horizontal = Control.SIZE_SHRINK_END
	navigation.add_child(help_row)

	_rename_row = Ui.row(6)
	layout.add_child(_rename_row)
	_rename_input = Ui.name_field()
	Fiche.style_field(_rename_input)
	_rename_input.text_submitted.connect(_submit_rename)
	_rename_row.add_child(_rename_input)
	var cancel := Fiche.button("Annuler")
	cancel.pressed.connect(_cancel_rename)
	_rename_row.add_child(cancel)
	_rename_row.hide()
	_settlement_feedback = Fiche.words("", "caption", Fiche.GREEN)
	layout.add_child(_settlement_feedback)
	_caravan_notice = Fiche.words("", "caption", Fiche.GREEN)
	_caravan_notice.hide()
	layout.add_child(_caravan_notice)
	_caravan_notice_link = action_button(layout, "Ouvrir le bourg", func() -> void:
		context.caravan.open_bourg(_caravan_notice_target), false, true)
	_caravan_notice_link.hide()

	_settlement_scroll = ScrollContainer.new()
	_settlement_scroll.name = "ContenuBourg"
	_settlement_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_settlement_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_settlement_scroll.follow_focus = true
	layout.add_child(_settlement_scroll)
	_settlement_footer = Ui.stack(4)
	layout.add_child(_settlement_footer)
	var rename_footer := Ui.stack(4)
	layout.add_child(rename_footer)
	_rename_submit = Fiche.footer_button(rename_footer, "Valider", func() -> void: _submit_rename(_rename_input.text))
	rename_footer.hide()


func _fit_diorama() -> void:
	diorama_slot.custom_minimum_size.y = clampf(_settlement_view.size.y * 0.30, 100, 286)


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


func fit_safe_area() -> void:
	var insets: Vector4i = context.safe_insets
	insets.w = maxi(0, insets.w - _keyboard_inset)
	_settlement_view.offset_bottom = -_keyboard_inset
	_settlement_view.add_theme_stylebox_override("panel", Ui.parchment(24, 21, insets))


func fit_keyboard(height: int) -> void:
	var inset := SafeArea.keyboard_inset(context.get_viewport(), height) if is_open() else 0
	if _keyboard_inset != inset:
		_keyboard_inset = inset
		fit_safe_area()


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
	var display := DioramaData.read(context, id)
	var city_info: Dictionary = display.city
	_settlement_kind.text = "Capitale" if capital else "Bourg"
	if not mine:
		var capital_id: String = context.territory_map().seats[city.seat].capital
		_settlement_kind.text += " · La cité de " + String(data.cities[capital_id].name)
	if not city_info.is_empty():
		_settlement_kind.text += " · " + String(city_info.rank_text)
	diorama_slot.visible = not _rename_row.visible
	_settlement_title.text = city["name"]
	_settlement_close.accessibility_name = "Fermer la fiche " + _settlement_title.text
	_settlement_cell.visible = mine
	_rename.visible = mine and not _rename_row.visible
	_rename_input.editable = not _rename_waiting
	Fiche.availability(_rename_submit, "Envoi en cours" if _rename_waiting else "")
	_settlement_feedback.text = context._feedback if mine else ""
	if mine and context._remote_play and session.state != "connected" and not context._order_failed:
		_settlement_feedback.text = "Vallée hors connexion"
	_settlement_feedback.visible = not _settlement_feedback.text.is_empty()
	_settlement_feedback.add_theme_color_override("font_color", Fiche.RED if context._order_failed else Fiche.GREEN)
	if _settlement_body != null:
		_settlement_scroll.remove_child(_settlement_body)
		_settlement_body.queue_free()
	_settlement_body = Ui.stack(12)
	_settlement_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settlement_scroll.add_child(_settlement_body)
	_settlement_scroll.set_deferred("scroll_vertical", old_scroll)
	if is_instance_valid(_settlement_action):
		_settlement_footer.remove_child(_settlement_action)
		_settlement_action.queue_free()
	_settlement_action = Ui.stack(4)
	_settlement_action.hide()
	_settlement_footer.add_child(_settlement_action)
	for group: Dictionary in display.troops:
		_settlement_body.add_child(Fiche.words(DioramaData.army_text(group), "caption"))
	context.campaigns.add_war_actions(_settlement_body, id)
	if capital:
		# Fiche d’un joueur (sa capitale) : diplomatie avec l’autre siège, ou ses propres guerres et tributs.
		destination_link(_settlement_body, "Diplomatie", context.diplomacy.open.bind({"nation": city["seat"]}), true)
	if not mine:
		if capital:
			_settlement_body.add_child(Fiche.words(Format.residents(city["population"])))
		else:
			_settlement_overview(id, false, {}, city["seat"])
		if not capital and context._remote_play and session.state == "connected":
			context.caravan.add_send_button(_settlement_body, id, _settlement_action)
		else:
			_settlement_body.add_child(Fiche.words("Lecture seule", "caption", Fiche.SECONDARY))
		return

	var world: World = game_world
	var report := Territory.zone_report(world, id, data)
	_settlement_overview(id, capital, report, city["seat"])
	if capital:
		Fiche.footer_button(_settlement_action, "Entrer dans la cité", context.navigate.bind("cité"))
		context.research.show_territorial(_settlement_body, true)
	else:
		# Une fièvre en cours passe avant tout le reste de la fiche (hero_events.gd).
		_fever_controls(id, data, _settlement_body)
		_specialty_controls(id, city)
		_supply_controls(id, data, _settlement_body)
		_show_advice(id, data)
		_show_zone_report(report, data)
	if changed:
		Ui.Motion.reveal_detail(_settlement_body)


func _begin_rename() -> void:
	diorama_slot.hide()
	_settlement_feedback.hide()
	_rename_input.text = _settlement_title.text
	_rename.hide()
	_rename_row.show()
	_settlement_footer.hide()
	(_rename_submit.get_parent() as Control).show()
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
	diorama_slot.show()
	_settlement_footer.show()
	(_rename_submit.get_parent() as Control).hide()
	_rename_waiting = false
	_settlement_view.offset_bottom = 0.0


func _settlement_overview(id: String, capital: bool, report: Dictionary, seat: String) -> void:
	var overview := Ui.panel(Ui.box(Fiche.CLEAR, Fiche.RULE, 7, 11, 9))
	_settlement_body.add_child(overview)
	var stats := Ui.stack(5)
	overview.add_child(stats)
	var people := Ui.row(8)
	stats.add_child(people)
	people.add_child(Ui.texture_icon(Ui.RESOURCE_EMBLEMS["population"], 24))
	var census := Fiche.words("")
	census.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	people.add_child(census)
	stats.add_child(Fiche.rule())
	var food_row := Ui.row(8)
	stats.add_child(food_row)
	food_row.add_child(Ui.texture_icon(Ui.RESOURCE_EMBLEMS["vivres"], 24))
	var granary := Fiche.words("", "body", Fiche.GREEN)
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
			census.text += " · %s postes occupés" % Format.grouped(report["workers"])
		granary.text = "Repas · %s" % Format.resource_quantity("vivres", stock)
		if rates.has("balance"):
			granary.text += " · %s/h" % Format.signed(balance)
		if balance < 0.0:
			granary.text += " · " + Format.depletion(stock, balance).to_lower()
		if remote_bourg:
			granary.text += context.caravan.food_estimate_note(estimate)
		granary.add_theme_color_override("font_color", Fiche.RED if balance < 0.0 else Fiche.GREEN))


func _specialty_controls(id: String, city: Dictionary) -> void:
	var block := Ui.stack(5)
	_settlement_body.add_child(block)
	block.add_child(Fiche.words("Spécialité · %s" % Territory.SPECIALTIES[city["specialty"]]))
	var specialties := GridContainer.new()
	specialties.columns = 2
	specialties.add_theme_constant_override("h_separation", 5)
	block.add_child(specialties)
	for kind in Territory.SPECIALTIES:
		var choice := Fiche.selection(Territory.SPECIALTIES[kind], "Specialite_" + kind, city["specialty"] == kind,
			context.submit_order.bind(["territoire", "specialty", id, kind]))
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		specialties.add_child(choice)


func _show_advice(id: String, data: Dictionary) -> void:
	var section := Ui.stack(6)
	section.name = "ConseilsBourg"
	_settlement_body.add_child(section)
	section.add_child(Fiche.words("Conseils", "section", Fiche.GREEN))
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
		var card := Ui.panel(Ui.box(Fiche.CLEAR, Fiche.RULE, 7, 9, 8))
		cards.add_child(card)
		var row := Ui.row(8)
		card.add_child(row)
		var text := Fiche.words(item["text"], "caption")
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(text)
		var action: Button
		if item.has("order"):
			var order: Array = item["order"]
			var captions := {"supply": "Ravitailler", "workers": "Affecter", "claim": "Rattacher", "specialty": "Spécialiser"}
			action = Fiche.button(captions.get(order[0], "Appliquer"))
			action.pressed.connect(context.submit_order.bind(["territoire"] + order))
		else:
			action = Fiche.button("Voir sur la carte")
			action.pressed.connect(context.map.focus_cell_details.bind(item["focus"]))
		action.add_theme_font_size_override("font_size", 13)
		action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(action)


func _show_zone_report(report: Dictionary, data: Dictionary) -> void:
	_settlement_body.add_child(Fiche.rule())
	_settlement_body.add_child(Fiche.words("Rapport de zone", "section", Fiche.GREEN))
	var threats := Ui.stack(5)
	_settlement_body.add_child(threats)
	threats.add_child(Fiche.words("Menaces connues"))
	var has_hostile := false
	var has_ally_border := false
	for threat: Dictionary in report["threats"]:
		if threat["kind"] == "border":
			has_ally_border = true
			continue
		has_hostile = true
		_show_threat(threats, threat)
	if has_ally_border and context._remote_play:
		_settlement_body.add_child(Fiche.words("Territoire voisin", "body", Fiche.GREEN))
		var ally: String = context.caravan.city_name(context.caravan.ally_capital())
		_settlement_body.add_child(Fiche.words("Frontière avec la cité de %s" % ally, "caption"))
	if not has_hostile:
		threats.add_child(Fiche.words("Aucune menace repérée.", "caption", Fiche.SECONDARY))

	var essences := Ui.stack(5)
	_settlement_body.add_child(essences)
	essences.add_child(Fiche.words("Essences proches", "body", Fiche.GREEN))
	if report["essences"].is_empty():
		essences.add_child(Fiche.words("Aucune essence repérée.", "caption", Fiche.SECONDARY))
	for id: String in report["essences"]:
		_report_deposit(essences, id, report["essences"][id], data, true)

	var deposits := Ui.stack(4)
	_settlement_body.add_child(deposits)
	deposits.add_child(Fiche.words("Gisements"))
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
		var highlight := Ui.panel(Ui.box(Fiche.SOFT, Fiche.RULE, 7, 8, 6))
		parent.add_child(highlight)
		highlight.add_child(row)
	else:
		parent.add_child(Fiche.rule())
		parent.add_child(row)
	row.add_child(Ui.texture_icon(Ui.RESOURCE_EMBLEMS[resource], 25))
	var details := Ui.stack(1)
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(details)
	var city: Dictionary = data["cities"].get(id, {})
	details.add_child(Fiche.words(city.get("name", Map.title(id))))
	var name: String = game_world.resource_name(resource)
	details.add_child(Fiche.words("%s · Rendement %s/h pour 1 000 travailleurs" % [name, Format.resource_quantity(site["resource"], site["richness"])], "caption", Fiche.GREEN if essence else Fiche.SECONDARY))
	var owner: Dictionary = data["cities"].get(site["city"], {})
	if not owner.is_empty() and owner["seat"] != data["seat"]:
		details.add_child(Fiche.words("Terres de la cité de %s · production privée" % owner.name, "caption", Fiche.SECONDARY))
	else:
		details.add_child(Fiche.words("%s postes · Production %s par heure" % [Format.people_pair(site["workers"], site["slots"]),
			Format.resource_quantity(site["resource"], site["production"])], "caption", Fiche.GREEN))


func _show_threat(parent: VBoxContainer, threat: Dictionary) -> void:
	var level := "Modéré"
	var kind := "Cité bot"
	var color := Fiche.GREEN
	match threat["kind"]:
		"raid":
			kind = "Site de raid"
			if threat.get("protected", false):
				level = "Protégé"
				color = Fiche.GREEN
			elif threat.has("raid_at"):
				level = "Élevé"
				color = Fiche.RED
	var row := Ui.row(8)
	parent.add_child(row)
	var description := Fiche.words("%s · %s" % [kind, threat["name"]], "caption")
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(description)
	row.add_child(Fiche.words(level, "caption", color))


## Fièvre du bourg (hero_events.gd) : l’alerte, le délai, les herbes à envoyer depuis la capitale ; puis
## la caravane d’herbes en route, ou la baisse de production qui suit une fièvre manquée.
func _fever_controls(id: String, data: Dictionary, parent: VBoxContainer) -> void:
	var world: World = game_world
	var fever := HeroEvents.active_fever(world, id)
	var weakened := HeroEvents.penalty(world, id)
	if fever.is_empty() and weakened.is_empty():
		return
	var box := Ui.panel(Ui.box(Color(Fiche.RED, 0.08), Fiche.RED, 7, 12, 9))
	box.name = "Fievre"
	parent.add_child(box)
	var lines := Ui.stack(4)
	box.add_child(lines)
	if fever.is_empty():
		lines.add_child(Fiche.words("Convalescence après la fièvre", "section", Fiche.RED))
		var left := Format.duration(int(weakened["until"]) - world.now)
		lines.add_child(Fiche.words("Les malades guérissent lentement : %d %% de vivres en moins encore %s." % [
			roundi(100.0 * (1.0 - HeroEvents.FEVER_PRODUCTION)), left]))
		return
	lines.add_child(Fiche.words("Fièvre " + HeroEvents.at_place(fever["name"]), "section", Fiche.RED))
	if fever.has("remedy"):
		lines.add_child(Fiche.words("Les herbes sont en route. Une guérisseuse les accompagne peut-être…"))
		context.shell.show_progress(_settlement_action, "Caravane d’herbes", fever["remedy"]["sent_at"],
			fever["remedy"]["arrives_at"])
		return
	lines.add_child(Fiche.words("Les habitants tombent malades. Envoyez %d herbes avant la fin de la fièvre : une guérisseuse pourrait répondre à l’appel." % HeroEvents.FEVER_HERBS))
	var countdown := Fiche.words("", "caption", Fiche.RED)
	countdown.name = "FinFievre"
	lines.add_child(countdown)
	var home: Dictionary = data["cities"][data["capital"]]
	lines.add_child(Fiche.words("Depuis la réserve de " + String(home["name"]), "caption", Fiche.SECONDARY))
	var stock := Fiche.cost("herbes", world.resource_name("herbes"), world.resources["herbes"], HeroEvents.FEVER_HERBS)
	lines.add_child(stock)
	var order := ["territoire", "remedy", id]
	var send := Fiche.footer_button(_settlement_action, "Envoyer %d herbes" % HeroEvents.FEVER_HERBS,
		context.submit_order.bind(order))
	send.name = "EnvoyerHerbes"
	var hint := Fiche.words("", "caption", Fiche.RED)
	_settlement_action.add_child(hint)
	var refresh := func() -> void:
		var left := int(fever["deadline"]) - game_world.now
		countdown.text = "Fin de la fièvre dans %s" % Format.duration(left)
		Fiche.update_cost(stock, "herbes", game_world.resources["herbes"], HeroEvents.FEVER_HERBS)
		var arrival: int = game_world.now + Territory._supply_duration(game_world, territory_data(), id)
		var reason: String = context.shell.action_reason(order,
			func() -> String: return HeroEvents.remedy_blocker(game_world, id, arrival))
		Fiche.availability(send, reason)
		hint.text = reason
		hint.visible = not reason.is_empty()
	refresh.call()
	context.live_updates.append(refresh)


func _supply_controls(id: String, data: Dictionary, parent: VBoxContainer) -> void:
	var home: Dictionary = data["cities"][data["capital"]]
	if data["supplies"].has(id):
		var trip: Dictionary = data["supplies"][id]
		context.shell.show_progress(_settlement_action, "Caravane de repas", trip["start"], trip["end"])
	else:
		var order := ["territoire", "supply", id]
		var supply := Fiche.footer_button(_settlement_action, "Envoyer %s repas" % Format.grouped(Territory.SUPPLY_AMOUNT),
			context.submit_order.bind(order))
		parent.add_child(Fiche.rule())
		parent.add_child(Fiche.words("Ravitaillement", "section"))
		parent.add_child(Fiche.words("Depuis le grenier de " + String(home["name"]), "caption", Fiche.SECONDARY))
		parent.add_child(Fiche.words("Stock / requis", "caption", Fiche.SECONDARY))
		var stock := Fiche.cost("vivres", "Repas", home["food"], Territory.SUPPLY_AMOUNT)
		parent.add_child(stock)
		var hint := Fiche.words("", "caption", Fiche.RED)
		_settlement_action.add_child(hint)
		context.live_updates.append(func() -> void:
			var amount := float(territory_data()["cities"][data["capital"]]["food"])
			Fiche.update_cost(stock, "vivres", amount, Territory.SUPPLY_AMOUNT)
			var reason: String = context.shell.action_reason(order)
			if reason.is_empty() and amount < Territory.SUPPLY_AMOUNT:
				reason = "Repas insuffisants à la capitale."
			Fiche.availability(supply, reason)
			hint.text = reason
			hint.visible = not reason.is_empty())

	if data["cities"][id]["specialty"] == "recherche":
		parent.add_child(Fiche.words("Les savants accélèrent la recherche financée à " + String(home["name"]) + ".", "caption", Fiche.GREEN))
