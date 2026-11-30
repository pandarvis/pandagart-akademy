extends RefCounted
## The solo territorial economy advances on the save's clock between scheduled events.

const World = preload("res://scripts/world.gd")
const Map = preload("res://scripts/territory_map.gd")
const KEY := "territoires_hexagones"
const POPULATION_STEP := 3600
const RAID_DELAY := 12 * 3600
const FOLLOW_UP_RAID := 36 * 3600
const SUPPLY_AMOUNT := 30
const SPECIALTIES := {"equilibre": "Équilibre", "vivres": "Vivres", "bois": "Bois", "recherche": "Recherche"}
const BUILDINGS := {
	"scierie": {"name": "Scierie", "terrains": ["foret"], "icon": "bois",
		"detail": "Produit du bois et renforce la frontière alentour.", "price": {"bois": 18, "herbes": 5}, "seconds": 40},
	"ferme": {"name": "Ferme", "terrains": ["plaine"], "icon": "herbes",
		"detail": "Alimente le grenier de la ville qui exploite cette terre.", "price": {"bois": 15}, "seconds": 32},
	"carriere": {"name": "Carrière", "terrains": ["colline", "montagne"], "icon": "pierre",
		"detail": "Fournit de la pierre aux chantiers de la capitale.", "price": {"bois": 28, "herbes": 8}, "seconds": 50},
	"guet": {"name": "Tour de guet", "terrains": ["colline", "montagne", "plaine", "foret", "lande"], "icon": "focus",
		"detail": "Repère les menaces des prochaines cases et fait rayonner la ville.", "price": {"bois": 16, "herbes": 4}, "seconds": 28},
	"fortin": {"name": "Fortin", "terrains": ["colline", "montagne", "plaine", "foret", "lande"], "icon": "lock",
		"detail": "Protège cette case et les cases voisines de la même ville.", "price": {"bois": 24, "herbes": 8}, "seconds": 47},
	"prevot": {"name": "Maison du prévôt", "terrains": ["plaine", "colline"], "icon": "cité",
		"detail": "Fonde un bourg autonome doté de sa population et de sa spécialité.", "price": {"bois": 36, "herbes": 8}, "seconds": 56},
}
const RESEARCH_PRICE := {"bois": 12, "cristaux": 3}
const RESEARCH_EFFORT := 240.0
const BOURG_NAMES := {
	"1:1": "Bourg du Gué", "0:1": "Bourg des Halles", "-1:1": "Bourg de la Source",
	"2:1": "Bourg Lunaire", "-1:2": "Bourg des Granges",
}


static func prepare(world: World, at: int) -> Dictionary:
	if world.strategy_data.get(KEY) is Dictionary:
		return world.strategy_data[KEY]
	var territory := {
		"at": at, "population_at": at + POPULATION_STEP, "claims": {}, "work": {}, "supplies": {},
		"research": {}, "surveyed": false,
		"cities": {Map.ORIGIN: _settlement("Pandagart", 24, 68.0)},
		"tiles": {Map.ORIGIN: _plot(Map.ORIGIN, "academie", 1), "0:1": _plot(Map.ORIGIN, "ferme", 1)},
	}
	var previous: Variant = world.strategy_data.get("frontier")
	var legacy: Dictionary = previous["claims"] if previous is Dictionary and previous.get("claims") is Dictionary else {}
	for old_id in legacy:
		if Map.LEGACY_OUTPOSTS.has(old_id) and legacy[old_id] is Dictionary and legacy[old_id].get("owner") == "1":
			var id: String = Map.LEGACY_OUTPOSTS[old_id]
			if not territory["tiles"].has(id):
				territory["tiles"][id] = _plot(Map.ORIGIN)
	world.strategy_data[KEY] = territory
	return territory


static func state(world: World) -> Dictionary:
	return prepare(world, world.now)


static func tile(world: World, id: String) -> Dictionary:
	return state(world)["tiles"].get(id, {})


static func city(world: World, id: String) -> Dictionary:
	return state(world)["cities"].get(id, {})


static func claim_sources(world: World, id: String) -> Array[String]:
	var choices: Array[String] = []
	if not Map.valid(id) or Map.KINGDOMS.has(id) or not tile(world, id).is_empty() or Map.terrain(Map.coordinates(id)) == "eau":
		return choices
	var point := Map.coordinates(id)
	for step: Vector2i in Map.NEIGHBORS:
		var owner: String = tile(world, Map.key(point + step)).get("city", "")
		if not owner.is_empty() and owner not in choices:
			choices.append(owner)
	return choices


static func pressure(world: World, city_id: String, id: String, academy := 0) -> float:
	var settlement := city(world, city_id)
	if settlement.is_empty():
		return 0.0
	var rank := _city_level(world, city_id, academy)
	var value := 0.64 + float(settlement["population"]) * 0.015 + rank * 0.14
	var target := Map.coordinates(id)
	for step: Vector2i in Map.NEIGHBORS:
		var neighbor := tile(world, Map.key(target + step))
		if neighbor.get("city") == city_id and not neighbor.get("damaged", false):
			var building: String = neighbor.get("building", "")
			if BUILDINGS.has(building) and building != "prevot":
				value += (0.60 if building in ["guet", "fortin"] else 0.38) + 0.12 * int(neighbor["level"])
	return value


static func claim_effort(id: String) -> float:
	var grounds := Map.terrain(Map.coordinates(id))
	return 38.0 + minf(Map.distance(Map.coordinates(id)) * 2.0, 95.0) + (12.0 if grounds == "montagne" else 0.0)


static func is_protected(world: World, id: String) -> bool:
	return _nearby_building(world, id, "fortin")


static func has_watch(world: World, id: String) -> bool:
	return _nearby_building(world, id, "guet")


static func build_options(world: World, id: String) -> Array[String]:
	var options: Array[String] = []
	var existing := tile(world, id)
	if existing.is_empty() or not String(existing["building"]).is_empty():
		return options
	var terrain := Map.terrain(Map.coordinates(id))
	for building in BUILDINGS:
		if terrain in BUILDINGS[building]["terrains"]:
			options.append(building)
	return options


static func building_price(world: World, action: String, id: String, kind := "") -> Dictionary:
	if action != "build":
		kind = tile(world, id).get("building", "")
	var building: Dictionary = BUILDINGS.get(kind, {})
	if building.is_empty():
		return {}
	var price: Dictionary = building["price"].duplicate()
	var level := int(tile(world, id).get("level", 0))
	var factor := 0.55 if action == "repair" else (pow(1.65, level) if action == "upgrade" else 1.0)
	for resource in price:
		price[resource] = ceili(float(price[resource]) * factor)
	if action == "upgrade" and kind == "fortin":
		price["pierre"] = 8 * level
	return price


static func building_duration(world: World, action: String, id: String, kind := "") -> int:
	var target := kind if action == "build" else String(tile(world, id).get("building", ""))
	var seconds := int(BUILDINGS.get(target, {}).get("seconds", 0))
	match action:
		"repair": return ceili(seconds * 0.65)
		"upgrade": return ceili(seconds * pow(1.4, int(tile(world, id).get("level", 0))))
	return seconds


static func building_blocker(world: World, action: String, id: String) -> String:
	var existing := tile(world, id)
	if existing.is_empty():
		return "Rattachez d’abord la case à une ville."
	if state(world)["work"].has(existing["city"]):
		return "Un chantier territorial est déjà en cours pour cette ville."
	if action == "upgrade":
		if existing.get("damaged", false):
			return "Réparez le bâtiment avant de l’améliorer."
		if int(existing["level"]) >= 5:
			return "Niveau 5 atteint."
		var maximum := world.building_level("academie")
		if existing["building"] != "prevot":
			maximum = mini(maximum, _city_level(world, existing["city"], 0))
		if int(existing["level"]) >= maximum:
			return "Améliorez d’abord le centre de la ville."
	return ""


static func food(world: World, city_id: String) -> Dictionary:
	return _economy(state(world), world.building_level("academie"), world.building_level("grenier")).get(city_id, {})


static func yield_rates(world: World) -> Dictionary:
	var result := {"bois": 0.0, "pierre": 0.0}
	for rates: Dictionary in _economy(state(world), world.building_level("academie"), world.building_level("grenier")).values():
		for resource in result:
			result[resource] += float(rates[resource])
	return result


static func base_research_rate() -> float:
	return 0.66


static func research_rate(world: World) -> float:
	var result := base_research_rate()
	for settlement: Dictionary in state(world)["cities"].values():
		if settlement["specialty"] == "recherche":
			result += 0.045 * int(settlement["population"])
	return result


static func perform(world: World, order: Array) -> Dictionary:
	var data := state(world)
	if order.is_empty():
		return _failure("Action inconnue.")
	var action: String = order[0]
	var id := String(order[1]) if order.size() > 1 else Map.ORIGIN
	if not Map.valid(id):
		return _failure("Case inconnue.")
	match action:
		"claim":
			if order.size() != 3 or order[2] not in claim_sources(world, id):
				return _failure("La case doit être neutre et toucher le territoire de la ville.")
			var city_id: String = order[2]
			if data["claims"].has(city_id):
				return _failure("Cette ville étend déjà sa frontière.")
			for other: Dictionary in data["claims"].values():
				if other["tile"] == id:
					return _failure("Une de vos villes vise déjà cette case.")
			data["claims"][city_id] = {"tile": id, "start": world.now, "remaining": claim_effort(id)}
			return _success("La ville étend son influence vers cette case.")
		"build", "upgrade", "repair":
			var existing := tile(world, id)
			var blocker := building_blocker(world, action, id)
			if not blocker.is_empty():
				return _failure(blocker)
			var kind := String(order[2]) if action == "build" and order.size() == 3 else String(existing["building"])
			if action == "build" and kind not in build_options(world, id):
				return _failure("Ce bâtiment a besoin d’un autre emplacement.")
			if not BUILDINGS.has(kind) or (action == "repair" and not existing.get("damaged", false)):
				return _failure("Aucun chantier possible ici.")
			if not world.spend(building_price(world, action, id, kind)):
				return _failure("Les ressources à la capitale sont insuffisantes.")
			data["work"][existing["city"]] = {"tile": id, "kind": kind, "action": action,
				"start": world.now, "end": world.now + building_duration(world, action, id, kind)}
			return _success("Le chantier extérieur est lancé.")
		"specialty":
			if order.size() != 3 or id == Map.ORIGIN or not data["cities"].has(id) or not SPECIALTIES.has(order[2]):
				return _failure("Cette spécialité est réservée aux bourgs.")
			data["cities"][id]["specialty"] = order[2]
			return _success("Le prévôt réorganise le travail du bourg.")
		"supply":
			if id == Map.ORIGIN or not data["cities"].has(id) or data["supplies"].has(id):
				return _failure("Un ravitaillement est déjà prévu ou la destination est inconnue.")
			if float(data["cities"][Map.ORIGIN]["food"]) < SUPPLY_AMOUNT:
				return _failure("Le grenier de la capitale manque de vivres.")
			data["cities"][Map.ORIGIN]["food"] -= SUPPLY_AMOUNT
			var duration := 68 + Map.distance(Map.coordinates(id)) * 9
			if data["surveyed"]:
				duration = ceili(duration * 0.8)
			duration = ceili(duration * maxf(0.64, 1.0 - 0.08 * world.building_level("ecurie")))
			data["supplies"][id] = {"tile": id, "start": world.now, "end": world.now + duration}
			return _success("Une caravane de vivres a quitté Pandagart.")
		"research":
			if data["surveyed"] or not data["research"].is_empty():
				return _failure("Cette étude est déjà engagée.")
			if not world.spend(RESEARCH_PRICE):
				return _failure("Il manque des ressources pour l’étude.")
			data["research"] = {"tile": Map.ORIGIN, "start": world.now, "remaining": RESEARCH_EFFORT}
			return _success("La cartographie runique est à l’étude.")
	return _failure("Action inconnue.")


static func advance(world: World, timestamp: int) -> Array[Dictionary]:
	var data := state(world)
	var events: Array[Dictionary] = []
	var current := int(data["at"])
	if timestamp <= current:
		return events
	var academy := world.building_level("academie")
	var granary := world.building_level("grenier")
	var upgrade: Dictionary = world.jobs.get("construction", {})
	var project: String = upgrade.get("id", "")
	var academy_project := project == "academie"
	var level_at := int(upgrade.get("end", 0)) if academy_project or project.get_slice("/", 1) == "grenier" else 0
	var total_wood := 0.0
	var total_stone := 0.0
	while current < timestamp:
		if level_at > 0 and current >= level_at:
			if academy_project:
				academy += 1
			else:
				granary += 1
			level_at = 0
		var next := mini(timestamp, int(data["population_at"]))
		if level_at > current:
			next = mini(next, level_at)
		var rates := {}
		for city_id in data["claims"]:
			var claim: Dictionary = data["claims"][city_id]
			var pace := pressure(world, city_id, claim["tile"], academy)
			rates[city_id] = pace
			next = mini(next, _estimate(current, claim["remaining"], pace))
		for queue in ["work", "supplies"]:
			for job: Dictionary in data[queue].values():
				next = mini(next, int(job["end"]))
		for existing: Dictionary in data["tiles"].values():
			var raid_at := int(existing.get("raid_at", 0))
			if raid_at > 0:
				next = mini(next, raid_at)
		var study: Dictionary = data["research"]
		var study_rate := research_rate(world) if not study.is_empty() else 0.0
		if study_rate > 0.0:
			next = mini(next, _estimate(current, study["remaining"], study_rate))

		next = clampi(next, current, timestamp)
		var seconds := next - current
		var hours := seconds / 3600.0
		var economy := _economy(data, academy, granary)
		for city_id in economy:
			var flow: Dictionary = economy[city_id]
			var settlement: Dictionary = data["cities"][city_id]
			settlement["food"] = clampf(float(settlement["food"]) + flow["balance"] * hours, 0, flow["capacity"])
			total_wood += hours * flow["bois"]
			total_stone += hours * flow["pierre"]
		for city_id in rates:
			data["claims"][city_id]["remaining"] -= seconds * rates[city_id]
		if study_rate > 0.0:
			study["remaining"] -= seconds * study_rate
		current = next
		_finish_orders(world, data, current, events)
		if current >= int(data["population_at"]):
			_change_population(data, _economy(data, academy, granary), current, events)
			data["population_at"] = current + POPULATION_STEP
	data["at"] = current
	world.resources["bois"] += total_wood
	world.resources["pierre"] += total_stone
	return events


static func activity_rows(world: World) -> Array[Dictionary]:
	var data := state(world)
	var jobs: Array[Dictionary] = []
	for city_id in data["claims"]:
		var claim: Dictionary = data["claims"][city_id]
		var end := _estimate(world.now, claim["remaining"], pressure(world, city_id, claim["tile"]))
		jobs.append(_activity(claim, end, "Influence · " + Map.title(claim["tile"])))
	for job: Dictionary in data["work"].values():
		jobs.append(_activity(job, job["end"], String(BUILDINGS[job["kind"]]["name"]) + " · Chantier"))
	for job: Dictionary in data["supplies"].values():
		jobs.append(_activity(job, job["end"], "Ravitaillement · " + String(city(world, job["tile"])["name"])))
	if not data["research"].is_empty():
		var research: Dictionary = data["research"]
		jobs.append(_activity(research, _estimate(world.now, research["remaining"], research_rate(world)), "Cartographie runique"))
	return jobs


static func _activity(job: Dictionary, end: int, title: String) -> Dictionary:
	return {"category": "territoires", "id": job["tile"], "title": title, "start": job["start"], "end": end}


static func _finish_orders(world: World, data: Dictionary, current: int, events: Array[Dictionary]) -> void:
	for city_id in data["claims"].keys():
		var claim: Dictionary = data["claims"][city_id]
		if float(claim["remaining"]) <= 0.00001:
			var id: String = claim["tile"]
			data["tiles"][id] = _plot(city_id)
			data["claims"].erase(city_id)
			events.append(_event("Rattachement · " + Map.title(id), "Cette case rejoint " + String(data["cities"][city_id]["name"]) + ".", current))
	for city_id in data["work"].keys():
		var job: Dictionary = data["work"][city_id]
		if int(job["end"]) <= current:
			_finish_building(data, city_id, job, current, events)
			data["work"].erase(city_id)
	for id in data["supplies"].keys():
		if int(data["supplies"][id]["end"]) <= current:
			var settlement: Dictionary = data["cities"][id]
			var cap := _food_capacity(int(data["tiles"][id]["level"]))
			settlement["food"] = minf(float(settlement["food"]) + SUPPLY_AMOUNT, cap)
			events.append(_event("Caravane arrivée · " + String(settlement["name"]), "Vivres livrés depuis Pandagart.", current))
			data["supplies"].erase(id)
	for id in data["tiles"]:
		var existing: Dictionary = data["tiles"][id]
		if int(existing.get("raid_at", 0)) > 0 and int(existing["raid_at"]) <= current:
			existing.erase("raid_at")
			if is_protected(world, id):
				events.append(_event("Raid repoussé · " + Map.title(id), "Le fortin a protégé l’exploitation.", current))
			elif existing.get("damaged", false):
				var repair: Dictionary = data["work"].get(existing["city"], {})
				if repair.get("tile", "") != id or repair.get("action", "") != "repair":
					data["tiles"][id] = _plot(existing["city"])
					events.append(_event("Exploitation détruite · " + Map.title(id), "La ville conserve la case et peut y reconstruire.", current))
			else:
				existing["damaged"] = true
				existing["raid_at"] = current + FOLLOW_UP_RAID
				events.append(_event("Exploitation endommagée · " + Map.title(id), "Réparez ou fortifiez la case avant le prochain raid.", current))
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
				data["cities"][id] = _settlement(BOURG_NAMES.get(id, "Bourg de " + Map.title(id)), 12, 150.0)
				events.append(_event("Bourg fondé · " + String(data["cities"][id]["name"]), "Le prévôt peut diriger sa propre expansion.", current))
				return
			if id in Map.RAID_SITES and kind in ["scierie", "ferme", "carriere"]:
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
	for id in data["cities"]:
		var settlement: Dictionary = data["cities"][id]
		var rates: Dictionary = economy[id]
		var population := int(settlement["population"])
		var hungry := float(settlement["food"]) <= 0.00001 and float(rates["balance"]) < 0.0
		if hungry and population > 0:
			var departures := maxi(1, ceili(population * 0.07))
			settlement["population"] = maxi(0, population - departures)
			if not settlement.get("hungry", false):
				events.append(_event("Pénurie · " + String(settlement["name"]), "Le manque de vivres pousse des habitants à partir.", current))
		elif population < int(rates["housing"]) and float(settlement["food"]) >= 11.99999 and (population == 0 or float(rates["balance"]) >= 1.25):
			settlement["population"] = population + 1
		if settlement.get("hungry", false) and not hungry:
			events.append(_event("Reprise · " + String(settlement["name"]), "Les habitants disposent à nouveau de vivres.", current))
		settlement["hungry"] = hungry


static func _economy(data: Dictionary, academy: int, granary: int) -> Dictionary:
	var economy := {}
	for id in data["cities"]:
		var settlement: Dictionary = data["cities"][id]
		var rank := maxi(1, academy) if id == Map.ORIGIN else int(data["tiles"][id]["level"])
		var population := int(settlement["population"])
		var food_produced := 10.0 if id == Map.ORIGIN else 3.2
		if settlement["specialty"] == "vivres":
			food_produced += 5.0 + Map.quality(Map.coordinates(id)) * 3.0
		var jobs_factor := clampf(population / (22.0 if id == Map.ORIGIN else 12.0), 0.0, 1.45)
		economy[id] = {"made": food_produced * jobs_factor, "used": population * 0.92, "jobs": jobs_factor,
			"bois": 0.0, "pierre": 0.0, "housing": (26 if id == Map.ORIGIN else 12) + 12 * rank,
			"capacity": _food_capacity(rank) + (34.0 + 27.0 * granary if id == Map.ORIGIN else 0.0)}
	for id in data["tiles"]:
		var existing: Dictionary = data["tiles"][id]
		var building: String = existing["building"]
		if building not in ["ferme", "scierie", "carriere"] or existing.get("damaged", false):
			continue
		var flow: Dictionary = economy[existing["city"]]
		var specialty: String = data["cities"][existing["city"]]["specialty"]
		var grade := Map.quality(Map.coordinates(id))
		var multiplier: float = (0.68 + 0.16 * grade) * pow(int(existing["level"]), 0.78) * flow["jobs"]
		match building:
			"ferme": flow["made"] += 18.0 * multiplier * (1.5 if specialty == "vivres" else 1.0)
			"scierie": flow["bois"] += 34.0 * multiplier * (1.5 if specialty == "bois" else 1.0)
			"carriere": flow["pierre"] += 23.0 * multiplier
	for flow: Dictionary in economy.values():
		flow["balance"] = flow["made"] - flow["used"]
	return economy


static func _food_capacity(rank: int) -> float:
	return 144.0 + rank * 36.0


static func _city_level(world: World, id: String, academy: int) -> int:
	if id == Map.ORIGIN:
		return academy if academy > 0 else world.building_level("academie")
	return int(tile(world, id).get("level", 1))


static func _nearby_building(world: World, id: String, kind: String) -> bool:
	var existing := tile(world, id)
	if existing.is_empty():
		return false
	var owner: String = existing["city"]
	var position := Map.coordinates(id)
	for step: Vector2i in [Vector2i.ZERO] + Map.NEIGHBORS:
		var neighbor := tile(world, Map.key(position + step))
		if neighbor.get("city") == owner and neighbor.get("building") == kind and not neighbor.get("damaged", false):
			return true
	return false


static func _estimate(current: int, effort: float, rate: float) -> int:
	return current + maxi(0, ceili((effort - 0.000001) / maxf(rate, 0.01)))


static func _plot(city_id: String, kind := "", level := 0) -> Dictionary:
	return {"city": city_id, "building": kind, "level": level}


static func _settlement(name: String, population: int, food_stock: float) -> Dictionary:
	return {"name": name, "population": population, "food": food_stock, "specialty": "equilibre", "hungry": false}


static func _event(title: String, detail: String, at: int) -> Dictionary:
	return {"category": "territoire", "title": title, "detail": detail, "at": at}


static func _success(message: String) -> Dictionary:
	return {"ok": true, "message": message}


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "message": message}
