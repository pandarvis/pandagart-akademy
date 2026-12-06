extends SceneTree
## Régénère les illustrations et portraits des héros à partir des originaux anime de art/heros-anime.
## godot --headless --audio-driver Dummy --path . --script res://tools/hero_illustrations.gd
## Puis : godot --headless --audio-driver Dummy --path . --import

const Portraits = preload("res://scripts/hero_portraits.gd")
## Cadres des portraits : table Portraits.FACES, partagée avec le recadrage des illustrations en jeu.
const FACES := Portraits.FACES
const SOURCE := "res://art/heros-anime/%s.png"
const ILLUSTRATION := Portraits.ILLUSTRATION_PATH
const PORTRAIT := "res://assets/heroes/portraits/%s.webp"
const SOURCE_SIZE := Portraits.SOURCE_SIZE
const ILLUSTRATION_SIZE := Vector2i(768, 1152)
const PORTRAIT_SIZE := 320
const QUALITY := 0.85


func _init() -> void:
	var failures := 0
	for folder in [ILLUSTRATION.get_base_dir(), PORTRAIT.get_base_dir()]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for id: String in FACES:
		var original := Image.load_from_file(ProjectSettings.globalize_path(SOURCE % id))
		if original == null or original.get_size() != SOURCE_SIZE:
			push_error("Original absent ou de taille inattendue : " + id)
			failures += 1
			continue
		original.convert(Image.FORMAT_RGB8)
		var whole := original.duplicate() as Image
		whole.resize(ILLUSTRATION_SIZE.x, ILLUSTRATION_SIZE.y, Image.INTERPOLATE_LANCZOS)
		var frame: Rect2i = FACES[id]
		if not Rect2i(Vector2i.ZERO, SOURCE_SIZE).encloses(frame) or frame.size.x != frame.size.y:
			push_error("Cadre de portrait invalide : " + id)
			failures += 1
			continue
		var face := original.get_region(frame)
		face.resize(PORTRAIT_SIZE, PORTRAIT_SIZE, Image.INTERPOLATE_LANCZOS)
		for pair in [[whole, ILLUSTRATION % id], [face, PORTRAIT % id]]:
			var error: Error = pair[0].save_webp(ProjectSettings.globalize_path(pair[1]), true, QUALITY)
			if error != OK:
				push_error("Écriture impossible : %s (%s)" % [pair[1], error_string(error)])
				failures += 1
		print("%s · portrait %s" % [id, frame])
	quit(1 if failures > 0 else 0)
