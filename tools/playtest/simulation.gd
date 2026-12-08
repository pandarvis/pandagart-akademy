extends RefCounted

const Clock = preload("res://scripts/game_clock.gd")
const World = preload("res://scripts/world.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const GoalClock = preload("res://scripts/academy_goal_clock.gd")
const Robot = preload("res://tools/playtest/robot.gd")
const Report = preload("res://tools/playtest/report.gd")
const Campaign = preload("res://tools/playtest/campaign.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const Map = preload("res://scripts/territory_map.gd")
const Commerce = preload("res://scripts/commerce.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const START := 1_800_000_000
const PROBE := 15 * 60
const TRADE_DISPUTE_DAY := 6


class Host extends "res://scripts/game_valley.gd":
	var replay_msec := 0
	var sequence := 0
	var daily_bot_checkpoints := false
	var last_bot_checkpoint := -1
	## Horloge murale du serveur : avancée au rechargement pour reprendre à l’heure enregistrée.
	var wall_msec := START * 1000

	func _wall_msec() -> int:
		return wall_msec

	func _monotonic_msec() -> int:
		return replay_msec

	## Le relevé à graine fixe tourne par sauts de temps. Il vérifie l’écriture chaque jour
	## sans réécrire la même partie à chaque sonde. Un scénario de reprise garde toutes ses écritures.
	func _save_state(now: int) -> bool:
		if daily_bot_checkpoints and last_bot_checkpoint >= 0 and now - last_bot_checkpoint < Robot.DAY:
			return true
		if not super._save_state(now):
			return false
		last_bot_checkpoint = now
		return true

	func submit(seat: int, command: String, parameters: Array) -> Dictionary:
		sequence += 1
		var id := "playtest-%d" % sequence
		if command == "caravane":
			parameters = parameters + [id]
		return _commit_order(seat, command, parameters, id, _order_requests[str(seat)])


## Options du protocole carte v2 (toutes facultatives) :
## - geography : géographie de la nouvelle partie, en solo comme en vallée ;
## - absences : siège → [début, fin] en secondes, sans aucune visite pendant l’intervalle ;
## - reload_at : seconde à laquelle le serveur de la vallée est libéré puis relu depuis sa sauvegarde ;
## - checkpoints : jours des relevés complets (Campaign) ;
## - bot_seed : graine des décisions des cités du jeu et relevé quotidien de leurs choix ;
## - label : nom du dossier de sortie à la place du profil.
## - tgn4 : litige commercial scénarisé sur une route existante du Commerçant.
static func simulate(profile: String, days: int, factor: int, output: String, blocked_hours := 8.0,
		options := {}) -> Dictionary:
	if not Robot.PROFILES.has(profile) or days < 1 or factor < 1 or factor > Clock.MAX_FACTOR or blocked_hours <= 0:
		return {}
	var geography: String = options.get("geography", "")
	if not geography.is_empty() and not Map.known(geography):
		return {}
	var folder := output.path_join(str(options.get("label", profile)))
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
		host.daily_bot_checkpoints = options.has("bot_seed") and int(options.get("reload_at", -1)) < 0
		host._host_clock = Clock.new(factor)
		Engine.get_main_loop().root.add_child(host)
		var pinned := Map.new_games
		if not geography.is_empty():
			Map.new_games = geography
		var error := host.serve("127.0.0.1", 0, host_folder, ["robot-un", "robot-deux"], options.get("bot_seed"))
		Map.new_games = pinned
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
		atlas = Territory.map_state(city, -1, Map.HISTORIC if geography.is_empty() else geography)
		if options.has("bot_seed"):
			Bots.Mind.seed_game(atlas, int(options["bot_seed"]))
			Bots.ensure(atlas)
		Map.use_map(atlas)
	var robots := {}
	var journal := {"profile": profile, "name": Robot.PROFILES[profile]["name"], "factor": factor,
		"days": days, "seconds": days * Robot.DAY, "real_msec": 0, "probe_seconds": PROBE,
		"blocked_hours": blocked_hours, "cities": {}, "violations": [], "geography": Map.profile_of(atlas),
		"absences": options.get("absences", {}), "reload_at": int(options.get("reload_at", -1))}
	if options.has("bot_seed"):
		journal["bot_seed"] = options["bot_seed"]
		journal["bot_councils"] = []
	for seat: String in worlds:
		robots[seat] = Robot.new(profile, seat)
		journal["cities"][seat] = Report.new_city()
	var run := {"host": host, "worlds": worlds, "atlas": atlas, "folder": host_folder, "factor": factor,
		"checkpoints": options.get("checkpoints", []), "away": {}, "last_target": 0,
		"trade_dispute": options.get("tgn4", false) and profile == "commercant"}
	if not run["checkpoints"].is_empty() or not journal["absences"].is_empty() or journal["reload_at"] >= 0:
		journal["campaign"] = Campaign.create(atlas, worlds.keys())
	var ok := _run(clock, journal, robots, run)
	host = run["host"]
	if host != null:
		host.free()
	for file: String in [Host.SAVE_FILE, Host.PREVIOUS_SAVE]:
		DirAccess.remove_absolute(host_folder.path_join(file))
	DirAccess.remove_absolute(host_folder)
	return journal if ok and Report.write_profile(folder, journal) else {}


static func _run(clock: Clock, journal: Dictionary, robots: Dictionary, run: Dictionary) -> bool:
	var horizon: int = journal["seconds"]
	var target := 0
	var probe := 0
	var opening_follow_ups := {}
	var campaign: Dictionary = journal.get("campaign", {})
	var reload_at: int = journal["reload_at"]
	var host: Host = run["host"]
	var worlds: Dictionary = run["worlds"]
	var atlas: Dictionary = run["atlas"]
	while true:
		# Replay real elapsed milliseconds through exactly the same conversion as the game.
		var real_msec := clock.elapsed_msec_at(START + target)
		var now := clock.timestamp(real_msec)
		if host != null and reload_at >= 0 and target >= reload_at and campaign["reloads"].is_empty():
			if not _reload(run, campaign, real_msec, target):
				return false
			host = run["host"]
			worlds = run["worlds"]
			atlas = run["atlas"]
		var reports: Dictionary
		if host == null:
			reports = GoalClock.advance(atlas, worlds, now, now)
		else:
			host.replay_msec = real_msec
			reports = host._advance_valley(host._timestamp())
			if reports.is_empty():
				return false
		var seconds := now - START
		if journal.has("bot_councils") and seconds % Robot.DAY == 0:
			_observe_bots(journal, atlas, seconds, now)
			if seconds > 0 and seconds % (10 * Robot.DAY) == 0:
				print("  Conseils relevés · J%d" % roundi(float(seconds) / Robot.DAY))
		if not campaign.is_empty():
			@warning_ignore("integer_division")
			var day := target / Robot.DAY
			Campaign.observe(campaign, worlds, atlas, seconds, target == probe or target % Robot.DAY == 0)
			if target % Robot.DAY == 0 and day in run["checkpoints"]:
				Campaign.checkpoint(campaign, worlds, atlas, day)
		for seat: String in worlds:
			var city: World = worlds[seat]
			var notes: Dictionary = journal["cities"][seat]
			var finished: Array = reports[seat if host == null else int(seat)]["finished"]
			Report.events(notes, finished, START, city, atlas, seat)
			if run["trade_dispute"] and target >= TRADE_DISPUTE_DAY * Robot.DAY and target < horizon:
				run["trade_dispute"] = not _start_trade_dispute(notes, city, atlas, seat)
			Report.observe_war(notes, atlas, seat, START, now)
			var absent := _absent(journal, run, campaign, seat, city, atlas, target, finished)
			Report.titles(notes, city, atlas, seat, seconds)
			Report.check_limits(journal, city, seat, seconds, now)
			if target % Robot.DAY == 0:
				Report.sample(notes, city, atlas, seat, seconds)
			var robot: Robot = robots[seat]
			var ally: Robot = robots.get("2" if seat == "1" else "1")
			var acted := false
			var regular_visit := target == robot.next_visit
			var visited := (regular_visit or target == int(opening_follow_ups.get(seat, -1))) and target < horizon \
				and not absent
			var reasons := PackedStringArray()
			if absent:
				# Les visites manquées et les relances de fondation ne bloquent pas l’horloge.
				opening_follow_ups.erase(seat)
				if regular_visit:
					robot.schedule_next_visit()
			if visited:
				acted = _visit(robot, journal, city, atlas, ally, host, worlds, seconds, reasons)
				if regular_visit:
					robot.schedule_next_visit()
				opening_follow_ups.erase(seat)
				for site: String in World.FIRST_BUILDINGS:
					var work := city.construction_at(site)
					if not work.is_empty() and city.building_level(site) == 0:
						var due := int(work["end"]) - START
						opening_follow_ups[seat] = mini(due, int(opening_follow_ups.get(seat, due)))
			# Une absence voulue n’est pas un blocage : la sonde ne la compte pas.
			if visited:
				Report.observe(notes, seconds, acted, reasons, journal["blocked_hours"] * Robot.HOUR, false)
			elif absent:
				continue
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
		var previous := target
		target = mini(probe, horizon)
		for robot: Robot in robots.values():
			target = mini(target, robot.next_visit)
		for due: int in opening_follow_ups.values():
			target = mini(target, due)
		# Les bornes d’absence et le rechargement tombent sur un pas exact de la simulation.
		if reload_at > previous and campaign["reloads"].is_empty():
			target = mini(target, reload_at)
		for window: Array in journal["absences"].values():
			for edge: int in window:
				if edge > previous:
					target = mini(target, edge)
	return false


## Vrai pendant l’absence du siège : aucune visite. Le bilan d’absence est relevé au retour.
static func _absent(journal: Dictionary, run: Dictionary, campaign: Dictionary, seat: String, city: World,
		atlas: Dictionary, target: int, finished: Array) -> bool:
	var window: Array = journal["absences"].get(seat, [])
	if window.size() != 2:
		return false
	var away: Dictionary = run["away"]
	if target >= int(window[0]) and target < int(window[1]):
		if not away.has(seat):
			away[seat] = {"before": Campaign.absence_start(city, atlas, seat), "finished": []}
		else:
			away[seat]["finished"].append_array(finished)
		return true
	if away.has(seat) and not away[seat].has("done"):
		Campaign.absence_end(campaign, city, atlas, seat, away[seat]["before"], away[seat]["finished"],
			int(window[0]), target)
		away[seat]["done"] = true
	return false


## Reprise du serveur : la vallée est relue depuis sa sauvegarde, à la même heure de jeu.
static func _reload(run: Dictionary, campaign: Dictionary, real_msec: int, target: int) -> bool:
	var host: Host = run["host"]
	var before := _fingerprint(host)
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(str(run["folder"]).path_join(Host.SAVE_FILE)))
	if not saved is Dictionary:
		return false
	host.free()
	# Le serveur relancé reprend à l’heure de sa dernière sauvegarde, puis la simulation
	# rejoue les millisecondes écoulées depuis ce point jusqu’au pas courant.
	var saved_wall := int(saved.get("clock_wall_msec", START * 1000))
	var next := Host.new()
	next._host_clock = Clock.new(run["factor"])
	next.replay_msec = mini(real_msec, saved_wall - START * 1000)
	next.wall_msec = saved_wall
	Engine.get_main_loop().root.add_child(next)
	if next.serve("127.0.0.1", 0, run["folder"], ["robot-un", "robot-deux"]) != OK:
		next.free()
		run["host"] = null
		return false
	run["host"] = next
	run["worlds"] = next._war_worlds()
	run["atlas"] = next.territory_map
	var after := _fingerprint(next)
	var differences := []
	for key: String in before:
		if before[key] != after[key]:
			differences.append(key)
	campaign["reloads"].append({"day": float(target) / Robot.DAY, "differences": differences,
		"geography": Map.profile_of(next.territory_map), "caravans": after["caravans"]})
	return true


## Empreinte comparable avant et après relecture : le JSON enregistré rend les entiers
## en flottants, d’où la normalisation par un aller-retour JSON.
static func _fingerprint(host: Host) -> Dictionary:
	var result := {"now": [host._worlds[1].now, host._worlds[2].now], "caravans": host._caravans.size(),
		"geography": Map.profile_of(host.territory_map)}
	for key: String in ["tiles", "cities", "kingdoms", "bot_tiles"]:
		result[key] = _normalized(host.territory_map.get(key, {}))
	for seat in [1, 2]:
		var world: World = host._worlds[seat]
		var stocks := {}
		for good: String in world.resources:
			stocks[good] = snappedf(world.resources[good], 0.001)
		result["stocks_%d" % seat] = stocks
		result["levels_%d" % seat] = _normalized(world.levels)
		result["workers_%d" % seat] = _normalized(world.worker_assignments())
	return result


static func _normalized(value: Variant) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(value)), "", true)


## Un marché humain déjà client prend l’initiative. Le moteur gère le préavis, les routes et la paix.
static func _start_trade_dispute(notes: Dictionary, city: World, atlas: Dictionary, seat: String) -> bool:
	for id: String in Commerce.routes_of(atlas, seat):
		var route: Dictionary = atlas["commerce"]["routes"][id]
		var partner := Commerce.holder(atlas, route["market"])
		if route["status"] != "running" or not atlas["kingdoms"].has(partner) \
				or atlas["kingdoms"][partner]["faction"] in Diplomacy.PEACEFUL_FACTIONS:
			continue
		if not Diplomacy.declare(atlas, partner, seat, city.now)["ok"]:
			continue
		var events := {seat: []}
		Diplomacy.record_bot_declaration(atlas, {seat: city}, partner, seat, city.now, events)
		Report.events(notes, events[seat], START, city, atlas, seat)
		return true
	return false


static func _visit(robot: Robot, journal: Dictionary, city: World, atlas: Dictionary, ally: Robot,
		host: Host, worlds: Dictionary, seconds: int, reasons: PackedStringArray) -> bool:
	var notes: Dictionary = journal["cities"][robot.seat]
	notes["visits"].append(seconds)
	var acted := false
	for order: Dictionary in robot.staffing_orders(city, atlas):
		acted = _submit(robot, journal, city, host, worlds, seconds, order) or acted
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
		var accepted := _submit(robot, journal, city, host, worlds, seconds, order)
		acted = acted or accepted
		if accepted and channel == "construction" and city.has_construction_capacity():
			var second := robot.candidate(channel, city, atlas, request)
			if not second.is_empty() and second["blocker"].is_empty():
				_submit(robot, journal, city, host, worlds, seconds, second)
		if accepted and order["command"] == "caravane":
			for good: String in order["args"][1]:
				request["goods"].erase(good)
		if accepted and order["command"] == "subside":
			request.erase("ecus")
	if not acted:
		var preparation := robot.candidate("preparation", city, atlas, request)
		if not preparation.is_empty():
			acted = _submit(robot, journal, city, host, worlds, seconds, preparation)
	if ally != null:
		robot.share_needs(city)
	return acted


static func _submit(robot: Robot, journal: Dictionary, city: World, host: Host,
		worlds: Dictionary, seconds: int, order: Dictionary) -> bool:
	var command: String = order["command"]
	var args: Array = order["args"]
	var reward: Dictionary = order.get("reward", {})
	var ceilings := {}
	for good: String in reward:
		ceilings[good] = minf(World.MAX_SAVED_STOCK, city.resources[good] + reward[good])
	var chronicles := {}
	var before := {}
	var atlas := city._deposit_map()
	var attack_due := -1
	if command == "guerre" and args[0] == "envoyer":
		var foe := Diplomacy.owner_of(atlas, args[1])
		attack_due = Diplomacy.effective_at(atlas, robot.seat, foe)
	if command in ["guerre", "subside"]:
		for seat: String in worlds:
			chronicles[seat] = worlds[seat].chronicle.duplicate()
			before[seat] = float(worlds[seat].resources["ecus"])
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
		if attack_due > city.now:
			journal["violations"].append({"seconds": seconds, "seat": robot.seat, "kind": "preavis",
				"target": args[1], "effective_at": attack_due - START})
		if command in ["build", "upgrade"] and city.jobs.has(World.CONSTRUCTION_QUEUES[1]):
			notes["dual_construction_starts"] += 1
		robot.note_success(order, city.now)
		notes["reward_ceiling"].merge(ceilings, true)
		for seat: String in chronicles:
			var world: World = worlds[seat]
			var seat_notes: Dictionary = journal["cities"][seat]
			var entries := world.chronicle.filter(func(event: Dictionary) -> bool:
				return not chronicles[seat].any(func(previous: Dictionary) -> bool: return is_same(previous, event)))
			Report.events(seat_notes, entries, START, world, world._deposit_map(), seat)
			Report.observe_war(seat_notes, world._deposit_map(), seat, START, world.now)
			if command == "subside" and args[0] == "don":
				var delta := roundi(float(world.resources["ecus"]) - float(before[seat]))
				var expected := -int(args[3]) if seat == robot.seat else (int(args[3]) if seat == args[1] else 0)
				if delta != expected:
					journal["violations"].append({"seconds": seconds, "seat": seat, "kind": "subside",
						"value": delta, "expected": expected})
				seat_notes["subsidies"]["sent"] += maxi(0, -delta)
				seat_notes["subsidies"]["received"] += maxi(0, delta)
		# Le 24 h/24 peut exploiter immédiatement aussi les cases rattachées en préparatif.
		if command == "territoire" and args[0] == "claim" \
				and (not order.get("preparation", false) or robot.profile == "24h"):
			var acceleration := robot.accelerate_claim(city, atlas, args[1])
			if not acceleration.is_empty():
				_submit(robot, journal, city, host, worlds, seconds, acceleration)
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


static func _observe_bots(journal: Dictionary, atlas: Dictionary, seconds: int, now: int) -> void:
	var bots := {}
	for capital: String in atlas["kingdoms"]:
		var bot: Dictionary = atlas["kingdoms"][capital]
		var advice: Dictionary = bot[Bots.Mind.KEY].get("last_decision", {})
		var holdings := Bots.lands_of(atlas, capital).size() - 1
		var offensive := Diplomacy.offensive_wars(atlas, capital)
		bots[capital] = {"rank": Bots.rank(bot), "population": bot["population"], "lands": holdings,
			"choice": advice, "offensive_wars": offensive}
		if offensive > Bots.Mind.OFFENSIVE_WAR_LIMIT or holdings > Bots.MAX_LAND \
				or Territory.Commerce.treasury(atlas, capital) < 0.0:
			journal["violations"].append({"kind": "bot_limit", "city": capital, "at": now})
	journal["bot_councils"].append({"seconds": seconds, "target_rank": Bots.pace_rank(atlas),
		"target_population": Bots.pace_population(atlas), "cities": bots})
