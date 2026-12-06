extends "res://tests/support/muted_scene_tree.gd"
## Démarrage — banc PC du lancement réel : scène principale du projet (écran de chargement puis écran
## titre), entrée à l’Académie, premier pincement, ouverture de la carte et premier passage d’âge, dans
## une partie posée pour l’occasion (aucune sauvegarde du joueur n’est lue ni modifiée), en 430 × 932.
##
##   Godot --path . --audio-driver Dummy --resolution 430x932 --script res://tools/startup_bench.gd [-- options]
##
## Options après « -- » :
##   --nouvelle            nouvelle partie (aucune sauvegarde) au lieu d’une Académie au rang IV ;
##   --captures=<dossier>  captures PNG de l’écran de chargement (début, milieu, fin) ;
##   --json=<fichier>      écrit le relevé en JSON.
## Mesures : durée du lancement jusqu’à l’écran titre prêt (chargement compris), pire image sur l’écran
## titre, puis pire image de chaque moment des 30 premières secondes de jeu et pire image de toute la
## fenêtre. Le temps d’une image est l’écart entre deux images successives (traitement et rendu compris).

const Store = preload("res://scripts/world_store.gd")
const World = preload("res://scripts/world.gd")
const Demo = preload("res://scripts/city_demo.gd")
const WhatsNew = preload("res://scripts/whats_new.gd")
const AppVersion = preload("res://scripts/app_version.gd")
const PORTRAIT := Vector2i(430, 932)
const FOLDER := "user://banc-demarrage"
const PLAY_WINDOW := 30.0
const PINCH_WIDE := 170.0
const PINCH_NARROW := 60.0

var _frames: Array[float] = []
var _moments: Array[Dictionary] = []
var _tick := 0
var _captures := ""
var _captured := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = PORTRAIT
	root.content_scale_size = PORTRAIT
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	OS.low_processor_usage_mode = false
	var args := OS.get_cmdline_user_args()
	var json := ""
	for arg in args:
		if arg.begins_with("--captures="):
			_captures = arg.trim_prefix("--captures=")
		elif arg.begins_with("--json="):
			json = arg.trim_prefix("--json=")
	_prepare_folder("--nouvelle" in args)
	node_added.connect(_redirect)
	process_frame.connect(_count_frame)
	var main_scene: String = ProjectSettings.get_setting("application/run/main_scene")
	var started := Time.get_ticks_usec()
	_tick = started
	change_scene_to_file(main_scene)
	# Lancement → écran titre prêt (commande d’entrée affichée, survol de la cité posé).
	var title: Control = null
	while Time.get_ticks_usec() - started < 60_000_000:
		await process_frame
		var scene := current_scene
		if scene != null and scene.get("_enter") is Button and scene.get("_opening") == false \
				and (scene.get_node_or_null("SurvolCite") != null or (Time.get_ticks_usec() - started) > 20_000_000):
			title = scene
			break
	if title == null:
		push_error("Écran titre introuvable après 60 s")
		quit(1)
		return
	var launch_ms := (Time.get_ticks_usec() - started) / 1000.0
	var launch_worst := _worst(0)
	var report := {"version": AppVersion.label(), "main_scene": main_scene, "launch_ms": launch_ms,
		"launch_worst_ms": launch_worst, "adapter": RenderingServer.get_video_adapter_name(),
		"partie": "nouvelle" if "--nouvelle" in args else "rang IV"}
	var loader_report: Variant = _loader_report()
	if loader_report is Dictionary:
		report["loading"] = loader_report
	await _phase("Écran titre (3 s)", 3.0)
	# Entrée à l’Académie : la commande du joueur.
	var entry_start := _frames.size()
	var entry_tick := Time.get_ticks_usec()
	(title.get("_enter") as Button).pressed.emit()
	var game: Control = null
	while Time.get_ticks_usec() - entry_tick < 30_000_000:
		await process_frame
		var scene := current_scene
		if scene != null and scene.get("_built") == true and scene.get("city") != null:
			game = scene
			break
	if game == null:
		push_error("La partie ne s’est pas ouverte")
		quit(1)
		return
	report["entry_ms"] = (Time.get_ticks_usec() - entry_tick) / 1000.0
	var play_start := entry_start
	var play_tick := entry_tick
	await _phase("Entrée dans la cité", 3.0, entry_start)
	await _pinch(game)
	await _phase("Après le pincement", 1.0)
	var map_start := _frames.size()
	game.call("navigate", "territoires")
	await _phase("Ouverture de la carte", 2.5, map_start)
	var back := _frames.size()
	game.call("navigate", "cité")
	await _phase("Retour à la cité", 1.5, back)
	# Témoin : la même ouverture une seconde fois (ce qui reste est le coût propre de l’écran, pas une
	# première fois).
	var again := _frames.size()
	game.call("navigate", "territoires")
	await _phase("Deuxième ouverture de la carte (témoin)", 2.0, again)
	game.call("navigate", "cité")
	await _phase("Retour à la cité", 1.0)
	var age_start := _frames.size()
	var world: World = game.get("world")
	var academy := int(world.levels.get("academie", 1))
	world.levels["academie"] = mini(5, academy + 1)
	if academy >= 5:
		world.levels["academie"] = 5
	game.call("render", true)
	await _phase("Premier passage d’âge (%d → %d)" % [academy, int(world.levels["academie"])], 4.0, age_start)
	var remaining := PLAY_WINDOW - (Time.get_ticks_usec() - play_tick) / 1_000_000.0
	if remaining > 0.0:
		await _phase("Jeu au repos", remaining)
	report["play_worst_ms"] = _worst(play_start)
	report["moments"] = _moments
	print("")
	print("Banc de démarrage · %s · %s · %s" % [report["version"], report["partie"], report["adapter"]])
	print("Lancement jusqu’à l’écran titre prêt : %.0f ms (pire image %.1f ms)" % [launch_ms, launch_worst])
	if report.has("loading"):
		print("  écran de chargement : %.0f ms · %s" % [float(report["loading"].get("total_ms", 0.0)),
			JSON.stringify(report["loading"].get("steps", {}))])
	print("Entrée à l’Académie (commande → partie prête) : %.0f ms" % report["entry_ms"])
	for moment: Dictionary in _moments:
		print("  %s : pire image %.1f ms · %d images" % [moment["name"], moment["worst_ms"], moment["frames"]])
	print("Pire image des 30 premières secondes de jeu : %.1f ms" % report["play_worst_ms"])
	# Le relevé intégré au jeu (celui que le banc de la cité affiche sur iPhone), pour comparaison.
	if ResourceLoader.exists("res://scripts/boot/startup_watch.gd"):
		var recorded: Variant = _loader_report()
		if recorded is Dictionary and not (recorded as Dictionary).is_empty():
			report["releve_integre"] = (recorded as Dictionary).duplicate(true)
			for line: String in load("res://scripts/boot/startup_watch.gd").as_text(recorded):
				print("[relevé intégré] ", line)
	if not json.is_empty():
		var file := FileAccess.open(json, FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(report, "\t"))
	await process_frame
	quit(0)


## Une partie au rang IV (le passage d’âge suivant mène au rang V), ou rien du tout pour une nouvelle partie.
func _prepare_folder(fresh: bool) -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	for file: String in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(file))
	var news := WhatsNew.new(FOLDER.path_join("nouveautes.cfg"))
	news.remember(AppVersion.marketing(), AppVersion.build())
	if fresh:
		return
	var now := int(Time.get_unix_time_from_system())
	var city := Demo.create_world(now - 3600)
	var state := city.snapshot()
	state["levels"]["academie"] = 4
	for lot: String in World.LOT_REQUIREMENTS:
		if int(World.LOT_REQUIREMENTS[lot]) > 4:
			state["lots"][lot] = ""
	city.restore(state)
	city.now = now
	Store.new(FOLDER).save(city, now)


## Chaque scène du lancement lit le dossier du banc (avant son _ready).
func _redirect(node: Node) -> void:
	if node.get_parent() != root:
		return
	if "save_folder" in node:
		node.set("save_folder", FOLDER)
	if "news_settings_path" in node:
		node.set("news_settings_path", FOLDER.path_join("nouveautes.cfg"))
	if "valley_connection_path" in node:
		node.set("valley_connection_path", FOLDER.path_join("vallee-absente.cfg"))


func _count_frame() -> void:
	var now := Time.get_ticks_usec()
	_frames.append((now - _tick) / 1000.0)
	_tick = now
	if _captures.is_empty() or DisplayServer.get_name() == "headless":
		return
	var scene := current_scene
	if scene == null or not scene.has_method("progress"):
		return
	var progress: float = scene.call("progress")
	for mark: String in ["debut", "milieu", "fin"]:
		var wanted: float = {"debut": 0.04, "milieu": 0.5, "fin": 1.0}[mark]
		if progress >= wanted and not _captured.has(mark):
			_captured[mark] = true
			DirAccess.make_dir_recursive_absolute(_captures)
			var image := root.get_texture().get_image()
			if image != null:
				image.save_png(_captures.path_join("chargement-%s.png" % mark))
				print("Capture : ", _captures.path_join("chargement-%s.png" % mark))


func _loader_report() -> Variant:
	var script := load("res://scripts/boot/boot_preparation.gd") if ResourceLoader.exists("res://scripts/boot/boot_preparation.gd") else null
	if script == null:
		return null
	return script.get("last_report")


func _phase(name: String, seconds: float, from := -1) -> void:
	var first := _frames.size() if from < 0 else from
	var until := Time.get_ticks_usec() + int(seconds * 1_000_000.0)
	while Time.get_ticks_usec() < until:
		await process_frame
	_moments.append({"name": name, "worst_ms": _worst(first, _frames.size()), "frames": _frames.size() - first})


func _pinch(game: Control) -> void:
	var stage: Control = game.get("city").get("stage")
	var first := _frames.size()
	if stage == null:
		_moments.append({"name": "Premier pincement (cité absente)", "worst_ms": 0.0, "frames": 0})
		return
	var center := stage.size * Vector2(0.5, 0.45)
	var fingers := {40: center - Vector2(PINCH_WIDE, 0), 41: center + Vector2(PINCH_WIDE, 0)}
	for finger: int in fingers:
		var touch := InputEventScreenTouch.new()
		touch.index = finger
		touch.position = fingers[finger]
		touch.pressed = true
		stage._gui_input(touch)
	var started := Time.get_ticks_usec()
	while Time.get_ticks_usec() - started < 2_500_000:
		await process_frame
		var t := (Time.get_ticks_usec() - started) / 1_000_000.0
		var spread := PINCH_WIDE - (1.0 - cos(t * TAU / 2.5)) * 0.5 * (PINCH_WIDE - PINCH_NARROW)
		for finger: int in fingers:
			var at: Vector2 = center + Vector2(spread if finger == 41 else -spread, 0)
			var drag := InputEventScreenDrag.new()
			drag.index = finger
			drag.position = at
			drag.relative = at - fingers[finger]
			fingers[finger] = at
			stage._gui_input(drag)
	for finger: int in fingers:
		var touch := InputEventScreenTouch.new()
		touch.index = finger
		touch.position = fingers[finger]
		touch.pressed = false
		stage._gui_input(touch)
	_moments.append({"name": "Premier pincement (rue → plan → rue)", "worst_ms": _worst(first, _frames.size()),
		"frames": _frames.size() - first})


func _worst(from: int, to := -1) -> float:
	var slice := _frames.slice(from, _frames.size() if to < 0 else to)
	return slice.max() if not slice.is_empty() else 0.0
