extends "res://tests/ui_city_test.gd"
## Capture comparative à 30 images/s. Le second dossier reçoit les trames temporaires des GIF.
const Title = preload("res://titre.tscn")
const Daily = preload("res://scripts/daily_goals.gd")
const Version = preload("res://scripts/app_version.gd")
const News = preload("res://scripts/whats_new.gd")

var images: String
var frames: String


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or DisplayServer.get_name() == "headless":
		printerr("Deux dossiers et un pilote graphique sont nécessaires.")
		quit(2)
		return
	images = args[0]
	frames = args[1]
	for folder in [images, frames]:
		DirAccess.make_dir_recursive_absolute(folder)
	root.size = Vector2i(430, 932)
	root.content_scale_size = root.size
	seed(417)
	Ui.Motion.set_system_preference_reader(func() -> int: return 0)
	News.new().remember(Version.marketing(), Version.build())
	var title = Title.instantiate()
	root.add_child(title)
	await _steady("titre")
	title.free()
	for age in [1, 3, 5]:
		var town = World.new(int(Time.get_unix_time_from_system()))
		if age > 1:
			CityFixture.develop(town)
			town.levels["academie"] = age
			for lot: String in CityDemo.BUILDING_PLAN:
				if town.lot_unlocked(lot):
					town.lots[lot] = CityDemo.BUILDING_PLAN[lot]
					town.lot_levels[lot] = 2
		var game = await _load_city(_test_folder.path_join("age-%d" % age), town)
		game.city.stage.reset_camera()
		await _steady("perron-%d" % age)
		game.city.stage.show_plan()
		game.city.stage.settle_camera()
		await _steady("plan-%d" % age)
		if age == 5:
			game.city.stage.set_camera_view(Layout.BRIDGE, 16.0)
			await _ticks(15)
			await _sequence("riviere", 32, 12)
		game.free()
	var town := CityFixture.established(int(Time.get_unix_time_from_system()))
	town.levels["academie"] = 2
	var game = await _load_city(_test_folder.path_join("parcours"), town)
	game.tutorial.skip()
	for good: String in ["bois", "pierre", "herbes", "cristaux", "ecus"]:
		game.world.resources[good] = float(game.world.storage_capacity(good))
	game.render(true)
	var stage = game.city.stage
	stage.set_camera_view(Layout.SITES["belvedere"]["position"] + Vector3(0, 0, 0.9), 13)
	game.world.academy_goals["cards"] = [
		{"id":"build", "progress":0.0, "claimed":false},
		{"id":"research", "progress":0.0, "claimed":false},
		{"id":"victory", "progress":0.0, "claimed":false}]
	game.render(true)
	game.goals.update_display()
	game.submit_order(["build", "belvedere", "marche"])
	game.goals.update_display()
	await _sequence("objectif", 24, 9)
	await _ticks(60)
	await _steady("chantier-lancement")
	var job: Dictionary = game.world.jobs.get("construction", {})
	if job.is_empty():
		printerr("Chantier de référence refusé")
		quit(2)
		return
	var report: Dictionary = game._advance_world(job["end"])
	game._note_completion(report)
	game.render(true)
	await _sequence("chantier-fin", 30, 7)
	game.navigate("chronique")
	game.goals.open_daily("build")
	await _steady("objectif-fiche")
	var saved: Dictionary = game.world.academy_goals
	var herbs_before := float(game.world.resources["herbes"])
	game.submit_order(["goal_claim", "build", str(saved["day"])])
	_expect(is_equal_approx(float(game.world.resources["herbes"]) - herbs_before, 10.0),
		"Le conseil crédite les dix herbes de la prime")
	await _sequence("gain", 15, 4)
	game.navigate("cité")
	stage.reset_camera()
	game.submit_order(["upgrade", "academie"])
	job = game.world.jobs.get("construction", {})
	if job.is_empty():
		printerr("Montée de l’Académie refusée")
		quit(2)
		return
	report = game._advance_world(job["end"])
	game._note_completion(report)
	game.render(true)
	await _sequence("passage-age", 80, 26)
	stage.complete_age_transition()
	game.heroes._open_hero_gallery(false)
	await _sequence("galerie-entree", 12, 2)
	await _steady("galerie")
	game.heroes._open_hero_detail("flamme")
	await _steady("fiche-heros")
	var formation := Strategy.hero_status(game.world, "flamme")
	var started: int = game.world.now
	var training := Strategy.train_hero(game.world, "flamme")
	_expect(training.get("ok", false) and int(training.get("due_at", 0)) == started + int(formation["seconds"]),
		"La formation utilise le délai du catalogue et la bibliothèque de cette cité")
	print("Formation Maëlys : ", formation["seconds"], " s, prix ", Strategy.HEROES["flamme"]["cost"])
	game.render(true)
	game.heroes.close_hero_gallery()
	if training.has("due_at"):
		report = game._advance_world(training["due_at"])
		game._note_completion(report)
		game.render(true)
		_expect(is_instance_valid(game.heroes.arrival), "Arrivée visible")
		await _sequence("arrivee-heros", 48, 23)
		if is_instance_valid(game.heroes.arrival):
			game.heroes.arrival.close()
		await _ticks(10)
	game.navigate("territoires")
	await _steady("carte")
	game.navigate("marché")
	game.goals.update_display()
	await _sequence("tiroir", 17, 4)
	await _steady("marche")
	game.navigate("chronique")
	await _steady("chronique")
	game.world.strategy_data["units"]["eclaireur"] = 8
	Strategy.select_hero(game.world, "flamme")
	var engaged := Strategy.start_battle(game.world, "tour", {"eclaireur":6})
	_expect(engaged.get("ok", false), "Armées engagées")
	game.navigate("expéditions")
	await _steady("combat-engagement")
	var battle := Strategy.battle(game.world)
	if not battle.is_empty():
		var start := int(battle["state"]["started_at"])
		var exchange_seconds := 0
		for seconds in range(1, Strategy.Battle.BASE_TURN_SECONDS + 1):
			Actions.advance(game.world, start + seconds)
			game.shell.refresh_live()
			if battle.get("log", []).any(func(e): return e.get("activated", false) and e.get("role") == "attacker"):
				exchange_seconds = seconds
				break
		_expect(not battle.has("report") and int(battle["state"]["forces"]["attacker"]["hero_activations"]) > 0,
			"Pouvoir de Maëlys pendant un combat en cours")
		var forces: Dictionary = Strategy.Battle.report(battle["state"])["forces"]
		_expect(int(forces["attacker"]["survivors"]) == 6 and int(forces["defender"]["survivors"]) == 4,
			"Le premier Brasier laisse les six éclaireurs et quatre adversaires debout")
		print("Échange à +", exchange_seconds, " s : ", battle.get("log", []), " · debout ",
			forces["attacker"]["survivors"], " / ", forces["defender"]["survivors"])
		await _sequence("combat", 35, 12)
	game.free()
	await _finish("parcours de capture du rendu", ["age-1", "age-3", "age-5", "parcours"])


func _ticks(count: int) -> void:
	for i in count:
		await process_frame


func _steady(id: String) -> void:
	await _ticks(35)
	await RenderingServer.frame_post_draw
	_save_frame(images.path_join(id + ".png"))


func _sequence(id: String, count: int, key: int) -> void:
	var folder := frames.path_join(id)
	DirAccess.make_dir_recursive_absolute(folder)
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw
		if i % 2 == 0:
			_save_frame(folder.path_join("%03d.png" % i))
		if i == key:
			_save_frame(images.path_join(id + ".png"))


func _save_frame(path: String) -> void:
	var picture := root.get_texture().get_image()
	_expect(picture.get_size() == Vector2i(430, 932) and picture.save_png(path) == OK, "Image " + path)
