extends SceneTree
## Audit hors jeu. Exécuter avec --headless --script res://tools/perfect_player_audit.gd.

const Audit = preload("res://tools/economy_audit.gd")
const World = preload("res://scripts/world.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const Territory = preload("res://scripts/territory.gd")
const Map = preload("res://scripts/territory_map.gd")
const Valley = preload("res://scripts/valley_session.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const War = preload("res://scripts/war_map.gd")
const START := Audit.START
const DAY := Audit.DAY
const HOUR := Audit.HOUR
const MILESTONES := [1, 3, 5, 7, 10, 15, 20, 25, 30, 35, 40, 45, 50, 60]
const PRODUCTION := {"futaie": "bois", "clos": "bois", "serre": "herbes",
	"estacade": "herbes", "tours": "herbes", "rives": "pierre",
	"porte": "ecus", "atelier": "cristaux", "coteau": "cristaux"}
const TERRAIN_PROJECTS := {"vivres": "ferme", "pierre": "carriere", "bois": "scierie"}
const REQUIRED_TECH := ["sylviculture", "greffes_lunaires", "taille_de_carriere", "distillation_des_prismes",
	"registres_de_foire", "chartes_des_bourgs", "ateliers_de_la_vallee", "alambics_a_contre_courant"]

static var deposits := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if "--probes" in args:
		_run_probes()
		return
	var floor := construction_floor()
	print("PLANCHER ", JSON.stringify(floor))
	if "--bound" in args:
		quit(0 if floor["relaxed"] >= 30 * DAY else 1)
		return
	var scenarios := ["solo", "duo", "marche", "arbitrage", "combine", "reference", "sans-carte", "sans-bourg",
		"duo-sans-carte", "marche-sans-carte", "combine-sans-carte", "arbitrage-sans-carte",
		"terrain", "duo-terrain", "marche-terrain", "combine-terrain", "combat-sans-carte",
		"duo-combat-sans-carte", "marche-combat-sans-carte", "arbitrage-combat-sans-carte", "combine-combat-sans-carte",
		"sans-recherche", "bourg-vivres", "bourg-recherche", "sans-expedition", "essences", "forge", "guerre",
		"sans-main-oeuvre"]
	var failed := false
	for scenario: String in scenarios:
		if not args.is_empty() and scenario not in args:
			continue
		var best := {}
		var policies: Array = ["production", "paliers", "académie", "librairie"] if scenario in [
			"solo", "duo", "marche", "combine"] else ["production"]
		if scenario.begins_with("arbitrage") or scenario.ends_with("terrain") or (
				scenario.ends_with("sans-carte") and scenario != "sans-carte"):
			policies = ["librairie"]
		if scenario == "reference":
			policies = ["reference"]
		for arg: String in args:
			if arg.begins_with("--policy="):
				policies = [arg.trim_prefix("--policy=")]
		for policy: String in policies:
			var result := simulate(scenario, policy)
			var elapsed: int = result["maximum"]
			print("ESSAI ", scenario, " / ", policy, " : ", elapsed, " s · file inactive ", result["idle"], " s")
			if elapsed >= 0 and (best.is_empty() or elapsed < int(best["maximum"])):
				best = result
		if best.is_empty() or int(best["maximum"]) < floor["precedence"]:
			failed = true
		elif int(best["maximum"]) != int(best["work"]) + int(best["idle"]):
			printerr("La durée totale doit égaler le temps des chantiers et l’inactivité.")
			failed = true
		print("RESULTAT ", scenario, " ", JSON.stringify(best))
	quit(1 if failed else 0)


## Tous les chantiers utilisent la même file. On relâche les prérequis et les prix.
static func construction_floor() -> Dictionary:
	var city := World.new(START)
	city.lots = Audit.LOT_PLAN.duplicate()
	var initial := 0
	for site: String in World.BUILDINGS:
		if city.building_level(site) == 0:
			initial += city.upgrade_duration(site)
	for building: String in World.LOT_BUILDINGS:
		initial += World.build_duration(building)
	var relaxed := initial
	var precedence := initial
	var paid_levels: Array[int] = [initial]
	for level in range(1, World.MAX_BUILDING_LEVEL):
		var seconds := 0
		for site: String in World.BUILDINGS.keys() + World.LOTS.keys():
			if World.BUILDINGS.has(site):
				city.levels[site] = level
			else:
				city.lot_levels[site] = level
			if site != "academie":
				seconds += city.upgrade_duration(site)
		city.lot_levels["bosquet"] = World.MAX_BUILDING_LEVEL
		var fastest := city.upgrade_duration("academie")
		relaxed += seconds + fastest
		# La bibliothèque requiert l’académie 4, même sur une parcelle déjà libre.
		city.lot_levels["bosquet"] = 0 if level < World.LOT_BUILDINGS["bibliotheque"]["academy"] else World.MAX_BUILDING_LEVEL
		precedence += seconds + city.upgrade_duration("academie")
		paid_levels.append(seconds + fastest)
	return {"relaxed": relaxed, "precedence": precedence, "tiers": paid_levels}


static func simulate(scenario: String, policy := "production") -> Dictionary:
	var duo := scenario.begins_with("duo") or scenario.begins_with("combine")
	var arbitrage := scenario.begins_with("arbitrage")
	var market := scenario.begins_with("marche") or scenario.begins_with("combine") or arbitrage
	var atlas := Territory.new_map(START, duo)
	var city := World.new(START)
	var worlds := {"1": city}
	var host: Valley
	if duo:
		worlds["2"] = World.new(START)
		host = Valley.new()
		host._worlds = {1: city, 2: worlds["2"]}
		host.territory_map = atlas
	else:
		city.strategy_data[Territory.KEY] = atlas
	var stats := {"maximum": -1, "idle": 0, "work": 0, "policy": policy, "curve": [],
		"events": [], "block_seconds": {}, "imports": {}, "exports": {}, "allied": {},
		"sales": 0, "buys": 0, "caravans": 0, "expeditions": 0, "wins": 0, "campaigns": 0,
		"forge": [], "min_population": city.population, "arbitrage_profit": 0, "combat_cycle": 0,
		"rewarded_wins": 0}
	var resale := {}
	var elapsed := 0
	var sample := 0
	while elapsed <= 70 * DAY:
		var at := START + elapsed
		Actions.advance_map(worlds, at, atlas)
		if duo:
			_deliver(host, at)
		if _maximum(city):
			stats["maximum"] = elapsed
			break
		if sample < MILESTONES.size() and elapsed == MILESTONES[sample] * DAY:
			stats["curve"].append(_sample(city, MILESTONES[sample]))
			sample += 1
		stats["min_population"] = mini(stats["min_population"], city.population)
		if arbitrage:
			_resell(city, resale, stats)
		var options := _choices(city, policy)
		_start_construction(city, options, stats)
		options = _choices(city, policy)
		var reserve: Dictionary = options[0]["price"] if not options.is_empty() else {}
		if scenario != "sans-main-oeuvre":
			_staff(city, atlas, "1")
		if not scenario.ends_with("sans-carte"):
			_expand(city, atlas, "1", reserve, scenario)
		if scenario != "sans-recherche":
			_research(city, reserve)
		if scenario in ["forge", "guerre"]:
			_equipment(city, reserve, stats)
		if scenario == "guerre":
			_campaign(city, worlds, atlas, reserve, stats)
		if scenario.contains("combat") and elapsed < 12 * HOUR:
			_combat_economy(city, stats)
		elif scenario != "sans-expedition":
			_expedition(city, reserve, stats)
		if market:
			if arbitrage:
				_buy_for_resale(city, reserve, resale)
			_trade(city, reserve, options, stats)
		if duo:
			var ally: World = worlds["2"]
			_support(ally, atlas)
			_send_cargo(host, reserve, options, stats)
		var next := _next_event(worlds, atlas, at, options)
		if arbitrage and not resale.is_empty():
			next = mini(next, maxi(at + 1, int(resale["sell_at"])))
		elif arbitrage and _arbitrage_wanted(city, reserve):
			var phase := posmod(elapsed - int(_arbitrage_route(city)["phase"]), 540)
			next = mini(next, at + 540 - phase)
		if duo and not host._caravans.is_empty():
			next = mini(next, int(host._caravans[0]["due_at"]))
		if sample < MILESTONES.size():
			next = mini(next, START + MILESTONES[sample] * DAY)
		if not city.jobs.has("construction"):
			stats["idle"] += next - at
			for good: String in reserve:
				if city.resources[good] + 0.000001 < reserve[good]:
					stats["block_seconds"][good] = stats["block_seconds"].get(good, 0) + next - at
		elapsed = next - START
	if duo:
		host.free()
	stats["final"] = _sample(city, float(elapsed) / DAY)
	stats["rates"] = city.production_rates(true)
	stats["technologies"] = city.acquired_technologies()
	stats["conquests"] = ["2:-2", "-3:0"].filter(func(site: String) -> bool:
		return atlas["tiles"].get(site, {}).get("city") == "0:0")
	return stats


static func _maximum(city: World) -> bool:
	return Audit.UPGRADE_ORDER.all(func(site: String) -> bool:
		return city.building_level(site) == World.MAX_BUILDING_LEVEL)


static func _sample(city: World, day: float) -> Dictionary:
	var levels := [0, 0, 0, 0, 0, 0]
	var sum := 0
	for site: String in Audit.UPGRADE_ORDER:
		var level := city.building_level(site)
		levels[level] += 1
		sum += level
	var stock := {}
	for good: String in city.resources:
		stock[good] = snappedf(city.resources[good], 0.01)
	return {"day": day, "academy": city.building_level("academie"), "levels": levels,
		"sum": sum, "population": city.population, "stock": stock}


static func _choices(city: World, policy: String) -> Array[Dictionary]:
	var founding := Audit.founding_choices(city)
	if not founding.is_empty():
		for choice in founding:
			choice["build"] = ""
		return founding
	var choices: Array[Dictionary] = []
	var opening := policy == "ouverture" and city.now < START + 8 * HOUR
	for site: String in Audit.UPGRADE_ORDER:
		var level := city.building_level(site)
		if level == World.MAX_BUILDING_LEVEL or (opening and site != "academie" and not PRODUCTION.has(site)):
			continue
		var building: String = Audit.LOT_PLAN.get(site, "")
		if not building.is_empty() and level == 0 and building not in city.available_buildings(site):
			continue
		var price: Dictionary = World.LOT_BUILDINGS[building]["cost"] if not building.is_empty() and level == 0 else city.upgrade_cost(site)
		var score := _priority(city, site, level, policy)
		choices.append({"site": site, "build": building if level == 0 else "", "price": price, "score": score})
	choices.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["score"] > b["score"])
	return choices


static func _priority(city: World, site: String, level: int, policy: String) -> float:
	var academy := city.building_level("academie")
	var library_target := 4 if policy in ["librairie", "ouverture"] else 2
	if policy == "reference":
		return 100.0 - 20 * level - Audit.UPGRADE_ORDER.find(site) if site != "academie" else 110.0
	if site == "academie":
		if academy == 1 or policy == "académie":
			return 120.0
		if academy == 4 and city.building_level("bibliotheque") < library_target:
			return 74.0
		return 103.0
	if site == "bosquet" and level < library_target and academy == 4:
		return 107.0
	var position := Audit.UPGRADE_ORDER.find(site)
	if policy == "paliers":
		return 100.0 - 15.0 * level - position
	var good: String = PRODUCTION.get(site, "")
	if not good.is_empty():
		var rank := 111.0 if site in ["rives", "porte"] else 102.0
		return rank - 8.0 * level - position * 0.35
	# Les chantiers sans production remplissent les fenêtres, en commençant par les courts.
	return 65.0 - 11.0 * level - position * 0.2


static func _start_construction(city: World, choices: Array[Dictionary], stats: Dictionary) -> void:
	if city.jobs.has("construction"):
		return
	for choice: Dictionary in choices:
		if not city.can_afford(choice["price"], choice["site"]):
			continue
		var site: String = choice["site"]
		var level := city.building_level(site) + 1
		var order := ["upgrade", [site]] if choice["build"].is_empty() else ["build", [site, choice["build"]]]
		if Actions.perform(city, order[0], order[1])["ok"]:
			var due := int(city.jobs["construction"]["end"])
			stats["work"] += due - city.now
			stats["events"].append([city.now - START, due - START, site, level])
			return


static func _deposit(site: String) -> Dictionary:
	if not deposits.has(site):
		deposits[site] = Map.deposit(site)
	return deposits[site]


static func _staff(city: World, atlas: Dictionary, seat: String) -> void:
	if city.free_workers() == 0:
		return
	var rates := city.production_rates(true)
	var assignments := city.worker_assignments()
	var food_target := maxi(city.population, city.housing_capacity()) + 2
	var candidates: Array[Dictionary] = []
	for site: String in PRODUCTION:
		var good: String = PRODUCTION[site]
		if city.worker_slots(site) > assignments.get(site, 0):
			var weight := 10.0 if good == "ecus" else (8.0 if good == "pierre" else 4.0)
			if site in ["serre", "estacade"] and rates["vivres"] < food_target:
				weight = 30.0
			candidates.append({"site": site, "weight": weight})
	for site: String in atlas["tiles"]:
		var plot: Dictionary = atlas["tiles"][site]
		if atlas["cities"][plot["city"]]["seat"] != seat or city.worker_slots(site) <= assignments.get(site, 0):
			continue
		var deposit := _deposit(site)
		var good: String = deposit.get("resource", "")
		var weight: float = {"vivres": 26.0 if rates["vivres"] < food_target else 0.0,
			"pierre": 5.0, "bois": 4.0, "fer": 0.0, "cristaux": 6.0}.get(good, 0.0)
		if Tech.ESSENCES.has(good):
			weight = 2.0 if city.resources[good] < 20.0 else 0.0
		if weight > 0.0:
			candidates.append({"site": site, "weight": weight + minf(3.0, float(deposit["richness"]) * 0.15)})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["weight"] > b["weight"])
	for item: Dictionary in candidates:
		if city.free_workers() == 0:
			return
		var site: String = item["site"]
		var count := mini(city.free_workers(), city.worker_slots(site) - int(assignments.get(site, 0)))
		if ":" in site:
			Territory.perform_on_map(city, atlas, seat, ["workers", site, str(count)])
		else:
			for index in count:
				Actions.perform(city, "assign_worker", [site])


static func _expand(city: World, atlas: Dictionary, seat: String, reserve: Dictionary, scenario: String) -> void:
	var data := Territory.seat_view(atlas, seat, false)
	var capital: String = data["capital"]
	var bourg: String = Audit.BOURG if seat == "1" else "3:1"
	var target_specialty := {"bourg-vivres": "vivres", "bourg-recherche": "recherche"}.get(scenario, "bois") as String
	var found: bool = atlas["cities"].has(bourg) and atlas["cities"][bourg]["seat"] == seat
	if found and atlas["cities"][bourg]["specialty"] != target_specialty:
		Territory.perform_on_map(city, atlas, seat, ["specialty", bourg, target_specialty])
	var owners: Array[String] = [capital]
	if found:
		owners.append(bourg)
		if scenario == "bourg-recherche" and not data["surveyed"] and data["research"].is_empty():
			if _affords(city, Territory.RESEARCH_PRICE, reserve):
				Territory.perform_on_map(city, atlas, seat, ["research"])
		var flow := Territory.food(city, bourg, data)
		if flow["balance"] < 0 and flow.get("stock", atlas["cities"][bourg]["food"]) < -float(flow["balance"]) * 6.0:
			if city.food_balance_per_hour() > 0.0 and city.resources["vivres"] > 180:
				Territory.perform_on_map(city, atlas, seat, ["supply", bourg])
	for owner: String in owners:
		if not data["claims"].has(owner):
			var step := ""
			var land := 0
			for tile: String in data["tiles"]:
				if data["tiles"][tile]["city"] == owner:
					land += 1
			if owner == capital and seat == "1" and land < 5:
				for tile: String in Audit.FIRST_PLOTS:
					if owner in Territory.claim_sources_in(data, tile):
						step = tile
						break
			if step.is_empty() and city.now < START + 10 * DAY and owner == capital and not scenario.ends_with("terrain"):
				var needs: Array = Audit.DEPOSIT_GOALS if scenario in ["essences", "forge"] else ["givre_de_scories"]
				for good: String in needs:
					if atlas["tiles"].keys().any(func(tile: String) -> bool:
						return (_deposit(tile).get("resource") == good
							and atlas["cities"][atlas["tiles"][tile]["city"]]["seat"] == seat)):
						continue
					step = Audit._claim_step(data, owner, good)
					if not step.is_empty():
						break
			if step.is_empty() and land < (6 if owner == capital else 4):
				step = Audit._productive_frontier(data, owner)
			if not step.is_empty() and Territory.perform_on_map(city, atlas, seat, ["claim", step, owner])["ok"]:
				data["reserved_claims"][step] = true
		if data["work"].has(owner) or scenario.ends_with("terrain"):
			continue
		if owner == capital and not found and scenario != "sans-bourg" and _affords(city, Territory.BUILDINGS["prevot"]["price"], reserve):
			if Territory.perform_on_map(city, atlas, seat, ["build", bourg, "prevot"])["ok"]:
				continue
		_develop_land(city, atlas, data, seat, owner, reserve)


static func _develop_land(city: World, atlas: Dictionary, data: Dictionary, seat: String, owner: String,
		reserve: Dictionary) -> void:
	for good: String in ["pierre", "bois", "vivres"]:
		for tile: String in data["tiles"]:
			var plot: Dictionary = data["tiles"][tile]
			if plot["city"] != owner or plot["level"] >= 2 or _deposit(tile).get("resource") != good:
				continue
			if not plot["building"].is_empty() and plot["building"] != TERRAIN_PROJECTS[good]:
				continue
			var kind: String = TERRAIN_PROJECTS[good]
			var action := "repair" if plot.get("damaged", false) else ("build" if plot["level"] == 0 else "upgrade")
			var price := Territory.building_price(city, action, tile, kind, data)
			if not Territory.building_blocker(city, action, tile, data).is_empty() or not _affords(city, price, reserve):
				continue
			var order := [action, tile, kind] if action == "build" else [action, tile]
			if Territory.perform_on_map(city, atlas, seat, order)["ok"]:
				return


static func _affords(city: World, price: Dictionary, reserve: Dictionary) -> bool:
	return price.keys().all(func(good: String) -> bool:
		var budget := float(price[good]) + minf(float(reserve.get(good, 0)), city.storage_capacity(good))
		return city.resources[good] + 0.000001 >= budget)


static func _research(city: World, reserve: Dictionary) -> void:
	if not city.research_in_progress().is_empty():
		return
	for id: String in REQUIRED_TECH:
		if Tech.TECHNOLOGIES.has(id) and city.can_research(id) and _affords(city, Tech.TECHNOLOGIES[id]["cost"], reserve):
			Actions.perform(city, "research", [id])
			return


static func _equipment(city: World, reserve: Dictionary, stats: Dictionary) -> void:
	Audit._forge(city, reserve, {"forging": {}, "first_weapon": -1, "first_artifact": -1})
	Audit._equip(city)
	stats["forge"] = city.forged_items()


static func _expedition(city: World, reserve: Dictionary, stats: Dictionary) -> void:
	var combat := Strategy.battle(city)
	if combat.has("report"):
		stats["wins"] += int(combat["report"]["winner"] == "attacker")
		stats["rewarded_wins"] += int(not combat["reward"].is_empty())
		Actions.perform(city, "end_battle", [])
	if city.expedition_reward_wait() > 0:
		return
	var target := maxf(float(reserve.get("cristaux", 0)), 15.0)
	if city.resources["cristaux"] >= target or city.resources["herbes"] >= city.storage_capacity("herbes") * 0.95:
		return
	var price := city.expedition_cost("foret")
	if not _affords(city, price, reserve) or city.resources["vivres"] < 20:
		return
	if Strategy.selected_hero(city).is_empty():
		if _affords(city, Strategy.HEROES["flamme"]["cost"], reserve):
			Actions.perform(city, "train_hero", ["flamme"])
		return
	if Strategy.battle_active(city):
		return
	var scouts := int(Strategy.army(city)["eclaireur"])
	if scouts < 6:
		if _affords(city, Strategy.UNITS["eclaireur"]["cost"], reserve):
			Actions.perform(city, "train_unit", ["eclaireur"])
	elif Actions.perform(city, "start_battle", ["foret", {"eclaireur": 6}])["ok"]:
		stats["expeditions"] += 1


static func _combat_economy(city: World, stats: Dictionary) -> void:
	if city.building_level("academie") < 2:
		return
	var combat := Strategy.battle(city)
	if combat.has("report"):
		stats["wins"] += int(combat["report"]["winner"] == "attacker")
		stats["rewarded_wins"] += int(not combat["reward"].is_empty())
		Actions.perform(city, "end_battle", [])
	elif Strategy.battle_active(city):
		return
	if city.expedition_reward_wait() > 0:
		return
	if city.allegiance.is_empty():
		Actions.perform(city, "pledge", ["cendres"])
	if Strategy.selected_hero(city).is_empty():
		Actions.perform(city, "train_hero", ["flamme"])
		return
	if int(Strategy.army(city)["eclaireur"]) < 24:
		Actions.perform(city, "train_unit", ["eclaireur"])
		return
	var site := "tour" if int(stats["combat_cycle"]) % 3 == 2 else "foret"
	if Actions.perform(city, "start_battle", [site, {"eclaireur": 24}])["ok"]:
		stats["combat_cycle"] += 1
		stats["expeditions"] += 1


static func _campaign(city: World, worlds: Dictionary, atlas: Dictionary, reserve: Dictionary, stats: Dictionary) -> void:
	# Une campagne économique distincte de l’expédition récurrente.
	if stats["campaigns"] >= 2 or city.building_level("academie") < 3:
		return
	var scouts := int(Strategy.army(city)["eclaireur"])
	if scouts < 24 and _affords(city, Strategy.UNITS["eclaireur"]["cost"], reserve):
		Actions.perform(city, "train_unit", ["eclaireur"])
	elif scouts >= 24:
		var target := "2:-2" if stats["campaigns"] == 0 else "-3:0"
		if War.perform(atlas, worlds, "1", ["envoyer", target, {"eclaireur": 24}])["ok"]:
			stats["campaigns"] += 1


static func _support(city: World, atlas: Dictionary) -> void:
	_start_construction(city, _choices(city, "production"),
		{"work": 0, "events": []})
	_staff(city, atlas, "2")
	_expand(city, atlas, "2", {}, "duo")
	_research(city, {})


static func _send_cargo(host: Valley, reserve: Dictionary, options: Array[Dictionary], stats: Dictionary) -> void:
	var recipient: World = host._worlds[1]
	var donor: World = host._worlds[2]
	var pending := {}
	for trip: Dictionary in host._caravans:
		for good: String in trip["cargo"]:
			pending[good] = pending.get(good, 0) + trip["cargo"][good]
	var wanted := reserve.duplicate()
	if not recipient.jobs.is_empty():
		for index in mini(3, options.size()):
			for good: String in options[index]["price"]:
				wanted[good] = maxf(float(wanted.get(good, 0)), options[index]["price"][good])
	var donor_choices := _choices(donor, "production")
	var safe: Dictionary = donor_choices[0]["price"] if not donor_choices.is_empty() else {}
	var cargo := {}
	var remaining := Valley.CARAVAN_CAPACITY
	for good: String in ["ecus", "pierre", "cristaux", "bois", "herbes"]:
		var available := floori(donor.resources[good] - minf(float(safe.get(good, 0)), donor.storage_capacity(good)) * 0.65)
		var need := ceili(float(wanted.get(good, 0)) - recipient.resources[good] - pending.get(good, 0))
		var amount := mini(remaining, mini(available, need))
		if amount > 0:
			cargo[good] = amount
			remaining -= amount
	if cargo.is_empty():
		return
	if remaining > 0 and not recipient.jobs.has("construction") and not host._caravans.is_empty():
		return
	var id := "audit-%s" % stats["caravans"]
	if host._exchange_order(2, ["0:0", cargo, id], id)["ok"]:
		stats["caravans"] += 1
		for good: String in cargo:
			stats["allied"][good] = stats["allied"].get(good, 0) + cargo[good]


static func _deliver(host: Valley, at: int) -> void:
	var reports := {1: {"finished": []}, 2: {"finished": []}}
	for trip: Dictionary in host._caravans.duplicate():
		if int(trip["due_at"]) <= at:
			host._deliver_caravan(trip, reports)
			host._caravans.erase(trip)


static func _arbitrage_wanted(city: World, reserve: Dictionary) -> bool:
	return (not _arbitrage_route(city).is_empty() and city.resources["ecus"] >= 9
		and city.resources["ecus"] < float(reserve.get("ecus", 0)) + 70
		and city.strategy_data["shipments"].size() < 1 + mini(city.building_level("marche"), 3))


static func _arbitrage_route(city: World) -> Dictionary:
	var elapsed := city.now - START
	if elapsed < DAY - 540:
		return {"good": "pierre", "buy": "regain", "sell": "cerf", "phase": 180}
	if elapsed >= 18 * DAY:
		return {"good": "bois", "buy": "aube", "sell": "brume", "phase": 0}
	return {}


static func _buy_for_resale(city: World, reserve: Dictionary, resale: Dictionary) -> void:
	if not resale.is_empty() or not _arbitrage_wanted(city, reserve):
		return
	var route := _arbitrage_route(city)
	if posmod(city.now - START - int(route["phase"]), 540) != 0:
		return
	var quote := Strategy.trade_quote(city, route["buy"], route["good"])
	if int(quote["buy"]) > 3 or int(quote["max_buy"]) < 3:
		return
	var order := Actions.perform(city, "trade", [route["buy"], route["good"], "buy", 3])
	if order["ok"]:
		resale.merge({"paid": order["total"], "sell_at": city.now + 360, "route": route})


static func _resell(city: World, resale: Dictionary, stats: Dictionary) -> void:
	if resale.is_empty() or city.now < resale["sell_at"]:
		return
	var route: Dictionary = resale["route"]
	var quote := Strategy.trade_quote(city, route["sell"], route["good"])
	if int(quote["max_sell"]) < 3 or int(quote["sell"]) * 3 <= int(resale["paid"]):
		resale.clear()
		return
	var order := Actions.perform(city, "trade", [route["sell"], route["good"], "sell", 3])
	if order["ok"]:
		stats["arbitrage_profit"] += int(order["total"]) - int(resale["paid"])
	resale.clear()


static func _trade(city: World, reserve: Dictionary, options: Array[Dictionary], stats: Dictionary) -> void:
	var jobs: Array = city.strategy_data["shipments"]
	var rates := city.production_rates(true)
	var horizon := 0.25
	if city.jobs.has("construction"):
		horizon = maxf(horizon, (int(city.jobs["construction"]["end"]) - city.now) / float(HOUR))
	var wanted := reserve.duplicate()
	for index in mini(3, options.size()):
		for good: String in options[index]["price"]:
			wanted[good] = maxf(float(wanted.get(good, 0)), options[index]["price"][good])
	var incoming := {}
	var outstanding_sales := 0
	for shipment: Dictionary in jobs:
		if shipment["side"] == "buy":
			incoming[shipment["good"]] = incoming.get(shipment["good"], 0) + shipment["quantity"]
		else:
			outstanding_sales += int(shipment["total"])
	for route in range(jobs.size(), 1 + mini(city.building_level("marche"), 3)):
		var best := {}
		var best_score := 0.0
		var gold_target := maxf(float(wanted.get("ecus", 0)), city.storage_capacity("ecus") * 0.65)
		var gold_needed := gold_target - float(city.resources["ecus"]) - outstanding_sales
		var purchase_budget := float(city.resources["ecus"]) - minf(
			float(reserve.get("ecus", 0)), city.storage_capacity("ecus"))
		for good: String in Strategy.MARKET_GOODS:
			var stock := float(city.resources[good])
			var forecast := maxf(stock, minf(city.storage_capacity(good), stock + float(rates[good]) * horizon))
			var need := ceili(float(wanted.get(good, 0)) - forecast - incoming.get(good, 0))
			var surplus := floori(stock - minf(float(wanted.get(good, 0)), city.storage_capacity(good) * 0.60))
			if good == "vivres":
				surplus = mini(surplus, floori(stock - maxf(120.0, city.storage_capacity(good) * 0.45)))
			if city.building_level("academie") < 3:
				surplus = maxi(0, surplus - 85)
			if (need <= 0 or purchase_budget <= 0) and (surplus <= 0 or gold_needed <= 0):
				continue
			for partner: String in Strategy.CITIES:
				var quote := Strategy.trade_quote(city, partner, good)
				if not quote["ok"]:
					continue
				var seconds := float(quote["seconds"])
				var quantity := mini(need, mini(int(quote["max_buy"]), floori(purchase_budget / quote["buy"])))
				var score := 0.0
				if quantity > 0:
					score = quantity / (float(quote["buy"]) * sqrt(seconds))
					if score > best_score:
						best = {"side": "buy", "good": good, "partner": partner, "quantity": quantity}
						best_score = score
				quantity = mini(surplus, int(quote["max_sell"]))
				if quantity > 0 and gold_needed > 0:
					score = quantity * float(quote["sell"]) / seconds * 0.11
					if score > best_score:
						best = {"side": "sell", "good": good, "partner": partner, "quantity": quantity}
						best_score = score
		if best.is_empty():
			break
		var reply := Actions.perform(city, "trade", [best["partner"], best["good"], best["side"], best["quantity"]])
		if not reply["ok"]:
			break
		if best["side"] == "buy":
			stats["buys"] += 1
			stats["imports"][best["good"]] = stats["imports"].get(best["good"], 0) + best["quantity"]
			incoming[best["good"]] = incoming.get(best["good"], 0) + best["quantity"]
		else:
			stats["sales"] += 1
			stats["exports"][best["good"]] = stats["exports"].get(best["good"], 0) + best["quantity"]
			outstanding_sales += int(reply["total"])


static func _next_event(worlds: Dictionary, atlas: Dictionary, at: int, options: Array[Dictionary]) -> int:
	@warning_ignore("integer_division")
	var next := START + ((at - START) / HOUR + 1) * HOUR
	for seat: String in worlds:
		var city: World = worlds[seat]
		for job: Dictionary in city.jobs.values():
			next = mini(next, int(job["end"]))
		for job: Dictionary in Territory.activity_rows(city, Territory.seat_view(atlas, seat, false)):
			next = mini(next, maxi(at + 1, int(job["end"])))
		for queue: String in ["training", "shipments"]:
			for job: Dictionary in city.strategy_data[queue]:
				next = mini(next, int(job["due_at"]))
		if Strategy.battle_active(city):
			var state: Dictionary = Strategy.battle(city)["state"].duplicate(true)
			var remaining := Strategy.BATTLE_LIMIT_SECONDS - int(state["elapsed_ms"]) / 1000.0
			Battle.advance(state, remaining)
			next = mini(next, int(state["started_at"]) + ceili(Battle.real_ms_of(state, int(state["elapsed_ms"])) / 1000.0))
		elif city.expedition_reward_wait() > 0:
			next = mini(next, at + city.expedition_reward_wait())
		var research := city.research_in_progress()
		if not research.is_empty():
			next = mini(next, int(research["end"]))
	var capital: World = worlds["1"]
	if not capital.jobs.has("construction"):
		next = mini(next, _next_affordable(capital, options, next))
	return maxi(at + 1, War.next_boundary(atlas, at, next))


static func _next_affordable(city: World, options: Array[Dictionary], limit: int) -> int:
	var rates := city.production_rates(true)
	for choice: Dictionary in options:
		var delay := 0
		for good: String in choice["price"]:
			var price := float(choice["price"][good])
			var missing := price - float(city.resources[good])
			if missing <= 0.000001:
				continue
			if price > city.storage_capacity(good) or rates[good] <= 0.0:
				delay = limit - city.now
				break
			delay = maxi(delay, ceili(maxf(0.0, missing - 0.000001) * HOUR / float(rates[good])))
		limit = mini(limit, city.now + maxi(1, delay))
	return limit


func _run_probes() -> void:
	var results := {"market": _probe_market(), "forest": _probe_forest(), "offline": _probe_offline(),
		"volume": _probe_market_volume(), "war": _probe_war(), "tour": _probe_tower(), "capacity": _probe_capacity()}
	for id: String in results:
		print("SONDE ", id, " ", JSON.stringify(results[id]))
	quit(1 if results.values().any(func(result: Dictionary) -> bool: return result.is_empty()) else 0)


static func _probe_market() -> Dictionary:
	# Rejoue les circuits de l’audit d’origine même après la disparition des marges.
	var routes := {
		0: ["pierre", "regain", "cerf", 2, 360, 540],
		7: ["bois", "aube", "silex", 0, 540, 1080],
		18: ["bois", "aube", "brume", 0, 360, 540],
		30: ["bois", "aube", "brume", 0, 360, 540],
	}
	var findings := {}
	for day: int in routes:
		var city := World.new(START)
		var atlas := Territory.map_state(city)
		var route: Array = routes[day]
		var good: String = route[0]
		var at := START + day * DAY + 540 + int(route[3]) * Strategy.MARKET_PERIOD
		city.resources["ecus"] = city.storage_capacity("ecus") if day == 30 else 200.0
		for site: String in city.worker_assignments():
			city.release_workers(site, city.worker_assignments()[site])
		var initial_gold := float(city.resources["ecus"])
		var initial_good := float(city.resources[good])
		var prices: Array[int] = []
		var best_margin := -100
		for repetition in 12:
			Actions.advance(city, at, atlas)
			var debit := Actions.perform(city, "trade", [route[1], good, "buy", 3])
			if not debit["ok"]:
				return {}
			Actions.advance(city, at + int(route[4]), atlas)
			var credit := Actions.perform(city, "trade", [route[2], good, "sell", 3])
			if not credit["ok"]:
				return {}
			if prices.is_empty():
				@warning_ignore("integer_division")
				prices.assign([int(debit["total"]) / 3, int(credit["total"]) / 3])
			@warning_ignore("integer_division")
			best_margin = maxi(best_margin, (int(credit["total"]) - int(debit["total"])) / 3)
			Actions.advance(city, int(credit["due_at"]), atlas)
			at += int(route[5])
		if not is_equal_approx(initial_good, city.resources[good]):
			return {}
		findings[day] = {"good": good, "buy_city": route[1], "sell_city": route[2], "quantity": 3,
			"first_prices": prices, "best_margin_per_unit": best_margin,
			"gain_12": city.resources["ecus"] - initial_gold}
	return findings


static func _probe_market_volume() -> Dictionary:
	var city := World.new(START)
	var atlas := Territory.map_state(city)
	# Configuration isolée : les marchés de niveau 5 disposent de lots de 26.
	city.lots["porte"] = "marche"
	city.lot_levels["porte"] = 5
	city.lots["remparts"] = "ecurie"
	city.lot_levels["remparts"] = 5
	city.resources["ecus"] = 2000.0
	for site: String in city.worker_assignments():
		city.release_workers(site, city.worker_assignments()[site])
	var good := "bois"
	var partner := "aube"
	for phase in Strategy.SUPPLY_SWING.size():
		var at := START + 18 * DAY + phase * Strategy.MARKET_PERIOD
		Actions.advance(city, at, atlas)
		var quote := Strategy.trade_quote(city, partner, good)
		var stock := int(quote["stock"])
		var quantity := int(quote["capacity"])
		if stock < quantity:
			continue
		var cash := float(city.resources["ecus"])
		var buy := Actions.perform(city, "trade", [partner, good, "buy", quantity])
		if not buy["ok"]:
			return {}
		Actions.advance(city, int(buy["due_at"]), atlas)
		var sell := Actions.perform(city, "trade", [partner, good, "sell", quantity])
		if not sell["ok"]:
			return {}
		Actions.advance(city, int(sell["due_at"]), atlas)
		var after := Strategy.trade_quote(city, partner, good)
		var gain := float(city.resources["ecus"]) - cash
		if int(after["stock"]) == stock and city.now < at + Strategy.MARKET_PERIOD:
			var duration := city.now - at
			for index in range(1, 12):
				@warning_ignore("integer_division")
				var started := at + (index / 3) * Strategy.MARKET_PERIOD * Strategy.SUPPLY_SWING.size()
				started += (index % 3) * duration
				Actions.advance(city, started, atlas)
				var repeated_buy := Actions.perform(city, "trade", [partner, good, "buy", quantity])
				if not repeated_buy["ok"] or repeated_buy["total"] != buy["total"]:
					return {}
				Actions.advance(city, int(repeated_buy["due_at"]), atlas)
				var repeated_sell := Actions.perform(city, "trade", [partner, good, "sell", quantity])
				if not repeated_sell["ok"] or repeated_sell["total"] != sell["total"]:
					return {}
				Actions.advance(city, int(repeated_sell["due_at"]), atlas)
			return {"city": partner, "good": good, "quantity": quantity, "stock_before_and_after": stock,
				"buy": buy["total"], "sell": sell["total"], "gain": gain, "seconds": duration,
				"day": 18, "phase": phase, "gain_12": city.resources["ecus"] - cash, "seconds_12": city.now - at}
	return {}


static func _train_scouts(city: World, count: int) -> bool:
	if not Actions.perform(city, "train_hero", ["flamme"])["ok"]:
		return false
	for index in count:
		if not Actions.perform(city, "train_unit", ["eclaireur"])["ok"]:
			return false
		var next := 0
		for job: Dictionary in city.strategy_data["training"]:
			next = maxi(next, int(job["due_at"]))
		Actions.advance(city, next)
	return true


static func _probe_forest() -> Dictionary:
	var findings := {}
	for amount: int in [6, 12, 24]:
		var city := World.new(START)
		Actions.advance(city, START + 2 * HOUR)
		if not _train_scouts(city, amount):
			return {}
		Actions.perform(city, "pledge", ["cendres"])
		for site: String in city.worker_assignments():
			city.release_workers(site, city.worker_assignments()[site])
		var started := city.now
		var before := city.resources.duplicate()
		var population := city.population
		var wins := 0
		var rewarded := 0
		var first := {}
		for index in 12:
			var order := Actions.perform(city, "start_battle", ["foret", {"eclaireur": amount}])
			if not order["ok"]:
				break
			while Strategy.battle_active(city):
				Actions.advance(city, city.now + 1)
			var report: Dictionary = Strategy.battle(city)["report"]
			wins += int(report["winner"] == "attacker")
			rewarded += int(not Strategy.battle(city)["reward"].is_empty())
			if index == 0:
				first = {"seconds": city.now - started, "remaining_scouts": Strategy.army(city)["eclaireur"],
					"reward": Strategy.battle(city)["reward"], "winner": report["winner"],
					"casualties": report["forces"]["attacker"]["sources"]["attacker"]}
			Actions.perform(city, "end_battle", [])
			while Strategy.army(city)["eclaireur"] < amount:
				var training := Actions.perform(city, "train_unit", ["eclaireur"])
				if not training["ok"]:
					return {}
				Actions.advance(city, int(training["due_at"]))
		findings[amount] = {"first": first, "seconds": city.now - started,
			"wins": wins, "rewarded_wins": rewarded, "remaining_scouts": Strategy.army(city)["eclaireur"],
			"population_before": population, "population_after": city.population, "housing": city.housing_capacity(),
			"convalescence": city.strategy_data.get("convalescence", {}).get("count", 0),
			"net_crystals": city.resources["cristaux"] - before["cristaux"],
			"net_herbs": city.resources["herbes"] - before["herbes"],
			"net_wood": city.resources["bois"] - before["bois"]}
	return findings


static func _probe_tower() -> Dictionary:
	var city := World.new(START)
	Actions.advance(city, START)
	if not Actions.perform(city, "upgrade", ["academie"])["ok"]:
		return {}
	Actions.advance(city, START + 3 * HOUR)
	if not _train_scouts(city, 24):
		return {}
	Actions.perform(city, "pledge", ["cendres"])
	var cost := city.expedition_cost("tour")
	for site: String in city.worker_assignments():
		city.release_workers(site, city.worker_assignments()[site])
	var tower := _probe_fight(city, "tour")
	if tower.is_empty():
		return {}
	var before := city.resources.duplicate()
	var population := city.population
	var at := city.now
	for cycle in 4:
		for site: String in ["foret", "foret", "tour"]:
			var fight := _probe_fight(city, site)
			if fight.get("winner") != "attacker":
				return {}
			while Strategy.army(city)["eclaireur"] < 24:
				var training := Actions.perform(city, "train_unit", ["eclaireur"])
				if not training["ok"]:
					return {}
				Actions.advance(city, int(training["due_at"]))
	var goods := {}
	for good: String in ["bois", "herbes", "cristaux"]:
		goods[good] = city.resources[good] - before[good]
	return {"tower": tower, "tower_cost": cost, "cycles": 4, "seconds": city.now - at,
		"net": goods, "additional_population": city.population - population, "army": Strategy.army(city)}


static func _probe_fight(city: World, site: String) -> Dictionary:
	var at := city.now
	var order := Actions.perform(city, "start_battle", [site, {"eclaireur": 24}])
	if not order["ok"]:
		return {}
	while Strategy.battle_active(city):
		Actions.advance(city, city.now + 1)
	var battle := Strategy.battle(city)
	var result := {"seconds": city.now - at, "reward": battle["reward"], "winner": battle["report"]["winner"]}
	Actions.perform(city, "end_battle", [])
	return result


static func _probe_war() -> Dictionary:
	var city := World.new(START)
	var atlas := Territory.map_state(city)
	var worlds := {"1": city}
	Actions.advance(city, START + HOUR)
	if not _train_scouts(city, 24):
		return {}
	var findings := {}
	for target: String in [Map.RAID_SITES[0], "-3:0"]:
		var before := city.resources.duplicate()
		var at := city.now
		var sent := War.perform(atlas, worlds, "1", ["envoyer", target, {"eclaireur": Strategy.army(city)["eclaireur"]}])
		if not sent["ok"]:
			findings[target] = sent
			continue
		var campaign: Dictionary = atlas["wars"][sent["war_id"]]
		while campaign["finished_at"] == 0 and city.now < at + 5 * DAY:
			var next := War.next_boundary(atlas, city.now, city.now + HOUR)
			Actions.advance(city, maxi(city.now + 1, next), atlas)
		findings[target] = {"elapsed": city.now - at,
			"result": campaign["state"].get("result", {}), "army": Strategy.army(city).duplicate(),
			"deposit": _deposit(target), "kingdom_remains": atlas["kingdoms"].has(target),
			"ecus_gain_with_production": float(city.resources["ecus"]) - before["ecus"]}
		if target == "-3:0" and not atlas["kingdoms"].has(target):
			findings[target]["still_quoted"] = Strategy.trade_quote(city, "aube", "bois")["ok"]
			var trade := Actions.perform(city, "trade", ["aube", "bois", "sell", 1])
			if trade["ok"]:
				Actions.advance(city, int(trade["due_at"]), atlas)
				findings[target]["ghost_sale_ecus"] = city.resources["ecus"] - before["ecus"]
	return findings


static func _probe_offline() -> Dictionary:
	var towns := [World.new(START), World.new(START)]
	var due := 0
	for city: World in towns:
		Actions.advance(city, START)
		if not Actions.perform(city, "upgrade", ["futaie"])["ok"]:
			return {}
		Actions.advance(city, int(city.jobs["construction"]["end"]))
		city.assign_workers("futaie", 1)
		if not Actions.perform(city, "upgrade", ["serre"])["ok"]:
			return {}
		due = city.jobs["construction"]["end"]
	for n in range(1, 73):
		Actions.advance(towns[0], START + n * HOUR)
	Actions.advance(towns[1], START + 3 * DAY)
	var a: World = towns[0]
	var b: World = towns[1]
	var maximum_delta := 0.0
	for good: String in a.resources:
		maximum_delta = maxf(maximum_delta, absf(float(a.resources[good]) - b.resources[good]))
	var matches: bool = (a.levels == b.levels and a.lot_levels == b.lot_levels and a.population == b.population
		and a.strategy_data["markets"] == b.strategy_data["markets"])
	var old := b.now
	Actions.advance(b, START + HOUR)
	if not matches or maximum_delta > 0.001 or b.now != old:
		return {}
	return {"academy_order_seconds": due - START, "academy_at_j3": a.building_level("academie"),
		"population": a.population, "resource_max_delta": maximum_delta, "same_markets": matches}


static func _probe_capacity() -> Dictionary:
	var city := World.new(START)
	city.lots = Audit.LOT_PLAN.duplicate()
	for site: String in World.LOTS:
		city.lot_levels[site] = 4
	for site: String in World.BUILDINGS:
		city.levels[site] = 4
	var findings := {}
	for academy in [3, 4, 5]:
		city.levels["academie"] = academy
		var blockers := {}
		for site: String in Audit.UPGRADE_ORDER:
			var exceeding := {}
			var price := city.upgrade_cost(site)
			for good: String in price:
				var capacity := city.storage_capacity(good)
				if price[good] > capacity:
					exceeding[good] = [price[good], capacity]
			if not exceeding.is_empty():
				blockers[site] = exceeding
		findings[academy] = blockers
	return findings
