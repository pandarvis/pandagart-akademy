extends "res://tests/support/ui_test.gd"
## Captures 430 × 932 de la cité, des territoires et du marché, pour la recette « Sans Iris ».
## Deux parties : une cité neuve au début du parcours guidé, et une cité établie (parcours passé).
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/sans_iris_capture.gd -- docs/captures/sans-iris apres
## Le second argument préfixe les fichiers (« avant », « apres »). Sans dossier (ou en headless), rien n’est capturé.

const Game = preload("res://main.tscn")
const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const CityFixture = preload("res://tests/support/city_fixture.gd")

const TABS := {"cite": "cité", "territoires": "territoires"}


func _run() -> void:
	root.content_scale_size = Vector2i(430, 932)
	root.size = Vector2i(430, 932)
	await process_frame
	var folder := _screenshot_dir()
	var arguments := OS.get_cmdline_user_args()
	var prefix: String = arguments[1] if arguments.size() > 1 else "capture"
	var guided := World.new(int(Time.get_unix_time_from_system()))
	guided.strategy_data["premiere_lanterne"] = {"phase": "guided", "step": 0, "opening": true, "visits": {}}
	await _capture_city(folder, prefix, "guide", guided)
	var established := CityFixture.established(int(Time.get_unix_time_from_system()))
	established.strategy_data["premiere_lanterne"] = {"phase": "done", "skipped": true, "visits": {}}
	await _capture_city(folder, prefix, "etablie", established)
	_finish("captures sans Iris", ["guide", "etablie"])


func _capture_city(folder: String, prefix: String, scenario: String, world: World) -> void:
	_expect(Store.new(_test_folder.path_join(scenario)).save(world), "Sauvegarde · " + scenario)
	var game = Game.instantiate()
	game.save_folder = _test_folder.path_join(scenario)
	root.add_child(game)
	game.set_process(false)
	game.safe_insets = Vector4i(0, 59, 0, 34)
	game.shell.fit_safe_area()
	game.render(true)
	for tab: String in TABS:
		game.navigate(TABS[tab])
		game.render(true)
		await _capture(folder, "%s-%s-%s" % [prefix, tab, scenario])
	game.city.visit_site("porte")
	await _capture(folder, "%s-marche-%s" % [prefix, scenario])
	game.free()
	await process_frame
