extends CanvasLayer
## Scène d’arrivée : l’illustration plein écran du héros qui vient de rejoindre l’Académie.
## Un toucher (ou Échap, Entrée, Espace) la ferme. Elle ne garde aucun état : c’est
## heroes_screen.gd qui décide quand la montrer, une seule fois par héros et par partie ouverte.

signal closed(hero_id: String)

const Ui = preload("res://scripts/ui.gd")
const Fiche = preload("res://scripts/ui_fiche.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Portraits = preload("res://scripts/hero_portraits.gd")

const LAYER := 9
const APPEAR := 0.7
const CLOSE := 0.18
const START_ZOOM := 1.06
const NIGHT := Color("#0b0d1c")

var hero_id := ""
var root: Control
var picture: Portraits.Illustration
var words: VBoxContainer
var _closing := false
var _safe: MarginContainer
var _previous_focus: WeakRef


func _init(id: String) -> void:
	hero_id = id
	layer = LAYER
	name = "ArriveeHeros"


func _ready() -> void:
	var hero: Dictionary = Catalog.HEROES[hero_id]
	root = Control.new()
	root.name = "Scene"
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.focus_mode = Control.FOCUS_ALL
	root.accessibility_name = "%s rejoint l’Académie. Touchez pour continuer." % hero["name"]
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.gui_input.connect(_on_input)

	var night := ColorRect.new()
	night.color = NIGHT
	night.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(night)
	night.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	picture = Portraits.Illustration.new()
	picture.setup(hero_id)
	picture.anchor = Vector2(0.5, 0.3)
	root.add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Voile bas : le texte reste lisible quelle que soit l’illustration.
	var veil := TextureRect.new()
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gradient := Gradient.new()
	gradient.set_color(0, Color(NIGHT, 0.0))
	gradient.set_color(1, Color(NIGHT, 0.92))
	gradient.add_point(0.55, Color(NIGHT, 0.62))
	var shade := GradientTexture2D.new()
	shade.gradient = gradient
	shade.fill_from = Vector2(0.5, 0.0)
	shade.fill_to = Vector2(0.5, 1.0)
	shade.width = 4
	shade.height = 128
	veil.texture = shade
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	veil.stretch_mode = TextureRect.STRETCH_SCALE
	root.add_child(veil)
	veil.anchor_top = 0.52
	veil.anchor_bottom = 1.0
	veil.anchor_right = 1.0

	_safe = MarginContainer.new()
	_safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_safe)
	_safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	words = Ui.stack(6)
	words.name = "Texte"
	words.size_flags_vertical = Control.SIZE_SHRINK_END
	_safe.add_child(words)
	var faction: String = Catalog.FACTIONS[hero["faction"]]["name"]
	var welcome := Fiche.words("Rejoint l’Académie", "caption", Ui.GOLD)
	welcome.name = "Accueil"
	words.add_child(welcome)
	var title := Fiche.words(hero["name"], "title", Ui.TEXT)
	title.name = "Nom"
	words.add_child(title)
	var subtitle := Fiche.words("%s · %s" % [hero["role"], faction], "caption", Ui.MUTED)
	subtitle.name = "Titre"
	words.add_child(subtitle)
	var quote := Fiche.words("« %s »" % hero["chara_design"]["quote"], "body", Ui.TEXT)
	quote.name = "Citation"
	words.add_child(quote)
	var hint := Fiche.words("Touchez pour continuer", "caption", Ui.SOFT)
	hint.name = "Invite"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.add_child(hint)
	Ui.point_layout(words, func(points: float) -> void:
		title.add_theme_font_size_override("font_size", roundi(34.0 / points))
		words.add_theme_constant_override("separation", roundi(6.0 / points))
		_fit_safe_area(points))
	_appear()
	var focused := get_viewport().gui_get_focus_owner()
	_previous_focus = weakref(focused) if focused != null else null
	root.grab_focus.call_deferred()


func fit_safe_area(insets: Vector4i) -> void:
	set_meta(&"safe_insets", insets)
	if is_instance_valid(_safe):
		_fit_safe_area(Ui.point_scale(_safe))


func _fit_safe_area(points: float) -> void:
	var insets: Vector4i = get_meta(&"safe_insets", Vector4i.ZERO)
	_safe.add_theme_constant_override("margin_left", insets.x + roundi(24.0 / points))
	_safe.add_theme_constant_override("margin_right", insets.z + roundi(24.0 / points))
	_safe.add_theme_constant_override("margin_top", insets.y + roundi(24.0 / points))
	_safe.add_theme_constant_override("margin_bottom", insets.w + roundi(28.0 / points))


func is_open() -> bool:
	return is_inside_tree() and not _closing


func _appear() -> void:
	var moving := Ui.Motion.has_movement()
	root.modulate.a = 0.0
	picture.zoom = START_ZOOM if moving else 1.0
	words.modulate.a = 0.0
	Ui.Motion.Transition.run(root, &"_arrivee", APPEAR if moving else Ui.Motion.FADE_REDUCED * 2.0,
		func(t: float) -> void:
			root.modulate.a = minf(1.0, t * 1.6)
			picture.zoom = lerpf(START_ZOOM, 1.0, t) if moving and Ui.Motion.has_movement() else 1.0
			words.modulate.a = clampf((t - 0.35) / 0.65, 0.0, 1.0),
		Callable(), Tween.TRANS_CUBIC if moving else Tween.TRANS_LINEAR)


func close() -> void:
	if _closing:
		return
	_closing = true
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var from := root.modulate.a
	Ui.Motion.Transition.run(root, &"_arrivee", CLOSE if Ui.Motion.has_movement() else Ui.Motion.FADE_REDUCED,
		func(t: float) -> void: root.modulate.a = lerpf(from, 0.0, t),
		func() -> void:
			var previous: Control = _previous_focus.get_ref() as Control if _previous_focus != null else null
			if previous != null and previous.is_visible_in_tree():
				previous.grab_focus()
			closed.emit(hero_id)
			queue_free(),
		Tween.TRANS_QUAD, Tween.EASE_IN)


func _on_input(event: InputEvent) -> void:
	var released: bool = (event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventScreenTouch and not event.pressed)
	if released:
		root.accept_event()
		close()


func _unhandled_key_input(event: InputEvent) -> void:
	if not _closing and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept")):
		get_viewport().set_input_as_handled()
		close()
