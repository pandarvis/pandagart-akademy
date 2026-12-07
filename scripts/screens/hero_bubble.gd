extends Control
## Portrait illustré, identité et réplique. L’écran hôte choisit le texte et les commandes.

const Ui = preload("res://scripts/ui.gd")
const Fiche = preload("res://scripts/ui_fiche.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Portraits = preload("res://scripts/hero_portraits.gd")
const SHADE := Color("#101c22")

var _picture: Portraits.Illustration
var _identity: Label
var _role: Label
var _dialogue: Label
var _safe: MarginContainer
var _words: VBoxContainer
var _paper: PanelContainer
var _tail: Control
var _insets := Vector4i.ZERO
var _footer := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var background := ColorRect.new()
	background.color = SHADE
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var gradient := Gradient.new()
	gradient.set_color(0, Color(SHADE, 0.0))
	gradient.add_point(0.52, Color(SHADE, 0.90))
	gradient.set_color(gradient.get_point_count() - 1, SHADE)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.5, 0.0)
	texture.fill_to = Vector2(0.5, 1.0)
	texture.width = 4
	texture.height = 256
	var veil := TextureRect.new()
	veil.texture = texture
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.anchor_top = 0.43

	_safe = MarginContainer.new()
	_safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_safe)
	_safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_words = Ui.stack(0)
	_words.name = "Texte"
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_words.size_flags_vertical = Control.SIZE_SHRINK_END
	_safe.add_child(_words)
	_identity = Fiche.words("", "title", Ui.TEXT)
	_identity.name = "Nom"
	_words.add_child(_identity)
	_role = Fiche.words("", "caption", Ui.GOLD)
	_role.name = "Titre"
	_words.add_child(_role)

	_tail = Control.new()
	_tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tail.draw.connect(_draw_tail)
	_words.add_child(_tail)
	_paper = PanelContainer.new()
	_paper.name = "BulleDialogue"
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_words.add_child(_paper)
	_dialogue = Fiche.words("")
	_paper.add_child(_dialogue)
	Ui.point_layout(self, _layout)


func present(hero_id: String, dialogue: String) -> void:
	var hero: Dictionary = Catalog.HEROES[hero_id]
	_identity.text = hero["name"]
	_role.text = "%s · %s" % [hero["role"], Catalog.FACTIONS[hero["faction"]]["name"]]
	_dialogue.text = dialogue
	if is_instance_valid(_picture):
		remove_child(_picture)
		_picture.queue_free()
	_picture = Portraits.Illustration.new()
	_picture.setup(hero_id)
	_picture.anchor = Vector2(0.5, 0.28)
	add_child(_picture)
	move_child(_picture, 1)
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var moving := Ui.Motion.has_movement() and not Ui.Motion.power_saving()
	var picture := _picture
	picture.modulate.a = 0.25
	picture.zoom = 1.04 if moving else 1.0
	Ui.Motion.Transition.run(picture, &"portrait", 0.34 if moving else Ui.Motion.FADE_REDUCED,
		func(t: float) -> void:
			picture.modulate.a = lerpf(0.25, 1.0, t)
			if moving:
				picture.zoom = lerpf(1.04, 1.0, t))


func fit_safe_area(insets: Vector4i, footer := 0.0) -> void:
	_insets = insets
	_footer = footer
	if is_instance_valid(_safe):
		_layout(Ui.point_scale(self))


func _layout(points: float) -> void:
	var sides := roundi(22.0 / points)
	_safe.add_theme_constant_override("margin_left", _insets.x + sides)
	_safe.add_theme_constant_override("margin_right", _insets.z + sides)
	_safe.add_theme_constant_override("margin_top", _insets.y)
	_safe.add_theme_constant_override("margin_bottom", _insets.w + roundi(_footer / points))
	_identity.add_theme_font_size_override("font_size", roundi(34.0 / points))
	_role.add_theme_font_size_override("font_size", roundi(15.0 / points))
	_dialogue.add_theme_font_size_override("font_size", roundi(17.0 / points))
	_dialogue.add_theme_constant_override("line_spacing", roundi(3.0 / points))
	_paper.add_theme_stylebox_override("panel", Ui.box(Fiche.PAPER, Color.TRANSPARENT,
		roundi(14.0 / points), roundi(16.0 / points), roundi(13.0 / points)))
	_tail.custom_minimum_size.y = roundi(20.0 / points)
	_tail.queue_redraw()


func _draw_tail() -> void:
	var points := Ui.point_scale(_tail)
	var bottom := _tail.size.y
	_tail.draw_colored_polygon(PackedVector2Array([
		Vector2(32.0 / points, bottom - 11.0 / points), Vector2(54.0 / points, bottom),
		Vector2(36.0 / points, bottom),
	]), Fiche.PAPER)
