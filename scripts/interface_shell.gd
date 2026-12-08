extends "res://scripts/screens/screen.gd"

const StrategyBackdrop = preload("res://scripts/strategy_backdrop.gd")
const Strategy = preload("res://scripts/strategy.gd")
const TechCatalog = preload("res://scripts/tech_catalog.gd")
const TABS := {
	"cité": "Cité",
	"territoires": "Territoires",
	"diplomatie": "Diplomatie",
	"expéditions": "Expéditions",
	"chronique": "Chronique",
}
const Format = preload("res://scripts/ui_format.gd")
const SafeArea = preload("res://scripts/safe_area.gd")
const UNIT_COUNTERS := {"population": "Habitants", "troupes": "Troupes", "héros": "Héros", "ecus": "Écus"}
const PRODUCTION_COUNTERS := ["vivres", "bois", "herbes", "cristaux", "pierre", "fer"]


# La coque choisit les crans. Le composant commun dessine l'ouverture et la sortie.
class Drawer extends Ui.Motion.DetailSheet:
	var expanded := false
	var compact_height := 0.0
	var expanded_height := 0.0
	var _shown_height := 0.0
	var _awaiting_fit := false
	var _opening_from_closed := false
	var _dragging := false

	func _get_minimum_size() -> Vector2:
		return Vector2.ZERO

	func _show_sheet(opening_from_closed: bool) -> void:
		_dragging = false
		_awaiting_fit = true
		_opening_from_closed = opening_from_closed
		if opening_from_closed:
			progress = 0.0
			surface.modulate.a = 0.0
		surface.show()

	func fit(compact: float, full: float) -> void:
		compact_height = compact
		expanded_height = full
		var target := full if expanded else compact
		var changed := not is_equal_approx(custom_minimum_size.y, target)
		custom_minimum_size.y = target
		if _awaiting_fit:
			_awaiting_fit = false
			var visible_height := height_under_finger()
			_shown_height = target
			_offset = 1.0 if _opening_from_closed else 1.0 - visible_height / maxf(1.0, target)
			_track_slot()
			_animate_presentation(true, _opening_from_closed)
		elif changed and not _dragging:
			snap()
		else:
			_track_slot()

	func begin_drag() -> void:
		super.begin_drag()
		_dragging = true
		surface.modulate.a = 1.0

	func drag(top_height: float) -> void:
		if Ui.Motion.has_movement() or DisplayServer.get_name() == "headless":
			_shown_height = clampf(top_height, compact_height, expanded_height)
			var travel := clampf(compact_height - top_height, 0.0, compact_height)
			_draw_at(travel / maxf(1.0, _shown_height), 1.0)

	func snap() -> void:
		_dragging = false
		var target := expanded_height if expanded else compact_height
		custom_minimum_size.y = target
		var from_height := _shown_height
		var from_offset := _offset
		if not Ui.Motion.has_movement():
			_shown_height = target
			_draw_at(0.0, minf(surface.modulate.a, 0.72))
			settle()
			return
		Ui.Motion.Transition.run(self, &"_ui_sheet", Ui.Motion.GAUGE, func(t: float) -> void:
			_shown_height = lerpf(from_height, target, t)
			_draw_at(lerpf(from_offset, 0.0, t), 1.0))

	func height_under_finger() -> float:
		return _shown_height * (1.0 - _offset)

	func _sheet_rect() -> Rect2:
		return Rect2(Vector2(_frame.position.x, _frame.end.y - _shown_height),
			Vector2(_frame.size.x, _shown_height))



var frame: MarginContainer
var _stage: Control
var _stage_view := ""
var sheet: Drawer
var sheet_title: Label
var sheet_close: Button
var _sheet_feedback: Label
var sheet_context := ""
var on_paper := false
var footer: VBoxContainer
var _legacy_title: Label
var _legacy_close: Button
var _legacy_header: HBoxContainer
var _paper_header: HBoxContainer
var _paper_title: Label
var _paper_close: Button
var _paper_note: Label
var _paper_emblem: TextureRect
var _paper_rule: ColorRect
var _legacy_frame: StyleBoxTexture
var _paper_frame: StyleBoxTexture
var _register: PanelContainer
var _register_style: StyleBoxFlat
var _paper_register: StyleBoxEmpty
var _help_row: HBoxContainer
var sheet_ceiling := 0.0
var _sheet_caller: WeakRef
var _grip: Button
var _grip_mark: Panel
var _drag_finger := -2
var _drag_start := 0.0
var _drag_height := 0.0
var _drag_time := 0
var _drag_sample_time := 0
var _drag_velocity := 0.0
var _point_scale := 1.0
var _movement_enabled := false
var _sheet_scroll_restore := -1
var _nav_cursor: Panel
var _nav_rail: PanelContainer
var _nav_background: Panel
var _nav_style: StyleBoxFlat
var _keyboard_inset := 0
var _nav_cursor_target := Rect2()
var _nav_marker: ColorRect
var _outgoing_stage: Control
var _parking: Control
var _activity: PanelContainer
var _activity_icon: TextureRect
var _activity_title: Label
var _activity_time: Label
var _activity_progress: ProgressBar
var _activity_open: Button
var _status: Label
var _order_status: Label
var scroll: ScrollContainer
var options: VBoxContainer
var _tab_buttons: Dictionary = {}
var _stock_buttons: Dictionary = {}
var _stock_alerts: Dictionary = {}
var _counter_buttons: Dictionary = {}
var _counter_values: Dictionary = {}
var _counter_rows: Array[HBoxContainer] = []
var _counter_icons: Array[TextureRect] = []
var _counter_captions: Array[Label] = []
var _gain_layer: Control
var _confirmed_gains: Dictionary = {}
var _gain_origin := Vector2.ZERO
var _stock_world := 0
var _next_passive_refresh := 0
var _resource_bar: PanelContainer
var _reserve_layer: Control
var _reserve_panel: PanelContainer
var _reserve_id := ""
var _reserve_caller: Button
var _update_reserve: Callable
## Bouton ⚙ du bandeau : ouvre l’écran Réglages (settings_screen.gd).
var settings_button: Button
## Rangée des unités qui accueille ⚙ hors de la carte (l’écran Territoires l’installe dans son bandeau).
var _settings_home: Control
## Espace libre entre le bandeau et le bas de la coque (cartes d’activité, feuillet à son cran, onglets) :
## la cité y centre son cadrage (lot 4).
var stage_space: Control


func mount() -> void:
	_movement_enabled = Ui.Motion.has_movement()
	var background := ColorRect.new()
	background.color = Ui.BG
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	context.add_child(background)

	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	context.add_child(_stage)
	_add_scrim()
	_nav_background = Panel.new()
	_nav_background.name = "NavigationBackground"
	_nav_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bleed_style := Ui.dock_surface(16, 0, 0)
	bleed_style.corner_radius_bottom_left = 0
	bleed_style.corner_radius_bottom_right = 0
	_nav_background.add_theme_stylebox_override("panel", bleed_style)
	context.add_child(_nav_background)
	_nav_background.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_nav_background.hide()

	frame = MarginContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	context.add_child(frame)
	var shell := Ui.stack(4)
	shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(shell)

	_build_resource_bar(shell)
	context.map.mount_header(shell)

	_status = Ui.label("Ville de démonstration" if context.demo_city else "", 12, Ui.MUTED if context.demo_city else Ui.ALERT, false, true)
	_status.name = "EtatVallee"
	shell.add_child(_status)
	_order_status = Ui.label("", 12, Ui.ALERT, false, true)
	_order_status.hide()
	shell.add_child(_order_status)

	context.caravan.mount_notice(shell)
	context.campaigns.mount_notices(shell)

	var clear_space := Control.new()
	clear_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clear_space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(clear_space)
	stage_space = clear_space
	context.map.mount_legend(shell)

	_build_activity(shell)

	sheet = Drawer.new()
	_legacy_frame = Ui.parchment(14, 12)
	_paper_frame = Ui.parchment(16, 8)
	sheet.mount(context, _legacy_frame)
	Fiche.grain_paper(sheet.surface)
	sheet.closed.connect(_release_closed_contents)
	shell.add_child(sheet)
	var sheet_content := Ui.stack(2)
	sheet.surface.add_child(sheet_content)
	_legacy_header = Ui.row(8)
	sheet_content.add_child(_legacy_header)
	sheet_title = Ui.ribbon_title(27, Ui.INK)
	sheet_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_legacy_header.add_child(sheet_title)
	_legacy_title = sheet_title
	sheet_close = Ui.button("Fermer")
	sheet_close.custom_minimum_size.y = 49
	sheet_close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sheet_close.add_theme_font_size_override("font_size", 13)
	_legacy_header.add_child(sheet_close)
	_legacy_close = sheet_close
	sheet_close.pressed.connect(_dismiss_sheet)
	_paper_header = Fiche.header("", "", null, _dismiss_sheet)
	_paper_title = _paper_header.find_child("Titre", true, false)
	_paper_close = _paper_header.get_node("Fermer")
	_paper_note = _paper_header.find_child("Contexte", true, false)
	_paper_emblem = _paper_header.get_node("Embleme")
	_paper_header.hide()
	sheet_content.add_child(_paper_header)
	_grip = Button.new()
	_grip.name = "PoigneeFeuillet"
	_grip.flat = true
	_grip.mouse_filter = Control.MOUSE_FILTER_STOP
	_grip.accessibility_name = "Déployer le feuillet"
	_grip.add_theme_stylebox_override("focus", Ui.box(Color.TRANSPARENT, Fiche.GREEN, 4, 0, 0, 2))
	_grip.pressed.connect(toggle_drawer)
	_grip.gui_input.connect(_start_drawer_gesture)
	_paper_title.add_child(_grip)
	_grip_mark = Panel.new()
	_grip_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grip_mark.add_theme_stylebox_override("panel", Ui.box(Fiche.SECONDARY, Color.TRANSPARENT, 2))
	_grip.add_child(_grip_mark)
	_paper_header.item_rect_changed.connect(_place_grip)
	_legacy_header.item_rect_changed.connect(_place_grip)
	sheet.surface.item_rect_changed.connect(_place_grip)
	_paper_rule = Fiche.rule()
	_paper_rule.hide()
	sheet_content.add_child(_paper_rule)
	_register_style = Ui.box(Ui.SHEET, Color.TRANSPARENT, 8, 10, 6)
	_paper_register = StyleBoxEmpty.new()
	_register = Ui.panel(_register_style)
	_register.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sheet_content.add_child(_register)
	var register_content := Ui.stack(4)
	_register.add_child(register_content)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	register_content.add_child(scroll)
	footer = Ui.stack(4)
	footer.name = "PiedFiche"
	footer.hide()
	register_content.add_child(footer)
	context.caravan.mount_footer(register_content)
	_sheet_feedback = Ui.label("", 14, Ui.ALERT)
	_sheet_feedback.hide()
	register_content.add_child(_sheet_feedback)
	frame.minimum_size_changed.connect(queue_sheet_fit)
	sheet.surface.minimum_size_changed.connect(queue_sheet_fit)

	_nav_style = Ui.dock_surface(8, 0, 0)
	_nav_rail = Ui.panel(_nav_style)
	_nav_rail.name = "NavigationRail"
	shell.add_child(_nav_rail)
	_nav_rail.item_rect_changed.connect(_place_nav_background)
	frame.item_rect_changed.connect(_place_nav_background)
	frame.visibility_changed.connect(_place_nav_background)
	var nav_layers := Control.new()
	nav_layers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav_layers.name = "NavigationTabs"
	_nav_rail.add_child(nav_layers)

	_nav_cursor = Panel.new()
	_nav_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nav_cursor.add_theme_stylebox_override("panel", Ui.box(Ui.DOCK_SELECTED, Color.TRANSPARENT, 6))
	_nav_cursor.hide()
	nav_layers.add_child(_nav_cursor)
	_nav_marker = ColorRect.new()
	_nav_marker.color = Ui.GOLD
	_nav_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nav_cursor.add_child(_nav_marker)
	_nav_marker.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)

	var nav := Ui.row(0)
	nav.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dock_group := ButtonGroup.new()
	nav_layers.add_child(nav)
	nav.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	nav.resized.connect(func() -> void: _sync_nav_cursor.call_deferred())
	for id in TABS:
		var button := Ui.navigation_button(TABS[id], id)
		button.name = id
		button.toggle_mode = true
		button.button_group = dock_group
		button.clip_text = true
		Ui.button_surfaces(button, Ui.box(Color.TRANSPARENT, Color.TRANSPARENT, 6),
			Ui.box(Color("#b3dfcb16"), Color.TRANSPARENT, 6))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nav.add_child(button)
		button.pressed.connect(context.navigate.bind(id))
		_tab_buttons[id] = button
	context.move_child(_reserve_layer, -1)
	context.settlement.mount()
	_gain_layer = Control.new()
	_gain_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	context.add_child(_gain_layer)
	_gain_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fit_safe_area()


func _build_resource_bar(parent: Container) -> void:
	var transparent := Ui.dock_surface(8, 0, 0)
	transparent.draw_center = false
	transparent.shadow_size = 0
	_resource_bar = Ui.panel(transparent)
	_resource_bar.name = "ResourceBar"
	parent.add_child(_resource_bar)
	var rows := Ui.stack(0)
	_resource_bar.add_child(rows)
	var units := _counter_row(rows, "BarreUnites")
	for id in UNIT_COUNTERS:
		_add_resource_counter(units, id, UNIT_COUNTERS[id], true)
	_build_settings_button(units.get_parent())
	var reserves := _counter_row(rows, "BarreProduction")
	for id in PRODUCTION_COUNTERS:
		_add_resource_counter(reserves, id, game_world.resource_name(id), false)
	_add_resource_counter(reserves, "essences", "Essences", false)

	_reserve_layer = Control.new()
	_reserve_layer.clip_contents = true
	_reserve_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reserve_layer.hide()
	context.add_child(_reserve_layer)
	_reserve_panel = Ui.panel(Ui.box(Ui.DOCK, Ui.EDGE, 12, 12, 9))
	_reserve_panel.name = "DetailRessource"
	_reserve_layer.add_child(_reserve_panel)
	_reserve_panel.minimum_size_changed.connect(_fit_reserve_panel)
	_resource_bar.item_rect_changed.connect(_place_reserve_panel)
	frame.visibility_changed.connect(func() -> void:
		if not frame.visible:
			close_reserve())


func _counter_row(parent: VBoxContainer, title: String) -> HBoxContainer:
	var slot := Control.new()
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(slot)
	var slate := Panel.new()
	slate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slate.add_theme_stylebox_override("panel", Ui.box(Ui.DOCK, Color.TRANSPARENT, 8))
	slot.add_child(slate)
	slate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var row := Ui.row(0)
	row.name = title
	slot.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_counter_rows.append(row)
	return row


## Bouton ⚙ des Réglages, au bout de la rangée des unités : en haut à droite du bandeau sur tous les
## écrans principaux, dans les marges sûres de la coque (seule commande au-dessus de la cité épurée).
## La rangée des unités lui laisse sa place (voir fit_safe_area).
func _build_settings_button(slot: Control) -> void:
	settings_button = Ui.button("", false, "réglages")
	settings_button.name = "BoutonReglages"
	settings_button.accessibility_name = "Réglages"
	settings_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	settings_button.expand_icon = false
	Ui.button_surfaces(settings_button, Ui.box(Color.TRANSPARENT), Ui.box(Color.TRANSPARENT))
	settings_button.add_theme_stylebox_override("focus", Ui.box(Color.TRANSPARENT, Ui.TEXT, 8, 0, 0, 2))
	slot.add_child(settings_button)
	_settings_home = slot
	settings_button.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	var slate := Panel.new()
	slate.name = "FondReglages"
	slate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slate.show_behind_parent = true
	slate.add_theme_stylebox_override("panel", Ui.box(Ui.DOCK, Color.TRANSPARENT, 8))
	settings_button.add_child(slate)
	slate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settings_button.pressed.connect(func() -> void: context.settings.open(settings_button))


## Écran Territoires épuré : la carte occupe l’écran entre son bandeau et le dock. Les deux barres des
## compteurs (unités, réserves) s’y effacent ; elles restent sur les autres écrans. ⚙ suit : au bout de
## la rangée des unités ailleurs, au bout du bandeau de la carte ici (même ancrage à droite).
func _sync_top_bars() -> void:
	var on_map: bool = context.view == "territoires"
	_resource_bar.visible = not on_map
	var host: Control = context.map.settings_slot if on_map else _settings_home
	if not is_instance_valid(host) or settings_button.get_parent() == host:
		return
	var focused := settings_button.has_focus()
	settings_button.reparent(host, false)
	settings_button.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	if focused:
		settings_button.grab_focus()


func _add_resource_counter(parent: HBoxContainer, id: String, title: String, unit_row: bool) -> void:
	var names := {"population": "Population", "troupes": "Troupes disponibles", "héros": "Héros formés"}
	var counter := Ui.button(names.get(id, title))
	counter.name = id
	counter.clip_text = true
	counter.clip_contents = true
	counter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if id == "population":
		counter.size_flags_stretch_ratio = 1.28
	for state in Ui.BUTTON_TEXT_STATES:
		counter.add_theme_color_override(state, Color.TRANSPARENT)
	parent.add_child(counter)
	counter.pressed.connect(_open_counter.bind(id, counter))
	_counter_buttons[id] = counter
	var face: BoxContainer = Ui.stack(0) if unit_row or id == "essences" else Ui.row(3)
	face.alignment = BoxContainer.ALIGNMENT_CENTER
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	counter.add_child(face)
	face.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	face.grow_horizontal = Control.GROW_DIRECTION_BOTH
	face.grow_vertical = Control.GROW_DIRECTION_BOTH
	var emblem: TextureRect
	if unit_row:
		if id != "population":
			var rule := ColorRect.new()
			rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rule.color = Color(Ui.MUTED, 0.35)
			counter.add_child(rule)
			rule.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
			rule.offset_top = -12
			rule.offset_bottom = 12
			rule.offset_right = 1
		_add_counter_caption(face, title)
	elif id == "essences":
		var gems := Ui.row(-4)
		gems.alignment = BoxContainer.ALIGNMENT_CENTER
		gems.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.add_child(gems)
		for essence in ["ambre_de_lisiere", "givre_de_scories"]:
			var gem := Ui.texture_icon(Ui.RESOURCE_EMBLEMS[essence], 16)
			gems.add_child(gem)
			_counter_icons.append(gem)
		_add_counter_caption(face, "Ess.")
		return
	var values: BoxContainer = Ui.row(3) if unit_row else face
	if unit_row:
		values.alignment = BoxContainer.ALIGNMENT_CENTER
		values.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.add_child(values)
	if id != "population" and Ui.RESOURCE_EMBLEMS.has(id):
		emblem = Ui.texture_icon(Ui.RESOURCE_EMBLEMS[id], 16)
		emblem.name = "ResourceEmblem"
		values.add_child(emblem)
		_counter_icons.append(emblem)
		_stock_buttons[id] = counter
	var stock := Fiche.counter(title)
	values.add_child(stock)
	_counter_values[id] = stock
	if emblem != null and id != "population":
		var alert := Panel.new()
		alert.name = "AlerteReserve"
		alert.mouse_filter = Control.MOUSE_FILTER_IGNORE
		alert.add_theme_stylebox_override("panel", Ui.box(Ui.ALERT, Ui.DOCK, 5, 0, 0, 1))
		emblem.add_child(alert)
		alert.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		alert.offset_left = -4
		alert.offset_right = 2
		alert.offset_bottom = 6
		alert.hide()
		_stock_alerts[id] = alert


func _add_counter_caption(parent: Container, title: String) -> void:
	var caption := Ui.label(title, 12, Ui.MUTED)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(caption)
	_counter_captions.append(caption)


func _open_counter(id: String, counter: Button) -> void:
	if context.coach.counter_held(id):
		return
	if id == "population" and context._resource_open != id:
		remember_sheet_caller(counter)
	context._select_resource(id)


func select_reserve(id: String, toggle := true) -> void:
	var counter: Button = _counter_buttons.get("essences" if TechCatalog.ESSENCES.has(id) else id)
	if counter == null or not frame.visible:
		return
	if _reserve_id == id:
		if toggle:
			close_reserve()
		return
	var was_open := _reserve_layer.visible
	context.audio.sheet_changed(_reserve_id, id)
	_reserve_id = id
	_reserve_caller = counter
	for child in _reserve_panel.get_children():
		_reserve_panel.remove_child(child)
		child.queue_free()
	_update_reserve = context.resource.build_detail(_reserve_panel, id, close_reserve)
	context.resource.update_rates()
	_update_reserve.call()
	_place_reserve_panel()
	_fit_reserve_panel()
	_reserve_layer.show()
	_sync_stock_buttons()
	Ui.Motion.cancel(_reserve_panel, &"_reserve_slide")
	Ui.Motion.cancel(_reserve_panel, &"_ui_fade")
	var resting := _points(4)
	if not was_open and Ui.Motion.has_movement():
		_reserve_panel.modulate.a = 1.0
		var from := -_reserve_panel.size.y
		_reserve_panel.position.y = from
		Ui.Motion.Transition.run(_reserve_panel, &"_reserve_slide", Ui.Motion.GAUGE,
			func(t: float) -> void: _reserve_panel.position.y = lerpf(from, resting, t))
	else:
		_reserve_panel.position.y = resting
		_reserve_panel.modulate.a = 1.0 if was_open else 0.0
		if not was_open:
			Ui.Motion.fade(_reserve_panel, 1.0)


func close_reserve() -> bool:
	if _reserve_id.is_empty():
		return false
	context.audio.sheet_changed(_reserve_id, "")
	_reserve_id = ""
	_reserve_layer.hide()
	_update_reserve = Callable()
	Ui.Motion.cancel(_reserve_panel, &"_reserve_slide")
	Ui.Motion.cancel(_reserve_panel, &"_ui_fade")
	_sync_stock_buttons()
	if is_instance_valid(_reserve_caller) and _reserve_caller.is_visible_in_tree():
		_reserve_caller.grab_focus()
	_reserve_caller = null
	return true


func dismiss_reserve_outside(event: InputEvent) -> void:
	if _reserve_id.is_empty():
		return
	if (event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)) \
			and event.pressed and not _resource_bar.get_global_rect().has_point(event.position) \
			and not _reserve_panel.get_global_rect().has_point(event.position):
		close_reserve()


func _place_reserve_panel() -> void:
	var bar := _resource_bar.get_global_rect()
	_reserve_layer.global_position = Vector2(bar.position.x, bar.end.y)
	_reserve_layer.size = Vector2(bar.size.x, maxf(0.0, context.size.y + frame.offset_bottom - _reserve_layer.position.y))
	_reserve_panel.size.x = minf(_points(250 if _reserve_id == "essences" else 330), bar.size.x)
	var offset := 0.0
	if is_instance_valid(_reserve_caller):
		var caller := _reserve_caller.get_global_rect()
		if _reserve_id == "essences" or TechCatalog.ESSENCES.has(_reserve_id):
			offset = caller.end.x - bar.position.x - _reserve_panel.size.x
		else:
			offset = caller.get_center().x - bar.position.x - _reserve_panel.size.x * 0.5
	_reserve_panel.position.x = clampf(offset, 0.0, maxf(0.0, bar.size.x - _reserve_panel.size.x))


func _fit_reserve_panel() -> void:
	# Les libellés repliables ajustent leur hauteur après la mise en page.
	_reserve_panel.size.y = _reserve_panel.get_combined_minimum_size().y


func _add_scrim() -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.22, 0.73, 1.0])
	gradient.colors = PackedColorArray([Color("#12232b82"), Color("#12232b00"), Color("#12232b00"), Color("#12232bb3")])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_to = Vector2(0.0, 1.0)
	var scrim := TextureRect.new()
	scrim.texture = texture
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	context.add_child(scrim)


func _build_activity(parent: Container) -> void:
	_activity = Ui.panel(Ui.box(Ui.HUD, Ui.EDGE, 12, 10, 6))
	parent.add_child(_activity)
	var line := Ui.row(9)
	_activity.add_child(line)
	_activity_icon = Ui.icon("clock", 22, Ui.GOLD)
	line.add_child(_activity_icon)
	var status := Ui.stack(4)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(status)
	var title := Ui.row(5)
	status.add_child(title)
	_activity_title = Ui.label("", 14, Ui.TEXT)
	_activity_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_activity_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_child(_activity_title)
	_activity_time = Ui.label("", 13, Ui.GOLD)
	title.add_child(_activity_time)
	_activity_progress = Ui.progress_bar()
	status.add_child(_activity_progress)
	_activity_open = Ui.button("Suivre")
	_activity_open.custom_minimum_size.y = 49
	_activity_open.add_theme_font_size_override("font_size", 13)
	_activity_open.pressed.connect(_open_next_activity)
	line.add_child(_activity_open)


func detail_key() -> String:
	if not context._resource_open.is_empty():
		return context._resource_open
	if not context.campaigns.order_action.is_empty():
		return "armée/" + context.campaigns.order_action + "/" + context.campaigns.order_target
	if context.campaigns.opened:
		return "campagnes/" + context.campaigns.selected_campaign + ("/bataille" if context.campaigns.siege_battle_open else "")
	match context.view:
		"cité": return context.city.selected_site + "/" + context.city.academy_mode
		"territoires":
			if context.trade.opened:
				return "route/%s/%s" % [context.trade.route_id, context.trade.destination]
			return "caravane" if context.caravan.opened else ("vallée" if context.valley_screen.opened else context.map.selected_cell)
		"expéditions": return context.view + "/" + context.expedition.selected_expedition
	return context.view


func _place_nav_background() -> void:
	_nav_background.visible = frame.visible and context.safe_insets.w > 0 and _keyboard_inset <= context.safe_insets.w
	_nav_style.draw_center = not _nav_background.visible
	_nav_style.shadow_size = 0
	_nav_background.offset_top = _nav_rail.get_global_rect().position.y - context.get_global_rect().end.y


func fit_safe_area() -> void:
	var density := DisplayServer.screen_get_scale() if OS.has_feature("ios") else 1.0
	# Les fenêtres sous la taille minimale (dont le viewport headless de 64 px) gardent une coque exploitable.
	_point_scale = maxf(0.7, context.get_viewport().get_final_transform().get_scale().y / density)
	var insets: Vector4i = context.safe_insets
	insets.w = maxi(insets.w, _keyboard_inset)
	SafeArea.apply(frame, insets)
	for side in ["left", "right"]:
		frame.add_theme_constant_override("margin_" + side, roundi(_points(8)))
	for side in ["top", "bottom"]:
		frame.add_theme_constant_override("margin_" + side, 0)
	frame.get_child(0).add_theme_constant_override("separation", roundi(_points(4)))
	for row in _counter_rows:
		var slot := row.get_parent() as Control
		slot.custom_minimum_size.y = _points(44)
		var slate := slot.get_child(0) as Control
		slate.offset_top = _points(4)
		slate.offset_bottom = -_points(4)
	# ⚙ : cible de 44 × 44 pt au bout de la rangée des unités, qui s’arrête 4 pt avant elle.
	var gear := _points(44)
	settings_button.custom_minimum_size = Vector2(gear, gear)
	settings_button.offset_left = -gear
	settings_button.offset_right = 0
	settings_button.offset_top = 0
	settings_button.offset_bottom = 0
	settings_button.add_theme_constant_override("icon_max_width", roundi(_points(20)))
	var gear_slate := settings_button.get_node("FondReglages") as Control
	gear_slate.offset_top = _points(4)
	gear_slate.offset_bottom = -_points(4)
	if is_instance_valid(context.map.settings_slot):
		context.map.settings_slot.custom_minimum_size = Vector2(gear, gear)
	var units_slot := _settings_home
	for child: Control in [units_slot.get_child(0), _counter_rows[0]]:
		child.offset_right = -(gear + _points(4))
	for counter: Button in _counter_buttons.values():
		counter.custom_minimum_size = Vector2(0, _points(44))
		counter.add_theme_font_size_override("font_size", roundi(_points(12)))
	for caption in _counter_captions:
		caption.add_theme_font_size_override("font_size", roundi(_points(12)))
	for emblem in _counter_icons:
		emblem.custom_minimum_size = Vector2.ONE * _points(16)
	_nav_rail.get_child(0).custom_minimum_size.y = _points(48)
	for button: Ui.Motion.NavigationButton in _tab_buttons.values():
		button.custom_minimum_size = Vector2(0, _points(48))
		button.add_theme_font_size_override("font_size", roundi(_points(12)))
		button.caption.add_theme_font_size_override("font_size", roundi(_points(12)))
		var emblem_slot := button.emblem.get_parent() as Control
		emblem_slot.custom_minimum_size = Vector2.ONE * _points(22)
		button.emblem.pivot_offset = emblem_slot.custom_minimum_size * 0.5
	_nav_marker.offset_left = -_points(10)
	_nav_marker.offset_right = _points(10)
	_nav_marker.offset_bottom = _points(2)
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		_paper_frame.set_content_margin(side, _points(16))
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		_paper_frame.set_content_margin(side, _points(8))
	_paper_header.add_theme_constant_override("separation", roundi(_points(8)))
	_paper_title.add_theme_font_size_override("font_size", roundi(_points(21)))
	_paper_title.add_theme_constant_override("line_spacing", roundi(_points(1)))
	_paper_note.add_theme_font_size_override("font_size", roundi(_points(13)))
	_paper_emblem.custom_minimum_size = Vector2.ONE * _points(28)
	_paper_close.custom_minimum_size = Vector2.ONE * ceilf(_points(44))
	_paper_close.add_theme_font_size_override("font_size", roundi(_points(18)))
	_place_nav_background()
	_place_reserve_panel()
	queue_sheet_fit()


func _points(value: float) -> float:
	return value / _point_scale


func fit_keyboard(inset: int) -> void:
	if _keyboard_inset == inset:
		return
	_keyboard_inset = inset
	fit_safe_area()
	var focused := context.get_viewport().gui_get_focus_owner()
	if inset > 0.0 and focused is LineEdit and scroll.is_ancestor_of(focused):
		scroll.ensure_control_visible.call_deferred(focused)


func queue_sheet_fit(previous_scroll := -1) -> void:
	if not sheet.visible or not context.is_inside_tree():
		return
	if previous_scroll >= 0:
		_sheet_scroll_restore = previous_scroll
	# The wrapped labels report their real height once the scroll container has laid them out.
	var frame = context.get_tree().process_frame
	if not frame.is_connected(_fit_sheet):
		frame.connect(_fit_sheet, CONNECT_ONE_SHOT)


func _fit_sheet() -> void:
	var previous_scroll := _sheet_scroll_restore
	_sheet_scroll_restore = -1
	if not is_instance_valid(context) or not sheet.visible:
		return
	var fixed_sheet := sheet.surface.get_combined_minimum_size().y - scroll.get_combined_minimum_size().y
	var outside := frame.get_combined_minimum_size().y - sheet.custom_minimum_size.y
	var usable := context.size.y + frame.offset_bottom - frame.offset_top
	var wanted := fixed_sheet + options.get_combined_minimum_size().y
	var available := maxf(fixed_sheet, minf(usable - outside,
		_nav_rail.position.y - _resource_bar.get_rect().end.y - _points(12)))
	var full := minf(wanted, available)
	var compact := maxf(fixed_sheet, minf(full, minf(context.size.y * 0.5, sheet_ceiling)))
	if context.view == "diplomatie" and context._resource_open.is_empty():
		compact = full
	sheet.fit(compact, full)
	_place_grip()
	if previous_scroll < 0:
		return
	if on_paper and (previous_scroll > 0 or context.population.has_staffing_focus()):
		context.get_tree().process_frame.connect(_queue_scroll_restore.bind(previous_scroll, weakref(options)), CONNECT_ONE_SHOT)
	else:
		scroll.set_deferred("scroll_vertical", previous_scroll)


func _queue_scroll_restore(position: int, content: WeakRef) -> void:
	# La plage du défilement est recalculée après la mise en page des libellés repliés.
	if is_instance_valid(context) and context.is_inside_tree() and content.get_ref() == options:
		context.get_tree().process_frame.connect(_restore_scroll.bind(position, content), CONNECT_ONE_SHOT)


func _restore_scroll(position: int, content: WeakRef) -> void:
	if is_instance_valid(context) and content.get_ref() == options and sheet.visible:
		scroll.scroll_vertical = position
		if context._resource_open == "population":
			context.population.reveal_staffing_control()


func _release_closed_contents() -> void:
	_sheet_scroll_restore = -1
	if is_instance_valid(options):
		scroll.remove_child(options)
		options.queue_free()
		options = null
	for child in footer.get_children():
		footer.remove_child(child)
		child.queue_free()
	footer.hide()


func remember_sheet_caller(control: Control, replace := true) -> void:
	if not replace and _sheet_caller != null and is_instance_valid(_sheet_caller.get_ref()):
		return
	if is_instance_valid(control) and not sheet.surface.is_ancestor_of(control):
		_sheet_caller = weakref(control)


func restore_sheet_caller() -> void:
	if _sheet_caller != null:
		var caller := _sheet_caller.get_ref() as Control
		if caller != null and caller.is_visible_in_tree():
			caller.grab_focus()
		_sheet_caller = null


func reset_drawer() -> void:
	sheet.expanded = false
	cancel_drawer_gesture()
	_grip.accessibility_name = "Déployer le feuillet"


func cancel_drawer_gesture() -> void:
	if _drag_finger == -2:
		return
	_drag_finger = -2
	if sheet.visible:
		sheet.snap()


func toggle_drawer() -> void:
	if not sheet.visible or sheet.expanded_height <= sheet.compact_height + 1.0:
		return
	sheet.expanded = not sheet.expanded
	_grip.accessibility_name = "Replier le feuillet" if sheet.expanded else "Déployer le feuillet"
	sheet.snap()


func _place_grip() -> void:
	if not is_instance_valid(_grip) or not sheet.surface.visible:
		return
	var top := sheet.surface.global_position
	var heading := (_paper_header if on_paper else _legacy_header).get_global_rect()
	_grip.global_position = Vector2(heading.position.x, top.y)
	_grip.size = Vector2(maxf(0.0, sheet_close.global_position.x - heading.position.x),
		maxf(_points(44), heading.end.y - top.y))
	_grip_mark.size = Vector2(_points(32), _points(3))
	_grip_mark.global_position = Vector2(top.x + (sheet.surface.size.x - _grip_mark.size.x) * 0.5,
		top.y + _points(8) - _grip_mark.size.y * 0.5)


func _start_drawer_gesture(event: InputEvent) -> void:
	# Le toucher natif est suivi ici. Son doublon souris ne doit pas activer le Button.
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		_grip.accept_event()
		return
	if _drag_finger != -2 or not sheet.visible or not event.is_pressed():
		return
	if event is InputEventScreenTouch:
		_drag_finger = event.index
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_drag_finger = -1
	else:
		return
	_drag_start = _grip.global_position.y + event.position.y
	_drag_height = sheet.height_under_finger()
	_drag_time = Time.get_ticks_msec()
	_drag_sample_time = _drag_time
	_drag_velocity = 0.0
	sheet.begin_drag()
	_grip.accept_event()


func handle_drawer_gesture(event: InputEvent) -> void:
	if _drag_finger == -2:
		return
	var touch := event is InputEventScreenTouch or event is InputEventScreenDrag
	var mouse: bool = event is InputEventMouseMotion or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)
	if (touch and event.index != _drag_finger) or (mouse and (_drag_finger != -1 or event.device == InputEvent.DEVICE_ID_EMULATION)):
		return
	if not touch and not mouse:
		return
	var delta_y: float = event.position.y - _drag_start
	context.get_viewport().set_input_as_handled()
	if event is InputEventScreenDrag or event is InputEventMouseMotion:
		_drag_velocity = event.velocity.y
		_drag_sample_time = Time.get_ticks_msec()
		sheet.drag(_drag_height - delta_y)
		return
	if event.is_pressed():
		return
	_drag_finger = -2
	if event.is_canceled():
		sheet.snap()
		return
	var now := Time.get_ticks_msec()
	var recent_speed := _drag_velocity if now - _drag_sample_time < 90 else 0.0
	var speed := maxf(recent_speed, delta_y * 1000.0 / maxi(1, now - _drag_time))
	var points := Ui.point_scale(sheet)
	if not sheet.expanded and sheet.should_dismiss(delta_y * points, speed * points):
		_dismiss_sheet()
		if sheet.visible:
			sheet.snap()
	elif (absf(delta_y) < _points(7) or (delta_y < -_points(24) and not sheet.expanded)
			or (delta_y > _points(24) and sheet.expanded)):
		if sheet.expanded_height > sheet.compact_height + 1.0:
			toggle_drawer()
		else:
			sheet.snap()
	else:
		sheet.snap()


## Partie de la scène dégagée du HUD (repère global) : sous le bandeau, au-dessus des cartes, du feuillet
## à son cran et des onglets. Les crans du feuillet fixent sa hauteur dans la colonne : la zone suit le
## cran visé, pas l’animation. Vide quand la coque est masquée.
## Le bas se calcule depuis les onglets et les hauteurs voulues des éléments visibles, sans attendre la
## mise en page de la colonne : une fiche fermée libère sa place dès l’image même. with_sheet faux :
## la même zone sans le feuillet (cadrage du parvis, du plan et des quartiers).
func stage_view_rect(with_sheet := true) -> Rect2:
	if not is_instance_valid(stage_space) or not frame.is_visible_in_tree() or stage_space.size.x <= 0.0:
		return Rect2()
	var column := stage_space.get_parent() as BoxContainer
	var gap := float(column.get_theme_constant("separation"))
	var top := stage_space.global_position.y
	var bottom := _nav_rail.global_position.y
	var below := false
	for child: Node in column.get_children():
		if child == stage_space:
			below = true
			continue
		var item := child as Control
		if below and item != null and item != _nav_rail and item.visible and (with_sheet or item != sheet):
			bottom -= item.get_combined_minimum_size().y + gap
	return Rect2(stage_space.global_position.x, top, stage_space.size.x, maxf(0.0, bottom - gap - top))


func update_stage() -> void:
	if _stage_view == "diplomatie" and context.view == "diplomatie":
		_stage.get_child(0).modulate = context.diplomacy.backdrop_tint()
		return
	if _stage_view == context.view and is_instance_valid(context.city.stage):
		context.city.sync_stage()
		return
	if _stage_view == context.view and is_instance_valid(context.map.atlas):
		return
	context.city.remember_camera()
	context.map.remember_camera()
	# Lot 6 : la scène de la cité est mise de côté, cachée, plutôt que libérée ; le retour à la capitale
	# la retrouve sans reconstruire la ville (environ 2 s de construction au niveau V).
	var parked: Control = context.city.park_stage()
	if is_instance_valid(parked) and parked.get_parent() == _stage:
		parked.reparent(parking(), false)
	# Pendant un fondu d’onglet, elle reste dans l’image sortante jusqu’à _finish_tab_fade().
	for layer in _stage.get_children():
		if layer == context.city.parked_stage:
			continue
		_stage.remove_child(layer)
		layer.queue_free()
	_stage_view = context.view
	context.city.stage = null
	context.map.atlas = null
	if context.view == "cité":
		context.city.mount_stage(_stage)
		return
	if context.view == "territoires":
		context.map.mount_stage(_stage)
		return

	var map := StrategyBackdrop.new()
	map.section = "chronique" if context.view == "diplomatie" else context.view
	map.expeditions = context.view == "expéditions"
	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(map)
	if context.view == "diplomatie":
		map.modulate = context.diplomacy.backdrop_tint()
		return
	if context.campaigns.opened:
		return
	if context.view == "chronique":
		var paper := ColorRect.new()
		paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		paper.color = Color("#27283310")
		paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stage.add_child(paper)
		return

	_add_marker(map, "pandagart", context.capital_name(), false, Callable())
	if context.view == "expéditions":
		_add_marker(map, "foret", "Les Lanternes", context.expedition.selected_expedition == "foret", context.expedition.select_expedition.bind("foret"))
		_add_marker(map, "tour", "Tour du Voile", context.expedition.selected_expedition == "tour", context.expedition.select_expedition.bind("tour"))
	map.update_layout()


func begin_tab_change() -> void:
	Ui.Motion.cancel_gains(_gain_layer)
	_finish_tab_fade()
	if DisplayServer.get_name() == "headless":
		return
	_outgoing_stage = Control.new()
	_outgoing_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_outgoing_stage.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_outgoing_stage.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_outgoing_stage.process_mode = Node.PROCESS_MODE_DISABLED
	context.add_child(_outgoing_stage)
	context.move_child(_outgoing_stage, _stage.get_index())
	_outgoing_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for layer in _stage.get_children():
		layer.reparent(_outgoing_stage, false)
	_stage.modulate.a = 0.0
	var duration := 0.24 if Ui.Motion.has_movement() and not Ui.Motion.power_saving() else Ui.Motion.FADE_REDUCED
	Ui.Motion.fade(_stage, 1.0, duration, _finish_tab_fade)


## Conteneur caché de la scène de la cité mise de côté (aucun rendu, aucune saisie).
func parking() -> Control:
	if not is_instance_valid(_parking):
		_parking = Control.new()
		_parking.name = "CiteDeCote"
		_parking.visible = false
		_parking.mouse_filter = Control.MOUSE_FILTER_IGNORE
		context.add_child(_parking)
	return _parking


func _finish_tab_fade() -> void:
	Ui.Motion.cancel(_stage, &"_ui_fade")
	var parked: Control = context.city.parked_stage
	if is_instance_valid(_outgoing_stage) and is_instance_valid(parked) and parked.get_parent() == _outgoing_stage:
		# Le fondu d’onglet est fini : la cité mise de côté quitte l’image sortante sans être libérée.
		parked.reparent(parking(), false)
	if is_instance_valid(_outgoing_stage):
		_outgoing_stage.hide()
		_outgoing_stage.queue_free()
		_outgoing_stage = null
	_stage.modulate.a = 1.0


func reveal_destination() -> void:
	if DisplayServer.get_name() == "headless":
		return
	options.modulate.a = 0.78
	Ui.Motion.fade(options, 1.0, 0.2 if not Ui.Motion.power_saving() else Ui.Motion.FADE_REDUCED)


func _add_marker(map: Control, id: String, caption: String, active: bool, action: Callable) -> void:
	var marker := Ui.button(caption, active)
	marker.custom_minimum_size.y = 45
	marker.add_theme_font_size_override("font_size", 14)
	map.add_child(marker)
	marker.size = marker.get_combined_minimum_size()
	map.markers[id] = marker
	if action.is_valid():
		marker.pressed.connect(action)
	else:
		marker.focus_mode = Control.FOCUS_NONE
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _dismiss_sheet() -> void:
	if _reserve_id.is_empty() and context._resource_open.is_empty() and context.population.can_return_from_deposit():
		context._select_resource("population")
	else:
		context.dismiss_details()


func prepare_sheet(paper: bool, back: bool, compact_title: bool) -> void:
	on_paper = paper
	_legacy_header.visible = not paper
	_paper_header.visible = paper
	_paper_rule.visible = paper
	sheet_title = _paper_title if paper else _legacy_title
	if _grip.get_parent() != sheet_title:
		_grip.reparent(sheet_title, false)
	sheet_close = _paper_close if paper else _legacy_close
	var main_diplomacy: bool = context.view == "diplomatie" and context._resource_open.is_empty()
	sheet_close.visible = not main_diplomacy
	_grip.visible = not main_diplomacy
	_grip_mark.visible = not main_diplomacy
	sheet_close.text = ("‹" if back else "×") if paper else ("Retour" if back else "Fermer")
	sheet_close.accessibility_name = "Retour" if back else "Fermer"
	if not paper:
		sheet_title.add_theme_font_size_override("font_size", 30 if compact_title else 34)
	sheet.surface.add_theme_stylebox_override("panel", _paper_frame if paper else _legacy_frame)
	_register.add_theme_stylebox_override("panel", _paper_register if paper else _register_style)
	for child in footer.get_children():
		footer.remove_child(child)
		child.queue_free()
	footer.hide()
	_paper_note.hide()
	_paper_emblem.hide()
	_paper_emblem.name = "Embleme"
	_help_row = null


func help_host() -> Container:
	if not on_paper:
		return sheet_title.get_parent()
	if not is_instance_valid(_help_row):
		_help_row = Ui.row(0)
		_help_row.alignment = BoxContainer.ALIGNMENT_END
		options.add_child(_help_row)
	return _help_row


func heading(title: String, text: String, note := "", picture: Texture2D = null) -> void:
	sheet_title.text = title
	if on_paper:
		var tint: Color = {"expéditions": Color("#324851"),
			"chronique": Color("#57414b"), "territoires": Color("#435447")}.get(context.view, Fiche.GREEN)
		Fiche.bind_header(_paper_header, tint)
		_paper_note.text = note
		_paper_note.visible = not note.is_empty()
		_paper_emblem.texture = picture
		_paper_emblem.visible = picture != null
		sheet_close.accessibility_name = ("Retour depuis " if sheet_close.text == "‹" else "Fermer la fiche ") + title
		if not text.is_empty():
			options.add_child(Fiche.words(text))
		return
	var headline := Ui.stack(1)
	if not text.is_empty():
		headline.add_child(Ui.label(text, 15, Ui.MUTED, false, true))
	if not context._feedback.is_empty() and not _uses_sheet_feedback():
		var feedback := Ui.label(context._feedback, 14, Ui.ALERT if context._order_failed else Ui.MOSS, false, true)
		if context._order_failed:
			Ui.single_line(feedback)
		headline.add_child(feedback)
	if headline.get_child_count() > 0:
		options.add_child(headline)
	else:
		headline.free()


func _uses_sheet_feedback() -> bool:
	return on_paper or (context._resource_open.is_empty()
		and (context.campaigns.opened or not context.campaigns.order_action.is_empty()))


func entry(title: String, note: String, symbol: String, parent: VBoxContainer = null, paper := false) -> VBoxContainer:
	var entry := Ui.stack(5)
	(parent if parent != null else options).add_child(entry)
	if paper or _paper_body(entry):
		entry.add_child(Fiche.words(title, "section"))
		if not note.is_empty():
			entry.add_child(Fiche.words(note))
		return entry
	var row := Ui.row(9)
	entry.add_child(row)
	var plaque := Ui.panel(Ui.box(Ui.PANEL, Ui.LINE, 8, 7, 7))
	plaque.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	plaque.add_child(Ui.icon(symbol, 20))
	row.add_child(plaque)
	var words := Ui.stack(0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	words.add_child(Ui.label(title, 27, Ui.TEXT, true, true))
	words.add_child(Ui.label(note, 13, Ui.MUTED, false, true))
	return entry


func priced_action(parent: VBoxContainer, title: String, price: Dictionary, duration: int, order: Array, blocker: Callable, feedback: String) -> void:
	if _paper_body(parent):
		folio_action(parent, footer, title, price, duration, order, blocker, feedback)
		return
	var button := action_button(parent, title, context.submit_order.bind(order, feedback), true)
	button.set_meta("guide_order", order)
	button.custom_minimum_size.y = 51
	var command: String = order.front() if not order.is_empty() else ""
	if command == "territoire" and order.size() > 1:
		command = order[1]
	match command:
		"build", "upgrade": Ui.seal(button, "action")
		"start_battle": Ui.seal(button, "danger")
	gate_priced_button(parent, button, price, blocker, duration)


func _paper_body(parent: Node) -> bool:
	return on_paper and options != null and (parent == options or options.is_ancestor_of(parent))


func action_reason(order: Array, blocker: Callable = Callable()) -> String:
	if context._remote_order_pending:
		return "Envoi en cours" if context._remote_audio_order == order else "Un autre ordre est en cours."
	if context._remote_play and session.state != "connected":
		return Valley.OFFLINE_ORDER
	if context._remote_play and session.busy:
		return "Un autre ordre est en cours."
	return blocker.call() if blocker.is_valid() else ""


func folio_action(body: VBoxContainer, foot: VBoxContainer, title: String, price: Dictionary,
		duration: int, order: Array, blocker: Callable, feedback := "", primary := true) -> Button:
	var amounts := {}
	if not price.is_empty():
		body.add_child(Fiche.rule())
		var legend := Ui.row(8)
		var heading := Fiche.words("Coût", "section")
		heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		legend.add_child(heading)
		var stock_label := Fiche.words("Stock / requis", "caption", Fiche.SECONDARY)
		stock_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		legend.add_child(stock_label)
		body.add_child(legend)
		var cost := Ui.stack(1)
		body.add_child(cost)
		for id: String in price:
			if float(price[id]) > 0.0:
				var line := Fiche.cost(id, game_world.resource_name(id), game_world.resources.get(id, 0.0), price[id])
				cost.add_child(line)
				amounts[id] = line
	foot.show()
	foot.add_child(Fiche.rule())
	var row := HFlowContainer.new()
	row.alignment = FlowContainer.ALIGNMENT_END
	row.last_wrap_alignment = FlowContainer.LAST_WRAP_ALIGNMENT_END
	row.add_theme_constant_override("h_separation", 10)
	foot.add_child(row)
	if duration > 0:
		var timing := Ui.stack(0)
		timing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(timing)
		timing.add_child(Fiche.words("Durée", "caption", Fiche.SECONDARY))
		timing.add_child(Fiche.words(Format.duration(duration), "number"))
	var button := action_button(row, title, context.submit_order.bind(order, feedback), primary, true)
	button.set_meta("guide_order", order)
	var hint := Fiche.words("", "caption", Fiche.RED)
	foot.add_child(hint)
	var update := func() -> void:
		var missing := Format.missing_cost(price, game_world.resources)
		for id in amounts:
			Fiche.update_cost(amounts[id], id, game_world.resources.get(id, 0.0), price[id])
		hint.text = action_reason(order, blocker)
		if not missing.is_empty() and hint.text in ["", "Ressources insuffisantes."]:
			hint.text = "Il manque " + Format.cost_shortage(missing)
		elif missing.is_empty() and hint.text in ["", "Ressources insuffisantes."]:
			var site: String = order[1] if order.size() == 2 and order[0] == "upgrade" else ""
			if not game_world.can_afford(price, site):
				hint.text = "Gardez ces matériaux pour le camp de bûcherons et la serre."
		var sending := hint.text == "Envoi en cours"
		button.text = hint.text if sending else title
		button.accessibility_name = button.text
		hint.visible = not hint.text.is_empty() and not sending
		if primary:
			Fiche.availability(button, hint.text)
		else:
			button.disabled = not hint.text.is_empty()
			button.accessibility_description = hint.text
	update.call()
	context.live_updates.append(update)
	return button


func show_progress(foot: VBoxContainer, title: String, start: int, end: int, id := "") -> void:
	var total := maxi(1, end - start)
	var block := Fiche.progress(title, game_world.now - start, total, Format.duration(end - game_world.now))
	var remaining := block.find_child("Valeur", true, false) as Label
	var bar := block.get_node("Jauge") as ProgressBar
	if not id.is_empty():
		bar.name = id
	foot.show()
	foot.add_child(Fiche.rule())
	foot.add_child(block)
	context.live_updates.append(func() -> void:
		var left := maxi(0, end - game_world.now)
		remaining.text = Format.duration(left)
		bar.value = total - left
		bar.accessibility_name = title + " · " + remaining.text)


func gate_priced_button(parent: VBoxContainer, button: Button, price: Dictionary, blocker: Callable, duration := 0) -> void:
	var totals := {}
	if not price.is_empty() or duration > 0:
		var quote := HFlowContainer.new()
		quote.add_theme_constant_override("h_separation", 12)
		quote.add_theme_constant_override("v_separation", 3)
		parent.add_child(quote)
		parent.move_child(quote, button.get_index())
		for id: String in price:
			if float(price[id]) <= 0.0:
				continue
			var amount := Ui.label("", 14)
			quote.add_child(amount)
			totals[id] = amount
		if duration > 0:
			var clock := Ui.row(4)
			quote.add_child(clock)
			clock.add_child(Ui.icon("clock", 15, Ui.MUTED))
			clock.add_child(Ui.label(Format.duration(duration), 14, Ui.MUTED))
		if options != null and (parent == options or options.is_ancestor_of(parent)):
			quote.minimum_size_changed.connect(queue_sheet_fit)
	var warning := Ui.label("", 14, Ui.ALERT, false, true)
	var shortage := Ui.label("", 14, Ui.ALERT, false, true)
	parent.add_child(warning)
	parent.add_child(shortage)
	var update := func() -> void:
		var missing := Format.missing_cost(price, game_world.resources)
		for id in totals:
			var total: Label = totals[id]
			total.text = Format.cost_stock(id, game_world.resources.get(id, 0.0), price[id])
			total.add_theme_color_override("font_color", Ui.ALERT if missing.has(id) else Ui.TEXT)
		var reason: String = blocker.call() if blocker.is_valid() else ""
		button.disabled = not reason.is_empty() or not missing.is_empty()
		warning.text = reason
		warning.visible = not reason.is_empty() and (missing.is_empty() or reason != "Ressources insuffisantes.")
		shortage.text = "Il manque " + Format.cost_shortage(missing)
		shortage.visible = not missing.is_empty()
	update.call()
	context.live_updates.append(update)


func add_job(category: String, title: String) -> void:
	if not game_world.jobs.has(category):
		return
	var job: Dictionary = game_world.jobs[category]
	if on_paper:
		show_progress(footer, title, job["start"], job["end"])
		return
	var panel := Ui.panel(Ui.box(Ui.PANEL, Ui.LINE, 8, 10, 8))
	options.add_child(panel)
	var stack := Ui.stack(4)
	panel.add_child(stack)
	var row := Ui.row(7)
	stack.add_child(row)
	row.add_child(Ui.icon("clock", 17))
	var task := title
	if category in World.CONSTRUCTION_QUEUES:
		task = game_world.construction_name(job["id"]) + " en chantier"
	var caption := Ui.label(task, 14, Ui.TEXT, false, true)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	var remaining := Ui.label("", 13, Ui.GOLD)
	row.add_child(remaining)
	var bar := Ui.progress_bar()
	stack.add_child(bar)
	bar.max_value = maxf(1.0, float(job["end"]) - float(job["start"]))
	context.live_updates.append(func() -> void:
		var left := maxi(0, int(job["end"]) - game_world.now)
		remaining.text = Format.duration(left)
		bar.value = bar.max_value - left)


func sync_navigation() -> void:
	for id in _tab_buttons:
		var button: Ui.Motion.NavigationButton = _tab_buttons[id]
		button.set_current(id == context.view, false)
		button.set_pressed_no_signal(id == context.view)
		button.accessibility_name = TABS[id] + (", onglet sélectionné" if id == context.view else "")
	_sync_stock_buttons()
	_sync_nav_cursor.call_deferred()
	_sync_top_bars()
	context.map.sync_header()


func _sync_stock_buttons() -> void:
	var idle_counter := Ui.box(Color.TRANSPARENT, Color.TRANSPARENT, 8)
	var selected_counter := Ui.box(Ui.DOCK_SELECTED, Color.TRANSPARENT, 8)
	selected_counter.expand_margin_top = -_points(4)
	selected_counter.expand_margin_bottom = -_points(4)
	for id in _counter_buttons:
		var counter: Button = _counter_buttons[id]
		var selected_counter_now: bool = (id == _reserve_id or id == context._resource_open
			or (id == "essences" and TechCatalog.ESSENCES.has(_reserve_id)))
		Ui.button_surfaces(counter, selected_counter if selected_counter_now else idle_counter, selected_counter)


func _sync_nav_cursor() -> void:
	if not is_instance_valid(context):
		return
	var button: Button = _tab_buttons.get(context.view)
	if button == null or not button.get_rect().has_area():
		return
	var rect := button.get_rect().grow(-1.0)
	if rect.is_equal_approx(_nav_cursor_target):
		return
	_nav_cursor_target = rect
	var duration := Ui.Motion.TAB if _nav_cursor.visible and Ui.Motion.has_movement() else 0.0
	var from := _nav_cursor.get_rect()
	_nav_cursor.show()
	Ui.Motion.Transition.run(_nav_cursor, &"_nav_cursor", duration, func(t: float) -> void:
		_nav_cursor.position = from.position.lerp(rect.position, t)
		_nav_cursor.size = from.size.lerp(rect.size, t))


func _next_activity() -> Dictionary:
	var jobs: Array[Dictionary] = []
	for category in game_world.jobs:
		var job: Dictionary = game_world.jobs[category].duplicate()
		job["category"] = "construction" if category in World.CONSTRUCTION_QUEUES else category
		jobs.append(job)
	for training in game_world.strategy_data["training"]:
		jobs.append({"category": training["kind"], "id": training["id"],
			"start": training["started_at"], "end": training["due_at"]})
	jobs.append_array(Territory.activity_rows(game_world, Territory.seat_view(context.territory_map(), context.territory_seat())))
	var earliest := {}
	for job in jobs:
		if earliest.is_empty() or int(job["end"]) < int(earliest["end"]):
			earliest = job
	if not earliest.is_empty():
		earliest["count"] = jobs.size()
	elif context.battle.has_battle():
		earliest = {"category": "battle", "id": Strategy.battle(game_world)["site"]}
	return earliest


func _open_next_activity() -> void:
	if game_world.now < context._completion_until and not context._completion_diplomacy.is_empty():
		context.diplomacy.open(context._completion_diplomacy)
		return
	var job := _next_activity()
	match job.get("category", ""):
		"construction":
			context.city.visit_site(game_world.construction_site(job["id"]))
		"formation":
			context.city.visit_site("academie", "formation")
		"hero":
			context.city.visit_site("academie", "héros")
			context.heroes._open_hero_gallery(false)
			context.heroes._open_hero_detail(job["id"])
		"unit":
			context.units.selected = job["id"]
			context.city.visit_site("academie", "unités")
		"expédition", "battle":
			context.expedition.selected_expedition = job["id"]
			context.navigate("expéditions")
		"territoires":
			if context.view != "territoires":
				context.navigate("territoires")
			context.valley_screen.opened = false
			context.map.atlas.focus_cell(job["id"])
			context.map.select_cell(job["id"])
		_:
			context.navigate("chronique")


func _update_activity() -> void:
	var job := _next_activity()
	var completed = game_world.now < context._completion_until
	_activity.visible = not sheet.visible and (not job.is_empty() or completed)
	if not _activity.visible:
		return
	var diplomatic: bool = completed and not context._completion_diplomacy.is_empty()
	if job.is_empty() or diplomatic:
		_activity_title.text = context._latest_completion
		_activity_time.text = ""
		_activity_icon.texture = Ui.image("check")
		_activity_progress.hide()
		_activity_open.text = "Lire" if diplomatic else "Voir"
		return
	var category: String = job["category"]
	if category == "battle":
		var settled := Strategy.battle(game_world).has("report")
		_activity_title.text = World.EXPEDITIONS[job["id"]]["name"]
		_activity_time.text = "Terminée" if settled else "En cours"
		_activity_icon.texture = Ui.image("expéditions")
		_activity_progress.hide()
		_activity_open.text = "Bilan" if settled else "Suivre"
		return
	var titles := {"formation": "Formation d’un mage", "expédition": "Expédition des mages",
		"hero": "Formation du héros", "unit": "Recrutement"}
	var symbols := {"construction": "hammer", "formation": "academie", "expédition": "expéditions",
		"hero": "academie", "unit": "cité", "territoires": "territoires"}
	_activity_title.text = game_world.construction_name(job["id"]) if category == "construction" else job.get("title", titles.get(category, ""))
	if int(job["count"]) > 1:
		_activity_title.text += " · +%s" % (int(job["count"]) - 1)
	_activity_time.text = Format.duration(int(job["end"]) - game_world.now)
	_activity_icon.texture = Ui.image(symbols[category])
	_activity_progress.show()
	_activity_progress.max_value = maxi(1, int(job["end"]) - int(job["start"]))
	Ui.Motion.gauge(_activity_progress, int(game_world.now) - int(job["start"]))
	_activity_open.text = "Suivre"


func queue_confirmed_gains(values: Dictionary, from_action := false) -> void:
	if not Ui.Motion.has_movement() or values.is_empty():
		return
	var origin := context.get_viewport().gui_get_focus_owner()
	if from_action and is_instance_valid(origin) and origin.is_visible_in_tree() and not frame.is_ancestor_of(origin):
		_gain_origin = origin.get_global_rect().get_center()
	else:
		_gain_origin = _nav_rail.get_global_rect().get_center() - Vector2(0, _points(35))
	for id in values:
		if float(values[id]) > 0.000001:
			_confirmed_gains[id] = float(_confirmed_gains.get(id, 0.0)) + float(values[id])


func _fly_gain(id: String, amount: float) -> bool:
	var target: Button = _counter_buttons.get("essences" if TechCatalog.ESSENCES.has(id) else id)
	if target == null or not target.is_visible_in_tree():
		return false
	var local := _gain_layer.get_global_transform().affine_inverse()
	var chip := Ui.panel(Ui.box(Ui.DOCK, Ui.GOLD, 9, 6, 3, 1))
	var content := Ui.row(3)
	chip.add_child(content)
	content.add_child(Ui.texture_icon(Ui.RESOURCE_EMBLEMS[id], 19))
	var value := Fiche.words("+" + Format.decimal(amount), "number", Ui.GOLD)
	value.autowrap_mode = TextServer.AUTOWRAP_OFF
	content.add_child(value)
	value.custom_minimum_size = value.get_minimum_size()
	chip.accessibility_name = "+" + Format.resource_amount(id, amount)
	return Ui.Motion.fly_gain(_gain_layer, chip, local * _gain_origin, local * target.get_global_rect().get_center())


func _sync_counters(passive: bool) -> void:
	var world_id := game_world.get_instance_id()
	var changed_world := world_id != _stock_world
	if changed_world:
		_stock_world = world_id
		_confirmed_gains.clear()
		Ui.Motion.cancel_gains(_gain_layer)
	var now := Time.get_ticks_msec()
	if passive and not changed_world and _confirmed_gains.is_empty() and now < _next_passive_refresh:
		return
	_next_passive_refresh = now + 1000
	var flown: Array[String] = []
	for id: String in _confirmed_gains:
		var destination := "essences" if TechCatalog.ESSENCES.has(id) else id
		if destination not in flown and _fly_gain(id, _confirmed_gains[id]):
			flown.append(destination)
	_confirmed_gains.clear()
	var summary := {"population": game_world.population, "troupes": context.resource.available_troops(),
		"héros": context.resource.trained_heroes()}
	var accessible := {"population": "Habitants", "troupes": "Troupes disponibles", "héros": "Héros formés"}
	# Les cases sont de largeur égale, y compris avant le premier tri des conteneurs.
	var bar_width := context.size.x + frame.offset_right - frame.offset_left \
		- frame.get_theme_constant("margin_left") - frame.get_theme_constant("margin_right")
	for id in _counter_values:
		var button: Button = _counter_buttons[id]
		var stock: Ui.Motion.RollingCounter = _counter_values[id]
		var amount: float = summary[id] if summary.has(id) else game_world.resources[id]
		var exact := str(int(amount)) if summary.has(id) else context.resource.amount_text(id) as String
		var caption: String = accessible.get(id, button.text)
		var shown := exact
		var falling := false
		if id == "population":
			shown = Format.people_pair(game_world.population, game_world.housing_capacity())
			var width := button.size.x - 4.0
			if stock.text_width(shown) > width:
				shown = "%s/%s" % [context.resource.compact_amount(game_world.population).replace(" ", ""),
					context.resource.compact_amount(game_world.housing_capacity()).replace(" ", "")]
			exact = Format.population(game_world.population, game_world.housing_capacity())
		elif id == "troupes":
			# Armées de masse (P2) : « 1,2 k » dans la case, le nombre exact pour la lecture d’écran.
			shown = Format.troops(int(amount))
			exact = Format.grouped(int(amount))
		elif not summary.has(id):
			falling = context.resource.net[id] < 0.0
			_stock_alerts[id].visible = falling
			var cell_width := floorf(bar_width / button.get_parent().get_child_count())
			var room := cell_width - _points(16) - 3.0
			if stock.text_width(exact) > room:
				shown = context.resource.compact_amount(amount)
				if stock.text_width(shown) > room:
					shown = shown.replace(" ", "")
		button.accessibility_name = "%s, %s%s" % [caption, exact, ", réserve en baisse" if falling else ""]
		var delay := Ui.Motion.GAIN_COUNTER_DELAY if id in flown else 0.0
		stock.set_total(floori(amount + 0.000001), shown, delay, not changed_world)
	_counter_buttons["essences"].accessibility_name = "Essences, trois réserves"





func refresh_motion_preference() -> void:
	var enabled := Ui.Motion.has_movement()
	if enabled == _movement_enabled:
		return
	_movement_enabled = enabled
	if enabled:
		return
	cancel_drawer_gesture()
	Ui.Motion.cancel_gains(_gain_layer)
	_confirmed_gains.clear()


func refresh_live(passive := false) -> void:
	context.goals._sync_badge()
	if context._resource_open == "population":
		var ids = context.population._exploited_deposits().keys()
		ids.sort()
		if ids != context.population._population_deposit_ids:
			context.render(true)
			return
	if is_instance_valid(context.map.atlas):
		context.map.atlas.set_city_context(game_world.building_level("academie"), game_world.allegiance, context._ally_summary)
		context.map.atlas.sync(context.territory_map(), context.territory_seat(), context.map.selected_cell)
		context.map.atlas.sync_caravans(context.caravan.routes)
		context.map.atlas.sync_trade(context.trade.plan_overlay(), context.trade.now())
		var wars: Dictionary = context.campaigns.wars
		var camp := Strategy.pillagers(context.world)
		if camp.get("status") == "threat":
			# La bande des premières minutes porte la marque de combat des sièges sur sa case.
			wars = wars.merged({"pillards": {"attacked_tiles": [camp["tile"]]}})
		context.map.atlas.sync_wars(wars)
		context.map.atlas.sync_attrition(Territory.attrition_view(context.territory_map(),
			context.territory_seat(), game_world.now))
		context.map.sync_inspection()
	context.resource.update_rates()
	_sync_counters(passive)
	if _update_reserve.is_valid():
		_update_reserve.call()
	_sheet_feedback.visible = _uses_sheet_feedback() and not context._feedback.is_empty() \
		and (not on_paper or not context._remote_order_pending or context._resource_open == "population")
	if _sheet_feedback.visible:
		_sheet_feedback.text = "Envoi en cours" if on_paper and context._remote_order_pending else context._feedback
		if on_paper:
			Fiche.style_words(_sheet_feedback, "caption", Fiche.RED if context._order_failed else Fiche.GREEN)
		else:
			_sheet_feedback.remove_theme_font_override("font")
			_sheet_feedback.add_theme_font_size_override("font_size", 14)
			_sheet_feedback.add_theme_color_override("font_color", Ui.ALERT if context._order_failed else Ui.MOSS)
			Ui.single_line(_sheet_feedback)
	update_status()
	for update in context.live_updates:
		update.call()
	context.caravan.update_footer()
	context.caravan.update_time()
	context.campaigns.update_notices()
	_update_activity()


func update_status() -> void:
	_order_status.visible = context._order_failed and not context._feedback.is_empty() and (context._remote_play or session.state != "idle") \
		and not sheet.visible
	_order_status.text = context._feedback
	if context._remote_play or session.state != "idle":
		var caption := "Hors ligne"
		var color := Ui.ALERT
		match session.state:
			"connected":
				caption = "En ligne"
				color = Ui.MOSS
			"connecting", "retrying":
				caption = "Reconnexion…"
				color = Ui.GOLD
		if not session.last_received_time.is_empty():
			caption += " · " + session.last_received_time
		if not session.message.is_empty() and session.state != "retrying":
			caption += "\n" + session.message
		_status.text = caption
		_status.visible = true
		_status.add_theme_color_override("font_color", color)
	elif not context.demo_city:
		_status.visible = not context._save_ok or context.store.recovered or not session.message.is_empty()
		_status.text = session.message
		if _status.text.is_empty():
			_status.text = "Sauvegarde précédente récupérée" if context.store.recovered else "Sauvegarde locale indisponible"
		_status.add_theme_color_override("font_color", Ui.ALERT)


func territory_clock(title: String, due: int, parent: VBoxContainer = null) -> void:
	var text := Fiche.words("", "body", Fiche.GREEN) if on_paper else Ui.label("", 15, Ui.MOSS, false, true)
	if parent == null:
		parent = options
	parent.add_child(text)
	context.live_updates.append(func() -> void:
		text.text = title + " · " + Format.duration(due - game_world.now))


func countdown(parent: Container, title: String, end: int) -> void:
	var line := Fiche.words("", "caption", Fiche.GREEN) if _paper_body(parent) else Ui.label("", 14, Ui.MOSS, false, true)
	parent.add_child(line)
	context.live_updates.append(func() -> void:
		line.text = "%s · %s" % [title, Format.duration(end - game_world.now)])
