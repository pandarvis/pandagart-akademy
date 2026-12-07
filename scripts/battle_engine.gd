extends RefCounted
## Bataille déterministe sans scène, horloge système ni hasard.

const Catalog = preload("res://scripts/army_catalog.gd")
const ArmyStats = preload("res://scripts/army_stats.gd")
const Progress = preload("res://scripts/hero_progress.gd")

const BASE_TURN_SECONDS := 300
const REFERENCE_INITIATIVE := 10
const DEFENDER_TERRITORY_DEFENSE := 2.0
const ATTACKER_BASE_MORTALITY := 30.0
const DEFENDER_BASE_MORTALITY := 15.0

# La simulation travaille à la milliseconde et au millième de point de stat.
# Les jauges entières préservent les mêmes échéances quand advance est fractionné.
const STAT_SCALE := 1000
const BASE_TURN_MS := BASE_TURN_SECONDS * 1000
const INITIATIVE_LIMIT := REFERENCE_INITIATIVE * STAT_SCALE * BASE_TURN_MS
const MORTALITY_LIMIT := 100 * STAT_SCALE
const ROLES := ["attacker", "defender"]
const COUNTS := ["initial", "reinforcements", "survivors", "dead", "wounded"]

# Rythme selon la taille : le moteur raisonne toujours en « temps moteur », où un
# tour de référence dure BASE_TURN_SECONDS. Une bataille qui porte turn_ms joue
# chaque tour en turn_ms millisecondes réelles. Les mêmes frappes se suivent dans
# le même ordre : seul le rythme change, jamais le vainqueur ni les pertes.
# Armées de masse (P2) : le tour dure 12 s × (soldats / 90)^0,75, entre 5 s et
# 18 min 20 s. 90 soldats (50 contre 40) jouent un tour en 12 s, 2 000 en environ
# 2 min et 20 000 en environ 11 min : une escarmouche
# dure quelques minutes, une bataille de dizaines de milliers quelques heures,
# jamais des jours. Sans turn_ms (anciennes sauvegardes), le tour garde sa durée
# de référence.
const RHYTHM_REFERENCE_COMBATANTS := 90
const RHYTHM_REFERENCE_SECONDS := 12.0
const MIN_TURN_SECONDS := 5
const MAX_TURN_SECONDS := 1100
# Compagnie : défense et bouclier s’opposent à chaque frappe une fois par
# compagnie de soldats engagés (army_units.gd). Le jeu engage ses batailles avec
# une compagnie de 10 soldats : 50 gardes contre 40 se battent exactement comme
# 5 contre 4 avec une compagnie d’un combattant, la valeur par défaut du moteur.
const MAX_COMPANY := 1000
# Plus long tour admis dans une sauvegarde : celui du rythme d’avant P2 (2 h).
const LEGACY_MAX_TURN_SECONDS := 7200


## Chaque camp fournit {units: {id: effectif}, owner?, allies?, context?,
## fortifications?, mortality_bonus?, infirmary_reduction?}.
## Le contexte suit ArmyStats. Le terrain du champ de bataille s'applique aux
## deux camps. Les fortifications du défenseur s'ajoutent aux technologies.
## Les bonus de mortalité et d'infirmerie sont exprimés en points de pourcentage.
## started_at est l'horodatage Unix en secondes fourni par l'appelant.
## company : soldats par compagnie (voir MAX_COMPANY), 1 par défaut.
static func begin(attacker: Dictionary, defender: Dictionary, terrain := "", started_at := 0,
		company := 1) -> Dictionary:
	var state := {
		"started_at": started_at, "elapsed_ms": 0, "terrain": terrain,
		"status": "active", "winner": "", "company": clampi(company, 1, MAX_COMPANY),
		"forces": {
			"attacker": _new_force("attacker", attacker, terrain),
			"defender": _new_force("defender", defender, terrain),
		},
	}
	_check_end(state)
	return state


## Durée réelle d'un tour, en secondes, pour l'effectif total engagé des deux
## camps. Croît comme l'effectif à la puissance 0,75 (racines carrées exactes en
## virgule flottante : même résultat sur toutes les machines).
static func turn_seconds_for(combatants: int) -> int:
	var root := sqrt(float(maxi(combatants, 1)) / RHYTHM_REFERENCE_COMBATANTS)
	return clampi(roundi(RHYTHM_REFERENCE_SECONDS * root * sqrt(root)), MIN_TURN_SECONDS, MAX_TURN_SECONDS)


## Soldats par compagnie de cette bataille (1 pour une bataille enregistrée avant P2).
static func company(state: Dictionary) -> int:
	return int(state.get("company", 1))


## Fixe le rythme d'une bataille qui commence d'après les combattants des deux
## camps à cet instant. Les renforts arrivés plus tard ne le changent pas.
static func pace_by_size(state: Dictionary) -> void:
	if int(state.get("elapsed_ms", 0)) != 0:
		return
	var combatants := 0
	for role in ROLES:
		combatants += _living_count(state["forces"][role])
	state["turn_ms"] = turn_seconds_for(combatants) * 1000


## Millisecondes réelles d'un tour de cette bataille.
static func turn_ms(state: Dictionary) -> int:
	return int(state.get("turn_ms", BASE_TURN_MS))


## Temps moteur atteint après real_ms millisecondes réelles de bataille.
static func engine_ms_at(state: Dictionary, real_ms: int) -> int:
	@warning_ignore("integer_division")
	return maxi(real_ms, 0) * BASE_TURN_MS / turn_ms(state)


## Première milliseconde réelle où le temps moteur engine_ms est atteint.
static func real_ms_of(state: Dictionary, engine_ms: int) -> int:
	var pace := turn_ms(state)
	@warning_ignore("integer_division")
	return (engine_ms * pace + BASE_TURN_MS - 1) / BASE_TURN_MS


## Durée réelle écoulée depuis le début de la bataille, en secondes.
static func real_seconds(state: Dictionary) -> float:
	return float(state["elapsed_ms"]) * turn_ms(state) / BASE_TURN_MS / 1000.0


## Fait avancer l'état sur place et le renvoie. Les secondes sont du temps
## moteur (un tour de référence = BASE_TURN_SECONDS) : sans rythme propre, c'est
## aussi le temps réel. Pour suivre une horloge réelle, convertir avec
## engine_ms_at(). Fournir des durées exprimables en millisecondes pour
## conserver une égalité exacte entre différents découpages.
## Un combat s'arrête à l'instant de sa dernière frappe, dans l'intervalle donné.
static func advance(state: Dictionary, seconds: float) -> Dictionary:
	if state.get("status") != "active" or not is_finite(seconds) or seconds <= 0.0:
		return state
	var remaining := roundi(seconds * 1000.0)
	var attacker: Dictionary = state["forces"]["attacker"]
	var defender: Dictionary = state["forces"]["defender"]
	while remaining > 0 and state["status"] == "active":
		var attack_rate := _initiative_rate(attacker)
		var defense_rate := _initiative_rate(defender)
		var step := _time_to_strike(attacker, attack_rate, remaining)
		step = _time_to_strike(defender, defense_rate, step)
		_fill_gauges(attacker, attack_rate, step)
		_fill_gauges(defender, defense_rate, step)
		state["elapsed_ms"] = int(state["elapsed_ms"]) + step
		remaining -= step
		if attacker["initiative"] >= INITIATIVE_LIMIT or defender["initiative"] >= INITIATIVE_LIMIT:
			_resolve(attacker, defender, company(state))
			_check_end(state)
	return state


## Ajoute les effectifs valides du propriétaire ou d'un allié déclaré.
## Renvoie true si un apport a été engagé. À appeler après avoir avancé jusqu'à
## l'heure d'arrivée des renforts. Chaque apport doit être appelé une seule fois.
static func reinforce(state: Dictionary, role: String, sender: String, units: Dictionary) -> bool:
	if state.get("status") != "active" or role not in ROLES or sender.is_empty():
		return false
	var force: Dictionary = state["forces"][role]
	if sender != force["owner"] and sender not in force["allies"]:
		return false
	return _enroll(force, sender, units, "reinforcements")


## Départs pour solde impayée : les effectifs engagés restent au bilan.
static func desert(state: Dictionary, owner: String, quantity: int) -> int:
	var remaining := quantity
	for role: String in ROLES:
		var source: Dictionary = state["forces"][role]["sources"].get(owner, {})
		remaining -= _withdraw(source, remaining, "deserted")
	if remaining < quantity and state["status"] == "active":
		_check_end(state)
	return quantity - remaining


static func withdraw_for_attrition(state: Dictionary, role: String, owner: String, quantity: int) -> int:
	var source: Dictionary = state["forces"][role]["sources"].get(owner, {})
	var lost := _withdraw(source, quantity, "attrition")
	if lost > 0 and state["status"] == "active":
		_check_end(state)
	return lost


static func _withdraw(source: Dictionary, quantity: int, reason: String) -> int:
	if source.is_empty():
		return 0
	var remaining := quantity
	var departed: Dictionary = source.get(reason, {})
	for key: String in ["survivors", "wounded"]:
		var units: Dictionary = source[key]
		for unit: String in Catalog.UNITS:
			var leaving := mini(int(units.get(unit, 0)), remaining)
			if leaving == 0:
				continue
			units[unit] = int(units[unit]) - leaving
			if units[unit] == 0:
				units.erase(unit)
			_add_count(departed, unit, leaving)
			remaining -= leaving
	if not departed.is_empty():
		source[reason] = departed
	return quantity - remaining


## Bilan indépendant de l'état, disponible pendant et après la bataille.
## winner contient le rôle du vainqueur. Une bataille terminée avec winner vide
## est une égalité. Les sources détaillent les mêmes comptes par type d'unité.
static func report(state: Dictionary) -> Dictionary:
	var forces := {}
	for role in ROLES:
		var force: Dictionary = state["forces"][role]
		var sources: Dictionary = force["sources"]
		var summary := {"owner": force["owner"], "sources": sources.duplicate(true)}
		for key in COUNTS:
			summary[key] = 0
			for source in sources.values():
				summary[key] += _sum_counts(source[key])
		forces[role] = summary
	return {
		"started_at": int(state["started_at"]), "duration_seconds": real_seconds(state),
		"status": state["status"], "winner": state["winner"], "forces": forces,
	}


static func valid_saved_state(state: Variant) -> bool:
	if not _valid_saved_battle(state) or not _whole(state.get("elapsed_ms")) or not state.get("terrain") is String:
		return false
	if state.has("turn_ms") and (not _whole(state["turn_ms"]) or state["turn_ms"] < 1
			or state["turn_ms"] > LEGACY_MAX_TURN_SECONDS * 1000):
		return false
	if state.has("company") and (not _whole(state["company"]) or state["company"] < 1 or state["company"] > MAX_COMPANY):
		return false
	for role in ROLES:
		var force: Dictionary = state["forces"][role]
		if force.get("role") != role or not force.get("allies") is Array \
				or not _valid_context(force.get("context")) or not force.get("interrupt_next_strike") is bool:
			return false
		for key in ["initiative", "hero_charge", "strikes", "hero_activations", "damage_carry", "mortality_carry", "barrier"]:
			if not _whole(force.get(key)):
				return false
		if force["initiative"] >= INITIATIVE_LIMIT or force["mortality_carry"] >= MORTALITY_LIMIT:
			return false
		for key in ["mortality_bonus", "infirmary_reduction", "morale_boost", "pending_damage", "shield_bypass_percent"]:
			if not _number(force.get(key)):
				return false
		if state["status"] == "active" and _living_count(force) == 0:
			return false
	return true


static func valid_saved_report(report_data: Variant) -> bool:
	if not _valid_saved_battle(report_data) or report_data["status"] != "finished" \
			or not _number(report_data.get("duration_seconds")) or report_data["duration_seconds"] < 0:
		return false
	for role in ROLES:
		var force: Dictionary = report_data["forces"][role]
		for key in COUNTS:
			var total := 0
			for source: Dictionary in force["sources"].values():
				total += _sum_counts(source[key])
			if not _whole(force.get(key)) or force[key] != total:
				return false
	return true


static func _valid_saved_battle(state: Variant) -> bool:
	if not state is Dictionary or state.get("status") not in ["active", "finished"] \
			or state.get("winner") not in ["", "attacker", "defender"] \
			or not _whole(state.get("started_at")) or state["started_at"] == 0 \
			or not state.get("forces") is Dictionary or state["forces"].size() != ROLES.size():
		return false
	for role in ROLES:
		var force: Variant = state["forces"].get(role)
		if not force is Dictionary or not force.get("owner") is String or force["owner"].is_empty() \
				or not force.get("sources") is Dictionary or not force["sources"].has(force["owner"]):
			return false
		for owner in force["sources"]:
			if not owner is String or owner.is_empty() or not _valid_saved_counts(force["sources"][owner]):
				return false
	return true


static func _valid_saved_counts(source: Variant) -> bool:
	if not source is Dictionary:
		return false
	for key in COUNTS + ["deserted", "attrition"]:
		if key in ["deserted", "attrition"] and not source.has(key):
			continue
		if not source.get(key) is Dictionary:
			return false
		for unit in source[key]:
			var count: Variant = source[key][unit]
			if not Catalog.UNITS.has(unit) or not _whole(count) or count > ArmyStats.MAX_UNIT_COUNT:
				return false
	for unit in Catalog.UNITS:
		var joined: int = int(source["initial"].get(unit, 0)) + int(source["reinforcements"].get(unit, 0))
		var accounted: int = int(source["survivors"].get(unit, 0)) + int(source["dead"].get(unit, 0)) + int(source["wounded"].get(unit, 0))
		accounted += int(source.get("deserted", {}).get(unit, 0))
		accounted += int(source.get("attrition", {}).get(unit, 0))
		if joined != accounted:
			return false
	return true


static func _valid_context(context: Variant) -> bool:
	if not context is Dictionary or not context.get("terrain", "") is String or not context.get("hero", "") is String:
		return false
	if context.has("hero_level") and (not _whole(context["hero_level"]) or context["hero_level"] < 1
			or context["hero_level"] > Progress.MAX_LEVEL):
		return false
	for key in ["technologies", "artifacts", "weapons"]:
		var modifiers: Variant = context.get(key, [])
		if not modifiers is Array:
			return false
		for modifier in modifiers:
			if not modifier is Dictionary:
				return false
			for field in ["conditions", "flat", "percent"]:
				if not modifier.get(field, {}) is Dictionary:
					return false
	return true


static func _whole(value: Variant) -> bool:
	return _number(value) and value >= 0 and value <= 9_007_199_254_740_991 and floorf(value) == value


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _new_force(role: String, spec: Dictionary, terrain: String) -> Dictionary:
	var context: Dictionary = spec.get("context", {}).duplicate(true)
	context["terrain"] = terrain
	if role == "defender":
		context["technologies"] = context.get("technologies", []) + spec.get("fortifications", []).duplicate(true)
	var owner: String = spec.get("owner", role)
	if owner.is_empty():
		owner = role
	var force := {
		"role": role, "owner": owner, "allies": spec.get("allies", []).duplicate(),
		"context": context, "sources": {},
		"mortality_bonus": float(spec.get("mortality_bonus", 0.0)),
		"infirmary_reduction": maxf(float(spec.get("infirmary_reduction", 0.0)), 0.0),
		"initiative": 0, "hero_charge": 0, "strikes": 0, "hero_activations": 0,
		"damage_carry": 0, "mortality_carry": 0, "barrier": 0, "morale_boost": 0.0,
		"pending_damage": 0.0, "shield_bypass_percent": 0.0, "interrupt_next_strike": false,
	}
	force["sources"][owner] = _new_source()
	force["hero_charge"] = int(_active(force).get("recharge", {}).get("initial", 0)) * BASE_TURN_MS
	_enroll(force, owner, spec.get("units", {}), "initial")
	return force


static func _new_source() -> Dictionary:
	return {"initial": {}, "reinforcements": {}, "survivors": {}, "dead": {}, "wounded": {}}


static func _enroll(force: Dictionary, sender: String, units: Dictionary, entry: String) -> bool:
	var groups := ArmyStats.effective_army(units, force["context"])
	var sources: Dictionary = force["sources"]
	var joined := false
	for unit in groups:
		var group: Dictionary = groups[unit]
		if group["stats"]["hp"] <= 0.0:
			continue
		if not sources.has(sender):
			sources[sender] = _new_source()
		var source: Dictionary = sources[sender]
		_add_count(source[entry], unit, group["count"])
		_add_count(source["survivors"], unit, group["count"])
		joined = true
	return joined


# L'attaque est la somme des attaques des combattants encore aptes à frapper.
# Défense, bouclier, initiative et efficacité sont des moyennes pondérées par
# l'effectif. Le défenseur reçoit toujours un bonus fixe de défense territoriale,
# ajouté après ArmyStats, même sur un terrain sans modificateur dans le catalogue.
static func _profile(force: Dictionary) -> Dictionary:
	var profile := {"attack": 0.0, "defense": 0.0, "shield": 0.0, "initiative": 0.0, "efficiency": 0.0}
	var sources: Dictionary = force["sources"]
	var senders := sources.keys()
	senders.sort()
	senders.erase(force["owner"])
	senders.push_front(force["owner"])
	var targets := []
	var total := 0
	var context: Dictionary = force["context"]
	var morale_boost: float = force["morale_boost"]
	for unit in Catalog.UNITS:
		var stats: Dictionary = {}
		var count := 0
		for sender in senders:
			var source: Dictionary = sources[sender]
			var alive := int(source["survivors"].get(unit, 0))
			if alive == 0:
				continue
			if stats.is_empty():
				stats = _unit_stats(unit, context, morale_boost)
			targets.append({"source": source, "unit": unit, "count": alive, "hp": maxi(_scaled(stats["hp"]), 1)})
			count += alive
		if count > 0:
			total += count
			for stat in profile:
				profile[stat] += stats[stat] * count
	for stat in ["defense", "shield", "initiative", "efficiency"]:
		profile[stat] /= maxi(total, 1)
	if force["role"] == "defender":
		profile["defense"] += DEFENDER_TERRITORY_DEFENSE
	profile["targets"] = targets
	profile["count"] = total
	return profile


static func _initiative_rate(force: Dictionary) -> int:
	return mini(_scaled(_profile(force)["initiative"]), INITIATIVE_LIMIT)


static func _time_to_strike(force: Dictionary, rate: int, limit: int) -> int:
	if rate == 0:
		return limit
	var missing := INITIATIVE_LIMIT - int(force["initiative"])
	return mini(limit, _whole_units(missing + rate - 1, rate))


static func _fill_gauges(force: Dictionary, rate: int, milliseconds: int) -> void:
	force["initiative"] = int(force["initiative"]) + rate * milliseconds
	var recharge: Dictionary = _active(force).get("recharge", {})
	if not recharge.is_empty():
		force["hero_charge"] = mini(int(recharge["max"]) * BASE_TURN_MS,
			int(force["hero_charge"]) + int(recharge["per_turn"]) * milliseconds)


# Les actifs pleins se déclenchent au prochain événement de frappe, quel que soit
# le camp prêt. Les protections et le moral s'appliquent avant les deux frappes
# simultanées. Les soins résorbent les dégâts partiels après les frappes.
static func _resolve(attacker: Dictionary, defender: Dictionary, soldiers := 1) -> void:
	var attack_effect := _activate_hero(attacker, defender)
	var defense_effect := _activate_hero(defender, attacker)
	var attack_profile := _profile(attacker)
	var defense_profile := _profile(defender)
	_strike(attacker, defender, attack_profile, defense_profile, soldiers)
	_strike(defender, attacker, defense_profile, attack_profile, soldiers)
	_heal(attacker, attack_effect)
	_heal(defender, defense_effect)


static func _active(force: Dictionary) -> Dictionary:
	return Catalog.HEROES.get(force["context"].get("hero", ""), {}).get("active", {})


## Effet de l’active renforcé selon le niveau du héros (hero_level du contexte, 1 par défaut) ;
## la recharge reste celle du catalogue.
static func _effect(force: Dictionary) -> Dictionary:
	var effect: Dictionary = _active(force).get("effect", {})
	if effect.is_empty():
		return effect
	return Progress.scaled_effect(effect, Progress.context_level(force["context"]))


# Les effets se mesurent sur la force menée au moment de l’activation : les
# dégâts bonus et la percée ajoutent une part de l’attaque totale à la frappe
# suivante, la barrière et le soin une part des PV totaux encore debout, le
# ralliement des points de moral (au-delà de 100, jusqu’au double de l’apport).
# L’apport du héros suit ainsi la taille de l’armée.
static func _activate_hero(force: Dictionary, enemy: Dictionary) -> Dictionary:
	var active := _active(force)
	if active.is_empty() or force["hero_charge"] < int(active["recharge"]["max"]) * BASE_TURN_MS:
		return {}
	force["hero_charge"] = 0
	force["hero_activations"] = int(force["hero_activations"]) + 1
	var effect: Dictionary = _effect(force).duplicate()
	var share := float(effect.get("percent", 0.0)) / 100.0
	match effect["kind"]:
		"bonus_damage":
			force["pending_damage"] = _profile(force)["attack"] * share
		"piercing_strike":
			force["shield_bypass_percent"] = clampf(effect["shield_bypass_percent"], 0.0, 100.0)
			force["pending_damage"] = _profile(force)["attack"] * share
		"barrier":
			force["barrier"] = maxi(int(force["barrier"]), _scaled(_total_hp(force) * share))
		"heal":
			effect["healing"] = _scaled(_total_hp(force) * share)
		"restore_morale":
			var amount := float(effect["amount"])
			force["morale_boost"] = minf(float(force["morale_boost"]) + amount, 2.0 * amount)
		"interrupt_retaliation":
			enemy["interrupt_next_strike"] = true
	return effect


## PV totaux des combattants encore debout, en points de stat.
static func _total_hp(force: Dictionary) -> float:
	var total := 0
	for group: Dictionary in _profile(force)["targets"]:
		total += int(group["count"]) * int(group["hp"])
	return float(total) / STAT_SCALE


# Le soin efface d’abord les dégâts partiels, puis relève des blessés de cette
# bataille (ordre du catalogue, propriétaire d’abord) tant qu’un combattant tient.
static func _heal(force: Dictionary, effect: Dictionary) -> void:
	if effect.get("kind") != "heal" or _living_count(force) == 0:
		return
	var healing := int(effect.get("healing", 0))
	var carried := int(force["damage_carry"])
	force["damage_carry"] = maxi(carried - healing, 0)
	healing -= mini(carried, healing)
	var senders: Array = force["sources"].keys()
	senders.sort()
	senders.erase(force["owner"])
	senders.push_front(force["owner"])
	for unit in Catalog.UNITS:
		if healing <= 0:
			return
		var hp := maxi(_scaled(_unit_stats(unit, force["context"], float(force["morale_boost"]))["hp"]), 1)
		for sender in senders:
			var source: Dictionary = force["sources"][sender]
			var raised := mini(int(source["wounded"].get(unit, 0)), _whole_units(healing, hp))
			if raised <= 0:
				continue
			healing -= raised * hp
			source["wounded"][unit] = int(source["wounded"][unit]) - raised
			if source["wounded"][unit] == 0:
				source["wounded"].erase(unit)
			_add_count(source["survivors"], unit, raised)


# ArmyStats borne le moral à 100 ; le ralliement du héros le dépasse le temps
# du combat, et ce surplus multiplie encore l’attaque et la défense.
static func _unit_stats(unit: String, context: Dictionary, morale_boost: float) -> Dictionary:
	if morale_boost <= 0.0:
		return ArmyStats.effective_unit(unit, context)
	var morale: Variant = context.get("morale")
	if not (morale is int or morale is float) or not is_finite(float(morale)):
		morale = Catalog.UNITS[unit]["stats"]["morale"]
	var raised := clampf(float(morale), 0.0, 100.0) + morale_boost
	var unit_context := context.duplicate()
	unit_context["morale"] = raised
	var stats := ArmyStats.effective_unit(unit, unit_context)
	if raised > 100.0:
		for key in ["attack", "defense"]:
			stats[key] *= raised / 100.0
	return stats


static func _strike(force: Dictionary, target: Dictionary, attack: Dictionary, defense: Dictionary, soldiers := 1) -> void:
	if force["initiative"] < INITIATIVE_LIMIT:
		return
	force["initiative"] = int(force["initiative"]) - INITIATIVE_LIMIT
	# L’interruption du héros adverse retient une part de cette frappe (toute la
	# frappe à 100 %, la valeur par défaut).
	var held := 0.0
	if force["interrupt_next_strike"]:
		force["interrupt_next_strike"] = false
		held = clampf(float(_effect(target).get("percent", 100.0)), 0.0, 100.0) / 100.0
		if held >= 1.0:
			return
	force["strikes"] = int(force["strikes"]) + 1
	var shield: float = defense["shield"] * (1.0 - float(force["shield_bypass_percent"]) / 100.0)
	# Les protections s’opposent une fois par compagnie : à effectifs ×10 et compagnie de 10, les
	# dégâts, les pertes et les effets des héros sont ×10 et le vainqueur ne change pas.
	var armor := (shield + float(defense["defense"])) * soldiers
	var damage := _scaled((maxf(attack["attack"] - armor, 0.0) + force["pending_damage"]) * (1.0 - held))
	force["pending_damage"] = 0.0
	force["shield_bypass_percent"] = 0.0
	var absorbed := mini(damage, int(target["barrier"]))
	target["barrier"] = int(target["barrier"]) - absorbed
	if damage > absorbed:
		_apply_damage(target, defense, damage - absorbed, _mortality(force, target, attack["efficiency"]))


static func _mortality(force: Dictionary, target: Dictionary, efficiency: float) -> int:
	# La base dépend du rôle de l'armée touchée.
	var is_defender: bool = target["role"] == "defender"
	var base := DEFENDER_BASE_MORTALITY if is_defender else ATTACKER_BASE_MORTALITY
	var infirmary: float = target["infirmary_reduction"] if is_defender else 0.0
	return _scaled(clampf(base + efficiency + force["mortality_bonus"] - infirmary, 0.0, 100.0))


# Les pertes suivent l'ordre du catalogue, puis le propriétaire et les alliés
# par identifiant. On arrondit les sorties et les morts à l'entier inférieur.
# Le reste en PV s'ajoute à la prochaine frappe qui inflige des dégâts. Les
# fractions de décès se cumulent dans le camp touché pour que les petites
# pertes contribuent à la mortalité.
static func _apply_damage(target: Dictionary, profile: Dictionary, damage: int, mortality: int) -> void:
	var remaining := int(target["damage_carry"]) + damage
	var living: int = profile["count"]
	for group in profile["targets"]:
		var hp: int = group["hp"]
		var lost := mini(group["count"], _whole_units(remaining, hp))
		if lost == 0:
			break
		remaining -= lost * hp
		living -= lost
		var credit := int(target["mortality_carry"]) + lost * mortality
		var dead := _whole_units(credit, MORTALITY_LIMIT)
		target["mortality_carry"] = credit % MORTALITY_LIMIT
		var source: Dictionary = group["source"]
		var unit: String = group["unit"]
		_add_count(source["dead"], unit, dead)
		_add_count(source["wounded"], unit, lost - dead)
		if lost == group["count"]:
			source["survivors"].erase(unit)
		else:
			source["survivors"][unit] = int(group["count"]) - lost
			break
	target["damage_carry"] = remaining if living > 0 else 0


static func _check_end(state: Dictionary) -> void:
	var surviving_roles := []
	for role in ROLES:
		for source in state["forces"][role]["sources"].values():
			if not source["survivors"].is_empty():
				surviving_roles.append(role)
				break
	if surviving_roles.size() < 2:
		state["status"] = "finished"
		state["winner"] = surviving_roles[0] if surviving_roles.size() == 1 else ""


static func _add_count(counts: Dictionary, unit: String, count: int) -> void:
	if count > 0:
		counts[unit] = int(counts.get(unit, 0)) + count


static func _sum_counts(counts: Dictionary) -> int:
	var total := 0
	for count in counts.values():
		total += int(count)
	return total


static func _scaled(value: float) -> int:
	return roundi(value * STAT_SCALE)


static func _whole_units(value: int, divisor: int) -> int:
	@warning_ignore("integer_division")
	return value / divisor


## Avance par échéance de frappe pour conserver les derniers événements, même
## pendant un rattrapage hors ligne. La résolution reste celle de advance().
static func advance_logged(state: Dictionary, seconds: float, journal: Array) -> void:
	var remaining := roundi(seconds * 1000.0)
	while remaining > 0 and state["status"] == "active":
		var step := remaining
		var before := {}
		for role in ROLES:
			var force: Dictionary = state["forces"][role]
			step = _time_to_strike(force, _initiative_rate(force), step)
			before[role] = [force["strikes"], force["hero_activations"], _living_count(force)]
		advance(state, step / 1000.0)
		remaining -= step
		for index in ROLES.size():
			var role: String = ROLES[index]
			var enemy: String = ROLES[1 - index]
			var force: Dictionary = state["forces"][role]
			var struck: bool = force["strikes"] > before[role][0]
			var activated: bool = force["hero_activations"] > before[role][1]
			if struck or activated:
				journal.append({"role": role, "struck": struck, "activated": activated,
					"losses": int(before[enemy][2]) - _living_count(state["forces"][enemy])})
				if journal.size() > 3:
					journal.pop_front()


static func _living_count(force: Dictionary) -> int:
	var total := 0
	for source in force["sources"].values():
		total += _sum_counts(source["survivors"])
	return total
