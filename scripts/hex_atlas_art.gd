extends RefCounted
## Illustrated silhouettes in projected atlas coordinates, lit from the upper left.

const SHADE := Color("#172b3b66")
const STONE := Color("#c1bbb1")
const SLATE := Color("#53647a")
const TIMBER := Color("#ac8262")
const WINDOW := Color("#ffe2a4")
const Ui = preload("res://scripts/ui.gd")
const Format = preload("res://scripts/ui_format.gd")
const ESSENCE_LIGHT := {
	"ambre_de_lisiere": Color("#ffd183"),
	"givre_de_scories": Color("#caf2f5"),
	"foudre_de_veine": Color("#e1c4ff"),
}

var _canvas: Variant


func _init(canvas: Variant) -> void:
	_canvas = canvas


## Untextured shapes share an indexed canvas command, in their original paint order.
## Screen-space icons and labels still use the native CanvasItem drawing methods.
class Ink extends RefCounted:
	const FEATHER := 1.25
	const QUAD := [0, 1, 2, 0, 2, 3]
	var item: RID
	var _points := PackedVector2Array()
	var _colors := PackedColorArray()
	var _indices := PackedInt32Array()
	var _uvs := PackedVector2Array()
	var _scaled_strokes: bool

	func _init(target: RID, scaled_strokes := false) -> void:
		item = target
		_scaled_strokes = scaled_strokes

	## Les variantes d’un arbre ou bâtiment sont triangulées une fois à l’origine.
	## Une seule commande envoie ensuite toutes les silhouettes du secteur.
	func triangles() -> Ink:
		var model:=Ink.new(RID())
		model._points.resize(_indices.size())
		model._colors.resize(_indices.size())
		for i in _indices.size():
			model._points[i]=_points[_indices[i]]
			model._colors[i]=_colors[_indices[i]]
		return model

	func place(model:Ink, origin:Vector2) -> void:
		_points.append_array(Transform2D(0.0,origin)*model._points)
		_colors.append_array(model._colors)

	static var _sequential:=PackedInt32Array()

	func flush_models() -> void:
		var count:=_points.size()
		if count==0: return
		if _sequential.size()<count:
			var start:=_sequential.size()
			_sequential.resize(count)
			for i in range(start,count): _sequential[i]=i
		RenderingServer.canvas_item_add_triangle_array(item,_sequential.slice(0,count),_points,_colors)

	func flush() -> void:
		if _indices.is_empty():
			return
		RenderingServer.canvas_item_add_triangle_array(item, _indices, _points, _colors, _uvs)
		_points.clear()
		_colors.clear()
		_indices.clear()
		_uvs.clear()

	func draw_polygon(points: PackedVector2Array, colors: PackedColorArray) -> void:
		var start := _points.size()
		_points.append_array(points)
		_colors.append_array(colors)
		if _scaled_strokes:
			_uvs.resize(_points.size())
		for i in Geometry2D.triangulate_polygon(points):
			_indices.append(start + i)

	func draw_hex_face(points: PackedVector2Array, color: Color) -> void:
		var start:=_points.size()
		for p in points: _vertex(p,color)
		for i in range(1,5): _tri(start,start+i,start+i+1)

	func draw_colored_polygon(points: PackedVector2Array, color: Color) -> void:
		var start := _points.size()
		_points.append_array(points)
		for point in points:
			_colors.append(color)
		if _scaled_strokes:
			_uvs.resize(_points.size())
		for i in Geometry2D.triangulate_polygon(points):
			_indices.append(start + i)

	func _vertex(point: Vector2, color: Color, stroke_offset := Vector2.ZERO) -> void:
		_points.append(point)
		_colors.append(color)
		if _scaled_strokes:
			_uvs.append(stroke_offset)

	func _tri(a: int, b: int, c: int) -> void:
		_indices.append(a)
		_indices.append(b)
		_indices.append(c)

	func _quad_indices(a: int, b: int, c: int, d: int) -> void:
		_tri(a, b, c)
		_tri(a, c, d)

	func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, ab: Color, cd: Color) -> void:
		var start := _points.size()
		_vertex(a, ab)
		_vertex(b, ab)
		_vertex(c, cd)
		_vertex(d, cd)
		for i in QUAD:
			_indices.append(start + i)

	func draw_rect(rect: Rect2, color: Color) -> void:
		_quad(rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
			Vector2(rect.position.x, rect.end.y), color, color)

	func _stroke_width(width: float) -> float:
		return lerpf(width * 0.5, width - FEATHER * 0.5, clampf(width / (2.0 * FEATHER) - 1.0, 0, 1))

	func draw_line(a: Vector2, b: Vector2, color: Color, width: float, antialiased: bool,
			scaled := false) -> void:
		if scaled:
			draw_polyline(PackedVector2Array([a, b]), color, width, antialiased, true)
			return
		var direction := (b - a).normalized()
		var normal := direction.orthogonal()
		var core := _stroke_width(width) if antialiased else width
		var n := normal * (core * 0.5)
		_quad(a + n, a - n, b - n, b + n, color, color)
		if antialiased:
			var feather := FEATHER * minf(core, 1.0)
			var outer := normal * (core * 0.5 + feather)
			var end := direction * feather
			var fade := Color(color, 0.0)
			_quad(a + n, b + n, b + outer, a + outer, color, fade)
			_quad(a - n, b - n, b - outer, a - outer, color, fade)
			_quad(a + n, a - n, a - outer - end, a + outer - end, color, fade)
			_quad(b + n, b - n, b - outer + end, b + outer + end, color, fade)

	func _stroke_vertex(center: Vector2, offset: Vector2, color: Color, scaled: bool) -> void:
		_vertex(center + offset, color, offset + Vector2(32.0, 0.0) if scaled else Vector2.ZERO)

	func draw_polyline(path: PackedVector2Array, color: Color, width: float, antialiased: bool,
			scaled := false) -> void:
		if path.size() < 2:
			return
		var core := _stroke_width(width) if antialiased else width
		var feather := FEATHER * minf(core, 1.0) if antialiased else 0.0
		var fade := Color(color, 0.0)
		var closed := path[0].is_equal_approx(path[-1])
		var start := _points.size()
		var stride := 4 if antialiased else 2
		for i in path.size():
			var previous := (path[i] - path[i - 1]).normalized() if i > 0 else Vector2.ZERO
			var next := (path[i + 1] - path[i]).normalized() if i < path.size() - 1 else Vector2.ZERO
			if closed:
				if i == 0:
					previous = (path[0] - path[-2]).normalized()
				elif i == path.size() - 1:
					next = (path[1] - path[0]).normalized()
			var bisector := (previous + next).normalized().orthogonal()
			var projection := maxf(0.5, bisector.dot((next if next != Vector2.ZERO else previous).orthogonal()))
			var normal := bisector / projection
			_stroke_vertex(path[i], -normal * (core * 0.5), color, scaled)
			_stroke_vertex(path[i], normal * (core * 0.5), color, scaled)
			if antialiased:
				_stroke_vertex(path[i], -normal * (core * 0.5 + feather), fade, scaled)
				_stroke_vertex(path[i], normal * (core * 0.5 + feather), fade, scaled)
			if i == 0:
				continue
			var a := start + (i - 1) * stride
			var b := a + stride
			_quad_indices(a, a + 1, b + 1, b)
			if antialiased:
				_quad_indices(a, a + 2, b + 2, b)
				_quad_indices(a + 1, a + 3, b + 3, b + 1)

	func draw_arc(center: Vector2, radius: float, from: float, to: float, count: int,
			color: Color, width: float, antialiased: bool, scaled := false) -> void:
		if is_equal_approx(from, to):
			return
		var path := PackedVector2Array()
		for i in count:
			path.append(center + Vector2.from_angle(lerpf(from, to, float(i) / (count - 1))) * radius)
		draw_polyline(path, color, width, antialiased, scaled)

	func draw_circle(center: Vector2, radius: float, color: Color, _filled := true, _width := -1.0,
			antialiased := false, segments := 0, scaled := false) -> void:
		var count := segments if segments > 0 else clampi(ceili(radius * 1.6), 12, 40)
		var core := maxf(0, radius - FEATHER * 0.25) if antialiased else radius
		var fade := Color(color, 0.0)
		var start := _points.size()
		var stride := 2 if antialiased else 1
		_vertex(center, color)
		for i in count:
			var ray := Vector2.from_angle(i * TAU / count)
			_stroke_vertex(center, ray * core, color, scaled)
			if antialiased:
				_stroke_vertex(center, ray * (core + FEATHER * minf(core * 2.0, 1.0)), fade, scaled)
			var a := start + 1 + i * stride
			var b := start + 1 + ((i + 1) % count) * stride
			_tri(start, a, b)
			if antialiased:
				_quad_indices(a, a + 1, b + 1, b)

	func draw_texture_rect(texture: Texture2D, rect: Rect2, tile: bool, color: Color) -> void:
		flush()
		RenderingServer.canvas_item_add_texture_rect(item, rect, texture.get_rid(), tile, color)


## The nine map symbols are packed the first time a visible map needs them.
## Backplates, rings, halos and symbols are composited by one quad per site.
class DepositGlyphs extends RefCounted:
	const RESOURCES := ["vivres", "herbes", "bois", "pierre", "fer", "cristaux",
		"ambre_de_lisiere", "givre_de_scories", "foudre_de_veine"]
	const SLOT := 100
	var texture: ImageTexture
	var material := ShaderMaterial.new()

	func _init() -> void:
		if DisplayServer.get_name() == "headless":
			return
		var sheet := Image.create_empty(SLOT * 3, SLOT * 3, false, Image.FORMAT_RGBA8)
		for i in RESOURCES.size():
			var icon: Texture2D = Ui.RESOURCE_EMBLEMS[RESOURCES[i]]
			var glyph := icon.get_image()
			if glyph == null or glyph.is_empty():
				continue
			glyph.convert(Image.FORMAT_RGBA8)
			var position := Vector2i(i % 3, floori(i / 3.0)) * SLOT + Vector2i(2, 2)
			sheet.blit_rect(glyph, Rect2i(Vector2i.ZERO, glyph.get_size()), position)
		texture = ImageTexture.create_from_image(sheet)
		var shader := Shader.new()
		shader.code = """
shader_type canvas_item;
render_mode blend_premul_alpha;
uniform float map_zoom;
varying vec4 owner_color;

void vertex() {
	owner_color = COLOR;
}

vec4 over(vec4 below, vec4 above, float coverage) {
	float opacity = above.a * coverage;
	return vec4(above.rgb * opacity, opacity) + below * (1.0 - opacity);
}

float disc(float distance_px, float radius) {
	return clamp((radius + 0.9375 - distance_px) / 1.25, 0.0, 1.0);
}

void fragment() {
	float glyph = floor(UV.x * 0.5);
	bool rare = glyph >= 6.0;
	bool owned = owner_color.a > 0.0;
	float diameter = clamp(map_zoom * (owned ? 24.0 : 20.0), 11.0, 27.0);
	diameter = rare ? max(13.0, diameter + 3.0) : diameter;
	float radius = diameter * 0.49;
	vec2 local = (vec2(UV.x - glyph * 2.0, UV.y) - 0.5) * 48.0;
	float d = length(local);
	vec4 result = vec4(0.0);
	if (rare) {
		vec3 light = glyph < 7.0 ? vec3(1.0, 0.82, 0.51)
			: (glyph < 8.0 ? vec3(0.79, 0.95, 0.96) : vec3(0.88, 0.77, 1.0));
		result = over(result, vec4(light, 0.12), disc(d, radius + 6.0));
		result = over(result, vec4(light, 0.30), disc(d, radius + 3.0));
	}
	result = over(result, vec4(vec3(36.0, 51.0, 55.0) / 255.0, owned || rare ? 0.91 : 0.58),
		disc(d, radius));
	if (owned) {
		float ring = clamp((0.875 - abs(d - radius)) / 0.625, 0.0, 1.0);
		result = over(result, vec4(owner_color.rgb, 0.83), ring);
	}
	vec2 icon_uv = local / diameter + 0.5;
	if (all(greaterThanEqual(icon_uv, vec2(0.0))) && all(lessThanEqual(icon_uv, vec2(1.0)))) {
		vec2 slot = vec2(mod(glyph, 3.0), floor(glyph / 3.0));
		vec4 icon = texture(TEXTURE, (slot * 100.0 + 2.0 + icon_uv * 96.0) / 300.0);
		icon.a *= owned || rare ? 1.0 : 0.78;
		result = over(result, icon, 1.0);
	}
	COLOR = result;
}
"""
		material.shader = shader

	func paint(item: RID, zoom: float, markers: Array) -> void:
		if texture == null or markers.is_empty():
			return
		material.set_shader_parameter("map_zoom", zoom)
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		var uvs := PackedVector2Array()
		var indices := PackedInt32Array()
		for marker: Array in markers:
			var glyph := float(RESOURCES.find(marker[1]) * 2)
			var point: Vector2 = marker[0]
			var start := points.size()
			for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
				points.append(point + (corner - Vector2.ONE * 0.5) * 48.0)
				uvs.append(Vector2(glyph + corner.x, corner.y))
				colors.append(marker[2])
			for index in Ink.QUAD:
				indices.append(start + index)
		RenderingServer.canvas_item_add_triangle_array(item, indices, points, colors, uvs,
			PackedInt32Array(), PackedFloat32Array(), texture.get_rid())


func army_marker(base: Vector2, tint: Color) -> void:
	_canvas.draw_circle(base + Vector2(0, 2), 10.0, Ui.HUD, true, -1.0, true)
	_poly(base, [Vector2(-7, -7), Vector2(7, -7), Vector2(6, 2), Vector2(0, 7), Vector2(-6, 2)], tint)
	_canvas.draw_line(base + Vector2(0, -4), base + Vector2(0, 3), Ui.INK, 1.5, true)
	_canvas.draw_line(base + Vector2(-3, -1), base + Vector2(3, -1), Ui.INK, 1.5, true)


## Une, deux ou trois silhouettes donnent le sens de la colonne. L’effectif
## imprimé comprend chaque soldat de l’ordre reçu, même au-delà de trois, en format compact (« 1,2 k »).
func marching_company(base: Vector2, heading: Vector2, tint: Color, strength: int, phase: float) -> void:
	var facing := -1.0 if heading.x < 0 else 1.0
	var count := 1 if strength < 0 else mini(strength, 3)
	for i in count:
		var foot := base - heading * float(i * 8) + Vector2(0, i % 2 * 4 - 3)
		var stride := sin(phase * 6.4 + i * 1.7) * 2.4 if phase > 0.0 else 0.0
		var body := foot - Vector2(0, 8 + absf(stride) * .45)
		_canvas.draw_line(foot - Vector2(5,-1), foot + Vector2(5,1), Ui.HUD, 3, true)
		_canvas.draw_line(body, foot + Vector2(stride+1, 0), Ui.INK, 2.4, true)
		_canvas.draw_line(body, foot - Vector2(stride+1, 0), Ui.INK, 2.4, true)
		_poly(body, [Vector2(-3,-4),Vector2(3,-4),Vector2(4,4),Vector2(-4,3)], tint)
		_canvas.draw_circle(body + Vector2(facing,-6), 2.9, Ui.TEXT, true, -1, true)
		if i == 0:
			var staff := body + Vector2(facing*4, -17)
			_canvas.draw_line(staff, body + Vector2(facing*4,2), Ui.INK, 1.7, true)
			_poly(staff, [Vector2.ZERO,Vector2(-facing*9,0),Vector2(-facing*6,5),Vector2(0,4)], tint)
	if strength < 0:
		return
	var text := Format.troops(strength)
	var extent := Ui.SANS.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 13).x + 7
	var corner := base + Vector2(4, 4)
	_canvas.draw_rect(Rect2(corner, Vector2(extent, 17)), Ui.HUD)
	_canvas.draw_string(Ui.SANS, corner + Vector2(0,13), text, HORIZONTAL_ALIGNMENT_CENTER, extent, 13, Ui.TEXT)


## Caravane d’une route commerciale : une charrette bâchée à la teinte du siège, qui cahote au pas
## des colonnes en marche (même cadence que marching_company) ; escortée, un soldat la précède avec
## l’effectif de l’escorte, comme une armée. phase 0 : immobile (chargement, animations réduites).
func trade_caravan(base: Vector2, heading: Vector2, tint: Color, escort: int, phase: float) -> void:
	var facing := -1.0 if heading.x < 0 else 1.0
	var jolt := absf(sin(phase * 6.4)) * 1.3 if phase > 0.0 else 0.0
	var cart := base + Vector2(-facing * (6.0 if escort > 0 else 0.0), 0)
	_canvas.draw_line(cart + Vector2(-10, 1), cart + Vector2(10, 1), Ui.HUD, 3, true)
	_canvas.draw_line(cart + Vector2(facing * 7, -4), cart + Vector2(facing * 13, -6), Ui.INK, 1.6, true)
	_poly(cart + Vector2(0, -5 - jolt), [Vector2(-8, -4), Vector2(8, -4), Vector2(7, 3), Vector2(-7, 3)], TIMBER)
	_poly(cart + Vector2(0, -9 - jolt), [Vector2(-7, 0), Vector2(-5, -6), Vector2(5, -6), Vector2(7, 0)], tint)
	for x in [-4.5, 4.5]:
		_canvas.draw_circle(cart + Vector2(x, -1), 2.7, Ui.INK, true, -1, true)
		_canvas.draw_circle(cart + Vector2(x, -1), 1.0, TIMBER, true, -1, true)
	if escort > 0:
		marching_company(base + Vector2(facing * 12, 2), heading, tint, escort, phase)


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


static func deposit_radius(resource: String, owner: Color, zoom: float) -> float:
	var diameter := clampf(zoom * (24.0 if owner.a > 0.0 else 20.0), 11.0, 27.0)
	if ESSENCE_LIGHT.has(resource):
		diameter = maxf(13.0, diameter + 3.0)
	return diameter * 0.49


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
		"marche":
			# Marché de case (routes commerciales) : halle sous auvent rayé et étals.
			_plinth(p + Vector2(-1, 6), 47, 27, 3, Color("#b8a587"))
			_house(p + Vector2(-12, 6), 21, 12, 12, Color("#c8385e"), Color("#d8b48c"))
			for i in 4:
				var stall := p + Vector2(4 + i * 5.5, 3 - i * 1.2)
				_poly(stall, [Vector2(-3, 0), Vector2(3, -1), Vector2(3, 6), Vector2(-3, 7)],
					Color("#e9d6b0") if i % 2 == 0 else Color("#c8385e"))
			_banner(p + Vector2(18, -10), accent)
	if level > 1:
		for i in level - 1:
			_canvas.draw_circle(p + Vector2(-10 + i * 7, 22), 2.25, accent, true, -1, true)
	if ruined:
		_canvas.draw_line(p + Vector2(-15, 0), p + Vector2(-5, 7), accent, 2, true)
		_canvas.draw_line(p + Vector2(-5, 7), p + Vector2(1, 2), accent, 2, true)
		_canvas.draw_line(p + Vector2(1, 2), p + Vector2(9, 11), accent, 2, true)


static func footprint(style: String, point: Vector2) -> bool:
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

## Motifs posés sur la carte de terrain continue. Les pentes et les clairs de neige sont orientés au nord-ouest.
func valley_detail(p:Vector2, coord:Vector2i, kind:String, winter:bool, broad:bool) -> void:
	var shape:=posmod(coord.x*67+coord.y*43,31)
	var scale_factor:=2.25 if broad else 1.0
	if kind=="montagne" or kind=="colline":
		var slate:=Color("#75898a") if kind=="montagne" else Color("#82917b")
		var rise:=(44.0+shape*.8 if kind=="montagne" else 23.0+shape*.3)*scale_factor
		var width:=(48.0+shape*.55)*scale_factor
		_ridge(p+Vector2(-width*.35,0),width*.65,rise*.52,slate.darkened(.05),winter)
		_ridge(p+Vector2(width*.13,2),width,rise,slate,winter or kind=="montagne")
	elif kind=="foret":
		for i in (4 if broad else 6):
			var k:=float(shape+i*47)
			var pos:=p+Vector2(sin(k*1.72)*31.0,cos(k*.80)*16.0)*scale_factor
			var h:=(19.0+10.0*(.5+.5*sin(k*.65)))*scale_factor
			if i==1 and not winter:
				_broadleaf(pos,h,Color("#698463"))
				continue
			_pine(pos,h,Color("#547367"))
			if winter:
				_poly(pos,[Vector2(-h*.17,-h*.54),Vector2(.0,-h),Vector2(h*.085,-h*.58),Vector2(0,-h*.64)],Color("#c1cdbd"))
