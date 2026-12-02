extends Control

signal action_requested(action: Dictionary)
signal dismissed

const Ui = preload("res://scripts/ui.gd")
const Format = preload("res://scripts/ui_format.gd")
const Report = preload("res://scripts/absence_report.gd")

var refresh_invitations: Callable
var _report: Dictionary
var _close: Button
var _duration: Label
var _scroll: ScrollContainer
var _rows: VBoxContainer
var _toggle: Button
var _primary: Button
var _expanded := false
var _next_invitation_check := 0


func _ready() -> void:
	name = "BilanAbsence"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color("#081418cf")
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.offset_left = 14
	margin.offset_right = -14
	margin.offset_top = 18
	margin.offset_bottom = -18
	add_child(margin)
	var paper := Ui.panel(Ui.box(Ui.SHEET, Ui.EDGE, 19, 14, 14))
	margin.add_child(paper)
	var content := Ui.stack(8)
	paper.add_child(content)
	var header := Ui.row(8)
	content.add_child(header)
	var title := Ui.label("Pendant votre absence", 34, Ui.TEXT, true, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_close = Ui.button("Fermer")
	_close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_close)
	_close.pressed.connect(close)
	_duration = Ui.label("", 15, Ui.MUTED, false, true)
	content.add_child(_duration)
	content.add_child(Ui.Motion.StemRule.new())

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	content.add_child(_scroll)
	_rows = Ui.stack(7)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_rows)

	_toggle = Ui.button("Voir tout")
	content.add_child(_toggle)
	_toggle.pressed.connect(_toggle_rows)
	content.add_child(Ui.rule())
	content.add_child(Ui.label("Action conseillée", 15, Ui.MUTED))
	_primary = Ui.button("", true)
	content.add_child(_primary)
	_primary.pressed.connect(func() -> void: _follow(_report["recommendation"]))
	hide()
	set_process(false)


func present(report: Dictionary) -> void:
	_report = report
	_expanded = false
	_duration.text = "%s d’absence" % Format.duration(report["seconds"])
	if report["simulated_seconds"] < report["seconds"]:
		_duration.text += " · %s rattrapées" % Format.duration(report["simulated_seconds"])
	_primary.text = report["recommendation"]["label"]
	_fill_rows()
	show()
	_next_invitation_check = 0
	set_process(refresh_invitations.is_valid())
	_scroll.set_deferred("scroll_vertical", 0)
	_close.grab_focus()


func close() -> void:
	if not visible:
		return
	var focused := get_viewport().gui_get_focus_owner()
	if is_instance_valid(focused) and is_ancestor_of(focused):
		focused.release_focus()
	hide()
	set_process(false)
	dismissed.emit()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if now >= _next_invitation_check:
		_next_invitation_check = now + 500
		_refresh_invitation_rows()


func _refresh_invitation_rows() -> bool:
	if not refresh_invitations.is_valid():
		return false
	var current: Dictionary = refresh_invitations.call(_report)
	if current == _report:
		return false
	_report = current
	_primary.text = _report["recommendation"]["label"]
	_fill_rows()
	return true


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _toggle_rows() -> void:
	_expanded = not _expanded
	_fill_rows()
	if not _expanded:
		_scroll.set_deferred("scroll_vertical", 0)


func _fill_rows() -> void:
	for child in _rows.get_children():
		child.free()
	var count := 0
	var buttons: Array[Button] = [_close]
	for section: Dictionary in _report["sections"]:
		var title_added := false
		for row: Dictionary in section["rows"]:
			count += 1
			if not _expanded and count > Report.PREVIEW_LIMIT:
				continue
			if not title_added:
				if not _rows.get_children().is_empty():
					_rows.add_child(Ui.rule())
				var color := Ui.ALERT if section["id"] == "menaces" else Ui.GOLD
				_rows.add_child(Ui.label(section["title"], 20, color, true))
				title_added = true
			buttons.append(_add_row(row))
	if count == 0:
		_rows.add_child(Ui.label("Aucun événement à signaler pendant cette absence.", 16, Ui.MUTED, false, true))
	_toggle.visible = count > Report.PREVIEW_LIMIT
	_toggle.text = "Réduire le bilan" if _expanded else "Voir tout"
	if _toggle.visible:
		buttons.append(_toggle)
	buttons.append(_primary)
	for index in buttons.size():
		buttons[index].focus_next = buttons[index].get_path_to(buttons[(index + 1) % buttons.size()])
		buttons[index].focus_previous = buttons[index].get_path_to(buttons[posmod(index - 1, buttons.size())])


func _add_row(entry: Dictionary) -> Button:
	var row := Ui.row(8)
	row.name = "EvenementAbsence"
	_rows.add_child(row, true)
	var words := Ui.stack(1)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	words.add_child(Ui.label(entry["title"], 17, Ui.TEXT, false, true))
	if not String(entry["detail"]).is_empty():
		words.add_child(Ui.label(entry["detail"], 14, Ui.MUTED, false, true))
	var action: Dictionary = entry["action"]
	var button := Ui.button(action["label"])
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 13)
	button.accessibility_name = "%s · %s" % [action["label"], entry["title"]]
	row.add_child(button)
	button.pressed.connect(_follow.bind(action))
	return button


func _follow(action: Dictionary) -> void:
	if action["label"] == "Voir l’invitation" and _refresh_invitation_rows():
		return
	close()
	action_requested.emit(action)
