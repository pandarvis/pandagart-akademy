extends RefCounted

const Model = preload("res://ville/atelier_modele.gd")
const Place = preload("res://ville/paysage.gd")
const Architecture = preload("res://scripts/city_architecture.gd")
const STONE := "#c4b498"
const WOOD := "#71554e"
const ROOF := "#40526c"
const BRASS := "#c9a477"
const IRON_BRACKET := "#53474c"
var m: Model
var arch: Architecture
const Details = preload("res://ville/details_bourg.gd")
const Signs = preload("res://ville/enseignes.gd")
var details: Details
var signs: Signs
var landscape: Place

func _init(model: Model, scenery: Place) -> void:
	m = model
	arch = Architecture.new(m)
	landscape = scenery
	details = Details.new(m)
	signs = Signs.new(m)

func pivot(root: Node3D, p: Vector3) -> Node3D:
	var part := Node3D.new()
	part.position = p
	root.add_child(part)
	return part

func lock(root: Node3D) -> void:
	# Borne de frontière, posée dans le terrain. Le laiton passe au-dessus de la brume.
	m._cylinder(root,Vector3.UP*.27,.15,.20,.53,"#837d87",6)
	var badge := pivot(root,Vector3(0,.61,0))
	badge.rotation.y=.36
	var loop := TorusMesh.new()
	loop.inner_radius=.097
	loop.outer_radius=.15
	loop.rings=12
	loop.ring_segments=5
	m._mesh(badge,Vector3.UP*.12,loop,BRASS,false).rotation.x=PI/2
	m._box(badge,Vector3.ZERO,Vector3(.34,.24,.14),BRASS)
	m._box(badge,Vector3(0,.01,.076),Vector3(.043,.10,.018),WOOD)

func prepared(root: Node3D, site: bool) -> void:
	m._box(root,Vector3(0,-.013,0),Vector3(2.40,.112,1.90),"#a18e78")
	for x: float in [-1.12,1.12]:
		for z: float in [-.89,.89]:
			m._box(root,Vector3(x,.13,z),Vector3(.085,.29,.085),WOOD)
		m._box(root,Vector3(x,.17,0),Vector3(.018,.021,1.77),"#ddcba2")
	m._box(root,Vector3(0,.17,-.89),Vector3(2.24,.021,.018),"#ddcba2")
	for i in 4:
		m._box(root,Vector3(-.72+i*.48,.048,-.13),Vector3(.13,.02,1.04),"#98826a")
	if site:
		scaffold(root)
	else:
		var signpost := pivot(root,Vector3(.78,0,.72))
		# La face gravée regarde la caméra, même sur la rive opposée.
		signpost.rotation.y=-root.rotation.y+.36
		m._box(signpost,Vector3.UP*.23,Vector3(.080,.46,.075),WOOD)
		m._box(signpost,Vector3.UP*.46,Vector3(.49,.35,.078),"#785e47")
		m._box(signpost,Vector3(0,.46,.043),Vector3(.39,.27,.016),"#dcc298")
		for dims: Vector3 in [Vector3(.17,.040,.015),Vector3(.040,.17,.015)]:
			m._box(signpost,Vector3(0,.46,.055),dims,"#485852")

func scaffold(root: Node3D) -> void:
	m._box(root,Vector3(0,.15,-.08),Vector3(1.65,.23,1.17),"#b6a48c")
	for x: float in [-.92,.92]:
		for z: float in [-.61,.61]:
			m._box(root,Vector3(x,.69,z),Vector3(.09,1.36,.09),WOOD)
		m._box(root,Vector3(x,1.02,0),Vector3(.27,.076,1.44),"#bb966d")
	for z: float in [-.61,.61]:
		m._box(root,Vector3(0,1.22,z),Vector3(1.94,.075,.075),WOOD)
		m._box(root,Vector3(0,.72,z),Vector3(2.09,.075,.075),"#a78361").rotation.z=.50
	for i in 3:
		m._box(root,Vector3(-.58,.22+i*.085,.81),Vector3(.73,.078,.15),"#bc9874")
	var ladder := pivot(root,Vector3(.5,.53,.77))
	ladder.rotation.x=-.24
	for x: float in [-.12,.12]:
		m._box(ladder,Vector3(x,0,0),Vector3(.043,1.20,.048),"#ceb089")
	for i in 5:
		m._box(ladder,Vector3(0,-.43+i*.205,0),Vector3(.25,.042,.048),WOOD)

func barrel(root: Node3D, p: Vector3) -> void:
	m._cylinder(root,p+Vector3.UP*.18,.157,.157,.36,"#a87c55",10)
	for h: float in [.08,.27]:
		m._cylinder(root,p+Vector3.UP*h,.164,.164,.032,"#635b5a",10)

func cottage(root: Node3D, rank: int) -> void:
	var w := 1.24 + minf(rank-1,2)*.11
	var h := .93 + .14 * (rank-1)
	var d := 1.18
	var hue := "#e4cfa6"
	var tile := "#984630"
	m._box(root,Vector3.UP*.10,Vector3(w+.16,.2,d+.15),"#817f7d")
	m._box(root,Vector3.UP*(.16+h*.5),Vector3(w,h,d),hue)
	m._roof(root,Vector3.UP*(h+.16),w+.21,d+.29,.66,tile,hue)
	for x: float in [-1,1]:
		for z: float in [-1,1]:
			m._box(root,Vector3(x*(w*.5-.035),h*.5+.15,z*d*.50),Vector3(.082,h,.10),WOOD)
		var side := pivot(root,Vector3(x*(w*.50+.012),h*.62,0))
		side.rotation.y=x*PI*.5
		m._window(side,Vector3.ZERO,.21,.33,"#ecbd7f")
	m._box(root,Vector3(0,h+.09,0),Vector3(w+.09,.08,d+.08),WOOD)
	m._box(root,Vector3(.23,.44,.60),Vector3(.34,.66,.073),"#594b46")
	m._box(root,Vector3(.23,.10,.74),Vector3(.51,.11,.29),"#b7aa94")
	m._window(root,Vector3(-.34,h*.64,.61),.26,.36,"#f1c889")
	m._window(root,Vector3(0,h+.34,.726),.16,.22,"#caba95")
	# Deux croisées et une sablière donnent aussi une adresse à la façade sur cour.
	var rear := pivot(root,Vector3(0,0,-.606))
	rear.rotation.y=PI
	for u: float in [-.31,.31]:
		m._window(rear,Vector3(u,h*.62,.018),.21,.34,"#ceab82")
		for side: float in [-1,1]:
			m._box(rear,Vector3(u+side*.151,h*.62,.044),Vector3(.080,.34,.037),"#596b6a")
	m._box(rear,Vector3(0,.27,.005),Vector3(w+.04,.07,.07),WOOD)
	m._window(rear,Vector3(0,h+.31,.024),.16,.19,"#e9bd7a")
	m._chimney(root,Vector3(-.35,h+.21,-.19),"#8c7873")
	details.house(root,rank,w,h)
	if rank>=3:
		m._box(root,Vector3(-.70,.47,-.15),Vector3(.49,.90,.76),hue)
		m._roof(root,Vector3(-.70,.93,-.15),.62,.92,.35,tile,hue)
	if rank>=4:
		var dormer := pivot(root,Vector3(w*.33,h+.47,.12))
		dormer.rotation.y=PI/2
		m._box(dormer,Vector3.ZERO,Vector3(.38,.34,.36),hue)
		m._roof(dormer,Vector3.UP*.17,.49,.50,.23,tile,hue)
		m._window(dormer,Vector3(0,0,.19),.14,.18,"#ffe1a3")
	if rank==5:
		finial(root,Vector3(0,h+.86,-.42))

func finial(root: Node3D, p: Vector3) -> void:
	m._cylinder(root,p+Vector3.UP*.22,.012,.030,.48,BRASS,8)
	m._box(root,p+Vector3(.11,.34,0),Vector3(.22,.13,.025),"#a55659")

static func model_scale(rank: int) -> Vector3:
	return Vector3(1.10+.031*(rank-1),1.27+.080*(rank-1),1.04+.013*(rank-1))

func plot(root: Node3D, kind: String, rank: int) -> void:
	m._box(root,Vector3.DOWN*.020,Vector3(2.37,.119,1.96),"#7e826f")
	m._box(root,Vector3(0,.025,1.0),Vector3(.82,.09,.26),"#b4a893")
	for j in 3:
		m._solid(root,Vector3(-.71+j*.37,.16,-.90),Vector3(.49,.29,.26),"#546e60",8)
	for side: float in [-1,1]:
		m._box(root,Vector3(side*.94,.105,-.90),Vector3(.14,.20,.18),"#aca08d")
	var model := pivot(root,Vector3(0,.049,-.04))
	model.scale=model_scale(rank)
	match kind:
		"maison": cottage(model,rank)
		"atelier": details.workshop(model,rank)
		"forge": details.smithy(model,rank)
		"bibliotheque": details.library(model,rank)
		"bois":
			details.woodcutters(model,rank)
			landscape.tree(model,Vector3(.60,0,-.32),1.42+.05*rank,true,0)
			if rank>=2: landscape.tree(model,Vector3(.24,0,-.64),1.02,true,1)
		"scierie": details.sawmill(model,rank)
		"serre":
			arch.conservatory(model)
			details.greenhouse(model,rank)
		"carriere":
			for i in 3:
				m._box(model,Vector3(-.23+i*.30,.16+i*.10,-.27),Vector3(.53,.32+i*.20,.79),"#9395a0")
			for i in 3:
				m._box(model,Vector3(-.50+i*.34,.13,.47),Vector3(.31,.26,.34),"#b9b1a3")
			m._box(model,Vector3(-.73,.63,-.23),Vector3(.12,1.26,.14),WOOD)
			m._box(model,Vector3(-.38,1.25,-.23),Vector3(.84,.13,.15),WOOD)
			m._box(model,Vector3(-.51,1.05,-.23),Vector3(.58,.074,.09),WOOD).rotation.z=.76
			m._box(model,Vector3(-.04,.92,-.23),Vector3(.024,.55,.027),BRASS)
		"observatoire":
			m._cylinder(model,Vector3.UP*.43,.66,.72,.86,STONE,12)
			m._solid(model,Vector3.UP*.89,Vector3(1.40,1.06,1.40),"#354f82",14)
			m._cylinder(model,Vector3.UP*.90,.73,.73,.085,BRASS,12)
			m._window(model,Vector3(0,.42,.65),.23,.38,"#a9d8d1")
			var scope:=m._cylinder(model,Vector3(.39,1.42,0),.102,.14,.95,BRASS,8)
			scope.rotation.z=-.88
		"grenier":
			m._district_building(model,"grenier")
			for x: float in [-.63,-.28,.07]: barrel(model,Vector3(x,0,.65))
		"marche": details.shop(model,rank)
		"jardin":
			for x: float in [-.52,.40]:
				m._box(model,Vector3(x,.06,0),Vector3(.67,.14,1.44),"#866d5b")
				for z: float in [-.44,0,.44]:
					m._solid(model,Vector3(x,.19,z),Vector3(.46,.29,.32),"#738c60",8)
					m._solid(model,Vector3(x+.08,.31,z),Vector3(.115,.12,.13),"#db869d",7)
	if kind in ["jardin","grenier","carriere","observatoire"]:
		details.civic(model,kind,rank)
	_crest(model,kind,rank,.31-root.rotation.y)

func _crest(model: Node3D,kind: String,rank: int,yaw: float) -> void:
	# Les attaches suivent le vrai faîtage, le treillage ou la charpente qui les porte.
	match kind:
		"maison": signs.mount(model,kind,Vector3(0,1.76+.14*(rank-1),.18),1.0,yaw)
		"bois": signs.mount(model,kind,Vector3(-.43,1.25,-.04),.91,yaw)
		"serre": signs.mount(model,kind,Vector3(0,1.52,-.53),.97,yaw)
		"atelier": signs.mount(model,kind,Vector3(-.34,1.32,.19),1.0,yaw)
		"forge":
			# Enseigne sur potence en fer, au flanc de la cheminée.
			var top := 1.46+.14*(rank-1)
			var corner := Vector3(.35,top,.34)
			details.beam(model,Vector3(-.42,top,-.52),corner,.11,IRON_BRACKET)
			details.beam(model,Vector3(-.42,top-.44,-.52),corner,.072,IRON_BRACKET)
			signs.mount(model,kind,corner+Vector3.UP*.045,.94,yaw)
		"scierie": signs.mount(model,kind,Vector3(-.25,1.59,.48),.98,yaw)
		"marche": signs.mount(model,kind,Vector3(0,1.10+.055*rank+(.33 if rank==5 else 0.),0),1.15,yaw)
		"jardin": signs.mount(model,kind,Vector3(0,.98,-.56),1.17,yaw)
		"carriere": signs.mount(model,kind,Vector3(-.49,1.30,-.23),1.04,yaw)
		"grenier": signs.mount(model,kind,Vector3(.34,1.25,0),1.12,yaw)
		"bibliotheque": signs.mount(model,kind,Vector3(0,1.84+.08*rank,.06),1.16,yaw)
		"observatoire": signs.mount(model,kind,Vector3(-.19,1.36,-.16),1.04,yaw)

func academy(root: Node3D, rank: int) -> void:
	var model := pivot(root,Vector3.ZERO)
	model.scale=Vector3(1+.026*(rank-1),1.06+.064*(rank-1),1)
	arch.academy(model)
	details.academy(model,rank)
	signs.mount(model,"academie",Vector3(0,4.08,.12),.9,.31)
	for side: float in [-1,1]:
		details.lamp(model,Vector3(side*.71,1.21,1.56))
	for i in range(1,rank):
		var side := -1 if i%2 else 1
		var p := Vector3(side*2.08,.46,-1.15 if i<=2 else .81)
		m._cylinder(model,p+Vector3.UP*.70,.31,.37,1.40,STONE,8)
		m._cylinder(model,p+Vector3.UP*1.78,.018,.42,.80,ROOF,8)
		m._cylinder(model,p+Vector3.UP*1.35,.35,.34,.11,BRASS,8)
		for a: float in [0,PI*.50,PI]:
			var face := details.frame(model,p+Vector3(.31*sin(a),.97,.31*cos(a)),a)
			m._window(face,Vector3.ZERO,.14,.29,"#edcb90")
		finial(model,p+Vector3.UP*2.17)
