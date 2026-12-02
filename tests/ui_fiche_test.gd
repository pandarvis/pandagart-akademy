extends "res://tests/support/ui_test.gd"

const Game = preload("res://main.tscn")
const Territory = preload("res://scripts/territory.gd")


func _run() -> void:
	root.content_scale_size = Vector2i(430, 932)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	var game = Game.instantiate()
	game.save_folder = _test_folder
	root.add_child(game)
	game.set_process(false)
	var destination := _screenshot_dir()
	var stock: Dictionary = game.world.resources.duplicate()
	for dimensions in [Vector2i(390, 844), Vector2i(430, 932)]:
		root.size = dimensions
		await process_frame
		_expect(root.size == dimensions, "Dimensions de la fenêtre · %s" % dimensions)
		game.world.resources = stock.duplicate()
		await _verify_pages(game, dimensions.x, destination)
	game.free()
	await _finish("ui_fiche", [])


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


func _verify_sheet(game: Control, screen: String, expected: int, destination: String, width: int) -> void:
	var surface: Control = game.shell.sheet.surface
	await _verify_surface(surface, game.shell.scroll, screen, expected, width)
	var dock := game.find_child("NavigationRail", true, false) as Control
	_expect(game.get_viewport_rect().encloses(surface.get_global_rect())
		and dock != null and surface.get_global_rect().end.y <= dock.get_global_rect().position.y,
		"Feuillet au-dessus de la navigation · " + screen)
	if screen in ["academie", "serre", "technologies", "forge", "population"]:
		await _capture(destination, "%s-%s" % [screen, width], true)


func _verify_surface(surface: Control, scroll: ScrollContainer, screen: String, expected: int, width: int) -> void:
	for frame in range(5):
		await process_frame
	var primary := 0
	var bounds := surface.get_global_rect()
	for button: Button in surface.find_children("*", "Button", true, false):
		if not button.is_visible_in_tree():
			continue
		var transform := root.get_final_transform() * button.get_global_transform_with_canvas()
		var target := transform * Rect2(Vector2.ZERO, button.size)
		_expect(target.size.x >= 44.0 and target.size.y >= 44.0,
			"%s %s · cible de %s (%s)" % [width, screen, button.accessibility_name, target.size])
		if button.get_meta("fiche_primary", false):
			primary += 1
			var rect := button.get_global_rect()
			_expect(bounds.encloses(rect) and not scroll.get_global_rect().intersects(rect), "Action fixe et visible · " + screen)
	_expect(primary == expected, "%s · %s action principale attendue · %s" % [width, expected, screen])
