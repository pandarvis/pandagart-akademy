extends "res://tests/support/ui_test.gd"

const Game = preload("res://main.tscn")
const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Ui = preload("res://scripts/ui.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Territory = preload("res://scripts/territory.gd")
const CityFixture = preload("res://tests/support/city_fixture.gd")


func _run() -> void:
	var screenshot_dir := _screenshot_dir()
	await _verify_hero_gallery(_test_folder.path_join("heroes"), screenshot_dir)
	_finish("ui_heroes", ["heroes"])


func _verify_hero_gallery(folder: String, screenshot_dir: String) -> void:
	var city := CityFixture.established(int(Time.get_unix_time_from_system()))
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
		_expect(cards.get_child_count() == 12, "La galerie montre les douze héros")
		for id in Catalog.HEROES:
			var card := cards.get_node_or_null("Heros_" + id) as Button
			var portrait := cards.find_child("Portrait_" + id, true, false) as TextureRect
			var hero: Dictionary = Catalog.HEROES[id]
			var faction: String = Catalog.FACTIONS[hero["faction"]]["name"]
			_expect(card != null and portrait != null and portrait.texture != null
				and portrait.texture.resource_path.ends_with("/portraits/" + id + ".webp") and portrait.material != null,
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
		var familiars := {"flamme": "Tisonnière", "runes": "Marge", "vie": "Goutte-Jonc", "agathe": "Pannette",
			"givre": "Ourlet", "ombre": "Entaille", "silve": "Bouterolle", "izel": "Ménisque", "constance": "Reprise",
			"bastien": "Rondelle", "aubin": "Demi-Mesure", "ysee": "Double-Coup"}
		for id in familiars:
			var card := scroll.get_child(0).get_node_or_null("Heros_" + id) as Button
			if card == null:
				continue
			card.pressed.emit()
			var familiar := gallery.find_child("Familier_" + id, true, false) as TextureRect
			_expect(familiar != null and familiar.texture.resource_path.ends_with("/familiers/" + id + ".svg")
				and _find_label(gallery, familiars[id]) != null, "La fiche présente le familier et son nom · " + id)
			_expect(ResourceLoader.exists("res://assets/heroes/familiers/poses/" + id + "-geste.svg", "Texture2D"),
				"Le familier possède une pose animée · " + id)
			if familiar != null:
				var previous_power := OS.low_processor_usage_mode
				var rest := familiar.texture
				if Ui.Motion.has_movement():
					OS.low_processor_usage_mode = false
					familiar.call("_gesture")
					_expect(familiar.texture.resource_path.ends_with("/" + id + "-geste.svg") and familiar.is_processing(),
						"Le familier joue son geste en mode normal · " + id)
					OS.low_processor_usage_mode = true
					familiar.call("_process", 0.0)
				OS.low_processor_usage_mode = true
				familiar.call("_gesture")
				_expect(familiar.texture == rest and not familiar.is_processing(),
					"Le familier reste au repos en basse consommation · " + id)
				OS.low_processor_usage_mode = previous_power
			_press(gallery, "Retour")
		cards = scroll.get_child(0)
		await process_frame
		await process_frame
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
			for caption in ["Allégeance · héroïque · mage", "« %s »" % orren["chara_design"]["quote"], "Rempart runique", "Ligne gravée",
				"Recharge complète · 20 min", "Équipement", "Aucun artefact compatible dans la réserve.",
				"Bouclier 6 → 8 (+2)"]:
				_expect(_find_label(gallery, caption) != null, "La fiche présente « %s »" % caption)
			var banner := detail.find_child("Illustration_runes", true, false) as Control
			_expect(banner != null and detail.get_child(0) == banner and banner.size.x >= detail.size.x - 1
				and banner.size.y >= 300 and banner.get("texture").resource_path.ends_with("/illustrations/runes.webp"),
				"L’illustration entière ouvre la fiche en bandeau sur toute la largeur")
			if banner != null:
				var shown: Rect2 = banner.call("source_rect")
				var face: Vector2 = banner.get("focus") * banner.get("texture").get_size()
				_expect(shown.has_point(face) and banner.get("fade_from") < 1.0,
					"Le bandeau garde le visage et se fond dans le parchemin")
				_expect(banner.is_ancestor_of(gallery.find_child("Familier_runes", true, false)),
					"Le familier se tient au pied du bandeau")
			_expect(Rect2(Vector2.ZERO, Vector2(390, 844)).encloses(gallery.get_global_rect())
				and scroll.get_child(0).size.x <= scroll.size.x
				and scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page,
				"La fiche tient en largeur et se lit en défilant à 390×844")
			await _capture(screenshot_dir, "mobile-fiche-orren")
			await _capture(screenshot_dir, "direction-heros")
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
				and game.expedition.selected_expedition == "tour", "Le choix ramène à la même expédition avec Orren")
			var leader := game.find_child("PortraitChef", true, false) as TextureRect
			_expect(leader != null and leader.texture.resource_path.ends_with("/portraits/runes.webp")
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
	game.render(true)
	var busy_choice := _find_button(game, "Choisir Orren")
	_expect(busy_choice != null and busy_choice.disabled, "Un autre ordre verrouille le pied du héros")
	valley.busy = false
	game.render(true)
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
	var pending := _find_button(game, "Envoi en cours")
	_expect(pending != null and pending.disabled,
		"Le pied verrouille le choix pendant la réponse réseau")
	valley.fail("Connexion au serveur interrompue.")
	retry = _find_button(game, "Choisir Orren")
	_expect(retry != null and retry.disabled, "Une perte de connexion désactive le choix jusqu’au retour en ligne")
	valley.state = "connected"
	valley._deliver(city.snapshot(), {}, atlas.duplicate(true), report, {})
	_press(game, "Choisir Orren")
	var selection := Strategy.select_hero(city, "runes")
	valley._deliver(city.snapshot(), {}, atlas, report, selection)
	_expect(Strategy.selected_hero(game.world) == "runes" and game.find_child("GalerieHeros", true, false) == null,
		"La confirmation du serveur retient le héros et ramène à l’expédition")
