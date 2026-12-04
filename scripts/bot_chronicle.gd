extends RefCounted
## Journal des évolutions des royaumes pendant l’avance du monde.
const World = preload("res://scripts/world.gd")
const Actions = preload("res://scripts/city_actions.gd")
const HexMap = preload("res://scripts/territory_map.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const BOT_EVENT := "royaumes"

static func advance(atlas: Dictionary, worlds: Dictionary, timestamp: int) -> Dictionary:
	var boundary := Bots.next_tick(atlas)
	if boundary > timestamp:
		return Actions.advance_map(worlds, timestamp, atlas)
	var initial := {}
	var reports := {}
	for seat: String in worlds:
		initial[seat] = worlds[seat].resources.duplicate()
		reports[seat] = {"seconds": 0, "gains": {}, "finished": [], "rivals": []}
	var reference: World = worlds.values()[0]
	# Observe each bot turn while the shared clock advances the seats, wars and markets.
	while true:
		var before := {"kingdoms": atlas["kingdoms"].duplicate(true), "bot_tiles": atlas["bot_tiles"].duplicate(),
		"tiles": atlas["tiles"].duplicate(), "bots_at": atlas["bots_at"]}
		var steps := Actions.advance_map(worlds, boundary, atlas)
		var events := _changes(before, atlas, reference)
		for seat: String in worlds:
			var report: Dictionary = reports[seat]
			var step: Dictionary = steps[seat]
			report["seconds"] += step["seconds"]
			report["finished"].append_array(step["finished"])
			report["rivals"].append_array(step["rivals"])
			for event: Dictionary in events:
				report["finished"].append(worlds[seat].record(BOT_EVENT, event["title"], event["detail"], event["at"]))
		if boundary == timestamp:
			break
		var next := Bots.next_tick(atlas)
		boundary = mini(next, timestamp) if next > boundary else timestamp
	for seat: String in worlds:
		var report: Dictionary = reports[seat]
		var world: World = worlds[seat]
		for resource: String in world.resources:
			report["gains"][resource] = maxi(0, floori(world.resources[resource] + 0.000001)
				- floori(initial[seat][resource] + 0.000001))
		report["finished"].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])
	return reports

static func _changes(before: Dictionary, atlas: Dictionary, world: World) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var at := int(atlas["bots_at"])
	if at <= int(before["bots_at"]):
		return events
	var expansion := {}
	var geography := HexMap.profile_of(atlas)
	var essences := HexMap.essence_deposits(geography)
	for tile: String in atlas["bot_tiles"]:
		var capital: String = atlas["bot_tiles"][tile]
		if before["bot_tiles"].get(tile) == capital or before["tiles"].has(tile):
			continue
		var name: String = atlas["kingdoms"][capital]["name"]
		if essences.has(tile):
			var essence := world.resource_name(essences[tile]["resource"])
			events.append(_event(name + " prend une essence", "%s à %s." % [essence, HexMap.title(tile, geography)], at))
		else:
			if not expansion.has(capital):
				expansion[capital] = []
			expansion[capital].append(tile)
	if expansion.size() > 1:
		var names := PackedStringArray()
		for capital: String in expansion:
			names.append(atlas["kingdoms"][capital]["name"])
		events.append(_event("Les cités s’étendent", ", ".join(names) + ".", at))
	elif expansion.size() == 1:
		var capital: String = expansion.keys()[0]
		var lands: Array = expansion[capital]
		var name: String = atlas["kingdoms"][capital]["name"]
		var detail := "Rattache %s." % HexMap.title(lands[0], geography) if lands.size() == 1 else "Rattache %s terres." % lands.size()
		events.append(_event(name + " s’étend", detail, at))
	for capital: String in atlas["kingdoms"]:
		var bot: Dictionary = atlas["kingdoms"][capital]
		var former: Dictionary = before["kingdoms"][capital]
		var name: String = bot["name"]
		if bot["specialty"] != former["specialty"]:
			var specialty := world.resource_name(bot["specialty"])
			events.append(_event(name + " se spécialise", "Nouvelle spécialité · %s." % specialty, at))
		var grievances: Dictionary = bot["grievances"]
		for tile: String in grievances:
			var rival: String = grievances[tile]["against"]
			if not essences.has(tile) or former["grievances"].get(tile, {}).get("against") == rival:
				continue
			var essence := world.resource_name(essences[tile]["resource"])
			var holder: String = atlas["kingdoms"].get(rival, {}).get("name", HexMap.title(rival, geography))
			var detail := "Convoite « %s » à %s, sur les terres de %s." % [essence, HexMap.title(tile, geography), holder]
			events.append(_event(name + " conteste un gisement", detail, int(grievances[tile]["at"])))
	return events

static func _event(title: String, detail: String, at: int) -> Dictionary:
	return {"title": title, "detail": detail, "at": at}
