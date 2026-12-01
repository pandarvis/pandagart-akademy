extends Control
## Native canvas atlas. The mainland mesh is cached and individual art is drawn at close zoom.

signal location_selected(id: String)
signal camera_changed(moved: bool)

const Map = preload("res://scripts/territory_map.gd")
const Territory = preload("res://scripts/territory.gd")
const Ui = preload("res://scripts/ui.gd")
const Art = preload("res://scripts/hex_atlas_art.gd")
const CELL := 64.0
const SQRT_THREE := 1.7320508075688772
const PITCH := 0.72
const DEFAULT_ZOOM := 0.80
const WATER := Color("#203746")
const TERRAIN_COLORS := {
	"plaine": Color("#89966e"), "foret": Color("#597a62"), "colline": Color("#898b74"),
	"montagne": Color("#737c8b"), "lande": Color("#82778a"), "eau": Color("#477687"),
}
const ELEVATION := {"plaine": 3.5, "foret": 8.0, "colline": 22.0, "montagne": 33.0, "lande": 9.5, "eau": -10.0}
const TERRITORY_TINTS := [Color("#eacc86"), Color("#82d1bd"), Color("#c7b2e7"), Color("#dfa690")]
const SEAT_TINTS := {"1": Color("#eacc86"), "2": Color("#82d1bd")}
const KINGDOM_TINT := Color("#d3accd")
const REGIONS := [
	[Vector2i(0, 0), "Val des Brumes"],
	[Vector2i(-13, 9), "Marches du Couchant"], [Vector2i(15, -12), "Couronne des Silex"],
	[Vector2i(13, 8), "Bois de Brumelac"], [Vector2i(-9, 19), "Pays du Cerf"],
	[Vector2i(-11, -12), "Hauts de Schiste"], [Vector2i(4, -25), "Lac des Aurores"],
	[Vector2i(1, 27), "Plaine des Vents"], [Vector2i(23, -5), "Crête du Levant"],
	[Vector2i(-25, 4), "Bois de l’Ouest"], [Vector2i(-10, 34), "Marches du Sud"],
	[Vector2i(22, 11), "Terres de l’Orage"],
]

var _terrain_mesh: ArrayMesh
var _colors_table: Dictionary = {}
var _terrain_table: Dictionary = {}
var _heights: Dictionary = {}
var _essence_deposits := Map.essence_deposits()
var _deposit_markers: Dictionary[String, Rect2] = {}
var _art: Art
var _corners := PackedVector2Array()
var _labels: Dictionary = {}
var _nameplate: StyleBoxFlat
var _data: Dictionary = {}
var _claimable: Dictionary = {}
var _protected: Dictionary = {}
var _caravan_destinations: Dictionary = {}
var _army_markers: Array[Dictionary] = []
var _besieged: Dictionary = {}
var _war_zone: Dictionary = {}
var _selected := ""
var _seat := "1"
var _stamp := -1
var _center := Vector2.ZERO
var _zoom := DEFAULT_ZOOM
var _starting := Vector2.ZERO
var _pointer_down := false
var _dragged := false
var _touches := {}


func _ready() -> void:
	name = "CarteHexagonale"
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_art = Art.new(self)
	_nameplate = Ui.box(Color("#253243f5"), Color("#b7ab9388"), 6)
	for i in 6:
		var point := Vector2.from_angle(PI * float(i) / 3.0 - PI * 0.5) * CELL
		_corners.append(point * Vector2(1.0, PITCH))
	_terrain_mesh = _make_terrain()
	_sync_labels()
	_center = _home_center()
	resized.connect(_refresh)
	_refresh()


func sync(atlas: Dictionary, seat: String, selected: String) -> void:
	_data = atlas
	var queues := []
	for player: Dictionary in atlas["seats"].values():
		queues.append([player["capital"], player["claims"], player["work"]])
	var stamp := hash([atlas["tiles"], atlas["cities"], atlas["kingdoms"], atlas["bot_tiles"], queues])
	if selected != _selected or stamp != _stamp or seat != _seat:
		_selected = selected
		_stamp = stamp
		_seat = seat
		_claimable.clear()
		_protected.clear()
		var data := Territory.seat_view(atlas, seat)
		var pending := {}
		for player: Dictionary in atlas["seats"].values():
			for claim: Dictionary in player["claims"].values():
				pending[claim["tile"]] = true
		for id in _data["tiles"]:
			if Territory.is_protected_in(data, id):
				_protected[id] = true
			var owner: String = _data["tiles"][id]["city"]
			if _data["cities"][owner]["seat"] != seat:
				continue
			var point := Map.coordinates(id)
			for step: Vector2i in Map.NEIGHBORS:
				var neighbor := Map.key(point + step)
				if not _claimable.has(neighbor) and not pending.has(neighbor) and not Territory.claim_sources_in(data, neighbor).is_empty():
					_claimable[neighbor] = true
		if is_node_ready():
			_sync_labels()
		_refresh()


func sync_caravans(routes: Array) -> void:
	var destinations := {}
	for route: Dictionary in routes:
		var id: String = route["destination"]
		destinations[id] = true
	if destinations != _caravan_destinations:
		_caravan_destinations = destinations
		queue_redraw()


func sync_wars(wars: Dictionary) -> void:
	var armies: Array[Dictionary] = []
	var besieged := {}
	var zone := {}
	for war: Dictionary in wars.values():
		for cell: String in war.get("attacked_tiles", []):
			if Map.valid(cell):
				besieged[cell] = true
		for cell: String in war.get("zone", {}).get("tiles", []):
			if Map.valid(cell):
				zone[cell] = true
		for group: String in ["marches", "reinforcements", "returns"]:
			for trip: Dictionary in war.get(group, []):
				var cell: String = trip.get("position", "")
				var path: Array = trip.get("path", [])
				var step := path.find(cell)
				if trip.get("status") != "marching" or step < 0 or not Map.valid(cell):
					continue
				armies.append({"cell": cell, "path": path.slice(step), "seat": trip["seat"]})
	if _army_markers != armies or _besieged != besieged or _war_zone != zone:
		_army_markers = armies
		_besieged = besieged
		_war_zone = zone
		queue_redraw()


func army_markers() -> Array[Dictionary]:
	return _army_markers.duplicate(true)


func _home_center() -> Vector2:
	if not _data.get("seats", {}).has("2"):
		return Vector2.ZERO
	var first := _surface(Map.coordinates(_data["seats"]["1"]["capital"]))
	var second := _surface(Map.coordinates(_data["seats"]["2"]["capital"]))
	return (first + second) * 0.5


func reset_camera() -> void:
	_center = _home_center()
	_zoom = DEFAULT_ZOOM
	_refresh()


func show_overview() -> void:
	_center = Vector2.ZERO
	_zoom = _minimum_zoom()
	_refresh()


func camera_state() -> Vector3:
	return Vector3(_center.x, _center.y, _zoom)


func restore_camera(saved: Vector3) -> void:
	if saved.z > 0.0:
		_center = Vector2(saved.x, saved.y)
		_zoom = saved.z
		_refresh()


func is_camera_offset() -> bool:
	return _center.distance_squared_to(_home_center()) > 1.0 or not is_equal_approx(_zoom, DEFAULT_ZOOM)


func focus_cell(id: String, placement := Vector2(0.50, 0.47)) -> void:
	_zoom = maxf(_zoom, DEFAULT_ZOOM)
	_center = _surface(Map.coordinates(id)) + (_anchor() - size * placement) / _view_scale()
	_refresh()


func screen_for_cell(id: String) -> Vector2:
	var point := Map.coordinates(id)
	return _screen(_surface(point) if _zoom >= 0.23 else _position(point))


func cancel_gesture() -> void:
	_touches.clear()
	_pointer_down = false
	_dragged = false


func _sync_labels() -> void:
	var names := {}
	for id in _data.get("kingdoms", {}):
		names[id] = _data["kingdoms"][id]["name"]
	for id in _data.get("cities", {}):
		names[id] = _data["cities"][id]["name"]
	for id in _labels.keys():
		if not names.has(id):
			var marker: Button = _labels[id]
			remove_child(marker)
			marker.queue_free()
			_labels.erase(id)
	for id in names:
		if _labels.has(id):
			_labels[id].text = names[id]
		else:
			_make_label(id, names[id], _is_capital(id))


func _make_label(id: String, caption: String, capital: bool) -> void:
	var marker := Ui.button(caption)
	marker.name = "Hexagone_" + id.replace(":", "_")
	var face := Ui.box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 8, 0)
	Ui.button_surfaces(marker, face, face)
	marker.add_theme_font_size_override("font_size", 14 if capital else 13)
	for property in Ui.BUTTON_TEXT_STATES:
		marker.add_theme_color_override(property, Color.TRANSPARENT)
	marker.custom_minimum_size.y = 44
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.pressed.connect(location_selected.emit.bind(id))
	add_child(marker)
	_labels[id] = marker


func _make_terrain() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	for r in range(-Map.RADIUS, Map.RADIUS + 1):
		for q in range(maxi(-Map.RADIUS, -r - Map.RADIUS), mini(Map.RADIUS, Map.RADIUS - r) + 1):
			var coords := Vector2i(q, r)
			var middle := _position(coords)
			var terrain := Map.terrain(coords)
			var tint: Color = TERRAIN_COLORS[terrain]
			if terrain == "eau" and Map.distance(coords) > 30:
				tint = WATER.lerp(tint, clampf((39.0 - Map.distance(coords)) * 0.11, 0.0, 0.53))
			var quality := Map.quality(coords)
			tint = tint.lightened((quality - 2.0) * 0.045 + sin(q * 2.73 + r * 1.93) * 0.026)
			var height: float = ELEVATION[terrain]
			if terrain != "eau":
				height += (quality - 2.0) * 2.3 + sin(q * 1.7 - r * 0.65) * 1.5
			_heights[coords] = height
			_colors_table[coords] = tint
			_terrain_table[coords] = terrain
			for face in 6:
				var a := middle + _corners[face]
				var b := middle + _corners[(face + 1) % 6]
				vertices.append(Vector3(middle.x, middle.y, 0))
				vertices.append(Vector3(a.x, a.y, 0))
				vertices.append(Vector3(b.x, b.y, 0))
				colors.append(tint.lightened(0.034))
				colors.append(tint.darkened(0.045 if face > 1 and face < 5 else 0.0))
				colors.append(tint.darkened(0.045 if face > 1 and face < 5 else 0.0))
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _refresh() -> void:
	if not is_inside_tree():
		return
	for id in _labels:
		var marker: Button = _labels[id]
		var point := screen_for_cell(id)
		var bourg: bool = _data["cities"].has(id) and not _is_capital(id)
		var threshold := 0.47 if bourg else 0.41
		marker.visible = (_zoom >= threshold and point.x >= 16 and point.x <= size.x - 16
			and point.y >= 147 and point.y <= size.y - 130)
		if marker.visible:
			marker.size = marker.get_combined_minimum_size()
			var position_x := clampf(point.x - marker.size.x * 0.5, 4, maxf(4, size.x - marker.size.x - 4))
			var lane := 9.0 if _is_capital(id) else -54.0 - 37.0 * _zoom
			if bourg:
				lane = 8.0
			marker.position = Vector2(position_x, point.y + lane).round()
	queue_redraw()
	camera_changed.emit(is_camera_offset())


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), WATER)
	if _terrain_mesh == null:
		return
	var scale_vector := _view_scale()
	var scene := Transform2D(0.0, scale_vector, 0.0, _anchor() - _center * scale_vector)
	draw_mesh(_terrain_mesh, null, scene)
	draw_set_transform_matrix(scene)
	var line := 1.0 / _zoom
	var visible := Rect2(_world(Vector2.ZERO), size / scale_vector).grow(CELL * 1.35)
	var cells: Array[Vector2i] = []
	if _zoom >= 0.23:
		cells = _visible_cells(visible)
		_draw_nearby(cells, line)
	for id: String in _war_zone:
		var point := _war_surface(id)
		if visible.has_point(point):
			draw_colored_polygon(_hex(point, 0.97), Color("#f0af9639"))
	var ownership: Dictionary = _data.get("tiles", {})
	var cities: Dictionary = _data.get("cities", {})
	if _zoom >= 0.36:
		_draw_paths(visible)
		_draw_claimable(visible, line)
	var features := _features()
	for id in ownership:
		var cell: Dictionary = ownership[id]
		var coords := Map.coordinates(id)
		var point := _surface(coords) if _zoom >= 0.23 else _position(coords)
		if not visible.has_point(point):
			continue
		var tint := _owner_color(cell["city"])
		if _zoom < 0.23:
			if not cities.has(id):
				draw_circle(point, 2.25 * line, tint)
			continue
		_owned_border(id, point, cell["city"], tint, line)
	var kingdoms: Dictionary = _data.get("kingdoms", {})
	var bot_tiles: Dictionary = _data.get("bot_tiles", {})
	for id: String in kingdoms.keys() + bot_tiles.keys():
		var point := _war_surface(id)
		if visible.has_point(point):
			_draw_bot_land(id, point, kingdoms, bot_tiles, line)
	if Map.valid(_selected) and _zoom >= 0.23:
		var origin := _surface(Map.coordinates(_selected))
		draw_colored_polygon(_hex(origin, 0.97), Color("#eee1bb18"))
		draw_polyline(_hex(origin, 0.97, true), Color("#fcebc4"), 2.1 * line, true)
	for id in _paint_order(features):
		var coords := Map.coordinates(id)
		var point := _surface(coords) if _zoom >= 0.23 else _position(coords)
		if not visible.has_point(point):
			continue
		var tint := _owner_color(ownership[id]["city"]) if ownership.has(id) else _bot_tint(id)
		if _zoom < 0.23:
			if cities.has(id):
				draw_circle(point, 3.65 * line, tint)
		elif cities.has(id) or kingdoms.has(id):
			_art.settlement(point, tint, features[id])
		else:
			var cell: Dictionary = ownership[id]
			_art.building(point, cell, tint)
			if _protected.has(id) and cell["building"] != "fortin":
				var marker := point + Vector2(29, -18)
				draw_circle(marker, 8.0, Color("#243d3c"))
				draw_texture_rect(Ui.image("lock"), Rect2(marker - Vector2.ONE * 5.5, Vector2.ONE * 11.0), false, Ui.MOSS)
	for seat in _data.get("seats", {}):
		var tint: Color = SEAT_TINTS[seat] if _data["seats"].has("2") else Ui.GOLD
		_draw_orders(_data["seats"][seat], visible, line, tint)
	draw_set_transform(Vector2.ZERO)
	_draw_war_paths()
	_draw_deposits(cells, ownership, cities)
	for id: String in kingdoms:
		var badge := _bot_badge(id)
		if Rect2(Vector2.ZERO, size).intersects(badge):
			var faction: Dictionary = Ui.BOT_FACTIONS[kingdoms[id]["faction"]]
			_art.faction_badge(badge, faction["emblem"], faction["tint"])
	_draw_titles()
	for id: String in _caravan_destinations:
		if not cities.has(id):
			continue
		var coords := Map.coordinates(id)
		var point := _surface(coords) if _zoom >= 0.23 else _position(coords)
		var marker := _screen(point) + Vector2(18, 8)
		draw_circle(marker, 10.0, Ui.HUD)
		draw_arc(marker, 10.0, 0.0, TAU, 22, Ui.GOLD, 1.0, true)
		draw_texture_rect(Ui.image("marché"), Rect2(marker - Vector2(7, 7), Vector2(14, 14)), false, Ui.GOLD)
	_draw_war_markers()


func _war_surface(id: String) -> Vector2:
	var coords := Map.coordinates(id)
	return _surface(coords) if _zoom >= 0.23 else _position(coords)


func _draw_war_paths() -> void:
	for army: Dictionary in _army_markers:
		var path: Array = army["path"]
		var tint: Color = SEAT_TINTS.get(army["seat"], KINGDOM_TINT)
		for i in range(1, path.size()):
			var start := _screen(_war_surface(path[i - 1]))
			var finish := _screen(_war_surface(path[i]))
			draw_dashed_line(start, finish, Ui.HUD, 3.8, 6.0, true, true)
			draw_dashed_line(start, finish, tint, 1.8, 6.0, true, true)


func _draw_war_markers() -> void:
	for id: String in _besieged:
		var point := _screen(_war_surface(id)) + Vector2(13, -7)
		_art.siege_marker(point)
	var overlaps := {}
	for army: Dictionary in _army_markers:
		var cell: String = army["cell"]
		var stack := int(overlaps.get(cell, 0))
		overlaps[cell] = stack + 1
		var offset := Vector2(0, 9) + Vector2((stack % 3) * 13, floori(stack / 3.0) * 11)
		var tint: Color = SEAT_TINTS.get(army["seat"], KINGDOM_TINT)
		_art.army_marker(_screen(_war_surface(cell)) + offset, tint)


func _draw_deposits(cells: Array[Vector2i], ownership: Dictionary, cities: Dictionary) -> void:
	_deposit_markers.clear()
	var viewport := Rect2(Vector2.ZERO, size).grow(18)
	if _zoom >= 0.38:
		for coord in cells:
			if _terrain_table[coord] == "eau":
				continue
			var id := Map.key(coord)
			if _essence_deposits.has(id):
				continue
			# Le bas de la case laisse libres le repère de rattachement et les toits.
			var offset := Vector2(26, 22)
			if cities.has(id):
				offset = Vector2(39, -5)
			var point := _screen(_surface(coord) + offset)
			if viewport.has_point(point):
				_draw_deposit_marker(point, id, Map.deposit(id)["resource"], ownership)
	for id in _essence_deposits:
		var point := screen_for_cell(id)
		if _zoom >= 0.38:
			point += Vector2(26, 22) * _view_scale()
		if viewport.has_point(point):
			_draw_deposit_marker(point, id, _essence_deposits[id]["resource"], ownership)


func _draw_deposit_marker(point: Vector2, id: String, resource: String, ownership: Dictionary) -> void:
	var tint := _owner_color(ownership[id]["city"]) if ownership.has(id) else _bot_tint(id)
	var radius := _art.deposit(point, resource, tint, _zoom)
	_deposit_markers[id] = Rect2(point - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)


func _draw_orders(data: Dictionary, visible: Rect2, line: float, tint: Color) -> void:
	for claim: Dictionary in data["claims"].values():
		var id: String = claim["tile"]
		var origin := _surface(Map.coordinates(id))
		if visible.has_point(origin):
			var progress := clampf(1.0 - float(claim["remaining"]) / Territory.claim_effort(id), 0.0, 1.0)
			draw_arc(origin, 25.0, 0.0, TAU, 36, Color(tint, 0.5), 1.1 * line, true)
			draw_arc(origin, 25.0, -PI / 2.0, TAU * progress - PI / 2.0, 42, tint, 2.5 * line, true)
	for work: Dictionary in data["work"].values():
		var point := _surface(Map.coordinates(work["tile"]))
		if visible.has_point(point):
			draw_line(point + Vector2(-18, 18), point + Vector2(18, -18), tint, 1.8 * line, true)
			draw_line(point + Vector2(-18, -18), point + Vector2(18, 18), tint, 1.8 * line, true)


func _features() -> Dictionary:
	var result := {}
	var kingdoms: Dictionary = _data.get("kingdoms", {})
	for id in kingdoms:
		result[id] = "cendres" if kingdoms[id]["id"] == "cendres" else "cité"
	var cities: Dictionary = _data.get("cities", {})
	for id in cities:
		result[id] = "academie" if _is_capital(id) else "bourg"
	var plots: Dictionary = _data.get("tiles", {})
	for id in plots:
		var kind: String = plots[id]["building"]
		if not kind.is_empty() and not result.has(id):
			result[id] = kind
	return result


func _paint_order(features: Dictionary) -> Array:
	var order := features.keys()
	order.sort_custom(func(a: String, b: String) -> bool:
		return Map.coordinates(a).y < Map.coordinates(b).y)
	return order


func _feature_at(point: Vector2) -> String:
	if _zoom < 0.36:
		return ""
	var features := _features()
	var order := _paint_order(features)
	order.reverse()
	for id in order:
		var offset := point - _surface(Map.coordinates(id))
		if _art.footprint(features[id], offset):
			return id
	return ""


func _draw_claimable(visible: Rect2, line: float) -> void:
	for id in _claimable:
		var point := _surface(Map.coordinates(id))
		if visible.has_point(point):
			draw_circle(point, 4.1 * line, Color("#e9cf92a5"))
			draw_arc(point, 9.0 * line, 0.0, TAU, 20, Color("#eadcaf73"), 0.9 * line, true)
	for id in Map.RAID_SITES:
		var point := _surface(Map.coordinates(id))
		if visible.has_point(point):
			var marker := point + Vector2(29, -21)
			draw_colored_polygon(PackedVector2Array([marker + Vector2(0, -5), marker + Vector2(-6, 5),
				marker + Vector2(6, 5)]), Ui.ALERT)


func _visible_cells(visible: Rect2) -> Array[Vector2i]:
	var distance := CELL * 1.5 * PITCH
	var top := floori(visible.position.y / distance) - 1
	var bottom := ceili(visible.end.y / distance) + 1
	var cells: Array[Vector2i] = []
	for r in range(maxi(-Map.RADIUS, top), mini(Map.RADIUS, bottom) + 1):
		var left := floori(visible.position.x / (SQRT_THREE * CELL) - r * 0.5) - 1
		var right := ceili(visible.end.x / (SQRT_THREE * CELL) - r * 0.5) + 1
		for q in range(maxi(left, maxi(-Map.RADIUS, -r - Map.RADIUS)), mini(right, mini(Map.RADIUS, Map.RADIUS - r)) + 1):
			cells.append(Vector2i(q, r))
	return cells


func _draw_nearby(cells: Array[Vector2i], line: float) -> void:
	for coord in cells:
		_draw_landform(coord, line)
	if _zoom >= 0.37:
		for coord in cells:
			var id := Map.key(coord)
			var terrain: String = _terrain_table[coord]
			var occupied: bool = Map.KINGDOMS.has(id) or not String(_data.get("tiles", {}).get(id, {}).get("building", "")).is_empty()
			_art.ground_detail(_surface(coord), coord, terrain, _colors_table[coord], occupied)


func _draw_landform(coord: Vector2i, line: float) -> void:
	var point := _surface(coord)
	var tint: Color = _colors_table[coord]
	for side in [2, 3]:
		var drop := _cliff_drop(coord, side)
		if drop < 1.75:
			continue
		var a := point + _corners[side]
		var b := point + _corners[(side + 1) % 6]
		var down := Vector2(0, drop)
		var cliff := Color("#686974").lerp(tint, 0.39).darkened(0.25 if side == 2 else 0.10)
		draw_colored_polygon(_cliff_face(point, side, drop), cliff)
		if drop > 8.0 and _zoom > 0.37:
			var seam := down * 0.39
			draw_line(a.lerp(b, 0.19) + seam, b.lerp(a, 0.12) + seam, cliff.lightened(0.21), 1.15 * line, true)
		draw_line(a + down, b + down, cliff.darkened(0.18), line, true)
	var sunlight := tint.lightened(0.115)
	var shaded := tint.darkened(0.115)
	draw_polygon(_hex(point, 1.005), PackedColorArray([sunlight, tint.lightened(0.02), shaded,
		shaded, tint.darkened(0.025), sunlight]))
	var seam := Color("#263c46").lerp(tint, 0.24)
	draw_polyline(_hex(point, 0.994, true), Color(seam, 0.44), 0.82 * line, true)
	if _terrain_table[coord] != "eau":
		draw_line(point + _corners[5] * 0.98, point + _corners[0] * 0.98, Color(sunlight, 0.66), 1.05 * line, true)


func _cliff_drop(cell: Vector2i, side: int) -> float:
	var offset: Vector2i = Map.NEIGHBORS[(7 - side) % 6]
	return float(_heights[cell]) - float(_heights.get(cell + offset, ELEVATION["eau"]))


func _cliff_face(point: Vector2, side: int, drop: float) -> PackedVector2Array:
	var a := point + _corners[side]
	var b := point + _corners[(side + 1) % 6]
	var down := Vector2(0, drop)
	return PackedVector2Array([a, b, b + down, a + down])


func _draw_paths(visible: Rect2) -> void:
	var owned: Dictionary = _data.get("tiles", {})
	for id in owned:
		var plot: Dictionary = owned[id]
		if String(plot["building"]).is_empty():
			continue
		var cell := Map.coordinates(id)
		var start := _surface(cell)
		if not visible.has_point(start):
			continue
		for i in 3:
			var next: Vector2i = cell + Map.NEIGHBORS[i]
			var neighbor: Dictionary = owned.get(Map.key(next), {})
			if neighbor.get("city") != plot["city"] or String(neighbor.get("building", "")).is_empty():
				continue
			var end := _surface(next)
			var bend := (start + end) * 0.5 + Vector2(7, 7)
			var path := PackedVector2Array([start, start.lerp(bend, 0.68), bend, bend.lerp(end, 0.35), end])
			draw_polyline(path, Color("#4c4d4666"), 7.5, true)
			draw_polyline(path, Color("#baa080"), 4.75, true)



func _owned_border(id: String, origin: Vector2, city: String, tint: Color, line: float) -> void:
	draw_colored_polygon(_hex(origin, 0.985), Color(tint, 0.24 if _data["seats"].has("2") else 0.10))
	var coords := Map.coordinates(id)
	for side in 6:
		# With north at vertex zero, east is the second edge.
		var step: Vector2i = Map.NEIGHBORS[(7 - side) % 6]
		if _data["tiles"].get(Map.key(coords + step), {}).get("city") != city:
			var a := origin + _corners[side] * 0.985
			var b := origin + _corners[(side + 1) % 6] * 0.985
			draw_line(a, b, Color("#332e426e"), 3.5 * line, true)
			draw_line(a, b, tint, (2.1 if _data["seats"].has("2") else 1.5) * line, true)


func _bot_tint(id: String) -> Color:
	var capital: String = _data.get("bot_tiles", {}).get(id, id)
	var bot: Dictionary = _data.get("kingdoms", {}).get(capital, {})
	return Color.TRANSPARENT if bot.is_empty() else Ui.BOT_FACTIONS[bot["faction"]]["tint"]


func _draw_bot_land(id: String, point: Vector2, kingdoms: Dictionary, bot_tiles: Dictionary, line: float) -> void:
	var tint := _bot_tint(id)
	draw_colored_polygon(_hex(point, 0.985), Color(tint, 0.31))
	var capital: String = bot_tiles.get(id, id)
	var coords := Map.coordinates(id)
	for side in 6:
		var neighbor := Map.key(coords + Map.NEIGHBORS[(7 - side) % 6])
		if bot_tiles.get(neighbor, neighbor if kingdoms.has(neighbor) else "") == capital:
			continue
		draw_line(point + _corners[side] * 0.985, point + _corners[(side + 1) % 6] * 0.985,
			Color(tint, 0.75), minf(line, 6.0), true)


func _bot_badge(id: String) -> Rect2:
	var radius := 7.0 if _zoom < 0.23 else 10.0
	var point := screen_for_cell(id)
	if _zoom >= 0.23:
		point += Vector2(-33, -18) * _view_scale()
	return Rect2(point - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)


func _draw_titles() -> void:
	if _zoom < 0.23:
		for region in REGIONS:
			var point := _screen(_position(region[0]))
			if point.y > 155 and point.y < size.y - 103:
				var inset := Vector2(62, -8)
				draw_string_outline(Ui.SERIF, point - inset, region[1], HORIZONTAL_ALIGNMENT_CENTER, 124, 13,
					3, Color("#203746"))
				draw_string(Ui.SERIF, point - inset, region[1], HORIZONTAL_ALIGNMENT_CENTER, 124, 13,
					Color("#f6e5c8"))
		return
	for id in _labels:
		var marker: Button = _labels[id]
		if marker.visible:
			var color := Color("#f3dcea")
			if _data["cities"].has(id):
				color = Color("#ffedc8") if _is_capital(id) else Color("#f9e9d1")
				if _data["seats"].has("2"):
					color = _owner_color(id)
			else:
				color = _bot_tint(id).lightened(0.35)
			_draw_name(marker.text, marker.get_rect().get_center(), color)


func _draw_name(caption: String, target: Vector2, color: Color) -> void:
	var width := minf(size.x - 8.0, Ui.SANS.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 14)
	var origin := Vector2(clampf(target.x - width * 0.5, 3.0, maxf(3.0, size.x - width - 3.0)), target.y - 11)
	draw_style_box(_nameplate, Rect2(origin, Vector2(width, 22)))
	draw_string(Ui.SANS, origin + Vector2(0, 15), caption, HORIZONTAL_ALIGNMENT_CENTER, width, 13, color)


func _hex(point: Vector2, scale_factor: float, closed := false) -> PackedVector2Array:
	var path := PackedVector2Array()
	for tip in _corners:
		path.append(point + tip * scale_factor)
	if closed:
		path.append(path[0])
	return path


func _owner_color(city: String) -> Color:
	if _data.get("seats", {}).has("2"):
		return SEAT_TINTS[_data["cities"][city]["seat"]]
	return TERRITORY_TINTS[0] if city == Map.ORIGIN else TERRITORY_TINTS[1 + posmod(city.hash(), 3)]


func _is_capital(id: String) -> bool:
	var seat: String = _data.get("cities", {}).get(id, {}).get("seat", "")
	return _data.get("seats", {}).get(seat, {}).get("capital", "") == id


func _anchor() -> Vector2:
	return size * Vector2(0.50, 0.47)


func _position(cell: Vector2i) -> Vector2:
	return Vector2(SQRT_THREE * (cell.x + cell.y * 0.5), 1.5 * cell.y * PITCH) * CELL


func _surface(cell: Vector2i) -> Vector2:
	return _position(cell) - Vector2(0, float(_heights.get(cell, 0.0)))


func _screen(position: Vector2) -> Vector2:
	return _anchor() + (position - _center) * _view_scale()


func _world(position: Vector2) -> Vector2:
	return _center + (position - _anchor()) / _view_scale()


func _view_scale() -> Vector2:
	var stretch := lerpf(1.34, 1.0, smoothstep(0.14, 0.31, _zoom))
	return Vector2(1.0, stretch) * _zoom


func _cell_at(position: Vector2) -> Vector2i:
	var point := _world(position)
	var base := _ground_cell(point)
	if _zoom < 0.23:
		return base
	var front := base
	var best_row := -INF
	for step: Vector2i in [Vector2i.ZERO] + Map.NEIGHBORS:
		var cell := base + step
		if not _heights.has(cell) or not _covers_point(cell, point):
			continue
		if cell.y > best_row:
			best_row = cell.y
			front = cell
	return front


func _covers_point(cell: Vector2i, point: Vector2) -> bool:
	var surface := _surface(cell)
	if Geometry2D.is_point_in_polygon(point, _hex(surface, 1.001)):
		return true
	for side in [2, 3]:
		var drop := _cliff_drop(cell, side)
		if drop >= 1.75 and Geometry2D.is_point_in_polygon(point, _cliff_face(surface, side, drop)):
			return true
	return false


func _ground_cell(position: Vector2) -> Vector2i:
	var point := position / (Vector2(1.0, PITCH) * CELL)
	var q := point.x / SQRT_THREE - point.y / 3.0
	var r := 2.0 * point.y / 3.0
	var s := -q - r
	var x := roundi(q)
	var y := roundi(r)
	var z := roundi(s)
	if absf(x - q) > maxf(absf(y - r), absf(z - s)):
		x = -y - z
	elif absf(y - r) > absf(z - s):
		y = -x - z
	return Vector2i(x, y)


func _minimum_zoom() -> float:
	var diameter := 2.0 * CELL * (Map.RADIUS + 1)
	return maxf(0.015, minf((size.x - 16) / (diameter * SQRT_THREE), (size.y - 140) / (diameter * 1.5 * PITCH * 1.34)))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_pointer(event.position, event.pressed)
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom_at(event.position, 1.17 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.855)
		accept_event()
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and _pointer_down:
		_pan(event.position, event.relative)
		accept_event()
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_pointer(event.position, true)
			else:
				_dragged = true
		else:
			_touches.erase(event.index)
			if _touches.is_empty():
				_dragged = _dragged or event.canceled
				_pointer(event.position, false)
		accept_event()
	elif event is InputEventScreenDrag and _touches.has(event.index):
		if _touches.size() == 2:
			var former := _touches.values()
			var previous: float = former[0].distance_to(former[1])
			_touches[event.index] = event.position
			var now := _touches.values()
			var distance: float = now[0].distance_to(now[1])
			if previous > 4.0 and distance > 4.0:
				_zoom_at((now[0] + now[1]) * 0.5, distance / previous)
		else:
			_touches[event.index] = event.position
			_pan(event.position, event.relative)
		accept_event()


func _zoom_at(point: Vector2, ratio: float) -> void:
	var before := _world(point)
	_zoom = clampf(_zoom * ratio, _minimum_zoom(), 1.28)
	_center += before - _world(point)
	_limit_camera()


func _pan(point: Vector2, relative: Vector2) -> void:
	_dragged = _dragged or point.distance_to(_starting) >= 8.0
	if _dragged:
		_center -= relative / _view_scale()
		_limit_camera()


func _limit_camera() -> void:
	var bounds := Vector2(SQRT_THREE, 1.5 * PITCH) * CELL * Map.RADIUS
	_center = _center.clamp(-bounds, bounds)
	_refresh()


func _pointer(point: Vector2, down: bool) -> void:
	if down:
		_pointer_down = true
		_dragged = false
		_starting = point
		return
	if not _pointer_down:
		return
	_pointer_down = false
	if _dragged:
		return
	for id: String in _data.get("kingdoms", {}):
		if _bot_badge(id).has_point(point):
			location_selected.emit(id)
			return
	for id in _deposit_markers:
		if _deposit_markers[id].has_point(point):
			location_selected.emit(id)
			return
	var structure := _feature_at(_world(point))
	if not structure.is_empty():
		location_selected.emit(structure)
		return
	var picked := _cell_at(point)
	var target := Map.key(picked)
	for id in _labels:
		var marker: Button = _labels[id]
		if marker.visible and marker.get_rect().has_point(point) and (target == id or point.distance_to(screen_for_cell(target)) > 18.0):
			location_selected.emit(id)
			return
	if not Map.valid(target):
		location_selected.emit("")
	elif _zoom < 0.23:
		focus_cell(target)
	else:
		location_selected.emit(target)
