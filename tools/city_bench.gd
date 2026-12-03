extends "res://tests/support/muted_scene_tree.gd"
## Ville v2 · lot 6 — lance sur PC le banc intégré de la cité (scripts/city_bench.gd), le même que sur
## iPhone, dans un viewport portrait 430 × 932.
##
##   Godot --path . --audio-driver Dummy --script res://tools/city_bench.gd
##   Godot --headless --path . --audio-driver Dummy --script res://tools/city_bench.gd
##
## Arguments après « -- » :
##   --captures=<dossier>  une capture PNG par scénario (mode graphique) ;
##   --plafond=<n>         échoue (code 1) si les appels de rendu de la vue fixe au niveau V dépassent n
##                         (réels en mode graphique, estimés en headless). Plafonds du lot 6, mesurés
##                         puis majorés de 15 % : 632 réels, 763 estimés (docs/ville-v2/lot-6) ;
##   --vsync               garde la synchronisation verticale (sinon coupée : temps bruts du PC) ;
##   --rapide              scénarios dix fois plus courts (contrôle du banc lui-même) ;
##   --sans-chauffe        témoin : la cité ne prépare pas la fête au chargement (rendu passe 2).
## Le relevé est écrit dans user://perf/ et affiché dans la console.

const Bench = preload("res://scripts/city_bench.gd")
const PORTRAIT := Vector2i(430, 932)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = PORTRAIT
	root.content_scale_size = PORTRAIT
	var args := OS.get_cmdline_user_args()
	if not "--vsync" in args:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	OS.low_processor_usage_mode = false
	var bench: CanvasLayer = Bench.new()
	bench.auto_close = true
	var ceiling := -1.0
	for arg in args:
		if arg.begins_with("--captures="):
			bench.capture_dir = arg.trim_prefix("--captures=")
		elif arg.begins_with("--plafond="):
			ceiling = float(arg.trim_prefix("--plafond="))
	if "--sans-chauffe" in args:
		bench.festival_warmup = false
	if "--rapide" in args:
		bench.time_scale = 0.1
	root.add_child(bench)
	var report: Dictionary = await bench.finished
	var code := 0
	if ceiling > 0.0:
		var fixed: Dictionary = report["scenarios"][0]
		var headless := DisplayServer.get_name() == "headless"
		var draws: float = fixed["estimated_draw_calls"] if headless else fixed["draw_calls"]
		print("Plafond des appels de rendu (vue fixe, %s) : %.0f / %.0f" % ["estimés" if headless else "réels", draws, ceiling])
		if draws > ceiling:
			push_error("Appels de rendu au niveau V au-dessus du plafond : %.0f > %.0f" % [draws, ceiling])
			code = 1
	await process_frame
	quit(code)
