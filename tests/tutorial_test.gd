extends "res://tests/support/ui_test.gd"

const Game = preload("res://main.tscn")
const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Territory = preload("res://scripts/territory.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const Text = preload("res://scripts/tutorial/texts.gd")


func _run() -> void:
	root.content_scale_size = Vector2i(390, 844)
	root.size = Vector2i(390, 844)
	await process_frame
	var captures := _screenshot_dir()
	var game = _load_city("fondation")
	var guide = game.tutorial
	_expect(guide.state.get("phase") == "welcome", "La première ouverture présente Iris")
	await process_frame
	await process_frame
	_expect(root.get_visible_rect().encloses(guide.card.get_global_rect()), "L’accueil tient dans le portrait")
	for button in guide.card.find_children("*", "Button", true, false):
		_expect(button.size.x >= 44 and button.size.y >= 44, "Cible de l’accueil · " + button.text)
	await _capture(captures, "tutoriel-accueil")
	guide.input.text = "A"
	_press(guide.card, Text.FOUND)
	_expect(guide.state["phase"] == "welcome" and guide.error.text != "", "Le nom invalide peut être corrigé")
	guide.input.text = "Brumeclaire"
	_press(guide.card, Text.FOUND)
	_expect(game.capital_name() == "Brumeclaire" and guide.step_id() == "upgrade", "Le nom fonde la cité et démarre le parcours")
	game.submit_order(["release_worker", "serre"])
	_expect(guide.step_id() == "upgrade", "Une autre action réussie ne valide pas la consigne")
	guide.guide_to_action()
	await process_frame
	_expect(game.find_child("CibleDuGuide", true, false) != null, "L’action à toucher porte un contour")
	await _capture(captures, "tutoriel-etape")
	_press(game.shell.options, "Améliorer")
	_expect(guide.step_id() == "assign", "Le chantier valide la première étape")
	game.free()
	await process_frame
	game = _load_city("fondation")
	guide = game.tutorial
	_expect(guide.step_id() == "assign" and game.capital_name() == "Brumeclaire", "Le carnet et le nom survivent à la fermeture")
	guide.guide_to_action()
	_press_worker(game, "Ajouter_atelier")
	_expect(guide.step_id() == "assign", "Un poste déjà occupé ne valide rien")
	_press_worker(game, "Ajouter_serre")
	_expect(guide.step_id() == "claim", "Une affectation acceptée valide le poste")
	guide.guide_to_action()
	_press(game.shell.options, "Rattacher à Brumeclaire")
	_expect(guide.step_id() == "deposit", "La case est en cours de rattachement")
	game._advance_world(game.world.now + 90)
	guide.guide_to_action()
	var cell: String = game.map.selected_cell
	_expect(cell == guide.state.get("claimed"), "Iris retrouve le gisement de la case rattachée")
	_press_worker(game, "Ajouter_" + cell.replace(":", "_"))
	_expect(guide.step_id() == "research", "Un travailleur rejoint le gisement")
	guide.guide_to_action()
	_press(game.shell.options, "Rechercher")
	_expect(guide.step_id() == "recruit", "La recherche a commencé")
	guide.guide_to_action()
	_press(game.shell.options, "Recruter un garde")
	_expect(guide.step_id() == "battle", "L’unité est en formation")
	guide.guide_to_action()
	_press(game.heroes._hero_gallery, "Former Maëlys")
	_expect(guide.step_id() == "battle", "Former le chef ne valide pas le départ")
	game._advance_world(game.world.now + 60)
	guide.guide_to_action()
	_press(game.shell.options, "Engager le combat")
	_expect(guide.state["phase"] == "valley_later", "La fin solo laisse la caravane pour une future connexion")
	_check_page(game, "battle")
	_verify_valley(game)
	game.free()
	await process_frame
	await _verify_legacy(captures)
	_finish("accueil, actions, reprise, vallée, aides et Grimoire", ["fondation", "ancienne"])


func _load_city(folder: String) -> Control:
	var game = Game.instantiate()
	game.save_folder = _test_folder.path_join(folder)
	root.add_child(game)
	game.set_process(false)
	return game


func _check_page(game: Control, topic: String) -> void:
	var button: Button = game.tutorial.help_button
	_expect(button.is_visible_in_tree() and button.text == "?" and button.custom_minimum_size.x >= 44,
		"Une aide tactile est visible · " + topic)
	button.pressed.emit()
	var book = game.tutorial.book
	_expect(book.title.text == Text.PAGES[topic][0] and _find_label(book, Text.PAGES[topic][2]) != null,
		"Le bouton ouvre les règles de la bonne fiche · " + topic)
	_press(book, Text.CLOSE)


func _verify_valley(game: Control) -> void:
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
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report,
		{"ok": true, "request_id": id, "message": "En route", "due_at": seat_world.now + 90})
	_expect(game.tutorial.state["phase"] == "done", "La bonne réponse de caravane termine le parcours")
	var saved = Store.new(game.save_folder).load_world(game.world.now)
	_expect(saved.strategy_data[game.tutorial.KEY]["phase"] == "done", "La confirmation est aussi sauvegardée sur l’appareil")


func _verify_legacy(captures: String) -> void:
	var old := World.new(int(Time.get_unix_time_from_system()))
	_expect(Store.new(_test_folder.path_join("ancienne")).save(old), "Sauvegarde antérieure au carnet")
	var game = _load_city("ancienne")
	_expect(game.tutorial.state.is_empty() and not game.tutorial.card.visible, "Aucun accueil imposé à une cité existante")
	_check_page(game, "city")
	game._select_resource("bois")
	_check_page(game, "resource")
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
	for section: String in [Text.ORDERS, Text.HEROES, Text.UNITS, Text.RESOURCES]:
		_press(book, section)
		var entries: Dictionary = {Text.ORDERS: Catalog.FACTIONS, Text.HEROES: Catalog.HEROES,
			Text.UNITS: Catalog.UNITS, Text.RESOURCES: Tech.ESSENCES}[section]
		for spec: Dictionary in entries.values():
			_expect(_find_label(book, spec["name"]) != null, "Entrée du Grimoire · " + String(spec["name"]))
		if section == Text.RESOURCES:
			for id in World.STARTING_RESOURCES:
				_expect(_find_label(book, game.world.resource_name(id)) != null, "Ressource ordinaire · " + id)
		_press(book, Text.BACK)
	_press(book, Text.SETTINGS)
	_press(book, Text.RESTART)
	_expect(game.tutorial.step_id() == "upgrade" and game.tutorial.book == null, "Le réglage relance la visite guidée")
	game.navigate("marché")
	_expect(_find_label(game.tutorial.card, Text.PAGES.market[1]) != null, "La première visite explique le marché")
	_press(game.tutorial.card, Text.NEXT)
	_expect(_find_label(game.tutorial.card, Text.PAGES.market[2]) != null, "La seconde bulle donne un conseil")
	_press(game.tutorial.card, Text.GOT_IT)
	game.navigate("cité")
	game.navigate("marché")
	_expect(_find_label(game.tutorial.card, Text.PAGES.market[1]) == null, "Une page lue ne recommence pas")
	_press(game.tutorial.card, Text.SKIP)
	game.free()
	await process_frame
	game = _load_city("ancienne")
	_expect(game.tutorial.state.get("skipped") == true and not game.tutorial.card.visible
		and game.tutorial.help_button.visible, "Passer termine durablement le guide et conserve l’aide")
	game.free()
