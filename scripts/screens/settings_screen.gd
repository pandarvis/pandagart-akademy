extends PanelContainer
## Écran Réglages, ouvert par le bouton ⚙ du bandeau sur tous les écrans principaux. Feuillet plein
## écran sur parchemin, comme la galerie des héros : en-tête avec retour ‹, défilement d’un doigt
## (touch_scroll.gd), puis les sections Son, Affichage, Notifications, Vallée, Aide, Retours et À propos.
## Retour arrière : bouton ‹, touche Échap/retour, ou glisser depuis le bord gauche vers la droite.

signal closed

const Ui = preload("res://scripts/ui.gd")
const Fiche = preload("res://scripts/ui_fiche.gd")
const TouchScroll = preload("res://scripts/touch_scroll.gd")
const SoundPanel = preload("res://scripts/audio/sound_panel.gd")
const DisplaySettings = preload("res://scripts/display_settings.gd")
const AppVersion = preload("res://scripts/app_version.gd")
const CityBench = preload("res://scripts/city_bench.gd")
const Text = preload("res://scripts/tutorial/texts.gd")

const TITLE := "Réglages"
const NOTE := "Son, affichage, vallée, aide et version"
const REDUCE_MOTION := "Réduire les animations"
const OPEN_BOOK := "Ouvrir le Grimoire"
## Entrée du mode photo (retirée du bandeau de la cité épurée), sous son interrupteur.
const TAKE_PHOTO := "Prendre une photo de la cité"
## Cinq touchers sur la version, en moins de BENCH_WINDOW ms, lancent le banc de mesure de la cité.
const BENCH_TAPS := 5
const BENCH_WINDOW := 4000
## Geste de retour : un doigt posé à moins de EDGE_POINTS du bord gauche, glissé d’au moins
## SWIPE_POINTS vers la droite, plus horizontalement que verticalement.
const EDGE_POINTS := 28.0
const SWIPE_POINTS := 72.0
const NO_FINGER := -2

var game: Control
var body: VBoxContainer
var scroll: TouchScroll
var back: Button
var motion_status: Label
var vibrations: CheckButton
var _caller: WeakRef
var _swipe_finger := NO_FINGER
var _swipe_start := Vector2.ZERO
var _status_clock := 0.0


func _init(host: Control) -> void:
	game = host


func _ready() -> void:
	name = "EcranReglages"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fit_safe_area()
	Fiche.grain_paper(self)
	var layout := Ui.stack(8)
	add_child(layout)
	var header := Fiche.header(TITLE, NOTE, Ui.image("réglages"), close, true)
	header.name = "EnteteReglages"
	Fiche.bind_header(header, Color("#354958"))
	(header.get_node("Embleme") as TextureRect).modulate = Color("#f0d7a3")
	back = header.get_node("Fermer")
	back.name = "RetourReglages"
	layout.add_child(header)
	layout.add_child(Fiche.rule())
	scroll = TouchScroll.new()
	scroll.name = "DefilementReglages"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(scroll)
	body = Ui.stack(10)
	body.name = "ContenuReglages"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	hide()
	set_process(false)


func is_open() -> bool:
	return visible


func open(caller: Control = null) -> void:
	_caller = weakref(caller) if caller != null else null
	game.shell.close_reserve()
	rebuild()
	get_parent().move_child(self, -1)
	show()
	set_process(true)
	scroll.scroll_vertical = 0
	# Ouverture au clavier ou par l’accessibilité : le focus suit sur le retour.
	if caller != null and caller.has_focus():
		back.grab_focus.call_deferred()


func close() -> void:
	if not visible:
		return
	_swipe_finger = NO_FINGER
	hide()
	set_process(false)
	closed.emit()
	var caller: Control = _caller.get_ref() if _caller != null else null
	_caller = null
	if is_instance_valid(caller) and caller.is_visible_in_tree():
		caller.grab_focus()


func fit_safe_area() -> void:
	add_theme_stylebox_override("panel", Ui.parchment(24, 21, game.safe_insets))


func rebuild() -> void:
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	_add_sound()
	_add_display()
	_add_notifications()
	_add_valley()
	_add_help()
	_add_feedback()
	_add_about()


func _section(title: String, id: String) -> VBoxContainer:
	if body.get_child_count() > 0:
		body.add_child(Fiche.rule())
	var section := Ui.stack(6)
	section.name = id
	body.add_child(section)
	section.add_child(Fiche.chapter(title))
	return section


func _add_sound() -> void:
	SoundPanel.build(game.audio, _section("Son", "SectionSon"))


func _add_display() -> void:
	var section := _section("Affichage", "SectionAffichage")
	var path := DisplaySettings.path_in(game.save_folder)
	var reduce := Fiche.switch(REDUCE_MOTION, Ui.Motion.preferences.reduce_motion)
	reduce.name = "ReduireAnimations"
	section.add_child(reduce)
	section.add_child(Fiche.words("Moins de mouvements dans la cité, les fiches et les transitions.",
		"caption", Fiche.SECONDARY))
	# Diagnostic en lecture seule : pourquoi la cité serait immobile sur cet appareil.
	motion_status = Fiche.words(Ui.Motion.motion_status(), "caption", Fiche.SECONDARY)
	motion_status.name = "EtatAnimations"
	section.add_child(motion_status)
	vibrations = Fiche.switch("Vibrations de récompense", Ui.Motion.preferences.vibrations)
	vibrations.name = "VibrationsRecompenses"
	section.add_child(vibrations)
	vibrations.toggled.connect(func(on: bool) -> void:
		Ui.Motion.preferences.vibrations = on
		Ui.Motion.preferences.save())
	_update_motion_status()
	var photo := Fiche.switch("Mode photo de la cité", Ui.Motion.preferences.photo)
	photo.name = "ModePhotoCite"
	section.add_child(photo)
	var shoot := Fiche.link(TAKE_PHOTO, take_photo, true)
	shoot.name = "PrendrePhotoCite"
	shoot.visible = Ui.Motion.preferences.photo
	section.add_child(shoot)
	photo.toggled.connect(func(on: bool) -> void:
		Ui.Motion.preferences.photo = on
		Ui.Motion.preferences.save()
		shoot.visible = on)
	var weather := Fiche.switch("Météo de la cité", Ui.Motion.preferences.weather)
	weather.name = "MeteoCite"
	section.add_child(weather)
	weather.toggled.connect(func(on: bool) -> void:
		Ui.Motion.preferences.weather = on
		Ui.Motion.preferences.save()
		if is_instance_valid(game.city.stage):
			game.city.stage._sync_palette(true))
	reduce.toggled.connect(func(on: bool) -> void:
		DisplaySettings.set_reduce_motion(path, on)
		game.shell.refresh_motion_preference()
		_update_motion_status())


## « Prendre une photo de la cité » : les Réglages se ferment, la cité s’affiche et le mode photo s’ouvre ;
## à sa fermeture, le focus revient sur ⚙.
func take_photo() -> void:
	close()
	if game.view != "cité":
		game.navigate("cité")
	game.city.open_photo(game.shell.settings_button)


## Notifications locales iOS (scripts/notifications.gd).
func _add_notifications() -> void:
	var section := _section("Notifications", "SectionNotifications")
	var toggle := Fiche.switch("Me prévenir", game.notification_settings == null or game.notification_settings.enabled)
	toggle.name = "InterrupteurNotifications"
	toggle.accessibility_name = "Notifications"
	toggle.custom_minimum_size.y = Fiche.TOUCH
	toggle.toggled.connect(Callable(game, "set_notifications_enabled"))
	section.add_child(toggle)
	var hint := Fiche.words("Chantiers, formations et expéditions terminés, même jeu fermé. Silence de 22 h à 8 h.",
		"caption", Fiche.SECONDARY)
	hint.name = "AideNotifications"
	section.add_child(hint)


## Vallée : un seul monde, aucun choix. L’iPhone est relié à sa cité par le déploiement du Mac mini ;
## la section le rappelle, montre l’état du serveur et mène au contenu de la vallée, sans bouton de
## mode. Absente hors vallée (partie de démonstration sur PC, web).
func _add_valley() -> void:
	if not (game.valley_only or game._remote_play):
		return
	var section := _section("Vallée", "SectionVallee")
	var linked: bool = game._remote_play or game.launch_mode.get("kind", "") == "vallee"
	var text := "Cet iPhone n’est relié à aucune cité."
	if linked:
		var city: String = game.capital_name() if game._remote_play else game._valley.city_name()
		text = "Cet iPhone est relié à la Cité %d" % game._valley_seat + (" · %s." % city if not city.is_empty() else ".")
	var link := Fiche.words(text)
	link.name = "LiaisonVallee"
	section.add_child(link)
	var online: bool = game._valley.state == "connected"
	var state := Fiche.words(("En ligne · votre partie vit sur le serveur de la maison." if online
		else "Hors de portée · la partie reprendra dès que le serveur répondra.") if linked
		else "Relancez le déploiement sur le Mac mini pour le relier.", "caption", Fiche.GREEN if online else Fiche.SECONDARY)
	state.name = "EtatVallee"
	section.add_child(state)
	# Le contenu de la vallée (l’autre cité, le projet, les caravanes), jamais un choix de mode.
	if game._remote_play:
		var entry := Fiche.link(game.valley_screen.ENTRY, game.valley_screen.open_elsewhere, true)
		entry.name = "OuvrirVallee"
		section.add_child(entry)


func _add_help() -> void:
	var section := _section("Aide", "SectionAide")
	section.add_child(Fiche.words("Rendu du tutoriel", "action"))
	var modes := OptionButton.new()
	modes.name = "RenduTutoriel"
	modes.accessibility_name = "Rendu du tutoriel"
	modes.add_item("Surbrillance")
	modes.add_item("Zoom")
	modes.select(1 if Ui.Motion.preferences.tutorial_zoom else 0)
	Fiche.style_picker(modes)
	section.add_child(modes)
	modes.item_selected.connect(func(index: int) -> void:
		Ui.Motion.preferences.tutorial_zoom = index == 1
		Ui.Motion.preferences.save())
	section.add_child(Fiche.words("Après le tutoriel, maintenez le doigt sur une ressource ou un bâtiment pour en savoir plus.",
		"caption", Fiche.SECONDARY))
	var book := Fiche.link(OPEN_BOOK, func() -> void: game.tutorial.open_book(), true)
	book.name = "OuvrirGrimoire"
	section.add_child(book)
	var restart := Fiche.link(Text.GUIDED_RESTART, _restart_guide, true)
	restart.name = "RelancerGuide"
	section.add_child(restart)
	if game.coach.active():
		var skip := Fiche.link(Text.GUIDED_SKIP, _skip_guide, true)
		skip.name = "PasserGuide"
		section.add_child(skip)


func _restart_guide() -> void:
	close()
	game.coach.restart()


func _skip_guide() -> void:
	game.coach.skip()
	rebuild()


func _add_feedback() -> void:
	var section := _section("Retours", "SectionRetours")
	section.add_child(Fiche.words("Une remarque, un souci ? Le retour part avec une capture de l’écran.",
		"caption", Fiche.SECONDARY))
	game.feedback.add_launcher(section)


func _add_about() -> void:
	var section := _section("À propos", "SectionAPropos")
	var version := Fiche.words("Version " + AppVersion.label())
	version.name = "VersionJeu"
	_listen_bench_taps(version)
	section.add_child(version)


func _process(delta: float) -> void:
	# L’état du système (préférence, économie d’énergie) peut changer pendant que l’écran est ouvert.
	_status_clock += delta
	if _status_clock >= 1.0:
		_status_clock = 0.0
		_update_motion_status()


func _update_motion_status() -> void:
	if is_instance_valid(motion_status):
		motion_status.text = Ui.Motion.motion_status()
	if is_instance_valid(vibrations):
		vibrations.disabled = Ui.Motion.Transition.reduced_by_system() or Ui.Motion.Transition.reduced_by_game()


## Réglage caché : cinq touchers rapprochés sur la version lancent le banc de mesure de la cité
## (city_bench.gd), au-dessus de la partie, sans rien changer à la sauvegarde. Le défilement reste
## possible : la version laisse passer le geste.
func _listen_bench_taps(label: Label) -> void:
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	var taps: Array[int] = []
	label.gui_input.connect(func(event: InputEvent) -> void:
		# Un toucher iOS arrive aussi en clic émulé : seul le toucher (ou un vrai clic) compte.
		var tapped: bool = event is InputEventScreenTouch and event.pressed \
			or event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
				and event.device != InputEvent.DEVICE_ID_EMULATION
		if not tapped:
			return
		var now := Time.get_ticks_msec()
		taps.append(now)
		while not taps.is_empty() and now - taps[0] > BENCH_WINDOW:
			taps.pop_front()
		if taps.size() >= BENCH_TAPS:
			taps.clear()
			launch_city_bench())


## Lance le banc de mesure de la cité (un seul à la fois).
func launch_city_bench() -> CanvasLayer:
	if CityBench.running:
		return null
	return CityBench.launch(game.get_tree().root)


func _covered() -> bool:
	return is_instance_valid(game.tutorial.book) or game.feedback.visible


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and not _covered() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## Geste de retour depuis le bord gauche. Observé sans être consommé : le défilement vertical et les
## boutons gardent leurs touchers tant que le geste n’est pas reconnu.
func _input(event: InputEvent) -> void:
	if not visible or _covered():
		_swipe_finger = NO_FINGER
		return
	var points := Ui.point_scale(self)
	if event is InputEventScreenTouch:
		if event.pressed and _swipe_finger == NO_FINGER:
			var local: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
			if local.x * points <= EDGE_POINTS + game.safe_insets.x:
				_swipe_finger = event.index
				_swipe_start = event.position
		elif not event.pressed and event.index == _swipe_finger:
			_swipe_finger = NO_FINGER
	elif event is InputEventScreenDrag and event.index == _swipe_finger:
		var travel: Vector2 = (event.position - _swipe_start) * points
		if travel.x >= SWIPE_POINTS and travel.x > absf(travel.y) * 1.5:
			_swipe_finger = NO_FINGER
			get_viewport().set_input_as_handled()
			close()
