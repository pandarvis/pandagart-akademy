extends "res://tests/support/ui_test.gd"

const Game = preload("res://main.tscn")
const Territory = preload("res://scripts/territory.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Goals = preload("res://scripts/academy_goals.gd")
const Fiche = preload("res://scripts/ui_fiche.gd")
const Daily = preload("res://scripts/daily_goals.gd")
const CityFixture = preload("res://tests/support/city_fixture.gd")
const HexMap = preload("res://scripts/territory_map.gd")
const Ui = preload("res://scripts/ui.gd")
const Motion = Ui.Motion
const TouchScroll = preload("res://scripts/touch_scroll.gd")
const DisplaySettings = preload("res://scripts/display_settings.gd")
const GuideText = preload("res://scripts/tutorial/texts.gd")
## Partie de démonstration (PC) : pas de section Vallée. Un iPhone relié l’ajoute après Notifications.
const SETTINGS_SECTIONS := ["SectionSon", "SectionAffichage", "SectionNotifications", "SectionAide", "SectionRetours", "SectionAPropos"]


func _run() -> void:
	# Ces scénarios sont écrits sur la géographie historique ; la vallée v2 a ses propres tests.
	HexMap.new_games = HexMap.HISTORIC
	root.content_scale_size = Vector2i(430, 932)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	var destination := _screenshot_dir()
	for dimensions in [Vector2i(390, 844), Vector2i(430, 932)]:
		root.size = dimensions
		await process_frame
		_expect(root.size == dimensions, "Dimensions de la fenêtre · %s" % dimensions)
		await _verify_components(dimensions.x, destination)
		var game := Game.instantiate()
		game.save_folder = _test_folder.path_join(str(dimensions.x))
		root.add_child(game)
		game.set_process(false)
		game.tutorial.skip()
		CityFixture.develop(game.world)
		await _verify_pages(game, dimensions.x, destination)
		await _verify_world_pages(game, dimensions.x, destination)
		await _verify_settings(game, dimensions.x)
		game.free()
		await _verify_settings_relaunch(_test_folder.path_join(str(dimensions.x)), dimensions.x)
	await _verify_motion()
	await _finish("ui_fiche", ["390", "430"])


func _verify_components(width: int, destination: String) -> void:
	var panel := Ui.panel(Ui.parchment(16, 12))
	root.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = 18
	panel.offset_right = -18
	panel.offset_top = -72
	panel.offset_bottom = -72
	var content := Ui.stack(8)
	panel.add_child(content)
	var heading := Fiche.header("Construire la Scierie du Val sur le Clos des Lanternes", "Devis",
		Fiche.ACADEMY, Callable())
	content.add_child(heading)
	var title := heading.find_child("Titre", true, false) as Label
	var body := Fiche.words("Les premiers postes ouvrent à la livraison.")
	content.add_child(body)
	var price := {"bois": 65, "ambre_de_lisiere": 15, "herbes": 12}
	var stocks := {"bois": 105, "ambre_de_lisiere": 1, "herbes": 72}
	var quote := Fiche.quote(price, stocks)
	content.add_child(quote)
	var wood := quote.get_node("Couts/bois") as Control
	var amber := quote.get_node("Couts/ambre_de_lisiere") as Control
	var herbs := quote.get_node("Couts/herbes") as Control
	var secondary := Fiche.button("Changer de bâtiment")
	secondary.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	content.add_child(secondary)
	var link := Fiche.link("Voir le chantier")
	content.add_child(link)
	var footer := Ui.stack(0)
	content.add_child(footer)
	var duration := Fiche.duration_chip(85)
	var command := Fiche.footer_button(footer, "Construire la Scierie du Val", Callable(), duration)
	Fiche.availability(command, "Manque 14 ambres")
	for frame in range(5):
		await process_frame
	var points := root.get_final_transform().get_scale().y
	_expect(absf(title.get_theme_font_size("font_size") * points - 21.0) <= 0.6,
		"Titre de 21 pt aux deux formats")
	_expect(absf(body.get_theme_font_size("font_size") * points - 15.0) <= 0.6,
		"Corps de 15 pt aux deux formats")
	var close := heading.get_node("Fermer") as Button
	_expect(title.get_line_count() >= 2 and title.get_global_rect().end.x <= close.get_global_rect().position.x,
		"Un titre long reste lisible et ne recouvre pas la fermeture")
	for button: Button in [close, secondary, link, command]:
		var target := (root.get_final_transform() * button.get_global_transform_with_canvas()) * Rect2(Vector2.ZERO, button.size)
		_expect(target.size.x >= 44 and target.size.y >= 44, "Cible de 44 pt · " + button.accessibility_name)
	_expect(is_equal_approx(_paint_height(command) * points, 38.0)
		and is_equal_approx(_paint_height(secondary) * points, 36.0)
		and is_equal_approx(_paint_height(close) * points, 36.0), "Commande visible 38/36 pt dans sa cible")
	_expect(link.icon == Ui.image("arrow") and link.get_theme_stylebox("normal").border_width_left == 0,
		"Le lien porte un chevron et le bouton secondaire garde son contour")
	var enough := wood.find_child("Valeur", true, false) as Label
	var short := amber.find_child("Valeur", true, false) as Label
	var missing := amber.find_child("Manque", true, false) as Label
	_expect(enough.text.replace(" ", "") == "105/65" and enough.get_theme_color("font_color") == Fiche.GREEN,
		"Les stocks suffisants sont verts")
	_expect(short.text.replace(" ", "") == "1/15" and short.get_theme_color("font_color") == Fiche.RED
		and missing.visible and missing.text == "Manque 14", "La pastille chiffre le manque en garance")
	_expect(is_equal_approx(wood.position.y, herbs.position.y)
		and is_equal_approx(amber.position.y, herbs.position.y)
		and absf(wood.size.y * points - 46.0) <= 1.0
		and absf(amber.size.y * points - 62.0) <= 1.0, "Trois pastilles de même rang, hauteur selon le stock · %s %s %s" % [
			wood.get_rect(), amber.get_rect(), herbs.get_rect()])
	var time_label := duration.find_child("Valeur", true, false) as Label
	var duration_label := duration.find_child("Libelle", true, false) as Label
	var location := duration.get_global_rect()
	_expect(duration_label.text == "Durée" and time_label.text == "1 min 25 s"
		and absf(time_label.get_theme_font_size("font_size") * points - 16.0) <= 0.6
		and (location.size * points).distance_to(Vector2(112, 38)) <= 1.0
		and location.end.x < command.get_global_rect().position.x
		and absf(location.get_center().y - command.get_global_rect().get_center().y) * points <= 1.0,
		"Pastille de durée centrée à gauche de l’ordre bloqué · %s %s" % [location, command.get_global_rect()])
	await _capture(destination, "lot-a-devis-%s" % width, true)
	Fiche.update_duration(duration, 70, true)
	Fiche.availability(command, "")
	for frame in range(3):
		await process_frame
	_expect(duration_label.text == "Restant" and time_label.text == "1 min 10 s"
		and duration.get_global_rect().is_equal_approx(location), "Le temps restant garde la place de la durée")
	Fiche.update_duration(duration, 0)
	_expect(time_label.text == "Immédiat", "Une fabrication sans délai affiche Immédiat")
	stocks["ambre_de_lisiere"] = 20
	stocks["bois"] = 12345678
	Fiche.update_quote(quote, price, stocks)
	_expect(not missing.visible and short.get_theme_color("font_color") == Fiche.GREEN,
		"Un changement de stock met à jour la même pastille")
	_expect(enough.text == "12345678 / 65", "Les grands stocks restent exacts")
	Fiche.update_quote(quote, {"herbes": 12, "bois": 10000000000, "fer": 4}, stocks)
	for frame in range(4):
		await process_frame
	var iron := quote.get_node("Couts/fer") as Control
	_expect(herbs.get_index() == 0 and wood.get_index() == 1 and quote.get_node_or_null("Couts/ambre_de_lisiere") == null
		and wood.get_global_rect().end.x <= quote.get_global_rect().end.x and iron.position.y > herbs.position.y,
		"Le devis garde l’ordre et replie les montants longs")
	panel.free()


func _paint_height(button: Button) -> float:
	var style := button.get_theme_stylebox("normal") as StyleBoxFlat
	return button.size.y + style.expand_margin_top + style.expand_margin_bottom


func _step_tween(node: Node, channel: StringName, seconds: float) -> void:
	var tween := node.get_meta(channel, null) as Tween if node.has_meta(channel) else null
	_expect(tween != null, "Transition présente · " + channel)
	if tween != null:
		tween.pause()
		tween.custom_step(seconds)


func _verify_motion() -> void:
	var reduced := [false]
	Motion.set_reduce_motion_reader(func() -> bool: return reduced[0])
	var host := Control.new()
	root.add_child(host)
	host.size = root.get_visible_rect().size
	var opener := Fiche.button("Ouvrir") as Motion.SoftButton
	host.add_child(opener)
	opener.position = Vector2(20, 30)
	opener.size = opener.get_combined_minimum_size()
	var sheet := Motion.DetailSheet.new()
	sheet.mount(host, Ui.box(Fiche.PAPER))
	host.add_child(sheet)
	sheet.position = Vector2(20, 220)
	sheet.size = Vector2(300, 240)
	var counter := Fiche.counter("Bois")
	host.add_child(counter)
	var gauge := Ui.progress_bar()
	host.add_child(gauge)
	gauge.max_value = 1.0
	var resting := sheet.global_position
	if Motion.has_movement():
		sheet.present(true)
		_expect(is_equal_approx(sheet.surface.global_position.y, resting.y + sheet.size.y),
			"Ouverture depuis le bas du feuillet")
		_step_tween(sheet, &"_ui_sheet", 0.17)
		_expect(is_equal_approx(sheet.surface.global_position.y, resting.y - 6.0), "Un dépassement de 6 pt à 170 ms")
		_step_tween(sheet, &"_ui_sheet", 0.091)
		sheet.begin_drag()
		sheet.drag_by(32.0)
		_expect(is_equal_approx(sheet.surface.global_position.y, resting.y + 32.0)
			and not sheet.should_dismiss(32.0, 0.0) and sheet.should_dismiss(17.0, 700.0),
			"Le feuillet suit le doigt, avec seuil et vitesse au lâcher")
		sheet.present(false, opener)
		_expect(sheet.surface.get_mouse_filter_with_override() == Control.MOUSE_FILTER_IGNORE
			and root.gui_get_focus_owner() == opener, "La sortie coupe le toucher et rend le focus immédiatement")
		_step_tween(sheet, &"_ui_sheet", 0.06)
		var closing := sheet.surface.global_position
		sheet.present(true)
		_expect(sheet.surface.global_position.is_equal_approx(closing), "La réouverture repart de la position de sortie")
		_step_tween(sheet, &"_ui_sheet", 0.261)
		_expect(sheet.surface.visible and sheet.surface.global_position.is_equal_approx(resting), "La sortie précédente ne masque pas la fiche rouverte")
		var target := opener.get_global_rect()
		opener.button_down.emit()
		_step_tween(opener, &"_ui_press", 0.071)
		_expect(is_equal_approx(opener.paint_scale, 0.96) and opener.get_global_rect().is_equal_approx(target),
			"La pression réduit le dessin et garde la cible")
		opener.button_up.emit()
		_step_tween(opener, &"_ui_press", 0.101)
		_expect(opener.paint_scale > 1.0 and opener.get_global_rect().is_equal_approx(target),
			"Le dessin rebondit au relâchement sans déplacer la cible")
		_step_tween(opener, &"_ui_press", 0.070)
		_expect(is_equal_approx(opener.paint_scale, 1.0), "Le bouton retrouve sa taille de repos")
		counter.set_total(105)
		_expect(Fiche.gain(host, "+12 bois", Vector2(80, 320), Vector2(60, 80)), "Une livraison peut déclencher un vol")
		var flight := host.get_child(-1) as Control
		_expect(flight.get_mouse_filter_with_override() == Control.MOUSE_FILTER_IGNORE, "Le gain ignore le toucher")
		counter.set_total(117, "", Motion.GAIN_COUNTER_DELAY)
		_step_tween(counter, &"_ui_counter", 0.04)
		_expect(is_zero_approx(counter._roll), "Le roulement attend le début du vol")
		_step_tween(counter, &"_ui_counter", 0.08)
		_expect(counter._roll > 0.0 and counter._roll < 1.0 and counter.total == 117, "Le compteur roule vers le total confirmé")
		counter.set_total(98)
		_step_tween(counter, &"_ui_counter", 0.03)
		Motion.gauge(gauge, 0.9)
		_step_tween(gauge, &"_ui_gauge", 0.06)
		_expect(gauge.value > 0.0 and gauge.value < 0.9, "La jauge lisse la mesure confirmée")
		sheet.present(false)
		_step_tween(sheet, &"_ui_sheet", 0.06)
		reduced[0] = true
		_step_tween(sheet, &"_ui_sheet", 0.01)
		_step_tween(counter, &"_ui_counter", 0.01)
		_step_tween(gauge, &"_ui_gauge", 0.01)
		_step_tween(flight, &"_ui_flight", 0.01)
		_expect(not sheet.surface.visible and is_equal_approx(counter._roll, 1.0)
			and is_equal_approx(gauge.value, 0.9) and flight.is_queued_for_deletion(),
			"Activer le mouvement réduit termine les transitions en cours")
	reduced[0] = true
	_expect(not Motion.has_movement(), "Préférence système de mouvement réduit")
	sheet.present(true)
	_expect(sheet.surface.global_position.is_equal_approx(resting) and is_zero_approx(sheet.surface.modulate.a),
		"En réduit, le feuillet s’ouvre sur place")
	_step_tween(sheet, &"_ui_sheet", 0.081)
	_expect(is_equal_approx(sheet.surface.modulate.a, 1.0), "Fondu réduit en 80 ms")
	sheet.begin_drag()
	sheet.drag_by(96.0)
	_expect(sheet.surface.global_position.is_equal_approx(resting), "En réduit, le geste conserve la géométrie")
	opener.button_down.emit()
	_expect(is_equal_approx(opener.paint_scale, 1.0), "En réduit, l’appui garde l’échelle")
	counter.set_total(10000, "10 k", Motion.GAIN_COUNTER_DELAY)
	_expect(is_equal_approx(counter._roll, 1.0) and counter.accessibility_name == "Bois · 10000"
		and not Fiche.gain(host, "+12 bois", Vector2.ZERO, Vector2.ONE), "En réduit, total exact et immédiat sans vol")
	Motion.set_reduce_motion_reader()
	host.free()


func _verify_pages(game: Control, width: int, destination: String) -> void:
	game.world.jobs.erase("construction")
	game.world.resources["ecus"] = 6.0
	game.world.resources["ambre_de_lisiere"] = 12.25
	game.world.resources["givre_de_scories"] = 12.0
	game.world.release_workers("futaie", 1_000)
	game.city.visit_site("academie", "bâtiment")
	await _verify_sheet(game, "academie", 1, destination, width)
	_press(game.shell.options, "Formation et ateliers")
	await _verify_sheet(game, "ateliers", 0, "", width)
	for caption in ["Recherches", "Forge", "Armurerie"]:
		var link := _find_button(game.shell.options, caption)
		_expect(link != null and game.shell.scroll.get_global_rect().encloses(link.get_global_rect()),
			"Destination visible dès l’ouverture de Formation et ateliers · " + caption)
	_press(game.shell.options, "Former un mage")
	await _verify_sheet(game, "formation", 1, "", width)
	_press(game, "Retour")
	_press(game, "Retour")
	_expect(game.city.academy_mode == "bâtiment", "Les retours depuis Formation ramènent à l’Académie")
	game.city.visit_site("serre")
	await _verify_sheet(game, "serre-disponible", 1, "", width)
	_expect(game.world.start_upgrade("serre"), "Le chantier de la Serre peut commencer")
	game.render(true)
	await _verify_sheet(game, "serre", 0, destination, width)
	game.city.visit_site("clos")
	# Parcelle dédiée : la fiche libre porte directement le devis de son seul bâtiment.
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
		_expect(game.world.worker_assignments()["futaie"] == before + 500,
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
	atlas["cities"]["1:1"] = {"name": "Bourg du Gué", "seat": "1", "population": 12_000,
		"food": 12_000.0, "specialty": "equilibre", "hungry": false}
	atlas["tiles"]["1:1"] = {"city": "1:1", "building": "prevot", "level": 1}
	game.map.select_cell("1:1")
	await _verify_surface(game.settlement._settlement_view, game.settlement._settlement_scroll, "bourg", 1, width)
	await _capture(destination, "bourg-%s" % width, true)
	_press(game.settlement._settlement_view, "Renommer")
	await _verify_surface(game.settlement._settlement_view, game.settlement._settlement_scroll, "bourg · renommage", 1, width)
	_press(game.settlement._settlement_view, "Annuler")
	game.map.select_cell("-3:0")
	await _verify_sheet(game, "cité rivale", 1, "", width)
	game.world.levels["academie"] = 2
	game.city.visit_site("porte")
	await _verify_sheet(game, "parcelle du marché", 1, "", width)
	_expect(_find_label(game.shell.options, "Le Marché des Halles rapporte des écus et chaque niveau ouvre une route commerciale.") != null
		and _find_button(game.shell.options, "Nouvelle route") == null,
		"La parcelle explique à quoi sert le marché avant sa construction")
	game.world.lots["porte"] = "marche"
	game.world.lot_levels["porte"] = 1
	game.render(false)
	await _verify_sheet(game, "marche", 1, destination, width)
	var open := _find_button(game.shell.options, "Nouvelle route")
	_expect(open != null and not open.disabled, "La fiche du marché bâti propose de tracer une route")
	game.world.strategy_data["heroes"]["flamme"] = true
	Strategy.select_hero(game.world, "flamme")
	game.world.strategy_data["units"]["garde"] = 3
	game.world.resources["vivres"] = 90_000.0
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
	# Un seul monde : la fiche de la vallée n’a plus de formulaire ni d’action de mode.
	await _verify_sheet(game, "vallee", 0, "", width)
	game._valley._profile = {"address": "vallee.local", "port": 18910, "seat": 1, "code": "lanterne"}
	game._valley.state = "retrying"
	game.valley_screen.show_waiting()
	var waiting := game.valley_screen._wait_overlay as Control
	for frame in range(5):
		await process_frame
	var card := waiting.find_child("CarteAttente", true, false) as Control
	var retry := _find_button(waiting, "Réessayer maintenant")
	var to_window := root.get_final_transform()
	_expect(card != null and Rect2(Vector2.ZERO, Vector2(root.size)).encloses(to_window * card.get_global_rect()),
		"%d · la carte d’attente tient dans l’écran" % width)
	_expect(retry != null and (to_window * retry.get_global_rect()).size.y >= 44.0,
		"%d · « Réessayer maintenant » est une cible de 44 points" % width)
	_expect(_find_label(waiting, "La vallée est hors de portée") != null, "%d · l’écran d’attente nomme la situation" % width)
	game.valley_screen.close_waiting()
	game._valley.state = "idle"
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
	if DisplayServer.get_name() != "headless" and game.shell.sheet.progress < 1.0:
		await create_timer(0.23).timeout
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


## Écran Réglages : bouton ⚙ du bandeau sur les écrans principaux, sections, gestes de retour,
## Grimoire et guide, réglage des animations.
func _verify_settings(game: Control, width: int) -> void:
	game.safe_insets = Vector4i(0, 59, 0, 34)
	game.shell.fit_safe_area()
	game.tutorial.close_book()
	var points := root.get_final_transform().get_scale().y
	var view := game.get_viewport_rect()
	var gear: Button = game.shell.settings_button
	for tab: String in ["cité", "territoires", "diplomatie", "expéditions", "chronique"]:
		game.navigate(tab)
		for frame in 3:
			await process_frame
		var rect := gear.get_global_rect()
		_expect(gear.is_visible_in_tree() and gear.accessibility_name == "Réglages",
			"%d · le bouton ⚙ est visible · %s" % [width, tab])
		_expect(rect.size.x * points >= 43.9 and rect.size.y * points >= 43.9,
			"%d · ⚙ offre une cible d’au moins 44 pt · %s (%.1f × %.1f pt)" % [width, tab, rect.size.x * points, rect.size.y * points])
		_expect(view.encloses(rect) and rect.position.y >= 59 and rect.end.x <= view.end.x - 8,
			"%d · ⚙ reste dans les marges sûres · %s %s" % [width, tab, rect])
		var neighbours: Array[Control] = []
		# Sur la carte épurée, les barres des compteurs sont masquées et ⚙ rejoint le bandeau.
		_expect(game.shell._resource_bar.visible == (tab != "territoires"),
			"%d · barres des compteurs %s · %s" % [width, "masquées" if tab == "territoires" else "visibles", tab])
		for counter: Button in game.shell._counter_buttons.values():
			if counter.is_visible_in_tree():
				neighbours.append(counter)
		# Écran Cité épuré : plus de bandeau Académie / Plan / photo à côté de ⚙.
		_expect(game.find_child("BandeauCite", true, false) == null, "%d · pas de bandeau de la cité · %s" % [width, tab])
		if game.tutorial.help_button.is_visible_in_tree():
			neighbours.append(game.tutorial.help_button)
		for other: Control in neighbours:
			_expect(not rect.intersects(other.get_global_rect()),
				"%d · ⚙ ne recouvre pas « %s » · %s" % [width, other.accessibility_name if other is Button else other.name, tab])
		for counter: Button in game.shell._counter_buttons.values():
			_expect(counter.get_global_rect().size.x * points >= 44.0,
				"%d · le compteur %s garde sa cible à côté de ⚙ · %s" % [width, counter.name, tab])
		gear.pressed.emit()
		await process_frame
		var screen: Control = game.settings
		_expect(screen.visible and screen.get_global_rect().encloses(view) and screen.get_index() == game.get_child_count() - 1,
			"%d · ⚙ ouvre l’écran Réglages par-dessus %s" % [width, tab])
		_expect(game.view == tab, "%d · l’écran d’origine reste en place sous les Réglages · %s" % [width, tab])
		screen.close()
		_expect(not screen.visible and game.view == tab, "%d · fermer les Réglages ramène à %s" % [width, tab])

	game.navigate("cité")
	await process_frame
	gear.pressed.emit()
	var screen: Control = game.settings
	for frame in 3:
		await process_frame
	for id: String in SETTINGS_SECTIONS:
		var section := screen.find_child(id, true, false) as Control
		_expect(section != null and section.is_visible_in_tree(), "%d · section %s présente" % [width, id])
	var sections := []
	for child in screen.body.get_children():
		if String(child.name).begins_with("Section"):
			sections.append(String(child.name))
	_expect(sections == SETTINGS_SECTIONS, "%d · ordre des sections : %s" % [width, sections])
	# iPhone relié : la section Vallée rappelle la cité de l’appareil, sans aucun bouton de mode.
	game.valley_only = true
	game.launch_mode = {"kind": "vallee", "link": {"address": "127.0.0.1", "port": 1, "seat": 1, "code": "lanterne"}}
	screen.rebuild()
	await process_frame
	var valley_section := screen.find_child("SectionVallee", true, false) as Control
	_expect(valley_section != null and valley_section.get_index() == screen.find_child("SectionNotifications", true, false).get_index() + 2
		and valley_section.find_children("*", "Button", true, false).is_empty()
		and _find_label(valley_section, "Cet iPhone est relié à la Cité 1.") != null,
		"%d · section Vallée d’un iPhone relié : sa cité, sans bouton" % width)
	game.valley_only = false
	game.launch_mode = {"kind": "solo", "link": {}}
	screen.rebuild()
	await process_frame
	var back := _find_button(screen, "Retour")
	_expect(back != null and back.text == "‹" and back.accessibility_name == "Retour depuis Réglages"
		and back.get_global_rect().size.y * points >= 43.9, "%d · retour ‹ en tête des Réglages" % width)
	_expect(screen.scroll is TouchScroll, "%d · les Réglages défilent d’un doigt (touch_scroll.gd)" % width)
	_expect(screen.body.get_combined_minimum_size().x <= screen.scroll.size.x + 0.5,
		"%d · les Réglages tiennent en largeur" % width)
	for link: String in [GuideText.GUIDED_RESTART, "Ouvrir le Grimoire", "Envoyer un retour"]:
		var button := _find_button(screen, link)
		_expect(button != null and button.get_global_rect().size.y * points >= 43.9, "%d · « %s » atteignable" % [width, link])
	_expect(_find_button(screen, GuideText.GUIDED_SKIP) == null, "%d · guide déjà passé : pas de « %s »" % [width, GuideText.GUIDED_SKIP])
	var range: float = screen.scroll.get_v_scroll_bar().max_value - screen.scroll.size.y
	if range > 4.0:
		var start: Vector2 = screen.scroll.get_global_rect().get_center()
		await _swipe(start, start - Vector2(0, 220))
		_expect(screen.scroll.scroll_vertical > 0 and screen.visible, "%d · un glisser d’un doigt fait défiler les Réglages" % width)
		screen.scroll.velocity = 0.0
		screen.scroll.scroll_vertical = 0

	# Affichage : « Réduire les animations » est mémorisé à côté de la sauvegarde et lu par ui_motion.gd.
	var path := DisplaySettings.path_in(game.save_folder)
	var reduce := screen.find_child("ReduireAnimations", true, false) as CheckButton
	var status := screen.find_child("EtatAnimations", true, false) as Label
	_expect(reduce != null and not reduce.button_pressed and status != null and status.text == Motion.motion_status(),
		"%d · Affichage : réglage éteint et état des animations en lecture seule" % width)
	if reduce != null:
		reduce.button_pressed = true
		_expect(DisplaySettings.saved_reduce_motion(path) and Motion.Transition.reduced_by_game()
			and Motion.motion_state() == "jeu" and status.text == Motion.motion_status()
			and status.text.begins_with("Animations : réduites (jeu)"),
			"%d · « Réduire les animations » est mémorisé et réduit les animations · %s" % [width, status.text])
		reduce.button_pressed = false
		_expect(not DisplaySettings.saved_reduce_motion(path) and not Motion.Transition.reduced_by_game()
			and status.text == Motion.motion_status(), "%d · le réglage se rallume sans reste" % width)

	# Aide : le Grimoire s’ouvre au-dessus des Réglages ; le guide se relance ou se passe.
	_press(screen, "Ouvrir le Grimoire")
	var book: Control = game.tutorial.book
	_expect(is_instance_valid(book) and book.is_visible_in_tree() and book.get_index() > screen.get_index()
		and book.title.text == GuideText.BOOK, "%d · « Ouvrir le Grimoire » ouvre son sommaire au-dessus des Réglages" % width)
	game.tutorial.close_book()
	_expect(screen.visible, "%d · fermer le Grimoire ramène aux Réglages" % width)
	_press(screen, GuideText.GUIDED_RESTART)
	_expect(not screen.visible and game.coach.active(), "%d · « %s » ferme les Réglages et relance le guide" % [width, GuideText.GUIDED_RESTART])
	gear.pressed.emit()
	_press(screen, GuideText.GUIDED_SKIP)
	_expect(screen.visible and not game.coach.active() and _find_button(screen, GuideText.GUIDED_SKIP) == null,
		"%d · « %s » passe le guide et reste sur les Réglages" % [width, GuideText.GUIDED_SKIP])

	# Retour arrière : touche Échap, puis glisser depuis le bord gauche.
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape, true)
	_expect(not screen.visible, "%d · Échap ferme les Réglages" % width)
	gear.pressed.emit()
	var middle := Vector2(view.size.x * 0.5, view.size.y * 0.55)
	await _swipe(middle, middle + Vector2(140, 6))
	_expect(screen.visible, "%d · un glisser au milieu de l’écran ne ferme pas les Réglages" % width)
	var edge := Vector2(4, view.size.y * 0.55)
	await _swipe(edge, edge + Vector2(110, 10))
	_expect(not screen.visible, "%d · glisser depuis le bord gauche ferme les Réglages" % width)
	game.safe_insets = Vector4i.ZERO
	game.shell.fit_safe_area()


## Glisser d’un doigt en coordonnées de la fenêtre, comme un vrai toucher (Input.parse_input_event).
func _swipe(from: Vector2, to: Vector2) -> void:
	_window_finger(InputEventScreenTouch.new(), from, Vector2.ZERO, true)
	var previous := from
	for step in 6:
		var point := from.lerp(to, (step + 1) / 6.0)
		_window_finger(InputEventScreenDrag.new(), point, point - previous, true)
		previous = point
		await process_frame
	_window_finger(InputEventScreenTouch.new(), to, Vector2.ZERO, false)
	await process_frame


func _window_finger(event: InputEvent, at: Vector2, relative: Vector2, down: bool) -> void:
	event.index = 0
	event.position = root.get_final_transform() * at
	event.window_id = root.get_window_id()
	if event is InputEventScreenTouch:
		event.pressed = down
	else:
		event.relative = relative
		event.screen_relative = relative
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## « Réduire les animations » est respecté au lancement suivant, puis rendu à la fermeture de la partie.
func _verify_settings_relaunch(folder: String, width: int) -> void:
	var path := DisplaySettings.path_in(folder)
	_expect(DisplaySettings.set_reduce_motion(path, true), "%d · réglage des animations écrit" % width)
	DisplaySettings.release()
	_expect(not Motion.Transition.reduced_by_game(), "%d · sans partie ouverte, le réglage n’agit plus" % width)
	var game := Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	_expect(Motion.Transition.reduced_by_game() and Motion.motion_state() == "jeu",
		"%d · « Réduire les animations » est appliqué dès le lancement" % width)
	game.settings.open()
	var reduce := game.settings.find_child("ReduireAnimations", true, false) as CheckButton
	_expect(reduce != null and reduce.button_pressed, "%d · l’interrupteur reflète le réglage mémorisé" % width)
	game.free()
	_expect(not Motion.Transition.reduced_by_game(), "%d · la fermeture de la partie rend la main à ui_motion.gd" % width)
	DirAccess.remove_absolute(path)
	await process_frame
