extends RefCounted
## Campagne pure sur un instantané de cases fourni par l’appelant.

const March = preload("res://scripts/war_march.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const ArmyStats = preload("res://scripts/army_stats.gd")

const ZONE_AFTER_SECONDS := 24 * 3600
const ZONE_PRODUCTION_MULTIPLIER := 0.75
## Rythme normal des batailles de la carte (guerre, 2026-12-07) : un tour dure
## Battle.turn_seconds_for(soldats engagés). Une bataille s’arrête après BATTLE_LIMIT_TURNS tours et la
## guerre de zone commence après ZONE_AFTER_TURNS tours. Il n’y a plus de « rythme de siège » à part.
const BATTLE_LIMIT_TURNS := 36
const ZONE_AFTER_TURNS := 12
# Ajoutés au bonus territorial du moteur et aux fortifications de la garnison.
const FORTIFICATION_DEFENSE := {"fortin": 4.0, "guet": 2.0}


## tiles est indexé par q:r. Chaque case fournit terrain, et si nécessaire
## owner (siège), city (ville propriétaire), building, damaged, population,
## kind (lair/bot) et defender (spécification Battle avec units, allies, etc.).
## L’armée suit la même spécification et peut préciser home_city.
## Le trajet s’arrête à la première case ennemie. Un ordre invalide renvoie {}.
static func begin(origin: String, destination: String, army: Dictionary, tiles: Dictionary, started_at := 0,
		options := {}) -> Dictionary:
	return _begin(origin, destination, [army], tiles, started_at, options)


## Les deux contingents partagent le point de rassemblement et le contexte
## de combat de l’armée de tête. Leurs effectifs restent attribués à chaque siège.
## Le trajet commun évite les cases ennemies jusqu’à l’objectif de l’expédition.
static func begin_joint(origin: String, destination: String, lead: Dictionary, partner: Dictionary,
		tiles: Dictionary, started_at := 0, options := {}) -> Dictionary:
	if tiles.get(destination, {}).get("kind") not in ["lair", "bot"]:
		return {}
	if lead.get("owner", "") == partner.get("owner", ""):
		return {}
	return _begin(origin, destination, [lead, partner], tiles, started_at, options)


static func _begin(origin: String, destination: String, armies: Array, tiles: Dictionary, started_at: int,
		options: Dictionary) -> Dictionary:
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
	var supplied: Array = options.get("marches", [])
	var path: Array = March.find_path(origin, destination, cost) if supplied.is_empty() else supplied[0]["path"]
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
	var order: Dictionary = March.begin(path, contingents[0], cost, started_at * March.MS_PER_SECOND) \
		if supplied.is_empty() else supplied[0]
	var defender := _defender(tiles, target) if _hostile(tiles, target, friendly) else {}
	var state := {
		"status": "marching", "started_at": started_at, "elapsed_ms": 0,
		"destination": destination, "target": target, "tile": tile.duplicate(true),
		"march": order, "contingents": contingents, "defender": defender,
		"zone_tiles": _zone_tiles(tiles, target) if not defender.is_empty() else [],
		"battle": {}, "unopposed_partner": {}, "reinforcements": [], "evacuation": {},
		"result": {}, "retreats": [],
	}
	# Soldats par compagnie de la bataille (battle_engine.gd) : le jeu engage ses campagnes avec
	# army_units.gd COMPANY ; sans option, une compagnie d’un combattant.
	if int(options.get("company", 1)) > 1:
		state["company"] = int(options["company"])
	if not supplied.is_empty():
		state.erase("march")
		state["marches"] = supplied
		state["defer_arrival"] = true
		state["battle_limit_ms"] = int(options.get("battle_limit_ms", BATTLE_LIMIT_TURNS * Battle.BASE_TURN_MS))
		state["siege_elapsed_ms"] = 0
		state["size_rhythm"] = true
	if _outbound(state).all(func(trip: Dictionary) -> bool: return trip["status"] == "arrived"):
		_reach_target(state)
	return state


## Fait avancer sur place la marche, la bataille et les retours dans l’ordre
## de leurs échéances. Le temps restant après la fin de la campagne est ignoré.
static func advance(state: Dictionary, seconds: float) -> Dictionary:
	var remaining := March.milliseconds(seconds)
	while remaining > 0 and state.get("status", "finished") not in ["finished", "arrived"]:
		var spent := 0
		match state["status"]:
			"marching":
				for trip in _outbound(state):
					spent = maxi(spent, March.advance_ms(trip, remaining))
				_advance_reinforcements(state, spent)
				_add_time(state, spent)
				if _outbound(state).all(func(trip: Dictionary) -> bool: return trip["status"] == "arrived"):
					_reach_target(state)
			"besieging":
				spent = _advance_battle(state, remaining)
			"retreating":
				for retreat in state["retreats"]:
					if retreat["status"] == "waiting":
						spent = remaining
					else:
						spent = maxi(spent, March.advance_ms(retreat, remaining))
				_add_time(state, spent)
				_update_return_status(state)
		remaining -= spent
	return state


static func _outbound(state: Dictionary) -> Array:
	return state["marches"] if state.has("marches") else [state["march"]]


static func _reach_target(state: Dictionary) -> void:
	if state.get("defer_arrival", false):
		state["status"] = "arrived"
	else:
		_arrive(state)


## Les garnisons et fortifications sont relues à l'arrivée, après la production.
static func open_siege(state: Dictionary, tiles: Dictionary) -> void:
	var target: String = state["target"]
	state["tile"] = tiles[target].duplicate(true)
	state["defender"] = _defender(tiles, target)
	state["zone_tiles"] = _zone_tiles(tiles, target)
	_arrive(state)


static func recall(state: Dictionary, at_ms: int) -> void:
	for trip: Dictionary in _outbound(state):
		state["retreats"].append(March.return_from(trip, trip["army"], at_ms))
	_recall_reinforcements(state, at_ms)
	state["result"] = {"outcome": "recalled", "winner": "", "ownership_change": {}}
	_update_return_status(state)


## Première échéance pouvant modifier l'économie, les effectifs ou la position.
static func next_event_ms(state: Dictionary, limit: int) -> int:
	var next := limit
	match state["status"]:
		"marching", "retreating":
			var trips: Array = _outbound(state) if state["status"] == "marching" else state["retreats"]
			for trip: Dictionary in trips:
				if trip["status"] == "marching":
					next = mini(next, March.next_step_ms(trip))
			if state["status"] == "marching":
				next = _reinforcement_step(state, next)
		"besieging":
			var battle: Dictionary = state["battle"]
			var before := _siege_elapsed(state)
			var until_zone := _zone_after_ms(state) + 1 - before
			if until_zone > 0:
				next = mini(next, until_zone)
			next = _battle_step(state, next)
			next = _elapse_battle(state, battle.duplicate(true), next)
	return next


static func attacked_tiles(state: Dictionary) -> Array:
	return [state["target"]] if state.get("status") == "besieging" and not state.get("blockade_fight", false) else []


## Strictement après ZONE_AFTER_TURNS tours de bataille active (24 h pour une bataille sans
## rythme propre), malus de production chez le
## même propriétaire. La case assiégée elle-même figure dans attacked_tiles.
static func zone_penalty(state: Dictionary) -> Dictionary:
	if state.get("blockade_fight", false) or state.get("status") != "besieging" or _siege_elapsed(state) <= _zone_after_ms(state):
		return {}
	return {"tiles": state["zone_tiles"].duplicate(), "production_multiplier": ZONE_PRODUCTION_MULTIPLIER}


## Le défenseur ou ses alliés (side « defender »), ou un allié de camp de
## l’assaillant (side « attacker »), déploient des unités depuis une case accessible.
## Les frais ou retraits de troupes sont gérés par l’appelant. Le trajet est
## figé à l’envoi et évite les cases ennemies. Les renforts préventifs attendent
## l’assaut sur place. En cours de siège, les frappes de la même milliseconde
## précèdent les arrivées.
static func send_reinforcement(state: Dictionary, origin: String, army: Dictionary, tiles: Dictionary,
		trip := {}, side := "defender") -> bool:
	var status: String = state.get("status", "")
	if status not in ["marching", "besieging"] or state["defender"].is_empty() or side not in Battle.ROLES:
		return false
	var force: Dictionary = state["battle"]["forces"][side] if status == "besieging" \
		else (state["defender"] if side == "defender" else state["contingents"][0])
	var friendly: Array = force.get("allies", []) + [force["owner"]]
	var owner: String = army.get("owner", "")
	if owner not in friendly or not _has_combatants(army.get("units", {}), force.get("context", {})):
		return false
	var cost := func(id: String) -> int:
		if id != state["target"] and _hostile(tiles, id, friendly):
			return 0
		return March.tile_seconds(tiles, id)
	var order := trip
	if order.is_empty():
		var path := March.find_path(origin, state["target"], cost)
		if path.is_empty():
			return false
		order = March.begin(path, army, cost, _clock_ms(state))
	state["reinforcements"].append({"status": "marching", "march": order, "side": side})
	if status == "besieging":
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
	report["duration_seconds"] = float(_siege_elapsed(state)) / March.MS_PER_SECOND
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
	var battle := Battle.begin(attacker, state["defender"], terrain, started_at, int(state.get("company", 1)))
	state["battle"] = battle
	state["status"] = "besieging"
	_enroll_opening_reinforcements(state)
	if contingents.size() > 1:
		var partner: Dictionary = contingents[1]
		if battle["status"] == "active":
			Battle.reinforce(battle, "attacker", partner["owner"], partner["units"])
		else:
			attacker["owner"] = partner["owner"]
			attacker["units"] = partner["units"]
			var other := Battle.begin(attacker, state["defender"], terrain, started_at, int(state.get("company", 1)))
			state["unopposed_partner"] = Battle.report(other)["forces"]["attacker"]["sources"]
	if battle["status"] == "active" and state.get("size_rhythm", false):
		_pace_by_size(state, battle)
	if battle["status"] == "finished":
		_finish_battle(state)


## Toutes les campagnes de la carte (joueurs et cités du jeu) suivent le rythme selon la taille des
## armées : le plafond et la guerre de zone comptent BATTLE_LIMIT_TURNS et ZONE_AFTER_TURNS tours.
static func _pace_by_size(state: Dictionary, battle: Dictionary) -> void:
	Battle.pace_by_size(battle)
	var pace := Battle.turn_ms(battle)
	state["battle_limit_ms"] = BATTLE_LIMIT_TURNS * pace
	state["zone_after_ms"] = ZONE_AFTER_TURNS * pace


## Migration (guerre, 2026-12-07) : une campagne enregistrée au « rythme de siège » (×24, jusqu’à 72 h)
## passe au rythme normal. En marche, la bataille prendra le rythme selon la taille à l’arrivée. En plein
## siège, la bataille garde ses frappes, ses pertes et son temps moteur ; seul son tour raccourcit (même
## formule qu’une nouvelle bataille), le temps de siège écoulé est converti au nouveau rythme et les
## échéances (plafond, guerre de zone) sont recalculées. Aucune troupe n’est perdue. Renvoie true si la
## campagne a été convertie.
static func convert_legacy_rhythm(state: Dictionary) -> bool:
	var factor := int(state.get("battle_time_factor", 1))
	if not state.has("marches") or (state.get("size_rhythm", false) and factor <= 1):
		return false
	state.erase("battle_time_factor")
	state["size_rhythm"] = true
	var battle: Dictionary = state.get("battle", {})
	if state.get("status") != "besieging" or battle.is_empty() or battle.has("turn_ms"):
		return true
	var report := Battle.report(battle)
	var combatants := 0
	for role in Battle.ROLES:
		combatants += int(report["forces"][role]["survivors"])
	var pace := Battle.turn_seconds_for(combatants) * 1000
	battle["turn_ms"] = pace
	state["siege_elapsed_ms"] = Battle.real_ms_of(battle, int(battle["elapsed_ms"]))
	state["battle_limit_ms"] = maxi(BATTLE_LIMIT_TURNS * pace, int(state["siege_elapsed_ms"]) + pace)
	state["zone_after_ms"] = ZONE_AFTER_TURNS * pace
	return true


static func _zone_after_ms(state: Dictionary) -> int:
	return int(state.get("zone_after_ms", ZONE_AFTER_SECONDS * March.MS_PER_SECOND))


static func _enroll_opening_reinforcements(state: Dictionary) -> void:
	var battle: Dictionary = state["battle"]
	if battle["status"] == "active":
		_enroll_arrivals(state)
	elif battle["winner"] == "attacker" and state["reinforcements"].any(func(order: Dictionary) -> bool:
			return order["status"] == "marching" and order["march"]["status"] == "arrived"):
		# La garnison vide a clos le combat à sa création. Les renforts présents
		# peuvent encore prendre position avant la première frappe.
		battle["status"] = "active"
		battle["winner"] = ""
		if not _enroll_arrivals(state):
			battle["status"] = "finished"
			battle["winner"] = "attacker"


static func _reinforcement_step(state: Dictionary, limit: int) -> int:
	var step := limit
	for reinforcement in state["reinforcements"]:
		if reinforcement["status"] == "marching" and reinforcement["march"]["status"] == "marching":
			step = mini(step, March.next_step_ms(reinforcement["march"]))
	return step


static func _battle_step(state: Dictionary, limit: int) -> int:
	var step := _reinforcement_step(state, limit)
	if state.has("battle_limit_ms"):
		step = mini(step, int(state["battle_limit_ms"]) - _siege_elapsed(state))
	return step


static func _siege_elapsed(state: Dictionary) -> int:
	return int(state.get("siege_elapsed_ms", state["battle"]["elapsed_ms"]))


static func _elapse_battle(state: Dictionary, battle: Dictionary, step: int) -> int:
	var before := _siege_elapsed(state)
	if battle.has("turn_ms"):
		var target := Battle.engine_ms_at(battle, before + step)
		Battle.advance(battle, float(target - int(battle["elapsed_ms"])) / March.MS_PER_SECOND)
		if battle["status"] != "finished":
			return step
		return clampi(Battle.real_ms_of(battle, int(battle["elapsed_ms"])) - before, 0, step)
	# Bataille sans rythme propre (tests du moteur de siège) : un tour de référence par tour.
	Battle.advance(battle, float(before + step - int(battle["elapsed_ms"])) / March.MS_PER_SECOND)
	return int(battle["elapsed_ms"]) - before if battle["status"] == "finished" else step


static func _advance_battle(state: Dictionary, limit: int) -> int:
	var step := _battle_step(state, limit)
	var battle: Dictionary = state["battle"]
	var spent := _elapse_battle(state, battle, step)
	if state.has("siege_elapsed_ms"):
		state["siege_elapsed_ms"] = int(state["siege_elapsed_ms"]) + spent
	_add_time(state, spent)
	_advance_reinforcements(state, spent)
	if state.has("battle_limit_ms") and _siege_elapsed(state) >= int(state["battle_limit_ms"]):
		battle["status"] = "finished"
	if battle["status"] == "finished":
		_finish_battle(state)
	else:
		_enroll_arrivals(state)
	return spent


static func _advance_reinforcements(state: Dictionary, spent: int) -> void:
	for reinforcement in state["reinforcements"]:
		if reinforcement["status"] == "marching":
			March.advance_ms(reinforcement["march"], spent)


static func _enroll_arrivals(state: Dictionary) -> bool:
	var enrolled := false
	for reinforcement in state["reinforcements"]:
		var order: Dictionary = reinforcement["march"]
		if reinforcement["status"] == "marching" and order["status"] == "arrived":
			var army: Dictionary = order["army"]
			var joined := Battle.reinforce(state["battle"], reinforcement.get("side", "defender"), army["owner"], army["units"])
			reinforcement["status"] = "joined" if joined else "rejected"
			enrolled = enrolled or joined
	return enrolled


static func _finish_battle(state: Dictionary) -> void:
	var report := battle_report(state)
	var winner: String = report["winner"]
	var outcome := "draw"
	var ownership_change := {}
	if winner == "attacker":
		outcome = "victory"
		if state["tile"].get("kind") != "lair" and not state.get("blockade_fight", false):
			var lead: Dictionary = state["contingents"][0]
			var owner: String = state["defender"]["owner"]
			ownership_change = {
				"tile": state["target"], "from_owner": owner, "from_city": state["tile"].get("city", owner),
				"to_owner": lead["owner"], "to_city": lead["home_city"],
			}
	elif winner == "defender":
		outcome = "rout"
	if not state.get("blockade_fight", false) and (winner != "attacker" or state.get("defer_arrival", false)):
		var sources: Dictionary = report["forces"]["attacker"]["sources"]
		for i in state["contingents"].size():
			var contingent: Dictionary = state["contingents"][i]
			var source: Dictionary = sources.get(contingent["owner"], {})
			var returning: Dictionary = contingent.duplicate(true)
			returning["units"] = source.get("survivors", {})
			var wounded: Dictionary = returning.get("wounded", {})
			for unit in source.get("wounded", {}):
				wounded[unit] = int(wounded.get(unit, 0)) + int(source["wounded"][unit])
			returning["wounded"] = wounded
			if state.get("defer_arrival", false) or not returning["units"].is_empty() or not returning["wounded"].is_empty():
				var path: Dictionary = _outbound(state)[i] if state.has("marches") else state["march"]
				state["retreats"].append(March.return_from(path, returning, _clock_ms(state)))
	_recall_reinforcements(state, _clock_ms(state))
	state["result"] = {"outcome": outcome, "winner": winner, "ownership_change": ownership_change}
	_update_return_status(state)


static func _recall_reinforcements(state: Dictionary, at_ms: int) -> void:
	for reinforcement in state["reinforcements"]:
		if reinforcement["status"] in ["marching", "blocked", "rejected"]:
			var order: Dictionary = reinforcement["march"]
			state["retreats"].append(March.return_from(order, order["army"], at_ms))
			reinforcement["status"] = "recalled"


static func _update_return_status(state: Dictionary) -> void:
	state["status"] = "finished"
	for retreat in state["retreats"]:
		if retreat["status"] in ["marching", "waiting"]:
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
