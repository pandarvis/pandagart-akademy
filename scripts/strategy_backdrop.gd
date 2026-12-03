extends Control
## Illustrated backdrop for the market, expeditions and journal.

const Ui = preload("res://scripts/ui.gd")
const POINTS := {
	"aube": Vector2(0.27, 0.27),
	"pandagart": Vector2(0.46, 0.59),
	"cendres": Vector2(0.73, 0.28),
	"foret": Vector2(0.25, 0.41),
	"tour": Vector2(0.73, 0.31),
}
const RIVER := [
	Vector2(0.63, -0.07), Vector2(0.59, 0.10), Vector2(0.56, 0.20), Vector2(0.59, 0.35),
	Vector2(0.55, 0.49), Vector2(0.52, 0.57), Vector2(0.58, 0.70), Vector2(0.66, 0.84), Vector2(0.62, 1.08),
]

const VIEWS := {
	"marché": preload("res://assets/interface/gestion/comptoir.svg"),
	"expéditions": preload("res://assets/interface/gestion/expedition.svg"),
	"chronique": preload("res://assets/interface/gestion/chronique.svg"),
}

var section := "marché"
var impression := 1.0
var expeditions := false
var markers: Dictionary = {}


func update_layout() -> void:
	for id in markers:
		var marker: Control = markers[id]
		var target: Vector2 = POINTS[id] * size
		if expeditions and id in ["foret", "tour"]:
			var area := _illustration_rect()
			target = area.position + area.size * Vector2(0.24 if id == "foret" else 0.76, 0.80)
		var wanted := target - marker.size * 0.5
		marker.position = Vector2(clampf(wanted.x, 6.0, size.x - marker.size.x - 6.0), wanted.y)
	queue_redraw()


func _ready() -> void:
	resized.connect(update_layout)
	update_layout.call_deferred()
	if Ui.Motion.has_movement() and not Ui.Motion.power_saving():
		Ui.Motion.Transition.run(self, &"apparition_gravure", 0.24, func(t: float) -> void:
			impression = t
			queue_redraw())


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#1c3339"))
	_draw_range(Vector2(0.11, 0.26), Color("#365153"), 13, 0.38, 2.1)
	_draw_range(Vector2(0.85, 0.23), Color("#354955"), 11, 0.35, 0.7)
	_draw_range(Vector2(0.15, 0.83), Color("#2e4b46"), 9, 0.39, 4.7)
	_draw_range(Vector2(1.00, 0.88), Color("#335151"), 14, 0.4, 3.9)

	var river := PackedVector2Array()
	for point in RIVER:
		river.append(point * size)
	draw_polyline(_smooth(river), Color("#132d39"), 17.0, true)
	draw_polyline(_smooth(river), Color("#507b80"), 5.0, true)
	draw_polyline(_smooth(river), Color("#6b9394"), 1.1, true)

	var random := RandomNumberGenerator.new()
	random.seed = 8435
	for index in 86:
		var pos := Vector2(random.randf_range(0.02, 0.98), random.randf_range(0.06, 0.95))
		if pos.x > 0.47 and pos.x < 0.67:
			continue
		_draw_tree(pos * size, random.randf_range(3.0, 8.0), Color("#6b8c71"))

	var locations: Array = ["foret", "pandagart", "tour"] if expeditions else ["aube", "pandagart", "cendres"]
	for index in locations.size() - 1:
		_draw_route(POINTS[locations[index]] * size, POINTS[locations[index + 1]] * size)
	draw_arc(size * Vector2(0.90, 0.12), 15.0, 0.0, TAU, 36, Color("#ac9770"), 1.0, true)
	var origin := size * Vector2(0.90, 0.12)
	draw_line(origin - Vector2(0, 24), origin + Vector2(0, 24), Ui.GOLD, 1.1, true)
	draw_line(origin - Vector2(24, 0), origin + Vector2(24, 0), Color("#ac9770"), 1.0, true)

	# Les trois planches sont imprimées sur le même support que la carte des actions.
	var art: Texture2D = VIEWS[section]
	var area := _illustration_rect()
	area.position.y += (1.0 - impression) * 8.0
	draw_texture_rect(art, area, false, Color(1, 1, 1, lerpf(0.72, 1.0, impression)))


func _illustration_rect() -> Rect2:
	var width := maxf(1, minf(size.x - 12.0, size.y * 0.62))
	var art: Texture2D = VIEWS[section]
	return Rect2((size.x - width) * 0.5, size.y * 0.161, width, width * art.get_height() / art.get_width())


func _draw_range(center: Vector2, base: Color, count: int, width: float, phase: float) -> void:
	for index in count:
		var points := PackedVector2Array()
		var radius := width * (1.0 - float(index) / float(count + 2))
		for step in 73:
			var angle := float(step) * TAU / 72.0
			var uneven := 1.0 + 0.13 * sin(angle * 3.0 + phase) + 0.07 * cos(angle * 5.0 + phase)
			var pos := center + Vector2(cos(angle), sin(angle) * 0.72) * radius * uneven
			points.append(pos * size)
		if index == 0:
			draw_colored_polygon(points, base.darkened(0.26))
		draw_polyline(points, base, 1.2, true)


func _draw_route(start: Vector2, finish: Vector2) -> void:
	var length := start.distance_to(finish)
	for index in maxi(1, int(length / 9.0)):
		var t := float(index) * 9.0 / maxf(length, 1.0)
		var pos := start.lerp(finish, t) + Vector2(0, sin(t * PI) * 15.0)
		draw_circle(pos, 1.7, Color("#ddbc80"), true, -1, true)


func _draw_tree(pos: Vector2, height: float, color: Color) -> void:
	draw_line(pos, pos - Vector2(height * 0.48, 0) + Vector2(0, height), color, 1.0, true)
	draw_line(pos, pos + Vector2(height * 0.48, height), color, 1.0, true)
	draw_line(pos + Vector2(0, height * 0.7), pos + Vector2(0, height * 1.24), color, 1.0, true)


func _smooth(points: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array([points[0]])
	for index in points.size() - 1:
		var segment := points[index + 1] - points[index]
		result.append(points[index] + segment * 0.28)
		result.append(points[index] + segment * 0.72)
	var next := PackedVector2Array([result[0]])
	for index in result.size() - 1:
		next.append(result[index].lerp(result[index + 1], 0.25))
		next.append(result[index].lerp(result[index + 1], 0.75))
	return next
