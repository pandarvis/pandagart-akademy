extends RefCounted
## Routes commerciales permanentes (règles validées par Kévin le 2026-12-06).
##
## - Un marché est un bâtiment : sur une case tenue (bâtiment de case « marche », territory.gd), dans la
##   capitale (Marché des Halles, famille « marché » de la cité, world.gd) ou au cœur d’une cité bot.
## - Une route relie la capitale de son propriétaire à un marché (le sien, celui de l’autre joueur ou
##   d’une cité bot). Des caravanes y font l’aller-retour en boucle, sans rien transporter de précis :
##   chaque voyage rapporte des écus, sans dépenser de ressource.
## - Le gain d’un voyage croît plus vite que la distance (GAIN_EXPONENT > 1) et chaque voyage compte un
##   temps fixe de chargement à chaque étape (LOAD_SECONDS) : une route longue rapporte plus par voyage
##   ET par heure.
## - Routes tenues = somme des niveaux des marchés du propriétaire (1 au niveau I, +1 par niveau).
## - Une case d’une autre civilisation se traverse sans péage, deux fois moins vite sans contrat de
##   passage (passage_multiplier, point d’accroche des futurs accords).
## - Interceptions : une civilisation en guerre effective contre le propriétaire (diplomacy.gd) prend ses
##   caravanes sur ses terres ou près de ses armées ; des pillards guettent les cases exposées. Une
##   caravane interceptée perd l’or de son voyage et la route reprend après HALT_SECONDS.
## - Guerre (2026-12-07) : une route entre deux nations de camps opposés est suspendue tant que la guerre
##   est effective (status « halted », suspended), et reprend à la paix ; aucune route ne s’ouvre vers le
##   marché d’une nation en guerre déclarée contre soi.
## - Escorte : des soldats affectés à une route la défendent (moteur de bataille) et restent immobilisés.
## - Les cités bots suivent les mêmes règles : un marché à leur cœur et des routes qu’elles tracent seules.
##
## L’état vit dans la carte (atlas[KEY]) : le solo et le serveur de vallée le calculent sur la même
## horloge (territory.gd, run_map_clock), et l’instantané de la vallée le transmet tel quel.
##
## Interface (2026-12-06) : fiche du marché (market_routes.gd), tracé d’une route sur la carte
## (trade_route_sheet.gd), routes et caravanes dessinées par hex_atlas.gd (caravan_position). Une
## interception n’écrit plus rien au journal (supprimé) : un avis passager (bilan d’absence, activité),
## la notification prévue (forecast, notifications.gd) et la route elle-même sur la carte la signalent.

const Map = preload("res://scripts/territory_map.gd")
const WarMap = preload("res://scripts/war_map.gd")
const March = preload("res://scripts/war_march.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const Strategy = preload("res://scripts/strategy.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const Format = preload("res://scripts/ui_format.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const ArmyUnits = preload("res://scripts/army_units.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const Blockades = preload("res://scripts/blockades.gd")

const KEY := "commerce"
## Bilan commercial d’une cité, dans world.strategy_data : voyages, écus, interceptions.
const LEDGER_KEY := "commerce"
## Bâtiment de case et bâtiment de la cité qui portent un marché.
const MARKET_BUILDING := "marche"
## Marché d’une cité du jeu sans réglage propre (Bots.market_level donne le niveau réel).
const BOT_MARKET_LEVEL := 2
## Nombres d’arguments admis : « ouvrir » reçoit une escorte facultative (route tracée avec ses soldats).
const ARITY := {"ouvrir": [2, 3], "fermer": [2], "escorte": [3]}

## Temps de chargement à chaque étape (au marché, puis à la capitale).
const LOAD_SECONDS := 3600
## Secondes pour entrer sur une case : deux fois plus vite qu’une armée (war_march.gd).
const STEP_SECONDS := {"plaine": 1800, "lande": 2250, "foret": 2700, "colline": 3600, "montagne": 5400}
## Terre d’une autre civilisation sans contrat de passage : deux fois moins vite.
const FOREIGN_SLOWDOWN := 2.0
## Vitesse la plus favorable qu’un contrat de passage pourra accorder (borne de l’heuristique de trajet).
const FASTEST_PASSAGE := 0.5
## Écus d’un voyage aller-retour : GAIN_BASE × distance ^ GAIN_EXPONENT (distance en cases).
const GAIN_BASE := 14.0
const GAIN_EXPONENT := 1.5
## Distance maximale entre la capitale et le marché, en cases.
const MAX_DISTANCE := 30
## Marge de détour autorisée au chemin des caravanes au-delà de cette distance.
const DETOUR := 8
## Une caravane interceptée ou une route sans chemin repart après ce délai.
const HALT_SECONDS := 6 * 3600
## Le chemin d’une route est recalculé au plus une fois par jour (son coût, à chaque voyage).
const PATH_REFRESH := 24 * 3600
## Échéance d’une route suspendue par la guerre : aucune (elle reprend au premier pas d’horloge de paix).
const NEVER := 9_007_199_254_740_991
## Pillards : probabilité 1 − exp(−BANDIT_RATE × exposition), plafonnée à BANDIT_MAX. Chaque case
## traversée hors des terres du propriétaire expose la caravane, d’autant plus qu’elle est loin de ses
## terres (1 + distance / BANDIT_DISTANCE). Une terre étrangère est mieux tenue qu’une terre neutre ;
## un repaire est un nid de pillards.
const BANDIT_RATE := 0.01
const BANDIT_MAX := 0.5
const BANDIT_DISTANCE := 6.0
const NEUTRAL_EXPOSURE := 1.0
const FOREIGN_EXPOSURE := 0.5
const LAIR_EXPOSURE := 3.0
## Guerre : chaque case ennemie ou voisine d’une armée ennemie offre cette chance d’interception.
const WAR_TILE_CHANCE := 0.3
const WAR_MAX := 0.95
const ARMY_REACH := 1
## Escorte d’une cité bot au rang 2 ; Bots.escort la proportionne au rang, remise à niveau chaque jour.
const BOT_ESCORT := {"garde": 4 * ArmyUnits.COMPANY}
## Durée moteur maximale d’un combat d’escorte (72 tours de référence) : au-delà, les assaillants renoncent.
const ESCORT_BATTLE_SECONDS := 72 * 300
const ESCORT_OWNER := "escorte"
const Attrition = preload("res://scripts/army_attrition.gd")
const RAIDER_OWNER := "pillards"

## Combats d’escorte déjà prévus par forecast (clé : escorte, assaillants, terrain, technologies).
static var _fights := {}


# --- État -----------------------------------------------------------------------------------------

## Prépare atlas[KEY] et écarte les routes mal formées (une carte d’une version plus récente reste lisible).
static func ensure(atlas: Dictionary) -> Dictionary:
	var state: Variant = atlas.get(KEY)
	if not state is Dictionary:
		state = {}
		atlas[KEY] = state
	for key in ["routes", "capitals", "treasuries"]:
		if not state.get(key) is Dictionary:
			state[key] = {}
	var routes: Dictionary = state["routes"]
	var highest := 0
	for id: Variant in routes.keys():
		if not id is String or not id.is_valid_int() or int(id) < 1 or not _valid_route(routes[id]):
			routes.erase(id)
			continue
		highest = maxi(highest, int(id))
		# Une carte relue en JSON porte des nombres flottants : effectifs et échéances redeviennent entiers.
		var route: Dictionary = routes[id]
		for unit: String in route["escort"]:
			route["escort"][unit] = int(route["escort"][unit])
		for key in ["created_at", "trip_started_at", "trip_due_at", "resume_at", "gain", "trips", "earned", "intercepted"]:
			route[key] = int(route[key])
	if not _whole(state.get("next_id"), highest + 1):
		state["next_id"] = highest + 1
	return state


static func _valid_route(route: Variant) -> bool:
	if not route is Dictionary or not route.get("owner") is String or not route.get("market") is String \
			or not Map.valid(route["market"]) or not route.get("escort") is Dictionary \
			or route.get("status") not in ["running", "halted"] or not route.get("suspended", false) is bool:
		return false
	for key in ["created_at", "trip_started_at", "trip_due_at", "resume_at", "gain", "trips", "earned", "intercepted"]:
		if not _whole(route.get(key), 0):
			return false
	if not route.get("path") is Array:
		return false
	for cell: Variant in route["path"]:
		if not cell is String or not Map.valid(cell):
			return false
	for unit: Variant in route["escort"]:
		if not unit is String or not _whole(route["escort"][unit], 1):
			return false
	return true


## Bilan commercial d’une cité : {trips, earned, intercepted, defended}.
static func ledger(world) -> Dictionary:
	var saved: Variant = world.strategy_data.get(LEDGER_KEY)
	var result := {"trips": 0, "earned": 0, "intercepted": 0, "defended": 0}
	if saved is Dictionary:
		for key: String in result:
			if _whole(saved.get(key), 0):
				result[key] = int(saved[key])
	return result


static func _note(world, key: String, amount: int) -> void:
	var book := ledger(world)
	book[key] = int(book[key]) + amount
	world.strategy_data[LEDGER_KEY] = book


# --- Marchés ---------------------------------------------------------------------------------------

## Propriétaire d’une case : siège, capitale de cité bot, repaire, ou vide pour une case neutre.
static func holder(atlas: Dictionary, id: String) -> String:
	return WarMap._owner(atlas, id)


## Capitale d’où partent les caravanes d’un propriétaire (siège ou cité bot), vide s’il n’existe plus.
static func origin_of(atlas: Dictionary, owner: String) -> String:
	if atlas.get("seats", {}).has(owner):
		return atlas["seats"][owner]["capital"]
	return owner if atlas.get("kingdoms", {}).has(owner) else ""


## Tous les marchés de la carte : case → {owner, level, kind (capitale, case, cite), name}.
## world (facultatif) donne le niveau du Marché des Halles de son siège avant toute synchronisation.
static func markets(atlas: Dictionary, world = null, seat := "") -> Dictionary:
	var state := ensure(atlas)
	var result := {}
	var profile := Map.profile_of(atlas)
	for id: String in atlas.get("tiles", {}):
		var plot: Dictionary = atlas["tiles"][id]
		if plot.get("building") == MARKET_BUILDING and int(plot.get("level", 0)) >= 1:
			var city: Dictionary = atlas["cities"].get(plot["city"], {})
			result[id] = {"owner": city.get("seat", ""), "level": int(plot["level"]), "kind": "case",
				"name": "Marché · " + Map.title(id, profile)}
	for player: String in atlas.get("seats", {}):
		var level := int(state["capitals"].get(player, 0))
		if world != null and player == seat:
			level = world.building_level(MARKET_BUILDING)
		if level >= 1:
			var capital: String = atlas["seats"][player]["capital"]
			result[capital] = {"owner": player, "level": level, "kind": "capitale",
				"name": "Marché des Halles · " + String(atlas["cities"][capital]["name"])}
	for capital: String in atlas.get("kingdoms", {}):
		result[capital] = {"owner": capital, "level": Bots.market_level(atlas["kingdoms"][capital]), "kind": "cite",
			"name": String(atlas["kingdoms"][capital]["name"])}
	return result


## Routes qu’un propriétaire peut tenir : la somme des niveaux de ses marchés.
static func capacity(atlas: Dictionary, owner: String, world = null) -> int:
	if atlas.get("kingdoms", {}).has(owner):
		return Bots.market_level(atlas["kingdoms"][owner])
	var total := 0
	for market: Dictionary in markets(atlas, world, owner).values():
		if market["owner"] == owner:
			total += int(market["level"])
	return total


static func routes_of(atlas: Dictionary, owner: String) -> Array:
	return _routes_of(ensure(atlas)["routes"], owner)


static func _routes_of(routes: Dictionary, owner: String) -> Array:
	var ids: Array = routes.keys().filter(func(id: String) -> bool: return routes[id]["owner"] == owner)
	ids.sort_custom(func(a: String, b: String) -> bool: return int(a) < int(b))
	return ids


## Soldats immobilisés par les escortes d’un siège : {unité: effectif}.
static func escorts(atlas: Dictionary, owner: String) -> Dictionary:
	var total := {}
	var routes: Dictionary = ensure(atlas)["routes"]
	for id: String in routes_of(atlas, owner):
		if not routes[id].get("blockade_fight", {}).get("id", "").is_empty():
			continue
		for unit: String in routes[id]["escort"]:
			total[unit] = int(total.get(unit, 0)) + int(routes[id]["escort"][unit])
	return total


static func desert_escorts(atlas: Dictionary, owner: String, quantity: int) -> int:
	var remaining := quantity
	var routes: Dictionary = ensure(atlas)["routes"]
	for id: String in _routes_of(routes, owner):
		if not routes[id].get("blockade_fight", {}).get("id", "").is_empty():
			continue
		remaining -= ArmyUnits.remove(routes[id]["escort"], remaining)
		if remaining == 0:
			break
	return quantity - remaining


# --- Chemin et vitesse -----------------------------------------------------------------------------

## Point d’accroche des contrats de passage (séance sur les accords, pas encore implémentée) :
## atlas["passage_contracts"]["hôte>invité"] = {"speed": facteur}. Sans contrat, une terre étrangère
## se traverse FOREIGN_SLOWDOWN fois moins vite. Un contrat ramènera 1,0 voire moins (plus rapide).
static func passage_contract(atlas: Dictionary, guest: String, host: String) -> Dictionary:
	var contracts: Variant = atlas.get("passage_contracts", {})
	var contract: Variant = contracts.get("%s>%s" % [host, guest]) if contracts is Dictionary else null
	return contract if contract is Dictionary else {}


## Facteur de durée pour entrer sur une case de `host` quand on est `guest` (1 chez soi ou en terre neutre).
static func passage_multiplier(atlas: Dictionary, guest: String, host: String) -> float:
	if host.is_empty() or host == guest:
		return 1.0
	var contract := passage_contract(atlas, guest, host)
	if contract.has("speed") and _number(contract["speed"]):
		return clampf(float(contract["speed"]), FASTEST_PASSAGE, FOREIGN_SLOWDOWN)
	return FOREIGN_SLOWDOWN


## Facteur le plus rapide accordé par un contrat de passage de cette carte (1 sans contrat) : borne
## basse de la durée d’une case, qui garde exacte l’heuristique du plus court chemin.
static func _fastest_passage(atlas: Dictionary) -> float:
	var fastest := 1.0
	var contracts: Variant = atlas.get("passage_contracts", {})
	if contracts is Dictionary:
		for contract: Variant in contracts.values():
			if contract is Dictionary and _number(contract.get("speed")):
				fastest = minf(fastest, clampf(float(contract["speed"]), FASTEST_PASSAGE, FOREIGN_SLOWDOWN))
	return fastest


## Secondes pour entrer sur une case, 0 si elle est infranchissable (eau, hors carte).
static func entry_seconds(atlas: Dictionary, owner: String, id: String) -> int:
	if not Map.valid(id):
		return 0
	var base := int(STEP_SECONDS.get(Map.terrain(Map.coordinates(id), Map.profile_of(atlas)), 0))
	if base == 0:
		return 0
	return maxi(1, roundi(base * passage_multiplier(atlas, owner, holder(atlas, id))))


## Plus court chemin terrestre (en temps) de la capitale `origin` vers chaque case à portée, ou vers
## `target` seul. Renvoie {cost: {case: secondes}, previous: {case: case}}.
static func _search(atlas: Dictionary, owner: String, origin: String, target := "", blocked := {}) -> Dictionary:
	var center := Map.coordinates(origin)
	var goal := Map.coordinates(target) if not target.is_empty() else Vector2i.ZERO
	var floor_step := float(STEP_SECONDS["plaine"]) * _fastest_passage(atlas)
	var cost := {origin: 0}
	var previous := {}
	var done := {}
	var heap: Array = []
	var sequence := 0
	_push(heap, [0, sequence, origin])
	while not heap.is_empty():
		var item: Array = _pop(heap)
		var cell: String = item[2]
		if done.has(cell):
			continue
		done[cell] = true
		if cell == target:
			break
		var point := Map.coordinates(cell)
		for step: Vector2i in Map.NEIGHBORS:
			var next := point + step
			if Map.distance(next, center) > MAX_DISTANCE + DETOUR:
				continue
			var id := Map.key(next)
			if done.has(id) or blocked.has(id):
				continue
			var seconds := entry_seconds(atlas, owner, id)
			if seconds == 0:
				continue
			var total: int = int(cost[cell]) + seconds
			if cost.has(id) and int(cost[id]) <= total:
				continue
			cost[id] = total
			previous[id] = cell
			sequence += 1
			var guess := 0 if target.is_empty() else floori(Map.distance(next, goal) * floor_step)
			_push(heap, [total + guess, sequence, id])
	return {"cost": cost, "previous": previous}


static func _path_to(search: Dictionary, target: String) -> Array:
	if not search["cost"].has(target):
		return []
	var path := [target]
	var cell := target
	while search["previous"].has(cell):
		cell = search["previous"][cell]
		path.push_front(cell)
	return path


static func find_path(atlas: Dictionary, owner: String, origin: String, market: String, at := 0) -> Array:
	if origin.is_empty() or not Map.valid(market) or origin == market:
		return []
	return _path_to(_search(atlas, owner, origin, market, Blockades.blocked_cells(atlas, owner, at)), market)


## Les livraisons ponctuelles gardent leur durée annoncée. On répartit cette durée sur
## les cases du trajet commercial, dans la proportion des temps de traversée.
static func delivery_blockade(atlas: Dictionary, owner: String, origin: String, destination: String,
		start: int, due: int, from: int, limit: int) -> Dictionary:
	var blocked := Blockades.blocked_cells(atlas, owner, limit)
	if blocked.is_empty() or due <= from or start >= limit:
		return {}
	var path := find_path(atlas, owner, origin, destination)
	if path.is_empty():
		# Les anciennes livraisons ne demandaient pas de trajet terrestre.
		path = [origin, destination]
	var travel := 0
	var steps := []
	for cell: String in path.slice(1):
		var step := maxi(1, entry_seconds(atlas, owner, cell))
		travel += step
		steps.append(step)
	var elapsed := 0
	for index in steps.size():
		var previous := elapsed
		elapsed += int(steps[index])
		var at := start + ceili(float(elapsed) * (due - start) / travel)
		var cell: String = path[index + 1]
		if at > limit:
			break
		if at > from and blocked.has(cell) and not Blockades.hostile(atlas, cell, owner, at).is_empty():
			return {"cell": cell, "at": at, "return_at": at + maxi(1, ceili(float(previous) * (due - start) / travel))}
	return {}


static func _push(heap: Array, item: Array) -> void:
	heap.append(item)
	var index := heap.size() - 1
	while index > 0:
		@warning_ignore("integer_division")
		var parent := (index - 1) / 2
		if not _before(heap[index], heap[parent]):
			break
		var swap: Array = heap[parent]
		heap[parent] = heap[index]
		heap[index] = swap
		index = parent


static func _pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if heap.is_empty():
		return top
	heap[0] = last
	var index := 0
	while true:
		var smallest := index
		for child in [2 * index + 1, 2 * index + 2]:
			if child < heap.size() and _before(heap[child], heap[smallest]):
				smallest = child
		if smallest == index:
			break
		var swap: Array = heap[smallest]
		heap[smallest] = heap[index]
		heap[index] = swap
		index = smallest
	return top


static func _before(a: Array, b: Array) -> bool:
	return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1])


# --- Gains, durée et risque ------------------------------------------------------------------------

## Écus d’un aller-retour selon la distance entre la capitale et le marché, en cases.
static func trip_gain(distance: int) -> int:
	return roundi(GAIN_BASE * pow(float(maxi(distance, 1)), GAIN_EXPONENT)) if distance > 0 else 0


## Durée d’un aller-retour : chargement aux deux étapes, puis l’aller et le retour sur le chemin.
static func trip_seconds(atlas: Dictionary, owner: String, path: Array) -> int:
	var travel := 0
	for index in range(1, path.size()):
		var seconds := entry_seconds(atlas, owner, path[index])
		if seconds == 0:
			return 0
		travel += seconds
	return 2 * (LOAD_SECONDS + travel)


## Cases du chemin tenues par une autre civilisation (ralenties sans contrat de passage).
static func foreign_cells(atlas: Dictionary, owner: String, path: Array) -> Array:
	return path.slice(1).filter(func(id: String) -> bool:
		var host := holder(atlas, id)
		return not host.is_empty() and host != owner)


## Civilisations en guerre effective contre `owner` à l’instant `at` (diplomacy.gd) : les nations du
## camp adverse, préavis écoulé. Une campagne contre un repaire ne déclare aucune guerre.
static func hostile_civs(atlas: Dictionary, owner: String, at: int) -> Dictionary:
	return Diplomacy.enemies(atlas, owner, at)


## La guerre coupe-t-elle la route de owner vers market à l’instant at ? (camps opposés, guerre effective)
static func war_cut(atlas: Dictionary, owner: String, market: String, at: int) -> bool:
	var partner := holder(atlas, market)
	return partner != owner and Diplomacy.is_nation(atlas, partner) and Diplomacy.at_war(atlas, owner, partner, at)


## Cases occupées par les armées des civilisations hostiles (marches, renforts, retours).
static func _hostile_armies(atlas: Dictionary, hostile: Dictionary) -> Array:
	var cells := []
	if hostile.is_empty():
		return cells
	for campaign: Dictionary in atlas.get("wars", {}).values():
		var state: Dictionary = campaign.get("state", {})
		if state.get("status", "invited") in ["invited", "finished"]:
			continue
		var trips: Array = state.get("marches", []).duplicate()
		trips.append_array(state.get("retreats", []))
		for order: Dictionary in state.get("reinforcements", []):
			if order.get("march") is Dictionary:
				trips.append(order["march"])
		for trip: Dictionary in trips:
			var army: Dictionary = trip.get("army", {})
			if hostile.has(army.get("owner", "")) and trip.get("path") is Array and not trip["path"].is_empty():
				cells.append(Map.coordinates(March.position(trip)))
	return cells


static func _own_cells(atlas: Dictionary, owner: String) -> Array:
	var cells := []
	for id: String in atlas.get("tiles", {}):
		if holder(atlas, id) == owner:
			cells.append(Map.coordinates(id))
	if atlas.get("kingdoms", {}).has(owner):
		cells.append(Map.coordinates(owner))
		for id: String in atlas.get("bot_tiles", {}):
			if atlas["bot_tiles"][id] == owner:
				cells.append(Map.coordinates(id))
	return cells


## Risque d’interception d’un voyage sur `path` : {bandits, war, total, exposure, war_cells, hostile}.
static func risk(atlas: Dictionary, owner: String, path: Array, at: int) -> Dictionary:
	var own := _own_cells(atlas, owner)
	var hostile := hostile_civs(atlas, owner, at)
	var armies := _hostile_armies(atlas, hostile)
	var lairs := Map.raid_sites(Map.profile_of(atlas))
	var exposure := 0.0
	var war_cells := []
	for index in range(1, path.size()):
		var id: String = path[index]
		var host := holder(atlas, id)
		var cell := Map.coordinates(id)
		if hostile.has(host) or armies.any(func(army: Vector2i) -> bool: return Map.distance(army, cell) <= ARMY_REACH):
			war_cells.append(id)
		# Le marché d’arrivée est une ville gardée : les pillards guettent le trajet, pas la halle.
		if index == path.size() - 1 or host == owner:
			continue
		var base := NEUTRAL_EXPOSURE
		if id in lairs and host == id:
			base = LAIR_EXPOSURE
		elif not host.is_empty():
			base = FOREIGN_EXPOSURE
		var away := 0
		if not own.is_empty():
			away = 1_000_000
			for mine: Vector2i in own:
				away = mini(away, Map.distance(mine, cell))
		exposure += base * (1.0 + away / BANDIT_DISTANCE)
	var bandits := minf(BANDIT_MAX, 1.0 - exp(-BANDIT_RATE * exposure))
	var war := minf(WAR_MAX, 1.0 - pow(1.0 - WAR_TILE_CHANCE, war_cells.size()))
	return {"bandits": bandits, "war": war, "total": 1.0 - (1.0 - bandits) * (1.0 - war),
		"exposure": exposure, "war_cells": war_cells, "hostile": hostile.keys()}


## Bande de pillards qui guette une route selon son exposition, en soldats (P2 : × ArmyUnits.COMPANY).
static func bandit_force(exposure: float) -> Dictionary:
	return ArmyUnits.scaled({"fusilier": 2 + mini(floori(exposure / 10.0), 10), "tirailleur": 1 + mini(floori(exposure / 20.0), 5)})


## Patrouille d’une civilisation en guerre, selon le nombre de cases où elle peut frapper (en soldats).
static func interceptor_force(cells: int) -> Dictionary:
	return ArmyUnits.scaled({"garde": 4 + 2 * mini(cells, 10), "fusilier": 2 + mini(cells, 10)})


## Estimation d’une route de `owner` vers `market` : chemin, durée, gain, gain par heure, cases
## étrangères traversées et risque. Vide si aucun chemin terrestre n’existe.
static func estimate(atlas: Dictionary, owner: String, market: String, at: int, path := []) -> Dictionary:
	var origin := origin_of(atlas, owner)
	if path.is_empty():
		path = find_path(atlas, owner, origin, market, at)
	var seconds := trip_seconds(atlas, owner, path)
	if path.is_empty() or seconds == 0:
		return {}
	var distance := Map.distance(Map.coordinates(origin), Map.coordinates(market))
	var gain := trip_gain(distance)
	var danger := risk(atlas, owner, path, at)
	var per_hour := gain * 3600.0 / seconds
	return {"market": market, "origin": origin, "distance": distance, "steps": path.size() - 1, "path": path,
		"foreign_cells": foreign_cells(atlas, owner, path), "trip_seconds": seconds, "gain": gain,
		"gain_per_hour": per_hour, "expected_per_hour": per_hour * (1.0 - float(danger["total"])), "risk": danger}


# --- Interface : routes possibles, routes tenues -----------------------------------------------

## Raison qui empêche `owner` d’ouvrir une route vers `market`, vide s’il le peut.
static func open_blocker(atlas: Dictionary, owner: String, market: String, world = null) -> String:
	var origin := origin_of(atlas, owner)
	if origin.is_empty():
		return "Cette cité n’a plus de capitale."
	var all := markets(atlas, world, owner)
	if not all.has(market):
		return "Aucun marché sur cette case."
	if market == origin:
		return "Choisissez un autre marché que celui de votre capitale."
	if Map.distance(Map.coordinates(origin), Map.coordinates(market)) > MAX_DISTANCE:
		return "Ce marché est trop éloigné : %d cases au plus." % MAX_DISTANCE
	var partner: String = all[market]["owner"]
	if Diplomacy.opposed(atlas, owner, partner):
		return "La guerre contre %s coupe le commerce." % Diplomacy.name_of(atlas, partner)
	var routes: Dictionary = ensure(atlas)["routes"]
	var held := routes_of(atlas, owner)
	for id: String in held:
		if routes[id]["market"] == market:
			return "Une route relie déjà ce marché."
	var limit := capacity(atlas, owner, world)
	if limit == 0:
		return "Construisez un marché, dans la capitale ou sur une case, pour ouvrir une route."
	if held.size() >= limit:
		return "Vos marchés tiennent déjà %d route%s. Améliorez-les ou bâtissez-en un autre." % [limit, "s" if limit > 1 else ""]
	return ""


## Routes possibles depuis la capitale de `owner`, de la plus rentable à la moins rentable par heure :
## chaque ligne reprend estimate() avec name, market_owner, kind, level et blocker.
static func route_options(atlas: Dictionary, owner: String, at: int, world = null) -> Array:
	var origin := origin_of(atlas, owner)
	if origin.is_empty():
		return []
	var search := _search(atlas, owner, origin, "", Blockades.blocked_cells(atlas, owner, at))
	var options := []
	var all := markets(atlas, world, owner)
	var ids: Array = all.keys()
	ids.sort()
	for market: String in ids:
		if market == origin or Map.distance(Map.coordinates(origin), Map.coordinates(market)) > MAX_DISTANCE:
			continue
		var path := _path_to(search, market)
		if path.is_empty():
			continue
		var row := estimate(atlas, owner, market, at, path)
		if row.is_empty():
			continue
		var spec: Dictionary = all[market]
		row.merge({"name": spec["name"], "market_owner": spec["owner"], "kind": spec["kind"], "level": spec["level"],
			"blocker": open_blocker(atlas, owner, market, world)})
		options.append(row)
	options.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["gain_per_hour"] > b["gain_per_hour"] or (a["gain_per_hour"] == b["gain_per_hour"] and a["market"] < b["market"]))
	return options


## Vue d’une route pour l’interface : état du voyage, estimation actuelle, escorte et bilan.
static func route_view(atlas: Dictionary, id: String, at: int) -> Dictionary:
	var routes: Dictionary = ensure(atlas)["routes"]
	if not routes.has(id):
		return {}
	var route: Dictionary = routes[id]
	var view := route.duplicate(true)
	view["id"] = id
	var spec: Dictionary = markets(atlas).get(route["market"], {})
	view["name"] = spec.get("name", Map.title(route["market"], Map.profile_of(atlas)))
	view["market_owner"] = spec.get("owner", "")
	view["estimate"] = estimate(atlas, route["owner"], route["market"], at, route["path"]) if not route["path"].is_empty() else {}
	return view


static func routes_view(atlas: Dictionary, owner: String, at: int) -> Array:
	return routes_of(atlas, owner).map(func(id: String) -> Dictionary: return route_view(atlas, id, at))


## Soldats d’une escorte {unité: effectif}.
static func escort_size(escort: Dictionary) -> int:
	return _count(escort)


## Où se trouve la caravane d’une route à l’instant `at`, pour la carte : {cell, next, fraction, leg}.
## Le voyage : l’aller case par case, le chargement au marché, le retour, le chargement à la capitale
## (2 × (chargement + chemin), trip_seconds). leg vaut "aller", "marché", "retour" ou "capitale" ;
## vide quand la route est arrêtée. La durée du voyage fixée au départ fait foi : le chemin relu
## maintenant est remis à son échelle.
static func caravan_position(atlas: Dictionary, route: Dictionary, at: int) -> Dictionary:
	var fight: Dictionary = route.get("blockade_fight", {})
	if not fight.is_empty():
		return {"cell": fight["previous"], "next": fight["cell"], "fraction": 0.8, "leg": "blocus"}
	var turnback: Dictionary = route.get("turnback", {})
	if not turnback.is_empty():
		var steps: Array[float] = []
		for duration in turnback["steps"]:
			steps.append(float(duration))
		return _walk(turnback["path"], steps, maxf(0.0, at - int(turnback["at"])), "demi-tour")
	var path: Array = route.get("path", [])
	if route.get("status") != "running" or path.size() < 2:
		return {}
	var steps: Array[float] = []
	var travel := 0.0
	for duration in _steps(atlas, route):
		var seconds := float(duration)
		steps.append(seconds)
		travel += seconds
	var start := int(route["trip_started_at"])
	var total := float(maxi(1, int(route["trip_due_at"]) - start))
	var elapsed := clampf(float(at - start), 0.0, total) * 2.0 * (LOAD_SECONDS + travel) / total
	if elapsed < travel:
		return _walk(path, steps, elapsed, "aller")
	elapsed -= travel
	if elapsed < LOAD_SECONDS:
		return {"cell": path[-1], "next": path[-1], "fraction": 0.0, "leg": "marché"}
	elapsed -= LOAD_SECONDS
	if elapsed < travel:
		var back := path.duplicate()
		back.reverse()
		var reversed_steps := steps.duplicate()
		reversed_steps.reverse()
		return _walk(back, reversed_steps, elapsed, "retour")
	return {"cell": path[0], "next": path[0], "fraction": 0.0, "leg": "capitale"}


static func attrition_escorts(atlas: Dictionary, at: int) -> Array:
	var armies := []
	var routes: Dictionary = atlas.get(KEY, {}).get("routes", {})
	var ids := routes.keys()
	ids.sort()
	for id: String in ids:
		var route: Dictionary = routes[id]
		if route.get("blockade_fight", {}).get("id", "") != "":
			continue # L’escorte est déjà comptée dans la bataille du blocus.
		var army := _escort_army(atlas, id, route, at)
		if not army.is_empty():
			armies.append(army)
	return armies


static func _escort_army(atlas: Dictionary, id: String, route: Dictionary, at: int) -> Dictionary:
	if route["escort"].is_empty() and not route.has(Attrition.KEY):
		return {}
	var spot := caravan_position(atlas, route, at)
	var owner: String = route["owner"]
	var home := origin_of(atlas, owner)
	return {"clock": route, "owner": owner, "home": home,
		"cell": spot.get("cell", home), "id": "escort/" + id, "units": route["escort"],
		"position_before": func(when: int) -> String: return caravan_position(atlas, route, when).get("cell", home)}


## Les frontières amies du trajet doivent être visitées même pendant un rattrapage.
static func _escort_boundary(atlas: Dictionary, route: Dictionary, from: int, limit: int) -> int:
	if route["escort"].is_empty() or route["status"] != "running" or route.has("blockade_fight"):
		return limit
	var owner: String = route["owner"]
	var spot := caravan_position(atlas, route, from)
	if spot.is_empty():
		return limit
	var friendly := Diplomacy.friendly_territory(atlas, owner, spot["cell"], from)
	var turnback: Dictionary = route.get("turnback", {})
	var path: Array = turnback.get("path", route["path"])
	var steps: Array = turnback["steps"] if not turnback.is_empty() else _steps(atlas, route)
	var elapsed := 0.0
	var start := int(turnback.get("at", route["trip_started_at"]))
	var scale := 1.0
	if turnback.is_empty():
		var travel := 0.0
		for seconds in steps:
			travel += float(seconds)
		scale = float(int(route["trip_due_at"]) - start) / (2.0 * (LOAD_SECONDS + travel))
	for back: bool in ([false, true] if turnback.is_empty() else [false]):
		for offset in steps.size():
			var index := steps.size() - offset - 1 if back else offset
			elapsed += float(steps[index])
			var at := start + ceili(elapsed * scale)
			if at > limit:
				return limit
			if at > from and Diplomacy.friendly_territory(atlas, owner, path[index if back else index + 1], from) != friendly:
				return at
		elapsed += LOAD_SECONDS
	return limit


static func _walk(path: Array, steps: Array[float], elapsed: float, leg: String) -> Dictionary:
	for index in steps.size():
		if elapsed < steps[index]:
			return {"cell": path[index], "next": path[index + 1], "fraction": elapsed / steps[index], "leg": leg}
		elapsed -= steps[index]
	return {"cell": path[-1], "next": path[-1], "fraction": 0.0, "leg": leg}


static func _steps(atlas: Dictionary, route: Dictionary) -> Array:
	if route.has("step_seconds"):
		return route["step_seconds"]
	var result := []
	for cell: String in route["path"].slice(1):
		result.append(maxi(1, entry_seconds(atlas, route["owner"], cell)))
	return result


## Utilise les mêmes temps d'entrée que la caravane dessinée sur la carte.
static func _blockade_crossing(atlas: Dictionary, route: Dictionary, from: int, limit: int) -> Dictionary:
	var path: Array = route["path"]
	if route["status"] != "running" or route.has("blockade_fight") or route.has("turnback") or path.size() < 2:
		return {}
	var blocked := Blockades.blocked_cells(atlas, route["owner"], limit)
	if blocked.is_empty() or not path.any(func(cell: String) -> bool: return blocked.has(cell)):
		return {}
	var steps := _steps(atlas, route)
	var travel := 0
	for step in steps:
		travel += int(step)
	var start := int(route["trip_started_at"])
	var scale := float(int(route["trip_due_at"]) - start) / (2 * (LOAD_SECONDS + travel))
	var elapsed := 0
	for back: bool in [false, true]:
		for offset in steps.size():
			var index := steps.size() - offset - 1 if back else offset
			elapsed += int(steps[index])
			var cell: String = path[index if back else index + 1]
			var at := start + ceili(elapsed * scale)
			if at > limit:
				return {}
			if at > from and at > int(route.get("cleared_at", 0)) and blocked.has(cell) \
					and not Blockades.hostile(atlas, cell, route["owner"], at).is_empty():
				return {"at": at, "cell": cell, "previous": path[index + 1 if back else index],
					"index": index, "back": back}
		elapsed += LOAD_SECONDS
	return {}


static func _stop_at_blockade(atlas: Dictionary, worlds: Dictionary, id: String, route: Dictionary,
		gate: Dictionary, at: int, events: Dictionary) -> void:
	if escort_size(route["escort"]) == 0:
		_turn_back(atlas, route, gate, at, events)
	else:
		route["blockade_fight"] = gate.merged({"id": "", "route": id}, true)
		_resume_blockade(atlas, worlds, route, at, events)


static func _resume_blockade(atlas: Dictionary, worlds: Dictionary, route: Dictionary, at: int, events: Dictionary) -> void:
	var hold: Dictionary = route.get("blockade_fight", {})
	if hold.is_empty():
		return
	var owner: String = route["owner"]
	var world = worlds.get(owner)
	if hold["id"].is_empty():
		var row := Blockades.hostile(atlas, hold["cell"], owner, at)
		if not row.is_empty():
			if escort_size(route["escort"]) == 0:
				_turn_back(atlas, route, hold, at, events)
				return
			if not row.has("fight"):
				var army := {"owner": owner, "home_city": origin_of(atlas, owner), "units": route["escort"],
					"context": Strategy.combat_context(world, "") if world != null else {}}
				hold["id"] = WarMap.engage_blockade(atlas, worlds, hold["cell"], army, {"route": hold["route"]}, at, events)
				if hold["id"].is_empty():
					_turn_back(atlas, route, hold, at, events)
			return
	else:
		var fight: Dictionary = atlas["wars"][hold["id"]]
		if not fight["blockade_fight"].get("settled", false):
			return
		var report := Battle.report(fight["state"]["battle"])
		var source: Dictionary = report["forces"]["attacker"]["sources"].get(owner, {})
		var survivors: Dictionary = source.get("survivors", {})
		route["escort"] = survivors.duplicate()
		if world != null:
			world.receive_wounded(ArmyUnits.count(source.get("wounded", {})))
		if report["winner"] != "attacker":
			_turn_back(atlas, route, hold, at, events)
			return
		if world != null:
			_note(world, "defended", 1)
	var delay := at - int(hold["at"])
	route["trip_started_at"] = int(route["trip_started_at"]) + delay
	route["trip_due_at"] = int(route["trip_due_at"]) + delay
	route["cleared_at"] = at
	route.erase("blockade_fight")


static func _turn_back(atlas: Dictionary, route: Dictionary, gate: Dictionary, at: int, events: Dictionary) -> void:
	var path: Array = route["path"]
	var steps := _steps(atlas, route)
	var index := int(gate["index"])
	if gate["back"]:
		path = path.slice(index + 1)
		steps = steps.slice(index + 1)
	else:
		path = path.slice(0, index + 1)
		steps = steps.slice(0, index)
		path.reverse()
		steps.reverse()
	var duration := 0
	for step in steps:
		duration += int(step)
	route.erase("blockade_fight")
	route["turnback"] = {"path": path, "steps": steps, "at": at}
	route["trip_due_at"] = at + maxi(1, duration)
	route["gain"] = 0
	_notify(events, route["owner"], "Caravane refoulée · " + _market_name(atlas, route["market"]),
		"Le blocus de %s a fait rebrousser chemin à votre caravane." % Map.title(gate["cell"], Map.profile_of(atlas)), at)


## Issue prévue du voyage en cours d’une route (notifications.gd) : {at, attacked, lost, enemy, market}.
## Le tirage et le combat de l’escorte sont déterministes : sauf changement d’ici là (guerre, escorte,
## terres), l’issue réelle sera celle-ci. Vide si la route est arrêtée.
static func forecast(atlas: Dictionary, id: String, world) -> Dictionary:
	var route: Dictionary = ensure(atlas)["routes"].get(id, {})
	if route.is_empty() or route["status"] != "running" or route.has("turnback") or route.has("blockade_fight"):
		return {}
	var at := int(route["trip_due_at"])
	var result := _outcome(atlas, id, route, at, world, true)
	var lost: bool = result["attacked"] and not result["fight"]["saved"]
	var enemy := ""
	if result["attacked"]:
		enemy = _civ_name(atlas, result["attacker"]) if result["by_war"] else "Des pillards"
	return {"at": at, "attacked": result["attacked"], "lost": lost, "enemy": enemy,
		"market": _market_name(atlas, route["market"])}


# --- Ordres ------------------------------------------------------------------------------------------

## Ordres d’un siège : ["ouvrir", case du marché(, {unité: effectif})], ["fermer", route],
## ["escorte", route, {unité: effectif}].
static func perform(atlas: Dictionary, worlds: Dictionary, seat: String, args: Array) -> Dictionary:
	if not worlds.has(seat) or not atlas.get("seats", {}).has(seat) or args.is_empty() \
			or not args[0] is String or args.size() not in ARITY.get(args[0], []) \
			or not args[1] is String or args[1].length() > 32:
		return _failure("Ordre commercial invalide.")
	var world = worlds[seat]
	var state := ensure(atlas)
	_sync_capitals(atlas, worlds)
	Strategy.ensure(world)
	var action: String = args[0]
	if action == "ouvrir":
		var market: String = args[1]
		var blocker := open_blocker(atlas, seat, market, world)
		if not blocker.is_empty():
			return _failure(blocker)
		var wanted := {}
		if args.size() == 3:
			var parsed := _escort_request(args[2])
			if parsed.has("message"):
				return parsed
			wanted = parsed["units"]
			if not wanted.is_empty() and Strategy.war_troops(world, wanted).is_empty():
				return _failure("Ces soldats ne sont pas disponibles à la capitale.")
		var id := _open(atlas, seat, market, {}, int(world.now))
		if id.is_empty():
			return _failure("Aucun chemin terrestre ne mène à ce marché.")
		var route: Dictionary = state["routes"][id]
		_assign_escort(world, route, wanted)
		return {"ok": true, "message": "Route ouverte vers %s. Première caravane de retour dans %s." % [
			markets(atlas, world, seat)[market]["name"], Format.duration(int(route["trip_due_at"]) - int(world.now))],
			"route_id": id}
	var route: Dictionary = state["routes"].get(args[1], {})
	if route.is_empty() or route["owner"] != seat:
		return _failure("Cette route ne relève pas de votre cité.")
	if route.has("blockade_fight"):
		return _failure("Attendez la fin du combat de l’escorte.")
	if action == "fermer":
		_close(atlas, worlds, state["routes"], args[1], int(world.now), {}, "")
		return {"ok": true, "message": "Route fermée. L’escorte rentre à la capitale."}
	var parsed := _escort_request(args[2])
	if parsed.has("message"):
		return parsed
	var wanted: Dictionary = parsed["units"]
	var escort: Dictionary = route["escort"]
	var added := {}
	for unit: String in wanted:
		if int(wanted[unit]) > int(escort.get(unit, 0)):
			added[unit] = int(wanted[unit]) - int(escort.get(unit, 0))
	if not added.is_empty() and Strategy.war_troops(world, added).is_empty():
		return _failure("Ces soldats ne sont pas disponibles à la capitale.")
	_assign_escort(world, route, wanted)
	if wanted.is_empty():
		return {"ok": true, "message": "L’escorte rentre à la capitale."}
	var soldiers := _count(wanted)
	return {"ok": true, "message": ("%s soldats escortent désormais cette route." % Format.troops(soldiers)) if soldiers > 1 else "1 soldat escorte désormais cette route."}


## Escorte demandée {unité: effectif} : {"units": effectifs positifs} ou un échec.
static func _escort_request(requested: Variant) -> Dictionary:
	if not requested is Dictionary or requested.size() > Strategy.UNITS.size():
		return _failure("Escorte invalide.")
	var wanted := {}
	for unit: Variant in requested:
		var count: Variant = requested[unit]
		if not unit is String or not Strategy.UNITS.has(unit) or not _number(count) or count < 0 \
				or floorf(count) != count:
			return _failure("Escorte invalide.")
		if count > 0:
			wanted[unit] = int(count)
	return {"units": wanted}


## L’ancienne escorte rentre à la réserve, la nouvelle en sort (disponibilité déjà vérifiée).
static func _assign_escort(world, route: Dictionary, wanted: Dictionary) -> void:
	var stock: Dictionary = world.strategy_data["units"]
	var escort: Dictionary = route["escort"]
	for unit: String in escort:
		stock[unit] = int(stock.get(unit, 0)) + int(escort[unit])
	for unit: String in wanted:
		stock[unit] = int(stock[unit]) - int(wanted[unit])
	route["escort"] = wanted.duplicate()


static func _open(atlas: Dictionary, owner: String, market: String, escort: Dictionary, at: int) -> String:
	var state := ensure(atlas)
	var path := find_path(atlas, owner, origin_of(atlas, owner), market, at)
	if path.is_empty():
		return ""
	var id := str(int(state["next_id"]))
	state["next_id"] = int(state["next_id"]) + 1
	var route := {"owner": owner, "market": market, "escort": escort.duplicate(), "created_at": at,
		"status": "running", "trip_started_at": at, "trip_due_at": at, "resume_at": 0, "gain": 0,
		"path": path, "path_at": at, "trips": 0, "earned": 0, "intercepted": 0}
	state["routes"][id] = route
	_start_trip(atlas, route, at)
	return id


## Lance le voyage suivant : chemin du jour, durée selon les terres traversées, gain fixé au départ.
static func _start_trip(atlas: Dictionary, route: Dictionary, at: int) -> bool:
	var owner: String = route["owner"]
	var path: Array = route["path"]
	var seconds := trip_seconds(atlas, owner, path) if not path.is_empty() else 0
	var blocked := Blockades.blocked_cells(atlas, owner, at)
	if seconds == 0 or route.has("turnback") or at - int(route.get("path_at", 0)) >= PATH_REFRESH \
			or path.slice(1).any(func(cell: String) -> bool: return blocked.has(cell)):
		path = find_path(atlas, owner, origin_of(atlas, owner), route["market"], at)
		route["path_at"] = at
		seconds = trip_seconds(atlas, owner, path)
	route["path"] = path
	route.erase("turnback")
	if path.is_empty() or seconds == 0:
		route["status"] = "halted"
		route["resume_at"] = at + HALT_SECONDS
		route["gain"] = 0
		return false
	var origin := origin_of(atlas, owner)
	route["status"] = "running"
	route["resume_at"] = 0
	route.erase("lost_cell")
	route["trip_started_at"] = at
	route["trip_due_at"] = at + seconds
	route.erase("step_seconds")
	route["step_seconds"] = _steps(atlas, route)
	route["gain"] = trip_gain(Map.distance(Map.coordinates(origin), Map.coordinates(route["market"])))
	return true


static func _close(atlas: Dictionary, worlds: Dictionary, routes: Dictionary, id: String, at: int,
		events: Dictionary, reason: String) -> void:
	var route: Dictionary = routes.get(id, {})
	if route.is_empty():
		return
	routes.erase(id)
	var owner: String = route["owner"]
	if not worlds.has(owner):
		return
	var world = worlds[owner]
	var stock: Dictionary = world.strategy_data.get("units", {})
	for unit: String in route["escort"]:
		if Strategy.UNITS.has(unit):
			stock[unit] = int(stock.get(unit, 0)) + int(route["escort"][unit])
	if not reason.is_empty():
		_notify(events, owner, "Route fermée · " + _market_name(atlas, route["market"]), reason, at)


# --- Horloge -------------------------------------------------------------------------------------------

## Prochaine échéance commerciale après `from`, bornée par `limit`.
static func next_boundary(atlas: Dictionary, from: int, limit: int, owners := {}) -> int:
	var next := limit
	var state: Variant = atlas.get(KEY)
	if not state is Dictionary or not state.get("routes") is Dictionary:
		return next
	for route: Variant in state["routes"].values():
		if route is Dictionary:
			next = _escort_boundary(atlas, route, from, next)
			if not Blockades.rows(atlas).is_empty():
				var gate := _blockade_crossing(atlas, route, from, next)
				if not gate.is_empty():
					next = mini(next, int(gate["at"]))
			if not owners.is_empty() and not owners.has(route["owner"]):
				continue
			var due := _due(route)
			if due > from:
				next = mini(next, due)
	return next


static func _due(route: Dictionary) -> int:
	if route.get("suspended", false) or route.has("blockade_fight"):
		return NEVER
	return int(route["trip_due_at"]) if route["status"] == "running" else int(route["resume_at"])


## Règle les voyages arrivés jusqu’à `at` : gain, interception, défense de l’escorte, reprise.
## worlds : siège → cité. events : siège → avis passagers ajoutés pendant l’avance (_notify).
static func advance(atlas: Dictionary, worlds: Dictionary, at: int, events: Dictionary, from := -1) -> void:
	var state := ensure(atlas)
	_sync_capitals(atlas, worlds)
	var routes: Dictionary = state["routes"]
	if routes.is_empty():
		return
	# Marché disparu, capitale perdue ou marchés rétrogradés : les routes concernées ferment aussitôt,
	# les plus récentes d’abord quand il y en a trop.
	var all := markets(atlas)
	var newest_first: Array = routes.keys()
	newest_first.sort_custom(func(a: String, b: String) -> bool: return int(a) > int(b))
	# Les routes sont déjà validées. Réutiliser cet état pendant les fermetures et les voyages.
	for id: String in newest_first:
		var route: Dictionary = routes[id]
		var owner: String = route["owner"]
		_resume_blockade(atlas, worlds, route, at, events)
		if route.has("blockade_fight"):
			continue
		if atlas.get("seats", {}).has(owner) and not worlds.has(owner):
			continue
		var reason := _closing_reason(atlas, route, all, _routes_of(routes, owner).find(id))
		if not reason.is_empty():
			_close(atlas, worlds, routes, id, at, events, reason)
	_apply_war(atlas, routes, at, events)
	if not Blockades.rows(atlas).is_empty():
		for id: String in routes:
			var route: Dictionary = routes[id]
			var gate := _blockade_crossing(atlas, route, at - 1 if from < 0 else from, at)
			if not gate.is_empty():
				_stop_at_blockade(atlas, worlds, id, route, gate, at, events)
	while true:
		var due := -1
		for route: Dictionary in routes.values():
			var moment := _due(route)
			if moment <= at and (due < 0 or moment < due):
				due = moment
		if due < 0:
			return
		var ids: Array = routes.keys().filter(func(id: String) -> bool: return _due(routes[id]) == due)
		ids.sort_custom(func(a: String, b: String) -> bool: return int(a) < int(b))
		for id: String in ids:
			if routes.has(id):
				_settle(atlas, worlds, state, id, due, events)


## Guerre : les routes entre camps opposés sont suspendues (la caravane en route rentre sans son gain),
## puis reprennent à la paix, au premier pas d’horloge.
static func _apply_war(atlas: Dictionary, routes: Dictionary, at: int, events: Dictionary) -> void:
	# Sans état diplomatique, aucune guerre ni route suspendue : rien à faire à chaque pas d’horloge.
	if not atlas.has(Diplomacy.KEY):
		return
	var ids: Array = routes.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return int(a) < int(b))
	for id: String in ids:
		var route: Dictionary = routes[id]
		if route.has("blockade_fight"):
			continue
		var cut := war_cut(atlas, route["owner"], route["market"], at)
		if cut == route.get("suspended", false):
			continue
		var partner := Diplomacy.name_of(atlas, holder(atlas, route["market"]))
		if cut:
			route["suspended"] = true
			route["status"] = "halted"
			route["gain"] = 0
			route["resume_at"] = 0
			route.erase("blocked")
			route.erase("lost_cell")
			route.erase("turnback")
			_notify(events, route["owner"], "Route suspendue · " + _market_name(atlas, route["market"]),
				"La guerre contre %s coupe le commerce. La route reprendra à la paix." % partner, at)
		else:
			route.erase("suspended")
			_start_trip(atlas, route, at)
			_notify(events, route["owner"], "Route rétablie · " + _market_name(atlas, route["market"]),
				"La paix avec %s rouvre la route." % partner, at)


static func _settle(atlas: Dictionary, worlds: Dictionary, state: Dictionary, id: String, at: int,
		events: Dictionary) -> void:
	var route: Dictionary = state["routes"][id]
	var owner: String = route["owner"]
	if route["status"] == "running" and not route.has("turnback"):
		_finish_trip(atlas, worlds, state["treasuries"], id, route, at, events)
		if route["status"] == "halted":
			return
	if _start_trip(atlas, route, at):
		route.erase("blocked")
	elif not route.get("blocked", false):
		# Un seul avis par blocage : les nouveaux essais restent silencieux.
		route["blocked"] = true
		_notify(events, owner, "Route bloquée · " + _market_name(atlas, route["market"]),
			"Aucun chemin terrestre ne mène au marché. Nouvel essai toutes les %s." % Format.duration(HALT_SECONDS), at)


## Raison de fermer une route maintenant, vide si elle continue. all : markets(atlas) déjà calculé ;
## position : rang de la route parmi celles du propriétaire, de la plus ancienne à la plus récente.
static func _closing_reason(atlas: Dictionary, route: Dictionary, all: Dictionary, position: int) -> String:
	var owner: String = route["owner"]
	if origin_of(atlas, owner).is_empty():
		return "La capitale ne commerce plus."
	if not all.has(route["market"]):
		return "Le marché n’existe plus. L’escorte rentre à la capitale."
	var limit := Bots.market_level(atlas["kingdoms"].get(owner, {}))
	if atlas["seats"].has(owner):
		limit = 0
		for market: Dictionary in all.values():
			if market["owner"] == owner:
				limit += int(market["level"])
	if position >= limit:
		return "Vos marchés ne tiennent plus autant de routes."
	return ""


## Tirage déterministe d’un voyage (même graine sur le serveur, en solo et dans les tests) : [0, 1[.
static func roll_for(id: String, at: int) -> float:
	return float(posmod(("commerce/%s/%s" % [id, at]).hash(), 100_000)) / 100_000.0


static func _finish_trip(atlas: Dictionary, worlds: Dictionary, treasuries: Dictionary, id: String,
		route: Dictionary, at: int, events: Dictionary) -> void:
	var owner: String = route["owner"]
	var gain := int(route["gain"])
	var world = worlds.get(owner)
	var result := _outcome(atlas, id, route, at, world)
	if result["attacked"]:
		var name := _market_name(atlas, route["market"])
		var fight: Dictionary = result["fight"]
		var enemy_name: String = _civ_name(atlas, result["attacker"]) if result["by_war"] else "Des pillards"
		_note_escort(worlds, route, fight)
		if fight["saved"]:
			if world != null:
				_note(world, "defended", 1)
			_notify(events, owner, "Caravane défendue · " + name,
				"%s ont attaqué la caravane ; l’escorte l’a sauvée%s." % [enemy_name, _losses_text(fight)], at)
		else:
			route["intercepted"] = int(route["intercepted"]) + 1
			route["status"] = "halted"
			route["resume_at"] = at + HALT_SECONDS
			route["gain"] = 0
			# Lieu de l’embuscade : la carte y montre la caravane perdue jusqu’à la reprise.
			route["lost_cell"] = result["cell"]
			if world != null:
				_note(world, "intercepted", 1)
				HeroEvents.note_caravan(world, at, true)
			var detail := "%s ont pris la caravane : les %d écus du voyage sont perdus%s. La route reprend dans %s." % [
				enemy_name, gain, _losses_text(fight), Format.duration(HALT_SECONDS)]
			_notify(events, owner, "Caravane interceptée · " + name, detail, at)
			if result["by_war"] and worlds.has(result["attacker"]):
				_notify(events, result["attacker"], "Caravane adverse interceptée · " + _civ_name(atlas, owner),
					"Vos patrouilles ont arrêté une caravane ennemie près de vos terres.", at)
			return
	route["trips"] = int(route["trips"]) + 1
	if world != null:
		var before := float(world.resources["ecus"])
		world.resources["ecus"] = minf(before + gain, maxf(before, float(world.storage_capacity("ecus"))))
		var credited := floori(float(world.resources["ecus"]) - before + 0.000001)
		route["earned"] = int(route["earned"]) + credited
		_note(world, "trips", 1)
		_note(world, "earned", credited)
		HeroEvents.note_caravan(world, at)
	else:
		route["earned"] = int(route["earned"]) + gain
		treasuries[owner] = float(treasuries.get(owner, 0.0)) + gain


## Issue d’un voyage arrivé à `at`, sans rien modifier : {attacked} et, si la caravane est attaquée,
## {by_war, attacker, cell (lieu de l’attaque), fight (combat de l’escorte)}. Même calcul pour le
## règlement (_finish_trip) et pour la notification prévue (forecast).
## memo : le combat prévu est gardé (forecast est appelé à chaque enregistrement, le règlement jamais).
static func _outcome(atlas: Dictionary, id: String, route: Dictionary, at: int, world, memo := false) -> Dictionary:
	var path: Array = route["path"]
	var danger := risk(atlas, route["owner"], path, at)
	var roll := roll_for(id, at)
	if roll >= float(danger["total"]) or path.is_empty():
		return {"attacked": false}
	var by_war := roll < float(danger["war"])
	var raiders := interceptor_force(danger["war_cells"].size()) if by_war else bandit_force(float(danger["exposure"]))
	var attacker := ""
	if by_war:
		for cell: String in danger["war_cells"]:
			var host := holder(atlas, cell)
			if danger["hostile"].has(host):
				attacker = host
				break
		if attacker.is_empty() and not danger["hostile"].is_empty():
			attacker = danger["hostile"][0]
	var war_cells: Array = danger["war_cells"] if by_war else []
	var cell: String = war_cells[0] if not war_cells.is_empty() else path[floori(path.size() / 2.0)]
	var terrain := Map.terrain(Map.coordinates(cell), Map.profile_of(atlas))
	var fight := {}
	if memo:
		var key := hash([route["escort"], raiders, terrain, Strategy.combat_context(world, "") if world != null else {}])
		if not _fights.has(key):
			if _fights.size() >= 64:
				_fights.clear()
			_fights[key] = _defend(route, world, raiders, terrain)
		fight = _fights[key]
	else:
		fight = _defend(route, world, raiders, terrain)
	return {"attacked": true, "by_war": by_war, "attacker": attacker, "cell": cell, "fight": fight}


## Combat de l’escorte contre les assaillants, par le moteur de bataille. Sans escorte, la caravane
## est prise sans combat. Renvoie {saved, survivors, wounded, dead}.
static func _defend(route: Dictionary, world, raiders: Dictionary, terrain: String) -> Dictionary:
	var escort: Dictionary = route["escort"]
	if _count(escort) == 0:
		return {"saved": false, "survivors": {}, "wounded": 0, "dead": 0, "fought": false}
	var context := Strategy.combat_context(world, "") if world != null else {}
	var state := Battle.begin({"units": raiders, "owner": RAIDER_OWNER},
		{"units": escort, "owner": ESCORT_OWNER, "context": context}, terrain, 0, ArmyUnits.COMPANY)
	Battle.advance(state, ESCORT_BATTLE_SECONDS)
	var report := Battle.report(state)
	var source: Dictionary = report["forces"]["defender"]["sources"].get(ESCORT_OWNER, {})
	var survivors: Dictionary = source.get("survivors", {}).duplicate()
	var wounded := 0
	for count in source.get("wounded", {}).values():
		wounded += int(count)
	var dead := 0
	for count in source.get("dead", {}).values():
		dead += int(count)
	return {"saved": report["winner"] != "attacker", "survivors": survivors, "wounded": wounded,
		"dead": dead, "fought": true}


static func _note_escort(worlds: Dictionary, route: Dictionary, fight: Dictionary) -> void:
	if not fight.get("fought", false):
		return
	var escort := {}
	for unit: String in fight["survivors"]:
		if int(fight["survivors"][unit]) > 0:
			escort[unit] = int(fight["survivors"][unit])
	route["escort"] = escort
	var owner: String = route["owner"]
	if worlds.has(owner) and int(fight["wounded"]) > 0:
		worlds[owner].receive_wounded(int(fight["wounded"]))


static func _losses_text(fight: Dictionary) -> String:
	if not fight.get("fought", false):
		return ""
	return " · escorte : %s mort%s, %s blessé%s" % [Format.troops(int(fight["dead"])), "s" if int(fight["dead"]) > 1 else "",
		Format.troops(int(fight["wounded"])), "s" if int(fight["wounded"]) > 1 else ""]


# --- Cités bots ----------------------------------------------------------------------------------------

## Chaque jour, une cité bot trace les routes que son marché peut tenir vers le marché le plus rentable
## par heure, risque compris, et remet son escorte à niveau. Ordre déterministe (q puis r croissants).
## Tour commercial quotidien des cités bots. Une cité marchande (Aube, Cendres) agrandit d’abord son
## marché avec son trésor (Bots.market_upgrade), puis trace les routes que son marché peut tenir :
## une vers un marché de joueur quand il y en a un à portée, les autres vers les plus rentables par heure,
## risque compris (ses voisines). Les escortes suivent le rang de la cité.
static func plan_bots(atlas: Dictionary, at: int) -> void:
	var state := ensure(atlas)
	var capitals: Array = atlas.get("kingdoms", {}).keys()
	capitals.sort()
	for capital: String in capitals:
		var bot: Dictionary = atlas["kingdoms"][capital]
		var upgrade := Bots.market_upgrade(bot, treasury(atlas, capital))
		if upgrade > 0:
			state["treasuries"][capital] = treasury(atlas, capital) - int(Bots.MARKET_UPGRADE_COST[upgrade])
			bot["market"] = upgrade
		for id: String in routes_of(atlas, capital):
			if not state["routes"][id].has("blockade_fight"):
				state["routes"][id]["escort"] = Bots.escort(bot)
		var limit := Bots.market_level(bot)
		var held := routes_of(atlas, capital)
		if held.size() >= limit:
			continue
		var options := route_options(atlas, capital, at).filter(func(row: Dictionary) -> bool: return row["blocker"].is_empty())
		options.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return a["expected_per_hour"] > b["expected_per_hour"] \
				or (a["expected_per_hour"] == b["expected_per_hour"] and a["market"] < b["market"]))
		if Bots.trades(bot) and not held.any(func(id: String) -> bool:
				return atlas.get("seats", {}).has(holder(atlas, state["routes"][id]["market"]))):
			for index in options.size():
				if atlas.get("seats", {}).has(options[index]["market_owner"]):
					options.push_front(options.pop_at(index))
					break
		for row: Dictionary in options.slice(0, limit - held.size()):
			_open(atlas, capital, row["market"], Bots.escort(bot), at)


static func treasury(atlas: Dictionary, capital: String) -> float:
	return float(ensure(atlas)["treasuries"].get(capital, 0.0))


# --- Outils ---------------------------------------------------------------------------------------------

## Niveau du Marché des Halles de chaque siège, lu par l’autre siège et par les cités bots.
static func _sync_capitals(atlas: Dictionary, worlds: Dictionary) -> void:
	var state := ensure(atlas)
	for seat: String in worlds:
		if atlas.get("seats", {}).has(seat):
			state["capitals"][seat] = worlds[seat].building_level(MARKET_BUILDING)


static func _market_name(atlas: Dictionary, market: String) -> String:
	var spec: Dictionary = markets(atlas).get(market, {})
	return spec.get("name", Map.title(market, Map.profile_of(atlas)))


static func _civ_name(atlas: Dictionary, civ: String) -> String:
	if atlas.get("kingdoms", {}).has(civ):
		return String(atlas["kingdoms"][civ]["name"])
	if atlas.get("seats", {}).has(civ):
		var capital: String = atlas["seats"][civ]["capital"]
		return String(atlas["cities"][capital]["name"])
	return "Une civilisation en guerre"


## Avis passager d’un siège (interception, défense, route fermée ou bloquée) : il rejoint le rapport
## de l’avance (activité, bilan d’absence), sans entrée de journal (journal supprimé le 2026-12-06).
static func _notify(events: Dictionary, seat: String, title: String, detail: String, at: int) -> void:
	if events.has(seat):
		events[seat].append({"category": "commerce", "title": title, "detail": detail, "at": at})


static func _count(units: Dictionary) -> int:
	var total := 0
	for count in units.values():
		total += int(count)
	return total


static func _whole(value: Variant, minimum: int) -> bool:
	return _number(value) and value >= minimum and floorf(value) == value


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "message": message}
