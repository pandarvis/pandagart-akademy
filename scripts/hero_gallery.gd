extends PanelContainer
## Galerie plein écran et fiches issues du catalogue d’armée.

signal hero_opened(id: String)
signal back_requested

const Ui = preload("res://scripts/ui.gd")
const Fiche = preload("res://scripts/ui_fiche.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Portraits = preload("res://scripts/hero_portraits.gd")
const Stats = preload("res://scripts/army_stats.gd")
const Battle = preload("res://scripts/battle_engine.gd")

const FACTION_COLORS := {"aube": Fiche.GREEN, "cendres": Fiche.RED, "humains": Fiche.INK}
const APPEARANCE := {"silhouette": "Silhouette", "outfit": "Tenue", "palette": "Palette",
	"posture": "Posture", "features": "Signes distinctifs"}
const STATS := {"attack": "Attaque", "defense": "Défense", "shield": "Bouclier", "hp": "Vie",
	"morale": "Moral", "initiative": "Initiative", "efficiency": "Efficacité"}
const ROLES := {"ligne": "Unités de ligne", "mage": "Mages", "tireur": "Tireurs",
	"creature": "Créatures", "cavalerie": "Cavalerie", "artillerie": "Artillerie"}
## Hauteur du bandeau illustré de la fiche, en points.
const BANNER_HEIGHT := 340.0
## Hauteur d’une carte de la galerie, en points : vignette de 74 et marges.
const CARD_HEIGHT := 92.0

var _title: Label
var _emblem: TextureRect
var _note: Label
var _back: Button
var help_row: HBoxContainer
var _scroll: ScrollContainer
var _footer: VBoxContainer
var _page := ""
var _gallery_scroll := 0


func _ready() -> void:
	name = "GalerieHeros"
	add_theme_stylebox_override("panel", Ui.parchment(24, 21))
	var layout := Ui.stack(8)
	add_child(layout)
	var header := Fiche.header("", "", null, func() -> void: back_requested.emit(), true)
	_title = header.find_child("Titre", true, false)
	_emblem = header.get_node("Embleme")
	Portraits.round_corners(_emblem, 5.0)
	_note = header.find_child("Contexte", true, false)
	_back = header.get_node("Fermer")
	layout.add_child(header)
	layout.add_child(Fiche.rule())
	_scroll = ScrollContainer.new()
	_scroll.name = "DefilementHeros"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	layout.add_child(_scroll)
	help_row = Ui.row(0)
	help_row.alignment = BoxContainer.ALIGNMENT_END
	layout.add_child(help_row)
	_footer = Ui.stack(5)
	layout.add_child(_footer)


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back_requested.emit()


func display(id: String, selected: String, choosing: bool, equipment: Callable, familiar: Callable) -> VBoxContainer:
	var entering := id != _page
	var scroll_position := 0
	if _page.is_empty():
		_gallery_scroll = _scroll.scroll_vertical
	if not entering:
		scroll_position = _scroll.scroll_vertical
	elif id.is_empty():
		scroll_position = _gallery_scroll
	_page = id
	for parent in [_scroll, _footer]:
		for child in parent.get_children():
			parent.remove_child(child)
			child.queue_free()

	var content := Ui.stack(8 if id.is_empty() else 14)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(content)
	_emblem.visible = not id.is_empty()
	_note.visible = not id.is_empty()
	if id.is_empty():
		_title.text = "Choisir un héros" if choosing else "Galerie des héros"
		for hero_id in Catalog.HEROES:
			content.add_child(_card(hero_id, hero_id == selected))
	else:
		var hero: Dictionary = Catalog.HEROES[id]
		_title.text = hero["name"]
		_note.text = "%s · %s" % [Catalog.FACTIONS[hero["faction"]]["name"], hero["role"]]
		_emblem.texture = Portraits.texture_for(id)
		_detail(content, id, equipment, familiar)
		_footer.add_child(Fiche.rule())
		if entering:
			Ui.Motion.reveal_detail(content)

	_back.accessibility_name = "Retour depuis " + _title.text
	_footer.visible = not id.is_empty()
	_scroll.set_deferred("scroll_vertical", scroll_position)
	return _footer


func body() -> VBoxContainer:
	return _scroll.get_child(0) as VBoxContainer


func _card(id: String, selected: bool) -> Button:
	var hero: Dictionary = Catalog.HEROES[id]
	var faction: String = hero["faction"]
	var tint: Color = FACTION_COLORS[faction]
	var card := Fiche.button("")
	card.name = "Heros_" + id
	card.accessibility_name = "%s · %s · %s" % [hero["name"], Catalog.FACTIONS[faction]["name"], hero["active"]["name"]]
	if selected:
		card.accessibility_name += " · À la tête de la troupe"
	var outline := Fiche.GREEN if selected else Fiche.RULE
	Ui.button_surfaces(card, Ui.box(Fiche.PAPER, outline, 7),
		Ui.box(Fiche.SOFT, tint, 7))
	# Après le gabarit des boutons de fiche (44 pt) : la carte garde la hauteur de sa vignette.
	Ui.point_layout(card, func(points: float) -> void:
		card.custom_minimum_size = Vector2(0.0, CARD_HEIGHT / points)
		(card as Ui.Motion.SoftButton).set_paint(CARD_HEIGHT, 0.0, points))
	card.pressed.connect(func() -> void: hero_opened.emit(id))

	var margin := MarginContainer.new()
	margin.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	card.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 12)
	var row := Ui.row(12)
	margin.add_child(row)
	row.add_child(_portrait(id, 74))
	var text := Ui.stack(1)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	text.add_child(Fiche.words(hero["name"], "section"))
	text.add_child(Fiche.words(Catalog.FACTIONS[faction]["name"], "caption", tint))
	text.add_child(Fiche.words(hero["active"]["name"], "caption", Fiche.SECONDARY))
	return card


func _detail(content: VBoxContainer, id: String, equipment: Callable, familiar: Callable) -> void:
	var hero: Dictionary = Catalog.HEROES[id]
	var faction: String = hero["faction"]
	var tint: Color = FACTION_COLORS[faction]
	var design: Dictionary = hero["chara_design"]
	# Bandeau : l’illustration couvre la largeur, visage en haut, puis se fond dans le parchemin.
	var banner := Portraits.Illustration.new()
	banner.setup(id)
	banner.radius_points = Portraits.CORNER
	banner.fade_from = 0.58
	banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.point_layout(banner, func(points: float) -> void: banner.custom_minimum_size.y = BANNER_HEIGHT / points)
	content.add_child(banner)
	var companion: Control = familiar.call(id)
	banner.add_child(companion)
	companion.anchor_left = 1.0
	companion.anchor_right = 1.0
	companion.anchor_top = 1.0
	companion.anchor_bottom = 1.0
	companion.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	companion.grow_vertical = Control.GROW_DIRECTION_BEGIN

	var identity := Ui.stack(2)
	content.add_child(identity)
	identity.add_child(Fiche.words("Allégeance · %s · %s" % [hero["alignment"], hero["origin"]], "caption", Fiche.SECONDARY))

	var quote := Ui.panel(Ui.box(Fiche.SOFT, Fiche.RULE, 7, 14, 9))
	content.add_child(quote)
	quote.add_child(Fiche.words("« %s »" % design["quote"], "section"))
	content.add_child(Fiche.words(design["personality"]))

	var appearance := _section(content, "Portrait du personnage")
	for key in APPEARANCE:
		appearance.add_child(Fiche.words(APPEARANCE[key], "caption", tint))
		appearance.add_child(Fiche.words(design[key]))

	var active: Dictionary = hero["active"]
	var ability := _section(content, "Capacité active")
	ability.add_child(Fiche.words(active["name"], "section"))
	ability.add_child(Fiche.words(active["description"]))
	var effect := _active_effect(active["effect"])
	if not effect.is_empty():
		ability.add_child(Fiche.words(effect))
	var charge: Dictionary = active["recharge"]
	var minutes := float(charge["max"]) * Battle.BASE_TURN_SECONDS / (60.0 * float(charge["per_turn"]))
	ability.add_child(Fiche.words("Recharge complète · %s min" % _number(minutes), "caption", tint))
	if charge["initial"] == charge["max"]:
		ability.add_child(Fiche.words("Jauge pleine au début du combat.", "caption", Fiche.SECONDARY))

	var passives := _section(content, "Passives")
	passives.add_child(Fiche.words("S’appliquent aux unités de la même faction.", "caption", Fiche.SECONDARY))
	for passive in hero["passives"]:
		passives.add_child(Fiche.words(passive["name"], "section"))
		passives.add_child(Fiche.words(_passive_description(passive)))
	_show_army_example(content, id, faction)

	equipment.call(_section(content, "Équipement"), id)


func _portrait(id: String, size_px: int) -> TextureRect:
	var image := Portraits.icon(id, size_px)
	image.name = "Portrait_" + id
	image.accessibility_name = Catalog.HEROES[id]["name"]
	return image


func _section(parent: VBoxContainer, title: String) -> VBoxContainer:
	var section := Ui.stack(6)
	parent.add_child(section)
	section.add_child(Fiche.rule())
	section.add_child(Fiche.words(title, "section"))
	return section


func _active_effect(effect: Dictionary) -> String:
	match effect["kind"]:
		"bonus_damage": return "+%s dégâts à la frappe." % effect["amount"]
		"barrier": return "Absorbe jusqu’à %s dégâts pour la troupe." % effect["amount"]
		"heal": return "Efface jusqu’à %s dégâts accumulés par la troupe." % effect["amount"]
		"interrupt_retaliation": return "Annule la prochaine riposte adverse."
		"piercing_strike": return "Ignore %s %% du bouclier adverse sur la frappe." % effect["shield_bypass_percent"]
		"restore_morale": return "+%s points de moral pour la troupe." % effect["amount"]
	return ""


func _passive_description(passive: Dictionary) -> String:
	var conditions: Dictionary = passive["conditions"]
	var target: String = ROLES.get(conditions.get("role"), "Unités magiques" if conditions.get("tag") == "magique" else "Troupe")
	var bonuses: PackedStringArray = []
	for key in Catalog.STAT_KEYS:
		if passive.get("flat", {}).has(key):
			var suffix := " points" if key in ["morale", "efficiency"] else ""
			bonuses.append("%s%s %s" % [_signed(passive["flat"][key]), suffix, STATS[key].to_lower()])
		if passive.get("percent", {}).has(key):
			bonuses.append("%s %% %s" % [_signed(passive["percent"][key]), STATS[key].to_lower()])
	return "%s · %s" % [target, " · ".join(bonuses)]


func _show_army_example(content: VBoxContainer, id: String, faction: String) -> void:
	var army := {}
	var names: PackedStringArray = []
	for unit_id in Catalog.UNITS:
		var unit: Dictionary = Catalog.UNITS[unit_id]
		if unit["faction"] == faction:
			army[unit_id] = 1
			names.append(unit["name"])
	var section := _section(content, "Effet sur une armée type")
	section.add_child(Fiche.words("Un combattant de chaque type de la faction, hors terrain et équipement.", "caption", Fiche.SECONDARY))
	section.add_child(Fiche.words(" · ".join(names)))
	section.add_child(Fiche.words("Statistiques modifiées par combattant · sans puis avec le héros", "caption", Fiche.SECONDARY))
	var baseline := Stats.effective_army(army)
	var led := Stats.effective_army(army, {"hero": id})
	for unit_id in led:
		var changes: PackedStringArray = []
		for key in Catalog.STAT_KEYS:
			var before: float = baseline[unit_id]["stats"][key]
			var after: float = led[unit_id]["stats"][key]
			if not is_equal_approx(before, after):
				var suffix := " %" if key in ["morale", "efficiency"] else ""
				changes.append("%s %s%s → %s%s (%s%s)" % [
					STATS[key], _number(before), suffix, _number(after), suffix, _signed(after - before),
					" pts" if not suffix.is_empty() else ""])
		if not changes.is_empty():
			section.add_child(Fiche.words(Catalog.UNITS[unit_id]["name"], "caption", Fiche.GREEN))
			section.add_child(Fiche.words(" · ".join(changes)))


func _signed(value: float) -> String:
	return ("+" if value >= 0.0 else "−") + _number(absf(value))


func _number(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(roundi(value))
	return ("%0.2f" % value).rstrip("0").replace(".", ",")
