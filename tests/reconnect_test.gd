extends "res://tests/support/muted_scene_tree.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const Session = preload("res://scripts/valley_session.gd")
const Map = preload("res://scripts/territory_map.gd")
const Game = preload("res://main.tscn")
const Title = preload("res://titre.tscn")
const News = preload("res://scripts/whats_new.gd")
const AppVersion = preload("res://scripts/app_version.gd")
const Link = preload("res://scripts/valley_link.gd")
## Noms choisis pour les capitales à la création de la vallée (configuration locale du Mac mini).
const CAPITALS := ["Eresh", "Guira"]
const CODES := ["forme-une", "forme-deux"]
const START := 1_800_000_000
const GAME_SEAT := 2
const ALLY_SEAT := 1

class TestHost extends Session:
	var clock := START
	var silent_seat := 0

	func _timestamp() -> int:
		return clock

	func _send_snapshot(sender: int, report: Dictionary, result: Dictionary) -> void:
		if _seats[sender] != silent_seat:
			super._send_snapshot(sender, report, result)

class OldClient extends Session:
	func _send_login() -> void:
		_login.rpc_id(1, PROTOCOL - 1, 1, CODES[0])

var failures := 0
var folder := "res://.godot/reconnect-test-%s" % Time.get_ticks_usec()
var port := 32000 + randi_range(0, 9000)
var address := ""
var host: TestHost
var game: Control
var ally: Session


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(390, 844)
	root.content_scale_size = root.size
	address = IP.resolve_hostname("localhost")
	if _start_host():
		for city in host._worlds.values():
			CityFixture.develop(city)
		await _check_reconnect()
	for node in [game, ally, host]:
		if is_instance_valid(node):
			node.free()
	# La dernière cité vient de lancer sa musique. Laisser le pilote terminer son arrêt.
	await create_timer(0.25).timeout
	for file in ["a.json", "b.json", "nouveautes.cfg", Session.CONNECTION_FILE, Session.SAVE_FILE, Link.FILE,
			Link.DEVICE_FOLDER + "/a.json", Link.DEVICE_FOLDER + "/b.json", Link.DEVICE_FOLDER]:
		var path := folder.path_join(file)
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
			DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(folder)
	if failures == 0:
		print("OK — reconnexion des deux cités, reprise et ordres idempotents")
	quit(failures)


func _check_reset_guide() -> void:
	if not _expect(game._remote_play and game._valley.state == "connected", "L’iPhone est en ligne avant la remise à neuf"):
		return
	game.tutorial.state["phase"] = "done"
	game.tutorial._persist()
	game.coach._carnet["phase"] = "done"
	game.coach._save()
	var at: int = host._worlds[GAME_SEAT].now
	var fresh := Session.World.new(at)
	fresh.founded_at = host._worlds[GAME_SEAT].founded_at
	fresh.strategy_data[Link.CITY_RESET_KEY] = "reset-test-1"
	host._worlds[GAME_SEAT] = fresh
	game._valley.refresh()
	_expect(await _wait(func() -> bool: return game.tutorial.step_id() == "build_futaie"),
		"Une cité remise à neuf relance le guide malgré le carnet terminé sur l’appareil")
	_expect(game.coach.active() and game.coach._carnet.get("phase") == "stock", "Le tutoriel tactile reprend aux réserves de la cité")
	game.tutorial.state["phase"] = "done"
	game.tutorial._persist()
	game.coach._carnet["phase"] = "done"
	game.coach._save()
	game.free()
	game = _open_game()
	if _expect(await _wait(func() -> bool: return game._remote_play and game._valley.state == "connected"),
			"L’iPhone rejoint à nouveau la même cité remise à neuf"):
		_expect(game.tutorial.state.get("phase") == "done" and not game.coach.active(),
			"Le même marqueur conserve les deux carnets au lancement suivant")


func _check_reconnect() -> void:
	# Un seul monde : le déploiement a déposé la liaison de cet iPhone (siège 2) dans ses documents.
	_expect(Link.write(folder.path_join(Link.FILE), {"address": address, "port": port, "seat": GAME_SEAT,
		"code": CODES[GAME_SEAT - 1]}) == OK, "La liaison du siège 2 est déposée")
	game = _open_game()
	var client: Session = game._valley
	_expect(game.valley_only and client.requested_seat() == GAME_SEAT and game.valley_screen.waiting_visible(),
		"Le lancement avec liaison rejoint directement le siège 2, derrière l’écran d’attente")
	ally = Session.new()
	root.add_child(ally)
	_set_fast_retries(ally)
	ally.join("localhost", port, ALLY_SEAT, CODES[ALLY_SEAT - 1])
	if not _expect(await _wait(_both_online), "Les deux sièges reçoivent leur état initial"):
		return
	_expect(not game.valley_screen.waiting_visible(), "Le premier état reçu ouvre la partie")
	_check_new_geography(client)
	var saved_profile := folder.path_join(Session.CONNECTION_FILE)
	if not _expect(FileAccess.file_exists(saved_profile), "La première connexion réussie mémorise le profil"):
		return
	game.free()
	game = await _open_from_title()
	if game == null:
		return
	client = game._valley
	if not _expect(await _wait(_both_online), "Un nouveau lancement rejoint la vallée sans ressaisie"):
		return
	_expect(game._valley_seat == GAME_SEAT, "L’interface reprend le siège mémorisé")
	_expect(game.shell._status.text.begins_with("En ligne · "), "L’indicateur affiche la réception du dernier état")

	var first_job := await _order(client, "upgrade", ["academie"], "chantier")
	var ally_job := await _order(ally, "upgrade", ["futaie"], "chantier")
	_expect(first_job.get("ok", false) and ally_job.get("ok", false), "Chaque siège lance son chantier avec le même identifiant")
	var receipt := await _order(client, "release_worker", ["futaie"], "ouvrier")
	_expect(receipt.get("ok", false) and client.snapshot.get("worker_assignments", {}).get("futaie") == 1_500,
		"La cité libère l’un de ses deux bûcherons")
	var route := await _order(client, "caravane", ["0:0", {"bois": 8}, "livraison"])
	_expect(route.get("ok", false), "Une caravane est en route")
	var cells := Map.distance(Map.coordinates("0:0"), Map.coordinates(Map.capitals(Map.new_games)["2"][0]))
	_expect(cells == 11 and route.get("due_at") == host.clock + Session.CARAVAN_BASE_SECONDS + cells * Session.CARAVAN_SECONDS_PER_HEX,
		"La caravane entre les deux sièges suit la distance de la nouvelle géographie (11 cases, 167 s)")

	var delays: Array[int] = []
	var transitions: Array[String] = [game.shell._status.text]
	client.status_changed.connect(func() -> void:
		transitions.append(game.shell._status.text)
		if client.state == "retrying":
			delays.append(client._retry_at - Time.get_ticks_msec()))
	host.free()
	host = null
	if not _expect(await _wait(func() -> bool: return delays.size() >= 2), "Le client augmente ses délais pendant l’arrêt"):
		return
	# Serveur arrêté : après une coupure prolongée, l’écran d’attente couvre la partie.
	game.watch_reach()
	_expect(not game.valley_screen.waiting_visible(), "Une coupure brève laisse la partie à l’écran")
	game.watch_reach(game._offline_since + game.OUT_OF_REACH_DELAY_MSEC)
	var waiting := game.find_child("AttenteVallee", true, false) as Control
	_expect(waiting != null and (waiting.find_child("TitreAttente", true, false) as Label).text == "La vallée est hors de portée",
		"Serveur injoignable : « La vallée est hors de portée »")
	_expect(delays[0] > 0 and delays[1] > delays[0], "Les premiers nouveaux essais sont espacés par un délai croissant")
	_expect(game.shell._status.text.begins_with("Reconnexion… · "), "Le dernier état reste daté pendant la reconnexion")
	_expect(not client.send_order("assign_worker", ["futaie"], "hors-ligne"), "Un nouvel ordre hors ligne est refusé")
	game.submit_order(["assign_worker", "futaie"])
	_expect(game._order_failed and game._feedback == Session.OFFLINE_ORDER, "L’interface explique le refus hors ligne")
	if not _start_host() or not _expect(await _wait(_both_online), "Les deux clients reviennent après le redémarrage du serveur"):
		return
	_expect(not game.valley_screen.waiting_visible() and game._remote_play, "La partie reprend seule dès que le serveur répond")
	_expect(game.capital_name() == CAPITALS[GAME_SEAT - 1], "Les noms des capitales sont gardés au redémarrage du serveur")
	_expect(game.world.jobs.get("construction", {}).get("id") == "academie"
		and ally.snapshot.get("jobs", {}).get("construction", {}).get("id") == "futaie", "Les deux chantiers sont retrouvés")
	_expect(client.snapshot.get("caravans", []).size() == 1 and ally.snapshot.get("caravans", []).size() == 1
		and client.snapshot["caravans"][0]["due_at"] == route.get("due_at"), "Les deux clients retrouvent la même caravane")
	_expect(transitions.any(func(line: String) -> bool: return line.begins_with("Reconnexion…"))
		and transitions.back().begins_with("En ligne · "), "L’indicateur revient en ligne après un nouvel état")
	await process_frame
	_expect(game.get_viewport_rect().size.x == 390.0 and game.shell._status.is_visible_in_tree()
		and game.get_viewport_rect().encloses(game.shell._status.get_global_rect()), "L’indicateur est visible à 390 px")
	_expect(await _order(client, "release_worker", ["futaie"], "ouvrier") == receipt
		and client.snapshot.get("worker_assignments", {}).get("futaie") == 1_500, "Le serveur retrouve le reçu sans libérer le deuxième bûcheron")

	await _check_link_loss(client)
	await _check_pause(client)
	await _check_refusal(client, Session.new(), CODES[ALLY_SEAT - 1], "code")
	await _check_refusal(client, Session.new(), CODES[GAME_SEAT - 1], "déjà ouverte")
	await _check_refusal(client, Session.new(), CODES[GAME_SEAT - 1], "siège", 3)
	await _check_refusal(client, OldClient.new(), CODES[GAME_SEAT - 1], "version")
	# Moteur solo interne (tests) : sans bouton pour le joueur, il reste utilisable.
	game._leave_valley()
	_expect(not FileAccess.file_exists(saved_profile), "Quitter la vallée (moteur interne) efface le profil")
	_expect(Map.active == Map.profile_of(game.territory_map()), "Le moteur solo reprend la géographie de la partie locale")
	game.free()
	game = _open_game()
	_expect(await _wait(func() -> bool: return game._remote_play and game._valley.state == "connected"),
		"Avec sa liaison, le lancement suivant rejoint de nouveau la vallée")
	await _check_reset_guide()
	game.free()
	DirAccess.remove_absolute(folder.path_join(Link.FILE))
	game = _open_game()
	_expect(game._valley.state == "idle" and not game._remote_play
		and (game.find_child("TitreAttente", true, false) as Label).text == Link.UNLINKED_TITLE,
		"Sans liaison : « Cet iPhone n’est relié à aucune cité », aucune connexion ni partie solo")
	_check_unknown_geography()


## Une nouvelle vallée à deux utilise la nouvelle géographie sur les deux clients.
func _check_new_geography(client: Session) -> void:
	var expected := Map.new_games
	_expect(expected == Map.VALLEY_V3 and Map.profile_of(host.territory_map) == expected,
		"La nouvelle vallée est créée dans la vallée v3")
	for view: Dictionary in [client.territory_map, ally.territory_map, game.territory_map()]:
		_expect(Map.profile_of(view) == expected and view["seats"]["1"]["capital"] == "0:0"
			and view["seats"]["2"]["capital"] == "-8:-3" and view["kingdoms"].has("22:-9") and not view["kingdoms"].has("-3:0"),
			"Chaque client reçoit la géographie v3 et ses capitales")
	_expect(Map.active == expected and Map.RAID_SITES.has("-11:-2"), "Le client affiche la géographie reçue")
	_expect(game.territory_seat() == "2" and game.capital_name() == "Guira"
		and game.territory_map()["tiles"].get("-8:-2", {}).get("building") == "ferme",
		"Le siège 2 gouverne sa capitale, nommée Guira à la création, et sa ferme du plan 14")
	_expect(host.territory_map["cities"]["0:0"]["name"] == "Eresh", "La capitale du siège 1 s’appelle Eresh")


## Un client refuse un instantané dont la géographie lui est inconnue, sans la réinterpréter.
func _check_unknown_geography() -> void:
	var before := Map.active
	var stranger := Session.new()
	root.add_child(stranger)
	stranger.state = "connecting"
	stranger._deliver({}, {}, {Map.GEOGRAPHY_KEY: "vallee-99", "seats": {}}, {}, {})
	_expect(stranger.state == "failed" and "autre version" in stranger.message and stranger.territory_map.is_empty(),
		"Une géographie inconnue arrête la connexion avec un message de version")
	_expect(Map.active == before, "Le profil affiché reste celui de la partie en cours")
	stranger.free()


func _check_link_loss(client: Session) -> void:
	host.silent_seat = GAME_SEAT
	_expect(await _wait(func() -> bool: return client.state == "retrying"), "Un serveur silencieux déclenche la reconnexion")
	host.silent_seat = 0
	if not _expect(await _wait(_both_online), "La réponse du serveur rétablit la partie"):
		return
	var old_peer: int = host._seats.find_key(GAME_SEAT)
	client._peer.get_peer(1).reset()
	_expect(await _wait(func() -> bool: return _both_online() and host._seats.find_key(GAME_SEAT) != old_peer),
		"L’appareil reprend son siège quand la coupure ne prévient pas le serveur")


func _check_pause(client: Session) -> void:
	game.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	game.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_expect(client.state == "paused" and client._peer == null and game.shell._status.text.begins_with("Hors ligne · "),
		"La mise en arrière-plan ferme la connexion et conserve l’heure du dernier état")
	_expect(await _wait(func() -> bool: return GAME_SEAT not in host._seats.values()), "Le serveur libère le siège après la fermeture ENet")
	host.clock += 10
	game.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	game.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_expect(await _wait(func() -> bool:
		return _both_online() and game.world.now == host.clock \
			and client.snapshot.get("wars") is Dictionary and not client.territory_map.is_empty()),
		"La reprise récupère immédiatement la cité, la carte et les guerres")


func _check_refusal(client: Session, rejected: Session, code: String, reason: String, seat := GAME_SEAT) -> void:
	root.add_child(rejected)
	_set_fast_retries(rejected)
	var states: Array[String] = []
	rejected.status_changed.connect(func() -> void: states.append(rejected.state))
	rejected.join(address, port, seat, code)
	_expect(await _wait(func() -> bool: return rejected.state == "failed") and reason in rejected.message,
		"Le refus est explicite · " + reason)
	rejected.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	rejected.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await create_timer(0.08).timeout
	_expect(states == ["connecting", "failed"] and client.state == "connected",
		"Le refus arrête les essais et laisse le siège existant en ligne · " + reason)
	rejected.free()


## Lancement comme sur l’iPhone : la liaison du dossier décide (Link.detect, vallée exigée).
func _open_game() -> Control:
	var instance := Game.instantiate() as Control
	instance.save_folder = folder
	instance.launch_mode = Link.detect(folder, PackedStringArray(), true)
	root.add_child(instance)
	_set_fast_retries(instance._valley)
	return instance


func _open_from_title() -> Control:
	var title = Title.instantiate()
	title.save_folder = folder
	title.news_settings_path = folder.path_join("nouveautes.cfg")
	News.new(title.news_settings_path).remember(AppVersion.marketing(), AppVersion.build())
	title.launch_mode = Link.detect(folder, PackedStringArray(), true)
	root.add_child(title)
	current_scene = title
	var stage = title.get_node_or_null("SurvolCite")
	if not _expect(stage != null and stage.academy_level() == 5, "L’accueil montre la démonstration dès son ouverture"):
		title.free()
		return null
	if not _expect(await _wait(func() -> bool:
		return stage.academy_level() == 1 and title._valley.state == "connected"),
		"L’accueil passe de la démonstration à la cité réellement reçue en ENet"):
		title.free()
		return null
	var client: Session = title._valley
	var expected = host._worlds[GAME_SEAT]
	_expect(stage.levels == expected.levels and stage.lots == expected.lots
		and stage.workers == expected.worker_assignments() and stage.population == expected.population
		and client.city_name() == CAPITALS[GAME_SEAT - 1], "L’accueil suit les bâtiments et les habitants de Guira")
	title._enter.pressed.emit()
	await scene_changed
	var instance := current_scene
	_expect(instance._valley == client and instance.city.stage == stage and not instance.valley_screen.waiting_visible()
		and stage.camera_director.is_null(), "Entrer réutilise la connexion et la scène de Guira")
	_set_fast_retries(client)
	return instance


func _set_fast_retries(client: Session) -> void:
	client.retry_delays_ms = PackedInt32Array([50, 140, 250])
	client.response_timeout_ms = 300


func _start_host() -> bool:
	host = TestHost.new()
	host.capital_names = PackedStringArray(CAPITALS)
	root.add_child(host)
	return _expect(host.serve(address, port, folder, PackedStringArray(CODES)) == OK, "Le serveur ENet ouvre carte-vallee.json")


func _both_online() -> bool:
	return game._remote_play and game._valley.state == "connected" and ally.state == "connected"


func _order(client: Session, command: String, args: Array, id := "") -> Dictionary:
	var receipt := {}
	var collect := func(update: Dictionary) -> void: receipt.merge(update["order"])
	client.updated.connect(collect)
	if _expect(client.send_order(command, args, id), "L’ordre part · " + command):
		_expect(await _wait(func() -> bool: return not receipt.is_empty()), "Le serveur répond · " + command)
	client.updated.disconnect(collect)
	return receipt


func _wait(condition: Callable) -> bool:
	var limit := Time.get_ticks_msec() + 20000  # Large : la vérification tourne parfois sur une machine chargée.
	while Time.get_ticks_msec() < limit and not condition.call():
		await create_timer(0.01).timeout
	return condition.call()


func _expect(condition: bool, label: String) -> bool:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", label)
	return condition
