extends PanelContainer
## Galerie plein écran et fiches issues du catalogue d’armée.

signal hero_opened(id: String)
signal back_requested

const Ui = preload("res://scripts/ui.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Portraits = preload("res://scripts/hero_portraits.gd")
const Stats = preload("res://scripts/army_stats.gd")
const Battle = preload("res://scripts/battle_engine.gd")

const FACTION_COLORS := {"aube": Ui.MOSS, "cendres": Ui.ALERT, "humains": Ui.GOLD}
const APPEARANCE := {"silhouette": "Silhouette", "outfit": "Tenue", "palette": "Palette",
	"posture": "Posture", "features": "Signes distinctifs"}
const STATS := {"attack": "Attaque", "defense": "Défense", "shield": "Bouclier", "hp": "Vie",
	"morale": "Moral", "initiative": "Initiative", "efficiency": "Efficacité"}
const ROLES := {"ligne": "Unités de ligne", "mage": "Mages", "tireur": "Tireurs",
	"creature": "Créatures", "cavalerie": "Cavalerie", "artillerie": "Artillerie"}

var _title: Label
var _scroll: ScrollContainer
var _footer: VBoxContainer
var _page := ""
var _gallery_scroll := 0


func _ready() -> void:
	name = "GalerieHeros"
	var paper := Color(Ui.SHEET.darkened(0.10), 1.0)
	add_theme_stylebox_override("panel", Ui.box(paper, Color.TRANSPARENT, 0, 16, 12))
	var layout := Ui.stack(8)
	add_child(layout)
	var bar := Ui.row(8)
	layout.add_child(bar)
	_title = Ui.label("", 34, Ui.TEXT, true, true)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(_title)
	var back := Ui.button("Retour")
	back.custom_minimum_size.y = 49
	back.pressed.connect(func() -> void: back_requested.emit())
	bar.add_child(back)
	layout.add_child(Ui.Motion.StemRule.new())
	_scroll = ScrollContainer.new()
	_scroll.name = "DefilementHeros"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	layout.add_child(_scroll)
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
	if id.is_empty():
		_title.text = "Choisir un héros" if choosing else "Galerie des héros"
		for hero_id in Catalog.HEROES:
			content.add_child(_card(hero_id, hero_id == selected))
	else:
		_title.text = "Fiche du héros"
		_detail(content, id, equipment, familiar)
		_footer.add_child(Ui.rule())
		if entering:
			Ui.Motion.reveal_detail(content)

	_footer.visible = not id.is_empty()
	_scroll.set_deferred("scroll_vertical", scroll_position)
	return _footer


func _card(id: String, selected: bool) -> Button:
	var hero: Dictionary = Catalog.HEROES[id]
	var faction: String = hero["faction"]
	var tint: Color = FACTION_COLORS[faction]
	var card := Ui.button("")
	card.name = "Heros_" + id
	card.accessibility_name = "%s · %s · %s" % [hero["name"], Catalog.FACTIONS[faction]["name"], hero["active"]["name"]]
	if selected:
		card.accessibility_name += " · À la tête de la troupe"
	var outline := Ui.GOLD if selected else Color(tint, 0.30)
	Ui.button_surfaces(card, Ui.box(Ui.SURFACE, outline, 12),
		Ui.box(Ui.PANEL, Color(tint, 0.82), 12))
	card.custom_minimum_size.y = 90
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
	text.add_child(_single_line(hero["name"], 26, Ui.TEXT, true))
	text.add_child(_single_line(Catalog.FACTIONS[faction]["name"], 15, tint))
	text.add_child(_single_line(hero["active"]["name"], 16, Ui.MUTED))
	return card


func _detail(content: VBoxContainer, id: String, equipment: Callable, familiar: Callable) -> void:
	var hero: Dictionary = Catalog.HEROES[id]
	var faction: String = hero["faction"]
	var tint: Color = FACTION_COLORS[faction]
	var design: Dictionary = hero["chara_design"]
	var portraits := Ui.row(8)
	content.add_child(portraits)
	var frame := AspectRatioContainer.new()
	frame.custom_minimum_size.y = 282
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.stretch_mode = AspectRatioContainer.STRETCH_FIT
	portraits.add_child(frame)
	var portrait := _portrait(id, 0)
	portrait.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_child(portrait)
	portraits.add_child(familiar.call(id))

	var identity := Ui.stack(2)
	content.add_child(identity)
	identity.add_child(Ui.label(hero["name"], 38, Ui.TEXT, true, true))
	identity.add_child(Ui.label("%s · %s" % [Catalog.FACTIONS[faction]["name"], hero["role"]],
		16, tint, false, true))

	identity.add_child(Ui.label("Allégeance · %s · %s" % [hero["alignment"], hero["origin"]], 16, Ui.MUTED))

	var quote := Ui.panel(Ui.box(Ui.SURFACE, Color(tint, 0.42), 10, 14, 9))
	content.add_child(quote)
	quote.add_child(Ui.label("« %s »" % design["quote"], 26, Ui.GOLD, true, true))
	content.add_child(Ui.label(design["personality"], 18, Ui.TEXT, false, true))

	var appearance := _section(content, "Portrait du personnage")
	for key in APPEARANCE:
		appearance.add_child(Ui.label(APPEARANCE[key], 16, tint))
		appearance.add_child(Ui.label(design[key], 17, Ui.TEXT, false, true))

	var active: Dictionary = hero["active"]
	var ability := _section(content, "Capacité active")
	ability.add_child(Ui.label(active["name"], 24, Ui.GOLD, true, true))
	ability.add_child(Ui.label(active["description"], 17, Ui.TEXT, false, true))
	var effect := _active_effect(active["effect"])
	if not effect.is_empty():
		ability.add_child(Ui.label(effect, 16, Ui.TEXT, false, true))
	var charge: Dictionary = active["recharge"]
	var minutes := float(charge["max"]) * Battle.BASE_TURN_SECONDS / (60.0 * float(charge["per_turn"]))
	ability.add_child(Ui.label("Recharge complète · %s min" % _number(minutes), 16, tint))
	if charge["initial"] == charge["max"]:
		ability.add_child(Ui.label("Jauge pleine au début du combat.", 16, Ui.MUTED, false, true))

	var passives := _section(content, "Passives")
	passives.add_child(Ui.label("S’appliquent aux unités de la même faction.", 16, Ui.MUTED, false, true))
	for passive in hero["passives"]:
		passives.add_child(Ui.label(passive["name"], 22, Ui.GOLD, true, true))
		passives.add_child(Ui.label(_passive_description(passive), 17, Ui.TEXT, false, true))
	_show_army_example(content, id, faction)

	equipment.call(_section(content, "Équipement"), id)


func _portrait(id: String, size_px: int) -> TextureRect:
	var image := Ui.texture_icon(Portraits.texture_for(id), size_px)
	image.name = "Portrait_" + id
	image.accessibility_name = Catalog.HEROES[id]["name"]
	return image


func _single_line(value: String, font_size: int, color: Color, serif := false) -> Label:
	var line := Ui.label(value, font_size, color, serif)
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return line


func _section(parent: VBoxContainer, title: String) -> VBoxContainer:
	var section := Ui.stack(6)
	parent.add_child(section)
	section.add_child(Ui.rule())
	section.add_child(Ui.label(title, 27, Ui.TEXT, true, true))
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
	section.add_child(Ui.label("Un combattant de chaque type de la faction, hors terrain et équipement.",
		16, Ui.MUTED, false, true))
	section.add_child(Ui.label(" · ".join(names), 16, Ui.TEXT, false, true))
	section.add_child(Ui.label("Statistiques modifiées par combattant · sans puis avec le héros",
		15, Ui.MUTED, false, true))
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
			section.add_child(Ui.label(Catalog.UNITS[unit_id]["name"], 18, Ui.GOLD, false, true))
			section.add_child(Ui.label(" · ".join(changes), 17, Ui.TEXT, false, true))


func _signed(value: float) -> String:
	return ("+" if value >= 0.0 else "−") + _number(absf(value))


func _number(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(roundi(value))
	return ("%0.2f" % value).rstrip("0").replace(".", ",")
