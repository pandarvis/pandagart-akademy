extends "res://tests/support/ui_test.gd"
## Lancement neuf, fermeture des nouveautés, puis ouverture des vantaux sur la fondation.
const Title = preload("res://titre.tscn")
const UiKit = preload("res://scripts/ui.gd")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or DisplayServer.get_name() == "headless":
		quit(2)
		return
	var frames := args[1].path_join("titre-portail")
	DirAccess.make_dir_recursive_absolute(args[0])
	DirAccess.make_dir_recursive_absolute(frames)
	root.size = Vector2i(430, 932)
	root.content_scale_size = root.size
	UiKit.Motion.set_system_preference_reader(func() -> int: return 0)
	var folder := _test_folder.path_join("portail")
	DirAccess.make_dir_recursive_absolute(folder)
	var title = Title.instantiate()
	title.save_folder = folder
	title.news_settings_path = folder.path_join("version.cfg")
	title.launch_mode = {"kind": "solo", "link": {}}
	root.add_child(title)
	for step in 18:
		await process_frame
	var card := title.find_child("QuoiDeNeuf", true, false) as AcceptDialog
	_expect(card != null and card.visible, "Première ouverture : les nouveautés restent disponibles")
	if card == null:
		quit(1)
		return
	await _capture(args[0], "titre-invitation")
	var player := root.get_node("AudioDirector").get_child(0) as AudioStreamPlayer
	_expect(player != null and player.playing and player.bus == &"Musique"
		and player.stream.resource_path == "res://assets/audio/musique/theme.ogg", "Le thème publié accompagne le titre")
	var seen := false
	card.get_ok_button().pressed.emit()
	for i in 145:
		await process_frame
		var flight = title.get_node_or_null("SurvolCite")
		if flight != null and not seen:
			seen = true
			flight.climate.local_clock = func() -> Dictionary: return {"year":2026, "month":6, "day":21, "hour":18, "minute":30}
			flight.climate.weather_override = "clair"
			flight.climate.next_read = 0
			flight._sync_palette(true)
		await RenderingServer.frame_post_draw
		if i % 2 == 0:
			_save(frames.path_join("%03d.png" % i))
		if i == 22:
			_save(args[0].path_join("titre-portail.png"))
		elif i == 132:
			_save(args[0].path_join("titre-sceau.png"))
	_expect(seen and title._enter.is_visible_in_tree() and not title._enter.disabled, "L’entrée est disponible")
	_expect(title.get_node_or_null("PortailVitrail") == null, "Les battants sont libérés après la révélation")
	_expect(not FileAccess.file_exists(folder.path_join("a.json")), "L'introduction ne crée pas de partie")
	title.free()
	UiKit.Motion.set_system_preference_reader(func() -> int: return 1)
	title = Title.instantiate()
	title.save_folder = folder
	title.news_settings_path = folder.path_join("version.cfg")
	title.launch_mode = {"kind": "solo", "link": {}}
	root.add_child(title)
	for step in 8:
		await process_frame
	var fixed = title.get_node_or_null("SurvolCite")
	var camera: Node = fixed.get_node_or_null("CameraGenerique") if fixed != null else null
	_expect(camera != null and is_zero_approx(camera.get("elapsed")) and title.get_node_or_null("PortailVitrail") == null,
		"En mouvement réduit, le survol garde un cadre fixe")
	title.free()
	UiKit.Motion.set_system_preference_reader()
	DirAccess.remove_absolute(folder.path_join("version.cfg"))
	await _finish("première ouverture, musique et mode réduit", ["portail"])


func _save(path: String) -> void:
	var picture := root.get_texture().get_image()
	_expect(picture.get_size() == Vector2i(430, 932) and picture.save_png(path) == OK, "Capture du titre")
