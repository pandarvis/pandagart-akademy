extends Control
## Voile et infobulle dessinés au-dessus du jeu, dans le même repère que les cibles.

const Ui = preload("res://scripts/ui.gd")
const Fiche = preload("res://scripts/ui_fiche.gd")
const SafeArea = preload("res://scripts/safe_area.gd")
const Text = preload("res://scripts/tutorial/texts.gd")
const VEIL := Color(0.055, 0.075, 0.095, 0.29)

var target_rect := Rect2()
var target_action := Callable()
var _card: PanelContainer
var _title: Label
var _body: Label
var _skip: Button
var _next: Button
var _veil_visible := false
var _halo := Ui.box(Color.TRANSPARENT, Color("#ffe4a0"), 10, 0, 0, 2)
var _edge := Ui.box(Color.TRANSPARENT, Color("#23343b"), 12, 0, 0, 2)


func mount_spotlight() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card = Ui.panel(Ui.box(Fiche.PAPER, Fiche.RULE, 12, 14, 8, 1))
	_card.name = "InfobulleTutoriel"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	var content := Ui.stack(4)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(content)
	_title = Fiche.words("", "title")
	_body = Fiche.words("")
	content.add_child(_title)
	content.add_child(_body)
	var controls := HBoxContainer.new()
	controls.alignment = BoxContainer.ALIGNMENT_END
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(controls)
	_skip = Fiche.link(Text.GUIDED_SKIP)
	_skip.name = "PasserTutoriel"
	_skip.icon = null
	controls.add_child(_skip)
	_next = Fiche.button(Text.GUIDED_NEXT, true)
	controls.add_child(_next)
	_card.hide()


func tip_visible() -> bool:
	return _card.visible and not _veil_visible


func hide_spotlight() -> void:
	_card.hide()
	_veil_visible = false
	target_rect = Rect2()
	target_action = Callable()
	queue_redraw()


func present_tip(words: Array, anchor: Rect2, safe: Rect2, guide: bool, action: Callable,
		fallback := "", avoid := Rect2(), modal := true) -> void:
	_title.text = words[0]
	_body.text = words[1]
	_card.show()
	_veil_visible = guide and modal
	_skip.visible = guide
	_next.text = fallback
	_next.accessibility_name = fallback
	_next.visible = not fallback.is_empty()
	_skip.get_parent().visible = guide
	var margin := 12.0 / Ui.point_scale(self)
	var width := minf(340.0 / Ui.point_scale(self), safe.size.x - 2.0 * margin)
	_card.size.x = width
	_card.size.y = _card.get_combined_minimum_size().y
	var bounded := safe.grow(-margin)
	var forbidden := anchor.merge(avoid) if avoid.has_area() and anchor.intersects(avoid.grow(margin)) else anchor
	var above := forbidden.position.y - margin - _card.size.y
	var below := forbidden.end.y + margin
	var y := bounded.end.y - _card.size.y
	if not forbidden.has_area():
		y = bounded.position.y
	elif below + _card.size.y <= bounded.end.y and (above < bounded.position.y or forbidden.get_center().y < safe.get_center().y):
		y = below
	elif above >= bounded.position.y:
		y = above
	elif avoid.has_area() and Rect2(Vector2(bounded.position.x, y), _card.size).intersects(avoid):
		y = bounded.position.y
	_card.position = Vector2(bounded.get_center().x - width * 0.5, maxf(bounded.position.y, y)).round()
	target_rect = _button_rect(_next, safe) if _next.visible else anchor
	target_action = action
	queue_redraw()


func _button_rect(control: Control, safe: Rect2) -> Rect2:
	if not is_instance_valid(control) or not control.is_visible_in_tree() or not safe.has_area():
		return Rect2()
	var transform := get_global_transform_with_canvas().affine_inverse() * control.get_global_transform_with_canvas()
	var rect := transform * Rect2(Vector2.ZERO, control.size)
	var minimum := Fiche.TARGET / Ui.point_scale(self)
	if rect.size.x < minimum or rect.size.y < minimum:
		var actual := rect.size.maxf(minimum)
		rect = Rect2(rect.get_center() - actual * 0.5, actual)
	return rect if safe.encloses(rect) else Rect2()


func _draw() -> void:
	if not _veil_visible:
		return
	var hole := target_rect.intersection(Rect2(Vector2.ZERO, size))
	if not hole.has_area():
		draw_rect(Rect2(Vector2.ZERO, size), VEIL)
		return
	draw_rect(Rect2(0, 0, size.x, hole.position.y), VEIL)
	draw_rect(Rect2(0, hole.end.y, size.x, size.y - hole.end.y), VEIL)
	draw_rect(Rect2(0, hole.position.y, hole.position.x, hole.size.y), VEIL)
	draw_rect(Rect2(hole.end.x, hole.position.y, size.x - hole.end.x, hole.size.y), VEIL)
	if not _next.visible:
		draw_style_box(_edge, hole.grow(3))
		draw_style_box(_halo, hole.grow(1))
