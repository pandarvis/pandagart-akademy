extends RefCounted

const Clock = preload("res://scripts/game_clock.gd")
const World = preload("res://scripts/world.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const GoalClock = preload("res://scripts/academy_goal_clock.gd")
const Robot = preload("res://tools/playtest/robot.gd")
const Report = preload("res://tools/playtest/report.gd")
const START := 1_800_000_000
const PROBE := 15 * 60


class Host extends "res://scripts/game_valley.gd":
	var replay_msec := 0
	var sequence := 0

	func _wall_msec() -> int:
		return START * 1000

	func _monotonic_msec() -> int:
		return replay_msec

	func submit(seat: int, command: String, parameters: Array) -> Dictionary:
		sequence += 1
		var id := "playtest-%d" % sequence
		if command == "caravane":
			parameters = parameters + [id]
		return _commit_order(seat, command, parameters, id, _order_requests[str(seat)])


static func simulate(profile: String, days: int, factor: int, output: String, blocked_hours := 8.0) -> Dictionary:
	if not Robot.PROFILES.has(profile) or days < 1 or factor < 1 or factor > Clock.MAX_FACTOR or blocked_hours <= 0:
		return {}
	var folder := output.path_join(profile)
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return {}
	var clock := Clock.new(factor)
	clock.start(START, 0)
	var host: Host = null
	var host_folder := folder.path_join("vallee-%s" % Time.get_ticks_usec())
	var worlds := {}
	var atlas := {}
	if profile == "couple":
		host = Host.new()
		host._host_clock = Clock.new(factor)
		Engine.get_main_loop().root.add_child(host)
		var error := host.serve("127.0.0.1", 0, host_folder, ["robot-un", "robot-deux"])
		if error != OK:
			printerr("Impossible de démarrer la vallée de simulation · ", error_string(error))
			host.free()
			return {}
		worlds = host._war_worlds()
		atlas = host.territory_map
	else:
		var city := World.new(START)
		Strategy.ensure(city)
		worlds["1"] = city
		atlas = Territory.map_state(city)
	var robots := {}
	var journal := {"profile": profile, "name": Robot.PROFILES[profile]["name"], "factor": factor,
		"days": days, "seconds": days * Robot.DAY, "real_msec": 0, "probe_seconds": PROBE,
		"blocked_hours": blocked_hours, "cities": {}, "violations": []}
	for seat: String in worlds:
		robots[seat] = Robot.new(profile, seat)
		journal["cities"][seat] = Report.new_city()
	var ok := _run(clock, journal, robots, worlds, atlas, host)
	if host != null:
		host.free()
		for file: String in [Host.SAVE_FILE, Host.PREVIOUS_SAVE]:
			DirAccess.remove_absolute(host_folder.path_join(file))
		DirAccess.remove_absolute(host_folder)
	return journal if ok and Report.write_profile(folder, journal) else {}


static func _run(clock: Clock, journal: Dictionary, robots: Dictionary, worlds: Dictionary, atlas: Dictionary,
		host: Host) -> bool:
	var horizon: int = journal["seconds"]
	var target := 0
	var probe := 0
	var opening_follow_ups := {}
	while true:
		# Replay real elapsed milliseconds through exactly the same conversion as the game.
		var real_msec := clock.elapsed_msec_at(START + target)
		var now := clock.timestamp(real_msec)
		var reports: Dictionary
		if host == null:
			reports = GoalClock.advance(atlas, worlds, now, now)
		else:
			host.replay_msec = real_msec
			reports = host._advance_valley(host._timestamp())
			if reports.is_empty():
				return false
		var seconds := now - START
		for seat: String in worlds:
			var city: World = worlds[seat]
			var notes: Dictionary = journal["cities"][seat]
			Report.events(notes, reports[seat if host == null else int(seat)]["finished"], START)
			Report.titles(notes, city, atlas, seat, seconds)
			Report.check_limits(journal, city, seat, seconds, now)
			if target % Robot.DAY == 0:
				Report.sample(notes, city, atlas, seat, seconds)
			var robot: Robot = robots[seat]
			var ally: Robot = robots.get("2" if seat == "1" else "1")
			var acted := false
			var regular_visit := target == robot.next_visit
			var visited := (regular_visit or target == int(opening_follow_ups.get(seat, -1))) and target < horizon
			var reasons := PackedStringArray()
			if visited:
				acted = _visit(robot, journal, city, atlas, ally, host, seconds, reasons)
				if regular_visit:
					robot.schedule_next_visit()
				opening_follow_ups.erase(seat)
				var work: Dictionary = city.jobs.get("construction", {})
				var site: String = work.get("id", "")
				if site in World.FIRST_BUILDINGS and city.building_level(site) == 0:
					opening_follow_ups[seat] = int(work["end"]) - START
			if visited:
				Report.observe(notes, seconds, acted, reasons, journal["blocked_hours"] * Robot.HOUR, false)
			elif robot.profile == "24h" and target == horizon:
				Report.observe(notes, seconds, false, [], journal["blocked_hours"] * Robot.HOUR, true)
			elif target == probe or target == horizon:
				_observe(robot, journal, city, atlas, ally, seconds, target == horizon)
		if target == horizon:
			journal["real_msec"] = real_msec
			journal["seconds"] = seconds
			return true
		if target == probe:
			probe += PROBE
		target = mini(probe, horizon)
		for robot: Robot in robots.values():
			target = mini(target, robot.next_visit)
		for due: int in opening_follow_ups.values():
			target = mini(target, due)
	return false


static func _visit(robot: Robot, journal: Dictionary, city: World, atlas: Dictionary, ally: Robot,
		host: Host, seconds: int, reasons: PackedStringArray) -> bool:
	var notes: Dictionary = journal["cities"][robot.seat]
	notes["visits"].append(seconds)
	var acted := false
	for order: Dictionary in robot.staffing_orders(city, atlas):
		acted = _submit(robot, journal, city, host, seconds, order) or acted
	var request: Dictionary = ally.aid_request if ally != null else {}
	for channel: String in robot.channels():
		var order := robot.candidate(channel, city, atlas, request)
		if order.is_empty():
			continue
		var missing: Array = order.get("missing", [])
		for good: String in missing:
			Report.shortage(notes, seconds, good, order["args"])
		if not order["blocker"].is_empty():
			reasons.append(order["blocker"] if missing.is_empty() else "Manque de " + ", ".join(missing))
			continue
		var accepted := _submit(robot, journal, city, host, seconds, order)
		acted = acted or accepted
		if accepted and order["command"] == "caravane":
			for good: String in order["args"][1]:
				request["goods"].erase(good)
	if not acted:
		var preparation := robot.candidate("preparation", city, atlas, request)
		if not preparation.is_empty():
			acted = _submit(robot, journal, city, host, seconds, preparation)
	if ally != null:
		robot.share_needs(city)
	return acted


static func _submit(robot: Robot, journal: Dictionary, city: World, host: Host,
		seconds: int, order: Dictionary) -> bool:
	var command: String = order["command"]
	var args: Array = order["args"]
	var reward: Dictionary = order.get("reward", {})
	var ceilings := {}
	for good: String in reward:
		ceilings[good] = minf(World.MAX_SAVED_STOCK, city.resources[good] + reward[good])
	var result: Dictionary
	if host != null:
		result = host.submit(int(robot.seat), command, args)
	elif command == "territoire":
		result = Territory.perform(city, args)
	else:
		result = Actions.perform(city, command, args)
	var notes: Dictionary = journal["cities"][robot.seat]
	Report.order(notes, seconds, command, args, result, order.get("preparation", false))
	if result["ok"]:
		robot.note_success(order, city.now)
		notes["reward_ceiling"].merge(ceilings, true)
	Report.check_limits(journal, city, robot.seat, seconds, START + seconds)
	return result["ok"]


static func _observe(robot: Robot, journal: Dictionary, city: World, atlas: Dictionary, ally: Robot,
		seconds: int, final: bool) -> void:
	var reasons := PackedStringArray()
	var available := not robot.staffing_orders(city, atlas).is_empty()
	if not available:
		var request: Dictionary = ally.aid_request if ally != null else {}
		for channel: String in robot.channels():
			var order := robot.candidate(channel, city, atlas, request)
			if order.has("command") and order["blocker"].is_empty():
				available = true
				break
			if not order.is_empty():
				var reason: String = order["blocker"]
				var missing: Array = order.get("missing", [])
				if not missing.is_empty():
					reason = "Manque de " + ", ".join(missing)
				reasons.append(reason)
		if not available:
			available = not robot.candidate("preparation", city, atlas, request).is_empty()
	var notes: Dictionary = journal["cities"][robot.seat]
	Report.observe(notes, seconds, available, reasons, journal["blocked_hours"] * Robot.HOUR, final)
