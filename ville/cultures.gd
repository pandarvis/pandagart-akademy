extends Node3D
## Huit plantations issues du même parcellaire que les billons statiques des faubourgs.
const Model = preload("res://ville/atelier_modele.gd")
const Batch = preload("res://ville/assemblage.gd")
const Wind = preload("res://ville/cultures.gdshader")
enum Crop { WHEAT, CABBAGE, SUNFLOWER, LAVENDER }
const MILL := Vector2(-15.80,-22.72)
# Centre X/Z, largeur/profondeur, espèce, rangs transversaux, avance dans la saison.
const PLOTS := [
	[Vector2(-17.29,-28.49),Vector2(4.92,4.73),Crop.WHEAT,false,0.34],
	[Vector2(-10.65,-28.87),Vector2(4.36,5.27),Crop.CABBAGE,true,0.91],
	[Vector2(-4.40,-29.79),Vector2(4.78,5.17),Crop.WHEAT,false,0.70],
	[Vector2(0.08,-28.58),Vector2(2.65,7.19),Crop.LAVENDER,false,0.49],
	[Vector2(-17.48,-18.54),Vector2(5.10,5.13),Crop.SUNFLOWER,true,0.23],
	[Vector2(-11.64,-18.72),Vector2(4.95,4.67),Crop.LAVENDER,false,0.31],
	[Vector2(-2.36,-22.47),Vector2(5.14,4.78),Crop.WHEAT,true,0.36],
	[Vector2(-9.38,-33.95),Vector2(4.19,1.92),Crop.SUNFLOWER,false,0.20]
]
const WOOD := "#755744"
const STRAW := "#dfb674"
var plots: Array[MultiMesh] = []
var detailed: Array[ArrayMesh] = []
var distant: Array[ArrayMesh] = []
var leaves := ShaderMaterial.new()
var rotor: Node3D
var farmers: Array[Node3D] = []
var torsos: Array[Node3D] = []
var enabled := false
var overview := false
var last_time := -1.0
var frozen_time := -1.0
var last_view := Transform3D()
var last_frame := Vector2(-1,-1)

static func row_count(across: float) -> int:
	return maxi(2,floori(across / .57))

func configure(rank: int) -> void:
	if (rank>=4)!=enabled: frozen_time=-1.0
	enabled = rank >= 4
	visible = enabled
	last_frame = Vector2(-1,-1)
	if not enabled or not plots.is_empty(): return
	leaves.shader = Wind
	for crop in 4:
		detailed.append(_plant(crop,false))
		distant.append(_plant(crop,true))
	for i in PLOTS.size():
		_sow(i)
	var model := Model.new()
	var batch := Batch.new()
	_mill(model,batch)
	_farmer(model,batch,Vector3(-19.40,.07,-28.1),-.11,"#ab6752")
	_farmer(model,batch,Vector3(-9.53,.07,-18.75),.18,"#62828b")
	model.free()

func _sow(index: int) -> void:
	var spec: Array = PLOTS[index]
	var center: Vector2 = spec[0]
	var size: Vector2 = spec[1]
	var crop: int = spec[2]
	var turn: bool = spec[3]
	var width := size.y if turn else size.x
	var depth := size.x if turn else size.y
	var rows := row_count(width)
	var count := maxi(2,floori((depth-.18) / (.63 if crop==Crop.SUNFLOWER else .47)))
	var pool := MultiMesh.new()
	pool.transform_format = MultiMesh.TRANSFORM_3D
	pool.use_custom_data = true
	pool.mesh = detailed[crop]
	pool.instance_count = rows*count
	var rng := RandomNumberGenerator.new()
	rng.seed = 4721+index
	for row in rows:
		var x := (row+.5)*width/rows-width*.5
		for i in count:
			var z := (i+.5)*(depth-.31)/count-(depth-.31)*.5
			var at := Vector3(x+rng.randf_range(-.037,.037),.15,z+rng.randf_range(-.048,.048))
			var yaw := rng.randf_range(-.42,.42)
			var basis := Basis(Vector3.UP,yaw).scaled(Vector3.ONE*rng.randf_range(.89,1.08))
			var k := row*count+i
			pool.set_instance_transform(k,Transform3D(basis,at))
			pool.set_instance_custom_data(k,Color(crop/3.0,spec[4],(row+.5)/rows,rng.randf()))
	var draw := MultiMeshInstance3D.new()
	draw.name = "Plantation_%d"%index
	draw.multimesh = pool
	draw.material_override = leaves
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	draw.extra_cull_margin = .42
	draw.position = Vector3(center.x,0,center.y)
	draw.rotation.y = PI*.5 if turn else 0.0
	draw.add_to_group("mobile_city")
	add_child(draw)
	plots.append(pool)

# UV.x repère le tissu végétal (tige, limbe, fleur). UV.y nuance les faces du pli.
func _face(s: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,pigment: float,shade: float=1.0) -> void:
	var normal := (c-a).cross(b-a).normalized()
	for v: Vector3 in [a,b,c]:
		s.set_normal(normal)
		s.set_uv(Vector2(pigment,shade))
		s.add_vertex(v)

func _leaf(s: SurfaceTool,base: Vector3,tip: Vector3,side: Vector3,lift: float,pigment: float) -> void:
	var mid := base.lerp(tip,.53) + Vector3.UP*lift
	var ridge := mid+Vector3.UP*(.023+side.length()*.18)
	_face(s,base,mid+side,ridge,pigment,.92)
	_face(s,ridge,mid+side,tip,pigment,.96)
	_face(s,tip,mid-side,ridge,pigment,1.07)
	_face(s,ridge,mid-side,base,pigment,1.01)

func _bud(s: SurfaceTool,base: Vector3,top: Vector3,radius: float,pigment: float) -> void:
	var mid := base.lerp(top,.49)
	for i in 4:
		var a := mid+Vector3(cos(i*PI*.5),0,sin(i*PI*.5))*radius
		var b := mid+Vector3(cos((i+1)*PI*.5),0,sin((i+1)*PI*.5))*radius
		_face(s,base,b,a,pigment,.85+i*.045)
		_face(s,top,a,b,pigment,.97+i*.025)

# Feuillage à six pans. Le couvert continu laisse lire le sillon à plusieurs dizaines d'unités.
func _canopy(s: SurfaceTool,width: float,depth: float,height: float,top_color: float) -> void:
	var ridge := Vector3(.033,height,-depth*.38)
	var end := Vector3(-.028,height*.94,depth*.48)
	for side: float in [-1,1]:
		var front := Vector3(side*width,height*.60,-depth*.79)
		var flank := Vector3(side*width*1.04,height*.70,depth*.44)
		var foot := Vector3(side*width*.58,0,-depth*.55)
		_face(s,front,flank,ridge,top_color,.96+side*.05)
		_face(s,ridge,flank,end,top_color,.96+side*.06)
		_face(s,foot,flank,front,top_color*.55,.84)
		_face(s,foot,Vector3(side*width*.58,0,depth*.57),flank,top_color*.55,.90)
		_face(s,ridge,Vector3(0,height*.44,-depth),front,top_color,.93)
		_face(s,end,flank,Vector3(0,height*.46,depth),top_color,.98)

func _plant(crop: int,coarse: bool) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	match crop:
		Crop.WHEAT,Crop.LAVENDER:
			var wheat := crop==Crop.WHEAT
			_canopy(s,.219,.31,.52 if wheat else .33,.55 if wheat else .69)
			if coarse:
				# Deux éventails pleins maintiennent une ligne lisible à la largeur du plan.
				var y := .78 if wheat else .56
				for k in 2:
					var dir := Vector3.RIGHT if k==0 else Vector3.BACK
					var a := -dir*.235+Vector3.UP*y*.65
					var b := dir*.235+Vector3.UP*y*.65
					_face(s,Vector3.ZERO,a,b,.30,.90)
					_face(s,a,Vector3.UP*y,b,.96,1.0)
			else:
				for k in 3:
					var dir := Vector3(cos(k*2.39),0,sin(k*2.39))
					var base := dir*.053
					var ear := dir*(.12+k*.025)+Vector3.UP*((.48+k*.068) if wheat else (.33+k*.045))
					_leaf(s,base,ear,dir.cross(Vector3.UP)*.018,0,.16)
					_leaf(s,base+Vector3.UP*.075,dir*.285+Vector3.UP*(.39+k*.03),dir.cross(Vector3.UP)*.069,.07,.36)
					var tip := ear+Vector3.UP*(.24 if wheat else .19)+dir*.035
					_bud(s,ear,tip,.084 if wheat else .082,.97)
					if wheat:
						# Barbes dépassant les deux rangées de grains.
						var axis := dir.cross(Vector3.UP)
						for side: float in [-1,1]:
							_face(s,ear.lerp(tip,.40),ear.lerp(tip,.65)+axis*side*.043,tip+axis*side*.085,.99)
		Crop.CABBAGE:
			var segments := 4 if coarse else 7
			for k in segments:
				var dir := Vector3(cos(k*TAU/segments),0,sin(k*TAU/segments))
				_leaf(s,Vector3.UP*.10,dir*.276+Vector3.UP*.18,dir.cross(Vector3.UP)*.145,.15,.46+k*.034)
			_bud(s,Vector3.UP*.12,Vector3.UP*.41,.186,.98)
		Crop.SUNFLOWER:
			_canopy(s,.177,.344,.385,.38)
			var top := Vector3(.045,.83,0)
			_leaf(s,Vector3.ZERO,top,Vector3.RIGHT*.038,0,.18)
			_leaf(s,Vector3.UP*.23,Vector3(-.29,.50,.03),Vector3.BACK*.13,.09,.38)
			var up := Vector3(0,.68,-.73)
			var normal := Vector3(0,.73,.68)
			var seg := 6 if coarse else 9
			for i in seg:
				var a := Vector3.RIGHT*cos(i*TAU/seg)+up*sin(i*TAU/seg)
				var b := Vector3.RIGHT*cos((i+1)*TAU/seg)+up*sin((i+1)*TAU/seg)
				_face(s,top+normal*.026,top+a*.091,top+b*.091,1.0)
				var petal := top+(a+b).normalized()*.247
				_face(s,top+a*.091,top+a*.186,petal,.72)
				_face(s,top+a*.091,petal,top+b*.091,.77)
				_face(s,top+b*.091,petal,top+b*.186,.79)
	s.index()
	return s.commit()

func _bake(batch: Batch,part: Node3D) -> void:
	batch.combine(part)
	var draw := part.get_child(0) as MeshInstance3D
	draw.add_to_group("mobile_city")
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _mill(m: Model,batch: Batch) -> void:
	var frame := Node3D.new()
	frame.position = Vector3(MILL.x,0,MILL.y)
	frame.rotation.y = deg_to_rad(29)
	add_child(frame)
	rotor = Node3D.new()
	rotor.name = "Voiles"
	frame.add_child(rotor)
	rotor.position = Vector3(0,2.75,.97)
	for i in 4:
		var arm := Node3D.new()
		arm.rotation.z = PI*.5*i
		rotor.add_child(arm)
		m._box(arm,Vector3(0,1.03,0),Vector3(.105,2.16,.11),WOOD)
		m._box(arm,Vector3(.47,1.44,.012),Vector3(.045,1.28,.055),"#9c7851")
		for j in 6:
			var y := .83+j*.246
			m._box(arm,Vector3(.22,y,.038),Vector3(.54,.048,.065),"#967449")
			if j < 5:
				var width := .36 if j==0 else .44
				var sail := m._box(arm,Vector3(width*.54,y+.123,.012),Vector3(width,.211,.045),"#f3ddb0" if j%2==0 else "#e2c795")
				sail.rotation.y=-.12
	m._cylinder(rotor,Vector3(0,0,.06),.20,.20,.27,"#a3784b",10).rotation.x=PI*.5
	m._cylinder(rotor,Vector3(0,0,.20),.084,.11,.08,"#715b4a",8).rotation.x=PI*.5
	_bake(batch,rotor)

func _farmer(m: Model,batch: Batch,origin: Vector3,yaw: float,coat: String) -> void:
	var feet := Node3D.new()
	feet.name = "Cultivateur_%d"%farmers.size()
	feet.position = origin
	feet.rotation.y = yaw
	feet.set_meta(&"centre",origin)
	add_child(feet)
	for side: float in [-1,1]:
		m._box(feet,Vector3(side*.10,.19,side*.075),Vector3(.105,.32,.13),"#5d5753")
		m._box(feet,Vector3(side*.10,.073,.035+side*.075),Vector3(.14,.11,.21),WOOD)
	_bake(batch,feet)
	var torso := Node3D.new()
	torso.position.y = .32
	feet.add_child(torso)
	m._cylinder(torso,Vector3.UP*.16,.16,.20,.33,coat,7)
	m._solid(torso,Vector3(0,.48,.012),Vector3(.235,.25,.23),"#c79570",7)
	m._cylinder(torso,Vector3.UP*.59,.25,.29,.045,STRAW,9)
	m._cylinder(torso,Vector3.UP*.655,.12,.166,.14,"#d4a15f",8)
	m._cylinder(torso,Vector3.UP*.62,.155,.163,.035,coat,8)
	m._box(torso,Vector3(0,.20,.143),Vector3(.20,.25,.035),"#dec6a2")
	for side: float in [-1,1]:
		var y := .25+side*.044
		m._box(torso,Vector3(side*.159,y,.093),Vector3(.107,.21,.115),coat).rotation.x=-.59
		m._solid(torso,Vector3(side*.16,y-.068,.164),Vector3(.087,.093,.092),"#ba8866",6)
	var handle := m._box(torso,Vector3(.09,.05,.22),Vector3(.047,.89,.052),WOOD)
	handle.rotation.z = -.51
	m._box(torso,Vector3(-.13,-.31,.24),Vector3(.20,.055,.16),"#748084")
	_bake(batch,torso)
	farmers.append(feet)
	torsos.append(torso)

func sample(t: float,camera: Camera3D,width: float,active: bool) -> void:
	if not enabled or camera==null: return
	var map := width>=22.0
	var hz := 6.0 if map else 24.0
	if active or frozen_time<0: frozen_time=floorf(t*hz)/hz
	var clock_time := frozen_time
	var view := camera.global_transform
	var frame := Vector2(width,camera.size)
	if clock_time==last_time and view==last_view and frame==last_frame: return
	last_view=view
	last_frame=frame
	var offset := Vector3(-9.35,1.8,-25.1)-view.origin
	var half_size := Vector3(11.9,3.8,11.0)
	visible=absf(offset.dot(view.basis.x))<=width*.5+half_size.dot(view.basis.x.abs()) and absf(offset.dot(view.basis.y))<=camera.size*.5+half_size.dot(view.basis.y.abs())
	if not visible:
		last_time=clock_time
		return
	if map!=overview:
		overview=map
		for i in plots.size():
			plots[i].mesh=distant[PLOTS[i][2]] if map else detailed[PLOTS[i][2]]
	last_time=clock_time
	leaves.set_shader_parameter(&"clock",clock_time)
	rotor.rotation.z=.51+clock_time*.62
	for i in farmers.size():
		var beat := clock_time*.73+i*2.2
		var at: Vector3 = farmers[i].get_meta(&"centre")
		farmers[i].position = at+Vector3.BACK*sin(beat*.41)*1.13
		farmers[i].rotation.y = .78*sin(beat*.41+PI*.5)+(-.68 if i==0 else .78)
		torsos[i].rotation.x = .33+.31*sin(beat*2.4)

