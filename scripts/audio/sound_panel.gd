extends RefCounted
## Section « Son » de l’écran Réglages, sur parchemin : l’interrupteur général « Son du jeu » en tête
## (musique et bruitages d’un geste), puis les volumes Musique et Bruitages et la coupure des bruitages.
## Chaque geste passe par audio_director.gd (set_levels), qui mémorise le tout dans son.cfg.

const Ui = preload("res://scripts/ui.gd")
const Fiche = preload("res://scripts/ui_fiche.gd")

const SOUND := "Son du jeu"
const MUTE_EFFECTS := "Couper les bruitages"
const CREDIT := "Musique : Willow Lane Waltz — turning_pages (Pixabay)"
const SILENT := "Son coupé : ni musique ni bruitages."
## Opacité des volumes tant que le son du jeu est coupé : ils restent réglables pour la reprise.
const DIMMED := 0.5

static var _knob: Texture2D


static func build(director: Node, parent: VBoxContainer) -> void:
	var master := Fiche.switch(SOUND, director.sound_on)
	master.name = "SonDuJeu"
	parent.add_child(master)
	var silent := Fiche.words(SILENT, "caption", Fiche.SECONDARY)
	silent.name = "SonCoupe"
	parent.add_child(silent)
	var levels := Ui.stack(4)
	levels.name = "NiveauxSon"
	parent.add_child(levels)
	var music := _slider(levels, "Musique", director.music_volume)
	var effects := _slider(levels, "Bruitages", director.effects_volume)
	var mute := Fiche.switch(MUTE_EFFECTS, director.effects_muted)
	mute.name = "CouperBruitages"
	levels.add_child(mute)
	parent.add_child(Fiche.words(CREDIT, "caption", Fiche.SECONDARY))
	var show_master := func(on: bool) -> void:
		silent.visible = not on
		levels.modulate.a = 1.0 if on else DIMMED
	show_master.call(director.sound_on)
	master.toggled.connect(func(on: bool) -> void:
		director.set_sound_on(on)
		show_master.call(on))
	music.value_changed.connect(func(value: float) -> void:
		director.set_levels(value / 100, director.effects_volume, director.effects_muted))
	effects.value_changed.connect(func(value: float) -> void:
		director.set_levels(director.music_volume, value / 100, director.effects_muted))
	mute.toggled.connect(func(value: bool) -> void:
		director.set_levels(director.music_volume, director.effects_volume, value))


static func _slider(parent: VBoxContainer, title: String, level: float) -> HSlider:
	var label := Fiche.words("", "body")
	parent.add_child(label)
	var slider := HSlider.new()
	slider.name = "Volume" + title
	slider.accessibility_name = title
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.step = 1
	slider.value = roundf(100 * level)
	var track := Ui.box(Fiche.SOFT, Fiche.RULE, 3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	slider.add_theme_stylebox_override("slider", track)
	var filled := Ui.box(Fiche.GREEN, Fiche.CLEAR, 3)
	filled.content_margin_top = 3
	filled.content_margin_bottom = 3
	slider.add_theme_stylebox_override("grabber_area", filled)
	slider.add_theme_stylebox_override("grabber_area_highlight", filled)
	for state in ["grabber", "grabber_highlight", "grabber_disabled"]:
		slider.add_theme_icon_override(state, _knob_icon())
	Ui.point_layout(slider, func(points: float) -> void:
		slider.custom_minimum_size = Vector2(0, ceilf(Fiche.TARGET / points)))
	parent.add_child(slider)
	var display := func(value: float) -> void: label.text = "%s · %d %%" % [title, roundi(value)]
	slider.value_changed.connect(display)
	display.call(slider.value)
	return slider


static func _knob_icon() -> Texture2D:
	if _knob == null:
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="26" height="26"><circle cx="13" cy="13" r="10.5" fill="#%s" stroke="#%s" stroke-width="3"/></svg>' \
			% [Fiche.PAPER.to_html(false), Fiche.GREEN.to_html(false)]
		var image := Image.new()
		image.load_svg_from_string(svg)
		_knob = ImageTexture.create_from_image(image)
	return _knob
