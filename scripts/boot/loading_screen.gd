extends Control
## Démarrage — écran de chargement (scène principale, chargement.tscn), avant l’écran titre.
##
## Le portail-vitrail de l’écran titre, encore fermé, sous le sceau de la lanterne et le lettrage : le
## reflet doré traverse le lettrage à mesure que la préparation avance, et une barre de laiton suit la
## progression réelle, étape par étape, jusqu’à 100 % avant d’ouvrir l’écran titre.
##
## Tout est préparé avant d’entrer (scripts/boot/boot_preparation.gd garde le résultat) :
##   - scripts et scènes du titre et de la partie, chargés en tâche de fond (load_threaded_request) ;
##   - la sauvegarde, lue comme le fera la partie ;
##   - la cité du joueur construite et cuite à son niveau, dans les coulisses (sous cet écran) : lots en
##     attente, répétition de la fête (fête du passage d’âge, aurores, gerbes, lucioles), lots du plan et
##     distance moyenne, tour des saisons et de la météo (averse, neige, nuit d’été) ;
##   - le cadrage du survol de l’écran titre, qui se pose sur cette même cité (une seule cité construite) ;
##   - l’atlas de la carte (relief peint, programmes du paysage, des traits et des nuages) ;
##   - illustrations et portraits des héros, programme des vignettes ;
##   - polices de l’interface aux tailles en usage.
## Le travail lourd s’étale image par image ; seule la construction de la cité occupe une image entière. « Réduire les animations » : la barre suit la progression sans
## glissement, le reflet ne balaie pas et l’écran titre remplace celui-ci sans fondu.

signal finished

const Preparation = preload("res://scripts/boot/boot_preparation.gd")
const DisplaySettings = preload("res://scripts/display_settings.gd")
const Motion = preload("res://scripts/ui_motion.gd")
const SafeArea = preload("res://scripts/safe_area.gd")
const LEAF = preload("res://assets/titre/battant-vitrail.svg")
const SEAL = preload("res://assets/titre/sceau-lanterne.svg")
const WORDMARK = preload("res://assets/titre/lettrage.svg")
const PATINA = preload("res://assets/titre/patine.gdshader")
const GILT = preload("res://assets/titre/reflet.gdshader")
const SERIF = preload("res://assets/CormorantGaramond.ttf")
const SANS = preload("res://assets/InstrumentSans.ttf")
const BG := Color("#122025")
const GOLD := Color("#efd5a3")
const MUTED := Color("#c0d6ce")
const TITLE := "res://titre.tscn"
const GAME := "res://main.tscn"
## Le survol du titre tire toute la cité (city_stage.gd et ses modules) : premier chargé.
const CITY_SCRIPTS := "res://scripts/tutorial/title_flight.gd"
## Poids des étapes : leur part de la durée mesurée sur PC (banc tools/startup_bench.gd), pour que la
## barre avance d’un pas régulier.
const STEPS: Array[Dictionary] = [
	{"id": "scripts", "label": "Allumer les lanternes…", "weight": 26.0},
	{"id": "sauvegarde", "label": "Ouvrir le registre de l’Académie…", "weight": 1.0},
	{"id": "cite", "label": "Réveiller la vallée…", "weight": 46.0},
	{"id": "cuisson", "label": "Cuire les pierres de la cité…", "weight": 8.0},
	{"id": "saisons", "label": "Accorder les saisons et le ciel…", "weight": 2.0},
	{"id": "survol", "label": "Tracer le survol de la vallée…", "weight": 2.0},
	{"id": "partie", "label": "Préparer les salles de l’Académie…", "weight": 3.0},
	{"id": "carte", "label": "Déplier la carte des territoires…", "weight": 4.0},
	{"id": "heros", "label": "Rassembler les héros…", "weight": 3.0},
	{"id": "polices", "label": "Encrer les grimoires…", "weight": 4.0},
	{"id": "portes", "label": "Ouvrir les portes…", "weight": 1.0},
]
## Tour des saisons : averse d’automne, neige d’hiver, nuit d’été (lucioles), puis le temps réel.
const SEASONS: Array[Dictionary] = [
	{"weather": "pluie", "clock": {"year": 2026, "month": 10, "day": 14, "hour": 15, "minute": 10, "second": 0}},
	{"weather": "neige", "clock": {"year": 2026, "month": 1, "day": 9, "hour": 11, "minute": 30, "second": 0}},
	{"weather": "clair", "clock": {"year": 2026, "month": 7, "day": 12, "hour": 22, "minute": 40, "second": 0}},
]
## Largeurs de sol visitées par la caméra, comme un premier pincement : de la rue au plan (lots
## assemblés), puis retour par la distance moyenne jusqu’à l’accueil.
const PLAN_WIDTH := 60.0
const ZOOM_SWEEP := [11.0, 14.0, 16.5, 19.0, 22.0, 25.0, 30.0, 40.0]
const GLYPHS := "AÀÂBCÇDEÉÈÊËFGHIÎÏJKLMNOÔŒPQRSTUÙÛÜVWXYZ aàâæbcçdeéèêëfghiîïjklmnoôœpqrstuùûüvwxyz 0123456789 .,;:!?«»’'\"()[]-–—…%+−×/·•→↑↓★✓ "
const FONT_SIZES := [12, 13, 14, 15, 16, 17, 18, 20, 22, 24, 27, 30]
## Images au plus pour chaque attente de préparation (sécurité : la barre ne reste jamais bloquée).
const MAX_WAIT_FRAMES := 240
## Budget de cuisson de la cité par image de chargement (µs) : la barre reste animée vers 20 i/s.
const BUILD_BUDGET_USEC := 40_000

var save_folder := "user://"
var news_settings_path := ""
## Mode de lancement (scripts/valley_link.gd) ; vide : détecté ici. En vallée, l’ancienne partie solo de
## l’appareil n’est jamais relue : aucune cité n’est préparée, la vraie arrive du serveur.
var launch_mode: Dictionary = {}
## Scène ouverte à la fin (l’écran titre) ; vide : rester ici (tests).
var next_scene := TITLE
var _veil: CanvasLayer
var _frame: Control
var _bar: ProgressBar
var _caption: Label
var _percent: Label
var _gilt: ShaderMaterial
var _header: Control
var _target := 0.0
var _shown := 0.0
var _step := -1
var _step_fraction := 0.0
var _done_weight := 0.0
var _total_weight := 0.0
var _started_usec := 0
var _step_usec := 0
var _last_frame_usec := 0
var _worst_frame_ms := 0.0
var _frames := 0
var _steps_ms := {}
var _running := false
var _complete := false
var _world: RefCounted
var _store: RefCounted
var _skip_title := false
var _threaded: Array[String] = []
var _headless := DisplayServer.get_name() == "headless"
var _reveal := -1.0


func _ready() -> void:
	if "--serve" in OS.get_cmdline_user_args():
		_leave.call_deferred()
		return
	DisplaySettings.restore(DisplaySettings.path_in(save_folder))
	for step: Dictionary in STEPS:
		_total_weight += float(step["weight"])
	_build_view()
	_started_usec = Time.get_ticks_usec()
	_last_frame_usec = _started_usec
	_run.call_deferred()


## Progression affichée (0 à 1), celle que la barre montre.
func progress() -> float:
	return _shown


## Progression réelle (0 à 1) : étapes terminées et avancée de l’étape en cours.
func target_progress() -> float:
	return _target


func current_step() -> String:
	return STEPS[_step]["id"] if _step >= 0 and _step < STEPS.size() else ""


func is_complete() -> bool:
	return _complete


func _moving() -> bool:
	return Motion.has_movement() and not Motion.power_saving()


# --- Vue ------------------------------------------------------------------------------------------

func _build_view() -> void:
	# Le voile vit dans sa propre couche : il reste au-dessus des coulisses pendant la préparation,
	# puis passe sous la racine le temps de s’effacer sur l’écran titre.
	_veil = CanvasLayer.new()
	_veil.name = "VoileChargement"
	_veil.layer = 64
	add_child(_veil)
	_frame = Control.new()
	_frame.name = "EcranChargement"
	_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	_veil.add_child(_frame)
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = BG
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var portal := Portal.new()
	portal.name = "PortailFerme"
	_frame.add_child(portal)
	portal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	var film := ShaderMaterial.new()
	film.shader = PATINA
	shade.material = film
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_header = Control.new()
	_header.name = "LettrageChargement"
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(_header)
	var seal := TextureRect.new()
	seal.texture = SEAL
	seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header.add_child(seal)
	seal.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	seal.offset_bottom = 76
	var logo := TextureRect.new()
	logo.texture = WORDMARK
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.accessibility_name = "Pandagart Akademy"
	_gilt = ShaderMaterial.new()
	_gilt.shader = GILT
	logo.material = _gilt
	_header.add_child(logo)
	logo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	logo.offset_top = 76.0
	_caption = Label.new()
	_caption.name = "EtapeChargement"
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.add_theme_font_override("font", SERIF)
	_caption.add_theme_font_size_override("font_size", 21)
	_caption.add_theme_color_override("font_color", GOLD)
	_caption.add_theme_color_override("font_shadow_color", Color("#05101499"))
	_caption.add_theme_constant_override("shadow_offset_y", 1)
	_caption.text = STEPS[0]["label"]
	_frame.add_child(_caption)
	_bar = ProgressBar.new()
	_bar.name = "BarreChargement"
	_bar.show_percentage = false
	_bar.min_value = 0.0
	_bar.max_value = 100.0
	_bar.step = 0.0
	_bar.accessibility_name = "Chargement"
	var groove := StyleBoxFlat.new()
	groove.bg_color = Color("#0b181d")
	groove.border_color = Color("#8a6a40")
	groove.set_border_width_all(1)
	groove.set_corner_radius_all(6)
	groove.shadow_color = Color("#05101480")
	groove.shadow_size = 4
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#d9b46c")
	fill.border_color = Color("#fff0b0")
	fill.border_width_top = 1
	fill.set_corner_radius_all(6)
	fill.set_expand_margin_all(-2)
	_bar.add_theme_stylebox_override("background", groove)
	_bar.add_theme_stylebox_override("fill", fill)
	_frame.add_child(_bar)
	_percent = Label.new()
	_percent.name = "PourcentageChargement"
	_percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_percent.add_theme_font_override("font", SANS)
	_percent.add_theme_font_size_override("font_size", 13)
	_percent.add_theme_color_override("font_color", MUTED)
	_percent.text = "0 %"
	_frame.add_child(_percent)
	_frame.resized.connect(_place)
	_place()
	_show_progress()


func _place() -> void:
	var insets := SafeArea.viewport_margins(get_viewport()) if is_inside_tree() else Vector4i.ZERO
	var safe_area := SafeArea.bounds(_frame.size, insets)
	var width := minf(395.0, safe_area.size.x * 0.93)
	_header.size = Vector2(width, 76.0 + width * 0.335)
	_header.position = Vector2(safe_area.get_center().x - width * 0.5, safe_area.position.y + safe_area.size.y * 0.038)
	var bar_width := minf(276.0, safe_area.size.x - 64.0)
	var base := safe_area.end.y - maxf(96.0, safe_area.size.y * 0.15)
	_bar.size = Vector2(bar_width, 12.0)
	_bar.position = Vector2(safe_area.get_center().x - bar_width * 0.5, base)
	_caption.size = Vector2(safe_area.size.x - 32.0, 30.0)
	_caption.position = Vector2(safe_area.position.x + 16.0, base - 40.0)
	_percent.size = Vector2(bar_width, 20.0)
	_percent.position = Vector2(_bar.position.x, base + 20.0)


func _process(delta: float) -> void:
	if _veil == null:
		return
	var now := Time.get_ticks_usec()
	if _running:
		var frame_ms := (now - _last_frame_usec) / 1000.0
		_worst_frame_ms = maxf(_worst_frame_ms, frame_ms)
		_frames += 1
	_last_frame_usec = now
	if _moving():
		# La barre rattrape la progression réelle sans jamais la dépasser, ni s’arrêter avant elle.
		var gap := _target - _shown
		_shown = minf(_target, _shown + maxf(gap * minf(1.0, delta * 7.0), delta * 0.35))
	else:
		_shown = _target
	_show_progress()


func _show_progress() -> void:
	if _bar == null:
		return
	_bar.value = _shown * 100.0
	_percent.text = "%d %%" % floori(_shown * 100.0 + 0.0001)
	# Le reflet doré traverse le lettrage avec la préparation (pose fixe en mouvement réduit). Sans
	# pilote graphique (tests), il n’y a rien à dessiner.
	var reveal := _shown if _moving() else 1.0
	if not _headless and not is_equal_approx(reveal, _reveal):
		_reveal = reveal
		_gilt.set_shader_parameter("reveal", reveal)


func _set_fraction(fraction: float) -> void:
	_step_fraction = clampf(maxf(_step_fraction, fraction), 0.0, 1.0)
	var weight := float(STEPS[_step]["weight"]) if _step >= 0 and _step < STEPS.size() else 0.0
	_target = clampf((_done_weight + weight * _step_fraction) / _total_weight, _target, 1.0)


func _begin(id: String) -> void:
	_close_step()
	for index in STEPS.size():
		if STEPS[index]["id"] == id:
			_step = index
	_step_fraction = 0.0
	_step_usec = Time.get_ticks_usec()
	_caption.text = STEPS[_step]["label"]
	_set_fraction(0.0)


func _close_step() -> void:
	if _step < 0 or _step >= STEPS.size():
		return
	_steps_ms[STEPS[_step]["id"]] = snappedf((Time.get_ticks_usec() - _step_usec) / 1000.0, 0.1)
	_done_weight += float(STEPS[_step]["weight"])
	_step_fraction = 0.0
	_target = clampf(_done_weight / _total_weight, _target, 1.0)


func _next_frame() -> void:
	await get_tree().process_frame


# --- Préparation ----------------------------------------------------------------------------------

func _run() -> void:
	_running = true
	Preparation.last_report = {}
	var tree := get_tree()
	var holder := Preparation.coulisses(tree)
	holder.show()
	holder.process_mode = Node.PROCESS_MODE_INHERIT
	# Le voile au-dessus de tout, les coulisses dessous : elles se rendent sans se montrer.
	_begin("scripts")
	_request(CITY_SCRIPTS)
	for font: Font in [SERIF, SANS]:
		Preparation.keep(font)
	await _collect(CITY_SCRIPTS)
	# Les deux scènes restantes se chargent en tâche de fond pendant que la cité se construit.
	_request(TITLE)
	_request(GAME)
	_begin("sauvegarde")
	_read_save()
	await _next_frame()
	_begin("cite")
	await _next_frame()
	var stage := _prepare_city(holder)
	_set_fraction(0.35)
	await _lay_city(stage)
	_begin("cuisson")
	await _bake_city(stage)
	_begin("saisons")
	await _tour_seasons(stage)
	_begin("survol")
	await _rehearse_flight(stage)
	_begin("partie")
	await _collect(TITLE, 0.25)
	await _collect(GAME, 1.0)
	_begin("carte")
	await _warm_atlas(holder)
	_begin("heros")
	await _warm_heroes(holder)
	_begin("polices")
	await _warm_fonts(holder)
	_begin("portes")
	if is_instance_valid(stage):
		stage.reset_camera()
	Preparation.park()
	_set_fraction(1.0)
	_close_step()
	_target = 1.0
	_running = false
	var total_ms := (Time.get_ticks_usec() - _started_usec) / 1000.0
	Preparation.last_report = {"total_ms": snappedf(total_ms, 0.1), "steps": _steps_ms.duplicate(),
		"worst_frame_ms": snappedf(_worst_frame_ms, 0.1), "frames": _frames, "warmups": Preparation.warmups,
		"city_prepared": Preparation.has_city_stage(),
		"new_city": _store != null and bool(_store.get("new_city"))}
	print("Chargement : %.0f ms · pire image %.1f ms · %s" % [total_ms, _worst_frame_ms, JSON.stringify(_steps_ms)])
	# La barre atteint 100 % à l’écran avant de passer la main.
	while _shown < 1.0:
		await _next_frame()
	_complete = true
	finished.emit()
	if not next_scene.is_empty():
		_leave()


func _request(path: String) -> void:
	if ResourceLoader.has_cached(path):
		return
	if ResourceLoader.load_threaded_request(path, "", false) == OK:
		_threaded.append(path)


## Attend une ressource demandée en tâche de fond, en suivant sa progression ; la garde ensuite.
func _collect(path: String, share := 1.0) -> Resource:
	var start := _step_fraction
	var progress := []
	while _threaded.has(path):
		var status := ResourceLoader.load_threaded_get_status(path, progress)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_set_fraction(start + (share - start) * (float(progress[0]) if not progress.is_empty() else 0.0))
			await _next_frame()
			continue
		break
	var resource: Resource = null
	if _threaded.has(path):
		_threaded.erase(path)
		resource = ResourceLoader.load_threaded_get(path)
	if resource == null:
		resource = load(path)
	Preparation.keep(resource)
	_set_fraction(share)
	return resource


func _read_save() -> void:
	var City = load("res://scripts/city_demo.gd")
	var Store = load("res://scripts/world_store.gd")
	var wall := int(Time.get_unix_time_from_system())
	var Link = load("res://scripts/valley_link.gd")
	var demo: bool = City.requested()
	if launch_mode.is_empty():
		launch_mode = {"kind": Link.SOLO, "link": {}} if demo or OS.has_feature("web") else Link.detect(save_folder)
	if demo:
		_world = City.create_world(wall)
	elif launch_mode.get("kind", Link.SOLO) == Link.SOLO:
		_store = Store.new(save_folder)
		_world = _store.load_world(wall)
		if _store.new_city or _store.read_only:
			_world = City.create_world(wall)
	else:
		_world = City.create_world(wall)
	# Le mode de démonstration explicite mène directement à la partie.
	_skip_title = demo
	_set_fraction(1.0)


## La cité du joueur, à son niveau, comme la partie la montera (scripts/screens/city_screen.gd).
func _prepare_city(holder: Control) -> Control:
	if _world == null or not Preparation.begin_warmup():
		return null
	var CityStage = load("res://scripts/city_stage.gd")
	var Demo = load("res://scripts/city_demo.gd")
	var stage: Control = CityStage.new()
	stage.name = "CitePreparee"
	stage.progressive_build = true
	if _store != null and not _store.new_city and not _store.read_only:
		stage.climate.remember_city(save_folder, _world.founded_at)
	elif Demo.requested():
		stage.home_center = Demo.CAMERA_CENTER
		stage.home_zoom = Demo.CAMERA_ZOOM
		stage.zoom_limit = Demo.CAMERA_ZOOM_LIMIT
	stage.populate(_world)
	holder.add_child(stage)
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.reset_camera()
	Preparation.offer_city_stage(stage, save_folder)
	return stage


## Réseau et quartiers de la première pose, case par case, sous un budget par image : la barre avance
## pendant la cuisson au lieu de s’arrêter sur une seule longue image.
func _lay_city(stage: Control) -> void:
	await _next_frame()
	if not is_instance_valid(stage):
		_set_fraction(1.0)
		return
	var total: int = maxi(1, stage.pending_builds())
	var frames := 0
	while stage.pending_builds() > 0 and frames < MAX_WAIT_FRAMES * 4:
		stage.advance_builds(BUILD_BUDGET_USEC)
		_set_fraction(0.35 + 0.65 * (1.0 - float(stage.pending_builds()) / total))
		await _next_frame()
		frames += 1
	stage.flush_builds()
	stage.progressive_build = false
	_set_fraction(1.0)


## Lots en attente, répétition de la fête, puis les lots du plan et la distance moyenne.
func _bake_city(stage: Control) -> void:
	if not is_instance_valid(stage):
		_set_fraction(1.0)
		return
	var waited := 0
	var pending: int = maxi(1, stage.pending_builds())
	while waited < MAX_WAIT_FRAMES and (stage.pending_builds() > 0 or _rehearsing(stage)):
		_set_fraction(0.5 * (1.0 - float(stage.pending_builds()) / pending) if stage.pending_builds() > 0 else 0.5)
		await _next_frame()
		waited += 1
	_set_fraction(0.5)
	# Un pincement de la rue au plan, une image par distance (ombres, variantes réduites, lointains),
	# puis les lots du plan assemblés par matériau, et le retour vers la rue.
	var Visibility = load("res://scripts/city_visibility.gd")
	var center: Vector3 = stage.camera_offset()
	for width: float in ZOOM_SWEEP:
		stage.set_camera_view(center, stage.zoom_for_width(width))
		await _next_frame()
	stage.set_camera_view(center, stage.zoom_for_width(PLAN_WIDTH))
	await _next_frame()
	waited = 0
	var visibility: RefCounted = stage.visibility()
	while waited < MAX_WAIT_FRAMES and visibility != null and stage.visible_width() >= Visibility.MAP_IN \
			and (visibility.map_pending() or not visibility.map_ready):
		_set_fraction(0.5 + 0.03 * minf(waited, 10))
		await _next_frame()
		waited += 1
	await _next_frame()
	_set_fraction(0.85)
	for index in range(ZOOM_SWEEP.size() - 1, -1, -1):
		stage.set_camera_view(center, stage.zoom_for_width(ZOOM_SWEEP[index]))
		await _next_frame()
	stage.reset_camera()
	await _next_frame()
	_set_fraction(1.0)


static func _rehearsing(stage: Control) -> bool:
	return bool(stage.festival_warmup) and DisplayServer.get_name() != "headless" \
		and stage.festival != null and stage.festival.rehearsal_pending()


## Averse, neige et nuit d’été une image chacune (parapluies, bonnets, lucioles, voile de pluie), puis
## retour au temps réel ; la palette est posée sans fondu.
func _tour_seasons(stage: Control) -> void:
	if not is_instance_valid(stage) or not Preparation.begin_warmup():
		_set_fraction(1.0)
		return
	var climate: RefCounted = stage.climate
	var clock: Callable = climate.local_clock
	var weather: String = climate.weather_override
	var index := 0
	for season: Dictionary in SEASONS:
		var civil: Dictionary = season["clock"]
		climate.local_clock = func() -> Dictionary: return civil
		climate.weather_override = season["weather"]
		climate.next_read = 0
		stage._sync_palette(true)
		await _next_frame()
		await _next_frame()
		index += 1
		_set_fraction(float(index) / (SEASONS.size() + 1))
	climate.local_clock = clock
	climate.weather_override = weather
	climate.next_read = 0
	stage._sync_palette(true)
	await _next_frame()
	_set_fraction(1.0)


## Le survol de l’écran titre se pose sur cette même cité (title_flight.gd · Director) : son cadrage en
## perspective, des lointains au parvis, est rendu ici quelques images, puis la cité reprend l’accueil.
func _rehearse_flight(stage: Control) -> void:
	if _skip_title or not is_instance_valid(stage) or not Preparation.begin_warmup():
		_set_fraction(1.0)
		return
	var Flight = load(CITY_SCRIPTS)
	var director: Node = Flight.Director.new(stage)
	stage.add_child(director)
	for at: float in [0.0, Flight.ORBIT_PERIOD * 0.25, Flight.ORBIT_PERIOD * 0.75]:
		director.elapsed = at
		stage._place_camera()
		await _next_frame()
		await _next_frame()
		_set_fraction(0.3 + at / Flight.ORBIT_PERIOD * 0.6)
	director.release()
	director.queue_free()
	await _next_frame()
	_set_fraction(1.0)


## L’atlas de la carte, monté comme map_screen.gd le monte, affiché deux images puis libéré : le relief
## peint reste en cache (atlas_topography.gd) et ses programmes restent compilés.
func _warm_atlas(holder: Control) -> void:
	if _world == null or not Preparation.begin_warmup():
		_set_fraction(1.0)
		return
	var Strategy = load("res://scripts/strategy.gd")
	var Territory = load("res://scripts/territory.gd")
	var HexAtlas = load("res://scripts/hex_atlas.gd")
	Strategy.ensure(_world)
	Territory.prepare(_world, _world.now)
	var atlas_state: Dictionary = Territory.map_state(_world)
	Territory.Map.use_map(atlas_state)
	_set_fraction(0.3)
	await _next_frame()
	var atlas: Control = HexAtlas.new()
	atlas.set_city_context(_world.building_level("academie"), _world.allegiance, {})
	atlas.sync(atlas_state, "1", "")
	holder.add_child(atlas)
	atlas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_set_fraction(0.7)
	await _next_frame()
	await _next_frame()
	await _next_frame()
	atlas.queue_free()
	_set_fraction(1.0)


## Illustrations et portraits, chargés en tâche de fond et gardés ; une vignette affichée une image
## compile le programme des cadres arrondis.
func _warm_heroes(holder: Control) -> void:
	if not Preparation.begin_warmup():
		_set_fraction(1.0)
		return
	var Catalog = load("res://scripts/army_catalog.gd")
	var Portraits = load("res://scripts/hero_portraits.gd")
	var paths: Array[String] = []
	for hero: String in Catalog.HEROES:
		for pattern: String in Portraits.PORTRAIT_PATHS:
			var portrait: String = pattern % hero
			if ResourceLoader.exists(portrait, "Texture2D"):
				paths.append(portrait)
				break
		var illustration: String = Portraits.ILLUSTRATION_PATH % hero
		if ResourceLoader.exists(illustration, "Texture2D"):
			paths.append(illustration)
	for path in paths:
		_request(path)
	var index := 0
	for path in paths:
		await _collect_quiet(path)
		index += 1
		_set_fraction(0.8 * index / maxf(1.0, paths.size()))
	var gallery := HBoxContainer.new()
	gallery.name = "VignettesPreparees"
	holder.add_child(gallery)
	for hero: String in Catalog.HEROES.keys().slice(0, 2):
		gallery.add_child(Portraits.icon(hero, 56))
		var picture = Portraits.illustration_for(hero)
		if picture != null:
			var full := TextureRect.new()
			full.texture = picture
			full.custom_minimum_size = Vector2(48, 72)
			full.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			gallery.add_child(full)
	await _next_frame()
	await _next_frame()
	gallery.queue_free()
	_set_fraction(1.0)


func _collect_quiet(path: String) -> void:
	var resource: Resource = null
	while _threaded.has(path) and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await _next_frame()
	if _threaded.has(path):
		_threaded.erase(path)
		resource = ResourceLoader.load_threaded_get(path)
	if resource == null:
		resource = load(path)
	Preparation.keep(resource)


## Glyphes des trois polices aux tailles en usage (titres de fiche compris), quelques tailles par image.
func _warm_fonts(holder: Control) -> void:
	if not Preparation.begin_warmup():
		_set_fraction(1.0)
		return
	var Fiche = load("res://scripts/ui_fiche.gd")
	var faces: Array = []
	for font: Font in [SANS, SERIF]:
		for font_size: int in FONT_SIZES:
			faces.append([font, font_size])
	for role: String in Fiche.ROLES:
		faces.append([Fiche.face(role), int(Fiche.ROLES[role][0])])
	var page := VBoxContainer.new()
	page.name = "GlyphesPrepares"
	holder.add_child(page)
	var index := 0
	for face: Array in faces:
		var line := Label.new()
		line.text = GLYPHS
		line.add_theme_font_override("font", face[0])
		line.add_theme_font_size_override("font_size", face[1])
		page.add_child(line)
		index += 1
		if index % 4 == 0:
			_set_fraction(float(index) / faces.size())
			await _next_frame()
	await _next_frame()
	page.queue_free()
	_set_fraction(1.0)


# --- Sortie ---------------------------------------------------------------------------------------

## Ouvre l’écran titre ; le voile s’efface par-dessus (sans fondu en mouvement réduit).
func _leave() -> void:
	var tree := get_tree()
	if next_scene.is_empty() or tree == null:
		return
	var packed: PackedScene = load(next_scene)
	if _veil == null:
		tree.change_scene_to_packed(packed)
		return
	remove_child(_veil)
	tree.root.add_child(_veil)
	tree.change_scene_to_packed(packed)
	var veil := _veil
	_veil = null
	if not _moving():
		veil.queue_free.call_deferred()
		return
	var fade := veil.create_tween()
	fade.tween_interval(0.08)
	fade.tween_property(_frame, "modulate:a", 0.0, 0.45).set_trans(Tween.TRANS_SINE)
	fade.tween_callback(veil.queue_free)


## Le portail de vitrail fermé, comme l’écran titre le montre avant de l’ouvrir (title_glass.gd).
class Portal extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var half_width := ceilf(size.x * 0.5)
		var leaf := Rect2(0, 0, half_width, size.y)
		draw_texture_rect(LEAF, leaf, false)
		draw_set_transform(Vector2(size.x, 0), 0.0, Vector2(-1.0, 1.0))
		draw_texture_rect(LEAF, leaf, false)
