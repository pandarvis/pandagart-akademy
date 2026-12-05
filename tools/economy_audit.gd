extends SceneTree

const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Territory = preload("res://scripts/territory.gd")
const Map = preload("res://scripts/territory_map.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const Relics = preload("res://scripts/relic_catalog.gd")
const Influence = preload("res://scripts/territory_influence.gd")

const START := 1_800_000_000 # 8 h du premier jour de jeu
const HOUR := 3600
const DAY := 24 * HOUR
const HORIZONS := [1, 7, 30, 60, 90, 120]
const VISITS := [0, 4.5 * HOUR, 11 * HOUR, 14 * HOUR]
const ACTIVE_VISITS := [0, 2.5 * HOUR, 5 * HOUR, 8 * HOUR, 11 * HOUR, 14 * HOUR]
const LOT_PLAN := {
	"clos": "scierie", "rives": "carriere", "porte": "marche", "estacade": "jardin",
	"belvedere": "mur", "halles": "caserne", "remparts": "ecurie", "bosquet": "bibliotheque",
	"coteau": "observatoire", "hauts": "infirmerie", "tours": "grenier",
}
const UPGRADE_ORDER := ["academie", "rives", "porte", "serre", "futaie", "clos",
	"atelier", "estacade", "coteau", "bosquet", "tours", "halles", "belvedere", "remparts", "hauts"]
const BOURG := "1:1"
const FIRST_PLOTS := ["1:-1", "1:0", BOURG, "2:1"]
const DEPOSIT_GOALS := ["fer", "ambre_de_lisiere", "givre_de_scories", "foudre_de_veine"]
const FIRST_WEAPON := "prisme_ambre"
const FIRST_ARTIFACT := "sceau_des_lanternes"
const WEAPON_PLAN := {FIRST_WEAPON: "arcaniste", "arc_de_brume": "eclaireur", "estoc_du_relais": "garde"}
# Le dernier artefact disponible de cette liste est celui que porte Flamme.
const ARTIFACT_PLAN := [FIRST_ARTIFACT, "montre_des_passes", "vitrail_des_serments",
	"cuirasse_des_trois_veines", "etendard_des_compagnies"]
const SCOUTS := 6
const TERRAIN_PROJECTS := {"vivres": "ferme", "pierre": "carriere", "bois": "scierie"}

static var _deposits := {}


func _initialize() -> void:
	for visits: Array in [VISITS, ACTIVE_VISITS]:
		var result := simulate(visits, HORIZONS)
		print("\n", visits.size(), " visites par jour · capitale maximale à ", _time(result["maximum"]))
		for sample: Dictionary in result["samples"]:
			_print_sample(sample)
		print("Première arme à ", _time(result["first_weapon"]), " · premier artefact à ",
			_time(result["first_artifact"]), " · arbre complet à ", _time(result["research_complete"]))
		for id: String in result["forging"]:
			print("  ", _item_spec(id)["name"], " forgé à ", _time(result["forging"][id]))
		print("Attente observée sans action utile ≤ ", _time(result["idle_bound"]), " (influence pleine comprise : ",
			_time(result["idle_overall"]), ") · minimum de vivres : ",
			"%.1f" % result["min_food"], " · départs : ", result["departures"], " · pénuries des bourgs : ", result["bourg_shortages"])
		print("Investissements cumulés, hors ventes : ", result["spent"])
	quit()


static func simulate(visits: Array, horizons: Array) -> Dictionary:
	var city := World.new(START)
	Strategy.ensure(city)
	var atlas := Territory.map_state(city)
	var last_day: int = horizons.back()
	# Une période entre deux sondes peut durer jusqu’à une heure.
	var result := {"maximum": -1, "idle_bound": HOUR, "min_food": city.resources["vivres"],
		"departures": 0, "bourg_shortages": 0, "samples": [], "spent": {}, "blockers": {},
		"sales": 0, "wins": 0, "supplies": 0, "first_weapon": -1, "first_artifact": -1,
		"research_complete": -1, "forging": {}, "idle_overall": HOUR}
	for id: String in city.resources:
		result["spent"][id] = 0.0
		result["blockers"][id] = 0
	var elapsed := 0
	var day := 0
	var visit := 0
	var probe := 0
	var last_available := 0
	var last_useful := 0
	var blocked := false
	var sample := 0
	while elapsed <= last_day * DAY:
		var pending_end := int(city.jobs.get("construction", {}).get("end", -1))
		var population := city.population
		var report := Actions.advance(city, START + elapsed, atlas)
		result["departures"] += maxi(0, population - city.population)
		if pending_end >= START and result["maximum"] < 0 and _is_maximum(city):
			result["maximum"] = pending_end - START
		for event: Dictionary in report["finished"]:
			if event["category"] == "combat" and event["title"].begins_with("Victoire"):
				result["wins"] += 1
			if event["title"].begins_with("Pénurie · "):
				result["bourg_shortages"] += 1
			if event["category"] == "recherche" and city.acquired_technologies().size() == Tech.TECHNOLOGIES.size():
				result["research_complete"] = event["at"] - START
		result["min_food"] = minf(result["min_food"], city.resources["vivres"])
		# L’échantillon est pris avant la visite du matin suivante.
		var useful := _useful_now(city, atlas)
		if useful:
			last_useful = elapsed
		else:
			result["idle_overall"] = maxi(result["idle_overall"], elapsed - last_useful)
		# Influence pleine : la cité attend des habitants avant de s’étendre. Ces attentes
		# sont mesurées à part (idle_overall) ; idle_bound garde les autres temps morts.
		var was_available := useful or _saturated(city, atlas)
		if was_available:
			if blocked:
				result["idle_bound"] = maxi(result["idle_bound"], elapsed - last_available)
			last_available = elapsed
			blocked = false
		else:
			blocked = true
			result["idle_bound"] = maxi(result["idle_bound"], elapsed - last_available)

		if elapsed == int(horizons[sample]) * DAY:
			result["samples"].append(_snapshot(city, atlas, int(horizons[sample]), result))
			sample += 1
			if sample == horizons.size():
				break

		if elapsed == day * DAY + int(visits[visit]):
			_visit(city, atlas, result)
			result["min_food"] = minf(result["min_food"], city.resources["vivres"])
			visit += 1
			if visit == visits.size():
				visit = 0
				day += 1
			if was_available and not _useful_now(city, atlas) and not _saturated(city, atlas):
				blocked = true
		elif pending_end == city.now and elapsed <= opening_duration():
			_visit(city, atlas, result)
		if elapsed == probe:
			probe += HOUR
		elapsed = mini(probe, day * DAY + int(visits[visit]))
		var opening_end := int(city.jobs.get("construction", {}).get("end", -1))
		if opening_end > city.now and opening_end <= START + opening_duration():
			elapsed = mini(elapsed, opening_end - START)
	return result


static func _is_maximum(city: World) -> bool:
	for site: String in UPGRADE_ORDER:
		if city.building_level(site) < World.MAX_BUILDING_LEVEL:
			return false
	return true


static func opening_duration() -> int:
	return World.build_duration("futaie") + World.build_duration("serre")


static func founding_choices(city: World) -> Array[Dictionary]:
	var choices: Array[Dictionary] = []
	for site: String in World.FIRST_BUILDINGS:
		if city.building_level(site) == 0:
			choices.append({"site": site, "price": city.upgrade_cost(site)})
	return choices


static func _construction_choices(city: World) -> Array[Dictionary]:
	var opening := founding_choices(city)
	if not opening.is_empty():
		return opening
	var choices: Array[Dictionary] = []
	if city.building_level("academie") < World.MAX_BUILDING_LEVEL:
		choices.append({"site": "academie", "price": city.upgrade_cost("academie")})
	for site: String in LOT_PLAN:
		var building: String = LOT_PLAN[site]
		if building in city.available_buildings(site):
			choices.append({"site": site, "build": building, "price": World.LOT_BUILDINGS[building]["cost"]})
	for level in range(World.MAX_BUILDING_LEVEL):
		for site: String in UPGRADE_ORDER:
			if site != "academie" and city.building_level(site) == level and (level > 0 or World.BUILDINGS.has(site)):
				choices.append({"site": site, "price": city.upgrade_cost(site)})
	return choices


static func _visit(city: World, atlas: Dictionary, result: Dictionary) -> void:
	var before := city.resources.duplicate()
	var needs := _resource_needs(city)
	_staff(city, atlas, needs)

	var reserve := {}
	if not city.jobs.has("construction"):
		var choices := _construction_choices(city)
		if not choices.is_empty():
			reserve = choices[0]["price"]
			for resource: String in reserve:
				if float(city.resources[resource]) < reserve[resource]:
					result["blockers"][resource] += 1
		for choice: Dictionary in choices:
			if not city.can_afford(choice["price"], choice["site"]):
				continue
			if choice.has("build"):
				city.build_on(choice["site"], choice["build"])
			else:
				city.start_upgrade(choice["site"])
			reserve = {}
			break

	_expand(city, atlas, reserve, needs)
	if _should_supply(city, atlas) and Territory.perform(city, ["supply", BOURG])["ok"]:
		result["supplies"] += 1
	_research(city, reserve)
	_forge(city, reserve, result)
	_equip(city)
	_expedition(city, reserve)
	for id: String in before:
		result["spent"][id] += maxf(0.0, before[id] - float(city.resources[id]))
	_trade(city, reserve, result)


static func _research(city: World, reserve: Dictionary) -> void:
	if not city.research_in_progress().is_empty():
		return
	for branch: String in ["economie", "militaire"]:
		for id: String in Tech.TECHNOLOGIES:
			var spec: Dictionary = Tech.TECHNOLOGIES[id]
			if (spec["duration"] < DAY and spec["branch"] == branch and city.can_research(id)
					and _affords_both(city, spec["cost"], reserve)):
				city.start_research(id)
				return
	# Les études longues suivent l’ordre des rangs dès que leurs prérequis sont acquis.
	var acquired := city.acquired_technologies()
	for id: String in Tech.TECHNOLOGIES:
		var spec: Dictionary = Tech.TECHNOLOGIES[id]
		if spec["duration"] < DAY or id in acquired or not city.missing_research_prerequisites(id).is_empty():
			continue
		if _affords_both(city, spec["cost"], reserve):
			city.start_research(id)
		return


static func _forge_plan(city: World) -> Array:
	var forged := city.forged_items()
	for id: String in [FIRST_WEAPON, FIRST_ARTIFACT]:
		if id not in forged:
			return [id]
	return WEAPON_PLAN.keys() + ARTIFACT_PLAN


static func _item_spec(id: String) -> Dictionary:
	return Relics.WEAPONS.get(id, Relics.ARTIFACTS.get(id, {}))


static func _forge(city: World, reserve: Dictionary, result: Dictionary) -> void:
	for id: String in _forge_plan(city):
		if (city.forge_blocker(id).is_empty() and _affords_both(city, _item_spec(id)["cost"], reserve)
				and Actions.perform(city, "forge", [id])["ok"]):
			var elapsed := city.now - START
			result["forging"][id] = elapsed
			var key := "first_weapon" if Relics.WEAPONS.has(id) else "first_artifact"
			if result[key] < 0:
				result[key] = elapsed
			return


static func _equip(city: World) -> void:
	var forged := city.forged_items()
	for id: String in WEAPON_PLAN:
		var unit: String = WEAPON_PLAN[id]
		if id in forged and Strategy.unit_weapon(city, unit) != id:
			Actions.perform(city, "equip_weapon", [unit, id])
	if Strategy.selected_hero(city) != "flamme":
		return
	for index in range(ARTIFACT_PLAN.size() - 1, -1, -1):
		var id: String = ARTIFACT_PLAN[index]
		if id in forged:
			if Strategy.hero_artifact(city, "flamme") != id:
				Actions.perform(city, "equip_artifact", ["flamme", id])
			return


static func _affords_both(city: World, price: Dictionary, reserve: Dictionary) -> bool:
	for id: String in price:
		if price[id] + reserve.get(id, 0) > city.resources[id]:
			return false
	return true


static func _staff(city: World, atlas: Dictionary, needs: Dictionary) -> void:
	var assignments := city.worker_assignments()
	var food_rate := float(city.production_rates(true)["vivres"])
	var target_food := maxi(city.housing_capacity(), city.population) + 2
	var deposits := _owned_deposits(atlas)
	for resource: String in ["vivres"] + DEPOSIT_GOALS:
		var target := float(needs.get(resource, 0))
		var sites: Array = deposits.get(resource, [])
		for site: String in sites:
			var staffed := int(assignments.get(site, 0))
			if resource != "vivres":
				if float(city.resources[resource]) >= target:
					if staffed > 0:
						Territory.perform(city, ["workers", site, str(-staffed)])
				elif staffed == 0 and city.free_workers() > 0:
					Territory.perform(city, ["workers", site, "1"])
				continue
			var rate: float = _deposit(site)["richness"]
			var wanted := mini(city.worker_slots(site) - staffed, ceili(maxf(0.0, target_food - food_rate) / rate))
			var count := mini(wanted, city.free_workers())
			if count > 0 and Territory.perform(city, ["workers", site, str(count)])["ok"]:
				food_rate += count * rate

	for site: String in ["serre", "estacade", "rives", "porte", "atelier", "futaie", "coteau", "clos"]:
		var count := mini(city.free_workers(), city.worker_slots(site) - int(assignments.get(site, 0)))
		if count > 0:
			city.assign_workers(site, count)
	# Les exploitations de la carte complètent la carrière et la futaie.
	# Garder des bras libres évite de retarder les nouveaux postes et les gisements rares.
	var available := city.free_workers() - 4
	for resource: String in ["pierre", "bois"]:
		if available <= 0:
			break
		var sites: Array = deposits.get(resource, [])
		sites.sort_custom(func(a: String, b: String) -> bool:
			return _deposit(a)["richness"] > _deposit(b)["richness"])
		for site: String in sites:
			if available <= 0:
				break
			var plot: Dictionary = atlas["tiles"][site]
			if plot["building"] != TERRAIN_PROJECTS[resource]:
				continue
			var count := mini(available, city.worker_slots(site) - int(assignments.get(site, 0)))
			if count > 0 and Territory.perform(city, ["workers", site, str(count)])["ok"]:
				available -= count


static func _resource_needs(city: World) -> Dictionary:
	var acquired := city.acquired_technologies()
	var current: String = city.research_in_progress().get("id", "")
	var needed := {}
	for id: String in Tech.TECHNOLOGIES:
		if id == current or id in acquired:
			continue
		var missing := city.missing_research_prerequisites(id)
		if missing.is_empty() or (missing.size() == 1 and missing[0] == current):
			_add_needs(needed, Tech.TECHNOLOGIES[id]["cost"])
	var forged := city.forged_items()
	for id: String in _forge_plan(city):
		var spec := _item_spec(id)
		var research: String = spec.get("research", "")
		if id not in forged and (research.is_empty() or research == current or research in acquired):
			_add_needs(needed, spec["cost"])
	return needed


static func _add_needs(needed: Dictionary, price: Dictionary) -> void:
	for resource: String in DEPOSIT_GOALS:
		if price.has(resource):
			needed[resource] = needed.get(resource, 0) + price[resource]


static func _deposit(id: String) -> Dictionary:
	var key := Map.active + "/" + id
	if not _deposits.has(key):
		_deposits[key] = Map.deposit(id)
	return _deposits[key]


static func _owned_deposits(atlas: Dictionary) -> Dictionary:
	var result := {}
	for id: String in atlas["tiles"]:
		var plot: Dictionary = atlas["tiles"][id]
		var deposit := _deposit(id)
		if deposit.is_empty() or plot.get("damaged", false) or atlas["cities"][plot["city"]]["seat"] != "1":
			continue
		var resource: String = deposit["resource"]
		if not result.has(resource):
			result[resource] = []
		result[resource].append(id)
	return result


static func _expand(city: World, atlas: Dictionary, reserve: Dictionary, needs: Dictionary) -> void:
	var data := Territory.seat_view(atlas, "1", false)
	var capital: String = data["capital"]
	var has_bourg: bool = atlas["cities"].has(BOURG)
	if has_bourg and atlas["cities"][BOURG]["specialty"] == "equilibre":
		Territory.perform(city, ["specialty", BOURG, "vivres"])
	if not has_bourg and atlas["tiles"].has(BOURG) and _affords_both(city, Territory.BUILDINGS["prevot"]["price"], reserve):
		Territory.perform(city, ["build", BOURG, "prevot"])

	for id: String in FIRST_PLOTS:
		if _open_tile(data, id) and capital in Territory.claim_sources_in(data, id) and _has_room(city, atlas):
			Territory.perform(city, ["claim", id, capital])
			break
	if not data["surveyed"] and _affords_both(city, Territory.RESEARCH_PRICE, reserve):
		Territory.perform(city, ["research"])

	var deposits := _owned_deposits(atlas)
	var pursued := {}
	for owner: String in ([capital, BOURG] if has_bourg else [capital]):
		if data["claims"].has(owner):
			continue
		for resource: String in DEPOSIT_GOALS:
			if pursued.has(resource) or deposits.has(resource) or needs.get(resource, 0) <= city.resources[resource]:
				continue
			var step := _claim_step(data, owner, resource) if _has_room(city, atlas) else ""
			if not step.is_empty() and Territory.perform(city, ["claim", step, owner])["ok"]:
				data["reserved_claims"][step] = true
				pursued[resource] = true
				break
	for owner: String in ([capital, BOURG] if has_bourg else [capital]):
		var project := _territory_project(city, data, owner, reserve)
		if not project.is_empty():
			Territory.perform(city, project)
		elif city.building_level("academie") >= 3 and not data["claims"].has(owner) and _has_room(city, atlas):
			var frontier := _productive_frontier(data, owner)
			if not frontier.is_empty() and Territory.perform(city, ["claim", frontier, owner])["ok"]:
				data["reserved_claims"][frontier] = true


# Un joueur avisé ne rattache pas au-delà de sa capacité d’influence, rattachements en cours compris.
static func _has_room(city: World, atlas: Dictionary) -> bool:
	var summary := Influence.report(atlas, "1", city.population, city.building_level("academie"))
	return int(summary["used"]) + atlas["seats"]["1"]["claims"].size() < int(summary["capacity"])


# Plus aucune place d’influence : seule une hausse de population rouvrirait l’expansion.
static func _saturated(city: World, atlas: Dictionary) -> bool:
	return city.building_level("academie") >= 3 and not _has_room(city, atlas)


static func _should_supply(city: World, atlas: Dictionary) -> bool:
	if not atlas["cities"].has(BOURG) or atlas["seats"]["1"]["supplies"].has(BOURG):
		return false
	var projected := float(city.resources["vivres"]) + minf(0.0, city.food_balance_per_hour()) * 12.0
	if projected < Territory.SUPPLY_AMOUNT + World.GROWTH_FOOD_RESERVE:
		return false
	var flow := Territory.food(city, BOURG)
	return float(flow["balance"]) < 0 and atlas["cities"][BOURG]["food"] < -24.0 * float(flow["balance"])


static func _territory_project(city: World, data: Dictionary, owner: String, reserve: Dictionary) -> Array:
	if data["work"].has(owner):
		return []
	for resource: String in TERRAIN_PROJECTS:
		for id: String in data["tiles"]:
			if id == BOURG or id == data["capital"]:
				continue
			var plot: Dictionary = data["tiles"][id]
			if plot["city"] != owner or _deposit(id).get("resource") != resource:
				continue
			var kind: String = TERRAIN_PROJECTS[resource]
			var action := "upgrade"
			if plot["building"].is_empty():
				action = "build"
			elif plot["building"] != kind:
				continue
			elif plot.get("damaged", false):
				action = "repair"
			if not Territory.building_blocker(city, action, id, data).is_empty():
				continue
			if _affords_both(city, Territory.building_price(city, action, id, kind, data), reserve):
				return [action, id, kind] if action == "build" else [action, id]
	# Le siège du bourg lève à son tour le plafond des exploitations qui en dépendent.
	if owner == BOURG and Territory.building_blocker(city, "upgrade", owner, data).is_empty() \
			and _affords_both(city, Territory.building_price(city, "upgrade", owner, "", data), reserve):
		return ["upgrade", owner]
	return []


# Parcours en largeur depuis la frontière de cette ville. Le premier pas est
# gardé pour chaque case, y compris si le gisement est à plusieurs visites.
static func _claim_step(data: Dictionary, owner: String, resource: String) -> String:
	var goals: Array = Map.ESSENCE_SITES.get(resource, [])
	if not goals.is_empty() and goals.all(func(id: String) -> bool: return not _open_tile(data, id)):
		return ""
	var queue: Array[String] = []
	var first_step := {}
	for id: String in data["tiles"]:
		if data["tiles"][id]["city"] != owner:
			continue
		for offset: Vector2i in Map.NEIGHBORS:
			var neighbor := Map.key(Map.coordinates(id) + offset)
			if not first_step.has(neighbor) and _open_tile(data, neighbor):
				queue.append(neighbor)
				first_step[neighbor] = neighbor
	var head := 0
	while head < queue.size():
		var id := queue[head]
		head += 1
		if id in goals or (goals.is_empty() and _deposit(id).get("resource") == resource):
			return first_step[id]
		for offset: Vector2i in Map.NEIGHBORS:
			var neighbor := Map.key(Map.coordinates(id) + offset)
			if not first_step.has(neighbor) and _open_tile(data, neighbor):
				queue.append(neighbor)
				first_step[neighbor] = first_step[id]
	return ""


static func _open_tile(data: Dictionary, id: String) -> bool:
	return not data["tiles"].has(id) and not data["bot_tiles"].has(id) and not data["kingdoms"].has(id) \
		and not data["reserved_claims"].has(id) and not _deposit(id).is_empty()


static func _productive_frontier(data: Dictionary, owner: String) -> String:
	var best := ""
	var richness := 0.0
	var checked := {}
	for id: String in data["tiles"]:
		if data["tiles"][id]["city"] != owner:
			continue
		for offset: Vector2i in Map.NEIGHBORS:
			var neighbor := Map.key(Map.coordinates(id) + offset)
			if checked.has(neighbor):
				continue
			checked[neighbor] = true
			if not _open_tile(data, neighbor):
				continue
			var deposit := _deposit(neighbor)
			if TERRAIN_PROJECTS.has(deposit.get("resource")) and deposit["richness"] > richness:
				best = neighbor
				richness = deposit["richness"]
	return best


static func _expedition(city: World, reserve: Dictionary) -> void:
	if Strategy.selected_hero(city).is_empty():
		if _affords_both(city, Strategy.HEROES["flamme"]["cost"], reserve):
			Strategy.train_hero(city, "flamme")
		return
	if Strategy.battle_active(city) or not _expedition_worthwhile(city):
		return
	var scouts := int(Strategy.army(city)["eclaireur"])
	if scouts < SCOUTS:
		var unit: Dictionary = Strategy.UNITS["eclaireur"]["cost"]
		var count := mini(SCOUTS - scouts, int(Strategy.unit_status(city, "eclaireur")["max_train"]))
		for id: String in unit:
			count = mini(count, floori((float(city.resources[id]) - reserve.get(id, 0)) / unit[id]))
		if count > 0:
			Strategy.train_units(city, "eclaireur", count)
		return
	if _affords_both(city, city.expedition_cost("foret"), reserve):
		Strategy.close_battle(city)
		Strategy.start_battle(city, "foret", {"eclaireur": SCOUTS})


static func _expedition_worthwhile(city: World) -> bool:
	# Le butin complète une réserve de cristaux entamée. On laisse une marge
	# de vivres pour les blessés qui pourraient rester à la capitale.
	return float(city.resources["cristaux"]) < city.storage_capacity("cristaux") * 0.8 \
		and (city.food_balance_per_hour() >= 3.0 or city.food_reserve_hours() >= 24.0 and city.resources["vivres"] >= 120)


static func _trade(city: World, reserve: Dictionary, result: Dictionary) -> void:
	for resource: String in reserve:
		var deficit := ceili(reserve[resource] - float(city.resources[resource]))
		if deficit <= 0 or not resource in Strategy.TRADE_GOODS:
			continue
		var quote := Strategy.trade_quote(city, "aube", resource)
		var count := mini(deficit, int(quote["max_buy"]))
		if count > 0 and count * quote["buy"] <= float(city.resources["ecus"]) - reserve.get("ecus", 0):
			Strategy.dispatch_trade(city, "aube", resource, "buy", count)
			return
	var coins := float(city.resources["ecus"])
	if coins >= city.storage_capacity("ecus") * 0.80:
		return
	for resource: String in ["bois", "pierre", "herbes", "cristaux"]:
		var keep := maxf(float(reserve.get(resource, 0)), 0.40 * city.storage_capacity(resource))
		if coins < 30 and resource == "bois":
			keep = maxf(float(reserve.get(resource, 0)), 65.0)
		var surplus := floori(float(city.resources[resource]) - keep)
		if surplus <= 0:
			continue
		var quote := Strategy.trade_quote(city, "cendres", resource)
		var count := mini(surplus, int(quote["max_sell"]))
		if count > 0 and Strategy.dispatch_trade(city, "cendres", resource, "sell", count)["ok"]:
			result["sales"] += 1
			return


# Témoins d’action utile, consultés sans lancer d’ordre, même pendant la nuit.
static func _useful_now(city: World, atlas: Dictionary) -> bool:
	if not city.jobs.has("construction"):
		for choice: Dictionary in _construction_choices(city):
			if city.can_afford(choice["price"]):
				return true
	if city.research_in_progress().is_empty():
		for id: String in Tech.TECHNOLOGIES:
			if city.can_research(id):
				return true
	for id: String in _forge_plan(city):
		if city.forge_blocker(id).is_empty():
			return true
	if Strategy.selected_hero(city).is_empty():
		if Strategy.hero_status(city, "flamme")["can_train"]:
			return true
	elif not Strategy.battle_active(city) and _expedition_worthwhile(city):
		if Strategy.army(city)["eclaireur"] >= SCOUTS and city.can_afford(city.expedition_cost("foret")):
			# Un rapport déjà lu peut toujours être fermé pour repartir.
			return true
		if Strategy.army(city)["eclaireur"] < SCOUTS and Strategy.unit_status(city, "eclaireur")["can_train"]:
			return true
	var data := Territory.seat_view(atlas, "1", false)
	var capital: String = data["capital"]
	if not data["claims"].has(capital):
		for id: String in FIRST_PLOTS:
			if _open_tile(data, id) and capital in Territory.claim_sources_in(data, id) and _has_room(city, atlas):
				return true
	for owner: String in ([capital, BOURG] if data["cities"].has(BOURG) else [capital]):
		if not _territory_project(city, data, owner, {}).is_empty():
			return true
		if city.building_level("academie") >= 3 and not data["claims"].has(owner) and _has_room(city, atlas) \
				and not _productive_frontier(data, owner).is_empty():
			return true
	if _should_supply(city, atlas):
		return true
	return false


static func _snapshot(city: World, atlas: Dictionary, day: int, result: Dictionary) -> Dictionary:
	var levels := {}
	var maximum := 0
	for site: String in UPGRADE_ORDER:
		levels[site] = city.building_level(site)
		if levels[site] >= World.MAX_BUILDING_LEVEL:
			maximum += 1
	var tiles := 0
	for plot: Dictionary in atlas["tiles"].values():
		tiles += int(atlas["cities"][plot["city"]]["seat"] == "1")
	var bourgs := 0
	var bourg_population := 0
	for id: String in atlas["cities"]:
		var settlement: Dictionary = atlas["cities"][id]
		if id != Map.ORIGIN and settlement["seat"] == "1":
			bourgs += 1
			bourg_population += int(settlement["population"])
	var unused: Array[String] = []
	var saturated: Array[String] = []
	var stagnant: Array[String] = []
	var previous: Dictionary = {} if result["samples"].is_empty() else result["samples"].back()["spent"]
	var rates := city.production_rates(true)
	var forged := city.forged_items()
	var acquired := city.acquired_technologies()
	var essences := {}
	for id: String in Tech.ESSENCES:
		essences[id] = city.resources[id]
	for id: String in city.resources:
		if rates[id] > 0 and result["spent"][id] <= 0:
			unused.append(id)
		if rates[id] > 0 and float(city.resources[id]) >= city.storage_capacity(id) - 0.001:
			saturated.append(id)
			if id != "vivres" and result["spent"][id] <= previous.get(id, 0.0):
				stagnant.append(id)
	return {"day": day, "levels": levels, "max_buildings": maximum,
		"population": city.population, "tiles": tiles, "bourgs": bourgs, "bourg_population": bourg_population,
		"technologies": acquired, "research_share": float(acquired.size()) / Tech.TECHNOLOGIES.size(),
		"forged": forged, "artifact": Strategy.hero_artifact(city, "flamme"),
		"weapons": city.strategy_data.get("equipped_weapons", {}).duplicate(),
		"essences": essences, "stocks": city.resources.duplicate(),
		"rates": rates, "deposit_rates": Territory.yield_rates(city),
		"food_balance": rates["vivres"] - city.population * World.FOOD_PER_RESIDENT,
		"unused": unused, "saturated": saturated, "stagnant": stagnant,
		"spent": result["spent"].duplicate(), "blockers": result["blockers"].duplicate(),
		"sales": result["sales"], "wins": result["wins"], "supplies": result["supplies"]}


static func _print_sample(sample: Dictionary) -> void:
	print("J", sample["day"], " · ", sample["max_buildings"], "/15 au maximum · ", sample["population"],
		" habitants · ", sample["tiles"], " cases · ", sample["bourgs"], " bourg(s), ", sample["bourg_population"], " habitants · ",
		sample["sales"], " ventes · ", sample["wins"], " victoires · ", sample["supplies"], " ravitaillements")
	print("  Niveaux : ", sample["levels"], " · recherches : %.0f %% (%d/%d) · " % [
		100 * sample["research_share"], sample["technologies"].size(), Tech.TECHNOLOGIES.size()], sample["technologies"])
	print("  Forge : ", sample["forged"], " · armurerie : ", sample["weapons"], " · artefact de Flamme : ", sample["artifact"])
	var quantities: PackedStringArray = []
	for id: String in sample["stocks"]:
		quantities.append("%s %.1f / %.2f" % [id, sample["stocks"][id], sample["rates"][id]])
	print("  Stock / production horaire brute : ", ", ".join(quantities), " · vivres nets/h : ", sample["food_balance"])
	print("  Productions sans dépense : ", sample["unused"], " · stocks au plafond : ", sample["saturated"],
		" · au plafond sans nouvel investissement : ", sample["stagnant"],
		" · manques cumulés (chantier prioritaire) : ", sample["blockers"])


static func _time(seconds: int) -> String:
	if seconds < 0:
		return "—"
	return "%s j %02d h %02d min %02d s" % [seconds / DAY, seconds % DAY / HOUR, seconds % HOUR / 60, seconds % 60]
