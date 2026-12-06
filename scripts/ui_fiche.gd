extends RefCounted
## Composants de présentation. Les écrans gardent leurs ordres, données et signaux.
## B · Ui.Motion.DetailSheet.mount/present gèrent le dessin du feuillet. Pour les crans,
## appeler begin_drag(), drag_by(delta_y_en_points), should_dismiss(distance, vitesse)
## et settle() après avoir placé le nouveau cran. present(false, appelant) rend le focus.
## B · counter(nom) puis set_total(total, texte_affiché, délai, animer). gain(calque,
## texte, source_locale, cible_locale) renvoie true si un vol a été lancé. Dans ce cas,
## différer le compteur de Ui.Motion.GAIN_COUNTER_DELAY. Dédupliquer à la confirmation.
## D et ateliers · quote(prix, stock[, nom_ressource]) puis update_quote(devis, prix, stock).
## Placer duration_chip(secondes) à gauche via footer_button(pied, texte, action, durée).
## Pour un chantier, update_duration(durée, secondes, true), footer_row(pied, durée)
## si le pied n’a plus d’action, et Ui.Motion.gauge(jauge, valeur_confirmée).
## P · post(...) pour les affectations, selection(...) pour un choix et link(...) pour
## une destination. C · words(..., "caption"/"body") et Ui.Motion.fade(..., opacité, durée)
## et Ui.Motion.arrive(..., position_locale, 6.0, 0.16) pour les consignes.
## Ui.Motion.has_movement() lit la préférence à chaque transition.
## Les signatures existantes (cost, button, header, footer_button, progress) restent valides.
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
## Minimum historique en unités de canvas pour les appelants externes.
const TOUCH := 49
const TARGET := 44.0
const PRIMARY_HEIGHT := 38.0
const SECONDARY_HEIGHT := 36.0
const ROLES := { # taille du corps, hauteur de ligne cible, graisse
	"title": [21, 24, 600], "section": [17, 20, 600], "body": [15, 19, 400],
	"number": [16, 20, 600], "caption": [13, 16, 500], "action": [14, 18, 600],
}
const SHORT_RESOURCES := {"ambre_de_lisiere": "Ambre", "givre_de_scories": "Givre", "foudre_de_veine": "Foudre"}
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
	label.add_theme_color_override("font_color", color)
	if label.has_meta(&"_fiche_type"):
		label.set_meta(&"_fiche_type", role)
		_word_size(Ui.point_scale(label) if label.is_inside_tree() else 1.0, label)
	else:
		label.set_meta(&"_fiche_type", role)
		Ui.point_layout(label, _word_size.bind(label))


static func _word_size(points: float, label: Label) -> void:
	var role: String = label.get_meta(&"_fiche_type")
	var size_px := maxi(1, roundi(ROLES[role][0] / points))
	label.add_theme_font_override("font", face(role))
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_constant_override("line_spacing", roundi(ROLES[role][1] / points) - ceili(face(role).get_height(size_px)))

static func rule() -> ColorRect:
	var line := ColorRect.new()
	line.color = RULE
	Ui.point_layout(line, func(points: float) -> void: line.custom_minimum_size.y = 1.0 / points)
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
	b.add_theme_font_override("font", face("action"))
	var border := CLEAR if primary else RULE
	var rest := Ui.box(GREEN if primary else CLEAR, border, 7, 12, 3)
	var down := Ui.box(Color("#396959") if primary else SOFT, border, 7, 12, 3)
	if primary:
		for style in [rest, down]:
			style.shadow_color = Color(INK, 0.14)
			style.shadow_size = 1
	Ui.button_surfaces(b, rest, down)
	b.add_theme_stylebox_override("disabled", Ui.box(SOFT if primary else CLEAR, border, 7, 12, 3))
	b.add_theme_stylebox_override("focus", Ui.box(CLEAR, Color("#836234"), 7, 0, 0, 2))
	for key in Ui.BUTTON_TEXT_STATES:
		b.add_theme_color_override(key, Ui.TEXT if primary else GREEN)
	b.add_theme_color_override("font_disabled_color", SECONDARY)
	if primary:
		b.icon = Ui.SEALS.action
	b.set_meta(&"_fiche_paint_height", PRIMARY_HEIGHT if primary else SECONDARY_HEIGHT)
	if not b.has_meta(&"_fiche_button_layout"):
		b.set_meta(&"_fiche_button_layout", true)
		Ui.point_layout(b, _button_size.bind(b))
	else:
		_button_size(Ui.point_scale(b) if b.is_inside_tree() else 1.0, b)


static func _button_size(points: float, b: Button) -> void:
	var target := ceili(TARGET / points)
	var font_points := 18 if b.get_meta(&"_fiche_icon", false) else 14
	var font_units := maxi(1, roundi(font_points / points))
	b.add_theme_font_size_override("font_size", font_units)
	var width := face("action").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_units).x
	var role: String = b.get_meta(&"_fiche_role", "")
	var icon_width := 12.0 if role == "link" else 16.0
	var max_width := 210.0 if b.get_meta("fiche_primary") else 220.0
	var padding := 0.0 if role == "link" else 24.0
	if b.icon != null:
		padding += icon_width + 6.0
	b.custom_minimum_size = Vector2(maxf(target, minf(ceilf(width + padding / points), max_width / points)), target)
	if b.get_meta(&"_fiche_icon", false):
		b.custom_minimum_size.x = target
	b.add_theme_constant_override("icon_max_width", roundi(icon_width / points))
	b.add_theme_constant_override("h_separation", roundi(6.0 / points))
	if b is Ui.Motion.SoftButton:
		b.set_paint(b.get_meta(&"_fiche_paint_height"), SECONDARY_HEIGHT if b.get_meta(&"_fiche_icon", false) else 0.0, points)


static func icon_button(symbol: String, accessible: String) -> Button:
	var b := button(symbol)
	b.accessibility_name = accessible
	b.set_meta(&"_fiche_icon", true)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_stylebox_override("normal", Ui.box(CLEAR, RULE, 8, 2, 0))
	b.add_theme_stylebox_override("hover", b.get_theme_stylebox("normal"))
	b.add_theme_stylebox_override("disabled", Ui.box(SOFT, RULE, 8, 2, 0))
	_button_size(1.0, b)
	return b

static func link(caption: String, action := Callable(), full_row := false) -> Button:
	var b := button(caption)
	b.set_meta(&"_fiche_role", "link")
	b.icon = Ui.image("arrow")
	b.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_FILL if full_row else Control.SIZE_SHRINK_BEGIN
	var rest := Ui.box(CLEAR, CLEAR, 7, 0, 3)
	Ui.button_surfaces(b, rest, Ui.box(SOFT, CLEAR, 7, 0, 3))
	b.add_theme_stylebox_override("disabled", rest)
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		b.add_theme_color_override(state, GREEN)
	_button_size(1.0, b)
	if action.is_valid():
		b.pressed.connect(action)
	return b


static func header(title: String, note: String, picture: Texture2D, close: Callable,
		back := false, handle := false) -> HBoxContainer:
	var row := Ui.row(8)
	var emblem := Ui.texture_icon(picture, 28)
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
	Ui.point_layout(row, func(points: float) -> void:
		row.custom_minimum_size.y = 56.0 / points
		row.add_theme_constant_override("separation", roundi(8.0 / points))
		emblem.custom_minimum_size = Vector2.ONE * (28.0 / points)
		heading.custom_minimum_size.y = 32.0 / points)
	bind_header(row, Color("#304e4c"))
	if handle:
		var handle_style := Ui.box(SECONDARY, CLEAR, 2)
		row.draw.connect(func() -> void:
			var points := Ui.point_scale(row)
			var width := 32.0 / points
			row.draw_style_box(handle_style, Rect2((row.size.x - width) * 0.5, 0.0, width, 3.0 / points)))
		row.resized.connect(row.queue_redraw)
	return row

static func chapter(title: String, color := GREEN) -> HBoxContainer:
	var row := Ui.row(8)
	var nameplate := words(title, "section", color)
	nameplate.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(nameplate)
	var end := Control.new()
	end.mouse_filter = Control.MOUSE_FILTER_IGNORE
	end.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(end)
	end.draw.connect(func() -> void:
		var y := floorf(end.size.y * 0.57)
		var gold := Color("#af9468")
		end.draw_line(Vector2(0, y), Vector2(end.size.x, y), gold)
		end.draw_colored_polygon(PackedVector2Array([Vector2(0, y), Vector2(4, y - 2),
			Vector2(8, y), Vector2(4, y + 2)]), gold))
	return row


static func grain_paper(panel: PanelContainer) -> void:
	panel.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	panel.draw.connect(_draw_paper.bind(panel))
	panel.resized.connect(panel.queue_redraw)


static func _draw_paper(panel: PanelContainer) -> void:
	var area := Rect2(Vector2(12, 12), panel.size - Vector2(24, 24))
	if area.has_area():
		panel.draw_texture_rect(preload("res://assets/interface/gestion/fibres.svg"), area, true)


## Reliure teinte, filet en laiton et couture. Le dessin ne reçoit ni focus ni geste.
static func bind_header(row: HBoxContainer, color: Color) -> void:
	row.set_meta(&"cuir", color)
	if not row.has_meta(&"reliure"):
		row.set_meta(&"reliure", true)
		row.draw.connect(_draw_binding.bind(row))
		row.resized.connect(row.queue_redraw)
		var heading := row.find_child("Titre", true, false) as Label
		var note := row.find_child("Contexte", true, false) as Label
		heading.add_theme_color_override("font_color", Color("#fff1cc"))
		note.add_theme_color_override("font_color", Color("#e0cba6"))
		var close := row.get_node("Fermer") as Button
		for state in Ui.BUTTON_TEXT_STATES:
			close.add_theme_color_override(state, Color("#fff1cc"))
	row.queue_redraw()


static func _draw_binding(row: HBoxContainer) -> void:
	var w := row.size.x
	var h := row.size.y
	var dye: Color = row.get_meta(&"cuir")
	row.draw_rect(Rect2(-4, 1, w + 8, h - 2), dye)
	row.draw_rect(Rect2(-4, h - 5, w + 8, 4), dye.darkened(0.23))
	var brass := Color("#bfa674")
	row.draw_line(Vector2(-4, 3), Vector2(w + 4, 3), Color(brass, 0.66))
	row.draw_line(Vector2(-4, h - 3), Vector2(w + 4, h - 3), brass)
	for x in range(0, ceili(w), 9):
		row.draw_line(Vector2(x, 6), Vector2(x + 4, 6), Color(brass, 0.36))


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
	Ui.point_layout(row, func(points: float) -> void: row.custom_minimum_size.y = 36.0 / points)
	if art != null:
		row.add_child(Ui.texture_icon(art, 23))
	var key := words(caption)
	key.custom_minimum_size.x = minf(80, face("body").get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, ROLES.body[0]).x)
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(key)
	var number := words(value, "number", color)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.autowrap_mode = TextServer.AUTOWRAP_OFF
	number.name = "Valeur"
	row.add_child(number)
	return row

static func cost(id: String, name_text: String, stock: float, needed: float, tile := false) -> VBoxContainer:
	var block := Ui.stack(0)
	block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	block.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	block.set_meta(&"_fiche_cost_tile", tile)
	var style := Ui.box(SOFT, CLEAR, 6, 8, 4)
	var chip := Ui.panel(style)
	chip.name = "Pastille"
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.add_child(chip)
	var lines := Ui.stack(0)
	chip.add_child(lines)
	var head := Ui.row(4)
	lines.add_child(head)
	var icon := Ui.texture_icon(Ui.RESOURCE_EMBLEMS.get(id), 16)
	icon.name = "Ressource"
	head.add_child(icon)
	var resource := words(SHORT_RESOURCES.get(id, name_text), "caption")
	resource.autowrap_mode = TextServer.AUTOWRAP_OFF
	resource.accessibility_name = name_text
	head.add_child(resource)
	if not tile:
		resource.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var total := words("", "number")
	total.name = "Valeur"
	total.autowrap_mode = TextServer.AUTOWRAP_OFF
	if tile:
		lines.add_child(total)
	else:
		head.add_child(total)
	var reason := words("", "caption", RED)
	reason.name = "Manque"
	reason.autowrap_mode = TextServer.AUTOWRAP_OFF
	lines.add_child(reason)
	Ui.point_layout(block, func(points: float) -> void:
		block.custom_minimum_size.x = 100.0 / points
		head.add_theme_constant_override("separation", roundi(4.0 / points))
		icon.custom_minimum_size = Vector2.ONE * (16.0 / points)
		for side in [SIDE_LEFT, SIDE_RIGHT]:
			style.set_content_margin(side, 8.0 / points)
		for side in [SIDE_TOP, SIDE_BOTTOM]:
			style.set_content_margin(side, 4.0 / points)
		_size_cost(block, reason.visible, points))
	update_cost(block, id, stock, needed)
	return block


static func update_cost(block: VBoxContainer, id: String, stock: float, needed: float) -> void:
	var missing := Format.missing_cost({id: needed}, {id: stock})
	var total := block.find_child("Valeur", true, false) as Label
	total.text = "%s / %s" % [_quote_amount(stock), _quote_amount(needed)]
	total.add_theme_color_override("font_color", RED if missing.has(id) else GREEN)
	var reason := block.find_child("Manque", true, false) as Label
	reason.visible = missing.has(id)
	reason.text = "Manque " + _quote_amount(missing[id]) if reason.visible else ""
	_size_cost(block, reason.visible, Ui.point_scale(block) if block.is_inside_tree() else 1.0)


static func _size_cost(block: VBoxContainer, missing: bool, points: float) -> void:
	var chip := block.get_node("Pastille") as PanelContainer
	var base := 46.0 if block.get_meta(&"_fiche_cost_tile") else 28.0
	chip.custom_minimum_size.y = (base + (16.0 if missing else 0.0)) / points


static func _quote_amount(value: float) -> String:
	if value > 0.0 and value < 0.001:
		return "< 0,001"
	return ("%.3f" % value).rstrip("0").trim_suffix(".").replace(".", ",")


static func quote(price: Dictionary, stock: Dictionary, resource_name := Callable()) -> VBoxContainer:
	var block := Ui.stack(4)
	block.name = "Devis"
	block.set_meta(&"_fiche_resource_name", resource_name)
	var legend := Ui.row(8)
	block.add_child(legend)
	var title := words("Coût", "section")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legend.add_child(title)
	var stock_label := words("Stock / requis", "caption", SECONDARY)
	stock_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	legend.add_child(stock_label)
	var chips := HFlowContainer.new()
	chips.name = "Couts"
	block.add_child(chips)
	Ui.point_layout(block, func(points: float) -> void:
		chips.add_theme_constant_override("h_separation", roundi(6.0 / points))
		chips.add_theme_constant_override("v_separation", roundi(6.0 / points)))
	update_quote(block, price, stock)
	return block


static func update_quote(block: VBoxContainer, price: Dictionary, stock: Dictionary) -> void:
	var flow := block.get_node("Couts") as HFlowContainer
	var names: Callable = block.get_meta(&"_fiche_resource_name")
	var existing := {}
	for item in flow.get_children():
		existing[String(item.name)] = item
	var index := 0
	for id: String in price:
		var needed: float = price[id]
		if needed <= 0.0:
			continue
		var held: float = stock.get(id, 0.0)
		var chip: VBoxContainer = existing.get(id)
		if chip == null:
			chip = cost(id, names.call(id) if names.is_valid() else Format._resource_name(id), held, needed, true)
			chip.name = id
			flow.add_child(chip)
		else:
			existing.erase(id)
			update_cost(chip, id, held, needed)
		if chip.get_index() != index:
			flow.move_child(chip, index)
		index += 1
	for stale: Node in existing.values():
		flow.remove_child(stale)
		stale.queue_free()
	block.visible = index > 0


static func duration_chip(seconds: int, remaining := false) -> PanelContainer:
	var style := Ui.box(Color("#ebd1a2"), Color("#b99861"), 6, 6)
	var chip := Ui.panel(style)
	chip.name = "Duree"
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := Ui.row(5)
	chip.add_child(row)
	var clock := Ui.icon("clock", 17, INK)
	clock.name = "Horloge"
	row.add_child(clock)
	var copy := Ui.stack(0)
	copy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(copy)
	var caption := words("", "caption")
	caption.name = "Libelle"
	caption.autowrap_mode = TextServer.AUTOWRAP_OFF
	copy.add_child(caption)
	var value := words("", "number")
	value.name = "Valeur"
	value.autowrap_mode = TextServer.AUTOWRAP_OFF
	copy.add_child(value)
	Ui.point_layout(chip, func(points: float) -> void:
		chip.custom_minimum_size = Vector2(112, 38) / points
		clock.custom_minimum_size = Vector2.ONE * (17.0 / points)
		row.add_theme_constant_override("separation", roundi(5 / points))
		for side in [SIDE_LEFT, SIDE_RIGHT]:
			style.set_content_margin(side, 6.0 / points))
	update_duration(chip, seconds, remaining)
	return chip


static func update_duration(chip: PanelContainer, seconds: int, remaining := false) -> void:
	var caption := chip.find_child("Libelle", true, false) as Label
	var value := chip.find_child("Valeur", true, false) as Label
	caption.text = "Restant" if remaining else "Durée"
	value.text = "Immédiat" if not remaining and seconds <= 0 else Format.duration(seconds)


static func progress(caption: String, elapsed: float, total: float, remaining: String) -> VBoxContainer:
	var block := Ui.stack(5)
	var status := Ui.row(6)
	block.add_child(status)
	var timing := duration_chip(0, true)
	status.add_child(timing)
	var value := timing.find_child("Valeur", true, false) as Label
	value.text = remaining
	var description := words(caption, "action")
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	description.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status.add_child(description)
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
	Ui.point_layout(row, func(points: float) -> void:
		row.custom_minimum_size.y = ceili(TARGET / points)
		row.add_theme_constant_override("separation", roundi(4.0 / points)))
	if art != null:
		row.add_child(Ui.texture_icon(art, 23))
	var copy := Ui.stack(0)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(copy)
	copy.add_child(words(title, "action"))
	var staffing := words("", "caption", SECONDARY)
	var output := words("", "caption", GREEN)
	var reason := words("", "caption", SECONDARY)
	var stats := HFlowContainer.new()
	stats.add_theme_constant_override("h_separation", 6)
	stats.add_theme_constant_override("v_separation", 0)
	copy.add_child(stats)
	for label: Label in [staffing, output]:
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		stats.add_child(label)
	copy.add_child(reason)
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
		staffing.text = Format.people_pair(state.used, state.slots) + " postes"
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


static func footer_button(foot: VBoxContainer, title: String, action: Callable, timing: Control = null) -> Button:
	var command := button(title, true)
	if action.is_valid():
		command.pressed.connect(action)
	footer_row(foot, timing, command)
	return command


static func footer_row(foot: VBoxContainer, timing: Control, command: Button = null) -> void:
	foot.show()
	foot.add_child(rule())
	if timing == null:
		command.size_flags_horizontal = Control.SIZE_SHRINK_END
		foot.add_child(command)
		return
	var row := HFlowContainer.new()
	row.last_wrap_alignment = FlowContainer.LAST_WRAP_ALIGNMENT_END
	row.add_child(timing)
	if command != null:
		command.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(command)
	Ui.point_layout(row, func(points: float) -> void:
		row.add_theme_constant_override("h_separation", roundi(6.0 / points))
		row.add_theme_constant_override("v_separation", 0))
	foot.add_child(row)


static func counter(accessible: String, color := Ui.TEXT) -> Ui.Motion.RollingCounter:
	var roll := Ui.Motion.RollingCounter.new()
	roll.accessible_caption = accessible
	roll.face = face("number")
	roll.tint = color
	Ui.point_layout(roll, func(points: float) -> void:
		roll.font_size = roundi(15.0 / points)
		roll.update_minimum_size()
		roll.queue_redraw())
	return roll


## Interrupteur sur parchemin : libellé à gauche, bascule verte à droite, cible de TOUCH points de haut.
static func switch(caption: String, on: bool) -> CheckButton:
	var toggle := CheckButton.new()
	toggle.text = caption
	toggle.accessibility_name = caption
	toggle.button_pressed = on
	toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toggle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toggle.add_theme_font_override("font", face("action"))
	for state in Ui.BUTTON_TEXT_STATES:
		toggle.add_theme_color_override(state, INK)
	var flat := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		toggle.add_theme_stylebox_override(state, flat)
	toggle.add_theme_stylebox_override("focus", Ui.box(CLEAR, Color("#836234"), 7, 0, 0, 2))
	Ui.point_layout(toggle, func(points: float) -> void:
		toggle.custom_minimum_size.y = ceilf(TOUCH / points)
		toggle.add_theme_font_size_override("font_size", maxi(1, roundi(ROLES.body[0] / points)))
		var on_icon := _switch_icon(true, points)
		var off_icon := _switch_icon(false, points)
		for state in ["checked", "checked_disabled"]:
			toggle.add_theme_icon_override(state, on_icon)
		for state in ["unchecked", "unchecked_disabled"]:
			toggle.add_theme_icon_override(state, off_icon))
	return toggle


static var _switch_icons := {}


static func _switch_icon(on: bool, points: float) -> Texture2D:
	var scale := clampf(1.0 / points, 0.25, 4.0)
	var key := "%s/%.2f" % [on, scale]
	if not _switch_icons.has(key):
		var svg := ('<svg xmlns="http://www.w3.org/2000/svg" width="48" height="28"><rect x="1" y="1" width="46" height="26" rx="13" fill="#%s"/><circle cx="34" cy="14" r="10" fill="#%s"/></svg>' % [GREEN.to_html(false), PAPER.to_html(false)]) if on \
			else ('<svg xmlns="http://www.w3.org/2000/svg" width="48" height="28"><rect x="1" y="1" width="46" height="26" rx="13" fill="#%s" stroke="#%s" stroke-width="2"/><circle cx="14" cy="14" r="9" fill="#%s" stroke="#%s" stroke-width="2"/></svg>' % [SOFT.to_html(false), RULE.to_html(false), PAPER.to_html(false), RULE.to_html(false)])
		var image := Image.new()
		image.load_svg_from_string(svg, scale)
		_switch_icons[key] = ImageTexture.create_from_image(image)
	return _switch_icons[key]


static func gain(layer: Control, caption: String, from: Vector2, to: Vector2) -> bool:
	var chip := Ui.panel(Ui.box(Ui.DOCK, Ui.EDGE, 6, 8, 3))
	chip.add_child(words(caption, "action", Ui.GOLD))
	return Ui.Motion.fly_gain(layer, chip, from, to)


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
