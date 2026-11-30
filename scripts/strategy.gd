extends RefCounted

const HEROES := {
	"flamme": {"name": "Maëlys Braisevive", "role": "Assaut", "description": "Concentre ses flammes pour infliger des dégâts immédiats.",
		"level": 1, "seconds": 30, "cost": {"bois": 14, "herbes": 9}},
	"runes": {"name": "Orren Scriptorune", "role": "Barrière", "description": "Trace une barrière runique pour protéger sa troupe.",
		"level": 1, "seconds": 45, "cost": {"bois": 18, "cristaux": 2}},
	"vie": {"name": "Liora Sèveclaire", "role": "Soin", "description": "Restaure la vigueur de ses compagnons pendant le combat.",
		"level": 2, "seconds": 55, "cost": {"herbes": 20, "cristaux": 3}},
	"givre": {"name": "Nérée Gelargent", "role": "Contrôle", "description": "Gèle l’ennemi et interrompt sa riposte.",
		"level": 2, "seconds": 65, "cost": {"pierre": 10, "cristaux": 4}},
	"ombre": {"name": "Sélène Pasdombre", "role": "Précision", "description": "Exploite les brèches dans les défenses adverses.",
		"level": 3, "seconds": 80, "cost": {"bois": 24, "cristaux": 6}},
}

const UNITS := {
	"garde": {"name": "Garde", "role": "Défense", "description": "Réduit la riposte quand la troupe monte la garde.",
		"level": 1, "seconds": 16, "cost": {"bois": 8, "herbes": 4}},
	"arcaniste": {"name": "Arcaniste", "role": "Soutien magique", "description": "Renforce les assauts et les rituels.",
		"level": 2, "seconds": 24, "cost": {"herbes": 5, "cristaux": 2}},
	"eclaireur": {"name": "Éclaireur", "role": "Mobilité", "description": "Renforce les feintes et les assauts.",
		"level": 1, "seconds": 13, "cost": {"bois": 5, "herbes": 3}},
}

const TRADE_GOODS := ["bois", "herbes", "cristaux", "pierre"]
const CITIES := {
	"aube": {"name": "Clairval", "seconds": 28, "tax": 0.08, "storage": 36, "offset": 0,
		"supply": {"bois": 13, "herbes": 28, "cristaux": 9, "pierre": 16},
		"price": {"bois": 7, "herbes": 3, "cristaux": 10, "pierre": 5}},
	"cendres": {"name": "Cendrecime", "seconds": 42, "tax": 0.13, "storage": 42, "offset": 2,
		"supply": {"bois": 25, "herbes": 10, "cristaux": 18, "pierre": 29},
		"price": {"bois": 4, "herbes": 5, "cristaux": 6, "pierre": 3}},
}

const MARKET_PERIOD := 90
const SUPPLY_SWING := [0, 3, 6, 2, -4, -2]
const TRADE_SPREAD := 0.10


static func ensure(world) -> void:
	var data: Dictionary = world.strategy_data
	for key in ["heroes", "units", "markets"]:
		if not data.get(key) is Dictionary:
			data[key] = {}
	for key in ["training", "shipments"]:
		if not data.get(key) is Array:
			data[key] = []
	for id in UNITS:
		var count: Variant = data["units"].get(id, 0)
		data["units"][id] = maxi(int(count), 0) if _number(count) else 0
	var active: Variant = data.get("selected_hero", "")
	if not active is String or not HEROES.has(active) or data["heroes"].get(active) != true:
		data["selected_hero"] = ""
	data["training"] = data["training"].filter(_valid_training)
	data["shipments"] = data["shipments"].filter(_valid_shipment)
	for queue in ["training", "shipments"]:
		for job in data[queue]:
			var started: Variant = job.get("started_at")
			var finish := int(job["due_at"])
			if not _number(started) or int(started) <= 0 or int(started) >= finish:
				job["started_at"] = maxi(1, mini(world.now, finish - 1))
	for city in CITIES:
		_update_market(world, city)


static func selected_hero(world) -> String:
	return world.strategy_data["selected_hero"]


static func army(world) -> Dictionary:
	return world.strategy_data["units"].duplicate()


static func hero_status(world, id: String) -> Dictionary:
	var status := {"trained": false, "selected": false, "training": false, "due_at": 0, "can_train": false, "message": "Héros inconnu."}
	if not HEROES.has(id):
		return status
	var spec: Dictionary = HEROES[id]
	var job := _training_job(world, "hero")
	status["trained"] = world.strategy_data["heroes"].get(id) == true
	status["selected"] = selected_hero(world) == id
	status["training"] = job.get("id") == id
	status["due_at"] = int(job["due_at"]) if status["training"] else 0
	status["seconds"] = _faster(int(spec["seconds"]), world.building_level("bibliotheque"), 0.12)
	if status["selected"]:
		status["message"] = "Héros déployé."
	elif status["trained"]:
		status["message"] = "Prêt à partir."
	elif status["training"]:
		status["message"] = "Formation en cours."
	else:
		status["message"] = _training_requirement(world, "hero", spec, job)
		if status["message"].is_empty() and not _can_afford(world, spec["cost"]):
			status["message"] = "Ressources insuffisantes."
		status["can_train"] = status["message"].is_empty()
	return status


static func unit_status(world, id: String) -> Dictionary:
	var status := {"count": 0, "training": false, "quantity": 0, "due_at": 0, "can_train": false, "max_train": 0, "message": "Troupe inconnue."}
	if not UNITS.has(id):
		return status
	var spec: Dictionary = UNITS[id]
	var job := _training_job(world, "unit")
	status["count"] = int(world.strategy_data["units"][id])
	status["training"] = job.get("id") == id
	status["due_at"] = int(job["due_at"]) if status["training"] else 0
	status["quantity"] = int(job["quantity"]) if status["training"] else 0
	status["seconds"] = _faster(int(spec["seconds"]), world.building_level("caserne"), 0.12)
	status["message"] = _training_requirement(world, "unit", spec, job)
	if status["message"].is_empty():
		var limit := 2 + 2 * clampi(world.building_level("academie"), 1, 24)
		for resource in spec["cost"]:
			limit = _affordable_quantity(world, resource, int(spec["cost"][resource]), limit)
		status["max_train"] = limit
		status["can_train"] = limit > 0
		if limit == 0:
			status["message"] = "Ressources insuffisantes."
	return status


static func train_hero(world, id: String) -> Dictionary:
	var status := hero_status(world, id)
	if not status["can_train"]:
		return _failure(status["message"])
	var spec: Dictionary = HEROES[id]
	if not world.spend(spec["cost"]):
		return _failure("Ressources insuffisantes.")
	var due_at: int = world.now + int(status["seconds"])
	world.strategy_data["training"].append({"kind": "hero", "id": id, "quantity": 1, "started_at": world.now, "due_at": due_at})
	return {"ok": true, "message": "Formation de %s lancée." % spec["name"], "due_at": due_at}


static func select_hero(world, id: String) -> Dictionary:
	if not HEROES.has(id) or world.strategy_data["heroes"].get(id) != true:
		return _failure("Ce héros doit terminer sa formation.")
	world.strategy_data["selected_hero"] = id
	return {"ok": true, "message": "%s dirige votre troupe." % HEROES[id]["name"]}


static func train_units(world, id: String, quantity: int = 1) -> Dictionary:
	var status := unit_status(world, id)
	if not status["can_train"]:
		return _failure(status["message"])
	if quantity < 1 or quantity > int(status["max_train"]):
		return _failure("Vous pouvez former de 1 à %s unités." % status["max_train"])
	var spec: Dictionary = UNITS[id]
	var price := {}
	for resource in spec["cost"]:
		price[resource] = int(spec["cost"][resource]) * quantity
	if not world.spend(price):
		return _failure("Ressources insuffisantes.")
	var duration := int(status["seconds"]) * quantity
	var due_at: int = world.now + duration
	world.strategy_data["training"].append({"kind": "unit", "id": id, "quantity": quantity, "started_at": world.now, "due_at": due_at})
	return {"ok": true, "message": "Formation lancée pour %s × %s." % [quantity, spec["name"]], "due_at": due_at}


static func trade_quote(world, city: String, good: String, quantity: int = 1) -> Dictionary:
	if not CITIES.has(city) or not TRADE_GOODS.has(good):
		return _failure("Destination ou marchandise inconnue.")
	var spec: Dictionary = CITIES[city]
	var market := _update_market(world, city)
	var stock := int(market["stock"][good])
	var market_level := clampi(world.building_level("marche"), 0, 10)
	var storage := _market_storage(world, city)
	var demand := storage - stock
	var cycle := int(market["cycle"])
	var season := float(SUPPLY_SWING[posmod(cycle + int(spec["offset"]) + TRADE_GOODS.find(good), SUPPLY_SWING.size())])
	var reference := float(spec["price"][good]) * (1.0 + 0.6 * (0.5 - float(stock) / float(storage)) - season * 0.025)
	var tax := maxf(0.03, float(spec["tax"]) - 0.01 * market_level)
	var buy := ceili(reference * (1.0 + TRADE_SPREAD + tax))
	var sell := maxi(1, floori(reference * (1.0 - TRADE_SPREAD - tax)))
	var capacity := 6 + 4 * market_level
	var route_limit := 1 + mini(market_level, 3)
	var open_routes: int = world.strategy_data["shipments"].size()
	var available_capacity := capacity if open_routes < route_limit else 0
	var max_buy := _affordable_quantity(world, "ecus", buy, mini(available_capacity, stock))
	var max_sell := _affordable_quantity(world, good, 1, mini(available_capacity, demand))
	var seconds := _faster(int(spec["seconds"]), world.building_level("ecurie"), 0.10)
	var valid_quantity := quantity >= 1 and quantity <= capacity
	var priced_quantity := quantity if valid_quantity else 0
	var message := ""
	if not valid_quantity:
		message = "Une caravane peut transporter de 1 à %s unités." % capacity
	elif available_capacity == 0:
		message = "Toutes les caravanes sont en route."
	return {"ok": valid_quantity, "message": message, "city": city, "good": good, "quantity": quantity,
		"buy": buy, "sell": sell, "buy_total": buy * priced_quantity, "sell_total": sell * priced_quantity,
		"stock": stock, "demand": demand, "capacity": capacity, "seconds": seconds, "tax": tax,
		"max_buy": max_buy, "max_sell": max_sell, "open_routes": open_routes, "route_limit": route_limit}


static func dispatch_trade(world, city: String, good: String, side: String, quantity: int = 1) -> Dictionary:
	if side != "buy" and side != "sell":
		return _failure("Choisissez un achat ou une vente.")
	var quote := trade_quote(world, city, good, quantity)
	if not quote["ok"] or quote["open_routes"] >= quote["route_limit"]:
		return _failure(quote["message"])
	var is_buy := side == "buy"
	var total := int(quote[side + "_total"])
	var stock_limit := int(quote["stock"] if is_buy else quote["demand"])
	if quantity > stock_limit:
		return _failure("Le partenaire n’a que %s unités en stock." % stock_limit if is_buy else "Le partenaire n’accepte que %s unités." % stock_limit)
	var payment := {"ecus": total} if is_buy else {good: quantity}
	if not world.spend(payment):
		return _failure("Écus insuffisants." if is_buy else "Marchandises insuffisantes.")
	var market: Dictionary = world.strategy_data["markets"][city]
	market["stock"][good] = int(quote["stock"]) + (-quantity if is_buy else quantity)
	var due_at: int = world.now + int(quote["seconds"])
	var shipment := {"city": city, "good": good, "side": side, "quantity": quantity,
		"total": total, "unit_price": int(quote[side]), "started_at": world.now, "due_at": due_at}
	world.strategy_data["shipments"].append(shipment)
	return {"ok": true, "message": "Caravane en route vers %s." % CITIES[city]["name"], "due_at": due_at, "total": total}


static func advance(world, _since: int) -> Array:
	var data: Dictionary = world.strategy_data
	var ready: Array = []
	for queue in ["training", "shipments"]:
		var pending: Array = []
		for job in data[queue]:
			if int(job["due_at"]) <= world.now:
				ready.append(job.merged({"kind": "shipment"}, true) if queue == "shipments" else job)
			else:
				pending.append(job)
		data[queue] = pending
	ready.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["due_at"]) < int(b["due_at"]))
	var events: Array = []
	for job in ready:
		var due_at := int(job["due_at"])
		var quantity := int(job["quantity"])
		match job.get("kind", "shipment"):
			"hero":
				var id: String = job["id"]
				data["heroes"][id] = true
				if selected_hero(world).is_empty():
					data["selected_hero"] = id
				events.append(world.record("académie", "%s termine sa formation" % HEROES[id]["name"], "Le héros est prêt pour les expéditions.", due_at))
			"unit":
				var id: String = job["id"]
				data["units"][id] = int(data["units"][id]) + quantity
				events.append(world.record("académie", "Une troupe rejoint l’armée", "%s × %s disponibles pour les expéditions." % [quantity, UNITS[id]["name"]], due_at))
			"shipment":
				var good: String = job["good"]
				var total := int(job["total"])
				var detail: String
				if job["side"] == "buy":
					world.resources[good] = float(world.resources[good]) + quantity
					detail = "Livraison de %s × %s pour %s écus réglés au départ." % [quantity, good, total]
				else:
					world.resources["ecus"] = float(world.resources["ecus"]) + total
					detail = "Vente de %s × %s pour %s écus." % [quantity, good, total]
				events.append(world.record("commerce", "Retour de %s" % CITIES[job["city"]]["name"], detail, due_at))
	for city in CITIES:
		_update_market(world, city)
	return events


static func _training_job(world, kind: String) -> Dictionary:
	for job in world.strategy_data["training"]:
		if job["kind"] == kind:
			return job
	return {}


static func _training_requirement(world, kind: String, spec: Dictionary, job: Dictionary) -> String:
	if int(world.building_level("academie")) < int(spec["level"]):
		return "Académie de niveau %s requise." % spec["level"]
	if not job.is_empty():
		return "Une formation de héros est en cours." if kind == "hero" else "Une formation de troupes est en cours."
	return ""


static func _can_afford(world, price: Dictionary) -> bool:
	for resource in price:
		if _affordable_quantity(world, resource, int(price[resource]), 1) == 0:
			return false
	return true


static func _affordable_quantity(world, resource: String, unit_cost: int, limit: int) -> int:
	var owned := float(world.resources.get(resource, 0.0))
	return floori(clampf((owned + 0.000001) / float(unit_cost), 0.0, float(limit)))


static func _faster(seconds: int, level: int, benefit: float) -> int:
	return ceili(seconds * maxf(0.4, 1.0 - maxi(0, level) * benefit))


static func _market_storage(world, city: String) -> int:
	var rank := clampi(int(world.rivals.get(city, {}).get("level", 1)), 1, 30)
	return int(CITIES[city]["storage"]) + rank - 1


static func _update_market(world, city: String) -> Dictionary:
	var markets: Dictionary = world.strategy_data["markets"]
	var spec: Dictionary = CITIES[city]
	var cycle := floori(float(world.now) / MARKET_PERIOD)
	var market: Variant = markets.get(city)
	if not market is Dictionary or not market.get("stock") is Dictionary or not _number(market.get("cycle")):
		market = {"cycle": cycle, "stock": {}}
		markets[city] = market
	var changes := mini(maxi(0, cycle - int(market["cycle"])), 30)
	var storage := _market_storage(world, city)
	for index in TRADE_GOODS.size():
		var good: String = TRADE_GOODS[index]
		var phase := posmod(cycle + int(spec["offset"]) + index, SUPPLY_SWING.size())
		@warning_ignore("integer_division")
		var rank_supply := (storage - int(spec["storage"])) / 2
		var target := clampi(int(spec["supply"][good]) + int(SUPPLY_SWING[phase]) + rank_supply, 0, storage)
		var old: Variant = market["stock"].get(good)
		var result := target
		if _number(old):
			result = clampi(int(old), 0, storage)
			var adjustment := clampi(target - result, -changes * 3, changes * 3)
			result += adjustment
		market["stock"][good] = result
	market["cycle"] = cycle
	return market


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "message": message}


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _valid_training(job: Variant) -> bool:
	if not job is Dictionary or not _number(job.get("due_at")) or not _number(job.get("quantity")):
		return false
	if int(job["due_at"]) <= 1:
		return false
	var quantity := int(job["quantity"])
	return (job.get("kind") == "hero" and HEROES.has(job.get("id")) and quantity == 1) or (
		job.get("kind") == "unit" and UNITS.has(job.get("id")) and quantity >= 1 and quantity <= 50)


static func _valid_shipment(job: Variant) -> bool:
	if not job is Dictionary or not CITIES.has(job.get("city")) or not TRADE_GOODS.has(job.get("good")):
		return false
	if not _number(job.get("due_at")) or not _number(job.get("quantity")) or not _number(job.get("unit_price")) or not _number(job.get("total")):
		return false
	if int(job["due_at"]) <= 1:
		return false
	var quantity := int(job["quantity"])
	var price := int(job["unit_price"])
	return job.get("side") in ["buy", "sell"] and quantity >= 1 and quantity <= 46 and price >= 1 and price <= 100 and int(job["total"]) == price * quantity
