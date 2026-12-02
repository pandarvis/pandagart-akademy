extends RefCounted

const Ui = preload("res://scripts/ui.gd")


static func add_launcher(director: Node, parent: Control) -> void:
	var button := Ui.button("Son")
	button.pressed.connect(_open.bind(director, parent))
	parent.add_child(button)


static func _open(director: Node, parent: Control) -> void:
	var panel := AcceptDialog.new()
	panel.title = "Son"
	panel.ok_button_text = "Fermer"
	panel.exclusive = true
	panel.theme = parent.theme if parent.theme != null else Ui.theme()
	director.add_child(panel)
	var content := Ui.stack(8)
	panel.add_child(content)
	var music := _slider(content, "Musique", director.music_volume)
	var effects := _slider(content, "Bruitages", director.effects_volume)
	var mute := CheckButton.new()
	mute.text = "Couper les bruitages"
	mute.custom_minimum_size.y = 44
	mute.button_pressed = director.effects_muted
	content.add_child(mute)
	content.add_child(Ui.label("Musique : Willow Lane Waltz — turning_pages (Pixabay)", 13, Ui.MUTED, false, true))
	music.value_changed.connect(func(value: float) -> void: director.set_levels(value / 100, director.effects_volume, director.effects_muted))
	effects.value_changed.connect(func(value: float) -> void: director.set_levels(director.music_volume, value / 100, director.effects_muted))
	mute.toggled.connect(func(value: bool) -> void: director.set_levels(director.music_volume, director.effects_volume, value))
	panel.confirmed.connect(panel.queue_free)
	panel.canceled.connect(panel.queue_free)
	panel.popup_centered()


static func _slider(parent: VBoxContainer, title: String, level: float) -> HSlider:
	var label := Ui.label("", 16, Ui.TEXT)
	parent.add_child(label)
	var slider := HSlider.new()
	slider.accessibility_name = title
	slider.custom_minimum_size = Vector2(240, 44)
	slider.step = 1
	slider.value = roundf(100 * level)
	parent.add_child(slider)
	var display := func(value: float) -> void: label.text = "%s · %d %%" % [title, roundi(value)]
	slider.value_changed.connect(display)
	display.call(slider.value)
	return slider
