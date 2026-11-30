extends Node
## Two-seat valley transport. All orders are resolved against the host's saves and clock.

signal status_changed
signal updated(result: Dictionary)

const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Frontier = preload("res://scripts/frontier.gd")
const PORT := 24422
const PROTOCOL := 2
const HANDSHAKE_MS := 7500

var state := "idle"
var message := ""
var snapshot: Dictionary = {}
var neighbor: Dictionary = {}
var frontier: Dictionary = {}
var busy := false
var _network: SceneMultiplayer
var _peer: ENetMultiplayerPeer
var _hosting := false
var _codes := PackedStringArray()
var _seats := {}
var _waiting := {}
var _worlds := {}
var _stores := {}
var _last_saved := {}
var _frontier_path := ""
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
	for seat in [1, 2]:
		var store := Store.new(folder.path_join("cite-%s" % seat))
		var world: World = store.load_world(now)
		Strategy.ensure(world)
		Actions.advance(world, now)
		if not store.save(world):
			peer.close()
			return ERR_CANT_CREATE
		_worlds[seat] = world
		_stores[seat] = store
		_last_saved[seat] = world.now
	_frontier_path = folder.path_join("territoires.json")
	frontier = Frontier.load_state(_frontier_path, now)
	if frontier.is_empty() or not Frontier.save_state(_frontier_path, frontier):
		peer.close()
		return ERR_CANT_CREATE
	_codes = codes
	_hosting = true
	_peer = peer
	_network.multiplayer_peer = peer
	return OK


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
	var previous := world.snapshot().duplicate(true)
	var result: Dictionary
	if command in ["claim", "harvest"]:
		if parameters.size() != 1 or not parameters[0] is String:
			result = {"ok": false}
		elif command == "claim":
			var next := frontier.duplicate(true)
			result = Frontier.perform(next, world, str(seat), command, parameters[0])
			if result.get("ok", false):
				if Frontier.save_state(_frontier_path, next):
					frontier = next
				else:
					result = {"ok": false, "message": "Le serveur n’a pas pu enregistrer ce territoire."}
		else:
			result = Frontier.perform(frontier, world, str(seat), command, parameters[0])
	else:
		result = Actions.perform(world, command, parameters)
	if result.get("ok", false) and command != "claim":
		if _stores[seat].save(world):
			_last_saved[seat] = world.now
		else:
			world.restore(previous)
			result = {"ok": false, "message": "Le serveur n’a pas pu enregistrer cet ordre."}
	_send_snapshot(sender, report, result)


func _advance(seat: int) -> Dictionary:
	var world: World = _worlds[seat]
	var report := Actions.advance(world, _timestamp())
	if not report["finished"].is_empty() or world.now - int(_last_saved[seat]) >= 15:
		if _stores[seat].save(world):
			_last_saved[seat] = world.now
	return report


func _send_snapshot(sender: int, report: Dictionary, result: Dictionary) -> void:
	var seat: int = _seats[sender]
	var other := 3 - seat
	var world: World = _worlds[seat]
	var neighbor_world: World = _worlds[other]
	var summary := {"seat": other, "level": neighbor_world.building_level("academie"), "online": other in _seats.values()}
	_deliver.rpc_id(sender, world.snapshot(), summary, frontier, report, result)


@rpc("authority", "call_remote", "reliable")
func _deliver(data: Dictionary, other: Dictionary, atlas: Dictionary, report: Dictionary, result: Dictionary) -> void:
	if state not in ["connecting", "connected"]:
		return
	snapshot = data
	neighbor = other
	frontier = atlas
	if not result.is_empty():
		busy = false
	state = "connected"
	var response := {"order": result, "report": report}
	updated.emit(response)


func _timestamp() -> int:
	return int(Time.get_unix_time_from_system())
