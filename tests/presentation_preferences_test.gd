extends "res://tests/support/ui_test.gd"

const Motion = preload("res://scripts/ui_motion.gd")
const Prefs = preload("res://scripts/presentation_preferences.gd")
const Game = preload("res://main.tscn")
const Title = preload("res://titre.tscn")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_test_folder)
	var previous := Motion.Transition.preferences
	var path := _test_folder.path_join("preferences.cfg")
	Motion.Transition.preferences = Prefs.new(path)
	Motion.set_platform_reader(func() -> String: return "iOS")
	Motion.set_system_preference_reader(func() -> int: return 0)
	var pulses: Array = []
	var driver := func(duration: int, strength: float) -> void: pulses.append([duration, strength])
	_expect(Motion.reward_pulse(driver) and not Motion.reward_pulse(driver) and pulses == [[32, 0.28]],
		"Deux récompenses simultanées produisent un seul signal léger")
	var game = Game.instantiate()
	game.save_folder = _test_folder.path_join("partie")
	root.add_child(game)
	game.set_process(false)
	game.navigate("chronique")
	var reduce := game.find_child("ReduireAnimations", true, false) as CheckButton
	var vibrate := game.find_child("VibrationsRecompenses", true, false) as CheckButton
	_expect(reduce != null and vibrate != null, "Préférences disponibles dans la Chronique")
	if reduce != null and vibrate != null:
		vibrate.button_pressed = false
		Motion._last_reward_pulse = -1000
		_expect(not Motion.reward_pulse(driver) and not Prefs.new(path).vibrations, "Vibrations coupées et réglage sauvegardé")
		vibrate.button_pressed = true
		reduce.button_pressed = true
		_expect(Prefs.new(path).reduce_motion and not Motion.has_movement() and not Motion.reward_pulse(driver)
			and vibrate.disabled, "Réduire les animations coupe aussi les vibrations")
	game.free()
	var title = Title.instantiate()
	title.save_folder = _test_folder.path_join("titre")
	title.news_settings_path = _test_folder.path_join("nouveautes.cfg")
	title.valley_connection_path = _test_folder.path_join("vallee.cfg")
	root.add_child(title)
	for i in 6:
		await process_frame
	var flight = title.get_node_or_null("SurvolCite")
	_expect(flight != null and is_equal_approx(flight.elapsed, flight.TRAVEL), "Le titre fondateur offre un cadre fixe en réduit")
	_expect(not FileAccess.file_exists(title.save_folder.path_join("a.json")), "Un premier titre ne crée pas de partie")
	title.free()
	Motion.Transition.preferences.reduce_motion = false
	Motion.set_system_preference_reader(func() -> int: return 1)
	_expect(not Motion.reward_pulse(driver), "La préférence iOS prévaut")
	Motion.set_system_preference_reader(func() -> int: return 0)
	Motion.set_platform_reader(func() -> String: return "Windows")
	_expect(not Motion.reward_pulse(driver) and pulses.size() == 1, "Le poste de bureau reste sans vibration")
	Motion.Transition.preferences = previous
	Motion.set_system_preference_reader()
	Motion.set_platform_reader()
	DirAccess.remove_absolute(path)
	await _finish("préférences de présentation et retours tactiles", ["partie", "titre"])
