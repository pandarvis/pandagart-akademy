extends RefCounted
## Itinéraires axiaux et marches déterministes, à partir de coûts fournis.

const Map = preload("res://scripts/territory_map.gd")

# Secondes pour entrer sur une case. L’eau et le terrain inconnu sont infranchissables.
const TERRAIN_SECONDS := {
	"plaine": 3600, "lande": 4500, "foret": 5400, "colline": 7200, "montagne": 10_800,
}
# Fortin, couverture d’un fortin voisin ou guet sur la case. Le facteur ne se cumule pas.
const DEFENDED_MULTIPLIER := 4
const MS_PER_SECOND := 1000


## Plus court trajet, origine et destination incluses. entry_seconds(id) renvoie
## un nombre entier positif de secondes, ou 0 pour bloquer la case. À coût égal,
## l’ordre des voisins de TerritoryMap fixe le premier trajet retenu.
static func find_path(origin: String, destination: String, entry_seconds: Callable) -> Array:
	if not Map.valid(origin) or not Map.valid(destination) or not entry_seconds.is_valid():
		return []
	if _entry_ms(entry_seconds, origin) == 0 or _entry_ms(entry_seconds, destination) == 0:
		return []
	var frontier := [origin]
	var distance := {origin: 0}
	var previous := {}
	var settled := {}
	while not frontier.is_empty():
		var closest := 0
		for i in range(1, frontier.size()):
			if distance[frontier[i]] < distance[frontier[closest]]:
				closest = i
		var cell: String = frontier.pop_at(closest)
		if cell == destination:
			var path := [cell]
			while previous.has(cell):
				cell = previous[cell]
				path.push_front(cell)
			return path
		settled[cell] = true
		for neighbor in neighbors(cell):
			if settled.has(neighbor):
				continue
			var cost := _entry_ms(entry_seconds, neighbor)
			if cost == 0:
				settled[neighbor] = true
				continue
			var total: int = distance[cell] + cost
			if not distance.has(neighbor):
				frontier.append(neighbor)
			elif distance[neighbor] <= total:
				continue
			distance[neighbor] = total
			previous[neighbor] = cell
	return []


## Coût par défaut sur un instantané fourni par l’appelant.
static func tile_seconds(tiles: Dictionary, id: String, terrain := "") -> int:
	var seconds: int = TERRAIN_SECONDS.get(tiles.get(id, {}).get("terrain", terrain), 0)
	if seconds > 0 and not defenses(tiles, id).is_empty():
		seconds *= DEFENDED_MULTIPLIER
	return seconds


## Le guet protège sa case. Un fortin intact protège aussi les voisines de sa ville.
static func defenses(tiles: Dictionary, id: String) -> Array:
	var tile: Dictionary = tiles.get(id, {})
	var result := []
	if tile.get("building") == "guet" and not tile.get("damaged", false):
		result.append("guet")
	var city: String = tile.get("city", tile.get("owner", ""))
	for candidate in [id] + neighbors(id):
		var fort: Dictionary = tiles.get(candidate, {})
		if fort.get("building") != "fortin" or fort.get("damaged", false):
			continue
		if candidate == id or (not city.is_empty() and fort.get("city", fort.get("owner", "")) == city
				and fort.get("owner", "") == tile.get("owner", "")):
			result.append("fortin")
			break
	return result


static func neighbors(id: String) -> Array:
	var cell := Map.coordinates(id)
	var result := []
	for delta: Vector2i in Map.NEIGHBORS:
		var neighbor := Map.key(cell + delta)
		if Map.valid(neighbor):
			result.append(neighbor)
	return result


## Copie l’armée et fige les coûts du trajet, y compris celui de la case de départ
## pour un éventuel retour. Toutes les valeurs de l’état passent par JSON.
static func begin(path: Array, army: Dictionary, entry_seconds: Callable, started_at_ms := 0) -> Dictionary:
	if path.is_empty() or not entry_seconds.is_valid():
		return {}
	var costs := []
	for i in path.size():
		if not path[i] is String or not Map.valid(path[i]):
			return {}
		if i > 0 and Map.distance(Map.coordinates(path[i - 1]), Map.coordinates(path[i])) != 1:
			return {}
		var cost := _entry_ms(entry_seconds, path[i])
		if cost == 0:
			return {}
		costs.append(cost)
	return _new_state(path.duplicate(), costs, army, started_at_ms)


## Avance sur place jusqu’à l’arrivée. Fractionner sur des millisecondes entières
## donne le même état, y compris après un aller-retour JSON.
static func advance(state: Dictionary, seconds: float) -> Dictionary:
	advance_ms(state, milliseconds(seconds))
	return state


## Renvoie le nombre de millisecondes effectivement consommées par la marche.
static func advance_ms(state: Dictionary, elapsed: int) -> int:
	var consumed := mini(maxi(elapsed, 0), remaining_ms(state))
	var remaining := consumed
	var index := int(state["index"])
	var progress := int(state["step_elapsed_ms"])
	while remaining > 0:
		var step := mini(remaining, int(state["step_ms"][index + 1]) - progress)
		progress += step
		remaining -= step
		if progress == int(state["step_ms"][index + 1]):
			index += 1
			progress = 0
	state["index"] = index
	state["step_elapsed_ms"] = progress
	state["elapsed_ms"] = int(state["elapsed_ms"]) + consumed
	if index == state["path"].size() - 1:
		state["status"] = "arrived"
	return consumed


static func position(state: Dictionary) -> String:
	return state["path"][int(state["index"])]


static func remaining_ms(state: Dictionary) -> int:
	return int(state["duration_ms"]) - int(state["elapsed_ms"])


static func next_step_ms(state: Dictionary) -> int:
	return int(state["step_ms"][int(state["index"]) + 1]) - int(state["step_elapsed_ms"]) \
		if state["status"] == "marching" else 0


## Retour par les cases effectivement atteintes. On repart de la dernière
## case occupée, même si l’entrée sur la suivante était en cours.
static func return_from(state: Dictionary, army: Dictionary, started_at_ms: int) -> Dictionary:
	var reached := int(state["index"]) + 1
	var path: Array = state["path"].slice(0, reached)
	var costs: Array = state["step_ms"].slice(0, reached)
	path.reverse()
	costs.reverse()
	return _new_state(path, costs, army, started_at_ms)


static func milliseconds(seconds: float) -> int:
	if not is_finite(seconds) or seconds <= 0.0:
		return 0
	return roundi(seconds * MS_PER_SECOND)


static func _entry_ms(entry_seconds: Callable, id: String) -> int:
	var seconds: Variant = entry_seconds.call(id)
	if (seconds is int or seconds is float) and is_finite(float(seconds)):
		if seconds > 0 and floorf(seconds) == seconds:
			return milliseconds(seconds)
	return 0


static func _new_state(path: Array, costs: Array, army: Dictionary, started_at_ms: int) -> Dictionary:
	var duration := 0
	for i in range(1, costs.size()):
		duration += int(costs[i])
	return {
		"path": path, "step_ms": costs, "army": army.duplicate(true),
		"index": 0, "step_elapsed_ms": 0, "elapsed_ms": 0, "duration_ms": duration,
		"started_at_ms": started_at_ms, "status": "arrived" if duration == 0 else "marching",
	}
