extends "res://tests/support/muted_scene_tree.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const CityDemo = preload("res://scripts/city_demo.gd")
const START := 1_800_000_000
const HOUR := 3600

var failures := 0


func _initialize() -> void:
	if not World.new(START).has_method("food_balance_per_hour"):
		_expect(false, "La cité expose sa population et son économie de vivres")
		quit(failures)
		return
	var opening := World.new(START)
	_expect(opening.population == 4_000 and opening.housing_capacity() == 10_000,
		"La fondation compte 4 000 habitants et 10 000 logements")
	_check_capital_fields(opening)
	_check_growth()
	_check_hunger()
	_check_workers()
	_check_offline()
	_check_fractional_food()
	_check_legacy_save()
	_check_capital_fields_reload()
	_check_population_migration()
	_check_demo_city()
	if failures == 0:
		print("OK — population, vivres, main-d’œuvre et progression hors ligne")
	quit(failures)


func _check_capital_fields(opening: World) -> void:
	_expect(opening.worker_assignments().is_empty() and opening.production_rates()["vivres"] == 4_000.0
		and opening.food_balance_per_hour() == 0.0, "Les champs nourrissent exactement la population de départ sans postes")
	opening.advance_to(START + 24 * HOUR)
	_expect(opening.resources["vivres"] == 24_000.0 and opening.population == 4_000,
		"Une journée sans chantier laisse la population et les réserves de départ stables")
	opening.population += 1_000
	_expect(opening.food_balance_per_hour() == -1_000.0, "Les nouveaux habitants exigent une autre source de repas")
	opening.population = 4_000
	opening.strategy_data["units"] = {"garde": 50}
	_expect(opening.food_balance_per_hour() == -100.0, "Les soldats exigent une autre source de repas")


func _check_growth() -> void:
	var city = CityFixture.established(START)
	var initial: int = city.population
	_expect(city.food_balance_per_hour() > 0.0 and is_inf(city.food_reserve_hours()), "Une cité excédentaire ne risque pas d’épuiser ses réserves")
	city.advance_to(START + HOUR - 1)
	_expect(city.population == initial, "La population attend une heure de surplus")
	city.advance_to(START + HOUR)
	_expect(city.population == initial + 1_000, "Un surplus et des réserves suffisantes attirent un habitant")
	city.advance_to(START + 7 * 24 * HOUR)
	_expect(city.population == city.housing_capacity(), "La croissance s’arrête au logement disponible")
	var housing: int = city.housing_capacity()
	_expect(city.start_upgrade("academie"), "L’académie peut agrandir le logement")
	city.advance_to(city.jobs["construction"]["end"])
	_expect(city.housing_capacity() > housing, "Un bâtiment agrandi augmente le logement")

	var low_stock = CityFixture.established(START)
	low_stock.resources["vivres"] = 0.0
	low_stock.advance_to(START + HOUR)
	_expect(low_stock.population == initial, "Un surplus sans réserve suffisante ne suffit pas pour grandir")


func _check_hunger() -> void:
	var city = CityFixture.established(START)
	var initial: int = city.population
	_expect(city.release_workers("serre", city.worker_slots("serre")), "La serre peut être entièrement libérée")
	city.resources["vivres"] = 16_000.0
	_expect(city.production_rates()["vivres"] == 4_000.0 and city.food_balance_per_hour() == 4_000.0 - initial,
		"Les champs seuls ne suffisent plus après la croissance de la capitale")
	_expect(is_equal_approx(city.food_reserve_hours(), 2.0), "L’autonomie indique le temps avant l’épuisement du stock")
	city.advance_to(START + 8 * HOUR - 1)
	_expect(city.population == initial and city.resources["vivres"] == 0.0, "Une pénurie de moins de six heures ne fait partir personne")
	city.advance_to(START + 8 * HOUR)
	_expect(city.population == initial - 1_000, "Six heures de pénurie déclenchent un premier départ")
	city.advance_to(START + 7 * 24 * HOUR)
	_expect(city.population == 4_000 and city.free_workers() == 0, "Les départs cessent lorsque les champs suffisent à la population")

	var recovery = CityFixture.established(START)
	recovery.resources["vivres"] = 0.0
	var slots: int = recovery.worker_slots("serre")
	recovery.release_workers("serre", slots)
	recovery.advance_to(START + 5 * HOUR)
	recovery.assign_workers("serre", slots)
	recovery.advance_to(recovery.now + HOUR)
	recovery.release_workers("serre", slots)
	recovery.advance_to(recovery.now + 6 * HOUR)
	_expect(recovery.population == initial, "Le retour des vivres interrompt le décompte de la pénurie")


func _check_workers() -> void:
	var city = CityFixture.established(START)
	_expect(city.production_rates()["bois"] == 78.0 and city.production_rates()["herbes"] == 58.0 and city.production_rates()["cristaux"] == 12.0, "La main-d’œuvre de départ préserve les rendements de fondation")
	_expect(city.release_workers("serre", 1_000), "Un poste de destination peut être libéré")
	var before: Dictionary = city.production_rates()
	var free: int = city.free_workers()
	_expect(city.release_workers("futaie", 1_000) and city.assign_workers("serre", 1_000), "Un habitant peut changer de bâtiment")
	var after: Dictionary = city.production_rates()
	_expect(after["bois"] < before["bois"] and after["herbes"] > before["herbes"] and after["vivres"] > before["vivres"], "Le déplacement change les rendements des deux bâtiments")
	_expect(city.free_workers() == free, "Un déplacement conserve le nombre d’habitants libres")
	_expect(not city.assign_workers("serre", 1_000) and not city.assign_workers("clos", 1_000) and not city.release_workers("futaie", 2_000), "Les postes inexistants et les quantités excessives sont refusés")

	var staffed: Dictionary = city.snapshot()
	staffed["population"] = 6_000
	staffed["levels"]["futaie"] = 2
	var crowded = CityFixture.established(START)
	_expect(crowded.restore(staffed) and crowded.free_workers() == 1_000, "Une cité peut avoir plus de postes ouverts que d’habitants")
	var assignments: Dictionary = crowded.worker_assignments()
	_expect(not crowded.assign_workers("futaie", 2_000) and crowded.worker_assignments() == assignments, "Une affectation dépassant les habitants libres est refusée en entier")
	_expect(crowded.assign_workers("futaie", 1_000) and crowded.free_workers() == 0, "Le dernier habitant libre ne peut occuper qu’un poste")
	assignments = crowded.worker_assignments()
	assignments["futaie"] = 99
	_expect(crowded.worker_assignments()["futaie"] == 2_000, "La lecture des affectations ne permet pas de modifier les postes")
	var wood_per_hour: float = crowded.production_rates()["bois"]
	for resource: String in crowded.upgrade_cost("futaie"):
		crowded.resources[resource] = crowded.upgrade_cost("futaie")[resource]
	_expect(crowded.start_upgrade("futaie"), "Une cité aux effectifs complets peut améliorer un bâtiment")
	crowded.advance_to(crowded.jobs["construction"]["end"])
	_expect(crowded.worker_assignments()["futaie"] == 2_000 and crowded.production_rates()["bois"] > wood_per_hour,
		"Grâce au niveau supérieur, les mêmes ouvriers produisent davantage")


func _check_fractional_food() -> void:
	var city := CityFixture.established(START)
	city.population = city.housing_capacity()
	var saved := city.snapshot()
	# Le bonus de 6 % s'applique aux 18 000 repas produits par la serre.
	saved["acquired_technologies"] = ["sylviculture", "greffes_lunaires", "taille_de_carriere",
		"distillation_des_prismes", "registres_de_foire", "chartes_des_bourgs", "ateliers_de_la_vallee",
		"greniers_de_relais"]
	_expect(city.restore(saved), "I05 · la cité possède le bonus de vivres des greniers")
	var initial: float = city.resources["vivres"]
	var advertised := city.food_balance_per_hour()
	_expect(is_equal_approx(advertised, 23_080.0 - city.population), "I05 · le bonus de la serre ne multiplie pas les 4 000 repas des champs")
	city.advance_to(START + HOUR)
	_expect(is_equal_approx(city.resources["vivres"] - initial, advertised),
		"I05 · le stock gagne le rendement décimal annoncé")


func _check_offline() -> void:
	for shortage in [false, true]:
		var direct = CityFixture.established(START)
		direct.resources["vivres"] = 2_450.0 if shortage else 0.0
		if shortage:
			direct.release_workers("serre", direct.worker_slots("serre"))
		_expect(direct.start_upgrade("academie" if shortage else "serre"), "Un chantier peut modifier la simulation pendant l’absence")
		var stepped = CityFixture.established(START)
		_expect(stepped.restore(direct.snapshot()), "La simulation démarre dans le même état après restauration")
		var finish := START + 3 * 24 * HOUR
		direct.advance_to(finish)
		while stepped.now < finish:
			stepped.advance_to(mini(finish, stepped.now + 317))
		_expect(direct.population == stepped.population and direct.worker_assignments() == stepped.worker_assignments(), "Trois jours simulés d’un coup donnent la même population et les mêmes postes")
		_expect(direct.levels == stepped.levels and direct.rivals == stepped.rivals, "Les chantiers et les rangs des rivaux évoluent aux mêmes dates")
		for resource in direct.resources:
			_expect(is_equal_approx(direct.resources[resource], stepped.resources[resource]), "Le stock de %s est équivalent après trois jours" % resource)
		_expect(direct.snapshot()["population_progress"] == stepped.snapshot()["population_progress"], "La progression vers le prochain palier est identique")

	var hungry = CityFixture.established(START)
	hungry.resources["vivres"] = 0.0
	hungry.release_workers("serre", hungry.worker_slots("serre"))
	hungry.advance_to(START + 5 * HOUR)
	var reopened = World.new(START)
	_expect(reopened.restore(JSON.parse_string(JSON.stringify(hungry.snapshot()))), "Une pénurie en cours survit à la sérialisation")
	reopened.advance_to(START + 6 * HOUR)
	_expect(reopened.population == hungry.population - 1_000, "Le temps de pénurie reste acquis après chargement")


func _check_legacy_save() -> void:
	var city = CityFixture.established(START)
	var legacy: Dictionary = city.snapshot()
	for key in ["population", "worker_assignments", "population_progress"]:
		legacy.erase(key)
	legacy["resources"].erase("vivres")
	legacy["levels"]["futaie"] = 3
	legacy["lots"]["clos"] = "jardin"
	legacy["lot_levels"]["clos"] = 2
	var folder := "user://population-test-%s" % Time.get_ticks_usec()
	var path := folder.path_join("a.json")
	DirAccess.make_dir_recursive_absolute(folder)
	var file := FileAccess.open(path, FileAccess.WRITE)
	_expect(file != null, "La sauvegarde d’origine peut être écrite")
	if file == null:
		DirAccess.remove_absolute(folder)
		return
	file.store_string(JSON.stringify({"version": 1, "revision": 1, "world": legacy}))
	file.close()
	var loaded = Store.new(folder).load_world(START)
	var rates: Dictionary = loaded.production_rates()
	_expect(loaded.population >= World.new(START).population and loaded.population <= loaded.housing_capacity() and loaded.resources["vivres"] > 0.0, "Une ancienne cité reçoit une population logée et des réserves")
	_expect(is_equal_approx(rates["bois"], 78.0 * pow(3.0, 0.9)) and is_equal_approx(rates["herbes"], 58.0 + 32.0 * pow(2.0, 0.9)), "Les producteurs historiques restent pleinement occupés, parcelles comprises")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(folder)


func _check_capital_fields_reload() -> void:
	var saved := World.new(START).snapshot()
	saved["resources"]["vivres"] = 315.5
	var loaded := World.new(START + HOUR)
	_expect(loaded.restore(JSON.parse_string(JSON.stringify(saved))), "Une sauvegarde sans état des champs se charge")
	_expect(loaded.now == START and loaded.resources["vivres"] == 315.5
		and loaded.lots == saved["lots"], "Le chargement garde le stock et les parcelles")
	loaded.advance_to(START + HOUR)
	_expect(loaded.resources["vivres"] == 315.5 and loaded.food_balance_per_hour() == 0.0,
		"Les champs prennent effet au premier calcul après chargement, sans crédit ponctuel")


func _check_demo_city() -> void:
	var city := CityDemo.create_world(START)
	_expect(city.resources.get("vivres", 0.0) > 0.0, "La ville de démonstration reçoit des vivres")
	var food_before := float(city.resources["vivres"])
	var full_wood_rate := 78.0 * pow(3.0, 0.9) + 52.0 * pow(2.0, 0.9)
	_expect(is_equal_approx(city.production_rates()["bois"], full_wood_rate), "La futaie et la scierie de démonstration démarrent à plein effectif")
	city.advance_to(START + HOUR)
	_expect(city.resources["vivres"] > food_before, "La ville de démonstration peut aussi simuler une heure de production")


func _check_population_migration() -> void:
	var legacy := World.new(START).snapshot()
	legacy["population"] = 4
	legacy["levels"]["serre"] = 1
	legacy["worker_assignments"] = {"serre": 2}
	legacy["resources"]["vivres"] = 27.125
	legacy["population_progress"] = 3_900
	legacy["strategy"]["story_quests"] = {"effects": [
		{"kind": "growth", "percent": -10, "from": START - 3_900, "until": START + HOUR}]}
	legacy["strategy"]["units"] = {"garde": 5}
	var folder := "user://population-migration-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var file := FileAccess.open(folder.path_join("a.json"), FileAccess.WRITE)
	_expect(file != null, "Une sauvegarde v1 peuplée peut être écrite")
	if file == null:
		DirAccess.remove_absolute(folder)
		return
	file.store_string(JSON.stringify({"version": 1, "revision": 1, "world": legacy}))
	file.close()
	var store := Store.new(folder)
	var city: World = store.load_world(START)
	_expect(city.population == 4_000 and city.worker_assignments() == {"serre": 2_000}
		and city.resources["vivres"] == 27_125.0 and city.resources["bois"] == legacy["resources"]["bois"],
		"La reprise multiplie seulement les habitants, les postes et les repas")
	_expect(city.snapshot()["population_progress"] == 3_900
		and city.strategy_data.get("units", {}).get("garde") == 50,
		"Le temps de croissance acquis est conservé ; les 5 gardes deviennent 50 soldats (armées de masse, P2)")
	city.advance_to(START + 99)
	_expect(city.population == 4_000, "Le palier de croissance attend sa dernière seconde après migration")
	city.advance_to(START + 100)
	_expect(city.population == 5_000 and store.save(city), "La reprise atteint le palier à l’échéance et enregistre la version courante")
	var reopened: World = Store.new(folder).load_world(START + 100)
	_expect(reopened.population == city.population and reopened.resources == city.resources,
		"La version courante ne convertit pas une deuxième fois les effectifs et les stocks")
	for slot in ["a.json", "b.json"]:
		DirAccess.remove_absolute(folder.path_join(slot))
	DirAccess.remove_absolute(folder)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)
