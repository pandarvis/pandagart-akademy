extends RefCounted


static func has_movement() -> bool:
	return (DisplayServer.get_name() != "headless"
		and "--reduce-motion" not in OS.get_cmdline_user_args()
		and DisplayServer.accessibility_should_reduce_animation() != 1)


static func reveal_detail(content: Control) -> void:
	if not has_movement():
		return
	content.modulate.a = 0.72
	content.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT) \
		.tween_property(content, "modulate:a", 1.0, 0.22)


class SoftButton extends Button:
	var wash_style: StyleBoxFlat
	var _wash: Panel
	var _wash_tween: Tween

	func _ready() -> void:
		button_down.connect(_depress)
		button_up.connect(_release)

	func _depress() -> void:
		if _wash == null:
			_wash = Panel.new()
			_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_wash.add_theme_stylebox_override("panel", wash_style)
			_wash.modulate.a = 0
			add_child(_wash)
			_wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_wash.modulate.a = maxf(_wash.modulate.a, 0.065)
		_tint(0.21, 0.10)

	func _release() -> void:
		if _wash != null:
			_tint(0.0, 0.22)

	func _tint(target: float, duration: float) -> void:
		if _wash_tween != null:
			_wash_tween.kill()
		if DisplayServer.get_name() == "headless":
			_wash.modulate.a = target
			return
		_wash_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_wash_tween.tween_property(_wash, "modulate:a", target, duration)


class NavigationButton extends SoftButton:
	var emblem: TextureRect
	var caption: Label
	var _current := false
	var _turn: Tween

	func set_current(active: bool, animate: bool) -> void:
		if active == _current:
			return
		_current = active
		emblem.modulate = Color.WHITE if active else Color("#bdc9c8")
		caption.add_theme_color_override("font_color", Color("#ffe0ac") if active else Color("#c0d6ce"))
		if _turn != null:
			_turn.kill()
		if not active or not animate:
			emblem.position.y = 0.0
			emblem.scale = Vector2.ONE
			emblem.rotation = 0.0
			return
		_turn = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_turn.tween_property(emblem, "position:y", -4.0, 0.09)
		_turn.tween_property(emblem, "scale", Vector2(0.88, 1.04), 0.09)
		_turn.tween_property(emblem, "rotation", deg_to_rad(-9.0), 0.09)
		_turn.chain().tween_property(emblem, "position:y", 0.0, 0.21)
		_turn.parallel().tween_property(emblem, "scale", Vector2.ONE, 0.21)
		_turn.parallel().tween_property(emblem, "rotation", 0.0, 0.21)


class DetailSheet extends Control:
	var surface: PanelContainer
	var progress := 0.0
	var _frame := Rect2()
	var _tween: Tween
	var _slide := true

	func mount(parent: Control, finish: StyleBoxFlat) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		hide()
		surface = PanelContainer.new()
		surface.name = "DetailSurface"
		surface.add_theme_stylebox_override("panel", finish)
		surface.hide()
		surface.minimum_size_changed.connect(update_minimum_size)
		parent.add_child(surface)
		item_rect_changed.connect(_track_slot)

	func _get_minimum_size() -> Vector2:
		return surface.get_combined_minimum_size() if is_instance_valid(surface) else Vector2.ZERO

	func present(wanted: bool) -> void:
		if wanted == visible:
			return
		if _tween != null:
			_tween.kill()
		if not wanted:
			_track_slot()
		visible = wanted
		surface.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED if wanted else Control.MOUSE_BEHAVIOR_DISABLED
		surface.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED if wanted else Control.FOCUS_BEHAVIOR_DISABLED
		surface.set_meta("exiting", not wanted)
		if wanted:
			surface.show()
			_track_slot()
			_track_slot.call_deferred()
		if DisplayServer.get_name() == "headless":
			_set_progress(1.0 if wanted else 0.0)
			if not wanted:
				surface.hide()
			return
		_slide = (DisplayServer.accessibility_should_reduce_animation() != 1
			and "--reduce-motion" not in OS.get_cmdline_user_args())
		_set_progress(progress)
		var duration := (0.32 if wanted else 0.17) if _slide else 0.12
		_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tween.tween_method(_set_progress, progress, 1.0 if wanted else 0.0, duration)
		if not wanted:
			_tween.tween_callback(surface.hide)

	func _track_slot() -> void:
		if not visible:
			return
		_frame = get_global_rect()
		_set_progress(progress)

	func _set_progress(value: float) -> void:
		progress = value
		surface.size = _frame.size
		surface.global_position = _frame.position + Vector2(0.0, 23.0 * (1.0 - value) if _slide else 0.0)
		surface.modulate.a = value


class StemRule extends Control:
	var color := Color("#91b8ae")

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size.y = 10
		resized.connect(queue_redraw)

	func _draw() -> void:
		var center := Vector2(size.x * 0.5, 5)
		var ends := Color(color, 0.31)
		draw_line(Vector2(0, center.y), center - Vector2(23, 0), ends, 1.15, true)
		draw_line(center + Vector2(23, 0), Vector2(size.x, center.y), ends, 1.15, true)
		var sprig := PackedVector2Array([Vector2(-23, 0), Vector2(-15, 0), Vector2(-10, 2),
			Vector2(-5, 2), Vector2(1, -2), Vector2(6, -2), Vector2(12, 0), Vector2(23, 0)])
		for i in sprig.size():
			sprig[i] += center
		draw_polyline(sprig, color, 1.2, true)
		draw_colored_polygon(PackedVector2Array([center, center + Vector2(5, -5), center + Vector2(10, -4),
			center + Vector2(7, -1)]), color)
