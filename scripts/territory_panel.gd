extends RefCounted

const Map = preload("res://scripts/territory_map.gd")
const Territory = preload("res://scripts/territory.gd")
const Ui = preload("res://scripts/ui.gd")
const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const ArmyStats = preload("res://scripts/army_stats.gd")
const March = preload("res://scripts/war_march.gd")
const WarMap = preload("res://scripts/war_map.gd")
const Portraits = preload("res://scripts/hero_portraits.gd")
const Bots = preload("res://scripts/bot_cities.gd")

const WAR_PHASES := {"invited": "Invitation en attente", "marching": "En marche",
	"waiting": "Attend l’autre armée", "arrived": "Arrivée", "besieging": "Siège en cours",
	"retreating": "En retour", "finished": "Terminée", "joined": "Au combat",
	"blocked": "Marche bloquée", "rejected": "Renfort refusé", "recalled": "Rappelée"}
const WAR_OUTCOMES := {"victory": "Victoire de l’attaque", "rout": "La défense a repoussé l’attaque",
	"draw": "Siège sans vainqueur", "expired": "Invitation expirée", "recalled": "Armée rappelée",
	"arrived": "Armée arrivée"}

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


func place_war_notice(notice: Control, home_anchor: Control) -> void:
	var anchor := _caravan_notice if settlement_open() else home_anchor
	var parent := anchor.get_parent()
	if notice.get_parent() != parent:
		notice.reparent(parent, false)
		parent.move_child(notice, anchor.get_index() + 1)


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
	add_war_actions(_settlement_body, id)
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
		_show_bot_city(id, kingdom, data)
		return
	var owned: Dictionary = data["tiles"].get(id, {})
	var settlement: Dictionary = data["cities"].get(id, {})
	var owner: Dictionary = data["cities"].get(owned.get("city", ""), {})
	if not owner.is_empty() and owner["seat"] != data["seat"]:
		_show_ally(id, desc, owned, owner, atlas["seats"][owner["seat"]]["capital"])
		add_war_actions(_game._options, id)
		show_deposit(id, Territory.deposit(world, id, data), false, Map.deposit_slots(id, owned))
		return
	var status := "Territoire neutre"
	if not settlement.is_empty():
		status = "Capitale" if id == data["capital"] else "Bourg autonome"
	elif not owned.is_empty():
		status = owner["name"]
	elif data["bot_tiles"].has(id):
		status = "Terres de %s" % war_place(data["bot_tiles"][id])
	elif id in Map.RAID_SITES:
		status = "Repaire"
	_game._heading(settlement["name"] if not settlement.is_empty() else Map.title(id),
		"%s · %s" % [desc, status])
	if data["bot_tiles"].has(id):
		_action(_game._options, "Voir la cité", _game._choose_atlas_location.bind(data["bot_tiles"][id]))
	if terrain == "eau":
		return
	add_war_actions(_game._options, id)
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


func _show_bot_city(capital: String, bot: Dictionary, data: Dictionary) -> void:
	var world: World = _game.world
	var parent: VBoxContainer = _game._options
	var faction: Dictionary = Ui.BOT_FACTIONS[bot["faction"]]
	_game._heading(bot["name"], "")
	var identity := Ui.row(8)
	parent.add_child(identity)
	var tint: Color = faction["tint"].lightened(0.35)
	identity.add_child(Ui.texture_icon(faction["emblem"], 24, tint))
	var faction_name := Ui.label(faction["name"], 17, tint, false, true)
	faction_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.add_child(faction_name)
	parent.add_child(Ui.label(faction["lore"], 14, Ui.MUTED, false, true))
	var lands: int = 1 + data["bot_tiles"].values().count(capital)
	var specialty := world.resource_name(bot["specialty"])
	parent.add_child(Ui.label("Spécialité · %s · %s case%s" % [specialty, lands, "s" if lands > 1 else ""],
		16, Ui.TEXT, false, true))
	parent.add_child(Ui.rule())
	var outgoing := PackedStringArray()
	var incoming := PackedStringArray()
	var balance := Bots.market_balance(data, bot["id"], capital)
	for good: String in Strategy.MARKET_GOODS:
		var rate: float = balance[good]
		if not is_zero_approx(rate):
			var lot := "%s · %s/h" % [world.resource_name(good), String.num(absf(rate), 2).replace(".", ",")]
			if rate > 0.0:
				outgoing.append(lot)
			else:
				incoming.append(lot)
	var trade := Ui.row(12)
	parent.add_child(trade)
	_bot_trade_column(trade, "Vend", outgoing, Ui.MOSS)
	_bot_trade_column(trade, "Recherche", incoming, Ui.GOLD)
	_game.strategy_panels.add_market_link(parent, bot["id"], "Commercer")
	parent.add_child(Ui.rule())
	var threat := _bot_threat(bot, world, data)
	var status := "Pacifique"
	var status_tint := Ui.MOSS
	if threat >= Bots.RAID_MIN_THREAT:
		status = "Hostile"
		status_tint = Ui.ALERT
	elif threat >= 0.15:
		status = "Méfiante"
		status_tint = Ui.GOLD
	var danger := Ui.row(8)
	parent.add_child(danger)
	var seat_name: String = data["cities"][data["capital"]]["name"]
	var title := Ui.label("Menace pour %s" % seat_name, 16, Ui.TEXT, false, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	danger.add_child(title)
	danger.add_child(Ui.label(status, 16, status_tint))
	parent.add_child(Ui.label("Une économie forte et des fortins découragent %s." % bot["name"],
		14, Ui.MUTED, false, true))
	parent.add_child(Ui.label("Griefs connus", 16))
	var grievances: Dictionary = bot.get("grievances", {})
	if grievances.is_empty():
		parent.add_child(Ui.label("Aucun grief connu.", 14, Ui.MUTED))
	for site: String in grievances:
		var essence := world.resource_name(Map.deposit(site).get("resource", ""))
		if essence.is_empty():
			continue
		var rival: Dictionary = data["kingdoms"].get(grievances[site]["against"], {})
		var holder := " · terres de %s" % rival["name"] if not rival.is_empty() else ""
		parent.add_child(Ui.label("Convoite « %s » à %s%s." % [essence, Map.title(site), holder],
			14, Ui.MUTED, false, true))
	add_war_actions(parent, capital)
	show_deposit(capital, Territory.deposit(world, capital, data))
	if World.FACTIONS.has(bot["id"]):
		_game._show_allegiance(bot["id"])


func _bot_trade_column(parent: Container, title: String, goods: PackedStringArray, tint: Color) -> void:
	var column := Ui.stack(2)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	column.add_child(Ui.label(title, 16, tint))
	column.add_child(Ui.label("Aucune marchandise" if goods.is_empty() else "\n".join(goods),
		14, Ui.MUTED, false, true))


func _bot_threat(bot: Dictionary, world: World, data: Dictionary) -> float:
	# Même production et mêmes défenses du siège que Territory.zone_report.
	var production := world.production_rates()
	var deposits := Territory.yield_rates(world, data)
	for resource: String in deposits:
		production[resource] += deposits[resource]
	var defenses := world.building_level("mur")
	for plot: Dictionary in data["tiles"].values():
		if plot["building"] in ["fortin", "guet"] and not plot.get("damaged", false) \
				and data["cities"][plot["city"]]["seat"] == data["seat"]:
			defenses += int(plot["level"])
	return Bots.threat(bot, production, defenses)


func add_war_actions(parent: Container, tile: String) -> void:
	var atlas: Dictionary = _game._territory_map()
	var active := false
	for id: String in _game._wars:
		var war: Dictionary = _game._wars[id]
		if war["target"] != tile or war["status"] in ["finished", "retreating"]:
			continue
		active = true
		var label := "Voir le siège" if war["status"] == "besieging" else "Suivre la campagne"
		_action(parent, label, _game._open_campaigns.bind(id))
		_add_siege_actions(parent, id, war)
	if not active and not atlas["tiles"].has(tile) and (tile in Map.RAID_SITES
			or atlas["kingdoms"].has(tile) or atlas.get("bot_tiles", {}).has(tile)):
		_action(parent, "Envoyer une armée", _game._compose_war.bind("envoyer", tile), true)


func show_army_composition() -> void:
	var action: String = _game._war_action
	var reference: String = _game._war_reference
	var war: Dictionary = _game._wars.get(reference, {})
	var target: String = reference if action == "envoyer" else war.get("target", "")
	var parent: VBoxContainer = _game._options
	var title := {"envoyer": "Envoyer une armée", "rejoindre": "Rejoindre l’expédition",
		"renfort": "Envoyer des renforts"}
	_game._heading(title[action], war_place(target))
	var hero := Strategy.selected_hero(_game.world)
	var hero_blocked := false
	if action != "renfort":
		_game.strategy_panels._add_hero_choice(parent, "Galerie des héros", true)
		hero_blocked = hero.is_empty() or Strategy.hero_in_war(_game.world, hero) or Strategy.battle_active(_game.world)
		if hero_blocked:
			parent.add_child(Ui.label("Choisissez un héros formé et disponible.", 14, Ui.ALERT, false, true))
	parent.add_child(Ui.rule())
	parent.add_child(Ui.label("Unités disponibles", 20, Ui.TEXT, true))
	var available := Strategy.army(_game.world)
	var units: Dictionary = _game._war_units
	var refresh_rows: Array[Callable] = []
	var seconds := _estimate_march(target, action, war)
	var estimate := "Estimation de marche · %s" % _game._duration(seconds)
	if seconds == 0:
		estimate = "Arrivée immédiate"
	elif seconds < 0:
		estimate = "Aucun trajet terrestre autorisé."
	var submit := Ui.button("Envoyer" if action == "envoyer" else title[action], true)
	var invite: Button
	if action == "envoyer" and _game._remote_play:
		invite = Ui.button("Proposer une expédition commune")
	var refresh_submit := func() -> void:
		var blocked: bool = _game._war_pending or units.is_empty() or hero_blocked or seconds < 0 \
			or (_game._remote_play and _game._valley.state != "connected")
		blocked = blocked or (action == "rejoindre" and not can_join(war)) \
			or (action == "renfort" and not _can_reinforce(war))
		submit.disabled = blocked
		if invite != null:
			invite.disabled = blocked
	for id: String in available:
		var maximum := mini(int(available[id]), ArmyStats.MAX_UNIT_COUNT)
		if maximum <= 0:
			units.erase(id)
			continue
		refresh_rows.append(_army_unit(parent, id, maximum, units, refresh_submit))
	if refresh_rows.is_empty():
		parent.add_child(Ui.label("Aucune unité en réserve.", 14, Ui.MUTED))
	parent.add_child(Ui.label(estimate, 14, Ui.ALERT if seconds < 0 else Ui.GOLD, false, true))
	parent.add_child(submit)
	submit.pressed.connect(func() -> void:
		if not submit.disabled:
			_game._apply(["guerre", action, reference, units.duplicate()]))
	if invite != null:
		parent.add_child(invite)
		invite.pressed.connect(func() -> void:
			if not invite.disabled:
				_game._apply(["guerre", "inviter", reference, units.duplicate()]))
	for refresh in refresh_rows:
		refresh.call(0)
	refresh_submit.call()
	_game._live_updates.append(refresh_submit)


func _army_unit(parent: Container, id: String, maximum: int, units: Dictionary, update: Callable) -> Callable:
	var row := Ui.row(5)
	row.name = "Armee_" + id
	parent.add_child(row)
	var title := Ui.label(Strategy.UNITS[id]["name"], 15, Ui.TEXT, false, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(title)
	var less := Ui.button("−")
	less.accessibility_name = "Retirer une unité · " + title.text
	row.add_child(less)
	var count := Ui.label("", 14, Ui.GOLD)
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(count)
	var more := Ui.button("+")
	more.accessibility_name = "Ajouter une unité · " + title.text
	row.add_child(more)
	var change := func(step: int) -> void:
		if _game._war_pending and step != 0:
			return
		var amount := clampi(int(units.get(id, 0)) + step, 0, maximum)
		if amount > 0:
			units[id] = amount
		else:
			units.erase(id)
		count.text = "%s / %s" % [amount, maximum]
		less.disabled = _game._war_pending or amount == 0
		more.disabled = _game._war_pending or amount == maximum
		update.call()
	less.pressed.connect(change.bind(-1))
	more.pressed.connect(change.bind(1))
	return change


func _estimate_march(target: String, action: String, war: Dictionary) -> int:
	if not Map.valid(target):
		return -1
	var atlas: Dictionary = _game._territory_map()
	var seat: String = _game._territory_seat()
	var tiles := WarMap._battlefield(atlas, target)
	var endpoints: Array = [target]
	if action == "renfort" and war.get("defender") != seat:
		endpoints = March.neighbors(target)
	var fastest := -1
	for endpoint: String in endpoints:
		var trip := WarMap._trip(tiles, atlas, atlas["seats"][seat]["capital"], endpoint,
			{"owner": seat}, 0, action != "renfort")
		if not trip.is_empty() and (fastest < 0 or WarMap._arrival(trip) < fastest):
			fastest = WarMap._arrival(trip)
	if action == "rejoindre" and fastest >= 0:
		var lead: String = war["lead"]
		var trip := WarMap._trip(tiles, atlas, atlas["seats"][lead]["capital"], target, {"owner": lead}, 0)
		return -1 if trip.is_empty() else maxi(fastest, WarMap._arrival(trip))
	return fastest


func show_campaigns(id: String, battle_open: bool) -> void:
	var parent: VBoxContainer = _game._options
	var wars: Dictionary = _game._wars
	if not id.is_empty() and wars.has(id):
		var war: Dictionary = wars[id]
		if battle_open and not war.get("battle", {}).is_empty():
			_show_siege_battle(id, war)
		else:
			_show_campaign(id, war)
		return
	_game._heading("Campagnes", "")
	if not id.is_empty():
		parent.add_child(Ui.label("Cette campagne n’est plus disponible.", 14, Ui.MUTED, false, true))
	if wars.is_empty():
		parent.add_child(Ui.label("Aucune campagne en cours ou récente.", 15, Ui.MUTED, false, true))
		return
	var active: Array[String] = []
	var recent: Array[String] = []
	for key: String in wars:
		if wars[key]["status"] == "finished":
			recent.append(key)
		else:
			active.append(key)
	active.sort_custom(func(a: String, b: String) -> bool:
		var first := _campaign_deadline(wars[a])
		var second := _campaign_deadline(wars[b])
		return first < second if first != second else a < b)
	recent.sort_custom(func(a: String, b: String) -> bool: return int(wars[a]["finished_at"]) > int(wars[b]["finished_at"]))
	for group in [[active, "En cours"], [recent, "Récentes"]]:
		if group[0].is_empty():
			continue
		parent.add_child(Ui.label(group[1], 21, Ui.TEXT, true))
		for key: String in group[0]:
			var war: Dictionary = wars[key]
			var card := Ui.panel(Ui.box(Ui.PANEL, Ui.LINE, 10, 10, 7))
			parent.add_child(card)
			var content := Ui.stack(5)
			card.add_child(content)
			content.add_child(Ui.label(war_place(war["target"]), 23, Ui.TEXT, true, true))
			_campaign_status(content, war)
			if can_join(war):
				_add_invitation(content, key, war)
			_action(content, "Voir la campagne", _game._open_campaigns.bind(key))


func _show_campaign(id: String, war: Dictionary) -> void:
	var parent: VBoxContainer = _game._options
	var target: String = war["target"]
	_game._heading(war_place(target), "Siège" if war["status"] == "besieging" else "Campagne")
	_campaign_status(parent, war)
	parent.add_child(Ui.label("%s attaque · %s défend" % [_war_camp(war["lead"]), _war_camp(war.get("defender", target))],
		14, Ui.MUTED, false, true))
	if can_join(war):
		_add_invitation(parent, id, war)
	if incoming_raid_at(war) > 0:
		var advice := "Préparez vos troupes. Dès le siège, vous pourrez renforcer ou évacuer la case."
		if _game._remote_play:
			advice += " Votre alliée peut aussi envoyer des renforts."
		parent.add_child(Ui.label(advice, 14, Ui.ALERT, false, true))
	if not war.get("battle", {}).is_empty():
		_action(parent, "Ouvrir la bataille du siège", _game._open_siege_battle, true)
	_add_siege_actions(parent, id, war)
	var map_cell := target
	for trip: Dictionary in war.get("marches", []):
		if trip["status"] == "marching":
			map_cell = trip["position"]
			break
	_action(parent, "Voir sur la carte", _game._show_war_on_map.bind(map_cell))
	_show_war_trips(parent, "Marches", war.get("marches", []))
	_show_war_trips(parent, "Renforts", war.get("reinforcements", []))
	_show_war_trips(parent, "Retours", war.get("returns", []))
	var zone: Dictionary = war.get("zone", {})
	if not zone.get("tiles", []).is_empty():
		var percent := roundi(float(zone["production_multiplier"]) * 100.0)
		parent.add_child(Ui.label("Guerre de zone · %s cases voisines à %s %% de production" % [zone["tiles"].size(), percent],
			14, Ui.ALERT, false, true))
	var evacuation: Dictionary = war.get("evacuation", {})
	if not evacuation.is_empty():
		parent.add_child(Ui.label("Case évacuée", 20, Ui.TEXT, true))
		parent.add_child(Ui.label(_evacuation_summary(evacuation), 14, Ui.MUTED, false, true))
	var outcome: String = war.get("result", {}).get("outcome", "")
	if not outcome.is_empty():
		parent.add_child(Ui.label(WAR_OUTCOMES.get(outcome, "Campagne terminée"), 20, Ui.GOLD, true, true))
		var transfer: Dictionary = war["result"].get("ownership_change", {})
		if not transfer.is_empty():
			parent.add_child(Ui.label("Case rattachée à %s" % war_place(transfer["to_city"]), 14, Ui.MUTED, false, true))
	_show_war_balance(parent, war.get("battle", {}))


func _campaign_status(parent: Container, war: Dictionary) -> void:
	var status: String = war["status"]
	parent.add_child(Ui.label(WAR_PHASES.get(status, "Campagne"), 15, Ui.GOLD))
	var due := _campaign_deadline(war)
	if due <= 0 or status == "invited":
		if status == "invited" and not can_join(war) and due > 0:
			_war_pair(parent, "Expire le", war_date(due))
		return
	var captions := {"marching": "Arrivée prévue", "arrived": "Arrivée prévue",
		"retreating": "Retour prévu", "besieging": "Fin au plus tard", "finished": "Terminée le"}
	_war_pair(parent, captions.get(status, "Échéance"), war_date(due))


func _campaign_deadline(war: Dictionary) -> int:
	match war["status"]:
		"invited": return int(war.get("expires_at", 0))
		"besieging":
			var start := int(war.get("battle", {}).get("started_at", 0))
			return start + WarMap.SIEGE_LIMIT_SECONDS if start > 0 else 0
		"finished": return int(war.get("finished_at", 0))
		"marching", "arrived": return _last_arrival(war.get("marches", []))
		"retreating": return _last_arrival(war.get("returns", []))
	return 0


func _last_arrival(trips: Array) -> int:
	var due := 0
	for trip: Dictionary in trips:
		due = maxi(due, int(trip.get("arrival_at", 0)))
	return due


func _show_war_trips(parent: Container, heading: String, trips: Array) -> void:
	if trips.is_empty():
		return
	parent.add_child(Ui.rule())
	parent.add_child(Ui.label(heading, 20, Ui.TEXT, true))
	for trip: Dictionary in trips:
		var status: String = trip["status"]
		var caption := "%s · %s" % [_war_camp(trip["seat"]), WAR_PHASES.get(status, "En route")]
		parent.add_child(Ui.label(caption, 15, Ui.TEXT, false, true))
		var position := "À %s · vers %s" % [war_place(trip["position"]), war_place(trip["destination"])]
		if status == "marching":
			position += " · " + war_date(int(trip["arrival_at"]))
		parent.add_child(Ui.label(position, 14, Ui.MUTED, false, true))


func _show_siege_battle(id: String, war: Dictionary) -> void:
	var battle: Dictionary = war["battle"]
	_game._heading(war_place(war["target"]), "Bataille du siège")
	var parent: VBoxContainer = _game._options
	_campaign_status(parent, war)
	var forces: Dictionary = battle.get("forces", {})
	var hero_id := ""
	for march: Dictionary in war.get("marches", []):
		if march["seat"] == war["lead"]:
			hero_id = march.get("hero", "")
			break
	# The snapshot carries the battle's report. Display live survivor totals as the report updates.
	var line := Ui.row(8)
	parent.add_child(line)
	for role: String in ["attacker", "defender"]:
		var force: Dictionary = forces.get(role, {})
		var camp := _war_camp(force.get("owner", ""))
		var tint := Ui.GOLD if role == "attacker" else Ui.MOSS
		var card := Ui.panel(Ui.box(Ui.PANEL, Ui.LINE, 10, 9, 8))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(card)
		var content := Ui.stack(5)
		card.add_child(content)
		content.add_child(Ui.label("Attaque" if role == "attacker" else "Défense", 13, tint))
		content.add_child(Ui.label(camp, 21, Ui.TEXT, true, true))
		var leader := hero_id if role == "attacker" else ""
		if Strategy.HEROES.has(leader):
			content.add_child(Ui.texture_icon(Portraits.texture_for(leader), 62))
			content.add_child(Ui.label(Strategy.HEROES[leader]["name"], 14, Ui.MUTED, false, true))
		var remaining := int(force.get("survivors", 0))
		var engaged := int(force.get("initial", 0)) + int(force.get("reinforcements", 0))
		content.add_child(Ui.label("%s combattants debout" % remaining, 14, Ui.TEXT, false, true))
		var gauge := Ui.battle_gauge("Combattants debout · " + camp, tint)
		gauge.value = 100.0 * float(remaining) / maxi(1, engaged)
		content.add_child(gauge)
	_add_siege_actions(parent, id, war)
	_show_war_balance(parent, battle)


func _show_war_balance(parent: Container, battle: Dictionary) -> void:
	if battle.is_empty():
		return
	parent.add_child(Ui.rule())
	parent.add_child(Ui.label("Bilan par provenance", 21, Ui.TEXT, true))
	for role: String in ["attacker", "defender"]:
		var force: Dictionary = battle.get("forces", {}).get(role, {})
		for seat: String in force.get("sources", {}):
			var source: Dictionary = force["sources"][seat]
			var contingent := {"owner": seat, "sources": {seat: source}}
			for key: String in ["survivors", "wounded", "dead"]:
				var total := 0
				for count in source[key].values():
					total += int(count)
				contingent[key] = total
			_game.strategy_panels._add_casualties(parent, _war_camp(seat), contingent)


func _add_invitation(parent: Container, id: String, war: Dictionary) -> void:
	parent.add_child(Ui.label("Invitation de %s" % _war_camp(war["lead"]), 15, Ui.TEXT, false, true))
	var countdown := _war_pair(parent, "Expire dans", "")
	var join := _action(parent, "Rejoindre l’expédition", _game._compose_war.bind("rejoindre", id), true)
	_game._live_updates.append(func() -> void:
		var remaining: int = int(war["expires_at"]) - _game._war_now()
		countdown.text = _game._duration(remaining) if remaining > 0 else "Expirée"
		join.disabled = remaining <= 0 or _game._war_pending)


func can_join(war: Dictionary) -> bool:
	return _game._remote_play and war.get("status") == "invited" and war.get("invited") == _game._territory_seat() \
		and war.get("lead") == str(3 - _game._valley_seat) and int(war.get("expires_at", 0)) > _game._war_now()


func incoming_raid_at(war: Dictionary) -> int:
	if war.get("status") != "marching" or war.get("defender") != _game._territory_seat() \
			or not _game._territory_map()["kingdoms"].has(war.get("lead")):
		return 0
	return _last_arrival(war.get("marches", []))


func _can_reinforce(war: Dictionary) -> bool:
	return war.get("status") == "besieging" and (war.get("defender") == _game._territory_seat() \
		or (_game._remote_play and war.get("defender") == str(3 - _game._valley_seat)))


func _can_evacuate(war: Dictionary) -> bool:
	return war.get("status") == "besieging" and war.get("defender") == _game._territory_seat() \
		and war.get("evacuation", {}).is_empty()


func _add_siege_actions(parent: Container, id: String, war: Dictionary) -> void:
	if _can_reinforce(war):
		var reinforce := _action(parent, "Envoyer des renforts", _game._compose_war.bind("renfort", id))
		reinforce.disabled = _game._war_pending
	if _can_evacuate(war):
		var evacuate := _action(parent, "Évacuer", _confirm_evacuation.bind(id))
		evacuate.disabled = _game._war_pending


func _confirm_evacuation(id: String) -> void:
	var war: Dictionary = _game._wars.get(id, {})
	if not _can_evacuate(war) or _game._war_pending:
		return
	var target: String = war["target"]
	var tile: Dictionary = _game._territory_map()["tiles"].get(target, {})
	if tile.is_empty():
		return
	var building: String = tile.get("building", "")
	var people: int = int(tile.get("population", 0)) + int(_game.world.worker_assignments().get(target, 0))
	var preview := {"buildings_lost": [] if building.is_empty() else [building],
		"residents_saved": {tile["city"]: people} if people > 0 else {}}
	var dialog := ConfirmationDialog.new()
	dialog.title = "Évacuer cette case"
	dialog.dialog_text = war_place(target) + "\n" + _evacuation_summary(preview)
	dialog.ok_button_text = "Évacuer"
	dialog.cancel_button_text = "Revenir"
	dialog.theme = _game.theme
	dialog.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_game.add_child(dialog)
	dialog.confirmed.connect(func() -> void:
		_game._apply(["guerre", "evacuer", id])
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(320, 164))


func _evacuation_summary(effect: Dictionary) -> String:
	var losses := PackedStringArray()
	for id: String in effect.get("buildings_lost", []):
		losses.append(Territory.BUILDINGS.get(id, {}).get("name", id.capitalize()))
	var saved := PackedStringArray()
	var residents: Dictionary = effect.get("residents_saved", {})
	for city: String in residents:
		var count := int(residents[city])
		saved.append("%s habitant%s vers %s" % [count, "s" if count != 1 else "", war_place(city)])
	return "Bâtiments perdus · %s\nHabitants sauvés · %s" % [
		", ".join(losses) if not losses.is_empty() else "Aucun",
		", ".join(saved) if not saved.is_empty() else "Aucun"]


func _action(parent: Container, text: String, pressed: Callable, primary := false) -> Button:
	var button := Ui.button(text, primary)
	parent.add_child(button)
	button.pressed.connect(pressed)
	return button


func _war_pair(parent: Container, caption: String, value: String) -> Label:
	var row := Ui.row(8)
	parent.add_child(row)
	row.add_child(Ui.label(caption, 14, Ui.MUTED))
	var detail := Ui.label(value, 14, Ui.TEXT, false, true)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(detail)
	return detail


func war_date(at: int) -> String:
	var local := Time.get_datetime_dict_from_unix_time(at + int(Time.get_time_zone_from_system()["bias"]) * 60)
	return "%02d/%02d à %02d h %02d" % [local["day"], local["month"], local["hour"], local["minute"]]


func war_place(id: String) -> String:
	var atlas: Dictionary = _game._territory_map()
	if atlas["cities"].has(id):
		return atlas["cities"][id]["name"]
	if atlas["kingdoms"].has(id):
		return atlas["kingdoms"][id]["name"]
	return Map.title(id) if Map.valid(id) else "Lieu inconnu"


func _war_camp(seat: String) -> String:
	var atlas: Dictionary = _game._territory_map()
	if atlas["seats"].has(seat):
		return war_place(atlas["seats"][seat]["capital"])
	return war_place(seat)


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
	if int(owned["level"]) >= World.MAX_BUILDING_LEVEL:
		entry.add_child(Ui.label("Niveau maximum", 15, Ui.MOSS))
		if not owned.get("damaged", false):
			return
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
