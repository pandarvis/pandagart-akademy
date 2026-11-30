extends Control

signal location_selected(id: String)
signal camera_changed(moved: bool)

const Frontier = preload("res://scripts/frontier.gd")
const Ui = preload("res://scripts/ui.gd")
const START_SCALE := 0.55
const ZONES := [
	[Vector2(570, 840), Vector2(695, 550), "#344f56", "COURONNE DE SCHISTE"],
	[Vector2(1820, 820), Vector2(700, 535), "#4b505d", "LANDES DE VERRE"],
	[Vector2(1900, 1770), Vector2(648, 562), "#405b54", "BOIS DE BRUMELAC"],
	[Vector2(775, 1733), Vector2(640, 638), "#465d4f", "BOIS D’ARGENT"],
	[Vector2(1240, 2360), Vector2(770, 490), "#414f57", "MARCHES DU CERF"],
]
const RIVER := [Vector2(1480, 250), Vector2(1490, 439), Vector2(1373, 651), Vector2(1402, 872),
	Vector2(1558, 1008), Vector2(1470, 1257), Vector2(1371, 1379), Vector2(1360, 1545),
	Vector2(1241, 1785), Vector2(1280, 1960), Vector2(1430, 2240), Vector2(1390, 2485), Vector2(1512, 2845)]
const COLORS := {"1": Color("#e8c880"), "2": Color("#9bdeca"), "bot": Color("#c69fbd")}

var shared := false
var seat := "1"
var state: Dictionary = {}
var clock := 0
var _center := Frontier.HOME
var _zoom := START_SCALE
var _pins := {}
var _contours: Array[Array] = []
var _wood: PackedVector2Array
var _coast: PackedVector2Array
var _river: PackedVector2Array
var _press := Vector2.ZERO
var _held := false
var _moved := false
var _fingers := {}


func _ready() -> void:
	clip_contents = true
	_coast = _ring(Vector2(1350, 1460), Vector2(1250, 1335), 2.7)
	for zone in ZONES:
		var layers: Array[PackedVector2Array] = []
		for band in 7:
			layers.append(_ring(zone[0], zone[1] * (1.0 - band * 0.126), float(_contours.size()) + band * 0.12))
		_contours.append(layers)
	_river = _smooth(PackedVector2Array(RIVER))
	var rng := RandomNumberGenerator.new()
	rng.seed = 14088
	for i in 670:
		var point := Vector2(rng.randf_range(120, 2580), rng.randf_range(180, 2750))
		if Geometry2D.is_point_in_polygon(point, _coast) and _distance_to_city(point) > 58.0:
			_wood.append(point)
	for id in Frontier.CITIES:
		var city: Array = Frontier.CITIES[id]
		var pin := _add_pin(id, city[0], "cité")
		pin.add_theme_stylebox_override("normal", Ui.box(Color("#212e39f2"), _color(id), 9, 8, 5))
	for id in Frontier.SITES:
		var site: Array = Frontier.SITES[id]
		var pin := _add_pin(id, "", site[2])
		pin.accessibility_name = site[0]
	resized.connect(_reposition)
	_reposition()


func sync(data: Dictionary, current_time: int, current_seat: String, multiplayer_valley: bool) -> void:
	var repaint := state != data or seat != current_seat or shared != multiplayer_valley
	var old_time := clock
	state = data.duplicate(true)
	clock = current_time
	seat = current_seat
	shared = multiplayer_valley
	if repaint or int(old_time / 15.0) != int(clock / 15.0):
		_reposition()


func reset_camera() -> void:
	_center = Frontier.HOME
	_zoom = START_SCALE
	_reposition()


func show_overview() -> void:
	_center = Frontier.HOME
	_zoom = _overview_scale()
	_reposition()


func is_camera_offset() -> bool:
	return _center.distance_squared_to(Frontier.HOME) > 1.0 or not is_equal_approx(_zoom, START_SCALE)


func _add_pin(id: String, caption: String, symbol: String) -> Button:
	var pin := Ui.button(caption, false, symbol)
	pin.name = "Carte_" + id
	pin.custom_minimum_size = Vector2(44, 44)
	pin.add_theme_font_size_override("font_size", 13)
	pin.add_theme_constant_override("icon_max_width", 16)
	pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pin.pressed.connect(location_selected.emit.bind(id))
	add_child(pin)
	_pins[id] = pin
	return pin


func _reposition() -> void:
	for id in _pins:
		var pin: Button = _pins[id]
		var city := Frontier.CITIES.has(id)
		var position: Vector2 = Frontier.CITIES[id][1] if city else Frontier.SITES[id][1]
		var screen := _screen(position)
		pin.visible = (city and (shared or id != "2") and (_zoom >= 0.28 or id == seat) \
			or not city and _zoom >= 0.34) \
			and screen.x >= 22.0 and screen.x <= size.x - 22.0 and screen.y >= 133.0 and screen.y <= size.y - 94.0
		if not pin.visible:
			continue
		if not city:
			var owner := Frontier.owner(state, id, clock)
			pin.add_theme_stylebox_override("normal", Ui.box(Color("#1b2935e9"), _color(owner), 18, 7, 5))
			pin.add_theme_color_override("icon_normal_color", _color(owner) if not owner.is_empty() else Ui.MOSS)
		pin.size = pin.get_combined_minimum_size()
		pin.position = Vector2(clampf(screen.x - pin.size.x * 0.5, 5.0, maxf(5.0, size.x - pin.size.x - 5.0)),
			roundf(screen.y - pin.size.y * 0.5))
	queue_redraw()
	camera_changed.emit(is_camera_offset())


func _screen(point: Vector2) -> Vector2:
	return size * 0.5 + (point - _center) * _zoom


func _color(owner: String) -> Color:
	return COLORS.get(owner if owner in ["1", "2"] else ("bot" if not owner.is_empty() else ""), Color("#819b91"))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#1b3547"))
	if _coast.is_empty():
		return
	var view := Rect2(_center - size * 0.5 / _zoom, size / _zoom)
	var line := 1.0 / _zoom
	draw_set_transform(size * 0.5 - _center * _zoom, 0.0, Vector2.ONE * _zoom)
	draw_colored_polygon(_coast, Color("#536e5e"))
	draw_polyline(_coast, Color("#7b9d8d"), 3.1 * line, true)
	for index in _contours.size():
		var tint := Color(ZONES[index][2])
		var bands := _contours[index]
		draw_colored_polygon(bands[0], tint)
		for band in bands.size():
			draw_polyline(bands[band], tint.lightened(0.15 + band * 0.012), line * 0.78, true)
	for point in _wood:
		if view.has_point(point):
			var scale_tree := 13.0 + 9.0 * absf(sin(point.x * 0.81 + point.y))
			draw_colored_polygon(PackedVector2Array([point + Vector2(0, -scale_tree),
				point + Vector2(-scale_tree * 0.43, scale_tree * 0.41),
				point + Vector2(scale_tree * 0.43, scale_tree * 0.41)]), Color("#2d4c48"))
			draw_line(point, point + Vector2(0, scale_tree * 0.68), Color("#789283"), line)
	draw_polyline(_river, Color("#244652"), 24.0, true)
	draw_polyline(_river, Color("#548990"), 12.0, true)
	draw_polyline(_river, Color("#9bbbc0"), 1.9 * line, true)
	for id in ["aube", "cendres", "regain", "brume", "cerf", "silex"]:
		_route(Frontier.CITIES["1"][1], Frontier.CITIES[id][1], line)
	if shared:
		_route(Frontier.CITIES["1"][1], Frontier.CITIES["2"][1], line)
	for id in Frontier.SITES:
		var point: Vector2 = Frontier.SITES[id][1]
		if not view.grow(98).has_point(point):
			continue
		var owner := Frontier.owner(state, id, clock)
		var edge := _color(owner)
		var border := _ring(point, Vector2(60, 53), float(id.hash() % 51), 9)
		draw_colored_polygon(border, Color(edge, 0.16 if owner.is_empty() else 0.32))
		draw_polyline(border, Color(edge, 0.50 if owner.is_empty() else 0.92), line, true)
		if _zoom >= 0.30:
			_resource_landmarks(point, Frontier.SITES[id][2])
		if _zoom < 0.34:
			draw_circle(point, 3.2 * line, edge)
	for id in Frontier.CITIES:
		var center: Vector2 = Frontier.CITIES[id][1]
		if (id != "2" or shared) and view.has_point(center):
			draw_circle(center, 42.0, Color(_color(id), 0.19))
			draw_arc(center, 42.0, 0.0, TAU, 40, _color(id), line, true)
	draw_set_transform(Vector2.ZERO)
	for zone in ZONES:
		var label_position: Vector2 = zone[0] + Vector2(0, -zone[1].y * 0.71)
		if view.grow(75).has_point(label_position):
			draw_string(Ui.SERIF, _screen(label_position) - Vector2(93, 0), zone[3],
				HORIZONTAL_ALIGNMENT_CENTER, 186, 13, Color("#ddd7bc"))


func _ring(center: Vector2, radius: Vector2, phase: float, edges := 56) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(edges + 1):
		var t := TAU * float(i) / edges
		var wobble := 1.0 + 0.095 * sin(t * 3.0 + phase) + 0.055 * cos(t * 5.0 + phase)
		points.append(center + Vector2(cos(t), sin(t)) * radius * wobble)
	return points


func _smooth(points: PackedVector2Array) -> PackedVector2Array:
	for step in 3:
		var smoothed := PackedVector2Array([points[0]])
		for i in points.size() - 1:
			smoothed.append(points[i].lerp(points[i + 1], 0.25))
			smoothed.append(points[i].lerp(points[i + 1], 0.75))
		smoothed.append(points[points.size() - 1])
		points = smoothed
	return points


func _route(from: Vector2, destination: Vector2, line: float) -> void:
	var steps := maxi(3, floori(from.distance_to(destination) / 26.0))
	for i in steps:
		var blend := float(i) / steps
		var current := from.lerp(destination, blend) + Vector2(0, sin(blend * PI) * 36.0)
		draw_circle(current, line * 1.18, Color("#c8b48a83"))


func _resource_landmarks(point: Vector2, goods: String) -> void:
	for index in 4:
		var radius := 44.0 + (index % 2) * 8.0
		var rotation_angle := float(index) * TAU * 0.25 + 0.49
		var origin := point + Vector2.from_angle(rotation_angle) * radius
		match goods:
			"bois":
				draw_colored_polygon(PackedVector2Array([origin + Vector2(0, -15), origin + Vector2(-8, 7),
					origin + Vector2(8, 7)]), Color("#22423e"))
			"herbes":
				draw_circle(origin, 4.5, Color("#a4bf90"))
				draw_circle(origin + Vector2(5, 4), 3.0, Color("#c6a0bf"))
			"pierre":
				draw_colored_polygon(PackedVector2Array([origin + Vector2(-7, 2), origin + Vector2(-2, -7),
					origin + Vector2(5, -5), origin + Vector2(8, 4)]), Color("#9ea4ae"))
			"cristaux":
				draw_colored_polygon(PackedVector2Array([origin + Vector2(0, -10), origin + Vector2(-5, -1),
					origin + Vector2(0, 7), origin + Vector2(5, -1)]), Color("#b9add8"))
			"ecus":
				draw_circle(origin, 3.7, Color("#e0bf83"))


func _distance_to_city(point: Vector2) -> float:
	var nearest := INF
	for city in Frontier.CITIES.values():
		nearest = minf(nearest, point.distance_to(city[1]))
	return nearest


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_pointer(event.position, event.pressed)
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom_at(event.position, 1.16 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.862)
		accept_event()
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and _held:
		_pan(event.position, event.relative)
		accept_event()
	elif event is InputEventScreenTouch:
		if event.pressed:
			_fingers[event.index] = event.position
			if _fingers.size() == 1:
				_pointer(event.position, true)
			else:
				_moved = true
		else:
			_fingers.erase(event.index)
			if _fingers.is_empty():
				if event.canceled:
					_moved = true
				_pointer(event.position, false)
		accept_event()
	elif event is InputEventScreenDrag and _fingers.has(event.index):
		if _fingers.size() == 2:
			var previous := _fingers.values()
			var previous_distance: float = previous[0].distance_to(previous[1])
			_fingers[event.index] = event.position
			var fingers := _fingers.values()
			var distance: float = fingers[0].distance_to(fingers[1])
			if previous_distance > 4.0 and distance > 4.0:
				_zoom_at((fingers[0] + fingers[1]) * 0.5, distance / previous_distance)
		else:
			_fingers[event.index] = event.position
			_pan(event.position, event.relative)
		accept_event()


func _zoom_at(point: Vector2, ratio: float) -> void:
	var before := _zoom
	_zoom = clampf(_zoom * ratio, _overview_scale(), 1.12)
	_center += (point - size * 0.5) * (1.0 / before - 1.0 / _zoom)
	_clamp_camera()


func _overview_scale() -> float:
	return maxf(0.05, minf((size.x - 18.0) / (Frontier.EXTENT.x + 150.0), (size.y - 100.0) / Frontier.EXTENT.y))


func _pan(point: Vector2, relative: Vector2) -> void:
	if point.distance_to(_press) > 8.0:
		_moved = true
	if _moved:
		_center -= relative / _zoom
		_clamp_camera()


func _clamp_camera() -> void:
	_center = _center.clamp(Vector2(140, 140), Frontier.EXTENT - Vector2(140, 140))
	_reposition()


func _pointer(point: Vector2, pressed: bool) -> void:
	if pressed:
		_held = true
		_moved = false
		_press = point
		return
	_held = false
	if _moved:
		return
	var closest := ""
	var distance := INF
	for id in _pins:
		var pin: Button = _pins[id]
		if pin.visible and pin.get_rect().has_point(point):
			var gap := pin.get_rect().get_center().distance_squared_to(point)
			if gap < distance:
				distance = gap
				closest = id
	location_selected.emit(closest)
