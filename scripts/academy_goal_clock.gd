extends RefCounted
## Relie la date civile à l’horloge de simulation, qui peut plafonner l’absence en solo.

const Goals = preload("res://scripts/academy_goals.gd")
const Daily = preload("res://scripts/daily_goals.gd")
const BotChronicle = preload("res://scripts/bot_chronicle.gd")


static func advance(atlas: Dictionary, worlds: Dictionary, at: int, wall_time: int, simulation_offset := 0) -> Dictionary:
	var zone := int(Time.get_time_zone_from_system()["bias"])
	var day := Daily.day_at(wall_time, zone)
	var midnight := day * Daily.DAY - zone * 60 + simulation_offset
	# Les livraisons de la vallée peuvent faire avancer le monde par étapes
	# historiques. On ouvre uniquement le tableau du jour de la visite.
	if at < midnight:
		return BotChronicle.advance(atlas, worlds, at)
	var previous := {}
	var before := {}
	if worlds.values().any(func(world: RefCounted) -> bool:
		return day > Goals.state(world).get("day", -1) and world.now < midnight - 1):
		# La coupure du conseil ne crée pas un bilan intermédiaire pour les rivaux.
		for seat: String in worlds:
			before[seat] = worlds[seat].resources.duplicate()
			worlds[seat]._defer_rivals = true
		previous = BotChronicle.advance(atlas, worlds, midnight - 1)
		for world in worlds.values():
			world._defer_rivals = false
	# Les évènements horodatés à minuit appartiennent au nouveau jour.
	for seat: String in worlds:
		var world = worlds[seat]
		if day > Goals.state(world).get("day", -1):
			Goals.sync(world, day, atlas, seat, Daily.DAY - maxi(0, world.now - midnight))
	var reports := BotChronicle.advance(atlas, worlds, at)
	for seat: String in worlds:
		var world = worlds[seat]
		Goals.sync(world, day, atlas, seat)
		if previous.has(seat):
			var report: Dictionary = reports[seat]
			var prior: Dictionary = previous[seat]
			report["seconds"] += prior["seconds"]
			for key in ["finished", "rivals"]:
				report[key] = prior[key] + report[key]
			for good in world.resources:
				report["gains"][good] = maxi(0, floori(world.resources[good] + 0.000001)
					- floori(before[seat][good] + 0.000001))
	return reports
