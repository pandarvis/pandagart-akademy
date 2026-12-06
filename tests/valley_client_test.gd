extends "res://tests/support/muted_scene_tree.gd"
## Client d’essai pour le serveur lancé dans un processus séparé.

const Game = preload("res://main.tscn")
const Session = preload("res://scripts/valley_session.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() != 2 or arguments[1] not in ["1", "2"]:
		_finish("Usage : adresse:port et numéro de cité")
		return
	var seat := int(arguments[1])
	var game = Game.instantiate()
	var folder := "user://valley-ui-test-%s" % Time.get_ticks_usec()
	game.save_folder = folder
	# Un seul monde : la liaison (comme celle déposée par le déploiement) relie ce client à sa cité.
	var target_address: String = arguments[0]
	var target_port := Session.PORT
	if target_address.count(":") == 1:
		target_port = target_address.get_slice(":", 1).to_int()
		target_address = target_address.get_slice(":", 0)
	game.launch_mode = {"kind": "vallee", "link": {"address": target_address, "port": target_port, "seat": seat,
		"code": OS.get_environment("PANDAGART_CITE_%s" % seat)}}
	root.add_child(game)
	await process_frame
	if not await _wait(func() -> bool: return game._remote_play and game._ally_summary.get("online", false)):
		_finish("La cité %s ne voit pas son alliée. %s" % [seat, game._valley.message])
		return
	if not game._valley.snapshot.get("caravans") is Array or not game._valley.snapshot.get("wars") is Dictionary:
		_finish("La cité %s ne reçoit pas les caravanes et campagnes du protocole %s." % [seat, Session.PROTOCOL])
		return
	var target := "academie" if seat == 1 else "atelier"
	# Ordre de la cité, par le même chemin que le bouton Améliorer de sa fiche.
	game.submit_order(["upgrade", target])
	if not await _wait(func() -> bool: return game.world.jobs.get("construction", {}).get("id") == target):
		_finish("Le chantier de la cité %s n’est pas confirmé par le serveur." % seat)
		return
	_press(game, "Territoires")
	var shared_claim := _shared_claim.bind(game)
	if seat == 1 and not shared_claim.call():
		game.map.select_cell("1:0")
		_press(game, "Rattacher à " + game.capital_name())
	if not await _wait(shared_claim):
		_finish("Le client %s ne voit pas le rattachement partagé de la case 1:0." % seat)
		return
	# Give both clients time to receive the shared state.
	await create_timer(1.2).timeout
	if FileAccess.file_exists(folder.path_join("a.json")) or FileAccess.file_exists(folder.path_join("b.json")):
		_finish("Un iPhone relié ne doit écrire aucune partie solo.")
		return
	game.free()
	for file in [Session.CONNECTION_FILE, "appareil-vallee/a.json", "appareil-vallee/b.json", "appareil-vallee"]:
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("OK — cité ", seat, " · liaison, chantier ", target, " et territoire partagé")
	quit(0)


func _shared_claim(game: Control) -> bool:
	var atlas: Dictionary = game._valley.territory_map
	var seat: Dictionary = atlas.get("seats", {}).get("1", {})
	var claim: Dictionary = seat.get("claims", {}).get("0:0", {})
	var tile: Dictionary = atlas.get("tiles", {}).get("1:0", {})
	return claim.get("tile") == "1:0" or tile.get("city") == "0:0"


func _press(node: Node, caption: String) -> void:
	var button := _button(node, caption)
	if button != null:
		button.pressed.emit()
	else:
		printerr("Bouton introuvable · ", caption)


func _button(node: Node, caption: String) -> Button:
	if node is Button and node.text == caption and node.is_visible_in_tree():
		return node
	for child in node.get_children():
		var found := _button(child, caption)
		if found != null:
			return found
	return null


func _wait(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 8000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return condition.call()


func _finish(message: String) -> void:
	printerr("ÉCHEC — ", message)
	quit(1)

