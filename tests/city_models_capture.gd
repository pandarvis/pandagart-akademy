extends "res://tests/support/ui_test.gd"
## Recette visuelle du lot 2 de la Ville v2 (modèles des 13 familles, kit de matériaux, maisons variées).
## Captures 430 × 932, rangées dans le dossier passé en argument :
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/city_models_capture.gd -- docs/ville-v2/lot-2
## Sans dossier (ou en headless), le script vérifie seulement que la cité pose les modèles de rang.

const Game = preload("res://main.tscn")
const World = preload("res://scripts/world.gd")
const Ui = preload("res://scripts/ui.gd")
const Layout = preload("res://scripts/city_layout.gd")
const Palette = preload("res://scripts/city_palette.gd")
const Kit = preload("res://scripts/city_kit.gd")
const Trades = preload("res://scripts/city_trades.gd")
const Architecture = preload("res://scripts/city_architecture.gd")
const CityStage = preload("res://scripts/city_stage.gd")
const PHONE := Vector2i(430, 932)
## Axes de l’écran posés au sol pour la caméra de rue : vers la droite, et vers le bas de l’image.
const SCREEN_RIGHT := Vector3(1.0, 0, -0.38)
const SCREEN_DOWN := Vector3(0.38, 0, 1.0)
## Plan des lots de la grande cité : bâtiment et rang, pour montrer les cinq paliers côte à côte.
const GRAND_CITY := {
	"clos": ["jardin", 4], "rives": ["carriere", 3], "estacade": ["scierie", 5], "coteau": ["observatoire", 4],
	"porte": ["marche", 5], "belvedere": ["infirmerie", 2], "halles": ["grenier", 4], "remparts": ["mur", 2],
	"bosquet": ["bibliotheque", 5], "hauts": ["caserne", 2], "tours": ["ecurie", 2],
}
const NAMES := {
	"academie": "Académie", "maison": "Maison", "marche": "Marché", "grenier": "Grenier",
	"bibliotheque": "Bibliothèque", "observatoire": "Observatoire", "atelier": "Atelier d’alchimie",
	"forge": "Forge", "scierie": "Scierie", "carriere": "Carrière", "futaie": "Futaie",
	"serre": "Serre lunaire", "jardin": "Jardin des simples",
}


func _run() -> void:
	var folder := _screenshot_dir()
	root.size = PHONE
	root.content_scale_size = PHONE
	await process_frame
	await _city_views(folder)
	if not folder.is_empty():
		await _close_ups(folder)
		await _catalogue(folder, 1)
		await _catalogue(folder, 5)
	_finish("captures des modèles de la cité (lot 2)", ["lot2"])


## Cité de jeu : rue de la Futaie (caméra de rue.png), atelier I à V (atelier-niveaux.png), grande cité.
func _city_views(folder: String) -> void:
	var game := Game.instantiate()
	game.save_folder = _test_folder.path_join("lot2")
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
	# Interface masquée : seule la cité reste à l’image.
	_hide_hud(game, stage)
	stage.set_camera_view(Vector3(0.1, 0, 5.4), 15.4)
	await _capture(folder, "rue-de-la-futaie")
	stage.set_camera_view(Layout.OVERVIEW_CENTER + Vector3(0, 0, 6), stage.MAX_ZOOM)
	await _capture(folder, "grande-cite-plan")
	stage.set_camera_view(Vector3(2, 0, 9), 52.0)
	await _capture(folder, "grande-cite")
	stage.set_camera_view(Vector3(1.0, 0, 34.2), 12.5)
	await _capture(folder, "maisons-des-hauts")
	stage.set_camera_view(Vector3(-12.5, 0, 12.5), 14.0)
	await _capture(folder, "maisons-des-forges")
	stage.set_camera_view(Vector3(14.0, 0, 5.0), 14.0)
	await _capture(folder, "place-marchande")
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
	if frames.size() == 5:
		game.free()
		await _atelier_sheet(folder, frames)
		return
	game.free()


func _hide_hud(game: Control, stage: Control) -> void:
	for node: Node in game.get_children():
		if node is CanvasItem:
			(node as CanvasItem).visible = node.is_ancestor_of(stage)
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


const ATELIER_STEPS := [
	["Le premier établi", "L’étau et l’alambic partagent le même abri."],
	["Le col de cuivre", "Un tuyau coudé prolonge le bec de l’alambic."],
	["Le second établi", "À l’arrière, un autre établi s’ouvre sur la cour."],
	["Les trois fioles", "Trois fioles à col de laiton rejoignent l’établi de cour."],
	["Le lanterneau", "Une baie de verre éclaire l’atelier par le toit."],
]


## Planche « L’atelier au fil des niveaux » : même caméra, niveaux I à V (comme ville/maquettes/atelier-niveaux.png).
func _atelier_sheet(folder: String, frames: Array[Image]) -> void:
	var page := ColorRect.new()
	page.color = Color("#17292d")
	page.size = Vector2(PHONE)
	root.add_child(page)
	var heading := Ui.label("L’atelier au fil des niveaux", 22, Color("#f3e6c6"), true)
	heading.position = Vector2(20, 22)
	page.add_child(heading)
	for i in frames.size():
		var crop := frames[i].get_region(Rect2i(95, 150, 330, 360))
		crop.resize(156, 170, Image.INTERPOLATE_LANCZOS)
		var picture := TextureRect.new()
		picture.texture = ImageTexture.create_from_image(crop)
		picture.position = Vector2(16, 70 + i * 172)
		page.add_child(picture)
		var rank := Ui.label("Niveau %s" % ["I", "II", "III", "IV", "V"][i], 13, Color("#d8b46a"))
		rank.position = Vector2(190, 90 + i * 172)
		page.add_child(rank)
		var title := Ui.label(ATELIER_STEPS[i][0], 18, Color("#f3e6c6"), true)
		title.position = Vector2(190, 112 + i * 172)
		page.add_child(title)
		var note := Ui.label(ATELIER_STEPS[i][1], 13, Color("#c9d3cf"), false, true)
		note.position = Vector2(190, 142 + i * 172)
		note.size = Vector2(226, 60)
		page.add_child(note)
	await _capture(folder, "atelier-niveaux")
	page.free()


func _studio(width: float, center: Vector3) -> Node3D:
	var studio := Node3D.new()
	root.add_child(studio)
	var environment := WorldEnvironment.new()
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color("#6f8a88")
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Palette.LEVELS[4]["ambient"]
	sky.ambient_light_energy = 0.64
	environment.environment = sky
	studio.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-53, -44, 0)
	sun.light_color = Palette.LEVELS[4]["sun"]
	sun.light_energy = Palette.LEVELS[4]["energy"]
	sun.shadow_enabled = true
	studio.add_child(sun)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = width * float(PHONE.y) / float(PHONE.x)
	studio.add_child(camera)
	camera.position = center + CityStage.CAMERA_BEARING.normalized() * 40.0
	camera.look_at(center)
	camera.far = 90.0
	camera.make_current()
	return studio


func _family(parent: Node3D, kit: Kit, kind: String, rank: int, at: Vector3) -> void:
	var trades := Trades.new(kit)
	var holder := Node3D.new()
	holder.position = at
	parent.add_child(holder)
	if kind == "academie":
		var castle := Node3D.new()
		castle.scale = Vector3.ONE * 0.55
		holder.add_child(castle)
		Architecture.new(kit).academy(castle)
		trades.academy(castle, rank)
	else:
		trades.plot(holder, kind, rank, 0.0)
	kit.bake(holder)


func _caption(text: String, at: Vector2, size := 18) -> Label:
	var label := Ui.label(text, size, Color("#f3e6c6"), true)
	label.position = at
	label.add_theme_color_override("font_outline_color", Color("#1b2a2e"))
	label.add_theme_constant_override("outline_size", 6)
	root.add_child(label)
	return label


## Gros plans à lumière identique : maison, serre et forge, niveau I en haut, niveau V en bas.
func _close_ups(folder: String) -> void:
	for kind: String in ["maison", "serre", "forge"]:
		var kit := Kit.new()
		var studio := _studio(5.3, Vector3(0, 1.1, 0))
		_family(studio, kit, kind, 1, SCREEN_DOWN.normalized() * -3.5)
		_family(studio, kit, kind, 5, SCREEN_DOWN.normalized() * 3.0)
		var labels := [_caption(NAMES[kind], Vector2(20, 18), 26), _caption("Niveau I", Vector2(20, 64)),
			_caption("Niveau V", Vector2(20, 470))]
		await _capture(folder, "gros-plan-%s" % kind)
		for label: Label in labels:
			label.free()
		studio.free()


func _catalogue_spot(i: int) -> Vector3:
	var spacing := Vector2(4.3, 4.5)
	var column := i % 3
	var row := i / 3
	if i == 12:
		column = 1
	return SCREEN_RIGHT.normalized() * (column - 1) * spacing.x + SCREEN_DOWN.normalized() * (row - 2) * spacing.y


## Catalogue des 13 familles à un rang donné : silhouette, dominante et enseigne lisibles à l’aveugle.
func _catalogue(folder: String, rank: int) -> void:
	var kit := Kit.new()
	var studio := _studio(14.2, _catalogue_spot(7) + Vector3(0, 1.0, 0))
	var labels: Array[Label] = []
	for i in Trades.FAMILIES.size():
		_family(studio, kit, Trades.FAMILIES[i], rank, _catalogue_spot(i))
	await process_frame
	var camera := root.get_camera_3d()
	for i in Trades.FAMILIES.size():
		var kind: String = Trades.FAMILIES[i]
		var point := camera.unproject_position(_catalogue_spot(i) + Vector3(0, 0, 1.25))
		var label := _caption(NAMES[kind], point + Vector2(-60, 2), 13)
		labels.append(label)
	labels.append(_caption("Catalogue du bourg · niveau %s" % ["I", "II", "III", "IV", "V"][rank - 1], Vector2(18, 14), 22))
	await _capture(folder, "catalogue-niveau-%d" % rank)
	for label in labels:
		label.free()
	studio.free()
