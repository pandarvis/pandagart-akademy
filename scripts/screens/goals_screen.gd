extends "res://scripts/screens/screen.gd"
## Pages du conseil, intégrées à la fiche de la Chronique.

const Goals = preload("res://scripts/academy_goals.gd")
const GoalClock = preload("res://scripts/academy_goal_clock.gd")
const VIEWS := ["daily", "progress", "ceremony"]
const TITLE := "Grand Maître de l’Académie"

var _page := ""
var _badge: Panel
var _layout: Array = []
var _meters: Array[Dictionary] = []
var _target_prime := ""
var _target_earned_id := ""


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


func update_display() -> void:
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
	var daily := action_button(parent, "Objectifs du jour", _show.bind("daily"), reward)
	if reward:
		daily.accessibility_name = "Objectifs du jour, récompense disponible"
	var saved := Goals.state(game_world)
	var pending: bool = saved.get("attained", false) and not saved.get("celebrated", false)
	var progress := action_button(parent, TITLE, _show.bind("progress"), pending)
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
			context.shell.sheet_title.add_theme_font_size_override("font_size", 29)
			context.shell.heading("Objectifs du jour", "")
			_daily(content)
		"progress":
			context.shell.heading(TITLE, "")
			_progress(content)
		"ceremony":
			context.shell.heading("Cérémonie du conseil", "")
			_ceremony(content)
	if _page != "ceremony":
		action_button(content, "Retour à la Chronique", _show.bind(""))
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
	for row: Dictionary in Goals.daily_rows(game_world):
		layout.append([row["id"], row["claimed"], row["ready"]])
	return layout


func _daily(parent: VBoxContainer) -> void:
	var greeting := _panel(parent, Color("#243934"), Color("#577768"))
	greeting.add_child(Ui.label("Professeure Iris Brindelune", 23, Ui.GOLD, true, true))
	greeting.add_child(Ui.label("« Le conseil de l’Académie vous demande… »", 16, Ui.TEXT, false, true))
	greeting.add_child(Ui.label("Nouveaux objectifs à minuit.", 13, Ui.MUTED))
	var ledger := _panel(parent, Ui.PANEL, Ui.EDGE)
	var rows := Goals.daily_rows(game_world)
	var day := str(int(Goals.state(game_world).get("day", -1)))
	var target := _target_prime
	var earned_id := _target_earned_id
	_target_prime = ""
	_target_earned_id = ""
	for i in rows.size():
		if i > 0:
			ledger.add_child(Ui.rule())
		var objective: Dictionary = rows[i]
		var destination := _daily_row(ledger, objective, day)
		var id: String = objective["id"]
		var row_earned_id := id if "/" in id else day + "/" + id
		if (not earned_id.is_empty() and earned_id == row_earned_id) or (earned_id.is_empty() and target == id):
			_reveal_prime(destination)
	if rows.is_empty():
		ledger.add_child(Ui.label("Le conseil prépare vos objectifs.", 16, Ui.MUTED, false, true))
	_quest(parent)


func _daily_row(parent: VBoxContainer, objective: Dictionary, day: String) -> VBoxContainer:
	var entry := Ui.stack(7)
	parent.add_child(entry)
	entry.add_child(Ui.label(objective["label"], 21, Ui.TEXT, true, true))
	var row := Ui.row(12)
	entry.add_child(row)
	var details := Ui.stack(4)
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(details)
	var reward := _reward_text(objective)
	var reward_label := Ui.label(reward, 14, Ui.GOLD)
	details.add_child(reward_label)
	var meter := _add_meter(details, objective["progress"], objective["target"])
	_meters.append(meter)
	if objective["claimed"]:
		row.add_child(Ui.label("Réclamé", 14, Ui.MOSS))
	elif objective["ready"]:
		var claim := action_button(row, "Réclamer", context.submit_order.bind(["goal_claim", objective["id"], day]), true)
		claim.custom_minimum_size.y = 49
		claim.accessibility_name = "%s. Réclamer %s" % [objective["label"], reward]
	return entry


func _reveal_prime(entry: Control) -> void:
	var tree := context.get_tree()
	await tree.process_frame
	await tree.process_frame
	if is_instance_valid(entry) and entry.is_inside_tree():
		context.shell.scroll.ensure_control_visible(entry)


func _quest(parent: VBoxContainer) -> void:
	var chapter := Goals.quest(game_world)
	var section := _panel(parent, Ui.PANEL, Ui.EDGE)
	section.add_child(Ui.label("Quêtes de l’Académie", 25, Ui.GOLD, true))
	if chapter.is_empty():
		section.add_child(Ui.label("Le registre des lanternes est complet.", 15, Ui.MOSS, false, true))
		return
	section.add_child(Ui.label(chapter["name"], 21, Ui.TEXT, true, true))
	if not chapter["unlocked"]:
		section.add_child(Ui.label("Académie niveau %s requis." % chapter["level"], 15, Ui.MUTED))
		return
	section.add_child(Ui.label(chapter["story"], 16, Ui.TEXT, false, true))
	if not chapter["ready"]:
		section.add_child(Ui.label(chapter["hint"], 15, Ui.MUTED, false, true))
		return
	section.add_child(Ui.label(_reward_text(chapter), 14, Ui.GOLD))
	action_button(section, chapter["action"], context.submit_order.bind(["academy_quest", chapter["id"]]), true)


func _progress(parent: VBoxContainer) -> void:
	var progress := Goals.progression(game_world, context.territory_map(), context.territory_seat())
	var rank: int = progress["rank"]
	var current := _panel(parent, Color("#243934"), Color("#577768"))
	var banner := Ui.row(10)
	current.add_child(banner)
	banner.add_child(Ui.icon("academie", 30))
	banner.add_child(Ui.label(Goals.TITLES[rank], 32, Ui.GOLD, true))

	var conditions := _panel(parent, Ui.PANEL, Ui.EDGE)
	for condition: Dictionary in progress["rows"]:
		var row := Ui.row(8)
		conditions.add_child(row)
		var done: bool = condition["value"] >= condition["target"]
		row.add_child(Ui.icon("check" if done else condition["icon"], 20, Ui.MOSS if done else Ui.GOLD))
		var item := Ui.stack(3)
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(item)
		item.add_child(Ui.label(condition["label"], 17, Ui.TEXT, false, true))
		_add_meter(item, condition["value"], condition["target"])

	var titles := _panel(parent, Ui.PANEL, Ui.EDGE)
	titles.add_child(Ui.label("Titres honorifiques", 23, Ui.GOLD, true))
	var milestones := ["Fondation de la cité", "Académie 2 et 1 recherche",
		"Académie 4, %d recherches et 2 bourgs" % ceili(float(progress["rows"][1]["target"]) / 2.0),
		"Les quatre conditions remplies"]
	for i in Goals.TITLES.size():
		var line := Ui.row(7)
		titles.add_child(line)
		line.add_child(Ui.icon("check" if i <= rank else "lock", 16, Ui.MOSS if i <= rank else Ui.MUTED))
		var label := Ui.label("%s · %s" % [Goals.TITLES[i], milestones[i]], 14, Ui.TEXT if i == rank else Ui.MUTED, false, true)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(label)


func _ceremony(parent: VBoxContainer) -> void:
	var ceremony := _panel(parent, Color("#2c3b35"), Ui.GOLD)
	ceremony.add_child(Ui.texture_icon(Ui.NAV_EMBLEMS["chronique"], 84))
	var title := Ui.label(TITLE, 35, Ui.GOLD, true, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ceremony.add_child(title)
	var speech := Ui.label("Les lanternes s’allument dans les bourgs. Au nom du conseil, Iris Brindelune vous remet les insignes de Grand Maître.", 17, Ui.TEXT, false, true)
	speech.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ceremony.add_child(speech)
	action_button(ceremony, "Poursuivre la partie", context.submit_order.bind(["academy_ceremony"]), true)


func _panel(parent: VBoxContainer, fill: Color, edge: Color) -> VBoxContainer:
	var panel := Ui.panel(Ui.box(fill, edge, 12, 12, 10))
	parent.add_child(panel)
	var content := Ui.stack(7)
	panel.add_child(content)
	return content


func _add_meter(parent: VBoxContainer, value: int, target: int) -> Dictionary:
	var meter := {"label": Ui.label("", 13, Ui.MUTED), "bar": Ui.progress_bar()}
	parent.add_child(meter["label"])
	parent.add_child(meter["bar"])
	_set_meter(meter, value, target)
	return meter


func _set_meter(meter: Dictionary, value: int, target: int) -> void:
	meter["label"].text = "%d / %d" % [mini(value, target), target]
	meter["bar"].max_value = target
	meter["bar"].value = value


func _reward_text(spec: Dictionary) -> String:
	return "+%d %s" % [spec["amount"], game_world.resource_name(spec["good"]).to_lower()]
