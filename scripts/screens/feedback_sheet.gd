extends CanvasLayer

const Ui = preload("res://scripts/ui.gd")
const SafeArea = preload("res://scripts/safe_area.gd")
const Feedback = preload("res://scripts/feedback.gd")
const Store = preload("res://scripts/feedback_store.gd")
const Transfer = preload("res://scripts/feedback_transfer.gd")
const GuideRoute = preload("res://scripts/tutorial/route.gd")

const LAUNCH := "Envoyer un retour"
const PROMPT := "Qu'avez-vous remarqué ?"
const SENT := "Merci ! Votre retour est parti vers le Mac."
const QUEUED := "Merci ! Il partira à la prochaine connexion à la vallée."

var _panel: PanelContainer
var _scroll: ScrollContainer
var _preview: TextureRect
var _input: TextEdit
var _category: OptionButton
var _status: Label
var _send: Button
var _close: Button
var _timeout: Timer
var _return_focus: WeakRef
var _report := {}
var _png := PackedByteArray()
var _saved := false
var _keyboard_height := 0.0
var _transfer: Transfer

@onready var _game: Control = get_parent()


func _ready() -> void:
	name = "FicheRetour"
	layer = 10
	_transfer = _game._valley.feedback
	_transfer.delivered.connect(_delivered)
	_build()
	_close_sheet()


func add_launcher(parent: Container) -> void:
	var button := Ui.button(LAUNCH)
	button.pressed.connect(open)
	parent.add_child(button)


func capture() -> Dictionary:
	var viewport := _game.get_viewport()
	var image: Image
	if DisplayServer.get_name() != "headless":
		# La texture contient la dernière image affichée, tandis que la fiche est encore fermée.
		image = viewport.get_texture().get_image()
	var size := Vector2i(viewport.get_visible_rect().size) if image == null else image.get_size()
	var sheet := ""
	if _game.valley_screen.cold_reconnect_visible():
		sheet = "reconnexion_vallee"
	elif _game.chronicle.report_view.visible:
		sheet = "resultat_combat" if _game.chronicle.report_view._showing_battle_result else "bilan_absence"
	elif _game.heroes._hero_gallery != null:
		sheet = "galerie_héros"
	elif _game.settlement.is_open():
		sheet = "bourg/" + _game.settlement._settlement_id
	elif _game.shell.sheet.visible:
		sheet = _game.shell.detail_key()
		if _game.view == "chronique" and not _game.goals._page.is_empty():
			sheet += "/" + _game.goals._page
	var context := {"view": _game.view, "sheet": sheet, "topic": GuideRoute.topic(_game),
		"iris_step": _game.tutorial.step_id()}
	var seat: int = _game._valley_seat if _game._remote_play else 0
	var territory: Dictionary = _game.territory_map()["seats"][_game.territory_seat()]
	var report := Feedback.describe(context, _game.capital_name(), seat, _game.world,
		size, OS.get_name(), _build_version(), territory)
	return {"report": report, "image": image}


static func _build_version() -> String:
	var commit := OS.get_environment("PANDAGART_BUILD_COMMIT").strip_edges()
	if commit.is_empty():
		commit = String(ProjectSettings.get_setting("application/config/git_commit", "")).strip_edges()
	return String(ProjectSettings.get_setting("application/config/version", "1.0")) if commit.is_empty() else commit


func open() -> void:
	if not visible:
		present(capture())


func present(draft: Dictionary) -> void:
	if visible:
		return
	var focus := get_viewport().gui_get_focus_owner()
	_return_focus = weakref(focus) if focus != null else null
	_report = draft["report"].duplicate(true)
	_png = Feedback.reduce_capture(draft["image"])
	var picture := Image.new()
	_preview.texture = ImageTexture.create_from_image(picture) if not _png.is_empty() \
		and picture.load_png_from_buffer(_png) == OK else null
	_preview.visible = _preview.texture != null
	_input.clear()
	_input.editable = true
	_category.select(0)
	_category.disabled = false
	_send.show()
	_saved = false
	_scroll.scroll_vertical = 0
	_set_status("" if _preview.visible else "La capture est indisponible. Fermez la fiche et réessayez.", not _preview.visible)
	_sync_send_button()
	show()
	set_process(true)
	_fit()
	_close.grab_focus()


func _build() -> void:
	var overlay := Control.new()
	overlay.theme = _game.theme
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color("#081418cf")
	overlay.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_panel = Ui.panel(Ui.box(Ui.SHEET, Ui.EDGE, 16, 16, 14))
	_panel.name = "PanneauRetour"
	overlay.add_child(_panel)
	var content := Ui.stack(8)
	_panel.add_child(content)
	var heading := Ui.row(8)
	content.add_child(heading)
	var title := Ui.label(LAUNCH, 27, Ui.TEXT, true, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_child(title)
	_close = Ui.button("Fermer")
	_close.pressed.connect(_close_sheet)
	heading.add_child(_close)
	content.add_child(Ui.Motion.StemRule.new())

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	content.add_child(_scroll)
	var body := Ui.stack(8)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(body)

	_preview = TextureRect.new()
	_preview.name = "CaptureRetour"
	_preview.accessibility_name = "Capture de l’écran"
	_preview.custom_minimum_size.y = 144
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(_preview)

	_input = TextEdit.new()
	_input.name = "TexteRetour"
	_input.placeholder_text = PROMPT
	_input.accessibility_name = PROMPT
	_input.virtual_keyboard_enabled = true
	_input.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_input.custom_minimum_size.y = 106
	_input.add_theme_stylebox_override("normal", Ui.box(Ui.PANEL, Ui.LINE, 10, 10, 8))
	_input.add_theme_stylebox_override("focus", Ui.box(Color.TRANSPARENT, Ui.MOSS, 10, 10, 8, 2))
	_input.add_theme_color_override("font_color", Ui.TEXT)
	_input.add_theme_color_override("font_placeholder_color", Ui.MUTED)
	_input.text_changed.connect(_input_changed)
	body.add_child(_input)

	_category = OptionButton.new()
	_category.custom_minimum_size.y = 49
	_category.accessibility_name = "Catégorie facultative"
	_category.add_item("Catégorie (facultatif)")
	for category: String in Feedback.CATEGORIES:
		_category.add_item(category)
	body.add_child(_category)

	_status = Ui.label("", 15, Ui.MOSS, false, true)
	content.add_child(_status)
	_send = Ui.button("Envoyer", true)
	_send.pressed.connect(_submit)
	content.add_child(_send)
	_timeout = Timer.new()
	_timeout.one_shot = true
	_timeout.timeout.connect(_show_queued)
	add_child(_timeout)


func _process(_delta: float) -> void:
	_fit()
	if not _timeout.is_stopped() and _game._valley.state != "connected":
		_show_queued()


func _fit() -> void:
	var viewport := get_viewport()
	var bounds := viewport.get_visible_rect().size
	var transform := viewport.get_screen_transform()
	var safe := SafeArea.margins(Rect2(DisplayServer.get_display_safe_area()), bounds, transform) \
		if OS.has_feature("mobile") else Vector4i.ZERO
	var keyboard := 0.0
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		keyboard = DisplayServer.virtual_keyboard_get_height() / transform.get_scale().y
	var available := Rect2(Vector2(safe.x, safe.y), bounds - Vector2(safe.x + safe.z, safe.y + maxf(safe.w, keyboard)))
	_panel.size = Vector2(minf(available.size.x - 24, 420), minf(available.size.y - 20, 490))
	_panel.position = (available.get_center() - _panel.size / 2.0).round()
	if keyboard != _keyboard_height:
		_keyboard_height = keyboard
		if keyboard > 0.0 and _input.has_focus():
			_scroll.ensure_control_visible.call_deferred(_input)


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_sheet()


func _input_changed() -> void:
	if _saved:
		return
	if not _preview.visible:
		return
	var too_long := _input.text.strip_edges().length() > Feedback.TEXT_LIMIT
	_set_status("Limitez le retour à %d caractères." % Feedback.TEXT_LIMIT if too_long else "", too_long)
	_sync_send_button()


func _sync_send_button() -> void:
	var length := _input.text.strip_edges().length()
	_send.disabled = _saved or _png.is_empty() or length == 0 or length > Feedback.TEXT_LIMIT
	# Maintenir la navigation au clavier dans la fiche.
	var controls: Array[Control] = [_close]
	if not _saved:
		controls.append_array([_input, _category])
		if not _send.disabled:
			controls.append(_send)
	for i in controls.size():
		controls[i].focus_next = controls[i].get_path_to(controls[(i + 1) % controls.size()])
		controls[i].focus_previous = controls[i].get_path_to(controls[i - 1])


func _submit() -> void:
	var category := _category.get_item_text(_category.selected) if _category.selected > 0 else ""
	_report = Feedback.complete(_report, _input.text, category, Time.get_unix_time_from_system())
	var error := _transfer.enqueue(_report, _png)
	if error != OK:
		var message := "Impossible d’enregistrer le retour. Réessayez."
		if error == ERR_BUSY:
			message = "50 retours sont en attente. Connectez-vous à la vallée pour libérer de la place."
		_set_status(message, true)
		return
	_saved = true
	_input.release_focus()
	_input.editable = false
	_category.disabled = true
	_send.hide()
	_close.grab_focus()
	_sync_send_button()
	if _game._valley.state == "connected":
		_timeout.start(4.0)
		_set_status("Envoi vers le Mac…")
	else:
		_show_queued()


func _delivered(id: String) -> void:
	if visible and id == _report.get("id"):
		_timeout.stop()
		_set_status(SENT)


func _show_queued() -> void:
	_timeout.stop()
	_set_status(QUEUED)


func _set_status(message: String, error := false) -> void:
	_status.text = message
	_status.visible = not message.is_empty()
	_status.add_theme_color_override("font_color", Ui.ALERT if error else Ui.MOSS)


func _close_sheet() -> void:
	hide()
	set_process(false)
	_timeout.stop()
	_input.release_focus()
	_close.release_focus()
	_preview.texture = null
	_png = PackedByteArray()
	_report.clear()
	if _return_focus != null:
		var control := _return_focus.get_ref() as Control
		if is_instance_valid(control) and control.is_visible_in_tree():
			control.grab_focus()
		_return_focus = null
