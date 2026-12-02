extends RefCounted
## Une surface à couleurs de sommet par bâtiment ou secteur. Les chaussées gardent leur shader.
const SECTOR_SIZE := 10.0
const MAP_MESH := &"mesh_carte"
const MAP_HIDE := &"masque_carte"
var finish := ShaderMaterial.new()

func _init() -> void:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
		render_mode specular_disabled;
		void fragment() {
			ALBEDO = COLOR.rgb;
			ROUGHNESS = 1.0;
			EMISSION = COLOR.rgb * COLOR.a * 0.64;
		}"""
	finish.shader = shader

func _leaves(node: Node3D, pose: Transform3D, list: Array) -> void:
	if node is MeshInstance3D and node.mesh:
		list.append([node,pose])
	for child: Node3D in node.get_children():
		_leaves(child,pose*child.transform,list)

func _contents(root: Node3D) -> Array:
	var result := []
	for child: Node3D in root.get_children():
		_leaves(child,child.transform,result)
	return result

func _remove_sources(root: Node3D) -> void:
	for child in root.get_children(): child.free()

func combine(root: Node3D, lod := false) -> void:
	var parts := _contents(root)
	if parts.is_empty(): return
	var instance := _model(parts,lod)
	_remove_sources(root)
	root.add_child(instance)

func sectors(root: Node3D, use_original_material := false) -> void:
	var groups := {}
	for record: Array in _contents(root):
		var part: MeshInstance3D = record[0]
		var pose: Transform3D = record[1]
		var mid := pose * part.mesh.get_aabb().get_center()
		var cell := Vector2i(floori(mid.x/SECTOR_SIZE),floori(mid.z/SECTOR_SIZE))
		if not groups.has(cell): groups[cell]=[]
		groups[cell].append(record)
	var instances: Array[MeshInstance3D]=[]
	for cell: Vector2i in groups:
		var list: Array=groups[cell]
		var instance := _paving(list) if use_original_material else _model(list,true)
		instance.name="Secteur_%d_%d"%[cell.x,cell.y]
		instances.append(instance)
	_remove_sources(root)
	for instance in instances: root.add_child(instance)

func _paving(parts: Array) -> MeshInstance3D:
	var materials := {}
	for record: Array in parts:
		var part: MeshInstance3D=record[0]
		for s in part.mesh.get_surface_count():
			var material:=part.get_active_material(s)
			if not materials.has(material):
				var builder:=SurfaceTool.new()
				builder.begin(Mesh.PRIMITIVE_TRIANGLES)
				builder.set_material(material)
				materials[material]=builder
			var tool: SurfaceTool=materials[material]
			tool.append_from(part.mesh,s,record[1])
	var mesh:=ArrayMesh.new()
	for tool: SurfaceTool in materials.values(): tool.commit(mesh)
	var instance:=MeshInstance3D.new()
	instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.mesh=mesh
	return instance

func _model(parts: Array, lod: bool) -> MeshInstance3D:
	var instance:=MeshInstance3D.new()
	instance.material_override=finish
	instance.mesh=_colored(parts)
	if lod:
		var masses: Array=[]
		for record: Array in parts:
			var part: MeshInstance3D=record[0]
			var pose: Transform3D=record[1]
			var bounds := pose * part.mesh.get_aabb()
			var dims:=bounds.size
			var middle:=dims.x+dims.y+dims.z-dims[dims.max_axis_index()]-dims[dims.min_axis_index()]
			# À 430 pt pour 26 unités, 0,14 unité couvre environ deux pixels.
			if middle>=.14 and dims[dims.max_axis_index()]>=.32: masses.append(record)
		if masses.is_empty(): instance.set_meta(MAP_HIDE,true)
		elif masses.size()!=parts.size(): instance.set_meta(MAP_MESH,_colored(masses))
	return instance

func _colored(parts: Array) -> ArrayMesh:
	var out:=SurfaceTool.new()
	out.begin(Mesh.PRIMITIVE_TRIANGLES)
	for record: Array in parts:
		var node: MeshInstance3D=record[0]
		var pose: Transform3D=record[1]
		var mesh:=node.mesh
		var basis:=pose.basis.inverse().transposed()
		for s in mesh.get_surface_count():
			var mat: StandardMaterial3D=node.get_active_material(s)
			var color:=mat.albedo_color
			color.a=float(mat.emission_enabled)
			var arrays:=mesh.surface_get_arrays(s)
			var positions: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
			var indices: Variant=arrays[Mesh.ARRAY_INDEX]
			var count: int=positions.size() if indices==null else indices.size()
			for i in count:
				var k: int=i if indices==null else indices[i]
				out.set_color(color)
				out.set_normal((basis*normals[k]).normalized())
				out.add_vertex(pose*positions[k])
	out.index()
	return out.commit()
