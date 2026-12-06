extends RefCounted
## Carte v2 · lot 6 — mesures statiques comparées entre les deux géographies.
##
## Rien ici ne modifie une règle : chaque valeur est lue dans les fonctions du jeu
## (Territory, WarMarch, WarMap, Bots, FirstSteps, Influence) sur une carte neuve
## à deux sièges. Les écarts sont consignés dans docs/equilibrage.md (carte v2).

const Map = preload("res://scripts/territory_map.gd")
const Territory = preload("res://scripts/territory.gd")
const Influence = preload("res://scripts/territory_influence.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const March = preload("res://scripts/war_march.gd")
const WarMap = preload("res://scripts/war_map.gd")
const FirstSteps = preload("res://scripts/first_steps.gd")
const World = preload("res://scripts/world.gd")
const Session = preload("res://scripts/valley_session.gd")

const START := 1_800_000_000
const DAY := 86_400
const CHECKPOINTS := [1, 7, 14, 30, 45]
const ESSENCES := ["ambre_de_lisiere", "givre_de_scories", "foudre_de_veine"]
## Académie II : le premier rattachement suit l’arrivée des pillards (premières minutes).
const CLAIM_ACADEMY := 2
## Les cités du jeu suivent l’Académie des sièges (bot_cities.gd) : la projection les suppose à
## l’Académie V, le rythme des robots du protocole dès J13.
const BOT_PACE_ACADEMY := 5


static func audit(geography: String) -> Dictionary:
	var atlas := Territory.new_map(START, true, geography)
	var result := {"geography": geography, "seats": {}, "bots": {}}
	var capitals := {}
	for seat: String in ["1", "2"]:
		capitals[seat] = atlas["seats"][seat]["capital"]
	for seat: String in ["1", "2"]:
		var other := "2" if seat == "1" else "1"
		result["seats"][seat] = {
			"capital": capitals[seat],
			"name": atlas["cities"][capitals[seat]]["name"],
			"caravan": caravan(capitals[seat], capitals[other]),
			"claims": claims(atlas, seat),
			"basin": basin(atlas, seat, geography),
			"ordinary": ordinary(atlas, seat, geography),
			"march_to_other": march(atlas, seat, capitals[other]),
			"marches_to_bots": bot_marches(atlas, seat),
			"pillagers": pillagers(atlas, seat, geography),
			"influence": Influence.report(atlas, seat, World.STARTING_POPULATION, 1),
		}
	result["bots"] = bot_expansion(atlas, CHECKPOINTS.back())
	return result


## Caravane entre joueurs : aller 68 s + 9 s par case. Le surplus refusé revient
## sans délai dans la réserve de l’expéditrice ; rien n’empêche l’envoi suivant.
static func caravan(origin: String, destination: String) -> Dictionary:
	var cells := Map.distance(Map.coordinates(origin), Map.coordinates(destination))
	return {"distance": cells,
		"outbound_seconds": Session.CARAVAN_BASE_SECONDS + cells * Session.CARAVAN_SECONDS_PER_HEX,
		"return_seconds": 0}


## Effort et durée du premier rattachement autour de la capitale (premier anneau
## terrestre libre), à l’Académie II et avec la population de départ.
static func claims(atlas: Dictionary, seat: String) -> Dictionary:
	var data := Territory.seat_view(atlas, seat, false)
	var capital: String = data["capital"]
	var world := World.new(START)
	var rows := []
	for step: Vector2i in Map.NEIGHBORS:
		var id := Map.key(Map.coordinates(capital) + step)
		if Territory.claim_sources_in(data, id).is_empty():
			continue
		var effort := Territory.claim_effort(id, capital, Map.profile_of(atlas))
		var pace := Territory.pressure(world, capital, id, CLAIM_ACADEMY, data)
		rows.append({"tile": id, "effort": effort, "pressure": pace, "seconds": ceili(effort / pace)})
	return {"ring": rows, "effort": _stats(rows.map(func(row: Dictionary) -> float: return row["effort"])),
		"seconds": _stats(rows.map(func(row: Dictionary) -> float: return float(row["seconds"])))}


## Sites du bassin de départ : le repaire et le filon de chaque essence le plus
## proches par voie terrestre, avec l’effort de rattachement de la case visée.
static func basin(atlas: Dictionary, seat: String, geography: String) -> Dictionary:
	var capital: String = atlas["seats"][seat]["capital"]
	var steps := land_steps(capital, geography)
	var rows := {}
	var targets := {"repaire": Map.raid_sites(geography)}
	var sites := Map.essence_sites(geography)
	for essence: String in ESSENCES:
		targets[essence] = sites.get(essence, [])
	for kind: String in targets:
		var best := ""
		for id: String in targets[kind]:
			if steps.has(id) and (best.is_empty() or steps[id] < steps[best]):
				best = id
		if best.is_empty():
			rows[kind] = {}
			continue
		var data := Territory.seat_view(atlas, seat, false)
		var world := World.new(START)
		var empty_march := march(atlas, seat, best)
		rows[kind] = {"tile": best, "title": Map.title(best, geography), "steps": steps[best],
			"effort": Territory.claim_effort(best, capital, geography),
			"claim_hours_alone": Territory.claim_effort(best, capital, geography) / Territory.pressure(world, capital, best, CLAIM_ACADEMY, data) / 3600.0,
			"march_hours": empty_march.get("hours", -1.0),
			"closest_capital": _closest_capital(atlas, best) == capital}
	return rows


## Gisements ordinaires (hors essences) : pas terrestres jusqu’au plus proche de chaque
## matière et nombre de gisements à trois pas ou moins, hors cases déjà tenues.
static func ordinary(atlas: Dictionary, seat: String, geography: String) -> Dictionary:
	var capital: String = atlas["seats"][seat]["capital"]
	var steps := land_steps(capital, geography)
	var essences := Map.essence_deposits(geography)
	var rows := {}
	for id: String in steps:
		if id == capital or essences.has(id) or atlas["kingdoms"].has(id) or int(steps[id]) > 12:
			continue
		var good: String = Map.deposit(id, geography).get("resource", "")
		if good.is_empty():
			continue
		var row: Dictionary = rows.get(good, {"steps": 99, "tile": "", "near": 0})
		if int(steps[id]) < int(row["steps"]):
			row["steps"] = steps[id]
			row["tile"] = id
		if int(steps[id]) <= 3 and not atlas["tiles"].has(id):
			row["near"] = int(row["near"]) + 1
		rows[good] = row
	return rows


## Plus court trajet d’armée (règles de WarMap._trip) jusqu’à une case, avec et sans
## fortin autour de la cible (multiplicateur ×4 sur les entrées défendues).
static func march(atlas: Dictionary, seat: String, target: String) -> Dictionary:
	var tiles := WarMap._battlefield(atlas)
	var origin: String = atlas["seats"][seat]["capital"]
	var plain := _path(atlas, tiles, seat, origin, target, false)
	var fortified := _path(atlas, tiles, seat, origin, target, true)
	if plain.is_empty():
		return {}
	return {"target": target, "steps": plain["steps"], "hours": plain["hours"], "water_detour": plain["detour"],
		"fortified_hours": fortified.get("hours", -1.0)}


static func bot_marches(atlas: Dictionary, seat: String) -> Dictionary:
	var rows := {}
	for capital: String in atlas["kingdoms"]:
		rows[atlas["kingdoms"][capital]["name"]] = march(atlas, seat, capital)
	return rows


static func pillagers(atlas: Dictionary, seat: String, geography: String) -> Dictionary:
	var tile := FirstSteps.pillagers_tile(atlas, seat)
	if tile.is_empty():
		return {}
	var capital: String = atlas["seats"][seat]["capital"]
	return {"tile": tile, "title": Map.title(tile, geography), "terrain": Map.terrain(Map.coordinates(tile), geography),
		"effort": Territory.estimated_claim_effort(Territory.seat_view(atlas, seat, false), tile),
		"distance_from_origin": Map.distance(Map.coordinates(tile)),
		"next_to_bot": _next_to(atlas, tile, atlas["kingdoms"].keys()),
		"capital": capital}


## Expansion des six cités seules sur la carte neuve, sièges à l’Académie BOT_PACE_ACADEMY : terres,
## essences, premier contact avec les terres de départ d’un siège et essences convoitées mais restées libres.
static func bot_expansion(atlas_in: Dictionary, days: int) -> Dictionary:
	var atlas: Dictionary = atlas_in.duplicate(true)
	var levels := {}
	for seat: String in atlas["seats"]:
		levels[seat] = BOT_PACE_ACADEMY
	atlas[Bots.PACE_KEY] = {"academy": levels, "raided": {}}
	var profile := Map.profile_of(atlas)
	var essences := Map.essence_deposits(profile)
	var result := {"checkpoints": {}, "first_contact": {}, "coveted_free": {}}
	for day in range(1, days + 1):
		Bots.advance(atlas, START + day * DAY)
		for capital: String in atlas["kingdoms"]:
			var name: String = atlas["kingdoms"][capital]["name"]
			if result["first_contact"].has(name):
				continue
			for seat: String in atlas["seats"]:
				if _touches_seat(atlas, capital, seat):
					result["first_contact"][name] = {"day": day, "seat": seat}
					break
		if day in CHECKPOINTS:
			var rows := {}
			for capital: String in atlas["kingdoms"]:
				var lands := Influence.bot_lands(atlas, capital)
				var held := lands.filter(func(id: String) -> bool: return essences.has(id))
				rows[atlas["kingdoms"][capital]["name"]] = {"lands": lands.size(), "essences": held.size(),
					"essence_kinds": held.map(func(id: String) -> String: return essences[id]["resource"])}
			result["checkpoints"][day] = rows
	for capital: String in atlas["kingdoms"]:
		var free := []
		for id: String in essences:
			if Map.distance(Map.coordinates(id), Map.coordinates(capital)) <= Bots.ESSENCE_RADIUS \
					and not atlas["bot_tiles"].has(id) and not atlas["tiles"].has(id):
				free.append(id)
		result["coveted_free"][atlas["kingdoms"][capital]["name"]] = free
	return result


## Nombre de pas terrestres (six voisins, eau exclue) depuis une case, sur le terrain
## de la géographie donnée (celle de l’affichage sans profil).
static func land_steps(origin: String, geography := "") -> Dictionary:
	var steps := {origin: 0}
	var queue := [origin]
	var index := 0
	while index < queue.size():
		var id: String = queue[index]
		index += 1
		for offset: Vector2i in Map.NEIGHBORS:
			var cell := Map.coordinates(id) + offset
			var next := Map.key(cell)
			if steps.has(next) or not Map.valid(next) or Map.terrain(cell, geography) == "eau":
				continue
			steps[next] = steps[id] + 1
			queue.append(next)
	return steps


static func _path(atlas: Dictionary, tiles: Dictionary, seat: String, origin: String, target: String,
		fortified: bool) -> Dictionary:
	var guarded := {}
	if fortified:
		guarded[target] = true
		for id: String in March.neighbors(target):
			guarded[id] = true
	var cost := func(id: String) -> int:
		var owner: String = tiles.get(id, {}).get("owner", "")
		if id != origin and id != target and not WarMap._allows_passage(atlas, seat, owner):
			return 0
		var seconds := March.tile_seconds(tiles, id, Map.terrain(Map.coordinates(id), Map.profile_of(atlas)))
		return seconds * (March.DEFENDED_MULTIPLIER if guarded.has(id) and seconds > 0 else 1)
	var path := March.find_path(origin, target, cost)
	if path.is_empty():
		return {}
	var total := 0
	for id: String in path.slice(1):
		total += int(cost.call(id))
	var direct := Map.distance(Map.coordinates(origin), Map.coordinates(target))
	return {"steps": path.size() - 1, "hours": total / 3600.0, "detour": path.size() - 1 - direct}


static func _closest_capital(atlas: Dictionary, id: String) -> String:
	var best := ""
	var distance := 999
	var capitals: Array = atlas["kingdoms"].keys()
	for seat: Dictionary in atlas["seats"].values():
		capitals.append(seat["capital"])
	for capital: String in capitals:
		var range_to := Map.distance(Map.coordinates(id), Map.coordinates(capital))
		if range_to < distance:
			best = capital
			distance = range_to
	return best


static func _next_to(atlas: Dictionary, id: String, cells: Array) -> bool:
	for offset: Vector2i in Map.NEIGHBORS:
		if Map.key(Map.coordinates(id) + offset) in cells:
			return true
	return false


static func _touches_seat(atlas: Dictionary, capital: String, seat: String) -> bool:
	var mine := []
	for id: String in atlas["tiles"]:
		if atlas["cities"][atlas["tiles"][id]["city"]]["seat"] == seat:
			mine.append(id)
	var lands: Array = [capital]
	lands.append_array(Influence.bot_lands(atlas, capital))
	for id: String in lands:
		if _next_to(atlas, id, mine):
			return true
	return false


static func _stats(values: Array) -> Dictionary:
	if values.is_empty():
		return {}
	var sorted := values.duplicate()
	sorted.sort()
	var middle: float = sorted[sorted.size() / 2] if sorted.size() % 2 == 1 \
		else (float(sorted[sorted.size() / 2 - 1]) + float(sorted[sorted.size() / 2])) / 2.0
	return {"min": float(sorted.front()), "median": middle, "max": float(sorted.back())}
