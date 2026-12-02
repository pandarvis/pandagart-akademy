extends RefCounted
## A policy reads the visible city and map. Only the simulator can submit its orders.

const Audit = preload("res://tools/economy_audit.gd")
const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const Map = preload("res://scripts/territory_map.gd")
const Tech = preload("res://scripts/tech_catalog.gd")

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
const RESEARCH_ORDER := ["economie", "militaire"]
const AID_GOALS := {"1": {"bois": 150, "herbes": 95}, "2": {"vivres": 95, "pierre": 75}}
const AID_RESERVES := {"bois": 55, "herbes": 40, "vivres": 35, "pierre": 30}
const AID_REQUEST_LIFETIME := 6 * HOUR
const CONTINUOUS_FRONTIER_PLOTS := 8

var profile: String
var seat: String
var next_visit := 0
var aid_request := {"at": 0, "goods": {}}
var _visit_index := 0
var _hours: Array
var _last_campaign := -DAY
var _last_expedition := -DAY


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
		"guerrier": return ["army", "construction", "territory", "research", "trade"]
		"commercant": return ["trade", "construction", "territory", "research"]
		"couple": return ["aid", "construction", "territory", "research", "trade"]
		"prudent": return ["territory", "construction", "research", "trade"]
	return ["construction", "territory", "research", "trade"]


func candidate(channel: String, city: World, atlas: Dictionary, ally_request: Dictionary) -> Dictionary:
	match channel:
		"construction": return _construction(city)
		"territory": return _territory(city, Territory.seat_view(atlas, seat, false))
		"research": return _research(city)
		"army": return _army(city, atlas)
		"trade": return _trade(city)
		"aid": return _aid(city, atlas, ally_request)
	return {}


func note_success(order: Dictionary, now: int) -> void:
	match order["command"]:
		"guerre": _last_campaign = now
		"start_battle": _last_expedition = now


func share_needs(city: World) -> void:
	# Each player volunteers only what they need, during a scheduled visit.
	aid_request = {"at": city.now, "goods": {}}
	var rate := city.production_rates(true)
	var goals: Dictionary = AID_GOALS[seat]
	for good: String in goals:
		var stock := float(city.resources[good])
		var room := city.storage_capacity(good) - stock - float(rate[good]) * 6.0
		var quantity := floori(minf(room, goals[good] - stock))
		if quantity >= 5:
			aid_request["goods"][good] = quantity


func staffing_orders(city: World, atlas: Dictionary) -> Array[Dictionary]:
	var assignments := city.worker_assignments()
	var free := city.free_workers()
	var orders: Array[Dictionary] = []
	for site: String in ECONOMY:
		var count := mini(free, city.worker_slots(site) - int(assignments.get(site, 0)))
		for index in count:
			orders.append(_order("assign_worker", [site]))
		free -= count
	if free <= 0:
		return orders
	var data := Territory.seat_view(atlas, seat, false)
	for id: String in data["tiles"]:
		var plot: Dictionary = data["tiles"][id]
		if data["cities"][plot["city"]]["seat"] != seat:
			continue
		var deposit := Map.deposit(id)
		var good: String = deposit.get("resource", "")
		if good.is_empty() or not Map.deposit_assignment_blocker(plot).is_empty():
			continue
		var count := mini(free, city.worker_slots(id) - int(assignments.get(id, 0)))
		if count > 0 and city.resources[good] < 0.9 * city.storage_capacity(good):
			orders.append(_order("territoire", ["workers", id, str(count)]))
			free -= count
	return orders


func _construction(city: World) -> Dictionary:
	var choices := Audit._construction_choices(city)
	if choices.is_empty():
		return {}
	var academy := city.building_level("academie")
	choices.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _build_rank(city, a, academy) < _build_rank(city, b, academy))
	var preferred := {}
	for choice: Dictionary in choices:
		var site: String = choice["site"]
		var command := "build" if choice.has("build") else "upgrade"
		var args := [site, choice["build"]] if command == "build" else [site]
		var order := _priced(city, command, args, choice["price"])
		if city.jobs.has("construction"):
			order["blocker"] = "Un chantier est déjà en cours."
			order["missing"] = []
			return order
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


func _territory(city: World, data: Dictionary) -> Dictionary:
	var capital: String = data["capital"]
	var bourgs: Array[String] = []
	var owned_goods := {}
	var plots_by_city := {}
	var founding_site := ""
	for id: String in data["cities"]:
		if id == capital or data["cities"][id]["seat"] != seat:
			continue
		bourgs.append(id)
		if data["cities"][id]["specialty"] == "equilibre":
			return _order("territoire", ["specialty", id, "vivres"])
		if (not data["supplies"].has(id) and data["cities"][id]["food"] < 35
				and city.resources["vivres"] >= Territory.SUPPLY_AMOUNT + World.GROWTH_FOOD_RESERVE):
			return _order("territoire", ["supply", id])
	for id: String in data["tiles"]:
		var plot: Dictionary = data["tiles"][id]
		var owner: String = plot["city"]
		if data["cities"][owner]["seat"] != seat or id == owner:
			continue
		plots_by_city[owner] = int(plots_by_city.get(owner, 0)) + 1
		var good: String = Audit._deposit(id).get("resource", "")
		owned_goods[good] = true
		var options := Territory.build_options(city, id, data)
		if bourgs.is_empty() and "prevot" in options and owner == capital:
			founding_site = id
		if data["work"].has(owner) or not RESOURCES.has(good):
			continue
		var kind: String = RESOURCES[good]
		var action := "repair" if plot.get("damaged", false) else "build"
		if action == "build" and kind not in options:
			continue
		if id == founding_site and action == "build":
			continue
		var args := [action, id, kind] if action == "build" else [action, id]
		var project := _priced(city, "territoire", args, Territory.building_price(city, action, id, kind, data))
		if project["blocker"].is_empty():
			return project
	if not founding_site.is_empty() and not data["work"].has(capital):
		return _priced(city, "territoire", ["build", founding_site, "prevot"], Territory.BUILDINGS["prevot"]["price"])
	var goals := ["vivres", "pierre", "bois", "fer"] + Audit.DEPOSIT_GOALS.slice(1)
	for owner: String in [capital] + bourgs:
		if data["claims"].has(owner):
			continue
		for good: String in goals:
			if owned_goods.has(good):
				continue
			var step := Audit._claim_step(data, owner, good)
			if not step.is_empty() and owner in Territory.claim_sources_in(data, step):
				return _order("territoire", ["claim", step, owner])
		# The continuous player keeps enough ordinary plots to staff and develop.
		# A missing deposit remains a goal beyond this footprint.
		var needs_frontier := profile != "24h" or int(plots_by_city.get(owner, 0)) < CONTINUOUS_FRONTIER_PLOTS
		if city.building_level("academie") >= 3 and needs_frontier:
			var frontier := Audit._productive_frontier(data, owner)
			if not frontier.is_empty():
				return _order("territoire", ["claim", frontier, owner])
	if not data["surveyed"] and data["research"].is_empty():
		return _priced(city, "territoire", ["research"], Territory.RESEARCH_PRICE)
	for id: String in bourgs:
		if Territory.building_blocker(city, "upgrade", id, data).is_empty():
			return _priced(city, "territoire", ["upgrade", id], Territory.building_price(city, "upgrade", id, "", data))
	return {}


func _army(city: World, atlas: Dictionary) -> Dictionary:
	var hero := Strategy.selected_hero(city)
	if hero.is_empty():
		return _order("train_hero", ["flamme"], Strategy.hero_status(city, "flamme")["message"])
	if Strategy.battle(city).has("report"):
		return _order("end_battle", [])
	var troops := Strategy.garrison(city)
	var scouts := int(troops.get("eclaireur", 0))
	if scouts >= 6 and not Strategy.battle_active(city) and not Strategy.hero_in_war(city, hero):
		if city.now - _last_campaign >= DAY and city.building_level("academie") >= 2:
			var target := _campaign_target(atlas)
			if not target.is_empty():
				return _order("guerre", ["envoyer", target, troops])
		if city.now - _last_expedition >= 3 * HOUR and _room_for_loot(city, "foret"):
			return _priced(city, "start_battle", ["foret", troops], city.expedition_cost("foret"))
	if scouts < 10:
		return _order("train_unit", ["eclaireur"], Strategy.unit_status(city, "eclaireur")["message"])
	return {}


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
		if city.resources[good] + loot[good] + rate[good] > city.storage_capacity(good):
			return false
	return true


func _trade(city: World) -> Dictionary:
	# Entre deux visites, conserver de la place pour la cargaison et la production.
	if not city.strategy_data["shipments"].is_empty():
		return {}
	var rate := city.production_rates(true)
	var construction := _construction(city)
	var wanted: Array = construction.get("missing", []).duplicate()
	if profile == "commercant":
		wanted.append_array(["fer", "pierre"])
	for good: String in wanted:
		if good not in Strategy.MARKET_GOODS:
			continue
		var quote := Strategy.trade_quote(city, "aube", good)
		var room := floori(city.storage_capacity(good) - city.resources[good] - rate[good])
		var quantity := mini(room, int(quote.get("max_buy", 0)))
		if quantity > 0:
			return _order("trade", ["aube", good, "buy", quantity])
	if city.resources["ecus"] >= city.storage_capacity("ecus") * (0.85 if profile == "commercant" else 0.40):
		return {}
	for good: String in ["bois", "herbes", "pierre"]:
		var surplus := floori(city.resources[good] - city.storage_capacity(good) * 0.35)
		if surplus <= 0:
			continue
		var quote := Strategy.trade_quote(city, "cendres", good)
		var room := city.storage_capacity("ecus") - float(city.resources["ecus"]) - float(rate["ecus"])
		var quantity := mini(surplus, mini(int(quote.get("max_sell", 0)),
			floori(room / maxi(1, int(quote.get("sell", 0))))))
		if quantity > 0:
			return _order("trade", ["cendres", good, "sell", quantity])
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
		var quantity := mini(100, mini(request["goods"][good], floori(float(city.resources[good]) - kept)))
		if quantity >= 5:
			return _order("caravane", [target, {good: quantity}])
	return {}


static func _order(command: String, args: Array, blocker := "") -> Dictionary:
	return {"command": command, "args": args, "blocker": blocker, "missing": []}


static func _priced(city: World, command: String, args: Array, price: Dictionary) -> Dictionary:
	var order := _order(command, args)
	for good: String in price:
		if not city.can_afford({good: price[good]}):
			order["missing"].append(good)
	if not order["missing"].is_empty():
		order["blocker"] = "Ressources insuffisantes"
	return order
