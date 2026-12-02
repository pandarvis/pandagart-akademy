extends RefCounted
## Contexte partagé des écrans et fiches, injecté une fois par la scène principale.

const World = preload("res://scripts/world.gd")
const Ui = preload("res://scripts/ui.gd")
const Fiche = preload("res://scripts/ui_fiche.gd")
const Valley = preload("res://scripts/valley_session.gd")
const Territory = preload("res://scripts/territory.gd")

var context: Control
var game_world: World:
	get: return context.world
var session: Valley:
	get: return context._valley


func setup(host: Control) -> void:
	context = host


func territory_data() -> Dictionary:
	return Territory.seat_view(context.territory_map(), context.territory_seat())


func action_button(parent: Container, text: String, pressed: Callable, primary := false, on_paper := false) -> Button:
	var button := Fiche.button(text, primary) if on_paper else Ui.button(text, primary)
	parent.add_child(button)
	button.pressed.connect(pressed)
	return button
