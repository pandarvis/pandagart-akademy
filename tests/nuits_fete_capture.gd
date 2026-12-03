extends "res://tests/rendu_capture.gd"
## Prises dans la cité de jeu et dans sa caméra photo. Le témoin reçoit le même angle optique.
var civil := {"year":2026,"month":7,"day":12,"hour":23,"minute":15,"second":0}
var changed := false

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3:
		quit(2)
		return
	images = args[0]
	frames = args[1]
	changed = args[2] == "apres"
	for folder in [images, frames]:
		DirAccess.make_dir_recursive_absolute(folder)
	root.size = Vector2i(430,932)
	root.content_scale_size = root.size
	seed(417)
	Ui.Motion.set_system_preference_reader(func() -> int: return 0)
	Ui.Motion.preferences.photo = true
	News.new().remember(Version.marketing(), Version.build())
	var town := CityFixture.established(int(Time.get_unix_time_from_system()))
	town.levels["academie"] = 2
	var folder := _test_folder.path_join("veillee")
	var game = await _load_city(folder, town)
	game.tutorial.skip()
	for good: String in ["bois","pierre","herbes","cristaux","ecus"]:
		game.world.resources[good] = float(game.world.storage_capacity(good))
	game.render(true)
	var stage = game.city.stage
	_date(stage)
	stage.set_camera_view(Layout.ACADEMY + Vector3(0,0,1.0), 16.4)
	await _ticks(40)
	if changed:
		_expect(stage.festival.insects.visible and not stage.festival.celebrating() and stage.climate.aurora == 0, "Lucioles seules en été avant le passage")
	await _sequence("lucioles",32,16)
	await _sky(game,"constellations")
	game.submit_order(["upgrade","academie"])
	var job: Dictionary = game.world.jobs.get("construction", {})
	if job.is_empty():
		printerr("Académie refusée")
		quit(2)
		return
	var report: Dictionary = game._advance_world(job.end)
	game._note_completion(report)
	game.render(true)
	if changed:
		_expect(stage.festival.celebrating() and is_instance_valid(stage.festival.fireworks) and stage.climate.aurora > 0.9, "Feux, guirlandes et aurore au passage confirmé")
		_expect(root.get_node("AudioDirector")._last_effect_ms.has("carillon"),"Carillon joué sur le bus Effets")
	await _sequence("fete-age",78,30)
	await _sequence("feux-magiques",48,17)
	await _sky(game,"aurore")
	if changed:
		_expect(not stage.climate.confirm_age(2),"Même rang déjà annoncé")
		game.free()
		game = Game.instantiate()
		game.save_folder = folder
		root.add_child(game)
		game.set_process(false)
		await process_frame
		stage = game.city.stage
		_date(stage)
		_expect(not stage.festival.celebrating() and stage.climate.aurora > 0.9, "Réouverture le même soir sans reprise du cortège")
		civil.day += 1
		_date(stage)
		_expect(stage.climate.aurora == 0.0, "Extinction de l’aurore le lendemain")
		Ui.Motion.set_reduce_motion_reader(func() -> bool: return true)
		stage.sample_ambience()
		_expect(not stage.festival.insects.visible, "Lucioles arrêtées en mouvement réduit")
		Ui.Motion.set_reduce_motion_reader()
		Ui.Motion.set_power_saving_reader(func() -> bool: return true)
		stage.sample_ambience()
		_expect(not stage.festival.insects.visible, "Lucioles arrêtées en économie d’énergie")
		Ui.Motion.set_power_saving_reader()
		civil.day -= 1
		stage.climate.remember_city(folder, game.world.founded_at + 1)
		_date(stage)
		_expect(stage.climate.celebrated_rank == 0 and stage.climate.aurora == 0.0, "Fondation neuve dans le même emplacement")
	game.free()
	await _finish("prises nuits et fête", ["veillee"])

func _date(stage) -> void:
	stage.climate.local_clock = func() -> Dictionary: return civil
	stage.climate.weather_override = "clair"
	stage.climate.next_read = 0
	stage._sync_palette(true)

func _sky(game, id: String) -> void:
	var stage = game.city.stage
	game.city.open_photo()
	var photo = game.city.photo
	var button := photo.find_child("CadrerCiel",true,false) as Button
	if changed:
		_expect(button != null, "Commandes photo accessibles")
		button.button_pressed = true
	photo.controls.hide()
	var folder := frames.path_join(id)
	DirAccess.make_dir_recursive_absolute(folder)
	var pan := 0.0
	for i in 36:
		var step_pan := -0.003
		pan += step_pan
		if changed:
			stage.turn_sky_photo(Vector2(-step_pan * stage.size.x / 1.2,0))
		else:
			var at: Vector3 = stage.camera_offset() + Vector3.UP * 3.8
			var axis := Vector3(0.34,0.055,1).normalized().rotated(Vector3.UP,pan)
			stage.camera.projection = Camera3D.PROJECTION_PERSPECTIVE
			stage.camera.fov = 51.0
			stage.camera.position = at + axis * stage.camera.size * 0.5 / tan(deg_to_rad(51.0)*0.5)
			stage.camera.look_at(at)
			stage._apply_visibility()
		await process_frame
		await RenderingServer.frame_post_draw
		if i % 2 == 0:
			_save_frame(folder.path_join("%03d.png" % i))
		if i == 16:
			_save_frame(images.path_join(id + ".png"))
	stage.camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	photo.close()
	await _ticks(2)
