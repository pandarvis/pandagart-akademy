extends "res://scripts/screens/screen.gd"

const CityStage = preload("res://scripts/city_stage.gd")
const CityDemo = preload("res://scripts/city_demo.gd")
const BUILDING_ICONS := {"futaie": "bois", "serre": "herbes", "atelier": "atelier", "academie": "academie"}
const Format = preload("res://scripts/ui_format.gd")
const NextStep = preload("res://scripts/next_step.gd")
const TechCatalog = preload("res://scripts/tech_catalog.gd")
const SCREENS := {"technologies": "Recherches", "forge": "Forge", "armurerie": "Armurerie"}


var selected_site := "futaie"
var academy_mode := "bâtiment"
var inspecting := false
var stage: CityStage
var camera_offset := Vector3.ZERO
var camera_zoom := CityStage.DEFAULT_ZOOM
var _next_step_card: PanelContainer
var _next_step_text: Label
var _next_step_button: Button
var _next_step := {}


func mount_next_step(parent: Container) -> void:
	_next_step_card = Ui.panel(Ui.box(Ui.HUD, Ui.EDGE, 12, 10, 7))
	_next_step_card.name = "ProchaineEtape"
	_next_step_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next_step_card.hide()
	parent.add_child(_next_step_card)
	var row := Ui.row(8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next_step_card.add_child(row)
	var copy := Ui.stack(2)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(copy)
	copy.add_child(Ui.label("Prochaine étape", 18, Ui.GOLD, true))
	_next_step_text = Ui.label("", 14, Ui.TEXT, false, true)
	copy.add_child(_next_step_text)
	_next_step_button = Ui.button("")
	_next_step_button.custom_minimum_size.y = 48
	_next_step_button.add_theme_font_size_override("font_size", 13)
	_next_step_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_next_step_button.pressed.connect(_open_next_step)
	row.add_child(_next_step_button)


func update_next_step(food_balance: float) -> void:
	var phase: String = context.tutorial.state.get("phase", "")
	var tutorial_active: bool = phase in ["welcome", "guided"] or (phase == "valley_later" and context._remote_play)
	if context.view != "cité" or context.shell.sheet.visible or tutorial_active:
		_next_step_card.hide()
		return
	var advice := NextStep.recommend(game_world, Territory.seat_view(context.territory_map(), context.territory_seat(), false),
		tutorial_active, food_balance, game_world.worker_assignments())
	_next_step_card.visible = not advice.is_empty()
	if advice != _next_step and not advice.is_empty():
		_next_step_text.text = advice["text"]
		_next_step_button.text = advice["button"]
		_next_step_text.add_theme_color_override("font_color", Ui.ALERT if advice["action"] == "population" else Ui.TEXT)
	_next_step = advice


func _open_next_step() -> void:
	var target: String = _next_step.get("target", "")
	match _next_step.get("action", ""):
		"population":
			context._select_resource("population")
		"upgrade":
			visit_site(target)
		"research":
			context.research._branch = TechCatalog.TECHNOLOGIES[target]["branch"]
			visit_site("academie", "technologies")
			context.research._open_prerequisite(target)
		"survey":
			visit_site("academie", "recherche")
		"expedition":
			context.expedition.selected_expedition = target
			context.navigate("expéditions")
		"claim":
			context.map.focus_cell_details(target)


func sync_stage() -> void:
	stage.selected = selected_site if inspecting else ""
	stage.lots = game_world.lots
	stage.levels = game_world.levels
	stage.lot_requirements = World.LOT_REQUIREMENTS
	var access := {}
	for site in World.LOTS:
		access[site] = game_world.lot_unlocked(site)
	stage.lot_access = access
	stage.mages = game_world.mages
	stage.active_site = ""
	if game_world.jobs.has("construction"):
		stage.active_site = game_world.construction_site(game_world.jobs["construction"]["id"])
	if stage.is_node_ready():
		stage.synchronize()


func select_site(id: String, mode := "") -> void:
	if id == "academie":
		if not mode.is_empty():
			academy_mode = mode
		elif selected_site != id:
			academy_mode = "bâtiment"
	selected_site = id
	inspecting = true
	context._resource_open = ""
	context._feedback = ""
	context.render(true)


func workshop_open() -> bool:
	return context.view == "cité" and inspecting and context._resource_open.is_empty() and selected_site == "academie" \
		and SCREENS.has(academy_mode)


func visit_site(id: String, mode := "") -> void:
	if context.view != "cité":
		context.navigate("cité")
	stage.focus_site(id)
	select_site(id, mode)


func refresh() -> void:
	if World.LOTS.has(selected_site):
		_show_lot()
		return
	var id := selected_site
	var spec: Dictionary = World.BUILDINGS[id]
	if workshop_open():
		match academy_mode:
			"technologies": context.research.refresh()
			"forge": context.forge.refresh()
			"armurerie": context.armory.refresh()
		return
	context.shell.heading(spec["name"], spec["description"])
	if id == "academie":
		academy_tabs()
		match academy_mode:
			"héros":
				context.heroes.refresh()
				return
			"unités":
				context.units.refresh()
				return
			"recherche":
				context.research.show_territorial()
				return
		workshop_navigation()
	_add_site_construction(id)
	var level := game_world.building_level(id)
	var can_upgrade := level < World.MAX_BUILDING_LEVEL
	var effect := "+2 places pour la formation" if can_upgrade else ""
	if spec.has("resource"):
		var rate := float(spec["rate"]) * pow(float(level), World.PRODUCTION_LEVEL_EXPONENT)
		effect = "%s %s par heure" % [Format.number(rate, true), game_world.resource_name(spec["resource"]).to_lower()]
		if can_upgrade:
			var next_rate := float(spec["rate"]) * pow(float(level + 1), World.PRODUCTION_LEVEL_EXPONENT)
			effect += " · %s au niveau %s" % [Format.number(next_rate, true), level + 1]
	var entry = context.shell.entry("Niveau %s" % level, effect, BUILDING_ICONS[id])
	_city_upgrade_action(entry, id)

	if id == "academie":
		context.shell.options.add_child(Ui.rule())
		context.shell.add_job("formation", "Formation en cours")
		var trained := "1 mage formé" if game_world.mages == 1 else "%s mages formés" % game_world.mages
		context.shell.entry("Former à l’académie", "%s sur %s places" % [trained, game_world.mage_capacity()], "academie")
		context.shell.priced_action(context.shell.options, "Former un mage", World.TRAINING_COST, game_world.training_duration(), ["train_mage"],
			_training_blocker, "Un apprenti commence sa formation.")
		var research := Ui.button("Recherche", false, "academie")
		research.pressed.connect(select_site.bind("academie", "recherche"))
		context.shell.options.add_child(research)


func _show_lot() -> void:
	var lot := selected_site
	if not game_world.lot_unlocked(lot):
		context.shell.heading(World.LOTS[lot], game_world.lot_district(lot) + " · Sous la brume")
		context.shell.entry("Académie niveau %s" % World.LOT_REQUIREMENTS[lot],
			"La brume se lèvera quand l’académie atteindra ce niveau.", "lock")
		var academy := Ui.button("Voir l’académie", true)
		context.shell.options.add_child(academy)
		academy.pressed.connect(visit_site.bind("academie"))
		return
	context.shell.heading(World.LOTS[lot] if game_world.lots[lot].is_empty() else World.LOT_BUILDINGS[game_world.lots[lot]]["name"],
		game_world.lot_district(lot) if game_world.lots[lot].is_empty() else World.LOTS[lot])
	_add_site_construction(lot)
	if not game_world.lots[lot].is_empty():
		var built: Dictionary = World.LOT_BUILDINGS[game_world.lots[lot]]
		var icon: String = built.get("resource", "cité")
		var level := game_world.building_level(lot)
		var summary: String = built["description"]
		if built.has("resource"):
			summary = "+%s %s par heure · %s" % [Format.number(float(built["rate"]) * pow(float(level), World.PRODUCTION_LEVEL_EXPONENT), true),
				game_world.resource_name(built["resource"]).to_lower(), built["description"]]
		var entry = context.shell.entry("Niveau %s" % level, summary, icon)
		_city_upgrade_action(entry, lot)
		if game_world.lots[lot] == "marche":
			context.market.add_market_link(context.shell.options, context.market.market_city)
		return
	var choices := game_world.available_buildings(lot)
	if choices.is_empty() and game_world.jobs.get("construction", {}).get("id", "").get_slice("/", 0) != lot:
		context.shell.options.add_child(Ui.label("Aucun bâtiment disponible ici à ce niveau.", 15, Ui.MUTED, false, true))
	for id in choices:
		var spec: Dictionary = World.LOT_BUILDINGS[id]
		var productivity: String = spec["description"]
		if spec.has("resource"):
			productivity = "+%s %s par heure · %s" % [spec["rate"], game_world.resource_name(spec["resource"]).to_lower(), productivity]
		var entry = context.shell.entry(spec["name"], productivity, spec.get("resource", "cité"))
		context.shell.priced_action(entry, "Construire", spec["cost"], spec["duration"], ["build", lot, id],
			_construction_blocker.bind(lot), "Le chantier est lancé sur ce terrain.")
		context.shell.options.add_child(Ui.rule())


func _add_site_construction(id: String) -> void:
	if game_world.jobs.has("construction") and String(game_world.jobs["construction"]["id"]).get_slice("/", 0) == id:
		context.shell.add_job("construction", "Chantier en cours")


func _city_upgrade_action(parent: VBoxContainer, id: String) -> void:
	if game_world.building_level(id) >= World.MAX_BUILDING_LEVEL:
		parent.add_child(Ui.label("Niveau maximum", 15, Ui.MOSS))
		return
	context.shell.priced_action(parent, "Améliorer", game_world.upgrade_cost(id), game_world.upgrade_duration(id), ["upgrade", id],
		_construction_blocker.bind(id), "Le chantier est lancé.")


func _construction_blocker(id: String) -> String:
	if not game_world.jobs.has("construction"):
		return ""
	var active: String = game_world.jobs["construction"]["id"]
	if active.get_slice("/", 0) == id:
		return "Les travaux sont en cours ici."
	return "Un chantier est déjà en cours."


func _training_blocker() -> String:
	if game_world.jobs.has("formation"):
		return "Un apprenti est déjà en formation."
	if game_world.mages >= game_world.mage_capacity():
		return "Améliorez l’académie pour libérer des places."
	return ""


func academy_tabs() -> void:
	_choose_row(context.shell.options, {"bâtiment": "Bâtiment", "héros": "Héros", "unités": "Unités"},
		academy_mode, _select_academy_tab)


func _select_academy_tab(tab: String) -> void:
	academy_mode = tab
	context._feedback = ""
	context.render(false)


func _choose_row(parent: Container, values: Dictionary, active: String, select: Callable) -> void:
	var row := Ui.row(5)
	parent.add_child(row)
	for id in values:
		var button := Ui.button(values[id], id == active)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 14)
		row.add_child(button)
		button.pressed.connect(select.bind(id))


func workshop_navigation() -> void:
	var row := Ui.row(5)
	context.shell.options.add_child(row)
	for id in SCREENS:
		context.workshop_controls.tab(row, SCREENS[id], academy_mode == id, select_site.bind("academie", id))


func mount_stage(parent: Control) -> void:
	stage = CityStage.new()
	if context.demo_city:
		stage.home_center = CityDemo.CAMERA_CENTER
		stage.home_zoom = CityDemo.CAMERA_ZOOM
		stage.zoom_limit = CityDemo.CAMERA_ZOOM_LIMIT
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.site_selected.connect(select_site)
	stage.market_selected.connect(context.navigate.bind("marché"))
	stage.ground_selected.connect(context.dismiss_details)
	stage.camera_changed.connect(func(moved: bool) -> void:
		context.shell.reset_map_button.visible = moved and context.view == "cité" and not context.shell.sheet.visible)
	sync_stage()
	parent.add_child(stage)
	stage.set_camera_view(camera_offset, camera_zoom)


func remember_camera() -> void:
	if is_instance_valid(stage):
		camera_offset = stage.camera_offset()
		camera_zoom = stage.camera.size
