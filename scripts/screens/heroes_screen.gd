extends "res://scripts/screens/screen.gd"

const Strategy = preload("res://scripts/strategy.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Portraits = preload("res://scripts/hero_portraits.gd")
const HeroGallery = preload("res://scripts/hero_gallery.gd")
const Familiar = preload("res://scripts/screens/hero_familiar.gd")
const Loadout = preload("res://scripts/army_loadout.gd")
const Stats = preload("res://scripts/army_stats.gd")
const Relics = preload("res://scripts/relic_catalog.gd")
const BONUSES = preload("res://scripts/screens/workshop_controls.gd").BONUSES
const Format = preload("res://scripts/ui_format.gd")
const Arrival = preload("res://scripts/screens/hero_arrival.gd")
const Presentation = preload("res://scripts/screens/hero_presentation.gd")
const FirstSteps = preload("res://scripts/first_steps.gd")
const AbsenceTracker = preload("res://scripts/absence_tracker.gd")
const Progress = preload("res://scripts/hero_progress.gd")
const Rewards = preload("res://scripts/reward_presentation.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const PRESENTATIONS_KEY := "hero_presentations"
const VALLEY_PRESENTATIONS_KEY := "hero_presentations_valley"


var _hero_gallery: HeroGallery
var _hero_page := ""
var _choosing_hero := false
var _requested_hero := ""
var _editing_artifact := false
var _artifact_choice := ""
## Scène d’arrivée ouverte, s’il y en a une.
var arrival: CanvasLayer
## Héros déjà présents dans la partie observée : seuls les nouveaux venus ont leur scène d’arrivée.
var _known_heroes := {}
var _known_world := 0
var _known_academy := 0
## Héros en formation lors de la dernière observation.
var _training_heroes := {}
var _presentations: Array[String] = []
## Héros verrouillés (niveau d’Académie insuffisant) lors de la dernière observation de la partie.
var _locked_heroes := {}
var _locked_world := 0
## Héros débloqués pendant la session dont la carte n’a pas encore joué son passage aux couleurs.
var _fresh_unlocks: Array[String] = []
## Niveau de chaque héros formé à la dernière observation de la partie (passages de niveau et de rang).
var _known_levels := {}
var _levels_world := 0
## Passages de rang à saluer par la scène d’arrivée : [héros, rang].
var _rank_ups: Array[Array] = []
## Bandeau du dernier passage de niveau, s’il est encore affiché.
var level_ribbon: Rewards.Ribbon
## Texte du dernier bandeau de passage de niveau (accessibilité et tests).
var last_level_announce := ""


## Suit les héros débloqués par une montée de niveau de l’Académie. Comme pour les arrivées, la
## première observation d’une partie mémorise l’état sans rien animer.
func watch_unlocks() -> Dictionary:
	var states := HeroGallery.states_for(game_world)
	var locked := {}
	for id: String in states:
		# Verrouillé par le niveau d’Académie ou en attente d’un exploit : les deux passent aux couleurs.
		# Un héros perdu (quête) reste grisé : il ne compte pas comme débloqué.
		if states[id]["state"] in ["locked", "event", "lost"]:
			locked[id] = true
	var world_id := game_world.get_instance_id()
	if world_id != _locked_world:
		_locked_world = world_id
		_fresh_unlocks.clear()
	else:
		for id: String in _locked_heroes:
			if not locked.has(id) and id not in _fresh_unlocks:
				_fresh_unlocks.append(id)
	_locked_heroes = locked
	return states


## La première observation sert de point de départ, y compris pour les anciennes sauvegardes.
## On présente ensuite les héros nouvellement accessibles et ceux qui rejoignent la troupe.
func watch_arrivals(present := true) -> void:
	watch_unlocks()
	watch_progress()
	var trained := {}
	var data: Dictionary = game_world.strategy_data
	var roster: Variant = data.get("heroes")
	if roster is Dictionary:
		for id: String in roster:
			if roster[id] == true and Catalog.HEROES.has(id):
				trained[id] = true
	var training := {}
	var queue: Variant = data.get("training")
	if queue is Array:
		for job: Variant in queue:
			if job is Dictionary and job.get("kind") == "hero":
				training[str(job.get("id", ""))] = true
	var world_id := game_world.get_instance_id()
	var academy := game_world.building_level("academie")
	if world_id != _known_world:
		_known_world = world_id
		_known_academy = academy
		_known_heroes = trained
		_training_heroes = training
		dismiss_presentations()
		return
	var unlocked: Array[String] = []
	var gift := FirstSteps.welcome_hero(game_world)
	if not gift.is_empty() and trained.has(gift) and not _known_heroes.has(gift):
		unlocked.append(gift)
	# Niveau requis croissant, puis ordre du catalogue au sein d’un même palier.
	for level in range(_known_academy + 1, academy + 1):
		for id: String in Strategy.HEROES:
			if Strategy.HEROES[id].get("level", 0) == level:
				unlocked.append(id)
	var welcomed := HeroEvents.welcomed(game_world)
	for id: String in Strategy.HEROES:
		if trained.has(id) and not _known_heroes.has(id) and (_training_heroes.has(id) or id in welcomed):
			unlocked.append(id)
	_known_academy = academy
	_known_heroes = trained
	_training_heroes = training
	var fresh := _remember_presentations(unlocked)
	if not fresh.is_empty() and present and not context._background:
		if arrival is Presentation:
			arrival.enqueue(fresh)
		else:
			_presentations.append_array(fresh)
	_present_next_arrival()


## En vallée, seul le carnet de cet appareil change. L’instantané du serveur reste intact.
func _remember_presentations(unlocked: Array[String]) -> Array[String]:
	var fresh: Array[String] = []
	if unlocked.is_empty() or context.demo_city:
		return fresh
	var remote: bool = context._remote_play
	var local: World = context.tutorial.local_world if remote else game_world
	var notebooks: Dictionary = local.strategy_data.get(VALLEY_PRESENTATIONS_KEY, {})
	var city_key := ""
	var seen: Dictionary = local.strategy_data.get(PRESENTATIONS_KEY, {})
	if remote:
		var seat: String = context.territory_seat()
		var capital: String = context.territory_map()["seats"][seat]["capital"]
		city_key = "%s/%s/%s/%s" % [AbsenceTracker.valley_key(session._profile), seat, capital, game_world.founded_at]
		seen = notebooks.get(city_key, {})
	for id: String in unlocked:
		if not seen.has(id):
			seen[id] = true
			fresh.append(id)
	if fresh.is_empty():
		return fresh
	if remote:
		notebooks[city_key] = seen
		local.strategy_data[VALLEY_PRESENTATIONS_KEY] = notebooks
		context._save_ok = context.store.save(local)
	else:
		local.strategy_data[PRESENTATIONS_KEY] = seen
		context._save()
	return fresh


## Passages de niveau observés pendant la session (bataille, campagne, défense ou étude) : un bandeau
## pour un niveau, la scène d’arrivée avec l’insigne pour un rang. La première observation d’une partie
## mémorise les niveaux sans rien montrer.
func watch_progress() -> void:
	var levels := {}
	var roster: Variant = game_world.strategy_data.get("heroes")
	if roster is Dictionary:
		for id: String in Strategy.HEROES:
			if roster.get(id) == true:
				levels[id] = Strategy.hero_level(game_world, id)
	var world_id := game_world.get_instance_id()
	if world_id != _levels_world:
		_levels_world = world_id
		_known_levels = levels
		_rank_ups.clear()
		return
	var risen: Array[String] = []
	for id: String in levels:
		if _known_levels.has(id) and int(levels[id]) > int(_known_levels[id]):
			risen.append(id)
	var before := _known_levels
	_known_levels = levels
	for id: String in risen:
		var reached := Progress.rank_for(int(levels[id]))
		if reached > Progress.rank_for(int(before[id])):
			_rank_ups.append([id, reached])
		else:
			_announce_level(id, int(levels[id]))


## Petit bandeau « Niveau N » : il se fond seul, en fondu simple si « Réduire les animations ».
func _announce_level(id: String, level: int) -> void:
	if not context.shell.frame.is_visible_in_tree():
		return
	if is_instance_valid(level_ribbon):
		level_ribbon.hide()
		level_ribbon.queue_free()
	level_ribbon = Rewards.Ribbon.new()
	var hero_name: String = Strategy.HEROES[id]["name"]
	# Galerie ouverte : elle couvre l’écran, le bandeau passe au-dessus, sous son en-tête.
	var layer: Control = context.shell._gain_layer
	var bounds: Callable = context.goals._reward_bounds
	if is_instance_valid(_hero_gallery):
		layer = _gallery_ribbon_layer()
		bounds = _gallery_ribbon_bounds.bind(layer)
	level_ribbon.show_reward(layer, "Niveau %d" % level, hero_name + " gagne en expérience",
		Portraits.texture_for(id), bounds, Rewards.GOLD)
	level_ribbon.name = "PassageNiveau"
	last_level_announce = level_ribbon.accessibility_name


## Calque transparent au premier plan, au-dessus de la galerie plein écran.
func _gallery_ribbon_layer() -> Control:
	var layer := context.get_node_or_null("CalqueBandeauHeros") as Control
	if layer == null:
		layer = Control.new()
		layer.name = "CalqueBandeauHeros"
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		context.add_child(layer)
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	context.move_child(layer, -1)
	return layer


## Bande sous l’en-tête de la galerie, dans le repère du calque.
func _gallery_ribbon_bounds(layer: Control) -> Rect2:
	if not is_instance_valid(_hero_gallery):
		return Rect2(Vector2.ZERO, layer.size)
	var area := _hero_gallery.get_global_rect()
	var points := Ui.point_scale(layer)
	var band := Rect2(area.position + Vector2(0, (context.safe_insets.y + 86.0) / points), Vector2(area.size.x, 60.0 / points))
	return layer.get_global_transform().affine_inverse() * band


func _present_next_arrival() -> void:
	# Un récit de quête ouvert passe d’abord (Agathe engagée : la fin du récit, puis son arrivée).
	if context._background or is_instance_valid(arrival) or context.quests.story_open():
		return
	if not _presentations.is_empty():
		var scene := Presentation.new(_presentations.duplicate(), context.coach.active())
		_presentations.clear()
		scene.closed.connect(_presentation_closed)
		arrival = scene
	elif not _rank_ups.is_empty():
		var rank_up: Array = _rank_ups.pop_front()
		var scene := Arrival.new(rank_up[0], rank_up[1])
		scene.closed.connect(_arrival_closed)
		arrival = scene
	else:
		return
	context.cancel_pointer_gestures()
	Ui.Motion.reward_pulse()
	arrival.fit_safe_area(context.safe_insets)
	context.add_child(arrival)


func dismiss_presentations() -> void:
	_presentations.clear()
	if arrival is Presentation:
		var scene := arrival as Presentation
		arrival = null
		scene.closed.disconnect(_presentation_closed)
		scene.close()


func _presentation_closed(open_gallery: bool) -> void:
	arrival = null
	if open_gallery:
		_open_hero_gallery(false)
	elif not context._background:
		_present_next_arrival()
		if not is_instance_valid(arrival):
			context.quests.watch()


func _arrival_closed(_id: String) -> void:
	arrival = null
	_present_next_arrival()
	if not is_instance_valid(arrival):
		context.quests.watch()


func refresh() -> void:
	add_hero_choice(context.shell.options, "Ouvrir la galerie des héros", false)


func add_hero_choice(parent: Container, caption: String, choosing: bool) -> void:
	var id := Strategy.selected_hero(game_world)
	var hero: Dictionary = Catalog.HEROES.get(id, {})
	var row := Ui.row(10)
	parent.add_child(row)
	if not id.is_empty():
		var portrait := Portraits.icon(id, 62)
		portrait.name = "PortraitChef"
		portrait.accessibility_name = hero["name"]
		row.add_child(portrait)
	var words := Ui.stack(4)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	var paper: bool = context.shell.on_paper and context.shell.options.is_ancestor_of(row)
	var title: String = hero.get("name", "Héros à former")
	words.add_child(Fiche.words(title, "section") if paper else Ui.label(title, 24, Ui.TEXT, true, true))
	if not choosing and not id.is_empty():
		var message: String = Strategy.hero_status(game_world, id)["message"]
		words.add_child(Fiche.words(message, "caption", Fiche.GREEN) if paper else Ui.label(message, 14, Ui.MOSS, false, true))
		var level := HeroGallery.level_caption(Strategy.hero_progress(game_world, id))
		var level_line := Fiche.words(level, "caption", Fiche.SECONDARY) if paper else Ui.label(level, 14, Ui.MUTED, false, true)
		level_line.name = "NiveauChef"
		words.add_child(level_line)
	var open := Fiche.button(caption) if paper else Ui.button(caption)
	open.pressed.connect(_open_hero_gallery.bind(choosing))
	words.add_child(open)


func _open_hero_gallery(choosing: bool) -> void:
	if _hero_gallery == null:
		_hero_gallery = HeroGallery.new()
		context.add_child(_hero_gallery)
		_hero_gallery.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fit_safe_area()
		_hero_gallery.hero_opened.connect(_open_hero_detail)
		_hero_gallery.back_requested.connect(_back_from_heroes)
	_choosing_hero = choosing
	_hero_page = ""
	_editing_artifact = false
	context._feedback = ""
	context.render(true)


func fit_safe_area() -> void:
	if is_instance_valid(arrival):
		arrival.fit_safe_area(context.safe_insets)
	if is_instance_valid(_hero_gallery):
		_hero_gallery.add_theme_stylebox_override("panel", Ui.parchment(24, 21, context.safe_insets))


## Ouvre la fiche d’un héros dans la galerie, depuis une quête de la Chronique.
func open_hero(id: String) -> void:
	_open_hero_gallery(false)
	_open_hero_detail(id)


func _open_hero_detail(id: String) -> void:
	_hero_page = id
	_editing_artifact = false
	context._feedback = ""
	context.render(true)


func _back_from_heroes() -> void:
	if _editing_artifact:
		_editing_artifact = false
		context._feedback = ""
		context.render(true)
	elif _hero_page.is_empty():
		close_hero_gallery()
	else:
		_hero_page = ""
	_editing_artifact = false
	context._feedback = ""
	context.render(true)


func close_hero_gallery() -> void:
	if _hero_gallery == null:
		return
	context.tutorial.release_gallery(_hero_gallery)
	context.remove_child(_hero_gallery)
	_hero_gallery.queue_free()
	_hero_gallery = null
	_requested_hero = ""
	context.shell.frame.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if context.shell.sheet.visible:
		context.shell.sheet.surface.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED


func refresh_hero_gallery() -> void:
	if _hero_gallery == null:
		return
	var selected := Strategy.selected_hero(game_world)
	if not _requested_hero.is_empty() and _requested_hero == selected:
		close_hero_gallery()
		return
	if not _requested_hero.is_empty() and context._remote_play and session.state != "connected":
		context._feedback = session.message
		context._order_failed = true
	if context._order_failed:
		_requested_hero = ""
	context.shell.frame.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	context.shell.sheet.surface.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	var states := watch_unlocks()
	var fresh: Array[String] = []
	if _hero_page.is_empty():
		fresh = _fresh_unlocks.duplicate()
		_fresh_unlocks.clear()
	var footer := _hero_gallery.display(_hero_page, selected, _choosing_hero, show_hero_equipment, _familiar_for,
		states, fresh)
	if not _hero_page.is_empty():
		if _editing_artifact:
			_artifact_action(footer, _hero_page)
		else:
			_hero_actions(footer, _hero_page)


func _familiar_for(id: String) -> Control:
	var companion := Ui.stack(0)
	companion.custom_minimum_size.x = 94
	companion.size_flags_vertical = Control.SIZE_SHRINK_END
	var picture := Familiar.new()
	picture.setup(id)
	companion.add_child(picture)
	var caption := Fiche.words(Familiar.NAMES[id], "caption", Fiche.GREEN)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	companion.add_child(caption)
	return companion


func _hero_actions(footer: VBoxContainer, id: String) -> void:
	if not Strategy.HEROES.has(id):
		footer.add_child(Fiche.words("Réservé aux Royaumes humains", "caption", Fiche.SECONDARY))
		return
	if not context._feedback.is_empty():
		footer.add_child(Fiche.words(context._feedback, "caption", Fiche.RED if context._order_failed else Fiche.GREEN))
	var state := Strategy.hero_status(game_world, id)
	var spec: Dictionary = Strategy.HEROES[id]
	var first_name := String(spec["name"]).get_slice(" ", 0)
	if state["studying"]:
		footer.add_child(Fiche.words(state["message"], "body", Fiche.GREEN))
		_order_button(footer, "Rappeler " + first_name, ["recall_hero", id], func() -> String: return "", true)
		return
	if state["selected"]:
		footer.add_child(Fiche.words(state["message"], "body", Fiche.GREEN))
		if _choosing_hero:
			var keep := Fiche.button("Garder " + first_name, true)
			keep.size_flags_horizontal = Control.SIZE_SHRINK_END
			footer.add_child(keep)
			keep.pressed.connect(func() -> void:
				close_hero_gallery()
				context.render(true))
	elif state["trained"]:
		var order := ["select_hero", id]
		var deploy := Fiche.button("Choisir " + first_name, true)
		deploy.size_flags_horizontal = Control.SIZE_SHRINK_END
		deploy.set_meta("guide_order", order)
		var reason: String = context.shell.action_reason(order, func() -> String:
			return "" if state["can_select"] else state["message"])
		Fiche.availability(deploy, reason)
		if reason == "Envoi en cours":
			deploy.text = reason
			deploy.accessibility_name = reason
		footer.add_child(deploy)
		if not reason.is_empty() and reason != "Envoi en cours":
			footer.add_child(Fiche.words(reason, "caption", Fiche.RED))
		deploy.pressed.connect(func() -> void:
			if _choosing_hero:
				_requested_hero = id
			context.submit_order(order))
	elif state["training"]:
		context.workshop_controls.training_progress(footer, "Formation en cours", "hero", id)
	elif _hero_gallery.state_of(id) == "locked":
		# Verrouillé : pas de bouton de formation, seulement le niveau d’Académie à atteindre.
		var lock := Fiche.words("%s pour former %s." % [_hero_gallery.state_caption(id), first_name],
			"body", Fiche.SECONDARY)
		lock.name = "FormationVerrouillee"
		footer.add_child(lock)
	elif _hero_gallery.state_of(id) == "lost":
		# Héros de quête dénoncé : il ne reviendra pas dans cette partie.
		var gone := Fiche.words("%s a quitté l’Académie et ne la rejoindra plus dans cette partie." % first_name,
			"body", Fiche.SECONDARY)
		gone.name = "HerosPerdu"
		footer.add_child(gone)
	elif _hero_gallery.state_of(id) == "event" and state.get("quest", false):
		# Héros de quête : jamais de bouton « Former », une quête de l’Académie le fera venir… ou non.
		var deed := Fiche.words("%s ne se forme pas à l’Académie : une quête décidera de sa venue." % first_name,
			"body", Fiche.SECONDARY)
		deed.name = "ExploitAttendu"
		footer.add_child(deed)
	elif _hero_gallery.state_of(id) == "event":
		# Héros d’événement : jamais de bouton « Former », seulement l’exploit qui le fait venir.
		var deed := Fiche.words("%s ne se forme pas à l’Académie : un exploit de votre part l’y fera venir." % first_name,
			"body", Fiche.SECONDARY)
		deed.name = "ExploitAttendu"
		footer.add_child(deed)
	else:
		context.shell.folio_action(_hero_gallery.body(), footer, "Former " + first_name, spec["cost"], state["seconds"],
			["train_hero", id], _hero_blocker.bind(id), "La formation du héros commence.")
	# Étude à l’Académie : très lente, réservée à un héros qui ne mène pas la troupe.
	if state["trained"] and not _choosing_hero:
		_order_button(footer, "Mettre à l’étude", ["study_hero", id], Strategy.study_blocker.bind(game_world, id), false)


## Bouton d’ordre de la fiche (étude, rappel) : grisé avec sa raison quand l’ordre est impossible.
func _order_button(footer: VBoxContainer, caption: String, order: Array, blocker: Callable, primary: bool) -> Button:
	var button := Fiche.button(caption, primary)
	button.name = "Ordre_" + String(order[0])
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	button.set_meta("guide_order", order)
	var reason: String = context.shell.action_reason(order, blocker)
	Fiche.availability(button, reason)
	if reason == "Envoi en cours":
		button.text = reason
		button.accessibility_name = reason
	footer.add_child(button)
	if not reason.is_empty() and reason != "Envoi en cours":
		footer.add_child(Fiche.words(reason, "caption", Fiche.SECONDARY))
	button.pressed.connect(func() -> void: context.submit_order(order))
	return button


func _hero_blocker(id: String) -> String:
	var state := Strategy.hero_status(game_world, id)
	return "" if state["can_train"] else state["message"]


func show_hero_equipment(parent: VBoxContainer, hero: String) -> void:
	var current := Strategy.hero_artifact(game_world, hero)
	if Relics.ARTIFACTS.has(current):
		parent.add_child(Fiche.fact("Artefact porté", Relics.ARTIFACTS[current]["name"]))
		_artifact_comparison(parent, hero, "", current)
	else:
		parent.add_child(Fiche.words("Aucun artefact porté"))
	var available := PackedStringArray()
	for id: String in game_world.forged_items():
		if Relics.ARTIFACTS.has(id) and Relics.fits_hero(Relics.ARTIFACTS[id], hero):
			available.append(id)
	for id: String in available:
		var caption: String = Relics.ARTIFACTS[id]["name"]
		if id == current:
			caption += " · Porté"
		context.workshop_controls.choice(parent, "Artefact_" + id, caption, _editing_artifact and id == _artifact_choice,
			_select_artifact.bind(id))
	if available.is_empty():
		parent.add_child(Fiche.words("Aucun artefact compatible dans la réserve.", "caption", Fiche.SECONDARY))
	elif _editing_artifact and _artifact_choice != current:
		_artifact_comparison(parent, hero, current, _artifact_choice)


func _select_artifact(id: String) -> void:
	_editing_artifact = true
	_artifact_choice = id
	context._feedback = ""
	context.render(true)


func _artifact_action(footer: VBoxContainer, hero: String) -> void:
	if not context._feedback.is_empty():
		footer.add_child(Fiche.words(context._feedback, "caption", Fiche.RED if context._order_failed else Fiche.GREEN))
	var current := Strategy.hero_artifact(game_world, hero)
	var target := "" if _artifact_choice == current else _artifact_choice
	var verb: String = "Retirer l’artefact" if target.is_empty() else "Équiper " + Relics.ARTIFACTS[target]["name"]
	context.workshop_controls.action(_hero_gallery.body(), verb, ["equip_artifact", hero, target],
		Strategy.artifact_blocker.bind(game_world, hero, target), {}, 0, footer)


func _artifact_comparison(parent: VBoxContainer, hero: String, from: String, to: String) -> void:
	var context := Strategy.combat_context(game_world, hero)
	var prior := Loadout.context_for([], [from], {}, {"hero": hero, "technologies": context["technologies"],
		"weapons": context["weapons"]})
	var next := Loadout.context_for([], [to], {}, {"hero": hero, "technologies": context["technologies"],
		"weapons": context["weapons"]})
	parent.add_child(Fiche.words("Par combattant · %s" % ("sans → avec" if from.is_empty() else "actuel → après"),
		"caption", Fiche.SECONDARY))
	var changed := false
	for unit: String in Catalog.UNITS:
		var before := Stats.effective_unit(unit, prior)
		var after := Stats.effective_unit(unit, next)
		var values := PackedStringArray()
		for key: String in BONUSES:
			if not is_equal_approx(before[key], after[key]):
				values.append("%s %s → %s" % [BONUSES[key], Format.decimal(before[key]), Format.decimal(after[key])])
		if not values.is_empty():
			changed = true
			parent.add_child(Fiche.words(Catalog.UNITS[unit]["name"], "caption", Fiche.GREEN))
			parent.add_child(Fiche.words(" · ".join(values)))
	if not changed:
		parent.add_child(Fiche.words("Mêmes statistiques.", "caption", Fiche.SECONDARY))
