extends RefCounted
## Illustrated silhouettes in projected atlas coordinates, lit from the upper left.

const SHADE := Color("#172b3b66")
const STONE := Color("#c1bbb1")
const SLATE := Color("#53647a")
const TIMBER := Color("#ac8262")
const WINDOW := Color("#ffe2a4")
const Ui = preload("res://scripts/ui.gd")
const ESSENCE_LIGHT := {
	"ambre_de_lisiere": Color("#ffd183"),
	"givre_de_scories": Color("#caf2f5"),
	"foudre_de_veine": Color("#e1c4ff"),
}

var _canvas: CanvasItem


func _init(canvas: CanvasItem) -> void:
	_canvas = canvas


func army_marker(base: Vector2, tint: Color) -> void:
	_canvas.draw_circle(base + Vector2(0, 2), 10.0, Ui.HUD, true, -1.0, true)
	_poly(base, [Vector2(-7, -7), Vector2(7, -7), Vector2(6, 2), Vector2(0, 7), Vector2(-6, 2)], tint)
	_canvas.draw_line(base + Vector2(0, -4), base + Vector2(0, 3), Ui.INK, 1.5, true)
	_canvas.draw_line(base + Vector2(-3, -1), base + Vector2(3, -1), Ui.INK, 1.5, true)


func siege_marker(point: Vector2) -> void:
	_canvas.draw_circle(point, 10.5, Ui.HUD, true, -1.0, true)
	_canvas.draw_arc(point, 10.0, 0.0, TAU, 26, Ui.ALERT, 1.8, true)
	_canvas.draw_texture_rect(Ui.image("expéditions"), Rect2(point - Vector2(7, 7), Vector2(14, 14)), false, Ui.ALERT)


func faction_badge(rect: Rect2, emblem: Texture2D, tint: Color) -> void:
	var center := rect.get_center()
	var radius := rect.size.x * 0.5
	_canvas.draw_circle(center, radius, Ui.HUD, true, -1.0, true)
	_canvas.draw_arc(center, radius - 0.5, 0.0, TAU, 22, tint, 1.0, true)
	_canvas.draw_texture_rect(emblem, rect.grow(-1.5), false, tint.lightened(0.35))


func deposit(point: Vector2, resource: String, owner: Color, zoom: float) -> float:
	var controlled := owner.a > 0.0
	var rare := ESSENCE_LIGHT.has(resource)
	var diameter := clampf(zoom * (24.0 if controlled else 20.0), 11.0, 27.0)
	if rare:
		diameter = maxf(13.0, diameter + 3.0)
	var radius := diameter * 0.49
	if rare:
		var light: Color = ESSENCE_LIGHT[resource]
		_canvas.draw_circle(point, radius + 6.0, Color(light, 0.12), true, -1, true)
		_canvas.draw_circle(point, radius + 3.0, Color(light, 0.30), true, -1, true)
	_canvas.draw_circle(point, radius, Color("#243337e8") if controlled or rare else Color("#24333794"), true, -1, true)
	if controlled:
		_canvas.draw_arc(point, radius, 0.0, TAU, 22, Color(owner, 0.83), 1.0, true)
	_canvas.draw_texture_rect(Ui.RESOURCE_EMBLEMS[resource],
		Rect2(point - Vector2.ONE * diameter * 0.5, Vector2.ONE * diameter), false,
		Color.WHITE if controlled or rare else Color(1.0, 1.0, 1.0, 0.78))
	return radius


func ground_detail(p: Vector2, axial: Vector2i, terrain: String, tint: Color, occupied: bool) -> void:
	var phase := axial.x * 1.38 + axial.y * 2.91
	match terrain:
		"foret":
			var grove := [Vector2(-29, -12), Vector2(-11, -16), Vector2(14, -10), Vector2(-34, 9),
				Vector2(-14, 15), Vector2(16, 17), Vector2(33, 10)]
			for i in grove.size():
				var at: Vector2 = grove[i] + Vector2(sin(phase + i * 2.8) * 6, cos(phase - i * 2.2) * 5)
				if occupied and absf(at.x) < 26.0:
					continue
				var tall := 16.0 + absf(cos(phase + i)) * 12.0
				var grove_tone := tint.lightened(absf(sin(phase + i * 1.3)) * 0.14)
				if sin(phase * 0.49 + i * 1.91) > 0.50:
					_broadleaf(p + at, tall, grove_tone)
				else:
					_pine(p + at, tall, grove_tone)
		"colline", "montagne":
			if occupied:
				_stones(p + Vector2(-33, 3), tint)
				_stones(p + Vector2(37, 9), tint)
			else:
				var high := terrain == "montagne"
				_ridge(p + Vector2(16, 3), 23.0, 32.0 if high else 18.0, tint.darkened(0.09), high)
				_ridge(p + Vector2(-12, 6), 31.0, (43.0 if high else 22.0) + sin(phase) * 3.5, tint, high)
				_stones(p + Vector2(-32, 13), tint)
		"eau":
			for i in 4:
				var at := p + Vector2(sin(phase + i * 1.9) * 23, -21.0 + i * 12)
				var width := 5.0 + 13.0 * absf(cos(phase + i))
				_canvas.draw_line(at, at + Vector2(width, 0), Color(tint.lightened(0.45), 0.7), 0.85, true)
		_:
			var dry := terrain == "lande"
			for i in 5:
				var at := p + Vector2(sin(phase + i * 3.24) * (16 + i * 5), cos(phase - i * 2.01) * 23)
				if occupied and absf(at.x) < 24.0:
					continue
				var green := tint.lightened(0.15 + absf(cos(phase + i)) * 0.13)
				_poly(at, [Vector2(-5, 1), Vector2(-2, -4), Vector2(1, -2), Vector2(5, -5), Vector2(3, 1)], green)
				if dry and i % 3 == 0:
					_canvas.draw_circle(at + Vector2(-2, -4), 1.6, Color("#ce9c9f"), true, -1, true)


func settlement(p: Vector2, tint: Color, style: String) -> void:
	if style == "bourg":
		_shadow(p, 44, 19, 17)
		_poly(p, [Vector2(-40, 3), Vector2(-14, -16), Vector2(31, -12), Vector2(42, 8),
			Vector2(20, 22), Vector2(-22, 22)], Color("#978878"))
		_house(p + Vector2(-21, 5), 15, 11, 11, Color("#7b8590"), Color("#bda590"))
		_house(p + Vector2(22, 7), 17, 12, 13, Color("#9c6159"), Color("#d4b188"))
		_house(p + Vector2(-3, 12), 25, 16, 18, Color("#667782"), Color("#d2bc9d"))
		_house(p + Vector2(-24, 17), 13, 10, 9, Color("#795f64"), Color("#bf9e80"))
		_canvas.draw_circle(p + Vector2(21, 16), 4.4, Color("#596d71"), true, -1, true)
		_banner(p + Vector2(4, -8), tint)
		return
	var rivals := style == "cendres"
	var roof := Color("#6c506e") if rivals else SLATE
	var stone := Color("#927b80") if rivals else STONE
	var extent := 1.0 if style == "academie" else 0.82
	_shadow(p + Vector2(0, 3), 49 * extent, 18 * extent, 18)
	_poly(p, [Vector2(-47, 6) * extent, Vector2(-25, -19) * extent, Vector2(30, -16) * extent,
		Vector2(49, 3) * extent, Vector2(28, 21) * extent, Vector2(-26, 21) * extent], Color("#8d8b80"))
	_tower(p + Vector2(20, -4) * extent, 10 * extent, 31 * extent, roof, stone)
	_house(p + Vector2(-7, 9) * extent, 30 * extent, 23 * extent, 23 * extent, roof, stone)
	_tower(p + Vector2(-28, 11) * extent, 10 * extent, 24 * extent, roof, stone)
	_tower(p + Vector2(28, 13) * extent, 8 * extent, 14 * extent, roof.darkened(0.11), stone)
	_poly(p, [Vector2(-26, 11) * extent, Vector2(28, 11) * extent, Vector2(28, 18) * extent,
		Vector2(-26, 18) * extent], stone.darkened(0.15))
	for i in 6:
		_canvas.draw_rect(Rect2(p + Vector2(-24 + i * 9, 7) * extent, Vector2(5, 6) * extent), stone)
	_arch(p + Vector2(-3, 18) * extent, 3.7 * extent, 8.0 * extent, Color("#454353"))
	_banner(p + Vector2(-26, -19) * extent, tint)


func building(p: Vector2, cell: Dictionary, flag: Color) -> void:
	var level := int(cell["level"])
	var ruined: bool = cell.get("damaged", false)
	var accent := flag if not ruined else Color("#db9a86")
	_shadow(p, 34, 12, 8)
	match String(cell["building"]):
		"scierie":
			_plinth(p + Vector2(-3, 3), 49, 29, 3, Color("#ad9b82"))
			_house(p + Vector2(-13, 4), 23, 14, 15, Color("#627889"), TIMBER)
			_canvas.draw_circle(p + Vector2(10, 0), 8, Color("#433f45"), true, -1, true)
			_canvas.draw_arc(p + Vector2(10, 0), 6, 0, TAU, 18, Color("#c1966e"), 1.9, true)
			for i in 4:
				var log := p + Vector2(-1 + i * 5.4, 15 - i * 2)
				_canvas.draw_line(log + Vector2(9, -5), log, Color("#8d6054"), 4.3, true)
				_canvas.draw_circle(log, 2.5, Color("#dfb783"), true, -1, true)
		"ferme":
			var bank := p + Vector2(10, 7)
			_poly(bank, [Vector2(-29, 2), Vector2(-2, -12), Vector2(24, -3), Vector2(1, 12)], Color("#c6a169"))
			for i in range(7):
				var row := bank + Vector2(-23 + i * 4, 4 + i * 1.2)
				_canvas.draw_line(row, row + Vector2(22, -14), Color("#99704c"), 1.9, true)
			_house(p + Vector2(-20, 2), 19, 12, 10, Color("#a26555"), Color("#d5ad85"))
			_canvas.draw_rect(Rect2(p + Vector2(-8, 10), Vector2(4, 6)), Color("#e5bc80"))
		"carriere":
			for i in range(3):
				_plinth(p + Vector2(-2 - i * 2, 8 - i * 7), 53.0 - i * 10.0, 25.0 - i * 7.0, 5,
					Color("#a1a4ad").lightened(i * 0.075))
			_house(p + Vector2(18, 12), 10, 8, 9, Color("#7d6f66"), TIMBER)
		"fortin":
			_plinth(p + Vector2(-2, 9), 48, 26, 5, Color("#b5a18b"))
			_poly(p, [Vector2(-27, -5), Vector2(20, -5), Vector2(20, 9), Vector2(-27, 9)], Color("#9b7961"))
			for i in 8:
				var stake := p + Vector2(-26 + i * 6, -7)
				_poly(stake, [Vector2(-2, 15), Vector2(-2, 0), Vector2(0, -3), Vector2(2, 0), Vector2(2, 15)], Color("#c19b72"))
			_tower(p + Vector2(-24, 8), 7.5, 16, SLATE, Color("#b5a094"))
			_tower(p + Vector2(21, 10), 7.5, 22, SLATE, Color("#b5a094"))
			_arch(p + Vector2(-3, 13), 4.5, 11.0, Color("#4d474d"))
			_banner(p + Vector2(21, -14), accent)
		"guet":
			_plinth(p + Vector2(0, 10), 37, 25, 4, Color("#b9a991"))
			_tower(p + Vector2(-3, 12), 11, 29, Color("#735c72"), Color("#c8a58a"))
			_banner(p + Vector2(-3, -25), accent)
	if level > 1:
		for i in level - 1:
			_canvas.draw_circle(p + Vector2(-10 + i * 7, 22), 2.25, accent, true, -1, true)
	if ruined:
		_canvas.draw_line(p + Vector2(-15, 0), p + Vector2(-5, 7), accent, 2, true)
		_canvas.draw_line(p + Vector2(-5, 7), p + Vector2(1, 2), accent, 2, true)
		_canvas.draw_line(p + Vector2(1, 2), p + Vector2(9, 11), accent, 2, true)


func footprint(style: String, point: Vector2) -> bool:
	match style:
		"academie":
			return Rect2(-40, -33, 79, 53).has_point(point) or Rect2(10, -52, 21, 23).has_point(point)
		"bourg":
			return Rect2(-34, -25, 68, 44).has_point(point)
		"cité", "cendres":
			return Rect2(-32, -28, 64, 44).has_point(point) or Rect2(8, -42, 19, 19).has_point(point)
		"guet":
			return Rect2(-16, -37, 28, 52).has_point(point)
		"fortin":
			return Rect2(-30, -24, 59, 41).has_point(point)
		_:
			return Rect2(-27, -26, 53, 44).has_point(point)


func _pine(base: Vector2, height: float, ground: Color) -> void:
	var a := base + Vector2(0, 1)
	_poly(a, [Vector2(-7, 2), Vector2(13, -2), Vector2(22, 5), Vector2(3, 9)], SHADE)
	_canvas.draw_line(a, a + Vector2(0, -9), Color("#775f51"), 2.0, true)
	var pine := Color("#366350").lerp(ground, 0.38)
	for i in 2:
		var tip := a + Vector2(0, -height * (0.54 + i * 0.46))
		var width := (0.44 - i * 0.13) * height
		var skirt := (0.58 - i * 0.1) * height
		_poly(tip, [Vector2.ZERO, Vector2(1, skirt + 1), Vector2(-width, skirt - 1)], pine.lightened(0.17 + i * 0.06))
		_poly(tip, [Vector2.ZERO, Vector2(width, skirt - 1), Vector2(1, skirt + 1)], pine.darkened(0.17))


func _broadleaf(base: Vector2, height: float, ground: Color) -> void:
	var crown := base - Vector2(2, height * 0.63)
	var leaf := Color("#7f9561").lerp(ground, 0.48)
	_poly(base, [Vector2(-7, 2), Vector2(12, -3), Vector2(21, 5), Vector2(3, 8)], SHADE)
	_canvas.draw_line(base, crown, Color("#765d4b"), 2.5, true)
	_canvas.draw_circle(crown + Vector2(4, 4), height * 0.36, leaf.darkened(0.23), true, -1, true)
	_canvas.draw_circle(crown + Vector2(-3, 1), height * 0.39, leaf, true, -1, true)
	_canvas.draw_circle(crown + Vector2(-5, -4), height * 0.25, leaf.lightened(0.12), true, -1, true)


func _ridge(p: Vector2, width: float, height: float, ground: Color, snow: bool) -> void:
	var rock := Color("#857e8a").lerp(ground, 0.54)
	_poly(p, [Vector2(-width, 2), Vector2(-4, 12), Vector2(width + 16, 11), Vector2(width, 1)], SHADE)
	var peak := Vector2(-width * 0.23, -height)
	var brow := Vector2(width * 0.13, -height * 0.54)
	_poly(p, [Vector2(-width, 4), peak, brow, Vector2(width * 0.20, 10)], rock.lightened(0.16))
	_poly(p, [peak, Vector2(width * 0.39, -height * 0.62), Vector2(width, 4),
		Vector2(width * 0.20, 10), brow], rock.darkened(0.13))
	_poly(p, [Vector2(-width, 4), Vector2(width * 0.20, 10), Vector2(width * 0.60, 5),
		Vector2(width * 0.22, 15), Vector2(-width * 0.60, 13)], ground.darkened(0.15))
	if snow:
		var snowline := Vector2(-width * 0.56, -height * 0.49)
		_poly(p, [peak, brow, Vector2(-width * 0.29, -height * 0.60), snowline], Color("#d2c9bb"))
		_poly(p, [peak, Vector2(width * 0.39, -height * 0.62), Vector2(width * 0.44, -height * 0.52), brow], Color("#b2acb4"))


func _stones(p: Vector2, ground: Color) -> void:
	var gray := Color("#b6b5ac").lerp(ground, 0.23)
	for i in 3:
		var at := p + Vector2(i * 5.5, sin(i * 2.0) * 3)
		_poly(at, [Vector2(-4, 0), Vector2(-1, -3), Vector2(4, -2), Vector2(6, 1), Vector2(2, 3)], gray)
		_canvas.draw_line(at + Vector2(-2, 2), at + Vector2(3, 3), gray.darkened(0.31), 1, true)


func _house(base: Vector2, width: float, height: float, depth: float, roof: Color, wall: Color) -> void:
	var half := width * 0.5
	var eaves := base + Vector2(0, -height)
	var back := Vector2(depth * 0.68, -depth * 0.52)
	var peak := Vector2(0, -width * 0.47)
	_poly(base, [Vector2(half, 0), Vector2(half, -height), Vector2(half, -height) + back,
		Vector2(half, 0) + back], wall.darkened(0.26))
	_canvas.draw_rect(Rect2(eaves - Vector2(half, 0), Vector2(width, height)), wall)
	_poly(eaves, [Vector2(-half - 2, 0), peak, peak + back, Vector2(-half - 2, 0) + back], roof.lightened(0.19))
	_poly(eaves, [peak, peak + back, Vector2(half + 2, 0) + back, Vector2(half + 2, 0)], roof.darkened(0.04))
	_poly(eaves, [Vector2(-half - 2, 0), peak, Vector2(half + 2, 0)], roof.lightened(0.05))
	_canvas.draw_line(eaves + peak, eaves + peak + back, roof.lightened(0.30), 1, true)
	_canvas.draw_line(base + Vector2(-half, -2), base + Vector2(half, -2), wall.darkened(0.19), 1.4, true)
	_arch(base + Vector2(-width * 0.23, -height * 0.28), maxf(1.4, width * 0.081), height * 0.36, WINDOW)
	if width > 18.0:
		_arch(base + Vector2(width * 0.23, -height * 0.28), 2.0, height * 0.36, WINDOW)


func _tower(base: Vector2, radius: float, height: float, roof: Color, stone: Color) -> void:
	var cap := base + Vector2(0, -height)
	_poly(base, [Vector2(-radius, -height), Vector2(0, -height + 3), Vector2(0, 3), Vector2(-radius, 0)], stone)
	_poly(base, [Vector2(0, -height + 3), Vector2(radius, -height), Vector2(radius, 0), Vector2(0, 3)], stone.darkened(0.23))
	_poly(cap, [Vector2(-radius - 2, 0), Vector2(0, -radius * 1.53), Vector2(0, 4)], roof.lightened(0.22))
	_poly(cap, [Vector2(0, 4), Vector2(0, -radius * 1.53), Vector2(radius + 2, 0)], roof)
	_canvas.draw_line(cap + Vector2(-radius - 1, 1), cap + Vector2(0, 5), stone.lightened(0.15), 1.25, true)
	_arch(base + Vector2(-radius * 0.29, -height * 0.31), radius * 0.20, height * 0.29, WINDOW)


func _arch(base: Vector2, radius: float, height: float, color: Color) -> void:
	_poly(base, [Vector2(-radius, 0), Vector2(-radius, -height + radius), Vector2(0, -height),
		Vector2(radius, -height + radius), Vector2(radius, 0)], color)


func _plinth(p: Vector2, width: float, depth: float, lip: float, top: Color) -> void:
	var left := Vector2(-width * 0.5, 0)
	var front := Vector2(0, depth * 0.5)
	var right := -left
	var back := -front
	_poly(p, [left, front, front + Vector2(0, lip), left + Vector2(0, lip)], top.darkened(0.23))
	_poly(p, [front, right, right + Vector2(0, lip), front + Vector2(0, lip)], top.darkened(0.39))
	_poly(p, [left, back, right, front], top)


func _banner(p: Vector2, hue: Color) -> void:
	_canvas.draw_line(p, p + Vector2(0, -10), Color("#c4aa82"), 1.2, true)
	_poly(p, [Vector2(1, -9), Vector2(11, -8), Vector2(8, -4), Vector2(1, -4)], hue)


func _shadow(p: Vector2, half_width: float, half_depth: float, cast: float) -> void:
	_poly(p, [Vector2(-half_width, 4), Vector2(half_width * 0.25, 1), Vector2(half_width + cast, 10),
		Vector2(half_width * 0.40, half_depth + 6), Vector2(-half_width * 0.57, half_depth)], SHADE)


func _poly(base: Vector2, points: Array, tone: Color) -> void:
	var vertices := PackedVector2Array()
	for point: Vector2 in points:
		vertices.append(base + point)
	_canvas.draw_colored_polygon(vertices, tone)
