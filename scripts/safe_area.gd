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


static func apply(root: Control) -> void:
	if not OS.has_feature("mobile"):
		return
	var viewport := root.get_viewport()
	var insets := margins(Rect2(DisplayServer.get_display_safe_area()), viewport.get_visible_rect().size,
		viewport.get_screen_transform())
	root.offset_left = insets.x
	root.offset_top = insets.y
	root.offset_right = -insets.z
	root.offset_bottom = -insets.w
	root.clip_contents = insets != Vector4i.ZERO
