extends PanelContainer

const Ui = preload("res://scripts/ui.gd")
const Text = preload("res://scripts/tutorial/texts.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const World = preload("res://scripts/world.gd")
const Tech = preload("res://scripts/tech_catalog.gd")

signal restart_requested
signal closed

var layout: VBoxContainer
var body: VBoxContainer
var scroll: ScrollContainer
var title: Label
var back: Button
var previous: Callable


func _ready() -> void:
	name = "Grimoire"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_theme_stylebox_override("panel", Ui.box(Color(Ui.SHEET, 1.0), Ui.LINE, 14, 16, 12))
	layout = Ui.stack(8)
	add_child(layout)
	title = Ui.label("", 30, Ui.TEXT, true, true)
	layout.add_child(title)
	layout.add_child(Ui.Motion.StemRule.new())
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	layout.add_child(scroll)
	body = Ui.stack(10)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	var footer := Ui.row(8)
	layout.add_child(footer)
	back = _button(footer, Text.BACK, _back)
	_button(footer, Text.CLOSE, func() -> void: closed.emit())


func _back() -> void:
	if previous.is_valid():
		previous.call()
	else:
		closed.emit()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()


func _page(heading: String, parent := Callable()) -> void:
	title.text = heading
	previous = parent
	back.visible = parent.is_valid()
	for item in body.get_children():
		body.remove_child(item)
		item.queue_free()
	scroll.scroll_vertical = 0
	_focus_page.call_deferred()


func _focus_page() -> void:
	if not is_inside_tree():
		return
	var buttons: Array[Control] = []
	for node in find_children("*", "Button", true, false):
		if node.is_visible_in_tree():
			buttons.append(node)
	for i in buttons.size():
		var current := buttons[i]
		var next := current.get_path_to(buttons[(i + 1) % buttons.size()])
		var prior := current.get_path_to(buttons[i - 1])
		current.focus_next = next
		current.focus_previous = prior
		current.focus_neighbor_top = prior
		current.focus_neighbor_left = prior
		current.focus_neighbor_bottom = next
		current.focus_neighbor_right = next
	if not buttons.is_empty():
		buttons[0].grab_focus()


func _button(parent: Container, caption: String, action: Callable) -> Button:
	var button := Ui.button(caption)
	button.custom_minimum_size = Vector2(49, 49)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _paragraph(words: String) -> void:
	body.add_child(Ui.label(words, 17, Ui.TEXT, false, true))


func help(id: String, from_book := false) -> void:
	var entry: Array = Text.PAGES[id]
	_page(entry[0], rules if from_book else Callable())
	_paragraph(entry[1])
	_paragraph(entry[2])
	_button(body, Text.BOOK, index)
	if not from_book:
		_button(body, Text.SETTINGS, settings)


func settings() -> void:
	_page(Text.SETTINGS, index)
	_button(body, Text.RESTART, func() -> void: restart_requested.emit())


func index() -> void:
	_page(Text.BOOK)
	_button(body, Text.RULES, rules)
	for section: String in [Text.ORDERS, Text.HEROES, Text.UNITS, Text.RESOURCES]:
		_button(body, section, catalogue.bind(section))
	_button(body, Text.SETTINGS, settings)


func rules() -> void:
	_page(Text.RULES, index)
	for id in Text.PAGES:
		_button(body, Text.PAGES[id][0], help.bind(id, true))


func catalogue(section: String) -> void:
	_page(section, index)
	match section:
		Text.RESOURCES:
			for id in Text.GOODS:
				_entry(World.RESOURCE_NAMES.get(id, String(id).capitalize()), Text.GOODS[id])
			for spec: Dictionary in Tech.ESSENCES.values():
				_entry(spec["name"], Text.ESSENCE)
		Text.ORDERS:
			for spec: Dictionary in Catalog.FACTIONS.values():
				_entry(spec["name"], spec["description"])
		Text.HEROES:
			for spec: Dictionary in Catalog.HEROES.values():
				_entry(spec["name"], "%s · %s\n%s" % [Catalog.FACTIONS[spec["faction"]]["name"], spec["role"], spec["active"]["description"]])
		Text.UNITS:
			for spec: Dictionary in Catalog.UNITS.values():
				_entry(spec["name"], "%s · %s" % [Catalog.FACTIONS[spec["faction"]]["name"], spec["description"]])


func _entry(heading: String, description: String) -> void:
	body.add_child(Ui.label(heading, 22, Ui.GOLD, true, true))
	_paragraph(description)
	body.add_child(Ui.rule())
