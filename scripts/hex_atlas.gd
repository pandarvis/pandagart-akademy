extends Control
## Native canvas atlas. The camera moves retained terrain strips under the dynamic layers.

signal location_selected(id: String)

const Map = preload("res://scripts/territory_map.gd")
const Territory = preload("res://scripts/territory.gd")
const Ui = preload("res://scripts/ui.gd")
const SafeArea = preload("res://scripts/safe_area.gd")
const Art = preload("res://scripts/hex_atlas_art.gd")
const CELL := 64.0
const SQRT_THREE := 1.7320508075688772
const PITCH := 0.72
const DEFAULT_ZOOM := 0.80
const WATER := Color("#203746")
const Influence = preload("res://scripts/territory_influence.gd")
const TERRAIN_COLORS := {
	"plaine": Color("#89966e"), "foret": Color("#597a62"), "colline": Color("#898b74"),
	"montagne": Color("#737c8b"), "lande": Color("#82778a"), "eau": Color("#477687"),
}
const ELEVATION := {"plaine": 3.5, "foret": 8.0, "colline": 22.0, "montagne": 33.0, "lande": 9.5, "eau": -10.0}
const STRIP_LENGTH := 4
const TERRITORY_TINTS := [Color("#eacc86"), Color("#82d1bd"), Color("#c7b2e7"), Color("#dfa690")]
const SEAT_TINTS := {"1": Color("#eacc86"), "2": Color("#82d1bd")}
const KINGDOM_TINT := Color("#d3accd")
const UNSTABLE_TINT := Color("#efb09f")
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
var _flat_cells: Array[Vector2i] = []
var _strip_cells: Array[Vector2i] = []
var _flat: Node2D
var _relief: Node2D
var _details: Node2D
var _currents: Node2D
var _clouds: Node2D
var _cloud_material := ShaderMaterial.new()
var _river_cells: Array[Vector2i] = []
var _ambient_phase := 0.0
var _ambient_left := 0.0
var _ambient_tick := 0.0
var _ambient_allowed := false
var _application_paused := false
var _route_stamp := -1
var _zones: Node2D
var _roads: Node2D
var _borders: Node2D
var _lands: Node2D
var _structures: Node2D
var _orders: Node2D
var _marches: Node2D
var _deposits: Node2D
var _captions: Node2D
var _markers: Node2D
var _strips := {}
var _strokes := ShaderMaterial.new()
var _landform_draws := 0
var _deposit_draws := 0
var _world_window := Rect2()
var _last_zoom := 0.0
var _layout_pending := false
var _deposit_resources: Dictionary[Vector2i, String] = {}
var _colors_table: Dictionary = {}
var _terrain_table: Dictionary = {}
var _heights: Dictionary = {}
var _essence_deposits := Map.essence_deposits()
var _deposit_markers: Dictionary[String, Rect2] = {}
var _deposit_hitboxes: Dictionary[String, Rect2] = {}
var _deposit_origin := Vector2.ZERO
var _deposit_glyphs: Art.DepositGlyphs
var _art: Art
var _ink: Art.Ink
var _map_features := {}
var _sorted_features: Array = []
var _claim_stamp := -1
var _painted_claim_stamp := -1
var _order_stamp := -1
var _deposit_stamp := -1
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
var _double_tap := false
var _dragged := false
var _touches := {}
var safe_insets := Vector4i.ZERO:
	set(value):
		safe_insets = value
		_refresh()


func _ready() -> void:
	name = "CarteHexagonale"
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_nameplate = Ui.box(Color("#253243f5"), Color("#b7ab9388"), 6)
	for i in 6:
		var point := Vector2.from_angle(PI * float(i) / 3.0 - PI * 0.5) * CELL
		_corners.append(point * Vector2(1.0, PITCH))
	_prepare_terrain()
	_flat = _layer(_draw_flat)
	_relief = _layer()
	_details = _layer()
	_currents = _layer(_draw_currents)
	_clouds = _layer(func() -> void: _clouds.draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE))
	_cloud_material.shader = preload("res://scripts/atlas_clouds.gdshader")
	_clouds.material = _cloud_material
	_clouds.hide()
	_currents.hide()
	_zones = _layer(_draw_zones)
	_roads = _layer()
	_borders = _layer()
	_lands = _layer(_draw_lands)
	_structures = _layer()
	_orders = _layer(_draw_claim_orders)
	_marches = _layer(_draw_war_paths)
	_deposits = _layer(_draw_deposit_layer)
	_captions = _layer(_draw_captions)
	_markers = _layer(_draw_markers)
	var stroke_shader := Shader.new()
	stroke_shader.code = """
shader_type canvas_item;
uniform float stroke_scale = 1.0;
void vertex() {
	if (UV.x > 16.0) {
		VERTEX += (UV - vec2(32.0, 0.0)) * (stroke_scale - 1.0);
	}
}
"""
	_strokes.shader = stroke_shader
	for layer in [_relief, _roads, _borders, _lands, _orders]:
		layer.material = _strokes
	_sync_labels()
	_center = _home_center()
	resized.connect(_refresh)
	visibility_changed.connect(_watch_ambience)
	_watch_ambience()
	_refresh()


func sync(atlas: Dictionary, seat: String, selected: String) -> void:
	if is_node_ready():
		_watch_ambience()
	_data = atlas
	var capitals := []
	var pending := {}
	var orders := []
	for player: Dictionary in atlas["seats"].values():
		capitals.append(player["capital"])
		orders.append([player["claims"], player["work"]])
		for claim: Dictionary in player["claims"].values():
			pending[claim["tile"]] = true
	var names := {}
	for id in atlas["cities"]:
		names[id] = [atlas["cities"][id]["name"], atlas["cities"][id]["seat"]]
	for id in atlas["kingdoms"]:
		names[id] = [atlas["kingdoms"][id]["name"], atlas["kingdoms"][id]["faction"], atlas["kingdoms"][id]["id"]]
	var stamp := hash([atlas["tiles"], names, atlas["bot_tiles"], capitals])
	var claim_stamp := hash([stamp, pending, seat])
	var changed := stamp != _stamp
	if changed:
		_stamp = stamp
		_map_features = _features()
		_sorted_features = _paint_order(_map_features)
	if changed and is_node_ready():
		_sync_labels()
		_refresh()
	if claim_stamp != _claim_stamp:
		_claim_stamp = claim_stamp
		_seat = seat
		_claimable.clear()
		_protected.clear()
		var data := Territory.seat_view(atlas, seat, false)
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
			_refresh()
	var selected_changed := selected != _selected
	_selected = selected
	var order_stamp := hash(orders)
	if is_node_ready():
		if selected_changed:
			_lands.queue_redraw()
		if order_stamp != _order_stamp:
			_orders.queue_redraw()
	_order_stamp = order_stamp


func sync_caravans(routes: Array) -> void:
	var destinations := {}
	for route: Dictionary in routes:
		var id: String = route["destination"]
		destinations[id] = true
	if destinations != _caravan_destinations:
		_caravan_destinations = destinations
		if is_node_ready():
			_markers.queue_redraw()


func sync_wars(wars: Dictionary) -> void:
	var armies: Array[Dictionary] = []
	var routes := []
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
				var route := path.slice(step)
				routes.append([cell, route, trip["seat"]])
				armies.append({"cell": cell, "path": route, "seat": trip["seat"],
					"fraction": clampf(float(trip.get("fraction", 0.0)), 0.0, 1.0),
					"strength": int(trip.get("strength", -1))})
	var route_stamp := hash(routes)
	if route_stamp != _route_stamp:
		_route_stamp = route_stamp
		if is_node_ready():
			_marches.queue_redraw()
			_wake_ambience()
	if _army_markers != armies or _besieged != besieged:
		_army_markers = armies
		_besieged = besieged
		if is_node_ready():
			_markers.queue_redraw()
	if _war_zone != zone:
		_war_zone = zone
		if is_node_ready():
			_zones.queue_redraw()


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


func is_gesture_active() -> bool:
	return _pointer_down or not _touches.is_empty()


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


func _prepare_terrain() -> void:
	for r in range(-Map.RADIUS, Map.RADIUS + 1):
		for q in range(maxi(-Map.RADIUS, -r - Map.RADIUS), mini(Map.RADIUS, Map.RADIUS - r) + 1):
			var coords := Vector2i(q, r)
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


func _make_flat_mesh(cells: Array[Vector2i]) -> ArrayMesh:
	var vertices := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for coord in cells:
		var middle := _position(coord)
		var tint: Color = _colors_table[coord]
		var start := vertices.size()
		vertices.append(middle)
		colors.append(tint.lightened(0.034))
		for i in 6:
			vertices.append(middle + _corners[i])
			colors.append(tint)
		# Duplicate the boundary corners where one face is shaded and the next is not.
		for i in range(2, 6):
			vertices.append(middle + _corners[i])
			colors.append(tint.darkened(0.045))
		for face in 6:
			var first := 7 + face - 2 if face in [2, 3, 4] else 1 + face
			var second := first + 1 if face != 5 else 1
			indices.append(start)
			indices.append(start + first)
			indices.append(start + second)
	var mesh := ArrayMesh.new()
	if not indices.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	return mesh


func _layer(paint := Callable()) -> Node2D:
	var layer := Node2D.new()
	if paint.is_valid():
		layer.draw.connect(paint)
	add_child(layer)
	return layer


func render_cache_stats() -> Dictionary:
	return {
		"terrain_cells": _flat_cells.size(),
		"landform_draws": _landform_draws,
		"deposit_draws": _deposit_draws,
	}


func _exit_tree() -> void:
	for strip: Dictionary in _strips.values():
		_free_strip(strip)
	_strips.clear()


func _free_strip(strip: Dictionary) -> void:
	for key in ["relief", "details", "structures", "roads", "borders"]:
		if strip.has(key):
			RenderingServer.free_rid(strip[key])


func _strip_item(parent: Node2D, order: int) -> RID:
	var item := RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(item, parent.get_canvas_item())
	RenderingServer.canvas_item_set_draw_index(item, order)
	RenderingServer.canvas_item_set_use_parent_material(item, true)
	return item


func _refresh_strips(cells: Array[Vector2i]) -> void:
	var visible_strips := {}
	if _zoom >= 0.23:
		for coord in cells:
			var key := Vector2i(floori(float(coord.x) / STRIP_LENGTH), coord.y)
			visible_strips[key] = true
	for key in _strips.keys():
		if not visible_strips.has(key):
			_free_strip(_strips[key])
			_strips.erase(key)

	var cliffs := _zoom >= 0.37
	var roads := _zoom >= 0.36
	var occupied: Dictionary = _data.get("tiles", {})
	for key: Vector2i in visible_strips:
		var order := (key.y + Map.RADIUS) * 100 + key.x + Map.RADIUS
		var strip: Dictionary = _strips.get(key, {})
		if strip.is_empty():
			strip = {"relief": _strip_item(_relief, order), "details": _strip_item(_details, order)}
			_strips[key] = strip
		elif (strip["cliffs"] == cliffs and strip["stage"] == _stamp
				and strip["roads_stamp"] == _claim_stamp and strip["show_roads"] == roads):
			continue
		strip["stage"] = _stamp
		strip["roads_stamp"] = _claim_stamp
		strip["show_roads"] = roads
		var row: Array[Vector2i] = []
		var features := []
		var built := 0
		for i in STRIP_LENGTH:
			var coord := Vector2i(key.x * STRIP_LENGTH + i, key.y)
			if not _heights.has(coord):
				continue
			row.append(coord)
			var id := Map.key(coord)
			if Map.KINGDOMS.has(id) or not String(occupied.get(id, {}).get("building", "")).is_empty():
				built |= 1 << (row.size() - 1)
			if _map_features.has(id):
				var plot: Dictionary = occupied.get(id, {})
				var tint := _owner_color(plot["city"]) if not plot.is_empty() else _bot_tint(id)
				features.append([id, _map_features[id], plot.get("level"), plot.get("damaged"), tint, _protected.has(id)])
		if strip.get("cliffs") != cliffs:
			strip["cliffs"] = cliffs
			RenderingServer.canvas_item_clear(strip["relief"])
			_ink = Art.Ink.new(strip["relief"], true)
			for coord in row:
				_draw_landform(coord, 1.0 / DEFAULT_ZOOM)
			_ink.flush()
			_landform_draws += 1
		var detail_key := built if _zoom >= 0.37 else -1
		if strip.get("built") != detail_key:
			strip["built"] = detail_key
			RenderingServer.canvas_item_clear(strip["details"])
			if detail_key >= 0:
				_ink = Art.Ink.new(strip["details"])
				_art = Art.new(_ink)
				for i in row.size():
					var coord := row[i]
					_art.ground_detail(_surface(coord), coord, _terrain_table[coord], _colors_table[coord],
						(built & (1 << i)) != 0)
				_ink.flush()
		var feature_stamp := hash(features)
		if strip.get("feature_stamp", -1) != feature_stamp:
			strip["feature_stamp"] = feature_stamp
			if strip.has("structures"):
				RenderingServer.free_rid(strip["structures"])
				strip.erase("structures")
			if not features.is_empty():
				strip["structures"] = _strip_item(_structures, order)
				_paint_structures(strip["structures"], features, occupied)
		_refresh_land_strip(strip, row, order, roads)
	_ink = null
	_art = null


func _refresh_land_strip(strip: Dictionary, row: Array[Vector2i], order: int, roads: bool) -> void:
	var ownership: Dictionary = _data.get("tiles", {})
	var kingdoms: Dictionary = _data.get("kingdoms", {})
	var bot_tiles: Dictionary = _data.get("bot_tiles", {})
	var lands := []
	var bot_lands := []
	var paths: Array[String] = []
	var claims: Array[String] = []
	var raids: Array[String] = []
	for cell in row:
		var id := Map.key(cell)
		if ownership.has(id):
			var plot: Dictionary = ownership[id]
			var city: String = plot["city"]
			var adjacent := []
			for step: Vector2i in Map.NEIGHBORS:
				var neighbor: Dictionary = ownership.get(Map.key(cell + step), {})
				adjacent.append([neighbor.get("city"), neighbor.get("building")])
			lands.append([id, city, _owner_color(city), adjacent, plot.has(Map.UNSTABLE_KEY), plot.get(Influence.WARNED, false)])
			if roads and not String(plot["building"]).is_empty():
				paths.append(id)
		elif kingdoms.has(id) or bot_tiles.has(id):
			var capital: String = bot_tiles.get(id, id)
			var neighbors := []
			for step: Vector2i in Map.NEIGHBORS:
				var neighbor := Map.key(cell + step)
				neighbors.append(bot_tiles.get(neighbor, neighbor if kingdoms.has(neighbor) else "") == capital)
			bot_lands.append([id, _bot_tint(id), capital, neighbors])
		if roads and _claimable.has(id):
			claims.append(id)
		if roads and id in Map.RAID_SITES:
			raids.append(id)
	var border_stamp := hash([lands, bot_lands, _data.get("seats", {}).size()])
	if strip.get("border_stamp", -1) != border_stamp:
		strip["border_stamp"] = border_stamp
		var item := _reset_strip_layer(strip, "borders", _borders, order, not lands.is_empty() or not bot_lands.is_empty())
		if item.is_valid():
			_ink = Art.Ink.new(item, true)
			for entry: Array in lands:
				_owned_border(entry[0], _surface(Map.coordinates(entry[0])), entry[1], entry[2], 1.0 / DEFAULT_ZOOM, entry[4], entry[5])
			for entry: Array in bot_lands:
				_draw_bot_land(entry[0], _surface(Map.coordinates(entry[0])), kingdoms, bot_tiles, 1.0 / DEFAULT_ZOOM)
			_ink.flush()
	var road_stamp := hash([paths, lands if not paths.is_empty() else [], claims, raids])
	if strip.get("road_stamp", -1) != road_stamp:
		strip["road_stamp"] = road_stamp
		var item := _reset_strip_layer(strip, "roads", _roads, order,
			not paths.is_empty() or not claims.is_empty() or not raids.is_empty())
		if item.is_valid():
			_ink = Art.Ink.new(item, true)
			_draw_paths(paths)
			_draw_claimable(claims, raids, 1.0 / DEFAULT_ZOOM)
			_ink.flush()


func _reset_strip_layer(strip: Dictionary, key: String, layer: Node2D, order: int, has_content: bool) -> RID:
	if strip.has(key):
		if has_content:
			RenderingServer.canvas_item_clear(strip[key])
		else:
			RenderingServer.free_rid(strip[key])
			strip.erase(key)
	elif has_content:
		strip[key] = _strip_item(layer, order)
	return strip.get(key, RID())


func _paint_structures(item: RID, features: Array, occupied: Dictionary) -> void:
	var ink := Art.Ink.new(item)
	var art := Art.new(ink)
	var cities: Dictionary = _data.get("cities", {})
	var kingdoms: Dictionary = _data.get("kingdoms", {})
	for feature: Array in features:
		var id: String = feature[0]
		var point := _surface(Map.coordinates(id))
		if cities.has(id) or kingdoms.has(id):
			art.settlement(point, feature[4], feature[1])
		else:
			var plot: Dictionary = occupied[id]
			art.building(point, plot, feature[4])
			if feature[5] and plot["building"] != "fortin":
				var marker := point + Vector2(29, -18)
				ink.draw_circle(marker, 8.0, Color("#243d3c"))
				ink.draw_texture_rect(Ui.image("lock"), Rect2(marker - Vector2.ONE * 5.5, Vector2.ONE * 11.0), false, Ui.MOSS)
	ink.flush()


func _refresh() -> void:
	if not is_inside_tree():
		return
	_wake_ambience()
	var safe := SafeArea.bounds(size, safe_insets)
	for id in _labels:
		var marker: Button = _labels[id]
		var point := screen_for_cell(id)
		var bourg: bool = _data["cities"].has(id) and not _is_capital(id)
		var threshold := 0.47 if bourg else 0.41
		marker.visible = (_zoom >= threshold and point.x >= 16 and point.x <= size.x - 16
			and point.y >= 147 and point.y <= size.y - 130)
		if marker.visible:
			marker.size = marker.get_combined_minimum_size()
			var left := safe.position.x + 4.0
			var position_x := clampf(point.x - marker.size.x * 0.5, left, maxf(left, safe.end.x - marker.size.x - 4.0))
			var lane := 9.0 if _is_capital(id) else -54.0 - 37.0 * _zoom
			if bourg:
				lane = 8.0
			marker.position = Vector2(position_x, point.y + lane).round()
			marker.visible = safe.encloses(marker.get_rect())
	if not _layout_pending:
		_layout_pending = true
		_layout_camera.call_deferred()


func _layout_camera() -> void:
	_layout_pending = false
	if not is_inside_tree() or _flat == null:
		return
	var scale_vector := _view_scale()
	var scene := Transform2D(0.0, scale_vector, 0.0, _anchor() - _center * scale_vector)
	var camera_window := Rect2(_world(Vector2.ZERO), size / scale_vector)
	var needed := camera_window.grow(CELL * 1.20)
	var zoom_changed := not is_equal_approx(_last_zoom, _zoom)
	var view_band_changed := (_last_zoom < 0.23) != (_zoom < 0.23)
	var window_changed := (not _world_window.encloses(needed)
		or _world_window.size.x > needed.size.x * 1.35 + CELL * 2.0 or view_band_changed)
	var stage_changed := _deposit_stamp != _stamp
	if window_changed:
		_world_window = needed.grow(CELL * 1.25)
		var cells := _visible_cells(_world_window)
		if cells != _flat_cells or view_band_changed:
			_flat_cells = cells
			_river_cells.clear()
			if _zoom >= .23:
				for coord in cells:
					if _terrain_table[coord] == "eau" and Map.is_river(coord):
						_river_cells.append(coord)
			_currents.queue_redraw()
			_terrain_mesh = _make_flat_mesh(cells)
			_flat.queue_redraw()
	for layer in [_flat, _relief, _details, _zones, _roads, _borders, _lands, _structures, _orders]:
		layer.transform = scene
	_currents.transform = scene
	_cloud_material.set_shader_parameter("world_origin", camera_window.position)
	_cloud_material.set_shader_parameter("world_per_pixel", Vector2.ONE / scale_vector)
	_clouds.queue_redraw()
	_strokes.set_shader_parameter("stroke_scale", DEFAULT_ZOOM / _zoom)
	var cells_for_strips: Array[Vector2i] = []
	if _zoom >= 0.23:
		cells_for_strips = _visible_cells(needed)
	if (cells_for_strips != _strip_cells or stage_changed or _painted_claim_stamp != _claim_stamp
			or (_last_zoom >= 0.37) != (_zoom >= 0.37) or (_last_zoom >= 0.36) != (_zoom >= 0.36)):
		_strip_cells = cells_for_strips
		_refresh_strips(_strip_cells)
		_painted_claim_stamp = _claim_stamp
	if window_changed or stage_changed or (_last_zoom < (1.0 / 6.0)) != (_zoom < (1.0 / 6.0)):
		_lands.queue_redraw()
		_orders.queue_redraw()
	if window_changed:
		_zones.queue_redraw()
	if window_changed or zoom_changed or stage_changed:
		_deposits.queue_redraw()
	else:
		_deposits.position = scene.origin - _deposit_origin
		_update_deposit_hits()
	_last_zoom = _zoom
	_deposit_stamp = _stamp
	_marches.queue_redraw()
	_captions.queue_redraw()
	_markers.queue_redraw()
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), WATER)


## Après dix secondes d’observation immobile, la dernière pose est conservée.
## Une nouvelle caméra, un ordre, une étape ou le retour au premier plan la réveille.
func ambient_active() -> bool:
	return is_processing() and _ambient_allowed and _ambient_left > 0.0


func _watch_ambience() -> void:
	if not is_instance_valid(_clouds):
		return
	var allowed := is_visible_in_tree() and not _application_paused and Ui.Motion.has_movement() and not Ui.Motion.power_saving()
	if allowed == _ambient_allowed:
		return
	_ambient_allowed = allowed
	_clouds.visible = allowed
	_currents.visible = allowed
	if allowed:
		_wake_ambience()
	else:
		_ambient_left = 0.0
		set_process(false)
		_markers.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_RESUMED:
		_application_paused = what == NOTIFICATION_APPLICATION_PAUSED
		_watch_ambience()


func _wake_ambience() -> void:
	if _ambient_allowed:
		_ambient_left = 10.0
		set_process(true)


func _process(delta: float) -> void:
	if not _ambient_allowed:
		set_process(false)
		return
	_ambient_left -= delta
	_ambient_tick += delta
	if _ambient_tick >= 1.0 / 15.0:
		_watch_ambience()
		if not _ambient_allowed:
			return
		_ambient_phase += _ambient_tick
		_ambient_tick = 0.0
		_cloud_material.set_shader_parameter("phase", _ambient_phase)
		if not _river_cells.is_empty():
			_currents.queue_redraw()
		if not _army_markers.is_empty():
			_markers.queue_redraw()
	if _ambient_left <= 0.0:
		set_process(false)


func _draw_currents() -> void:
	if not _ambient_allowed:
		return
	for coord in _river_cells:
		var middle := _surface(coord)
		var lower := Vector2i(Map.river_column(coord.y + 1), coord.y + 1)
		var direction := (_position(lower) - _position(coord)).normalized()
		var perpendicular := direction.orthogonal()
		for j in 3:
			var progress := fposmod(_ambient_phase * .29 + coord.y * .37 + j * .34, 1.0)
			var center := middle + direction * lerpf(-23, 23, progress) + perpendicular * (j - 1) * 12.0
			var fade := sin(progress * PI)
			var tone := Color(.66, .90, .93, fade * .67)
			_currents.draw_polyline(PackedVector2Array([center - direction * 7.0, center + perpendicular * 1.7,
				center + direction * 6.0]), tone, 2.0, true)


func _draw_flat() -> void:
	if _terrain_mesh != null and _terrain_mesh.get_surface_count() > 0:
		_flat.draw_mesh(_terrain_mesh, null)


func _draw_zones() -> void:
	var ink := Art.Ink.new(_zones.get_canvas_item())
	for id: String in _war_zone:
		var point := _war_surface(id)
		if _world_window.has_point(point):
			ink.draw_colored_polygon(_hex(point, 0.97), Color("#f0af9639"))
	ink.flush()


func _draw_lands() -> void:
	var line := 1.0 / DEFAULT_ZOOM
	var ownership: Dictionary = _data.get("tiles", {})
	var cities: Dictionary = _data.get("cities", {})
	var visible := _world_window
	_ink = Art.Ink.new(_lands.get_canvas_item(), true)
	if _zoom < 0.23:
		for id in ownership:
			var point := _war_surface(id)
			if not cities.has(id) and visible.has_point(point):
				var dot := _owner_color(ownership[id]["city"])
				if ownership[id].has(Map.UNSTABLE_KEY):
					dot = UNSTABLE_TINT
				_ink.draw_circle(point, 2.25 * line, dot, true, -1.0, false, 12, true)
		var kingdoms: Dictionary = _data.get("kingdoms", {})
		var bot_tiles: Dictionary = _data.get("bot_tiles", {})
		for id: String in kingdoms.keys() + bot_tiles.keys():
			var point := _war_surface(id)
			if visible.has_point(point):
				_draw_bot_land(id, point, kingdoms, bot_tiles, line)
		for id in cities:
			var point := _war_surface(id)
			if visible.has_point(point):
				_ink.draw_circle(point, 3.65 * line, _owner_color(id), true, -1.0, false, 20, true)
	elif Map.valid(_selected):
		var origin := _surface(Map.coordinates(_selected))
		if visible.has_point(origin):
			_ink.draw_colored_polygon(_hex(origin, 0.97), Color("#eee1bb18"))
			_ink.draw_polyline(_hex(origin, 0.97, true), Color("#fcebc4"), 2.1 * line, true, true)
	_ink.flush()
	_ink = null


func _draw_claim_orders() -> void:
	_ink = Art.Ink.new(_orders.get_canvas_item(), true)
	for seat in _data.get("seats", {}):
		var tint: Color = SEAT_TINTS[seat] if _data["seats"].has("2") else Ui.GOLD
		_draw_orders(_data["seats"][seat], _world_window, 1.0 / DEFAULT_ZOOM, tint)
	_ink.flush()
	_ink = null


func _draw_deposit_layer() -> void:
	_deposit_draws += 1
	_deposit_origin = _screen(Vector2.ZERO)
	_deposits.position = Vector2.ZERO
	if _deposit_glyphs == null:
		_deposit_glyphs = Art.DepositGlyphs.new()
		_deposits.material = _deposit_glyphs.material
	var cells: Array[Vector2i] = []
	if _zoom >= 0.38:
		cells = _flat_cells
	_draw_deposits(cells, _data.get("tiles", {}), _data.get("cities", {}))
	_update_deposit_hits()


func _draw_captions() -> void:
	_art = Art.new(_captions)
	var kingdoms: Dictionary = _data.get("kingdoms", {})
	for id: String in kingdoms:
		var badge := _bot_badge(id)
		if Rect2(Vector2.ZERO, size).intersects(badge):
			var faction: Dictionary = Ui.BOT_FACTIONS[kingdoms[id]["faction"]]
			_art.faction_badge(badge, faction["emblem"], faction["tint"])
	_draw_titles()
	_art = null


func _draw_markers() -> void:
	_art = Art.new(_markers)
	var cities: Dictionary = _data.get("cities", {})
	var viewport := Rect2(Vector2.ZERO, size).grow(12)
	for id: String in _caravan_destinations:
		if not cities.has(id):
			continue
		var marker := screen_for_cell(id) + Vector2(18, 8)
		if not viewport.has_point(marker):
			continue
		_markers.draw_circle(marker, 10.0, Ui.HUD)
		_markers.draw_arc(marker, 10.0, 0.0, TAU, 22, Ui.GOLD, 1.0, true)
		_markers.draw_texture_rect(Ui.image("marché"), Rect2(marker - Vector2(7, 7), Vector2(14, 14)), false, Ui.GOLD)
	_draw_war_markers()
	_art = null


func _war_surface(id: String) -> Vector2:
	var coords := Map.coordinates(id)
	return _surface(coords) if _zoom >= 0.23 else _position(coords)


func _draw_war_paths() -> void:
	var viewport := Rect2(Vector2.ZERO, size).grow(14)
	for army: Dictionary in _army_markers:
		var path: Array = army["path"]
		var tint: Color = SEAT_TINTS.get(army["seat"], KINGDOM_TINT)
		for i in range(1, path.size()):
			var start := _screen(_war_surface(path[i - 1]))
			var finish := _screen(_war_surface(path[i]))
			if not viewport.intersects(Rect2(start, finish - start).abs().grow(3)):
				continue
			_marches.draw_dashed_line(start, finish, Ui.HUD, 3.8, 6.0, true, true)
			_marches.draw_dashed_line(start, finish, tint, 1.8, 6.0, true, true)


func _draw_war_markers() -> void:
	var viewport := Rect2(Vector2.ZERO, size).grow(14)
	for id: String in _besieged:
		var point := _screen(_war_surface(id)) + Vector2(13, -7)
		if viewport.has_point(point):
			_art.siege_marker(point)
	var overlaps := {}
	for army: Dictionary in _army_markers:
		var cell: String = army["cell"]
		var stack := int(overlaps.get(cell, 0))
		overlaps[cell] = stack + 1
		var offset := Vector2(0, 9) + Vector2((stack % 3) * 13, floori(stack / 3.0) * 11)
		var tint: Color = SEAT_TINTS.get(army["seat"], KINGDOM_TINT)
		var path: Array = army["path"]
		var confirmed := _screen(_war_surface(cell))
		var direction := Vector2.RIGHT
		if path.size() > 1:
			var next := _screen(_war_surface(path[1]))
			direction = (next - confirmed).normalized()
			confirmed = confirmed.lerp(next, army["fraction"])
		var point := confirmed + offset
		if viewport.has_point(point):
			var strength := int(army["strength"])
			if _zoom >= .36:
				_art.marching_company(point, direction, tint, strength, _ambient_phase if _ambient_allowed else 0.0)
			else:
				_art.army_marker(point, tint)


func _draw_deposits(cells: Array[Vector2i], ownership: Dictionary, cities: Dictionary) -> void:
	_deposit_hitboxes.clear()
	var markers := []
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
			_add_deposit_marker(markers, point, id, _deposit_resource(coord, id), ownership)
	for id in _essence_deposits:
		if not _world_window.has_point(_war_surface(id)):
			continue
		var point := screen_for_cell(id)
		if _zoom >= 0.38:
			point += Vector2(26, 22) * _view_scale()
		_add_deposit_marker(markers, point, id, _essence_deposits[id]["resource"], ownership)
	_deposit_glyphs.paint(_deposits.get_canvas_item(), _zoom, markers)


func _update_deposit_hits() -> void:
	_deposit_markers.clear()
	var viewport := Rect2(Vector2.ZERO, size).grow(18)
	for id in _deposit_hitboxes:
		var hit: Rect2 = _deposit_hitboxes[id]
		hit.position += _deposits.position
		if viewport.has_point(hit.get_center()):
			_deposit_markers[id] = hit


func _deposit_resource(coord: Vector2i, id: String) -> String:
	if not _deposit_resources.has(coord):
		_deposit_resources[coord] = Map.deposit(id)["resource"]
	return _deposit_resources[coord]


func _add_deposit_marker(markers: Array, point: Vector2, id: String, resource: String, ownership: Dictionary) -> void:
	var tint := _owner_color(ownership[id]["city"]) if ownership.has(id) else _bot_tint(id)
	var radius := Art.deposit_radius(resource, tint, _zoom)
	markers.append([point, resource, tint])
	_deposit_hitboxes[id] = Rect2(point - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)


func _draw_orders(data: Dictionary, visible: Rect2, line: float, tint: Color) -> void:
	for claim: Dictionary in data["claims"].values():
		var id: String = claim["tile"]
		var origin := _surface(Map.coordinates(id))
		if visible.has_point(origin):
			var progress := clampf(1.0 - float(claim["remaining"]) / Territory.claim_effort(id), 0.0, 1.0)
			_ink.draw_arc(origin, 25.0, 0.0, TAU, 36, Color(tint, 0.5), 1.1 * line, true, true)
			_ink.draw_arc(origin, 25.0, -PI / 2.0, TAU * progress - PI / 2.0, 42, tint, 2.5 * line, true, true)
	for work: Dictionary in data["work"].values():
		var point := _surface(Map.coordinates(work["tile"]))
		if visible.has_point(point):
			_ink.draw_line(point + Vector2(-18, 18), point + Vector2(18, -18), tint, 1.8 * line, true, true)
			_ink.draw_line(point + Vector2(-18, -18), point + Vector2(18, 18), tint, 1.8 * line, true, true)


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
	for i in range(_sorted_features.size() - 1, -1, -1):
		var id: String = _sorted_features[i]
		var offset := point - _surface(Map.coordinates(id))
		if Art.footprint(_map_features[id], offset):
			return id
	return ""


func _draw_claimable(claims: Array[String], raids: Array[String], line: float) -> void:
	for id in claims:
		var point := _surface(Map.coordinates(id))
		_ink.draw_circle(point, 4.1 * line, Color("#e9cf92a5"), true, -1.0, false, 16, true)
		_ink.draw_arc(point, 9.0 * line, 0.0, TAU, 20, Color("#eadcaf73"), 0.9 * line, true, true)
	for id in raids:
		var marker := _surface(Map.coordinates(id)) + Vector2(29, -21)
		_ink.draw_colored_polygon(PackedVector2Array([marker + Vector2(0, -5), marker + Vector2(-6, 5),
			marker + Vector2(6, 5)]), Ui.ALERT)


func _visible_cells(visible: Rect2) -> Array[Vector2i]:
	var distance := CELL * 1.5 * PITCH
	var top := ceili(visible.position.y / distance)
	var bottom := floori(visible.end.y / distance)
	var cells: Array[Vector2i] = []
	for r in range(maxi(-Map.RADIUS, top), mini(Map.RADIUS, bottom) + 1):
		var left := ceili(visible.position.x / (SQRT_THREE * CELL) - r * 0.5)
		var right := floori(visible.end.x / (SQRT_THREE * CELL) - r * 0.5)
		for q in range(maxi(left, maxi(-Map.RADIUS, -r - Map.RADIUS)), mini(right, mini(Map.RADIUS, Map.RADIUS - r)) + 1):
			cells.append(Vector2i(q, r))
	return cells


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
		_ink.draw_colored_polygon(_cliff_face(point, side, drop), cliff)
		if drop > 8.0 and _zoom >= 0.37:
			var seam := down * 0.39
			_ink.draw_line(a.lerp(b, 0.19) + seam, b.lerp(a, 0.12) + seam, cliff.lightened(0.21), 1.15 * line, true, true)
		_ink.draw_line(a + down, b + down, cliff.darkened(0.18), line, true, true)
	var sunlight := tint.lightened(0.115)
	var shaded := tint.darkened(0.115)
	_ink.draw_polygon(_hex(point, 1.005), PackedColorArray([sunlight, tint.lightened(0.02), shaded,
		shaded, tint.darkened(0.025), sunlight]))
	var seam := Color("#263c46").lerp(tint, 0.24)
	_ink.draw_polyline(_hex(point, 0.994, true), Color(seam, 0.44), 0.82 * line, true, true)
	if _terrain_table[coord] != "eau":
		_ink.draw_line(point + _corners[5] * 0.98, point + _corners[0] * 0.98, Color(sunlight, 0.66), 1.05 * line, true, true)


func _cliff_drop(cell: Vector2i, side: int) -> float:
	var offset: Vector2i = Map.NEIGHBORS[(7 - side) % 6]
	return float(_heights[cell]) - float(_heights.get(cell + offset, ELEVATION["eau"]))


func _cliff_face(point: Vector2, side: int, drop: float) -> PackedVector2Array:
	var a := point + _corners[side]
	var b := point + _corners[(side + 1) % 6]
	var down := Vector2(0, drop)
	return PackedVector2Array([a, b, b + down, a + down])


func _draw_paths(ids: Array[String]) -> void:
	var owned: Dictionary = _data.get("tiles", {})
	for id in ids:
		var plot: Dictionary = owned[id]
		if String(plot["building"]).is_empty():
			continue
		var cell := Map.coordinates(id)
		var start := _surface(cell)
		for i in 3:
			var next: Vector2i = cell + Map.NEIGHBORS[i]
			var neighbor: Dictionary = owned.get(Map.key(next), {})
			if neighbor.get("city") != plot["city"] or String(neighbor.get("building", "")).is_empty():
				continue
			var end := _surface(next)
			var bend := (start + end) * 0.5 + Vector2(7, 7)
			var path := PackedVector2Array([start, start.lerp(bend, 0.68), bend, bend.lerp(end, 0.35), end])
			_ink.draw_polyline(path, Color("#4c4d4666"), 7.5, true)
			_ink.draw_polyline(path, Color("#baa080"), 4.75, true)



func _owned_border(id: String, origin: Vector2, city: String, tint: Color, line: float, unstable := false, warned := false) -> void:
	if unstable:
		_unstable_land(origin, tint, line, warned)
		return
	_ink.draw_colored_polygon(_hex(origin, 0.985), Color(tint, 0.24 if _data["seats"].has("2") else 0.10))
	var coords := Map.coordinates(id)
	for side in 6:
		# With north at vertex zero, east is the second edge.
		var step: Vector2i = Map.NEIGHBORS[(7 - side) % 6]
		if _data["tiles"].get(Map.key(coords + step), {}).get("city") != city:
			var a := origin + _corners[side] * 0.985
			var b := origin + _corners[(side + 1) % 6] * 0.985
			_ink.draw_line(a, b, Color("#332e426e"), 3.5 * line, true, true)
			_ink.draw_line(a, b, tint, (2.1 if _data["seats"].has("2") else 1.5) * line, true, true)


## Case instable : couleur pâlie, hachures obliques et contour en tirets sur les six côtés.
func _unstable_land(origin: Vector2, tint: Color, line: float, warned: bool) -> void:
	# La simulation confirme l’alerte trois heures avant la perte.
	var faded := Color(tint.lerp(Color("#f4ead4"), 0.88), 0.68 if warned else 0.39)
	var outline := _hex(origin, 0.94)
	_ink.draw_colored_polygon(outline, faded)
	var hatch := Color("#8b5254") if warned else Color("#92685d")
	var reach := CELL * 1.1
	for step in range(-5, 6):
		var offset := Vector2(step * CELL * 0.24, 0.0)
		var stroke := PackedVector2Array([origin + offset + Vector2(-reach, reach) * 0.5 * Vector2(1.0, PITCH),
			origin + offset + Vector2(reach, -reach) * 0.5 * Vector2(1.0, PITCH)])
		for piece: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(stroke, outline):
			if piece.size() >= 2:
				_ink.draw_line(piece[0], piece[piece.size() - 1], hatch, 1.6 * line, true, true)
	for side in 6:
		var a := origin + _corners[side] * 0.94
		var b := origin + _corners[(side + 1) % 6] * 0.94
		for dash in 4:
			var start := a.lerp(b, dash / 4.0 + 0.04)
			var finish := a.lerp(b, dash / 4.0 + 0.17)
			_ink.draw_line(start, finish, Color("#332e426e"), 3.4 * line, true, true)
			_ink.draw_line(start, finish, UNSTABLE_TINT, 2.0 * line, true, true)


func _bot_tint(id: String) -> Color:
	var capital: String = _data.get("bot_tiles", {}).get(id, id)
	var bot: Dictionary = _data.get("kingdoms", {}).get(capital, {})
	return Color.TRANSPARENT if bot.is_empty() else Ui.BOT_FACTIONS[bot["faction"]]["tint"]


func _draw_bot_land(id: String, point: Vector2, kingdoms: Dictionary, bot_tiles: Dictionary, line: float) -> void:
	var tint := _bot_tint(id)
	_ink.draw_colored_polygon(_hex(point, 0.985), Color(tint, 0.31))
	var capital: String = bot_tiles.get(id, id)
	var coords := Map.coordinates(id)
	for side in 6:
		var neighbor := Map.key(coords + Map.NEIGHBORS[(7 - side) % 6])
		if bot_tiles.get(neighbor, neighbor if kingdoms.has(neighbor) else "") == capital:
			continue
		var close := _zoom >= 0.23
		_ink.draw_line(point + _corners[side] * 0.985, point + _corners[(side + 1) % 6] * 0.985,
			Color(tint, 0.75), line if close else minf(1.0 / _zoom, 6.0), true, close)


func _bot_badge(id: String) -> Rect2:
	var radius := 7.0 if _zoom < 0.23 else 10.0
	var point := screen_for_cell(id)
	if _zoom >= 0.23:
		point += Vector2(-33, -18) * _view_scale()
	return Rect2(point - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)


func _draw_titles() -> void:
	if _zoom < 0.23:
		var safe := SafeArea.bounds(size, safe_insets)
		for region in REGIONS:
			var point := _screen(_position(region[0]))
			if point.y > 155 and point.y < size.y - 103 \
					and (safe_insets == Vector4i.ZERO or safe.encloses(Rect2(point - Vector2(62, 13), Vector2(124, 26)))):
				var inset := Vector2(62, -8)
				_captions.draw_string_outline(Ui.SERIF, point - inset, region[1], HORIZONTAL_ALIGNMENT_CENTER, 124, 13,
					3, Color("#203746"))
				_captions.draw_string(Ui.SERIF, point - inset, region[1], HORIZONTAL_ALIGNMENT_CENTER, 124, 13,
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
	var safe := SafeArea.bounds(size, safe_insets)
	var width := minf(safe.size.x - 8.0, Ui.SANS.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 14)
	var left := safe.position.x + 3.0
	var origin := Vector2(clampf(target.x - width * 0.5, left, maxf(left, safe.end.x - width - 3.0)), target.y - 11)
	_captions.draw_style_box(_nameplate, Rect2(origin, Vector2(width, 22)))
	_captions.draw_string(Ui.SANS, origin + Vector2(0, 15), caption, HORIZONTAL_ALIGNMENT_CENTER, width, 13, color)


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
			_pointer(event.position, event.pressed, event.double_click)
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
				_pointer(event.position, true, event.double_tap)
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


func _pointer(point: Vector2, down: bool, double_tap := false) -> void:
	if down:
		_pointer_down = true
		_dragged = false
		_starting = point
		_double_tap = double_tap
		return
	if not _pointer_down:
		return
	_pointer_down = false
	if _dragged:
		return
	if safe_insets != Vector4i.ZERO and not SafeArea.bounds(size, safe_insets).has_point(point):
		return
	if _double_tap:
		if is_camera_offset():
			reset_camera()
		else:
			show_overview()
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
