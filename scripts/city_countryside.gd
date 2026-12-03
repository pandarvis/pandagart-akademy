extends RefCounted
## Campagne neutre autour de la cité (Ville · sans brouillard). La cité ne s’entoure plus d’un voile :
## elle pousse sur une campagne calme — prés en parcelles, haies, bosquets, chemins de terre, la rivière
## qui continue et, plus loin, la lisière des bois sur les collines.
##
## L’emprise de la cité à chaque niveau de l’Académie est un profil radial (comme le tracé des enceintes,
## city_ages.gd) : pour chaque secteur angulaire autour de CENTER, la plus grande distance atteinte par le
## bâti du niveau (chaussées, parcelles, maisons et cours du plan des quartiers, clairières), plus un
## recul. Chaque élément de campagne porte le premier niveau dont l’emprise le couvre : il s’efface quand
## la ville l’atteint (passage d’âge) ; COUNTRY marque la campagne que la cité n’atteint jamais.
## Les prés teintés du sol (valley_ground.gdshader) suivent la même emprise et le même parcellaire.

const Layout = preload("res://scripts/city_layout.gd")
const Quarters = preload("res://scripts/city_quarters.gd")

## Centre du profil radial (celui des enceintes) et nombre de secteurs angulaires.
const CENTER := Vector2(0, 2.0)
const BINS := 160
## Chaque secteur prend le plus grand rayon de ses voisins jusqu’à SPREAD secteurs de part et d’autre.
const SPREAD := 5
## Recul de la campagne au bâti, par niveau : le hameau et le village n’ont pas de mur ; dès le bourg,
## l’enceinte (marge, demi-épaisseur et tours) se pose à environ 3 unités du bâti.
const MARGINS := [0.0, 1.6, 1.8, 4.2, 4.2, 4.2]
## Profondeur des maisons derrière l’alignement d’une rue (façades et jardins de devant).
const HOUSE_DEPTH := 2.8
## Rang « jamais construit » : la campagne au-delà de la cité de rang V.
const COUNTRY := 99
## Étendue décorée (bois, haies, chemins) : tout ce que la caméra peut montrer, vue Plan comprise.
const EXTENT := Rect2(-62.0, -96.0, 124.0, 194.0)
## Au-delà de cette distance à l’emprise de la cité V, la lisière : les bois remplacent les prés.
const FOREST_DEPTH := 15.0
## Parcellaire des prés : grille tournée, rangées décalées d’une demi-parcelle (même calcul que le sol).
const PARCEL_ANGLE := 0.38
const PARCEL := Vector2(9.0, 6.5)
## Haies : pas entre deux buissons et part des bords de parcelle plantés.
const HEDGE_STEP := 0.55
const HEDGE_SHARE := 0.5
## Chemins de terre : largeur et points de passage (de la lisière vers les portes de la cité V).
const LANE_WIDTH := 1.05
const LANES := [
	# Route du sud : de la lisière vers la porte des Hauts, puis le gué au pied du futur pont.
	[Vector2(-7.0, 80.0), Vector2(-5.5, 66.0), Vector2(-2.0, 55.0), Vector2(0.6, 46.0), Vector2(0.0, 38.0),
		Vector2(0.8, 31.0), Vector2(0.0, 23.0), Vector2(0.0, 14.0)],
	# Route du nord : vers la porte des Cultures.
	[Vector2(-21.0, -84.0), Vector2(-15.0, -68.0), Vector2(-10.0, -54.0), Vector2(-7.0, -44.0),
		Vector2(-6.5, -36.0), Vector2(-5.0, -26.0), Vector2(-3.0, -14.0)],
	# Route de l’est : vers la porte du marché.
	[Vector2(60.0, -9.0), Vector2(48.0, -2.0), Vector2(38.0, 4.0), Vector2(30.0, 6.5), Vector2(24.0, 6.5),
		Vector2(17.0, 5.0)],
	# Chemin des champs de l’est, vers le nord.
	[Vector2(43.0, 1.5), Vector2(45.0, -14.0), Vector2(42.0, -30.0), Vector2(44.0, -46.0), Vector2(39.0, -64.0)],
	# Chemin du sud-ouest : du gué de la rivière vers la route du sud.
	[Vector2(-38.0, 44.0), Vector2(-28.0, 47.0), Vector2(-17.0, 52.0), Vector2(-8.0, 55.0), Vector2(-2.6, 56.0)],
	# Chemin de halage, rive ouest, depuis le chemin du sud-ouest.
	[Vector2(-38.0, 44.0), Vector2(-35.5, 31.0), Vector2(-33.5, 18.0), Vector2(-34.0, 6.0), Vector2(-34.5, -6.0), Vector2(-32.0, -18.0),
		Vector2(-29.5, -30.0), Vector2(-33.0, -44.0), Vector2(-41.0, -60.0)],
]
## Secteurs de cuisson et de rejet des groupes de campagne (comme les bois).
const SECTOR := 32.0
## Les buissons et arbres de campagne évitent les sites (bornes, parcelles) de cette distance.
const SITE_CLEARANCE := 2.2

## Profils d’emprise par niveau (1 à 5), avant le recul : rayon au centre de chaque secteur.
static var _profiles: Array[PackedFloat32Array] = []
## Plantations par rang : {rang: [[genre, Transform3D]]} (genres des bois : 0 à 2 feuillages, 3 fûts).
static var _plantings := {}
## Chemins : [{"line": PackedVector2Array}] lissés et rééchantillonnés ; grille des segments.
static var _lanes: Array = []
## Hauteurs des sommets du maillage du relief déjà lues (drapé des chemins, pieds des haies).
static var _heights := {}
static var _lane_grid := {}


## Calcule une fois les profils d’emprise à partir du plan des quartiers.
static func prepare(plan: Dictionary) -> void:
	if not _profiles.is_empty():
		return
	var raw: Array[PackedFloat32Array] = []
	for rank in 6:
		var row := PackedFloat32Array()
		row.resize(BINS)
		row.fill(0.0)
		raw.append(row)
	for zone: Array in Layout.UNLOCK_ZONES:
		_mark_polygon(raw[int(zone[0])], _rect_polygon(zone[1]))
	# Les maisons du hameau entourent l’Académie dès le niveau I (city_quarters.gd, HAMLET).
	_mark_polygon(raw[1], _rect_polygon(Quarters.HAMLET.grow(0.5)))
	for name: String in Layout.STREETS:
		var rank := Layout.street_rank(name)
		if Layout.is_square(name):
			var outline := Layout.surface(name)
			var middle := Layout.polygon_bounds(outline).get_center()
			var grown := PackedVector2Array()
			for point in outline:
				grown.append(point + (point - middle).normalized() * HOUSE_DEPTH)
			_mark_polygon(raw[rank], grown)
			continue
		var line := Layout.centerline(name)
		var side := Layout.normals(name)
		var reach := Layout.street_width(name) * 0.5 + HOUSE_DEPTH
		for i in line.size():
			_mark(raw[rank], line[i] + side[i] * reach)
			_mark(raw[rank], line[i] - side[i] * reach)
	for id: String in Layout.SITES:
		_mark_polygon(raw[int(Layout.SITES[id]["rank"])], Layout.site_outline(id, 0.6))
	for ring: int in Quarters.LANDMARK_ANCHORS:
		var anchor: Vector2 = Quarters.LANDMARK_ANCHORS[ring]
		_mark_polygon(raw[ring], _rect_polygon(Rect2(anchor - Vector2(2.5, 2.5), Vector2(5, 5))))
	for house: Dictionary in plan.get("houses", []):
		var rank := 1 if bool(house.get("hamlet", false)) else clampi(int(house["district"]), 1, 5)
		_mark_polygon(raw[rank], Quarters.house_outlines(house)[0])
	for yard: Dictionary in plan.get("yards", []):
		_mark_polygon(raw[clampi(int(yard["district"]), 1, 5)], yard["outline"])
	var built := PackedFloat32Array()
	built.resize(BINS)
	built.fill(0.0)
	_profiles = [built.duplicate()]
	for level in range(1, 6):
		for i in BINS:
			built[i] = maxf(built[i], raw[level][i])
		var spread := PackedFloat32Array()
		spread.resize(BINS)
		for i in BINS:
			var widest := 0.0
			for k in range(-SPREAD, SPREAD + 1):
				widest = maxf(widest, built[(i + k + BINS) % BINS])
			spread[i] = widest
		_profiles.append(spread)


static func ready() -> bool:
	return not _profiles.is_empty()


static func _rect_polygon(area: Rect2) -> PackedVector2Array:
	return PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end,
		Vector2(area.position.x, area.end.y)])


static func _slot(p: Vector2) -> float:
	var rel := p - CENTER
	return fposmod(atan2(rel.y, rel.x), TAU) / TAU * BINS


static func _mark(row: PackedFloat32Array, p: Vector2) -> void:
	var bin := int(_slot(p)) % BINS
	row[bin] = maxf(row[bin], p.distance_to(CENTER))


static func _mark_polygon(row: PackedFloat32Array, polygon: PackedVector2Array) -> void:
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		var steps := maxi(1, ceili(a.distance_to(b) / 0.5))
		for k in steps:
			_mark(row, a.lerp(b, float(k) / steps))


## Rayon de l’emprise du niveau (recul compris) dans la direction de p.
static func edge_at(level: int, p: Vector2) -> float:
	var slot := _slot(p)
	var a := int(slot) % BINS
	var row: PackedFloat32Array = _profiles[clampi(level, 1, 5)]
	return lerpf(row[a], row[(a + 1) % BINS], slot - floorf(slot)) + MARGINS[clampi(level, 1, 5)]


## Emprise du niveau (recul compris), secteur par secteur : le sol n’y teinte plus de prés.
static func edge(level: int) -> PackedFloat32Array:
	var row: PackedFloat32Array = _profiles[clampi(level, 1, 5)].duplicate()
	for i in BINS:
		row[i] += MARGINS[clampi(level, 1, 5)]
	return row


## Premier niveau de l’Académie dont la cité couvre ce point (1 à 5), COUNTRY sinon.
static func rank_at(p: Vector2) -> int:
	var distance := p.distance_to(CENTER)
	for level in range(1, 6):
		if distance < edge_at(level, p):
			return level
	return COUNTRY


## Distance au-delà de l’emprise de la cité V (négative dedans).
static func depth(p: Vector2) -> float:
	return p.distance_to(CENTER) - edge_at(5, p)


# --- Sol du relief, tel que le maillage le triangule (city_streets.gd, _ground_sector) -------------


## Hauteur du maillage du relief : pas de 1 près de la cité, de 4 dans les bandes lointaines, chaque
## carreau coupé selon sa diagonale.
static func ground_height(x: float, z: float) -> float:
	var step := 1.0 if x >= -48.0 and x < 48.0 and z >= -64.0 and z < 64.0 else 4.0
	var x0 := floorf(x / step) * step
	var z0 := floorf(z / step) * step
	var fx := (x - x0) / step
	var fz := (z - z0) / step
	var h00 := _vertex_height(x0, z0)
	var h11 := _vertex_height(x0 + step, z0 + step)
	if fx >= fz:
		var h10 := _vertex_height(x0 + step, z0)
		return h00 + fx * (h10 - h00) + fz * (h11 - h10)
	var h01 := _vertex_height(x0, z0 + step)
	return h00 + fz * (h01 - h00) + fx * (h11 - h01)


static func _vertex_height(x: float, z: float) -> float:
	var key := Vector2(x, z)
	if not _heights.has(key):
		_heights[key] = Layout.elevation(x, z, Layout.river_distance(key))
	return _heights[key]


# --- Parcellaire des prés -----------------------------------------------------------------------


static func to_parcel(p: Vector2) -> Vector2:
	var c := cos(PARCEL_ANGLE)
	var s := sin(PARCEL_ANGLE)
	return Vector2(c * p.x + s * p.y, -s * p.x + c * p.y)


static func from_parcel(q: Vector2) -> Vector2:
	var c := cos(PARCEL_ANGLE)
	var s := sin(PARCEL_ANGLE)
	return Vector2(c * q.x - s * q.y, s * q.x + c * q.y)


## Parcelle d’un point (colonne, rangée), comme valley_ground.gdshader.
static func parcel_of(p: Vector2) -> Vector2i:
	var q := to_parcel(p)
	var row := floori(q.y / PARCEL.y)
	var shift := 0.5 * PARCEL.x if posmod(row, 2) == 1 else 0.0
	return Vector2i(floori((q.x + shift) / PARCEL.x), row)


static func _unit(a: int, b: int, c: int) -> float:
	var n := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	n = (n ^ (n >> 13)) * 1274126177
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0


# --- Chemins ------------------------------------------------------------------------------------


static func lanes() -> Array:
	if _lanes.is_empty():
		for points: Array in LANES:
			var line := PackedVector2Array(points)
			for _pass in 3:
				line = _chaikin(line)
			_lanes.append({"line": _resample(line, 0.5)})
		for index in _lanes.size():
			var line: PackedVector2Array = _lanes[index]["line"]
			for i in range(1, line.size()):
				var key := Vector2i(floori(line[i].x / 4.0), floori(line[i].y / 4.0))
				if not _lane_grid.has(key):
					_lane_grid[key] = []
				_lane_grid[key].append([line[i - 1], line[i]])
	return _lanes


static func _chaikin(line: PackedVector2Array) -> PackedVector2Array:
	var smooth := PackedVector2Array([line[0]])
	for i in range(line.size() - 1):
		smooth.append(line[i].lerp(line[i + 1], 0.25))
		smooth.append(line[i].lerp(line[i + 1], 0.75))
	smooth.append(line[line.size() - 1])
	return smooth


static func _resample(line: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array([line[0]])
	var carried := 0.0
	for i in range(1, line.size()):
		var a := line[i - 1]
		var b := line[i]
		var length := a.distance_to(b)
		var at := step - carried
		while at <= length:
			out.append(a.lerp(b, at / length))
			at += step
		carried = length - (at - step)
	if out[out.size() - 1].distance_to(line[line.size() - 1]) > 0.05:
		out.append(line[line.size() - 1])
	return out


## Vrai si un chemin passe à moins de reach de p.
static func near_lane(p: Vector2, reach: float) -> bool:
	lanes()
	var cell := Vector2i(floori(p.x / 4.0), floori(p.y / 4.0))
	var span := ceili(reach / 4.0) + 1
	for dx in range(-span, span + 1):
		for dz in range(-span, span + 1):
			for segment: Array in _lane_grid.get(cell + Vector2i(dx, dz), []):
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p, segment[0], segment[1])) < reach:
					return true
	return false


# --- Plantations : haies et bosquets ------------------------------------------------------------


## Haies et bosquets par rang : {rang: [[genre, Transform3D]]}. Les bois de la lisière (COUNTRY) se
## posent avec les bois (city_streets.gd) ; les autres rangs forment les groupes de campagne qui
## s’effacent quand la ville arrive.
static func plantings() -> Dictionary:
	if not _plantings.is_empty():
		return _plantings
	lanes()
	var rng := RandomNumberGenerator.new()
	rng.seed = 51307
	var sites: Array[Vector2] = []
	for id: String in Layout.SITES:
		var at: Vector3 = Layout.SITES[id]["position"]
		sites.append(Vector2(at.x, at.z))
	var plant := func(rank: int, kind: int, pose: Transform3D) -> void:
		if not _plantings.has(rank):
			_plantings[rank] = []
		_plantings[rank].append([kind, pose])
	var tree := func(p: Vector2, h: float, shade: int, rank: int) -> void:
		var y := ground_height(p.x, p.y)
		plant.call(rank, 3, Transform3D(Basis.from_scale(Vector3(0.087 * h, h * 0.59, 0.087 * h)), Vector3(p.x, y + h * 0.29, p.y)))
		for j in 3:
			var angle := j * 2.1 + shade * 0.5
			var top := Vector3(p.x, y, p.y) + Vector3(cos(angle) * 0.17, 0.71 + j * 0.085, sin(angle) * 0.19) * h
			plant.call(rank, (shade + j) % 3, Transform3D(Basis(Vector3.UP, angle).scaled(Vector3(0.62, 0.67, 0.67) * h), top))
	var clear := func(p: Vector2, river: float) -> bool:
		if not EXTENT.has_point(p) or Layout.river_distance(p) < river or near_lane(p, 1.0):
			return false
		for site in sites:
			if site.distance_squared_to(p) < SITE_CLEARANCE * SITE_CLEARANCE:
				return false
		return true
	# Haies sur les bords des parcelles, avec des passages ; un arbre de haie de loin en loin.
	var corners := [to_parcel(EXTENT.position), to_parcel(EXTENT.end),
		to_parcel(Vector2(EXTENT.position.x, EXTENT.end.y)), to_parcel(Vector2(EXTENT.end.x, EXTENT.position.y))]
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for q: Vector2 in corners:
		low = Vector2(minf(low.x, q.x), minf(low.y, q.y))
		high = Vector2(maxf(high.x, q.x), maxf(high.y, q.y))
	for row in range(floori(low.y / PARCEL.y) - 1, ceili(high.y / PARCEL.y) + 1):
		var shift := 0.5 * PARCEL.x if posmod(row, 2) == 1 else 0.0
		for column in range(floori(low.x / PARCEL.x) - 1, ceili(high.x / PARCEL.x) + 2):
			var left := column * PARCEL.x - shift
			# Bord ouest de la parcelle, puis son bord nord.
			for side in 2:
				if _unit(column, row, side) > HEDGE_SHARE:
					continue
				var a := Vector2(left, row * PARCEL.y)
				var b := Vector2(left, (row + 1) * PARCEL.y) if side == 0 else Vector2(left + PARCEL.x, row * PARCEL.y)
				var start := from_parcel(a)
				var finish := from_parcel(b)
				var middle := (start + finish) * 0.5
				if not EXTENT.grow(4.0).has_point(middle) or depth(middle) > FOREST_DEPTH + 1.0:
					continue
				var along := (finish - start).normalized()
				var yaw := atan2(-along.y, along.x)
				var count := floori(start.distance_to(finish) / HEDGE_STEP)
				var gap := _unit(column, row, side + 7)
				var since_tree := 0
				for i in count:
					var t := (i + 0.5) / count
					since_tree += 1
					if gap < 0.55 and absf(t - (0.2 + gap)) < 0.09:
						continue
					var p := start.lerp(finish, t) + Vector2(-along.y, along.x) * rng.randf_range(-0.07, 0.07)
					var size := rng.randf_range(0.92, 1.1)
					var shade := rng.randi_range(0, 2)
					var oak := rng.randf() < 0.07
					if not clear.call(p, 2.7):
						continue
					var rank := rank_at(p)
					if rank <= 1:
						continue
					if oak and since_tree > 5:
						since_tree = 0
						tree.call(p, rng.randf_range(1.7, 2.6), shade, rank)
						continue
					var y := ground_height(p.x, p.y)
					plant.call(rank, shade, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(1.12, 0.62, 0.74) * size),
						Vector3(p.x, y + 0.2 * size, p.y)))
	# Quelques arbres sur les terres que la ville gagnera (rangs II à V) : bosquets et arbres isolés.
	for gz in range(-46, 52, 3):
		for gx in range(-36, 38, 3):
			var p := Vector2(gx + rng.randf_range(-1.2, 1.2), gz + rng.randf_range(-1.2, 1.2))
			var h := rng.randf_range(1.4, 2.7)
			var shade := rng.randi_range(0, 4)
			var lone := rng.randf() < 0.035
			var rank := rank_at(p)
			if rank <= 1 or rank == COUNTRY:
				continue
			var grove := sin(p.x * 0.19 + p.y * 0.27) + cos(p.y * 0.23 - p.x * 0.31)
			if grove < 1.15 and not lone:
				continue
			# Les bosquets permanents des bois gardent leur place (city_streets.gd, clump).
			var clump := sin(p.x * 0.23 + p.y * 0.35) + cos(p.y * 0.31 - p.x * 0.17)
			if clump > 0.7 or not clear.call(p, 2.4):
				continue
			tree.call(p, h, shade, rank)
	return _plantings


# --- Construction --------------------------------------------------------------------------------


## Groupes de campagne par rang et par secteur, sous root : « Champs_<rang>_<x>_<z> » (méta "rank" et
## "reach", distance de l’Académie à l’élément le plus proche). Haies et bosquets en lots instanciés
## (un par feuillage et un de fûts), chemins en un ruban cuit par groupe. Les plantations COUNTRY se
## posent avec les bois ; seuls les chemins de la campagne lointaine ont leur groupe COUNTRY.
static func build(root: Node3D, leaves: Array[Material], trunk: Material, lane: Material) -> void:
	var crown := SphereMesh.new()
	crown.radial_segments = 7
	crown.rings = 4
	var stem := CylinderMesh.new()
	stem.top_radius = 0.74
	stem.bottom_radius = 1.0
	stem.height = 1.0
	stem.radial_segments = 6
	stem.rings = 0
	var academy := Vector2(Layout.ACADEMY.x, Layout.ACADEMY.z)
	var groups := {}
	var group_for := func(rank: int, p: Vector2) -> Dictionary:
		var key := Vector3i(rank, floori(p.x / SECTOR), floori(p.y / SECTOR))
		if not groups.has(key):
			groups[key] = {"kinds": [[], [], [], []], "lane": null, "reach": INF}
		var group: Dictionary = groups[key]
		group["reach"] = minf(float(group["reach"]), p.distance_to(academy))
		return group
	var all := plantings()
	for rank: int in all:
		if rank == COUNTRY:
			continue
		for entry: Array in all[rank]:
			var pose: Transform3D = entry[1]
			var group: Dictionary = group_for.call(rank, Vector2(pose.origin.x, pose.origin.z))
			group["kinds"][int(entry[0])].append(pose)
	for path: Dictionary in lanes():
		var line: PackedVector2Array = path["line"]
		var ranks := PackedInt32Array()
		for p in line:
			ranks.append(0 if Layout.river_distance(p) < 2.3 or not EXTENT.has_point(p) else rank_at(p))
		var rows := _lane_rows(line)
		for i in range(1, line.size()):
			var rank := mini(ranks[i - 1], ranks[i])
			if rank <= 1:
				continue
			var group: Dictionary = group_for.call(rank, (line[i - 1] + line[i]) * 0.5)
			if group["lane"] == null:
				var tool := SurfaceTool.new()
				tool.begin(Mesh.PRIMITIVE_TRIANGLES)
				group["lane"] = tool
			_lane_quad(group["lane"], rows[i - 1], rows[i])
	for key: Vector3i in groups:
		var group: Dictionary = groups[key]
		var node := Node3D.new()
		node.name = "Champs_%d_%d_%d" % [key.x, key.y, key.z]
		node.set_meta(&"rank", key.x)
		node.set_meta(&"reach", group["reach"])
		root.add_child(node)
		var meshes := [crown, crown, crown, stem]
		var materials := [leaves[0], leaves[1], leaves[2], trunk]
		for kind in 4:
			var poses: Array = group["kinds"][kind]
			if poses.is_empty():
				continue
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = meshes[kind]
			batch.instance_count = poses.size()
			batch.custom_aabb = batch_bounds(AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE) if kind < 3
				else AABB(Vector3(-1, -0.5, -1), Vector3(2, 1, 2)), poses)
			for n in poses.size():
				batch.set_instance_transform(n, poses[n])
			var instance := MultiMeshInstance3D.new()
			instance.name = ["Feuillage_sombre", "Feuillage_clair", "Feuillage", "Futs"][kind]
			instance.multimesh = batch
			instance.material_override = materials[kind]
			node.add_child(instance)
		if group["lane"] != null:
			var ribbon := MeshInstance3D.new()
			ribbon.name = "Chemin"
			ribbon.mesh = (group["lane"] as SurfaceTool).commit()
			ribbon.material_override = lane
			ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(ribbon)


## Travers d’un chemin à chaque échantillon : quatre points posés sur le relief (bas-côtés, bande de
## roulement) et la normale du sol au milieu, calculés une fois par échantillon.
static func _lane_rows(line: PackedVector2Array) -> Array:
	var rows := []
	for j in line.size():
		var ahead := line[mini(j + 1, line.size() - 1)] - line[maxi(j - 1, 0)]
		var across := Vector2(-ahead.y, ahead.x).normalized() * LANE_WIDTH * 0.5
		var points := []
		for offset: float in [-1.0, -0.45, 0.45, 1.0]:
			var p: Vector2 = line[j] + across * offset
			points.append(Vector3(p.x, ground_height(p.x, p.y) + 0.035, p.y))
		var dx: float = (points[3] as Vector3).y - (points[0] as Vector3).y
		var normal := Vector3.UP
		var span := across.length() * 2.0
		if span > 0.001:
			# Pente en travers du chemin ; la pente le long du chemin vient de l’échantillon voisin.
			var side := Vector3(across.x, 0, across.y).normalized()
			var along := Vector3(ahead.x, 0, ahead.y).normalized()
			var rise := ground_height(line[mini(j + 1, line.size() - 1)].x, line[mini(j + 1, line.size() - 1)].y) \
				- ground_height(line[maxi(j - 1, 0)].x, line[maxi(j - 1, 0)].y)
			var tangent := along * maxf(ahead.length(), 0.001) + Vector3.UP * rise
			var bitangent := side * span + Vector3.UP * dx
			normal = tangent.cross(bitangent).normalized()
			if normal.y < 0.0:
				normal = -normal
		rows.append([points, normal])
	return rows


## Un tronçon de chemin entre deux travers : bas-côtés plus sombres, posé sur le relief.
static func _lane_quad(tool: SurfaceTool, start: Array, finish: Array) -> void:
	var shades := [Color(0.88, 0.9, 0.84), Color.WHITE, Color.WHITE, Color(0.88, 0.9, 0.84)]
	var a: Array = start[0]
	var b: Array = finish[0]
	for k in 3:
		var quad := [a[k], a[k + 1], b[k + 1], b[k]]
		var normals := [start[1], start[1], finish[1], finish[1]]
		var tones := [shades[k], shades[k + 1], shades[k + 1], shades[k]]
		var order := [0, 1, 2, 0, 2, 3]
		# Godot dessine la face avant dans le sens horaire vu de face (comme les chaussées).
		if ((quad[1] - quad[0]) as Vector3).cross(quad[2] - quad[0]).y > 0.0:
			order = [0, 2, 1, 0, 3, 2]
		for corner: int in order:
			tool.set_color(tones[corner])
			tool.set_normal(normals[corner])
			tool.add_vertex(quad[corner])


## Boîte englobante d’un lot instancié (forme locale de la pièce, poses des instances) : posée sur le
## MultiMesh, elle sert au rejet hors champ (city_visibility.gd), même sans pilote graphique.
static func batch_bounds(local: AABB, poses: Array) -> AABB:
	var bounds := AABB()
	for i in poses.size():
		var placed: AABB = (poses[i] as Transform3D) * local
		bounds = placed if i == 0 else bounds.merge(placed)
	return bounds
