extends "res://tests/support/ui_test.gd"
## Captures 430 × 932 du « monde unique » : écran titre d’un iPhone relié (entrée seule), titre sans
## liaison, écran d’attente « La vallée est hors de portée » et section Vallée des Réglages.
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/monde_unique_capture.gd -- docs/captures/monde-unique
## Sans dossier (ou en headless), rien n’est capturé. Tout est écrit dans un dossier de test.

const Game = preload("res://main.tscn")
const Title = preload("res://titre.tscn")
const Territory = preload("res://scripts/territory.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Session = preload("res://scripts/valley_session.gd")
const CityFixture = preload("res://tests/support/city_fixture.gd")
const WhatsNew = preload("res://scripts/whats_new.gd")
const AppVersion = preload("res://scripts/app_version.gd")

const LINK := {"address": "127.0.0.1", "port": 1, "seat": 1, "code": "lanterne-une"}


func _run() -> void:
	root.content_scale_size = Vector2i(430, 932)
	root.size = Vector2i(430, 932)
	await process_frame
	var folder := _screenshot_dir()
	var saves := _test_folder.path_join("monde-unique")
	DirAccess.make_dir_recursive_absolute(saves)
	var news := saves.path_join("nouveautes.cfg")
	WhatsNew.new(news).remember(AppVersion.marketing(), AppVersion.build())

	for mode: Array in [["vallee", "1-titre-iphone-relie"], ["sans_liaison", "2-titre-sans-liaison"]]:
		var title = Title.instantiate()
		title.save_folder = saves
		title.news_settings_path = news
		title.launch_mode = {"kind": mode[0], "link": LINK if mode[0] == "vallee" else {}}
		root.add_child(title)
		await _capture(folder, mode[1])
		title.free()

	# Une visite précédente a appris le nom de la capitale : l’écran d’attente le reprend.
	var profile := ConfigFile.new()
	profile.set_value("vallee", "device", "0123456789abcdef0123456789abcdef")
	profile.set_value("vallee", "seat", 1)
	profile.set_value("vallee", "city_name", "Eresh")
	profile.save(saves.path_join(Session.CONNECTION_FILE))
	var game = Game.instantiate()
	game.save_folder = saves
	game.launch_mode = {"kind": "vallee", "link": LINK}
	root.add_child(game)
	game.set_process(false)
	game._valley.set_process(false)
	game.safe_insets = Vector4i(0, 59, 0, 34)
	game.shell.fit_safe_area()
	game.valley_screen.fit_safe_area()
	await _capture(folder, "3-attente-connexion")
	game._valley.retry_delays_ms = PackedInt32Array([5000])
	game._valley._retry_index = 0
	game._valley._schedule_retry()
	await _capture(folder, "4-attente-hors-de-portee")

	# Le serveur répond : la partie s’ouvre sur la cité Eresh, la voisine s’appelle Guira.
	var world := CityFixture.established(int(Time.get_unix_time_from_system()))
	world.strategy_data["premiere_lanterne"] = {"phase": "done", "skipped": true, "visits": {}}
	Strategy.ensure(world)
	var atlas := Territory.new_map(world.now, true)
	Territory.name_capital(atlas, "1", "Eresh")
	Territory.name_capital(atlas, "2", "Guira")
	game._valley.state = "connecting"
	game._valley._deliver(world.snapshot(), {"seat": 2, "online": true, "level": 2}, atlas,
		{"finished": [], "rivals": []}, {})
	game.chronicle.report_view.close()
	game.render(true)
	await _capture(folder, "5-partie-reprise")
	game.shell.settings_button.pressed.emit()
	game.settings.fit_safe_area()
	var section := game.settings.find_child("SectionVallee", true, false) as Control
	await process_frame
	if section != null:
		game.settings.scroll.scroll_vertical = maxi(0, int(section.position.y) - 220)
	await _capture(folder, "6-reglages-section-vallee")
	game.free()
	await process_frame
	DirAccess.remove_absolute(saves.path_join(Session.CONNECTION_FILE))
	DirAccess.remove_absolute(news)
	_finish("captures du monde unique", ["monde-unique", "monde-unique/appareil-vallee"])
