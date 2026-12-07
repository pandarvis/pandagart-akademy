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
const Commerce = preload("res://scripts/commerce.gd")
const WarMap = preload("res://scripts/war_map.gd")
const Influence = preload("res://scripts/territory_influence.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const START := 1_800_000_000
const DAY := 86_400
## Cités de la carte historique : Clairval (Aube), Cendrecime (Cendres), Haut-Regain et Silexbourg (humains).
const CLAIRVAL := "-3:0"
const CENDRECIME := "2:-2"
const HAUT_REGAIN := "-12:10"
const SILEXBOURG := "16:-14"

var failures := 0


func _initialize() -> void:
	_check_factions()
	_check_specialty_and_market()
	_check_capital_fields()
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
	_check_pace()
	_check_pace_from_cities()
	_check_moderate_expansion()
	_check_traders_never_attack()
	_check_trader_routes()
	_check_human_threshold()
	_check_human_restraint()
	_check_armies()
	_check_garrison_curve()
	_check_garrison_migration()
	_check_garrison_payroll()
	if failures == 0:
		print("OK — factions, spécialités, expansion, griefs, marchés, menace, influence, rythme, commerce et raids des cités bots")
	quit(failures)


func _check_capital_fields() -> void:
	var atlas := Territory.new_map(START)
	# Une cité forestière dont les cases voisines sont déjà occupées n’a pas accès aux vivres des gisements.
	var capital := "-9:4"
	atlas["kingdoms"] = {capital: {"id": "aube", "name": "Clairval", "specialty": "bois",
		"production": {"bois": 72.0}, "balance": {"vivres": -24_000.0}}}
	for offset: Vector2i in Map.NEIGHBORS:
		atlas["tiles"][Map.key(Map.coordinates(capital) + offset)] = _plot()
	Bots.ensure(atlas)
	var bot: Dictionary = atlas["kingdoms"][capital]
	_expect(bot["production"].get("vivres", 0.0) == 4_000.0
		and Bots.market_balance(atlas, "aube", capital)["vivres"] == -20_000.0,
		"La capitale du bot reçoit 4 000 repas par heure même avec une ancienne économie enregistrée")
	var restored := bot.duplicate(true)
	Bots.ensure(atlas)
	_expect(bot == restored, "Relire l’économie du bot n’ajoute pas une deuxième fois les champs")


func _check_garrison_payroll() -> void:
	var atlas := Territory.new_map(START)
	var bot: Dictionary = atlas["kingdoms"][CLAIRVAL]
	Actions.advance_map({"1": World.new(START)}, START + DAY, atlas)
	var holdings := Bots.lands_of(atlas, CLAIRVAL).size()
	var daily_cost := Bots.army_size(Bots.garrison(bot)) * holdings / 10.0
	_expect(holdings >= 1 and daily_cost > 0.0 and is_equal_approx(float(bot.get("payroll_paid", 0)), daily_cost)
		and Commerce.treasury(atlas, CLAIRVAL) > 0,
		"Clairval paie au tarif des joueurs la garnison de chaque case et sa recette couvre la solde")


func _check_factions() -> void:
	var atlas := Territory.new_map(START)
	var counts := {}
	for bot: Dictionary in atlas["kingdoms"].values():
		var faction: String = bot.get("faction", "")
		_expect(Army.FACTIONS.has(faction), "%s relève d’une faction connue" % bot["name"])
		counts[faction] = int(counts.get(faction, 0)) + 1
		_expect(Commerce.markets(atlas).values().any(func(market: Dictionary) -> bool: return market["kind"] == "cite" and market["name"] == bot["name"]),
			"%s tient un marché ouvert aux routes commerciales" % bot["name"])
	_expect(atlas["kingdoms"]["-3:0"].get("faction") == "aube"
		and atlas["kingdoms"]["2:-2"].get("faction") == "cendres"
		and counts == {"aube": 2, "cendres": 2, "humains": 2}, "Deux cités représentent chaque faction")
	for bot: Dictionary in atlas["kingdoms"].values():
		var human: bool = bot["faction"] == "humains"
		_expect(Bots.trades(bot) != human and Bots.is_raider(bot) == human
			and (float(bot["aggressiveness"]) > 0.0) == human,
			"%s : l’Aube et les Cendres commercent, seuls les humains sont belliqueux" % bot["name"])
	# Ancienne carte : Cendrecime gardait une agressivité de 0,65 ; elle reçoit celle de sa faction.
	var legacy: Dictionary = atlas["kingdoms"][CENDRECIME]
	legacy.erase(Bots.TEMPER_KEY)
	legacy["aggressiveness"] = 0.65
	Bots.ensure(atlas)
	_expect(legacy["aggressiveness"] == 0.0 and int(legacy[Bots.TEMPER_KEY]) == Bots.TEMPER_VERSION,
		"Une ancienne Cendrecime agressive redevient une cité pacifique")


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
	var balance := Bots.market_balance(atlas, "aube", "-9:4")
	_expect(float(balance.get("bois", 0)) > 0 and float(balance.get("fer", 0)) < 0,
		"La production forestière laisse un surplus de bois et un manque de fer")
	Actions.advance(world, START + DAY)
	_expect(bot.get("specialty") == "bois", "La cité conserve une spécialité rentable")


func _check_market_deposit_control() -> void:
	var world := CityFixture.established(START)
	var atlas := Territory.map_state(world)
	Strategy.ensure(world)
	var before := Bots.market_balance(atlas, "aube", "-3:0")
	atlas["tiles"]["-2:0"] = _plot()
	var after := Bots.market_balance(atlas, "aube", "-3:0")
	_expect(float(after["bois"]) < float(before["bois"]),
		"Un gisement de bois passé sous contrôle du joueur n’alimente plus la production de Clairval")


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
	_expect(plots.values().count("-3:0") == ceili(3.0 / Bots.EXPANSION_DAYS),
		"Clairval rattache une case libre tous les %d jours" % Bots.EXPANSION_DAYS)
	_expect(not plots.has("-3:1") and not plots.has("-2:0") and map_offline["tiles"]["-2:0"]["city"] == "0:0",
		"Les cases occupées ou réservées par le joueur sont préservées")
	_expect(map_offline.get("bot_tiles") == map_online.get("bot_tiles")
		and map_offline["kingdoms"] == map_online["kingdoms"]
		and map_offline.get(Commerce.KEY) == map_online.get(Commerce.KEY),
		"Trois jours hors ligne reproduisent les territoires, les économies et les routes des cités bots")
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
	atlas["cities"]["1:1"] = {"name": "Le Gué", "seat": "1", "population": 12_000, "food": 30_000.0, "specialty": "equilibre"}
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
	# Deux joueurs à l’Académie V : les cités montent au rang V et tiennent jusqu’à dix terres.
	atlas[Bots.PACE_KEY] = {"academy": {"1": 5, "2": 5}, "raided": {}}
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
	var bot_routes := 0
	for capital: String in session.territory_map["kingdoms"]:
		bot_routes += Commerce.routes_of(session.territory_map, capital).size()
	_expect(bot_routes > 0 and Commerce.route_options(session.territory_map, "1", START + DAY, first).size()
		== Commerce.route_options(session.territory_map, "2", START + DAY, second).size(),
		"Les cités bots tracent leurs routes sur la carte partagée, ouvertes aux deux sièges")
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
		_expect(JSON.parse_string(JSON.stringify(reopened.territory_map.get(Commerce.KEY))) == JSON.parse_string(JSON.stringify(session.territory_map.get(Commerce.KEY))),
			"Le serveur retrouve les routes commerciales au redémarrage")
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
	_expect(world.resources["ecus"] == World.STARTING_ECUS + 14 and not world.strategy_data.has("shipments") and not world.strategy_data.has("markets"),
		"La caravane historique est livrée au prix convenu et les comptoirs ferment")
	world.lots["porte"] = "marche"
	world.lot_levels["porte"] = 1
	_expect(Actions.perform(world, "commerce", ["ouvrir", "-12:10"])["ok"],
		"Une ancienne partie peut ouvrir une route vers une nouvelle cité")


## Même formule que les joueurs, le rang tenant lieu d’Académie : sans habitants, une cité de rang II
## ne tient que 4 terres. Sa population remonte de DAILY_GROWTH par jour vers celle que vise le rythme.
func _check_influence_expansion() -> void:
	var atlas := Territory.new_map(START)
	_expect(atlas["kingdoms"][CENDRECIME].get("population") == Bots.START_POPULATION,
		"Une cité bot commence avec sa population")
	var bot: Dictionary = atlas["kingdoms"][CENDRECIME]
	bot["population"] = 0
	_expect(Bots.land_capacity(bot) == 4 and Bots.land_limit(bot) == 4, "Rang II sans habitants : 4 terres au plus")
	Bots.advance(atlas, START + DAY)
	_expect(bot["population"] == Bots.DAILY_GROWTH, "La population remonte de %d habitants par jour" % Bots.DAILY_GROWTH)
	Bots.advance(atlas, START + 20 * DAY)
	_expect(bot["population"] == Bots.START_POPULATION, "Sans joueur peuplé, la population revient à son départ")
	for capital: String in atlas["kingdoms"]:
		var city: Dictionary = atlas["kingdoms"][capital]
		var lands := Influence.bot_lands(atlas, capital).size()
		_expect(lands <= Bots.land_limit(city) and lands <= Bots.land_capacity(city) and not city.has("unstable"),
			"%s ne rattache pas au-delà de son rang ni de sa capacité d’influence (%d terres)" % [city["name"], lands])
	_expect(Territory.valid_map(atlas, ["1"]), "La carte reste valide avec la population des bots")


## Même règle que les joueurs : les terres en excès, les plus lointaines d'abord,
## deviennent instables, produisent moitié moins puis redeviennent neutres après 24 h.
## Six terres prises (par exemple par des raids) pour une cité de rang I sans habitants.
func _check_influence_loss() -> void:
	var atlas := Territory.new_map(START)
	atlas[Bots.PACE_KEY] = {"academy": {"1": 1}, "raided": {}}
	var lands := ["3:-2", "1:-1", "4:-3", "4:-4", "5:-4", "2:-5"]
	for id: String in lands:
		_expect(Map.terrain(Map.coordinates(id)) != "eau" and not atlas["tiles"].has(id), "La terre bot %s est libre" % id)
		atlas["bot_tiles"][id] = CENDRECIME
	var bot: Dictionary = atlas["kingdoms"][CENDRECIME]
	bot["population"] = 0
	Bots.advance(atlas, START + DAY)
	# Rang I et 3 habitants : capacité ⌊3 / 2⌋ + 2 = 3 pour 6 terres.
	_expect(Bots.rank(bot) == 1 and Bots.land_capacity(bot) == 3, "Rang I et trois habitants : capacité 3")
	_expect(bot.get("unstable", {}) == {"5:-4": START + DAY, "2:-5": START + DAY, "4:-3": START + DAY},
		"Capacité 3 pour 6 terres : les trois plus lointaines deviennent instables (%s)" % [bot.get("unstable", {})])
	_expect(atlas["bot_tiles"].values().count(CENDRECIME) == 6, "Une cité au-delà de sa capacité ne s’étend pas")
	var unsteady: Dictionary = Bots._economy(atlas, CENDRECIME, bot["specialty"])["production"]
	var shaky: Dictionary = bot["unstable"]
	bot.erase("unstable")
	var steady: Dictionary = Bots._economy(atlas, CENDRECIME, bot["specialty"])["production"]
	bot["unstable"] = shaky
	var lost_output := 0.0
	for resource: String in steady:
		lost_output += float(steady[resource]) - float(unsteady.get(resource, 0.0))
	_expect(lost_output > 0.0, "Les terres instables d’un bot produisent moins")
	Bots.advance(atlas, START + 2 * DAY)
	# Six habitants : capacité 5. La plus lointaine est perdue, la croissance stabilise les deux autres.
	_expect(not atlas["bot_tiles"].has("5:-4") and atlas["bot_tiles"].get("2:-5") == CENDRECIME
		and atlas["bot_tiles"].get("4:-3") == CENDRECIME,
		"Après 24 h, la plus lointaine redevient neutre ; la croissance stabilise les autres")
	_expect(not bot.has("unstable"), "Plus aucune terre instable chez Cendrecime")
	_expect(Territory.valid_map(atlas, ["1"]), "La carte reste valide après la perte")


## Le rang suit l’Académie moyenne des sièges, d’un rang par jour au plus, sans la dépasser ;
## la population suit une part de leur population.
func _check_pace() -> void:
	var atlas := Territory.new_map(START, true)
	_expect(atlas["kingdoms"].values().all(func(bot: Dictionary) -> bool: return Bots.rank(bot) == Bots.DEFAULT_ACADEMY),
		"Sans relevé des sièges, les cités partent du rang %d" % Bots.DEFAULT_ACADEMY)
	atlas[Bots.PACE_KEY] = {"academy": {"1": 1, "2": 1}, "raided": {}}
	Bots.advance(atlas, START + 30 * DAY)
	for capital: String in atlas["kingdoms"]:
		var bot: Dictionary = atlas["kingdoms"][capital]
		_expect(Bots.rank(bot) == 1 and Influence.bot_lands(atlas, capital).size() <= Bots.LANDS_PER_RANK,
			"Joueurs lents (Académie I) : %s reste au rang I avec %d terres au plus" % [bot["name"], Bots.LANDS_PER_RANK])
	atlas[Bots.PACE_KEY]["academy"] = {"1": 5, "2": 3}
	Bots.advance(atlas, START + 31 * DAY)
	_expect(atlas["kingdoms"].values().all(func(bot: Dictionary) -> bool: return Bots.rank(bot) == 2),
		"Les cités ne montent que d’un rang par jour")
	Bots.advance(atlas, START + 40 * DAY)
	_expect(atlas["kingdoms"].values().all(func(bot: Dictionary) -> bool: return Bots.rank(bot) == 4),
		"Académies V et III : les cités s’arrêtent au rang IV, la moyenne des sièges")
	_expect(Bots.pace_population(atlas) == Bots.START_POPULATION, "Sièges peu peuplés : population de départ")
	for seat: String in atlas["seats"]:
		atlas["cities"][atlas["seats"][seat]["capital"]]["population"] = 200_000
	var target := Bots.pace_population(atlas)
	_expect(target == roundi(Bots.POPULATION_SHARE * 200_000), "Sièges de 200 000 habitants : population visée %d" % target)
	var before := int(atlas["kingdoms"][CLAIRVAL]["population"])
	Bots.advance(atlas, START + 41 * DAY)
	_expect(int(atlas["kingdoms"][CLAIRVAL]["population"]) == before + Bots.DAILY_GROWTH,
		"La population croît de %d habitants par jour vers la cible" % Bots.DAILY_GROWTH)
	Bots.advance(atlas, START + 80 * DAY)
	_expect(int(atlas["kingdoms"][CLAIRVAL]["population"]) == target, "La population atteint la cible sans la dépasser")
	atlas[Bots.PACE_KEY] = {"academy": {"1": "5"}}
	_expect(not Territory.valid_map(atlas, ["1", "2"]), "Un relevé de rythme invalide refuse la carte")


## L’horloge de la carte relève l’Académie du siège avant chaque tour des cités.
func _check_pace_from_cities() -> void:
	var world := CityFixture.established(START)
	var atlas := Territory.map_state(world)
	Strategy.ensure(world)
	world.levels["academie"] = 4
	Actions.advance(world, START + DAY)
	_expect(int(atlas.get(Bots.PACE_KEY, {}).get("academy", {}).get("1", 0)) == 4,
		"Le tour quotidien relève l’Académie du siège")
	Actions.advance(world, START + 4 * DAY)
	_expect(atlas["kingdoms"].values().all(func(bot: Dictionary) -> bool: return Bots.rank(bot) == 4),
		"Les cités rejoignent l’Académie IV du joueur")
	var copy: Dictionary = JSON.parse_string(JSON.stringify(atlas))
	_expect(Territory.valid_map(copy, ["1"]), "Le relevé du rythme survit à la sauvegarde JSON")


## Vallée v3, joueurs à l’Académie V dès le départ : une case tous les deux jours au plus, jamais au-delà
## du rang, des essences à portée ou du voisinage de la capitale.
func _check_moderate_expansion() -> void:
	var atlas := Territory.new_map(START, true, Map.VALLEY_V3)
	Map.use_map(atlas)
	atlas[Bots.PACE_KEY] = {"academy": {"1": 5, "2": 5}, "raided": {}}
	var essences := Map.essence_deposits(Map.VALLEY_V3)
	var counts := {}
	var grown_at := {}
	var calm := true
	for day in range(1, 46):
		Bots.advance(atlas, START + day * DAY)
		for capital: String in atlas["kingdoms"]:
			var lands := Influence.bot_lands(atlas, capital).size()
			var previous: int = counts.get(capital, 0)
			if lands > previous:
				calm = calm and lands == previous + 1 and day - int(grown_at.get(capital, -99)) >= Bots.EXPANSION_DAYS
				grown_at[capital] = day
			counts[capital] = lands
			if day == 7:
				_expect(lands <= 4, "J7 : %s tient %d terres (7 avant)" % [atlas["kingdoms"][capital]["name"], lands])
			if day == 14:
				_expect(lands <= 7, "J14 : %s tient %d terres (14 avant)" % [atlas["kingdoms"][capital]["name"], lands])
	_expect(calm, "Jamais plus d’une case tous les %d jours" % Bots.EXPANSION_DAYS)
	for capital: String in atlas["kingdoms"]:
		var bot: Dictionary = atlas["kingdoms"][capital]
		_expect(counts[capital] <= Bots.MAX_LAND and counts[capital] > 0,
			"J45 : %s tient %d terres (%d au plus)" % [bot["name"], counts[capital], Bots.MAX_LAND])
		for id: String in Influence.bot_lands(atlas, capital):
			var steps := Map.distance(Map.coordinates(id), Map.coordinates(capital))
			_expect(steps <= Bots.HOME_RADIUS or (steps <= Bots.ESSENCE_RADIUS and _toward_essence(capital, id, essences)),
				"%s : la terre %s reste autour de la cité ou sur le chemin d’une essence" % [bot["name"], id])
	Map.use(Map.HISTORIC)


## Une terre lointaine d’une cité la rapproche d’une essence à sa portée (chemin vers l’essence).
func _toward_essence(capital: String, id: String, essences: Dictionary) -> bool:
	var center := Map.coordinates(capital)
	for site: String in essences:
		var reach := Map.distance(center, Map.coordinates(site))
		if reach <= Bots.ESSENCE_RADIUS and Map.distance(Map.coordinates(id), Map.coordinates(site)) < reach:
			return true
	return false


## Aube et Cendres ne déclarent jamais de guerre, même agressives et au contact d’un siège développé.
func _check_traders_never_attack() -> void:
	var atlas := Territory.new_map(START, true)
	var worlds := _seats_at_academy(5, 5)
	for capital: String in [CLAIRVAL, CENDRECIME]:
		atlas["kingdoms"][capital]["aggressiveness"] = 1.0
	# Clairval et Cendrecime touchent la ferme de Pandagart.
	atlas["bot_tiles"]["-1:1"] = CLAIRVAL
	atlas["bot_tiles"]["1:0"] = CENDRECIME
	for day in range(1, 61):
		WarMap.launch_bot_raids(atlas, worlds, START + day * DAY, {"1": [], "2": []})
	_expect(atlas.get("wars", {}).is_empty(), "L’Aube et les Cendres ne lancent aucun raid en 60 jours")
	_expect(Bots.threat(atlas["kingdoms"]["-9:19"], {}, 0) == 0.0,
		"Val-du-Cerf (Aube) reste pacifique sur sa fiche")


## Les cités marchandes tracent une route vers un marché de joueur quand il est à portée, puis vers
## leurs voisines ; leur trésor agrandit leur marché jusqu’à rang + 1. Les humains commercent peu.
func _check_trader_routes() -> void:
	var atlas := Territory.new_map(START, true)
	atlas[Bots.PACE_KEY] = {"academy": {"1": 4, "2": 4}, "raided": {}}
	Bots.advance(atlas, START + 4 * DAY)
	Commerce.ensure(atlas)["capitals"] = {"1": 1, "2": 1}
	Commerce.plan_bots(atlas, START + 4 * DAY)
	var routes: Dictionary = atlas[Commerce.KEY]["routes"]
	var to_players := 0
	var to_cities := 0
	for capital: String in atlas["kingdoms"]:
		var bot: Dictionary = atlas["kingdoms"][capital]
		var held := Commerce.routes_of(atlas, capital)
		_expect(held.size() <= Bots.market_level(bot), "%s tient au plus %d routes" % [bot["name"], Bots.market_level(bot)])
		for id: String in held:
			_expect(routes[id]["escort"] == Bots.escort(bot), "%s escorte ses caravanes selon son rang" % bot["name"])
			if Bots.trades(bot):
				var owner := Commerce.holder(atlas, routes[id]["market"])
				if atlas["seats"].has(owner):
					to_players += 1
				elif atlas["kingdoms"].has(owner):
					to_cities += 1
		if not Bots.trades(bot):
			_expect(Bots.market_level(bot) == 1, "%s (humains) ne tient qu’une route" % bot["name"])
	_expect(to_players > 0 and to_cities > 0,
		"Les cités marchandes commercent avec les joueurs et avec leurs voisines (%d · %d)" % [to_players, to_cities])
	var clairval: Dictionary = atlas["kingdoms"][CLAIRVAL]
	atlas[Commerce.KEY]["treasuries"][CLAIRVAL] = 20_000
	atlas[Commerce.KEY]["treasuries"][HAUT_REGAIN] = 20_000
	for day in range(5, 9):
		Commerce.plan_bots(atlas, START + day * DAY)
	var spent := 20_000 - Commerce.treasury(atlas, CLAIRVAL)
	_expect(Bots.market_level(clairval) == Bots.rank(clairval) + Bots.MARKET_OVER_RANK
		and spent == int(Bots.MARKET_UPGRADE_COST[3]) + int(Bots.MARKET_UPGRADE_COST[4]) + int(Bots.MARKET_UPGRADE_COST[5]),
		"Clairval paie son marché jusqu’au niveau %d avec son trésor" % (Bots.rank(clairval) + 1))
	_expect(Commerce.routes_of(atlas, CLAIRVAL).size() == Bots.market_level(clairval) and Commerce.capacity(atlas, CLAIRVAL) == 5,
		"Un marché agrandi tient plus de routes")
	_expect(Commerce.treasury(atlas, HAUT_REGAIN) == 20_000 and Bots.market_level(atlas["kingdoms"][HAUT_REGAIN]) == 1,
		"Haut-Regain garde son trésor pour ses armées")


## Haut-Regain touche la ferme de Pandagart : aucun raid tant que les Académies sont sous le niveau III,
## puis des raids, toujours menés par une cité humaine.
func _check_human_threshold() -> void:
	var atlas := Territory.new_map(START, true)
	atlas["bot_tiles"]["1:1"] = HAUT_REGAIN
	var worlds := _seats_at_academy(Bots.HUMAN_THREAT_ACADEMY - 1, Bots.HUMAN_THREAT_ACADEMY - 1)
	for day in range(1, 61):
		WarMap.launch_bot_raids(atlas, worlds, START + day * DAY, {"1": [], "2": []})
	_expect(atlas.get("wars", {}).is_empty(), "Académies II : aucune menace humaine en 60 jours")
	for world: World in worlds.values():
		world.levels["academie"] = Bots.HUMAN_THREAT_ACADEMY
	var raided_at := 0
	var declared_first := true
	var waited := true
	for day in range(61, 121):
		var at := START + day * DAY
		WarMap.launch_bot_raids(atlas, worlds, at, {"1": [], "2": []})
		if raided_at == 0 and Diplomacy.opposed(atlas, HAUT_REGAIN, "1"):
			raided_at = at
			# Guerre (2026-12-07) : la cité déclare la guerre, attend le préavis de 12 h, puis attaque.
			declared_first = atlas.get("wars", {}).is_empty() and Diplomacy.declared(atlas, HAUT_REGAIN, "1", at) 				and Diplomacy.plan_of(atlas, HAUT_REGAIN).get("at") == at + Diplomacy.NOTICE_SECONDS
			WarMap.launch_bot_attacks(atlas, worlds, at + Diplomacy.NOTICE_SECONDS - 1, {"1": [], "2": []})
			waited = atlas.get("wars", {}).is_empty() and not Diplomacy.at_war(atlas, HAUT_REGAIN, "1", at + Diplomacy.NOTICE_SECONDS - 1)
		WarMap.launch_bot_attacks(atlas, worlds, at + Diplomacy.NOTICE_SECONDS, {"1": [], "2": []})
	_expect(raided_at > 0 and declared_first, "Académies III : Haut-Regain déclare d’abord la guerre à Pandagart (préavis de 12 h)")
	_expect(waited, "Aucune armée ne part pendant le préavis")
	var wars: Array = atlas.get("wars", {}).values()
	_expect(wars.size() >= 1 and wars.all(func(war: Dictionary) -> bool: return war["lead"] == HAUT_REGAIN),
		"Académies III : Haut-Regain lance un raid sur la case de sa frontière")
	if not wars.is_empty():
		var state: Dictionary = wars[0]["state"]
		var units: Dictionary = state["marches"][0]["army"]["units"]
		_expect(units == Bots.raid_force(atlas["kingdoms"][HAUT_REGAIN]), "Le raid part avec l’armée de son rang")
		_expect(int(state["started_at"]) == raided_at + Diplomacy.NOTICE_SECONDS, "L’armée part à la fin du préavis")
		_expect(state.get("size_rhythm", false) and not state.has("battle_time_factor")
			and int(state["battle_limit_ms"]) == WarMap.Siege.BATTLE_LIMIT_TURNS * Battle.BASE_TURN_MS,
			"La cité attaque au rythme normal des batailles (plus de rythme de siège à part)")
		_expect(int(atlas[Bots.PACE_KEY]["raided"].get("1", 0)) == raided_at, "Le raid est noté pour le répit du siège")


## Pas d’acharnement : répit après un raid, retard d’Académie, famine et terres instables épargnent un siège.
func _check_human_restraint() -> void:
	var atlas := Territory.new_map(START, true)
	var worlds := _seats_at_academy(4, 4)
	_expect(Bots.spared_reason(atlas, worlds, "1", START).is_empty(), "Un siège à l’Académie IV peut être visé")
	Bots.note_raid(atlas, "1", START)
	_expect(Bots.spared_reason(atlas, worlds, "1", START + Bots.SEAT_RESPITE - 1) == "repit"
		and Bots.spared_reason(atlas, worlds, "1", START + Bots.SEAT_RESPITE).is_empty(),
		"Après un raid, le siège a %d jours de répit" % (Bots.SEAT_RESPITE / DAY))
	worlds["2"].levels["academie"] = 4 + Bots.LAGGING_GAP
	_expect(Bots.spared_reason(atlas, worlds, "1", START + Bots.SEAT_RESPITE) == "retard",
		"Un siège en retard de %d niveaux d’Académie est épargné" % Bots.LAGGING_GAP)
	worlds["2"].levels["academie"] = 4
	atlas["cities"]["0:0"]["hungry"] = true
	_expect(Bots.spared_reason(atlas, worlds, "1", START + Bots.SEAT_RESPITE) == "famine", "Une capitale affamée est épargnée")
	atlas["cities"]["0:0"]["hungry"] = false
	atlas["tiles"]["0:1"][Influence.SINCE] = START
	_expect(Bots.spared_reason(atlas, worlds, "1", START + Bots.SEAT_RESPITE) == "instable",
		"Un siège qui perd des terres faute d’habitants est épargné")
	atlas["tiles"]["0:1"].erase(Influence.SINCE)
	# Deux cités humaines au contact : jamais deux raids sur le même siège pendant le répit.
	atlas["bot_tiles"]["1:1"] = HAUT_REGAIN
	atlas["bot_tiles"]["-1:2"] = SILEXBOURG
	atlas["tiles"]["-1:1"] = {"city": "0:0", "building": "", "level": 0}
	var days := []
	for day in range(1, 91):
		var before: int = atlas.get("wars", {}).size()
		WarMap.launch_bot_raids(atlas, worlds, START + day * DAY, {"1": [], "2": []})
		WarMap.launch_bot_attacks(atlas, worlds, START + day * DAY + Diplomacy.NOTICE_SECONDS, {"1": [], "2": []})
		if atlas.get("wars", {}).size() > before:
			days.append(day)
	var spaced := true
	for index in range(1, days.size()):
		spaced = spaced and (days[index] - days[index - 1]) * DAY >= Bots.SEAT_RESPITE
	_expect(days.size() >= 2 and spaced, "Les raids humains sur Pandagart sont espacés d’au moins le répit (%s)" % [days])


## Garnison selon le rang ; les humains alignent une armée plus forte que les cités marchandes.
func _check_armies() -> void:
	var trader := {"faction": "aube", "rank": 2}
	var human := {"faction": "humains", "rank": 2}
	# Armées de masse (P2) : les anciens effectifs × 10 soldats, même rapport de force.
	_expect(Bots.garrison(trader) == {"garde": 60} and Bots.escort(trader) == Commerce.BOT_ESCORT and Commerce.BOT_ESCORT == {"garde": 40},
		"Au rang II, une cité marchande garde 60 gardes et escorte de 40 gardes (6 et 4 avant P2)")
	_expect(Bots.garrison(human) == {"garde": 90, "fusilier": 40} and Bots.garrison({"faction": "humains", "rank": 1}) == {"garde": 50, "fusilier": 20},
		"La garnison humaine reste ×10 de l’ancienne, arrondie à la compagnie (rang I : 50 gardes, comme 5 avant)")
	_expect(Bots.army_size(Bots.garrison(human)) > Bots.army_size(Bots.garrison(trader)),
		"À rang égal, la garnison humaine est plus forte")
	_expect(Bots.army_size(Bots.garrison({"faction": "aube", "rank": 5})) > Bots.army_size(Bots.garrison(trader)),
		"La garnison grandit avec le rang")
	_expect(Bots.raid_force({"faction": "humains", "rank": 3}) == {"garde": 180, "fusilier": 60},
		"Au rang III, un raid humain compte 180 gardes et 60 fusiliers (18 et 6 avant P2)")
	var atlas := Territory.new_map(START)
	atlas[Bots.PACE_KEY] = {"academy": {"1": 3, "2": 3}, "raided": {}}
	Bots.advance(atlas, Bots.next_tick(atlas))
	var haut_regain: Dictionary = atlas["kingdoms"][HAUT_REGAIN]
	var tiles := WarMap._battlefield(atlas, HAUT_REGAIN)
	_expect(Bots.rank(haut_regain) == 3 and tiles[HAUT_REGAIN]["defender"]["units"] == Bots.garrison_for(haut_regain)
		and Bots.garrison(haut_regain) == Bots.garrison_for(haut_regain),
		"La capitale humaine se défend avec la garnison de son rang, prise au relevé quotidien")


## Courbe des garnisons : petite aux rangs I–II, des milliers au rang IV, des dizaines de milliers au
## rang V, jamais plus de GARRISON_POPULATION_SHARE de la population de la cité.
func _check_garrison_curve() -> void:
	var sizes := {}
	for faction: String in ["aube", "cendres", "humains"]:
		var previous := 0
		for level in range(Bots.MIN_RANK, Bots.MAX_RANK + 1):
			var size := Bots.army_size(Bots.garrison({"faction": faction, "rank": level, "population": Bots.MAX_POPULATION}))
			sizes["%s/%d" % [faction, level]] = size
			_expect(size > previous, "%s : la garnison grandit à chaque rang (rang %d : %d soldats)" % [faction, level, size])
			previous = size
	_expect(sizes["aube/1"] == 30 and sizes["humains/1"] == 70 and sizes["aube/2"] == 60 and sizes["humains/2"] == 130,
		"Rangs I–II : petites garnisons inchangées (30 et 60 gardes ; humains 70 et 130 soldats)")
	var middle := {"faction": "aube", "rank": 4, "population": 30_000}
	var middle_human := {"faction": "humains", "rank": 4, "population": 30_000}
	_expect(Bots.army_size(Bots.garrison(middle)) >= 1_000 and Bots.army_size(Bots.garrison(middle_human)) < 10_000
		and Bots.army_size(Bots.garrison({"faction": "cendres", "rank": 3, "population": 20_000})) >= 1_000,
		"Rangs III–IV : des milliers de soldats (rang IV : %d, humains %d)" % [Bots.army_size(Bots.garrison(middle)),
			Bots.army_size(Bots.garrison(middle_human))])
	var late := {"faction": "aube", "rank": 5, "population": 50_000}
	var late_human := {"faction": "humains", "rank": 5, "population": 60_000}
	_expect(Bots.army_size(Bots.garrison(late)) >= 10_000 and Bots.army_size(Bots.garrison(late_human)) >= 10_000
		and Bots.army_size(Bots.garrison(late_human)) < 100_000,
		"Rang V : des dizaines de milliers de soldats (%d, humains %d)" % [Bots.army_size(Bots.garrison(late)),
			Bots.army_size(Bots.garrison(late_human))])
	_expect(Bots.army_size(Bots.garrison(late_human)) > Bots.army_size(Bots.garrison(late)),
		"Les cités de paix sont un peu moins défendues que les humains")
	for faction: String in ["aube", "humains"]:
		for people: int in [Bots.START_POPULATION, 25_000, 40_000, Bots.MAX_POPULATION]:
			var units := Bots.garrison({"faction": faction, "rank": 5, "population": people})
			var whole := units.values().all(func(count: int) -> bool: return count % Strategy.ArmyUnits.COMPANY == 0)
			_expect(Bots.army_size(units) <= Bots.GARRISON_POPULATION_SHARE * people and whole,
				"%s rang V, %d habitants : garnison de %d soldats, sous %d %% de la population, par compagnies" % [faction, people,
					Bots.army_size(units), roundi(Bots.GARRISON_POPULATION_SHARE * 100)])
	var small := Bots.garrison({"faction": "humains", "rank": 5, "population": Bots.START_POPULATION})
	_expect(small.has("garde") and small.has("fusilier") and small["fusilier"] > 0,
		"Une cité humaine peu peuplée garde des gardes et des fusiliers (%s)" % [small])


## Migration : une cité du jeu enregistrée avant la courbe garde son ancienne garnison jusqu’au prochain
## relevé quotidien, puis reprend celle de son rang, un rang par jour au plus.
func _check_garrison_migration() -> void:
	var atlas := Territory.new_map(START, true)
	atlas[Bots.PACE_KEY] = {"academy": {"1": 5, "2": 5}, "raided": {}}
	for capital: String in atlas["kingdoms"]:
		var bot: Dictionary = atlas["kingdoms"][capital]
		bot.erase(Bots.GARRISON_KEY)
		bot["rank"] = 5 if capital != CENDRECIME else 2
		bot["population"] = 45_000
	var saved: Dictionary = JSON.parse_string(JSON.stringify(atlas))
	Bots.ensure(saved)
	_expect(Territory.valid_map(saved, ["1", "2"]), "Une carte enregistrée avant la courbe reste valide")
	_expect(Bots.garrison(saved["kingdoms"][CLAIRVAL]) == {"garde": 150}
		and Bots.garrison(saved["kingdoms"][HAUT_REGAIN]) == {"garde": 230, "fusilier": 100},
		"Au chargement, une ancienne cité de rang V garde sa garnison d’avant (150 gardes ; humains 230 et 100 fusiliers)")
	Bots.advance(saved, Bots.next_tick(saved) - 1)
	_expect(Bots.garrison(saved["kingdoms"][CLAIRVAL]) == {"garde": 150}, "Rien ne change avant le relevé quotidien")
	Bots.advance(saved, Bots.next_tick(saved))
	var clairval: Dictionary = saved["kingdoms"][CLAIRVAL]
	var haut_regain: Dictionary = saved["kingdoms"][HAUT_REGAIN]
	var cendrecime: Dictionary = saved["kingdoms"][CENDRECIME]
	_expect(Bots.rank(clairval) == 5 and Bots.garrison(clairval) == Bots.garrison_for(clairval)
		and Bots.army_size(Bots.garrison(clairval)) >= 10_000 and Bots.army_size(Bots.garrison(haut_regain)) >= 10_000,
		"Au relevé quotidien, les cités de rang V reprennent la garnison de leur rang (%d, humains %d)" % [
			Bots.army_size(Bots.garrison(clairval)), Bots.army_size(Bots.garrison(haut_regain))])
	_expect(Bots.rank(cendrecime) == 3 and Bots.garrison(cendrecime) == Bots.garrison_for({"faction": "cendres", "rank": 3,
		"population": cendrecime["population"]}),
		"Une ancienne cité de rang II monte d’un seul rang et prend la garnison du rang III, pas celle du rang V")
	var reloaded: Dictionary = JSON.parse_string(JSON.stringify(saved))
	var kept := Bots.garrison(reloaded["kingdoms"][HAUT_REGAIN])
	_expect(Territory.valid_map(reloaded, ["1", "2"]) and kept.values().all(func(count: Variant) -> bool: return count is int)
		and kept == Bots.garrison(haut_regain), "La carte avec ses garnisons s’enregistre et se relit, en soldats entiers")
	var broken: Dictionary = JSON.parse_string(JSON.stringify(saved))
	broken["kingdoms"][CLAIRVAL][Bots.GARRISON_KEY] = {"garde": -10}
	_expect(not Territory.valid_map(broken, ["1", "2"]), "Une garnison négative refuse la carte")
	var fresh := Territory.new_map(START, true)
	_expect(fresh["kingdoms"].values().all(func(bot: Dictionary) -> bool: return bot[Bots.GARRISON_KEY] == Bots.garrison_for(bot)),
		"Une nouvelle partie part de la garnison de son rang")


func _seats_at_academy(first: int, second: int) -> Dictionary:
	var worlds := {"1": World.new(START), "2": World.new(START)}
	worlds["1"].levels["academie"] = first
	worlds["2"].levels["academie"] = second
	return worlds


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
