extends RefCounted
## Carnet du parcours d’Iris. Aucune carte ni pastille flottante : le parcours avance sur les ordres
## acceptés et sur l’état réel de la cité. Il nourrit la reprise de la Chronique et le contour de
## l’action à toucher dans les fiches. Le bouton « ? » ouvre la page du Grimoire de l’écran affiché.

const Ui = preload("res://scripts/ui.gd")
const Fiche = preload("res://scripts/ui_fiche.gd")
const Text = preload("res://scripts/tutorial/texts.gd")
const Route = preload("res://scripts/tutorial/route.gd")
const Book = preload("res://scripts/tutorial/grimoire.gd")
const World = preload("res://scripts/world.gd")
const Link = preload("res://scripts/valley_link.gd")
const Strategy = preload("res://scripts/strategy.gd")
const FirstSteps = preload("res://scripts/first_steps.gd")
const KEY := "premiere_lanterne"
## Carnets des premières minutes rapides (Text.STEPS). Les anciens carnets gardent leur parcours.
const ROUTE := 2
## Clés des anciennes cartes d’Iris, retirées des carnets enregistrés.
const RETIRED_KEYS := ["minimized_step", "notice"]

var game: Control
var local_world: World
var state: Dictionary
var pending: Array = []
var help_button: Button
var _top_help: HBoxContainer
var book: Book
var _feedback_draft: Dictionary
var normal_host: Container
var outline: Panel
var current_topic := "city"
var return_focus: WeakRef


func setup(host: Control) -> void:
	game = host
	local_world = game.world
	_load_state()
	if state.is_empty() and not game.demo_city and game.store.new_city:
		_start_opening()


func _start_opening() -> void:
	state = {"phase": "guided", "step": 0, "visits": {}, "opening": true, "route": ROUTE}
	local_world.strategy_data[KEY] = state


## Le serveur garde le marqueur, l’appareil garde le carnet qui correspond à ce marqueur.
func receive_city_reset(world: World) -> bool:
	var marker: Variant = world.strategy_data.get(Link.CITY_RESET_KEY)
	if not marker is String or marker.is_empty() or marker == local_world.strategy_data.get(Link.CITY_RESET_KEY):
		return false
	local_world.strategy_data[Link.CITY_RESET_KEY] = marker
	clear_pending()
	close_book()
	_start_opening()
	game._save_ok = game.store.save(local_world)
	return true


## Lit le carnet de la cité. L’accueil d’Iris (phase « welcome ») attendait un nom sur sa carte :
## le parcours commence désormais directement ; le nom se change depuis la fiche de la capitale.
func _load_state() -> void:
	state = local_world.strategy_data.get(KEY, {})
	if state.get("phase") == "welcome":
		state["phase"] = "guided"
	for key: String in RETIRED_KEYS:
		state.erase(key)


func mount() -> void:
	normal_host = game.shell._status.get_parent()
	_top_help = Ui.row(0)
	_top_help.name = "AideEcran"
	_top_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_help.alignment = BoxContainer.ALIGNMENT_END
	normal_host.add_child(_top_help)
	normal_host.move_child(_top_help, game.shell._status.get_index())
	help_button = _help_button()
	help_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_top_help.add_child(help_button)
	help_button.pressed.connect(func() -> void: open_help(current_topic))


func _help_button() -> Button:
	var button := Ui.button("?")
	button.custom_minimum_size = Vector2(49, 49)
	button.accessibility_name = Text.HELP
	return button


func add_deposit_help(row: Container) -> void:
	add_context_help(row, "deposit", true)


func add_context_help(row: Container, topic: String, on_paper := false) -> void:
	var button := Fiche.icon_button("?", Text.HELP) if on_paper else _help_button()
	button.accessibility_name = "%s · %s" % [Text.HELP, Text.PAGES[topic][0]]
	button.pressed.connect(open_help.bind(topic))
	row.add_child(button)


func _persist(with_order := false) -> void:
	local_world.strategy_data[KEY] = state
	if game.demo_city:
		return
	if game._remote_play:
		# La vallée reste autoritaire sur sa cité. Le carnet appartient à cet appareil.
		game._save_ok = game.store.save(local_world)
	elif not with_order:
		game._save()


func clear_pending() -> void:
	pending.clear()


func leave_valley() -> void:
	clear_pending()


func receive_reply(result: Dictionary, caravan_reply: bool) -> void:
	if result.is_empty():
		return
	if caravan_reply:
		accept_result(["caravane"], result)
	else:
		accept_result(pending, result)
		clear_pending()


func accept_result(order: Array, result: Dictionary) -> void:
	if not result.get("ok", false):
		return
	var step := step_id()
	var target: String = state.get("deposit_target", "")
	if step == "assign":
		target = Route.assignment_site(game.world, state)
	if step == "assign" and order == ["release_worker", target]:
		if target == "futaie":
			state["futaie_released"] = true
		_persist(true)
		return
	if not Route.matches(step, order, target):
		return
	match step:
		"build_futaie": state["opening_job"] = Route.chosen_construction(game.world, order)
		"claim":
			state["claimed"] = order[2]
			state["deposit_target"] = order[2]
		"battle":
			state["battle_review"] = true
			state["battle_review_in_valley"] = game._remote_play
			_persist(true)
			return
		"caravan": state["phase"] = "done"
	state["step"] = int(state["step"]) + 1
	_persist(true)


func step_id() -> String:
	var i := int(state.get("step", 0))
	var steps := _steps()
	if state.get("phase") == "guided" and i >= 0 and i < steps.size() \
			and (not state.get("battle_review", false) or _review_in_this_city()):
		return steps[i][0]
	return ""


func _steps() -> Array:
	if state.get("route", 1) == ROUTE:
		return Text.STEPS
	return Text.OPENING_V1_STEPS if state.get("opening", false) else Text.LEGACY_STEPS


func _review_in_this_city() -> bool:
	# Les anciens carnets passaient à « valley_later » dès le départ en solo.
	return state.get("battle_review_in_valley", state.get("phase") == "guided") == game._remote_play


func _awaits_battle_result(site: String) -> bool:
	return site == Route.ENCOUNTER and state.get("battle_review", false) \
		and _review_in_this_city()


func battle_result_opened(site: String) -> void:
	if not _awaits_battle_result(site):
		return
	if step_id() == "battle":
		state["step"] = int(state["step"]) + 1
	state.erase("battle_review")
	state.erase("battle_review_in_valley")
	if not game._remote_play and state.get("phase") != "done":
		state["phase"] = "valley_later"
	_persist()


func refresh() -> void:
	if help_button == null:
		return
	if not game._remote_play and local_world != game.world:
		local_world = game.world
		_load_state()
	if state.get("phase") == "valley_later" and game._remote_play and not state.get("battle_review", false):
		state["phase"] = "guided"
		_persist()
	elif step_id() == "caravan" and not game._remote_play:
		state["phase"] = "valley_later"
		_persist()
	current_topic = Route.topic(game)
	if not game.live_updates.has(_follow_city):
		game.live_updates.append(_follow_city)
	_follow_city()
	_place_help()
	if is_instance_valid(book):
		game.move_child(book, -1)


## Fait avancer le carnet sur l’état réel de la cité : un chantier, une serre, une étude ou des gardes
## obtenus autrement que par l’action guidée valident aussi leur étape.
func _follow_city() -> void:
	var step := step_id()
	if step == "build_futaie":
		var job := Route.active_construction(game.world)
		if job.is_empty():
			job = Route.occupied_construction(game.world)
		if not job.is_empty():
			state["opening_job"] = job
			state["step"] = int(state["step"]) + 1
			_persist()
	if step_id() == "upgrade" and state.get("route", 1) == ROUTE and Route.upgrade_started(game.world):
		state["step"] = int(state["step"]) + 1
		_persist()
	if step_id() == "academy" and (game.world.building_level("academie") >= 2
			or not game.world.construction_at("academie").is_empty()):
		state["step"] = int(state["step"]) + 1
		_persist()
	if step_id() == "pillagers" and Route.pillagers_done(game.world):
		state["step"] = int(state["step"]) + 1
		_persist()
	if (step == "build_serre" and game.world.building_level("serre") > 0) \
			or (step == "research" and state.get("opening", false) and (Route.RESEARCH in game.world.acquired_technologies() \
				or game.world.research_in_progress().get("id") == Route.RESEARCH)):
		state["step"] = int(state["step"]) + 1
		_persist()
	if step_id() == "recruit":
		var guard := Strategy.unit_status(game.world, Route.GUARD)
		if guard["training"] or int(guard["count"]) >= Strategy.GUIDED_GUARD_COUNT:
			state["step"] = int(state["step"]) + 1
			_persist()
	if step_id() == "deposit":
		var preferred: String = state.get("claimed", Route.FIRST_CELL)
		var target := Route.deposit_target(game.world, Route.territory(game), preferred)
		if target != state.get("deposit_target", ""):
			state["deposit_target"] = target
			_persist()
	_highlight(false)


func _place_help() -> void:
	var header: Container = _top_help
	if game.heroes._hero_gallery != null:
		header = game.heroes._hero_gallery.help_row
	elif game.settlement.is_open():
		header = game.settlement.help_row
	elif game.shell.sheet.visible and (game.view != "diplomatie" or not game._resource_open.is_empty()):
		header = game.shell.help_host()
	if help_button.get_parent() != header:
		help_button.reparent(header, false)
	# Écrans Territoires et Cité épurés : pas de « ? » sur la carte ni sur la cité ; le Grimoire reste dans
	# les Réglages (⚙ → Aide) et les fiches.
	_top_help.visible = header == _top_help and game.view not in ["territoires", "cité", "diplomatie"]


func release_gallery(gallery: Control) -> void:
	if gallery.is_ancestor_of(help_button):
		help_button.reparent(_top_help, false)


func resume_action_label() -> String:
	var battle := Strategy.battle(game.world)
	if _awaits_battle_result(battle.get("site", "")):
		return Text.SEE_RESULT if battle.has("report") else Text.REVIEW
	var step := step_id()
	if step.is_empty():
		return ""
	var lesson := Route.lesson(game, _steps()[int(state["step"])], state)
	match step:
		"upgrade":
			return "Améliorer la futaie"
		"build_futaie":
			return "Construire la Futaie" if state.get("route", 1) == ROUTE else lesson[1]
		"academy":
			return "Agrandir l’Académie"
		"pillagers":
			return "Chasser les pillards" if FirstSteps.threatening(game.world) else ""
		"build_serre":
			return "Construire la serre lunaire"
		"assign":
			if lesson[1] in [Text.SEE_WORK, Text.SEE_FREE_PLOT]:
				return lesson[1]
			var site := Route.assignment_site(game.world, state)
			var command := "Retirer des travailleurs" if Route.assignment_order(game.world, site)[0] == "release_worker" \
				else "Affecter des travailleurs"
			return command + " à la futaie" if site == "futaie" else command + " · " + Route.site_name(game.world, site)
		"claim":
			return Route.claim_action_label(game)
		"deposit":
			return "Affecter des travailleurs au gisement" if lesson[1] == "Voir le gisement" else lesson[1]
		"research":
			return "Lancer la recherche Sylviculture"
		"recruit":
			return "Affecter des travailleurs à la futaie" if lesson[1] == "Voir la population" else "Former les gardes"
		"battle":
			match lesson[1]:
				"Voir les unités": return "Former les gardes"
				"Voir Maëlys": return "Choisir Maëlys comme chef" if Strategy.hero_status(game.world, Route.HERO)["trained"] else "Former Maëlys"
				"Aller aux Lanternes": return "Engager le combat des Lanternes"
				_: return "Suivre la préparation du combat"
		"caravan":
			return "Envoyer une caravane"
	return ""


func resume_action() -> void:
	if _awaits_battle_result(Strategy.battle(game.world).get("site", "")):
		game.expedition.visit_lanterns()
	else:
		guide_to_action()


## Ouvre l’écran de l’étape en cours (reprise depuis la Chronique ou relance du tutoriel).
func guide_to_action() -> void:
	var step := step_id()
	Route.visit(game, step, state.get("deposit_target", ""), _lesson_action(), state)
	_follow_city()
	_reveal_action()


## Libellé de l’action de l’étape en cours (vide : aucune étape ou résultat de combat attendu).
func _lesson_action() -> String:
	var step := step_id()
	if step.is_empty() or _awaits_battle_result(Strategy.battle(game.world).get("site", "")):
		return ""
	return Route.lesson(game, _steps()[int(state["step"])], state)[1]


func _reveal_action() -> void:
	var tree := game.get_tree()
	# La fiche ajuste d’abord sa hauteur et restaure son défilement.
	await tree.process_frame
	await tree.process_frame
	if not is_instance_valid(game) or not game.is_inside_tree():
		return
	if step_id() == "deposit" and game.shell.sheet.visible:
		var caption: Control = game.shell.sheet.surface.find_child("SuiviDuRattachement", true, false)
		if caption != null and game.shell.scroll.is_ancestor_of(caption):
			game.shell.scroll.ensure_control_visible(caption)
	_highlight(true)


func _highlight(reveal: bool) -> void:
	if not is_instance_valid(game) or not game.is_inside_tree():
		return
	var target := _action_button()
	if is_instance_valid(outline) and outline.get_parent() != target:
		outline.free()
	if target == null:
		return
	if not is_instance_valid(outline):
		outline = Panel.new()
		outline.name = "CibleDuGuide"
		outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
		outline.add_theme_stylebox_override("panel", Ui.box(Color.TRANSPARENT, Ui.GOLD, 10, 0, 0, 3))
		target.add_child(outline)
		outline.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if reveal and game.shell.scroll.is_ancestor_of(target):
		game.shell.scroll.ensure_control_visible(target)


func _action_button() -> Button:
	var step := step_id()
	if step.is_empty() or _awaits_battle_result(Strategy.battle(game.world).get("site", "")):
		return null
	var scope: Control = game.heroes._hero_gallery if game.heroes._hero_gallery != null else game.shell.sheet.surface
	if not scope.is_visible_in_tree() or scope.get_meta("exiting", false):
		return null
	var action := _lesson_action()
	var target: String = state.get("deposit_target", "")
	var assignment: Array = []
	if step == "assign":
		var site := Route.assignment_site(game.world, state)
		assignment = ["upgrade", site] if action == Text.SEE_FREE_PLOT else Route.assignment_order(game.world, site)
	if step == "caravan" and not game.caravan._caravan_cargo.is_empty():
		var send: Button = game.caravan._caravan_submit
		return send if is_instance_valid(send) and send.is_visible_in_tree() and not send.disabled else null
	var wood_row := scope.find_child("Caravane_bois", true, false) if step == "caravan" else null
	for node in scope.find_children("*", "Button", true, false):
		var button := node as Button
		if not button.is_visible_in_tree() or button.disabled:
			continue
		var order: Array = button.get_meta("guide_order", [])
		match step:
			"build_futaie":
				if game.view == "cité" and game._resource_open.is_empty() and Route.matches(step, order, "") \
						and order[1] == game.city.selected_site:
					return button
				continue
			"assign":
				if order == assignment:
					return button
				continue
			"recruit":
				if action == "Voir la population":
					if order == ["assign_worker", "futaie"]:
						return button
					continue
			"caravan":
				if button.get_parent() == wood_row and button.get_meta("guide_cargo", false):
					return button
				continue
			"battle":
				if action == "Voir Maëlys" and order in [["train_hero", Route.HERO], ["select_hero", Route.HERO]]:
					return button
				if action == "Voir les unités" and order.slice(0, 2) == ["train_unit", Route.GUARD]:
					return button
				if action != "Aller aux Lanternes":
					continue
		if not Route.matches(step, order, target):
			continue
		return button
	return null


func skip() -> void:
	game.coach.skip_from_old_carnet()
	clear_pending()
	close_book()
	state = {"phase": "done", "skipped": true, "visits": state.get("visits", {})}
	_persist()
	refresh()


func restart() -> void:
	clear_pending()
	close_book()
	var opening: bool = game.world.building_level("serre") == 0 or game.world.building_level("futaie") == 0
	state = {"phase": "guided", "step": 0, "visits": state.get("visits", {}), "opening": opening}
	if opening:
		state["route"] = ROUTE
	_persist()
	guide_to_action()
	refresh()


func open_help(id: String) -> void:
	_mount_book()
	book.help(id)
	if state.has("visits") and not state["visits"].get(id, false):
		state["visits"][id] = true
		_persist()


## Ouvre le Grimoire sur son sommaire (écran Réglages, section Aide).
func open_book() -> void:
	_mount_book()
	book.index()


## Le guide accompagne la partie (parcours d’Iris en cours) : faux s’il est terminé ou passé.
func guiding() -> bool:
	return not state.is_empty() and state.get("phase") != "done"


func _mount_book() -> void:
	if not is_instance_valid(book):
		_feedback_draft = game.feedback.capture()
		var focus := game.get_viewport().gui_get_focus_owner()
		if focus != null:
			return_focus = weakref(focus)
		book = Book.new()
		game.add_child(book)
		fit_safe_area()
		book.closed.connect(close_book)
		book.guided_active = game.coach.active
		book.restart_requested.connect(game.coach.restart)
		book.skip_requested.connect(game.coach.skip)
		book.feedback_requested.connect(func() -> void: game.feedback.present(_feedback_draft))


func fit_safe_area() -> void:
	if is_instance_valid(book):
		book.add_theme_stylebox_override("panel", Ui.parchment(24, 21, game.safe_insets))


func close_book() -> void:
	if is_instance_valid(book):
		game.remove_child(book)
		book.queue_free()
		book = null
	_feedback_draft.clear()
	if return_focus != null:
		var former = return_focus.get_ref()
		if is_instance_valid(former) and former.is_visible_in_tree():
			former.grab_focus()
		elif help_button.is_visible_in_tree():
			help_button.grab_focus()
		return_focus = null
