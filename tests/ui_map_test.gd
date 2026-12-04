extends "res://tests/support/ui_test.gd"

const Game = preload("res://main.tscn")
const GameValley = preload("res://scripts/game_valley.gd")
const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Ui = preload("res://scripts/ui.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const HexAtlas = preload("res://scripts/hex_atlas.gd")
const HexMap = preload("res://scripts/territory_map.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const CityFixture = preload("res://tests/support/city_fixture.gd")

class BotValleyHost extends GameValley:
	var clock := 1_800_000_000

	func _timestamp() -> int:
		return clock


func _run() -> void:
	root.size=Vector2i(390,844)
	root.content_scale_size=root.size
	# Ces scénarios sont écrits sur la géographie historique ; la vallée v2 a ses propres tests.
	HexMap.new_games = HexMap.HISTORIC
	if "--atlas-only" in OS.get_cmdline_user_args():
		await _verify_render_cache()
		await _finish("atlas · cadrage, filtres, masques et climat",[])
		return
	var screenshot_dir := _screenshot_dir()
	await _verify_map(screenshot_dir)
	await _verify_render_cache()
	await _verify_render_power()
	await _verify_closed_map_views()
	await _verify_territory_game(_test_folder.path_join("territoires"), screenshot_dir)
	await _verify_bourg_sheet(_test_folder.path_join("bourg"), screenshot_dir)
	await _verify_bot_cities(_test_folder.path_join("bots"), screenshot_dir)
	await _verify_unstable_tile(_test_folder.path_join("influence"))
	_finish("ui_map", ["territoires", "bourg", "bots", "influence"])


## Cité établie (12 habitants, Académie 1 : capacité 8) qui tient neuf cases : la plus
## lointaine, l’Affleurement des Silex (3:-1), devient instable dès l’ouverture.
static func unstable_city(now: int) -> World:
	var seeded := CityFixture.established(now - 60)
	seeded.strategy_data["premiere_lanterne"] = {"phase": "done", "skipped": true, "visits": {}}
	var atlas: Dictionary = Territory.map_state(seeded)
	for id: String in ["1:0", "1:-1", "0:-1", "-1:0", "-1:1", "2:0", "2:-1", "3:-1"]:
		atlas["tiles"][id] = {"city": "0:0", "building": "", "level": 0}
	return seeded


func _verify_unstable_tile(folder: String) -> void:
	_expect(Store.new(folder).save(unstable_city(int(Time.get_unix_time_from_system()))), "La cité trop étendue est sauvegardée")
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	_press(game, "Territoires")
	game.render(true)
	var plot: Dictionary = Territory.tile(game.world, "3:-1")
	_expect(plot.has(HexMap.UNSTABLE_KEY), "La case la plus lointaine est instable à l’ouverture")
	var header := game.find_child("CapaciteInfluence", true, false) as Label
	_expect(header != null and header.is_visible_in_tree() and header.text == "Influence 9 / 8 · 1 case instable",
		"L’écran des territoires affiche la capacité d’influence")
	await process_frame
	# Hors web (iPhone), l’entrée de la vallée partage la rangée du titre : elle ne doit pas être rognée.
	var entry: Button = game.map._atlas_valley
	var font := entry.get_theme_font("font")
	var needed := font.get_string_size(entry.text, HORIZONTAL_ALIGNMENT_LEFT, -1, entry.get_theme_font_size("font_size")).x
	_expect(entry.is_visible_in_tree() and entry.size.x >= needed and entry.get_global_rect().end.x <= root.size.x
		and header.get_global_rect().end.x <= entry.get_global_rect().position.x,
		"« %s » reste lisible en entier à côté du titre de la carte : %.0f / %.0f pt" % [entry.text, entry.size.x, needed])
	game.map.select_cell("3:-1")
	var status := game.shell.options.find_child("CaseInstable", true, false) as Label
	_expect(status != null and status.visible and status.text.begins_with("Instable : il manque 2 habitants"),
		"La fiche de la case indique les habitants manquants")
	_press(game, "Fermer")
	game.map.select_cell("3:0")
	var warning := game.shell.options.find_child("AlerteInfluence", true, false) as Label
	_expect(warning != null and warning.text.begins_with("Influence 9 / 8"),
		"Avant un rattachement, la fiche prévient que la capacité est dépassée")
	game.free()
	await process_frame


func _verify_render_cache() -> void:
	var original_size:=root.size
	var original_scale:=root.content_scale_size
	root.size=Vector2i(390,844)
	root.content_scale_size=root.size
	var map:=HexAtlas.new()
	map.size=Vector2(390,844)
	var data:=Territory.new_map(1_800_000_000,true,HexMap.HISTORIC)
	map.sync(data,"2","")
	root.add_child(map)
	await process_frame
	await process_frame
	_expect(map.zoom_band()=="region" and absf(map.cell_width_points()-18.0)<0.2,"Ouverture régionale à 18 pt sur 390")
	_expect(map.screen_for_cell("2:2").distance_to(map._anchor())<.05,"La région s’ouvre sur le siège connecté")
	var home_color:=map._owner_color("0:0")
	map.sync(data,"1","")
	_expect(map._owner_color("0:0")==home_color and home_color==Color("#b88735"),"Le pigment du propriétaire ne dépend pas de l’observateur")
	_expect(map.secondary_count()==0 and map._deposit_markers.is_empty(),"Aucune cible secondaire sans filtre en région")
	await process_frame
	await process_frame
	var signature:=map._stamp
	var borders:Dictionary=map._ownership_sectors.batches.duplicate()
	data.seats["1"]["at"]=123
	data.cities["0:0"]["stock"]={"bois":24}
	map.sync(data,"1","")
	_expect(map._stamp==signature and map._ownership_sectors.batches==borders,"Une livraison préserve les frontières et le dessin des villes")
	data.seats["1"]["claims"]={"essai":{"tile":"1:0"}}
	map.sync(data,"1","1:0")
	_expect(map._pending_claim and map._stamp==signature,"Le rattachement sélectionné apparaît sans invalider les possessions")
	data.seats["1"]["claims"].clear()
	map.sync(data,"1","")
	var first:=map.render_cache_stats()
	await process_frame
	_expect(map.render_cache_stats()==first,"Le relief et les cibles restent retenus à l’image suivante")
	map.show_overview()
	_expect(map._flat_cells.size()==5419 and map._label_rects.size()==8,"Les 5 419 cases et les huit capitales figurent au panorama")
	for d:Vector2i in HexMap.NEIGHBORS:
		var id:=HexMap.key(d*42)
		_expect(map._cell_at(map.screen_for_cell(id))==d*42,"Projection aller-retour du bord "+id)
	var cell_events:=[]
	map.location_selected.connect(func(id): cell_events.append(id))
	var outside:=map._screen(map._position(Vector2i(0,49)))
	map._pointer(outside,true)
	map._pointer(outside,false)
	_expect(cell_events.is_empty(),"Le décor extérieur ne répond pas au toucher")
	map.show_region()
	map.sync_wars({"guerre":{"marches":[{"position":"3:1","path":["3:1","4:1"],"seat":"1","status":"marching","strength":7,"fraction":.4}]}})
	map.sync_caravans([{"origin":"0:0","destination":"-3:0"}])
	for mask in 8:
		map.set_filters(bool(mask&1),bool(mask&2),bool(mask&4))
		_expect(map.secondary_count()<=6,"Budget partagé de six repères en région")
		var seen:={}
		for pin:Dictionary in map._secondary:
			seen[pin.family]=true
			_expect(bool(map.filters_state()[pin.family]),"Le repère visible appartient à un filtre actif")
		if mask&1: _expect(seen.has("deposits"),"Résultat Gisements")
		else: _expect(map._deposit_markers.is_empty(),"Cibles des gisements désactivées")
		if mask&2: _expect(seen.has("armies"),"Résultat Armées")
		if mask&4: _expect(seen.has("commerce"),"Résultat Commerce")
	map.set_filters(false,false,false)
	map.show_local()
	_expect(map.secondary_count()<=4,"Budget automatique local")
	var saved:=map.camera_state()
	var touch:=Vector2(149,385)
	var before:=map._world(touch)
	map._zoom_at(touch,1.10)
	_expect(before.distance_to(map._world(touch))<.001,"Le pincement conserve le point sous le doigt")
	map.restore_camera(saved)
	_expect(saved.is_equal_approx(map.camera_state()),"Retour exact du cadrage")
	map.restore_camera(Vector3(0,0,map._for_width(43)))
	_expect(map.zoom_band()=="local","Zone morte locale à 43 points")
	map.restore_camera(Vector3(0,0,map._for_width(41)))
	_expect(map.zoom_band()=="region","Retour à la région sous 42 points")
	map.restore_camera(Vector3(0,0,map._for_width(45)))
	_expect(map.zoom_band()=="region","Zone morte régionale à 45 points")
	map.restore_camera(Vector3(0,0,map._for_width(47)))
	_expect(map.zoom_band()=="local","Entrée locale au-dessus de 46 points")
	var date:={"year":2026,"month":12,"day":12,"hour":6,"minute":45}
	map.local_clock=func()->Dictionary: return date
	map._set_light()
	_expect(map._winter and float(map._mat.get_shader_parameter("mist"))>.98,"Brume matinale et neige en hiver")
	var river:Image=map.Topography.river_mask.get_image()
	var reach:=Vector2i(HexMap.river_column(-8),-8)
	_expect(HexMap.is_river(reach) and river.get_pixel(reach.x+map.Topography.RADIUS,reach.y+map.Topography.RADIUS).r>.99 and river.get_pixel(map.Topography.RADIUS,map.Topography.RADIUS).r<.01,
		"Le masque de brume suit la rivière réelle et laisse la capitale dégagée")
	date.hour=13
	map._set_light()
	_expect(float(map._mat.get_shader_parameter("mist"))<.001,"La brume se lève à midi")
	var recent:=Territory.new_map(1_800_000_000,true,HexMap.VALLEY_V2)
	map.sync(recent,"2","")
	map.show_region()
	_expect(map.screen_for_cell(recent.seats["2"].capital).distance_to(map._anchor())<.05 and map._profile==HexMap.VALLEY_V2,"Profil récent et nouvelle capitale alliée")
	_expect(map._essences==HexMap.essence_deposits(HexMap.VALLEY_V2) and map._deposit_cache.is_empty(),"Relecture des ressources du profil après reconnexion")
	map.sync(data,"2","")
	_expect(map._essences==HexMap.essence_deposits(HexMap.HISTORIC),"Retour à la géographie historique")
	map.free()
	root.size=original_size
	root.content_scale_size=original_scale


func _verify_render_power() -> void:
	var former := OS.low_processor_usage_mode
	var game = Game.instantiate()
	game.save_folder = _test_folder
	root.add_child(game)
	_press(game, "Territoires")
	await create_timer(0.85).timeout
	_expect(OS.low_processor_usage_mode, "Une carte immobile passe en mode basse consommation")
	var point: Vector2 = game.map.atlas.get_global_transform_with_canvas() * game.map.atlas.screen_for_cell("1:0")
	_atlas_finger(0, true, point)
	_expect(not OS.low_processor_usage_mode, "Le premier geste réveille le rendu dès l’appui")
	_atlas_finger(0, false, point)
	var was_rendering := RenderingServer.render_loop_enabled
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_expect(not RenderingServer.render_loop_enabled, "Le passage en arrière-plan suspend le rendu")
	game.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_expect(RenderingServer.render_loop_enabled == was_rendering and not OS.low_processor_usage_mode,
		"Le retour au premier plan restaure le rendu à pleine vitesse")
	game.free()
	_expect(OS.low_processor_usage_mode == former, "La fermeture de la partie restitue le mode précédent")


func _verify_closed_map_views() -> void:
	var game = Game.instantiate()
	game.save_folder = _test_folder
	root.add_child(game)
	_press(game, "Territoires")
	game.map.select_cell("1:0")
	var panel: WeakRef = weakref(game.shell.options)
	game.dismiss_details()
	await create_timer(0.25).timeout
	await process_frame
	_expect(panel.get_ref() == null, "La fermeture libère le contenu de la fiche de case")
	game.map.select_cell("0:0")
	var city_sheet: WeakRef = weakref(game.settlement._settlement_body)
	game.dismiss_details()
	await process_frame
	await process_frame
	_expect(city_sheet.get_ref() == null, "La fermeture libère le contenu de la fiche de cité")
	var map_stage: WeakRef = weakref(game.map.atlas)
	_press(game, "Cité")
	await process_frame
	await process_frame
	_expect(map_stage.get_ref() == null, "Quitter la carte libère sa scène et ses couches")
	game.free()


func _verify_territory_game(folder: String, screenshot_dir: String) -> void:
	if not screenshot_dir.is_empty():
		root.size = Vector2i(390, 844)
		await process_frame
	var seeded := CityFixture.established(int(Time.get_unix_time_from_system()) - 1200)
	seeded.resources["vivres"] = 68.0
	Territory.prepare(seeded, seeded.now)
	_expect(Territory.perform(seeded, ["claim", "1:0", "0:0"])["ok"], "L’influence peut partir avant la fermeture")
	_expect(Store.new(folder).save(seeded), "L’ordre territorial est sauvegardé")
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	_expect(Territory.tile(game.world, "1:0").get("city") == "0:0", "L’influence a fini de rattacher la case hors ligne")
	_expect(_find_label(game.chronicle.report_view, "Rattachement · Bois des Lanternes") != null,
		"Le bilan de reprise annonce le rattachement")
	_press(game.chronicle.report_view, "Fermer")
	_press(game, "Chronique")
	var recap := _find_label(game.shell.options, "Pendant votre absence")
	_expect(recap != null and recap.get_parent().get_parent().get_theme_stylebox("panel") is StyleBoxTexture
		and recap.get_theme_color("font_color") == preload("res://scripts/ui_fiche.gd").INK,
		"Après fermeture, la Chronique conserve le bilan en parchemin")
	_press(game.shell.options, "Voir le bilan d’absence")
	_expect(_find_label(game.chronicle.report_view, "Rattachement · Bois des Lanternes") != null,
		"La carte de la Chronique rouvre le même bilan")
	_press(game.chronicle.report_view, "Fermer")
	_press(game, "Territoires")
	await _select_hex(game, "1:0", screenshot_dir)
	_press(game, "Construire · Scierie")
	_expect(Territory.state(game.world)["work"].has("0:0"), "Le bouton lance un chantier territorial")
	game._advance_world(game.world.now + 70)
	game.render(true)
	_expect(Territory.tile(game.world, "1:0").get("building") == "scierie", "La scierie entre en service")
	_press(game, "Fermer")

	await _select_hex(game, "1:-1", screenshot_dir)
	_press(game, "Rattacher à Pandagart")
	game._advance_world(game.world.now + 65)
	game.render(true)
	_press(game, "Fortin")
	_press(game, "Construire · Fortin")
	game._advance_world(game.world.now + 70)
	game.render(true)
	_expect(Territory.is_protected(game.world, "1:0"), "Le fortin couvre la scierie depuis la carte")
	await _capture(screenshot_dir, "mobile-fortin")
	_press(game, "Fermer")

	await _select_hex(game, "1:1", screenshot_dir)
	_press(game, "Rattacher à Pandagart")
	game._advance_world(game.world.now + 65)
	game.render(true)
	_press(game, "Maison du prévôt")
	_press(game, "Construire · Maison du prévôt")
	game._advance_world(game.world.now + 65)
	game.render(true)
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
	_press(game.shell.options, "Formation et ateliers")
	_press(game.shell.options, "Cartographie runique")
	_press(game.shell.footer, "Financer la recherche")
	await _capture(screenshot_dir, "mobile-recherche-territoriale")
	game._advance_world(game.world.now + 210)
	game.render(true)
	_expect(Territory.state(game.world)["surveyed"], "Le bourg savant achève la recherche avant le délai normal")
	_press(game, "Territoires")
	await _capture(screenshot_dir, "mobile-territoires-developpes")
	if not screenshot_dir.is_empty():
		root.size = Vector2i(360, 780)
		await process_frame
		_map_gestures(game)
		_double_tap_at(Vector2(24, 200))
		await _select_hex(game, "1:1", screenshot_dir)
		_expect(game.shell.frame.get_combined_minimum_size().x <= game.get_viewport_rect().size.x,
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
	var map: HexAtlas = game.map.atlas
	var point := map.get_global_transform_with_canvas() * map.screen_for_cell("1:1")
	_atlas_finger(0, true, point)
	_atlas_finger(0, false, point)
	await process_frame
	var sheet := game.find_child("FicheBourg", true, false) as Control
	_expect(sheet != null and sheet.visible and _find_label(sheet, "Bourg du Gué") != null
		and not game.shell.sheet.visible, "Toucher le bourg ouvre sa fiche plein écran")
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
	var granary := sheet.find_child("VivresBourg", true, false) as Label
	_expect(granary != null and granary.text.begins_with("Vivres : ")
		and granary.text.contains("−7,8/h · vide dans") and _find_label(sheet, "12 habitants · 24 places · 0 postes occupés") != null,
		"La fiche indique la population, le solde des vivres et leur autonomie")
	_expect(_find_label(sheet, "Rapport de zone") != null and _find_label(sheet, "Gisements") != null
		and _find_label(sheet, "Bois des Lanternes") != null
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
		_expect(error != null and error.autowrap_mode != TextServer.AUTOWRAP_OFF and input.visible
			and Territory.city(game.world, "1:1")["name"] == "Bourg du Gué",
			"Un doublon conserve la saisie et affiche le refus complet")
		await _capture(screenshot_dir, "mobile-bourg-renommer")
		game.settlement.fit_keyboard(340)
		await process_frame
		await process_frame
		var submit := _find_button(sheet, "Valider")
		_expect(is_equal_approx(sheet.get_global_rect().end.y, 504.0)
			and sheet.get_global_rect().encloses(input.get_global_rect()) and submit != null
			and sheet.get_global_rect().encloses(submit.get_global_rect()),
			"Le formulaire tient au-dessus d’un clavier simulé de 340 px")
		game.settlement.fit_keyboard(0)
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
		_press(advice, "Voir sur la carte")
		await create_timer(.30).timeout
		_expect(not sheet.visible and game.shell.sheet.visible and game.map.selected_cell == "1:1"
			and map.screen_for_cell("1:1").is_equal_approx(map.size * Vector2(0.50, 0.42)),
			"Le conseil de suivi centre la carte et ouvre la case du bourg")
	else:
		_expect(false, "La fiche affiche les actions des conseils")

	game.map.select_cell("2:1")
	if _find_button(game.shell.options, "Les Prés d’Or") != null:
		_press(game.shell.options, "Les Prés d’Or")
	_expect(_find_button(game, "Rattacher à Les Prés d’Or") != null, "La liste de rattachement reprend le nouveau nom")
	_press(game, "Chronique")
	_expect(_find_label(game, "La ville s’appelle désormais Les Prés d’Or.") != null, "La chronique indique le renommage")
	_press(game, "Territoires")
	game.map.select_cell("0:0")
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


func _verify_bot_cities(folder: String, screenshot_dir: String) -> void:
	var canvas := root.content_scale_size
	var window := root.size
	root.size = Vector2i(390, 844)
	root.content_scale_size = Vector2i(390, 844)
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	var capital: String = HexMap.kingdom_tile("cendres")
	var atlas: Dictionary = game.territory_map()
	game._advance_world(Bots.next_tick(atlas))
	var land: String = atlas["bot_tiles"].find_key(capital)
	_expect(not land.is_empty(), "Cendrecime rattache une terre au premier jour")
	_press(game, "Territoires")
	await process_frame
	_expect(game.map.atlas.has_method("_bot_tint") and game.map.atlas._bot_tint(land) == game.map.atlas._bot_tint(capital)
		and game.map.atlas._bot_tint(capital) != game.map.atlas._bot_tint("-3:0")
		and game.map.atlas._bot_tint(capital) != game.map.atlas._bot_tint("-12:10"),
		"Capitale et terres de Cendrecime partagent une teinte distincte de l’Aube et des humains")
	game.map.atlas.restore_camera(Vector3(-62, -60, 0.50))
	await _capture(screenshot_dir, "mobile-cites-bots-carte")
	await _select_hex(game, capital, screenshot_dir)
	_expect(game.shell.sheet_title.text == "Cendrecime", "Le toucher ouvre la fiche de Cendrecime")
	_expect(_find_label(game.shell.sheet.surface, "Pacte des Cendres") != null
		and _find_label(game.shell.options, "Pierre") != null
		and _find_label(game.shell.options, "2 cases") != null,
		"La fiche affiche la faction, la spécialité et la taille actuelle")
	_expect(_find_label(game.shell.options, "Vend") != null and _find_label(game.shell.options, "Recherche") != null
		and _find_label(game.shell.options, "Menace pour Pandagart") != null,
		"La fiche distingue excédents, déficits et menace pour le joueur")
	var capitals := {"aube": "-3:0", "humains": "-12:10", "cendres": capital}
	for id in capitals:
		game.map.select_cell(capitals[id])
		var crest := game.shell.sheet.surface.find_child("Blason_" + id, true, false) as TextureRect
		_expect(crest != null and crest.texture == Ui.BOT_FACTIONS[id]["crest"]
			and _find_label(game.shell.options, Ui.BOT_FACTIONS[id]["motto"]) != null,
			"La cité affiche son blason et sa devise · " + id)
	await _expect_war_layout(game, "La fiche de Cendrecime")
	await _capture(screenshot_dir, "mobile-cites-bots-cendrecime")
	_press(game, "Commercer")
	_expect(game.view == "marché" and game.market.market_city == "cendres",
		"Commercer ouvre le marché sur Cendrecime")
	if game.view != "marché":
		game.navigate("marché")
	var destinations := game.find_child("DestinationMarche", true, false) as OptionButton
	_expect(destinations != null and destinations.item_count == 6, "Le marché propose les six cités")
	if destinations != null:
		for i in destinations.item_count:
			var city: String = destinations.get_item_metadata(i)
			var bot: Dictionary = atlas["kingdoms"][HexMap.kingdom_tile(city)]
			_expect(bot["name"] in destinations.get_item_text(i)
				and Ui.BOT_FACTIONS[bot["faction"]]["name"] in destinations.get_item_text(i)
				and game.world.resource_name(bot["specialty"]) in destinations.get_item_text(i)
				and destinations.get_item_icon(i) == Ui.BOT_FACTIONS[bot["faction"]]["emblem"],
				"Le marché affiche l’empreinte, la faction et la spécialité de " + bot["name"])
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
	game.render(false)
	destinations = game.find_child("DestinationMarche", true, false) as OptionButton
	_expect(destinations != null and destinations.item_count == 5 and destinations.selected >= 0
		and game.market.market_city != "cendres" and destinations.get_selected_metadata() == game.market.market_city
		and _find_button(game.shell.footer, "Vendre") != null,
		"Le marché sélectionne un comptoir ouvert après la conquête de Cendrecime")
	if destinations != null:
		for i in destinations.item_count:
			_expect(destinations.get_item_metadata(i) != "cendres", "Le comptoir conquis disparaît des destinations")
	_press(game, "Chronique")
	_expect(_find_label(game.shell.options, "Les cités s’étendent") != null, "Une expansion apparaît dans la chronique")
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
		for city: World in host._worlds.values():
			CityFixture.develop(city)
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
		var deadline := Time.get_ticks_msec() + 20000  # Large : la vérification tourne parfois sur une machine chargée.
		while not game._remote_play and Time.get_ticks_msec() < deadline:
			await process_frame
		_expect(game._remote_play, "Lunargent rejoint le serveur du jeu")
		if game._remote_play:
			_press(game, "Territoires")
			game.map.select_cell(capital)
			_expect(_find_label(game.shell.options, "Menace pour Lunargent") != null
				and _find_label(game.shell.options, "Hostile") != null,
				"La menace ignore le fortin allié et le fortin endommagé")
			atlas["tiles"]["2:1"].erase("damaged")
			game._valley.refresh()
			deadline = Time.get_ticks_msec() + 20000  # Large : la vérification tourne parfois sur une machine chargée.
			while _find_label(game.shell.options, "Méfiante") == null and Time.get_ticks_msec() < deadline:
				await process_frame
			_expect(_find_label(game.shell.options, "Méfiante") != null, "Un fortin intact diminue la menace du siège")
			var found := false
			for cell: String in atlas["kingdoms"]:
				var bot: Dictionary = atlas["kingdoms"][cell]
				var grievances: Dictionary = bot["grievances"]
				if grievances.is_empty():
					continue
				var site: String = grievances.keys()[0]
				var essence: String = game.world.resource_name(HexMap.deposit(site)["resource"])
				var rival: String = atlas["kingdoms"][grievances[site]["against"]]["name"]
				game.map.select_cell(cell)
				found = _find_label(game.shell.options, "Convoite « %s » à %s · terres de %s." % [essence, HexMap.title(site), rival]) != null
				break
			_expect(found, "La fiche indique le gisement convoité et la cité qui le détient")
			_press(game, "Chronique")
			_expect(game.world.chronicle == host._worlds[2].chronicle, "La chronique du siège provient de la vallée")
		game._valley.leave()
	host.free()
	DirAccess.remove_absolute(path.path_join("carte-vallee.json"))
	DirAccess.remove_absolute(path)


func _verify_map(screenshot_dir: String) -> void:
	var game = Game.instantiate()
	game.save_folder = _test_folder
	root.add_child(game)
	await process_frame
	_press(game, "Territoires")
	var castle_ground: Vector2 = game.map.atlas.screen_for_cell("0:0")
	var forest_ground: Vector2 = game.map.atlas.screen_for_cell("1:0")
	_expect(is_equal_approx(forest_ground.y,castle_ground.y), "Les cases d’une même rangée partagent le référentiel des frontières et du toucher")
	await _capture(screenshot_dir, "mobile-monde")
	if not screenshot_dir.is_empty():
		var roof: Vector2 = game.map.atlas.get_global_transform_with_canvas() * (castle_ground + Vector2(16, -35))
		_send_mouse_button(roof, true)
		_send_mouse_button(roof, false)
		_expect(game.map.selected_cell == "0:0", "Toucher le toit ouvre la capitale")
		_press(game, "Fermer")
	await process_frame
	var free:Rect2=game.shell.stage_space.get_global_rect()
	var map_point:=free.position+free.size*Vector2(.08,.59)
	_double_tap_at(map_point)
	_expect(game.map.atlas.is_camera_offset(), "La vue d’ensemble dézoome jusqu’à la carte entière")
	_expect(_find_button(game, "Recentrer") == null, "L’Atlas n’affiche aucun bouton Recentrer")
	await _capture(screenshot_dir, "mobile-atlas")
	_double_tap_at(map_point)
	_expect(not game.map.atlas.is_camera_offset(), "Le double-toucher recentre l’Atlas")
	await _select_hex(game, "1:0", screenshot_dir)
	_expect(game.map.selected_cell == "1:0", "Toucher une case hexagonale ouvre son panneau")
	_expect(_find_button(game, "Rattacher à Pandagart") != null, "Un terrain voisin peut être rattaché à la capitale")
	_press(game, "Fermer")
	game.map.atlas.focus_cell(HexMap.kingdom_tile("cendres",HexMap.profile_of(game.territory_map())))
	await process_frame
	_press(game, "Cendrecime")
	_expect(game.bot_city.selected_faction == "cendres", "Le joueur peut sélectionner une cité rivale")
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
	game.free()
