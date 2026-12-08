extends "res://tests/support/ui_test.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const Game = preload("res://main.tscn")
const World = preload("res://scripts/world.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const HexAtlas = preload("res://scripts/hex_atlas.gd")
const HexMap = preload("res://scripts/territory_map.gd")
const WarMap = preload("res://scripts/war_map.gd")
const Session = preload("res://scripts/valley_session.gd")
const AppVersion = preload("res://scripts/app_version.gd")
const Store = preload("res://scripts/world_store.gd")
const Link = preload("res://scripts/valley_link.gd")
const ValleyScreen = preload("res://scripts/screens/valley_screen.gd")
const Commerce = preload("res://scripts/commerce.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")


func _run() -> void:
	# Ces scénarios sont écrits sur la géographie historique ; la vallée v2 a ses propres tests.
	HexMap.new_games = HexMap.HISTORIC
	var screenshot_dir := _screenshot_dir()
	await _verify_waiting_screen(_test_folder.path_join("reconnexion"), screenshot_dir)
	await _verify_valley_territory_game(_test_folder.path_join("vallee"), screenshot_dir)
	await _verify_valley_caravans(_test_folder.path_join("vallee"), screenshot_dir)
	for portrait: Vector2i in [Vector2i(430, 932), Vector2i(390, 844)]:
		await _verify_valley_trade(_test_folder.path_join("commerce-%d" % portrait.x), portrait)
	_finish("ui_valley", ["vallee", "reconnexion", "commerce-430-1", "commerce-430-2", "commerce-390-1", "commerce-390-2"])


## Un seul monde : un iPhone relié ouvre directement sa cité, derrière l’écran d’attente tant que le
## serveur ne répond pas ; aucun choix (solo, correction, autre vallée) n’est offert. Sans liaison,
## l’écran le dit et n’essaie rien.
func _verify_waiting_screen(folder: String, screenshot_dir: String) -> void:
	var window := root.size
	var canvas := root.content_scale_size
	root.size = Vector2i(430, 932)
	root.content_scale_size = root.size
	DirAccess.make_dir_recursive_absolute(folder)
	# Une ancienne partie solo de l’appareil n’est plus chargée (ni effacée).
	var solo := CityFixture.established(int(Time.get_unix_time_from_system()))
	_expect(Store.new(folder).save(solo), "Ancienne partie solo présente sur l’appareil")
	var solo_save := FileAccess.get_file_as_string(folder.path_join("a.json")) + FileAccess.get_file_as_string(folder.path_join("b.json"))
	var profile := ConfigFile.new()
	profile.set_value("vallee", "device", "0123456789abcdef0123456789abcdef")
	profile.set_value("vallee", "seat", 2)
	profile.set_value("vallee", "city_name", "Guira")
	_expect(profile.save(folder.path_join(Session.CONNECTION_FILE)) == OK, "Profil d’une visite précédente")
	var game = Game.instantiate()
	game.save_folder = folder
	game.launch_mode = {"kind": "vallee", "link": {"address": "127.0.0.1", "port": 1, "seat": 2, "code": "ville-deux"}}
	root.add_child(game)
	game._valley.set_process(false)
	_expect(game.valley_only and game._valley.state == "connecting" and game._valley.requested_seat() == 2
		and game._valley._profile["device"] == "0123456789abcdef0123456789abcdef",
		"Le lancement relié rejoint directement la Cité 2 avec l’identifiant de l’appareil")
	var waiting := game.find_child("AttenteVallee", true, false) as Control
	_expect(waiting != null and waiting.is_ancestor_of(game.city.stage)
		and game.city.stage.camera_director.is_valid() and game.city.stage.academy_level() == 5,
		"L’attente affiche le rendu de la cité de démonstration")
	_expect(waiting != null and _find_label(waiting, "Connexion à la vallée…") != null
		and _find_label(waiting, "Guira vous attend sur le serveur de la maison.") != null,
		"L’écran d’attente couvre la partie dès le lancement et nomme la cité")
	_expect(game.store._folder == folder.path_join(Link.DEVICE_FOLDER) and game.world.snapshot() != solo.snapshot(),
		"L’ancienne partie solo n’est pas chargée derrière l’écran d’attente")
	for caption in ["Jouer en solo", "Corriger la connexion", "Revenir en solo", "Rejoindre la vallée", "Changer de vallée / se déconnecter"]:
		_expect(_find_button(game, caption) == null, "Aucun choix de mode au lancement · " + caption)
	game._valley._schedule_retry()
	_expect(_find_label(waiting, "La vallée est hors de portée") != null
		and _find_label(waiting, "Guira vous attend sur le serveur de la maison. " + ValleyScreen.WAIT_HELP) != null
		and _find_label(waiting, "Nouvel essai dans 1 s…") != null
		and _find_label(waiting, ValleyScreen.TIMEOUT_HELP) != null,
		"Serveur injoignable : « La vallée est hors de portée », prochain essai et vérifications")
	await _capture(screenshot_dir, "attente-vallee")
	_press(game, "Réessayer maintenant")
	_expect(game._valley.state == "connecting", "Réessayer maintenant relance la connexion de la liaison")
	game._valley.fail("Cette vallée utilise une autre version de Pandagart.")
	_expect(_find_label(waiting, ("Le Mac mini utilise une version inconnue, cet iPhone %s. Mettez-les à jour ensemble.\n"
		+ ValleyScreen.REFUSED_HELP) % AppVersion.label()) != null, "Le refus d’un ancien Mac reste sur l’écran d’attente")
	# Un refus est réessayé seul, toutes les 30 s.
	game.watch_reach(game._refused_at + game.REFUSED_RETRY_MSEC)
	_expect(game._valley.state == "connecting", "Après un refus, l’écran d’attente retente seul")
	game.free()
	var kept := FileAccess.get_file_as_string(folder.path_join("a.json")) + FileAccess.get_file_as_string(folder.path_join("b.json"))
	_expect(kept == solo_save, "L’ancienne partie solo reste intacte sur l’appareil")
	DirAccess.remove_absolute(folder.path_join(Session.CONNECTION_FILE))

	game = Game.instantiate()
	game.save_folder = folder
	game.launch_mode = {"kind": "sans_liaison", "link": {}}
	root.add_child(game)
	waiting = game.find_child("AttenteVallee", true, false) as Control
	_expect(waiting != null and _find_label(waiting, Link.UNLINKED_TITLE) != null
		and _find_button(waiting, "Réessayer maintenant") == null and game._valley.state == "idle",
		"Sans liaison : « Cet iPhone n’est relié à aucune cité », sans essai ni choix")
	game.free()
	root.size = window
	root.content_scale_size = canvas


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
	var seat_world := CityFixture.established(game.world.now)
	Strategy.ensure(seat_world)
	seat_world.levels["academie"] = 2
	seat_world.resources["vivres"] = 68_000.0
	var atlas := Territory.new_map(seat_world.now, true)
	var cities: Dictionary = atlas["cities"]
	var tiles: Dictionary = atlas["tiles"]
	cities["-1:1"] = cities["0:0"].duplicate()
	cities["-1:1"]["name"] = "Bourg de la Source"
	cities["-1:1"]["population"] = 24_000
	tiles["-1:1"] = {"city": "-1:1", "building": "prevot", "level": 1}
	cities["1:1"] = cities["2:2"].duplicate()
	cities["1:1"]["name"] = "Bourg du Gué"
	cities["1:1"]["food"] = 12_000.0
	cities["2:2"]["food"] = seat_world.resources["vivres"]
	tiles["1:1"] = {"city": "1:1", "building": "prevot", "level": 1}
	tiles["2:1"] = {"city": "2:2", "building": "", "level": 0}
	tiles["3:1"] = {"city": "2:2", "building": "guet", "level": 1, "damaged": true}
	valley.state = "connecting"
	var neighbor := {"seat": 1, "online": true, "level": 1}
	var report := {"finished": [], "rivals": []}
	seat_world.population = 11_000
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, {})
	_press(game, "Chronique")
	_expect(game.capital_name() == "Lunargent" and _find_label(game, "Fondation de Lunargent") == null
		and game.find_child("QuetesDuServeur", true, false) != null,
		"La Chronique du siège 2 montre ses quêtes, sans journal des événements")
	_press(game, "Cité")
	_press(game, "Population")
	_expect(_find_label(game, "11 000 / 20 000") != null and _find_label(game, "Logements") != null,
		"La fiche Population affiche la cité du joueur connecté")
	_press_worker(game, "Retirer_serre")
	_expect(valley.orders == [["release_worker", ["serre"]]] and game.world.worker_assignments()["serre"] == 2_000,
		"Le retrait passe par la vallée et attend la réponse du serveur")
	var release_result := Actions.perform(seat_world, "release_worker", ["serre"])
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, release_result)
	_expect(release_result.get("ok", false) and _find_label(game, "+6 500 repas/h") != null,
		"La réponse du serveur actualise la production et le solde de la cité")
	_press_worker(game, "Ajouter_serre")
	_expect(valley.orders == [["release_worker", ["serre"]], ["assign_worker", ["serre"]]]
		and game.world.worker_assignments()["serre"] == 1_500,
		"L’affectation utilise le même chemin serveur")
	var assign_result := Actions.perform(seat_world, "assign_worker", ["serre"])
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, assign_result)
	# Tous les postes sont occupés : le bouton est grisé avec son motif. On envoie quand même l'ordre,
	# comme le ferait une fiche restée à l'ancien état, pour vérifier que le refus du serveur s'affiche.
	var full_button := game.find_child("Ajouter_serre", true, false) as Button
	_expect(full_button != null and full_button.disabled, "Le bouton Ajouter est grisé quand tous les postes sont occupés")
	if full_button != null:
		full_button.pressed.emit()
	var refusal_result := Actions.perform(seat_world, "assign_worker", ["serre"])
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, refusal_result)
	_expect(not refusal_result.get("ok", true)
		and _find_label(game, "Tous les postes sont occupés ici. Choisissez un autre lieu de travail.") != null,
		"Le refus d’un ordre d’affectation en vallée apparaît dans la fiche")
	game.city.visit_site("porte")
	var sale := ["aube", "bois", "sell", 0]
	game.submit_order(["trade"] + sale)
	var trade_refusal := Actions.perform(seat_world, "trade", sale)
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, trade_refusal)
	var reason: String = trade_refusal.get("message", "")
	_expect(not trade_refusal["ok"] and not reason.is_empty() and _find_label(game, reason) != null,
		"La fiche du Marché affiche le motif transmis par le serveur pour une vente à zéro unité")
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
	_expect(gold == HexAtlas.SEAT_TINTS["1"] and jade == HexAtlas.SEAT_TINTS["2"]
		and _nearer_pigment(atlas_view._owner_color("-1:1"), gold, jade)
		and _nearer_pigment(atlas_view._owner_color("1:1"), jade, gold),
		"Les capitales et les bourgs héritent de la couleur fixe de leur siège")
	var mine := _find_label(game, "Mes terres")
	var ally := _find_label(game, "La cité de " + String(atlas["cities"][atlas["seats"]["1"]["capital"]]["name"]))

	_expect(mine != null and game.map._own_mark.color == jade and ally != null
		and game.map._other_mark.color == gold,
		"La légende présente les deux sièges du point de vue du siège 2")
	var features: Dictionary = atlas_view._city_info
	for id in HexMap.KINGDOMS:
		_expect(features.has(id), "Cité bot sur la carte commune · " + HexMap.KINGDOMS[id][1])
	_expect(features.get("2:2", {}).get("kind") == "capital" and features.get("1:1", {}).get("kind") == "bourg", "La deuxième capitale et son bourg sont visibles")
	await _capture(screenshot_dir, "mobile-vallee-a-deux")
	if not screenshot_dir.is_empty():
		_map_gestures(game)
		_double_tap_at(Vector2(24, 200))

	game.map.select_cell("-1:1")
	var bourg_sheet := game.find_child("FicheBourg", true, false) as Control
	_expect(bourg_sheet != null and bourg_sheet.visible and _find_label(game, "Bourg de la Source") != null
		and _find_label(game, "24 000 habitants") != null and _find_button(game, "Renommer") == null
		and _find_label(game, "Conseils") == null and _find_label(game, "Rapport de zone") == null,
		"La fiche d’un bourg allié permet de le consulter sans y donner d’ordre")
	game.map.select_cell("0:0")
	_expect(_find_button(game, "Entrer dans la cité") == null and _find_button(game, "Financer la recherche") == null,
		"La capitale alliée est en lecture seule")

	game.map.select_cell("2:1")
	var free_before: int = game.world.free_workers()
	_press_worker(game, "Ajouter_2_1")
	_expect(valley.orders == [["territoire", ["workers", "2:1", "500"]]] and game.world.free_workers() == free_before,
		"L’ordre gisement passe par la vallée et attend sa réponse")
	var deposit_result := Territory.perform_on_map(seat_world, atlas, "2", ["workers", "2:1", "500"])
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, deposit_result)
	_expect(deposit_result["ok"] and game.world.free_workers() == free_before - 500
		and _find_label(game, "500 / 3 000 postes") != null and _find_label(game, "6 000 repas/h") != null,
		"La carte reçue lie l’affectation au bon siège et actualise la fiche")
	# La carte épurée n’a plus la barre des compteurs : Population s’ouvre depuis un autre écran.
	_press(game, "Cité")
	_press(game, "Population")
	_expect(_find_label(game, "Prairie Lunaire") != null and _find_label(game, "6 000 repas/h") != null
		and _find_label(game, "+17 k repas/h") != null, "Population compte les vivres produits par le gisement de vallée et les champs")
	_press_worker(game, "Retirer_2_1")
	var workers_refusal := "Le gisement a changé de propriétaire."
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, {"ok": false, "message": workers_refusal})
	_expect(not valley.orders.is_empty() and valley.orders.back() == ["territoire", ["workers", "2:1", "-500"]]
		and _find_label(game, workers_refusal) != null and _find_label(game, "500 / 3 000 postes") != null,
		"Population affiche le refus du serveur sans retirer l’habitant")
	var canvas := root.content_scale_size
	var window := root.size
	root.size = Vector2i(390, 844)
	root.content_scale_size = Vector2i(390, 844)
	await process_frame
	await process_frame
	for id in ["3:0", "3:-1", "3:4"]:
		tiles[id] = {"city": "1:1", "building": "", "level": 0}
		_expect(Territory.perform_on_map(seat_world, atlas, "2", ["workers", id, "1000"])["ok"],
			"Le bourg exploite la case " + id)
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, {})
	_expect(_find_label(game, "Vigie des Saules") != null, "Population actualise aussi les gisements du bourg")
	var long_sheet: VBoxContainer = game.shell.options
	seat_world.resources["ambre_de_lisiere"] = 0.125
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, {})
	await process_frame
	await process_frame
	await process_frame
	var nav := game.find_child("NavigationRail", true, false) as Control
	_expect(game.get_viewport_rect().size == Vector2(390, 844) and long_sheet == game.shell.options
		and game.get_viewport_rect().encloses(nav.get_global_rect())
		and game.get_viewport_rect().encloses(game.shell.sheet.surface.get_global_rect())
		and game.shell.options.get_combined_minimum_size().x <= game.shell.scroll.size.x,
		"L’arrivée d’une essence en vallée laisse la fiche Population et la navigation dans le portrait")
	_press(game, "Voir sur la carte")
	if game._resource_open == "population":
		_press(game, "Fermer")
	root.content_scale_size = canvas
	root.size = window
	valley.orders.clear()

	game.map.select_cell("2:4")
	_press(game, "Rattacher à Lunargent")
	var refusal := "Cette parcelle vient d’être réservée."
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, {"ok": false, "message": refusal})
	_expect(_find_label(game, refusal) != null, "Le refus exact du serveur apparaît dans la fiche")
	game.map.select_cell("2:1")
	_press(game, "Construire · Ferme")
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, {"ok": true})
	game.map.select_cell("2:3")
	_press(game, "Améliorer")
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, {"ok": true})
	game.map.select_cell("3:1")
	_press(game, "Réparer")
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, {"ok": true})
	game.map.select_cell("1:1")
	_press(game, "Recherche")
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, {"ok": true})
	_expect(_find_label(game, "Depuis le grenier de Lunargent") != null, "Le ravitaillement part de la capitale du siège 2")
	_press(game, "Envoyer 30 000 repas")
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, {"ok": true})
	game.map.select_cell("2:2")
	_press(game, "Financer la recherche")
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, {"ok": true})
	_expect(valley.orders == [
		["territoire", ["claim", "2:4", "2:2"]], ["territoire", ["build", "2:1", "ferme"]],
		["territoire", ["upgrade", "2:3"]], ["territoire", ["repair", "3:1"]],
		["territoire", ["specialty", "1:1", "recherche"]], ["territoire", ["supply", "1:1"]],
		["territoire", ["research"]],
	], "Les sept actions de territoire appellent send_order avec leurs paramètres")
	_expect(tiles["2:1"]["building"].is_empty() and atlas["seats"]["2"]["claims"].is_empty(),
		"Les commandes du client ne modifient pas la carte du serveur")

	game.map.select_cell("1:1")
	var advice := game.find_child("ConseilsBourg", true, false)
	if advice != null:
		_expect(_find_label(game, "Frontière avec la cité de Pandagart") != null
			and _find_label(game, "Territoire voisin") != null,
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
		var duplicate_message := "Ce nom est déjà utilisé. Choisissez-en un autre."
		valley._deliver(seat_world.snapshot(), neighbor, atlas, report, {"ok": false, "message": duplicate_message})
		_expect(not duplicate["ok"] and rename.editable and _find_label(game, duplicate_message) != null,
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
		# Journal supprimé (2026-12-06) : le nouveau nom se lit sur la carte et dans la fiche, pas dans une liste.
		_expect(_find_label(game, "Bourg du Gué s’appelle désormais Haute Rive.") == null,
			"La Chronique ne liste plus les renommages")
		_press(game, "Territoires")
		atlas_view = game.map.atlas
	else:
		_expect(false, "Le bourg du siège courant peut être renommé en vallée")

	# Capitales renommables (Kévin, 2026-12-06) : chaque joueur renomme la sienne depuis sa fiche ;
	# le nom confirmé par la vallée apparaît chez l’autre joueur (carte, légende, caravanes) ; la Chronique ne tient plus de journal.
	game.map.select_cell("2:2")
	_press(game.settlement._settlement_view, "Renommer")
	var capital_field := game.find_child("NomDuBourg", true, false) as LineEdit
	_expect(capital_field != null and capital_field.is_visible_in_tree(), "La fiche de sa capitale propose le renommage")
	if capital_field != null:
		capital_field.text = "Clair-Matin"
		_press(game, "Valider")
		_expect(valley.orders.back() == ["territoire", ["rename", "2:2", "Clair-Matin"]],
			"Le siège 2 envoie le nouveau nom de sa capitale à la vallée")
		atlas = atlas.duplicate(true)
		var capital_renamed := Territory.perform_on_map(seat_world, atlas, "2", ["rename", "2:2", "Clair-Matin"])
		valley._deliver(seat_world.snapshot(), neighbor, atlas, report, capital_renamed)
		_expect(capital_renamed["ok"] and game.capital_name() == "Clair-Matin" and _find_label(game, "Clair-Matin") != null,
			"La capitale porte le nom confirmé par la vallée")
		_press(game, "Fermer")
	_expect(not Territory.perform_on_map(seat_world, atlas, "2", ["rename", "0:0", "Chez moi"])["ok"],
		"Un joueur ne renomme pas la capitale de l’autre")
	var bot_capital: String = atlas["kingdoms"].keys()[0]
	_expect(not Territory.perform_on_map(seat_world, atlas, "2", ["rename", bot_capital, "Prise"])["ok"],
		"Les cités des bots gardent leur nom")
	_expect(not Territory.perform_on_map(seat_world, atlas, "2", ["rename", "2:2", "a".repeat(25)])["ok"],
		"La capitale suit les bornes de longueur des bourgs")
	atlas = atlas.duplicate(true)
	_expect(Territory.perform_on_map(seat_world, atlas, "1", ["rename", "0:0", "Douce-Brume"])["ok"],
		"Le siège 1 renomme sa capitale sur le serveur")
	valley._deliver(seat_world.snapshot(), neighbor, atlas, report, {})
	_expect(str(game.map.atlas._city_info.get("0:0", {}).get("name", "")) == "Douce-Brume"
		and game.map._other_legend.text == "La cité de Douce-Brume",
		"La carte et sa légende montrent le nouveau nom de la capitale alliée")
	_expect(game.caravan.city_name(game.caravan.ally_capital()) == "Douce-Brume",
		"Les caravanes vers l’alliée portent le nouveau nom")
	_press(game, "Chronique")
	_expect(_find_label(game, "Pandagart s’appelle désormais Douce-Brume.") == null
		and _find_label(game, "Lunargent s’appelle désormais Clair-Matin.") == null,
		"La Chronique ne liste plus les renommages : la carte, sa légende et les caravanes portent les noms")
	_press(game, "Territoires")
	atlas_view = game.map.atlas

	var refreshed := atlas.duplicate(true)
	refreshed["cities"]["-1:1"]["name"] = "Bourg de la Source agrandi"
	game.map.select_cell("-1:1")
	valley._deliver(seat_world.snapshot(), neighbor, refreshed, report, {})
	_expect(_find_label(game, "Bourg de la Source agrandi") != null and game.map.atlas == atlas_view,
		"Un changement chez l’alliée actualise la fiche et conserve la caméra")
	var ally_population := _find_label(game, "24 000 habitants")
	var tick := refreshed.duplicate(true)
	tick["cities"]["-1:1"]["food"] = 91_000.0
	valley._deliver(seat_world.snapshot(), neighbor, tick, report, {})
	_expect(ally_population != null and _find_label(game, "24 000 habitants") == ally_population,
		"Un rafraîchissement du grenier ne remplace pas les contrôles de la fiche en lecture seule")
	_press(game, "Fermer")
	valley._deliver(seat_world.snapshot(), neighbor, tick, report, {"ok": false, "message": refusal})
	_expect(_find_label(game, refusal) != null, "Le refus reste visible lorsque la fiche est fermée avant la réponse")
	_open_valley_entry(game, "Voir l’autre cité et les caravanes")
	_expect(_find_button(game, "Revenir en solo") == null, "La fiche de la vallée n’offre plus de retour en solo")
	# Moteur solo interne (tests, démonstration) : toujours utilisable, sans bouton.
	game._leave_valley()
	_press(game, "Territoires")
	game.map.select_cell("1:0")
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
	# Partie de démonstration : ni entrée de la vallée dans les Réglages, ni formulaire dans la fiche.
	game.shell.settings_button.pressed.emit()
	_expect(game.settings.find_child("SectionVallee", true, false) == null, "La démonstration n’a pas de section Vallée")
	game.settings.close()
	game.valley_screen.open()
	_expect(game.shell.options.find_children("*", "LineEdit", true, false).is_empty()
		and _find_button(game.shell.footer, "Rejoindre la vallée") == null, "La fiche de la vallée n’a plus de formulaire")
	valley.state = "failed"
	valley.message = Session.INVALID_SEAT
	valley.status_changed.emit()
	_expect(_find_label(game.shell.options, Session.INVALID_SEAT) != null,
		"Un refus de siège renvoie au déploiement du Mac mini")
	_expect(_find_button(game, "Envoyer une caravane") == null
		and _find_label(game, "Caravanes en route") == null, "Les caravanes entre alliées sont absentes du solo")

	var city := CityFixture.established(game.world.now)
	Strategy.ensure(city)
	city.resources["bois"] = 150.0
	city.resources["vivres"] = 150_000.0
	city.strategy_data["units"]["garde"] = 10
	var atlas := Territory.new_map(city.now, true)
	atlas["cities"]["1:1"] = atlas["cities"]["2:2"].duplicate()
	atlas["cities"]["1:1"].merge({"name": "Bourg du Gué", "population": 10_000, "food": 19_600.0}, true)
	atlas["tiles"]["1:1"] = {"city": "1:1", "building": "prevot", "level": 1}
	atlas["bourg_food"] = {"1:1": {"stock": 19_600.0, "balance": -6_533.3333, "at": city.now, "capacity": 180_000.0,
		"housing": 24_000}}
	# Guerre (diplomacy.gd) : Cendrecime attaque l’autre cité ; ce siège a rejoint son camp, il peut la renforcer.
	Diplomacy.declare(atlas, "2:-2", "2", city.now - Diplomacy.NOTICE_SECONDS)
	Diplomacy.declare(atlas, "1", "2:-2", city.now - Diplomacy.NOTICE_SECONDS)
	var neighbor := {"seat": 2, "online": true, "level": 1}
	neighbor["project"] = {"ends_at": city.now + 86400, "contributions": {
		"2": {"at": city.now - 3600, "text": "Bourg du Gué ravitaillé."}}}
	var report := {"finished": [], "rivals": []}
	valley.state = "connecting"
	var threatened := city.snapshot()
	# Rester à distance du changement de minute pendant le rendu de la fiche.
	threatened["wars"] = {"attaque-alliee": {"status": "marching", "lead": "2:-2", "defender": "2",
		"target": "1:1", "marches": [{"seat": "2:-2", "origin": "2:-2", "destination": "1:1",
			"position": "2:0", "status": "marching", "arrival_at": city.now + 7230}]}}
	valley._deliver(threatened, neighbor, atlas, report, {})
	_press(game, "Territoires")
	_open_valley_entry(game, "Voir l’autre cité et les caravanes")
	var options: Control = game.shell.options
	_expect(_find_label(options, "En ligne") != null, "La fiche Vallée affiche son propre état En ligne")
	_expect(_find_label(options, "Une armée marche vers Bourg du Gué, chez l’autre cité. Arrivée dans 2 h.") != null,
		"La marche ennemie chez l’alliée est visible dans Votre vallée")
	_expect(_find_label(options, "Projet de la semaine") != null and _find_label(options, "Bourg du Gué ravitaillé.") != null,
		"Le projet de la semaine affiche le geste déjà accompli par l’alliée")
	await _capture(screenshot_dir, "couple-votre-vallee")
	_press(game, "Voir la marche")
	_expect(game.campaigns.selected_campaign == "attaque-alliee", "L’alerte ouvre la campagne exacte")
	_press(game, "Envoyer des renforts")
	var reinforcement_date: String = game.campaigns.war_date(city.now + 3600)
	var late_warning := "Vos renforts arriveront après l\u0027assaut."
	_expect(_find_label(game.shell.footer, "Arrivée prévue · " + reinforcement_date) != null
		and _find_label(game.shell.footer, late_warning) == null,
		"La composition préventive annonce la date et laisse partir les renforts à temps")
	threatened["wars"]["attaque-alliee"]["marches"][0]["arrival_at"] = city.now + 60
	valley._deliver(threatened, neighbor, atlas, report, {})
	_expect(_find_label(game.shell.footer, late_warning) != null,
		"La composition prévient l’alliée si les renforts arriveront après l’assaut")
	game.navigate("territoires")
	_open_valley_entry(game, "Voir l’autre cité et les caravanes")
	threatened["wars"]["attaque-alliee"]["status"] = "besieging"
	valley._deliver(threatened, neighbor, atlas, report, {})
	_expect(_find_label(game.shell.options, "Le siège a commencé. Envoyer des renforts.") != null,
		"Le siège chez l’alliée remplace la marche sans rouvrir Votre vallée")
	game.submit_order(["upgrade", "academie"])
	valley.state = "retrying"
	valley.status_changed.emit()
	options = game.shell.options
	var interrupted := "Connexion interrompue. Attendez le retour de l'état En ligne, puis vérifiez l’activité de votre cité avant de refaire l'action."
	var interrupted_label := _find_label(game.shell.sheet.surface, interrupted)
	_expect(_find_label(options, "Hors ligne") != null and interrupted_label != null
		and interrupted_label.autowrap_mode != TextServer.AUTOWRAP_OFF,
		"Une coupure affiche Hors ligne et indique où vérifier l’ordre")
	valley.state = "connecting"
	valley._deliver(city.snapshot(), neighbor, atlas, report, {})
	_expect(_find_label(game.shell.options, "En ligne") != null
		and _find_label(game.shell.options, "Hors ligne") == null, "Le premier instantané rétablit l’état En ligne")
	_verify_invitation_controls(game, valley, city, neighbor, atlas)
	valley.orders.clear()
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
		and game.get_viewport_rect().encloses(game.shell.sheet.surface.get_global_rect())
		and game.shell.options.get_combined_minimum_size().x <= game.shell.scroll.size.x,
		"L’envoi reste dans les limites du portrait 390 × 844")
	if game.find_child("Caravane_bois", true, false) != null:
		var wood: Node = game.find_child("Caravane_bois", true, false)
		for i in range(3):
			_press(wood, "+25")
		var food: Node = game.find_child("Caravane_vivres", true, false)
		_press(food, "+25 k")
		var more_food := _find_button(food, "+10 k")
		_expect(_find_label(game, "100 / 100") != null and more_food != null and more_food.disabled,
			"Les raccourcis respectent le plafond commun de 100")
		_press(food, "−")
		_press(food, "+10 k")
		_expect(_find_label(game, "100 / 100") != null, "Un raccourci se limite à la dernière place disponible")
		await _capture(screenshot_dir, "mobile-caravane-envoi")
		var submit := _find_button(game, "Envoyer")
		_expect(submit != null and not submit.disabled, "Un chargement valide peut être envoyé")
		if submit != null:
			submit.pressed.emit()
			submit.pressed.emit()
			_expect(submit.disabled and valley.orders.size() == 1, "Le double appui ne lance qu’un ordre en attente")
			_expect(_find_label(game.caravan.footer, "La vallée confirme l’envoi…") != null,
				"Le formulaire indique que la vallée confirme l’envoi")
			if not valley.orders.is_empty():
				var order: Array = valley.orders.front()
				var request_id: String = order[1][2]
				_expect(order[0] == "caravane" and order[1][0] == "2:2"
					and order[1][1] == {"bois": 75, "vivres": 25_000} and not request_id.is_empty(),
					"L’ordre contient la destination, le chargement entier et l’identifiant client")
				valley.state = "failed"
				valley.status_changed.emit()
				var interrupted_caravan := "Connexion interrompue. Attendez le retour de l'état En ligne, puis vérifiez « Caravanes en route » avant de refaire l'action."
				_expect(_find_label(game.caravan.footer, interrupted_caravan) != null,
					"L’envoi incertain indique où vérifier le trajet")
				_press(game, "Voir les caravanes en route")
				_expect(_find_label(game.shell.options, "Caravanes en route") != null,
					"Le formulaire ouvre le suivi des caravanes pendant la coupure")
				valley.state = "connecting"
				valley._deliver(city.snapshot(), neighbor, atlas, report, {})
				_expect(valley.orders.size() == 1, "La reconnexion ne réexpédie pas la caravane sans un nouvel appui")
				_press(game, "Reprendre le même envoi")
				_press(game, "Renvoyer le même chargement")
				_expect(valley.orders.size() == 2 and valley.orders.back() == order,
					"La reprise manuelle conserve le chargement et son identifiant")
				var refusal := "Il vous manque 25 bois à la capitale. Réduisez le chargement avec −."
				valley._deliver(city.snapshot(), neighbor, atlas, report,
					{"ok": false, "request_id": request_id, "message": refusal})
				await process_frame
				await process_frame
				await process_frame
				var feedback := _find_label(game.caravan.footer, refusal)
				_expect(feedback != null and feedback.autowrap_mode != TextServer.AUTOWRAP_OFF
					and feedback.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING
					and feedback.get_line_count() > 1 and feedback.get_visible_line_count() == feedback.get_line_count()
					and feedback.get_global_rect().position.y >= submit.get_global_rect().end.y
					and game.get_viewport_rect().encloses(feedback.get_global_rect()),
					"Le refus entier est lisible sur plusieurs lignes sous le bouton en 390 × 844")
				_press(game, "Envoyer")
				_expect(valley.orders.size() == 3 and valley.orders.back() == order,
					"Un nouvel appui sur le même chargement réutilise la demande")
				valley._deliver(city.snapshot(), neighbor, atlas, report,
					{"ok": false, "request_id": request_id, "message": refusal})
	else:
		_expect(false, "Le formulaire de la capitale propose le bois")

	_press(game, "Fermer")
	_press(game, "Retour aux territoires")
	game.map.select_cell("1:1")
	_press(game, "Envoyer une caravane")
	destinations = game.find_child("DestinationCaravane", true, false) as OptionButton
	_expect(destinations != null and destinations.selected == 1
		and _find_label(game, "Le Bourg du Gué a 3 h de réserve") != null
		and _find_label(game, "Trajet estimé") != null and _find_label(game, "1 min 26 s") != null,
		"La fiche du bourg présélectionne sa destination, son autonomie et sa durée")
	_expect(game.find_child("Caravane_bois", true, false) == null
		and game.find_child("Caravane_vivres", true, false) != null, "Un bourg reçoit uniquement les vivres")
	game.caravan._adjust_caravan_cargo("vivres", 100_000)
	_expect(_find_label(game, "Le Bourg du Gué a 3 h de réserve\nAprès livraison, environ 18 h 16 min de réserve.") != null,
		"C08 · le chargement annonce le sursis estimé après le trajet")
	game.caravan._adjust_caravan_cargo("vivres", -100_000)
	await _capture(screenshot_dir, "mobile-caravane-bourg")
	var incoming := {"request_id": "arrivee", "from_seat": 2, "to_seat": 1,
		"origin": "2:2", "destination": "0:0", "cargo": {"bois": 30, "vivres": 20_000},
		"started_at": city.now - 59, "due_at": city.now + 45}
	var outgoing := {"request_id": "depart", "from_seat": 1, "to_seat": 2,
		"origin": "0:0", "destination": "1:1", "cargo": {"vivres": 25_000},
		"started_at": city.now - 24, "due_at": city.now + 62}
	var data := city.snapshot()
	data["caravans"] = [incoming, outgoing]
	var food_row: Node = game.find_child("Caravane_vivres", true, false)
	if food_row != null:
		_press(food_row, "+25 k")
		_press(game, "Envoyer")
	var send := valley.orders.back() as Array if not valley.orders.is_empty() else []
	if send.size() == 2 and send[0] == "caravane" and send[1][0] == "1:1":
		outgoing["request_id"] = send[1][2]
		_expect(send[1][1] == {"vivres": 25_000} and outgoing["request_id"] != valley.orders.front()[1][2],
			"Un nouvel envoi au bourg possède son propre identifiant")
		valley._deliver(data, neighbor, atlas, report, {"ok": true, "request_id": outgoing["request_id"],
			"message": "Caravane en route vers Bourg du Gué.", "due_at": outgoing["due_at"]})
	else:
		_expect(false, "Le bourg peut recevoir un nouvel envoi")
		_press(game, "Fermer")
		_press(game, "Fermer")
		_open_valley_entry(game, "Voir l’autre cité et les caravanes")
		valley._deliver(data, neighbor, atlas, report, {})
	_expect(_find_label(game, "Caravanes en route") != null
		and _find_label(game, "En route vers votre capitale") != null
		and _find_label(game, "30 bois, 20 k repas") != null
		and _find_label(game, "Arrivée dans 45 s") != null
		and _find_label(game, "Envoyée · Bourg du Gué") != null,
		"Le suivi montre les trajets reçus et envoyés, leur destination, leur contenu et leur échéance")
	_expect(game.map.atlas._caravan_destinations == {"0:0": true, "1:1": true},
		"La carte indique les deux destinations")
	await _capture(screenshot_dir, "mobile-caravanes-en-route")
	_press(game, "Retour aux territoires")
	await _capture(screenshot_dir, "mobile-caravane-carte")
	_open_valley_entry(game, "Voir l’autre cité et les caravanes")
	city.now += 1
	data = city.snapshot()
	data["caravans"] = [incoming, outgoing]
	valley._deliver(data, neighbor, atlas, report, {})
	_expect(_find_label(game, "Arrivée dans 44 s") != null, "Le compte à rebours suit l’horloge du serveur")
	city.now += 44
	var arrival := city.record("commerce", "Caravane arrivée · Pandagart",
		"Livraison depuis Lunargent · 30 × Bois, 20 000 × Repas.")
	data = city.snapshot()
	data["caravans"] = [outgoing]
	valley._deliver(data, neighbor, atlas, {"finished": [arrival], "rivals": []}, {})
	_expect(_find_label(game, "Caravane de Lunargent arrivée : 30 bois, 20 000 repas") != null
		and _find_label(game, "En route vers votre capitale") == null,
		"L’arrivée retire le trajet et prévient le destinataire")
	await _capture(screenshot_dir, "mobile-caravane-arrivee")
	city.now += 17
	var delivered := city.record("commerce", "Caravane arrivée · Bourg du Gué",
		"Livraison depuis Pandagart · 25 × Vivres.")
	valley._deliver(city.snapshot(), neighbor, atlas, {"finished": [delivered], "rivals": []}, {})
	_press(game, "Chronique")
	_expect(game.caravan._caravan_arrivals.is_empty() and _find_label(game, "Caravane arrivée · Bourg du Gué") == null
		and game.world.chronicle.any(func(event: Dictionary) -> bool: return event["title"] == "Caravane arrivée · Bourg du Gué"),
		"L’expéditeur n’est pas notifié ; la livraison reste connue du bilan, sans journal affiché")
	valley.connection_path = folder.path_join("profil-activite.cfg")
	var profile := ConfigFile.new()
	profile.set_value("vallee", "device", "telephone-principal")
	_expect(profile.save(valley.connection_path) == OK, "Le profil de la visite est disponible")
	_press(game, "Territoires")
	_open_valley_entry(game, "Voir l’autre cité et les caravanes")
	_press(game, "Retour aux territoires")
	city.now += 1
	city.record("guerre", "Invitation à une expédition commune", HexMap.title("4:3"))
	city.record("guerre", "Invitation à une expédition commune", HexMap.title("4:4"))
	city.record("guerre", "Départ de l’expédition commune", HexMap.title("4:4"))
	city.record("guerre", "Invitation à une expédition commune", HexMap.title("4:2"))
	city.record("commerce", "Caravane arrivée · Pandagart", "Livraison depuis Lunargent · 5 × Bois.")
	data = city.snapshot()
	data["wars"] = {
		"alliee": {"status": "invited", "lead": "2", "invited": "1", "target": "4:2",
			"expires_at": city.now + WarMap.INVITATION_SECONDS},
		"alliee-acceptee": {"status": "marching", "lead": "2", "invited": "1", "target": "4:4", "marches": []},
		"joueuse": {"status": "invited", "lead": "1", "invited": "2", "target": "4:3",
			"expires_at": city.now + WarMap.INVITATION_SECONDS},
	}
	atlas = atlas.duplicate(true)
	atlas["cities"]["0:0"]["name"] = "Pandagart rénovée"
	valley._deliver(data, neighbor, atlas, report, {})
	_open_valley_entry(game, "Voir l’autre cité et les caravanes")
	var activity: Control = game.shell.options
	var activity_text := "• Caravane reçue à Pandagart · 5 × Bois.\n• Expédition commune proposée · " + HexMap.title("4:2")
	activity_text += "\n• Expédition commune proposée · " + HexMap.title("4:4")
	_expect(_find_label(activity, "Depuis votre dernière visite") != null and _find_label(activity, activity_text) != null,
		"La visite résume l’arrivée avant renommage et les propositions de l’alliée, y compris après acceptation")
	_press(game, "Chronique")
	_press(game, "Territoires")
	_expect(_find_label(game.shell.options, "Aucune nouvelle activité de l’autre cité.") != null,
		"Le retour par la barre de navigation commence une nouvelle visite")
	_press(game, "Retour aux territoires")
	game.valley_screen.reset()
	_open_valley_entry(game, "Voir l’autre cité et les caravanes")
	_expect(_find_label(game.shell.options, "Aucune nouvelle activité de l’autre cité.") != null,
		"La visite suivante retrouve les nouvelles déjà lues dans le profil")
	city.now += 1
	atlas["cities"]["0:1"] = atlas["cities"]["0:0"].duplicate()
	atlas["cities"]["0:1"]["name"] = "Bourg de la Rive"
	atlas["tiles"]["0:1"] = {"city": "0:1", "building": "prevot", "level": 1}
	var bourg_delivery := city.record("commerce", "Caravane arrivée · Bourg de la Rive",
		"Ancien libellé de livraison")
	bourg_delivery["delivery"] = {"from_seat": 2, "to_seat": 1, "origin": "2:2", "destination": "0:1",
		"request_id": "bourg-rive", "bourg": true, "delivered": {"vivres": 100_000.0}, "returned": {}}
	game.caravan._caravan_arrival_until = 0
	valley._deliver(city.snapshot(), neighbor, atlas, {"finished": [bourg_delivery], "rivals": []}, {})
	var delivery_text := "Lunargent a livré 100 000 repas au Bourg de la Rive."
	_expect(_find_label(game.caravan.arrival_notice, delivery_text) != null
		and _find_label(game.shell.options, "• " + delivery_text) != null,
		"C08 · la livraison du bourg utilise les quantités structurées dans l’annonce et la fiche")
	_press(game.caravan.arrival_notice, "Ouvrir le bourg")
	_expect(game.map.selected_cell == "0:1" and game.settlement.is_open(), "L’annonce ouvre le bourg ravitaillé")
	_press(game, "Fermer")
	_verify_activity_pages(game, valley, city, neighbor, atlas)
	atlas["bourg_food"]["1:1"].merge({"stock": 12_000.0, "balance": 16_160.0, "at": city.now}, true)
	valley._deliver(city.snapshot(), neighbor, atlas, report, {})
	_press(game, "Retour aux territoires")
	game.map.select_cell("1:1")
	_expect(_find_label(game, "Repas · 12 k · +16,2 k/h") != null,
		"C04 · la fiche alliée prend à la fois le stock et le solde de l’instantané")
	_press(game, "Envoyer une caravane")
	_expect(_find_label(game, "Les réserves se reconstituent : +16,2 k repas/h.") != null,
		"C04 · le formulaire ne calcule pas avec les travailleurs de l’expéditrice")
	valley.last_received_time = "21:14:00"
	valley.state = "retrying"
	_expect("Dernière estimation reçue à 21 h 14." in game.caravan._caravan_food_reserve("1:1", 86),
		"C04 · le formulaire conserve une estimation datée hors ligne")
	_press(game, "Fermer")
	game.map.select_cell("1:1")
	_expect(_find_label(game, "Repas · 12 k · +16,2 k/h\nDernière estimation reçue à 21 h 14.") != null,
		"C04 · la fiche du bourg affiche la même estimation hors ligne")
	DirAccess.remove_absolute(valley.connection_path + ".activity")
	DirAccess.remove_absolute(valley.connection_path)
	game.free()
	root.content_scale_size = canvas
	root.size = window


func _verify_activity_pages(game: Control, valley: RecordingValley, city: World, neighbor: Dictionary, atlas: Dictionary) -> void:
	var activity: Array = []
	for i in range(1, 6):
		activity.push_front({"category": "recherche", "title": "Recherche achevée · Essai %s" % i,
			"at": city.now + i, "detail": "Terminée."})
	city.now += 5
	neighbor["activity"] = activity
	valley._deliver(city.snapshot(), neighbor, atlas, {"finished": [], "rivals": []}, {})
	_open_valley_entry(game, "Voir l’autre cité et les caravanes")
	var fifth := "Lunargent a terminé une recherche · Essai 1."
	_expect(_find_label(game.shell.options, "• Lunargent a terminé une recherche · Essai 5.\n"
		+ "• Lunargent a terminé une recherche · Essai 4.\n• Lunargent a terminé une recherche · Essai 3.\n"
		+ "• Lunargent a terminé une recherche · Essai 2.\n… et 1 de plus.") != null,
		"L’aperçu n’affiche que les quatre premières nouvelles")
	_press(game, "Retour aux territoires")
	_open_valley_entry(game, "Voir l’autre cité et les caravanes")
	_expect(_find_label(game.shell.options, "• " + fifth) != null, "La cinquième nouvelle est restée non lue")
	_press(game, "Voir l’activité de la vallée")
	_press(game, "Activité plus ancienne")
	_expect(_find_label(game.shell.options, fifth) != null, "Toute l’activité publiée reste accessible, y compris les nouvelles lues")
	_press(game, "Cité")
	_press(game, "Territoires")
	_expect(_find_label(game.shell.options, "Aucune nouvelle activité de l’autre cité.") != null,
		"Le retour par la cité ouvre une nouvelle visite après avoir lu l’activité")


func _verify_invitation_controls(game: Control, valley: RecordingValley, city: World, neighbor: Dictionary, atlas: Dictionary) -> void:
	var snapshot := city.snapshot()
	var war := {"status": "invited", "lead": "1", "invited": "2", "target": "2:-2", "defender": "2:-2",
		"expires_at": city.now + WarMap.INVITATION_SECONDS, "conquest_recipient": {"seat": "1", "city": "0:0"}}
	snapshot["wars"] = {"envoyee": war, "recue": war.merged({"lead": "2", "invited": "1",
		"conquest_recipient": {"seat": "2", "city": "2:2"}}, true)}
	var report := {"finished": [], "rivals": []}
	valley._deliver(snapshot, neighbor, atlas, report, {})
	game.campaigns._open_campaigns("envoyee")
	_expect(_find_button(game.shell.footer, "Retirer l'invitation") != null, "L’expéditrice peut retirer son invitation")
	game.campaigns._open_campaigns("recue")
	_expect(_find_button(game.shell.options, "Décliner") != null
		and _find_label(game.shell.options, "En cas de victoire, Cendrecime rejoint Lunargent. Les deux cités participent au combat.") != null,
		"L’invitée peut décliner et connaît la bénéficiaire avant de s’engager")
	game.campaigns._compose_war("envoyer", "2:-2")
	_expect(_find_label(game.shell.options, "L’autre cité a 24 h pour répondre. Votre héros et vos unités restent en réserve pour cette expédition.") != null,
		"La composition annonce l’engagement des réserves avant l’envoi")
	valley._deliver(city.snapshot(), neighbor, atlas, report, {})
	game.navigate("territoires")
	_open_valley_entry(game, "Voir l’autre cité et les caravanes")


func _nearer_pigment(tint: Color, own: Color, other: Color) -> bool:
	var sample := Vector3(tint.r, tint.g, tint.b)
	return sample.distance_squared_to(Vector3(own.r, own.g, own.b)) < sample.distance_squared_to(Vector3(other.r, other.g, other.b))


## Routes commerciales en vallée, deux clients du même serveur (simulé ici : Commerce.perform sur la
## carte partagée, puis un état envoyé à chaque client). La cité 2 trace une route, avec escorte, vers
## le Marché des Halles de la cité 1 ; la cité 1 trace la sienne vers une cité du jeu ; chacune ne voit
## que ses routes sur sa carte ; la cité 2 supprime la sienne.
func _verify_valley_trade(folder: String, portrait: Vector2i) -> void:
	var canvas := root.content_scale_size
	var window := root.size
	root.size = portrait
	root.content_scale_size = portrait
	var tag := "Vallée %d × %d" % [portrait.x, portrait.y]
	var now := int(Time.get_unix_time_from_system())
	var worlds := {}
	for seat: String in ["1", "2"]:
		var city := CityFixture.established(now)
		Strategy.ensure(city)
		city.lots["porte"] = "marche"
		city.lot_levels["porte"] = 2 if seat == "1" else 1
		city.strategy_data["units"]["garde"] = 5
		worlds[seat] = city
	var atlas := Territory.new_map(now, true)
	Commerce._sync_capitals(atlas, worlds)
	var games := {}
	var valleys := {}
	for seat: String in ["1", "2"]:
		var game = Game.instantiate()
		game.save_folder = folder + "-" + seat
		root.add_child(game)
		game.set_process(false)
		game._valley.free()
		var valley := RecordingValley.new()
		game.add_child(valley)
		game._valley = valley
		valley.updated.connect(game._receive_valley)
		game._valley_seat = int(seat)
		valley.state = "connecting"
		games[seat] = game
		valleys[seat] = valley
	var send := func(seat: String, result: Dictionary) -> void:
		valleys[seat]._deliver(worlds[seat].snapshot(), {"seat": 3 - int(seat), "online": true, "level": 2},
			atlas.duplicate(true), {"finished": [], "rivals": []}, result)
	# Le serveur exécute le dernier ordre reçu d’un siège et renvoie l’état aux deux cités.
	var serve := func(seat: String) -> Dictionary:
		var orders: Array = valleys[seat].orders
		if orders.is_empty() or orders.back()[0] != "commerce":
			return {}
		var result := Commerce.perform(atlas, worlds, seat, orders.back()[1])
		orders.clear()
		send.call(seat, result)
		send.call("2" if seat == "1" else "1", {})
		return result
	send.call("1", {})
	send.call("2", {})
	var two = games["2"]
	var one = games["1"]
	var capital_one: String = atlas["seats"]["1"]["capital"]

	two.city.visit_site("porte")
	await _settle_valley()
	_expect(two._remote_play and _named_fact(two.shell.options, "RoutesTenues") == "0 / 1",
		"%s · la fiche du marché de la cité 2 : 0 / 1" % tag)
	_press(two.shell.options, "Nouvelle route")
	await _settle_valley()
	_expect(two.view == "territoires" and two.map.atlas.trade_plan().get("markets", {}).get(capital_one, false),
		"%s · le Marché des Halles de la cité 1 est une destination de la cité 2" % tag)
	two.map.select_cell(capital_one)
	await _settle_valley()
	_expect(two.trade.destination == capital_one and _named_fact(two.shell.options, "GainEstime").ends_with("écus/h")
		and not _named_fact(two.shell.options, "Risque").is_empty(), "%s · gain par heure et risque vers l’autre cité" % tag)
	var more := two.shell.options.find_child("Plus_garde", true, false) as Button
	_expect(more != null and not more.disabled, "%s · des gardes de la cité 2 peuvent escorter" % tag)
	if more != null:
		more.pressed.emit()
	_press(two.shell.footer, "Ouvrir la route")
	_expect(valleys["2"].orders == [["commerce", ["ouvrir", capital_one, {"garde": 1}]]],
		"%s · la route et son escorte partent en un seul ordre vers la vallée" % tag)
	var opened: Dictionary = serve.call("2")
	await _settle_valley()
	var state := two.shell.options.find_child("EtatCaravane", true, false) as Label
	_expect(opened.get("ok", false) and not two.trade.route_id.is_empty() and state != null and state.text.begins_with("Retour dans"),
		"%s · à la réponse du serveur, la fiche suit la nouvelle route" % tag)
	_expect(two.map.atlas.trade_routes().size() == 1 and int(two.map.atlas.trade_routes()[0]["escort"]) == 1
		and Strategy.army(worlds["2"])["garde"] == 4, "%s · la caravane escortée de la cité 2 part sur sa carte" % tag)
	two.dismiss_details()

	one.city.visit_site("porte")
	await _settle_valley()
	_expect(_named_fact(one.shell.options, "RoutesTenues") == "0 / 2", "%s · la cité 1 garde ses deux routes possibles" % tag)
	_press(one.shell.options, "Nouvelle route")
	await _settle_valley()
	one.map.select_cell("2:-2")
	await _settle_valley()
	_expect(one.trade.destination == "2:-2", "%s · la cité 1 choisit Cendrecime" % tag)
	_press(one.shell.footer, "Ouvrir la route")
	var second: Dictionary = serve.call("1")
	await _settle_valley()
	_expect(second.get("ok", false) and not one.trade.route_id.is_empty() and one.map.atlas.trade_routes().size() == 1
		and one.map.atlas.trade_routes()[0]["path"].back() == "2:-2", "%s · la carte de la cité 1 ne montre que sa route" % tag)
	one.dismiss_details()

	two.city.visit_site("porte")
	await _settle_valley()
	var route_id := String(opened.get("route_id", ""))
	var link := two.shell.options.find_child("OuvrirRoute_" + route_id, true, false) as Button
	_expect(link != null, "%s · la route de la cité 2 figure sur sa fiche du marché" % tag)
	if link != null:
		link.pressed.emit()
	await _settle_valley()
	_press(two.shell.footer, "Supprimer la route")
	_press(two.shell.footer, "Confirmer la suppression")
	_expect(valleys["2"].orders == [["commerce", ["fermer", route_id]]], "%s · la suppression passe par la vallée" % tag)
	serve.call("2")
	await _settle_valley()
	_expect(two.view == "cité" and two.city.inspecting and two.city.selected_site == "porte"
		and _named_fact(two.shell.options, "RoutesTenues") == "0 / 1"
		and Strategy.army(worlds["2"])["garde"] == 5, "%s · route supprimée, escorte rendue à la cité 2" % tag)
	for seat: String in games:
		games[seat].free()
	await process_frame
	root.size = window
	root.content_scale_size = canvas


func _settle_valley() -> void:
	for frame in 3:
		await process_frame


func _named_fact(parent: Node, id: String) -> String:
	var node := parent.find_child(id, true, false)
	var value := node.find_child("Valeur", true, false) as Label if node != null else null
	return value.text if value != null else ""
