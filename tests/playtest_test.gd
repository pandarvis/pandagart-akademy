extends "res://tests/support/muted_scene_tree.gd"

const Clock = preload("res://scripts/game_clock.gd")
const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const TerritoryMap = preload("res://scripts/territory_map.gd")
const Simulation = preload("res://tools/playtest/simulation.gd")
const Robot = preload("res://tools/playtest/robot.gd")
const CampaignReport = preload("res://tools/playtest/campaign_report.gd")
const Report = preload("res://tools/playtest/report.gd")
const Actions = preload("res://scripts/city_actions.gd")
const CityFixture = preload("res://tests/support/city_fixture.gd")
const START := 1_800_000_000

class Solo extends "res://scripts/game.gd":
	var tick := 0
	var wall := START

	func _monotonic_msec() -> int:
		return tick

	func _wall_timestamp() -> int:
		return wall


class Valley extends "res://scripts/game_valley.gd":
	var tick := 0
	var wall_msec := START * 1000

	func _monotonic_msec() -> int:
		return tick

	func _wall_msec() -> int:
		return wall_msec


var failures := 0


func _initialize() -> void:
	# Ces scénarios sont écrits sur la géographie historique ; la vallée v2 a ses propres tests.
	TerritoryMap.new_games = TerritoryMap.HISTORIC
	_run.call_deferred()


func _run() -> void:
	_check_mass_recruitment()
	_check_tgn3_journal()
	_check_tgn4_scenarios()
	_check_clock()
	_check_solo_restart()
	_check_valley_restart()
	_check_profiles()
	_check_territory_preparation()
	_check_map_protocol()
	if failures == 0:
		print("OK — horloge ×1000, garde-fou iPhone et règles des robots")
	quit(failures)


func _check_clock() -> void:
	var args := PackedStringArray(["--time-scale=1000"])
	_expect(Clock.factor(args, "", false, true) == 1000, "Le facteur de test est activé dans Godot local.")
	_expect(Clock.factor(args, "1000", true, true) == 1, "iOS ignore le facteur, même en mode debug.")
	_expect(Clock.factor(args, "1000", true, false) == 1, "Une version iPhone publiée ignore les deux réglages.")
	_expect(Clock.factor(args, "1000", false, false) == 1, "Les versions publiées ignorent le facteur.")
	_expect(Clock.factor(PackedStringArray(), "", false, true) == 1, "La vitesse par défaut est ×1.")
	_expect(Clock.factor(PackedStringArray(), "1000", false, true) == 1000, "La variable fonctionne en mode local.")
	_expect(Clock.factor(PackedStringArray(["--time-scale=-5"]), "", false, true) == 1,
		"Un facteur négatif ne peut pas faire reculer l’horloge.")
	_expect(Clock.seconds(86_400, 1000) == 86_400 and Clock.seconds(86_400, 1) == 86,
		"86,4 secondes réelles correspondent à un jour à ×1000.")


func _check_solo_restart() -> void:
	var folder := "res://build/playtest/solo-%s" % Time.get_ticks_usec()
	var game := Solo.new()
	game.goals.setup(game)
	game._clock_speed = 1000
	game.store = Store.new(folder)
	game._load_solo_clock()
	Strategy.ensure(game.world)
	Territory.map_state(game.world)
	_expect(game.world.start_upgrade("futaie"), "Le chantier solo démarre sur une cité fraîche.")
	var end: int = game.world.jobs["construction"]["end"]
	game.tick = end - START - 1
	game._advance_world(game._timestamp(), false)
	_expect(game.world.building_level("futaie") == 0, "Le chantier solo attend sa seconde exacte.")
	game.tick += 1
	game._advance_world(game._timestamp(), false)
	_expect(game.world.building_level("futaie") == 1, "Le chantier solo finit à l’échéance ×1000.")
	game.tick = 1000
	game._advance_world(game._timestamp(), false)
	game._save()
	_expect(game._save_ok, "Le jalon solo accéléré est écrit.")
	game.store = Store.new(folder)
	game.tick = 0
	game.wall += 3
	game._load_solo_clock()
	_expect(game.world.now == START + 1000 and game._timestamp() == START + 3000,
		"Deux secondes hors ligne ajoutent 2 000 secondes de jeu au jalon solo.")
	game.free()
	_remove_files(folder, ["a.json", "b.json"])


func _check_valley_restart() -> void:
	var folder := "res://build/playtest/vallee-%s" % Time.get_ticks_usec()
	var host := Valley.new()
	host._host_clock = Clock.new(1000)
	root.add_child(host)
	var codes := PackedStringArray(["robot-un", "robot-deux"])
	var error := host.serve("127.0.0.1", 0, folder, codes)
	_expect(error == OK, "Le serveur de test démarre sur un port éphémère.")
	if error != OK:
		host.free()
		return
	var result := host._commit_order(1, "upgrade", ["futaie"], "construction", host._order_requests["1"])
	_expect(result["ok"], "Le serveur accepte un chantier légitime.")
	var stocks: Dictionary = host._worlds[1].resources.duplicate()
	var invalid := host._commit_order(1, "caravane", ["2:2", {"bois": 101}, "oversize"],
		"oversize", host._order_requests["1"])
	_expect(not invalid["ok"] and host._caravans.is_empty() and host._worlds[1].resources == stocks,
		"La vallée refuse un chargement de 101 unités sans débiter le stock.")
	var caravan := host._commit_order(1, "caravane", ["2:2", {"bois": 7}, "envoi"],
		"envoi", host._order_requests["1"])
	_expect(caravan["ok"] and host._caravans.size() == 1 and host._worlds[1].resources["bois"] == stocks["bois"] - 7,
		"L’aide alliée est débitée et suit une route sauvegardée.")
	host.tick = 50
	host.wall_msec -= 1000
	_expect(host._timestamp() == START + 50, "Un recul de l’horloge murale ne fait pas reculer le serveur.")
	host._advance_valley(host._timestamp())
	host.free()
	host = Valley.new()
	host._host_clock = Clock.new(1000)
	host.wall_msec += 2500
	root.add_child(host)
	error = host.serve("127.0.0.1", 0, folder, codes)
	_expect(error == OK, "La vallée accélérée se recharge.")
	if error == OK:
		var city: World = host._worlds[1]
		_expect(city.now == START + 2500 and city.building_level("futaie") == 1,
			"Les échéances et le temps hors ligne sont conservés au redémarrage de la vallée.")
		var arrivals: Array = host._worlds[2].chronicle.filter(func(event: Dictionary) -> bool:
			return event["category"] == "commerce" and event["at"] == caravan.get("due_at", -1))
		_expect(host._caravans.is_empty() and arrivals.size() == 1,
			"Une caravane en route arrive une fois à la date prévue après redémarrage.")
	host.free()
	_remove_files(folder, [Valley.SAVE_FILE, Valley.PREVIOUS_SAVE])


func _check_profiles() -> void:
	var folder := "res://build/playtest/test-%s" % Time.get_ticks_usec()
	for profile: String in ["couple", "occasionnel"]:
		var journal := Simulation.simulate(profile, 3, 1000, folder)
		_expect(not journal.is_empty(), "%s produit un résultat." % profile)
		if journal.is_empty():
			continue
		var base := folder.path_join(profile)
		var stored: Variant = JSON.parse_string(FileAccess.get_file_as_string(base.path_join("journal.json")))
		_expect(stored is Dictionary and FileAccess.file_exists(base.path_join("resume.md")),
			"%s produit les deux livrables." % profile)
		_expect(journal["seconds"] == 259_200 and journal["real_msec"] == 259_200,
			"%s atteint trois jours via l’horloge ×1000." % profile)
		_expect(journal["violations"].is_empty(), "%s respecte les stocks et les plafonds." % profile)
		var city: Dictionary = journal["cities"]["1"]
		_expect(not city["actions"].is_empty() and city["milestones"].has("academie_2"),
			"%s progresse par des commandes légitimes." % profile)
		_expect(city["successes"].get("goal_claim", 0) > 0 and city["successes"].get("academy_quest", 0) > 0,
			"%s réclame un objectif du jour et joue une quête du conseil." % profile)
		_expect(city["milestones"].get("title_0", {}).get("seconds", -1) == 0
			and city["milestones"].has("title_1"), "%s date les titres réellement atteints." % profile)
		if profile == "occasionnel":
			_expect(city["visits"].size() == 11 and city["visits"].slice(0, 3) == [0, World.build_duration("futaie"),
				World.build_duration("futaie") + World.build_duration("serre")],
				"L’occasionnel termine sa fondation à la première visite, puis se connecte trois fois par jour.")
		else:
			_expect(city["successes"].get("caravane", 0) > 0
				and journal["cities"]["2"]["successes"].get("caravane", 0) > 0,
				"Les deux robots du couple envoient une aide conforme aux règles.")
		var previous := -1
		for sample: Dictionary in city["samples"]:
			_expect(sample["seconds"] > previous, "Les relevés suivent une horloge strictement croissante.")
			previous = sample["seconds"]
			for good: String in sample["stocks"]:
				var limit := maxf(sample["capacity"][good], sample["reward_ceiling"].get(good, 0.0))
				_expect(sample["stocks"][good] >= 0 and sample["stocks"][good] <= limit + 0.000001,
					"Le relevé respecte la réserve de %s." % good)
		_remove_files(base, ["journal.json", "resume.md"])
	DirAccess.remove_absolute(folder)


func _remove_files(folder: String, files: Array) -> void:
	for file: String in files:
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


func _check_tgn3_journal() -> void:
	var city := CityFixture.established(START)
	var atlas := Territory.map_state(city)
	var notes := Report.new_city()
	var events := [
		city.record("combat", "Des pillards rôdent · Le Vallon", ""),
		city.record("territoire", "Case perdue · Le Vallon", ""),
		city.record("territoire", "Pénurie · Bourg du Vallon", ""),
	]
	Report.events(notes, events, START, city, atlas, "1")
	Report.sample(notes, city, atlas, "1", 0)
	_expect(notes["combats"].is_empty(), "L’apparition des pillards ne compte pas comme un combat.")
	_expect(notes["lost_tiles"].size() == 1 and notes["famines"].size() == 1,
		"Une case perdue et une pénurie de bourg sont relevées à leur échéance.")
	_expect(notes["samples"][0]["soldiers"] == city.soldiers()
		and notes["samples"][0]["bots"].size() == atlas["kingdoms"].size(),
		"Le relevé compte les soldats et suit les cités du jeu.")
	var siege := city.record("guerre", "Victoire de l’assaillant", "Le Vallon")
	siege["war_id"] = "raid"
	atlas["wars"] = {"raid": {"state": {"result": {"ownership_change": {"from_owner": "1", "tile": "1:0"}}}}}
	Report.events(notes, [siege], START, city, atlas, "1")
	_expect(notes["lost_tiles"].size() == 2, "Un raid qui prend une case compte aussi comme une perte.")


func _check_mass_recruitment() -> void:
	var city := CityFixture.established(START)
	Strategy.ensure(city)
	city.levels["academie"] = 5
	city.population = city.housing_capacity()
	city.resources["bois"] = city.storage_capacity("bois")
	city.resources["herbes"] = city.storage_capacity("herbes")
	city.strategy_data["heroes"]["flamme"] = true
	Strategy.select_hero(city, "flamme")
	var atlas := Territory.map_state(city)
	var robot := Robot.new("guerrier", "1")
	var order := robot.candidate("army", city, atlas, {})
	var args: Array = order.get("args", [])
	_expect(order.get("command") == "train_unit" and args.size() == 2 and args[1] >= 1000,
		"Le guerrier à l’Académie V exerce les recrutements de milliers de soldats.")
	if args.size() != 2:
		return
	var residents := city.population
	var result := Actions.perform(city, order["command"], args)
	_expect(result["ok"] and city.population == residents - args[1] and city.soldiers() == args[1],
		"Le lot du guerrier recrute de vrais habitants par l’ordre normal.")


func _check_tgn4_scenarios() -> void:
	var folder := "res://build/playtest/tgn4-%s" % Time.get_ticks_usec()
	var options := {"geography": TerritoryMap.VALLEY_V3, "tgn4": true}
	var trade := Simulation.simulate("commercant", 12, 1000, folder, 8.0, options)
	if not trade.is_empty():
		var notes: Dictionary = trade["cities"]["1"]
		var wars: Array = notes.get("wars", {}).values()
		_expect(wars.size() == 1 and wars[0].get("end", 0) > wars[0].get("effective", 0),
			"Le litige du Commerçant traverse le préavis, puis se termine par la paix.")
		var routes: Array = notes.get("trade_interruptions", [])
		_expect(routes.any(func(event: Dictionary) -> bool: return event["title"].begins_with("Route suspendue"))
			and routes.any(func(event: Dictionary) -> bool: return event["title"].begins_with("Route rétablie")),
			"Le commerce est observé avant et après la paix.")
	else:
		_expect(false, "Le scénario du Commerçant produit un journal.")
	var couple := Simulation.simulate("couple", 4, 1000, folder, 8.0, options)
	if not couple.is_empty():
		var first: Dictionary = couple["cities"]["1"].get("subsidies", {"sent": 0, "received": 0})
		var second: Dictionary = couple["cities"]["2"].get("subsidies", {"sent": 0, "received": 0})
		_expect(couple["violations"].is_empty() and first["sent"] + second["sent"] > 0 and first["sent"] == second["received"]
			and second["sent"] == first["received"], "L’aide en écus est débitée et créditée une fois.")
	else:
		_expect(false, "Le scénario du Couple produit un journal.")
	for profile: String in ["commercant", "couple"]:
		_remove_files(folder.path_join(profile), ["journal.json", "resume.md"])
	DirAccess.remove_absolute(folder)


func _check_territory_preparation() -> void:
	var city := CityFixture.established(START)
	var atlas := Territory.map_state(city)
	city.levels["academie"] = 3
	var robot := Robot.new("24h", "1")
	var order := robot.candidate("preparation", city, atlas, {})
	_expect(order.get("command") == "territoire" and order.get("preparation", false),
		"Un prolongement de chantier territorial est disponible pendant les longues études.")
	if order.is_empty():
		return
	var args: Array = order["args"]
	var result := Territory.perform(city, args)
	_expect(result["ok"], "Le préparatif passe par le véritable ordre territorial.")
	if not result["ok"]:
		return
	robot.note_success(order, city.now)
	Territory.advance(city, START + 3600)
	_expect(Territory.tile(city, args[1])["level"] == 2, "Le préparatif améliore une exploitation.")
	_expect(robot.candidate("preparation", city, atlas, {}).is_empty(),
		"Le robot espace ses préparatifs.")
	Territory.tile(city, args[1])["level"] = 3
	Territory.advance(city, START + 8 * 3600)
	order = robot.candidate("preparation", city, atlas, {})
	city.resources["ecus"] = 1000.0
	var notes := Report.new_city()
	var journal := {"cities": {"1": notes}, "violations": []}
	_expect(order.get("args", []).slice(0, 1) == ["claim"]
		and Simulation._submit(robot, journal, city, null, {"1": city}, 8 * 3600, order),
		"La capitale ouvre un nouveau chantier si elle a épuisé ses améliorations.")
	_expect(notes["actions"].size() == 2 and notes["actions"][1]["ok"]
		and notes["actions"][1]["args"][0] == "accelerate_claim",
		"Le 24 h/24 achète de l’influence pour accélérer ce préparatif finançable.")


## Carte v2 · lot 6 : la géographie choisie, une absence sans visite avec son bilan de retour,
## la relecture du serveur depuis sa sauvegarde et les relevés du protocole.
func _check_map_protocol() -> void:
	var folder := "res://build/playtest/test-carte-%s" % Time.get_ticks_usec()
	var options := {"geography": TerritoryMap.VALLEY_V2, "absences": {"2": [Robot.DAY, 2 * Robot.DAY]},
		"reload_at": 2 * Robot.DAY, "checkpoints": [1, 2, 3], "label": "protocole"}
	var journal := Simulation.simulate("couple", 3, 1000, folder, 8.0, options)
	_expect(not journal.is_empty(), "Le protocole carte v2 produit un journal.")
	if journal.is_empty():
		return
	var campaign: Dictionary = journal["campaign"]
	_expect(journal["geography"] == TerritoryMap.VALLEY_V2 and campaign["geography"] == TerritoryMap.VALLEY_V2,
		"La vallée de simulation reçoit la géographie demandée.")
	_expect(TerritoryMap.new_games == TerritoryMap.HISTORIC, "Le choix de géographie ne modifie pas le réglage des nouvelles parties.")
	_expect(journal["violations"].is_empty(), "Le protocole respecte les stocks, plafonds et l’horloge, reprise comprise.")
	var visits: Array = journal["cities"]["2"]["visits"]
	_expect(not visits.is_empty() and visits.all(func(at: int) -> bool: return at < Robot.DAY or at >= 2 * Robot.DAY),
		"Le siège absent ne joue aucune visite pendant son absence.")
	var absences: Array = campaign["absences"]
	_expect(absences.size() == 1 and absences[0]["seat"] == "2" and not absences[0]["sections"].is_empty(),
		"Le retour d’absence relève le bilan construit par le jeu.")
	var reloads: Array = campaign["reloads"]
	_expect(reloads.size() == 1 and reloads[0]["differences"].is_empty() and reloads[0]["geography"] == TerritoryMap.VALLEY_V2,
		"Le serveur relu depuis sa sauvegarde reprend le même état et la même géographie.")
	_expect(campaign["checkpoints"].keys() == ["1", "2", "3"], "Les relevés tombent aux jours demandés.")
	var seat: Dictionary = campaign["checkpoints"]["3"]["seats"]["1"]
	_expect(seat["stocks"].has("foudre_de_veine") and seat["production"].has("fer") and seat["lands"] >= 2,
		"Chaque relevé donne stocks et production par matière et les terres tenues.")
	_expect(campaign["firsts"]["1"].has("rattachement") and campaign["checkpoints"]["3"]["bots"].size() == 6,
		"Le protocole date les premières étapes et suit les six cités du jeu.")
	_expect(CampaignReport.runs(45).size() == 12 and CampaignReport.runs(45)[1]["options"]["absences"] == {"1": [7 * Robot.DAY, 30 * Robot.DAY]},
		"Le protocole complet joue douze parties (trois géographies), absences de J7 à J30.")
	var base := folder.path_join("protocole")
	_remove_files(base, ["journal.json", "resume.md"])
	DirAccess.remove_absolute(folder)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC · ", message)
