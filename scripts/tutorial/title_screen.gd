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
const Flight = preload("res://scripts/tutorial/title_flight.gd")
const DisplaySettings = preload("res://scripts/display_settings.gd")
const Store = preload("res://scripts/world_store.gd")
const WORDMARK = preload("res://assets/titre/lettrage.svg")
const SIGNET = preload("res://assets/titre/sceau-lanterne.svg")
const Glass = preload("res://scripts/tutorial/title_glass.gd")
const ValleyScreen = preload("res://scripts/screens/valley_screen.gd")
const Preparation = preload("res://scripts/boot/boot_preparation.gd")

var news_settings_path := WhatsNew.SETTINGS_PATH
var valley_connection_path := "user://" + Valley.CONNECTION_FILE
var save_folder := "user://"
var _enter: Button
## « Rejoindre la vallée à deux », sous l’entrée : ouvre la partie sur la fiche de la vallée.
var _valley: Button
var _version: Label
var _header: Control
var _opening := false
var _revealing := false
## Caméra de générique posée sur la cité préparée par l’écran de chargement (sinon : survol construit ici).
var _director: Flight.Director


func _ready() -> void:
	DisplaySettings.restore(DisplaySettings.path_in(save_folder))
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
	if ValleyScreen.available(CityDemo.requested()) and not returning_to_valley:
		_valley = Ui.button(ValleyScreen.JOIN)
		_valley.name = "RejoindreVallee"
		_valley.custom_minimum_size = Vector2(49, 52)
		_valley.pressed.connect(_join_valley)
		add_child(_valley)
	_version = Ui.label("Version " + AppVersion.label(), 13, Ui.MUTED)
	_version.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_version)
	_version.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	resized.connect(_place_button)
	_place_button()
	_enter.grab_focus()
	if not notes.is_empty():
		_show_news.call_deferred(news, notes, returning_to_valley, illustration)
	if not returning_to_valley and (notes.is_empty() or not Ui.Motion.has_movement() or Ui.Motion.power_saving()):
		_reveal_saved_city(illustration)


func _reveal_saved_city(cover: TextureRect) -> void:
	if _revealing:
		return
	_revealing = true
	# Rendre la commande disponible dès la première image, y compris au rang V.
	await get_tree().process_frame
	await get_tree().process_frame
	if _opening or not is_inside_tree():
		return
	var store := Store.new(save_folder)
	var city: Flight.World = store.load_world(int(Time.get_unix_time_from_system()))
	if store.read_only:
		return
	# Démarrage : la cité du joueur est déjà construite et cuite par l’écran de chargement ; le survol
	# l’emprunte avec la caméra de générique et la rend à la partie (boot_preparation.gd).
	var flight: Control = Preparation.borrow_city_stage(save_folder)
	if flight != null:
		Flight.fill(flight, city)
		flight.synchronize()
		flight.complete_age_transition()
		flight.reparent(self, false)
		_director = Flight.Director.new(flight)
		flight.add_child(_director)
	else:
		flight = Flight.new()
		flight.populate(city)
		add_child(flight)
	flight.name = "SurvolCite"
	move_child(flight, cover.get_index())
	flight.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	var film := ShaderMaterial.new()
	film.shader = preload("res://assets/titre/patine.gdshader")
	shade.material = film
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	move_child(shade, cover.get_index())
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_header = Control.new()
	_header.name = "LettrageTitre"
	_header.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	add_child(_header)
	move_child(_header, cover.get_index())
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if store.new_city and Ui.Motion.has_movement() and not Ui.Motion.power_saving():
		var glass := Glass.new()
		glass.name = "PortailVitrail"
		add_child(glass)
		move_child(glass, _header.get_index())
		glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var seal := Ui.texture_icon(SIGNET, 0)
	seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_header.add_child(seal)
	seal.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	seal.offset_bottom = 76
	var logo := Ui.texture_icon(WORDMARK, 0)
	logo.accessibility_name = "Pandagart Akademy"
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_header.add_child(logo)
	logo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	logo.offset_top = 76.0
	var gilt := ShaderMaterial.new()
	gilt.shader = preload("res://assets/titre/reflet.gdshader")
	logo.material = gilt
	_place_button()
	Ui.Motion.Transition.run(logo, &"_title_light",
		2.35 if Ui.Motion.has_movement() and not Ui.Motion.power_saving() else 0.0,
		func(t: float) -> void: gilt.set_shader_parameter("reveal", t), Callable(), Tween.TRANS_SINE)
	Ui.Motion.fade(cover, 0.0, 0.65, cover.hide)


func _place_button() -> void:
	var insets := SafeArea.viewport_margins(get_viewport())
	var safe := SafeArea.bounds(size, insets)
	if is_instance_valid(_header):
		var width := minf(395.0, safe.size.x * 0.93)
		_header.size = Vector2(width, 76.0 + width * 0.335)
		_header.position = Vector2(safe.get_center().x - width * 0.5, safe.position.y + safe.size.y * 0.038)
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
	if not is_instance_valid(_valley):
		_enter.position = (available.get_center() - button_size / 2.0).clamp(safe.position, safe.end - button_size)
		return
	# Les deux commandes, centrées ensemble dans la zone de l’illustration : l’entrée, puis la vallée.
	var valley_size := Vector2(button_size.x, _valley.get_combined_minimum_size().y)
	var gap := 10.0
	var block := Vector2(button_size.x, button_size.y + gap + valley_size.y)
	var origin_block := (available.get_center() - block / 2.0).clamp(safe.position, safe.end - block)
	_enter.position = origin_block
	_valley.size = valley_size
	_valley.position = origin_block + Vector2(0, button_size.y + gap)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_instance_valid(_enter):
		_place_button()


func _show_news(news: WhatsNew, notes: Array, returning_to_valley: bool, cover: TextureRect) -> void:
	var card := WhatsNewCard.new(notes)
	if not returning_to_valley and not FileAccess.file_exists(save_folder.path_join("a.json")) \
			and not FileAccess.file_exists(save_folder.path_join("b.json")):
		card.ok_button_text = "Ouvrir les portes"
	add_child(card)
	var close := func() -> void:
		if news.remember(AppVersion.marketing(), AppVersion.build()) != OK:
			push_warning("Impossible de mémoriser les nouveautés vues sur cet appareil.")
		card.queue_free()
		if returning_to_valley:
			_open_city.call_deferred()
		else:
			_enter.grab_focus.call_deferred()
			_reveal_saved_city(cover)
	card.confirmed.connect(close)
	card.canceled.connect(close)
	card.popup_centered(Vector2i(mini(360, int(size.x) - 32), mini(468, int(size.y) - 32)))


## Ouvre la partie, puis la fiche de la vallée (scripts/game.gd lit la demande à son ouverture).
func _join_valley() -> void:
	if _opening:
		return
	get_tree().set_meta(ValleyScreen.TITLE_REQUEST, true)
	_open_city()


func _open_city() -> void:
	if _opening:
		return
	_opening = true
	Preparation.note_entry()
	_return_city()
	get_tree().change_scene_to_file(CITY)


## Le survol rend la cité empruntée aux coulisses, cadrage d’accueil et commandes rétablis : la partie la
## reprend telle quelle.
func _return_city() -> void:
	if not is_instance_valid(_director):
		return
	var stage := _director.stage
	_director.release()
	_director.queue_free()
	_director = null
	if is_instance_valid(stage):
		stage.name = "CitePreparee"
		Preparation.return_city_stage(stage)
