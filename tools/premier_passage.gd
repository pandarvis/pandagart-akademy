extends "res://tests/support/muted_scene_tree.gd"
## Rendu claquant, passe 2 — pire image du PREMIER passage d’âge (Académie IV → V) un soir d’été :
## pavoisement, carillon, gerbes, aurore et lucioles compris, dans une cité de démonstration
## (aucune sauvegarde lue ni modifiée), en 430 × 932, GL Compatibility.
##
##   Godot --path . --audio-driver Dummy --script res://tools/premier_passage.gd [-- options]
##
## Options après « -- » :
##   --sans-chauffe        ne pas préparer les effets de la fête au chargement (témoin « avant ») ;
##   --sans-fete           passage d’âge sans fête (rang déjà célébré : part de la cité seule) ;
##   --capture=<png>       capture de la fête (1,6 s après le passage) ;
##   --plafond=<ms>        échoue (code 1) si la pire image dépasse ce temps.
## Le temps d’une image est l’écart entre deux images successives (traitement et rendu compris).
## Pour une mesure « à froid », lancer le projet avec un dossier utilisateur neuf (cache de shaders
## de Godot vide) : voir docs/captures/rendu-passe2/README.md.

const City = preload("res://scripts/city_stage.gd")
const Demo = preload("res://scripts/city_demo.gd")
const World = preload("res://scripts/world.gd")
const PORTRAIT := Vector2i(430, 932)
const START := 1_800_000_000
const SETTLE_FRAMES := 150
const MEASURE_SECONDS := 4.0
var civil := {"year": 2026, "month": 7, "day": 12, "hour": 22, "minute": 40, "second": 0}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = PORTRAIT
	root.content_scale_size = PORTRAIT
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	OS.low_processor_usage_mode = false
	var args := OS.get_cmdline_user_args()
	var capture := ""
	var ceiling := -1.0
	for arg in args:
		if arg.begins_with("--capture="):
			capture = arg.trim_prefix("--capture=")
		elif arg.begins_with("--plafond="):
			ceiling = float(arg.trim_prefix("--plafond="))
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	var loading := Time.get_ticks_usec()
	var demo := Demo.create_world(START)
	var stage := City.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if "--sans-chauffe" in args:
		stage.festival_warmup = false
	stage.climate.local_clock = func() -> Dictionary: return civil
	stage.climate.weather_override = "clair"
	if "--sans-fete" in args:
		stage.climate.celebrated_rank = 5
	_apply_rank(stage, demo, 4)
	host.add_child(stage)
	stage.zoom_limit = Demo.CAMERA_ZOOM_LIMIT
	stage.set_camera_view(Vector3(0.0, 0.0, 8.0), stage.zoom_for_width(16.0))
	stage.complete_age_transition()
	var load_ms := (Time.get_ticks_usec() - loading) / 1000.0
	# Chargement et première minute de jeu : la cité s’affiche, la chauffe éventuelle s’étale.
	var settle: Array[float] = []
	var tick := Time.get_ticks_usec()
	for i in SETTLE_FRAMES:
		await process_frame
		var now := Time.get_ticks_usec()
		settle.append((now - tick) / 1000.0)
		tick = now
	# Passage d’âge confirmé par le jeu : même appel que la partie (synchronize).
	var levels := stage.levels.duplicate()
	levels["academie"] = 5
	var access := stage.lot_access.duplicate()
	for lot: String in World.LOTS:
		access[lot] = true
	stage.levels = levels
	stage.lot_access = access
	var frames: Array[float] = []
	tick = Time.get_ticks_usec()
	stage.synchronize()
	var started := tick
	var shot := false
	while (Time.get_ticks_usec() - started) / 1000000.0 < MEASURE_SECONDS:
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - tick) / 1000.0)
		tick = now
		if not capture.is_empty() and not shot and (now - started) / 1000000.0 >= 1.6:
			shot = true
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute(capture.get_base_dir())
			root.get_texture().get_image().save_png(capture)
			tick = Time.get_ticks_usec()
	var festive: bool = stage.festival.celebrating() or is_instance_valid(stage.festival.fireworks)
	var sorted := frames.duplicate()
	sorted.sort()
	var worst: float = sorted.back()
	var settle_sorted := settle.duplicate()
	settle_sorted.sort()
	var report := {
		"chauffe": stage.festival_warmup, "cite_ms": snappedf(load_ms, 0.01),
		"premiere_image_cite_ms": snappedf(settle[0], 0.01),
		"pire_image_installation_ms": snappedf(settle_sorted.back(), 0.01),
		"images_installation_ms": settle.slice(0, 10).map(func(v: float) -> float: return snappedf(v, 0.01)),
		"pire_image_passage_ms": snappedf(worst, 0.01),
		"p95_passage_ms": snappedf(sorted[int(sorted.size() * 0.95)], 0.01),
		"images_passage": frames.size(),
		"premieres_images_ms": frames.slice(0, 6).map(func(v: float) -> float: return snappedf(v, 0.01)),
		"fete": festive, "aurore": snappedf(stage.climate.aurora, 0.01),
		"adaptateur": RenderingServer.get_video_adapter_name(),
	}
	print(JSON.stringify(report, "\t"))
	var code := 0
	if not festive and not "--sans-fete" in args:
		push_error("La fête ne s’est pas déclenchée au passage d’âge")
		code = 2
	if ceiling > 0.0 and worst > ceiling:
		push_error("Pire image du premier passage d’âge au-dessus du plafond : %.1f > %.1f ms" % [worst, ceiling])
		code = 1
	host.queue_free()
	await process_frame
	quit(code)


func _apply_rank(stage: City, demo: World, rank: int) -> void:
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
