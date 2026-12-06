extends Node
## Carte — captures de contrôle des repères de ressources en vue locale (430 × 932).
##
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --rendering-method gl_compatibility \
##     --resolution 430x932 --path . res://tools/map_markers_capture.tscn -- --markers-capture apres
##
## Nouvelle partie (géographie courante), onglet Territoires, vue locale ; puis un vrai glissement à
## la souris (bouton tenu) de quelques dizaines de points, capturé pendant le geste et après.
## Les images et mesures.json vont dans docs/captures/carte-reperes/<phase>/ (phase : avant, apres).

const Game = preload("res://main.tscn")
const Map = preload("res://scripts/territory_map.gd")
const FOLDER := "res://docs/captures/carte-reperes"

var game
var measures := {}
var phase := "apres"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--markers-capture" in args:
		var at := args.find("--markers-capture")
		if at + 1 < args.size():
			phase = args[at + 1]
		call_deferred("_run")


func _settle(frames := 4) -> void:
	for i in frames:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw


func _folder() -> String:
	return ProjectSettings.globalize_path(FOLDER).path_join(phase)


## Cases à ressource visibles dans la zone libre de la carte, et celles qui ont leur repère.
func _coverage(atlas) -> Dictionary:
	var free: Rect2 = atlas.SafeArea.bounds(atlas.size, atlas.safe_insets)
	for blocker: Rect2 in atlas._occlusion:
		if blocker.position.y <= 0.5:
			free = Rect2(free.position.x, maxf(free.position.y, blocker.end.y), free.size.x, free.end.y - maxf(free.position.y, blocker.end.y))
		else:
			free.size.y = minf(free.size.y, blocker.position.y - free.position.y)
	var wanted := 0
	var shown := 0
	for cell: Vector2i in atlas._flat_cells:
		var id := Map.key(cell)
		var point: Vector2 = atlas.screen_for_cell(id)
		if not free.has_point(point) or Map.deposit(id, atlas._profile).is_empty():
			continue
		wanted += 1
		if atlas._deposit_markers.has(id):
			shown += 1
	return {"cases_a_ressource": wanted, "reperes": shown, "reperes_total": atlas._deposit_markers.size()}


func _frame(key: String, detail: Dictionary) -> void:
	await _settle(3)
	var pixels := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(_folder())
	pixels.save_png(_folder().path_join(key + ".png"))
	var atlas = game.map.atlas
	detail.merge(_coverage(atlas))
	detail["bande"] = atlas.zoom_band()
	detail["bandeau_visible"] = game.map._atlas_bar.is_visible_in_tree()
	detail["bandeau"] = str(game.map._atlas_bar.get_global_rect())
	detail["appels"] = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	measures[key] = detail
	print("%s : %s" % [key, JSON.stringify(detail)])


func _mouse(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	get_viewport().push_input(event, true)


func _motion(at: Vector2, relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.relative = relative
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(event, true)


func _run() -> void:
	var save := "user://recette-carte-reperes"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(save))
	for file in DirAccess.get_files_at(save):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save.path_join(file)))
	game = Game.instantiate()
	game.save_folder = save
	add_child(game)
	await _settle(2)
	game.tutorial.skip()
	game.navigate("territoires")
	var atlas = game.map.atlas
	atlas.local_clock = func() -> Dictionary: return {"month": 6, "hour": 11, "minute": 0}
	atlas._set_light()
	await _settle(6)
	atlas.show_local()
	await _frame("1-vue-locale", {"vue": "vue locale, capitale"})
	# Glissement souris de 54 points vers le bas-gauche, bouton tenu pendant la capture.
	var start: Vector2 = atlas.get_global_rect().get_center()
	_mouse(start, true)
	await _settle(1)
	var at := start
	for step in 9:
		var move := Vector2(-4, 4.5)
		at += move
		_motion(at, move)
		await _settle(1)
	await _frame("2-pendant-le-glissement", {"vue": "vue locale, bouton tenu après 54 pt de glissement"})
	_mouse(at, false)
	await _frame("3-apres-le-glissement", {"vue": "vue locale, glissement relâché"})
	atlas.restore_camera(atlas.camera_state() + Vector3(240, 160, 0))
	await _frame("4-plus-loin", {"vue": "vue locale, plus loin de la capitale"})
	atlas.show_region()
	await _frame("5-region", {"vue": "vue régionale"})
	var out := FileAccess.open(_folder().path_join("mesures.json"), FileAccess.WRITE)
	out.store_string(JSON.stringify(measures, "  "))
	out.close()
	get_tree().quit(0)
