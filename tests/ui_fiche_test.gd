extends "res://tests/support/ui_test.gd"

const Game = preload("res://main.tscn")
const Territory = preload("res://scripts/territory.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Goals = preload("res://scripts/academy_goals.gd")
const Fiche = preload("res://scripts/ui_fiche.gd")
const Daily = preload("res://scripts/daily_goals.gd")
const CityFixture = preload("res://tests/support/city_fixture.gd")


func _run() -> void:
	root.content_scale_size = Vector2i(430, 932)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	var destination := _screenshot_dir()
	for dimensions in [Vector2i(390, 844), Vector2i(430, 932)]:
		root.size = dimensions
		await process_frame
		_expect(root.size == dimensions, "Dimensions de la fenêtre · %s" % dimensions)
		var game := Game.instantiate()
		game.save_folder = _test_folder.path_join(str(dimensions.x))
		root.add_child(game)
		game.set_process(false)
		_press(game, "Jouer sans le guide")
		CityFixture.develop(game.world)
		await _verify_pages(game, dimensions.x, destination)
		await _verify_world_pages(game, dimensions.x, destination)
		game.free()
	await _finish("ui_fiche", ["390", "430"])


func _verify_pages(game: Control, width: int, destination: String) -> void:
	game.world.jobs.erase("construction")
	game.world.resources["ecus"] = 6.0
	game.world.resources["ambre_de_lisiere"] = 12.25
	game.world.resources["givre_de_scories"] = 12.0
	game.world.release_workers("futaie", 1)
	game.city.visit_site("academie", "bâtiment")
	await _verify_sheet(game, "academie", 1, destination, width)
	for caption in ["Recherches", "Forge", "Armurerie"]:
		var link := _find_button(game.shell.options, caption)
		_expect(link != null and game.shell.scroll.get_global_rect().encloses(link.get_global_rect()),
			"Destination visible dès l’ouverture de l’Académie · " + caption)
	_press(game.shell.options, "Former un mage")
	await _verify_sheet(game, "formation", 1, "", width)
	_press(game, "Retour")
	_expect(game.city.academy_mode == "bâtiment", "Le retour depuis Formation ouvre l’Académie")
	game.city.visit_site("serre")
	await _verify_sheet(game, "serre-disponible", 1, "", width)
	_expect(game.world.start_upgrade("serre"), "Le chantier de la Serre peut commencer")
	game.render(true)
	await _verify_sheet(game, "serre", 0, destination, width)
	game.city.visit_site("clos")
	await _verify_sheet(game, "parcelle", 1, "", width)
	for mode in ["technologies", "forge", "armurerie", "héros", "unités", "recherche"]:
		game.city.visit_site("academie", mode)
		var primary := 0 if mode in ["armurerie", "héros"] else 1
		await _verify_sheet(game, mode, primary, destination, width)
	game.city.visit_site("academie", "héros")
	_press(game, "Ouvrir la galerie des héros")
	var gallery := game.heroes._hero_gallery as Control
	if gallery != null:
		await _verify_surface(gallery, gallery._scroll, "galerie", 0, width)
		var hero := gallery.find_child("Heros_flamme", true, false) as Button
		_expect(hero != null, "La galerie donne accès à Maëlys")
		if hero != null:
			hero.pressed.emit()
			await _verify_surface(gallery, gallery._scroll, "héros · détail", 1, width)
		game.heroes.close_hero_gallery()
	else:
		_expect(false, "La galerie reste accessible depuis l’Académie")
	game._select_resource("population")
	await _verify_sheet(game, "population", 0, destination, width)
	var assign := game.find_child("Ajouter_futaie", true, false) as Button
	if assign != null and not assign.disabled:
		var before: int = game.world.worker_assignments()["futaie"]
		_touch_at(assign.get_global_transform_with_canvas() * (assign.size - Vector2(3, 3)))
		_expect(game.world.worker_assignments()["futaie"] == before + 1,
			"%s · le bord de la cible affecte un habitant à la Futaie" % width)
	else:
		_expect(false, "Un poste libre est accessible à la Futaie")
	Territory.map_state(game.world)["tiles"]["1:0"] = {"city": "0:0", "building": "scierie", "level": 1}
	game.map.focus_cell_details("1:0")
	var deposit := game.find_child("Ajouter_1_0", true, false) as Button
	_expect(deposit != null, "Le gisement propose l’affectation")
	if deposit != null:
		await _verify_surface(deposit.get_parent(), game.shell.scroll, "gisement · poste", 0, width)


func _verify_world_pages(game: Control, width: int, destination: String) -> void:
	game.map.focus_cell_details("1:-1")
	await _verify_sheet(game, "case", 1, destination, width)
	game.map.select_cell("0:0")
	await _verify_surface(game.settlement._settlement_view, game.settlement._settlement_scroll, "capitale", 1, width)
	var atlas := Territory.map_state(game.world)
	atlas["cities"]["1:1"] = {"name": "Bourg du Gué", "seat": "1", "population": 12,
		"food": 12.0, "specialty": "equilibre", "hungry": false}
	atlas["tiles"]["1:1"] = {"city": "1:1", "building": "prevot", "level": 1}
	game.map.select_cell("1:1")
	await _verify_surface(game.settlement._settlement_view, game.settlement._settlement_scroll, "bourg", 1, width)
	await _capture(destination, "bourg-%s" % width, true)
	_press(game.settlement._settlement_view, "Renommer")
	await _verify_surface(game.settlement._settlement_view, game.settlement._settlement_scroll, "bourg · renommage", 1, width)
	_press(game.settlement._settlement_view, "Annuler")
	game.map.select_cell("-3:0")
	await _verify_sheet(game, "cité rivale", 1, "", width)
	game.navigate("marché")
	await _verify_sheet(game, "marche", 1, destination, width)
	var money: float = game.world.resources["ecus"]
	game.world.resources["ecus"] = 0.0
	var purchase := _find_button(game.shell.options, "Achat")
	if purchase != null:
		purchase.grab_focus()
	_press(game.shell.options, "Achat")
	await _verify_sheet(game, "marché · achat", 1, "", width)
	var buy := _find_button(game.shell.footer, "Acheter")
	var missing := game.shell.options.find_child("Manque", true, false) as Label
	var amount := missing.get_parent().find_child("Valeur", true, false) as Label if missing != null else null
	_expect(buy != null and buy.disabled and missing != null and missing.visible
		and amount != null and amount.get_theme_color("font_color") == Fiche.RED,
		"Un achat trop cher indique le manque en garance")
	_expect(root.gui_get_focus_owner() == _find_button(game.shell.options, "Achat"),
		"La sélection Achat garde le focus après la mise à jour du devis")
	game.world.resources["ecus"] = money
	_press(game.shell.options, "Vente")
	game.world.strategy_data["heroes"]["flamme"] = true
	Strategy.select_hero(game.world, "flamme")
	game.world.strategy_data["units"]["garde"] = 3
	game.world.resources["vivres"] = 90.0
	game.navigate("expéditions")
	await _verify_sheet(game, "expedition", 1, destination, width)
	game.campaigns._open_campaigns("")
	await _verify_sheet(game, "campagnes", 0, "", width)
	game.campaigns._compose_war("envoyer", "-3:0")
	await _verify_sheet(game, "campagnes · composition", 1, "", width)
	game.campaigns.clear_view()
	_expect(Strategy.start_battle(game.world, "foret", {"garde": 1}).get("ok", false), "La bataille de la fiche peut commencer")
	game.navigate("expéditions")
	game.render(false)
	await _verify_sheet(game, "bataille", 1, destination, width)
	_expect(game.shell.options.find_child("Initiative_attacker", true, false) != null,
		"La bataille conserve sa jauge de prochaine frappe")
	game.world.strategy_data.erase("battle")
	game.navigate("chronique")
	await _verify_sheet(game, "chronique", 0, destination, width)
	game.world.academy_goals.clear()
	Daily.open_day(game.world.academy_goals, Daily.day_at(game.world.now, 0), 1, [])
	Goals.note(game.world, "bois", 200)
	game.goals.open_daily("bois")
	await _verify_sheet(game, "objectifs", 1, destination, width)
	_expect(_find_button(game.shell.footer, "Réclamer") != null, "La prime sélectionnée dispose d’une action fixe")
	await _verify_reading_pages(game, width)
	game.navigate("territoires")
	game.valley_screen.open()
	await _verify_sheet(game, "vallee", 1, "", width)
	game._valley._profile = {"address": "vallee.local", "port": 18910, "seat": 1, "code": "lanterne"}
	game.valley_screen.show_cold_reconnect()
	var reconnect := game.valley_screen._cold_overlay as Control
	var body := reconnect.find_child("ContenuReconnexion", true, false) as ScrollContainer
	if body != null:
		await _verify_surface(reconnect, body, "reconnexion", 1, width)
		_press(reconnect, "Corriger la connexion")
		var code := reconnect.find_child("CodeVallee", true, false) as LineEdit
		if code != null:
			code.grab_focus()
		game.valley_screen.fit_keyboard(340)
		await _verify_surface(reconnect, game.valley_screen._cold_scroll, "reconnexion · correction", 1, width)
		var join := _find_button(reconnect, "Rejoindre la vallée")
		var to_window := root.get_final_transform()
		_expect(join != null and (to_window * join.get_global_rect()).end.y <= root.size.y - 340.0,
			"La connexion reste accessible au-dessus du clavier")
	else:
		_expect(false, "La reconnexion a un corps défilant")
	game.valley_screen.close_cold_reconnect()
	var remote_atlas := Territory.new_map(game.world.now, true)
	game._valley.state = "connecting"
	game._valley._deliver(game.world.snapshot(), {"seat": 2, "online": true, "level": 1}, remote_atlas,
		{"finished": [], "rivals": []}, {})
	game.navigate("territoires")
	game.caravan._open_caravan("")
	await _verify_sheet(game, "caravane", 1, "", width)
	_expect(game.caravan._caravan_submit.disabled and game.caravan._caravan_feedback.visible,
		"Une caravane vide affiche le motif")
	game.caravan._adjust_caravan_cargo("bois", 1)
	await process_frame
	_expect(not game.caravan._caravan_submit.disabled, "Un chargement valide rend l’envoi disponible")
	await _capture(destination, "caravane-%s" % width, true)
	game._valley.connection_path = ""
	game._leave_valley()


func _verify_reading_pages(game: Control, width: int) -> void:
	var report: Control = game.chronicle.report_view
	report.present({"seconds": 1500, "simulated_seconds": 1500, "sections": [],
		"recommendation": {"route": "chronicle", "label": "Ouvrir la Chronique"}})
	await _verify_surface(report, report._scroll, "bilan d’absence", 1, width)
	report.close()
	game.tutorial.open_help("market")
	var book := game.get_node("Grimoire") as Control
	await _verify_surface(book, book.scroll, "Grimoire", 1, width)
	game.tutorial.close_book()
	var image := Image.create_empty(40, 40, false, Image.FORMAT_RGBA8)
	image.fill(Color.BEIGE)
	game.feedback.present({"report": {}, "image": image})
	var feedback: CanvasLayer = game.feedback
	await _verify_surface(feedback._panel, feedback._scroll, "retour", 1, width)
	_expect(feedback._send.disabled and feedback._send_reason.visible, "Le formulaire indique pourquoi le retour est bloqué")
	feedback._close_sheet()


func _verify_sheet(game: Control, screen: String, expected: int, destination: String, width: int) -> void:
	var surface: Control = game.shell.sheet.surface
	await _verify_surface(surface, game.shell.scroll, screen, expected, width)
	_expect(game.shell.on_paper, "En-tête de feuillet · " + screen)
	var dock := game.find_child("NavigationRail", true, false) as Control
	_expect(game.get_viewport_rect().encloses(surface.get_global_rect())
		and dock != null and surface.get_global_rect().end.y <= dock.get_global_rect().position.y,
		"Feuillet au-dessus de la navigation · " + screen)
	if screen in ["academie", "serre", "technologies", "forge", "population",
			"case", "marche", "expedition", "bataille", "objectifs", "chronique", "caravane"]:
		await _capture(destination, "%s-%s" % [screen, width], true)


func _verify_surface(surface: Control, scroll: ScrollContainer, screen: String, expected: int, width: int) -> void:
	for frame in range(5):
		await process_frame
	if scroll.get_child_count() > 0:
		var content := scroll.get_child(0) as Control
		_expect(content.get_combined_minimum_size().x <= scroll.size.x, "%s · corps lisible en largeur" % screen)
	var primary := 0
	var bounds := surface.get_global_rect()
	for control: Control in surface.find_children("*", "Control", true, false):
		if not (control is Button or control is LineEdit or control is TextEdit) or not control.is_visible_in_tree():
			continue
		var button := control as Button
		if control.is_queued_for_deletion():
			continue
		var transform := root.get_final_transform() * control.get_global_transform_with_canvas()
		var target := transform * Rect2(Vector2.ZERO, control.size)
		_expect(target.size.x >= 44.0 and target.size.y >= 44.0,
			"%s %s · cible de %s (%s)" % [width, screen, control.accessibility_name, target.size])
		if button != null and button.get_meta("fiche_primary", false):
			primary += 1
			var rect := button.get_global_rect()
			_expect(bounds.encloses(rect) and not scroll.get_global_rect().intersects(rect), "Action fixe et visible · " + screen)
	_expect(primary == expected, "%s · %s action principale attendue · %s" % [width, expected, screen])
