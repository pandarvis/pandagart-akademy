extends RefCounted

const Motion = preload("res://scripts/ui_motion.gd")
const BG := Color("#122025")
const SURFACE := Color("#223238")
const PANEL := Color("#30454b")
const LINE := Color("#597273")
const TEXT := Color("#f7eddb")
const MUTED := Color("#c0d6ce")
const SOFT := Color("#a6bdb4")
const GOLD := Color("#efd5a3")
const INK := Color("#263537")
const MOSS := Color("#b3dfcb")
const ALERT := Color("#efb09f")
const HUD := Color("#1a2b32f5")
const EDGE := Color("#91b5ad8c")
const SHEET := Color("#23363cf9")
const DOCK := Color("#192c30")
const DOCK_SELECTED := Color("#36504b")
const SERIF = preload("res://assets/CormorantGaramond.ttf")
const SANS = preload("res://assets/InstrumentSans.ttf")
const BUTTON_TEXT_STATES := ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]
const PARCHMENT = preload("res://assets/interface/cadre-parchemin.svg")
const RIBBON = preload("res://assets/interface/bandeau.svg")
const DIVIDER = preload("res://assets/interface/separateur.svg")
const NOTIFICATION = preload("res://assets/interface/pastille.svg")
const SEALS := {
	"action": preload("res://assets/interface/sceau-action.svg"),
	"danger": preload("res://assets/interface/sceau-danger.svg"),
	"alliee": preload("res://assets/interface/sceau-alliee.svg"),
}
const BOT_FACTIONS := {
	"aube": {"name": "Cercle de l’Aube", "tint": Color("#9fa9d8"),
		"emblem": preload("res://assets/factions/aube.svg"),
		"crest": preload("res://assets/factions/aube-blason.svg"), "motto": "« Gardons la mèche verte. »",
		"lore": "Les mages de l’Aube veillent sur les chemins et partagent leurs récoltes."},
	"cendres": {"name": "Pacte des Cendres", "tint": Color("#bd8998"),
		"emblem": preload("res://assets/factions/cendres.svg"),
		"crest": preload("res://assets/factions/cendres-blason.svg"), "motto": "« Sous la scorie, la veille. »",
		"lore": "Les sorciers des Cendres gardent leurs fourneaux et convoitent les essences du Val."},
	"humains": {"name": "Royaumes humains", "tint": Color("#a79785"),
		"emblem": preload("res://assets/factions/humains.svg"),
		"crest": preload("res://assets/factions/humains-blason.svg"), "motto": "« D’une arche à l’autre. »",
		"lore": "Les Royaumes humains bâtissent leurs halles et leurs forges au rythme de la vapeur."},
}
const NAV_EMBLEMS := {
	"cité": preload("res://assets/navigation/citadelle.svg"),
	"territoires": preload("res://assets/navigation/carte.svg"),
	"diplomatie": preload("res://assets/navigation/diplomatie.svg"),
	"marché": preload("res://assets/navigation/comptoir.svg"),
	"expéditions": preload("res://assets/navigation/boussole.svg"),
	"chronique": preload("res://assets/navigation/grimoire.svg"),
}
const RESOURCE_EMBLEMS := {
	"bois": preload("res://assets/resources/bois.svg"),
	"herbes": preload("res://assets/resources/herbes.svg"),
	"cristaux": preload("res://assets/resources/cristaux.svg"),
	"pierre": preload("res://assets/resources/pierre.svg"),
	"ecus": preload("res://assets/resources/ecus.svg"),
	"vivres": preload("res://assets/resources/vivres.svg"),
	"population": preload("res://assets/resources/population.svg"),
	"fer": preload("res://assets/resources/fer.svg"),
	"ambre_de_lisiere": preload("res://assets/resources/ambre_de_lisiere.svg"),
	"givre_de_scories": preload("res://assets/resources/givre_de_scories.svg"),
	"foudre_de_veine": preload("res://assets/resources/foudre_de_veine.svg"),
}
const ICONS := {
	"brand": '<path d="M3 7c4-1 7 0 9 2 2-2 5-3 9-2v12c-4-1-7 0-9 2-2-2-5-3-9-2zM12 9v12M12 2v4M10 4h4"/>',
	"bois": '<path d="m12 2-6 7h3l-5 6h6v5h4v-5h6l-5-6h3z"/>',
	"herbes": '<path d="M5 20C10 15 13 10 19 5M9 16C3 15 4 10 5 7c6 1 7 4 4 9Zm3-4c0-6 3-9 8-9 1 5-2 9-8 9Z"/>',
	"cristaux": '<path d="m12 2 6 7-2 10-4 3-4-3L6 9zm0 0v20M6 9l6 5 6-5"/>',
	"pierre": '<path d="m3 16 3-8 5-4 6 2 4 10-3 4H6zm3-8 6 5 5-7m-5 7 1 7"/>',
	"ecus": '<circle cx="12" cy="12" r="9"/><path d="m12 6 4 6-4 6-4-6z"/>',
	"cité": '<path d="M3 21h18v-9l-5-4-4 3-4-3-5 4zM12 11V4l5 2-5 2M9 21v-5h6v5M2 21h20"/>',
	"territoires": '<path d="m3 6 6-3 6 3 6-3v15l-6 3-6-3-6 3zM9 3v15M15 6v15"/>',
	"expéditions": '<circle cx="12" cy="12" r="9"/><path d="m16 8-2 6-6 2 2-6zM12 3v2M21 12h-2M12 21v-2M3 12h2"/>',
	"chronique": '<path d="M5 3h12a2 2 0 0 1 2 2v16H7a2 2 0 0 1-2-2zm0 15c0-1 1-2 2-2h12M8 7h8M8 10h6"/>',
	"academie": '<path d="m3 9 9-5 9 5-9 5zm4 2v5c3 3 7 3 10 0v-5M21 9v5"/>',
	"atelier": '<path d="M9 3h6m-5 0v7L5 18a2 2 0 0 0 2 3h10a2 2 0 0 0 2-3l-5-8V3M8 15h8"/>',
	"clock": '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
	"check": '<path d="m5 12 4 4 10-10"/>',
	"production": '<path d="M4 19h16M6 16v-4m6 4V8m6 8V4M4 9l5-4 4 1 5-4"/>',
	"focus": '<path d="M9 4H4v5m11-5h5v5m0 6v5h-5m-6 0H4v-5"/><circle cx="12" cy="12" r="3"/>',
	"hammer": '<path d="m3 19 8-8m1-7 8 8-3 3-8-8zm-8 2c2-2 5-2 7-1m6 10 5 5"/>',
	"arrow": '<path d="m9 6 6 6-6 6"/>',
	"lock": '<rect x="5" y="10" width="14" height="11" rx="2"/><path d="M8 10V6a4 4 0 1 1 8 0v4m-4 4v3"/>',
	"marché": '<path d="M3 9h18l-3-5H6zm2 1v10h14V10M9 20v-6h6v6"/>',
	"réglages": '<path d="M19.39 10.23L22.12 10.72L22.12 13.28L19.39 13.77L18.48 15.97L20.06 18.25L18.25 20.06L15.97 18.48L13.77 19.39L13.28 22.12L10.72 22.12L10.23 19.39L8.03 18.48L5.75 20.06L3.94 18.25L5.52 15.97L4.61 13.77L1.88 13.28L1.88 10.72L4.61 10.23L5.52 8.03L3.94 5.75L5.75 3.94L8.03 5.52L10.23 4.61L10.72 1.88L13.28 1.88L13.77 4.61L15.97 5.52L18.25 3.94L20.06 5.75L18.48 8.03Z"/><circle cx="12" cy="12" r="3.2"/>',
}

static var _icons: Dictionary = {}


static func theme() -> Theme:
	var result := Theme.new()
	result.default_font = SANS
	result.default_font_size = 16
	result.set_color("font_color", "Label", TEXT)
	for state in BUTTON_TEXT_STATES:
		result.set_color(state, "Button", TEXT)
	result.set_color("font_disabled_color", "Button", SOFT)
	var rest := box(PANEL, Color("#77938b83"), 12, 12, 8)
	var pressed := box(Color("#344b50"), Color("#b0d2c9a3"), 12, 12, 8)
	for state in ["normal", "hover"]:
		result.set_stylebox(state, "Button", rest)
	for state in ["pressed", "hover_pressed"]:
		result.set_stylebox(state, "Button", pressed)
	result.set_stylebox("disabled", "Button", box(SURFACE, Color("#526c6b99"), 12, 12, 8))
	result.set_stylebox("focus", "Button", box(Color.TRANSPARENT, MOSS, 12, 12, 8, 2))
	result.set_constant("h_separation", "Button", 8)
	result.set_stylebox("scroll", "VScrollBar", box(Color.TRANSPARENT))
	result.set_stylebox("scroll_focus", "VScrollBar", box(Color.TRANSPARENT))
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		result.set_stylebox(state, "VScrollBar", box(LINE, Color.TRANSPARENT, 3, 3, 0))
	return result


static func box(fill: Color, border := Color.TRANSPARENT, radius := 0, px := 0, py := 0, border_width := 1) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = fill
	result.set_corner_radius_all(radius)
	result.border_color = border
	if border.a > 0.0:
		result.set_border_width_all(border_width)
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		result.set_content_margin(side, px)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		result.set_content_margin(side, py)
	return result


static func dock_surface(radius: int, horizontal_padding: int, vertical_padding: int) -> StyleBoxFlat:
	var style := box(DOCK, Color.TRANSPARENT, radius, horizontal_padding, vertical_padding)
	style.shadow_color = Color("#09161cb3")
	style.shadow_size = 8
	style.shadow_offset = Vector2(0, 4)
	return style


static func label(value: String, font_size := 16, color := TEXT, serif := false, wrap := false) -> Label:
	var result := Label.new()
	result.text = value
	result.add_theme_font_override("font", SERIF if serif else SANS)
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	if wrap:
		result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result


static func icon(id: String, size_px := 22, color := GOLD) -> TextureRect:
	return texture_icon(image(id), size_px, color)


static func texture_icon(texture: Texture2D, size_px: int, color := Color.WHITE) -> TextureRect:
	var result := TextureRect.new()
	result.texture = texture
	result.modulate = color
	result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	result.custom_minimum_size = Vector2(size_px, size_px)
	result.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	result.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result


static func image(id: String) -> Texture2D:
	if BOT_FACTIONS.has(id):
		return BOT_FACTIONS[id]["emblem"]
	if not _icons.has(id):
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 24 24"><g fill="none" stroke="#ffffff" stroke-width="1.45" stroke-linecap="round" stroke-linejoin="round">%s</g></svg>' % ICONS[id]
		var img := Image.new()
		img.load_svg_from_string(svg)
		_icons[id] = ImageTexture.create_from_image(img)
	return _icons[id]


static func button(value: String, hero := false, symbol := "") -> Button:
	var result := Motion.SoftButton.new()
	result.text = value
	result.custom_minimum_size.y = 49
	result.wash_style = box(Color("#ddfff9"), Color("#f0f5df"), 12)
	if not symbol.is_empty():
		result.icon = image(symbol)
		result.add_theme_constant_override("icon_max_width", 20)
	if hero:
		result.wash_style = box(Color("#fff3d7"), Color("#fff3d7"), 12)
		button_surfaces(result, box(GOLD, Color("#f7e6c086"), 12, 12, 8),
			box(Color("#d9bd90"), Color("#f2dbad"), 12, 12, 8))
		result.add_theme_stylebox_override("focus", box(Color.TRANSPARENT, TEXT, 12, 12, 8, 2))
		for state in BUTTON_TEXT_STATES:
			result.add_theme_color_override(state, INK)
	return result


static func worker_button(site: String, site_name: String, count: int) -> Button:
	var adding := count > 0
	var result := button("+" if adding else "−")
	result.name = ("Ajouter_" if adding else "Retirer_") + site.replace(":", "_")
	result.accessibility_name = ("Affecter un habitant · " if adding else "Retirer un habitant · ") + site_name
	result.custom_minimum_size = Vector2(50, 50)
	result.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	result.add_theme_font_size_override("font_size", 22)
	return result


static func name_field() -> LineEdit:
	var input := LineEdit.new()
	input.name = "NomDuBourg"
	input.placeholder_text = "Nom de la ville"
	input.accessibility_name = input.placeholder_text
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.custom_minimum_size.y = 46
	input.virtual_keyboard_enabled = true
	input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
	input.keep_editing_on_text_submit = true
	input.add_theme_stylebox_override("normal", box(HUD, EDGE, 8, 10, 5))
	input.add_theme_stylebox_override("focus", box(Color.TRANSPARENT, MOSS, 8, 10, 5, 2))
	input.add_theme_color_override("font_color", TEXT)
	input.add_theme_color_override("font_placeholder_color", MUTED)
	input.add_theme_color_override("selection_color", DOCK_SELECTED)
	input.add_theme_color_override("caret_color", GOLD)
	return input


static func single_line(control: Label) -> void:
	control.autowrap_mode = TextServer.AUTOWRAP_OFF
	control.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	control.tooltip_text = control.text
	control.mouse_filter = Control.MOUSE_FILTER_PASS


static func button_surfaces(control: Button, rest: StyleBox, pressed: StyleBox) -> void:
	for state in ["normal", "hover"]:
		control.add_theme_stylebox_override(state, rest)
	for state in ["pressed", "hover_pressed"]:
		control.add_theme_stylebox_override(state, pressed)


## Taille d’une unité du contrôle, en points de la fenêtre logique.
static func point_scale(control: Control) -> float:
	var viewport := control.get_viewport()
	if viewport == null or not control.is_inside_tree():
		return 1.0
	var transform := viewport.get_final_transform() * control.get_global_transform_with_canvas()
	var density := DisplayServer.screen_get_scale() if OS.get_name() == "iOS" else 1.0
	return maxf(0.001, transform.get_scale().y / maxf(1.0, density))


## Applique les cotes dès la création, à l’entrée dans le viewport et à son redimensionnement.
static func point_layout(control: Control, apply: Callable) -> void:
	apply.call(1.0)
	var layout := func() -> void:
		if control.is_inside_tree() and control.get_viewport() != null:
			apply.call(point_scale(control))
	var connect_viewport := func() -> void:
		var viewport := control.get_viewport()
		if viewport == null:
			return
		if not viewport.size_changed.is_connected(layout):
			viewport.size_changed.connect(layout)
			control.tree_exiting.connect(func() -> void: viewport.size_changed.disconnect(layout), CONNECT_ONE_SHOT)
		layout.call()
	control.tree_entered.connect(connect_viewport)
	if control.is_inside_tree():
		connect_viewport.call()


static func navigation_button(value: String, symbol: String) -> Motion.NavigationButton:
	var result := Motion.NavigationButton.new()
	result.text = value
	result.custom_minimum_size.y = 68
	result.wash_style = box(Color("#d8eedc"), Color.TRANSPARENT, 15)
	result.add_theme_font_size_override("font_size", 14)
	for state in BUTTON_TEXT_STATES:
		result.add_theme_color_override(state, Color.TRANSPARENT)
	button_surfaces(result, box(Color.TRANSPARENT, Color.TRANSPARENT, 15, 4, 4),
		box(Color("#b3dfcb16"), Color.TRANSPARENT, 15, 4, 4))
	var face := stack(1)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.add_child(face)
	face.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	face.grow_horizontal = Control.GROW_DIRECTION_BOTH
	face.grow_vertical = Control.GROW_DIRECTION_BOTH
	var emblem_slot := Control.new()
	emblem_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	emblem_slot.custom_minimum_size = Vector2(48, 43)
	emblem_slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	face.add_child(emblem_slot)
	result.emblem = TextureRect.new()
	result.emblem.name = "Emblem"
	result.emblem.texture = NAV_EMBLEMS[symbol]
	result.emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	result.emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.emblem.modulate = Color("#bdc9c8")
	result.emblem.pivot_offset = emblem_slot.custom_minimum_size * Vector2(0.5, 0.62)
	emblem_slot.add_child(result.emblem)
	result.emblem.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result.caption = label(value, 14, MUTED)
	result.caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	face.add_child(result.caption)
	return result


static func progress_bar() -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size.y = 4
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", box(Color("#142329"), Color.TRANSPARENT, 4))
	bar.add_theme_stylebox_override("fill", box(GOLD, Color.TRANSPARENT, 4))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return bar


static func battle_gauge(caption: String, tint: Color) -> ProgressBar:
	var bar := progress_bar()
	bar.custom_minimum_size.y = 7
	bar.add_theme_stylebox_override("fill", box(tint, Color.TRANSPARENT, 4))
	bar.accessibility_name = caption
	return bar


static func stack(gap: int) -> VBoxContainer:
	var result := VBoxContainer.new()
	result.add_theme_constant_override("separation", gap)
	return result


static func row(gap: int) -> HBoxContainer:
	var result := HBoxContainer.new()
	result.add_theme_constant_override("separation", gap)
	return result


static func panel(style: StyleBox) -> PanelContainer:
	var result := PanelContainer.new()
	result.add_theme_stylebox_override("panel", style)
	return result


static func parchment(horizontal := 24, vertical := 24, insets := Vector4i.ZERO) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = PARCHMENT
	style.draw_center = true
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_texture_margin(side, 24)
		var padding := horizontal if side in [SIDE_LEFT, SIDE_RIGHT] else vertical
		style.set_content_margin(side, padding + insets[side])
	return style


static func seal(button: Button, kind: String) -> void:
	button.icon = SEALS[kind]
	button.add_theme_constant_override("icon_max_width", 49)
	button.custom_minimum_size.y = maxf(button.custom_minimum_size.y, 49)


static func crest(id: String, diameter: int) -> TextureRect:
	var result := texture_icon(BOT_FACTIONS[id]["crest"], diameter)
	result.name = "Blason_" + id
	return result


static func separator() -> TextureRect:
	var result := texture_icon(DIVIDER, 0)
	result.custom_minimum_size.y = 24
	result.size_flags_horizontal = Control.SIZE_FILL
	return result


static func ribbon_title(font_size: int, fallback := TEXT) -> Label:
	var title := label("", font_size, fallback, true, true)
	title.custom_minimum_size.y = 49
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var ribbon := texture_icon(RIBBON, 0)
	ribbon.name = "Bandeau"
	ribbon.show_behind_parent = true
	title.add_child(ribbon)
	ribbon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var settings := LabelSettings.new()
	settings.font = SERIF
	settings.font_color = fallback
	settings.font_size = font_size
	title.label_settings = settings
	var fit := func() -> void:
		var width := minf(title.size.x, title.size.y * (320.0 / 56.0))
		var text_width := SERIF.get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var fitted := mini(font_size, floori(font_size * width * (220.0 / 320.0) / maxf(1, text_width)))
		var use_ribbon := fitted >= 19
		var target_size := fitted if use_ribbon else font_size
		var target_color := GOLD if use_ribbon else fallback
		ribbon.visible = use_ribbon
		if settings.font_size != target_size:
			settings.font_size = target_size
		if settings.font_color != target_color:
			settings.font_color = target_color
		var vertical_lift := -width * 7.0 / 320.0 if use_ribbon else 0.0
		ribbon.offset_top = -vertical_lift
		ribbon.offset_bottom = -vertical_lift
	title.draw.connect(func() -> void: fit.call_deferred())
	return title


static func rule() -> HSeparator:
	var result := HSeparator.new()
	var rule_style := StyleBoxLine.new()
	rule_style.thickness = 1
	rule_style.color = LINE
	result.add_theme_constant_override("separation", 9)
	result.add_theme_stylebox_override("separator", rule_style)
	return result
