extends SceneTree

const Actions = preload("res://scripts/city_actions.gd")
const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const Session = preload("res://scripts/valley_session.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const WarMap = preload("res://scripts/war_map.gd")
const Daily = preload("res://scripts/daily_goals.gd")
const Goals = preload("res://scripts/academy_goals.gd")
const Map = preload("res://scripts/territory_map.gd")
const HOUR := 3600
const START := 1_800_000_000
const RAID_AT := START + 184 * Bots.DAY
const CODES := ["forme-une", "forme-deux"]

var failures := 0


class TestHost extends Session:
	var clock := START

	func _timestamp() -> int:
		return clock


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_solo()
	_test_invalid_march_rows()
	_test_conquered_market()
	_test_defeat_return()
	_test_economic_deterrence()
	_test_allied_crossing()
	_test_joint_without_loot()
	await _test_invitation_closure()
	await _test_joint_and_restart()
	await _test_bot_siege()
	if failures == 0:
		print("OK — guerres sur la carte")
	quit(failures)


func _test_solo() -> void:
	var world := World.new(START)
	_prepare_army(world, 20)
	for index in World.EXPEDITION_CREDIT_LIMIT:
		world.reserve_expedition_reward()
	world.resources["cristaux"] = world.storage_capacity("cristaux")
	var result := Actions.perform(world, "guerre", ["envoyer", "2:0", {"garde": 12}])
	_expect(result.get("ok", false), "Une armée peut partir vers le repaire de la vraie carte")
	if not result.get("ok", false):
		return
	var id: String = result["war_id"]
	_expect(Strategy.army(world)["garde"] == 8, "Les troupes sont réservées au départ")
	_expect("Les repaires se sont vidés." in result["message"],
		"Une sortie sur la carte utilise les mêmes crédits de butin que les expéditions")
	var folder := "user://war-solo-%s" % Time.get_ticks_usec()
	var store := Store.new(folder)
	_expect(store.save(world), "La marche solo est sauvegardée sur disque")
	var stepped: World = Store.new(folder).load_world(START)
	_expect(Territory.state(stepped)["wars"].has(id), "Le chargement solo restaure la marche")
	Actions.advance(world, START + HOUR)
	var campaigns: Dictionary = Territory.state(world).get("wars", {})
	var war: Dictionary = campaigns.get(id, {})
	var marches: Array = war.get("marches", [])
	_expect(war.get("status") == "marching" and not marches.is_empty() and marches[0]["position"] != "2:0",
		"L’armée progresse case par case")
	Actions.advance(world, START + 48 * HOUR)
	for hour in range(1, 49):
		Actions.advance(stepped, START + hour * HOUR)
	var finished: Dictionary = Territory.state(world)["wars"][id]
	_expect(finished["status"] == "finished" and finished["battle"]["winner"] == "attacker"
		and Strategy.army(world)["garde"] > 8, "L’armée assiège le repaire puis rentre avec son bilan")
	_expect(world.resources["cristaux"] == world.storage_capacity("cristaux"),
		"La victoire partie sans crédit ne livre pas de butin même quand le seau s’est rechargé")
	_expect(finished == Territory.state(stepped)["wars"][id]
		and Strategy.army(world) == Strategy.army(stepped) and world.population == stepped.population,
		"Deux jours de rattrapage donnent le même bilan, les mêmes troupes et la même population")
	for resource in world.resources:
		_expect(is_equal_approx(world.resources[resource], stepped.resources[resource]),
			"Le rattrapage conserve le stock de " + resource)
	DirAccess.remove_absolute(folder.path_join("a.json"))
	DirAccess.remove_absolute(folder)


func _test_invalid_march_rows() -> void:
	var world := World.new(START)
	_prepare_army(world, 1)
	var result := Actions.perform(world, "guerre", ["envoyer", "2:0", {"garde": 1, "eclaireur": 0}])
	_expect(not result["ok"] and not str(result.get("message", "")).is_empty(),
		"Une ligne à zéro bloque l’ordre de marche et explique le refus")
	_expect(Territory.state(world)["wars"].is_empty() and Strategy.army(world)["garde"] == 1,
		"Une marche refusée laisse le garde en réserve")


func _test_conquered_market() -> void:
	var world := World.new(START)
	var atlas := Territory.map_state(world)
	Strategy.ensure(world)
	var sale := Strategy.dispatch_trade(world, "aube", "bois", "sell")
	_expect(sale["ok"], "Clairval reçoit des ordres tant que son royaume contrôle sa capitale")
	if not sale["ok"]:
		return
	_expect(WarMap._transfer(atlas, {"1": world}, {"tile": "-3:0", "from_owner": "-3:0",
		"to_owner": "1", "to_city": "0:0"}), "Le siège prend la capitale de Clairval")
	_expect(not world.strategy_data["markets"].has("aube"), "La conquête ferme immédiatement le stock de Clairval")
	var restored := World.new(START)
	_expect(restored.restore(JSON.parse_string(JSON.stringify(world.snapshot()))), "La conquête et le contrat se rechargent")
	Strategy.ensure(restored)
	var coins: float = restored.resources["ecus"]
	Actions.advance(restored, int(sale["due_at"]))
	_expect(restored.resources["ecus"] == coins + sale["total"] and restored.strategy_data["shipments"].is_empty(),
		"La caravane partie avant la conquête rapporte le prix convenu")
	Actions.advance(restored, int(sale["due_at"]) + 90)
	_expect(restored.resources["ecus"] == coins + sale["total"], "Le paiement du contrat n’est versé qu’une fois")
	var quote := Strategy.trade_quote(restored, "aube", "bois")
	var wood: float = restored.resources["bois"]
	var order := Strategy.dispatch_trade(restored, "aube", "bois", "sell")
	_expect(not quote["ok"] and not order["ok"] and not str(order.get("message", "")).is_empty()
		and restored.resources["bois"] == wood and not restored.strategy_data["markets"].has("aube"),
		"La cotation et l’ordre refusent le comptoir conquis sans recréer de stock")
	_expect(Strategy.trade_quote(restored, "cendres", "bois")["ok"], "Cendrecime reste une destination commerciale")


func _test_defeat_return() -> void:
	var world := World.new(START)
	_prepare_army(world, 3)
	world.population = world.housing_capacity()
	world.resources["vivres"] = 2_000.0
	var order := Actions.perform(world, "guerre", ["envoyer", "-3:1", {"garde": 3}])
	_expect(order.get("ok", false), "Une petite armée peut prendre le risque d’attaquer le second repaire")
	if not order.get("ok", false):
		return
	var id: String = order["war_id"]
	var arrival: int = order["arrival_at"]
	var war: Dictionary = {}
	for hour in range(1, 13):
		Actions.advance(world, arrival + hour * HOUR)
		war = Territory.state(world)["wars"][id]
		if not war["result"].is_empty():
			break
	_expect(war.get("result", {}).get("outcome") == "rout" and war["status"] == "retreating",
		"Une défaite ramène les blessés sur le trajet du retour")
	if war.get("status") != "retreating":
		return
	var returning: Dictionary = war["returns"][0]
	Actions.advance(world, int(returning["arrival_at"]) - 1)
	var people := world.population
	Actions.advance(world, returning["arrival_at"])
	var wounds: int = war["battle"]["forces"]["attacker"]["wounded"]
	_expect(wounds > 0 and world.population == people and Strategy.army(world)["garde"] == 0
		and world.strategy_data.get("convalescence", {}).get("count") == wounds,
		"Les blessés qui rentrent dans la capitale pleine attendent un logement")


func _test_economic_deterrence() -> void:
	var quiet := World.new(RAID_AT - Bots.DAY)
	_prepare_army(quiet, 28)
	var atlas := Territory.map_state(quiet)
	_add_frontier(atlas, quiet)
	quiet.levels["futaie"] = 25
	quiet.receive_wounded(50)
	_expect(quiet.assign_workers("futaie", 40), "L’économie forte dispose des ouvriers de la futaie")
	Actions.advance(quiet, RAID_AT)
	var bot: Dictionary = atlas["kingdoms"]["2:-2"]
	var danger := Bots.threat(bot, quiet.production_rates(true), 0)
	_expect(danger < Bots.RAID_MIN_THREAT and Territory.state(quiet)["wars"].is_empty(),
		"Même au jour favorable, une économie forte décourage le bot")


func _test_joint_and_restart() -> void:
	var folder := "user://war-joint-%s" % Time.get_ticks_usec()
	var port := randi_range(32_000, 43_000)
	var host := _host(port, folder, START)
	if host == null:
		return
	var atlas: Dictionary = host.territory_map
	atlas["bot_tiles"]["2:-1"] = "2:-2"
	atlas["tiles"]["1:0"] = _plot("2:2")
	_prepare_army(host._worlds[1], 40)
	_prepare_army(host._worlds[2], 40)
	for city: World in host._worlds.values():
		Daily.open_day(city.academy_goals, 200, 1, ["victory"])
	var clients := await _clients(port)
	if clients.is_empty():
		_close(host, clients, folder)
		return
	var first: Session = clients[0]
	var second: Session = clients[1]
	await _order(first, ["envoyer", "2:2", {"garde": 22}], false)
	_expect(first.snapshot["strategy"]["units"]["garde"] == 40, "La capitale alliée est une cible interdite")
	var solo := await _order(first, ["envoyer", "2:0", {"garde": 8}], true)
	await _refresh_at(host, clients, START + 1, func() -> bool: return not _war(first, solo.get("war_id", "")).is_empty())
	_expect(not second.snapshot["wars"].has(solo.get("war_id")), "L’alliée ne reçoit pas les expéditions solo")
	await _refresh_at(host, clients, START + 20 * HOUR, func() -> bool:
		return _war(first, solo.get("war_id", "")).get("status") == "finished")
	var invitation := await _order(first, ["inviter", "2:-1", {"garde": 22}], true)
	var id: String = invitation.get("war_id", "")
	if id.is_empty():
		_close(host, clients, folder)
		return
	var reserved: int = first.snapshot["strategy"]["units"]["garde"]
	_expect(invitation.get("conquest_recipient") == {"seat": "1", "city": "0:0"}
		and WarMap.seat_view(atlas, "2")[id].get("conquest_recipient") == invitation.get("conquest_recipient"),
		"Les deux cités connaissent le bénéficiaire avant l’acceptation")
	_expect(reserved < 20 and second.snapshot["strategy"]["units"]["garde"] == 40,
		"Chaque siège engage uniquement ses propres réserves")
	await _order(first, ["rejoindre", id, {"garde": 1}], false)
	var joined := await _order(second, ["rejoindre", id, {"garde": 16}], true)
	var marches: Array = _war(second, id).get("marches", [])
	_expect(marches.size() == 2, "Il faut un ordre authentifié de chaque siège pour lancer les deux marches")
	var halfway := host.clock + HOUR
	await _refresh_at(host, clients, halfway, func() -> bool:
		return _war(first, id).get("status") == "marching" and _war(second, id).get("status") == "marching")
	var before := _war(first, id).duplicate(true)
	_close(host, clients)

	host = _host(port, folder, halfway)
	if host == null:
		_close(host, [], folder)
		return
	clients = await _clients(port)
	if clients.is_empty():
		_close(host, clients, folder)
		return
	first = clients[0]
	second = clients[1]
	_expect(_same_json(_war(first, id), before) and not before.is_empty(), "La marche reprend à la même position après redémarrage")
	var finish := int(joined.get("arrival_at", halfway)) + 30 * HOUR
	await _refresh_at(host, clients, finish, func() -> bool:
		return _war(first, id).get("status") == "finished" and _war(second, id).get("status") == "finished")
	var ended := _war(first, id)
	var transfer: Dictionary = ended.get("result", {}).get("ownership_change", {})
	_expect(transfer.get("to_owner") == "1" and first.territory_map["tiles"].get("2:-1", {}).get("city") == "0:0"
		and not first.territory_map["bot_tiles"].has("2:-1"), "Les deux sièges prennent la case bot pour la cité de tête")
	var sources: Dictionary = ended.get("battle", {}).get("forces", {}).get("attacker", {}).get("sources", {})
	_expect(sources.get("1", {}).get("initial") == {"garde": 22} and sources.get("2", {}).get("initial") == {"garde": 16},
		"Le bilan commun attribue les effectifs initiaux aux deux sièges")
	var stock: Dictionary = first.snapshot["strategy"]["units"].duplicate()
	var chronicle: Array = first.snapshot["chronicle"].filter(func(entry: Dictionary) -> bool:
		return entry["category"] == "guerre")
	_close(host, clients)
	host = _host(port, folder, finish + HOUR)
	if host != null:
		clients = await _clients(port)
		if not clients.is_empty():
			first = clients[0]
			var after: Array = first.snapshot["chronicle"].filter(func(entry: Dictionary) -> bool:
				return entry["category"] == "guerre")
			_expect(first.snapshot["strategy"]["units"] == stock, "Les troupes rentrées ne sont créditées qu’une fois")
			_expect(_same_json(_war(first, id), ended), "Le bilan terminé est identique après redémarrage")
			_expect(_same_json(after, chronicle), "La chronique de guerre ne se répète pas après redémarrage")
			_expect(first.snapshot["academy_goals"].get("won") and clients[1].snapshot["academy_goals"].get("won"),
				"Le serveur redémarré conserve la victoire de chacune des deux Académies")
	_close(host, clients, folder)


func _test_allied_crossing() -> void:
	var atlas := Territory.new_map(START, true)
	var lead := World.new(START)
	var ally := World.new(START)
	var worlds := {"1": lead, "2": ally}
	_prepare_army(ally, 40)
	_expect(Territory.perform_on_map(lead, atlas, "1", ["claim", "1:1", "0:0"])["ok"], "Les Prés du Gué sont rattachables")
	Actions.advance_map(worlds, START + HOUR, atlas)
	var order := WarMap.perform(atlas, worlds, "2", ["envoyer", "2:0", {"garde": 18}])
	_expect(order["ok"], "Lunargent part vers le repaire")
	if not order["ok"]:
		return
	var id: String = order["war_id"]
	var crossing: String = WarMap.seat_view(atlas, "2")[id]["marches"][0]["path"][1]
	_expect(Territory.perform_on_map(lead, atlas, "1", ["claim", crossing, "0:0"])["ok"],
		"Pandagart peut rattacher la prochaine case de marche")
	var rival_claim := Territory.perform_on_map(ally, atlas, "2", ["claim", crossing, "2:2"])
	var notice := "%s rattache %s. Vos armées peuvent continuer à la traverser." % [
		atlas["cities"]["0:0"]["name"], Map.title(crossing)]
	_expect(not rival_claim["ok"] and rival_claim["message"] == notice, "Le rattachement réservé annonce le droit de passage")
	Actions.advance_map(worlds, int(order["arrival_at"]) + 24 * HOUR, atlas)
	var campaign: Dictionary = WarMap.seat_view(atlas, "2")[id]
	var returns: Array = campaign["returns"]
	_expect(campaign["status"] == "finished" and campaign["result"].get("outcome") == "victory"
		and not returns.is_empty() and crossing in returns[0]["path"],
		"Le rattachement allié sur la marche laisse l’armée gagner et rentrer par cette case")
	_expect(not Territory.perform_on_map(ally, atlas, "2", ["claim", crossing, "2:2"])["ok"]
		and not WarMap.perform(atlas, worlds, "2", ["envoyer", crossing, {"garde": 1}])["ok"],
		"La case alliée ne peut être ni rattachée ni attaquée")
	_expect(WarMap.perform(atlas, worlds, "2", ["envoyer", "2:0", {"garde": 1}])["ok"]
		and crossing in WarMap.seat_view(atlas, "2")[str(int(id) + 1)]["marches"][0]["path"],
		"Le calcul d’un nouveau trajet emprunte la case alliée")


func _test_joint_without_loot() -> void:
	var atlas := Territory.new_map(START, true)
	var lead := World.new(START)
	var ally := World.new(START)
	var worlds := {"1": lead, "2": ally}
	for city: World in [lead, ally]:
		Daily.open_day(city.academy_goals, 200, 1, ["victory"])
		_prepare_army(city, 40)
		city.resources["cristaux"] = city.storage_capacity("cristaux")
		for index in World.EXPEDITION_CREDIT_LIMIT:
			city.reserve_expedition_reward()
	var invited := WarMap.perform(atlas, worlds, "1", ["inviter", "2:0", {"garde": 40}])
	if not invited["ok"]:
		_expect(false, "La campagne commune est proposée")
		return
	var id: String = invited["war_id"]
	var joined := WarMap.perform(atlas, worlds, "2", ["rejoindre", id, {"garde": 1}])
	if not joined["ok"]:
		_expect(false, "La campagne commune part au repaire")
		return
	Actions.advance_map(worlds, int(joined["arrival_at"]) + 24 * HOUR, atlas)
	_expect(WarMap.seat_view(atlas, "1")[id]["result"].get("outcome") == "victory", "La campagne commune est gagnée")
	for city: World in [lead, ally]:
		_expect(city.academy_goals["won"] and Goals.daily_rows(city)[0]["ready"]
			and city.resources["cristaux"] == city.storage_capacity("cristaux"),
			"Chaque Académie compte la victoire commune même sans crédit de butin")
		_expect(city.chronicle.any(func(entry: Dictionary) -> bool:
			return entry["title"] == "Victoire commune comptée pour vos deux Académies." and entry.get("war_id") == id),
			"La chronique annonce le crédit commun")
		var restored := World.new(START)
		_expect(restored.restore(JSON.parse_string(JSON.stringify(city.snapshot()))) and restored.academy_goals["won"],
			"La victoire commune reste acquise au rechargement")
		var legacy := city.snapshot()
		legacy["academy_goals"]["won"] = false
		_expect(restored.restore(legacy), "Une sauvegarde antérieure au crédit est lisible")
		Goals.sync(restored, 201, atlas, "1" if city == lead else "2")
		_expect(restored.academy_goals["won"], "Une victoire commune déjà résolue est reconnue à la reprise")


func _test_invitation_closure() -> void:
	var folder := "user://war-invitations-%s" % Time.get_ticks_usec()
	var port := randi_range(23_000, 31_999)
	var host := _host(port, folder, START)
	if host == null:
		return
	for city: World in host._worlds.values():
		_prepare_army(city, 40)
	var clients := await _clients(port)
	if clients.is_empty():
		_close(host, clients, folder)
		return
	for action: String in ["retirer", "decliner"]:
		var invitation := await _order(clients[0], ["inviter", "2:0", {"garde": 35}], true)
		var id: String = invitation.get("war_id", "")
		if id.is_empty():
			break
		var actor := 0 if action == "retirer" else 1
		await _order(clients[1 - actor], [action, id], false)
		await _order(clients[actor], [action, id], true)
		await _order(clients[1], ["rejoindre", id, {"garde": 1}], false)
		await _order(clients[actor], [action, id], false)
		_expect(Strategy.army(host._worlds[1])["garde"] == 40
			and not Strategy.hero_in_war(host._worlds[1], "runes"), "La clôture libère l’armée une seule fois")
		_expect(clients[actor].snapshot["chronicle"][0].get("war_id") == id
			and WarMap.valid_save(host.territory_map), "La clôture conserve son identifiant et peut être sauvegardée")
	var invitation := await _order(clients[0], ["inviter", "2:0", {"garde": 35}], true)
	var id: String = invitation.get("war_id", "")
	if not id.is_empty():
		await _order(clients[1], ["rejoindre", id, {"garde": 1}], true)
		await _order(clients[0], ["retirer", id], false)
		await _order(clients[1], ["decliner", id], false)
		_expect(Strategy.army(host._worlds[1])["garde"] == 5 and Strategy.army(host._worlds[2])["garde"] == 39,
			"Une acceptation traitée en premier conserve les deux armées en marche")
	_close(host, clients, folder)


func _test_bot_siege() -> void:
	var folder := "user://war-frontier-%s" % Time.get_ticks_usec()
	var port := randi_range(43_001, 54_000)
	var host := _host(port, folder, RAID_AT - Bots.DAY)
	if host == null:
		return
	var defender: World = host._worlds[1]
	_prepare_army(defender, 28)
	_prepare_army(host._worlds[2], 10)
	_add_frontier(host.territory_map, defender)
	var clients := await _clients(port)
	if clients.is_empty():
		_close(host, clients, folder)
		return
	var first: Session = clients[0]
	var second: Session = clients[1]
	var wood := Territory.deposit(defender, "2:0", Territory.seat_view(host.territory_map, "1"))
	var farm := Territory.deposit(defender, "1:1", Territory.seat_view(host.territory_map, "1"))
	var food_rate: float = defender.production_rates(true)["vivres"]
	_expect(farm["production"] > 0.0 and wood["production"] > 0.0, "Les deux gisements produisent avant l’assaut")
	await _refresh_at(host, clients, RAID_AT, func() -> bool: return not first.snapshot["wars"].is_empty())
	var wars: Dictionary = first.snapshot["wars"]
	_expect(wars.size() == 1, "Un bot agressif peut déclencher une marche frontalière")
	if wars.is_empty():
		_close(host, clients, folder)
		return
	var id: String = wars.keys()[0]
	var war: Dictionary = wars[id]
	_expect(war.get("target") == "1:1" and war.get("lead") == "2:-2" and war.get("status") == "marching",
		"Le bot marche depuis son territoire vers la parcelle frontalière")
	var arrival: int = war["marches"][0]["arrival_at"]
	await _refresh_at(host, clients, arrival, func() -> bool: return _war(first, id).get("status") == "besieging")
	var data := Territory.seat_view(host.territory_map, "1")
	_expect(Territory.deposit(defender, "1:1", data)["production"] == 0.0
		and is_equal_approx(defender.production_rates(true)["vivres"], food_rate - farm["production"]),
		"Le gisement attaqué cesse sa production au début du siège")
	_expect(is_equal_approx(Territory.deposit(defender, "2:0", data)["production"], wood["production"]),
		"La production voisine continue durant les premières 24 h")
	var conditions := func() -> bool: return not _war(first, id).get("zone", {}).is_empty()
	await _refresh_at(host, clients, arrival + 24 * HOUR, func() -> bool: return _war(first, id).get("status") == "besieging")
	_expect(not conditions.call(), "La pénalité commence après 24 h révolues")
	# Libère de la place pour mesurer la production sous le malus, sous le plafond de stockage.
	defender.resources["bois"] = 0.0
	await _refresh_at(host, clients, arrival + 24 * HOUR + 1, conditions)
	data = Territory.seat_view(host.territory_map, "1")
	_expect(is_equal_approx(Territory.deposit(defender, "2:0", data)["production"], 0.75 * wood["production"]),
		"La guerre de zone réduit de 25 % la production voisine")
	var wood_stock: float = first.snapshot["resources"]["bois"]
	var wood_rate: float = defender.production_rates(true)["bois"]

	host.territory_map["tiles"]["1:2"] = _plot("0:0")
	var reinforcement := await _order(second, ["renfort", id, {"garde": 2}], true)
	_expect(second.snapshot["strategy"]["units"]["garde"] == 8,
		"Les renforts sont réservés au départ et l’alliée reçoit le siège")
	var reinforcements: Array = _war(second, id).get("reinforcements", [])
	_expect(not reinforcements.is_empty() and "1:2" in reinforcements[0]["path"],
		"Les renforts trouvent un trajet par le territoire allié")
	await _order(second, ["evacuer", id], false)
	var people: int = first.snapshot["population"]
	var evacuated := await _order(first, ["evacuer", id], true)
	_expect(evacuated.get("evacuation", {}) == {"tile": "1:1", "buildings_lost": ["ferme"], "residents_saved": {"0:0": 5}}
		and first.snapshot["population"] == people + 3 and not first.snapshot["worker_assignments"].has("1:1")
		and first.territory_map["tiles"]["1:1"]["building"].is_empty(),
		"L’évacuation rend les travailleurs et les résidents à la cité et détruit le bâtiment")
	await _order(first, ["evacuer", id], false)
	var reinforcement_at := int(reinforcement.get("arrival_at", host.clock + HOUR))
	await _refresh_at(host, clients, reinforcement_at, func() -> bool: return not _war(first, id).get("battle", {}).is_empty())
	var battle: Dictionary = _war(first, id).get("battle", {})
	var sources: Dictionary = battle.get("forces", {}).get("defender", {}).get("sources", {})
	_expect(sources.get("1", {}).get("initial") == {"garde": 28}
		and sources.get("2", {}).get("reinforcements") == {"garde": 2},
		"Le bilan du défenseur garde les renforts alliés à part")
	var expected_gain := wood_rate * (reinforcement_at - (arrival + 24 * HOUR + 1)) / HOUR
	_expect(is_equal_approx(first.snapshot["resources"]["bois"] - wood_stock, expected_gain),
		"La pénalité de zone est intégrée dans le stock réel")
	await _refresh_at(host, clients, arrival + 80 * HOUR, func() -> bool:
		return _war(first, id).get("status") == "finished")
	sources = _war(first, id).get("battle", {}).get("forces", {}).get("defender", {}).get("sources", {})
	var allied_survivors: int = sources.get("2", {}).get("survivors", {}).get("garde", 0)
	_expect(second.snapshot["strategy"]["units"]["garde"] == 8 + allied_survivors
		and first.territory_map.get("war_effects", {}).is_empty(),
		"Le retour crédite les survivants alliés et la fin du siège lève le malus")
	_close(host, clients, folder)


func _add_frontier(atlas: Dictionary, world: World) -> void:
	atlas["kingdoms"]["2:-2"]["aggressiveness"] = 1.0
	atlas["bot_tiles"]["2:1"] = "2:-2"
	atlas["tiles"]["1:1"] = _plot("0:0", "ferme").merged({"population": 3})
	atlas["tiles"]["2:0"] = _plot("0:0", "scierie")
	world.resources["vivres"] = 2_000.0
	_expect(world.assign_workers("1:1", 2) and world.assign_workers("2:0", 1),
		"Les parcelles frontalières disposent de travailleurs")


func _plot(city: String, kind := "") -> Dictionary:
	return {"city": city, "building": kind, "level": 0 if kind.is_empty() else 1}


func _host(port: int, folder: String, at: int) -> TestHost:
	var host := TestHost.new()
	host.clock = at
	root.add_child(host)
	var error := host.serve("127.0.0.1", port, folder, PackedStringArray(CODES))
	if error == OK:
		return host
	_expect(false, "Le serveur de test écoute à %s · %s" % [at, error_string(error)])
	host.free()
	return null


func _clients(port: int) -> Array:
	var clients: Array[Session] = [Session.new(), Session.new()]
	for index in clients.size():
		root.add_child(clients[index])
		clients[index].join("127.0.0.1", port, index + 1, CODES[index])
	if await _wait(func() -> bool: return clients[0].state == "connected" and clients[1].state == "connected"):
		return clients
	_expect(false, "Les deux clients ENet sont connectés")
	for client in clients:
		client.free()
	return []


func _close(host: TestHost, clients: Array, folder := "") -> void:
	for client: Session in clients:
		if is_instance_valid(client):
			client.free()
	if is_instance_valid(host):
		host.free()
	if not folder.is_empty():
		DirAccess.remove_absolute(folder.path_join(Session.SAVE_FILE))
		DirAccess.remove_absolute(folder)


func _refresh_at(host: TestHost, clients: Array, at: int, condition: Callable) -> void:
	host.clock = at
	for client: Session in clients:
		client.refresh()
	var refreshed := func() -> bool:
		return clients.all(func(client: Session) -> bool: return int(client.snapshot.get("now", 0)) == at) \
			and condition.call()
	_expect(await _wait(refreshed), "Les deux clients reçoivent l’état attendu à l’échéance %s" % at)


func _order(client: Session, args: Array, ok: bool) -> Dictionary:
	var result := {}
	var receipt := func(update: Dictionary) -> void: result.merge(update["order"], true)
	client.updated.connect(receipt)
	if client.send_order("guerre", args):
		await _wait(func() -> bool: return not result.is_empty())
	client.updated.disconnect(receipt)
	_expect(result.has("ok") and result["ok"] == ok, "Ordre %s · %s" % [args[0], result.get("message", "sans réponse")])
	return result


func _war(client: Session, id: String) -> Dictionary:
	return client.snapshot.get("wars", {}).get(id, {})


func _same_json(left: Variant, right: Variant) -> bool:
	return JSON.parse_string(JSON.stringify(left)) == JSON.parse_string(JSON.stringify(right))


func _wait(condition: Callable) -> bool:
	for frame in 240:
		if condition.call():
			return true
		await create_timer(0.01).timeout
	return false


func _prepare_army(world: World, count: int) -> void:
	Strategy.ensure(world)
	world.strategy_data["units"]["garde"] = count
	world.strategy_data["heroes"]["runes"] = true
	Strategy.select_hero(world, "runes")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)
