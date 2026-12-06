extends "res://tests/support/ui_test.gd"
## Recette Population P1, en 430 × 932. Le premier argument indique le dossier des PNG.

const Game = preload("res://main.tscn")
const Store = preload("res://scripts/world_store.gd")
const Map = preload("res://scripts/territory_map.gd")
const Territory = preload("res://scripts/territory.gd")


func _run() -> void:
	root.content_scale_size = Vector2i(430, 932)
	root.size = Vector2i(430, 932)
	await process_frame
	var folder := _screenshot_dir()
	if folder.is_empty():
		_expect(false, "La recette demande une fenêtre et un dossier de captures.")
		_finish("Population P1", [])
		return
	var saves := _test_folder.path_join("population-reelle")
	var store := Store.new(saves)
	var city := store.load_world(int(Time.get_unix_time_from_system()))
	_expect(store.save(city), "Sauvegarde de la cité de départ")
	var game := Game.instantiate()
	game.save_folder = saves
	root.add_child(game)
	game.set_process(false)
	game.safe_insets = Vector4i(0, 59, 0, 34)
	game.shell.fit_safe_area()
	game.render(true)
	await process_frame
	await process_frame
	game.render(true)
	await _capture(folder, "01-bandeau")

	game.world.levels["serre"] = 1
	_expect(game.world.assign_workers("serre", 1_000), "La serre accueille 1 000 travailleurs")
	game.render(true)
	game.city.visit_site("serre")
	await _capture(folder, "02-atelier")

	game.navigate("territoires")
	var atlas: Dictionary = game.territory_map()
	var farm: String = Map.capitals(Map.profile_of(atlas))["1"][2]
	_expect(Territory.deposit(game.world, farm)["slots"] == 3_000, "Le gisement offre 3 000 postes")
	game.map.focus_cell_details(farm)
	await _capture(folder, "03-gisement")
	game.free()
	await process_frame
	_finish("captures Population P1", ["population-reelle"])
