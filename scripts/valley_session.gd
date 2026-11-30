extends Node
## Two-seat valley transport. All orders are resolved against the host's saves and clock.

signal status_changed
signal updated(result: Dictionary)

const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Territory = preload("res://scripts/territory.gd")
const Map = preload("res://scripts/territory_map.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const WarMap = preload("res://scripts/war_map.gd")
const TerritoryMigration = preload("res://scripts/territory_migration.gd")
const PORT := 24422
const PROTOCOL := 6
const HANDSHAKE_MS := 7500
const SAVE_FILE := "carte-vallee.json"
const SAVE_VERSION := 4
const CARAVAN_CAPACITY := 100
const CARAVAN_BASE_SECONDS := 68
const CARAVAN_SECONDS_PER_HEX := 9
const SAVE_ERROR := "Le serveur n’a pas pu enregistrer cet ordre."

var state := "idle"
var message := ""
var snapshot: Dictionary = {}
var neighbor: Dictionary = {}
var territory_map: Dictionary = {}
var busy := false
var _network: SceneMultiplayer
var _peer: ENetMultiplayerPeer
var _hosting := false
var _codes := PackedStringArray()
var _seats := {}
var _waiting := {}
var _worlds := {}
var _caravans: Array = []
var _exchange_requests := {"1": {}, "2": {}}
var _next_map_check := 0
var _pending_finished := {}
var _last_saved := 0
var _save_path := ""
var _seat_requested := 0
var _code_requested := ""
var _deadline := 0


func _ready() -> void:
	_network = SceneMultiplayer.new()
	get_tree().set_multiplayer(_network, get_path())
	_network.connected_to_server.connect(_send_login)
	_network.connection_failed.connect(_lost_connection)
	_network.server_disconnected.connect(_lost_connection)
	_network.peer_connected.connect(_peer_arrived)
	_network.peer_disconnected.connect(_peer_left)


func _exit_tree() -> void:
	if _peer != null:
		_peer.close()
	get_tree().set_multiplayer(null, get_path())


func serve(address: String, port: int, folder: String, codes: PackedStringArray) -> Error:
	if codes.size() != 2 or codes[0].length() < 6 or codes[1].length() < 6 or codes[0] == codes[1]:
		return ERR_INVALID_PARAMETER
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip(address)
	var result := peer.create_server(port, 4)
	if result != OK:
		return result
	var now := _timestamp()
	_save_path = folder.path_join(SAVE_FILE)
	if not _load_state(folder, now):
		peer.close()
		return ERR_FILE_CORRUPT
	Bots.ensure(territory_map)
	if territory_map.has("wars"):
		territory_map["war_effects"] = WarMap.production_effects(territory_map)
	for seat in [1, 2]:
		var world: World = _worlds[seat]
		world.strategy_data.erase(Territory.KEY)
		TerritoryMigration.clear_legacy(world)
		world.bind_deposit_map(territory_map, str(seat))
		Strategy.ensure(world)
	if DirAccess.make_dir_recursive_absolute(folder) != OK or _advance_valley(now, true).is_empty():
		peer.close()
		return ERR_CANT_CREATE
	_codes = codes
	_hosting = true
	_peer = peer
	_network.multiplayer_peer = peer
	return OK


func _load_state(folder: String, now: int) -> bool:
	_worlds.clear()
	_caravans.clear()
	_exchange_requests = {"1": {}, "2": {}}
	if not FileAccess.file_exists(_save_path):
		for seat in [1, 2]:
			var store := Store.new(folder.path_join("cite-%s" % seat))
			var world: World = store.load_world(now, false)
			if store.read_only:
				return false
			_worlds[seat] = world
		territory_map = Territory.new_map(now, true)
		return _migrate_outposts(TerritoryMigration.load_registry(folder), now)

	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(_save_path))
	if not data is Dictionary or not data.get("worlds") is Dictionary:
		return false
	var saved_version: Variant = data.get("version")
	if not World.valid_number(saved_version) or floorf(saved_version) != saved_version:
		return false
	var version := int(saved_version)
	if version not in [1, 2, 3, SAVE_VERSION] or not Territory.valid_map(data.get("map"), ["1", "2"]):
		return false
	for seat in [1, 2]:
		var saved: Variant = data["worlds"].get(str(seat))
		var world := World.new(now)
		if not saved is Dictionary or not world.restore(saved):
			return false
		_worlds[seat] = world
	territory_map = data["map"]
	if version in [3, SAVE_VERSION]:
		return _load_exchange(data.get("exchange"))
	if version == 2:
		return true
	var key := TerritoryMigration.REGISTRY_KEY
	return _migrate_outposts(data[key] if data.has(key) else TerritoryMigration.load_registry(folder), now)


func _migrate_outposts(registry: Variant, now: int) -> bool:
	return TerritoryMigration.migrate_valley(territory_map, registry, {"1": _worlds[1], "2": _worlds[2]}, now)


func _load_exchange(data: Variant) -> bool:
	if not data is Dictionary or not data.get("requests") is Dictionary or not data.get("caravans") is Array:
		return false
	var requests: Dictionary = data["requests"]
	for seat in ["1", "2"]:
		if not requests.get(seat) is Dictionary:
			return false
		for id in requests[seat]:
			var receipt: Variant = requests[seat][id]
			if not _valid_request_id(id) or not receipt is Dictionary or receipt.get("request_id") != id \
					or not receipt.get("ok") is bool or not receipt.get("message") is String:
				return false
			if receipt["ok"]:
				if not World.valid_number(receipt.get("due_at")) or receipt["due_at"] <= 0 \
						or int(receipt["due_at"]) != receipt["due_at"]:
					return false
				receipt["due_at"] = int(receipt["due_at"])
	var active := {"1": {}, "2": {}}
	for caravan in data["caravans"]:
		if not caravan is Dictionary or not _valid_request_id(caravan.get("request_id")) \
				or not World.valid_number(caravan.get("from_seat")) or caravan["from_seat"] not in [1.0, 2.0]:
			return false
		var seat := int(caravan["from_seat"])
		var other := 3 - seat
		var id: String = caravan["request_id"]
		var receipt: Dictionary = requests[str(seat)].get(id, {})
		var destination: Variant = caravan.get("destination")
		var started_at: Variant = caravan.get("started_at")
		var due_at: Variant = caravan.get("due_at")
		if active[str(seat)].has(id) or not receipt.get("ok", false) \
				or not World.valid_number(started_at) or started_at <= 0 or int(started_at) != started_at \
				or not World.valid_number(due_at) or due_at <= started_at or int(due_at) != due_at \
				or int(due_at) != receipt["due_at"] \
				or not _allied_destination(destination, other):
			return false
		var cargo: Variant = caravan.get("cargo")
		if not _cargo_error(_worlds[seat], cargo, destination != _capital(other), true).is_empty():
			return false
		for resource in cargo:
			cargo[resource] = int(cargo[resource])
		_caravans.append(_caravan(id, seat, destination, cargo, int(started_at), int(due_at)))
		active[str(seat)][id] = true
	_exchange_requests = requests
	return true


func _save_state(now: int) -> bool:
	var worlds := {}
	for seat in [1, 2]:
		worlds[str(seat)] = _worlds[seat].snapshot()
	# Stage both worlds, the map and the exchange ledger in the same commit.
	var staged := _save_path + ".next"
	var file := FileAccess.open(staged, FileAccess.WRITE)
	if file == null:
		return false
	var exchange := {"requests": _exchange_requests, "caravans": _caravans}
	file.store_string(JSON.stringify({"version": SAVE_VERSION, "map": territory_map, "worlds": worlds,
		"exchange": exchange}, "", false, true))
	file.flush()
	var written := file.get_error() == OK
	file.close()
	if not written or DirAccess.rename_absolute(staged, _save_path) != OK:
		DirAccess.remove_absolute(staged)
		return false
	_last_saved = now
	return true


func join(address: String, port: int, seat: int, code: String) -> void:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var result := peer.create_client(address, port)
	if result != OK:
		_fail("Impossible de joindre le serveur de la vallée.")
		return
	_peer = peer
	_network.multiplayer_peer = peer
	_seat_requested = seat
	_code_requested = code
	_deadline = Time.get_ticks_msec() + HANDSHAKE_MS
	state = "connecting"
	status_changed.emit()


func leave() -> void:
	if _peer != null:
		_peer.close()
		_network.multiplayer_peer = null
		_peer = null
	state = "idle"
	message = ""
	_code_requested = ""
	snapshot.clear()
	neighbor.clear()
	territory_map.clear()
	busy = false


func refresh() -> void:
	if state == "connected":
		_pull.rpc_id(1)


func send_order(command: String, parameters: Array) -> bool:
	if state != "connected" or busy:
		return false
	if rpc_id(1, "_order", command, parameters) != OK:
		return false
	busy = true
	_deadline = Time.get_ticks_msec() + HANDSHAKE_MS
	return true


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _hosting:
		for id in _waiting.keys():
			if now >= _waiting[id]:
				_waiting.erase(id)
				_peer.disconnect_peer(id)
		if now >= _next_map_check:
			_next_map_check = now + 1000
			var timestamp := _timestamp()
			if WarMap.has_activity(territory_map) and timestamp > _worlds[1].now \
					or Bots.next_tick(territory_map) <= timestamp \
					or _caravans.any(func(caravan: Dictionary) -> bool: return caravan["due_at"] <= timestamp):
				_advance(0)
	elif (state == "connecting" or busy) and now >= _deadline:
		_fail("Le serveur ne répond pas. Vous pouvez réessayer.")


func _peer_arrived(id: int) -> void:
	if _hosting:
		_waiting[id] = Time.get_ticks_msec() + HANDSHAKE_MS


func _peer_left(id: int) -> void:
	_waiting.erase(id)
	_pending_finished.erase(_seats.get(id))
	_seats.erase(id)


func _send_login() -> void:
	_login.rpc_id(1, PROTOCOL, _seat_requested, _code_requested)
	_code_requested = ""


func _lost_connection() -> void:
	if state == "connecting" or state == "connected":
		_fail("Connexion au serveur interrompue.")


func _fail(note: String) -> void:
	leave()
	state = "failed"
	message = note
	status_changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func _login(version: int, seat: int, code: String) -> void:
	var sender := _network.get_remote_sender_id()
	if not _hosting or not _waiting.has(sender):
		return
	if version != PROTOCOL:
		_denied.rpc_id(sender, "Cette vallée utilise une autre version de Pandagart.")
	elif seat not in [1, 2] or code.length() > 128 or code != _codes[seat - 1]:
		_denied.rpc_id(sender, "Le code ne correspond pas à cette cité.")
	elif seat in _seats.values():
		_denied.rpc_id(sender, "Cette cité est déjà ouverte sur un autre appareil.")
	else:
		_waiting.erase(sender)
		_seats[sender] = seat
		_send_snapshot(sender, _advance(seat), {})


@rpc("authority", "call_remote", "reliable")
func _denied(note: String) -> void:
	if state == "connecting":
		_fail(note)


@rpc("any_peer", "call_remote", "reliable")
func _pull() -> void:
	var sender := _network.get_remote_sender_id()
	if _hosting and _seats.has(sender):
		_send_snapshot(sender, _advance(_seats[sender]), {})


@rpc("any_peer", "call_remote", "reliable")
func _order(command: String, parameters: Array) -> void:
	var sender := _network.get_remote_sender_id()
	if not _hosting or not _seats.has(sender):
		return
	var seat: int = _seats[sender]
	var world: World = _worlds[seat]
	var report := _advance(seat)
	if report.is_empty():
		_send_snapshot(sender, _empty_report(), {"ok": false, "message": SAVE_ERROR})
		return
	if command == "caravane":
		_send_snapshot(sender, report, _exchange_order(seat, parameters))
		return
	var previous := {seat: world.snapshot()}
	if command == "guerre":
		previous[3 - seat] = _worlds[3 - seat].snapshot()
	var previous_map := territory_map.duplicate(true) if command in ["territoire", "guerre"] else {}
	var result: Dictionary
	if command == "territoire":
		result = Territory.perform_on_map(world, territory_map, str(seat), parameters)
	elif command == "guerre":
		result = WarMap.perform(territory_map, _war_worlds(), str(seat), parameters)
	else:
		result = Actions.perform(world, command, parameters)
	if result.get("ok", false) and not _save_state(world.now):
		_restore_checkpoint(previous, previous_map)
		result = {"ok": false, "message": SAVE_ERROR}
	_send_snapshot(sender, report, result)


func _exchange_order(seat: int, parameters: Array) -> Dictionary:
	if parameters.size() != 3 or not _valid_request_id(parameters[2]):
		return {"ok": false, "message": "Identifiant ou paramètres de caravane invalides."}
	var id: String = parameters[2]
	var requests: Dictionary = _exchange_requests[str(seat)]
	if requests.has(id):
		return requests[id]
	var world: World = _worlds[seat]
	var other := 3 - seat
	var destination: Variant = parameters[0]
	var cargo: Variant = parameters[1]
	var result := {"ok": false, "request_id": id}
	var previous_stock := world.resources.duplicate()
	if not _allied_destination(destination, other):
		result["message"] = "La destination doit être la capitale ou un bourg de votre alliée."
	else:
		var error := _cargo_error(world, cargo, destination != _capital(other))
		if not error.is_empty():
			result["message"] = error
		elif not world.spend(cargo):
			result["message"] = "Les ressources à la capitale sont insuffisantes."
		else:
			var distance := Map.distance(Map.coordinates(_capital(seat)), Map.coordinates(destination))
			var due_at := world.now + CARAVAN_BASE_SECONDS + distance * CARAVAN_SECONDS_PER_HEX
			_caravans.append(_caravan(id, seat, destination, cargo, world.now, due_at))
			territory_map["cities"][_capital(seat)]["food"] = world.resources["vivres"]
			result.merge({"ok": true, "due_at": due_at,
				"message": "Caravane en route vers %s." % territory_map["cities"][destination]["name"]}, true)
	requests[id] = result
	if _save_state(world.now):
		return result
	requests.erase(id)
	if result["ok"]:
		_caravans.pop_back()
		world.resources = previous_stock
		territory_map["cities"][_capital(seat)]["food"] = previous_stock["vivres"]
	return {"ok": false, "request_id": id, "message": SAVE_ERROR}


func _capital(seat: int) -> String:
	return territory_map["seats"][str(seat)]["capital"]


func _allied_destination(destination: Variant, seat: int) -> bool:
	return destination is String and destination.length() <= 32 \
		and territory_map["cities"].get(destination, {}).get("seat") == str(seat)


static func _valid_request_id(id: Variant) -> bool:
	return id is String and id.length() <= 64 and not id.strip_edges().is_empty()


static func _cargo_error(world: World, cargo: Variant, to_bourg: bool, from_save := false) -> String:
	if not cargo is Dictionary or cargo.is_empty() or cargo.size() > world.resources.size():
		return "Le chargement doit contenir au moins une ressource."
	var total := 0
	for resource in cargo:
		if not resource is String or not world.resources.has(resource):
			return "Le chargement contient une ressource inconnue."
		if to_bourg and resource != "vivres":
			return "Seuls les vivres peuvent être livrés à un bourg."
		var amount: Variant = cargo[resource]
		if not (amount is int or (from_save and World.valid_number(amount))) or amount < 1:
			return "Chaque quantité doit être un entier positif."
		if amount > CARAVAN_CAPACITY:
			return "Une caravane peut transporter au plus %s unités." % CARAVAN_CAPACITY
		if int(amount) != amount:
			return "Chaque quantité doit être un entier positif."
		total += int(amount)
	if total > CARAVAN_CAPACITY:
		return "Une caravane peut transporter au plus %s unités." % CARAVAN_CAPACITY
	return ""


func _caravan(id: String, seat: int, destination: String, cargo: Dictionary, start: int, due: int) -> Dictionary:
	return {"request_id": id, "from_seat": seat, "to_seat": 3 - seat, "origin": _capital(seat),
		"destination": destination, "cargo": cargo, "started_at": start, "due_at": due}


func _advance(seat: int) -> Dictionary:
	var reports := _advance_valley(_timestamp())
	if reports.is_empty():
		return {}
	var response := {}
	for player in [1, 2]:
		var report: Dictionary = reports.get(player, _empty_report())
		var finished: Array = report["finished"]
		if player == seat:
			var pending: Array = _pending_finished.get(player, [])
			pending.append_array(finished)
			report["finished"] = pending
			_pending_finished.erase(player)
			response = report
		elif not finished.is_empty() and player in _seats.values():
			# Deliver completions to their owner even when the ally advances the map first.
			var pending: Array = _pending_finished.get(player, [])
			pending.append_array(finished)
			_pending_finished[player] = pending.slice(maxi(0, pending.size() - World.MAX_LOG))
	return response


func _advance_valley(now: int, starting := false) -> Dictionary:
	var due := _caravans.filter(func(caravan: Dictionary) -> bool: return caravan["due_at"] <= now)
	if due.is_empty() and not starting and not WarMap.has_activity(territory_map) and Bots.next_tick(territory_map) > now:
		var ordinary := _advance_cities(now)
		if now - _last_saved >= 15 or not ordinary[1]["finished"].is_empty() or not ordinary[2]["finished"].is_empty():
			_save_state(now)
		return ordinary

	# Les arrivées et les campagnes partagent la sauvegarde des deux cités.
	var previous := {1: _worlds[1].snapshot(), 2: _worlds[2].snapshot()}
	var previous_map := territory_map.duplicate(true)
	var pending := _caravans.duplicate()
	var reports := {1: _empty_report(), 2: _empty_report()}
	var at := 0
	due.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["due_at"] < b["due_at"])
	for caravan: Dictionary in due:
		var arrival: int = caravan["due_at"]
		if at != arrival:
			_merge_reports(reports, _advance_cities(arrival))
			at = arrival
		_deliver_caravan(caravan, reports)
		_caravans.erase(caravan)
	if at < now:
		_merge_reports(reports, _advance_cities(now))
	var completed: bool = not reports[1]["finished"].is_empty() or not reports[2]["finished"].is_empty()
	if (starting or not due.is_empty() or completed or now - _last_saved >= 15) and not _save_state(now):
		_caravans = pending
		_restore_checkpoint(previous, previous_map)
		return {}
	for player in [1, 2]:
		var world: World = _worlds[player]
		for resource in world.resources:
			reports[player]["gains"][resource] = maxi(0, floori(world.resources[resource] + 0.000001) \
				- floori(previous[player]["resources"][resource] + 0.000001))
	return reports


func _advance_cities(at: int) -> Dictionary:
	var reports := Actions.advance_map(_war_worlds(), at, territory_map)
	return {1: reports["1"], 2: reports["2"]}


func _war_worlds() -> Dictionary:
	return {"1": _worlds[1], "2": _worlds[2]}


func _restore_checkpoint(worlds: Dictionary, atlas: Dictionary) -> void:
	if not atlas.is_empty():
		territory_map = atlas
	for player: int in worlds:
		_worlds[player].restore(worlds[player])
	for player in [1, 2]:
		_worlds[player].bind_deposit_map(territory_map, str(player))


static func _empty_report() -> Dictionary:
	return {"seconds": 0, "gains": {}, "finished": [], "rivals": []}


static func _merge_reports(reports: Dictionary, next: Dictionary) -> void:
	for player in [1, 2]:
		reports[player]["seconds"] += next[player]["seconds"]
		reports[player]["finished"].append_array(next[player]["finished"])
		reports[player]["rivals"].append_array(next[player]["rivals"])


func _deliver_caravan(caravan: Dictionary, reports: Dictionary) -> void:
	var from: int = caravan["from_seat"]
	var to: int = caravan["to_seat"]
	var destination: String = caravan["destination"]
	var city: Dictionary = territory_map["cities"][destination]
	var recipient: World = _worlds[to]
	var cargo: Dictionary = caravan["cargo"]
	if destination == _capital(to):
		for resource in cargo:
			recipient.resources[resource] += cargo[resource]
		city["food"] = recipient.resources["vivres"]
	else:
		city["food"] += cargo["vivres"]
	var goods := PackedStringArray()
	for resource in cargo:
		goods.append("%s × %s" % [cargo[resource], recipient.resource_name(resource)])
	var departure: String = territory_map["cities"][caravan["origin"]]["name"]
	var title := "Caravane arrivée · %s" % city["name"]
	var detail := "Livraison depuis %s · %s." % [departure, ", ".join(goods)]
	for player in [from, to]:
		reports[player]["finished"].append(_worlds[player].record("commerce", title, detail, caravan["due_at"]))


func _send_snapshot(sender: int, report: Dictionary, result: Dictionary) -> void:
	var seat: int = _seats[sender]
	var other := 3 - seat
	var world: World = _worlds[seat]
	var neighbor_world: World = _worlds[other]
	var summary := {"seat": other, "level": neighbor_world.building_level("academie"), "online": other in _seats.values()}
	var data := world.snapshot()
	data["caravans"] = _caravans.filter(func(caravan: Dictionary) -> bool:
		return seat in [caravan["from_seat"], caravan["to_seat"]])
	data["wars"] = WarMap.seat_view(territory_map, str(seat))
	var map_view := territory_map.duplicate()
	map_view.erase("wars")
	map_view.erase("next_war_id")
	_deliver.rpc_id(sender, data, summary, map_view, _empty_report() if report.is_empty() else report, result)


@rpc("authority", "call_remote", "reliable")
func _deliver(data: Dictionary, other: Dictionary, atlas: Dictionary, report: Dictionary, result: Dictionary) -> void:
	if state not in ["connecting", "connected"]:
		return
	snapshot = data
	neighbor = other
	territory_map = atlas
	if not result.is_empty():
		busy = false
	state = "connected"
	var response := {"order": result, "report": report}
	updated.emit(response)


func _timestamp() -> int:
	return int(Time.get_unix_time_from_system())
