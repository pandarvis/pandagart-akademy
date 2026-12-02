extends RefCounted
## Modèles des 13 familles du bourg, niveaux I à V (Ville v2 · lot 2, repris au lot 2 bis). Pièces en
## coordonnées locales de façade : +Z regarde la rue, -Z la cour. Le niveau se lit d’un coup d’œil :
##   I   petit bâtiment simple, un seul volume ;
##   II  volume principal plus haut ou plus large et premier ajout net (appentis, auvent, cheminée) ;
##   III un étage de plus et une annexe de cour ;
##   IV  matériaux nobles (pierre de taille, laiton), seconde annexe, bannière et enseigne pendue ;
##   V   monument du quartier : tour, flèche, dôme ou bulbe, bannières et lumière chaude.
## Chaque famille garde sa couleur de toit (Palette.FAMILIES « roof »), sa silhouette et son symbole de
## métier (city_signs.gd), deux fois plus grand qu’au lot 2, posé au faîte sur un mât. Un nœud
## « Animation » (méta « anim ») marque l’élément que le lot 5 animera ; il survit à la cuisson.

const Signs = preload("res://scripts/city_signs.gd")
const Architecture = preload("res://scripts/city_architecture.gd")
const Palette = preload("res://scripts/city_palette.gd")
const TIMBER := "#624d49"
const OAK := "#aa7e56"
const STONE := "#bbae9c"
const BRASS := "#c49b66"
const COPPER := "#99715b"
const IRON := "#505461"
const LEAF := "#577d66"
const WOOD := "#71554e"
const ROOF := "#40526c"
const FINIAL := "#c9a477"
const IRON_BRACKET := "#53474c"
## Pierre de taille et chaînes d’angle des rangs IV et V.
const NOBLE := "#d6cbb6"
const QUOIN := "#e8dfcc"
const PLINTH := "#8f8a84"
const DOOR := "#5a4438"
const STEP := "#b7aa94"
const PLANK := "#c29b61"
const BRICK := "#a65a3f"
const GILT := "#d69a45"
const CLOTH := "#efe2c4"
## Vitrages allumés : chaleur courante, puis lumière chaude du monument (rang V).
const LIT := "#efc98d"
const WARM := "#ffd690"
const EMBER := "#ff8a3c"
## Familles dessinées par ce module, Académie comprise (qui garde le château du jeu).
const FAMILIES: Array[String] = ["academie", "maison", "marche", "grenier", "bibliotheque", "observatoire",
	"atelier", "forge", "scierie", "carriere", "futaie", "serre", "jardin"]
## Azimut de la caméra de rue : l’enseigne se présente de trois quarts face à elle.
const CAMERA_YAW := 0.31
## Taille du symbole de métier (deux fois celle du lot 2).
const SIGN_SIZE := 2.0
## Parcelle : emprise au sol et retrait du modèle vers la cour.
const PLOT := Vector2(2.37, 1.96)
const MODEL_OFFSET := Vector3(0, 0.049, -0.04)

var m
var arch: Architecture
var signs: Signs


func _init(model) -> void:
	m = model
	arch = Architecture.new(m)
	signs = Signs.new(m)


func frame(parent: Node3D, at: Vector3, yaw := 0.0) -> Node3D:
	var part := Node3D.new()
	parent.add_child(part)
	part.position = at
	part.rotation.y = yaw
	return part


func beam(root: Node3D, a: Vector3, b: Vector3, thick: float, color: String) -> void:
	var axis := b - a
	var part: MeshInstance3D = m._box(root, (a + b) * 0.5, Vector3(thick, axis.length(), thick), color)
	part.quaternion = Quaternion(Vector3.UP, axis.normalized())


static func _at(values: Array, rank: int) -> float:
	return float(values[clampi(rank, 1, values.size()) - 1])


## Bâtiment complet sur sa parcelle (2,37 × 1,96) : socle, seuil, modèle, ancrage d’animation et symbole.
## site_yaw est l’orientation de la façade dans la cité, pour tourner le symbole vers la caméra.
func plot(root: Node3D, kind: String, rank: int, site_yaw := 0.0) -> Node3D:
	rank = clampi(rank, 1, 5)
	m._box(root, Vector3.DOWN * 0.020, Vector3(PLOT.x, 0.119, PLOT.y), "#7e826f")
	m._box(root, Vector3(0, 0.025, 1.0), Vector3(0.82, 0.09, 0.26), "#b4a893")
	var model := frame(root, MODEL_OFFSET)
	model.name = "Modele_" + kind
	model.set_meta(&"rank", rank)
	var crest := Vector3.ZERO
	match kind:
		"maison": crest = house(model, rank)
		"marche": crest = market(model, rank)
		"grenier": crest = granary(model, rank)
		"bibliotheque": crest = library(model, rank)
		"observatoire": crest = observatory(model, rank)
		"atelier": crest = workshop(model, rank)
		"forge": crest = smithy(model, rank)
		"scierie": crest = sawmill(model, rank)
		"carriere": crest = quarry(model, rank)
		"futaie": crest = woodcutters(model, rank)
		"serre": crest = greenhouse(model, rank)
		"jardin": crest = garden(model, rank)
	signs.mount(model, kind, crest, SIGN_SIZE, CAMERA_YAW - site_yaw, rank)
	_path(root, model)
	return model


## Dalles de pas japonais entre la porte et le seuil de la parcelle, quand la porte est décalée.
func _path(root: Node3D, model: Node3D) -> void:
	var door := model.find_child("Porte", true, false) as Node3D
	if door == null:
		return
	var at := MODEL_OFFSET + _offset_in(model, door)
	var start := Vector2(at.x, at.z + 0.24)
	var end := Vector2(0, 0.86)
	var steps := int(start.distance_to(end) / 0.17)
	for i in steps:
		var p := start.lerp(end, (i + 0.5) / maxf(steps, 1))
		if absf(p.x) < 0.30 and p.y > 0.80:
			continue
		var slab: MeshInstance3D = m._box(root, Vector3(p.x, 0.045, p.y), Vector3(0.15, 0.03, 0.12), "#b4a893")
		slab.rotation.y = 0.35 * sin(i * 1.7)


func _offset_in(model: Node3D, node: Node3D) -> Vector3:
	var pose := Transform3D.IDENTITY
	var current: Node = node
	while current != model and current is Node3D:
		pose = (current as Node3D).transform * pose
		current = current.get_parent()
	return pose.origin


# --- Pièces communes ---------------------------------------------------------------------------------

## Pavé posé au sol : (x, y0, z) est le centre de sa base.
func block(root: Node3D, x: float, y0: float, z: float, size: Vector3, color: String, glow := false) -> MeshInstance3D:
	return m._box(root, Vector3(x, y0 + size.y * 0.5, z), size, color, glow)


## Les pièces de couverture (cônes, dômes, pans) prennent le matériau ardoise du kit.
func _roofing(on: bool) -> void:
	if m.get("finish_hint") != null:
		m.finish_hint = &"ardoise" if on else &""


func cone(root: Node3D, base: Vector3, radius: float, height: float, color: String, sides := 8) -> MeshInstance3D:
	_roofing(true)
	var part: MeshInstance3D = m._cylinder(root, base + Vector3.UP * height * 0.5, 0.006, radius, height, color, sides)
	_roofing(false)
	return part


func pyramid(root: Node3D, base: Vector3, half: float, height: float, color: String) -> MeshInstance3D:
	var part := cone(root, base, half * 1.414, height, color, 4)
	part.rotation.y = PI / 4
	return part


## Toit carré évasé (pagode, tonnelle) : tronc de pyramide.
func flared(root: Node3D, base: Vector3, bottom: float, top: float, height: float, color: String) -> void:
	_roofing(true)
	var part: MeshInstance3D = m._cylinder(root, base + Vector3.UP * height * 0.5, top * 1.414, bottom * 1.414, height, color, 4)
	part.rotation.y = PI / 4
	_roofing(false)


## Coupole : demi-sphère posée sur base (hauteur height, rayon radius).
func dome(root: Node3D, base: Vector3, radius: float, height: float, color: String, sides := 12, glow := false) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radius = radius
	shape.height = height
	shape.is_hemisphere = true
	shape.radial_segments = sides
	shape.rings = 3
	_roofing(not glow)
	var part: MeshInstance3D = m._mesh(root, base, shape, color, glow)
	_roofing(false)
	return part


## Bulbe en oignon : collerette, panse et pointe. Renvoie le sommet.
func bulb(root: Node3D, base: Vector3, radius: float, color: String) -> Vector3:
	_roofing(true)
	m._cylinder(root, base + Vector3.UP * 0.05, radius * 0.72, radius * 0.78, 0.10, color, 8)
	m._solid(root, base + Vector3.UP * radius * 0.92, Vector3(radius * 2.1, radius * 1.65, radius * 2.1), color, 8)
	m._cylinder(root, base + Vector3.UP * radius * 2.05, 0.008, radius * 0.40, radius * 0.95, color, 8)
	_roofing(false)
	return base + Vector3.UP * radius * 2.52


## Toit à deux pans ; across tourne le faîtage vers la rue (long pan sur rue).
func gable(root: Node3D, base: Vector3, span: float, length: float, rise: float, roof: String, wall: String, across := false) -> void:
	if across:
		m._roof(frame(root, base, PI / 2), Vector3.ZERO, span, length, rise, roof, wall)
	else:
		m._roof(root, base, span, length, rise, roof, wall)


func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
	# Godot dessine les faces vues dans le sens horaire : le produit vectoriel pointe vers l’intérieur.
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var swap := b
		b = c
		c = swap
	for point: Vector3 in [a, b, c]:
		surface.set_normal(outward)
		surface.add_vertex(point)


## Prisme triangulaire : pignons d’un toit à un pan (haut côté -Z, bas côté +Z), base au centre.
func wedge(root: Node3D, base: Vector3, width: float, depth: float, rise: float, color: String) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := width * 0.5
	var hz := depth * 0.5
	for side: float in [-1.0, 1.0]:
		_triangle(surface, Vector3(side * hx, 0, -hz), Vector3(side * hx, 0, hz), Vector3(side * hx, rise, -hz), Vector3(side, 0, 0))
	var slope := Vector3(0, depth, rise).normalized()
	_triangle(surface, Vector3(-hx, rise, -hz), Vector3(hx, rise, -hz), Vector3(hx, 0, hz), slope)
	_triangle(surface, Vector3(-hx, rise, -hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz), slope)
	_triangle(surface, Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, rise, -hz), Vector3.FORWARD)
	_triangle(surface, Vector3(-hx, 0, -hz), Vector3(hx, rise, -hz), Vector3(-hx, rise, -hz), Vector3.FORWARD)
	m._mesh(root, base, surface.commit(), color, false)


## Pan unique qui descend vers +Z : base est le milieu de l’égout bas… au centre de la profondeur.
func shed_roof(root: Node3D, base: Vector3, width: float, depth: float, rise: float, color: String) -> void:
	_roofing(true)
	var slab: MeshInstance3D = m._box(root, base + Vector3.UP * (rise * 0.5 + 0.04),
		Vector3(width + 0.12, 0.07, Vector2(depth, rise).length() + 0.14), color)
	slab.rotation.x = atan2(rise, depth)
	_roofing(false)


## Appentis adossé à un mur : frame tourné pour que +Z sorte du mur. open laisse les côtés à claire-voie.
func lean_to(root: Node3D, at: Vector3, yaw: float, width: float, depth: float, low: float, high: float,
		wall: String, roof: String, open := false) -> Node3D:
	var shed := frame(root, at, yaw)
	if open:
		for x: float in [-1.0, 1.0]:
			block(shed, x * (width * 0.5 - 0.04), 0, depth - 0.05, Vector3(0.07, low, 0.07), TIMBER)
	else:
		block(shed, 0, 0, depth * 0.5, Vector3(width, low, depth), wall)
		wedge(shed, Vector3(0, low, depth * 0.5), width, depth, high - low, wall)
	shed_roof(shed, Vector3(0, low, depth * 0.5), width, depth, high - low, roof)
	return shed


## Auvent plein sur deux consoles (sans montants au sol).
func canopy(root: Node3D, at: Vector3, width: float, depth: float, color: String) -> void:
	var top := frame(root, at)
	shed_roof(top, Vector3(0, -0.10, depth * 0.5), width, depth, 0.10, color)
	for x: float in [-1.0, 1.0]:
		beam(top, Vector3(x * width * 0.38, -0.30, 0.01), Vector3(x * width * 0.38, -0.06, depth * 0.85), 0.04, IRON)


## Porte sur la façade (at = bas du vantail, plan du mur), chambranle, heurtoir et marche. Le pivot
## s’appelle « Porte » : la cité y raccorde le seuil, et les tests vérifient qu’elle reste dégagée.
func door(root: Node3D, at: Vector3, rank: int, width := 0.26, height := 0.48) -> Node3D:
	var leaf := frame(root, at)
	leaf.name = "Porte"
	leaf.set_meta(&"size", Vector2(width, height))
	var jamb := NOBLE if rank >= 4 else STONE
	m._box(leaf, Vector3(0, height * 0.5, 0.012), Vector3(width, height, 0.045), DOOR)
	for side: float in [-1.0, 1.0]:
		m._box(leaf, Vector3(side * (width * 0.5 + 0.03), height * 0.5, 0.02), Vector3(0.06, height + 0.02, 0.06), jamb)
	m._box(leaf, Vector3(0, height + 0.035, 0.022), Vector3(width + 0.14, 0.07, 0.07), jamb)
	m._box(leaf, Vector3(width * 0.22, height * 0.48, 0.042), Vector3(0.04, 0.04, 0.025), BRASS)
	m._box(leaf, Vector3(0, 0.025, 0.09), Vector3(width + 0.12, 0.05, 0.16), STEP)
	if rank >= 5:
		m._box(leaf, Vector3(0, height - 0.08, 0.040), Vector3(width * 0.6, 0.08, 0.012), WARM, true)
	return leaf


func win(root: Node3D, at: Vector3, rank: int, width := 0.18, height := 0.28, yaw := 0.0) -> void:
	var tint := WARM if rank >= 5 else LIT
	if is_zero_approx(yaw):
		m._window(root, at, width, height, tint)
	else:
		m._window(frame(root, at, yaw), Vector3.ZERO, width, height, tint)


## Chaînes d’angle en pierre claire sur les quatre arêtes d’un volume (rang IV et plus).
func quoins(root: Node3D, x: float, z: float, width: float, depth: float, height: float) -> void:
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var y := 0.04
			var i := 0
			while y < height - 0.10:
				var wide := i % 2 == 0
				m._box(root, Vector3(x + sx * (width * 0.5 - (0.045 if wide else 0.030) + 0.012), y + 0.05,
					z + sz * (depth * 0.5 - (0.030 if wide else 0.045) + 0.012)),
					Vector3(0.11 if wide else 0.08, 0.09, 0.08 if wide else 0.11), QUOIN)
				y += 0.115
				i += 1


## Enseigne suspendue à potence (rang IV) : planche à la couleur de la famille, cadre et médaillon dorés.
func hanging_sign(root: Node3D, at: Vector3, color: String, yaw := 0.0) -> void:
	var arm := frame(root, at, yaw)
	m._box(arm, Vector3(0, 0, 0.18), Vector3(0.035, 0.035, 0.36), IRON)
	beam(arm, Vector3(0, -0.20, 0.012), Vector3(0, -0.012, 0.30), 0.026, IRON)
	m._solid(arm, Vector3(0, 0, 0.37), Vector3.ONE * 0.055, GILT, 6)
	var board := frame(arm, Vector3(0, -0.03, 0.24), 0.62 if is_zero_approx(yaw) else 0.0)
	for x: float in [-0.10, 0.10]:
		m._box(board, Vector3(x, -0.05, 0), Vector3(0.014, 0.10, 0.014), IRON)
	m._box(board, Vector3(0, -0.23, 0), Vector3(0.38, 0.28, 0.022), BRASS)
	m._box(board, Vector3(0, -0.23, 0), Vector3(0.33, 0.23, 0.036), color)
	m._cylinder(board, Vector3(0, -0.23, 0), 0.075, 0.075, 0.048, GILT, 10).rotation.x = PI / 2


## Bannière pendue sous une tringle de laiton (top = tringle, contre le mur).
func banner(root: Node3D, top: Vector3, color: String, length := 0.48, yaw := 0.0) -> void:
	var cloth := frame(root, top, yaw)
	m._box(cloth, Vector3(0, 0, 0.035), Vector3(0.33, 0.03, 0.03), BRASS)
	for x: float in [-0.165, 0.165]:
		m._solid(cloth, Vector3(x, 0, 0.035), Vector3.ONE * 0.05, GILT, 6)
	m._box(cloth, Vector3(0, -length * 0.5, 0.04), Vector3(0.25, length, 0.02), color)
	m._box(cloth, Vector3(0, -length * 0.46, 0.052), Vector3(0.05, length * 0.86, 0.008), GILT)
	for side: float in [-1.0, 1.0]:
		var tail: MeshInstance3D = m._box(cloth, Vector3(side * 0.065, -length - 0.045, 0.04), Vector3(0.12, 0.12, 0.02), color)
		tail.rotation.z = side * 0.34


## Mât à flamme triangulaire.
func pennant(root: Node3D, base: Vector3, height: float, color: String) -> void:
	m._cylinder(root, base + Vector3.UP * height * 0.5, 0.016, 0.024, height, IRON, 6)
	m._solid(root, base + Vector3.UP * (height + 0.02), Vector3.ONE * 0.06, GILT, 6)
	var flag := frame(root, base + Vector3.UP * (height - 0.03))
	signs._cut(flag, PackedVector2Array([Vector2(0, 0), Vector2(0.44, -0.10), Vector2(0, -0.22)]), 0.022, color)


## Guirlande de fanions entre deux points.
func bunting(root: Node3D, a: Vector3, b: Vector3, color: String, count := 6) -> void:
	beam(root, a, b, 0.012, TIMBER)
	var flat := Vector2(b.x - a.x, b.z - a.z).normalized()
	var yaw := atan2(-flat.y, flat.x)
	for i in count:
		var flag := frame(root, a.lerp(b, (i + 0.5) / count), yaw)
		signs._cut(flag, PackedVector2Array([Vector2(-0.055, 0), Vector2(0.055, 0), Vector2(0, -0.13)]), 0.018,
			color if i % 2 == 0 else CLOTH)


## Lanterne allumée (lumière chaude du rang V).
func beacon(root: Node3D, at: Vector3, size := 1.0) -> void:
	var light := frame(root, at)
	light.scale = Vector3.ONE * size
	m._cylinder(light, Vector3.UP * 0.02, 0.07, 0.06, 0.04, IRON, 6)
	m._cylinder(light, Vector3.UP * 0.12, 0.075, 0.06, 0.16, WARM, 6, true)
	m._cylinder(light, Vector3.UP * 0.25, 0.012, 0.10, 0.10, IRON, 6)


## Mât du symbole de métier ; renvoie son sommet.
func mast(root: Node3D, base: Vector3, height: float) -> Vector3:
	m._cylinder(root, base + Vector3.UP * height * 0.5, 0.024, 0.036, height, IRON, 6)
	return base + Vector3.UP * height


## Ancrage de l’élément animé du métier (lot 5) : nœud « Animation », méta « anim » et « anchor ».
## Les ancrages secondaires d’un même modèle (enclume, scie) prennent un nom suffixé.
func anchor(root: Node3D, what: String, at: Vector3, label := "Animation") -> Node3D:
	var pivot := frame(root, at)
	pivot.name = label
	pivot.set_meta(&"anim", what)
	pivot.set_meta(&"anchor", true)
	return pivot


## Octogone à faces plates vers la rue (apothème = 0,924 × rayon).
func octagon(root: Node3D, base: Vector3, radius: float, height: float, color: String) -> void:
	m._cylinder(root, base + Vector3.UP * height * 0.5, radius, radius, height, color, 8).rotation.y = PI / 8


## Demi-disque vertical (pignon de verrière) dans le plan YZ, à double face.
func half_disc(root: Node3D, center: Vector3, radius: float, color: String, glow := true, sides := 10) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in sides:
		var a := PI * i / sides
		var b := PI * (i + 1) / sides
		var p := Vector3(0, radius * sin(a), radius * cos(a))
		var q := Vector3(0, radius * sin(b), radius * cos(b))
		for outward: Vector3 in [Vector3.RIGHT, Vector3.LEFT]:
			_triangle(surface, Vector3.ZERO, p, q, outward)
	m._mesh(root, center, surface.commit(), color, glow)


## Nef de verre en berceau, axe X : base = centre de la naissance de la voûte.
func vault(root: Node3D, base: Vector3, length: float, radius: float, glass: String, ribs: int) -> void:
	var panes := 10
	var chord := 2.0 * radius * sin(PI / (2.0 * panes)) + 0.012
	for i in panes:
		var a := PI * (i + 0.5) / panes
		var at := base + Vector3(0, radius * sin(a), radius * cos(a))
		var pane: MeshInstance3D = m._box(root, at, Vector3(length, 0.028, chord), glass, true)
		pane.rotation.x = PI / 2 - a
		for j in ribs:
			var x := length * ((j + 0.5) / ribs - 0.5)
			var rib: MeshInstance3D = m._box(root, at + Vector3(x, 0, 0) + Vector3(0, sin(a), cos(a)) * 0.012,
				Vector3(0.034, 0.034, chord), BRASS)
			rib.rotation.x = PI / 2 - a
	for end: float in [-1.0, 1.0]:
		var gable_at := base + Vector3(end * (length * 0.5 + 0.004), 0, 0)
		half_disc(root, gable_at, radius, glass)
		for k in 3:
			var a := PI * (k + 1) / 4.0
			beam(root, gable_at + Vector3(end * 0.012, 0, 0), gable_at + Vector3(end * 0.012, radius * sin(a), radius * cos(a)), 0.026, BRASS)
		beam(root, gable_at + Vector3(end * 0.012, 0, -radius), gable_at + Vector3(end * 0.012, 0, radius), 0.03, BRASS)


## Pierre de taille au rez-de-chaussée et chaînes d’angle (rang IV).
func noble_ground(root: Node3D, x: float, z: float, width: float, depth: float, height := 0.64) -> void:
	block(root, x, 0, z, Vector3(width + 0.03, height, depth + 0.03), NOBLE)
	quoins(root, x, z, width + 0.03, depth + 0.03, height)


## Colombages d’étage sur une façade (frame regardant +Z) : sablière, poteaux et croix de Saint-André.
func timbering(face: Node3D, width: float, floor_y: float, top: float, posts: Array) -> void:
	block(face, 0, floor_y - 0.035, 0, Vector3(width + 0.02, 0.07, 0.03), TIMBER)
	block(face, 0, top - 0.06, 0, Vector3(width + 0.02, 0.06, 0.03), TIMBER)
	for x: float in posts:
		block(face, x, floor_y, 0, Vector3(0.055, top - floor_y - 0.05, 0.03), TIMBER)


# --- Les douze familles de parcelle ------------------------------------------------------------------
# Chaque modèle renvoie le point du faîte où se pose son symbole de métier.

## Maison : logis à pignon sur rue (clef) ; II appentis et cheminée, III étage à colombages et aile de
## cour, IV pierre de taille, puits, enseigne pendue ; V tour d’escalier en poivrière sur la porte.
func house(root: Node3D, r: int) -> Vector3:
	var roof := Palette.roof_of("maison")
	var wall := "#ecdcb9"
	var w := _at([0.92, 1.18], r)
	var d := _at([0.78, 0.92], r)
	var h := _at([0.60, 0.80, 1.36], r)
	var rise := _at([0.44, 0.54, 0.60, 0.64], r)
	var front := d * 0.5
	block(root, 0, 0, 0, Vector3(w + 0.10, 0.10, d + 0.10), PLINTH)
	block(root, 0, 0, 0, Vector3(w, h, d), wall)
	if r >= 4:
		noble_ground(root, 0, 0, w, d)
	var post_floor := 0.64 if r >= 4 else 0.0
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			block(root, x * (w * 0.5 - 0.02), post_floor, z * (d * 0.5 - 0.02), Vector3(0.07, h - post_floor, 0.07), TIMBER)
	gable(root, Vector3(0, h, 0), w + 0.18, d + 0.26, rise, roof, wall)
	win(root, Vector3(0, h + rise * 0.30, d * 0.5 + 0.10), r, 0.14, 0.18)
	var wx := w * 0.5 - 0.19
	for side: float in [-1.0, 1.0]:
		win(root, Vector3(side * wx, 0.36 if r == 1 else 0.40, front), r)
	win(frame(root, Vector3(0, 0, -front), PI), Vector3(0.18, 0.40, 0), r)
	door(root, Vector3(0, 0, front + (0.37 if r >= 5 else 0.0)), r, 0.26, 0.48)
	if r == 1:
		m._cylinder(root, Vector3(0.24, h + 0.30, -0.15), 0.035, 0.035, 0.40, COPPER, 6)
		m._cylinder(root, Vector3(0.24, h + 0.51, -0.15), 0.07, 0.05, 0.05, COPPER, 6)
		anchor(root, "fumee", Vector3(0.24, h + 0.56, -0.15))
	else:
		m._chimney(root, Vector3(0.34, h + 0.30, -0.20), "#9a6b58")
		anchor(root, "fumee", Vector3(0.34, h + 0.73, -0.20))
		lean_to(root, Vector3(-w * 0.5, 0, -0.10), -PI / 2, 0.58, 0.34, 0.42, 0.62, PLANK, roof)
		for side: float in [1.0]:
			win(frame(root, Vector3(side * w * 0.5, 0, 0.18 if side > 0 else -0.30), side * PI / 2), Vector3(0, 0.40, 0), r, 0.16, 0.24)
		awning(root, Vector3(wx, 0.66, front + 0.01), 0.36, 0.20, roof)
	if r >= 3:
		var face := frame(root, Vector3(0, 0, front + 0.014))
		timbering(face, w, 0.74, h, [-0.22, 0.22])
		if r < 5:
			for side: float in [-1.0, 1.0]:
				beam(face, Vector3(side * 0.18, 0.78, 0), Vector3(-side * 0.18, h - 0.10, 0), 0.05, TIMBER)
		timbering(frame(root, Vector3(0, 0, -front - 0.014), PI), w, 0.74, h, [-0.22, 0.22])
		for side: float in [-1.0, 1.0]:
			win(root, Vector3(side * wx, 1.04, front), r)
		balcony(frame(root, Vector3(-wx, 0, front)), 0.40, 0.72)
		var az := -front - 0.17
		block(root, 0.50, 0, az, Vector3(0.56, 0.62, 0.40), wall)
		gable(root, Vector3(0.50, 0.62, az), 0.48, 0.66, 0.26, roof, wall, true)
		win(frame(root, Vector3(0.78, 0, az), PI / 2), Vector3(0, 0.34, 0), r, 0.14, 0.20)
	if r >= 4:
		for i in 5:
			m._cylinder(root, Vector3(0, h + rise + 0.13, -d * 0.5 + i * d / 4.0), 0.012, 0.03, 0.12, GILT, 6)
		var well := frame(root, Vector3(-0.56, 0, -front - 0.22))
		m._cylinder(well, Vector3.UP * 0.14, 0.17, 0.18, 0.28, NOBLE, 10)
		m._cylinder(well, Vector3.UP * 0.285, 0.14, 0.14, 0.02, "#4c838c", 10)
		for x: float in [-0.15, 0.15]:
			block(well, x, 0, 0, Vector3(0.05, 0.62, 0.05), TIMBER)
		gable(well, Vector3.UP * 0.62, 0.30, 0.42, 0.15, roof, TIMBER, true)
		m._cylinder(well, Vector3.UP * 0.50, 0.03, 0.03, 0.32, OAK, 6).rotation.z = PI / 2
		hanging_sign(root, Vector3(w * 0.5, 0.98, 0.16), roof, PI / 2)
	if r == 4:
		banner(root, Vector3(0, 1.30, front + 0.014), roof, 0.42)
	if r < 5:
		return mast(root, Vector3(0, h + rise + 0.04, front - 0.02), 0.16)
	# Tour d’escalier en poivrière : elle porte la porte, des fenêtres chaudes, bannières et symbole.
	var tower := frame(root, Vector3(0, 0, front + 0.06))
	m._cylinder(tower, Vector3.UP * 1.30, 0.30, 0.32, 2.60, NOBLE, 12)
	for y: float in [0.66, 1.40, 2.56]:
		m._cylinder(tower, Vector3.UP * y, 0.335, 0.335, 0.07, QUOIN, 12)
	for y: float in [1.08, 1.78]:
		win(tower, Vector3(0, y, 0.30), r, 0.13, 0.26)
	for side: float in [-1.0, 1.0]:
		banner(tower, Vector3(side * 0.21, 2.46, 0.20), roof, 0.58, side * 0.80)
		beacon(tower, Vector3(side * 0.27, 0.50, 0.19), 0.9)
	m._cylinder(tower, Vector3.UP * 2.62, 0.40, 0.40, 0.05, GILT, 12)
	cone(tower, Vector3.UP * 2.62, 0.42, 1.02, roof, 12)
	pennant(root, Vector3(0, h + rise, -d * 0.5), 0.55, roof)
	return mast(tower, Vector3.UP * 3.62, 0.08) + tower.position


## Marché : maison de long pan, guichet et auvent rayé (balance) ; II grand auvent sur poteaux, III étage
## et kiosque, IV pierre, appentis à caisses, balance pendue ; V beffroi à horloge et guirlandes.
func market(root: Node3D, r: int) -> Vector3:
	var roof := Palette.roof_of("marche")
	var wall := "#ead3a6"
	var w := _at([0.98, 1.30], r)
	var d := _at([0.62, 0.78], r)
	var h := _at([0.60, 0.82, 1.36], r)
	var rise := _at([0.34, 0.42, 0.48, 0.52], r)
	var cz := -0.22
	var front := cz + d * 0.5
	block(root, 0, 0, cz, Vector3(w + 0.10, 0.10, d + 0.10), PLINTH)
	block(root, 0, 0, cz, Vector3(w, h, d), wall)
	if r >= 4:
		noble_ground(root, 0, cz, w, d)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			block(root, x * (w * 0.5 - 0.02), 0.64 if r >= 4 else 0.0, cz + z * (d * 0.5 - 0.02),
				Vector3(0.07, h - (0.64 if r >= 4 else 0.0), 0.07), TIMBER)
	gable(root, Vector3(0, h, cz), d + 0.24, w + 0.18, rise, roof, wall, true)
	door(root, Vector3(0.38, 0, front), r, 0.26, 0.48)
	var hatch := -0.26
	block(root, hatch, 0.24, front + 0.004, Vector3(0.46, 0.30, 0.02), "#4a3a35")
	block(root, hatch, 0.22, front + 0.10, Vector3(0.54, 0.05, 0.20), OAK)
	for i in 3:
		m._solid(root, Vector3(hatch - 0.16 + i * 0.16, 0.31, front + 0.10), Vector3(0.13, 0.11, 0.13),
			["#cb835e", "#a3af74", "#cba653"][i], 6)
	win(frame(root, Vector3(0, 0, cz - d * 0.5), PI), Vector3(0, 0.40, 0), r)
	if r == 1:
		awning(root, Vector3(hatch, 0.64, front), 0.56, 0.22, roof)
		anchor(root, "auvent", Vector3(hatch, 0.58, front + 0.22)).set_meta(&"span", 0.56)
	else:
		# Grand auvent rayé sur poteaux, étal de primeurs dessous.
		awning(root, Vector3(-0.22, h - 0.02, front), 0.78, 0.50, roof)
		for x: float in [-0.58, 0.14]:
			block(root, x, 0, front + 0.47, Vector3(0.05, h - 0.12, 0.05), TIMBER)
		block(root, -0.22, 0, front + 0.30, Vector3(0.62, 0.30, 0.22), OAK)
		for i in 4:
			m._solid(root, Vector3(-0.44 + i * 0.15, 0.36, front + 0.30), Vector3(0.12, 0.10, 0.12),
				["#cb835e", "#a3af74", "#cba653", "#c65e6a"][i], 6)
		crate(root, Vector3(0.72, 0, front + 0.22), 0.24)
		anchor(root, "auvent", Vector3(-0.22, h - 0.10, front + 0.50)).set_meta(&"span", 0.78)
	if r >= 3:
		var face := frame(root, Vector3(0, 0, front + 0.014))
		timbering(face, w, 0.74, h, [-0.22, 0.22])
		for x: float in [-0.45, 0.0, 0.45]:
			win(root, Vector3(x, 1.04, front), r)
		var kiosk := frame(root, Vector3(-0.86, 0, cz))
		m._cylinder(kiosk, Vector3.UP * 0.30, 0.19, 0.20, 0.60, CLOTH, 8)
		for i in 4:
			var a := TAU * i / 8.0 + 0.2
			m._box(kiosk, Vector3(0.20 * sin(a), 0.30, 0.20 * cos(a)), Vector3(0.07, 0.58, 0.02), roof).rotation.y = a
		block(kiosk, 0, 0.18, 0.18, Vector3(0.26, 0.05, 0.10), OAK)
		cone(kiosk, Vector3.UP * 0.60, 0.28, 0.34, roof, 8)
		m._solid(kiosk, Vector3.UP * 0.97, Vector3.ONE * 0.07, GILT, 6)
	if r >= 4:
		var shed := lean_to(root, Vector3(w * 0.5, 0, cz), PI / 2, 0.62, 0.32, 0.40, 0.62, OAK, roof)
		crate(shed, Vector3(-0.12, 0, 0.16), 0.22)
		crate(shed, Vector3(0.13, 0, 0.16), 0.20)
		var balance := frame(root, Vector3(-0.22, h - 0.20, front + 0.30))
		m._box(balance, Vector3.UP * 0.05, Vector3(0.40, 0.035, 0.035), BRASS)
		for x: float in [-0.16, 0.16]:
			m._box(balance, Vector3(x, -0.04, 0), Vector3(0.02, 0.14, 0.02), BRASS)
			m._cylinder(balance, Vector3(x, -0.12, 0), 0.09, 0.04, 0.05, GILT, 8)
		hanging_sign(root, Vector3(0.58, 0.98, front), roof)
		for x: float in [-0.225, 0.225]:
			banner(root, Vector3(x, 1.30, front + 0.014), roof, 0.40)
	if r < 5:
		return mast(root, Vector3(0, h + rise + 0.04, cz), 0.16)
	# Beffroi à horloge : il sort du faîte, cloche de laiton et toit en pyramide.
	var belfry := frame(root, Vector3(0, 0, cz))
	var shaft := h + 1.34
	block(belfry, 0, h, 0, Vector3(0.48, 1.34, 0.48), NOBLE)
	quoins(belfry, 0, 0, 0.48, 0.48, shaft)
	block(belfry, 0, shaft, 0, Vector3(0.56, 0.07, 0.56), QUOIN)
	var dial := frame(belfry, Vector3(0, shaft - 0.30, 0.25))
	dial.scale = Vector3.ONE * 0.48
	clock_face(dial, Vector3.ZERO, 0)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			block(belfry, x * 0.20, shaft + 0.07, z * 0.20, Vector3(0.07, 0.40, 0.07), NOBLE)
	m._cylinder(belfry, Vector3.UP * (shaft + 0.24), 0.07, 0.13, 0.20, GILT, 8)
	beacon(belfry, Vector3.UP * (shaft + 0.10), 0.8)
	block(belfry, 0, shaft + 0.47, 0, Vector3(0.54, 0.05, 0.54), QUOIN)
	pyramid(belfry, Vector3.UP * (shaft + 0.52), 0.34, 0.66, roof)
	for x: float in [-0.58, 0.14]:
		bunting(root, Vector3(0, shaft - 0.55, cz + 0.25), Vector3(x, h - 0.12, front + 0.47), roof, 5)
	for x: float in [-0.42, 0.0]:
		beacon(root, Vector3(x, h - 0.42, front + 0.44), 0.75)
	pennant(root, Vector3(-0.86, 0.94, cz), 0.50, roof)
	return mast(belfry, Vector3.UP * (shaft + 1.18), 0.06) + belfry.position


## Grenier : silo de planches au chapeau de paille (gerbe) ; II plus haut et appentis à charrette, III
## grange à palan et second silo, IV pierre, cerclages de laiton, grenier sur pilotis ; V moulin à ailes.
func granary(root: Node3D, r: int) -> Vector3:
	var roof := Palette.roof_of("grenier")
	var sx := -0.22
	var sz := -0.05
	var rad := _at([0.36, 0.42, 0.42, 0.44], r)
	var top_rad := rad if r < 5 else 0.32
	var sh := _at([0.82, 1.15, 1.45, 1.50, 2.55], r)
	m._cylinder(root, Vector3(sx, 0.05, sz), rad + 0.07, rad + 0.09, 0.10, NOBLE if r >= 4 else PLINTH, 12)
	m._cylinder(root, Vector3(sx, sh * 0.5, sz), top_rad, rad + 0.01, sh, NOBLE if r >= 5 else PLANK, 12)
	var hoop := BRASS if r >= 4 else IRON
	var y := 0.32
	while y < sh - 0.1:
		var at_y := rad + (top_rad - rad) * y / sh + 0.012
		m._cylinder(root, Vector3(sx, y, sz), at_y, at_y, 0.045, hoop, 12)
		y += 0.36
	m._cylinder(root, Vector3(sx, sh + 0.02, sz), top_rad + 0.13, top_rad + 0.13, 0.05, roof, 12)
	var cap := top_rad * 1.1 + 0.06
	cone(root, Vector3(sx, sh + 0.02, sz), top_rad + 0.12, cap, roof, 12)
	door(root, Vector3(sx, 0, sz + rad - 0.025), r, 0.24, 0.44)
	for i in 3:
		m._solid(root, Vector3(0.30 + i * 0.16, 0.10, 0.64 - (i % 2) * 0.10), Vector3(0.18, 0.20, 0.16), "#d9c49a", 6)
	if r >= 2:
		win(root, Vector3(sx, sh * 0.62, sz + top_rad + (rad - top_rad) * 0.38 - 0.01), r, 0.14, 0.20)
	if r == 2:
		var shed := lean_to(root, Vector3(sx + rad - 0.04, 0, sz), PI / 2, 0.62, 0.42, 0.50, 0.74, PLANK, roof, true)
		m._box(shed, Vector3(0, 0.20, 0.22), Vector3(0.34, 0.08, 0.30), OAK)
		for z: float in [0.06, 0.38]:
			m._cylinder(shed, Vector3(0.20, 0.14, z), 0.13, 0.13, 0.04, TIMBER, 10).rotation.z = PI / 2
	if r >= 3:
		var bx := 0.60
		var bz := -0.10
		block(root, bx, 0, bz, Vector3(0.90, 0.92, 0.90), PLANK)
		for i in 5:
			block(root, bx - 0.36 + i * 0.18, 0, bz + 0.455, Vector3(0.035, 0.90, 0.02), TIMBER)
		gable(root, Vector3(bx, 0.92, bz), 1.04, 1.06, 0.50, roof, PLANK)
		block(root, bx, 0, bz + 0.46, Vector3(0.46, 0.62, 0.03), "#6b4a3a")
		beam(root, Vector3(bx - 0.22, 0.02, bz + 0.48), Vector3(bx + 0.22, 0.60, bz + 0.48), 0.04, OAK)
		block(root, bx, 1.00, bz + 0.50, Vector3(0.22, 0.24, 0.03), "#4a3a35")
		block(root, bx, 1.32, bz + 0.62, Vector3(0.06, 0.06, 0.32), TIMBER)
		m._cylinder(root, Vector3(bx, 1.30, bz + 0.74), 0.05, 0.05, 0.05, BRASS, 8).rotation.x = PI / 2
		block(root, bx, 0.95, bz + 0.76, Vector3(0.012, 0.33, 0.012), TIMBER)
		var small := Vector3(-0.82, 0, -0.62)
		m._cylinder(root, small + Vector3.UP * 0.44, 0.20, 0.22, 0.88, PLANK, 10)
		m._cylinder(root, small + Vector3.UP * 0.46, 0.232, 0.232, 0.04, hoop, 10)
		cone(root, small + Vector3.UP * 0.88, 0.29, 0.30, roof, 10)
	if r >= 4:
		var horreo := frame(root, Vector3(-0.86, 0, 0.52))
		for x: float in [-0.16, 0.16]:
			for z: float in [-0.11, 0.11]:
				block(horreo, x, 0, z, Vector3(0.07, 0.24, 0.07), NOBLE)
		block(horreo, 0, 0.24, 0, Vector3(0.44, 0.04, 0.30), NOBLE)
		block(horreo, 0, 0.28, 0, Vector3(0.38, 0.28, 0.26), PLANK)
		gable(horreo, Vector3.UP * 0.56, 0.36, 0.48, 0.18, roof, PLANK, true)
		hanging_sign(root, Vector3(0.30, 0.78, 0.36), roof)
		banner(root, Vector3(sx, sh - 0.22, sz + top_rad + 0.012), roof, 0.40)
	if r < 5:
		# Petite éolienne de pompe : le lot 5 la fera tourner ; au rang V, les ailes du moulin.
		var pole := Vector3(0.86, 0, -0.70) if r >= 3 else Vector3(0.62, 0, -0.62)
		var hp := _at([0.95, 1.10, 1.78, 1.84], r)
		m._cylinder(root, pole + Vector3.UP * hp * 0.5, 0.025, 0.04, hp, TIMBER, 6)
		var fan := anchor(root, "ailes", pole + Vector3(0, hp, 0.05))
		for i in 6:
			m._box(fan, Vector3.ZERO, Vector3(0.05, 0.42, 0.012), PLANK).rotation.z = i * PI / 6
		m._cylinder(fan, Vector3.ZERO, 0.04, 0.04, 0.06, IRON, 8).rotation.x = PI / 2
		block(root, pole.x, hp - 0.03, pole.z - 0.10, Vector3(0.02, 0.10, 0.18), PLANK)
		return mast(root, Vector3(sx, sh + 0.02 + cap, sz), 0.10)
	# Moulin : tour de pierre effilée, ailes entoilées face à la rue, fenêtres chaudes.
	for y2: float in [1.0, 1.62]:
		var at_r := rad + (top_rad - rad) * y2 / sh
		win(root, Vector3(sx, y2, sz + at_r - 0.005), r, 0.13, 0.22)
	var hub := Vector3(sx, 2.26, sz + 0.34 + 0.12)
	m._cylinder(root, hub - Vector3(0, 0, 0.07), 0.06, 0.06, 0.20, IRON, 8).rotation.x = PI / 2
	var sails := anchor(root, "ailes", hub)
	for i in 4:
		var arm := frame(sails, Vector3.ZERO)
		arm.rotation.z = PI / 4 + i * PI / 2
		m._box(arm, Vector3(0, 0.44, 0.02), Vector3(0.045, 0.88, 0.04), TIMBER)
		m._box(arm, Vector3(0.11, 0.50, 0.03), Vector3(0.18, 0.66, 0.015), CLOTH)
		for k in 4:
			m._box(arm, Vector3(0.11, 0.22 + k * 0.19, 0.04), Vector3(0.20, 0.02, 0.012), OAK)
	m._cylinder(sails, Vector3.ZERO, 0.07, 0.07, 0.08, BRASS, 8).rotation.x = PI / 2
	for side: float in [-1.0, 1.0]:
		var a := side * 0.85
		banner(root, Vector3(sx + 0.36 * sin(a), 1.82, sz + 0.36 * cos(a)), roof, 0.52, a)
	beacon(root, Vector3(sx + 0.22, 0.48, sz + rad - 0.02), 0.85)
	pennant(root, Vector3(0.60, 1.42, -0.10), 0.50, roof)
	return mast(root, Vector3(sx, sh + 0.02 + cap, sz), 0.10)


## Bibliothèque : pavillon octogonal (livre) ; II plus grand et porche, III étage et aile des rayonnages,
## IV pierre, seconde aile, laiton ; V tour octogonale coiffée d’une haute flèche.
func library(root: Node3D, r: int) -> Vector3:
	var roof := Palette.roof_of("bibliotheque")
	var wall := "#e4d8c0"
	var trim := "#b9a88e"
	var cz := -0.10
	var R := _at([0.46, 0.56, 0.56, 0.58], r)
	var h1 := _at([0.70, 0.95], r)
	var apothem := R * 0.924
	octagon(root, Vector3(0, 0, cz), R + 0.06, 0.10, NOBLE if r >= 4 else PLINTH)
	octagon(root, Vector3(0, 0, cz), R, h1, wall)
	octagon(root, Vector3(0, h1 - 0.03, cz), R + 0.05, 0.06, GILT if r >= 4 else trim)
	if r >= 4:
		octagon(root, Vector3(0, 0, cz), R + 0.015, 0.34, NOBLE)
	door(root, Vector3(0, 0, cz + apothem), r, 0.24, 0.46)
	for k: int in ([-1, 1] if r == 1 else [-2, -1, 1, 2, 4]):
		var a := k * PI / 4
		win(root, Vector3(apothem * sin(a), 0.40 if r == 1 else 0.50, cz + apothem * cos(a)), r, 0.17, 0.34, a)
	var top := h1
	var top_r := R
	if r >= 2:
		for x: float in [-0.20, 0.20]:
			m._cylinder(root, Vector3(x, 0.40, cz + apothem + 0.26), 0.035, 0.04, 0.80, NOBLE, 8)
		gable(root, Vector3(0, 0.80, cz + apothem + 0.14), 0.56, 0.34, 0.18, roof, wall)
	if r >= 3:
		var h2 := 0.62 if r < 5 else 1.62
		_roofing(true)
		m._cylinder(root, Vector3(0, h1 + 0.10, cz), 0.42, R + 0.12, 0.20, roof, 8).rotation.y = PI / 8
		_roofing(false)
		octagon(root, Vector3(0, h1 + 0.04, cz), 0.40, h2 + 0.16, wall)
		top = h1 + 0.20 + h2
		top_r = 0.40
		octagon(root, Vector3(0, top - 0.04, cz), 0.44, 0.06, GILT if r >= 4 else trim)
		var rows: Array = [h1 + 0.20 + h2 * 0.5] if r < 5 else [h1 + 0.55, h1 + 1.25]
		for y: float in rows:
			for k: int in [-1, 0, 1]:
				var a := k * PI / 4
				win(root, Vector3(0.37 * sin(a), y, cz + 0.37 * cos(a)), r, 0.13, 0.30, a)
		for side: float in ([1.0] if r == 3 else [-1.0, 1.0]):
			var wing := frame(root, Vector3(side * 0.74, 0, cz + 0.05))
			block(wing, 0, 0, 0, Vector3(0.58, 0.72, 0.62), wall)
			if r >= 4:
				block(wing, 0, 0, 0, Vector3(0.61, 0.30, 0.65), NOBLE)
			gable(wing, Vector3(0, 0.72, 0), 0.72, 0.70, 0.30, roof, wall, true)
			win(wing, Vector3(-side * 0.08, 0.40, 0.31), r, 0.15, 0.28)
	if r >= 4:
		hanging_sign(root, Vector3(0.95, 0.66, cz + 0.36), roof)
		for side: float in [-1.0, 1.0]:
			var a := side * PI / 4
			banner(root, Vector3(0.40 * sin(a), top - 0.10, cz + 0.40 * cos(a)), roof, 0.40, a)
	var cap := _at([0.46, 0.55, 0.52, 0.58, 1.30], r)
	cone(root, Vector3(0, top, cz), top_r + 0.10, cap, roof, 8).rotation.y = PI / 8
	anchor(root, "pages", Vector3(0, top - 0.30, cz + top_r * 0.924 + 0.06))
	if r >= 5:
		m._cylinder(root, Vector3(0, top + 0.02, cz), top_r + 0.13, top_r + 0.13, 0.05, GILT, 8).rotation.y = PI / 8
		for side: float in [-1.0, 1.0]:
			pennant(root, Vector3(side * 0.74, 1.02, cz + 0.05), 0.42, roof)
			beacon(root, Vector3(side * 0.30, 0.0, cz + apothem + 0.26), 0.85)
	return mast(root, Vector3(0, top + cap, cz), 0.08)


## Observatoire : rotonde à coupole bleue et lunette (lune) ; II plus haute, galerie et auvent, III tour à
## deux niveaux et logis de l’astronome, IV pierre, sphère armillaire ; V haute tour à coupole.
func observatory(root: Node3D, r: int) -> Vector3:
	var roof := Palette.roof_of("observatoire")
	var wall := "#e8dcc2"
	var cz := -0.08
	var R := _at([0.42, 0.52, 0.52, 0.52, 0.54], r)
	var th := _at([0.58, 0.92, 1.55, 1.58, 2.55], r)
	m._cylinder(root, Vector3(0, 0.05, cz), R + 0.08, R + 0.10, 0.10, NOBLE if r >= 4 else PLINTH, 14)
	m._cylinder(root, Vector3(0, th * 0.5, cz), R, R + 0.02, th, wall, 14)
	if r >= 4:
		m._cylinder(root, Vector3(0, 0.20, cz), R + 0.025, R + 0.03, 0.40, NOBLE, 14)
	var string_course := GILT if r >= 4 else "#b9a88e"
	var courses: Array = []
	if r >= 3:
		courses = [0.84]
	if r >= 5:
		courses = [0.84, 1.70]
	for y: float in courses:
		m._cylinder(root, Vector3(0, y, cz), R + 0.035, R + 0.035, 0.05, string_course, 14)
	door(root, Vector3(0, 0, cz + R + 0.005), r, 0.24, 0.46)
	for a: float in [-0.75, 0.75]:
		win(root, Vector3(R * sin(a), 0.38, cz + R * cos(a)), r, 0.14, 0.22, a)
	var rows: Array = []
	if r >= 3:
		rows = [1.20]
	if r >= 5:
		rows = [1.20, 2.05]
	for y: float in rows:
		for a: float in [-0.55, 0.0, 0.55]:
			win(root, Vector3(R * sin(a), y, cz + R * cos(a)), r, 0.13, 0.26, a)
	var dr := R + 0.04
	m._cylinder(root, Vector3(0, th + 0.02, cz), dr + 0.03, dr + 0.03, 0.05, BRASS, 14)
	dome(root, Vector3(0, th, cz), dr, dr * 0.95, roof, 14)
	var slit := frame(root, Vector3(0, th, cz), 0.55)
	for k in 3:
		var phi := 0.35 + k * 0.42
		var piece: MeshInstance3D = m._box(slit, Vector3(0, dr * 0.95 * sin(phi), dr * cos(phi) + 0.005), Vector3(0.12, 0.03, 0.30), "#2a3145")
		piece.rotation.x = phi - PI / 2
	var pivot := Vector3(0, th + dr * 0.45, cz)
	var length := _at([0.55, 0.72, 0.80, 0.86, 1.15], r)
	var aim := anchor(root, "lunette", pivot)
	aim.rotation.y = 0.55
	var tube: MeshInstance3D = m._cylinder(aim, Vector3(0, 0.35, 0.42) * length, 0.06, 0.075, length, BRASS, 8)
	tube.rotation.x = 0.88
	m._cylinder(aim, Vector3(0, 0.62, 0.74) * length, 0.085, 0.085, 0.05, GILT, 8).rotation.x = 0.88
	if r >= 2:
		canopy(root, Vector3(0, 0.66, cz + R), 0.48, 0.24, roof)
		m._cylinder(root, Vector3(0, th - 0.02, cz), R + 0.15, R + 0.15, 0.04, PLINTH, 14)
		m._cylinder(root, Vector3(0, th + 0.15, cz), R + 0.15, R + 0.15, 0.025, BRASS, 14)
		for i in 10:
			var a := TAU * i / 10.0
			block(root, (R + 0.14) * sin(a), th, cz + (R + 0.14) * cos(a), Vector3(0.022, 0.16, 0.022), BRASS)
	if r >= 3:
		var hut := frame(root, Vector3(0.80, 0, cz + 0.10))
		block(hut, 0, 0, 0, Vector3(0.50, 0.58, 0.62), wall)
		gable(hut, Vector3(0, 0.58, 0), 0.74, 0.60, 0.28, roof, wall, true)
		win(hut, Vector3(-0.08, 0.32, 0.31), r, 0.14, 0.22)
		block(hut, 0.10, 0.62, -0.12, Vector3(0.13, 0.40, 0.13), "#9a6b58")
	if r >= 4:
		var sphere := frame(root, Vector3(-0.80, 0, 0.50))
		block(sphere, 0, 0, 0, Vector3(0.20, 0.30, 0.20), NOBLE)
		for k in 3:
			var ring := TorusMesh.new()
			ring.inner_radius = 0.17
			ring.outer_radius = 0.195
			ring.rings = 16
			ring.ring_segments = 4
			var piece: MeshInstance3D = m._mesh(sphere, Vector3.UP * 0.52, ring, BRASS, false)
			piece.rotation = Vector3(PI / 2 * (k % 2), k * 0.9, 0.4 * k)
		m._solid(sphere, Vector3.UP * 0.52, Vector3.ONE * 0.08, "#b9b9dc", 6, true)
		hanging_sign(root, Vector3(0.95, 0.62, cz + 0.41), roof)
		for side: float in [-1.0, 1.0]:
			var a := side * 0.42
			banner(root, Vector3(R * sin(a), th - 0.12, cz + R * cos(a)), roof, 0.42, a)
	if r >= 5:
		for side: float in [-1.0, 1.0]:
			beacon(root, Vector3(side * 0.24, 0.50, cz + R - 0.03), 0.85)
		pennant(root, Vector3(0.60, 0.86, cz + 0.10), 0.45, roof)
	return mast(root, Vector3(0, th + dr * 0.95, cz), 0.12)


## Atelier d’alchimie : abri à un pan de cuivre vert-de-gris et alambic (alambic) ; II atelier fermé,
## cheminée de brique, auvent, III laboratoire à l’étage, séchoir, IV pierre, athanor ; V tour à bulbe.
func workshop(root: Node3D, r: int) -> Vector3:
	var roof := Palette.roof_of("atelier")
	var wall := "#e9cfa4"
	var cx := -0.14
	var cz := -0.06
	var w := _at([0.92, 1.18], r)
	var d := _at([0.72, 0.88], r)
	var hf := _at([0.56, 0.76, 1.30], r)
	var rise := _at([0.30, 0.34, 0.40, 0.42], r)
	var front := cz + d * 0.5
	block(root, cx, 0, cz, Vector3(w + 0.10, 0.10, d + 0.10), PLINTH)
	block(root, cx, 0, cz, Vector3(w, hf, d), wall)
	wedge(root, Vector3(cx, hf, cz), w, d, rise, wall)
	shed_roof(root, Vector3(cx, hf, cz), w + 0.10, d + 0.12, rise, roof)
	if r >= 4:
		noble_ground(root, cx, cz, w, d, 0.62)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var post_h := hf + (rise if z < 0 else 0.0) - (0.62 if r >= 4 else 0.0)
			block(root, cx + x * (w * 0.5 - 0.02), 0.62 if r >= 4 else 0.0, cz + z * (d * 0.5 - 0.02), Vector3(0.07, post_h, 0.07), TIMBER)
	door(root, Vector3(cx + 0.28, 0, front), r, 0.24, 0.46)
	m._window(root, Vector3(cx - 0.20, 0.32, front), 0.30, 0.26, "#9fe6c4")
	win(frame(root, Vector3(cx, 0, cz - d * 0.5), PI), Vector3(0, 0.36, 0), r)
	# Alambic de cuivre à droite : foyer, panse, col et serpentin.
	var still := frame(root, Vector3(cx + w * 0.5 + 0.26, 0, cz + 0.18))
	still.scale = Vector3.ONE * _at([0.80, 0.95, 1.0, 1.15, 1.25], r)
	m._cylinder(still, Vector3.UP * 0.15, 0.20, 0.23, 0.30, BRICK, 8)
	m._box(still, Vector3(0, 0.10, 0.20), Vector3(0.14, 0.10, 0.03), EMBER, true)
	m._solid(still, Vector3.UP * 0.46, Vector3(0.46, 0.40, 0.46), "#b16e49", 8)
	m._cylinder(still, Vector3.UP * 0.70, 0.06, 0.13, 0.16, "#b16e49", 8)
	beam(still, Vector3(0, 0.76, 0), Vector3(0.05, 0.62, -0.26), 0.04, COPPER)
	m._cylinder(still, Vector3(0.06, 0.32, -0.28), 0.09, 0.10, 0.62, "#3f8f86", 8)
	for k in 3:
		m._cylinder(still, Vector3(0.06, 0.16 + k * 0.16, -0.28), 0.105, 0.105, 0.03, BRASS, 8)
	anchor(still, "vapeur", Vector3.UP * 0.80)
	if r >= 2:
		var stack := Vector3(cx + w * 0.5 - 0.20, 0, cz - d * 0.5 + 0.14)
		block(root, stack.x, 0, stack.z, Vector3(0.24, hf + rise + 0.50, 0.22), BRICK)
		block(root, stack.x, hf + rise + 0.42, stack.z, Vector3(0.30, 0.08, 0.28), "#7a4433")
		m._cylinder(root, Vector3(stack.x, hf + rise + 0.58, stack.z), 0.07, 0.07, 0.14, COPPER, 6)
		awning(root, Vector3(cx - 0.20, 0.66, front + 0.01), 0.44, 0.20, roof)
		for side: float in [-1.0, 1.0]:
			win(frame(root, Vector3(cx + side * w * 0.5, 0, cz + 0.05), side * PI / 2), Vector3(0, 0.40, 0), r, 0.15, 0.24)
	if r >= 3:
		timbering(frame(root, Vector3(cx, 0, front + 0.014)), w, 0.74, hf, [-0.10, 0.10])
		for x: float in [-0.30, 0.30]:
			m._window(root, Vector3(cx + x, 1.02, front), 0.18, 0.28, WARM if r >= 5 else "#a7ecca")
		var dry := frame(root, Vector3(0.72, 0, -0.58))
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				block(dry, x * 0.22, 0, z * 0.16, Vector3(0.05, 0.56 + (0.08 if z < 0 else 0.0), 0.05), TIMBER)
		shed_roof(dry, Vector3(0, 0.56, 0), 0.50, 0.38, 0.08, roof)
		block(dry, 0, 0.44, 0, Vector3(0.46, 0.03, 0.03), OAK)
		for i in 4:
			m._solid(dry, Vector3(-0.17 + i * 0.11, 0.36, 0), Vector3(0.07, 0.14, 0.07), ["#7f9a5c", "#a0a35a", "#6f8f6a", "#b28c5a"][i], 6)
	if r >= 4:
		var athanor := frame(root, Vector3(-0.93, 0, -0.10))
		m._cylinder(athanor, Vector3.UP * 0.13, 0.17, 0.19, 0.26, BRICK, 8)
		dome(athanor, Vector3.UP * 0.26, 0.17, 0.15, BRICK, 8)
		m._box(athanor, Vector3(0, 0.12, 0.17), Vector3(0.10, 0.10, 0.03), EMBER, true)
		m._cylinder(athanor, Vector3(0.05, 0.50, 0), 0.04, 0.04, 0.26, COPPER, 6)
		hanging_sign(root, Vector3(cx - w * 0.5 + 0.08, 1.16, front), roof)
		banner(root, Vector3(cx, 1.26, front + 0.014), roof, 0.38)
	if r < 5:
		return mast(root, Vector3(cx - 0.10, hf + rise * 0.62, cz - 0.08), 0.16)
	# Tour de l’alchimiste : fenêtres de fioles allumées, évents de cuivre, bulbe vert-de-gris.
	var tower := Vector3(-0.42, 0, -0.30)
	block(root, tower.x, 0, tower.z, Vector3(0.56, 2.75, 0.56), NOBLE)
	quoins(root, tower.x, tower.z, 0.56, 0.56, 2.75)
	block(root, tower.x, 2.70, tower.z, Vector3(0.64, 0.08, 0.64), QUOIN)
	for y: float in [1.95, 2.38]:
		m._window(root, Vector3(tower.x, y, tower.z + 0.28), 0.16, 0.26, "#8ef0c8")
		m._window(frame(root, Vector3(tower.x + 0.28, y, tower.z), PI / 2), Vector3.ZERO, 0.16, 0.26, WARM)
	for side: float in [-1.0, 1.0]:
		m._cylinder(root, Vector3(tower.x + side * 0.24, 2.92, tower.z - 0.20), 0.035, 0.035, 0.26, COPPER, 6)
	banner(root, Vector3(tower.x, 1.68, tower.z + 0.29), roof, 0.42)
	beacon(root, Vector3(cx + 0.56, 0.50, front + 0.02), 0.85)
	pennant(root, Vector3(0.72, 0.64, -0.58), 0.45, roof)
	var tip := bulb(root, Vector3(tower.x, 2.78, tower.z), 0.33, roof)
	return mast(root, tip, 0.06)


## Forge : forge de brique à haute cheminée sous un toit de fer noir à faîtage de braises (enclume) ; II
## plus grande, appentis sur la meule, III logis à l’étage, carbonnière, IV pierre, réserve à charbon ;
## V haut fourneau de brique cerclé de fer, gueulard ardent et passerelle de chargement.
func smithy(root: Node3D, r: int) -> Vector3:
	var roof := Palette.roof_of("forge")
	var stone := "#8e8780"
	var cx := 0.28
	var cz := -0.05
	var w := _at([0.86, 1.04], r)
	var d := _at([0.74, 0.88], r)
	var h := _at([0.56, 0.78, 1.30], r)
	var rise := _at([0.32, 0.40, 0.46, 0.48], r)
	var front := cz + d * 0.5
	block(root, cx, 0, cz, Vector3(w + 0.10, 0.10, d + 0.10), PLINTH)
	block(root, cx, 0, cz, Vector3(w, minf(h, 0.74), d), BRICK)
	if r >= 3:
		block(root, cx, 0.74, cz, Vector3(w, h - 0.74, d), "#e2d2b4")
		timbering(frame(root, Vector3(cx, 0, front + 0.014)), w, 0.78, h, [-0.26, 0.0, 0.26])
		for x: float in [-0.13, 0.13]:
			win(root, Vector3(cx + x, 1.04, front), r, 0.15, 0.26)
	if r >= 4:
		noble_ground(root, cx, cz, w, d, 0.70)
	iron_roof(root, Vector3(cx, h, cz), d + 0.22, w + 0.16, rise, roof, BRICK)
	door(root, Vector3(cx + 0.24, 0, front), r, 0.24, 0.46)
	block(root, cx - 0.18, 0.08, front + 0.008, Vector3(0.36, 0.34, 0.03), "#3b2b27")
	block(root, cx - 0.18, 0.10, front + 0.024, Vector3(0.28, 0.20, 0.02), EMBER, true)
	m._solid(root, Vector3(cx - 0.18, 0.42, front + 0.02), Vector3(0.42, 0.16, 0.06), "#7a4433", 8)
	anvil(root, Vector3(cx - 0.24, 0.0, front + 0.30))
	# Table de l’enclume : le forgeron du lot 5 y frappe le lopin.
	anchor(root, "enclume", Vector3(cx - 0.24, 0.715, front + 0.30), "AnimationEnclume")
	if r >= 2:
		var shed := lean_to(root, Vector3(cx + w * 0.5, 0, cz + 0.05), PI / 2, 0.70, 0.28, 0.62, 0.78, BRICK, roof, true)
		m._cylinder(shed, Vector3(0.10, 0.22, 0.16), 0.16, 0.16, 0.05, "#a8b7b2", 12).rotation.z = PI / 2
		block(shed, 0.10, 0, 0.16, Vector3(0.06, 0.22, 0.20), TIMBER)
		m._cylinder(shed, Vector3(-0.18, 0.15, 0.16), 0.11, 0.12, 0.30, OAK, 8)
		m._cylinder(shed, Vector3(-0.18, 0.30, 0.16), 0.10, 0.10, 0.01, "#4c838c", 8)
		win(frame(root, Vector3(cx - w * 0.5, 0, cz + 0.12), -PI / 2), Vector3(0, 0.40, 0), r, 0.15, 0.24)
	if r >= 3:
		block(root, 0.62, 0, -0.72, Vector3(0.50, 0.28, 0.30), TIMBER)
		for i in 4:
			m._solid(root, Vector3(0.46 + i * 0.11, 0.30, -0.72), Vector3(0.14, 0.10, 0.14), "#2d2a2c", 5)
	if r >= 4:
		var store := frame(root, Vector3(-0.66, 0, -0.70))
		block(store, 0, 0, 0, Vector3(0.50, 0.40, 0.26), stone)
		shed_roof(store, Vector3(0, 0.40, 0), 0.50, 0.26, 0.10, roof)
		block(store, 0, 0.06, 0.135, Vector3(0.20, 0.24, 0.02), "#3b2b27")
		hanging_sign(root, Vector3(cx - w * 0.5 + 0.10, 0.96, front), roof)
		banner(root, Vector3(cx, 1.30, front + 0.016), "#c45a2e", 0.40)
	if r < 5:
		var stack := Vector3(cx - w * 0.5 + 0.17, 0, cz - 0.12)
		var sh := _at([1.25, 1.62, 2.20, 2.30], r)
		block(root, stack.x, 0, stack.z, Vector3(0.30, sh, 0.30), BRICK)
		for y: float in [sh - 0.40, sh - 0.12]:
			block(root, stack.x, y, stack.z, Vector3(0.36, 0.08, 0.36), BRASS if r >= 4 else "#7a4433")
		block(root, stack.x, sh - 0.01, stack.z, Vector3(0.20, 0.02, 0.20), EMBER, true)
		anchor(root, "fumee", Vector3(stack.x, sh + 0.05, stack.z))
		return mast(root, Vector3(stack.x, sh, stack.z), 0.10)
	# Haut fourneau : socle de pierre, tronc de cône de brique cerclé de fer, gueules ardentes, gueulard
	# et cheminée de fer qui porte le symbole ; une passerelle de chargement monte depuis le toit.
	var core := Vector3(-0.24, 0, -0.26)
	block(root, core.x, 0, core.z, Vector3(0.92, 0.32, 0.92), stone)
	m._cylinder(root, core + Vector3.UP * 1.61, 0.30, 0.44, 2.58, BRICK, 12)
	for y: float in [0.85, 1.55, 2.25, 2.80]:
		var ring := 0.44 - 0.14 * (y - 0.32) / 2.58 + 0.02
		m._cylinder(root, core + Vector3.UP * y, ring, ring, 0.07, IRON if y < 2.7 else BRASS, 12)
	for a: float in [-0.70, 0.0]:
		var face := frame(root, core, a)
		block(face, 0, 0.32, 0.43, Vector3(0.22, 0.24, 0.05), "#3b2b27")
		block(face, 0, 0.34, 0.455, Vector3(0.15, 0.16, 0.02), EMBER, true)
		block(face, 0, 2.05, 0.355, Vector3(0.13, 0.20, 0.04), EMBER, true)
	m._cylinder(root, core + Vector3.UP * 2.94, 0.36, 0.33, 0.12, IRON, 12)
	m._cylinder(root, core + Vector3.UP * 3.005, 0.24, 0.24, 0.02, EMBER, 12, true)
	var stack_at := core + Vector3(0, 3.0, 0)
	m._cylinder(root, stack_at + Vector3.UP * 0.32, 0.11, 0.13, 0.64, IRON, 8)
	m._cylinder(root, stack_at + Vector3.UP * 0.69, 0.19, 0.12, 0.12, IRON, 8)
	m._cylinder(root, stack_at + Vector3.UP * 0.75, 0.14, 0.14, 0.02, EMBER, 8, true)
	anchor(root, "fumee", stack_at + Vector3.UP * 0.80)
	var deck_a := Vector3(cx + 0.10, h + rise * 0.55, cz - 0.10)
	var deck_b := core + Vector3(0.30, 2.90, 0.0)
	beam(root, deck_a, deck_b, 0.13, OAK)
	for side: float in [-1.0, 1.0]:
		beam(root, deck_a + Vector3(0, 0.16, side * 0.07), deck_b + Vector3(0, 0.16, side * 0.07), 0.02, TIMBER)
	banner(root, Vector3(core.x, 2.62, core.z + 0.36), "#c45a2e", 0.56)
	beacon(root, Vector3(cx + 0.46, 0.50, front + 0.02), 0.85)
	pennant(root, Vector3(cx + w * 0.5 - 0.10, h + rise * 0.30, cz - 0.20), 0.50, "#c45a2e")
	return mast(root, stack_at + Vector3.UP * 0.75, 0.08)


## Couverture de tôle noire sans tuiles : deux pans à couvre-joints, pignons et faîtage de braises. Le
## faîtage court parallèlement à la rue (long pan sur rue).
func iron_roof(root: Node3D, base: Vector3, span: float, length: float, rise: float, roof: String, wall: String) -> void:
	var top := frame(root, base, PI / 2)
	var half := span * 0.5
	var run := sqrt(half * half + rise * rise)
	var pitch := atan2(rise, half)
	_roofing(true)
	for side: float in [-1.0, 1.0]:
		var pan := frame(top, Vector3(side * half * 0.5, rise * 0.5, 0))
		pan.rotation.z = -side * pitch
		m._box(pan, Vector3.ZERO, Vector3(run + 0.08, 0.07, length), roof)
		for k in 5:
			m._box(pan, Vector3(0, 0.045, length * ((k + 0.5) / 5.0 - 0.5)), Vector3(run + 0.06, 0.025, 0.03), "#454952")
	_roofing(false)
	block(top, 0, rise - 0.01, 0, Vector3(0.10, 0.07, length * 0.62), EMBER, true)
	block(top, 0, rise + 0.07, 0, Vector3(0.20, 0.03, length * 0.66), IRON)
	var faces := SurfaceTool.new()
	faces.begin(Mesh.PRIMITIVE_TRIANGLES)
	for end: float in [-1.0, 1.0]:
		var z := end * (length * 0.5 - 0.04)
		_triangle(faces, Vector3(-half + 0.04, 0, z), Vector3(0, rise - 0.045, z), Vector3(half - 0.04, 0, z), Vector3(0, 0, end))
	m._mesh(top, Vector3.ZERO, faces.commit(), wall, false)


## Scierie : moulin de planches, roue à aubes sur le bief (roue) ; II plus grand, appentis à planches,
## III grenier à palan, parc à grumes, IV pierre, engrenage de laiton, séchoir ; V tour de charpente.
func sawmill(root: Node3D, r: int) -> Vector3:
	var roof := Palette.roof_of("scierie")
	var plank := "#c7a46d"
	var cx := -0.28
	var cz := -0.02
	var w := _at([0.84, 1.02], r)
	var d := _at([0.78, 0.92], r)
	var h := _at([0.58, 0.80, 1.30], r)
	var rise := _at([0.40, 0.48, 0.54, 0.58], r)
	var front := cz + d * 0.5
	block(root, cx, 0, cz, Vector3(w + 0.10, 0.10, d + 0.10), NOBLE if r >= 4 else PLINTH)
	block(root, cx, 0, cz, Vector3(w, h, d), plank)
	if r >= 4:
		noble_ground(root, cx, cz, w, d, 0.40)
	var bays := 5
	for i in bays:
		var x := cx - w * 0.5 + 0.06 + i * (w - 0.12) / (bays - 1)
		block(root, x, 0, front + 0.01, Vector3(0.035, h, 0.02), TIMBER)
	gable(root, Vector3(cx, h, cz), w + 0.18, d + 0.22, rise, roof, plank)
	door(root, Vector3(cx - 0.12, 0, front), r, 0.28, 0.48)
	win(root, Vector3(cx + 0.24, 0.38, front), r, 0.16, 0.24)
	var wx := cx + w * 0.5 + 0.18
	var wr := _at([0.36, 0.46, 0.50, 0.54, 0.60], r)
	block(root, wx, 0, -0.10, Vector3(0.34, 0.05, 1.66), "#4c838c")
	if r >= 4:
		for side: float in [-1.0, 1.0]:
			block(root, wx + side * 0.20, 0, -0.10, Vector3(0.06, 0.12, 1.66), NOBLE)
	var wheel_at := Vector3(wx, wr + 0.04, cz - 0.05)
	# La roue est dessinée sous son ancrage : la scène la cuit à part et la fait tourner (lot 5), si bien
	# qu’aucune roue figée ne double la roue mobile.
	var wheel := anchor(root, "roue", wheel_at)
	waterwheel(frame(wheel, Vector3.ZERO, PI / 2), Vector3.ZERO, wr)
	m._cylinder(root, wheel_at - Vector3(0.12, 0, 0), 0.05, 0.05, 0.28, IRON, 8).rotation.z = PI / 2
	# Chevalet de la scie circulaire, devant l’atelier, à droite de l’allée.
	anchor(root, "scie", Vector3(wx + 0.02, 0.44, front + 0.45), "AnimationScie")
	for j in 3:
		cut_log(root, Vector3(-0.98 + (j % 2) * 0.18 + 0.09 * floori(j / 2.0), 0.13 + 0.20 * floori(j / 2.0), 0.66), 0.45, 0.12)
	if r >= 2:
		var shed := lean_to(root, Vector3(cx - w * 0.5, 0, cz), -PI / 2, 0.62, 0.32, 0.42, 0.62, plank, roof, true)
		for k in 4:
			m._box(shed, Vector3(0, 0.06 + k * 0.05, 0.14), Vector3(0.52, 0.04, 0.20), "#d4b37a")
		for side: float in [-1.0, 1.0]:
			win(frame(root, Vector3(cx + side * w * 0.5, 0, cz - 0.12), side * PI / 2), Vector3(0, 0.42, 0), r, 0.15, 0.24)
	if r >= 3:
		block(root, cx, h + rise * 0.18, cz + d * 0.5 + 0.09, Vector3(0.24, 0.26, 0.03), "#4a3a35")
		block(root, cx, h + rise * 0.62, cz + d * 0.5 + 0.24, Vector3(0.06, 0.06, 0.34), TIMBER)
		m._cylinder(root, Vector3(cx, h + rise * 0.60, cz + d * 0.5 + 0.38), 0.05, 0.05, 0.05, BRASS, 8).rotation.x = PI / 2
		block(root, cx, h + rise * 0.20, cz + d * 0.5 + 0.40, Vector3(0.012, rise * 0.40, 0.012), TIMBER)
		for x: float in [-0.20, 0.20]:
			win(root, Vector3(cx + x, 1.02, front), r, 0.15, 0.24)
		for j in 3:
			var log_at := Vector3(cx - 0.30 + j * 0.25, 0.13, -0.72)
			m._cylinder(root, log_at, 0.11, 0.12, 0.62, "#916347", 8).rotation.z = PI / 2
		m._cylinder(root, Vector3(cx - 0.18, 0.32, -0.72), 0.11, 0.12, 0.62, "#916347", 8).rotation.z = PI / 2
	if r >= 4:
		m._cylinder(root, wheel_at - Vector3(0.30, 0, 0), 0.16, 0.16, 0.05, GILT, 10).rotation.z = PI / 2
		var rack := frame(root, Vector3(0.78, 0, 0.56))
		for x: float in [-0.20, 0.20]:
			beam(rack, Vector3(x, 0, -0.10), Vector3(x, 0.50, 0), 0.04, TIMBER)
			beam(rack, Vector3(x, 0, 0.10), Vector3(x, 0.50, 0), 0.04, TIMBER)
		for k in 3:
			for side: float in [-1.0, 1.0]:
				var board: MeshInstance3D = m._box(rack, Vector3(0, 0.16 + k * 0.12, side * 0.07), Vector3(0.50, 0.10, 0.02), "#d4b37a")
				board.rotation.x = side * 0.20
		hanging_sign(root, Vector3(cx + w * 0.5 - 0.06, 0.96, front), roof)
		banner(root, Vector3(cx, h + rise * 0.02 - 0.02, front + 0.10), roof, 0.30)
	if r < 5:
		return mast(root, Vector3(cx, h + rise + 0.04, front - 0.02), 0.14)
	# Tour de charpente de la scie haute, pignon raide, fenêtres chaudes et lanterne.
	var tower := Vector3(cx, 0, cz - 0.20)
	block(root, tower.x, 0, tower.z, Vector3(0.52, 2.70, 0.52), plank)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			block(root, tower.x + x * 0.25, 0, tower.z + z * 0.25, Vector3(0.07, 2.70, 0.07), TIMBER)
	for y: float in [1.95, 2.40]:
		block(root, tower.x, y, tower.z + 0.262, Vector3(0.56, 0.05, 0.03), TIMBER)
	win(root, Vector3(tower.x, 2.20, tower.z + 0.26), r, 0.18, 0.26)
	win(frame(root, Vector3(tower.x + 0.26, 0, tower.z), PI / 2), Vector3(0, 2.20, 0), r, 0.16, 0.24)
	gable(root, Vector3(tower.x, 2.70, tower.z), 0.68, 0.66, 0.60, roof, plank)
	banner(root, Vector3(tower.x, 1.88, tower.z + 0.262), roof, 0.38)
	beacon(root, Vector3(cx + 0.14, 0.50, front + 0.02), 0.85)
	pennant(root, Vector3(cx - w * 0.5 - 0.20, 0.62, cz + 0.20), 0.45, roof)
	return mast(root, Vector3(tower.x, 3.32, tower.z), 0.06)


## Carrière : loge de pierre et front de taille (pioche) ; II chèvre de levage, III étage et charrette à
## blocs, IV pierre de taille, abri à blocs ; V donjon crénelé, grue et roue de carrier.
func quarry(root: Node3D, r: int) -> Vector3:
	var roof := Palette.roof_of("carriere")
	var rough := "#8f8a82"
	var rock := "#7f8290"
	var cx := 0.30
	var cz := 0.08
	var w := _at([0.78, 0.98], r)
	var d := _at([0.60, 0.74], r)
	var h := _at([0.54, 0.72, 1.24], r)
	var rise := _at([0.30, 0.38, 0.44, 0.46], r)
	var front := cz + d * 0.5
	block(root, cx, 0, cz, Vector3(w + 0.10, 0.10, d + 0.10), PLINTH)
	block(root, cx, 0, cz, Vector3(w, h, d), NOBLE if r >= 4 else rough)
	if r >= 4:
		quoins(root, cx, cz, w, d, h)
	var y := 0.18
	while y < h - 0.05:
		block(root, cx, y, front + 0.004, Vector3(w - 0.02, 0.014, 0.01), "#8b857c")
		y += 0.18
	gable(root, Vector3(cx, h, cz), d + 0.22, w + 0.16, rise, roof, rough, true)
	door(root, Vector3(cx + 0.18, 0, front), r, 0.24, 0.46)
	win(root, Vector3(cx - 0.20, 0.36, front), r, 0.15, 0.22)
	var steps := int(_at([1, 2, 3], r))
	for i in steps:
		block(root, -0.60, 0, -0.30 - 0.18 * i, Vector3(0.90, 0.26 + 0.26 * i, 0.40 - 0.04 * i), rock)
		block(root, -0.60, 0.26 + 0.26 * i - 0.02, -0.30 - 0.18 * i + 0.18 - 0.02 * i, Vector3(0.88, 0.03, 0.05), "#b8bac2")
	for i in 3:
		block(root, -0.72 + i * 0.22, 0, 0.46 + (i % 2) * 0.10, Vector3(0.18, 0.14, 0.16), NOBLE)
	beam(root, Vector3(cx - w * 0.5 - 0.06, 0, front - 0.10), Vector3(cx - w * 0.5 - 0.02, 0.40, front - 0.14), 0.03, OAK)
	if r >= 2:
		var apex := Vector3(-0.62, 1.40, -0.40)
		for foot: Vector3 in [Vector3(-0.98, 0, -0.10), Vector3(-0.26, 0, -0.10), Vector3(-0.62, 0.6, -0.80)]:
			beam(root, foot, apex, 0.06, OAK)
		var pulley := Vector3(-0.62, 1.32, -0.34)
		m._cylinder(root, pulley, 0.08, 0.08, 0.05, BRASS, 8).rotation.x = PI / 2
		if r < 5:
			# Corde et bloc sont levés par la poulie (lot 5, city_trades_motion.gd).
			anchor(root, "treuil", pulley)
		else:
			block(root, -0.62, 0.70, -0.30, Vector3(0.012, 0.62, 0.012), TIMBER)
			block(root, -0.62, 0.52, -0.30, Vector3(0.24, 0.18, 0.20), NOBLE)
	else:
		anchor(root, "treuil", Vector3(-0.60, 0.40, -0.30))
	if r >= 3:
		for x: float in [-0.20, 0.20]:
			win(root, Vector3(cx + x, 0.98, front), r, 0.15, 0.24)
		var cart := frame(root, Vector3(-0.10, 0, 0.62))
		block(cart, 0, 0.16, 0, Vector3(0.50, 0.08, 0.32), OAK)
		for side: float in [-1.0, 1.0]:
			m._cylinder(cart, Vector3(-0.08, 0.13, side * 0.19), 0.13, 0.13, 0.04, TIMBER, 10).rotation.x = PI / 2
		for k in 2:
			block(cart, -0.10 + k * 0.22, 0.24, 0, Vector3(0.18, 0.14, 0.22), NOBLE)
		beam(cart, Vector3(0.25, 0.20, 0), Vector3(0.48, 0.08, 0), 0.03, OAK)
	if r >= 4:
		var shelter := frame(root, Vector3(0.96, 0, cz - 0.06))
		for z: float in [-0.26, 0.26]:
			for x: float in [-0.12, 0.12]:
				block(shelter, x, 0, z, Vector3(0.05, 0.56, 0.05), TIMBER)
		block(shelter, 0, 0.56, 0, Vector3(0.34, 0.06, 0.66), roof)
		for k in 2:
			block(shelter, 0, k * 0.14, 0.05, Vector3(0.22, 0.13, 0.30), NOBLE)
		hanging_sign(root, Vector3(cx - w * 0.5 + 0.10, 0.92, front), roof)
		banner(root, Vector3(cx + 0.0, 1.18, front + 0.012), roof, 0.34)
	if r < 5:
		return mast(root, Vector3(cx, h + rise + 0.04, cz), 0.16)
	# Donjon crénelé sur le front de taille, grue à flèche et roue de carrier.
	var keep := Vector3(-0.38, 0, -0.42)
	block(root, keep.x, 0, keep.z, Vector3(0.64, 2.55, 0.64), NOBLE)
	quoins(root, keep.x, keep.z, 0.64, 0.64, 2.55)
	block(root, keep.x, 2.48, keep.z, Vector3(0.74, 0.10, 0.74), QUOIN)
	for i in 8:
		var a := TAU * i / 8.0
		block(root, keep.x + 0.30 * signf(sin(a)) * minf(1.0, absf(sin(a)) * 1.5), 2.58,
			keep.z + 0.30 * signf(cos(a)) * minf(1.0, absf(cos(a)) * 1.5), Vector3(0.13, 0.16, 0.13), NOBLE)
	for yy: float in [1.70, 2.15]:
		win(root, Vector3(keep.x, yy, keep.z + 0.32), r, 0.10, 0.26)
	win(frame(root, Vector3(keep.x + 0.32, 0, keep.z), PI / 2), Vector3(0, 1.95, 0), r, 0.10, 0.26)
	banner(root, Vector3(keep.x, 2.40, keep.z + 0.33), roof, 0.52)
	beam(root, Vector3(keep.x + 0.22, 2.40, keep.z + 0.20), Vector3(0.52, 2.98, 0.30), 0.07, OAK)
	beam(root, Vector3(keep.x + 0.22, 2.62, keep.z + 0.20), Vector3(0.52, 2.98, 0.30), 0.03, IRON)
	block(root, 0.52, 2.30, 0.30, Vector3(0.012, 0.66, 0.012), TIMBER)
	block(root, 0.52, 2.16, 0.30, Vector3(0.20, 0.14, 0.18), NOBLE)
	var tread := anchor(root, "treuil", Vector3(-0.78, 0.40, 0.48))
	var rim := TorusMesh.new()
	rim.inner_radius = 0.30
	rim.outer_radius = 0.36
	rim.rings = 14
	rim.ring_segments = 4
	m._mesh(tread, Vector3.ZERO, rim, OAK, false).rotation.x = PI / 2
	for k in 4:
		m._box(tread, Vector3.ZERO, Vector3(0.04, 0.66, 0.04), TIMBER).rotation.z = k * PI / 4
	for side: float in [-1.0, 1.0]:
		beam(root, Vector3(-0.78 + side * 0.22, 0, 0.48), Vector3(-0.78, 0.40, 0.48), 0.05, TIMBER)
	beacon(root, Vector3(cx + 0.36, 0.50, front + 0.02), 0.85)
	pennant(root, Vector3(keep.x + 0.30, 2.58, keep.z - 0.30), 0.50, roof)
	return mast(root, Vector3(keep.x, 2.58, keep.z), 0.30)


## Futaie : cabane de rondins au toit vert et sapins (hache) ; II plus grande, bûcher en appentis, III
## grenier, abri de sciage, IV cheminée de pierre, meule de charbonnier ; V tour de guet sur pilotis.
func woodcutters(root: Node3D, r: int) -> Vector3:
	var roof := Palette.roof_of("futaie")
	var logs := "#916347"
	var cx := -0.20
	var cz := 0.08
	var w := _at([0.78, 0.98], r)
	var d := _at([0.60, 0.74], r)
	var h := _at([0.52, 0.68, 1.18], r)
	var rise := _at([0.38, 0.46, 0.54, 0.58], r)
	var front := cz + d * 0.5
	block(root, cx, 0, cz, Vector3(w + 0.10, 0.10, d + 0.10), NOBLE if r >= 4 else PLINTH)
	block(root, cx, 0, cz, Vector3(w, h, d), logs)
	var course := 0.13
	var y := 0.10
	while y < h - 0.04:
		m._cylinder(root, Vector3(cx, y, front + 0.01), 0.045, 0.045, w + 0.04, "#a5734d", 6).rotation.z = PI / 2
		m._cylinder(root, Vector3(cx + w * 0.5 + 0.01, y, cz), 0.045, 0.045, d + 0.04, "#a5734d", 6).rotation.x = PI / 2
		y += course
	for x: float in [-1.0, 1.0]:
		m._cylinder(root, Vector3(cx + x * (w * 0.5 + 0.02), h * 0.5, front + 0.02), 0.05, 0.05, h, "#d4aa75", 6)
	gable(root, Vector3(cx, h, cz), w + 0.20, d + 0.24, rise, roof, logs)
	door(root, Vector3(cx + 0.12, 0, front + 0.03), r, 0.24, 0.44)
	win(root, Vector3(cx - 0.22, 0.34, front + 0.03), r, 0.15, 0.22)
	var fir_h := _at([1.30, 1.45, 1.60, 1.75, 2.30], r)
	fir(root, Vector3(0.70, 0, -0.50), fir_h, 0)
	if r >= 2:
		fir(root, Vector3(0.32, 0, -0.52), fir_h - 0.30, 1)
	var block_at := Vector3(0.58, 0, 0.66)
	m._cylinder(root, block_at + Vector3.UP * 0.12, 0.15, 0.17, 0.24, OAK, 8)
	m._cylinder(root, block_at + Vector3.UP * 0.245, 0.13, 0.13, 0.01, "#d4aa75", 8)
	var axe := anchor(root, "hache", block_at + Vector3(0.02, 0.26, 0))
	beam(axe, Vector3(-0.06, 0.02, 0), Vector3(0.10, 0.34, 0.02), 0.035, "#9f633a")
	m._box(axe, Vector3(-0.04, 0.05, 0), Vector3(0.14, 0.10, 0.02), "#a2b3b2").rotation.z = 0.45
	if r >= 2:
		var shed := lean_to(root, Vector3(cx - w * 0.5, 0, cz), -PI / 2, 0.60, 0.34, 0.42, 0.62, logs, roof, true)
		for k in 5:
			var lx := -0.20 + (k % 3) * 0.20 + (0.10 if k >= 3 else 0.0)
			var log_piece: MeshInstance3D = m._cylinder(shed, Vector3(lx, 0.09 + 0.16 * floori(k / 3.0), 0.16), 0.08, 0.08, 0.28, "#a5734d", 7)
			log_piece.rotation.x = PI / 2
			m._cylinder(shed, Vector3(lx, 0.09 + 0.16 * floori(k / 3.0), 0.305), 0.068, 0.068, 0.01, "#d4aa75", 7).rotation.x = PI / 2
		win(frame(root, Vector3(cx + w * 0.5 + 0.06, 0, cz), PI / 2), Vector3(0, 0.38, 0), r, 0.14, 0.20)
	if r >= 3:
		win(root, Vector3(cx, h + rise * 0.30, cz + d * 0.5 + 0.10), r, 0.14, 0.18)
		for x: float in [-0.24, 0.24]:
			win(root, Vector3(cx + x, 0.92, front + 0.03), r, 0.14, 0.20)
		var shelter := frame(root, Vector3(0.62, 0, 0.30))
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				block(shelter, x * 0.22, 0, z * 0.17, Vector3(0.05, 0.56 + (0.08 if z < 0 else 0.0), 0.05), TIMBER)
		shed_roof(shelter, Vector3(0, 0.56, 0), 0.50, 0.40, 0.08, roof)
		for x: float in [-0.14, 0.14]:
			beam(shelter, Vector3(x, 0, -0.06), Vector3(x, 0.28, 0.06), 0.03, TIMBER)
			beam(shelter, Vector3(x, 0, 0.06), Vector3(x, 0.28, -0.06), 0.03, TIMBER)
		m._cylinder(shelter, Vector3(0, 0.32, 0), 0.07, 0.08, 0.46, logs, 7).rotation.z = PI / 2
	if r >= 4:
		block(root, cx + 0.22, 0, cz - d * 0.5 - 0.08, Vector3(0.24, h + rise + 0.40, 0.20), NOBLE)
		block(root, cx + 0.22, h + rise + 0.36, cz - d * 0.5 - 0.08, Vector3(0.30, 0.06, 0.26), QUOIN)
		var kiln := frame(root, Vector3(-0.90, 0, -0.50))
		m._cylinder(kiln, Vector3.UP * 0.02, 0.22, 0.23, 0.04, "#6b5a4a", 10)
		dome(kiln, Vector3.UP * 0.03, 0.20, 0.24, "#4b4442", 10)
		m._cylinder(kiln, Vector3.UP * 0.28, 0.03, 0.04, 0.06, EMBER, 6, true)
		hanging_sign(root, Vector3(cx + w * 0.5 - 0.06, 0.86, front + 0.03), roof)
		banner(root, Vector3(cx, h - 0.02, front + 0.06), roof, 0.30)
	if r < 5:
		return mast(root, Vector3(cx, h + rise + 0.04, front - 0.02), 0.16)
	# Tour de guet sur pilotis : jambes évasées, plateforme, cabane et toit vert en pyramide.
	var tower := Vector3(-0.40, 0, -0.62)
	var deck := 2.35
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			beam(root, tower + Vector3(x * 0.25, 0, z * 0.24), tower + Vector3(x * 0.17, deck, z * 0.17), 0.065, logs)
	for yy: float in [0.70, 1.50]:
		for side: float in [-1.0, 1.0]:
			beam(root, tower + Vector3(-0.23, yy, side * 0.21), tower + Vector3(0.23, yy + 0.40, side * 0.21), 0.035, TIMBER)
	block(root, tower.x, deck, tower.z, Vector3(0.48, 0.06, 0.48), OAK)
	block(root, tower.x, deck + 0.06, tower.z, Vector3(0.38, 0.40, 0.38), logs)
	win(root, Vector3(tower.x, deck + 0.28, tower.z + 0.19), r, 0.14, 0.18)
	for x: float in [-1.0, 1.0]:
		block(root, tower.x + x * 0.235, deck + 0.06, tower.z + 0.235, Vector3(0.03, 0.18, 0.03), TIMBER)
	block(root, tower.x, deck + 0.22, tower.z + 0.235, Vector3(0.48, 0.03, 0.03), TIMBER)
	pyramid(root, Vector3(tower.x, deck + 0.46, tower.z), 0.30, 0.50, roof)
	for k in 6:
		block(root, tower.x + 0.26, 0.20 + k * 0.36, tower.z + 0.18, Vector3(0.12, 0.025, 0.03), OAK)
	banner(root, Vector3(tower.x, deck - 0.02, tower.z + 0.25), roof, 0.46)
	beacon(root, Vector3(cx + 0.36, 0.48, front + 0.05), 0.85)
	return mast(root, Vector3(tower.x, deck + 0.96, tower.z), 0.06)


## Sapin étroit (rayon borné pour rester sur la parcelle).
func fir(root: Node3D, p: Vector3, height: float, shade: int) -> void:
	var leaf: String = ["#2f6b4a", "#3f7a55", "#467a5a"][shade % 3]
	var radius := minf(0.18 * height + 0.05, 0.42)
	m._cylinder(root, p + Vector3.UP * height * 0.18, 0.05, 0.07, height * 0.36, "#665651", 7)
	for j in 3:
		var tier: MeshInstance3D = m._cylinder(root, p + Vector3.UP * height * (0.42 + j * 0.19), 0.012,
			radius * (1.0 - j * 0.22), height * (0.46 - j * 0.07), leaf, 7)
		tier.rotation.y = j * 0.53


## Serre lunaire : nef de verre en berceau (feuille) ; II plus longue, rempotage en appentis, III claire-voie
## étagée, cabane à semis, IV laiton et pierre, citerne ; V lanterne de verre à flèche.
func greenhouse(root: Node3D, r: int) -> Vector3:
	var glass := Palette.roof_of("serre")
	var cz := -0.10
	var L := _at([0.95, 1.40, 1.40, 1.50], r)
	var R := _at([0.40, 0.52], r)
	var hw := _at([0.20, 0.30], r)
	var ribs := int(_at([3, 4, 4, 5], r))
	block(root, 0, 0, cz, Vector3(L + 0.06, hw, 2.0 * R + 0.06), NOBLE if r >= 4 else PLINTH)
	block(root, 0, hw, cz, Vector3(L + 0.08, 0.035, 2.0 * R + 0.08), BRASS)
	vault(root, Vector3(0, hw + 0.02, cz), L, R, glass, ribs)
	var front := cz + R
	var porch := frame(root, Vector3(0, 0, front))
	block(porch, 0, 0, 0.15, Vector3(0.44, 0.56, 0.30), "#a9e3ef", true)
	for x: float in [-0.22, 0.22]:
		for z: float in [0.0, 0.30]:
			block(porch, x, 0, z, Vector3(0.035, 0.58, 0.035), BRASS)
	gable(porch, Vector3(0, 0.56, 0.16), 0.52, 0.40, 0.18, glass, BRASS)
	door(root, Vector3(0, 0, front + 0.31), r, 0.22, 0.44)
	for side: float in [-1.0, 1.0]:
		var banana := frame(root, Vector3(side * 0.50, 0.0, front + 0.18))
		m._cylinder(banana, Vector3.UP * 0.10, 0.12, 0.09, 0.20, COPPER, 7)
		for j in 3:
			var leaf: MeshInstance3D = m._solid(banana, Vector3(0.08 * (j - 1), 0.32 + j * 0.05, 0), Vector3(0.12, 0.30, 0.08), "#6e995a", 6)
			leaf.rotation.z = (j - 1) * 0.6
	var top := hw + 0.02 + R
	if r >= 2:
		var shed := lean_to(root, Vector3(-L * 0.5 - 0.03, 0, cz), -PI / 2, 0.62, 0.32, 0.46, 0.66, PLANK, glass)
		win(shed, Vector3(0, 0.26, 0.32), r, 0.16, 0.20)
	if r >= 3:
		var L2 := 0.95
		var R2 := 0.30
		block(root, 0, top - 0.10, cz, Vector3(L2, 0.28, 2.0 * R2), "#9fdcea", true)
		block(root, 0, top + 0.16, cz, Vector3(L2 + 0.04, 0.03, 2.0 * R2 + 0.04), BRASS)
		vault(root, Vector3(0, top + 0.18, cz), L2, R2, glass, 3)
		top = top + 0.18 + R2
		var hut := frame(root, Vector3(L * 0.5 + 0.19, 0, cz))
		block(hut, 0, 0, 0, Vector3(0.34, 0.55, 0.56), PLANK)
		shed_roof(frame(hut, Vector3.ZERO, PI / 2), Vector3(0, 0.55, 0), 0.56, 0.30, 0.10, glass)
		win(hut, Vector3(0, 0.30, 0.28), r, 0.13, 0.18)
	anchor(root, "brume", Vector3(0, top + 0.04, cz)).set_meta(&"span", L if r < 3 else 0.95)
	if r >= 4:
		var tank := frame(root, Vector3(-0.86, 0, -0.66))
		for x: float in [-0.10, 0.10]:
			for z: float in [-0.10, 0.10]:
				block(tank, x, 0, z, Vector3(0.04, 0.46, 0.04), TIMBER)
		m._cylinder(tank, Vector3.UP * 0.64, 0.15, 0.15, 0.36, COPPER, 10)
		cone(tank, Vector3.UP * 0.82, 0.17, 0.14, glass, 10)
		for side: float in [-1.0, 1.0]:
			pennant(root, Vector3(side * (L * 0.5 - 0.02), hw, front - 0.04), 0.80, glass)
		hanging_sign(root, Vector3(L * 0.5 + 0.19, 0.48, cz + 0.28), glass)
	if r < 5:
		return mast(root, Vector3(0, top + 0.02, cz), 0.12)
	# Lanterne de verre octogonale, coupole de laiton et flèche de cristal : la serre luit la nuit.
	var base := top - 0.04
	octagon(root, Vector3(0, base, cz), 0.30, 0.06, BRASS)
	m._cylinder(root, Vector3(0, base + 0.635, cz), 0.26, 0.28, 1.15, "#b9ecf5", 8, true).rotation.y = PI / 8
	m._cylinder(root, Vector3(0, base + 0.62, cz), 0.31, 0.31, 0.04, BRASS, 8).rotation.y = PI / 8
	for k in 8:
		var a := k * PI / 4
		block(root, 0.28 * sin(a), base, cz + 0.28 * cos(a), Vector3(0.03, 1.21, 0.03), BRASS)
	dome(root, Vector3(0, base + 1.21, cz), 0.32, 0.36, BRASS, 8)
	m._cylinder(root, Vector3(0, base + 1.82, cz), 0.0, 0.09, 0.54, "#d9f4ff", 6, true)
	for side: float in [-1.0, 1.0]:
		beacon(root, Vector3(side * 0.30, 0.0, front + 0.44), 0.85)
	return mast(root, Vector3(0, base + 1.55, cz), 0.56)


## Jardin des simples : cabane d’herboriste et carrés (fleur) ; II pergola fleurie, III maison à étage et
## séchoir, IV puits, cadran solaire ; V tonnelle à trois étages, lanternes et roses grimpantes.
func garden(root: Node3D, r: int) -> Vector3:
	var roof := Palette.roof_of("jardin")
	var wall := "#e2d3b0"
	var cx := -0.55
	var cz := -0.20
	var w := _at([0.62, 0.78, 0.90], r)
	var d := _at([0.52, 0.62, 0.70], r)
	var h := _at([0.50, 0.64, 1.16], r)
	var rise := _at([0.30, 0.36, 0.44, 0.46], r)
	var front := cz + d * 0.5
	block(root, cx, 0, cz, Vector3(w + 0.10, 0.10, d + 0.10), NOBLE if r >= 4 else PLINTH)
	block(root, cx, 0, cz, Vector3(w, h, d), wall)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			block(root, cx + x * (w * 0.5 - 0.02), 0, cz + z * (d * 0.5 - 0.02), Vector3(0.06, h, 0.06), TIMBER)
	gable(root, Vector3(cx, h, cz), w + 0.18, d + 0.24, rise, roof, wall)
	door(root, Vector3(cx, 0, front), r, 0.24, 0.44)
	win(frame(root, Vector3(cx + w * 0.5, 0, cz), PI / 2), Vector3(0, 0.34, 0), r, 0.15, 0.22)
	var beds := 2 if r == 1 else 3
	for i in beds:
		var bed := frame(root, Vector3(0.10 + i * 0.36, 0, 0.36))
		block(bed, 0, 0, 0, Vector3(0.28, 0.14, 0.74), "#866d5b")
		for k in 3:
			m._solid(bed, Vector3(0, 0.20, -0.24 + k * 0.24), Vector3(0.22, 0.20, 0.20), ["#738c60", "#86a05e", "#5f8a6a"][(i + k) % 3], 7)
			m._solid(bed, Vector3(0.04, 0.29, -0.24 + k * 0.24), Vector3(0.09, 0.08, 0.09), ["#db869d", "#e8c75a", "#a98bd0"][(i + k) % 3], 6)
	anchor(root, "fleurs", Vector3(0.10 + (beds - 1) * 0.18, 0.30, 0.36))
	if r >= 2:
		for x: float in [-0.04, 0.96]:
			for z: float in [0.02, 0.72]:
				block(root, x, 0, z, Vector3(0.05, 0.92, 0.05), TIMBER)
		for z: float in [0.02, 0.72]:
			block(root, 0.46, 0.92, z, Vector3(1.08, 0.05, 0.05), OAK)
		for k in 5:
			block(root, -0.02 + k * 0.245, 0.97, 0.37, Vector3(0.03, 0.03, 0.80), OAK)
		for k in 4:
			m._solid(root, Vector3(0.06 + k * 0.28, 1.02, 0.20 + (k % 2) * 0.34), Vector3(0.30, 0.10, 0.26), roof, 7)
			m._solid(root, Vector3(0.10 + k * 0.28, 1.06, 0.26 + (k % 2) * 0.34), Vector3(0.07, 0.06, 0.07), "#db869d", 6)
		for x: float in [-0.04, 0.96]:
			m._solid(root, Vector3(x, 0.50, 0.72), Vector3(0.10, 0.70, 0.10), LEAF, 6)
	if r >= 3:
		timbering(frame(root, Vector3(cx, 0, front + 0.014)), w, 0.66, h, [-0.18, 0.18])
		for x: float in [-0.26, 0.26]:
			win(root, Vector3(cx + x, 0.92, front), r, 0.13, 0.20)
		var rack := frame(root, Vector3(-0.62, 0, -0.76))
		for x: float in [-0.24, 0.24]:
			block(rack, x, 0, 0, Vector3(0.04, 0.62, 0.04), TIMBER)
		block(rack, 0, 0.60, 0, Vector3(0.54, 0.04, 0.04), OAK)
		for i in 5:
			m._solid(rack, Vector3(-0.18 + i * 0.09, 0.48, 0), Vector3(0.07, 0.18, 0.07), ["#7f9a5c", "#a0a35a", "#9b7fc4", "#6f8f6a", "#c9a35a"][i], 6)
	if r >= 4:
		var well := frame(root, Vector3(-0.92, 0, 0.55))
		m._cylinder(well, Vector3.UP * 0.13, 0.15, 0.16, 0.26, NOBLE, 10)
		m._cylinder(well, Vector3.UP * 0.265, 0.12, 0.12, 0.02, "#4c838c", 10)
		for x: float in [-0.13, 0.13]:
			block(well, x, 0, 0, Vector3(0.04, 0.56, 0.04), TIMBER)
		gable(well, Vector3.UP * 0.56, 0.26, 0.38, 0.14, roof, TIMBER, true)
		var dial := frame(root, Vector3(0.46, 0, 0.84))
		m._cylinder(dial, Vector3.UP * 0.12, 0.05, 0.07, 0.24, NOBLE, 8)
		m._cylinder(dial, Vector3.UP * 0.25, 0.11, 0.11, 0.02, GILT, 12)
		m._box(dial, Vector3(0, 0.30, 0), Vector3(0.012, 0.08, 0.10), BRASS).rotation.x = 0.6
		hanging_sign(root, Vector3(cx + w * 0.5 - 0.06, 0.90, front), roof)
		banner(root, Vector3(cx, 1.12, front + 0.016), roof, 0.34)
	if r < 5:
		return mast(root, Vector3(cx, h + rise + 0.04, front - 0.02), 0.14)
	# Tonnelle à trois étages : treillages, toits évasés vert tendre, roses et lanternes.
	var tower := Vector3(0.40, 0, -0.42)
	var y0 := 0.0
	var tiers := [[0.38, 0.78], [0.28, 0.62], [0.19, 0.50]]
	for t in tiers.size():
		var half: float = tiers[t][0]
		var tall: float = tiers[t][1]
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				block(root, tower.x + x * half, y0, tower.z + z * half, Vector3(0.05, tall, 0.05), OAK)
		for side: float in [-1.0, 1.0]:
			beam(root, Vector3(tower.x - half, y0 + 0.05, tower.z + side * half), Vector3(tower.x + half, y0 + tall - 0.05, tower.z + side * half), 0.025, OAK)
			beam(root, Vector3(tower.x + side * half, y0 + 0.05, tower.z - half), Vector3(tower.x + side * half, y0 + tall - 0.05, tower.z + half), 0.025, OAK)
			m._solid(root, Vector3(tower.x + side * half, y0 + tall * 0.55, tower.z + half), Vector3(0.12, tall * 0.7, 0.12), "#5f8a5a", 6)
			m._solid(root, Vector3(tower.x + side * half, y0 + tall * 0.75, tower.z + half + 0.04), Vector3(0.08, 0.08, 0.08), "#db869d", 6)
		block(root, tower.x, y0 + tall, tower.z, Vector3(half * 2 + 0.06, 0.04, half * 2 + 0.06), OAK)
		beacon(root, Vector3(tower.x, y0 + tall - 0.34, tower.z + half), 0.7)
		if t < 2:
			flared(root, Vector3(tower.x, y0 + tall + 0.04, tower.z), half + 0.10, half - 0.04, 0.18, roof)
			y0 += tall + 0.18
		else:
			pyramid(root, Vector3(tower.x, y0 + tall + 0.04, tower.z), half + 0.12, 0.46, roof)
			y0 += tall + 0.50
	banner(root, Vector3(tower.x, 0.74, tower.z + 0.40), roof, 0.40)
	beacon(root, Vector3(cx + 0.24, 0.48, front + 0.02), 0.85)
	return mast(root, Vector3(tower.x, y0, tower.z), 0.06)


# --- Pièces héritées du lot 2 : Académie, comptoir, mobilier ---------------------------------------

## Détails de l’Académie par rang autour du château du jeu : horloges, vitraux, tourelles et lanterne.
func academy(root: Node3D, rank: int) -> void:
	rank = clampi(rank, 1, 5)
	var details := frame(root, Vector3.ZERO)
	details.name = "Modele_academie"
	clock_face(details, Vector3(1.34, 3.24, -0.20), 0)
	clock_face(details, Vector3(1.93, 3.24, -0.79), PI / 2)
	clock_face(details, Vector3(1.34, 3.24, -1.38), PI)
	clock_face(details, Vector3(0.75, 3.24, -0.79), -PI / 2)
	for x: float in [-1.06, 1.06]:
		stained_glass(details, Vector3(x, 1.85, 0.74), 0, "#8097db")
	if rank >= 2:
		stained_glass(details, Vector3(1.70, 1.67, -0.39), PI / 2, "#ac8bc5")
	if rank >= 3:
		stained_glass(details, Vector3(-1.70, 1.67, -0.39), -PI / 2, "#ac8bc5")
	if rank >= 4:
		clock_face(details, Vector3(-1.62, 2.29, 0.26), 0)
	if rank == 5:
		for x: float in [-0.50, 0.50]:
			m._banner(details, Vector3(x, 2.73, 0.54), "#73568c")
	signs.mount(details, "academie", Vector3(0, 4.08, 0.12), 0.9, CAMERA_YAW, rank)
	for side: float in [-1.0, 1.0]:
		lamp(details, Vector3(side * 0.71, 1.21, 1.56))
	for i in range(1, rank):
		var side := -1 if i % 2 else 1
		var p := Vector3(side * 2.08, 0.46, -1.15 if i <= 2 else 0.81)
		m._cylinder(details, p + Vector3.UP * 0.70, 0.31, 0.37, 1.40, "#bbae9c", 8)
		m._cylinder(details, p + Vector3.UP * 1.78, 0.018, 0.42, 0.80, Architecture.SLATE, 8)
		m._cylinder(details, p + Vector3.UP * 1.35, 0.35, 0.34, 0.11, BRASS, 8)
		for a: float in [0.0, PI * 0.50, PI]:
			var face := frame(details, p + Vector3(0.31 * sin(a), 0.97, 0.31 * cos(a)), a)
			m._window(face, Vector3.ZERO, 0.14, 0.29, "#edcb90")
		finial(details, p + Vector3.UP * 2.17)


func finial(root: Node3D, p: Vector3) -> void:
	m._cylinder(root, p + Vector3.UP * 0.22, 0.012, 0.030, 0.48, FINIAL, 8)
	m._box(root, p + Vector3(0.11, 0.34, 0), Vector3(0.22, 0.13, 0.025), "#a55659")


func lamp(root: Node3D, at: Vector3) -> void:
	var arm := frame(root, at)
	m._box(arm, Vector3(0, 0.15, 0.095), Vector3(0.06, 0.055, 0.25), IRON)
	m._cylinder(arm, Vector3(0, 0.065, 0.185), 0.085, 0.115, 0.10, IRON, 4)
	m._cylinder(arm, Vector3(0, -0.045, 0.185), 0.088, 0.057, 0.15, "#ffcc7c", 4, true)
	m._cylinder(arm, Vector3(0, -0.13, 0.185), 0.076, 0.042, 0.044, IRON, 4)


func crate(root: Node3D, at: Vector3, size := 0.32) -> void:
	var box := frame(root, at)
	box.scale = Vector3.ONE * size
	m._box(box, Vector3.UP * 0.48, Vector3(1, 0.96, 0.89), OAK)
	for y: float in [0.14, 0.81]:
		m._box(box, Vector3.UP * y, Vector3(1.05, 0.13, 0.95), "#d0a578")
	beam(box, Vector3(-0.39, 0.19, 0.47), Vector3(0.39, 0.78, 0.47), 0.13, TIMBER)


func awning(root: Node3D, p: Vector3, width: float, depth: float, dye: String) -> void:
	var top := frame(root, p)
	for i in 5:
		var x := width * ((i + 0.5) / 5.0 - 0.5)
		var tint := dye if i % 2 == 0 else "#d7c8a9"
		var strip: MeshInstance3D = m._box(top, Vector3(x, -0.06, depth * 0.5), Vector3(width / 5.0, 0.049, depth + 0.025), tint)
		strip.rotation.x = atan2(0.12, depth)
		m._box(top, Vector3(x, -0.154, depth), Vector3(width / 5.0, 0.080, 0.04), tint)
	for side: float in [-1.0, 1.0]:
		beam(top, Vector3(side * width * 0.43, -0.29, 0), Vector3(side * width * 0.43, -0.12, depth * 0.84), 0.048, TIMBER)


func balcony(root: Node3D, width: float, y: float) -> void:
	m._box(root, Vector3(0, y, 0.145), Vector3(width, 0.085, 0.365), OAK)
	m._box(root, Vector3(0, y + 0.25, 0.30), Vector3(width, 0.06, 0.064), TIMBER)
	for i in 4:
		var x := width * (float(i) / 3 - 0.5) * 0.90
		m._box(root, Vector3(x, y + 0.13, 0.30), Vector3(0.047, 0.23, 0.053), TIMBER)
	for side: float in [-1.0, 1.0]:
		beam(root, Vector3(side * width * 0.37, y - 0.23, 0), Vector3(side * width * 0.37, y, 0.26), 0.068, TIMBER)

func anvil(root: Node3D, at: Vector3) -> void:
	var tool := frame(root, at)
	m._cylinder(tool, Vector3.UP * 0.19, 0.22, 0.25, 0.38, OAK, 7)
	m._box(tool, Vector3.UP * 0.42, Vector3(0.47, 0.095, 0.29), IRON)
	m._box(tool, Vector3.UP * 0.52, Vector3(0.25, 0.15, 0.21), IRON)
	m._box(tool, Vector3.UP * 0.65, Vector3(0.53, 0.13, 0.26), "#a1a7aa")
	m._cylinder(tool, Vector3(0.34, 0.63, 0), 0.018, 0.12, 0.26, "#91979a", 5).rotation.z = -PI * 0.5


func cut_log(root: Node3D, at: Vector3, length: float, radius: float) -> void:
	m._cylinder(root, at, radius * 0.92, radius, length, "#916347", 8).rotation.x = PI / 2
	for end: float in [-1.0, 1.0]:
		m._cylinder(root, at + Vector3.BACK * end * length * 0.50, radius * 0.81, radius * 0.81, 0.021, "#d4aa75", 8).rotation.x = PI / 2


func waterwheel(root: Node3D, at: Vector3, radius: float) -> void:
	var face := frame(root, at)
	var rim := TorusMesh.new()
	rim.inner_radius = radius * 0.76
	rim.outer_radius = radius
	rim.rings = 12
	rim.ring_segments = 4
	m._mesh(face, Vector3.ZERO, rim, OAK, false).rotation.x = PI / 2
	for i in 4:
		m._box(face, Vector3.ZERO, Vector3(0.083, radius * 1.86, 0.10), TIMBER).rotation.z = i * PI / 4
	for i in 8:
		var a := i * TAU / 8
		m._box(face, Vector3(sin(a), cos(a), 0) * radius, Vector3(0.16, 0.075, 0.29), "#bb8e5e").rotation.z = -a
	m._cylinder(face, Vector3.ZERO, radius * 0.18, radius * 0.18, 0.22, IRON, 8).rotation.x = PI / 2

## Marché : la halle rayée couvre deux comptoirs dos à dos, ouverts sur la rue et sur la cour.
func shop(root: Node3D, rank: int, dye := "#b44f63") -> void:
	var roof_y := 1.10 + 0.055 * rank
	for side: float in [-1.0, 1.0]:
		var stall := frame(root, Vector3(0, 0, side * 0.02), 0.0 if side > 0 else PI)
		for x: float in [-0.74, 0.74]:
			m._box(stall, Vector3(x, (roof_y - 0.13) * 0.5, 0.57), Vector3(0.078, roof_y - 0.13, 0.084), TIMBER)
		awning(stall, Vector3(0, roof_y, 0), 1.83, 0.71, dye)
		m._box(stall, Vector3(0, 0.29, 0.45), Vector3(1.37, 0.52, 0.33), OAK)
		m._box(stall, Vector3(0, 0.54, 0.46), Vector3(1.52, 0.092, 0.43), "#dcc49c")
		m._box(stall, Vector3(0, 0.32, 0.63), Vector3(0.89, 0.30, 0.027), dye)
		for i in 3:
			m._box(stall, Vector3(-0.47 + i * 0.44, 0.61, 0.45), Vector3(0.38, 0.095, 0.28), TIMBER)
			for j in 2:
				m._solid(stall, Vector3(-0.55 + i * 0.44 + j * 0.16, 0.71, 0.46), Vector3(0.19, 0.18, 0.20), ["#cb835e", "#a3af74", "#cba653"][i], 6)
	crate(root, Vector3(-0.80, 0, -0.53), 0.33)
	if rank >= 2:
		crate(root, Vector3(-0.81, 0.32, -0.53), 0.27)
	if rank >= 3:
		for x: float in [-0.78, 0.78]:
			m._box(root, Vector3(x, roof_y + 0.16, 0), Vector3(0.044, 0.36, 0.044), BRASS)
			m._box(root, Vector3(x + 0.09, roof_y + 0.26, 0), Vector3(0.19, 0.12, 0.027), dye)
	if rank >= 4:
		var balance := frame(root, Vector3(0.79, 0.88, 0.18), PI / 2)
		m._box(balance, Vector3.UP * 0.05, Vector3(0.48, 0.044, 0.049), BRASS)
		for x: float in [-0.18, 0.18]:
			m._box(balance, Vector3(x, -0.05, 0), Vector3(0.026, 0.17, 0.025), BRASS)
			m._cylinder(balance, Vector3(x, -0.14, 0), 0.11, 0.048, 0.067, BRASS, 8)
	if rank == 5:
		for end: float in [-1.0, 1.0]:
			awning(frame(root, Vector3(0, roof_y + 0.20, end * 0.04), 0.0 if end > 0 else PI), Vector3.ZERO, 0.90, 0.31, dye)
		m._box(root, Vector3(0, roof_y + 0.12, 0), Vector3(0.72, 0.22, 0.38), OAK)

func clock_face(root: Node3D, at: Vector3, yaw: float) -> void:
	var dial := frame(root, at, yaw)
	m._cylinder(dial, Vector3.ZERO, 0.40, 0.40, 0.11, BRASS, 16).rotation.x = PI / 2
	m._cylinder(dial, Vector3.BACK * 0.077, 0.33, 0.33, 0.045, "#f1deb1", 16, true).rotation.x = PI / 2
	for i in 8:
		var a := i * TAU / 8
		m._box(dial, Vector3(0.278 * sin(a), 0.278 * cos(a), 0.11), Vector3(0.035, 0.056, 0.025), IRON).rotation.z = -a
	beam(dial, Vector3(0, 0, 0.14), Vector3(-0.13, 0.14, 0.14), 0.043, IRON)
	beam(dial, Vector3(0, 0, 0.14), Vector3(0.052, 0.22, 0.14), 0.035, IRON)
	m._cylinder(dial, Vector3.BACK * 0.15, 0.040, 0.040, 0.03, BRASS, 6).rotation.x = PI / 2


func stained_glass(root: Node3D, at: Vector3, yaw: float, tint: String) -> void:
	var bay := frame(root, at, yaw)
	m._box(bay, Vector3.ZERO, Vector3(0.46, 0.79, 0.07), "#494856")
	m._cylinder(bay, Vector3(0, 0.37, 0), 0.23, 0.23, 0.078, "#494856", 12).rotation.x = PI / 2
	for i in 2:
		m._box(bay, Vector3(-0.097 + i * 0.194, 0.0, 0.052), Vector3(0.158, 0.70, 0.043), tint if i == 0 else "#93c7cc", true)
	m._cylinder(bay, Vector3(0, 0.36, 0.06), 0.168, 0.168, 0.044, "#e7be89", 8, true).rotation.x = PI / 2
	m._box(bay, Vector3(0, -0.03, 0.095), Vector3(0.21, 0.21, 0.03), "#cb90ae", true).rotation.z = PI / 4
	m._box(bay, Vector3(0, -0.41, 0.03), Vector3(0.54, 0.075, 0.14), STONE)
