extends RefCounted
## Enseignes de métier en ronde-bosse, portées de ville/enseignes.gd : balance, livre, lune, roue dentée,
## pioche, alambic, enclume, hache, feuille, gerbe, fleur, clef et lanterne. Les deux faces d’une découpe
## sont peintes ; l’enseigne coiffe le faîtage pour rester lisible de loin dès le niveau I, et s’enrichit
## à chaque rang (collier de laiton, flammes, puis fleuron lumineux).

const IRON := "#38444d"
const GOLD := "#d69a45"
const IVORY := "#f6db9d"
## Signe de chaque famille, tel que l’annonce la fiche (contrôlé par les tests).
const EMBLEMS := {
	"academie": "lanterne", "maison": "clef", "marche": "balance", "grenier": "gerbe",
	"bibliotheque": "livre", "observatoire": "lune", "atelier": "alambic", "forge": "enclume",
	"scierie": "roue", "carriere": "pioche", "futaie": "hache", "serre": "feuille", "jardin": "fleur",
}
var m


func _init(model) -> void:
	m = model


func _vertex(surface: SurfaceTool, p: Vector2, z: float, normal: Vector3) -> void:
	surface.set_normal(normal)
	surface.add_vertex(Vector3(p.x, p.y, z))


## Découpe épaisse d’un contour plan (faces avant et arrière, chant).
func _cut(root: Node3D, outline: PackedVector2Array, thick: float, color: String) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var triangles := Geometry2D.triangulate_polygon(outline)
	for side: float in [-1.0, 1.0]:
		for i in range(0, triangles.size(), 3):
			for j in 3:
				var k := 2 - j if side > 0 else j
				_vertex(surface, outline[triangles[i + k]], side * thick * 0.5, Vector3.BACK * side)
	var clockwise := Geometry2D.is_polygon_clockwise(outline)
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		if clockwise:
			var swap := a
			a = b
			b = swap
		var normal := Vector3(b.y - a.y, a.x - b.x, 0).normalized()
		for vertex: Vector3 in [Vector3(a.x, a.y, -1), Vector3(b.x, b.y, 1), Vector3(b.x, b.y, -1),
				Vector3(a.x, a.y, -1), Vector3(a.x, a.y, 1), Vector3(b.x, b.y, 1)]:
			surface.set_normal(normal)
			surface.add_vertex(Vector3(vertex.x, vertex.y, vertex.z * thick * 0.5))
	m._mesh(root, Vector3.ZERO, surface.commit(), color, false)


func _bar(root: Node3D, a: Vector2, b: Vector2, width: float, depth: float, color: String) -> void:
	var delta := b - a
	var mid := (a + b) * 0.5
	var piece: MeshInstance3D = m._box(root, Vector3(mid.x, mid.y, 0), Vector3(width, delta.length(), depth), color)
	piece.rotation.z = -atan2(delta.x, delta.y)


func _disc(root: Node3D, p: Vector2, r: float, thick: float, color: String, sides := 10) -> void:
	m._cylinder(root, Vector3(p.x, p.y, 0), r, r, thick, color, sides).rotation.x = PI * 0.5


func _ring(root: Node3D, p: Vector2, radius: float, width: float, color: String) -> void:
	var rim := TorusMesh.new()
	rim.inner_radius = radius - width
	rim.outer_radius = radius
	rim.rings = 14
	rim.ring_segments = 6
	m._mesh(root, Vector3(p.x, p.y, 0), rim, color, false).rotation.x = PI * 0.5


## Pose l’enseigne de la famille sur son attache de faîtage. Le pivot rendu s’appelle « Enseigne ».
func mount(root: Node3D, kind: String, at: Vector3, size: float, yaw: float, rank := 1) -> Node3D:
	var sign := Node3D.new()
	sign.name = "Enseigne"
	sign.set_meta(&"emblem", EMBLEMS.get(kind, ""))
	root.add_child(sign)
	sign.position = at
	sign.rotation.y = yaw
	sign.scale = Vector3.ONE * size * 0.76 * (1.0 + 0.045 * (clampi(rank, 1, 5) - 1))
	m._cylinder(sign, Vector3.UP * 0.04, 0.12, 0.19, 0.12, IRON, 8)
	m._cylinder(sign, Vector3.UP * 0.13, 0.071, 0.089, 0.21, GOLD, 8)
	if rank >= 2:
		m._cylinder(sign, Vector3.UP * 0.20, 0.105, 0.105, 0.045, IVORY, 8)
	if rank >= 4:
		for side: float in [-1.0, 1.0]:
			var flame: MeshInstance3D = m._box(sign, Vector3(side * 0.16, 0.16, 0), Vector3(0.026, 0.20, 0.026), GOLD)
			flame.rotation.z = -side * 0.5
			m._box(sign, Vector3(side * 0.24, 0.24, 0), Vector3(0.11, 0.07, 0.02), "#a55659")
	match kind:
		"futaie":
			# Hache au tranchant en croissant.
			_bar(sign, Vector2(0, 0.18), Vector2(-0.21, 0.26), 0.086, 0.12, IRON)
			_bar(sign, Vector2(-0.26, 0.15), Vector2(0.23, 1.08), 0.14, 0.16, "#9f633a")
			_cut(sign, [Vector2(-0.09, 0.73), Vector2(0.18, 0.93), Vector2(0.34, 0.95),
				Vector2(0.47, 0.67), Vector2(0.44, 0.45), Vector2(0.23, 0.52), Vector2(0.06, 0.68)], 0.18, "#b6d6c6")
			_bar(sign, Vector2(-0.20, 0.28), Vector2(0.11, 0.86), 0.083, 0.184, "#edbe7c")
		"scierie":
			var teeth := PackedVector2Array()
			for i in 11:
				var a := TAU * i / 11.0
				teeth.append(Vector2(0, 0.61) + Vector2(cos(a), sin(a)) * 0.49)
				teeth.append(Vector2(0, 0.61) + Vector2(cos(a + 0.21), sin(a + 0.21)) * 0.37)
			_cut(sign, teeth, 0.145, "#b1cfcd")
			_disc(sign, Vector2(0, 0.61), 0.22, 0.19, IRON)
			_disc(sign, Vector2(0, 0.61), 0.105, 0.22, GOLD)
		"serre":
			_bar(sign, Vector2(0, 0.17), Vector2(-0.17, 0.30), 0.09, 0.12, GOLD)
			_cut(sign, [Vector2(-0.27, 0.20), Vector2(-0.38, 0.49), Vector2(-0.32, 0.78),
				Vector2(-0.04, 0.97), Vector2(0.43, 1.13), Vector2(0.38, 0.66), Vector2(0.23, 0.38),
				Vector2(-0.06, 0.21)], 0.165, "#239b87")
			_bar(sign, Vector2(-0.20, 0.22), Vector2(0.27, 0.91), 0.082, 0.182, IVORY)
		"atelier":
			# Col et panse de l’alambic, cerclés de laiton sur l’émail turquoise.
			m._solid(sign, Vector3.UP * 0.51, Vector3(0.88, 0.77, 0.68), "#20afa4", 8)
			m._cylinder(sign, Vector3.UP * 0.51, 0.419, 0.406, 0.08, "#e8c67a", 8)
			m._cylinder(sign, Vector3.UP * 0.83, 0.138, 0.255, 0.24, "#a9dcbe", 8)
			m._cylinder(sign, Vector3.UP * 0.98, 0.120, 0.130, 0.23, "#28867a", 8)
			m._cylinder(sign, Vector3.UP * 1.10, 0.19, 0.175, 0.094, GOLD, 8)
		"forge":
			_cut(sign, [Vector2(-0.39, 0.19), Vector2(0.36, 0.19), Vector2(0.32, 0.33), Vector2(0.16, 0.42),
				Vector2(0.19, 0.59), Vector2(0.43, 0.64), Vector2(0.60, 0.82), Vector2(0.03, 0.78),
				Vector2(-0.24, 0.82), Vector2(-0.48, 0.82), Vector2(-0.43, 0.60), Vector2(-0.14, 0.55),
				Vector2(-0.13, 0.40), Vector2(-0.35, 0.32)], 0.26, "#526578")
			_bar(sign, Vector2(-0.46, 0.82), Vector2(0.15, 0.80), 0.093, 0.28, "#dbe3cf")
			m._box(sign, Vector3(-0.03, 0.22, 0), Vector3(0.74, 0.11, 0.33), GOLD)
		"marche":
			_bar(sign, Vector2(0, 0.13), Vector2(0, 0.96), 0.11, 0.15, GOLD)
			_bar(sign, Vector2(-0.48, 0.82), Vector2(0.48, 0.91), 0.088, 0.14, IVORY)
			for side: float in [-1.0, 1.0]:
				var y := 0.865 + side * 0.045
				for spread: float in [-1.0, 1.0]:
					_bar(sign, Vector2(side * 0.40, y), Vector2(side * 0.40 + spread * 0.18, y - 0.31), 0.042, 0.059, GOLD)
				m._cylinder(sign, Vector3(side * 0.40, y - 0.36, 0), 0.24, 0.088, 0.15, GOLD, 8)
			_disc(sign, Vector2(0, 0.94), 0.10, 0.17, "#9b3c58")
		"carriere":
			_bar(sign, Vector2(0, 0.17), Vector2(-0.18, 0.25), 0.09, 0.12, IRON)
			_bar(sign, Vector2(-0.24, 0.13), Vector2(0.25, 0.97), 0.14, 0.16, "#ce9762")
			_cut(sign, [Vector2(-0.40, 1.10), Vector2(-0.09, 1.13), Vector2(0.19, 1.04),
				Vector2(0.43, 0.84), Vector2(0.51, 0.56), Vector2(0.32, 0.74), Vector2(0.12, 0.85),
				Vector2(-0.13, 0.98)], 0.20, "#64829c")
			_disc(sign, Vector2(0.16, 0.95), 0.10, 0.23, IVORY)
		"grenier":
			_bar(sign, Vector2(0, 0.13), Vector2(0, 1.04), 0.078, 0.12, "#946232")
			for i in 2:
				for side: float in [-1.0, 1.0]:
					var grain: MeshInstance3D = m._solid(sign, Vector3(side * 0.15, 0.38 + i * 0.26, 0),
						Vector3(0.26, 0.41, 0.25), "#e6b753" if i == 0 else "#f5ce71", 7)
					grain.rotation.z = -side * 0.64
			m._solid(sign, Vector3.UP * 0.96, Vector3(0.24, 0.38, 0.24), IVORY, 7)
		"jardin":
			_bar(sign, Vector2(0, 0.12), Vector2(0, 0.77), 0.091, 0.12, "#376c53")
			for i in 5:
				var a := TAU * i / 5
				var petal: MeshInstance3D = m._solid(sign, Vector3(0.23 * sin(a), 0.77 + 0.23 * cos(a), 0),
					Vector3(0.31, 0.43, 0.21), "#d96378", 8)
				petal.rotation.z = -a
			_disc(sign, Vector2(0, 0.77), 0.158, 0.26, "#ffd17d")
		"maison":
			# Clef de logis ajourée, tournée sur le toit comme une girouette.
			_bar(sign, Vector2(-0.34, 0.38), Vector2(0.26, 0.82), 0.12, 0.15, "#eac16e")
			_ring(sign, Vector2(0.26, 0.82), 0.241, 0.10, GOLD)
			_bar(sign, Vector2(-0.30, 0.42), Vector2(-0.16, 0.22), 0.12, 0.15, GOLD)
			_bar(sign, Vector2(-0.16, 0.52), Vector2(-0.04, 0.36), 0.09, 0.15, GOLD)
			_bar(sign, Vector2(0, 0.14), Vector2(0, 0.59), 0.075, 0.11, IRON)
		"bibliotheque":
			# Les pages s’ouvrent en V au-dessus de la lanterne de lecture.
			_cut(sign, [Vector2(-0.53, 0.81), Vector2(-0.35, 0.85), Vector2(-0.13, 0.78), Vector2(0, 0.68),
				Vector2(0.14, 0.79), Vector2(0.34, 0.85), Vector2(0.53, 0.82), Vector2(0.52, 0.38),
				Vector2(0.31, 0.40), Vector2(0.11, 0.31), Vector2(0, 0.24), Vector2(-0.11, 0.31),
				Vector2(-0.33, 0.39), Vector2(-0.51, 0.38)], 0.20, IVORY)
			for side: float in [-1.0, 1.0]:
				_bar(sign, Vector2(0, 0.24), Vector2(side * 0.53, 0.39), 0.105, 0.23, "#80516c")
			_bar(sign, Vector2(0, 0.28), Vector2(0, 0.69), 0.056, 0.212, GOLD)
		"observatoire":
			_bar(sign, Vector2(-0.07, 0.62), Vector2(0.23, 0.74), 0.044, 0.065, GOLD)
			_cut(sign, [Vector2(0.24, 1.10), Vector2(-0.06, 1.09), Vector2(-0.32, 0.94), Vector2(-0.46, 0.72),
				Vector2(-0.45, 0.49), Vector2(-0.31, 0.27), Vector2(-0.09, 0.18), Vector2(0.21, 0.21),
				Vector2(0.45, 0.44), Vector2(0.24, 0.39), Vector2(0.03, 0.45), Vector2(-0.09, 0.62),
				Vector2(-0.09, 0.80), Vector2(0.01, 0.97)], 0.19, GOLD)
			_cut(sign, [Vector2(0.22, 0.94), Vector2(0.28, 0.80), Vector2(0.42, 0.74), Vector2(0.28, 0.68),
				Vector2(0.22, 0.53), Vector2(0.16, 0.68), Vector2(0.02, 0.74), Vector2(0.16, 0.80)], 0.14, "#d9e8d9")
		"academie":
			m._cylinder(sign, Vector3.UP * 0.27, 0.33, 0.15, 0.23, "#ae813e", 6)
			m._cylinder(sign, Vector3.UP * 0.63, 0.33, 0.26, 0.56, "#fbd383", 6, true)
			for i in 6:
				var a := i * TAU / 6
				m._cylinder(sign, Vector3(0.287 * sin(a), 0.64, 0.287 * cos(a)), 0.038, 0.036, 0.55, IRON, 5)
			m._cylinder(sign, Vector3.UP * 0.99, 0.074, 0.41, 0.25, "#454b66", 6)
			_ring(sign, Vector2(0, 1.14), 0.12, 0.050, GOLD)
	if rank >= 5:
		# Fleuron de verre au sommet : le signe accroche la lumière jusqu’au plan.
		var top := 1.30 if kind in ["futaie", "serre", "carriere", "observatoire", "academie"] else 1.16
		m._cylinder(sign, Vector3.UP * (top - 0.08), 0.012, 0.03, 0.16, GOLD, 6)
		m._solid(sign, Vector3.UP * top, Vector3.ONE * 0.13, "#ffe0a0", 6, true)
	return sign
