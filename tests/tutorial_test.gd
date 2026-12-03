extends "res://tests/support/ui_test.gd"

const Game = preload("res://main.tscn")
const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Territory = preload("res://scripts/territory.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const Text = preload("res://scripts/tutorial/texts.gd")
const Route = preload("res://scripts/tutorial/route.gd")
const Format = preload("res://scripts/ui_format.gd")
const Ui = preload("res://scripts/ui.gd")
const CityFixture = preload("res://tests/support/city_fixture.gd")

const EXPECTED_RULES := {
	"expedition": ["1 crédit de butin réservé au départ", "8 crédits par capitale", "1 crédit toutes les 3 h",
		"Sans crédit, la victoire compte quand même, sans butin."],
	"battle": ["Les victoires contre un repaire et les victoires communes sur l’Atlas comptent pour le Conseil.",
		"objectifs du jour et les quêtes"],
	"campaigns": ["un renfort préventif pendant la marche ennemie", "même si le site est sans garnison",
		"Le jeu vous avertit si le renfort arrivera après l’assaut.",
		"Reprendre une case à un bot ne coûte aucun crédit de butin."],
	"population": ["Les blessés de retour entrent en capitale ou au bourg selon les places libres.",
		"Les autres attendent en convalescence.", "Chaque heure", "1 unité de vivres par blessé admis"],
}


func _run() -> void:
	root.content_scale_size = Vector2i(390, 844)
	root.size = Vector2i(390, 844)
	await process_frame
	var captures := _screenshot_dir()
	await _verify_iris_city(captures)
	await _verify_no_floating_iris()
	await _verify_title(captures)
	var game = _load_city("fondation")
	var guide = game.tutorial
	_expect(guide.state.get("phase") == "guided" and guide.step_id() == "build_futaie",
		"La première ouverture commence le parcours sans carte d’accueil")
	_expect_no_floating_iris(game, "ouverture")
	await _capture(captures, "tutoriel-accueil")
	# Le nom de la cité se change depuis la fiche de la capitale, sans toucher au parcours.
	var seat: Dictionary = game.territory_map()["seats"][game.territory_seat()]
	game.submit_order(["territoire", "rename", seat["capital"], "A"])
	_expect(game._order_failed and game.capital_name() != "A", "Un nom invalide est refusé")
	game.submit_order(["territoire", "rename", seat["capital"], "Brumeclaire"])
	_expect(game.capital_name() == "Brumeclaire" and guide.step_id() == "build_futaie",
		"Renommer la cité ne change pas la leçon du premier chantier")
	game.city.visit_site("futaie")
	await process_frame
	_expect(game.find_child("CibleDuGuide", true, false) != null, "L’action à toucher porte un contour")
	var paper := game.shell.sheet.surface.get_theme_stylebox("panel") as StyleBoxTexture
	_expect(paper != null and paper.texture.resource_path.ends_with("/cadre-parchemin.svg")
		and paper.get_texture_margin(SIDE_LEFT) == 24, "La fiche coulissante possède un cadre neuf tranches")
	await _capture(captures, "direction-fiche-parchemin")
	await _capture(captures, "tutoriel-etape")
	_press_worker(game.shell.options, "Batiment_futaie")
	_press(game.shell.footer, "Construire la Futaie")
	_expect(guide.step_id() == "assign", "Le chantier valide la première étape")
	game.free()
	await process_frame
	game = _load_city("fondation")
	guide = game.tutorial
	_expect(guide.step_id() == "assign" and game.capital_name() == "Brumeclaire", "Le carnet et le nom survivent à la fermeture")
	var solo: World = game.world
	game.world = World.new(solo.now)
	_expect(Route.lesson(game, Text.STEPS[1], guide.state)[1] == Text.SEE_FREE_PLOT,
		"À la leçon d’affectation, une autre cité sans Futaie propose de la construire")
	game.world = solo
	var work: Dictionary = game.world.jobs["construction"]
	game._advance_world(int(work["end"]))
	game.render(true)
	guide.guide_to_action()
	await _settle_layout()
	_expect(game.world.worker_assignments().get("futaie", 0) == 0, "La première affectation appartient au joueur")
	var plus := game.shell.options.find_child("Ajouter_futaie", true, false) as Button
	_expect(plus != null and not plus.disabled and plus.has_node("CibleDuGuide"), "Iris désigne l’affectation à la futaie")
	await _capture(captures, "tutoriel-etape-2")
	_press_worker(game, "Ajouter_futaie")
	_expect(guide.step_id() == "build_serre" and game.world.worker_assignments()["futaie"] == 1,
		"L’affectation ouvre la construction de la serre")
	guide.guide_to_action()
	_press_worker(game.shell.options, "Batiment_serre")
	_press(game.shell.footer, "Construire la Serre lunaire")
	_expect(guide.step_id() == "claim", "La serre en chantier ouvre la leçon de rattachement")
	guide.guide_to_action()
	_press(game.shell.footer, "Rattacher à Brumeclaire")
	_expect(guide.step_id() == "deposit", "La case est en cours de rattachement")
	var cell: String = game.map.selected_cell
	_expect(guide.resume_action_label() == Text.CLAIM_FOLLOW, "La reprise propose de suivre le rattachement")
	guide.guide_to_action()
	_expect(cell == "1:0" and game.map.selected_cell == cell, "Le suivi reste sur le Bois des Lanternes en cours de rattachement")
	var data := Territory.seat_view(game.territory_map(), game.territory_seat())
	var claim: Dictionary = data["claims"][data["capital"]]
	var seconds := ceili(float(claim["remaining"]) / Territory.pressure(game.world, data["capital"], cell, 0, data))
	_expect(_find_label(game.shell.footer, "Le Bois des Lanternes rejoint votre cité. Encore %s." %
		Format.duration(seconds)) != null, "La fiche indique le délai réel de rattachement")
	await _capture(captures, "tutoriel-etape-4-rattachement")
	game.map.focus_cell_details("0:0")
	_press_worker(game, "Ajouter_0_0")
	_expect(guide.step_id() == "deposit", "Un autre gisement ne valide pas la leçon")
	_press_worker(game, "Retirer_0_0")
	game._advance_world(game.world.now + seconds)
	var greenhouse: Dictionary = game.world.jobs.get("construction", {})
	if not greenhouse.is_empty():
		game._advance_world(int(greenhouse["end"]))
	_expect(game.world.food_balance_per_hour() > 0.0, "La serre nourrit la cité avant l’étude")
	game.render(true)
	_expect(guide.resume_action_label() == "Affecter un habitant au gisement", "La reprise désigne le gisement rattaché")
	guide.guide_to_action()
	_expect(game.map.selected_cell == cell, "Iris montre le gisement de la case rattachée")
	await _capture(captures, "tutoriel-etape-4-gisement")
	_verify_displaced_deposit(game, cell)
	_press_worker(game, "Ajouter_" + cell.replace(":", "_"))
	_expect(guide.step_id() == "research", "Un travailleur rejoint le gisement")
	guide.guide_to_action()
	_expect(_find_label(game.shell.options, "Sylviculture des futaies") != null, "Iris ouvre l’étude dans la bonne branche")
	_press(game.shell.footer, "Rechercher")
	_expect(guide.step_id() == "recruit", "La recherche a commencé")
	var first_study_seconds: int = game.world.now - game.world.founded_at
	_expect(guide.resume_action_label() == "Affecter un habitant à la futaie", "Iris aide à financer la première recrue")
	guide.guide_to_action()
	await _settle_layout()
	var grove := game.shell.options.find_child("Ajouter_futaie", true, false) as Button
	_expect(grove != null and grove.has_node("CibleDuGuide"), "Le contour désigne le bûcheron à affecter")
	_press_worker(game, "Ajouter_futaie")
	await _verify_first_visit(game, captures)
	_expect(guide.resume_action_label() == "Former les gardes", "Iris enseigne le recrutement")
	guide.guide_to_action()
	await _capture(captures, "tutoriel-etape-6-gardes")
	_wait_for_price(game, Strategy.UNITS["garde"]["cost"])
	_press(game.shell.footer, "Recruter un garde")
	_expect(guide.step_id() == "battle", "L’unité est en formation")
	var first_guard_seconds: int = game.world.now - game.world.founded_at
	_expect(first_study_seconds <= 180 and first_guard_seconds - first_study_seconds <= 4 * 60,
		"Le premier chantier, l’Atlas, la recherche et le recrutement occupent l’ouverture")
	var quarter := World.new(game.world.now)
	_expect(quarter.restore(game.world.snapshot()), "Le premier quart d’heure peut reprendre depuis le recrutement")
	Actions.advance(quarter, quarter.founded_at + 15 * 60)
	_expect(Strategy.train_units(quarter, "garde")["ok"], "Un deuxième garde est finançable dans le premier quart d’heure")
	print("Ouverture guidée · étude à ", Format.duration(first_study_seconds), " · première recrue à ",
		Format.duration(first_guard_seconds), " · deuxième recrue finançable à 15 min")
	_expect(guide.resume_action_label() == "Former Maëlys", "La reprise mène à la formation de Maëlys")
	guide.guide_to_action()
	await _settle_layout()
	_expect(game.heroes._hero_gallery != null and guide.help_button.get_parent() == game.heroes._hero_gallery.help_row,
		"L’aide « ? » reste dans l’en-tête de la fiche du héros")
	_expect_no_floating_iris(game, "fiche de Maëlys")
	await _capture(captures, "tutoriel-etape-7-maelys")
	_wait_for_price(game, Strategy.HEROES["flamme"]["cost"])
	_press(game.heroes._hero_gallery, "Former Maëlys")
	_expect(guide.step_id() == "battle", "Former le chef ne valide pas le départ")
	var hero := Strategy.hero_status(game.world, "flamme")
	_expect(int(hero["due_at"]) - game.world.now >= 3600, "Maëlys se forme en heures : le tutoriel ne compte pas sur une formation éclair")
	var guard := Strategy.unit_status(game.world, "garde")
	if guard["training"]:
		game._advance_world(guard["due_at"])
		game.render(true)
	_expect(Strategy.hero_status(game.world, "flamme")["training"]
		and Route.lesson(game, Text.STEPS[7], guide.state)[0] == Text.FORM_GUARDS % Strategy.GUIDED_GUARD_COUNT,
		"Pendant la formation de Maëlys, la leçon fait former les gardes")
	for count in [1, 2]:
		_expect(Strategy.army(game.world)["garde"] == count and guide.resume_action_label() == "Former les gardes",
			"La leçon propose trois gardes formés")
		guide.guide_to_action()
		_wait_for_price(game, Strategy.UNITS["garde"]["cost"])
		_press(game.shell.footer, "Recruter un garde")
		guard = Strategy.unit_status(game.world, "garde")
		game._advance_world(guard["due_at"])
		game.render(true)
	_expect(Strategy.hero_status(game.world, "flamme")["training"]
		and Route.lesson(game, Text.STEPS[7], guide.state)[0] == Text.WAIT_HERO % Format.duration(int(hero["due_at"]) - game.world.now),
		"La leçon connaît le délai réel de Maëlys")
	_expect(guide.resume_action_label() == "Suivre la préparation du combat", "Le départ attend la fin de la formation")
	await _capture(captures, "tutoriel-etape-7-formation")
	game._advance_world(int(hero["due_at"]))
	game.render(true)
	var arrival = game.heroes.arrival
	_expect(arrival != null and arrival.hero_id == "flamme" and guide.step_id() == "battle",
		"Maëlys rejoint l’Académie avec sa scène d’arrivée, sans changer la leçon")
	await _capture(captures, "tutoriel-etape-7-arrivee-maelys")
	var center: Vector2 = root.get_visible_rect().get_center()
	_send_mouse_button(center, true)
	_send_mouse_button(center, false)
	await create_timer(0.3).timeout
	_expect(game.heroes.arrival == null and guide.step_id() == "battle" and Strategy.selected_hero(game.world) == "flamme",
		"Un toucher ferme l’arrivée et Iris reprend la leçon")
	_wait_for_price(game, game.world.expedition_cost("foret"))
	_expect(guide.resume_action_label() == "Engager le combat des Lanternes", "La troupe prête mène aux Lanternes")
	guide.guide_to_action()
	await _settle_layout()
	var engage := _find_button(game.shell.footer, "Engager le combat")
	_expect(engage != null and game.shell.footer.get_global_rect().encloses(engage.get_global_rect()),
		"Le pied fixe montre le bouton Engager le combat en entier")
	_expect(engage != null and engage.has_node("CibleDuGuide"), "Le contour désigne le départ aux Lanternes")
	var fewer := game.find_child("Retirer_garde", true, false) as Button
	if fewer != null and engage != null:
		fewer.pressed.emit()
		_expect(not engage.disabled, "Le tutoriel ne bloque plus un départ avec moins de trois gardes")
		_press(fewer.get_parent(), "+")
		_expect(not engage.disabled, "Les trois gardes restent choisis pour le départ guidé")
	_expect_no_floating_iris(game, "Lanternes")
	await _capture(captures, "tutoriel-etape-7-lanternes")
	_press(game.shell.footer, "Engager le combat")
	_expect(guide.step_id() == "battle", "Le départ laisse la leçon ouverte jusqu’à la lecture du résultat")
	game.navigate("cité")
	_expect(guide.resume_action_label() == Text.REVIEW, "La reprise propose le bilan pendant le combat")
	guide.resume_action()
	_check_page(game, "battle")
	game.navigate("cité")
	game._advance_world(game.world.now + Strategy.BATTLE_LIMIT_SECONDS)
	var battle := Strategy.battle(game.world)
	_expect(battle.get("report", {}).get("winner") == "attacker", "Maëlys et les trois gardes gagnent aux Lanternes dans le moteur")
	game.render(true)
	_expect(guide.resume_action_label() == Text.SEE_RESULT and guide.step_id() == "battle",
		"La reprise propose le résultat avant son ouverture")
	_expect_no_floating_iris(game, "fin du combat")
	game.chronicle._follow_report_action({"route": "battle", "target": "foret"})
	_expect(not guide.state.get("battle_review", false) and guide.state["phase"] == "valley_later",
		"L’ouverture depuis le bilan d’absence valide la leçon et laisse la caravane pour une future connexion")
	var lanterns: Dictionary = battle.get("report", {}).get("forces", {}).get("attacker", {})
	_expect(lanterns.get("survivors") == 3 and lanterns.get("wounded") == 0
		and _find_label(game.shell.options, "Le garde blessé a rejoint la population.") == null,
		"Menés par Maëlys, les trois gardes reviennent indemnes des Lanternes")
	await _capture(captures, "tutoriel-lanternes-resultat")
	await _verify_valley(game, captures)
	game.free()
	await process_frame
	await _verify_legacy(captures)
	_finish("titre, accueil, actions, reprise, vallée, aides et Grimoire", ["titre", "fondation", "ancienne"])


func _verify_title(captures: String) -> void:
	var previous_canvas := root.content_scale_size
	root.content_scale_size = Vector2i(430, 932)
	var launch := load(ProjectSettings.get_setting("application/run/main_scene")) as PackedScene
	var title := launch.instantiate()
	if title.find_child("IllustrationTitre", true, false) == null and title.name != "EcranTitre":
		_expect(false, "Le projet lance l’écran de titre")
		title.free()
		root.content_scale_size = previous_canvas
		return
	root.add_child(title)
	await _settle_layout()
	var art := title.find_child("IllustrationTitre", true, false) as TextureRect
	var enter := _find_button(title, "Entrer à l’Académie")
	_expect(art != null and art.texture.resource_path.ends_with("/academie-crepuscule.svg")
		and art.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_COVERED
		and art.get_global_rect() == root.get_visible_rect(), "L’illustration originale du titre couvre toute la vue")
	var to_phone := root.get_final_transform()
	_expect(enter != null and (to_phone * enter.get_global_rect()).size.y >= 44
		and Rect2(44, 550, 302, 210).encloses(to_phone * enter.get_global_rect()), "La commande tient dans la zone libre du titre")
	root.content_scale_size = previous_canvas
	await _capture(captures, "direction-titre")
	if enter != null:
		current_scene = title
		var use_test_folder := func(node: Node) -> void:
			if node.scene_file_path == "res://main.tscn":
				node.set("save_folder", _test_folder.path_join("titre"))
		node_added.connect(use_test_folder)
		enter.pressed.emit()
		await scene_changed
		node_added.disconnect(use_test_folder)
		_expect(current_scene.scene_file_path == "res://main.tscn"
			and current_scene.get("tutorial").state.get("phase") == "guided", "Entrer commence le parcours d’Iris")
		_expect_no_floating_iris(current_scene, "entrée depuis le titre")
		current_scene.free()
	else:
		title.free()


func _load_city(folder: String) -> Control:
	var game = Game.instantiate()
	game.save_folder = _test_folder.path_join(folder)
	root.add_child(game)
	game.set_process(false)
	game.offset_top = 59 if root.content_scale_size.x == 430 else 47
	game.offset_bottom = -34
	return game


func _settle_layout() -> void:
	for i in range(5):
		await process_frame


func _wait_for_price(game: Control, price: Dictionary) -> void:
	var seconds := 0
	var rates: Dictionary = game.world.production_rates(true)
	for good: String in price:
		var deficit := float(price[good]) - float(game.world.resources[good])
		if deficit > 0.000001 and rates[good] > 0.0:
			seconds = maxi(seconds, ceili(deficit * World.SECONDS_PER_HOUR / float(rates[good])))
	game._advance_world(game.world.now + seconds)
	game.render(true)
	_expect(game.world.can_afford(price), "La production finance la prochaine action d’Iris")


func _verify_displaced_deposit(game: Control, cell: String) -> void:
	var tiles: Dictionary = game.territory_map()["tiles"]
	var plot: Dictionary = tiles[cell]
	tiles.erase(cell)
	game.render(true)
	var guide = game.tutorial
	guide.guide_to_action()
	_expect(game.map.selected_cell == "0:0" and Route.lesson(game, Text.STEPS[4], guide.state)[0]
		== "À « Brumeclaire », touchez + pour récolter de la pierre.",
		"Iris se reporte sur le gisement de remplacement quand le terrain est perdu")
	tiles[cell] = plot
	game.render(true)
	guide.guide_to_action()


func _check_page(game: Control, topic: String, button: Button = null) -> void:
	if button == null:
		button = game.tutorial.help_button
	_expect(button.is_visible_in_tree() and button.text == "?" and button.custom_minimum_size.x >= 44,
		"Une aide tactile est visible · " + topic)
	button.pressed.emit()
	var book = game.tutorial.book
	var body := book.body.get_child(0) as Label
	_expect(book.title.text == Text.PAGES[topic][0] and body != null,
		"Le bouton ouvre les règles de la bonne fiche · " + topic)
	if body != null:
		for rule: String in EXPECTED_RULES.get(topic, []):
			_expect(rule in body.text, "Règle affichée · %s · %s" % [topic, rule])
	_press(book, Text.CLOSE)


func _verify_iris_city(captures: String) -> void:
	for phone in [Vector2i(430, 932), Vector2i(390, 844)]:
		root.content_scale_size = phone
		root.size = phone
		var folder := "iris-ville-%d" % phone.x
		var world := World.new(int(Time.get_unix_time_from_system()))
		world.strategy_data["premiere_lanterne"] = {"phase": "guided", "step": 0, "opening": true}
		_expect(Store.new(_test_folder.path_join(folder)).save(world), "Sauvegarde du guide en ville")
		var game = _load_city(folder)
		var guide = game.tutorial
		await _settle_layout()
		_expect_no_floating_iris(game, "cité guidée · %d" % phone.x)
		# Sans bulle au-dessus du dock, la scène de la cité descend jusqu’aux onglets.
		var dock: Rect2 = game.find_child("NavigationRail", true, false).get_global_rect()
		var clear: Rect2 = game.shell.stage_space.get_global_rect()
		_expect(dock.position.y - clear.end.y <= 12.0, "La cité regagne la hauteur de la bulle · %d" % phone.x)
		var help: Button = guide.help_button
		_expect(help.is_visible_in_tree() and help.text == "?" and help.size.x >= 44 and help.size.y >= 44,
			"Le bouton « ? » reste tactile · %d" % phone.x)
		await _capture(captures, "iris-ville-%d" % phone.x)
		guide.guide_to_action()
		# La parcelle libre propose d’abord ses bâtiments ; le devis nominatif porte la commande.
		var futaie_choice := game.shell.options.find_child("Batiment_futaie", true, false) as Button
		if futaie_choice != null:
			futaie_choice.pressed.emit()
		var build_futaie := _find_button(game.shell.footer, "Construire la Futaie")
		_expect(game.city.selected_site == "futaie" and build_futaie != null and not build_futaie.disabled,
			"La reprise ouvre une parcelle libre finançable")
		_expect_no_floating_iris(game, "fiche de la parcelle · %d" % phone.x)
		game.dismiss_details()
		_expect_no_floating_iris(game, "retour à la cité · %d" % phone.x)
		var chosen := "serre" if phone.x == 390 else "clos"
		game.city.visit_site(chosen)
		if chosen == "serre":
			_expect(guide.step_id() == "build_futaie", "Ouvrir une autre parcelle ne valide pas le chantier")
			game.submit_order(["upgrade", chosen])
		else:
			game.submit_order(["build", chosen, "scierie"])
			_expect(game._order_failed and guide.step_id() == "build_futaie",
				"Un chantier refusé ne change pas la leçon")
			game.world.resources["bois"] += 45.0
			game.world.resources["herbes"] += 25.0
			_press_worker(game.shell.options, "Batiment_scierie")
			_press(game.shell.footer, "Construire la Scierie du Val")
		_expect(guide.step_id() == "assign" and Route.assignment_site(game.world, guide.state) == chosen,
			"Le chantier accepté sur le site choisi fait avancer la leçon")
		game.free()
		await process_frame
		game = _load_city(folder)
		guide = game.tutorial
		guide.guide_to_action()
		_expect(game.city.selected_site == chosen and guide.resume_action_label() == Text.SEE_WORK,
			"La reprise retrouve le chantier choisi")
		var work: Dictionary = game.world.jobs["construction"]
		game._advance_world(int(work["end"]))
		game.render(true)
		guide.guide_to_action()
		_expect(game._resource_open == "population", "L’affectation devient accessible après livraison")
		if chosen == "clos":
			_press_worker(game, "Retirer_clos")
		_press_worker(game, "Ajouter_" + chosen)
		_expect(guide.step_id() == ("claim" if chosen == "serre" else "build_serre"),
			"L’affectation valide le site choisi et tient compte de la serre déjà livrée")
		game.free()
		_remove_saves(_test_folder.path_join(folder))
	root.content_scale_size = Vector2i(390, 844)
	root.size = Vector2i(390, 844)


func _verify_no_floating_iris() -> void:
	# Un carnet enregistré avec l’ancien accueil, une carte réduite et une notice reprend sans rien perdre.
	var world := World.new(int(Time.get_unix_time_from_system()))
	world.strategy_data["premiere_lanterne"] = {"phase": "welcome", "step": 0, "opening": true,
		"visits": {"market": true}, "minimized_step": "welcome/0/false", "notice": "Compris"}
	_expect(Store.new(_test_folder.path_join("sans-iris")).save(world), "Sauvegarde de l’ancien accueil")
	var game = _load_city("sans-iris")
	var guide = game.tutorial
	_expect(guide.state["phase"] == "guided" and guide.step_id() == "build_futaie" and guide.state["visits"].get("market")
		and not guide.state.has("minimized_step") and not guide.state.has("notice"),
		"L’ancien accueil reprend au premier chantier en gardant les pages lues")
	for tab in ["cité", "territoires", "marché", "expéditions", "chronique"]:
		game.navigate(tab)
		await _settle_layout()
		_expect_no_floating_iris(game, tab)
		_expect(guide.help_button.is_visible_in_tree(), "Le « ? » reste disponible · " + tab)
	game.chronicle._follow_report_action({"route": "iris"})
	_expect(game.city.inspecting and game.city.selected_site == Route.city_site(game.world, "build_futaie", guide.state),
		"Le raccourci d’Iris depuis le bilan ouvre la parcelle de la leçon")
	game.dismiss_details()
	game.submit_order(["upgrade", "futaie"])
	_expect(guide.step_id() == "assign", "Le chantier réel fait avancer la leçon sans carte")
	_expect_no_floating_iris(game, "nouvelle étape")
	game.free()
	await process_frame
	game = _load_city("sans-iris")
	_expect(game.tutorial.step_id() == "assign" and game.tutorial.state["visits"].get("market"),
		"L’étape et les pages lues survivent au rechargement")
	game.free()
	_remove_saves(_test_folder.path_join("sans-iris"))


func _verify_first_visit(game: Control, captures: String) -> void:
	game.navigate("cité")
	for topic in ["chronicle", "valley"]:
		match topic:
			"chronicle": game.navigate("chronique")
			"valley":
				game.navigate("territoires")
				game.valley_screen.open()
		await _settle_layout()
		_expect_no_floating_iris(game, "première visite · " + topic)
		_check_page(game, topic)
		if topic == "chronicle":
			await _capture(captures, "tutoriel-etape-6-aide")


func _verify_valley(game: Control, captures: String) -> void:
	game.navigate("territoires")
	game.valley_screen.open()
	var explanation := _find_label(game.shell.options,
		"En vallée, vous jouez la cité enregistrée sur le serveur. Votre cité solo est gardée sur cet appareil. Pour y revenir, ouvrez Votre vallée, puis touchez Revenir en solo.")
	var join := _find_button(game.shell.footer, "Rejoindre la vallée")
	_expect(explanation != null and join != null and game.shell.scroll.is_ancestor_of(explanation),
		"Le formulaire explique la séparation des sauvegardes avant de rejoindre")
	if join != null:
		await _settle_layout()
		_expect(game.shell.footer.get_global_rect().encloses(join.get_global_rect()), "Rejoindre reste visible au pied")
	await _capture(captures, "tutoriel-entree-vallee")
	game._valley.free()
	var valley := RecordingValley.new()
	game.add_child(valley)
	game._valley = valley
	valley.updated.connect(game._receive_valley)
	var seat_world := World.new(game.world.now)
	Strategy.ensure(seat_world)
	var atlas := Territory.new_map(seat_world.now, true)
	var neighbor := {"seat": 2, "online": true, "level": 1}
	var report := {"finished": [], "rivals": []}
	valley.state = "connecting"
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, {})
	_expect(game.tutorial.step_id() == "caravan", "La première vallée débloque la dernière leçon")
	game.tutorial.guide_to_action()
	_check_page(game, "caravan")
	var wood = game.shell.options.find_child("Caravane_bois", true, false)
	if wood != null:
		_press(wood, "+")
	_press(game.caravan.footer, "Envoyer")
	_expect(game.tutorial.step_id() == "caravan" and not valley.orders.is_empty(), "Le départ attend la confirmation")
	if valley.orders.is_empty():
		return
	var id: String = valley.orders.back()[1][2]
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, {"ok": false, "request_id": id, "message": "Refus"})
	_expect(game.tutorial.step_id() == "caravan", "Une caravane refusée laisse la leçon ouverte")
	wood = game.shell.options.find_child("Caravane_bois", true, false)
	if wood != null:
		_press(wood, "+")
	_press(game.caravan.footer, "Envoyer")
	id = valley.orders.back()[1][2]
	var destination: String = game.caravan.city_name(valley.orders.back()[1][0])
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report,
		{"ok": true, "request_id": id, "message": "En route", "due_at": seat_world.now + 90})
	_expect(game.tutorial.state["phase"] == "done" and game.tutorial.resume_action_label().is_empty(),
		"La bonne réponse de caravane termine le parcours")
	_expect_no_floating_iris(game, "caravane confirmée")
	var saved = Store.new(game.save_folder).load_world(game.world.now)
	_expect(saved.strategy_data[game.tutorial.KEY]["phase"] == "done", "La confirmation est aussi sauvegardée sur l’appareil")
	game.valley_screen.open()
	var solo := _find_button(game.shell.options, "Revenir en solo")
	_expect(solo != null and solo.get_index() < 5, "Votre vallée offre le retour en solo en haut de la fiche")
	_press(game.shell.options, "Revenir en solo")
	_expect(not game._remote_play and game.capital_name() == "Brumeclaire",
		"Le retour restaure la cité solo")


func _verify_legacy(captures: String) -> void:
	var old := CityFixture.established(int(Time.get_unix_time_from_system()))
	_expect(Store.new(_test_folder.path_join("ancienne")).save(old), "Sauvegarde antérieure au carnet")
	var game = _load_city("ancienne")
	_expect(game.tutorial.state.is_empty(), "Aucun parcours imposé à une cité existante")
	_expect_no_floating_iris(game, "cité existante")
	_check_page(game, "city")
	game._select_resource("bois")
	var reserve_help := _find_button(game.shell._reserve_panel, "?")
	_expect(reserve_help != null, "Le détail des réserves conserve son aide")
	if reserve_help != null:
		_check_page(game, "resource", reserve_help)
	game._select_resource("population")
	_check_page(game, "population")
	for mode in {"héros": "heroes", "unités": "units", "technologies": "research", "forge": "forge", "armurerie": "armory"}:
		game.city.visit_site("academie", mode)
		_check_page(game, {"héros": "heroes", "unités": "units", "technologies": "research", "forge": "forge", "armurerie": "armory"}[mode])
	game.heroes._open_hero_gallery(false)
	_check_page(game, "heroes")
	game.heroes._open_hero_detail("flamme")
	_check_page(game, "heroes")
	game.navigate("territoires")
	_check_page(game, "map")
	game.map.select_cell("0:0")
	_check_page(game, "settlement")
	game.map.focus_cell_details("1:0")
	_check_page(game, "tile")
	var deposit_help := _find_button(game.shell.options, "?")
	_expect(deposit_help != null, "La fiche intégrée du gisement possède son aide")
	if deposit_help != null:
		deposit_help.pressed.emit()
		_expect(game.tutorial.book.title.text == Text.PAGES.deposit[0], "La fiche du filon explique ses postes")
		game.tutorial.close_book()
	game.map.select_cell("-3:0")
	_check_page(game, "bot")
	game.valley_screen.open()
	_check_page(game, "valley")
	for tab in {"marché": "market", "chronique": "chronicle", "expéditions": "expedition"}:
		game.navigate(tab)
		_check_page(game, {"marché": "market", "chronique": "chronicle", "expéditions": "expedition"}[tab])
	_press(game.shell.options, "Campagnes")
	_check_page(game, "campaigns")
	game.tutorial.help_button.pressed.emit()
	var book = game.tutorial.book
	_press(book, Text.BOOK)
	await _capture(captures, "tutoriel-grimoire")
	await _check_book_footer(game, book)
	_press(book, Text.RULES)
	for id in Text.PAGES:
		_press(book, Text.PAGES[id][0])
		await _check_book_footer(game, book)
		_press(book, Text.BACK)
	_press(book, Text.BACK)
	for section: String in [Text.ORDERS, Text.HEROES, Text.UNITS, Text.RESOURCES]:
		_press(book, section)
		var entries: Dictionary = {Text.ORDERS: Catalog.FACTIONS, Text.HEROES: Catalog.HEROES,
			Text.UNITS: Catalog.UNITS, Text.RESOURCES: Tech.ESSENCES}[section]
		for spec: Dictionary in entries.values():
			_expect(_find_label(book, spec["name"]) != null, "Entrée du Grimoire · " + String(spec["name"]))
		if section == Text.ORDERS:
			var mottos := {"aube": "Gardons la mèche verte.", "cendres": "Sous la scorie, la veille.",
				"humains": "D’une arche à l’autre."}
			for id in mottos:
				var crest := book.find_child("Blason_" + id, true, false) as TextureRect
				_expect(crest != null and crest.texture.resource_path.ends_with("/" + id + "-blason.svg")
					and crest.modulate == Color.WHITE and _find_label(book, "« %s »" % mottos[id]) != null,
					"Le Grimoire présente le blason en couleurs et la devise · " + id)
			await _capture(captures, "direction-grimoire-ordres")
		if section == Text.RESOURCES:
			for id in World.RESOURCE_STOCK:
				_expect(_find_label(book, game.world.resource_name(id)) != null, "Ressource ordinaire · " + id)
		_press(book, Text.BACK)
	_press(book, Text.SETTINGS)
	await _check_book_footer(game, book)
	_press(book, Text.RESTART)
	_expect(game.tutorial.step_id() == "upgrade" and game.tutorial.book == null
		and game.city.inspecting and game.city.selected_site == "futaie", "Le réglage relance la visite guidée sur la futaie")
	game.navigate("marché")
	_expect(game.tutorial.resume_action_label() == "Améliorer la futaie", "La consigne reste accessible depuis la Chronique")
	_expect_no_floating_iris(game, "marché après relance")
	game.tutorial.help_button.pressed.emit()
	_expect(game.tutorial.book.title.text == Text.PAGES["market"][0], "Le « ? » du marché ouvre sa page")
	_press(game.tutorial.book, Text.CLOSE)
	game.tutorial.help_button.pressed.emit()
	_press(game.tutorial.book, Text.SETTINGS)
	_press(game.tutorial.book, "Jouer sans le guide")
	game.free()
	await process_frame
	game = _load_city("ancienne")
	await _settle_layout()
	_expect(game.tutorial.state.get("skipped") == true and game.tutorial.help_button.visible,
		"Passer termine durablement le guide et conserve l’aide")
	_expect_no_floating_iris(game, "guide passé")
	game.free()


func _check_book_footer(game: Control, book: Control) -> void:
	await _settle_layout()
	var close := _find_button(book, Text.CLOSE)
	var font := close.get_theme_font("font")
	var width := font.get_string_size(Text.CLOSE, HORIZONTAL_ALIGNMENT_LEFT, -1, close.get_theme_font_size("font_size")).x
	var inner_width := close.size.x - close.get_theme_stylebox("normal").get_minimum_size().x
	_expect(game.get_global_rect().encloses(close.get_global_rect()) and inner_width >= width,
		"« Revenir au jeu » tient sur une ligne dans la zone sûre · " + book.title.text)
