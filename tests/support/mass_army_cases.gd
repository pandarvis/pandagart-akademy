extends RefCounted
## Armées de masse (P2, décisions de Kévin du 2026-12-07) : un soldat est un habitant qui s’engage.
## Engagement (population − N), limite de formation et lots, consommation double des soldats,
## disette qui touche l’armée, démobilisation, soldats hors des murs et migration des parties en cours.
## Joué par tests/army_test.gd (suite de vérification). La bataille de milliers contre milliers est dans
## tests/battle_test.gd (_test_mass_battles).

const CityFixture = preload("res://tests/support/city_fixture.gd")
const World = preload("res://scripts/world.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const ArmyUnits = preload("res://scripts/army_units.gd")
const ArmyMigration = preload("res://scripts/army_migration.gd")
const Commerce = preload("res://scripts/commerce.gd")
const WarMap = preload("res://scripts/war_map.gd")
const Map = preload("res://scripts/territory_map.gd")
const Store = preload("res://scripts/world_store.gd")
const Format = preload("res://scripts/ui_format.gd")
const START := 1_800_000_000
const HOUR := 3600

var failures := 0


func run() -> int:
	_lots_and_limit()
	_enlistment()
	_double_food()
	_famine()
	_demobilization()
	_soldiers_away()
	_migration()
	_saved_game_migration()
	_display()
	return failures


func _city(academy := 1) -> World:
	var city := CityFixture.established(START)
	city.levels["academie"] = academy
	Strategy.ensure(city)
	city.resources.merge({"bois": 5_000.0, "herbes": 5_000.0}, true)
	return city


## Lots par niveau d’Académie et limite : plus grand lot, habitants au-delà du minimum, ressources.
func _lots_and_limit() -> void:
	_expect(ArmyUnits.lots(1) == [50, 100] and ArmyUnits.lots(2) == [50, 100, 500]
		and ArmyUnits.lots(3) == [50, 100, 500, 1_000] and ArmyUnits.lots(5) == [50, 100, 500, 1_000, 2_000, 5_000],
		"P2 · lots de formation : 50 et 100 à l’Académie I, un lot de plus par niveau jusqu’à 5 000")
	var city := _city(1)
	var status := Strategy.unit_status(city, "garde")
	_expect(status["can_train"] and status["lots"] == [50, 100] and status["max_train"] == 100
		and status["recruits"] == city.population - World.MIN_POPULATION,
		"P2 · à l’Académie I, la limite est le plus grand lot (100), pas 2 + 2 × niveau")
	_expect(not Strategy.train_units(city, "garde", 500)["ok"], "P2 · un lot fermé par l’Académie est refusé")
	city.levels["academie"] = 5
	city.population = World.MIN_POPULATION + 30
	status = Strategy.unit_status(city, "garde")
	_expect(status["max_train"] == 30 and status["recruits"] == 30,
		"P2 · la limite suit la population : seuls les habitants au-delà du minimum s’engagent")
	_expect(not Strategy.train_units(city, "garde", 50)["ok"] and city.population == World.MIN_POPULATION + 30,
		"P2 · impossible de former plus de soldats que d’habitants disponibles")
	city.population = World.MIN_POPULATION
	status = Strategy.unit_status(city, "garde")
	_expect(not status["can_train"] and status["max_train"] == 0 and str(status["message"]).contains("habitant"),
		"P2 · la capitale garde son minimum de population")
	var poor := _city(5)
	poor.resources.merge({"bois": 40.0, "herbes": 1_000.0}, true)
	_expect(Strategy.unit_status(poor, "garde")["max_train"] == 50, "P2 · les ressources limitent aussi le lot (80 bois pour 100 gardes)")


## Former N soldats retire N habitants dès le lancement ; les postes vidés sont annoncés.
func _enlistment() -> void:
	var city := _city(2)
	var people := city.population
	var wood: float = city.resources["bois"]
	var herbs: float = city.resources["herbes"]
	_expect(Strategy.unit_price("garde", 500) == {"bois": 400, "herbes": 200}, "P2 · 500 gardes coûtent 400 bois et 200 herbes")
	var order := Actions.perform(city, "train_unit", ["garde", 500])
	_expect(order["ok"] and city.population == people - 500, "P2 · 500 habitants s’engagent : la population baisse de 500")
	_expect(city.resources["bois"] == wood - 400 and city.resources["herbes"] == herbs - 200, "P2 · le lot est payé au lancement")
	_expect(int(order["due_at"]) - START == Strategy.unit_seconds(city, "garde", 500) and Strategy.unit_seconds(city, "garde", 500) == 800,
		"P2 · 500 gardes se forment en 800 s (160 s pour 100)")
	_expect(not Actions.perform(city, "train_unit", ["eclaireur", 50])["ok"], "P2 · une formation de troupes à la fois")
	Actions.advance(city, int(order["due_at"]))
	_expect(Strategy.army(city)["garde"] == 500, "P2 · les 500 recrues rejoignent la réserve à l’échéance")
	var smallest := Actions.perform(city, "train_unit", ["eclaireur"])
	_expect(smallest["ok"] and city.strategy_data["training"][0]["quantity"] == 50, "P2 · sans effectif, l’ordre forme le plus petit lot")
	# Une cité sans habitant libre : les recrues quittent leurs postes, et la fiche le dit.
	var busy := _city(2)
	var staffed := _staffed(busy)
	busy.population = staffed + 100
	var preview := Strategy.enlistment(busy, 500)
	_expect(staffed + 100 - 500 >= World.MIN_POPULATION and preview["left"] == staffed + 100 - 500 and preview["emptied"] == 400,
		"P2 · la fiche annonce les habitants restants et les postes qui se vident")
	_expect(Actions.perform(busy, "train_unit", ["garde", 500])["ok"] and _staffed(busy) == staffed - 400
		and busy.free_workers() == 0, "P2 · le recrutement vide 400 postes : les recrues quittent leur travail")


func _staffed(city: World) -> int:
	var total := 0
	for count: int in city.worker_assignments().values():
		total += count
	return total


## Un soldat mange deux repas par heure, un habitant un seul ; les recrues comptent dès leur départ.
func _double_food() -> void:
	var plain := _city(2)
	var army := _city(2)
	army.strategy_data["units"]["garde"] = 1_000
	_expect(army.soldiers() == 1_000 and army.food_consumption_per_hour() == army.population + 2_000,
		"P2 · 1 000 soldats mangent 2 000 repas par heure")
	_expect(is_equal_approx(plain.food_balance_per_hour() - army.food_balance_per_hour(), 2_000.0),
		"P2 · les soldats comptent dans le solde de vivres de la cité")
	for city in [plain, army]:
		city.population = city.housing_capacity()
		city.resources["vivres"] = 200_000.0
		city.advance_to(START + HOUR)
	_expect(is_equal_approx(plain.resources["vivres"] - army.resources["vivres"], 2_000.0),
		"P2 · en une heure, 1 000 soldats consomment 2 000 repas de plus")
	var recruits := _city(2)
	var before := recruits.food_consumption_per_hour()
	Strategy.train_units(recruits, "garde", 100)
	_expect(recruits.food_consumption_per_hour() == before - 100 + 200,
		"P2 · une recrue en formation mange comme un soldat (100 habitants de moins, 100 soldats de plus)")
	var marching := _city(2)
	Territory.prepare(marching, START)
	marching.strategy_data["heroes"]["flamme"] = true
	Strategy.select_hero(marching, "flamme")
	marching.strategy_data["units"]["eclaireur"] = 60
	var meals := marching.food_consumption_per_hour()
	_expect(Actions.perform(marching, "start_battle", ["foret"])["ok"] and marching.food_consumption_per_hour() == meals,
		"P2 · la troupe d’expédition reste nourrie par la cité")


## La disette touche aussi l’armée : au départ d’habitants, la même part de la réserve déserte.
func _famine() -> void:
	var city := _city(2)
	city.strategy_data["units"]["garde"] = 1_000
	city.resources["vivres"] = 0.0
	for site in city.worker_assignments():
		city.release_workers(site, int(city.worker_assignments()[site]))
	var people := city.population
	_expect(city.food_balance_per_hour() < 0.0, "P2 · une cité sans paysans a faim")
	city.advance_to(START + World.SHORTAGE_STEP)
	_expect(city.population < people and Strategy.army(city)["garde"] == 930,
		"P2 · après six heures de pénurie, 7 % des soldats désertent comme 7 % des habitants partent")
	var deserted := city.chronicle.any(func(event: Dictionary) -> bool: return event.get("title") == "Désertions")
	_expect(deserted, "P2 · la chronique annonce les désertions")
	# Au minimum de population, l’armée seule pèse encore sur les vivres : la disette continue de la toucher.
	var garrison := _city(2)
	garrison.population = World.MIN_POPULATION
	for site in garrison.worker_assignments():
		garrison.release_workers(site, int(garrison.worker_assignments()[site]))
	garrison.strategy_data["units"]["garde"] = 1_100
	garrison.resources["vivres"] = 0.0
	garrison.advance_to(START + World.SHORTAGE_STEP)
	_expect(garrison.population == World.MIN_POPULATION and Strategy.army(garrison)["garde"] == 1_023,
		"P2 · au minimum de population, la disette fait encore déserter la réserve")


## Démobilisation : les soldats redeviennent habitants dans la limite du logement, sans remboursement.
func _demobilization() -> void:
	var city := _city(2)
	city.strategy_data["units"]["garde"] = 500
	city.population = city.housing_capacity() - 200
	var people := city.population
	var stock := city.resources.duplicate()
	_expect(not Actions.perform(city, "demobilize", ["garde", 600])["ok"], "P2 · on ne rend pas plus de soldats que la réserve n’en compte")
	var order := Actions.perform(city, "demobilize", ["garde", 500])
	_expect(order["ok"] and order["housed"] == 200 and order["left"] == 300 and city.population == people + 200
		and Strategy.army(city)["garde"] == 0, "P2 · 200 soldats retrouvent un logement, 300 quittent la cité")
	_expect(city.resources == stock, "P2 · la démobilisation ne rembourse pas la formation")
	_expect(not Actions.perform(city, "demobilize", ["garde", 0])["ok"], "P2 · un effectif nul est refusé")
	var roomy := _city(2)
	roomy.strategy_data["units"]["eclaireur"] = 100
	var before := roomy.population
	_expect(Actions.perform(roomy, "demobilize", ["eclaireur", 100])["ok"] and roomy.population == before + 100,
		"P2 · avec de la place, tous les soldats rendus redeviennent habitants")


## Soldats hors des murs : escortes et campagnes de la carte restent nourris par la capitale.
func _soldiers_away() -> void:
	var city := _city(3)
	var atlas := Territory.map_state(city, START, Map.HISTORIC)
	city.lots["porte"] = "marche"
	city.lot_levels["porte"] = 1
	city.strategy_data["units"]["garde"] = 400
	var opened := Actions.perform(city, "commerce", ["ouvrir", "-3:0", {"garde": 300}])
	_expect(opened["ok"] and Commerce.escort_size(Commerce.escorts(atlas, "1")) == 300, "P2 · trois cents gardes escortent une route")
	Actions.advance(city, START + 60)
	_expect(city.soldiers() == 400 and int(city.strategy_data.get(World.SOLDIERS_AWAY_KEY, 0)) == 300,
		"P2 · la capitale nourrit aussi l’escorte de ses routes")
	_expect(WarMap.soldiers_of({"wars": {"1": {"army": {"owner": "1", "units": {"garde": 70}}, "state": {"status": "retreating",
		"retreats": [{"status": "marching", "army": {"owner": "1", "units": {"garde": 20}, "wounded": {"garde": 5}}}]}}}}, "1") == 95,
		"P2 · une armée qui attend un allié et une armée qui rentre comptent comme soldats de la cité")


## Migration : chaque ancien effectif devient une compagnie de dix soldats, sans perte ni changement d’issue.
func _migration() -> void:
	var city := _city(2)
	Territory.prepare(city, START)
	city.strategy_data["heroes"]["flamme"] = true
	Strategy.select_hero(city, "flamme")
	city.strategy_data["units"].merge({"garde": 5, "eclaireur": 6}, true)
	city.strategy_data["training"] = [{"kind": "unit", "id": "garde", "quantity": 3, "started_at": START, "due_at": START + 48}]
	city.strategy_data["convalescence"] = {"count": 2, "next_at": START + HOUR}
	# Bataille commencée avec l’ancien moteur (compagnie d’un combattant, sans clé « company »).
	var old := Battle.begin({"units": {"eclaireur": 6}, "context": Strategy.combat_context(city, "flamme")},
		{"units": {"cerf_lanterne": 2}}, "foret", START)
	old.erase("company")
	Battle.advance(old, 400)
	city.strategy_data["units"]["eclaireur"] = 0
	city.strategy_data["battle"] = {"site": "foret", "state": old.duplicate(true), "log": [], "reward": {}, "reward_reserved": true}
	var saved: Dictionary = JSON.parse_string(JSON.stringify(city.snapshot()))
	var atlas := {}
	atlas["commerce"] = {"routes": {"1": {"owner": "1", "market": "-3:0", "escort": {"garde": 3}}}}
	atlas["cities"] = {"5:5": {"convalescence": {"count": 4, "next_at": START}}}
	atlas["wars"] = {"7": {"army": {"owner": "1", "units": {"garde": 4}},
		"state": {"status": "marching", "contingents": [{"owner": "1", "units": {"eclaireur": 2}}],
			"marches": [{"army": {"owner": "1", "units": {"eclaireur": 2}}}],
			"reinforcements": [{"status": "marching", "march": {"army": {"owner": "2", "units": {"fusilier": 3}}}}],
			"retreats": [], "defender": {"units": {"garde": 6}}}}}
	ArmyMigration.world(saved)
	ArmyMigration.atlas(atlas)
	var strategy: Dictionary = saved["strategy"]
	_expect(int(strategy["units"]["garde"]) == 50 and int(strategy["training"][0]["quantity"]) == 30
		and int(strategy["convalescence"]["count"]) == 20, "P2 · migration : réserve, formation et convalescence ×10")
	_expect(int(atlas["commerce"]["routes"]["1"]["escort"]["garde"]) == 30 and int(atlas["wars"]["7"]["army"]["units"]["garde"]) == 40
		and int(atlas["wars"]["7"]["state"]["contingents"][0]["units"]["eclaireur"]) == 20
		and int(atlas["wars"]["7"]["state"]["marches"][0]["army"]["units"]["eclaireur"]) == 20
		and int(atlas["wars"]["7"]["state"]["reinforcements"][0]["march"]["army"]["units"]["fusilier"]) == 30
		and int(atlas["wars"]["7"]["state"]["defender"]["units"]["garde"]) == 60 and int(atlas["wars"]["7"]["state"]["company"]) == 10
		and int(atlas["cities"]["5:5"]["convalescence"]["count"]) == 40,
		"P2 · migration : escortes, campagnes, renforts et garnisons de la carte ×10")
	var state: Dictionary = strategy["battle"]["state"]
	_expect(Battle.valid_saved_state(state) and Battle.company(state) == ArmyUnits.COMPANY
		and Battle.report(state)["forces"]["attacker"]["initial"] == 60, "P2 · migration : la bataille en cours passe à la compagnie de dix")
	# La bataille migrée se termine comme l’ancienne, effectifs ×10.
	var migrated: Dictionary = state.duplicate(true)
	Battle.advance(old, 6 * HOUR)
	Battle.advance(migrated, 6 * HOUR)
	var before := Battle.report(old)
	var after := Battle.report(migrated)
	_expect(before["status"] == "finished" and after["winner"] == before["winner"] and absi(int(after["forces"]["attacker"]["survivors"])
		- ArmyUnits.COMPANY * int(before["forces"]["attacker"]["survivors"])) <= ArmyUnits.COMPANY,
		"P2 · migration : même rapport de force, la bataille en cours finit de la même façon (survivants ×10)")
	var reopened := World.new(START)
	_expect(reopened.restore(saved), "P2 · migration : la sauvegarde convertie se relit")


## Sauvegarde solo v2 (habitants en personnes, troupes en anciennes unités) : la reprise passe en v3.
func _saved_game_migration() -> void:
	var city := _city(2)
	city.strategy_data["units"]["garde"] = 5
	var folder := "user://armees-de-masse-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var file := FileAccess.open(folder.path_join("a.json"), FileAccess.WRITE)
	_expect(file != null, "P2 · une sauvegarde v2 peut être écrite")
	if file == null:
		DirAccess.remove_absolute(folder)
		return
	file.store_string(JSON.stringify({"version": 2, "revision": 1, "world": city.snapshot()}))
	file.close()
	var store := Store.new(folder)
	var loaded: World = store.load_world(START)
	_expect(loaded != null and int(loaded.strategy_data["units"]["garde"]) == 50 and loaded.population == city.population,
		"P2 · la reprise d’une sauvegarde v2 compte 50 gardes, sans toucher aux habitants")
	_expect(Store.SAVE_VERSION == 3 and store.save(loaded), "P2 · la reprise s’enregistre en v3")
	var again: World = Store.new(folder).load_world(START)
	_expect(again != null and int(again.strategy_data["units"]["garde"]) == 50, "P2 · la v3 ne convertit pas une deuxième fois les troupes")
	for slot in ["a.json", "b.json"]:
		DirAccess.remove_absolute(folder.path_join(slot))
	DirAccess.remove_absolute(folder)


func _display() -> void:
	_expect(Format.troops(850) == "850" and Format.troops(1_234) == "1,2 k" and Format.troops(34_000) == "34 k"
		and Format.troops(1_260_000) == "1,3 M", "P2 · effectifs compacts : 850, 1,2 k, 34 k, 1,3 M")
	_expect(Format.soldiers(1, "garde") == "1 garde" and Format.soldiers(500, "garde") == "500 gardes"
		and Format.soldiers(12_400, "guide du relais") == "12,4 k guides du relais", "P2 · « 500 gardes », « 12,4 k guides du relais »")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)
