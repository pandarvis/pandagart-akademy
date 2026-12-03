extends RefCounted
## Portraits carrés de 320 px (vignettes dès 56 px) et illustrations entières 768 × 1152 des héros.
## Les fichiers viennent de tools/hero_illustrations.gd, à partir des originaux de art/heros-v2.

const Catalog = preload("res://scripts/army_catalog.gd")
const Ui = preload("res://scripts/ui.gd")
const Portraits = preload("res://scripts/hero_portraits.gd")
const FALLBACK: Texture2D = preload("res://assets/heroes/portrait_manquant.svg")
const PICTURE_SHADER: Shader = preload("res://scripts/hero_picture.gdshader")
const PORTRAIT_PATHS := ["res://assets/heroes/portraits/%s.webp", "res://assets/heroes/%s.svg"]
const ILLUSTRATION_PATH := "res://assets/heroes/illustrations/%s.webp"
const SOURCE_SIZE := Vector2i(1024, 1536)
## Cadre carré du portrait dans l’original 1024 × 1536 : visage centré, front et haut du buste compris.
const FACES := {
	"agathe": Rect2i(226, 140, 380, 380),
	"aubin": Rect2i(250, 270, 400, 400),
	"bastien": Rect2i(344, 548, 340, 340),
	"constance": Rect2i(244, 350, 380, 380),
	"flamme": Rect2i(250, 320, 400, 400),
	"givre": Rect2i(220, 180, 440, 440),
	"izel": Rect2i(300, 280, 460, 460),
	"ombre": Rect2i(230, 224, 380, 380),
	"runes": Rect2i(90, 362, 380, 380),
	"silve": Rect2i(226, 256, 380, 380),
	"vie": Rect2i(324, 190, 400, 400),
	"ysee": Rect2i(276, 320, 400, 400),
}
## Coins des vignettes, en points : ceux des cartes et des panneaux de fiche.
const CORNER := 7.0


static func texture_for(hero_id: String) -> Texture2D:
	if Catalog.HEROES.has(hero_id):
		for pattern: String in PORTRAIT_PATHS:
			var portrait := _load(pattern % hero_id)
			if portrait != null:
				return portrait
	return FALLBACK


## Illustration entière, ou null si elle manque (l’appelant se replie alors sur le portrait).
static func illustration_for(hero_id: String) -> Texture2D:
	return _load(ILLUSTRATION_PATH % hero_id) if Catalog.HEROES.has(hero_id) else null


## Centre du visage dans l’illustration, en fraction de sa largeur et de sa hauteur.
static func face_focus(hero_id: String) -> Vector2:
	var frame: Rect2i = FACES.get(hero_id, Rect2i(SOURCE_SIZE.x / 4, SOURCE_SIZE.y / 6, SOURCE_SIZE.x / 2, SOURCE_SIZE.x / 2))
	return Vector2(frame.get_center()) / Vector2(SOURCE_SIZE)


## Vignette carrée aux coins arrondis, avec un filet discret de la couleur des cartes.
static func icon(hero_id: String, size_px: int, outline := Color("#bca783")) -> TextureRect:
	var image := Ui.texture_icon(texture_for(hero_id), size_px)
	round_corners(image, CORNER, outline)
	return image


static func round_corners(image: TextureRect, radius_points: float, outline := Color.TRANSPARENT) -> void:
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var material := ShaderMaterial.new()
	material.shader = PICTURE_SHADER
	material.set_shader_parameter("outline_color", outline)
	image.material = material
	var fit := func() -> void:
		var points := Ui.point_scale(image)
		var side := minf(image.size.x, image.size.y)
		material.set_shader_parameter("rect_origin", (image.size - Vector2.ONE * side) * 0.5)
		material.set_shader_parameter("rect_size", Vector2.ONE * side)
		material.set_shader_parameter("radius", minf(side * 0.5, radius_points / points))
		material.set_shader_parameter("outline_width", 1.0 / points if outline.a > 0.0 else 0.0)
	image.resized.connect(fit)
	Ui.point_layout(image, func(_points: float) -> void: fit.call())


## Niveaux de gris assombris (1) ou couleurs (0) d’une vignette ou d’une illustration de héros.
static func set_grey(picture: CanvasItem, amount: float) -> void:
	if picture is Illustration:
		(picture as Illustration).grey = amount
	elif picture.material is ShaderMaterial:
		(picture.material as ShaderMaterial).set_shader_parameter("grey", amount)


static func grey_of(picture: CanvasItem) -> float:
	if picture is Illustration:
		return (picture as Illustration).grey
	if picture.material is ShaderMaterial:
		var value: Variant = (picture.material as ShaderMaterial).get_shader_parameter("grey")
		return float(value) if value != null else 0.0
	return 0.0


static func _load(path: String) -> Texture2D:
	if ResourceLoader.exists(path, "Texture2D"):
		return ResourceLoader.load(path, "Texture2D") as Texture2D
	return null


## Illustration qui couvre son cadre en gardant le visage visible, avec un fondu bas facultatif.
class Illustration extends Control:
	var texture: Texture2D
	var focus := Vector2(0.5, 0.3)
	## Hauteur du visage dans le cadre, en fraction de la hauteur visible.
	var anchor := Vector2(0.5, 0.36)
	var zoom := 1.0:
		set(value):
			zoom = value
			queue_redraw()
	var radius_points := 0.0
	## Début du fondu, en fraction de la hauteur ; 1 = pas de fondu.
	var fade_from := 1.0
	## Niveaux de gris assombris : 1 pour un héros pas encore débloqué.
	var grey := 0.0:
		set(value):
			grey = value
			if _material != null:
				_material.set_shader_parameter("grey", grey)
	var _material: ShaderMaterial


	func setup(hero_id: String) -> void:
		texture = Portraits.illustration_for(hero_id)
		if texture == null:
			texture = Portraits.texture_for(hero_id)
			anchor = Vector2(0.5, 0.5)
		focus = Portraits.face_focus(hero_id)
		name = "Illustration_" + hero_id
		accessibility_name = Catalog.HEROES.get(hero_id, {}).get("name", "")


	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_material = ShaderMaterial.new()
		_material.shader = PICTURE_SHADER
		_material.set_shader_parameter("grey", grey)
		material = _material
		resized.connect(queue_redraw)


	func source_rect() -> Rect2:
		if texture == null or size.x <= 0.0 or size.y <= 0.0:
			return Rect2()
		var full := texture.get_size()
		var scale := maxf(size.x / full.x, size.y / full.y) * maxf(1.0, zoom)
		var region := size / scale
		var origin := (focus * full - region * anchor).clamp(Vector2.ZERO, full - region)
		return Rect2(origin, region)


	func _draw() -> void:
		if texture == null:
			return
		var points := Ui.point_scale(self)
		_material.set_shader_parameter("rect_size", size)
		_material.set_shader_parameter("radius", minf(minf(size.x, size.y) * 0.5, radius_points / points))
		_material.set_shader_parameter("fade_from", size.y * fade_from if fade_from < 1.0 else 1.0e6)
		draw_texture_rect_region(texture, Rect2(Vector2.ZERO, size), source_rect())


