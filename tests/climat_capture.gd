extends "res://tests/rendu_capture.gd"
## Même scène et mêmes cadrages sur les deux révisions. Le témoin main ignore la date de démonstration.

var local_date := {"year": 2026, "month": 6, "day": 21, "hour": 12, "minute": 0}
var prototype := false


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3 or DisplayServer.get_name() == "headless":
		quit(2)
		return
	images = args[0]
	frames = args[1]
	prototype = args[2] == "apres"
	for folder in [images, frames]:
		DirAccess.make_dir_recursive_absolute(folder)
	root.size = Vector2i(430, 932)
	root.content_scale_size = root.size
	seed(417)
	Ui.Motion.set_system_preference_reader(func() -> int: return 0)
	News.new().remember(Version.marketing(), Version.build())
	var game = await _load_city(_test_folder.path_join("hameau"), World.new(int(Time.get_unix_time_from_system())))
	game.tutorial.skip()
	var stage = game.city.stage
	stage.set_camera_view(Layout.ACADEMY + Vector3(0, 0, 1.0), 16.4)
	await _ticks(40)
	for shot: Array in [["aube", 6.25], ["midi", 13.0], ["couchant", 18.5], ["nuit", 23.0]]:
		_date(stage, 6, shot[1], "clair")
		await _steady(shot[0])
	var sequence := frames.path_join("cycle-lumiere")
	DirAccess.make_dir_recursive_absolute(sequence)
	for i in 72:
		_date(stage, 6, lerpf(4.5, 23.0, i / 71.0), "clair")
		await process_frame
		await RenderingServer.frame_post_draw
		if i % 2 == 0:
			_save_frame(sequence.path_join("%03d.png" % i))
	game.free()
	var city = World.new(int(Time.get_unix_time_from_system()))
	CityFixture.develop(city)
	city.levels["academie"] = 5
	for lot: String in CityDemo.BUILDING_PLAN:
		if city.lot_unlocked(lot):
			city.lots[lot] = CityDemo.BUILDING_PLAN[lot]
			city.lot_levels[lot] = 2
	game = await _load_city(_test_folder.path_join("ville"), city)
	game.tutorial.skip()
	stage = game.city.stage
	stage.set_camera_view(Layout.BRIDGE + Vector3(-1.0, 0, 0.0), 16.4)
	await _ticks(40)
	_date(stage, 5, 6.4, "clair")
	await _sequence("brume-riviere", 36, 16)
	_date(stage, 5, 14.1, "pluie")
	await _sequence("pluie", 36, 16)
	stage.set_camera_view(Layout.ACADEMY + Vector3(0.7, 0, 1.7), 23.6)
	await _ticks(30)
	_date(stage, 1, 13.0, "neige")
	await _sequence("hiver", 36, 16)
	_date(stage, 10, 15.0, "clair")
	await _sequence("automne", 36, 16)
	if prototype:
		Ui.Motion.set_reduce_motion_reader(func() -> bool: return true)
		_date(stage, 1, 13.0, "neige")
		stage.sample_ambience()
		var frozen: float = stage.ambience_clock
		await _ticks(12)
		_expect(not stage._viewport.get_node("Precipitations").visible and stage.ambience_clock == frozen
			and stage.climate.snow > 0.99 and not stage.wants_frames(),
			"Les toits restent enneigés au repos et les flocons s’arrêtent")
		Ui.Motion.set_reduce_motion_reader()
		var preferences = stage.Ui.Motion.preferences
		preferences.weather = false
		_date(stage, 1, 23.0, "neige")
		_expect(stage.climate.snow == 0.0 and stage.climate.night > 0.99 and stage.climate.particles == 0,
			"Météo désactivée : toits dégagés et lumière de nuit")
		_date(stage, 10, 6.25, "pluie")
		_expect(stage.climate.autumn == 0.0 and stage.climate.rain == 0.0 and stage.climate.mist == 0.0
			and not stage._streets.morning_mist.visible, "Météo désactivée : ciel clair, prés et rivière dégagée")
		preferences.weather = true
	game.free()
	await _finish("climat comparé", ["hameau", "ville"])


func _date(stage, month: int, hour: float, weather: String) -> void:
	if not prototype:
		return
	var minute := roundi(hour * 60.0)
	local_date.month = month
	local_date.hour = minute / 60
	local_date.minute = minute % 60
	stage.climate.local_clock = func() -> Dictionary: return local_date
	stage.climate.weather_override = weather
	stage.climate.next_read = 0
	stage._sync_palette(true)
