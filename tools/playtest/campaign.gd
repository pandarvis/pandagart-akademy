extends RefCounted
## Carte v2 · lot 6 — relevés du protocole J1 → J45 pendant une simulation.
##
## Les relevés se limitent à lire l’état de jeu : stocks et production par matière,
## terres tenues et instables, filons, premières dates, cités du jeu, contacts et raids.

const World = preload("res://scripts/world.gd")
const Map = preload("res://scripts/territory_map.gd")
const Territory = preload("res://scripts/territory.gd")
const Influence = preload("res://scripts/territory_influence.gd")
const Strategy = preload("res://scripts/strategy.gd")
const AbsenceTracker = preload("res://scripts/absence_tracker.gd")
const AbsenceReport = preload("res://scripts/absence_report.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const Commerce = preload("res://scripts/commerce.gd")
const DAY := 86_400
const CHECKPOINTS := [1, 7, 14, 30, 45]
const ESSENCES := ["ambre_de_lisiere", "givre_de_scories", "foudre_de_veine"]
const EXPLOITATIONS := ["ferme", "scierie", "carriere"]


static func create(atlas: Dictionary, seats: Array) -> Dictionary:
	var notes := {"geography": Map.profile_of(atlas), "checkpoints": {}, "firsts": {}, "first_contact": {},
		"raids": [], "seen_wars": {}, "absences": [], "reloads": [], "initial_tiles": {}}
	for seat: String in seats:
		notes["firsts"][seat] = {}
		notes["initial_tiles"][seat] = _seat_tiles(atlas, seat).size()
	return notes


## Premières dates, contacts et raids, à chaque pas de la simulation.
static func observe(notes: Dictionary, worlds: Dictionary, atlas: Dictionary, seconds: int, probe: bool) -> void:
	var day := float(seconds) / DAY
	var essences := Map.essence_deposits(Map.profile_of(atlas))
	var owned := {}
	for seat: String in worlds:
		var city: World = worlds[seat]
		var firsts: Dictionary = notes["firsts"][seat]
		var tiles := _seat_tiles(atlas, seat)
		for id: String in tiles:
			owned[id] = seat
		if tiles.size() > int(notes["initial_tiles"][seat]):
			_first(firsts, "rattachement", day)
		var capital: String = atlas["seats"][seat]["capital"]
		var start_farm: String = Map.capitals(Map.profile_of(atlas)).get(seat, ["", "", ""])[2]
		var assignments := city.worker_assignments()
		for id: String in tiles:
			var plot: Dictionary = atlas["tiles"][id]
			if plot["building"] in EXPLOITATIONS and int(plot["level"]) > 0 and id != start_farm and id != capital:
				_first(firsts, plot["building"], day)
			if essences.has(id):
				_first(firsts, "filon", day)
				if int(assignments.get(id, 0)) > 0:
					_first(firsts, "filon_exploite", day)
					_first(firsts, "filon_" + str(essences[id]["resource"]), day)
		for id: String in atlas["cities"]:
			if id != capital and atlas["cities"][id]["seat"] == seat:
				_first(firsts, "bourg", day)
		var camp := Strategy.pillagers(city)
		if not camp.is_empty():
			_first(firsts, "pillards", day)
			if camp.get("status") != "threat":
				_first(firsts, "pillards_partis", day)
		if probe:
			var rates := city.production_rates(true)
			for good: String in city.resources:
				if float(rates.get(good, 0.0)) > 0.000001:
					_first(firsts, "production_" + good, day)
	for capital: String in atlas["kingdoms"]:
		var name: String = atlas["kingdoms"][capital]["name"]
		var lands: Array = [capital]
		lands.append_array(Influence.bot_lands(atlas, capital))
		for id: String in lands:
			for offset: Vector2i in Map.NEIGHBORS:
				var seat: String = owned.get(Map.key(Map.coordinates(id) + offset), "")
				var key := "%s/%s" % [name, seat]
				if not seat.is_empty() and not notes["first_contact"].has(key):
					notes["first_contact"][key] = {"bot": name, "seat": seat, "day": day}
	var wars: Dictionary = atlas.get("wars", {})
	for id: String in wars:
		if notes["seen_wars"].has(id):
			continue
		notes["seen_wars"][id] = true
		var campaign: Dictionary = wars[id]
		var lead: String = str(campaign.get("lead", ""))
		if atlas["kingdoms"].has(lead):
			notes["raids"].append({"day": day, "bot": atlas["kingdoms"][lead]["name"],
				"target": campaign["target"], "seat": str(campaign.get("enemy", ""))})


## Relevé complet d’un jour du protocole, par siège et par matière, et des cités du jeu.
static func checkpoint(notes: Dictionary, worlds: Dictionary, atlas: Dictionary, day: int) -> void:
	var profile := Map.profile_of(atlas)
	var essences := Map.essence_deposits(profile)
	var row := {"seats": {}, "bots": {}}
	for seat: String in worlds:
		var city: World = worlds[seat]
		var influence := Influence.report(atlas, seat, city.population, city.building_level("academie"))
		var unstable := 0
		var filons := []
		var deposit_workers := 0
		var assignments := city.worker_assignments()
		for id: String in _seat_tiles(atlas, seat):
			if Influence.is_unstable(atlas["tiles"][id]):
				unstable += 1
			if essences.has(id):
				filons.append(essences[id]["resource"])
		for id: String in assignments:
			if ":" in id:
				deposit_workers += int(assignments[id])
		var bourgs := 0
		for id: String in atlas["cities"]:
			if atlas["cities"][id]["seat"] == seat and id != atlas["seats"][seat]["capital"]:
				bourgs += 1
		row["seats"][seat] = {"academie": city.building_level("academie"), "population": city.population,
			"stocks": city.resources.duplicate(), "production": city.production_rates(true),
			"lands": influence["used"], "capacity": influence["capacity"], "unstable": unstable,
			"filons": filons, "deposit_workers": deposit_workers, "bourgs": bourgs}
	for capital: String in atlas["kingdoms"]:
		var bot: Dictionary = atlas["kingdoms"][capital]
		var lands := Influence.bot_lands(atlas, capital)
		var held := []
		for id: String in lands:
			if essences.has(id):
				held.append(essences[id]["resource"])
		# Distance entre les terres de la cité et la case de joueur la plus proche (1 : frontière commune).
		var nearest := -1
		for id: String in Bots.lands_of(atlas, capital):
			for plot: String in atlas["tiles"]:
				var steps := Map.distance(Map.coordinates(id), Map.coordinates(plot))
				if nearest < 0 or steps < nearest:
					nearest = steps
		var routes := Commerce.routes_of(atlas, capital)
		var to_players := routes.filter(func(id: String) -> bool:
			return atlas["seats"].has(Commerce.holder(atlas, atlas[Commerce.KEY]["routes"][id]["market"]))).size()
		row["bots"][bot["name"]] = {"lands": lands.size(), "essences": held,
			"unstable": bot.get("unstable", {}).size(), "population": int(bot.get("population", 0)),
			"specialty": str(bot.get("specialty", "")), "faction": str(bot.get("faction", "")),
			"rank": Bots.rank(bot), "market": Bots.market_level(bot), "routes": routes.size(),
			"routes_to_players": to_players, "treasury": Commerce.treasury(atlas, capital),
			"garrison": Bots.army_size(Bots.garrison(bot)), "threat": Bots.threat(bot, {}, 0), "nearest_seat": nearest}
	notes["checkpoints"][str(day)] = row


## Début d’absence d’un siège : instantané du bilan de retour, comme le client.
static func absence_start(world: World, atlas: Dictionary, seat: String) -> Dictionary:
	return AbsenceTracker.snapshot(world, atlas, seat, [], {}, true, [])


## Retour du siège : bilan d’absence construit par le jeu, résumé pour le journal.
static func absence_end(notes: Dictionary, world: World, atlas: Dictionary, seat: String, before: Dictionary,
		finished: Array, from: int, to: int) -> void:
	var after := AbsenceTracker.snapshot(world, atlas, seat, [], {}, true, [])
	var report := AbsenceReport.build(before, after, to - from, finished)
	var sections := []
	for section: Dictionary in report.get("sections", []):
		var titles := []
		for row: Dictionary in section["rows"]:
			titles.append(row["title"])
		sections.append({"title": section["title"], "rows": titles.size(), "examples": titles.slice(0, 3)})
	notes["absences"].append({"seat": seat, "from_day": float(from) / DAY, "to_day": float(to) / DAY,
		"sections": sections, "recommendation": report.get("recommendation", {}).get("label", ""),
		"gains": report.get("gains", {}), "losses": report.get("losses", {}), "empty": report.is_empty()})


static func _first(firsts: Dictionary, key: String, day: float) -> void:
	if not firsts.has(key):
		firsts[key] = day


static func _seat_tiles(atlas: Dictionary, seat: String) -> Array[String]:
	var result: Array[String] = []
	for id: String in atlas["tiles"]:
		if atlas["cities"].get(atlas["tiles"][id]["city"], {}).get("seat") == seat:
			result.append(id)
	return result
