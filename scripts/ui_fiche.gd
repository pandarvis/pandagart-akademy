extends RefCounted
## Composants de présentation. Les écrans gardent leurs ordres, données et signaux.
const Ui = preload("res://scripts/ui.gd")
const Format = preload("res://scripts/ui_format.gd")
const TITLE_FACE = preload("res://assets/Grenze.ttf")
const ACADEMY = preload("res://assets/interface/blason-academie.svg")
const GREENHOUSE = preload("res://assets/interface/blason-serre.svg")
const FORGE = preload("res://assets/interface/blason-forge.svg")
const INK := Color("#263537")
const SECONDARY := Color("#505b52")
const PAPER := Color("#f1e2c2")
const RULE := Color("#bca783")
const GREEN := Color("#28574c")
const RED := Color("#873c38")
const SOFT := Color("#dfd1b3")
const CLEAR := Color.TRANSPARENT
## Tailles du canvas 430, pour garantir les minima sur l’écran de 390.
const TOUCH := 49
const ROLES := { # taille du corps, hauteur de ligne cible, graisse
	"title": [36, 40, 600], "section": [26, 31, 600], "body": [19, 26, 400],
	"number": [22, 27, 600], "caption": [16, 21, 500], "action": [18, 24, 600],
}
static var _faces := {}

static func face(role: String) -> FontVariation:
	if not _faces.has(role):
		var font := FontVariation.new()
		font.base_font = TITLE_FACE if role in ["title", "section"] else Ui.SANS
		font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): ROLES[role][2]}
		if role in ["number", "action"]:
			font.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
		_faces[role] = font
	return _faces[role]

static func words(value: String, role := "body", color := INK) -> Label:
	var label := Label.new()
	label.text = value
	style_words(label, role, color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

static func style_words(label: Label, role: String, color: Color) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	label.add_theme_font_override("font", face(role))
	var size_px: int = ROLES[role][0]
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_constant_override("line_spacing", ROLES[role][1] - ceili(face(role).get_height(size_px)))
	label.add_theme_color_override("font_color", color)

static func rule() -> ColorRect:
	var line := ColorRect.new()
	line.color = RULE
	line.custom_minimum_size.y = 1
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line

static func button(caption: String, primary := false) -> Button:
	var b := Ui.Motion.SoftButton.new()
	b.wash_style = Ui.box(Color("#d8eedc"), CLEAR, 7)
	b.text = caption
	b.accessibility_name = caption
	style_button(b, primary)
	return b


static func style_button(b: Button, primary := false) -> void:
	b.set_meta("fiche_primary", primary)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(TOUCH, 53 if primary else TOUCH)
	b.add_theme_font_override("font", face("action"))
	b.add_theme_font_size_override("font_size", ROLES.action[0])
	var rest := Ui.box(GREEN if primary else CLEAR, CLEAR, 7, 12, 3)
	var down := Ui.box(Color("#396959") if primary else SOFT, CLEAR, 7, 12, 3)
	Ui.button_surfaces(b, rest, down)
	b.add_theme_stylebox_override("disabled", Ui.box(SOFT if primary else CLEAR, CLEAR, 7, 12, 3))
	b.add_theme_stylebox_override("focus", Ui.box(CLEAR, Color("#836234"), 7, 0, 0, 2))
	for key in Ui.BUTTON_TEXT_STATES:
		b.add_theme_color_override(key, Ui.TEXT if primary else GREEN)
	b.add_theme_color_override("font_disabled_color", SECONDARY)
	var width := face("action").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, ROLES.action[0]).x
	if not primary:
		b.custom_minimum_size.x = clampf(ceilf(width) + 26.0, TOUCH, 112.0)
	else:
		b.custom_minimum_size.x = clampf(width + 62.0, 145.0, 245.0)
		b.icon = Ui.SEALS.action
		b.add_theme_constant_override("icon_max_width", 26)

static func icon_button(symbol: String, accessible: String) -> Button:
	var b := button(symbol)
	b.accessibility_name = accessible
	b.add_theme_font_size_override("font_size", 25)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_stylebox_override("normal", Ui.box(CLEAR, RULE, 8, 2, 0))
	b.add_theme_stylebox_override("hover", b.get_theme_stylebox("normal"))
	b.add_theme_stylebox_override("disabled", Ui.box(SOFT, RULE, 8, 2, 0))
	return b

static func header(title: String, note: String, picture: Texture2D, close: Callable, back := false) -> HBoxContainer:
	var row := Ui.row(10)
	var emblem := Ui.texture_icon(picture, 60)
	emblem.name = "Embleme"
	emblem.visible = picture != null
	row.add_child(emblem)
	var text := Ui.stack(0)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	var heading := words(title, "title")
	heading.name = "Titre"
	text.add_child(heading)
	var subtitle := words(note, "caption", SECONDARY)
	subtitle.name = "Contexte"
	subtitle.visible = not note.is_empty()
	text.add_child(subtitle)
	var x := icon_button("‹", "Retour depuis " + title) if back else icon_button("×", "Fermer la fiche " + title)
	x.name = "Fermer"
	if close.is_valid():
		x.pressed.connect(close)
	row.add_child(x)
	return row

static func tabs(names: PackedStringArray, active: int, select: Callable) -> HBoxContainer:
	var row := Ui.row(3)
	var group := ButtonGroup.new()
	for i in names.size():
		var b := button(names[i])
		b.name = "Onglet_" + str(i)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == active
		var style := Ui.box(CLEAR, CLEAR, 0, 2, 0)
		style.border_color = RULE
		style.border_width_bottom = 1
		var selected := style.duplicate() as StyleBoxFlat
		selected.border_color = GREEN
		selected.border_width_bottom = 3
		Ui.button_surfaces(b, style, selected)
		if select.is_valid():
			b.pressed.connect(select.bind(i))
		row.add_child(b)
	return row

static func availability(primary: Button, reason: String) -> void:
	primary.disabled = not reason.is_empty()
	primary.accessibility_description = reason
	primary.icon = Ui.image("lock") if primary.disabled else Ui.SEALS.action
	primary.add_theme_color_override("icon_disabled_color", SECONDARY)

static func fact(caption: String, value: String, color := INK, art: Texture2D = null) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 0)
	row.last_wrap_alignment = FlowContainer.LAST_WRAP_ALIGNMENT_END
	if art != null:
		row.add_child(Ui.texture_icon(art, 23))
	var key := words(caption)
	key.custom_minimum_size.x = minf(80, face("body").get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x)
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(key)
	var number := words(value, "number", color)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.autowrap_mode = TextServer.AUTOWRAP_OFF
	number.name = "Valeur"
	row.add_child(number)
	return row

static func cost(id: String, name_text: String, stock: float, needed: float) -> VBoxContainer:
	var block := Ui.stack(0)
	block.add_child(fact(name_text, "", INK, Ui.RESOURCE_EMBLEMS.get(id)))
	var reason := words("", "caption", RED)
	reason.name = "Manque"
	reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	block.add_child(reason)
	update_cost(block, id, stock, needed)
	return block


static func update_cost(block: VBoxContainer, id: String, stock: float, needed: float) -> void:
	var missing := Format.missing_cost({id: needed}, {id: stock})
	var total := block.find_child("Valeur", true, false) as Label
	total.text = Format.cost_stock(id, stock, needed).get_slice(" : ", 1)
	total.add_theme_color_override("font_color", RED if missing.has(id) else INK)
	var reason := block.get_node("Manque") as Label
	reason.visible = missing.has(id)
	if reason.visible:
		reason.text = "Manque " + Format.decimal(missing[id])


static func progress(caption: String, elapsed: float, total: float, remaining: String) -> VBoxContainer:
	var block := Ui.stack(5)
	block.add_child(fact(caption, remaining, GREEN))
	var bar := Ui.progress_bar()
	bar.name = "Jauge"
	bar.accessibility_name = caption + " · " + remaining
	style_progress(bar)
	bar.max_value = maxf(total, 1)
	bar.value = clampf(elapsed, 0, bar.max_value)
	block.add_child(bar)
	return block

static func post(id: String, title: String, release: Array, assign: Array, submit: Callable,
		read_state: Callable, updates: Array, art: Texture2D = null) -> VBoxContainer:
	var block := Ui.stack(1)
	block.add_child(rule())
	var row := Ui.row(6)
	block.add_child(row)
	if art != null:
		row.add_child(Ui.texture_icon(art, 23))
	var copy := Ui.stack(0)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(copy)
	copy.add_child(words(title))
	var staffing := words("", "caption", SECONDARY)
	var output := words("", "caption", GREEN)
	var reason := words("", "caption", SECONDARY)
	for label in [staffing, output, reason]:
		copy.add_child(label)
	var minus := icon_button("−", "Retirer de " + title)
	var plus := icon_button("+", "Affecter à " + title)
	minus.name = "Retirer_" + id.replace(":", "_")
	plus.name = "Ajouter_" + id.replace(":", "_")
	minus.set_meta("guide_order", release)
	plus.set_meta("guide_order", assign)
	minus.pressed.connect(submit.bind(release))
	plus.pressed.connect(submit.bind(assign))
	row.add_child(minus)
	row.add_child(plus)
	var update := func() -> void:
		var state: Dictionary = read_state.call()
		staffing.text = "%s / %s postes" % [state.used, state.slots]
		output.text = state.output
		output.visible = not output.text.is_empty()
		reason.text = state.reason
		reason.visible = not reason.text.is_empty()
		minus.disabled = state.used <= 0 or state.pending
		plus.disabled = reason.visible or state.pending
		plus.accessibility_description = reason.text
	update.call()
	updates.append(update)
	return block

static func selection(caption: String, id: String, active: bool, select: Callable) -> Button:
	var choice := button(caption)
	choice.name = id
	choice.alignment = HORIZONTAL_ALIGNMENT_LEFT
	choice.toggle_mode = true
	choice.set_pressed_no_signal(active)
	var highlighted := Ui.box(SOFT, RULE, 7, 12, 3)
	choice.add_theme_stylebox_override("pressed", highlighted)
	choice.add_theme_stylebox_override("hover_pressed", highlighted)
	choice.pressed.connect(select)
	return choice


static func footer_button(foot: VBoxContainer, title: String, action: Callable) -> Button:
	foot.show()
	foot.add_child(rule())
	var command := button(title, true)
	command.size_flags_horizontal = Control.SIZE_SHRINK_END
	command.pressed.connect(action)
	foot.add_child(command)
	return command


static func style_field(field: Control) -> void:
	field.custom_minimum_size.y = maxf(TOUCH, field.custom_minimum_size.y)
	field.add_theme_font_override("font", face("body"))
	field.add_theme_font_size_override("font_size", ROLES.body[0])
	field.add_theme_color_override("font_color", INK)
	field.add_theme_color_override("font_placeholder_color", SECONDARY)
	field.add_theme_color_override("caret_color", GREEN)
	field.add_theme_stylebox_override("normal", Ui.box(Color("#f7eddb"), RULE, 7, 10, 7, 1))
	field.add_theme_stylebox_override("focus", Ui.box(CLEAR, GREEN, 7, 0, 0, 2))
	field.add_theme_stylebox_override("read_only", Ui.box(SOFT, RULE, 7, 10, 7, 1))


static func style_progress(bar: ProgressBar, tint := GREEN) -> void:
	bar.custom_minimum_size.y = 6
	bar.add_theme_stylebox_override("background", Ui.box(SOFT, CLEAR, 3))
	bar.add_theme_stylebox_override("fill", Ui.box(tint, CLEAR, 3))


static func style_picker(picker: OptionButton) -> void:
	style_button(picker)
	var popup := picker.get_popup()
	popup.add_theme_font_override("font", face("action"))
	popup.add_theme_font_size_override("font_size", ROLES.action[0])
	popup.add_theme_constant_override("v_separation", 34)
	popup.add_theme_color_override("font_color", INK)
	popup.add_theme_color_override("font_hover_color", INK)
	popup.add_theme_stylebox_override("hover", Ui.box(SOFT, CLEAR, 4))
	popup.add_theme_stylebox_override("panel", Ui.box(PAPER, RULE, 7, 8, 8))
