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


func footer_action(title: String, pressed: Callable, blocker := Callable()) -> Button:
	var command := Fiche.footer_button(context.shell.footer, title, pressed)
	if blocker.is_valid():
		var reason := Fiche.words("", "caption", Fiche.RED)
		context.shell.footer.add_child(reason)
		var update := func() -> void:
			reason.text = blocker.call()
			reason.visible = not reason.text.is_empty()
			Fiche.availability(command, reason.text)
		update.call()
		context.live_updates.append(update)
	return command
