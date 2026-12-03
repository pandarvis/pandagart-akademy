extends Control
## Les deux battants du portail sont imprimés sur une seule texture, réfléchie à droite.

const LEAF = preload("res://assets/titre/battant-vitrail.svg")
const Ui = preload("res://scripts/ui.gd")
var travel := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Ui.Motion.Transition.run(self, &"vitrail", 2.45, _pose, queue_free, Tween.TRANS_SINE)


func _pose(phase: float) -> void:
	travel = smoothstep(0.08, 0.96, phase)
	queue_redraw()


func _draw() -> void:
	var half_width := ceilf(size.x * 0.5)
	var offset := travel * (half_width + 1.0)
	var leaf := Rect2(0, 0, half_width, size.y)
	draw_set_transform(Vector2(-offset, 0))
	draw_texture_rect(LEAF, leaf, false)
	draw_set_transform(Vector2(size.x + offset, 0), 0.0, Vector2(-1.0, 1.0))
	draw_texture_rect(LEAF, leaf, false)
