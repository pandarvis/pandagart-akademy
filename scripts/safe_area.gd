extends RefCounted


## Insets in left, top, right, bottom order, in canvas units.
static func margins(safe_area: Rect2, canvas_size: Vector2, canvas_to_screen := Transform2D.IDENTITY) -> Vector4i:
	if not safe_area.has_area():
		return Vector4i.ZERO
	var canvas_safe := canvas_to_screen.affine_inverse() * safe_area
	var visible_safe := canvas_safe.intersection(Rect2(Vector2.ZERO, canvas_size))
	if not visible_safe.has_area():
		return Vector4i.ZERO
	var trailing := canvas_size - visible_safe.end
	return Vector4i(ceili(visible_safe.position.x), ceili(visible_safe.position.y),
		ceili(trailing.x), ceili(trailing.y))


static func viewport_margins(viewport: Viewport, simulated_area := Rect2()) -> Vector4i:
	var safe_area := simulated_area
	if not safe_area.has_area() and OS.has_feature("mobile"):
		safe_area = Rect2(DisplayServer.get_display_safe_area())
	if not safe_area.has_area():
		return Vector4i.ZERO
	# Le transform Godot s’arrête aux coordonnées de la fenêtre native.
	var canvas_to_display := viewport.get_screen_transform()
	canvas_to_display.origin += Vector2(viewport.get_tree().root.position)
	return margins(safe_area, viewport.get_visible_rect().size, canvas_to_display)


static func bounds(canvas_size: Vector2, insets: Vector4i) -> Rect2:
	return Rect2(Vector2(insets.x, insets.y), canvas_size - Vector2(insets.x + insets.z, insets.y + insets.w))


## Zone où un geste du jeu peut commencer, en unités du canvas : toute la largeur, sans les marges du
## haut (barre d’état, encoche) ni du bas (barre d’accueil d’iOS), laissées aux gestes du système.
static func gesture_bounds(canvas_size: Vector2, insets: Vector4i) -> Rect2:
	return Rect2(0.0, insets.y, canvas_size.x, maxf(0.0, canvas_size.y - insets.y - insets.w))


static func keyboard_inset(viewport: Viewport, height: int) -> int:
	return ceili(height / viewport.get_screen_transform().get_scale().y)


static func apply(control: Control, insets: Vector4i) -> void:
	control.offset_left = insets.x
	control.offset_top = insets.y
	control.offset_right = -insets.z
	control.offset_bottom = -insets.w
