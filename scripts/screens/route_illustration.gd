extends Control
## Chemin de la caravane, lu depuis les bornes du contrat. Aucun temps propre.

var fraction := 0.0:
	set(value):
		var next := clampf(value, 0.0, 1.0)
		if not is_equal_approx(fraction, next):
			fraction = next
			queue_redraw()


func set_journey(start: int, finish: int, at: int) -> void:
	fraction = float(at - start) / maxf(1, finish - start)
	accessibility_name = "Caravane en route · %d %%" % roundi(fraction * 100)


func _ready() -> void:
	custom_minimum_size.y = 25
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var start := Vector2(9, 17)
	var end := Vector2(maxf(10, size.x - 9), 17)
	var brass := Color("#9a7951")
	var ink := Color("#365c50")
	draw_dashed_line(start, end, brass, 1.0, 4.0, true)
	var cart := start.lerp(end, fraction)
	draw_line(start, cart, ink, 2, true)
	for stop in [start, end]:
		draw_circle(stop, 3.5, brass, true, -1.0, true)
		draw_circle(stop, 1.5, Color("#f4dbae"), true, -1.0, true)
	var basket := PackedVector2Array([cart + Vector2(-7, -11), cart + Vector2(6, -11),
		cart + Vector2(4, -4), cart + Vector2(-5, -4)])
	draw_colored_polygon(basket, ink)
	draw_line(cart + Vector2(-8, -11), cart + Vector2(6, -11), brass, 2, true)
	draw_line(cart + Vector2(5, -7), cart + Vector2(10, -9), ink, 1.5, true)
	for x in [-4, 3]:
		draw_circle(cart + Vector2(x, -2.5), 2.4, ink, true, -1.0, true)
