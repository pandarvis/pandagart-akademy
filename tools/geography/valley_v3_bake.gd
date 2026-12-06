extends SceneTree
## Vallée v3 — fige la carte du générateur dans scripts/territory_v3_relief.gd et
## propose les sites de chaque bassin sur ce terrain.
##
##   Godot --headless --audio-driver Dummy --path . --script res://tools/geography/valley_v3_bake.gd
##     [-- --check]          (vérifie seulement que la carte figée est à jour)
##     [-- --search=1-120]   (compare des graines du générateur, sans rien écrire)
##
## Les sites proposés sont à reporter dans V3_RAID_SITES, V3_ESSENCE_SITES et V3_PLACES
## (scripts/territory_map.gd) : la carte reste lisible et les tests les vérifient.

const Map = preload("res://scripts/territory_map.gd")
const Gen = preload("res://tools/geography/valley_v3_generator.gd")
const OUTPUT := "res://scripts/territory_v3_relief.gd"
const TERRAIN_CHARS := ["~", ".", "f", "c", "M", "l"]
const RIVER_CHAR := "="
## Rôles du plan 14 : terrain et pas terrestres depuis la capitale du bassin.
const ROLES := [
	["ambre_de_lisiere", Gen.FORET, 5], ["givre_de_scories", Gen.MONTAGNE, 7], ["foudre_de_veine", Gen.COLLINE, 6],
]
const LAIR_STEPS := 3


static func anchors() -> Dictionary:
	var seats := []
	for seat: String in ["1", "2"]:
		seats.append(Map.V3_CAPITALS[seat][0])
	return {"seats": seats, "kingdoms": Map.V3_KINGDOMS.keys()}


static func rows(generated: Dictionary) -> Dictionary:
	var terrain := []
	var quality := []
	for r in range(-Map.RADIUS, Map.RADIUS + 1):
		var line := ""
		var grades := ""
		for q in range(-Map.RADIUS, Map.RADIUS + 1):
			var cell := Vector2i(q, r)
			if Map.distance(cell) > Map.RADIUS:
				line += " "
				grades += " "
				continue
			var i := Gen.index(cell)
			line += RIVER_CHAR if generated["river"][i] == 1 else TERRAIN_CHARS[generated["terrain"][i]]
			grades += str(generated["quality"][i])
		terrain.append(line)
		quality.append(grades)
	return {"terrain": terrain, "quality": quality}


static func source(table: Dictionary) -> String:
	var text := "extends RefCounted\n"
	text += "## Carte figée de la vallée v3 (« vraie géographie », Kévin 2026-12-06).\n"
	text += "##\n"
	text += "## Écrite par tools/geography/valley_v3_bake.gd à partir de\n"
	text += "## tools/geography/valley_v3_generator.gd : ne pas la modifier à la main.\n"
	text += "## Le serveur et les deux clients lisent ces mêmes caractères, donc la même vallée.\n"
	text += "## Une rangée par r (de -RADIUS à RADIUS), un caractère par q (de -RADIUS à RADIUS),\n"
	text += "## une espace hors du disque. ~ mer ou lac, = rivière, . plaine, f forêt, c colline,\n"
	text += "## M montagne, l lande. QUALITY : qualité 1 à 3 de chaque case (0 sur l’eau).\n\n"
	text += "const RADIUS := %d\n" % Map.RADIUS
	text += "const NAMES := {\"~\": \"eau\", \"=\": \"eau\", \".\": \"plaine\", \"f\": \"foret\", \"c\": \"colline\", \"M\": \"montagne\", \"l\": \"lande\"}\n\n"
	for key: String in ["terrain", "quality"]:
		text += "const %s := [\n" % key.to_upper()
		for line: String in table[key]:
			text += "\t\"%s\",\n" % line
		text += "]\n\n"
	text += """
static func _char(cell: Vector2i) -> String:
	var row := cell.y + RADIUS
	var column := cell.x + RADIUS
	if row < 0 or row > 2 * RADIUS or column < 0 or column > 2 * RADIUS:
		return " "
	return TERRAIN[row][column]


## Terrain d’une case, « eau » hors de la carte.
static func terrain(cell: Vector2i) -> String:
	return NAMES.get(_char(cell), "eau")


static func river(cell: Vector2i) -> bool:
	return _char(cell) == "="


## Qualité 1 à 3 d’une case de terre ; 2 sur l’eau et hors de la carte.
static func quality(cell: Vector2i) -> int:
	var row := cell.y + RADIUS
	var column := cell.x + RADIUS
	if row < 0 or row > 2 * RADIUS or column < 0 or column > 2 * RADIUS:
		return 2
	var grade := int(QUALITY[row][column])
	return grade if grade > 0 else 2
"""
	return text


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--search="):
			var span := arg.trim_prefix("--search=")
			_search(span.get_slice("-", 0).to_int(), span.get_slice("-", 1).to_int())
			quit(0)
			return
	var check := "--check" in OS.get_cmdline_user_args()
	var generated := Gen.generate(anchors())
	var text := source(rows(generated))
	if check:
		var current := FileAccess.get_file_as_string(OUTPUT).replace("\r\n", "\n")
		print("Carte figée à jour" if current == text else "Carte figée PÉRIMÉE")
		quit(0 if current == text else 1)
		return
	var file := FileAccess.open(OUTPUT, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	print("Écrit · ", OUTPUT)
	_report(generated)
	_propose_sites(generated)
	quit(0)


static func land_steps(generated: Dictionary, origin: Vector2i) -> Dictionary:
	var steps := {origin: 0}
	var queue: Array[Vector2i] = [origin]
	var cursor := 0
	while cursor < queue.size():
		var cell := queue[cursor]
		cursor += 1
		for offset: Vector2i in Map.NEIGHBORS:
			var next := cell + offset
			if steps.has(next) or Map.distance(next) > Map.RADIUS or generated["terrain"][Gen.index(next)] == Gen.EAU:
				continue
			steps[next] = steps[cell] + 1
			queue.append(next)
	return steps


## Compare des graines : terre, part des cases entourées de leur terrain, parts de
## chaque terrain (plaine, forêt, colline, montagne, lande, en %) et écart des sites
## des royaumes au plan 14 (somme et maximum des pas manquants). Rien n’est écrit.
func _search(first: int, last: int) -> void:
	var basins: Array = Map.V3_KINGDOMS.keys()
	for value in range(first, last + 1):
		var generated := Gen.generate(anchors(), {"seed": value})
		var counts := [0, 0, 0, 0, 0, 0]
		var same3 := 0
		for cell in Gen.cells():
			var code: int = generated["terrain"][Gen.index(cell)]
			counts[code] += 1
			if code == Gen.EAU:
				continue
			var same := 0
			for offset: Vector2i in Map.NEIGHBORS:
				if Map.distance(cell + offset) <= Map.RADIUS and generated["terrain"][Gen.index(cell + offset)] == code:
					same += 1
			if same >= 3:
				same3 += 1
		var land: int = Gen.cells().size() - counts[Gen.EAU]
		var total := 0
		var worst := 0
		for id: String in basins:
			var steps := land_steps(generated, Map.coordinates(id))
			for role: Array in ROLES:
				var gap := 99
				for cell: Vector2i in steps:
					if generated["terrain"][Gen.index(cell)] == role[1] and not generated["protected"].has(Gen.index(cell)):
						gap = mini(gap, absi(int(steps[cell]) - int(role[2])))
				total += gap
				worst = maxi(worst, gap)
		var shares := []
		for code in range(1, 6):
			shares.append(roundi(100.0 * counts[code] / land))
		print("graine %d · terre %d · entourées %.3f · terrains %s · écart des royaumes %d (max %d)"
			% [value, land, float(same3) / land, shares, total, worst])


static func _report(generated: Dictionary) -> void:
	var counts := [0, 0, 0, 0, 0, 0]
	var land := 0
	var same3 := 0
	var grades := [0, 0, 0, 0]
	for cell in Gen.cells():
		var code: int = generated["terrain"][Gen.index(cell)]
		counts[code] += 1
		if code == Gen.EAU:
			continue
		land += 1
		grades[generated["quality"][Gen.index(cell)]] += 1
		var same := 0
		for offset: Vector2i in Map.NEIGHBORS:
			if Map.distance(cell + offset) <= Map.RADIUS and generated["terrain"][Gen.index(cell + offset)] == code:
				same += 1
		if same >= 3:
			same3 += 1
	print("Terre %d cases · %.1f %% des cases de terre ont au moins 3 voisines du même terrain" % [land, 100.0 * same3 / land])
	for code in range(6):
		print("  %s : %d" % [Gen.CODES[code], counts[code]])
	print("  qualités 1/2/3 : %d / %d / %d" % [grades[1], grades[2], grades[3]])


func _propose_sites(generated: Dictionary) -> void:
	var basins: Array = [Map.V3_CAPITALS["1"][0], Map.V3_CAPITALS["2"][0]] + Map.V3_KINGDOMS.keys()
	var capitals: Array[Vector2i] = []
	for id: String in basins:
		capitals.append(Map.coordinates(id))
	var used := {}
	var lairs := []
	var essences := {}
	for role: Array in ROLES:
		essences[role[0]] = []
	# Les deux sièges : les sites imposés par le générateur, en miroir.
	for b in 2:
		var placed: Dictionary = generated["sites"][basins[b]]
		lairs.append(placed["repaire"])
		used[placed["repaire"]] = true
		for role: Array in ROLES:
			essences[role[0]].append(placed[role[0]])
			used[placed[role[0]]] = true
	# Les royaumes du jeu : le terrain voulu au plus près des pas du plan 14.
	for b in range(2, basins.size()):
		var steps := land_steps(generated, capitals[b])
		var lair := _pick(generated, steps, capitals, b, used, -1, LAIR_STEPS, false)
		lairs.append(lair)
		used[lair] = true
		for role: Array in ROLES:
			var site := _pick(generated, steps, capitals, b, used, role[1], role[2], false)
			essences[role[0]].append(site)
			used[site] = true
	print("V3_RAID_SITES := ", JSON.stringify(lairs.map(Map.key)))
	for essence: String in essences:
		print("%s := %s" % [essence, JSON.stringify(essences[essence].map(Map.key))])
	for b in basins.size():
		var steps := land_steps(generated, capitals[b])
		var line := "  %s · repaire %s (%s, %d pas)" % [basins[b], Map.key(lairs[b]),
			Gen.CODES[generated["terrain"][Gen.index(lairs[b])]], steps.get(lairs[b], -1)]
		for essence: String in essences:
			var site: Vector2i = essences[essence][b]
			line += " · %s %s (%d pas)" % [essence.get_slice("_", 0), Map.key(site), steps.get(site, -1)]
		print(line)


## Case du bon terrain au nombre de pas visé (terrain -1 : toute terre, la forêt d’abord).
## Les sièges exigent le nombre exact ; un royaume accepte un pas d’écart, puis deux.
## Parmi les candidates : d’abord celles plus proches de leur capitale que de toute autre,
## puis la plus éloignée des autres capitales, puis l’ordre des coordonnées.
static func _pick(generated: Dictionary, steps: Dictionary, capitals: Array[Vector2i], basin: int,
		used: Dictionary, code: int, target: int, seat: bool) -> Vector2i:
	var offsets := [0] if seat else [0, 1, -1, 2, -2]
	for offset: int in offsets:
		var best := Vector2i(9999, 9999)
		var best_score := -INF
		for cell: Vector2i in steps:
			if int(steps[cell]) != target + offset or used.has(cell):
				continue
			var i := Gen.index(cell)
			var ground: int = generated["terrain"][i]
			if code >= 0 and ground != code:
				continue
			if generated["protected"].has(i):
				continue
			var own := Map.distance(cell, capitals[basin])
			var nearest_other := 999
			for other in capitals.size():
				if other != basin:
					nearest_other = mini(nearest_other, Map.distance(cell, capitals[other]))
			var score := float(nearest_other) + (100.0 if nearest_other > own else 0.0) \
				+ (5.0 if code < 0 and ground == Gen.FORET else 0.0)
			if score > best_score or (score == best_score and Map.key(cell) < Map.key(best)):
				best_score = score
				best = cell
		if best_score > -INF:
			return best
	push_error("Aucun site pour le bassin %d (terrain %d, %d pas)" % [basin, code, target])
	return Vector2i(9999, 9999)
