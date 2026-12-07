extends "res://tests/support/ui_test.gd"
## Fenêtre portrait 400 × 868, avec les marges iPhone.

const Game = preload("res://main.tscn")
const Store = preload("res://scripts/world_store.gd")
const Fixture = preload("res://tests/support/city_fixture.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const Blockades = preload("res://scripts/blockades.gd")


func _run() -> void:
	root.content_scale_size = Vector2i(400, 868)
	root.size = Vector2i(400, 868)
	await process_frame
	var folder := _screenshot_dir()
	var saves := _test_folder.path_join("diplomatie")
	var city := Fixture.established(int(Time.get_unix_time_from_system()) - 60)
	city.strategy_data["premiere_lanterne"] = {"phase": "done", "skipped": true, "visits": {}}
	_expect(Store.new(saves).save(city), "Sauvegarde de la cité")
	var game = Game.instantiate()
	game.save_folder = saves
	root.add_child(game)
	game.set_process(false)
	game.safe_insets = Vector4i(0, 59, 0, 34)
	game.shell.fit_safe_area()
	var atlas: Dictionary = game.territory_map()
	var capital: String = atlas["kingdoms"].keys()[0]
	Diplomacy.declare(atlas, "1", capital, game.world.now - 5 * 3600)
	if game.shell.TABS.has("diplomatie"):
		game.world.resources["ecus"] = 4500.0
		var others: Array = atlas["kingdoms"].keys()
		Diplomacy.declare(atlas, others[1], others[2], game.world.now - 24 * 3600)
		var home: String = atlas["seats"]["1"]["capital"]
		var post := Blockades.add(atlas, home, {"owner": "1", "home_city": home, "units": {"garde": 20}},
			"post", game.world.now - 4 * 3600)
		post["enabled"] = true
		post["paid"] = true
		game.diplomacy.local_clock = func() -> Dictionary: return {"hour": 12}
		game.navigate("diplomatie")
		await process_frame
		await process_frame
		var scale := root.get_final_transform().get_scale()
		for control: Button in game.shell._tab_buttons.values():
			_expect((control.size * scale).x >= 43.9 and (control.size * scale).y >= 43.9,
				"Cible du dock de 44 points · " + control.text)
		for control: Button in game.shell.options.find_children("*", "Button", true, false):
			_expect((control.size * scale).x >= 43.9 and (control.size * scale).y >= 43.9,
				"Cible de la liste de 44 points · " + control.text)
		await _capture(folder, "1-relations")
		game.shell.scroll.scroll_vertical = 100000
		await _capture(folder, "2-guerres")
		game.diplomacy.local_clock = func() -> Dictionary: return {"hour": 23}
		game.diplomacy.open({"nation": capital})
		game.diplomacy.subsidy_open = true
		game.render(true)
		await _capture(folder, "3-subsides-nuit")
	else:
		game.navigate("territoires")
		game.map.select_cell(capital)
		await _capture(folder, "1-relations")
		game.shell.scroll.scroll_vertical = 100000
		await _capture(folder, "2-guerres-et-actions")
	game.free()
	await process_frame
	_finish("captures de la Diplomatie", ["diplomatie"])
