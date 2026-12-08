extends "res://tests/support/muted_scene_tree.gd"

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
const Progress = preload("res://scripts/hero_progress.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const Commerce = preload("res://scripts/commerce.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const Notifications = preload("res://scripts/notifications.gd")
const DiplomacyCases = preload("res://tests/support/diplomacy_cases.gd")
const HOUR := 3600
const START := 1_800_000_000
const RAID_AT := START + 184 * Bots.DAY
const CODES := ["forme-une", "forme-deux"]
const HOST_ATTEMPTS := 12

var failures := 0
# Port réellement ouvert par le dernier _host() : les clients s’y connectent.
var _port := 0


class TestHost extends Session:
	var clock := START

	func _timestamp() -> int:
		return clock


func _initialize() -> void:
	# Ces scénarios sont écrits sur la géographie historique ; la vallée v2 a ses propres tests.
	Map.new_games = Map.HISTORIC
	call_deferred("_run")


func _run() -> void:
	# État de guerre entre nations (diplomacy.gd) : camps, préavis, paix séparée, capitulation et tribut.
	failures += DiplomacyCases.new().run()
	_test_solo()
	_test_lair_credit_on_reconquest()
	_test_lair_credit_after_target_change()
	_test_bourg_wounded()
	_test_preventive_reinforcement(false)
	_test_preventive_reinforcement(true)
	_test_invalid_march_rows()
	_test_war_cuts_trade()
	_test_blockade_orders()
	_test_blockade_battle()
	_test_blockade_caravan(false)
	_test_blockade_caravan(true)
	_test_blockade_allied_passage()
	_test_blockade_bots()
	_test_attrition()
	_test_attrition_allied_march()
	_test_attrition_disbands_march()
	_test_attrition_escort()
	_test_attrition_reload()
	_test_human_campaign()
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
	_prepare_army(world, 200)
	Daily.open_day(world.academy_goals, 200, 1, ["victory"])
	for index in World.EXPEDITION_CREDIT_LIMIT:
		world.reserve_expedition_reward()
	world.resources["cristaux"] = world.storage_capacity("cristaux")
	var result := Actions.perform(world, "guerre", ["envoyer", "2:0", {"garde": 120}])
	_expect(result.get("ok", false), "Une armée peut partir vers le repaire de la vraie carte")
	if not result.get("ok", false):
		return
	var id: String = result["war_id"]
	_expect(Strategy.army(world)["garde"] == 80, "Les troupes sont réservées au départ")
	_expect("Les repaires se sont vidés." in result["message"],
		"Une sortie sur la carte utilise les mêmes crédits de butin que les expéditions")
	var folder := "user://war-solo-%s" % Time.get_ticks_usec()
	var store := Store.new(folder)
	_expect(store.save(world), "La marche solo est sauvegardée sur disque")
	var stepped: World = Store.new(folder).load_world(START)
	_expect(Territory.state(stepped)["wars"].has(id), "Le chargement solo restaure la marche")
	var saved_map := Territory.map_state(stepped).duplicate(true)
	_expect(WarMap.desert(saved_map, "1", 12) == 12 and WarMap.soldiers_of(saved_map, "1") == 108
		and WarMap.seat_view(saved_map, "1")[id]["marches"][0]["strength"] == 108,
		"Une désertion en marche réduit aussi l’effectif affiché après relecture de la sauvegarde")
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
	var victory_xp := Progress.battle_xp("victory", Strategy.engaged(finished["battle"], "defender"))
	_expect(victory_xp > 0 and Strategy.hero_xp(world, "runes") == victory_xp
		and Strategy.hero_xp(stepped, "runes") == victory_xp,
		"Héros · la campagne victorieuse sur la carte rapporte l’XP d’une victoire, même après rattrapage")
	_expect(not Strategy.hero_status(world, "bastien")["trained"] and not HeroEvents.has_joined(world, "bastien"),
		"Bastien · une victoire contre un repaire ne le fait pas venir")
	_expect(world.academy_goals["won"] and Goals.daily_rows(world)[0]["ready"]
		and stepped.academy_goals["won"] and Goals.daily_rows(stepped)[0]["ready"],
		"La victoire solo sur l’Atlas crédite le Conseil au règlement, y compris après rechargement")
	_test_legacy_solo_victory(world, id)
	_expect(finished == Territory.state(stepped)["wars"][id]
		and Strategy.army(world) == Strategy.army(stepped) and world.population == stepped.population,
		"Deux jours de rattrapage donnent le même bilan, les mêmes troupes et la même population")
	for resource in world.resources:
		_expect(is_equal_approx(world.resources[resource], stepped.resources[resource]),
			"Le rattrapage conserve le stock de " + resource)
	DirAccess.remove_absolute(folder.path_join("a.json"))
	DirAccess.remove_absolute(folder)


func _test_legacy_solo_victory(world: World, id: String) -> void:
	for source in ["campagne", "chronique"]:
		var legacy := world.snapshot()
		legacy.erase("academy_goals")
		if source == "campagne":
			legacy["chronicle"] = legacy["chronicle"].filter(func(entry: Dictionary) -> bool:
				return entry.get("war_id") != id)
		else:
			legacy["strategy"][Territory.KEY]["wars"].erase(id)
		var restored := World.new(START)
		_expect(restored.restore(JSON.parse_string(JSON.stringify(legacy))), "L’ancien Conseil se recharge")
		Goals.sync(restored, 201, Territory.map_state(restored), "1")
		_expect(restored.academy_goals["won"], "Le Conseil restauré reconnaît la victoire via la " + source)


func _test_lair_credit_on_reconquest() -> void:
	var city := World.new(START)
	_prepare_army(city, 800)
	var atlas := Territory.map_state(city)
	atlas["tiles"]["2:0"] = _plot("0:0", "scierie")
	_expect(WarMap._transfer(atlas, {"1": city}, {"tile": "2:0", "from_owner": "1", "to_owner": "2:-2"}),
		"Le bot prend une exploitation sur une ancienne case de repaire")
	_at_war(atlas, "1", "2:-2", city.now)
	var order := Actions.perform(city, "guerre", ["envoyer", "2:0", {"garde": 800}])
	_expect(order["ok"], "La reconquête de l’ancienne case de repaire peut partir")
	if not order["ok"]:
		return
	_expect(city.strategy_data.get("expedition_credits", {}).get("count", World.EXPEDITION_CREDIT_LIMIT)
		== World.EXPEDITION_CREDIT_LIMIT, "Une reconquête de case bot ne réserve pas de butin de repaire")
	# Une marche enregistrée avant le correctif peut déjà avoir réservé un crédit à tort.
	var arrival: int = order["arrival_at"]
	Actions.advance(city, arrival - 1)
	city.strategy_data.erase("expedition_credits")
	for index in World.EXPEDITION_CREDIT_LIMIT:
		city.reserve_expedition_reward()
	atlas["wars"][order["war_id"]]["reward_reservations"] = {"1": true}
	var restored := World.new(START)
	_expect(restored.restore(JSON.parse_string(JSON.stringify(city.snapshot()))), "La réservation historique se recharge")
	Actions.advance(restored, arrival + 2 * HOUR)
	var battle: Dictionary = Territory.state(restored)["wars"][order["war_id"]]
	_expect(battle["result"].get("outcome") == "victory", "La reconquête bot est gagnée")
	_expect(restored.strategy_data["expedition_credits"]["count"] == 1,
		"Un crédit réservé à tort est rendu au règlement d’une victoire sans butin")


func _test_lair_credit_after_target_change() -> void:
	var world := World.new(START)
	_prepare_army(world, 400)
	var atlas := Territory.map_state(world)
	var order := Actions.perform(world, "guerre", ["envoyer", "2:0", {"garde": 250}])
	_expect(order["ok"] and world.strategy_data["expedition_credits"]["count"] == World.EXPEDITION_CREDIT_LIMIT - 1,
		"Le départ vers un vrai repaire réserve un crédit")
	if not order["ok"]:
		return
	for index in World.EXPEDITION_CREDIT_LIMIT - 1:
		world.reserve_expedition_reward()
	atlas["bot_tiles"]["2:0"] = "2:-2"
	var arrival: int = order["arrival_at"]
	Actions.advance(world, arrival)
	var recharged := floori(float(arrival - START) / World.EXPEDITION_RECHARGE)
	_expect(Territory.state(world)["wars"][order["war_id"]]["result"].get("outcome") == "recalled"
		and world.strategy_data["expedition_credits"]["count"] == recharged + 1,
		"La prise de la cible par un bot pendant la marche rend le crédit")


func _test_bourg_wounded() -> void:
	var city := World.new(START)
	Strategy.ensure(city)
	var atlas := Territory.map_state(city)
	var site := "1:1"
	atlas["tiles"][site] = _plot(site, "prevot")
	atlas["cities"][site] = Territory._settlement("Bourg du Gué", 24_000, 180_000.0, "1")
	var capital_population := city.population
	WarMap._return_defenders(atlas, city, "1", site, {"survivors": {}, "wounded": {"garde": 2}})
	_expect(atlas["cities"][site]["population"] == 24_000 and city.population == capital_population,
		"Deux blessés restent hors des 24 logements du bourg plein")
	var restored := World.new(START)
	_expect(restored.restore(JSON.parse_string(JSON.stringify(city.snapshot()))),
		"Le bourg plein se recharge après le règlement de la bataille")
	var resumed := Territory.map_state(restored)
	_expect(Territory.valid_map(resumed, ["1"]), "La carte restaure la convalescence du bourg")
	Actions.advance(restored, START + HOUR)
	_expect(resumed["cities"][site]["population"] == 24_000, "L’attente se poursuit tant que le bourg est plein")
	resumed["cities"][site]["population"] = 23_999
	Actions.advance(restored, START + 2 * HOUR)
	_expect(resumed["cities"][site]["population"] == 24_000, "Un blessé occupe la place libérée dans son bourg")
	resumed["tiles"][site]["level"] = 2
	Actions.advance(restored, START + 3 * HOUR)
	_expect(resumed["cities"][site]["population"] == 24_001, "Le second blessé rejoint son bourg agrandi")
	Actions.advance(restored, START + 4 * HOUR)
	_expect(resumed["cities"][site]["population"] == 24_001, "La reprise ne réintègre aucun blessé deux fois")


func _test_preventive_reinforcement(late: bool) -> void:
	var at := RAID_AT
	var atlas := Territory.new_map(at, true)
	var defender := World.new(at)
	var ally := World.new(at)
	_prepare_army(defender, 0)
	_prepare_army(ally, 100)
	var worlds := {"1": defender, "2": ally}
	var target := "1:1" if late else "2:1"
	_make_raider(atlas, worlds)
	# Guerre effective entre le bot et Pandagart ; Lunargent rejoint le camp de Pandagart.
	_at_war(atlas, "2:-2", "1", at)
	_at_war(atlas, "2", "2:-2", at)
	atlas["bot_tiles"]["2:1" if late else "2:0"] = "2:-2"
	atlas["tiles"][target] = _plot("0:0", "ferme")
	WarMap.prepare_bot_raid(atlas, worlds, "2:-2", "1", at, {"1": [], "2": []})
	var wars := WarMap.seat_view(atlas, "2")
	_expect(wars.size() == 1, "Une armée bot marche vers le site sans garnison")
	if wars.is_empty():
		return
	var id: String = wars.keys()[0]
	var impact: int = wars[id]["marches"][0]["arrival_at"]
	if late:
		Actions.advance_map(worlds, impact - 1, atlas)
	var order := WarMap.perform(atlas, worlds, "2", ["renfort", id, {"garde": 20}])
	_expect(order.get("ok", false), "L’alliée peut lancer des renforts pendant la marche ennemie")
	if not order["ok"]:
		return
	var arrival: int = order["arrival_at"]
	_expect((arrival > impact) == late and Strategy.army(ally)["garde"] == 80,
		"Le départ réserve les renforts et donne une échéance comparable à celle de l’assaut")
	_expect(("Vos renforts arriveront après l\u0027assaut." in order["message"]) == late,
		"Le message d’envoi prévient si les renforts arriveront après l’assaut (%s · %s)" % [late, order["message"]])
	atlas = JSON.parse_string(JSON.stringify(atlas))
	_expect(Territory.valid_map(atlas, ["1", "2"]), "La marche préventive est sauvegardable")
	Actions.advance_map(worlds, impact, atlas)
	var war: Dictionary = WarMap.seat_view(atlas, "2")[id]
	var forces: Dictionary = war["battle"].get("forces", {}).get("defender", {})
	var sources: Dictionary = forces.get("sources", {})
	if late:
		_expect(war["result"].get("outcome") == "victory" and not sources.has("2")
			and Strategy.army(ally)["garde"] == 100, "L’assaut sans garnison rappelle les renforts en retard")
	else:
		_expect(war["status"] == "besieging" and forces.get("owner") == "1"
			and sources.get("2", {}).get("reinforcements") == {"garde": 20},
			"Les renforts arrivés à temps ouvrent une bataille et restent attribués à l’alliée")


func _test_invalid_march_rows() -> void:
	var world := World.new(START)
	_prepare_army(world, 10)
	var result := Actions.perform(world, "guerre", ["envoyer", "2:0", {"garde": 10, "eclaireur": 0}])
	_expect(not result["ok"] and not str(result.get("message", "")).is_empty(),
		"Une ligne à zéro bloque l’ordre de marche et explique le refus")
	_expect(Territory.state(world)["wars"].is_empty() and Strategy.army(world)["garde"] == 10,
		"Une marche refusée laisse le garde en réserve")


## Guerre (2026-12-07) : personne ne perd sa cité ; la guerre suspend la route vers Clairval à la fin du
## préavis, l’attaque est refusée avant et permise après ; la paix séparée rétablit la route.
func _test_attrition() -> void:
	var city := World.new(START)
	var atlas := Territory.map_state(city)
	var capital: String = atlas["seats"]["1"]["capital"]
	var cells := ["1:0", "3:4", "3:0"]
	for cell: String in cells:
		atlas["tiles"].erase(cell)
		atlas["bot_tiles"].erase(cell)
	var near := _attrition_post(atlas, cells[0], "1", capital, 1000)
	var far := _attrition_post(atlas, cells[1], "1", capital, 1000)
	var bot := _attrition_post(atlas, cells[2], "-3:0", "-3:0", 1000)
	var post := WarMap.Blockades.add(atlas, capital, {"owner": "1", "home_city": capital,
		"units": {"garde": 1000}, "context": {}}, "post", START)
	_prepare_army(city, 0)
	city.resources["ecus"] = 100_000.0
	var bot_people := Bots.pace_population(atlas) - 10
	atlas["kingdoms"]["-3:0"]["population"] = bot_people
	var notices := Notifications.deadlines(city, START, START)
	_expect(notices.any(func(event: Dictionary) -> bool:
		return event["titre"] == WarMap.Attrition.NOTICE and event["date"] == START + 6 * HOUR),
		"L’iPhone reçoit l’échéance locale de la première usure")
	var report := Actions.advance(city, START + 6 * HOUR)
	_expect(near["army"]["units"]["garde"] == 1000 and far["army"]["units"]["garde"] == 1000,
		"Les six premières heures sont gratuites")
	city.population = city.housing_capacity() - 10
	var residents := city.population
	Actions.advance(city, START + 7 * HOUR)
	_expect(near["army"]["units"]["garde"] < 1000 and far["army"]["units"]["garde"] < near["army"]["units"]["garde"],
		"Après la grâce, les troupes neutres s’usent davantage loin du territoire ami")
	_expect(post["army"]["units"]["garde"] == 1000, "La garnison du poste en territoire ami ne s’use pas")
	_expect(city.population == residents + 10 and Strategy.army(city)["garde"] == 0,
		"Les soldats redeviennent habitants et les autres partent quand les logements sont pleins")
	var returned := int(atlas["kingdoms"]["-3:0"]["population"])
	_expect(bot["army"]["units"]["garde"] < 1000 and returned > bot_people and returned <= Bots.pace_population(atlas),
		"Les soldats des cités du jeu s’usent et retrouvent une place chez eux tant qu’il y en a")
	_expect(report["finished"].filter(func(event: Dictionary) -> bool: return event["title"] == "Votre armée commence à s’user").size() == 2,
		"L’avis d’usure est émis une fois par armée")


func _attrition_post(atlas: Dictionary, cell: String, owner: String, home: String, count: int) -> Dictionary:
	var row := WarMap.Blockades.add(atlas, cell, {"owner": owner, "home_city": home,
		"units": {"garde": count}, "context": {}}, "troops", START)
	row["enabled"] = true
	return row


func _test_attrition_allied_march() -> void:
	var city := World.new(START)
	var atlas := Territory.map_state(city)
	_prepare_army(city, 1000)
	city.resources["ecus"] = 100_000.0
	_at_war(atlas, "1", "2:-2", START)
	_at_war(atlas, "-3:0", "2:-2", START)
	atlas["bot_tiles"]["1:1"] = "-3:0"
	_expect(Diplomacy.friendly_territory(atlas, "1", "1:1", START),
		"Une case tenue par une cité du même camp est une terre amie")
	var army := {"owner": "1", "home_city": "0:0", "units": {"garde": 1000}, "hero": "runes",
		"allies": ["-3:0"], "context": Strategy.combat_context(city, "runes")}
	var path := ["0:0", "1:0", "1:1", "2:1", "3:0"]
	var hours := {"1:1": 5, "3:0": 10}
	var trip := WarMap.March.begin(path, army, func(cell: String) -> int: return hours.get(cell, 1) * HOUR, START * 1000)
	var tiles := WarMap._battlefield(atlas)
	tiles["3:0"] = {"terrain": "foret"}
	var campaign := WarMap._begin_campaign(tiles, [trip], START)
	var id := WarMap._allocate_id(atlas)
	atlas["wars"][id] = {"target": "3:0", "enemy": "", "lead": "1", "invited": "",
		"state": campaign, "finished_at": 0}
	Strategy.reserve_for_war(city, army["units"], "runes", id)
	Actions.advance(city, START + 13 * HOUR + 3599)
	_expect(WarMap.soldiers_of(atlas, "1") == 1000, "Traverser les terres du même camp remet les six heures à zéro")
	Actions.advance(city, START + 14 * HOUR)
	_expect(WarMap.soldiers_of(atlas, "1") < 1000 and Strategy.hero_in_war(city, "runes"),
		"L’armée en marche s’use après sa nouvelle grâce, son héros reste avec elle")


func _test_attrition_escort() -> void:
	var city := World.new(START)
	var atlas := Territory.map_state(city)
	_prepare_army(city, 1000)
	city.lots["porte"] = "marche"
	city.lot_levels["porte"] = 2
	var opened := Actions.perform(city, "commerce", ["ouvrir", "-3:0", {"garde": 1000}])
	_expect(opened["ok"], "Une escorte part avec la caravane")
	if not opened["ok"]:
		return
	var route: Dictionary = Commerce.ensure(atlas)["routes"][opened["route_id"]]
	# Allonge le premier voyage sur le chemin valide pour isoler les frontières et le prélèvement.
	route["trip_due_at"] = START + 40 * HOUR
	var outside := START
	while Commerce.caravan_position(atlas, route, outside)["cell"] == "0:0":
		outside += 1
	Actions.advance(city, outside + 6 * HOUR)
	_expect(Commerce.escort_size(route["escort"]) == 1000, "La grâce de l’escorte commence au passage de la frontière")
	Actions.advance(city, outside + 7 * HOUR)
	_expect(Commerce.escort_size(route["escort"]) < 1000 and city.soldiers() == Commerce.escort_size(route["escort"]),
		"Les soldats de l’escorte s’usent et cessent d’être comptés pour la solde et les repas")


func _test_attrition_disbands_march() -> void:
	var city := World.new(START)
	var atlas := Territory.map_state(city)
	_prepare_army(city, 1)
	var hero_xp := Strategy.hero_xp(city, "runes")
	var army := {"owner": "1", "home_city": "0:0", "units": {"garde": 1}, "hero": "runes",
		"context": Strategy.combat_context(city, "runes")}
	var trip := WarMap.March.begin(["3:4", "2:4"], army, func(_cell: String) -> int: return 100 * HOUR, START * 1000)
	var campaign := WarMap._begin_campaign({"2:4": {"terrain": "lande"}}, [trip], START)
	var id := WarMap._allocate_id(atlas)
	atlas["wars"][id] = {"target": "2:4", "enemy": "", "lead": "1", "invited": "",
		"state": campaign, "finished_at": 0}
	Strategy.reserve_for_war(city, army["units"], "runes", id)
	Actions.advance(city, START + 80 * HOUR)
	_expect(WarMap.soldiers_of(atlas, "1") == 0 and campaign["status"] == "finished"
		and Strategy.army(city)["garde"] == 0 and WarMap.valid_save(atlas),
		"Les fractions s’additionnent : le dernier soldat rentre, l’armée en marche se dissout et son état reste sauvegardable")
	_expect(not Strategy.hero_in_war(city, "runes") and Strategy.hero_status(city, "runes")["trained"]
		and Strategy.hero_xp(city, "runes") == hero_xp, "Le héros rentre sans perdre son expérience")


func _test_attrition_reload() -> void:
	var city := World.new(START)
	var atlas := Territory.map_state(city)
	var capital: String = atlas["seats"]["1"]["capital"]
	var cell: String = WarMap.March.neighbors(capital).filter(func(id: String) -> bool:
		return WarMap.Blockades.neutral(atlas, id))[0]
	atlas["tiles"].erase(cell)
	atlas["bot_tiles"].erase(cell)
	_attrition_post(atlas, cell, "1", capital, 1000)
	_prepare_army(city, 0)
	city.resources["ecus"] = 100_000.0
	var folder := "user://test-attrition-%d" % Time.get_ticks_usec()
	_expect(Store.new(folder).save(city), "Le détachement ancien est sauvegardé")
	var store := Store.new(folder)
	var restored: World = store.load_world(START + 24 * HOUR)
	Actions.advance(restored, START + 24 * HOUR)
	var map := Territory.map_state(restored)
	_expect(WarMap.soldiers_of(map, "1") == 1000, "Une sauvegarde ancienne ne subit aucune usure rétroactive")
	Actions.advance(restored, START + 31 * HOUR)
	var count := WarMap.soldiers_of(map, "1")
	_expect(count < 1000, "La grâce de la sauvegarde ancienne démarre au chargement")
	_expect(store.save(restored), "Le compteur d’usure est sauvegardé")
	var resumed: World = Store.new(folder).load_world(START + 31 * HOUR)
	var report := Actions.advance(resumed, START + 32 * HOUR)
	_expect(WarMap.soldiers_of(Territory.map_state(resumed), "1") < count
		and not report["finished"].any(func(event: Dictionary) -> bool: return event["title"] == WarMap.Attrition.NOTICE),
		"Un rechargement conserve l’heure du prochain départ et ne répète pas l’avis")
	DirAccess.remove_absolute(folder.path_join("a.json"))
	DirAccess.remove_absolute(folder.path_join("b.json"))
	DirAccess.remove_absolute(folder)


func _test_blockade_orders() -> void:
	var world := World.new(START)
	var worlds := {"1": world}
	var atlas := Territory.map_state(world)
	_prepare_army(world, 500)
	for resource in ["ecus", "bois", "pierre"]:
		world.resources[resource] = 100_000.0
	var capital: String = atlas["seats"]["1"]["capital"]
	var neutral: String = WarMap.March.neighbors(capital).filter(func(id: String) -> bool:
		return WarMap._owner(atlas, id).is_empty() and Map.terrain(Map.coordinates(id)) != "eau")[0]
	_expect(not WarMap.perform(atlas, worlds, "1", ["poste_blocus", capital, {"garde": 100}])["ok"],
		"Un poste de blocus est refusé en paix")
	_expect(WarMap.perform(atlas, worlds, "1", ["declarer", "-3:0"])["ok"], "Guerre pour le scénario de blocus")
	Actions.advance(world, START + Diplomacy.NOTICE_SECONDS)
	_expect(not WarMap.perform(atlas, worlds, "1", ["poste_blocus", neutral, {"garde": 100}])["ok"],
		"Un poste de blocus est refusé hors influence")
	_expect(WarMap.perform(atlas, worlds, "1", ["poste_blocus", capital, {"garde": 100}])["ok"],
		"Un chantier de blocus peut démarrer sur une case tenue pendant la guerre")
	_expect(WarMap.perform(atlas, worlds, "1", ["stationner", neutral, {"garde": 100}])["ok"],
		"Une armée peut rejoindre une case neutre")
	_expect(not WarMap.perform(atlas, worlds, "1", ["bloquer", neutral])["ok"],
		"Une armée en marche ne bloque pas la case")
	Actions.advance(world, world.now + 4 * HOUR)
	_expect(WarMap.perform(atlas, worlds, "1", ["bloquer", neutral])["ok"], "Une armée stationnée peut bloquer la case")
	_expect(WarMap.soldiers_of(atlas, "1") == 200, "La garnison et les troupes stationnées restent à la solde")
	var post: Dictionary = WarMap.Blockades.rows(atlas).get(capital, {})
	if post.is_empty():
		return
	var blocks := WarMap.Blockades.blocked_cells(atlas, "-3:0", world.now)
	_expect(blocks.has(capital) and blocks.has(neutral), "Les deux sortes de blocus arrêtent le camp adverse")
	_expect(WarMap.Blockades.blocked_cells(atlas, "2:-2", world.now).is_empty() \
		and WarMap.Blockades.blocked_cells(atlas, "1", world.now).is_empty(), "Les neutres et la cité qui bloque passent")
	var due := int(post["upkeep_at"])
	world.resources["ecus"] = 1000.0
	WarMap.advance(atlas, worlds, due - 1, due, {})
	_expect(not post["paid"] and float(world.resources["ecus"]) == 1000.0,
		"Mille écus ne suffisent plus à maintenir le poste et restent en caisse")
	world.resources["ecus"] = 2 * WarMap.Blockades.DAILY_ECUS
	due = int(post["upkeep_at"])
	WarMap.advance(atlas, worlds, due - 1, due, {})
	WarMap.advance(atlas, worlds, due, due, {})
	_expect(post["paid"] and float(world.resources["ecus"]) == WarMap.Blockades.DAILY_ECUS,
		"L’entretien du poste est débité une fois, même en rejouant son échéance")
	world.resources["ecus"] = 0.0
	due = int(post["upkeep_at"])
	WarMap.advance(atlas, worlds, due - 1, due, {})
	_expect(not post["paid"] and float(world.resources["ecus"]) == 0.0 \
		and not WarMap.Blockades.blocked_cells(atlas, "-3:0", due).has(capital),
		"À zéro écu le poste cesse de bloquer sans dette")
	var reserve := int(Strategy.army(world)["garde"])
	_expect(WarMap.perform(atlas, worlds, "1", ["lever_blocus", capital])["ok"] \
		and not WarMap.Blockades.rows(atlas).has(capital) and int(Strategy.army(world)["garde"]) == reserve + 100,
		"Démonter rend les soldats à la réserve")


func _test_blockade_battle() -> void:
	var guard := World.new(START)
	var attacker := World.new(START)
	var worlds := {"1": guard, "2": attacker}
	var atlas := Territory.new_map(START, true)
	_prepare_army(guard, 20)
	_prepare_army(attacker, 3000)
	guard.resources["ecus"] = 1000.0
	attacker.resources["ecus"] = 10_000.0
	var neutral := "1:0"
	_expect(WarMap.perform(atlas, worlds, "1", ["declarer", "2"])["ok"], "Préavis de la bataille de blocus")
	Actions.advance_map(worlds, START + 12 * HOUR, atlas)
	var stationed := WarMap.perform(atlas, worlds, "1", ["stationner", neutral, {"garde": 20}])
	_expect(stationed["ok"], "Une armée de vingt gardes part stationner")
	if not stationed["ok"]:
		return
	Actions.advance_map(worlds, int(stationed["arrival_at"]), atlas)
	_expect(WarMap.perform(atlas, worlds, "1", ["bloquer", neutral])["ok"], "Le détachement ferme la case")
	_expect(WarMap.Blockades.hostile(atlas, neutral, "-3:0", attacker.now).is_empty(),
		"Les voyageurs d’une cité neutre franchissent le détachement")
	var attack := WarMap.perform(atlas, worlds, "2", ["envoyer", neutral, {"garde": 3000}])
	_expect(attack["ok"], "Une armée peut attaquer un blocus sur une case neutre")
	if not attack["ok"]:
		return
	Actions.advance_map(worlds, int(attack["arrival_at"]), atlas)
	var stopped: Dictionary = WarMap.seat_view(atlas, "2")[attack["war_id"]]
	_expect(stopped.get("interrupted", false) and stopped["marches"][0]["position"] != neutral,
		"L’armée reste au bord de la case tant que le combat est en cours")
	_expect(WarMap.seat_view(atlas, "1").values().any(func(row: Dictionary) -> bool:
		return row["target"] == neutral and row["status"] == "besieging"),
		"L’armée ennemie rencontre une bataille automatique au rythme normal")
	atlas = JSON.parse_string(JSON.stringify(atlas))
	_expect(Territory.valid_map(atlas, ["1", "2"]),
		"Une bataille de blocus en cours peut être sauvegardée")
	Actions.advance_map(worlds, attacker.now + 12 * HOUR, atlas)
	_expect(not atlas.get("blockades", {}).has(neutral) and not atlas["tiles"].has(neutral),
		"La victoire chasse le détachement sans prendre la case")


func _test_blockade_bots() -> void:
	var world := World.new(START)
	var worlds := {"1": world}
	var atlas := Territory.map_state(world)
	var human: String = atlas["kingdoms"].keys().filter(func(capital: String) -> bool:
		return Bots.is_raider(atlas["kingdoms"][capital]))[0]
	_expect(WarMap.perform(atlas, worlds, "1", ["declarer", human])["ok"], "Guerre contre un royaume humain")
	var state := Commerce.ensure(atlas)
	state["treasuries"][human] = 50_000.0
	state["routes"]["fixture"] = {"owner": "1", "market": "-3:0", "path": ["0:0", human, "-3:0"]}
	var at := START + 12 * HOUR
	var site := WarMap.bot_blockade_site(atlas, human, Diplomacy.enemies(atlas, human, at), at)
	if not site.is_empty():
		WarMap.post_bot_blockade(atlas, worlds, human, site["cell"], at)
	var posts := WarMap.Blockades.rows(atlas)
	_expect(posts.size() == 1 and posts.has(human) and float(state["treasuries"][human]) < 50_000.0,
		"Une cité humaine choisit sa case traversée par les caravanes ennemies et paie son poste")


func _test_blockade_allied_passage() -> void:
	var guard := World.new(START)
	var ally := World.new(START)
	var worlds := {"1": guard, "2": ally}
	var atlas := Territory.new_map(START, true)
	_prepare_army(guard, 100)
	guard.resources["ecus"] = 10_000.0
	var enemy := "-3:0"
	_expect(WarMap.perform(atlas, worlds, "1", ["declarer", enemy])["ok"], "Guerre pour le passage des alliés")
	_expect(WarMap.perform(atlas, worlds, "2", ["declarer", enemy])["ok"], "La seconde cité rejoint le même camp")
	Actions.advance_map(worlds, START + 12 * HOUR, atlas)
	var marched := WarMap.perform(atlas, worlds, "1", ["stationner", "1:0", {"garde": 10}])
	_expect(marched["ok"], "La première cité envoie des gardes sur une case neutre")
	if not marched["ok"]:
		return
	Actions.advance_map(worlds, int(marched["arrival_at"]), atlas)
	_expect(WarMap.perform(atlas, worlds, "1", ["bloquer", "1:0"])["ok"], "Les gardes barrent la case")
	_expect(Diplomacy.relation(atlas, "1", "2", ally.now) == Diplomacy.FRIEND \
		and WarMap.Blockades.blocked_cells(atlas, "2", ally.now).is_empty() \
		and WarMap.Blockades.blocked_cells(atlas, enemy, ally.now).has("1:0"),
		"Une case bloquée pour l’ennemi reste franchissable pour une nation du même camp")


func _test_blockade_caravan(escorted: bool) -> void:
	var world := World.new(START)
	var worlds := {"1": world}
	var atlas := Territory.map_state(world)
	_prepare_army(world, 3000)
	world.resources["ecus"] = 100_000.0
	world.lots["porte"] = "marche"
	world.lot_levels["porte"] = 2
	var enemy := "-3:0"
	WarMap.perform(atlas, worlds, "1", ["declarer", enemy])
	Actions.advance(world, START + 12 * HOUR)
	var opened := Commerce.perform(atlas, worlds, "1", ["ouvrir", "2:-2", {"garde": 2000} if escorted else {}])
	_expect(opened["ok"], "Une route vers une cité tierce peut partir")
	if not opened["ok"]:
		return
	var route: Dictionary = Commerce.ensure(atlas)["routes"][opened["route_id"]]
	var cell: String = route["path"][1]
	var crossing := world.now + Commerce.entry_seconds(atlas, "1", cell)
	atlas["bot_tiles"][cell] = enemy
	var post := WarMap.Blockades.add(atlas, cell, {"owner": enemy, "units": {"garde": 10},
		"home_city": enemy}, "post", world.now - 3 * HOUR)
	post["enabled"] = true
	post["paid"] = true
	post["upkeep_at"] = world.now + 24 * HOUR
	Actions.advance(world, crossing)
	if escorted:
		_expect(post.has("fight"), "Une escorte engage la garnison automatiquement")
		Actions.advance(world, world.now + 12 * HOUR)
		_expect(not atlas.get("blockades", {}).has(cell) and int(route["trips"]) > 0,
			"Une escorte victorieuse ouvre le passage et le voyage rapporte ses écus")
	else:
		_expect(int(route["trips"]) == 0 and route.get("gain", -1) == 0,
			"La caravane sans escorte fait demi-tour à la frontière de la case")
		var before := int(route["trip_due_at"])
		Actions.advance(world, before)
		_expect(cell not in route["path"] or route["status"] == "halted",
			"Le voyage suivant contourne le poste ou attend la réouverture d’un chemin")


func _test_war_cuts_trade() -> void:
	var world := World.new(START)
	var atlas := Territory.map_state(world)
	_prepare_army(world, 60)
	world.lots["porte"] = "marche"
	world.lot_levels["porte"] = 2
	var opened := Actions.perform(world, "commerce", ["ouvrir", "-3:0"])
	_expect(opened["ok"], "Clairval accueille une route en temps de paix")
	if not opened["ok"]:
		return
	var route: String = opened["route_id"]
	_expect(Actions.perform(world, "commerce", ["escorte", route, {"garde": 40}])["ok"]
		and Strategy.army(world)["garde"] == 20, "Quatre gardes escortent la route de Clairval")
	_expect(not WarMap._transfer(atlas, {"1": world}, {"tile": "-3:0", "from_owner": "-3:0",
		"to_owner": "1", "to_city": "0:0"}) and atlas["kingdoms"].has("-3:0") and Commerce.markets(atlas).has("-3:0"),
		"Personne ne perd sa cité : la capitale de Clairval ne change jamais de mains")
	var refused := Actions.perform(world, "guerre", ["envoyer", "-3:0", {"garde": 10}])
	_expect(not refused["ok"] and "en paix" in refused["message"], "En paix, Clairval ne peut pas être attaquée")
	var declared := Actions.perform(world, "guerre", ["declarer", "-3:0"])
	_expect(declared["ok"] and Diplomacy.declared(atlas, "1", "-3:0", world.now)
		and Diplomacy.relation(atlas, "1", "-3:0", world.now) == Diplomacy.NEUTRAL,
		"Pandagart déclare la guerre à Clairval : préavis de 12 h, pas encore ennemies")
	_expect(not Actions.perform(world, "guerre", ["declarer", "-3:0"])["ok"], "Une seconde déclaration est refusée")
	var early := Actions.perform(world, "guerre", ["envoyer", "-3:0", {"garde": 10}])
	_expect(not early["ok"] and "attaque possible dans" in early["message"], "Pendant le préavis, l’attaque est refusée")
	Actions.advance(world, START + Diplomacy.NOTICE_SECONDS - 60)
	_expect(not Commerce.ensure(atlas)["routes"][route].get("suspended", false), "La route tourne pendant le préavis")
	var report := Actions.advance(world, START + Diplomacy.NOTICE_SECONDS + 60)
	var held: Dictionary = Commerce.ensure(atlas)["routes"][route]
	_expect(held.get("suspended", false) and held["status"] == "halted"
		and report["finished"].any(func(entry: Dictionary) -> bool:
			return String(entry["title"]).begins_with("Route suspendue") and entry["at"] == START + Diplomacy.NOTICE_SECONDS),
		"La route est suspendue à la fin exacte du préavis, même si l’horloge avance au-delà")
	_expect(WarMap.attack_blocker(atlas, "1", "-3:0", world.now).is_empty()
		and Diplomacy.at_war(atlas, "1", "-3:0", world.now), "Le préavis écoulé, l’attaque est permise")
	_expect(not Commerce.open_blocker(atlas, "1", "-3:0", world).is_empty(), "Aucune nouvelle route vers une nation en guerre")
	var restored := World.new(START)
	_expect(restored.restore(JSON.parse_string(JSON.stringify(world.snapshot()))), "La guerre et la route suspendue se rechargent")
	var reloaded := Territory.map_state(restored)
	_expect(Diplomacy.at_war(reloaded, "1", "-3:0", restored.now) and Territory.valid_map(reloaded, ["1"]),
		"L’état de guerre est sauvegardé dans la partie locale")
	var peace := Actions.perform(world, "guerre", ["paix", "-3:0"])
	_expect(peace["ok"] and Diplomacy.wars_of(atlas, "1").is_empty() and Diplomacy.relation(atlas, "1", "-3:0", world.now) == Diplomacy.NEUTRAL,
		"Clairval, pacifique, accepte la paix : la guerre se termine (un camp est vide)")
	report = Actions.advance(world, world.now + 60)
	held = Commerce.ensure(atlas)["routes"][route]
	_expect(not held.get("suspended", false) and held["status"] == "running"
		and report["finished"].any(func(entry: Dictionary) -> bool: return String(entry["title"]).begins_with("Route rétablie")),
		"À la paix, la route reprend")
	for resource: String in world.resources:
		_expect(float(world.resources[resource]) >= 0.0, "Aucune ressource négative après la guerre (%s)" % resource)


## Bastien (hero_events.gd) : la première victoire d’une campagne contre une case des Royaumes humains
## le fait venir, une fois.
func _test_human_campaign() -> void:
	var world := World.new(START)
	_prepare_army(world, 400)
	var atlas := Territory.map_state(world)
	# Haut-Regain (humains) tient une case à quelques pas de la capitale.
	atlas["bot_tiles"]["2:1"] = "-12:10"
	_at_war(atlas, "1", "-12:10", world.now)
	_expect(atlas["kingdoms"]["-12:10"]["faction"] == "humains", "Bastien · Haut-Regain relève des Royaumes humains")
	var order := Actions.perform(world, "guerre", ["envoyer", "2:1", {"garde": 400}])
	_expect(order.get("ok", false), "Bastien · une armée part vers la case de Haut-Regain")
	if not order.get("ok", false):
		return
	# La Chronique ne garde que les dernières entrées : on compte les annonces au fil des échéances.
	var announced := 0
	for hour in range(1, 31):
		var report := Actions.advance(world, START + hour * HOUR)
		announced += report["finished"].filter(func(event: Dictionary) -> bool:
			return event["title"] == "Bastien Rivet rejoint l’Académie" and event.get("hero") == "bastien").size()
	var war: Dictionary = Territory.state(world)["wars"].get(order["war_id"], {})
	_expect(war.get("result", {}).get("outcome") == "victory" and Strategy.hero_status(world, "bastien")["trained"]
		and announced == 1 and "bastien" in HeroEvents.welcomed(world),
		"Bastien · la victoire sur une case humaine le fait venir, annoncé dans la Chronique")


func _test_defeat_return() -> void:
	var world := World.new(START)
	_prepare_army(world, 30)
	world.population = world.housing_capacity()
	world.resources["vivres"] = 2_000_000.0
	var order := Actions.perform(world, "guerre", ["envoyer", "-3:1", {"garde": 30}])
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
	var defeat_xp := Progress.battle_xp("defeat", Strategy.engaged(war.get("battle", {}), "defender"))
	_expect(defeat_xp > 0 and Strategy.hero_xp(world, "runes") == defeat_xp
		and defeat_xp < Progress.battle_xp("victory", Strategy.engaged(war.get("battle", {}), "defender")),
		"Héros · une campagne perdue rapporte un peu d’XP, moins qu’une victoire")
	_expect(Strategy.hero_status(world, "runes")["trained"] and Strategy.hero_level(world, "runes") >= 1,
		"Héros · la défaite ne blesse ni ne tue le héros et ne lui retire rien")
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
	_prepare_army(quiet, 280)
	var atlas := Territory.map_state(quiet)
	_add_frontier(atlas, quiet)
	_make_raider(atlas, {"1": quiet})
	atlas["kingdoms"]["2:-2"]["aggressiveness"] = Bots.FACTION_AGGRESSIVENESS["humains"]
	quiet.levels["futaie"] = 25
	quiet.population = quiet.housing_capacity()
	_expect(quiet.assign_workers("futaie", 40_000), "L’économie forte dispose des ouvriers de la futaie")
	Actions.advance(quiet, RAID_AT)
	var bot: Dictionary = atlas["kingdoms"]["2:-2"]
	var danger := Bots.threat(bot, quiet.production_rates(true), 0)
	_expect(danger < Bots.RAID_MIN_THREAT and Territory.state(quiet)["wars"].is_empty(),
		"Même au jour favorable, une économie forte décourage le bot (menace %.2f)" % danger)


func _test_joint_and_restart() -> void:
	var folder := "user://war-joint-%s" % Time.get_ticks_usec()
	var port := randi_range(32_000, 43_000)
	var host := _host(port, folder, START)
	if host == null:
		return
	var atlas: Dictionary = host.territory_map
	atlas["bot_tiles"]["2:-1"] = "2:-2"
	atlas["tiles"]["1:0"] = _plot("2:2")
	# Les deux sièges sont en guerre effective contre Cendrecime, dans le même camp.
	_at_war(atlas, "1", "2:-2", START)
	_at_war(atlas, "2", "2:-2", START)
	_prepare_army(host._worlds[1], 400)
	_prepare_army(host._worlds[2], 400)
	for city: World in host._worlds.values():
		Daily.open_day(city.academy_goals, 200, 1, ["victory"])
	var clients := await _clients(_port)
	if clients.is_empty():
		_close(host, clients, folder)
		return
	var first: Session = clients[0]
	var second: Session = clients[1]
	await _order(first, ["envoyer", "2:2", {"garde": 220}], false)
	_expect(first.snapshot["strategy"]["units"]["garde"] == 400, "La capitale alliée est une cible interdite")
	var solo := await _order(first, ["envoyer", "2:0", {"garde": 80}], true)
	await _refresh_at(host, clients, START + 1, func() -> bool: return not _war(first, solo.get("war_id", "")).is_empty())
	_expect(not second.snapshot["wars"].has(solo.get("war_id")), "L’alliée ne reçoit pas les expéditions solo")
	await _refresh_at(host, clients, START + 20 * HOUR, func() -> bool:
		return _war(first, solo.get("war_id", "")).get("status") == "finished")
	var invitation := await _order(first, ["inviter", "2:-1", {"garde": 220}], true)
	var id: String = invitation.get("war_id", "")
	if id.is_empty():
		_close(host, clients, folder)
		return
	var reserved: int = first.snapshot["strategy"]["units"]["garde"]
	_expect(invitation.get("conquest_recipient") == {"seat": "1", "city": "0:0"}
		and WarMap.seat_view(atlas, "2")[id].get("conquest_recipient") == invitation.get("conquest_recipient"),
		"Les deux cités connaissent le bénéficiaire avant l’acceptation")
	_expect(reserved < 200 and second.snapshot["strategy"]["units"]["garde"] == 400,
		"Chaque siège engage uniquement ses propres réserves")
	await _order(first, ["rejoindre", id, {"garde": 10}], false)
	var joined := await _order(second, ["rejoindre", id, {"garde": 160}], true)
	var marches: Array = _war(second, id).get("marches", [])
	_expect(marches.size() == 2, "Il faut un ordre authentifié de chaque siège pour lancer les deux marches")
	var halfway := host.clock + HOUR
	await _refresh_at(host, clients, halfway, func() -> bool:
		return _war(first, id).get("status") == "marching" and _war(second, id).get("status") == "marching")
	for client: Session in [first, second]:
		var viewer := "1" if client == first else "2"
		for trip: Dictionary in _war(client, id)["marches"]:
			if trip["seat"] == viewer:
				_expect(int(trip.get("strength", -1)) == (220 if viewer == "1" else 160) and trip.has("fraction"),
					"Le propriétaire reçoit son effectif et la fraction confirmée du trajet")
			else:
				_expect(not trip.has("strength") and not trip.has("fraction") and trip.has("position"),
					"L’autre siège connaît la case sans les informations privées du contingent")
	var before := _war(first, id).duplicate(true)
	_close(host, clients)

	host = _host(_port, folder, halfway)
	if host == null:
		_close(host, [], folder)
		return
	clients = await _clients(_port)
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
	_expect(sources.get("1", {}).get("initial") == {"garde": 220} and sources.get("2", {}).get("initial") == {"garde": 160},
		"Le bilan commun attribue les effectifs initiaux aux deux sièges")
	var stock: Dictionary = first.snapshot["strategy"]["units"].duplicate()
	var chronicle: Array = first.snapshot["chronicle"].filter(func(entry: Dictionary) -> bool:
		return entry["category"] == "guerre")
	_close(host, clients)
	host = _host(_port, folder, finish + HOUR)
	if host != null:
		clients = await _clients(_port)
		if not clients.is_empty():
			first = clients[0]
			var after: Array = first.snapshot["chronicle"].filter(func(entry: Dictionary) -> bool:
				return entry["category"] == "guerre")
			_expect(first.snapshot["strategy"]["units"] == stock, "Les troupes rentrées ne sont créditées qu’une fois")
			_expect(_same_json(_war(first, id), ended), "Le bilan terminé est identique après redémarrage")
			# La chronique garde ses 36 dernières entrées : la plus ancienne peut en sortir, rien ne se répète.
			_expect(not after.is_empty() and _same_json(after, chronicle.slice(0, after.size())),
				"La chronique de guerre ne se répète pas après redémarrage")
			_expect(first.snapshot["academy_goals"].get("won") and clients[1].snapshot["academy_goals"].get("won"),
				"Le serveur redémarré conserve la victoire de chacune des deux Académies")
	_close(host, clients, folder)


func _test_allied_crossing() -> void:
	var atlas := Territory.new_map(START, true)
	var lead := World.new(START)
	var ally := World.new(START)
	var worlds := {"1": lead, "2": ally}
	for city: World in [lead, ally]:
		Daily.open_day(city.academy_goals, 200, 1, ["victory"])
	_prepare_army(ally, 400)
	_expect(Territory.perform_on_map(lead, atlas, "1", ["claim", "1:1", "0:0"])["ok"], "Les Prés du Gué sont rattachables")
	Actions.advance_map(worlds, START + HOUR, atlas)
	var order := WarMap.perform(atlas, worlds, "2", ["envoyer", "2:0", {"garde": 180}])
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
	_expect(ally.academy_goals["won"] and Goals.daily_rows(ally)[0]["ready"]
		and not lead.academy_goals["won"] and not Goals.daily_rows(lead)[0]["ready"],
		"En vallée, le Conseil compte la victoire solo uniquement pour la cité attaquante")
	Daily.open_day(ally.academy_goals, 201, 1, ["victory"])
	Goals.sync(ally, 201, atlas, "2")
	Actions.advance_map(worlds, ally.now + HOUR, atlas)
	_expect(ally.academy_goals["won"] and not Goals.daily_rows(ally)[0]["ready"],
		"Une victoire déjà réglée ne remplit pas la carte du lendemain")
	_expect(not Territory.perform_on_map(ally, atlas, "2", ["claim", crossing, "2:2"])["ok"]
		and not WarMap.perform(atlas, worlds, "2", ["envoyer", crossing, {"garde": 10}])["ok"],
		"La case alliée ne peut être ni rattachée ni attaquée")
	_expect(WarMap.perform(atlas, worlds, "2", ["envoyer", "2:0", {"garde": 10}])["ok"]
		and crossing in WarMap.seat_view(atlas, "2")[str(int(id) + 1)]["marches"][0]["path"],
		"Le calcul d’un nouveau trajet emprunte la case alliée")


func _test_joint_without_loot() -> void:
	var atlas := Territory.new_map(START, true)
	var lead := World.new(START)
	var ally := World.new(START)
	var worlds := {"1": lead, "2": ally}
	for city: World in [lead, ally]:
		Daily.open_day(city.academy_goals, 200, 1, ["victory"])
		_prepare_army(city, 400)
		city.resources["cristaux"] = city.storage_capacity("cristaux")
		for index in World.EXPEDITION_CREDIT_LIMIT:
			city.reserve_expedition_reward()
	var invited := WarMap.perform(atlas, worlds, "1", ["inviter", "2:0", {"garde": 400}])
	if not invited["ok"]:
		_expect(false, "La campagne commune est proposée")
		return
	var id: String = invited["war_id"]
	var joined := WarMap.perform(atlas, worlds, "2", ["rejoindre", id, {"garde": 10}])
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
		_prepare_army(city, 400)
	var clients := await _clients(_port)
	if clients.is_empty():
		_close(host, clients, folder)
		return
	for action: String in ["retirer", "decliner"]:
		var invitation := await _order(clients[0], ["inviter", "2:0", {"garde": 350}], true)
		var id: String = invitation.get("war_id", "")
		if id.is_empty():
			break
		var actor := 0 if action == "retirer" else 1
		await _order(clients[1 - actor], [action, id], false)
		await _order(clients[actor], [action, id], true)
		await _order(clients[1], ["rejoindre", id, {"garde": 10}], false)
		await _order(clients[actor], [action, id], false)
		_expect(Strategy.army(host._worlds[1])["garde"] == 400
			and not Strategy.hero_in_war(host._worlds[1], "runes"), "La clôture libère l’armée une seule fois")
		_expect(clients[actor].snapshot["chronicle"][0].get("war_id") == id
			and WarMap.valid_save(host.territory_map), "La clôture conserve son identifiant et peut être sauvegardée")
	var invitation := await _order(clients[0], ["inviter", "2:0", {"garde": 350}], true)
	var id: String = invitation.get("war_id", "")
	if not id.is_empty():
		await _order(clients[1], ["rejoindre", id, {"garde": 10}], true)
		await _order(clients[0], ["retirer", id], false)
		await _order(clients[1], ["decliner", id], false)
		_expect(Strategy.army(host._worlds[1])["garde"] == 50 and Strategy.army(host._worlds[2])["garde"] == 390,
			"Une acceptation traitée en premier conserve les deux armées en marche")
	_close(host, clients, folder)


func _test_bot_siege() -> void:
	var folder := "user://war-frontier-%s" % Time.get_ticks_usec()
	var port := randi_range(43_001, 54_000)
	var host := _host(port, folder, RAID_AT - Bots.DAY)
	if host == null:
		return
	var defender: World = host._worlds[1]
	# Orren et sa garnison de 214 gardes tiennent le raid (180 gardes, 60 fusiliers) plus de 24 h avant
	# l’arrivée des renforts. Armées de masse (P2) : l’ancienne garnison (17 gardes et 2 veilleurs, un
	# survivant) était au point d’équilibre ; à l’échelle ×10, 214 gardes tiennent autant (environ 4,1 M ms moteur).
	_prepare_army(defender, 214)
	defender.strategy_data["units"]["veille_vitrail"] = 0
	_prepare_army(host._worlds[2], 100)
	defender.resources["ecus"] = 100.0
	host._worlds[2].resources["ecus"] = 100.0
	_add_frontier(host.territory_map, defender)
	_make_raider(host.territory_map, {"1": defender, "2": host._worlds[2]})
	var raider: Dictionary = host.territory_map["kingdoms"]["2:-2"]
	raider[Bots.Mind.KEY]["traits"]["ambition"] = 0.92
	raider[Bots.Mind.KEY]["traits"]["prudence"] = 0.08
	raider[Bots.Mind.KEY]["relations"]["1"] = {"value": -0.85, "at": RAID_AT}
	var clients := await _clients(_port)
	if clients.is_empty():
		_close(host, clients, folder)
		return
	var first: Session = clients[0]
	var second: Session = clients[1]
	var wood := Territory.deposit(defender, "2:0", Territory.seat_view(host.territory_map, "1"))
	var farm := Territory.deposit(defender, "1:1", Territory.seat_view(host.territory_map, "1"))
	var food_rate: float = defender.production_rates(true)["vivres"]
	_expect(farm["production"] > 0.0 and wood["production"] > 0.0, "Les deux gisements produisent avant l’assaut")
	# Guerre (2026-12-07) : la cité humaine déclare d’abord la guerre ; les deux iPhone le voient aussitôt.
	await _refresh_at(host, clients, RAID_AT, func() -> bool:
		return Diplomacy.opposed(first.territory_map, "2:-2", "1") and Diplomacy.opposed(second.territory_map, "2:-2", "1"))
	_expect(first.snapshot["wars"].is_empty() and Diplomacy.declared(first.territory_map, "2:-2", "1", RAID_AT)
		and Diplomacy.declared(second.territory_map, "2:-2", "1", RAID_AT),
		"Un bot agressif déclare la guerre ; les deux iPhone reçoivent l’état de guerre")
	_expect(first.snapshot["chronicle"].any(func(entry: Dictionary) -> bool:
		return entry.get("bot_message") == "declaration"), "Le siège visé est prévenu tout de suite (Chronique)")
	_expect(not second.snapshot["chronicle"].any(func(entry: Dictionary) -> bool: return entry.has("bot_message"))
		and not first.territory_map.has(Bots.Mind.RANDOM_KEY) and not first.territory_map["kingdoms"]["2:-2"].has(Bots.Mind.KEY),
		"Le deuxième siège ne reçoit pas la lettre et l’état privé reste sur le serveur")
	var joining := await _order(second, ["declarer", "2:-2"], true)
	_expect(joining.get("joined", false) and Diplomacy.relation(host.territory_map, "2", "1", RAID_AT) == Diplomacy.FRIEND
		and Diplomacy.relation(host.territory_map, "2", "2:-2", RAID_AT + Diplomacy.NOTICE_SECONDS) == Diplomacy.ENEMY,
		"Lunargent déclare la guerre au bot : elle rejoint le camp de Pandagart")
	await _order(second, ["declarer", "1"], false)
	await _refresh_at(host, clients, RAID_AT + Diplomacy.NOTICE_SECONDS - 1, func() -> bool: return true)
	_expect(first.snapshot["wars"].is_empty(), "Le bot respecte le préavis de 12 h")
	await _refresh_at(host, clients, RAID_AT + Diplomacy.NOTICE_SECONDS, func() -> bool: return not first.snapshot["wars"].is_empty())
	var wars: Dictionary = first.snapshot["wars"]
	_expect(wars.size() == 1, "Un bot agressif peut déclencher une marche frontalière")
	if wars.is_empty():
		_close(host, clients, folder)
		return
	var id: String = wars.keys()[0]
	var war: Dictionary = wars[id]
	_expect(war.get("target") == "1:1" and war.get("lead") == "2:-2" and war.get("status") == "marching",
		"Le bot marche depuis son territoire vers la parcelle frontalière (%s → %s, %s)" % [war.get("lead"), war.get("target"), war.get("status")])
	var arrival: int = war["marches"][0]["arrival_at"]
	await _refresh_at(host, clients, arrival, func() -> bool: return _war(first, id).get("status") == "besieging")
	var data := Territory.seat_view(host.territory_map, "1")
	_expect(Territory.deposit(defender, "1:1", data)["production"] == 0.0
		and is_equal_approx(defender.production_rates(true)["vivres"], food_rate - farm["production"]),
		"Le gisement attaqué cesse sa production au début du siège")
	_expect(is_equal_approx(Territory.deposit(defender, "2:0", data)["production"], wood["production"]),
		"La production voisine continue au début du siège")
	# Renforts d’un allié de camp pendant la bataille.
	host.territory_map["tiles"]["1:2"] = _plot("0:0")
	var reinforcement := await _order(second, ["renfort", id, {"garde": 20}], true)
	_expect(second.snapshot["strategy"]["units"]["garde"] == 80,
		"Les renforts sont réservés au départ et l’alliée de camp reçoit le siège")
	var reinforcements: Array = _war(second, id).get("reinforcements", [])
	_expect(not reinforcements.is_empty() and "1:2" in reinforcements[0]["path"],
		"Les renforts trouvent un trajet par le territoire allié")
	await _order(second, ["evacuer", id], false)
	var people: int = first.snapshot["population"]
	var evacuated := await _order(first, ["evacuer", id], true)
	_expect(evacuated.get("evacuation", {}) == {"tile": "1:1", "buildings_lost": ["ferme"], "residents_saved": {"0:0": 5_000}}
		and first.snapshot["population"] == people + 3_000 and not first.snapshot["worker_assignments"].has("1:1")
		and first.territory_map["tiles"]["1:1"]["building"].is_empty(),
		"L’évacuation rend les travailleurs et les résidents à la cité et détruit le bâtiment")
	await _order(first, ["evacuer", id], false)
	# Constance (hero_events.gd) : évacuer ses villageois sans perte la fait venir, chez ce siège seulement.
	await _refresh_at(host, clients, host.clock + 1, func() -> bool:
		return first.snapshot["strategy"].get("heroes", {}).get("constance") == true)
	_expect(HeroEvents.has_joined(defender, "constance") and not HeroEvents.has_joined(host._worlds[2], "constance")
		and second.snapshot["strategy"].get("heroes", {}).get("constance") != true
		and first.snapshot["strategy"].get(HeroEvents.KEY, {}).get("joined", {}).has("constance"),
		"Constance · l’évacuation sans perte la fait venir chez le défenseur seulement, et le client le reçoit")
	# Rythme normal : la guerre de zone commence après ZONE_AFTER_TURNS tours de bataille, pas 24 h.
	var zone_at := int(_war(first, id).get("zone_at", 0))
	var limit_at := int(_war(first, id).get("limit_at", 0))
	var turn := Battle.turn_seconds_for(214 + Bots.army_size(Bots.raid_force(host.territory_map["kingdoms"]["2:-2"])))
	_expect(zone_at == arrival + WarMap.Siege.ZONE_AFTER_TURNS * turn + 1 and limit_at <= arrival + WarMap.Siege.BATTLE_LIMIT_TURNS * turn + 1
		and limit_at - arrival < 6 * HOUR, "La bataille du bot suit le rythme normal : tours de %d s, quelques minutes au plus" % turn)
	var conditions := func() -> bool: return not _war(first, id).get("zone", {}).is_empty()
	await _refresh_at(host, clients, zone_at - 1, func() -> bool: return true)
	_expect(not conditions.call(), "La pénalité de zone attend %d tours révolus" % WarMap.Siege.ZONE_AFTER_TURNS)
	await _refresh_at(host, clients, zone_at, func() -> bool:
		return conditions.call() or _war(first, id).get("status") != "besieging")
	data = Territory.seat_view(host.territory_map, "1")
	if _war(first, id).get("status") == "besieging":
		_expect(is_equal_approx(Territory.deposit(defender, "2:0", data)["production"], 0.75 * wood["production"]),
			"La guerre de zone réduit de 25 % la production voisine")
	await _refresh_at(host, clients, arrival + 8 * HOUR, func() -> bool:
		return _war(first, id).get("status") == "finished")
	var sources: Dictionary = _war(first, id).get("battle", {}).get("forces", {}).get("defender", {}).get("sources", {})
	var allied: Dictionary = sources.get("2", {})
	var expected := 100 if allied.is_empty() else 80 + int(allied.get("survivors", {}).get("garde", 0))
	_expect(_war(first, id).get("status") == "finished" and second.snapshot["strategy"]["units"]["garde"] == expected
		and first.territory_map.get("war_effects", {}).is_empty(),
		"Les renforts alliés rentrent (survivants ou troupes intactes) et la fin du siège lève le malus")
	_expect(sources.get("1", {}).get("initial") == {"garde": 214}, "Le bilan du défenseur garde sa garnison à part")
	# Défense de la case : Orren menait la garnison ; la vallée enregistre et transmet son XP.
	var defense: Dictionary = _war(first, id).get("battle", {})
	var outcome: String = {"defender": "victory", "attacker": "defeat"}.get(defense.get("winner"), "draw")
	var expected_xp := Progress.battle_xp(outcome, Strategy.engaged(defense, "attacker"))
	var progress: Dictionary = first.snapshot["strategy"].get(Strategy.PROGRESS_KEY, {}).get("runes", {})
	_expect(Strategy.hero_xp(defender, "runes") == expected_xp and int(progress.get("xp", -1)) == expected_xp
		and int(progress.get("level", 0)) == Progress.level_for(expected_xp),
		"Héros · la défense d’une case en vallée rapporte de l’XP, enregistrée par le serveur et transmise au joueur")
	_close(host, clients, folder)


## Seules les cités humaines lancent des raids, contre un siège dont l’Académie atteint le seuil :
## Cendrecime devient ici une cité humaine et les deux sièges passent l’Académie III.
## Guerre déjà effective : déclarée NOTICE_SECONDS avant at (diplomacy.gd).
func _at_war(atlas: Dictionary, nation: String, enemy: String, at: int) -> void:
	var result := Diplomacy.declare(atlas, nation, enemy, at - Diplomacy.NOTICE_SECONDS)
	_expect(result.get("ok", false), "%s déclare la guerre à %s (%s)" % [nation, enemy, result.get("message", "")])


func _make_raider(atlas: Dictionary, worlds: Dictionary) -> void:
	atlas["kingdoms"]["2:-2"]["faction"] = "humains"
	atlas["kingdoms"]["2:-2"]["aggressiveness"] = 1.0
	for world: World in worlds.values():
		world.levels["academie"] = Bots.HUMAN_THREAT_ACADEMY


func _add_frontier(atlas: Dictionary, world: World) -> void:
	atlas["kingdoms"]["2:-2"]["aggressiveness"] = 1.0
	atlas["bot_tiles"]["2:1"] = "2:-2"
	atlas["tiles"]["1:1"] = _plot("0:0", "ferme").merged({"population": 3_000})
	atlas["tiles"]["2:0"] = _plot("0:0", "scierie")
	world.resources["vivres"] = 2_000_000.0
	_expect(world.assign_workers("1:1", 2_000) and world.assign_workers("2:0", 1_000),
		"Les parcelles frontalières disposent de travailleurs")


func _plot(city: String, kind := "") -> Dictionary:
	return {"city": city, "building": kind, "level": 0 if kind.is_empty() else 1}


func _host(port: int, folder: String, at: int) -> TestHost:
	# D’autres lanes lancent les mêmes tests en parallèle et Windows réserve des plages UDP
	# (Hyper-V, ex. 50000-50059) : le port tiré peut être pris. On essaie le port demandé,
	# puis d’autres ports libres ; le port retenu est gardé dans _port pour les clients.
	var error := ERR_CANT_CREATE
	for attempt in HOST_ATTEMPTS:
		var candidate := port if attempt == 0 else randi_range(20_000, 44_999)
		if not _udp_free(candidate):
			continue
		var host := TestHost.new()
		host.clock = at
		root.add_child(host)
		error = host.serve("127.0.0.1", candidate, folder, PackedStringArray(CODES))
		if error == OK:
			_port = candidate
			return host
		host.free()
		if error != ERR_CANT_CREATE:
			break  # Erreur de sauvegarde ou de paramètres : changer de port n’y changerait rien.
	_expect(false, "Le serveur de test écoute (port %s puis %s essais) · %s" % [port, HOST_ATTEMPTS - 1, error_string(error)])
	return null


func _udp_free(port: int) -> bool:
	var probe := PacketPeerUDP.new()
	var free := probe.bind(port, "127.0.0.1") == OK
	probe.close()
	return free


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
	# Armées de masse (P2) : les soldats mangent deux repas par heure et la disette les fait déserter.
	# Ces scénarios de guerre durent des jours dans une cité sans fermes : une réserve les nourrit.
	world.resources["vivres"] = maxf(float(world.resources["vivres"]), 5_000_000.0)
	world.strategy_data["heroes"]["runes"] = true
	Strategy.select_hero(world, "runes")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)
