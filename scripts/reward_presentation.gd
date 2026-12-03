extends RefCounted
## Effets de premier plan éphémères. La simulation reste propriétaire des gains et des rangs.

const Ui = preload("res://scripts/ui.gd")
const Fiche = preload("res://scripts/ui_fiche.gd")
const GOLD := Color("#ebc781")
const MINT := Color("#b2e3c9")


class Ribbon extends PanelContainer:
	var _locate: Callable
	var _moving := false
	var _accent := GOLD

	func show_reward(parent: Control, heading: String, title: String, emblem: Texture2D,
			locate: Callable, accent := GOLD) -> void:
		name = "BanniereRecompense"
		mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		accessibility_name = heading + ". " + title
		_locate = locate
		_moving = Ui.Motion.has_movement()
		_accent = accent
		var style := Ui.box(Color("#173836"), Color(accent, 0.8), 3, 12, 5, 1)
		style.shadow_color = Color("#1321248c")
		style.shadow_size = 3
		style.shadow_offset = Vector2(0, 3)
		add_theme_stylebox_override("panel", style)
		var row := Ui.row(9)
		add_child(row)
		row.add_child(Ui.texture_icon(emblem, 38))
		var words := Ui.stack(0)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(words)
		words.add_child(Fiche.words(heading, "caption", accent))
		words.add_child(Fiche.words(title, "section", Ui.TEXT))
		parent.add_child(self)
		modulate.a = 0.0
		Ui.Motion.Transition.run(self, &"_reward", 2.45, _sample, queue_free, Tween.TRANS_LINEAR)

	func _sample(t: float) -> void:
		var area: Rect2 = _locate.call()
		var points := Ui.point_scale(self)
		var width := minf(288.0 / points, maxf(64.0, area.size.x - 16.0 / points))
		size.x = width
		size.y = get_combined_minimum_size().y
		var enter := smoothstep(0.0, 0.13, t)
		var lift := (1.0 - enter) * 7.0 / points if _moving else 0.0
		position = Vector2(area.get_center().x - size.x * 0.5, area.position.y + 5.0 / points - lift)
		modulate.a = smoothstep(0.0, 0.055, t) * (1.0 - smoothstep(0.87, 1.0, t))

	func _draw() -> void:
		for side in [-1, 1]:
			var edge := 0.0 if side == -1 else size.x
			var tip := Vector2(edge + 10 * side, size.y * 0.50)
			var tail := PackedVector2Array([Vector2(edge, 5), Vector2(tip.x + side * 4, 8),
				tip, Vector2(tip.x + side * 4, size.y - 2), Vector2(edge, size.y - 6)])
			draw_colored_polygon(tail, Color("#365c52"))
			draw_line(Vector2(edge, 6), tail[1], Color(_accent, 0.8), 1.0, true)


class BuildingDust extends Control:
	var project: Callable
	var ground: Vector3
	var span: float
	var t := 0.0

	func _draw() -> void:
		var base: Vector2 = project.call(ground)
		var side: Vector2 = project.call(ground + Vector3.RIGHT * span)
		var radius := maxf(8.0, base.distance_to(side))
		var travel := 1.0 - pow(1.0 - t, 3)
		var dust_alpha := sin(PI * pow(t, 0.72)) * 0.6
		for i in 12:
			var angle := TAU * i / 12.0
			var offset := Vector2(cos(angle), sin(angle) * 0.35) * radius * (0.50 + travel * 0.46)
			offset.y -= radius * t * (0.10 + 0.04 * (i % 3))
			var dust := Color("#edd2a0") if i % 2 == 0 else Color("#bc9472")
			draw_circle(base + offset, radius * (0.03 + travel * 0.083) * (1.0 + 0.15 * (i % 3)), Color(dust, dust_alpha), true, -1.0, true)
		for i in 7:
			var angle := -PI + PI * (i + 0.5) / 7.0
			var offset := Vector2(cos(angle), sin(angle)) * radius * (0.42 + travel * 0.60)
			var shine := sin(PI * clampf((t - (i % 3) * 0.045) / 0.85, 0.0, 1.0))
			var p := base + offset - Vector2(0.0, radius * 0.45 * travel)
			var r := maxf(1.0, radius * 0.067) * shine
			if r >= 0.55:
				var light := Color(GOLD.lightened(0.4), shine)
				draw_line(p - Vector2.UP * r * 1.6, p + Vector2.UP * r * 1.6, light, 1.2, true)
				draw_line(p - Vector2.RIGHT * r, p + Vector2.RIGHT * r, light, 1.2, true)
				draw_circle(p, r * 0.38, light, true, -1.0, true)


static func building(stage: Control, holder: Node3D, ground: Vector3, span: float, project: Callable) -> void:
	if not Ui.Motion.has_movement() or not stage.is_visible_in_tree():
		return
	var dust := BuildingDust.new()
	dust.name = "PoussiereLivraison"
	dust.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dust.ground = ground
	dust.span = span
	dust.project = project
	stage.add_child(dust)
	dust.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Ui.Motion.Transition.run(dust, &"_dust", 0.80, func(t: float) -> void:
		dust.t = t
		dust.queue_redraw(), dust.queue_free, Tween.TRANS_LINEAR)
	Ui.Motion.Transition.run(holder, &"_rise", 0.42, func(t: float) -> void:
		# Le pivot du module est au sol, les fondations restent à leur place.
		var height := lerpf(0.84, 1.07, smoothstep(0.0, 0.44, t)) - 0.07 * smoothstep(0.44, 1.0, t)
		holder.scale = Vector3(1.0, height, 1.0), Callable(), Tween.TRANS_LINEAR)
