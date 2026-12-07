extends "res://tests/support/ui_test.gd"

const Game = preload("res://main.tscn")
const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Ui = preload("res://scripts/ui.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Territory = preload("res://scripts/territory.gd")
const CityFixture = preload("res://tests/support/city_fixture.gd")
const Gallery = preload("res://scripts/hero_gallery.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const TouchScroll = preload("res://scripts/touch_scroll.gd")
const Progress = preload("res://scripts/hero_progress.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const StoryQuests = preload("res://scripts/story_quests.gd")
const Map = preload("res://scripts/territory_map.gd")
## iPhone 430 × 932 : encoche (59) et barre d’accueil (34).
const PHONE := Vector2i(430, 932)
const NOTCH := 59
const HOME_INDICATOR := 34
const BOURG := "1:1"


func _run() -> void:
	var screenshot_dir := _screenshot_dir()
	await _verify_hero_presentations(_test_folder.path_join("presentations"), screenshot_dir)
	if "--presentations-only" in OS.get_cmdline_user_args():
		_finish("présentations des héros", ["presentations", "autre-cite"])
		return
	await _verify_valley_presentations(_test_folder.path_join("presentations"))
	await _verify_hero_gallery(_test_folder.path_join("heroes"), screenshot_dir)
	await _verify_touch_scrolling(_test_folder.path_join("heroes-touch"), screenshot_dir)
	await _verify_locked_heroes(_test_folder.path_join("heroes-locked"), screenshot_dir)
	await _verify_hero_levels(_test_folder.path_join("heroes-levels"), screenshot_dir)
	await _verify_event_heroes(_test_folder.path_join("heroes-events"), screenshot_dir)
	await _verify_agathe_quest(_test_folder.path_join("heroes-quest"), screenshot_dir)
	_finish("ui_heroes", ["presentations", "autre-cite", "heroes", "heroes-touch", "heroes-locked", "heroes-levels", "heroes-events", "heroes-quest"])


func _verify_hero_presentations(folder: String, screenshots: String) -> void:
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = Vector2i(400, 868)
	root.content_scale_size = root.size
	var city := CityFixture.established(int(Time.get_unix_time_from_system()))
	for good: String in ["bois", "herbes", "pierre", "cristaux", "ecus"]:
		city.resources[good] = 100_000.0
	_expect(Store.new(folder).save(city), "Présentation · sauvegarde à l’Académie I")
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	await process_frame
	game.simulated_safe_area = Rect2(Vector2(root.position) + Vector2(0, NOTCH),
		Vector2(root.size.x, root.size.y - NOTCH - HOME_INDICATOR))
	game._update_safe_area()
	_expect(game.heroes.arrival == null, "Présentation · le chargement pose le point de départ")
	_finish_academy_upgrade(game)
	var scene = game.heroes.arrival
	_expect(scene != null and scene.hero_id == "flamme" and Strategy.hero_status(game.world, "flamme")["trained"],
		"Présentation · Maëlys offerte est en tête à l’Académie II")
	var bubble := game.find_child("BulleDialogue", true, false) as Control
	_expect(bubble != null, "Présentation · Maëlys prend la parole dans une bulle")
	if scene != null and bubble != null:
		await _settle()
		var safe := Rect2(0, NOTCH, root.size.x, root.size.y - NOTCH - HOME_INDICATOR)
		_expect(safe.encloses(bubble.get_global_rect()), "Présentation · la bulle respecte la zone sûre")
		var skip := _find_button(scene, "Passer")
		_expect(skip != null and skip.size.y * Ui.point_scale(skip) >= 44.0 and safe.encloses(skip.get_global_rect()),
			"Présentation · Passer respecte la zone sûre et mesure au moins 44 points")
		await _capture(screenshots, "1-maelys-academie-ii")
		_touch_at(Vector2(200, 320))
		_expect(game.heroes.arrival == scene and scene.hero_id == "vie", "Présentation · Liora suit Maëlys au toucher")
		await _capture(screenshots, "2-liora-academie-ii")
		_touch_at(Vector2(200, 320))
		_expect(game.heroes.arrival == scene and scene.hero_id == "givre", "Présentation · Nérée suit Liora au toucher")
		await _settle()
		var gallery := _find_button(scene, "Voir les héros")
		_expect(gallery != null and gallery.visible and safe.encloses(gallery.get_global_rect()),
			"Présentation · Voir les héros tient dans la zone sûre du dernier écran")
		if gallery != null:
			_touch_button(gallery)
		_expect(game.heroes.arrival == null and is_instance_valid(game.heroes._hero_gallery),
			"Présentation · Voir les héros ouvre la galerie")
	game.render(true)
	_expect(game.heroes.arrival == null, "Présentation · un rendu ne rejoue pas le déblocage")
	var training := Strategy.train_hero(game.world, "vie")
	_expect(training.has("due_at"), "Présentation · Liora commence sa formation après son déblocage")
	if training.has("due_at"):
		game.render(true)
		game._advance_world(int(training["due_at"]))
		game.render(true)
		_expect(Strategy.hero_status(game.world, "vie")["trained"] and game.heroes.arrival == null,
			"Présentation · la fin de formation ne répète pas la présentation de Liora")

	# La galerie reste ouverte en dessous pour examiner les déblocages sans lancer la quête d’Agathe.
	game.world.levels["academie"] = 3
	game.render(true)
	if is_instance_valid(game.heroes.arrival):
		game.heroes.arrival.close()
	_finish_academy_upgrade(game)
	scene = game.heroes.arrival
	_expect(scene != null and scene.hero_id == "silve", "Présentation · Silve ouvre le groupe de l’Académie IV")
	if scene != null:
		await _settle()
		var skip := _find_button(scene, "Passer")
		if skip != null:
			_touch_button(skip)
	game.render(true)
	_expect(game.heroes.arrival == null, "Présentation · Passer ferme le groupe entier")
	var saved := Store.new(folder).load_world(game.world.now)
	_expect(saved.strategy_data.get("hero_presentations", {}).has_all(["flamme", "vie", "givre", "silve", "aubin"]),
		"Présentation · les héros présentés ou passés sont sauvés dans la cité")

	HeroEvents.note_expedition_victory(game.world, "tour", game.world.now)
	game._advance_world(game.world.now + 1)
	game.render(true)
	scene = game.heroes.arrival
	_expect(scene != null and scene.hero_id == "bastien" and Strategy.hero_status(game.world, "bastien")["trained"],
		"Présentation · un exploit confirmé présente Bastien")
	if scene != null:
		await _capture(screenshots, "3-bastien-exploit")
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_expect(game.heroes.arrival == null, "Présentation · la mise en arrière-plan ferme immédiatement la scène")
	game.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_expect(game.heroes.arrival == null, "Présentation · la scène ne revient pas au premier plan")
	game.free()

	game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	_expect(game.heroes.arrival == null, "Présentation · une cité rechargée ne rejoue aucune présentation")
	game.free()
	var other_folder := _test_folder.path_join("autre-cite")
	_expect(Store.new(other_folder).save(city), "Présentation · deuxième cité à l’Académie I")
	game = Game.instantiate()
	game.save_folder = other_folder
	root.add_child(game)
	_finish_academy_upgrade(game)
	_expect(game.heroes.arrival != null and game.heroes.arrival.hero_id == "flamme",
		"Présentation · une autre cité peut encore accueillir Maëlys")
	game.free()
	root.content_scale_size = previous_canvas
	root.size = previous_size


func _finish_academy_upgrade(game: Control) -> void:
	_expect(game.world.start_upgrade("academie", true), "Présentation · chantier de l’Académie lancé")
	var job: Dictionary = game.world.construction_at("academie")
	if not job.is_empty():
		game._advance_world(int(job["end"]))
	game.render(true)


func _verify_valley_presentations(folder: String) -> void:
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	var client: Object = game._valley
	client.state = "connecting"
	client._profile = {"address": "vallee.local", "port": 18910, "seat": 1}
	var own := CityFixture.established(game.world.now)
	var atlas := Territory.new_map(own.now, true)
	var report := {"finished": [], "rivals": []}
	var neighbor := {"seat": 2, "level": 1}
	client._deliver(own.snapshot(), neighbor, atlas, report, {})
	neighbor["level"] = 2
	client._deliver(own.snapshot(), neighbor, atlas, report, {})
	_expect(game.heroes.arrival == null, "Présentation · la montée du voisin ne déclenche rien sur cet iPhone")
	own.levels["academie"] = 2
	client._deliver(own.snapshot(), neighbor, atlas, report, {})
	_expect(game.heroes.arrival != null and game.heroes.arrival.hero_id == "vie",
		"Présentation · l’instantané de la cité du joueur déclenche sa présentation")
	if is_instance_valid(game.heroes.arrival):
		_press(game.heroes.arrival, "Passer")
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	own.levels["academie"] = 3
	game.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	client._deliver(own.snapshot(), neighbor, atlas, report, {})
	_expect(game.heroes.arrival == null, "Présentation · le retour en vallée ne rejoue pas le déblocage survenu en arrière-plan")
	var saved := Store.new(folder).load_world(game.world.now)
	var cities: Dictionary = saved.strategy_data.get("hero_presentations_valley", {})
	_expect(cities.size() == 1 and cities.values()[0].has_all(["vie", "givre", "ombre"]),
		"Présentation · l’iPhone sauvegarde les héros passés et ceux débloqués en son absence")
	game.free()


## Retour de Kévin : les héros ne sont pas tous accessibles dès le début. En début de partie (Académie I),
## seuls les héros de niveau 1 sont en couleurs ; les autres sont grisés, avec cadenas et niveau requis,
## sans bouton de formation. Une montée de niveau de l’Académie colore les cartes débloquées.
func _verify_locked_heroes(folder: String, screenshot_dir: String) -> void:
	var city := CityFixture.established(int(Time.get_unix_time_from_system()))
	city.levels["academie"] = 1
	Strategy.ensure(city)
	city.strategy_data["heroes"] = {}
	city.strategy_data["selected_hero"] = ""
	for resource: String in ["bois", "herbes", "pierre", "cristaux"]:
		city.resources[resource] = 500.0
	_expect(Store.new(folder).save(city), "Verrou · sauvegarde en début de partie, Académie I")
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = PHONE
	root.content_scale_size = PHONE
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	game.simulated_safe_area = Rect2(Vector2(root.position) + Vector2(0, NOTCH),
		Vector2(PHONE.x, PHONE.y - NOTCH - HOME_INDICATOR))
	game._update_safe_area()
	_press_site(game, "academie")
	_press(game, "Héros")
	_press(game, "Ouvrir la galerie des héros")
	var gallery := game.find_child("GalerieHeros", true, false) as Gallery
	var scroll := game.find_child("DefilementHeros", true, false) as TouchScroll
	_expect(gallery != null and scroll != null, "Verrou · la galerie s’ouvre à l’Académie I")
	if gallery == null or scroll == null:
		game.free()
		root.content_scale_size = previous_canvas
		root.size = previous_size
		return
	await _settle()
	_expect_colours(gallery, 1, "Académie I")
	var cards := scroll.get_child(0) as Control
	_expect(cards.get_child(0).name in ["Heros_flamme", "Heros_runes"] and cards.get_child(1).name in ["Heros_flamme", "Heros_runes"],
		"Verrou · les héros disponibles ouvrent la galerie")
	_expect_gallery_order(gallery, cards)
	var liora := gallery.find_child("Heros_vie", true, false) as Button
	_expect(liora != null and _find_label(liora, "Académie niveau 2 requise") != null
		and _find_label(liora, "Liora Sèveclaire") != null and liora.find_child("Cadenas", true, false) != null
		and liora.accessibility_name.contains("Académie niveau 2 requise"),
		"Verrou · la carte grisée garde le nom, montre le cadenas et le niveau requis")
	var maelys := gallery.find_child("Heros_flamme", true, false) as Button
	_expect(maelys != null and _find_label(maelys, "Disponible · formation " + Gallery.Format.duration(Strategy.hero_status(game.world, "flamme")["seconds"])) != null
		and maelys.find_child("Cadenas", true, false) == null, "Verrou · la carte disponible annonce la formation")
	var constance := gallery.find_child("Heros_constance", true, false) as Button
	_expect(constance != null and constance.get_meta(&"hero_state") == "event"
		and _find_label(constance, "Rejoint l’Académie : " + HeroEvents.EVENTS["constance"]["short"]) != null
		and constance.find_child("Cadenas", true, false) != null
		and cards.get_child(cards.get_child_count() - 1).name in ["Heros_izel", "Heros_bastien", "Heros_ysee", "Heros_constance"],
		"Exploit · les héros d’événement ferment la galerie, grisés, avec leur indice")
	await _capture(screenshot_dir, "1-galerie-academie-1")

	# Fiche d’un héros verrouillé : grisée, citation et rôle, stats et capacité plus discrètes, sans formation.
	for id: String in Strategy.HEROES:
		if Strategy.joins_by_event(id) or int(Strategy.HEROES[id]["level"]) <= 1:
			continue
		var card := gallery.find_child("Heros_" + id, true, false) as Button
		if card == null:
			_expect(false, "Verrou · carte présente · " + id)
			continue
		card.pressed.emit()
		var first_name := String(Strategy.HEROES[id]["name"]).get_slice(" ", 0)
		_expect(_find_button(gallery, "Former " + first_name) == null and _buttons_from(gallery, "Former").is_empty(),
			"Verrou · aucune formation proposée sur la fiche verrouillée · " + id)
		_expect(_find_label(gallery, "Académie niveau %s requise pour former %s." % [Strategy.HEROES[id]["level"], first_name]) != null,
			"Verrou · le pied indique le niveau d’Académie à atteindre · " + id)
		var detail := scroll.get_child(0) as Control
		var banner := detail.find_child("Illustration_" + id, true, false) as Control
		var headline := detail.find_child("StatsPrincipales", true, false) as Control
		var hero: Dictionary = Catalog.HEROES[id]
		_expect(banner != null and is_equal_approx(banner.get("grey"), 1.0) and detail.find_child("Verrou", true, false) != null,
			"Verrou · l’illustration de la fiche est grisée, avec le cadenas · " + id)
		_expect(_find_label(gallery, "« %s »" % hero["chara_design"]["quote"]) != null
			and _find_label(gallery, "%s · %s" % [Catalog.FACTIONS[hero["faction"]]["name"], hero["role"]]) != null,
			"Verrou · la fiche garde la citation et le rôle · " + id)
		_expect(headline != null and headline.modulate.a < 1.0 and headline.modulate.a >= 0.5
			and _find_label(gallery, hero["active"]["name"]) != null,
			"Verrou · stats et capacité restent visibles, en plus discret · " + id)
		if id == "vie":
			await _capture(screenshot_dir, "2-fiche-verrouillee-liora")
		_press(gallery, "Retour")
	# Héros d’événement : grisés, indice de l’exploit et progression mesurable, jamais de « Former ».
	HeroEvents.note_caravan(game.world, game.world.now)
	HeroEvents.note_caravan(game.world, game.world.now)
	game.render(true)
	await process_frame
	for id: String in HeroEvents.EVENTS:
		var card := gallery.find_child("Heros_" + id, true, false) as Button
		if card == null:
			_expect(false, "Exploit · carte présente · " + id)
			continue
		_expect(card.get_meta(&"hero_state") == "event" and card.find_child("Cadenas", true, false) != null
			and is_equal_approx(Gallery.Portraits.grey_of(card.find_child("Portrait_" + id, true, false)), 1.0)
			and _find_label(card, "Rejoint l’Académie : " + HeroEvents.EVENTS[id]["short"]) != null,
			"Exploit · carte grisée avec l’indice · " + id)
		if id == "ysee":
			var line := card.find_child("ProgressionExploit", true, false) as Label
			_expect(line != null and line.text == "Caravanes sans perte : 2 / 10" and card.accessibility_name.contains("2 / 10")
				and card.size.y >= (Gallery.CARD_HEIGHT + 2 * Gallery.EVENT_LINE_HEIGHT) * 0.99 / Ui.point_scale(card),
				"Exploit · la carte d’Ysée montre la progression des caravanes")
		card.pressed.emit()
		var first_name := String(Strategy.HEROES[id]["name"]).get_slice(" ", 0)
		var page := scroll.get_child(0) as Control
		_expect(_buttons_from(gallery, "Former").is_empty() and gallery.find_child("ExploitAttendu", true, false) != null
			and _find_label(gallery, "Rejoint l’Académie : " + HeroEvents.EVENTS[id]["hint"]) != null
			and page.find_child("Verrou", true, false) != null
			and is_equal_approx(page.find_child("Illustration_" + id, true, false).get("grey"), 1.0),
			"Exploit · fiche grisée, indice complet, sans formation · " + first_name)
		if id == "ysee":
			_expect(_find_label(gallery, "Caravanes sans perte : 2 / 10") != null, "Exploit · la fiche d’Ysée montre la progression")
			await _capture(screenshot_dir, "2b-fiche-exploit-ysee")
		_press(gallery, "Retour")
	maelys = gallery.find_child("Heros_flamme", true, false) as Button
	maelys.pressed.emit()
	var detail := scroll.get_child(0) as Control
	_expect(_find_button(gallery, "Former Maëlys") != null and detail.find_child("Verrou", true, false) == null
		and is_equal_approx(detail.find_child("Illustration_flamme", true, false).get("grey"), 0.0)
		and _find_label(gallery, "Durée") != null, "Disponible · la fiche en couleurs propose la formation avec coût et durée")
	await _capture(screenshot_dir, "3-fiche-disponible-maelys")
	_press(gallery, "Former Maëlys")
	_press(gallery, "Retour")
	await _settle()
	maelys = gallery.find_child("Heros_flamme", true, false) as Button
	_expect(maelys != null and maelys.get_meta(&"hero_state") == "training" and _find_label(maelys, "Formation en cours") != null
		and is_equal_approx(Gallery.Portraits.grey_of(maelys.find_child("Portrait_flamme", true, false)), 0.0),
		"En formation · la carte en couleurs porte le badge « Formation en cours »")

	# Académie III pendant la session : les cartes débloquées passent aux couleurs, avec mouvement.
	Ui.Motion.set_reduce_motion_reader(func() -> bool: return false)
	Ui.Motion.set_system_preference_reader(func() -> int: return 0)
	game.world.levels["academie"] = 3
	# En jeu, le chantier de l’Académie III et le début de la quête d’Agathe arrivent au même rendu.
	StoryQuests.advance(game.world)
	game.render(true)
	await process_frame
	# Agathe se mérite par une quête (story_quests.gd) : elle reste grisée à l’Académie III.
	var fresh := ["vie", "givre", "ombre"]
	var unlocked: Array[String] = gallery.unlocked_now.duplicate()
	unlocked.sort()
	fresh.sort()
	_expect(unlocked == fresh, "Académie III · les trois héros débloqués passent aux couleurs, pas ceux d’un exploit ou d’une quête (%s)" % ", ".join(unlocked))
	var liora_card := gallery.find_child("Heros_vie", true, false) as Button
	var liora_portrait := liora_card.find_child("Portrait_vie", true, false) as Control
	_expect(liora_card.get_meta(&"hero_unlock_motion") == true and Gallery.Portraits.grey_of(liora_portrait) > 0.0,
		"Académie III · la carte de Liora part du gris, avec une courte pulsation")
	await create_timer(Gallery.UNLOCK_SECONDS + 0.2).timeout
	_expect(is_equal_approx(Gallery.Portraits.grey_of(liora_portrait), 0.0) and liora_portrait.scale.is_equal_approx(Vector2.ONE),
		"Académie III · la transition se termine en couleurs, à sa taille")
	_expect_colours(gallery, 3, "Académie III")
	_expect_gallery_order(gallery, scroll.get_child(0))
	if is_instance_valid(game.heroes.arrival):
		_press(game.heroes.arrival, "Passer")
	await _capture(screenshot_dir, "4-galerie-academie-3")

	# Académie IV avec « Réduire les animations » : fondu seul, sans pulsation.
	Ui.Motion.set_reduce_motion_reader(func() -> bool: return true)
	game.world.levels["academie"] = 4
	game.render(true)
	await process_frame
	await process_frame
	var silve := gallery.find_child("Heros_silve", true, false) as Button
	var silve_portrait := silve.find_child("Portrait_silve", true, false) as Control
	_expect("silve" in gallery.unlocked_now and "aubin" in gallery.unlocked_now and silve.get_meta(&"hero_unlock_motion") == false
		and Gallery.Portraits.grey_of(silve_portrait) > 0.0 and silve_portrait.scale == Vector2.ONE,
		"Académie IV réduite · le passage aux couleurs est un fondu, sans pulsation")
	await create_timer(Gallery.UNLOCK_SECONDS_REDUCED + 0.2).timeout
	_expect(is_equal_approx(Gallery.Portraits.grey_of(silve_portrait), 0.0) and silve_portrait.scale == Vector2.ONE,
		"Académie IV réduite · le fondu se termine en couleurs")
	_expect_colours(gallery, 4, "Académie IV")
	if is_instance_valid(game.heroes.arrival):
		_press(game.heroes.arrival, "Passer")
	game.render(true)
	_expect(gallery.unlocked_now.is_empty(), "Académie IV · un nouvel affichage ne rejoue pas la transition")
	Ui.Motion.set_reduce_motion_reader(Callable())
	Ui.Motion.set_system_preference_reader(Callable())
	game.free()
	root.content_scale_size = previous_canvas
	root.size = previous_size


## Les héros dont le niveau requis est atteint sont en couleurs ; les autres grisés, avec cadenas.
func _expect_colours(gallery: Control, academy: int, step: String) -> void:
	for id: String in Catalog.HEROES:
		var card := gallery.find_child("Heros_" + id, true, false) as Button
		var portrait := card.find_child("Portrait_" + id, true, false) if card != null else null
		var unlocked := Strategy.HEROES.has(id) and not Strategy.joins_by_event(id) \
			and int(Strategy.HEROES[id]["level"]) <= academy
		var grey := Gallery.Portraits.grey_of(portrait) if portrait != null else -1.0
		var state: String = card.get_meta(&"hero_state", "") if card != null else ""
		_expect(card != null and (is_equal_approx(grey, 0.0) if unlocked else is_equal_approx(grey, 1.0))
			and (state in ["available", "training", "trained"]) == unlocked
			and (card.find_child("Cadenas", true, false) == null) == unlocked
			and _buttons_from(card, "Former").is_empty(),
			"%s · %s %s, sans bouton de formation sur la carte" % [step, id, "en couleurs" if unlocked else "grisé"])


## Ordre : formés et en formation, disponibles, puis verrouillés par niveau requis croissant.
func _expect_gallery_order(gallery: Control, cards: Control) -> void:
	var previous := -1
	var ordered := true
	for card in cards.get_children():
		var id := String(card.name).trim_prefix("Heros_")
		var state: String = card.get_meta(&"hero_state", "")
		var rank: int = Gallery.STATE_ORDER.find(state) * 10
		if state == "locked":
			rank += int(Strategy.HEROES[id]["level"])
		ordered = ordered and rank >= previous
		previous = rank
	_expect(ordered and cards.get_child_count() == Catalog.HEROES.size(),
		"Verrou · ordre : formés, disponibles, puis verrouillés par niveau requis")


func _buttons_from(node: Node, prefix: String) -> Array[Button]:
	var found: Array[Button] = []
	for child in node.get_children():
		if child is Button and child.is_visible_in_tree() and child.text.begins_with(prefix):
			found.append(child)
		found.append_array(_buttons_from(child, prefix))
	return found


func _verify_hero_gallery(folder: String, screenshot_dir: String) -> void:
	var city := CityFixture.established(int(Time.get_unix_time_from_system()))
	city.levels["academie"] = 2
	Strategy.ensure(city)
	city.strategy_data["heroes"] = {"flamme": true, "runes": true}
	city.strategy_data["selected_hero"] = "flamme"
	city.strategy_data["units"] = {"garde": 3}
	var liora_price: Dictionary = Strategy.HEROES["vie"]["cost"]
	for good: String in liora_price:
		city.resources[good] = float(city.resources[good]) + float(liora_price[good])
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
			_expect(_find_label(academy_gallery, "Rejoint l’Académie : " + HeroEvents.EVENTS["constance"]["hint"]) != null
				and _find_button(academy_gallery, "Choisir Constance") == null
				and _buttons_from(academy_gallery, "Former").is_empty(),
				"Le catalogue présente aussi les héros d’un exploit, sans formation")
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
				"Recharge complète · 4 tours", "Équipement", "Aucun artefact compatible dans la réserve.",
				"Brille avec : " + Gallery.favored_summary("runes"),
				"200 gardes menés par Orren battent jusqu’à %d gardes, soit +%d %% d’effectifs." % [
					10 * Gallery.worth("runes", "garde"), roundi(5.0 * (Gallery.worth("runes", "garde") - 20))]]:
				_expect(_find_label(gallery, caption) != null, "La fiche présente « %s »" % caption)
			_expect(_find_label_containing(gallery, "Bouclier 6 → 7,5 (+1,5)") != null,
				"L’armée type montre le bouclier gravé des gardes (+25 %)")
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


## Retour iPhone : la galerie et la fiche défilent d’un doigt partout, avec inertie ; Attaque et Défense
## sont en tête de fiche et sur chaque carte. Vrais événements tactiles (InputEventScreenTouch/ScreenDrag
## passés par Input, avec leur double souris émulé comme sur l’appareil), en 430 × 932 et marges sûres.
func _verify_touch_scrolling(folder: String, screenshot_dir: String) -> void:
	var city := CityFixture.established(int(Time.get_unix_time_from_system()))
	city.levels["academie"] = 2
	Strategy.ensure(city)
	city.strategy_data["heroes"] = {"flamme": true, "runes": true}
	city.strategy_data["selected_hero"] = "flamme"
	_expect(Store.new(folder).save(city), "Défilement · sauvegarde avec deux héros formés")
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = PHONE
	root.content_scale_size = PHONE
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	game.simulated_safe_area = Rect2(Vector2(root.position) + Vector2(0, NOTCH),
		Vector2(PHONE.x, PHONE.y - NOTCH - HOME_INDICATOR))
	game._update_safe_area()
	var safe := Rect2(0, NOTCH, PHONE.x, PHONE.y - NOTCH - HOME_INDICATOR)
	_press_site(game, "academie")
	_press(game, "Héros")
	_press(game, "Ouvrir la galerie des héros")
	var gallery := game.find_child("GalerieHeros", true, false) as Control
	var scroll := game.find_child("DefilementHeros", true, false) as TouchScroll
	_expect(gallery != null and scroll != null, "Défilement · la galerie s’ouvre sur un défilement tactile")
	if gallery == null or scroll == null:
		game.free()
		root.content_scale_size = previous_canvas
		root.size = previous_size
		return
	await _settle()
	_expect(safe.encloses(gallery.get_global_rect().grow_individual(0, -NOTCH, 0, -HOME_INDICATOR))
		and safe.encloses(scroll.get_global_rect()), "Défilement · la galerie respecte les marges sûres 430 × 932")
	_expect(_stoppers(scroll).is_empty(), "Défilement · aucun Control de la galerie n’arrête le glisser : %s"
		% ", ".join(_stoppers(scroll)))

	# Chaque carte montre l’attaque et la défense que le combat calcule pour la troupe type menée.
	for id: String in Catalog.HEROES:
		var expected := _engine_averages(id)
		var shown := Gallery.troop_stats(id)
		_expect(is_equal_approx(shown["attack"], expected["attack"]) and is_equal_approx(shown["defense"], expected["defense"]),
			"Défilement · les stats affichées sont celles du moteur de combat · " + id)
		var figures := gallery.find_child("Stats_" + id, true, false) as Control
		var attack := figures.get_node_or_null("Stat_attack/Valeur") as Label if figures != null else null
		var defense := figures.get_node_or_null("Stat_defense/Valeur") as Label if figures != null else null
		_expect(attack != null and defense != null and attack.is_visible_in_tree()
			and attack.text == Gallery.short_number(expected["attack"]) and defense.text == Gallery.short_number(expected["defense"])
			and figures.get_node("Stat_attack/Icone_attack").texture != null,
			"Défilement · la carte montre Attaque et Défense avec leur icône · " + id)
		var card := gallery.find_child("Heros_" + id, true, false) as Button
		if card != null and figures != null:
			_expect(card.get_global_rect().encloses(figures.get_global_rect()) and card.accessibility_name.contains("Attaque ")
				and card.accessibility_name.contains("Défense "), "Défilement · les chiffres tiennent dans la carte · " + id)
	await _capture(screenshot_dir, "1-galerie-heros")

	# Un glisser commencé sur une vignette fait défiler la galerie, sans ouvrir la fiche.
	var card := gallery.find_child("Heros_givre", true, false) as Button
	var opened: Array[String] = []
	gallery.hero_opened.connect(func(id: String) -> void: opened.append(id))
	var start := scroll.scroll_vertical
	var from := card.get_global_rect().get_center()
	await _swipe(from, from + Vector2(0, -260))
	var after_drag := scroll.scroll_vertical
	_expect(after_drag >= start + 200, "Défilement · un glisser parti d’une vignette fait défiler la galerie (%d → %d)"
		% [start, after_drag])
	_expect(opened.is_empty() and _find_label(gallery, "Galerie des héros") != null
		and gallery.find_child("StatsPrincipales", true, false) == null,
		"Défilement · le glisser n’ouvre pas la fiche du héros touché")
	_expect(scroll.is_gliding() or after_drag >= _scroll_limit(scroll), "Défilement · le lâcher lance l’inertie")
	await _glide_end(scroll)
	_expect(scroll.scroll_vertical >= after_drag, "Défilement · l’inertie prolonge le geste")
	# Le défilement revient vers le haut, en partant d’un bouton de la carte.
	var top_card := _visible_card(gallery, scroll)
	if top_card != null:
		var back_from := top_card.get_global_rect().get_center()
		var before_back := scroll.scroll_vertical
		await _swipe(back_from, back_from + Vector2(0, 200))
		await _glide_end(scroll)
		_expect(scroll.scroll_vertical < before_back and opened.is_empty(),
			"Défilement · le glisser vers le bas remonte la galerie sans clic")
	# Le focus du clavier ou de l’accessibilité amène toujours la carte visée à l’écran.
	scroll.scroll_vertical = 0
	await _settle()
	var last_card := gallery.find_child("Heros_ysee", true, false) as Button
	last_card.grab_focus()
	await _settle()
	_expect(scroll.scroll_vertical > 0 and scroll.get_global_rect().grow(1).encloses(last_card.get_global_rect()),
		"Défilement · le focus clavier fait défiler jusqu’à la carte")
	last_card.release_focus()
	# Un glisser court lâché sur la même vignette (le contenu suit le doigt) n’est pas un clic.
	scroll.scroll_vertical = 0
	await _settle()
	var short_card := gallery.find_child("Heros_runes", true, false) as Button
	var short_from := short_card.get_global_rect().get_center()
	await _swipe(short_from, short_from + Vector2(0, -30))
	_expect(short_card.get_global_rect().has_point(short_from + Vector2(0, -30)) and scroll.scroll_vertical > 10
		and opened.is_empty(), "Défilement · un glisser de 30 points lâché sur la vignette fait défiler sans ouvrir la fiche")
	await _glide_end(scroll)
	# Un toucher qui bouge à peine reste un clic : il ouvre la fiche.
	scroll.scroll_vertical = 0
	await _settle()
	var flamme := gallery.find_child("Heros_flamme", true, false) as Button
	var tap := flamme.get_global_rect().get_center()
	_touch(0, tap, true)
	_drag(0, tap + Vector2(3, 4), Vector2(3, 4))
	_touch(0, tap + Vector2(3, 4), false)
	_expect(opened == ["flamme"], "Défilement · un toucher immobile (moins de 7 points) ouvre la fiche")
	await _settle()

	# La fiche : Attaque et Défense en tête, juste sous le bandeau, en gros chiffres.
	var detail := scroll.get_child(0) as Control
	var headline := detail.find_child("StatsPrincipales", false, false) as Control
	var led := Gallery.troop_stats("flamme")
	_expect(headline != null and detail.get_child(0).name == "Illustration_flamme" and detail.get_child(1) == headline,
		"Fiche · les stats principales suivent immédiatement le bandeau")
	if headline != null:
		var attack_tile := headline.find_child("Stat_attack", true, false) as Control
		var defense_tile := headline.find_child("Stat_defense", true, false) as Control
		var attack := attack_tile.find_child("Valeur", true, false) as Label if attack_tile != null else null
		var defense := defense_tile.find_child("Valeur", true, false) as Label if defense_tile != null else null
		var minor := headline.find_child("StatsSecondaires", true, false) as Label
		_expect(attack != null and defense != null and _find_label(attack_tile, "Attaque") != null
			and _find_label(defense_tile, "Défense") != null and attack.text == Gallery.short_number(led["attack"])
			and defense.text == Gallery.short_number(led["defense"]), "Fiche · Attaque et Défense portent leurs valeurs")
		_expect(attack != null and scroll.get_global_rect().encloses(attack_tile.get_global_rect())
			and scroll.get_global_rect().encloses(defense_tile.get_global_rect()),
			"Fiche · Attaque et Défense sont visibles en haut de la fiche, sans défiler")
		_expect(attack != null and minor != null and attack.get_theme_font_size("font_size")
			>= 2 * minor.get_theme_font_size("font_size") and attack_tile.find_child("Icone_attack", true, false) != null
			and defense_tile.find_child("Icone_defense", true, false) != null,
			"Fiche · gros chiffres et icônes pour Attaque et Défense")
		_expect(minor != null and minor.text.contains("Bouclier ") and minor.text.contains("Initiative ")
			and minor.text.contains("Vie " + Gallery.short_number(led["hp"])) and not minor.text.contains("Attaque"),
			"Fiche · les autres stats, dont la vie calculée, suivent en plus petit")
		_expect(_find_label(headline, "+%s avec Maëlys" % Gallery.short_number(led["attack"] - Gallery.troop_stats("flamme", false)["attack"])) != null,
			"Fiche · l’apport du héros à l’attaque est indiqué")
	await _capture(screenshot_dir, "2-fiche-heros-flamme")

	# La fiche défile jusqu’en bas, chaque glisser partant du contenu (bandeau, citation, textes).
	_expect(_stoppers(scroll).is_empty(), "Fiche · aucun Control de la fiche n’arrête le glisser : %s"
		% ", ".join(_stoppers(scroll)))
	var banner := detail.get_child(0) as Control
	var limit := _scroll_limit(scroll)
	var first := banner.get_global_rect().get_center()
	await _swipe(first, first + Vector2(0, -240))
	_expect(scroll.scroll_vertical > 150, "Fiche · un glisser parti de l’illustration fait défiler la fiche")
	await _glide_end(scroll)
	var swipes := 0
	while scroll.scroll_vertical < limit and swipes < 12:
		var middle := scroll.get_global_rect().get_center()
		await _swipe(middle + Vector2(0, 150), middle + Vector2(0, -150))
		await _glide_end(scroll)
		swipes += 1
	var equipment := _find_label(gallery, "Équipement")
	_expect(limit > 300 and scroll.scroll_vertical >= limit and equipment != null
		and scroll.get_global_rect().encloses(equipment.get_global_rect()),
		"Fiche · la fiche défile d’un doigt jusqu’à sa dernière section (%d / %d)" % [scroll.scroll_vertical, limit])
	var footer := _find_label(gallery, Strategy.hero_status(game.world, "flamme")["message"])
	_expect(footer != null and safe.encloses(footer.get_global_rect()) and safe.encloses(scroll.get_global_rect()),
		"Fiche · le pied reste au-dessus de la barre d’accueil")
	_expect(_find_label(gallery, "Maëlys Braisevive") != null and opened == ["flamme"],
		"Fiche · les glissers n’ont déclenché aucune action")
	await _capture(screenshot_dir, "3-fiche-heros-bas")
	game.free()
	root.content_scale_size = previous_canvas
	root.size = previous_size


## Règles du 2026-12-05 : niveau, barre d’XP et insigne de rang sur la carte et la fiche, apport actuel et
## au prochain niveau, étude à l’Académie (mettre à l’étude, rappeler), bandeau au passage de niveau et
## scène d’arrivée au passage de rang, en fondu seul avec « Réduire les animations ».
func _verify_hero_levels(folder: String, screenshot_dir: String) -> void:
	var now := int(Time.get_unix_time_from_system())
	var city := CityFixture.established(now)
	city.levels["academie"] = 2
	Strategy.ensure(city)
	city.strategy_data["heroes"] = {"flamme": true, "runes": true, "vie": true}
	city.strategy_data["selected_hero"] = "flamme"
	Strategy.ensure(city)
	city.strategy_data[Strategy.PROGRESS_KEY]["flamme"]["xp"] = Progress.xp_for(7) + 21
	city.strategy_data[Strategy.PROGRESS_KEY]["runes"]["xp"] = Progress.xp_for(4) + 30
	city.strategy_data[Strategy.STUDY_KEY] = {"runes": now - 3600}
	Strategy.ensure(city)
	_expect(Store.new(folder).save(city), "Niveaux · sauvegarde avec un chef de niveau 7 et Orren à l’étude")
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = PHONE
	root.content_scale_size = PHONE
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	game.simulated_safe_area = Rect2(Vector2(root.position) + Vector2(0, NOTCH),
		Vector2(PHONE.x, PHONE.y - NOTCH - HOME_INDICATOR))
	game._update_safe_area()
	var safe := Rect2(0, NOTCH, PHONE.x, PHONE.y - NOTCH - HOME_INDICATOR)
	_press_site(game, "academie")
	_press(game, "Héros")
	_press(game, "Ouvrir la galerie des héros")
	var gallery := game.find_child("GalerieHeros", true, false) as Gallery
	var scroll := game.find_child("DefilementHeros", true, false) as TouchScroll
	_expect(gallery != null and scroll != null, "Niveaux · la galerie s’ouvre")
	if gallery == null or scroll == null:
		game.free()
		root.content_scale_size = previous_canvas
		root.size = previous_size
		return
	await _settle()
	# Cartes : niveau, rang et barre d’XP des héros formés ; rien pour les héros à former.
	var flamme := gallery.find_child("Heros_flamme", true, false) as Button
	var runes := gallery.find_child("Heros_runes", true, false) as Button
	var badge := flamme.find_child("InsigneRang", true, false) as Control if flamme != null else null
	var bar := flamme.find_child("BarreXP", true, false) as ProgressBar if flamme != null else null
	_expect(_find_label(flamme, "Niv. 7 · Dans la troupe") != null and badge != null and badge.is_visible_in_tree()
		and _find_label(badge, "I") != null and bar != null and bar.is_visible_in_tree()
		and absf(bar.value / bar.max_value - Strategy.hero_progress(game.world, "flamme")["ratio"]) < 0.002
		and flamme.accessibility_name.contains("Niveau 7") and flamme.accessibility_name.contains("Rang I"),
		"Niveaux · la carte de Maëlys montre son niveau, son rang I et sa barre d’XP")
	_expect(runes != null and _find_label(runes, "Niv. 4 · À l’étude") != null
		and not (runes.find_child("InsigneRang", true, false) as Control).visible
		and runes.accessibility_name.contains("À l’étude"), "Niveaux · la carte d’Orren le montre à l’étude, sans rang")
	_expect(gallery.find_child("Heros_ombre", true, false).find_child("BarreXP", true, false) == null,
		"Niveaux · un héros à former n’a pas de barre d’XP")
	_expect(flamme.get_global_rect().encloses(bar.get_global_rect()) and flamme.get_global_rect().encloses(badge.get_global_rect()),
		"Niveaux · l’insigne et la barre tiennent dans la carte")
	await _capture(screenshot_dir, "1-galerie-niveaux")

	# Fiche : progression, renfort de la passive et de l’active, apport actuel et au prochain niveau.
	flamme.pressed.emit()
	await _settle()
	var block := gallery.find_child("Progression", true, false) as Control
	var detail := scroll.get_child(0) as Control
	_expect(block != null and detail.get_child(1).name == "StatsPrincipales" and detail.get_child(2) == block,
		"Niveaux · la progression suit les stats principales de la fiche")
	if block != null:
		var info := Strategy.hero_progress(game.world, "flamme")
		_expect(_find_label(block, "Niveau 7 · Rang I") != null
			and _find_label(block, "%d / %d XP vers le niveau 8" % [info["into"], info["needed"]]) != null
			and _find_label(block, "Rang II au niveau 10") != null and _find_label_containing(block, "Passive +") != null,
			"Niveaux · la fiche donne le niveau, le rang, l’XP restante et le renfort des effets")
		var now_worth := Gallery.worth("flamme", "garde", Gallery.WORTH_TROOP, 7)
		var next_worth := Gallery.worth("flamme", "garde", Gallery.WORTH_TROOP, 8)
		_expect(_find_label_containing(gallery, "battent jusqu’à %d gardes" % (10 * now_worth)) != null
			and _find_label_containing(gallery, "Au niveau 8 : jusqu’à %d gardes" % (10 * next_worth)) != null,
			"Niveaux · la fiche chiffre l’apport actuel et celui du prochain niveau")
		var active := _find_label_containing(gallery, "de l’attaque de la troupe en plus") as Label
		_expect(active != null and active.text.contains("%d" % roundi(Progress.scaled_effect(
			Catalog.HEROES["flamme"]["active"]["effect"], 7)["percent"])), "Niveaux · l’active affichée est celle du niveau 7")
		scroll.ensure_control_visible(block)
		await _settle()
	var study_button := gallery.find_child("Ordre_study_hero", true, false) as Button
	_expect(study_button != null and study_button.disabled and _find_label(gallery, "Orren occupe déjà la salle d’étude.") != null,
		"Niveaux · la salle d’étude occupée par Orren empêche d’y envoyer Maëlys")
	await _capture(screenshot_dir, "2-fiche-xp")

	# Passage de niveau après une bataille : petit bandeau, sans scène.
	# Armées de masse (P2) : 240 soldats adverses, comme 24 combattants avant.
	Strategy.award_battle_xp(game.world, "flamme", "victory", 240,
		game.world.now)
	_expect(Strategy.hero_level(game.world, "flamme") == 8, "Niveaux · la bataille fait passer Maëlys au niveau 8")
	game.render(true)
	await process_frame
	var ribbon := game.find_child("PassageNiveau", true, false) as Control
	_expect(game.heroes.last_level_announce == "Niveau 8. Maëlys Braisevive gagne en expérience"
		and (ribbon == null or ribbon.accessibility_name == game.heroes.last_level_announce) and not is_instance_valid(game.heroes.arrival),
		"Niveaux · un passage de niveau s’annonce par un petit bandeau")
	await _capture(screenshot_dir, "3-passage-niveau")

	# Passage de rang : la scène d’arrivée revient avec l’insigne du rang.
	Strategy.gain_xp(game.world, "flamme", Progress.xp_for(10) - Strategy.hero_xp(game.world, "flamme"), game.world.now)
	game.render(true)
	await process_frame
	var scene = game.heroes.arrival
	_expect(scene != null and scene.rank == 2 and scene.name == "PassageRang"
		and _find_label(scene, "Rang II atteint · niveau 10") != null and scene.find_child("InsigneRang", true, false) != null
		and scene.root.accessibility_name.contains("rang II"), "Niveaux · le rang II est salué par la scène d’arrivée")
	if not screenshot_dir.is_empty():
		await create_timer(1.2).timeout
	await _capture(screenshot_dir, "4-passage-rang")
	if scene != null:
		scene.close()
		await create_timer(0.4).timeout
	# « Réduire les animations » : la scène de rang apparaît en fondu, sans zoom.
	Ui.Motion.set_reduce_motion_reader(func() -> bool: return true)
	Strategy.gain_xp(game.world, "flamme", Progress.xp_for(15) - Strategy.hero_xp(game.world, "flamme"), game.world.now)
	game.render(true)
	await process_frame
	scene = game.heroes.arrival
	_expect(scene != null and scene.rank == 3 and is_equal_approx(scene.picture.zoom, 1.0),
		"Niveaux · avec « Réduire les animations », la scène de rang reste immobile")
	if scene != null:
		scene.close()
		await create_timer(0.4).timeout
	Ui.Motion.set_reduce_motion_reader(Callable())

	# Héros à l’étude : rappel depuis la fiche, puis remise à l’étude.
	gallery.back_requested.emit()
	await _settle()
	(gallery.find_child("Heros_runes", true, false) as Button).pressed.emit()
	await _settle()
	var study_block := gallery.find_child("Progression", true, false) as Control
	if study_block != null:
		scroll.ensure_control_visible(study_block)
		await _settle()
	var note := gallery.find_child("Etude", true, false) as Label
	_expect(note != null and note.text.begins_with("À l’étude à l’Académie") and note.text.contains("rang I dans"),
		"Niveaux · la fiche d’Orren donne l’échéance de son prochain niveau et de son rang")
	var recall := gallery.find_child("Ordre_recall_hero", true, false) as Button
	_expect(recall != null and not recall.disabled and recall.text == "Rappeler Orren" and safe.encloses(recall.get_global_rect()),
		"Niveaux · le bouton Rappeler est accessible dans la fiche")
	await _capture(screenshot_dir, "5-heros-etude")
	if recall != null:
		recall.pressed.emit()
		await _settle()
	_expect(not Strategy.is_studying(game.world, "runes"), "Niveaux · Rappeler sort Orren de la salle d’étude")
	var again := gallery.find_child("Ordre_study_hero", true, false) as Button
	_expect(again != null and not again.disabled, "Niveaux · Orren rappelé peut retourner à l’étude")
	if again != null:
		again.pressed.emit()
		await _settle()
	_expect(Strategy.is_studying(game.world, "runes"), "Niveaux · Mettre à l’étude renvoie Orren à l’Académie")
	game.free()
	root.content_scale_size = previous_canvas
	root.size = previous_size


func _engine_averages(id: String) -> Dictionary:
	var army := {}
	for unit_id: String in Catalog.UNITS:
		if Catalog.UNITS[unit_id]["faction"] == Catalog.HEROES[id]["faction"]:
			army[unit_id] = 1
	var state := Battle.begin({"units": army, "context": {"hero": id}}, {"units": {}})
	var profile: Dictionary = Battle._profile(state["forces"]["attacker"])
	# Le combat additionne les attaques et fait la moyenne des défenses.
	return {"attack": profile["attack"] / profile["count"], "defense": profile["defense"]}


func _stoppers(scroll: Control) -> PackedStringArray:
	var found := PackedStringArray()
	var pending: Array[Node] = [scroll.get_child(0)]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node is Control and node.mouse_filter == Control.MOUSE_FILTER_STOP:
			found.append(String(node.name))
		pending.append_array(node.get_children())
	return found


func _visible_card(gallery: Control, scroll: Control) -> Button:
	for id: String in Catalog.HEROES:
		var card := gallery.find_child("Heros_" + id, true, false) as Button
		if card != null and scroll.get_global_rect().encloses(card.get_global_rect()):
			return card
	return null


func _scroll_limit(scroll: ScrollContainer) -> int:
	var bar := scroll.get_v_scroll_bar()
	return int(bar.max_value - bar.page)


## Glisser d’un doigt, en douze pas d’une image chacun, puis lâcher en mouvement.
func _swipe(from: Vector2, to: Vector2) -> void:
	_touch(0, from, true)
	await process_frame
	var previous := from
	for step in range(1, 13):
		var point := from.lerp(to, step / 12.0)
		_drag(0, point, point - previous)
		previous = point
		await process_frame
	_touch(0, to, false)


func _glide_end(scroll: TouchScroll) -> void:
	var frames := 0
	while scroll.is_gliding() and frames < 240:
		await process_frame
		frames += 1


func _settle() -> void:
	for _frame in 3:
		await process_frame


func _touch(finger: int, at: Vector2, down: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = finger
	touch.pressed = down
	touch.position = root.get_final_transform() * at
	touch.window_id = root.get_window_id()
	Input.parse_input_event(touch)
	Input.flush_buffered_events()


func _drag(finger: int, at: Vector2, relative: Vector2) -> void:
	var drag := InputEventScreenDrag.new()
	drag.index = finger
	drag.position = root.get_final_transform() * at
	drag.relative = relative
	drag.window_id = root.get_window_id()
	Input.parse_input_event(drag)
	Input.flush_buffered_events()


func _find_label_containing(node: Node, part: String) -> Label:
	for child in node.get_children():
		if child is Label and part in child.text and child.is_visible_in_tree():
			return child
		var result := _find_label_containing(child, part)
		if result != null:
			return result
	return null


## Héros d’événement (hero_events.gd) : galerie grisée avec indices et progression, fièvre d’un bourg avec
## l’envoi d’herbes, puis la scène d’arrivée d’Izel. Captures 430 × 932 (heros_evenements_capture.gd).
func _verify_event_heroes(folder: String, screenshot_dir: String) -> void:
	var geography := Map.new_games
	Map.new_games = Map.HISTORIC
	var now := int(Time.get_unix_time_from_system())
	var city := CityFixture.established(now)
	city.levels["academie"] = 3
	Strategy.ensure(city)
	city.strategy_data["heroes"] = {"flamme": true}
	city.strategy_data["selected_hero"] = "flamme"
	Strategy.ensure(city)
	city.resources["herbes"] = 150.0
	city.resources["vivres"] = 100_000.0
	var atlas := Territory.map_state(city)
	atlas["cities"][BOURG] = {"name": "Bourg du Gué", "seat": "1", "population": 12_000, "food": 120_000.0,
		"specialty": "vivres", "hungry": false}
	atlas["tiles"][BOURG] = {"city": BOURG, "building": "prevot", "level": 1}
	for i in 6:
		HeroEvents.note_caravan(city, now)
	# Fièvre déclarée il y a une heure dans le Bourg du Gué (programmée, puis inscrite pour le bilan d’absence).
	city.strategy_data[HeroEvents.KEY]["fever"] = {"status": "scheduled", "city": BOURG, "name": "",
		"at": now - 3600, "deadline": now - 3600 + HeroEvents.FEVER_SECONDS, "attempt": 0}
	var events := HeroEvents.advance(city, atlas, "1")
	_expect(events.size() == 1 and events[0]["title"] == "Fièvre · Bourg du Gué", "Exploit · la fièvre est déclarée")
	_expect(Store.new(folder).save(city), "Exploit · sauvegarde avec une fièvre et six caravanes")
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = PHONE
	root.content_scale_size = PHONE
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	game.simulated_safe_area = Rect2(Vector2(root.position) + Vector2(0, NOTCH),
		Vector2(PHONE.x, PHONE.y - NOTCH - HOME_INDICATOR))
	game._update_safe_area()
	_press_site(game, "academie")
	_press(game, "Héros")
	_press(game, "Ouvrir la galerie des héros")
	var gallery := game.find_child("GalerieHeros", true, false) as Gallery
	var scroll := game.find_child("DefilementHeros", true, false) as TouchScroll
	_expect(gallery != null and scroll != null, "Exploit · la galerie s’ouvre")
	if gallery == null or scroll == null:
		game.free()
		Map.new_games = geography
		root.content_scale_size = previous_canvas
		root.size = previous_size
		return
	await _settle()
	var izel := gallery.find_child("Heros_izel", true, false) as Button
	var ysee := gallery.find_child("Heros_ysee", true, false) as Button
	var izel_line := izel.find_child("ProgressionExploit", true, false) as Label if izel != null else null
	_expect(izel_line != null and izel_line.text.begins_with("Fièvre en cours · encore ")
		and izel.get_global_rect().encloses(izel_line.get_global_rect().grow(-0.5))
		and _find_label(ysee, "Caravanes sans perte : 6 / 10") != null,
		"Exploit · la galerie montre la fièvre en cours pour Izel et les caravanes d’Ysée")
	for id: String in HeroEvents.EVENTS:
		var card := gallery.find_child("Heros_" + id, true, false) as Button
		var state := card.find_child("Etat", true, false) as Label if card != null else null
		_expect(state != null and state.text == "Rejoint l’Académie : " + HeroEvents.EVENTS[id]["short"]
			and card.get_global_rect().encloses(state.get_global_rect().grow(-0.5)),
			"Exploit · l’indice tient dans la carte · " + id)
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	await _settle()
	await _capture(screenshot_dir, "1-galerie-indices")
	ysee.pressed.emit()
	await _settle()
	_expect(_find_label(gallery, "Rejoint l’Académie : " + HeroEvents.EVENTS["ysee"]["hint"]) != null
		and gallery.find_child("ExploitAttendu", true, false) != null and _buttons_from(gallery, "Former").is_empty(),
		"Exploit · la fiche d’Ysée donne l’indice complet, sans bouton de formation")
	await _capture(screenshot_dir, "2-fiche-ysee")
	_press(gallery, "Retour")
	_press(gallery, "Retour")
	await _settle()

	# Chronique · quêtes des héros : les héros à mériter, avec la fièvre en cours et les caravanes d’Ysée.
	_press(game, "Chronique")
	await _settle()
	var deeds := game.find_child("QuetesDesHeros", true, false) as Control
	_expect(deeds != null and _find_label_containing(deeds, "Fièvre au Bourg du Gué : %d herbes" % HeroEvents.FEVER_HERBS) != null
		and _find_label(deeds, "Caravanes sans perte : 6 / 10") != null, "Exploit · la Chronique liste les héros à mériter et leur progression")
	if deeds != null:
		var pages := deeds.get_parent()
		while pages != null and not pages is ScrollContainer:
			pages = pages.get_parent()
		if pages != null:
			(pages as ScrollContainer).ensure_control_visible(deeds)
			await _settle()
	await _capture(screenshot_dir, "3-heros-a-meriter")

	# Fiche du bourg : l’alerte, le délai et l’envoi des herbes. La quête d’Izel y mène d’un toucher.
	var izel_quest := deeds.find_child("Quete_exploit_izel", true, false) as Control if deeds != null else null
	var touch := izel_quest.find_child("OuvrirQuete", true, false) as Button if izel_quest != null else null
	_expect(touch != null, "Fièvre · la quête d’Izel se touche")
	if touch != null:
		touch.pressed.emit()
	else:
		_press(game, "Territoires")
		game.map.select_cell(BOURG)
	await _settle()
	_expect(game.view == "territoires" and game.map.selected_cell == BOURG, "Fièvre · la quête d’Izel ouvre la fiche du bourg")
	var sheet := game.find_child("FicheBourg", true, false) as Control
	var alert := sheet.find_child("Fievre", true, false) as Control if sheet != null else null
	var send := game.find_child("EnvoyerHerbes", true, false) as Button
	_expect(sheet != null and sheet.visible and alert != null and _find_label(alert, "Fièvre au Bourg du Gué") != null
		and _find_label_containing(alert, "Fin de la fièvre dans") != null and send != null and not send.disabled,
		"Fièvre · la fiche du bourg montre l’alerte, le délai et l’envoi des herbes")
	var body := alert.get_parent() if alert != null else null
	var scroller := body.get_parent() as ScrollContainer if body != null else null
	if scroller != null:
		scroller.ensure_control_visible(alert)
		await _settle()
	await _capture(screenshot_dir, "4-fievre-bourg")
	if send == null or send.disabled:
		game.free()
		Map.new_games = geography
		root.content_scale_size = previous_canvas
		root.size = previous_size
		return
	send.pressed.emit()
	await _settle()
	var fever := HeroEvents.active_fever(game.world, BOURG)
	_expect(fever.has("remedy") and absf(game.world.resources["herbes"] - (150.0 - HeroEvents.FEVER_HERBS)) < 2.0
		and game.find_child("EnvoyerHerbes", true, false) == null, "Fièvre · les herbes partent de la capitale")
	if not fever.has("remedy"):
		game.free()
		Map.new_games = geography
		root.content_scale_size = previous_canvas
		root.size = previous_size
		return
	game._advance_world(int(fever["remedy"]["arrives_at"]) + 1)
	game.render(true)
	var scene = game.heroes.arrival
	_expect(scene != null and scene.hero_id == "izel" and Strategy.hero_status(game.world, "izel")["trained"]
		and _find_label(scene, Catalog.HEROES["izel"]["name"]) != null,
		"Fièvre · les herbes arrivées à temps ouvrent la scène d’arrivée d’Izel")
	# La scène apparaît en fondu : la capture attend la fin de son entrée.
	await create_timer(1.4).timeout
	await _capture(screenshot_dir, "5-arrivee-izel")
	game.free()
	Map.new_games = geography
	root.content_scale_size = previous_canvas
	root.size = previous_size


## Quête pilote d’Agathe, « Le cachot oublié » (story_quests.gd) : galerie grisée avec l’indice, écran de
## récit à l’Académie III, carte de la fiche de l’Académie, Chronique, fouille de la loge, découverte,
## choix et les deux fins (Agathe partie ou engagée, avec sa scène d’arrivée). Captures 430 × 932
## (quete_agathe_capture.gd).
func _verify_agathe_quest(folder: String, screenshot_dir: String) -> void:
	var now := int(Time.get_unix_time_from_system())
	var city := CityFixture.established(now)
	city.levels["academie"] = 2
	Strategy.ensure(city)
	city.strategy_data["heroes"] = {"flamme": true}
	city.strategy_data["selected_hero"] = "flamme"
	Strategy.ensure(city)
	city.resources["herbes"] = 150.0
	city.resources["vivres"] = 200_000.0
	_expect(Store.new(folder).save(city), "Quête · sauvegarde à l’Académie II")
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = PHONE
	root.content_scale_size = PHONE
	var game = await _phone_game(folder)

	# Galerie : Agathe grisée, avec l’indice de sa quête.
	_press_site(game, "academie")
	_press(game, "Héros")
	_press(game, "Ouvrir la galerie des héros")
	var gallery := game.find_child("GalerieHeros", true, false) as Gallery
	await _settle()
	var agathe := gallery.find_child("Heros_agathe", true, false) as Button if gallery != null else null
	_expect(agathe != null and agathe.get_meta(&"hero_state") == "event"
		and _find_label(agathe, "Rejoint l’Académie : une affaire troublante à l’Académie (niveau III)") != null
		and agathe.find_child("Cadenas", true, false) != null and _buttons_from(agathe, "Former").is_empty(),
		"Quête · Agathe grisée dans la galerie, avec l’indice « Une affaire troublante à l’Académie (niveau III) »")
	if agathe != null:
		(game.find_child("DefilementHeros", true, false) as ScrollContainer).ensure_control_visible(agathe)
		await _settle()
	await _capture(screenshot_dir, "1-galerie-indice")
	game.heroes.close_hero_gallery()
	game.render(true)

	# Académie III pendant la session : l’écran de récit s’ouvre, avec du mouvement si permis.
	Ui.Motion.set_reduce_motion_reader(func() -> bool: return false)
	Ui.Motion.set_system_preference_reader(func() -> int: return 0)
	game.world.levels["academie"] = 3
	game._advance_world(game.world.now + 1)
	game.render(true)
	if is_instance_valid(game.heroes.arrival):
		_press(game.heroes.arrival, "Passer")
	await _settle()
	var story = game.quests.story
	_expect(game.quests.story_open() and story.page.get("key") == "cachot/appel" and story.last_motion
		and _find_label_containing(story, "Trois élèves manquent à l’appel du soir.") != null
		and is_equal_approx(story.find_child("IllustrationRecit", true, false).grey, 1.0)
		and _find_button(story, "Ouvrir l’enquête") != null and _find_button(story, "Plus tard") != null,
		"Quête · l’Académie III ouvre le récit : trois élèves manquent à l’appel, Agathe encore dans l’ombre")
	_expect(game.world.chronicle.any(func(entry: Dictionary) -> bool: return entry["title"] == "Quête · Le cachot oublié"),
		"Quête · la Chronique note le début de la quête")
	await create_timer(0.4).timeout
	_expect(root.get_visible_rect().encloses(story.find_child("Parchemin", true, false).get_global_rect().grow(-0.5)),
		"Quête · le parchemin du récit tient dans l’écran 430 × 932")
	await _capture(screenshot_dir, "2-appel-du-soir")
	_press(story, "Plus tard")
	await _settle()
	_expect(not game.quests.story_open() and StoryQuests.state("cachot", game.world)["read"] == "appel",
		"Quête · « Plus tard » referme le récit, lu")

	# Fiche de l’Académie : la carte de la quête, son bouton, sa durée.
	game.city.select_site("academie", "bâtiment")
	await _settle()
	var card := game.find_child("Quete_cachot", true, false) as Control
	var open := game.find_child("QueteAction", true, false) as Button
	_expect(card != null and open != null and open.text == "Ouvrir l’enquête" and not open.disabled
		and _find_label(card, "Ouvrez l’enquête depuis la fiche de l’Académie.") != null and _find_label(card, Gallery.Format.duration(1800)) != null,
		"Quête · la fiche de l’Académie propose « Ouvrir l’enquête » (30 min)")
	if card != null:
		game.shell.scroll.ensure_control_visible(card)
		await _settle()
	await _capture(screenshot_dir, "3-fiche-academie")
	if open == null:
		await _close_phone_game(game, previous_size, previous_canvas)
		return
	open.pressed.emit()
	await _settle()
	var investigation := StoryQuests.job(game.world, "cachot")
	card = game.find_child("Quete_cachot", true, false) as Control
	_expect(not investigation.is_empty() and card != null and card.find_child("ProgressionQuete", true, false) != null
		and not game.quests.story_open(), "Enquête · la fiche suit l’enquête en cours")
	if card != null:
		game.shell.scroll.ensure_control_visible(card)
		await _settle()
	await _capture(screenshot_dir, "4-enquete-en-cours")

	# Chronique : quête en cours, étape et consigne.
	_press(game, "Chronique")
	await _settle()
	var journal := game.find_child("QuetesDesHeros", true, false) as Control
	_expect(journal != null and _find_label(journal, "Le cachot oublié") != null
		and _find_label(journal, "Étape · L’appel du soir") != null and _find_label_containing(journal, "Enquête en cours : encore") != null
		and journal.find_child("Quete_quete_cachot", true, false) != null,
		"Enquête · la Chronique montre la quête en cours et ce qu’il faut faire")
	await _capture(screenshot_dir, "5-chronique")

	# Fin de l’enquête : l’indice, avec « Réduire les animations » (simple fondu).
	Ui.Motion.set_reduce_motion_reader(func() -> bool: return true)
	game._advance_world(int(investigation.get("due_at", game.world.now)) + 1)
	game.render(true)
	await _settle()
	story = game.quests.story
	_expect(game.quests.story_open() and story.page.get("key") == "cachot/indice" and not story.last_motion
		and _find_label_containing(story, "Des traces mènent à la loge de la concierge.") != null
		and story.find_child("CoutRecit", true, false) != null and _find_button(story, "Fouiller la loge") != null,
		"Indice · le récit s’ouvre en fondu simple, avec le coût en herbes et la durée de la fouille")
	await _capture(screenshot_dir, "6-indice")
	var herbs: float = game.world.resources["herbes"]
	game.world.resources["herbes"] = 10.0
	story.present(story.page)
	var blocked := story.find_child("Recit_act", true, false) as Button
	_expect(blocked != null and blocked.disabled and _find_label(story, "Ressources insuffisantes.") != null,
		"Fouille · sans herbes, le bouton du récit est grisé avec sa raison")
	game.world.resources["herbes"] = herbs
	story.present(story.page)
	await _settle()
	_press(story, "Fouiller la loge")
	await _settle()
	var search := StoryQuests.job(game.world, "cachot")
	_expect(not search.is_empty() and absf(game.world.resources["herbes"] - (herbs - 40.0)) < 1.0 and not game.quests.story_open(),
		"Fouille · 40 herbes pour les lanternes, la fouille commence")
	game.city.visit_site("academie", "bâtiment")
	await _settle()
	card = game.find_child("Quete_cachot", true, false) as Control
	if card != null:
		game.shell.scroll.ensure_control_visible(card)
		await _settle()
	_expect(card != null and _find_label(card, "Des traces dans la cour") != null and card.find_child("ProgressionQuete", true, false) != null,
		"Fouille · la fiche suit la fouille de la loge")
	await _capture(screenshot_dir, "7-fouille-en-cours")

	# Découverte : la sonnette murée, le cachot, Agathe et sa citation ; puis le choix.
	Ui.Motion.set_reduce_motion_reader(func() -> bool: return false)
	game._advance_world(int(search.get("due_at", game.world.now)) + 1)
	game.render(true)
	await _settle()
	story = game.quests.story
	_expect(game.quests.story_open() and story.page.get("key") == "cachot/decouverte"
		and _find_label(story, "« On vous entendait jusque dans la cour. Ici, vous pourrez crier. »") != null
		and is_equal_approx(story.find_child("IllustrationRecit", true, false).grey, 0.0),
		"Découverte · Agathe apparaît en couleurs, avec sa citation")
	await create_timer(0.4).timeout
	await _capture(screenshot_dir, "8-decouverte")
	_press(story, "Décider de son sort")
	await _settle()
	_expect(game.quests.story_open() and game.quests.story == story and story.page.get("key") == "cachot/choix"
		and _find_button(story, "La dénoncer") != null and _find_button(story, "L’engager") != null
		and story.find_child("Consequences_denoncer", true, false) != null and story.find_child("Consequences_engager", true, false) != null,
		"Choix · le même récit enchaîne sur les deux options et leurs conséquences")
	await _capture(screenshot_dir, "9-choix")
	var engage_folder := folder + "-engager"
	_expect(Store.new(engage_folder).save(game.world), "Choix · sauvegarde au moment du choix")

	# Fin 1 : la dénoncer.
	var population: int = game.world.population
	_press(story, "La dénoncer")
	await _settle()
	_expect(game.quests.story_open() and story.page.get("key") == "cachot/fin" and _find_label(story, "Agathe dénoncée") != null
		and game.world.population == population + 2_000 and StoryQuests.is_lost(game.world, "agathe"),
		"Dénoncer · récit de fin, deux habitants de plus, Agathe partie")
	await _capture(screenshot_dir, "10-fin-denoncer")
	_press(story, "Continuer")
	await _settle()
	_expect(not game.quests.story_open() and StoryQuests.story(game.world).is_empty() and not is_instance_valid(game.heroes.arrival),
		"Dénoncer · le récit se referme, sans scène d’arrivée")
	game.city.visit_site("academie", "héros")
	await _settle()
	_press(game, "Ouvrir la galerie des héros")
	await _settle()
	gallery = game.find_child("GalerieHeros", true, false) as Gallery
	agathe = gallery.find_child("Heros_agathe", true, false) as Button if gallery != null else null
	_expect(agathe != null and agathe.get_meta(&"hero_state") == "lost" and _find_label(agathe, "A quitté l’Académie") != null
		and _buttons_from(agathe, "Former").is_empty(), "Dénoncer · la galerie montre Agathe partie, grisée")
	if agathe != null:
		(game.find_child("DefilementHeros", true, false) as ScrollContainer).ensure_control_visible(agathe)
		await _settle()
		agathe.pressed.emit()
		await _settle()
		_expect(gallery.find_child("HerosPerdu", true, false) != null, "Dénoncer · la fiche d’Agathe dit qu’elle ne reviendra pas")
	await _capture(screenshot_dir, "11-galerie-agathe-partie")
	await _close_phone_game(game, Vector2i.ZERO, Vector2i.ZERO)

	# Fin 2 : l’engager (reprise de la sauvegarde au moment du choix).
	game = await _phone_game(engage_folder)
	_expect(not game.quests.story_open(), "Engager · au chargement, le récit en attente ne s’impose pas")
	game.city.select_site("academie", "bâtiment")
	await _settle()
	var decide := game.find_child("QueteChoix", true, false) as Button
	_expect(decide != null and _find_button(game, "Lire le récit") != null, "Engager · la fiche de l’Académie propose de décider et de lire le récit")
	if decide == null:
		await _close_phone_game(game, previous_size, previous_canvas)
		return
	decide.pressed.emit()
	await _settle()
	story = game.quests.story
	_press(story, "L’engager")
	await _settle()
	_expect(game.quests.story_open() and story.page.get("key") == "cachot/fin" and _find_label(story, "Agathe engagée") != null
		and Strategy.hero_status(game.world, "agathe")["trained"] and not is_instance_valid(game.heroes.arrival)
		and game.world.growth_period() == 4000, "Engager · récit de fin d’abord, Agathe dans la troupe, croissance −10 %")
	await create_timer(0.4).timeout
	await _capture(screenshot_dir, "12-fin-engager")
	_press(story, "Continuer")
	await _settle()
	var scene = game.heroes.arrival
	_expect(scene != null and scene.hero_id == "agathe" and _find_label(scene, Catalog.HEROES["agathe"]["name"]) != null,
		"Engager · la scène d’arrivée d’Agathe suit le récit")
	await create_timer(1.4).timeout
	await _capture(screenshot_dir, "13-arrivee-agathe")
	Ui.Motion.set_reduce_motion_reader(Callable())
	Ui.Motion.set_system_preference_reader(Callable())
	await _close_phone_game(game, previous_size, previous_canvas)
	_remove_saves(engage_folder)


func _phone_game(folder: String) -> Control:
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	game.simulated_safe_area = Rect2(Vector2(root.position) + Vector2(0, NOTCH),
		Vector2(PHONE.x, PHONE.y - NOTCH - HOME_INDICATOR))
	game._update_safe_area()
	await _settle()
	return game


func _close_phone_game(game: Control, previous_size: Vector2i, previous_canvas: Vector2i) -> void:
	game.free()
	await process_frame
	if previous_size != Vector2i.ZERO:
		root.content_scale_size = previous_canvas
		root.size = previous_size
