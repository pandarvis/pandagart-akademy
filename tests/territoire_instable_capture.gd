extends "res://tests/support/ui_test.gd"
## Captures 430 × 932 d’une case instable (carte et fiche), pour la recette « Territoire ».
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/territoire_instable_capture.gd -- docs/captures/territoire-instable
## Sans dossier (ou en headless), rien n’est capturé.
## Cité de 12 habitants, Académie 1 : capacité ⌊12 / 2⌋ + 2 = 8 pour 9 cases tenues.

const Game = preload("res://main.tscn")
const Store = preload("res://scripts/world_store.gd")
const MapTest = preload("res://tests/ui_map_test.gd")


func _run() -> void:
	root.content_scale_size = Vector2i(430, 932)
	root.size = Vector2i(430, 932)
	await process_frame
	var folder := _screenshot_dir()
	var saves := _test_folder.path_join("territoire-instable")
	_expect(Store.new(saves).save(MapTest.unstable_city(int(Time.get_unix_time_from_system()))),
		"Sauvegarde de la cité trop étendue")
	var game = Game.instantiate()
	game.save_folder = saves
	root.add_child(game)
	game.set_process(false)
	game.safe_insets = Vector4i(0, 59, 0, 34)
	game.shell.fit_safe_area()
	game.navigate("territoires")
	game.render(true)
	await process_frame
	game.map.atlas.focus_cell("2:-1", Vector2(0.50, 0.52))
	await _capture(folder, "1-carte-case-instable")
	game.map.focus_cell_details("3:-1")
	await _capture(folder, "2-fiche-case-instable")
	_press(game, "Fermer")
	game.map.focus_cell_details("3:0")
	await _capture(folder, "3-rattachement-au-dela-de-la-capacite")
	game.free()
	await process_frame
	_finish("captures du territoire instable", ["territoire-instable"])
