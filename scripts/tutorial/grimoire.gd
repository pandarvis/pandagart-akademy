extends PanelContainer

const Ui = preload("res://scripts/ui.gd")
const Fiche = preload("res://scripts/ui_fiche.gd")
const Text = preload("res://scripts/tutorial/texts.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const World = preload("res://scripts/world.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const AppVersion = preload("res://scripts/app_version.gd")
const WhatsNew = preload("res://scripts/whats_new.gd")

signal restart_requested
signal skip_requested
signal closed
signal feedback_requested

const GESTURES := {
	"Faire travailler un habitant": "population",
	"Trouver du bois": "deposit",
	"Préparer une expédition": "expedition",
}
const GROUPS := {
	"Cité et réserves": ["city", "population", "resource", "research", "chronicle"],
	"Territoires et bourgs": ["map", "tile", "deposit", "settlement", "bot"],
	"Armée et combats": ["heroes", "units", "expedition", "battle", "campaigns", "forge", "armory"],
	"Commerce et vallée": ["market", "valley", "caravan"],
}

var layout: VBoxContainer
var body: VBoxContainer
var scroll: ScrollContainer
var title: Label
var back: Button
var close: Button
var previous: Callable
var guided_active: Callable


func _ready() -> void:
	name = "Grimoire"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_theme_stylebox_override("panel", Ui.parchment(24, 21))
	layout = Ui.stack(8)
	add_child(layout)
	var header := Fiche.header(Text.BOOK, "", Ui.NAV_EMBLEMS["chronique"], func() -> void: closed.emit())
	layout.add_child(header)
	title = header.find_child("Titre", true, false)
	header.get_node("Fermer").hide()
	layout.add_child(Fiche.rule())
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	layout.add_child(scroll)
	body = Ui.stack(10)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	_button(layout, "Envoyer un retour", func() -> void: feedback_requested.emit())
	var footer := Ui.row(8)
	layout.add_child(footer)
	back = _button(footer, Text.BACK, _back)
	close = Fiche.button(Text.CLOSE, true)
	close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close.pressed.connect(func() -> void: closed.emit())
	footer.add_child(close)


func _back() -> void:
	if previous.is_valid():
		previous.call()
	else:
		closed.emit()


func _input(event: InputEvent) -> void:
	if not get_parent().feedback.visible and event.is_action_pressed("ui_cancel"):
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
	var button := Fiche.button(caption)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _paragraph(words: String) -> void:
	body.add_child(Fiche.words(words))


func help(id: String, parent := Callable(), heading := "") -> void:
	_page(Text.PAGES[id][0] if heading.is_empty() else heading, parent)
	_paragraph(Text.page(id))
	_button(body, Text.BOOK, index)
	if not parent.is_valid():
		_button(body, Text.SETTINGS, settings)


func settings() -> void:
	_page(Text.SETTINGS, index)
	_button(body, Text.GUIDED_RESTART, func() -> void: restart_requested.emit())
	if guided_active.is_valid() and guided_active.call():
		_button(body, Text.GUIDED_SKIP, func() -> void: skip_requested.emit())


func index() -> void:
	_page(Text.BOOK)
	_section("Les premiers gestes")
	for caption: String in GESTURES:
		_button(body, caption, help.bind(GESTURES[caption], index, caption))
	body.add_child(Fiche.rule())
	_button(body, Text.RULES, rules)
	for section: String in [Text.ORDERS, Text.HEROES, Text.UNITS, Text.RESOURCES]:
		_button(body, section, catalogue.bind(section))
	_button(body, "Nouveautés", news)
	_button(body, Text.SETTINGS, settings)


func news() -> void:
	_page("Nouveautés", index)
	_paragraph("Version " + AppVersion.label())
	var release := WhatsNew.release_notes(AppVersion.marketing())
	var specific := WhatsNew.build_notes(AppVersion.marketing(), AppVersion.build())
	if release.is_empty() and specific.is_empty():
		_paragraph("Aucune nouveauté annoncée pour cette version.")
	for line: String in specific + release:
		_paragraph("• " + line)


func rules() -> void:
	_page(Text.RULES, index)
	for group: String in GROUPS:
		_section(group)
		for id: String in GROUPS[group]:
			_button(body, Text.PAGES[id][0], help.bind(id, rules))


func catalogue(section: String) -> void:
	_page(section, index)
	match section:
		Text.RESOURCES:
			for id in Text.GOODS:
				var description: String = Text.GOODS[id]
				if id == "vivres":
					description = description % World.FOOD_PER_RESIDENT
				_entry("Repas" if id == "vivres" else World.RESOURCE_NAMES.get(id, String(id).capitalize()), description)
			for id: String in Tech.ESSENCES:
				_entry(Tech.ESSENCES[id]["name"], Text.ESSENCES[id])
		Text.ORDERS:
			for id: String in Catalog.FACTIONS:
				_order_entry(id)
		Text.HEROES:
			for spec: Dictionary in Catalog.HEROES.values():
				_entry(spec["name"], "%s · %s\n%s" % [Catalog.FACTIONS[spec["faction"]]["name"], spec["role"], spec["active"]["description"]])
		Text.UNITS:
			for spec: Dictionary in Catalog.UNITS.values():
				_entry(spec["name"], "%s · %s" % [Catalog.FACTIONS[spec["faction"]]["name"], spec["description"]])


func _entry(heading: String, description: String) -> void:
	_section(heading)
	_paragraph(description)
	body.add_child(Fiche.rule())


func _order_entry(id: String) -> void:
	var spec: Dictionary = Catalog.FACTIONS[id]
	var heading := Ui.row(12)
	body.add_child(heading)
	heading.add_child(Ui.crest(id, 74))
	var identity := Ui.stack(2)
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.add_child(identity)
	identity.add_child(Fiche.words(spec["name"], "section", Fiche.GREEN))
	identity.add_child(Fiche.words(Ui.BOT_FACTIONS[id]["motto"], "section"))
	_paragraph(spec["description"])
	body.add_child(Fiche.rule())


func _section(heading: String) -> void:
	body.add_child(Fiche.words(heading, "section", Fiche.GREEN))
