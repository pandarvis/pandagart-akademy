extends RefCounted
## Armées de masse (P2) : conversion des structures persistées en soldats.
##
## Chaque ancien effectif d’unité devient une compagnie de ArmyUnits.COMPANY soldats : réserve,
## formations en cours, batailles (en cours et bilans), campagnes de la carte, escortes des routes et
## blessés en convalescence. Une bataille en cours reçoit la compagnie de COMPANY soldats et ses reliquats
## de dégâts, de barrière et de dégâts bonus sont multipliés d’autant : elle se poursuit exactement comme
## avant, à la nouvelle échelle. Le rythme d’une bataille déjà commencée ne change pas.

const ArmyUnits = preload("res://scripts/army_units.gd")
const Map = preload("res://scripts/territory_map.gd")

const COUNTS := ["initial", "reinforcements", "survivors", "dead", "wounded"]


## Sauvegarde d’une cité (World.snapshot) : réserve, formations, expédition, bilans, convalescence et,
## en solo, la carte (strategy[SOLO_KEY]).
static func world(data: Dictionary) -> void:
	var strategy: Variant = data.get("strategy")
	if not strategy is Dictionary:
		return
	_scale_units(strategy.get("units"))
	var training: Variant = strategy.get("training")
	if training is Array:
		for job: Variant in training:
			if job is Dictionary and job.get("kind") == "unit":
				_scale(job, "quantity")
	var battle: Variant = strategy.get("battle")
	if battle is Dictionary:
		_expedition(battle)
	var last: Variant = strategy.get("last_battle_result")
	if last is Dictionary:
		_expedition(last)
	var legacy: Variant = strategy.get("combat")
	if legacy is Dictionary:
		_scale_units(legacy.get("army"))
	_scale(strategy.get("convalescence"), "count")
	atlas(strategy.get(Map.SOLO_KEY))


## Carte de la vallée ou carte solo : campagnes, escortes des routes, convalescence des bourgs.
static func atlas(data: Variant) -> void:
	if not data is Dictionary:
		return
	var cities: Variant = data.get("cities")
	if cities is Dictionary:
		for city: Variant in cities.values():
			if city is Dictionary:
				_scale(city.get("convalescence"), "count")
	var wars: Variant = data.get("wars")
	if wars is Dictionary:
		for campaign: Variant in wars.values():
			if campaign is Dictionary:
				_campaign(campaign)
	var commerce: Variant = data.get("commerce")
	if commerce is Dictionary and commerce.get("routes") is Dictionary:
		for route: Variant in commerce["routes"].values():
			if route is Dictionary:
				_scale_units(route.get("escort"))


static func _expedition(encounter: Dictionary) -> void:
	if encounter.get("state") is Dictionary:
		battle_state(encounter["state"])
	if encounter.get("report") is Dictionary:
		report(encounter["report"])
	var log_entries: Variant = encounter.get("log")
	if log_entries is Array:
		for entry: Variant in log_entries:
			if entry is Dictionary:
				_scale(entry, "losses")
	var returned: Variant = encounter.get("wounded_return")
	if returned is Dictionary:
		_scale(returned, "admitted")
		_scale(returned, "waiting")


## État du moteur de bataille : effectifs, reliquats de dégâts et compagnie.
static func battle_state(state: Dictionary) -> void:
	var forces: Variant = state.get("forces")
	if not forces is Dictionary:
		return
	for force: Variant in forces.values():
		if not force is Dictionary:
			continue
		_sources(force.get("sources"))
		for key in ["damage_carry", "barrier", "pending_damage"]:
			_scale(force, key)
	state["company"] = ArmyUnits.COMPANY


## Bilan du moteur de bataille : totaux et détail par source.
static func report(data: Dictionary) -> void:
	var forces: Variant = data.get("forces")
	if not forces is Dictionary:
		return
	for force: Variant in forces.values():
		if force is Dictionary:
			_sources(force.get("sources"))
			for key: String in COUNTS:
				_scale(force, key)


static func _campaign(campaign: Dictionary) -> void:
	_army(campaign.get("army"))
	var state: Variant = campaign.get("state")
	if not state is Dictionary:
		return
	for army: Variant in state.get("contingents", []):
		_army(army)
	if state.get("march") is Dictionary:
		_army(state["march"].get("army"))
	for trip: Variant in state.get("marches", []):
		if trip is Dictionary:
			_army(trip.get("army"))
	_army(state.get("defender"))
	if state.get("tile") is Dictionary:
		_army(state["tile"].get("defender"))
	for order: Variant in state.get("reinforcements", []):
		if order is Dictionary and order.get("march") is Dictionary:
			_army(order["march"].get("army"))
	for trip: Variant in state.get("retreats", []):
		if trip is Dictionary:
			_army(trip.get("army"))
	if state.get("battle") is Dictionary and not state["battle"].is_empty():
		battle_state(state["battle"])
	_sources(state.get("unopposed_partner"))
	if state.has("status"):
		state["company"] = ArmyUnits.COMPANY


static func _army(army: Variant) -> void:
	if army is Dictionary:
		_scale_units(army.get("units"))
		_scale_units(army.get("wounded"))


static func _sources(sources: Variant) -> void:
	if not sources is Dictionary:
		return
	for source: Variant in sources.values():
		if source is Dictionary:
			for key: String in COUNTS:
				_scale_units(source.get(key))


static func _scale_units(units: Variant) -> void:
	if units is Dictionary:
		for unit: Variant in units.keys():
			_scale(units, unit)


static func _scale(values: Variant, key: Variant) -> void:
	if values is Dictionary:
		var amount: Variant = values.get(key)
		if amount is int:
			values[key] = amount * ArmyUnits.COMPANY
		elif amount is float and is_finite(amount):
			values[key] = amount * ArmyUnits.COMPANY
