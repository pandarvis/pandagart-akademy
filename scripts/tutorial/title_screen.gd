extends Control
## Écran titre. Un seul monde : il propose seulement d’entrer. Sur un iPhone relié à sa cité (fichier de
## liaison du déploiement, scripts/valley_link.gd), l’entrée ouvre directement la vallée ; sans
## liaison, un message remplace l’entrée (« Cet iPhone n’est relié à aucune cité ») et l’écran guette
## le fichier déposé par le Mac mini. Le survol de la cité locale n’existe plus qu’hors vallée
## (démonstration sur PC) : l’ancienne partie solo d’un iPhone n’est jamais relue.

const Ui = preload("res://scripts/ui.gd")
const SafeArea = preload("res://scripts/safe_area.gd")
const CityDemo = preload("res://scripts/city_demo.gd")
const Link = preload("res://scripts/valley_link.gd")
const Fiche = preload("res://scripts/ui_fiche.gd")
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
const Preparation = preload("res://scripts/boot/boot_preparation.gd")

## Toutes les secondes LINK_POLL, un iPhone sans liaison relit le dossier : le déploiement peut la déposer
## pendant que l’écran est ouvert.
const LINK_POLL := 2.0

var news_settings_path := WhatsNew.SETTINGS_PATH
var save_folder := "user://"
## Mode de lancement (valley_link.gd) ; vide : détecté au lancement. Les tests le fixent.
var launch_mode: Dictionary = {}
var _enter: Button
## Sans liaison : message à la place de l’entrée.
var _unlinked: PanelContainer
var _version: Label
var _header: Control
var _opening := false
var _revealing := false
## Caméra de générique posée sur la cité préparée par l’écran de chargement (sinon : survol construit ici).
var _director: Flight.Director


func _ready() -> void:
	DisplaySettings.restore(DisplaySettings.path_in(save_folder))
	if "--serve" in OS.get_cmdline_user_args() or CityDemo.requested():
		_open_city.call_deferred()
		return
	if launch_mode.is_empty():
		launch_mode = {"kind": Link.SOLO, "link": {}} if OS.has_feature("web") else Link.detect(save_folder)
	var valley: bool = launch_mode.get("kind", Link.SOLO) != Link.SOLO
	var news := WhatsNew.new(news_settings_path)
	var notes := news.pending(AppVersion.marketing(), AppVersion.build())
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
	if launch_mode["kind"] == Link.UNLINKED:
		_show_unlinked()
	_version = Ui.label("Version " + AppVersion.label(), 13, Ui.MUTED)
	_version.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_version)
	_version.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	resized.connect(_place_button)
	_place_button()
	if _enter.visible:
		_enter.grab_focus()
	if not notes.is_empty():
		_show_news.call_deferred(news, notes, illustration)
	# En vallée, l’illustration (qui porte déjà le nom du jeu) reste seule : aucune partie locale survolée.
	if not valley and (notes.is_empty() or not Ui.Motion.has_movement() or Ui.Motion.power_saving()):
		_reveal_saved_city(illustration)


## Sans liaison : un message clair à la place de l’entrée, sans aucun choix ; la liaison déposée par
## le déploiement est relue toutes les LINK_POLL secondes.
func _show_unlinked() -> void:
	_enter.hide()
	_unlinked = Ui.panel(Ui.parchment(18, 16))
	_unlinked.name = "SansLiaison"
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 6)
	_unlinked.add_child(text)
	var heading := Fiche.words(Link.UNLINKED_TITLE, "section")
	heading.name = "TitreSansLiaison"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.add_child(heading)
	var help := Fiche.words(Link.UNLINKED_HELP, "caption", Fiche.SECONDARY)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.add_child(help)
	add_child(_unlinked)
	# Les lignes repliées ne connaissent leur hauteur qu’une fois la largeur posée : replacer ensuite.
	_unlinked.minimum_size_changed.connect(_place_button, CONNECT_DEFERRED)
	var poll := Timer.new()
	poll.name = "GuetLiaison"
	poll.wait_time = LINK_POLL
	poll.timeout.connect(_check_link)
	add_child(poll)
	poll.start()


func _check_link() -> void:
	# Sans liaison, la plateforme exige la vallée (iPhone, ou --siege sur PC) : la liaison est relue telle quelle.
	var detected := Link.detect(save_folder, OS.get_cmdline_user_args(), true)
	if detected["kind"] != Link.VALLEY:
		return
	launch_mode = detected
	if is_instance_valid(_unlinked):
		_unlinked.queue_free()
		_unlinked = null
	_enter.show()
	_place_button()
	_enter.grab_focus()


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
	_enter.position = (available.get_center() - button_size / 2.0).clamp(safe.position, safe.end - button_size)
	if is_instance_valid(_unlinked):
		# Le message prend la place de l’entrée, un peu plus large pour rester lisible.
		var width := minf(safe.size.x - 24.0, 330.0)
		_unlinked.size = Vector2(width, _unlinked.size.y)
		var notice := Vector2(width, _unlinked.get_combined_minimum_size().y)
		_unlinked.size = notice
		_unlinked.position = (available.get_center() - notice / 2.0).clamp(safe.position, safe.end - notice)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_instance_valid(_enter):
		_place_button()


func _show_news(news: WhatsNew, notes: Array, cover: TextureRect) -> void:
	var card := WhatsNewCard.new(notes)
	if launch_mode.get("kind") == Link.SOLO and not FileAccess.file_exists(save_folder.path_join("a.json")) \
			and not FileAccess.file_exists(save_folder.path_join("b.json")):
		card.ok_button_text = "Ouvrir les portes"
	add_child(card)
	var close := func() -> void:
		if news.remember(AppVersion.marketing(), AppVersion.build()) != OK:
			push_warning("Impossible de mémoriser les nouveautés vues sur cet appareil.")
		card.queue_free()
		if _enter.visible:
			_enter.grab_focus.call_deferred()
		if launch_mode.get("kind") == Link.SOLO:
			_reveal_saved_city(cover)
	card.confirmed.connect(close)
	card.canceled.connect(close)
	card.popup_centered(Vector2i(mini(360, int(size.x) - 32), mini(468, int(size.y) - 32)))


func _open_city() -> void:
	if _opening or launch_mode.get("kind") == Link.UNLINKED:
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
