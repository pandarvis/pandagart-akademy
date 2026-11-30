extends RefCounted

const SCENARIOS := {
	"foret": {
		"name": "Bois des Lanternes",
		"enemy": "Esprit des Lanternes",
		"description": "L’esprit bondit avant de se couvrir d’une brume protectrice.",
		"enemy_hp": 66,
		"reward": {"herbes": 24, "cristaux": 7},
		"pattern": [
			{"name": "Coup de griffes", "kind": "strike", "damage": 11, "armor": 0},
			{"name": "Bond spectral", "kind": "charge", "damage": 22, "armor": 0},
			{"name": "Brume des lanternes", "kind": "guard", "damage": 9, "armor": 7},
			{"name": "Balayage des ronces", "kind": "strike", "damage": 11, "armor": 0},
		],
	},
	"tour": {
		"name": "Tour du Voile",
		"enemy": "Gardien du Voile",
		"description": "Le gardien alterne sceaux de pierre, charges et lourdes frappes.",
		"enemy_hp": 112,
		"reward": {"bois": 30, "cristaux": 21},
		"pattern": [
			{"name": "Frappe du gardien", "kind": "strike", "damage": 13, "armor": 0},
			{"name": "Sceau de pierre", "kind": "guard", "damage": 14, "armor": 11},
			{"name": "Fracas de la tour", "kind": "charge", "damage": 30, "armor": 0},
			{"name": "Marteau de pierre", "kind": "strike", "damage": 21, "armor": 0},
		],
	},
}

const ORDERS := {
	"assaut": {"name": "Assaut", "description": "Frappe fort et subit la riposte entière."},
	"garde": {"name": "Garde", "description": "Frappe légèrement et réduit fortement la riposte."},
	"feinte": {"name": "Feinte", "description": "Traverse l’armure et interrompt les charges. Coup léger face aux autres attaques."},
	"rituel": {"name": "Rituel", "description": "Active le pouvoir du héros. Revient après deux autres ordres."},
}

const HEROES := {
	"flamme": {"name": "Maëlys Braisevive", "ability": "Brasier", "description": "Concentre de lourds dégâts en une seule frappe."},
	"runes": {"name": "Orren Scriptorune", "ability": "Rempart runique", "description": "Frappe et pose une barrière qui absorbe les dégâts jusqu’à épuisement."},
	"vie": {"name": "Liora Sèveclaire", "ability": "Sève vive", "description": "Frappe et soigne le groupe avant la riposte."},
	"givre": {"name": "Nérée Gelargent", "ability": "Gel soudain", "description": "Frappe et interrompt la riposte du tour."},
	"ombre": {"name": "Sélène Pasdombre", "ability": "Frappe précise", "description": "Traverse l’armure et inflige davantage de dégâts aux cibles protégées."},
}

const UNIT_TYPES := ["garde", "arcaniste", "eclaireur"]
const LOG_LIMIT := 8
const RITUAL_RECOVERY := 2
const MAX_UNIT_COUNT := 1_000_000_000


static func begin(site: String, hero: String, army: Dictionary) -> Dictionary:
	if not SCENARIOS.has(site) or not HEROES.has(hero):
		return {}
	var troops: Dictionary = {}
	for unit in UNIT_TYPES:
		var count: Variant = army.get(unit, 0)
		if not _whole_number(count, MAX_UNIT_COUNT):
			return {}
		troops[unit] = int(count)
	var scenario: Dictionary = SCENARIOS[site]
	var max_hp := _player_max_hp(troops)
	var log: Array[String] = ["%s se dresse devant le groupe." % scenario["enemy"]]
	var state := {
		"site": site,
		"hero": hero,
		"army": troops,
		"turn": 1,
		"status": "active",
		"player_hp": max_hp,
		"player_max_hp": max_hp,
		"enemy_hp": scenario["enemy_hp"],
		"enemy_max_hp": scenario["enemy_hp"],
		"barrier": 0,
		"ritual_cooldown": 0,
		"reward": {},
		"log": log,
	}
	_set_incoming(state, _intent(scenario, 1))
	return state


static func can_play(state: Dictionary, order: String) -> bool:
	return ORDERS.has(order) and state_valid(state) and state["status"] == "active" \
		and (order != "rituel" or int(state["ritual_cooldown"]) == 0)


static func play(state: Dictionary, order: String) -> bool:
	if not can_play(state, order):
		return false
	var scenario: Dictionary = SCENARIOS[state["site"]]
	var turn := int(state["turn"])
	var intent := _intent(scenario, turn)
	var army: Dictionary = state["army"]
	var guards := int(army["garde"])
	var arcanists := int(army["arcaniste"])
	var scouts := int(army["eclaireur"])
	var hp := int(state["player_hp"])
	var enemy_hp := int(state["enemy_hp"])
	var barrier := int(state["barrier"])
	var armor := int(intent["armor"])
	var retaliation := int(intent["damage"])
	var damage := 0
	var mitigation := 0
	var healed := 0
	var interrupted := false
	var order_name: String = ORDERS[order]["name"]
	match order:
		"assaut":
			damage = 10 + guards + 2 * arcanists + scouts
		"garde":
			damage = 5 + guards
			mitigation = mini(retaliation, ceili(retaliation * 0.67 + guards * 0.5))
		"feinte":
			damage = 5 + 2 * scouts
			if armor > 0 or intent["kind"] == "charge":
				damage += 4
			armor = 0
			interrupted = intent["kind"] == "charge"
		"rituel":
			var hero: String = state["hero"]
			order_name = HEROES[hero]["ability"]
			damage = 8 + 2 * arcanists
			match hero:
				"flamme":
					damage += 14
				"runes":
					barrier = maxi(barrier, _rune_barrier(guards))
				"vie":
					healed = mini(int(state["player_max_hp"]) - hp, 16 + 2 * arcanists)
				"givre":
					damage += 4
					interrupted = true
				"ombre":
					damage += 8 + 2 * scouts + (5 if armor > 0 else 0)
					armor = 0
	state["ritual_cooldown"] = RITUAL_RECOVERY if order == "rituel" else maxi(0, int(state["ritual_cooldown"]) - 1)
	var dealt := mini(enemy_hp, maxi(0, damage - armor))
	enemy_hp -= dealt
	state["enemy_hp"] = enemy_hp
	var details: Array[String] = [order_name, "%s dégâts infligés" % dealt]
	if healed > 0:
		hp += healed
		details.append("%s PV soignés" % healed)
	if enemy_hp > 0:
		if interrupted:
			details.append("riposte interrompue")
			retaliation = 0
		else:
			var absorbed := mini(barrier, retaliation - mitigation)
			barrier -= absorbed
			retaliation -= mitigation + absorbed
			if mitigation + absorbed > 0:
				details.append("%s dégâts bloqués" % (mitigation + absorbed))
			if retaliation > 0:
				details.append("%s dégâts subis" % mini(hp, retaliation))
		hp = maxi(0, hp - retaliation)
	state["player_hp"] = hp
	state["barrier"] = barrier
	_append_log(state, " · ".join(details))
	if enemy_hp == 0:
		state["status"] = "victory"
		state["reward"] = scenario["reward"].duplicate()
		_append_log(state, "Victoire · le butin est à vous.")
	elif hp == 0:
		state["status"] = "defeat"
		_append_log(state, "Défaite · le groupe se replie.")
	else:
		state["turn"] = turn + 1
	_set_incoming(state, _intent(scenario, turn + 1) if state["status"] == "active" else {})
	return true


static func state_valid(state: Variant) -> bool:
	if not state is Dictionary:
		return false
	var site: Variant = state.get("site")
	var hero: Variant = state.get("hero")
	if not site is String or not hero is String or not SCENARIOS.has(site) or not HEROES.has(hero):
		return false
	var troops: Variant = state.get("army")
	if not troops is Dictionary or troops.size() != UNIT_TYPES.size():
		return false
	for unit in UNIT_TYPES:
		if not _whole_number(troops.get(unit), MAX_UNIT_COUNT):
			return false
	var scenario: Dictionary = SCENARIOS[site]
	var player_max_hp := _player_max_hp(troops)
	var enemy_max_hp := int(scenario["enemy_hp"])
	if not _whole_number(state.get("player_max_hp"), player_max_hp) or int(state["player_max_hp"]) != player_max_hp:
		return false
	if not _whole_number(state.get("enemy_max_hp"), enemy_max_hp) or int(state["enemy_max_hp"]) != enemy_max_hp:
		return false
	if not _whole_number(state.get("player_hp"), player_max_hp) or not _whole_number(state.get("enemy_hp"), enemy_max_hp):
		return false
	if not _whole_number(state.get("turn"), enemy_max_hp * scenario["pattern"].size()) or int(state["turn"]) < 1:
		return false
	var max_barrier := _rune_barrier(int(troops["garde"])) if hero == "runes" else 0
	if not _whole_number(state.get("barrier"), max_barrier) or not _whole_number(state.get("ritual_cooldown"), RITUAL_RECOVERY):
		return false
	var log: Variant = state.get("log")
	if not log is Array or log.is_empty() or log.size() > LOG_LIMIT:
		return false
	for message in log:
		if not message is String or message.is_empty():
			return false
	var reward: Variant = state.get("reward")
	if not reward is Dictionary:
		return false
	var status: Variant = state.get("status")
	var player_hp := int(state["player_hp"])
	var enemy_hp := int(state["enemy_hp"])
	var intent: Dictionary = {}
	match status:
		"active":
			if player_hp == 0 or enemy_hp == 0 or not reward.is_empty():
				return false
			intent = _intent(scenario, int(state["turn"]))
		"victory":
			if player_hp == 0 or enemy_hp != 0 or not _valid_reward(reward, scenario["reward"]):
				return false
		"defeat":
			if player_hp != 0 or enemy_hp == 0 or not reward.is_empty():
				return false
		_:
			return false
	var incoming: Variant = state.get("incoming")
	var kind: Variant = state.get("incoming_kind")
	var damage := int(intent.get("damage", 0))
	var armor := int(intent.get("armor", 0))
	return incoming is String and incoming == _incoming_text(intent) and kind is String and kind == intent.get("kind", "") \
		and _whole_number(state.get("incoming_damage"), damage) and int(state["incoming_damage"]) == damage \
		and _whole_number(state.get("incoming_armor"), armor) and int(state["incoming_armor"]) == armor


static func _player_max_hp(army: Dictionary) -> int:
	return 40 + 5 * int(army["garde"]) + 3 * int(army["arcaniste"]) + 3 * int(army["eclaireur"])


static func _rune_barrier(guards: int) -> int:
	return 17 + 2 * guards


static func _intent(scenario: Dictionary, turn: int) -> Dictionary:
	var pattern: Array = scenario["pattern"]
	return pattern[(turn - 1) % pattern.size()]


static func _set_incoming(state: Dictionary, intent: Dictionary) -> void:
	state["incoming"] = _incoming_text(intent)
	state["incoming_kind"] = intent.get("kind", "")
	state["incoming_damage"] = intent.get("damage", 0)
	state["incoming_armor"] = intent.get("armor", 0)


static func _incoming_text(intent: Dictionary) -> String:
	if intent.is_empty():
		return ""
	var text := "%s · %s dégâts" % [intent["name"], intent["damage"]]
	if int(intent["armor"]) > 0:
		text += " · armure %s" % intent["armor"]
	if intent["kind"] == "charge":
		text += " · charge interruptible"
	return text


static func _append_log(state: Dictionary, message: String) -> void:
	var log: Array = state["log"]
	log.append(message)
	if log.size() > LOG_LIMIT:
		log.pop_front()


static func _valid_reward(reward: Dictionary, expected: Dictionary) -> bool:
	if reward.size() != expected.size():
		return false
	for resource in expected:
		if not _whole_number(reward.get(resource), expected[resource]) or int(reward[resource]) != expected[resource]:
			return false
	return true


static func _whole_number(value: Variant, maximum: int) -> bool:
	if value is int:
		return 0 <= value and value <= maximum
	if value is float:
		return is_finite(value) and 0.0 <= value and value <= maximum and floorf(value) == value
	return false
