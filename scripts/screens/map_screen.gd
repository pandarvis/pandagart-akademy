extends "res://scripts/screens/screen.gd"

const HexAtlas = preload("res://scripts/hex_atlas.gd")
const Influence = preload("res://scripts/territory_influence.gd")


var selected_cell := ""
var cell_only := false
var atlas: HexAtlas
var _atlas_bar: HBoxContainer
var _atlas_valley: Button
var _atlas_legend: PanelContainer
var _own_legend: Label
var _ally_legend: Label
var _map_sheet_body: Control
var _influence_label: Label
var camera_state := Vector3.ZERO


func _choose_faction(id: String) -> void:
	var kingdoms: Dictionary = context.territory_map()["kingdoms"]
	for cell in kingdoms:
		if kingdoms[cell]["id"] == id:
			select_cell(cell)
			return


func select_cell(id: String) -> void:
	if context.valley_screen.opened or context.caravan.opened or not context.campaigns.order_action.is_empty():
		return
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
	if selected_cell != id:
		context.tile.reset_choices()
	selected_cell = id
	cell_only = true
	context._feedback = ""
	if context.view == "territoires":
		context.render(false)
	else:
		context.navigate("territoires")
	if not id.is_empty():
		atlas.focus_cell(id, Vector2(0.50, 0.30))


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
	var previous_cities: Dictionary = context._remote_territory["cities"]
	if cities.size() != previous_cities.size():
		return true
	for id in cities:
		var former: Dictionary = previous_cities.get(id, {})
		for key in ["name", "seat", "population", "specialty"]:
			if former.get(key) != cities[id].get(key):
				return true
	for seat in atlas["seats"]:
		var player: Dictionary = atlas["seats"][seat]
		var previous: Dictionary = context._remote_territory["seats"][seat]
		for key in ["capital", "work", "supplies", "surveyed"]:
			if previous[key] != player[key]:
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
	atlas.sync(context.territory_map(), context.territory_seat(), selected_cell)
	atlas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	atlas.location_selected.connect(select_cell)
	parent.add_child(atlas)
	atlas.restore_camera(camera_state)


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
		camera_state = atlas.camera_state()


func mount_header(shell: VBoxContainer) -> void:
	_atlas_bar = Ui.row(8)
	_atlas_bar.hide()
	shell.add_child(_atlas_bar)
	var heading := VBoxContainer.new()
	heading.add_theme_constant_override("separation", 0)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var legend_plate := Ui.panel(Ui.box(Color("#263e3ded"), Color("#9e8766"), 5, 9, 3, 1))
	legend_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend_plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_atlas_bar.add_child(legend_plate)
	legend_plate.add_child(heading)
	var atlas_title := Ui.label("Carte du monde", 25, Ui.TEXT, true)
	atlas_title.add_theme_font_override("font", Fiche.face("title"))
	atlas_title.add_theme_color_override("font_color", Color("#f0dbad"))
	atlas_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_child(atlas_title)
	_influence_label = Ui.label("", 14, Ui.MUTED)
	_influence_label.name = "CapaciteInfluence"
	_influence_label.add_theme_constant_override("outline_size", 5)
	_influence_label.add_theme_color_override("font_outline_color", Color("#122025e6"))
	heading.add_child(_influence_label)
	_atlas_valley = Ui.button("Jouer à deux", false, "territoires")
	_atlas_valley.visible = not context.demo_city and not OS.has_feature("web")
	_atlas_valley.pressed.connect(context.valley_screen.open)
	_atlas_bar.add_child(_atlas_valley)
	_atlas_legend = Ui.panel(Ui.box(Ui.HUD, Ui.EDGE, 8, 8, 4))
	_atlas_legend.hide()
	shell.add_child(_atlas_legend)
	var legend := Ui.row(8)
	legend.alignment = BoxContainer.ALIGNMENT_CENTER
	_atlas_legend.add_child(legend)
	_own_legend = Ui.label("Mes terres", 13)
	_ally_legend = Ui.label("Terres de l’alliée", 13)
	legend.add_child(_own_legend)
	legend.add_child(Ui.label("·", 13, Ui.MUTED))
	legend.add_child(_ally_legend)
	legend.add_child(Ui.label("·", 13, Ui.MUTED))
	legend.add_child(Ui.label("Cités du jeu", 13, HexAtlas.KINGDOM_TINT))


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
	_atlas_legend.visible = _atlas_bar.visible and context._remote_play
	if _atlas_legend.visible:
		_own_legend.add_theme_color_override("font_color", HexAtlas.SEAT_TINTS[context.territory_seat()])
		_ally_legend.add_theme_color_override("font_color", HexAtlas.SEAT_TINTS[str(3 - context._valley_seat)])
