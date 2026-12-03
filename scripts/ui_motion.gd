extends RefCounted

const TAB := 0.15
const GAUGE := 0.18
const FADE_REDUCED := 0.08
const GAIN := 0.26
const GAIN_COUNTER_DELAY := GAIN - GAUGE
const PRESSED_SCALE := 0.96
const Preferences = preload("res://scripts/presentation_preferences.gd")
static var preferences: Preferences:
	get: return Transition.preferences
static var _last_reward_pulse := -1000


class Transition:
	static var preferences := Preferences.new()
	## Réglage du jeu « Réduire les animations » (vrai : réduire) ; point d’injection des tests.
	static var _reduce_motion_reader: Callable
	## Préférence du système injectée (tests) : 1 réduire, 0 animer, -1 inconnue.
	static var _system_preference_reader: Callable
	## Nom de plateforme injecté (tests) à la place d’OS.get_name().
	static var _platform_reader: Callable
	## Fichier d’état de l’appareil injecté (tests) ; vide : user://appareil-ios.json, sur iOS seulement.
	static var _device_state_path := ""
	static var _device_state := {}
	static var _device_state_read_msec := -DEVICE_STATE_PERIOD_MSEC


	## Pont du fichier d’état de l’appareil, pour simuler le plugin natif (chemin vide : comportement normal).
	static func set_device_state_path(path := "") -> void:
		_device_state_path = path
		_device_state = {}
		_device_state_read_msec = Time.get_ticks_msec() - DEVICE_STATE_PERIOD_MSEC


	## État écrit par le plugin natif PandagartEnergie (ios/plugins/pandagart_energie, sans en-tête Godot) :
	## {"economie_energie": bool, "reduire_animations": bool}. Relu au plus une fois par seconde, car la
	## cité le consulte à chaque image. Sans plugin ni fichier : dictionnaire vide.
	static func device_state() -> Dictionary:
		var path := _device_state_path
		if path.is_empty():
			if not OS.has_feature("ios"):
				return {}
			path = DEVICE_STATE_FILE
		var now := Time.get_ticks_msec()
		if now - _device_state_read_msec >= DEVICE_STATE_PERIOD_MSEC:
			_device_state_read_msec = now
			_device_state = parse_device_state(FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else "")
		return _device_state


	## Garde seulement les deux booléens connus d’un texte JSON écrit par le plugin.
	static func parse_device_state(text: String) -> Dictionary:
		var json := JSON.new()
		var parsed: Variant = json.data if not text.is_empty() and json.parse(text) == OK else null
		var state := {}
		if parsed is Dictionary:
			for key in ["economie_energie", "reduire_animations"]:
				if parsed.get(key) is bool:
					state[key] = parsed[key]
		return state


	## Pont du réglage du jeu « Réduire les animations » (vrai : réduire).
	static func set_reduce_motion_reader(reader := Callable()) -> void:
		_reduce_motion_reader = reader


	## Pont de la préférence du système (1, 0 ou -1), pour simuler un appareil.
	static func set_system_preference_reader(reader := Callable()) -> void:
		_system_preference_reader = reader


	## Pont du nom de plateforme (« iOS », « Windows »…), pour simuler un appareil.
	static func set_platform_reader(reader := Callable()) -> void:
		_platform_reader = reader


	static func platform() -> String:
		return String(_platform_reader.call()) if _platform_reader.is_valid() else OS.get_name()


	## Tests headless sans pont : les transitions s’appliquent d’un coup.
	static func _instant() -> bool:
		return DisplayServer.get_name() == "headless" and not _reduce_motion_reader.is_valid() \
			and not _system_preference_reader.is_valid()


	static func _screen_points(control: Control) -> float:
		var density := DisplayServer.screen_get_scale() if platform() == "iOS" else 1.0
		return maxf(0.001, control.get_viewport().get_final_transform().get_scale().y / maxf(1.0, density))


	## Préférence « Réduire les animations » du système : 1 réduire, 0 animer, -1 inconnue. Le pilote iOS de
	## Godot 4.7 renvoie -1 ; le plugin natif PandagartEnergie, s’il est présent, écrit alors
	## UIAccessibility.isReduceMotionEnabled dans le fichier d’état de l’appareil.
	static func system_preference() -> int:
		if _system_preference_reader.is_valid():
			return int(_system_preference_reader.call())
		var preference := DisplayServer.accessibility_should_reduce_animation()
		if preference < 0:
			var state := device_state()
			if state.has("reduire_animations"):
				return int(state["reduire_animations"])
		return preference


	## Le système demande clairement moins d’animations (1). Préférence inconnue (-1) : rien n’est réduit.
	static func reduced_by_system() -> bool:
		return system_preference() == 1


	## Le jeu demande moins d’animations : réglage « Réduire les animations » ou « -- --reduce-motion ».
	static func reduced_by_game() -> bool:
		if preferences.reduce_motion or "--reduce-motion" in OS.get_cmdline_user_args():
			return true
		return _reduce_motion_reader.is_valid() and bool(_reduce_motion_reader.call())


	## Mouvement permis sur toutes les plateformes (iOS compris, même si la préférence est inconnue), sauf
	## demande claire du système (1) ou du jeu.
	static func has_movement() -> bool:
		if _instant():
			return false
		return not reduced_by_game() and not reduced_by_system()


	static func cancel(owner: Node, channel: StringName) -> void:
		if owner.has_meta(channel):
			var previous := owner.get_meta(channel) as Tween
			owner.remove_meta(channel)
			previous.kill()


	## Une transition par canal. En passant en mode réduit, appliquer son état final.
	static func run(owner: Node, channel: StringName, duration: float, draw_sample: Callable,
			done := Callable(), curve := Tween.TRANS_CUBIC, ease := Tween.EASE_OUT, delay := 0.0) -> void:
		cancel(owner, channel)
		if duration <= 0.0 or _instant() or not owner.is_inside_tree():
			draw_sample.call(1.0)
			if done.is_valid():
				done.call()
			return
		var moving := has_movement()
		var tween := owner.create_tween()
		owner.set_meta(channel, tween)
		var finish := func() -> void:
			owner.remove_meta(channel)
			if done.is_valid():
				done.call()
		tween.tween_method(func(elapsed: float) -> void:
			if not owner.has_meta(channel) or owner.get_meta(channel) != tween:
				return
			if moving and not has_movement():
				draw_sample.call(1.0)
				finish.call()
				tween.kill()
				return
			var sample := clampf((elapsed - delay) / duration, 0.0, 1.0)
			draw_sample.call(Tween.interpolate_value(0.0, 1.0, sample, 1.0, curve, ease)),
			0.0, duration + delay, duration + delay)
		tween.tween_callback(func() -> void:
			if owner.has_meta(channel) and owner.get_meta(channel) == tween:
				finish.call())


static func set_reduce_motion_reader(reader := Callable()) -> void:
	Transition.set_reduce_motion_reader(reader)


static func set_system_preference_reader(reader := Callable()) -> void:
	Transition.set_system_preference_reader(reader)


static func set_platform_reader(reader := Callable()) -> void:
	Transition.set_platform_reader(reader)


## Fichier écrit par le plugin natif iOS (ios/plugins/pandagart_energie) : NSProcessInfo.lowPowerModeEnabled et
## UIAccessibility.isReduceMotionEnabled (user:// = dossier Documents de l’app sur iOS).
const DEVICE_STATE_FILE := "user://appareil-ios.json"
const DEVICE_STATE_PERIOD_MSEC := 1000
static var _power_saving_reader: Callable


## Pont facultatif pour simuler le mode économie d’énergie (tests, démonstration).
static func set_power_saving_reader(reader := Callable()) -> void:
	_power_saving_reader = reader


## Mode économie d’énergie du système (iOS) ou demandé au lancement (« -- --eco-ville ») : l’ambiance de la
## cité se met au repos. Sans pont natif ni argument, le mode est réputé désactivé.
static func power_saving() -> bool:
	if _power_saving_reader.is_valid():
		return bool(_power_saving_reader.call())
	if "--eco-ville" in OS.get_cmdline_user_args():
		return true
	return bool(Transition.device_state().get("economie_energie", false))


static func has_movement() -> bool:
	return Transition.has_movement()


## Plusieurs retours confirmés au même instant (chantier + objectif) donnent un seul toucher.
static func reward_pulse(driver := Callable(Input, "vibrate_handheld")) -> bool:
	if not preferences.vibrations or not has_movement() or Transition.platform() not in ["iOS", "Android"]:
		return false
	var now := Time.get_ticks_msec()
	if now - _last_reward_pulse < 260:
		return false
	_last_reward_pulse = now
	driver.call(32, 0.28)
	return true


const MOTION_CAPTIONS := {
	"actives": "actives",
	"systeme": "réduites (système)",
	"jeu": "réduites (jeu)",
	"economie": "économie d’énergie",
}


## État des animations pour le diagnostic (Réglages, banc de mesure) : « actives », « systeme », « jeu » ou
## « economie ». Un mouvement réduit l’emporte sur l’économie d’énergie, qui ne met au repos que la cité.
static func motion_state() -> String:
	if Transition.reduced_by_system():
		return "systeme"
	if Transition.reduced_by_game() or Transition._instant():
		return "jeu"
	if power_saving():
		return "economie"
	return "actives"


## Ligne lisible, en lecture seule : « Animations : actives · préférence système inconnue (-1) · iOS ».
static func motion_status() -> String:
	var preference := Transition.system_preference()
	var known := {1: "réduire", 0: "animer"}
	return "Animations : %s · préférence système %s (%d) · %s" % [MOTION_CAPTIONS[motion_state()],
		known.get(preference, "inconnue"), preference, Transition.platform()]


static func cancel(owner: Node, channel: StringName) -> void:
	Transition.cancel(owner, channel)


static func reveal_detail(content: Control) -> void:
	if not content.has_meta(&"_ui_fade"):
		content.modulate.a = 0.0
	fade(content, 1.0)


## Les premiers portraits prennent la lumière dans l'ordre de lecture.
## Le conteneur conserve la géométrie des cartes, y compris pendant un toucher.
static func reveal_rows(rows: Container) -> void:
	if not has_movement():
		return
	for index in mini(rows.get_child_count(), 4):
		var row := rows.get_child(index) as Control
		if row == null:
			continue
		_reveal_row(row, index * 0.035)


static func _reveal_row(row: Control, delay: float) -> void:
	var rest := row.modulate
	var shade := rest * Color(0.78, 0.83, 0.88, 0.55)
	row.modulate = shade
	Transition.run(row, &"_ui_row_light", 0.18,
		func(t: float) -> void: row.modulate = shade.lerp(rest, t),
		Callable(), Tween.TRANS_CUBIC, Tween.EASE_OUT, delay)


static func fade(content: Control, opacity: float, duration := TAB, done := Callable()) -> void:
	var from := content.modulate.a
	var moving := has_movement()
	Transition.run(content, &"_ui_fade", duration if moving else FADE_REDUCED,
		func(t: float) -> void: content.modulate.a = lerpf(from, opacity, t),
		done, Tween.TRANS_CUBIC if moving else Tween.TRANS_LINEAR)


## Animer un dessin positionné librement dans son conteneur.
static func arrive(content: Control, resting: Vector2, lift_points := 6.0, duration := 0.16) -> void:
	var moving := has_movement()
	if not content.has_meta(&"_ui_fade"):
		content.position = resting + Vector2(0, lift_points / Transition._screen_points(content)) if moving else resting
		content.modulate.a = 0.0
	var from := content.position
	var opacity := content.modulate.a
	Transition.run(content, &"_ui_fade", duration if moving else FADE_REDUCED, func(t: float) -> void:
		content.position = from.lerp(resting, t) if has_movement() else resting
		content.modulate.a = lerpf(opacity, 1.0, t),
		Callable(), Tween.TRANS_CUBIC if moving else Tween.TRANS_LINEAR)


static func gauge(bar: Range, confirmed: float, duration := GAUGE) -> void:
	if bar.has_meta(&"_ui_gauge") and confirmed == bar.get_meta(&"_ui_gauge_target"):
		return
	bar.set_meta(&"_ui_gauge_target", confirmed)
	var from := bar.value
	Transition.run(bar, &"_ui_gauge", duration if has_movement() and not is_equal_approx(from, confirmed) else 0.0,
		func(t: float) -> void: bar.value = lerpf(from, confirmed, t))


## Points locaux au calque. Le propriétaire du calque déduplique les crédits confirmés.
static func fly_gain(layer: Control, chip: Control, from: Vector2, to: Vector2) -> bool:
	var active := 0
	for child in layer.get_children():
		if child.has_meta(&"_ui_gain") and not child.is_queued_for_deletion():
			active += 1
	if not has_movement() or active >= 2 or not layer.is_inside_tree():
		chip.free()
		return false
	chip.set_meta(&"_ui_gain", true)
	chip.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	chip.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(chip)
	chip.reset_size()
	var arc := 18.0 / Transition._screen_points(layer)
	var draw_sample := func(t: float) -> void:
		var travel := 0.5 - 0.5 * cos(PI * t)
		chip.position = from.lerp(to, travel) - chip.size * 0.5 + Vector2(arc * sin(PI * travel), 0.0)
		chip.modulate.a = minf(1.0, (1.0 - t) * GAIN / 0.06)
	draw_sample.call(0.0)
	Transition.run(chip, &"_ui_flight", GAIN, draw_sample, chip.queue_free, Tween.TRANS_LINEAR)
	return true


static func cancel_gains(layer: Control) -> void:
	for child in layer.get_children():
		if child.has_meta(&"_ui_gain"):
			cancel(child, &"_ui_flight")
			child.hide()
			child.queue_free()


class SoftButton extends Button:
	var wash_style: StyleBoxFlat
	var _wash: Panel
	var paint_scale := 1.0
	var _point_scale := 1.0
	var _paint_height := 0.0
	var _paint_width := 0.0

	func _ready() -> void:
		button_down.connect(_depress)
		button_up.connect(_release)
		resized.connect(_fit_paint)
		_fit_paint()

	func set_paint(height_points: float, width_points: float, points_per_unit: float) -> void:
		_paint_height = height_points
		_paint_width = width_points
		_point_scale = points_per_unit
		_fit_paint()

	func _depress() -> void:
		if _wash == null:
			_wash = Panel.new()
			_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_wash.add_theme_stylebox_override("panel", wash_style.duplicate() if wash_style else StyleBoxEmpty.new())
			_wash.modulate.a = 0
			add_child(_wash)
			_wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_wash.modulate.a = maxf(_wash.modulate.a, 0.065)
		var moving := Transition.has_movement()
		_press_paint(PRESSED_SCALE if moving else 1.0, 0.21, 0.07 if moving else 0.0, Tween.TRANS_QUAD)

	func _release() -> void:
		if _wash != null:
			var moving := Transition.has_movement()
			_press_paint(1.0, 0.0, 0.17 if moving else FADE_REDUCED,
				Tween.TRANS_BACK if moving else Tween.TRANS_LINEAR)

	func _press_paint(target_scale: float, tint: float, duration: float, curve: Tween.TransitionType) -> void:
		var from_scale := paint_scale
		var from_tint := _wash.modulate.a
		Transition.run(self, &"_ui_press", duration, func(t: float) -> void:
			paint_scale = lerpf(from_scale, target_scale if Transition.has_movement() else 1.0, t)
			_wash.modulate.a = lerpf(from_tint, tint, clampf(t, 0.0, 1.0))
			_fit_paint(), Callable(), curve)

	func _fit_paint() -> void:
		var face_size := Vector2(size.x if _paint_width <= 0.0 else _paint_width / _point_scale,
			size.y if _paint_height <= 0.0 else _paint_height / _point_scale)
		var inset := (size - face_size * paint_scale) * 0.5
		if _paint_height > 0.0:
			for state in [&"normal", &"pressed", &"disabled", &"focus"]:
				if has_theme_stylebox_override(state):
					_inset_box(get_theme_stylebox(state) as StyleBoxFlat, inset)
		if _wash != null:
			_inset_box(_wash.get_theme_stylebox("panel") as StyleBoxFlat, inset)

	func _inset_box(outline: StyleBoxFlat, inset: Vector2) -> void:
		if outline == null:
			return
		if not is_equal_approx(outline.expand_margin_top, -inset.y) or not is_equal_approx(outline.expand_margin_left, -inset.x):
			for side in [SIDE_LEFT, SIDE_RIGHT]:
				outline.set_expand_margin(side, -inset.x)
			for side in [SIDE_TOP, SIDE_BOTTOM]:
				outline.set_expand_margin(side, -inset.y)
		if outline.shadow_size > 0:
			var offset := lerpf(1.0, 2.0, inverse_lerp(PRESSED_SCALE, 1.0, paint_scale)) / _point_scale
			if not is_equal_approx(outline.shadow_offset.y, offset):
				outline.shadow_offset.y = offset


class NavigationButton extends SoftButton:
	var emblem: TextureRect
	var caption: Label
	var _current := false

	func set_current(active: bool, animate: bool) -> void:
		if active == _current:
			return
		_current = active
		emblem.modulate = Color.WHITE if active else Color("#bdc9c8")
		caption.add_theme_color_override("font_color", Color("#ffe0ac") if active else Color("#c0d6ce"))
		Transition.run(emblem, &"_ui_nav", 0.30 if active and animate and Transition.has_movement() else 0.0,
			func(t: float) -> void:
				var turn := sin(PI * t)
				emblem.position.y = -4.0 * turn
				emblem.scale = Vector2.ONE.lerp(Vector2(0.88, 1.04), turn)
				emblem.rotation = deg_to_rad(-9.0) * turn,
			Callable(), Tween.TRANS_LINEAR)


class DetailSheet extends Control:
	signal closed

	var surface: PanelContainer
	var progress := 0.0
	var _frame := Rect2()
	var _clip: Control
	var _offset := 1.0

	func mount(parent: Control, finish: StyleBox) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		hide()
		_clip = Control.new()
		_clip.clip_contents = true
		_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(_clip)
		surface = PanelContainer.new()
		surface.name = "DetailSurface"
		surface.add_theme_stylebox_override("panel", finish)
		surface.hide()
		surface.minimum_size_changed.connect(update_minimum_size)
		_clip.add_child(surface)
		item_rect_changed.connect(_track_slot)

	func _get_minimum_size() -> Vector2:
		return surface.get_combined_minimum_size() if is_instance_valid(surface) else Vector2.ZERO

	func present(wanted: bool, restore_focus: Control = null) -> void:
		if wanted == visible:
			return
		Transition.cancel(self, &"_ui_sheet")
		if not wanted:
			_track_slot()
		visible = wanted
		var opening_from_closed := wanted and not surface.visible
		surface.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED if wanted else Control.MOUSE_BEHAVIOR_DISABLED
		surface.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED if wanted else Control.FOCUS_BEHAVIOR_DISABLED
		surface.set_meta("exiting", not wanted)
		if wanted:
			_show_sheet(opening_from_closed)
			return
		if is_instance_valid(restore_focus) and restore_focus.is_visible_in_tree():
			restore_focus.grab_focus()
		_animate_presentation(false)

	func _show_sheet(opening_from_closed: bool) -> void:
		surface.show()
		_track_slot()
		_track_slot.call_deferred()
		_animate_presentation(true, opening_from_closed)

	func _animate_presentation(wanted: bool, opening_from_closed := false) -> void:
		var done := func() -> void:
			if not wanted:
				surface.hide()
				_offset = 1.0
				closed.emit()
		if not Transition.has_movement():
			_offset = 0.0
			var opacity := 0.0 if opening_from_closed else surface.modulate.a
			_draw_at(_offset, opacity)
			Transition.run(self, &"_ui_sheet", FADE_REDUCED,
				func(t: float) -> void: _draw_at(0.0, lerpf(opacity, float(wanted), t)),
				done, Tween.TRANS_LINEAR)
			return
		var start := _offset
		var opacity := 1.0 if opening_from_closed else surface.modulate.a
		_draw_at(start, opacity)
		if wanted:
			Transition.run(self, &"_ui_sheet", 0.26, func(t: float) -> void:
				var rebound := minf(6.0, absf(start) * 8.0)
				var overshoot := -rebound / maxf(1.0, _sheet_rect().size.y * Transition._screen_points(self))
				var first := 0.17 / 0.26
				var y: float = (Tween.interpolate_value(start, overshoot - start, t / first, 1.0,
					Tween.TRANS_CUBIC, Tween.EASE_OUT) if t < first else
					Tween.interpolate_value(overshoot, -overshoot, (t - first) / (1.0 - first), 1.0,
						Tween.TRANS_CUBIC, Tween.EASE_OUT))
				_draw_at(y, lerpf(opacity, 1.0, t)),
				done, Tween.TRANS_LINEAR)
		else:
			Transition.run(self, &"_ui_sheet", 0.16,
				func(t: float) -> void: _draw_at(lerpf(start, 1.0, t), opacity),
				done, Tween.TRANS_QUAD, Tween.EASE_IN)

	func begin_drag() -> void:
		Transition.cancel(self, &"_ui_sheet")

	func drag_by(delta_points: float) -> void:
		if visible and Transition.has_movement():
			var travel := maxf(1.0, _frame.size.y * Transition._screen_points(self))
			_draw_at(clampf(_offset + delta_points / travel, -1.0, 1.0), 1.0)

	func should_dismiss(distance_points: float, speed_points: float) -> bool:
		var threshold := minf(96.0, _sheet_rect().size.y * Transition._screen_points(self) * 0.24)
		return distance_points >= threshold or (distance_points >= 16.0 and speed_points >= 700.0)

	func settle() -> void:
		if not visible:
			return
		var start := _offset
		var opacity := surface.modulate.a
		var moving := Transition.has_movement()
		if not moving:
			_draw_at(0.0, opacity)
		Transition.run(self, &"_ui_sheet", GAUGE if moving else FADE_REDUCED, func(t: float) -> void:
			_draw_at(lerpf(start, 0.0, t) if Transition.has_movement() else 0.0, lerpf(opacity, 1.0, t)),
			Callable(), Tween.TRANS_CUBIC if moving else Tween.TRANS_LINEAR)

	func _track_slot() -> void:
		if not visible:
			return
		_frame = get_global_rect()
		var parent := _clip.get_parent() as Control
		_clip.global_position = Vector2(_frame.position.x, parent.global_position.y)
		_clip.size = Vector2(_frame.size.x, maxf(0.0, _frame.end.y - parent.global_position.y))
		_draw_at(_offset, surface.modulate.a)

	func _draw_at(offset: float, opacity: float) -> void:
		_offset = offset
		progress = minf(clampf(1.0 - offset, 0.0, 1.0), opacity)
		var rect := _sheet_rect()
		surface.size = rect.size
		surface.global_position = rect.position + Vector2(0.0, rect.size.y * offset)
		surface.modulate.a = opacity

	func _sheet_rect() -> Rect2:
		return _frame


class RollingCounter extends Control:
	var total := 0
	var text: String:
		get: return _caption
	var face: Font = ThemeDB.fallback_font
	var font_size := 15
	var tint := Color.WHITE
	var accessible_caption := ""
	var _caption := ""
	var _outgoing := ""
	var _offsets := PackedFloat32Array()
	var _direction := 1.0
	var _roll := 1.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		resized.connect(queue_redraw)

	func set_total(value: int, display := "", delay := 0.0, animate := true) -> void:
		var caption := str(value) if display.is_empty() else display
		accessibility_name = str(value) if accessible_caption.is_empty() else "%s · %s" % [accessible_caption, value]
		if value == total and _caption == caption and animate:
			return
		var previous := total
		var width := maxi(_caption.length(), caption.length())
		if _roll < 1.0:
			width = maxi(width, _outgoing.length())
		var before := _caption.lpad(width)
		var outgoing := _outgoing.lpad(width)
		var offsets := PackedFloat32Array()
		if _roll < 1.0:
			# Reprendre chaque colonne avec le caractère le plus proche du centre.
			var padding := width - _offsets.size()
			for col in width:
				var start := _offsets[col - padding] if col >= padding else 0.0
				var top := lerpf(start, -_direction, _roll)
				var bottom := _direction * (1.0 - _roll)
				if outgoing[col] == before[col]:
					offsets.append(lerpf(start, 0.0, _roll))
				elif absf(top) < absf(bottom):
					before[col] = outgoing[col]
					offsets.append(top)
				else:
					offsets.append(bottom)
		else:
			offsets.resize(width)
		_direction = 1.0 if value >= previous else -1.0
		total = value
		_outgoing = before
		_offsets = offsets
		_caption = caption
		update_minimum_size()
		var duration := GAUGE if animate and Transition.has_movement() and not before.strip_edges().is_empty() else 0.0
		_roll = 0.0
		queue_redraw()
		Transition.run(self, &"_ui_counter", duration, func(t: float) -> void:
			_roll = t
			queue_redraw()
			if t >= 1.0:
				update_minimum_size(),
			Callable(), Tween.TRANS_CUBIC, Tween.EASE_OUT, delay)

	func _get_minimum_size() -> Vector2:
		var width := text_width(_caption)
		if _roll < 1.0:
			var after := _caption.lpad(_outgoing.length())
			width = 0.0
			for col in _outgoing.length():
				width += maxf(_advance(_outgoing[col]), _advance(after[col]))
		return Vector2(width, ceilf(face.get_height(font_size)))

	func text_width(caption: String) -> float:
		var width := 0.0
		for glyph in caption:
			width += _advance(glyph)
		return width

	func _advance(glyph: String) -> float:
		return ceilf(face.get_string_size("0" if glyph.is_valid_int() else glyph,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)

	func _draw() -> void:
		var line := size.y
		var y := (line - face.get_height(font_size)) * 0.5 + face.get_ascent(font_size)
		var count := _outgoing.length() if _roll < 1.0 else _caption.length()
		var after := _caption.lpad(count)
		var x := size.x
		for col in range(count - 1, -1, -1):
			var advance := _advance(after[col])
			if _roll < 1.0:
				advance = maxf(advance, _advance(_outgoing[col]))
			x -= advance
			if _roll >= 1.0:
				_draw_glyph(after[col], x, y, advance)
			elif _outgoing[col] == after[col]:
				_draw_glyph(after[col], x, y + line * lerpf(_offsets[col], 0.0, _roll), advance)
			else:
				_draw_glyph(_outgoing[col], x, y + line * lerpf(_offsets[col], -_direction, _roll), advance)
				_draw_glyph(after[col], x, y + line * _direction * (1.0 - _roll), advance)

	func _draw_glyph(glyph: String, x: float, y: float, advance: float) -> void:
		draw_string(face, Vector2(x, y), glyph, HORIZONTAL_ALIGNMENT_CENTER, advance, font_size, tint)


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
