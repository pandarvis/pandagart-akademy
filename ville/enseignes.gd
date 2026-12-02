extends RefCounted
## Enseignes de faîtage en ronde-bosse. Les deux faces d'une découpe sont peintes.
const Model = preload("res://ville/atelier_modele.gd")
const IRON := "#38444d"
const GOLD := "#d69a45"
const IVORY := "#f6db9d"
var m: Model

func _init(model: Model) -> void:
	m = model

func _vertex(surface: SurfaceTool, p: Vector2, z: float, normal: Vector3) -> void:
	surface.set_normal(normal)
	surface.add_vertex(Vector3(p.x,p.y,z))

func _cut(root: Node3D, outline: PackedVector2Array, thick: float, color: String) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var triangles := Geometry2D.triangulate_polygon(outline)
	for side: float in [-1,1]:
		for i in range(0,triangles.size(),3):
			for j in 3:
				var k := 2-j if side>0 else j
				_vertex(surface,outline[triangles[i+k]],side*thick*.5,Vector3.BACK*side)
	var clockwise := Geometry2D.is_polygon_clockwise(outline)
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i+1)%outline.size()]
		if clockwise:
			var swap := a
			a=b
			b=swap
		var normal := Vector3(b.y-a.y,a.x-b.x,0).normalized()
		for vertex in [Vector3(a.x,a.y,-1),Vector3(b.x,b.y,1),Vector3(b.x,b.y,-1),
				Vector3(a.x,a.y,-1),Vector3(a.x,a.y,1),Vector3(b.x,b.y,1)]:
			surface.set_normal(normal)
			surface.add_vertex(Vector3(vertex.x,vertex.y,vertex.z*thick*.5))
	m._mesh(root,Vector3.ZERO,surface.commit(),color,false)

func _bar(root: Node3D, a: Vector2, b: Vector2, width: float, depth: float, color: String) -> void:
	var delta := b-a
	var mid := (a+b)*.5
	var piece := m._box(root,Vector3(mid.x,mid.y,0),Vector3(width,delta.length(),depth),color)
	piece.rotation.z=-atan2(delta.x,delta.y)

func _disc(root: Node3D, p: Vector2, r: float, thick: float, color: String, sides := 10) -> void:
	m._cylinder(root,Vector3(p.x,p.y,0),r,r,thick,color,sides).rotation.x=PI*.5

func _ring(root: Node3D, p: Vector2, radius: float, width: float, color: String) -> void:
	var rim := TorusMesh.new()
	rim.inner_radius=radius-width
	rim.outer_radius=radius
	rim.rings=14
	rim.ring_segments=6
	m._mesh(root,Vector3(p.x,p.y,0),rim,color,false).rotation.x=PI*.5

func mount(root: Node3D, kind: String, at: Vector3, size: float, yaw: float) -> void:
	var sign := Node3D.new()
	root.add_child(sign)
	sign.position=at
	sign.rotation.y=yaw
	sign.scale=Vector3.ONE*size*.76
	m._cylinder(sign,Vector3.UP*.04,.12,.19,.12,IRON,8)
	m._cylinder(sign,Vector3.UP*.13,.071,.089,.21,GOLD,8)
	match kind:
		"bois":
			# Hache au tranchant en croissant.
			_bar(sign,Vector2(0,.18),Vector2(-.21,.26),.086,.12,IRON)
			_bar(sign,Vector2(-.26,.15),Vector2(.23,1.08),.14,.16,"#9f633a")
			_cut(sign,[Vector2(-.09,.73),Vector2(.18,.93),Vector2(.34,.95),
				Vector2(.47,.67),Vector2(.44,.45),Vector2(.23,.52),Vector2(.06,.68)],.18,"#b6d6c6")
			_bar(sign,Vector2(-.20,.28),Vector2(.11,.86),.083,.184,"#edbe7c")
		"scierie":
			var teeth := PackedVector2Array()
			for i in 11:
				var a := TAU*i/11.
				teeth.append(Vector2(0,.61)+Vector2(cos(a),sin(a))*.49)
				teeth.append(Vector2(0,.61)+Vector2(cos(a+.21),sin(a+.21))*.37)
			_cut(sign,teeth,.145,"#b1cfcd")
			_disc(sign,Vector2(0,.61),.22,.19,IRON)
			_disc(sign,Vector2(0,.61),.105,.22,GOLD)
		"serre":
			_bar(sign,Vector2(0,.17),Vector2(-.17,.30),.09,.12,GOLD)
			_cut(sign,[Vector2(-.27,.20),Vector2(-.38,.49),Vector2(-.32,.78),
				Vector2(-.04,.97),Vector2(.43,1.13),Vector2(.38,.66),Vector2(.23,.38),
				Vector2(-.06,.21)],.165,"#239b87")
			_bar(sign,Vector2(-.20,.22),Vector2(.27,.91),.082,.182,IVORY)
		"atelier":
			# Col et panse du ballon, cerclés de laiton sur l'émail turquoise.
			m._solid(sign,Vector3.UP*.51,Vector3(.88,.77,.68),"#20afa4",8)
			m._cylinder(sign,Vector3.UP*.51,.419,.406,.08,"#e8c67a",8)
			m._cylinder(sign,Vector3.UP*.83,.138,.255,.24,"#a9dcbe",8)
			m._cylinder(sign,Vector3.UP*.98,.120,.130,.23,"#28867a",8)
			m._cylinder(sign,Vector3.UP*1.10,.19,.175,.094,GOLD,8)
		"forge":
			_cut(sign,[Vector2(-.39,.19),Vector2(.36,.19),Vector2(.32,.33),Vector2(.16,.42),
				Vector2(.19,.59),Vector2(.43,.64),Vector2(.60,.82),Vector2(.03,.78),
				Vector2(-.24,.82),Vector2(-.48,.82),Vector2(-.43,.60),Vector2(-.14,.55),
				Vector2(-.13,.40),Vector2(-.35,.32)],.26,"#526578")
			_bar(sign,Vector2(-.46,.82),Vector2(.15,.80),.093,.28,"#dbe3cf")
			m._box(sign,Vector3(-.03,.22,0),Vector3(.74,.11,.33),GOLD)
		"marche":
			_bar(sign,Vector2(0,.13),Vector2(0,.96),.11,.15,GOLD)
			_bar(sign,Vector2(-.48,.82),Vector2(.48,.91),.088,.14,IVORY)
			for side: float in [-1,1]:
				var y := .865+side*.045
				for spread: float in [-1,1]:
					_bar(sign,Vector2(side*.40,y),Vector2(side*.40+spread*.18,y-.31),.042,.059,GOLD)
				m._cylinder(sign,Vector3(side*.40,y-.36,0),.24,.088,.15,GOLD,8)
			_disc(sign,Vector2(0,.94),.10,.17,"#9b3c58")
		"carriere":
			_bar(sign,Vector2(0,.17),Vector2(-.18,.25),.09,.12,IRON)
			_bar(sign,Vector2(-.24,.13),Vector2(.25,.97),.14,.16,"#ce9762")
			_cut(sign,[Vector2(-.40,1.10),Vector2(-.09,1.13),Vector2(.19,1.04),
				Vector2(.43,.84),Vector2(.51,.56),Vector2(.32,.74),Vector2(.12,.85),
				Vector2(-.13,.98)],.20,"#64829c")
			_disc(sign,Vector2(.16,.95),.10,.23,IVORY)
		"grenier":
			_bar(sign,Vector2(0,.13),Vector2(0,1.04),.078,.12,"#946232")
			for i in 2:
				for side: float in [-1,1]:
					var grain := m._solid(sign,Vector3(side*.15,.38+i*.26,0),
						Vector3(.26,.41,.25),"#e6b753" if i==0 else "#f5ce71",7)
					grain.rotation.z=-side*.64
			m._solid(sign,Vector3.UP*.96,Vector3(.24,.38,.24),IVORY,7)
		"jardin":
			_bar(sign,Vector2(0,.12),Vector2(0,.77),.091,.12,"#376c53")
			for i in 5:
				var a:=TAU*i/5
				var petal:=m._solid(sign,Vector3(.23*sin(a),.77+.23*cos(a),0),
					Vector3(.31,.43,.21),"#d96378",8)
				petal.rotation.z=-a
			_disc(sign,Vector2(0,.77),.158,.26,"#ffd17d")
		"maison":
			# Clef de logis ajourée, tournée sur le toit comme une girouette.
			_bar(sign,Vector2(-.34,.38),Vector2(.26,.82),.12,.15,"#eac16e")
			_ring(sign,Vector2(.26,.82),.241,.10,GOLD)
			_bar(sign,Vector2(-.30,.42),Vector2(-.16,.22),.12,.15,GOLD)
			_bar(sign,Vector2(-.16,.52),Vector2(-.04,.36),.09,.15,GOLD)
			_bar(sign,Vector2(0,.14),Vector2(0,.59),.075,.11,IRON)
		"bibliotheque":
			# Les pages s'ouvrent en V au-dessus de la lanterne de lecture.
			_cut(sign,[Vector2(-.53,.81),Vector2(-.35,.85),Vector2(-.13,.78),Vector2(0,.68),
				Vector2(.14,.79),Vector2(.34,.85),Vector2(.53,.82),Vector2(.52,.38),
				Vector2(.31,.40),Vector2(.11,.31),Vector2(0,.24),Vector2(-.11,.31),
				Vector2(-.33,.39),Vector2(-.51,.38)],.20,IVORY)
			for side: float in [-1,1]:
				_bar(sign,Vector2(0,.24),Vector2(side*.53,.39),.105,.23,"#80516c")
			_bar(sign,Vector2(0,.28),Vector2(0,.69),.056,.212,GOLD)
		"observatoire":
			_bar(sign,Vector2(-.07,.62),Vector2(.23,.74),.044,.065,GOLD)
			_cut(sign,[Vector2(.24,1.10),Vector2(-.06,1.09),Vector2(-.32,.94),Vector2(-.46,.72),
				Vector2(-.45,.49),Vector2(-.31,.27),Vector2(-.09,.18),Vector2(.21,.21),
				Vector2(.45,.44),Vector2(.24,.39),Vector2(.03,.45),Vector2(-.09,.62),
				Vector2(-.09,.80),Vector2(.01,.97)],.19,GOLD)
			_cut(sign,[Vector2(.22,.94),Vector2(.28,.80),Vector2(.42,.74),Vector2(.28,.68),
				Vector2(.22,.53),Vector2(.16,.68),Vector2(.02,.74),Vector2(.16,.80)],.14,"#d9e8d9")
		"academie":
			m._cylinder(sign,Vector3.UP*.27,.33,.15,.23,"#ae813e",6)
			m._cylinder(sign,Vector3.UP*.63,.33,.26,.56,"#fbd383",6,true)
			for i in 6:
				var a := i*TAU/6
				m._cylinder(sign,Vector3(.287*sin(a),.64,.287*cos(a)),.038,.036,.55,IRON,5)
			m._cylinder(sign,Vector3.UP*.99,.074,.41,.25,"#454b66",6)
			_ring(sign,Vector2(0,1.14),.12,.050,GOLD)
