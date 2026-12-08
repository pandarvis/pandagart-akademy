extends Control
## L’accueil révèle la cité du siège lié dès que la vallée répond. Hors connexion, la même
## scène 3D montre la démonstration jusqu’à la réception de l’instantané du serveur.

const Ui = preload("res://scripts/ui.gd")
const SafeArea = preload("res://scripts/safe_area.gd")
const CityDemo = preload("res://scripts/city_demo.gd")
const Link = preload("res://scripts/valley_link.gd")
const Fiche = preload("res://scripts/ui_fiche.gd")
const AppVersion = preload("res://scripts/app_version.gd")
const WhatsNew = preload("res://scripts/whats_new.gd")
const WhatsNewCard = preload("res://scripts/screens/whats_new_card.gd")
const CITY := "res://main.tscn"
const CityStage = preload("res://scripts/city_stage.gd")
const Flight = preload("res://scripts/tutorial/title_flight.gd")
const Valley = preload("res://scripts/game_valley.gd")
const WorldMap = preload("res://scripts/territory_map.gd")
const DisplaySettings = preload("res://scripts/display_settings.gd")
const Store = preload("res://scripts/world_store.gd")
const WORDMARK = preload("res://assets/titre/lettrage.svg")
const SIGNET = preload("res://assets/titre/sceau-lanterne.svg")
const Glass = preload("res://scripts/tutorial/title_glass.gd")
const Preparation = preload("res://scripts/boot/boot_preparation.gd")
const SHADE = preload("res://assets/titre/voile-cite.gdshader")
const LINK_POLL := 2.0

var news_settings_path := WhatsNew.SETTINGS_PATH
var save_folder := "user://"
## Mode de lancement (valley_link.gd) ; vide : détecté au lancement.
var launch_mode: Dictionary = {}
var _enter: Button
var _unlinked: PanelContainer
var _version: Label
var _header: Control
var _opening := false
var _stage: CityStage
var _director: Flight.Director
var _valley: Valley
var _retry_refused: Timer
var _arrivals: Array = []
var _render_before_pause := true
var _background := false
var _first_solo := false


func _ready() -> void:
	DisplaySettings.restore(DisplaySettings.path_in(save_folder))
	if "--serve" in OS.get_cmdline_user_args() or CityDemo.requested():
		_open_city.call_deferred()
		return
	if launch_mode.is_empty():
		launch_mode = {"kind": Link.SOLO, "link": {}} if OS.has_feature("web") else Link.detect(save_folder)
	theme = Ui.theme()
	_show_city()
	_show_header()
	_enter = Ui.button("Entrer à l’Académie", true)
	_enter.custom_minimum_size = Vector2(49, 56)
	_enter.pressed.connect(_open_city)
	add_child(_enter)
	_version = Ui.label("Version " + AppVersion.label(), 13, Color("#f0e2c7"))
	_version.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_version)
	_version.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	if launch_mode["kind"] == Link.UNLINKED:
		_show_unlinked()
	elif launch_mode["kind"] == Link.VALLEY:
		_connect_valley.call_deferred()
	resized.connect(_place_button)
	_place_button()
	if _enter.visible:
		_enter.grab_focus()
	var news := WhatsNew.new(news_settings_path)
	var notes := news.pending(AppVersion.marketing(), AppVersion.build())
	if not notes.is_empty():
		_show_news.call_deferred(news, notes)
	else:
		_reveal_glass()


func _show_city() -> void:
	_stage = Preparation.borrow_city_stage(save_folder) as CityStage
	if _stage == null:
		_stage = CityStage.new()
		var now := int(Time.get_unix_time_from_system())
		var city: CityStage.World
		if launch_mode["kind"] == Link.SOLO:
			var store := Store.new(save_folder)
			city = store.load_world(now)
			_first_solo = store.new_city
			if store.new_city or store.read_only:
				city = CityDemo.create_world(now)
		else:
			city = CityDemo.create_world(now)
		_stage.populate(city)
		add_child(_stage)
	else:
		_first_solo = bool(Preparation.last_report.get("new_city", false))
		_stage.reparent(self, false)
	_stage.name = "SurvolCite"
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_director = Flight.Director.new(_stage, true)
	_stage.add_child(_director)
	var shade := ColorRect.new()
	var film := ShaderMaterial.new()
	film.shader = SHADE
	shade.material = film
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _show_header() -> void:
	_header = Control.new()
	_header.name = "LettrageTitre"
	_header.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	add_child(_header)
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
	Ui.Motion.Transition.run(logo, &"_title_light",
		2.35 if Ui.Motion.has_movement() and not Ui.Motion.power_saving() else 0.0,
		func(t: float) -> void: gilt.set_shader_parameter("reveal", t), Callable(), Tween.TRANS_SINE)


func _reveal_glass() -> void:
	if not _first_solo or not Ui.Motion.has_movement() or Ui.Motion.power_saving():
		return
	var glass := Glass.new()
	glass.name = "PortailVitrail"
	add_child(glass)
	move_child(glass, _header.get_index())
	glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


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
	_unlinked.minimum_size_changed.connect(_place_button, CONNECT_DEFERRED)
	var poll := Timer.new()
	poll.name = "GuetLiaison"
	poll.wait_time = LINK_POLL
	poll.timeout.connect(_check_link)
	add_child(poll)
	poll.start()


func _check_link() -> void:
	var detected := Link.detect(save_folder, OS.get_cmdline_user_args(), true)
	if detected["kind"] != Link.VALLEY:
		return
	launch_mode = detected
	$GuetLiaison.stop()
	_unlinked.queue_free()
	_unlinked = null
	_enter.show()
	_place_button()
	_enter.grab_focus()
	_connect_valley()


func _connect_valley() -> void:
	if is_instance_valid(_valley) or not is_inside_tree():
		return
	# Le transport reste vivant entre le retrait de l’accueil et la pose de la partie.
	_valley = Valley.new()
	_valley.name = "ValleeAccueil"
	_valley.connection_path = save_folder.path_join(Valley.CONNECTION_FILE)
	get_tree().root.add_child(_valley, true)
	_valley.updated.connect(_receive_city)
	_retry_refused = Timer.new()
	_retry_refused.one_shot = true
	_retry_refused.wait_time = Valley.REFUSED_RETRY_MSEC / 1000.0
	add_child(_retry_refused)
	_retry_refused.timeout.connect(_valley.retry_connection)
	_valley.status_changed.connect(_watch_refusal)
	_valley.link_to(launch_mode["link"])


func _watch_refusal() -> void:
	if _valley.state == "failed":
		_retry_refused.start()
	else:
		_retry_refused.stop()


func _receive_city(response: Dictionary) -> void:
	var city := CityStage.World.new(int(Time.get_unix_time_from_system()))
	if not city.restore(_valley.snapshot):
		_valley.fail("La vallée a envoyé une sauvegarde illisible.")
		return
	var atlas := _valley.territory_map
	var seat := str(_valley.requested_seat())
	var capital: String = atlas.get("seats", {}).get(seat, {}).get("capital", "")
	if _stage.populate(city, WorldMap.production_multiplier(atlas, capital)):
		_stage.synchronize()
	var finished: Array = response.get("report", {}).get("finished", [])
	_arrivals.append_array(finished)
	if _arrivals.size() > CityStage.World.MAX_LOG:
		_arrivals = _arrivals.slice(-CityStage.World.MAX_LOG)


func _place_button() -> void:
	var insets := SafeArea.viewport_margins(get_viewport())
	var safe := SafeArea.bounds(size, insets)
	var width := minf(395.0, safe.size.x * 0.93)
	_header.size = Vector2(width, 76.0 + width * 0.335)
	_header.position = Vector2(safe.get_center().x - width * 0.5, safe.position.y + safe.size.y * 0.023)
	var bottom := maxf(10, insets.w + 4)
	_version.offset_left = insets.x
	_version.offset_right = -insets.z
	_version.offset_bottom = -bottom
	_version.offset_top = -bottom - _version.get_combined_minimum_size().y
	var center := Vector2(safe.get_center().x, safe.end.y - clampf(safe.size.y * 0.115, 64.0, 106.0))
	_enter.size = Vector2(minf(safe.size.x - 24.0, 270), _enter.get_combined_minimum_size().y)
	_enter.position = center - _enter.size / 2.0
	if is_instance_valid(_unlinked):
		width = minf(safe.size.x - 24.0, 330.0)
		_unlinked.size.x = width
		var notice := Vector2(width, _unlinked.get_combined_minimum_size().y)
		_unlinked.size = notice
		_unlinked.position = (center - notice / 2.0).clamp(safe.position, safe.end - notice)


func _notification(what: int) -> void:
	if not is_instance_valid(_enter):
		return
	if what == NOTIFICATION_APPLICATION_PAUSED and not _background:
		_render_before_pause = RenderingServer.render_loop_enabled
		RenderingServer.render_loop_enabled = false
		_background = true
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		if _background:
			RenderingServer.render_loop_enabled = _render_before_pause
			_background = false
		_place_button()


func _show_news(news: WhatsNew, notes: Array) -> void:
	var card := WhatsNewCard.new(notes)
	if _first_solo:
		card.ok_button_text = "Ouvrir les portes"
	add_child(card)
	var close := func() -> void:
		if news.remember(AppVersion.marketing(), AppVersion.build()) != OK:
			push_warning("Impossible de mémoriser les nouveautés vues sur cet appareil.")
		card.queue_free()
		if _enter.visible:
			_enter.grab_focus.call_deferred()
		_reveal_glass()
	card.confirmed.connect(close)
	card.canceled.connect(close)
	card.popup_centered(Vector2i(mini(360, int(size.x) - 32), mini(468, int(size.y) - 32)))


func _open_city() -> void:
	if _opening or launch_mode.get("kind") == Link.UNLINKED:
		return
	_opening = true
	Preparation.note_entry()
	if not is_instance_valid(_enter) or DisplayServer.get_name() == "headless":
		_enter_city()
		return
	_enter.disabled = true
	var curtain := ColorRect.new()
	curtain.color = Ui.BG
	curtain.modulate.a = 0.0
	add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Ui.Motion.fade(curtain, 1.0, 0.20, _enter_city.bind(curtain))


func _enter_city(curtain: ColorRect = null) -> void:
	var tree := get_tree()
	var packed := load(CITY) as PackedScene
	var game := packed.instantiate()
	game.set("save_folder", save_folder)
	game.set("launch_mode", launch_mode)
	if is_instance_valid(_valley):
		_valley.updated.disconnect(_receive_city)
		_valley.status_changed.disconnect(_watch_refusal)
		game.set("_valley", _valley)
		game.set("_entry_finished", _arrivals)
		_valley = null
	if is_instance_valid(_director):
		_stage.complete_age_transition()
		_director.release()
		_director.queue_free()
		_stage.name = "CitePreparee"
		Preparation.offer_city_stage(_stage, save_folder)
		Preparation.return_city_stage(_stage)
	if curtain != null:
		var layer := CanvasLayer.new()
		layer.layer = 90
		tree.root.add_child(layer)
		curtain.reparent(layer, false)
		tree.scene_changed.connect(func() -> void: Ui.Motion.fade(curtain, 0.0, 0.32, layer.queue_free), CONNECT_ONE_SHOT)
	tree.change_scene_to_node(game)


func _exit_tree() -> void:
	if is_instance_valid(_valley):
		_valley.queue_free()
	if _background:
		RenderingServer.render_loop_enabled = _render_before_pause
