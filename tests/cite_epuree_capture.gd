extends "res://tests/support/ui_test.gd"
## Captures 430 × 932 de l’écran Cité épuré (retours de Kévin du 2026-12-06), avant/après :
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/cite_epuree_capture.gd -- docs/captures/cite-epuree/apres
## Sans dossier (ou en headless), rien n’est capturé. Le script n’emploie que des appels communs
## à l’ancienne et à la nouvelle version, pour produire aussi les captures « avant ».

const Game = preload("res://main.tscn")
const Store = preload("res://scripts/world_store.gd")
const CityFixture = preload("res://tests/support/city_fixture.gd")


func _run() -> void:
	root.content_scale_size = Vector2i(430, 932)
	root.size = Vector2i(430, 932)
	await process_frame
	var folder := _screenshot_dir()
	var saves := _test_folder.path_join("cite-epuree")
	var city := CityFixture.established(int(Time.get_unix_time_from_system()) - 60)
	CityFixture.develop(city)
	city.strategy_data["premiere_lanterne"] = {"phase": "done", "skipped": true, "visits": {}}
	_expect(Store.new(saves).save(city), "Sauvegarde de la cité établie")
	var game = Game.instantiate()
	game.save_folder = saves
	root.add_child(game)
	game.set_process(false)
	game.safe_insets = Vector4i(0, 59, 0, 34)
	game.shell.fit_safe_area()
	game.navigate("cité")
	game.render(true)
	await _settle(game)
	await _capture(folder, "1-cite-parvis")
	game.city.stage.show_plan()
	await _settle(game)
	await _capture(folder, "2-cite-vue-ensemble")
	game.city.stage.reset_camera()
	game.city.select_site("academie")
	await _settle(game)
	await _capture(folder, "3-fiche-academie")
	game.dismiss_details()
	await _settle(game)
	game.shell.settings_button.pressed.emit()
	var display := game.settings.find_child("SectionAffichage", true, false) as Control
	if display != null:
		game.settings.scroll.ensure_control_visible(display)
	await _settle(game)
	await _capture(folder, "4-reglages-affichage")
	game.settings.close()
	await _settle(game)
	game.city.open_photo()
	await _settle(game)
	await _capture(folder, "5-mode-photo")
	game.free()
	await process_frame
	_finish("captures de l’écran Cité épuré", ["cite-epuree"])


func _settle(game: Control) -> void:
	for frame in 8:
		await process_frame
	if is_instance_valid(game.city.stage):
		game.city.stage.settle_camera()
	await create_timer(0.4).timeout
