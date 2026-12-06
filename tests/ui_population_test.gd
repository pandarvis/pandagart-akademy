extends "res://tests/support/ui_test.gd"

const Format = preload("res://scripts/ui_format.gd")
const CityFixture = preload("res://tests/support/city_fixture.gd")

const Game = preload("res://main.tscn")
const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Fiche = preload("res://scripts/ui_fiche.gd")
const Territory = preload("res://scripts/territory.gd")
const HexAtlas = preload("res://scripts/hex_atlas.gd")


func _run() -> void:
	var screenshot_dir := _screenshot_dir()
	for phone in [Vector2i(430, 932), Vector2i(390, 844)]:
		await _verify_opening(_test_folder.path_join("fondation-%s" % phone.x), screenshot_dir, phone)
	await _verify_population(_test_folder.path_join("population"), screenshot_dir)
	await _verify_deposits(_test_folder.path_join("gisements"), screenshot_dir)
	_finish("ui_population", ["fondation-430", "fondation-390", "population", "gisements"])


func _verify_opening(folder: String, screenshot_dir: String, phone: Vector2i) -> void:
	var previous_size := root.size
	root.size = phone
	var game := Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	await process_frame
	game.tutorial.skip()
	_press(game, "Population")
	var empty := _find_label(game.shell.options, "Aucun poste de production ouvert")
	_expect(empty != null
		and game.shell.options.find_children("Ajouter_*", "Button", true, false).is_empty(),
		"L’Académie seule n’ouvre aucun poste à %s pt" % phone.x)
	if empty != null:
		var body_points := empty.get_theme_font_size("font_size") * root.get_final_transform().get_scale().x
		_expect(body_points >= 15.0 and body_points < 16.0, "Le corps mesure 15 pt à %s pt" % phone.x)
	await _capture(screenshot_dir, "population-fondation-%sx%s" % [phone.x, phone.y])
	var terrain := _find_button(game, "Voir la parcelle libre")
	_expect(terrain != null, "Population propose le choix d’un terrain")
	if terrain != null:
		terrain.pressed.emit()
		_expect(game.view == "cité" and game.city.selected_site == "futaie" and game.city.inspecting,
			"Le raccourci ouvre la parcelle prête à accueillir la Futaie")
		_press_worker(game.shell.options, "Batiment_futaie")
		_press(game.shell.footer, "Construire la Futaie")
		var job: Dictionary = game.world.jobs.get("construction", {})
		_expect(not job.is_empty(), "La commande lance le chantier")
		if not job.is_empty():
			_press(game, "Population")
			_expect(_find_button(game, "Voir le chantier") != null
				and game.shell.options.find_children("Ajouter_*", "Button", true, false).is_empty(),
				"Le chantier ne fournit aucun poste avant sa livraison")
			game._advance_world(job["end"])
			game.render(true)
			await process_frame
			await process_frame
			var plus := game.shell.options.find_child("Ajouter_futaie", true, false) as Button
			_expect(_find_label(game.shell.options, "Futaie") != null
				and _find_label(game.shell.options, "1 000 / 2 000 ·") != null
				and _find_label(game.shell.options, "44,8 bois/h") != null,
				"La livraison emploie un bûcheron : le bois arrive et un second poste reste libre")
			if plus != null:
				var target := (root.get_final_transform() * plus.get_global_rect()).size
				_expect(target.x >= 44.0 and target.y >= 44.0 and target.y < 45.0,
					"La cible + mesure 44 pt à %s pt" % phone.x)
				var row := plus.get_parent() as Control
				var row_height := (root.get_final_transform() * row.get_global_rect()).size.y
				_expect(row_height >= 44.0 and row_height < 45.0, "Le rang mesure 44 pt à %s pt" % phone.x)
				plus.grab_focus()
			_press_worker(game, "Ajouter_futaie")
			await process_frame
			await process_frame
			var focused := root.gui_get_focus_owner()
			_expect(game.world.worker_assignments().get("futaie", 0) == 1_500
				and _find_label(game.shell.options, "1 500 / 2 000 ·") != null
				and _find_label(game.shell.options, "62 bois/h") != null,
				"Le second habitant affecté actualise le rendement de la Futaie")
			_expect(focused != null and focused.name == "Ajouter_futaie",
				"Le + garde le focus après la première affectation")
			await _capture(screenshot_dir, "population-apres-livraison-%sx%s" % [phone.x, phone.y])
	game.free()
	root.size = previous_size


func _verify_population(folder: String, screenshot_dir: String) -> void:
	var city := CityFixture.established(int(Time.get_unix_time_from_system()))
	city.lots["clos"] = "jardin"
	city.lot_levels["clos"] = 1
	city.release_workers("serre", 2_000)
	_expect(Store.new(folder).save(city), "La sauvegarde de la population est créée")
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = Vector2i(390, 844)
	root.content_scale_size = Vector2i(390, 844)
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	_expect(game.shell._counter_values["population"].text in ["12 000 / 18 000", "12k/18k"], "Le bandeau affiche le rapport population/logement")
	_press(game, "Repas")
	_expect(_find_label(game.shell._reserve_panel, "−12 k/h") != null, "Le compteur des vivres ouvre le solde net")
	_press(game, "Population")
	_expect(game.shell.sheet_title.text == "Population", "Le compteur des habitants ouvre la fiche Population")
	for caption in ["Logements", "12 000 / 18 000", "Libres", "8 000", "Réserves : 2,0 h"]:
		_expect(_find_label(game.shell.options, caption) != null, "La fiche Population affiche « %s »" % caption)
	_press(game, "Afficher les gisements")
	_expect(_find_label(game.shell.options, "Gisements") != null
		and _find_button(game, "Voir les gisements sur la carte") != null,
		"Le raccourci déploie les gisements et leur accès à la carte")
	_press(game, "Replier les gisements")
	var deficit := _find_label(game, "−12 k repas/h")
	_expect(deficit != null and deficit.get_theme_color("font_color") == Fiche.RED, "Le déficit horaire est en alerte")
	_expect(_find_label(game, "Sans repas, des habitants partent toutes les 6 h.") != null,
		"La fiche prévient des départs après épuisement des réserves")
	await _capture(screenshot_dir, "mobile-population")
	_expect(_find_label(game, "1 blessé en convalescence") == null, "Sans blessé, Population masque la convalescence")
	game.world.population = game.world.housing_capacity()
	game.world.receive_wounded(1)
	game.shell.refresh_live()
	_expect(_find_label(game, "1 blessé en convalescence") != null and _find_label(game,
		"Chaque heure, la cité accueille les blessés selon les places libres et les repas disponibles, à raison d’un repas par personne.") != null,
		"Population affiche le blessé en attente et la règle d’admission")
	await _capture(screenshot_dir, "mobile-population-convalescence")
	game.world.receive_wounded(1)
	game.shell.refresh_live()
	_expect(_find_label(game, "2 blessés en convalescence") != null, "Le compteur d’attente s’actualise au pluriel")
	game.world.strategy_data.erase("convalescence")
	game.world.population = 12_000
	game.shell.refresh_live()
	await process_frame
	await process_frame
	var viewport: Rect2 = game.get_viewport_rect()
	_expect(viewport.size == Vector2(390, 844) and game.shell.frame.get_combined_minimum_size().x <= viewport.size.x,
		"Les compteurs et la navigation tiennent dans 390 px")
	for node in [game.find_child("ResourceBar", true, false), game.shell.sheet.surface, game.find_child("NavigationRail", true, false)]:
		_expect(viewport.encloses(node.get_global_rect()), "Le portrait contient %s" % node.name)
	for id in game.shell._counter_values:
		if game.shell._counter_buttons[id].visible:
			_expect(game.shell._counter_buttons[id].get_global_rect().encloses(game.shell._counter_values[id].get_global_rect()),
				"Le nombre tient dans son compteur · " + id)
	_expect(game.shell.options.get_combined_minimum_size().x <= game.shell.scroll.size.x
		and game.shell.scroll.get_h_scroll_bar().max_value <= game.shell.scroll.get_h_scroll_bar().page,
		"La fiche Population n’a aucun contenu à faire défiler horizontalement")
	for action in ["Ajouter_serre", "Retirer_serre"]:
		var button := game.find_child(action, true, false) as Button
		_expect(button != null and button.size.x >= 44 and button.size.y >= 44, "Cible tactile d’au moins 44 px · " + action)

	_press_worker(game, "Ajouter_serre", not screenshot_dir.is_empty())
	_expect(game.world.worker_assignments().get("serre", 0) == 500 and game.world.production_rates()["vivres"] == 4_500.0,
		"Affecter 500 habitants à la serre produit 4 500 repas/h")
	_expect(_find_label(game, "500 / 2 000 ·") != null and _find_label(game, "19,1 herbes/h · 4 500 repas/h") != null,
		"Les postes et les deux productions de la serre changent immédiatement")
	var plus := game.shell.options.find_child("Ajouter_serre", true, false) as Button
	if plus != null:
		plus.grab_focus()
	for index in 3:
		_press_worker(game, "Ajouter_serre")
		await process_frame
		await process_frame
	var surplus := _find_label(game, "+6 000 repas/h")
	_expect(surplus != null and surplus.get_theme_color("font_color") == Fiche.GREEN and _find_label(game, "Réserves : 2,0 h") == null,
		"Un excédent apparaît en vert et masque l’autonomie")
	var full := game.shell.options.find_child("Ajouter_serre", true, false) as Button
	_expect(game.world.worker_assignments().get("serre", 0) == 2_000 and full != null
		and _find_label(full.get_parent(), "· Complet") != null
		and _find_label(game, "58 herbes/h · 18 k repas/h") != null,
		"Un poste plein indique pourquoi il ne peut plus accueillir d’habitant")
	_expect(full != null and full.disabled and full.accessibility_description == "Complet",
		"Le + désactivé de la serre pleine annonce son motif")
	for frame in range(5):
		await process_frame
	var focused := root.gui_get_focus_owner()
	_expect(focused != null and focused.name in ["Ajouter_serre", "Retirer_serre"],
		"Le focus reste sur le poste quand son + devient indisponible")
	if full != null:
		var row := full.get_parent() as Control
		_expect(row.size.y == 44.0, "La serre complète conserve un rang de 44 pt à 390 pt (%s)" % row.size.y)
	await _capture(screenshot_dir, "population-effectif-complet-390x844")
	for index in 4:
		_press_worker(game, "Retirer_serre")
	_expect(game.world.worker_assignments().get("serre", 0) == 0 and game.world.production_rates()["vivres"] == 0.0
		and _find_label(game, "0 herbes/h · 0 repas/h") != null, "Libérer la serre ramène ses productions à zéro")
	_press_worker(game, "Ajouter_clos")
	_expect(game.world.worker_assignments().get("clos", 0) == 500 and game.world.production_rates()["vivres"] == 3_000.0
		and _find_label(game, "10,6 herbes/h · 3 000 repas/h") != null, "Le transfert vers la parcelle augmente la production du jardin")
	game.world.population = 4_500
	game.shell.refresh_live()
	var unavailable := game.shell.options.find_child("Ajouter_serre", true, false) as Button
	_expect(game.world.worker_assignments().get("serre", 0) == 0
		and _find_label(game, "Aucun habitant libre.") != null,
		"Sans habitant libre, l’impossibilité est expliquée")
	_expect(unavailable != null and unavailable.disabled and unavailable.accessibility_description == "Aucun habitant libre.",
		"Le + désactivé annonce le manque d’habitants libres")
	await process_frame
	await process_frame
	game.free()
	root.content_scale_size = previous_canvas
	root.size = previous_size


func _verify_deposits(folder: String, screenshot_dir: String) -> void:
	var city := CityFixture.established(int(Time.get_unix_time_from_system()))
	city.levels["academie"] = 5
	var built := {"clos": "jardin", "rives": "carriere", "estacade": "scierie", "coteau": "observatoire", "halles": "marche"}
	for lot: String in built:
		city.lots[lot] = built[lot]
		city.lot_levels[lot] = 1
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
	var production := game.find_child("BarreProduction", true, false) as Control
	_expect(_find_button(production, "Fer") != null and _find_button(production, "Essences") != null,
		"Le fer et le groupe Essences sont visibles même à zéro")
	_press(production, "Essences")
	var reserve: Control = game.shell._reserve_panel
	var essence_ids := ["ambre_de_lisiere", "givre_de_scories", "foudre_de_veine"]
	for id in essence_ids:
		var line := _find_button(reserve, game.world.resource_name(id))
		_expect(line != null and _find_label(line, "0 ›") != null, "Réserve d’essence visible à zéro · " + id)
		game.world.resources[id] = 0.125
	game.shell.refresh_live()
	await process_frame
	await process_frame
	for id in essence_ids:
		var line := _find_button(reserve, game.world.resource_name(id))
		_expect(line != null and _find_label(line, "0,125 ›") != null, "Fraction affichée dans le détail · " + id)
	game.shell.close_reserve()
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
	_expect(_find_label(game, "Bois") != null and _find_label(game, "Rendement · 13/h pour 1 000 travailleurs") != null,
		"La fiche indique la ressource et la richesse du gisement")
	_expect(_find_label(game, "0 / 4 000 postes") != null
		and _find_label(game, "4 000 postes : chaque poste occupe un habitant libre, qui travaille ici au lieu de la cité. Plus de travailleurs, plus de production.") != null
		and _find_label(game, "Sans habitant affecté, ce gisement ne produit rien.") != null,
		"La scierie offre quatre postes, explique le « 0 / 4 » et ne produit rien sans hommes")
	await process_frame
	for name in ["Retirer_1_0", "Ajouter_1_0"]:
		var button := game.find_child(name, true, false) as Button
		_expect(button != null and button.size.x >= 44 and button.size.y >= 44, "Cible tactile du gisement · " + name)
	var free_before: int = game.world.free_workers()
	_press_worker(game, "Ajouter_1_0")
	_expect(game.world.worker_assignments().get("1:0", 0) == 500 and game.world.free_workers() == free_before - 500
		and _find_label(game, "500 / 4 000 postes") != null and _find_label(game, "6,5 bois/h") != null
		and _find_label(game, "%s habitants libres" % Format.grouped(free_before - 500)) != null,
		"L’affectation depuis la carte actualise les postes, la production et les habitants libres")
	await process_frame
	await process_frame
	_expect(game.get_viewport_rect().encloses(game.shell.sheet.surface.get_global_rect())
		and game.shell.options.get_combined_minimum_size().x <= game.shell.scroll.size.x,
		"La fiche de gisement tient dans 390 × 844")
	await _capture(screenshot_dir, "mobile-fiche-gisement")
	# La carte épurée n’a plus la barre des compteurs : Population s’ouvre depuis un autre écran.
	_press(game, "Cité")
	_press(game, "Population")
	_expect(_find_label(game, "Bois des Lanternes") != null
		and _find_label(game, "6,5 bois/h") != null and _find_label(game, "78 bois/h") != null,
		"Population affiche ensemble le gisement exploité et le rendement de la futaie")
	_press_worker(game, "Retirer_futaie")
	_press_worker(game, "Ajouter_1_0")
	_expect(_find_label(game, "62 bois/h") != null and _find_label(game, "13 bois/h") != null
		and _find_label(game, "1 000 / 4 000 postes") != null and game.world.free_workers() == free_before - 500,
		"Déplacer un habitant de la futaie au gisement change les deux rendements affichés")
	for frame in range(5):
		await process_frame
	var scroll := game.shell.scroll as ScrollContainer
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	var position := scroll.scroll_vertical
	_expect(position > 0, "Les gisements se trouvent plus bas dans la liste des postes")
	_press(game, "Voir sur la carte")
	_expect(game.view == "territoires" and game.map.selected_cell == "1:0"
		and _find_label(game, "1 000 / 4 000 postes") != null and _find_label(game, "13 bois/h") != null,
		"Le lien ouvre la fiche du gisement sélectionné sur la carte")
	_press(game, "Retour")
	for frame in range(5):
		await process_frame
	_expect(scroll.scroll_vertical == position, "Population retrouve sa position au retour de la carte (%d → %d)" % [position, scroll.scroll_vertical])
	var workshop := game.shell.options.find_child("Ajouter_coteau", true, false) as Button
	if workshop != null:
		workshop.grab_focus()
		scroll.ensure_control_visible(workshop)
	await process_frame
	var workshop_position := scroll.scroll_vertical
	_expect(workshop_position > 0, "L’atelier est affecté après un défilement")
	_press_worker(game, "Ajouter_coteau")
	for frame in range(5):
		await process_frame
	var focused := root.gui_get_focus_owner()
	_expect(scroll.scroll_vertical == workshop_position and focused != null and focused.name == "Ajouter_coteau",
		"L’affectation dans un atelier préserve la lecture et le focus")
	_press_worker(game, "Retirer_coteau")
	_press_worker(game, "Retirer_1_0")
	_press_worker(game, "Retirer_1_0")
	_expect(_find_label(game, "Bois des Lanternes") == null and game.world.free_workers() == free_before + 500,
		"Le dernier rappel retire le gisement de la liste des exploitations")
	_expect(game.world.assign_workers("1:0", 1_000), "Le gisement peut être remis en service")
	game.world.population -= game.world.free_workers() - 1
	game.render(false)
	for frame in range(5):
		await process_frame
	var last_post := game.find_child("Ajouter_1_0", true, false) as Button
	if last_post != null:
		last_post.grab_focus()
		scroll.ensure_control_visible(last_post)
	await process_frame
	var staffing_offset := last_post.get_global_rect().position.y - scroll.get_global_rect().position.y if last_post != null else 0.0
	_expect(scroll.scroll_vertical > 0, "Le gisement est affecté après un défilement")
	_press_worker(game, "Ajouter_1_0")
	for frame in range(5):
		await process_frame
	last_post = game.find_child("Ajouter_1_0", true, false) as Button
	_expect(last_post != null and last_post.disabled and scroll.get_global_rect().encloses(last_post.get_global_rect()),
		"Le dernier habitant libre peut être affecté sans perdre le poste de vue")
	if last_post != null:
		var offset := last_post.get_global_rect().position.y - scroll.get_global_rect().position.y
		_expect(absf(offset - staffing_offset) <= 1.0,
			"Le gisement garde sa position dans la fiche après la mise à jour (%d → %d)" % [staffing_offset, offset])
	game.free()
	root.content_scale_size = previous_canvas
	root.size = previous_size
