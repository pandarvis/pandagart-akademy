extends "res://tests/support/muted_scene_tree.gd"
## Client d’essai pour le serveur lancé dans un processus séparé.

const Game = preload("res://main.tscn")
const Store = preload("res://scripts/world_store.gd")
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
	root.add_child(game)
	await process_frame
	_press(game, "Territoires")
	_open_valley_entry(game, "Rejoindre la vallée à deux")
	_press(game, "Cité %s" % seat)
	var address := _field(game.shell.options, "Adresse du Mac mini")
	var code := _field(game.shell.options, "Code de la cité")
	if address == null or code == null:
		_finish("Formulaire de connexion introuvable")
		return
	address.text_changed.emit(arguments[0])
	code.text_changed.emit(OS.get_environment("PANDAGART_CITE_%s" % seat))
	_press(game, "Rejoindre la vallée")
	if not await _wait(func() -> bool: return game._remote_play and game._ally_summary.get("online", false)):
		_finish("La cité %s ne voit pas son alliée. %s" % [seat, game._valley.message])
		return
	if not game._valley.snapshot.get("caravans") is Array or not game._valley.snapshot.get("wars") is Dictionary:
		_finish("La cité %s ne reçoit pas les caravanes et campagnes du protocole %s." % [seat, Session.PROTOCOL])
		return
	var target := "academie" if seat == 1 else "atelier"
	(game.find_child("site_" + target, true, false) as Button).pressed.emit()
	_press(game, "Améliorer")
	if not await _wait(func() -> bool: return game.world.jobs.get("construction", {}).get("id") == target):
		_finish("Le chantier de la cité %s n’est pas confirmé par le serveur." % seat)
		return
	_press(game, "Territoires")
	var shared_claim := _shared_claim.bind(game)
	if seat == 1 and not shared_claim.call():
		game.map.select_cell("1:0")
		_press(game, "Rattacher à Pandagart")
	if not await _wait(shared_claim):
		_finish("Le client %s ne voit pas le rattachement partagé du Bois des Lanternes." % seat)
		return
	# Give both clients time to receive the shared state.
	await create_timer(1.2).timeout
	_open_valley_entry(game, "Votre vallée")
	_press(game, "Revenir en solo")
	var solo = Store.new(folder).load_world(int(Time.get_unix_time_from_system()))
	if game._remote_play or solo.jobs.has("construction"):
		_finish("Le chantier du serveur a contaminé la partie solo.")
		return
	game.free()
	for slot in ["a.json", "b.json"]:
		DirAccess.remove_absolute(folder.path_join(slot))
	DirAccess.remove_absolute(folder)
	print("OK — cité ", seat, " · connexion, chantier ", target, ", territoire partagé et retour au solo")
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


func _field(node: Node, placeholder: String) -> LineEdit:
	if node is LineEdit and node.placeholder_text == placeholder:
		return node
	for child in node.get_children():
		var found := _field(child, placeholder)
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


## Entrée de la vallée, déplacée de la carte vers les Réglages (section Vallée).
func _open_valley_entry(game: Node, caption: String) -> void:
	game.shell.settings_button.pressed.emit()
	_press(game.settings, caption)
