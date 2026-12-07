extends CanvasLayer
## Ville v2 · lot 6 — banc de mesure intégré de la cité.
##
## Le banc pose sa propre cité de démonstration au rang V (aucune sauvegarde n’est lue ni modifiée), puis
## enchaîne cinq scénarios d’environ 4 s, chacun après une courte chauffe :
##   1. vue fixe au niveau V, à hauteur de rue (ombres actives) ;
##   2. glissement continu d’un doigt à travers le centre ;
##   3. pincement (zoom avant et arrière autour du parvis) ;
##   4. ouverture d’un anneau (Académie IV → V un soir d’été : passage d’âge, fête du Bourg et aurore,
##      modules préparés hors de l’image) ;
##   5. livraison d’un chantier (amélioration du Clos, échafaudage retiré, modèle au rang suivant).
## Les gestes passent par la même entrée que les doigts du joueur (_gui_input de la scène). Pour chaque
## scénario : moyenne, P50, P95 et pire image, temps CPU (process) et GPU (s’il est mesurable), appels de
## rendu réels et estimés, mémoire statique et vidéo. Le relevé est écrit dans user://perf/ (JSON et
## texte) et affiché à la fin. Il reprend aussi le relevé du démarrage de ce lancement (durée et étapes de
## l’écran de chargement, pire image des 30 premières secondes de jeu et de ses premiers gestes :
## scripts/boot/startup_watch.gd). Le même banc tourne sur iPhone (5 touchers sur la version, dans les
## écran Réglages, bouton ⚙) et sur PC (tools/city_bench.gd).

signal finished(report: Dictionary)

const City = preload("res://scripts/city_stage.gd")
const Demo = preload("res://scripts/city_demo.gd")
const World = preload("res://scripts/world.gd")
const Ui = preload("res://scripts/ui.gd")
const AppVersion = preload("res://scripts/app_version.gd")
const Preparation = preload("res://scripts/boot/boot_preparation.gd")
const StartupWatch = preload("res://scripts/boot/startup_watch.gd")
const FOLDER := "user://perf"
const START := 1_800_000_000
## Largeur de sol de la vue fixe et du glissement (navigation au niveau V, ombres actives).
const STREET_WIDTH := 16.0
const FIXED_CENTER := Vector3(0.0, 0.0, 8.0)
const SCENARIOS: Array[Dictionary] = [
	{"id": "fixe", "name": "Vue fixe au niveau V", "seconds": 4.0},
	{"id": "glissement", "name": "Glissement continu", "seconds": 4.0},
	{"id": "pincement", "name": "Pincement", "seconds": 4.0},
	{"id": "anneau", "name": "Ouverture d’un anneau (IV → V)", "seconds": 4.0},
	{"id": "livraison", "name": "Livraison d’un chantier", "seconds": 2.5},
]
const WARMUP := 0.8
const SLOW_FRAME := 33.4
const ESTIMATE_EVERY := 15
## Doigts simulés : index élevés pour ne jamais rencontrer un vrai doigt.
const FINGER_A := 40
const FINGER_B := 41
## Demi-écart des doigts du pincement (points) : de la rue (16 unités) au plan (≈ 55 unités).
const PINCH_WIDE := 190.0
const PINCH_NARROW := 55.0

## Un banc est en cours : la partie garde le moteur éveillé (pas de repos à 30 i/s).
static var running := false

## Multiplie la durée des scénarios (tests : 0,1).
var time_scale := 1.0
## Dossier des captures de fin de scénario (vide : aucune) ; seulement en mode graphique.
var capture_dir := ""
## Fermer le banc à la fin plutôt qu’afficher le relevé (outil PC).
var auto_close := false
## Rendu passe 2 : préparer la fête au chargement de chaque cité du banc (false : témoin sans chauffe).
var festival_warmup := true
## Rendu passe 2 : l’ouverture d’anneau se joue un soir d’été, fête, gerbes, aurore et lucioles comprises.
const FESTIVAL_EVENING := {"year": 2026, "month": 7, "day": 12, "hour": 22, "minute": 40, "second": 0}
var report: Dictionary = {}
var stage: City
var _host: Control
var _caption: Label
var _scenario := -1
var _elapsed := 0.0
var _warming := true
var _last_tick := 0
var _frames: Array[float] = []
var _cpu: Array[float] = []
var _gpu: Array[float] = []
var _draws: Array[float] = []
var _estimated: Array[float] = []
var _touch := {}
var _results: Array[Dictionary] = []
var _saved_low_power := false
var _headless := DisplayServer.get_name() == "headless"
var _spike_from := -1
var _delivered := false
var _first_tick := 0
var _profile_before := {}
var _last_profile := {}
var _slow: Array[Dictionary] = []
var _sync_ms := -1.0


## Lance le banc au-dessus de toute la partie (5 touchers sur la version).
static func launch(parent: Node) -> CanvasLayer:
	var bench: CanvasLayer = load("res://scripts/city_bench.gd").new()
	parent.add_child(bench)
	return bench


func _ready() -> void:
	layer = 120
	running = true
	_saved_low_power = OS.low_processor_usage_mode
	OS.low_processor_usage_mode = false
	_host = Control.new()
	_host.name = "BancVille"
	_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_host)
	var backdrop := ColorRect.new()
	backdrop.color = Color("#152038")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host.add_child(backdrop)
	_caption = Ui.label("Banc de mesure · préparation", 14, Ui.GOLD)
	_caption.position = Vector2(16, 56)
	_caption.z_index = 2
	_host.add_child(_caption)
	report = {"date": Time.get_datetime_string_from_system(false, true), "version": AppVersion.label(),
		"godot": Engine.get_version_info()["string"], "os": OS.get_name(), "model": OS.get_model_name(),
		"processor": OS.get_processor_name(), "adapter": RenderingServer.get_video_adapter_name(),
		"display": DisplayServer.get_name(), "size": [0, 0], "scenarios": [],
		"motion_state": Ui.Motion.motion_state(), "animations": Ui.Motion.motion_status(),
		"demarrage": Preparation.last_report.duplicate(true)}
	# Deux images pour afficher « préparation » avant la construction de la cité V.
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_build_stage(5)
	report["first_display_ms"] = float(stage.get_meta(&"bench_build_ms", 0.0))
	report["build_profile"] = stage.build_profile.duplicate()
	_first_tick = Time.get_ticks_usec()
	_next_scenario.call_deferred()


func _exit_tree() -> void:
	running = false
	OS.low_processor_usage_mode = _saved_low_power


## Cité de démonstration au rang demandé : rang V complet, ou rang IV sans les lots du dernier anneau.
func _build_stage(rank: int) -> void:
	if stage != null:
		_host.remove_child(stage)
		stage.free()
	var started := Time.get_ticks_usec()
	var demo := Demo.create_world(START)
	stage = City.new()
	stage.name = "CiteBanc"
	stage.festival_warmup = festival_warmup
	if rank < 5:
		stage.climate.local_clock = func() -> Dictionary: return FESTIVAL_EVENING
		stage.climate.weather_override = "clair"
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_rank(demo, rank)
	_host.add_child(stage)
	_host.move_child(stage, 1)
	stage.zoom_limit = Demo.CAMERA_ZOOM_LIMIT
	stage.set_camera_view(FIXED_CENTER, stage.zoom_for_width(STREET_WIDTH))
	stage.complete_age_transition()
	stage.set_meta(&"bench_build_ms", (Time.get_ticks_usec() - started) / 1000.0)
	stage.set_meta(&"bench_world", demo)
	_measure_viewports(true)


func _apply_rank(demo: World, rank: int) -> void:
	var levels := demo.levels.duplicate()
	levels["academie"] = rank
	var lots := demo.lots.duplicate()
	var access := {}
	for id: String in World.LOTS:
		if int(World.LOT_REQUIREMENTS[id]) > rank:
			lots[id] = ""
		access[id] = int(World.LOT_REQUIREMENTS[id]) <= rank or not String(lots.get(id, "")).is_empty()
	stage.lots = lots
	stage.levels = levels
	stage.lot_levels = demo.lot_levels.duplicate()
	stage.lot_requirements = World.LOT_REQUIREMENTS
	stage.lot_access = access
	stage.mages = demo.mages
	stage.population = demo.population
	stage.workers = demo.worker_assignments()
	if stage.is_node_ready():
		stage.synchronize()


func _measure_viewports(enabled: bool) -> void:
	for rid: RID in _viewport_rids():
		RenderingServer.viewport_set_measure_render_time(rid, enabled)


func _viewport_rids() -> Array[RID]:
	var rids: Array[RID] = [get_viewport().get_viewport_rid()]
	if stage != null and stage.render_viewport() != null:
		rids.append(stage.render_viewport().get_viewport_rid())
	return rids


func _next_scenario() -> void:
	if _scenario >= 0:
		_close_scenario()
	_scenario += 1
	if _scenario > 0:
		_first_tick = 0
	if _scenario >= SCENARIOS.size():
		_finish()
		return
	var scenario: Dictionary = SCENARIOS[_scenario]
	_caption.text = "Banc de mesure · %s (%d/%d)" % [scenario["name"], _scenario + 1, SCENARIOS.size()]
	_elapsed = 0.0
	_warming = true
	_frames.clear()
	_cpu.clear()
	_gpu.clear()
	_draws.clear()
	_estimated.clear()
	_slow.clear()
	_spike_from = -1
	_sync_ms = -1.0
	_delivered = false
	match scenario["id"]:
		"fixe":
			stage.set_camera_view(FIXED_CENTER, stage.zoom_for_width(STREET_WIDTH))
		"anneau":
			_build_stage(4)
		"livraison":
			_build_stage(5)
			stage.construction_due["clos"] = 0
			stage.synchronize()
			stage.complete_age_transition()
	_last_tick = Time.get_ticks_usec()


func _process(delta: float) -> void:
	if _scenario < 0 or _scenario >= SCENARIOS.size() or stage == null:
		return
	OS.low_processor_usage_mode = false
	var now := Time.get_ticks_usec()
	if _first_tick > 0:
		# Première image de la cité : compilation des shaders et envoi des maillages au GPU compris.
		report["first_frame_ms"] = (now - _first_tick) / 1000.0
		_first_tick = 0
	var frame_ms := (now - _last_tick) / 1000.0
	_last_tick = now
	var scenario: Dictionary = SCENARIOS[_scenario]
	_elapsed += delta
	if _warming:
		if _elapsed >= WARMUP * time_scale:
			_warming = false
			_elapsed = 0.0
			_begin(scenario["id"])
		return
	# La durée de l’image écoulée ; ses compteurs de rendu sont ceux de l’image précédente.
	_frames.append(frame_ms)
	_note_slow_frame(frame_ms)
	var cpu := RenderingServer.get_frame_setup_time_cpu()
	var gpu := 0.0
	for rid: RID in _viewport_rids():
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
	_cpu.append(cpu)
	_gpu.append(gpu)
	_draws.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
	# Le compte estimé parcourt toute la scène : une image sur ESTIMATE_EVERY seulement, hors du temps mesuré.
	if _frames.size() % ESTIMATE_EVERY == 1 and stage.has_method("estimated_draw_calls"):
		_estimated.append(float(stage.estimated_draw_calls()))
		_last_tick = Time.get_ticks_usec()
	_drive(scenario["id"], _elapsed / time_scale)
	if _elapsed >= float(scenario["seconds"]) * time_scale:
		_end(scenario["id"])
		_capture(scenario["id"])
		_next_scenario()


## Image lente (au-delà de deux images à 60 i/s) : étapes de construction qui ont tourné depuis l’image
## précédente, pour situer un pic sur l’appareil.
func _note_slow_frame(frame_ms: float) -> void:
	var profile := stage.build_profile
	if frame_ms > SLOW_FRAME and _slow.size() < 6:
		var steps := {}
		for step: String in profile:
			if step.ends_with("(max)"):
				continue
			var spent := float(profile[step]) - float(_last_profile.get(step, 0.0))
			if spent >= 0.5:
				steps[step] = snappedf(spent, 0.1)
		_slow.append({"frame": _frames.size() - 1, "ms": snappedf(frame_ms, 0.01), "steps": steps})
	_last_profile = profile.duplicate()


## Début d’un scénario mesuré (après la chauffe).
func _begin(id: String) -> void:
	match id:
		"glissement":
			_press(FINGER_A, _screen_center())
		"pincement":
			var center := _screen_center()
			_press(FINGER_A, center - Vector2(PINCH_WIDE, 0))
			_press(FINGER_B, center + Vector2(PINCH_WIDE, 0))
		"anneau":
			var levels := stage.levels.duplicate()
			levels["academie"] = 5
			var access := stage.lot_access.duplicate()
			for lot: String in World.LOTS:
				access[lot] = true
			stage.levels = levels
			stage.lot_access = access
			_timed_sync()


## Pilote le geste du scénario à l’instant t (secondes mesurées).
func _drive(id: String, t: float) -> void:
	var center := _screen_center()
	match id:
		"glissement":
			# Aller-retour horizontal et léger tangage : le sol défile en continu sous le doigt.
			_move(FINGER_A, center + Vector2(sin(t * TAU / 2.0) * 150.0, sin(t * TAU / 3.1) * 90.0))
		"pincement":
			# Les doigts se rapprochent puis s’écartent : la vue recule de la rue jusqu’au plan, puis revient.
			var spread := PINCH_WIDE - (1.0 - cos(t * TAU / 2.0)) * 0.5 * (PINCH_WIDE - PINCH_NARROW)
			_move(FINGER_A, center - Vector2(spread, 0))
			_move(FINGER_B, center + Vector2(spread, 0))
			if t >= 1.0 and not _delivered:
				_delivered = true
				report["plan_tier"] = stage.detail_tier() if stage.has_method("detail_tier") else ""
				report["plan_width"] = stage.visible_width()
				_capture("pincement-plan")
		"livraison":
			if not _delivered and t >= 0.5:
				_delivered = true
				var ranks := stage.lot_levels.duplicate()
				ranks["clos"] = int(ranks.get("clos", 1)) + 1
				stage.lot_levels = ranks
				stage.construction_due.clear()
				_timed_sync()


## Synchronise la scène en chronométrant l’appel et ses étapes (pic de reconstruction).
func _timed_sync() -> void:
	_spike_from = _frames.size()
	_profile_before = stage.build_profile.duplicate()
	var started := Time.get_ticks_usec()
	stage.synchronize()
	_sync_ms = (Time.get_ticks_usec() - started) / 1000.0


func _end(id: String) -> void:
	match id:
		"glissement":
			_release(FINGER_A)
		"pincement":
			_release(FINGER_A)
			_release(FINGER_B)
	stage.cancel_gesture()


func _screen_center() -> Vector2:
	return stage.size * Vector2(0.5, 0.45)


func _press(finger: int, at: Vector2) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = finger
	touch.position = at
	touch.pressed = true
	_touch[finger] = at
	stage._gui_input(touch)


func _move(finger: int, at: Vector2) -> void:
	if not _touch.has(finger):
		return
	var drag := InputEventScreenDrag.new()
	drag.index = finger
	drag.position = at
	drag.relative = at - _touch[finger]
	_touch[finger] = at
	stage._gui_input(drag)


func _release(finger: int) -> void:
	if not _touch.has(finger):
		return
	var touch := InputEventScreenTouch.new()
	touch.index = finger
	touch.position = _touch[finger]
	touch.pressed = false
	_touch.erase(finger)
	stage._gui_input(touch)


func _close_scenario() -> void:
	var scenario: Dictionary = SCENARIOS[_scenario]
	var result := {"id": scenario["id"], "name": scenario["name"], "frames": _frames.size()}
	result.merge(summary(_frames), true)
	result["cpu_ms"] = _mean(_cpu)
	result["cpu_p95_ms"] = summary(_cpu)["p95_ms"]
	var gpu := _gpu.filter(func(value: float) -> bool: return value > 0.0)
	result["gpu_ms"] = _mean(gpu) if not gpu.is_empty() else -1.0
	result["gpu_p95_ms"] = summary(gpu)["p95_ms"] if not gpu.is_empty() else -1.0
	result["draw_calls"] = _mean(_draws)
	result["draw_calls_max"] = _draws.max() if not _draws.is_empty() else 0.0
	result["estimated_draw_calls"] = _mean(_estimated)
	result["estimated_draw_calls_max"] = _estimated.max() if not _estimated.is_empty() else 0.0
	result["static_mem_mib"] = OS.get_static_memory_usage() / 1048576.0
	result["video_mem_mib"] = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	if _spike_from >= 0 and _spike_from < _frames.size():
		# Pic de reconstruction : pire image dans la seconde qui suit le déclenchement.
		var window := _frames.slice(_spike_from, _spike_from + maxi(1, _frames.size() / 4))
		result["rebuild_spike_ms"] = window.max()
		result["sync_ms"] = _sync_ms
		var steps := {}
		for step: String in stage.build_profile:
			if step.ends_with("(max)"):
				continue
			var spent := float(stage.build_profile[step]) - float(_profile_before.get(step, 0.0))
			if spent >= 0.5:
				steps[step] = spent
		result["profile"] = steps
	result["pending_builds"] = stage.pending_builds()
	result["slow_frames"] = _slow.duplicate(true)
	_results.append(result)


## Moyenne, P50, P95 et pire image (ms) d’une série de durées.
static func summary(times: Array) -> Dictionary:
	if times.is_empty():
		return {"mean_ms": 0.0, "p50_ms": 0.0, "p95_ms": 0.0, "worst_ms": 0.0, "fps": 0.0}
	var sorted := times.duplicate()
	sorted.sort()
	var mean := _mean(sorted)
	return {"mean_ms": mean, "p50_ms": sorted[sorted.size() / 2],
		"p95_ms": sorted[clampi(ceili(sorted.size() * 0.95) - 1, 0, sorted.size() - 1)],
		"worst_ms": sorted[-1], "fps": 1000.0 / mean if mean > 0.0 else 0.0}


static func _mean(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var total := 0.0
	for value: float in values:
		total += value
	return total / values.size()


func _capture(id: String) -> void:
	if capture_dir.is_empty() or _headless:
		return
	DirAccess.make_dir_recursive_absolute(capture_dir)
	var image := get_viewport().get_texture().get_image()
	if image != null:
		image.save_png(capture_dir.path_join("banc-%d-%s.png" % [_scenario + 1, id]))
		print("Capture : ", capture_dir.path_join("banc-%d-%s.png" % [_scenario + 1, id]))
	# La lecture de l’image et l’écriture du PNG ne comptent pas dans l’image mesurée suivante.
	_last_tick = Time.get_ticks_usec()


func _finish() -> void:
	_measure_viewports(false)
	report["size"] = [int(stage.size.x), int(stage.size.y)]
	report["scenarios"] = _results
	report["static_mem_peak_mib"] = OS.get_static_memory_peak_usage() / 1048576.0
	# Diagnostic iPhone : état des animations et de la rue vivante à la fin du banc (lecture seule).
	report["motion_state"] = Ui.Motion.motion_state()
	report["animations"] = Ui.Motion.motion_status()
	report["ambience"] = stage.ambience_blocker()
	report["path"] = save_report(report)
	print(as_text(report))
	if not auto_close:
		_show_report()
	finished.emit(report)
	if auto_close:
		queue_free()


## Écrit le relevé (JSON et texte) dans user://perf/ ; renvoie le chemin du JSON.
static func save_report(data: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var stamp := String(data.get("date", "banc")).replace(":", "-").replace(" ", "_")
	var path := FOLDER.path_join("banc-%s.json" % stamp)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	var text := FileAccess.open(path.get_basename() + ".txt", FileAccess.WRITE)
	if text != null:
		text.store_string(as_text(data))
		text.close()
	return path


static func as_text(data: Dictionary) -> String:
	var lines := PackedStringArray()
	lines.append("Banc de la cité · %s · %s" % [data.get("version", ""), data.get("date", "")])
	lines.append("%s · %s · %s · %s" % [data.get("model", ""), data.get("adapter", ""), data.get("godot", ""),
		"%d × %d" % [int(data["size"][0]), int(data["size"][1])] if data.get("size", []).size() == 2 else ""])
	if data.has("animations"):
		var street := "rue vivante active" if String(data.get("ambience", "")).is_empty() \
			else "rue au repos (%s)" % data["ambience"]
		lines.append("%s · %s" % [data["animations"], street] if data.has("ambience") else String(data["animations"]))
	# Démarrage de ce lancement : écran de chargement et 30 premières secondes de jeu (startup_watch.gd).
	if data.has("demarrage"):
		lines.append_array(StartupWatch.as_text(data["demarrage"]))
	lines.append("Premier affichage de la cité V : construction %.1f ms, première image %.1f ms" % [
		float(data.get("first_display_ms", 0.0)), float(data.get("first_frame_ms", 0.0))])
	var profile: Dictionary = data.get("build_profile", {})
	if not profile.is_empty():
		var steps := PackedStringArray()
		for step: String in profile:
			steps.append("%s %.0f ms" % [step, profile[step]])
		lines.append("  dont " + ", ".join(steps))
	for result: Dictionary in data.get("scenarios", []):
		var line := "%s · %d images · moy. %.2f ms (%.0f i/s) · P95 %.2f ms · pire %.2f ms · CPU rendu %.2f ms" % [
			result["name"], result["frames"], result["mean_ms"], result["fps"], result["p95_ms"], result["worst_ms"],
			result["cpu_ms"]]
		if float(result["gpu_ms"]) >= 0.0:
			line += " · GPU %.2f ms" % result["gpu_ms"]
		line += " · appels %.0f (estimés %.0f)" % [result["draw_calls"], result["estimated_draw_calls"]]
		line += " · mémoire %.1f Mio · vidéo %.1f Mio" % [result["static_mem_mib"], result["video_mem_mib"]]
		if result.has("rebuild_spike_ms"):
			line += " · pic %.2f ms (synchronisation %.1f ms)" % [result["rebuild_spike_ms"], result["sync_ms"]]
		lines.append(line)
		var steps := PackedStringArray()
		for step: String in result.get("profile", {}):
			steps.append("%s %.0f ms" % [step, result["profile"][step]])
		if not steps.is_empty():
			lines.append("  dont " + ", ".join(steps))
		for slow: Dictionary in result.get("slow_frames", []):
			lines.append("  image lente n° %d : %.1f ms %s" % [slow["frame"], slow["ms"], JSON.stringify(slow["steps"])])
	if not String(data.get("path", "")).is_empty():
		lines.append("Relevé : " + ProjectSettings.globalize_path(data["path"]))
	return "\n".join(lines)


func _show_report() -> void:
	_caption.text = "Banc de mesure · terminé"
	var panel := Ui.panel(Ui.box(Ui.HUD, Ui.EDGE, 12, 12, 12))
	panel.name = "ReleveBanc"
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 12
	panel.offset_right = -12
	panel.offset_top = 84
	panel.offset_bottom = -40
	panel.z_index = 3
	_host.add_child(panel)
	var list := Ui.stack(8)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var column := Ui.stack(10)
	column.add_child(scroll)
	scroll.add_child(list)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_child(column)
	for line in as_text(report).split("\n"):
		var label := Ui.label(line, 13, Ui.TEXT if not line.begins_with("Banc") else Ui.GOLD)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 300
		list.add_child(label)
	var close := Ui.button("Fermer le banc")
	close.name = "FermerBanc"
	close.custom_minimum_size = Vector2(0, 48)
	close.pressed.connect(queue_free)
	column.add_child(close)
