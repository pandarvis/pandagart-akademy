extends "res://tests/support/ui_test.gd"

const Game = preload("res://main.tscn")
const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Territory = preload("res://scripts/territory.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const Text = preload("res://scripts/tutorial/texts.gd")
const Format = preload("res://scripts/ui_format.gd")

const EXPECTED_RULES := {
	"expedition": ["1 crédit de butin réservé au départ", "8 crédits par capitale", "1 crédit toutes les 3 h",
		"Sans crédit, la victoire compte quand même, sans butin."],
	"battle": ["Les victoires contre un repaire et les victoires communes sur l’Atlas comptent pour le Conseil.",
		"objectifs du jour et les quêtes"],
	"campaigns": ["un renfort préventif pendant la marche ennemie", "même si le site est sans garnison",
		"Le jeu vous avertit si le renfort arrivera après l’assaut.",
		"Reprendre une case à un bot ne coûte aucun crédit de butin."],
	"population": ["Les blessés de retour entrent en capitale ou au bourg selon les places libres.",
		"Les autres attendent en convalescence.", "Chaque heure", "1 unité de vivres par blessé admis"],
}


func _run() -> void:
	root.content_scale_size = Vector2i(390, 844)
	root.size = Vector2i(390, 844)
	await process_frame
	var captures := _screenshot_dir()
	await _verify_title(captures)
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
	_expect(guide.state["phase"] == "welcome" and guide.error.text == "Choisissez un nom de 2 à 24 caractères.",
		"Le nom invalide peut être corrigé")
	guide.input.text = "Brumeclaire"
	_press(guide.card, Text.FOUND)
	_expect(game.capital_name() == "Brumeclaire" and guide.step_id() == "upgrade", "Le nom fonde la cité et démarre le parcours")
	guide.guide_to_action()
	await process_frame
	_expect(game.find_child("CibleDuGuide", true, false) != null, "L’action à toucher porte un contour")
	var paper := game.shell.sheet.surface.get_theme_stylebox("panel") as StyleBoxTexture
	_expect(paper != null and paper.texture.resource_path.ends_with("/cadre-parchemin.svg")
		and paper.get_texture_margin(SIDE_LEFT) == 24, "La fiche coulissante possède un cadre neuf tranches")
	await _capture(captures, "direction-fiche-parchemin")
	await _capture(captures, "tutoriel-etape")
	_press(game.shell.options, "Améliorer")
	_expect(guide.step_id() == "assign", "Le chantier valide la première étape")
	game.free()
	await process_frame
	game = _load_city("fondation")
	guide = game.tutorial
	_expect(guide.step_id() == "assign" and game.capital_name() == "Brumeclaire", "Le carnet et le nom survivent à la fermeture")
	var work: Dictionary = game.world.jobs["construction"]
	game._advance_world(int(work["end"]))
	game.render(true)
	guide.guide_to_action()
	await _settle_layout()
	var slots: int = game.world.worker_slots("futaie")
	_expect(game.world.worker_assignments()["futaie"] == slots, "Le chantier remplit les nouveaux postes sans intervention")
	var plus := game.shell.options.find_child("Ajouter_futaie", true, false) as Button
	var minus := game.shell.options.find_child("Retirer_futaie", true, false) as Button
	_expect(plus != null and plus.disabled and minus != null and minus.has_node("CibleDuGuide"),
		"Iris désigne le retrait dans la futaie pleine")
	await _capture(captures, "tutoriel-etape-2")
	_press_worker(game, "Retirer_futaie")
	plus = game.shell.options.find_child("Ajouter_futaie", true, false) as Button
	_expect(guide.step_id() == "assign" and plus != null and plus.has_node("CibleDuGuide") and not plus.disabled,
		"Après le retrait, Iris désigne la réaffectation à la futaie")
	_press_worker(game, "Ajouter_futaie")
	_expect(guide.step_id() == "claim" and game.world.worker_assignments()["futaie"] == slots, "Remettre l’habitant valide le poste")
	guide.guide_to_action()
	_press(game.shell.options, "Rattacher à Brumeclaire")
	_expect(guide.step_id() == "deposit", "La case est en cours de rattachement")
	var cell: String = game.map.selected_cell
	_press(guide.card, "Suivre le rattachement")
	_expect(cell == "1:0" and game.map.selected_cell == cell, "Le suivi reste sur le Bois des Lanternes en cours de rattachement")
	var data := Territory.seat_view(game.territory_map(), game.territory_seat())
	var claim: Dictionary = data["claims"][data["capital"]]
	var seconds := ceili(float(claim["remaining"]) / Territory.pressure(game.world, data["capital"], cell, 0, data))
	_expect(_find_label(game.shell.options, "Le Bois des Lanternes rejoint votre cité. Encore %s." %
		Format.duration(seconds)) != null, "La fiche indique le délai réel de rattachement")
	await _capture(captures, "tutoriel-etape-4-rattachement")
	game.map.focus_cell_details("0:0")
	_press_worker(game, "Ajouter_0_0")
	_expect(guide.step_id() == "deposit", "Un autre gisement ne valide pas la leçon")
	_press_worker(game, "Retirer_0_0")
	game._advance_world(game.world.now + seconds)
	game.render(true)
	_press(guide.card, "Voir le gisement")
	_expect(game.map.selected_cell == cell, "Iris montre le gisement de la case rattachée")
	await _capture(captures, "tutoriel-etape-4-gisement")
	_verify_displaced_deposit(game, cell)
	_press_worker(game, "Ajouter_" + cell.replace(":", "_"))
	_expect(guide.step_id() == "research", "Un travailleur rejoint le gisement")
	guide.guide_to_action()
	_press(game.shell.options.find_child("Recherche_sylviculture", true, false), "Rechercher")
	_expect(guide.step_id() == "recruit", "La recherche a commencé")
	guide.guide_to_action()
	_press(game.shell.options, "Recruter un garde")
	_expect(guide.step_id() == "battle", "L’unité est en formation")
	_press(guide.card, "Voir Maëlys")
	await _capture(captures, "tutoriel-etape-7-maelys")
	_press(game.heroes._hero_gallery, "Former Maëlys")
	_expect(guide.step_id() == "battle", "Former le chef ne valide pas le départ")
	var hero := Strategy.hero_status(game.world, "flamme")
	_expect(_find_label(guide.card, "Maëlys se prépare. Encore %s. Vous pouvez fermer le jeu et revenir." %
		Format.duration(int(hero["due_at"]) - game.world.now)) != null, "Iris affiche le délai réel de Maëlys")
	_expect(_find_button(guide.card, "Aller aux Lanternes") == null, "Le départ attend la fin de la formation")
	await _capture(captures, "tutoriel-etape-7-formation")
	var guard := Strategy.unit_status(game.world, "garde")
	game._advance_world(maxi(hero["due_at"], guard["due_at"]))
	game.render(true)
	_press(guide.card, "Aller aux Lanternes")
	await _settle_layout()
	var engage := _find_button(game.shell.options, "Engager le combat")
	_expect(engage != null and game.shell.scroll.get_global_rect().encloses(engage.get_global_rect()),
		"Le défilement montre le bouton Engager le combat en entier")
	await _capture(captures, "tutoriel-etape-7-lanternes")
	_press(game.shell.options, "Engager le combat")
	_expect(guide.state["phase"] == "valley_later", "La fin solo laisse la caravane pour une future connexion")
	game.navigate("cité")
	_press(guide.card, "Voir le bilan du combat")
	_expect(_find_button(guide.card, "Voir le bilan du combat") != null, "Le lien reste présent pendant le combat")
	_check_page(game, "battle")
	game._advance_world(game.world.now + Strategy.BATTLE_LIMIT_SECONDS)
	_expect(Strategy.battle(game.world).has("report"), "Le résultat du combat est disponible")
	game.render(true)
	_press(guide.card, "Voir le bilan du combat")
	_expect(_find_button(guide.card, "Voir le bilan du combat") == null, "La consultation du bilan retire son lien")
	_verify_valley(game)
	game.free()
	await process_frame
	await _verify_legacy(captures)
	_finish("titre, accueil, actions, reprise, vallée, aides et Grimoire", ["titre", "fondation", "ancienne"])


func _verify_title(captures: String) -> void:
	var previous_canvas := root.content_scale_size
	root.content_scale_size = Vector2i(430, 932)
	var launch := load(ProjectSettings.get_setting("application/run/main_scene")) as PackedScene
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
		and art.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "Le titre cadre l’illustration originale")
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
			and current_scene.get("tutorial").state.get("phase") == "welcome", "Entrer ouvre l’accueil d’Iris")
		current_scene.free()
	else:
		title.free()


func _load_city(folder: String) -> Control:
	var game = Game.instantiate()
	game.save_folder = _test_folder.path_join(folder)
	root.add_child(game)
	game.set_process(false)
	game.offset_top = 47
	game.offset_bottom = -34
	return game


func _settle_layout() -> void:
	for i in range(5):
		await process_frame


func _verify_displaced_deposit(game: Control, cell: String) -> void:
	var tiles: Dictionary = game.territory_map()["tiles"]
	var plot: Dictionary = tiles[cell]
	tiles.erase(cell)
	game.render(true)
	var guide = game.tutorial
	_press(guide.card, "Voir le gisement")
	_expect(game.map.selected_cell == "0:0" and _find_label(guide.card,
		"Iris vous montre un autre gisement, à « Brumeclaire ». Ce terrain fournit de la pierre. C’est son gisement. Touchez + pour y faire travailler un habitant et récolter de la pierre.") != null,
		"Iris nomme le lieu et la ressource de remplacement quand le terrain est perdu")
	tiles[cell] = plot
	game.render(true)
	_press(guide.card, "Voir le gisement")


func _check_page(game: Control, topic: String) -> void:
	var button: Button = game.tutorial.help_button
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
	var destination: String = game.caravan.city_name(valley.orders.back()[1][0])
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report,
		{"ok": true, "request_id": id, "message": "En route", "due_at": seat_world.now + 90})
	_expect(game.tutorial.state["phase"] == "done", "La bonne réponse de caravane termine le parcours")
	_expect(_find_label(game.tutorial.card, "La caravane est en route vers %s. Livraison dans 1 min 30 s. Suivez-la dans Votre vallée." %
		destination) != null, "Iris indique la destination et le délai confirmé par la vallée")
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
			for id in World.STARTING_RESOURCES:
				_expect(_find_label(book, game.world.resource_name(id)) != null, "Ressource ordinaire · " + id)
		_press(book, Text.BACK)
	_press(book, Text.SETTINGS)
	await _check_book_footer(game, book)
	_press(book, Text.RESTART)
	_expect(game.tutorial.step_id() == "upgrade" and game.tutorial.book == null, "Le réglage relance la visite guidée")
	game.navigate("marché")
	_expect(_find_button(game.tutorial.card, "Voir la futaie") != null, "La première visite laisse la consigne accessible")
	_press(game.tutorial.card, "Lire l’aide")
	_press(game.tutorial.book, Text.CLOSE)
	game.navigate("cité")
	game.navigate("marché")
	_expect(_find_button(game.tutorial.card, "Lire l’aide") == null, "Une page lue ne recommence pas")
	game.tutorial.help_button.pressed.emit()
	_press(game.tutorial.book, Text.SETTINGS)
	_press(game.tutorial.book, "Jouer sans le guide")
	game.free()
	await process_frame
	game = _load_city("ancienne")
	await _settle_layout()
	_expect(game.tutorial.state.get("skipped") == true and not game.tutorial.card.visible
		and game.tutorial.help_button.visible, "Passer termine durablement le guide et conserve l’aide")
	game.free()


func _check_book_footer(game: Control, book: Control) -> void:
	await _settle_layout()
	var close := _find_button(book, Text.CLOSE)
	var font := close.get_theme_font("font")
	var width := font.get_string_size(Text.CLOSE, HORIZONTAL_ALIGNMENT_LEFT, -1, close.get_theme_font_size("font_size")).x
	var inner_width := close.size.x - close.get_theme_stylebox("normal").get_minimum_size().x
	_expect(game.get_global_rect().encloses(close.get_global_rect()) and inner_width >= width,
		"« Revenir au jeu » tient sur une ligne dans la zone sûre · " + book.title.text)
