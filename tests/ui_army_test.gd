extends "res://tests/support/ui_test.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")
const HexMap = preload("res://scripts/territory_map.gd")

const Game = preload("res://main.tscn")
const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const Format = preload("res://scripts/ui_format.gd")
const Commerce = preload("res://scripts/commerce.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")


func _run() -> void:
	# Ces scénarios sont écrits sur la géographie historique ; la vallée v2 a ses propres tests.
	HexMap.new_games = HexMap.HISTORIC
	var screenshot_dir := _screenshot_dir()
	await _verify_unit_selection(_test_folder.path_join("recrutement"))
	await _verify_expedition_requirements(screenshot_dir)
	_verify_defeat_and_archived_result()
	await _verify_expansion_session(_test_folder.path_join("expansion"), screenshot_dir)
	await _verify_campaigns(_test_folder.path_join("guerres"), screenshot_dir)
	await _verify_hero_arrival(_test_folder.path_join("arrivee"), screenshot_dir)
	_finish("ui_army", ["recrutement", "expansion", "guerres", "arrivee"])


func _verify_unit_selection(folder: String) -> void:
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	game.city.visit_site("academie", "unités")
	var scout := game.find_child("Troupe_eclaireur", true, false) as Button
	_expect(scout != null, "L’académie permet de sélectionner un éclaireur")
	if scout != null:
		scout.pressed.emit()
		_expect(_find_label(game.shell.options, "Éclaireur") != null
			and _find_button(game.shell.footer, "Recruter 50 gardes") == null,
			"Le pied suit la troupe sélectionnée")
		# Armées de masse (P2) : le plus petit lot (50) est choisi par défaut ; 50 habitants s’engagent.
		var people: int = game.world.population
		_expect(_find_label(game.shell.options, "Il restera") != null, "La fiche indique combien d’habitants restent")
		_press(game.shell.footer, "Recruter 50 éclaireurs")
		_expect(Strategy.unit_status(game.world, "eclaireur")["training"] and game.world.population == people - 50
			and _find_label(game.shell.footer, "Recrutement de 50 éclaireurs") != null,
			"La formation remplace l’ordre par sa progression")
		var guard := game.find_child("Troupe_garde", true, false) as Button
		_expect(guard != null, "Le garde reste sélectionnable pendant un recrutement")
		if guard != null:
			guard.pressed.emit()
			_press(game, "Fermer")
			_press(game, "Suivre")
			_expect(game.units.selected == "eclaireur" and _find_label(game.shell.footer, "Recrutement de 50 éclaireurs") != null,
				"Suivre ouvre la progression de la bonne troupe")
	game.free()


func _verify_expansion_session(folder: String, screenshot_dir: String) -> void:
	var city := CityFixture.established(int(Time.get_unix_time_from_system()) - 3600)
	Strategy.ensure(city)
	_expect(not city.lot_unlocked("belvedere"), "Un terrain futur reste fermé au niveau 1")
	# Cité établie : ses premières minutes (Maëlys et ses gardes offerts) sont derrière elle.
	city.strategy_data[World.FIRST_STEPS_KEY] = {"skipped": true}
	_expect(city.start_upgrade("academie"), "L’académie peut démarrer son premier chantier")
	var price: Dictionary = Strategy.HEROES["flamme"]["cost"]
	for good: String in price:
		city.resources[good] = float(city.resources[good]) + float(price[good])
	var training := Strategy.train_hero(city, "flamme")
	_expect(training.get("ok", false), "La magie peut être étudiée en parallèle du premier chantier")
	# Sauvegarde d’avant les formations en heures : la formation en cours garde son échéance de 30 s.
	var job: Dictionary = city.strategy_data["training"].back()
	job["due_at"] = int(job["started_at"]) + 30
	city.strategy_data["units"]["eclaireur"] = 40
	city.strategy_data["units"]["garde"] = 20
	city.lots["porte"] = "marche"
	city.lot_levels["porte"] = 1
	var route := Actions.perform(city, "commerce", ["ouvrir", "2:-2"])
	_expect(route.get("ok", false), "La première route commerciale est ouverte")
	_expect(Store.new(folder).save(city), "Le chantier, la formation et la route sont sauvegardés ensemble")

	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	_expect(game.world.building_level("academie") == 2 and game.world.lot_unlocked("belvedere"),
		"L’académie améliorée hors ligne ouvre le Belvédère")
	_expect(game.city.stage.accessible_sites().has("belvedere") and game.city.stage.countryside_rank() == 2,
		"Le Belvédère est ouvert au chargement")
	_expect(game.city.stage.countryside().get_children().all(func(group: Node3D) -> bool:
		return group.visible == (int(group.get_meta(&"rank")) > 2)),
		"La nouvelle ambiance et le recul de la campagne s’appliquent dès le chargement du niveau 2")
	var open_lot: Button = game.city.stage._markers["belvedere"]
	_expect(open_lot.icon != null and open_lot.icon.resource_path.ends_with("/chantier.svg"),
		"Le chantier remplace la borne quand la parcelle devient constructible")
	_expect(Commerce.routes_of(game.territory_map(), "1").size() == 1, "La route commerciale est retrouvée au chargement")
	_expect(Strategy.selected_hero(game.world) == "flamme", "Le premier héros terminé dirige la troupe")
	_expect(game.heroes.arrival == null and game.find_child("ArriveeHeros", true, false) == null,
		"Un héros formé hors ligne n’ouvre pas de scène d’arrivée au chargement")
	for marker in game.city.stage._markers.values():
		_expect(marker.text.is_empty(), "La cité ne rend aucun nom au pied des bâtiments")
	await _capture(screenshot_dir, "mobile-campagne-niveau-2")
	_press_site(game, "academie")
	_press(game, "Héros")
	_expect(_find_label(game, "À la tête de la troupe") != null, "L’académie affiche le chef de troupe établi")
	await _capture(screenshot_dir, "mobile-academie-heros")
	game.city.visit_site("porte")
	var held := game.find_child("RoutesTenues", true, false)
	_expect(held != null and _find_label(held, "1 / 1") != null, "Le marché affiche la route tenue et la capacité des marchés")
	var full := _find_button(game.shell.options, "Nouvelle route")
	_expect(full != null and full.disabled, "Une nouvelle route attend un niveau de marché de plus")
	var held_route: String = Commerce.routes_of(game.territory_map(), "1")[0]
	var follow := game.shell.options.find_child("OuvrirRoute_" + held_route, true, false) as Button
	_expect(follow != null, "La route tenue s’ouvre depuis le marché")
	if follow != null:
		follow.pressed.emit()
	_press(game.shell.footer, "Supprimer la route")
	_press(game.shell.footer, "Confirmer la suppression")
	_expect(Commerce.routes_of(game.territory_map(), "1").is_empty() and game.view == "cité"
		and game.city.inspecting and game.city.selected_site == "porte", "La suppression revient au Marché des Halles")
	_press(game.shell.options, "Nouvelle route")
	var first: Array = game.shell.options.get_children().filter(func(node: Node) -> bool: return String(node.name).begins_with("Destination_"))
	_expect(game.view == "territoires" and not first.is_empty(), "La nouvelle route propose les marchés les plus rentables")
	if not first.is_empty():
		(first[0] as Button).pressed.emit()
	_press(game.shell.footer, "Ouvrir la route")
	_expect(Commerce.routes_of(game.territory_map(), "1").size() == 1, "Une route s’ouvre depuis le tracé")
	_press(game, "Expéditions")
	var reserve := game.find_child("Retirer_garde", true, false) as Button
	_expect(reserve != null, "Le départ permet de garder des unités en réserve")
	if reserve != null:
		reserve.pressed.emit()
		reserve.pressed.emit()
	var engage := _find_button(game, "Engager le combat")
	_expect(engage != null and engage.get_meta("guide_order")[2] == {"eclaireur": 40},
		"L’ordre affiché omet les gardes laissés en réserve et les unités absentes")
	_press(game, "Engager le combat")
	var battle := Strategy.battle(game.world)
	_expect(not battle.is_empty(), "La bataille démarre depuis la carte des expéditions")
	if battle.is_empty():
		game.free()
		return
	var battle_start := int(battle["state"]["started_at"])
	var initiative := game.find_child("Initiative_attacker", true, false) as ProgressBar
	var defense := game.find_child("Initiative_defender", true, false) as ProgressBar
	var charge := game.find_child("Capacite_attacker", true, false) as ProgressBar
	var portrait := game.find_child("Portrait_attacker", true, false) as TextureRect
	_expect(initiative != null and defense != null and charge != null and portrait != null
		and portrait.texture.resource_path.ends_with("/portraits/flamme.webp"), "Le portrait et les deux jauges du héros sont présents")
	_expect(initiative != null and initiative.accessibility_name.begins_with("Prochaine frappe")
		and defense != null and defense.accessibility_name.begins_with("Prochaine frappe")
		and charge != null and charge.accessibility_name.begins_with("Pouvoir de "),
		"Chaque camp indique sa prochaine frappe et le pouvoir du héros est identifié")
	var ready := _find_label(game, "se déclenche à la prochaine frappe")
	_expect(ready != null and charge != null and is_equal_approx(charge.value, charge.max_value),
		"Un pouvoir déjà chargé indique quand il se déclenche")
	var initial_attack := initiative.value if initiative != null else -1.0
	var initial_defense := defense.value if defense != null else -1.0
	# Petite troupe : un tour dure quelques secondes (9 s pour 60 soldats). Une seconde précède la première frappe.
	Actions.advance(game.world, battle_start + 1)
	game.shell.refresh_live()
	_expect(initiative != null and initiative.value > initial_attack and defense != null and defense.value > initial_defense,
		"Les jauges des deux camps avancent avant la première frappe")
	await process_frame
	await process_frame
	Actions.advance(game.world, battle_start + 6)
	game.shell.refresh_live()
	await process_frame
	await process_frame
	await process_frame
	_expect(initiative != null and initiative.value > 0 and charge != null and charge.value < charge.max_value,
		"Les jauges se mettent à jour pendant l’affrontement")
	var attack: Dictionary = battle["state"]["forces"]["attacker"]
	_expect(initiative != null and is_equal_approx(initiative.value, 100.0 * float(attack["initiative"]) / Battle.INITIATIVE_LIMIT),
		"La prochaine frappe reflète la valeur réelle du moteur")
	_expect(_find_label(game, "se déclenche à la prochaine frappe") == null,
		"L’indication disparaît après le déclenchement du pouvoir")
	var reinforcements := _find_button(game.shell.footer, "Envoyer des renforts · 20 en réserve")
	_expect(reinforcements != null and game.shell.footer.get_global_rect().encloses(reinforcements.get_global_rect())
		and not game.shell.scroll.get_global_rect().intersects(reinforcements.get_global_rect()),
		"Le journal qui s’allonge laisse les renforts visibles dans le pied fixe")
	_expect(_find_button(game, "Feinte") == null and _find_button(game, "Brasier") == null, "Les ordres tactiques ont disparu")
	var old_size := root.size
	var old_canvas := root.content_scale_size
	root.size = Vector2i(390, 844)
	root.content_scale_size = Vector2i(390, 844)
	await process_frame
	await process_frame
	var journal := game.find_child("JournalBataille", true, false) as Label
	_expect(game.shell.options.get_combined_minimum_size().x <= game.shell.scroll.size.x
		and journal != null and game.shell.scroll.is_ancestor_of(journal),
		"Les armées et le journal utilisent le même défilement dans le portrait 390×844")
	if journal != null:
		game.shell.scroll.ensure_control_visible(journal)
		await process_frame
		_expect(game.shell.scroll.get_global_rect().encloses(journal.get_global_rect()),
			"Le journal entier est lisible en faisant défiler la bataille")
	var canvas: Vector2 = game.get_viewport_rect().size
	var top := ceili(canvas.y * 59.0 / 844.0)
	var bottom := ceili(canvas.y * 34.0 / 844.0)
	game.offset_top = top
	game.offset_bottom = -bottom
	game._resize()
	await process_frame
	await process_frame
	var battle_sheet: Rect2 = game.shell.sheet.get_global_rect()
	_expect(battle_sheet.position.y >= top and battle_sheet.end.y <= canvas.y - bottom,
		"La fiche de bataille reste entre les zones sûres de l’iPhone")
	game.offset_top = 0
	game.offset_bottom = 0
	game._resize()
	await _capture(screenshot_dir, "mobile-combat")
	_press(game, "Envoyer des renforts · 20 en réserve")
	_press(game, "Envoyer 20")
	_expect(Strategy.army(game.world)["garde"] == 0, "Les gardes sont envoyés depuis l’écran de bataille")
	var no_reserve := _find_button(game, "Envoyer des renforts")
	_expect(no_reserve != null and no_reserve.disabled and _find_label(game, "Aucune troupe en réserve") != null
		and _find_button(game, "Ouvrir les unités") != null, "La réserve vide affiche le motif et un accès à la formation")
	var money_saved: float = game.world.resources["ecus"]
	var payroll_saved: float = game.world.payroll_paid
	var saved_at: int = game.world.now
	game.free()

	game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	var resumed := Strategy.battle(game.world)
	var resumed_ms: int = Battle.engine_ms_at(resumed.get("state", {}), (game.world.now - battle_start) * 1000)
	_expect(game.world.now >= saved_at and resumed.get("state", {}).get("elapsed_ms", -1) == resumed_ms,
		"La bataille reprend à partir de la progression sauvegardée")
	var payroll_since_save: float = game.world.payroll_paid - payroll_saved
	_expect(is_equal_approx(game.world.resources["ecus"], money_saved - payroll_since_save),
		"Rouvrir prélève la solde écoulée sans régler une seconde fois l’ancienne vente")
	_press(game, "Expéditions")
	Actions.advance(game.world, battle_start + 3600)
	game.render(true)
	var report: Dictionary = resumed.get("report", {})
	_expect(report.get("winner") == "attacker", "La troupe remporte la bataille en temps réel")
	var wounded := int(report.get("forces", {}).get("attacker", {}).get("wounded", 0))
	_expect(wounded > 1, "Des éclaireurs blessés reviennent de l’expédition")
	_expect(_find_label(game, "Vainqueur : votre armée") != null
		and _find_label(game, "%s blessés ont rejoint la population." % wounded) != null,
		"Le bilan nomme le vainqueur et explique le retour du blessé")
	_expect(_find_label(game, "Butin livré · 7 cristaux · 24 herbes") != null
		or _find_label(game, "Butin livré · 24 herbes · 7 cristaux") != null, "Le bilan indique le butin livré")
	await _capture(screenshot_dir, "mobile-bilan-bataille")
	root.content_scale_size = old_canvas
	root.size = old_size
	var after: float = game.world.resources["cristaux"]
	_press(game, "Revenir aux expéditions")
	_expect(not game.battle.has_battle() and game.world.resources["cristaux"] < after + 1.0, "Fermer la victoire ne recrédite pas le butin")
	game.free()


func _verify_campaigns(folder: String, screenshot_dir: String) -> void:
	var canvas := root.content_scale_size
	var window := root.size
	root.size = Vector2i(390, 844)
	root.content_scale_size = Vector2i(390, 844)
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	game.world.strategy_data["units"]["garde"] = 200
	_press(game, "Territoires")
	game.map.select_cell("2:0")
	var send := _find_button(game, "Envoyer une armée")
	_expect(send != null, "La fiche du repaire ouvre la composition d’armée")
	if send != null:
		send.pressed.emit()
		var blocked := _find_button(game, "Envoyer")
		var heroes := _find_button(game, "Ouvrir Héros")
		_expect(blocked != null and blocked.disabled and _find_label(game, "Il vous faut un héros formé.") != null
			and heroes != null, "Un ordre sans héros formé indique le motif et l’issue")
		if heroes != null:
			heroes.pressed.emit()
			_expect(game.view == "cité" and game.city.academy_mode == "héros", "L’issue ouvre l’onglet Héros de l’académie")
		game.world.strategy_data["heroes"]["runes"] = true
		Strategy.select_hero(game.world, "runes")
		_press(game, "Territoires")
		game.map.select_cell("2:0")
		_press(game, "Envoyer une armée")
		_expect(_find_button(game, "Proposer une expédition commune") == null,
			"Le solo masque l’expédition commune")
		_expect(game.find_child("PortraitChef", true, false) != null, "La composition montre le portrait du chef")
		var guards: Node = game.find_child("Armee_garde", true, false)
		_expect(guards != null, "La composition propose les gardes disponibles")
		if guards != null:
			_press(guards, "+")
			_press(guards, "+")
			_press(game, "Envoyer")
			# Armées de masse (P2) : pour 200 gardes, chaque + ajoute 50 soldats.
			_expect(Strategy.army(game.world)["garde"] == 100 and Strategy.hero_in_war(game.world, "runes"),
				"L’envoi solo réserve exactement les cent gardes choisis et le héros")
			_expect(_find_label(game, "En marche") != null and _find_label(game, "Arrivée prévue") != null,
				"La campagne ouverte affiche sa phase et son arrivée")
			var countdown := _find_label(game, "Arrive dans")
			var remaining := countdown.get_parent().get_child(1) as Label if countdown != null else null
			_expect(remaining != null and not remaining.text.is_empty(), "Chaque marche affiche le temps restant")
			if remaining != null:
				var previous := remaining.text
				var campaign: Dictionary = game.campaigns.wars[game.campaigns.selected_campaign]
				var arrival := int(campaign["marches"][0]["arrival_at"])
				game.world.now += 61
				game.shell.refresh_live()
				_expect(remaining.text != previous and remaining.text == Format.duration(arrival - game.world.now),
					"Le compte à rebours actualise la durée sans réouvrir la fiche")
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
	game.map.atlas.focus_cell("1:0")
	if game.map.atlas.has_method("army_markers"):
		var markers: Array = game.map.atlas.army_markers()
		_expect(markers.size() == 1 and markers[0]["cell"] == "0:0", "Le pion part de la capitale")
	else:
		_expect(false, "La carte dessine un pion pour la marche")
	await _capture(screenshot_dir, "mobile-carte-marche")

	game._valley.free()
	var valley := RecordingValley.new()
	game.add_child(valley)
	game._valley = valley
	valley.updated.connect(game._receive_valley)
	var city := CityFixture.established(game.world.now)
	Strategy.ensure(city)
	city.strategy_data["units"]["garde"] = 20
	city.strategy_data["heroes"]["runes"] = true
	Strategy.select_hero(city, "runes")
	var atlas := Territory.new_map(city.now, true)
	atlas["tiles"]["1:0"] = {"city": "0:0", "building": "fortin", "level": 1, "population": 3_000}
	# Guerre (diplomacy.gd) : Cendrecime est en guerre contre Pandagart ; Lunargent est dans son camp.
	Diplomacy.declare(atlas, "2:-2", "1", city.now - Diplomacy.NOTICE_SECONDS)
	Diplomacy.declare(atlas, "2", "2:-2", city.now - Diplomacy.NOTICE_SECONDS)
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
	var raid_notice: Label = game.campaigns._war_raid_text
	var invitation_notice: Label = game.campaigns._war_invitation_text
	_expect(raid_notice.is_visible_in_tree() and raid_notice.text.contains("Cités rivales")
		and raid_notice.text.contains("Arrive dans") and raid_notice.text.contains("renforts"),
		"Une marche d’une cité rivale déclenche une alerte avec le temps restant et un conseil")
	_expect(invitation_notice.is_visible_in_tree() and invitation_notice.text.begins_with("Invitation de l’autre cité"),
		"L’invitation déclenche une notification visible")
	_press(game, "Territoires")
	game.map.select_cell("-3:1")
	var bot_markers: Array = game.map.atlas.army_markers()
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
			_expect(valley.orders == [["guerre", ["envoyer", "-3:1", {"garde": 10}]]],
				"L’envoi en vallée transmet une fois la cible et les unités sélectionnées")
			valley._deliver(snapshot, neighbor, atlas, report, {"ok": false, "message": "Trajet refusé par la vallée."})
			await process_frame
			await process_frame
			var refusal := _find_label(game, "Trajet refusé par la vallée.")
			_expect(refusal != null and refusal.get_line_count() == 1,
				"Le refus est visible sur une ligne")
			_expect(_find_button(game, "Choisir une autre case") != null, "Le refus de la vallée propose une autre cible")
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
				_expect(valley.orders.back() == ["guerre", ["rejoindre", "invite", {"garde": 10}]],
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
	game.map.select_cell("1:0")
	_expect(_find_button(game, "Évacuer") != null, "Une parcelle très exposée offre l’évacuation pendant le siège")
	if _find_button(game, "Voir le siège") != null:
		_press(game, "Voir le siège")
		var warning := _find_label(game, "Évacuer protège les habitants. Les bâtiments de la case seront perdus.")
		var evacuate := _find_button(game, "Évacuer")
		_expect(_find_label(game, "Siège : la production de cette case est arrêtée.") != null,
			"La fiche explique l’effet économique du siège")
		_expect(warning != null and evacuate != null and warning.get_parent() == evacuate.get_parent()
			and warning.get_index() + 1 == evacuate.get_index(), "L’avertissement précède le bouton d’évacuation")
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
			and confirmation.dialog_text.contains("Fortin") and confirmation.dialog_text.contains("3 000 habitants"),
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
	game.map.select_cell("2:3")
	var reinforce := _find_button(game, "Envoyer des renforts")
	_expect(reinforce != null and _find_button(game, "Évacuer") == null,
		"Une case de l’alliée assiégée accepte le renfort de vos unités")
	if reinforce != null:
		reinforce.pressed.emit()
		var guards: Node = game.find_child("Armee_garde", true, false)
		if guards != null:
			_press(guards, "+")
			_press(game, "Envoyer des renforts")
			_expect(valley.orders.back() == ["guerre", ["renfort", "alliee", {"garde": 10}]],
				"Les renforts rejoignent le siège allié sans engager le héros")
	game.free()
	root.content_scale_size = canvas
	root.size = window


func _verify_expedition_requirements(screenshot_dir: String) -> void:
	var game = Game.instantiate()
	game.save_folder = _test_folder
	root.add_child(game)
	await process_frame
	_press(game, "Expéditions")
	_press(game, "Tour du Voile")
	var launch := _find_button(game, "Engager le combat")
	_expect(launch != null and launch.disabled, "La tour attend le niveau d’académie requis")
	_expect(_find_label(game, "Académie niveau 2 requis.") != null, "Le repaire indique son prérequis")
	_press(game, "Les Lanternes")
	await _capture(screenshot_dir, "mobile-expeditions")
	_expect(_find_button(game, "Envoyer les mages") == null, "L’écran d’expédition propose la bataille")
	game.world.strategy_data["heroes"]["flamme"] = true
	game.world.strategy_data["selected_hero"] = "flamme"
	game.world.strategy_data["units"]["eclaireur"] = 12
	game.world.reserve_expedition_reward()
	game.render(true)
	var amounts := game.world.expedition_loot("foret") as Dictionary
	var loot := "%s et %s" % [Format.resource_amount("herbes", amounts["herbes"]),
		Format.resource_amount("cristaux", amounts["cristaux"])]
	_expect(_find_label(game.shell.options, "Stock / requis") != null
		and _find_label(game.shell.options, "Herbes") != null
		and _find_label(game, "Butin si vous gagnez · %s. Crédits de butin : 7/8. Un crédit est réservé au départ et rendu si vous ne gagnez pas." % loot) != null,
		"Le départ indique son prix, le butin calculé et les crédits réels")
	for index in World.EXPEDITION_CREDIT_LIMIT - 1:
		game.world.reserve_expedition_reward()
	game.render(true)
	var notice := "Départ sans butin. Votre prochain crédit arrive dans %s." % Format.duration(game.world.expedition_reward_wait())
	launch = _find_button(game, "Engager le combat")
	_expect(_find_label(game, notice) != null and launch != null and not launch.disabled,
		"Le délai de recharge est visible avant un départ qui reste accessible")
	game.world.now += World.EXPEDITION_RECHARGE
	game.shell.refresh_live()
	_expect(_find_label(game, "Butin si vous gagnez · %s. Crédits de butin : 1/8. Un crédit est réservé au départ et rendu si vous ne gagnez pas." % loot) != null,
		"La réserve de butin se met à jour sur la fiche ouverte")
	game.free()


func _verify_defeat_and_archived_result() -> void:
	var game = Game.instantiate()
	game.save_folder = _test_folder
	root.add_child(game)
	game.set_process(false)
	game.world.population = game.world.housing_capacity()
	game.world.strategy_data["heroes"]["flamme"] = true
	Strategy.select_hero(game.world, "flamme")
	game.world.strategy_data["units"]["garde"] = 1
	_expect(Strategy.start_battle(game.world, "foret", {"garde": 1}).get("ok", false),
		"Une joueuse hors du guide peut toujours tenter les Lanternes avec un garde")
	Actions.advance(game.world, game.world.now + 600)
	var finished_at := int(Strategy.battle(game.world).get("finished_at", 0))
	_expect(game.world._expedition_credits()["count"] == World.EXPEDITION_CREDIT_LIMIT,
		"Une défaite rend le crédit réservé au départ")
	game.expedition.visit_lanterns()
	_expect(_find_label(game, "0 combattant apte · 1 blessé · 0 mort.") != null
		and _find_label(game, "1 blessé en convalescence. Il rejoindra la population quand une place et des vivres seront disponibles.") != null,
		"Le résultat explique l’attente du blessé quand la cité est pleine")
	_press(game.shell.options, "Voir Population")
	_expect(game._resource_open == "population", "Le résultat mène à Population")
	game._select_resource("population")
	_expect(_find_label(game, "Reformez votre troupe à l’Académie pour retenter les Lanternes.") != null,
		"La défaite explique comment préparer une nouvelle tentative")
	_press(game.shell.footer, "Former des gardes")
	_expect(game.city.selected_site == "academie" and game.city.academy_mode == "unités" and Strategy.battle(game.world).is_empty(),
		"Le raccourci de défaite clôture le résultat et ouvre les Unités")
	var restored := World.new(game.world.now)
	_expect(restored.restore(game.world.snapshot())
		and Strategy.last_battle_result(restored, "foret", finished_at).get("wounded_return") == {"admitted": 0, "waiting": 1},
		"Le résultat des Lanternes conserve le sort des blessés après clôture et restauration")
	_expect(finished_at > 0 and not game.battle.open_last_result("foret", finished_at - 1),
		"Un autre combat aux Lanternes ne prend pas la place de celui demandé")
	_expect(game.battle.open_last_result("foret", finished_at)
		and _find_label(game, "0 combattant apte · 1 blessé · 0 mort.") != null,
		"Le résultat archivé ouvre la fiche de la bataille clôturée")
	_press(game.shell.options, "Revenir aux expéditions")
	_expect(_find_button(game.shell.footer, "Engager le combat") != null,
		"Quitter le résultat archivé rouvre la préparation")
	game.free()


func _verify_hero_arrival(folder: String, screenshot_dir: String) -> void:
	var Portraits: Script = load("res://scripts/hero_portraits.gd")
	var Catalog: Script = load("res://scripts/army_catalog.gd")
	for id: String in Catalog.HEROES:
		var portrait: Texture2D = Portraits.texture_for(id)
		var illustration: Texture2D = Portraits.illustration_for(id)
		_expect(portrait != null and portrait.get_size() == Vector2(320, 320)
			and portrait.resource_path.ends_with("/portraits/%s.webp" % id)
			and illustration != null and illustration.get_size() == Vector2(768, 1152)
			and illustration.resource_path.ends_with("/illustrations/%s.webp" % id),
			"Portrait et illustration se chargent · " + id)
	var city := CityFixture.established(int(Time.get_unix_time_from_system()))
	city.levels["academie"] = 2
	Strategy.ensure(city)
	var training := Strategy.train_hero(city, "flamme")
	_expect(training.get("ok", false), "La formation de Maëlys démarre")
	_expect(Store.new(folder).save(city), "La formation en cours est sauvegardée")
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = Vector2i(430, 932)
	root.content_scale_size = Vector2i(430, 932)
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	_expect(game.heroes.arrival == null, "Aucune arrivée tant que la formation se poursuit")
	game._advance_world(int(training.get("due_at", game.world.now)))
	game.render(true)
	var scene = game.heroes.arrival
	_expect(scene != null and scene.is_open() and scene.hero_id == "flamme",
		"La fin de la formation ouvre la scène d’arrivée de Maëlys")
	if scene == null:
		game.free()
		root.content_scale_size = previous_canvas
		root.size = previous_size
		return
	var hero: Dictionary = Catalog.HEROES["flamme"]
	var picture := scene.find_child("Illustration_flamme", true, false) as Control
	_expect(picture != null and picture.get("texture").resource_path.ends_with("/illustrations/flamme.webp")
		and picture.get_global_rect().encloses(Rect2(Vector2.ZERO, Vector2(430, 932))),
		"L’illustration entière couvre l’écran")
	var bubble := scene.find_child("BulleDialogue", true, false) as PanelContainer
	var reply := bubble.get_child(0) as Label if bubble != null else null
	_expect(_find_label(scene, hero["name"]) != null and _find_label(scene, "Assaut · Cercle de l’Aube") != null
		and reply != null and reply.text.begins_with("Je viens du Cercle de l’Aube"),
		"La scène présente le nom, le titre et la réplique du héros dans une bulle")
	await process_frame
	await process_frame
	var text := scene.find_child("Texte", true, false) as Control
	_expect(text != null and Rect2(Vector2.ZERO, Vector2(430, 932)).encloses(text.get_global_rect()),
		"Le texte de l’arrivée tient dans l’écran 430 × 932")
	game.render(true)
	_expect(game.heroes.arrival == scene and game.find_children("ArriveeHeros", "", true, false).size() == 1,
		"Un nouveau rendu ne rouvre pas la scène")
	await _capture(screenshot_dir, "mobile-arrivee-heros")
	var center: Vector2 = root.get_visible_rect().get_center()
	_send_mouse_button(center, true)
	_send_mouse_button(center, false)
	await create_timer(0.3).timeout
	await process_frame
	_expect(game.heroes.arrival == null and game.find_child("ArriveeHeros", true, false) == null,
		"Un toucher ferme la scène d’arrivée")
	game.render(true)
	_expect(game.heroes.arrival == null, "La scène d’arrivée ne joue qu’une fois")
	game.world.strategy_data["heroes"]["runes"] = true
	game.render(true)
	_expect(game.heroes.arrival == null, "Un héros ajouté sans formation n’ouvre pas de scène d’arrivée")
	game._save()
	game.free()
	var reloaded = Game.instantiate()
	reloaded.save_folder = folder
	root.add_child(reloaded)
	await process_frame
	reloaded.render(true)
	_expect(Strategy.hero_status(reloaded.world, "flamme")["trained"] and reloaded.heroes.arrival == null
		and reloaded.find_child("ArriveeHeros", true, false) == null,
		"Le rechargement de la sauvegarde ne rejoue pas l’arrivée")
	reloaded.free()
	root.content_scale_size = previous_canvas
	root.size = previous_size
