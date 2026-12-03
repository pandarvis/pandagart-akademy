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
const TouchScroll = preload("res://scripts/touch_scroll.gd")
const STAT_ICONS := {"attack": preload("res://assets/interface/stat-attaque.svg"),
	"defense": preload("res://assets/interface/stat-defense.svg")}
## Statistiques mises en avant en tête de fiche et sur les cartes, puis les autres en plus petit.
const HEADLINE_STATS := ["attack", "defense"]
const MINOR_STATS := ["shield", "initiative", "morale", "efficiency", "hp"]
const PERCENT_STATS := ["morale", "efficiency"]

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
var _scroll: TouchScroll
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
	# Défilement d’un doigt partout sur la carte, avec inertie ; le focus clavier reste suivi.
	_scroll = TouchScroll.new()
	_scroll.name = "DefilementHeros"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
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
	if entering:
		_scroll.stop_glide()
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
	var stats := troop_stats(id)
	card.accessibility_name = "%s · %s · %s · Attaque %s · Défense %s" % [hero["name"], Catalog.FACTIONS[faction]["name"],
		hero["active"]["name"], short_number(stats["attack"]), short_number(stats["defense"])]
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
	var figures := Ui.stack(2)
	figures.name = "Stats_" + id
	figures.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(figures)
	for key: String in HEADLINE_STATS:
		var figure := Ui.row(5)
		figure.name = "Stat_" + key
		figures.add_child(figure)
		figure.add_child(_stat_icon(key, 18.0))
		var value := _figure(short_number(stats[key]), 19.0)
		figure.add_child(value)
	return card


## Moyennes par combattant de la troupe type de la faction du héros : un combattant de chaque type,
## hors terrain et équipement. Valeurs effectives du calcul de combat (army_stats), avec ou sans
## les passives du héros : affichage seulement, aucune règle n’en dépend.
static func troop_stats(id: String, led := true) -> Dictionary:
	var faction: String = Catalog.HEROES[id]["faction"]
	var army := {}
	for unit_id: String in Catalog.UNITS:
		if Catalog.UNITS[unit_id]["faction"] == faction:
			army[unit_id] = 1
	var groups := Stats.effective_army(army, {"hero": id} if led else {})
	var totals := {}
	for key: String in Catalog.STAT_KEYS:
		totals[key] = 0.0
	var count := 0
	for unit_id: String in groups:
		var group: Dictionary = groups[unit_id]
		count += int(group["count"])
		for key: String in Catalog.STAT_KEYS:
			totals[key] += float(group["stats"][key]) * int(group["count"])
	for key: String in totals:
		totals[key] /= maxi(count, 1)
	return totals


## Nombre court pour l’affichage : au dixième près, virgule décimale.
static func short_number(value: float) -> String:
	var rounded := snappedf(value, 0.1)
	if is_equal_approx(rounded, roundf(rounded)):
		return str(roundi(rounded))
	return ("%.1f" % rounded).replace(".", ",")


func _stat_icon(key: String, size_points: float) -> TextureRect:
	var icon := Ui.texture_icon(STAT_ICONS[key], 0)
	icon.name = "Icone_" + key
	Ui.point_layout(icon, func(points: float) -> void:
		icon.custom_minimum_size = Vector2(size_points, size_points) / points)
	return icon


func _figure(text: String, size_points: float, color := Fiche.INK) -> Label:
	var label := Label.new()
	label.name = "Valeur"
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_override("font", Fiche.face("title"))
	Ui.point_layout(label, func(points: float) -> void:
		label.add_theme_font_size_override("font_size", maxi(1, roundi(size_points / points))))
	return label


## Ligne de tête de la fiche : Attaque et Défense en gros chiffres, les autres statistiques en petit.
func _headline(content: VBoxContainer, id: String) -> void:
	var led := troop_stats(id)
	var plain := troop_stats(id, false)
	var first_name := String(Catalog.HEROES[id]["name"]).get_slice(" ", 0)
	var block := Ui.stack(6)
	block.name = "StatsPrincipales"
	content.add_child(block)
	var tiles := Ui.row(10)
	block.add_child(tiles)
	for key: String in HEADLINE_STATS:
		var tile := Ui.panel(Ui.box(Fiche.PAPER, Fiche.RULE, 7, 12, 8))
		tile.name = "Stat_" + key
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.accessibility_name = "%s %s" % [STATS[key], short_number(led[key])]
		tiles.add_child(tile)
		var line := Ui.row(10)
		tile.add_child(line)
		line.add_child(_stat_icon(key, 36.0))
		var words := Ui.stack(0)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(words)
		words.add_child(Fiche.words(STATS[key], "caption", Fiche.SECONDARY))
		words.add_child(_figure(short_number(led[key]), 32.0))
		var gain: float = led[key] - plain[key]
		if absf(gain) >= 0.05:
			words.add_child(Fiche.words("%s avec %s" % [_signed_short(gain), first_name], "caption", Fiche.GREEN))
	var others := PackedStringArray()
	for key: String in MINOR_STATS:
		others.append("%s %s%s" % [STATS[key], short_number(led[key]), " %" if key in PERCENT_STATS else ""])
	var minor := Fiche.words(" · ".join(others))
	minor.name = "StatsSecondaires"
	block.add_child(minor)
	block.add_child(Fiche.words("Moyenne par combattant d’une troupe type de la faction, menée par %s." % first_name,
		"caption", Fiche.SECONDARY))


static func _signed_short(value: float) -> String:
	return ("+" if value >= 0.0 else "−") + short_number(absf(value))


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
	_headline(content, id)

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
