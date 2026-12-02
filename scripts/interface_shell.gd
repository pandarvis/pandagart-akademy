extends "res://scripts/screens/screen.gd"

const StrategyBackdrop = preload("res://scripts/strategy_backdrop.gd")
const Strategy = preload("res://scripts/strategy.gd")
const TechCatalog = preload("res://scripts/tech_catalog.gd")
const TABS := {"cité": "Cité", "territoires": "Territoires", "marché": "Marché", "expéditions": "Expéditions", "chronique": "Chronique"}
const Format = preload("res://scripts/ui_format.gd")
const SafeArea = preload("res://scripts/safe_area.gd")


var frame: MarginContainer
var _stage: Control
var _stage_view := ""
var sheet: Ui.Motion.DetailSheet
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
var _sheet_scroll_restore := -1
var _nav_cursor: Panel
var _nav_rail: PanelContainer
var _nav_background: Panel
var _nav_style: StyleBoxFlat
var _keyboard_inset := 0
var _nav_cursor_target := Rect2()
var _nav_slide: Tween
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
var _stock_labels: Dictionary = {}
var _stock_alerts: Dictionary = {}
var _resource_bar: PanelContainer
var _reserve_layer: Control
var _reserve_panel: PanelContainer
var _reserve_slide: Tween
var _reserve_id := ""
var _update_reserve: Callable
var _chronicle_badge: TextureRect
var _chronicle_seen: Array
var _chronicle_world_id := 0


func mount() -> void:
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
	for side in ["left", "top", "right", "bottom"]:
		frame.add_theme_constant_override("margin_" + side, 10)
	context.add_child(frame)
	var shell := Ui.stack(7)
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
	context.city.mount_next_step(shell)

	var clear_space := Control.new()
	clear_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clear_space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(clear_space)

	_build_activity(shell)

	sheet = Ui.Motion.DetailSheet.new()
	_legacy_frame = Ui.parchment(14, 12)
	_paper_frame = Ui.parchment(24, 21)
	sheet.mount(context, _legacy_frame)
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
	_paper_rule = Fiche.rule()
	_paper_rule.hide()
	sheet_content.add_child(_paper_rule)
	_register_style = Ui.box(Ui.SHEET, Color.TRANSPARENT, 8, 10, 6)
	_paper_register = StyleBoxEmpty.new()
	_register = Ui.panel(_register_style)
	sheet_content.add_child(_register)
	var register_content := Ui.stack(4)
	_register.add_child(register_content)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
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

	_nav_style = Ui.dock_surface(20, 5, 4)
	_nav_rail = Ui.panel(_nav_style)
	_nav_rail.name = "NavigationRail"
	shell.add_child(_nav_rail)
	_nav_rail.item_rect_changed.connect(_place_nav_background)
	frame.item_rect_changed.connect(_place_nav_background)
	frame.visibility_changed.connect(_place_nav_background)
	var nav_layers := Control.new()
	nav_layers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav_layers.custom_minimum_size.y = 68
	_nav_rail.add_child(nav_layers)

	_nav_cursor = Panel.new()
	_nav_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nav_cursor.add_theme_stylebox_override("panel", Ui.box(Ui.DOCK_SELECTED, Color.TRANSPARENT, 15))
	_nav_cursor.hide()
	nav_layers.add_child(_nav_cursor)

	var nav := Ui.row(2)
	nav.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav_layers.add_child(nav)
	nav.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	nav.resized.connect(func() -> void: _sync_nav_cursor.call_deferred())
	for id in TABS:
		var button := Ui.navigation_button(TABS[id], id)
		button.name = id
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nav.add_child(button)
		button.pressed.connect(context.navigate.bind(id))
		_tab_buttons[id] = button
		if id == "chronique":
			_chronicle_badge = Ui.texture_icon(Ui.NOTIFICATION, 23)
			_chronicle_badge.name = "NouvelleChronique"
			button.add_child(_chronicle_badge)
			_chronicle_badge.offset_left = 4
			_chronicle_badge.offset_right = 27
			_chronicle_badge.offset_top = 3
			_chronicle_badge.offset_bottom = 26
			_chronicle_badge.hide()
	context.settlement.mount()


func _build_resource_bar(parent: Container) -> void:
	_resource_bar = Ui.panel(Ui.dock_surface(15, 5, 2))
	_resource_bar.name = "ResourceBar"
	parent.add_child(_resource_bar)
	var line := Ui.row(5)
	_resource_bar.add_child(line)
	_add_resource_counter(line, "population")
	var strip := ScrollContainer.new()
	strip.name = "DefilementRessources"
	strip.accessibility_name = "Réserves"
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip.scroll_deadzone = 8
	strip.follow_focus = true
	strip.add_theme_constant_override("scrollbar_v_separation", 0)
	line.add_child(strip)
	var indicator := strip.get_h_scroll_bar()
	var track := Ui.box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 0, 1)
	var thumb := Ui.box(Ui.EDGE, Color.TRANSPARENT, 1, 0, 1)
	indicator.add_theme_stylebox_override("scroll", track)
	indicator.add_theme_stylebox_override("scroll_focus", track)
	for style in ["grabber", "grabber_highlight", "grabber_pressed"]:
		indicator.add_theme_stylebox_override(style, thumb)
	var counters := Ui.row(2)
	counters.mouse_filter = Control.MOUSE_FILTER_PASS
	strip.add_child(counters)
	for id in ["vivres", "bois", "herbes", "cristaux", "pierre", "ecus", "fer"]:
		_add_resource_counter(counters, id)
	for id in TechCatalog.ESSENCES:
		_add_resource_counter(counters, id)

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


func _add_resource_counter(parent: HBoxContainer, id: String) -> void:
	var resource := Ui.button("Population" if id == "population" else game_world.resource_name(id))
	resource.clip_text = true
	resource.clip_contents = true
	resource.custom_minimum_size = Vector2(48, 44)
	if id != "population":
		resource.mouse_filter = Control.MOUSE_FILTER_PASS
	for state in Ui.BUTTON_TEXT_STATES:
		resource.add_theme_color_override(state, Color.TRANSPARENT)
	parent.add_child(resource)
	resource.pressed.connect(context._select_resource.bind(id))
	var face := Ui.row(4)
	face.alignment = BoxContainer.ALIGNMENT_CENTER
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resource.add_child(face)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var emblem := Ui.texture_icon(Ui.RESOURCE_EMBLEMS[id], 22)
	emblem.name = "ResourceEmblem"
	face.add_child(emblem)
	var stock := Ui.label("", 14)
	stock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	face.add_child(stock)
	_stock_labels[id] = stock
	_stock_buttons[id] = resource
	face.minimum_size_changed.connect(func() -> void:
		resource.custom_minimum_size.x = maxf(48.0, face.get_combined_minimum_size().x + 12.0))
	if id != "population":
		var alert := Panel.new()
		alert.name = "AlerteReserve"
		alert.mouse_filter = Control.MOUSE_FILTER_IGNORE
		alert.add_theme_stylebox_override("panel", Ui.box(Ui.ALERT, Ui.DOCK, 5, 0, 0, 1))
		emblem.add_child(alert)
		alert.position = Vector2(15, 0)
		alert.size = Vector2(8, 8)
		alert.hide()
		_stock_alerts[id] = alert


func select_reserve(id: String, toggle := true) -> void:
	if not _stock_alerts.has(id) or not frame.visible:
		return
	if _reserve_id == id:
		if toggle:
			close_reserve()
		return
	var was_open := _reserve_layer.visible
	context.audio.sheet_changed(_reserve_id, id)
	_reserve_id = id
	for child in _reserve_panel.get_children():
		_reserve_panel.remove_child(child)
		child.queue_free()
	_place_reserve_panel()
	_update_reserve = context.resource.build_detail(_reserve_panel, id, close_reserve)
	context.resource.update_rates()
	_update_reserve.call()
	_fit_reserve_panel()
	_reserve_layer.show()
	_sync_stock_buttons()
	if not was_open and Ui.Motion.has_movement():
		_reserve_panel.position.y = -24.0
		_reserve_slide = context.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_reserve_slide.tween_property(_reserve_panel, "position:y", 4.0, 0.18)
	elif not was_open:
		_reserve_panel.position.y = 4.0


func close_reserve() -> bool:
	if _reserve_id.is_empty():
		return false
	context.audio.sheet_changed(_reserve_id, "")
	_reserve_id = ""
	_reserve_layer.hide()
	_update_reserve = Callable()
	if _reserve_slide != null:
		_reserve_slide.kill()
		_reserve_slide = null
	_sync_stock_buttons()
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
	_reserve_panel.size.x = minf(340.0, bar.size.x)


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
		"territoires": return "caravane" if context.caravan.opened else ("vallée" if context.valley_screen.opened else context.map.selected_cell)
		"marché": return context.view + "/" + context.market.market_city
		"expéditions": return context.view + "/" + context.expedition.selected_expedition
	return context.view


func _place_nav_background() -> void:
	_nav_background.visible = frame.visible and context.safe_insets.w > 0 and _keyboard_inset <= context.safe_insets.w
	_nav_style.draw_center = not _nav_background.visible
	_nav_style.shadow_size = 0 if _nav_background.visible else 8
	_nav_background.offset_top = _nav_rail.get_global_rect().position.y - context.get_global_rect().end.y


func fit_safe_area() -> void:
	var insets: Vector4i = context.safe_insets
	insets.w = maxi(insets.w, _keyboard_inset)
	SafeArea.apply(frame, insets)
	_place_nav_background()
	_place_reserve_panel()
	queue_sheet_fit()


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
	var scroll_height := scroll.get_combined_minimum_size().y
	var sheet_height := sheet.surface.get_combined_minimum_size().y
	var fixed_sheet := sheet_height - scroll_height
	var outside := frame.get_combined_minimum_size().y - sheet_height
	var usable := context.size.y + frame.offset_bottom - frame.offset_top
	var limit := sheet_ceiling if on_paper else minf(sheet_ceiling, usable * 0.63) + fixed_sheet
	var available := maxf(0.0, floorf(minf(usable - outside, limit) - fixed_sheet))
	scroll.custom_minimum_size.y = minf(available, options.get_combined_minimum_size().y + (0.0 if on_paper else 6.0))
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


func update_stage() -> void:
	if _stage_view == context.view and is_instance_valid(context.city.stage):
		context.city.sync_stage()
		return
	if _stage_view == context.view and is_instance_valid(context.map.atlas):
		return
	context.city.remember_camera()
	context.map.remember_camera()
	for layer in _stage.get_children():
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
	map.expeditions = context.view == "expéditions"
	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(map)
	if context.campaigns.opened:
		return
	if context.view == "chronique":
		var paper := ColorRect.new()
		paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		paper.color = Color("#13263270")
		paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stage.add_child(paper)
		return

	_add_marker(map, "pandagart", context.capital_name(), false, Callable())
	if context.view == "expéditions":
		_add_marker(map, "foret", "Les Lanternes", context.expedition.selected_expedition == "foret", context.expedition.select_expedition.bind("foret"))
		_add_marker(map, "tour", "Tour du Voile", context.expedition.selected_expedition == "tour", context.expedition.select_expedition.bind("tour"))
	map.update_layout()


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
	sheet_close = _paper_close if paper else _legacy_close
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
				hint.text = "Gardez ces matériaux pour la futaie et la serre."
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
	if category == "construction":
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
	var animate_tabs := _nav_cursor.visible and Ui.Motion.has_movement()
	for id in _tab_buttons:
		var button: Ui.Motion.NavigationButton = _tab_buttons[id]
		button.set_current(id == context.view, animate_tabs)
	_sync_stock_buttons()
	_sync_nav_cursor.call_deferred()
	context.map.sync_header()


func _sync_stock_buttons() -> void:
	var idle_counter := Ui.box(Color.TRANSPARENT, Color.TRANSPARENT, 13, 4, 0)
	var selected_counter := Ui.box(Ui.DOCK_SELECTED, Color.TRANSPARENT, 13, 4, 0)
	for id in _stock_buttons:
		var counter: Button = _stock_buttons[id]
		var selected_counter_now: bool = id == _reserve_id or id == context._resource_open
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
	if _nav_slide != null:
		_nav_slide.kill()
	if not _nav_cursor.visible or not Ui.Motion.has_movement():
		_nav_cursor.position = rect.position
		_nav_cursor.size = rect.size
		_nav_cursor.show()
		return
	_nav_slide = context.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_nav_slide.tween_property(_nav_cursor, "position", rect.position, 0.25)
	_nav_slide.tween_property(_nav_cursor, "size", rect.size, 0.25)


func _next_activity() -> Dictionary:
	var jobs: Array[Dictionary] = []
	for category in game_world.jobs:
		var job: Dictionary = game_world.jobs[category].duplicate()
		job["category"] = category
		jobs.append(job)
	for training in game_world.strategy_data["training"]:
		jobs.append({"category": training["kind"], "id": training["id"],
			"start": training["started_at"], "end": training["due_at"]})
	for trip in game_world.strategy_data["shipments"]:
		jobs.append({"category": "caravane", "id": trip["city"], "start": trip["started_at"], "end": trip["due_at"]})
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
		"caravane":
			context.market.market_city = job["id"]
			context.navigate("marché")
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
	if job.is_empty():
		_activity_title.text = context._latest_completion
		_activity_time.text = ""
		_activity_icon.texture = Ui.image("check")
		_activity_progress.hide()
		_activity_open.text = "Voir"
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
		"caravane": "Caravane", "hero": "Formation du héros", "unit": "Recrutement"}
	var symbols := {"construction": "hammer", "formation": "academie", "expédition": "expéditions",
		"caravane": "marché", "hero": "academie", "unit": "cité", "territoires": "territoires"}
	_activity_title.text = game_world.construction_name(job["id"]) if category == "construction" else job.get("title", titles.get(category, ""))
	if int(job["count"]) > 1:
		_activity_title.text += " · +%s" % (int(job["count"]) - 1)
	_activity_time.text = Format.duration(int(job["end"]) - game_world.now)
	_activity_icon.texture = Ui.image(symbols[category])
	_activity_progress.show()
	_activity_progress.max_value = maxi(1, int(job["end"]) - int(job["start"]))
	_activity_progress.value = int(game_world.now) - int(job["start"])
	_activity_open.text = "Suivre"


func refresh_live() -> void:
	_update_chronicle_badge()
	if context._resource_open == "population":
		var ids = context.population._exploited_deposits().keys()
		ids.sort()
		if ids != context.population._population_deposit_ids:
			context.render(true)
			return
	if is_instance_valid(context.map.atlas):
		context.map.atlas.sync(context.territory_map(), context.territory_seat(), context.map.selected_cell)
		context.map.atlas.sync_caravans(context.caravan.routes)
		context.map.atlas.sync_wars(context.campaigns.wars)
	context.resource.update_rates()
	for id in _stock_labels:
		if id == "population":
			_stock_labels[id].text = "%d/%d" % [game_world.population, game_world.housing_capacity()]
			_stock_buttons[id].accessibility_name = "Population, " + Format.population(game_world.population, game_world.housing_capacity())
			continue
		var amount: float = game_world.resources[id]
		var rate: float = context.resource.net[id]
		if TechCatalog.ESSENCES.has(id):
			_stock_buttons[id].visible = amount > 0.0 or rate != 0.0 or _reserve_id == id
		var stock: String = context.resource.amount_text(id)
		_stock_labels[id].text = stock
		_stock_alerts[id].visible = rate < 0.0
		_stock_buttons[id].accessibility_name = "%s, %s%s" % [
			_stock_buttons[id].text, stock, ", réserve en baisse" if rate < 0.0 else ""]
	if _update_reserve.is_valid():
		_update_reserve.call()
	context.city.update_next_step(context.resource.net["vivres"])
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


func _update_chronicle_badge() -> void:
	var entries := game_world.chronicle
	var renames: Array = context.chronicle.valley_renames
	var latest := [entries.front() if not entries.is_empty() else {}, renames.front() if not renames.is_empty() else {}]
	var source := game_world.get_instance_id()
	var reading: bool = context.view == "chronique" and context._resource_open.is_empty() and context.goals._page.is_empty()
	if source != _chronicle_world_id or reading:
		_chronicle_world_id = source
		_chronicle_seen = latest
	_chronicle_badge.visible = not reading and latest != _chronicle_seen
	context.goals._sync_badge()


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
