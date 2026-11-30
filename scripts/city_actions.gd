extends RefCounted
## Shared command handling for the local game and the hosted valley.

const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Combat = preload("res://scripts/combat.gd")
const Territory = preload("res://scripts/territory.gd")
const ARITY := {"upgrade": 1, "build": 2, "train_mage": 0, "pledge": 1, "patrol": 1,
	"train_hero": 1, "select_hero": 1, "train_unit": 1, "trade": 4,
	"start_battle": 1, "battle_order": 1, "end_battle": 0, "assign_worker": 1, "release_worker": 1}


static func advance(world: World, timestamp: int, atlas := {}, seat := "1") -> Dictionary:
	var since := world.now
	var before := world.resources.duplicate()
	var events: Array[Dictionary] = []
	var map := Territory.map_state(world) if atlas.is_empty() else atlas
	var report := Territory.advance_city(world, map, seat, timestamp, events)
	report["finished"].append_array(Strategy.advance(world, since))
	if not events.is_empty():
		for event in events:
			report["finished"].append(world.record(event["category"], event["title"], event["detail"], event["at"]))
		report["finished"].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])
	for resource in World.RESOURCE_NAMES:
		report["gains"][resource] = maxi(0, floori(world.resources[resource] + 0.000001) - floori(before[resource] + 0.000001))
	return report


static func perform(world: World, command: String, args: Array) -> Dictionary:
	if args.size() != ARITY.get(command, -1):
		return {"ok": false}
	for index in args.size():
		if command == "trade" and index == 3:
			if not args[index] is int or args[index] < 1 or args[index] > 1024:
				return {"ok": false}
		elif not args[index] is String or args[index].length() > 32:
			return {"ok": false}
	match command:
		"upgrade": return {"ok": world.start_upgrade(args[0])}
		"build": return {"ok": world.build_on(args[0], args[1])}
		"train_mage": return {"ok": world.start_training()}
		"pledge": return {"ok": world.pledge(args[0])}
		"patrol": return {"ok": world.start_expedition(args[0])}
		"train_hero": return Strategy.train_hero(world, args[0])
		"select_hero": return Strategy.select_hero(world, args[0])
		"train_unit": return Strategy.train_units(world, args[0], 1)
		"trade": return Strategy.dispatch_trade(world, args[0], args[1], args[2], args[3])
		"start_battle": return {"ok": _start_battle(world, args[0])}
		"battle_order": return {"ok": _battle_order(world, args[0])}
		"assign_worker": return _assign_worker(world, args[0])
		"release_worker":
			if world.release_workers(args[0], 1):
				return {"ok": true}
			return {"ok": false, "message": "Aucun habitant affecté ici."}
		"end_battle":
			var state: Dictionary = world.strategy_data.get("combat", {})
			return {"ok": state.get("status", "") in ["victory", "defeat"] and world.strategy_data.erase("combat")}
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


static func _start_battle(world: World, site: String) -> bool:
	var hero := Strategy.selected_hero(world)
	if not World.EXPEDITIONS.has(site) or hero.is_empty() or world.jobs.has("expédition"):
		return false
	if Combat.state_valid(world.strategy_data.get("combat", {})) or (site == "tour" and world.building_level("academie") < 2):
		return false
	var state := Combat.begin(site, hero, Strategy.army(world))
	if state.is_empty() or not world.spend(world.expedition_cost(site)):
		return false
	world.strategy_data["combat"] = state
	return true


static func _battle_order(world: World, order: String) -> bool:
	var state: Dictionary = world.strategy_data.get("combat", {})
	if not Combat.play(state, order):
		return false
	var name: String = Combat.SCENARIOS[state["site"]]["name"]
	match state["status"]:
		"victory":
			var loot := PackedStringArray()
			for resource in World.RESOURCE_NAMES:
				if state["reward"].has(resource):
					var amount: int = state["reward"][resource]
					world.resources[resource] += amount
					loot.append("%s %s" % [amount, World.RESOURCE_NAMES[resource].to_lower()])
			world.record("combat", "Victoire · " + name, "Butin livré · " + " · ".join(loot))
		"defeat":
			world.record("combat", "Repli · " + name, "La troupe est rentrée à Pandagart.")
	return true
