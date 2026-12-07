extends RefCounted
## Shared command handling for the local game and the hosted valley.

const PopulationUnits = preload("res://scripts/population_units.gd")
const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const WarMap = preload("res://scripts/war_map.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const Goals = preload("res://scripts/academy_goals.gd")
const FirstSteps = preload("res://scripts/first_steps.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const StoryQuests = preload("res://scripts/story_quests.gd")
const Commerce = preload("res://scripts/commerce.gd")
const ArmyUnits = preload("res://scripts/army_units.gd")
const ARITY := {"upgrade": 1, "build": 2, "train_mage": 0, "pledge": 1, "patrol": 1,
	"train_hero": 1, "select_hero": 1, "study_hero": 1, "recall_hero": 1, "train_unit": 2, "demobilize": 2,
	"start_battle": 1, "battle_reinforce": 2, "end_battle": 0, "assign_worker": 1, "release_worker": 1,
	"research": 1, "forge": 1, "equip_artifact": 2, "equip_weapon": 2,
	"goal_claim": 2, "academy_quest": 1, "academy_ceremony": 0, "story_quest": 2}


static func advance(world: World, timestamp: int, atlas := {}, seat := "1") -> Dictionary:
	var map := Territory.map_state(world) if atlas.is_empty() else atlas
	if map["seats"].size() == 1:
		return advance_map({seat: world}, timestamp, map)[seat]
	return _advance_seat(world, timestamp, map, seat)


static func advance_map(worlds: Dictionary, timestamp: int, atlas: Dictionary,
		next_delivery := Callable(), advance_deliveries := Callable()) -> Dictionary:
	var reports := {}
	var before := {}
	var events := {}
	var defer_rivals := {}
	for seat: String in worlds:
		Strategy.ensure(worlds[seat])
		before[seat] = worlds[seat].resources.duplicate()
		reports[seat] = {"seconds": 0, "gains": {}, "finished": [], "rivals": []}
		events[seat] = []
		defer_rivals[seat] = worlds[seat]._defer_rivals
		worlds[seat]._defer_rivals = true
	var step_cities := func(at: int) -> void:
		for seat: String in worlds:
			var step := _advance_seat(worlds[seat], at, atlas, seat)
			var report: Dictionary = reports[seat]
			report["seconds"] += step["seconds"]
			report["finished"].append_array(step["finished"])
			report["rivals"].append_array(step["rivals"])
	var next_event := func(from: int, limit: int) -> int:
		var next := _next_strategy_event(from, limit, worlds)
		return int(next_delivery.call(from, next)) if next_delivery.is_valid() else next
	Territory.run_map_clock(atlas, worlds, timestamp, events, step_cities, next_event, advance_deliveries)
	for seat: String in worlds:
		var report: Dictionary = reports[seat]
		worlds[seat]._defer_rivals = defer_rivals[seat]
		if report["seconds"] > 0:
			worlds[seat].advance_rivals(report["rivals"])
		report["finished"].append_array(events[seat])
		report["finished"].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])
		for resource in worlds[seat].resources:
			report["gains"][resource] = maxi(0, floori(worlds[seat].resources[resource] + 0.000001)
				- floori(before[seat][resource] + 0.000001))
	return reports


static func _next_strategy_event(from: int, limit: int, worlds: Dictionary) -> int:
	var next := limit
	for world: World in worlds.values():
		for job: Dictionary in world.strategy_data["training"]:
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
		var level_events: Array = []
		report["finished"].append(Strategy.settle_battle(world, level_events))
		report["finished"].append_array(level_events)
		var rest := Territory.advance_city(world, atlas, seat, timestamp, events)
		report["seconds"] += rest["seconds"]
		report["finished"].append_array(rest["finished"])
		report["rivals"].append_array(rest["rivals"])
	report["finished"].append_array(Strategy.advance(world, since))
	report["finished"].append_array(FirstSteps.advance(world, atlas, seat))
	report["finished"].append_array(HeroEvents.advance(world, atlas, seat))
	# Quêtes scénarisées : déclenchement et fin des actions longues, même hors ligne (story_quests.gd).
	report["finished"].append_array(StoryQuests.advance(world))
	if not events.is_empty():
		for event in events:
			report["finished"].append(world.record(event["category"], event["title"], event["detail"], event["at"]))
	report["finished"].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])
	return report


static func perform(world: World, command: String, args: Array, guided := false) -> Dictionary:
	guided = guided and world.building_level("academie") <= 2
	if command == "guerre":
		return WarMap.perform(Territory.map_state(world), {"1": world}, "1", args)
	if command == "subside":
		return Diplomacy.perform_subsidy(Territory.map_state(world), {"1": world}, "1", args)
	if command == "commerce":
		# Routes commerciales (commerce.gd) : ouvrir, fermer, escorter.
		return Commerce.perform(Territory.map_state(world), {"1": world}, "1", args)
	if not ARITY.has(command):
		return _failure("Ordre de cité inconnu.")
	var custom_army := command == "start_battle" and args.size() == 2
	# Recrutement (P2) : ["train_unit", troupe, effectif] ; sans effectif, le plus petit lot.
	if command == "train_unit" and args.size() == 1:
		args = args + [int(ArmyUnits.TRAINING_LOTS[0])]
	if not custom_army and args.size() != ARITY[command]:
		return _failure("Nombre d’arguments incorrect pour cet ordre.")
	for index in args.size():
		if custom_army and index == 1:
			if not args[index] is Dictionary or args[index].size() > Strategy.UNITS.size():
				return _failure("Effectifs de l’expédition invalides.")
		elif command in ["battle_reinforce", "train_unit", "demobilize"] and index == 1:
			if not args[index] is int or args[index] < 1:
				return _failure("Le nombre de soldats doit être un entier strictement positif.")
		elif not args[index] is String or args[index].length() > 32:
			return _failure("Argument %s invalide pour cet ordre." % (index + 1))
	match command:
		"upgrade": return _upgrade(world, args[0], guided)
		"build": return _build(world, args[0], args[1], guided)
		"train_mage":
			if world.start_training():
				return {"ok": true}
			if world.mages >= world.mage_capacity():
				return _failure("L’académie a atteint sa capacité de mages.")
			return _schedule_failure(world, "formation", "Une formation de mage est déjà en cours.")
		"pledge":
			if world.pledge(args[0]):
				return {"ok": true}
			return _failure("Cette faction est inconnue." if not World.FACTIONS.has(args[0]) else "Vous avez déjà prêté allégeance.")
		"train_hero": return Strategy.train_hero(world, args[0])
		"select_hero": return Strategy.select_hero(world, args[0])
		"study_hero": return Strategy.start_study(world, args[0])
		"recall_hero": return Strategy.recall_study(world, args[0])
		"train_unit": return Strategy.train_units(world, args[0], args[1], guided)
		"demobilize": return Strategy.demobilize(world, args[0], args[1])
		"start_battle", "patrol":
			return Strategy.start_battle(world, args[0], args[1] if custom_army else Strategy.garrison(world),
				guided and command == "start_battle")
		"battle_reinforce": return Strategy.reinforce_battle(world, args[0], args[1])
		"assign_worker": return _assign_worker(world, args[0])
		"research": return world.start_research(args[0])
		"forge": return world.forge(args[0])
		"goal_claim", "academy_quest", "academy_ceremony":
			return Goals.perform(world, command, args)
		"equip_artifact": return Strategy.equip_artifact(world, args[0], args[1])
		"story_quest": return StoryQuests.perform(world, args[0], args[1])
		"equip_weapon": return Strategy.equip_weapon(world, args[0], args[1])
		"release_worker":
			var count := mini(PopulationUnits.STAFFING_STEP, int(world.worker_assignments().get(args[0], 0)))
			if world.release_workers(args[0], count):
				return {"ok": true}
			return {"ok": false, "message": "Aucun habitant affecté ici."}
		"end_battle":
			return {"ok": true} if Strategy.close_battle(world) else _failure("Aucun bilan de bataille à fermer.")
	return _failure("Ordre de cité inconnu.")


static func _upgrade(world: World, site: String, guided: bool) -> Dictionary:
	if world.start_upgrade(site, guided):
		return {"ok": true}
	if world.upgrade_duration(site) == 0:
		return _failure("Aucun bâtiment à améliorer à cet emplacement.")
	if world.building_level(site) >= World.MAX_BUILDING_LEVEL:
		return _failure("Ce bâtiment a atteint son niveau maximal.")
	return _construction_failure(world, site)


static func _build(world: World, lot: String, building: String, guided: bool) -> Dictionary:
	if world.build_on(lot, building, guided):
		return {"ok": true}
	if not World.LOTS.has(lot):
		return _failure("Terrain inconnu.")
	if not World.LOT_BUILDINGS.has(building):
		return _failure("Bâtiment inconnu.")
	if not world.construction_at(lot).is_empty():
		return _construction_failure(world, lot)
	if not world.available_buildings(lot).has(building):
		return _failure("Ce bâtiment ne peut pas être construit sur ce terrain.")
	return _construction_failure(world, lot)


static func _construction_failure(world: World, site: String) -> Dictionary:
	var blocker := world.construction_blocker(site)
	return _failure("Ressources insuffisantes." if blocker.is_empty() else blocker)


static func _schedule_failure(world: World, job: String, busy_message: String) -> Dictionary:
	return _failure(busy_message if world.jobs.has(job) else "Ressources insuffisantes.")


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "message": message}


static func _assign_worker(world: World, site: String) -> Dictionary:
	var count := mini(PopulationUnits.STAFFING_STEP, mini(world.free_workers(), world.worker_slots(site) - int(world.worker_assignments().get(site, 0))))
	var blocker := Territory.worker_assignment_blocker(world, site, maxi(1, count))
	if not blocker.is_empty():
		return _failure(blocker)
	if world.assign_workers(site, count):
		return {"ok": true}
	return _failure("Impossible d’affecter un habitant ici.")
