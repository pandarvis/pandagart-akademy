extends RefCounted
## Modèles des 13 familles du bourg, niveaux I à V (Ville v2 · lot 2). Portés de ville/details_bourg.gd et
## ville/parcelles.gd. Pièces en coordonnées locales de façade : +Z regarde la rue, -Z la cour.
## Chaque famille a une dominante (Palette.FAMILIES), une silhouette et une enseigne de métier
## (city_signs.gd) posée sur son ancrage de façade dès le niveau I ; chaque rang ajoute du volume.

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
## Familles dessinées par ce module, Académie comprise (qui garde le château du jeu).
const FAMILIES: Array[String] = ["academie", "maison", "marche", "grenier", "bibliotheque", "observatoire",
	"atelier", "forge", "scierie", "carriere", "futaie", "serre", "jardin"]
## Azimut de la caméra de rue : l’enseigne se présente de trois quarts face à elle.
const CAMERA_YAW := 0.31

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


## Volume du modèle à chaque rang : il gagne en emprise et surtout en hauteur.
static func model_scale(rank: int) -> Vector3:
	return Vector3(1.10 + 0.031 * (rank - 1), 1.27 + 0.080 * (rank - 1), 1.04 + 0.013 * (rank - 1))


## Bâtiment complet sur sa parcelle (2,37 × 1,96) : socle, seuil, haie de cour, modèle et enseigne.
## site_yaw est l’orientation de la façade dans la cité, pour tourner l’enseigne vers la caméra.
func plot(root: Node3D, kind: String, rank: int, site_yaw := 0.0) -> Node3D:
	rank = clampi(rank, 1, 5)
	m._box(root, Vector3.DOWN * 0.020, Vector3(2.37, 0.119, 1.96), "#7e826f")
	m._box(root, Vector3(0, 0.025, 1.0), Vector3(0.82, 0.09, 0.26), "#b4a893")
	for j in 3:
		m._solid(root, Vector3(-0.71 + j * 0.37, 0.16, -0.90), Vector3(0.49, 0.29, 0.26), "#546e60", 8)
	for side: float in [-1.0, 1.0]:
		m._box(root, Vector3(side * 0.94, 0.105, -0.90), Vector3(0.14, 0.20, 0.18), "#aca08d")
	var model := frame(root, Vector3(0, 0.049, -0.04))
	model.name = "Modele_" + kind
	model.scale = model_scale(rank)
	match kind:
		"maison": cottage(model, rank)
		"atelier": workshop(model, rank)
		"forge": smithy(model, rank)
		"bibliotheque": library(model, rank)
		"futaie":
			woodcutters(model, rank)
			tree(model, Vector3(0.60, 0, -0.32), 1.42 + 0.05 * rank, true, 0)
			if rank >= 2:
				tree(model, Vector3(0.24, 0, -0.64), 1.02, true, 1)
		"scierie": sawmill(model, rank)
		"serre":
			arch.conservatory(model)
			greenhouse(model, rank)
		"carriere":
			for i in 3:
				m._box(model, Vector3(-0.23 + i * 0.30, 0.16 + i * 0.10, -0.27), Vector3(0.53, 0.32 + i * 0.20, 0.79), "#9395a0")
			for i in 3:
				m._box(model, Vector3(-0.50 + i * 0.34, 0.13, 0.47), Vector3(0.31, 0.26, 0.34), "#b9b1a3")
			m._box(model, Vector3(-0.73, 0.63, -0.23), Vector3(0.12, 1.26, 0.14), WOOD)
			m._box(model, Vector3(-0.38, 1.25, -0.23), Vector3(0.84, 0.13, 0.15), WOOD)
			m._box(model, Vector3(-0.51, 1.05, -0.23), Vector3(0.58, 0.074, 0.09), WOOD).rotation.z = 0.76
			m._box(model, Vector3(-0.04, 0.92, -0.23), Vector3(0.024, 0.55, 0.027), BRASS)
		"observatoire":
			m._cylinder(model, Vector3.UP * 0.43, 0.66, 0.72, 0.86, "#c4b498", 12)
			m._solid(model, Vector3.UP * 0.89, Vector3(1.40, 1.06, 1.40), "#354f82", 9)
			m._cylinder(model, Vector3.UP * 0.90, 0.73, 0.73, 0.085, BRASS, 12)
			m._window(model, Vector3(0, 0.42, 0.65), 0.23, 0.38, "#a9d8d1")
			var scope: MeshInstance3D = m._cylinder(model, Vector3(0.39, 1.42, 0), 0.102, 0.14, 0.95, BRASS, 8)
			scope.rotation.z = -0.88
		"grenier":
			granary(model)
			for x: float in [-0.63, -0.28, 0.07]:
				barrel(model, Vector3(x, 0, 0.65))
		"marche": shop(model, rank)
		"jardin":
			for x: float in [-0.52, 0.40]:
				m._box(model, Vector3(x, 0.06, 0), Vector3(0.67, 0.14, 1.44), "#866d5b")
				for z: float in [-0.44, 0.0, 0.44]:
					m._solid(model, Vector3(x, 0.19, z), Vector3(0.46, 0.29, 0.32), "#738c60", 8)
					m._solid(model, Vector3(x + 0.08, 0.31, z), Vector3(0.115, 0.12, 0.13), "#db869d", 7)
	if kind in ["jardin", "grenier", "carriere", "observatoire"]:
		civic(model, kind, rank)
	_crest(model, kind, rank, CAMERA_YAW - site_yaw)
	return model


## Ancrages de faîtage de l’enseigne : ils suivent le vrai faîtage, le treillage ou la charpente.
func _crest(model: Node3D, kind: String, rank: int, yaw: float) -> void:
	match kind:
		"maison": signs.mount(model, kind, Vector3(0, 1.76 + 0.14 * (rank - 1), 0.18), 1.0, yaw, rank)
		"futaie": signs.mount(model, kind, Vector3(-0.43, 1.25, -0.04), 0.91, yaw, rank)
		"serre": signs.mount(model, kind, Vector3(0, 1.52, -0.53), 0.97, yaw, rank)
		"atelier": signs.mount(model, kind, Vector3(-0.34, 1.32, 0.19), 1.0, yaw, rank)
		"forge":
			# Enseigne sur potence en fer, au flanc de la cheminée.
			var top := 1.46 + 0.14 * (rank - 1)
			var corner := Vector3(0.35, top, 0.34)
			beam(model, Vector3(-0.42, top, -0.52), corner, 0.11, IRON_BRACKET)
			beam(model, Vector3(-0.42, top - 0.44, -0.52), corner, 0.072, IRON_BRACKET)
			signs.mount(model, kind, corner + Vector3.UP * 0.045, 0.94, yaw, rank)
		"scierie": signs.mount(model, kind, Vector3(-0.25, 1.59 + (0.30 if rank == 5 else 0.0), 0.48), 0.98, yaw, rank)
		"marche": signs.mount(model, kind, Vector3(0, 1.10 + 0.055 * rank + (0.33 if rank == 5 else 0.0), 0), 1.15, yaw, rank)
		"jardin": signs.mount(model, kind, Vector3(0, 0.98, -0.56), 1.17, yaw, rank)
		"carriere": signs.mount(model, kind, Vector3(-0.49, 1.30, -0.23), 1.04, yaw, rank)
		"grenier": signs.mount(model, kind, Vector3(0.34, 1.25, 0), 1.12, yaw, rank)
		"bibliotheque": signs.mount(model, kind, Vector3(0, 1.84 + 0.08 * rank, 0.06), 1.16, yaw, rank)
		"observatoire": signs.mount(model, kind, Vector3(-0.19, 1.36, -0.16), 1.04, yaw, rank)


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


func barrel(root: Node3D, p: Vector3) -> void:
	m._cylinder(root, p + Vector3.UP * 0.18, 0.157, 0.157, 0.36, "#a87c55", 10)
	for h: float in [0.08, 0.27]:
		m._cylinder(root, p + Vector3.UP * h, 0.164, 0.164, 0.032, "#635b5a", 10)


func tree(root: Node3D, p: Vector3, h: float, fir: bool, shade: int) -> void:
	var leaf: String = ["#416b56", "#4f7a5f", "#79835f", "#907968", "#617e77"][shade % 5]
	m._cylinder(root, p + Vector3.UP * h * 0.29, 0.064 * h, 0.087 * h, h * 0.59, "#665651", 7)
	if fir:
		for j in 3:
			m._cylinder(root, p + Vector3.UP * h * (0.48 + j * 0.21), 0.012, h * (0.35 - j * 0.072), h * (0.64 - j * 0.10), leaf, 7).rotation.y = j * 0.53
	else:
		for j in 3:
			var angle := j * 2.1 + shade * 0.5
			var crown := p + Vector3(cos(angle) * 0.17, 0.71 + j * 0.085, sin(angle) * 0.19) * h
			m._solid(root, crown, Vector3(0.62, 0.67, 0.67) * h, leaf, 7).rotation.y = angle


func lamp(root: Node3D, at: Vector3) -> void:
	var arm := frame(root, at)
	m._box(arm, Vector3(0, 0.15, 0.095), Vector3(0.06, 0.055, 0.25), IRON)
	m._cylinder(arm, Vector3(0, 0.065, 0.185), 0.085, 0.115, 0.10, IRON, 4)
	m._cylinder(arm, Vector3(0, -0.045, 0.185), 0.088, 0.057, 0.15, "#ffcc7c", 4, true)
	m._cylinder(arm, Vector3(0, -0.13, 0.185), 0.076, 0.042, 0.044, IRON, 4)


func pot(root: Node3D, at: Vector3, scale_factor := 1.0, flowers := false) -> void:
	var pot_root := frame(root, at)
	pot_root.scale = Vector3.ONE * scale_factor
	m._cylinder(pot_root, Vector3.UP * 0.13, 0.145, 0.096, 0.26, "#a76d56", 7)
	m._cylinder(pot_root, Vector3.UP * 0.25, 0.159, 0.154, 0.060, "#ca9671", 7)
	for i in 3:
		var angle := TAU * i / 3.0
		var sprig: MeshInstance3D = m._solid(pot_root, Vector3(0.085 * cos(angle), 0.36, 0.085 * sin(angle)),
			Vector3(0.13, 0.25, 0.12), [LEAF, "#749675", "#536c64"][i], 6)
		sprig.rotation.z = -0.42 * cos(angle)
		if flowers:
			m._solid(pot_root, sprig.position + Vector3.UP * 0.13, Vector3.ONE * 0.09, "#c18a96", 5)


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


## Maison : pignon en terre cuite sur rue, colombages, volets et fenêtres de cour ; clef dorée au faîte.
func cottage(root: Node3D, rank: int) -> void:
	var w := 1.24 + minf(rank - 1, 2) * 0.11
	var h := 0.93 + 0.14 * (rank - 1)
	var d := 1.18
	var hue := "#e4cfa6"
	var tile := "#984630"
	m._box(root, Vector3.UP * 0.10, Vector3(w + 0.16, 0.2, d + 0.15), "#817f7d")
	m._box(root, Vector3.UP * (0.16 + h * 0.5), Vector3(w, h, d), hue)
	m._roof(root, Vector3.UP * (h + 0.16), w + 0.21, d + 0.29, 0.66, tile, hue)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			m._box(root, Vector3(x * (w * 0.5 - 0.035), h * 0.5 + 0.15, z * d * 0.50), Vector3(0.082, h, 0.10), WOOD)
		var side := frame(root, Vector3(x * (w * 0.50 + 0.012), h * 0.62, 0), x * PI * 0.5)
		m._window(side, Vector3.ZERO, 0.21, 0.33, "#ecbd7f")
	m._box(root, Vector3(0, h + 0.09, 0), Vector3(w + 0.09, 0.08, d + 0.08), WOOD)
	m._box(root, Vector3(0.23, 0.44, 0.60), Vector3(0.34, 0.66, 0.073), "#594b46")
	m._box(root, Vector3(0.23, 0.10, 0.74), Vector3(0.51, 0.11, 0.29), "#b7aa94")
	m._window(root, Vector3(-0.34, h * 0.64, 0.61), 0.26, 0.36, "#f1c889")
	m._window(root, Vector3(0, h + 0.34, 0.726), 0.16, 0.22, "#caba95")
	# Deux croisées et une sablière donnent aussi une adresse à la façade sur cour.
	var rear := frame(root, Vector3(0, 0, -0.606), PI)
	for u: float in [-0.31, 0.31]:
		m._window(rear, Vector3(u, h * 0.62, 0.018), 0.21, 0.34, "#ceab82")
		for side: float in [-1.0, 1.0]:
			m._box(rear, Vector3(u + side * 0.151, h * 0.62, 0.044), Vector3(0.080, 0.34, 0.037), "#596b6a")
	m._box(rear, Vector3(0, 0.27, 0.005), Vector3(w + 0.04, 0.07, 0.07), WOOD)
	m._window(rear, Vector3(0, h + 0.31, 0.024), 0.16, 0.19, "#e9bd7a")
	m._chimney(root, Vector3(-0.35, h + 0.21, -0.19), "#8c7873")
	house_details(root, rank, w, h)
	if rank >= 3:
		m._box(root, Vector3(-0.70, 0.47, -0.15), Vector3(0.49, 0.90, 0.76), hue)
		m._roof(root, Vector3(-0.70, 0.93, -0.15), 0.62, 0.92, 0.35, tile, hue)
	if rank >= 4:
		var dormer := frame(root, Vector3(w * 0.33, h + 0.47, 0.12), PI / 2)
		m._box(dormer, Vector3.ZERO, Vector3(0.38, 0.34, 0.36), hue)
		m._roof(dormer, Vector3.UP * 0.17, 0.49, 0.50, 0.23, tile, hue)
		m._window(dormer, Vector3(0, 0, 0.19), 0.14, 0.18, "#ffe1a3")
	if rank == 5:
		finial(root, Vector3(0, h + 0.86, -0.42))


func house_details(root: Node3D, rank: int, w: float, h: float) -> void:
	var facade := frame(root, Vector3(0, 0, 0.634))
	var shutters := "#53817b"
	# Le pignon reste lisible depuis la rue et depuis la cour orientée vers la caméra.
	for gable: Node3D in [frame(root, Vector3(0, 0, 0.711)), frame(root, Vector3(0, 0, -0.711), PI)]:
		for side: float in [-1.0, 1.0]:
			beam(gable, Vector3(0, h + 0.115, 0.012), Vector3(side * w * 0.34, h + 0.40, 0.012), 0.065, TIMBER)
			beam(gable, Vector3(side * w * 0.45, 0.22, 0.006), Vector3(side * w * 0.28, 0.47, 0.006), 0.066, TIMBER)
		m._box(gable, Vector3(0, h + 0.41, 0.015), Vector3(0.072, 0.55, 0.084), TIMBER)
	for side: float in [-1.0, 1.0]:
		m._box(facade, Vector3(-0.34 + side * 0.203, h * 0.64, 0.042), Vector3(0.112, 0.38, 0.053), shutters)
		m._box(facade, Vector3(-0.34 + side * 0.203, h * 0.64 - 0.11, 0.079), Vector3(0.117, 0.044, 0.035), OAK)
		m._box(facade, Vector3(0.23 + side * 0.20, 0.44, 0.030), Vector3(0.082, 0.68, 0.095), STONE)
	m._box(facade, Vector3(0.23, 0.78, 0.04), Vector3(0.49, 0.095, 0.105), STONE)
	m._box(facade, Vector3(0.32, 0.43, 0.042), Vector3(0.055, 0.055, 0.051), BRASS)
	m._box(facade, Vector3(-0.34, h * 0.64 - 0.21, 0.07), Vector3(0.43, 0.066, 0.15), STONE)
	var sidewall := frame(root, Vector3(w * 0.5 + 0.024, 0, 0), PI / 2)
	for side: float in [-1.0, 1.0]:
		beam(sidewall, Vector3(side * 0.53, 0.22, 0), Vector3(side * 0.20, h * 0.86, 0), 0.071, TIMBER)
		for j in 3:
			m._box(sidewall, Vector3(side * (0.54 if j % 2 == 0 else 0.50), 0.23 + j * 0.17, 0.026),
				Vector3(0.15 if j % 2 == 0 else 0.22, 0.119, 0.10), STONE)
	# Chéneau sous le débord, descente le long de la joue arrière.
	m._box(sidewall, Vector3(0, h + 0.12, 0.081), Vector3(1.47, 0.077, 0.098), "#788384")
	m._cylinder(sidewall, Vector3(0.52, (h + 0.16) * 0.5, 0.075), 0.034, 0.034, h + 0.16, COPPER, 6)
	lamp(facade, Vector3(0.48, 0.93, 0))
	pot(root, Vector3(-0.53, 0, 0.76), 0.89, true)
	if rank >= 2:
		awning(facade, Vector3(-0.33, h * 0.64 + 0.27, 0.018), 0.65, 0.24, shutters)
	if rank >= 3:
		balcony(frame(root, Vector3(0, 0, -0.65), PI), 0.86, h * 0.53)
	if rank >= 4:
		m._box(facade, Vector3(0, h + 0.32, 0.106), Vector3(0.32, 0.43, 0.09), TIMBER)
		m._box(facade, Vector3(0, h + 0.35, 0.162), Vector3(0.24, 0.27, 0.030), "#e4c793", true)
		m._box(facade, Vector3(0, h + 0.35, 0.186), Vector3(0.038, 0.28, 0.027), TIMBER)
		balcony(facade, 0.75, h + 0.10)
		pot(facade, Vector3(-0.21, h + 0.15, 0.18), 0.55, true)
	# Carrés fleuris sur les deux côtés du seuil et de la cour.
	for end: float in [-1.0, 1.0]:
		var bed := frame(root, Vector3(0.32, 0, end * 0.77))
		m._box(bed, Vector3.UP * 0.08, Vector3(0.72, 0.15, 0.25), OAK)
		m._solid(bed, Vector3.UP * 0.18, Vector3(0.70, 0.27, 0.25), "#779065", 7)
		for j in 3:
			m._solid(bed, Vector3(-0.23 + j * 0.20, 0.28, 0), Vector3(0.13, 0.12, 0.12), "#d38c89", 6)
	if rank == 5:
		for x: float in [-0.79, 0.79]:
			beam(root, Vector3(x, 0.1, -0.77), Vector3(x, 0.65, -0.77), 0.08, OAK)
		m._box(root, Vector3(0, 0.62, -0.77), Vector3(1.63, 0.085, 0.09), OAK)


func workbench(root: Node3D, p: Vector3, yaw: float) -> void:
	var bench := frame(root, p, yaw)
	for x: float in [-0.47, 0.47]:
		for z: float in [-0.14, 0.14]:
			m._box(bench, Vector3(x, 0.26, z), Vector3(0.095, 0.52, 0.094), TIMBER)
	m._box(bench, Vector3(0, 0.20, 0), Vector3(0.98, 0.06, 0.29), OAK)
	m._box(bench, Vector3.UP * 0.53, Vector3(1.15, 0.12, 0.42), "#d1a26d")
	# Étau en fer aux mâchoires claires, maillet posé en travers du plateau.
	m._box(bench, Vector3(-0.38, 0.58, 0.21), Vector3(0.21, 0.17, 0.13), IRON)
	for z: float in [0.19, 0.32]:
		m._box(bench, Vector3(-0.38, 0.66, z), Vector3(0.23, 0.095, 0.055), "#a8b7b2")
	beam(bench, Vector3(0.05, 0.61, -0.08), Vector3(0.31, 0.61, 0.09), 0.043, TIMBER)
	m._box(bench, Vector3(0.11, 0.64, -0.08), Vector3(0.095, 0.10, 0.20), BRASS).rotation.y = 0.52


## Atelier d’alchimie : toiture de cuivre à un pan sur le banc traversant, alambic sur le côté.
func workshop(root: Node3D, rank: int) -> void:
	var wood := "#936344"
	var copper := "#b16e49"
	m._box(root, Vector3.UP * 0.085, Vector3(1.90, 0.17, 1.52), "#817564")
	var shed := frame(root, Vector3(-0.26, 0.15, 0))
	for x: float in [-0.60, 0.60]:
		var h := 1.22 if x < 0 else 0.90
		for z: float in [-0.54, 0.54]:
			m._box(shed, Vector3(x, h * 0.5, z), Vector3(0.095, h, 0.095), wood)
			beam(shed, Vector3(x, h - 0.30, z), Vector3(x - signf(x) * 0.25, h - 0.05, z), 0.075, OAK)
	var roof: MeshInstance3D = m._box(shed, Vector3(0, 1.10, 0), Vector3(1.54, 0.125, 1.40), copper)
	roof.rotation.z = -0.26
	for z: float in [-0.64, 0.0, 0.64]:
		beam(shed, Vector3(-0.72, 1.36, z), Vector3(0.72, 0.98, z), 0.044, "#e1ac78")
	workbench(shed, Vector3(0, 0, 0.39), 0)
	# Râtelier ajouré à outils, lisible par l’avant comme par la cour.
	m._box(shed, Vector3(0, 0.66, -0.48), Vector3(1.12, 0.15, 0.081), wood)
	for i in 3:
		var x := -0.39 + i * 0.32
		beam(shed, Vector3(x - 0.04, 0.37, -0.52), Vector3(x + 0.06, 0.84, -0.52), 0.052, OAK)
		m._box(shed, Vector3(x + 0.06, 0.83, -0.52), Vector3(0.18 if i < 2 else 0.09, 0.11, 0.12), "#a5ada6").rotation.z = 0.15 * i
	var still := frame(root, Vector3(0.65, 0, -0.17))
	m._cylinder(still, Vector3.UP * 0.24, 0.26, 0.30, 0.45, IRON, 8)
	m._solid(still, Vector3.UP * 0.70, Vector3(0.73, 0.68, 0.73), "#59b4ad", 8)
	m._cylinder(still, Vector3.UP * 0.98, 0.12, 0.25, 0.24, copper, 8)
	m._cylinder(still, Vector3.UP * 1.25, 0.071, 0.085, 0.37, BRASS, 8)
	if rank >= 2:
		beam(still, Vector3(0, 1.40, 0), Vector3(0.24, 1.31, 0.10), 0.083, BRASS)
		m._cylinder(still, Vector3(0.25, 1.12, 0.10), 0.047, 0.048, 0.38, copper, 7)
	if rank >= 3:
		workbench(shed, Vector3(0, 0, -0.56), PI)
	if rank >= 4:
		for x: float in [-0.39, 0.02, 0.36]:
			m._solid(shed, Vector3(x, 0.78, -0.60), Vector3(0.18, 0.20, 0.18), "#75bdb7", 7)
			m._cylinder(shed, Vector3(x, 0.90, -0.60), 0.04, 0.05, 0.11, BRASS, 6)
	if rank == 5:
		var monitor := frame(shed, Vector3(-0.27, 1.30, 0))
		m._box(monitor, Vector3.UP * 0.10, Vector3(0.45, 0.24, 0.89), "#7eafad", true)
		m._roof(monitor, Vector3.UP * 0.23, 0.58, 1.02, 0.16, copper, wood)


func anvil(root: Node3D, at: Vector3) -> void:
	var tool := frame(root, at)
	m._cylinder(tool, Vector3.UP * 0.19, 0.22, 0.25, 0.38, OAK, 7)
	m._box(tool, Vector3.UP * 0.42, Vector3(0.47, 0.095, 0.29), IRON)
	m._box(tool, Vector3.UP * 0.52, Vector3(0.25, 0.15, 0.21), IRON)
	m._box(tool, Vector3.UP * 0.65, Vector3(0.53, 0.13, 0.26), "#a1a7aa")
	m._cylinder(tool, Vector3(0.34, 0.63, 0), 0.018, 0.12, 0.26, "#91979a", 5).rotation.z = -PI * 0.5


## Forge : foyer de brique à deux gueules, haute cheminée, enclume ; l’enseigne pend à une potence.
func smithy(root: Node3D, rank: int) -> void:
	var h := 0.93 + 0.14 * (rank - 1)
	var stack := Vector3(-(1.24 + minf(rank - 1, 2) * 0.11) * 0.36, h + 1.29, -0.57)
	var brick := "#a04e37"
	m._box(root, Vector3.UP * 0.10, Vector3(1.83, 0.20, 1.60), IRON)
	var hearth := frame(root, Vector3(stack.x, 0, -0.12))
	m._box(hearth, Vector3.UP * 0.54, Vector3(0.85, 0.90, 0.97), brick)
	m._cylinder(hearth, Vector3.UP * 1.14, 0.28, 0.59, 0.56, "#8d503e", 4).rotation.y = PI / 4
	for side: float in [-1.0, 1.0]:
		var mouth := frame(hearth, Vector3(0, 0, side * 0.50), 0.0 if side > 0 else PI)
		m._box(mouth, Vector3(0, 0.56, 0.01), Vector3(0.61, 0.55, 0.09), "#553e37")
		m._box(mouth, Vector3(0, 0.48, 0.074), Vector3(0.46, 0.29, 0.05), "#fb873f", true)
		m._box(mouth, Vector3(0, 0.38, 0.12), Vector3(0.54, 0.075, 0.22), "#eea254", true)
		for i in 5:
			var a := PI * (i + 0.5) / 5.0
			m._box(mouth, Vector3(0.33 * cos(a), 0.62 + 0.23 * sin(a), 0.09), Vector3(0.18, 0.12, 0.10), "#d88b5d").rotation.z = a - PI * 0.5
	m._box(root, Vector3(stack.x, stack.y * 0.5, stack.z), Vector3(0.49, stack.y, 0.48), brick)
	for y: float in [-0.69, -0.38, -0.068]:
		m._box(root, stack + Vector3.UP * y, Vector3(0.54, 0.10, 0.54), "#cb8052")
	m._box(root, stack, Vector3(0.58, 0.12, 0.58), "#65433b")
	m._box(root, stack + Vector3.UP * 0.067, Vector3(0.35, 0.02, 0.35), "#493b39")
	anvil(root, Vector3(0.55, 0.10, -0.27))
	if rank >= 2:
		var rack := frame(root, Vector3(0.49, 0, 0.56))
		m._box(rack, Vector3.UP * 0.32, Vector3(0.61, 0.23, 0.27), TIMBER)
		for x: float in [-0.18, 0.03, 0.20]:
			m._box(rack, Vector3(x, 0.47, 0), Vector3(0.14, 0.08, 0.28), "#a1a0a0")
	if rank >= 3:
		var cover := frame(root, Vector3(0.48, 0, 0.17))
		for x: float in [-0.38, 0.38]:
			m._box(cover, Vector3(x, 0.63, 0.40), Vector3(0.09, 1.15, 0.09), TIMBER)
		m._roof(cover, Vector3.UP * 1.25, 0.97, 0.99, 0.23, "#914c3a", brick)
	if rank >= 4:
		m._solid(hearth, Vector3(0.42, 0.43, 0.25), Vector3(0.48, 0.26, 0.66), "#b87448", 6)
		beam(hearth, Vector3(0.42, 0.49, 0.24), Vector3(0.68, 0.75, 0.49), 0.066, OAK)
	if rank == 5:
		m._cylinder(root, stack + Vector3.UP * 0.10, 0.21, 0.23, 0.21, IRON, 8)


func book(root: Node3D, at: Vector3, size: float) -> void:
	var pages := frame(root, at)
	pages.scale = Vector3.ONE * size
	for side: float in [-1.0, 1.0]:
		m._box(pages, Vector3(side * 0.22, 0, 0), Vector3(0.47, 0.09, 0.55), "#65405e").rotation.z = side * 0.19
		m._box(pages, Vector3(side * 0.22, 0.058, 0), Vector3(0.43, 0.079, 0.49), "#e6ce97").rotation.z = side * 0.19
		m._box(pages, Vector3(side * 0.22, 0.11, 0.02), Vector3(0.25, 0.016, 0.027), BRASS).rotation.z = side * 0.19


## Bibliothèque : salle de lecture octogonale violette, attique et couronne basse.
func library(root: Node3D, rank: int) -> void:
	var ink := "#654b77"
	var h := 1.00 + 0.08 * rank
	m._cylinder(root, Vector3.UP * 0.13, 0.80, 0.85, 0.26, STONE, 8)
	m._cylinder(root, Vector3.UP * (0.20 + h * 0.5), 0.72, 0.75, h, ink, 8)
	for i in 8:
		var angle := TAU * (i + 0.5) / 8
		var face := frame(root, Vector3(0.69 * sin(angle), 0.22, 0.69 * cos(angle)), angle)
		m._box(face, Vector3(-0.27, h * 0.50, 0.016), Vector3(0.070, h, 0.10), "#b798a3")
		m._window(face, Vector3(0, h * 0.53, 0.018), 0.28, 0.62, "#e2bc92")
	m._cylinder(root, Vector3.UP * (h + 0.28), 0.82, 0.81, 0.17, "#ad91a1", 8)
	m._cylinder(root, Vector3.UP * (h + 0.51), 0.45, 0.86, 0.37, ink, 8)
	m._cylinder(root, Vector3.UP * (h + 0.76), 0.44, 0.45, 0.16, "#ad90ae", 8)
	if rank >= 2:
		var lectern := frame(root, Vector3(0, 0, -0.78), PI)
		m._box(lectern, Vector3.UP * 0.27, Vector3(0.24, 0.54, 0.24), TIMBER)
		book(lectern, Vector3.UP * 0.59, 0.78)
	if rank >= 3:
		for side: float in [-1.0, 1.0]:
			var shelf := frame(root, Vector3(side * 0.79, 0.09, 0), side * PI / 2)
			m._box(shelf, Vector3.UP * 0.34, Vector3(0.65, 0.68, 0.13), TIMBER)
			for i in 4:
				m._box(shelf, Vector3(-0.23 + i * 0.15, 0.35, 0.12), Vector3(0.10, 0.34 + 0.06 * (i % 2), 0.15), [ink, BRASS, "#82646c", OAK][i])
			m._box(shelf, Vector3(0, 0.14, 0.12), Vector3(0.70, 0.054, 0.23), OAK)
	if rank >= 4:
		for x: float in [-0.47, 0.47]:
			lamp(root, Vector3(x, 0.91, -0.57))
	if rank == 5:
		for i in 8:
			var a := i * TAU / 8
			m._cylinder(root, Vector3(0.71 * sin(a), h + 0.49, 0.71 * cos(a)), 0.015, 0.057, 0.27, BRASS, 6)


## Serre lunaire : la verrière du jeu, ses panneaux opalescents, bananiers en pot et imposte sur cour.
func greenhouse(root: Node3D, rank: int) -> void:
	for i in 10:
		var a := PI * (i + 0.5) / 10.0
		for bay in 2:
			var pane: MeshInstance3D = m._box(root, Vector3(0.80 * cos(a), 0.69 + 0.80 * sin(a), -0.355 + bay * 0.71),
				Vector3(0.207, 0.03, 0.64), ["#80c5b2", "#92d2bd", "#75bcae"][(i + bay) % 3], true)
			pane.rotation.z = a + PI / 2
	for side: float in [-1.0, 1.0]:
		var banana := frame(root, Vector3(side * 0.85, 0.08, -side * 0.37))
		m._cylinder(banana, Vector3.UP * 0.15, 0.20, 0.14, 0.30, COPPER, 7)
		beam(banana, Vector3.UP * 0.24, Vector3.UP * 0.83, 0.048, LEAF)
		for j in 4:
			var leaf: MeshInstance3D = m._solid(banana, Vector3((-0.12 if j % 2 else 0.12), 0.51 + j * 0.09, 0),
				Vector3(0.18, 0.43, 0.12), "#6e995a", 6)
			leaf.rotation.z = 0.72 if j % 2 else -0.72
	# Imposte en éventail sur cour, visible depuis la caméra de ville.
	var rear := frame(root, Vector3(0, 0, -0.726), PI)
	m._cylinder(rear, Vector3(0, 0.70, 0), 0.71, 0.71, 0.040, "#568380", 12).rotation.x = PI * 0.5
	m._box(rear, Vector3(0, 0.80, 0.028), Vector3(0.68, 0.75, 0.040), "#9bbab0")
	for x: float in [-0.24, 0.0, 0.24]:
		m._box(rear, Vector3(x, 0.84, 0.062), Vector3(0.043, 0.77, 0.037), COPPER)
	m._box(rear, Vector3(0, 1.04, 0.068), Vector3(0.79, 0.042, 0.035), COPPER)
	for end: float in [-1.0, 1.0]:
		var front := frame(root, Vector3(0, 0, end * 0.767), 0.0 if end > 0 else PI)
		for side: float in [-1.0, 1.0]:
			beam(front, Vector3(side * 0.60, 0.73, 0.02), Vector3(side * 0.18, 1.31, 0.02), 0.055, BRASS)
		m._box(front, Vector3(0, 0.84, 0.025), Vector3(1.34, 0.058, 0.07), BRASS)
		pot(front, Vector3(-0.57, 0.14, 0.08), 0.86, true)
	var crown := Vector3(0, 1.39, -0.10)
	if rank >= 2:
		m._cylinder(root, crown + Vector3.UP * 0.14, 0.16, 0.22, 0.33, "#9bc7ae", 6, true)
		m._cylinder(root, crown + Vector3.UP * 0.35, 0.038, 0.254, 0.18, "#608888", 6)
	if rank >= 3:
		var sash := frame(root, Vector3(0.34, 1.43, 0.30))
		sash.rotation.z = -0.16
		m._box(sash, Vector3.ZERO, Vector3(0.46, 0.064, 0.47), BRASS)
		m._box(sash, Vector3.UP * 0.039, Vector3(0.34, 0.035, 0.35), "#a2c6bb")
		m._box(root, Vector3(0.56, 1.29, 0.50), Vector3(0.038, 0.24, 0.046), COPPER)
	if rank >= 4:
		for i in 3:
			var at := Vector3(0.88, 0.16, -0.45 + i * 0.36)
			m._box(root, at, Vector3(0.23, 0.18, 0.34), "#98785f")
			pot(root, at + Vector3.UP * 0.09, 0.69, i % 2 == 0)
	if rank == 5:
		var vane := crown + Vector3.UP * 0.60
		m._cylinder(root, vane, 0.021, 0.029, 0.36, BRASS, 6)
		m._solid(root, vane + Vector3(0.12, 0.12, 0), Vector3(0.28, 0.11, 0.08), "#8aa187", 6).rotation.z = 0.34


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


## Futaie : abri de bûcheron au toit vert, scie de long, grumes blondes devant les sapins.
func woodcutters(root: Node3D, rank: int) -> void:
	var shed := frame(root, Vector3(-0.43, 0, -0.17))
	for x: float in [-0.42, 0.42]:
		for z: float in [-0.30, 0.30]:
			m._box(shed, Vector3(x, 0.46, z), Vector3(0.095, 0.92, 0.11), OAK)
	m._roof(shed, Vector3.UP * 0.90, 1.05, 0.90, 0.33, "#416b56", OAK)
	m._box(shed, Vector3(0, 0.35, 0.36), Vector3(0.91, 0.18, 0.43), TIMBER)
	cut_log(shed, Vector3(0.01, 0.50, 0.40), 0.67, 0.17)
	var saw := frame(shed, Vector3(0.01, 0.67, 0.59))
	saw.rotation.z = 0.16
	m._box(saw, Vector3.UP * 0.04, Vector3(0.93, 0.14, 0.048), "#a2b3b2")
	for i in 8:
		var tooth: MeshInstance3D = m._cylinder(saw, Vector3(-0.39 + i * 0.11, -0.052, 0), 0.062, 0.0, 0.10, "#a2b3b2", 3)
		tooth.scale.z = 0.45
	for end: float in [-1.0, 1.0]:
		m._box(saw, Vector3(end * 0.49, 0.10, 0), Vector3(0.07, 0.31, 0.075), TIMBER)
		m._box(saw, Vector3(end * 0.49, 0.20, 0), Vector3(0.10, 0.12, 0.10), OAK)
	for j in 3:
		cut_log(root, Vector3(0.27 + (j % 2) * 0.31 + 0.15 * floori(j / 2.0), 0.15 + 0.23 * floori(j / 2.0), 0.41), 0.85, 0.17)
	if rank >= 2:
		cut_log(root, Vector3(-0.53, 0.16, -0.52), 0.61, 0.14)
	if rank >= 3:
		var stump := frame(root, Vector3(-0.69, 0, 0.62))
		m._cylinder(stump, Vector3.UP * 0.17, 0.19, 0.23, 0.33, OAK, 7)
		beam(stump, Vector3(-0.06, 0.33, 0), Vector3(0.19, 0.72, 0), 0.059, TIMBER)
		m._box(stump, Vector3(0.02, 0.46, 0), Vector3(0.21, 0.17, 0.078), "#a8b2a7").rotation.z = 0.39
	if rank >= 4:
		for j in 3:
			cut_log(root, Vector3(0.21 + 0.20 * j, 0.14, -0.38), 0.53, 0.12)
	if rank == 5:
		hoist(root, Vector3(-0.82, 0, -0.42), 1.53)


## Scierie : hangar de bois blond, canal de fuite et roue à aubes en bout.
func sawmill(root: Node3D, rank: int) -> void:
	var mill := frame(root, Vector3(-0.25, 0, 0.07))
	m._box(root, Vector3(0.45, 0.06, -0.53), Vector3(1.09, 0.12, 0.65), "#4c838c")
	for x: float in [-0.47, 0.47]:
		for z: float in [-0.47, 0.47]:
			m._box(mill, Vector3(x, 0.59, z), Vector3(0.12, 1.18, 0.13), TIMBER)
		m._box(mill, Vector3(x, 0.94, 0), Vector3(0.12, 0.28, 1.08), "#c29b61")
	m._roof(mill, Vector3.UP * 1.18, 1.33, 1.40, 0.39, "#95764f", "#d4b37a")
	for end: float in [-1.0, 1.0]:
		m._box(mill, Vector3(0, 0.89, end * 0.48), Vector3(1.02, 0.37, 0.11), "#c7a46d")
		beam(mill, Vector3(-0.45, 0.37, end * 0.51), Vector3(0.38, 1.04, end * 0.51), 0.098, TIMBER)
	waterwheel(root, Vector3(0.39, 0.60, -0.52), 0.52)
	for i in 3:
		m._box(root, Vector3(0.55, 0.12 + i * 0.11, 0.41), Vector3(0.62, 0.085, 0.71), "#d0a570")
	if rank >= 2:
		cut_log(mill, Vector3(0.02, 0.23, 0.37), 0.92, 0.17)
	if rank >= 3:
		hoist(root, Vector3(0.46, 0, 0.16), 1.36)
	if rank >= 4:
		for j in 3:
			m._box(mill, Vector3(-0.42 + j * 0.23, 0.17, -0.55), Vector3(0.18, 0.10, 0.46), "#c6a575")
	if rank == 5:
		m._roof(mill, Vector3.UP * 1.62, 0.65, 0.84, 0.30, "#8d633d", OAK)
		m._box(mill, Vector3.UP * 1.55, Vector3(0.52, 0.23, 0.70), "#c29b61")


func hoist(root: Node3D, at: Vector3, height: float) -> void:
	var crane := frame(root, at)
	m._box(crane, Vector3.UP * height * 0.50, Vector3(0.11, height, 0.12), OAK)
	m._box(crane, Vector3(0.20, height, 0), Vector3(0.54, 0.09, 0.13), TIMBER)
	beam(crane, Vector3(0, height - 0.32, 0), Vector3(0.31, height - 0.02, 0), 0.06, OAK)
	m._cylinder(crane, Vector3(0.39, height - 0.08, 0), 0.094, 0.094, 0.084, BRASS, 7).rotation.x = PI * 0.5
	m._box(crane, Vector3(0.39, height - 0.31, 0), Vector3(0.027, 0.39, 0.030), TIMBER)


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


## Grenier : deux silos d’ocre cerclés, chapeaux coniques.
func granary(root: Node3D) -> void:
	m._box(root, Vector3(0, 0.06, 0), Vector3(1.82, 0.18, 1.54), "#65707d")
	for x: float in [-0.34, 0.34]:
		m._cylinder(root, Vector3(x, 0.54, 0), 0.29, 0.32, 0.88, "#b39067", 10)
		m._cylinder(root, Vector3(x, 1.09, 0), 0.04, 0.37, 0.33, "#77664f", 10)
		m._cylinder(root, Vector3(x, 0.53, 0), 0.325, 0.33, 0.09, "#716477", 10)


func civic(root: Node3D, kind: String, rank: int) -> void:
	match kind:
		"jardin":
			for x: float in [-0.62, 0.62]:
				m._box(root, Vector3(x, 0.50, -0.56), Vector3(0.082, 1.0, 0.085), OAK)
			for j in 3:
				beam(root, Vector3(-0.62 + j * 0.32, 0.24, -0.56), Vector3(-0.29 + j * 0.32, 0.88, -0.56), 0.045, TIMBER)
			m._box(root, Vector3(0, 0.96, -0.56), Vector3(1.34, 0.072, 0.088), OAK)
			if rank >= 2:
				pot(root, Vector3(0.75, 0, 0.59), 0.90, true)
			if rank >= 3:
				for i in 4:
					m._solid(root, Vector3(-0.55 + i * 0.28, 0.69 + 0.13 * (i % 2), -0.55), Vector3(0.35, 0.34, 0.24), LEAF, 7)
			if rank >= 4:
				awning(root, Vector3(0, 1.05, -0.55), 1.34, 0.36, "#65866c")
			if rank == 5:
				lamp(root, Vector3(0.58, 0.93, -0.40))
		"grenier":
			for x: float in [-0.34, 0.34]:
				for y: float in [0.38, 0.67, 0.91]:
					m._box(root, Vector3(x, y, 0.30), Vector3(0.22, 0.059, 0.067), TIMBER)
			if rank >= 2:
				crate(root, Vector3(0.66, 0.09, 0.56))
			if rank >= 3:
				hoist(root, Vector3(-0.85, 0.09, 0.13), 1.34)
			if rank >= 4:
				awning(root, Vector3(0.04, 1.0, 0.32), 0.92, 0.34, "#ab865c")
			if rank == 5:
				m._cylinder(root, Vector3(0, 0.77, -0.42), 0.30, 0.34, 1.50, "#bc975b", 10)
				m._cylinder(root, Vector3(0, 1.65, -0.42), 0.03, 0.39, 0.33, "#936f46", 10)
		"carriere":
			m._cylinder(root, Vector3(-0.08, 1.28, -0.24), 0.145, 0.145, 0.12, IRON, 8).rotation.x = PI * 0.5
			if rank >= 2:
				crate(root, Vector3(0.67, 0, 0.32), 0.30)
			if rank >= 3:
				m._box(root, Vector3(-0.17, 0.23, 0.69), Vector3(0.60, 0.17, 0.37), OAK)
				for x: float in [-0.38, 0.05]:
					m._cylinder(root, Vector3(x, 0.18, 0.90), 0.113, 0.113, 0.067, IRON, 8).rotation.x = PI * 0.5
			if rank >= 4:
				m._box(root, Vector3(-0.73, 0.80, -0.23), Vector3(0.17, 1.60, 0.19), TIMBER)
				beam(root, Vector3(-0.73, 1.57, -0.23), Vector3(0.17, 1.34, -0.23), 0.095, OAK)
			if rank == 5:
				m._roof(root, Vector3(0.59, 1.02, -0.40), 0.77, 0.72, 0.25, "#786875", OAK)
		"observatoire":
			m._cylinder(root, Vector3(0, 0.72, 0), 0.69, 0.69, 0.065, BRASS, 12)
			if rank >= 2:
				lamp(root, Vector3(-0.32, 0.68, 0.57))
			if rank >= 3:
				m._cylinder(root, Vector3(0.48, 1.36, 0), 0.12, 0.13, 0.12, BRASS, 8).rotation.z = -0.88
			if rank >= 4:
				for i in 8:
					var a := TAU * i / 8.0
					var b := TAU * (i + 1) / 8.0
					beam(root, Vector3(0.41 * cos(a), 1.36 + 0.41 * sin(a), -0.14), Vector3(0.41 * cos(b), 1.36 + 0.41 * sin(b), -0.14), 0.054, BRASS)
			if rank == 5:
				m._crystal(root, Vector3(0, 1.75, -0.14), "#b9b9dc", 0.25)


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
