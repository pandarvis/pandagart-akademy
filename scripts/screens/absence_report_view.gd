extends Control

signal action_requested(action: Dictionary)

const Ui = preload("res://scripts/ui.gd")
const Fiche = preload("res://scripts/ui_fiche.gd")
const Format = preload("res://scripts/ui_format.gd")
const Report = preload("res://scripts/absence_report.gd")
const PAGE_INSET := Vector2(16, 24)
const SECTION_GAP := 12
const OBJECTIVE_VERBS := {"Produisez": "Produire", "Lancez": "Lancer", "Gagnez": "Gagner", "Livrez": "Livrer"}

var add_help: Callable
var refresh_invitations: Callable
var _report: Dictionary
var _margin: MarginContainer
var _paper: PanelContainer
var _help: Button
var _close: Button
var _title: Label
var _duration: Label
var _scroll: ScrollContainer
var _rows: VBoxContainer
var _scroll_hint: Label
var _toggle: Button
var _primary: Button
var _expanded := false
var _showing_battle_result := false
var _next_invitation_check := 0


func _ready() -> void:
	name = "BilanAbsence"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color("#081418cf")
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin.offset_left = PAGE_INSET.x
	_margin.offset_right = -PAGE_INSET.x
	_margin.offset_top = PAGE_INSET.y
	_margin.offset_bottom = -PAGE_INSET.y
	add_child(_margin)
	_paper = Ui.panel(Ui.parchment())
	Fiche.grain_paper(_paper)
	_paper.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_margin.add_child(_paper)
	var content := Ui.stack(SECTION_GAP)
	_paper.add_child(content)
	var header := Fiche.header("Pendant votre absence", "", null, close)
	Fiche.bind_header(header, Color("#60464c"))
	header.add_theme_constant_override("separation", 8)
	content.add_child(header)
	_title = header.find_child("Titre", true, false)
	_title.add_theme_font_size_override("font_size", 25)
	_duration = header.find_child("Contexte", true, false)
	_duration.show()
	_close = header.get_node("Fermer")
	if add_help.is_valid():
		add_help.call(header)
		_help = header.get_child(-1) as Button
		if _help != null and _help != _close:
			header.move_child(_help, _close.get_index())
			for state in Ui.BUTTON_TEXT_STATES:
				_help.add_theme_color_override(state, Color("#fff1cc"))
		else:
			_help = null
	content.add_child(Fiche.rule())

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	content.add_child(_scroll)
	_rows = Ui.stack(SECTION_GAP)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_rows)

	var scrollbar := _scroll.get_v_scroll_bar()
	scrollbar.add_theme_stylebox_override("scroll", Ui.box(Fiche.SOFT, Fiche.CLEAR, 3, 3))
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		scrollbar.add_theme_stylebox_override(state, Ui.box(Fiche.GREEN, Fiche.CLEAR, 3, 3))
	_scroll_hint = Fiche.words("Faites défiler pour voir la suite.", "caption", Fiche.SECONDARY)
	_scroll_hint.hide()
	content.add_child(_scroll_hint)

	_toggle = _secondary_button("Voir tout")
	_toggle.size_flags_horizontal = Control.SIZE_SHRINK_END
	content.add_child(_toggle)
	_toggle.pressed.connect(_toggle_rows)
	content.add_child(Fiche.rule())
	_primary = Fiche.button("", true)
	content.add_child(_primary)
	_primary.pressed.connect(_follow_primary)
	resized.connect(_queue_fit)
	_paper.minimum_size_changed.connect(_queue_fit)
	_rows.minimum_size_changed.connect(_queue_fit)
	hide()
	set_process(false)


func present(report: Dictionary) -> void:
	_report = report
	_showing_battle_result = false
	_expanded = false
	_title.text = "Pendant votre absence"
	_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_close.accessibility_name = "Fermer la fiche " + _title.text
	_duration.text = "%s d’absence" % Format.duration(report["seconds"])
	if report["simulated_seconds"] < report["seconds"]:
		_duration.text += " · %s rattrapées" % Format.duration(report["simulated_seconds"])
	_primary.text = report["recommendation"]["label"]
	_primary.accessibility_name = _primary.text
	_fill_rows()
	show()
	_queue_fit()
	_next_invitation_check = 0
	set_process(refresh_invitations.is_valid())
	_scroll.set_deferred("scroll_vertical", 0)
	_close.grab_focus()


func present_battle_result(title: String, detail: String, result: Dictionary) -> void:
	_showing_battle_result = true
	_title.text = title.get_slice(" · ", 1) if " · " in title else "Résultat du combat"
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_close.accessibility_name = "Fermer la fiche " + _title.text
	var verdict := title.get_slice(" · ", 0)
	_duration.text = verdict
	if int(result.get("duration", 0)) > 0:
		_duration.text += " · " + Format.duration(result["duration"])
	for child in _rows.get_children():
		child.free()
	_rows.add_child(Fiche.words(detail))
	if result.has("reward"):
		var reward: Dictionary = result["reward"]
		_rows.add_child(Fiche.words("Aucun butin" if reward.is_empty() else "Butin livré · " + Format.cost(reward), "body", Fiche.SECONDARY))
	_toggle.hide()
	_primary.text = "Revenir au bilan"
	_primary.accessibility_name = _primary.text
	_set_focus_order([])
	show()
	_queue_fit()
	_scroll.set_deferred("scroll_vertical", 0)
	_close.grab_focus()


func _queue_fit() -> void:
	_fit_to_content.call_deferred()


func _fit_to_content() -> void:
	if not visible:
		return
	var fixed_height := _paper.get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y
	var hint_height := _scroll_hint.get_combined_minimum_size().y + SECTION_GAP
	if _scroll_hint.visible:
		fixed_height -= hint_height
	var available := size.y - PAGE_INSET.y * 2 - fixed_height
	var desired := _rows.get_combined_minimum_size().y
	_scroll_hint.visible = desired > available
	if _scroll_hint.visible:
		available -= hint_height
	_scroll.custom_minimum_size.y = clampf(desired, 0, maxf(available, 0))
	# La hauteur du parchemin dépend aussi de la liste quand le bilan déborde.
	_paper.queue_sort()
	_margin.queue_sort()


func _follow_primary() -> void:
	if _showing_battle_result:
		present(_report)
	else:
		_follow(_report["recommendation"])


func close() -> void:
	if not visible:
		return
	var focused := get_viewport().gui_get_focus_owner()
	if is_instance_valid(focused) and is_ancestor_of(focused):
		focused.release_focus()
	hide()
	set_process(false)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if now >= _next_invitation_check:
		_next_invitation_check = now + 500
		_refresh_invitation_rows()


func _refresh_invitation_rows() -> bool:
	if _showing_battle_result or not refresh_invitations.is_valid():
		return false
	var current: Dictionary = refresh_invitations.call(_report)
	if current == _report:
		return false
	_report = current
	_primary.text = _report["recommendation"]["label"]
	_primary.accessibility_name = _primary.text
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
	var buttons: Array[Button] = []
	for section: Dictionary in _report["sections"]:
		var id: String = section["id"]
		var block: VBoxContainer
		for group: Array in _group_rows(section):
			count += 1
			if not _expanded and count > Report.PREVIEW_LIMIT:
				continue
			if block == null:
				if not _rows.get_children().is_empty():
					_rows.add_child(Fiche.rule())
				block = Ui.stack(8)
				_rows.add_child(block)
				var heading: String = Report.prime_heading(group.size()) if id == "objectifs" else section["title"]
				var color := Fiche.RED if id == "menaces" else Fiche.INK
				block.add_child(Fiche.chapter(heading, color))
			buttons.append(_add_row(block, id, group))
	if count == 0:
		_rows.add_child(Fiche.words("Aucun événement à signaler pendant cette absence.", "body", Fiche.SECONDARY))
	_toggle.visible = count > Report.PREVIEW_LIMIT
	_toggle.text = "Réduire le bilan" if _expanded else "Voir tout"
	_toggle.accessibility_name = _toggle.text
	_set_focus_order(buttons)
	_queue_fit()


func _set_focus_order(buttons: Array[Button]) -> void:
	buttons.push_front(_close)
	if _help != null:
		buttons.push_front(_help)
	if _toggle.visible:
		buttons.append(_toggle)
	buttons.append(_primary)
	for index in buttons.size():
		buttons[index].focus_next = buttons[index].get_path_to(buttons[(index + 1) % buttons.size()])
		buttons[index].focus_previous = buttons[index].get_path_to(buttons[posmod(index - 1, buttons.size())])


func _group_rows(section: Dictionary) -> Array[Array]:
	var rows: Array = section["rows"]
	if section["id"] in ["objectifs", "ressources"]:
		return [rows] if not rows.is_empty() else []
	var groups: Array[Array] = []
	for entry: Dictionary in rows:
		var index := groups.find_custom(func(group: Array) -> bool: return group[0]["action"] == entry["action"])
		if index < 0:
			groups.append([entry])
		else:
			groups[index].append(entry)
	return groups


func _add_row(parent: Container, section: String, entries: Array) -> Button:
	var action: Dictionary = entries[0]["action"]
	var row := Ui.row(12)
	row.name = "EvenementAbsence"
	parent.add_child(row, true)
	var words := Ui.stack(8)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(words)
	var caption := "Voir"
	var accessible: String = action["label"]
	match section:
		"objectifs":
			caption = "Récupérer" if entries.size() == 1 else "Voir les primes"
			action = Report.prime_action(entries)
			accessible = action["label"]
			_add_primes(words, entries)
		"ressources":
			caption = "Réserves"
			for entry: Dictionary in entries:
				_add_stock(words, entry)
		_:
			for entry: Dictionary in entries:
				var copy := Ui.stack(2)
				words.add_child(copy)
				copy.add_child(Fiche.words(entry["title"]))
				if not String(entry["detail"]).is_empty():
					copy.add_child(Fiche.words(entry["detail"], "caption", Fiche.SECONDARY))
			if entries.size() == 1:
				accessible += " · " + String(entries[0]["title"])
	var button := _secondary_button(caption)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.accessibility_name = accessible
	row.add_child(button)
	button.pressed.connect(_follow.bind(action))
	return button


func _secondary_button(caption: String) -> Button:
	var button := Fiche.button(caption)
	button.autowrap_mode = TextServer.AUTOWRAP_OFF
	Ui.button_surfaces(button, Ui.box(Fiche.CLEAR, Fiche.RULE, 7, 12, 3),
		Ui.box(Fiche.SOFT, Fiche.GREEN, 7, 12, 3))
	return button


func _add_primes(words: VBoxContainer, entries: Array) -> void:
	var objectives := PackedStringArray()
	for entry: Dictionary in entries:
		var detail: String = entry["detail"]
		var verb := detail.get_slice(" ", 0)
		if OBJECTIVE_VERBS.has(verb):
			detail = OBJECTIVE_VERBS[verb] + detail.substr(verb.length())
		objectives.append(detail)
	words.add_child(Fiche.words(" · ".join(objectives), "caption", Fiche.SECONDARY))


func _add_stock(words: VBoxContainer, entry: Dictionary) -> void:
	var stock := Ui.stack(4)
	words.add_child(stock)
	var gained: bool = entry["title"] == "Ressources gagnées"
	stock.add_child(Fiche.words("Gagnées" if gained else "Perdues", "caption", Fiche.SECONDARY))
	var changes: Dictionary = _report.get("gains" if gained else "losses", {})
	if changes.is_empty():
		stock.add_child(Fiche.words(entry["detail"], "caption", Fiche.SECONDARY))
		return
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 4)
	chips.add_theme_constant_override("v_separation", 4)
	stock.add_child(chips)
	for id: String in changes:
		var chip := Ui.panel(Ui.box(Color("#cee0c9") if gained else Color("#edd0b8"), Color("#a6aa89") if gained else Color("#c6957d"), 4, 6, 2, 1))
		chip.name = "Ressource_" + id
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chips.add_child(chip)
		var token := Ui.row(4)
		token.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(token)
		var emblem: Texture2D = Ui.RESOURCE_EMBLEMS.get(id)
		if emblem != null:
			token.add_child(Ui.texture_icon(emblem, 18))
		var amount := Fiche.words(Format.signed(float(changes[id]) * (1 if gained else -1)),
			"caption", Fiche.GREEN if gained else Fiche.RED)
		amount.autowrap_mode = TextServer.AUTOWRAP_OFF
		amount.accessibility_name = ("Gain de " if gained else "Perte de ") + Format.resource_amount(id, changes[id])
		if emblem == null:
			amount.text += " " + id
		token.add_child(amount)


func _follow(action: Dictionary) -> void:
	if action["label"] == "Voir l’invitation" and _refresh_invitation_rows():
		return
	close()
	action_requested.emit(action)
