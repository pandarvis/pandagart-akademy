extends "res://scripts/screens/screen.gd"

const CityStage = preload("res://scripts/city_stage.gd")
const WorldMap = preload("res://scripts/territory_map.gd")
const CityDemo = preload("res://scripts/city_demo.gd")
const BUILDING_ICONS := {"futaie": "bois", "serre": "herbes", "atelier": "atelier", "academie": "academie"}
const Format = preload("res://scripts/ui_format.gd")
const NextStep = preload("res://scripts/next_step.gd")
const SCREENS := {"technologies": "Recherches", "forge": "Forge", "armurerie": "Armurerie"}


var selected_site := "futaie"
var academy_mode := "bâtiment"
var inspecting := false
var _academy_history: Array[Dictionary] = []
var _lot_choice := {}
var stage: CityStage
var camera_offset := Vector3.ZERO
var camera_zoom := 0.0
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
		"upgrade", "build":
			visit_site(target)
		"research":
			context.research.select_study(target)
			visit_site("academie", "technologies")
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
	var previous := academy_mode
	var back: Dictionary = {}
	if id != "academie" or not inspecting or selected_site != "academie" or not context._resource_open.is_empty():
		_academy_history.clear()
	if id == "academie":
		if mode == "bâtiment" and workshop_open() and not _academy_history.is_empty():
			back = _academy_history.pop_back()
			academy_mode = back["mode"]
		elif not mode.is_empty():
			academy_mode = mode
		elif selected_site != id:
			academy_mode = "bâtiment"
	var same: bool = inspecting and selected_site == id and previous == academy_mode and context._resource_open.is_empty()
	selected_site = id
	inspecting = true
	context._resource_open = ""
	context._feedback = ""
	context.render(same)
	if not back.is_empty():
		context.shell.queue_sheet_fit(back["scroll"])


func open_academy_detail(mode: String) -> void:
	_academy_history.append({"mode": academy_mode, "scroll": context.shell.scroll.scroll_vertical})
	select_site("academie", mode)


func workshop_open() -> bool:
	return context.view == "cité" and inspecting and context._resource_open.is_empty() and selected_site == "academie" \
		and (SCREENS.has(academy_mode) or academy_mode in ["formation", "recherche"])


func visit_site(id: String, mode := "") -> void:
	_academy_history.clear()
	if context.view != "cité":
		context.navigate("cité")
	stage.focus_site(id)
	select_site(id, mode)


func sheet_height() -> float:
	return 590.0 if selected_site == "academie" or World.LOTS.has(selected_site) else 450.0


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
			"formation": _show_training()
			"recherche":
				context.shell.heading("Cartographie runique", "", "Académie", Fiche.ACADEMY)
				context.research.show_territorial()
		return
	var level := game_world.building_level(id)
	var icon: Texture2D = Fiche.ACADEMY if id == "academie" else (Fiche.GREENHOUSE if id == "serre" else Ui.image(BUILDING_ICONS[id]))
	if level == 0:
		_show_foundation_plot(id, spec, icon)
		return
	context.shell.heading(spec["name"], "", "Niveau %s" % level, icon)
	if id == "academie":
		academy_tabs()
		match academy_mode:
			"héros":
				context.heroes.refresh()
				return
			"unités":
				context.units.refresh()
				return
	var body: VBoxContainer = context.shell.options
	body.add_child(Fiche.words(spec["description"]))
	if id == "academie":
		var capacity := game_world.mage_capacity()
		var value := "%s → %s" % [capacity, capacity + 2] if level < World.MAX_BUILDING_LEVEL else str(capacity)
		body.add_child(Fiche.fact("Places de formation", value, Fiche.GREEN))
	else:
		_show_yield(body, id, spec, level)
	_city_upgrade_action(body, id)
	if id == "academie":
		action_button(body, "Former un mage", open_academy_detail.bind("formation"), false, true)
		workshop_navigation()
		action_button(body, "Recherche", open_academy_detail.bind("recherche"), false, true)


func _show_foundation_plot(id: String, spec: Dictionary, icon: Texture2D) -> void:
	var title := "Construire · %s" % spec["name"]
	context.shell.heading(title, "", "Parcelle à bâtir", icon)
	var body: VBoxContainer = context.shell.options
	body.add_child(Fiche.words(spec["description"], "body"))
	body.add_child(Fiche.fact("À effectif complet", "%s %s/h" % [Format.signed(production_rate(spec, 1, 1.0, production_factor())),
		game_world.resource_name(spec["resource"]).to_lower()], Fiche.GREEN))
	var food := int(spec.get("food_per_worker", 0))
	if food > 0:
		body.add_child(Fiche.fact("Vivres par habitant affecté", "%s/h" % Format.signed(food), Fiche.GREEN))
	if not _add_site_construction(id):
		context.shell.priced_action(body, "Construire", spec["cost"], spec["duration"], ["upgrade", id],
			_construction_blocker.bind(id), "Le chantier est lancé.")


func _show_yield(body: VBoxContainer, id: String, spec: Dictionary, level: int) -> void:
	if not spec.has("resource"):
		return
	var resource: String = spec["resource"]
	var resource_name := game_world.resource_name(resource).to_lower()
	var current := Fiche.fact("Rendement actuel", "")
	body.add_child(current)
	var actual := current.get_node("Valeur") as Label
	var forecast: Label
	if level < World.MAX_BUILDING_LEVEL:
		var row := Fiche.fact("À effectif complet", "", Fiche.GREEN)
		body.add_child(row)
		forecast = row.get_node("Valeur")
	context.live_updates.append(func() -> void:
		var slots := maxi(1, game_world.worker_slots(id))
		var workers: int = game_world.worker_assignments().get(id, 0)
		var factor := production_factor()
		var rate := production_rate(spec, level, float(workers) / slots, factor)
		actual.text = "%s %s/h" % [Format.signed(rate), resource_name]
		if forecast != null:
			var full := production_rate(spec, level, 1.0, factor)
			var next := production_rate(spec, level + 1, 1.0, factor)
			forecast.text = "%s → %s/h" % [Format.rate(full), Format.rate(next)])


func production_factor() -> float:
	var atlas: Dictionary = context.territory_map()
	var capital: String = atlas.get("seats", {}).get(context.territory_seat(), {}).get("capital", "")
	return WorldMap.production_multiplier(atlas, capital)


func production_rate(spec: Dictionary, level: int, staffing: float, factor: float) -> float:
	var bonus: float = game_world.production_multipliers().get(spec["resource"], 1.0)
	return float(spec["rate"]) * pow(level, World.PRODUCTION_LEVEL_EXPONENT) \
		* pow(staffing, World.PRODUCTION_STAFFING_EXPONENT) * factor * bonus


func _show_training() -> void:
	context.shell.heading("Former un mage", "", "Académie", Fiche.ACADEMY)
	var body: VBoxContainer = context.shell.options
	body.add_child(Fiche.fact("Mages formés", "%s / %s places" % [game_world.mages, game_world.mage_capacity()]))
	if game_world.jobs.has("formation"):
		context.shell.add_job("formation", "Formation en cours")
	else:
		context.shell.priced_action(body, "Former un mage", World.TRAINING_COST, game_world.training_duration(),
			["train_mage"], _training_blocker, "Un apprenti commence sa formation.")


func _show_lot() -> void:
	var lot := selected_site
	if not game_world.lot_unlocked(lot):
		context.shell.heading(World.LOTS[lot], game_world.lot_district(lot) + " · Sous la brume")
		context.shell.entry("Académie niveau %s" % World.LOT_REQUIREMENTS[lot],
			"La brume se lèvera quand l’académie atteindra ce niveau.", "lock")
		action_button(context.shell.options, "Voir l’académie", visit_site.bind("academie"), false, true)
		return
	context.shell.heading(World.LOTS[lot] if game_world.lots[lot].is_empty() else World.LOT_BUILDINGS[game_world.lots[lot]]["name"],
		game_world.lot_district(lot) if game_world.lots[lot].is_empty() else World.LOTS[lot])
	if not game_world.lots[lot].is_empty():
		var built: Dictionary = World.LOT_BUILDINGS[game_world.lots[lot]]
		var level := game_world.building_level(lot)
		var entry = context.shell.entry("Niveau %s" % level, built["description"], built.get("resource", "cité"))
		_show_yield(entry, lot, built, level)
		_city_upgrade_action(entry, lot)
		if game_world.lots[lot] == "marche":
			action_button(context.shell.options, "Ouvrir le marché", context.navigate.bind("marché"), false, true)
		return
	if _add_site_construction(lot):
		return
	var choices := game_world.available_buildings(lot)
	var body: VBoxContainer = context.shell.options
	if choices.is_empty():
		body.add_child(Fiche.words("Aucun bâtiment disponible ici à ce niveau."))
		return
	var selected: String = _lot_choice.get(lot, "")
	if selected not in choices:
		selected = choices[0]
	for id in choices:
		context.workshop_controls.choice(body, "Batiment_" + id, World.LOT_BUILDINGS[id]["name"],
			id == selected, _select_lot_building.bind(lot, id))
	var spec: Dictionary = World.LOT_BUILDINGS[selected]
	body.add_child(Fiche.words(spec["description"]))
	if spec.has("resource"):
		body.add_child(Fiche.fact("À effectif complet", "%s %s/h" % [Format.signed(spec["rate"]),
			game_world.resource_name(spec["resource"]).to_lower()]))
	context.shell.priced_action(body, "Construire", spec["cost"], spec["duration"], ["build", lot, selected],
		_construction_blocker.bind(lot), "Le chantier est lancé sur ce terrain.")


func _select_lot_building(lot: String, id: String) -> void:
	_lot_choice[lot] = id
	context._feedback = ""
	context.render(true)


func _add_site_construction(id: String) -> bool:
	var job: Dictionary = game_world.jobs.get("construction", {})
	if String(job.get("id", "")).get_slice("/", 0) != id:
		return false
	context.shell.add_job("construction", game_world.construction_name(job["id"]) + " en chantier")
	return true


func _city_upgrade_action(parent: VBoxContainer, id: String) -> void:
	if _add_site_construction(id):
		return
	if game_world.building_level(id) >= World.MAX_BUILDING_LEVEL:
		parent.add_child(Fiche.words("Niveau maximum", "body", Fiche.GREEN))
		return
	var price := game_world.upgrade_cost(id)
	context.shell.priced_action(parent, "Améliorer", price, game_world.upgrade_duration(id), ["upgrade", id],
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
	context.workshop_controls.tabs(context.shell.options, {"bâtiment": "Bâtiment", "héros": "Héros", "unités": "Unités"},
		academy_mode, _select_academy_tab)


func _select_academy_tab(tab: String) -> void:
	academy_mode = tab
	context._feedback = ""
	context.render(false)


func workshop_navigation() -> void:
	var links := Ui.row(3)
	context.shell.options.add_child(links)
	for id in SCREENS:
		var link := action_button(links, SCREENS[id], open_academy_detail.bind(id), false, true)
		link.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Ui.button_surfaces(link, Ui.box(Fiche.SOFT, Fiche.RULE, 7, 4, 3), Ui.box(Fiche.PAPER, Fiche.RULE, 7, 4, 3))


func mount_stage(parent: Control) -> void:
	stage = CityStage.new()
	stage.safe_insets = context.safe_insets
	if context.demo_city:
		stage.home_center = CityDemo.CAMERA_CENTER
		stage.home_zoom = CityDemo.CAMERA_ZOOM
		stage.zoom_limit = CityDemo.CAMERA_ZOOM_LIMIT
	elif game_world.building_level("atelier") == 0:
		stage.home_center = CityStage.FOUNDATION_CENTER
		stage.home_zoom = CityStage.FOUNDATION_ZOOM
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.site_selected.connect(select_site)
	stage.market_selected.connect(context.navigate.bind("marché"))
	stage.ground_selected.connect(context.dismiss_details)
	sync_stage()
	parent.add_child(stage)
	if camera_zoom > 0.0:
		stage.set_camera_view(camera_offset, camera_zoom)
	else:
		stage.reset_camera()


func remember_camera() -> void:
	if is_instance_valid(stage):
		camera_offset = stage.camera_offset()
		camera_zoom = stage.camera.size
