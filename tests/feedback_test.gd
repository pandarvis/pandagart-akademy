extends "res://tests/support/ui_test.gd"

# Après l’import, depuis la racine du projet (PowerShell 7, $godot = chemin de l’exécutable console) :
# $codes = 1..10 | ForEach-Object -Parallel {
#     & $using:godot --headless --path . --script res://tests/feedback_test.gd | Out-Host
#     $LASTEXITCODE
# } -ThrottleLimit 4
# if ($codes.Count -ne 10 -or ($codes | Where-Object { $_ -ne 0 })) { throw "Échec de feedback_test" }

const World = preload("res://scripts/world.gd")
const Session = preload("res://scripts/valley_session.gd")
const Game = preload("res://scripts/game.gd")
const GameScene = preload("res://main.tscn")
const Feedback = preload("res://scripts/feedback.gd")
const Store = preload("res://scripts/feedback_store.gd")
const NETWORK_TIMEOUT_MS := 20000
const AppVersion = preload("res://scripts/app_version.gd")

class TestHost extends Session:
	func _timestamp() -> int:
		return 1700000100

class PreviousClient extends Session:
	func _send_login() -> void:
		rpc_id(1, "_login", 7, requested_seat(), _profile["device"] + ":" + _profile["code"])

var _folder := "user://feedback-test-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()]


func _run() -> void:
	var picture := Image.create_empty(1200, 1800, false, Image.FORMAT_RGB8)
	picture.fill(Color.CORAL)
	var png := Feedback.reduce_capture(picture)
	var reduced := Image.new()
	_expect(reduced.load_png_from_buffer(png) == OK and reduced.get_size() == Vector2i(780, 1170),
		"La réduction PNG préserve les proportions et limite la largeur à 780 px")
	_expect(picture.get_width() == 1200, "La réduction laisse la capture source intacte")
	var noise := RandomNumberGenerator.new()
	noise.seed = 123
	var pixels := PackedByteArray()
	pixels.resize(780 * 1688 * 3)
	for i in pixels.size():
		pixels[i] = noise.randi_range(0, 255)
	var noisy := Image.create_from_data(780, 1688, false, Image.FORMAT_RGB8, pixels)
	var small := Feedback.reduce_capture(noisy)
	_expect(reduced.load_png_from_buffer(small) == OK and reduced.get_width() < 780 and small.size() < 400 * 1024,
		"Un écran dense est redimensionné de nouveau pour rester sous 400 Kio")

	var world := World.new(1700000000)
	world.now += 2 * 86400
	for i in World.MAX_LOG:
		world.record("test", "Événement", "", world.now - i)
	var reopened_world := World.new(world.now)
	_expect(reopened_world.restore(world.snapshot()), "La partie se recharge après la rotation de la chronique")
	world = reopened_world
	for resource: String in ["bois", "herbes"]:
		world.resources[resource] = world.storage_capacity(resource)
	_expect(world.start_upgrade("futaie"), "Le chantier de la futaie est lancé")
	_expect(world.start_research("sylviculture")["ok"], "La recherche de sylviculture est lancée")
	var screen := {"view": "cité", "sheet": "futaie", "iris_step": "upgrade"}
	var territory := {"work": {"0:0": {"tile": "1:0"}}, "research": {"tile": "0:0"}}
	var draft := Feedback.describe(screen, "Ma cité", 0, world, Vector2i(1200, 1800), "iOS", territory)
	var report := Feedback.complete(draft, "  Ça bloque.\nAprès le toucher.  ", "Bug", 1700000100.25)
	_expect(report["id"].length() == 32 and report["date"] == "2023-11-14T22:15:00.250000Z",
		"Le retour porte un identifiant et une date UTC")
	_expect(report["text"] == "Ça bloque.\nAprès le toucher." and report["category"] == "Bug" and report["context"] == screen,
		"Le texte multiligne, la catégorie et le contexte d’Iris sont conservés")
	_expect(report["marketing"] == AppVersion.marketing() and report["build"] == AppVersion.build()
		and report["commit"] == AppVersion.commit() and report["platform"] == "iOS" and report["city"] == "Ma cité"
		and report["seat"] == 0 and report["screen_size"] == {"width": 1200, "height": 1800},
		"La version, l’appareil, la taille et la cité accompagnent le retour")
	var summary: Dictionary = report["game"]
	_expect(summary["day"] == 3 and summary["levels"] == world.levels and summary["reserves"] == world.resources
		and summary["construction"].get("id") == "futaie" and summary["research"].get("id") == "sylviculture"
		and summary["territory_work"] == territory["work"] and summary["territory_research"] == territory["research"],
		"Le résumé contient le jour, les niveaux, les réserves et les travaux en cours")
	world.resources["bois"] += 1
	_expect(summary["reserves"]["bois"] != world.resources["bois"], "Le résumé reste figé après sa création")

	var queue := Store.new(_folder.path_join("local"))
	_expect(queue.enqueue(report, png) == OK, "Le retour solo est enregistré hors ligne")
	_expect(DirAccess.get_files_at(_folder.path_join("local")).size() == 2, "La copie solo reste lisible en JSON et PNG")
	var next: Dictionary = report.duplicate(true)
	var remote_draft := Feedback.describe(screen, "Ma cité", 1, world, Vector2i(1200, 1800), "iOS")
	for i in range(1, 50):
		next = Feedback.complete(remote_draft, "Retour %d" % i, "", 1700000100.25 + i)
		_expect(queue.enqueue(next, png) == OK, "La file accepte le retour %d" % (i + 1))
	var overflow: Dictionary = next.duplicate(true)
	overflow["id"] = "ffffffffffffffffffffffffffffffff"
	_expect(queue.enqueue(overflow, png) != OK, "La file s’arrête à 50 retours et conserve les plus anciens")
	queue = Store.new(_folder.path_join("local"))
	var first: Dictionary = queue.oldest()
	_expect(first.get("report", {}).get("id") == report["id"], "Le retour le plus ancien est retrouvé après réouverture")
	_expect(queue.acknowledge(report["id"]), "L’accusé retire le retour de la file")
	_expect(queue.oldest().get("report", {}).get("text") == "Retour 1", "Le retour suivant passe en tête de file")

	_check_publication(report, png)
	await _network_roundtrip(report, small)
	await _check_interface(picture)
	_remove_tree(_folder)
	if _failures == 0:
		print("OK — contenu, capture PNG, file FIFO et remise idempotente des retours")
	quit(_failures)


func _check_publication(report: Dictionary, png: PackedByteArray) -> void:
	var folder := _folder.path_join("publication")
	var staging := folder.path_join("2023-11-14T22-15-00.250000Z-cite2-" + report["id"] + ".json.tmp")
	# Un reliquat à l’ancien emplacement temporaire ne doit pas bloquer la publication.
	_expect(DirAccess.make_dir_recursive_absolute(staging) == OK, "L’ancien chemin temporaire est occupé")
	_expect(Store.receive(folder, report, png, 2), "Le serveur publie le retour malgré l’ancien chemin temporaire occupé")
	_expect(DirAccess.get_files_at(folder).size() == 2, "Seuls le JSON et le PNG publiés restent dans le dossier")


func _network_roundtrip(report: Dictionary, png: PackedByteArray) -> void:
	var host_folder := _folder.path_join("vallee")
	var client_folder := _folder.path_join("client")
	var pending := client_folder.path_join("en_attente")
	var host := TestHost.new()
	var client := Session.new()
	client.response_timeout_ms = NETWORK_TIMEOUT_MS
	root.add_child(host)
	root.add_child(client)
	var transfer: Node = client.get_node_or_null("Retours")
	_expect(transfer != null, "La session active le transport de retours")
	if transfer == null:
		client.free()
		host.free()
		return
	transfer.store = Store.new(client_folder)
	var queued: Error = transfer.store.enqueue(report, png)
	_expect(queued == OK, "Le retour est mis en file avant la connexion")
	var receipts: Array[String] = []
	transfer.delivered.connect(receipts.append)
	var codes := PackedStringArray(["retour-un", "retour-deux"])
	var started := host.serve("127.0.0.1", 0, host_folder, codes)
	_expect(started == OK, "Le serveur ENet local démarre (code %s)" % started)
	if started != OK or queued != OK:
		client.free()
		host.free()
		return
	var port := host._peer.get_host().get_local_port()
	var outdated := PreviousClient.new()
	outdated.response_timeout_ms = NETWORK_TIMEOUT_MS
	root.add_child(outdated)
	outdated.join("127.0.0.1", port, 1, codes[0])
	if await _wait_for(func() -> bool: return outdated.state == "failed", "le refus du client au protocole précédent"):
		_expect(outdated.message.contains(AppVersion.label()) and outdated.message.contains("version inconnue")
			and outdated.snapshot.is_empty(), "Le client sans métadonnées reçoit la version du Mac et une invitation à se mettre à jour")
	outdated.free()
	client.join("127.0.0.1", port, 2, codes[1])
	var received := host_folder.path_join("retours")
	var stem := received.path_join("2023-11-14T22-15-00.250000Z-cite2-" + report["id"])
	var save := FileAccess.get_file_as_string(host_folder.path_join(Session.SAVE_FILE))
	var delivered := await _wait_for_delivery(receipts, pending, stem, "la première connexion")
	client.free()
	host.free()
	if not delivered:
		return
	_expect(receipts == [report["id"]], "L’accusé permet de confirmer l’envoi du bon retour")
	var stored := _read_report(stem + ".json")
	_expect(stored.get("text") == report["text"] and stored.get("received_seat") == 2
		and stored.get("seat") == 0, "Le JSON lisible conserve le contexte solo et le siège authentifié à la réception")
	_expect(FileAccess.get_file_as_bytes(stem + ".png") == png, "Le PNG est rangé à côté du JSON")
	_expect(FileAccess.get_file_as_string(host_folder.path_join(Session.SAVE_FILE)) == save,
		"Le traitement du retour laisse la sauvegarde intacte")

	host = TestHost.new()
	client = Session.new()
	client.response_timeout_ms = NETWORK_TIMEOUT_MS
	root.add_child(host)
	root.add_child(client)
	transfer = client.get_node("Retours")
	transfer.store = Store.new(client_folder)
	var retry := report.duplicate(true)
	retry["text"] = "Une seconde copie"
	retry["date"] = "2023-11-14T22:16:00.250000Z"
	queued = transfer.store.enqueue(retry, png)
	_expect(queued == OK, "Le renvoi du même identifiant est mis en file")
	started = host.serve("127.0.0.1", 0, host_folder, codes)
	_expect(started == OK, "Le serveur peut reprendre après redémarrage (code %s)" % started)
	if started == OK and queued == OK:
		receipts.clear()
		transfer.delivered.connect(receipts.append)
		port = host._peer.get_host().get_local_port()
		client.join("127.0.0.1", port, 1, codes[0])
		if await _wait_for_delivery(receipts, pending, stem, "le renvoi après redémarrage"):
			_expect(receipts == [report["id"]] and DirAccess.get_files_at(received).size() == 2,
				"Le même identifiant reçoit un accusé sans doublon après redémarrage")
			_expect(_read_report(stem + ".json") == stored and FileAccess.get_file_as_bytes(stem + ".png") == png,
				"Un nouvel envoi ne remplace jamais le premier retour")
	client.free()
	host.free()


func _wait_for_delivery(receipts: Array[String], pending: String, stem: String, phase: String) -> bool:
	return await _wait_for(func() -> bool:
		return not receipts.is_empty() and DirAccess.get_files_at(pending).is_empty() \
			and FileAccess.file_exists(stem + ".json") and FileAccess.file_exists(stem + ".png"),
		"l’accusé, la file vidée et les fichiers JSON/PNG publiés pour " + phase)


func _wait_for(condition: Callable, description: String) -> bool:
	var deadline := Time.get_ticks_msec() + NETWORK_TIMEOUT_MS
	while not condition.call():
		if Time.get_ticks_msec() >= deadline:
			_expect(false, "Délai de %d ms dépassé en attendant %s" % [NETWORK_TIMEOUT_MS, description])
			return false
		await process_frame
	return true


func _read_report(path: String) -> Dictionary:
	var json := JSON.new()
	var error := json.parse(FileAccess.get_file_as_string(path))
	if error != OK or not json.data is Dictionary:
		_expect(false, "Le retour publié est illisible (%s) : %s" % [path, json.get_error_message()])
		return {}
	return json.data


func _check_interface(picture: Image) -> void:
	var game := GameScene.instantiate() as Game
	_expect(game != null, "La scène du jeu se charge")
	if game == null:
		return
	game.save_folder = _folder.path_join("jeu")
	root.add_child(game)
	var feedback_view: Node = game.get_node_or_null("FicheRetour")
	_expect(feedback_view != null, "Le jeu monte la fiche de retour")
	if feedback_view == null:
		game.free()
		return
	game._valley.feedback.store = Store.new(_folder.path_join("fiche"))
	game.navigate("chronique")
	_expect(_find_button(game.shell.options, "Envoyer un retour") == null, "Le retour ne s’envoie plus depuis la Chronique")
	game.shell.settings_button.pressed.emit()
	var section := game.settings.find_child("SectionRetours", true, false) as Control
	_expect(section != null and _find_button(section, "Envoyer un retour") != null, "Les Réglages ont leur section Retours")
	_press(game.settings, "Envoyer un retour")
	_expect(feedback_view.visible and feedback_view.find_child("TexteRetour", true, false) is TextEdit,
		"Les Réglages ouvrent une fiche avec un champ multiligne")
	_expect(feedback_view._report.get("context", {}).get("sheet", "") == "réglages", "Le retour indique l’écran Réglages")
	_press(feedback_view, "Fermer")
	game.settings.close()
	game.navigate("cité")
	# Écran Cité épuré : plus de « ? » sur la cité ; l’aide contextuelle reste dans ses fiches.
	game.city.select_site("academie")
	await process_frame
	_press(game.shell.options, "?")
	var help: Node = game.get_node("Grimoire")
	if DisplayServer.get_name() == "headless":
		game.tutorial._feedback_draft["image"] = picture
	_press(help, "Envoyer un retour")
	_expect(feedback_view.visible, "L’aide contextuelle permet d’ouvrir la fiche")
	var input := feedback_view.find_child("TexteRetour", true, false) as TextEdit
	var preview := feedback_view.find_child("CaptureRetour", true, false) as TextureRect
	_expect(preview != null and preview.texture != null and input.virtual_keyboard_enabled,
		"La fiche montre la vignette et autorise le clavier virtuel")
	input.insert_text_at_caret("Après le toucher")
	await process_frame
	await process_frame
	await _capture(_screenshot_dir(), "feedback-formulaire")
	_press(feedback_view, "Envoyer")
	_expect(_find_label(feedback_view, "Merci ! Il partira à la prochaine connexion à la vallée.") != null,
		"L’interface confirme l’enregistrement hors connexion")
	_expect(game._valley.feedback.store.oldest().get("report", {}).get("text") == input.text,
		"Le texte saisi arrive dans la file persistante")
	await _capture(_screenshot_dir(), "feedback-confirmation")
	_press(feedback_view, "Fermer")
	_press(help, "Envoyer un retour")
	input.insert_text_at_caret("Une autre remarque")
	await process_frame
	await process_frame
	_press(feedback_view, "Envoyer")
	var waiting := _folder.path_join("fiche/en_attente")
	_expect(DirAccess.get_files_at(waiting).size() == 4, "Deux retours depuis la même aide reçoivent des identifiants distincts")
	_press(feedback_view, "Fermer")
	game.tutorial.close_book()
	game.free()


func _remove_tree(folder: String) -> void:
	for entry in DirAccess.get_directories_at(folder):
		_remove_tree(folder.path_join(entry))
	for entry in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(entry))
	DirAccess.remove_absolute(folder)
