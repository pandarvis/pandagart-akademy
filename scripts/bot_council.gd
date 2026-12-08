extends RefCounted
## Chaque cité met ses actions possibles en concurrence une fois par jour.
## Les fonctions du jeu appliquent les actions retenues sur la carte commune.

const Bots = preload("res://scripts/bot_cities.gd")
const Mind = preload("res://scripts/bot_mind.gd")
const Commerce = preload("res://scripts/commerce.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const WarMap = preload("res://scripts/war_map.gd")
const Blockades = preload("res://scripts/blockades.gd")
const Map = preload("res://scripts/territory_map.gd")
const ArmyUnits = preload("res://scripts/army_units.gd")

const HOLD_SCORE := 40.0
const RELIEF_DAYS := 12
const ROUTE_CHANGE_DAYS := 4
const MOBILIZATION_DAYS := 5
const RECRUIT_ECUS_PER_GUARD := 1
const SUBSIDY_MIN_TRUST := 0.18
const BETRAYAL_LOYALTY_MAX := 0.42
const BETRAYAL_CHANCE := 0.035
const DIPLOMACY_REACH := 8
const HOSTILITY_FOR_WAR := -0.15


static func decide(atlas: Dictionary, worlds: Dictionary, events: Dictionary,
		capital: String, expansion: Dictionary, at: int) -> bool:
	Commerce.maintain_bot_market(atlas, capital)
	Diplomacy.clear_finished_plans(atlas, at)
	var bot: Dictionary = atlas["kingdoms"][capital]
	var stream := Mind.rng(atlas)
	var actions := options(atlas, worlds, capital, expansion, at)
	# Une trahison peut être tentante, mais il est rare que le conseil ose la mettre au vote.
	if actions.any(func(action: Dictionary) -> bool: return action.get("betrayal", false)) 			and stream.randf() >= BETRAYAL_CHANCE:
		actions = actions.filter(func(action: Dictionary) -> bool: return not action.get("betrayal", false))
	var choice := Mind.choose(actions, stream)
	Mind.keep(atlas, stream)
	var kind: String = choice["kind"]
	bot[Mind.KEY]["last_decision"] = {"kind": "betrayal" if choice.get("betrayal", false) else kind,
		"target": choice.get("target", ""), "at": at}
	_apply(atlas, worlds, events, capital, choice, at)
	return kind == "expand"


static func options(atlas: Dictionary, worlds: Dictionary, capital: String, expansion: Dictionary, at: int) -> Array:
	var bot: Dictionary = atlas["kingdoms"][capital]
	var bank := Commerce.treasury(atlas, capital)
	var rank := Bots.rank(bot)
	var reserve: float = Diplomacy.BOT_SUBSIDY_RESERVE_PER_RANK * rank
	var food := clampf(-float(bot["balance"].get("vivres", 0.0)) / float(Bots.NEEDS["vivres"]), 0.0, 1.0)
	var cash := clampf(1.0 - bank / reserve, 0.0, 1.0)
	var room := clampf(1.0 - (Bots.lands_of(atlas, capital).size() - 1.0) / maxi(1, Bots.land_limit(bot)), 0.0, 1.0)
	var fear := Mind.mood(bot, "fear", at)
	var anger := Mind.mood(bot, "anger", at)
	var prosperity := Mind.mood(bot, "prosperity", at)
	var enemies := Diplomacy.enemies(atlas, capital, at)
	var needs := {"food": food, "cash": cash, "security": clampf(fear + 0.29 * enemies.size(), 0.0, 1.0),
		"room": room, "anger": anger, "prosperity": prosperity}
	var actions := [{"kind": "hold", "score": HOLD_SCORE + 3.0 * fear}]
	if not expansion.get("tile", "").is_empty():
		var own_need := food + room
		var aggression := Mind.trait_value(bot, "ambition")
		var essence := 6.0 if not expansion.get("essences", []).is_empty() else 0.0
		actions.append({"kind": "expand", "score": 35.0 + 8.0 * aggression + 7.0 * own_need + essence - 16.0 * needs["security"]})
	_commerce_options(actions, atlas, capital, bot, needs, at)
	_defense_options(actions, atlas, worlds, capital, bot, enemies, needs, at)
	_diplomatic_options(actions, atlas, worlds, capital, bot, needs, reserve, at)
	return actions


static func _commerce_options(actions: Array, atlas: Dictionary, capital: String, bot: Dictionary,
		needs: Dictionary, at: int) -> void:
	var held := Commerce.routes_of(atlas, capital)
	var routes: Dictionary = atlas.get(Commerce.KEY, {}).get("routes", {})
	var greed := Mind.trait_value(bot, "greed")
	var available := at >= int(bot[Mind.KEY]["cooldowns"].get("route", 0))
	if available and held.size() < Bots.market_level(bot):
		var player_route := held.any(func(id: String) -> bool: return atlas["seats"].has(Commerce.holder(atlas, routes[id]["market"])))
		for row: Dictionary in Commerce.route_options(atlas, capital, at):
			if not row["blocker"].is_empty():
				continue
			var partner: String = row["market_owner"]
			var gain := clampf(float(row["expected_per_hour"]), 0.0, 15.0)
			var trade := 8.0 if Bots.trades(bot) else -3.0
			var access := 4.0 if not player_route and atlas["seats"].has(partner) else 0.0
			var trust := Mind.relation(bot, partner, at)
			var score: float = 35.0 + gain * 0.7 + trade + access + 7.0 * needs["cash"] + 4.0 * greed + 8.0 * trust
			actions.append({"kind": "open", "target": row["market"], "score": score})
	if not available:
		return
	for id: String in held:
		var route: Dictionary = routes[id]
		if route.has("blockade_fight") or Diplomacy.opposed(atlas, capital, Commerce.holder(atlas, route["market"])):
			continue
		var trust := Mind.relation(bot, Commerce.holder(atlas, route["market"]), at)
		var losses := float(route["intercepted"]) / maxf(1.0, float(route["intercepted"]) + float(route["trips"]))
		var risk := float(Commerce.risk(atlas, capital, route["path"], at)["total"])
		if route.get("blocked", false) or maxf(losses, risk) > 0.20 or trust < -0.25:
			var score: float = 32.0 + 24.0 * maxf(losses, risk) - 16.0 * trust + 8.0 * float(route.get("blocked", false))
			actions.append({"kind": "close", "target": id, "score": score})


static func _defense_options(actions: Array, atlas: Dictionary, worlds: Dictionary, capital: String,
		bot: Dictionary, enemies: Dictionary, needs: Dictionary, at: int) -> void:
	var cooldowns: Dictionary = bot[Mind.KEY]["cooldowns"]
	var bank := Commerce.treasury(atlas, capital)
	var prudence := Mind.trait_value(bot, "prudence")
	var stance := int(bot.get(Bots.GARRISON_STANCE, 0))
	if at >= int(cooldowns.get("army", 0)):
		if stance < 1 and Bots.rank(bot) >= Bots.HUMAN_THREAT_ACADEMY and needs["security"] >= 0.25:
			var next := bot.duplicate()
			next[Bots.GARRISON_STANCE] = stance + 1
			var guards := maxi(0, Bots.army_size(Bots.garrison_for(next)) - Bots.army_size(Bots.garrison(bot)))
			var cost := guards * Bots.lands_of(atlas, capital).size() * RECRUIT_ECUS_PER_GUARD
			if cost > 0 and bank >= cost:
				var score: float = 34.0 + 28.0 * needs["security"] + 7.0 * prudence - 13.0 * cost / maxf(bank, 1.0)
				actions.append({"kind": "recruit", "cost": cost, "score": score})
		if stance > -1 and needs["security"] < 0.27 and (stance > 0 or needs["cash"] > 0.8):
			var score: float = 32.0 + 18.0 * needs["cash"] + 6.0 * Mind.trait_value(bot, "greed") - 9.0 * prudence
			actions.append({"kind": "demobilize", "score": score})
	var posts := Blockades.rows(atlas)
	var held := posts.keys().filter(func(cell: String) -> bool: return posts[cell]["army"]["owner"] == capital)
	for cell: String in held:
		if not posts[cell].has("fight") and (enemies.is_empty() or bank < Blockades.DAILY_ECUS):
			actions.append({"kind": "lift", "target": cell, "score": 69.0})
	if not held.is_empty() or enemies.is_empty() or at < int(bot.get("blockade_again_at", 0)) \
			or bank < Blockades.BOT_BUILD_ECUS + Blockades.DAILY_ECUS or WarMap.bot_blockade_guards(bot) < ArmyUnits.COMPANY:
		return
	if Bots.is_raider(bot):
		for enemy: String in enemies:
			if Diplomacy.protected_player(worlds, enemy):
				return
	var post := WarMap.bot_blockade_site(atlas, capital, enemies, at)
	if not post.is_empty():
		var score: float = 30.0 + minf(18.0, 2.8 * post["value"]) + 13.0 * needs["security"] + 8.0 * needs["anger"] - 10.0 * needs["cash"]
		actions.append({"kind": "blockade", "target": post["cell"], "score": score})


static func _diplomatic_options(actions: Array, atlas: Dictionary, worlds: Dictionary, capital: String,
		bot: Dictionary, needs: Dictionary, reserve: float, at: int) -> void:
	var nations: Array = atlas["kingdoms"].keys() + atlas["seats"].keys()
	nations.sort()
	var cooldowns: Dictionary = bot[Mind.KEY]["cooldowns"]
	var bank := Commerce.treasury(atlas, capital)
	var ambition := Mind.trait_value(bot, "ambition")
	var loyalty := Mind.trait_value(bot, "loyalty")
	var grudge := Mind.trait_value(bot, "grudge")
	var human := Bots.is_raider(bot)
	var map_tiles: Dictionary
	for nation: String in nations:
		if nation == capital:
			continue
		var trust := Mind.relation(bot, nation, at)
		var force := _strength_ratio(atlas, worlds, capital, nation)
		if Diplomacy.opposed(atlas, capital, nation):
			if Diplomacy.plan_of(atlas, capital).get("seat") != nation:
				var score: float = 34.0 + 18.0 * needs["security"] + 8.0 * needs["cash"] \
					+ 9.0 * trust + 8.0 * (1.0 - force) - 7.0 * grudge * needs["anger"]
				if Diplomacy.bot_wants_peace(atlas, capital, nation, at):
					score += 14.0
				if not Diplomacy.offer_from(atlas, capital, nation).is_empty():
					actions.append({"kind": "accept", "target": nation, "score": score + 13.0})
				if Diplomacy.offer_to(atlas, capital, nation).is_empty():
					var war: Dictionary = Diplomacy.world_wars(atlas)[Diplomacy.war_between(atlas, capital, nation)]
					if not war["offers"].has(capital):
						actions.append({"kind": "peace", "target": nation, "score": score})
			if human and worlds.has(nation) and Diplomacy.at_war(atlas, capital, nation, at) \
					and at >= int(bot.get("raid_again_at", 0)) and Diplomacy.plan_of(atlas, capital).is_empty() \
					and Bots.spared_reason(atlas, worlds, nation, at).is_empty():
				if map_tiles.is_empty():
					map_tiles = WarMap._battlefield(atlas)
				var raid := WarMap.bot_raid_target(atlas, worlds, capital, nation, map_tiles)
				if float(raid.get("danger", 0.0)) >= Bots.RAID_MIN_THREAT:
					actions.append({"kind": "raid", "target": nation, "score": 40.0 + 17.0 * ambition + 12.0 * force - 14.0 * trust})
			continue
		if at >= int(cooldowns.get("relief", 0)):
			var allied := nation in Diplomacy.camp_allies(atlas, capital)
			if bank >= reserve + Diplomacy.BOT_SUBSIDY_AMOUNT and (trust >= SUBSIDY_MIN_TRUST or allied):
				var urgency := 0.0
				if worlds.has(nation):
					var world = worlds[nation]
					if world.resources["ecus"] + Diplomacy.BOT_SUBSIDY_AMOUNT <= world.storage_capacity("ecus"):
						urgency = 1.0 - float(world.resources["ecus"]) / world.storage_capacity("ecus")
				elif Commerce.treasury(atlas, nation) < reserve:
					urgency = 0.6
				if urgency > 0.0:
					actions.append({"kind": "gift", "target": nation,
						"score": 28.0 + 22.0 * trust + 12.0 * loyalty + 12.0 * urgency + 5.0 * needs["prosperity"]})
			elif worlds.has(nation) and needs["cash"] > 0.6 and trust >= SUBSIDY_MIN_TRUST:
				actions.append({"kind": "request", "target": nation, "score": 25.0 + 18.0 * needs["cash"] + 12.0 * trust})
		_war_option(actions, atlas, worlds, capital, nation, bot, needs, trust, at)


static func _war_option(actions: Array, atlas: Dictionary, worlds: Dictionary, capital: String,
		nation: String, bot: Dictionary, needs: Dictionary, trust: float, at: int) -> void:
	if not Diplomacy.bot_declare_blocker(atlas, capital, nation, at).is_empty():
		return
	var foes := Diplomacy.declaration_foes(atlas, nation)
	var human := Bots.is_raider(bot)
	var betrayal := false
	for foe: String in foes:
		if human and Diplomacy.protected_player(worlds, foe):
			return
		betrayal = betrayal or Diplomacy.former_ally(atlas, capital, foe)
	var loyalty := Mind.trait_value(bot, "loyalty")
	if betrayal and (loyalty > BETRAYAL_LOYALTY_MAX or trust > 0.2):
		return
	var war_id := Diplomacy._joined_war(atlas, nation)
	var ambition := Mind.trait_value(bot, "ambition")
	var prudence := Mind.trait_value(bot, "prudence")
	var force := _strength_ratio(atlas, worlds, capital, nation)
	var score: float = 36.0 + 23.0 * ambition + 14.0 * force - 22.0 * trust - 10.0 * prudence \
		+ 10.0 * needs["anger"] * Mind.trait_value(bot, "grudge") - 13.0 * needs["cash"] - 12.0 * needs["security"]
	if not war_id.is_empty():
		var war: Dictionary = Diplomacy.world_wars(atlas)[war_id]
		var allies := Diplomacy.side_of(war, Diplomacy.other_side(war["members"][nation]["side"]))
		var friendship := 0.0
		for ally: String in allies:
			friendship = maxf(friendship, Mind.relation(bot, ally, at))
		if friendship < SUBSIDY_MIN_TRUST and not (betrayal and force >= 0.6):
			return
		if not human and war["members"][nation]["side"] != "a":
			return
		score += 16.0 * friendship * loyalty + 3.0 * (allies.size() - foes.size())
		actions.append({"kind": "join", "target": nation, "score": score, "betrayal": betrayal})
		return
	if not human or at < int(bot.get("raid_again_at", 0)):
		return
	var raid := false
	if worlds.has(nation):
		if not Bots.spared_reason(atlas, worlds, nation, at).is_empty():
			return
		raid = float(WarMap.bot_raid_target(atlas, worlds, capital, nation, WarMap._battlefield(atlas)).get("danger", 0.0)) >= Bots.RAID_MIN_THREAT
		if not raid:
			return
	else:
		var distance := Map.distance(Map.coordinates(capital), Map.coordinates(nation))
		if trust > HOSTILITY_FOR_WAR or distance > DIPLOMACY_REACH:
			return
	actions.append({"kind": "declare", "target": nation, "score": score, "raid": raid, "betrayal": betrayal})


static func _strength_ratio(atlas: Dictionary, worlds: Dictionary, capital: String, foe: String) -> float:
	var own := Bots.army_size(Bots.garrison(atlas["kingdoms"][capital]))
	var other := 0
	if worlds.has(foe):
		other = worlds[foe].soldiers()
	elif atlas["kingdoms"].has(foe):
		other = Bots.army_size(Bots.garrison(atlas["kingdoms"][foe]))
	return float(own) / maxf(1, own + other)


static func _apply(atlas: Dictionary, worlds: Dictionary, events: Dictionary, capital: String,
		choice: Dictionary, at: int) -> void:
	var target: String = choice.get("target", "")
	var bot: Dictionary = atlas["kingdoms"][capital]
	var cooldowns: Dictionary = bot[Mind.KEY]["cooldowns"]
	match choice["kind"]:
		"open", "close":
			if choice["kind"] == "open":
				Commerce.open_bot_route(atlas, capital, target, at)
			else:
				Commerce.close_bot_route(atlas, target, at)
			cooldowns["route"] = at + ROUTE_CHANGE_DAYS * Bots.DAY
		"declare", "join":
			if Diplomacy.declare(atlas, capital, target, at)["ok"]:
				Diplomacy.record_bot_declaration(atlas, worlds, capital, target, at, events)
				if choice.get("raid", false):
					WarMap.prepare_bot_raid(atlas, worlds, capital, target, at, events)
		"raid":
			WarMap.prepare_bot_raid(atlas, worlds, capital, target, at, events)
		"peace":
			if Diplomacy.propose_peace(atlas, capital, target, at)["ok"]:
				Diplomacy.speak(atlas, worlds, capital, target, "peace", at, events)
		"accept":
			if Diplomacy.accept_peace(atlas, capital, target, at)["ok"]:
				Diplomacy.record_separate_peace(atlas, worlds, target, capital, at, events)
		"gift":
			if Diplomacy.donate(atlas, worlds, capital, target, Diplomacy.BOT_SUBSIDY_AMOUNT, at, events)["ok"]:
				cooldowns["relief"] = at + RELIEF_DAYS * Bots.DAY
		"request":
			Diplomacy.speak(atlas, worlds, capital, target, "request", at, events)
			cooldowns["relief"] = at + RELIEF_DAYS * Bots.DAY
		"recruit", "demobilize":
			if Blockades.pay(atlas, worlds, capital, int(choice.get("cost", 0))):
				bot[Bots.GARRISON_STANCE] = int(bot.get(Bots.GARRISON_STANCE, 0)) + (1 if choice["kind"] == "recruit" else -1)
				bot[Bots.GARRISON_KEY] = Bots.garrison_for(bot)
				cooldowns["army"] = at + MOBILIZATION_DAYS * Bots.DAY
		"blockade":
			WarMap.post_bot_blockade(atlas, worlds, capital, target, at)
		"lift":
			Blockades.remove(atlas, worlds, target, at, events)
