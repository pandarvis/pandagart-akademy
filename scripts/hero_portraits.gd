extends RefCounted
## Portraits carrés de 320 px (vignettes dès 56 px) et illustrations entières 768 × 1152 des héros.
## Les fichiers viennent de tools/hero_illustrations.gd, à partir des originaux anime de art/heros-anime.

const Catalog = preload("res://scripts/army_catalog.gd")
const Ui = preload("res://scripts/ui.gd")
const Portraits = preload("res://scripts/hero_portraits.gd")
const FALLBACK: Texture2D = preload("res://assets/heroes/portrait_manquant.svg")
const PICTURE_SHADER: Shader = preload("res://scripts/hero_picture.gdshader")
const PORTRAIT_PATHS := ["res://assets/heroes/portraits/%s.webp", "res://assets/heroes/%s.svg"]
const ILLUSTRATION_PATH := "res://assets/heroes/illustrations/%s.webp"
const SOURCE_SIZE := Vector2i(1024, 1536)
## Cadre carré du portrait dans l’original 1024 × 1536 : visage centré, coiffe et haut du buste compris.
## Les héros anime sont en pied : leur visage fait ~120 px, d’où des cadres de 300 à 340 px.
const FACES := {
	"agathe": Rect2i(435, 70, 300, 300),
	"aubin": Rect2i(500, 55, 340, 340),
	"bastien": Rect2i(240, 265, 320, 320),
	"constance": Rect2i(375, 205, 310, 310),
	"flamme": Rect2i(340, 90, 330, 330),
	"givre": Rect2i(350, 55, 300, 300),
	"izel": Rect2i(330, 120, 300, 300),
	"ombre": Rect2i(470, 245, 340, 340),
	"runes": Rect2i(275, 95, 300, 300),
	"silve": Rect2i(330, 240, 320, 320),
	"vie": Rect2i(390, 330, 320, 320),
	"ysee": Rect2i(315, 260, 300, 300),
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
	# Source normalisée de l’éclat (un objet magique de l’original anime, loin du visage),
	# teinte du motif peint et forme (braise, gravure, feuille).
	const MOTIFS := {
		"flamme": [Vector2(.77,.15), Color("#ffb55b"), 0], # boule de feu dans la main
		"runes": [Vector2(.85,.16), Color("#ffe39c"), 1], # cercle de runes sous la main
		"vie": [Vector2(.48,.83), Color("#c4ffac"), 2], # pousses lumineuses sous la paume
		"givre": [Vector2(.70,.10), Color("#8eeaff"), 1], # éclats de givre autour de l’étoile
		"ombre": [Vector2(.26,.46), Color("#dfafff"), 1], # garde de la rapière
		"agathe": [Vector2(.40,.50), Color("#f6d58e"), 1], # trousseau de clés
		"silve": [Vector2(.78,.21), Color("#ffc98a"), 0], # gerbe d’étincelles sur le bouclier
		"izel": [Vector2(.66,.11), Color("#e4fc83"), 2], # fioles levées
		"bastien": [Vector2(.64,.24), Color("#f8d295"), 1], # lentille de la longue-vue
		"constance": [Vector2(.30,.11), Color("#ffad94"), 1], # fanion brodé
		"aubin": [Vector2(.23,.54), Color("#f2c489"), 1], # sceau de cire suspendu
		"ysee": [Vector2(.81,.13), Color("#ffe493"), 1], # chouette en vol
	}
	var _hero_id := ""
	var _has_illustration := false
	var _breath := 0.0
	var _seconds := 0.0
	var _tick := 0.0
	var _scroll: ScrollContainer
	var _paused := false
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
		_hero_id = hero_id
		texture = Portraits.illustration_for(hero_id)
		_has_illustration = texture != null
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
		var motif: Array = MOTIFS.get(_hero_id, [])
		if not motif.is_empty() and _has_illustration:
			_material.set_shader_parameter("motif_center", motif[0])
			_material.set_shader_parameter("motif_tint", motif[1])
			_material.set_shader_parameter("motif_kind", motif[2])
			_material.set_shader_parameter("face", focus)
		else:
			set_process(false)
			return
		var ancestor := get_parent()
		while ancestor != null and not ancestor is ScrollContainer:
			ancestor = ancestor.get_parent()
		_scroll = ancestor as ScrollContainer
		if _scroll != null:
			_scroll.get_v_scroll_bar().value_changed.connect(func(_value: float) -> void: _visibility())
		visibility_changed.connect(_visibility)
		_visibility.call_deferred()


	func ambient_active() -> bool:
		return is_processing() and _seconds < 8.0 and _material != null


	func _visibility() -> void:
		if _material == null:
			return
		var visible_here := is_visible_in_tree() and not _paused and grey < .01
		if visible_here and _scroll != null:
			visible_here = get_global_rect().intersects(_scroll.get_global_rect())
		if visible_here and Ui.Motion.has_movement() and not Ui.Motion.power_saving():
			if not is_processing():
				_seconds = 0.0
			set_process(true)
		else:
			_rest()


	func _notification(what: int) -> void:
		if what == NOTIFICATION_APPLICATION_PAUSED:
			_paused = true
			_rest()
		elif what == NOTIFICATION_APPLICATION_RESUMED:
			_paused = false
			_visibility()


	func _rest() -> void:
		set_process(false)
		_breath = 0.0
		if _material != null:
			_material.set_shader_parameter("motif_energy", 0.0)
		queue_redraw()


	func _process(delta: float) -> void:
		if _material == null:
			return
		_tick += delta
		if _tick < 1.0 / 20.0:
			return
		if not Ui.Motion.has_movement() or Ui.Motion.power_saving() or grey > .01:
			_rest()
			return
		_seconds += _tick
		_tick = 0.0
		if _seconds >= 8.0:
			_rest()
			return
		var envelope := smoothstep(0.0, .35, _seconds) * (1.0 - smoothstep(7.0, 8.0, _seconds))
		_breath = (.5 - .5 * cos(_seconds * TAU / 4.0)) * envelope
		_material.set_shader_parameter("motif_phase", _seconds)
		_material.set_shader_parameter("motif_energy", envelope)
		queue_redraw()


	func source_rect() -> Rect2:
		if texture == null or size.x <= 0.0 or size.y <= 0.0:
			return Rect2()
		var full := texture.get_size()
		var scale := maxf(size.x / full.x, size.y / full.y) * maxf(1.0, zoom) * (1.0 + _breath * .026)
		var region := size / scale
		var drift := Vector2(sin(_seconds * 1.6) * 2.8, -2.0) * _breath / scale
		var origin := (focus * full - region * anchor + drift).clamp(Vector2.ZERO, full - region)
		return Rect2(origin, region)


	func _draw() -> void:
		if texture == null:
			return
		var points := Ui.point_scale(self)
		_material.set_shader_parameter("rect_size", size)
		_material.set_shader_parameter("radius", minf(minf(size.x, size.y) * 0.5, radius_points / points))
		_material.set_shader_parameter("fade_from", size.y * fade_from if fade_from < 1.0 else 1.0e6)
		draw_texture_rect_region(texture, Rect2(Vector2.ZERO, size), source_rect())


