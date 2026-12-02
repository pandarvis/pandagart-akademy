extends SceneTree
## Depuis la racine : godot --audio-driver Dummy --path . --script res://ville/catalogue.gd -- --serve
## Les planches sont des composites des deux parcelles rendues par le moteur.
const Model = preload("res://ville/atelier_modele.gd")
const Place = preload("res://ville/paysage.gd")
const Plots = preload("res://ville/parcelles.gd")
const Batch = preload("res://ville/assemblage.gd")
const Page = preload("res://ville/catalogue_planche.gd")
const DEST := "res://ville/maquettes/"
const VIEW := Vector3(.66, .72, 1.16)
var studio := SubViewport.new()
var stage := Node3D.new()
var camera := Camera3D.new()
var models := Model.new()
var plots := Plots.new(models, Place.new(models))
var batch := Batch.new()
var pictures := {}

func _initialize() -> void:
	AudioServer.set_bus_mute(0, true)
	call_deferred("_run")

func _run() -> void:
	if plots == null:
		push_error("Les modèles de parcelles sont indisponibles.")
		quit(1)
		return
	studio.size = Vector2i(640, 640)
	studio.own_world_3d = true
	studio.transparent_bg = true
	studio.msaa_3d = Viewport.MSAA_4X
	studio.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(studio)
	studio.add_child(stage)
	stage.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#30454b")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#bec6da")
	env.ambient_light_energy = .62
	world.environment = env
	stage.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -34, 0)
	sun.light_energy = .78
	sun.light_color = Color("#eee0cc")
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 36
	stage.add_child(sun)
	for kind: String in Page.NAMES:
		if not await _photograph(kind):
			quit(1)
			return
	studio.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for i in Page.GROUPS.size():
		if not await _export(i, 1, DEST + "catalogue-" + Page.GROUPS[i][1] + ".png"):
			quit(1)
			return
	if not await _export(-1, 4, "res://ville/catalogue-hd.png"):
		quit(1)
		return
	if not await _export(-1, 1, DEST + "catalogue.png"):
		quit(1)
		return
	models.free()
	quit()

func _photograph(kind: String) -> bool:
	var pair: Array[Node3D] = []
	var bounds := Rect2()
	var first := true
	camera.position = VIEW.normalized() * 18
	camera.look_at(Vector3.ZERO)
	# Mesure la silhouette réelle des deux niveaux dans le repère de la caméra.
	for rank: int in [1, 5]:
		var lot := Node3D.new()
		stage.add_child(lot)
		if kind == "academie":
			plots.academy(lot, rank)
		else:
			plots.plot(lot, kind, rank)
		batch.combine(lot)
		var rendered: MeshInstance3D = lot.get_child(0)
		var vertices: PackedVector3Array = rendered.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for vertex in vertices:
			var projected := Vector2(vertex.dot(camera.basis.x), vertex.dot(camera.basis.y))
			if first:
				bounds = Rect2(projected, Vector2.ZERO)
				first = false
			else:
				bounds = bounds.expand(projected)
		lot.visible = false
		pair.append(lot)
	var center := bounds.get_center()
	camera.position += camera.basis.x * center.x + camera.basis.y * center.y
	camera.size = maxf(bounds.size.x, bounds.size.y) * 1.075
	var textures: Array[ImageTexture] = []
	for lot in pair:
		lot.visible = true
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var shot := studio.get_texture().get_image()
		var occupied := shot.get_used_rect()
		if occupied.size.x < 32 or occupied.size.y < 32 or not Rect2i(1, 1, 638, 638).encloses(occupied):
			push_error("Silhouette vide ou tronquée pour %s : %s" % [kind, occupied])
			return false
		shot.fix_alpha_edges()
		shot.generate_mipmaps()
		textures.append(ImageTexture.create_from_image(shot))
		lot.visible = false
	pictures[kind] = textures
	for lot in pair:
		lot.free()
	return true

func _export(group: int, magnification: int, file: String) -> bool:
	var canvas := SubViewport.new()
	canvas.disable_3d = true
	canvas.size = Vector2i(430, 932) * magnification
	canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(canvas)
	var sheet := Page.new()
	sheet.group = group
	sheet.pictures = pictures
	sheet.zoom = magnification
	canvas.add_child(sheet)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var result := canvas.get_texture().get_image().save_png(file)
	canvas.free()
	if result != OK:
		push_error("Écriture impossible de %s (%s)" % [file, error_string(result)])
		return false
	print(file, " ", Vector2i(430, 932) * magnification)
	return true
