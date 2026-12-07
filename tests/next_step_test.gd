extends "res://tests/support/ui_test.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const Daily = preload("res://scripts/daily_goals.gd")
const Game = preload("res://main.tscn")
const Motion = preload("res://scripts/ui_motion.gd")
const Store = preload("res://scripts/world_store.gd")
const Format = preload("res://scripts/ui_format.gd")


func _run() -> void:
	var next_step := load("res://scripts/next_step.gd") as Script if ResourceLoader.exists("res://scripts/next_step.gd") else null
	if next_step == null:
		_expect(false, "Le conseiller de cité est disponible sans interface")
		quit(_failures)
		return
	var opening := World.new(1000)
	var opening_map := Territory.seat_view(Territory.map_state(opening), "1")
	var first: Dictionary = next_step.recommend(opening, opening_map, false,
		opening.food_balance_per_hour(), opening.worker_assignments())
	_expect(first.get("action") == "build" and first.get("target") == "futaie",
		"Sans Iris, le premier conseil ouvre la parcelle de la futaie")
	var world := CityFixture.established(1000)
	Strategy.ensure(world)
	var data := Territory.seat_view(Territory.map_state(world), "1")
	var advice: Dictionary = next_step.recommend(world, data, false, world.food_balance_per_hour(), world.worker_assignments())
	_expect(advice.get("action") == "upgrade" and advice.get("target") == "futaie",
		"Une cité sans chantier recommande l’amélioration utile la moins chère")

	world.strategy_data["heroes"]["flamme"] = true
	Strategy.select_hero(world, "flamme")
	world.strategy_data["units"]["garde"] = 20
	advice = next_step.recommend(world, data, false, world.food_balance_per_hour(), world.worker_assignments())
	_expect(advice.get("action") == "expedition" and advice.get("target") == "foret",
		"Une troupe prête est orientée vers le repaire accessible")

	world.release_workers("serre", 1_000)
	advice = next_step.recommend(world, data, false, world.food_balance_per_hour(), world.worker_assignments())
	_expect(advice.get("action") == "population" and String(advice.get("text", "")).contains("3 040 repas par heure"),
		"La perte réelle de 3 040 repas par heure (20 gardes à deux repas compris, P2) passe avant l’expédition")
	advice = next_step.recommend(world, data, true, world.food_balance_per_hour(), world.worker_assignments())
	_expect(advice.is_empty(), "Le parcours d’Iris masque le conseil même en cas de pénurie")

	world.assign_workers("serre", 1_000)
	world.strategy_data["units"]["garde"] = 0
	world.resources["ecus"] = 0.0
	world.start_upgrade("futaie")
	advice = next_step.recommend(world, data, false, world.food_balance_per_hour(), world.worker_assignments())
	_expect(advice.get("action") == "research" and advice.get("target") == "sylviculture",
		"Pendant le chantier, la cité oriente vers une recherche accessible")
	world.start_research("sylviculture")
	advice = next_step.recommend(world, data, false, world.food_balance_per_hour(), world.worker_assignments())
	_expect(advice.get("action") == "claim" and not Territory.claim_sources_in(data, advice["target"]).is_empty(),
		"L’Atlas prend le relais quand chantier et recherche sont lancés")

	_check_empty_loot(next_step)
	var captures := _screenshot_dir()
	for phone in [Vector2i(430, 932), Vector2i(390, 844)]:
		await _check_shell(phone, captures)
	await _finish("conseils et interface compacte de la Cité", ["390", "430"])


func _check_empty_loot(next_step: Script) -> void:
	var world := CityFixture.established(1000)
	Strategy.ensure(world)
	world.strategy_data["heroes"]["runes"] = true
	Strategy.select_hero(world, "runes")
	world.strategy_data["units"]["garde"] = 20
	for _credit in World.EXPEDITION_CREDIT_LIMIT:
		world.reserve_expedition_reward()
	var data := Territory.seat_view(Territory.map_state(world), "1")
	Daily.open_day(world.academy_goals, 1, 1, [])
	var workers := world.worker_assignments()
	var advice: Dictionary = next_step.recommend(world, data, false, 1.0, workers)
	_expect(advice.get("action") == "upgrade", "P2-05 · Un chantier utile passe avant une expédition sans butin")

	Daily.open_day(world.academy_goals, 2, 1, ["victory"])
	advice = next_step.recommend(world, data, false, 1.0, workers)
	var message: String = advice.get("text", "")
	_expect(advice.get("action") == "expedition" and "8 herbes" in message and "objectif" in message and "3 h" in message,
		"P2-05 · Une victoire qui valide l’objectif justifie le coût et précise le délai du butin")
	Daily.note(world.academy_goals, "victory", 1)
	advice = next_step.recommend(world, data, false, 1.0, workers)
	_expect(advice.get("action") == "upgrade", "P2-05 · L’objectif déjà validé ne justifie plus le départ")

	world.levels["academie"] = 3
	world.academy_goals["chapter"] = 2
	world.academy_goals["won"] = false
	advice = next_step.recommend(world, data, false, 1.0, workers)
	message = advice.get("text", "")
	_expect(advice.get("action") == "expedition" and "8 herbes" in message and "Le familier de papier" in message
		and "3 h" in message, "P2-05 · La victoire peut aussi débloquer la quête du familier")
	world.academy_goals["won"] = true
	advice = next_step.recommend(world, data, false, 1.0, workers)
	_expect(advice.get("action") == "upgrade", "P2-05 · Une quête prête ne requiert plus de victoire")


func _check_shell(phone: Vector2i, captures: String) -> void:
	root.content_scale_size = Vector2i(430, 932)
	root.size = phone
	await process_frame
	var game := Game.instantiate()
	game.save_folder = _test_folder.path_join(str(phone.x))
	var fixture := CityFixture.established(int(Time.get_unix_time_from_system()))
	_expect(Store.new(game.save_folder).save(fixture), "Cité de recette enregistrée à %d pt" % phone.x)
	root.add_child(game)
	game.set_process(false)
	game.tutorial.skip()
	var top := 59 if phone.x == 430 else 47
	game.safe_insets = Vector4i(0, ceili(top / root.get_final_transform().get_scale().y),
		0, ceili(34 / root.get_final_transform().get_scale().y))
	game.shell.fit_safe_area()
	game.render(true)
	await process_frame
	await process_frame

	var bar := game.find_child("ResourceBar", true, false) as Control
	var dock := game.find_child("NavigationRail", true, false) as Control
	var scale := root.get_final_transform()
	_expect(bar.find_children("*", "ScrollContainer", true, false).is_empty(),
		"Les réserves restent sur deux barres fixes à %d pt" % phone.x)
	var counters := bar.find_children("*", "Button", true, false)
	var gear: Button = game.shell.settings_button
	_expect(counters.has(gear), "Le bouton ⚙ des Réglages est dans le bandeau à %d pt" % phone.x)
	counters.erase(gear)
	_expect(counters.size() == 11, "Les onze cases sont accessibles à %d pt" % phone.x)
	var gear_rect := scale * gear.get_global_rect()
	_expect(gear.is_visible_in_tree() and gear_rect.position.y >= top - 1 and gear_rect.end.x <= phone.x - 7
		and gear_rect.size.x >= 43.0 and gear_rect.size.y >= 43.0,
		"⚙ visible, sûr et de 44 pt à %d pt (%s)" % [phone.x, gear_rect])
	for counter: Button in counters:
		_expect(not gear_rect.intersects(scale * counter.get_global_rect()), "⚙ ne recouvre pas · " + counter.text)
	_expect(bar.find_child("BarreUnites", true, false).get_child_count() == 4
		and bar.find_child("BarreProduction", true, false).get_child_count() == 7, "Quatre cases d’unités et sept de production")
	for counter: Button in counters:
		var rect := scale * counter.get_global_rect()
		_expect(counter.is_visible_in_tree() and rect.position.y >= top - 1 and rect.end.x <= phone.x - 7,
			"Case visible et sûre · " + counter.text)
		_expect(absf(rect.size.y - 44.0) <= 1.0, "Cible de 44 pt · " + counter.text)
	var wood: Button = game.shell._stock_buttons["bois"]
	var width := (scale * wood.get_global_rect()).size.x
	_expect(absf(width - (phone.x - 16.0) / 7.0) <= 1.1, "Largeur d’une case de production")
	_expect(game.shell._counter_values["bois"].text == "105", "Un stock de 105 bois tient dans sa case à %d pt" % phone.x)
	_expect(absf((scale * dock.get_global_rect()).size.y - 48.0) <= 1.0, "Onglets de 48 pt")
	_expect(absf((scale * dock.get_global_rect()).end.y - (phone.y - 34)) <= 2.0, "Dock dans la zone sûre")
	_expect(not _next_step_advice(game).is_empty(), "La cité de recette a bien un conseil à donner")
	_expect_no_floating_iris(game, "cité établie à %d pt" % phone.x)
	var clear: Rect2 = scale * game.shell.stage_space.get_global_rect()
	_expect((scale * dock.get_global_rect()).position.y - clear.end.y <= 12.0,
		"Sans carte de prochaine étape, la cité descend jusqu’au dock à %d pt" % phone.x)
	await _capture(captures, "lot-b-cite-%d" % phone.x)
	_touch_button(wood)
	await _settle()
	var detail := game.find_child("DetailRessource", true, false) as Control
	_expect(detail.is_visible_in_tree() and detail.get_global_rect().position.y >= bar.get_global_rect().end.y,
		"Le toucher déplie le stock sous les deux barres")
	game.shell.close_reserve()
	_expect(wood.has_focus(), "La fermeture rend le focus au compteur")
	await _check_counters(game, phone.x, captures)

	var inhabitants: Button = game.shell._counter_buttons["population"]
	_touch_button(inhabitants)
	await _settle()
	var surface: Control = game.shell.sheet.surface
	var compact := surface.size.y
	_expect(compact * scale.get_scale().y <= phone.y * 0.5 + 1.0, "Le tiroir s’ouvre à mi-hauteur au plus (%s, hauteur %s, cran %s, max %s, corps %s)" % [
		phone, compact, game.shell.sheet.compact_height, game.shell.sheet.expanded_height, game.shell.scroll.size.y])
	# La Population compacte tient au cran bas tant que les gisements sont repliés.
	_press(game.shell.options, "Afficher les gisements")
	await _settle()
	compact = surface.size.y
	_expect(game.shell.sheet.expanded_height > compact + 1.0, "Les gisements dépliés donnent accès au cran haut")
	var grip := surface.find_child("PoigneeFeuillet", true, false) as Button
	_expect(grip != null, "Le feuillet possède une zone de glissement")
	if grip != null:
		await _capture(captures, "lot-b-population-%d" % phone.x)
		_swipe(grip, 12)
		await _settle()
		_expect(game.shell.sheet.visible and is_equal_approx(surface.size.y, compact), "Un petit glissement garde le cran bas")
		_touch_button(grip)
		await _settle()
		_expect(game.shell.sheet.expanded, "Un toucher de la poignée déploie une seule fois")
		_touch_button(grip)
		await _settle()
		_expect(not game.shell.sheet.expanded, "Un second toucher replie une seule fois")
		var contact := grip.get_global_rect().get_center()
		_atlas_finger(0, true, contact)
		game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		_atlas_finger(0, false, contact)
		await _settle()
		_expect(not game.shell.sheet.expanded, "Une perte de focus annule le geste commencé")
		_swipe(grip, -110)
		await _settle()
		_expect(surface.size.y > compact, "Le glissement vers le haut déploie le feuillet")
		await _capture(captures, "lot-b-population-deployee-%d" % phone.x)
		game.render(true)
		await _settle()
		_expect(game.shell.sheet.expanded, "Une actualisation conserve le cran haut")
		_swipe(grip, 110)
		await _settle()
		_expect(game.shell.sheet.visible and is_equal_approx(surface.size.y, compact),
			"Le premier retour replie le feuillet (%s, %s → %s)" % [phone, compact, surface.size.y])
		_swipe(grip, 110)
		await _settle()
		_expect(not game.shell.sheet.visible and not surface.visible, "Le second retour ferme le feuillet")
		_expect(inhabitants.has_focus(), "La fermeture rend le focus à Habitants")
	await _check_navigation_interruption(game)
	if "--reduce-motion" in OS.get_cmdline_user_args():
		_expect(not Motion.has_movement(), "Mouvement réduit")
	game.free()


## Le conseil que la carte flottante affichait : la logique reste, sans interface.
func _next_step_advice(game: Control) -> Dictionary:
	var next_step := load("res://scripts/next_step.gd") as Script
	return next_step.recommend(game.world, Territory.seat_view(game.territory_map(), game.territory_seat(), false),
		false, game.resource.net["vivres"], game.world.worker_assignments())


func _check_counters(game: Control, width: int, captures: String) -> void:
	var shell = game.shell
	var wood: Button = shell._stock_buttons["bois"]
	var panel: Control = shell._reserve_panel
	game.world.resources["bois"] = 12345.0
	game.world.resources["ambre_de_lisiere"] = 0.125
	game.world.strategy_data["units"]["garde"] = 3
	game.world.strategy_data["heroes"]["runes"] = true
	game.render(true)
	await _settle()
	var counter: Motion.RollingCounter = shell._counter_values["bois"]
	_expect(wood.accessibility_name.contains("12345") and "k" in counter.text,
		"Le bandeau abrège le stock et conserve le total exact en lecture vocale")
	_touch_button(wood)
	await _settle()
	_expect(_find_label(panel, "12345 / " + Format.number(game.world.storage_capacity("bois"))) != null, "Le détail affiche le stock exact")
	var essences: Button = shell._counter_buttons["essences"]
	_touch_button(essences)
	await _settle()
	var amber := _find_button(panel, "Ambre de lisière")
	_expect(amber != null and _find_button(panel, "Givre de scories") != null
		and _find_button(panel, "Foudre de veine") != null and _find_label(panel, "0,125 ›") != null,
		"Le détail Essences présente les trois réserves, y compris les zéros")
	await _capture(captures, "lot-b-essences-%d" % width)
	if amber != null:
		_touch_button(amber)
		await _settle()
		_expect(shell._reserve_id == "ambre_de_lisiere", "Une ligne ouvre le solde de son essence")
		shell.close_reserve()
		_expect(essences.has_focus(), "Le détail d’essence rend le focus au groupe")
	_touch_button(shell._counter_buttons["troupes"])
	await _settle()
	_expect(_find_label(panel, "Garde") != null and _find_label(panel, "3") != null,
		"Le détail des troupes donne le nombre de gardes disponibles")
	shell.close_reserve()
	_touch_button(shell._counter_buttons["héros"])
	await _settle()
	_expect(is_instance_valid(game.heroes._hero_gallery) and shell._counter_buttons["héros"].accessibility_name.ends_with(", 1"),
		"Héros compte les formations terminées et ouvre la galerie")
	if is_instance_valid(game.heroes._hero_gallery):
		game.heroes._hero_gallery._back.grab_focus()
		_press(game.heroes._hero_gallery, "Retour")
		await process_frame
		_expect(shell._counter_buttons["héros"].has_focus(), "La galerie rend le focus au compteur Héros")

	game.world.resources["bois"] = 105.0
	game.render(true)
	await _settle()
	game.world.resources["bois"] = 117.0
	shell.queue_confirmed_gains({"bois": 12.0})
	game.render(true)
	_expect(shell._gain_layer.get_child_count() == int(Motion.has_movement())
		and (counter._roll < 1.0) == Motion.has_movement(),
		"Seul le mode standard anime le gain confirmé")
	await _settle()
	_expect(counter.text == "117" and counter.total == 117 and is_equal_approx(counter._roll, 1.0)
		and shell._gain_layer.get_child_count() == 0,
		"Le gain confirmé aboutit au même total dans les deux modes")
	game._start_clock(game.world.now, game._wall_timestamp())
	game.submit_order(["academy_quest", "visitor"])
	_expect(shell._gain_layer.get_child_count() == int(Motion.has_movement()),
		"Une récompense acceptée rejoint la réserve en mode standard")
	await _settle()
	var credited: float = game.world.resources["bois"]
	_expect(floori(credited) == 135, "La récompense ajoute 18 bois une seule fois")
	game.submit_order(["academy_quest", "visitor"])
	_expect(floori(game.world.resources["bois"]) == floori(credited) and shell._gain_layer.get_child_count() == 0,
		"Le même ordre refusé ne crée aucun vol")


func _check_navigation_interruption(game: Control) -> void:
	game.city.visit_site("academie")
	await _settle()
	var grip: Control = game.shell.sheet.surface.find_child("PoigneeFeuillet", true, false)
	if grip != null:
		_swipe(grip, -110)
		await _settle()
		# Les ateliers de l'Académie sont regroupés derrière « Formation et ateliers ».
		var workshops := _find_button(game.shell.options, "Formation et ateliers")
		_expect(workshops != null and game.shell.scroll.get_global_rect().encloses(workshops.get_global_rect()),
			"Le cran haut présente l'accès aux ateliers")
		if workshops != null:
			workshops.pressed.emit()
			await _settle()
		for caption in ["Recherches", "Forge", "Armurerie"]:
			var link := _find_button(game.shell.options, caption)
			_expect(link != null and game.shell.scroll.get_global_rect().encloses(link.get_global_rect()),
				"Les ateliers présentent la destination %s" % caption)
	game.dismiss_details()
	game.navigate("territoires")
	game.navigate("expéditions")
	game.navigate("chronique")
	await _settle()
	_expect(game.view == "chronique" and game.shell.sheet.visible
		and game.shell._tab_buttons["chronique"].button_pressed and not is_instance_valid(game.shell._outgoing_stage),
		"Les changements rapides laissent uniquement le dernier onglet actif")
	_touch_button(game.shell._tab_buttons["chronique"])
	_expect(game.shell._tab_buttons["chronique"].button_pressed, "Toucher l’onglet actif conserve son état sélectionné")


func _settle() -> void:
	await process_frame
	await process_frame
	if DisplayServer.get_name() != "headless":
		await create_timer(0.28).timeout


func _swipe(grip: Control, distance: float) -> void:
	var at := grip.get_global_rect().get_center()
	_atlas_finger(0, true, at)
	var drag := InputEventScreenDrag.new()
	drag.position = at + Vector2(0, distance)
	drag.relative = Vector2(0, distance)
	root.push_input(drag, true)
	_atlas_finger(0, false, drag.position)
