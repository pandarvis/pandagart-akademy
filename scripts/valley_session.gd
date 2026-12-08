extends Node
## Two-seat valley transport. All orders are resolved against the host's saves and clock.

signal status_changed
signal updated(result: Dictionary)

const World = preload("res://scripts/world.gd")
const GameClock = preload("res://scripts/game_clock.gd")
const Store = preload("res://scripts/world_store.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Territory = preload("res://scripts/territory.gd")
const Map = preload("res://scripts/territory_map.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const WarMap = preload("res://scripts/war_map.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const TerritoryMigration = preload("res://scripts/territory_migration.gd")
const Format = preload("res://scripts/ui_format.gd")
const Activity = preload("res://scripts/valley_activity.gd")
const Project = preload("res://scripts/valley_project.gd")
const FeedbackTransfer = preload("res://scripts/feedback_transfer.gd")
const AppVersion = preload("res://scripts/app_version.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const Commerce = preload("res://scripts/commerce.gd")
const PopulationMigration = preload("res://scripts/population_migration.gd")
const FirstSteps = preload("res://scripts/first_steps.gd")
const ArmyMigration = preload("res://scripts/army_migration.gd")
const PopulationUnits = preload("res://scripts/population_units.gd")
const PORT := 24422
## 10 : la vallée v3 (géographie inconnue des versions précédentes).
## 11 : routes commerciales permanentes (retrait du marché d’achat et de vente).
## 12 : habitants, postes et vivres comptés en personnes et en repas.
## 13 : troupes comptées en soldats, recrutement par lots et démobilisation (armées de masse).
## 14 : garnison des cités du jeu gardée dans la carte, selon la courbe par rang (« garrison »).
## 15 : solde des soldats et ordres d’influence achetée sur les cases.
## 16 : état de guerre entre nations (camps, préavis de 12 h, paix séparée, tribut ; carte « diplomacy »).
## 17 : postes, troupes stationnées et batailles de blocus sur la carte commune.
## 18 : ordres de subside validés par la vallée et liens vers la diplomatie.
## 19 : attrition des armées et échéances affichées par les clients.
## 20 : deux chantiers par cité et ordres du tutoriel à durée courte.
const PROTOCOL := 22 # La carte partagée reçoit l’humeur publique des cités et la Chronique reçoit leurs messages.
const HANDSHAKE_MS := 7500
const SAVE_FILE := "carte-vallee.json"
const PREVIOUS_SAVE := SAVE_FILE + ".previous"
const SAVE_VERSION := 7
const RESET_RETURNS_KEY := "seat_reset_returns"
## Dernière version de sauvegarde où les habitants n’étaient pas encore comptés en personnes.
const POPULATION_SAVE_VERSION := 6
const CONNECTION_FILE := "connexion-vallee.cfg"
const OFFLINE_ORDER := "Vallée hors ligne, nouvel essai en cours."
const INVALID_SEAT := "Le serveur refuse ce siège. Relancez le déploiement sur le Mac mini pour relier cet iPhone à sa cité."
const REFRESH_MS := 1000
const CODE_LIMIT := 128
const DEVICE_ID_LENGTH := 32
const CARAVAN_CAPACITY := 100
const CARAVAN_MEAL_CAPACITY := CARAVAN_CAPACITY * PopulationUnits.COHORT
const CARAVAN_BASE_SECONDS := 68
const CARAVAN_SECONDS_PER_HEX := 9
const SAVE_ERROR := "Le serveur n’a pas pu enregistrer cet ordre."
const ADVANCE_SAVE_ERROR := "La sauvegarde de la vallée est temporairement indisponible."

var state := "idle"
var message := ""
var snapshot: Dictionary = {}
var neighbor: Dictionary = {}
var territory_map: Dictionary = {}
var busy := false
var last_received_time := ""
var connection_path := ""
var feedback: FeedbackTransfer
## Hors de portée, l’écran d’attente retente seul : au plus 10 s entre deux essais, la partie reprend
## dès que le serveur répond.
var retry_delays_ms := PackedInt32Array([1000, 2000, 5000, 10000])
## Noms des deux capitales à la création d’une vallée neuve (configuration locale du Mac mini) ;
## vide : Pandagart et Lunargent. Les joueurs peuvent toujours renommer leur capitale en jeu.
var capital_names := PackedStringArray()
var response_timeout_ms := HANDSHAKE_MS
var _network: SceneMultiplayer
var _peer: ENetMultiplayerPeer
var _hosting := false
var _codes := PackedStringArray()
var _seats := {}
var _devices := {}
var _waiting := {}
var _peer_versions := {}
var _worlds := {}
var _caravans: Array = []
var _order_requests := {"1": {}, "2": {}}
var _next_map_check := 0
var _pending_finished := {}
var _last_saved := 0
var _host_clock := GameClock.new(GameClock.configured_factor())
var _host_clock_started := false
var _host_wall_anchor := 0
var _clock_wall_msec := 0
var _save_path := ""
var _primary_save_hash := ""
var _recovery_notice := ""
var _profile := {}
var _profile_saved := false
var _paused := false
var _unfocused := false
var _retry_at := 0
var _retry_index := 0
var _resolve_id := IP.RESOLVER_INVALID_ID
var _deadline := 0
var _next_pull := 0
var _pull_pending := false
var _snapshot_deadline := 0
var _moving_client := false


## Le même pair passe de l’accueil à la partie. Les RPC restent relatives à ce nœud.
func move_client(parent: Node) -> void:
	_moving_client = true
	reparent(parent, false)
	_moving_client = false


func _enter_tree() -> void:
	if _moving_client:
		get_tree().set_multiplayer(_network, get_path())


func _ready() -> void:
	_network = SceneMultiplayer.new()
	_network.server_relay = false
	get_tree().set_multiplayer(_network, get_path())
	_network.connected_to_server.connect(_send_login)
	_network.connection_failed.connect(_lost_connection)
	_network.server_disconnected.connect(_lost_connection)
	_network.peer_connected.connect(_peer_arrived)
	_network.peer_disconnected.connect(_peer_left)
	_network.peer_packet.connect(_receive_version)
	# Garder les nouvelles RPC hors du nœud de connexion, dont la signature doit rester compatible.
	feedback = FeedbackTransfer.new()
	feedback.name = "Retours"
	add_child(feedback)


func _exit_tree() -> void:
	if not _moving_client:
		_close_peer()
	get_tree().set_multiplayer(null, get_path())


func serve(address: String, port: int, folder: String, codes: PackedStringArray, bot_seed: Variant = null) -> Error:
	if codes.size() != 2 or codes[0] == codes[1]:
		return ERR_INVALID_PARAMETER
	for code in codes:
		if code.length() < 6 or code.length() > CODE_LIMIT:
			return ERR_INVALID_PARAMETER
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip(address)
	var result := peer.create_server(port, 4)
	if result != OK:
		return result
	var now := _timestamp()
	_save_path = folder.path_join(SAVE_FILE)
	if not _load_state(folder, now, bot_seed):
		peer.close()
		return ERR_FILE_CORRUPT
	now = _start_host_clock(now)
	Map.use_map(territory_map)
	Bots.ensure(territory_map)
	WarMap.migrate(territory_map)
	WarMap.Attrition.migrate(territory_map, now)
	if territory_map.has("wars"):
		territory_map["war_effects"] = WarMap.production_effects(territory_map)
	for seat in [1, 2]:
		var world: World = _worlds[seat]
		world.strategy_data.erase(Territory.KEY)
		TerritoryMigration.clear_legacy(world)
		world.bind_deposit_map(territory_map, str(seat))
		Strategy.ensure(world)
	_settle_reset_returns()
	Project.settle_seat_reset(territory_map, _worlds[1])
	if DirAccess.make_dir_recursive_absolute(folder) != OK or _advance_valley(now, true).is_empty():
		_host_clock_started = false
		peer.close()
		return ERR_CANT_CREATE
	if not _recovery_notice.is_empty():
		push_warning(_recovery_notice)
	_codes = codes
	_hosting = true
	feedback.server_folder = folder.path_join("retours")
	_peer = peer
	_network.multiplayer_peer = peer
	return OK


func _load_state(folder: String, now: int, bot_seed: Variant = null) -> bool:
	_primary_save_hash = ""
	_recovery_notice = ""
	var staged := _save_path + ".next"
	var previous := folder.path_join(PREVIOUS_SAVE)
	var has_save := false
	for path: String in [_save_path, staged, previous]:
		var is_file := FileAccess.file_exists(path)
		if not is_file and not DirAccess.dir_exists_absolute(path):
			continue
		has_save = true
		var contents := FileAccess.get_file_as_string(path) if is_file else ""
		var parser := JSON.new()
		if parser.parse(contents) != OK or not _restore_save(parser.data, folder, now):
			push_warning("Vallée · sauvegarde illisible ou invalide : %s." % path.get_file())
			continue
		if path != _save_path:
			_recovery_notice = "Sauvegarde de la vallée reprise depuis %s." % path.get_file()
		# Protect the recovered staging file before the startup save reuses its name.
		if path == staged and DirAccess.rename_absolute(path, _save_path) != OK:
			push_warning("Vallée · impossible de rétablir %s." % path.get_file())
			return false
		if path != previous:
			_primary_save_hash = contents.sha256_text()
		return true
	if has_save:
		return false

	_reset_saved_state()
	var fresh := true
	for seat in [1, 2]:
		var store := Store.new(folder.path_join("cite-%s" % seat))
		var world: World = store.load_world(now, false)
		if store.read_only:
			return false
		_worlds[seat] = world
		fresh = fresh and store.new_city
	var registry: Variant = TerritoryMigration.load_registry(folder)
	# Une nouvelle vallée reçoit la géographie courante. Des cités déjà jouées ou des
	# avant-postes de l’ancien registre gardent la géographie historique.
	var claims: Variant = registry.get("claims", {}) if registry is Dictionary else null
	var geography := Map.new_games if fresh and claims is Dictionary and claims.is_empty() else Map.HISTORIC
	territory_map = Territory.new_map(now, true, geography, bot_seed)
	_name_capitals()
	return _migrate_outposts(registry, now)


func _name_capitals() -> void:
	for seat in [1, 2]:
		var requested := capital_names[seat - 1].strip_edges() if capital_names.size() >= seat else ""
		if requested.is_empty():
			continue
		var result := Territory.name_capital(territory_map, str(seat), requested)
		if result["ok"]:
			print("Vallée · capitale de la Cité %d : %s" % [seat, territory_map["cities"][_capital(seat)]["name"]])
		else:
			push_warning("Vallée · nom de la capitale %d ignoré (%s) : %s" % [seat, requested, result["message"]])


func _reset_saved_state() -> void:
	_worlds.clear()
	_caravans.clear()
	territory_map = {}
	_order_requests = {"1": {}, "2": {}}
	_clock_wall_msec = 0


func _restore_save(data: Variant, folder: String, now: int) -> bool:
	_reset_saved_state()
	if not data is Dictionary or not data.get("worlds") is Dictionary:
		return false
	var saved_version: Variant = data.get("version")
	if not World.valid_number(saved_version) or floorf(saved_version) != saved_version:
		return false
	var version := int(saved_version)
	if version not in [1, 2, 3, 4, 5, POPULATION_SAVE_VERSION, SAVE_VERSION]:
		return false
	if version < SAVE_VERSION:
		data = data.duplicate(true)
	if version < POPULATION_SAVE_VERSION:
		PopulationMigration.atlas(data.get("map"))
	if version < SAVE_VERSION:
		ArmyMigration.atlas(data.get("map"))
	if not Territory.valid_map(data.get("map"), ["1", "2"]) or not _valid_reset_returns(data["map"]):
		return false
	for seat in [1, 2]:
		var saved: Variant = data["worlds"].get(str(seat))
		var world := World.new(now)
		if not saved is Dictionary:
			return false
		if version < POPULATION_SAVE_VERSION:
			PopulationMigration.world(saved)
		if version < SAVE_VERSION:
			ArmyMigration.world(saved)
		if not world.restore(saved):
			return false
		_worlds[seat] = world
	var wall_at: Variant = data.get("clock_wall_msec", 0)
	if not World.valid_number(wall_at) or wall_at < 0 or wall_at > 9_007_199_254_740_991 \
			or floorf(wall_at) != wall_at:
		return false
	_clock_wall_msec = int(wall_at)
	territory_map = data["map"]
	if version >= 3:
		var exchange: Variant = data.get("exchange")
		if not exchange is Dictionary:
			return false
		var requests: Variant = data.get("requests") if version >= 5 else exchange.get("requests")
		if version < POPULATION_SAVE_VERSION:
			PopulationMigration.exchange(exchange.get("caravans"), requests)
		return _load_requests(requests) and _load_caravans(exchange.get("caravans"))
	if version == 2:
		return true
	var key := TerritoryMigration.REGISTRY_KEY
	return _migrate_outposts(data[key] if data.has(key) else TerritoryMigration.load_registry(folder), now)


func _migrate_outposts(registry: Variant, now: int) -> bool:
	return TerritoryMigration.migrate_valley(territory_map, registry, {"1": _worlds[1], "2": _worlds[2]}, now)


static func _valid_reset_returns(atlas: Dictionary) -> bool:
	var returns: Variant = atlas.get(RESET_RETURNS_KEY, {})
	if not returns is Dictionary:
		return false
	for seat: Variant in returns:
		var pending: Variant = returns[seat]
		if not atlas["seats"].has(seat) or not pending is Dictionary or not pending.get("wars") is Array \
				or not WarMap._whole(pending.get("credits"), 0):
			return false
		for id: Variant in pending["wars"]:
			if not id is String or atlas.get("wars", {}).has(id):
				return false
		for group: String in ["survivors", "wounded"]:
			if not pending.get(group) is Dictionary:
				return false
			for unit: Variant in pending[group]:
				if not unit is String or not WarMap._whole(pending[group][unit], 0):
					return false
	return true


## Au redémarrage, restituer les forces de l’autre cité sans réécrire son monde hors ligne.
func _settle_reset_returns() -> void:
	var returns: Dictionary = territory_map.get(RESET_RETURNS_KEY, {})
	for seat: String in returns:
		var world: World = _worlds[int(seat)]
		var pending: Dictionary = returns[seat]
		Strategy.return_troops(world, pending)
		var heroes: Dictionary = world.strategy_data.get("war_heroes", {})
		for hero: String in heroes.keys():
			var id: String = heroes[hero]
			if id in pending["wars"]:
				Strategy.release_war_hero(world, hero, id)
		for _credit: int in mini(int(pending["credits"]), World.EXPEDITION_CREDIT_LIMIT):
			world.refund_expedition_reward()
	territory_map.erase(RESET_RETURNS_KEY)


func _load_requests(requests: Variant) -> bool:
	if not requests is Dictionary:
		return false
	for seat in ["1", "2"]:
		if not requests.get(seat) is Dictionary:
			return false
		for id in requests[seat]:
			var receipt: Variant = requests[seat][id]
			if not _valid_request_id(id) or not receipt is Dictionary or receipt.get("request_id") != id \
					or not receipt.get("ok") is bool or not receipt.get("message", "") is String:
				return false
			for key in ["due_at", "arrival_at", "expires_at", "total"]:
				if not receipt.has(key):
					continue
				var value: Variant = receipt[key]
				if not World.valid_number(value) or int(value) != value:
					return false
				receipt[key] = int(value)
			if receipt.has("evacuation"):
				var evacuation: Variant = receipt["evacuation"]
				if not evacuation is Dictionary or not evacuation.get("residents_saved") is Dictionary:
					return false
				var residents: Dictionary = evacuation["residents_saved"]
				for city in residents:
					var count: Variant = residents[city]
					if not World.valid_number(count) or int(count) != count:
						return false
					residents[city] = int(count)
	_order_requests = requests
	return true


func _load_caravans(caravans: Variant) -> bool:
	if not caravans is Array:
		return false
	var active := {"1": {}, "2": {}}
	for caravan in caravans:
		if not caravan is Dictionary or not _valid_request_id(caravan.get("request_id")) \
				or not World.valid_number(caravan.get("from_seat")) or caravan["from_seat"] not in [1.0, 2.0]:
			return false
		var seat := int(caravan["from_seat"])
		var other := 3 - seat
		var id: String = caravan["request_id"]
		var receipt: Dictionary = _order_requests[str(seat)].get(id, {})
		var destination: Variant = caravan.get("destination")
		var started_at: Variant = caravan.get("started_at")
		var due_at: Variant = caravan.get("due_at")
		if active[str(seat)].has(id) or not receipt.get("ok", false) \
				or not World.valid_number(started_at) or started_at <= 0 or int(started_at) != started_at \
				or not World.valid_number(due_at) or due_at <= started_at or int(due_at) != due_at \
				or int(due_at) != receipt.get("due_at") \
				or not _allied_destination(destination, other):
			return false
		var cargo: Variant = caravan.get("cargo")
		var returning: Variant = caravan.get("returning", false)
		if not returning is bool or not _cargo_error(_worlds[seat], cargo, destination != _capital(other), true, returning).is_empty():
			return false
		for resource in cargo:
			cargo[resource] = float(cargo[resource]) if returning else int(cargo[resource])
		var route := _caravan(id, seat, destination, cargo, int(started_at), int(due_at))
		if returning:
			route["returning"] = true
			var return_at: Variant = caravan.get("blockade_return_at", 0)
			if not World.valid_number(return_at) or return_at < 0 or int(return_at) != return_at:
				return false
			if return_at > 0:
				route["blockade_return_at"] = int(return_at)
		_caravans.append(route)
		active[str(seat)][id] = true
	return true


func _save_state(now: int) -> bool:
	var worlds := {}
	for seat in [1, 2]:
		worlds[str(seat)] = _worlds[seat].snapshot()
	# Stage the two cities, the map, the caravans and the order receipts together.
	var data := {"version": SAVE_VERSION, "map": territory_map, "worlds": worlds,
		"exchange": {"caravans": _caravans}, "requests": _order_requests}
	if _host_clock.speed > 1 or _clock_wall_msec > 0:
		data["clock_wall_msec"] = _host_wall_anchor + _host_clock.elapsed_msec_at(now)
	var contents := JSON.stringify(data, "", false, true)
	var next_hash := contents.sha256_text()
	var staged := _save_path + ".next"
	if not _write_save(staged, contents):
		return false
	if not _preserve_primary(next_hash) or DirAccess.rename_absolute(staged, _save_path) != OK:
		DirAccess.remove_absolute(staged)
		return false
	_primary_save_hash = next_hash
	_last_saved = now
	return true


func _preserve_primary(next_hash: String) -> bool:
	if _primary_save_hash.is_empty() or _primary_save_hash == next_hash or not FileAccess.file_exists(_save_path):
		return true
	var contents := FileAccess.get_file_as_string(_save_path)
	# Only rotate a generation this server has validated or successfully written.
	if contents.sha256_text() != _primary_save_hash:
		return true
	var previous := _save_path.get_base_dir().path_join(PREVIOUS_SAVE)
	var staged := previous + ".next"
	if _write_save(staged, contents) and DirAccess.rename_absolute(staged, previous) == OK:
		return true
	if FileAccess.file_exists(staged):
		DirAccess.remove_absolute(staged)
	return false


static func _write_save(path: String, contents: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var written := file.store_string(contents)
	file.flush()
	written = written and file.get_error() == OK
	file.close()
	if not written:
		DirAccess.remove_absolute(path)
	return written


func join(address: String, port: int, seat: int, code: String) -> void:
	var device := String(_profile.get("device", ""))
	if device.is_empty():
		device = Crypto.new().generate_random_bytes(16).hex_encode()
	_close_peer()
	_clear_snapshot()
	_profile = {"address": address, "port": port, "seat": seat, "code": code, "device": device}
	_profile_saved = false
	_retry_index = 0
	_connect()


func retry_connection() -> void:
	if _profile.is_empty():
		return
	_close_peer()
	_retry_index = 0
	_connect()


func restore_connection() -> void:
	if connection_path.is_empty() or not _profile.is_empty():
		return
	var config := ConfigFile.new()
	if config.load(connection_path) != OK:
		return
	var profile := {}
	for field in ["address", "port", "seat", "code", "device"]:
		profile[field] = config.get_value("vallee", field, null) if config.has_section_key("vallee", field) else null
	if not profile["address"] is String or profile["address"].strip_edges().is_empty() \
			or not profile["port"] is int or profile["port"] < 1 or profile["port"] > 65535 \
			or not profile["seat"] is int or profile["seat"] not in [1, 2] \
			or not profile["code"] is String or profile["code"].length() < 6 or profile["code"].length() > CODE_LIMIT \
			or not _valid_device_id(profile["device"]):
		return
	_profile = profile
	_profile_saved = true
	_connect()


func requested_seat() -> int:
	return _profile.get("seat", 0)


## Nom de la capitale attendue (reçu lors d’une visite précédente), vide sinon.
func city_name() -> String:
	return String(_profile.get("city_name", ""))


func _remember_connection() -> void:
	if _profile_saved or connection_path.is_empty() or _profile.is_empty():
		return
	var config := ConfigFile.new()
	for field: String in _profile:
		config.set_value("vallee", field, _profile[field])
	var staged := connection_path + ".next"
	_profile_saved = config.save(staged) == OK and DirAccess.rename_absolute(staged, connection_path) == OK
	if not _profile_saved:
		if FileAccess.file_exists(staged):
			DirAccess.remove_absolute(staged)


func _connect() -> void:
	if _paused or _unfocused:
		_set_status("paused")
		return
	_deadline = Time.get_ticks_msec() + response_timeout_ms
	var address: String = _profile["address"]
	if address.is_valid_ip_address():
		if not _open_peer(address):
			return
	else:
		_resolve_id = IP.resolve_hostname_queue_item(address)
		if _resolve_id == IP.RESOLVER_INVALID_ID:
			_schedule_retry()
			return
	_set_status("connecting")


func _open_peer(address: String) -> bool:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(address, _profile["port"]) != OK:
		_schedule_retry()
		return false
	_peer = peer
	_network.multiplayer_peer = peer
	return true


func _poll_resolver() -> void:
	var status := IP.get_resolve_item_status(_resolve_id)
	if status == IP.RESOLVER_STATUS_WAITING:
		return
	var address := IP.get_resolve_item_address(_resolve_id) if status == IP.RESOLVER_STATUS_DONE else ""
	_clear_resolver()
	if address.is_valid_ip_address():
		_open_peer(address)
	else:
		_schedule_retry()


func _clear_resolver() -> void:
	if _resolve_id != IP.RESOLVER_INVALID_ID:
		IP.erase_resolve_item(_resolve_id)
		_resolve_id = IP.RESOLVER_INVALID_ID


func leave() -> void:
	_close_peer()
	_profile.clear()
	_profile_saved = false
	_clear_snapshot()
	state = "idle"
	message = ""
	if not connection_path.is_empty():
		for path in [connection_path, connection_path + ".next"]:
			if FileAccess.file_exists(path) and DirAccess.remove_absolute(path) != OK:
				message = "Impossible d’effacer les réglages de connexion de cet appareil."


func _clear_snapshot() -> void:
	snapshot.clear()
	neighbor.clear()
	territory_map.clear()
	last_received_time = ""


func _close_peer() -> void:
	_clear_resolver()
	if is_instance_valid(feedback):
		feedback.disconnected()
	if _peer != null:
		_network.multiplayer_peer = null
		_peer.close()
		_peer = null
	busy = false
	_pull_pending = false


func _set_status(next: String, note := "") -> void:
	state = next
	message = note
	status_changed.emit()


func _schedule_retry() -> void:
	_close_peer()
	_retry_at = Time.get_ticks_msec() + retry_delays_ms[_retry_index]
	_retry_index = mini(_retry_index + 1, retry_delays_ms.size() - 1)
	_set_status("retrying", OFFLINE_ORDER)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_paused = true
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_unfocused = true
		NOTIFICATION_APPLICATION_RESUMED:
			_paused = false
			_unfocused = false
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_unfocused = false
		_:
			return
	if _hosting:
		return
	if _paused or _unfocused:
		if state in ["connecting", "connected", "retrying"] and not _profile.is_empty():
			_close_peer()
			_set_status("paused")
	elif state == "paused":
		_retry_index = 0
		_connect()


func refresh() -> void:
	if state != "connected" or _peer == null or _pull_pending:
		return
	if rpc_id(1, "_pull") != OK:
		_lost_connection()
		return
	_pull_pending = true


func send_order(command: String, parameters: Array, request_id := "", guided := false) -> bool:
	if state != "connected" or busy:
		return false
	if request_id.is_empty() and command == "caravane" and parameters.size() == 3 and _valid_request_id(parameters[2]):
		request_id = parameters[2]
	if request_id.is_empty():
		request_id = Crypto.new().generate_random_bytes(16).hex_encode()
	if not _valid_request_id(request_id):
		return false
	if rpc_id(1, "_order", command, parameters, request_id, guided) != OK:
		_lost_connection()
		return false
	busy = true
	_deadline = Time.get_ticks_msec() + response_timeout_ms
	return true


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _hosting:
		for id in _waiting.keys():
			if now >= _waiting[id]:
				_peer_left(id)
				_peer.disconnect_peer(id)
		if now >= _next_map_check:
			_next_map_check = now + 1000
			var timestamp := _timestamp()
			if WarMap.has_activity(territory_map) and timestamp > _worlds[1].now \
					or Bots.next_tick(territory_map) <= timestamp \
					or FirstSteps.needs_advance(_worlds[1], territory_map, "1", timestamp) \
					or FirstSteps.needs_advance(_worlds[2], territory_map, "2", timestamp) \
					or _caravans.any(func(caravan: Dictionary) -> bool: return caravan["due_at"] <= timestamp):
				_advance(0)
	elif state == "retrying" and now >= _retry_at:
		_connect()
	elif (state == "connecting" or busy) and now >= _deadline:
		_lost_connection()
	elif _resolve_id != IP.RESOLVER_INVALID_ID:
		_poll_resolver()
	elif state == "connected" and _peer != null:
		if now >= _snapshot_deadline:
			_lost_connection()
		elif now >= _next_pull:
			refresh()


func _peer_arrived(id: int) -> void:
	if _hosting:
		_waiting[id] = Time.get_ticks_msec() + HANDSHAKE_MS


func _peer_left(id: int) -> void:
	_waiting.erase(id)
	_peer_versions.erase(id)
	_devices.erase(id)
	if _seats.has(id):
		_pending_finished.erase(_seats[id])
		_seats.erase(id)


func _send_login() -> void:
	_login_with_version(PROTOCOL)


func _app_version() -> Dictionary:
	return AppVersion.info()


func _login_with_version(protocol: int) -> void:
	# Même canal fiable que _login : le serveur reçoit la version avant la connexion.
	# Les anciens serveurs ignorent ce paquet et reçoivent toujours la même RPC.
	var details := JSON.stringify(_app_version()).to_utf8_buffer()
	if _network.send_bytes(details, 1, MultiplayerPeer.TRANSFER_MODE_RELIABLE) != OK:
		_lost_connection()
		return
	_login.rpc_id(1, protocol, _profile["seat"], _profile["device"] + ":" + _profile["code"])


func _receive_version(id: int, packet: PackedByteArray) -> void:
	if not _hosting or not _waiting.has(id) or _peer_versions.has(id) or packet.size() > 256:
		return
	var json := JSON.new()
	if json.parse(packet.get_string_from_utf8()) == OK and AppVersion.valid_peer_version(json.data):
		_peer_versions[id] = json.data


func _lost_connection() -> void:
	if state in ["connecting", "connected"]:
		_schedule_retry()


func fail(note: String) -> void:
	_close_peer()
	_set_status("failed", note)


@rpc("any_peer", "call_remote", "reliable")
func _login(version: int, seat: int, credentials: String) -> void:
	var sender := _network.get_remote_sender_id()
	if not _hosting or not _waiting.has(sender):
		return
	var client_version: Dictionary = _peer_versions.get(sender, {})
	var client_label := "version inconnue" if client_version.is_empty() else AppVersion.format_label(client_version)
	print("Vallée · connexion (protocole %d) · %s · commit %s" %
		[version, client_label, client_version.get("commit", "inconnu")])
	if version != PROTOCOL:
		_denied.rpc_id(sender, "Le Mac mini a la version %s, cet iPhone %s. Mettez-les à jour ensemble." %
			[AppVersion.format_label(_app_version()), client_label])
		return
	if seat not in [1, 2]:
		_denied.rpc_id(sender, INVALID_SEAT)
		return
	if credentials.length() > DEVICE_ID_LENGTH + 1 + CODE_LIMIT:
		_denied.rpc_id(sender, "Le code ne correspond pas à cette cité.")
		return
	var parts := credentials.split(":", true, 1)
	if parts.size() != 2 or not _valid_device_id(parts[0]) or parts[1] != _codes[seat - 1]:
		_denied.rpc_id(sender, "Le code ne correspond pas à cette cité.")
		return
	var previous: Variant = _seats.find_key(seat)
	if previous != null:
		if _devices[previous] != parts[0]:
			_denied.rpc_id(sender, "Cette cité est déjà ouverte sur un autre appareil.")
			return
		# A Wi-Fi outage can leave the old UDP peer alive on the host.
		_peer_left(previous)
		_peer.disconnect_peer(previous)
	_waiting.erase(sender)
	_peer_versions.erase(sender)
	_seats[sender] = seat
	_devices[sender] = parts[0]
	_send_snapshot(sender, _advance(seat), {})


@rpc("authority", "call_remote", "reliable")
func _denied(note: String) -> void:
	if state == "connecting":
		fail(note)


@rpc("any_peer", "call_remote", "reliable")
func _pull() -> void:
	var sender := _network.get_remote_sender_id()
	if _hosting and _seats.has(sender):
		_send_snapshot(sender, _advance(_seats[sender]), {})


@rpc("any_peer", "call_remote", "reliable")
func _order(command: String, parameters: Array, id: String, guided: bool) -> void:
	var sender := _network.get_remote_sender_id()
	if not _hosting or not _seats.has(sender):
		return
	var seat: int = _seats[sender]
	var report := _advance(seat)
	var requests: Dictionary = _order_requests[str(seat)]
	var result: Dictionary
	if not _valid_request_id(id):
		result = {"ok": false, "message": "Identifiant d’ordre invalide."}
	elif requests.has(id):
		result = requests[id]
	elif report.is_empty():
		result = {"ok": false, "request_id": id, "message": SAVE_ERROR}
	else:
		result = _commit_order(seat, command, parameters, id, requests, guided)
	_send_snapshot(sender, report, result)


func _commit_order(seat: int, command: String, parameters: Array, id: String, requests: Dictionary, guided := false) -> Dictionary:
	var world: World = _worlds[seat]
	var previous := {seat: world.snapshot()}
	if command in ["guerre", "commerce", "subside"]:
		previous[3 - seat] = _worlds[3 - seat].snapshot()
	var has_returns := _caravans.any(func(route: Dictionary) -> bool:
		return route["from_seat"] == seat and route.get("returning", false))
	var previous_map := territory_map.duplicate(true) if has_returns or command in ["territoire", "guerre", "caravane", "commerce", "subside"] else {}
	var previous_routes := _caravans.duplicate()
	var result: Dictionary
	if command == "territoire":
		result = Territory.perform_on_map(world, territory_map, str(seat), parameters)
		if result["message"] == "Une autre cité porte déjà ce nom.":
			result["message"] = "Ce nom est déjà utilisé. Choisissez-en un autre."
	elif command == "guerre":
		result = WarMap.perform(territory_map, _war_worlds(), str(seat), parameters)
	elif command == "subside":
		result = Diplomacy.perform_subsidy(territory_map, _war_worlds(), str(seat), parameters)
	elif command == "commerce":
		# Routes commerciales : le serveur tient la carte commune et les deux cités.
		result = Commerce.perform(territory_map, _war_worlds(), str(seat), parameters)
	elif command == "caravane":
		result = _exchange_order(seat, parameters, id)
	else:
		result = Actions.perform(world, command, parameters, guided)
	result["request_id"] = id
	requests[id] = result
	if has_returns and result["ok"]:
		_settle_caravan_returns(seat)
	if _save_state(world.now):
		return result
	requests.erase(id)
	_caravans = previous_routes
	_restore_checkpoint(previous, previous_map)
	return {"ok": false, "request_id": id, "message": SAVE_ERROR}


func _exchange_order(seat: int, parameters: Array, id: String) -> Dictionary:
	if parameters.size() != 3 or parameters[2] != id:
		return {"ok": false, "message": "Identifiant ou paramètres de caravane invalides."}
	var world: World = _worlds[seat]
	var other := 3 - seat
	var destination: Variant = parameters[0]
	var cargo: Variant = parameters[1]
	if not _allied_destination(destination, other):
		return {"ok": false, "message": "La destination doit être la capitale ou un bourg de l’autre cité."}
	var error := _cargo_error(world, cargo, destination != _capital(other))
	if not error.is_empty():
		return {"ok": false, "message": error}
	if not world.spend(cargo):
		var shortages := PackedStringArray()
		for resource: String in cargo:
			var missing := ceili(float(cargo[resource]) - world.available_stock(resource) - 0.000001)
			if missing > 0:
				shortages.append("%s %s" % [missing, world.resource_name(resource).to_lower()])
		return {"ok": false, "message":
			"Il vous manque %s à la capitale. Réduisez le chargement avec −." % ", ".join(shortages)}
	var distance := Map.distance(Map.coordinates(_capital(seat)), Map.coordinates(destination))
	var due_at := world.now + CARAVAN_BASE_SECONDS + distance * CARAVAN_SECONDS_PER_HEX
	_caravans.append(_caravan(id, seat, destination, cargo, world.now, due_at))
	territory_map["cities"][_capital(seat)]["food"] = world.resources["vivres"]
	return {"ok": true, "due_at": due_at,
		"message": "Caravane en route vers %s." % territory_map["cities"][destination]["name"]}


func _capital(seat: int) -> String:
	return territory_map["seats"][str(seat)]["capital"]


func _allied_destination(destination: Variant, seat: int) -> bool:
	return destination is String and destination.length() <= 32 \
		and territory_map["cities"].get(destination, {}).get("seat") == str(seat)


static func _valid_request_id(id: Variant) -> bool:
	return id is String and id.length() <= 64 and not id.strip_edges().is_empty()


static func _valid_device_id(id: Variant) -> bool:
	return id is String and id.length() == DEVICE_ID_LENGTH and id.is_valid_hex_number(false)


## Charge exprimée en équivalents repas pour garder la limite des chargements mixtes.
static func cargo_weight(resource: String) -> int:
	return 1 if resource == "vivres" else PopulationUnits.COHORT


static func _cargo_error(world: World, cargo: Variant, to_bourg: bool, from_save := false, returning := false) -> String:
	if not cargo is Dictionary or cargo.is_empty() or cargo.size() > world.resources.size():
		return "Le chargement doit contenir au moins une ressource."
	var total := 0.0
	for resource in cargo:
		if not resource is String or not world.resources.has(resource):
			return "Le chargement contient une ressource inconnue."
		if to_bourg and resource != "vivres":
			return "Seuls les vivres peuvent être livrés à un bourg."
		var amount: Variant = cargo[resource]
		if not (amount is int or (from_save and World.valid_number(amount))) or amount <= 0:
			return "Chaque quantité doit être un entier positif."
		if not returning and int(amount) != amount:
			return "Chaque quantité doit être un entier positif."
		total += float(amount) * cargo_weight(resource)
	if total > CARAVAN_MEAL_CAPACITY + 0.000001:
		return "Une caravane peut transporter au plus %s unités, soit %s repas." % [CARAVAN_CAPACITY, Format.grouped(CARAVAN_MEAL_CAPACITY)]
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
	var due := _caravans.filter(func(caravan: Dictionary) -> bool:
		return not caravan.get("returning", false) and caravan["due_at"] <= now)
	# Keep both cities and the shared map at the checkpoint if the write fails.
	var previous := {1: _worlds[1].snapshot(), 2: _worlds[2].snapshot()}
	var previous_map := territory_map.duplicate(true)
	var pending := _caravans.duplicate()
	var reports := _advance_cities(now) if due.is_empty() else _advance_arrivals(now, due)
	_settle_caravan_returns()
	var moved := _caravans != pending
	if moved:
		for player in [1, 2]:
			var world: World = _worlds[player]
			for resource in world.resources:
				reports[player]["gains"][resource] = maxi(0, floori(world.resources[resource] + 0.000001) \
					- floori(previous[player]["resources"][resource] + 0.000001))
	var completed: bool = not reports[1]["finished"].is_empty() or not reports[2]["finished"].is_empty()
	if (starting or moved or completed or now - _last_saved >= 15) and not _save_state(now):
		_caravans = pending
		_restore_checkpoint(previous, previous_map)
		return {}
	return reports


func _advance_arrivals(now: int, due: Array) -> Dictionary:
	var reports := {1: _empty_report(), 2: _empty_report()}
	var at := 0
	due.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return [a["due_at"], a["from_seat"], a["request_id"]] < [b["due_at"], b["from_seat"], b["request_id"]])
	for caravan: Dictionary in due:
		var arrival: int = caravan["due_at"]
		if at != arrival:
			_settle_caravan_returns()
			_merge_reports(reports, _advance_cities(arrival))
			at = arrival
		if _caravans.has(caravan):
			_caravans.erase(caravan)
			_deliver_caravan(caravan, reports)
	if at < now:
		_settle_caravan_returns()
		_merge_reports(reports, _advance_cities(now))
	return reports


func _advance_cities(at: int) -> Dictionary:
	var reports := Actions.advance_map(_war_worlds(), at, territory_map, _next_caravan_blockade, _check_caravan_blockades)
	return {1: reports["1"], 2: reports["2"]}


func _next_caravan_blockade(from: int, limit: int) -> int:
	var next := limit
	for caravan: Dictionary in _caravans:
		if caravan.get("returning", false):
			var due := int(caravan.get("blockade_return_at", 0))
			if due > from:
				next = mini(next, due)
		else:
			var gate := _caravan_blockade(caravan, from, next)
			if not gate.is_empty():
				next = mini(next, int(gate["at"]))
	return next


func _caravan_blockade(caravan: Dictionary, from: int, limit: int) -> Dictionary:
	return Commerce.delivery_blockade(territory_map, str(caravan["from_seat"]), caravan["origin"],
		caravan["destination"], int(caravan["started_at"]), int(caravan["due_at"]), from, limit)


func _check_caravan_blockades(from: int, at: int, events: Dictionary) -> void:
	for index in _caravans.size():
		var caravan: Dictionary = _caravans[index]
		if caravan.get("returning", false):
			continue
		var gate := _caravan_blockade(caravan, from, at)
		if gate.is_empty():
			continue
		_caravans[index] = caravan.merged({"returning": true, "blockade_return_at": gate["return_at"]}, true)
		var seat := str(caravan["from_seat"])
		WarMap.Blockades.notice(territory_map, _war_worlds(), gate["cell"], [seat],
			"Caravane refoulée par un blocus", at, events)
	_settle_caravan_returns()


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


func _deliver_caravan(caravan: Dictionary, reports: Dictionary) -> Dictionary:
	var from: int = caravan["from_seat"]
	var to: int = caravan["to_seat"]
	var destination: String = caravan["destination"]
	var city: Dictionary = territory_map["cities"][destination]
	var recipient: World = _worlds[to]
	var cargo: Dictionary = caravan["cargo"]
	var bourg := destination != _capital(to)
	var delivered := {}
	var returned := {}
	for resource: String in cargo:
		var stored := (Territory.store_bourg_food(territory_map, destination, cargo[resource]) if bourg
			else World.store_cargo(recipient.resources, resource, recipient.storage_capacity(resource), cargo[resource]))
		if stored > 0.0:
			delivered[resource] = stored
		if stored < float(cargo[resource]):
			returned[resource] = float(cargo[resource]) - stored
	if not bourg:
		city["food"] = recipient.resources["vivres"]
	if not returned.is_empty():
		var waiting := caravan.duplicate()
		waiting["cargo"] = returned
		waiting["returning"] = true
		_caravans.append(waiting)
	# Arrivée sans perte (un surplus renvoyé n’est pas perdu) : elle compte pour Ysée (hero_events.gd).
	HeroEvents.note_caravan(_worlds[from], int(caravan["due_at"]))
	var departure: String = territory_map["cities"][caravan["origin"]]["name"]
	var title := "Caravane arrivée · %s" % city["name"]
	var delivery := {"request_id": caravan["request_id"], "from_seat": from, "to_seat": to,
		"origin": caravan["origin"], "destination": destination, "bourg": bourg,
		"delivered": delivered, "returned": returned}
	for player in [from, to]:
		var detail := _delivery_detail(recipient, cargo, delivery, departure, city["name"], player == from)
		var event: Dictionary = _worlds[player].record("commerce", title, detail, caravan["due_at"])
		event["delivery"] = delivery
		reports[player]["finished"].append(event)
	return delivery


static func _delivery_detail(world: World, cargo: Dictionary, delivery: Dictionary, origin: String,
		destination: String, sent: bool) -> String:
	var lines := PackedStringArray()
	var bourg: bool = delivery["bourg"]
	for resource: String in cargo:
		var stored: float = delivery["delivered"].get(resource, 0.0)
		var returned: float = delivery["returned"].get(resource, 0.0)
		var amount := Format.delivery_resource_amount(resource, stored)
		var singular := Format.delivery_quantity(stored) == 1.0
		if resource == "vivres":
			var article := "au " if bourg and destination.begins_with("Bourg ") else "à "
			lines.append("%s a livré %s repas %s%s." % [origin, amount, article, destination])
		else:
			var count := "unité" if singular else "unités"
			var verb := "livrée" if singular else "livrées"
			lines.append("%s %s de %s %s à %s." % [amount, count,
				world.resource_name(resource).to_lower(), verb, destination])
		if returned > 0.0:
			var warehouse := "grenier" if bourg else "entrepôt"
			lines.append("%s %s est plein." % ["Son" if sent else "Votre", warehouse])
			if returned == 1.0:
				lines.append("L’autre unité vous revient." if sent else "L’autre unité revient à %s." % origin)
			elif sent:
				lines.append("Les %s autres vous reviennent." % Format.delivery_resource_amount(resource, returned))
			else:
				lines.append("Les %s autres reviennent à %s." % [Format.delivery_resource_amount(resource, returned), origin])
	var status := Activity.delivery_status(delivery)
	if not status.is_empty():
		lines.append(status)
	return " ".join(lines)


func _settle_caravan_returns(seat := 0) -> void:
	# Remplacer les trajets modifiés pour garder le point de reprise intact.
	for caravan: Dictionary in _caravans.duplicate():
		var from: int = caravan["from_seat"]
		if not caravan.get("returning", false) or (seat != 0 and seat != from):
			continue
		var sender: World = _worlds[from]
		if int(caravan.get("blockade_return_at", 0)) > sender.now:
			continue
		var cargo: Dictionary = caravan["cargo"]
		var remaining := {}
		for resource: String in cargo:
			var stored := World.store_cargo(sender.resources, resource, sender.storage_capacity(resource), cargo[resource])
			if stored < float(cargo[resource]):
				remaining[resource] = float(cargo[resource]) - stored
		if remaining == cargo:
			continue
		territory_map["cities"][caravan["origin"]]["food"] = sender.resources["vivres"]
		if remaining.is_empty():
			_caravans.erase(caravan)
		else:
			var waiting := caravan.duplicate()
			waiting["cargo"] = remaining
			_caravans[_caravans.find(caravan)] = waiting


func _send_snapshot(sender: int, report: Dictionary, result: Dictionary) -> void:
	var seat: int = _seats[sender]
	var other := 3 - seat
	var world: World = _worlds[seat]
	var neighbor_world: World = _worlds[other]
	var summary := {"seat": other, "level": neighbor_world.building_level("academie"), "online": other in _seats.values()}
	summary["activity"] = Activity.published(neighbor_world.chronicle, other)
	summary["project"] = Project.view(_worlds[1], world.now)
	var data := world.snapshot()
	data["caravans"] = _caravans.filter(func(caravan: Dictionary) -> bool:
		return seat == caravan["from_seat"] or (seat == caravan["to_seat"] and not caravan.get("returning", false)))
	data["wars"] = WarMap.seat_view(territory_map, str(seat))
	var map_view := territory_map.duplicate()
	map_view.erase(Bots.Mind.RANDOM_KEY)
	map_view["kingdoms"] = Bots.Mind.public_view(territory_map, str(seat), world.now)
	map_view.erase("wars")
	map_view.erase("next_war_id")
	map_view["blockade_deadlines"] = WarMap.blockade_deadlines(territory_map, str(seat), world.now)
	map_view["attrition_view"] = Territory.attrition_view(territory_map, str(seat), world.now)
	map_view["bourg_food"] = Territory.bourg_food_estimates(world, territory_map, str(seat))
	map_view["bourg_food"].merge(Territory.bourg_food_estimates(neighbor_world, territory_map, str(other)))
	var reply := _empty_report() if report.is_empty() else report
	var notices := PackedStringArray()
	if not _recovery_notice.is_empty():
		notices.append(_recovery_notice)
	if report.is_empty():
		notices.append(ADVANCE_SAVE_ERROR)
	if not notices.is_empty():
		reply["notice"] = "\n".join(notices)
	_deliver.rpc_id(sender, data, summary, map_view, reply, result)


@rpc("authority", "call_remote", "reliable")
func _deliver(data: Dictionary, other: Dictionary, atlas: Dictionary, report: Dictionary, result: Dictionary) -> void:
	if state not in ["connecting", "connected"]:
		return
	# Une vallée d’une autre version peut porter une géographie inconnue d’ici.
	if not Map.valid_geography(atlas):
		fail("Cette vallée utilise une autre version de Pandagart.")
		return
	Map.use_map(atlas)
	var connected_now := state == "connecting"
	var now := Time.get_ticks_msec()
	last_received_time = Time.get_time_string_from_system()
	_next_pull = now + REFRESH_MS
	_snapshot_deadline = _next_pull + response_timeout_ms
	snapshot = data
	neighbor = other
	territory_map = atlas
	if not result.is_empty():
		busy = false
	else:
		_pull_pending = false
	state = "connected"
	_retry_index = 0
	var response := {"order": result, "report": report}
	updated.emit(response)
	if state != "connected":
		return
	if connected_now:
		_remember_connection()
	var note: String = report.get("notice", "")
	if not _profile_saved and not connection_path.is_empty() and not _profile.is_empty():
		if not note.is_empty():
			note += "\n"
		note += "Les réglages de la vallée n’ont pas pu être mémorisés."
	if connected_now or message != note:
		message = note
		status_changed.emit()


func _start_host_clock(wall: int) -> int:
	var latest := maxi(_worlds[1].now, _worlds[2].now)
	var now := maxi(wall, latest)
	var wall_msec := _wall_msec()
	if _clock_wall_msec > 0:
		now = latest + GameClock.seconds(wall_msec - _clock_wall_msec, _host_clock.speed)
	_host_wall_anchor = maxi(wall_msec, _clock_wall_msec)
	_host_clock.start(now, _monotonic_msec())
	_host_clock_started = true
	return now


func _timestamp() -> int:
	if _host_clock_started:
		return _host_clock.timestamp(_monotonic_msec())
	@warning_ignore("integer_division")
	return _wall_msec() / 1000


func _wall_msec() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0)


func _monotonic_msec() -> int:
	return Time.get_ticks_msec()
