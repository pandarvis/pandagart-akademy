extends "res://scripts/screens/screen.gd"

const HexAtlas = preload("res://scripts/hex_atlas.gd")
const Influence = preload("res://scripts/territory_influence.gd")


var selected_cell := ""
var cell_only := false
var atlas: HexAtlas
var _atlas_bar: VBoxContainer
var _atlas_valley: Button
var _atlas_legend: PanelContainer
var _own_legend: Label
var _other_legend: Label
var _filters_bar: HBoxContainer
var _filter_toggles: Array[Button] = []
var _filters: Array[bool] = [false, false, false]
var _scale: Button
var _places: MenuButton
var _destinations: Array[String] = []
var _legend_separator: Label
var _own_mark: ColorRect
var _other_mark: ColorRect
var _other_row: HBoxContainer
var _inspection: Control
var _before_detail := Vector3.ZERO
var _return_focus: WeakRef
var _camera_flight: Tween
var _shown_cell := ""
var _closing := false
var _map_sheet_body: Control
var _influence_label: Label
var camera_state := Vector3.ZERO


func _choose_faction(id: String) -> void:
	var kingdoms: Dictionary = context.territory_map()["kingdoms"]
	for cell in kingdoms:
		if kingdoms[cell]["id"] == id:
			select_cell(cell)
			return


func _remember_origin() -> void:
	if _before_detail.z > 0.0 or not is_instance_valid(atlas):
		return
	_before_detail = atlas.camera_state()
	var caller := context.get_viewport().gui_get_focus_owner() as Control
	if caller == null:
		caller = atlas
	_return_focus = weakref(caller)
	context.shell.remember_sheet_caller(caller)


func select_cell(id: String) -> void:
	if context.valley_screen.opened or context.caravan.opened or not context.campaigns.order_action.is_empty():
		return
	_remember_origin()
	if selected_cell != id:
		context.tile.reset_choices()
	selected_cell = id
	cell_only = false
	context._feedback = ""
	context.render(false)


func focus_cell_details(id: String) -> void:
	context._resource_open = ""
	context.caravan.opened = false
	context.campaigns.clear_view()
	context.valley_screen.opened = false
	_remember_origin()
	if selected_cell != id:
		context.tile.reset_choices()
	selected_cell = id
	cell_only = true
	context._feedback = ""
	if context.view == "territoires":
		context.render(false)
	else:
		context.navigate("territoires")



func refresh() -> void:
	_map_sheet_body = context.shell.options
	if context.caravan.opened:
		context.caravan.refresh()
		return
	if context.valley_screen.opened:
		context.valley_screen.refresh()
		return
	var id := selected_cell
	context.tile.refresh(id)


func territory_changed(atlas: Dictionary) -> bool:
	for key in ["tiles", "kingdoms", "bot_tiles"]:
		if context._remote_territory.get(key) != atlas.get(key):
			return true
	var cities: Dictionary = atlas["cities"]
	var previous_cities: Dictionary = context._remote_territory.get("cities", {})
	if cities.size() != previous_cities.size():
		return true
	for id in cities:
		var former: Dictionary = previous_cities.get(id, {})
		for key in ["name", "seat", "population", "specialty"]:
			if former.get(key) != cities[id].get(key):
				return true
	for seat in atlas["seats"]:
		var player: Dictionary = atlas["seats"][seat]
		var previous: Dictionary = context._remote_territory.get("seats", {}).get(seat, {})
		if previous.is_empty():
			return true
		for key in ["capital", "work", "supplies", "surveyed"]:
			if previous.get(key) != player.get(key):
				return true
		if previous["research"].is_empty() != player["research"].is_empty() or previous["claims"].size() != player["claims"].size():
			return true
		for city in player["claims"]:
			if player["claims"][city]["tile"] != previous["claims"].get(city, {}).get("tile"):
				return true
	# Food and progress values update the open sheet in place during each refresh.
	return false


func mount_stage(parent: Control) -> void:
	var surface: Control = context.shell.sheet.surface
	if not surface.visibility_changed.is_connected(_release_closed_sheet):
		surface.visibility_changed.connect(_release_closed_sheet)
	var settlement: Control = context.settlement._settlement_view
	if not settlement.visibility_changed.is_connected(_release_closed_settlement):
		settlement.visibility_changed.connect(_release_closed_settlement)
	atlas = HexAtlas.new()
	atlas.safe_insets = context.safe_insets
	atlas.set_city_context(game_world.building_level("academie"), game_world.allegiance, context._ally_summary)
	atlas.sync(context.territory_map(), context.territory_seat(), selected_cell)
	atlas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	atlas.location_selected.connect(select_cell)
	parent.add_child(atlas)
	atlas.restore_camera(camera_state)
	atlas.set_filters(_filters[0], _filters[1], _filters[2])
	atlas.map_view_changed.connect(_sync_scale)
	atlas.focus_mode = Control.FOCUS_ALL
	atlas.accessibility_name = "Carte des territoires"
	atlas.resized.connect(_queue_occlusion)
	_queue_occlusion()


func _release_closed_sheet() -> void:
	var shell = context.shell
	# Wait for the outgoing animation to hide its surface.
	if shell.sheet.surface.visible or shell.sheet.visible or not is_instance_valid(_map_sheet_body):
		return
	if shell.options == _map_sheet_body:
		shell.options = null
		shell.scroll.remove_child(_map_sheet_body)
		_map_sheet_body.queue_free()
	_map_sheet_body = null


func _release_closed_settlement() -> void:
	var settlement = context.settlement
	if settlement.is_open() or not is_instance_valid(settlement._settlement_body):
		return
	var body: Control = settlement._settlement_body
	settlement._settlement_body = null
	settlement._settlement_scroll.remove_child(body)
	body.queue_free()


func remember_camera() -> void:
	if is_instance_valid(atlas):
		camera_state = _before_detail if _before_detail.z > 0.0 else atlas.camera_state()
	_release_inspection()


func _release_inspection() -> void:
	if _camera_flight != null:
		_camera_flight.kill()
		_camera_flight = null
	if is_instance_valid(_inspection):
		_inspection.hide_cell()
		_inspection.get_parent().remove_child(_inspection)
		_inspection.queue_free()
	_inspection = null
	_before_detail = Vector3.ZERO
	_return_focus = null
	_shown_cell = ""
	_closing = false


func sync_inspection() -> void:
	if not is_instance_valid(atlas):
		return
	var visible_detail: bool = not selected_cell.is_empty() and not context.caravan.opened and not context.valley_screen.opened and context._resource_open.is_empty() and context.campaigns.order_action.is_empty()
	if not visible_detail:
		if _before_detail.z > 0.0:
			if _camera_flight != null:
				_camera_flight.kill()
			atlas.restore_camera(_before_detail)
			_before_detail = Vector3.ZERO
		if is_instance_valid(_inspection) and not _closing:
			_closing = true
			_inspection.close_cell(_finish_inspection)
		return
	_remember_origin()
	var slot: Control = context.settlement.diorama_slot if context.settlement.is_open() else context.shell.stage_space
	if not is_instance_valid(_inspection):
		_inspection = preload("res://scripts/tile_diorama.gd").new()
		slot.add_child(_inspection)
		_inspection.dismissed.connect(context.dismiss_details)
	elif _inspection.get_parent() != slot:
		_inspection.reparent(slot, false)
	_inspection.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if selected_cell != _shown_cell or _closing:
		_closing = false
		_shown_cell = selected_cell
		var previous := atlas.camera_state()
		atlas.focus_cell(selected_cell, Vector2(0.5, 0.42))
		var goal := atlas.camera_state()
		if _camera_flight != null:
			_camera_flight.kill()
		if Ui.Motion.has_movement() and not context.settlement.is_open():
			atlas.restore_camera(previous)
			_camera_flight = atlas.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			_camera_flight.tween_method(atlas.restore_camera, previous, goal, 0.24)
	_inspection.show_cell(context, selected_cell)


func _finish_inspection() -> void:
	if not _closing:
		return
	var caller = _return_focus.get_ref() if _return_focus != null else null
	_release_inspection()
	if is_instance_valid(caller) and caller is Control and caller.is_visible_in_tree() and caller.focus_mode != Control.FOCUS_NONE:
		caller.grab_focus()
	elif is_instance_valid(atlas) and atlas.is_visible_in_tree():
		atlas.grab_focus()


func _map_button(caption: String) -> Button:
	var button := Ui.button(caption)
	button.custom_minimum_size = Vector2(44, 44)
	button.add_theme_font_size_override("font_size", 14)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return button


func mount_header(shell: VBoxContainer) -> void:
	_atlas_bar = Ui.stack(4)
	_atlas_bar.hide()
	shell.add_child(_atlas_bar)
	var row := Ui.row(5)
	_atlas_bar.add_child(row)
	var plate := Ui.panel(Ui.box(Color("#213a3aec"), Color("#8d907b"), 7, 9, 3, 1))
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(plate)
	var heading := Ui.stack(0)
	plate.add_child(heading)
	var title := Ui.label("Val des Brumes", 22, Ui.GOLD, true)
	title.add_theme_font_override("font", Fiche.face("title"))
	heading.add_child(title)
	_influence_label = Ui.label("", 12, Ui.MUTED)
	_influence_label.name = "CapaciteInfluence"
	_influence_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.add_child(_influence_label)
	_atlas_valley = _map_button("Jouer à deux")
	# Visible hors web (iPhone) : la rangée réduit le titre, dont l’influence se termine par « … », pas l’entrée.
	_atlas_valley.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_atlas_valley.visible = not context.demo_city and not OS.has_feature("web")
	_atlas_valley.pressed.connect(context.valley_screen.open)
	row.add_child(_atlas_valley)
	_places = MenuButton.new()
	_places.text = "Lieux"
	_places.custom_minimum_size = Vector2(56,44)
	_places.accessibility_name = "Lieux et aide de la carte"
	_places.about_to_popup.connect(_list_places)
	_places.get_popup().id_pressed.connect(_choose_place)
	row.add_child(_places)
	_filters_bar = Ui.row(4)
	_atlas_bar.add_child(_filters_bar)
	for caption: String in ["Gisements", "Armées", "Commerce"]:
		var toggle := _map_button(caption)
		toggle.toggle_mode = true
		toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		toggle.toggled.connect(_set_filter.bind(_filter_toggles.size()))
		_filter_toggles.append(toggle)
		_filters_bar.add_child(toggle)


func mount_legend(shell: VBoxContainer) -> void:
	_atlas_legend = Ui.panel(Ui.box(Ui.HUD, Ui.EDGE, 7, 7, 1))
	_atlas_legend.hide()
	shell.add_child(_atlas_legend)
	var legend := Ui.row(5)
	_atlas_legend.add_child(legend)
	var keys := Ui.stack(0)
	keys.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legend.add_child(keys)
	var mine := Ui.row(5)
	keys.add_child(mine)
	_own_mark = ColorRect.new()
	_own_mark.custom_minimum_size = Vector2(8, 8)
	_own_mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mine.add_child(_own_mark)
	_own_legend = Ui.label("Mes terres", 13, Ui.TEXT)
	mine.add_child(_own_legend)
	_other_row = Ui.row(5)
	keys.add_child(_other_row)
	_other_mark = ColorRect.new()
	_other_mark.custom_minimum_size = Vector2(8, 8)
	_other_mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_other_row.add_child(_other_mark)
	_other_legend = Ui.label("", 13, Ui.TEXT)
	_other_legend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_other_legend.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_other_row.add_child(_other_legend)
	_legend_separator = Ui.label("Cités du jeu", 12, Color("#e0c3d4"))
	legend.add_child(_legend_separator)
	_scale = _map_button("Vue entière")
	_scale.custom_minimum_size.x = 116
	_scale.pressed.connect(_cycle_scale)
	legend.add_child(_scale)
	context.shell.stage_space.item_rect_changed.connect(_queue_occlusion)


func _queue_occlusion() -> void:
	call_deferred("_sync_occlusion")


func _sync_occlusion() -> void:
	if not is_instance_valid(atlas) or not atlas.is_inside_tree() or not is_instance_valid(context.shell.stage_space):
		return
	var free_space: Rect2 = context.shell.stage_space.get_global_rect()
	var atlas_rect := atlas.get_global_rect()
	if free_space.size.y < 1:
		return
	var top := clampf(free_space.position.y - atlas_rect.position.y, 0, atlas.size.y)
	var bottom := clampf(free_space.end.y - atlas_rect.position.y, top, atlas.size.y)
	var reserved: Array[Rect2] = [Rect2(0, 0, atlas.size.x, top), Rect2(0, bottom, atlas.size.x, atlas.size.y-bottom)]
	atlas.set_ui_occlusion(reserved)


func _set_filter(enabled: bool, index: int) -> void:
	_filters[index] = enabled
	if is_instance_valid(atlas):
		atlas.set_filters(_filters[0], _filters[1], _filters[2])


func _cycle_scale() -> void:
	match atlas.zoom_band():
		"vallee": atlas.show_region()
		"region": atlas.show_local()
		_: atlas.show_overview()


func _sync_scale() -> void:
	if not is_instance_valid(_scale) or not is_instance_valid(atlas):
		return
	var band: String = atlas.zoom_band()
	_scale.text = "Région" if band == "vallee" else ("Vue entière" if band == "local" else "Vue locale")
	_scale.accessibility_name = "Afficher " + _scale.text.to_lower()
	var count := atlas.secondary_count()
	if _filters.has(true):
		_legend_separator.text = "%d repère%s" % [count, "s" if count != 1 else ""]
		_legend_separator.accessibility_name = "%d repères visibles avec les filtres choisis" % count
	else:
		_legend_separator.text = "Cités du jeu"
		_legend_separator.accessibility_name = "Royaumes de la vallée"


func _list_places() -> void:
	var menu := _places.get_popup()
	menu.clear()
	_destinations.clear()
	menu.add_item("Revenir à ma capitale", 0)
	menu.add_item("Aide de la carte", 1)
	menu.add_separator()
	var territory: Dictionary = context.territory_map()
	for group in ["cities", "kingdoms"]:
		for cell: String in territory[group]:
			_destinations.append(cell)
			menu.add_item(str(territory[group][cell]["name"]), _destinations.size()+1)


func _choose_place(index: int) -> void:
	if index == 0:
		atlas.show_region()
	elif index == 1:
		context.tutorial.open_help("map")
	elif index - 2 < _destinations.size() and index >= 2:
		_places.grab_focus()
		select_cell(_destinations[index-2])


## Capacité d'influence du siège : cases tenues hors cœurs de ville / capacité.
func influence_summary() -> Dictionary:
	var world: World = game_world
	return Influence.report(context.territory_map(), context.territory_seat(), world.population,
		world.building_level("academie"))


func sync_influence() -> void:
	var summary := influence_summary()
	_influence_label.text = Influence.label(summary)
	var over: int = summary["excess"]
	if over > 0:
		_influence_label.text += " · %d case%s instable%s" % [over, "s" if over > 1 else "", "s" if over > 1 else ""]
	_influence_label.add_theme_color_override("font_color", Ui.ALERT if over > 0 else Ui.MUTED)
	_influence_label.tooltip_text = "Une case pour 2 habitants, plus 2 par niveau de l’Académie. Le cœur de chaque ville est gratuit."


func sync_header() -> void:
	_atlas_bar.visible = context.view == "territoires"
	_atlas_valley.text = "Votre vallée" if context._remote_play else "Jouer à deux"
	if _atlas_bar.visible:
		sync_influence()
		_queue_occlusion()
	var browsing: bool = _atlas_bar.visible and selected_cell.is_empty() and not context.valley_screen.opened and not context.caravan.opened and context._resource_open.is_empty() and context.campaigns.order_action.is_empty()
	_filters_bar.visible = browsing
	_atlas_legend.visible = browsing
	if not browsing:
		return
	var territory: Dictionary = context.territory_map()
	var mine: String = context.territory_seat()
	var other := str(3 - int(mine))
	_own_mark.color = HexAtlas.SEAT_TINTS[mine]
	_other_row.visible = territory["seats"].has(other)
	if _other_row.visible:
		var capital: String = territory["seats"][other]["capital"]
		var owner_name := str(territory["cities"].get(capital, {}).get("name", capital))
		_other_legend.text = "La cité de " + owner_name
		_other_legend.tooltip_text = _other_legend.text
		_other_mark.color = HexAtlas.SEAT_TINTS[other]
	_sync_scale()
