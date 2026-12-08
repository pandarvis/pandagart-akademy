extends "res://tests/support/ui_test.gd"

const Motion = preload("res://scripts/ui_motion.gd")
const Prefs = preload("res://scripts/presentation_preferences.gd")
const DisplaySettings = preload("res://scripts/display_settings.gd")
const Game = preload("res://main.tscn")
const Title = preload("res://titre.tscn")


func _run() -> void:
	var folder := _test_folder.path_join("partie")
	DirAccess.make_dir_recursive_absolute(folder)
	var path := DisplaySettings.path_in(folder)
	var legacy := ConfigFile.new()
	legacy.set_value("presentation", "mouvement_reduit", true)
	legacy.set_value("presentation", "vibrations", false)
	legacy.save(folder.path_join("presentation.cfg"))
	_expect(Prefs.new(path).reduce_motion and not Prefs.new(path).vibrations,
		"Reprise des deux préférences du prototype")
	var main := ConfigFile.new()
	main.set_value("affichage", "reduire_animations", false)
	main.set_value("affichage", "temoin", 17)
	main.save(path)
	Motion.set_platform_reader(func() -> String: return "iOS")
	Motion.set_system_preference_reader(func() -> int: return 0)
	var pulses: Array = []
	var driver := func(duration: int, strength: float) -> void: pulses.append([duration, strength])
	var game = _game(folder)
	_expect(not Motion.preferences.reduce_motion and not Motion.preferences.vibrations
		and Motion.preferences.photo and Motion.preferences.weather, "Priorité aux valeurs de main et défauts du premier lancement")
	game.navigate("chronique")
	_expect(game.shell.options.find_child("ReduireAnimations", true, false) == null,
		"La Chronique garde le journal et les objectifs")
	game.shell.settings_button.pressed.emit()
	var reduce := game.settings.find_child("ReduireAnimations", true, false) as CheckButton
	var vibrate := game.settings.find_child("VibrationsRecompenses", true, false) as CheckButton
	var photo := game.settings.find_child("ModePhotoCite", true, false) as CheckButton
	var weather := game.settings.find_child("MeteoCite", true, false) as CheckButton
	_expect(game.settings.is_open() and reduce != null and vibrate != null and photo != null and weather != null,
		"Les quatre interrupteurs sont accessibles depuis le bouton Réglages")
	if reduce == null or vibrate == null or photo == null or weather == null:
		game.free()
		await _finish("préférences de présentation", ["partie"])
		return
	_expect(not Motion.reward_pulse(driver), "La vibration respecte la préférence héritée")
	vibrate.button_pressed = true
	_expect(Motion.reward_pulse(driver) and not Motion.reward_pulse(driver) and pulses == [[32, 0.28]],
		"Deux récompenses simultanées produisent un seul signal léger")
	reduce.button_pressed = true
	Motion._last_reward_pulse = -1000
	_expect(not Motion.has_movement() and not Motion.reward_pulse(driver) and vibrate.disabled,
		"Réduire les animations coupe aussi les vibrations de récompense")
	# Écran Cité épuré : l’entrée du mode photo vit sous son interrupteur, plus dans le bandeau de la cité.
	var entry := game.settings.find_child("PrendrePhotoCite", true, false) as Button
	_expect(entry != null and entry.is_visible_in_tree() and entry.get_parent() == photo.get_parent()
		and entry.get_index() == photo.get_index() + 1, "« Prendre une photo de la cité » suit l’interrupteur du mode photo")
	_expect(game.find_child("OuvrirPhoto", true, false) == null, "Plus d’appareil photo dans le bandeau de la cité")
	photo.button_pressed = false
	weather.button_pressed = false
	_expect(not entry.is_visible_in_tree(), "Le bouton photo disparaît avec l’interrupteur")
	game.settings.close()
	game.navigate("cité")
	game.city.open_photo()
	_expect(game.city.photo == null and not Motion.preferences.weather, "La caméra reste fermée")
	game.free()
	main.load(path)
	_expect(main.get_value("affichage", "temoin") == 17, "Les autres clés de l’affichage sont conservées")
	var title = Title.instantiate()
	title.save_folder = folder
	title.news_settings_path = _test_folder.path_join("nouveautes.cfg")
	title.launch_mode = {"kind": "solo", "link": {}}
	root.add_child(title)
	for frame in 6:
		await process_frame
	var flight = title.get_node_or_null("SurvolCite")
	var camera: Node = flight.get_node_or_null("CameraGenerique") if flight != null else null
	_expect(camera != null and is_zero_approx(camera.get("elapsed"))
		and not flight.street_life_running() and not Motion.preferences.weather,
		"Le titre relit les préférences et garde le cadrage fixe en mouvement réduit")
	title.free()
	game = _game(folder)
	game.shell.settings_button.pressed.emit()
	photo = game.settings.find_child("ModePhotoCite", true, false)
	weather = game.settings.find_child("MeteoCite", true, false)
	vibrate = game.settings.find_child("VibrationsRecompenses", true, false)
	reduce = game.settings.find_child("ReduireAnimations", true, false)
	_expect(reduce.button_pressed and vibrate.button_pressed and not photo.button_pressed and not weather.button_pressed,
		"Les quatre valeurs sont restituées au lancement suivant")
	var stage = game.city.stage
	stage.climate.weather_override = "pluie"
	stage.climate.next_read = 0
	stage._sync_palette(true)
	_expect(stage.climate.rain == 0.0, "Les averses restent coupées après relancement")
	weather.button_pressed = true
	_expect(stage.climate.rain > 0.0, "Le retour de la météo réapplique immédiatement l'averse")
	photo.button_pressed = true
	reduce.button_pressed = false
	_expect(not vibrate.disabled, "Réactiver le mouvement rend les vibrations disponibles")
	entry = game.settings.find_child("PrendrePhotoCite", true, false)
	_expect(entry.is_visible_in_tree(), "Le bouton photo réapparaît sans rouvrir les Réglages")
	# Depuis un autre écran : les Réglages se ferment, la cité s’affiche et le mode photo s’ouvre.
	game.navigate("expéditions")
	entry.pressed.emit()
	_expect(not game.settings.visible and game.view == "cité" and game.city.photo != null,
		"« Prendre une photo de la cité » ouvre le mode photo sur la cité")
	if game.city.photo != null:
		game.city.photo.close()
	_expect(game.city.photo == null, "Le mode photo se referme")
	Motion.set_system_preference_reader(func() -> int: return 1)
	_expect(not Motion.reward_pulse(driver), "La préférence iOS prévaut")
	Motion.set_system_preference_reader(func() -> int: return 0)
	Motion.set_platform_reader(func() -> String: return "Windows")
	_expect(not Motion.reward_pulse(driver) and pulses.size() == 1, "Le poste de bureau reste sans vibration")
	game.free()
	Motion.set_system_preference_reader()
	Motion.set_platform_reader()
	await _finish("préférences de présentation et retours tactiles", ["partie"])


func _game(folder: String) -> Control:
	var game := Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	return game
