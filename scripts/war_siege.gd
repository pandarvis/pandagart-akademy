extends RefCounted
## Campagne pure sur un instantané de cases fourni par l’appelant.

const March = preload("res://scripts/war_march.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const ArmyStats = preload("res://scripts/army_stats.gd")

const ZONE_AFTER_SECONDS := 24 * 3600
const ZONE_PRODUCTION_MULTIPLIER := 0.75
# Ajoutés au bonus territorial du moteur et aux fortifications de la garnison.
const FORTIFICATION_DEFENSE := {"fortin": 4.0, "guet": 2.0}


## tiles est indexé par q:r. Chaque case fournit terrain, et si nécessaire
## owner (siège), city (ville propriétaire), building, damaged, population,
## kind (lair/bot) et defender (spécification Battle avec units, allies, etc.).
## L’armée suit la même spécification et peut préciser home_city.
## Le trajet s’arrête à la première case ennemie. Un ordre invalide renvoie {}.
static func begin(origin: String, destination: String, army: Dictionary, tiles: Dictionary, started_at := 0) -> Dictionary:
	return _begin(origin, destination, [army], tiles, started_at)


## Les deux contingents partagent le point de rassemblement et le contexte
## de combat de l’armée de tête. Leurs effectifs restent attribués à chaque siège.
## Le trajet commun évite les cases ennemies jusqu’à l’objectif de l’expédition.
static func begin_joint(origin: String, destination: String, lead: Dictionary, partner: Dictionary,
		tiles: Dictionary, started_at := 0) -> Dictionary:
	if tiles.get(destination, {}).get("kind") not in ["lair", "bot"]:
		return {}
	if lead.get("owner", "") == partner.get("owner", ""):
		return {}
	return _begin(origin, destination, [lead, partner], tiles, started_at)


static func _begin(origin: String, destination: String, armies: Array, tiles: Dictionary, started_at: int) -> Dictionary:
	var friendly := []
	for army in armies:
		var owner: String = army.get("owner", "")
		if owner.is_empty():
			return {}
		friendly.append(owner)
		friendly.append_array(army.get("allies", []))
	var joint := armies.size() > 1
	if joint and not _hostile(tiles, destination, friendly):
		return {}
	var cost := func(id: String) -> int:
		if joint and id != destination and _hostile(tiles, id, friendly):
			return 0
		return March.tile_seconds(tiles, id)
	var path := March.find_path(origin, destination, cost)
	if path.is_empty():
		return {}
	var target: String = path.back()
	for i in range(1, path.size()):
		if _hostile(tiles, path[i], friendly):
			target = path[i]
			path = path.slice(0, i + 1)
			break
	var tile: Dictionary = tiles[target]
	var context: Dictionary = armies[0].get("context", {}).duplicate(true)
	context["terrain"] = tile["terrain"]
	var contingents := []
	for army in armies:
		if not _has_combatants(army.get("units", {}), context):
			return {}
		var contingent: Dictionary = army.duplicate(true)
		contingent["home_city"] = army.get("home_city", origin)
		contingents.append(contingent)
	var order := March.begin(path, contingents[0], cost, started_at * March.MS_PER_SECOND)
	var defender := _defender(tiles, target) if _hostile(tiles, target, friendly) else {}
	var state := {
		"status": "marching", "started_at": started_at, "elapsed_ms": 0,
		"destination": destination, "target": target, "tile": tile.duplicate(true),
		"march": order, "contingents": contingents, "defender": defender,
		"zone_tiles": _zone_tiles(tiles, target) if not defender.is_empty() else [],
		"battle": {}, "unopposed_partner": {}, "reinforcements": [], "evacuation": {},
		"result": {}, "retreats": [],
	}
	if order["status"] == "arrived":
		_arrive(state)
	return state


## Fait avancer sur place la marche, la bataille et les retours dans l’ordre
## de leurs échéances. Le temps restant après la fin de la campagne est ignoré.
static func advance(state: Dictionary, seconds: float) -> Dictionary:
	var remaining := March.milliseconds(seconds)
	while remaining > 0 and state.get("status", "finished") != "finished":
		var spent := 0
		match state["status"]:
			"marching":
				spent = March.advance_ms(state["march"], remaining)
				_add_time(state, spent)
				if state["march"]["status"] == "arrived":
					_arrive(state)
			"besieging":
				spent = _advance_battle(state, remaining)
			"retreating":
				for retreat in state["retreats"]:
					spent = maxi(spent, March.advance_ms(retreat, remaining))
				_add_time(state, spent)
				_update_return_status(state)
		remaining -= spent
	return state


static func attacked_tiles(state: Dictionary) -> Array:
	return [state["target"]] if state.get("status") == "besieging" else []


## Strictement après 24 h de bataille active, malus de production chez le
## même propriétaire. La case assiégée elle-même figure dans attacked_tiles.
static func zone_penalty(state: Dictionary) -> Dictionary:
	if state.get("status") != "besieging" or state["battle"]["elapsed_ms"] <= ZONE_AFTER_SECONDS * March.MS_PER_SECOND:
		return {}
	return {"tiles": state["zone_tiles"].duplicate(), "production_multiplier": ZONE_PRODUCTION_MULTIPLIER}


## Le défenseur ou ses alliés déploient des unités depuis une case accessible.
## Les frais ou retraits de troupes sont gérés par l’appelant. Le trajet est
## figé à l’envoi et évite les cases ennemies. Les renforts arrivés rejoignent
## une bataille encore active, après les frappes de la même milliseconde.
static func send_reinforcement(state: Dictionary, origin: String, army: Dictionary, tiles: Dictionary) -> bool:
	if state.get("status") != "besieging":
		return false
	var force: Dictionary = state["battle"]["forces"]["defender"]
	var friendly: Array = force["allies"] + [force["owner"]]
	var owner: String = army.get("owner", "")
	if owner not in friendly or not _has_combatants(army.get("units", {}), force["context"]):
		return false
	var cost := func(id: String) -> int:
		if id != state["target"] and _hostile(tiles, id, friendly):
			return 0
		return March.tile_seconds(tiles, id)
	var path := March.find_path(origin, state["target"], cost)
	if path.is_empty():
		return false
	var order := March.begin(path, army, cost, _clock_ms(state))
	state["reinforcements"].append({"status": "marching", "march": order})
	_enroll_arrivals(state)
	return true


## Une décision irrépétable, réservée au propriétaire. L’appelant reçoit les
## bâtiments à retirer et les habitants à rendre à la cité de rattachement.
static func evacuate(state: Dictionary, owner: String) -> Dictionary:
	if state.get("status") != "besieging" or owner != state["defender"]["owner"] or not state["evacuation"].is_empty():
		return {}
	var tile: Dictionary = state["tile"]
	var city: String = tile.get("city", owner)
	var building: String = tile.get("building", "")
	var residents := maxi(int(tile.get("population", 0)), 0)
	var outcome := {
		"tile": state["target"], "buildings_lost": [] if building.is_empty() else [building],
		"residents_saved": {city: residents} if residents > 0 else {},
	}
	state["evacuation"] = outcome
	return outcome.duplicate(true)


## Bilan indépendant de l’état. Le second contingent d’une expédition figure
## dans les effectifs initiaux, comme l’armée de tête.
static func battle_report(state: Dictionary) -> Dictionary:
	if state.get("battle", {}).is_empty():
		return {}
	var report := Battle.report(state["battle"])
	if state["contingents"].size() > 1:
		var sender: String = state["contingents"][1]["owner"]
		var attacker: Dictionary = report["forces"]["attacker"]
		var sources: Dictionary = attacker["sources"]
		if sources.has(sender):
			# Battle.reinforce sert à inscrire le contingent dès l’ouverture.
			var source: Dictionary = sources[sender]
			source["initial"] = source["reinforcements"]
			source["reinforcements"] = {}
			attacker["initial"] += attacker["reinforcements"]
			attacker["reinforcements"] = 0
		else:
			# Une bataille sans garnison est déjà terminée à l’ouverture.
			var source: Dictionary = state["unopposed_partner"][sender]
			sources[sender] = source.duplicate(true)
			for count in source["initial"].values():
				attacker["initial"] += int(count)
				attacker["survivors"] += int(count)
	return report


static func _arrive(state: Dictionary) -> void:
	if state["defender"].is_empty():
		state["result"] = {"outcome": "arrived", "winner": "", "ownership_change": {}}
		state["status"] = "finished"
		return
	var attacker: Dictionary = state["contingents"][0].duplicate(true)
	var contingents: Array = state["contingents"]
	if contingents.size() > 1:
		attacker["allies"] = attacker.get("allies", []) + [contingents[1]["owner"]]
	@warning_ignore("integer_division")
	var started_at := _clock_ms(state) / March.MS_PER_SECOND
	var terrain: String = state["tile"]["terrain"]
	var battle := Battle.begin(attacker, state["defender"], terrain, started_at)
	state["battle"] = battle
	state["status"] = "besieging"
	if contingents.size() > 1:
		var partner: Dictionary = contingents[1]
		if battle["status"] == "active":
			Battle.reinforce(battle, "attacker", partner["owner"], partner["units"])
		else:
			attacker["owner"] = partner["owner"]
			attacker["units"] = partner["units"]
			var other := Battle.begin(attacker, state["defender"], terrain, started_at)
			state["unopposed_partner"] = Battle.report(other)["forces"]["attacker"]["sources"]
	if battle["status"] == "finished":
		_finish_battle(state)


static func _advance_battle(state: Dictionary, limit: int) -> int:
	var step := limit
	for reinforcement in state["reinforcements"]:
		if reinforcement["status"] == "marching":
			step = mini(step, March.remaining_ms(reinforcement["march"]))
	var battle: Dictionary = state["battle"]
	var before := int(battle["elapsed_ms"])
	Battle.advance(battle, float(step) / March.MS_PER_SECOND)
	var spent := int(battle["elapsed_ms"]) - before
	_add_time(state, spent)
	for reinforcement in state["reinforcements"]:
		if reinforcement["status"] == "marching":
			March.advance_ms(reinforcement["march"], spent)
	if battle["status"] == "finished":
		_finish_battle(state)
	else:
		_enroll_arrivals(state)
	return spent


static func _enroll_arrivals(state: Dictionary) -> void:
	for reinforcement in state["reinforcements"]:
		var order: Dictionary = reinforcement["march"]
		if reinforcement["status"] == "marching" and order["status"] == "arrived":
			var army: Dictionary = order["army"]
			var joined := Battle.reinforce(state["battle"], "defender", army["owner"], army["units"])
			reinforcement["status"] = "joined" if joined else "rejected"


static func _finish_battle(state: Dictionary) -> void:
	var report := battle_report(state)
	var winner: String = report["winner"]
	var outcome := "draw"
	var ownership_change := {}
	if winner == "attacker":
		outcome = "victory"
		if state["tile"].get("kind") != "lair":
			var lead: Dictionary = state["contingents"][0]
			var owner: String = state["defender"]["owner"]
			ownership_change = {
				"tile": state["target"], "from_owner": owner, "from_city": state["tile"].get("city", owner),
				"to_owner": lead["owner"], "to_city": lead["home_city"],
			}
	else:
		if winner == "defender":
			outcome = "rout"
		var sources: Dictionary = report["forces"]["attacker"]["sources"]
		for contingent in state["contingents"]:
			var source: Dictionary = sources.get(contingent["owner"], {})
			var returning: Dictionary = contingent.duplicate(true)
			returning["units"] = source.get("survivors", {})
			returning["wounded"] = source.get("wounded", {})
			if not returning["units"].is_empty() or not returning["wounded"].is_empty():
				state["retreats"].append(March.return_from(state["march"], returning, _clock_ms(state)))
	for reinforcement in state["reinforcements"]:
		if reinforcement["status"] == "marching":
			var order: Dictionary = reinforcement["march"]
			state["retreats"].append(March.return_from(order, order["army"], _clock_ms(state)))
			reinforcement["status"] = "recalled"
	state["result"] = {"outcome": outcome, "winner": winner, "ownership_change": ownership_change}
	_update_return_status(state)


static func _update_return_status(state: Dictionary) -> void:
	state["status"] = "finished"
	for retreat in state["retreats"]:
		if retreat["status"] == "marching":
			state["status"] = "retreating"
			return


static func _defender(tiles: Dictionary, target: String) -> Dictionary:
	var defender: Dictionary = tiles[target].get("defender", {}).duplicate(true)
	defender["owner"] = _owner(tiles[target], target)
	var fortifications: Array = defender.get("fortifications", [])
	for defense in March.defenses(tiles, target):
		fortifications.append({"flat": {"defense": FORTIFICATION_DEFENSE[defense]}})
	defender["fortifications"] = fortifications
	return defender


static func _zone_tiles(tiles: Dictionary, target: String) -> Array:
	var owner := _owner(tiles[target], target)
	var result := []
	for id in March.neighbors(target):
		if _owner(tiles.get(id, {}), id) == owner:
			result.append(id)
	result.sort()
	return result


static func _owner(tile: Dictionary, id: String) -> String:
	var owner: String = tile.get("owner", tile.get("city", ""))
	if owner.is_empty() and tile.get("kind") in ["lair", "bot"]:
		return id
	return owner


static func _hostile(tiles: Dictionary, id: String, friendly: Array) -> bool:
	var owner := _owner(tiles.get(id, {}), id)
	return not owner.is_empty() and owner not in friendly


static func _has_combatants(units: Dictionary, context: Dictionary) -> bool:
	for group in ArmyStats.effective_army(units, context).values():
		if group["stats"]["hp"] > 0.0:
			return true
	return false


static func _add_time(state: Dictionary, spent: int) -> void:
	state["elapsed_ms"] = int(state["elapsed_ms"]) + spent


static func _clock_ms(state: Dictionary) -> int:
	return int(state["started_at"]) * March.MS_PER_SECOND + int(state["elapsed_ms"])
