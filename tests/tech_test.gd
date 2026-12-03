extends "res://tests/support/muted_scene_tree.gd"

const Catalog = preload("res://scripts/army_catalog.gd")
const Stats = preload("res://scripts/army_stats.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const World = preload("res://scripts/world.gd")

var tech: Script
var relic: Script
var loadout: Script
var failures := 0


func _initialize() -> void:
	for path in ["tech_catalog", "relic_catalog", "army_loadout"]:
		_expect(ResourceLoader.exists("res://scripts/%s.gd" % path), "Le script %s est disponible" % path)
	if failures > 0:
		quit(failures)
		return
	tech = load("res://scripts/tech_catalog.gd")
	relic = load("res://scripts/relic_catalog.gd")
	loadout = load("res://scripts/army_loadout.gd")
	if tech == null or relic == null or loadout == null:
		quit(1)
		return
	_test_technologies()
	_test_equipment_catalog()
	_test_modifier_order()
	_test_equipment_conditions()
	_test_battle()
	_test_stat_bounds()
	if failures == 0:
		print("OK — essences, arbre de recherches, équipement, statistiques et bataille")
	quit(1 if failures > 0 else 0)


func _test_technologies() -> void:
	var essences: Dictionary = tech.ESSENCES
	_expect(essences.size() >= 2 and essences.size() <= 3, "Deux ou trois essences sont cataloguées")
	for id in essences:
		_expect(not World.RESOURCE_NAMES.has(id) and not str(essences[id]["name"]).is_empty(),
			"%s est une essence distincte et nommée" % id)
	var technologies: Dictionary = tech.TECHNOLOGIES
	var resources := World.RESOURCE_STOCK.merged(essences)
	var finished := {}
	var branches := {}
	var uses_essence := false
	_expect(technologies.size() >= 12, "Le catalogue contient au moins douze recherches")
	for id in technologies:
		var research: Dictionary = technologies[id]
		branches[research["branch"]] = true
		_expect_named(research, id)
		_expect(_valid_cost(research["cost"], resources), "%s a un coût valide" % id)
		for resource in research["cost"]:
			uses_essence = uses_essence or essences.has(resource)
		_expect(research["duration"] is int and research["duration"] > 0, "%s a une durée positive en secondes" % id)
		_expect(_visit_technology(id, technologies, {}, finished), "%s a des prérequis connus sans cycle" % id)
		var military: Array = research.get("military_effects", [])
		var economy: Array = research.get("economic_effects", [])
		match research["branch"]:
			"militaire":
				_expect(not military.is_empty() and economy.is_empty(), "%s a des effets militaires" % id)
				for modifier in military:
					_expect(_valid_modifier(modifier), "%s contient un modificateur militaire valide" % id)
			"economie":
				_expect(not economy.is_empty() and military.is_empty(), "%s a des effets économiques" % id)
				for effect in economy:
					_expect(resources.has(effect.get("resource")) and _is_number(effect.get("percent"))
						and effect["percent"] > 0, "%s contient un effet économique valide" % id)
			_:
				_expect(false, "%s appartient à une branche connue" % id)
	_expect(branches.has("militaire") and branches.has("economie"), "Les deux branches sont présentes")
	_expect(uses_essence, "Des recherches consomment des essences")


func _visit_technology(id: String, technologies: Dictionary, visiting: Dictionary, finished: Dictionary) -> bool:
	if not technologies.has(id) or visiting.has(id):
		return false
	if finished.has(id):
		return true
	visiting[id] = true
	for prerequisite in technologies[id]["prerequisites"]:
		if not _visit_technology(prerequisite, technologies, visiting, finished):
			return false
	visiting.erase(id)
	finished[id] = true
	return true


func _test_equipment_catalog() -> void:
	var artifacts: Dictionary = relic.ARTIFACTS
	var weapons: Dictionary = relic.WEAPONS
	_expect(not artifacts.is_empty() and not weapons.is_empty() and artifacts.size() + weapons.size() >= 10,
		"Le catalogue contient au moins dix artefacts et armes")
	for items in [artifacts, weapons]:
		for id in items:
			var item: Dictionary = items[id]
			var faction: String = item.get("faction", "")
			_expect_named(item, id)
			_expect(item["rarity"] in relic.RARITIES, "%s a une rareté connue" % id)
			var cost: Dictionary = item["cost"]
			_expect(_valid_cost(cost, World.RESOURCE_STOCK.merged(tech.ESSENCES))
				and cost.keys().any(func(resource: String) -> bool: return tech.ESSENCES.has(resource)),
				"%s a un coût valide avec au moins une essence" % id)
			_expect(not item.has("research") or tech.TECHNOLOGIES.has(item["research"]), "%s a un prérequis connu" % id)
			_expect(faction.is_empty() or Catalog.FACTIONS.has(faction), "%s a une faction connue ou est libre" % id)
			_expect(_valid_modifier(item["modifier"]), "%s a un modificateur d’armée valide" % id)
			var modifier: Dictionary = item["modifier"]
			for key in modifier.get("flat", {}).keys() + modifier.get("percent", {}).keys():
				_expect(key in ["attack", "defense", "shield", "initiative"], "%s modifie une statistique d’équipement" % id)
	for id in weapons:
		var weapon: Dictionary = weapons[id]
		_expect(not weapon["units"].is_empty(), "%s a des types d’unité compatibles" % id)
		for unit_id in weapon["units"]:
			_expect(Catalog.UNITS.has(unit_id) and Catalog.UNITS[unit_id]["faction"] == weapon.get("faction", Catalog.UNITS[unit_id]["faction"]),
				"%s peut équiper le type %s" % [id, unit_id])


func _valid_cost(cost: Dictionary, resources: Dictionary) -> bool:
	if cost.is_empty():
		return false
	for resource in cost:
		if not resources.has(resource) or not cost[resource] is int or cost[resource] <= 0:
			return false
	return true


func _valid_modifier(modifier: Dictionary) -> bool:
	var flat: Dictionary = modifier.get("flat", {})
	var percent: Dictionary = modifier.get("percent", {})
	if flat.is_empty() and percent.is_empty():
		return false
	for values in [flat, percent]:
		for key in values:
			if key not in Catalog.STAT_KEYS or not _is_number(values[key]) or values[key] == 0:
				return false
	var conditions: Dictionary = modifier.get("conditions", {})
	for id in Catalog.UNITS:
		var unit: Dictionary = Catalog.UNITS[id]
		var selectors := {"unit": [id], "faction": [unit["faction"]], "role": [unit["role"]], "tag": unit["tags"]}
		var matches := true
		for key in conditions:
			if conditions[key] not in selectors.get(key, []):
				matches = false
				break
		if matches:
			return true
	return false


func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


func _expect_named(entry: Dictionary, id: String) -> void:
	_expect(not str(entry.get("name", "")).is_empty() and not str(entry.get("description", "")).is_empty(),
		"%s a un nom et une description" % id)


func _test_modifier_order() -> void:
	var base := {"hero": "flamme", "terrain": "foret", "morale": 50}
	var research := ["prismes_de_veille", "prismes_de_veille", "sylviculture", "inconnue"]
	var artifacts := ["sceau_des_lanternes", "sceau_des_lanternes"]
	var weapons := {"arcaniste": "prisme_ambre"}
	# 18 × 0,5 × 1,10 × 1,04 (passives de Maëlys) × 1,25 (forêt), puis +5, ×1,10 et +2.
	var led := 9.0 * 1.10 * 1.04 * 1.25
	var stages := [
		[loadout.context_for([], [], {}, base), led],
		[loadout.context_for(research, [], {}, base), led + 5.0],
		[loadout.context_for(research, artifacts, {}, base), (led + 5.0) * 1.10],
		[loadout.context_for(research, artifacts, weapons, base), (led + 5.0) * 1.10 + 2.0],
	]
	for stage in stages:
		var army := Stats.effective_army({"arcaniste": 2}, stage[0])
		_expect(is_equal_approx(army["arcaniste"]["stats"]["attack"], stage[1]),
			"L’attaque vaut %.2f à cette étape du calcul" % stage[1])
	var equipped := Stats.effective_army({"arcaniste": 2}, stages.back()[0])
	_expect(equipped["arcaniste"]["stats"]["shield"] == 5.0 and equipped["arcaniste"]["stats"]["initiative"] == 18.0,
		"Le sceau renforce le bouclier et le prisme accélère le groupe équipé")
	_expect(base == {"hero": "flamme", "terrain": "foret", "morale": 50}, "Le contexte de base reste intact")


func _test_equipment_conditions() -> void:
	var units := {"arcaniste": 1, "cerf_lanterne": 1, "cendromancien": 1, "garde": 1}
	var base := {"hero": "flamme"}
	var normal := Stats.effective_army(units, base)
	var research: Dictionary = loadout.context_for(["prismes_de_veille"], [], {}, base)
	var groups := Stats.effective_army(units, research)
	_expect(groups["cendromancien"] == normal["cendromancien"], "La recherche de l’Aube ignore les mages des Cendres")
	_expect(groups["garde"] == normal["garde"], "Les prismes de veille exigent aussi le tag magique")
	var weapons: Dictionary = loadout.context_for([], [], {"arcaniste": "prisme_ambre", "garde": "prisme_ambre"}, base)
	groups = Stats.effective_army(units, weapons)
	_expect(groups["arcaniste"]["stats"]["initiative"] == 18.0 and groups["cerf_lanterne"] == normal["cerf_lanterne"]
		and groups["garde"] == normal["garde"], "Une arme cible son seul type équipé et compatible")
	for hero in ["", "inconnu", "givre"]:
		var context: Dictionary = loadout.context_for([], ["sceau_des_lanternes"], {}, {"hero": hero})
		_expect(Stats.effective_army(units, context) == Stats.effective_army(units, {"hero": hero}),
			"Le sceau requiert un héros connu de l’Aube")
	var neutral: Dictionary = loadout.context_for([], ["montre_des_passes"], {}, base)
	groups = Stats.effective_army(units, neutral)
	_expect(groups["garde"]["stats"]["initiative"] > normal["garde"]["stats"]["initiative"]
		and groups["cendromancien"] == normal["cendromancien"], "L’artefact libre bénéficie aux troupes du héros")


func _test_battle() -> void:
	# Brasier ajoute la moitié de l’attaque à la première frappe : le garde, cuirassé de 10 PV de plus,
	# y survit sans équipement, puis tombe sous la frappe plus forte et plus précoce de la troupe équipée.
	var base := {"hero": "flamme", "morale": 100}
	var units := {"arcaniste": 2}
	var defender := {"units": {"garde": 1}, "context": {"morale": 100, "weapons": [{"flat": {"hp": 10}}]}}
	var normal := Battle.begin({"units": units, "context": base}, defender)
	var context: Dictionary = loadout.context_for([], ["sceau_des_lanternes"], {"arcaniste": "prisme_ambre"}, base)
	var equipped := Battle.begin({"units": units, "context": context}, defender)
	var normal_report := Battle.report(Battle.advance(normal, 250))
	var equipped_report := Battle.report(Battle.advance(equipped, 250))
	_expect(normal_report["status"] == "active" and normal_report["forces"]["defender"]["survivors"] == 1
		and equipped_report["winner"] == "attacker" and equipped_report["forces"]["attacker"]["survivors"] == 2,
		"L’armée équipée remporte en 250 secondes le duel encore indécis sans équipement")


func _test_stat_bounds() -> void:
	var penalty := {}
	for stat in Catalog.STAT_KEYS:
		penalty[stat] = -999
	var base := {"morale": 0, "technologies": [{"flat": penalty}]}
	var context: Dictionary = loadout.context_for([], [], {"artilleur": "obus_de_machefer"}, base)
	var army := Stats.effective_army({"artilleur": 3}, context)
	for stat in Catalog.STAT_KEYS:
		_expect(army["artilleur"]["stats"][stat] == 0.0, "La statistique %s reste bornée à zéro" % stat)
	context = loadout.context_for([], [], {"artilleur": "obus_de_machefer"}, {"morale": 0})
	army = Stats.effective_army({"artilleur": 3}, context)
	_expect(army["artilleur"]["stats"]["defense"] == 0.0, "Le malus de l’obus laisse la défense à zéro")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — " + message)
