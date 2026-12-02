extends Control

const Ui = preload("res://scripts/ui.gd")
const SafeArea = preload("res://scripts/safe_area.gd")
const CityDemo = preload("res://scripts/city_demo.gd")
const Valley = preload("res://scripts/valley_session.gd")
const AppVersion = preload("res://scripts/app_version.gd")
const WhatsNew = preload("res://scripts/whats_new.gd")
const WhatsNewCard = preload("res://scripts/screens/whats_new_card.gd")
const CITY := "res://main.tscn"
const ILLUSTRATION = preload("res://assets/titre/academie-crepuscule.svg")
const COMMAND_AREA := Rect2(44, 550, 302, 210)

var news_settings_path := WhatsNew.SETTINGS_PATH
var valley_connection_path := "user://" + Valley.CONNECTION_FILE
var _enter: Button
var _version: Label


func _ready() -> void:
	var returning_to_valley := not OS.has_feature("web") and FileAccess.file_exists(valley_connection_path)
	if "--serve" in OS.get_cmdline_user_args() or CityDemo.requested():
		_open_city.call_deferred()
		return
	var news := WhatsNew.new(news_settings_path)
	var notes := news.pending(AppVersion.marketing(), AppVersion.build())
	if returning_to_valley and notes.is_empty():
		_open_city.call_deferred()
		return
	theme = Ui.theme()
	var background := ColorRect.new()
	background.color = Ui.BG
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var illustration := Ui.texture_icon(ILLUSTRATION, 0)
	illustration.name = "IllustrationTitre"
	illustration.accessibility_name = "Pandagart Akademy"
	illustration.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(illustration)
	illustration.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_enter = Ui.button("Entrer à l’Académie", true)
	_enter.custom_minimum_size = Vector2(49, 56)
	_enter.pressed.connect(_open_city)
	add_child(_enter)
	_version = Ui.label("Version " + AppVersion.label(), 13, Ui.MUTED)
	_version.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_version)
	_version.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	resized.connect(_place_button)
	_place_button()
	_enter.grab_focus()
	if not notes.is_empty():
		_show_news.call_deferred(news, notes, returning_to_valley)


func _place_button() -> void:
	var insets := SafeArea.viewport_margins(get_viewport())
	var safe := SafeArea.bounds(size, insets)
	var original := ILLUSTRATION.get_size()
	var factor := maxf(size.x / original.x, size.y / original.y)
	var origin := (size - original * factor) / 2.0
	var available := Rect2(origin + COMMAND_AREA.position * factor, COMMAND_AREA.size * factor)
	var bottom := maxf(10, insets.w + 4)
	_version.offset_left = insets.x
	_version.offset_right = -insets.z
	_version.offset_bottom = -bottom
	_version.offset_top = -bottom - _version.get_combined_minimum_size().y
	var button_size := Vector2(minf(minf(available.size.x, safe.size.x), 270), _enter.get_combined_minimum_size().y)
	_enter.size = button_size
	_enter.position = (available.get_center() - button_size / 2.0).clamp(safe.position, safe.end - button_size)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_instance_valid(_enter):
		_place_button()


func _show_news(news: WhatsNew, notes: Array, returning_to_valley: bool) -> void:
	var card := WhatsNewCard.new(notes)
	add_child(card)
	var close := func() -> void:
		if news.remember(AppVersion.marketing(), AppVersion.build()) != OK:
			push_warning("Impossible de mémoriser les nouveautés vues sur cet appareil.")
		card.queue_free()
		if returning_to_valley:
			_open_city.call_deferred()
		else:
			_enter.grab_focus.call_deferred()
	card.confirmed.connect(close)
	card.canceled.connect(close)
	card.popup_centered(Vector2i(mini(350, int(size.x) - 32), mini(420, int(size.y) - 32)))


func _open_city() -> void:
	get_tree().change_scene_to_file(CITY)
