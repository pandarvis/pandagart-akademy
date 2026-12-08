extends RefCounted
## A policy reads the visible city and map. Only the simulator can submit its orders.

const PopulationUnits = preload("res://scripts/population_units.gd")
const Audit = preload("res://tools/economy_audit.gd")
const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const Influence = preload("res://scripts/territory_influence.gd")
const Map = preload("res://scripts/territory_map.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const Goals = preload("res://scripts/academy_goals.gd")
const Relics = preload("res://scripts/relic_catalog.gd")
const Commerce = preload("res://scripts/commerce.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const Blockades = preload("res://scripts/blockades.gd")
const WarMap = preload("res://scripts/war_map.gd")

const HOUR := 3600
const DAY := 24 * HOUR
const PROFILES := {
	"prudent": {"name": "Prudent", "hours": [0, 5, 11, 14]},
	"batisseur": {"name": "Bâtisseur pressé", "hours": [0, 2, 4, 7, 10, 14, 16]},
	"guerrier": {"name": "Guerrier", "hours": [0, 3, 7, 11, 15]},
	"commercant": {"name": "Commerçant", "hours": [0, 3, 6, 10, 14]},
	"couple": {"name": "Couple coopératif", "hours": [0, 4, 10, 14], "ally_hours": [1, 6, 11, 15]},
	"occasionnel": {"name": "Joueur occasionnel", "hours": [0, 5, 13]},
	"24h": {"name": "24 h/24", "hours": []},
}
const RESOURCES := {"vivres": "ferme", "pierre": "carriere", "bois": "scierie"}
const ECONOMY := ["serre", "futaie", "clos", "rives", "porte", "estacade", "atelier", "coteau"]
const TRANSFER_SITES := {"futaie": "bois", "rives": "pierre", "porte": "ecus", "atelier": "cristaux"}
const RESEARCH_ORDER := ["economie", "militaire"]
const AID_GOALS := {"1": {"bois": 150, "herbes": 95}, "2": {"vivres": 95_000, "pierre": 75}}
const AID_RESERVES := {"bois": 55, "herbes": 40, "vivres": 35_000, "pierre": 30}
const AID_REQUEST_LIFETIME := 6 * HOUR
const AID_ECUS_TARGET := 600
const AID_ECUS_RESERVE := 350
const AID_ECUS_LIMIT := 250
const FRONTIER_PLOTS := 8
const PREPARATION_INTERVAL := 8 * HOUR
const TRADE_INTERVAL := HOUR
## Le commerçant escorte ses routes exposées avec quelques gardes.
const ESCORT_RISK := 0.15
## Armées de masse (P2) : effectifs en soldats, anciennes unités × Strategy.ArmyUnits.COMPANY.
const ESCORT_GUARDS := 4 * Strategy.ArmyUnits.COMPANY
const SCOUT_PARTY := 6 * Strategy.ArmyUnits.COMPANY
## Objectifs du profil de test pour exercer les lots jusqu’aux armées de fin de jeu.
const WARRIOR_ARMY_BY_ACADEMY := [200, 500, 3000, 10_000, 20_000]
const WAR_PEACE_AFTER := 3 * DAY
const WAR_REST := 5 * DAY
const BLOCKADE_ROTATION := 2 * DAY
const BLOCKADE_SCOUTS := 200
const ROUTE_SEARCH := 6 * HOUR

var profile: String
var seat: String
var next_visit := 0
var aid_request := {"at": 0, "goods": {}}
var _visit_index := 0
var _hours: Array
var _last_campaign := -DAY
var _last_expedition := -DAY
var _last_preparation := -DAY
var _last_trade := -DAY
var _last_post := -BLOCKADE_ROTATION
var _last_station := -BLOCKADE_ROTATION
var _last_route_search := -DAY
var _route_choice := ""
var _claim_map_signature: Array = []
var _claim_routes := {}


func _init(id: String, player: String) -> void:
	profile = id
	seat = player
	var spec: Dictionary = PROFILES[profile]
	_hours = spec["hours"] if seat == "1" else spec["ally_hours"]
	if not _hours.is_empty():
		next_visit = _hours[0] * HOUR


func schedule_next_visit() -> void:
	_visit_index += 1
	if _hours.is_empty():
		next_visit += 5 * 60
	else:
		@warning_ignore("integer_division")
		next_visit = _visit_index / _hours.size() * DAY + _hours[_visit_index % _hours.size()] * HOUR


func channels() -> Array:
	match profile:
		"guerrier": return ["goals", "peace", "blockade", "army", "construction", "territory", "research", "forge", "trade"]
		"commercant": return ["goals", "peace", "trade", "construction", "territory", "research", "forge", "army"]
		"couple": return ["goals", "peace", "aid", "construction", "territory", "research", "forge", "trade", "army"]
		"prudent": return ["goals", "peace", "territory", "construction", "research", "forge", "trade", "army"]
	return ["goals", "peace", "construction", "territory", "research", "forge", "trade", "army"]


func candidate(channel: String, city: World, atlas: Dictionary, ally_request: Dictionary) -> Dictionary:
	match channel:
		"goals": return _goals(city)
		"construction": return _construction(city)
		"territory": return _territory(city, Territory.seat_view(atlas, seat, false))
		"research": return _research(city)
		"forge": return _forge(city)
		"army": return _army(city, atlas)
		"peace": return _peace(city, atlas)
		"blockade": return _blockade(city, atlas)
		"trade": return _trade(city, atlas)
		"aid": return _aid(city, atlas, ally_request)
		"preparation": return _preparation(city, Territory.seat_view(atlas, seat, false))
	return {}


func note_success(order: Dictionary, now: int) -> void:
	if order.get("preparation", false):
		_last_preparation = now
	match order["command"]:
		"guerre":
			# Déclarer la guerre ou faire la paix n’est pas une campagne : seul l’envoi d’une armée compte.
			if order["args"][0] == "envoyer":
				_last_campaign = now
			elif order["args"][0] == "poste_blocus":
				_last_post = now
			elif order["args"][0] == "stationner":
				_last_station = now
		"start_battle": _last_expedition = now
		"commerce": _last_trade = now


func _goals(city: World) -> Dictionary:
	var saved := Goals.state(city)
	if saved.get("attained", false) and not saved["celebrated"]:
		return _order("academy_ceremony", [])
	var quest := Goals.quest(city)
	if quest.get("ready", false):
		var order := _order("academy_quest", [quest["id"]])
		order["reward"] = {quest["good"]: quest["amount"]}
		return order
	for row: Dictionary in Goals.daily_rows(city):
		if row["ready"]:
			var order := _order("goal_claim", [row["id"], str(int(saved["day"]))])
			order["reward"] = {row["good"]: row["amount"]}
			return order
	return {}


func _forge(city: World) -> Dictionary:
	if city.building_level("academie") < 4:
		return {}
	var forged := city.forged_items()
	for id: String in forged:
		if Relics.ARTIFACTS.get(id, {}).get("rarity") == "legendaire":
			return {}
	return _priced(city, "forge", ["vitrail_des_serments"], Relics.ARTIFACTS["vitrail_des_serments"]["cost"])


func share_needs(city: World) -> void:
	# Each player volunteers only what they need, during a scheduled visit.
	aid_request = {"at": city.now, "goods": {}}
	var rate := city.production_rates(true)
	var goals: Dictionary = AID_GOALS[seat]
	for good: String in goals:
		var stock := float(city.resources[good])
		var room := city.storage_capacity(good) - stock - float(rate[good]) * 6.0
		var scale := PopulationUnits.resource_scale(good)
		var quantity := floori(minf(room, goals[good] - stock) / scale) * scale
		if quantity >= 5 * scale:
			aid_request["goods"][good] = quantity
	var need := floori(AID_ECUS_TARGET - float(city.resources["ecus"]) - float(rate["ecus"]) * 2.0)
	if need > 0:
		aid_request["ecus"] = need


func staffing_orders(city: World, atlas: Dictionary) -> Array[Dictionary]:
	var assignments := city.worker_assignments()
	var free := city.free_workers()
	var orders: Array[Dictionary] = []
	var data := Territory.seat_view(atlas, seat, false)
	var scarce := ["givre_de_scories", "ambre_de_lisiere", "foudre_de_veine", "fer"]
	var candidates := {}
	for id: String in data["tiles"]:
		var plot: Dictionary = data["tiles"][id]
		if data["cities"][plot["city"]]["seat"] == seat and Map.deposit_assignment_blocker(plot).is_empty():
			var good: String = Audit._deposit(id).get("resource", "")
			if not good.is_empty() and city.resources[good] < 0.9 * city.storage_capacity(good):
				if not candidates.has(good):
					candidates[good] = []
				candidates[good].append(id)
	if free == 0:
		return _transfer_workers(city, assignments, candidates, scarce)
	for good: String in scarce:
		for id: String in candidates.get(good, []):
			var count := mini(free, city.worker_slots(id) - int(assignments.get(id, 0)))
			if count > 0:
				orders.append(_order("territoire", ["workers", id, str(count)]))
				free -= count
	for site: String in ECONOMY:
		var count := mini(free, city.worker_slots(site) - int(assignments.get(site, 0)))
		for index in ceili(float(count) / PopulationUnits.STAFFING_STEP):
			orders.append(_order("assign_worker", [site]))
		free -= count
	for good: String in ["vivres", "pierre", "bois", "cristaux", "herbes"]:
		for id: String in candidates.get(good, []):
			if free == 0:
				return orders
			var count := mini(free, city.worker_slots(id) - int(assignments.get(id, 0)))
			if count > 0:
				orders.append(_order("territoire", ["workers", id, str(count)]))
				free -= count
	return orders


func _transfer_workers(city: World, assignments: Dictionary, sites: Dictionary, scarce: Array) -> Array[Dictionary]:
	for good: String in scarce:
		if city.resources[good] >= 0.5 * city.storage_capacity(good):
			continue
		for id: String in sites.get(good, []):
			if city.worker_slots(id) <= int(assignments.get(id, 0)):
				continue
			for origin: String in assignments:
				var output: String = Audit._deposit(origin).get("resource", "") if ":" in origin else TRANSFER_SITES.get(origin, "")
				if output.is_empty() or output == "vivres" or output in scarce:
					continue
				if city.resources[output] < 0.8 * city.storage_capacity(output):
					continue
				var count := mini(PopulationUnits.COHORT, mini(int(assignments[origin]), city.worker_slots(id) - int(assignments.get(id, 0))))
				var orders: Array[Dictionary] = []
				if ":" in origin:
					orders.append(_order("territoire", ["workers", origin, str(-count)]))
				else:
					for index in ceili(float(count) / PopulationUnits.STAFFING_STEP):
						orders.append(_order("release_worker", [origin]))
				orders.append(_order("territoire", ["workers", id, str(count)]))
				return orders
	return []


func _construction(city: World) -> Dictionary:
	if not city.has_construction_capacity():
		return {"blocker": city.construction_blocker("")}
	var choices := Audit._construction_choices(city)
	if choices.is_empty():
		return {}
	var academy := city.building_level("academie")
	if Audit.founding_choices(city).is_empty():
		choices.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return _build_rank(city, a, academy) < _build_rank(city, b, academy))
	var preferred := {}
	for choice: Dictionary in choices:
		var site: String = choice["site"]
		var command := "build" if choice.has("build") else "upgrade"
		var args := [site, choice["build"]] if command == "build" else [site]
		var order := _priced(city, command, args, choice["price"])
		if order["blocker"].is_empty():
			return order
		if preferred.is_empty():
			preferred = order
		# Save for an academy upgrade once the core production buildings exist.
		if (site == "academie" and academy > 1 and city.building_level("rives") > 0
				and city.building_level("porte") > 0 and profile in ["batisseur", "24h"]):
			break
	return preferred


func _build_rank(city: World, choice: Dictionary, academy: int) -> int:
	var site: String = choice["site"]
	var level := city.building_level(site)
	if academy == 1 and site == "academie":
		return 0 if profile != "prudent" else 4
	if profile == "commercant" and site in ["porte", "remparts"] and level < 3:
		return level
	if profile == "guerrier" and site in ["halles", "belvedere"] and level < 2:
		return 2 + level
	if site == "bosquet" and academy == 4 and level == 0:
		return 1
	if site in ["rives", "porte", "clos", "estacade", "coteau"] and level == 0:
		return 2
	if profile in ["prudent", "occasionnel", "couple"] and site in ECONOMY and level < academy:
		return 4 + level * 2 + ECONOMY.find(site)
	if site == "academie":
		return 3 if profile in ["batisseur", "24h"] else 17
	return 25 + 10 * level


func _research(city: World) -> Dictionary:
	if not city.research_in_progress().is_empty():
		return {"blocker": "Une recherche est déjà en cours."}
	var branches := ["militaire", "economie"] if profile == "guerrier" else RESEARCH_ORDER
	var preferred := {}
	var acquired := city.acquired_technologies()
	for branch: String in branches:
		for id: String in Tech.TECHNOLOGIES:
			var spec: Dictionary = Tech.TECHNOLOGIES[id]
			if spec["branch"] != branch or id in acquired:
				continue
			var blocker := city.research_blocker(id)
			var order := _priced(city, "research", [id], spec["cost"])
			order["blocker"] = blocker
			if blocker.is_empty():
				return order
			if (preferred.is_empty() or (preferred["missing"].is_empty() and not order["missing"].is_empty()
					and city.missing_research_prerequisites(id).is_empty())):
				preferred = order
	return preferred


## Le robot paie une fois après le lancement d’un rattachement et garde de quoi
## payer deux jours de solde, avec une réserve minimale pour ses autres ordres.
func accelerate_claim(city: World, atlas: Dictionary, id: String) -> Dictionary:
	var offer := Territory.claim_acceleration(city, Territory.seat_view(atlas, seat, false), id)
	if offer.is_empty() or _influence_budget(city) < offer["price"]:
		return {}
	return _order("territoire", ["accelerate_claim", id])


func _influence_budget(city: World) -> float:
	return float(city.resources["ecus"]) - maxf(100.0, 2.0 * city.daily_pay())


func _territory(city: World, data: Dictionary) -> Dictionary:
	var capital: String = data["capital"]
	var bourgs: Array[String] = []
	var owned_goods := {}
	var plots_by_city := {}
	for id: String in data["cities"]:
		if id == capital or data["cities"][id]["seat"] != seat:
			continue
		bourgs.append(id)
		if data["cities"][id]["specialty"] == "equilibre":
			return _order("territoire", ["specialty", id, "vivres"])
		if (not data["supplies"].has(id) and data["cities"][id]["food"] < 35_000
				and city.resources["vivres"] >= Territory.SUPPLY_AMOUNT + World.GROWTH_FOOD_RESERVE):
			return _order("territoire", ["supply", id])
	var needs_bourgs := bourgs.size() < Goals.BOURGS_REQUIRED
	var settlement_frontier := ""
	if needs_bourgs and city.building_level("academie") >= 2 and not data["work"].has(capital):
		for id: String in data["tiles"]:
			if data["tiles"][id]["city"] == capital and "prevot" in Territory.build_options(city, id, data):
				return _priced(city, "territoire", ["build", id, "prevot"], Territory.BUILDINGS["prevot"]["price"])
	for id: String in data["tiles"]:
		var plot: Dictionary = data["tiles"][id]
		var owner: String = plot["city"]
		if data["cities"][owner]["seat"] != seat or id == owner:
			continue
		var stabilization := Influence.stabilize_price(plot, city.now)
		if stabilization > 0 and Influence.loss_remaining(plot, city.now) <= Influence.WARNING_BEFORE \
				and _influence_budget(city) >= stabilization:
			return _order("territoire", ["stabilize", id])
		plots_by_city[owner] = int(plots_by_city.get(owner, 0)) + 1
		var good: String = Audit._deposit(id).get("resource", "")
		owned_goods[good] = true
		var options := Territory.build_options(city, id, data)
		if needs_bourgs and owner == capital and city.building_level("academie") >= 2:
			if settlement_frontier.is_empty():
				for offset: Vector2i in Map.NEIGHBORS:
					var cell := Map.coordinates(id) + offset
					var neighbor := Map.key(cell)
					if Map.terrain(cell) in Territory.BUILDINGS["prevot"]["terrains"] and Audit._open_tile(data, neighbor):
						settlement_frontier = neighbor
						break
		if data["work"].has(owner):
			continue
		var kind: String = "carriere" if Tech.ESSENCES.has(good) else RESOURCES.get(good, "")
		if kind.is_empty() or (Tech.ESSENCES.has(good) and city.resources[good] >= 0.8 * city.storage_capacity(good)):
			continue
		var action := "repair" if plot.get("damaged", false) else "build"
		if action == "build" and kind not in options:
			continue
		var args := [action, id, kind] if action == "build" else [action, id]
		var project := _priced(city, "territoire", args, Territory.building_price(city, action, id, kind, data))
		if project["blocker"].is_empty():
			return project
	var goals := ["vivres", "pierre", "bois", "fer"]
	if city.building_level("academie") >= 2:
		goals.append_array(["givre_de_scories", "ambre_de_lisiere", "foudre_de_veine"])
	var signature := [data["tiles"].hash(), data["bot_tiles"].hash(), data["reserved_claims"].hash()]
	if signature != _claim_map_signature:
		_claim_map_signature = signature
		_claim_routes.clear()
	for owner: String in [capital] + bourgs:
		if data["claims"].has(owner):
			continue
		for good: String in goals:
			if owned_goods.has(good):
				continue
			var route := [owner, good]
			if not _claim_routes.has(route):
				_claim_routes[route] = Audit._claim_step(data, owner, good)
			var step: String = _claim_routes[route]
			if not step.is_empty() and owner in Territory.claim_sources_in(data, step):
				return _order("territoire", ["claim", step, owner])
		if owner == capital and not settlement_frontier.is_empty() and not data["work"].has(capital):
			return _order("territoire", ["claim", settlement_frontier, capital])
		if city.building_level("academie") >= 3 and int(plots_by_city.get(owner, 0)) < FRONTIER_PLOTS:
			var frontier := Audit._productive_frontier(data, owner)
			if not frontier.is_empty():
				return _order("territoire", ["claim", frontier, owner])
	if not data["surveyed"] and data["research"].is_empty():
		return _priced(city, "territoire", ["research"], Territory.RESEARCH_PRICE)
	for id: String in bourgs:
		if Territory.building_blocker(city, "upgrade", id, data).is_empty():
			return _priced(city, "territoire", ["upgrade", id], Territory.building_price(city, "upgrade", id, "", data))
	return {}


func _preparation(city: World, data: Dictionary) -> Dictionary:
	if city.building_level("academie") < 3 or city.now - _last_preparation < PREPARATION_INTERVAL:
		return {}
	# Protect developed land first, then improve existing production and watch posts.
	for id: String in data["tiles"]:
		var plot: Dictionary = data["tiles"][id]
		var owner: String = plot["city"]
		if id == owner or data["cities"][owner]["seat"] != seat or data["work"].has(owner):
			continue
		var action := "upgrade"
		var kind: String = plot["building"]
		if kind.is_empty() and "fortin" in Territory.build_options(city, id, data):
			action = "build"
			kind = "guet" if Territory.is_protected_in(data, id) else "fortin"
		elif plot.get("damaged", false):
			action = "repair"
		elif not Territory.BUILDINGS.has(kind) or (kind in ["fortin", "guet"] and plot["level"] >= 3):
			continue
		if not Territory.building_blocker(city, action, id, data).is_empty():
			continue
		var args := [action, id, kind] if action == "build" else [action, id]
		var order := _priced(city, "territoire", args, Territory.building_price(city, action, id, kind, data))
		if order["blocker"].is_empty():
			order["preparation"] = true
			return order
	for owner: String in data["cities"]:
		if data["cities"][owner]["seat"] != seat or data["claims"].has(owner):
			continue
		var frontier := Audit._productive_frontier(data, owner)
		if not frontier.is_empty():
			var order := _order("territoire", ["claim", frontier, owner])
			order["preparation"] = true
			return order
	return {}


func _army(city: World, atlas: Dictionary) -> Dictionary:
	var quest := Goals.quest(city)
	var needs_victory: bool = quest.get("id") == "familiar" and quest["unlocked"] and not quest["ready"]
	for row: Dictionary in Goals.daily_rows(city):
		needs_victory = needs_victory or (row["id"] == "victory" and row["progress"] < row["target"])
	if Strategy.battle(city).has("report"):
		return _order("end_battle", [])
	if profile != "guerrier" and not needs_victory:
		return {}
	var hero := Strategy.selected_hero(city)
	if hero.is_empty():
		return _order("train_hero", ["flamme"], Strategy.hero_status(city, "flamme")["message"])
	var troops := Strategy.garrison(city)
	var scouts := int(troops.get("eclaireur", 0))
	if profile == "guerrier" and not Strategy.battle_active(city):
		var target: int = WARRIOR_ARMY_BY_ACADEMY[city.building_level("academie") - 1]
		var status := Strategy.unit_status(city, "eclaireur")
		var quantity := mini(target - city.soldiers(), int(status["max_train"]))
		if quantity > 0:
			return _order("train_unit", ["eclaireur", quantity])
	if scouts >= SCOUT_PARTY and Strategy.battle_blocker(city, "foret").is_empty():
		if profile == "guerrier" and (not needs_victory or not _room_for_loot(city, "foret")) \
				and city.now - _last_campaign >= DAY and city.building_level("academie") >= 2:
			var target := _campaign_target(atlas)
			if not target.is_empty():
				# Guerre (diplomacy.gd) : déclarer d’abord, attendre le préavis de 12 h, puis attaquer.
				var owner := Diplomacy.owner_of(atlas, target)
				if Diplomacy.at_war(atlas, seat, owner, city.now) and not WarMap._busy_target(atlas, target):
					return _order("guerre", ["envoyer", target, troops])
				var last_peace := Diplomacy.last_peace(atlas, seat)
				if Diplomacy.wars_of(atlas, seat).is_empty() and city.now - int(last_peace.get("at", 0)) >= WAR_REST \
						and Diplomacy.declare_blocker(atlas, seat, owner).is_empty():
					return _order("guerre", ["declarer", owner])
		var enough_room := city.expedition_reward_wait() > 0 or _room_for_loot(city, "foret")
		if enough_room and (needs_victory or city.now - _last_expedition >= 3 * HOUR):
			var party := {"eclaireur": SCOUT_PARTY} if profile == "guerrier" else troops
			return _priced(city, "start_battle", ["foret", party], city.expedition_cost("foret"))
	if profile != "guerrier" and scouts < SCOUT_PARTY:
		return _order("train_unit", ["eclaireur"], Strategy.unit_status(city, "eclaireur")["message"])
	return {}


## Le Guerrier laisse courir le préavis puis une fenêtre de campagne avant de répondre à sa cible.
func _peace(city: World, atlas: Dictionary) -> Dictionary:
	var target := _campaign_target(atlas) if profile == "guerrier" else ""
	var aimed := Diplomacy.owner_of(atlas, target) if not target.is_empty() else ""
	for row: Dictionary in Diplomacy.wars_of(atlas, seat):
		for foe: String in Diplomacy.side_of(row["war"], Diplomacy.other_side(row["side"])):
			var deadline := Diplomacy.effective_at(atlas, seat, foe) + WAR_PEACE_AFTER
			if (foe != aimed or city.now >= deadline) and not Diplomacy.offer_from(atlas, seat, foe).is_empty():
				return _order("guerre", ["accepter", foe])
	return {}


func _blockade(city: World, atlas: Dictionary) -> Dictionary:
	var enemies := Diplomacy.enemies(atlas, seat, city.now)
	var own_post := false
	var own_detachment := false
	for cell: String in Blockades.rows(atlas):
		var row: Dictionary = Blockades.rows(atlas)[cell]
		if row["army"]["owner"] != seat:
			continue
		var post: bool = row["kind"] == "post"
		if not row.has("fight") and not row.has("stationing"):
			var age := city.now - int(row["built_at"])
			if enemies.is_empty() or age >= BLOCKADE_ROTATION:
				return _order("guerre", ["lever_blocus", cell])
			if not post and not row["enabled"]:
				return _order("guerre", ["bloquer", cell])
		own_post = own_post or post
		own_detachment = own_detachment or not post
	if enemies.is_empty() or Strategy.garrison(city).get("eclaireur", 0) < 2 * BLOCKADE_SCOUTS:
		return {}
	var capital: String = atlas["seats"][seat]["capital"]
	var troops := {"eclaireur": BLOCKADE_SCOUTS}
	var routes: Dictionary = atlas.get("commerce", {}).get("routes", {})
	var crossings := {}
	for route: Dictionary in routes.values():
		if enemies.has(route["owner"]) and not Commerce.war_cut(atlas, route["owner"], route["market"], city.now):
			for cell: String in route["path"]:
				crossings[cell] = int(crossings.get(cell, 0)) + 1
	if not own_post and city.now - _last_post >= WAR_REST and city.can_afford(Blockades.POST_PRICE) \
			and _influence_budget(city) >= int(Blockades.POST_PRICE["ecus"]) + Blockades.DAILY_ECUS:
		var best := ""
		var score := 0
		for cell: String in atlas["tiles"]:
			if not Blockades.post_blocker(atlas, seat, cell, city.now).is_empty():
				continue
			var value := 10 * int(crossings.get(cell, 0))
			for foe: String in enemies:
				var origin := Diplomacy.capital_of(atlas, foe)
				var distance := Map.distance(Map.coordinates(cell), Map.coordinates(origin))
				value += maxi(0, 12 - distance)
			if value > score:
				best = cell
				score = value
		if not best.is_empty():
			return _order("guerre", ["poste_blocus", best, troops])
	if own_detachment or city.now - _last_station < WAR_REST:
		return {}
	var tiles := WarMap._battlefield(atlas)
	var closest := ""
	var best_score := -INF
	for tile: String in atlas["tiles"]:
		if Diplomacy.owner_of(atlas, tile) != seat:
			continue
		for offset: Vector2i in Map.NEIGHBORS:
			var cell := Map.key(Map.coordinates(tile) + offset)
			if Blockades.rows(atlas).has(cell) or not Blockades.neutral(atlas, cell):
				continue
			var foe: String = enemies.keys().front()
			var origin := Diplomacy.capital_of(atlas, foe)
			var score := 10 * int(crossings.get(cell, 0)) - Map.distance(Map.coordinates(cell), Map.coordinates(origin))
			if score <= best_score:
				continue
			if not WarMap._trip(tiles, atlas, capital, cell, {"owner": seat, "units": troops}, city.now, false).is_empty():
				closest = cell
				best_score = score
	return {} if closest.is_empty() else _order("guerre", ["stationner", closest, troops])


func _campaign_target(atlas: Dictionary) -> String:
	var capital: String = atlas["seats"][seat]["capital"]
	var closest := ""
	var distance := 999
	for id: String in atlas["bot_tiles"]:
		var range_to := Map.distance(Map.coordinates(capital), Map.coordinates(id))
		if range_to < distance:
			closest = id
			distance = range_to
	return closest


func _room_for_loot(city: World, site: String) -> bool:
	var rate := city.production_rates(true)
	var loot := city.expedition_loot(site)
	for good: String in loot:
		if city.resources[good] + loot[good] - city.expedition_cost(site).get(good, 0) + rate[good] / 20.0 > city.storage_capacity(good):
			return false
	return true


## Routes commerciales (commerce.gd) : chaque place libre des marchés reçoit la route la plus rentable
## par heure, risque compris. Le commerçant escorte en plus ses routes exposées de quelques gardes.
## La recherche des routes possibles parcourt la carte : au plus une fois toutes les ROUTE_SEARCH.
func _trade(city: World, atlas: Dictionary) -> Dictionary:
	if city.now - _last_trade < TRADE_INTERVAL:
		return {}
	var held := Commerce.routes_of(atlas, seat)
	if held.size() < Commerce.capacity(atlas, seat, city):
		# Les sondes entre les visites lisent aussi ce choix : il reste en mémoire jusqu’à la prochaine recherche.
		var stale := city.now - _last_route_search >= ROUTE_SEARCH
		if stale or (not _route_choice.is_empty() and not Commerce.open_blocker(atlas, seat, _route_choice, city).is_empty()):
			_last_route_search = city.now
			_route_choice = ""
			var best := -1.0
			for row: Dictionary in Commerce.route_options(atlas, seat, city.now, city):
				if row["blocker"].is_empty() and float(row["expected_per_hour"]) > best:
					best = float(row["expected_per_hour"])
					_route_choice = row["market"]
		if not _route_choice.is_empty():
			return _order("commerce", ["ouvrir", _route_choice])
	if profile != "commercant":
		return {}
	var guards := int(Strategy.army(city).get("garde", 0))
	for id: String in held:
		var view := Commerce.route_view(atlas, id, city.now)
		var danger: float = view["estimate"].get("risk", {}).get("total", 0.0)
		var escort: Dictionary = view["escort"].duplicate()
		if guards > 0 and danger >= ESCORT_RISK and int(escort.get("garde", 0)) < ESCORT_GUARDS:
			escort["garde"] = mini(ESCORT_GUARDS, int(escort.get("garde", 0)) + guards)
			return _order("commerce", ["escorte", id, escort])
	return {}


func _aid(city: World, atlas: Dictionary, request: Dictionary) -> Dictionary:
	if city.now - int(request["at"]) > AID_REQUEST_LIFETIME:
		return {}
	var other := "2" if seat == "1" else "1"
	var target: String = atlas["seats"][other]["capital"]
	for good: String in request["goods"]:
		var kept := float(AID_RESERVES[good])
		if good == "vivres":
			kept += maxf(0.0, -city.food_balance_per_hour()) * 4.0
		var surplus := minf(city.available_stock(good), float(city.resources[good]) - kept)
		var scale := PopulationUnits.resource_scale(good)
		var quantity := mini(100 * scale, mini(request["goods"][good], floori(surplus / scale) * scale))
		if quantity >= 5 * scale:
			return _order("caravane", [target, {good: quantity}])
	var reserve := maxf(AID_ECUS_RESERVE, 2.0 * city.daily_pay())
	var amount := mini(AID_ECUS_LIMIT, mini(int(request.get("ecus", 0)), floori(city.available_stock("ecus") - reserve)))
	if amount > 0:
		return _order("subside", ["don", other, "", amount])
	return {}


static func _order(command: String, args: Array, blocker := "") -> Dictionary:
	return {"command": command, "args": args, "blocker": blocker, "missing": []}


static func _priced(city: World, command: String, args: Array, price: Dictionary) -> Dictionary:
	var order := _order(command, args)
	var deficits := {}
	var site: String = args[0] if command == "upgrade" else ""
	for good: String in price:
		if not city.can_afford({good: price[good]}, site):
			order["missing"].append(good)
			deficits[good] = ceili(price[good] - city.available_stock(good, site))
	if not order["missing"].is_empty():
		order["blocker"] = "Ressources insuffisantes"
		order["deficits"] = deficits
	return order
