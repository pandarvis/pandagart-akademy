extends "res://scripts/screens/screen.gd"
## Pages du conseil, intégrées à la fiche de la Chronique.

const Goals = preload("res://scripts/academy_goals.gd")
const GoalClock = preload("res://scripts/academy_goal_clock.gd")
const Rewards = preload("res://scripts/reward_presentation.gd")
const Portraits = preload("res://scripts/hero_portraits.gd")
const VIEWS := ["daily", "progress", "ceremony"]
const TITLE := "Grand Maître de l’Académie"

var _page := ""
var _badge: Panel
var _layout: Array = []
var _meters: Array[Dictionary] = []
var _target_prime := ""
var _selected_goal := ""
var _target_earned_id := ""
var _observed_world := 0
var _goal_states := {}
var _reward: Rewards.Ribbon


func mount() -> void:
	var tab: Button = context.shell._tab_buttons["chronique"]
	_badge = Panel.new()
	_badge.name = "GoalsRewardBadge"
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.add_theme_stylebox_override("panel", Ui.box(Ui.GOLD, Ui.INK, 7, 0, 0, 2))
	tab.add_child(_badge)
	_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_badge.offset_left = -24
	_badge.offset_right = -11
	_badge.offset_top = 7
	_badge.offset_bottom = 20
	_badge.hide()
	tab.pressed.connect(_show.bind(""))


func advance_daily(at: int, wall_time: int) -> Dictionary:
	return GoalClock.advance(context.territory_map(), {"1": game_world}, at, wall_time, at - wall_time)["1"]


func watch_rewards(baseline := false) -> void:
	var saved := Goals.state(game_world)
	var world_id := game_world.get_instance_id()
	var current := {}
	var titles := {}
	for card: Dictionary in saved.get("cards", []):
		var id: String = card["id"]
		var key := "%s/%s" % [saved["day"], id]
		current[key] = Goals.Daily.completed(card)
		titles[key] = Goals.Daily.CATALOG[id]["label"]
	current["conseil"] = saved.get("attained", false)
	titles["conseil"] = TITLE
	var completed := PackedStringArray()
	if not baseline and world_id == _observed_world:
		for key: String in current:
			if current[key] and _goal_states.has(key) and not _goal_states[key]:
				completed.append(titles[key])
	elif is_instance_valid(_reward):
		_reward.hide()
		_reward.queue_free()
	_observed_world = world_id
	_goal_states = current
	if completed.is_empty() or not context.shell.frame.is_visible_in_tree():
		return
	Ui.Motion.reward_pulse()
	if is_instance_valid(_reward):
		_reward.hide()
		_reward.queue_free()
	_reward = Rewards.Ribbon.new()
	var title := completed[0] if completed.size() == 1 else "%d objectifs du conseil" % completed.size()
	_reward.show_reward(context.shell._gain_layer, "Objectif atteint" if completed.size() == 1 else "Objectifs atteints",
		title, Ui.SEALS["action"], _reward_bounds, Rewards.MINT)


func _reward_bounds() -> Rect2:
	var layer: Control = context.shell._gain_layer
	if context.view == "cité":
		var clear: Rect2 = context.shell.stage_view_rect(false)
		if clear.size.x > 0.0:
			var stage = context.city.stage
			if is_instance_valid(stage) and is_instance_valid(stage.age_ribbon):
				# L’âge garde la première place, le conseil affiche sa confirmation au bas de la cité.
				clear.position.y += maxf(0.0, clear.size.y - 78.0 / Ui.point_scale(layer))
			return layer.get_global_transform().affine_inverse() * clear
	var bar: Rect2 = context.shell._resource_bar.get_global_rect()
	return layer.get_global_transform().affine_inverse() * Rect2(Vector2(bar.position.x, bar.end.y), bar.size)


func update_display() -> void:
	watch_rewards()
	_sync_badge()
	if context.view != "chronique":
		_page = ""
		_meters.clear()
		return
	if _page.is_empty() or not context._resource_open.is_empty():
		return
	if _layout != _layout_state():
		context.render(true)
		return
	if _page == "daily":
		var rows := Goals.daily_rows(game_world)
		for i in rows.size():
			_set_meter(_meters[i], rows[i]["progress"], rows[i]["target"])


func add_chronicle_links(parent: Container) -> void:
	_sync_badge()
	var reward := Goals.has_reward(game_world)
	var daily := action_button(parent, "Objectifs du jour", _show.bind("daily"), false, true)
	if reward:
		daily.accessibility_name = "Objectifs du jour, récompense disponible"
	var saved := Goals.state(game_world)
	var pending: bool = saved.get("attained", false) and not saved.get("celebrated", false)
	var progress := action_button(parent, TITLE, _show.bind("progress"), false, true)
	if pending:
		progress.accessibility_name = TITLE + ", cérémonie disponible"


func refresh() -> bool:
	if _page not in VIEWS:
		return false
	_sync_badge()
	var saved := Goals.state(game_world)
	if _page == "ceremony" and saved.get("celebrated", false):
		_page = "progress"
	elif _page == "progress" and saved.get("attained", false) and not saved.get("celebrated", false):
		_page = "ceremony"
	_layout = _layout_state()
	_meters.clear()
	var content: VBoxContainer = context.shell.options
	match _page:
		"daily":
			context.shell.heading("Objectifs du jour", "", "Conseil de l’Académie", Fiche.ACADEMY)
			_daily(content)
		"progress":
			context.shell.heading(TITLE, "", "Conseil de l’Académie", Fiche.ACADEMY)
			_progress(content)
		"ceremony":
			context.shell.heading("Cérémonie du conseil", "", "Conseil de l’Académie", Fiche.ACADEMY)
			_ceremony(content)
	if _page != "ceremony":
		action_button(content, "Retour à la Chronique", _show.bind(""), false, true)
	return true


func open_daily(target := "", earned_id := "") -> void:
	_target_prime = target
	_target_earned_id = earned_id
	_page = "daily"
	if context.view == "chronique":
		context._resource_open = ""
		context._feedback = ""
		context.render(false)
	else:
		context.navigate("chronique")


func _show(page: String) -> void:
	if context.view != "chronique" or _page == page:
		return
	_page = page
	_selected_goal = ""
	context._feedback = ""
	context.render(false)


func _sync_badge() -> void:
	if is_instance_valid(_badge):
		_badge.visible = Goals.has_reward(game_world)
		var notices := PackedStringArray(["Chronique"])
		if _badge.visible:
			notices.append("objectif à réclamer")
		if context.shell._chronicle_badge.visible:
			notices.append("nouvelles entrées")
		_badge.get_parent().accessibility_name = ", ".join(notices)


func _layout_state() -> Array:
	var saved := Goals.state(game_world)
	var pending: bool = saved.get("attained", false) and not saved.get("celebrated", false)
	if _page != "daily":
		return [pending, Goals.progression(game_world, context.territory_map(), context.territory_seat())]
	var layout := [saved.get("day", -1), Goals.quest(game_world)]
	for deed: Dictionary in Goals.hero_rows(game_world):
		layout.append([deed["hero"], deed.get("value", -1), deed.has("text")])
	for row: Dictionary in Goals.daily_rows(game_world):
		layout.append([row["id"], row["claimed"], row["ready"]])
	return layout


func _daily(parent: VBoxContainer) -> void:
	var greeting := _section(parent)
	greeting.add_child(Fiche.words("Professeure Iris Brindelune", "section", Fiche.GREEN))
	greeting.add_child(Fiche.words("« Le conseil de l’Académie vous demande… »"))
	greeting.add_child(Fiche.words("Nouveaux objectifs à minuit.", "caption", Fiche.SECONDARY))
	var ledger := _section(parent)
	var rows := Goals.daily_rows(game_world)
	var day := str(int(Goals.state(game_world).get("day", -1)))
	var target := _target_prime
	var earned_id := _target_earned_id
	_target_prime = ""
	_target_earned_id = ""
	if not target.is_empty() or not earned_id.is_empty():
		for objective: Dictionary in rows:
			var id: String = objective["id"]
			var row_earned_id := id if "/" in id else day + "/" + id
			if (not earned_id.is_empty() and earned_id == row_earned_id) or (earned_id.is_empty() and target == id):
				_selected_goal = id
				break
	if _selected_goal == "quest" and Goals.quest(game_world).is_empty():
		_selected_goal = ""
	if _selected_goal != "quest" and not rows.any(func(row: Dictionary) -> bool: return row["id"] == _selected_goal):
		_selected_goal = ""
		for objective: Dictionary in rows:
			if objective["ready"] and not objective["claimed"]:
				_selected_goal = objective["id"]
				break
		if _selected_goal.is_empty() and not rows.is_empty():
			_selected_goal = rows[0]["id"]
	for i in rows.size():
		if i > 0:
			ledger.add_child(Fiche.rule())
		var objective: Dictionary = rows[i]
		var id: String = objective["id"]
		var row_earned_id := id if "/" in id else day + "/" + id
		var reached_from_report := (not earned_id.is_empty() and earned_id == row_earned_id) or (earned_id.is_empty() and target == id)
		var destination := _daily_row(ledger, objective)
		if id == _selected_goal:
			_daily_detail(destination, objective, day)
		if reached_from_report:
			_reveal_prime(destination)
	if rows.is_empty():
		ledger.add_child(Fiche.words("Le conseil prépare vos objectifs.", "body", Fiche.SECONDARY))
	_quest(parent)
	_hero_deeds(parent)


func _daily_row(parent: VBoxContainer, objective: Dictionary) -> VBoxContainer:
	var entry := Ui.stack(4)
	parent.add_child(entry)
	var id: String = objective["id"]
	var state := "Réclamé" if objective["claimed"] else ("Récompense disponible" if objective["ready"] else "À faire")
	entry.add_child(Fiche.selection(objective["label"], "Objectif_" + id.replace("/", "_"),
		_selected_goal == id, _select_goal.bind(id)))
	entry.add_child(Fiche.words(state, "caption", Fiche.GREEN if objective["ready"] else Fiche.SECONDARY))
	_meters.append(_add_meter(entry, objective["progress"], objective["target"]))
	return entry


func _select_goal(id: String) -> void:
	_selected_goal = id
	context.render(true)


func _daily_detail(parent: VBoxContainer, objective: Dictionary, day: String) -> void:
	var reward := _reward_text(objective)
	parent.add_child(Fiche.fact("Récompense", reward, Fiche.GREEN))
	if objective["ready"] and not objective["claimed"]:
		var order := ["goal_claim", objective["id"], day]
		var claim := footer_action("Réclamer", context.submit_order.bind(order),
			func() -> String: return context.shell.action_reason(order))
		claim.accessibility_name = "%s. Réclamer %s" % [objective["label"], reward]


func _reveal_prime(entry: Control) -> void:
	var tree := context.get_tree()
	await tree.process_frame
	await tree.process_frame
	if is_instance_valid(entry) and entry.is_inside_tree():
		context.shell.scroll.ensure_control_visible(entry)


func _quest(parent: VBoxContainer) -> void:
	var chapter := Goals.quest(game_world)
	var section := _section(parent)
	section.add_child(Fiche.words("Quêtes de l’Académie", "section", Fiche.GREEN))
	if chapter.is_empty():
		section.add_child(Fiche.words("Le registre des lanternes est complet.", "body", Fiche.GREEN))
		return
	section.add_child(Fiche.selection(chapter["name"], "Quete_" + String(chapter["id"]),
		_selected_goal == "quest", _select_goal.bind("quest")))
	if not chapter["unlocked"]:
		section.add_child(Fiche.words("Académie niveau %s requis." % chapter["level"], "body", Fiche.SECONDARY))
		return
	section.add_child(Fiche.words(chapter["story"]))
	if not chapter["ready"]:
		section.add_child(Fiche.words(chapter["hint"], "body", Fiche.SECONDARY))
		return
	section.add_child(Fiche.words(_reward_text(chapter), "caption", Fiche.GREEN))
	var order := ["academy_quest", chapter["id"]]
	if _selected_goal == "quest" or not context.shell.footer.visible:
		footer_action(chapter["action"], context.submit_order.bind(order),
			func() -> String: return context.shell.action_reason(order))


func _progress(parent: VBoxContainer) -> void:
	var progress := Goals.progression(game_world, context.territory_map(), context.territory_seat())
	var rank: int = progress["rank"]
	var current := _section(parent)
	var banner := Ui.row(10)
	current.add_child(banner)
	banner.add_child(Ui.icon("academie", 30))
	banner.add_child(Fiche.words(Goals.TITLES[rank], "title", Fiche.GREEN))

	var conditions := _section(parent)
	for condition: Dictionary in progress["rows"]:
		var row := Ui.row(8)
		conditions.add_child(row)
		var done: bool = condition["value"] >= condition["target"]
		row.add_child(Ui.icon("check" if done else condition["icon"], 20, Ui.MOSS if done else Ui.GOLD))
		var item := Ui.stack(3)
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(item)
		item.add_child(Fiche.words(condition["label"]))
		_add_meter(item, condition["value"], condition["target"])

	var titles := _section(parent)
	titles.add_child(Fiche.words("Titres honorifiques", "section", Fiche.GREEN))
	var milestones := ["Fondation de la cité", "Académie 2 et 1 recherche",
		"Académie 4, %d recherches et 2 bourgs" % ceili(float(progress["rows"][1]["target"]) / 2.0),
		"Les quatre conditions remplies"]
	for i in Goals.TITLES.size():
		var line := Ui.row(7)
		titles.add_child(line)
		line.add_child(Ui.icon("check" if i <= rank else "lock", 16, Ui.MOSS if i <= rank else Ui.MUTED))
		var label := Fiche.words("%s · %s" % [Goals.TITLES[i], milestones[i]], "caption", Fiche.INK if i == rank else Fiche.SECONDARY)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(label)


func _ceremony(parent: VBoxContainer) -> void:
	var ceremony := _section(parent)
	ceremony.add_child(Ui.texture_icon(Ui.NAV_EMBLEMS["chronique"], 84))
	var title := Fiche.words(TITLE, "title", Fiche.GREEN)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ceremony.add_child(title)
	var speech := Fiche.words("Les lanternes s’allument dans les bourgs. Au nom du conseil, Iris Brindelune vous remet les insignes de Grand Maître.")
	speech.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ceremony.add_child(speech)
	var order := ["academy_ceremony"]
	footer_action("Poursuivre la partie", context.submit_order.bind(order),
		func() -> String: return context.shell.action_reason(order))


func _section(parent: VBoxContainer) -> VBoxContainer:
	parent.add_child(Fiche.rule())
	var content := Ui.stack(6)
	parent.add_child(content)
	return content


func _add_meter(parent: VBoxContainer, value: int, target: int) -> Dictionary:
	var meter := {"label": Fiche.words("", "caption", Fiche.SECONDARY), "bar": Ui.progress_bar()}
	parent.add_child(meter["label"])
	parent.add_child(meter["bar"])
	Fiche.style_progress(meter["bar"])
	_set_meter(meter, value, target)
	return meter


func _set_meter(meter: Dictionary, value: int, target: int) -> void:
	meter["label"].text = "%d / %d" % [mini(value, target), target]
	meter["bar"].max_value = target
	meter["bar"].value = value
	meter["bar"].accessibility_name = "Objectif · " + meter["label"].text


func _reward_text(spec: Dictionary) -> String:
	return "+%d %s" % [spec["amount"], game_world.resource_name(spec["good"]).to_lower()]


## Héros à mériter : chaque héros d’événement pas encore arrivé, son indice et sa progression mesurable.
func _hero_deeds(parent: VBoxContainer) -> void:
	var deeds := Goals.hero_rows(game_world)
	if deeds.is_empty():
		return
	var section := _section(parent)
	section.name = "HerosAMeriter"
	section.add_child(Fiche.words("Héros à mériter", "section", Fiche.GREEN))
	section.add_child(Fiche.words("Ils ne se forment pas : chacun rejoint l’Académie sur un exploit, une seule fois.",
		"caption", Fiche.SECONDARY))
	for deed: Dictionary in deeds:
		var row := Ui.row(10)
		row.name = "Exploit_" + String(deed["hero"])
		section.add_child(row)
		var portrait := Portraits.icon(deed["hero"], 44)
		Portraits.set_grey(portrait, 1.0)
		portrait.accessibility_name = deed["name"]
		row.add_child(portrait)
		var item := Ui.stack(2)
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(item)
		item.add_child(Fiche.words(deed["name"]))
		var hint := String(deed["hint"])
		item.add_child(Fiche.words(hint.left(1).to_upper() + hint.substr(1), "caption", Fiche.SECONDARY))
		if deed.has("target"):
			_add_meter(item, int(deed["value"]), int(deed["target"]))
		elif deed.has("text"):
			item.add_child(Fiche.words(deed["text"], "caption", Fiche.RED))
