extends RefCounted
## Kit partagé des modèles du bourg (Ville v2 · lot 2), porté de ville/atelier_modele.gd et ville/assemblage.gd.
## Les modèles se dessinent pièce par pièce, une teinte par pièce, avec les mêmes primitives que la scène
## de la cité. La cuisson range ensuite chaque pièce dans l’un des cinq matériaux du kit (bardage, ardoise,
## enduit, laiton, vitrage) : la teinte passe au sommet, si bien qu’un modèle ou un secteur cuit compte au
## plus une surface par matériau.

const ENDUIT := &"enduit"
const BARDAGE := &"bardage"
const ARDOISE := &"ardoise"
const LAITON := &"laiton"
const VITRAGE := &"vitrage"
const FINISHES: Array[StringName] = [ENDUIT, BARDAGE, ARDOISE, LAITON, VITRAGE]
const MATERIALS := {
	ENDUIT: preload("res://assets/ville/enduit.tres"),
	BARDAGE: preload("res://assets/ville/bardage.tres"),
	ARDOISE: preload("res://assets/ville/ardoise.tres"),
	LAITON: preload("res://assets/ville/laiton.tres"),
	VITRAGE: preload("res://assets/ville/vitrage.tres"),
}
const SECTOR_SIZE := 10.0
## Lot 6 · variante réduite d’une instance cuite (méta) ; ou instance masquée en distance moyenne et plan.
const REDUCED_MESH := &"maillage_reduit"
const REDUCED_HIDE := &"masque_reduit"
const MASS_MIDDLE := 0.14
const MASS_LARGEST := 0.32
## Une variante réduite n’est gardée que si elle retire au moins 25 % des triangles d’une surface.
const MIN_TRIM := 0.75
## Pièces de métal : laiton, cuivre, fer forgé et lames.
const LAITON_TONES := ["#c49b66", "#c9a477", "#99715b", "#b16e49", "#505461", "#38444d", "#d69a45", "#b58d60",
	"#53474c", "#a1a7aa", "#91979a", "#a2b3b2", "#a8b7b2", "#a5ada6", "#a1a0a0", "#ceab69", "#bca065",
	"#ae813e", "#e8c67a", "#b1cfcd", "#526578", "#dbe3cf", "#64829c", "#454b66", "#5f596c", "#594e52",
	"#5d5050", "#524e5b", "#605256", "#8d8279", "#c3a36a", "#be9765", "#d0b38b", "#6a6057", "#c5a35f"]
## Bois de charpente, de bardage et de grume.
const BARDAGE_TONES := ["#624d49", "#aa7e56", "#936344", "#71554e", "#d1a26d", "#e1ac78", "#c29b61", "#c7a46d",
	"#d4b37a", "#d0a570", "#c6a575", "#916347", "#d4aa75", "#bb8e5e", "#a87c55", "#d0a578", "#9f633a",
	"#ce9762", "#946232", "#a28461", "#837669", "#a98866", "#ad8969", "#806b61", "#a89172", "#bb966d",
	"#ceb089", "#bc9874", "#a78361", "#785e47", "#95764f", "#8d633d", "#d2ab7a", "#b69066", "#9a7354",
	"#9f805b", "#a78d72", "#b48c56", "#edbe7c", "#6b4f3d", "#8a6a4e", "#7a5b45", "#b08b69", "#846b5b"]

## Tant qu’il est renseigné, les pièces dessinées prennent ce matériau (par exemple les pans d’un toit).
var finish_hint := &""
var _materials := {}
var _faceted := {}
var _laiton := {}
var _bardage := {}
## Lot 6 · tableaux de surface déjà lus : formes canoniques (boîte unité, cylindres par proportion) et
## maillages partagés ({id: [weakref, [tableaux par surface]]}). Lire une primitive la génère et l’envoie
## au GPU : la cuisson relit plutôt la forme canonique, mise à l’échelle par le repère de la pièce.
var _shapes := {}
var _shared := {}


func _init() -> void:
	for tone: String in LAITON_TONES:
		_laiton[tone] = true
	for tone: String in BARDAGE_TONES:
		_bardage[tone] = true


## Matériau de la pièce selon sa teinte : vitrage s’il luit, sinon laiton, bardage ou enduit.
func finish_of(color: String, glow: bool) -> StringName:
	if glow:
		return VITRAGE
	if finish_hint != &"":
		return finish_hint
	var tone := color.to_lower()
	if _laiton.has(tone):
		return LAITON
	if _bardage.has(tone):
		return BARDAGE
	return ENDUIT


func _material(color: String, glow: bool) -> StandardMaterial3D:
	var finish := finish_of(color, glow)
	var key := "%s|%s|%s" % [color, glow, finish]
	if not _materials.has(key):
		# Matériau de dessin : il ne sert qu’avant la cuisson, et à la sélection des pièces.
		var source := StandardMaterial3D.new()
		source.albedo_color = Color(color)
		source.roughness = 0.92
		if glow:
			source.emission_enabled = true
			source.emission = Color(color)
			source.emission_energy_multiplier = 0.47
		source.set_meta(&"finish", finish)
		_materials[key] = source
	return _materials[key]


func _mesh(parent: Node3D, pos: Vector3, shape: Mesh, color: String, glow: bool) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.material_override = _material(color, glow)
	part.position = pos
	parent.add_child(part)
	return part


func _box(parent: Node3D, pos: Vector3, dimensions: Vector3, color: String, glow := false) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = dimensions
	return _mesh(parent, pos, shape, color, glow)


func _cylinder(parent: Node3D, pos: Vector3, top: float, bottom: float, height: float, color: String, facets: int, glow := false) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = top
	shape.bottom_radius = bottom
	shape.height = height
	shape.radial_segments = facets
	shape.rings = 0
	return _mesh(parent, pos, shape, color, glow)


## Volume arrondi à facettes franches (5 à 9 côtés, deux anneaux) : le low-poly du bourg.
func _solid(parent: Node3D, pos: Vector3, dimensions: Vector3, color: String, facets: int, glow := false) -> MeshInstance3D:
	var sides := clampi(facets, 5, 9)
	if not _faceted.has(sides):
		var sphere := SphereMesh.new()
		sphere.radial_segments = sides
		sphere.rings = 2
		var faces := sphere.get_faces()
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(0, faces.size(), 3):
			var normal := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).normalized()
			if normal.is_zero_approx():
				continue
			for j in 3:
				surface.set_normal(normal)
				surface.add_vertex(faces[i + j])
		_faceted[sides] = surface.commit()
	var part := _mesh(parent, pos, _faceted[sides], color, glow)
	part.scale = dimensions
	return part


func _crystal(parent: Node3D, pos: Vector3, color: String, height: float) -> void:
	_cylinder(parent, pos, 0.0, height * 0.37, height, color, 5, true)


## Les modèles cuits n’allument pas de lampe : leurs vitrages émissifs suffisent, la scène garde
## seulement la source chaude du perron et celle d’une lanterne.
func _window_light(_root: Node3D, _pos: Vector3, _tint: String, _strength: float) -> void:
	pass


## Toit à deux pans, pignons d’enduit et rangs d’ardoises biseautées (aucun cube par tuile).
func _roof(root: Node3D, pos: Vector3, span: float, length: float, rise: float, roof: String, gable: String) -> void:
	var half := span * 0.5
	var depth := length * 0.5
	var pitch := atan2(rise, half)
	var run := sqrt(half * half + rise * rise)
	var previous := finish_hint
	finish_hint = ARDOISE
	for side: float in [-1.0, 1.0]:
		var slope := _box(root, pos + Vector3(side * half * 0.5, rise * 0.5, 0), Vector3(run + 0.08, 0.07, length), roof)
		slope.rotation.z = -side * pitch
	_box(root, pos + Vector3(0, rise + 0.025, 0), Vector3(0.075, 0.069, length + 0.058), "#596276")
	var shades: Array[SurfaceTool] = []
	for i in 3:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		shades.append(surface)
	var rows := clampi(roundi(span / 0.42), 2, 5)
	var columns := clampi(roundi(length / 0.29), 2, 7)
	for side: float in [-1.0, 1.0]:
		var normal := Vector3(side * rise, half, 0).normalized()
		for row in rows:
			var u := float(row) / rows
			var v := float(row + 1) / rows
			var stagger := 0.5 if row % 2 else 0.0
			for col in range(columns + 1):
				var z0 := maxf(0, (col - stagger) / columns) * length - depth + 0.009
				var z1 := minf(1, (col + 1 - stagger) / columns) * length - depth - 0.009
				if z1 - z0 < 0.04:
					continue
				var high := Vector3(side * half * u, rise * (1 - u), 0) + normal * 0.052
				var low := Vector3(side * half * v, rise * (1 - v), 0) + normal * 0.067
				var bevel := (high - low) * 0.10
				var points := PackedVector3Array([high + Vector3.BACK * z0, high + Vector3.BACK * z1,
					low + bevel + Vector3.BACK * z1, low + Vector3.BACK * (z1 - 0.028),
					low + Vector3.BACK * (z0 + 0.028), low + bevel + Vector3.BACK * z0])
				var surface := shades[posmod(col + row * 2 + floori(col * 0.5) + int(side), 3)]
				for j in range(1, 5):
					var order := [0, j, j + 1] if side < 0 else [0, j + 1, j]
					for k: int in order:
						surface.set_normal(normal)
						surface.add_vertex(points[k])
	for i in shades.size():
		var tile := Color(roof).lerp(Color("#9ba4b5"), 0.09 + i * 0.095)
		_mesh(root, pos, shades[i].commit(), "#" + tile.to_html(false), false)
	finish_hint = previous
	var faces := SurfaceTool.new()
	faces.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sign_z: float in [-1.0, 1.0]:
		var start := Vector3(-half + 0.04, 0, sign_z * (depth - 0.04))
		var tip := Vector3(0, rise - 0.045, sign_z * (depth - 0.04))
		var end := Vector3(half - 0.04, 0, sign_z * (depth - 0.04))
		for vertex: Vector3 in ([start, tip, end] if sign_z > 0.0 else [end, tip, start]):
			faces.add_vertex(vertex)
	faces.generate_normals()
	_mesh(root, pos, faces.commit(), gable, false)


func _window(root: Node3D, pos: Vector3, width: float, height: float, color: String, lit := true) -> void:
	_box(root, pos, Vector3(width + 0.048, height * 0.88, 0.051), "#494856")
	var arch := _solid(root, pos + Vector3(0, height * 0.37, 0.0), Vector3(width + 0.052, width + 0.06, 0.055), "#716577", 9)
	arch.position.z += 0.01
	_box(root, pos + Vector3(0, 0, 0.031), Vector3(width, height * 0.84, 0.040), color, lit)
	_solid(root, pos + Vector3(0, height * 0.37, 0.051), Vector3(width * 0.91, width, 0.031), color, 9, lit)
	_box(root, pos + Vector3(0, 0.0, 0.060), Vector3(0.028, height * 0.97, 0.023), "#6e5866")
	_box(root, pos + Vector3(0, 0.05, 0.060), Vector3(width + 0.015, 0.027, 0.023), "#6e5866")


func _banner(root: Node3D, pos: Vector3, color: String) -> void:
	_box(root, pos, Vector3(0.19, 0.38, 0.035), color)
	_box(root, pos + Vector3(0, 0.19, 0.016), Vector3(0.23, 0.028, 0.034), "#be9a75")
	_box(root, pos + Vector3(0, 0.001, 0.024), Vector3(0.039, 0.083, 0.024), "#d3b187")


func _chimney(root: Node3D, pos: Vector3, color: String) -> void:
	_box(root, pos, Vector3(0.215, 0.77, 0.18), color)
	_box(root, pos + Vector3(0, 0.35, 0), Vector3(0.305, 0.11, 0.27), color)
	_box(root, pos + Vector3(0, 0.408, 0), Vector3(0.19, 0.025, 0.17), "#494752")


## Cuit un modèle : ses pièces deviennent au plus deux instances (matériaux opaques, vitrages),
## avec une surface par matériau du kit. Les lumières et les nœuds hors kit sont conservés.
func bake(root: Node3D) -> Array[MeshInstance3D]:
	var cells := {}
	var consumed: Array[Node] = []
	_gather(root, Transform3D.IDENTITY, cells, consumed, 0.0)
	_discard(root, consumed)
	var made: Array[MeshInstance3D] = []
	for cell: Vector2i in cells:
		made.append_array(_emit(root, cells[cell], "Modele"))
	_forget_freed()
	return made


## Lot 6 · cuisson par étapes : bake_begin(), puis bake_part() pour chaque pièce dessinée hors de l’arbre,
## puis bake_end(). Le résultat est celui de bake() sur l’ensemble des pièces, mais le travail se répartit
## sur plusieurs images.
func bake_begin() -> Dictionary:
	return {"cells": {}}


## Verse les pièces d’un contenant dans la cuisson en cours ; les nœuds hors kit (ancrages, lumières)
## rejoignent target à la même place. Le contenant est libéré.
func bake_part(state: Dictionary, holder: Node3D, target: Node3D) -> void:
	var consumed: Array[Node] = []
	_gather(holder, Transform3D.IDENTITY, state["cells"], consumed, 0.0)
	_discard(holder, consumed)
	for child in holder.get_children():
		holder.remove_child(child)
		target.add_child(child)
	holder.free()


func bake_end(state: Dictionary, root: Node3D) -> Array[MeshInstance3D]:
	var made: Array[MeshInstance3D] = []
	for cell: Vector2i in state["cells"]:
		made.append_array(_emit(root, state["cells"][cell], "Modele"))
	_forget_freed()
	return made


## Cuit un décor étendu par secteurs de SECTOR_SIZE unités : une instance opaque et une instance
## de vitrages par secteur, une surface par matériau.
func bake_sectors(root: Node3D, sector := SECTOR_SIZE) -> void:
	var cells := {}
	var consumed: Array[Node] = []
	_gather(root, Transform3D.IDENTITY, cells, consumed, sector)
	_discard(root, consumed)
	for cell: Vector2i in cells:
		var group := Node3D.new()
		group.name = "Secteur_%d_%d" % [cell.x, cell.y]
		root.add_child(group)
		_emit(group, cells[cell], "Pieces")
	_forget_freed()


## Oublie les tableaux des maillages libérés depuis (pièces uniques déjà cuites).
func _forget_freed() -> void:
	for id: int in _shared.keys():
		if (_shared[id][0] as WeakRef).get_ref() == null:
			_shared.erase(id)


## Lot 6 · cuisson par secteurs en plusieurs étapes. L’étape ajoutée à steps relève, quand elle tourne,
## les pièces posées par les étapes précédentes, puis ajoute à la suite une étape par lot de pièces et
## l’émission des secteurs : la préparation d’un anneau ne cuit plus tout son réseau dans une image.
func bake_sectors_into(steps: Array[Callable], root: Node3D, sector := SECTOR_SIZE, chunk := 16) -> void:
	steps.append(func() -> void:
		var state := {"cells": {}, "consumed": [] as Array[Node]}
		var children := root.get_children()
		for i in range(0, children.size(), chunk):
			steps.append(_gather_list.bind(children.slice(i, i + chunk), Transform3D.IDENTITY, state["cells"],
				state["consumed"], sector))
		steps.append(func() -> void:
			_discard(root, state["consumed"])
			# Un secteur émis par étape.
			for cell: Vector2i in state["cells"]:
				steps.append(func() -> void:
					var group := Node3D.new()
					group.name = "Secteur_%d_%d" % [cell.x, cell.y]
					root.add_child(group)
					_emit(group, state["cells"][cell], "Pieces"))
			steps.append(_forget_freed)))


func _gather(parent: Node, from_root: Transform3D, cells: Dictionary, consumed: Array[Node], sector: float) -> void:
	_gather_list(parent.get_children(), from_root, cells, consumed, sector)


func _gather_list(parts: Array, from_root: Transform3D, cells: Dictionary, consumed: Array[Node], sector: float) -> void:
	for part: Node in parts:
		if not part is Node3D:
			continue
		var pose: Transform3D = from_root * (part as Node3D).transform
		if not part is MeshInstance3D:
			_gather(part, pose, cells, consumed, sector)
			continue
		var piece := part as MeshInstance3D
		if piece.mesh == null or piece.has_meta(&"keep"):
			continue
		var usable := true
		for s in piece.mesh.get_surface_count():
			if not _surface_material(piece, s) is StandardMaterial3D:
				usable = false
		if not usable:
			continue
		var shape := surface_arrays(piece.mesh)
		var shape_pose: Transform3D = pose * shape[1]
		# Boîte englobante de la pièce dans la scène, sans regénérer la primitive.
		var bounds: AABB = shape_pose * (shape[2] as AABB)
		var cell := Vector2i.ZERO
		if sector > 0.0:
			var mid := bounds.get_center()
			cell = Vector2i(floori(mid.x / sector), floori(mid.z / sector))
		if not cells.has(cell):
			cells[cell] = {}
		var mass := is_mass(bounds.size)
		var normal_pose := Transform3D(shape_pose.basis.inverse().transposed(), Vector3.ZERO)
		for s in piece.mesh.get_surface_count():
			var source := _surface_material(piece, s) as StandardMaterial3D
			var glow := source.emission_enabled
			var finish: StringName = source.get_meta(&"finish", finish_of("#" + source.albedo_color.to_html(false), glow))
			var color := source.albedo_color
			if not cells[cell].has(finish):
				cells[cell][finish] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array(),
					PackedInt32Array()]
			_append(cells[cell][finish], shape[0][s], shape_pose, normal_pose, color, mass)
		consumed.append(piece)


## Lot 6 · une pièce « massive » reste dans la variante réduite (distance moyenne et plan) : sa dimension
## médiane couvre au moins deux pixels à 26 unités de large (0,14) et sa plus grande au moins 0,32
## (ville/assemblage.gd). Les petits accessoires (ferrures, enseignes, pots, moulures) disparaissent.
static func is_mass(dims: Vector3) -> bool:
	var largest := dims[dims.max_axis_index()]
	var middle := dims.x + dims.y + dims.z - largest - dims[dims.min_axis_index()]
	return middle >= MASS_MIDDLE and largest >= MASS_LARGEST


## Tableaux des surfaces d’un maillage, repère qui ramène la forme lue aux dimensions du maillage et
## boîte englobante de la forme lue : [[tableaux par surface], Transform3D, AABB]. Une boîte sans subdivision se lit sur la boîte unité ; un cylindre
## sur le cylindre de même proportion, de rayon 1 et de hauteur 1 ; un maillage partagé n’est lu qu’une fois.
func surface_arrays(mesh: Mesh) -> Array:
	if mesh is BoxMesh:
		var box := mesh as BoxMesh
		if box.subdivide_width == 0 and box.subdivide_height == 0 and box.subdivide_depth == 0 \
				and box.size.x > 0.0 and box.size.y > 0.0 and box.size.z > 0.0:
			var unit: Array = _canonical("box", func() -> Mesh: return BoxMesh.new())
			return [unit[0], Transform3D(Basis.from_scale(box.size), Vector3.ZERO), unit[1]]
	elif mesh is CylinderMesh:
		var tube := mesh as CylinderMesh
		var radius := maxf(tube.top_radius, tube.bottom_radius)
		if radius > 0.0 and tube.height > 0.0:
			var top := tube.top_radius / radius
			var bottom := tube.bottom_radius / radius
			var key := "cylindre|%s|%s|%d|%d|%s|%s" % [top, bottom, tube.radial_segments, tube.rings, tube.cap_top, tube.cap_bottom]
			var canonical: Array = _canonical(key, func() -> Mesh:
				var unit := CylinderMesh.new()
				unit.top_radius = top
				unit.bottom_radius = bottom
				unit.height = 1.0
				unit.radial_segments = tube.radial_segments
				unit.rings = tube.rings
				unit.cap_top = tube.cap_top
				unit.cap_bottom = tube.cap_bottom
				return unit)
			return [canonical[0], Transform3D(Basis.from_scale(Vector3(radius, tube.height, radius)), Vector3.ZERO),
				canonical[1]]
	var id := mesh.get_instance_id()
	var known: Array = _shared.get(id, [])
	if known.is_empty() or (known[0] as WeakRef).get_ref() != mesh:
		var surfaces := _read(mesh)
		known = [weakref(mesh), surfaces, mesh.get_aabb()]
		_shared[id] = known
	return [known[1], Transform3D.IDENTITY, known[2]]


## Forme canonique lue une fois : [[tableaux par surface], AABB].
func _canonical(key: String, make: Callable) -> Array:
	if not _shapes.has(key):
		var mesh: Mesh = make.call()
		_shapes[key] = [_read(mesh), mesh.get_aabb()]
	return _shapes[key]


static func _read(mesh: Mesh) -> Array:
	var surfaces := []
	for s in mesh.get_surface_count():
		surfaces.append(mesh.surface_get_arrays(s))
	return surfaces


func _surface_material(piece: MeshInstance3D, surface: int) -> Material:
	if piece.material_override != null:
		return piece.material_override
	var material := piece.get_surface_override_material(surface)
	return material if material != null else piece.mesh.surface_get_material(surface)


## buffers : sommets, normales, couleurs, indices et plages [début, fin) des indices des pièces massives.
func _append(buffers: Array, arrays: Array, pose: Transform3D, normal_pose: Transform3D, color: Color, mass := true) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: Variant = arrays[Mesh.ARRAY_INDEX]
	# Les tampons sont sortis du tableau le temps de l’ajout : sans seconde référence, aucune copie.
	var target_vertices: PackedVector3Array = buffers[0]
	var target_normals: PackedVector3Array = buffers[1]
	var target_colors: PackedColorArray = buffers[2]
	var target_indices: PackedInt32Array = buffers[3]
	var masses: PackedInt32Array = buffers[4]
	buffers.fill(null)
	var base := target_vertices.size()
	target_vertices.append_array(pose * vertices)
	target_normals.append_array(normal_pose * normals)
	var tint := PackedColorArray()
	tint.resize(vertices.size())
	tint.fill(color)
	target_colors.append_array(tint)
	var start := target_indices.size()
	if indices == null:
		target_indices.resize(start + vertices.size())
		for i in vertices.size():
			target_indices[start + i] = base + i
	else:
		var source: PackedInt32Array = indices
		target_indices.resize(start + source.size())
		for i in source.size():
			target_indices[start + i] = base + source[i]
	if mass:
		# Les pièces massives consécutives forment une seule plage.
		if not masses.is_empty() and masses[masses.size() - 1] == start:
			masses[masses.size() - 1] = target_indices.size()
		else:
			masses.append(start)
			masses.append(target_indices.size())
	buffers[0] = target_vertices
	buffers[1] = target_normals
	buffers[2] = target_colors
	buffers[3] = target_indices
	buffers[4] = masses


func _emit(root: Node3D, finishes: Dictionary, prefix: String) -> Array[MeshInstance3D]:
	var made: Array[MeshInstance3D] = []
	var solid := ArrayMesh.new()
	var glass := ArrayMesh.new()
	# Lot 6 · variantes réduites (sans petits accessoires) : mêmes sommets, indices des pièces massives.
	var reduced := {solid: ArrayMesh.new(), glass: ArrayMesh.new()}
	var trimmed := {solid: false, glass: false}
	for finish: StringName in FINISHES:
		if not finishes.has(finish):
			continue
		var buffers: Array = finishes[finish]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = buffers[0]
		arrays[Mesh.ARRAY_NORMAL] = buffers[1]
		arrays[Mesh.ARRAY_COLOR] = buffers[2]
		arrays[Mesh.ARRAY_INDEX] = buffers[3]
		var target := glass if finish == VITRAGE else solid
		target.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		target.surface_set_material(target.get_surface_count() - 1, MATERIALS[finish])
		target.surface_set_name(target.get_surface_count() - 1, String(finish))
		var masses: PackedInt32Array = buffers[4]
		var all: PackedInt32Array = buffers[3]
		if masses.size() == 2 and masses[0] == 0 and masses[1] == all.size():
			_add_reduced(reduced[target], arrays, finish)
			continue
		var kept := PackedInt32Array()
		for k in range(0, masses.size(), 2):
			kept.append_array(all.slice(masses[k], masses[k + 1]))
		if kept.size() >= all.size() * MIN_TRIM:
			# Trop peu d’accessoires pour justifier une seconde copie des sommets en mémoire vidéo.
			_add_reduced(reduced[target], arrays, finish)
			continue
		trimmed[target] = true
		if kept.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = kept
		_add_reduced(reduced[target], arrays, finish)
	for mesh: ArrayMesh in [solid, glass]:
		if mesh.get_surface_count() == 0:
			continue
		var instance := MeshInstance3D.new()
		instance.name = prefix + ("Vitrage" if mesh == glass else "")
		instance.mesh = mesh
		if mesh == glass:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if trimmed[mesh]:
			var light: ArrayMesh = reduced[mesh]
			if light.get_surface_count() == 0:
				instance.set_meta(REDUCED_HIDE, true)
			else:
				instance.set_meta(REDUCED_MESH, light)
		root.add_child(instance)
		made.append(instance)
	return made


func _add_reduced(mesh: ArrayMesh, arrays: Array, finish: StringName) -> void:
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, MATERIALS[finish])
	mesh.surface_set_name(mesh.get_surface_count() - 1, String(finish))


## Retire les pièces cuites, puis les pivots devenus vides ; garde lumières, nœuds hors kit et ancrages
## d’animation (méta « anchor », posés par city_trades.gd pour le lot 5).
func _discard(root: Node, consumed: Array[Node]) -> void:
	for piece in consumed:
		piece.get_parent().remove_child(piece)
		piece.free()
	_prune(root)


func _prune(parent: Node) -> void:
	for child in parent.get_children():
		_prune(child)
		if child.get_class() == "Node3D" and child.get_child_count() == 0 and child.get_script() == null \
				and not child.has_meta(&"anchor"):
			parent.remove_child(child)
			child.free()


## Matériau d’une surface cuite (pour les tests et la scène).
static func surface_finish(mesh: Mesh, surface: int) -> StringName:
	for finish: StringName in MATERIALS:
		if mesh.surface_get_material(surface) == MATERIALS[finish]:
			return finish
	return &""
