extends "res://tests/support/ui_test.gd"
## Recette « Ville sans brouillard » : la cité grandit sur une campagne neutre (prés, haies, bosquets,
## chemins de terre, rivière, collines), sans voile autour de la partie ouverte.
## Captures 430 × 932 et relevé des appels de rendu, rangés dans le dossier passé en argument ; le second
## argument préfixe les fichiers (« avant », « apres ») :
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/city_countryside_capture.gd -- docs/ville-v2/sans-brouillard apres
## Sans dossier (ou en headless), le script pose seulement la cité à chaque niveau.

const Game = preload("res://main.tscn")
const Layout = preload("res://scripts/city_layout.gd")
const PHONE := Vector2i(430, 932)
## Lots bâtis de la cité, ouverts au fil des niveaux (mêmes affectations que les recettes des lots 1 bis et 2).
const GRAND_CITY := {
	"clos": ["jardin", 4], "rives": ["carriere", 3], "estacade": ["scierie", 5], "coteau": ["observatoire", 4],
	"porte": ["marche", 5], "belvedere": ["infirmerie", 2], "halles": ["grenier", 4], "remparts": ["mur", 2],
	"bosquet": ["bibliotheque", 5], "hauts": ["caserne", 2], "tours": ["ecurie", 2],
}

var _calls: Array[String] = []


func _run() -> void:
	var folder := _screenshot_dir()
	var arguments := OS.get_cmdline_user_args()
	var prefix: String = arguments[1] if arguments.size() > 1 else "capture"
	root.size = PHONE
	root.content_scale_size = PHONE
	await process_frame
	var game := Game.instantiate()
	game.save_folder = _test_folder.path_join("sans-brouillard")
	root.add_child(game)
	game.set_process(false)
	await process_frame
	game.tutorial.skip()
	var stage = game.city.stage
	await _level(game, 1)
	stage.reset_camera()
	await _shot(folder, stage, prefix, "niveau-1-perron")
	stage.show_plan()
	stage.settle_camera()
	await _shot(folder, stage, prefix, "niveau-1-plan")
	await _level(game, 3)
	stage.show_plan()
	stage.settle_camera()
	await _shot(folder, stage, prefix, "niveau-3-plan")
	# Bord de caméra : au niveau III, à mi-recul, la caméra poussée au coin sud-ouest de ses limites.
	stage.set_camera_view(Vector3(-200, 0, 200), 44.0)
	await _shot(folder, stage, prefix, "niveau-3-bord-camera")
	await _level(game, 5)
	stage.show_plan()
	stage.settle_camera()
	await _shot(folder, stage, prefix, "niveau-5-plan")
	game.free()
	if not folder.is_empty():
		var report := FileAccess.open(folder.path_join("appels-de-rendu-%s.txt" % prefix), FileAccess.WRITE)
		report.store_string("\n".join(_calls) + "\n")
		report.close()
		print("Appels de rendu (vue 3D) :")
		for line in _calls:
			print("  ", line)
	_finish("captures de la cité sans brouillard", ["sans-brouillard"])


## Pose la cité au niveau donné de l’Académie, lots ouverts bâtis, transitions terminées.
func _level(game: Control, level: int) -> void:
	var world = game.world
	world.levels["academie"] = level
	for lot: String in GRAND_CITY:
		if world.lot_unlocked(lot):
			world.lots[lot] = GRAND_CITY[lot][0]
			world.lot_levels[lot] = mini(int(GRAND_CITY[lot][1]), level)
	game.render(true)
	var stage = game.city.stage
	stage.complete_age_transition()
	# Palette et retraits animés (≈ 1 s) : la capture attend leur fin.
	await create_timer(1.3).timeout
	stage.complete_age_transition()
	_expect(stage.find_child("Reseau", true, false) != null, "Niveau %d · la cité est posée" % level)


## Capture le cadre et relève les appels de rendu réels de la vue 3D, et l’estimation du lot 6.
func _shot(folder: String, stage: Control, prefix: String, name: String) -> void:
	# Le plan attend ses lots assemblés (préparés hors de l’image, lot 6).
	for i in 240:
		if not stage.visibility().map_pending():
			break
		await process_frame
	await _capture(folder, "%s-%s" % [prefix, name])
	if folder.is_empty():
		return
	var rid: RID = stage._viewport.get_viewport_rid()
	var visible := RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var shadow := RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var objects := RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)
	_calls.append("%s : %d appels (%d visibles + %d ombres), %d objets, %d estimés (lot 6), largeur %.1f, %s" % [name,
		visible + shadow, visible, shadow, objects, stage.estimated_draw_calls(), stage.visible_width(), stage.detail_tier()])
