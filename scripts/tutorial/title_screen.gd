extends Control

const Ui = preload("res://scripts/ui.gd")
const SafeArea = preload("res://scripts/safe_area.gd")
const CityDemo = preload("res://scripts/city_demo.gd")
const Valley = preload("res://scripts/valley_session.gd")
const CITY := "res://main.tscn"
const ILLUSTRATION = preload("res://assets/titre/academie-crepuscule.svg")
const COMMAND_AREA := Rect2(44, 550, 302, 210)

var _enter: Button


func _ready() -> void:
	var returning_to_valley := not OS.has_feature("web") and FileAccess.file_exists("user://" + Valley.CONNECTION_FILE)
	if "--serve" in OS.get_cmdline_user_args() or CityDemo.requested() or returning_to_valley:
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
	add_child(illustration)
	illustration.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_enter = Ui.button("Entrer à l’Académie", true)
	_enter.custom_minimum_size = Vector2(49, 56)
	_enter.pressed.connect(_open_city)
	add_child(_enter)
	resized.connect(_place_button)
	_place_button()
	_enter.grab_focus()


func _place_button() -> void:
	var original := ILLUSTRATION.get_size()
	var factor := minf(size.x / original.x, size.y / original.y)
	var origin := (size - original * factor) / 2.0
	var available := Rect2(origin + COMMAND_AREA.position * factor, COMMAND_AREA.size * factor)
	if OS.has_feature("mobile"):
		var insets := SafeArea.margins(Rect2(DisplayServer.get_display_safe_area()), size,
			get_viewport().get_screen_transform())
		var safe := Rect2(insets.x, insets.y, size.x - insets.x - insets.z, size.y - insets.y - insets.w)
		available = available.intersection(safe)
	var button_size := Vector2(minf(available.size.x, 270), _enter.get_combined_minimum_size().y)
	_enter.size = button_size
	_enter.position = available.get_center() - button_size / 2.0


func _open_city() -> void:
	get_tree().change_scene_to_file(CITY)
