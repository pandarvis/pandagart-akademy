extends "res://tests/support/muted_scene_tree.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const World = preload("res://scripts/world.gd")
const Territory = preload("res://scripts/territory.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Session = preload("res://scripts/valley_session.gd")
const Army = preload("res://scripts/army_catalog.gd")
const Map = preload("res://scripts/territory_map.gd")
const START := 1_800_000_000
const DAY := 86_400

var failures := 0


func _initialize() -> void:
	_check_factions()
	_check_specialty_and_market()
	_check_market_deposit_control()
	_check_expansion()
	_check_essence_rivalry("8:-8")
	_check_essence_rivalry("9:-9")
	_check_shared_essence_on_default_map()
	_check_threat()
	_check_valley()
	_check_robot_claim_effort()
	_check_legacy_save()
	_check_influence_expansion()
	_check_influence_loss()
	if failures == 0:
		print("OK — factions, spécialités, expansion, griefs, marchés, menace et influence des cités bots")
	quit(failures)


func _check_factions() -> void:
	var atlas := Territory.new_map(START)
	var counts := {}
	for bot: Dictionary in atlas["kingdoms"].values():
		var faction: String = bot.get("faction", "")
		_expect(Army.FACTIONS.has(faction), "%s relève d’une faction connue" % bot["name"])
		counts[faction] = int(counts.get(faction, 0)) + 1
		_expect(Strategy.CITIES.has(bot["id"]), "%s propose un marché" % bot["name"])
	_expect(atlas["kingdoms"]["-3:0"].get("faction") == "aube"
		and atlas["kingdoms"]["2:-2"].get("faction") == "cendres"
		and counts == {"aube": 2, "cendres": 2, "humains": 2}, "Deux cités représentent chaque faction")


func _check_specialty_and_market() -> void:
	var world := CityFixture.established(START)
	var atlas := Territory.new_map(START)
	# Clairval est déplacée au cœur du massif forestier de l’ouest.
	atlas["kingdoms"] = {"-9:4": {"id": "aube", "name": "Clairval"}}
	atlas.erase("bots_at")
	world.strategy_data[Territory.KEY] = atlas
	Strategy.ensure(world)
	Actions.advance(world, START)
	var bot: Dictionary = atlas["kingdoms"]["-9:4"]
	_expect(bot.get("specialty") == "bois", "Une cité entourée de forêts se spécialise en bois")
	var wood := Strategy.trade_quote(world, "aube", "bois")
	var iron := Strategy.trade_quote(world, "aube", "fer")
	_expect(float(wood.get("balance", 0)) > 0 and float(iron.get("balance", 0)) < 0,
		"La production forestière laisse un surplus de bois et un manque de fer")
	_expect(int(wood.get("stock", 0)) > int(iron.get("stock", 0))
		and int(wood.get("demand", 0)) < int(iron.get("demand", 0)), "Le marché offre le surplus et recherche la ressource manquante")
	var original := World.new(START)
	Strategy.ensure(original)
	var other := Strategy.trade_quote(original, "aube", "bois")
	_expect(wood["buy"] == Bots.PRICES["bois"] and wood["buy"] <= other["buy"],
		"Un fort surplus peut ramener le bois au prix de référence")
	Actions.advance(world, START + DAY)
	_expect(bot.get("specialty") == "bois", "La cité conserve une spécialité rentable")


func _check_market_deposit_control() -> void:
	var world := CityFixture.established(START)
	var atlas := Territory.map_state(world)
	Strategy.ensure(world)
	var before := Strategy.trade_quote(world, "aube", "bois")
	atlas["tiles"]["-2:0"] = _plot()
	var after := Strategy.trade_quote(world, "aube", "bois")
	_expect(after["balance"] < before["balance"] and after["buy"] > before["buy"],
		"Un gisement de bois passé sous contrôle du joueur n’alimente plus le prix de Clairval")


func _check_expansion() -> void:
	var offline := CityFixture.established(START)
	var online := CityFixture.established(START)
	var map_offline := Territory.map_state(offline)
	var map_online := Territory.map_state(online)
	for pair in [[offline, map_offline], [online, map_online]]:
		Strategy.ensure(pair[0])
		pair[1]["tiles"]["-3:1"] = _plot()
		_expect(Territory.perform(pair[0], ["claim", "-2:0", "0:0"])["ok"], "Le joueur réserve sa case avant le rattrapage")
	Actions.advance(offline, START + 3 * DAY)
	for step in range(1, 13):
		Actions.advance(online, START + step * 6 * 3600)
	var plots: Dictionary = map_offline.get("bot_tiles", {})
	_expect(plots.values().count("-3:0") == 3, "Clairval rattache une case libre par jour")
	_expect(not plots.has("-3:1") and not plots.has("-2:0") and map_offline["tiles"]["-2:0"]["city"] == "0:0",
		"Les cases occupées ou réservées par le joueur sont préservées")
	_expect(map_offline.get("bot_tiles") == map_online.get("bot_tiles")
		and map_offline["kingdoms"] == map_online["kingdoms"]
		and offline.strategy_data["markets"] == online.strategy_data["markets"],
		"Trois jours hors ligne reproduisent les territoires, les économies et les marchés")
	for id: String in plots:
		var sources := Territory.claim_sources(offline, id)
		_expect(sources.is_empty(), "Un joueur ne peut réclamer une case bot")


func _check_essence_rivalry(rival: String) -> void:
	var world := CityFixture.established(START)
	var atlas := Territory.new_map(START)
	atlas["kingdoms"] = {"7:-6": {"id": "aube", "name": "Clairval"},
		rival: {"id": "cendres", "name": "Cendrecime"}}
	atlas.erase("bots_at")
	world.strategy_data[Territory.KEY] = atlas
	Strategy.ensure(world)
	Actions.advance(world, START + DAY)
	var plots: Dictionary = atlas.get("bot_tiles", {})
	var winner: String = plots.get("8:-7", "")
	_expect(winner == "7:-6", "La première cité dans l’ordre axial obtient l’ambre disputé")
	var loser: Dictionary = atlas["kingdoms"][rival]
	_expect(loser.get("grievances", {}).get("8:-7", {}).get("against") == winner, "La cité arrivée seconde garde un grief")
	var restored := World.new(START)
	_expect(restored.restore(JSON.parse_string(JSON.stringify(world.snapshot()))), "La sauvegarde contient le résultat du différend")
	var loaded := Territory.map_state(restored)
	_expect(Territory.valid_map(loaded, ["1"]) and loaded["bot_tiles"].get("8:-7") == winner,
		"La possession de l’essence survit au chargement")
	var grievance: Dictionary = loaded["kingdoms"][rival].get("grievances", {}).get("8:-7", {})
	_expect(grievance.get("against") == winner and int(grievance.get("at", 0)) == START + DAY,
		"Le grief conserve son motif et son échéance au chargement")


func _check_threat() -> void:
	var world := CityFixture.established(START)
	var atlas := Territory.map_state(world)
	atlas["cities"]["1:1"] = {"name": "Le Gué", "seat": "1", "population": 12, "food": 30.0, "specialty": "equilibre"}
	atlas["tiles"]["1:1"] = {"city": "1:1", "building": "prevot", "level": 1}
	atlas["tiles"]["2:0"] = {"city": "1:1", "building": "", "level": 0}
	atlas["kingdoms"]["2:-2"]["aggressiveness"] = 0.9
	var initial := _reported_threat(world)
	world.levels["futaie"] = 8
	var productive := _reported_threat(world)
	atlas["tiles"]["2:0"] = {"city": "1:1", "building": "fortin", "level": 3}
	_expect(initial > productive and productive > _reported_threat(world),
		"Une hausse de la production puis des défenses dissuade un bot agressif")


func _check_shared_essence_on_default_map() -> void:
	var atlas := Territory.new_map(START, true)
	Bots.advance(atlas, START + 21 * DAY)
	var disputed: bool = atlas["kingdoms"].values().any(func(bot: Dictionary) -> bool:
		return not bot["grievances"].is_empty())
	_expect(disputed, "Sur la carte standard, des cités se disputent naturellement des essences")


func _check_valley() -> void:
	var session := Session.new()
	session.territory_map = Territory.new_map(START, true)
	var first := CityFixture.established(START)
	var second := CityFixture.established(START)
	Strategy.ensure(first)
	Strategy.ensure(second)
	session._worlds = {1: first, 2: second}
	session._advance_cities(START + DAY)
	var plots: Dictionary = session.territory_map.get("bot_tiles", {})
	_expect(plots.size() == 6 and not plots.has("2:2") and not plots.has("2:3"),
		"Un seul tour bot s’applique à la carte partagée et préserve le deuxième siège")
	_expect(Strategy.trade_quote(first, "silex", "bois") == Strategy.trade_quote(second, "silex", "bois"),
		"Les deux sièges reçoivent la même offre pour une économie identique")
	var folder := "res://.godot/bot-valley-%s" % Time.get_ticks_usec()
	_expect(DirAccess.make_dir_recursive_absolute(folder) == OK, "Le dossier de sauvegarde du test est créé")
	var path := folder.path_join(Session.SAVE_FILE)
	session._save_path = path
	_expect(session._save_state(START + DAY), "Le serveur enregistre le tour bot avec les deux cités")
	var reopened := Session.new()
	reopened._save_path = path
	if reopened._load_state(folder, START + DAY):
		reopened._advance_cities(START + DAY)
		_expect(reopened.territory_map["bot_tiles"] == plots,
			"Le serveur retrouve les possessions bots et ne rejoue pas le tour enregistré")
		_expect(Strategy.trade_quote(reopened._worlds[2], "silex", "bois") == Strategy.trade_quote(second, "silex", "bois"),
			"Le second siège retrouve ses conditions de marché au redémarrage")
	else:
		_expect(false, "Le serveur relit sa sauvegarde avec les bots")
	reopened.free()
	session.free()
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(folder)


## Les robots des deux sièges rattachent leur premier anneau au même effort : la distance
## se mesure depuis la ville qui rattache, plus depuis 0:0. Le serveur relit l’effort restant.
func _check_robot_claim_effort() -> void:
	var Robot: GDScript = load("res://tools/playtest/robot.gd")
	var session := Session.new()
	session.territory_map = Territory.new_map(START, true, Map.VALLEY_V2)
	var atlas: Dictionary = session.territory_map
	Map.use_map(atlas)
	session._worlds = {}
	var claims := {}
	for seat in [1, 2]:
		var city := CityFixture.established(START)
		Strategy.ensure(city)
		session._worlds[seat] = city
		var order: Dictionary = Robot.new("couple", str(seat)).candidate("territory", city, atlas, {})
		var args: Array = order.get("args", [])
		_expect(order.get("command") == "territoire" and args.size() == 3 and args[0] == "claim",
			"Le robot du siège %d choisit un rattachement (%s)" % [seat, order])
		if args.size() != 3 or args[0] != "claim":
			continue
		_expect(Territory.perform_on_map(city, atlas, str(seat), args)["ok"], "Le serveur accepte le rattachement du robot %d" % seat)
		var owner: String = args[2]
		var claim: Dictionary = atlas["seats"][str(seat)]["claims"].get(owner, {})
		var steps := Map.distance(Map.coordinates(args[1]), Map.coordinates(owner))
		var expected := 38.0 + steps * 2.0 + (12.0 if Map.terrain(Map.coordinates(args[1])) == "montagne" else 0.0)
		_expect(claim.get("remaining") == expected and expected == Territory.claim_effort(args[1], owner),
			"Siège %d : effort %s mesuré depuis %s à %d pas (%s)" % [seat, expected, owner, steps, claim.get("remaining")])
		claims[seat] = claim.duplicate()
		if steps == 1 and Map.terrain(Map.coordinates(args[1])) != "montagne":
			_expect(claim.get("remaining") == 40.0, "Siège %d : le premier anneau coûte 40" % seat)
	var folder := "res://.godot/bot-claims-%s" % Time.get_ticks_usec()
	_expect(DirAccess.make_dir_recursive_absolute(folder) == OK, "Le dossier de sauvegarde du test est créé")
	var path := folder.path_join(Session.SAVE_FILE)
	session._save_path = path
	_expect(session._save_state(START), "Le serveur enregistre les rattachements en cours")
	var reopened := Session.new()
	reopened._save_path = path
	if reopened._load_state(folder, START):
		for seat: int in claims:
			var target: String = claims[seat]["tile"]
			var restored: Dictionary = reopened.territory_map["seats"][str(seat)]["claims"]
			_expect(restored.values().any(func(claim: Dictionary) -> bool:
					return claim["tile"] == target and claim["remaining"] == claims[seat]["remaining"]),
				"Siège %d : la revendication en cours garde son effort restant au chargement" % seat)
	else:
		_expect(false, "Le serveur relit la sauvegarde des rattachements")
	reopened.free()
	session.free()
	Map.use(Map.HISTORIC)
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(folder)


func _check_legacy_save() -> void:
	var world := CityFixture.established(START)
	var atlas := Territory.new_map(START)
	for key in ["bots_at", "bot_tiles"]:
		atlas.erase(key)
	for id: String in atlas["kingdoms"]:
		var king: Dictionary = atlas["kingdoms"][id]
		atlas["kingdoms"][id] = {"id": king["id"], "name": king["name"]}
	var legacy := world.snapshot()
	legacy["strategy"] = {Territory.KEY: atlas,
		"markets": {"aube": {"cycle": START / 90.0, "stock": {"bois": 18}}},
		"shipments": [{"city": "aube", "good": "bois", "side": "sell", "quantity": 2,
			"total": 14, "unit_price": 7, "started_at": START, "due_at": START + 28}]}
	_expect(world.restore(JSON.parse_string(JSON.stringify(legacy))), "Une sauvegarde antérieure au modèle des bots se charge")
	Strategy.ensure(world)
	Actions.advance(world, START + 28)
	_expect(world.resources["ecus"] == 14 and world.strategy_data["shipments"].is_empty(),
		"La caravane historique est livrée au prix convenu")
	_expect(Strategy.trade_quote(world, "aube", "bois")["stock"] == 18,
		"Le stock historique est conservé pendant son cycle")
	_expect(Strategy.dispatch_trade(world, "regain", "herbes", "sell", 1)["ok"],
		"Une ancienne partie peut envoyer une caravane vers une nouvelle cité")


## Un bot sans habitants croît d'un habitant par jour : sa capacité ⌊n / 2⌋ + 4 le
## bloque à 8 terres au neuvième jour, quand une cité peuplée continue de s'étendre.
func _check_influence_expansion() -> void:
	var atlas := Territory.new_map(START)
	_expect(atlas["kingdoms"]["2:-2"].get("population") == Bots.START_POPULATION,
		"Une cité bot commence avec sa population")
	atlas["kingdoms"]["2:-2"]["population"] = 0
	Bots.advance(atlas, START + 9 * DAY)
	var lands: Array = atlas["bot_tiles"].values()
	var bot: Dictionary = atlas["kingdoms"]["2:-2"]
	_expect(bot["population"] == 9 and Bots.land_capacity(bot) == 8, "Neuf jours de croissance donnent une capacité de 8")
	_expect(lands.count("2:-2") == 8 and not bot.has("unstable"),
		"Cendrecime s’arrête à sa capacité d’influence au lieu de rattacher une neuvième case")
	_expect(atlas["kingdoms"].keys().any(func(capital: String) -> bool: return lands.count(capital) == 9),
		"Une cité plus peuplée rattache une case par jour")
	_expect(Territory.valid_map(atlas, ["1"]), "La carte reste valide avec la population des bots")


## Même règle que les joueurs : les terres en excès, les plus lointaines d'abord,
## deviennent instables, produisent moitié moins puis redeviennent neutres après 24 h.
func _check_influence_loss() -> void:
	var atlas := Territory.new_map(START)
	var lands := ["3:-2", "1:-1", "4:-3", "4:-4", "5:-4", "2:-5"]
	for id: String in lands:
		_expect(Map.terrain(Map.coordinates(id)) != "eau" and not atlas["tiles"].has(id), "La terre bot %s est libre" % id)
		atlas["bot_tiles"][id] = "2:-2"
	var bot: Dictionary = atlas["kingdoms"]["2:-2"]
	bot["population"] = 0
	Bots.advance(atlas, START + DAY)
	_expect(bot.get("unstable", {}) == {"5:-4": START + DAY, "2:-5": START + DAY},
		"Capacité 4 pour 6 terres : les deux plus lointaines deviennent instables")
	_expect(atlas["bot_tiles"].values().count("2:-2") == 6, "Une cité au-delà de sa capacité ne s’étend pas")
	var unsteady: Dictionary = Bots._economy(atlas, "2:-2", bot["specialty"])["production"]
	var shaky: Dictionary = bot["unstable"]
	bot.erase("unstable")
	var steady: Dictionary = Bots._economy(atlas, "2:-2", bot["specialty"])["production"]
	bot["unstable"] = shaky
	var lost_output := 0.0
	for resource: String in steady:
		lost_output += float(steady[resource]) - float(unsteady.get(resource, 0.0))
	_expect(lost_output > 0.0, "Les terres instables d’un bot produisent moins")
	Bots.advance(atlas, START + 2 * DAY)
	_expect(not atlas["bot_tiles"].has("5:-4") and atlas["bot_tiles"].get("2:-5") == "2:-2",
		"Après 24 h, la plus lointaine redevient neutre ; la croissance stabilise l’autre")
	_expect(not bot.has("unstable"), "Plus aucune terre instable chez Cendrecime")
	_expect(Territory.valid_map(atlas, ["1"]), "La carte reste valide après la perte")


func _reported_threat(world: World) -> float:
	for item: Dictionary in Territory.zone_report(world, "1:1").get("threats", []):
		if item.get("id") == "cendres":
			return float(item.get("threat", -1.0))
	return -1.0


func _plot() -> Dictionary:
	return {"city": "0:0", "building": "", "level": 0}


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)
