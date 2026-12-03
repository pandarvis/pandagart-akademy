extends "res://tests/ui_city_test.gd"
## 430 × 932. Lancer à 30 images/s ; une image conservée sur deux donne un GIF à 15 images/s.
var _images: String
var _frames: String


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or DisplayServer.get_name() == "headless":
		quit(2)
		return
	_images = args[0]
	_frames = args[1]
	DirAccess.make_dir_recursive_absolute(_images)
	root.size = Vector2i(430, 932)
	root.content_scale_size = root.size
	seed(417)
	Ui.Motion.set_system_preference_reader(func() -> int: return 0)
	var town = CityFixture.established(int(Time.get_unix_time_from_system()))
	town.levels["academie"] = 2
	Strategy.ensure(town)
	for resource: String in Strategy.HEROES["flamme"]["cost"]:
		town.resources[resource] = maxf(town.resources[resource], Strategy.HEROES["flamme"]["cost"][resource])
	town.strategy_data["heroes"]["runes"] = true
	town.strategy_data["units"]["garde"] = 9
	Strategy.select_hero(town, "runes")
	var game = await _load_city(_test_folder.path_join("atlas-heros"), town)
	game.tutorial.skip()
	game.navigate("territoires")
	game.submit_order(["guerre", "envoyer", "2:0", {"garde":7}])
	# Avancer la simulation réelle, et non le pion, à une fraction d’étape confirmée.
	game._advance_world(game.world.now + 1800)
	game.campaigns.sync_solo()
	game.campaigns.clear_view()
	game.map.selected_cell = ""
	game.render(false)
	var atlas = game.map.atlas
	atlas.focus_cell("0:0", Vector2(.37,.47))
	game.shell.refresh_live()
	var marches: Array = atlas.army_markers()
	_expect(marches.size() == 1 and marches[0]["cell"] == "0:0" and Strategy.army(game.world)["garde"] == 2,
		"Sept gardes réellement engagés vers le repaire, départ de la capitale")
	if marches.size() == 1 and marches[0].has("strength"):
		_expect(marches[0]["strength"] == 7 and marches[0]["fraction"] > 0.0 and marches[0]["fraction"] < 1.0,
			"Effectif et progression de la marche confirmés")
	await _ticks(10)
	var march_frame := func() -> void:
		game._advance_world(game.world.now + 120)
		game.campaigns.sync_solo()
		game.shell.refresh_live()
	await _capture_motion("atlas-marche", march_frame)
	_expect(atlas.army_markers().size() == 1 and atlas.army_markers()[0]["cell"] == "1:0",
		"La colonne a rejoint la seconde case après le temps de marche simulé")
	atlas.focus_cell("7:0", Vector2(.54,.54))
	await _ticks(4)
	await _capture_motion("atlas-riviere")
	if atlas.has_method("ambient_active"):
		Ui.Motion.set_power_saving_reader(func() -> bool: return true)
		game.shell.refresh_live()
		await _ticks(4)
		_expect(not atlas.ambient_active(), "Le mode économie met la carte au repos")
		Ui.Motion.set_power_saving_reader()
	game.navigate("cité")
	game.heroes._open_hero_gallery(false)
	game.heroes._open_hero_detail("flamme")
	await _ticks(10)
	await _capture_motion("heros-illustration")
	var illustration: Control = game.find_child("Illustration_flamme", true, false)
	if illustration != null and illustration.has_method("ambient_active"):
		Ui.Motion.set_system_preference_reader(func() -> int: return 1)
		await _ticks(5)
		_expect(not illustration.call("ambient_active") and is_zero_approx(illustration.get("_breath")),
			"Le mouvement réduit remet le portrait à sa pose fixe")
		Ui.Motion.set_system_preference_reader(func() -> int: return 0)
	game.heroes.close_hero_gallery()
	var expected := Strategy.hero_status(game.world, "flamme")
	var started: int = game.world.now
	var training := Strategy.train_hero(game.world, "flamme")
	_expect(training.get("ok",false) and int(training.get("due_at", 0)) == started + int(expected["seconds"]),
		"La formation de Maëlys respecte le prix et le délai du catalogue")
	print("Formation Maëlys : ", expected["seconds"], " s, prix ", Strategy.HEROES["flamme"]["cost"])
	if training.has("due_at"):
		game.render(true)
		var report: Dictionary = game._advance_world(training["due_at"])
		game._note_completion(report)
		game.render(true)
		_expect(is_instance_valid(game.heroes.arrival), "Arrivée confirmée après formation")
		if is_instance_valid(game.heroes.arrival):
			await _ticks(32)
			await _capture_motion("heros-arrivee")
	game.free()
	await _finish("atlas et illustrations · 430 × 932", ["atlas-heros"])


func _ticks(count: int) -> void:
	for i in count:
		await process_frame


func _capture_motion(id: String, advance := Callable()) -> void:
	var folder := _frames.path_join(id)
	DirAccess.make_dir_recursive_absolute(folder)
	for i in 78:
		if advance.is_valid() and i % 2 == 0:
			advance.call()
		await process_frame
		await RenderingServer.frame_post_draw
		if i % 2 != 0:
			continue
		var picture := root.get_texture().get_image()
		_expect(picture.get_size() == Vector2i(430,932) and picture.save_png(folder.path_join("%03d.png" % (i / 2))) == OK,
			"Trame " + id)
		if i == 30:
			_expect(picture.save_png(_images.path_join(id + ".png")) == OK, "Portrait " + id)
