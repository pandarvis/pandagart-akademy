extends "res://tests/support/ui_test.gd"
## Captures 430 × 932 de l’écran Territoires épuré (retours de Kévin du 2026-12-06), avant/après :
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/territoires_epure_capture.gd -- docs/captures/territoires-epure/apres
## Sans dossier (ou en headless), rien n’est capturé. Le script n’emploie que des appels communs
## à l’ancienne et à la nouvelle version, pour produire aussi les captures « avant ».

const Game = preload("res://main.tscn")
const Title = preload("res://titre.tscn")
const Store = preload("res://scripts/world_store.gd")
const CityFixture = preload("res://tests/support/city_fixture.gd")
const Territory = preload("res://scripts/territory.gd")


func _run() -> void:
	root.content_scale_size = Vector2i(430, 932)
	root.size = Vector2i(430, 932)
	await process_frame
	var folder := _screenshot_dir()
	var saves := _test_folder.path_join("territoires-epure")
	var city := CityFixture.established(int(Time.get_unix_time_from_system()) - 60)
	city.strategy_data["premiere_lanterne"] = {"phase": "done", "skipped": true, "visits": {}}
	# Le Bois des Lanternes, rattaché à la capitale, montre ses postes (« 0 / 4 »).
	Territory.map_state(city)["tiles"]["1:0"] = {"city": "0:0", "building": "", "level": 0}
	_expect(Store.new(saves).save(city), "Sauvegarde de la cité établie")
	var game = Game.instantiate()
	game.save_folder = saves
	root.add_child(game)
	game.set_process(false)
	game.safe_insets = Vector4i(0, 59, 0, 34)
	game.shell.fit_safe_area()
	game.navigate("territoires")
	game.render(true)
	await _settle()
	await _capture(folder, "1-carte-region")
	game.map.atlas.show_local()
	await _settle()
	await _capture(folder, "2-carte-vue-locale")
	game.map.atlas.show_region()
	game.map.focus_cell_details("1:0")
	await _settle()
	await _capture(folder, "3-case-ouverte")
	game.shell.settings_button.pressed.emit()
	await _settle()
	await _capture(folder, "4-reglages-par-dessus-la-case")
	var valley := game.settings.find_child("SectionVallee", true, false) as Control
	if valley != null:
		game.settings.scroll.ensure_control_visible(valley)
		await _settle()
		await _capture(folder, "5-reglages-section-vallee")
	game.settings.close()
	game.shell.toggle_drawer()
	await _settle()
	await _capture(folder, "6-fiche-gisement-postes")
	game.dismiss_details()
	await _settle()
	game.map.select_cell("0:0")
	await _settle()
	await _capture(folder, "7-fiche-capitale")
	game.free()
	await process_frame
	var title = Title.instantiate()
	title.save_folder = saves
	title.valley_connection_path = saves.path_join("aucune-vallee.cfg")
	root.add_child(title)
	await _settle()
	await _capture(folder, "8-ecran-titre")
	title.free()
	await process_frame
	_finish("captures de l’écran Territoires épuré", ["territoires-epure"])


func _settle() -> void:
	for frame in 8:
		await process_frame
	await create_timer(0.4).timeout
