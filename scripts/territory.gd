extends RefCounted
## Territorial orders and economy for a map with one or two player seats.

const PopulationUnits = preload("res://scripts/population_units.gd")
const World = preload("res://scripts/world.gd")
const Map = preload("res://scripts/territory_map.gd")
const BotCouncil = preload("res://scripts/bot_council.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const Strategy = preload("res://scripts/strategy.gd")
const WarMap = preload("res://scripts/war_map.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const Format = preload("res://scripts/ui_format.gd")
const Influence = preload("res://scripts/territory_influence.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const Commerce = preload("res://scripts/commerce.gd")
const ArmyUnits = preload("res://scripts/army_units.gd")
const KEY := Map.SOLO_KEY
const POPULATION_STEP := 3600
const RAID_DELAY := 12 * 3600
const FOLLOW_UP_RAID := 36 * 3600
const SUPPLY_AMOUNT := 30_000
const ZONE_RADIUS := 2
const LOW_FOOD_HOURS := 6.0
const RICH_GRADE := 3
const SPECIALTIES := {"equilibre": "Équilibre", "vivres": "Repas", "bois": "Bois", "recherche": "Recherche"}
const BUILDINGS := {
	"scierie": {"name": "Scierie", "terrains": ["foret"], "icon": "bois",
		"detail": "Ouvre des postes sur le gisement et renforce la frontière alentour.", "price": {"bois": 18, "herbes": 5}, "seconds": 40},
	"ferme": {"name": "Ferme", "terrains": ["plaine"], "icon": "herbes",
		"detail": "Ouvre des postes supplémentaires sur le gisement de la plaine.", "price": {"bois": 15}, "seconds": 32},
	"carriere": {"name": "Carrière", "terrains": ["colline", "montagne"], "icon": "pierre",
		"detail": "Ouvre des postes supplémentaires pour extraire le gisement.", "price": {"bois": 28, "herbes": 8}, "seconds": 50},
	"guet": {"name": "Tour de guet", "terrains": ["colline", "montagne", "plaine", "foret", "lande"], "icon": "focus",
		"detail": "Repère les menaces des prochaines cases et fait rayonner la ville.", "price": {"bois": 16, "herbes": 4}, "seconds": 28},
	"fortin": {"name": "Fortin", "terrains": ["colline", "montagne", "plaine", "foret", "lande"], "icon": "lock",
		"detail": "Protège cette case et les cases voisines de la même ville.", "price": {"bois": 24, "herbes": 8}, "seconds": 47},
	"prevot": {"name": "Maison du prévôt", "terrains": ["plaine", "colline"], "icon": "cité",
		"detail": "Fonde un bourg, une petite ville qui peut rattacher ses propres terrains. Elle possède ses logements et sa réserve de vivres.",
		"price": {"bois": 36, "herbes": 8}, "seconds": 56},
	# Routes commerciales (commerce.gd) : chaque niveau du marché tient une route de plus depuis la capitale.
	"marche": {"name": "Marché", "terrains": ["colline", "montagne", "plaine", "foret", "lande"], "icon": "marché",
		"detail": "Ouvre une route commerciale par niveau. Les caravanes d’autres cités peuvent aussi venir y commercer.",
		"price": {"bois": 34, "herbes": 12}, "seconds": 55},
}
const RESEARCH_PRICE := {"bois": 12, "cristaux": 3}
const RESEARCH_EFFORT := 240.0
const BOURG_NAMES := {
	"1:1": "Bourg du Gué", "0:1": "Bourg des Halles", "-1:1": "Bourg de la Source",
	"2:1": "Bourg Lunaire", "-1:2": "Bourg des Granges",
}
const ORDER_ARITY := {"claim": 3, "build": 3, "upgrade": 2, "repair": 2, "specialty": 3, "supply": 2,
	"remedy": 2, "research": 1, "workers": 3, "rename": 3, "stabilize": 2, "accelerate_claim": 2}
const CLAIM_ACCELERATION_SHARE := 0.5
const CLAIM_ACCELERATION_MIN_SECONDS := 10
const CLAIM_ACCELERATION_BASE_PRICE := 25
const CLAIM_ACCELERATION_PRICE_PER_HEX := 4
const CLAIM_ACCELERATION_SECONDS_PER_ECU := 5.0
const INFLUENCE_SPENT := "influence_spent"
const LEGACY_YIELDS := {"scierie": 34.0, "carriere": 23.0, "ferme": 18.0}


static func prepare(world: World, at: int) -> Dictionary:
	return seat_view(map_state(world, at), "1")


static func new_map(at: int, two_seats := false, geography := Map.HISTORIC, bot_seed: Variant = null) -> Dictionary:
	var atlas := {"seats": {}, "tiles": {}, "cities": {}, "kingdoms": {}}
	Map.stamp(atlas, geography)
	var kingdoms := Map.kingdoms(geography)
	for id: String in kingdoms:
		atlas["kingdoms"][id] = {"id": kingdoms[id][0], "name": kingdoms[id][1], "faction": kingdoms[id][2]}
	for seat in (["1", "2"] if two_seats else ["1"]):
		var start: Array = Map.capitals(geography)[seat]
		var capital: String = start[0]
		atlas["seats"][seat] = {"capital": capital, "at": at, "population_at": at + POPULATION_STEP,
			"claims": {}, "work": {}, "supplies": {}, "research": {}, "surveyed": false, "deposit_staffing": true,
			Influence.RULE_KEY: Influence.RULE_VERSION}
		atlas["cities"][capital] = _settlement(start[1], World.STARTING_POPULATION, World.STARTING_FOOD_STOCK, seat)
		atlas["tiles"][capital] = _plot(capital, "academie", 1)
		atlas["tiles"][start[2]] = _plot(capital, "ferme", 1)
	if bot_seed != null:
		Bots.Mind.seed_game(atlas, int(bot_seed))
	Bots.ensure(atlas)
	return atlas


static func valid_solo_migration_input(atlas: Variant) -> bool:
	if not atlas is Dictionary:
		return false
	if atlas.has("seats"):
		return valid_map(atlas, ["1"])
	# Les anciennes cartes portent les ordres à la racine et n'ont pas de siège sur les villes.
	if not atlas.get("cities") is Dictionary:
		return false
	var cities: Dictionary = atlas["cities"].duplicate(true)
	for city in cities.values():
		if not city is Dictionary:
			return false
		city["seat"] = "1"
	var seat: Dictionary = atlas.duplicate()
	seat["capital"] = Map.ORIGIN
	return valid_map({"seats": {"1": seat}, "cities": cities, "tiles": atlas.get("tiles"), "kingdoms": {}}, ["1"])


static func valid_map(atlas: Variant, seats: Array) -> bool:
	if not atlas is Dictionary:
		return false
	for key in ["seats", "cities", "tiles", "kingdoms"]:
		if not atlas.get(key) is Dictionary:
			return false
	# Une géographie inconnue vient d’une version plus récente : la carte reste intacte.
	if not Map.valid_geography(atlas):
		push_warning("Carte territoriale · géographie inconnue : %s." % atlas[Map.GEOGRAPHY_KEY])
		return false
	if atlas["seats"].size() != seats.size():
		return false
	for city_id in atlas["cities"]:
		var settlement: Variant = atlas["cities"][city_id]
		if not city_id is String or not Map.valid(city_id) or not settlement is Dictionary or settlement.get("seat") not in seats:
			return false
		if not settlement.get("name") is String or not SPECIALTIES.has(settlement.get("specialty")):
			return false
		var population: Variant = settlement.get("population")
		var food: Variant = settlement.get("food")
		if not World.valid_number(population) or population < 0 or floorf(population) != population \
				or not World.valid_number(food) or food < 0.0 or food > World.MAX_SAVED_FOOD \
				or not settlement.get("hungry", false) is bool:
			push_warning("Carte territoriale · effectifs ou réserves invalides pour %s." % city_id)
			return false
		if settlement.has("convalescence") and not _valid_bourg_convalescence(atlas, city_id, settlement):
			return false
	for id in atlas["tiles"]:
		var plot: Variant = atlas["tiles"][id]
		if not id is String or not Map.valid(id) or not plot is Dictionary or not atlas["cities"].has(plot.get("city")):
			return false
		var kind: Variant = plot.get("building")
		if kind not in ["", "academie"] and not BUILDINGS.has(kind):
			return false
		var level: Variant = plot.get("level")
		if not World.valid_number(level) or floorf(level) != level or level < 0 or level > World.MAX_BUILDING_LEVEL \
				or (level == 0) != (kind == "") or not plot.get("damaged", false) is bool:
			return false
		if not Influence.valid_plot(plot) or (plot.has(Influence.SINCE) and plot["city"] == id):
			return false
		if plot.has("population") and (not World.valid_number(plot["population"]) or plot["population"] < 0
				or floorf(plot["population"]) != plot["population"]):
			return false
		if plot.has("raid_at") and not World.valid_number(plot["raid_at"]):
			return false
	for city_id in atlas["cities"]:
		if atlas["tiles"].get(city_id, {}).get("city") != city_id:
			return false
	for id in atlas["kingdoms"]:
		var kingdom: Variant = atlas["kingdoms"][id]
		if not id is String or not Map.valid(id) or atlas["tiles"].has(id) or not kingdom is Dictionary:
			return false
		if not kingdom.get("id") is String or not kingdom.get("name") is String:
			return false
		if not kingdom.get("faction", "") is String or not kingdom.get("specialty", "") is String \
				or not World.valid_number(kingdom.get("aggressiveness", 0)) \
				or not World.valid_number(kingdom.get("raid_again_at", 0)):
			return false
		for key in ["balance", "production"]:
			var values: Variant = kingdom.get(key, {})
			if not values is Dictionary or (key == "balance" and kingdom.has(key) and not kingdom.has("specialty")):
				return false
			for value in values.values():
				if not World.valid_number(value):
					return false
		var grievances: Variant = kingdom.get("grievances", {})
		if not grievances is Dictionary:
			return false
		for tile in grievances:
			var grievance: Variant = grievances[tile]
			if not tile is String or not Map.valid(tile) or not grievance is Dictionary \
					or not grievance.get("against") is String or not Map.valid(grievance["against"]) \
					or not World.valid_number(grievance.get("at")):
				return false
		var garrison: Variant = kingdom.get(Bots.GARRISON_KEY, {})
		if not garrison is Dictionary:
			return false
		for unit in garrison:
			var soldiers: Variant = garrison[unit]
			if not unit is String or not World.valid_number(soldiers) or soldiers < 0 or floorf(soldiers) != soldiers:
				return false
		var residents: Variant = kingdom.get("population", 0)
		var shaky: Variant = kingdom.get("unstable", {})
		if not World.valid_number(residents) or residents < 0 or floorf(residents) != residents or not shaky is Dictionary:
			return false
		for tile in shaky:
			if not tile is String or not Map.valid(tile) or not World.valid_number(shaky[tile]):
				return false
	var bot_tiles: Variant = atlas.get("bot_tiles", {})
	var bots_at: Variant = atlas.get("bots_at", 0)
	if not bot_tiles is Dictionary or not World.valid_number(bots_at) or bots_at < 0:
		return false
	for id in bot_tiles:
		if not id is String or not Map.valid(id) or atlas["tiles"].has(id) or atlas["kingdoms"].has(id) \
				or not atlas["kingdoms"].has(bot_tiles[id]) or Map.terrain(Map.coordinates(id), Map.profile_of(atlas)) == "eau":
			return false
	var pending := {}
	for seat in seats:
		var data: Variant = atlas["seats"].get(seat)
		if not data is Dictionary or atlas["cities"].get(data.get("capital"), {}).get("seat") != seat:
			return false
		if not World.valid_number(data.get("at")) or not World.valid_number(data.get("population_at")):
			return false
		if data["at"] <= 0 or floorf(data["at"]) != data["at"] or floorf(data["population_at"]) != data["population_at"] \
				or data["population_at"] <= data["at"] or not data.get("surveyed") is bool:
			return false
		if not data.get("deposit_staffing", false) is bool or not Influence.valid_seat(data):
			return false
		for queue in ["claims", "work", "supplies", "research"]:
			if not data.get(queue) is Dictionary:
				return false
		for city_id in data["claims"]:
			var claim: Variant = data["claims"][city_id]
			if atlas["cities"].get(city_id, {}).get("seat") != seat or not _valid_order(claim, "remaining"):
				return false
			var target: String = claim["tile"]
			if pending.has(target) or atlas["tiles"].has(target) or atlas["kingdoms"].has(target) or bot_tiles.has(target):
				return false
			pending[target] = true
		for city_id in data["work"]:
			var job: Variant = data["work"][city_id]
			if atlas["cities"].get(city_id, {}).get("seat") != seat or not _valid_order(job, "end"):
				return false
			if atlas["tiles"].get(job["tile"], {}).get("city") != city_id or not BUILDINGS.has(job.get("kind")):
				return false
			if job.get("action") not in ["build", "upgrade", "repair"]:
				return false
		for id in data["supplies"]:
			var job: Variant = data["supplies"][id]
			if atlas["cities"].get(id, {}).get("seat") != seat or not _valid_order(job, "end") or job["tile"] != id:
				return false
		if not data["research"].is_empty():
			if not _valid_order(data["research"], "remaining") or data["research"]["tile"] != data["capital"] \
					or data["surveyed"]:
				return false
	var wars: Variant = atlas.get("wars", {})
	if not wars is Dictionary:
		return false
	for campaign in wars.values():
		if not campaign is Dictionary or not campaign.get("state") is Dictionary \
				or not campaign["state"].get("status", "invited") is String:
			return false
	if seats == ["1"]:
		for campaign: Dictionary in wars.values():
			var state: Dictionary = campaign["state"]
			if state.get("target", campaign.get("target")) != campaign.get("target"):
				return false
			var battle: Variant = state.get("battle", {})
			if not battle is Dictionary or (not battle.is_empty() and not Battle.valid_saved_state(battle)):
				return false
	return Bots.valid_pace(atlas) and Bots.Mind.valid_save(atlas) and WarMap.valid_save(atlas)


static func _valid_bourg_convalescence(atlas: Dictionary, city_id: String, settlement: Dictionary) -> bool:
	var player: Variant = atlas["seats"].get(settlement["seat"])
	var waiting: Variant = settlement["convalescence"]
	if not player is Dictionary or city_id == player.get("capital") or not waiting is Dictionary:
		return false
	var count: Variant = waiting.get("count")
	var due: Variant = waiting.get("next_at")
	var at: Variant = player.get("at")
	return World.valid_number(count) and count >= 1 and count <= 9_007_199_254_740_991 and floorf(count) == count \
		and World.valid_number(due) and floorf(due) == due and World.valid_number(at) \
		and due > at and due <= at + World.SECONDS_PER_HOUR


static func _valid_order(order: Variant, progress: String) -> bool:
	return order is Dictionary and order.get("tile") is String and Map.valid(order["tile"]) \
		and World.valid_number(order.get("start")) and order["start"] > 0 \
		and floorf(order["start"]) == order["start"] and World.valid_number(order.get(progress)) \
		and (order[progress] > 0 if progress == "remaining" else
			order[progress] > order["start"] and floorf(order[progress]) == order[progress])


## Carte solo du monde. Sans carte enregistrée, en crée une dans `geography` :
## l’historique par défaut, la géographie courante pour une nouvelle partie
## (world_store.gd). Une ancienne carte à plat garde toujours l’historique.
static func map_state(world: World, at := -1, geography := Map.HISTORIC) -> Dictionary:
	var saved: Variant = world.strategy_data.get(KEY)
	if saved is Dictionary and saved.has("seats"):
		Bots.ensure(saved)
		# Guerre (2026-12-07) : état diplomatique et rythme normal des anciennes campagnes.
		WarMap.migrate(saved)
		if saved.has("wars") and not saved.has("war_effects"):
			saved["war_effects"] = WarMap.production_effects(saved)
		prepare_deposit_workers(world, saved, "1")
		return saved
	var atlas := new_map(world.now if at < 0 else at, false, Map.HISTORIC if saved is Dictionary else geography)
	world.strategy_data[KEY] = atlas
	if saved is Dictionary:
		# Keep existing solo hex saves playable, including work in progress.
		for key in ["at", "population_at", "claims", "work", "supplies", "research", "surveyed"]:
			atlas["seats"]["1"][key] = saved[key]
		atlas["tiles"] = saved["tiles"]
		atlas["cities"] = saved["cities"]
		for settlement: Dictionary in atlas["cities"].values():
			settlement["seat"] = "1"
		atlas["seats"]["1"]["deposit_staffing"] = false
		# Ancienne partie : délai complet de 24 h pour les cases déjà en excès.
		atlas["seats"]["1"].erase(Influence.RULE_KEY)
		atlas.erase("bots_at")
		for kingdom: Dictionary in atlas["kingdoms"].values():
			kingdom.erase("balance")
		Bots.ensure(atlas)
		prepare_deposit_workers(world, atlas, "1")
	return atlas


static func prepare_deposit_workers(world: World, atlas: Dictionary, seat: String) -> void:
	world.bind_deposit_map(atlas, seat)
	var player: Dictionary = atlas["seats"][seat]
	if player.get("deposit_staffing", false):
		return
	player["deposit_staffing"] = true
	var ids: Array = atlas["tiles"].keys()
	ids.sort()
	var geography := Map.profile_of(atlas)
	# Reconstitue au plus près l'ancien débit, avec les habitants libres.
	# Bois et pierre précèdent les fermes, dont la récolte entre désormais au stock de la cité.
	for building in LEGACY_YIELDS:
		for id: String in ids:
			var plot: Dictionary = atlas["tiles"][id]
			var settlement: Dictionary = atlas["cities"][plot["city"]]
			if settlement["seat"] != seat or plot["building"] != building or plot.get("damaged", false):
				continue
			var old_jobs := clampf(int(settlement["population"]) / (22_000.0 if plot["city"] == player["capital"] else 12_000.0), 0.0, 1.45)
			var grade := Map.quality(Map.coordinates(id), geography)
			var old_rate: float = LEGACY_YIELDS[building] * (0.68 + 0.16 * grade) * pow(int(plot["level"]), 0.78) * old_jobs
			if building == "ferme":
				old_rate *= PopulationUnits.COHORT
			var richness := float(Map.deposit(id, geography).get("richness", 0.0))
			if richness > 0.0 and old_rate > 0.0:
				var already: int = world.worker_assignments().get(id, 0)
				var wanted := mini(world.worker_slots(id), maxi(1, roundi(old_rate / richness)) * PopulationUnits.COHORT) - already
				world.assign_workers(id, mini(world.free_workers(), wanted))
	atlas["cities"][player["capital"]]["population"] = world.population
	atlas["cities"][player["capital"]]["food"] = world.resources["vivres"]


static func seat_view(atlas: Dictionary, seat: String, with_wars := true) -> Dictionary:
	var data: Dictionary = atlas["seats"][seat].duplicate()
	data["seat"] = seat
	Map.stamp(data, Map.profile_of(atlas))
	for key in ["tiles", "cities", "kingdoms", "bot_tiles"]:
		data[key] = atlas.get(key, {})
	data["war_effects"] = atlas.get("war_effects", {})
	if with_wars:
		data["wars"] = WarMap.seat_view(atlas, seat)
	var reserved := {}
	for player: Dictionary in atlas["seats"].values():
		for city_id: String in player["claims"]:
			reserved[player["claims"][city_id]["tile"]] = city_id
	data["reserved_claims"] = reserved
	return data


static func state(world: World) -> Dictionary:
	return prepare(world, world.now)


static func tile(world: World, id: String) -> Dictionary:
	return state(world)["tiles"].get(id, {})


static func city(world: World, id: String) -> Dictionary:
	return state(world)["cities"].get(id, {})


static func claim_sources(world: World, id: String) -> Array[String]:
	return claim_sources_in(state(world), id)


static func claim_sources_in(data: Dictionary, id: String) -> Array[String]:
	var choices: Array[String] = []
	if not Map.valid(id) or data["kingdoms"].has(id) or data["tiles"].has(id) \
			or data.get("bot_tiles", {}).has(id) or Map.terrain(Map.coordinates(id), Map.profile_of(data)) == "eau":
		return choices
	var point := Map.coordinates(id)
	for step: Vector2i in Map.NEIGHBORS:
		var owner: String = data["tiles"].get(Map.key(point + step), {}).get("city", "")
		if _owns_city(data, owner) and owner not in choices:
			choices.append(owner)
	return choices


static func pressure(world: World, city_id: String, id: String, academy := 0, data := {}) -> float:
	return _pressure(state(world) if data.is_empty() else data, world, city_id, id, academy)


static func _pressure(data: Dictionary, world: World, city_id: String, id: String, academy: int) -> float:
	var settlement: Dictionary = data["cities"].get(city_id, {})
	if settlement.is_empty():
		return 0.0
	var rank := _city_level(data, world, city_id, academy)
	var value := 0.64 + float(settlement["population"]) * 0.000015 + rank * 0.14
	var target := Map.coordinates(id)
	for step: Vector2i in Map.NEIGHBORS:
		var neighbor: Dictionary = data["tiles"].get(Map.key(target + step), {})
		if neighbor.get("city") == city_id and not neighbor.get("damaged", false):
			var building: String = neighbor.get("building", "")
			if BUILDINGS.has(building) and building != "prevot":
				value += (0.60 if building in ["guet", "fortin"] else 0.38) + 0.12 * int(neighbor["level"])
	return value


## Effort d’un rattachement : 38, plus 2 par pas entre la case et la ville qui la
## rattache (capitale ou bourg, plafond 95), plus 12 en montagne. La même règle vaut
## pour les deux sièges : seule compte la ville qui porte la revendication.
static func claim_effort(id: String, city_id: String, profile := "") -> float:
	var target := Map.coordinates(id)
	var grounds := Map.terrain(target, profile)
	var steps := Map.distance(target, Map.coordinates(city_id))
	return 38.0 + minf(steps * 2.0, 95.0) + (12.0 if grounds == "montagne" else 0.0)


## Effort affiché quand aucune ville n’est encore choisie : celui de la ville du siège
## la plus proche qui peut rattacher la case, sinon de sa ville la plus proche.
static func estimated_claim_effort(data: Dictionary, id: String) -> float:
	return claim_effort(id, nearest_claim_city(data, id), Map.profile_of(data))


static func nearest_claim_city(data: Dictionary, id: String) -> String:
	var candidates: Array = claim_sources_in(data, id)
	if candidates.is_empty():
		candidates = data["cities"].keys().filter(func(city_id: String) -> bool: return _owns_city(data, city_id))
	var target := Map.coordinates(id)
	var best: String = data["capital"]
	var best_steps := -1
	for city_id: String in candidates:
		var steps := Map.distance(target, Map.coordinates(city_id))
		if best_steps < 0 or steps < best_steps or (steps == best_steps and city_id == data["capital"]):
			best = city_id
			best_steps = steps
	return best


static func is_protected(world: World, id: String, data := {}) -> bool:
	return is_protected_in(state(world) if data.is_empty() else data, id)


static func is_protected_in(data: Dictionary, id: String) -> bool:
	return _nearby_building(data, id, "fortin")


static func has_watch(world: World, id: String, data := {}) -> bool:
	return _nearby_building(state(world) if data.is_empty() else data, id, "guet")


static func build_options(world: World, id: String, data := {}) -> Array[String]:
	var atlas: Dictionary = state(world) if data.is_empty() else data
	return _build_options(atlas["tiles"].get(id, {}), id, Map.profile_of(atlas))


static func _build_options(existing: Dictionary, id: String, profile := "") -> Array[String]:
	var options: Array[String] = []
	if existing.is_empty() or not String(existing["building"]).is_empty():
		return options
	var terrain := Map.terrain(Map.coordinates(id), profile)
	for building in BUILDINGS:
		if terrain in BUILDINGS[building]["terrains"]:
			options.append(building)
	return options


static func building_price(world: World, action: String, id: String, kind := "", data := {}) -> Dictionary:
	return _building_price((state(world) if data.is_empty() else data)["tiles"].get(id, {}), action, kind)


static func _building_price(existing: Dictionary, action: String, kind: String) -> Dictionary:
	if action != "build":
		kind = existing.get("building", "")
	var building: Dictionary = BUILDINGS.get(kind, {})
	if building.is_empty():
		return {}
	var price: Dictionary = building["price"].duplicate()
	var level := int(existing.get("level", 0))
	var factor := 0.55 if action == "repair" else (pow(1.65, level) if action == "upgrade" else 1.0)
	for resource in price:
		price[resource] = ceili(float(price[resource]) * factor)
	if action == "upgrade" and level >= 2:
		price["pierre"] = 4 * level * level
		price["ecus"] = 5 * level * level
	if action == "upgrade" and kind == "fortin":
		price["pierre"] = maxi(int(price.get("pierre", 0)), 8 * level)
		if level >= 3:
			price["fer"] = 8 * level
		if level >= 4:
			price["givre_de_scories"] = 3
	if action == "upgrade" and kind == "guet" and level >= 3:
		price["ambre_de_lisiere"] = level
		if level >= 4:
			price["foudre_de_veine"] = 2
	return price


static func building_duration(world: World, action: String, id: String, kind := "", data := {}) -> int:
	return _building_duration((state(world) if data.is_empty() else data)["tiles"].get(id, {}), action, kind)


static func _building_duration(existing: Dictionary, action: String, kind: String) -> int:
	var target := kind if action == "build" else String(existing.get("building", ""))
	var seconds := int(BUILDINGS.get(target, {}).get("seconds", 0))
	match action:
		"repair": return ceili(seconds * 0.65)
		"upgrade": return ceili(seconds * pow(1.4, int(existing.get("level", 0))))
	return seconds


static func building_blocker(world: World, action: String, id: String, data := {}) -> String:
	return _building_blocker(state(world) if data.is_empty() else data, world, action, id)


static func _building_blocker(data: Dictionary, world: World, action: String, id: String) -> String:
	var existing: Dictionary = data["tiles"].get(id, {})
	if existing.is_empty():
		return "Rattachez d’abord la case à une ville."
	if data["work"].has(existing["city"]):
		return "Un chantier territorial est déjà en cours pour cette ville."
	if action == "upgrade":
		if existing.get("damaged", false):
			return "Réparez le bâtiment avant de l'améliorer."
		if int(existing["level"]) >= World.MAX_BUILDING_LEVEL:
			return "Niveau 5 atteint."
		var target := int(existing["level"]) + 1
		var prerequisite := ""
		if target > world.building_level("academie"):
			prerequisite = "l’Académie de " + String(data["cities"][data["capital"]]["name"])
		elif existing["building"] != "prevot" and target > _city_level(data, world, existing["city"], 0):
			prerequisite = "la Maison du prévôt de " + String(data["cities"][existing["city"]]["name"])
		if not prerequisite.is_empty():
			return "Pour passer au niveau %d, améliorez d'abord %s." % [target, prerequisite]
		if existing["building"] in ["fortin", "guet"] and int(existing["level"]) >= 3:
			# Les frais de la cité sont affichés par l’action. Signale les
			# matériaux spécialisés que cette liste ne contient pas.
			var missing: PackedStringArray = []
			var price := _building_price(existing, action, "")
			for resource: String in price:
				if not World.RESOURCE_NAMES.has(resource) and not world.can_afford({resource: price[resource]}):
					missing.append("%s %s" % [ceili(price[resource] - float(world.resources[resource])), world.resource_name(resource)])
			if not missing.is_empty():
				return "À réunir · " + ", ".join(missing)
	return ""


static func food(world: World, city_id: String, data := {}) -> Dictionary:
	if data.is_empty():
		data = state(world)
	if city_id == data["capital"]:
		var made: float = world.production_rates()["vivres"] + yield_rates(world, data)["vivres"]
		var used := world.food_consumption_per_hour()
		return {"made": made, "used": used, "balance": made - used, "housing": world.housing_capacity()}
	return _economy(world, data).get(city_id, {})


## Gisement visible par le siège, avec ses postes, hommes et production par heure.
static func deposit(world: World, id: String, data := {}) -> Dictionary:
	return _deposit_view(id, state(world) if data.is_empty() else data,
		world.worker_assignments(), world.production_multipliers())


## Gisements occupés de la ville, indexés par case q:r.
static func exploited_deposits(world: World, city_id: String, data := {}) -> Dictionary:
	if data.is_empty():
		data = state(world)
	return _worked_deposits(world, data, city_id)


static func _worked_deposits(world: World, data: Dictionary, city_id := "", specialty := "") -> Dictionary:
	var result := {}
	var assignments := world.worker_assignments()
	var multipliers := world.production_multipliers()
	for id: String in assignments:
		var owner: String = data["tiles"].get(id, {}).get("city", "")
		if _owns_city(data, owner) and (city_id.is_empty() or city_id == owner):
			var site := _deposit_view(id, data, assignments, multipliers, specialty)
			if site.get("workers", 0) > 0:
				result[id] = site
	return result


static func _deposit_view(id: String, data: Dictionary, assignments: Dictionary, multipliers: Dictionary,
		specialty := "") -> Dictionary:
	var geography := Map.profile_of(data)
	var site := Map.deposit(id, geography)
	if site.is_empty():
		return {}
	var plot: Dictionary = data["tiles"].get(id, {})
	var owner: String = plot.get("city", "")
	var usable := _owns_city(data, owner)
	var slots := Map.deposit_slots(id, plot, geography) if usable else 0
	var workers := mini(slots, int(assignments.get(id, 0)))
	var resource: String = site["resource"]
	var output := {}
	if workers > 0:
		var chosen: String = data["cities"][owner]["specialty"] if specialty.is_empty() else specialty
		output = Map.deposit_output(id, plot, chosen, workers, geography)
	site.merge({"city": owner, "slots": slots, "workers": workers,
		"production": float(output.get(resource, 0.0)) * float(multipliers.get(resource, 1.0))
			* Map.production_multiplier(data, id)})
	return site


## Fiche d’un bourg du siège courant. En vallée, passer le monde et la seat_view du même siège.
## La zone comprend les terres du bourg et les deux anneaux autour de chacune. Les
## distances partent de la terre la plus proche. Les royaumes occupés sont des menaces.
static func zone_report(world: World, city_id: String, data := {}) -> Dictionary:
	if data.is_empty():
		data = state(world)
	if not data.has("seat") or city_id == data["capital"] or not _owns_city(data, city_id):
		return {}
	var settlement: Dictionary = data["cities"][city_id]
	var zone := _zone_tiles(data, city_id)
	var ids := zone.keys()
	ids.sort()
	var deposits := {}
	var essences := {}
	var threats: Array[Dictionary] = []
	var workers := 0
	var assignments := world.worker_assignments()
	var multipliers := world.production_multipliers()
	var geography := Map.profile_of(data)
	var essence_sites := Map.essence_deposits(geography)
	var lairs := Map.raid_sites(geography)
	var bot_distances := {}
	for id: String in ids:
		var distance: int = zone[id]
		if data["kingdoms"].has(id):
			bot_distances[id] = mini(distance, int(bot_distances.get(id, distance)))
			continue
		var bot_owner: String = data.get("bot_tiles", {}).get(id, "")
		if not bot_owner.is_empty():
			bot_distances[bot_owner] = mini(distance, int(bot_distances.get(bot_owner, distance)))
		var site := _deposit_view(id, data, assignments, multipliers)
		if not site.is_empty():
			site["distance"] = distance
			deposits[id] = site
			if essence_sites.has(id):
				essences[id] = site.duplicate()
			if site["city"] == city_id:
				workers += int(site["workers"])
		var plot: Dictionary = data["tiles"].get(id, {})
		var owner: String = plot.get("city", "")
		if distance == 1 and not owner.is_empty() and not _owns_city(data, owner):
			threats.append({"kind": "border", "tile": id, "distance": distance, "city": owner,
				"name": data["cities"][owner]["name"]})
		if id in lairs:
			var raid := {"kind": "raid", "tile": id, "distance": distance, "name": Map.title(id, geography)}
			if owner == city_id:
				raid["protected"] = is_protected_in(data, id)
				if plot.has("raid_at") and (plot.get("damaged", false) or _nearby_building(data, id, "guet")):
					raid["raid_at"] = plot["raid_at"]
			threats.append(raid)
	if not bot_distances.is_empty():
		var production := world.production_rates()
		var deposits_yield := yield_rates(world, data)
		for resource: String in deposits_yield:
			production[resource] += deposits_yield[resource]
		var defenses := world.building_level("mur")
		for plot: Dictionary in data["tiles"].values():
			if plot["building"] in ["fortin", "guet"] and _owns_city(data, plot["city"]) and not plot.get("damaged", false):
				defenses += int(plot["level"])
		for capital: String in bot_distances:
			var bot: Dictionary = data["kingdoms"][capital]
			threats.append({"kind": "kingdom", "tile": capital, "distance": bot_distances[capital],
				"id": bot["id"], "name": bot["name"], "faction": bot.get("faction", ""),
				"threat": Bots.threat(bot, production, defenses)})
	var population := int(settlement["population"])
	var stock := float(settlement["food"])
	var balance := float(food(world, city_id, data)["balance"])
	# Les postes sont ceux des terres du bourg. Leur affectation utilise le
	# réservoir d’habitants libres du siège, comme pour les autres gisements.
	return {"name": settlement["name"], "specialty": settlement["specialty"],
		"population": population, "workers": workers, "unassigned": maxi(0, population - workers),
		"food": {"stock": stock, "balance": balance, "hours": stock / -balance if balance < 0.0 else INF},
		"deposits": deposits, "essences": essences, "threats": threats}


static func _zone_tiles(data: Dictionary, city_id: String) -> Dictionary:
	var zone := {}
	for id: String in data["tiles"]:
		if data["tiles"][id]["city"] != city_id:
			continue
		var origin := Map.coordinates(id)
		for q in range(-ZONE_RADIUS, ZONE_RADIUS + 1):
			for r in range(-ZONE_RADIUS, ZONE_RADIUS + 1):
				var offset := Vector2i(q, r)
				var distance := Map.distance(offset)
				var neighbor := Map.key(origin + offset)
				if distance <= ZONE_RADIUS and Map.valid(neighbor):
					zone[neighbor] = mini(distance, int(zone.get(neighbor, distance)))
	return zone


## En priorité, ravitailler si le stock est inférieur ou égal à une livraison ou
## s’il reste six heures de vivres. À défaut, suivre la caravane, conseiller la
## spécialité vivres si elle aide ou surveiller la réserve. Puis pourvoir les
## postes vacants, repérer le gisement neutre de qualité 3 le plus proche et
## conseiller le bois si trois forêts riches sont acquises ou contiguës et que
## le changement laisse une autonomie de plus de six heures.
## Chaque conseil porte un ordre territorial ou une case à examiner.
static func zone_advice(world: World, city_id: String, data := {}) -> Array[Dictionary]:
	if data.is_empty():
		data = state(world)
	var report := zone_report(world, city_id, data)
	var advice: Array[Dictionary] = []
	if report.is_empty():
		return advice
	var reserve: Dictionary = report["food"]
	var low_food: bool = reserve["stock"] <= SUPPLY_AMOUNT or reserve["hours"] <= LOW_FOOD_HOURS
	if low_food or data["supplies"].has(city_id):
		advice.append(_food_advice(world, city_id, data, report))

	var unassigned: int = report["unassigned"]
	var available := mini(unassigned, world.free_workers())
	var work_site := ""
	var hires := 0
	var rich_site := ""
	var rich_distance := ZONE_RADIUS + 1
	var rich_forests := 0
	var pending: Dictionary = data["reserved_claims"]
	for id: String in report["deposits"]:
		var site: Dictionary = report["deposits"][id]
		var distance: int = site["distance"]
		var owned: bool = site["city"] == city_id
		if owned and Map.deposit_assignment_blocker(data["tiles"][id]).is_empty():
			var count := mini(available, int(site["slots"]) - int(site["workers"]))
			if count > hires:
				work_site = id
				hires = count
		if Map.quality(Map.coordinates(id), Map.profile_of(data)) < RICH_GRADE:
			continue
		var neutral: bool = site["city"].is_empty() and not pending.has(id)
		if site["resource"] == "bois" and (owned or (neutral and distance == 1)):
			rich_forests += 1
		if neutral and distance < rich_distance:
			rich_site = id
			rich_distance = distance

	if unassigned > 0:
		var idle := "%s sans poste" % Format.residents(unassigned)
		if hires > 0:
			advice.append({"text": "%s. Affectez-en %d à %s." % [idle, hires, Map.title(work_site, Map.profile_of(data))],
				"order": ["workers", work_site, str(hires)]})
		else:
			advice.append({"text": "%s. Examinez les postes du bourg." % idle, "focus": city_id})
	if not rich_site.is_empty():
		var resource := world.resource_name(report["deposits"][rich_site]["resource"]).to_lower()
		if rich_distance == 1 and not data["claims"].has(city_id):
			advice.append({"text": "Un gisement riche de %s est libre à %s. Rattachez cette case." % [resource, Map.title(rich_site, Map.profile_of(data))],
				"order": ["claim", rich_site, city_id]})
		else:
			advice.append({"text": "Repérez le gisement riche de %s à %s." % [resource, Map.title(rich_site, Map.profile_of(data))],
				"focus": rich_site})
	if not low_food and report["specialty"] != "bois" and rich_forests >= 3:
		var forecast := _forecast_bourg_food(world, data, city_id, "bois")
		if float(reserve["stock"]) > -float(forecast["balance"]) * LOW_FOOD_HOURS:
			var cost := float(reserve["balance"]) - float(forecast["balance"])
			var bonus := roundi((Map.SPECIALTY_BONUS - 1.0) * 100.0)
			advice.append({"text": ("La spécialité Bois donne +%d %% de production aux gisements de bois du bourg. " +
				"Elle coûte %s repas/h et laisse un solde de %s repas/h.") %
				[bonus, Format.decimal(cost), _signed_rate(forecast["balance"])],
				"order": ["specialty", city_id, "bois"]})
	if advice.is_empty():
		advice.append({"text": "Consultez les gisements et les postes du bourg.", "focus": city_id})
	return advice


static func _food_advice(world: World, city_id: String, data: Dictionary, report: Dictionary) -> Dictionary:
	var reserve: Dictionary = report["food"]
	var name: String = report["name"]
	var seconds_left: float = reserve["hours"] * World.SECONDS_PER_HOUR
	var warning := "Il reste %s repas à %s." % [Format.resource_quantity("vivres", reserve["stock"]), name]
	if reserve["stock"] <= 0.0:
		warning = "Le grenier de %s est vide." % name
	elif is_finite(seconds_left):
		warning = "Il reste %s de réserve à %s." % [Format.duration(ceili(seconds_left)), name]
	var capital: String = data["cities"][data["capital"]]["name"]
	if data["supplies"].has(city_id):
		var remaining := maxi(0, int(data["supplies"][city_id]["end"]) - world.now)
		var text := "%s La caravane livrera %s repas dans %s." % [warning, Format.grouped(SUPPLY_AMOUNT), Format.duration(remaining)]
		if remaining > seconds_left and reserve["stock"] > 0.0:
			text += " Elle arrivera après l’épuisement des réserves."
		return {"text": text, "focus": city_id}
	if world.resources["vivres"] >= SUPPLY_AMOUNT:
		var duration := _supply_duration(world, data, city_id)
		var text := "%s Envoyez %s repas depuis %s. Arrivée dans %s." % [warning, Format.grouped(SUPPLY_AMOUNT), capital, Format.duration(duration)]
		if duration > seconds_left and reserve["stock"] > 0.0:
			text += " La caravane arrivera après l’épuisement des réserves."
		return {"text": text, "order": ["supply", city_id]}
	var missing := SUPPLY_AMOUNT - float(world.resources["vivres"])
	warning += " Il manque %s repas à %s pour envoyer la caravane." % [Format.resource_quantity("vivres", missing), capital]
	if reserve["balance"] < 0.0 and report["specialty"] != "vivres" and report["population"] > 0:
		var forecast := _forecast_bourg_food(world, data, city_id, "vivres")
		var gain := float(forecast["balance"]) - float(reserve["balance"])
		return {"text": warning + " La spécialité Repas donne %s repas/h, pour un solde de %s repas/h." %
			[_signed_rate(gain), _signed_rate(forecast["balance"])], "order": ["specialty", city_id, "vivres"]}
	return {"text": warning + " Surveillez le grenier du bourg.", "focus": city_id}


static func _signed_rate(rate: float) -> String:
	return Format.signed(rate)


static func _supply_duration(world: World, data: Dictionary, id: String) -> int:
	var duration := 68 + Map.distance(Map.coordinates(id), Map.coordinates(data["capital"])) * 9
	if data["surveyed"]:
		duration = ceili(duration * 0.8)
	return ceili(duration * maxf(0.64, 1.0 - 0.08 * world.building_level("ecurie")))


static func yield_rates(world: World, data := {}) -> Dictionary:
	if data.is_empty():
		data = state(world)
	var result := {}
	for resource in world.resources:
		result[resource] = 0.0
	for site: Dictionary in _worked_deposits(world, data).values():
		var resource: String = site["resource"]
		if resource != "vivres" or site["city"] == data["capital"]:
			result[resource] += site["production"]
	return result


static func base_research_rate() -> float:
	return 0.66


static func research_rate(world: World, data := {}) -> float:
	return _research_rate(state(world) if data.is_empty() else data)


static func _research_rate(data: Dictionary) -> float:
	var result := base_research_rate()
	for id: String in data["cities"]:
		var settlement: Dictionary = data["cities"][id]
		if settlement["seat"] == data["seat"] and settlement["specialty"] == "recherche":
			result += 0.000045 * int(settlement["population"]) * Map.production_multiplier(data, id)
	return result


static func perform(world: World, order: Array) -> Dictionary:
	return perform_on_map(world, map_state(world), "1", order)


static func claim_acceleration(world: World, data: Dictionary, id: String) -> Dictionary:
	var city_id: String = data["reserved_claims"].get(id, "")
	var claim: Dictionary = data["claims"].get(city_id, {})
	if claim.is_empty() or data["tiles"].has(id):
		return {}
	var rate := _pressure(data, world, city_id, id, 0)
	if rate <= 0.0:
		return {}
	var reduction := float(claim["remaining"]) * CLAIM_ACCELERATION_SHARE
	var saved := reduction / rate
	if saved < CLAIM_ACCELERATION_MIN_SECONDS:
		return {}
	var steps := Map.distance(Map.coordinates(id), Map.coordinates(city_id))
	var price := CLAIM_ACCELERATION_BASE_PRICE + steps * CLAIM_ACCELERATION_PRICE_PER_HEX \
		+ ceili(saved / CLAIM_ACCELERATION_SECONDS_PER_ECU)
	return {"city": city_id, "effort": reduction, "seconds": floori(saved), "price": price}


static func _buy_influence(world: World, price: int) -> bool:
	if not world.spend({"ecus": price}):
		return false
	var spent := int(world.strategy_data.get(INFLUENCE_SPENT, 0))
	world.strategy_data[INFLUENCE_SPENT] = spent + price
	return true


static func perform_on_map(world: World, atlas: Dictionary, seat: String, order: Array) -> Dictionary:
	if not atlas["seats"].has(seat):
		return _failure("Ce siège ne dispose pas d’une cité.")
	if order.is_empty() or not order[0] is String or not ORDER_ARITY.has(order[0]):
		return _failure("Action inconnue.")
	var action: String = order[0]
	if order.size() != ORDER_ARITY[action]:
		return _failure("Nombre de paramètres invalide pour cet ordre territorial.")
	for index in range(order.size()):
		var argument: Variant = order[index]
		if not argument is String or (argument.length() > 32 and (action != "rename" or index != 2)):
			return _failure("Paramètre territorial invalide.")
	var data := seat_view(atlas, seat)
	var capital: String = data["capital"]
	var id: String = order[1] if order.size() > 1 else capital
	if not Map.valid(id):
		return _failure("Case inconnue.")
	if data["kingdoms"].has(id) or data["bot_tiles"].has(id):
		return _failure("Cette case est occupée par un royaume de la vallée.")
	var existing: Dictionary = data["tiles"].get(id, {})
	if action != "claim" and not existing.is_empty() and not _owns_city(data, existing["city"]):
		return _failure("Cette case relève d’une autre cité.")
	match action:
		"stabilize":
			var price := Influence.stabilize_price(existing, world.now)
			if price == 0:
				return _failure("Cette case ne peut pas être stabilisée maintenant.")
			if not Influence.report(atlas, seat, world.population, world.building_level("academie"))["missing"].has(id):
				return _failure("La population suffit de nouveau à tenir cette case.")
			if not _buy_influence(world, price):
				return _failure("La capitale manque d’écus pour stabiliser la case.")
			Influence.stabilize(existing, world.now)
			return _success("Le compte à rebours est suspendu pendant 24 h.")
		"accelerate_claim":
			var offer := claim_acceleration(world, data, id)
			if offer.is_empty():
				return _failure("Ce rattachement ne peut pas être accéléré maintenant.")
			if not _buy_influence(world, offer["price"]):
				return _failure("La capitale manque d’écus pour accélérer le rattachement.")
			data["claims"][offer["city"]]["remaining"] -= offer["effort"]
			return _success("Le rattachement est accéléré.")
		"rename":
			return _rename(data, id, order[2])
		"workers":
			if existing.is_empty() or Map.deposit(id, Map.profile_of(atlas)).is_empty():
				return _failure("Cette case n’offre aucun gisement exploitable.")
			var count := int(order[2])
			if str(count) != order[2] or count == 0 or absi(count) > world.population:
				return _failure("Nombre d’habitants invalide.")
			prepare_deposit_workers(world, atlas, seat)
			if count > 0:
				var blocker := worker_assignment_blocker(world, id, count)
				if not blocker.is_empty():
					return _failure(blocker)
				if world.assign_workers(id, count):
					return _success("Les habitants rejoignent le gisement.")
			elif world.release_workers(id, -count):
				return _success("Les habitants reviennent en ville.")
			return _failure("Il n’y a pas autant d’habitants affectés ici.")
		"claim":
			var city_id: String = order[2]
			if not _owns_city(data, city_id):
				return _failure("Cette ville ne relève pas de votre siège.")
			if city_id not in claim_sources_in(data, id):
				return _failure("La case doit être neutre et toucher le territoire de la ville.")
			if data["claims"].has(city_id):
				var claim: Dictionary = data["claims"][city_id]
				var target: String = claim["tile"]
				var remaining := _estimate(0, claim["remaining"], _pressure(data, world, city_id, target, 0))
				return _failure("%s rattache déjà %s. Encore %s." %
					[data["cities"][city_id]["name"], Map.title(target, Map.profile_of(data)), Format.duration(remaining)])
			if data["reserved_claims"].has(id):
				var claiming_city: String = data["reserved_claims"][id]
				if not _owns_city(data, claiming_city):
					return _failure("%s rattache %s. Vos armées peuvent continuer à la traverser." %
						[data["cities"][claiming_city]["name"], Map.title(id, Map.profile_of(data))])
				return _failure("%s rattache déjà ce terrain. Choisissez une autre case marquée d'un point doré." %
					data["cities"][claiming_city]["name"])
			data["claims"][city_id] = {"tile": id, "start": world.now, "remaining": claim_effort(id, city_id, Map.profile_of(data))}
			return _success("La ville étend son influence vers cette case.")
		"build", "upgrade", "repair":
			var blocker := _building_blocker(data, world, action, id)
			if not blocker.is_empty():
				return _failure(blocker)
			var kind: String = order[2] if action == "build" else existing["building"]
			if action == "build" and kind not in _build_options(existing, id, Map.profile_of(data)):
				return _failure("Ce bâtiment a besoin d’un autre emplacement.")
			if not BUILDINGS.has(kind) or (action == "repair" and not existing.get("damaged", false)):
				return _failure("Aucun chantier possible ici.")
			if not world.spend(_building_price(existing, action, kind)):
				return _failure("Les ressources à la capitale sont insuffisantes.")
			data["work"][existing["city"]] = {"tile": id, "kind": kind, "action": action,
				"start": world.now, "end": world.now + _building_duration(existing, action, kind)}
			return _success("Le chantier extérieur est lancé.")
		"specialty":
			if id == capital or not _owns_city(data, id) or not SPECIALTIES.has(order[2]):
				return _failure("Cette spécialité est réservée aux bourgs.")
			data["cities"][id]["specialty"] = order[2]
			return _success("Le prévôt réorganise le travail du bourg.")
		"supply":
			if id == capital or not _owns_city(data, id) or data["supplies"].has(id):
				return _failure("Un ravitaillement est déjà prévu ou la destination est inconnue.")
			if float(world.resources["vivres"]) < SUPPLY_AMOUNT:
				return _failure("Le grenier de la capitale manque de vivres.")
			world.resources["vivres"] -= SUPPLY_AMOUNT
			data["cities"][capital]["food"] = world.resources["vivres"]
			var duration := _supply_duration(world, data, id)
			data["supplies"][id] = {"tile": id, "start": world.now, "end": world.now + duration}
			return _success("Une caravane de vivres a quitté %s." % data["cities"][capital]["name"])
		"remedy":
			# Herbes contre la fièvre d’un bourg (hero_events.gd) : même trajet qu’un ravitaillement.
			if id == capital or not _owns_city(data, id):
				return _failure("Seul un de vos bourgs peut recevoir des herbes.")
			var arrives_at: int = world.now + _supply_duration(world, data, id)
			var blocker := HeroEvents.remedy_blocker(world, id, arrives_at)
			if not blocker.is_empty() or not HeroEvents.send_remedy(world, id, arrives_at):
				return _failure(blocker)
			return _success("Une caravane d’herbes a quitté %s." % data["cities"][capital]["name"])
		"research":
			if data["surveyed"] or not data["research"].is_empty():
				return _failure("Cette étude est déjà engagée.")
			if not world.spend(RESEARCH_PRICE):
				return _failure("Il manque des ressources pour l’étude.")
			atlas["seats"][seat]["research"] = {"tile": capital, "start": world.now, "remaining": RESEARCH_EFFORT}
			return _success("La cartographie runique est à l’étude.")
	return _failure("Action inconnue.")


static func worker_assignment_blocker(world: World, id: String, count: int) -> String:
	if ":" in id:
		var blocker := Map.deposit_assignment_blocker(world._controlled_deposit_plot(id))
		if not blocker.is_empty():
			return blocker
	var slots := world.worker_slots(id)
	if slots == 0:
		return "Ce bâtiment n’a aucun poste."
	var free_slots := slots - int(world.worker_assignments().get(id, 0))
	if free_slots <= 0:
		return "Tous les postes sont occupés ici. Choisissez un autre lieu de travail."
	if world.free_workers() <= 0:
		return "Personne n'est disponible. Dans Population, touchez − sur un autre lieu pour libérer un habitant."
	if count > free_slots:
		return "Il ne reste que %s poste(s) ici. Affectez moins d’habitants ou choisissez un autre lieu de travail." % Format.grouped(free_slots)
	if count > world.free_workers():
		return "Il ne reste pas assez d’habitants libres. Dans Population, touchez − sur un autre lieu pour en libérer."
	return ""


## Nom donné à la capitale d’un siège par le serveur à la création de la vallée (configuration locale
## du Mac mini) : mêmes règles que « Renommer » en jeu, qui reste possible ensuite.
static func name_capital(atlas: Dictionary, seat: String, requested: String) -> Dictionary:
	var view := {"cities": atlas["cities"], "kingdoms": atlas["kingdoms"], "seat": seat}
	return _rename(view, atlas["seats"][seat]["capital"], requested)


static func _rename(data: Dictionary, city_id: String, requested: String) -> Dictionary:
	if not _owns_city(data, city_id):
		return _failure("Cette ville ne relève pas de votre siège.")
	var controls := RegEx.create_from_string("[\\p{Cc}\\p{Cf}\\p{Zl}\\p{Zp}]")
	if controls.search(requested) != null:
		return _failure("Le nom ne peut contenir de caractères de contrôle.")
	var spaces := RegEx.create_from_string("\\p{Zs}+")
	var name := spaces.sub(requested, " ", true).strip_edges()
	if name.length() < 2 or name.length() > 24:
		return _failure("Le nom doit contenir de 2 à 24 caractères.")
	if _name_taken(data, name, city_id):
		return _failure("Une autre cité porte déjà ce nom.")
	data["cities"][city_id]["name"] = name
	return _success("La ville s’appelle désormais %s." % name)


static func _name_taken(data: Dictionary, name: String, except_id := "") -> bool:
	for group in ["cities", "kingdoms"]:
		for id: String in data[group]:
			if id != except_id and name.nocasecmp_to(data[group][id]["name"]) == 0:
				return true
	return false


static func advance(world: World, timestamp: int) -> Array[Dictionary]:
	return advance_on_map(world, map_state(world), "1", timestamp)


static func advance_on_map(world: World, atlas: Dictionary, seat: String, timestamp: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if atlas["seats"].size() == 1:
		run_map_clock(atlas, {seat: world}, timestamp, {seat: events},
			func(at: int) -> void: advance_city(world, atlas, seat, at, events))
	else:
		advance_city(world, atlas, seat, timestamp, events)
	return events


## Le serveur et le solo passent par les mêmes frontières de simulation.
static func run_map_clock(atlas: Dictionary, worlds: Dictionary, timestamp: int, events: Dictionary,
		advance_seats: Callable, next_city_event := Callable(), advance_deliveries := Callable()) -> void:
	Bots.ensure(atlas)
	var current := timestamp
	for player: Dictionary in atlas["seats"].values():
		current = mini(current, int(player["at"]))
		Influence.adopt(player, timestamp)
	WarMap.Attrition.migrate(atlas, current)
	if current == timestamp:
		advance_seats.call(timestamp)
		return
	Commerce.ensure(atlas)
	while current < timestamp:
		var bot_tick := Bots.next_tick(atlas)
		var next := WarMap.next_boundary(atlas, current, maxi(current, mini(timestamp, bot_tick)))
		# Les arrivées des caravanes des sièges peuvent payer la solde ou modifier les escortes.
		next = Commerce.next_boundary(atlas, current, next, worlds)
		if next_city_event.is_valid():
			next = next_city_event.call(current, next)
		var armies := WarMap.attrition_armies(atlas, worlds) + Commerce.attrition_escorts(atlas, current)
		next = WarMap.Attrition.next_boundary(atlas, worlds, armies, current, next, events)
		advance_seats.call(next)
		WarMap.Attrition.apply(atlas, worlds, armies, current, next)
		WarMap.advance(atlas, worlds, current, next, events)
		if atlas.has("wars"):
			atlas["war_effects"] = WarMap.production_effects(atlas)
		# Les recettes et les changements d’escorte prennent effet à l’heure du voyage.
		Commerce.advance(atlas, worlds, next, events, current)
		if advance_deliveries.is_valid():
			advance_deliveries.call(current, next, events)
		if next >= bot_tick:
			# Les cités du jeu suivent le rythme des sièges : leur Académie est relevée avant chaque tour.
			Bots.observe_players(atlas, worlds)
			Bots.advance(atlas, bot_tick,
				func(capital: String, expansion: Dictionary, at: int) -> bool:
					return BotCouncil.decide(atlas, worlds, events, capital, expansion, at))
			_pay_bot_armies(atlas)
			Commerce._apply_war(atlas, atlas[Commerce.KEY]["routes"], next, events)
		current = next
	# Une entrée en territoire ami à l'instant final rend immédiatement la grâce entière.
	WarMap.Attrition.next_boundary(atlas, worlds, WarMap.attrition_armies(atlas) + Commerce.attrition_escorts(atlas, current),
		current, current, events)
	for seat: String in worlds:
		_set_away_soldiers(worlds[seat], atlas, seat)


static func attrition_view(atlas: Dictionary, seat: String, at: int) -> Array:
	if atlas.has("attrition_view"):
		return atlas["attrition_view"]
	var rows := []
	for army: Dictionary in WarMap.attrition_armies(atlas) + Commerce.attrition_escorts(atlas, at):
		if army["owner"] != seat:
			continue
		var status := WarMap.Attrition.view(atlas, army, at)
		if not status.is_empty():
			rows.append(status.merged({"id": army["id"], "cell": army["cell"],
				"war": army.get("war", army["id"].get_slice("/", 1))}))
	return rows


static func advance_city(world: World, atlas: Dictionary, seat: String, timestamp: int, events: Array[Dictionary]) -> Dictionary:
	Bots.ensure(atlas)
	Influence.adopt(atlas["seats"][seat], timestamp)
	prepare_deposit_workers(world, atlas, seat)
	# Armées de masse (P2) : la capitale nourrit aussi ses soldats en campagne et ses escortes.
	_set_away_soldiers(world, atlas, seat)
	return world.advance_to(timestamp, func(produce_to: Callable) -> void:
		_advance_on_map(world, atlas, seat, timestamp, events, produce_to),
		_desert_away.bind(atlas, seat))


static func _set_away_soldiers(world: World, atlas: Dictionary, seat: String) -> void:
	world.strategy_data[World.SOLDIERS_AWAY_KEY] = WarMap.soldiers_of(atlas, seat) \
		+ Commerce.escort_size(Commerce.escorts(atlas, seat))


static func _desert_away(quantity: int, atlas: Dictionary, seat: String) -> int:
	var gone := Commerce.desert_escorts(atlas, seat, quantity)
	return gone + WarMap.desert(atlas, seat, quantity - gone)


static func _pay_bot_armies(atlas: Dictionary) -> void:
	var treasuries: Dictionary = Commerce.ensure(atlas)["treasuries"]
	var population_limit := Bots.pace_population(atlas)
	for capital: String in atlas["kingdoms"]:
		var bot: Dictionary = atlas["kingdoms"][capital]
		var holdings := 1 + Influence.bot_lands(atlas, capital).size()
		var away := WarMap.soldiers_of(atlas, capital, true) + Commerce.escort_size(Commerce.escorts(atlas, capital))
		treasuries[capital] = Bots.pay_army(bot, float(treasuries.get(capital, 0.0)), holdings, away, population_limit)


static func _advance_on_map(world: World, atlas: Dictionary, seat: String, timestamp: int,
		events: Array[Dictionary], produce_to: Callable) -> void:
	var data := seat_view(atlas, seat, false)
	var current := int(data["at"])
	var capital: Dictionary = data["cities"][data["capital"]]
	capital["food"] = world.resources["vivres"]
	if timestamp <= current:
		return
	var academy := world.building_level("academie")
	var upgrade := world.construction_at("academie")
	var level_at := int(upgrade.get("end", 0))
	var recovering := {}
	for id: String in data["cities"]:
		var settlement: Dictionary = data["cities"][id]
		if settlement["seat"] == seat and settlement.has("convalescence"):
			recovering[id] = settlement
	var player: Dictionary = atlas["seats"][seat]
	var grace := Influence.grace_from(player)
	# Une case assiégée reste tenue jusqu'à l'issue du siège, puis la règle reprend.
	var besieged := func(id: String) -> bool: return WarMap._busy_target(atlas, id)
	while current < timestamp:
		if level_at > 0 and current >= level_at:
			academy += 1
			level_at = 0
		var next := mini(timestamp, int(data["population_at"]))
		for settlement: Dictionary in recovering.values():
			next = mini(next, int(settlement["convalescence"]["next_at"]))
		if level_at > current:
			next = mini(next, level_at)
		var rates := {}
		for city_id in data["claims"]:
			var claim: Dictionary = data["claims"][city_id]
			var pace := _pressure(data, world, city_id, claim["tile"], academy)
			rates[city_id] = pace
			next = mini(next, _estimate(current, claim["remaining"], pace))
		for queue in ["work", "supplies"]:
			for job: Dictionary in data[queue].values():
				next = mini(next, int(job["end"]))
		var crossings := _supply_blockades(world, atlas, seat, current, next)
		for cell: String in crossings:
			next = mini(next, int(crossings[cell]["at"]))
		for existing: Dictionary in data["tiles"].values():
			var raid_at := int(existing.get("raid_at", 0))
			if raid_at > 0 and _owns_city(data, existing["city"]):
				next = mini(next, raid_at)
		var study: Dictionary = data["research"]
		var study_rate := _research_rate(data) if not study.is_empty() else 0.0
		if study_rate > 0.0:
			next = mini(next, _estimate(current, study["remaining"], study_rate))
		# Alerte et perte d'une case instable tombent à leur heure, même hors ligne.
		var influence_due := Influence.next_deadline(atlas, seat, current)
		if influence_due > 0:
			next = mini(next, influence_due)
		# Un bourg affaibli par une fièvre manquée retrouve sa production à l’heure dite.
		next = mini(next, HeroEvents.next_boundary(world, current, timestamp))

		next = clampi(next, current, timestamp)
		var seconds := next - current
		var hours := seconds / 3600.0
		var economy := _economy(world, data, current)
		for city_id in economy:
			var flow: Dictionary = economy[city_id]
			var settlement: Dictionary = data["cities"][city_id]
			settlement["food"] = clampf(float(settlement["food"]) + flow["balance"] * hours, 0, flow["capacity"])
		for city_id in rates:
			data["claims"][city_id]["remaining"] -= seconds * rates[city_id]
		if study_rate > 0.0:
			study["remaining"] -= seconds * study_rate
		# La production utilise l'état des cases avant les événements de cette échéance.
		produce_to.call(next)
		current = next
		for id: String in crossings:
			var gate: Dictionary = crossings[id]
			if int(gate["at"]) == current:
				if data["supplies"].has(id):
					data["supplies"][id]["returning"] = true
					data["supplies"][id]["end"] = gate["return_at"]
				else:
					HeroEvents.turn_back_remedy(world, int(gate["return_at"]))
				WarMap.Blockades.notice(atlas, {seat: world}, gate["cell"], [seat],
					"Caravane refoulée par un blocus", current, {seat: events})
		_finish_orders(world, data, current, events)
		_admit_bourg_convalescents(data, recovering, current, events)
		world.sync_deposit_workers()
		if current >= int(data["population_at"]):
			# L'influence lit la population de la cité aux mêmes échéances, même hors ligne.
			capital["population"] = world.population
			_change_population(data, _economy(world, data, current), current, events)
			data["population_at"] = current + POPULATION_STEP
		# La capacité d'influence suit la population à chaque échéance.
		var influence := Influence.update(atlas, seat, world.population, world.building_level("academie"),
			current, grace, besieged)
		if not influence.is_empty():
			events.append_array(influence)
			world.sync_deposit_workers()
	capital["food"] = world.resources["vivres"]
	Influence.settle_grace(player, current)
	player["at"] = current
	for key in ["population_at", "research", "surveyed"]:
		player[key] = data[key]


static func activity_rows(world: World, data := {}) -> Array[Dictionary]:
	if data.is_empty():
		data = state(world)
	var jobs: Array[Dictionary] = []
	for city_id in data["claims"]:
		var claim: Dictionary = data["claims"][city_id]
		var end := _estimate(world.now, claim["remaining"], _pressure(data, world, city_id, claim["tile"], 0))
		jobs.append(_activity(claim, end, "Influence · " + Map.title(claim["tile"], Map.profile_of(data))))
	for job: Dictionary in data["work"].values():
		jobs.append(_activity(job, job["end"], String(BUILDINGS[job["kind"]]["name"]) + " · Chantier"))
	for job: Dictionary in data["supplies"].values():
		jobs.append(_activity(job, job["end"], "Ravitaillement · " + String(data["cities"][job["tile"]]["name"])))
	if not data["research"].is_empty():
		var research: Dictionary = data["research"]
		jobs.append(_activity(research, _estimate(world.now, research["remaining"], _research_rate(data)), "Cartographie runique"))
	return jobs


static func _activity(job: Dictionary, end: int, title: String) -> Dictionary:
	return {"category": "territoires", "id": job["tile"], "title": title, "start": job["start"], "end": end}


static func _supply_blockades(world: World, atlas: Dictionary, seat: String, from: int, limit: int) -> Dictionary:
	var crossings := {}
	if WarMap.Blockades.rows(atlas).is_empty():
		return crossings
	var player: Dictionary = atlas["seats"][seat]
	var supplies: Dictionary = player["supplies"]
	for id: String in supplies:
		var job: Dictionary = supplies[id]
		if not job.get("returning", false):
			var gate := Commerce.delivery_blockade(atlas, seat, player["capital"], id,
				int(job["start"]), int(job["end"]), from, limit)
			if not gate.is_empty():
				crossings[id] = gate
	var fever := HeroEvents.fever_view(world)
	var remedy: Dictionary = fever.get("remedy", {})
	if fever.get("status") == "active" and not remedy.is_empty():
		var city: String = fever["city"]
		var gate := Commerce.delivery_blockade(atlas, seat, player["capital"], city,
			int(remedy["sent_at"]), int(remedy["arrives_at"]), from, limit)
		if not gate.is_empty():
			crossings["remedy"] = gate
	return crossings


static func _finish_orders(world: World, data: Dictionary, current: int, events: Array[Dictionary]) -> void:
	for city_id in data["claims"].keys():
		var claim: Dictionary = data["claims"][city_id]
		if float(claim["remaining"]) <= 0.00001:
			var id: String = claim["tile"]
			data["tiles"][id] = _plot(city_id)
			data["claims"].erase(city_id)
			events.append(_event("Rattachement · " + Map.title(id, Map.profile_of(data)), "Cette case rejoint " + String(data["cities"][city_id]["name"]) + ".", current))
	for city_id in data["work"].keys():
		var job: Dictionary = data["work"][city_id]
		if int(job["end"]) <= current:
			_finish_building(data, city_id, job, current, events)
			data["work"].erase(city_id)
	for id in data["supplies"].keys():
		if int(data["supplies"][id]["end"]) <= current:
			if data["supplies"][id].get("returning", false):
				world.resources["vivres"] += SUPPLY_AMOUNT
				data["cities"][data["capital"]]["food"] = world.resources["vivres"]
				events.append(_event("Caravane de vivres rentrée", "Le chargement est de retour à la capitale.", current))
			else:
				var detail := deliver_bourg_food(world, data, data["capital"], id, SUPPLY_AMOUNT)
				events.append(_event("Caravane arrivée · " + String(data["cities"][id]["name"]), detail, current))
				HeroEvents.note_caravan(world, current)
			data["supplies"].erase(id)
	for id in data["tiles"]:
		var existing: Dictionary = data["tiles"][id]
		if int(existing.get("raid_at", 0)) > 0 and int(existing["raid_at"]) <= current and _owns_city(data, existing["city"]):
			existing.erase("raid_at")
			if _nearby_building(data, id, "fortin"):
				events.append(_event("Raid repoussé · " + Map.title(id, Map.profile_of(data)), "Le fortin a protégé l’exploitation.", current))
			elif existing.get("damaged", false):
				var repair: Dictionary = data["work"].get(existing["city"], {})
				if repair.get("tile", "") != id or repair.get("action", "") != "repair":
					data["tiles"][id] = _plot(existing["city"])
					events.append(_event("Exploitation détruite · " + Map.title(id, Map.profile_of(data)), "La ville conserve la case et peut y reconstruire.", current))
			else:
				existing["damaged"] = true
				existing["raid_at"] = current + FOLLOW_UP_RAID
				events.append(_event("Exploitation endommagée · " + Map.title(id, Map.profile_of(data)), "Réparez ou fortifiez la case avant le prochain raid.", current))
	var research: Dictionary = data["research"]
	if not research.is_empty() and float(research["remaining"]) <= 0.00001:
		data["research"] = {}
		data["surveyed"] = true
		events.append(_event("Recherche achevée · Cartographie runique", "Les prochains ravitaillements voyagent plus vite.", current))


static func _finish_building(data: Dictionary, city_id: String, job: Dictionary, current: int, events: Array[Dictionary]) -> void:
	var id: String = job["tile"]
	var kind: String = job["kind"]
	var title: String = BUILDINGS[kind]["name"]
	var existing: Dictionary = data["tiles"][id]
	match String(job["action"]):
		"build":
			existing["building"] = kind
			existing["level"] = 1
			if kind == "prevot":
				existing["city"] = id
				# Le cœur d'un bourg est gratuit : il ne peut plus être instable.
				existing.erase(Influence.SINCE)
				existing.erase(Influence.WARNED)
				var geography := Map.profile_of(data)
				var base_name: String = BOURG_NAMES.get(id, Map.bourg_name(id, geography))
				if base_name.is_empty():
					base_name = "Bourg de " + Map.title(id, geography)
				var name := base_name
				var suffix := 2
				while _name_taken(data, name):
					name = "%s (%d)" % [base_name, suffix]
					suffix += 1
				data["cities"][id] = _settlement(name, 12_000, 150_000.0, data["seat"])
				events.append(_event("Bourg fondé · " + name, "Le prévôt peut diriger sa propre expansion.", current))
				return
			if id in Map.raid_sites(Map.profile_of(data)) and kind in ["scierie", "ferme", "carriere"]:
				existing["raid_at"] = current + RAID_DELAY
			events.append(_event("Construction · " + title, "Le bâtiment entre en service pour " + String(data["cities"][city_id]["name"]) + ".", current))
		"upgrade":
			existing["level"] = int(existing["level"]) + 1
			events.append(_event("Amélioration · " + title, "Niveau %s atteint." % existing["level"], current))
		"repair":
			existing.erase("damaged")
			existing.erase("raid_at")
			events.append(_event("Réparation · " + title, "L’exploitation reprend son activité.", current))


static func _change_population(data: Dictionary, economy: Dictionary, current: int, events: Array[Dictionary]) -> void:
	for id in economy:
		var settlement: Dictionary = data["cities"][id]
		var rates: Dictionary = economy[id]
		var population := int(settlement["population"])
		var hungry := float(settlement["food"]) <= 0.01 and float(rates["balance"]) < 0.0
		if hungry and population > 0:
			var departures := PopulationUnits.departures(population, World.DEPARTURE_RATIO)
			settlement["population"] = maxi(0, population - departures)
			if not settlement.get("hungry", false):
				events.append(_event("Pénurie · " + String(settlement["name"]), "Le manque de vivres pousse des habitants à partir.", current))
		elif population < int(rates["housing"]) and float(settlement["food"]) >= World.GROWTH_FOOD_RESERVE - 0.01 and (population == 0 or float(rates["balance"]) >= 1_250.0):
			settlement["population"] = mini(int(rates["housing"]), population + PopulationUnits.COHORT)
		if settlement.get("hungry", false) and not hungry:
			events.append(_event("Reprise · " + String(settlement["name"]), "Les habitants disposent à nouveau de vivres.", current))
		settlement["hungry"] = hungry


static func _economy(world: World, data: Dictionary, at := -1) -> Dictionary:
	var moment: int = world.now if at < 0 else at
	var economy := {}
	var deposit_food := {}
	for site: Dictionary in _worked_deposits(world, data).values():
		if site["resource"] == "vivres" and site["city"] != data["capital"]:
			var owner: String = site["city"]
			deposit_food[owner] = float(deposit_food.get(owner, 0.0)) + float(site["production"])
	for id in data["cities"]:
		var settlement: Dictionary = data["cities"][id]
		if id == data["capital"] or settlement["seat"] != data["seat"]:
			continue
		var rank := int(data["tiles"][id]["level"])
		var flow := _bourg_food_flow(data, id, settlement["specialty"], deposit_food.get(id, 0.0),
			HeroEvents.food_factor(world, id, moment))
		flow["housing"] = World.bourg_housing_capacity(rank)
		flow["capacity"] = _food_capacity(rank)
		economy[id] = flow
	return economy


static func _admit_bourg_convalescents(data: Dictionary, recovering: Dictionary, at: int,
		events: Array[Dictionary]) -> void:
	for id: String in recovering.keys():
		var settlement: Dictionary = recovering[id]
		var waiting: Dictionary = settlement["convalescence"]
		if int(waiting["next_at"]) > at:
			continue
		var population := int(settlement["population"])
		var housing := World.bourg_housing_capacity(int(data["tiles"][id]["level"]))
		var admitted := mini(int(waiting["count"]), mini(maxi(0, housing - population), floori(settlement["food"])))
		if admitted > 0:
			settlement["population"] = population + admitted
			settlement["food"] = float(settlement["food"]) - admitted
			waiting["count"] = int(waiting["count"]) - admitted
			events.append({"category": "population", "title": "Accueil de blessés", "at": at,
				"detail": "%s blessés ont rejoint %s · %s blessés en convalescence." % [
					admitted, settlement["name"], waiting["count"]]})
		if waiting["count"] == 0:
			settlement.erase("convalescence")
			recovering.erase(id)
		else:
			waiting["next_at"] = at + World.SECONDS_PER_HOUR


static func bourg_food_estimates(world: World, atlas: Dictionary, seat: String) -> Dictionary:
	var data := seat_view(atlas, seat, false)
	var estimates := _economy(world, data)
	for id: String in estimates:
		estimates[id] = {"stock": data["cities"][id]["food"], "balance": estimates[id]["balance"],
			"capacity": estimates[id]["capacity"], "housing": estimates[id]["housing"], "at": world.now}
	return estimates


static func _forecast_bourg_food(world: World, data: Dictionary, id: String, specialty: String) -> Dictionary:
	var deposit_food := 0.0
	for site: Dictionary in _worked_deposits(world, data, id, specialty).values():
		if site["resource"] == "vivres":
			deposit_food += float(site["production"])
	return _bourg_food_flow(data, id, specialty, deposit_food, HeroEvents.food_factor(world, id, world.now))


## factor : baisse de production après une fièvre manquée (hero_events.gd), 1 sinon.
static func _bourg_food_flow(data: Dictionary, id: String, specialty: String, deposit_food: float,
		factor := 1.0) -> Dictionary:
	var population := int(data["cities"][id]["population"])
	var production := 3_200.0
	if specialty == "vivres":
		production += 5_000.0 + Map.quality(Map.coordinates(id), Map.profile_of(data)) * 3_000.0
	var made := (production * clampf(population / 12_000.0, 0.0, 1.45) * Map.production_multiplier(data, id) + deposit_food) * factor
	# Les jardins familiaux couvrent la part auparavant déduite de la consommation.
	made += population * 0.08
	var used := population * World.FOOD_PER_RESIDENT
	return {"made": made, "used": used, "balance": made - used}


static func _food_capacity(rank: int) -> float:
	return 144_000.0 + rank * 36_000.0


static func deliver_bourg_food(sender: World, data: Dictionary, origin: String, destination: String, amount: float) -> String:
	var stored := store_bourg_food(data, destination, amount)
	var returned := amount - stored
	var detail := "%s %s à %s" % [Format.resource_quantity("vivres", stored), "repas livré" if stored == 1.0 else "repas livrés",
		data["cities"][destination]["name"]]
	if returned > 0.0:
		sender.resources["vivres"] += returned
		data["cities"][origin]["food"] = sender.resources["vivres"]
		detail += ", %s %s à %s" % [Format.resource_quantity("vivres", returned), "rapporté" if returned == 1.0 else "rapportés",
			data["cities"][origin]["name"]]
	return detail + "."


static func store_bourg_food(data: Dictionary, destination: String, amount: float) -> float:
	return World.store_cargo(data["cities"][destination], "food",
		_food_capacity(int(data["tiles"][destination]["level"])), amount)


static func _owns_city(data: Dictionary, id: String) -> bool:
	return data["cities"].get(id, {}).get("seat") == data["seat"]


static func _city_level(data: Dictionary, world: World, id: String, academy: int) -> int:
	if id == data["capital"]:
		return academy if academy > 0 else world.building_level("academie")
	return int(data["tiles"].get(id, {}).get("level", 1))


static func _nearby_building(data: Dictionary, id: String, kind: String) -> bool:
	var existing: Dictionary = data["tiles"].get(id, {})
	if existing.is_empty():
		return false
	var owner: String = existing["city"]
	var position := Map.coordinates(id)
	for step: Vector2i in [Vector2i.ZERO] + Map.NEIGHBORS:
		var neighbor: Dictionary = data["tiles"].get(Map.key(position + step), {})
		if neighbor.get("city") == owner and neighbor.get("building") == kind and not neighbor.get("damaged", false):
			return true
	return false


static func _estimate(current: int, effort: float, rate: float) -> int:
	return current + maxi(0, ceili((effort - 0.000001) / maxf(rate, 0.01)))


static func _plot(city_id: String, kind := "", level := 0) -> Dictionary:
	return {"city": city_id, "building": kind, "level": level}


static func _settlement(name: String, population: int, food_stock: float, seat: String) -> Dictionary:
	return {"name": name, "seat": seat, "population": population, "food": food_stock, "specialty": "equilibre", "hungry": false}


static func _event(title: String, detail: String, at: int) -> Dictionary:
	return {"category": "territoire", "title": title, "detail": detail, "at": at}


static func _success(message: String) -> Dictionary:
	return {"ok": true, "message": message}


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "message": message}
