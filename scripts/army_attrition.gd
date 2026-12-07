extends RefCounted
## Horloge commune des armées hors territoire ami. Les restes sont en dix-millièmes de soldat.

const Map = preload("res://scripts/territory_map.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const ArmyUnits = preload("res://scripts/army_units.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const Format = preload("res://scripts/ui_format.gd")
const World = preload("res://scripts/world.gd")
const Bots = preload("res://scripts/bot_cities.gd")

const KEY := "attrition"
const MIGRATION_KEY := "attrition_from"
const NOTIFIED_KEY := "attrition_notified"
const HOUR := 3600
const GRACE := 6 * HOUR
const RATE_SCALE := 10_000
const FIRST_RING_RATE := 30
const SECOND_RING_RATE := 45
const EXTRA_RING_RATE := 35
const MAX_RATE := 300
const NOTICE := "Votre armée commence à s’user"


static func migrate(atlas: Dictionary, at: int) -> void:
	if not atlas.has(MIGRATION_KEY):
		atlas[MIGRATION_KEY] = at


static func _count(entry: Dictionary) -> int:
	return ArmyUnits.count(entry["units"]) + ArmyUnits.count(entry.get("wounded", {}))


static func _outside(atlas: Dictionary, entry: Dictionary, at: int) -> bool:
	return _count(entry) > 0 and not Diplomacy.friendly_territory(atlas, entry["owner"], entry["cell"], at)


static func next_boundary(atlas: Dictionary, worlds: Dictionary, armies: Array, from: int, limit: int,
		events: Dictionary) -> int:
	var migration := int(atlas.get(MIGRATION_KEY, from))
	if from < migration:
		return mini(limit, migration)
	var next := limit
	for entry: Dictionary in armies:
		var army: Dictionary = entry["clock"]
		if not _outside(atlas, entry, from):
			army.erase(KEY)
			continue
		if not army.has(KEY):
			army[KEY] = {"start": from + GRACE, "due": from + GRACE + HOUR, "rest": 0}
		var start := int(army[KEY]["start"])
		if from < start:
			next = mini(next, start)
		elif not army.get(NOTIFIED_KEY, false):
			_announce(atlas, worlds, entry, start, events)
		var due := int(army[KEY]["due"])
		# Toute bataille a déjà avancé jusqu'à la seconde qui précède un prélèvement.
		var boundary := due - 1 if entry.has("battle") and due > from + 1 else due
		if boundary == due and due <= next:
			var position: Callable = entry.get("position_before", Callable())
			var cell: String = position.call(due - 1) if position.is_valid() else entry["cell"]
			entry["rate"] = rate(atlas, entry["owner"], cell, from)
		next = mini(next, maxi(from + 1, boundary))
	return next


static func _announce(atlas: Dictionary, worlds: Dictionary, entry: Dictionary, at: int, events: Dictionary) -> void:
	entry["clock"][NOTIFIED_KEY] = true
	var owner: String = entry["owner"]
	if worlds.has(owner):
		var notice: Dictionary = worlds[owner].record("guerre", NOTICE,
			Map.title(entry["cell"], Map.profile_of(atlas)), at)
		if events.has(owner):
			events[owner].append(notice)


static func apply(atlas: Dictionary, worlds: Dictionary, armies: Array, from: int, at: int) -> void:
	if from < int(atlas.get(MIGRATION_KEY, from)):
		return
	for entry: Dictionary in armies:
		var clock: Dictionary = entry["clock"].get(KEY, {})
		if clock.is_empty() or _count(entry) == 0:
			continue
		var due := int(clock["due"])
		if due > at:
			continue
		var budget := _count(entry) * int(entry["rate"]) + int(clock["rest"])
		@warning_ignore("integer_division")
		var quantity := budget / RATE_SCALE
		clock["rest"] = budget % RATE_SCALE
		clock["due"] = due + HOUR
		if quantity == 0:
			continue
		var lost := 0
		if entry.has("battle"):
			lost = Battle.withdraw_for_attrition(entry["battle"], entry["role"], entry["owner"], quantity)
		else:
			lost = ArmyUnits.remove(entry["units"], quantity)
			lost += ArmyUnits.remove(entry.get("wounded", {}), quantity - lost)
		_receive(atlas, worlds, entry, lost)
		if entry.has("after_loss"):
			entry["after_loss"].call(at)


static func _receive(atlas: Dictionary, worlds: Dictionary, entry: Dictionary, count: int) -> void:
	var owner: String = entry["owner"]
	var home: String = entry["home"]
	if worlds.has(owner):
		var world = worlds[owner]
		var city: Dictionary = atlas["cities"].get(home, {})
		if home == atlas["seats"][owner]["capital"] or city.get("seat", "") != owner:
			world.welcome_veterans(count)
			atlas["cities"][atlas["seats"][owner]["capital"]]["population"] = world.population
		else:
			var room := World.bourg_housing_capacity(int(atlas["tiles"][home]["level"])) - int(city["population"])
			city["population"] = int(city["population"]) + mini(count, maxi(room, 0))
	elif atlas["kingdoms"].has(owner):
		var bot: Dictionary = atlas["kingdoms"][owner]
		bot["population"] = int(bot["population"]) + mini(count, maxi(0, Bots.MAX_POPULATION - int(bot["population"])))


static func rate(atlas: Dictionary, owner: String, cell: String, at: int) -> int:
	var center := Map.coordinates(cell)
	# Au-delà de ce rayon le taux est déjà au plafond.
	@warning_ignore("integer_division")
	var radius := 2 + (MAX_RATE - SECOND_RING_RATE + EXTRA_RING_RATE - 1) / EXTRA_RING_RATE
	for distance in range(1, radius):
		var point := center + Map.NEIGHBORS[4] * distance
		for direction: Vector2i in Map.NEIGHBORS:
			for step in distance:
				if Diplomacy.friendly_territory(atlas, owner, Map.key(point), at):
					return FIRST_RING_RATE if distance == 1 else SECOND_RING_RATE + (distance - 2) * EXTRA_RING_RATE
				point += direction
	return MAX_RATE


static func view(atlas: Dictionary, entry: Dictionary, at: int) -> Dictionary:
	if not _outside(atlas, entry, at):
		return {}
	var clock: Dictionary = entry["clock"].get(KEY, {})
	var start := int(clock.get("start", at + GRACE))
	var hourly := float(_count(entry) * rate(atlas, entry["owner"], entry["cell"], at)) / RATE_SCALE if at >= start else 0.0
	return {"start": start, "active": at >= start, "hourly": hourly,
		"notified": entry["clock"].get(NOTIFIED_KEY, false)}


static func text(status: Dictionary, at: int) -> String:
	if status.is_empty():
		return ""
	if not status["active"]:
		return "Hors de vos terres : usure dans %s h" % maxi(1, ceili((int(status["start"]) - at) / float(HOUR)))
	var hourly := float(status["hourly"])
	return "Usure : −%s soldats/h (rentrent à la cité)" % (Format.troops(roundi(hourly)) if hourly >= 1.0 else "< 1")
