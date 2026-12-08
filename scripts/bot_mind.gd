extends RefCounted
## État privé du conseil des cités, en solo et sur le serveur.

const KEY := "mind"
const RANDOM_KEY := "bot_random"
const DAY := 86_400
const MEMORY_HALF_LIFE := 24 * DAY
const MOOD_HALF_LIFE := 4 * DAY
const PEACE_RESPITE := 14 * DAY
const OFFENSIVE_WAR_LIMIT := 1
const HUMAN_THREAT_ACADEMY := 3
const SCORE_WINDOW := 14.0
const TRAITS := ["ambition", "prudence", "greed", "loyalty", "grudge"]
const PROFILES := {
	"aube": [0.30, 0.65, 0.40, 0.74, 0.30],
	"cendres": [0.42, 0.57, 0.68, 0.58, 0.48],
	"humains": [0.68, 0.45, 0.46, 0.48, 0.62],
}
const TRAIT_VARIATION := 0.24
const FACTS := {
	"aid": [0.36, 0.30, -0.12, -0.12],
	"trade": [0.018, 0.025, 0.0, -0.01],
	"attack": [-0.36, -0.18, 0.30, 0.34],
	"blockade": [-0.24, -0.12, 0.16, 0.24],
	"interception": [-0.27, -0.15, 0.19, 0.28],
	"declaration": [-0.32, 0.0, 0.27, 0.25],
	"betrayal": [-0.72, -0.10, 0.21, 0.65],
	"rivalry": [-0.12, 0.0, 0.0, 0.09],
}
const MOODS := ["prosperity", "fear", "anger"]


## La chaîne décimale conserve les 64 bits, même après un aller-retour JSON.
static func rng(atlas: Dictionary) -> RandomNumberGenerator:
	var stream := RandomNumberGenerator.new()
	var saved: Variant = atlas.get(RANDOM_KEY)
	if saved is String and saved.is_valid_int():
		stream.state = int(saved)
	else:
		var entropy := Crypto.new().generate_random_bytes(8)
		if entropy.size() == 8:
			stream.seed = entropy.decode_s64(0)
		else:
			stream.randomize()
		keep(atlas, stream)
	return stream


static func keep(atlas: Dictionary, stream: RandomNumberGenerator) -> void:
	atlas[RANDOM_KEY] = str(stream.state)


## À la création uniquement, ou pour bâtir une partie de test depuis un état initial.
static func seed_game(atlas: Dictionary, seed_value: int) -> void:
	var stream := RandomNumberGenerator.new()
	stream.seed = seed_value
	keep(atlas, stream)
	for bot: Dictionary in atlas.get("kingdoms", {}).values():
		bot.erase(KEY)


static func adopt(atlas: Dictionary) -> void:
	var bots: Dictionary = atlas.get("kingdoms", {})
	var capitals: Array = bots.keys()
	capitals.sort()
	var stream: RandomNumberGenerator
	for capital: String in capitals:
		var bot: Dictionary = bots[capital]
		# La vue réseau ne contient que le libellé public.
		if bot.has(KEY) or bot.has("attitude"):
			continue
		if stream == null:
			stream = rng(atlas)
		var traits := {}
		var base: Array = PROFILES.get(bot.get("faction"), PROFILES["humains"])
		for index in TRAITS.size():
			traits[TRAITS[index]] = float("%.2f" % clampf(float(base[index]) + stream.randf_range(-TRAIT_VARIATION, TRAIT_VARIATION), 0.08, 0.92))
		bot[KEY] = {"traits": traits, "relations": {}, "mood": {}, "peace": {}, "allies": {}, "cooldowns": {}}
	if stream != null:
		keep(atlas, stream)


static func trait_value(bot: Dictionary, id: String) -> float:
	return float(bot.get(KEY, {}).get("traits", {}).get(id, 0.5))


static func _faded(value: float, elapsed: int, half_life: int) -> float:
	return value * pow(0.5, maxf(0.0, float(elapsed)) / half_life)


## Une relation sans fait connu part de zéro. L’oubli suit l’horloge de la carte.
static func relation(bot: Dictionary, other: String, at: int) -> float:
	var row: Dictionary = bot.get(KEY, {}).get("relations", {}).get(other, {})
	var half_life := roundi(MEMORY_HALF_LIFE * lerpf(0.75, 1.25, trait_value(bot, "grudge")))
	return _faded(float(row.get("value", 0.0)), at - int(row.get("at", at)), half_life)


static func mood(bot: Dictionary, id: String, at: int) -> float:
	var row: Dictionary = bot.get(KEY, {}).get("mood", {})
	return _faded(float(row.get(id, 0.0)), at - int(row.get("at", at)), MOOD_HALF_LIFE)


static func note(atlas: Dictionary, receiver: String, actor: String, fact: String, at: int) -> void:
	var bot: Dictionary = atlas.get("kingdoms", {}).get(receiver, {})
	if not bot.has(KEY) or receiver == actor:
		return
	var effects: Array = FACTS[fact]
	var mind: Dictionary = bot[KEY]
	if not actor.is_empty():
		var memory := relation(bot, actor, at)
		var change := float(effects[0])
		if change < 0:
			change *= lerpf(0.7, 1.3, trait_value(bot, "grudge"))
		mind["relations"][actor] = {"value": clampf(memory + change, -1.0, 1.0), "at": at}
	var recent := {"at": at}
	for index in MOODS.size():
		var id: String = MOODS[index]
		recent[id] = clampf(mood(bot, id, at) + float(effects[index + 1]), 0.0, 1.0)
	mind["mood"] = recent


static func remember_peace(atlas: Dictionary, nation: String, foe: String, at: int) -> void:
	var mind: Dictionary = atlas.get("kingdoms", {}).get(nation, {}).get(KEY, {})
	if mind.has("peace"):
		mind["peace"][foe] = at


static func rearm_at(bot: Dictionary, foe: String) -> int:
	return int(bot.get(KEY, {}).get("peace", {}).get(foe, -PEACE_RESPITE)) + PEACE_RESPITE


static func remember_ally(atlas: Dictionary, nation: String, ally: String, at: int) -> void:
	var mind: Dictionary = atlas.get("kingdoms", {}).get(nation, {}).get(KEY, {})
	if mind.has("allies") and nation != ally:
		mind["allies"][ally] = at


static func attitude(bot: Dictionary, other: String, at: int) -> String:
	if bot.has("attitude"):
		return bot["attitude"]
	var trust := relation(bot, other, at)
	if trust <= -0.40:
		return "Hostile"
	if trust >= 0.25:
		return "Reconnaissante"
	if trust < -0.12 or mood(bot, "fear", at) > 0.38:
		return "Méfiante"
	return "Cordiale" if trust > 0.10 else "Réservée"


static func public_view(atlas: Dictionary, viewer: String, at: int) -> Dictionary:
	var kingdoms := {}
	for capital: String in atlas["kingdoms"]:
		var bot: Dictionary = atlas["kingdoms"][capital]
		var row := bot.duplicate()
		row.erase(KEY)
		row["attitude"] = attitude(bot, viewer, at)
		kingdoms[capital] = row
	return kingdoms


## Les actions trop loin du meilleur score sont écartées. Les autres gardent chacune une chance.
static func choose(options: Array, stream: RandomNumberGenerator) -> Dictionary:
	var best := -INF
	for option: Dictionary in options:
		best = maxf(best, float(option["score"]))
	var total := 0.0
	var weights: Array[float] = []
	for option: Dictionary in options:
		var weight := maxf(0.0, SCORE_WINDOW + float(option["score"]) - best)
		weights.append(weight)
		total += weight
	var roll := stream.randf() * total
	for index in options.size():
		roll -= weights[index]
		if roll < 0.0:
			return options[index]
	return options.back()


static func valid_save(atlas: Dictionary) -> bool:
	if atlas.has(RANDOM_KEY):
		var saved: Variant = atlas[RANDOM_KEY]
		if not saved is String or not saved.is_valid_int() or str(int(saved)) != saved:
			return false
	for bot: Dictionary in atlas["kingdoms"].values():
		if not bot.has(KEY):
			continue
		var mind: Variant = bot[KEY]
		if not mind is Dictionary:
			return false
		for field: String in ["traits", "relations", "mood", "peace", "allies", "cooldowns"]:
			if not mind.get(field) is Dictionary:
				return false
		for trait_id: String in TRAITS:
			if not _bounded(mind["traits"].get(trait_id), 0.08, 0.92):
				return false
		for row: Variant in mind["relations"].values():
			if not row is Dictionary or not _bounded(row.get("value"), -1.0, 1.0) or not _date(row.get("at")):
				return false
		for field: String in ["peace", "allies", "cooldowns"]:
			for at: Variant in mind[field].values():
				if not _date(at):
					return false
		if not mind["mood"].is_empty():
			if not _date(mind["mood"].get("at")):
				return false
			for mood_id: String in MOODS:
				if not _bounded(mind["mood"].get(mood_id), 0.0, 1.0):
					return false
	return true


static func _bounded(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= low and value <= high


static func _date(value: Variant) -> bool:
	return _bounded(value, 0, 9_007_199_254_740_991.0) and floorf(float(value)) == value
