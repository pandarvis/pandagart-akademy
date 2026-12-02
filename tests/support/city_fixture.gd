extends RefCounted
## A staffed level-one city for tests that begin after the opening.

const World = preload("res://scripts/world.gd")


static func established(timestamp: int) -> World:
	var city := World.new(timestamp)
	develop(city)
	return city


static func develop(city: World) -> void:
	city.population = 12
	city.resources.merge({"bois": 105.0, "herbes": 72.0, "cristaux": 8.0, "vivres": 24.0}, true)
	for site in ["futaie", "serre", "atelier"]:
		city.levels[site] = 1
		city.assign_workers(site, city.worker_slots(site) - int(city.worker_assignments().get(site, 0)))
