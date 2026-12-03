extends AcceptDialog

const Ui = preload("res://scripts/ui.gd")
const AppVersion = preload("res://scripts/app_version.gd")


func _init(notes: Array) -> void:
	name = "QuoiDeNeuf"
	title = "Quoi de neuf ?"
	ok_button_text = "Fermer"
	exclusive = true
	borderless = true
	unresizable = true
	theme = Ui.theme().duplicate()
	theme.set_stylebox("panel", "AcceptDialog", Ui.box(Color("#163439"), Color("#bf9c64"), 8, 18, 12, 2))
	theme.set_stylebox("embedded_border", "Window", Ui.box(Color("#163439"), Color("#a88e64"), 8))
	Ui.button_surfaces(get_ok_button(), Ui.box(Color("#ead2a3"), Color("#f9e3b9"), 8, 16, 5),
		Ui.box(Color("#d8b77e"), Color("#ad8d58"), 8, 16, 5))
	for state in Ui.BUTTON_TEXT_STATES:
		get_ok_button().add_theme_color_override(state, Ui.INK)
	get_ok_button().custom_minimum_size.y = 49
	var content := Ui.stack(10)
	add_child(content)
	var seal := Ui.texture_icon(preload("res://assets/titre/sceau-lanterne.svg"), 0)
	seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	seal.custom_minimum_size.y = 56
	seal.size_flags_horizontal = Control.SIZE_FILL
	content.add_child(seal)
	var heading := Ui.label("Quoi de neuf ?", 28, Ui.GOLD, true)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(heading)
	var version := Ui.label("Version " + AppVersion.label(), 14, Ui.MUTED)
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(version)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	var bullets := Ui.stack(10)
	bullets.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(bullets)
	for line: String in notes:
		bullets.add_child(Ui.label("• " + line, 16, Ui.TEXT, false, true))
