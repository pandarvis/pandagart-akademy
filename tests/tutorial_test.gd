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
const FirstSteps = preload("res://scripts/first_steps.gd")
const Link = preload("res://scripts/valley_link.gd")
const WhatsNewCard = preload("res://scripts/screens/whats_new_card.gd")

const EXPECTED_RULES := {
	"expedition": ["1 crédit de butin réservé au départ", "8 crédits par capitale", "1 crédit toutes les 3 h",
		"Sans crédit, la victoire compte quand même, sans butin."],
	"battle": ["Les victoires contre un repaire et les victoires communes sur l’Atlas comptent pour le Conseil.",
		"objectifs du jour et les quêtes"],
	"campaigns": ["un renfort préventif pendant la marche ennemie", "même si le site est sans garnison",
		"Le jeu vous avertit si le renfort arrivera après l’assaut.",
		"Reprendre une case à un bot ne coûte aucun crédit de butin."],
	"population": ["Les blessés de retour entrent en capitale ou au bourg selon les places libres.",
		"Les autres attendent en convalescence.", "Chaque heure", "1 repas par blessé admis"],
}


func _run() -> void:
	root.content_scale_size = Vector2i(390, 844)
	root.size = Vector2i(390, 844)
	await process_frame
	var captures := _screenshot_dir()
	await _verify_iris_city(captures)
	await _verify_no_floating_iris()
	await _verify_title(captures)
	await _verify_title_valley()
	var game = _load_city("fondation")
	var guide = game.tutorial
	_expect(guide.state.get("phase") == "guided" and guide.state.get("route") == guide.ROUTE
		and guide.step_id() == "build_futaie",
		"La première ouverture commence le parcours des premières minutes sans carte d’accueil")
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
	_expect(game.find_child("CibleDuGuide", true, false) != null, "L’action conseillée porte un contour discret")
	var paper := game.shell.sheet.surface.get_theme_stylebox("panel") as StyleBoxTexture
	_expect(paper != null and paper.texture.resource_path.ends_with("/cadre-parchemin.svg")
		and paper.get_texture_margin(SIDE_LEFT) == 24, "La fiche coulissante possède un cadre neuf tranches")
	await _capture(captures, "direction-fiche-parchemin")
	await _capture(captures, "tutoriel-etape")
	_press_worker(game.shell.options, "Batiment_futaie")
	_press(game.shell.footer, "Construire la Futaie")
	_expect(guide.step_id() == "upgrade", "Le premier chantier ouvre l’objectif de la première amélioration")
	var work: Dictionary = game.world.jobs.get("construction", {})
	_expect(int(work.get("end", 0)) - game.world.founded_at <= 30, "La Futaie est livrée en moins de 30 secondes")
	game.free()
	await process_frame
	game = _load_city("fondation")
	guide = game.tutorial
	_expect(guide.step_id() == "upgrade" and game.capital_name() == "Brumeclaire", "Le carnet et le nom survivent à la fermeture")
	work = game.world.jobs["construction"]
	game._advance_world(int(work["end"]))
	game.render(true)
	_expect(game.world.worker_assignments().get("futaie", 0) == 1_000 and game.world.production_rates()["bois"] > 0.0,
		"Le bois arrive dès la livraison de la Futaie")
	_expect(guide.resume_action_label() == "Améliorer la futaie", "La Chronique propose la première amélioration")
	game.city.visit_site("futaie")
	await _settle_layout()
	_expect(_find_label(game.shell.options, "Construction terminée") != null, "La fiche annonce d’abord la livraison de la Futaie")
	await _capture(captures, "tutoriel-futaie-livree")
	game.dismiss_details()
	guide.guide_to_action()
	await _settle_layout()
	var improve := _find_button(game.shell.footer, "Améliorer la Futaie")
	_expect(improve != null and not improve.disabled and improve.has_node("CibleDuGuide"),
		"La première amélioration est mise en valeur, sans rien imposer")
	await _capture(captures, "tutoriel-etape-2")
	_press(game.shell.footer, "Améliorer la Futaie")
	_expect(guide.step_id() == "academy", "L’amélioration lancée ouvre l’objectif de l’Académie")
	work = game.world.jobs["construction"]
	_expect(int(work["end"]) - int(work["start"]) <= 60, "La Futaie II se construit en moins d’une minute")
	game._advance_world(int(work["end"]))
	game.render(true)
	_expect(guide.resume_action_label() == "Agrandir l’Académie", "La Chronique propose l’Académie niveau II")
	guide.guide_to_action()
	await _settle_layout()
	var academy := _find_button(game.shell.footer, "Améliorer l’Académie")
	_expect(academy != null and academy.has_node("CibleDuGuide"), "L’Académie conseillée porte le contour")
	_press(game.shell.footer, "Améliorer l’Académie")
	_expect(guide.step_id() == "pillagers", "Le chantier de l’Académie ouvre l’objectif des pillards")
	work = game.world.jobs["construction"]
	game._advance_world(int(work["end"]))
	game.render(true)
	_expect(game.world.building_level("academie") == 2 and game.world.now - game.world.founded_at < 6 * 60,
		"L’Académie atteint le niveau II en moins de six minutes")
	var arrival = game.heroes.arrival
	_expect(arrival != null and arrival.hero_id == "flamme" and Strategy.selected_hero(game.world) == "flamme"
		and Strategy.army(game.world)["garde"] == FirstSteps.GUARDS,
		"Maëlys rejoint gratuitement l’Académie avec cinq gardes, avec sa scène d’arrivée")
	await _capture(captures, "tutoriel-arrivee-maelys")
	var center: Vector2 = root.get_visible_rect().get_center()
	_send_mouse_button(center, true)
	_send_mouse_button(center, false)
	await create_timer(0.3).timeout
	_expect(game.heroes.arrival == null and guide.resume_action_label().is_empty()
		and Route.lesson(game, Text.STEPS[3], guide.state)[0] == Text.PILLAGERS_WAIT,
		"Un toucher ferme l’arrivée ; rien n’est proposé avant l’arrivée des pillards")
	game._advance_world(game.world.now + FirstSteps.PILLAGERS_DELAY)
	game.render(true)
	var camp := Strategy.pillagers(game.world)
	_expect(camp.get("status") == "threat" and camp.get("tile") == Route.FIRST_CELL,
		"Une bande de pillards campe sur le Bois des Lanternes, à côté de la capitale")
	_expect(guide.resume_action_label() == "Chasser les pillards", "La Chronique propose de chasser les pillards")
	game.navigate("territoires")
	game.map.focus_cell_details(Route.FIRST_CELL)
	await _settle_layout()
	_expect(_find_button(game.shell.options, "Chasser les pillards") != null
		and _find_button(game.shell.footer, "Rattacher à Brumeclaire") == null,
		"La case des pillards propose le combat et attend leur départ pour le rattachement")
	await _capture(captures, "tutoriel-pillards-carte")
	_press(game.shell.options, "Chasser les pillards")
	await _settle_layout()
	_expect(_find_label(game.shell.options, FirstSteps.HERO_TIP) != null, "Une ligne explique l’attaque spéciale de Maëlys")
	var engage := _find_button(game.shell.footer, "Engager le combat")
	_expect(engage != null and not engage.disabled and engage.has_node("CibleDuGuide"),
		"Le départ contre les pillards est mis en valeur")
	await _capture(captures, "tutoriel-pillards-depart")
	_press(game.shell.footer, "Engager le combat")
	_expect(guide.step_id() == "claim", "Le départ contre les pillards ouvre l’objectif du rattachement")
	game._advance_world(game.world.now + 30)
	game.render(true)
	_check_page(game, "battle")
	await _capture(captures, "tutoriel-pillards-bataille")
	game._advance_world(game.world.now + 150)
	var battle := Strategy.battle(game.world)
	var report: Dictionary = battle.get("report", {})
	_expect(report.get("winner") == "attacker" and float(report.get("duration_seconds", 0)) >= 30.0
		and float(report.get("duration_seconds", 999)) <= 180.0,
		"Maëlys et ses gardes chassent les pillards en moins de trois minutes")
	_expect(Strategy.pillagers(game.world).get("status") == "defeated", "La case des pillards est libérée")
	game.render(true)
	await _capture(captures, "tutoriel-pillards-resultat")
	game.navigate("cité")
	guide.guide_to_action()
	await _settle_layout()
	_expect(game.map.selected_cell == Route.FIRST_CELL, "Le rattachement conseillé est la case libérée")
	_press(game.shell.footer, "Rattacher à Brumeclaire")
	game.render(true)
	_expect(guide.state["phase"] == "valley_later" and guide.resume_action_label().is_empty(),
		"Le rattachement termine le parcours solo et laisse la caravane pour une future vallée")
	_expect(game.world.now - game.world.founded_at < 10 * 60, "Les premières minutes tiennent en moins de dix minutes")
	await _verify_first_visit(game, captures)
	await _verify_valley(game, captures)
	game.free()
	await process_frame
	await _verify_legacy(captures)
	_finish("titre, accueil, actions, reprise, vallée, aides et Grimoire", ["titre", "fondation", "ancienne"])


## Le projet s’ouvre sur l’écran de chargement (chargement.tscn), qui passe la main à l’écran titre.
func _launched_title() -> PackedScene:
	var launch := load(ProjectSettings.get_setting("application/run/main_scene")) as PackedScene
	var first := launch.instantiate()
	var next: Variant = first.get("next_scene")
	first.free()
	if next is String and not (next as String).is_empty():
		_expect(next == "res://titre.tscn", "L’écran de chargement mène à l’écran titre")
		return load(next) as PackedScene
	return launch


func _verify_title(captures: String) -> void:
	var previous_canvas := root.content_scale_size
	root.content_scale_size = Vector2i(430, 932)
	var launch := _launched_title()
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


## Un seul monde : l’écran titre ne propose qu’une entrée, jamais de mode (solo, « à deux »). Relié à
## sa cité, il ouvre la vallée derrière l’écran d’attente ; sans liaison, un message remplace l’entrée.
func _verify_title_valley() -> void:
	var previous_canvas := root.content_scale_size
	root.content_scale_size = Vector2i(430, 932)
	var launch := _launched_title()
	var folder := _test_folder.path_join("titre-vallee")
	DirAccess.make_dir_recursive_absolute(folder)
	for mode in ["solo", "vallee", "sans_liaison"]:
		var title := launch.instantiate()
		title.save_folder = folder
		if mode != "solo":
			title.launch_mode = {"kind": mode, "link": _test_link() if mode == "vallee" else {}}
		root.add_child(title)
		await _settle_layout()
		# La modale de nouveautés peut s’ouvrir avec un profil de test neuf.
		for child: Node in title.get_children():
			if child is WhatsNewCard:
				child.confirmed.emit()
				await _settle_layout()
		var buttons := title.find_children("*", "Button", true, false).filter(func(button: Button) -> bool:
			return button.is_visible_in_tree())
		var captions := buttons.map(func(button: Button) -> String: return button.text)
		_expect(not captions.has("Rejoindre la vallée à deux") and not captions.has("Votre vallée")
			and captions.size() == (0 if mode == "sans_liaison" else 1),
			"Titre %s : aucune commande de mode (%s)" % [mode, captions])
		match mode:
			"vallee":
				_expect(captions == ["Entrer à l’Académie"] and title.find_child("IllustrationTitre", true, false).visible
					and title.find_child("SurvolCite", true, false) == null,
					"Titre relié : l’entrée seule sur l’illustration, aucune partie locale survolée")
			"sans_liaison":
				var notice := title.find_child("SansLiaison", true, false) as Control
				var to_phone := root.get_final_transform()
				_expect(notice != null and notice.is_visible_in_tree() and _find_label(notice, "Cet iPhone n’est relié à aucune cité") != null
					and Rect2(Vector2.ZERO, Vector2(430, 932)).encloses(to_phone * notice.get_global_rect()),
					"Sans liaison, le titre affiche « Cet iPhone n’est relié à aucune cité » à la place de l’entrée (%s, %s)" % [notice.get_global_rect() if notice != null else null, notice.is_visible_in_tree() if notice != null else false])
				# Le déploiement dépose la liaison pendant que l’écran est ouvert : l’entrée apparaît.
				_expect(Link.write(folder.path_join(Link.FILE), _test_link()) == OK, "Liaison déposée")
				title._check_link()
				await _settle_layout()
				var enter := _find_button(title, "Entrer à l’Académie")
				_expect(enter != null and enter.is_visible_in_tree() and title.find_child("SansLiaison", true, false) == null
					and title.launch_mode["kind"] == "vallee",
					"La liaison déposée remplace le message par l’entrée")
				DirAccess.remove_absolute(folder.path_join(Link.FILE))
		if mode != "vallee":
			title.free()
			continue
		# L’entrée ouvre la partie directement sur sa cité, derrière l’écran d’attente.
		current_scene = title
		var same_mode := func(node: Node) -> void:
			if node.scene_file_path == "res://main.tscn":
				node.set("save_folder", folder)
				node.set("launch_mode", {"kind": "vallee", "link": _test_link()})
		node_added.connect(same_mode)
		_find_button(title, "Entrer à l’Académie").pressed.emit()
		await scene_changed
		node_added.disconnect(same_mode)
		await process_frame
		var game := current_scene
		game.get("_valley").set_process(false)
		_expect(game.scene_file_path == "res://main.tscn" and game.find_child("AttenteVallee", true, false) != null
			and game.get("_valley").requested_seat() == 2,
			"Depuis le titre, la partie rejoint directement la Cité 2 derrière l’écran d’attente")
		_expect(not FileAccess.file_exists(folder.path_join("a.json")) and not FileAccess.file_exists(folder.path_join("b.json")),
			"Aucune partie solo n’est écrite par un iPhone relié")
		game.free()
	root.content_scale_size = previous_canvas


func _test_link() -> Dictionary:
	return {"address": "127.0.0.1", "port": 1, "seat": 2, "code": "ville-deux"}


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
		_legacy_funds(world)
		_expect(Store.new(_test_folder.path_join(folder)).save(world), "Sauvegarde du guide en ville")
		var game = _load_city(folder)
		var guide = game.tutorial
		await _settle_layout()
		_expect_no_floating_iris(game, "cité guidée · %d" % phone.x)
		# Sans bulle au-dessus du dock, la scène de la cité descend jusqu’aux onglets.
		var dock: Rect2 = game.find_child("NavigationRail", true, false).get_global_rect()
		var clear: Rect2 = game.shell.stage_space.get_global_rect()
		_expect(dock.position.y - clear.end.y <= 12.0, "La cité regagne la hauteur de la bulle · %d" % phone.x)
		# Écran Cité épuré : plus de « ? » sur la cité ; l’aide reste dans le Grimoire (⚙ → Aide) et les fiches.
		_expect(not guide.help_button.is_visible_in_tree(), "La cité n’affiche plus de « ? » · %d" % phone.x)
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
	_legacy_funds(world)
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
		# Écrans Territoires et Cité épurés : ni la carte ni la cité n’ont de « ? » ; le Grimoire reste
		# dans les Réglages.
		_expect(guide.help_button.is_visible_in_tree() == (tab not in ["territoires", "cité"]),
			"Le « ? » reste disponible hors de la carte et de la cité · " + tab)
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
	# Un seul monde : la fiche de la vallée n’offre ni formulaire ni choix de mode.
	for caption in ["Rejoindre la vallée", "Revenir en solo", "Changer de vallée / se déconnecter"]:
		_expect(_find_button(game.shell.options, caption) == null and _find_button(game.shell.footer, caption) == null,
			"La fiche de la vallée n’offre pas « %s »" % caption)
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
	_expect(_find_button(game.shell.options, "Revenir en solo") == null and game._remote_play,
		"En vallée, la fiche n’offre aucun retour en solo")
	# Moteur solo interne (tests) : il reste utilisable sans bouton.
	game._leave_valley()
	_expect(not game._remote_play and game.capital_name() == "Brumeclaire",
		"Le moteur solo interne restaure la cité locale")


func _verify_legacy(captures: String) -> void:
	var old := CityFixture.established(int(Time.get_unix_time_from_system()))
	_expect(Store.new(_test_folder.path_join("ancienne")).save(old), "Sauvegarde antérieure au carnet")
	var game = _load_city("ancienne")
	_expect(game.tutorial.state.is_empty(), "Aucun parcours imposé à une cité existante")
	_expect_no_floating_iris(game, "cité existante")
	# Écran Cité épuré : pas de « ? » sur la cité ; sa page s’ouvre depuis ⚙ → Aide → Grimoire.
	_expect(not game.tutorial.help_button.is_visible_in_tree(), "La cité n’affiche plus de « ? »")
	game.shell.settings_button.pressed.emit()
	_press(game.settings.find_child("SectionAide", true, false), "Ouvrir le Grimoire")
	_expect(game.tutorial.book != null, "⚙ → Aide ouvre le Grimoire")
	game.tutorial.close_book()
	if game.settings.visible:
		game.settings.close()
	game.tutorial.open_help("city")
	_expect(game.tutorial.book.title.text == Text.PAGES["city"][0], "La page de la cité reste dans le Grimoire")
	game.tutorial.close_book()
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
	# Écran Territoires épuré : pas de « ? » sur la carte ; sa page reste dans le Grimoire.
	_expect(not game.tutorial.help_button.is_visible_in_tree(), "La carte n’affiche plus de « ? »")
	game.tutorial.open_help("map")
	_expect(game.tutorial.book.title.text == Text.PAGES["map"][0]
		and "« Ma capitale »" in (game.tutorial.book.body.get_child(0) as Label).text,
		"La page de l’atlas reste dans le Grimoire et décrit la carte épurée")
	game.tutorial.close_book()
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


## Les carnets d’avant les premières minutes rapides (sans « route ») partaient de la
## dotation d’alors : Futaie, Serre, première étude et une demi-recrue.
func _legacy_funds(world: World) -> void:
	world.resources["bois"] = 96.0
	world.resources["herbes"] = 34.0
	world.resources["cristaux"] = 0.0
