extends RefCounted
## Conversion des structures persistées aux personnes et aux repas.

const Units = preload("res://scripts/population_units.gd")
const Map = preload("res://scripts/territory_map.gd")


static func world(data: Dictionary) -> void:
	_scale_people(data, "population")
	_scale_people(data, "unhoused_wounded")
	_scale_food(data.get("resources"))
	var assignments: Variant = data.get("worker_assignments")
	if assignments is Dictionary:
		for site in assignments:
			_scale_people(assignments, site)
	var strategy: Variant = data.get("strategy")
	if strategy is Dictionary:
		atlas(strategy.get(Map.SOLO_KEY))
		absence_report(strategy.get("last_absence_report"))
		var shipments: Variant = strategy.get("shipments")
		if shipments is Array:
			for shipment in shipments:
				if shipment is Dictionary and shipment.get("good") == "vivres":
					_scale(shipment, "quantity")
	_history(data.get("chronicle"))


static func atlas(data: Variant) -> void:
	if not data is Dictionary:
		return
	for section in ["cities", "tiles", "kingdoms"]:
		var entries: Variant = data.get(section)
		if not entries is Dictionary:
			continue
		for entry in entries.values():
			if entry is Dictionary:
				_scale_people(entry, "population")
				_scale(entry, "food")
				if section == "kingdoms":
					_scale_food(entry.get("production"))
					_scale_food(entry.get("balance"))
	var wars: Variant = data.get("wars")
	if wars is Dictionary:
		for war in wars.values():
			if war is Dictionary:
				var state: Variant = war.get("state")
				if state is Dictionary:
					_scale_people(state.get("tile"), "population")
					_evacuation(state)


static func exchange(data: Variant, requests: Variant) -> void:
	if data is Array:
		for caravan in data:
			if caravan is Dictionary:
				_scale_food(caravan.get("cargo"))
	if requests is Dictionary:
		for seat in requests.values():
			if seat is Dictionary:
				for receipt in seat.values():
					if receipt is Dictionary:
						_evacuation(receipt)


static func absence_state(data: Dictionary) -> void:
	_scale_people(data, "population")
	_scale_food(data.get("resources"))
	_scale(data, "food_balance")
	exchange(data.get("caravans"), null)
	_history(data.get("chronicle"))


static func absence_report(data: Variant) -> void:
	if data is Dictionary:
		_scale_food(data.get("gains"))
		_scale_food(data.get("losses"))


static func _history(events: Variant) -> void:
	if events is Array:
		for event in events:
			if event is Dictionary and event.get("delivery") is Dictionary:
				var delivery: Dictionary = event["delivery"]
				_scale_food(delivery.get("delivered"))
				_scale_food(delivery.get("returned"))


static func _evacuation(record: Dictionary) -> void:
	var evacuation: Variant = record.get("evacuation")
	if evacuation is Dictionary and evacuation.get("residents_saved") is Dictionary:
		var residents: Dictionary = evacuation["residents_saved"]
		for city in residents:
			_scale_people(residents, city)


static func _scale_food(goods: Variant) -> void:
	_scale(goods, "vivres")


static func _scale_people(values: Variant, key: Variant) -> void:
	if values is Dictionary:
		var amount: Variant = values.get(key)
		if amount is int or (amount is float and floorf(amount) == amount):
			values[key] = float(amount) * Units.COHORT


static func _scale(values: Variant, key: Variant) -> void:
	if values is Dictionary:
		var amount: Variant = values.get(key)
		if amount is int or amount is float:
			values[key] = amount * Units.COHORT
