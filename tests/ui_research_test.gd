extends "res://tests/support/ui_test.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const Game = preload("res://main.tscn")
const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const Relics = preload("res://scripts/relic_catalog.gd")
const Format = preload("res://scripts/ui_format.gd")


func _run() -> void:
	var screenshot_dir := _screenshot_dir()
	await _verify_academy_equipment(_test_folder.path_join("forge"), screenshot_dir)
	_finish("ui_research", ["forge"])


func _verify_academy_equipment(folder: String, screenshot_dir: String) -> void:
	var city := CityFixture.established(int(Time.get_unix_time_from_system()) - 90)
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
	_expect(_find_label(game, "Niveau maximum") != null and _find_button(game, "Améliorer le Jardin des simples") == null,
		"Une parcelle au niveau 5 n’offre plus de chantier")
	_press_site(game, "academie")
	_expect(_find_label(game, "Niveau maximum") != null and _find_button(game, "Améliorer l’Académie") == null,
		"L’académie au niveau 5 affiche Niveau maximum")
	await _capture(screenshot_dir, "mobile-niveau-maximum")
	_press(game.shell.options, "Formation et ateliers")
	_press(game.shell.options, "Recherches")
	_press(game, "Économie")
	var studies: VBoxContainer = game.shell.options
	_expect(_find_button(studies, "Sylviculture des futaies · Acquise") != null
		and _find_button(studies, "Greffes lunaires · Disponible") != null
		and _find_button(studies, "Ententes des gisements · Verrouillée") != null,
		"L’arbre indique les trois états de recherche")
	_expect(_find_button(game.shell.footer, "Rechercher") == null, "Une étude acquise ne propose plus d’ordre")
	await _capture(screenshot_dir, "mobile-recherches-economie")
	_press(game, "Militaire")
	_expect(game.find_child("Recherche_serment_des_compagnies", true, false) != null,
		"L’onglet Militaire affiche la dernière étude du catalogue")
	_select_row(game, "Recherche_remparts_de_vitrail")
	_press(game.shell.options, "↳ Taille de carrière · Économie")
	_expect(_find_label(game.shell.options, "Taille de carrière") != null
		and _find_button(game.shell.options, "Rechercher") == null, "Un prérequis croisé ouvre son détail et son pied")
	_press(game, "Militaire")
	_select_row(game, "Recherche_manoeuvres_de_place")
	_press(game.shell.footer, "Rechercher")
	_expect(game.world.research_in_progress().get("id") == "manoeuvres_de_place"
		and game.find_child("ProgressionRecherche", true, false) is ProgressBar,
		"L’écran lance une recherche et montre sa progression")
	await _verify_academy_width(game, game.shell.options, game.shell.scroll)
	await _capture(screenshot_dir, "mobile-recherches")
	_press(game, "Retour")
	_press(game.shell.options, "Forge")
	var seal_cost: Dictionary = Relics.ARTIFACTS["sceau_des_lanternes"]["cost"]
	game.world.resources["ambre_de_lisiere"] = 12.25
	game.shell.refresh_live()
	_expect(_find_label(game.shell.options, "12,25 / 15") != null
		and _find_label(game.shell.options, "Manque 2,75") != null
		and _find_button(game.shell.footer, "Forger") != null and _find_button(game.shell.footer, "Forger").disabled, "Une pénurie fractionnaire est visible et bloque la recette")
	game.world.resources["ambre_de_lisiere"] = 23.0
	game.shell.refresh_live()
	for id in ["ambre_de_lisiere", "givre_de_scories"]:
		var quote := Format.cost_stock(id, game.world.resources[id], seal_cost[id]).get_slice(" : ", 1)
		_expect(_find_label(game.shell.options, quote) != null, "La forge affiche le stock et le coût · " + id)
	_select_row(game, "Forge_etendard_des_compagnies")
	_press(game.shell.options, "Recherche requise · Serment des compagnies")
	_expect(_find_label(game.shell.options, "Serment des compagnies") != null, "Le prérequis de forge ouvre l’étude")
	_press(game, "Retour")
	_expect(_find_button(game.shell.options, "Recherche requise · Serment des compagnies") != null,
		"Retour restaure la recette")
	for id: String in ["clef_du_preau", "plaque_du_dernier_four", "fiole_jumelle", "cachet_des_rations", "lacet_des_depeches"]:
		var row := game.find_child("Forge_" + id, true, false) as Button
		_expect(row != null and row.text == Relics.ARTIFACTS[id]["name"], "La forge affiche la signature · " + id)
	_select_row(game, "Forge_sceau_des_lanternes")
	await _capture(screenshot_dir, "mobile-forge")
	_press(game.shell.footer, "Forger")
	_expect(_find_label(game.shell.options, "Forgé") != null and _find_button(game.shell.footer, "Forger") == null,
		"La recette forgée n’offre plus l’ordre")
	_press(game, "Armes")
	_select_row(game, "Forge_prisme_ambre")
	_press(game.shell.footer, "Forger")
	_expect(game.world.snapshot().get("forged_items", []) == ["sceau_des_lanternes", "prisme_ambre"],
		"La forge alimente l’inventaire")
	await _verify_academy_width(game, game.shell.options, game.shell.scroll)
	_press(game, "Retour")
	_press(game.shell.options, "Armurerie")
	for id: String in ["veille_vitrail", "portier_du_four", "guide_du_relais"]:
		_expect(game.find_child("Arme_" + id, true, false) != null, "Élite présente à l’armurerie · " + id)
	_select_row(game, "Arme_arcaniste")
	_press(game.shell.footer, "Équiper Prisme d’ambre")
	_expect(Strategy.combat_context(game.world, "")["weapons"].size() == 1, "L’armurerie équipe un type d’unité")
	await _verify_academy_width(game, game.shell.options, game.shell.scroll)
	await _capture(screenshot_dir, "mobile-armurerie")
	_press(game, "Retour")
	_press(game, "Retour")
	_press(game, "Héros")
	_press(game, "Ouvrir la galerie des héros")
	var gallery := game.find_child("GalerieHeros", true, false) as Control
	if gallery != null:
		var hero := gallery.find_child("Heros_runes", true, false) as Button
		if hero != null:
			hero.pressed.emit()
		_expect(_find_label(gallery, "Équipement") != null, "La fiche propose les artefacts forgés")
		_select_row(gallery, "Artefact_sceau_des_lanternes")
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
	game.heroes.close_hero_gallery()
	_press(game, "Territoires")
	game.map.select_cell("1:0")
	_expect(_find_label(game, "Niveau maximum") != null and _find_button(game, "Améliorer") == null,
		"Un bâtiment territorial au niveau 5 affiche Niveau maximum")
	game.free()
	root.size = previous_size
	root.content_scale_size = previous_canvas


func _select_row(parent: Node, id: String) -> void:
	var choice := parent.find_child(id, true, false) as Button
	_expect(choice != null and choice.is_visible_in_tree() and not choice.disabled, "Sélection disponible · " + id)
	if choice != null:
		choice.pressed.emit()


func _verify_academy_width(frame: Control, content: Control, scroll: ScrollContainer) -> void:
	await process_frame
	await process_frame
	_expect(frame.size.x <= 390.0 and content.size.x <= scroll.size.x + 0.1
		and scroll.get_global_rect().end.y <= 844.1, "L’écran tient en portrait 390×844")
