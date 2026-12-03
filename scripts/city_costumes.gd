extends RefCounted
## Garde-robe et compagnons des rues. Chaque posture est cuite une fois et partagée.
const Kit = preload("res://scripts/city_kit.gd")

const COATS := {"eleve": "#293c76", "bois": "#34685d", "pierre": "#62768c",
	"forge": "#a65138", "jardin": "#577e44", "marchand": "#943957"}
const SKINS := ["#eac095", "#aa7558", "#dbab86", "#956349"]
const HAIR := ["#59434b", "#5a4039", "#8d604b", "#493b3b"]
const CIVIL := ["#577ba4", "#974f61", "#517f77", "#b57342"]


static func profession(building: String) -> String:
	match building:
		"scierie", "futaie": return "bois"
		"carriere", "mine": return "pierre"
		"forge", "atelier": return "forge"
		"jardin", "serre", "ferme": return "jardin"
		"marche": return "marchand"
		_: return "civil"


static func person(m: Kit, root: Node3D, role: String, variant: int, step: float, winter := false) -> void:
	var coat: String = COATS.get(role, CIVIL[variant])
	var skin: String = SKINS[variant]
	var hair: String = HAIR[variant]
	for side: float in [-1, 1]:
		var forward := side * step
		m._box(root, Vector3(side * 0.048, 0.09, forward * 0.55), Vector3(0.073, 0.15, 0.075), "#414052").rotation.x = -forward * 5.5
		m._box(root, Vector3(side * 0.048, 0.034, forward + 0.014), Vector3(0.078, 0.063, 0.118), "#553d34")
	var tunic := m._cylinder(root, Vector3.UP * 0.25, 0.102, 0.143, 0.22, coat, 8)
	tunic.scale.z = 0.88
	m._cylinder(root, Vector3.UP * 0.327, 0.079, 0.13, 0.085, coat, 8)
	m._solid(root, Vector3(0, 0.424, 0.009), Vector3(0.185, 0.203, 0.176), skin, 7)
	m._solid(root, Vector3(0, 0.47, -0.01), Vector3(0.195, 0.12, 0.183), hair, 7)
	for side: float in [-1, 1]:
		var reach := -side * step
		m._box(root, Vector3(side * 0.115, 0.266, reach * 0.48), Vector3(0.076, 0.155, 0.081), coat).rotation.x = -reach * 4.6
		m._solid(root, Vector3(side * 0.115, 0.19, reach), Vector3(0.072, 0.082, 0.070), skin, 6)
	match role:
		"eleve":
			# Pèlerine d'encre, col doré et béret de l'Académie.
			m._cylinder(root, Vector3.UP * 0.302, 0.072, 0.168, 0.135, "#344583", 8)
			m._cylinder(root, Vector3.UP * 0.35, 0.074, 0.127, 0.055, "#eac477", 8)
			m._solid(root, Vector3(0.016, 0.501, -0.01), Vector3(0.276, 0.12, 0.235), "#2c437c", 8)
			m._box(root, Vector3(-0.141, 0.229, 0.048), Vector3(0.070, 0.162, 0.152), "#bd4656").rotation.x = -0.2
			m._box(root, Vector3(-0.141, 0.306, 0.038), Vector3(0.054, 0.019, 0.136), "#ffe49e")
		"jardin":
			if not winter:
				m._cylinder(root, Vector3.UP * 0.489, 0.171, 0.18, 0.032, "#d4a654", 10)
				m._cylinder(root, Vector3.UP * 0.524, 0.084, 0.108, 0.072, "#e5bd75", 8)
			m._cylinder(root, Vector3(0.143, 0.231, 0.09), 0.115, 0.081, 0.13, "#bd8246", 8)
			for k in 3:
				m._solid(root, Vector3(0.1 + 0.041 * k, 0.314 + 0.025 * (k % 2), 0.09), Vector3(0.067, 0.089, 0.066), "#86a641", 6)
		"forge", "pierre", "bois":
			var apron := "#e6bf84" if role == "pierre" else ("#58413c" if role == "forge" else "#ad734f")
			m._box(root, Vector3(0, 0.25, 0.103), Vector3(0.155, 0.182, 0.030), apron)
			var tool := Node3D.new()
			root.add_child(tool)
			tool.position = Vector3(0.138, 0.224, 0.03)
			tool.rotation.z = -0.32
			m._box(tool, Vector3.UP * 0.09, Vector3(0.035, 0.445, 0.038), "#94704e")
			if role == "bois":
				m._cylinder(tool, Vector3(0.04, 0.276, 0), 0.055, 0.108, 0.087, "#d1dada", 4).scale.z = 0.42
			elif role == "pierre":
				m._solid(tool, Vector3(0, 0.298, 0), Vector3(0.256, 0.062, 0.055), "#c8dce2", 6)
			else:
				m._box(tool, Vector3(0, 0.282, 0), Vector3(0.168, 0.104, 0.092), "#a5b5ba")
			m._cylinder(root, Vector3.UP * 0.482, 0.096, 0.103, 0.051, "#bd674d" if role == "bois" else "#64768b", 8)
		"marchand":
			m._cylinder(root, Vector3.UP * 0.33, 0.078, 0.16, 0.09, "#da9864", 8)
			m._solid(root, Vector3(0, 0.516, 0), Vector3(0.225, 0.109, 0.219), "#a43858", 8)
			m._box(root, Vector3(-0.144, 0.223, 0.027), Vector3(0.103, 0.148, 0.158), "#86503e")
			m._box(root, Vector3(-0.145, 0.265, 0.075), Vector3(0.111, 0.052, 0.078), "#f0bf70")
		_:
			m._cylinder(root, Vector3.UP * 0.299, 0.113, 0.12, 0.04, "#c7a375", 8)


static func animal(m: Kit, root: Node3D, cat: bool, step: float) -> void:
	var fur := "#c86b3b" if cat else "#a16c43"
	var cream := "#ffdbab" if cat else "#edcd99"
	var size := 0.9 if cat else 1.15
	var shape := Node3D.new()
	root.add_child(shape)
	shape.scale = Vector3.ONE * size
	m._solid(shape, Vector3(0, 0.178, 0), Vector3(0.172, 0.169, 0.36), fur, 8)
	for side: float in [-1, 1]:
		for end: float in [-1, 1]:
			var stride := side * end * step
			m._box(shape, Vector3(side * 0.057, 0.084, end * 0.095 + stride), Vector3(0.051, 0.15, 0.066), cream).rotation.x = -stride * 6.0
	m._solid(shape, Vector3(0, 0.265, 0.144), Vector3(0.183, 0.172, 0.18), fur, 7)
	m._solid(shape, Vector3(0, 0.235, 0.232), Vector3(0.123, 0.085, 0.095 if cat else 0.166), cream, 7)
	m._solid(shape, Vector3(0, 0.262, 0.268 if cat else 0.299), Vector3(0.061, 0.043, 0.046), "#433d43", 6)
	for side: float in [-1, 1]:
		if cat:
			m._cylinder(shape, Vector3(side * 0.057, 0.35, 0.127), 0.003, 0.062, 0.118, fur, 4)
		else:
			m._solid(shape, Vector3(side * 0.089, 0.257, 0.128), Vector3(0.063, 0.178, 0.111), "#59463a", 7)
	var tail := m._box(shape, Vector3(0.018, 0.275 if cat else 0.219, -0.197), Vector3(0.052, 0.257 if cat else 0.202, 0.056), fur)
	tail.rotation.x = -0.24 if cat else -0.98
	tail.rotation.z = step * 3.0
	if cat:
		m._box(shape, Vector3(0.033, 0.401, -0.207), Vector3(0.054, 0.078, 0.056), "#603d38").rotation.z = -0.58
	else:
		m._cylinder(shape, Vector3(0, 0.222, 0.102), 0.084, 0.086, 0.041, "#347d84", 8)


static func accessory(m: Kit, root: Node3D, rain: bool, variant: int) -> void:
	if not rain:
		m._solid(root, Vector3(0, 0.54, 0), Vector3(0.266, 0.182, 0.246), "#b94c46", 8)
		m._cylinder(root, Vector3.UP * 0.511, 0.139, 0.129, 0.054, "#ecac75", 10)
		m._solid(root, Vector3(0.014, 0.647, -0.01), Vector3.ONE * 0.092, "#ffdfb4", 7)
		return
	# Huit quartiers de toile et un jonc sombre, avec le manche dans la main droite.
	var center := Vector3(0.085, 0.726, -0.038)
	var colors := ["#df8a52", "#fee1a0"] if variant == 0 else ["#408788", "#9acdb0"]
	m._cylinder(root, Vector3(0.085, 0.46, -0.038), 0.014, 0.014, 0.52, "#5c493e", 6)
	var rim := 0.313
	for j in 8:
		var a := TAU * j / 8.0
		var b := TAU * (j + 1) / 8.0
		var low_a := center + Vector3(cos(a) * rim, -0.121, sin(a) * rim)
		var low_b := center + Vector3(cos(b) * rim, -0.121, sin(b) * rim)
		var middle := (low_a + low_b) * 0.5 - Vector3.UP * 0.026
		var canvas := SurfaceTool.new()
		canvas.begin(Mesh.PRIMITIVE_TRIANGLES)
		for point: Vector3 in [center, low_a, middle, center, middle, low_b]:
			canvas.add_vertex(point)
		canvas.generate_normals()
		var piece := MeshInstance3D.new()
		piece.mesh = canvas.commit()
		piece.material_override = m._material(colors[j % 2], false)
		root.add_child(piece)
	m._solid(root, center + Vector3.UP * 0.014, Vector3.ONE * 0.049, "#f1c47c", 6)
