extends SceneTree
## Aperçu : godot --path . --script res://tools/hero_sheet.gd
## Export : godot --path . --script res://tools/hero_sheet.gd -- --export

const EXPORT_PATH := "res://build/hero_sheet.png"


class Plate extends Node2D:
	const Catalog = preload("res://scripts/army_catalog.gd")
	const Portraits = preload("res://scripts/hero_portraits.gd")
	const TITLE_FONT = preload("res://assets/CormorantGaramond.ttf")
	const BODY_FONT = preload("res://assets/InstrumentSans.ttf")

	const COLUMNS := 4
	const GAP := 16
	const MARGIN := 24
	const HEADER := 106
	const PORTRAIT := 320
	const THUMBNAIL := 64
	const CARD_HEIGHT := PORTRAIT + 88
	const FACTION_COLORS := {
		"aube": Color("#aabc9a"),
		"cendres": Color("#daa38e"),
		"humains": Color("#debb8a"),
	}

	var textures: Dictionary = {}


	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		for hero_id in Catalog.HEROES:
			textures[hero_id] = Portraits.texture_for(hero_id)


	static func sheet_size() -> Vector2i:
		var columns := mini(COLUMNS, Catalog.HEROES.size())
		var rows := ceili(float(Catalog.HEROES.size()) / COLUMNS)
		return Vector2i(MARGIN * 2 + columns * (PORTRAIT + GAP) - GAP,
			HEADER + rows * (CARD_HEIGHT + GAP) - GAP + MARGIN)


	func _draw() -> void:
		var size := Vector2(sheet_size())
		draw_rect(Rect2(Vector2.ZERO, size), Color("#15252a"))
		draw_string(BODY_FONT, Vector2(MARGIN, 33), "PANDAGART AKADEMY", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#b4bfa7"))
		draw_string(TITLE_FONT, Vector2(MARGIN - 1, 76), "Portraits des héros", HORIZONTAL_ALIGNMENT_LEFT, -1, 50, Color("#f1e4c9"))
		var scale_label := "Fiche 320 px  /  Vignette 64 px"
		var scale_width := BODY_FONT.get_string_size(scale_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		draw_string(BODY_FONT, Vector2(size.x - MARGIN - scale_width, 73), scale_label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#b4bfa7"))
		draw_line(Vector2(MARGIN, 89), Vector2(size.x - MARGIN, 89), Color("#66796e"))

		# La rangée courte en haut permet de comparer les trois héros de l’Aube d’un regard.
		var first_row := (Catalog.HEROES.size() - 1) % COLUMNS + 1
		var index := 0
		for hero_id in Catalog.HEROES:
			var row := 0
			var column := index
			var row_length := first_row
			if index >= first_row:
				row = 1 + floori(float(index - first_row) / COLUMNS)
				column = (index - first_row) % COLUMNS
				row_length = COLUMNS
			var row_width := row_length * (PORTRAIT + GAP) - GAP
			var at := Vector2((size.x - row_width) * 0.5 + column * (PORTRAIT + GAP),
				HEADER + row * (CARD_HEIGHT + GAP))
			_draw_card(at, textures[hero_id], Catalog.HEROES[hero_id])
			index += 1


	func _draw_card(at: Vector2, portrait: Texture2D, hero: Dictionary) -> void:
		var faction: String = hero["faction"]
		var accent: Color = FACTION_COLORS.get(faction, Color("#cbc2ab"))
		draw_rect(Rect2(at, Vector2(PORTRAIT, CARD_HEIGHT)), Color("#26383b"))
		draw_texture_rect(portrait, Rect2(at, Vector2(PORTRAIT, PORTRAIT)), false)
		draw_line(at + Vector2(0, PORTRAIT), at + Vector2(PORTRAIT, PORTRAIT), accent)
		draw_string(TITLE_FONT, at + Vector2(13, 354), hero["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("#f1e4c9"))
		draw_string(BODY_FONT, at + Vector2(14, 381), Catalog.FACTIONS[faction]["name"],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, accent)
		draw_texture_rect(portrait, Rect2(at + Vector2(PORTRAIT - THUMBNAIL - 12, PORTRAIT + 12),
			Vector2(THUMBNAIL, THUMBNAIL)), false)


func _initialize() -> void:
	_open.call_deferred()


func _open() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("La planche nécessite le rendu graphique. Relancez la commande sans --headless.")
		quit(1)
		return

	var sheet := SubViewport.new()
	sheet.size = Plate.sheet_size()
	sheet.disable_3d = true
	sheet.render_target_update_mode = SubViewport.UPDATE_ONCE
	root.add_child(sheet)
	sheet.add_child(Plate.new())

	root.title = "Pandagart Akademy — Portraits des héros"
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = sheet.size.min(DisplayServer.screen_get_usable_rect().size - Vector2i(64, 96))
	var preview := TextureRect.new()
	preview.texture = sheet.get_texture()
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	root.add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	if "--export" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		var error := DirAccess.make_dir_recursive_absolute("res://build")
		if error == OK:
			error = sheet.get_texture().get_image().save_png(EXPORT_PATH)
		if error == OK:
			print("Planche exportée — ", ProjectSettings.globalize_path(EXPORT_PATH))
		else:
			printerr("Échec de l’export de la planche — ", error_string(error))
		quit(0 if error == OK else 1)
