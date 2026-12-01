extends SceneTree

const Game = preload("res://main.tscn")
const GameScript = preload("res://scripts/game.gd")
const SafeArea = preload("res://scripts/safe_area.gd")
const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Ui = preload("res://scripts/ui.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Territory = preload("res://scripts/territory.gd")
const HexAtlas = preload("res://scripts/hex_atlas.gd")
const HexMap = preload("res://scripts/territory_map.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const Relics = preload("res://scripts/relic_catalog.gd")

class RecordingValley extends "res://scripts/valley_session.gd":
	var orders: Array = []
	var accept_orders := true

	func send_order(command: String, parameters: Array, _request_id := "") -> bool:
		if not accept_orders:
			return false
		orders.append([command, parameters])
		return true

class BotValleyHost extends GameScript.GameValley:
	var clock := 1_800_000_000

	func _timestamp() -> int:
		return clock

var _failures := 0
var _test_folder := "user://game-test-%s" % Time.get_ticks_usec()


func _initialize() -> void:
	_run.call_deferred()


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


func _run() -> void:
	_verify_safe_area()
	var screenshot_dir := ""
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() > 0 and DisplayServer.get_name() != "headless":
		screenshot_dir = arguments[0]
		DirAccess.make_dir_recursive_absolute(screenshot_dir)

	var game = Game.instantiate()
	game.save_folder = _test_folder
	root.add_child(game)
	await process_frame
	if not screenshot_dir.is_empty():
		_expect(game.get("_nav_cursor") is Control, "La navigation possède un indicateur animé entre les onglets")
		_expect(game._sheet.has_method("present"), "Les fiches peuvent entrer et sortir en douceur")
		await _verify_motion(game)
	_expect(game.get_viewport_rect().size.x < game.get_viewport_rect().size.y, "La partie Windows utilise le format portrait")
	_expect(game.find_child("CameraVille", true, false) is Camera3D, "La cité utilise une caméra Godot 3D native")
	var starting_mist: Variant = game._city._fog_material.get_shader_parameter("density")
	_expect(starting_mist is float and starting_mist > 0.9, "Le voile reste dense autour de la cité au premier niveau")
	_expect(_find_button(game, "Améliorer") == null, "Les commandes du bâtiment sont masquées avant sélection")
	_expect_touch_style(_find_button(game, "Bois"))
	_expect_touch_style(_find_button(game, "Cité"))
	var dock := game.find_child("NavigationRail", true, false) as PanelContainer
	_expect(dock != null and dock.get_theme_stylebox("panel").get_border_width_min() == 0,
		"Le menu principal s’affiche sans liseré")
	var resource_rail := game.find_child("ResourceBar", true, false) as PanelContainer
	var resource_surface := resource_rail.get_theme_stylebox("panel") as StyleBoxFlat
	_expect(resource_surface.get_border_width_min() == 0 and resource_surface.bg_color == dock.get_theme_stylebox("panel").bg_color,
		"Le bandeau ressources reprend le fond sans liseré du menu")
	for id in game._stock_buttons:
		var counter: Button = game._stock_buttons[id]
		var emblem := counter.find_child("ResourceEmblem", true, false) as TextureRect
		_expect(emblem != null and emblem.texture.resource_path.ends_with("/resources/" + id + ".svg"),
			"La ressource utilise son emblème en relief · " + id)
	for id in game._tab_buttons:
		var tab: Button = game._tab_buttons[id]
		var emblem := tab.find_child("Emblem", true, false) as TextureRect
		_expect(emblem != null and emblem.texture is CompressedTexture2D
			and emblem.texture.resource_path.ends_with(".svg"), "L’onglet a un emblème SVG · " + id)
	_press(game, "Bois")
	_expect(_find_label(game, "+78/h") != null, "La production de bois est consultable au toucher")
	_expect(_find_label(game, "+58/h") == null, "Le détail concerne le compteur choisi")
	_press(game, "Herbes")
	_expect(_find_label(game, "+58/h") != null, "Changer de compteur actualise le détail")
	var visit_serre := _find_button(game, "Voir la serre lunaire")
	_expect(visit_serre != null, "La réserve d’herbes permet de rejoindre la serre")
	if visit_serre != null:
		_expect_touch_style(visit_serre)
		visit_serre.pressed.emit()
		_expect(game.selected_site == "serre" and game._city.camera_offset().x > 4.0,
			"Le raccourci centre la caméra sur la serre en lisière")
		_press(game, "Fermer")
		game._city.reset_camera()
	_press(game, "Bois")
	await _capture(screenshot_dir, "mobile-production")
	_press(game, "Fermer")
	await _capture(screenshot_dir, "mobile-cite")
	var locked_lot: Button = game._city._markers["belvedere"]
	var lock_face := locked_lot.get_theme_stylebox("normal") as StyleBoxFlat
	_expect(locked_lot.icon is CompressedTexture2D and locked_lot.icon.resource_path.ends_with("/cadenas.svg")
		and lock_face != null and is_zero_approx(lock_face.bg_color.a), "Le cadenas en relief s’affiche directement sur la carte")
	var building_site: Button = game._city._markers["clos"]
	var building_face := building_site.get_theme_stylebox("normal") as StyleBoxFlat
	_expect(building_site.icon is CompressedTexture2D and building_site.icon.resource_path.ends_with("/chantier.svg")
		and building_face != null and is_zero_approx(building_face.bg_color.a), "Le chantier en relief s’affiche sur la parcelle libre")
	if screenshot_dir != "":
		var lock_center := locked_lot.get_global_rect().get_center()
		_atlas_finger(0, true, lock_center)
		_atlas_finger(0, false, lock_center)
		_expect(game.selected_site == "belvedere" and _find_label(game, "Académie niveau 2") != null,
			"Le toucher sur le cadenas ouvre la condition d’accès de la parcelle")
		if game._sheet.visible:
			_press(game, "Fermer")
		var site_center := building_site.get_global_rect().get_center()
		_atlas_finger(0, true, site_center)
		_atlas_finger(0, false, site_center)
		_expect(game.selected_site == "clos" and game._sheet.visible, "Le repère de chantier ouvre la parcelle au toucher")
		if game._sheet.visible:
			_press(game, "Fermer")
		var hud := game.find_child("ResourceBar", true, false) as Control
		_expect(hud != null and hud.size.y <= 56.0, "Les cinq ressources tiennent sur un bandeau compact")
		var crystals := _find_button(game, "Cristaux")
		if crystals != null:
			_touch_button(crystals)
			_expect(_find_label(game, "+12/h") != null, "Un appui sur le compteur ouvre sa réserve et son rendement")
			_expect_touch_style(crystals)
			await create_timer(0.35).timeout
			var close := _find_button(game, "Fermer")
			if close != null:
				_touch_button(close)
			_expect(not game._sheet.visible, "Un appui sur Fermer rend la carte interactive")
		var nav := _find_button(game, "Cité")
		_expect(nav.get_global_rect().end.y <= game.get_viewport_rect().size.y, "La navigation tient dans le format iPhone")
		game._city.focus_site("serre")
		_tap_model(game, "serre")
		_expect(game.selected_site == "serre" and game._sheet.visible, "Un clic sur le modèle ouvre ses commandes")
		_press(game, "Fermer")
		await _capture(screenshot_dir, "mobile-serre")
		game._city.reset_camera()
		_tap_model(game, "academie", Vector3(1.34, 3.80, -0.78))
		_expect(game.selected_site == "academie" and game._sheet.visible, "Les étages de la tour répondent au toucher")
		if game._sheet.visible:
			_press(game, "Fermer")
		_tap_model(game, "atelier", Vector3(0.61, 1.34, 0.56))
		_expect(game.selected_site == "atelier" and game._sheet.visible, "Les boutiques ouvrent l’atelier depuis leur façade")
		if game._sheet.visible:
			_press(game, "Fermer")
		_tap_world_point(game, game._city.Architecture.TRADER_POSITION + Vector3.UP * 1.31)
		_expect(game.view == "marché", "Le comptoir de la rue ouvre le commerce")
		_press(game, "Cité")
		game._city.set_camera_view(Vector3(-0.35, 0, -3.47), 13.5)
		await _capture(screenshot_dir, "mobile-chateau")
		game._city.set_camera_view(Vector3(-0.32, 0, 1.40), 13.0)
		await _capture(screenshot_dir, "mobile-rue")
		game._city.reset_camera()
		_cancel_touch(game)
		_drag_board(game)
		_zoom_board(game)
		await _explore_city(game, screenshot_dir)
	_press(game, "Bois")
	_press(game, "Voir la futaie")
	await _capture(screenshot_dir, "mobile-futaie")
	if screenshot_dir != "":
		_expect(game._sheet.size.y < 245.0, "Le panneau d’un bâtiment simple laisse la carte dégagée")
	_press(game, "Améliorer")
	_expect(game.world.jobs.has("construction"), "Le bouton de chantier débite et lance le chantier")
	_press(game, "Fermer")
	_press(game, "Recentrer")
	_press(game, "Suivre")
	_expect(game.selected_site == "futaie" and game._sheet.visible and game._city.camera_offset().x < -4.0,
		"Suivre le chantier ramène la caméra sur la futaie")
	_press(game, "Fermer")
	_press(game, "Herbes")
	_press(game, "Voir la serre lunaire")
	_expect(_find_label(game, "Un chantier est déjà en cours.") != null, "Une action bloquée explique le chantier concurrent")
	await _capture(screenshot_dir, "mobile-action-bloquee")
	_press(game, "Fermer")
	_press(game, "Recentrer")
	_press_site(game, "academie")
	_expect(game.selected_site == "academie", "Choisir l’académie sur la carte ouvre ses actions")
	_press(game, "Former un mage")
	_expect(game.world.jobs.has("formation"), "La formation est accessible depuis la cité")
	_press(game, "Territoires")
	var castle_ground: Vector2 = game._hex_map.screen_for_cell("0:0")
	var forest_ground: Vector2 = game._hex_map.screen_for_cell("1:0")
	_expect(forest_ground.y > castle_ground.y + 6.0, "Le château et la forêt d’une même rangée ont des hauteurs distinctes")
	await _capture(screenshot_dir, "mobile-monde")
	if not screenshot_dir.is_empty():
		var roof: Vector2 = game._hex_map.get_global_transform_with_canvas() * (castle_ground + Vector2(16, -35))
		_send_mouse_button(roof, true)
		_send_mouse_button(roof, false)
		_expect(game._atlas_selected == "0:0", "Toucher le toit ouvre la capitale")
		_press(game, "Fermer")
	_press(game, "Vue d’ensemble")
	_expect(game._hex_map.is_camera_offset(), "La vue d’ensemble dézoome jusqu’à la carte entière")
	await _capture(screenshot_dir, "mobile-atlas")
	_press(game, "Recentrer")
	await _select_hex(game, "1:0", screenshot_dir)
	_expect(game._atlas_selected == "1:0", "Toucher une case hexagonale ouvre son panneau")
	_expect(_find_button(game, "Rattacher à Pandagart") != null, "Un terrain voisin peut être rattaché à la capitale")
	_press(game, "Fermer")
	_press(game, "Cendrecime")
	_expect(game.selected_faction == "cendres", "Le joueur peut sélectionner une cité rivale")
	_press(game, "Prêter allégeance")
	var dialog := _find_confirmation(game)
	_expect(dialog != null, "Le choix irréversible demande confirmation")
	if dialog != null:
		dialog.confirmed.emit()
	_expect(game.world.allegiance == "cendres", "Le choix confirmé établit l’allégeance")
	await _capture(screenshot_dir, "mobile-territoires")
	var before_wood: float = game.world.resources["bois"]
	var before_sale: int = game.world.now
	var wood_per_hour: float = game.world.production_rates()["bois"]
	_press(game, "Commercer")
	_press(game, "Vendre")
	var expected_wood := before_wood + wood_per_hour * float(game.world.now - before_sale) / 3600.0 - 1.0
	_expect(is_equal_approx(game.world.resources["bois"], expected_wood), "La vente réserve la marchandise au départ")
	_expect(game.world.strategy_data["shipments"].size() == 1, "Une caravane apparaît dans le marché")
	await _capture(screenshot_dir, "mobile-marche")
	_press(game, "Expéditions")
	_press(game, "Tour du Voile")
	var launch := _find_button(game, "Engager le combat")
	_expect(launch != null and launch.disabled, "La tour attend le niveau d’académie requis")
	_expect(_find_label(game, "Académie niveau 2 requis.") != null, "Le repaire indique son prérequis")
	_press(game, "Les Lanternes")
	await _capture(screenshot_dir, "mobile-expeditions")
	_expect(_find_button(game, "Envoyer les mages") == null, "L’écran d’expédition propose la bataille")
	game.free()

	# Relance complète de la scène avec une sauvegarde horodatée avant
	# l'instant présent, comme après deux heures d'absence.
	var seeded := World.new(int(Time.get_unix_time_from_system()) - 7200)
	seeded.start_upgrade("futaie")
	seeded.start_training()
	seeded.start_expedition("foret")
	var sample_folder := _test_folder.path_join("absence")
	_expect(Store.new(sample_folder).save(seeded), "La sauvegarde d’absence est créée")

	if screenshot_dir != "":
		root.size = Vector2i(390, 844)
		await process_frame
	game = Game.instantiate()
	game.save_folder = sample_folder
	root.add_child(game)
	await process_frame
	_expect(game.world.levels["futaie"] == 2 and game.world.mages == 2, "La scène rouverte remet la cité à jour")
	_expect(game.world.rivals["aube"]["level"] > game.world.rivals["cendres"]["level"], "La relance développe les deux rivaux indépendamment")
	_expect(game.absence["finished"].size() == 3 and game.absence["rivals"].size() == 2, "Le bilan contient les deux types de progression")
	await _capture(screenshot_dir, "mobile-retour")
	_press_site(game, "clos")
	_press(game, "Construire")
	_expect(game.world.jobs["construction"]["id"] == "clos/jardin", "La carte permet de choisir le terrain d’une nouvelle construction")
	_press(game, "Fermer")
	_press(game, "Voir le bilan")
	_expect(game.view == "chronique", "Le raccourci de retour ouvre la chronique")
	await _capture(screenshot_dir, "mobile-chronique")
	_press(game, "Cité")
	_expect(_find_button(game, "Voir le bilan") == null, "Le bilan lu n’encombre plus la carte")
	if screenshot_dir != "":
		_expect(game._frame.get_combined_minimum_size().x <= game.get_viewport_rect().size.x,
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
	_expect(game.absence["finished"].size() == 1, "Un chantier arrivé à terme juste avant la pause apparaît au retour")
	game.free()

	var population_folder := _test_folder.path_join("population")
	await _verify_population(population_folder, screenshot_dir)
	var deposits_folder := _test_folder.path_join("gisements")
	await _verify_deposits(deposits_folder, screenshot_dir)
	var heroes_folder := _test_folder.path_join("heroes")
	await _verify_hero_gallery(heroes_folder, screenshot_dir)
	var forge_folder := _test_folder.path_join("forge")
	await _verify_academy_equipment(forge_folder, screenshot_dir)
	var expansion_folder := _test_folder.path_join("expansion")
	await _verify_expansion_session(expansion_folder, screenshot_dir)
	var territory_folder := _test_folder.path_join("territoires")
	await _verify_territory_game(territory_folder, screenshot_dir)
	var bourg_folder := _test_folder.path_join("bourg")
	await _verify_bourg_sheet(bourg_folder, screenshot_dir)
	var valley_folder := _test_folder.path_join("vallee")
	await _verify_valley_territory_game(valley_folder, screenshot_dir)
	await _verify_valley_caravans(valley_folder, screenshot_dir)
	var wars_folder := _test_folder.path_join("guerres")
	await _verify_campaigns(wars_folder, screenshot_dir)
	var bots_folder := _test_folder.path_join("bots")
	await _verify_bot_cities(bots_folder, screenshot_dir)
	var plan_folder := _test_folder.path_join("plan-complet")
	await _verify_finished_city(plan_folder, screenshot_dir)
	await _verify_city_palettes(plan_folder, screenshot_dir)

	for folder in [population_folder, deposits_folder, heroes_folder, forge_folder, expansion_folder, sample_folder,
			plan_folder, territory_folder, bourg_folder, valley_folder, wars_folder, bots_folder, _test_folder]:
		for file in ["a.json", "b.json"]:
			DirAccess.remove_absolute(folder.path_join(file))
		DirAccess.remove_absolute(folder)
	if _failures == 0:
		print("OK — interface, actions, relance et bilan d’absence")
	quit(_failures)


func _verify_academy_equipment(folder: String, screenshot_dir: String) -> void:
	var city := World.new(int(Time.get_unix_time_from_system()) - 90)
	city.start_research("sylviculture")
	city.advance_to(city.now + 90)
	city.levels["academie"] = World.MAX_BUILDING_LEVEL
	city.lots["clos"] = "jardin"
	city.lot_levels["clos"] = World.MAX_BUILDING_LEVEL
	for recipe: Dictionary in [Relics.ARTIFACTS["sceau_des_lanternes"], Relics.WEAPONS["prisme_ambre"]]:
		for resource: String in recipe["cost"]:
			city.resources[resource] += recipe["cost"][resource]
	city.resources["ecus"] = 6.0
	Territory.map_state(city)["tiles"]["1:0"] = {"city": "0:0", "building": "scierie", "level": World.MAX_BUILDING_LEVEL}
	Strategy.ensure(city)
	city.strategy_data["heroes"]["runes"] = true
	_expect(Store.new(folder).save(city), "Sauvegarde avec un héros et une étude acquise")
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = Vector2i(390, 844)
	root.content_scale_size = Vector2i(390, 844)
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	_press_site(game, "clos")
	_expect(_find_label(game, "Niveau maximum") != null and _find_button(game, "Améliorer") == null,
		"Une parcelle au niveau 5 n’offre plus de chantier")
	_press_site(game, "academie")
	_expect(_find_label(game, "Niveau maximum") != null and _find_button(game, "Améliorer") == null,
		"L’académie au niveau 5 affiche Niveau maximum")
	await _capture(screenshot_dir, "mobile-niveau-maximum")
	_press(game, "Recherches")
	_press(game, "Économie")
	_expect(_find_label(game, "Acquise") != null and _find_label(game, "Disponible") != null
		and _find_label(game, "Verrouillée") != null, "L’arbre indique les trois états de recherche")
	_expect(game.find_child("Recherche_ententes_des_gisements", true, false) != null,
		"L’onglet Économie affiche la dernière étude du catalogue")
	await _capture(screenshot_dir, "mobile-recherches-economie")
	_press(game, "Militaire")
	_expect(game.find_child("Recherche_serment_des_compagnies", true, false) != null,
		"L’onglet Militaire affiche la dernière étude du catalogue")
	var maneuvers := game.find_child("Recherche_manoeuvres_de_place", true, false) as Control
	if maneuvers != null:
		_press(maneuvers, "Rechercher")
	_expect(game.world.research_in_progress().get("id") == "manoeuvres_de_place"
		and game.find_child("ProgressionRecherche", true, false) is ProgressBar,
		"L’écran lance une recherche et montre sa progression")
	await _verify_academy_width(game, game._options, game._scroll)
	await _capture(screenshot_dir, "mobile-recherches")
	_press(game, "Forge")
	var seal := game.find_child("Forge_sceau_des_lanternes", true, false) as Control
	var seal_cost: Dictionary = Relics.ARTIFACTS["sceau_des_lanternes"]["cost"]
	_expect(seal != null and _find_label(seal, "Ambre de lisière ×%s · Givre de scories ×%s" % [
		seal_cost["ambre_de_lisiere"], seal_cost["givre_de_scories"]]) != null, "La forge affiche le coût en essences")
	var banner := game.find_child("Forge_etendard_des_compagnies", true, false) as Control
	_expect(banner != null and _find_label(banner, "Recherche requise · Serment des compagnies") != null,
		"La forge affiche l’artefact avancé et son prérequis")
	await _capture(screenshot_dir, "mobile-forge")
	if seal != null:
		_press(seal, "Forger")
	var prism := game.find_child("Forge_prisme_ambre", true, false) as Control
	if prism != null:
		_press(prism, "Forger")
	_expect(game.world.snapshot().get("forged_items", []) == ["sceau_des_lanternes", "prisme_ambre"],
		"La forge alimente l’inventaire")
	await _verify_academy_width(game, game._options, game._scroll)
	_press(game, "Armurerie")
	_press(game, "Équiper Prisme d’ambre")
	_expect(Strategy.combat_context(game.world, "")["weapons"].size() == 1, "L’armurerie équipe un type d’unité")
	await _verify_academy_width(game, game._options, game._scroll)
	await _capture(screenshot_dir, "mobile-armurerie")
	_press(game, "Retour")
	_press(game, "Héros")
	_press(game, "Ouvrir la galerie des héros")
	var gallery := game.find_child("GalerieHeros", true, false) as Control
	if gallery != null:
		var hero := gallery.find_child("Heros_runes", true, false) as Button
		if hero != null:
			hero.pressed.emit()
		_expect(_find_label(gallery, "Équipement") != null
			and _find_button(gallery, "Équiper Sceau des Lanternes") != null, "La fiche propose les artefacts forgés")
		_press(gallery, "Équiper Sceau des Lanternes")
		_expect(Strategy.combat_context(game.world, "runes")["artifacts"].size() == 1
			and _find_button(gallery, "Retirer l’artefact") != null, "La fiche équipe l’artefact et permet son retrait")
		var scroll := gallery.find_child("DefilementHeros", true, false) as ScrollContainer
		await _verify_academy_width(gallery, scroll.get_child(0), scroll)
		scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
		await _capture(screenshot_dir, "mobile-equipement")
		_press(gallery, "Retirer l’artefact")
		_expect(Strategy.combat_context(game.world, "runes")["artifacts"].is_empty(), "La fiche retire l’artefact")
	else:
		_expect(false, "La galerie reste accessible depuis l’académie")
	game.strategy_panels.close_hero_gallery()
	_press(game, "Territoires")
	game._choose_atlas_location("1:0")
	_expect(_find_label(game, "Niveau maximum") != null and _find_button(game, "Améliorer") == null,
		"Un bâtiment territorial au niveau 5 affiche Niveau maximum")
	game.free()
	root.size = previous_size
	root.content_scale_size = previous_canvas


func _verify_academy_width(frame: Control, content: Control, scroll: ScrollContainer) -> void:
	await process_frame
	await process_frame
	_expect(frame.size.x <= 390.0 and content.size.x <= scroll.size.x + 0.1
		and scroll.get_global_rect().end.y <= 844.1, "L’écran tient en portrait 390×844")


func _verify_hero_gallery(folder: String, screenshot_dir: String) -> void:
	var city := World.new(int(Time.get_unix_time_from_system()))
	city.levels["academie"] = 2
	Strategy.ensure(city)
	city.strategy_data["heroes"] = {"flamme": true, "runes": true}
	city.strategy_data["selected_hero"] = "flamme"
	city.strategy_data["units"] = {"garde": 3}
	_expect(Store.new(folder).save(city), "Sauvegarde avec deux héros formés")
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = Vector2i(390, 844)
	root.content_scale_size = Vector2i(390, 844)
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	_press_site(game, "academie")
	_press(game, "Héros")
	_press(game, "Ouvrir la galerie des héros")
	var academy_gallery := game.find_child("GalerieHeros", true, false) as Control
	_expect(academy_gallery != null and _find_label(academy_gallery, "Galerie des héros") != null,
		"L’académie donne accès aux fiches")
	if academy_gallery != null:
		var constance_card := academy_gallery.find_child("Heros_constance", true, false) as Button
		if constance_card != null:
			constance_card.pressed.emit()
			_expect(_find_label(academy_gallery, "Réservé aux Royaumes humains") != null
				and _find_button(academy_gallery, "Choisir Constance") == null,
				"Le catalogue présente aussi les héros réservés à une autre armée")
			_press(academy_gallery, "Retour")
		var liora_card := academy_gallery.find_child("Heros_vie", true, false) as Button
		if liora_card != null:
			liora_card.pressed.emit()
			_press(academy_gallery, "Former Liora")
			_expect(Strategy.hero_status(game.world, "vie")["training"],
				"L’académie forme le héros depuis sa fiche")
			_press(academy_gallery, "Retour")
		_press(academy_gallery, "Retour")
	_press(game, "Expéditions")
	_press(game, "Tour du Voile")
	var reserve := game.find_child("Retirer_garde", true, false) as Button
	if reserve != null:
		reserve.pressed.emit()
	_press(game, "Changer de héros")
	var gallery := game.find_child("GalerieHeros", true, false) as Control
	_expect(gallery != null and gallery.is_visible_in_tree(), "La préparation ouvre la galerie des héros")
	if gallery != null:
		await process_frame
		await process_frame
		var scroll := gallery.find_child("DefilementHeros", true, false) as ScrollContainer
		var cards := scroll.get_child(0) as Control
		_expect(cards.get_child_count() == 7, "La galerie montre les sept héros")
		for id in Catalog.HEROES:
			var card := cards.get_node_or_null("Heros_" + id) as Button
			var portrait := cards.find_child("Portrait_" + id, true, false) as TextureRect
			var hero: Dictionary = Catalog.HEROES[id]
			var faction: String = Catalog.FACTIONS[hero["faction"]]["name"]
			_expect(card != null and portrait != null and portrait.texture != null
				and portrait.texture.resource_path.ends_with("/" + id + ".svg"),
				"Portrait du catalogue dans la galerie · " + id)
			if card != null:
				_expect(card.size.y >= 44 and _find_label(card, hero["name"]) != null
					and _find_label(card, faction) != null and _find_label(card, hero["active"]["name"]) != null,
					"Carte tactile avec nom, faction et capacité · " + id)
				var ability := _find_label(card, hero["active"]["name"])
				_expect(ability != null and ability.get_theme_font("font").get_string_size(ability.text,
					HORIZONTAL_ALIGNMENT_LEFT, -1, ability.get_theme_font_size("font_size")).x <= ability.size.x + 1,
					"La capacité tient sur la ligne de la carte · " + id)
		_expect(Rect2(Vector2.ZERO, Vector2(390, 844)).encloses(gallery.get_global_rect())
			and cards.size.x <= scroll.size.x, "La galerie tient en portrait 390×844")
		await _capture(screenshot_dir, "mobile-galerie-heros")
		var rune_card := cards.get_node_or_null("Heros_runes") as Button
		if rune_card != null:
			var point := rune_card.get_global_transform_with_canvas() * (rune_card.size * 0.5)
			_send_mouse_button(point, true)
			_send_mouse_button(point, false)
			var detail := scroll.get_child(0) as Control
			_expect((detail.modulate.a < 1.0) == Ui.Motion.has_movement(),
				"L’entrée de la fiche suit le réglage de mouvement")
			await process_frame
			await process_frame
			var orren: Dictionary = Catalog.HEROES["runes"]
			for caption in ["« %s »" % orren["chara_design"]["quote"], "Rempart runique", "Ligne gravée",
				"Recharge complète · 20 min", "Équipement", "Aucun artefact compatible dans la réserve.",
				"Bouclier 6 → 8 (+2)"]:
				_expect(_find_label(gallery, caption) != null, "La fiche présente « %s »" % caption)
			var large := gallery.find_child("Portrait_runes", true, false) as TextureRect
			_expect(large != null and large.size.x >= 250 and large.texture.resource_path.ends_with("/runes.svg"),
				"Le portrait conserve une grande place dans la fiche")
			_expect(Rect2(Vector2.ZERO, Vector2(390, 844)).encloses(gallery.get_global_rect())
				and scroll.get_child(0).size.x <= scroll.size.x
				and scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page,
				"La fiche tient en largeur et se lit en défilant à 390×844")
			await _capture(screenshot_dir, "mobile-fiche-orren")
			game.offset_top = 59
			game.offset_bottom = -34
			game._resize()
			await process_frame
			await process_frame
			_expect(Rect2(0, 59, 390, 751).encloses(gallery.get_global_rect()),
				"La fiche respecte la zone sûre portrait")
			scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
			await process_frame
			var equipment := _find_label(gallery, "Aucun artefact compatible dans la réserve.")
			_expect(equipment != null and scroll.get_global_rect().encloses(equipment.get_global_rect()),
				"Le défilement permet de lire la dernière section de la fiche")
			_press(gallery, "Choisir Orren")
			_expect(not gallery.is_visible_in_tree() and Strategy.selected_hero(game.world) == "runes"
				and game.selected_expedition == "tour", "Le choix ramène à la même expédition avec Orren")
			var leader := game.find_child("PortraitChef", true, false) as TextureRect
			_expect(leader != null and leader.texture.resource_path.ends_with("/runes.svg")
				and Strategy.selected_hero(Store.new(folder).load_world(game.world.now)) == "runes",
				"Le portrait du héros choisi apparaît et le choix est sauvegardé")
			_press(game, "Engager le combat")
			var force: Dictionary = Strategy.battle(game.world).get("state", {}).get("forces", {}).get("attacker", {})
			_expect(force.get("context", {}).get("hero") == "runes" and Strategy.army(game.world)["garde"] == 1,
				"La bataille emporte le héros choisi et conserve les unités en réserve")
			_press(game, "Cité")
			_press_site(game, "academie")
			_press(game, "Héros")
			_press(game, "Ouvrir la galerie des héros")
			var other := game.find_child("Heros_flamme", true, false) as Button
			if other != null:
				other.pressed.emit()
				var deploy := _find_button(game, "Choisir Maëlys")
				_expect(deploy != null and deploy.disabled, "Un autre héros attend la fin de la bataille")
	_verify_remote_hero_selection(game, city)
	game.free()
	root.content_scale_size = previous_canvas
	root.size = previous_size


func _verify_remote_hero_selection(game: Control, city: World) -> void:
	game.set_process(false)
	game._valley.free()
	var valley := RecordingValley.new()
	game.add_child(valley)
	game._valley = valley
	valley.updated.connect(game._receive_valley)
	valley.status_changed.connect(game._valley_status_changed)
	valley.state = "connecting"
	var atlas := Territory.new_map(city.now, true)
	var report := {"finished": [], "rivals": []}
	valley._deliver(city.snapshot(), {}, atlas.duplicate(true), report, {})
	_press(game, "Expéditions")
	_press(game, "Changer de héros")
	var card := game.find_child("Heros_runes", true, false) as Button
	if card == null:
		_expect(false, "Le choix du héros s’ouvre aussi en vallée privée")
		return
	card.pressed.emit()
	valley.accept_orders = false
	valley.busy = true
	_press(game, "Choisir Orren")
	var retry := _find_button(game, "Choisir Orren")
	_expect(retry != null and not retry.disabled, "Un ordre refusé autorise un nouvel essai")
	if retry == null or retry.disabled:
		return
	valley.accept_orders = true
	valley.busy = false
	_press(game, "Choisir Orren")
	_expect(valley.orders == [["select_hero", ["runes"]]] and Strategy.selected_hero(game.world) == "flamme",
		"Le héros reste en attente de la réponse du serveur")
	valley.fail("Connexion au serveur interrompue.")
	retry = _find_button(game, "Choisir Orren")
	_expect(retry != null and not retry.disabled, "Une perte de connexion libère le choix du héros")
	valley.state = "connected"
	_press(game, "Choisir Orren")
	var selection := Strategy.select_hero(city, "runes")
	valley._deliver(city.snapshot(), {}, atlas, report, selection)
	_expect(Strategy.selected_hero(game.world) == "runes" and game.find_child("GalerieHeros", true, false) == null,
		"La confirmation du serveur retient le héros et ramène à l’expédition")


func _verify_population(folder: String, screenshot_dir: String) -> void:
	var city := World.new(int(Time.get_unix_time_from_system()))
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
	_expect(_find_label(game, "12 / 18") != null, "Le bandeau affiche les habitants et le logement")
	_press(game, "Vivres")
	_expect(_find_label(game, "0/h") != null, "Le compteur des vivres ouvre la production")
	_press(game, "Population")
	_expect(game._sheet_title.text == "Population", "Le compteur des habitants ouvre la fiche Population")
	for caption in ["12 habitants", "18 places de logement", "8 habitants libres", "Réserves : 2,0 h", "Gisements"]:
		_expect(_find_label(game, caption) != null, "La fiche Population affiche « %s »" % caption)
	var deficit := _find_label(game, "−12 vivres/h")
	_expect(deficit != null and deficit.get_theme_color("font_color") == Ui.ALERT, "Le déficit horaire est en alerte")
	_expect(_find_label(game, "Sans vivres, des habitants partent toutes les 6 h.") != null,
		"La fiche prévient des départs après épuisement des réserves")
	await _capture(screenshot_dir, "mobile-population")
	await process_frame
	await process_frame
	var viewport: Rect2 = game.get_viewport_rect()
	_expect(viewport.size == Vector2(390, 844) and game._frame.get_combined_minimum_size().x <= viewport.size.x,
		"Les compteurs et la navigation tiennent dans 390 px")
	for node in [game.find_child("ResourceBar", true, false), game._sheet.surface, game.find_child("NavigationRail", true, false)]:
		_expect(viewport.encloses(node.get_global_rect()), "Le portrait contient %s" % node.name)
	for id in game._stock_labels:
		if game._stock_buttons[id].visible:
			_expect(game._stock_buttons[id].get_global_rect().encloses(game._stock_labels[id].get_global_rect()),
				"Le nombre tient dans son compteur · " + id)
	_expect(game._options.get_combined_minimum_size().x <= game._scroll.size.x
		and game._scroll.get_h_scroll_bar().max_value <= game._scroll.get_h_scroll_bar().page,
		"La fiche Population n’a aucun contenu à faire défiler horizontalement")
	for action in ["Ajouter_serre", "Retirer_serre"]:
		var button := game.find_child(action, true, false) as Button
		_expect(button != null and button.size.x >= 44 and button.size.y >= 44, "Cible tactile d’au moins 44 px · " + action)

	_press_worker(game, "Ajouter_serre", not screenshot_dir.is_empty())
	_expect(game.world.worker_assignments().get("serre", 0) == 1 and game.world.production_rates()["vivres"] == 9.0,
		"Affecter un habitant à la serre produit 9 vivres/h")
	_expect(_find_label(game, "1 / 2 postes") != null and _find_label(game, "33 herbes/h · 9 vivres/h") != null,
		"Les postes et les deux productions de la serre changent immédiatement")
	_press_worker(game, "Ajouter_serre")
	var surplus := _find_label(game, "+6 vivres/h")
	_expect(surplus != null and surplus.get_theme_color("font_color") == Ui.MOSS and _find_label(game, "Réserves : 2,0 h") == null,
		"Un excédent apparaît en vert et masque l’autonomie")
	_press_worker(game, "Ajouter_serre")
	_expect(game.world.worker_assignments().get("serre", 0) == 2 and _find_label(game, "Tous les postes sont occupés.") != null,
		"Un poste plein refuse le troisième habitant et indique pourquoi")
	_press_worker(game, "Retirer_serre")
	_press_worker(game, "Retirer_serre")
	_expect(game.world.worker_assignments().get("serre", 0) == 0 and game.world.production_rates()["vivres"] == 0.0
		and _find_label(game, "0 herbes/h · 0 vivres/h") != null, "Libérer la serre ramène ses productions à zéro")
	_press_worker(game, "Ajouter_clos")
	_expect(game.world.worker_assignments().get("clos", 0) == 1 and game.world.production_rates()["vivres"] == 6.0
		and _find_label(game, "18 herbes/h · 6 vivres/h") != null, "Le transfert vers la parcelle augmente la production du jardin")
	game.world.population = 5
	_press_worker(game, "Ajouter_serre")
	_expect(game.world.worker_assignments().get("serre", 0) == 0 and _find_label(game, "Aucun habitant libre.") != null,
		"Sans habitant libre, l’affectation est refusée et expliquée")
	await process_frame
	await process_frame
	game.free()
	root.content_scale_size = previous_canvas
	root.size = previous_size


func _verify_deposits(folder: String, screenshot_dir: String) -> void:
	var city := World.new(int(Time.get_unix_time_from_system()))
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
	game._update_live()
	await process_frame
	await process_frame
	_expect(_find_button(game, "Ambre de lisière") != null and _find_button(game, "Givre de scories") != null
		and _find_button(game, "Foudre de veine") != null and _find_label(game, "0,125") != null,
		"Les trois essences apparaissent dès qu’une fraction est en réserve")
	var bar := game.find_child("ResourceBar", true, false) as Control
	_expect(game.get_viewport_rect().encloses(bar.get_global_rect()), "Tous les compteurs tiennent dans le portrait")

	_press(game, "Territoires")
	await _capture(screenshot_dir, "mobile-carte-gisements")
	if not screenshot_dir.is_empty():
		var camera: Vector3 = game._hex_map.camera_state()
		game._hex_map.focus_cell("8:-7")
		await _capture(screenshot_dir, "mobile-essence-rare")
		game._hex_map.restore_camera(camera)
		await RenderingServer.frame_post_draw
		var map: HexAtlas = game._hex_map
		var marker := map._deposit_markers.get("-2:0", Rect2()) as Rect2
		_expect(marker.has_area(), "La Pinède du Guet porte un emblème au zoom par défaut")
		if marker.has_area():
			var point := map.get_global_transform_with_canvas() * marker.get_center()
			_send_mouse_button(point, true)
			_send_mouse_button(point, false)
			_expect(game._atlas_selected == "-2:0", "L’emblème ouvre son gisement malgré le relief voisin")
			if game._sheet.visible:
				_press(game, "Fermer")
				await create_timer(0.2).timeout
	await _select_hex(game, "1:0", screenshot_dir)
	_expect(_find_label(game, "Bois") != null and _find_label(game, "Richesse · 13 par homme et par heure") != null,
		"La fiche indique la ressource et la richesse du gisement")
	_expect(_find_label(game, "0 / 4 postes") != null and _find_label(game, "0 bois/h") != null
		and _find_label(game, "Sans homme, ce gisement ne produit rien.") != null,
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
	_expect(game.get_viewport_rect().encloses(game._sheet.surface.get_global_rect())
		and game._options.get_combined_minimum_size().x <= game._scroll.size.x,
		"La fiche de gisement tient dans 390 × 844")
	await _capture(screenshot_dir, "mobile-fiche-gisement")
	_press(game, "Population")
	_expect(_find_label(game, "Bois des Lanternes") != null and _find_label(game, "Bois") != null
		and _find_label(game, "13 bois/h") != null and _find_label(game, "78 bois/h") != null,
		"Population affiche ensemble le gisement exploité et le rendement de la futaie")
	_press_worker(game, "Retirer_futaie")
	_press_worker(game, "Ajouter_1_0")
	_expect(_find_label(game, "45 bois/h") != null and _find_label(game, "26 bois/h") != null
		and _find_label(game, "2 / 4 postes") != null and game.world.free_workers() == free_before - 1,
		"Déplacer un habitant de la futaie au gisement change les deux rendements affichés")
	_press(game, "Voir sur la carte")
	_expect(game.view == "territoires" and game._atlas_selected == "1:0" and _find_label(game, "26 bois/h") != null,
		"Le lien ouvre la fiche du gisement sélectionné sur la carte")
	_press(game, "Population")
	_press_worker(game, "Retirer_1_0")
	_press_worker(game, "Retirer_1_0")
	_expect(_find_label(game, "Bois des Lanternes") == null and game.world.free_workers() == free_before + 1,
		"Le dernier rappel retire le gisement de la liste des exploitations")
	await process_frame
	await process_frame
	game.free()
	root.content_scale_size = previous_canvas
	root.size = previous_size


func _press_worker(game: Control, action: String, touch := false) -> void:
	var button := game.find_child(action, true, false) as Button
	_expect(button != null and button.is_visible_in_tree() and not button.disabled, "Action disponible · " + action)
	if button != null and not button.disabled:
		if touch:
			_touch_button(button)
		else:
			button.pressed.emit()


func _verify_expansion_session(folder: String, screenshot_dir: String) -> void:
	var city := World.new(int(Time.get_unix_time_from_system()) - 3600)
	Strategy.ensure(city)
	_expect(not city.lot_unlocked("belvedere"), "Un terrain futur reste dans la brume au niveau 1")
	_expect(city.start_upgrade("academie"), "L’académie peut démarrer son premier chantier")
	var training := Strategy.train_hero(city, "flamme")
	_expect(training.get("ok", false), "La magie peut être étudiée en parallèle du premier chantier")
	city.strategy_data["units"]["eclaireur"] = 6
	city.strategy_data["units"]["garde"] = 2
	var sale := Strategy.dispatch_trade(city, "aube", "bois", "sell", 4)
	_expect(sale.get("ok", false), "La première caravane est expédiée")
	_expect(Store.new(folder).save(city), "Le chantier, la formation et la caravane sont sauvegardés ensemble")

	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	_expect(game.world.building_level("academie") == 2 and game.world.lot_unlocked("belvedere"),
		"L’académie améliorée hors ligne ouvre le Belvédère")
	_expect(game._city._visible_clearings.get("belvedere", 0.0) == 1.0,
		"La brume du Belvédère est levée au chargement")
	var new_mist: Variant = game._city._fog_material.get_shader_parameter("density")
	_expect(new_mist is float and new_mist > 0.5 and new_mist < 0.9,
		"La nouvelle ambiance et le recul de la brume s’appliquent dès le chargement du niveau 2")
	var open_lot: Button = game._city._markers["belvedere"]
	_expect(open_lot.icon != null and open_lot.icon.resource_path.ends_with("/chantier.svg"),
		"Le chantier remplace le cadenas quand la parcelle devient constructible")
	_expect(game.world.resources["ecus"] == sale.get("total", -1) and game.world.strategy_data["shipments"].is_empty(),
		"La livraison hors ligne crédite le prix verrouillé")
	_expect(Strategy.selected_hero(game.world) == "flamme", "Le premier héros terminé dirige la troupe")
	for marker in game._city._markers.values():
		_expect(marker.text.is_empty(), "La cité ne rend aucun nom au pied des bâtiments")
	await _capture(screenshot_dir, "mobile-brume-niveau-2")
	_press_site(game, "academie")
	_press(game, "Héros")
	_expect(_find_label(game, "À la tête de la troupe") != null, "L’académie affiche le chef de troupe établi")
	await _capture(screenshot_dir, "mobile-academie-heros")
	_press(game, "Marché")
	var herbs := game.find_child("Marchandise_herbes", true, false) as Button
	_expect(herbs != null and herbs.is_visible_in_tree(), "Les herbes se choisissent au marché")
	if herbs != null:
		herbs.pressed.emit()
	_press(game, "Acheter")
	_expect(game.world.strategy_data["shipments"].size() == 1, "L’achat part aussi de l’interface")
	_press(game, "Expéditions")
	var reserve := game.find_child("Retirer_garde", true, false) as Button
	_expect(reserve != null, "Le départ permet de garder des unités en réserve")
	if reserve != null:
		reserve.pressed.emit()
		reserve.pressed.emit()
	_press(game, "Engager le combat")
	var battle := Strategy.battle(game.world)
	_expect(not battle.is_empty(), "La bataille démarre depuis la carte des expéditions")
	if battle.is_empty():
		game.free()
		return
	var battle_start := int(battle["state"]["started_at"])
	var initiative := game.find_child("Initiative_attacker", true, false) as ProgressBar
	var charge := game.find_child("Capacite_attacker", true, false) as ProgressBar
	var portrait := game.find_child("Portrait_attacker", true, false) as TextureRect
	_expect(initiative != null and charge != null and portrait != null
		and portrait.texture.resource_path.ends_with("/flamme.svg"), "Le portrait et les deux jauges du héros sont présents")
	await process_frame
	await process_frame
	Actions.advance(game.world, battle_start + 164)
	game._update_live()
	await process_frame
	await process_frame
	await process_frame
	_expect(initiative != null and initiative.value > 0 and charge != null and charge.value < charge.max_value,
		"Les jauges se mettent à jour pendant l’affrontement")
	_expect(game._options.get_combined_minimum_size().y <= game._scroll.custom_minimum_size.y,
		"Le journal qui s’allonge laisse les renforts visibles sans redimensionner la fenêtre")
	_expect(_find_button(game, "Feinte") == null and _find_button(game, "Brasier") == null, "Les ordres tactiques ont disparu")
	var old_size := root.size
	var old_canvas := root.content_scale_size
	root.size = Vector2i(390, 844)
	root.content_scale_size = Vector2i(390, 844)
	await process_frame
	await process_frame
	_expect(game._options.get_combined_minimum_size().x <= game._scroll.size.x
		and game._options.get_combined_minimum_size().y <= game._scroll.size.y + 1,
		"Les armées, les jauges, le journal et l’action tiennent dans l’écran 390×844")
	var canvas: Vector2 = game.get_viewport_rect().size
	var top := ceili(canvas.y * 59.0 / 844.0)
	var bottom := ceili(canvas.y * 34.0 / 844.0)
	game.offset_top = top
	game.offset_bottom = -bottom
	game._resize()
	await process_frame
	await process_frame
	var battle_sheet: Rect2 = game._sheet.get_global_rect()
	_expect(battle_sheet.position.y >= top and battle_sheet.end.y <= canvas.y - bottom,
		"La fiche de bataille reste entre les zones sûres de l’iPhone")
	game.offset_top = 0
	game.offset_bottom = 0
	game._resize()
	await _capture(screenshot_dir, "mobile-combat")
	_press(game, "Envoyer des renforts")
	_press(game, "Envoyer 2")
	_expect(Strategy.army(game.world)["garde"] == 0, "Les gardes sont envoyés depuis l’écran de bataille")
	var money_saved: float = game.world.resources["ecus"]
	game.free()

	game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	var resumed := Strategy.battle(game.world)
	_expect(resumed.get("state", {}).get("elapsed_ms", -1) == 164_000, "La progression de la bataille survit au redémarrage")
	_expect(game.world.resources["ecus"] == money_saved, "Rouvrir ne règle pas une seconde fois l’ancienne vente")
	_press(game, "Expéditions")
	Actions.advance(game.world, battle_start + 3600)
	game._render(true)
	_expect(resumed.get("report", {}).get("winner") == "attacker", "La troupe remporte la bataille en temps réel")
	_expect(_find_label(game, "Butin livré · 7 cristaux · 24 herbes") != null
		or _find_label(game, "Butin livré · 24 herbes · 7 cristaux") != null, "Le bilan indique le butin livré")
	await _capture(screenshot_dir, "mobile-bilan-bataille")
	root.content_scale_size = old_canvas
	root.size = old_size
	var after: float = game.world.resources["cristaux"]
	_press(game, "Revenir aux expéditions")
	_expect(not game.strategy_panels.has_battle() and game.world.resources["cristaux"] < after + 1.0, "Fermer la victoire ne recrédite pas le butin")
	game.free()


func _verify_territory_game(folder: String, screenshot_dir: String) -> void:
	if not screenshot_dir.is_empty():
		root.size = Vector2i(390, 844)
		await process_frame
	var seeded := World.new(int(Time.get_unix_time_from_system()) - 420)
	seeded.resources["vivres"] = 68.0
	Territory.prepare(seeded, seeded.now)
	_expect(Territory.perform(seeded, ["claim", "1:0", "0:0"])["ok"], "L’influence peut partir avant la fermeture")
	_expect(Store.new(folder).save(seeded), "L’ordre territorial est sauvegardé")
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	_expect(Territory.tile(game.world, "1:0").get("city") == "0:0", "L’influence a fini de rattacher la case hors ligne")
	_expect(game.absence["finished"].any(func(event: Dictionary) -> bool: return "Rattachement" in event["title"]),
		"Le bilan d’absence annonce le rattachement")
	_press(game, "Territoires")
	await _select_hex(game, "1:0", screenshot_dir)
	_press(game, "Construire · Scierie")
	_expect(Territory.state(game.world)["work"].has("0:0"), "Le bouton lance un chantier territorial")
	game._advance_world(game.world.now + 70)
	game._render(true)
	_expect(Territory.tile(game.world, "1:0").get("building") == "scierie", "La scierie entre en service")
	_press(game, "Fermer")

	await _select_hex(game, "1:-1", screenshot_dir)
	_press(game, "Rattacher à Pandagart")
	game._advance_world(game.world.now + 65)
	game._render(true)
	_press(game, "Construire · Fortin")
	game._advance_world(game.world.now + 70)
	game._render(true)
	_expect(Territory.is_protected(game.world, "1:0"), "Le fortin couvre la scierie depuis la carte")
	await _capture(screenshot_dir, "mobile-fortin")
	_press(game, "Fermer")

	await _select_hex(game, "1:1", screenshot_dir)
	_press(game, "Rattacher à Pandagart")
	game._advance_world(game.world.now + 65)
	game._render(true)
	_press(game, "Construire · Maison du prévôt")
	game._advance_world(game.world.now + 65)
	game._render(true)
	_press(game, "Recherche")
	_expect(Territory.city(game.world, "1:1").get("specialty") == "recherche", "Le panneau fixe la spécialité du bourg")
	var supply := _find_button(game, "Envoyer 30 vivres")
	_expect_touch_style(supply)
	_expect(_find_label(game, "Depuis le grenier de Pandagart") != null, "La fiche du bourg indique la provenance des vivres")
	_expect_touch_style(_find_button(game, "Recherche"))
	await _capture(screenshot_dir, "mobile-bourg")
	var food_before: float = game.world.resources["vivres"]
	_press(game, "Envoyer 30 vivres")
	_expect(Territory.state(game.world)["supplies"].has("1:1")
		and is_equal_approx(game.world.resources["vivres"], food_before - 30.0), "Le ravitaillement débite le grenier de la cité")
	_press(game, "Fermer")
	_press(game, "Cité")
	_press_site(game, "academie")
	_press(game, "Recherche")
	_press(game, "Financer la recherche")
	await _capture(screenshot_dir, "mobile-recherche-territoriale")
	game._advance_world(game.world.now + 210)
	game._render(true)
	_expect(Territory.state(game.world)["surveyed"], "Le bourg savant achève la recherche avant le délai normal")
	_press(game, "Territoires")
	await _capture(screenshot_dir, "mobile-territoires-developpes")
	if not screenshot_dir.is_empty():
		root.size = Vector2i(360, 780)
		await process_frame
		_map_gestures(game)
		_press(game, "Recentrer")
		await _select_hex(game, "1:1", screenshot_dir)
		_expect(game._frame.get_combined_minimum_size().x <= game.get_viewport_rect().size.x,
			"La fiche de bourg tient dans le format portrait compact")
		await _capture(screenshot_dir, "mobile-bourg-compact")
	game.free()


func _verify_bourg_sheet(folder: String, screenshot_dir: String) -> void:
	var canvas := root.content_scale_size
	var window := root.size
	root.size = Vector2i(390, 844)
	root.content_scale_size = Vector2i(390, 844)
	var seeded := World.new(int(Time.get_unix_time_from_system()))
	seeded.resources["vivres"] = 68.0
	var atlas := Territory.map_state(seeded)
	atlas["cities"]["1:1"] = {"name": "Bourg du Gué", "seat": "1", "population": 12,
		"food": 12.0, "specialty": "equilibre", "hungry": false}
	atlas["tiles"]["1:1"] = {"city": "1:1", "building": "prevot", "level": 1}
	atlas["tiles"]["1:0"] = {"city": "1:1", "building": "", "level": 0}
	atlas["tiles"]["7:-6"] = {"city": "1:1", "building": "", "level": 0}
	_expect(Store.new(folder).save(seeded), "Le rapport utilise un bourg avec une essence dans sa zone")
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	_press(game, "Territoires")
	await process_frame
	await process_frame
	var map: HexAtlas = game._hex_map
	var point := map.get_global_transform_with_canvas() * map.screen_for_cell("1:1")
	_atlas_finger(0, true, point)
	_atlas_finger(0, false, point)
	await process_frame
	var sheet := game.find_child("FicheBourg", true, false) as Control
	_expect(sheet != null and sheet.visible and _find_label(sheet, "Bourg du Gué") != null
		and not game._sheet.visible, "Toucher le bourg ouvre sa fiche plein écran")
	if sheet == null:
		game.free()
		root.content_scale_size = canvas
		root.size = window
		return
	_expect(game.get_viewport_rect().size == Vector2(390, 844)
		and sheet.get_global_rect() == game.get_viewport_rect(), "La fiche couvre le portrait de 390 × 844")
	var scroll := sheet.find_child("ContenuBourg", true, false) as ScrollContainer
	_expect(scroll != null and scroll.get_child(0).get_combined_minimum_size().x <= scroll.size.x,
		"Le contenu tient en largeur sans défilement horizontal")
	_expect(_find_label(sheet, "Rapport de zone") != null and _find_label(sheet, "Gisements") != null
		and _find_label(sheet, "Bois des Lanternes") != null and _find_label(sheet, "Vivres") != null
		and _find_label(sheet, "Menaces connues") != null and _find_label(sheet, "Essences proches") != null
		and _find_label(sheet, "Site de raid · Lisière des Maraudeurs") != null
		and _find_label(sheet, "Cité bot · Cendrecime") != null, "Le rapport présente les gisements, les vivres, les essences et les menaces")
	await _capture(screenshot_dir, "mobile-bourg-conseils")
	if scroll != null and not screenshot_dir.is_empty():
		scroll.scroll_vertical = int(_find_label(sheet, "Rapport de zone").position.y)
		await _capture(screenshot_dir, "mobile-bourg-rapport")
		scroll.scroll_vertical = 0

	_press(sheet, "Renommer")
	var input := sheet.find_child("NomDuBourg", true, false) as LineEdit
	_expect(input != null and input.has_focus() and input.virtual_keyboard_enabled, "Le champ de nom ouvre la saisie")
	if input != null:
		input.text = "pAnDaGaRt"
		input.text_submitted.emit(input.text)
		var error := _find_label(sheet, "Une autre cité porte déjà ce nom.")
		_expect(error != null and error.autowrap_mode == TextServer.AUTOWRAP_OFF and input.visible
			and Territory.city(game.world, "1:1")["name"] == "Bourg du Gué",
			"Un doublon conserve la saisie et affiche le refus sur une ligne")
		await _capture(screenshot_dir, "mobile-bourg-renommer")
		game._territory_panel.fit_keyboard(340)
		await process_frame
		await process_frame
		var submit := _find_button(sheet, "Valider")
		_expect(is_equal_approx(sheet.get_global_rect().end.y, 504.0)
			and sheet.get_global_rect().encloses(input.get_global_rect()) and submit != null
			and sheet.get_global_rect().encloses(submit.get_global_rect()),
			"Le formulaire tient au-dessus d’un clavier simulé de 340 px")
		game._territory_panel.fit_keyboard(0)
		input.text = "Les Prés d’Or"
		_press(sheet, "Valider")
		var marker := map.find_child("Hexagone_1_1", true, false) as Button
		_expect(marker != null and marker.text == "Les Prés d’Or" and _find_label(sheet, "Les Prés d’Or") != null,
			"La carte et le titre affichent le nom accepté")

	var advice := sheet.find_child("ConseilsBourg", true, false)
	if advice != null:
		_press(advice, "Ravitailler")
		advice = sheet.find_child("ConseilsBourg", true, false)
		_expect(Territory.state(game.world)["supplies"].has("1:1")
			and _find_button(advice, "Ravitailler") == null, "Le conseil envoie les vivres et se met à jour")
		var before := map.camera_state()
		_press(advice, "Voir sur la carte")
		_expect(not sheet.visible and game._sheet.visible and game._atlas_selected == "1:1"
			and not map.camera_state().is_equal_approx(before)
			and map.screen_for_cell("1:1").is_equal_approx(map.size * Vector2(0.50, 0.30)),
			"Le conseil de suivi centre la carte et ouvre la case du bourg")
	else:
		_expect(false, "La fiche affiche les actions des conseils")

	game._choose_atlas_location("2:1")
	_expect(_find_button(game, "Rattacher à Les Prés d’Or") != null, "La liste de rattachement reprend le nouveau nom")
	_press(game, "Chronique")
	_expect(_find_label(game, "La ville s’appelle désormais Les Prés d’Or.") != null, "La chronique indique le renommage")
	_press(game, "Territoires")
	game._choose_atlas_location("0:0")
	_press(sheet, "Renommer")
	if input != null:
		input.text = "W".repeat(24)
		_press(sheet, "Valider")
	await process_frame
	await process_frame
	var capital: String = Territory.city(game.world, "0:0")["name"]
	var title := _find_label(sheet, capital)
	_expect(capital == "W".repeat(24) and title != null and sheet.get_global_rect().encloses(title.get_global_rect()),
		"La capitale accepte un titre de 24 caractères larges dans le portrait")
	game.free()
	root.content_scale_size = canvas
	root.size = window


func _verify_valley_territory_game(folder: String, screenshot_dir: String) -> void:
	var aspect := root.content_scale_aspect
	if not screenshot_dir.is_empty():
		root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
		root.size = Vector2i(390, 844)
		await process_frame
	for script_name in ["world_atlas.gd", "region_map.gd"]:
		_expect(not FileAccess.file_exists("res://scripts/" + script_name), "Ancienne carte retirée · " + script_name)
		_expect(not FileAccess.get_file_as_string("res://scripts/game.gd").contains(script_name),
			"Ancienne carte absente du client · " + script_name)
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	game._valley.free()
	var valley := RecordingValley.new()
	game.add_child(valley)
	game._valley = valley
	valley.updated.connect(game._receive_valley)
	game._valley_seat = 2
	var seat_world := World.new(game.world.now)
	Strategy.ensure(seat_world)
	seat_world.levels["academie"] = 2
	seat_world.resources["vivres"] = 68.0
	var atlas := Territory.new_map(seat_world.now, true)
	var cities: Dictionary = atlas["cities"]
	var tiles: Dictionary = atlas["tiles"]
	cities["-1:1"] = cities["0:0"].duplicate()
	cities["-1:1"]["name"] = "Bourg de la Source"
	cities["-1:1"]["population"] = 24
	tiles["-1:1"] = {"city": "-1:1", "building": "prevot", "level": 1}
	cities["1:1"] = cities["2:2"].duplicate()
	cities["1:1"]["name"] = "Bourg du Gué"
	cities["1:1"]["food"] = 12.0
	cities["2:2"]["food"] = seat_world.resources["vivres"]
	tiles["1:1"] = {"city": "1:1", "building": "prevot", "level": 1}
	tiles["2:1"] = {"city": "2:2", "building": "", "level": 0}
	tiles["3:1"] = {"city": "2:2", "building": "guet", "level": 1, "damaged": true}
	valley.state = "connecting"
	var neighbor := {"seat": 1, "online": true, "level": 1}
	var report := {"finished": [], "rivals": []}
	seat_world.population = 11
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, {})
	_press(game, "Population")
	_expect(_find_label(game, "11 habitants") != null and _find_label(game, "20 places de logement") != null,
		"La fiche Population affiche la cité du joueur connecté")
	_press_worker(game, "Retirer_serre")
	_expect(valley.orders == [["release_worker", ["serre"]]] and game.world.worker_assignments()["serre"] == 2,
		"Le retrait passe par la vallée et attend la réponse du serveur")
	var release_result := Actions.perform(seat_world, "release_worker", ["serre"])
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, release_result)
	_expect(release_result.get("ok", false) and _find_label(game, "−2 vivres/h") != null,
		"La réponse du serveur actualise la production et le solde de la cité")
	_press_worker(game, "Ajouter_serre")
	_expect(valley.orders == [["release_worker", ["serre"]], ["assign_worker", ["serre"]]]
		and game.world.worker_assignments()["serre"] == 1,
		"L’affectation utilise le même chemin serveur")
	var assign_result := Actions.perform(seat_world, "assign_worker", ["serre"])
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, assign_result)
	_press_worker(game, "Ajouter_serre")
	var refusal_result := Actions.perform(seat_world, "assign_worker", ["serre"])
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, refusal_result)
	_expect(not refusal_result.get("ok", true) and _find_label(game, "Tous les postes sont occupés.") != null,
		"Le refus d’un ordre d’affectation en vallée apparaît dans la fiche")
	valley.orders.clear()
	_press(game, "Territoires")
	# Laisse les mesures différées des fiches de population se terminer avant la suite synchrone.
	await process_frame
	await process_frame
	var atlas_view := game.find_child("CarteHexagonale", true, false) as HexAtlas
	_expect(atlas_view != null, "La vallée réutilise la carte hexagonale du solo")
	if atlas_view == null:
		game.free()
		root.content_scale_aspect = aspect
		return
	var gold: Color = atlas_view._owner_color("0:0")
	var jade: Color = atlas_view._owner_color("2:2")
	_expect(gold != jade and atlas_view._owner_color("-1:1") == gold and atlas_view._owner_color("1:1") == jade,
		"Les capitales et les bourgs héritent de la couleur fixe de leur siège")
	var mine := _find_label(game, "Mes terres")
	var ally := _find_label(game, "Terres de l’alliée")
	var bots := _find_label(game, "Cités bots")
	_expect(mine != null and mine.get_theme_color("font_color") == jade and ally != null
		and ally.get_theme_color("font_color") == gold and bots != null,
		"La légende présente les deux sièges du point de vue du siège 2 et les cités bots")
	var features: Dictionary = atlas_view._features()
	for id in HexMap.KINGDOMS:
		_expect(features.has(id), "Cité bot sur la carte commune · " + HexMap.KINGDOMS[id][1])
	_expect(features.get("2:2") == "academie" and features.get("1:1") == "bourg", "La deuxième capitale et son bourg sont visibles")
	await _capture(screenshot_dir, "mobile-vallee-a-deux")
	if not screenshot_dir.is_empty():
		_map_gestures(game)
		_press(game, "Recentrer")

	game._choose_atlas_location("-1:1")
	var bourg_sheet := game.find_child("FicheBourg", true, false) as Control
	_expect(bourg_sheet != null and bourg_sheet.visible and _find_label(game, "Bourg de la Source") != null
		and _find_label(game, "24 habitants") != null and _find_button(game, "Renommer") == null
		and _find_label(game, "Conseils") == null and _find_label(game, "Rapport de zone") == null,
		"La fiche d’un bourg allié permet de le consulter sans y donner d’ordre")
	game._choose_atlas_location("0:0")
	_expect(_find_button(game, "Entrer dans la cité") == null and _find_button(game, "Financer la recherche") == null,
		"La capitale alliée est en lecture seule")

	game._choose_atlas_location("2:1")
	var free_before: int = game.world.free_workers()
	_press_worker(game, "Ajouter_2_1")
	_expect(valley.orders == [["territoire", ["workers", "2:1", "1"]]] and game.world.free_workers() == free_before,
		"L’ordre gisement passe par la vallée et attend sa réponse")
	var deposit_result := Territory.perform_on_map(seat_world, atlas, "2", ["workers", "2:1", "1"])
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, deposit_result)
	_expect(deposit_result["ok"] and game.world.free_workers() == free_before - 1
		and _find_label(game, "1 / 3 postes") != null and _find_label(game, "12 vivres/h") != null,
		"La carte reçue lie l’affectation au bon siège et actualise la fiche")
	_press(game, "Population")
	_expect(_find_label(game, "Prairie Lunaire") != null and _find_label(game, "12 vivres/h") != null
		and _find_label(game, "+19 vivres/h") != null, "Population compte les vivres produits par le gisement de vallée")
	_press_worker(game, "Retirer_2_1")
	var workers_refusal := "Le gisement a changé de propriétaire."
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, {"ok": false, "message": workers_refusal})
	_expect(not valley.orders.is_empty() and valley.orders.back() == ["territoire", ["workers", "2:1", "-1"]]
		and _find_label(game, workers_refusal) != null and _find_label(game, "1 / 3 postes") != null,
		"Population affiche le refus du serveur sans retirer l’habitant")
	var canvas := root.content_scale_size
	var window := root.size
	root.size = Vector2i(390, 844)
	root.content_scale_size = Vector2i(390, 844)
	await process_frame
	await process_frame
	for id in ["3:0", "3:-1", "3:4"]:
		tiles[id] = {"city": "1:1", "building": "", "level": 0}
		_expect(Territory.perform_on_map(seat_world, atlas, "2", ["workers", id, "1"])["ok"],
			"Le bourg exploite la case " + id)
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, {})
	_expect(_find_label(game, "Vigie des Saules") != null, "Population actualise aussi les gisements du bourg")
	var long_sheet: VBoxContainer = game._options
	seat_world.resources["ambre_de_lisiere"] = 0.125
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, {})
	await process_frame
	await process_frame
	await process_frame
	var nav := game.find_child("NavigationRail", true, false) as Control
	_expect(game.get_viewport_rect().size == Vector2(390, 844) and long_sheet == game._options
		and game.get_viewport_rect().encloses(nav.get_global_rect())
		and game.get_viewport_rect().encloses(game._sheet.surface.get_global_rect())
		and game._options.get_combined_minimum_size().x <= game._scroll.size.x,
		"L’arrivée d’une essence en vallée laisse la fiche Population et la navigation dans le portrait")
	_press(game, "Voir sur la carte")
	if game._resource_open == "population":
		_press(game, "Fermer")
	root.content_scale_size = canvas
	root.size = window
	valley.orders.clear()

	game._choose_atlas_location("2:4")
	_press(game, "Rattacher à Lunargent")
	var refusal := "Cette parcelle vient d’être réservée."
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, {"ok": false, "message": refusal})
	_expect(_find_label(game, refusal) != null, "Le refus exact du serveur apparaît dans la fiche")
	game._choose_atlas_location("2:1")
	_press(game, "Construire · Ferme")
	game._choose_atlas_location("2:3")
	_press(game, "Améliorer")
	game._choose_atlas_location("3:1")
	_press(game, "Réparer")
	game._choose_atlas_location("1:1")
	_press(game, "Recherche")
	_expect(_find_label(game, "Depuis le grenier de Lunargent") != null, "Le ravitaillement part de la capitale du siège 2")
	_press(game, "Envoyer 30 vivres")
	game._choose_atlas_location("2:2")
	_press(game, "Financer la recherche")
	_expect(valley.orders == [
		["territoire", ["claim", "2:4", "2:2"]], ["territoire", ["build", "2:1", "ferme"]],
		["territoire", ["upgrade", "2:3"]], ["territoire", ["repair", "3:1"]],
		["territoire", ["specialty", "1:1", "recherche"]], ["territoire", ["supply", "1:1"]],
		["territoire", ["research"]],
	], "Les sept actions de territoire appellent send_order avec leurs paramètres")
	_expect(tiles["2:1"]["building"].is_empty() and atlas["seats"]["2"]["claims"].is_empty(),
		"Les commandes du client ne modifient pas la carte du serveur")

	game._choose_atlas_location("1:1")
	var advice := game.find_child("ConseilsBourg", true, false)
	if advice != null:
		_expect(_find_label(game, "Frontière alliée · Pandagart") != null,
			"Le rapport du siège 2 voit la frontière avec les terres de l’alliée")
		_press(advice, "Ravitailler")
		_expect(valley.orders.back() == ["territoire", ["supply", "1:1"]]
			and not atlas["seats"]["2"]["supplies"].has("1:1"),
			"Le conseil de la vallée attend la réponse du serveur")
		var supply_result := Territory.perform_on_map(seat_world, atlas, "2", ["supply", "1:1"])
		valley._deliver(seat_world.snapshot(), neighbor, atlas, report, supply_result)
		_expect(supply_result["ok"] and _find_button(game, "Ravitailler") == null,
			"Le rapport du siège 2 réagit au ravitaillement confirmé")
	else:
		_expect(false, "Le bourg du siège courant a des conseils en vallée")

	_press(game, "Renommer")
	var rename := game.find_child("NomDuBourg", true, false) as LineEdit
	if rename != null and rename.is_visible_in_tree():
		rename.text = "pandagart"
		_press(game, "Valider")
		_expect(valley.orders.back() == ["territoire", ["rename", "1:1", "pandagart"]]
			and not rename.editable and _find_label(game, "Bourg du Gué") != null,
			"Le renommage est transmis et attend le nom du serveur")
		var duplicate := Territory.perform_on_map(seat_world, atlas, "2", ["rename", "1:1", "pandagart"])
		valley._deliver(seat_world.snapshot(), neighbor, atlas, report, duplicate)
		_expect(not duplicate["ok"] and rename.editable and _find_label(game, duplicate["message"]) != null,
			"Un doublon en vallée affiche le refus du serveur et réactive la saisie")
		rename.text = "Haute Rive"
		_press(game, "Valider")
		# L’instantané RPC suivant possède ses propres dictionnaires.
		atlas = atlas.duplicate(true)
		var renamed := Territory.perform_on_map(seat_world, atlas, "2", ["rename", "1:1", "Haute Rive"])
		valley._deliver(seat_world.snapshot(), neighbor, atlas, report, renamed)
		_expect(renamed["ok"] and not rename.is_visible_in_tree() and _find_label(game, "Haute Rive") != null,
			"La fiche reprend le nom confirmé par la vallée")
		_press(game, "Fermer")
		_press(game, "Chronique")
		_expect(_find_label(game, "La ville s’appelle désormais Haute Rive.") != null,
			"La chronique de la vallée indique le renommage confirmé")
		_press(game, "Territoires")
		atlas_view = game._hex_map
	else:
		_expect(false, "Le bourg du siège courant peut être renommé en vallée")

	var refreshed := atlas.duplicate(true)
	refreshed["cities"]["-1:1"]["name"] = "Bourg de la Source agrandi"
	game._choose_atlas_location("-1:1")
	valley._deliver(seat_world.snapshot(), neighbor, refreshed, report, {})
	_expect(_find_label(game, "Bourg de la Source agrandi") != null and game._hex_map == atlas_view,
		"Un changement chez l’alliée actualise la fiche et conserve la caméra")
	var ally_population := _find_label(game, "24 habitants")
	var tick := refreshed.duplicate(true)
	tick["cities"]["-1:1"]["food"] = 91.0
	valley._deliver(seat_world.snapshot(), neighbor, tick, report, {})
	_expect(ally_population != null and _find_label(game, "24 habitants") == ally_population,
		"Un rafraîchissement du grenier ne remplace pas les contrôles de la fiche en lecture seule")
	_press(game, "Fermer")
	valley._deliver(seat_world.snapshot(), neighbor, tick, report, {"ok": false, "message": refusal})
	_expect(_find_label(game, refusal) != null, "Le refus reste visible lorsque la fiche est fermée avant la réponse")
	_press(game, "Votre vallée")
	_press(game, "Changer de vallée / se déconnecter")
	_press(game, "Territoires")
	game._choose_atlas_location("1:0")
	_expect(_find_button(game, "Rattacher à Pandagart") != null, "Quitter la vallée restaure les actions de la carte solo")
	game.free()
	root.content_scale_aspect = aspect


func _verify_valley_caravans(folder: String, screenshot_dir: String) -> void:
	var canvas := root.content_scale_size
	var window := root.size
	root.size = Vector2i(390, 844)
	root.content_scale_size = Vector2i(390, 844)
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	game._valley.free()
	var valley := RecordingValley.new()
	game.add_child(valley)
	game._valley = valley
	valley.updated.connect(game._receive_valley)
	valley.status_changed.connect(game._valley_status_changed)
	_press(game, "Territoires")
	_press(game, "Jouer à deux")
	_expect(_find_button(game, "Envoyer une caravane") == null
		and _find_label(game, "Caravanes en route") == null, "Les caravanes entre alliées sont absentes du solo")

	var city := World.new(game.world.now)
	Strategy.ensure(city)
	city.resources["bois"] = 150.0
	city.resources["vivres"] = 150.0
	var atlas := Territory.new_map(city.now, true)
	atlas["cities"]["1:1"] = atlas["cities"]["2:2"].duplicate()
	atlas["cities"]["1:1"].merge({"name": "Bourg du Gué", "population": 10, "food": 19.6}, true)
	atlas["tiles"]["1:1"] = {"city": "1:1", "building": "prevot", "level": 1}
	var neighbor := {"seat": 2, "online": true, "level": 1}
	var report := {"finished": [], "rivals": []}
	valley.state = "connecting"
	valley._deliver(city.snapshot(), neighbor, atlas, report, {})
	_press(game, "Territoires")
	_press(game, "Votre vallée")
	var compose := _find_button(game, "Envoyer une caravane")
	_expect(compose != null, "Votre vallée ouvre l’envoi à l’alliée")
	if compose == null:
		game.free()
		root.content_scale_size = canvas
		root.size = window
		return
	compose.pressed.emit()
	var destinations := game.find_child("DestinationCaravane", true, false) as OptionButton
	_expect(destinations != null and destinations.item_count == 2
		and destinations.get_item_text(0).contains("Lunargent")
		and destinations.get_item_text(1).contains("Bourg du Gué"),
		"L’envoi propose la capitale et le bourg alliés")
	if destinations != null and destinations.item_count == 2:
		destinations.item_selected.emit(1)
		_expect(game.find_child("Caravane_bois", true, false) == null,
			"Choisir le bourg retire les sélecteurs des autres ressources")
		destinations = game.find_child("DestinationCaravane", true, false) as OptionButton
		destinations.item_selected.emit(0)
	await process_frame
	await process_frame
	_expect(game.get_viewport_rect().size == Vector2(390, 844)
		and game.get_viewport_rect().encloses(game._sheet.surface.get_global_rect())
		and game._options.get_combined_minimum_size().x <= game._scroll.size.x,
		"L’envoi reste dans les limites du portrait 390 × 844")
	if game.find_child("Caravane_bois", true, false) != null:
		var wood: Node = game.find_child("Caravane_bois", true, false)
		for i in range(3):
			_press(wood, "+25")
		var food: Node = game.find_child("Caravane_vivres", true, false)
		_press(food, "+25")
		var more_food := _find_button(food, "+10")
		_expect(_find_label(game, "100 / 100") != null and more_food != null and more_food.disabled,
			"Les raccourcis respectent le plafond commun de 100")
		_press(food, "−")
		_press(food, "+10")
		_expect(_find_label(game, "100 / 100") != null, "Un raccourci se limite à la dernière place disponible")
		await _capture(screenshot_dir, "mobile-caravane-envoi")
		var submit := _find_button(game, "Envoyer")
		_expect(submit != null and not submit.disabled, "Un chargement valide peut être envoyé")
		if submit != null:
			submit.pressed.emit()
			submit.pressed.emit()
			_expect(submit.disabled and valley.orders.size() == 1, "Le double appui ne lance qu’un ordre en attente")
			if not valley.orders.is_empty():
				var order: Array = valley.orders.front()
				var request_id: String = order[1][2]
				_expect(order[0] == "caravane" and order[1][0] == "2:2"
					and order[1][1] == {"bois": 75, "vivres": 25} and not request_id.is_empty(),
					"L’ordre contient la destination, le chargement entier et l’identifiant client")
				valley.state = "failed"
				valley.status_changed.emit()
				_press(game, "Votre vallée")
				valley.state = "connecting"
				valley._deliver(city.snapshot(), neighbor, atlas, report, {})
				_expect(valley.orders.size() == 1, "La reconnexion ne réexpédie pas la caravane sans un nouvel appui")
				_press(game, "Envoyer une caravane")
				_press(game, "Envoyer")
				_expect(valley.orders.size() == 2 and valley.orders.back() == order,
					"La reprise manuelle conserve le chargement et son identifiant")
				var refusal := "Les ressources à la capitale sont insuffisantes."
				valley._deliver(city.snapshot(), neighbor, atlas, report,
					{"ok": false, "request_id": request_id, "message": refusal})
				var feedback := _find_label(game, refusal)
				_expect(feedback != null and feedback.autowrap_mode == TextServer.AUTOWRAP_OFF,
					"Le refus du serveur apparaît sur une ligne après reconnexion")
				_expect(_find_label(game, refusal) != null, "Le formulaire reprend le chargement refusé")
				_press(game, "Envoyer")
				_expect(valley.orders.size() == 3 and valley.orders.back() == order,
					"Un nouvel appui sur le même chargement réutilise la demande")
				valley._deliver(city.snapshot(), neighbor, atlas, report,
					{"ok": false, "request_id": request_id, "message": refusal})
	else:
		_expect(false, "Le formulaire de la capitale propose le bois")

	_press(game, "Fermer")
	_press(game, "Retour aux territoires")
	game._choose_atlas_location("1:1")
	_press(game, "Envoyer une caravane")
	destinations = game.find_child("DestinationCaravane", true, false) as OptionButton
	_expect(destinations != null and destinations.selected == 1
		and _find_label(game, "Le Bourg du Gué a 3 h de vivres") != null
		and _find_label(game, "Trajet estimé · 1 min 26 s") != null,
		"La fiche du bourg présélectionne sa destination, son autonomie et sa durée")
	_expect(game.find_child("Caravane_bois", true, false) == null
		and game.find_child("Caravane_vivres", true, false) != null, "Un bourg reçoit uniquement les vivres")
	await _capture(screenshot_dir, "mobile-caravane-bourg")
	var incoming := {"request_id": "arrivee", "from_seat": 2, "to_seat": 1,
		"origin": "2:2", "destination": "0:0", "cargo": {"bois": 30, "vivres": 20},
		"started_at": city.now - 59, "due_at": city.now + 45}
	var outgoing := {"request_id": "depart", "from_seat": 1, "to_seat": 2,
		"origin": "0:0", "destination": "1:1", "cargo": {"vivres": 25},
		"started_at": city.now - 24, "due_at": city.now + 62}
	var data := city.snapshot()
	data["caravans"] = [incoming, outgoing]
	var food_row: Node = game.find_child("Caravane_vivres", true, false)
	if food_row != null:
		_press(food_row, "+25")
		_press(game, "Envoyer")
	var send := valley.orders.back() as Array if not valley.orders.is_empty() else []
	if send.size() == 2 and send[0] == "caravane" and send[1][0] == "1:1":
		outgoing["request_id"] = send[1][2]
		_expect(send[1][1] == {"vivres": 25} and outgoing["request_id"] != valley.orders.front()[1][2],
			"Un nouvel envoi au bourg possède son propre identifiant")
		valley._deliver(data, neighbor, atlas, report, {"ok": true, "request_id": outgoing["request_id"],
			"message": "Caravane en route vers Bourg du Gué.", "due_at": outgoing["due_at"]})
	else:
		_expect(false, "Le bourg peut recevoir un nouvel envoi")
		_press(game, "Fermer")
		_press(game, "Fermer")
		_press(game, "Votre vallée")
		valley._deliver(data, neighbor, atlas, report, {})
	_expect(_find_label(game, "Caravanes en route") != null
		and _find_label(game, "Reçue · Pandagart") != null
		and _find_label(game, "30 bois, 20 vivres") != null
		and _find_label(game, "45 s") != null
		and _find_label(game, "Envoyée · Bourg du Gué") != null,
		"Le suivi montre les trajets reçus et envoyés, leur destination, leur contenu et leur échéance")
	_expect(game._hex_map._caravan_destinations == {"0:0": true, "1:1": true},
		"La carte indique les deux destinations")
	await _capture(screenshot_dir, "mobile-caravanes-en-route")
	_press(game, "Retour aux territoires")
	await _capture(screenshot_dir, "mobile-caravane-carte")
	_press(game, "Votre vallée")
	city.now += 1
	data = city.snapshot()
	data["caravans"] = [incoming, outgoing]
	valley._deliver(data, neighbor, atlas, report, {})
	_expect(_find_label(game, "44 s") != null, "Le compte à rebours suit l’horloge du serveur")
	city.now += 44
	var arrival := city.record("commerce", "Caravane arrivée · Pandagart",
		"Livraison depuis Lunargent · 30 × Bois, 20 × Vivres.")
	data = city.snapshot()
	data["caravans"] = [outgoing]
	valley._deliver(data, neighbor, atlas, {"finished": [arrival], "rivals": []}, {})
	_expect(_find_label(game, "Caravane de Lunargent arrivée : 30 bois, 20 vivres") != null
		and _find_label(game, "Reçue · Pandagart") == null,
		"L’arrivée retire le trajet et prévient le destinataire")
	await _capture(screenshot_dir, "mobile-caravane-arrivee")
	city.now += 17
	var delivered := city.record("commerce", "Caravane arrivée · Bourg du Gué",
		"Livraison depuis Pandagart · 25 × Vivres.")
	valley._deliver(city.snapshot(), neighbor, atlas, {"finished": [delivered], "rivals": []}, {})
	_press(game, "Chronique")
	_expect(game._caravan_arrivals.is_empty() and _find_label(game, "Caravane arrivée · Bourg du Gué") != null,
		"L’expéditeur retrouve la livraison dans la chronique sans notification")
	game.free()
	root.content_scale_size = canvas
	root.size = window


func _verify_campaigns(folder: String, screenshot_dir: String) -> void:
	var canvas := root.content_scale_size
	var window := root.size
	root.size = Vector2i(390, 844)
	root.content_scale_size = Vector2i(390, 844)
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	game.world.strategy_data["units"]["garde"] = 20
	game.world.strategy_data["heroes"]["runes"] = true
	Strategy.select_hero(game.world, "runes")
	_press(game, "Territoires")
	game._choose_atlas_location("2:0")
	var send := _find_button(game, "Envoyer une armée")
	_expect(send != null, "La fiche du repaire ouvre la composition d’armée")
	if send != null:
		send.pressed.emit()
		_expect(_find_button(game, "Proposer une expédition commune") == null,
			"Le solo masque l’expédition commune")
		_expect(game.find_child("PortraitChef", true, false) != null, "La composition montre le portrait du chef")
		var guards: Node = game.find_child("Armee_garde", true, false)
		_expect(guards != null, "La composition propose les gardes disponibles")
		if guards != null:
			_press(guards, "+")
			_press(guards, "+")
			_press(game, "Envoyer")
			_expect(Strategy.army(game.world)["garde"] == 18 and Strategy.hero_in_war(game.world, "runes"),
				"L’envoi solo réserve exactement les deux gardes choisis et le héros")
			_expect(_find_label(game, "En marche") != null and _find_label(game, "Arrivée prévue") != null,
				"La campagne ouverte affiche sa phase et son arrivée")
	_press(game, "Territoires")
	_press(game, "Expéditions")
	_expect(_find_button(game, "Campagnes") != null, "Les expéditions donnent accès aux campagnes")
	if _find_button(game, "Campagnes") != null:
		_press(game, "Campagnes")
		_expect(_find_label(game, "En marche") != null, "La liste reprend la marche solo")
		await _expect_war_layout(game, "Liste des campagnes")
		var arrival := _find_label(game, "Arrivée prévue")
		_expect(arrival != null and arrival.size.y <= 30, "L’échéance reste lisible sur une ligne")
		await _capture(screenshot_dir, "mobile-campagnes")
	_press(game, "Territoires")
	if _find_button(game, "Fermer") != null:
		_press(game, "Fermer")
	game._hex_map.focus_cell("1:0")
	if game._hex_map.has_method("army_markers"):
		var markers: Array = game._hex_map.army_markers()
		_expect(markers.size() == 1 and markers[0]["cell"] == "0:0", "Le pion part de la capitale")
	else:
		_expect(false, "La carte dessine un pion pour la marche")
	await _capture(screenshot_dir, "mobile-carte-marche")

	game._valley.free()
	var valley := RecordingValley.new()
	game.add_child(valley)
	game._valley = valley
	valley.updated.connect(game._receive_valley)
	var city := World.new(game.world.now)
	Strategy.ensure(city)
	city.strategy_data["units"]["garde"] = 20
	city.strategy_data["heroes"]["runes"] = true
	Strategy.select_hero(city, "runes")
	var atlas := Territory.new_map(city.now, true)
	atlas["tiles"]["1:0"] = {"city": "0:0", "building": "fortin", "level": 1, "population": 3}
	var neighbor := {"seat": 2, "online": true, "level": 1}
	var report := {"finished": [], "rivals": []}
	var snapshot := city.snapshot()
	var due := city.now + 3600
	var invite := {"target": "2:0", "status": "invited", "lead": "2", "invited": "1", "expires_at": due}
	var raid := {"target": "1:0", "status": "marching", "lead": "2:-2", "defender": "1", "marches": [
		{"seat": "2:-2", "status": "marching", "origin": "2:-1", "destination": "1:0",
			"position": "2:-1", "path": ["2:-1", "1:0"], "arrival_at": due}
	]}
	snapshot["wars"] = {"invite": invite, "raid": raid}
	valley.state = "connecting"
	valley._deliver(snapshot, neighbor, atlas, report, {})
	var raid_notice: Label = game._war_raid_text
	var invitation_notice: Label = game._war_invitation_text
	_expect(raid_notice.is_visible_in_tree() and raid_notice.text.contains("Une armée bot marche")
		and raid_notice.text.contains("Arrivée") and raid_notice.text.contains("renforts"),
		"Une marche de bot déclenche une alerte avec l’heure d’arrivée et un conseil")
	_expect(invitation_notice.is_visible_in_tree() and invitation_notice.text.begins_with("Invitation de l’alliée"),
		"L’invitation déclenche une notification visible")
	_press(game, "Territoires")
	game._choose_atlas_location("-3:1")
	var bot_markers: Array = game._hex_map.army_markers()
	_expect(bot_markers.size() == 1 and bot_markers[0]["cell"] == "2:-1"
		and bot_markers[0]["path"] == ["2:-1", "1:0"], "Le pion et le trajet restant partent de la case actuelle du bot")
	if _find_button(game, "Envoyer une armée") != null:
		_press(game, "Envoyer une armée")
		_expect(_find_button(game, "Proposer une expédition commune") != null,
			"La vallée propose une expédition commune depuis la composition")
		var guards: Node = game.find_child("Armee_garde", true, false)
		if guards != null:
			_press(guards, "+")
			var submit := _find_button(game, "Envoyer")
			_expect(submit != null and not submit.disabled, "L’ordre composé est prêt à partir")
			if submit != null:
				submit.pressed.emit()
				submit.pressed.emit()
			_expect(valley.orders == [["guerre", ["envoyer", "-3:1", {"garde": 1}]]],
				"L’envoi en vallée transmet une fois la cible et les unités sélectionnées")
			valley._deliver(snapshot, neighbor, atlas, report, {"ok": false, "message": "Trajet refusé par la vallée."})
			var refusal := _find_label(game, "Trajet refusé par la vallée.")
			_expect(refusal != null and refusal.autowrap_mode == TextServer.AUTOWRAP_OFF,
				"Le refus est visible sur une ligne")
			await _expect_war_layout(game, "Composition de l’armée")
			_press(game, "Envoyer")
			city.strategy_data["units"]["garde"] = 19
			snapshot["strategy"] = city.snapshot()["strategy"]
			snapshot["wars"]["depart"] = {"status": "marching", "lead": "1", "target": "-3:1",
				"marches": [{"seat": "1", "status": "marching", "origin": "0:0", "destination": "-3:1",
					"position": "0:0", "arrival_at": due, "path": ["0:0", "-1:0", "-2:0", "-3:1"]}]}
			valley._deliver(snapshot, neighbor, atlas, report,
				{"ok": true, "war_id": "depart", "arrival_at": due, "message": "Armée en marche."})
			_expect(Strategy.army(game.world)["garde"] == 19 and _find_label(game, "Armée en marche.") != null,
				"La réponse valide ouvre la campagne et affiche la réserve corrigée par le serveur")
	_press(game, "Expéditions")
	if _find_button(game, "Retour") != null:
		_press(game, "Retour")
	if _find_button(game, "Campagnes") != null:
		_press(game, "Campagnes")
	var join := _find_button(game, "Rejoindre l’expédition")
	_expect(join != null and _find_label(game, "Expire dans") != null,
		"La carte d’invitation de l’alliée permet de rejoindre avant l’échéance")
	if join != null:
		join.pressed.emit()
		var guards: Node = game.find_child("Armee_garde", true, false)
		if guards != null:
			_press(guards, "+")
			var submit := _find_button(game, "Rejoindre l’expédition")
			_expect(submit != null and not submit.disabled, "L’invitée peut engager un contingent")
			if submit != null and not submit.disabled:
				submit.pressed.emit()
				_expect(valley.orders.back() == ["guerre", ["rejoindre", "invite", {"garde": 1}]],
					"Rejoindre envoie le contingent à la bonne invitation")
				valley._deliver(snapshot, neighbor, atlas, report, {"ok": false, "message": "Invitation expirée."})
	var source := {"initial": {"garde": 6}, "reinforcements": {}, "survivors": {"garde": 5},
		"dead": {"garde": 1}, "wounded": {}}
	raid.merge({"status": "besieging", "attacked_tiles": ["1:0"], "battle": {
		"started_at": city.now, "duration_seconds": 0.0, "winner": "", "status": "active",
		"forces": {"attacker": {"owner": "2:-2", "initial": 6, "survivors": 5, "sources": {"2:-2": source}},
			"defender": {"owner": "1", "initial": 6, "survivors": 5, "sources": {"1": source}}}
	}}, true)
	raid["marches"][0].merge({"status": "arrived", "position": "1:0"}, true)
	valley._deliver(snapshot, neighbor, atlas, report, {})
	_press(game, "Territoires")
	game._choose_atlas_location("1:0")
	_expect(_find_button(game, "Évacuer") != null, "Une parcelle très exposée offre l’évacuation pendant le siège")
	if _find_button(game, "Voir le siège") != null:
		_press(game, "Voir le siège")
		await _expect_war_layout(game, "Fiche du siège")
		await _capture(screenshot_dir, "mobile-fiche-siege")
		_press(game, "Ouvrir la bataille du siège")
		_expect(_find_label(game, "Bataille du siège") != null and _find_label(game, "Bilan par provenance") != null,
			"L’écran de bataille présente les pertes de chaque contingent du siège")
		await _expect_war_layout(game, "Bataille du siège")
	if _find_button(game, "Évacuer") != null:
		var before := valley.orders.size()
		_press(game, "Évacuer")
		var confirmation := _find_confirmation(game)
		_expect(valley.orders.size() == before and confirmation != null
			and confirmation.dialog_text.contains("Fortin") and confirmation.dialog_text.contains("3 habitants"),
			"Évacuer annonce le bâtiment perdu et les habitants sauvés avant l’ordre")
		if confirmation != null:
			confirmation.confirmed.emit()
			_expect(valley.orders.back() == ["guerre", ["evacuer", "raid"]],
				"La confirmation transmet l’ordre d’évacuation")
			var evacuation := {"tile": "1:0", "buildings_lost": ["fortin"], "residents_saved": {"0:0": 3}}
			raid["evacuation"] = evacuation
			valley._deliver(snapshot, neighbor, atlas, report,
				{"ok": true, "war_id": "raid", "evacuation": evacuation, "message": "Les habitants ont regagné leur cité."})
			_expect(_find_label(game, "Case évacuée") != null and _find_button(game, "Évacuer") == null,
				"Le bilan d’évacuation remplace l’action après la réponse")
	var ally_raid := raid.merged({"target": "2:3", "defender": "2", "attacked_tiles": ["2:3"], "evacuation": {}}, true)
	snapshot["wars"]["alliee"] = ally_raid
	valley._deliver(snapshot, neighbor, atlas, report, {})
	_press(game, "Territoires")
	game._choose_atlas_location("2:3")
	var reinforce := _find_button(game, "Envoyer des renforts")
	_expect(reinforce != null and _find_button(game, "Évacuer") == null,
		"Une case de l’alliée assiégée accepte le renfort de vos unités")
	if reinforce != null:
		reinforce.pressed.emit()
		var guards: Node = game.find_child("Armee_garde", true, false)
		if guards != null:
			_press(guards, "+")
			_press(game, "Envoyer des renforts")
			_expect(valley.orders.back() == ["guerre", ["renfort", "alliee", {"garde": 1}]],
				"Les renforts rejoignent le siège allié sans engager le héros")
	game.free()
	root.content_scale_size = canvas
	root.size = window


func _verify_bot_cities(folder: String, screenshot_dir: String) -> void:
	var canvas := root.content_scale_size
	var window := root.size
	root.size = Vector2i(390, 844)
	root.content_scale_size = Vector2i(390, 844)
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	var capital: String = Strategy.CITIES["cendres"]["tile"]
	var atlas: Dictionary = game._territory_map()
	game._advance_world(Bots.next_tick(atlas))
	var land: String = atlas["bot_tiles"].find_key(capital)
	_expect(not land.is_empty(), "Cendrecime rattache une terre au premier jour")
	_press(game, "Territoires")
	await process_frame
	_expect(game._hex_map.has_method("_bot_tint") and game._hex_map._bot_tint(land) == game._hex_map._bot_tint(capital)
		and game._hex_map._bot_tint(capital) != game._hex_map._bot_tint("-3:0")
		and game._hex_map._bot_tint(capital) != game._hex_map._bot_tint("-12:10"),
		"Capitale et terres de Cendrecime partagent une teinte distincte de l’Aube et des humains")
	game._hex_map.restore_camera(Vector3(-62, -60, 0.50))
	await _capture(screenshot_dir, "mobile-cites-bots-carte")
	await _select_hex(game, capital, screenshot_dir)
	_expect(game._sheet_title.text == "Cendrecime", "Le toucher ouvre la fiche de Cendrecime")
	_expect(_find_label(game._options, "Pacte des Cendres") != null
		and _find_label(game._options, "Spécialité · Pierre · 2 cases") != null,
		"La fiche affiche la faction, la spécialité et la taille actuelle")
	_expect(_find_label(game._options, "Vend") != null and _find_label(game._options, "Recherche") != null
		and _find_label(game._options, "Menace pour Pandagart") != null,
		"La fiche distingue excédents, déficits et menace pour le joueur")
	await _expect_war_layout(game, "La fiche de Cendrecime")
	await _capture(screenshot_dir, "mobile-cites-bots-cendrecime")
	_press(game, "Commercer")
	_expect(game.view == "marché" and game.strategy_panels.market_city == "cendres",
		"Commercer ouvre le marché sur Cendrecime")
	if game.view != "marché":
		game._select_view("marché")
	var destinations := game.find_child("DestinationMarche", true, false) as OptionButton
	_expect(destinations != null and destinations.item_count == 6, "Le marché propose les six cités")
	if destinations != null:
		for i in destinations.item_count:
			var city: String = destinations.get_item_metadata(i)
			var bot: Dictionary = atlas["kingdoms"][Strategy.CITIES[city]["tile"]]
			_expect(bot["name"] in destinations.get_item_text(i)
				and Ui.BOT_FACTIONS[bot["faction"]]["name"] in destinations.get_item_text(i)
				and game.world.resource_name(bot["specialty"]) in destinations.get_item_text(i),
				"Le choix du marché affiche la faction et la spécialité de " + bot["name"])
	for good: String in Strategy.MARKET_GOODS:
		var choice := game.find_child("Marchandise_" + good, true, false) as Button
		var quote := Strategy.trade_quote(game.world, "cendres", good)
		_expect(choice != null and ("Recherché" in choice.accessibility_name) == (quote["balance"] < 0),
			"Le marché signale le déficit de " + game.world.resource_name(good))
		if choice != null and quote["balance"] < 0:
			_expect("%s écus" % quote["sell"] in choice.text, "La demande affiche le prix réel de vente")
	await _expect_war_layout(game, "Le marché des six cités")
	await _capture(screenshot_dir, "mobile-cites-bots-marche")
	atlas["kingdoms"].erase(capital)
	atlas["bot_tiles"].erase(land)
	atlas["tiles"][capital] = {"city": "0:0", "building": "", "level": 0}
	game._render(false)
	destinations = game.find_child("DestinationMarche", true, false) as OptionButton
	_expect(destinations != null and destinations.item_count == 6 and "Cendrecime" in destinations.text
		and _find_button(game._options, "Vendre") != null, "Le marché reste utilisable après la conquête d’une capitale bot")
	_press(game, "Chronique")
	_expect(_find_label(game._options, "Les cités s’étendent") != null, "Une expansion apparaît dans la chronique")
	await _expect_war_layout(game, "La chronique des cités")
	await _verify_bot_valley(game, folder)
	game.free()
	root.content_scale_size = canvas
	root.size = window


func _verify_bot_valley(game: Control, folder: String) -> void:
	var host := BotValleyHost.new()
	root.add_child(host)
	var port := 32_000 + randi_range(0, 9000)
	var path := folder.path_join("vallee")
	var started := host.serve("127.0.0.1", port, path, ["forme-une", "forme-deux"]) == OK
	_expect(started, "Le serveur du jeu peut enregistrer la chronique des bots")
	if started:
		var atlas := host.territory_map
		var capital := "2:-2"
		atlas["kingdoms"][capital]["aggressiveness"] = 1.0
		atlas["kingdoms"][capital]["specialty"] = "fer"
		atlas["tiles"]["1:0"] = {"city": "0:0", "building": "fortin", "level": 5}
		atlas["tiles"]["2:1"] = {"city": "2:2", "building": "fortin", "level": 5, "damaged": true}
		var first_day := Bots.next_tick(atlas)
		host.clock += 21 * Bots.DAY
		var reports := host._advance_valley(host.clock)
		var events: Array = reports.get(2, {}).get("finished", [])
		_expect(host._worlds[1].chronicle == host._worlds[2].chronicle,
			"Les deux sièges reçoivent les mêmes événements des bots")
		_expect(events.any(func(event: Dictionary) -> bool:
				return event["title"] == "Cendrecime se spécialise" and event["at"] == first_day),
			"La chronique date la nouvelle spécialité du jour où elle change")
		_expect(events.any(func(event: Dictionary) -> bool: return "prend une essence" in event["title"])
			and events.any(func(event: Dictionary) -> bool: return "conteste un gisement" in event["title"]),
			"La chronique annonce les essences prises et les griefs")
		_expect(events.any(func(event: Dictionary) -> bool:
				return event["title"] == "Les cités s’étendent" and event["at"] == first_day),
			"Le rattrapage de plusieurs jours conserve les dates d’expansion")
		var restored := BotValleyHost.new()
		restored._save_path = host._save_path
		var loaded := restored._load_state(path, host.clock)
		_expect(loaded and restored.territory_map["bot_tiles"] == atlas["bot_tiles"],
			"Le rattrapage est enregistré dans la carte de la vallée")
		if loaded:
			for seat in [1, 2]:
				var history: Array = restored._worlds[seat].chronicle
				for entry: Dictionary in history:
					entry["at"] = int(entry["at"])
				_expect(history == host._worlds[seat].chronicle, "La chronique du siège survit au rechargement")
		restored.free()
		game._valley_seat = 2
		game._valley.join("127.0.0.1", port, 2, "forme-deux")
		var deadline := Time.get_ticks_msec() + 3000
		while not game._remote_play and Time.get_ticks_msec() < deadline:
			await process_frame
		_expect(game._remote_play, "Lunargent rejoint le serveur du jeu")
		if game._remote_play:
			_press(game, "Territoires")
			game._choose_atlas_location(capital)
			_expect(_find_label(game._options, "Menace pour Lunargent") != null
				and _find_label(game._options, "Hostile") != null,
				"La menace ignore le fortin allié et le fortin endommagé")
			atlas["tiles"]["2:1"].erase("damaged")
			game._valley.refresh()
			deadline = Time.get_ticks_msec() + 3000
			while _find_label(game._options, "Méfiante") == null and Time.get_ticks_msec() < deadline:
				await process_frame
			_expect(_find_label(game._options, "Méfiante") != null, "Un fortin intact diminue la menace du siège")
			var found := false
			for cell: String in atlas["kingdoms"]:
				var bot: Dictionary = atlas["kingdoms"][cell]
				var grievances: Dictionary = bot["grievances"]
				if grievances.is_empty():
					continue
				var site: String = grievances.keys()[0]
				var essence: String = game.world.resource_name(HexMap.deposit(site)["resource"])
				var rival: String = atlas["kingdoms"][grievances[site]["against"]]["name"]
				game._choose_atlas_location(cell)
				found = _find_label(game._options, "Convoite « %s » à %s · terres de %s." % [essence, HexMap.title(site), rival]) != null
				break
			_expect(found, "La fiche indique le gisement convoité et la cité qui le détient")
			_press(game, "Chronique")
			_expect(game.world.chronicle == host._worlds[2].chronicle, "La chronique du siège provient de la vallée")
		game._valley.leave()
	host.free()
	DirAccess.remove_absolute(path.path_join("carte-vallee.json"))
	DirAccess.remove_absolute(path)


func _expect_war_layout(game: Control, screen: String) -> void:
	await process_frame
	await process_frame
	_expect(game.get_viewport_rect().size == Vector2(390, 844)
		and game.get_viewport_rect().encloses(game._sheet.surface.get_global_rect())
		and game._options.get_combined_minimum_size().x <= game._scroll.size.x,
		screen + " tient en 390 × 844")


func _map_gestures(game: Control) -> void:
	var map = game._hex_map
	var before: Vector3 = map.camera_state()
	var screen: Vector2 = map.screen_for_cell("0:0")
	var middle: Vector2 = map.get_global_transform_with_canvas() * screen
	_atlas_finger(0, true, middle - Vector2(35, 0))
	_atlas_finger(1, true, middle + Vector2(35, 0))
	var pinch := InputEventScreenDrag.new()
	pinch.index = 1
	pinch.position = middle + Vector2(73, 0)
	pinch.relative = Vector2(38, 0)
	root.push_input(pinch, true)
	_expect(map.camera_state().z > before.z, "Deux doigts peuvent zoomer sur la carte hexagonale")
	_atlas_finger(1, false, pinch.position)
	_atlas_finger(0, false, middle - Vector2(35, 0))
	var after_pinch: Vector3 = map.camera_state()
	_atlas_finger(0, true, middle)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = middle + Vector2(64, 7)
	drag.relative = Vector2(64, 7)
	root.push_input(drag, true)
	_atlas_finger(0, false, drag.position)
	_expect(absf(map.camera_state().x - after_pinch.x) > 10.0, "Le glissement déplace la carte hexagonale")


func _atlas_finger(index: int, pressed: bool, point: Vector2) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = index
	touch.pressed = pressed
	touch.position = point
	root.push_input(touch, true)


func _touch_button(button: Button) -> void:
	var center := button.get_global_transform_with_canvas() * (button.size * 0.5)
	for down in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.position = root.get_final_transform() * center
		touch.window_id = root.get_window_id()
		touch.pressed = down
		Input.parse_input_event(touch)
		Input.flush_buffered_events()


func _expect_touch_style(button: Button) -> void:
	if button == null:
		return
	_expect(button.tooltip_text.is_empty(), "Aucune infobulle au survol · " + button.text)
	_expect(button.get_theme_stylebox("normal") == button.get_theme_stylebox("hover"),
		"Le survol ne change pas le style au repos · " + button.text)
	_expect(button.get_theme_stylebox("pressed") == button.get_theme_stylebox("hover_pressed"),
		"L’appui garde le même style avec ou sans survol · " + button.text)


func _select_hex(game: Control, id: String, screenshot_dir: String) -> void:
	if screenshot_dir.is_empty():
		game._choose_atlas_location(id)
		return
	await process_frame
	var map = game._hex_map
	var point: Vector2 = map.get_global_transform_with_canvas() * map.screen_for_cell(id)
	_send_mouse_button(point, true)
	_send_mouse_button(point, false)
	_expect(game._atlas_selected == id, "Un clic sélectionne la bonne case " + id)


func _verify_finished_city(folder: String, screenshot_dir: String) -> void:
	if not screenshot_dir.is_empty():
		root.size = Vector2i(390, 844)
		await process_frame
	var normal_city := World.new(int(Time.get_unix_time_from_system()))
	_expect(Store.new(folder).save(normal_city), "Une sauvegarde de partie ordinaire existe avant la démonstration")
	var first_slot := folder.path_join("a.json")
	var original_save := FileAccess.get_file_as_bytes(first_slot)
	var game = Game.instantiate()
	game.save_folder = folder
	game.set("demo_city", true)
	root.add_child(game)
	await process_frame
	_expect(game.world.building_level("academie") == 5, "La ville de démonstration démarre à l’académie de niveau 5")
	_expect(game._city._visible_clearings.size() == World.LOTS.size(), "Toutes les parcelles de la ville finie sont révélées")
	var buildings: Array = game.world.lots.values()
	for id in World.LOT_BUILDINGS:
		_expect(id in buildings, "Un bâtiment de chaque type est présent dans la démo · " + id)
	_expect(_find_label(game, "Ville de démonstration") != null, "La ville de test est identifiée dans le jeu")
	_expect(game._city.camera.size < 35.0 and game._city.camera.size > game._city.DEFAULT_ZOOM
		and not game._city.is_camera_offset(), "La démonstration s’ouvre sur une vue d’ensemble rapprochée")
	var final_mist: Variant = game._city._fog_material.get_shader_parameter("density")
	_expect(final_mist is float and final_mist < 0.065, "La brume devient légère quand toute la cité est découverte")
	var valley_floor := game._city.get("_ground_material") as ShaderMaterial
	_expect(valley_floor != null and valley_floor.shader.resource_path.ends_with("valley_ground.gdshader"),
		"La ville découverte repose sur un fond de vallée terrestre")
	var academy: Node3D = game._city._settlement["academie"]
	var workshop: Node3D = game._city._settlement["atelier"]
	_expect(academy.position.distance_to(workshop.position) > 8.2, "La place respire entre l’académie et le quartier artisanal")
	await _capture(screenshot_dir, "mobile-plan-complet")
	_press_site(game, "academie")
	_expect(game._sheet.visible, "Les bâtiments de la ville finie restent interactifs")
	game._save()
	game.free()
	_expect(FileAccess.get_file_as_bytes(first_slot) == original_save and not FileAccess.file_exists(folder.path_join("b.json")),
		"La démonstration laisse les sauvegardes normales intactes")


func _verify_city_palettes(folder: String, screenshot_dir: String) -> void:
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	game._city.set_camera_view(game.CityDemo.CAMERA_CENTER, game.CityDemo.CAMERA_ZOOM)
	var previous_mist := 1.0
	var previous_ground := Color.TRANSPARENT
	for level in range(1, 6):
		game.world.levels["academie"] = level
		for lot in game.CityDemo.BUILDING_PLAN:
			if game.world.lot_unlocked(lot):
				game.world.lots[lot] = game.CityDemo.BUILDING_PLAN[lot]
				game.world.lot_levels[lot] = 1
		game._render(true)
		if not screenshot_dir.is_empty() and level > 1:
			await create_timer(1.02).timeout
		var current_mist: float = game._city._fog_material.get_shader_parameter("density")
		var current_ground: Color = game._city._ground_material.get_shader_parameter("soil_color")
		_expect(current_mist < previous_mist and current_ground != previous_ground,
			"Le palier %s change l’ambiance et allège la brume" % level)
		previous_mist = current_mist
		previous_ground = current_ground
		await _capture(screenshot_dir, "mobile-ambiance-%s" % level)
	game.free()


func _capture(destination: String, name: String) -> void:
	if destination.is_empty():
		return
	await create_timer(0.35).timeout
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	_expect(picture != null and picture.save_png(destination.path_join(name + ".png")) == OK, "Capture " + name)


func _verify_motion(game: Control) -> void:
	_press(game, "Bois")
	_expect(game._sheet.visible and game._sheet.surface.visible and game._sheet.progress < 1.0,
		"La fiche reçoit son contenu dès le début du mouvement")
	await create_timer(0.38).timeout
	await process_frame
	_expect(is_equal_approx(game._sheet.progress, 1.0), "La fiche termine son ouverture")
	_press(game, "Fermer")
	_expect(not game._sheet.visible and game._sheet.surface.get_mouse_filter_with_override() == Control.MOUSE_FILTER_IGNORE,
		"La fermeture rend immédiatement la carte interactive")
	_press(game, "Herbes")
	await create_timer(0.38).timeout
	_expect(game._sheet.visible and game._sheet.surface.visible and game._sheet_title.text == "Herbes",
		"Rouvrir pendant la fermeture garde la nouvelle fiche")
	var territories: Button = game._tab_buttons["territoires"]
	_touch_button(territories)
	_expect(game.view == "territoires", "La nouvelle barre s’utilise au toucher")
	var emblem := territories.find_child("Emblem", true, false) as TextureRect
	await create_timer(0.055).timeout
	if emblem != null:
		_expect((not is_zero_approx(emblem.rotation)) == game.Ui.Motion.has_movement(),
			"L’emblème pivote avec le mouvement activé")
	await process_frame
	_press(game, "Marché")
	await create_timer(0.36).timeout
	await process_frame
	var current: Button = game._tab_buttons["marché"]
	_expect(game._nav_cursor.position.is_equal_approx(current.position + Vector2.ONE),
		"Après deux changements rapides, le repère s’aligne sur le dernier onglet")
	var current_emblem := current.find_child("Emblem", true, false) as TextureRect
	if emblem != null and current_emblem != null:
		_expect(is_zero_approx(emblem.rotation) and is_zero_approx(current_emblem.rotation),
			"Les emblèmes retrouvent leur pose après le changement d’onglet")
	_press(game, "Cité")
	await create_timer(0.24).timeout


func _find_confirmation(node: Node) -> ConfirmationDialog:
	for child in node.get_children():
		if child is ConfirmationDialog:
			return child
	return null


func _press(node: Node, caption: String) -> void:
	var button := _find_button(node, caption)
	_expect(button != null and not button.disabled, "Action disponible · " + caption)
	if button != null and not button.disabled:
		button.pressed.emit()


func _press_site(node: Node, id: String) -> void:
	var button := node.find_child("site_" + id, true, false) as Button
	_expect(button != null and button.is_visible_in_tree(), "Le lieu est accessible sur la carte · " + id)
	if button != null:
		button.pressed.emit()


func _tap_model(game: Control, id: String, detail := Vector3.ZERO) -> void:
	var site: Dictionary = game._city.SITES[id]
	var core: Vector3 = site["position"] + (Vector3.UP * site["size"] * 0.49 if detail == Vector3.ZERO else detail)
	_tap_world_point(game, core)


func _tap_world_point(game: Control, core: Vector3) -> void:
	var stage = game._city
	var local_pos: Vector2 = stage.camera.unproject_position(core) * stage.size / Vector2(stage._viewport.size)
	var press_at: Vector2 = stage.get_global_transform_with_canvas() * local_pos
	_send_mouse_button(press_at, true)
	_send_mouse_button(press_at, false)


func _cancel_touch(game: Control) -> void:
	var stage = game._city
	var site: Dictionary = stage.SITES["atelier"]
	var core: Vector3 = site["position"] + Vector3.UP * site["size"] * 0.49
	var local_pos: Vector2 = stage.camera.unproject_position(core) * stage.size / Vector2(stage._viewport.size)
	var point: Vector2 = stage.get_global_transform_with_canvas() * local_pos
	var touch := InputEventScreenTouch.new()
	touch.position = point
	touch.pressed = true
	root.push_input(touch, true)
	var cancel := InputEventScreenTouch.new()
	cancel.position = point
	cancel.canceled = true
	root.push_input(cancel, true)
	_expect(not game._sheet.visible, "Un toucher annulé par le système n’ouvre pas de panneau")


func _drag_board(game: Control) -> void:
	var stage = game._city
	var start: Vector2 = stage.get_global_transform_with_canvas() * (stage.size * Vector2(0.46, 0.61))
	var original: Vector3 = stage.camera.position
	_send_mouse_button(start, true)
	var motion := InputEventMouseMotion.new()
	motion.position = start + Vector2(28, 46)
	motion.relative = Vector2(28, 46)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	_send_mouse_button(motion.position, false)
	_expect(not stage.camera.position.is_equal_approx(original), "Glisser la carte déplace la caméra réelle")
	stage._offset = Vector3.ZERO
	stage._place_camera()


func _send_mouse_button(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	root.push_input(event, true)


func _explore_city(game: Control, screenshot_dir: String) -> void:
	var stage = game._city
	var hud := game.find_child("ResourceBar", true, false) as Control
	var position_before := hud.global_position if hud != null else Vector2.ZERO
	stage._start_pan(Vector2(210, 480))
	stage._pan(Vector2(210, 842), Vector2(0, 362))
	stage._end_pan(Vector2(210, 842))
	_expect(absf(stage._offset.z) > 4.5, "La caméra parcourt les abords de la cité")
	_expect(hud != null and hud.global_position.is_equal_approx(position_before), "Les ressources restent fixes pendant l’exploration")
	await _capture(screenshot_dir, "mobile-exploration")
	var position_saved: Vector3 = stage.camera.position
	_press(game, "Territoires")
	_press(game, "Cité")
	_expect(game._city.camera.position.is_equal_approx(position_saved), "Revenir d’un autre écran retrouve le cadrage de la cité")
	_press(game, "Recentrer")


func _zoom_board(game: Control) -> void:
	var stage = game._city
	var initial: float = stage.camera.size
	var wheel := InputEventMouseButton.new()
	wheel.position = stage.get_global_transform_with_canvas() * (stage.size * Vector2(0.46, 0.61))
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	root.push_input(wheel, true)
	_expect(stage.camera.size < initial, "La molette rapproche la caméra du village")
	var first := InputEventScreenTouch.new()
	first.index = 0
	first.pressed = true
	first.position = wheel.position - Vector2(42, 0)
	root.push_input(first, true)
	var second := InputEventScreenTouch.new()
	second.index = 1
	second.pressed = true
	second.position = wheel.position + Vector2(48, 0)
	root.push_input(second, true)
	var after_wheel: float = stage.camera.size
	var spread := InputEventScreenDrag.new()
	spread.index = 1
	spread.position = second.position + Vector2(38, 0)
	spread.relative = Vector2(38, 0)
	root.push_input(spread, true)
	_expect(stage.camera.size < after_wheel, "Écarter deux doigts rapproche la carte")
	for index in [0, 1]:
		var release := InputEventScreenTouch.new()
		release.index = index
		release.position = first.position if index == 0 else spread.position
		root.push_input(release, true)
	_press(game, "Recentrer")
	_expect(is_equal_approx(stage.camera.size, initial), "Le recentrage retrouve le cadrage de départ")


func _find_button(node: Node, caption: String) -> Button:
	if node.get_meta("exiting", false):
		return null
	for child in node.get_children():
		if child is Button and child.text == caption and child.is_visible_in_tree():
			return child
		var result := _find_button(child, caption)
		if result != null:
			return result
	return null


func _find_label(node: Node, caption: String) -> Label:
	if node.get_meta("exiting", false):
		return null
	for child in node.get_children():
		if child is Label and child.text == caption and child.is_visible_in_tree():
			return child
		var result := _find_label(child, caption)
		if result != null:
			return result
	return null


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("ÉCHEC — ", message)
