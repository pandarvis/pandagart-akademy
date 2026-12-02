extends SceneTree
## Capture la scène jouable à des instants déterministes. Les images du GIF sont optionnelles.
const City = preload("res://ville/prototype.gd")
const DEST := "res://ville/maquettes/"
const FPS := 15
const FRAMES := 105
var city: City

func _initialize() -> void:
	call_deferred("_run")

func _view(at: Vector3, direction: Vector3, span: float) -> void:
	city.center=at
	city.bearing=direction
	city.width=span
	city._place()

func _photo(time: float, path: String) -> bool:
	city.clock=time
	city._sample_life()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if img.get_size()!=Vector2i(430,932) or img.save_png(path)!=OK:
		push_error("Échec du rendu 430 × 932 pour "+path)
		return false
	return true

func _run() -> void:
	city=preload("res://ville/prototype.tscn").instantiate()
	root.add_child(city)
	var farms:="--cultures" in OS.get_cmdline_user_args()
	city.preset(3 if farms else 2)
	if farms: city._district_view("cultures")
	city.set_process(false)
	var frames_dir:=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--images-animation="):
			frames_dir=arg.trim_prefix("--images-animation=")
	if not frames_dir.is_empty() and DirAccess.make_dir_recursive_absolute(frames_dir)!=OK:
		push_error("Dossier d’images inaccessible")
		quit(1)
		return
	if not city._can_animate():
		push_error("Ce rendu de la vie nécessite les animations actives.")
		quit(1)
		return
	if farms:
		if not await _photo(21.0,DEST+"quartier-cultures.png"):
			quit(1)
			return
		if not frames_dir.is_empty():
			# Un cycle de 48 secondes, accéléré quatre fois pour la planche animée.
			for i in 12*FPS:
				if not await _photo(21.0+4.0*i/FPS,frames_dir.path_join("%03d.png"%i)):
					quit(1)
					return
		print("Quartier agricole capturé, photogrammes : ",12*FPS if not frames_dir.is_empty() else 0)
		quit()
		return
	city._street_view()
	if not await _photo(.63,DEST+"rue-vivante.png"):
		quit(1)
		return
	if not frames_dir.is_empty():
		for i in FRAMES:
			if not await _photo(.15+float(i)/FPS,frames_dir.path_join("%03d.png"%i)):
				quit(1)
				return
	_view(Vector3(-17.71,1.42,10.05),Vector3(.86,.75,-.53),5.2)
	if not await _photo(1.28,DEST+"forge-en-activite.png"):
		quit(1)
		return
	print("Deux portraits Godot en 430 × 932. Photogrammes demandés : ",FRAMES if not frames_dir.is_empty() else 0)
	quit()
