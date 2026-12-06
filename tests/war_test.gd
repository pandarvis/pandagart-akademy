extends "res://tests/support/muted_scene_tree.gd"

const Battle = preload("res://scripts/battle_engine.gd")
const HOUR := 3600
const START := 1_800_000_000

var march: Script
var siege: Script
var failures := 0


func _initialize() -> void:
	for path in ["res://scripts/war_march.gd", "res://scripts/war_siege.gd"]:
		if not ResourceLoader.exists(path):
			_expect(false, "Le modèle de guerre est disponible · " + path)
	if failures > 0:
		quit(failures)
		return
	march = load("res://scripts/war_march.gd")
	siege = load("res://scripts/war_siege.gd")
	if march == null or siege == null or not march.can_instantiate() or not siege.can_instantiate():
		quit(1)
		return
	_test_path()
	_test_offline_march()
	_test_arrival_and_zone()
	_test_reinforcement()
	_test_recalled_reinforcement()
	_test_evacuation()
	_test_joint_expedition()
	_test_end()
	if failures == 0:
		print("OK — marches, sièges, guerre de zone, renforts, évacuation, expéditions et déroute")
	quit(failures)


func _test_path() -> void:
	var tiles := {
		"0:0": _tile(), "1:0": _tile("eau"), "2:0": _tile(),
		"0:1": _tile(), "1:1": _tile(),
		"1:-1": _tile("montagne"), "2:-1": _tile("montagne"),
	}
	var cost := _cost(tiles)
	var path: Array = march.find_path("0:0", "2:0", cost)
	_expect(path == ["0:0", "0:1", "1:1", "2:0"],
		"Le chemin évite l’eau et choisit le détour de plaine")
	_expect(march.find_path("0:0", "1:0", cost).is_empty()
		and march.find_path("0:0", "999:0", cost).is_empty(), "Eau et hors-carte inaccessibles")
	tiles["1:1"] = _tile("plaine", "bleu", "bourg", "fortin")
	tiles["0:1"] = _tile("plaine", "bleu", "bourg")
	tiles["2:0"] = _tile("plaine", "bleu", "autre-bourg", "guet")
	_expect(march.tile_seconds(tiles, "1:1") == 4 * HOUR
		and march.tile_seconds(tiles, "0:1") == 4 * HOUR
		and march.tile_seconds(tiles, "2:0") == 4 * HOUR, "Fortin, voisin couvert et guet quadruplent la durée")
	tiles["2:0"]["building"] = ""
	_expect(march.tile_seconds(tiles, "2:0") == HOUR
		and march.find_path("0:0", "2:0", cost) == ["0:0", "1:-1", "2:-1", "2:0"],
		"Le fortin couvre sa propre ville et le détour en montagne devient préférable")
	tiles["1:1"]["damaged"] = true
	_expect(march.tile_seconds(tiles, "0:1") == HOUR, "Un fortin endommagé ne couvre plus son voisin")


func _test_offline_march() -> void:
	var tiles := {}
	for q in range(21):
		tiles["%s:0" % q] = _tile("montagne")
	var cost := _cost(tiles)
	var army := _army("rouge", 10)
	army["context"]["hero"] = "flamme"
	var whole: Dictionary = march.begin(march.find_path("0:0", "20:0", cost), army, cost, START * 1000)
	if whole.is_empty():
		_expect(false, "Le trajet de montagne est disponible")
		return
	var stepped := _reload(whole)
	march.advance(whole, 48 * HOUR)
	for hour in range(48):
		march.advance(stepped, 0.125)
		march.advance(stepped, HOUR - 0.125)
	_expect(_reload(whole) == _reload(stepped) and march.position(whole) == "16:0"
		and whole["army"]["context"]["hero"] == "flamme", "Deux jours de marche égalent les petits pas après sauvegarde")
	march.advance(whole, 24 * HOUR)
	_expect(whole["status"] == "arrived" and whole["elapsed_ms"] == 60 * HOUR * 1000
		and march.position(whole) == "20:0", "Une marche finie s’arrête à son heure d’arrivée")
	_expect(march.begin(["0:0", "2:0"], army, cost).is_empty(), "Une marche refuse un saut de case")


func _test_arrival_and_zone() -> void:
	var tiles := _front()
	tiles["1:0"]["building"] = "fortin"
	var state: Dictionary = siege.begin("0:0", "2:0", _army("rouge", 10), tiles, START)
	if state.is_empty():
		_expect(false, "L’ordre de siège est disponible")
		return
	siege.advance(state, 4 * HOUR - 0.001)
	_expect(siege.attacked_tiles(state).is_empty() and state["status"] == "marching",
		"La production continue jusqu’à la fin de la marche fortifiée")
	siege.advance(state, 0.001)
	var battle: Dictionary = state["battle"]
	_expect(state["status"] == "besieging" and siege.attacked_tiles(state) == ["1:0"]
		and battle.get("started_at") == START + 4 * HOUR
		and battle["forces"]["defender"]["context"]["technologies"].size() == 2,
		"La première case ennemie ouvre un siège, avec le fortin et les fortifications fournies")
	_expect(siege.zone_penalty(state).is_empty(), "Pas de malus au début du siège")
	siege.advance(state, 24 * HOUR)
	_expect(siege.zone_penalty(state).is_empty(), "Pas de malus à exactement 24 heures")
	siege.advance(state, 0.001)
	_expect(siege.zone_penalty(state) == {"tiles": ["1:1", "2:0"], "production_multiplier": 0.75},
		"Après 24 heures, seules les voisines du propriétaire subissent le malus")


func _test_reinforcement() -> void:
	var tiles := _front()
	tiles["1:-1"] = _tile("plaine", "vert", "citadelle-verte")
	var state: Dictionary = siege.begin("0:0", "1:0", _army("rouge", 10), tiles, START)
	siege.advance(state, HOUR)
	_expect(not siege.send_reinforcement(state, "1:-1", _army("intrus", 4), tiles),
		"Un tiers ne peut pas renforcer le défenseur")
	_expect(siege.send_reinforcement(state, "1:-1", _army("vert", 4), tiles), "L’allié lance une marche de renfort")
	siege.advance(state, HOUR - 0.001)
	_expect(state["reinforcements"][0]["status"] == "marching"
		and not Battle.report(state["battle"])["forces"]["defender"]["sources"].has("vert"),
		"Le renfort reste hors combat jusqu’à son arrivée")
	var stepped := _reload(state)
	siege.advance(state, HOUR + 0.001)
	siege.advance(stepped, 0.001)
	siege.advance(stepped, HOUR)
	var sources: Dictionary = Battle.report(state["battle"])["forces"]["defender"]["sources"]
	_expect(sources["vert"]["reinforcements"] == {"garde": 4} and sources["bleu"]["initial"] == {"garde": 10}
		and state["reinforcements"][0]["status"] == "joined" and _reload(state) == _reload(stepped),
		"L’arrivée au milieu du rattrapage compte une seule fois et conserve sa provenance")


func _test_evacuation() -> void:
	var tiles := _front()
	tiles["1:0"]["building"] = "scierie"
	var state: Dictionary = siege.begin("0:0", "1:0", _army("rouge", 10), tiles, START)
	_expect(siege.evacuate(state, "bleu").is_empty(), "Une case en paix ne peut pas être évacuée")
	siege.advance(state, HOUR)
	_expect(siege.evacuate(state, "rouge").is_empty(), "Seul le propriétaire évacue ses villageois")
	var outcome: Dictionary = siege.evacuate(state, "bleu")
	_expect(outcome == {"tile": "1:0", "buildings_lost": ["scierie"], "residents_saved": {"capitale-bleue": 17_000}}
		and tiles["1:0"]["building"] == "scierie" and tiles["1:0"]["population"] == 17_000,
		"L’évacuation déclare les pertes et les habitants rendus à leur cité")
	_expect(siege.evacuate(_reload(state), "bleu").is_empty() and state["evacuation"] == outcome,
		"Une évacuation est comptée une seule fois, même après reprise")


func _test_recalled_reinforcement() -> void:
	var tiles := _front()
	tiles["3:0"] = _tile("plaine", "vert", "citadelle-verte")
	tiles["4:0"] = _tile("plaine", "vert", "citadelle-verte")
	var attacker := _artillery("rouge")
	attacker["context"]["weapons"][0]["flat"]["initiative"] = -5.6
	var state: Dictionary = siege.begin("0:0", "1:0", attacker, tiles, START)
	siege.advance(state, HOUR)
	_expect(siege.send_reinforcement(state, "4:0", _army("vert", 4), tiles), "Le renfort prend trois heures")
	siege.advance(state, 7500)
	var sources: Dictionary = siege.battle_report(state)["forces"]["defender"]["sources"]
	_expect(state["result"]["winner"] == "attacker" and not sources.has("vert")
		and state["reinforcements"][0]["status"] == "recalled",
		"Une victoire à 7 500 secondes rappelle le renfort encore en route")
	var returning: Dictionary = state["retreats"][0]
	_expect(returning["path"] == ["2:0", "3:0", "4:0"] and returning["army"]["units"] == {"garde": 4},
		"Le renfort rappelé repart de la dernière case atteinte avec tout son effectif")
	siege.advance(state, 2 * HOUR)
	_expect(state["status"] == "finished" and march.position(returning) == "4:0",
		"Le renfort rappelé rejoint son point de départ")


func _test_joint_expedition() -> void:
	var lead := _artillery("rouge")
	lead["allies"] = ["vert"]
	var partner := _army("vert", 4)
	var tiles := {
		"0:0": _tile(), "1:0": _tile("plaine"),
		"2:0": {"terrain": "plaine", "kind": "lair", "defender": _army("repaire", 10)},
	}
	var state: Dictionary = siege.begin_joint("0:0", "2:0", lead, partner, tiles, START)
	if state.is_empty():
		_expect(false, "Les deux sièges peuvent partir en expédition")
		return
	siege.advance(state, HOUR)
	_expect(march.position(state["march"]) == "1:0" and state["battle"].is_empty()
		and state["contingents"].size() == 2, "Les deux contingents ont un trajet commun")
	siege.advance(state, HOUR)
	var report: Dictionary = siege.battle_report(state)
	_expect(report["forces"]["attacker"]["survivors"] == 104
		and report["forces"]["attacker"]["sources"]["rouge"]["initial"] == {"artilleur": 100}
		and report["forces"]["attacker"]["sources"]["vert"]["initial"] == {"garde": 4}
		and report["forces"]["attacker"]["reinforcements"] == 0,
		"Un seul camp agresseur combat avec deux provenances dès la première frappe")
	siege.advance(state, HOUR)
	_expect(state["result"]["winner"] == "attacker" and state["result"]["ownership_change"].is_empty(),
		"Une victoire contre un repaire ne transfère pas de territoire")
	tiles["2:0"]["kind"] = "bot"
	tiles["2:0"]["defender"] = {}
	state = siege.begin_joint("0:0", "2:0", lead, partner, tiles, START)
	siege.advance(state, 2 * HOUR)
	_expect(state["result"]["ownership_change"]["to_owner"] == "rouge"
		and siege.battle_report(state)["forces"]["attacker"]["survivors"] == 104,
		"Même une cité bot sans garnison est prise avec les deux contingents comptés")
	tiles["1:0"]["owner"] = "bleu"
	_expect(siege.begin_joint("0:0", "2:0", lead, partner, tiles, START).is_empty(),
		"Une expédition commune bloquée ne se transforme pas en siège contre un joueur")
	tiles["0:1"] = _tile()
	tiles["1:1"] = _tile()
	state = siege.begin_joint("0:0", "2:0", lead, partner, tiles, START)
	_expect(state.get("target") == "2:0" and state["march"]["path"] == ["0:0", "0:1", "1:1", "2:0"],
		"L’expédition contourne une case ennemie pour atteindre sa cible")


func _test_end() -> void:
	var tiles := _front()
	var state: Dictionary = siege.begin("0:0", "1:0", _artillery("rouge"), tiles, START)
	siege.advance(state, 2 * HOUR)
	_expect(state["result"]["ownership_change"] == {
		"tile": "1:0", "from_owner": "bleu", "from_city": "capitale-bleue", "to_owner": "rouge", "to_city": "0:0",
	} and tiles["1:0"]["owner"] == "bleu" and siege.attacked_tiles(state).is_empty(),
		"La prise transmet le changement de propriétaire sans modifier la carte")

	tiles["1:0"]["defender"] = _artillery("bleu")
	state = siege.begin("0:0", "1:0", _army("rouge", 20), tiles, START)
	var whole := _reload(state)
	siege.advance(state, HOUR + 60)
	_expect(state["status"] == "retreating" and state["result"]["winner"] == "defender"
		and state["result"]["ownership_change"].is_empty() and siege.attacked_tiles(state).is_empty(),
		"La victoire du défenseur déclenche la déroute à l’instant de la frappe décisive")
	var retreat: Dictionary = state["retreats"][0]
	_expect(retreat["path"] == ["1:0", "0:0"] and retreat["army"]["units"].is_empty()
		and retreat["army"]["wounded"]["garde"] > 0, "Les blessés vivants rentrent sans être réengagés")
	siege.advance(state, HOUR)
	siege.advance(whole, 48 * HOUR)
	_expect(state["status"] == "finished" and march.position(retreat) == "0:0"
		and _reload(state) == _reload(whole), "La déroute rejoint la cité et se rattrape hors ligne")


func _front() -> Dictionary:
	var target := _tile("plaine", "bleu", "capitale-bleue")
	target["defender"] = _army("bleu", 10)
	target["defender"]["allies"] = ["vert"]
	target["defender"]["fortifications"] = [{"flat": {"defense": 1.0}}]
	target["population"] = 17_000
	return {
		"0:0": _tile("plaine", "rouge", "0:0"), "1:0": target,
		"2:0": _tile("plaine", "bleu", "capitale-bleue"),
		"1:1": _tile("plaine", "bleu", "bourg-bleu"),
		"2:-1": _tile("plaine", "vert", "citadelle-verte"),
	}


func _tile(terrain := "plaine", owner := "", city := "", building := "") -> Dictionary:
	return {"terrain": terrain, "owner": owner, "city": city, "building": building}


func _army(owner: String, count: int) -> Dictionary:
	return {"owner": owner, "units": {"garde": count}, "context": {"morale": 0}}


func _artillery(owner: String) -> Dictionary:
	return {"owner": owner, "units": {"artilleur": 100},
		"context": {"weapons": [{"flat": {"attack": 1000, "initiative": 44}}]}}


func _cost(tiles: Dictionary) -> Callable:
	return func(id: String) -> int: return march.tile_seconds(tiles, id)


func _reload(state: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(state))


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — " + message)
