extends RefCounted
## A staffed level-one city for tests that begin after the opening.

const World = preload("res://scripts/world.gd")


static func established(timestamp: int) -> World:
	var city := World.new(timestamp)
	develop(city)
	return city


static func develop(city: World) -> void:
	city.population = 12_000
	city.resources.merge({"bois": 105.0, "herbes": 72.0, "cristaux": 8.0, "vivres": 24_000.0}, true)
	for site in ["futaie", "serre", "atelier"]:
		city.levels[site] = 1
		city.assign_workers(site, city.worker_slots(site) - int(city.worker_assignments().get(site, 0)))

## Fixtures des enveloppes produites avant la conversion P1.
static func legacy_snapshot(city: World) -> Dictionary:
	return legacy_world(city.snapshot())


static func legacy_world(current: Dictionary) -> Dictionary:
	var state := current.duplicate(true)
	state["resources"]["vivres"] /= 1_000.0
	for key in ["population", "unhoused_wounded"]:
		if state.has(key):
			state[key] = float(state[key]) / 1_000.0
	var workers: Dictionary = state.get("worker_assignments", {})
	for site in workers:
		workers[site] = float(workers[site]) / 1_000.0
	var strategy: Dictionary = state.get("strategy", {})
	if strategy.has("territoires_hexagones"):
		strategy["territoires_hexagones"] = legacy_atlas(strategy["territoires_hexagones"])
	return state


static func legacy_atlas(current: Dictionary) -> Dictionary:
	var atlas := current.duplicate(true)
	for section in ["cities", "tiles", "kingdoms"]:
		for item: Dictionary in atlas.get(section, {}).values():
			for key in ["population", "food"]:
				if item.has(key):
					item[key] = float(item[key]) / 1_000.0
			for key in ["production", "balance"]:
				var stock: Dictionary = item.get(key, {})
				if stock.has("vivres"):
					stock["vivres"] /= 1_000.0
	return atlas
