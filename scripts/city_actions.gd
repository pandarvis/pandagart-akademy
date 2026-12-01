extends RefCounted
## Shared command handling for the local game and the hosted valley.

const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const WarMap = preload("res://scripts/war_map.gd")
const ARITY := {"upgrade": 1, "build": 2, "train_mage": 0, "pledge": 1, "patrol": 1,
	"train_hero": 1, "select_hero": 1, "train_unit": 1, "trade": 4,
	"start_battle": 1, "battle_reinforce": 2, "end_battle": 0, "assign_worker": 1, "release_worker": 1,
	"research": 1, "forge": 1, "equip_artifact": 2, "equip_weapon": 2}


static func advance(world: World, timestamp: int, atlas := {}, seat := "1") -> Dictionary:
	var map := Territory.map_state(world) if atlas.is_empty() else atlas
	if map["seats"].size() == 1:
		return advance_map({seat: world}, timestamp, map)[seat]
	return _advance_seat(world, timestamp, map, seat)


static func advance_map(worlds: Dictionary, timestamp: int, atlas: Dictionary) -> Dictionary:
	var reports := {}
	var before := {}
	var events := {}
	for seat: String in worlds:
		Strategy.ensure(worlds[seat])
		before[seat] = worlds[seat].resources.duplicate()
		reports[seat] = {"seconds": 0, "gains": {}, "finished": [], "rivals": []}
		events[seat] = []
	var step_cities := func(at: int) -> void:
		for seat: String in worlds:
			var step := _advance_seat(worlds[seat], at, atlas, seat)
			var report: Dictionary = reports[seat]
			report["seconds"] += step["seconds"]
			report["finished"].append_array(step["finished"])
			report["rivals"].append_array(step["rivals"])
	Territory.run_map_clock(atlas, worlds, timestamp, events, step_cities, _next_strategy_event.bind(worlds))
	for seat: String in worlds:
		var report: Dictionary = reports[seat]
		report["finished"].append_array(events[seat])
		report["finished"].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])
		for resource in worlds[seat].resources:
			report["gains"][resource] = maxi(0, floori(worlds[seat].resources[resource] + 0.000001)
				- floori(before[seat][resource] + 0.000001))
	return reports


static func _next_strategy_event(from: int, limit: int, worlds: Dictionary) -> int:
	var next := limit
	for world: World in worlds.values():
		for queue in ["training", "shipments"]:
			for job: Dictionary in world.strategy_data[queue]:
				var at := int(job["due_at"])
				if at > from:
					next = mini(next, at)
	return next


static func _advance_seat(world: World, timestamp: int, atlas: Dictionary, seat: String) -> Dictionary:
	var since := world.now
	var events: Array[Dictionary] = []
	var battle_end := Strategy.advance_battle(world, timestamp)
	var report := Territory.advance_city(world, atlas, seat, battle_end if battle_end >= 0 else timestamp, events)
	if battle_end >= 0:
		report["finished"].append(Strategy.settle_battle(world))
		var rest := Territory.advance_city(world, atlas, seat, timestamp, events)
		report["seconds"] += rest["seconds"]
		report["finished"].append_array(rest["finished"])
		report["rivals"].append_array(rest["rivals"])
	report["finished"].append_array(Strategy.advance(world, since))
	if not events.is_empty():
		for event in events:
			report["finished"].append(world.record(event["category"], event["title"], event["detail"], event["at"]))
	report["finished"].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])
	return report


static func perform(world: World, command: String, args: Array) -> Dictionary:
	if command == "guerre":
		return WarMap.perform(Territory.map_state(world), {"1": world}, "1", args)
	var custom_army := command == "start_battle" and args.size() == 2
	if not custom_army and args.size() != ARITY.get(command, -1):
		return {"ok": false}
	for index in args.size():
		if command == "trade" and index == 3:
			if not args[index] is int or args[index] < 1 or args[index] > 1024:
				return {"ok": false}
		elif custom_army and index == 1:
			if not args[index] is Dictionary or args[index].size() > Strategy.UNITS.size():
				return {"ok": false}
		elif command == "battle_reinforce" and index == 1:
			if not args[index] is int or args[index] < 1:
				return {"ok": false}
		elif not args[index] is String or args[index].length() > 32:
			return {"ok": false}
	match command:
		"upgrade": return {"ok": world.start_upgrade(args[0])}
		"build": return {"ok": world.build_on(args[0], args[1])}
		"train_mage": return {"ok": world.start_training()}
		"pledge": return {"ok": world.pledge(args[0])}
		"train_hero": return Strategy.train_hero(world, args[0])
		"select_hero": return Strategy.select_hero(world, args[0])
		"train_unit": return Strategy.train_units(world, args[0], 1)
		"trade": return Strategy.dispatch_trade(world, args[0], args[1], args[2], args[3])
		"start_battle", "patrol":
			return Strategy.start_battle(world, args[0], args[1] if custom_army else Strategy.army(world))
		"battle_reinforce": return Strategy.reinforce_battle(world, args[0], args[1])
		"assign_worker": return _assign_worker(world, args[0])
		"research": return world.start_research(args[0])
		"forge": return world.forge(args[0])
		"equip_artifact": return Strategy.equip_artifact(world, args[0], args[1])
		"equip_weapon": return Strategy.equip_weapon(world, args[0], args[1])
		"release_worker":
			if world.release_workers(args[0], 1):
				return {"ok": true}
			return {"ok": false, "message": "Aucun habitant affecté ici."}
		"end_battle":
			return {"ok": Strategy.close_battle(world)}
	return {"ok": false}


static func _assign_worker(world: World, site: String) -> Dictionary:
	if world.assign_workers(site, 1):
		return {"ok": true}
	var slots := world.worker_slots(site)
	if slots == 0:
		return {"ok": false, "message": "Ce bâtiment n’a aucun poste."}
	if world.worker_assignments().get(site, 0) >= slots:
		return {"ok": false, "message": "Tous les postes sont occupés."}
	return {"ok": false, "message": "Aucun habitant libre."}
