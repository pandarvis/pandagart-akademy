extends RefCounted
## Routes commerciales (commerce.gd), règles validées le 2026-12-06 : gain croissant avec la distance
## (par voyage et par heure), routes par niveau de marché, ralentissement en terre étrangère et point
## d’accroche des contrats de passage, interception en guerre et par les pillards, escorte (combat et
## soldats immobilisés), deux sièges sur la même horloge que le serveur, cités bots, absence et
## ancienne sauvegarde (Marché des Halles devenu marché de capitale, livraisons terminées).
## Joué par tests/strategy_test.gd (suite de vérification).

const CityFixture = preload("res://tests/support/city_fixture.gd")
const World = preload("res://scripts/world.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const Commerce = preload("res://scripts/commerce.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const Map = preload("res://scripts/territory_map.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const Report = preload("res://scripts/absence_report.gd")
const START := 1_800_000_000
const DAY := 24 * 3600
## Géographie historique : Pandagart en 0:0, Cendrecime en 2:-2, Clairval en -3:0, Haut-Regain en -12:10.
const CENDRECIME := "2:-2"
const CLAIRVAL := "-3:0"
const REGAIN := "-12:10"
const SILEX := "16:-14"
const OWN_MARKET := "-1:2"

var failures := 0
## Avis passagers des voyages joués par _play_trips (Commerce._notify : rapport, pas de journal).
var notices: Array = []


func run() -> int:
	_distance()
	_capacity()
	_foreign()
	_war()
	_bandits_and_escort()
	_two_seats()
	_bots()
	_absence()
	_old_save()
	_interface()
	return failures


## Cité établie, carte historique, Marché des Halles au niveau `level`.
func _city(level := 1) -> World:
	var city := CityFixture.established(START)
	Strategy.ensure(city)
	Territory.map_state(city, START, Map.HISTORIC)
	if level > 0:
		city.lots["porte"] = "marche"
		city.lot_levels["porte"] = level
	return city


func _open(city: World, market: String) -> Dictionary:
	return Actions.perform(city, "commerce", ["ouvrir", market])


func _route(city: World, market: String) -> String:
	var atlas := Territory.map_state(city)
	for id: String in Commerce.routes_of(atlas, "1"):
		if atlas[Commerce.KEY]["routes"][id]["market"] == market:
			return id
	return ""


## Plus la route est longue, plus elle rapporte, par voyage et par heure.
func _distance() -> void:
	var hourly := 0.0
	var trip := 0
	for steps in range(1, Commerce.MAX_DISTANCE + 1):
		var seconds: int = 2 * (Commerce.LOAD_SECONDS + steps * int(Commerce.STEP_SECONDS["plaine"]))
		var gain := Commerce.trip_gain(steps)
		var rate := gain * 3600.0 / seconds
		_expect(gain > trip and rate > hourly, "Commerce · %d cases rapportent plus que %d, par voyage et par heure" % [steps, steps - 1])
		trip = gain
		hourly = rate
	var city := _city()
	var atlas := Territory.map_state(city)
	var near := Commerce.estimate(atlas, "1", CENDRECIME, city.now)
	var far := Commerce.estimate(atlas, "1", REGAIN, city.now)
	_expect(not near.is_empty() and not far.is_empty() and far["distance"] > near["distance"]
		and far["gain"] > near["gain"] and far["gain_per_hour"] > near["gain_per_hour"],
		"Commerce · Haut-Regain (12 cases) rapporte plus que Cendrecime (2 cases), par voyage et par heure")
	_expect(far["risk"]["bandits"] > near["risk"]["bandits"], "Commerce · la longue route est aussi plus exposée aux pillards")
	var options := Commerce.route_options(atlas, "1", city.now, city)
	_expect(options.size() >= 4 and options.all(func(row: Dictionary) -> bool:
		return row.has("gain_per_hour") and row.has("risk") and row.has("foreign_cells") and row.has("blocker")),
		"Commerce · l’interface reçoit les routes possibles avec gain par heure, risque et cases étrangères")
	# Un voyage ne coûte aucune ressource : seuls les écus changent à son retour.
	var before := city.resources.duplicate()
	var opened := _open(city, REGAIN)
	_expect(opened["ok"] and city.resources == before, "Commerce · ouvrir une route ne coûte aucune ressource")
	var id := _route(city, REGAIN)
	var route: Dictionary = Territory.map_state(city)[Commerce.KEY]["routes"].get(id, {})
	var due := int(route.get("trip_due_at", START))
	var events := {"1": []}
	city.resources["ecus"] = 0.0
	Commerce.advance(Territory.map_state(city), {"1": city}, due, events)
	var intercepted := Commerce.roll_for(id, due) < float(Commerce.risk(Territory.map_state(city), "1", route["path"], due)["total"])
	var ledger := Commerce.ledger(city)
	if intercepted:
		_expect(ledger["intercepted"] == 1 and city.resources["ecus"] == 0.0, "Commerce · voyage intercepté : aucun écu")
	else:
		_expect(ledger["trips"] == 1 and ledger["earned"] == far["gain"] and city.resources["ecus"] == float(far["gain"])
			and city.resources["bois"] == before["bois"], "Commerce · le retour verse les écus du voyage, sans rien dépenser")


## Routes tenues = somme des niveaux des marchés du joueur.
func _capacity() -> void:
	var city := _city(0)
	var atlas := Territory.map_state(city)
	_expect(Commerce.capacity(atlas, "1", city) == 0 and not _open(city, CENDRECIME)["ok"],
		"Commerce · sans marché, aucune route")
	city.lots["porte"] = "marche"
	city.lot_levels["porte"] = 1
	_expect(Commerce.capacity(atlas, "1", city) == 1, "Commerce · Marché des Halles I : une route")
	_expect(_open(city, CENDRECIME)["ok"], "Commerce · la première route s’ouvre")
	var refused := _open(city, CLAIRVAL)
	_expect(not refused["ok"] and refused["message"].begins_with("Vos marchés tiennent déjà 1 route"),
		"Commerce · une seconde route attend un niveau de plus")
	_expect(not _open(city, CENDRECIME)["ok"], "Commerce · une seule route par marché")
	# Un marché bâti sur une case compte aussi : niveau II, deux routes de plus.
	atlas["tiles"][OWN_MARKET] = {"city": atlas["seats"]["1"]["capital"], "building": "marche", "level": 2}
	_expect(Commerce.capacity(atlas, "1", city) == 3, "Commerce · Halles I + marché de case II : trois routes")
	city.strategy_data["units"]["garde"] = 5
	var escorted := Actions.perform(city, "commerce", ["ouvrir", CLAIRVAL, {"garde": 3}])
	_expect(escorted["ok"] and _open(city, OWN_MARKET)["ok"], "Commerce · les deux routes suivantes s’ouvrent, dont une vers son propre marché")
	_expect(not _open(city, REGAIN)["ok"] and Commerce.routes_of(atlas, "1").size() == 3, "Commerce · pas de quatrième route")
	_expect(Territory.build_options(city, OWN_MARKET).is_empty() and "marche" in Territory.BUILDINGS
		and "marche" in Territory._build_options({"city": "0:0", "building": "", "level": 0}, "0:1"),
		"Commerce · le marché se bâtit sur une case libre du territoire")
	# Reprise d’une carte JSON : le marché de case disparaît et les routes en trop ferment de la plus récente à la plus ancienne.
	atlas[Commerce.KEY] = JSON.parse_string(JSON.stringify(atlas[Commerce.KEY]))
	atlas[Commerce.KEY]["routes"]["99"] = {"owner": "1"}
	atlas["tiles"].erase(OWN_MARKET)
	var events := {"1": []}
	Commerce.advance(atlas, {"1": city}, city.now + 1, events)
	_expect(Commerce.routes_of(atlas, "1").size() == 1 and _route(city, CENDRECIME) != ""
		and events["1"].size() == 2 and "Le marché n’existe plus" in events["1"][0]["detail"]
		and "Vos marchés ne tiennent plus" in events["1"][1]["detail"]
		and Strategy.army(city)["garde"] == 5,
		"Commerce · la reprise écarte la route mal formée, ferme les routes en ordre et rend l’escorte")
	_expect(not city.chronicle.any(func(entry: Dictionary) -> bool: return String(entry["title"]).begins_with("Route fermée")),
		"Commerce · la fermeture d’une route reste absente du journal")
	_expect(Actions.perform(city, "commerce", ["fermer", _route(city, CENDRECIME)])["ok"] and Commerce.routes_of(atlas, "1").is_empty(),
		"Commerce · le joueur peut fermer une route")


## Interface (2026-12-06) : une route tracée s’ouvre avec son escorte en un seul ordre ; sa caravane
## avance case par case (aller, chargement au marché, retour, chargement à la capitale) pour la carte.
func _interface() -> void:
	var city := _city(2)
	var atlas := Territory.map_state(city)
	city.strategy_data["units"]["garde"] = 5
	_expect(not Actions.perform(city, "commerce", ["ouvrir", CLAIRVAL, {"garde": 9}])["ok"]
		and Commerce.routes_of(atlas, "1").is_empty() and Strategy.army(city)["garde"] == 5,
		"Interface · une escorte indisponible n’ouvre pas la route et ne prend aucun soldat")
	_expect(not Actions.perform(city, "commerce", ["ouvrir", CLAIRVAL, {"dragon": 1}])["ok"]
		and not Actions.perform(city, "commerce", ["ouvrir", CLAIRVAL, {}, 1])["ok"], "Interface · ordre d’ouverture mal formé refusé")
	var opened := Actions.perform(city, "commerce", ["ouvrir", CLAIRVAL, {"garde": 3}])
	var route: Dictionary = atlas[Commerce.KEY]["routes"].get(opened.get("route_id", ""), {})
	_expect(opened["ok"] and route.get("escort") == {"garde": 3} and Strategy.army(city)["garde"] == 2,
		"Interface · la route s’ouvre avec son escorte en un seul ordre, soldats retirés de la réserve")
	if route.is_empty():
		return
	var path: Array = route["path"]
	var start := int(route["trip_started_at"])
	var due := int(route["trip_due_at"])
	var first := Commerce.caravan_position(atlas, route, start)
	_expect(first.get("leg") == "aller" and first.get("cell") == path[0] and first.get("next") == path[1]
		and is_zero_approx(float(first.get("fraction", 1.0))), "Interface · la caravane part de la capitale")
	var steps := []
	for tick in 40:
		var spot := Commerce.caravan_position(atlas, route, start + floori((due - start) * tick / 40.0))
		steps.append([spot["leg"], path.find(spot["cell"]) + float(spot["fraction"])])
	var outward := steps.filter(func(step: Array) -> bool: return step[0] == "aller").map(func(step: Array) -> float: return step[1])
	var sorted := outward.duplicate()
	sorted.sort()
	_expect(outward.size() > 3 and outward == sorted, "Interface · à l’aller, la caravane avance case par case vers le marché")
	var half := Commerce.caravan_position(atlas, route, start + ceili((due - start) / 2.0) + 1)
	_expect(half.get("leg") == "retour" and half.get("cell") == path[-1], "Interface · à mi-voyage, la caravane repart du marché")
	_expect(Commerce.caravan_position(atlas, route, due - 1).get("leg") == "capitale",
		"Interface · le voyage finit par le chargement à la capitale")
	route["status"] = "halted"
	_expect(Commerce.caravan_position(atlas, route, start).is_empty(), "Interface · une route arrêtée n’a pas de caravane en chemin")
	route["status"] = "running"
	_expect(Actions.perform(city, "commerce", ["fermer", opened["route_id"]])["ok"] and Strategy.army(city)["garde"] == 5,
		"Interface · supprimer la route rend l’escorte à la réserve")


## Terre étrangère : deux fois moins vite, sans péage ; un contrat de passage rendra la vitesse normale.
func _foreign() -> void:
	var city := _city()
	var atlas := Territory.map_state(city)
	var terrain := Map.terrain(Map.coordinates(CENDRECIME), Map.profile_of(atlas))
	var base: int = Commerce.STEP_SECONDS[terrain]
	_expect(Commerce.entry_seconds(atlas, "1", CENDRECIME) == 2 * base and Commerce.entry_seconds(atlas, CENDRECIME, CENDRECIME) == base,
		"Commerce · une terre étrangère se traverse deux fois moins vite, la sienne à vitesse normale")
	var slow := Commerce.estimate(atlas, "1", CENDRECIME, city.now)
	_expect(CENDRECIME in slow["foreign_cells"], "Commerce · l’estimation liste les cases étrangères traversées")
	atlas["passage_contracts"] = {CENDRECIME + ">1": {"speed": 1.0}}
	var contract := Commerce.estimate(atlas, "1", CENDRECIME, city.now)
	_expect(Commerce.entry_seconds(atlas, "1", CENDRECIME) == base and contract["trip_seconds"] < slow["trip_seconds"]
		and contract["gain"] == slow["gain"], "Commerce · un contrat de passage (point d’accroche) rend la vitesse normale")
	atlas["passage_contracts"] = {CENDRECIME + ">1": {"speed": 0.5}}
	_expect(Commerce.entry_seconds(atlas, "1", CENDRECIME) < base, "Commerce · un contrat pourra même accélérer les caravanes")
	atlas.erase("passage_contracts")
	# Moins de voyages, donc moins d’or : sur deux jours, la route ralentie revient moins souvent.
	var fast := slow.duplicate()
	fast["trip_seconds"] = contract["trip_seconds"]
	_expect(floori(2.0 * DAY / slow["trip_seconds"]) <= floori(2.0 * DAY / contract["trip_seconds"])
		and slow["gain_per_hour"] < contract["gain_per_hour"], "Commerce · le ralentissement coûte des voyages et de l’or par heure")


## Guerre : la civilisation ennemie intercepte sur ses terres ou près de ses armées.
func _war() -> void:
	var city := _city()
	var atlas := Territory.map_state(city)
	_expect(_open(city, CENDRECIME)["ok"], "Guerre · route vers Cendrecime")
	var id := _route(city, CENDRECIME)
	var route: Dictionary = atlas[Commerce.KEY]["routes"][id]
	_expect(float(Commerce.risk(atlas, "1", route["path"], city.now)["war"]) == 0.0, "Guerre · en paix, aucune interception ennemie")
	# État de guerre (diplomacy.gd) : Cendrecime, en guerre effective, guette la caravane sur ses terres.
	var at_war := atlas.duplicate(true)
	Diplomacy.declare(at_war, "1", CENDRECIME, city.now - Diplomacy.NOTICE_SECONDS)
	var danger := Commerce.risk(at_war, "1", route["path"], city.now)
	_expect(Commerce.hostile_civs(at_war, "1", city.now).has(CENDRECIME) and float(danger["war"]) > 0.0
		and CENDRECIME in danger["war_cells"], "Guerre · Cendrecime en guerre guette la caravane sur ses terres")
	_expect(Commerce.hostile_civs(at_war, "1", city.now - 1).is_empty(),
		"Guerre · pendant le préavis de 12 h, aucune interception de guerre")
	_expect(Commerce.war_cut(at_war, "1", CENDRECIME, city.now), "Guerre · la route vers une nation ennemie est coupée")
	# Près d’une armée ennemie en marche (Clairval en guerre contre Pandagart) : la case voisine du chemin
	# devient dangereuse ; la route vers Cendrecime, neutre, continue.
	atlas["wars"] = {"1": {"target": "0:-1", "enemy": "1", "lead": CLAIRVAL, "invited": "",
		"state": {"status": "marching", "marches": [{"army": {"owner": CLAIRVAL}, "path": ["0:-1"], "index": 0}]},
		"finished_at": 0}}
	atlas["next_war_id"] = 2
	Diplomacy.declare(atlas, CLAIRVAL, "1", city.now - Diplomacy.NOTICE_SECONDS)
	var near_army := Commerce.risk(atlas, "1", route["path"], city.now)
	_expect(Commerce.hostile_civs(atlas, "1", city.now).has(CLAIRVAL) and not near_army["war_cells"].is_empty()
		and not Commerce.war_cut(atlas, "1", CENDRECIME, city.now),
		"Guerre · une armée ennemie voisine du chemin peut intercepter la caravane")
	# Voyages successifs : chaque issue suit le tirage, la caravane perdue n’apporte rien, la route reprend.
	var intercepted := _play_trips(city, id, 12, true)
	_expect(intercepted > 0, "Guerre · au moins une caravane interceptée sur douze voyages en guerre")
	var entry: Variant = null
	for event: Dictionary in notices:
		if String(event["title"]).begins_with("Caravane interceptée"):
			entry = event
	_expect(entry != null and String(entry["detail"]).contains("ont pris la caravane"),
		"Guerre · l’avis d’interception nomme l’intercepteur et l’or perdu")
	_expect(not city.chronicle.any(func(event: Dictionary) -> bool: return event["category"] == "commerce"),
		"Guerre · aucune entrée de journal pour les caravanes (journal supprimé)")
	_expect(atlas[Commerce.KEY]["routes"].has(id), "Guerre · une interception ne détruit jamais la route")


## Joue `count` voyages de la route `id` en ne passant que par commerce.gd ; vérifie que chaque issue suit
## le tirage déterministe. Renvoie le nombre de caravanes interceptées.
func _play_trips(city: World, id: String, count: int, keep_war := false) -> int:
	var atlas := Territory.map_state(city)
	var intercepted := 0
	for index in count:
		var route: Dictionary = atlas[Commerce.KEY]["routes"].get(id, {})
		if route.is_empty():
			return intercepted
		if route["status"] == "halted":
			var resume := int(route["resume_at"])
			Commerce.advance(atlas, {"1": city}, resume, {"1": []})
			_expect(route["status"] == "running" and int(route["trip_started_at"]) == resume and not route.has("lost_cell"),
				"Commerce · la route reprend après le délai d’interruption")
			continue
		var due := int(route["trip_due_at"])
		# keep_war : la guerre (diplomacy.gd) dure tant qu’aucune paix n’est signée.
		var danger := Commerce.risk(atlas, "1", route["path"], due)
		var expected := Commerce.roll_for(id, due) < float(danger["total"])
		var before := Commerce.ledger(city)
		city.resources["ecus"] = 0.0
		var coins: float = city.resources["ecus"]
		var escort: int = route["escort"].values().reduce(func(sum: int, value: int) -> int: return sum + value, 0)
		var foreseen := Commerce.forecast(atlas, id, city)
		var events := {"1": []}
		Commerce.advance(atlas, {"1": city}, due, events)
		notices.append_array(events["1"])
		var after := Commerce.ledger(city)
		_expect(int(foreseen.get("at", -1)) == due and bool(foreseen.get("lost", false)) == (route["status"] == "halted"),
			"Commerce · la notification prévue annonce l’issue réelle du voyage")
		if expected and escort == 0:
			intercepted += 1
			_expect(after["intercepted"] == before["intercepted"] + 1 and city.resources["ecus"] == coins
				and route["status"] == "halted" and int(route["resume_at"]) == due + Commerce.HALT_SECONDS
				and String(route.get("lost_cell", "")) in route["path"],
				"Commerce · caravane interceptée : or du voyage perdu, reprise dans six heures, lieu marqué sur la route")
		elif not expected:
			_expect(after["trips"] == before["trips"] + 1 and city.resources["ecus"] > coins,
				"Commerce · caravane arrivée : les écus du voyage sont versés")
		else:
			intercepted += 1
	return intercepted


## Pillards sur une longue route exposée, puis escorte : combat, soldats immobilisés et rendus.
func _bandits_and_escort() -> void:
	var city := _city()
	var atlas := Territory.map_state(city)
	city.levels["academie"] = 5
	city.resources["ecus"] = 0.0
	_expect(_open(city, SILEX)["ok"], "Pillards · route longue vers Silexbourg")
	var id := _route(city, SILEX)
	var route: Dictionary = atlas[Commerce.KEY]["routes"][id]
	var danger := Commerce.risk(atlas, "1", route["path"], city.now)
	_expect(float(danger["bandits"]) > 0.1 and float(danger["war"]) == 0.0, "Pillards · une longue route hors de ses terres est guettée")
	var lost := _play_trips(city, id, 16)
	_expect(lost > 0, "Pillards · au moins une caravane prise sur seize voyages exposés")
	# Escorte : trois cents gardes immobilisés sur la route (P2 : soldats).
	city.strategy_data["units"]["garde"] = 400
	var refused := Actions.perform(city, "commerce", ["escorte", id, {"garde": 600}])
	_expect(not refused["ok"] and city.strategy_data["units"]["garde"] == 400, "Escorte · impossible d’affecter des soldats absents")
	_expect(Actions.perform(city, "commerce", ["escorte", id, {"garde": 300}])["ok"]
		and city.strategy_data["units"]["garde"] == 100 and route["escort"] == {"garde": 300},
		"Escorte · trois cents gardes quittent la réserve pour la route")
	_expect(Strategy.war_troops(city, {"garde": 200}).is_empty() and Strategy.garrison(city).get("garde", 0) == 100
		and Commerce.escorts(atlas, "1") == {"garde": 300}, "Escorte · les soldats escortés sont indisponibles pour les autres combats")
	var defended := 0
	for index in 24:
		route = atlas[Commerce.KEY]["routes"][id]
		var due := int(route["trip_due_at"]) if route["status"] == "running" else int(route["resume_at"])
		var attacked: bool = route["status"] == "running" \
			and Commerce.roll_for(id, due) < float(Commerce.risk(atlas, "1", route["path"], due)["total"])
		var before := Commerce.ledger(city)
		city.resources["ecus"] = 0.0
		var coins: float = city.resources["ecus"]
		Commerce.advance(atlas, {"1": city}, due, {"1": []})
		if attacked:
			defended += 1
			var after := Commerce.ledger(city)
			_expect(after["defended"] == before["defended"] + 1 and after["intercepted"] == before["intercepted"]
				and city.resources["ecus"] > coins and route["status"] == "running"
				and int(route["escort"].get("garde", 0)) <= 300, "Escorte · les gardes repoussent les pillards et l’or arrive")
		if defended >= 2:
			break
	_expect(defended > 0, "Escorte · l’escorte a combattu au moins une fois")
	var kept: int = route["escort"].get("garde", 0)
	_expect(Actions.perform(city, "commerce", ["fermer", id])["ok"] and city.strategy_data["units"]["garde"] == 100 + kept,
		"Escorte · à la fermeture de la route, les survivants rentrent à la capitale")


## Deux sièges sur une carte commune, avancés comme le serveur de la vallée.
func _two_seats() -> void:
	var atlas := Territory.new_map(START, true, Map.HISTORIC)
	var first := CityFixture.established(START)
	var second := CityFixture.established(START)
	var worlds := {"1": first, "2": second}
	for seat: String in worlds:
		Strategy.ensure(worlds[seat])
		worlds[seat].bind_deposit_map(atlas, seat)
	first.lots["porte"] = "marche"
	first.lot_levels["porte"] = 1
	second.lots["porte"] = "marche"
	second.lot_levels["porte"] = 2
	var lunargent: String = atlas["seats"]["2"]["capital"]
	var opened := Commerce.perform(atlas, worlds, "1", ["ouvrir", lunargent])
	_expect(opened["ok"] and Commerce.markets(atlas).get(lunargent, {}).get("kind") == "capitale",
		"Vallée · le Marché des Halles de l’autre cité accueille une route")
	_expect(Commerce.perform(atlas, worlds, "2", ["ouvrir", CENDRECIME])["ok"]
		and Commerce.perform(atlas, worlds, "2", ["ouvrir", CLAIRVAL])["ok"]
		and not Commerce.perform(atlas, worlds, "2", ["ouvrir", REGAIN])["ok"],
		"Vallée · Halles II : la seconde cité tient deux routes")
	_expect(not Commerce.perform(atlas, worlds, "1", ["fermer", Commerce.routes_of(atlas, "2")[0]])["ok"],
		"Vallée · une cité ne ferme pas la route de l’autre")
	var foreign := Commerce.estimate(atlas, "1", lunargent, START)
	_expect(lunargent in foreign["foreign_cells"], "Vallée · la terre de l’autre joueur ralentit aussi les caravanes")
	Actions.advance_map(worlds, START + 3 * DAY, atlas)
	var both: bool = Commerce.ledger(first)["trips"] + Commerce.ledger(first)["intercepted"] > 0 \
		and Commerce.ledger(second)["trips"] + Commerce.ledger(second)["intercepted"] > 0
	_expect(both and first.now == START + 3 * DAY and second.now == START + 3 * DAY,
		"Vallée · les caravanes des deux cités tournent sur l’horloge commune du serveur")
	var copy: Dictionary = JSON.parse_string(JSON.stringify(atlas))
	_expect(copy[Commerce.KEY]["routes"].size() == atlas[Commerce.KEY]["routes"].size()
		and Commerce.routes_view(copy, "1", START + 3 * DAY).size() == 1,
		"Vallée · l’instantané JSON de la carte garde les routes lisibles par l’interface")


## Cités bots : un marché à leur cœur et des routes tracées seules, mêmes règles.
func _bots() -> void:
	var city := _city()
	var atlas := Territory.map_state(city)
	_expect(Commerce.markets(atlas).get(CENDRECIME, {}).get("kind") == "cite", "Bots · chaque cité bot a un marché")
	Commerce.Bots.Mind.seed_game(atlas, 109)
	Actions.advance(city, START + 4 * DAY)
	var capitals: Array = atlas["kingdoms"].keys()
	var held := 0
	for capital: String in capitals:
		var routes := Commerce.routes_of(atlas, capital)
		held += routes.size()
		_expect(routes.size() <= Commerce.capacity(atlas, capital), "Bots · %s tient au plus les routes de son marché" % atlas["kingdoms"][capital]["name"])
		for id: String in routes:
			_expect(atlas[Commerce.KEY]["routes"][id]["escort"] == Commerce.Bots.escort(atlas["kingdoms"][capital]), "Bots · les caravanes bots sont escortées selon leur rang")
	_expect(held >= 3, "Bots · les cités ont ouvert plusieurs routes après quatre conseils")
	Actions.advance(city, START + 7 * DAY)
	var earned := 0
	for capital: String in capitals:
		earned += Commerce.treasury(atlas, capital)
	_expect(earned > 0, "Bots · leurs caravanes rapportent des écus à leur trésor")


## Bilan d’absence : or gagné et caravanes interceptées, rattrapés hors ligne.
func _absence() -> void:
	var city := _city()
	city.resources["ecus"] = 0.0
	_expect(_open(city, CENDRECIME)["ok"], "Absence · une route tourne")
	var before := city.absence_snapshot()
	Actions.advance(city, START + 2 * DAY)
	var after := city.absence_snapshot()
	var book := Commerce.ledger(city)
	var report := Report.build(before, after, 2 * DAY)
	var row := {}
	for section: Dictionary in report.get("sections", []):
		for line: Dictionary in section["rows"]:
			if line["title"] == "Routes commerciales":
				row = line
	_expect(int(book["trips"]) >= 4 and not row.is_empty() and String(row["detail"]).contains("%d écus gagnés" % book["earned"])
		and row["action"]["route"] == "market", "Absence · le bilan résume les voyages et l’or gagné hors ligne")
	before = after
	after = before.duplicate(true)
	after["now"] = int(before["now"]) + DAY
	after["commerce"]["intercepted"] = int(before["commerce"].get("intercepted", 0)) + 2
	report = Report.build(before, after, DAY)
	var threat := ""
	for section: Dictionary in report.get("sections", []):
		for line: Dictionary in section["rows"]:
			if line["title"] == "Routes commerciales":
				threat = section["id"] + "|" + line["detail"]
	_expect(threat == "menaces|2 caravanes interceptées", "Absence · les caravanes interceptées apparaissent parmi les menaces")


## Ancienne sauvegarde : marché de la cité devenu marché de capitale, livraisons terminées.
func _old_save() -> void:
	var city := CityFixture.established(START)
	city.lots["porte"] = "marche"
	city.lot_levels["porte"] = 2
	city.resources["ecus"] = 10.0
	city.strategy_data["markets"] = {"aube": {"cycle": 1, "stock": {"bois": 18}}}
	city.strategy_data["shipments"] = [
		{"city": "aube", "good": "bois", "side": "buy", "quantity": 5, "total": 40, "unit_price": 8, "started_at": START, "due_at": START + 60},
		{"city": "cendres", "good": "pierre", "side": "sell", "quantity": 3, "total": 12, "unit_price": 4, "started_at": START, "due_at": START + 90},
		{"city": "aube", "good": "inconnu", "side": "sell", "quantity": 1, "total": 999}]
	var saved: Dictionary = JSON.parse_string(JSON.stringify(city.snapshot()))
	var restored := World.new(START)
	_expect(restored.restore(saved), "Ancienne sauvegarde · la partie se relit")
	var wood: float = restored.resources["bois"]
	Strategy.ensure(restored)
	_expect(restored.resources["bois"] == wood + 5 and restored.resources["ecus"] == 22.0
		and not restored.strategy_data.has("shipments") and not restored.strategy_data.has("markets"),
		"Ancienne sauvegarde · les livraisons en cours se terminent et les comptoirs ferment")
	_expect(restored.chronicle.any(func(entry: Dictionary) -> bool: return entry["title"] == "Comptoirs fermés"),
		"Ancienne sauvegarde · la chronique annonce la fermeture des comptoirs")
	Strategy.ensure(restored)
	_expect(restored.resources["bois"] == wood + 5, "Ancienne sauvegarde · une livraison n’est jamais versée deux fois")
	var atlas := Territory.map_state(restored)
	_expect(Commerce.capacity(atlas, "1", restored) == 2 and Commerce.markets(atlas, restored, "1").get("0:0", {}).get("kind") == "capitale",
		"Ancienne sauvegarde · le Marché des Halles devient un marché de capitale (deux routes)")
	_expect(Actions.perform(restored, "trade", ["aube", "bois", "sell", 1])["ok"] == false,
		"Ancienne sauvegarde · l’ancien ordre d’échange au comptoir n’existe plus")


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	printerr("ÉCHEC — ", message)
