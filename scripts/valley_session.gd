extends Node
## Two-seat valley transport. All orders are resolved against the host's saves and clock.

signal status_changed
signal updated(result: Dictionary)

const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Frontier = preload("res://scripts/frontier.gd")
const Territory = preload("res://scripts/territory.gd")
const PORT := 24422
const PROTOCOL := 3
const HANDSHAKE_MS := 7500
const SAVE_FILE := "carte-vallee.json"
const SAVE_VERSION := 1

var state := "idle"
var message := ""
var snapshot: Dictionary = {}
var neighbor: Dictionary = {}
var frontier: Dictionary = {}
var territory_map: Dictionary = {}
var busy := false
var _network: SceneMultiplayer
var _peer: ENetMultiplayerPeer
var _hosting := false
var _codes := PackedStringArray()
var _seats := {}
var _waiting := {}
var _worlds := {}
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
	for seat in [1, 2]:
		var world: World = _worlds[seat]
		Strategy.ensure(world)
		Actions.advance(world, now, territory_map, str(seat))
	if DirAccess.make_dir_recursive_absolute(folder) != OK or not _save_state(now):
		peer.close()
		return ERR_CANT_CREATE
	_codes = codes
	_hosting = true
	_peer = peer
	_network.multiplayer_peer = peer
	return OK


func _load_state(folder: String, now: int) -> bool:
	_worlds.clear()
	if not FileAccess.file_exists(_save_path):
		for seat in [1, 2]:
			var store := Store.new(folder.path_join("cite-%s" % seat))
			var world: World = store.load_world(now)
			if store.read_only:
				return false
			world.strategy_data.erase(Territory.KEY)
			_worlds[seat] = world
		frontier = Frontier.load_state(folder.path_join("territoires.json"), now)
		territory_map = Territory.new_map(now, true)
		return not frontier.is_empty()

	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(_save_path))
	if not data is Dictionary or data.get("version") != SAVE_VERSION or not data.get("worlds") is Dictionary:
		return false
	if not Territory.valid_map(data.get("map"), ["1", "2"]) or not Frontier.valid_state(data.get("frontier")):
		return false
	for seat in [1, 2]:
		var saved: Variant = data["worlds"].get(str(seat))
		var world := World.new(now)
		if not saved is Dictionary or not world.restore(saved):
			return false
		world.strategy_data.erase(Territory.KEY)
		_worlds[seat] = world
	territory_map = data["map"]
	frontier = data["frontier"]
	return true


func _save_state(now: int) -> bool:
	var worlds := {}
	for seat in [1, 2]:
		worlds[str(seat)] = _worlds[seat].snapshot()
	# Stage the whole valley together so a debit and its chantier survive as one update.
	var staged := _save_path + ".next"
	var file := FileAccess.open(staged, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"version": SAVE_VERSION, "map": territory_map,
		"worlds": worlds, "frontier": frontier}, "", false, true))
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
	frontier.clear()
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
	var previous := world.snapshot()
	var previous_map := territory_map.duplicate(true) if command == "territoire" else {}
	var previous_frontier := frontier.duplicate(true) if command == "claim" else {}
	var result: Dictionary
	if command == "territoire":
		result = Territory.perform_on_map(world, territory_map, str(seat), parameters)
	elif command in ["claim", "harvest"]:
		if parameters.size() != 1 or not parameters[0] is String:
			result = {"ok": false, "message": "Paramètre territorial invalide."}
		else:
			result = Frontier.perform(frontier, world, str(seat), command, parameters[0])
	else:
		result = Actions.perform(world, command, parameters)
	if result.get("ok", false) and not _save_state(world.now):
		world.restore(previous)
		if command == "territoire":
			territory_map = previous_map
		elif command == "claim":
			frontier = previous_frontier
		result = {"ok": false, "message": "Le serveur n’a pas pu enregistrer cet ordre."}
	_send_snapshot(sender, report, result)


func _advance(seat: int) -> Dictionary:
	var now := _timestamp()
	var response := {}
	var should_save := now - _last_saved >= 15
	for player in [1, 2]:
		var report := Actions.advance(_worlds[player], now, territory_map, str(player))
		var finished: Array = report["finished"]
		should_save = should_save or not finished.is_empty()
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
	if should_save:
		_save_state(now)
	return response


func _send_snapshot(sender: int, report: Dictionary, result: Dictionary) -> void:
	var seat: int = _seats[sender]
	var other := 3 - seat
	var world: World = _worlds[seat]
	var neighbor_world: World = _worlds[other]
	var summary := {"seat": other, "level": neighbor_world.building_level("academie"), "online": other in _seats.values()}
	_deliver.rpc_id(sender, world.snapshot(), summary, frontier, territory_map, report, result)


@rpc("authority", "call_remote", "reliable")
func _deliver(data: Dictionary, other: Dictionary, outposts: Dictionary, atlas: Dictionary, report: Dictionary, result: Dictionary) -> void:
	if state not in ["connecting", "connected"]:
		return
	snapshot = data
	neighbor = other
	frontier = outposts
	territory_map = atlas
	if not result.is_empty():
		busy = false
	state = "connected"
	var response := {"order": result, "report": report}
	updated.emit(response)


func _timestamp() -> int:
	return int(Time.get_unix_time_from_system())
