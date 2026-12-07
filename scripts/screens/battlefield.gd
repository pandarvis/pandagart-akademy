extends Control
## Une vignette de la bataille résolue par BattleEngine. Les figurines illustrent
## la composition de chaque rang ; les nombres indiquent les effectifs exacts.

const Catalog = preload("res://scripts/army_catalog.gd")
const Motion = preload("res://scripts/ui_motion.gd")
const Ui = preload("res://scripts/ui.gd")
const Format = preload("res://scripts/ui_format.gd")
const ROLES := ["attacker", "defender"]
const CANVAS := Vector2(360, 152)
const FIGURES := 6
const GROUND := """<svg xmlns="http://www.w3.org/2000/svg" width="360" height="152" viewBox="0 0 360 152">
<defs><linearGradient id="sky" x2="0.88" y2="1"><stop stop-color="#25354b"/><stop offset=".62" stop-color="#746079"/><stop offset="1" stop-color="#d39689"/></linearGradient>
<linearGradient id="earth" x2=".28" y2="1"><stop stop-color="#688580"/><stop offset="1" stop-color="#2e4e53"/></linearGradient></defs>
<path fill="url(#sky)" d="M0 0h360v152H0z"/><g transform="translate(-18 -4)"><circle cx="271" cy="33" r="13" fill="#eccfa8"/><path fill="#f3dcc3" d="M262 23q-12 16 7 22-20-4-7-22"/></g>
<g fill="#e1cfbe"><circle cx="107" cy="15" r=".7"/><circle cx="138" cy="24" r=".6"/><circle cx="193" cy="12" r=".8"/><circle cx="211" cy="28" r=".7"/><circle cx="289" cy="11" r=".6"/></g>
<path stroke="#bfa1a8" stroke-linecap="round" d="M214 25h23m-3 3h14m-165 9h33m-6 3h17m161-25h20" opacity=".65"/>
<path fill="#78768d" d="m0 65 38-20 23 7 43-25 34 22 17-11 38 22 40-28 15 9 23-8 43 23 25-16 21 6v34H0z"/>
<path fill="#9b8998" d="m72 44 32-17-12 15 5-2-8 9zm132 10 29-22-9 13-6 2-4 5z"/>
<path fill="#647386" d="m0 57 42-7 36 16 59-14 40 14 29-8 30 7 40-17 42 13 42-7v30H0z"/>
<path fill="#435e68" d="m0 58 44-12 42 19 39 5 38-8 29 6 36-8 15 3 49-18 29 10 39-12v40H0z"/>
%s
<path fill="url(#earth)" d="M0 74q35-16 87-3t97 5q70-11 99-6 56 6 77-11v93H0z"/>
<path fill="#526f70" d="m0 99 77-17 45 4-55 12-36 17H0zm280-18 80-13v13l-52 8z"/>
<path fill="#819389" d="m143 75 13-1 48 10-19 8-44 11-27 21H83l34-24 53-13 9-4z"/>
<path fill="#738980" d="m105 123 26-18 48-15 10-5-42-10 13-1 53 10-20 10-45 14-21 15z"/>
<g stroke="#445a59" stroke-width="1.5"><path d="M162 80v-8h4m38 12v-8h-4"/></g>
<g fill="#ffd091" stroke="#70594c" stroke-width=".7"><path d="m164 73 2-2 2 2-.7 3h-2.6z"/><path d="m198 77 2-2 2 2-.7 3h-2.6z"/></g>
<g fill="#86a399"><path d="m10 103 11-3-7 4zm39-20 8-2-4 3zm216 28 15-3-11 4zm61-21 12-3-8 4zm-113 11 8-2-5 3z"/></g>
<path fill="#243c43" d="m0 117 16-2 17 4 22-2 29 3 25-1 27 3 26-2 25 2 44-2 15 1 36-4 29 1 29-3 20 1v36H0z"/>
<path fill="#192d34" d="M0 126q65-7 134-1t226-2v29H0z"/></svg>"""
const FIR := '<path d="m0 0-5 12 3-1-6 12 5-2-6 9h18l-6-9 5 2-6-12 3 1z"/>'
const KEEP := '<g fill="#344952"><path d="M262 64V48h3v-6l4-7 4 7v6h4v-8l5-12 5 12v8h4v-4l4-7 4 7v19z"/><path d="m260 49 9-11 8 11zm15-9 7-14 7 14z" fill="#475461"/><path fill="#e1b079" d="M268 50h2v4h-2zm13-6h2v6h-2zm13 7h2v3h-2z"/></g>'

# Emblématiques à cette échelle : écu fendu, prisme, arc, bonnet militaire et bois lumineux.
const SOLDIER := """
<ellipse fill="#142d34" cx="21" cy="43" rx="13" ry="3" opacity=".7"/>
<path fill="#202f39" d="m13 28 9 1-3 12-7 2-2-2 4-4zm10 1h5l4 10 5 1-2 3-8-1z"/>
<path fill="$dark" d="m13 16 9-3 7 4 2 14-10 3-12-3z"/><path fill="$cloth" d="m15 17 7-2 4 3-4 11-13 1z"/>
<path fill="#dfb396" d="M20 6h9l2 7-4 4-6-2z"/><path fill="$steel" d="m16 11 1-6 6-4 6 2 3 7-7-1-5 4z"/>
<path fill="#e4d7b6" d="m17 6 6-4 4 1-7 4z"/><path fill="#a98473" d="m25 11 6-1-1 4-4 1z"/>
"""
const SHIELD := """<path stroke="#c3a475" stroke-width="2" d="m25 35 10-25"/><path fill="#e7e5cd" d="m33 12 5-8-1 10z"/>
<path fill="#d8ba83" d="m15 17 11 2-2 11-7 6-7-8v-8z"/><path fill="$dark" d="m16 20 8 1-2 8-5 4-5-6v-6z"/><path fill="$cloth" d="m16 20 2 1-1 12-5-6v-6z"/><path fill="#e9ce95" d="m18 22 2 3-3 3-1-3z"/>"""
const MAGE := """<path fill="$cloth" d="m11 24 11-4 8 13-5 5-17-2z"/><path fill="$dark" d="m21 19 4 3 5 11-5 5z"/>
<path stroke="#caa778" stroke-width="2" d="m29 39 4-28"/><path fill="#98d4d1" d="m29 9 5-7 4 7-5 6z"/><path fill="#ffdb8d" d="m34 2 4 7-5 6z"/><path fill="#d3a68e" d="m23 21 9 2 1 3-10-1z"/>"""
const BOW := '<path fill="none" stroke="#e1b780" stroke-width="2.1" d="M30 10q13 13 0 27"/><path fill="none" stroke="#e9d8b8" d="m30 10-4 14 4 13"/><path fill="#ddb998" d="m22 21 11 1 1 3-13 1z"/>'
const RIFLE := '<path stroke="#a57f61" stroke-width="4" d="m17 31 16-12"/><path stroke="#d4d9ce" stroke-width="2" d="m26 25 14-10"/><path fill="#e8bf9f" d="m22 21 8 1 1 3-9 1z"/>'
const CANNON := '<path fill="#58646b" d="m11 35 26-11 3 6-25 12z"/><path fill="#d2b88a" d="m34 24 6-3 3 8-6 2z"/><circle cx="23" cy="37" r="7" fill="#343a45" stroke="#bea47e" stroke-width="2"/><circle cx="23" cy="37" r="2" fill="#bea47e"/>'
const DEER := """<ellipse fill="#1e3537" cx="22" cy="43" rx="17" ry="3" opacity=".7"/>
<path fill="#563f4c" d="m6 22 19 1 5 7-5 8-1 6h-3l1-9-5-4-4 4-3 9H7l2-11-3-4z"/>
<path fill="#b68e82" d="m5 21 7-3 13 2 4-9 7-2 5 6-5 3-3-1-4 12-13 2-6-3-5-2z"/>
<path fill="#dec4a3" d="m25 20 4-9 6-1 5 5-7 2-4 12-8-1z"/>
<path fill="#825e68" d="m6 26 5 1 4 11-2 5h-3l1-6zm20-1 5 1 1 9 5 5-2 2-7-6z"/>
<path fill="none" stroke="#e3b276" stroke-width="2" stroke-linecap="round" d="m31 11-6-5-1-5m3 7-6-2-2-3m14 8 2-7 4-3m-4 4-2-3"/><g fill="#ffe4a0"><circle cx="24" cy="2" r="1.8"/><circle cx="19" cy="3" r="1.4"/><circle cx="39" cy="1.8" r="1.8"/><circle cx="35.5" cy="12.8" r="1.4"/></g>"""

static var _plates: Dictionary = {}
static var _pieces: Dictionary = {}
var rival_name := "Adversaires"
var _terrain := ""
var _ranks: Array = [[], []]
var _counts := PackedInt32Array([0, 0])
var _missing := PackedInt32Array([0, 0])
var _turns := PackedInt32Array()
var _events: Dictionary = {}
var _departed: Dictionary = {}
var _headline := ""
var _progress := 1.0


func _init() -> void:
	name = "ChampDeBataille"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	accessibility_name = "Champ de bataille"


func present(battle: Dictionary) -> void:
	var state: Dictionary = battle.get("state", {})
	if state.is_empty():
		return
	var turns := PackedInt32Array()
	var changed := false
	for side in ROLES.size():
		var force: Dictionary = state["forces"][ROLES[side]]
		turns.append(int(force["strikes"]))
		turns.append(int(force["hero_activations"]))
		var living := {}
		var total := 0
		var lost := 0
		for source: Dictionary in force["sources"].values():
			for unit: String in source["survivors"]:
				var number := int(source["survivors"][unit])
				living[unit] = int(living.get(unit, 0)) + number
				total += number
			for key in ["wounded", "dead"]:
				for number in source[key].values():
					lost += int(number)
		var rank := _representatives(living)
		if lost > _missing[side] and not _turns.is_empty():
			var departed: Array = _ranks[side].duplicate()
			for unit in rank:
				departed.erase(unit)
			if not departed.is_empty():
				_departed[side] = departed[0]
		changed = changed or rank != _ranks[side] or total != _counts[side] or lost != _missing[side]
		_ranks[side] = rank
		_counts[side] = total
		_missing[side] = lost
	_terrain = state.get("terrain", "")
	if turns != _turns:
		var first := _turns.is_empty()
		_events.clear()
		var journal: Array = battle.get("log", [])
		if not journal.is_empty():
			var latest: Dictionary = journal.back()
			var title_event := latest
			var title_weight := -1
			# Quand deux camps frappent ensemble, leurs compteurs avancent au même relevé.
			for side in ROLES.size():
				if first or (turns[2 * side] == _turns[2 * side] and turns[2 * side + 1] == _turns[2 * side + 1]):
					continue
				for index in range(journal.size() - 1, -1, -1):
					var event: Dictionary = journal[index]
					if event["role"] == ROLES[side]:
						_events[side] = event
						var weight := int(event["activated"]) * 4 + int(event["struck"]) * 2 + int(side == 0)
						if weight > title_weight:
							title_event = event
							title_weight = weight
						break
			var caster: String = state["forces"][title_event["role"]]["context"].get("hero", "")
			var active: Dictionary = Catalog.HEROES.get(caster, {}).get("active", {})
			_headline = active.get("name", "") if title_event["activated"] else ""
			if _headline.is_empty():
				_headline = "Frappe alliée" if title_event["role"] == "attacker" else "Frappe adverse"
			if int(title_event["losses"]) > 0:
				_headline += " · %s hors de combat" % Format.troops(int(title_event["losses"]))
			for side: int in _events:
				var hero: String = state["forces"][ROLES[side]]["context"].get("hero", "")
				var effect: Dictionary = Catalog.HEROES.get(hero, {}).get("active", {}).get("effect", {})
				# Le journal reste la propriété du moteur.
				_events[side] = _events[side].merged({"effect": effect})
		_turns = turns
		_progress = 1.0
		if not _events.is_empty() and Motion.has_movement() and not Motion.power_saving():
			_progress = 0.0
			Motion.Transition.run(self, &"_battle_contact", 0.64, func(t: float) -> void:
				_progress = t
				queue_redraw(), func() -> void: _departed.clear(), Tween.TRANS_LINEAR)
		else:
			_departed.clear()
		changed = true
	if changed:
		var descriptions := PackedStringArray()
		if not _headline.is_empty():
			descriptions.append(_headline)
		descriptions.append("Votre armée, " + _strength(0))
		descriptions.append("Adversaires, " + _strength(1))
		accessibility_description = ". ".join(descriptions)
		queue_redraw()


func _representatives(living: Dictionary) -> Array:
	var rank: Array = []
	for row in FIGURES:
		var previous_count := rank.size()
		for unit: String in living:
			if int(living[unit]) > row:
				rank.append(unit)
				if rank.size() == FIGURES:
					return rank
		if rank.size() == previous_count:
			break
	return rank


static func _raster(svg: String) -> ImageTexture:
	var image := Image.new()
	image.load_svg_from_string(svg, 2.0)
	return ImageTexture.create_from_image(image)


static func _landscape(terrain: String) -> Texture2D:
	if not _plates.has(terrain):
		var silhouette := ""
		for tree in [Vector3(0, 32, 1.55), Vector3(19, 53, .70), Vector3(48, 47, .83),
				Vector3(56, 59, .54), Vector3(83, 44, .9), Vector3(92, 48, .74), Vector3(102, 57, .51),
				Vector3(258, 49, .69), Vector3(266, 42, .94), Vector3(279, 54, .58),
				Vector3(313, 49, .85), Vector3(343, 35, 1.22), Vector3(357, 33, 1.30)]:
			silhouette += '<g fill="#354e58" transform="translate(%s %s) scale(%s)">%s</g>' % [tree.x, tree.y, tree.z, FIR]
		if terrain == "colline":
			silhouette += '<g transform="translate(-41 1)">%s</g>' % KEEP
		_plates[terrain] = _raster(GROUND % silhouette)
	return _plates[terrain]


static func _piece(unit: String, side: int) -> Texture2D:
	var key := "%s/%d" % [unit, side]
	if not _pieces.has(key):
		var drawing := SOLDIER
		match unit:
			"cerf_lanterne": drawing = DEER
			"arcaniste", "veille_vitrail": drawing += MAGE
			"eclaireur", "guide_du_relais": drawing += BOW
			"fusilier": drawing += RIFLE
			"artilleur": drawing += CANNON
			_: drawing += SHIELD
		drawing = drawing.replace("$cloth", "#90c7b9" if side == 0 else "#d79b8a")
		drawing = drawing.replace("$dark", "#3b686d" if side == 0 else "#794d56")
		drawing = drawing.replace("$steel", "#8eabad" if side == 0 else "#a5949e")
		_pieces[key] = _raster('<svg xmlns="http://www.w3.org/2000/svg" width="44" height="46">%s</svg>' % drawing)
	return _pieces[key]


func _draw() -> void:
	if size.x < 1 or size.y < 1:
		return
	var frame_scale := size / CANVAS
	var plate := _landscape(_terrain)
	# Cadrage en couverture : la lune et le relief conservent leurs proportions.
	var source_size := size / maxf(frame_scale.x, frame_scale.y) * 2.0
	var source := Rect2((plate.get_size() - source_size) * .5, source_size)
	draw_texture_rect_region(plate, Rect2(Vector2.ZERO, size), source)
	# Cadrage indépendant des soldats : même en déployant la fiche, aucune
	# figurine n’est étirée verticalement et les libellés restent à leur taille.
	var unit_scale := minf(frame_scale.x, frame_scale.y)
	var canvas_scale := Vector2.ONE * unit_scale
	var ground := Vector2((size.x - CANVAS.x * unit_scale) * .5, size.y * .72 - 110 * unit_scale)
	var figure_zoom := clampf(frame_scale.y / unit_scale, 1, 1.42)
	for side in ROLES.size():
		var direction := 1.0 if side == 0 else -1.0
		var lunge := 0.0
		if _progress < 1.0 and _departed.has(side):
			var recoil := clampf((_progress - .35) / .60, 0.0, 1.0)
			var fallen := Vector2(157 if side == 0 else 203, 108)
			fallen += Vector2(-direction * 11 * recoil, 4 * recoil)
			draw_set_transform(ground + fallen * canvas_scale, -direction * recoil * .75, canvas_scale * Vector2(direction, 1) * figure_zoom)
			draw_texture_rect(_piece(_departed[side], side), Rect2(-20, -40, 40, 40), false, Color(1, 1, 1, 1.0 - recoil))
		if _events.get(side, {}).get("struck", false) and _progress < 1.0:
			lunge = 31.0 * sin(PI * clampf((_progress - 0.05) / .86, 0.0, 1.0))
		for i: int in _ranks[side].size():
			# Deux rangs décalés en profondeur, avec l’avant-garde au centre.
			var column := floori(i / 2.0)
			var front := i % 2 == 0
			var x := 131.0 - 31.0 * column - (0.0 if front else 13.0) + lunge
			var feet := 103.0 if front else 115.0
			var height := (39.0 if front else 45.0) * figure_zoom
			var anchor := Vector2(x if side == 0 else CANVAS.x - x, feet)
			draw_set_transform(ground + anchor * canvas_scale, 0.0, canvas_scale * Vector2(direction, 1))
			draw_texture_rect(_piece(_ranks[side][i], side), Rect2(-height * .5, -height, height, height), false)
	draw_set_transform(ground, 0, canvas_scale)
	if _progress < 1.0:
		for side: int in _events:
			_draw_exchange(side, _events[side])
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	if not _headline.is_empty() and size.y > 112:
		var title_width := minf(size.x - 12, Ui.SERIF.get_string_size(_headline, HORIZONTAL_ALIGNMENT_CENTER, -1, 25).x + 38)
		var label_x := (size.x - title_width) * .5
		draw_rect(Rect2(label_x, 8, title_width, 32), Color("#20333bf4"))
		draw_line(Vector2(label_x + 5, 39), Vector2(label_x + title_width - 5, 39), Ui.GOLD)
		draw_string(Ui.SERIF, Vector2(label_x, 32), _headline, HORIZONTAL_ALIGNMENT_CENTER, title_width, 25, Ui.GOLD)
	if size.y < 64:
		return
	var show_camps := size.y > 174
	var band_height := 47 if show_camps else 27
	draw_rect(Rect2(0, size.y - band_height, size.x, band_height), Color("#1b3035f0"))
	for side in ROLES.size():
		var width := size.x * .5
		if show_camps:
			draw_string(Ui.SANS, Vector2(width * side, size.y - 27), "Votre armée" if side == 0 else rival_name,
				HORIZONTAL_ALIGNMENT_CENTER, width, 14, Ui.TEXT)
		draw_string(Ui.SANS, Vector2(width * side, size.y - 9), _strength(side), HORIZONTAL_ALIGNMENT_CENTER,
			width, 16, Ui.MOSS if side == 0 else Ui.ALERT)


func _strength(side: int) -> String:
	var caption := "%s debout" % Format.troops(_counts[side])
	if _missing[side] > 0:
		caption += " · %s perte%s" % [Format.troops(_missing[side]), "s" if _missing[side] > 1 else ""]
	return caption


func _draw_exchange(side: int, event: Dictionary) -> void:
	var direction := 1.0 if side == 0 else -1.0
	var origin := Vector2(143 if side == 0 else 217, 83)
	var target := Vector2(221 if side == 0 else 139, 82)
	var phase := clampf((_progress - .10) / .48, 0.0, 1.0)
	var impact := sin(PI * clampf((_progress - .40) / .58, 0.0, 1.0))
	var special := bool(event["activated"])
	var tint := Color("#ffd298") if special else Color("#e6ebe2")
	var targets_enemy: bool = event["effect"].get("target") == "enemy"
	if special and not targets_enemy:
		draw_arc(origin, 10.0 + phase * 14, -PI, PI, 24, Color(Ui.MOSS, sin(PI * _progress)), 3, true)
	if special and targets_enemy and not event["struck"]:
		# Un pouvoir peut être armé lors d’une frappe adverse avant le coup de sa troupe.
		var crest := sin(PI * _progress)
		var center := origin + Vector2(0, -6)
		for i in 3:
			var root := center + Vector2((i - 1) * 7, 0)
			var height := (40.0 if i == 1 else 30.0) * crest
			draw_colored_polygon(PackedVector2Array([root + Vector2(-5, 0), root + Vector2(direction * 17, -height),
				root + Vector2(6, -7)]), Color("#f0a55c", crest))
			draw_line(root, root + Vector2(direction * 11, -height * .65), Color(tint, crest), 3, true)
	if event["struck"] and phase > 0 and phase < 1:
		var tip := origin.lerp(target, phase)
		var arcane := special and targets_enemy
		tip.y -= sin(phase * PI) * (15.0 if arcane else 6.0)
		var tail := tip - Vector2(direction * (24 if arcane else 13), -5)
		draw_line(tail, tip, tint, 5 if arcane else 2, true)
		if arcane:
			var back := Vector2(-direction, 0)
			draw_colored_polygon(PackedVector2Array([tip, tip + back * 33 + Vector2(0,-12), tip + back * 17,
				tip + back * 42 + Vector2(0,4), tip + back * 12 + Vector2(0,6)]), Color("#f7a256"))
			draw_circle(tip, 5.5, Color("#ffeac0"), true, -1, true)
	if impact > 0 and event["struck"]:
		if special and targets_enemy:
			draw_arc(target, 7 + impact * 20, -PI * .85, PI * .8, 24, Color("#ffb666", impact), 3, true)
		for i in 6:
			var ray := Vector2.from_angle(0.3 + i * TAU / 6)
			draw_line(target + ray * 3, target + ray * (4 + 19 * impact), Color(tint, impact), 2.5, true)
		var losses := int(event["losses"])
		if losses > 0:
			var mark := "−%s" % Format.troops(losses)
			var label_width := Ui.SANS.get_string_size(mark, HORIZONTAL_ALIGNMENT_CENTER, -1, 21).x + 12
			var position := target + Vector2(13 * direction - label_width / 2, -22 - 7 * impact)
			draw_rect(Rect2(position - Vector2(0, 20), Vector2(label_width, 26)), Color("#26343bef"))
			draw_string(Ui.SANS, position, mark, HORIZONTAL_ALIGNMENT_CENTER, label_width, 21, Color("#ffe4bf"))
