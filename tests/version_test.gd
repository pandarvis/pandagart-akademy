extends "res://tests/support/ui_test.gd"

const AppVersion = preload("res://scripts/app_version.gd")
const WhatsNew = preload("res://scripts/whats_new.gd")
const Feedback = preload("res://scripts/feedback.gd")
const Session = preload("res://scripts/valley_session.gd")
const World = preload("res://scripts/world.gd")
const Title = preload("res://titre.tscn")
const Game = preload("res://main.tscn")
const GuideText = preload("res://scripts/tutorial/texts.gd")
const CODES := ["version-un", "version-deux"]


class VersionedSession extends Session:
	var reported_version := {"marketing": "0.10.0", "build": "410", "commit": "abc1234"}
	var protocol := PROTOCOL

	func _app_version() -> Dictionary:
		return reported_version

	func _send_login() -> void:
		_login_with_version(protocol)


func _run() -> void:
	var folder := "res://.godot/version-test-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var metadata := folder.path_join("version_build.json")
	_expect(AppVersion.marketing() == "0.10.0", "La version marketing vient du projet")
	_expect(AppVersion.read_build(metadata) == {"build": "dev", "commit": "dev"},
		"Un fichier absent donne le build et le commit de développement")
	_write(metadata, "{")
	_expect(AppVersion.read_build(metadata) == {"build": "dev", "commit": "dev"},
		"Un fichier invalide donne les valeurs de développement")
	_write(metadata, '{"build":412,"commit":"a1b2c3d","date":"2026-12-02T09:00:00Z"}')
	var installed := AppVersion.read_build(metadata)
	_expect(installed == {"build": "412", "commit": "a1b2c3d"}, "Le build et le commit sont lus dans le JSON")
	installed["marketing"] = "0.10.0"
	_expect(AppVersion.format_label(installed) == "0.10.0 (build 412)", "Le libellé affiche la version et le build")
	var current := AppVersion.read_build()
	_expect(AppVersion.label() == "0.10.0 (build %s)" % current["build"] and AppVersion.commit() == current["commit"],
		"L’application utilise le build et le commit de sa copie installée")

	var draft := Feedback.describe({}, "Ma cité", 0, World.new(1700000000), Vector2i(390, 844), "iOS")
	var report := Feedback.complete(draft, "Mon retour", "Idée", 1700000000)
	_expect(report.get("marketing") == "0.10.0" and report.get("build") == AppVersion.build()
		and report.get("commit") == AppVersion.commit() and not report.has("version"),
		"Un retour fraîchement créé porte les trois champs de la version installée")

	var settings := folder.path_join("appareil.cfg")
	await _check_launch(settings)
	_check_build_notes(settings)
	await _check_chronicle()
	await _check_login(folder)

	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	await create_timer(0.25).timeout
	if _failures == 0:
		print("OK — version, nouveautés, identification des retours et connexion à la Vallée")
	quit(_failures)


func _check_launch(settings: String) -> void:
	root.size = Vector2i(390, 844)
	root.content_scale_size = root.size
	var title = Title.instantiate()
	title.news_settings_path = settings
	title.valley_connection_path = settings.get_base_dir().path_join(Session.CONNECTION_FILE)
	root.add_child(title)
	await process_frame
	await process_frame
	var card := title.find_child("QuoiDeNeuf", true, false) as AcceptDialog
	_expect(card != null and card.visible and card.title == "Quoi de neuf ?", "La carte s’affiche au premier lancement")
	_expect(_find_label(title, "Version " + AppVersion.label()) != null, "Le titre affiche la version")
	if card != null:
		_expect(_find_label(card, "• " + WhatsNew.release_notes("0.10.0")[0]) != null, "La carte montre les nouveautés du jeu")
		_expect(Rect2i(Vector2i.ZERO, root.size).encloses(Rect2i(card.position, card.size)),
			"La carte tient dans l’écran de l’iPhone (%s, %s dans %s, intégrée : %s)" %
			[card.position, card.size, root.size, card.is_embedded()])
		card.get_ok_button().pressed.emit()
	await process_frame
	title.free()
	title = Title.instantiate()
	title.news_settings_path = settings
	title.valley_connection_path = settings.get_base_dir().path_join(Session.CONNECTION_FILE)
	root.add_child(title)
	await process_frame
	await process_frame
	_expect(title.find_child("QuoiDeNeuf", true, false) == null, "La carte ne se rouvre pas au lancement suivant")
	title.free()


func _check_build_notes(settings: String) -> void:
	var releases := {
		"0.9.0": {"builds": {"412": ["Une nouveauté du build 412"]}},
		"0.9.1": {"notes": ["Une nouveauté de la version 0.9.1"]},
	}
	var news := WhatsNew.new(settings, releases)
	_expect(news.pending("0.9.0", "411").is_empty(), "Un build sans notes ne rouvre pas la carte")
	_expect(news.pending("0.9.0", "412") == ["Une nouveauté du build 412"], "Un build ayant ses propres notes rouvre la carte")
	_expect(news.remember("0.9.0", "412") == OK, "Les notes du build sont mémorisées sur l’appareil")
	news = WhatsNew.new(settings, releases)
	_expect(news.pending("0.9.0", "412").is_empty(), "Les notes de ce build ne s’affichent qu’une fois")
	_expect(news.pending("0.9.1", "413") == ["Une nouveauté de la version 0.9.1"], "Une version marketing suivante rouvre la carte")

	var upgrade := settings.get_base_dir().path_join("mise-a-jour.cfg")
	var current_notes := WhatsNew.release_notes(AppVersion.marketing())
	_expect(not current_notes.is_empty() and not WhatsNew.release_notes("0.9.0").is_empty(),
		"La version courante a ses nouveautés et celles de 0.9.0 restent")
	news = WhatsNew.new(upgrade)
	_expect(news.remember("0.9.0", "412") == OK, "Un appareil a déjà vu les nouveautés de 0.9.0")
	news = WhatsNew.new(upgrade)
	_expect(news.pending(AppVersion.marketing(), "500") == current_notes,
		"La mise à jour depuis 0.9.0 montre les nouveautés de la version courante")
	_expect(news.remember(AppVersion.marketing(), "500") == OK, "Les nouveautés de la mise à jour sont mémorisées")
	news = WhatsNew.new(upgrade)
	_expect(news.pending(AppVersion.marketing(), "501").is_empty(), "Les nouveautés de la mise à jour ne s’affichent qu’une fois")


func _check_chronicle() -> void:
	var game = Game.instantiate()
	game.demo_city = true
	root.add_child(game)
	game.navigate("chronique")
	await process_frame
	_expect(_find_label(game.shell.options, "Version " + AppVersion.label()) == null,
		"La Chronique garde le journal et les objectifs, sans la version")
	game.shell.settings_button.pressed.emit()
	var about := game.settings.find_child("SectionAPropos", true, false) as Control
	_expect(game.settings.visible and about != null and _find_label(about, "Version " + AppVersion.label()) != null
		and game.settings.find_child("SectionSon", true, false) != null,
		"Les Réglages affichent la version et le build, avec les réglages du son")
	game.settings.close()
	game.tutorial.open_help("chronicle")
	var book: Control = game.tutorial.book
	_press(book, GuideText.BOOK)
	_press(book, "Nouveautés")
	_expect(_find_label(book, "• " + WhatsNew.release_notes("0.10.0")[0]) != null,
		"Le Grimoire permet de relire les nouveautés après la fermeture de la carte")
	game.free()


func _check_login(folder: String) -> void:
	var host := VersionedSession.new()
	host.reported_version = {"marketing": "0.10.0", "build": "415", "commit": "def5678"}
	root.add_child(host)
	var port := 34000 + randi_range(0, 10000)
	var started := host.serve("127.0.0.1", port, folder, PackedStringArray(CODES))
	_expect(started == OK, "La Vallée démarre sur le réseau local de test")
	if started == OK:
		var client := VersionedSession.new()
		client.connection_path = folder.path_join(Session.CONNECTION_FILE)
		client.protocol = Session.PROTOCOL - 1
		root.add_child(client)
		client.join("127.0.0.1", port, 1, CODES[0])
		await _wait_for_status(client, "failed")
		_expect(client.message == "Le Mac mini a la version 0.10.0 (build 415), cet iPhone 0.10.0 (build 410). Mettez-les à jour ensemble.",
			"Le refus de protocole reçu cite les deux versions")
		client.protocol = Session.PROTOCOL
		client.join("127.0.0.1", port, 1, CODES[0])
		await _wait_for_status(client, "connected")
		_expect(client.state == "connected" and not client.snapshot.is_empty(),
			"Le même protocole autorise des builds différents")
		client.free()
	host.free()


func _wait_for_status(client: Session, target: String) -> void:
	var deadline := Time.get_ticks_msec() + 2000
	while client.state != target and Time.get_ticks_msec() < deadline:
		await process_frame


func _write(path: String, contents: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(contents)
