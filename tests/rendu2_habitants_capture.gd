extends "res://tests/rendu_capture.gd"
## Deux dossiers de sortie absolus puis « avant » ou « apres ». Même partie et même caméra.
const FPS := 15.0
const FRAMES := 36

var local_date := {"year": 2026, "month": 6, "day": 10, "hour": 14, "minute": 0}


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3 or DisplayServer.get_name() == "headless":
		quit(2)
		return
	images = args[0]
	frames = args[1]
	DirAccess.make_dir_recursive_absolute(images)
	root.size = Vector2i(430, 932)
	root.content_scale_size = root.size
	Ui.Motion.set_reduce_motion_reader(func() -> bool: return false)
	Ui.Motion.set_system_preference_reader(func() -> int: return 0)
	Ui.Motion.set_power_saving_reader(func() -> bool: return false)
	News.new().remember(Version.marketing(), Version.build())
	var city := lot5_world(int(Time.get_unix_time_from_system()))
	city.mages = mini(3, city.mage_capacity())
	var game = await _load_city(_test_folder.path_join("habitants"), city)
	game.tutorial.skip()
	var stage = game.city.stage
	stage.flush_builds()
	await _ticks(25)
	stage.set_process(false)
	var life = stage.life_layer()
	_expect(life.count_of("charrette") == 1 and life.count_of("eleve") > 0, "Charrette et élèves sur le parvis")
	var worker := ""
	for actor in life.walkers:
		if actor.kind == "ouvrier":
			worker = str(actor.node.name)
			break
	print("Population ", life.population, " · ", life.walkers.size(), " passants · métiers ", life.destinations, " · premier ouvrier ", worker)
	var cart_start := _nearest_time(life, "Charrette", Vector2(0, 5.3))
	var work_start := _nearest_time(life, worker, Vector2(0, 4))
	var student_start := _nearest_time(life, "Eleve0", Vector2(-1.25, Layout.PLAZA.z + 0.28))
	for shot: Array in [
		["eleves-chat", "Eleve0", student_start, 6, "clair"],
		["metier-chien", worker, work_start, 6, "clair"],
		["marchand", "Charrette", cart_start, 6, "clair"],
		["parapluies", worker, work_start, 6, "pluie"],
		["bonnets", worker, work_start, 1, "neige"]]:
		local_date.month = shot[3]
		stage.climate.local_clock = func() -> Dictionary: return local_date
		stage.climate.weather_override = shot[4]
		stage.climate.next_read = 0
		stage._sync_palette(true)
		await _street_clip(stage, shot[0], shot[1], shot[2])
		if args[2] == "apres":
			var count := 0
			for batch in life._weather_batches:
				count += batch.multimesh.visible_instance_count
			_expect(count == (0 if shot[4] == "clair" else life.visible_walkers), "Accessoires actifs selon la météo")
	if args[2] == "apres":
		var roles := {}
		for actor in life.walkers:
			roles[actor.style] = true
		for role: String in ["eleve", "marchand", "bois", "pierre", "jardin", "forge"]:
			_expect(roles.has(role), "Tenue du métier · " + role)
		_expect(life.walker_named("Eleve0").has_node("Chat") and life.walker_named(worker).has_node("Chien")
			and life.walker_named("Charrette").has_node("BulleEcus"), "Compagnons et bulle de commerce")
		Ui.Motion.set_reduce_motion_reader(func() -> bool: return true)
		stage.sample_ambience()
		_expect(not life.visible and not stage.street_life_running(), "Réduction des animations")
		Ui.Motion.set_reduce_motion_reader(func() -> bool: return false)
		Ui.Motion.set_power_saving_reader(func() -> bool: return true)
		stage.sample_ambience()
		_expect(not life.visible and not stage.street_life_running(), "Économie d’énergie")
		Ui.Motion.set_power_saving_reader(func() -> bool: return false)
		stage.show_plan()
		stage.settle_camera()
		stage.sample_ambience()
		_expect(not life.visible, "Vue du plan au repos")
	game.free()
	await _finish("habitants et météo de la rue", ["habitants"])


func _nearest_time(life, label: String, target: Vector2) -> float:
	var best := INF
	var at := 0.0
	for i in 2000:
		var t := i * 0.1
		var point: Vector2 = life.spot(label, t)
		var d := point.distance_squared_to(target)
		if d < best:
			at = t
			best = d
	return at


func _street_clip(stage, id: String, label: String, start: float) -> void:
	var folder := frames.path_join(id)
	DirAccess.make_dir_recursive_absolute(folder)
	var life = stage.life_layer()
	var center: Vector2 = life.spot(label, start + FRAMES * 0.5 / FPS)
	stage.set_camera_view(Vector3(center.x, 0, center.y), stage.MIN_ZOOM)
	for i in FRAMES:
		stage.ambience_clock = start + i / FPS
		stage.sample_ambience()
		await process_frame
		await RenderingServer.frame_post_draw
		var path := folder.path_join("%03d.png" % i)
		_save_frame(path)
		if i == FRAMES / 2:
			_save_frame(images.path_join(id + ".png"))
			var actor: Node3D = life.walker_named(label)
			_expect(actor.visible and life.visible_walkers > 0, "Passant cadré · " + id)
			print(id, " · t ", start, " · centre ", center, " · ", life.visible_walkers, " passants dans le cadre")
