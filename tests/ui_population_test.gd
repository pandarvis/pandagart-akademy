extends "res://tests/support/ui_test.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const Game = preload("res://main.tscn")
const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Fiche = preload("res://scripts/ui_fiche.gd")
const Territory = preload("res://scripts/territory.gd")
const HexAtlas = preload("res://scripts/hex_atlas.gd")


func _run() -> void:
	var screenshot_dir := _screenshot_dir()
	await _verify_population(_test_folder.path_join("population"), screenshot_dir)
	await _verify_deposits(_test_folder.path_join("gisements"), screenshot_dir)
	_finish("ui_population", ["population", "gisements"])


func _verify_population(folder: String, screenshot_dir: String) -> void:
	var city := CityFixture.established(int(Time.get_unix_time_from_system()))
	city.lots["clos"] = "jardin"
	city.lot_levels["clos"] = 1
	city.release_workers("serre", 2)
	_expect(Store.new(folder).save(city), "La sauvegarde de la population est créée")
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = Vector2i(390, 844)
	root.content_scale_size = Vector2i(390, 844)
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	_expect(_find_label(game, "12/18") != null, "Le bandeau affiche le rapport population/logement")
	_press(game, "Vivres")
	_expect(_find_label(game.shell._reserve_panel, "−12/h") != null, "Le compteur des vivres ouvre le solde net")
	_press(game, "Population")
	_expect(game.shell.sheet_title.text == "Population", "Le compteur des habitants ouvre la fiche Population")
	for caption in ["12 habitants", "18 places de logement", "8 habitants libres", "Réserves : 2,0 h", "Gisements"]:
		_expect(_find_label(game, caption) != null, "La fiche Population affiche « %s »" % caption)
	var deficit := _find_label(game, "−12 vivres/h")
	_expect(deficit != null and deficit.get_theme_color("font_color") == Fiche.RED, "Le déficit horaire est en alerte")
	_expect(_find_label(game, "Sans vivres, des habitants partent toutes les 6 h.") != null,
		"La fiche prévient des départs après épuisement des réserves")
	await _capture(screenshot_dir, "mobile-population")
	_expect(_find_label(game, "1 blessé en convalescence") == null, "Sans blessé, Population masque la convalescence")
	game.world.population = game.world.housing_capacity()
	game.world.receive_wounded(1)
	game.shell.refresh_live()
	_expect(_find_label(game, "1 blessé en convalescence") != null and _find_label(game,
		"Chaque heure, la cité accueille les blessés selon les places libres et les vivres disponibles, à raison d’une unité de vivres par personne.") != null,
		"Population affiche le blessé en attente et la règle d’admission")
	await _capture(screenshot_dir, "mobile-population-convalescence")
	game.world.receive_wounded(1)
	game.shell.refresh_live()
	_expect(_find_label(game, "2 blessés en convalescence") != null, "Le compteur d’attente s’actualise au pluriel")
	game.world.strategy_data.erase("convalescence")
	game.world.population = 12
	game.shell.refresh_live()
	await process_frame
	await process_frame
	var viewport: Rect2 = game.get_viewport_rect()
	_expect(viewport.size == Vector2(390, 844) and game.shell.frame.get_combined_minimum_size().x <= viewport.size.x,
		"Les compteurs et la navigation tiennent dans 390 px")
	for node in [game.find_child("ResourceBar", true, false), game.shell.sheet.surface, game.find_child("NavigationRail", true, false)]:
		_expect(viewport.encloses(node.get_global_rect()), "Le portrait contient %s" % node.name)
	for id in game.shell._stock_labels:
		if game.shell._stock_buttons[id].visible:
			_expect(game.shell._stock_buttons[id].get_global_rect().encloses(game.shell._stock_labels[id].get_global_rect()),
				"Le nombre tient dans son compteur · " + id)
	_expect(game.shell.options.get_combined_minimum_size().x <= game.shell.scroll.size.x
		and game.shell.scroll.get_h_scroll_bar().max_value <= game.shell.scroll.get_h_scroll_bar().page,
		"La fiche Population n’a aucun contenu à faire défiler horizontalement")
	for action in ["Ajouter_serre", "Retirer_serre"]:
		var button := game.find_child(action, true, false) as Button
		_expect(button != null and button.size.x >= 44 and button.size.y >= 44, "Cible tactile d’au moins 44 px · " + action)

	_press_worker(game, "Ajouter_serre", not screenshot_dir.is_empty())
	_expect(game.world.worker_assignments().get("serre", 0) == 1 and game.world.production_rates()["vivres"] == 9.0,
		"Affecter un habitant à la serre produit 9 vivres/h")
	_expect(_find_label(game, "1 / 2 postes") != null and _find_label(game, "33,3 herbes/h · 9 vivres/h") != null,
		"Les postes et les deux productions de la serre changent immédiatement")
	_press_worker(game, "Ajouter_serre")
	var surplus := _find_label(game, "+6 vivres/h")
	_expect(surplus != null and surplus.get_theme_color("font_color") == Fiche.GREEN and _find_label(game, "Réserves : 2,0 h") == null,
		"Un excédent apparaît en vert et masque l’autonomie")
	var full := game.shell.options.find_child("Ajouter_serre", true, false) as Button
	_expect(game.world.worker_assignments().get("serre", 0) == 2 and _find_label(game, "Tous les postes sont occupés.") != null,
		"Un poste plein indique pourquoi il ne peut plus accueillir d’habitant")
	_expect(full != null and full.disabled, "Le + de la serre pleine est désactivé")
	_press_worker(game, "Retirer_serre")
	_press_worker(game, "Retirer_serre")
	_expect(game.world.worker_assignments().get("serre", 0) == 0 and game.world.production_rates()["vivres"] == 0.0
		and _find_label(game, "0 herbes/h · 0 vivres/h") != null, "Libérer la serre ramène ses productions à zéro")
	_press_worker(game, "Ajouter_clos")
	_expect(game.world.worker_assignments().get("clos", 0) == 1 and game.world.production_rates()["vivres"] == 6.0
		and _find_label(game, "18,4 herbes/h · 6 vivres/h") != null, "Le transfert vers la parcelle augmente la production du jardin")
	game.world.population = 5
	game.shell.refresh_live()
	var unavailable := game.shell.options.find_child("Ajouter_serre", true, false) as Button
	_expect(game.world.worker_assignments().get("serre", 0) == 0 and _find_label(game, "Aucun habitant libre.") != null,
		"Sans habitant libre, l’impossibilité est expliquée")
	_expect(unavailable != null and unavailable.disabled, "Le + est désactivé sans habitant libre")
	await process_frame
	await process_frame
	game.free()
	root.content_scale_size = previous_canvas
	root.size = previous_size


func _verify_deposits(folder: String, screenshot_dir: String) -> void:
	var city := CityFixture.established(int(Time.get_unix_time_from_system()))
	var atlas := Territory.map_state(city)
	atlas["tiles"]["1:0"] = {"city": "0:0", "building": "scierie", "level": 1}
	_expect(Store.new(folder).save(city), "La case à gisement est sauvegardée")
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = Vector2i(390, 844)
	root.content_scale_size = Vector2i(390, 844)
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	await process_frame
	_expect(_find_button(game, "Fer") != null and _find_button(game, "Ambre de lisière") == null,
		"Le fer est visible dès le départ et les essences vides restent masquées")
	for id in ["ambre_de_lisiere", "givre_de_scories", "foudre_de_veine"]:
		game.world.resources[id] = 0.125
	game.shell.refresh_live()
	await process_frame
	await process_frame
	_expect(_find_button(game, "Ambre de lisière") != null and _find_button(game, "Givre de scories") != null
		and _find_button(game, "Foudre de veine") != null and _find_label(game.shell._resource_bar, "0,125") != null,
		"Les trois essences apparaissent dès qu’une fraction est en réserve")
	var bar := game.find_child("ResourceBar", true, false) as Control
	_expect(game.get_viewport_rect().encloses(bar.get_global_rect()), "Tous les compteurs tiennent dans le portrait")

	_press(game, "Territoires")
	await _capture(screenshot_dir, "mobile-carte-gisements")
	if not screenshot_dir.is_empty():
		var camera: Vector3 = game.map.atlas.camera_state()
		game.map.atlas.focus_cell("8:-7")
		await _capture(screenshot_dir, "mobile-essence-rare")
		game.map.atlas.restore_camera(camera)
		await RenderingServer.frame_post_draw
		var map: HexAtlas = game.map.atlas
		var marker := map._deposit_markers.get("-2:0", Rect2()) as Rect2
		_expect(marker.has_area(), "La Pinède du Guet porte un emblème au zoom par défaut")
		if marker.has_area():
			var point := map.get_global_transform_with_canvas() * marker.get_center()
			_send_mouse_button(point, true)
			_send_mouse_button(point, false)
			_expect(game.map.selected_cell == "-2:0", "L’emblème ouvre son gisement malgré le relief voisin")
			if game.shell.sheet.visible:
				_press(game, "Fermer")
				await create_timer(0.2).timeout
	await _select_hex(game, "1:0", screenshot_dir)
	_expect(_find_label(game, "Bois") != null and _find_label(game, "Richesse · 13 par habitant et par heure") != null,
		"La fiche indique la ressource et la richesse du gisement")
	_expect(_find_label(game, "0 / 4 postes") != null
		and _find_label(game, "Sans habitant affecté, ce gisement ne produit rien.") != null,
		"La scierie offre quatre postes et ne produit rien sans hommes")
	await process_frame
	for name in ["Retirer_1_0", "Ajouter_1_0"]:
		var button := game.find_child(name, true, false) as Button
		_expect(button != null and button.size.x >= 44 and button.size.y >= 44, "Cible tactile du gisement · " + name)
	var free_before: int = game.world.free_workers()
	_press_worker(game, "Ajouter_1_0")
	_expect(game.world.worker_assignments().get("1:0", 0) == 1 and game.world.free_workers() == free_before - 1
		and _find_label(game, "1 / 4 postes") != null and _find_label(game, "13 bois/h") != null
		and _find_label(game, "%s habitants libres" % (free_before - 1)) != null,
		"L’affectation depuis la carte actualise les postes, la production et les habitants libres")
	await process_frame
	await process_frame
	_expect(game.get_viewport_rect().encloses(game.shell.sheet.surface.get_global_rect())
		and game.shell.options.get_combined_minimum_size().x <= game.shell.scroll.size.x,
		"La fiche de gisement tient dans 390 × 844")
	await _capture(screenshot_dir, "mobile-fiche-gisement")
	_press(game, "Population")
	_expect(_find_label(game, "Bois des Lanternes") != null
		and _find_label(game, "13 bois/h") != null and _find_label(game, "78 bois/h") != null,
		"Population affiche ensemble le gisement exploité et le rendement de la futaie")
	_press_worker(game, "Retirer_futaie")
	_press_worker(game, "Ajouter_1_0")
	_expect(_find_label(game, "44,8 bois/h") != null and _find_label(game, "26 bois/h") != null
		and _find_label(game, "2 / 4 postes") != null and game.world.free_workers() == free_before - 1,
		"Déplacer un habitant de la futaie au gisement change les deux rendements affichés")
	for frame in range(5):
		await process_frame
	var scroll := game.shell.scroll as ScrollContainer
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	var position := scroll.scroll_vertical
	_expect(position > 0, "Les gisements se trouvent plus bas dans la liste des postes")
	_press(game, "Voir sur la carte")
	_expect(game.view == "territoires" and game.map.selected_cell == "1:0"
		and _find_label(game, "2 / 4 postes") != null and _find_label(game, "26 bois/h") != null,
		"Le lien ouvre la fiche du gisement sélectionné sur la carte")
	_press(game, "Retour")
	for frame in range(5):
		await process_frame
	_expect(scroll.scroll_vertical == position, "Population retrouve sa position au retour de la carte (%d → %d)" % [position, scroll.scroll_vertical])
	_press_worker(game, "Retirer_1_0")
	_press_worker(game, "Retirer_1_0")
	_expect(_find_label(game, "Bois des Lanternes") == null and game.world.free_workers() == free_before + 1,
		"Le dernier rappel retire le gisement de la liste des exploitations")
	_expect(game.world.assign_workers("1:0", 1), "Le gisement peut être remis en service")
	game.world.population -= game.world.free_workers() - 1
	game.render(false)
	for frame in range(5):
		await process_frame
	var last_post := game.find_child("Ajouter_1_0", true, false) as Button
	if last_post != null:
		scroll.ensure_control_visible(last_post)
	await process_frame
	_press_worker(game, "Ajouter_1_0")
	for frame in range(5):
		await process_frame
	last_post = game.find_child("Ajouter_1_0", true, false) as Button
	_expect(last_post != null and last_post.disabled and scroll.get_global_rect().encloses(last_post.get_global_rect()),
		"Le dernier habitant libre peut être affecté sans perdre le poste de vue")
	game.free()
	root.content_scale_size = previous_canvas
	root.size = previous_size
