extends "res://tests/support/ui_test.gd"
## Recette visuelle des âges de la ville (Ville v2) : du hameau à la cité selon le niveau de l’Académie.
## Captures 430 × 932 rangées dans le dossier passé en argument, et relevé des appels de rendu de la vue
## 3D pour chaque cadre (mêmes cadres que la recette du lot 1 bis pour la comparaison) :
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/city_ages_capture.gd -- docs/ville-v2/ages
## Sans dossier (ou en headless), le script vérifie seulement que chaque âge se pose.

const Game = preload("res://main.tscn")
const Layout = preload("res://scripts/city_layout.gd")
const Ui = preload("res://scripts/ui.gd")
const PHONE := Vector2i(430, 932)
## Plan des lots de la grande cité (même distribution que la recette du lot 1 bis).
const GRAND_CITY := {
	"clos": ["jardin", 4], "rives": ["carriere", 3], "estacade": ["scierie", 5], "coteau": ["observatoire", 4],
	"porte": ["marche", 5], "belvedere": ["infirmerie", 2], "halles": ["grenier", 4], "remparts": ["mur", 2],
	"bosquet": ["bibliotheque", 5], "hauts": ["caserne", 2], "tours": ["ecurie", 2],
}
## Vue d’ensemble commune aux cinq âges, gros plan de la traverse et vues de l’enceinte : [centre, hauteur].
const OVERVIEW := [Vector3(1.0, 0, 6.0), 46.0]
const STREET := [Vector3(0.2, 0, 7.4), 12.5]
const RAMPARTS := [Vector3(13.0, 0, 31.0), 34.0]
const SOUTH_GATE := [Vector3(0.0, 0, 37.5), 16.0]
const PALISADE := [Vector3(-2.0, 0, 18.5), 22.0]

var _calls: Array[String] = []


func _run() -> void:
	var folder := _screenshot_dir()
	root.size = PHONE
	root.content_scale_size = PHONE
	await process_frame
	var game := Game.instantiate()
	game.save_folder = _test_folder.path_join("ages")
	root.add_child(game)
	game.set_process(false)
	await process_frame
	_press(game, "Jouer sans le guide")
	var stage = game.city.stage
	var world = game.world
	_hide_hud(game, stage)
	for level in range(1, 6):
		world.levels["academie"] = level
		for lot: String in GRAND_CITY:
			if world.lot_unlocked(lot) and world.lots[lot].is_empty():
				world.lots[lot] = GRAND_CITY[lot][0]
				world.lot_levels[lot] = 1
		game.render(true)
		stage.complete_age_transition()
		_expect(stage.city_age() == level, "Niveau %d · la cité est à l’âge %d" % [level, level])
		_hide_hud(game, stage)
		_frame(stage, OVERVIEW)
		await _shot(folder, stage, "vue-ensemble-age-%d" % level)
		if level in [1, 3, 5]:
			_frame(stage, STREET)
			await _shot(folder, stage, "gros-plan-traverse-age-%d" % level)
		if level == 3:
			_frame(stage, PALISADE)
			await _shot(folder, stage, "palissade-age-3")
		if level == 4:
			_frame(stage, PALISADE)
			await _shot(folder, stage, "porte-fortifiee-age-4")
	_frame(stage, RAMPARTS)
	await _shot(folder, stage, "enceinte-age-5")
	_frame(stage, SOUTH_GATE)
	await _shot(folder, stage, "enceinte-porte-sud-age-5")
	# Mêmes cadres que la recette du lot 1 bis : appels de rendu comparables.
	stage.set_camera_view(Layout.OVERVIEW_CENTER, stage.MAX_ZOOM)
	await _shot(folder, stage, "ville-niveau-5-plan")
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
	game.free()
	await _capture_shift(folder)
	if not folder.is_empty():
		print("Appels de rendu (vue 3D, passe visible + ombres) :")
		for line in _calls:
			print("  ", line)
	_finish("captures des âges de la ville", ["ages", "passage"])


## Le passage d’âge en jeu (IV → V), mouvement actif : trois instants de l’onde.
func _capture_shift(folder: String) -> void:
	Ui.Motion.set_reduce_motion_reader(func() -> bool: return false)
	# Capture animée même si le PC demande moins d’animations : préférence du système simulée « animer ».
	Ui.Motion.set_system_preference_reader(func() -> int: return 0)
	var game := Game.instantiate()
	game.save_folder = _test_folder.path_join("passage")
	root.add_child(game)
	game.set_process(false)
	await process_frame
	_press(game, "Jouer sans le guide")
	var stage = game.city.stage
	var world = game.world
	world.levels["academie"] = 4
	game.render(true)
	stage.complete_age_transition()
	_hide_hud(game, stage)
	stage.set_camera_view(Vector3(1.0, 0, 6.0), 44.0)
	await _capture(folder, "passage-age-avant")
	world.levels["academie"] = 5
	game.render(true)
	_hide_hud(game, stage)
	_expect(stage.age_transition_active(), "Le passage d’âge se joue quand l’Académie monte en jeu")
	for moment: float in [0.75, 1.15]:
		while stage.age_transition_active() and float(stage._shift["time"]) < moment:
			await process_frame
		if not folder.is_empty():
			await RenderingServer.frame_post_draw
			var picture := root.get_texture().get_image()
			picture.save_png(folder.path_join("passage-age-%d.png" % roundi(moment * 100)))
	while stage.age_transition_active():
		await process_frame
	await _capture(folder, "passage-age-apres")
	game.free()
	Ui.Motion.set_reduce_motion_reader()
	Ui.Motion.set_system_preference_reader()


## Pose la caméra sans les bornes du niveau : même cadre à tous les âges.
func _frame(stage: Control, view: Array) -> void:
	stage._offset = view[0]
	stage.camera.size = view[1]
	stage._place_camera()
	for child in stage.get_children():
		if child is Button:
			(child as Button).visible = false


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
	_calls.append("%s : %d appels (%d visibles + %d ombres)" % [name, visible + shadow, visible, shadow])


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
