extends RefCounted
## Décor des fronts de rue. Les parcelles interactives restent gérées par Plan et Parcelles.
const Model = preload("res://ville/atelier_modele.gd")
const Batch = preload("res://ville/assemblage.gd")
const HOUSING_BAND := &"tranche_logement"
const WALL := ["#beaf98","#b7b29b","#c2b8a2","#baa397","#b3aba1"]
const SLATE := ["#697177","#82716a","#6d7a76","#76717b","#80736a"]
const BEAM := "#837669"
const WOOD := "#a28461"
const STONE := "#978c7c"
var m: Model
var gable := PrismMesh.new()
var frontages: Array = []
var house_count := 0
var occupied_windows: Array[Transform3D] = []
var band := 0
var district_rank := 1
var lot_number := 0
var housing_root: Node3D
var housing_groups := {}
var windows_by_band: Array[Array] = []
var counts_by_band := PackedInt32Array()

static func housing_band(rank: int, population: int) -> int:
	var last_band: int = [0,3,12,18,24][clampi(rank,1,5)-1]
	return clampi(floori((maxi(0,population)+4)/8.0),0,last_band)

func _next_lot_band() -> int:
	var index := lot_number
	lot_number += 1
	# Les premières familles s'installent autour du marché et des métiers.
	# Les rues des Cultures puis des Hauts se remplissent sur une durée plus longue.
	var first_band: int = [1,1,2,3][district_rank-2]
	var spacing: float = [.85,.65,.60,.59][district_rank-2]
	return first_band + floori(index*spacing)

func _housing_group(x: float,z: float,threshold: int) -> Node3D:
	var key := Vector3i(floori(x/Batch.SECTOR_SIZE),floori(z/Batch.SECTOR_SIZE),threshold)
	if not housing_groups.has(key):
		var group := Node3D.new()
		group.name = "Logements_%d_%d_%d"%[key.x,key.y,threshold]
		housing_root.add_child(group)
		housing_groups[key] = group
	return housing_groups[key]

func bake_housing(batch: Batch) -> void:
	for key: Vector3i in housing_groups:
		var group: Node3D = housing_groups[key]
		batch.combine(group,true)
		var mesh: MeshInstance3D = group.get_child(0)
		mesh.name = "Secteur_logements"
		mesh.set_meta(HOUSING_BAND,key.z)

func set_density(rank: int, population: int) -> void:
	band = housing_band(rank,population)
	house_count = 0
	occupied_windows.clear()
	for threshold in range(1,band+1):
		house_count += counts_by_band[threshold]
		occupied_windows.append_array(windows_by_band[threshold])
	for key: Vector3i in housing_groups:
		var group: Node3D = housing_groups[key]
		group.visible = key.z <= band

func _init(model: Model) -> void:
	m = model
	gable.size = Vector3.ONE

func _at(parent: Node3D,x: float,z: float,yaw:=0.) -> Node3D:
	var part := Node3D.new()
	part.position=Vector3(x,0,z)
	part.rotation.y=deg_to_rad(yaw)
	parent.add_child(part)
	return part

func _roof(root: Node3D,p: Vector3,w: float,d: float,h: float,color: String) -> void:
	# La rive continue et les deux pans d'ardoise donnent leur silhouette aux maisons lointaines.
	var shell := m._mesh(root,p+Vector3.UP*h*.5,gable,color,false)
	shell.scale = Vector3(w,h,d)
	m._box(root,p+Vector3.UP*(h+.016),Vector3(.095,.06,d+.04),color)
	for side: float in [-1,1]:
		m._box(root,p+Vector3(side*w*.495,0,0),Vector3(.07,.09,d+.04),BEAM)

func _window(root: Node3D,x: float,y: float,facade_z: float,shutters: String) -> void:
	m._box(root,Vector3(x,y,facade_z),Vector3(.28,.39,.042),"#66584e")
	m._box(root,Vector3(x,y,facade_z+.026),Vector3(.19,.28,.028),"#c9b99a")
	m._box(root,Vector3(x,y-.22,facade_z+.022),Vector3(.38,.057,.12),"#a89980")
	for side: float in [-1,1]:
		m._box(root,Vector3(x+side*.182,y,facade_z+.016),Vector3(.09,.35,.042),shutters)

func _awning(root: Node3D,w: float,y: float,z: float,color: String) -> void:
	for i in 5:
		var x := (i-2)*w/5.
		var cloth: String = color if i%2==0 else "#bab29c"
		var panel := m._box(root,Vector3(x,y,z),Vector3(w/5.+.008,.052,.60),cloth)
		panel.rotation.x=.22
		m._box(root,Vector3(x,y-.09,z+.28),Vector3(w/5.+.006,.17,.045),cloth)
	for side: float in [-1,1]:
		m._box(root,Vector3(side*w*.48,y*.49,z+.24),Vector3(.042,y*.96,.05),BEAM)

func _house(root: Node3D,x: float,z: float,yaw: float,variant: int,trade:=false) -> void:
	var threshold := 0
	if not trade:
		threshold = _next_lot_band()
		if housing_root:
			root = _housing_group(x,z,threshold)
		elif band<threshold:
			return
		counts_by_band[threshold] += 1
	var local := _at(root,x,z,yaw)
	var wall: String = WALL[posmod(variant,WALL.size())]
	var roof: String = SLATE[posmod(variant*3,SLATE.size())]
	if district_rank==5 and not trade:
		wall = ["#d3baa0","#bbada0","#c5b6a1","#d3c4a8","#c2a098"][posmod(variant,5)]
		roof = ["#856c65","#667784","#98796c","#777483","#617875"][posmod(variant,5)]
	var shutters: String = ["#697c74","#9e6860","#617480"][posmod(variant,3)]
	var w := 1.30+posmod(variant,4)*.10
	var d := 1.28+posmod(variant*3,4)*.09
	var h := .96+posmod(variant,3)*.18
	m._box(local,Vector3.UP*.11,Vector3(w+.10,.22,d+.10),STONE)
	m._box(local,Vector3.UP*(h*.5+.12),Vector3(w,h,d),wall)
	var front := d*.5+.013
	m._box(local,Vector3(.23,.44,front),Vector3(.38,.72,.066),"#68564b")
	m._box(local,Vector3(.23,.095,front+.16),Vector3(.61,.12,.33),"#b9ad97")
	_window(local,-w*.25,h*.56,front,shutters)
	for side: float in [-1,1]:
		m._box(local,Vector3(side*(w*.5-.035),h*.51+.1,front),Vector3(.075,h,.07),BEAM)
	m._box(local,Vector3(0,h+.075,0),Vector3(w+.08,.09,d+.079),BEAM)
	if h>1.28:
		m._box(local,Vector3(0,.94,0),Vector3(w+.07,.08,d+.05),BEAM)
		_window(local,.30,1.10,front,shutters)
	_roof(local,Vector3(0,h+.16,0),w+.23,d+.25,.65,roof)
	# Le pignon d'enduit affleure la sous-face de l'avancée de toiture.
	var gable_end := m._mesh(local,Vector3(0,h+.39,d*.5+.118),gable,wall,false)
	gable_end.scale=Vector3(w-.14,.44,.035)
	m._box(local,Vector3(0,h+.34,d*.5+.14),Vector3(.13,.18,.03),BEAM)
	m._box(local,Vector3(w*.30,h+.53,-d*.25),Vector3(.25,.87,.28),"#a08270")
	m._box(local,Vector3(w*.30,h+1.00,-d*.25),Vector3(.32,.095,.35),"#85695e")
	var rear := _at(local,0,-front,180)
	_window(rear,.21,h*.56,0,shutters)
	if not trade:
		var glass := Vector3(.195,.285,.025)
		windows_by_band[threshold].append(local.transform*Transform3D(Basis.IDENTITY.scaled(glass),
			Vector3(-w*.25,h*.56,front+.044)))
		windows_by_band[threshold].append(local.transform*rear.transform*Transform3D(Basis.IDENTITY.scaled(glass),
			Vector3(.21,h*.56,.044)))
	m._box(rear,Vector3(0,.27,.005),Vector3(w+.035,.073,.065),BEAM)
	m._box(rear,Vector3(-w*.5+.064,h*.51+.1,.008),Vector3(.09,h,.062),BEAM)
	if h>1.28: _window(rear,-.42,1.10,0,shutters)
	var rear_gable := m._mesh(rear,Vector3(0,h+.39,.105),gable,wall,false)
	rear_gable.scale=Vector3(w-.14,.44,.035)
	m._box(rear,Vector3(0,h+.34,.13),Vector3(.14,.18,.035),BEAM)
	for face: float in [-1,1]:
		var flank := _at(local,face*(w*.5+.017),-.08,face*90)
		if face==1:
			_window(flank,0,h*.57,0,shutters)
		else:
			m._box(flank,Vector3(0,h*.63,.004),Vector3(.25,.33,.041),BEAM)
			m._box(flank,Vector3(0,h*.63,.030),Vector3(.16,.23,.022),"#e0c49a")
			m._box(flank,Vector3(0,h*.63-.19,.021),Vector3(.38,.057,.12),"#a89980")
	if posmod(variant,3)==1:
		m._box(rear,Vector3(0,.035,.23),Vector3(w*.87,.13,.48),"#a4997c")
		for i in 3:
			m._solid(rear,Vector3((i-1)*w*.27,.21,.33),Vector3(w*.35,.34,.36),"#6f8569",6)
	elif posmod(variant,3)==2:
		var hood := m._box(rear,Vector3(-.44,.69,.22),Vector3(.58,.066,.49),roof)
		hood.rotation.x=.21
		m._box(rear,Vector3(-.44,.36,.15),Vector3(.43,.58,.30),WOOD)
		m._box(rear,Vector3(-.44,.25,.319),Vector3(.35,.063,.036),BEAM)
	if posmod(variant,9)==1:
		var dormer := _at(local,w*.31,-.14,90)
		dormer.position.y=h+.48
		m._box(dormer,Vector3.UP*.13,Vector3(.40,.27,.34),wall)
		_roof(dormer,Vector3.UP*.27,.53,.46,.24,roof)
		m._box(dormer,Vector3(0,.15,.183),Vector3(.17,.18,.03),BEAM)
	if trade: _awning(local,w*.74,.91,front+.27,shutters)
	elif district_rank==5: _garden(local,rear,front,w,variant,shutters)
	_door_path(local,front)

func _garden(house: Node3D,rear: Node3D,front: float,w: float,variant: int,shutters: String) -> void:
	match posmod(variant,3):
		0:
			# Les draps pendent sur la corde tendue dans la cour, entre deux montants.
			for side: float in [-1,1]:
				m._box(rear,Vector3(side*w*.45,.54,.48),Vector3(.047,1.08,.05),WOOD)
			m._box(rear,Vector3(0,1.04,.48),Vector3(w*.93,.026,.027),"#a78d72")
			m._box(rear,Vector3(-.23,.81,.48),Vector3(.46,.45,.045),"#ead8b9").rotation.x=.09
			m._box(rear,Vector3(.21,.89,.49),Vector3(.27,.29,.045),shutters).rotation.x=.14
		1:
			# Les roses trémières encadrent la porte sans empiéter sur les dalles.
			m._box(house,Vector3(-w*.28,.14,front+.16),Vector3(.60,.23,.27),"#b48b6f")
			for i in 3:
				var stem := Vector3(-w*.28+(i-1)*.18,.34+.06*(i%2),front+.17)
				m._solid(house,stem,Vector3(.21,.35,.16),"#778465",6)
				m._solid(house,stem+Vector3.UP*.15,Vector3(.15,.16,.13),"#c8908a",6)
		2:
			var shade := m._box(house,Vector3(.22,.91,front+.17),Vector3(.66,.09,.43),shutters)
			shade.rotation.x=.22
			for side: float in [-1,1]:
				m._box(house,Vector3(.22+side*.26,.78,front+.13),Vector3(.045,.23,.055),BEAM).rotation.x=.64

# Les dalles partent de la marche réelle et rejoignent la première chaussée devant la porte.
func _door_path(house: Node3D, front: float) -> void:
	var start := house.transform*Vector3(.23,0,front+.27)
	var axis := house.basis*Vector3.BACK
	var along_x := absf(axis.x)>.5
	var cross := start.z if along_x else start.x
	var origin := start.x if along_x else start.z
	var direction := signf(axis.x if along_x else axis.z)
	var distance := INF
	for road: Array in frontages:
		var r: Rect2=road[0]
		var lo := r.position.y if along_x else r.position.x
		var hi := r.end.y if along_x else r.end.x
		if cross<lo or cross>hi: continue
		var a := ((r.position.x if along_x else r.position.y)-origin)*direction
		var b := ((r.end.x if along_x else r.end.y)-origin)*direction
		if maxf(a,b)<0: continue
		distance=minf(distance,maxf(0,minf(a,b)))
	if distance>.015 and distance<4.2:
		m._box(house,Vector3(.23,.054,front+.27+distance*.5),Vector3(.51,.084,distance+.04),"#b9ad97")

func _row(root: Node3D, x: float,z: float,dx: float,dz: float,n: int,yaw: float,seed_value: int,trade:=false) -> void:
	for i in n:
		_house(root,x+i*dx,z+i*dz,yaw,seed_value+i,trade)

func _stall(root: Node3D,x: float,z: float,yaw: float,color: String,wares: String) -> void:
	var t := _at(root,x,z,yaw)
	t.scale=Vector3(.84,.80,.85)
	m._box(t,Vector3(0,.39,.02),Vector3(1.48,.13,.68),"#b69066")
	for side: float in [-1,1]:
		for end: float in [-1,1]:
			m._box(t,Vector3(side*.62,.69,end*.30),Vector3(.075,1.37,.075),BEAM)
		m._box(t,Vector3(side*.64,.22,0),Vector3(.11,.40,.66),WOOD)
	for side: float in [-1,1]:
		m._box(t,Vector3(0,1.46,side*.239),Vector3(1.70,.065,.54),color).rotation.x=side*.37
		m._box(t,Vector3(0,1.31,side*.475),Vector3(1.70,.115,.042),"#c5b69a")
	for i in 3:
		m._box(t,Vector3((i-1)*.43,.50,.1),Vector3(.37,.13,.40),"#9a7354")
		m._solid(t,Vector3((i-1)*.43,.59,.12),Vector3(.31,.18,.33),wares,6)

func _market(root: Node3D) -> void:
	_stall(root,11.02,3.55,87,"#a69080","#b0916e")
	_stall(root,11.06,6.83,91,"#879496","#8d9b7c")
	_stall(root,16.85,3.59,-90,"#939b83","#b19676")
	_stall(root,16.84,6.99,-88,"#ab9b80","#a89398")
	# La croix de halle abrite la cloche sous une flèche de cuivre patiné.
	var bell := _at(root,14,5.25,45)
	bell.scale=Vector3(.9,.85,.9)
	m._cylinder(bell,Vector3.UP*.10,.69,.79,.19,"#bbb09b",8)
	for s: float in [-1,1]:
		for t: float in [-1,1]:
			m._box(bell,Vector3(.33*s,.79,.33*t),Vector3(.10,1.29,.10),BEAM)
	m._box(bell,Vector3.UP*1.41,Vector3(.89,.15,.89),WOOD)
	m._cylinder(bell,Vector3.UP*1.78,.11,.80,.62,"#62847d",4).rotation.y=PI/4
	m._cylinder(bell,Vector3.UP*2.15,.011,.13,.24,"#ceab69",8)
	m._cylinder(bell,Vector3.UP*1.09,.11,.21,.30,"#be9765",8)
	for p: Vector2 in [Vector2(10.98,.37),Vector2(17.39,.37)]:
		_house(root,p.x,p.y,0,int(p.x),true)
	_house(root,19.43,2.25,-90,4,true)
	_house(root,19.55,8.94,180,7,true)
	_house(root,16.77,9.87,180,4,true)
	_row(root,5.09,3.57,2.64,0,2,0,1,true)
	_row(root,5.09,7.19,2.64,0,2,180,4)
	_house(root,-7.77,3.48,0,2)
	_house(root,-9.42,7.15,180,5)

func _rack(root: Node3D,x: float,z: float,rotation: float) -> void:
	var t := _at(root,x,z,rotation)
	for side: float in [-1,1]:
		m._box(t,Vector3(side*.68,.12,0),Vector3(.15,.23,1.02),BEAM)
	for layer in 3:
		for j in 3-layer:
			var log_piece := m._cylinder(t,Vector3(0,.27+layer*.20,(j-(2-layer)*.5)*.24),.135,.135,1.85+((j+layer)%2)*.16,"#9f805b",7)
			log_piece.rotation.z=PI*.5

func _kiln(root: Node3D,x: float,z: float) -> void:
	var k := _at(root,x,z,15)
	k.scale=Vector3(.76,.72,.76)
	m._cylinder(k,Vector3.UP*.22,.91,.98,.44,"#968779",10)
	m._cylinder(k,Vector3.UP*.85,.51,.88,1.07,"#aa9382",10)
	m._cylinder(k,Vector3.UP*1.32,.37,.57,.53,"#9e877b",10)
	m._cylinder(k,Vector3.UP*1.84,.21,.30,.8,"#a28b7e",8)
	for y in [.49,.99,1.51,2.27]:
		var radius := .85 if y<.7 else (.66 if y<1.1 else (.34 if y<1.8 else .25))
		m._cylinder(k,Vector3.UP*y,radius,radius,.089,"#826c63",10)
	m._box(k,Vector3(0,.32,.84),Vector3(.60,.39,.09),"#504c50")
	m._box(k,Vector3(0,.24,.89),Vector3(.37,.17,.042),"#ba8962")

func _crane(root: Node3D,x: float,z: float) -> void:
	var g := _at(root,x,z,16)
	m._box(g,Vector3.UP*.12,Vector3(1.34,.24,1.16),STONE)
	m._box(g,Vector3.UP*1.38,Vector3(.22,2.58,.22),BEAM)
	m._box(g,Vector3(.45,2.54,0),Vector3(1.65,.18,.19),WOOD)
	m._box(g,Vector3(.42,2.09,0),Vector3(1.26,.12,.14),BEAM).rotation.z=.73
	m._cylinder(g,Vector3(.85,2.49,.02),.155,.155,.20,"#6a6057",9).rotation.x=PI*.5
	m._box(g,Vector3(.85,1.85,0),Vector3(.032,1.22,.032),"#d0b38b")
	m._box(g,Vector3(.85,1.05,0),Vector3(.62,.44,.55),WOOD)
	m._box(g,Vector3(.85,1.05,.284),Vector3(.69,.06,.045),BEAM).rotation.z=.49
	m._cylinder(g,Vector3(0,1.05,.18),.35,.35,.14,WOOD,12).rotation.x=PI*.5

func _workshops(root: Node3D) -> void:
	_row(root,-19.7,3.47,2.70,0,3,0,3)
	_house(root,-12.1,7.32,180,0,true)
	_house(root,-19.55,7.32,180,1,true)
	m._box(root,Vector3(-12.97,.003,9.90),Vector3(4.66,.102,2.77),"#a38c75")
	m._box(root,Vector3(-18.91,.003,15.10),Vector3(4.39,.102,2.42),"#ad9577")
	m._box(root,Vector3(-14.11,.003,17.04),Vector3(2.07,.102,4.43),"#9c8b73")
	for i in 3:
		m._box(root,Vector3(-12.6+i*.32,.15,10.96),Vector3(.27,.20,.29),"#bb8d71")
		m._cylinder(root,Vector3(-11.78+i*.23,.17,8.91),.11,.14,.27,"#bc9576",7)
	_kiln(root,-13.54,9.56)
	_kiln(root,-11.41,9.82)
	_crane(root,-18.95,14.96)
	_rack(root,-14.05,15.95,90)
	_rack(root,-14.02,18.55,90)
	_rack(root,-20.4,10.32,8)
	_house(root,-23.99,9.31,90,3)
	_house(root,-17.91,16.65,90,6)
	_house(root,-14.08,7.18,-90,8)
	_row(root,-10.51,14.93,2.8,0,3,180,6)
	_row(root,-8.25,11.10,2.74,0,3,0,0)
	_row(root,2.92,11.18,2.68,0,3,0,4)
	_row(root,2.65,14.94,2.72,0,4,180,2)
	_house(root,12.12,11.37,90,5,true)
	_house(root,16.57,12.12,-90,7,true)
	var wharf := _at(root,-22.0,21.92,0)
	for i in 12:
		m._box(wharf,Vector3(0,.10,(i-5.5)*.26),Vector3(1.34,.18,.247),WOOD)
	for x: float in [-.63,.63]:
		for z: float in [-1.4,0.,1.4]:
			m._cylinder(wharf,Vector3(x,-.11,z),.087,.10,1.23,BEAM,7)
		m._box(wharf,Vector3(x,.41,0),Vector3(.038,.041,2.82),"#c9ac85")

func _field(root: Node3D,x: float,z: float,w: float,d: float,crop: int,turn:=false) -> void:
	var local := _at(root,x,z,90 if turn else 0)
	if turn:
		var old_w := w
		w=d
		d=old_w
	var soil: String = ["#9f865f","#806f59","#9c896b","#817058"][crop]
	m._box(local,Vector3.UP*.002,Vector3(w,.11,d),soil)
	var rows := preload("res://ville/cultures.gd").row_count(w)
	for i in rows:
		var u := (float(i)+.5)*w/rows-w*.5
		var ridge := m._mesh(local,Vector3(u,.095,0),gable,"#ae8e6a",false)
		ridge.scale=Vector3(w/rows*.67,.11,d-.27)
	for s: float in [-1,1]:
		m._box(local,Vector3(s*w*.5,.035,0),Vector3(.12,.12,d+.12),"#ad9b7c")

func _fence(root: Node3D,x: float,z: float,length: float,yaw:=0.) -> void:
	var f := _at(root,x,z,yaw)
	var n := ceili(length/1.26)
	for i in range(n+1):
		m._box(f,Vector3(-length*.5+i*length/n,.27,0),Vector3(.10,.56,.11),BEAM)
	for h: float in [.21,.42]:
		m._box(f,Vector3(0,h,0),Vector3(length,.063,.078),WOOD)

func _orchard(root: Node3D,x: float,z: float,nx: int,nz: int) -> void:
	for i in nx:
		for j in nz:
			var tree := _at(root,x+i*1.52,z+j*1.57,0)
			m._cylinder(tree,Vector3.UP*.49,.067,.095,.99,BEAM,7)
			m._solid(tree,Vector3(-.14,1.10,0),Vector3(.92,.90,.91),"#78926d",7)
			m._solid(tree,Vector3(.23,1.27,-.11),Vector3(.80,.77,.81),"#90a37a",7)
			for k in 3:
				m._solid(tree,Vector3(-.28+k*.18,.99+k*.11,.36),Vector3.ONE*.15,"#c58868",6)

func _windmill(root: Node3D,x: float,z: float) -> void:
	var mill := _at(root,x,z,29)
	m._cylinder(mill,Vector3.UP*.22,.91,.98,.44,STONE,10)
	m._cylinder(mill,Vector3.UP*1.73,.63,.91,2.97,"#dfcdb1",10)
	m._cylinder(mill,Vector3.UP*3.19,.74,.71,.18,BEAM,10)
	m._cylinder(mill,Vector3.UP*3.68,.04,.89,.86,"#557375",10)
	m._cylinder(mill,Vector3.UP*4.16,.025,.095,.24,"#bca065",8)
	m._box(mill,Vector3(0,.52,.79),Vector3(.38,.76,.10),BEAM)
	for y: float in [1.32,2.16]:
		m._box(mill,Vector3(-.69+(y-1.32)*.09,y,.28),Vector3(.13,.32,.23),"#685c53")
	m._cylinder(mill,Vector3(0,2.75,.71),.24,.25,.49,BEAM,10).rotation.x=PI*.5

func _hay(root: Node3D,x: float,z: float) -> void:
	var stack := _at(root,x,z,12)
	m._cylinder(stack,Vector3.UP*.39,.64,.76,.78,"#c39957",11)
	m._cylinder(stack,Vector3.UP*.76,.63,.70,.24,"#d9b469",11)
	m._cylinder(stack,Vector3.UP*1.00,.31,.66,.42,"#dfbb75",11)
	m._cylinder(stack,Vector3.UP*1.32,.07,.35,.30,"#e8c67f",11)
	m._box(stack,Vector3.UP*1.43,Vector3(.085,.45,.085),BEAM)
	for i in 8:
		var theta := TAU*i/8
		var stake := _at(stack,.69*cos(theta),.69*sin(theta),-rad_to_deg(theta))
		m._box(stake,Vector3.UP*.38,Vector3(.027,.58,.044),"#b48c56").rotation.z=-.11

func _scarecrow(root: Node3D,x: float,z: float) -> void:
	var figure := _at(root,x,z,19)
	m._box(figure,Vector3.UP*.94,Vector3(.10,1.88,.11),WOOD)
	m._box(figure,Vector3.UP*1.22,Vector3(1.33,.09,.09),WOOD).rotation.z=.09
	m._cylinder(figure,Vector3.UP*1.05,.16,.29,.45,"#607d83",7)
	for side: float in [-1,1]:
		var sleeve := m._box(figure,Vector3(side*.31,1.23+side*.03,0),Vector3(.44,.19,.20),"#728b8a")
		sleeve.rotation.z=side*-.12+.09
	m._solid(figure,Vector3.UP*1.50,Vector3(.34,.36,.33),"#bd925d",7)
	m._cylinder(figure,Vector3.UP*1.67,.33,.41,.075,"#d9b571",9).rotation.z=.10
	m._cylinder(figure,Vector3.UP*1.78,.11,.21,.23,"#d2a35f",8).rotation.z=.10
	m._cylinder(figure,Vector3.UP*1.36,.16,.22,.11,"#ba6350",7)
	m._box(figure,Vector3(.14,1.18,.18),Vector3(.12,.34,.06),"#c66d55").rotation.z=.32

func _berry_hedge(root: Node3D,x: float,z: float) -> void:
	for i in 4:
		var bush := _at(root,x+i*.42,z,29*i)
		m._solid(bush,Vector3.UP*.36,Vector3(.66,.65,.58),"#677e5c",7)
		for p: Vector3 in [Vector3(.15,.55,.09),Vector3(-.17,.40,.19),Vector3(.12,.38,-.22)]:
			m._solid(bush,p,Vector3(.13,.14,.12),"#ae5860",6)

func _farms(root: Node3D) -> void:
	const Crops = preload("res://ville/cultures.gd")
	_windmill(root,Crops.MILL.x,Crops.MILL.y)
	for plot: Array in Crops.PLOTS:
		_field(root,plot[0].x,plot[0].y,plot[1].x,plot[1].y,plot[2],plot[3])
	_scarecrow(root,-16.80,-27.03)
	_berry_hedge(root,-17.99,-32.40)
	_orchard(root,-19.05,-33.93,2,1)
	_orchard(root,-4.25,-33.9,4,2)
	_orchard(root,-11.84,-14.5,3,2)
	_fence(root,-17.43,-25.90,4.51)
	_fence(root,-11.1,-25.9,3.98)
	_fence(root,-7.42,-20.3,5.45,90)
	_fence(root,-19.64,-18.6,4.75,90)
	_house(root,-8.13,-23.25,180,4)
	_house(root,-8.09,-11.84,90,7)
	_house(root,-13.21,-33.95,0,6)
	_house(root,-15.24,-33.97,0,8)
	_hay(root,-17.31,-23.62)
	_hay(root,-10.80,-31.85)
	_house(root,-4.14,-11.53,-90,3)
	_row(root,-2.49,-14.06,2.74,0,6,180,4)
	_row(root,-2.72,-17.92,2.65,0,4,0,1)
	_row(root,-2.75,-9.79,2.74,0,6,0,5)
	_row(root,4.60,-6.14,2.96,0,3,180,2)
	_row(root,17.42,-14.42,0,2.80,5,-90,5)
	_row(root,13.50,-5.07,0,2.78,2,90,3,true)

func _gateway(root: Node3D,x: float,z: float) -> void:
	for side: float in [-1,1]:
		var p := _at(root,x+side*1.13,z,0)
		m._cylinder(p,Vector3.UP*.23,.475,.54,.46,STONE,8)
		m._cylinder(p,Vector3.UP*1.18,.40,.45,1.91,"#bcaa94",8)
		m._cylinder(p,Vector3.UP*2.08,.48,.45,.16,"#95887a",8)
		m._cylinder(p,Vector3.UP*2.54,.02,.56,.87,"#5b7182",8)
		m._box(p,Vector3(0,1.35,.413),Vector3(.12,.42,.04),"#756750")
		m._box(p,Vector3(0,1.80,.43),Vector3(.29,.40,.04),"#98717c")
		m._cylinder(p,Vector3.UP*3.00,.011,.04,.20,"#c3a36a",7)

func _heights(root: Node3D) -> void:
	_gateway(root,0,31.29)
	for i in range(4,-1,-1):
		_house(root,-12.68+i*2.63,33.12,0,4+i)
	_row(root,-5.90,36.98,2.68,0,5,180,2)
	_row(root,2.63,33.16,2.64,0,3,0,0)
	_row(root,8.05,36.94,2.72,0,4,180,6)
	_house(root,14.01,33.13,0,2)
	_house(root,16.91,33.14,0,6)
	_house(root,-12.06,36.94,180,7)
	_row(root,4.0,18.16,2.90,0,6,0,3)
	_row(root,3.62,21.94,3.1,0,5,180,2,true)
	_row(root,-11.30,21.97,2.80,0,4,180,6)
	_row(root,21.68,9.85,0,2.70,4,90,8)
	_row(root,25.77,10.03,0,2.61,4,-90,5)
	_fence(root,17.41,31.65,4.1)
	_orchard(root,13.72,30.77,3,1)

func populate(root: Node3D, rank: int, roads: Array, population: int = 192, housing: Node3D = null) -> void:
	frontages = roads
	band = housing_band(rank,population)
	housing_root = housing
	housing_groups.clear()
	counts_by_band.resize(25)
	counts_by_band.fill(0)
	windows_by_band.clear()
	for i in 25: windows_by_band.append([])
	for ring in range(2,mini(rank,5)+1):
		district_rank = ring
		lot_number = 0
		match ring:
			2: _market(root)
			3: _workshops(root)
			4: _farms(root)
			5: _heights(root)
	set_density(rank,population)





