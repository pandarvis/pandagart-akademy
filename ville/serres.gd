extends Node3D
## Verrières maraîchères et végétation de la Serre lunaire. Le temps vient de la cité.
const Plan = preload("res://ville/plan.gd")
const Plots = preload("res://ville/parcelles.gd")
const LEAVES = preload("res://ville/feuillage_serre.gdshader")
const GLASS = preload("res://ville/verriere.gdshader")
const MIST = preload("res://ville/buee.gdshader")
const FARM_CENTERS := [Vector2(-19.30,-22.90), Vector2(-13.26,-22.90), Vector2(-2.95,-26.01)]
const COLORS := ["#688953", "#95ad70", "#719661", "#b3b974", "#5a825b", "#86a66e"]

class Greenhouse:
	var root := Node3D.new()
	var foliage := ShaderMaterial.new()
	var glass := ShaderMaterial.new()
	var mist := ShaderMaterial.new()
	var condensation: MeshInstance3D
	var panes: MeshInstance3D
	var lunar := false
	var working := true
	var last_stamp := -1.0

var stations: Array[Greenhouse] = []
var visible_stations := 0
var farm_structure: ArrayMesh
var farm_panes: ArrayMesh
var lunar_foliage: ArrayMesh
var lunar_panes: ArrayMesh
var mist_quad := QuadMesh.new()
var box_arrays := BoxMesh.new().get_mesh_arrays()
var farm_present := false
var lunar_level := -1

func configure(rank: int, levels: Dictionary, producing: Dictionary) -> void:
	var has_farms := rank >= 4
	var level := maxi(0, int(levels.get("serre",0))) if rank >= 1 else 0
	if lunar_level != level or farm_present != has_farms:
		for site in stations:
			site.root.free()
		stations.clear()
		visible_stations = 0
		lunar_level = level
		farm_present = has_farms
		if farm_present:
			if not farm_structure:
				farm_structure = _structure()
				farm_panes = _glazing(false)
			for i in FARM_CENTERS.size():
				var p: Vector2 = FARM_CENTERS[i]
				var pose := Transform3D(Basis.IDENTITY, Vector3(p.x,0,p.y))
				if i == 2:
					pose.basis = Basis(Vector3.UP,PI * .5).scaled_local(Vector3(.97,.93,1.14))
				_add_greenhouse(pose,false)
		if level > 0:
			if not lunar_foliage:
				lunar_foliage = _lunar_plants()
				lunar_panes = _glazing(true)
			var yaw := deg_to_rad(float(Plan.SITES.serre[2]))
			var plot := Transform3D(Basis(Vector3.UP,yaw),Plan.location("serre"))
			var model := plot.translated_local(Vector3(0,.049,-.04)).scaled_local(Plots.model_scale(level))
			_add_greenhouse(model,true)
	for site in stations:
		if site.lunar:
			site.working = producing.get("serre",true)

func _add_greenhouse(pose: Transform3D, lunar: bool) -> void:
	var site := Greenhouse.new()
	site.root.transform = pose
	site.root.name = "SerreLunaire" if lunar else "VerriereAgricole%d" % (stations.size()+1)
	site.root.visible = false
	site.lunar = lunar
	add_child(site.root)
	site.foliage.shader = LEAVES
	site.glass.shader = GLASS
	site.mist.shader = MIST
	site.mist.render_priority = 1
	_draw(site.root, lunar_foliage if lunar else farm_structure, site.foliage)
	site.panes = _draw(site.root, lunar_panes if lunar else farm_panes, site.glass)
	site.condensation = _draw(site.root,mist_quad,site.mist)
	site.condensation.position = Vector3(0,1.89,.32) if lunar else Vector3(0,1.78,-.17)
	site.condensation.scale = Vector3(1.15,.88,1.0)
	site.condensation.extra_cull_margin = 1.0
	stations.append(site)

func _draw(root: Node3D, mesh: Mesh, material: ShaderMaterial) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_to_group("mobile_city")
	root.add_child(node)
	return node

func sample(t: float, camera: Camera3D, width: float, active: bool) -> void:
	var view := camera.global_transform
	var height := camera.size
	var rate := 8 if width > 22.0 else 24
	var tick := floori(t*rate) if active else -1
	visible_stations = 0
	for site in stations:
		var offset := site.root.position + Vector3.UP - view.origin
		var depth := -offset.dot(view.basis.z)
		var radius := 2.45
		var show := absf(offset.dot(view.basis.x)) <= width*.5 + radius
		show = show and absf(offset.dot(view.basis.y)) <= height*.5 + radius
		show = show and depth + radius >= camera.near and depth - radius <= camera.far
		site.root.visible = show
		if not show: continue
		visible_stations += 1
		# Les reflets de l'animation métier couvrent déjà la nef à cette distance.
		site.panes.visible = not site.lunar or width > 19.0
		var local_tick := tick if site.working else -1
		var stamp := 0.0 if local_tick < 0 else float(local_tick)/rate
		site.condensation.visible = local_tick >= 0
		if site.last_stamp == stamp: continue
		site.last_stamp = stamp
		site.foliage.set_shader_parameter("clock",stamp)
		site.glass.set_shader_parameter("clock",stamp)
		site.mist.set_shader_parameter("clock",stamp)

func _surface() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool

func _box(tool: SurfaceTool, at: Vector3, size: Vector3, tint: String, tilt := 0.0) -> void:
	var basis := Basis(Vector3.BACK,tilt)
	var points: PackedVector3Array = box_arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = box_arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = box_arrays[Mesh.ARRAY_INDEX]
	for k in indices:
		tool.set_normal(basis*normals[k])
		tool.set_color(Color(tint))
		tool.set_uv(Vector2.ZERO)
		tool.add_vertex(at + basis*(size*points[k]))

func _triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color,
		phase: float, weights: Vector3) -> void:
	var normal := (c-a).cross(b-a).normalized()
	var points := [a,b,c]
	for i in 3:
		tool.set_normal(normal)
		tool.set_color(tint)
		tool.set_uv(Vector2(phase,weights[i]))
		tool.add_vertex(points[i])

func _plant(tool: SurfaceTool, base: Vector3, size: float, phase: float) -> void:
	# La nervure centrale forme un pli lumineux, les pointes retombent autour du cœur.
	for j in 6:
		var angle := phase*TAU + j*2.40
		var direction := Vector3(cos(angle),0,sin(angle))
		var side := Vector3(-direction.z,0,direction.x)
		var shoulder := base + (direction*.14 + Vector3.UP*.27)*size
		var edge := side*.080*size
		var rib := shoulder + Vector3.UP*.054*size
		var tip := base + (direction*(.28 + .03*(j%3)) + Vector3.UP*(.33 + .14*(j%2)))*size
		var tint := Color(COLORS[(j+floori(phase*6))%COLORS.size()])
		_triangle(tool,base,shoulder-edge,rib,tint,phase,Vector3(0,.42,.49))
		_triangle(tool,rib,shoulder-edge,tip,tint,phase,Vector3(.49,.42,1))
		tint = tint.lightened(.11)
		_triangle(tool,base,rib,shoulder+edge,tint,phase,Vector3(0,.49,.42))
		_triangle(tool,rib,tip,shoulder+edge,tint,phase,Vector3(.49,1,.42))

func _lunar_plants() -> ArrayMesh:
	var tool := _surface()
	for side: float in [-1,1]:
		_plant(tool,Vector3(side*.85,.66,-side*.37),1.04,.45 + side*.32)
		_plant(tool,Vector3(-side*.57,.49,side*.853),.64,.42 + side*.13)
	tool.index()
	return tool.commit()

func _structure() -> ArrayMesh:
	var tool := _surface()
	_box(tool,Vector3(0,.045,0),Vector3(1.56,.19,2.28),"#a59a80")
	_box(tool,Vector3(0,.15,0),Vector3(1.50,.075,2.20),"#79765e")
	for side: float in [-1,1]:
		_box(tool,Vector3(side*.39,.22,0),Vector3(.53,.13,1.98),"#816b54")
		for i in 4:
			_plant(tool,Vector3(side*.39,.29,(i-1.5)*.49),1.28,.52+side*.12+i*.094)
	# Vitrage à deux pans et châssis de bois sur un soubassement de pierre.
	for i in 4:
		var z := (i-1.5)*.72
		for side: float in [-1,1]:
			_box(tool,Vector3(side*.735,.55,z),Vector3(.053,.84,.060),"#788577")
			_box(tool,Vector3(side*.3675,1.175,z),Vector3(.864,.056,.063),"#a9b5a2",side*-.527)
	for side: float in [-1,1]:
		_box(tool,Vector3(side*.735,.961,0),Vector3(.070,.069,2.24),"#9ca99a")
		_box(tool,Vector3(0,.961,side*1.08),Vector3(1.49,.066,.059),"#969e87")
		_box(tool,Vector3(side*.228,.51,1.087),Vector3(.055,.75,.062),"#8f937b")
	_box(tool,Vector3(0,1.396,0),Vector3(.093,.066,2.24),"#bcc3aa")
	_box(tool,Vector3(0,1.425,-.17),Vector3(.18,.062,.36),"#798a7e")
	tool.index()
	return tool.commit()

func _pane(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var normal := (c-a).cross(b-a).normalized()
	for p: Vector3 in [a,b,c,a,c,d]:
		tool.set_color(Color.WHITE)
		tool.set_normal(normal)
		tool.set_uv(Vector2(p.z,p.x+p.y))
		tool.add_vertex(p)

func _glazing(lunar: bool) -> ArrayMesh:
	var tool := _surface()
	for side: float in [-1,1]:
		if lunar:
			var a := PI * (3.5 if side>0 else 6.5)/10.0
			var center := Vector3(.84*cos(a),.69+.84*sin(a),0)
			var tangent := Vector3(-sin(a),cos(a),0)*.095
			for bay: float in [-.355,.355]:
				var p := center + Vector3.BACK*bay
				_pane(tool,p-tangent-Vector3.BACK*.29,p+tangent-Vector3.BACK*.29,
					p+tangent+Vector3.BACK*.29,p-tangent+Vector3.BACK*.29)
			continue
		var eave := Vector3(side*.735,.962,0)
		var ridge := Vector3(0,1.391,0)
		var sill := Vector3(side*.735,.16,0)
		var half := Vector3.BACK*1.08
		_pane(tool,eave-half,eave+half,ridge+half,ridge-half)
		_pane(tool,sill-half,sill+half,eave+half,eave-half)
	for end: float in [-1,1]:
		if lunar: break
		var z := 1.08*end
		_pane(tool,Vector3(-.735,.16,z),Vector3(.735,.16,z),Vector3(.735,.962,z),Vector3(-.735,.962,z))
		_triangle(tool,Vector3(-.735,.962,z),Vector3(0,1.391,z),Vector3(.735,.962,z),
			Color.WHITE,0,Vector3.ZERO)
	tool.index()
	return tool.commit()
