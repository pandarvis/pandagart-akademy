extends "res://tests/support/ui_test.gd"
## Même pilote pour le témoin et la version de travail, à 30 images/s avec une trame retenue sur deux.

const Ui = preload("res://scripts/ui.gd")
const Store = preload("res://scripts/world_store.gd")
const MapTest = preload("res://tests/ui_map_test.gd")
const Territory = preload("res://scripts/territory.gd")
const Influence = preload("res://scripts/territory_influence.gd")
const Tracker = preload("res://scripts/absence_tracker.gd")
const START := 1800000000

class FixedGame extends "res://scripts/game.gd":
	func _wall_timestamp() -> int:
		return START

var shots: String
var frames: String


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or DisplayServer.get_name() == "headless":
		quit(2)
		return
	shots = args[0]
	frames = args[1]
	DirAccess.make_dir_recursive_absolute(shots)
	root.size = Vector2i(430, 932)
	root.content_scale_size = root.size
	seed(417)
	Ui.Motion.set_system_preference_reader(func() -> int: return 0)
	var town = MapTest.unstable_city(START)
	var atlas: Dictionary = Territory.map_state(town)
	Influence.update(atlas, "1", town.population, 1, START - 21 * 3600 + 8)
	var folder := _test_folder.path_join("gestion")
	_expect(Store.new(folder).save(town), "Partie de référence sauvegardée")
	var game := FixedGame.new()
	game.save_folder = folder
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(game)
	game.set_process(false)
	game.safe_insets = Vector4i(0, 59, 0, 34)
	game.shell.fit_safe_area()
	game.settings.fit_safe_area()
	game.city.visit_site("futaie")
	await _photo("gestion-batiment")
	game.navigate("territoires")
	await _wait(8)
	game.map.atlas.focus_cell("3:-1", Vector2(0.52,0.44))
	await _photo("gestion-territoires")
	var plot: Dictionary = Territory.tile(game.world, "3:-1")
	_expect(Influence.is_unstable(plot) and not plot.get(Influence.WARNED, false), "Case instable avant l’alerte")
	await _film("gestion-instabilite", 36, func(i: int) -> void:
		if i == 10:
			game._advance_world(START + 75)
			game.shell.refresh_live()
		if i == 22:
			game.map.focus_cell_details("3:-1"))
	plot = Territory.tile(game.world, "3:-1")
	_expect(plot.get(Influence.WARNED, false), "Alerte d'influence émise par la simulation")
	await _photo("gestion-case")
	game.city.visit_site("porte")
	await _photo("gestion-marche")
	var before := Tracker.snapshot(game.world, game.territory_map(), "1")
	var initial: int = game.world.now
	var coins: int = floori(game.world.resources["ecus"])
	game.world.lots["porte"] = "marche"
	game.world.lot_levels["porte"] = 1
	game.submit_order(["commerce", "ouvrir", "2:-2"])
	var routes: Dictionary = game.territory_map().get("commerce", {}).get("routes", {})
	_expect(routes.size() == 1, "Route commerciale ouverte vers Cendrecime")
	if routes.size() != 1:
		game.free()
		await _finish("gestion", ["gestion"])
		return
	var contract: Dictionary = routes.values()[0]
	var due := int(contract["trip_due_at"])
	print("ROUTE ", contract)
	await _wait(9)
	await _film("gestion-caravane", 66, func(i: int) -> void:
		if i >= 8 and i <= 45 and i % 2 == 0:
			var at := initial + floori((due - initial) * (i - 8) / 38.0)
			game._advance_world(at)
			game.shell.refresh_live()
		if i == 26:
			_save(shots.path_join("gestion-contrat.png"))
		if i == 46:
			game._advance_world(due)
			game.render(true)
			game.shell.select_reserve("ecus", false))
	_expect(floori(game.world.resources["ecus"]) >= coins, "Le retour de la caravane verse les écus du voyage")
	print("LIVRAISON ", coins, " → ", floori(game.world.resources["ecus"]), " / ", game.world.storage_capacity("ecus"))
	await _photo("gestion-stock")
	game.shell.close_reserve()
	game.shell._stock_buttons["bois"].grab_focus()
	_touch_button(game.shell._stock_buttons["bois"])
	var opening := floori(game.world.resources["bois"])
	var stock_start: int = game.world.now
	await _film("gestion-production", 48, func(i: int) -> void:
		if i >= 8 and i <= 40 and i % 2 == 0:
			game._advance_world(stock_start + roundi(3600.0 * (i - 8) / 32.0))
			game.shell.refresh_live())
	_expect(floori(game.world.resources["bois"]) > opening, "La futaie produit et le stock augmente")
	print("PRODUCTION BOIS ", opening, " → ", floori(game.world.resources["bois"]), " / ", game.world.storage_capacity("bois"))
	await _photo("gestion-production")
	game.shell.close_reserve()
	await _wait(12)
	await _film("gestion-navigation", 70, func(i: int) -> void:
		if i == 10:
			_touch_button(game.shell._tab_buttons["expéditions"])
		if i == 40:
			_touch_button(game.shell._tab_buttons["chronique"]))
	_expect(game.view == "chronique", "Navigation obtenue par touchers")
	await _photo("gestion-chronique")
	game.navigate("expéditions")
	await _photo("gestion-expeditions")
	var elapsed: int = game.world.now - initial
	var advanced: Dictionary = game._advance_world(initial + elapsed)
	var after := Tracker.snapshot(game.world, game.territory_map(), "1")
	game.resume_report.solo(game.world, before, after, elapsed, advanced["finished"])
	game.navigate("chronique")
	game.chronicle.open_last_report()
	_expect(game.chronicle.report_view.visible, "Bilan réel d’une heure")
	await _photo("gestion-bilan")
	game.chronicle.report_view.close()
	game.shell.settings_button.pressed.emit()
	await _photo("gestion-reglages")
	var reduce := game.settings.find_child("ReduireAnimations", true, false) as CheckButton
	reduce.button_pressed = true
	_expect(not Ui.Motion.has_movement(), "Préférence réduite appliquée")
	game.settings.close()
	Ui.Motion.set_power_saving_reader(func() -> bool: return true)
	game.city.visit_site("porte")
	await _wait(10)
	_expect(game.view == "cité" and game.city.inspecting and game.city.selected_site == "porte" and is_equal_approx(game.shell.options.modulate.a, 1), "Écran lisible en mode réduit et économie")
	Ui.Motion.set_power_saving_reader()
	game.free()
	await _finish("gestion · 430 × 932", ["gestion"])


func _wait(count: int) -> void:
	for i in count:
		await process_frame


func _photo(id: String) -> void:
	await _wait(14)
	await RenderingServer.frame_post_draw
	_save(shots.path_join(id + ".png"))


func _film(id: String, count: int, step: Callable) -> void:
	var folder := frames.path_join(id)
	DirAccess.make_dir_recursive_absolute(folder)
	for i in count:
		step.call(i)
		await process_frame
		await RenderingServer.frame_post_draw
		if i % 2 == 0:
			_save(folder.path_join("%03d.png" % i))


func _save(file: String) -> void:
	_expect(root.get_texture().get_image().save_png(file) == OK, "Rendu " + file.get_file())
