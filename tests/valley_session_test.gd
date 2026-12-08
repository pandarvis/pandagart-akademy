extends "res://tests/support/muted_scene_tree.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const World = preload("res://scripts/world.gd")
const Session = preload("res://scripts/valley_session.gd")
const Territory = preload("res://scripts/territory.gd")
const Relics = preload("res://scripts/relic_catalog.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Project = preload("res://scripts/valley_project.gd")
const WarMap = preload("res://scripts/war_map.gd")
const Goals = preload("res://scripts/academy_goals.gd")
const Daily = preload("res://scripts/daily_goals.gd")
const Activity = preload("res://scripts/valley_activity.gd")
const Influence = preload("res://scripts/territory_influence.gd")
const Map = preload("res://scripts/territory_map.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Progress = preload("res://scripts/hero_progress.gd")
const Commerce = preload("res://scripts/commerce.gd")
const Link = preload("res://scripts/valley_link.gd")

class TestHost extends Session:
	var clock := 1_800_000_000

	func _timestamp() -> int:
		return clock

class ProjectHost extends "res://scripts/game_valley.gd":
	var clock := 1_800_000_000

	func _timestamp() -> int:
		return clock

var failures := 0


func _initialize() -> void:
	# Ces scénarios sont écrits sur la géographie historique ; la vallée v2 a ses propres tests.
	Map.new_games = Map.HISTORIC
	call_deferred("_run")


func _run() -> void:
	_check_seat_reset()
	await _check_idle_pillagers()
	await _check_save_generations()
	await _check_invalid_bourgs()
	await _check_completion_write_failure()
	await _check_legacy_save("embedded")
	await _check_legacy_save("standalone")
	await _check_legacy_save("external")
	await _check_hex_map()
	await _check_geography_reload(Map.HISTORIC)
	await _check_geography_reload(Map.VALLEY_V2)
	_check_weekly_project()
	_check_delivery_threshold()
	_check_influence_rule()
	_check_capital_names()
	_check_link_file()
	var folder := "user://valley-test-%s" % Time.get_ticks_usec()
	var port := 32000 + randi_range(0, 9000)
	var host := TestHost.new()
	host.name = "Host"
	root.add_child(host)
	_expect(host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"]) == OK, "Le serveur démarre")
	var first: Node = Session.new()
	var second: Node = Session.new()
	root.add_child(first)
	root.add_child(second)
	first.join("127.0.0.1", port, 1, "forme-une")
	second.join("127.0.0.1", port, 2, "forme-deux")
	await _wait(func() -> bool: return first.state == "connected" and second.state == "connected")
	_expect(first.state == "connected" and second.state == "connected", "Deux clients rejoignent la même vallée")
	if first.state != "connected" or second.state != "connected":
		quit(failures)
		return
	for client in [first, second]:
		_expect(client.snapshot["levels"] == {"academie": 1, "futaie": 0, "serre": 0, "atelier": 0}
			and client.snapshot["population"] == 4_000, "La cité alliée commence avec la seule Académie et quatre habitants")
	first.send_order("upgrade", ["futaie"])
	second.send_order("upgrade", ["serre"])
	await _wait(func() -> bool:
		return first.snapshot["jobs"].has("construction") and second.snapshot["jobs"].has("construction"))
	_expect(first.snapshot["jobs"].get("construction", {}).get("id") == "futaie", "La première cité lance sa Futaie")
	_expect(second.snapshot["jobs"].get("construction", {}).get("id") == "serre", "La seconde cité peut commencer par sa Serre")
	for recipe: Dictionary in [Relics.ARTIFACTS["sceau_des_lanternes"], Relics.WEAPONS["prisme_ambre"]]:
		for resource: String in recipe["cost"]:
			host._worlds[1].resources[resource] += recipe["cost"][resource]
	host._worlds[1].strategy_data["heroes"]["runes"] = true
	await _city_order(first, "research", ["sylviculture"], true)
	await _city_order(first, "forge", ["sceau_des_lanternes"], true)
	await _city_order(first, "equip_artifact", ["runes", "sceau_des_lanternes"], true)
	await _city_order(first, "forge", ["prisme_ambre"], true)
	await _city_order(first, "equip_weapon", ["arcaniste", "prisme_ambre"], true)
	await _city_order(second, "forge", ["sceau_des_lanternes"], false)
	await _city_order(second, "equip_artifact", ["runes", "sceau_des_lanternes"], false)
	# Héros : l’étude à l’Académie est un ordre de cité comme un autre, enregistré par le serveur.
	await _city_order(first, "study_hero", ["runes"], true)
	await _city_order(second, "study_hero", ["runes"], false)
	_expect(first.snapshot.get("strategy", {}).get(Strategy.STUDY_KEY, {}).has("runes")
		and first.snapshot["strategy"].get(Strategy.PROGRESS_KEY, {}).get("runes") == {"xp": 0, "level": 1, "rank": 0}
		and not second.snapshot.get("strategy", {}).has(Strategy.STUDY_KEY),
		"Héros · Orren étudie dans la première cité seulement, au niveau 1")
	_expect(first.snapshot.get("research", {}).get("id") == "sylviculture"
		and first.snapshot.get("forged_items", []).size() == 2 and second.snapshot.get("forged_items", []).is_empty(),
		"Les technologies et les objets appartiennent au siège qui a donné l’ordre")
	first.refresh()
	second.refresh()
	await _wait(func() -> bool: return first.neighbor.get("online", false) and second.neighbor.get("online", false))
	_expect(first.neighbor.get("online") and second.neighbor.get("online"), "Chaque client voit l’autre en ligne")
	await _check_refusals(host, first)
	await _check_subsidy(host, first, second)
	await _hex_order(first, ["claim", "1:0", "0:0"], true)
	host.clock += 60
	second.refresh()
	await _wait(func() -> bool: return second.snapshot["now"] == host.clock)
	_expect(_tile_seat(second.territory_map, "1:0") == "1", "Le rattachement apparaît chez l’allié")
	await _hex_order(second, ["claim", "1:0", "2:2"], false)
	_expect(_tile_seat(second.territory_map, "1:0") == "1", "Un allié ne peut pas prendre la case du premier joueur")
	var rejected: Node = Session.new()
	root.add_child(rejected)
	rejected.join("127.0.0.1", port, 1, "code-errone")
	await _wait(func() -> bool: return rejected.state == "failed")
	_expect(rejected.state == "failed" and rejected.snapshot.is_empty(), "Le mauvais code ne donne aucun accès à une cité")
	rejected.free()
	first.free()
	second.free()
	var clock := host.clock
	host.free()
	var reopened := TestHost.new()
	reopened.clock = clock
	root.add_child(reopened)
	_expect(reopened.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"]) == OK, "Le serveur peut redémarrer")
	first = Session.new()
	root.add_child(first)
	first.join("127.0.0.1", port, 1, "forme-une")
	await _wait(func() -> bool: return first.state == "connected")
	_expect(first.snapshot.get("levels", {}).get("futaie") == 1 and not first.snapshot.get("jobs", {}).has("construction"),
		"La Futaie achevée est retrouvée sur le serveur après relance")
	_expect(_tile_seat(first.territory_map, "1:0") == "1", "La case reste contrôlée après redémarrage")
	_expect(first.territory_map.get(Commerce.KEY, {}).get("routes", {}).values().any(func(route: Dictionary) -> bool:
		return route["owner"] == "1" and route["market"] == "-3:0"), "Vallée · la route commerciale survit au redémarrage du serveur")
	var saved_strategy: Dictionary = first.snapshot.get("strategy", {})
	_expect(saved_strategy.get("hero_artifacts", {}).get("runes") == ["sceau_des_lanternes"]
		and saved_strategy.get("equipped_weapons", {}).get("arcaniste") == "prisme_ambre",
		"L’équipement du siège survit au redémarrage du serveur")
	_expect(saved_strategy.get(Strategy.STUDY_KEY, {}).has("runes")
		and saved_strategy.get(Strategy.PROGRESS_KEY, {}).get("runes", {}).get("level") == 1
		and int(saved_strategy[Strategy.STUDY_KEY]["runes"]) <= int(first.snapshot["now"]),
		"Héros · l’étude et la progression d’Orren survivent au redémarrage du serveur")
	first.free()
	reopened.free()
	_remove_save(folder)
	if failures == 0:
		print("OK — deux clients, deux cités, contrôle des accès et reprise côté serveur")
	quit(failures)


func _check_seat_reset() -> void:
	var folder := "user://reset-seat-test-%s" % Time.get_ticks_usec()
	var path := folder.path_join(Session.SAVE_FILE)
	var host := TestHost.new()
	var at := host.clock
	var port := 32000 + randi_range(0, 9000)
	root.add_child(host)
	if host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"]) != OK:
		_expect(false, "Remise à neuf · le serveur de test démarre")
		host.free()
		return
	var atlas := host.territory_map
	var worlds := host._war_worlds()
	Territory.name_capital(atlas, "1", "Eresh")
	Project.contribute(host._worlds, 1, at, "Contribution d’Eresh")
	Project.contribute(host._worlds, 2, at, "Contribution de Guira")
	for seat: String in worlds:
		CityFixture.develop(worlds[seat])
		worlds[seat].lots["porte"] = "marche"
		worlds[seat].lot_levels["porte"] = 1
	atlas["cities"]["0:0"]["population"] += 1000
	atlas["cities"]["1:1"] = atlas["cities"]["0:0"].duplicate()
	atlas["tiles"]["1:1"] = {"city": "1:1", "building": "prevot", "level": 1}
	atlas["tiles"]["1:0"] = {"city": "1:1", "building": "marche", "level": 1}
	atlas["tiles"]["3:2"] = {"city": "2:2", "building": "guet", "level": 2}
	var route := Commerce.perform(atlas, worlds, "1", ["ouvrir", "-3:0"])
	var ally_route := Commerce.perform(atlas, worlds, "2", ["ouvrir", "-3:0"])
	_expect(route.get("ok") and ally_route.get("ok"), "Remise à neuf · deux routes comparables sont actives : %s / %s" % [route, ally_route])
	var diplomacy := Session.Diplomacy
	_expect(diplomacy.declare(atlas, "1", "2", at)["ok"], "Remise à neuf · guerre entre les deux sièges")
	var army := {"owner": "1", "home_city": "0:0", "hero": "flamme", "units": {"garde": 10}}
	atlas["next_war_id"] = 3
	atlas["wars"] = {"1": {"lead": "1", "enemy": "2", "invited": "", "target": "2:2", "state": {},
		"finished_at": 0, "expires_at": at + 50, "army": army},
		"2": {"lead": "2", "enemy": "-3:0", "invited": "1", "target": "-3:0", "state": {},
		"finished_at": 0, "expires_at": at + 50, "army": {"owner": "2", "home_city": "2:2",
			"units": {"garde": 10}, "hero": "flamme"}}}
	worlds["2"].strategy_data["units"]["garde"] = 20
	Strategy.reserve_for_war(worlds["2"], {"garde": 10}, "flamme", "2")
	WarMap.Blockades.add(atlas, "1:0", army, "post", at)
	WarMap.Blockades.add(atlas, "3:2", army.merged({"owner": "2", "home_city": "2:2"}, true), "post", at)
	atlas["bot_pace"] = {"academy": {"1": 3, "2": 4}, "raided": {"1": at, "2": at}}
	var due := at + 120
	host._order_requests["1"]["depart"] = {"request_id": "depart", "ok": true, "due_at": due}
	host._caravans.append(host._caravan("depart", 1, "2:2", {"bois": 8}, at, due))
	var saved_world := '"2":' + JSON.stringify(worlds["2"].snapshot(), "", false, true)
	var saved_plots := {}
	for section: String in ["seats", "cities", "tiles"]:
		var ids: Array = ["2"] if section == "seats" else (["2:2"] if section == "cities" else ["2:2", "2:3", "3:2"])
		for id: String in ids:
			saved_plots[section + "/" + id] = '"%s":' % id + JSON.stringify(atlas[section][id], "", false, true)
	_expect(host._save_state(at), "Remise à neuf · sauvegarde de la vallée jouée")
	host.free()
	var before_text := FileAccess.get_file_as_string(path)
	var log: Array = []
	var status := OS.execute(OS.get_executable_path(), ["--headless", "--audio-driver", "Dummy", "--path",
		ProjectSettings.globalize_path("res://"), "--script", "res://tools/reset_seat.gd", "--", "1",
		ProjectSettings.globalize_path(path)], log, true)
	_expect(status == 0, "Remise à neuf · le script réussit (%s)" % log)
	if status == 0:
		var after_text := FileAccess.get_file_as_string(path)
		var after: Dictionary = JSON.parse_string(after_text)
		atlas = after["map"]
		_expect(before_text.contains(saved_world) and after_text.contains(saved_world),
			"Remise à neuf · le monde du siège 2 est identique octet pour octet")
		for key: String in saved_plots:
			_expect(before_text.contains(saved_plots[key]) and after_text.contains(saved_plots[key]),
				"Remise à neuf · %s du siège 2 reste identique octet pour octet" % key)
		var capital: Dictionary = atlas["cities"]["0:0"]
		_expect(capital["population"] == World.STARTING_POPULATION and capital["food"] == World.STARTING_FOOD_STOCK
			and capital["name"] == "Eresh" and atlas["tiles"]["0:1"]["building"] == "ferme"
			and not atlas["cities"].has("1:1") and not atlas["tiles"].has("1:0"), "Remise à neuf · capitale et ferme de départ")
		_expect(atlas["wars"].is_empty() and atlas["diplomacy"]["wars"].is_empty()
			and atlas["blockades"].keys() == ["3:2"] and atlas["commerce"]["routes"].keys() == [ally_route["route_id"]],
			"Remise à neuf · campagnes, guerre, blocus et routes du siège 1 retirés")
		var pace: Dictionary = atlas["bot_pace"]
		_expect(after["requests"]["1"].is_empty() and after["exchange"]["caravans"].is_empty(),
			"Remise à neuf · demandes et caravanes du siège 1 retirées")
		_expect(pace["academy"]["1"] == 1 and pace["academy"]["2"] == 4 and pace["raided"].keys() == ["2"],
			"Remise à neuf · rythme des bots remis à zéro pour le seul siège 1 : %s" % pace)
		var reopened := TestHost.new()
		root.add_child(reopened)
		_expect(reopened.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"]) == OK,
			"Remise à neuf · le serveur recharge la sauvegarde modifiée")
		_expect(reopened._worlds.get(1) != null and reopened._worlds[1].building_level("academie") == 1
			and reopened._worlds[1].strategy_data.has(Link.CITY_RESET_KEY)
			and not reopened._worlds[2].strategy_data.has(Link.CITY_RESET_KEY),
			"Remise à neuf · la cité repart au niveau 1")
		_expect(reopened._worlds[2].strategy_data["units"]["garde"] == 20
			and not Strategy.hero_in_war(reopened._worlds[2], "flamme"),
			"Remise à neuf · l’autre siège retrouve les troupes et le héros de son invitation annulée")
		var contributions: Dictionary = Project.view(reopened._worlds[1], at)["contributions"]
		_expect(contributions.keys() == ["2"] and contributions["2"]["text"] == "Contribution de Guira",
			"Remise à neuf · le projet de la semaine garde seulement la contribution de l’autre cité")
		reopened.free()
	_remove_save(folder)


func _check_idle_pillagers() -> void:
	var folder := "user://pillagers-test-%s" % Time.get_ticks_usec()
	var port := 32000 + randi_range(0, 9000)
	var host := TestHost.new()
	root.add_child(host)
	var previous_geography := Map.new_games
	Map.new_games = Map.VALLEY_V3
	var started := host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"])
	Map.new_games = previous_geography
	_expect(started == OK, "La vallée du tutoriel démarre sur la géographie de l’iPhone")
	if started != OK:
		host.free()
		return
	var client := Session.new()
	root.add_child(client)
	client.join("127.0.0.1", port, 1, "forme-une")
	await _wait(func() -> bool: return client.state == "connected")
	var city: World = host._worlds[1]
	for resource: String in city.resources:
		city.resources[resource] = city.storage_capacity(resource)
	_expect(client.send_order("upgrade", ["academie"], "", true), "L’amélioration guidée est envoyée")
	await _wait(func() -> bool: return not client.busy)
	var academy_at := int(city.jobs.get("construction", {}).get("end", 0))
	_expect(academy_at > host.clock and academy_at - host.clock <= 8, "La vallée raccourcit le chantier guidé")
	client.set_process(false)
	host.clock = academy_at
	host._next_map_check = 0
	await process_frame
	await process_frame
	_expect(city.building_level("academie") == 2 and city.strategy_data.get("first_steps", {}).has("gift_at"),
		"Sans requête du client, le serveur livre l’Académie II et accueille Maëlys")
	host.clock = academy_at + 4
	host._next_map_check = 0
	await process_frame
	await process_frame
	_expect(Strategy.pillagers(city).has("tile"),
		"Sans requête du client, le serveur place les pillards")
	client.set_process(true)
	await _wait(func() -> bool: return client.snapshot.get("strategy", {}).get("first_steps", {}).has("pillagers"))
	var camp: Dictionary = client.snapshot.get("strategy", {}).get("first_steps", {}).get("pillagers", {})
	var received := World.new(academy_at)
	_expect(Map.valid(camp.get("tile", "")) and received.restore(client.snapshot) and Strategy.pillagers(received) == camp
		and int(client.snapshot.get("now", 0)) <= academy_at + 5
		and host._worlds[2].building_level("academie") == 1,
		"Le client du bon siège reçoit la case des pillards dans les cinq secondes simulées")
	for order: Array in [["upgrade", ["futaie"]], ["build", ["clos", "jardin"]]]:
		_expect(client.send_order(order[0], order[1]), "Un chantier est envoyé après l’Académie II")
		await _wait(func() -> bool: return not client.busy)
	_expect(client.snapshot.get("jobs", {}).has("construction") and client.snapshot.get("jobs", {}).has("construction_2"),
		"Le serveur et son client enregistrent les deux files")
	await _city_order(client, "upgrade", ["serre"], false, "Deux chantiers sont déjà en cours.")
	await _city_order(client, "upgrade", ["futaie"], false, "Les travaux sont en cours ici.")
	client.free()
	host.free()
	_remove_save(folder)


func _check_weekly_project() -> void:
	var folder := "user://project-test-%s" % Time.get_ticks_usec()
	var port := 32000 + randi_range(0, 9000)
	var host := ProjectHost.new()
	root.add_child(host)
	var started := host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"])
	_expect(started == OK, "Le serveur du projet démarre")
	if started != OK:
		host.free()
		return
	var atlas := host.territory_map
	for placement in [["-1:1", "0:0"], ["1:1", "2:2"]]:
		atlas["cities"][placement[0]] = atlas["cities"][placement[1]].duplicate()
		atlas["cities"][placement[0]].merge({"name": "Bourg " + placement[0], "food": 0.0}, true)
		atlas["tiles"][placement[0]] = {"city": placement[0], "building": "prevot", "level": 1}
	var reports := {1: host._empty_report(), 2: host._empty_report()}
	var first := host._caravan("petit", 1, "1:1", {"vivres": 1_000}, host.clock, host.clock)
	host._deliver_caravan(first, reports)
	_expect(Project.view(host._worlds[1], host.clock)["contributions"].is_empty(),
		"Une livraison symbolique ne valide aucun geste")
	first.merge({"request_id": "premier", "cargo": {"vivres": 25_000}}, true)
	host._deliver_caravan(first, reports)
	_expect(Project.view(host._worlds[1], host.clock)["contributions"].size() == 1,
		"Le premier bourg ravitaillé valide seulement la contribution de l’expéditrice")
	_expect(host._save_state(host.clock), "Le premier geste est enregistré avec la vallée")
	var timestamp := host.clock
	host.free()
	host = ProjectHost.new()
	host.clock = timestamp
	root.add_child(host)
	started = host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"])
	_expect(started == OK, "Le serveur reprend le projet après redémarrage")
	if started != OK:
		host.free()
		_remove_save(folder)
		return
	host.clock += 7200
	var second := host._caravan("second", 2, "-1:1", {"vivres": 25_000}, host.clock, host.clock)
	host._deliver_caravan(second, reports)
	_expect(Project.view(host._worlds[1], host.clock)["contributions"].size() == 2,
		"Les contributions se rejoignent même à deux heures d’intervalle")
	for seat in [1, 2]:
		_expect(_project_rewards(host._worlds[seat]) == 1, "La chronique du siège %s reçoit une mention commune" % seat)
	second["request_id"] = "second-encore"
	host._deliver_caravan(second, reports)
	_expect(_project_rewards(host._worlds[1]) == 1 and _project_rewards(host._worlds[2]) == 1,
		"De nouveaux gestes ne répètent pas la récompense")
	var deadline: int = Project.view(host._worlds[1], host.clock)["ends_at"]
	_expect(Project.view(host._worlds[1], deadline - 1)["contributions"].size() == 2
		and Project.view(host._worlds[1], deadline)["contributions"].is_empty()
		and Project.view(host._worlds[1], deadline)["ends_at"] == deadline + Project.WEEK,
		"Le lundi suivant ouvre un nouveau projet de sept jours")
	_check_expedition_contribution(host, deadline)
	host.free()
	_remove_save(folder)


func _check_delivery_threshold() -> void:
	for version in [4, 5]:
		for bourg in [false, true]:
			_check_partial_delivery(version, bourg, 19.9996, true)
			_check_partial_delivery(version, bourg, 19.994, false)


func _check_partial_delivery(version: int, bourg: bool, space: float, qualifies: bool) -> void:
	var host := ProjectHost.new()
	var start := host.clock
	var atlas := Territory.new_map(start, true)
	var sender := CityFixture.established(start)
	var receiver := CityFixture.established(start)
	host.territory_map = atlas
	host._worlds = {1: sender, 2: receiver}
	var day := Daily.day_at(start, int(Time.get_time_zone_from_system()["bias"]))
	Daily.open_day(sender.academy_goals, day, 1, ["caravan"])
	var destination := "2:1" if bourg else "2:2"
	var good := "vivres" if bourg else "fer"
	var scale := 1_000 if bourg else 1
	space *= scale
	var capacity := 180_000.0 if bourg else float(receiver.storage_capacity(good))
	if bourg:
		atlas["cities"][destination] = Territory._settlement("Bourg Lunaire", 0, capacity - space, "2")
		atlas["tiles"][destination] = Territory._plot(destination, "prevot", 1)
	else:
		receiver.resources[good] = capacity - space
	sender.resources[good] = 20.0 * scale
	var order := host._exchange_order(1, [destination, {good: 20 * scale}, "seuil"], "seuil")
	_expect(order.get("ok", false), "P2-03 · La livraison de 20 unités part")
	if not order.get("ok", false):
		host.free()
		return
	var due: int = order["due_at"]
	host._order_requests["1"]["seuil"] = order.merged({"request_id": "seuil"})
	var caravans := host._caravans.duplicate(true)
	if bourg:
		caravans[0]["cargo"][good] = 20
	var exchange := {"caravans": caravans}
	var data := {"version": version, "map": CityFixture.legacy_atlas(atlas), "exchange": exchange,
		"worlds": {"1": CityFixture.legacy_snapshot(sender), "2": CityFixture.legacy_snapshot(receiver)}}
	if version == 4:
		exchange["requests"] = host._order_requests
	else:
		data["requests"] = host._order_requests
	data = JSON.parse_string(JSON.stringify(data))
	host.free()
	var restored := ProjectHost.new()
	var loaded := restored._restore_save(data, "res://.godot", start)
	_expect(loaded and restored._caravans.size() == 1, "P2-03 · Le trajet est repris en v%d" % version)
	if not loaded or restored._caravans.is_empty():
		restored.free()
		return
	var route: Dictionary = restored._caravans[0]
	restored._advance_cities(due)
	if bourg:
		restored.territory_map["cities"][destination]["food"] = capacity - space
	else:
		restored._worlds[2].resources[good] = capacity - space
	var reports := restored._advance_arrivals(due, [route])
	restored._settle_caravan_returns()
	var event: Dictionary = reports[1]["finished"][0]
	var delivery: Dictionary = event["delivery"]
	var status := "Livraison sous le seuil de " + ("20 000 repas" if bourg else "20 unités")
	var amount := ("19 999,6" if qualifies else "19 994") if bourg else ("20" if qualifies else "19,99")
	var detail: String = event["detail"]
	var shared := Activity.delivery_text(event, restored.territory_map["cities"])
	_expect(Goals.has_reward(restored._worlds[1]) == qualifies
		and (not bourg or Project.view(restored._worlds[1], due)["contributions"].has("1") == qualifies),
		"P2-03 · %.4f unités donnent le même résultat au Conseil et au projet en v%d" % [space, version])
	_expect(("a livré " + amount + " " in detail if bourg else detail.begins_with(amount + " unités"))
		and ("a livré " + amount + " ") in shared and (status in detail) != qualifies and (status in shared) != qualifies,
		"P2-03 · La chronique et le bilan affichent la quantité et le résultat du seuil de façon cohérente")
	_expect(is_equal_approx(float(delivery["delivered"][good]), space)
		and is_equal_approx(float(delivery["returned"][good]), 20.0 * scale - space) and restored._caravans.is_empty(),
		"P2-03 · Le calcul du seuil préserve la livraison réelle et le retour du surplus")
	restored.free()


func _check_expedition_contribution(host: ProjectHost, start: int) -> void:
	host.clock = start
	host._advance_valley(start)
	for city: World in host._worlds.values():
		city.strategy_data["units"]["garde"] = 40
		city.strategy_data["heroes"]["runes"] = true
		Strategy.select_hero(city, "runes")
	var atlas := host.territory_map
	var worlds := host._war_worlds()
	var invitation := WarMap.perform(atlas, worlds, "2", ["inviter", "2:0", {"garde": 35}])
	var joined := WarMap.perform(atlas, worlds, "1", ["rejoindre", invitation.get("war_id", ""), {"garde": 35}])
	_expect(joined.get("ok", false), "Les deux cités lancent une expédition commune")
	if not joined.get("ok", false):
		return
	host.clock = int(joined["arrival_at"]) + 24 * 3600
	host._advance_valley(host.clock)
	var contributions: Dictionary = Project.view(host._worlds[1], host.clock)["contributions"]
	_expect(contributions.size() == 1 and contributions.has("2")
		and String(contributions["2"]["text"]).begins_with("Expédition commune gagnée"),
		"La victoire commune compte comme le geste de la cité de tête")
	var gains := [Strategy.hero_xp(host._worlds[1], "runes"), Strategy.hero_xp(host._worlds[2], "runes")]
	_expect(gains[0] > 0 and gains[0] == gains[1] and gains[0] >= Progress.battle_xp("victory", 1),
		"Héros · les deux héros d’une expédition commune gagnent l’XP de la victoire (%s)" % [gains])


func _project_rewards(world: World) -> int:
	return world.chronicle.filter(func(event: Dictionary) -> bool: return event["title"] == Project.REWARD).size()


func _check_save_generations() -> void:
	var folder := "user://valley-generations-test-%s" % Time.get_ticks_usec()
	var path := folder.path_join(Session.SAVE_FILE)
	var staged := path + ".next"
	var port := 32000 + randi_range(0, 9000)
	var host := TestHost.new()
	root.add_child(host)
	_expect(host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"]) == OK,
		"B02 · la première génération est créée")
	var clock := host.clock
	host.free()
	var main: Dictionary = _read_save(path)
	if main.is_empty():
		_remove_save(folder)
		return
	var next := main.duplicate(true)
	next["worlds"]["1"]["levels"]["academie"] = 2
	next["worlds"]["2"]["levels"]["academie"] = 3

	FileAccess.open(staged, FileAccess.WRITE).store_string("{")
	await _check_recovered_valley(folder, port, clock, [1, 1], "")
	_write_json(staged, next)
	FileAccess.open(path, FileAccess.WRITE).store_string("{")
	await _check_recovered_valley(folder, port, clock, [2, 3], ".next")

	host = TestHost.new()
	root.add_child(host)
	var started := host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"])
	_expect(started == OK, "B02 · la génération reprise est à nouveau lisible dans le principal")
	if started == OK:
		host._worlds[1].levels["academie"] = 3
		host._worlds[2].levels["academie"] = 4
		_expect(host._save_state(clock), "B02 · une nouvelle écriture conserve la génération précédente")
	host.free()
	if started == OK:
		FileAccess.open(path, FileAccess.WRITE).store_string("{")
		FileAccess.open(staged, FileAccess.WRITE).store_string("{")
		await _check_recovered_valley(folder, port, clock, [2, 3], ".previous")
		await _check_recovered_valley(folder, port, clock, [2, 3], "")
	_remove_save(folder)


func _check_invalid_bourgs() -> void:
	var folder := "user://valley-invalid-bourg-test-%s" % Time.get_ticks_usec()
	var path := folder.path_join(Session.SAVE_FILE)
	var port := 32000 + randi_range(0, 9000)
	var clock := 1_800_000_000
	var atlas := Territory.new_map(clock, true)
	atlas["cities"]["2:1"] = {"seat": "2", "name": "Bourg Lunaire",
		"population": 12_000, "food": 150_500.0, "specialty": "equilibre"}
	atlas["tiles"]["2:1"] = {"city": "2:1", "building": "prevot", "level": 1}
	var healthy := {"version": 2, "map": CityFixture.legacy_atlas(atlas), "worlds": {
		"1": CityFixture.legacy_snapshot(CityFixture.established(clock)), "2": CityFixture.legacy_snapshot(CityFixture.established(clock))}}
	_expect(DirAccess.make_dir_recursive_absolute(folder) == OK, "I10 · le dossier de test est créé")
	_write_json(path + ".previous", healthy)
	for values in [[-7, -4.0], [3.5, 150.5], [12, -4.0], [-7, 150.5]]:
		var invalid := healthy.duplicate(true)
		var bourg: Dictionary = invalid["map"]["cities"]["2:1"]
		bourg["population"] = values[0]
		bourg["food"] = values[1]
		_write_json(path, invalid)
		_write_json(path + ".next", invalid)
		await _check_recovered_valley(folder, port, clock, [1, 1], ".previous", atlas["cities"]["2:1"])
	_remove_save(folder)


func _check_recovered_valley(folder: String, port: int, clock: int, levels: Array,
		source: String, bourg := {}) -> void:
	var host := TestHost.new()
	host.clock = clock
	root.add_child(host)
	var started := host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"])
	_expect(started == OK, "La vallée redémarre avec la génération %s" % (source if not source.is_empty() else "principale"))
	if started == OK:
		for seat in [1, 2]:
			var client := Session.new()
			root.add_child(client)
			client.join("127.0.0.1", port, seat, "forme-une" if seat == 1 else "forme-deux")
			await _wait(func() -> bool: return client.state == "connected")
			_expect(client.snapshot.get("levels", {}).get("academie") == levels[seat - 1],
				"La cité %s reçoit le niveau de la génération retenue" % seat)
			_expect(client.message.is_empty() if source.is_empty() else source in client.message,
				"La cité %s reçoit l’avis de reprise attendu" % seat)
			if not bourg.is_empty():
				var restored: Dictionary = client.territory_map.get("cities", {}).get("2:1", {})
				_expect(restored.get("population") == bourg["population"] and restored.get("food") == bourg["food"],
					"I10 · la cité %s reçoit les effectifs et les vivres de la génération saine (%s / %s)" % [seat, restored, bourg])
			client.free()
	host.free()


func _check_completion_write_failure() -> void:
	var folder := "user://valley-completion-test-%s" % Time.get_ticks_usec()
	var path := folder.path_join(Session.SAVE_FILE)
	var port := 32000 + randi_range(0, 9000)
	var host := TestHost.new()
	var client := Session.new()
	root.add_child(host)
	root.add_child(client)
	var started := host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"])
	_expect(started == OK, "I02 · le serveur de test démarre")
	if started == OK:
		client.join("127.0.0.1", port, 1, "forme-une")
		await _wait(func() -> bool: return client.state == "connected")
		_expect(client.send_order("upgrade", ["futaie"]), "I02 · l’ordre de construction est envoyé")
		await _wait(func() -> bool: return not client.busy)
		var checkpoint: Dictionary = _read_save(path).get("worlds", {}).get("1", {})
		var job: Dictionary = checkpoint.get("jobs", {}).get("construction", {})
		_expect(not job.is_empty() and checkpoint.get("levels", {}).get("futaie") == 0,
			"I02 · le chantier en cours est enregistré au niveau 0")
		if not job.is_empty():
			host.clock = int(job["end"]) - 1
			await _refresh_report(client)
			checkpoint = _read_save(path).get("worlds", {}).get("1", {})
			_expect(checkpoint.get("now") == host.clock, "I02 · le point de reprise est enregistré juste avant la fin")
			var staged := path + ".next"
			_expect(DirAccess.make_dir_absolute(staged) == OK, "I02 · l’écriture temporaire est bloquée")
			host.clock = int(job["end"])
			var failed := await _refresh_report(client)
			_expect(client.snapshot.get("levels", {}).get("futaie") == 0
				and client.snapshot.get("jobs", {}).has("construction")
				and failed.get("finished") == [] and "temporairement" in client.message,
				"I02 · l’actualisation signale l’échec temporaire sans annoncer la fin du chantier")
			_expect(_read_save(path).get("worlds", {}).get("1") == checkpoint,
				"I02 · le point de reprise reste sur disque")
			DirAccess.remove_absolute(staged)
			var committed := await _refresh_report(client)
			var saved: Dictionary = _read_save(path).get("worlds", {}).get("1", {})
			_expect(client.snapshot.get("levels", {}).get("futaie") == 1 and saved.get("levels", {}).get("futaie") == 1
				and not saved.get("jobs", {}).has("construction") and not committed.get("finished", []).is_empty()
				and client.message.is_empty(), "I02 · la fin du chantier est annoncée après son écriture")
			var repeated := await _refresh_report(client)
			_expect(repeated.get("finished") == [], "I02 · la fin du chantier n’est annoncée qu’une fois")
	client.free()
	host.free()
	_remove_save(folder)


func _refresh_report(client: Session) -> Dictionary:
	var replies := []
	var collect := func(update: Dictionary) -> void: replies.append(update["report"])
	client.updated.connect(collect)
	client.refresh()
	await _wait(func() -> bool: return not replies.is_empty())
	client.updated.disconnect(collect)
	return replies[0] if not replies.is_empty() else {}


func _read_save(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _check_hex_map() -> void:
	var folder := "user://valley-hex-test-%s" % Time.get_ticks_usec()
	var port := 32000 + randi_range(0, 9000)
	var host := TestHost.new()
	var first := Session.new()
	var second := Session.new()
	root.add_child(host)
	root.add_child(first)
	root.add_child(second)
	_expect(host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"]) == OK, "Le serveur de la carte hexagonale démarre")
	for city: World in host._worlds.values():
		CityFixture.develop(city)
	first.join("127.0.0.1", port, 1, "forme-une")
	second.join("127.0.0.1", port, 2, "forme-deux")
	await _wait(func() -> bool: return first.state == "connected" and second.state == "connected")
	if first.state != "connected" or second.state != "connected":
		_expect(false, "Les deux clients reçoivent la carte hexagonale du serveur")
		first.free()
		second.free()
		host.free()
		_remove_save(folder)
		return
	var atlas := first.territory_map
	_expect(atlas == second.territory_map, "Les deux sièges reçoivent la même carte")
	_expect(atlas["kingdoms"].get("2:-2", {}).get("id") == "cendres", "Cendrecime figure sur la carte commune")
	await _hex_order(first, ["claim", "-1:0", "2:2"], false)
	await _hex_order(first, ["claim", "1:0", "0:0"], true)
	await _hex_order(second, ["claim", "2:1", "2:2"], true)
	# L’effort se mesure depuis la ville qui rattache : 40 pour le premier anneau des deux capitales
	# (Lunargent payait 44 quand la distance partait de 0:0), dans les deux instantanés.
	for view: Dictionary in [second.territory_map, host.territory_map]:
		var pending: Dictionary = view["seats"]
		_expect(pending["1"]["claims"].get("0:0", {}).get("remaining") == 40.0
			and pending["2"]["claims"].get("2:2", {}).get("remaining") == 40.0,
			"Les deux sièges paient 40 pour une case collée à leur capitale (%s, %s)" %
			[pending["1"]["claims"].get("0:0"), pending["2"]["claims"].get("2:2")])
	await _hex_order(second, ["accelerate_claim", "1:0"], false)
	host._worlds[1].resources["ecus"] = 100.0
	await _hex_order(first, ["accelerate_claim", "1:0"], true)
	_expect(first.territory_map["seats"]["1"]["claims"]["0:0"]["remaining"] == 20.0
		and first.snapshot["resources"]["ecus"] < 100.0,
		"Le serveur facture l’accélération au siège qui rattache la case et publie le nouvel effort")
	host.clock += 60
	second.refresh()
	await _wait(func() -> bool: return second.snapshot["now"] == host.clock)
	atlas = second.territory_map
	_expect(atlas["tiles"].get("1:0", {}).get("city") == "0:0", "Le second siège voit la case rattachée par le premier")
	_expect(atlas["tiles"].get("2:1", {}).get("city") == "2:2", "Le second siège rattache une case sur la même carte")
	var completions := []
	var on_updated := func(update: Dictionary) -> void: completions.append_array(update["report"]["finished"])
	first.updated.connect(on_updated)
	first.refresh()
	await _wait(func() -> bool: return first.snapshot["now"] == host.clock)
	first.updated.disconnect(on_updated)
	_expect(completions.any(func(event: Dictionary) -> bool: return event["title"] == "Rattachement · Bois des Lanternes"),
		"Le premier siège reçoit son achèvement même si le second a actualisé la carte en premier")
	var first_stock: Dictionary = first.snapshot["resources"].duplicate()
	var second_stock: Dictionary = second.snapshot["resources"].duplicate()
	await _hex_order(first, ["build", "2:1", "prevot"], false)
	await _hex_order(first, ["build", "1:0", 5], false)
	await _hex_order(first, ["claim", "1:1", "0:0"], true)
	await _hex_order(second, ["claim", "1:1", "2:2"], false)
	_expect(first.snapshot["resources"] == first_stock, "Un ordre refusé préserve le stock du demandeur")
	var staged := folder.path_join(Session.SAVE_FILE + ".next")
	_expect(DirAccess.make_dir_absolute(staged) == OK, "Le test rend l’écriture temporairement impossible")
	await _hex_order(first, ["build", "1:0", "scierie"], false)
	_expect(first.snapshot["resources"] == first_stock and first.territory_map["seats"]["1"]["work"].is_empty(),
		"Un échec d’écriture annule le chantier et le débit")
	DirAccess.remove_absolute(staged)
	await _hex_order(first, ["build", "1:0", "scierie"], true)
	second.refresh()
	await _wait(func() -> bool: return second.territory_map == first.territory_map)
	_expect(second.snapshot["resources"] == second_stock, "Le chantier du premier siège ne dépense aucune ressource du second")
	_expect(is_equal_approx(first.snapshot["resources"]["bois"], first_stock["bois"] - 18), "La scierie est payée par le premier siège")
	first_stock = first.snapshot["resources"].duplicate()
	await _hex_order(second, ["build", "2:1", "prevot"], true)
	first.refresh()
	await _wait(func() -> bool: return first.territory_map == second.territory_map)
	_expect(first.snapshot["resources"] == first_stock, "Le chantier du second siège ne dépense aucune ressource du premier")
	_expect(is_equal_approx(second.snapshot["resources"]["bois"], second_stock["bois"] - 36), "Le prévôt est payé par le second siège")
	_expect(not first.snapshot["strategy"].has("territoires_hexagones"), "Les sauvegardes des cités ne contiennent pas de carte parallèle")
	atlas = first.territory_map
	_expect(atlas["seats"]["1"]["work"].has("0:0") and atlas["seats"]["2"]["work"].has("2:2"), "Les deux chantiers figurent dans le même instantané")
	first.free()
	second.free()
	var clock := host.clock
	host.free()

	host = TestHost.new()
	host.clock = clock
	first = Session.new()
	root.add_child(host)
	root.add_child(first)
	_expect(host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"]) == OK, "Le serveur recharge la carte")
	first.join("127.0.0.1", port, 1, "forme-une")
	await _wait(func() -> bool: return first.state == "connected")
	var restored := first.territory_map
	_expect(restored.get("seats", {}).size() == 2, "Les deux sièges sont présents après relance")
	if restored.is_empty():
		first.free()
		host.free()
		_remove_save(folder)
		return
	for seat in ["1", "2"]:
		var capital: String = atlas["seats"][seat]["capital"]
		var job: Dictionary = restored["seats"][seat]["work"].get(capital, {})
		var original: Dictionary = atlas["seats"][seat]["work"][capital]
		_expect(job.get("kind") == original["kind"] and job.get("tile") == original["tile"] and job.get("end") == original["end"],
			"Le chantier du siège %s et sa date survivent à la relance" % seat)
		_expect(restored["tiles"].get(original["tile"], {}).get("city") == capital,
			"La case rattachée par le siège %s survit à la relance" % seat)
	_expect(is_equal_approx(first.snapshot["resources"]["bois"], first_stock["bois"]), "Le débit du chantier survit avec la carte")
	host.clock += 120
	first.refresh()
	await _wait(func() -> bool: return first.snapshot["now"] == host.clock)
	atlas = first.territory_map
	_expect(atlas["tiles"].get("1:1", {}).get("city") == "0:0", "Le rattachement en attente reprend pour le seul siège qui l’a lancé")
	_expect(atlas["tiles"]["1:0"]["building"] == "scierie", "Le chantier du premier siège s’achève")
	_expect(atlas["cities"].get("2:1", {}).get("seat") == "2", "Le bourg du second siège s’achève sans que ce siège soit connecté")
	await _hex_order(first, ["supply", "2:1"], false)
	first.free()
	host.free()
	_remove_save(folder)


## Cité établie (12 habitants, Académie 1 : capacité 8) sans production ni départ :
## la population reste fixe pendant tout le test.
func _steady_city(at: int) -> World:
	var city := CityFixture.established(at)
	for site: String in city.worker_assignments():
		city.release_workers(site, int(city.worker_assignments()[site]))
	city.resources["vivres"] = 10_000_000.0
	Strategy.ensure(city)
	return city


## Mêmes décalages autour de la capitale : la ferme de départ (0, 1) plus huit cases, dont
## la plus lointaine à trois cases. Neuf cases tenues pour une capacité de 8.
const INFLUENCE_OFFSETS := [Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(-1, 1),
	Vector2i(2, 0), Vector2i(2, -1), Vector2i(3, -1)]


func _hold_ring(atlas: Dictionary, capital: String) -> String:
	var center := Map.coordinates(capital)
	for offset: Vector2i in INFLUENCE_OFFSETS:
		atlas["tiles"][Map.key(center + offset)] = {"city": capital, "building": "", "level": 0}
	return Map.key(center + Vector2i(3, -1))


func _check_influence_rule() -> void:
	var start := 1_800_000_000
	var session := Session.new()
	session.territory_map = Territory.new_map(start, true)
	var first := _steady_city(start)
	var second := _steady_city(start)
	session._worlds = {1: first, 2: second}
	var far := _hold_ring(session.territory_map, "2:2")
	var solo := _steady_city(start)
	var solo_map: Dictionary = Territory.map_state(solo)
	var solo_far := _hold_ring(solo_map, "0:0")
	var reports := session._advance_cities(start + 1)
	Actions.advance(solo, start + 1)
	var plots: Dictionary = session.territory_map["tiles"]
	_expect(int(plots[far].get(Influence.SINCE, 0)) == start + 1, "Le serveur rend instable la case la plus lointaine du second siège")
	_expect(int(solo_map["tiles"][solo_far].get(Influence.SINCE, 0)) == start + 1,
		"La même situation rend la même case instable en solo")
	_expect(reports[2]["finished"].any(func(event: Dictionary) -> bool: return String(event["title"]).begins_with("Case instable")),
		"Le second siège reçoit l’entrée en instabilité dans sa Chronique")
	_expect(not reports[1]["finished"].any(func(event: Dictionary) -> bool: return String(event["title"]).begins_with("Case ")),
		"Le premier siège, dans sa capacité, n’est pas concerné")
	# Le client lit la carte et sa cité dans l’instantané : il retrouve le bilan du serveur.
	var view: Dictionary = JSON.parse_string(JSON.stringify(session.territory_map))
	var client := World.new(start)
	_expect(client.restore(JSON.parse_string(JSON.stringify(second.snapshot()))), "Le client relit sa cité")
	var server_report := Influence.report(session.territory_map, "2", second.population, second.building_level("academie"))
	var client_report := Influence.report(view, "2", client.population, client.building_level("academie"))
	_expect(server_report == client_report and Influence.label(client_report) == "Influence 9 / 8",
		"L’instantané donne au client le même bilan d’influence que le serveur")
	_expect(Influence.is_unstable(view["tiles"][far]), "L’instantané marque la case instable")
	session._advance_cities(start + 1 + 24 * 3600 - 1)
	Actions.advance(solo, start + 1 + 24 * 3600 - 1)
	_expect(plots.has(far) and solo_map["tiles"].has(solo_far), "Ni la vallée ni le solo ne perdent la case avant 24 h")
	reports = session._advance_cities(start + 1 + 24 * 3600)
	Actions.advance(solo, start + 1 + 24 * 3600)
	_expect(not plots.has(far) and not solo_map["tiles"].has(solo_far),
		"La case est perdue au même instant en vallée et en solo")
	_expect(reports[2]["finished"].any(func(event: Dictionary) -> bool: return String(event["title"]).begins_with("Case perdue")),
		"Le serveur inscrit la perte dans la Chronique du second siège")
	_expect(Territory.valid_map(session.territory_map, ["1", "2"]), "La carte partagée reste valide")
	session.free()


func _hex_order(client: Session, args: Array, accepted: bool) -> void:
	await _city_order(client, "territoire", args, accepted)


func _check_subsidy(host: TestHost, first: Session, second: Session) -> void:
	var payer: World = host._worlds[1]
	var recipient: World = host._worlds[2]
	payer.resources["ecus"] = 500.0
	var before := float(recipient.resources["ecus"])
	var order := ["don", "2", "", 300]
	var receipt := "subside-essai"
	_expect(first.send_order("subside", order, receipt), "Le don part au serveur")
	await _wait(func() -> bool: return not first.busy)
	second.refresh()
	await _wait(func() -> bool: return float(second.snapshot["resources"]["ecus"]) == before + 300.0)
	_expect(first.snapshot["resources"]["ecus"] == 200 and second.snapshot["resources"]["ecus"] == before + 300.0,
		"La vallée débite le siège authentifié et crédite l’autre joueur immédiatement")
	_expect(first.send_order("subside", order, receipt), "Le client peut renvoyer le même ordre")
	await _wait(func() -> bool: return not first.busy)
	_expect(recipient.resources["ecus"] == before + 300.0, "Renvoyer le même ordre ne double pas le don")
	await _city_order(first, "subside", ["don", "2", "", 201], false)
	_expect(payer.resources["ecus"] == 200 and recipient.resources["ecus"] == before + 300.0,
		"Un subside trop cher laisse les deux stocks intacts")


func _city_order(client: Session, command: String, args: Array, accepted: bool, message := "") -> void:
	var result := {}
	var on_updated := func(update: Dictionary) -> void: result.merge(update["order"], true)
	client.updated.connect(on_updated)
	_expect(client.send_order(command, args), "L’ordre %s est envoyé" % command)
	await _wait(func() -> bool: return not client.busy)
	client.updated.disconnect(on_updated)
	_expect(result.get("ok") == accepted and not result.get("message", "").is_empty(),
		"L’ordre %s %s reçoit le résultat attendu et un motif" % [command, args])
	if not message.is_empty():
		_expect(result.get("message") == message, "Motif de refus précis : %s" % message)


func _check_refusals(host: TestHost, client: Session) -> void:
	var city: World = host._worlds[1]
	city.resources["bois"] = World.BUILDINGS["serre"]["cost"]["bois"] + 5.2
	await _city_order(client, "caravane", ["2:2", {"bois": 30}, "manque-bois"], false,
		"Il vous manque 25 bois à la capitale. Réduisez le chargement avec −.")
	await _city_order(client, "territoire", ["rename", "0:0", "Lunargent"], false,
		"Ce nom est déjà utilisé. Choisissez-en un autre.")
	# Routes commerciales : le serveur refuse avec un motif précis, puis ouvre la route ; l’instantané la montre.
	await _city_order(client, "trade", ["aube", "bois", "sell", 3], false, "Ordre de cité inconnu.")
	await _city_order(client, "commerce", ["ouvrir", "-3:0"], false,
		"Construisez un marché, dans la capitale ou sur une case, pour ouvrir une route.")
	city.lots["porte"] = "marche"
	city.lot_levels["porte"] = 1
	await _city_order(client, "commerce", ["ouvrir", "-3:0"], true)
	await _city_order(client, "commerce", ["ouvrir", "2:-2"], false,
		"Vos marchés tiennent déjà 1 route. Améliorez-les ou bâtissez-en un autre.")
	var routes: Dictionary = client.territory_map.get(Commerce.KEY, {}).get("routes", {})
	var mine := routes.values().filter(func(route: Dictionary) -> bool: return route["owner"] == "1")
	_expect(mine.size() == 1 and mine[0]["market"] == "-3:0" and int(mine[0]["trip_due_at"]) > city.now,
		"Vallée · la route ouverte par le serveur apparaît dans l’instantané de la carte")


## Une vallée créée dans `geography` garde sa géographie, ses exploitations et sa
## caravane en vol après un redémarrage du serveur. L’historique reste sans identifiant.
func _check_geography_reload(geography: String) -> void:
	var label := "Vallée %s · " % geography
	var folder := "user://valley-geography-%s-%s" % [geography, Time.get_ticks_usec()]
	var port := 32000 + randi_range(0, 9000)
	var pinned := Map.new_games
	Map.new_games = geography
	var host := TestHost.new()
	root.add_child(host)
	var started := host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"])
	Map.new_games = pinned
	_expect(started == OK, label + "le serveur démarre une nouvelle vallée")
	if started != OK:
		host.free()
		_remove_save(folder)
		return
	var start: Array = Map.capitals(geography)["2"]
	_expect(Map.profile_of(host.territory_map) == geography and host.territory_map.has(Map.GEOGRAPHY_KEY) == (geography != Map.HISTORIC),
		label + "la carte porte sa géographie")
	_expect(host.territory_map["seats"]["2"]["capital"] == start[0] and host.territory_map["tiles"].get(start[2], {}).get("building") == "ferme",
		label + "Lunargent et sa ferme sont à leur place")
	for city: World in host._worlds.values():
		CityFixture.develop(city)
	host._worlds[1].resources["fer"] = 40.0
	var first := Session.new()
	var second := Session.new()
	root.add_child(first)
	root.add_child(second)
	first.join("127.0.0.1", port, 1, "forme-une")
	second.join("127.0.0.1", port, 2, "forme-deux")
	await _wait(func() -> bool: return first.state == "connected" and second.state == "connected")
	_expect(first.state == "connected" and second.state == "connected", label + "les deux clients se connectent")
	if first.state == "connected" and second.state == "connected":
		for client: Session in [first, second]:
			_expect(Map.profile_of(client.territory_map) == geography and client.territory_map["seats"]["2"]["capital"] == start[0],
				label + "chaque client reçoit la géographie de la vallée")
		_expect(Map.active == geography, label + "le client affiche la géographie reçue")
		await _hex_order(second, ["workers", start[2], "1"], true)
		var cells := Map.distance(Vector2i.ZERO, Map.coordinates(start[0]))
		var route := {}
		var collect := func(update: Dictionary) -> void: route.merge(update["order"], true)
		first.updated.connect(collect)
		first.send_order("caravane", [start[0], {"fer": 10}, "geographie"], "geographie")
		await _wait(func() -> bool: return not first.busy)
		first.updated.disconnect(collect)
		_expect(route.get("ok") == true and route.get("due_at") == host.clock + Session.CARAVAN_BASE_SECONDS
			+ cells * Session.CARAVAN_SECONDS_PER_HEX, label + "la caravane suit la distance entre les deux sièges")
	var before := {"tiles": host.territory_map["tiles"].duplicate(true), "cities": host.territory_map["cities"].duplicate(true),
		"kingdoms": host.territory_map["kingdoms"].duplicate(true), "caravans": host._caravans.duplicate(true),
		"resources": [host._worlds[1].resources.duplicate(), host._worlds[2].resources.duplicate()],
		"workers": host._worlds[2].worker_assignments()}
	var saved: Dictionary = _read_save(folder.path_join(Session.SAVE_FILE))
	_expect(Map.profile_of(saved.get("map", {})) == geography, label + "la sauvegarde garde la géographie")
	first.free()
	second.free()
	host.free()
	Map.use(Map.HISTORIC)
	host = TestHost.new()
	root.add_child(host)
	_expect(host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"]) == OK, label + "le serveur reprend la vallée")
	_expect(Map.profile_of(host.territory_map) == geography and Map.active == geography, label + "la reprise garde la géographie")
	var after := {"tiles": host.territory_map["tiles"], "cities": host.territory_map["cities"], "kingdoms": host.territory_map["kingdoms"]}
	# La sauvegarde JSON rend les entiers en flottants : comparer les deux formes sérialisées.
	_expect(_as_json(after) == _as_json({"tiles": before["tiles"], "cities": before["cities"], "kingdoms": before["kingdoms"]}),
		label + "propriétaires et noms intacts après reprise")
	_expect(_as_json(host._caravans) == _as_json(before["caravans"]) and before["caravans"].size() == 1
		and host._caravans[0]["destination"] == start[0], label + "la caravane en vol garde son échéance et sa destination")
	_expect([host._worlds[1].resources, host._worlds[2].resources] == before["resources"]
		and host._worlds[2].worker_assignments() == before["workers"] and before["workers"].get(start[2]) == 1,
		label + "stocks et exploitation intacts après reprise")
	host.free()
	Map.use(Map.HISTORIC)
	_remove_save(folder)


func _as_json(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value))


## Un seul monde : les capitales d’une vallée neuve portent les noms de la configuration locale du Mac
## (Pandagart et Lunargent sinon), restent renommables en jeu, et ne changent plus au redémarrage.
func _check_capital_names() -> void:
	var folder := "user://valley-capitals-test-%s" % Time.get_ticks_usec()
	var port := 32000 + randi_range(0, 9000)
	var host := TestHost.new()
	host.capital_names = PackedStringArray(["  Eresh ", "Guira"])
	root.add_child(host)
	_expect(host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"]) == OK, "Capitales · la vallée neuve démarre")
	_expect(host.territory_map["cities"][host._capital(1)]["name"] == "Eresh"
		and host.territory_map["cities"][host._capital(2)]["name"] == "Guira",
		"Capitales · siège 1 « Eresh », siège 2 « Guira » à la création")
	var renamed := Territory.name_capital(host.territory_map, "2", "Guira-la-Claire")
	_expect(renamed["ok"] and host.territory_map["cities"][host._capital(2)]["name"] == "Guira-la-Claire",
		"Capitales · elles restent renommables avec les règles du jeu")
	_expect(host._save_state(host.clock), "Capitales · la vallée est enregistrée")
	host.free()
	host = TestHost.new()
	host.capital_names = PackedStringArray(["Autre", "Nom"])
	root.add_child(host)
	_expect(host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"]) == OK, "Capitales · la vallée redémarre")
	_expect(host.territory_map["cities"][host._capital(1)]["name"] == "Eresh"
		and host.territory_map["cities"][host._capital(2)]["name"] == "Guira-la-Claire",
		"Capitales · un redémarrage ne renomme pas une vallée existante")
	host.free()
	_remove_save(folder)

	folder = "user://valley-capitals-default-%s" % Time.get_ticks_usec()
	host = TestHost.new()
	host.capital_names = PackedStringArray(["", "x"])
	root.add_child(host)
	_expect(host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"]) == OK, "Capitales · vallée sans noms valides")
	_expect(host.territory_map["cities"][host._capital(1)]["name"] == "Pandagart"
		and host.territory_map["cities"][host._capital(2)]["name"] == "Lunargent",
		"Capitales · sans réglage (ou nom refusé), Pandagart et Lunargent par défaut")
	host.free()
	_remove_save(folder)


## Fichier de liaison déposé par le déploiement et mode de lancement (scripts/valley_link.gd).
func _check_link_file() -> void:
	var folder := "user://valley-link-test-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join(Link.FILE)
	_expect(Link.detect(folder, PackedStringArray(), true) == {"kind": Link.UNLINKED, "link": {}},
		"Liaison · un iPhone sans fichier n’est relié à aucune cité")
	_expect(Link.detect(folder, PackedStringArray(), false)["kind"] == Link.SOLO,
		"Liaison · le PC sans argument garde la démonstration locale")
	# Même format que tools/macos/liaison-ios.sh (code avec guillemet et barre oblique protégés).
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("[liaison]\n\naddress=\"192.168.1.20\"\nport=24422\nseat=1\ncode=\"code\\\"un\\\\secret\"\n")
	file.close()
	var linked := Link.detect(folder, PackedStringArray(), true)
	_expect(linked["kind"] == Link.VALLEY and linked["link"] == {"address": "192.168.1.20", "port": 24422, "seat": 1,
		"code": "code\"un\\secret"}, "Liaison · le fichier du Mac donne adresse, port, siège et code")
	_expect(Link.detect(folder, PackedStringArray(), false)["kind"] == Link.SOLO,
		"Liaison · sur PC, la liaison seule ne remplace pas la démonstration")
	var chosen := Link.detect(folder, PackedStringArray(["--siege=2", "--code=forme-deux", "--vallee=mac-mini.local:24500"]), false)
	_expect(chosen["kind"] == Link.VALLEY and chosen["link"] == {"address": "mac-mini.local", "port": 24500, "seat": 2,
		"code": "forme-deux"}, "Liaison · sur PC, --siege, --vallee et --code choisissent la cité")
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("[liaison]\n\naddress=\"192.168.1.20\"\nport=24422\nseat=3\ncode=\"court\"\n")
	file.close()
	_expect(Link.detect(folder, PackedStringArray(), true)["kind"] == Link.UNLINKED,
		"Liaison · un fichier invalide (siège, code) ne relie pas l’iPhone")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(folder)


func _remove_save(folder: String) -> void:
	for seat in [1, 2]:
		for slot in ["a.json", "b.json"]:
			DirAccess.remove_absolute(folder.path_join("cite-%s" % seat).path_join(slot))
		DirAccess.remove_absolute(folder.path_join("cite-%s" % seat))
	for file in [Session.SAVE_FILE, Session.SAVE_FILE + ".next", Session.PREVIOUS_SAVE, "territoires.json"]:
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


func _wait(condition: Callable) -> void:
	var until := Time.get_ticks_msec() + 20000  # Large : la vérification tourne parfois sur une machine chargée.
	while not condition.call() and Time.get_ticks_msec() < until:
		await process_frame


func _check_legacy_save(source: String) -> void:
	var folder := "user://valley-legacy-test-%s" % Time.get_ticks_usec()
	var path := folder.path_join(Session.SAVE_FILE)
	var host := TestHost.new()
	var now := host.clock
	var legacy := {"epoch": now - 60, "claims": {
		"prairie_lunaire": {"owner": "2", "at": now - 60},
		"futaies_basses": {"owner": "1", "at": now - 50},
	}}
	var atlas := Territory.new_map(now, true)
	var occupied := {"city": "2:2", "building": "scierie", "level": 1}
	var standalone := source == "standalone"
	_expect(DirAccess.make_dir_recursive_absolute(folder) == OK, "Le dossier de sauvegarde serveur est accessible")
	if source != "embedded":
		_write_json(folder.path_join("territoires.json"), legacy)
	if not standalone:
		var worlds := {}
		for seat in ["1", "2"]:
			var saved := CityFixture.established(now).snapshot()
			saved["strategy"]["frontier_harvest"] = {"futaies_basses": now - 25}
			saved["strategy"]["frontier"] = {"epoch": now, "claims": {}}
			worlds[seat] = CityFixture.legacy_world(saved)
		atlas["tiles"]["1:0"] = occupied
		# Reste lancé sous une ancienne règle (la règle actuelle donnerait 40) : il ne doit pas sauter.
		atlas["seats"]["1"]["claims"]["0:0"] = {"tile": "1:-1", "start": now, "remaining": 58.0}
		var old_save := {"version": 1, "map": CityFixture.legacy_atlas(atlas), "worlds": worlds}
		if source == "embedded":
			old_save["frontier"] = legacy
		_write_json(path, old_save)
	var port := 32000 + randi_range(0, 9000)
	root.add_child(host)
	var started := host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"])
	_expect(started == OK, "Le serveur charge l’ancienne sauvegarde %s" % source)
	if started != OK:
		host.free()
		_remove_save(folder)
		return
	var client := Session.new()
	root.add_child(client)
	client.join("127.0.0.1", port, 1, "forme-une")
	await _wait(func() -> bool: return client.state == "connected")
	_expect(client.state == "connected", "Un client peut rejoindre la vallée migrée")
	var migrated := client.territory_map
	_expect(_tile_seat(migrated, "1:0" if standalone else "1:1") == "1", "Le premier avant-poste rejoint la case libre attendue")
	_expect(_tile_seat(migrated, "2:1") == "2", "Le second avant-poste appartient au siège 2")
	if not standalone:
		var plot: Dictionary = migrated.get("tiles", {}).get("1:0", {})
		_expect(_tile_seat(migrated, "1:0") == "2" and plot.get("building") == "scierie" and plot.get("level") == 1,
			"Le bâtiment déjà présent reste au siège 2")
		_expect(not migrated.get("tiles", {}).has("1:-1"), "Une case en cours de rattachement reste réservée")
		_expect(migrated.get("seats", {}).get("1", {}).get("claims", {}).get("0:0", {}).get("remaining") == 58.0,
			"La revendication en cours garde son effort restant au chargement")
	var strategy: Dictionary = client.snapshot.get("strategy", {})
	_expect(client.get("frontier") == null and not strategy.has("frontier") and not strategy.has("frontier_harvest"),
		"Le client reçoit la carte et une sauvegarde débarrassée de l’ancien registre")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	_expect(saved.get("version") == Session.SAVE_VERSION and not saved.has("frontier"), "La carte migrée est enregistrée au format courant")
	client.free()
	host.free()
	host = TestHost.new()
	root.add_child(host)
	_expect(host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"]) == OK, "La sauvegarde migrée est relue")
	var reopened: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	_expect(reopened == saved, "La relance n’applique pas une seconde migration")
	host.free()
	_remove_save(folder)


func _tile_seat(atlas: Dictionary, id: String) -> String:
	var city: String = atlas.get("tiles", {}).get(id, {}).get("city", "")
	return atlas.get("cities", {}).get(city, {}).get("seat", "")


func _write_json(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	_expect(file != null, "Le test peut écrire " + path.get_file())
	if file != null:
		file.store_string(JSON.stringify(data))
		file.close()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)
