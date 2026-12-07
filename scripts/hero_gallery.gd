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
const Strategy = preload("res://scripts/strategy.gd")
const Format = preload("res://scripts/ui_format.gd")
const Progress = preload("res://scripts/hero_progress.gd")
## L’apport se mesure sur des compagnies d’un combattant et s’affiche en soldats (P2).
const ArmyUnits = preload("res://scripts/army_units.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const StoryQuests = preload("res://scripts/story_quests.gd")
const STAT_ICONS := {"attack": preload("res://assets/interface/stat-attaque.svg"),
	"defense": preload("res://assets/interface/stat-defense.svg")}
const LOCK_ICON: Texture2D = preload("res://assets/interface/cadenas.svg")
## États d’un héros dans la galerie, d’après Strategy.hero_status et le niveau de l’Académie.
## trained : formé ; training : en formation ; available : niveau atteint, à former ;
## locked : niveau d’Académie insuffisant ; event : héros qui rejoint l’Académie sur un exploit
## (hero_events.gd) ou au terme d’une quête (story_quests.gd), sans formation ; lost : héros de quête
## perdu pour la partie ; reserved : héros d’une autre armée.
const STATE_ORDER := ["trained", "training", "available", "locked", "event", "lost", "reserved"]
## États grisés : portrait et illustration en niveaux de gris, pas de formation.
const GREYED := ["locked", "event", "lost", "reserved"]
## Opacité des statistiques et de la capacité d’un héros grisé : visibles, en plus discret.
const MUTED_ALPHA := 0.6
## Passage du gris aux couleurs d’un héros débloqué pendant la session, en secondes.
const UNLOCK_SECONDS := 0.6
const UNLOCK_SECONDS_REDUCED := 0.3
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
## Ligne de plus sur la carte d’un héros d’événement, en points : son indice tient sur deux lignes, et
## sa progression mesurable (« Caravanes sans perte : 6 / 10 ») en prend une autre.
const EVENT_LINE_HEIGHT := 19.0
## Effectif de la troupe type qui sert à chiffrer l’apport d’un héros sur sa fiche.
const WORTH_TROOP := 20
const PLURALS := {"garde": "gardes", "arcaniste": "arcanistes", "eclaireur": "éclaireurs",
	"cerf_lanterne": "cerfs-lanternes", "veille_vitrail": "veilleurs du vitrail",
	"legionnaire_cendres": "légionnaires", "arbaletrier_scories": "arbalétriers",
	"cendromancien": "cendromanciens", "molosse_cendres": "molosses", "portier_du_four": "portiers du four",
	"fusilier": "fusiliers", "tirailleur": "tirailleurs", "dragon_monte": "dragons montés",
	"artilleur": "servants de batterie", "guide_du_relais": "guides du relais"}

var _title: Label
var _emblem: TextureRect
var _note: Label
var _back: Button
var help_row: HBoxContainer
var _scroll: TouchScroll
var _footer: VBoxContainer
var _page := ""
var _gallery_scroll := 0
static var _worth_cache := {}
## État de chaque héros au dernier affichage (voir states_for).
var states := {}
## Héros dont la carte vient de passer du gris aux couleurs, au dernier affichage de la liste.
var unlocked_now: Array[String] = []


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


## État de chaque héros du catalogue pour la partie : affichage seulement, les règles restent celles
## de Strategy (hero_status, niveau d’Académie requis) et de hero_events.gd (exploits). Un héros
## d’événement pas encore arrivé porte « event » : indice et, quand elle est mesurable, progression.
static func states_for(world) -> Dictionary:
	var academy := int(world.building_level("academie"))
	var result := {}
	for id: String in Catalog.HEROES:
		if not Strategy.HEROES.has(id):
			result[id] = {"state": "reserved", "level": 0, "seconds": 0}
			continue
		var status := Strategy.hero_status(world, id)
		var level := int(Strategy.HEROES[id].get("level", 0))
		var state := "available"
		if status["trained"]:
			state = "trained"
		elif status["training"]:
			state = "training"
		elif status.get("lost", false):
			state = "lost"
		elif status["event"]:
			state = "event"
		elif academy < level:
			state = "locked"
		result[id] = {"state": state, "level": level, "seconds": int(status["seconds"])}
		if state in ["event", "lost"]:
			result[id]["event"] = StoryQuests.hero_progress(world, id) if status.get("quest", false) \
				else HeroEvents.progress(world, id)
		if status["trained"]:
			# Progression (niveau, rang, barre d’XP, étude) : hero_progress.gd via Strategy.
			result[id]["progress"] = Strategy.hero_progress(world, id).merged({"now": int(world.now),
				"selected": status["selected"]})
	return result


## Progression enregistrée au dernier affichage, vide pour un héros non formé.
func progress_of(id: String) -> Dictionary:
	return states.get(id, {}).get("progress", {})


## Insigne de rang : chiffre romain doré dans un écu rond ; vide (sans enfant visible) au rang 0.
static func rank_badge(rank: int, size_points: float) -> PanelContainer:
	var badge := PanelContainer.new()
	badge.name = "InsigneRang"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.visible = rank > 0
	badge.accessibility_name = Progress.RANK_TITLES[clampi(rank, 0, Progress.MAX_RANK)]
	var style := Ui.box(Color("#2c2a22"), Color("#d9b46a"), int(size_points), 0, 0, 2)
	badge.add_theme_stylebox_override("panel", style)
	var numeral := Label.new()
	numeral.name = "Chiffre"
	numeral.text = Progress.rank_name(rank)
	numeral.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	numeral.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	numeral.add_theme_color_override("font_color", Color("#f1d595"))
	numeral.add_theme_font_override("font", Fiche.face("title"))
	badge.add_child(numeral)
	Ui.point_layout(badge, func(points: float) -> void:
		badge.custom_minimum_size = Vector2(size_points, size_points) / points
		numeral.add_theme_font_size_override("font_size", maxi(1, roundi(size_points * 0.5 / points))))
	return badge


## Barre d’expérience fine, dorée ; ratio de 0 à 1 dans le niveau atteint.
static func xp_bar(ratio: float, caption: String) -> ProgressBar:
	var bar := Ui.progress_bar()
	bar.name = "BarreXP"
	bar.accessibility_name = caption
	Fiche.style_progress(bar, Color("#b8862f"))
	bar.max_value = 1000
	bar.value = roundf(clampf(ratio, 0.0, 1.0) * 1000.0)
	return bar


static func level_caption(progress: Dictionary) -> String:
	var caption := "Niv. %d" % int(progress.get("level", 1))
	if int(progress.get("rank", 0)) > 0:
		caption += " · Rang " + Progress.rank_name(int(progress["rank"]))
	return caption


## Ordre de la galerie : formés (le chef en tête), en formation, disponibles, puis verrouillés par
## niveau requis croissant, et enfin les héros d’une autre armée. Ordre du catalogue à égalité.
static func gallery_order(hero_states: Dictionary, selected := "") -> Array[String]:
	var ids: Array[String] = []
	var rank := {}
	var index := 0
	for id: String in Catalog.HEROES:
		ids.append(id)
		var info: Dictionary = hero_states.get(id, {})
		var state: String = info.get("state", "trained")
		var weight := STATE_ORDER.find(state) * 1000 + index
		if state == "locked":
			weight += int(info.get("level", 0)) * 100
		if state == "trained" and id == selected:
			weight -= 100
		rank[id] = weight
		index += 1
	ids.sort_custom(func(a: String, b: String) -> bool: return rank[a] < rank[b])
	return ids


func state_of(id: String) -> String:
	return states.get(id, {}).get("state", "trained")


## Le héros est grisé : niveau d’Académie insuffisant, exploit à accomplir ou héros d’une autre armée.
func is_greyed(id: String) -> bool:
	return state_of(id) in GREYED


## Indice et progression d’un héros d’événement au dernier affichage (HeroEvents.progress), sinon vide.
func event_of(id: String) -> Dictionary:
	return states.get(id, {}).get("event", {})


## Ligne de progression d’un héros d’événement (« Caravanes sans perte : 6 / 10 »), vide si l’exploit
## ne se mesure pas.
func event_progress(id: String) -> String:
	return str(event_of(id).get("text", ""))


## Version courte de la progression, pour la carte de la galerie (« Fièvre en cours · encore 11 h »).
func event_brief(id: String) -> String:
	return str(event_of(id).get("brief", event_progress(id)))


## Ligne d’état sous le nom : niveau requis, exploit, réservé, disponible, formé ou en formation.
func state_caption(id: String) -> String:
	var info: Dictionary = states.get(id, {})
	match info.get("state", ""):
		"locked": return "Académie niveau %s requise" % info["level"]
		"event": return "Rejoint l’Académie : " + str(event_of(id).get("short", "un exploit"))
		"lost": return "A quitté l’Académie"
		"reserved": return "Réservé aux %s" % Catalog.FACTIONS[Catalog.HEROES[id]["faction"]]["name"]
		"available": return "Disponible · formation %s" % Format.duration(int(info.get("seconds", 0)))
		"training": return "Formation en cours"
		"trained": return "Dans la troupe"
	return ""


## hero_states : état de chaque héros (states_for) ; fresh : héros débloqués depuis le dernier
## affichage, dont la carte passe du gris aux couleurs.
func display(id: String, selected: String, choosing: bool, equipment: Callable, familiar: Callable,
		hero_states := {}, fresh: Array[String] = []) -> VBoxContainer:
	states = hero_states
	unlocked_now.clear()
	var entering := id != _page or _scroll.get_child_count() == 0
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
		for hero_id in gallery_order(states, selected):
			var card := _card(hero_id, hero_id == selected)
			content.add_child(card)
			if hero_id in fresh and not is_greyed(hero_id):
				unlocked_now.append(hero_id)
				_play_unlock(card, hero_id)
		if entering and scroll_position == 0:
			Ui.Motion.reveal_rows(content)
	else:
		var hero: Dictionary = Catalog.HEROES[id]
		_title.text = hero["name"]
		_note.text = "%s · %s" % [Catalog.FACTIONS[hero["faction"]]["name"], hero["role"]]
		_emblem.texture = Portraits.texture_for(id)
		Portraits.set_grey(_emblem, 1.0 if is_greyed(id) else 0.0)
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
	var greyed := is_greyed(id)
	var state := state_of(id)
	var caption := state_caption(id)
	var card := Fiche.button("")
	card.name = "Heros_" + id
	card.set_meta(&"hero_state", state)
	var stats := troop_stats(id, true, int(progress_of(id).get("level", 1)))
	card.accessibility_name = "%s · %s · %s · Attaque %s · Défense %s" % [hero["name"], Catalog.FACTIONS[faction]["name"],
		hero["active"]["name"], short_number(stats["attack"]), short_number(stats["defense"])]
	if not caption.is_empty():
		card.accessibility_name += " · " + caption
	if selected:
		card.accessibility_name += " · À la tête de la troupe"
	var outline := Fiche.GREEN if selected else Fiche.RULE
	var paper := Fiche.PAPER.lerp(Fiche.SOFT, 0.55) if greyed else Fiche.PAPER
	Ui.button_surfaces(card, Ui.box(paper, outline, 7),
		Ui.box(Fiche.SOFT, Fiche.SECONDARY if greyed else tint, 7))
	# Après le gabarit des boutons de fiche (44 pt) : la carte garde la hauteur de sa vignette, plus deux
	# lignes au plus pour l’indice d’un exploit et sa progression.
	var height := CARD_HEIGHT + (EVENT_LINE_HEIGHT if state == "event" else 0.0) \
		+ (EVENT_LINE_HEIGHT if not event_brief(id).is_empty() else 0.0)
	Ui.point_layout(card, func(points: float) -> void:
		card.custom_minimum_size = Vector2(0.0, height / points)
		(card as Ui.Motion.SoftButton).set_paint(height, 0.0, points))
	card.pressed.connect(func() -> void: hero_opened.emit(id))

	var margin := MarginContainer.new()
	margin.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	card.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 12)
	var row := Ui.row(12)
	margin.add_child(row)
	var portrait := _portrait(id, 74 if progress_of(id).is_empty() else 68)
	Portraits.set_grey(portrait, 1.0 if greyed else 0.0)
	var progress := progress_of(id)
	if progress.is_empty():
		row.add_child(portrait)
	else:
		# Héros formé : la barre d’expérience court sous la vignette.
		var picture := Ui.stack(3)
		picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(picture)
		picture.add_child(portrait)
		picture.add_child(xp_bar(progress["ratio"], "Expérience · %d sur %d" % [progress["into"], progress["needed"]]))
		card.accessibility_name += " · Niveau %d" % progress["level"]
		if int(progress["rank"]) > 0:
			card.accessibility_name += " · Rang " + Progress.rank_name(progress["rank"])
	var text := Ui.stack(1)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	var title := Ui.row(5)
	text.add_child(title)
	if greyed:
		title.add_child(_lock_icon(15.0))
	var name_label := Fiche.words(hero["name"], "section", Fiche.SECONDARY if greyed else Fiche.INK)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(name_label)
	if not progress.is_empty():
		title.add_child(rank_badge(int(progress["rank"]), 22.0))
	text.add_child(Fiche.words(Catalog.FACTIONS[faction]["name"], "caption", Fiche.SECONDARY if greyed else tint))
	var ability := Fiche.words(hero["active"]["name"], "caption", Fiche.SECONDARY)
	text.add_child(ability)
	if not progress.is_empty():
		var status := "À l’étude" if progress["studying"] else caption
		caption = "Niv. %d · %s" % [progress["level"], status]
		if progress["studying"]:
			card.accessibility_name = card.accessibility_name.replace(" · Dans la troupe", " · À l’étude")
	if not caption.is_empty():
		text.add_child(_state_line(state, caption))
	var advance := event_brief(id)
	if not advance.is_empty():
		# Exploit mesurable : une ligne de progression sous l’indice, sur une carte un peu plus haute.
		var line := Fiche.words(advance, "caption", Fiche.INK)
		line.name = "ProgressionExploit"
		text.add_child(line)
		card.accessibility_name += " · " + advance
	var figures := Ui.stack(2)
	figures.name = "Stats_" + id
	figures.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(figures)
	for key: String in HEADLINE_STATS:
		var figure := Ui.row(5)
		figure.name = "Stat_" + key
		figures.add_child(figure)
		figure.add_child(_stat_icon(key, 18.0))
		var value := _figure(short_number(stats[key]), 19.0, Fiche.SECONDARY if greyed else Fiche.INK)
		figure.add_child(value)
	if greyed:
		ability.modulate.a = MUTED_ALPHA
		figures.modulate.a = MUTED_ALPHA
	return card


## Petit cadenas des héros verrouillés, devant le nom.
func _lock_icon(size_points: float) -> TextureRect:
	var icon := Ui.texture_icon(LOCK_ICON, 0)
	icon.name = "Cadenas"
	Ui.point_layout(icon, func(points: float) -> void:
		icon.custom_minimum_size = Vector2(size_points, size_points) / points)
	return icon


## Ligne d’état de la carte : pastille « Dans la troupe » ou « Formation en cours », sinon une légende.
func _state_line(state: String, caption: String) -> Control:
	if state in ["trained", "training"]:
		var badge := Ui.panel(Ui.box(Color(Fiche.GREEN, 0.14) if state == "trained" else Color(Fiche.RULE, 0.35),
			Fiche.CLEAR, 5, 6, 1))
		badge.name = "Etat"
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var words := Fiche.words(caption, "caption", Fiche.GREEN if state == "trained" else Fiche.INK)
		words.autowrap_mode = TextServer.AUTOWRAP_OFF
		badge.add_child(words)
		return badge
	var line := Fiche.words(caption, "caption", Fiche.GREEN if state == "available" else Fiche.SECONDARY)
	line.name = "Etat"
	return line


## Carte d’un héros débloqué pendant la session : le portrait passe du gris aux couleurs et la ligne
## d’état apparaît ; avec du mouvement, le portrait marque aussi une courte pulsation. Fondu seul si
## « Réduire les animations ».
func _play_unlock(card: Button, id: String) -> void:
	var portrait := card.find_child("Portrait_" + id, true, false) as Control
	var line := card.find_child("Etat", true, false) as Control
	var moving := Ui.Motion.has_movement()
	card.set_meta(&"hero_unlock_motion", moving)
	Portraits.set_grey(portrait, 1.0)
	if line != null:
		line.modulate.a = 0.0
	Ui.Motion.Transition.run(card, &"_hero_unlock", UNLOCK_SECONDS if moving else UNLOCK_SECONDS_REDUCED,
		func(t: float) -> void:
			Portraits.set_grey(portrait, 1.0 - t)
			if line != null:
				line.modulate.a = t
			if moving and Ui.Motion.has_movement():
				portrait.pivot_offset = portrait.size * 0.5
				portrait.scale = Vector2.ONE * (1.0 + 0.07 * sin(PI * t))
			else:
				portrait.scale = Vector2.ONE,
		Callable(), Tween.TRANS_SINE if moving else Tween.TRANS_LINEAR, Tween.EASE_IN_OUT)


## Moyennes par combattant de la troupe type de la faction du héros : un combattant de chaque type,
## hors terrain et équipement. Valeurs effectives du calcul de combat (army_stats), avec ou sans
## les passives du héros : affichage seulement, aucune règle n’en dépend.
static func troop_stats(id: String, led := true, level := 1) -> Dictionary:
	var faction: String = Catalog.HEROES[id]["faction"]
	var army := {}
	for unit_id: String in Catalog.UNITS:
		if Catalog.UNITS[unit_id]["faction"] == faction:
			army[unit_id] = 1
	var groups := Stats.effective_army(army, {"hero": id, "hero_level": level} if led else {})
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


## Progression d’un héros formé : insigne de rang, niveau, barre d’XP, renfort de la passive et de
## l’active, puis l’étude à l’Académie (en cours, avec ses échéances, ou ce qu’elle apporte).
func _progression(content: VBoxContainer, id: String) -> void:
	var progress := progress_of(id)
	if progress.is_empty():
		return
	var first_name := String(Catalog.HEROES[id]["name"]).get_slice(" ", 0)
	var level := int(progress["level"])
	var rank := int(progress["rank"])
	var block := Ui.panel(Ui.box(Fiche.PAPER, Color("#c9a55e"), 7, 12, 9))
	block.name = "Progression"
	content.add_child(block)
	var lines := Ui.stack(5)
	block.add_child(lines)
	var top := Ui.row(10)
	lines.add_child(top)
	var badge := rank_badge(rank, 40.0)
	top.add_child(badge)
	var heading := Ui.stack(0)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(heading)
	var title := Fiche.words("Niveau %d" % level + (" · Rang %s" % Progress.rank_name(rank) if rank > 0 else ""), "section")
	title.name = "Niveau"
	heading.add_child(title)
	var milestone := "Niveau maximal · rang IV"
	if level < Progress.MAX_LEVEL:
		var next_rank := mini(rank + 1, Progress.MAX_RANK)
		milestone = "Rang %s au niveau %d" % [Progress.rank_name(next_rank), next_rank * Progress.RANK_EVERY]
	heading.add_child(Fiche.words(milestone, "caption", Fiche.SECONDARY))
	var experience := "%d XP · niveau maximal" % progress["xp"] if level >= Progress.MAX_LEVEL \
		else "%d / %d XP vers le niveau %d" % [progress["into"], progress["needed"], level + 1]
	var bar := xp_bar(progress["ratio"], experience)
	bar.custom_minimum_size.y = 8
	lines.add_child(bar)
	var count := Fiche.words(experience, "caption", Fiche.INK)
	count.name = "Experience"
	lines.add_child(count)
	var passive := roundi(100.0 * (Progress.passive_factor(level) - 1.0))
	var active := roundi(100.0 * (Progress.active_factor(level) - 1.0))
	var effects := Fiche.words("Passive +%d %% (troupes de prédilection +%d %%) · active +%d %% par rapport au niveau 1." % [
		passive, roundi(100.0 * (Progress.passive_factor(level, true) - 1.0)), active] if level > 1
		else "Chaque niveau renforce un peu sa passive et son active ; chaque rang, tous les cinq niveaux, davantage.",
		"caption", Fiche.GREEN if level > 1 else Fiche.SECONDARY)
	effects.name = "Renfort"
	lines.add_child(effects)
	var study := ""
	if progress["studying"]:
		study = "À l’étude à l’Académie : %s ne mène aucune troupe." % first_name
		if progress.has("level_at"):
			var level_in := Format.duration(maxi(0, int(progress["level_at"]) - int(progress["now"])))
			var rank_in := Format.duration(maxi(0, int(progress["rank_at"]) - int(progress["now"])))
			var next_rank := Progress.rank_name(progress["next_rank"])
			if int(progress["rank_at"]) == int(progress["level_at"]):
				study += " Niveau %d et rang %s dans %s." % [level + 1, next_rank, level_in]
			else:
				study += " Niveau %d dans %s, rang %s dans %s." % [level + 1, level_in, next_rank, rank_in]
	elif level < Progress.MAX_LEVEL:
		study = "Gagne de l’expérience en menant des batailles, même perdues : aucune défaite ne lui coûte rien." \
			+ (" Au repos, l’étude à l’Académie le fait progresser, très lentement." if not progress.get("selected", false) else "")
	if not study.is_empty():
		var note := Fiche.words(study, "caption", Fiche.SECONDARY)
		note.name = "Etude"
		lines.add_child(note)


## Ligne de tête de la fiche : Attaque et Défense en gros chiffres, les autres statistiques en petit.
func _headline(content: VBoxContainer, id: String) -> void:
	var led := troop_stats(id, true, int(progress_of(id).get("level", 1)))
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


## Troupes de prédilection : « Brille avec : … », puis l’apport mesuré au combat
## sur une troupe type de 20 gardes et, s’il diffère, sur sa troupe de prédilection.
func _worth(content: VBoxContainer, id: String) -> void:
	var first_name := String(Catalog.HEROES[id]["name"]).get_slice(" ", 0)
	var block := Ui.stack(3)
	block.name = "ApportHeros"
	content.add_child(block)
	var shines := Fiche.words("Brille avec : %s" % favored_summary(id))
	shines.name = "BrilleAvec"
	block.add_child(shines)
	var troops := ["garde"]
	var favorite := favorite_unit(id)
	if not favorite.is_empty() and favorite != "garde":
		troops.append(favorite)
	# Apport au niveau atteint (niveau 1 pour un héros pas encore formé), puis au niveau suivant.
	var progress := progress_of(id)
	var level := int(progress.get("level", 1))
	for unit: String in troops:
		var beaten := worth(id, unit, WORTH_TROOP, level)
		var line := Fiche.words("%d %s menés par %s battent jusqu’à %d %s, soit %s %% d’effectifs." % [
			WORTH_TROOP * ArmyUnits.COMPANY, _plural(unit), first_name, beaten * ArmyUnits.COMPANY, _plural(unit),
			_signed(worth_percent(beaten))], "caption", Fiche.GREEN)
		line.name = "Apport_" + unit
		block.add_child(line)
		if not progress.is_empty() and level < Progress.MAX_LEVEL:
			var next := worth(id, unit, WORTH_TROOP, level + 1)
			var ahead := Fiche.words("Au niveau %d : jusqu’à %d %s (%s %%)." % [level + 1, next * ArmyUnits.COMPANY, _plural(unit),
				_signed(worth_percent(next))], "caption", Fiche.SECONDARY)
			ahead.name = "ApportSuivant_" + unit
			block.add_child(ahead)


## Part d’effectifs en plus que représente l’apport mesuré par worth().
static func worth_percent(beaten: int, count := WORTH_TROOP) -> float:
	return roundf(100.0 * (beaten - count) / count)


## Plus grand effectif de la même troupe, sans héros, que WORTH_TROOP combattants menés par le héros
## au niveau donné battent en attaquant (moteur de combat, hors terrain et équipement).
static func worth(id: String, unit: String, count := WORTH_TROOP, level := 1) -> int:
	var key := "%s/%s/%d/%d" % [id, unit, count, level]
	if not _worth_cache.has(key):
		# La recherche part de l’égalité d’effectifs : quelques combats suffisent à l’ouverture de la fiche.
		var opponents := count
		var step := 1 if _led_wins(id, unit, count, count, level) else -1
		while opponents >= 1 and opponents <= 3 * count and _led_wins(id, unit, count, opponents, level) == (step > 0):
			opponents += step
		_worth_cache[key] = opponents - 1 if step > 0 else opponents
	return _worth_cache[key]


static func _led_wins(id: String, unit: String, count: int, opponents: int, level := 1) -> bool:
	var state := Battle.begin({"units": {unit: count}, "context": {"hero": id, "hero_level": level}},
		{"units": {unit: opponents}})
	Battle.advance(state, 24 * 3600)
	return state["winner"] == "attacker"


## Rôles et tags des passives conditionnelles, avec les unités qui en profitent.
static func favored_summary(id: String) -> String:
	var parts := PackedStringArray()
	for passive: Dictionary in Catalog.HEROES[id]["passives"]:
		var conditions: Dictionary = passive.get("conditions", {})
		if conditions.is_empty():
			continue
		var names := PackedStringArray()
		for unit_id: String in Catalog.UNITS:
			if _favors(conditions, unit_id):
				names.append(Catalog.UNITS[unit_id]["name"])
		parts.append("%s (%s)" % [_target_name(conditions), ", ".join(names)])
	return " · ".join(parts) if not parts.is_empty() else "toutes les troupes"


## Troupe de prédilection de la faction du héros, sinon de toute faction.
static func favorite_unit(id: String) -> String:
	var fallback := ""
	for passive: Dictionary in Catalog.HEROES[id]["passives"]:
		var conditions: Dictionary = passive.get("conditions", {})
		if conditions.is_empty():
			continue
		for unit_id: String in Catalog.UNITS:
			if _favors(conditions, unit_id):
				if Catalog.UNITS[unit_id]["faction"] == Catalog.HEROES[id]["faction"]:
					return unit_id
				if fallback.is_empty():
					fallback = unit_id
	return fallback


static func _favors(conditions: Dictionary, unit_id: String) -> bool:
	var unit: Dictionary = Catalog.UNITS[unit_id]
	for key: String in conditions:
		if key == "tag":
			if conditions[key] not in unit["tags"]:
				return false
		elif key == "unit":
			if conditions[key] != unit_id:
				return false
		elif unit.get(key) != conditions[key]:
			return false
	return true


static func _target_name(conditions: Dictionary) -> String:
	if conditions.is_empty():
		return "Toutes les troupes"
	return ROLES.get(conditions.get("role"), "Unités magiques" if conditions.get("tag") == "magique" else "Troupe")


static func _plural(unit: String) -> String:
	return PLURALS.get(unit, Catalog.UNITS[unit]["name"])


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
	# Héros grisé : illustration en niveaux de gris, cadenas et niveau requis ; stats et capacités
	# restent lisibles, en plus discret.
	var greyed := is_greyed(id)
	var muted: Array[Control] = []
	if greyed:
		banner.grey = 1.0
		companion.modulate = Color(0.78, 0.78, 0.78, 0.85)
		var lock := Ui.row(8)
		lock.name = "Verrou"
		content.add_child(lock)
		lock.add_child(_lock_icon(20.0))
		var condition := state_caption(id)
		if state_of(id) == "event":
			# Indice complet de l’exploit ou de la quête ; pas de formation pour ce héros.
			condition = "Rejoint l’Académie : " + str(event_of(id).get("hint", "un exploit."))
		elif state_of(id) == "lost":
			var quest := StoryQuests.spec(str(event_of(id).get("quest", "")))
			condition = "A quitté l’Académie au terme de la quête « %s » et ne la rejoindra plus dans cette partie." % \
				quest.get("title", "")
		var requirement := Fiche.words(condition, "section", Fiche.SECONDARY)
		requirement.name = "Condition"
		requirement.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lock.add_child(requirement)
		var advance := event_progress(id)
		if not advance.is_empty():
			var line := Fiche.words(advance, "body", Fiche.INK)
			line.name = "ProgressionExploit"
			content.add_child(line)
	_headline(content, id)
	muted.append(content.get_child(content.get_child_count() - 1))
	_progression(content, id)
	_worth(content, id)
	muted.append(content.get_child(content.get_child_count() - 1))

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
	muted.append(ability)
	ability.add_child(Fiche.words(active["name"], "section"))
	ability.add_child(Fiche.words(active["description"]))
	# Effet au niveau atteint (hero_progress.gd), arrondi pour la lecture.
	var level := int(progress_of(id).get("level", 1))
	var shown := Progress.scaled_effect(active["effect"], level).duplicate()
	for key: String in ["percent", "amount", "shield_bypass_percent"]:
		if shown.has(key):
			shown[key] = roundi(float(shown[key]))
	var effect := _active_effect(shown)
	if not effect.is_empty():
		var line := Fiche.words(effect)
		line.name = "EffetActif"
		ability.add_child(line)
	if level > 1:
		ability.add_child(Fiche.words("Renforcée au niveau %d." % level, "caption", Fiche.GREEN))
	var charge: Dictionary = active["recharge"]
	# Un tour dure de quelques secondes à quelques heures selon la taille des armées.
	var turns := float(charge["max"]) / float(charge["per_turn"])
	ability.add_child(Fiche.words("Recharge complète · %s tours" % _number(turns), "caption", tint))
	if charge["initial"] == charge["max"]:
		ability.add_child(Fiche.words("Jauge pleine au début du combat.", "caption", Fiche.SECONDARY))

	var passives := _section(content, "Passives")
	muted.append(passives)
	passives.add_child(Fiche.words("S’appliquent aux troupes de toutes les factions menées par le héros.", "caption", Fiche.SECONDARY))
	for passive in hero["passives"]:
		passives.add_child(Fiche.words(passive["name"], "section"))
		passives.add_child(Fiche.words(_passive_description(passive)))
	_show_army_example(content, id, faction)
	muted.append(content.get_child(content.get_child_count() - 1))

	var gear := _section(content, "Équipement")
	muted.append(gear)
	equipment.call(gear, id)
	if greyed:
		for block in muted:
			block.modulate.a = MUTED_ALPHA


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
	var share: Variant = effect.get("percent", 100)
	match effect["kind"]:
		"bonus_damage": return "La frappe suivante porte %s %% de l’attaque de la troupe en plus." % share
		"barrier": return "Absorbe des dégâts à hauteur de %s %% des PV de la troupe." % share
		"heal": return "Soigne %s %% des PV de la troupe : les plaies d’abord, puis des blessés reprennent le combat." % share
		"interrupt_retaliation":
			return "Annule la prochaine riposte adverse." if share >= 100 else "Retient %s %% de la prochaine riposte adverse." % share
		"piercing_strike": return "Ignore %s %% du bouclier adverse, et la frappe porte %s %% de l’attaque de la troupe en plus." % [
			effect["shield_bypass_percent"], share]
		"restore_morale": return "+%s points de moral pour la troupe, au-delà de 100 (jusqu’à +%s)." % [effect["amount"], 2 * int(effect["amount"])]
	return ""


func _passive_description(passive: Dictionary) -> String:
	var conditions: Dictionary = passive["conditions"]
	var target := _target_name(conditions)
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
	var led := Stats.effective_army(army, {"hero": id, "hero_level": int(progress_of(id).get("level", 1))})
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
