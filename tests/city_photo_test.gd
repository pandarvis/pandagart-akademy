extends "res://tests/ui_city_test.gd"
## Pilote graphique, deux arguments utilisateur : dossier des preuves et dossier temporaire des PNG exportés.

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.size() < 2:
		printerr("La vérification photo demande un pilote graphique et deux dossiers.")
		quit(2)
		return
	var proofs: String = args[0]
	var sequence: String = args[2] if args.size() > 2 and not args[2].begins_with("--") else ""
	DirAccess.make_dir_recursive_absolute(proofs)
	root.size = Vector2i(430, 932)
	root.content_scale_size = root.size
	Ui.Motion.set_system_preference_reader(func() -> int: return 1)
	var town := CityFixture.established(int(Time.get_unix_time_from_system()))
	CityFixture.develop(town)
	town.levels["academie"] = 5
	for site: String in CityDemo.BUILDING_PLAN:
		if town.lot_unlocked(site):
			town.lots[site] = CityDemo.BUILDING_PLAN[site]
			town.lot_levels[site] = 2
	var game = await _load_city(_test_folder.path_join("photo"), town)
	game.tutorial.skip()
	var stage = game.city.stage
	if stage.get("climate") != null:
		stage.climate.local_clock = func() -> Dictionary: return {"year":2026,"month":6,"day":21,"hour":18,"minute":30}
		stage.climate.weather_override = "clair"
		stage.climate.next_read = 0
		stage._sync_palette(true)
	stage.set_camera_view(Layout.ACADEMY + Vector3(0, 0, 1.8), 22)
	await _settled()
	var original := await _frame()
	# Écran Cité épuré : le mode photo s’ouvre depuis ⚙ → Affichage ; le focus revient sur ⚙.
	game.shell.settings_button.pressed.emit()
	var shoot := game.settings.find_child("PrendrePhotoCite", true, false) as Button
	game.settings.close()
	var entry: Button = game.shell.settings_button if shoot != null and shoot.visible else null
	if entry == null and "--reference" in args:
		_expect(original.save_png(proofs.path_join("photo-cite.png")) == OK, "Référence de la cité")
		await _record_gestures(sequence, null)
		game.free()
		await _finish("photo · référence", ["photo"])
		return
	_expect(entry != null, "Entrée du mode photo")
	if entry == null:
		quit(1)
		return
	var previous_center: Vector3 = stage.camera_offset()
	var previous_zoom: float = stage.camera.size
	entry.grab_focus()
	_open_photo(game)
	var photo = game.city.photo
	photo.photo_directory = args[1]
	await _settled()
	var framed := await _frame()
	_expect(framed.save_png(proofs.path_join("photo-cite.png")) == OK, "Vue du mode photo")
	_expect(_delta(original, framed, Rect2i(10, 4, 385, 82)) > 0.06, "Réserves masquées pour le cadrage")
	_touch(1, true, Vector2(200, 436))
	_drag(1, Vector2(255, 452), Vector2(55, 16))
	_touch(2, true, Vector2(320, 452))
	_drag(1, Vector2(225, 452), Vector2(-30, 0))
	_touch(1, false, Vector2(225, 452))
	_touch(2, false, Vector2(320, 452))
	_expect(stage.camera_offset().distance_to(previous_center) > 0.05, "Panoramique tactile")
	_expect(stage.camera.size < previous_zoom - 0.1, "Zoom par pincement")
	photo.shutter.pressed.emit()
	for i in 12:
		await process_frame
	_expect(FileAccess.file_exists(photo.last_path), "PNG exporté")
	if not FileAccess.file_exists(photo.last_path):
		game.free()
		quit(1)
		return
	var saved := Image.load_from_file(photo.last_path)
	photo.controls.hide()
	var clean := await _frame()
	_expect(saved.get_size() == Vector2i(430, 932), "Dimensions du PNG")
	_expect(_delta(saved, clean, Rect2i(0, 0, 430, 932)) < 0.01, "Le fichier correspond au viewport sans commandes")
	_expect(saved.save_png(proofs.path_join("photo-export.png")) == OK, "Copie du PNG exporté")
	photo.controls.show()
	photo.back.pressed.emit()
	await _settled()
	_expect(game.city.photo == null and root.gui_get_focus_owner() == entry, "Retour de la commande et du focus")
	_expect(stage.camera_offset().is_equal_approx(previous_center) and is_equal_approx(stage.camera.size, previous_zoom), "Retour du cadrage")
	var restored := await _frame()
	_expect(restored.save_png(proofs.path_join("photo-retour.png")) == OK, "Retour à la cité")
	_open_photo(game)
	game.city.photo.back.pressed.emit()
	_expect(game.city.photo == null and root.gui_get_focus_owner() == entry, "Annulation avant la prise de vue")
	await _record_gestures(sequence, game)
	if is_instance_valid(game.city.photo):
		game.city.photo.close()
	await _verify_weather_photo(game, args[1])
	game.free()
	await _finish("photo · cadrage, export et retour", ["photo"])


## Entrée du mode photo : ⚙, puis « Prendre une photo de la cité » (section Affichage).
func _open_photo(game: Control) -> void:
	game.shell.settings_button.pressed.emit()
	(game.settings.find_child("PrendrePhotoCite", true, false) as Button).pressed.emit()


func _verify_weather_photo(game: Control, directory: String) -> void:
	var stage = game.city.stage
	Ui.Motion.set_system_preference_reader(func() -> int: return 0)
	stage.climate.weather_override = "pluie"
	stage.climate.next_read = 0
	stage._sync_palette(true)
	_open_photo(game)
	var photo = game.city.photo
	photo.controls.hide()
	await _settled()
	# Figer l'heure et la rue pour mesurer uniquement les gouttes réellement dessinées.
	stage.set_process(false)
	var drops := stage.render_viewport().get_node("Precipitations") as ColorRect
	_expect(drops.is_visible_in_tree(), "Les précipitations sont présentes dans la vue photo")
	photo.photo_directory = directory
	await photo.take_photo()
	_expect(FileAccess.file_exists(photo.last_path), "Export du PNG sous la pluie")
	if not FileAccess.file_exists(photo.last_path):
		photo.close()
		return
	var rainy := Image.load_from_file(photo.last_path)
	photo.controls.hide()
	drops.hide()
	var without := await _frame()
	_expect(_delta(rainy, without, Rect2i(0, 0, 430, 932)) > 0.00008, "La photo contient les gouttes de pluie")
	photo.close()
	Ui.Motion.set_system_preference_reader()


func _settled() -> void:
	for i in 35:
		await process_frame


func _record_gestures(directory: String, game: Control) -> void:
	if directory.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(directory)
	var point := Vector2(197, 445)
	var other := Vector2(307, 440)
	for i in 72:
		if i == 8 and game != null:
			_open_photo(game)
		if i == 16:
			_touch(1, true, point)
		if i >= 17 and i < 29:
			var delta := Vector2(3.0, 0.8)
			point += delta
			_drag(1, point, delta)
		if i == 30:
			_touch(2, true, other)
		if i >= 31 and i < 46:
			point.x -= 2
			other.x += 1
			_drag(1, point, Vector2(-2, 0))
			_drag(2, other, Vector2(1, 0))
		if i == 46:
			_touch(1, false, point)
			_touch(2, false, other)
		if i == 55 and game != null:
			_touch(0, true, Vector2(200, 400))
			_touch(0, false, Vector2(200, 400))
		await process_frame
		await RenderingServer.frame_post_draw
		if i % 2 == 0:
			var image := root.get_texture().get_image()
			_expect(image.save_png(directory.path_join("%03d.png" % i)) == OK, "Trame photo")


func _frame() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _delta(left: Image, right: Image, area: Rect2i) -> float:
	var total := 0.0
	var count := 0
	for y in range(area.position.y, area.end.y, 3):
		for x in range(area.position.x, area.end.x, 3):
			var a := left.get_pixel(x, y)
			var b := right.get_pixel(x, y)
			total += absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)
			count += 3
	return total / count


func _touch(index: int, down: bool, pos: Vector2) -> void:
	var finger := InputEventScreenTouch.new()
	finger.index = index
	finger.pressed = down
	finger.position = pos
	root.push_input(finger, true)


func _drag(index: int, pos: Vector2, delta: Vector2) -> void:
	var gesture := InputEventScreenDrag.new()
	gesture.index = index
	gesture.position = pos
	gesture.relative = delta
	root.push_input(gesture, true)
