extends RefCounted
## Les six cités partagent une échéance quotidienne, conservée dans la carte.

const Map = preload("res://scripts/territory_map.gd")
const Influence = preload("res://scripts/territory_influence.gd")
const DAY := 86_400
const MAX_LAND := 18
## Les bots suivent la règle d'influence des joueurs : ⌊habitants / 2⌋ + 2 × rang.
## Leur rang tient lieu de niveau d'Académie ; la population croît d'un habitant par jour.
const ACADEMY_RANK := 2
const START_POPULATION := 12
const MAX_POPULATION := 36
const DAILY_GROWTH := 1
const ESSENCE_RADIUS := 8
const DEFAULT_AGGRESSIVENESS := 0.12
const RAID_AGGRESSIVENESS := {"cendres": 0.65}
const RAID_MIN_THREAT := 0.30
const RAID_MAX_DAILY_CHANCE := 0.01
const RAID_COOLDOWN := 30 * DAY
const RAID_FORCE := {"garde": 18, "fusilier": 6}
const GARRISON := {"garde": 6}
const NEEDS := {"bois": 16.0, "herbes": 12.0, "cristaux": 4.0, "pierre": 16.0, "vivres": 24.0, "fer": 9.0}
const PRICES := {"bois": 7, "herbes": 4, "cristaux": 9, "pierre": 6, "vivres": 2, "fer": 8}


## Toutes les cotations d'un bien partagent le même écart minimal.
static func trade_prices(good: String, raw_buy: int, raw_sell: int) -> Vector2i:
	var reference: int = PRICES[good]
	return Vector2i(maxi(raw_buy, reference), clampi(raw_sell, 1, reference - 1))


static func ensure(atlas: Dictionary) -> void:
	if not atlas.has("bots_at"):
		var start := INF
		for seat: Dictionary in atlas["seats"].values():
			start = minf(start, seat["at"])
		atlas["bots_at"] = int(start)
	if not atlas.has("bot_tiles"):
		atlas["bot_tiles"] = {}
	for id: String in atlas["kingdoms"]:
		var bot: Dictionary = atlas["kingdoms"][id]
		if not bot.has("faction"):
			bot["faction"] = _faction(bot["id"], Map.profile_of(atlas))
		if not bot.has("aggressiveness") or (RAID_AGGRESSIVENESS.has(bot["id"]) \
				and not bot.has("raid_again_at") and bot["aggressiveness"] == DEFAULT_AGGRESSIVENESS):
			bot["aggressiveness"] = RAID_AGGRESSIVENESS.get(bot["id"], DEFAULT_AGGRESSIVENESS)
		if not bot.has("grievances"):
			bot["grievances"] = {}
		if not bot.has("population"):
			# Une ancienne carte garde ses terres : la population couvre au moins celles déjà tenues.
			var held := Influence.bot_lands(atlas, id).size()
			bot["population"] = maxi(START_POPULATION,
				Influence.residents_needed(held, 0, ACADEMY_RANK))
		if not bot.has("balance"):
			bot.merge(_economy(atlas, id, ""), true)


## Capacité d'influence d'une cité bot, avec la formule des joueurs.
static func land_capacity(bot: Dictionary) -> int:
	return Influence.capacity(int(bot.get("population", START_POPULATION)), ACADEMY_RANK)


static func next_tick(atlas: Dictionary) -> int:
	return int(atlas["bots_at"]) + DAY


static func _faction(city: String, geography: String) -> String:
	for spec: Array in Map.kingdoms(geography).values():
		if spec[0] == city:
			return spec[2]
	return "humains"


## Les réservations des deux sièges sont protégées. Les intentions d’un jour
## sont calculées ensemble, puis départagées par q et r croissants.
static func advance(atlas: Dictionary, timestamp: int) -> void:
	ensure(atlas)
	var capitals: Array = atlas["kingdoms"].keys()
	capitals.sort_custom(_axial_before)
	var reserved := {}
	for seat: Dictionary in atlas["seats"].values():
		for claim: Dictionary in seat["claims"].values():
			reserved[claim["tile"]] = true
	var essences := Map.essence_deposits(Map.profile_of(atlas))
	while next_tick(atlas) <= timestamp:
		var at := next_tick(atlas)
		var intentions := {}
		for capital: String in capitals:
			var people: Dictionary = atlas["kingdoms"][capital]
			people["population"] = mini(MAX_POPULATION, int(people["population"]) + DAILY_GROWTH)
		for capital: String in capitals:
			intentions[capital] = _plan_expansion(atlas, capital, reserved, essences)
		for capital: String in capitals:
			var id: String = intentions[capital].get("tile", "")
			if not id.is_empty() and not atlas["bot_tiles"].has(id):
				atlas["bot_tiles"][id] = capital
		for capital: String in capitals:
			Influence.update_bot(atlas, capital, ACADEMY_RANK, at)
		for capital: String in capitals:
			var bot: Dictionary = atlas["kingdoms"][capital]
			for essence: String in intentions[capital].get("essences", []):
				var winner: String = atlas["bot_tiles"].get(essence, "")
				if not winner.is_empty() and winner != capital:
					bot["grievances"][essence] = {"against": winner, "at": at}
			bot.merge(_economy(atlas, capital, bot["specialty"]), true)
		atlas["bots_at"] = at


static func market_capital(atlas: Dictionary, city: String) -> String:
	var kingdoms: Dictionary = atlas.get("kingdoms", {})
	for capital: String in kingdoms:
		if kingdoms[capital]["id"] == city:
			return capital
	return ""


static func market_balance(atlas: Dictionary, city: String, capital: String) -> Dictionary:
	# Seuls les appels sans carte peuvent utiliser les gisements du site d’origine.
	if atlas.is_empty():
		return _economy({}, capital, "")["balance"]
	var current := market_capital(atlas, city)
	if current.is_empty():
		return {}
	var bot: Dictionary = atlas["kingdoms"][current]
	return _economy(atlas, current, bot.get("specialty", ""))["balance"]


## Menace normalisée pour le siège courant, dont les productions sont en unités par heure.
static func threat(bot: Dictionary, production: Dictionary, defenses: int) -> float:
	var output := 0.0
	for good: String in NEEDS:
		output += maxf(0.0, float(production.get(good, 0.0)))
	output += maxf(0.0, float(production.get("ecus", 0.0)))
	var aggression := clampf(float(bot.get("aggressiveness", DEFAULT_AGGRESSIVENESS)), 0.0, 1.0)
	return aggression / (1.0 + output / 100.0 + 0.25 * maxi(0, defenses))


## Un tirage quotidien par bot, même quand plusieurs cases bordent son royaume.
static func can_raid(bot: Dictionary, capital: String, at: int, danger: float) -> bool:
	if danger < RAID_MIN_THREAT or at < int(bot.get("raid_again_at", 0)):
		return false
	var roll := float(("%s/%s" % [capital, at]).hash() % 100_000) / 100_000.0
	return roll < RAID_MAX_DAILY_CHANCE * danger


static func _economy(atlas: Dictionary, capital: String, specialty: String) -> Dictionary:
	var owned: Dictionary = atlas.get("bot_tiles", {})
	var plots: Dictionary = atlas.get("tiles", {})
	# Sans carte (client de vallée, ancienne sauvegarde), le profil actif fait foi.
	var geography := "" if atlas.is_empty() else Map.profile_of(atlas)
	var kingdoms: Dictionary = atlas.get("kingdoms", Map.kingdoms(geography))
	# Deux équipes par case rattachée. Une équipe peut aussi récolter dans chaque
	# gisement ordinaire libre du premier anneau de la capitale.
	var sites := {capital: 2.0}
	var unstable: Dictionary = atlas.get("kingdoms", {}).get(capital, {}).get("unstable", {})
	for id: String in owned:
		if owned[id] == capital:
			# Une terre instable produit moitié moins, comme chez les joueurs.
			sites[id] = 2.0 * (Map.UNSTABLE_YIELD if unstable.has(id) else 1.0)
	var center := Map.coordinates(capital)
	for step: Vector2i in Map.NEIGHBORS:
		var id := Map.key(center + step)
		if not owned.has(id) and not plots.has(id) and not kingdoms.has(id):
			var deposit := Map.deposit(id, geography)
			if NEEDS.has(deposit.get("resource")):
				sites[id] = 1
	var production := {}
	for id: String in sites:
		var deposit := Map.deposit(id, geography)
		if not deposit.is_empty():
			var resource: String = deposit["resource"]
			production[resource] = float(production.get(resource, 0.0)) + float(sites[id]) * float(deposit["richness"])
	if not NEEDS.has(specialty) or _specialty_profit(production, specialty) <= 0.0:
		var best := -INF
		for good: String in NEEDS:
			var profit := _specialty_profit(production, good)
			if profit > best:
				best = profit
				specialty = good
	production[specialty] = 1.5 * float(production.get(specialty, 0.0))
	var balance := {}
	for good: String in NEEDS:
		balance[good] = float(production.get(good, 0.0)) - NEEDS[good]
	return {"specialty": specialty, "production": production, "balance": balance}


static func _specialty_profit(production: Dictionary, good: String) -> float:
	return (1.5 * float(production.get(good, 0.0)) - NEEDS[good]) * PRICES[good]


static func _plan_expansion(atlas: Dictionary, capital: String, reserved: Dictionary, essences: Dictionary) -> Dictionary:
	var owned: Dictionary = atlas["bot_tiles"]
	var lands := [capital]
	for id: String in owned:
		if owned[id] == capital:
			lands.append(id)
	var bot: Dictionary = atlas["kingdoms"][capital]
	# Une cité n'étend pas son influence au-delà de ce que sa population peut tenir.
	if lands.size() - 1 >= mini(MAX_LAND, land_capacity(bot)):
		return {}
	lands.sort_custom(_axial_before)
	var center := Map.coordinates(capital)
	var first_steps := {}
	var frontier: Array[String] = []
	var fallback := ""
	var best := -INF
	for id: String in lands:
		for step: Vector2i in Map.NEIGHBORS:
			var point := Map.coordinates(id) + step
			var neighbor := Map.key(point)
			if first_steps.has(neighbor) or Map.distance(point, center) > ESSENCE_RADIUS \
					or not _free(atlas, reserved, neighbor):
				continue
			first_steps[neighbor] = neighbor
			frontier.append(neighbor)
			var deposit := Map.deposit(neighbor, Map.profile_of(atlas))
			var score := float(deposit["richness"]) * (1.5 if deposit["resource"] == bot["specialty"] else 1.0)
			if score > best:
				best = score
				fallback = neighbor
	var targets := {}
	for id: String in essences:
		if Map.distance(Map.coordinates(id), center) <= ESSENCE_RADIUS and _free(atlas, reserved, id):
			targets[id] = true
	# Le parcours en largeur trouve les essences accessibles depuis la frontière.
	# La plus proche guide le rattachement et les autres restent convoitées.
	var coveted: Array[String] = []
	var index := 0
	while index < frontier.size() and not targets.is_empty():
		var id := frontier[index]
		index += 1
		if targets.erase(id):
			if coveted.is_empty():
				fallback = first_steps[id]
			coveted.append(id)
		for step: Vector2i in Map.NEIGHBORS:
			var point := Map.coordinates(id) + step
			var neighbor := Map.key(point)
			if not first_steps.has(neighbor) and Map.distance(point, center) <= ESSENCE_RADIUS \
					and _free(atlas, reserved, neighbor):
				first_steps[neighbor] = first_steps[id]
				frontier.append(neighbor)
	return {"tile": fallback, "essences": coveted}


static func _free(atlas: Dictionary, reserved: Dictionary, id: String) -> bool:
	return Map.valid(id) and not atlas["tiles"].has(id) and not atlas["kingdoms"].has(id) \
		and not atlas["bot_tiles"].has(id) and not reserved.has(id) \
		and Map.terrain(Map.coordinates(id), Map.profile_of(atlas)) != "eau"


static func _axial_before(a: String, b: String) -> bool:
	var first := Map.coordinates(a)
	var second := Map.coordinates(b)
	return first.y < second.y if first.x == second.x else first.x < second.x
