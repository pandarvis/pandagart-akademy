extends "res://tests/support/ui_test.gd"
## Recette visuelle du lot 1 bis de la Ville v2 (ville organique : rues courbes, îlots irréguliers,
## maisons qui suivent la rue). Captures 430 × 932 rangées dans le dossier passé en argument, et
## relevé des appels de rendu de la vue 3D pour chaque cadre :
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/city_organic_capture.gd -- docs/ville-v2/lot-1-bis
## Sans dossier (ou en headless), le script vérifie seulement que la cité se pose à chaque niveau.

const Game = preload("res://main.tscn")
const Layout = preload("res://scripts/city_layout.gd")
const PHONE := Vector2i(430, 932)
## Plan des lots de la grande cité (même distribution que la recette du lot 2).
const GRAND_CITY := {
	"clos": ["jardin", 4], "rives": ["carriere", 3], "estacade": ["scierie", 5], "coteau": ["observatoire", 4],
	"porte": ["marche", 5], "belvedere": ["infirmerie", 2], "halles": ["grenier", 4], "remparts": ["mur", 2],
	"bosquet": ["bibliotheque", 5], "hauts": ["caserne", 2], "tours": ["ecurie", 2],
}
## Gros plans : une rue courbe et une petite place (centre au sol, hauteur de cadre).
const CURVED_STREET := [Vector3(-9.0, 0, 11.0), 13.0]
const SMALL_SQUARE := [Vector3(0.3, 0, 34.2), 12.5]

var _calls: Array[String] = []


func _run() -> void:
	var folder := _screenshot_dir()
	root.size = PHONE
	root.content_scale_size = PHONE
	await process_frame
	var game := Game.instantiate()
	game.save_folder = _test_folder.path_join("lot1bis")
	root.add_child(game)
	game.set_process(false)
	await process_frame
	_press(game, "Jouer sans le guide")
	var stage = game.city.stage
	var world = game.world
	for level in [1, 3, 5]:
		world.levels["academie"] = level
		game.render(true)
		_expect(stage.find_child("Reseau", true, false) != null, "Niveau %d · la chaussée est posée" % level)
		if level == 1:
			stage.reset_camera()
			await _shot(folder, stage, "ville-niveau-1-perron")
		else:
			stage.set_camera_view(Layout.OVERVIEW_CENTER, stage.MAX_ZOOM)
			await _shot(folder, stage, "ville-niveau-%d-plan" % level)
	world.levels = {"futaie": 5, "serre": 5, "atelier": 5, "academie": 5}
	for lot: String in GRAND_CITY:
		world.lots[lot] = GRAND_CITY[lot][0]
		world.lot_levels[lot] = GRAND_CITY[lot][1]
	game.render(true)
	_hide_hud(game, stage)
	stage.set_camera_view(Vector3(2, 0, 9), 52.0)
	await _shot(folder, stage, "grande-cite")
	stage.set_camera_view(Layout.OVERVIEW_CENTER + Vector3(0, 0, 6), stage.MAX_ZOOM)
	await _shot(folder, stage, "grande-cite-plan")
	stage.set_camera_view(CURVED_STREET[0], CURVED_STREET[1])
	await _shot(folder, stage, "gros-plan-rue-courbe")
	stage.set_camera_view(SMALL_SQUARE[0], SMALL_SQUARE[1])
	await _shot(folder, stage, "gros-plan-petite-place")
	game.free()
	if not folder.is_empty():
		print("Appels de rendu (vue 3D, passe visible + ombres) :")
		for line in _calls:
			print("  ", line)
	_finish("captures de la ville organique (lot 1 bis)", ["lot1bis"])


## Capture le cadre et relève les appels de rendu de la vue 3D de la cité.
func _shot(folder: String, stage: Control, name: String) -> void:
	await _capture(folder, name)
	if folder.is_empty():
		return
	var rid: RID = stage._viewport.get_viewport_rid()
	var visible := RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var shadow := RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var objects := RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)
	_calls.append("%s : %d appels (%d visibles + %d ombres), %d objets" % [name, visible + shadow, visible, shadow, objects])


func _hide_hud(game: Control, stage: Control) -> void:
	var keep: Node = stage
	while keep != game and keep != null:
		var parent := keep.get_parent()
		for sibling in parent.get_children():
			if sibling is CanvasItem and sibling != keep:
				(sibling as CanvasItem).visible = false
		keep = parent
	for child in stage.get_children():
		if child is Button:
			(child as Button).visible = false
