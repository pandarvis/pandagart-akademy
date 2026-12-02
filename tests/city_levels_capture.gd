extends "res://tests/city_models_capture.gd"
## Recette visuelle du lot 2 bis de la Ville v2 : niveaux des bâtiments lisibles d’un coup d’œil et
## signature visuelle forte. Captures 430 × 932, rangées dans le dossier passé en argument :
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/city_levels_capture.gd -- docs/ville-v2/lot-2-bis
## Le script relève aussi les appels de rendu des vues de cité (fichier appels-de-rendu.txt).

const LEVEL_STEPS := [
	["L’abri", "Un seul volume sous un pan de cuivre vert-de-gris, l’alambic dehors."],
	["La cheminée", "L’atelier monte et s’élargit : cheminée de brique et auvent rayé."],
	["L’étage", "Un laboratoire à colombages à l’étage, un séchoir à herbes dans la cour."],
	["Pierre et laiton", "Pierre de taille, athanor de brique, bannière et enseigne pendue."],
	["La tour de l’alchimiste", "Une tour à bulbe domine le quartier ; fioles et lanternes allumées."],
]

var _draw_calls: Array[String] = []


func _run() -> void:
	var folder := _screenshot_dir()
	root.size = PHONE
	root.content_scale_size = PHONE
	await process_frame
	# Modes d’atelier : « planches » (trois planches des familles) ou « famille <id> » (gros plan I à V).
	var mode: Array = OS.get_cmdline_user_args().slice(1)
	if mode.size() > 0 and mode[0] == "planches":
		for page in 3:
			await _family_rows(folder, page)
		_finish("planches des familles (lot 2 bis)", ["lot2bis"])
		return
	if mode.size() > 1 and mode[0] == "famille":
		for kind: String in mode.slice(1):
			await _family_close_up(folder, kind)
		_finish("gros plans de familles (lot 2 bis)", ["lot2bis"])
		return
	await _level_views(folder)
	if not folder.is_empty():
		await _catalogue(folder, 1)
		await _catalogue(folder, 5)
		for page in 3:
			await _family_rows(folder, page)
		var report := FileAccess.open(folder.path_join("appels-de-rendu.txt"), FileAccess.WRITE)
		report.store_string("\n".join(_draw_calls) + "\n")
		report.close()
	_finish("captures des niveaux de la cité (lot 2 bis)", ["lot2bis"])


func _count_draws(view: String) -> void:
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var objects := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	var line := "%s : %d appels de rendu, %d objets" % [view, draws, objects]
	_draw_calls.append(line)
	print(line)


## Cité de jeu : grande cité dézoomée, place marchande, rue de la Futaie et atelier I à V (même caméra
## que docs/ville-v2/lot-2/atelier-niveaux.png).
func _level_views(folder: String) -> void:
	var game := Game.instantiate()
	game.save_folder = _test_folder.path_join("lot2bis")
	root.add_child(game)
	game.set_process(false)
	await process_frame
	_press(game, "Jouer sans le guide")
	var stage = game.city.stage
	var world = game.world
	world.levels = {"futaie": 5, "serre": 5, "atelier": 5, "academie": 5}
	for lot: String in GRAND_CITY:
		world.lots[lot] = GRAND_CITY[lot][0]
		world.lot_levels[lot] = GRAND_CITY[lot][1]
	game.render(true)
	for lot: String in GRAND_CITY:
		_expect(int(stage._settlement[lot].get_meta("rank", 0)) == int(GRAND_CITY[lot][1]),
			"Le lot %s porte le modèle de son niveau" % lot)
	_hide_hud(game, stage)
	stage.set_camera_view(Vector3(2, 0, 9), 52.0)
	await _capture(folder, "grande-cite")
	_count_draws("grande-cite")
	stage.set_camera_view(Vector3(14.0, 0, 3.2), 14.0)
	await _capture(folder, "place-marchande")
	_count_draws("place-marchande")
	stage.set_camera_view(Vector3(0.1, 0, 5.4), 15.4)
	await _capture(folder, "rue-de-la-futaie")
	_count_draws("rue-de-la-futaie")
	var frames: Array[Image] = []
	for rank in range(1, 6):
		world.levels["atelier"] = rank
		game.render(true)
		_hide_hud(game, stage)
		_expect(int(stage._settlement["atelier"].get_meta("rank", 0)) == rank, "L’atelier passe au niveau %d" % rank)
		stage.set_camera_view(Layout.SITES["atelier"]["position"] + Vector3(-0.35, 0, 0.25), stage.MIN_ZOOM)
		await _capture(folder, "atelier-niveau-%d" % rank)
		if not folder.is_empty():
			frames.append(Image.load_from_file(folder.path_join("atelier-niveau-%d.png" % rank)))
	game.free()
	if frames.size() == 5:
		await _atelier_sheet(folder, frames)


## Catalogue aéré : les monuments du niveau V et leurs symboles ne débordent plus sur la rangée voisine.
func _catalogue_spot(i: int) -> Vector3:
	var column := 1 if i == 12 else i % 3
	var row := i / 3
	return SCREEN_RIGHT.normalized() * (column - 1) * 4.7 + SCREEN_DOWN.normalized() * (row - 2) * 7.0


func _catalogue(folder: String, rank: int) -> void:
	var kit := Kit.new()
	var studio := _studio(15.6, _catalogue_spot(7) + Vector3(0, 1.9, 0) + SCREEN_DOWN.normalized() * 0.4)
	var labels: Array[Label] = []
	for i in Trades.FAMILIES.size():
		_family(studio, kit, Trades.FAMILIES[i], rank, _catalogue_spot(i))
	await process_frame
	var camera := root.get_camera_3d()
	for i in Trades.FAMILIES.size():
		var kind: String = Trades.FAMILIES[i]
		var point := camera.unproject_position(_catalogue_spot(i) + Vector3(0, 0, 1.3))
		labels.append(_caption(NAMES[kind], point + Vector2(-48, 0), 13))
	labels.append(_caption("Catalogue du bourg · niveau %s" % ["I", "II", "III", "IV", "V"][rank - 1], Vector2(18, 14), 22))
	await _capture(folder, "catalogue-niveau-%d" % rank)
	for label in labels:
		label.free()
	studio.free()


## Gros plan d’une famille : I et II en haut, III et IV au milieu, V en bas.
func _family_close_up(folder: String, kind: String) -> void:
	var kit := Kit.new()
	var right := SCREEN_RIGHT.normalized()
	var down := SCREEN_DOWN.normalized()
	var spots := [right * -1.7 + down * -5.2, right * 1.7 + down * -5.2, right * -1.7 + down * 0.2,
		right * 1.7 + down * 0.2, down * 5.6]
	var studio := _studio(7.0, down * 0.4 + Vector3(0, 1.6, 0))
	for rank in range(1, 6):
		_family(studio, kit, kind, rank, spots[rank - 1])
	var label := _caption(NAMES[kind], Vector2(14, 10), 20)
	await _capture(folder, "gros-plan-%s" % kind)
	label.free()
	studio.free()


## Planche de quatre familles, niveaux I à V de gauche à droite, même lumière que le catalogue.
func _family_rows(folder: String, page: int) -> void:
	var kit := Kit.new()
	var kinds: Array[String] = []
	for i in range(1 + page * 4, 5 + page * 4):
		kinds.append(Trades.FAMILIES[i])
	var right := SCREEN_RIGHT.normalized()
	var down := SCREEN_DOWN.normalized()
	var spot := func(row: int, rank: int) -> Vector3:
		return right * (rank - 3) * 3.15 + down * (row - 1.5) * 8.0
	var studio := _studio(16.4, down * 0.9 + Vector3(0, 2.4, 0))
	for row in kinds.size():
		for rank in range(1, 6):
			_family(studio, kit, kinds[row], rank, spot.call(row, rank))
	await process_frame
	var camera := root.get_camera_3d()
	var labels: Array[Label] = []
	for row in kinds.size():
		var point := camera.unproject_position(spot.call(row, 1) + down * 1.25)
		labels.append(_caption(NAMES[kinds[row]], Vector2(10, point.y + 4), 15))
	for rank in range(1, 6):
		var point := camera.unproject_position(spot.call(kinds.size() - 1, rank) + down * 1.25)
		labels.append(_caption(["I", "II", "III", "IV", "V"][rank - 1], Vector2(point.x - 6, PHONE.y - 34), 18))
	labels.append(_caption("Niveaux I à V · %d / 3" % (page + 1), Vector2(14, 10), 20))
	await _capture(folder, "familles-%d" % (page + 1))
	for label in labels:
		label.free()
	studio.free()


## Planche « L’atelier au fil des niveaux » : même caméra, même cadrage que la planche du lot 2.
func _atelier_sheet(folder: String, frames: Array[Image]) -> void:
	var page := ColorRect.new()
	page.color = Color("#17292d")
	page.size = Vector2(PHONE)
	root.add_child(page)
	var heading := Ui.label("L’atelier au fil des niveaux", 22, Color("#f3e6c6"), true)
	heading.position = Vector2(20, 22)
	page.add_child(heading)
	for i in frames.size():
		# Même caméra que la planche du lot 2, cadrage élargi : la tour du niveau V tient dans la vignette.
		var crop := frames[i].get_region(Rect2i(110, 0, 312, 500))
		crop.resize(106, 170, Image.INTERPOLATE_LANCZOS)
		var picture := TextureRect.new()
		picture.texture = ImageTexture.create_from_image(crop)
		picture.position = Vector2(16, 70 + i * 172)
		page.add_child(picture)
		var rank := Ui.label("Niveau %s" % ["I", "II", "III", "IV", "V"][i], 13, Color("#d8b46a"))
		rank.position = Vector2(140, 90 + i * 172)
		page.add_child(rank)
		var title := Ui.label(LEVEL_STEPS[i][0], 18, Color("#f3e6c6"), true)
		title.position = Vector2(140, 112 + i * 172)
		page.add_child(title)
		var note := Ui.label(LEVEL_STEPS[i][1], 13, Color("#c9d3cf"), false, true)
		note.position = Vector2(140, 142 + i * 172)
		note.size = Vector2(276, 60)
		page.add_child(note)
	await _capture(folder, "atelier-niveaux")
	page.free()
