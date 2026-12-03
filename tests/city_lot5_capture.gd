extends "res://tests/ui_city_test.gd"
## Recette du lot 5 de la Ville v2 (rue vivante : habitants, métiers animés, champs et serres). Captures
## 430 × 932 et photogrammes des GIF rangés dans le dossier passé en argument :
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/city_lot5_capture.gd -- docs/ville-v2/lot-5
## Les photogrammes vont dans <dossier>/images/<sequence>/ ; ffmpeg en tire les GIF (voir le README du lot).
## Sans dossier (ou en headless), le script rejoue seulement les contrôles du lot 5 (aussi joués par ui_city_test).

const CityDemo5 = preload("res://scripts/city_demo.gd")
## Photogrammes par seconde d’ambiance des séquences.
const FPS := 15.0


func _run() -> void:
	var folder := _screenshot_dir()
	await _verify_lot5(folder)
	if not folder.is_empty():
		await _sequences(folder)
	_finish("recette du lot 5 de la ville v2", LOT5_FOLDERS + ["lot5-sequences", "lot5-cultures"])


## Trois séquences : la rue de Bourg III (charrette, passants, scie), la forge en activité et le quartier
## des Cultures (cycle des champs, en accéléré).
func _sequences(folder: String) -> void:
	root.size = Vector2i(430, 932)
	root.content_scale_size = Vector2i(430, 932)
	Ui.Motion.set_reduce_motion_reader(func() -> bool: return false)
	# Captures animées même si le PC demande moins d’animations : préférence du système simulée « animer ».
	Ui.Motion.set_system_preference_reader(func() -> int: return 0)
	Ui.Motion.set_power_saving_reader(func() -> bool: return false)
	var city := lot5_world(int(Time.get_unix_time_from_system()))
	var game = await _load_city(_test_folder.path_join("lot5-sequences"), city)
	var stage = game.city.stage
	stage.flush_builds()
	await process_frame
	stage.set_process(false)
	var life = stage.life_layer()
	# Comme la maquette : caméra fixe sur la traverse de la Futaie, au moment où la charrette la traverse.
	var street := Vector2(0.4, 5.3)
	var start := 0.0
	for k in 3000:
		if life.spot("Charrette", k * 0.1).distance_to(street + Vector2(-2.6, 0)) < 0.35:
			start = k * 0.1
			break
	stage.set_camera_view(Vector3(street.x, 0, street.y + 0.3), 15.0)
	for i in 105:
		stage.ambience_clock = start + i / FPS
		stage.sample_ambience()
		await _frame(folder.path_join("images/rue-vivante"), "%03d" % i)
	# La charrette de la scierie vers les fours des Forges, caméra qui la suit.
	for i in 60:
		stage.ambience_clock = 9.0 + i / FPS
		var follow: Vector2 = life.spot("Charrette", stage.ambience_clock)
		stage.set_camera_view(Vector3(follow.x, 0, follow.y + 0.6), 15.0)
		stage.sample_ambience()
		await _frame(folder.path_join("images/charrette"), "%03d" % i)
	# Forge en activité : le marteau tombe, les étincelles jaillissent.
	var anvil: Vector3 = Layout.SITES["remparts"]["position"]
	stage.set_camera_view(anvil + Vector3(0.2, 0, 0.9), 6.0)
	for i in 45:
		stage.ambience_clock = 20.0 + i / FPS
		stage.sample_ambience()
		await _frame(folder.path_join("images/forge-en-activite"), "%03d" % i)
	game.free()
	# Quartier des Cultures : cité V, les champs poussent et se récoltent à rythmes décalés.
	var grand := CityDemo5.create_world(int(Time.get_unix_time_from_system()))
	game = await _load_city(_test_folder.path_join("lot5-cultures"), grand)
	stage = game.city.stage
	stage.flush_builds()
	await process_frame
	stage.set_process(false)
	stage.set_camera_view(Vector3(-10.5, 0, -23.5), 30.0)
	for i in 90:
		# Douze secondes de film pour un cycle complet de 48 secondes des champs.
		stage.ambience_clock = 2.0 + i * 48.0 / 90.0
		stage.sample_ambience()
		await _frame(folder.path_join("images/quartier-cultures"), "%03d" % i)
	stage.set_camera_view(Vector3(-13.0, 0, -22.0), 13.0)
	stage.ambience_clock = 14.0
	stage.sample_ambience()
	await _capture(folder, "cultures-verrieres")
	stage.show_plan()
	stage.settle_camera()
	stage.sample_ambience()
	await _capture(folder, "grande-cite-plan")
	game.free()
	Ui.Motion.set_power_saving_reader(Callable())
	Ui.Motion.set_reduce_motion_reader(Callable())
	Ui.Motion.set_system_preference_reader(Callable())


func _frame(folder: String, name: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	await process_frame
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	_expect(picture != null and picture.save_png(folder.path_join(name + ".png")) == OK, "Photogramme " + name)
