extends "res://scripts/screens/screen.gd"

const CityStage = preload("res://scripts/city_stage.gd")
const WorldMap = preload("res://scripts/territory_map.gd")
const CityDemo = preload("res://scripts/city_demo.gd")
const Format = preload("res://scripts/ui_format.gd")
const NextStep = preload("res://scripts/next_step.gd")
const GuideText = preload("res://scripts/tutorial/texts.gd")
const GuideRoute = preload("res://scripts/tutorial/route.gd")
## Étapes d’Iris qui désignent un site à bâtir : le cartouche de la fondation suit alors son choix.
const GUIDED_BUILDS := ["build_futaie", "build_serre"]
const PLOT_ICON = preload("res://assets/chantier.svg")
const SCREENS := {"technologies": "Recherches", "forge": "Forge", "armurerie": "Armurerie"}
const WORKSHOPS := "ateliers"
const BUILDING_ARTICLES := {
	"academie": "l’", "atelier": "l’", "observatoire": "l’", "infirmerie": "l’", "ecurie": "l’",
	"jardin": "le ", "marche": "le ", "mur": "le ", "grenier": "le ",
}


var selected_site := "futaie"
var academy_mode := "bâtiment"
var inspecting := false
var _academy_history: Array[Dictionary] = []
var _quoted_building := ""
var _construction_site := ""
var _new_construction := false
var _construction_world := 0
var _deliveries := {}
var _shown_delivery := ""
var _iris_in_sheet := false
var _heading_size := 0
var _emblem_size := Vector2.ZERO
var _building_frame := Ui.parchment(18, 12)
var stage: CityStage
var camera_offset := Vector3.ZERO
var camera_zoom := 0.0
## Cadrage voulu au départ de la cité (parvis, plan, quartier) : rejoué au retour dans la zone visible.
var camera_intent := {}
var _next_step_card: PanelContainer
var _next_step_text: Label
var _next_step_button: Button
var _next_step := {}
## Bandeau de la cité (lot 4) : « Académie » (retour au parvis), lieu cadré et « Plan ».
var _bar: HBoxContainer
var _bar_home: Button
var _bar_title: Label
var _bar_plan: Button
var _plan_shown := false


const ACADEMY_CREST = preload("res://assets/interface/blason-academie.svg")


func mount_bar(shell: VBoxContainer) -> void:
	_bar = Ui.row(8)
	_bar.name = "BandeauCite"
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.hide()
	shell.add_child(_bar)
	_bar_home = Ui.button("Académie")
	_bar_home.name = "RetourAcademie"
	_bar_home.icon = ACADEMY_CREST
	_bar_home.add_theme_constant_override("icon_max_width", 20)
	_bar_home.accessibility_name = "Revenir au parvis de l’Académie"
	_bar_home.pressed.connect(return_to_academy)
	_bar.add_child(_bar_home)
	_bar_title = Ui.label("", 16, Ui.TEXT, true)
	_bar_title.name = "LieuCadre"
	_bar_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bar_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_bar_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_bar_title.add_theme_color_override("font_shadow_color", Color("#0b1519cc"))
	_bar_title.add_theme_constant_override("shadow_offset_y", 1)
	_bar.add_child(_bar_title)
	_bar_plan = Ui.button("Plan", false, "territoires")
	_bar_plan.name = "PlanCite"
	_bar_plan.accessibility_name = "Ouvrir le plan de la cité"
	_bar_plan.pressed.connect(toggle_plan)
	_bar.add_child(_bar_plan)


func fit_bar(height: float, font_size: int) -> void:
	if _bar == null:
		return
	for button: Button in [_bar_home, _bar_plan]:
		button.custom_minimum_size = Vector2(0, height)
		button.add_theme_font_size_override("font_size", font_size)
	_bar_title.add_theme_font_size_override("font_size", font_size + 2)


func sync_bar() -> void:
	if _bar == null:
		return
	_bar.visible = context.view == "cité"
	_refresh_bar()


## Titre du lieu cadré et état du bouton Plan, à chaque changement de cadrage.
func _refresh_bar() -> void:
	if _bar == null or not _bar.visible or not is_instance_valid(stage) or not stage.is_node_ready():
		return
	var title := stage.view_title()
	if _bar_title.text != title:
		_bar_title.text = title
	var plan := stage.is_plan_view()
	if plan != _plan_shown:
		_plan_shown = plan
		_bar_plan.accessibility_name = "Quitter le plan de la cité" if plan else "Ouvrir le plan de la cité"
		if plan:
			Ui.button_surfaces(_bar_plan, Ui.box(Ui.DOCK_SELECTED, Ui.GOLD, 12, 12, 8),
				Ui.box(Ui.DOCK_SELECTED, Ui.GOLD, 12, 12, 8))
		else:
			for state in ["normal", "hover", "pressed", "hover_pressed"]:
				_bar_plan.remove_theme_stylebox_override(state)


## Bouton « Académie » du bandeau : la fiche ouverte se range et la caméra revient au parvis.
func return_to_academy() -> void:
	_clear_for_camera()
	if is_instance_valid(stage):
		stage.go_home()


## Bouton « Plan » du bandeau : vue d’ensemble et raccourcis vers les quartiers ouverts.
func toggle_plan() -> void:
	_clear_for_camera()
	if is_instance_valid(stage):
		stage.toggle_plan()


func _clear_for_camera() -> void:
	context.shell.close_reserve()
	if inspecting or not context._resource_open.is_empty():
		inspecting = false
		context._resource_open = ""
		context._feedback = ""
		context.render(false)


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
	_restore_heading()
	_sync_construction()
	if not inspecting or not context._resource_open.is_empty() or _iris_instruction(selected_site).is_empty():
		_show_iris_inline(false)
	stage.selected = selected_site if inspecting else ""
	stage.lots = game_world.lots
	stage.levels = game_world.levels
	stage.lot_levels = game_world.lot_levels
	stage.lot_requirements = World.LOT_REQUIREMENTS
	var access := {}
	for site in World.LOTS:
		access[site] = game_world.lot_unlocked(site)
	stage.lot_access = access
	stage.mages = game_world.mages
	# Lot 5 · rue vivante : densité des passants, ateliers où vont les ouvriers, production effective.
	stage.population = game_world.population
	stage.workers = game_world.worker_assignments()
	stage.producing = site_production(stage.workers)
	# Le chantier n’existe qu’une fois l’ordre accepté par le modèle (en vallée : l’instantané du serveur).
	stage.active_site = _construction_site
	stage.guide_site = foundation_guide_site()
	stage.guide_caption = _guide_caption(stage.guide_site)
	if stage.is_node_ready():
		stage.synchronize()


## Site du cartouche guidé de la fondation (vide : aucun). Avec Iris, il suit le site de son étape de
## construction ; sans guide, il montre le premier bâtiment de fondation encore à bâtir. Jamais pendant
## un chantier, l’accueil d’Iris ou une autre étape du guide.
func foundation_guide_site() -> String:
	if context.demo_city or int(game_world.levels.get("academie", 1)) > 1 or not _construction_site.is_empty():
		return ""
	var open := false
	for site: String in World.FIRST_BUILDINGS:
		open = open or game_world.building_level(site) == 0
	if not open:
		return ""
	var guide = context.tutorial
	if guide.state.get("phase", "") == "welcome":
		return ""
	var step: String = guide.step_id()
	var site := ""
	if not step.is_empty():
		if step not in GUIDED_BUILDS:
			return ""
		site = GuideRoute.city_site(game_world, step, guide.state)
	else:
		for first: String in World.FIRST_BUILDINGS:
			if game_world.building_level(first) == 0:
				site = first
				break
	return site if not site.is_empty() and GuideRoute.free_site(game_world, site) else ""


## Le guide d’Iris a changé (passer le guide, nouvelle étape) : le cartouche suit sans redessiner la cité.
func refresh_guide() -> void:
	if not is_instance_valid(stage):
		return
	var site := foundation_guide_site()
	if site != stage.guide_site:
		stage.guide_site = site
		stage.guide_caption = _guide_caption(site)
		stage.refresh_guide()


func _guide_caption(site: String) -> String:
	if site.is_empty():
		return ""
	if World.LOTS.has(site):
		return "+  Construire ici"
	return "+  " + String(World.BUILDINGS[site]["name"]).get_slice(" ", 0)


func select_site(id: String, mode := "") -> void:
	if not inspecting or selected_site != id:
		_quoted_building = ""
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
		and (SCREENS.has(academy_mode) or academy_mode in [WORKSHOPS, "formation", "recherche"])


func visit_site(id: String, mode := "") -> void:
	_academy_history.clear()
	if context.view != "cité":
		context.navigate("cité")
	stage.focus_site(id)
	select_site(id, mode)


func sheet_height() -> float:
	var academy_detail := selected_site == "academie" and academy_mode not in ["bâtiment", WORKSHOPS]
	return 590.0 if academy_detail else minf(466.0, floorf(context.size.y * 0.5))


func refresh() -> void:
	var id := selected_site
	if workshop_open():
		match academy_mode:
			WORKSHOPS: _show_workshops()
			"technologies": context.research.refresh()
			"forge": context.forge.refresh()
			"armurerie": context.armory.refresh()
			"formation": _show_training()
			"recherche":
				context.shell.heading("Cartographie runique", "", "Académie", Fiche.ACADEMY)
				context.research.show_territorial()
		return

	var is_lot := World.LOTS.has(id)
	if is_lot and not game_world.lot_unlocked(id):
		context.shell.heading(World.LOTS[id], game_world.lot_district(id) + " · Sous la brume")
		context.shell.entry("Académie niveau %s" % World.LOT_REQUIREMENTS[id],
			"La brume se lèvera quand l’académie atteindra ce niveau.", "lock")
		action_button(context.shell.options, "Voir l’académie", visit_site.bind("academie"), false, true)
		return

	var level := game_world.building_level(id)
	var building: String = game_world.lots[id] if is_lot else id
	var location: String = World.LOTS[id] if is_lot else ""
	if not is_lot and level == 0:
		location = "Parcelle de " + _building_name(id, World.BUILDINGS[id])
	if id == "academie" and academy_mode in ["héros", "unités"]:
		context.shell.heading("Académie", "", "Niveau %s" % level, Fiche.ACADEMY)
		academy_tabs()
		if academy_mode == "héros":
			context.heroes.refresh()
		else:
			context.units.refresh()
		return
	if _construction_site == id:
		var job: Dictionary = game_world.jobs["construction"]
		if is_lot:
			building = job["id"].get_slice("/", 1)
		_show_construction(id, building, World.LOTS.get(id, ""), job, level == 0)
		return
	if level == 0:
		if not _quoted_building.is_empty():
			_show_quote(id, _quoted_building, location)
		else:
			var choices: Array[String] = [id]
			if is_lot:
				choices = game_world.available_buildings(id)
			_show_free_plot(id, location, choices)
		return

	var spec := _building_spec(building)
	var note := "Niveau %s" % level
	if is_lot:
		note += " · " + location
	_building_heading(spec["name"], note, _building_icon(building, spec))
	var body: VBoxContainer = context.shell.options
	_add_iris_instruction(body, id)
	if level == 1 and _deliveries.has(id):
		_shown_delivery = id
		_show_delivery(body, id, spec)
		return
	if id == "academie":
		academy_tabs()
		_show_academy_training_access(body, level)
	elif spec.has("resource"):
		_show_yield(body, id, spec, level)
		if id == "futaie" and context.tutorial.step_id() == "assign" and _iris_in_sheet:
			_destination(body, "Ouvrir Population", context._select_resource.bind("population"))
	else:
		body.add_child(Fiche.words(spec["description"]))
	if level >= World.MAX_BUILDING_LEVEL:
		body.add_child(Fiche.words("Niveau maximum", "body", Fiche.GREEN))
	else:
		_building_order(body, "Améliorer " + _building_name(building, spec), game_world.upgrade_cost(id),
			game_world.upgrade_duration(id), ["upgrade", id], id)
	if building == "marche":
		_destination(body, "Ouvrir le marché", context.navigate.bind("marché"))


func _show_free_plot(site: String, location: String, choices: Array[String]) -> void:
	_building_heading("Parcelle à construire", location, PLOT_ICON)
	var body: VBoxContainer = context.shell.options
	_add_iris_instruction(body, site)
	if choices.is_empty():
		body.add_child(Fiche.words("Aucun bâtiment disponible ici à ce niveau."))
		return
	body.add_child(Fiche.words("Choisir un bâtiment", "action", Fiche.GREEN))
	for building in choices:
		var spec := _building_spec(building)
		var description: String = spec["description"]
		if spec.has("resource"):
			description = "Production de " + game_world.resource_name(spec["resource"]).to_lower()
			if int(spec.get("food_per_worker", 0)) > 0:
				description += " et de vivres"
		var choice := action_button(body, "%s\n%s" % [spec["name"], description], _select_plot_building.bind(building), false, true)
		choice.name = "Batiment_" + building
		choice.alignment = HORIZONTAL_ALIGNMENT_LEFT
		choice.add_theme_font_size_override("font_size", 15)
		choice.accessibility_name = spec["name"]
		choice.accessibility_description = description
		if site == building:
			choice.set_meta("guide_order", ["upgrade", site])


func _show_quote(site: String, building: String, location: String) -> void:
	var spec := _building_spec(building)
	var title := "Construire " + _building_name(building, spec)
	_building_heading(title, location, _building_icon(building, spec))
	var body: VBoxContainer = context.shell.options
	_add_iris_instruction(body, site)
	if spec.has("resource"):
		var rate := production_rate(spec, 1, 1.0, production_factor())
		body.add_child(Fiche.fact("À effectif complet", "%s %s/h" % [Format.rate(rate),
			game_world.resource_name(spec["resource"]).to_lower()], Fiche.GREEN))
	else:
		body.add_child(Fiche.words(spec["description"]))
	var food := int(spec.get("food_per_worker", 0))
	if food > 0:
		body.add_child(Fiche.fact("Vivres par habitant affecté", "%s/h" % Format.signed(food), Fiche.GREEN))
	var order := ["build", site, building] if World.LOTS.has(site) else ["upgrade", site]
	_building_order(body, title, spec["cost"], spec["duration"], order, site)
	_destination(body, "Changer de bâtiment", _select_plot_building.bind(""))


func _show_yield(body: VBoxContainer, id: String, spec: Dictionary, level: int, delivered := false) -> void:
	if not spec.has("resource"):
		return
	var resource: String = spec["resource"]
	var resource_name := game_world.resource_name(resource).to_lower()
	var current := Fiche.fact("Production actuelle" if delivered else "Rendement actuel", "")
	body.add_child(current)
	var actual := current.get_node("Valeur") as Label
	var forecast: Label
	if not delivered and level < World.MAX_BUILDING_LEVEL:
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
			forecast.text = "%s → %s %s/h" % [Format.rate(full), Format.rate(next), resource_name])


## Production effective de chaque site bâti, pour la rue vivante : un poste produit s’il a des ouvriers
## et si la guerre ne l’arrête pas ; un service (mur, caserne, grenier, bibliothèque…) travaille dès sa
## livraison. Lecture seule : aucune règle de jeu ne change.
func site_production(assignments: Dictionary) -> Dictionary:
	var running := {}
	var factor := production_factor()
	for site: String in World.BUILDINGS.keys() + World.LOTS.keys():
		var level := game_world.building_level(site)
		var building: String = game_world.lots.get(site, site)
		if level <= 0 or site == "academie" or not (World.BUILDINGS.has(building) or World.LOT_BUILDINGS.has(building)):
			continue
		var spec := _building_spec(building)
		if spec.has("resource") or spec.has("food_per_worker"):
			running[site] = int(assignments.get(site, 0)) > 0 and factor > 0.0
		else:
			running[site] = true
	return running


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
		var job: Dictionary = game_world.jobs["formation"]
		var total := maxi(1, int(job["end"]) - int(job["start"]))
		var elapsed := game_world.now - int(job["start"])
		var progress := Fiche.progress("Formation en cours", elapsed, total, Format.duration(total - elapsed))
		context.shell.footer.show()
		context.shell.footer.add_child(Fiche.rule())
		context.shell.footer.add_child(progress)
		_watch_job(progress.get_node("Jauge"), progress.find_child("Valeur", true, false), "Formation en cours", job["end"])
	else:
		_timed_order(body, "Former un mage", World.TRAINING_COST, game_world.training_duration(),
			["train_mage"], _training_blocker, "Un apprenti commence sa formation.")


func _select_plot_building(building: String) -> void:
	_quoted_building = building
	context._feedback = ""
	context.render(false)


func _sync_construction() -> void:
	var world_id := game_world.get_instance_id()
	var previous := _construction_site if _construction_world == world_id else ""
	if _construction_world != world_id:
		_deliveries.clear()
		_construction_world = world_id
	var pending: String = game_world.jobs.get("construction", {}).get("id", "")
	_construction_site = game_world.construction_site(pending)
	if previous != _construction_site and _new_construction and not previous.is_empty() and game_world.building_level(previous) == 1:
		_deliveries[previous] = true
	_new_construction = not _construction_site.is_empty() and game_world.building_level(_construction_site) == 0
	if not _shown_delivery.is_empty() and (not inspecting or selected_site != _shown_delivery):
		_deliveries.erase(_shown_delivery)
		_shown_delivery = ""


func _show_construction(site: String, building: String, location: String, job: Dictionary, foundation: bool) -> void:
	var spec := _building_spec(building)
	var status := "En construction" if foundation else "En amélioration"
	if not location.is_empty():
		status += " · " + location
	_building_heading(spec["name"], status, _building_icon(building, spec))
	var body: VBoxContainer = context.shell.options
	_add_iris_instruction(body, site)
	if site == "academie":
		academy_tabs()
	body.add_child(Fiche.words("Travaux en cours", "action", Fiche.GREEN))
	var bar := Ui.progress_bar()
	Fiche.style_progress(bar)
	bar.name = "Jauge"
	var due: int = job["end"]
	bar.max_value = maxi(1, due - int(job["start"]))
	bar.value = bar.max_value - maxi(0, due - game_world.now)
	body.add_child(bar)
	if foundation and spec.has("resource") and _iris_instruction(site).is_empty():
		body.add_child(Fiche.words("Les postes ouvriront à la fin du chantier."))
	if site == "academie":
		_destination(body, "Formation et ateliers", open_academy_detail.bind(WORKSHOPS))
	var footer: VBoxContainer = context.shell.footer
	footer.show()
	footer.add_child(Fiche.rule())
	var row := Ui.row(10)
	footer.add_child(row)
	var remaining := _duration_badge(row, "Restant", due - game_world.now)
	var close := action_button(row, "Revenir à la cité", context.dismiss_details, false, true)
	_fit_timed_command(close)
	_watch_job(bar, remaining, "Travaux en cours", due)


func _watch_job(bar: ProgressBar, remaining: Label, title: String, due: int) -> void:
	var progress := {"target": bar.value, "motion": null}
	context.live_updates.append(func() -> void:
		var left := maxi(0, due - game_world.now)
		remaining.text = Format.duration(left)
		bar.accessibility_name = title + " · " + remaining.text
		var elapsed := bar.max_value - left
		if progress["target"] == elapsed and Ui.Motion.has_movement():
			return
		progress["target"] = elapsed
		if is_instance_valid(progress["motion"]):
			progress["motion"].kill()
		if Ui.Motion.has_movement():
			var motion := bar.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			motion.tween_property(bar, "value", elapsed, 0.18)
			progress["motion"] = motion
		else:
			bar.value = elapsed)


func _show_delivery(body: VBoxContainer, site: String, spec: Dictionary) -> void:
	body.add_child(Fiche.words("Construction terminée", "action", Fiche.GREEN))
	if spec.has("resource"):
		_show_yield(body, site, spec, 1, true)
		if int(game_world.worker_assignments().get(site, 0)) == 0:
			body.add_child(Fiche.words("Affectez un habitant pour commencer la production.", "caption", Fiche.SECONDARY))
		_destination(body, "Ouvrir Population", context._select_resource.bind("population"))
	else:
		body.add_child(Fiche.words(spec["description"]))


func _building_order(body: VBoxContainer, title: String, price: Dictionary, duration: int, order: Array, site: String) -> void:
	_timed_order(body, title, price, duration, order, _construction_blocker.bind(site, order), "")
	var active := game_world.construction_site(game_world.jobs.get("construction", {}).get("id", ""))
	if not active.is_empty() and active != site:
		var location: String = World.LOTS.get(active, World.BUILDINGS.get(active, {}).get("name", ""))
		body.add_child(Fiche.words(location, "caption", Fiche.SECONDARY))
		_destination(body, "Voir le chantier", visit_site.bind(active))


func _timed_order(body: VBoxContainer, title: String, price: Dictionary, duration: int,
		order: Array, blocker: Callable, feedback: String) -> void:
	# Raccord du lot A : folio_action fournit le coût partagé et le blocage en direct.
	# Remplacer la pastille locale lorsque le pied commun prend en charge « Durée » et « Restant ».
	var quote := Ui.stack(2)
	body.add_child(quote)
	var button: Button = context.shell.folio_action(quote, context.shell.footer, title, price, 0, order, blocker, feedback)
	for label: Label in quote.find_children("*", "Label", true, false):
		label.add_theme_font_size_override("font_size", maxi(13, label.get_theme_font_size("font_size") - 3))
	_duration_badge(button.get_parent(), "Durée", duration)
	_fit_timed_command(button)


func _duration_badge(row: Container, caption: String, seconds: int) -> Label:
	var badge := Ui.panel(Ui.box(Color("#ecd4a4"), Fiche.RULE, 7, 9, 3))
	badge.custom_minimum_size.x = 112
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.name = "PastilleDuree"
	row.add_child(badge)
	row.move_child(badge, 0)
	var content := Ui.row(6)
	badge.add_child(content)
	content.add_child(Ui.icon("clock", 17, Fiche.INK))
	var text := Ui.stack(0)
	content.add_child(text)
	var label := Fiche.words(caption, "caption", Fiche.INK)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	text.add_child(label)
	var value := Fiche.words(Format.duration(seconds), "number")
	value.add_theme_font_size_override("font_size", 18)
	value.autowrap_mode = TextServer.AUTOWRAP_OFF
	text.add_child(value)
	return value


func _fit_timed_command(button: Button) -> void:
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.x = 155
	button.add_theme_font_size_override("font_size", 16)


func _construction_blocker(site: String, order: Array) -> String:
	var active := game_world.construction_site(game_world.jobs.get("construction", {}).get("id", ""))
	if active.is_empty():
		if order[0] == "build" and order[2] not in game_world.available_buildings(site):
			return "Ce bâtiment n’est plus disponible sur ce terrain."
		return ""
	if active == site:
		return "Les travaux sont en cours ici."
	return "Un chantier est déjà en cours."


func _building_spec(building: String) -> Dictionary:
	return World.BUILDINGS[building] if World.BUILDINGS.has(building) else World.LOT_BUILDINGS[building]


func _building_name(building: String, spec: Dictionary) -> String:
	return BUILDING_ARTICLES.get(building, "la ") + spec["name"]


func _building_icon(building: String, spec: Dictionary) -> Texture2D:
	match building:
		"academie": return Fiche.ACADEMY
		"serre": return Fiche.GREENHOUSE
	return Ui.RESOURCE_EMBLEMS.get(spec.get("resource", ""), Ui.NAV_EMBLEMS["cité"])


func _building_heading(title: String, note: String, icon: Texture2D) -> void:
	context.shell.heading(title, "", note, icon)
	# La coque partage cet en-tête entre les écrans. La taille locale est rétablie au prochain rendu.
	_heading_size = context.shell.sheet_title.get_theme_font_size("font_size")
	_emblem_size = context.shell._paper_emblem.custom_minimum_size
	context.shell.sheet_title.add_theme_font_size_override("font_size", 25)
	context.shell._paper_emblem.custom_minimum_size = Vector2(32, 32)
	context.shell.sheet.surface.add_theme_stylebox_override("panel", _building_frame)
	context.shell.options.add_theme_constant_override("separation", 4)


func _restore_heading() -> void:
	if _heading_size != 0:
		context.shell._paper_title.add_theme_font_size_override("font_size", _heading_size)
		context.shell._paper_emblem.custom_minimum_size = _emblem_size
		_heading_size = 0


func _iris_instruction(site: String) -> String:
	var guide = context.tutorial
	if not String(guide.state.get("minimized_step", "")).is_empty():
		return ""
	var step: String = guide.step_id()
	if site == "serre" and step == "build_serre":
		return "Construisez la serre lunaire pour nourrir la cité."
	if site != "futaie":
		return ""
	match step:
		"build_futaie": return "Construisez la futaie."
		"upgrade": return "Ouvrez %s postes de bûcherons." % World.WORKER_SLOTS_PER_LEVEL
		"assign":
			if _construction_site == site:
				return "Les postes de bûcherons ouvriront à la fin du chantier."
			if game_world.building_level(site) > 0:
				if game_world.worker_assignments().get(site, 0) >= game_world.worker_slots(site):
					return "Libérez un poste, puis réaffectez un habitant."
				return "Affectez un habitant à la futaie dans Population."
			return "Construisez la futaie pour ouvrir des postes."
	return ""


func _add_iris_instruction(body: VBoxContainer, site: String) -> void:
	var instruction := _iris_instruction(site)
	if instruction.is_empty():
		return
	var guide = context.tutorial
	var count := GuideText.STEPS.size() - 1 if guide.state.get("opening", false) else GuideText.LEGACY_STEPS.size()
	var iris := Ui.stack(0)
	iris.name = "ConsigneIris"
	body.add_child(iris)
	iris.add_child(Fiche.words("Iris · Étape %s sur %s" % [int(guide.state.get("step", 0)) + 1, count], "caption", Fiche.GREEN))
	iris.add_child(Fiche.words(instruction))
	_show_iris_inline(true)


func _show_iris_inline(inline: bool) -> void:
	var guide = context.tutorial
	if not is_instance_valid(guide.card) or inline == _iris_in_sheet:
		return
	_iris_in_sheet = inline
	# Le guide conserve son contenu et sa destination pendant le transfert vers la fiche.
	guide.card.visible = not inline and not guide.last_display.is_empty() and guide.last_display[0] != "idle"


func _keep_iris_inline() -> void:
	if _iris_in_sheet and is_instance_valid(context) and context.tutorial.card.visible:
		context.tutorial.card.hide()
		context.tutorial._place_help()


func _training_blocker() -> String:
	if game_world.jobs.has("formation"):
		return "Un apprenti est déjà en formation."
	if game_world.mages >= game_world.mage_capacity():
		return "Améliorez l’académie pour libérer des places."
	return ""


func academy_tabs() -> void:
	var modes := ["bâtiment", "héros", "unités"]
	var tabs := Fiche.tabs(PackedStringArray(["Bâtiment", "Héros", "Unités"]), modes.find(academy_mode),
		func(index: int) -> void: _select_academy_tab(modes[index]))
	for button: Button in tabs.get_children():
		button.add_theme_font_size_override("font_size", 16)
	context.shell.options.add_child(tabs)


func _select_academy_tab(tab: String) -> void:
	academy_mode = tab
	context._feedback = ""
	context.render(false)


func _show_workshops() -> void:
	_building_heading("Formation et ateliers", "Académie", Fiche.ACADEMY)
	var body: VBoxContainer = context.shell.options
	_destination(body, "Former un mage", open_academy_detail.bind("formation"))
	for id in SCREENS:
		_destination(body, SCREENS[id], open_academy_detail.bind(id))
	_destination(body, "Cartographie runique", open_academy_detail.bind("recherche"))


func _show_academy_training_access(body: VBoxContainer, level: int) -> void:
	var row := Ui.row(8)
	body.add_child(row)
	var capacity := game_world.mage_capacity()
	var value := "%s → %s" % [capacity, capacity + 2] if level < World.MAX_BUILDING_LEVEL else str(capacity)
	var places := Fiche.fact("Places de formation", value, Fiche.GREEN)
	places.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	places.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(places)
	for label: Label in places.get_children():
		label.add_theme_font_size_override("font_size", 17)
	var link := _destination(row, "Formation et ateliers", open_academy_detail.bind(WORKSHOPS))
	link.custom_minimum_size.x = 143
	link.add_theme_font_size_override("font_size", 14)


func _destination(parent: Container, caption: String, visit: Callable) -> Button:
	var link := action_button(parent, caption, visit, false, true)
	link.alignment = HORIZONTAL_ALIGNMENT_LEFT
	link.add_theme_font_size_override("font_size", 16)
	return link


## Lot 6 · la scène de la cité mise de côté pendant qu’un autre écran est ouvert (cachée, sans rendu).
var parked_stage: Control


## Met la scène de côté en quittant la cité : geste annulé, passage d’âge et préparations terminés. La
## coque la range ensuite, cachée (interface_shell.gd, parking()).
func park_stage() -> Control:
	if not is_instance_valid(stage):
		return null
	parked_stage = stage
	stage.cancel_gesture()
	stage.complete_age_transition()
	return stage


func mount_stage(parent: Control) -> void:
	var iris_card: PanelContainer = context.tutorial.card
	if is_instance_valid(iris_card) and not iris_card.visibility_changed.is_connected(_keep_iris_inline):
		iris_card.visibility_changed.connect(_keep_iris_inline, CONNECT_DEFERRED)
	if is_instance_valid(parked_stage):
		_remount_stage(parent)
		return
	stage = CityStage.new()
	stage.safe_insets = context.safe_insets
	if context.demo_city:
		stage.home_center = CityDemo.CAMERA_CENTER
		stage.home_zoom = CityDemo.CAMERA_ZOOM
		stage.zoom_limit = CityDemo.CAMERA_ZOOM_LIMIT
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.view_area_source = context.shell.stage_view_rect
	stage.site_selected.connect(select_site)
	stage.market_selected.connect(context.navigate.bind("marché"))
	stage.ground_selected.connect(context.dismiss_details)
	stage.framing_changed.connect(_refresh_bar)
	sync_stage()
	parent.add_child(stage)
	if camera_zoom > 0.0:
		stage.restore_camera(camera_offset, camera_zoom, camera_intent)
	else:
		stage.reset_camera()
	_refresh_bar()


## Retour à la capitale : la scène mise de côté reprend sa place, accordée à la partie pendant qu’elle est
## encore cachée (une livraison ou un nouveau rang survenus entre-temps se posent sans passage d’âge).
func _remount_stage(parent: Control) -> void:
	stage = parked_stage
	parked_stage = null
	stage.safe_insets = context.safe_insets
	sync_stage()
	stage.complete_age_transition()
	if stage.get_parent() != parent:
		stage.reparent(parent, false)
	parent.move_child(stage, -1)
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if camera_zoom > 0.0:
		stage.restore_camera(camera_offset, camera_zoom, camera_intent)
	else:
		stage.reset_camera()
	_refresh_bar()


## Mémorise le cadrage manuel avant de quitter la cité : trajet achevé et inertie arrêtée.
func remember_camera() -> void:
	_restore_heading()
	_show_iris_inline(false)
	if is_instance_valid(stage):
		stage.settle_camera()
		camera_offset = stage.camera_offset()
		camera_zoom = stage.camera.size
		camera_intent = stage.camera_intent()
