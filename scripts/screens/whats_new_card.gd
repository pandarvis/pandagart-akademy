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
	theme = Ui.theme()
	get_ok_button().custom_minimum_size.y = 49
	var content := Ui.stack(10)
	add_child(content)
	content.add_child(Ui.label("Quoi de neuf ?", 25, Ui.GOLD, true))
	content.add_child(Ui.label("Version " + AppVersion.label(), 14, Ui.MUTED))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	var bullets := Ui.stack(10)
	bullets.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(bullets)
	for line: String in notes:
		bullets.add_child(Ui.label("• " + line, 16, Ui.TEXT, false, true))
