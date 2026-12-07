extends "res://tests/support/ui_test.gd"
## Captures 430 × 932 du bouton ⚙ et de l’écran Réglages, pour la recette « Écran Réglages ».
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/settings_capture.gd -- docs/captures/reglages
## Sans dossier (ou en headless), rien n’est capturé. Les réglages du son et de l’affichage sont écrits
## dans un dossier de test, jamais dans ceux de l’appareil.

const Game = preload("res://main.tscn")
const Store = preload("res://scripts/world_store.gd")
const CityFixture = preload("res://tests/support/city_fixture.gd")


func _run() -> void:
	root.content_scale_size = Vector2i(430, 932)
	root.size = Vector2i(430, 932)
	await process_frame
	var folder := _screenshot_dir()
	var audio = root.get_node("AudioDirector")
	var sound_path: String = audio.settings_path
	DirAccess.make_dir_recursive_absolute(_test_folder)
	audio.settings_path = _test_folder.path_join("son.cfg")
	audio.load_settings()
	var world := CityFixture.established(int(Time.get_unix_time_from_system()))
	world.strategy_data["premiere_lanterne"] = {"phase": "done", "skipped": true, "visits": {}}
	var saves := _test_folder.path_join("reglages")
	_expect(Store.new(saves).save(world), "Sauvegarde de la cité établie")
	var game = Game.instantiate()
	game.save_folder = saves
	root.add_child(game)
	game.set_process(false)
	game.safe_insets = Vector4i(0, 59, 0, 34)
	game.shell.fit_safe_area()
	game.settings.fit_safe_area()
	game.render(true)
	for tab: Array in [["cité", "1-cite-bouton-reglages"], ["territoires", "2-territoires-bouton-reglages"],
			["expéditions", "3-expeditions-bouton-reglages"], ["chronique", "4-chronique-journal-objectifs"]]:
		game.navigate(tab[0])
		game.render(true)
		await _capture(folder, tab[1])
	game.navigate("cité")
	game.shell.settings_button.pressed.emit()
	await _capture(folder, "5-reglages-son-affichage")
	var master := game.settings.find_child("SonDuJeu", true, false) as CheckButton
	master.button_pressed = false
	await _capture(folder, "6-reglages-son-coupe")
	master.button_pressed = true
	var scroll: ScrollContainer = game.settings.scroll
	await process_frame
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	await _capture(folder, "7-reglages-aide-retours-version")
	game.free()
	await process_frame
	DirAccess.remove_absolute(audio.settings_path)
	audio.settings_path = sound_path
	audio.load_settings()
	_finish("captures des Réglages", ["reglages"])
