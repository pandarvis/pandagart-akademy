extends RefCounted
## Pièces en relief dessinées en coordonnées locales de façade (+Z vers la rue).
const Model = preload("res://ville/atelier_modele.gd")
const TIMBER := "#624d49"
const OAK := "#aa7e56"
const STONE := "#bbae9c"
const BRASS := "#c49b66"
const COPPER := "#99715b"
const IRON := "#505461"
const LEAF := "#577d66"
const SLATE := "#45546d"
var m: Model
var bake_mill_wheel := true

func _init(model: Model) -> void:
	m = model

func frame(parent: Node3D, at: Vector3, yaw := 0.0) -> Node3D:
	var part := Node3D.new()
	parent.add_child(part)
	part.position = at
	part.rotation.y = yaw
	return part

func beam(root: Node3D, a: Vector3, b: Vector3, thick: float, color: String) -> void:
	var axis := b-a
	var part := m._box(root,(a+b)*.5,Vector3(thick,axis.length(),thick),color)
	part.quaternion=Quaternion(Vector3.UP,axis.normalized())

func lamp(root: Node3D, at: Vector3) -> void:
	var arm := frame(root,at)
	m._box(arm,Vector3(0,.15,.095),Vector3(.06,.055,.25),IRON)
	m._cylinder(arm,Vector3(0,.065,.185),.085,.115,.10,IRON,4)
	m._cylinder(arm,Vector3(0,-.045,.185),.088,.057,.15,"#ffcc7c",4,true)
	m._cylinder(arm,Vector3(0,-.13,.185),.076,.042,.044,IRON,4)

func pot(root: Node3D, at: Vector3, scale_factor := 1.0, flowers := false) -> void:
	var pot_root := frame(root,at)
	pot_root.scale=Vector3.ONE*scale_factor
	m._cylinder(pot_root,Vector3.UP*.13,.145,.096,.26,"#a76d56",7)
	m._cylinder(pot_root,Vector3.UP*.25,.159,.154,.060,"#ca9671",7)
	for i in 3:
		var angle := TAU*i/3.0
		var sprig := m._solid(pot_root,Vector3(.085*cos(angle),.36,.085*sin(angle)),
			Vector3(.13,.25,.12),[LEAF,"#749675","#536c64"][i],6)
		sprig.rotation.z=-.42*cos(angle)
		if flowers:
			m._solid(pot_root,sprig.position+Vector3.UP*.13,Vector3.ONE*.09,"#c18a96",5)

func crate(root: Node3D, at: Vector3, size := .32) -> void:
	var box := frame(root,at)
	box.scale=Vector3.ONE*size
	m._box(box,Vector3.UP*.48,Vector3(1,.96,.89),OAK)
	for y: float in [.14,.81]:
		m._box(box,Vector3.UP*y,Vector3(1.05,.13,.95),"#d0a578")
	beam(box,Vector3(-.39,.19,.47),Vector3(.39,.78,.47),.13,TIMBER)

func awning(root: Node3D, p: Vector3, width: float, depth: float, dye: String) -> void:
	var top := frame(root,p)
	for i in 5:
		var x := width*((i+.5)/5.0-.5)
		var tint := dye if i%2==0 else "#d7c8a9"
		var strip := m._box(top,Vector3(x,-.06,depth*.5),Vector3(width/5.0,.049,depth+.025),tint)
		strip.rotation.x=atan2(.12,depth)
		m._box(top,Vector3(x,-.154,depth),Vector3(width/5.0,.080,.04),tint)
	for side: float in [-1,1]:
		beam(top,Vector3(side*width*.43,-.29,0),Vector3(side*width*.43,-.12,depth*.84),.048,TIMBER)

func balcony(root: Node3D, width: float, y: float) -> void:
	m._box(root,Vector3(0,y,.145),Vector3(width,.085,.365),OAK)
	m._box(root,Vector3(0,y+.25,.30),Vector3(width,.06,.064),TIMBER)
	for i in 4:
		var x := width*(float(i)/3-.5)*.90
		m._box(root,Vector3(x,y+.13,.30),Vector3(.047,.23,.053),TIMBER)
	for side: float in [-1,1]:
		beam(root,Vector3(side*width*.37,y-.23,0),Vector3(side*width*.37,y,.26),.068,TIMBER)

func house(root: Node3D, rank: int, w: float, h: float) -> void:
	var facade := frame(root,Vector3(0,0,.634))
	var shutters := "#53817b"
	# Le pignon reste lisible depuis la rue et depuis la cour orientée vers la caméra.
	for gable in [frame(root,Vector3(0,0,.711)),frame(root,Vector3(0,0,-.711),PI)]:
		for side: float in [-1,1]:
			beam(gable,Vector3(0,h+.115,.012),Vector3(side*w*.34,h+.40,.012),.065,TIMBER)
			beam(gable,Vector3(side*w*.45,.22,.006),Vector3(side*w*.28,.47,.006),.066,TIMBER)
		m._box(gable,Vector3(0,h+.41,.015),Vector3(.072,.55,.084),TIMBER)
	for side: float in [-1,1]:
		m._box(facade,Vector3(-.34+side*.203,h*.64,.042),Vector3(.112,.38,.053),shutters)
		m._box(facade,Vector3(-.34+side*.203,h*.64-.11,.079),Vector3(.117,.044,.035),OAK)
		m._box(facade,Vector3(.23+side*.20,.44,.030),Vector3(.082,.68,.095),STONE)
	m._box(facade,Vector3(.23,.78,.04),Vector3(.49,.095,.105),STONE)
	m._box(facade,Vector3(.32,.43,.042),Vector3(.055,.055,.051),BRASS)
	m._box(facade,Vector3(-.34,h*.64-.21,.07),Vector3(.43,.066,.15),STONE)
	var sidewall := frame(root,Vector3(w*.5+.024,0,0),PI/2)
	for side: float in [-1,1]:
		beam(sidewall,Vector3(side*.53,.22,0),Vector3(side*.20,h*.86,0),.071,TIMBER)
		for j in 3:
			m._box(sidewall,Vector3(side*(.54 if j%2==0 else .50),.23+j*.17,.026),
				Vector3(.15 if j%2==0 else .22,.119,.10),STONE)
	# Chéneau sous le débord, descente le long de la joue arrière.
	m._box(sidewall,Vector3(0,h+.12,.081),Vector3(1.47,.077,.098),"#788384")
	m._cylinder(sidewall,Vector3(.52,(h+.16)*.5,.075),.034,.034,h+.16,COPPER,6)
	lamp(facade,Vector3(.48,.93,0))
	pot(root,Vector3(-.53,0,.76),.89,true)
	if rank>=2: awning(facade,Vector3(-.33,h*.64+.27,.018),.65,.24,shutters)
	if rank>=3:
		var upper := frame(root,Vector3(0,0,-.65),PI)
		balcony(upper,.86,h*.53)
	if rank>=4:
		m._box(facade,Vector3(0,h+.32,.106),Vector3(.32,.43,.09),TIMBER)
		m._box(facade,Vector3(0,h+.35,.162),Vector3(.24,.27,.030),"#e4c793",true)
		m._box(facade,Vector3(0,h+.35,.186),Vector3(.038,.28,.027),TIMBER)
		balcony(facade,.75,h+.10)
		pot(facade,Vector3(-.21,h+.15,.18),.55,true)

	# Carrés fleuris sur les deux côtés du seuil et de la cour.
	for end: float in [-1,1]:
		var bed := frame(root,Vector3(.32,0,end*.77))
		m._box(bed,Vector3.UP*.08,Vector3(.72,.15,.25),OAK)
		m._solid(bed,Vector3.UP*.18,Vector3(.70,.27,.25),"#779065",7)
		for j in 3:
			m._solid(bed,Vector3(-.23+j*.20,.28,0),Vector3(.13,.12,.12),"#d38c89",6)
	if rank==5:
		for x: float in [-.79,.79]:
			beam(root,Vector3(x,.1,-.77),Vector3(x,.65,-.77),.08,OAK)
		m._box(root,Vector3(0,.62,-.77),Vector3(1.63,.085,.09),OAK)

func workbench(root: Node3D, p: Vector3, yaw: float) -> void:
	var bench := frame(root,p,yaw)
	for x: float in [-.47,.47]:
		for z: float in [-.14,.14]:
			m._box(bench,Vector3(x,.26,z),Vector3(.095,.52,.094),TIMBER)
	m._box(bench,Vector3(0,.20,0),Vector3(.98,.06,.29),OAK)
	m._box(bench,Vector3.UP*.53,Vector3(1.15,.12,.42),"#d1a26d")
	# Étau en fer aux mâchoires claires, maillet posé en travers du plateau.
	m._box(bench,Vector3(-.38,.58,.21),Vector3(.21,.17,.13),IRON)
	for z: float in [.19,.32]:
		m._box(bench,Vector3(-.38,.66,z),Vector3(.23,.095,.055),"#a8b7b2")
	beam(bench,Vector3(.05,.61,-.08),Vector3(.31,.61,.09),.043,TIMBER)
	m._box(bench,Vector3(.11,.64,-.08),Vector3(.095,.10,.20),BRASS).rotation.y=.52

func workshop(root: Node3D, rank: int) -> void:
	# La toiture à un pan protège le banc traversant. Le ballon déborde sur le côté.
	var wood := "#936344"
	var copper := "#b16e49"
	m._box(root,Vector3.UP*.085,Vector3(1.90,.17,1.52),"#817564")
	var shed := frame(root,Vector3(-.26,.15,0))
	for x: float in [-.60,.60]:
		var h := 1.22 if x<0 else .90
		for z: float in [-.54,.54]:
			m._box(shed,Vector3(x,h*.5,z),Vector3(.095,h,.095),wood)
			beam(shed,Vector3(x,h-.30,z),Vector3(x-signf(x)*.25,h-.05,z),.075,OAK)
	var roof := m._box(shed,Vector3(0,1.10,0),Vector3(1.54,.125,1.40),copper)
	roof.rotation.z=-.26
	for z: float in [-.64,0,.64]:
		beam(shed,Vector3(-.72,1.36,z),Vector3(.72,.98,z),.044,"#e1ac78")
	workbench(shed,Vector3(0,0,.39),0)
	# Râtelier ajouré à outils, lisible par l'avant comme par la cour.
	m._box(shed,Vector3(0,.66,-.48),Vector3(1.12,.15,.081),wood)
	for i in 3:
		var x := -.39+i*.32
		beam(shed,Vector3(x-.04,.37,-.52),Vector3(x+.06,.84,-.52),.052,OAK)
		m._box(shed,Vector3(x+.06,.83,-.52),Vector3(.18 if i<2 else .09,.11,.12),"#a5ada6").rotation.z=.15*i
	var still := frame(root,Vector3(.65,0,-.17))
	m._cylinder(still,Vector3.UP*.24,.26,.30,.45,IRON,8)
	m._solid(still,Vector3.UP*.70,Vector3(.73,.68,.73),"#59b4ad",8)
	m._cylinder(still,Vector3.UP*.98,.12,.25,.24,copper,8)
	m._cylinder(still,Vector3.UP*1.25,.071,.085,.37,BRASS,8)
	if rank>=2:
		beam(still,Vector3(0,1.40,0),Vector3(.24,1.31,.10),.083,BRASS)
		m._cylinder(still,Vector3(.25,1.12,.10),.047,.048,.38,copper,7)
	if rank>=3:
		workbench(shed,Vector3(0,0,-.56),PI)
	if rank>=4:
		for x: float in [-.39,.02,.36]:
			m._solid(shed,Vector3(x,.78,-.60),Vector3(.18,.20,.18),"#75bdb7",7)
			m._cylinder(shed,Vector3(x,.90,-.60),.04,.05,.11,BRASS,6)
	if rank==5:
		var monitor := frame(shed,Vector3(-.27,1.30,0))
		m._box(monitor,Vector3.UP*.10,Vector3(.45,.24,.89),"#7eafad",true)
		m._roof(monitor,Vector3.UP*.23,.58,1.02,.16,copper,wood)

func anvil(root: Node3D, at: Vector3) -> void:
	var tool := frame(root,at)
	m._cylinder(tool,Vector3.UP*.19,.22,.25,.38,OAK,7)
	m._box(tool,Vector3.UP*.42,Vector3(.47,.095,.29),IRON)
	m._box(tool,Vector3.UP*.52,Vector3(.25,.15,.21),IRON)
	m._box(tool,Vector3.UP*.65,Vector3(.53,.13,.26),"#a1a7aa")
	m._cylinder(tool,Vector3(.34,.63,0),.018,.12,.26,"#91979a",5).rotation.z=-PI*.5

func smithy(root: Node3D, rank: int) -> void:
	var w := 1.24 + minf(rank-1,2)*.11
	var h := .93 + .14*(rank-1)
	var stack := Vector3(-w*.36,h+1.29,-.57)
	var brick := "#a04e37"
	m._box(root,Vector3.UP*.10,Vector3(1.83,.20,1.60),IRON)
	var hearth := frame(root,Vector3(stack.x,0,-.12))
	m._box(hearth,Vector3.UP*.54,Vector3(.85,.90,.97),brick)
	m._cylinder(hearth,Vector3.UP*1.14,.28,.59,.56,"#8d503e",4).rotation.y=PI/4
	for side: float in [-1,1]:
		var mouth := frame(hearth,Vector3(0,0,side*.50),0 if side>0 else PI)
		m._box(mouth,Vector3(0,.56,.01),Vector3(.61,.55,.09),"#553e37")
		m._box(mouth,Vector3(0,.48,.074),Vector3(.46,.29,.05),"#fb873f",true)
		m._box(mouth,Vector3(0,.38,.12),Vector3(.54,.075,.22),"#eea254",true)
		for i in 5:
			var a := PI*(i+.5)/5.
			m._box(mouth,Vector3(.33*cos(a),.62+.23*sin(a),.09),Vector3(.18,.12,.10),"#d88b5d").rotation.z=a-PI*.5
	m._box(root,Vector3(stack.x,stack.y*.5,stack.z),Vector3(.49,stack.y,.48),brick)
	for y: float in [-.69,-.38,-.068]:
		m._box(root,stack+Vector3.UP*y,Vector3(.54,.10,.54),"#cb8052")
	m._box(root,stack,Vector3(.58,.12,.58),"#65433b")
	m._box(root,stack+Vector3.UP*.067,Vector3(.35,.02,.35),"#493b39")
	anvil(root,Vector3(.55,.10,-.27))
	if rank>=2:
		var rack := frame(root,Vector3(.49,0,.56))
		m._box(rack,Vector3.UP*.32,Vector3(.61,.23,.27),TIMBER)
		for x: float in [-.18,.03,.20]:
			m._box(rack,Vector3(x,.47,0),Vector3(.14,.08,.28),"#a1a0a0")
	if rank>=3:
		var cover := frame(root,Vector3(.48,0,.17))
		for x: float in [-.38,.38]:
			m._box(cover,Vector3(x,.63,.40),Vector3(.09,1.15,.09),TIMBER)
		m._roof(cover,Vector3.UP*1.25,.97,.99,.23,"#914c3a",brick)
	if rank>=4:
		m._solid(hearth,Vector3(.42,.43,.25),Vector3(.48,.26,.66),"#b87448",6)
		beam(hearth,Vector3(.42,.49,.24),Vector3(.68,.75,.49),.066,OAK)
	if rank==5:
		m._cylinder(root,stack+Vector3.UP*.10,.21,.23,.21,IRON,8)

func book(root: Node3D, at: Vector3, size: float) -> void:
	var pages := frame(root,at)
	pages.scale=Vector3.ONE*size
	for side: float in [-1,1]:
		m._box(pages,Vector3(side*.22,0,0),Vector3(.47,.09,.55),"#65405e").rotation.z=side*.19
		m._box(pages,Vector3(side*.22,.058,0),Vector3(.43,.079,.49),"#e6ce97").rotation.z=side*.19
		m._box(pages,Vector3(side*.22,.11,.02),Vector3(.25,.016,.027),BRASS).rotation.z=side*.19

func library(root: Node3D, rank: int) -> void:
	# Salle de lecture octogonale. L'attique et ses verrières forment une couronne basse.
	var ink := "#654b77"
	var h := 1.00+.08*rank
	m._cylinder(root,Vector3.UP*.13,.80,.85,.26,STONE,8)
	m._cylinder(root,Vector3.UP*(.20+h*.5),.72,.75,h,ink,8)
	for i in 8:
		var angle := TAU*(i+.5)/8
		var face := frame(root,Vector3(.69*sin(angle),.22,.69*cos(angle)),angle)
		m._box(face,Vector3(-.27,h*.50,.016),Vector3(.070,h,.10),"#b798a3")
		m._window(face,Vector3(0,h*.53,.018),.28,.62,"#e2bc92")
	m._cylinder(root,Vector3.UP*(h+.28),.82,.81,.17,"#ad91a1",8)
	m._cylinder(root,Vector3.UP*(h+.51),.45,.86,.37,ink,8)
	m._cylinder(root,Vector3.UP*(h+.76),.44,.45,.16,"#ad90ae",8)
	if rank>=2:
		var lectern := frame(root,Vector3(0,0,-.78),PI)
		m._box(lectern,Vector3.UP*.27,Vector3(.24,.54,.24),TIMBER)
		book(lectern,Vector3.UP*.59,.78)
	if rank>=3:
		for side: float in [-1,1]:
			var shelf := frame(root,Vector3(side*.79,.09,0),side*PI/2)
			m._box(shelf,Vector3.UP*.34,Vector3(.65,.68,.13),TIMBER)
			for i in 4:
				m._box(shelf,Vector3(-.23+i*.15,.35,.12),Vector3(.10,.34+.06*(i%2),.15),[ink,BRASS,"#82646c",OAK][i])
			m._box(shelf,Vector3(0,.14,.12),Vector3(.70,.054,.23),OAK)
	if rank>=4:
		for x: float in [-.47,.47]:
			lamp(root,Vector3(x,.91,-.57))
	if rank==5:
		for i in 8:
			var a := i*TAU/8
			m._cylinder(root,Vector3(.71*sin(a),h+.49,.71*cos(a)),.015,.057,.27,BRASS,6)

func greenhouse(root: Node3D, rank: int) -> void:
	# Les panneaux opalescents alternent avec les nervures de bronze de la nef.
	for i in 10:
		var a := PI*(i+.5)/10.
		for bay in 2:
			var pane := m._box(root,Vector3(.80*cos(a),.69+.80*sin(a),-.355+bay*.71),
				Vector3(.207,.03,.64),["#80c5b2","#92d2bd","#75bcae"][(i+bay)%3],true)
			pane.rotation.z=a+PI/2
	for side: float in [-1,1]:
		var banana := frame(root,Vector3(side*.85,.08,-side*.37))
		m._cylinder(banana,Vector3.UP*.15,.20,.14,.30,COPPER,7)
		beam(banana,Vector3.UP*.24,Vector3.UP*.83,.048,LEAF)
		for j in 4:
			var leaf := m._solid(banana,Vector3((-.12 if j%2 else .12),.51+j*.09,0),
				Vector3(.18,.43,.12),"#6e995a",6)
			leaf.rotation.z=.72 if j%2 else -.72
	# Imposte en éventail sur cour, visible depuis la caméra de ville.
	var rear := frame(root,Vector3(0,0,-.726),PI)
	m._cylinder(rear,Vector3(0,.70,0),.71,.71,.040,"#568380",12).rotation.x=PI*.5
	m._box(rear,Vector3(0,.80,.028),Vector3(.68,.75,.040),"#9bbab0")
	for x: float in [-.24,0,.24]:
		m._box(rear,Vector3(x,.84,.062),Vector3(.043,.77,.037),COPPER)
	m._box(rear,Vector3(0,1.04,.068),Vector3(.79,.042,.035),COPPER)
	# La nef donne sur la rue. Un grand évent vitré se lit aussi depuis la cour.
	for end: float in [-1,1]:
		var front := frame(root,Vector3(0,0,end*.767),0 if end>0 else PI)
		for side: float in [-1,1]:
			beam(front,Vector3(side*.60,.73,.02),Vector3(side*.18,1.31,.02),.055,BRASS)
		m._box(front,Vector3(0,.84,.025),Vector3(1.34,.058,.07),BRASS)
		pot(front,Vector3(-.57,.14,.08),.86,true)
	var crown := Vector3(0,1.39,-.10)
	if rank>=2:
		m._cylinder(root,crown+Vector3.UP*.14,.16,.22,.33,"#9bc7ae",6,true)
		m._cylinder(root,crown+Vector3.UP*.35,.038,.254,.18,"#608888",6)
	if rank>=3:
		var sash := frame(root,Vector3(.34,1.43,.30))
		sash.rotation.z=-.16
		m._box(sash,Vector3.ZERO,Vector3(.46,.064,.47),BRASS)
		m._box(sash,Vector3.UP*.039,Vector3(.34,.035,.35),"#a2c6bb")
		m._box(root,Vector3(.56,1.29,.50),Vector3(.038,.24,.046),COPPER)
	if rank>=4:
		for i in 3:
			var at:=Vector3(.88,.16,-.45+i*.36)
			m._box(root,at,Vector3(.23,.18,.34),"#98785f")
			pot(root,at+Vector3.UP*.09,.69,i%2==0)
	if rank==5:
		var vane := crown+Vector3.UP*.60
		m._cylinder(root,vane,.021,.029,.36,BRASS,6)
		m._solid(root,vane+Vector3(.12,.12,0),Vector3(.28,.11,.08),"#8aa187",6).rotation.z=.34

func cut_log(root: Node3D, at: Vector3, length: float, radius: float) -> void:
	m._cylinder(root,at,radius*.92,radius,length,"#916347",8).rotation.x=PI/2
	for end: float in [-1,1]:
		m._cylinder(root,at+Vector3.BACK*end*length*.50,radius*.81,radius*.81,.021,"#d4aa75",8).rotation.x=PI/2

func waterwheel(root: Node3D, at: Vector3, radius: float) -> void:
	var face := frame(root,at)
	var rim := TorusMesh.new()
	rim.inner_radius=radius*.76
	rim.outer_radius=radius
	rim.rings=12
	rim.ring_segments=4
	m._mesh(face,Vector3.ZERO,rim,OAK,false).rotation.x=PI/2
	for i in 4:
		m._box(face,Vector3.ZERO,Vector3(.083,radius*1.86,.10),TIMBER).rotation.z=i*PI/4
	for i in 8:
		var a := i*TAU/8
		m._box(face,Vector3(sin(a),cos(a),0)*radius,Vector3(.16,.075,.29),"#bb8e5e").rotation.z=-a
	m._cylinder(face,Vector3.ZERO,radius*.18,radius*.18,.22,IRON,8).rotation.x=PI/2

func woodcutters(root: Node3D, rank: int) -> void:
	# La lame et les faces blondes des grumes se détachent devant les sapins.
	var shed := frame(root,Vector3(-.43,0,-.17))
	for x: float in [-.42,.42]:
		for z: float in [-.30,.30]:
			m._box(shed,Vector3(x,.46,z),Vector3(.095,.92,.11),OAK)
	m._roof(shed,Vector3.UP*.90,1.05,.90,.33,"#416b56",OAK)
	m._box(shed,Vector3(0,.35,.36),Vector3(.91,.18,.43),TIMBER)
	cut_log(shed,Vector3(.01,.50,.40),.67,.17)
	var saw := frame(shed,Vector3(.01,.67,.59))
	saw.rotation.z=.16
	m._box(saw,Vector3.UP*.04,Vector3(.93,.14,.048),"#a2b3b2")
	for i in 8:
		var tooth := m._cylinder(saw,Vector3(-.39+i*.11,-.052,0),.062,0,.10,"#a2b3b2",3)
		tooth.scale.z=.45
	for end: float in [-1,1]:
		m._box(saw,Vector3(end*.49,.10,0),Vector3(.07,.31,.075),TIMBER)
		m._box(saw,Vector3(end*.49,.20,0),Vector3(.10,.12,.10),OAK)
	for j in 3:
		cut_log(root,Vector3(.27+(j%2)*.31+.15*floori(j/2.),.15+.23*floori(j/2.),.41),.85,.17)
	if rank>=2: cut_log(root,Vector3(-.53,.16,-.52),.61,.14)
	if rank>=3:
		var stump := frame(root,Vector3(-.69,0,.62))
		m._cylinder(stump,Vector3.UP*.17,.19,.23,.33,OAK,7)
		beam(stump,Vector3(-.06,.33,0),Vector3(.19,.72,0),.059,TIMBER)
		m._box(stump,Vector3(.02,.46,0),Vector3(.21,.17,.078),"#a8b2a7").rotation.z=.39
	if rank>=4:
		for j in 3:
			cut_log(root,Vector3(.21+.20*j,.14,-.38),.53,.12)
	if rank==5:
		hoist(root,Vector3(-.82,0,-.42),1.53)

func sawmill(root: Node3D, rank: int) -> void:
	# Hangar longitudinal en bois blond, canal de fuite et roue à aubes en bout.
	var mill := frame(root,Vector3(-.25,0,.07))
	m._box(root,Vector3(.45,.06,-.53),Vector3(1.09,.12,.65),"#4c838c")
	for x: float in [-.47,.47]:
		for z: float in [-.47,.47]:
			m._box(mill,Vector3(x,.59,z),Vector3(.12,1.18,.13),TIMBER)
		m._box(mill,Vector3(x,.94,0),Vector3(.12,.28,1.08),"#c29b61")
	m._roof(mill,Vector3.UP*1.18,1.33,1.40,.39,"#95764f","#d4b37a")
	for end: float in [-1,1]:
		m._box(mill,Vector3(0,.89,end*.48),Vector3(1.02,.37,.11),"#c7a46d")
		beam(mill,Vector3(-.45,.37,end*.51),Vector3(.38,1.04,end*.51),.098,TIMBER)
	if bake_mill_wheel: waterwheel(root,Vector3(.39,.60,-.52),.52)
	for i in 3:
		m._box(root,Vector3(.55,.12+i*.11,.41),Vector3(.62,.085,.71),"#d0a570")
	if rank>=2:
		cut_log(mill,Vector3(.02,.23,.37),.92,.17)
	if rank>=3:
		hoist(root,Vector3(.46,0,.16),1.36)
	if rank>=4:
		for j in 3:
			m._box(mill,Vector3(-.42+j*.23,.17,-.55),Vector3(.18,.10,.46),"#c6a575")
	if rank==5:
		m._roof(mill,Vector3.UP*1.62,.65,.84,.30,"#8d633d",OAK)
		m._box(mill,Vector3.UP*1.55,Vector3(.52,.23,.70),"#c29b61")

func hoist(root: Node3D, at: Vector3, height: float) -> void:
	var crane:=frame(root,at)
	m._box(crane,Vector3.UP*height*.50,Vector3(.11,height,.12),OAK)
	m._box(crane,Vector3(.20,height,0),Vector3(.54,.09,.13),TIMBER)
	beam(crane,Vector3(0,height-.32,0),Vector3(.31,height-.02,0),.06,OAK)
	m._cylinder(crane,Vector3(.39,height-.08,0),.094,.094,.084,BRASS,7).rotation.x=PI*.5
	m._box(crane,Vector3(.39,height-.31,0),Vector3(.027,.39,.030),TIMBER)

func shop(root: Node3D, rank: int) -> void:
	# Le faîtage en toile rayée couvre deux comptoirs dos à dos, ouverts sur rue et cour.
	var dye := "#b44f63"
	var roof_y := 1.10+.055*rank
	for side: float in [-1,1]:
		var stall := frame(root,Vector3(0,0,side*.02),0 if side>0 else PI)
		for x: float in [-.74,.74]:
			m._box(stall,Vector3(x,(roof_y-.13)*.5,.57),Vector3(.078,roof_y-.13,.084),TIMBER)
		awning(stall,Vector3(0,roof_y,0),1.83,.71,dye)
		m._box(stall,Vector3(0,.29,.45),Vector3(1.37,.52,.33),OAK)
		m._box(stall,Vector3(0,.54,.46),Vector3(1.52,.092,.43),"#dcc49c")
		m._box(stall,Vector3(0,.32,.63),Vector3(.89,.30,.027),dye)
		for i in 3:
			m._box(stall,Vector3(-.47+i*.44,.61,.45),Vector3(.38,.095,.28),TIMBER)
			for j in 2:
				m._solid(stall,Vector3(-.55+i*.44+j*.16,.71,.46),Vector3(.19,.18,.20),["#cb835e","#a3af74","#cba653"][i],6)
	crate(root,Vector3(-.80,0,-.53),.33)
	if rank>=2: crate(root,Vector3(-.81,.32,-.53),.27)
	if rank>=3:
		for x: float in [-.78,.78]:
			m._box(root,Vector3(x,roof_y+.16,0),Vector3(.044,.36,.044),BRASS)
			m._box(root,Vector3(x+.09,roof_y+.26,0),Vector3(.19,.12,.027),dye)
	if rank>=4:
		var balance := frame(root,Vector3(.79,.88,.18),PI/2)
		m._box(balance,Vector3.UP*.05,Vector3(.48,.044,.049),BRASS)
		for x: float in [-.18,.18]:
			m._box(balance,Vector3(x,-.05,0),Vector3(.026,.17,.025),BRASS)
			m._cylinder(balance,Vector3(x,-.14,0),.11,.048,.067,BRASS,8)
	if rank==5:
		for end: float in [-1,1]:
			var upper := frame(root,Vector3(0,roof_y+.20,end*.04),0 if end>0 else PI)
			awning(upper,Vector3.ZERO,.90,.31,dye)
		m._box(root,Vector3(0,roof_y+.12,0),Vector3(.72,.22,.38),OAK)

func clock_face(root: Node3D, at: Vector3, yaw: float) -> void:
	var dial := frame(root,at,yaw)
	m._cylinder(dial,Vector3.ZERO,.40,.40,.11,BRASS,16).rotation.x=PI/2
	m._cylinder(dial,Vector3.BACK*.077,.33,.33,.045,"#f1deb1",16,true).rotation.x=PI/2
	for i in 8:
		var a := i*TAU/8
		m._box(dial,Vector3(.278*sin(a),.278*cos(a),.11),Vector3(.035,.056,.025),IRON).rotation.z=-a
	beam(dial,Vector3(0,0,.14),Vector3(-.13,.14,.14),.043,IRON)
	beam(dial,Vector3(0,0,.14),Vector3(.052,.22,.14),.035,IRON)
	m._cylinder(dial,Vector3.BACK*.15,.040,.040,.03,BRASS,6).rotation.x=PI/2

func stained_glass(root: Node3D, at: Vector3, yaw: float, tint: String) -> void:
	var bay := frame(root,at,yaw)
	m._box(bay,Vector3.ZERO,Vector3(.46,.79,.07),"#494856")
	m._cylinder(bay,Vector3(0,.37,0),.23,.23,.078,"#494856",12).rotation.x=PI/2
	for i in 2:
		m._box(bay,Vector3(-.097+i*.194,.0,.052),Vector3(.158,.70,.043),tint if i==0 else "#93c7cc",true)
	m._cylinder(bay,Vector3(0,.36,.06),.168,.168,.044,"#e7be89",8,true).rotation.x=PI/2
	m._box(bay,Vector3(0,-.03,.095),Vector3(.21,.21,.03),"#cb90ae",true).rotation.z=PI/4
	m._box(bay,Vector3(0,-.41,.03),Vector3(.54,.075,.14),STONE)

func academy(root: Node3D, rank: int) -> void:
	clock_face(root,Vector3(1.34,3.24,-.20),0)
	clock_face(root,Vector3(1.93,3.24,-.79),PI/2)
	clock_face(root,Vector3(1.34,3.24,-1.38),PI)
	clock_face(root,Vector3(.75,3.24,-.79),-PI/2)
	for x: float in [-1.06,1.06]:
		stained_glass(root,Vector3(x,1.85,.74),0,"#8097db")
	if rank>=2: stained_glass(root,Vector3(1.70,1.67,-.39),PI/2,"#ac8bc5")
	if rank>=3: stained_glass(root,Vector3(-1.70,1.67,-.39),-PI/2,"#ac8bc5")
	if rank>=4:
		clock_face(root,Vector3(-1.62,2.29,.26),0)
	if rank==5:
		for x: float in [-.50,.50]:
			m._banner(root,Vector3(x,2.73,.54),"#73568c")

func civic(root: Node3D, kind: String, rank: int) -> void:
	match kind:
		"jardin":
			for x: float in [-.62,.62]:
				m._box(root,Vector3(x,.50,-.56),Vector3(.082,1.0,.085),OAK)
			for j in 3:
				beam(root,Vector3(-.62+j*.32,.24,-.56),Vector3(-.29+j*.32,.88,-.56),.045,TIMBER)
			m._box(root,Vector3(0,.96,-.56),Vector3(1.34,.072,.088),OAK)
			if rank>=2: pot(root,Vector3(.75,0,.59),.90,true)
			if rank>=3:
				for i in 4:
					m._solid(root,Vector3(-.55+i*.28,.69+.13*(i%2),-.55),Vector3(.35,.34,.24),LEAF,7)
			if rank>=4: awning(root,Vector3(0,1.05,-.55),1.34,.36,"#65866c")
			if rank==5: lamp(root,Vector3(.58,.93,-.40))
		"grenier":
			for x: float in [-.34,.34]:
				for y: float in [.38,.67,.91]:
					m._box(root,Vector3(x,y,.30),Vector3(.22,.059,.067),TIMBER)
			if rank>=2: crate(root,Vector3(.66,.09,.56))
			if rank>=3: hoist(root,Vector3(-.85,.09,.13),1.34)
			if rank>=4: awning(root,Vector3(.04,1.0,.32),.92,.34,"#ab865c")
			if rank==5:
				m._cylinder(root,Vector3(0,.77,-.42),.30,.34,1.50,"#bc975b",10)
				m._cylinder(root,Vector3(0,1.65,-.42),.03,.39,.33,"#936f46",10)
		"carriere":
			m._cylinder(root,Vector3(-.08,1.28,-.24),.145,.145,.12,IRON,8).rotation.x=PI*.5
			if rank>=2: crate(root,Vector3(.67,0,.32),.30)
			if rank>=3:
				m._box(root,Vector3(-.17,.23,.69),Vector3(.60,.17,.37),OAK)
				for x: float in [-.38,.05]:
					m._cylinder(root,Vector3(x,.18,.90),.113,.113,.067,IRON,8).rotation.x=PI*.5
			if rank>=4:
				m._box(root,Vector3(-.73,.80,-.23),Vector3(.17,1.60,.19),TIMBER)
				beam(root,Vector3(-.73,1.57,-.23),Vector3(.17,1.34,-.23),.095,OAK)
			if rank==5: m._roof(root,Vector3(.59,1.02,-.40),.77,.72,.25,"#786875",OAK)
		"observatoire":
			m._cylinder(root,Vector3(0,.72,0),.69,.69,.065,BRASS,12)
			if rank>=2: lamp(root,Vector3(-.32,.68,.57))
			if rank>=3:
				var scope:=m._cylinder(root,Vector3(.48,1.36,0),.12,.13,.12,BRASS,8)
				scope.rotation.z=-.88
			if rank>=4:
				for i in 8:
					var a:=TAU*i/8.0
					var b:=TAU*(i+1)/8.0
					beam(root,Vector3(.41*cos(a),1.36+.41*sin(a),-.14),Vector3(.41*cos(b),1.36+.41*sin(b),-.14),.054,BRASS)
			if rank==5: m._crystal(root,Vector3(0,1.75,-.14),"#b9b9dc",.25)
