extends "res://tests/support/ui_test.gd"
## Démarrage — écran de chargement (scripts/boot/loading_screen.gd) : la progression atteint 100 % et
## passe à la suite, une nouvelle partie et une partie en vallée se chargent, la cité préparée est
## celle de la partie, et aucun réchauffage n’est relancé après l’entrée dans le jeu.

const Loading = preload("res://chargement.tscn")
const LoadingScreen = preload("res://scripts/boot/loading_screen.gd")
const Preparation = preload("res://scripts/boot/boot_preparation.gd")
const Store = preload("res://scripts/world_store.gd")
const World = preload("res://scripts/world.gd")
const Demo = preload("res://scripts/city_demo.gd")
const Session = preload("res://scripts/valley_session.gd")
const WhatsNew = preload("res://scripts/whats_new.gd")
const AppVersion = preload("res://scripts/app_version.gd")
const Topography = preload("res://scripts/atlas_topography.gd")
const DisplaySettings = preload("res://scripts/display_settings.gd")
const Motion = preload("res://scripts/ui_motion.gd")
const TitleScreen = preload("res://scripts/tutorial/title_screen.gd")
const GameScript = preload("res://scripts/game.gd")

var _folder := ""
## Mode de lancement imposé aux scènes du lancement (scripts/valley_link.gd) ; vide : détection normale.
var _launch_mode: Dictionary = {}


func _run() -> void:
	_check_splash()
	root.size = Vector2i(430, 932)
	root.content_scale_size = root.size
	node_added.connect(_redirect)
	await _check_new_game()
	await _check_saved_city()
	await _check_valley()
	await _check_reduced_motion()
	node_added.disconnect(_redirect)
	DisplaySettings.release()
	Preparation.reset()
	await _finish("écran de chargement et préparation du démarrage", ["nouvelle", "partie", "vallee", "sobre"])


func _check_splash() -> void:
	const BOOT := "application/boot_splash/"
	var image_path: String = ProjectSettings.get_setting(BOOT + "image", "")
	var color: Color = ProjectSettings.get_setting(BOOT + "bg_color")
	_expect(ProjectSettings.get_setting(BOOT + "show_image") and image_path.begins_with("res://assets/demarrage/"),
		"Godot affiche le visuel Pandagart au démarrage")
	_expect(ProjectSettings.get_setting(BOOT + "stretch_mode") == 1,
		"Godot centre le visuel et conserve ses proportions")
	_expect(color.is_equal_approx(LoadingScreen.BG)
		and color.is_equal_approx(ProjectSettings.get_setting("rendering/environment/defaults/default_clear_color")),
		"Le fond nuit est commun au démarrage, au rendu et au chargement")
	if image_path.ends_with(".png") and FileAccess.file_exists(image_path):
		var picture := Image.load_from_file(image_path)
		_expect(picture != null and picture.get_width() >= 1290
			and picture.get_width() * 932 == picture.get_height() * 430,
			"Le fichier de démarrage est un PNG portrait au format du jeu, au moins à 3×")
		if picture != null and not picture.is_empty():
			var corner := picture.get_size() - Vector2i.ONE
			for pixel: Vector2i in [Vector2i.ZERO, Vector2i(corner.x, 0), Vector2i(0, corner.y), corner]:
				_expect(picture.get_pixelv(pixel).is_equal_approx(color), "Le bord du PNG rejoint le fond nuit")
	else:
		_expect(false, "Le PNG de démarrage est lisible avant l’import des ressources")
	var presets := ConfigFile.new()
	var error := presets.load("res://export_presets.cfg")
	_expect(error == OK, "Les préréglages d’export sont lisibles")
	if error != OK:
		return
	for section: String in presets.get_sections():
		if presets.get_value(section, "platform", "") != "iOS":
			continue
		var options := section + ".options"
		_expect(presets.get_value(options, "storyboard/image_scale_mode", 0) == 2,
			"Le storyboard iOS adapte l’image sans rogner ni étirer")
		_expect(presets.get_value(options, "storyboard/use_custom_bg_color", false)
			and color.is_equal_approx(presets.get_value(options, "storyboard/custom_bg_color", Color.BLACK)),
			"Le storyboard iOS utilise le même fond nuit que Godot")
		for density: String in ["@2x", "@3x"]:
			var ios_image: String = presets.get_value(options, "storyboard/custom_image" + density, "")
			_expect(ios_image.is_empty() or ios_image == image_path,
				"Le storyboard iOS reprend le visuel de démarrage · " + density)
		return
	_expect(false, "Le préréglage d’export iOS existe")


## Chaque scène du lancement (chargement, titre, partie) lit le dossier du test, avant son _ready.
func _redirect(node: Node) -> void:
	if _folder.is_empty() or node.get_parent() != root:
		return
	if "save_folder" in node:
		node.set("save_folder", _folder)
	if "news_settings_path" in node:
		node.set("news_settings_path", _folder.path_join("nouveautes.cfg"))
	if "launch_mode" in node and not _launch_mode.is_empty():
		node.set("launch_mode", _launch_mode.duplicate(true))


func _prepare(name: String, rank: int) -> void:
	_folder = _test_folder.path_join(name)
	DirAccess.make_dir_recursive_absolute(_folder)
	WhatsNew.new(_folder.path_join("nouveautes.cfg")).remember(AppVersion.marketing(), AppVersion.build())
	if rank <= 0:
		return
	var now := int(Time.get_unix_time_from_system())
	var city := Demo.create_world(now - 600)
	var state := city.snapshot()
	state["levels"]["academie"] = rank
	for lot: String in World.LOT_REQUIREMENTS:
		if int(World.LOT_REQUIREMENTS[lot]) > rank:
			state["lots"][lot] = ""
	city.restore(state)
	city.now = now
	_expect(Store.new(_folder).save(city, now), "La partie de test est enregistrée · " + name)


## Lance l’écran de chargement jusqu’à la scène suivante ; renvoie le relevé de la progression.
func _launch(next := "res://titre.tscn") -> Dictionary:
	Preparation.reset()
	var loader: Control = Loading.instantiate()
	loader.next_scene = next
	root.add_child(loader)
	current_scene = loader
	var seen := {"monotonic": true, "glide_free": true, "complete": false, "at_finish": -1.0, "frames": 0}
	loader.finished.connect(func() -> void:
		seen["at_finish"] = loader.progress()
		seen["complete"] = loader.is_complete())
	var last := -1.0
	while is_instance_valid(loader) and seen["frames"] < 4000:
		await process_frame
		seen["frames"] += 1
		if not is_instance_valid(loader) or loader.is_queued_for_deletion():
			break
		var shown: float = loader.progress()
		if shown + 0.000001 < last:
			seen["monotonic"] = false
		if not is_equal_approx(shown, loader.target_progress()):
			seen["glide_free"] = false
		last = shown
		if next.is_empty() and loader.is_complete():
			seen["loader"] = loader
			break
	return seen


func _wait_for_game() -> Control:
	for frame in 600:
		await process_frame
		var scene := current_scene
		if scene != null and scene.get_script() == TitleScreen and is_instance_valid(scene.get("_enter")) \
				and (scene.get_node_or_null("SurvolCite") != null or scene.get("launch_mode").get("kind") != "solo") \
				and not scene.get("_opening"):
			(scene.get("_enter") as Button).pressed.emit()
		elif scene != null and scene.get_script() == GameScript and scene.get("_built"):
			await process_frame
			return scene
	return null


func _check_new_game() -> void:
	_prepare("nouvelle", 0)
	var seen := await _launch("")
	var loader: Control = seen.get("loader")
	_expect(seen["complete"] and is_equal_approx(seen["at_finish"], 1.0), "La progression atteint 100 % avant la suite")
	_expect(seen["monotonic"], "La barre ne recule jamais")
	var report := Preparation.last_report
	var steps: Dictionary = report.get("steps", {})
	var all_steps := true
	for step: Dictionary in LoadingScreen.STEPS:
		all_steps = all_steps and steps.has(step["id"])
	_expect(all_steps and float(report.get("total_ms", 0.0)) > 0.0, "Chaque étape du chargement est relevée")
	_expect(report.get("new_city") == true and Preparation.has_city_stage(),
		"Sans sauvegarde, la nouvelle cité est préparée")
	_expect(not FileAccess.file_exists(_folder.path_join("a.json")) and not FileAccess.file_exists(_folder.path_join("b.json")),
		"Le chargement n’écrit pas la sauvegarde")
	var prepared: Control = Preparation.borrow_city_stage(_folder)
	# La suite : l’écran titre, puis la partie qui reprend la cité préparée.
	loader.next_scene = "res://titre.tscn"
	loader._leave()
	var game := await _wait_for_game()
	_expect(game != null and game.city.stage == prepared and not game.store.read_only,
		"La nouvelle partie s’ouvre sur la cité préparée par le chargement")
	await _close(game)


func _check_saved_city() -> void:
	_prepare("partie", 4)
	var seen := await _launch()
	_expect(seen["complete"] and is_equal_approx(seen["at_finish"], 1.0), "Une partie enregistrée se charge jusqu’à 100 %")
	var prepared: Control = Preparation.borrow_city_stage(_folder)
	_expect(prepared != null and int(prepared.levels.get("academie", 0)) == 4, "La cité est préparée au niveau du joueur")
	var title := current_scene
	for frame in 30:
		if title != null and title.get_node_or_null("SurvolCite") != null:
			break
		await process_frame
		title = current_scene
	_expect(title != null and title.get_node_or_null("SurvolCite") == prepared,
		"L’écran titre survole la cité préparée au lieu d’en construire une autre")
	var painted := Topography.texture
	var game := await _wait_for_game()
	_expect(game != null and game.city.stage == prepared and prepared.camera_director.is_null(),
		"La partie reprend la cité du survol, caméra de la cité rendue")
	_expect(Preparation.sealed and Preparation.holder == null, "Les coulisses sont libérées à l’entrée dans le jeu")
	if game == null:
		return
	var warmups := Preparation.warmups
	var built: Dictionary = prepared.build_profile.duplicate()
	game.navigate("territoires")
	for frame in 4:
		await process_frame
	game.navigate("cité")
	for frame in 4:
		await process_frame
	game.world.levels["academie"] = 5
	game.render(true)
	for frame in 4:
		await process_frame
	_expect(Preparation.warmups == warmups and not Preparation.begin_warmup() and Preparation.warmups == warmups,
		"Aucun réchauffage n’est relancé après l’entrée dans le jeu")
	_expect(Topography.texture == painted and painted != null, "La carte réutilise le relief peint au chargement")
	_expect(game.city.stage == prepared and float(built.get("relief et bois", 0.0)) == float(prepared.build_profile.get("relief et bois", -1.0)),
		"La cité n’est pas reconstruite (carte, retour, passage d’âge)")
	var watch := root.get_node_or_null("ReleveDemarrage")
	var play: Dictionary = Preparation.last_report.get("jeu", {})
	_expect(watch != null and play.get("moments", {}).has("entree") and play["moments"].has("carte")
		and play["moments"].has("passage"), "Le relevé des premières secondes note l’entrée, la carte et le passage d’âge")
	await _close(game)


## Un seul monde : un iPhone relié ne relit pas son ancienne partie solo (aucune cité préparée ni
## survolée) ; le titre garde son illustration et la partie s’ouvre sur l’écran d’attente de la vallée.
func _check_valley() -> void:
	_prepare("vallee", 3)
	_launch_mode = {"kind": "vallee", "link": {"address": "127.0.0.1", "port": 1, "seat": 2, "code": "ville-deux"}}
	var seen := await _launch()
	_expect(seen["complete"], "Le chargement d’une partie en vallée va jusqu’au bout")
	_expect(not Preparation.has_city_stage() and Preparation.last_report.get("city_prepared") == false,
		"En vallée, l’ancienne partie solo n’est ni relue ni préparée")
	var title := current_scene
	_expect(title != null and title.get_node_or_null("SurvolCite") == null and title.get_node_or_null("IllustrationTitre").visible,
		"Le titre d’un iPhone relié garde son illustration, sans survol de partie locale")
	var game := await _wait_for_game()
	_expect(game != null and game.valley_only and game.valley_screen.waiting_visible() and game._valley.requested_seat() == 2,
		"La partie en vallée s’ouvre sur l’écran d’attente de sa cité")
	if game != null:
		game._valley.set_process(false)
	await _close(game)
	_launch_mode = {}


## « Réduire les animations » : la barre suit la progression réelle, sans glissement, jusqu’au bout.
func _check_reduced_motion() -> void:
	_prepare("sobre", 2)
	DisplaySettings.set_reduce_motion(DisplaySettings.path_in(_folder), true)
	var seen := await _launch("")
	_expect(seen["complete"] and is_equal_approx(seen["at_finish"], 1.0) and seen["glide_free"] and not Motion.has_movement(),
		"Mouvement réduit : la barre suit la progression sans glisser et atteint 100 %")
	var loader: Control = seen.get("loader")
	if is_instance_valid(loader):
		loader.queue_free()
	DisplaySettings.release()
	DirAccess.remove_absolute(DisplaySettings.path_in(_folder))
	await process_frame


func _close(game: Control) -> void:
	var watch := root.get_node_or_null("ReleveDemarrage")
	if watch != null:
		watch.free()
	if is_instance_valid(game):
		game.free()
	current_scene = null
	for file in [Session.SAVE_FILE, "nouveautes.cfg", "notifications.json"]:
		DirAccess.remove_absolute(_folder.path_join(file))
	await process_frame
