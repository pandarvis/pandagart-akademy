extends "res://tests/support/muted_scene_tree.gd"

const World = preload("res://scripts/world.gd")
const Audit = preload("res://tools/economy_audit.gd")
const Territory = preload("res://scripts/territory.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const Perfect = preload("res://tools/perfect_player_audit.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const Format = preload("res://scripts/ui_format.gd")
const CityFixture = preload("res://tests/support/city_fixture.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Gallery = preload("res://scripts/hero_gallery.gd")
const Quick = preload("res://tests/support/first_minutes.gd")
const FirstSteps = preload("res://scripts/first_steps.gd")
const GeographyAudit = preload("res://tools/playtest/geography_audit.gd")
const Map = preload("res://scripts/territory_map.gd")
const Progress = preload("res://scripts/hero_progress.gd")
const Commerce = preload("res://scripts/commerce.gd")
const DAY := 86_400
const HOUR := 3600
## Armées de masse (P2) : la troupe des Lanternes compte 120 éclaireurs (douze avant).
const SCOUT_TROOP := 12 * Strategy.ArmyUnits.COMPANY
var failures := 0


func _initialize() -> void:
	_check_first_minutes()
	_check_construction_curve()
	_check_storage()
	_check_fortifications()
	_check_commerce()
	_check_forest_wins()
	_check_expedition_recharge()
	_check_convalescence()
	_check_clock()
	_check_playthroughs()
	_check_perfect_playthroughs()
	_check_hero_worth()
	_check_hero_levels_worth()
	_check_hero_training()
	_check_hero_saves()
	_check_map_geographies()
	if failures == 0:
		print("OK — premières minutes, plancher de durée, routes commerciales, expéditions, progression jusqu’à J120, forge et poids des héros")
	quit(failures)


func _check_construction_curve() -> void:
	var city := World.new(Audit.START)
	_expect(city.upgrade_duration("academie") <= 5 * 60, "Le premier chantier de l’académie dure quelques minutes")
	var floor := Perfect.construction_floor()
	_expect(World.UPGRADE_TIME_FACTORS.slice(0, 2) == [1, 72] and World.UPGRADE_TIME_FACTORS[2] > 420
		and World.UPGRADE_TIME_FACTORS[3] > 1340 and floor["relaxed"] >= 32 * DAY and floor["relaxed"] <= 36 * DAY
		and floor["precedence"] >= floor["relaxed"],
		"Même les constructions et améliorations financées d’avance avec une bibliothèque fictive exigent trente jours")
	for resource: String in city.resources:
		city.resources[resource] = city.storage_capacity(resource)
	_expect(city.start_upgrade("academie"), "Une académie financée peut démarrer")
	var before := city.resources.duplicate()
	var jobs := city.jobs.duplicate(true)
	_expect(not city.start_upgrade("futaie") and not city.build_on("clos", "scierie")
		and city.resources == before and city.jobs == jobs,
		"Un deuxième chantier pourtant financé est refusé sans débit")
	var restored := World.new(city.now)
	_expect(restored.restore(city.snapshot()), "La file unique se recharge")
	var due: int = jobs["construction"]["end"]
	restored.advance_to(due - 1)
	_expect(restored.jobs == jobs and restored.building_level("academie") == 1, "Le chantier attend son échéance")
	restored.advance_to(due + DAY)
	_expect(restored.jobs.is_empty() and restored.building_level("academie") == 2, "Le rattrapage termine le chantier une fois")
	_check_construction_capacity()


func _check_construction_capacity() -> void:
	var city := World.new(Audit.START)
	city.lots = Audit.LOT_PLAN.duplicate()
	var sites := World.BUILDINGS.keys() + World.LOTS.keys()
	for site: String in World.BUILDINGS:
		city.levels[site] = 4
	for site: String in World.LOTS:
		city.lot_levels[site] = 4
	_expect(_fits_storage(city, city.upgrade_cost("academie")), "L’académie 5 est finançable avec les réserves de niveau 4")
	city.levels["academie"] = 5
	for site: String in sites:
		if site != "academie":
			_expect(_fits_storage(city, city.upgrade_cost(site)), "L’amélioration finale de %s tient dans les réserves" % site)
	for resource: String in city.resources:
		city.resources[resource] = city.storage_capacity(resource)
	_expect(not city.start_upgrade("academie"), "Le niveau maximal est appliqué même si le chantier serait finançable")


func _fits_storage(city: World, price: Dictionary) -> bool:
	return price.keys().all(func(good: String) -> bool: return price[good] <= city.storage_capacity(good))


func _check_storage() -> void:
	var city := CityFixture.established(Audit.START)
	var capacity := city.storage_capacity("bois")
	var saved := city.snapshot()
	var savings := capacity + 12.5
	saved["resources"]["bois"] = savings
	_expect(city.restore(saved) and city.resources["bois"] == savings, "La sauvegarde garde son stock au-dessus du plafond")
	city.advance_to(Audit.START + DAY)
	_expect(city.resources["bois"] == savings, "Un stock au-dessus du plafond ne perd rien pendant la production")
	city.spend({"bois": 100})
	city.advance_to(Audit.START + 2 * DAY)
	_expect(city.resources["bois"] == capacity, "Après la dépense, la production remplit la réserve jusqu’au plafond")
	_expect(city.start_upgrade("academie"), "Le plafond peut changer pendant une absence")
	var stepped := World.new(city.now)
	_expect(stepped.restore(city.snapshot()), "Le chantier qui agrandit la réserve peut être rechargé")
	var due: int = city.jobs["construction"]["end"]
	city.advance_to(due + DAY)
	stepped.advance_to(due)
	stepped.advance_to(due + DAY)
	_expect(city.resources == stepped.resources and city.storage_capacity("bois") > capacity,
		"Le chantier agrandit la réserve à la même seconde en ligne et hors ligne")


func _check_playthroughs() -> void:
	var model := Audit.simulate(Audit.VISITS, [30, 60, 90, 120])
	var active := Audit.simulate(Audit.ACTIVE_VISITS, [30, 60, 90, 120])
	print("Capitale complète · 4 visites/jour J%.2f · 6 visites/jour J%.2f" % [
		float(model["maximum"]) / DAY, float(active["maximum"]) / DAY])
	_expect(model["maximum"] >= 35 * DAY and model["maximum"] <= 60 * DAY,
		"Quatre visites par jour terminent la capitale entre J35 et J60")
	_expect(active["maximum"] >= 35 * DAY and active["maximum"] <= 60 * DAY
		and active["samples"][0]["max_buildings"] < 15,
		"Six visites par jour laissent la capitale inachevée à J30 et la terminent entre J35 et J60")
	var day_30: Dictionary = model["samples"][0]
	var day_60: Dictionary = model["samples"][1]
	var day_90: Dictionary = model["samples"][2]
	var day_120: Dictionary = model["samples"][3]
	var share_30: float = day_30["research_share"]
	var share_60: float = day_60["research_share"]
	_expect(share_30 >= 0.55 and share_30 <= 0.70, "Environ 60 % des recherches sont acquises à J30")
	_expect(share_60 >= 0.80 and share_60 <= 0.90, "Environ 85 % des recherches sont acquises à J60")
	_expect(day_90["research_share"] < 1.0 and day_120["technologies"].size() == Tech.TECHNOLOGIES.size(),
		"Les dernières recherches se terminent entre J90 et J120")
	var first_weapon: int = model["first_weapon"]
	var first_artifact: int = model["first_artifact"]
	# Sans vente de surplus (marché retiré le 2026-12-06), le bois n’a plus de débouché : ses ouvriers passent
	# plus tôt à l’ambre et le Prisme arrive vers J8 au lieu de J16 (docs/equilibrage.md, « Commerce »).
	_expect(first_weapon >= 7 * DAY and first_weapon < 17 * DAY, "La première arme est forgée vers J7–J16")
	_expect(first_artifact >= 20 * DAY and first_artifact < 26 * DAY, "Le premier artefact est forgé vers J20–J25")
	_expect(day_30["weapons"].get("arcaniste") == Audit.FIRST_WEAPON and day_30["artifact"] == Audit.FIRST_ARTIFACT,
		"La cité équipe sa première arme et son premier artefact")
	_expect(day_60["forged"].size() > day_30["forged"].size() and day_90["forged"].size() > day_60["forged"].size()
		and day_120["forged"].size() > day_90["forged"].size(), "La forge s’enrichit après chaque relevé de J30 à J120")
	var storage := World.new(Audit.START)
	storage.levels["academie"] = World.MAX_BUILDING_LEVEL
	for sample: Dictionary in [day_30, day_60, day_90, day_120]:
		for resource: String in sample["essences"]:
			_expect(sample["essences"][resource] < storage.storage_capacity(resource) * 0.6,
				"%s reste sous 60 %% de la réserve à J%d" % [resource, sample["day"]])
	for result: Dictionary in [model, active]:
		# La capacité d’influence borne le territoire : une fois pleine, la cité attend des
		# habitants au lieu de rattacher sans fin. Ces attentes sont rapportées, pas bornées.
		print("Attente sans action utile · hors influence pleine %.1f h · influence pleine comprise %.1f h" % [
			float(result["idle_bound"]) / Audit.HOUR, float(result["idle_overall"]) / Audit.HOUR])
		_expect(result["idle_bound"] < 8 * Audit.HOUR,
			"Hors influence pleine, une action utile est accessible en moins de huit heures sur J0–J120")
		_expect(result["min_food"] > 0.0 and result["departures"] == 0 and result["bourg_shortages"] == 0,
			"Les habitants de la capitale et des bourgs disposent toujours de vivres")
		for resource: String in result["spent"]:
			_expect(result["samples"][1]["spent"][resource] > 0.0, "%s finance au moins une action avant J60" % resource)
			_expect(result["spent"][resource] > result["samples"][1]["spent"][resource],
				"%s finance encore une action après J60" % resource)
		var deposits: Dictionary = result["samples"].back()["deposit_rates"]
		_expect(deposits["pierre"] > 0, "Les chantiers de carte alimentent aussi le stock de pierre")


func _check_fortifications() -> void:
	var materials := {"fortin": ["fer", "givre_de_scories"], "guet": ["ambre_de_lisiere", "foudre_de_veine"]}
	for kind: String in materials:
		var city := CityFixture.established(Audit.START)
		city.levels["academie"] = 5
		var atlas := Territory.map_state(city)
		var site := "1:-1"
		atlas["tiles"][site] = {"city": "0:0", "building": kind, "level": 4}
		var price := Territory.building_price(city, "upgrade", site)
		var before := city.resources.duplicate()
		var refusal := Territory.perform(city, ["upgrade", site])
		_expect(not refusal["ok"] and city.resources == before, "Un ouvrage sans matériaux ne débite rien")
		for resource: String in materials[kind]:
			_expect(price.get(resource, 0) > 0 and city.resource_name(resource) in refusal["message"],
				"%s est requis et signalé avant l’amélioration du %s" % [resource, kind])
		for resource: String in price:
			city.resources[resource] = price[resource]
		_expect(Territory.perform(city, ["upgrade", site])["ok"], "Le chantier rare démarre dès qu’il est financé")
		for resource: String in price:
			_expect(city.resources[resource] == 0, "%s est débité au départ du chantier" % resource)


## Routes commerciales (commerce.gd, docs/equilibrage.md « Commerce ») : une route courte vers son propre
## marché rapporte peu, une longue route vers une cité bot rapporte bien plus par heure même après le
## risque, et une escorte de gardes suffit à repousser les pillards qui la guettent.
func _check_commerce() -> void:
	var city := World.new(Audit.START)
	Strategy.ensure(city)
	var atlas := Territory.map_state(city)
	city.lots["porte"] = "marche"
	city.lot_levels["porte"] = 1
	atlas["tiles"]["-1:2"] = {"city": "0:0", "building": "marche", "level": 1}
	var short := Commerce.estimate(atlas, "1", "-1:2", city.now)
	var long := Commerce.estimate(atlas, "1", "-12:10", city.now)
	print("Commerce · route courte %.1f écus/h · Haut-Regain %.1f écus/h brut, %.1f après risque (%d %%)" % [
		short["gain_per_hour"], long["gain_per_hour"], long["expected_per_hour"], roundi(long["risk"]["total"] * 100)])
	_expect(short["gain_per_hour"] >= 3.0 and short["gain_per_hour"] <= 12.0, "Une route courte interne rapporte quelques écus par heure")
	_expect(long["gain_per_hour"] >= 3.0 * short["gain_per_hour"] and long["expected_per_hour"] > 2.0 * short["gain_per_hour"],
		"Une longue route vers une cité bot rapporte bien plus par heure, même après le risque")
	_expect(float(long["risk"]["total"]) > float(short["risk"]["total"]) and float(long["risk"]["total"]) <= Commerce.BANDIT_MAX,
		"La longue route est plus exposée, sans que les pillards la rendent inutile")
	_expect(Commerce.capacity(atlas, "1", city) == 2, "Halles I et marché de case I tiennent deux routes")
	city.lot_levels["porte"] = World.MAX_BUILDING_LEVEL
	atlas["tiles"]["-1:2"]["level"] = World.MAX_BUILDING_LEVEL
	_expect(Commerce.capacity(atlas, "1", city) == 10, "Deux marchés au niveau V tiennent dix routes")
	# Coût de l’escorte : cent vingt gardes (une douzaine avant les armées de masse) repoussent la bande
	# qui guette Haut-Regain.
	var raiders := Commerce.bandit_force(float(long["risk"]["exposure"]))
	var fight := Commerce._defend({"escort": {"garde": 120}}, city, raiders, "plaine")
	_expect(fight["saved"], "Cent vingt gardes défendent la caravane de Haut-Regain contre %s" % raiders)


## Armées de masse (P2) : 120 éclaireurs (douze avant) ; chaque recrue est un habitant qui s’engage et
## chaque blessé rentré redevient habitant, dans la limite des logements.
func _check_forest_wins() -> void:
	var city := _combat_city()
	var people := city.population
	var wounds := 0
	var recruits := 0
	for index in 12:
		var order := Strategy.start_battle(city, "foret", {"eclaireur": SCOUT_TROOP})
		_expect(order["ok"], "Le départ %d reste possible" % (index + 1))
		if not order["ok"]:
			return
		Actions.advance(city, city.now + 180)
		var battle := Strategy.battle(city)
		var report: Dictionary = battle.get("report", {})
		if report.is_empty():
			_expect(false, "La bataille des Lanternes est terminée")
			return
		wounds += int(report["forces"]["attacker"]["wounded"])
		_expect(report["winner"] == "attacker" and city.population <= city.housing_capacity(),
			"La victoire %d respecte le logement" % (index + 1))
		_expect(battle["reward"].is_empty() == (index >= 8), "Seuls les huit premiers départs donnent du butin")
		Strategy.close_battle(city)
		while int(Strategy.army(city)["eclaireur"]) < SCOUT_TROOP:
			var missing := mini(SCOUT_TROOP - int(Strategy.army(city)["eclaireur"]),
				int(Strategy.unit_status(city, "eclaireur")["max_train"]))
			var training := Strategy.train_units(city, "eclaireur", missing)
			_expect(training["ok"], "Les blessés sont remplacés")
			if not training["ok"]:
				return
			recruits += missing
			Actions.advance(city, int(training["due_at"]))
	var waiting := int(city.strategy_data.get("convalescence", {}).get("count", 0))
	_expect(wounds > 0 and waiting > 0 and city.population <= city.housing_capacity()
		and city.population - people + recruits + waiting == wounds,
		"Les blessés occupent les logements libres, les autres attendent en convalescence (%d blessés, %d en attente)" % [wounds, waiting])
	_expect(city.chronicle.any(func(entry: Dictionary) -> bool: return "blessés en convalescence" in entry["detail"]),
		"La chronique annonce les blessés en convalescence")
	_expect(Format.cost(city.expedition_reward("foret")).begins_with("Les repaires se sont vidés. Prochain butin dans "),
		"Le motif et le délai sont visibles avant le départ")


func _combat_city() -> World:
	var city := World.new(Audit.START)
	Actions.advance(city, Audit.START + 2 * HOUR)
	city.population = city.housing_capacity() - 2
	for site: String in city.worker_assignments():
		city.release_workers(site, city.worker_assignments()[site])
	city.resources["bois"] = 500.0
	city.resources["herbes"] = 500.0
	city.pledge("cendres")
	city.strategy_data["heroes"]["flamme"] = true
	city.strategy_data["selected_hero"] = "flamme"
	city.strategy_data["units"]["eclaireur"] = SCOUT_TROOP
	return city


func _check_expedition_recharge() -> void:
	var city := _combat_city()
	var first := city.now
	var herbs: float = city.resources["herbes"]
	city.resources["herbes"] = 0.0
	_expect(not Strategy.start_battle(city, "foret", {"eclaireur": SCOUT_TROOP})["ok"]
		and not city.strategy_data.has("expedition_credits"), "Un ordre refusé ne réserve aucun crédit")
	city.resources["herbes"] = herbs
	for index in 8:
		_expect(Strategy.start_battle(city, "foret", {"eclaireur": SCOUT_TROOP})["ok"], "Un crédit est réservé au départ")
		Actions.advance(city, city.now + 180)
		Strategy.close_battle(city)
		city.strategy_data["units"]["eclaireur"] = SCOUT_TROOP
	var saved := World.new(first)
	_expect(saved.restore(JSON.parse_string(JSON.stringify(city.snapshot()))), "Le seau vide survit à la sauvegarde")
	Actions.advance(saved, first + 3 * HOUR - 1)
	_expect("Prochain butin dans 1 s" in Format.cost(saved.expedition_reward("foret")), "Pas de recharge une seconde trop tôt")
	var boundary := World.new(saved.now)
	_expect(boundary.restore(saved.snapshot()), "L’échéance est conservée à une seconde du retour du butin")
	Actions.advance(boundary, first + 3 * HOUR)
	_expect(boundary.strategy_data.get("expedition_credits") == {"count": 1, "next_at": first + 6 * HOUR},
		"Un seul crédit revient à la première échéance, puis la recharge continue")
	_expect(Strategy.start_battle(saved, "foret", {"eclaireur": SCOUT_TROOP})["ok"], "Un départ sans crédit peut traverser l’échéance")
	var en_route := World.new(saved.now)
	_expect(en_route.restore(JSON.parse_string(JSON.stringify(saved.snapshot()))), "Le départ sans crédit est sauvegardé")
	Actions.advance(en_route, first + 3 * HOUR + 180)
	_expect(Strategy.battle(en_route).get("reward", {}).is_empty()
		and en_route.expedition_reward("foret").has("cristaux"), "Le crédit rechargé reste disponible pour le prochain départ")
	Strategy.close_battle(en_route)
	en_route.strategy_data["units"]["eclaireur"] = 1
	_expect(Strategy.start_battle(en_route, "foret", {"eclaireur": 1})["ok"], "La défaite réserve le crédit avant de le rendre")
	var failing := World.new(en_route.now)
	_expect(failing.restore(JSON.parse_string(JSON.stringify(en_route.snapshot()))), "La réservation est sauvegardée en cours de combat")
	Actions.advance(failing, failing.now + HOUR)
	_expect(Strategy.battle(failing).get("report", {}).get("winner") == "defender"
		and failing.expedition_reward("foret").has("cristaux"), "Une défaite après rechargement restitue le crédit")
	var stepped := World.new(city.now)
	_expect(stepped.restore(city.snapshot()), "Le rattrapage part du même seau")
	var target := first + 72 * HOUR
	Actions.advance(city, target)
	while stepped.now < target:
		Actions.advance(stepped, mini(target, stepped.now + HOUR))
	var bucket: Dictionary = city.strategy_data.get("expedition_credits", {})
	_expect(bucket.get("count") == 8 and bucket.get("next_at") == 0
		and bucket == stepped.strategy_data.get("expedition_credits"), "Le rattrapage recharge exactement huit crédits")
	Actions.advance(city, target - DAY)
	_expect(city.now == target and bucket == city.strategy_data.get("expedition_credits"), "Une date passée ne modifie pas le seau")


func _check_convalescence() -> void:
	var city := _combat_city()
	# Sans soldats à nourrir (P2 : deux repas par heure), le compte des repas reste celui des habitants.
	city.strategy_data["units"]["eclaireur"] = 0
	city.population = city.housing_capacity()
	city.receive_wounded(3)
	var saved := World.new(city.now)
	_expect(saved.restore(JSON.parse_string(JSON.stringify(city.snapshot()))), "La convalescence est sauvegardée")
	saved.population -= 2
	saved.resources["vivres"] = 0.0
	saved.advance_to(city.now + HOUR)
	_expect(saved.population == city.population - 2, "Un logement sans vivres reste vacant")
	saved.resources["vivres"] = saved.population - World.CAPITAL_FIELDS_FOOD_PER_HOUR + 1.5
	saved.advance_to(city.now + 2 * HOUR - 1)
	_expect(saved.population == city.population - 2, "Les blessés attendent l’échéance horaire")
	saved.advance_to(city.now + 2 * HOUR)
	_expect(saved.population == city.population - 1 and is_equal_approx(saved.resources["vivres"], 0.5)
		and int(saved.strategy_data.get("convalescence", {}).get("count", 0)) == 2,
		"L’admission horaire consomme un vivre par blessé")


func _check_clock() -> void:
	_expect(not Perfect._probe_offline().is_empty(),
		"Un saut de 72 h et les étapes horaires concordent, même après une tentative de remonter le temps")


func _check_perfect_playthroughs() -> void:
	var research_seconds := 0
	for technology: Dictionary in Tech.TECHNOLOGIES.values():
		research_seconds += int(technology["duration"])
	_expect(research_seconds >= 30 * DAY,
		"La file unique des recherches requises par le Grand Maître impose au moins trente jours.")
	var scenarios := {"combat-sans-carte": "librairie", "duo-combat-sans-carte": "ouverture",
		"marche-combat-sans-carte": "librairie"}
	var expected := (World.BUILDINGS.size() + World.LOTS.size()) * World.MAX_BUILDING_LEVEL - 1
	for scenario: String in scenarios:
		var run := Perfect.simulate(scenario, scenarios[scenario])
		print("Capitale complète · %s J%.2f" % [scenario, float(run["maximum"]) / DAY])
		_expect(run["events"].size() == expected and run["final"]["levels"][World.MAX_BUILDING_LEVEL] == 15,
			"%s termine les quinze bâtiments après les %s chantiers" % [scenario, expected])
		_expect(run["maximum"] >= 30 * DAY and run["slot_seconds"] == run["work"] + run["idle"],
			"%s termine après trente jours, selon les durées des chantiers et l’inactivité" % scenario)
		if scenario.begins_with("duo"):
			_expect(run["caravans"] > 0, "Le duo utilise les caravanes entre cités")
		if scenario.begins_with("marche"):
			_expect(run["routes"] > 0, "Le parcours marchand ouvre des routes commerciales")



# Un héros vaut 20 à 40 % d’effectifs en plus, à toute taille d’armée : 5 combattants menés battent 6,
# 20 battent 24 sans battre 28, 80 battent 96 sans battre 112. Chaque héros est mesuré avec des gardes
# et avec sa troupe de prédilection de sa faction, en attaque comme en défense.
func _check_hero_worth() -> void:
	for role: String in ["attacker", "defender"]:
		_expect(not _led_wins("garde", 5, "", 6, role) and not _led_wins("garde", 20, "", 21, role),
			"Sans héros, des gardes ne battent pas une troupe plus nombreuse · " + role)
	for id: String in Strategy.HEROES:
		var troops := ["garde"]
		var favorite := Gallery.favorite_unit(id)
		_expect(not favorite.is_empty() and Catalog.UNITS[favorite]["faction"] == Catalog.HEROES[id]["faction"],
			"%s a une troupe de prédilection dans sa faction" % id)
		if favorite != "garde":
			troops.append(favorite)
		for unit: String in troops:
			for role: String in ["attacker", "defender"]:
				var place := "%s · %s · %s" % [id, unit, role]
				_expect(_led_wins(unit, 5, id, 6, role), "5 combattants menés battent 6 combattants · " + place)
				_expect(_led_wins(unit, 20, id, 24, role) and not _led_wins(unit, 20, id, 28, role),
					"20 combattants menés battent 24 combattants, pas 28 · " + place)
				_expect(_led_wins(unit, 80, id, 96, role) and not _led_wins(unit, 80, id, 112, role),
					"80 combattants menés battent 96 combattants, pas 112 · " + place)


## Niveaux des héros (règles du 2026-12-05) : l’apport grandit à chaque rang, jusqu’à environ +45 %
## d’effectifs au niveau 20, sans jamais dépasser +50 % (80 menés ne battent pas 121), avec les gardes
## comme avec la troupe de prédilection, en attaque comme en défense.
func _check_hero_levels_worth() -> void:
	var total := 0.0
	for id: String in Strategy.HEROES:
		var troops := ["garde"]
		var favorite := Gallery.favorite_unit(id)
		if favorite != "garde":
			troops.append(favorite)
		for unit: String in troops:
			for role: String in ["attacker", "defender"]:
				var place := "%s · %s · %s" % [id, unit, role]
				_expect(not _led_wins(unit, 20, id, 31, role, Progress.MAX_LEVEL)
					and not _led_wins(unit, 80, id, 121, role, Progress.MAX_LEVEL),
					"Niveau 20 · l’apport du héros reste sous +50 % d’effectifs · " + place)
				_expect(_led_wins(unit, 80, id, 104, role, Progress.MAX_LEVEL),
					"Niveau 20 · 80 combattants menés battent au moins 104 combattants (+30 %) · " + place)
		var previous := 0
		for level: int in [1, 5, 10, 15, 20]:
			var beaten := Gallery.worth(id, "garde", 80, level)
			_expect(beaten >= previous, "%s · l’apport ne recule jamais d’un rang à l’autre (niveau %d)" % [id, level])
			previous = beaten
		_expect(Gallery.worth(id, "garde", 80, Progress.MAX_LEVEL) >= Gallery.worth(id, "garde", 80, 1) + 8,
			"%s · au niveau 20, 80 gardes menés battent au moins 8 gardes de plus qu’au niveau 1" % id)
		total += Gallery.worth(id, "garde", 80, Progress.MAX_LEVEL)
	var average := 100.0 * (total / Strategy.HEROES.size() - 80.0) / 80.0
	_expect(average >= 40.0 and average <= 50.0,
		"Niveau 20 · avec des gardes, l’apport moyen des héros est d’environ +45 %% (mesuré %+.0f %%)" % average)


func _led_wins(unit: String, count: int, hero: String, opponents: int, role: String, level := 1) -> bool:
	var led := {"units": {unit: count}, "context": {"hero": hero, "hero_level": level}}
	var plain := {"units": {unit: opponents}}
	var state: Dictionary = Battle.begin(led, plain) if role == "attacker" else Battle.begin(plain, led)
	Battle.advance(state, DAY)
	return state["winner"] == role


# Formation en heures selon le niveau requis ; la bibliothèque accélère toujours.
func _check_hero_training() -> void:
	var hours := {1: 2, 2: 4, 3: 8, 4: 12}
	var city := World.new(Audit.START)
	Strategy.ensure(city)
	for id: String in Strategy.HEROES:
		var spec: Dictionary = Strategy.HEROES[id]
		if Strategy.joins_by_event(id):
			# Héros d’événement (2026-12-05) : ni formation ni prix, il rejoint l’Académie sur un exploit.
			_expect(not spec.has("seconds") and not spec.has("cost") and not Strategy.hero_status(city, id)["can_train"],
				"%s ne se forme pas : il rejoint l’Académie sur un exploit" % id)
			continue
		_expect(int(spec["seconds"]) == hours[int(spec["level"])] * HOUR,
			"%s se forme en %d h au niveau %d" % [id, hours[int(spec["level"])], spec["level"]])
		_expect(Strategy.hero_status(city, id)["seconds"] == spec["seconds"], "%s · durée sans bibliothèque" % id)
	city.lots["bosquet"] = "bibliotheque"
	city.lot_levels["bosquet"] = 2
	_expect(Strategy.hero_status(city, "flamme")["seconds"] < 2 * HOUR, "La bibliothèque accélère la formation des héros")
	var first: Dictionary = Strategy.HEROES["flamme"]["cost"]
	var guards := Strategy.unit_price("garde", FirstSteps.GUARDS)
	_expect(first.get("bois", 0) >= guards["bois"] and first.get("herbes", 0) >= guards["herbes"],
		"Maëlys, héroïne de niveau I, coûte au moins cinquante gardes (cinq avant les armées de masse)")


# Une sauvegarde d’avant la formation en heures garde ses héros et l’échéance de la formation en cours.
func _check_hero_saves() -> void:
	var city := CityFixture.established(Audit.START)
	Strategy.ensure(city)
	city.strategy_data["heroes"] = {"flamme": true}
	city.strategy_data["selected_hero"] = "flamme"
	city.strategy_data["training"] = [{"kind": "hero", "id": "runes", "quantity": 1,
		"started_at": city.now - 10, "due_at": city.now + 35}]
	var restored := World.new(city.now)
	_expect(restored.restore(JSON.parse_string(JSON.stringify(city.snapshot()))), "L’ancienne sauvegarde se recharge")
	Strategy.ensure(restored)
	_expect(Strategy.hero_status(restored, "flamme")["trained"] and Strategy.selected_hero(restored) == "flamme"
		and Strategy.hero_status(restored, "runes")["due_at"] == city.now + 35,
		"Le héros formé reste à la tête de la troupe et la formation garde son échéance")
	Actions.advance(restored, city.now + 35)
	_expect(Strategy.hero_status(restored, "runes")["trained"], "La formation en cours se termine à son ancienne échéance")

## Carte v2 · lot 6 : délais, chemins et efforts comparés des deux géographies. Les valeurs
## sont celles consignées dans docs/equilibrage.md (section Carte v2) : un changement de
## règle ou de profil doit mettre ce relevé à jour avec la décision correspondante.
func _check_map_geographies() -> void:
	var old := GeographyAudit.audit(Map.HISTORIC)
	var new := GeographyAudit.audit(Map.VALLEY_V2)
	for seat: String in ["1", "2"]:
		var before: Dictionary = old["seats"][seat]
		var after: Dictionary = new["seats"][seat]
		_expect(before["caravan"]["outbound_seconds"] == 104 and after["caravan"]["outbound_seconds"] == 167,
			"Caravane entre joueurs : 104 s en historique, 167 s en vallée v2 (siège %s)" % seat)
		var steps := {}
		for kind: String in after["basin"]:
			steps[kind] = after["basin"][kind]["steps"]
			_expect(after["basin"][kind]["closest_capital"], "Le site %s du siège %s est plus proche de sa capitale" % [kind, seat])
		_expect(steps == {"repaire": 3, "ambre_de_lisiere": 5, "givre_de_scories": 7, "foudre_de_veine": 6},
			"Bassin v2 du siège %s à 3/5/7/6 pas : %s" % [seat, steps])
		_expect(after["march_to_other"]["steps"] == 11 and before["march_to_other"]["hours"] == 5.0,
			"Marche entre sièges : 4 pas et 5 h en historique, 11 pas en vallée v2 (siège %s)" % seat)
		_expect(after["influence"]["capacity"] == before["influence"]["capacity"], "Même influence de départ (siège %s)" % seat)
	_expect(new["seats"]["1"]["march_to_other"]["hours"] == 12.5 and new["seats"]["2"]["march_to_other"]["hours"] == 13.5,
		"Marche v2 : 12 h 30 de Pandagart à Lunargent, 13 h 30 au retour (écart 4)")
	# Écart 2 appliqué : l’effort se mesure depuis la ville qui rattache, plus depuis 0:0.
	var medians := []
	for map: Dictionary in [old, new]:
		for seat: String in ["1", "2"]:
			medians.append(map["seats"][seat]["claims"]["effort"]["median"])
	_expect(medians == [40.0, 40.0, 40.0, 40.0],
		"Effort du premier anneau : 40 pour les deux sièges dans les deux géographies (écart 2 appliqué) : %s" % [medians])
	var wood: Dictionary = new["seats"]["2"]["ordinary"]["bois"]
	var stone: Dictionary = new["seats"]["2"]["ordinary"]["pierre"]
	var iron: Dictionary = new["seats"]["2"]["ordinary"]["fer"]
	# Écart 1, option A appliquée : trois exceptions de terrain autour de Lunargent.
	_expect(wood["steps"] == 1 and stone["steps"] == 1 and iron["steps"] == 2
		and old["seats"]["2"]["ordinary"]["bois"]["steps"] == 1 and new["seats"]["1"]["ordinary"]["bois"]["steps"] == 1
		and new["seats"]["1"]["ordinary"]["fer"]["steps"] == 2,
		"Lunargent v2 : forêt et colline à 1 pas, fer à 2, comme Pandagart (écart 1, option A)")
	_expect(old["bots"]["first_contact"].has("Cendrecime") and new["bots"]["first_contact"].is_empty(),
		"Les cités du jeu touchent un siège en historique, aucune avant J45 en vallée v2 (écart 5)")
	# Expansion modérée (bot_cities.gd) : au rythme d’une Académie V, une à trois essences par cité.
	var held: Array = new["bots"]["checkpoints"][45].values().map(func(row: Dictionary) -> int: return int(row["essences"]))
	_expect(held.size() == 6 and held.all(func(count: int) -> bool: return count >= 1 and count <= 3),
		"Chaque cité du jeu tient une à trois essences à J45 en vallée v2 : %s" % [held])
	_check_v3_fairness()


## Vallée v3 : les deux sièges ont le même accès (berceau en miroir sur trois anneaux,
## sites aux pas du plan 14), et les cités du jeu tiennent toujours leurs essences.
func _check_v3_fairness() -> void:
	var third := GeographyAudit.audit(Map.VALLEY_V3)
	var seats: Array = [third["seats"]["1"], third["seats"]["2"]]
	for seat: Dictionary in seats:
		var steps := {}
		for kind: String in seat["basin"]:
			steps[kind] = seat["basin"][kind]["steps"]
			_expect(seat["basin"][kind]["closest_capital"], "v3 · le site %s de %s est plus proche de sa capitale" % [kind, seat["name"]])
		_expect(steps == {"repaire": 3, "ambre_de_lisiere": 5, "givre_de_scories": 7, "foudre_de_veine": 6},
			"v3 · bassin de %s à 3/5/7/6 pas : %s" % [seat["name"], steps])
		_expect(seat["claims"]["effort"]["median"] == 40.0 and seat["caravan"]["outbound_seconds"] == 167,
			"v3 · %s : premier anneau à 40, caravane à 167 s" % seat["name"])
	for good: String in ["vivres", "bois", "herbes", "pierre", "fer", "cristaux"]:
		var a: Dictionary = seats[0]["ordinary"].get(good, {})
		var b: Dictionary = seats[1]["ordinary"].get(good, {})
		_expect(not a.is_empty() and a.get("steps") == b.get("steps") and a.get("near") == b.get("near"),
			"v3 · %s à la même distance des deux sièges (%s / %s)" % [good, a, b])
	_expect(seats[0]["march_to_other"]["steps"] == 11 and seats[0]["march_to_other"]["hours"] == seats[1]["march_to_other"]["hours"]
		and seats[0]["march_to_other"]["fortified_hours"] == seats[1]["march_to_other"]["fortified_hours"],
		"v3 · la marche entre les deux sièges dure autant dans les deux sens")
	_expect(seats[0]["pillagers"]["terrain"] == seats[1]["pillagers"]["terrain"]
		and seats[0]["influence"]["capacity"] == seats[1]["influence"]["capacity"],
		"v3 · mêmes pillards et même influence de départ pour les deux sièges")
	var held: Array = third["bots"]["checkpoints"][45].values().map(func(row: Dictionary) -> int: return int(row["essences"]))
	_expect(held.size() == 6 and held.all(func(count: int) -> bool: return count >= 1 and count <= 3),
		"v3 · chaque cité du jeu tient une à trois essences à J45 : %s" % [held])


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)


# Partie rapide : un joueur simple atteint l’Académie II en quelques minutes, reçoit
# Maëlys et ses gardes, chasse les pillards au rythme du tutoriel et
# rattache la case libérée. Ensuite, les chantiers s’allongent (heures, puis jours).
func _check_first_minutes() -> void:
	_expect(World.build_duration("futaie") <= 20 and World.build_duration("serre") <= 30,
		"Les premiers chantiers durent quelques dizaines de secondes")
	var city := World.new(Audit.START)
	var marks := Quick.play(city)
	print("Premières minutes · Futaie %s s · Serre %s s · Futaie II %s s · Académie II %s s · Maëlys %s s · pillards %s s · combat %.0f s · case rattachée %s s" % [
		marks.get("futaie_fin"), marks.get("serre_fin"), marks.get("futaie_2_fin"), marks.get("academie_2_fin"),
		marks.get("maelys"), marks.get("pillards"), marks.get("combat_duree", -1.0), marks.get("claimed")])
	_expect(int(marks.get("futaie_fin", 999)) == 5, "Le camp guidé est livré en cinq secondes")
	_expect(int(marks.get("futaie_2_fin", 999)) - int(marks.get("futaie_2_start", 0)) == 5,
		"La première amélioration guidée du camp dure cinq secondes")
	_expect(int(marks.get("academie_2_fin", 9999)) <= 25, "Le parcours guidé atteint l’Académie II en moins de 25 secondes")
	_expect(marks.get("maelys") == marks.get("academie_2_fin") and marks.get("gardes") == FirstSteps.GUARDS
		and marks.get("heros") == FirstSteps.HERO, "Maëlys et cinq gardes rejoignent l’Académie au passage au niveau II")
	_expect(marks.get("pillards") == int(marks.get("maelys", 0)) + FirstSteps.GUIDED_PILLAGERS_DELAY,
		"Les pillards apparaissent deux secondes après Maëlys")
	var fight := float(marks.get("combat_duree", 999.0))
	_expect(marks.get("combat_vainqueur") == "attacker" and fight >= 12.0 and fight <= 20.0,
		"Maëlys et ses gardes battent les pillards en une vingtaine de secondes au plus")
	_expect(marks.get("combat_butin", {}).get("bois", 0) > 0, "Les pillards laissent un butin modeste")
	_expect(marks.has("claimed") and int(marks["claimed"]) < 10 * 60, "La case libérée devient le premier territoire")
	_expect(city.upgrade_duration("futaie") > 10 * 60 and city.upgrade_duration("academie") > HOUR,
		"Après les premières minutes, les chantiers suivants s’allongent")
	# Le cadeau ne se donne qu’une fois, même après rechargement.
	var guards := int(Strategy.army(city)["garde"])
	var saved := World.new(city.now)
	_expect(saved.restore(JSON.parse_string(JSON.stringify(city.snapshot()))), "Les premières minutes se rechargent")
	Actions.advance(saved, saved.now + DAY)
	_expect(int(Strategy.army(saved)["garde"]) == guards and saved.chronicle.filter(func(entry: Dictionary) -> bool:
		return entry.get("type") == "first_steps").size() <= 1, "Maëlys et ses gardes ne sont offerts qu’une fois par partie")
	var normal := Quick.play(World.new(Audit.START), "combat_fin", Callable(), true, false)
	_expect(normal.get("futaie_fin") == 20 and normal.get("serre_fin") == 50 and normal.get("academie_2_fin") == 215
		and int(normal.get("pillards", 0)) - int(normal.get("maelys", 0)) == FirstSteps.PILLAGERS_DELAY
		and float(normal.get("combat_duree", 0)) >= 30, "En jeu libre, les durées normales s’appliquent")
	_check_ignored_pillagers()
	_check_first_steps_saves()
	_check_valley_first_steps()


# Des pillards ignorés ne détruisent rien et ne bloquent rien.
func _check_ignored_pillagers() -> void:
	var city := World.new(Audit.START)
	Quick.play(city, "pillards", Callable(), false)
	var camp := Strategy.pillagers(city)
	var land: Dictionary = Territory.state(city)["tiles"].duplicate(true)
	var people := city.population
	Actions.advance(city, city.now + 2 * DAY)
	_expect(FirstSteps.threatening(city, camp.get("tile", "?")) and Territory.state(city)["tiles"] == land
		and city.population >= people and Strategy.battle(city).is_empty(),
		"Des pillards ignorés restent sur leur case sans rien détruire")
	_expect(Actions.perform(city, "upgrade", ["serre"])["ok"] or city.jobs.has("construction"),
		"Les pillards ne bloquent pas les chantiers")


# Une sauvegarde qui a passé le niveau II avant cette règle ne reçoit rien ; une
# formation de Maëlys déjà lancée est remboursée quand elle arrive offerte.
func _check_first_steps_saves() -> void:
	var old := CityFixture.established(Audit.START)
	Strategy.ensure(old)
	var guards := int(Strategy.army(old)["garde"])
	Actions.advance(old, old.now + HOUR)
	_expect(FirstSteps.state(old).is_empty() and int(Strategy.army(old)["garde"]) == guards,
		"Une ancienne cité déjà au niveau II ne reçoit pas le cadeau")
	var city := World.new(Audit.START)
	Strategy.ensure(city)
	city.resources["bois"] += 42
	city.resources["herbes"] += 27
	_expect(Strategy.train_hero(city, "flamme")["ok"], "Maëlys peut être formée avant le niveau II")
	var wood: float = city.resources["bois"]
	Actions.perform(city, "upgrade", ["academie"])
	var spent: float = wood - city.resources["bois"]
	Actions.advance(city, int(city.jobs["construction"]["end"]))
	# Aucun bâtiment ne produit encore : seul le remboursement change le bois.
	var status := Strategy.hero_status(city, "flamme")
	_expect(status["trained"] and not status["training"]
		and is_equal_approx(city.resources["bois"], wood - spent + Strategy.HEROES["flamme"]["cost"]["bois"]),
		"La formation de Maëlys déjà lancée est remboursée à son arrivée offerte")


# En vallée, chaque joueur reçoit son héroïne et ses pillards près de sa propre capitale.
func _check_valley_first_steps() -> void:
	var atlas := Territory.new_map(Audit.START, true)
	var worlds := {"1": World.new(Audit.START), "2": World.new(Audit.START)}
	for seat: String in worlds:
		_expect(Actions.perform(worlds[seat], "upgrade", ["academie"])["ok"], "L’Académie II est lancée · siège " + seat)
	Actions.advance_map(worlds, Audit.START + 10 * 60, atlas)
	var tiles := []
	for seat: String in worlds:
		var world: World = worlds[seat]
		var camp := Strategy.pillagers(world)
		tiles.append(camp.get("tile", ""))
		var capital: String = atlas["seats"][seat]["capital"]
		_expect(Strategy.hero_status(world, "flamme")["trained"] and int(Strategy.army(world)["garde"]) == FirstSteps.GUARDS,
			"Chaque joueur reçoit Maëlys et cinq gardes · siège " + seat)
		_expect(not camp.is_empty() and capital in Bots.Map.NEIGHBORS.map(func(offset: Vector2i) -> String:
			return Bots.Map.key(Bots.Map.coordinates(camp["tile"]) + offset)),
			"Les pillards campent à côté de sa capitale · siège " + seat)
	_expect(tiles[0] != tiles[1], "Les deux bandes campent sur des cases distinctes")
