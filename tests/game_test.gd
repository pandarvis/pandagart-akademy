extends "res://tests/support/ui_test.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const Game = preload("res://main.tscn")
const SafeArea = preload("res://scripts/safe_area.gd")
const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Ui = preload("res://scripts/ui.gd")
const Report = preload("res://scripts/absence_report.gd")


func _run() -> void:
	var screenshot_dir := _screenshot_dir()
	_verify_safe_area()
	await _verify_orchestration(screenshot_dir)
	await _verify_absence(screenshot_dir)
	_finish("orchestration, relance et bilan d’absence", ["absence"])


func _verify_safe_area() -> void:
	var screen := Vector2(390, 844)
	_expect(SafeArea.margins(Rect2(0, 59, 390, 751), screen) == Vector4i(0, 59, 0, 34),
		"La zone sûre portrait dégage les bords supérieur et inférieur")
	_expect(SafeArea.margins(Rect2(12, 0, 356, 844), screen) == Vector4i(12, 0, 22, 0),
		"Les marges latérales peuvent être asymétriques")
	_expect(SafeArea.margins(Rect2(Vector2.ZERO, screen), screen) == Vector4i.ZERO,
		"Un écran entièrement utilisable ne reçoit aucune marge de zone sûre")
	_expect(SafeArea.margins(Rect2(), screen) == Vector4i.ZERO,
		"Une zone sûre absente ne change pas la disposition")
	var canvas_to_screen := Transform2D(Vector2(3, 0), Vector2(0, 3), Vector2(0, 30))
	_expect(SafeArea.margins(Rect2(0, 177, 1170, 2253), Vector2(390, 824), canvas_to_screen)
		== Vector4i(0, 49, 0, 24), "Le calcul tient compte de l’échelle et des bandes du viewport")
	canvas_to_screen.origin = Vector2.ZERO
	_expect(SafeArea.margins(Rect2(0, 1, 1170, 2530), screen, canvas_to_screen) == Vector4i(0, 1, 0, 1),
		"Les marges fractionnaires sont arrondies vers l’intérieur de la zone sûre")


func _verify_motion(game: Control) -> void:
	_press(game, "Bois")
	_expect(game.shell.sheet.visible and game.shell.sheet.surface.visible and game.shell.sheet.progress < 1.0,
		"La fiche reçoit son contenu dès le début du mouvement")
	await create_timer(0.38).timeout
	await process_frame
	_expect(is_equal_approx(game.shell.sheet.progress, 1.0), "La fiche termine son ouverture")
	_press(game, "Fermer")
	_expect(not game.shell.sheet.visible and game.shell.sheet.surface.get_mouse_filter_with_override() == Control.MOUSE_FILTER_IGNORE,
		"La fermeture rend immédiatement la carte interactive")
	_press(game, "Herbes")
	await create_timer(0.38).timeout
	_expect(game.shell.sheet.visible and game.shell.sheet.surface.visible and game.shell.sheet_title.text == "Herbes",
		"Rouvrir pendant la fermeture garde la nouvelle fiche")
	var territories: Button = game.shell._tab_buttons["territoires"]
	_touch_button(territories)
	_expect(game.view == "territoires", "La nouvelle barre s’utilise au toucher")
	var emblem := territories.find_child("Emblem", true, false) as TextureRect
	await create_timer(0.055).timeout
	if emblem != null:
		_expect((not is_zero_approx(emblem.rotation)) == game.Ui.Motion.has_movement(),
			"L’emblème pivote avec le mouvement activé")
	await process_frame
	_press(game, "Expéditions")
	await create_timer(0.36).timeout
	await process_frame
	var current: Button = game.shell._tab_buttons["expéditions"]
	_expect(game.shell._nav_cursor.position.is_equal_approx(current.position + Vector2.ONE),
		"Après deux changements rapides, le repère s’aligne sur le dernier onglet")
	var current_emblem := current.find_child("Emblem", true, false) as TextureRect
	if emblem != null and current_emblem != null:
		_expect(is_zero_approx(emblem.rotation) and is_zero_approx(current_emblem.rotation),
			"Les emblèmes retrouvent leur pose après le changement d’onglet")
	_press(game, "Cité")
	await create_timer(0.24).timeout


func _verify_orchestration(screenshot_dir: String) -> void:
	if DisplayServer.get_name() == "headless":
		# Le pilote headless démarre avec une fenêtre carrée, indépendamment du format Windows.
		root.size = Vector2i(ProjectSettings.get_setting("display/window/size/window_width_override"),
			ProjectSettings.get_setting("display/window/size/window_height_override"))
	var game = Game.instantiate()
	game.save_folder = _test_folder
	root.add_child(game)
	await process_frame
	if not screenshot_dir.is_empty():
		_expect(game.shell.get("_nav_cursor") is Control, "La navigation possède un indicateur animé entre les onglets")
		_expect(game.shell.sheet.has_method("present"), "Les fiches peuvent entrer et sortir en douceur")
		await _verify_motion(game)
	_expect(game.get_viewport_rect().size.x < game.get_viewport_rect().size.y, "La partie Windows utilise le format portrait")
	_expect(game.find_child("CameraVille", true, false) is Camera3D, "La cité utilise une caméra Godot 3D native")
	_expect(game.city.stage.find_child("Voile", false, false) == null and game.city.stage.countryside().get_child_count() > 0,
		"Au premier niveau, la cité s’entoure de campagne, sans voile")
	_expect(_find_button(game, "Améliorer l’Académie") == null, "Les commandes du bâtiment sont masquées avant sélection")
	_expect_touch_style(_find_button(game, "Bois"))
	_expect_touch_style(_find_button(game, "Cité"))
	var dock := game.find_child("NavigationRail", true, false) as PanelContainer
	_expect(game.shell._tab_buttons.keys() == ["cité", "territoires", "diplomatie", "expéditions", "chronique"],
		"Le dock a cinq onglets dans l’ordre attendu")
	game.safe_insets = Vector4i(12, 59, 22, 34)
	game.shell.fit_safe_area()
	await process_frame
	await process_frame
	var bounds := SafeArea.bounds(game.size, game.safe_insets)
	var previous: Button
	for tab: Button in game.shell._tab_buttons.values():
		_expect(bounds.grow(1.0).encloses(tab.get_global_rect()), "L’onglet entier tient dans la zone sûre · " + tab.text)
		if previous != null:
			_expect(absf(tab.size.x - previous.size.x) <= 1.0 and is_equal_approx(previous.get_rect().end.x, tab.position.x),
				"Les onglets ont la même largeur et se touchent · " + tab.text)
		previous = tab
	game.safe_insets = Vector4i.ZERO
	game.shell.fit_safe_area()
	_expect(dock != null and dock.get_theme_stylebox("panel").get_border_width_min() == 0,
		"Le menu principal s’affiche sans liseré")
	var resource_rail := game.find_child("ResourceBar", true, false) as PanelContainer
	var resource_surface := resource_rail.get_theme_stylebox("panel") as StyleBoxFlat
	_expect(resource_surface.get_border_width_min() == 0 and resource_surface.bg_color == dock.get_theme_stylebox("panel").bg_color,
		"Le bandeau ressources reprend le fond sans liseré du menu")
	for id in game.shell._stock_buttons:
		var counter: Button = game.shell._stock_buttons[id]
		var emblem := counter.find_child("ResourceEmblem", true, false) as TextureRect
		_expect(emblem != null and emblem.texture.resource_path.ends_with("/resources/" + id + ".svg"),
			"La ressource utilise son emblème en relief · " + id)
	for id in game.shell._tab_buttons:
		var tab: Button = game.shell._tab_buttons[id]
		var emblem := tab.find_child("Emblem", true, false) as TextureRect
		_expect(emblem != null and emblem.texture is CompressedTexture2D
			and emblem.texture.resource_path.ends_with(".svg"), "L’onglet a un emblème SVG · " + id)
	_press(game, "Bois")
	_press(game, "Voir le camp de bûcherons")
	var shell_ref: WeakRef = weakref(game.shell)
	game.free()
	await process_frame
	await process_frame
	_expect(shell_ref.get_ref() == null, "Fermer la scène libère les mises à jour de la fiche ouverte")


func _verify_absence(screenshot_dir: String) -> void:
	# Relance complète de la scène avec une sauvegarde horodatée avant
	# l’instant présent, comme après huit heures d’absence.
	var seeded := CityFixture.established(int(Time.get_unix_time_from_system()) - 8 * 3600)
	seeded.start_upgrade("futaie")
	seeded.start_training()
	seeded.start_expedition("foret")
	seeded.resources["ecus"] = 20
	seeded.resources["vivres"] = 8_000
	seeded.release_workers("serre", 2_000)
	_expect(seeded.start_research("manoeuvres_de_place")["ok"], "Une recherche est en cours au départ")
	var sample_folder := _test_folder.path_join("absence")
	_expect(Store.new(sample_folder).save(seeded), "La sauvegarde d’absence est créée")

	if screenshot_dir != "":
		root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
		root.size = Vector2i(390, 844)
		await process_frame
	var game = Game.instantiate()
	game.save_folder = sample_folder
	root.add_child(game)
	await process_frame
	_expect(game.world.levels["futaie"] == 2 and game.world.mages == 2, "La scène rouverte remet la cité à jour")
	_expect(game.world.rivals["aube"]["level"] > game.world.rivals["cendres"]["level"], "La relance développe les deux rivaux indépendamment")
	var latest: Dictionary = game.resume_report.last_report
	_expect(game.chronicle.report_view.visible and _find_label(game, "Pendant votre absence") != null,
		"Le bilan s’ouvre automatiquement après l’absence")
	_expect(latest.get("sections", []).size() >= 5, "Le bilan rassemble la pénurie et les activités achevées")
	await _capture(screenshot_dir, "mobile-bilan-absence")
	_press(game.chronicle.report_view, "Gérer les vivres")
	_expect(not game.chronicle.report_view.visible and game._resource_open == "population",
		"L’action conseillée ferme le bilan et ouvre la gestion des vivres")
	_press(game, "Fermer")
	_press_site(game, "clos")
	_press(game.shell.footer, "Construire le Jardin des simples")
	_expect(game.world.jobs["construction"]["id"] == "clos/jardin", "La carte permet de choisir le terrain d’une nouvelle construction")
	_press(game, "Fermer")
	_press(game, "Chronique")
	_expect(_find_label(game.shell.options, "Quêtes des héros") != null
		and _find_label(game.shell.options, "Quêtes du serveur") != null
		and _find_label(game.shell.options, "Événements récents") == null
		and game.shell.options.find_child("RevoirBilan", true, false) != null,
		"La chronique montre les quêtes, sans journal, et garde l’accès au bilan")
	await _capture(screenshot_dir, "mobile-chronique")
	_press(game, "Voir le bilan d’absence")
	_expect(game.chronicle.report_view.visible, "Le dernier bilan peut être rouvert depuis la chronique")
	var building: Button
	for button: Button in game.chronicle.report_view._rows.find_children("*", "Button", true, false):
		if button.accessibility_name.begins_with("Voir le camp de bûcherons"):
			building = button
			break
	_expect(building != null and building.text == "Voir", "Le Camp de bûcherons garde une action courte et accessible")
	if building != null:
		building.pressed.emit()
	_expect(game.view == "cité" and game.city.selected_site == "futaie" and game.city.inspecting,
		"L’action de la ligne ouvre le bâtiment concerné")
	_press(game, "Fermer")
	_press(game, "Cité")
	_expect(_find_button(game, "Voir le bilan d’absence") == null, "Le bilan lu n’encombre plus la carte")
	if screenshot_dir != "":
		_expect(game.shell.frame.get_combined_minimum_size().x <= game.get_viewport_rect().size.x,
			"L’interface tient dans la largeur du mode portrait")
		root.size = Vector2i(360, 780)
		await process_frame
		await RenderingServer.frame_post_draw
		await _capture(screenshot_dir, "mobile-compact")
	game.world.advance_to(int(Time.get_unix_time_from_system()))
	game.world.now -= 3
	game.world.jobs["construction"]["end"] = game.world.now + 1
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	game.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_expect(not game.world.jobs.has("construction") and game.world.lots.get("clos") == "jardin",
		"Une pause courte rattrape le chantier")
	_expect(not game.chronicle.report_view.visible and game.resume_report.last_report == latest,
		"Une pause courte ne remplace ni ne rouvre le bilan")
	game._save()
	game.free()
	await process_frame
	game = Game.instantiate()
	game.save_folder = sample_folder
	root.add_child(game)
	await process_frame
	var restored: Dictionary = game.resume_report.last_report
	_expect(not game.chronicle.report_view.visible and int(restored.get("seconds", 0)) == int(latest["seconds"])
		and restored.get("sections") == latest["sections"] and restored.get("recommendation") == latest["recommendation"],
		"Le bilan reste consultable après une relance courte")
	await _verify_report_expansion(game)
	game.free()


func _verify_report_expansion(game: Control) -> void:
	var events := []
	for index in range(10):
		events.append({"at": 901 - index, "category": "combat", "title": "Combat %s" % index,
			"detail": "7 combattants aptes · 2 blessés en convalescence · 1 mort · Butin livré à votre ville"})
	var report := Report.build({"now": 1}, {"now": 901}, 901, events)
	var view: Control = game.chronicle.report_view
	view.present(report)
	_expect(view.find_children("EvenementAbsence*", "HBoxContainer", true, false).size() == 8,
		"Le bilan initial contient huit lignes au maximum")
	_press(view, "Voir tout")
	for frame in range(4):
		await process_frame
	_expect(view.find_children("EvenementAbsence*", "HBoxContainer", true, false).size() == 10,
		"Voir tout affiche le reste des événements")
	var scrollbar: VScrollBar = view._scroll.get_v_scroll_bar()
	var footer: Rect2 = view._primary.get_global_rect()
	view._scroll.scroll_vertical = int(scrollbar.max_value)
	await process_frame
	_expect(scrollbar.visible and view._scroll.scroll_vertical > 0
		and footer == view._primary.get_global_rect() and game.get_viewport_rect().encloses(footer),
		"Un bilan chargé défile sous un pied fixe dans la zone visible")
	var research := [
		{"at": 900, "category": "recherche", "title": "Sylviculture", "detail": ""},
		{"at": 901, "category": "recherche", "title": "Runologie", "detail": ""},
		{"at": 901, "category": "territoire", "title": "Recherche achevée", "detail": ""},
	]
	view.present(Report.build({"now": 1}, {"now": 901}, 901, research))
	_expect(view.find_children("EvenementAbsence*", "HBoxContainer", true, false).size() == 2
		and _find_label(view, "Sylviculture") != null and _find_label(view, "Runologie") != null,
		"Les recherches partagent un bouton et la cartographie conserve son accès propre")
