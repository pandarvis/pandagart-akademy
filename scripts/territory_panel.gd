extends RefCounted

const Map = preload("res://scripts/territory_map.gd")
const Territory = preload("res://scripts/territory.gd")
const Ui = preload("res://scripts/ui.gd")
const World = preload("res://scripts/world.gd")

var _game: Control
var _settlement_view: PanelContainer
var _settlement_scroll: ScrollContainer
var _settlement_body: VBoxContainer
var _settlement_id := ""
var _settlement_title: Label
var _settlement_kind: Label
var _settlement_feedback: Label
var _caravan_notice: Label
var _settlement_cell: Button
var _rename: Button
var _rename_row: HBoxContainer
var _rename_input: LineEdit
var _rename_submit: Button
var _rename_waiting := false


func _init(game: Control) -> void:
	_game = game


func _data() -> Dictionary:
	return Territory.seat_view(_game._territory_map(), _game._territory_seat())


func mount_settlement() -> void:
	_settlement_view = Ui.panel(Ui.box(Color(Ui.SHEET, 1.0), Color.TRANSPARENT, 0, 16, 12))
	_settlement_view.name = "FicheBourg"
	_settlement_view.clip_contents = true
	_settlement_view.hide()
	_game.add_child(_settlement_view)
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
	_settlement_cell.pressed.connect(func() -> void: _game._open_deposit_cell(_settlement_id))
	navigation.add_child(_settlement_cell)
	var close := Ui.button("Fermer")
	close.pressed.connect(_game._dismiss_details)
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

	_settlement_scroll = ScrollContainer.new()
	_settlement_scroll.name = "ContenuBourg"
	_settlement_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_settlement_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_settlement_scroll.follow_focus = true
	layout.add_child(_settlement_scroll)


func settlement_open() -> bool:
	return _settlement_view.visible


func show_caravan_notice(message: String) -> void:
	_caravan_notice.text = message
	_caravan_notice.visible = not message.is_empty()


func fit_keyboard(height: int) -> void:
	if not settlement_open():
		return
	var scale_y := _game.get_viewport().get_screen_transform().get_scale().y
	var inset := maxf(0.0, height / scale_y + _game.offset_bottom)
	if _settlement_view.offset_bottom != -inset:
		_settlement_view.offset_bottom = -inset


func present_settlement(id: String, keep_scroll: bool) -> void:
	var changed := id != _settlement_id
	if changed:
		_reset_rename()
	_settlement_id = id
	_settlement_view.visible = not id.is_empty()
	if id.is_empty():
		return
	var old_scroll := _settlement_scroll.scroll_vertical if keep_scroll and not changed else 0
	var data := _data()
	var city: Dictionary = data["cities"][id]
	var mine: bool = city["seat"] == data["seat"]
	if not mine and _rename_row.visible:
		_reset_rename()
	var capital: bool = id == _game._territory_map()["seats"][city["seat"]]["capital"]
	_settlement_kind.text = ("Capitale" if mine else "Capitale alliée") if capital else ("Bourg" if mine else "Bourg allié")
	_settlement_title.text = city["name"]
	_settlement_cell.visible = mine
	_rename.visible = mine and not _rename_row.visible
	_rename_input.editable = not _rename_waiting
	_rename_submit.disabled = _rename_waiting
	_settlement_feedback.text = _game._feedback if mine else ""
	if mine and _game._remote_play and _game._valley.state != "connected" and not _game._order_failed:
		_settlement_feedback.text = "Vallée hors connexion"
	_settlement_feedback.visible = not _settlement_feedback.text.is_empty()
	_settlement_feedback.add_theme_color_override("font_color", Ui.ALERT if _game._order_failed else Ui.MOSS)
	Ui.single_line(_settlement_feedback)
	if _settlement_body != null:
		_settlement_scroll.remove_child(_settlement_body)
		_settlement_body.queue_free()
	_settlement_body = Ui.stack(12)
	_settlement_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settlement_scroll.add_child(_settlement_body)
	_settlement_scroll.set_deferred("scroll_vertical", old_scroll)
	if not mine:
		_settlement_body.add_child(Ui.label("%s habitants" % int(city["population"]), 18))
		if not capital and _game._remote_play and _game._valley.state == "connected":
			_game._add_caravan_button(_settlement_body, id)
		else:
			_settlement_body.add_child(Ui.label("Lecture seule", 14, Ui.MUTED))
		return

	var world: World = _game.world
	var report := Territory.zone_report(world, id, data)
	_settlement_overview(id, capital, report)
	if capital:
		var enter := Ui.button("Entrer dans la cité", true)
		enter.pressed.connect(_game._select_view.bind("cité"))
		_settlement_body.add_child(enter)
		show_research(_settlement_body)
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
		_game._apply(["territoire", "rename", _settlement_id, value])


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
	_game._feedback = ""
	_settlement_feedback.hide()


func _reset_rename() -> void:
	if _rename_input.has_focus():
		_rename_input.release_focus()
	_rename_row.hide()
	_rename_waiting = false
	_settlement_view.offset_bottom = 0.0


func _settlement_overview(id: String, capital: bool, report: Dictionary) -> void:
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
	food_row.add_child(Ui.label("Vivres", 16))
	var granary := Ui.label("", 16, Ui.MOSS, false, true)
	granary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	granary.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	food_row.add_child(granary)
	var autonomy := Ui.label("", 14, Ui.ALERT, false, true)
	autonomy.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stats.add_child(autonomy)
	_game._live_updates.append(func() -> void:
		var data := _data()
		var city: Dictionary = data["cities"][id]
		var rates := Territory.food(_game.world, id, data)
		var balance: float = rates["balance"]
		var stock: float = city["food"]
		census.text = "%s / %s habitants" % [int(city["population"]), rates["housing"]]
		if not capital:
			census.text += " · %s postes occupés" % report["workers"]
		granary.text = "%s en réserve · %s%s/h" % [_game._decimal(snappedf(stock, 0.1)),
			"+" if balance >= 0.0 else "−", _game._decimal(absf(balance))]
		granary.add_theme_color_override("font_color", Ui.ALERT if balance < 0.0 else Ui.MOSS)
		autonomy.visible = balance < 0.0
		autonomy.text = "Autonomie · %s h" % _game._decimal(snappedf(stock / -balance, 0.1)) if balance < 0.0 else "")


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
		choice.pressed.connect(_game._apply.bind(["territoire", "specialty", id, kind]))
		specialties.add_child(choice)


func _show_advice(id: String, data: Dictionary) -> void:
	var section := Ui.stack(6)
	section.name = "ConseilsBourg"
	_settlement_body.add_child(section)
	section.add_child(Ui.label("Conseils", 28, Ui.GOLD, true))
	var cards := Ui.stack(6)
	section.add_child(cards)
	var displayed: Array[Dictionary] = Territory.zone_advice(_game.world, id, data)
	_fill_advice(cards, displayed)
	_game._live_updates.append(func() -> void:
		var advice := Territory.zone_advice(_game.world, id, _data())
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
			action.pressed.connect(_game._apply.bind(["territoire"] + order))
		else:
			action = Ui.button("Voir sur la carte")
			action.pressed.connect(_game._open_deposit_cell.bind(item["focus"]))
		action.add_theme_font_size_override("font_size", 13)
		action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(action)


func _show_zone_report(report: Dictionary, data: Dictionary) -> void:
	_settlement_body.add_child(Ui.Motion.StemRule.new())
	_settlement_body.add_child(Ui.label("Rapport de zone", 29, Ui.GOLD, true))
	var threats := Ui.stack(5)
	_settlement_body.add_child(threats)
	threats.add_child(Ui.label("Menaces connues", 18))
	if report["threats"].is_empty():
		threats.add_child(Ui.label("Aucune menace repérée.", 14, Ui.MUTED))
	for threat: Dictionary in report["threats"]:
		_show_threat(threats, threat)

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
	var name: String = _game.world.resource_name(resource)
	details.add_child(Ui.label("%s · Richesse %s / homme / h" % [name, _game._decimal(site["richness"])],
		13, Ui.GOLD if essence else Ui.MUTED, false, true))
	var owner: Dictionary = data["cities"].get(site["city"], {})
	if not owner.is_empty() and owner["seat"] != data["seat"]:
		details.add_child(Ui.label("Terres alliées · production privée", 13, Ui.MUTED, false, true))
	else:
		details.add_child(Ui.label("%s / %s postes · Production %s/h" % [site["workers"], site["slots"],
			_game._decimal(site["production"])], 13, Ui.MOSS, false, true))


func _show_threat(parent: VBoxContainer, threat: Dictionary) -> void:
	var level := "Modéré"
	var kind := "Cité bot"
	var color := Ui.GOLD
	match threat["kind"]:
		"border":
			level = "Faible"
			kind = "Frontière alliée"
			color = Ui.MOSS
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


func show_cell(id: String) -> void:
	if not Map.valid(id):
		return
	var world: World = _game.world
	var atlas: Dictionary = _game._territory_map()
	var data := Territory.seat_view(atlas, _game._territory_seat())
	var terrain := Map.terrain(Map.coordinates(id))
	var desc: String = Map.TERRAINS[terrain]
	var kingdom: Dictionary = data["kingdoms"].get(id, {})
	if not kingdom.is_empty():
		_game._heading(kingdom["name"], "Cité indépendante")
		show_deposit(id, Territory.deposit(world, id, data))
		_game._options.add_child(Ui.label("Un bourg humain du Val.", 15, Ui.MUTED, false, true))
		return
	var owned: Dictionary = data["tiles"].get(id, {})
	var settlement: Dictionary = data["cities"].get(id, {})
	var owner: Dictionary = data["cities"].get(owned.get("city", ""), {})
	if not owner.is_empty() and owner["seat"] != data["seat"]:
		_show_ally(id, desc, owned, owner, atlas["seats"][owner["seat"]]["capital"])
		show_deposit(id, Territory.deposit(world, id, data), false, Map.deposit_slots(id, owned))
		return
	var status := "Territoire neutre"
	if not settlement.is_empty():
		status = "Capitale" if id == data["capital"] else "Bourg autonome"
	elif not owned.is_empty():
		status = owner["name"]
	_game._heading(settlement["name"] if not settlement.is_empty() else Map.title(id),
		"%s · %s" % [desc, status])
	if terrain == "eau":
		return
	show_deposit(id, Territory.deposit(world, id, data))
	if id in Map.RAID_SITES:
		_risk(id, owned, data)
	if owned.is_empty():
		_influence(id, data, atlas["seats"])
		return
	if not settlement.is_empty() and id != data["capital"] and data["supplies"].has(id):
		_clock("Caravane de vivres", data["supplies"][id]["end"])
	var work: Dictionary = data["work"].get(owned["city"], {})
	if work.get("tile", "") == id:
		_clock("%s · Chantier" % Territory.BUILDINGS[work["kind"]]["name"], work["end"])
		return
	var building: String = owned["building"]
	if building == "academie":
		return
	if not building.is_empty():
		_structure(id, owned, data)
		return
	for kind in Territory.build_options(world, id, data):
		var spec: Dictionary = Territory.BUILDINGS[kind]
		var entry: VBoxContainer = _game._entry(spec["name"], spec["detail"], spec["icon"])
		_game._priced_action(entry, "Construire · " + String(spec["name"]), Territory.building_price(world, "build", id, kind, data),
			spec["seconds"], ["territoire", "build", id, kind], Territory.building_blocker.bind(world, "build", id, data), "")
		_game._options.add_child(Ui.rule())


func show_deposit(id: String, site: Dictionary, in_population := false, ally_slots := -1) -> void:
	if site.is_empty():
		return
	var world: World = _game.world
	var resource: String = site["resource"]
	var resource_name := world.resource_name(resource)
	var city: Dictionary = _game._territory_map()["cities"].get(id, {})
	var cell_name: String = city.get("name", Map.title(id))
	var panel := Ui.panel(Ui.box(Ui.PANEL, Ui.LINE, 10, 8, 6))
	_game._options.add_child(panel)
	var content := Ui.stack(5)
	panel.add_child(content)
	var row := Ui.row(7)
	content.add_child(row)
	row.add_child(Ui.texture_icon(Ui.RESOURCE_EMBLEMS[resource], 26))
	var info := Ui.stack(1)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	if in_population:
		info.add_child(Ui.label(cell_name, 16, Ui.TEXT, false, true))
	info.add_child(Ui.label(resource_name, 13 if in_population else 17, Ui.TEXT, false, true))
	if not in_population:
		info.add_child(Ui.label("Richesse · %s par homme et par heure" % _game._decimal(site["richness"]),
			13, Ui.MUTED, false, true))
	if ally_slots >= 0:
		info.add_child(Ui.label("%s postes · Effectif et production privés" % ally_slots, 13, Ui.MUTED, false, true))
		return

	var staffing := Ui.label("", 13, Ui.MUTED)
	var output := Ui.label("", 14, Ui.MOSS, false, true)
	info.add_child(staffing)
	info.add_child(output)
	var controlled: bool = site["slots"] > 0
	var release: Button
	var assign: Button
	var available: Label
	var empty: Label
	if controlled:
		release = Ui.worker_button(id, cell_name, -1)
		assign = Ui.worker_button(id, cell_name, 1)
		for count in [-1, 1]:
			var button := assign if count > 0 else release
			button.pressed.connect(_game._apply.bind(["territoire", "workers", id, str(count)]))
			row.add_child(button)
		if not in_population:
			available = Ui.label("", 13, Ui.MOSS)
			content.add_child(available)
			empty = Ui.label("Sans homme, ce gisement ne produit rien.", 13, Ui.MUTED, false, true)
			content.add_child(empty)
	if in_population:
		var visit := Ui.button("Voir sur la carte", false, "territoires")
		visit.accessibility_name = "Voir %s sur la carte" % cell_name
		visit.pressed.connect(_game._open_deposit_cell.bind(id))
		content.add_child(visit)
	_game._live_updates.append(func() -> void:
		var current := Territory.deposit(world, id, _data())
		var workers: int = current["workers"]
		var slots: int = current["slots"]
		staffing.text = "%s / %s postes" % [workers, slots]
		output.text = "%s %s/h" % [_game._decimal(current["production"]), resource_name.to_lower()]
		if controlled:
			var free := world.free_workers()
			release.disabled = workers <= 0
			assign.disabled = workers >= slots or free <= 0
			if available != null:
				available.text = "1 habitant libre" if free == 1 else "%s habitants libres" % free
				empty.visible = workers == 0)


func _show_ally(id: String, terrain: String, plot: Dictionary, owner: Dictionary, capital: String) -> void:
	var is_city: bool = id == plot["city"]
	var status := "Capitale alliée" if id == capital else ("Bourg allié" if is_city else "Terres de l’alliée · " + String(owner["name"]))
	_game._heading(owner["name"] if is_city else Map.title(id), "%s · %s" % [terrain, status])
	_game._options.add_child(Ui.label("Lecture seule", 14, Ui.MUTED))
	if is_city:
		if id != capital and _game._remote_play and _game._valley.state == "connected":
			_game._add_caravan_button(_game._options, id)
		var census := Ui.label("", 15, Ui.TEXT)
		_game._options.add_child(census)
		_game._live_updates.append(func() -> void:
			var settlement: Dictionary = _data()["cities"][id]
			census.text = "%s habitants" % int(settlement["population"]))
	var kind: String = plot["building"]
	if Territory.BUILDINGS.has(kind):
		var spec: Dictionary = Territory.BUILDINGS[kind]
		_game._entry("%s · Niveau %s" % [spec["name"], plot["level"]],
			"Endommagé" if plot.get("damaged", false) else spec["detail"], spec["icon"])


func _influence(id: String, data: Dictionary, seats: Dictionary) -> void:
	var world: World = _game.world
	for seat in seats:
		for settlement in seats[seat]["claims"]:
			var claim: Dictionary = seats[seat]["claims"][settlement]
			if claim["tile"] != id:
				continue
			var city_name: String = data["cities"][settlement]["name"]
			if seat != data["seat"]:
				_game._options.add_child(Ui.label("L’alliée rattache cette case à " + city_name + ".", 14, Ui.MUTED, false, true))
				return
			var progress := Ui.progress_bar()
			progress.max_value = Territory.claim_effort(id)
			var caption := Ui.label("", 14, Ui.MOSS, false, true)
			_game._options.add_child(progress)
			_game._options.add_child(caption)
			_game._live_updates.append(func() -> void:
				var current := _data()
				var remaining: float = float(current["claims"][settlement]["remaining"])
				progress.value = progress.max_value - remaining
				caption.text = "Rattachement à %s · %s" % [city_name,
					_game._duration(ceili(remaining / Territory.pressure(world, settlement, id, 0, current)))])
			return
	var choices := Territory.claim_sources_in(data, id)
	if choices.is_empty():
		_game._options.add_child(Ui.label("Étendez d’abord la frontière d’une ville jusqu’à cette case.", 15, Ui.MUTED, false, true))
		return
	for settlement in choices:
		var seconds := ceili(Territory.claim_effort(id) / Territory.pressure(world, settlement, id, 0, data))
		var option := Ui.button("Rattacher à " + String(data["cities"][settlement]["name"]), true, "territoires")
		option.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		option.pressed.connect(_game._apply.bind(["territoire", "claim", id, settlement]))
		var busy: bool = data["claims"].has(settlement)
		option.disabled = busy
		_game._options.add_child(option)
		_game._options.add_child(Ui.label("Une autre case est en cours de rattachement." if busy
			else "Influence nécessaire · env. " + _game._duration(seconds), 14, Ui.MUTED, false, true))


func _structure(id: String, owned: Dictionary, data: Dictionary) -> void:
	var world: World = _game.world
	var kind: String = owned["building"]
	var spec: Dictionary = Territory.BUILDINGS[kind]
	var note: String = spec["detail"]
	if owned.get("damaged", false):
		note = "Endommagé. Les rendements et l’influence reprennent après réparation."
	elif kind in ["scierie", "ferme", "carriere"]:
		note = "Qualité du terrain %s/3 · %s" % [Map.quality(Map.coordinates(id)), note]
	var entry: VBoxContainer = _game._entry("%s · Niveau %s" % [spec["name"], owned["level"]], note, spec["icon"])
	if Territory.is_protected_in(data, id) and kind != "fortin":
		entry.add_child(Ui.label("Sous la protection d’un fortin", 14, Ui.MOSS))
	var action := "repair" if owned.get("damaged", false) else "upgrade"
	_game._priced_action(entry, "Réparer" if action == "repair" else "Améliorer",
		Territory.building_price(world, action, id, "", data), Territory.building_duration(world, action, id, "", data),
		["territoire", action, id], Territory.building_blocker.bind(world, action, id, data), "")


func _risk(id: String, owned: Dictionary, data: Dictionary) -> void:
	var world: World = _game.world
	var text := "Frontière exposée à des raids. Un fortin voisin peut couvrir cette case."
	var protected := Territory.is_protected_in(data, id)
	if protected:
		text = "Case couverte par un fortin."
	elif owned.get("damaged", false) and int(owned.get("raid_at", 0)) > 0:
		text = "Une nouvelle attaque menace la structure dans %s." % _game._duration(int(owned["raid_at"]) - world.now)
	elif int(owned.get("raid_at", 0)) > 0 and Territory.has_watch(world, id, data):
		text = "La tour de guet a repéré un raid dans %s." % _game._duration(int(owned["raid_at"]) - world.now)
	_game._options.add_child(Ui.label(text, 14, Ui.ALERT if not protected else Ui.MOSS, false, true))


func _supply_controls(id: String, data: Dictionary, parent: VBoxContainer) -> void:
	var home: Dictionary = data["cities"][data["capital"]]
	if data["supplies"].has(id):
		_clock("Caravane de vivres", data["supplies"][id]["end"], parent)
	else:
		var shipment := Ui.stack(3)
		parent.add_child(shipment)
		var supply := Ui.button("Envoyer %s vivres" % Territory.SUPPLY_AMOUNT, false, "marché")
		supply.pressed.connect(_game._apply.bind(["territoire", "supply", id]))
		shipment.add_child(supply)
		var source := Ui.label("Depuis le grenier de " + String(home["name"]), 13, Ui.MUTED, false, true)
		source.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		shipment.add_child(source)
		_game._live_updates.append(func() -> void:
			supply.disabled = float(_data()["cities"][data["capital"]]["food"]) < Territory.SUPPLY_AMOUNT)
	if data["cities"][id]["specialty"] == "recherche":
		parent.add_child(Ui.label("Les savants accélèrent la recherche financée à " + String(home["name"]) + ".",
			14, Ui.MOSS, false, true))


func show_research(parent: VBoxContainer = null) -> void:
	var world: World = _game.world
	var data := _data()
	var rate := Territory.research_rate(world, data)
	if parent == null:
		parent = _game._options
	parent.add_child(Ui.rule())
	var entry: VBoxContainer = _game._entry("Cartographie runique",
		"Les caravanes de vivres mettent 20 % de temps en moins. Les bourgs savants accélèrent l’étude.", "academie", parent)
	if data["surveyed"]:
		entry.add_child(Ui.label("Étude achevée", 14, Ui.MOSS))
	elif not data["research"].is_empty():
		var text := Ui.label("", 14, Ui.MOSS)
		entry.add_child(text)
		_game._live_updates.append(func() -> void:
			text.text = "En cours · " + _game._duration(ceili(float(_data()["research"]["remaining"]) / rate)))
	else:
		_game._priced_action(entry, "Financer la recherche", Territory.RESEARCH_PRICE,
			ceili(Territory.RESEARCH_EFFORT / rate), ["territoire", "research"], func() -> String: return "", "")


func _clock(title: String, due: int, parent: VBoxContainer = null) -> void:
	var text := Ui.label("", 15, Ui.MOSS, false, true)
	if parent == null:
		parent = _game._options
	parent.add_child(text)
	_game._live_updates.append(func() -> void:
		text.text = title + " · " + _game._duration(due - _game.world.now))
