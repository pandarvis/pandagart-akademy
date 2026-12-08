extends RefCounted
## Ville v2 · lot 6 — niveaux de détail et rejet hors champ de la cité, portés de ville/visibilite.gd.
##
## Trois distances selon la largeur de sol visible (hystérésis pour ne pas battre au seuil) :
##   - rue (< 17 unités) : modèles complets, ombres de tout le décor ;
##   - moyenne (17 à 26) : variantes réduites cuites au chargement (sans petits accessoires, city_kit.gd),
##     plus d’ombre pour les secteurs de décor, les arbres ni la maçonnerie (les bâtiments jouables gardent
##     la leur) ;
##   - plan (≥ 26) : le soleil ne projette plus d’ombre ; décor, réseau et parcelles s’affichent en lots
##     assemblés de 32 unités par matériau, préparés hors de l’image (une fois, puis gardés tant que la
##     cité ne change pas).
## Le rejet hors champ projette chaque boîte sur les trois axes de la caméra orthographique. Une pièce
## qui porte une ombre reste affichée jusqu’à SHADOW_MARGIN unités hors du cadre, côté soleil compris :
## son ombre peut entrer à l’écran (bords d’écran vérifiés dans tests/ui_city_test.gd).
## Les couches mobiles (habitants, métiers et cultures) ne sont pas assemblées avec le décor fixe.

const Kit = preload("res://scripts/city_kit.gd")
const STREET := 0
const MEDIUM := 1
const MAP := 2
const TIER_NAMES := ["rue", "moyenne", "plan"]
const MEDIUM_IN := 17.0
const MEDIUM_OUT := 15.5
const MAP_IN := 26.0
const MAP_OUT := 23.0
## Marge des pièces qui projettent une ombre (unités) : la plus haute tour (≈ 3,5) jette une ombre
## d’environ 2,7 unités sous un soleil à 53°.
const SHADOW_MARGIN := 3.0
const MAP_CELL := 32.0
## Le rejet s’applique avec une marge : tant que la caméra n’a pas glissé de plus de CULL_SLACK unités
## ni changé de zoom de plus de 4 %, le résultat reste valable et n’est pas recalculé.
const CULL_SLACK := 1.5
## Au-delà de cette taille, une pièce est toujours tenue pour visible (relief, rivière).
const HUGE := 180.0
## Groupes indexés : nom du nœud de premier niveau sous la scène → genre. La campagne (haies, bosquets,
## chemins) se traite comme les bois : rejetée par secteur, sans ombre dès la distance moyenne.
const ROOTS := {"Relief": "relief", "Bois": "bois", "Campagne": "bois", "Reseau": "reseau", "Quartiers": "decor",
	"Comptoir": "site"}
const MOBILE := ["Habitants", "Metiers", "Cultures", "ChampsCapitale", "CarteAssemblee"]

var tier := STREET
var shadows := true
var visible_count := 0
var culled_count := 0
## Lots du plan prêts (assemblés pour l’état courant de la cité).
var map_ready := false
## Une reconstruction a eu lieu : l’index sera refait à la prochaine application.
var dirty := true
var map_root: Node3D
## [nœud, centre, demi-taille, maillage complet, variante réduite, masquée réduite, ombre d’origine, genre]
var _entries: Array = []
var _map_entries: Array = []
var _map_job: Array = []
var _map_next := 0
var _map_groups := {}
var _map_cells: Array = []
var _map_built: Array[MeshInstance3D] = []
var _field: Node3D
var _last_tier := -1
var _ignored := {}
var _sun_dir := Vector3.ZERO
var _culled_at := Transform3D()
var _culled_size := -1.0
## Applications du rejet effectivement recalculées (tests : la marge évite de refaire le calcul).
var cull_passes := 0
## Tout est affiché, sans réduction ni rejet (passage d’âge en cours).
var suspended := false


func _init(field: Node3D) -> void:
	_field = field
	map_root = Node3D.new()
	map_root.name = "CarteAssemblee"
	map_root.visible = false
	_field.add_child(map_root)


## Une pièce dont la visibilité appartient à la scène (anneau de sélection) n’est jamais rejetée.
func ignore(node: Node3D) -> void:
	_ignored[node] = true


## Passage d’âge : tout redevient complet et affiché (la caméra recule) jusqu’à resume().
func suspend() -> void:
	if dirty:
		_index()
	suspended = true
	_last_tier = -1
	map_root.visible = false
	for record: Array in _entries:
		if not is_instance_valid(record[0]):
			dirty = true
			continue
		var node: GeometryInstance3D = record[0]
		node.visible = true
		node.cast_shadow = record[6]
		if node is MeshInstance3D:
			(node as MeshInstance3D).mesh = record[3]


func resume() -> void:
	suspended = false
	invalidate()


## Fin d’un affichage complet d’une image (répétition de la fête, rendu passe 2) : la cité n’a pas
## changé, le rejet reprend à l’application suivante sans refaire l’index ni les lots du plan.
func end_reveal() -> void:
	suspended = false
	_last_tier = -1
	_culled_size = -1.0


## La cité a changé (parcelle, réseau, quartiers, passage d’âge) : index et lots du plan à refaire.
func invalidate() -> void:
	dirty = true
	_culled_size = -1.0
	map_ready = false
	_map_job.clear()
	_map_next = 0
	_map_cells.clear()
	for chunk: MeshInstance3D in _map_built:
		chunk.free()
	_map_built.clear()


func _index() -> void:
	_culled_size = -1.0
	_entries.clear()
	for child: Node in _field.get_children():
		if child == map_root or String(child.name) in MOBILE or not child is Node3D:
			continue
		var kind: String = ROOTS.get(String(child.name), "site" if String(child.name).begins_with("Site_") else "place")
		var parts: Array = child.find_children("*", "GeometryInstance3D", true, false)
		if child is GeometryInstance3D:
			parts.append(child)
		for node: GeometryInstance3D in parts:
			if _ignored.has(node) or node.has_meta(&"keep") or not (node is MeshInstance3D or node is MultiMeshInstance3D):
				continue
			if node is MeshInstance3D and (node as MeshInstance3D).mesh == null:
				continue
			var full: Mesh = node.get_meta(&"lod_complet", node.mesh) if node is MeshInstance3D else null
			if node is MeshInstance3D:
				node.set_meta(&"lod_complet", full)
			var shadow: int = node.get_meta(&"lod_ombre", node.cast_shadow)
			node.set_meta(&"lod_ombre", shadow)
			var local: AABB = node.get_aabb()
			# Lots instanciés (bois, haies) : leur boîte posée à la construction, juste même sans pilote
			# graphique (le serveur factice rend une boîte vide).
			if node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null \
					and (node as MultiMeshInstance3D).multimesh.custom_aabb.has_volume():
				local = (node as MultiMeshInstance3D).multimesh.custom_aabb
			var bounds: AABB = node.global_transform * local
			_entries.append([node, bounds.get_center(), bounds.size * 0.5, full, node.get_meta(Kit.REDUCED_MESH) if node.has_meta(Kit.REDUCED_MESH) else null,
				node.has_meta(Kit.REDUCED_HIDE), shadow, kind, bounds.size.length() > HUGE])
	dirty = false
	_last_tier = -1


## Applique distance et rejet à la caméra (sun_dir : sens de la lumière du soleil).
func apply(camera: Camera3D, width: float, height: float, sun_dir: Vector3) -> void:
	if suspended:
		shadows = width < MAP_IN
		return
	if dirty:
		_index()
	if not sun_dir.is_equal_approx(_sun_dir):
		# Même sur une caméra fixe, le soleil déplace la marge des ombres au fil des heures.
		_culled_size = -1.0
		_sun_dir = sun_dir
	var wanted := tier
	if tier == MAP:
		wanted = MAP if width > MAP_OUT else (MEDIUM if width > MEDIUM_OUT else STREET)
	elif tier == MEDIUM:
		wanted = MAP if width > MAP_IN else (MEDIUM if width > MEDIUM_OUT else STREET)
	else:
		wanted = MAP if width > MAP_IN else (MEDIUM if width > MEDIUM_IN else STREET)
	tier = wanted
	shadows = tier != MAP
	# Le plan attend ses lots : la distance moyenne le remplace le temps de la préparation.
	var shown := tier if tier != MAP or map_ready else MEDIUM
	if shown != _last_tier:
		_switch(shown)
	elif camera.global_transform.basis.is_equal_approx(_culled_at.basis) and _culled_size > 0.0 			and camera.global_position.distance_to(_culled_at.origin) < CULL_SLACK * 0.5 			and absf(height / _culled_size - 1.0) < 0.04:
		return
	_culled_at = camera.global_transform
	_culled_size = height
	cull_passes += 1
	# Cadre élargi de la marge : de petits déplacements n’imposent pas de recalcul.
	width += CULL_SLACK * 2.0
	height += CULL_SLACK * 2.0
	var axes := camera.global_transform.basis
	var x_extent := axes.x.abs()
	var y_extent := axes.y.abs()
	var z_extent := axes.z.abs()
	# Décalage de l’ombre, ramené dans le plan de l’écran : la marge s’étend du côté du soleil.
	var to_sun := -sun_dir.normalized()
	var sun_x := to_sun.dot(axes.x) * SHADOW_MARGIN
	var sun_y := to_sun.dot(axes.y) * SHADOW_MARGIN
	visible_count = 0
	culled_count = 0
	for list: Array in [_entries, _map_entries]:
		var use_map := list == _map_entries
		if use_map and shown != MAP:
			continue
		for record: Array in list:
			if not is_instance_valid(record[0]):
				dirty = true
				continue
			var node: GeometryInstance3D = record[0]
			var show := true
			if not use_map and shown == MAP and String(record[7]) != "relief" and String(record[7]) != "bois":
				# Sur le plan, les lots assemblés remplacent décor, réseau et parcelles.
				show = false
			elif shown != STREET and bool(record[5]):
				show = false
			elif not bool(record[8]):
				var offset: Vector3 = record[1] - camera.global_position
				var half: Vector3 = record[2]
				var across := offset.dot(axes.x)
				var up := offset.dot(axes.y)
				var low_x := -width * 0.5 - half.dot(x_extent)
				var high_x := width * 0.5 + half.dot(x_extent)
				var low_y := -height * 0.5 - half.dot(y_extent)
				var high_y := height * 0.5 + half.dot(y_extent)
				if shadows and node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
					# Une pièce située du côté du soleil, juste hors du cadre, y jette encore son ombre.
					high_x += maxf(sun_x, 0.0)
					low_x += minf(sun_x, 0.0)
					high_y += maxf(sun_y, 0.0)
					low_y += minf(sun_y, 0.0)
				var depth := -offset.dot(axes.z)
				show = across >= low_x and across <= high_x and up >= low_y and up <= high_y \
					and depth + half.dot(z_extent) >= camera.near and depth - half.dot(z_extent) <= camera.far
			node.visible = show
			if show:
				visible_count += 1
			else:
				culled_count += 1


## Passe d’une distance à l’autre : maillage complet ou réduit, ombres, lots du plan.
func _switch(shown: int) -> void:
	_last_tier = shown
	map_root.visible = shown == MAP
	for record: Array in _entries:
		if not is_instance_valid(record[0]):
			dirty = true
			continue
		var node: GeometryInstance3D = record[0]
		var kind: String = record[7]
		if node is MeshInstance3D:
			var reduced: Mesh = record[4]
			(node as MeshInstance3D).mesh = reduced if shown != STREET and reduced != null else record[3]
		var shadow: int = record[6]
		if shown == MAP or shown != STREET and kind in ["decor", "reseau", "bois", "place"]:
			shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.cast_shadow = shadow


## Lots du plan : les variantes réduites du décor, du réseau et des parcelles, assemblées par case de
## MAP_CELL unités et par matériau. La préparation avance par étapes (une pièce source par appel),
## appelée sous le budget de l’image par la scène ; vrai quand il reste du travail.
func prepare_map_step() -> bool:
	if map_ready or suspended:
		return false
	if dirty:
		_index()
	if _map_job.is_empty() and _map_next == 0:
		_map_groups = {}
		for record: Array in _entries:
			if String(record[7]) in ["relief", "bois"] or bool(record[5]) or not record[0] is MeshInstance3D:
				continue
			_map_job.append(record)
		if _map_job.is_empty():
			_finish_map()
			return false
	if _map_next < _map_job.size():
		var record: Array = _map_job[_map_next]
		_map_next += 1
		var node: MeshInstance3D = record[0]
		if is_instance_valid(node) and node.is_inside_tree() and _shown_in_tree(node):
			var mesh: Mesh = record[4] if record[4] != null else record[3]
			var center: Vector3 = record[1]
			var cell := Vector2i(floori(center.x / MAP_CELL), floori(center.z / MAP_CELL))
			if not _map_groups.has(cell):
				_map_groups[cell] = {}
			var materials: Dictionary = _map_groups[cell]
			for s in mesh.get_surface_count():
				var material := node.get_surface_override_material(s)
				if material == null:
					material = node.material_override if node.material_override != null else mesh.surface_get_material(s)
				if not materials.has(material):
					var builder := SurfaceTool.new()
					builder.begin(Mesh.PRIMITIVE_TRIANGLES)
					builder.set_material(material)
					materials[material] = builder
				(materials[material] as SurfaceTool).append_from(mesh, s, node.global_transform)
		return true
	if _map_cells.is_empty() and _map_built.is_empty() and not _map_groups.is_empty():
		_map_cells = _map_groups.keys()
	if not _map_cells.is_empty():
		_commit_map_cell()
		return true
	_finish_map()
	return false


## Une pièce fait partie du plan si son parent est affiché (parcelle ouverte, chantier, décor de l’âge).
func _shown_in_tree(node: Node3D) -> bool:
	var parent := node.get_parent() as Node3D
	return parent == null or parent.is_visible_in_tree()


## Assemblage d’un lot du plan (une case par appel) ; les lots restent hors de l’arbre jusqu’au dernier.
func _commit_map_cell() -> void:
	var cell: Vector2i = _map_cells.pop_back()
	var mesh := ArrayMesh.new()
	for tool: SurfaceTool in (_map_groups[cell] as Dictionary).values():
		tool.commit(mesh)
	_map_groups.erase(cell)
	var chunk := MeshInstance3D.new()
	chunk.name = "Lot_%d_%d" % [cell.x, cell.y]
	chunk.mesh = mesh
	chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_map_built.append(chunk)


## Les lots assemblés remplacent les anciens d’un bloc.
func _finish_map() -> void:
	for child in map_root.get_children():
		map_root.remove_child(child)
		child.free()
	_map_entries.clear()
	for chunk: MeshInstance3D in _map_built:
		map_root.add_child(chunk)
		var bounds := chunk.global_transform * chunk.mesh.get_aabb()
		_map_entries.append([chunk, bounds.get_center(), bounds.size * 0.5, chunk.mesh, null, false,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "plan", false])
	_map_built.clear()
	_map_cells.clear()
	_map_groups = {}
	_map_job.clear()
	_map_next = 0
	map_ready = true
	_last_tier = -1


## Appels de rendu estimés (sans pilote graphique, tests headless) : une passe par surface des pièces
## affichées dans le cadre, plus une passe d’ombre pour celles qui en projettent quand le soleil en
## donne. Les couches mobiles ne sont pas comptées ici.
func estimated_draw_calls(camera: Camera3D) -> int:
	if dirty and not suspended:
		apply(camera, camera.size * camera.get_viewport().get_visible_rect().size.aspect(), camera.size,
			Vector3(0.0, -1.0, 0.0) if _sun_dir == Vector3.ZERO else _sun_dir)
	var total := 0
	var planes := camera.get_frustum()
	for list: Array in [_entries, _map_entries]:
		for record: Array in list:
			if not is_instance_valid(record[0]):
				dirty = true
				continue
			var node: GeometryInstance3D = record[0]
			if not node.is_visible_in_tree():
				continue
			var surfaces := 0
			if node is MeshInstance3D:
				surfaces = (node as MeshInstance3D).mesh.get_surface_count() if (node as MeshInstance3D).mesh != null else 0
			elif node is MultiMeshInstance3D:
				var batch := (node as MultiMeshInstance3D).multimesh
				surfaces = batch.mesh.get_surface_count() if batch != null and batch.mesh != null and batch.instance_count > 0 else 0
			if surfaces == 0:
				continue
			if _in_frustum(planes, record[1], record[2]):
				total += surfaces
			if shadows and node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				total += surfaces
	return total


static func _in_frustum(planes: Array[Plane], center: Vector3, half: Vector3) -> bool:
	for plane: Plane in planes:
		var radius := half.dot(plane.normal.abs())
		if plane.distance_to(center) > radius:
			return false
	return true


## Le plan attend ses lots assemblés.
func map_pending() -> bool:
	return tier == MAP and not map_ready and not suspended


func tier_name() -> String:
	return TIER_NAMES[_last_tier if _last_tier >= 0 else tier]
