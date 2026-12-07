extends "res://tests/support/muted_scene_tree.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const World = preload("res://scripts/world.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const ArmyUnits = preload("res://scripts/army_units.gd")
const START := 1_800_000_000
const SIX_HOURS := 6 * 3600

var failures := 0


func _initialize() -> void:
	_check_expedition()
	_check_invalid_army_rows()
	_check_catch_up()
	_check_casualties()
	_check_reinforcements()
	_check_technology()
	_check_equipment()
	_check_tower()
	_check_old_save()
	if failures == 0:
		print("OK — batailles en jeu, rattrapage, pertes, renforts, recherche et migration")
	quit(0 if failures == 0 else 1)


func _city(army: Dictionary) -> World:
	var city := CityFixture.established(START)
	Strategy.ensure(city)
	Territory.prepare(city, START)
	city.strategy_data["heroes"]["flamme"] = true
	Strategy.select_hero(city, "flamme")
	# Armées de masse (P2) : les effectifs de ces scénarios sont des compagnies de dix soldats.
	city.strategy_data["units"].merge(ArmyUnits.scaled(army), true)
	return city


func _battle(city: World) -> Dictionary:
	return city.strategy_data.get("battle", {})


func _check_expedition() -> void:
	var city := _city({"eclaireur": 6})
	var herbs: float = city.resources["herbes"]
	_expect(not Actions.perform(city, "start_battle", ["foret", {"eclaireur": 61}])["ok"],
		"Un effectif indisponible est refusé")
	_expect(city.resources["herbes"] == herbs and Strategy.army(city)["eclaireur"] == 60,
		"Un départ refusé conserve les unités et les ressources")
	_expect(Actions.perform(city, "start_battle", ["foret"])["ok"], "Une expédition engage l’armée aux Lanternes")
	_expect(city.resources["herbes"] == herbs - 8 and Strategy.army(city)["eclaireur"] == 0,
		"L’engagement réserve les provisions et les unités")
	var battle := _battle(city)
	if battle.is_empty():
		_expect(false, "L’expédition crée une bataille en temps réel")
		return
	_expect(battle["state"]["status"] == "active", "La bataille démarre sans résultat immédiat")
	city.strategy_data["heroes"]["runes"] = true
	_expect(not Actions.perform(city, "select_hero", ["runes"])["ok"], "Le héros engagé dirige la troupe jusqu’au bilan")
	_expect(not Actions.perform(city, "end_battle", [])["ok"], "Une bataille active ne peut pas être effacée")
	Actions.advance(city, START + 3)
	_expect(battle["state"]["status"] == "active" and battle["state"]["elapsed_ms"] == Battle.engine_ms_at(battle["state"], 3000)
		and Battle.turn_ms(battle["state"]) == Battle.turn_seconds_for(80) * 1000
		and battle["state"]["forces"]["attacker"]["initiative"] > 0, "Les jauges progressent avec l’horloge")
	Actions.advance(city, START + SIX_HOURS)
	_expect(battle.get("report", {}).get("winner") == "attacker" and not battle["log"].is_empty(),
		"Une bataille terminée expose un bilan et les dernières frappes")
	_expect(Actions.perform(city, "select_hero", ["runes"])["ok"], "Un autre héros peut diriger la prochaine expédition")


func _check_invalid_army_rows() -> void:
	for count in [0, -1, 0.5, "1"]:
		var city := _city({"garde": 1, "eclaireur": 1})
		var herbs: float = city.resources["herbes"]
		var order := Actions.perform(city, "start_battle", ["foret", {"garde": 1, "eclaireur": count}])
		_expect(not order["ok"] and not str(order.get("message", "")).is_empty(),
			"Une ligne d’effectif invalide bloque la bataille et explique le refus · %s" % count)
		_expect(_battle(city).is_empty() and city.resources["herbes"] == herbs and Strategy.army(city)["garde"] == 10,
			"Une ligne d’effectif invalide ne réserve ni unités ni provisions")


func _check_catch_up() -> void:
	var direct := _city({"eclaireur": 4})
	Actions.perform(direct, "start_battle", ["foret"])
	Actions.advance(direct, START + 181)
	var stepped := World.new(START)
	_expect(stepped.restore(JSON.parse_string(JSON.stringify(direct.snapshot(), "", false, true))),
		"Une bataille démarrée survit à la sérialisation")
	Strategy.ensure(stepped)
	var resume_at := START + 181 + SIX_HOURS
	Actions.advance(direct, resume_at)
	for timestamp in range(START + 201, resume_at, 20):
		Actions.advance(stepped, timestamp)
	Actions.advance(stepped, resume_at)
	var direct_json: Dictionary = JSON.parse_string(JSON.stringify(_battle(direct), "", false, true))
	var stepped_json: Dictionary = JSON.parse_string(JSON.stringify(_battle(stepped), "", false, true))
	_expect(direct_json.has("report") and direct_json == stepped_json,
		"Six heures en une fois donnent le même état, bilan et journal qu’en petits pas")
	_expect(direct.population == stepped.population and Strategy.army(direct) == Strategy.army(stepped)
		and is_equal_approx(direct.resources["vivres"], stepped.resources["vivres"]),
		"Les retours de troupes et l’alimentation sont indépendants du découpage")


func _check_casualties() -> void:
	var city := _city({"eclaireur": 3})
	city.population = city.housing_capacity()
	var people := city.population
	Actions.perform(city, "start_battle", ["foret"])
	Actions.advance(city, START + SIX_HOURS)
	var report: Dictionary = _battle(city).get("report", {})
	if report.is_empty():
		_expect(false, "Le bilan détaille les pertes")
		return
	var force: Dictionary = report["forces"]["attacker"]
	_expect(force["dead"] > 0 and force["wounded"] > 0, "L’affrontement occasionne des morts et des blessés")
	_expect(city.population == people and city.strategy_data.get("convalescence", {}).get("count") == force["wounded"],
		"Les blessés attendent en convalescence quand les logements sont pleins")
	_expect(Strategy.army(city)["eclaireur"] == force["survivors"], "Seuls les survivants rejoignent l’armée")
	var reopened := World.new(START)
	_expect(reopened.restore(JSON.parse_string(JSON.stringify(city.snapshot()))) and reopened.population == city.population
		and reopened.strategy_data.get("convalescence") == city.strategy_data.get("convalescence"),
		"La convalescence des blessés se sauvegarde")

	var winner := _city({"eclaireur": 6})
	var control := _city({})
	Actions.perform(winner, "start_battle", ["foret"])
	Actions.advance(winner, START + SIX_HOURS)
	Actions.advance(control, START + SIX_HOURS)
	var gems: float = control.resources["cristaux"] + 7
	_expect(is_equal_approx(winner.resources["cristaux"], gems), "Le butin des Lanternes est livré à la victoire")
	var saved := World.new(START)
	_expect(saved.restore(JSON.parse_string(JSON.stringify(winner.snapshot()))), "Le bilan victorieux se recharge")
	Strategy.ensure(saved)
	var units := Strategy.army(saved)
	Actions.advance(control, START + SIX_HOURS + 1)
	Actions.advance(saved, START + SIX_HOURS + 1)
	_expect(Actions.perform(saved, "end_battle", [])["ok"] and is_equal_approx(saved.resources["cristaux"], control.resources["cristaux"] + 7)
		and Strategy.army(saved) == units, "Recharger puis fermer le bilan ne crédite aucun retour supplémentaire")


func _check_reinforcements() -> void:
	var city := _city({"eclaireur": 6, "garde": 2})
	_expect(Actions.perform(city, "start_battle", ["foret", {"eclaireur": 60}])["ok"],
		"Une partie de l’armée peut rester en réserve")
	# Petite troupe : un tour dure une dizaine de secondes, la bataille est encore en cours.
	Actions.advance(city, START + 3)
	_expect(not Actions.perform(city, "battle_reinforce", ["garde", 21])["ok"], "Des renforts indisponibles sont refusés")
	_expect(Actions.perform(city, "battle_reinforce", ["garde", 20])["ok"] and Strategy.army(city)["garde"] == 0,
		"Les renforts quittent la réserve pendant la bataille")
	Actions.advance(city, START + SIX_HOURS)
	_expect(_battle(city).get("report", {}).get("forces", {}).get("attacker", {}).get("reinforcements") == 20,
		"Le bilan comptabilise les vingt gardes envoyés en renfort")


func _check_technology() -> void:
	var normal := _city({"eclaireur": 6})
	var researched := _city({"eclaireur": 6})
	researched.resources["ecus"] = 20
	for resource: String in Tech.TECHNOLOGIES["signaux_de_lisiere"]["cost"]:
		researched.resources[resource] += Tech.TECHNOLOGIES["signaux_de_lisiere"]["cost"][resource]
	_expect(researched.start_research("manoeuvres_de_place")["ok"], "La recherche militaire peut être acquise")
	Actions.advance(researched, START + 120)
	_expect(researched.start_research("signaux_de_lisiere")["ok"], "Les signaux de lisière succèdent aux manœuvres")
	var due := START + 120 + int(Tech.TECHNOLOGIES["signaux_de_lisiere"]["duration"])
	Actions.advance(researched, due)
	Actions.advance(normal, due)
	for city in [normal, researched]:
		Actions.perform(city, "start_battle", ["foret"])
		Actions.advance(city, START + SIX_HOURS)
	var baseline: Dictionary = _battle(normal).get("report", {})
	var improved: Dictionary = _battle(researched).get("report", {})
	_expect(not baseline.is_empty() and not improved.is_empty() and improved["winner"] == "attacker"
		and improved["duration_seconds"] < baseline["duration_seconds"], "La recherche déjà acquise accélère la victoire des éclaireurs")


func _check_old_save() -> void:
	var city := _city({"garde": 2})
	var snapshot := city.snapshot()
	snapshot["strategy"]["combat"] = {"site": "foret", "hero": "flamme", "turn": 2, "status": "active",
		"army": {"garde": 2, "arcaniste": 0, "eclaireur": 0}, "reward": {}}
	var restored := World.new(START)
	_expect(restored.restore(JSON.parse_string(JSON.stringify(snapshot))), "Une ancienne sauvegarde contenant un combat se recharge")
	Strategy.ensure(restored)
	Actions.advance(restored, START)
	var battle := _battle(restored)
	_expect(battle.get("report", {}).get("winner", "absent") == "" and battle.get("reward", {}).is_empty()
		and not restored.strategy_data.has("combat"), "Le combat ancien est clos avec un bilan neutre sans butin")
	_expect(Strategy.army(restored)["garde"] == 20, "Les unités de l’ancien combat restent disponibles sans duplication")
	snapshot["strategy"].erase("combat")
	snapshot["strategy"]["battle"] = {"site": "foret"}
	_expect(restored.restore(snapshot), "Une sauvegarde peut contenir un état de bataille incomplet")
	Strategy.ensure(restored)
	_expect(Strategy.battle(restored).is_empty(), "Un état de bataille incomplet ne bloque pas la cité")


func _check_equipment() -> void:
	var plain := _city({"eclaireur": 6})
	var artifact := _city({"eclaireur": 6})
	var weapon := _city({"eclaireur": 6})
	artifact.strategy_data["hero_artifacts"] = {"flamme": ["montre_des_passes"]}
	weapon.strategy_data["equipped_weapons"] = {"eclaireur": "arc_de_brume"}
	for city in [plain, artifact, weapon]:
		Actions.perform(city, "start_battle", ["foret"])
		Actions.advance(city, START + SIX_HOURS)
	var baseline: Dictionary = _battle(plain)["report"]
	for city in [artifact, weapon]:
		var improved: Dictionary = _battle(city)["report"]
		_expect(improved["winner"] == "attacker" and improved["duration_seconds"] < baseline["duration_seconds"],
			"Chaque pièce d’équipement accélère la victoire")


func _check_tower() -> void:
	var city := _city({"arcaniste": 12})
	_expect(not Actions.perform(city, "start_battle", ["tour"])["ok"], "Le Voile exige une académie de niveau 2")
	city.levels["academie"] = 2
	_expect(Actions.perform(city, "start_battle", ["tour"])["ok"], "Le Voile engage une armée adverse")
	Actions.advance(city, START + SIX_HOURS)
	var battle := _battle(city)
	_expect(battle.get("report", {}).get("winner") == "attacker" and battle.get("reward") == {"bois": 30, "cristaux": 21},
		"La victoire au Voile accorde le butin propre au repaire")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)
