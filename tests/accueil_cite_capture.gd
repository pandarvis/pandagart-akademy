extends "res://tests/support/ui_test.gd"
## Captures de l’accueil en fenêtre 400 × 868. Le seul argument est le dossier de sortie.

const Title = preload("res://titre.tscn")
const News = preload("res://scripts/whats_new.gd")
const Version = preload("res://scripts/app_version.gd")
const Demo = preload("res://scripts/city_demo.gd")
const Territory = preload("res://scripts/territory.gd")
const Motion = preload("res://scripts/ui_motion.gd")
const LINK := {"address": "127.0.0.1", "port": 1, "seat": 1, "code": "lanterne-une"}


func _run() -> void:
	var folder := _screenshot_dir()
	if folder.is_empty():
		quit(2)
		return
	root.size = Vector2i(400, 868)
	root.content_scale_size = root.size
	Motion.set_system_preference_reader(func() -> int: return 0)
	await process_frame
	var saves := _test_folder.path_join("accueil")
	DirAccess.make_dir_recursive_absolute(saves)
	var news := saves.path_join("nouveautes.cfg")
	News.new(news).remember(Version.marketing(), Version.build())
	var city := Demo.create_world(int(Time.get_unix_time_from_system()))
	var state := city.snapshot()
	state["levels"]["academie"] = 4
	for site: String in city.LOT_REQUIREMENTS:
		if int(city.LOT_REQUIREMENTS[site]) > 4:
			state["lots"][site] = ""
			state["lot_levels"].erase(site)
	var atlas := Territory.new_map(city.now, true)
	Territory.name_capital(atlas, "1", "Eresh")
	for shot: Array in [["jour", 13], ["nuit", 22], ["sans-cite", 13]]:
		var title = Title.instantiate()
		title.save_folder = saves
		title.news_settings_path = news
		title.launch_mode = {"kind": "sans_liaison", "link": {}} if shot[0] == "sans-cite" else {"kind": "vallee", "link": LINK}
		root.add_child(title)
		await process_frame
		var stage = title.get_node("SurvolCite")
		if shot[0] != "sans-cite":
			title._valley.set_process(false)
			title._valley.state = "connecting"
			title._valley._deliver(state, {}, atlas, {"finished": [], "rivals": []}, {})
			stage.complete_age_transition()
			_expect(stage.academy_level() == 4, "Le serveur fournit la cité de la capture")
		var hour: int = shot[1]
		stage.climate.local_clock = func() -> Dictionary:
			return {"year": 2026, "month": 12 if hour == 22 else 6, "day": 8, "hour": hour, "minute": 0}
		stage.climate.weather_override = "neige" if hour == 22 else "clair"
		stage.climate.next_read = 0
		stage._sync_palette(true)
		if hour == 22:
			_expect(stage.climate.night > 0.9 and stage.climate.snow > 0.5, "L’accueil reprend la nuit et la neige de la cité")
		else:
			_expect(stage.climate.night < 0.1 and is_zero_approx(stage.climate.snow), "L’accueil reprend le jour de la cité")
		var pose: Transform3D = stage.camera.global_transform
		await _capture(folder, shot[0])
		_expect(stage.camera.global_transform != pose and stage.street_life_running(),
			"Le survol et les habitants s’animent sur l’accueil")
		var picture := Image.load_from_file(folder.path_join(shot[0] + ".png"))
		_expect(picture != null and picture.get_size() == Vector2i(400, 868), "Capture portrait 400 × 868")
		title.free()
		await process_frame
	DirAccess.remove_absolute(saves.path_join("connexion-vallee.cfg"))
	DirAccess.remove_absolute(news)
	Motion.set_system_preference_reader()
	await _finish("accueil et cité", ["accueil"])
