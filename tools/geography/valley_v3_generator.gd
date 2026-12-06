extends RefCounted
## Générateur de la vallée v3 (« vraie géographie », Kévin 2026-12-06).
##
## Il ne tourne pas dans le jeu : tools/geography/valley_v3_bake.gd l’exécute une fois
## et fige son résultat dans scripts/territory_v3_relief.gd, une carte en caractères
## que le serveur et les deux clients lisent telle quelle. tests/territory_test.gd
## vérifie que la carte figée est bien celle que produit ce générateur.
##
## Seules des opérations exactes en virgule flottante servent ici (addition,
## multiplication, division, racine carrée, arrondis) sur un bruit à réseau entier :
## pas de sinus ni de cosinus, dont le dernier bit varie d’une plateforme à l’autre.
##
## Étapes, toutes déterministes :
## 1. silhouette de l’île : un disque déformé par un bruit lent, plus des îlots au large ;
## 2. chaînes de montagnes et collines en bandes : les crêtes d’un bruit « en arêtes »,
##    seulement dans les massifs (un second bruit, très lent) ;
## 3. plaines, forêts et landes : un bruit d’humidité lent, donc de grandes zones ;
## 4. lacs dans les creux, rivières qui descendent des massifs jusqu’à la mer ou un lac ;
## 5. berceaux des deux sièges en symétrie centrale (équité) : trois anneaux, la chaîne du
##    nord et les sites du bassin ; plaine sous chaque royaume et courte chaîne à 7 pas ;
## 6. lissage : une case isolée prend le terrain majoritaire de ses voisines ;
## 7. qualité : des zones riches ou pauvres d’un seul tenant.

const Map = preload("res://scripts/territory_map.gd")

const CODES := ["eau", "plaine", "foret", "colline", "montagne", "lande"]
const EAU := 0
const PLAINE := 1
const FORET := 2
const COLLINE := 3
const MONTAGNE := 4
const LANDE := 5
const SQRT3_HALF := 0.8660254037844386

## Réglages retenus. La graine vient de valley_v3_bake.gd -- --search=1-120 : terre +40 à
## 60 %, sites des royaumes à un ou deux pas au plus du plan 14, parts de terrain proches
## de la vallée v2.
const DEFAULTS := {
	"seed": 57, "island": 38.5, "coast_noise": 0.62, "warp": 7.0,
	"ridge_scale": 13.0, "mountain": 0.92, "hill": 0.815, "massif": 0.47, "massif_hill": 0.40,
	"moist_scale": 15.0, "forest": 0.575, "heath": 0.37,
	"lake_scale": 6.5, "lake": 0.82, "rivers": 6, "river_spacing": 11, "meander": 0.16,
	"rich": 0.66, "poor": 0.40,
}

## Berceau d’un siège, vu de Pandagart : décalage → [terrain, qualité]. Lunargent reçoit
## le même en symétrie centrale (décalage opposé) : chaque siège a son arrière-pays du
## côté opposé à l’autre siège, et les mêmes distances à tout.
## Premier anneau symétrique, donc identique pour les deux sièges : forêt à l’est et à
## l’ouest (le Bois des Lanternes du tutoriel, 1:0, et le camp des pillards), colline,
## plaine de la ferme (décalage 0:1). Option 1A : forêt et colline au premier anneau,
## fer (montagne de qualité 2) au deuxième. Au deuxième anneau aussi, deux prés maigres
## (plaine de qualité 1 : des herbes, comme l’Anse des Lucioles de l’historique).
const CRADLE := {
	Vector2i(0, 0): [COLLINE, 2],
	Vector2i(1, 0): [FORET, 3], Vector2i(-1, 0): [FORET, 3],
	Vector2i(1, -1): [COLLINE, 2], Vector2i(-1, 1): [COLLINE, 2],
	Vector2i(0, -1): [PLAINE, 2], Vector2i(0, 1): [PLAINE, 2],
	Vector2i(2, 0): [FORET, 2], Vector2i(2, -1): [FORET, 2], Vector2i(1, 1): [FORET, 2],
	Vector2i(2, -2): [COLLINE, 2], Vector2i(1, -2): [MONTAGNE, 2], Vector2i(0, -2): [PLAINE, 1],
	Vector2i(-1, -1): [PLAINE, 1], Vector2i(-2, 0): [FORET, 2], Vector2i(-2, 1): [FORET, 2],
	Vector2i(-2, 2): [COLLINE, 2], Vector2i(-1, 2): [PLAINE, 3], Vector2i(0, 2): [PLAINE, 2],
}
## Sites du bassin d’un siège, vus de Pandagart (en miroir pour Lunargent), aux pas du
## plan 14 : repaire en forêt à 3, ambre en forêt à 5 (la forêt de l’est), foudre sur une
## colline à 6 et givre sur une montagne à 7 (la chaîne du nord, au-delà du fer). La
## chaîne porte aussi des cristaux (montagne de qualité 3) à 4 pas, comme les Cavernes aux
## Lueurs de Pandagart dans l’historique ; ce gisement ordinaire n’est pas un site.
const SEAT_SITES := {
	"repaire": [Vector2i(3, -1), FORET, 2], "ambre_de_lisiere": [Vector2i(5, -2), FORET, 1],
	"foudre_de_veine": [Vector2i(3, -6), COLLINE, 2], "givre_de_scories": [Vector2i(3, -7), MONTAGNE, 2],
	"cristaux": [Vector2i(2, -4), MONTAGNE, 3],
}
const SITE_BIAS := [1.0, 1.0, 0.6]
## Anneau naturel recopié en miroir de Pandagart à Lunargent, au-delà du berceau.
const MIRROR_RADIUS := 3


## Signe du berceau d’un siège : Pandagart tel quel, Lunargent en miroir.
static func mirror(seat_index: int) -> int:
	return 1 if seat_index == 0 else -1


## Case d’un site de siège sur la carte.
static func seat_site(seat: String, seat_index: int, role: String) -> Vector2i:
	return Map.coordinates(seat) + SEAT_SITES[role][0] * mirror(seat_index)


static func side() -> int:
	return 2 * Map.RADIUS + 1


static func index(cell: Vector2i) -> int:
	return (cell.y + Map.RADIUS) * side() + cell.x + Map.RADIUS


static func cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var radius := Map.RADIUS
	for r in range(-radius, radius + 1):
		for q in range(maxi(-radius, -r - radius), mini(radius, radius - r) + 1):
			result.append(Vector2i(q, r))
	return result


# --- Bruit à réseau entier ---------------------------------------------------------

static func _hash(x: int, y: int, salt: int) -> int:
	var h := (x * 374761393 + y * 668265263 + salt * 1442695041) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	h = ((h ^ (h >> 16)) * 2246822519) & 0xFFFFFFFF
	return h ^ (h >> 15)


static func _lattice(x: int, y: int, salt: int) -> float:
	return float(_hash(x, y, salt) & 0xFFFF) / 65535.0


static func value(x: float, y: float, salt: int) -> float:
	var ix := floori(x)
	var iy := floori(y)
	var fx := x - ix
	var fy := y - iy
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var a := _lattice(ix, iy, salt)
	var b := _lattice(ix + 1, iy, salt)
	var c := _lattice(ix, iy + 1, salt)
	var d := _lattice(ix + 1, iy + 1, salt)
	var top := a + (b - a) * fx
	var bottom := c + (d - c) * fx
	return top + (bottom - top) * fy


static func fbm(x: float, y: float, salt: int, octaves: int) -> float:
	var total := 0.0
	var weight := 0.0
	var amplitude := 1.0
	var frequency := 1.0
	for octave in octaves:
		total += value(x * frequency, y * frequency, salt + octave * 7919) * amplitude
		weight += amplitude
		amplitude *= 0.5
		frequency *= 2.0
	return total / weight


# --- Génération -------------------------------------------------------------------

## anchors : {"seats": [cases], "kingdoms": [cases]}.
## Rend {"terrain": PackedByteArray, "quality": PackedByteArray, "river": PackedByteArray,
## "protected": Dictionary} indexés par index(case).
static func generate(anchors: Dictionary, overrides := {}) -> Dictionary:
	var p := DEFAULTS.duplicate()
	p.merge(overrides, true)
	var salt: int = int(p["seed"]) * 101
	var size := side() * side()
	var terrain := PackedByteArray()
	terrain.resize(size)
	terrain.fill(EAU)
	var quality := PackedByteArray()
	quality.resize(size)
	quality.fill(0)
	var river := PackedByteArray()
	river.resize(size)
	river.fill(0)
	var height := PackedFloat64Array()
	height.resize(size)
	height.fill(-1.0)
	var all := cells()
	var seats: Array = anchors.get("seats", [])
	var kingdoms: Array = anchors.get("kingdoms", [])
	var anchor_cells: Array[Vector2i] = []
	for id: String in seats + kingdoms:
		anchor_cells.append(Map.coordinates(id))
	var protected := {}
	var sites := {}
	for s in seats.size():
		var center := Map.coordinates(seats[s])
		for offset: Vector2i in CRADLE:
			protected[index(center + offset * mirror(s))] = CRADLE[offset]
		sites[seats[s]] = {}
		for role: String in SEAT_SITES:
			var site := seat_site(seats[s], s, role)
			protected[index(site)] = [SEAT_SITES[role][1], SEAT_SITES[role][2]]
			sites[seats[s]][role] = site
			anchor_cells.append(site)
	for id: String in kingdoms:
		protected[index(Map.coordinates(id))] = [PLAINE, 2]

	# 1 à 3 : silhouette, massifs, humidité.
	var island: float = p["island"]
	var warp: float = p["warp"]
	var ridge_scale: float = p["ridge_scale"]
	var moist_scale: float = p["moist_scale"]
	for cell in all:
		var i := index(cell)
		var px := cell.x + cell.y * 0.5
		var py := cell.y * SQRT3_HALF
		var wx := px + warp * (fbm(px / 17.0, py / 17.0, salt + 1, 2) - 0.5) * 2.0
		var wy := py + warp * (fbm(px / 17.0 + 31.7, py / 17.0 + 11.3, salt + 2, 2) - 0.5) * 2.0
		var dist := sqrt(wx * wx + wy * wy)
		var land: float = 1.0 - dist / island + float(p["coast_noise"]) * (fbm(px / 19.0, py / 19.0, salt + 3, 3) - 0.5)
		# La côte s’éloigne du bord du monde : la haute mer l’entoure toujours.
		var margin := Map.distance(cell) - (Map.RADIUS - 8)
		if margin > 0:
			land -= 0.09 * margin
		if Map.distance(cell) > Map.RADIUS - 2:
			land = minf(land, -1.0)
		var near_anchor := false
		for anchor in anchor_cells:
			if Map.distance(cell, anchor) <= 3:
				near_anchor = true
				break
		if near_anchor:
			land = maxf(land, 0.22)
		if land <= 0.0:
			# Îlots au large, jamais collés à la grande île ni au bord du monde.
			if land < -0.07 and Map.distance(cell) <= Map.RADIUS - 2 \
					and fbm(px / 4.5, py / 4.5, salt + 4, 2) > 0.76:
				terrain[i] = LANDE if fbm(px / 3.0, py / 3.0, salt + 10, 1) > 0.5 else PLAINE
				height[i] = 0.02
			continue
		var ridge := 1.0 - absf(2.0 * fbm(wx / ridge_scale, wy / ridge_scale, salt + 5, 3) - 1.0)
		var massif := fbm(px / 26.0, py / 26.0, salt + 6, 2)
		var moisture := fbm(wx / moist_scale, wy / moist_scale, salt + 7, 2)
		# Autour des sièges et des royaumes, les champs glissent vers leur berceau : la
		# forêt de l’est, les collines du nord et la plaine se prolongent au-delà.
		var bias := _bias(cell, seats, kingdoms)
		if not bias.is_empty():
			var w: float = bias[1]
			var fields: Array = TEMPLATE_FIELDS[bias[0]]
			ridge += (float(fields[0]) - ridge) * w
			massif += (float(fields[1]) - massif) * w
			moisture += (float(fields[2]) - moisture) * w
		var code := PLAINE
		if land > 0.07 and ridge > float(p["mountain"]) and massif > float(p["massif"]):
			code = MONTAGNE
		elif land > 0.04 and ridge > float(p["hill"]) and massif > float(p["massif_hill"]):
			code = COLLINE
		elif moisture > float(p["forest"]):
			code = FORET
		elif moisture < float(p["heath"]):
			code = LANDE
		terrain[i] = code
		# Le relief guide les rivières ; un bruit fin les fait serpenter.
		height[i] = land + 0.55 * ridge * maxf(0.0, massif - 0.3) \
			+ float(p["meander"]) * fbm(px / 3.2, py / 3.2, salt + 11, 2)

	# 4a. Lacs : des creux humides à l’intérieur des terres, hors massifs.
	for cell in all:
		var i := index(cell)
		if terrain[i] == EAU or terrain[i] == MONTAGNE or protected.has(i) or height[i] < 0.2:
			continue
		var px := cell.x + cell.y * 0.5
		var py := cell.y * SQRT3_HALF
		if fbm(px / float(p["lake_scale"]), py / float(p["lake_scale"]), salt + 8, 2) > float(p["lake"]) \
				and _clear_of(cell, anchor_cells, 4):
			terrain[i] = EAU
			height[i] = -0.5

	# 4b. Rivières : des sources de montagne espacées, puis la plus forte pente.
	var sources: Array = []
	for cell in all:
		var i := index(cell)
		if terrain[i] == MONTAGNE and not protected.has(i):
			sources.append([height[i], cell])
	sources.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] > b[0] if a[0] != b[0] else Map.key(a[1]) < Map.key(b[1]))
	var started: Array[Vector2i] = []
	for entry: Array in sources:
		if started.size() >= int(p["rivers"]):
			break
		var source: Vector2i = entry[1]
		var spaced := true
		for other in started:
			if Map.distance(source, other) < int(p["river_spacing"]):
				spaced = false
				break
		if not spaced:
			continue
		var course := _course(source, terrain, height, protected, anchor_cells)
		if course.size() < 6:
			continue
		started.append(source)
		for cell: Vector2i in course:
			terrain[index(cell)] = EAU
			river[index(cell)] = 1

	var natural := terrain.duplicate()
	# 5. Berceaux et royaumes.
	for i: int in protected:
		terrain[i] = protected[i][0]
		river[i] = 0
	# Au-delà du berceau, Lunargent reçoit en miroir le troisième anneau naturel de
	# Pandagart : les mêmes gisements à trois pas ou moins autour des deux sièges.
	var mirrored := {}
	var frozen := {}
	if seats.size() == 2:
		var first := Map.coordinates(seats[0])
		var second := Map.coordinates(seats[1])
		for cell in all:
			var offset := cell - first
			if Map.distance(offset) != MIRROR_RADIUS:
				continue
			var source := index(cell)
			var target := index(second - offset)
			if protected.has(target) or terrain[source] == EAU or terrain[target] == EAU \
					or river[source] == 1 or river[target] == 1:
				continue
			terrain[target] = terrain[source]
			mirrored[target] = source
			frozen[target] = true
			frozen[source] = true

	# 6. Lissage : trois passes sur les cases de terre isolées.
	for pass_number in 3:
		var changes := {}
		for cell in all:
			var i := index(cell)
			if terrain[i] == EAU or protected.has(i) or frozen.has(i):
				continue
			var counts := [0, 0, 0, 0, 0, 0]
			var same := 0
			var land_around := 0
			for offset: Vector2i in Map.NEIGHBORS:
				var next := cell + offset
				if Map.distance(next) > Map.RADIUS:
					continue
				var code: int = terrain[index(next)]
				counts[code] += 1
				if code == terrain[i]:
					same += 1
				if code != EAU:
					land_around += 1
			if same >= 3 or land_around < 3:
				continue
			var best := -1
			for code in range(1, 6):
				if best < 0 or counts[code] > counts[best]:
					best = code
			if counts[best] >= 3 and best != terrain[i]:
				changes[i] = best
		for i: int in changes:
			terrain[i] = changes[i]
	# Les lacs d’une seule case et les criques fermées redeviennent terre.
	for cell in all:
		var i := index(cell)
		if terrain[i] != EAU or river[i] == 1 or Map.distance(cell) > Map.RADIUS - 1:
			continue
		var water := 0
		var counts := [0, 0, 0, 0, 0, 0]
		for offset: Vector2i in Map.NEIGHBORS:
			var code: int = terrain[index(cell + offset)]
			counts[code] += 1
			if code == EAU:
				water += 1
		if water == 0:
			var best := 1
			for code in range(1, 6):
				if counts[code] > counts[best]:
					best = code
			terrain[i] = best

	# 7. Qualité par zones.
	for cell in all:
		var i := index(cell)
		if terrain[i] == EAU:
			continue
		var px := cell.x + cell.y * 0.5
		var py := cell.y * SQRT3_HALF
		var richness := fbm(px / 5.5, py / 5.5, salt + 9, 2)
		quality[i] = 3 if richness > float(p["rich"]) else (1 if richness < float(p["poor"]) else 2)
	for i: int in protected:
		quality[i] = protected[i][1]
	for i: int in mirrored:
		quality[i] = quality[mirrored[i]]
	return {"terrain": terrain, "quality": quality, "river": river, "protected": protected, "natural": natural,
		"sites": sites}


## Valeurs de relief, de massif et d’humidité qui donnent chaque terrain du berceau.
const TEMPLATE_FIELDS := {
	PLAINE: [0.5, 0.3, 0.47], FORET: [0.5, 0.3, 0.75],
	COLLINE: [0.85, 0.6, 0.47], MONTAGNE: [0.96, 0.7, 0.47],
}
## Poids du biais selon la distance : le berceau lui-même est posé tel quel ensuite.
const SEAT_BIAS := [1.0, 1.0, 1.0, 0.75, 0.45, 0.2]
const KINGDOM_BIAS := [1.0, 0.8, 0.45, 0.15]


## [terrain du berceau visé, poids] pour une case proche d’un siège ou d’un royaume.
static func _bias(cell: Vector2i, seats: Array, kingdoms: Array) -> Array:
	for s in seats.size():
		# Décalage ramené au berceau de Pandagart (miroir pour Lunargent).
		var offset := (cell - Map.coordinates(seats[s])) * mirror(s)
		var nearest := ""
		for role: String in SEAT_SITES:
			if nearest.is_empty() or Map.distance(offset, SEAT_SITES[role][0]) < Map.distance(offset, SEAT_SITES[nearest][0]):
				nearest = role
		var near := Map.distance(offset, SEAT_SITES[nearest][0])
		if near < SITE_BIAS.size():
			return [SEAT_SITES[nearest][1], SITE_BIAS[near]]
		var d := Map.distance(offset)
		if d < SEAT_BIAS.size():
			return [_cradle_toward(offset), SEAT_BIAS[d]]
	for id: String in kingdoms:
		var center := Map.coordinates(id)
		var d := Map.distance(cell, center)
		if d < KINGDOM_BIAS.size():
			return [PLAINE, KINGDOM_BIAS[d]]
		# Une courte chaîne barre le chemin du centre de l’île, à 7 pas du royaume,
		# avec ses collines côté royaume : chaque bassin a son givre et sa foudre.
		var kx := center.x + center.y * 0.5
		var ky := center.y * SQRT3_HALF
		var length := sqrt(kx * kx + ky * ky)
		if length < 1.0:
			continue
		var ox := (cell.x + cell.y * 0.5) - kx
		var oy := cell.y * SQRT3_HALF - ky
		var along := -(ox * kx + oy * ky) / length
		var across := absf(ox * ky - oy * kx) / length
		if across > 3.6:
			continue
		if along >= 6.4 and along <= 8.0:
			return [MONTAGNE, 1.0 if across < 2.6 else 0.6]
		if along >= 4.9 and along < 6.4:
			return [COLLINE, 1.0 if across < 2.6 else 0.55]
	return []


## Terrain du berceau dans la direction d’un décalage (case du deuxième anneau la plus proche).
static func _cradle_toward(offset: Vector2i) -> int:
	if CRADLE.has(offset):
		return CRADLE[offset][0]
	var px := offset.x + offset.y * 0.5
	var py := offset.y * SQRT3_HALF
	var best := Vector2i.ZERO
	var best_score := -INF
	for ring_cell: Vector2i in CRADLE:
		if Map.distance(ring_cell) != 2:
			continue
		var score := (ring_cell.x + ring_cell.y * 0.5) * px + ring_cell.y * SQRT3_HALF * py
		if score > best_score:
			best_score = score
			best = ring_cell
	return CRADLE[best][0]


static func _clear_of(cell: Vector2i, anchors: Array[Vector2i], gap: int) -> bool:
	for anchor in anchors:
		if Map.distance(cell, anchor) <= gap:
			return false
	return true


## Cours d’une rivière : de case en case vers la voisine la plus basse, jusqu’à la mer
## ou un lac. Vide si elle se perd (boucle, trop longue) ou frôle un siège ou un royaume.
static func _course(source: Vector2i, terrain: PackedByteArray, height: PackedFloat64Array,
		protected: Dictionary, anchors: Array[Vector2i]) -> Array[Vector2i]:
	var course: Array[Vector2i] = []
	var seen := {source: true}
	var cell := source
	for step in 70:
		var best := Vector2i.ZERO
		var best_height := INF
		var found := false
		for offset: Vector2i in Map.NEIGHBORS:
			var next := cell + offset
			if seen.has(next) or Map.distance(next) > Map.RADIUS:
				continue
			var i := index(next)
			if terrain[i] == EAU:
				return course
			var h: float = height[i]
			if h < best_height:
				best_height = h
				best = next
				found = true
		if not found:
			return []
		if protected.has(index(best)) or not _clear_of(best, anchors, 2):
			return []
		# Une rivière ne longe pas son propre lit : aucune case déjà prise n’est voisine.
		var touches := 0
		for offset: Vector2i in Map.NEIGHBORS:
			if seen.has(best + offset):
				touches += 1
		if touches > 1:
			return []
		seen[best] = true
		course.append(best)
		cell = best
	return []
