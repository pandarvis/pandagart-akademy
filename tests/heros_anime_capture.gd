extends "res://tests/ui_heroes_test.gd"
## Recette des illustrations anime des héros : galerie (y compris héros grisés), fiches illustrées,
## scènes d’arrivée, étapes de la quête d’Agathe et vignettes du combat. Captures 430 × 932 rangées
## dans le dossier passé en argument :
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/heros_anime_capture.gd -- <dossier>
## docs/captures/heros-anime garde une sélection de ces captures.
## Sans dossier (ou en headless), le script rejoue seulement les contrôles (aussi joués par ui_heroes_test).

const Actions = preload("res://scripts/city_actions.gd")
const Portraits = preload("res://scripts/hero_portraits.gd")


func _run() -> void:
	var screenshot_dir := _screenshot_dir()
	await _verify_touch_scrolling(_test_folder.path_join("heroes-touch"), screenshot_dir)
	await _verify_locked_heroes(_test_folder.path_join("heroes-locked"), screenshot_dir)
	await _capture_living(_test_folder.path_join("heroes-living"), screenshot_dir)
	await _verify_event_heroes(_test_folder.path_join("heroes-events"), screenshot_dir)
	await _verify_agathe_quest(_test_folder.path_join("heroes-quest"), screenshot_dir)
	await _capture_battle(_test_folder.path_join("heroes-battle"), screenshot_dir)
	_finish("captures des héros anime (galerie, fiches vivantes, arrivées, quête d’Agathe, combat)",
		["heroes-touch", "heroes-locked", "heroes-living", "heroes-events", "heroes-quest", "heroes-battle"])


## Fiches de trois héros formés, illustration vivante en cours (parallaxe, respiration, éclat du motif).
func _capture_living(folder: String, screenshot_dir: String) -> void:
	var city := CityFixture.established(int(Time.get_unix_time_from_system()))
	city.levels["academie"] = 5
	Strategy.ensure(city)
	city.strategy_data["heroes"] = {}
	for id: String in Catalog.HEROES:
		city.strategy_data["heroes"][id] = true
	city.strategy_data["selected_hero"] = "runes"
	_expect(Store.new(folder).save(city), "Vivantes · sauvegarde avec les douze héros formés")
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = PHONE
	root.content_scale_size = PHONE
	Ui.Motion.set_reduce_motion_reader(func() -> bool: return false)
	Ui.Motion.set_system_preference_reader(func() -> int: return 0)
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	game.simulated_safe_area = Rect2(Vector2(root.position) + Vector2(0, NOTCH),
		Vector2(PHONE.x, PHONE.y - NOTCH - HOME_INDICATOR))
	game._update_safe_area()
	_press_site(game, "academie")
	_press(game, "Héros")
	_press(game, "Ouvrir la galerie des héros")
	var gallery := game.find_child("GalerieHeros", true, false) as Control
	_expect(gallery != null, "Vivantes · la galerie s’ouvre")
	if gallery != null:
		await _settle()
		await _capture(screenshot_dir, "galerie-douze-heros")
		for id: String in ["runes", "givre", "ombre", "agathe"]:
			var card := gallery.find_child("Heros_" + id, true, false) as Button
			_expect(card != null, "Vivantes · la carte de %s est présente" % id)
			if card == null:
				continue
			card.pressed.emit()
			await _settle()
			var picture := gallery.find_child("Illustration_" + id, true, false) as Portraits.Illustration
			_expect(picture != null and picture.ambient_active(), "Vivantes · l’illustration de %s s’anime" % id)
			if picture == null:
				continue
			await create_timer(1.0).timeout
			var before := picture.source_rect()
			await create_timer(0.8).timeout
			_expect(not picture.source_rect().is_equal_approx(before),
				"Vivantes · le cadrage de %s respire autour du visage" % id)
			await _capture(screenshot_dir, "fiche-vivante-" + id)
			_press(gallery, "Retour")
			await _settle()
	Ui.Motion.set_reduce_motion_reader(Callable())
	Ui.Motion.set_system_preference_reader(Callable())
	game.free()
	root.content_scale_size = previous_canvas
	root.size = previous_size


## Bataille en cours menée par Maëlys : vignette du héros dans la fiche de combat.
func _capture_battle(folder: String, screenshot_dir: String) -> void:
	var geography: Variant = Map.new_games
	Map.new_games = Map.HISTORIC
	var city := CityFixture.established(int(Time.get_unix_time_from_system()) - 60)
	Strategy.ensure(city)
	city.strategy_data[World.FIRST_STEPS_KEY] = {"skipped": true}
	var price: Dictionary = Strategy.HEROES["flamme"]["cost"]
	for good: String in price:
		city.resources[good] = float(city.resources[good]) + float(price[good])
	_expect(Strategy.train_hero(city, "flamme").get("ok", false), "Combat · Maëlys entre en formation")
	var job: Dictionary = city.strategy_data["training"].back()
	job["due_at"] = int(job["started_at"]) + 1
	city.strategy_data["units"]["garde"] = 4
	_expect(Store.new(folder).save(city), "Combat · la cité et sa troupe sont sauvegardées")
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = PHONE
	root.content_scale_size = PHONE
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	game.simulated_safe_area = Rect2(Vector2(root.position) + Vector2(0, NOTCH),
		Vector2(PHONE.x, PHONE.y - NOTCH - HOME_INDICATOR))
	game._update_safe_area()
	for view in game.find_children("*", "Control", true, false):
		var script: Script = view.get_script()
		if script != null and script.resource_path.ends_with("/absence_report_view.gd") and view.visible:
			view.close()
	_expect(Strategy.selected_hero(game.world) == "flamme", "Combat · Maëlys dirige la troupe")
	_press(game, "Expéditions")
	_press(game, "Engager le combat")
	var battle := Strategy.battle(game.world)
	_expect(not battle.is_empty(), "Combat · la bataille démarre depuis les expéditions")
	if not battle.is_empty():
		Actions.advance(game.world, int(battle["state"]["started_at"]) + 2)
		game.shell.refresh_live()
	var portrait := game.find_child("Portrait_attacker", true, false) as TextureRect
	_expect(portrait != null and portrait.texture.resource_path.ends_with("/portraits/flamme.webp"),
		"Combat · la vignette anime de Maëlys mène la troupe")
	await _capture(screenshot_dir, "combat-vignettes")
	game.free()
	Map.new_games = geography
	root.content_scale_size = previous_canvas
	root.size = previous_size
