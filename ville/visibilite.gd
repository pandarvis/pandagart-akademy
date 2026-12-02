extends RefCounted
## Projection des AABB dans les trois axes de la caméra orthographique.
const Batch = preload("res://ville/assemblage.gd")
const MAP_IN := 26.0
const MAP_OUT := 22.0
const MAP_CELL := 32.0
var street_entries: Array = []
var map_entries: Array = []
var common_entries: Array = []
var overview := false
var medium := false
var visible_count := 0
var culled_count := 0
var map_root := Node3D.new()
var dirty := true
var fresh_index := true
var housing_band := 0
const MIN_BAND := &"tranche_logement"

func _entry(node: MeshInstance3D) -> Array:
	var bounds:=node.global_transform*node.mesh.get_aabb()
	return [node,bounds.get_center(),bounds.size*.5,node.get_meta(&"modele_complet",node.mesh),node.cast_shadow,int(node.get_meta(MIN_BAND,0))]

func index_scene(root: Node3D) -> void:
	street_entries.clear()
	common_entries.clear()
	map_entries.clear()
	if not map_root.get_parent(): root.add_child(map_root)
	for child in map_root.get_children(): child.free()
	dirty=true
	fresh_index=true
	for node: MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		if not node.mesh or node.is_in_group("mobile_city"): continue
		if node.has_meta(Batch.MAP_MESH):
			if node.has_meta(&"modele_complet"): node.mesh=node.get_meta(&"modele_complet")
			else: node.set_meta(&"modele_complet",node.mesh)
		if node.has_meta(&"ombres_de_rue"): node.cast_shadow=node.get_meta(&"ombres_de_rue")
		else: node.set_meta(&"ombres_de_rue",node.cast_shadow)
		var record:=_entry(node)
		if node.is_in_group("city_veil") or node.mesh.get_aabb().size.length()>180:
			common_entries.append(record)
		else:
			street_entries.append(record)

func _build_map() -> void:
	# La carte assemble les masses déjà cuites par matériau dans des secteurs plus larges.
	var groups: Dictionary={}
	for entry: Array in street_entries:
		var node: MeshInstance3D=entry[0]
		if node.has_meta(Batch.MAP_HIDE): continue
		var mesh: Mesh=node.get_meta(Batch.MAP_MESH,entry[3])
		var center: Vector3=entry[1]
		var band: int=entry[5]
		# Les maisons de même seuil partagent un lot de carte que le recensement peut afficher en bloc.
		var cell:=Vector3i(0,0,band) if band>0 else Vector3i(floori(center.x/MAP_CELL),floori(center.z/MAP_CELL),0)
		if not groups.has(cell): groups[cell]={}
		var materials: Dictionary=groups[cell]
		for s in mesh.get_surface_count():
			var material:=node.get_active_material(s)
			if not materials.has(material):
				var builder:=SurfaceTool.new()
				builder.begin(Mesh.PRIMITIVE_TRIANGLES)
				builder.set_material(material)
				materials[material]=builder
			var tool: SurfaceTool=materials[material]
			tool.append_from(mesh,s,node.global_transform)
	for cell: Vector3i in groups:
		var mesh:=ArrayMesh.new()
		for tool: SurfaceTool in groups[cell].values(): tool.commit(mesh)
		var chunk:=MeshInstance3D.new()
		chunk.name="Carte_%d_%d_%d"%[cell.x,cell.y,cell.z]
		if cell.z>0: chunk.set_meta(MIN_BAND,cell.z)
		chunk.mesh=mesh
		chunk.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		map_root.add_child(chunk)
		map_entries.append(_entry(chunk))
	dirty=false

func apply(camera: Camera3D, width: float, height: float) -> void:
	var use_map:=width>(MAP_OUT if overview else MAP_IN)
	var use_medium:=not use_map and width>(15.5 if medium else 17.0)
	var switch_tier:=use_map!=overview or use_medium!=medium or fresh_index
	fresh_index=false
	medium=use_medium
	overview=use_map
	if overview and dirty: _build_map()
	if switch_tier:
		map_root.visible=overview
		for record: Array in street_entries:
			var node: MeshInstance3D=record[0]
			if overview: node.visible=false
			else:
				if node.has_meta(Batch.MAP_MESH):
					node.mesh=node.get_meta(Batch.MAP_MESH) if medium else record[3]
				node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if medium and node.name.begins_with("Secteur_") else record[4]
	var axes:=camera.global_transform.basis
	var x_extent:=axes.x.abs()
	var y_extent:=axes.y.abs()
	var z_extent:=axes.z.abs()
	visible_count=0
	culled_count=0
	for entries: Array in [common_entries,map_entries if overview else street_entries]:
		for record: Array in entries:
			var node: MeshInstance3D=record[0]
			var offset: Vector3=record[1]-camera.global_position
			var half_size: Vector3=record[2]
			var depth: float=-offset.dot(axes.z)
			var show: bool=record[5]<=housing_band and absf(offset.dot(axes.x))<=width*.5+half_size.dot(x_extent)
			show=show and absf(offset.dot(axes.y))<=height*.5+half_size.dot(y_extent)
			show=show and not (medium and node.has_meta(Batch.MAP_HIDE))
			show=show and depth+half_size.dot(z_extent)>=camera.near and depth-half_size.dot(z_extent)<=camera.far
			node.visible=show
			if not show: culled_count+=1
			elif node.is_visible_in_tree(): visible_count+=1
