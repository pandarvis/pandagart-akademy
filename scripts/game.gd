extends Control

const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Ui = preload("res://scripts/ui.gd")
const SafeArea = preload("res://scripts/safe_area.gd")
const StrategyBackdrop = preload("res://scripts/strategy_backdrop.gd")
const CityStage = preload("res://scripts/city_stage.gd")
const CityDemo = preload("res://scripts/city_demo.gd")
const Strategy = preload("res://scripts/strategy.gd")
const StrategyPanels = preload("res://scripts/strategy_panels.gd")
const AcademyWorkshop = preload("res://scripts/academy_workshop.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Valley = preload("res://scripts/valley_session.gd")
const HexAtlas = preload("res://scripts/hex_atlas.gd")
const Territory = preload("res://scripts/territory.gd")
const TerritoryPanel = preload("res://scripts/territory_panel.gd")
const TechCatalog = preload("res://scripts/tech_catalog.gd")
const HexMap = preload("res://scripts/territory_map.gd")
const Bots = preload("res://scripts/bot_cities.gd")

const TABS := {"cité": "Cité", "territoires": "Territoires", "marché": "Marché", "expéditions": "Expéditions", "chronique": "Chronique"}
const BUILDING_ICONS := {"futaie": "bois", "serre": "herbes", "atelier": "atelier", "academie": "academie"}
const CARAVAN_ARRIVAL_TITLE := "Caravane arrivée · "
const CARAVAN_DELIVERY_PREFIX := "Livraison depuis "
const BOT_EVENT := "royaumes"


class BotChronicle:
	static func advance(atlas: Dictionary, worlds: Dictionary, timestamp: int) -> Dictionary:
		var boundary := Bots.next_tick(atlas)
		if boundary > timestamp:
			return Actions.advance_map(worlds, timestamp, atlas)
		var initial := {}
		var reports := {}
		for seat: String in worlds:
			initial[seat] = worlds[seat].resources.duplicate()
			reports[seat] = {"seconds": 0, "gains": {}, "finished": [], "rivals": []}
		var reference: World = worlds.values()[0]
		# Observe each bot turn while the shared clock advances the seats, wars and markets.
		while true:
			var before := {"kingdoms": atlas["kingdoms"].duplicate(true), "bot_tiles": atlas["bot_tiles"].duplicate(),
			"tiles": atlas["tiles"].duplicate(), "bots_at": atlas["bots_at"]}
			var steps := Actions.advance_map(worlds, boundary, atlas)
			var events := _changes(before, atlas, reference)
			for seat: String in worlds:
				var report: Dictionary = reports[seat]
				var step: Dictionary = steps[seat]
				report["seconds"] += step["seconds"]
				report["finished"].append_array(step["finished"])
				report["rivals"].append_array(step["rivals"])
				for event: Dictionary in events:
					report["finished"].append(worlds[seat].record(BOT_EVENT, event["title"], event["detail"], event["at"]))
			if boundary == timestamp:
				break
			var next := Bots.next_tick(atlas)
			boundary = mini(next, timestamp) if next > boundary else timestamp
		for seat: String in worlds:
			var report: Dictionary = reports[seat]
			var world: World = worlds[seat]
			for resource: String in world.resources:
				report["gains"][resource] = maxi(0, floori(world.resources[resource] + 0.000001)
					- floori(initial[seat][resource] + 0.000001))
			report["finished"].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])
		return reports

	static func _changes(before: Dictionary, atlas: Dictionary, world: World) -> Array[Dictionary]:
		var events: Array[Dictionary] = []
		var at := int(atlas["bots_at"])
		if at <= int(before["bots_at"]):
			return events
		var expansion := {}
		var essences := HexMap.essence_deposits()
		for tile: String in atlas["bot_tiles"]:
			var capital: String = atlas["bot_tiles"][tile]
			if before["bot_tiles"].get(tile) == capital or before["tiles"].has(tile):
				continue
			var name: String = atlas["kingdoms"][capital]["name"]
			if essences.has(tile):
				var essence := world.resource_name(essences[tile]["resource"])
				events.append(_event(name + " prend une essence", "%s à %s." % [essence, HexMap.title(tile)], at))
			else:
				if not expansion.has(capital):
					expansion[capital] = []
				expansion[capital].append(tile)
		if expansion.size() > 1:
			var names := PackedStringArray()
			for capital: String in expansion:
				names.append(atlas["kingdoms"][capital]["name"])
			events.append(_event("Les cités s’étendent", ", ".join(names) + ".", at))
		elif expansion.size() == 1:
			var capital: String = expansion.keys()[0]
			var lands: Array = expansion[capital]
			var name: String = atlas["kingdoms"][capital]["name"]
			var detail := "Rattache %s." % HexMap.title(lands[0]) if lands.size() == 1 else "Rattache %s terres." % lands.size()
			events.append(_event(name + " s’étend", detail, at))
		for capital: String in atlas["kingdoms"]:
			var bot: Dictionary = atlas["kingdoms"][capital]
			var former: Dictionary = before["kingdoms"][capital]
			var name: String = bot["name"]
			if bot["specialty"] != former["specialty"]:
				var specialty := world.resource_name(bot["specialty"])
				events.append(_event(name + " se spécialise", "Nouvelle spécialité · %s." % specialty, at))
			var grievances: Dictionary = bot["grievances"]
			for tile: String in grievances:
				var rival: String = grievances[tile]["against"]
				if not essences.has(tile) or former["grievances"].get(tile, {}).get("against") == rival:
					continue
				var essence := world.resource_name(essences[tile]["resource"])
				var holder: String = atlas["kingdoms"].get(rival, {}).get("name", HexMap.title(rival))
				var detail := "Convoite « %s » à %s, sur les terres de %s." % [essence, HexMap.title(tile), holder]
				events.append(_event(name + " conteste un gisement", detail, int(grievances[tile]["at"])))
		return events

	static func _event(title: String, detail: String, at: int) -> Dictionary:
		return {"title": title, "detail": detail, "at": at}


class GameValley extends "res://scripts/valley_session.gd":
	func _advance_cities(at: int) -> Dictionary:
		var reports := BotChronicle.advance(territory_map, _war_worlds(), at)
		return {1: reports["1"], 2: reports["2"]}


var save_folder := "user://"
var demo_city := false
var world: World
var store: Store
var strategy_panels: StrategyPanels
var _academy_workshop: AcademyWorkshop
var view := "cité"
var selected_site := "futaie"
var selected_faction := "aube"
var selected_expedition := "foret"
var academy_mode := "bâtiment"
var absence: Dictionary = {}
var _clock := 0.0
var _last_save := 0
var _background := false
var _built := false
var _inspect_visible := false
var _resource_open := ""
var _recap_read := false
var _save_ok := true
var _feedback := ""
var _latest_completion := ""
var _completion_until := 0
var _valley: Valley
var _valley_panel := false
var _remote_play := false
var _valley_address := ""
var _valley_code := ""
var _valley_seat := 1
var _valley_reconnecting := false
var _remote_feedback := ""
var _remote_order_pending := false
var _order_failed := false
var _ally_summary: Dictionary = {}
var _remote_territory: Dictionary = {}
var _valley_renames: Array[Dictionary] = []
var _atlas_selected := ""
var _atlas_cell_only := false
var _caravans: Array = []
var _caravan_snapshot_tick := 0
var _caravan_countdowns: Dictionary = {}
var _caravan_open := false
var _caravan_destination := ""
var _caravan_cargo: Dictionary = {}
var _caravan_id := ""
var _caravan_manifest: Array = []
var _caravan_waiting := false
var _caravan_result: Dictionary = {}
var _caravan_transport_error := ""
var _caravan_arrivals: Array[String] = []
var _caravan_arrival_until := 0
var _wars: Dictionary = {}
var _campaigns_open := false
var _campaign_id := ""
var _siege_battle_open := false
var _war_action := ""
var _war_reference := ""
var _war_units: Dictionary = {}
var _war_pending := false
var _war_notice: VBoxContainer
var _war_raid: HBoxContainer
var _war_raid_text: Label
var _war_raid_link: Button
var _war_invitation: HBoxContainer
var _war_invitation_text: Label
var _war_invitation_link: Button

var _frame: MarginContainer
var _stage: Control
var _stage_view := ""
var _city: CityStage
var _hex_map: HexAtlas
var _hex_camera := Vector3.ZERO
var _territory_panel: TerritoryPanel
var _atlas_bar: HBoxContainer
var _atlas_valley: Button
var _atlas_legend: PanelContainer
var _own_legend: Label
var _ally_legend: Label
var _city_offset := Vector3.ZERO
var _city_zoom := CityStage.DEFAULT_ZOOM
var _sheet: Ui.Motion.DetailSheet
var _sheet_title: Label
var _sheet_close: Button
var _sheet_feedback: Label
var _sheet_context := ""
var _sheet_ceiling := 0.0
var _sheet_scroll_restore := -1
var _nav_cursor: Panel
var _nav_cursor_target := Rect2()
var _nav_slide: Tween
var _activity: PanelContainer
var _activity_icon: TextureRect
var _activity_title: Label
var _activity_time: Label
var _activity_progress: ProgressBar
var _activity_open: Button
var _reset_map: Button
var _status: Label
var _order_status: Label
var _caravan_notice: PanelContainer
var _caravan_notice_text: Label
var _caravan_footer: VBoxContainer
var _caravan_total: Label
var _caravan_submit: Button
var _caravan_feedback: Label
var _scroll: ScrollContainer
var _options: VBoxContainer
var _summary: PanelContainer
var _summary_text: Label
var _tab_buttons: Dictionary = {}
var _stock_buttons: Dictionary = {}
var _stock_labels: Dictionary = {}
var _essence_row: HBoxContainer
var _population_deposit_ids: Array = []
var _live_updates: Array[Callable] = []


func _ready() -> void:
	_valley = GameValley.new()
	_valley.name = "Vallee"
	add_child(_valley)
	if "--serve" in OS.get_cmdline_user_args():
		_start_valley_server()
		return
	_valley.updated.connect(_receive_valley)
	_valley.status_changed.connect(_valley_status_changed)
	theme = Ui.theme()
	demo_city = demo_city or CityDemo.requested()
	if demo_city:
		world = CityDemo.create_world(_timestamp())
		_city_offset = CityDemo.CAMERA_CENTER
		_city_zoom = CityDemo.CAMERA_ZOOM
	else:
		store = Store.new(save_folder)
		world = store.load_world(_timestamp())
	Strategy.ensure(world)
	Territory.prepare(world, _timestamp())
	strategy_panels = StrategyPanels.new(self)
	_academy_workshop = AcademyWorkshop.new(self)
	_territory_panel = TerritoryPanel.new(self)
	_catch_up()
	_sync_solo_wars()
	_save()
	_build_shell()
	_built = true
	get_viewport().size_changed.connect(_resize)
	_resize()
	if not demo_city and not OS.has_feature("web"):
		_valley.connection_path = save_folder.path_join(Valley.CONNECTION_FILE)
		_valley.restore_connection()


func _process(delta: float) -> void:
	if not _built or _background:
		return
	if _territory_panel.settlement_open() and DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		_territory_panel.fit_keyboard(DisplayServer.virtual_keyboard_get_height())
	_clock += delta
	if _clock < (1.0 if _remote_play else 0.5):
		return
	_clock = 0.0
	if _remote_play:
		_update_caravan_time()
		_update_war_notices()
		if _campaigns_open:
			for update in _live_updates:
				update.call()
		return
	var report := _advance_world(_timestamp())
	var wars_changed := _sync_solo_wars()
	if not report["finished"].is_empty() or not report["rivals"].is_empty():
		_note_completion(report)
		_save()
		_render(true)
	elif wars_changed and _viewing_wars():
		_render(true)
	if world.now - _last_save >= 15:
		_save()
	_update_live()


func _note_completion(report: Dictionary) -> void:
	var finished: Array = report["finished"]
	for index in range(finished.size() - 1, -1, -1):
		var event: Dictionary = finished[index]
		if event.get("category") == BOT_EVENT:
			continue
		if _remote_play and _is_caravan_arrival(event):
			continue
		_latest_completion = event["title"]
		_completion_until = world.now + 14
		break


func _notification(what: int) -> void:
	if not _built:
		return
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_background = true
			if is_instance_valid(_city):
				_city.cancel_gesture()
			if is_instance_valid(_hex_map):
				_hex_map.cancel_gesture()
			# The next visit's recap starts at the last simulation tick the player saw.
			_save()
		NOTIFICATION_APPLICATION_RESUMED:
			_background = false
			SafeArea.apply(self)
			if _remote_play:
				return
			_catch_up()
			_sync_solo_wars()
			_save()
			_render(true)
		NOTIFICATION_WM_CLOSE_REQUEST:
			_save()


func _catch_up() -> void:
	var report := _advance_world(_timestamp())
	report["finished"] = report["finished"].filter(func(event: Dictionary) -> bool: return event["category"] != BOT_EVENT)
	if report["seconds"] >= 30 or not report["finished"].is_empty() or not report["rivals"].is_empty():
		absence = report
		_recap_read = false


func _advance_world(timestamp: int) -> Dictionary:
	return BotChronicle.advance(Territory.map_state(world), {"1": world}, timestamp)["1"]


func _save() -> void:
	if _remote_play:
		return
	_last_save = world.now
	if not demo_city:
		_save_ok = store.save(world)


func _timestamp() -> int:
	return int(Time.get_unix_time_from_system())


func _start_valley_server() -> void:
	var port_text := OS.get_environment("PANDAGART_VALLEY_PORT")
	var port := Valley.PORT if port_text.is_empty() else port_text.to_int()
	if port < 1024 or port > 65535:
		printerr("Pandagart · le port de la vallée doit être compris entre 1024 et 65535.")
		get_tree().quit(1)
		return
	var folder := OS.get_environment("PANDAGART_VALLEY_DIR")
	var address := OS.get_environment("PANDAGART_VALLEY_BIND")
	var codes := PackedStringArray([OS.get_environment("PANDAGART_CITE_1"), OS.get_environment("PANDAGART_CITE_2")])
	var error := _valley.serve("*" if address.is_empty() else address, port, "user://vallee" if folder.is_empty() else folder, codes)
	if error != OK:
		printerr("Pandagart · démarrage impossible. Vérifiez les deux codes distincts, le port et les sauvegardes. ", error_string(error))
		get_tree().quit(1)
		return
	print("Pandagart · vallée prête, port UDP ", port, " · deux cités")


func _open_valley_panel() -> void:
	_atlas_selected = ""
	_caravan_open = false
	_valley_panel = true
	_render(false)


func _show_valley() -> void:
	var connected := _valley.state == "connected"
	_heading("Vallée à deux", "Cité %s · votre progression est enregistrée sur le serveur." % _valley_seat if connected
		else "Rejoignez le serveur du foyer avec le code de votre cité.")
	if not _valley.message.is_empty() and _valley.state != "retrying":
		_options.add_child(Ui.label(_valley.message, 14, Ui.ALERT, false, true))
	if _remote_play and connected:
		var presence := "En ligne" if _ally_summary.get("online", false) else "Hors connexion"
		var capital := _ally_capital()
		_entry(_map_city_name(capital), "%s · Académie niveau %s" % [presence, _ally_summary.get("level", 1)], "academie")
		_add_caravan_button(_options)
	if _remote_play:
		var message := _caravan_feedback_text()
		if not message.is_empty():
			var feedback := Ui.label(message, 14, Ui.MUTED if _caravan_waiting else Ui.ALERT)
			Ui.single_line(feedback)
			_options.add_child(feedback)
		elif _caravan_result.get("ok", false):
			_options.add_child(Ui.label("Envoi confirmé", 14, Ui.MOSS))
		_show_caravans()
	if not _remote_play and _valley.state in ["idle", "failed"]:
		var seats := Ui.row(8)
		_options.add_child(seats)
		for seat in [1, 2]:
			var choose := Ui.button("Cité %s" % seat, _valley_seat == seat)
			choose.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			choose.pressed.connect(func() -> void:
				_valley_seat = seat
				_render(true))
			seats.add_child(choose)
		var address := _valley_field("Adresse du Mac mini", _valley_address, false)
		address.text_changed.connect(func(value: String) -> void: _valley_address = value)
		var code := _valley_field("Code de la cité", _valley_code, true)
		code.text_changed.connect(func(value: String) -> void: _valley_code = value)
		var connect_button := Ui.button("Rejoindre la vallée", true)
		connect_button.pressed.connect(_join_valley)
		_options.add_child(connect_button)
	if _remote_play or _valley.state != "idle":
		var leave := Ui.button("Changer de vallée / se déconnecter")
		leave.pressed.connect(_leave_valley)
		_options.add_child(leave)
	var back := Ui.button("Retour aux territoires")
	back.pressed.connect(func() -> void:
		_valley_panel = false
		_render(false))
	_options.add_child(back)


func _valley_field(placeholder: String, value: String, secret: bool) -> LineEdit:
	var input := LineEdit.new()
	input.placeholder_text = placeholder
	input.accessibility_name = placeholder
	input.text = value
	input.secret = secret
	input.max_length = Valley.CODE_LIMIT if secret else 128
	input.custom_minimum_size.y = 46
	input.add_theme_stylebox_override("normal", Ui.box(Ui.HUD, Ui.EDGE, 8, 11, 6))
	_options.add_child(input)
	return input


func _join_valley() -> void:
	var address := _valley_address.strip_edges()
	var port := Valley.PORT
	if address.count(":") == 1:
		var parts := address.split(":")
		address = parts[0]
		port = parts[1].to_int()
	if address.is_empty() or port < 1 or port > 65535 or _valley_code.length() < 6 or _valley_code.length() > Valley.CODE_LIMIT:
		_valley.message = "Saisissez l’adresse du serveur et le code de votre cité."
		_render(true)
		return
	_valley.join(address, port, _valley_seat, _valley_code)


func _leave_valley() -> void:
	_valley.leave()
	_valley_reconnecting = false
	_remote_order_pending = false
	_caravan_open = false
	_caravan_waiting = false
	_caravan_manifest = []
	_caravan_result.clear()
	_caravan_transport_error = ""
	_caravan_arrivals.clear()
	_caravan_arrival_until = 0
	_caravans.clear()
	_ally_summary.clear()
	_remote_territory.clear()
	_wars.clear()
	_war_pending = false
	_clear_campaign_view()
	_valley_renames.clear()
	_atlas_selected = ""
	_valley_address = ""
	_valley_code = ""
	_valley_seat = 1
	_valley_panel = false
	if _remote_play:
		_remote_play = false
		world = store.load_world(_timestamp())
		Strategy.ensure(world)
		Territory.prepare(world, _timestamp())
		absence.clear()
		_latest_completion = ""
		_completion_until = 0
		_catch_up()
		_sync_solo_wars()
		_save()
		_select_view("cité")
		_hex_camera = Vector3.ZERO
	else:
		_render(false)


func _valley_status_changed() -> void:
	if _built:
		if _valley.state != "connected":
			_territory_panel.finish_rename(false)
			_valley_reconnecting = _remote_play
			if _caravan_waiting:
				_caravan_transport_error = "Envoi non confirmé. Vérifiez les caravanes ou réessayez."
			_caravan_waiting = false
			if _remote_order_pending:
				_remote_order_pending = false
				_war_pending = false
				_order_failed = true
				_feedback = "Ordre non confirmé. Vérifiez le dernier état reçu après la reconnexion."
			_render(true)
		else:
			_update_status()


func _receive_valley(response: Dictionary) -> void:
	var data: Dictionary = _valley.snapshot
	var result: Dictionary = response["order"]
	var caravan_result: bool = not _caravan_manifest.is_empty() and result.get("request_id") == _caravan_id
	var first := not _remote_play
	if first and _valley.requested_seat() in [1, 2]:
		_valley_seat = _valley.requested_seat()
	var routes: Array = data.get("caravans", [])
	var wars: Dictionary = data.get("wars", {})
	var viewing_territory := view in ["territoires", "marché", "chronique"] or (view == "cité" and _inspect_visible
		and selected_site == "academie" and academy_mode == "recherche")
	var redraw := first or _valley_reconnecting or not result.is_empty() or (_valley_panel and _ally_summary != _valley.neighbor)
	redraw = redraw or (_valley_panel and _caravans != routes)
	redraw = redraw or (viewing_territory and _territory_changed(_valley.territory_map))
	for key in ["levels", "lots", "lot_levels", "jobs", "rivals", "chronicle"]:
		redraw = redraw or world.get(key) != data.get(key)
	if _workshop_open():
		redraw = redraw or world.acquired_technologies() != data.get("acquired_technologies", []) \
			or world.research_in_progress() != data.get("research", {}) or world.forged_items() != data.get("forged_items", [])
	if _territory_panel.settlement_open():
		redraw = redraw or world.worker_assignments() != data.get("worker_assignments")
	var previous_strategy := world.strategy_data.duplicate()
	previous_strategy.erase("battle")
	var incoming: Variant = data.get("strategy")
	var incoming_strategy: Dictionary = incoming.duplicate() if incoming is Dictionary else {}
	var incoming_battle: Variant = incoming_strategy.get("battle", {})
	incoming_strategy.erase("battle")
	var previous_battle := Strategy.battle(world)
	if not incoming_battle is Dictionary:
		incoming_battle = {}
	redraw = redraw or previous_strategy != incoming_strategy or previous_battle.is_empty() != incoming_battle.is_empty() \
		or previous_battle.has("report") != incoming_battle.has("report")
	var target := World.new(_timestamp()) if first else world
	var previous_chronicle := world.chronicle.duplicate()
	if not target.restore(data):
		_valley.fail("La vallée a envoyé une sauvegarde illisible.")
		return
	_ally_summary = _valley.neighbor.duplicate()
	if not first:
		_note_valley_renames(_valley.territory_map, target.now)
	# Keep the last received map visible if the transport clears its snapshot on disconnect.
	_remote_territory = _valley.territory_map.duplicate()
	var wars_changed := _sync_wars(wars)
	redraw = redraw or (wars_changed and _viewing_wars())
	target.bind_deposit_map(_remote_territory, str(_valley_seat))
	Strategy.ensure(target)
	_caravans = routes.duplicate(true)
	_caravan_snapshot_tick = Time.get_ticks_msec()
	if _feedback == Valley.OFFLINE_ORDER:
		_feedback = ""
		_order_failed = false
	if _caravan_transport_error == Valley.OFFLINE_ORDER:
		_caravan_transport_error = ""
	_valley_reconnecting = false
	if first:
		_save()
		_remote_play = true
		_valley_panel = false
		_atlas_selected = ""
		world = target
		absence.clear()
		_latest_completion = ""
		_completion_until = 0
		_select_view("cité")
		_hex_camera = Vector3.ZERO
	else:
		_note_caravan_arrivals(previous_chronicle)
		_note_completion(response["report"])
		var followed_caravan := caravan_result and _finish_caravan(result)
		var followed_war := false
		if _war_pending and not caravan_result and not result.is_empty():
			followed_war = _finish_war(result)
		elif not caravan_result and not result.is_empty():
			_order_failed = not result.get("ok", false)
			_feedback = result.get("message", "Cet ordre n’est plus disponible." if _order_failed else _remote_feedback)
			_territory_panel.finish_rename(not _order_failed)
		if not caravan_result and not result.is_empty():
			_remote_order_pending = false
		if redraw:
			_render(not followed_caravan and not followed_war)
		else:
			_update_live()


func _ally_capital() -> String:
	return _remote_territory["seats"][str(3 - _valley_seat)]["capital"]


func _map_city_name(id: String) -> String:
	return _remote_territory["cities"].get(id, {}).get("name", id)


func _add_caravan_button(parent: Container, destination := "") -> void:
	var button := Ui.button("Envoyer une caravane", true)
	button.disabled = _valley.state != "connected"
	button.pressed.connect(_open_caravan.bind(destination))
	parent.add_child(button)


func _open_caravan(destination: String) -> void:
	if not _remote_play or _valley.state != "connected":
		return
	var resume: bool = (not _caravan_cargo.is_empty() and not _caravan_result.get("ok", true)
		and (destination.is_empty() or destination == _caravan_destination))
	if _caravan_manifest.is_empty() and not resume:
		_caravan_id = Crypto.new().generate_random_bytes(16).hex_encode()
		_caravan_destination = _ally_capital() if destination.is_empty() else destination
		_caravan_cargo.clear()
		_caravan_result.clear()
		_caravan_transport_error = ""
	_caravan_open = true
	_render(false)


func _show_caravan() -> void:
	_sheet_title.text = "Envoyer une caravane"
	var capital := _ally_capital()
	var allied_seat := str(3 - _valley_seat)
	var cities: Dictionary = _remote_territory["cities"]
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
	picker.custom_minimum_size.y = 46
	picker.fit_to_longest_item = false
	picker.clip_text = true
	for id in destinations:
		picker.add_item(_map_city_name(id) + (" · Capitale" if id == capital else ""))
	picker.select(destinations.find(_caravan_destination))
	picker.item_selected.connect(func(index: int) -> void: _choose_caravan_destination(destinations[index]))
	_options.add_child(picker)
	_live_updates.append(func() -> void: picker.disabled = not _caravan_manifest.is_empty())

	var origin: String = _remote_territory["seats"][_territory_seat()]["capital"]
	var distance := HexMap.distance(HexMap.coordinates(origin), HexMap.coordinates(_caravan_destination))
	var duration := Valley.CARAVAN_BASE_SECONDS + distance * Valley.CARAVAN_SECONDS_PER_HEX
	_options.add_child(Ui.label("Trajet estimé · " + _duration(duration), 14, Ui.GOLD))
	if _caravan_destination != capital:
		var reserve := Ui.label("", 14, Ui.MOSS, false, true)
		_options.add_child(reserve)
		var bourg := _caravan_destination
		_live_updates.append(func() -> void:
			reserve.text = _caravan_food_reserve(bourg)
			reserve.visible = not reserve.text.is_empty())
		_add_caravan_resource("vivres")
	else:
		_add_caravan_resource("bois")
		_add_caravan_resource("vivres")
		for resource: String in world.resources:
			if resource not in ["bois", "vivres"]:
				_add_caravan_resource(resource)


func _choose_caravan_destination(destination: String) -> void:
	if not _caravan_manifest.is_empty() or destination == _caravan_destination:
		return
	_edit_caravan()
	_caravan_destination = destination
	if destination != _ally_capital():
		var food: int = _caravan_cargo.get("vivres", 0)
		_caravan_cargo.clear()
		if food > 0:
			_caravan_cargo["vivres"] = food
	_render(false)


func _caravan_food_reserve(id: String) -> String:
	var city: Dictionary = _remote_territory["cities"].get(id, {})
	if not city.has("food"):
		return ""
	var data := Territory.seat_view(_remote_territory, str(3 - _valley_seat))
	var food := Territory.food(world, id, data)
	if not food.has("balance"):
		return ""
	var stock := float(city["food"])
	var balance := float(food["balance"])
	if balance >= 0.0:
		return "Les réserves de %s se maintiennent" % city["name"]
	var hours := _decimal(snappedf(stock / -balance, 0.1))
	var caption: String = city["name"]
	var subject := "Le " + caption if caption.begins_with("Bourg ") else caption
	return "%s a %s h de vivres" % [subject, hours]


func _add_caravan_resource(resource: String) -> void:
	var row := Ui.row(4)
	row.name = "Caravane_" + resource
	_options.add_child(row)
	var resource_name := world.resource_name(resource)
	var title := Ui.label(resource_name, 14, Ui.TEXT, false, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(title)
	var less := _caravan_step(row, "−", resource, -1)
	var quantity := Ui.label("", 15, Ui.GOLD)
	quantity.custom_minimum_size.x = 28
	quantity.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quantity.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(quantity)
	var more := _caravan_step(row, "+", resource, 1)
	var ten := _caravan_step(row, "+10", resource, 10)
	var twenty_five := _caravan_step(row, "+25", resource, 25)
	_live_updates.append(func() -> void:
		var amount: int = _caravan_cargo.get(resource, 0)
		quantity.text = str(amount)
		quantity.accessibility_name = "%s unités de %s" % [amount, resource_name.to_lower()]
		var locked := not _caravan_manifest.is_empty()
		less.disabled = locked or amount == 0
		more.disabled = locked or _caravan_room(resource) == 0
		ten.disabled = more.disabled
		twenty_five.disabled = more.disabled)


func _caravan_step(parent: Container, caption: String, resource: String, step: int) -> Button:
	var button := Ui.button(caption)
	button.custom_minimum_size.x = 44
	button.add_theme_font_size_override("font_size", 14)
	button.accessibility_name = "%s %s · %s" % [
		"Retirer" if step < 0 else "Ajouter", absi(step), world.resource_name(resource)]
	button.pressed.connect(_adjust_caravan_cargo.bind(resource, step))
	parent.add_child(button)
	return button


func _caravan_load() -> int:
	var total := 0
	for amount: int in _caravan_cargo.values():
		total += amount
	return total


func _caravan_room(resource: String) -> int:
	var available := floori(float(world.resources[resource]) + 0.000001) - int(_caravan_cargo.get(resource, 0))
	return maxi(0, mini(available, Valley.CARAVAN_CAPACITY - _caravan_load()))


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
	for update in _live_updates:
		update.call()
	_update_caravan_footer()


func _edit_caravan() -> void:
	if not _caravan_result.is_empty():
		# Le serveur mémorise aussi les refus. Un autre chargement est une nouvelle demande.
		_caravan_id = Crypto.new().generate_random_bytes(16).hex_encode()
		_caravan_result.clear()
	_caravan_transport_error = ""


func _send_caravan() -> void:
	if not _remote_play or _caravan_waiting or _caravan_cargo.is_empty():
		return
	if _valley.state != "connected":
		_caravan_transport_error = Valley.OFFLINE_ORDER
		_update_caravan_footer()
		return
	var retry := not _caravan_manifest.is_empty()
	if not retry:
		_caravan_manifest = [_caravan_destination, _caravan_cargo.duplicate(), _caravan_id]
	_caravan_waiting = true
	_caravan_transport_error = ""
	if not _valley.send_order("caravane", _caravan_manifest):
		_caravan_waiting = false
		if not retry:
			_caravan_manifest = []
		_caravan_transport_error = Valley.OFFLINE_ORDER if _valley.state != "connected" else "L’envoi n’a pas abouti. Réessayez."
	for update in _live_updates:
		update.call()
	_update_caravan_footer()


func _finish_caravan(result: Dictionary) -> bool:
	if _caravan_manifest.is_empty() or result["request_id"] != _caravan_id:
		return false
	_caravan_manifest = []
	_caravan_waiting = false
	_caravan_result = result
	_caravan_transport_error = ""
	if not result.get("ok", false):
		return false
	_caravan_cargo.clear()
	if not _caravan_open:
		return false
	_caravan_open = false
	_atlas_selected = ""
	_valley_panel = true
	return true


func _show_caravans() -> void:
	_options.add_child(Ui.label("Caravanes en route", 25, Ui.TEXT, true))
	if _caravans.is_empty():
		_options.add_child(Ui.label("Aucune caravane en route", 14, Ui.MUTED))
		return
	var routes := _caravans.duplicate()
	routes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["due_at"] < b["due_at"])
	for route: Dictionary in routes:
		var card := Ui.panel(Ui.box(Ui.HUD, Ui.EDGE, 10, 9, 6))
		_options.add_child(card)
		var row := Ui.row(8)
		card.add_child(row)
		var words := Ui.stack(2)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(words)
		var direction := "Reçue" if int(route["to_seat"]) == _valley_seat else "Envoyée"
		words.add_child(Ui.label("%s · %s" % [direction, _map_city_name(route["destination"])], 16, Ui.TEXT, false, true))
		var goods := PackedStringArray()
		var cargo: Dictionary = route["cargo"]
		for resource: String in cargo:
			goods.append("%s %s" % [int(cargo[resource]), world.resource_name(resource).to_lower()])
		words.add_child(Ui.label(", ".join(goods), 14, Ui.MUTED, false, true))
		var clock := Ui.label("", 14, Ui.GOLD)
		clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(clock)
		_caravan_countdowns[clock] = int(route["due_at"])


func _note_caravan_arrivals(previous: Array) -> void:
	var received_titles := {}
	for city: Dictionary in _remote_territory["cities"].values():
		if city["seat"] == _territory_seat():
			received_titles[CARAVAN_ARRIVAL_TITLE + String(city["name"])] = true
	for entry: Dictionary in world.chronicle:
		if previous.has(entry):
			previous.erase(entry)
			continue
		if not received_titles.has(entry["title"]) or not _is_caravan_arrival(entry):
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
			_caravan_arrivals.append("Caravane de %s arrivée : %s" % [
				split[0].trim_prefix(CARAVAN_DELIVERY_PREFIX), ", ".join(goods)])


func _is_caravan_arrival(event: Dictionary) -> bool:
	return event.get("category") == "commerce" and String(event.get("title", "")).begins_with(CARAVAN_ARRIVAL_TITLE) \
		and String(event.get("detail", "")).begins_with(CARAVAN_DELIVERY_PREFIX)


func _update_caravan_time() -> void:
	var ticks := Time.get_ticks_msec()
	var server_now := world.now + floori((ticks - _caravan_snapshot_tick) / 1000.0)
	for clock: Label in _caravan_countdowns:
		var remaining: int = _caravan_countdowns[clock] - server_now
		clock.text = _duration(remaining)
	if ticks >= _caravan_arrival_until:
		var notice := ""
		if not _caravan_arrivals.is_empty():
			notice = _caravan_arrivals.pop_front()
			_caravan_arrival_until = ticks + 8000
		_caravan_notice_text.text = notice
		_caravan_notice.visible = not notice.is_empty()
	_territory_panel.show_caravan_notice(_caravan_notice_text.text)


func _caravan_feedback_text() -> String:
	if _caravan_waiting:
		return "Envoi en cours…"
	if not _caravan_transport_error.is_empty():
		return _caravan_transport_error
	if not _caravan_result.get("ok", true):
		return _caravan_result.get("message", "Cet envoi a été refusé.")
	return ""


func _update_caravan_footer() -> void:
	if not _caravan_footer.visible:
		return
	_caravan_total.text = "%s / %s" % [_caravan_load(), Valley.CARAVAN_CAPACITY]
	_caravan_total.accessibility_name = "Chargement · " + _caravan_total.text
	_caravan_submit.disabled = _caravan_waiting or _valley.state != "connected" or _valley.busy or _caravan_cargo.is_empty()
	_caravan_feedback.text = _caravan_feedback_text()
	_caravan_feedback.visible = not _caravan_feedback.text.is_empty()
	_caravan_feedback.add_theme_color_override("font_color", Ui.MUTED if _caravan_waiting else Ui.ALERT)
	Ui.single_line(_caravan_feedback)


func _note_valley_renames(atlas: Dictionary, timestamp: int) -> void:
	var previous: Dictionary = _remote_territory.get("cities", {})
	for id in atlas["cities"]:
		var current: String = atlas["cities"][id]["name"]
		if previous.has(id) and previous[id]["name"] != current:
			_valley_renames.push_front({"title": "Ville renommée",
				"detail": "La ville s’appelle désormais %s." % current, "at": timestamp})
	if _valley_renames.size() > World.MAX_LOG:
		_valley_renames.resize(World.MAX_LOG)


func _territory_changed(atlas: Dictionary) -> bool:
	for key in ["tiles", "kingdoms", "bot_tiles"]:
		if _remote_territory.get(key) != atlas.get(key):
			return true
	var cities: Dictionary = atlas["cities"]
	var previous_cities: Dictionary = _remote_territory["cities"]
	if cities.size() != previous_cities.size():
		return true
	for id in cities:
		var former: Dictionary = previous_cities.get(id, {})
		for key in ["name", "seat", "population", "specialty"]:
			if former.get(key) != cities[id].get(key):
				return true
	for seat in atlas["seats"]:
		var player: Dictionary = atlas["seats"][seat]
		var previous: Dictionary = _remote_territory["seats"][seat]
		for key in ["capital", "work", "supplies", "surveyed"]:
			if previous[key] != player[key]:
				return true
		if previous["research"].is_empty() != player["research"].is_empty() or previous["claims"].size() != player["claims"].size():
			return true
		for city in player["claims"]:
			if player["claims"][city]["tile"] != previous["claims"].get(city, {}).get("tile"):
				return true
	# Food and progress values update the open sheet in place during each refresh.
	return false


func _build_shell() -> void:
	var background := ColorRect.new()
	background.color = Ui.BG
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	_add_scrim()

	_frame = MarginContainer.new()
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "top", "right", "bottom"]:
		_frame.add_theme_constant_override("margin_" + side, 10)
	add_child(_frame)
	var shell := Ui.stack(7)
	shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(shell)

	_build_resource_bar(shell)
	_atlas_bar = Ui.row(8)
	_atlas_bar.hide()
	shell.add_child(_atlas_bar)
	var atlas_title := Ui.label("Carte du monde", 25, Ui.TEXT, true)
	atlas_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	atlas_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_atlas_bar.add_child(atlas_title)
	_atlas_valley = Ui.button("Jouer à deux", false, "territoires")
	_atlas_valley.visible = not demo_city and not OS.has_feature("web")
	_atlas_valley.pressed.connect(_open_valley_panel)
	_atlas_bar.add_child(_atlas_valley)
	_atlas_legend = Ui.panel(Ui.box(Ui.HUD, Ui.EDGE, 8, 8, 4))
	_atlas_legend.hide()
	shell.add_child(_atlas_legend)
	var legend := Ui.row(8)
	legend.alignment = BoxContainer.ALIGNMENT_CENTER
	_atlas_legend.add_child(legend)
	_own_legend = Ui.label("Mes terres", 13)
	_ally_legend = Ui.label("Terres de l’alliée", 13)
	legend.add_child(_own_legend)
	legend.add_child(Ui.label("·", 13, Ui.MUTED))
	legend.add_child(_ally_legend)
	legend.add_child(Ui.label("·", 13, Ui.MUTED))
	legend.add_child(Ui.label("Cités bots", 13, HexAtlas.KINGDOM_TINT))

	_status = Ui.label("Ville de démonstration" if demo_city else "", 12, Ui.MUTED if demo_city else Ui.ALERT, false, true)
	_status.name = "EtatVallee"
	shell.add_child(_status)
	_order_status = Ui.label("", 12, Ui.ALERT, false, true)
	_order_status.hide()
	shell.add_child(_order_status)

	_caravan_notice = Ui.panel(Ui.box(Color("#233b38f6"), Color("#648771"), 11, 9, 6))
	_caravan_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caravan_notice.hide()
	shell.add_child(_caravan_notice)
	_caravan_notice_text = Ui.label("", 14, Ui.MOSS, false, true)
	_caravan_notice.add_child(_caravan_notice_text)
	_build_war_notices(shell)

	_summary = Ui.panel(Ui.box(Color("#233b38f6"), Color("#648771"), 11, 9, 4))
	_summary.visible = false
	shell.add_child(_summary)
	var summary_row := Ui.row(7)
	_summary.add_child(summary_row)
	summary_row.add_child(Ui.icon("clock", 17, Ui.MOSS))
	_summary_text = Ui.label("La vallée a évolué", 14, Ui.TEXT, false, true)
	_summary_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	summary_row.add_child(_summary_text)
	var summary_button := Ui.button("Voir le bilan")
	summary_button.custom_minimum_size.y = 49
	summary_row.add_child(summary_button)
	summary_button.pressed.connect(_select_view.bind("chronique"))

	var clear_space := Control.new()
	clear_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clear_space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(clear_space)

	_reset_map = Ui.button("Recentrer", false, "focus")
	_reset_map.custom_minimum_size.y = 49
	_reset_map.add_theme_font_size_override("font_size", 13)
	_reset_map.size_flags_horizontal = Control.SIZE_SHRINK_END
	_reset_map.hide()
	_reset_map.pressed.connect(func() -> void:
		if is_instance_valid(_city):
			_city.reset_camera()
		elif is_instance_valid(_hex_map):
			if _hex_map.is_camera_offset():
				_hex_map.reset_camera()
			else:
				_hex_map.show_overview())
	shell.add_child(_reset_map)

	_build_activity(shell)

	_sheet = Ui.Motion.DetailSheet.new()
	var paper := Ui.box(Ui.SHEET, Ui.EDGE, 19, 13, 8)
	paper.shadow_color = Color("#0b1b2291")
	paper.shadow_size = 9
	paper.shadow_offset = Vector2(0, 4)
	_sheet.mount(self, paper)
	shell.add_child(_sheet)
	var sheet_content := Ui.stack(2)
	_sheet.surface.add_child(sheet_content)
	var sheet_bar := Ui.row(8)
	sheet_content.add_child(sheet_bar)
	_sheet_title = Ui.label("", 34, Ui.TEXT, true, true)
	_sheet_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sheet_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sheet_bar.add_child(_sheet_title)
	_sheet_close = Ui.button("Fermer")
	_sheet_close.custom_minimum_size.y = 49
	_sheet_close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sheet_close.add_theme_font_size_override("font_size", 13)
	sheet_bar.add_child(_sheet_close)
	_sheet_close.pressed.connect(_dismiss_details)
	sheet_content.add_child(Ui.Motion.StemRule.new())
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	sheet_content.add_child(_scroll)
	_caravan_footer = Ui.stack(4)
	_caravan_footer.hide()
	sheet_content.add_child(_caravan_footer)
	var caravan_actions := Ui.row(8)
	_caravan_footer.add_child(caravan_actions)
	_caravan_total = Ui.label("", 17, Ui.GOLD)
	_caravan_total.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caravan_actions.add_child(_caravan_total)
	_caravan_submit = Ui.button("Envoyer", true)
	_caravan_submit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_caravan_submit.pressed.connect(_send_caravan)
	caravan_actions.add_child(_caravan_submit)
	_caravan_feedback = Ui.label("", 14, Ui.ALERT)
	_caravan_feedback.hide()
	_caravan_footer.add_child(_caravan_feedback)
	_sheet_feedback = Ui.label("", 14, Ui.ALERT)
	_sheet_feedback.hide()
	sheet_content.add_child(_sheet_feedback)
	_frame.minimum_size_changed.connect(_queue_sheet_fit)

	var nav_rail := Ui.panel(Ui.dock_surface(20, 5, 4))
	nav_rail.name = "NavigationRail"
	shell.add_child(nav_rail)
	var nav_layers := Control.new()
	nav_layers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav_layers.custom_minimum_size.y = 68
	nav_rail.add_child(nav_layers)

	_nav_cursor = Panel.new()
	_nav_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nav_cursor.add_theme_stylebox_override("panel", Ui.box(Ui.DOCK_SELECTED, Color.TRANSPARENT, 15))
	_nav_cursor.hide()
	nav_layers.add_child(_nav_cursor)

	var nav := Ui.row(2)
	nav.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav_layers.add_child(nav)
	nav.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	nav.resized.connect(func() -> void: _sync_nav_cursor.call_deferred())
	for id in TABS:
		var button := Ui.navigation_button(TABS[id], id)
		button.name = id
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nav.add_child(button)
		button.pressed.connect(_select_view.bind(id))
		_tab_buttons[id] = button
	_territory_panel.mount_settlement()


func _build_resource_bar(parent: Container) -> void:
	var bar := Ui.panel(Ui.dock_surface(17, 5, 2))
	bar.name = "ResourceBar"
	parent.add_child(bar)
	var rows := Ui.stack(2)
	bar.add_child(rows)
	var counters := Ui.row(2)
	rows.add_child(counters)
	for id in World.RESOURCE_NAMES.keys() + ["fer", "vivres", "population"]:
		_add_resource_counter(counters, id)
	_essence_row = Ui.row(4)
	_essence_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_essence_row.hide()
	rows.add_child(_essence_row)
	for id in TechCatalog.ESSENCES:
		_add_resource_counter(_essence_row, id, true)


func _add_resource_counter(parent: HBoxContainer, id: String, essence := false) -> void:
	var resource := Ui.button("Population" if id == "population" else world.resource_name(id))
	resource.clip_text = true
	resource.custom_minimum_size = Vector2(86, 44) if essence else Vector2(38, 49)
	if not essence:
		resource.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resource.add_theme_font_size_override("font_size", 12)
	for state in Ui.BUTTON_TEXT_STATES:
		resource.add_theme_color_override(state, Color.TRANSPARENT)
	parent.add_child(resource)
	resource.pressed.connect(_select_resource.bind(id))
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resource.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var face: BoxContainer = Ui.row(3) if essence else Ui.stack(0)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(face)
	var emblem := Ui.texture_icon(Ui.RESOURCE_EMBLEMS[id], 23)
	emblem.name = "ResourceEmblem"
	face.add_child(emblem)
	var stock := Ui.label("0", 14 if essence else 13)
	stock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	face.add_child(stock)
	_stock_labels[id] = stock
	_stock_buttons[id] = resource


func _add_scrim() -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.22, 0.73, 1.0])
	gradient.colors = PackedColorArray([Color("#12232b82"), Color("#12232b00"), Color("#12232b00"), Color("#12232bb3")])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_to = Vector2(0.0, 1.0)
	var scrim := TextureRect.new()
	scrim.texture = texture
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(scrim)


func _build_activity(parent: Container) -> void:
	_activity = Ui.panel(Ui.box(Ui.HUD, Ui.EDGE, 12, 10, 6))
	parent.add_child(_activity)
	var line := Ui.row(9)
	_activity.add_child(line)
	_activity_icon = Ui.icon("clock", 22, Ui.GOLD)
	line.add_child(_activity_icon)
	var status := Ui.stack(4)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(status)
	var title := Ui.row(5)
	status.add_child(title)
	_activity_title = Ui.label("", 14, Ui.TEXT)
	_activity_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_activity_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_child(_activity_title)
	_activity_time = Ui.label("", 13, Ui.GOLD)
	title.add_child(_activity_time)
	_activity_progress = Ui.progress_bar()
	status.add_child(_activity_progress)
	_activity_open = Ui.button("Suivre")
	_activity_open.custom_minimum_size.y = 49
	_activity_open.add_theme_font_size_override("font_size", 13)
	_activity_open.pressed.connect(_open_next_activity)
	line.add_child(_activity_open)


func _resize() -> void:
	SafeArea.apply(self)
	_render(true)


func _select_view(next: String) -> void:
	if next == view:
		if next in ["cité", "territoires"] or _campaigns_open or not _resource_open.is_empty():
			_dismiss_details()
		return
	strategy_panels.close_hero_gallery()
	_clear_campaign_view()
	view = next
	_caravan_open = false
	if view == "chronique":
		_recap_read = true
	_inspect_visible = false
	_resource_open = ""
	_feedback = ""
	_render(false)


func _dismiss_details() -> void:
	if not _resource_open.is_empty():
		if _resource_open == "population":
			_feedback = ""
		_resource_open = ""
		_render(false)
	elif not _war_action.is_empty():
		_war_action = ""
		_war_units.clear()
		_feedback = ""
		_render(false)
	elif _campaigns_open and view == "expéditions":
		if _siege_battle_open:
			_siege_battle_open = false
		elif not _campaign_id.is_empty():
			_campaign_id = ""
		else:
			_campaigns_open = false
		_feedback = ""
		_render(false)
	elif view == "territoires":
		if _caravan_open:
			_caravan_open = false
			_render(false)
			return
		_atlas_selected = ""
		_valley_panel = false
		_feedback = ""
		_render(false)
	elif view != "cité":
		_select_view("cité")
	elif _workshop_open():
		_choose_site("academie", "bâtiment")
	elif _inspect_visible:
		_inspect_visible = false
		_render(false)


func _select_resource(id: String) -> void:
	if id == "population" or _resource_open == "population":
		_feedback = ""
	_resource_open = "" if _resource_open == id else id
	_render(false)


func _render(keep_scroll: bool) -> void:
	var had_sheet := _sheet.visible
	var old_scroll := _scroll.scroll_vertical if keep_scroll else 0
	_live_updates.clear()
	_caravan_countdowns.clear()
	_update_stage()

	var composing := view == "territoires" and _caravan_open and _resource_open.is_empty()
	var composing_war := not _war_action.is_empty() and _resource_open.is_empty()
	var workshop := _workshop_open()
	_sheet_title.add_theme_font_size_override("font_size", 30 if composing or composing_war else 34)
	_sheet_close.text = "Retour" if _resource_open.is_empty() and (composing_war or _campaigns_open or workshop) else "Fermer"
	var settlement := ""
	if view == "territoires" and not composing and not composing_war and not _atlas_cell_only and not _valley_panel and _resource_open.is_empty():
		if _territory_map()["cities"].has(_atlas_selected):
			settlement = _atlas_selected
	_territory_panel.present_settlement(settlement, keep_scroll)
	_territory_panel.place_war_notice(_war_notice, _caravan_notice)
	_frame.visible = settlement.is_empty()
	_caravan_footer.visible = composing
	_sheet.present(not _resource_open.is_empty() or (view == "cité" and _inspect_visible)
		or (view == "territoires" and settlement.is_empty() and (composing or composing_war or _valley_panel or not _atlas_selected.is_empty()))
		or view in ["marché", "expéditions", "chronique"])
	if _sheet.visible:
		if _options != null:
			_scroll.remove_child(_options)
			_options.queue_free()
		_options = Ui.stack(7)
		_options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_scroll.add_child(_options)
		if _resource_open == "population":
			_show_population()
		elif not _resource_open.is_empty():
			_show_resource(_resource_open)
		elif composing_war:
			_territory_panel.show_army_composition()
		else:
			match view:
				"cité": _show_city()
				"territoires": _show_atlas_selection()
				"marché": strategy_panels.show_market()
				"expéditions": _show_expeditions()
				"chronique": _show_journal()
		var room := 280.0 if view == "cité" else (540.0 if view == "chronique" else 460.0)
		var battle_sheet := view == "expéditions" and _resource_open.is_empty() and not _campaigns_open and strategy_panels.has_battle()
		if battle_sheet or composing_war or _campaigns_open or workshop:
			room = 520.0
		if _resource_open == "population":
			room = 510.0
		room = minf(room, size.y * 0.63)
		_sheet_ceiling = room
		_scroll.custom_minimum_size.y = minf(room, 156.0) if view == "cité" else room
		if battle_sheet and Strategy.battle_active(world):
			_options.minimum_size_changed.connect(_queue_sheet_fit)
		_queue_sheet_fit(old_scroll)
		var context := _detail_context()
		if had_sheet and context != _sheet_context:
			Ui.Motion.reveal_detail(_options)
		_sheet_context = context
	_sync_navigation()
	strategy_panels.refresh_hero_gallery()
	_update_live()


func _detail_context() -> String:
	if not _resource_open.is_empty():
		return _resource_open
	if not _war_action.is_empty():
		return "armée/" + _war_action + "/" + _war_reference
	if _campaigns_open:
		return "campagnes/" + _campaign_id + ("/bataille" if _siege_battle_open else "")
	match view:
		"cité": return selected_site + "/" + academy_mode
		"territoires": return "caravane" if _caravan_open else ("vallée" if _valley_panel else _atlas_selected)
		"marché": return view + "/" + strategy_panels.market_city
		"expéditions": return view + "/" + selected_expedition
	return view


func _queue_sheet_fit(previous_scroll := -1) -> void:
	if not _sheet.visible or not is_inside_tree():
		return
	if previous_scroll >= 0:
		_sheet_scroll_restore = previous_scroll
	# The wrapped labels report their real height once the scroll container has laid them out.
	var frame := get_tree().process_frame
	if not frame.is_connected(_fit_sheet):
		frame.connect(_fit_sheet, CONNECT_ONE_SHOT)


func _fit_sheet() -> void:
	var previous_scroll := _sheet_scroll_restore
	_sheet_scroll_restore = -1
	if not _sheet.visible:
		return
	var chrome := _frame.get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y
	var available := maxf(0.0, floorf(size.y - chrome))
	_scroll.custom_minimum_size.y = minf(minf(available, _sheet_ceiling), _options.get_combined_minimum_size().y + 6.0)
	if previous_scroll >= 0:
		_scroll.set_deferred("scroll_vertical", previous_scroll)


func _update_stage() -> void:
	if _stage_view == view and is_instance_valid(_city):
		_sync_city()
		return
	if _stage_view == view and is_instance_valid(_hex_map):
		return
	if is_instance_valid(_city):
		_city_offset = _city.camera_offset()
		_city_zoom = _city.camera.size
	if is_instance_valid(_hex_map):
		_hex_camera = _hex_map.camera_state()
	for layer in _stage.get_children():
		_stage.remove_child(layer)
		layer.queue_free()
	_stage_view = view
	_city = null
	_hex_map = null
	if view == "cité":
		_city = CityStage.new()
		if demo_city:
			_city.home_center = CityDemo.CAMERA_CENTER
			_city.home_zoom = CityDemo.CAMERA_ZOOM
			_city.zoom_limit = CityDemo.CAMERA_ZOOM_LIMIT
		_city.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_city.site_selected.connect(_choose_site)
		_city.market_selected.connect(_select_view.bind("marché"))
		_city.ground_selected.connect(_dismiss_details)
		_city.camera_changed.connect(func(moved: bool) -> void:
			_reset_map.visible = moved and view == "cité" and not _sheet.visible)
		_sync_city()
		_stage.add_child(_city)
		_city.set_camera_view(_city_offset, _city_zoom)
		return
	if view == "territoires":
		_hex_map = HexAtlas.new()
		_hex_map.sync(_territory_map(), _territory_seat(), _atlas_selected)
		_hex_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_hex_map.location_selected.connect(_choose_atlas_location)
		_hex_map.camera_changed.connect(func(moved: bool) -> void:
			_reset_map.text = "Recentrer" if moved else "Vue d’ensemble"
			_reset_map.visible = view == "territoires" and not _sheet.visible)
		_stage.add_child(_hex_map)
		_hex_map.restore_camera(_hex_camera)
		return

	var map := StrategyBackdrop.new()
	map.expeditions = view == "expéditions"
	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(map)
	if _campaigns_open:
		return
	if view == "chronique":
		var paper := ColorRect.new()
		paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		paper.color = Color("#13263270")
		paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stage.add_child(paper)
		return

	_add_marker(map, "pandagart", _capital_name(), false, Callable())
	if view == "expéditions":
		_add_marker(map, "foret", "Les Lanternes", selected_expedition == "foret", _choose_expedition.bind("foret"))
		_add_marker(map, "tour", "Tour du Voile", selected_expedition == "tour", _choose_expedition.bind("tour"))
	map.update_layout()


func _sync_city() -> void:
	_city.selected = selected_site if _inspect_visible else ""
	_city.lots = world.lots
	_city.levels = world.levels
	_city.lot_requirements = World.LOT_REQUIREMENTS
	var access := {}
	for site in World.LOTS:
		access[site] = world.lot_unlocked(site)
	_city.lot_access = access
	_city.mages = world.mages
	_city.active_site = ""
	if world.jobs.has("construction"):
		_city.active_site = world.construction_site(world.jobs["construction"]["id"])
	if _city.is_node_ready():
		_city.synchronize()


func _add_marker(map: Control, id: String, caption: String, active: bool, action: Callable) -> void:
	var marker := Ui.button(caption, active)
	marker.custom_minimum_size.y = 45
	marker.add_theme_font_size_override("font_size", 14)
	map.add_child(marker)
	marker.size = marker.get_combined_minimum_size()
	map.markers[id] = marker
	if action.is_valid():
		marker.pressed.connect(action)
	else:
		marker.focus_mode = Control.FOCUS_NONE
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _choose_faction(id: String) -> void:
	var kingdoms: Dictionary = _territory_map()["kingdoms"]
	for cell in kingdoms:
		if kingdoms[cell]["id"] == id:
			_choose_atlas_location(cell)
			return


func _choose_expedition(id: String) -> void:
	selected_expedition = id
	_feedback = ""
	_render(true)


func _choose_site(id: String, mode := "") -> void:
	if id == "academie":
		if not mode.is_empty():
			academy_mode = mode
		elif selected_site != id:
			academy_mode = "bâtiment"
	selected_site = id
	_inspect_visible = true
	_resource_open = ""
	_feedback = ""
	_render(true)


func _workshop_open() -> bool:
	return view == "cité" and _inspect_visible and _resource_open.is_empty() and selected_site == "academie" \
		and AcademyWorkshop.SCREENS.has(academy_mode)


func _visit_site(id: String, mode := "") -> void:
	if view != "cité":
		_select_view("cité")
	_city.focus_site(id)
	_choose_site(id, mode)


func _show_resource(id: String) -> void:
	_sheet_title.text = _stock_buttons[id].text
	var line := Ui.row(12)
	_options.add_child(line)
	line.add_child(Ui.texture_icon(Ui.RESOURCE_EMBLEMS[id], 26))
	var stock := Ui.label("", 16, Ui.TEXT)
	stock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(stock)
	var gain := Ui.stack(1)
	line.add_child(gain)
	var flow := Ui.label("", 19, Ui.MOSS)
	flow.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gain.add_child(flow)
	gain.add_child(Ui.label("Production", 12, Ui.MUTED))
	_live_updates.append(func() -> void:
		var essence := TechCatalog.ESSENCES.has(id)
		var amount: float = world.resources[id]
		stock.text = "%s en réserve" % (_decimal(amount) if essence else _number(amount))
		var rate: float = _resource_rates()[id]
		var output := _decimal(rate) if essence else _number(rate, true)
		flow.text = "%s%s/h" % ["" if id == "vivres" and rate == 0.0 else "+", output])
	if id in ["bois", "herbes"]:
		var visit := Ui.button("Voir la futaie" if id == "bois" else "Voir la serre lunaire")
		_options.add_child(visit)
		visit.pressed.connect(_visit_site.bind("futaie" if id == "bois" else "serre"))


func _show_population() -> void:
	_sheet_title.text = "Population"
	var panel := Ui.panel(Ui.box(Ui.SURFACE, Ui.LINE, 12, 10, 8))
	_options.add_child(panel)
	var summary := Ui.stack(4)
	panel.add_child(summary)
	var measures := Ui.row(8)
	summary.add_child(measures)
	var residents := Ui.stack(2)
	residents.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	measures.add_child(residents)
	var inhabitants := Ui.label("", 19)
	var housing := Ui.label("", 13, Ui.MUTED)
	var available := Ui.label("", 14, Ui.MOSS)
	for label in [inhabitants, housing, available]:
		residents.add_child(label)
	var food := Ui.stack(1)
	measures.add_child(food)
	food.add_child(Ui.label("Solde de vivres", 13, Ui.MUTED))
	var balance := Ui.label("", 19)
	var reserves := Ui.label("", 13, Ui.ALERT)
	food.add_child(balance)
	food.add_child(reserves)
	var warning := Ui.label("Sans vivres, des habitants partent toutes les 6 h.", 13, Ui.ALERT, false, true)
	summary.add_child(warning)
	_live_updates.append(func() -> void:
		inhabitants.text = "%s habitants" % world.population
		housing.text = "%s places de logement" % world.housing_capacity()
		var free_workers := world.free_workers()
		available.text = "1 habitant libre" if free_workers == 1 else "%s habitants libres" % free_workers
		var net := world.food_balance_per_hour()
		var sign_text := "−" if net < 0 else ("+" if net > 0 else "")
		balance.text = "%s%s vivres/h" % [sign_text, _number(absf(net))]
		balance.add_theme_color_override("font_color", Ui.ALERT if net < 0 else (Ui.MOSS if net > 0 else Ui.TEXT))
		reserves.visible = net < 0
		warning.visible = net < 0 and world.population > World.MIN_POPULATION
		if net < 0:
			var hours := world.food_reserve_hours()
			var time := "< 0,1" if hours > 0.0 and hours < 0.1 else ("%.1f" % hours).replace(".", ",")
			reserves.text = "Réserves : %s h" % time)

	_options.add_child(Ui.label("Main-d’œuvre", 24, Ui.TEXT, true))
	for site in World.BUILDINGS.keys() + World.LOTS.keys():
		var slots := world.worker_slots(site)
		if slots > 0:
			_add_worker_row(site, slots)
	_options.add_child(Ui.rule())
	_options.add_child(Ui.label("Gisements", 24, Ui.TEXT, true))
	var deposits := _exploited_deposits()
	_population_deposit_ids = deposits.keys()
	_population_deposit_ids.sort()
	if deposits.is_empty():
		_options.add_child(Ui.label("Aucun gisement exploité.", 13, Ui.MUTED))
		var visit := Ui.button("Voir les gisements sur la carte", false, "territoires")
		visit.pressed.connect(_open_deposit_cell.bind(""))
		_options.add_child(visit)
	for id in _population_deposit_ids:
		_territory_panel.show_deposit(id, deposits[id], true)


func _exploited_deposits() -> Dictionary:
	return Territory.exploited_deposits(world, "", Territory.seat_view(_territory_map(), _territory_seat()))


func _add_worker_row(site: String, slots: int) -> void:
	var spec: Dictionary = World.BUILDINGS.get(site, World.LOT_BUILDINGS.get(world.lots.get(site, ""), {}))
	var panel := Ui.panel(Ui.box(Ui.PANEL, Ui.LINE, 10, 8, 5))
	_options.add_child(panel)
	var line := Ui.row(6)
	panel.add_child(line)
	var description := Ui.stack(1)
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(description)
	description.add_child(Ui.label(spec["name"], 16, Ui.TEXT, false, true))
	var staffing := Ui.label("", 13, Ui.MUTED)
	description.add_child(staffing)
	var production := Ui.label("", 13, Ui.MOSS, false, true)
	description.add_child(production)
	var release := Ui.worker_button(site, spec["name"], -1)
	release.pressed.connect(_apply.bind(["release_worker", site]))
	var assign := Ui.worker_button(site, spec["name"], 1)
	assign.pressed.connect(_apply.bind(["assign_worker", site]))
	for button in [release, assign]:
		line.add_child(button)
	_live_updates.append(func() -> void:
		var workers: int = world.worker_assignments().get(site, 0)
		staffing.text = "%s / %s postes" % [workers, slots]
		production.text = _worker_production(site, spec, workers, slots))


func _worker_production(site: String, spec: Dictionary, workers: int, slots: int) -> String:
	var outputs := PackedStringArray()
	if spec.has("resource"):
		var id: String = spec["resource"]
		# Ventile le rendement de World.production_rates() pour un seul site.
		var level := pow(world.building_level(site), World.PRODUCTION_LEVEL_EXPONENT)
		var staffing := pow(float(workers) / slots, World.PRODUCTION_STAFFING_EXPONENT)
		var rate: float = spec["rate"] * level * staffing
		rate *= world.production_multipliers().get(id, 1.0)
		outputs.append("%s %s/h" % [_number(rate, true), World.RESOURCE_NAMES[id].to_lower()])
	if spec.has("food_per_worker"):
		outputs.append("%s vivres/h" % (workers * int(spec["food_per_worker"])))
	return " · ".join(outputs)


func _show_city() -> void:
	if World.LOTS.has(selected_site):
		_show_lot()
		return
	var id := selected_site
	var spec: Dictionary = World.BUILDINGS[id]
	if _workshop_open():
		_academy_workshop.show_screen(academy_mode)
		return
	_heading(spec["name"], spec["description"])
	if id == "academie":
		strategy_panels.academy_tabs()
		match academy_mode:
			"héros":
				strategy_panels.show_heroes()
				return
			"unités":
				strategy_panels.show_units()
				return
			"recherche":
				_territory_panel.show_research()
				return
		_academy_workshop.navigation()
	_add_site_construction(id)
	var effect := "+2 places pour la formation"
	var state := "Niveau %s" % int(world.levels[id])
	if spec.has("resource"):
		var rate := float(spec["rate"]) * pow(float(world.levels[id]), 0.9)
		var next_rate := float(spec["rate"]) * pow(float(world.levels[id]) + 1.0, 0.9)
		state += " · %s %s/h" % [_number(rate, true), World.RESOURCE_NAMES[spec["resource"]].to_lower()]
		effect = "%s par heure au prochain niveau" % _number(next_rate, true)
	var entry := _entry(state, effect if world.building_level(id) < World.MAX_BUILDING_LEVEL else "", BUILDING_ICONS[id])
	_city_upgrade_action(entry, id)

	if id == "academie":
		_options.add_child(Ui.rule())
		_add_job("formation", "Formation en cours")
		var trained := "1 mage formé" if world.mages == 1 else "%s mages formés" % world.mages
		_entry("Former à l’académie", "%s sur %s places" % [trained, world.mage_capacity()], "academie")
		_priced_action(_options, "Former un mage", World.TRAINING_COST, world.training_duration(), ["train_mage"],
			_training_blocker, "Un apprenti commence sa formation.")
		var research := Ui.button("Recherche", false, "academie")
		research.pressed.connect(_choose_site.bind("academie", "recherche"))
		_options.add_child(research)


func _show_lot() -> void:
	var lot := selected_site
	if not world.lot_unlocked(lot):
		_heading(World.LOTS[lot], world.lot_district(lot) + " · Sous la brume")
		_entry("Académie niveau %s" % World.LOT_REQUIREMENTS[lot],
			"La brume se lèvera quand l’académie atteindra ce niveau.", "lock")
		var academy := Ui.button("Voir l’académie", true)
		_options.add_child(academy)
		academy.pressed.connect(_visit_site.bind("academie"))
		return
	_heading(World.LOTS[lot] if world.lots[lot].is_empty() else World.LOT_BUILDINGS[world.lots[lot]]["name"],
		world.lot_district(lot) if world.lots[lot].is_empty() else World.LOTS[lot])
	_add_site_construction(lot)
	if not world.lots[lot].is_empty():
		var built: Dictionary = World.LOT_BUILDINGS[world.lots[lot]]
		var icon: String = built.get("resource", "cité")
		var level := world.building_level(lot)
		var summary: String = built["description"]
		if built.has("resource"):
			summary = "+%s %s/h · %s" % [_number(float(built["rate"]) * pow(float(level), 0.9), true),
				World.RESOURCE_NAMES[built["resource"]].to_lower(), built["description"]]
		var entry := _entry("Niveau %s" % level, summary, icon)
		_city_upgrade_action(entry, lot)
		if world.lots[lot] == "marche":
			strategy_panels.add_market_link(_options, strategy_panels.market_city)
		return
	var choices := world.available_buildings(lot)
	if choices.is_empty() and world.jobs.get("construction", {}).get("id", "").get_slice("/", 0) != lot:
		_options.add_child(Ui.label("Aucun bâtiment disponible ici à ce niveau.", 15, Ui.MUTED, false, true))
	for id in choices:
		var spec: Dictionary = World.LOT_BUILDINGS[id]
		var productivity: String = spec["description"]
		if spec.has("resource"):
			productivity = "+%s %s/h · %s" % [spec["rate"], World.RESOURCE_NAMES[spec["resource"]].to_lower(), productivity]
		var entry := _entry(spec["name"], productivity, spec.get("resource", "cité"))
		_priced_action(entry, "Construire", spec["cost"], spec["duration"], ["build", lot, id],
			_construction_blocker.bind(lot), "Le chantier est lancé sur ce terrain.")
		_options.add_child(Ui.rule())


func _territory_map() -> Dictionary:
	return _remote_territory if _remote_play else Territory.map_state(world)


func _territory_seat() -> String:
	return str(_valley_seat) if _remote_play else "1"


func _capital_name() -> String:
	var atlas := _territory_map()
	return atlas["cities"][atlas["seats"][_territory_seat()]["capital"]]["name"]


func _sync_solo_wars() -> bool:
	return _sync_wars(Territory.state(world)["wars"])


func _sync_wars(snapshot: Dictionary) -> bool:
	var current := snapshot.duplicate(true)
	# Elapsed combat time is not displayed. Keep the controls stable between strikes.
	for campaign: Dictionary in current.values():
		if campaign.has("battle"):
			campaign["battle"].erase("duration_seconds")
	if _wars == current:
		return false
	_wars = current
	return true


func _viewing_wars() -> bool:
	return _campaigns_open or (view == "territoires" and not _atlas_selected.is_empty())


func _clear_campaign_view() -> void:
	_war_action = ""
	_war_units.clear()
	_campaigns_open = false
	_campaign_id = ""
	_siege_battle_open = false


func _add_campaigns_link() -> void:
	var button := Ui.button("Campagnes", false, "territoires")
	button.pressed.connect(_open_campaigns.bind(""))
	_options.add_child(button)


func _open_campaigns(id: String) -> void:
	_enter_campaigns(id)
	_feedback = ""
	_render(false)


func _enter_campaigns(id: String) -> void:
	strategy_panels.close_hero_gallery()
	_clear_campaign_view()
	view = "expéditions"
	_campaigns_open = true
	_campaign_id = id
	_resource_open = ""
	_caravan_open = false
	_inspect_visible = false


func _open_siege_battle() -> void:
	_siege_battle_open = true
	_feedback = ""
	_render(false)


func _show_war_on_map(cell: String) -> void:
	_atlas_selected = ""
	_valley_panel = false
	_select_view("territoires")
	_hex_map.focus_cell(cell)


func _compose_war(action: String, reference: String) -> void:
	if _war_pending:
		return
	_war_action = action
	_war_reference = reference
	_war_units.clear()
	_feedback = ""
	_render(false)


func _finish_war(result: Dictionary) -> bool:
	_war_pending = false
	_order_failed = not result.get("ok", false)
	_feedback = result.get("message", "Cet ordre n’est plus disponible.")
	if not _order_failed and _viewing_wars():
		_enter_campaigns(result["war_id"])
		return true
	return false


func _war_now() -> int:
	if not _remote_play:
		return world.now
	return world.now + floori((Time.get_ticks_msec() - _caravan_snapshot_tick) / 1000.0)


func _build_war_notices(parent: VBoxContainer) -> void:
	_war_notice = Ui.stack(5)
	parent.add_child(_war_notice)
	_war_raid = _war_notice_row(Ui.ALERT)
	_war_raid_text = _war_raid.get_child(0)
	_war_raid_link = _war_raid.get_child(1)
	_war_invitation = _war_notice_row(Ui.GOLD)
	_war_invitation_text = _war_invitation.get_child(0)
	_war_invitation_link = _war_invitation.get_child(1)
	_war_raid_link.pressed.connect(func() -> void: _open_campaigns(_war_raid_link.get_meta("campaign", "")))
	_war_invitation_link.pressed.connect(func() -> void: _open_campaigns(_war_invitation_link.get_meta("campaign", "")))


func _war_notice_row(tint: Color) -> HBoxContainer:
	var panel := Ui.panel(Ui.box(Ui.HUD, tint.darkened(0.35), 11, 9, 5))
	_war_notice.add_child(panel)
	var row := Ui.row(8)
	panel.add_child(row)
	var words := Ui.label("", 14, Ui.TEXT, false, true)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(words)
	row.add_child(Ui.button("Voir"))
	return row


func _update_war_notices() -> void:
	var raid_id := ""
	var raid_at := 0
	var invitation_id := ""
	for id: String in _wars:
		var war: Dictionary = _wars[id]
		if _territory_panel.can_join(war) and invitation_id.is_empty():
			invitation_id = id
		var arrival := _territory_panel.incoming_raid_at(war)
		if arrival > 0 and (raid_id.is_empty() or arrival < raid_at):
			raid_id = id
			raid_at = arrival
	_war_raid.get_parent().visible = not raid_id.is_empty() and _campaign_id != raid_id
	if _war_raid.get_parent().visible:
		var target := _territory_panel.war_place(_wars[raid_id]["target"])
		_war_raid_text.text = "Une armée bot marche vers %s.\nArrivée %s · Préparez des renforts." % [target, _territory_panel.war_date(raid_at)]
		_war_raid_link.set_meta("campaign", raid_id)
		_war_raid_link.accessibility_name = "Voir la marche du bot"
	_war_invitation.get_parent().visible = not invitation_id.is_empty() and _campaign_id != invitation_id
	if _war_invitation.get_parent().visible:
		var target := _territory_panel.war_place(_wars[invitation_id]["target"])
		_war_invitation_text.text = "Invitation de l’alliée · %s" % target
		_war_invitation_link.set_meta("campaign", invitation_id)
		_war_invitation_link.accessibility_name = "Voir l’invitation de l’alliée"
	_war_notice.visible = _war_raid.get_parent().visible or _war_invitation.get_parent().visible


func _choose_atlas_location(id: String) -> void:
	if _valley_panel or _caravan_open or not _war_action.is_empty():
		return
	_atlas_selected = id
	_atlas_cell_only = false
	_feedback = ""
	_render(false)


func _open_deposit_cell(id: String) -> void:
	_resource_open = ""
	_caravan_open = false
	_clear_campaign_view()
	_valley_panel = false
	_atlas_selected = id
	_atlas_cell_only = true
	_feedback = ""
	if view == "territoires":
		_render(false)
	else:
		_select_view("territoires")
	if not id.is_empty():
		_hex_map.focus_cell(id, Vector2(0.50, 0.30))


func _show_atlas_selection() -> void:
	if _caravan_open:
		_show_caravan()
		return
	if _valley_panel:
		_show_valley()
		return
	var id := _atlas_selected
	_territory_panel.show_cell(id)


func _show_allegiance(id: String) -> void:
	selected_faction = id
	_options.add_child(Ui.rule())
	var selector := Ui.row(7)
	_options.add_child(selector)
	for other: String in World.FACTIONS:
		var button := Ui.button(World.FACTIONS[other]["city"], other == id, other)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		selector.add_child(button)
		button.pressed.connect(_choose_faction.bind(other))

	var faction: Dictionary = World.FACTIONS[id]
	var rival: Dictionary = world.rivals[id]
	var evolution := Ui.label("", 14, Ui.MOSS, false, true)
	_options.add_child(evolution)
	_live_updates.append(func() -> void:
		evolution.text = "Rang %s · prochain développement dans %s" % [int(rival["level"]), _duration(int(rival["next"]) - world.now)])

	_options.add_child(Ui.rule())
	_entry(faction["hero"], "Émissaire · " + faction["gift"], "academie")
	if world.allegiance.is_empty():
		var pledge := Ui.button("Prêter allégeance", true)
		_options.add_child(pledge)
		pledge.pressed.connect(_confirm_pledge.bind(id))
	elif world.allegiance == id:
		_options.add_child(Ui.label("L’émissaire a rejoint %s." % _capital_name(), 14, Ui.MOSS, false, true))
	else:
		_options.add_child(Ui.label("Vous avez prêté allégeance au " + World.FACTIONS[world.allegiance]["name"] + ".", 14, Ui.MUTED, false, true))


func _confirm_pledge(id: String) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "Prêter allégeance"
	dialog.dialog_text = "%s rejoindra votre cité. Ce choix d’allégeance est définitif pour cette partie." % World.FACTIONS[id]["hero"]
	dialog.ok_button_text = "Confirmer"
	dialog.cancel_button_text = "Revenir"
	dialog.theme = theme
	dialog.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(dialog)
	dialog.confirmed.connect(func() -> void:
		_apply(["pledge", id], "Votre émissaire vous attend à %s." % _capital_name())
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(335, 155))


func _show_expeditions() -> void:
	if _campaigns_open:
		_territory_panel.show_campaigns(_campaign_id, _siege_battle_open)
		return
	if strategy_panels.has_battle():
		strategy_panels.show_battle()
		_add_campaigns_link()
		return
	_heading("Expéditions", "")
	_add_campaigns_link()
	_add_job("expédition", "Patrouille des mages en cours")
	var selector := Ui.row(7)
	_options.add_child(selector)
	for id in World.EXPEDITIONS:
		var caption := "Les Lanternes" if id == "foret" else "Tour du Voile"
		var tab := Ui.button(caption, id == selected_expedition)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		selector.add_child(tab)
		tab.pressed.connect(_choose_expedition.bind(id))

	var id := selected_expedition
	var spec: Dictionary = World.EXPEDITIONS[id]
	var detail: String = Strategy.ENCOUNTERS[id].get("description", spec["description"])
	_entry(spec["name"], detail, "expéditions")
	strategy_panels.add_battle_entry(id)


func _show_journal() -> void:
	_heading("Chronique", "%s · %s" % [_capital_name(), world.city_stage()])
	if not absence.is_empty():
		var recap := Ui.panel(Ui.box(Color("#213934"), Color("#577a65"), 9, 12, 10))
		_options.add_child(recap)
		var receipt := Ui.stack(6)
		recap.add_child(receipt)
		receipt.add_child(Ui.label("Depuis votre dernière visite", 25, Ui.TEXT, true, true))
		receipt.add_child(Ui.label("Temps écoulé · %s" % _duration(absence["seconds"]), 14, Ui.MUTED))
		var gain := _cost(absence["gains"])
		if not gain.is_empty():
			receipt.add_child(Ui.label("Récolte et butin · " + gain, 15, Ui.MOSS, false, true))
		for event in absence["finished"] + absence["rivals"]:
			receipt.add_child(Ui.label(event["title"] + " · " + event["detail"], 14, Ui.TEXT, false, true))
		_options.add_child(Ui.rule())
	var events := world.chronicle
	if not _valley_renames.is_empty():
		events = _valley_renames + events
		events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] > b["at"])
	for event in events:
		var stamp := Time.get_datetime_dict_from_unix_time(int(event["at"]) + int(Time.get_time_zone_from_system()["bias"]) * 60)
		var date := "%02d/%02d · %02d:%02d" % [stamp["day"], stamp["month"], stamp["hour"], stamp["minute"]]
		var line := Ui.row(8)
		_options.add_child(line)
		line.add_child(Ui.icon("chronique", 17))
		var description := Ui.stack(2)
		description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(description)
		description.add_child(Ui.label(event["title"], 19, Ui.TEXT, true, true))
		description.add_child(Ui.label(event["detail"], 14, Ui.MUTED, false, true))
		line.add_child(Ui.label(date, 12, Ui.SOFT))
		_options.add_child(Ui.rule())


func _heading(title: String, text: String) -> void:
	_sheet_title.text = title
	var headline := Ui.stack(1)
	if not text.is_empty():
		headline.add_child(Ui.label(text, 15, Ui.MUTED, false, true))
	if not _feedback.is_empty() and not _uses_sheet_feedback():
		var feedback := Ui.label(_feedback, 14, Ui.ALERT if _order_failed else Ui.MOSS, false, true)
		if _order_failed:
			Ui.single_line(feedback)
		headline.add_child(feedback)
	if headline.get_child_count() > 0:
		_options.add_child(headline)
	else:
		headline.free()


func _uses_sheet_feedback() -> bool:
	return _resource_open == "population" or (_resource_open.is_empty()
		and (_campaigns_open or not _war_action.is_empty()))


func _entry(title: String, note: String, symbol: String, parent: VBoxContainer = null) -> VBoxContainer:
	var entry := Ui.stack(5)
	(parent if parent != null else _options).add_child(entry)
	var row := Ui.row(9)
	entry.add_child(row)
	var plaque := Ui.panel(Ui.box(Ui.PANEL, Ui.LINE, 8, 7, 7))
	plaque.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	plaque.add_child(Ui.icon(symbol, 20))
	row.add_child(plaque)
	var words := Ui.stack(0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	words.add_child(Ui.label(title, 27, Ui.TEXT, true, true))
	words.add_child(Ui.label(note, 13, Ui.MUTED, false, true))
	return entry


func _priced_action(parent: VBoxContainer, title: String, price: Dictionary, duration: int, order: Array, blocker: Callable, feedback: String) -> void:
	var quote := Ui.row(9)
	parent.add_child(quote)
	var totals: Dictionary = {}
	for id in World.RESOURCE_NAMES:
		if not price.has(id):
			continue
		var chip := Ui.row(4)
		quote.add_child(chip)
		chip.add_child(Ui.icon(id, 16, _resource_color(id)))
		var amount := Ui.label(str(int(price[id])), 15)
		amount.accessibility_name = "%s %s" % [int(price[id]), World.RESOURCE_NAMES[id]]
		amount.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		chip.add_child(amount)
		totals[id] = amount
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quote.add_child(spacer)
	if duration > 0:
		quote.add_child(Ui.icon("clock", 15, Ui.MUTED))
		quote.add_child(Ui.label(_duration(duration), 14, Ui.MUTED))

	var button := Ui.button(title, true)
	button.custom_minimum_size.y = 51
	parent.add_child(button)
	button.pressed.connect(_apply.bind(order, feedback))
	var warning := Ui.label("", 14, Ui.ALERT, false, true)
	parent.add_child(warning)
	_live_updates.append(func() -> void:
		var missing := {}
		for id in totals:
			var remaining := maxi(0, ceili(float(price[id]) - float(world.resources[id]) - 0.000001))
			totals[id].add_theme_color_override("font_color", Ui.ALERT if remaining > 0 else Ui.TEXT)
			if remaining > 0:
				missing[id] = remaining
		var reason: String = blocker.call() if blocker.is_valid() else ""
		if reason.is_empty() and not missing.is_empty():
			reason = "À réunir · " + _cost(missing)
		button.disabled = not reason.is_empty()
		warning.visible = button.disabled
		warning.text = reason)


func _add_site_construction(id: String) -> void:
	if world.jobs.has("construction") and String(world.jobs["construction"]["id"]).get_slice("/", 0) == id:
		_add_job("construction", "Chantier en cours")


func _city_upgrade_action(parent: VBoxContainer, id: String) -> void:
	if world.building_level(id) >= World.MAX_BUILDING_LEVEL:
		parent.add_child(Ui.label("Niveau maximum", 15, Ui.MOSS))
		return
	_priced_action(parent, "Améliorer", world.upgrade_cost(id), world.upgrade_duration(id), ["upgrade", id],
		_construction_blocker.bind(id), "Le chantier est lancé.")


func _construction_blocker(id: String) -> String:
	if not world.jobs.has("construction"):
		return ""
	var active: String = world.jobs["construction"]["id"]
	if active.get_slice("/", 0) == id:
		return "Les travaux sont en cours ici."
	return "Un chantier est déjà en cours."


func _training_blocker() -> String:
	if world.jobs.has("formation"):
		return "Un apprenti est déjà en formation."
	if world.mages >= world.mage_capacity():
		return "Améliorez l’académie pour libérer des places."
	return ""


func _resource_color(id: String) -> Color:
	match id:
		"bois": return Color("#e6ba80")
		"herbes": return Color("#a9d4a6")
		"pierre": return Color("#c4c1d5")
		"ecus": return Color("#efca88")
		_: return Color("#a9d8e5")


func _apply(order: Array, feedback := "") -> void:
	_order_failed = false
	var territorial_order: bool = order[0] == "territoire"
	var rename: bool = territorial_order and order[1] == "rename"
	var war_order: bool = order[0] == "guerre"
	if war_order and _war_pending:
		return
	if _remote_play or _valley.state in ["connecting", "retrying", "paused"]:
		if _valley.send_order(order[0], order.slice(1)):
			_remote_order_pending = true
			_war_pending = war_order
			if rename:
				_territory_panel.wait_for_rename()
			_remote_feedback = feedback
			_feedback = "Ordre envoyé à la vallée…"
		else:
			_order_failed = true
			if _valley.state != "connected":
				_feedback = _valley.message if _valley.state == "failed" else Valley.OFFLINE_ORDER
			elif _valley.busy:
				_feedback = "Un autre ordre est en cours."
			else:
				_feedback = "L’ordre n’a pas pu être envoyé. Réessayez."
		_render(true)
		return
	var report := _advance_world(_timestamp())
	_note_completion(report)
	var result := Territory.perform(world, order.slice(1)) if territorial_order else Actions.perform(world, order[0], order.slice(1))
	var followed_war := false
	if war_order:
		_sync_solo_wars()
		followed_war = _finish_war(result)
	_order_failed = not result.get("ok", false)
	if rename:
		if not _order_failed:
			world.record("territoire", "Ville renommée", result["message"])
		_territory_panel.wait_for_rename()
		_territory_panel.finish_rename(not _order_failed)
	var pending_territory: bool = territorial_order and not _order_failed and order[1] not in ["specialty", "rename"]
	_feedback = "" if pending_territory else result.get("message", feedback if result.get("ok", false) else "")
	if result.get("ok", false) or not report["finished"].is_empty() or not report["rivals"].is_empty():
		_save()
	_render(not followed_war)


func _add_job(category: String, title: String) -> void:
	if not world.jobs.has(category):
		return
	var job: Dictionary = world.jobs[category]
	var panel := Ui.panel(Ui.box(Ui.PANEL, Ui.LINE, 8, 10, 8))
	_options.add_child(panel)
	var stack := Ui.stack(4)
	panel.add_child(stack)
	var row := Ui.row(7)
	stack.add_child(row)
	row.add_child(Ui.icon("clock", 17))
	var task := title
	if category == "construction":
		task = world.construction_name(job["id"]) + " en chantier"
	var caption := Ui.label(task, 14, Ui.TEXT, false, true)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	var remaining := Ui.label("", 13, Ui.GOLD)
	row.add_child(remaining)
	var bar := Ui.progress_bar()
	stack.add_child(bar)
	bar.max_value = maxf(1.0, float(job["end"]) - float(job["start"]))
	_live_updates.append(func() -> void:
		var left := maxi(0, int(job["end"]) - world.now)
		remaining.text = _duration(left)
		bar.value = bar.max_value - left)


func _sync_navigation() -> void:
	var animate_tabs := _nav_cursor.visible and Ui.Motion.has_movement()
	for id in _tab_buttons:
		var button: Ui.Motion.NavigationButton = _tab_buttons[id]
		button.set_current(id == view, animate_tabs)
	var idle_counter := Ui.box(Color.TRANSPARENT, Color.TRANSPARENT, 13, 4, 0)
	var selected_counter := Ui.box(Ui.DOCK_SELECTED, Color.TRANSPARENT, 13, 4, 0)
	for id in _stock_buttons:
		var counter: Button = _stock_buttons[id]
		var selected_counter_now: bool = id == _resource_open
		Ui.button_surfaces(counter, selected_counter if selected_counter_now else idle_counter, selected_counter)
		_stock_labels[id].add_theme_color_override("font_color", Ui.GOLD if selected_counter_now else Ui.TEXT)
	_sync_nav_cursor.call_deferred()
	_atlas_bar.visible = view == "territoires"
	_atlas_valley.text = "Votre vallée" if _remote_play else "Jouer à deux"
	_atlas_legend.visible = _atlas_bar.visible and _remote_play
	if _atlas_legend.visible:
		_own_legend.add_theme_color_override("font_color", HexAtlas.SEAT_TINTS[_territory_seat()])
		_ally_legend.add_theme_color_override("font_color", HexAtlas.SEAT_TINTS[str(3 - _valley_seat)])
	var has_hex := is_instance_valid(_hex_map)
	_reset_map.visible = not _sheet.visible and ((is_instance_valid(_city) and _city.is_camera_offset()) or has_hex)
	_reset_map.text = "Vue d’ensemble" if has_hex and not _hex_map.is_camera_offset() else "Recentrer"
	_summary.visible = not absence.is_empty() and not _recap_read and view == "cité" and not _sheet.visible
	if _summary.visible:
		var events: int = absence["finished"].size() + absence["rivals"].size()
		_summary_text.text = "Après %s d’absence" % _duration(absence["seconds"])
		if events > 0:
			_summary_text.text += " · %s événement%s" % [events, "s" if events > 1 else ""]


func _sync_nav_cursor() -> void:
	var button: Button = _tab_buttons.get(view)
	if button == null or not button.get_rect().has_area():
		return
	var rect := button.get_rect().grow(-1.0)
	if rect.is_equal_approx(_nav_cursor_target):
		return
	_nav_cursor_target = rect
	if _nav_slide != null:
		_nav_slide.kill()
	if not _nav_cursor.visible or not Ui.Motion.has_movement():
		_nav_cursor.position = rect.position
		_nav_cursor.size = rect.size
		_nav_cursor.show()
		return
	_nav_slide = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_nav_slide.tween_property(_nav_cursor, "position", rect.position, 0.25)
	_nav_slide.tween_property(_nav_cursor, "size", rect.size, 0.25)


func _next_activity() -> Dictionary:
	var jobs: Array[Dictionary] = []
	for category in world.jobs:
		var job: Dictionary = world.jobs[category].duplicate()
		job["category"] = category
		jobs.append(job)
	for training in world.strategy_data["training"]:
		jobs.append({"category": training["kind"], "id": training["id"],
			"start": training["started_at"], "end": training["due_at"]})
	for trip in world.strategy_data["shipments"]:
		jobs.append({"category": "caravane", "id": trip["city"], "start": trip["started_at"], "end": trip["due_at"]})
	jobs.append_array(Territory.activity_rows(world, Territory.seat_view(_territory_map(), _territory_seat())))
	var earliest := {}
	for job in jobs:
		if earliest.is_empty() or int(job["end"]) < int(earliest["end"]):
			earliest = job
	if not earliest.is_empty():
		earliest["count"] = jobs.size()
	elif strategy_panels.has_battle():
		earliest = {"category": "battle", "id": Strategy.battle(world)["site"]}
	return earliest


func _open_next_activity() -> void:
	var job := _next_activity()
	match job.get("category", ""):
		"construction":
			_visit_site(world.construction_site(job["id"]))
		"formation":
			_visit_site("academie", "bâtiment")
		"hero", "unit":
			_visit_site("academie", "héros" if job["category"] == "hero" else "unités")
		"caravane":
			strategy_panels.market_city = job["id"]
			_select_view("marché")
		"expédition", "battle":
			selected_expedition = job["id"]
			_select_view("expéditions")
		"territoires":
			if view != "territoires":
				_select_view("territoires")
			_valley_panel = false
			_hex_map.focus_cell(job["id"])
			_choose_atlas_location(job["id"])
		_:
			_select_view("chronique")


func _update_activity() -> void:
	var job := _next_activity()
	var completed := world.now < _completion_until
	_activity.visible = not _sheet.visible and (not job.is_empty() or completed)
	if not _activity.visible:
		return
	if job.is_empty():
		_activity_title.text = _latest_completion
		_activity_time.text = ""
		_activity_icon.texture = Ui.image("check")
		_activity_progress.hide()
		_activity_open.text = "Voir"
		return
	var category: String = job["category"]
	if category == "battle":
		var settled := Strategy.battle(world).has("report")
		_activity_title.text = World.EXPEDITIONS[job["id"]]["name"]
		_activity_time.text = "Terminée" if settled else "En cours"
		_activity_icon.texture = Ui.image("expéditions")
		_activity_progress.hide()
		_activity_open.text = "Bilan" if settled else "Suivre"
		return
	var titles := {"formation": "Formation d’un mage", "expédition": "Expédition des mages",
		"caravane": "Caravane", "hero": "Formation du héros", "unit": "Recrutement"}
	var symbols := {"construction": "hammer", "formation": "academie", "expédition": "expéditions",
		"caravane": "marché", "hero": "academie", "unit": "cité", "territoires": "territoires"}
	_activity_title.text = world.construction_name(job["id"]) if category == "construction" else job.get("title", titles.get(category, ""))
	if int(job["count"]) > 1:
		_activity_title.text += " · +%s" % (int(job["count"]) - 1)
	_activity_time.text = _duration(int(job["end"]) - world.now)
	_activity_icon.texture = Ui.image(symbols[category])
	_activity_progress.show()
	_activity_progress.max_value = maxi(1, int(job["end"]) - int(job["start"]))
	_activity_progress.value = int(world.now) - int(job["start"])
	_activity_open.text = "Suivre"


func _update_live() -> void:
	if _resource_open == "population":
		var ids := _exploited_deposits().keys()
		ids.sort()
		if ids != _population_deposit_ids:
			_render(true)
			return
	if is_instance_valid(_hex_map):
		_hex_map.sync(_territory_map(), _territory_seat(), _atlas_selected)
		_hex_map.sync_caravans(_caravans)
		_hex_map.sync_wars(_wars)
	var has_essences := false
	for id in _stock_labels:
		if id == "population":
			var housing := world.housing_capacity()
			_stock_labels[id].text = "%s / %s" % [world.population, housing]
			_stock_buttons[id].accessibility_name = "Population, %s habitants, %s places de logement" % [world.population, housing]
			continue
		var amount: float = world.resources[id]
		var essence := TechCatalog.ESSENCES.has(id)
		if essence:
			_stock_buttons[id].visible = amount > 0.0
			has_essences = has_essences or amount > 0.0
		var stock := _decimal(amount) if essence else _number(amount)
		_stock_labels[id].text = stock
		_stock_buttons[id].accessibility_name = "%s, %s en réserve" % [_stock_buttons[id].text, stock]
	_essence_row.visible = has_essences
	_sheet_feedback.visible = _uses_sheet_feedback() and not _feedback.is_empty()
	if _sheet_feedback.visible:
		_sheet_feedback.text = _feedback
		_sheet_feedback.add_theme_color_override("font_color", Ui.ALERT if _order_failed else Ui.MOSS)
		Ui.single_line(_sheet_feedback)
	_update_status()
	for update in _live_updates:
		update.call()
	_update_caravan_footer()
	_update_caravan_time()
	_update_war_notices()
	_update_activity()


func _update_status() -> void:
	_order_status.visible = _order_failed and not _feedback.is_empty() and (_remote_play or _valley.state != "idle") \
		and (not _sheet.visible or (not _resource_open.is_empty() and _resource_open != "population"))
	_order_status.text = _feedback
	if _remote_play or _valley.state != "idle":
		var caption := "Hors ligne"
		var color := Ui.ALERT
		match _valley.state:
			"connected":
				caption = "En ligne"
				color = Ui.MOSS
			"connecting", "retrying":
				caption = "Reconnexion…"
				color = Ui.GOLD
		if not _valley.last_received_time.is_empty():
			caption += " · " + _valley.last_received_time
		if not _valley.message.is_empty() and _valley.state != "retrying":
			caption += "\n" + _valley.message
		_status.text = caption
		_status.visible = true
		_status.add_theme_color_override("font_color", color)
	elif not demo_city:
		_status.visible = not _save_ok or store.recovered or not _valley.message.is_empty()
		_status.text = _valley.message
		if _status.text.is_empty():
			_status.text = "Sauvegarde précédente récupérée" if store.recovered else "Sauvegarde locale indisponible"
		_status.add_theme_color_override("font_color", Ui.ALERT)


func _resource_rates() -> Dictionary:
	var rates := world.production_rates()
	var territorial_rates := Territory.yield_rates(world, Territory.seat_view(_territory_map(), _territory_seat()))
	for resource in territorial_rates:
		rates[resource] += territorial_rates[resource]
	return rates


func _decimal(value: float) -> String:
	if value >= 10000.0:
		return _number(value)
	if value > 0.0 and value < 0.001:
		return "< 0,001"
	return ("%.3f" % value).rstrip("0").trim_suffix(".").replace(".", ",")


func _cost(values: Dictionary) -> String:
	var parts := PackedStringArray()
	for resource in World.RESOURCE_NAMES:
		var amount := int(values.get(resource, 0))
		if amount > 0:
			parts.append("%s %s" % [_number(amount), World.RESOURCE_NAMES[resource].to_lower()])
	return " · ".join(parts)


func _number(value: float, round_up := false) -> String:
	if value >= 1000000.0:
		return ("%.1f M" % (value / 1000000.0)).replace(".", ",")
	if value >= 10000.0:
		return ("%.1f k" % (value / 1000.0)).replace(".", ",")
	return str(roundi(value) if round_up else floori(value + 0.000001))


func _duration(value: int) -> String:
	var seconds := maxi(0, value)
	if seconds >= 86400:
		return "%s j %s h" % [floori(seconds / 86400.0), floori((seconds % 86400) / 3600.0)]
	if seconds >= 3600:
		var minutes := floori((seconds % 3600) / 60.0)
		var hours := floori(seconds / 3600.0)
		return "%s h %02d min" % [hours, minutes] if minutes > 0 else "%s h" % hours
	if seconds >= 60:
		var minutes := floori(seconds / 60.0)
		return "%s min %02d s" % [minutes, seconds % 60] if seconds % 60 > 0 else "%s min" % minutes
	return "%s s" % seconds
