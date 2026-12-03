extends "res://tests/support/ui_test.gd"
## Même prise sur main et sur la version cinématique, puis ouverture des réglages par le bandeau.
const Title = preload("res://titre.tscn")
const Demo = preload("res://scripts/city_demo.gd")
const Store = preload("res://scripts/world_store.gd")
const News = preload("res://scripts/whats_new.gd")
const Version = preload("res://scripts/app_version.gd")
const Game = preload("res://main.tscn")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or DisplayServer.get_name() == "headless":
		quit(2)
		return
	var frame_dir := String(args[1]).path_join("titre-survol")
	DirAccess.make_dir_recursive_absolute(args[0])
	DirAccess.make_dir_recursive_absolute(frame_dir)
	root.size = Vector2i(430, 932)
	root.content_scale_size = root.size
	var folder := _test_folder.path_join("cine")
	var saved := Demo.create_world(int(Time.get_unix_time_from_system()))
	_expect(Store.new(folder).save(saved), "Sauvegarde de référence")
	var snapshot := FileAccess.get_sha256(folder.path_join("a.json"))
	var title = Title.instantiate()
	title.news_settings_path = folder.path_join("version.cfg")
	title.valley_connection_path = folder.path_join("vallee.cfg")
	News.new(title.news_settings_path).remember(Version.marketing(), Version.build())
	if "save_folder" in title:
		title.save_folder = folder
	root.add_child(title)
	var cadence := FileAccess.open(frame_dir.path_join("cadence.txt"), FileAccess.WRITE)
	cadence.store_line("10")
	cadence.close()
	var max_calls := 0
	for i in 285:
		await process_frame
		await RenderingServer.frame_post_draw
		if i % 3 == 0:
			_store(frame_dir.path_join("%03d.png" % i))
		var flight = title.get_node_or_null("SurvolCite")
		if flight != null:
			var rid: RID = flight.render_viewport().get_viewport_rid()
			var calls := 0
			for phase in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
				calls += RenderingServer.viewport_get_render_info(rid, phase, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			max_calls = maxi(max_calls, calls)
		if i == 76:
			_store(String(args[0]).path_join("titre-survol.png"))
		if i == 282:
			_store(String(args[0]).path_join("titre-arrivee.png"))
	var flight = title.get_node_or_null("SurvolCite")
	if "save_folder" in title:
		var reference = Store.new(folder).load_world(saved.now)
		_expect(flight != null and flight.levels == reference.levels and flight.lots == reference.lots
			and int(flight.levels["academie"]) == 5 and flight.lots["halles"] == "grenier",
			"Le générique représente la sauvegarde ouverte")
		print("Survol, pic des appels réels sur le trajet : ", max_calls)
	_expect(snapshot == FileAccess.get_sha256(folder.path_join("a.json"))
		and not FileAccess.file_exists(folder.path_join("b.json")), "Le survol laisse les slots intacts")
	title.free()
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	game.tutorial.skip()
	game.navigate("cité")
	game.shell.settings_button.pressed.emit()
	for i in 15:
		await process_frame
	var display: Control = game.settings.find_child("SectionAffichage", true, false)
	_expect(display != null and game.settings.is_open(), "La roue du bandeau ouvre les réglages")
	if display != null:
		game.settings.scroll.scroll_vertical = roundi(display.global_position.y - game.settings.body.global_position.y)
	await _capture(args[0], "reglages-tactiles")
	game.free()
	DirAccess.remove_absolute(folder.path_join("version.cfg"))
	await _finish("générique et réglages", ["cine"])


func _store(path: String) -> void:
	var picture := root.get_texture().get_image()
	_expect(picture.get_size() == Vector2i(430, 932) and picture.save_png(path) == OK, "Capture " + path)
