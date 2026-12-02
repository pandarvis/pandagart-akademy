extends RefCounted

const Plan = preload("res://ville/plan.gd")
const Model = preload("res://ville/atelier_modele.gd")
const PAVAGE = preload("res://ville/pavage.gdshader")
const QUARTIERS = preload("res://ville/faubourgs.gd")
# Le même lit relie les cultures, le quai de l'Estacade et le pont des Hauts.
const RIVER := [Vector2(-54,-110),Vector2(-39,-69),Vector2(-27,-43),Vector2(-23,-34),
	Vector2(-21.8,-25),Vector2(-24.4,-15),Vector2(-27.3,-4),Vector2(-26.1,8),
	Vector2(-26.6,17),Vector2(-23.3,22.9),Vector2(-16,25.9),Vector2(-8,25.1),
	Vector2(0,26.8),Vector2(7.5,28),Vector2(16.5,26),Vector2(24,25.4),
	Vector2(35,28.7),Vector2(51,26.1),Vector2(72,32),Vector2(145,42)]
var m: Model
var borough
var street := ShaderMaterial.new()
var square := ShaderMaterial.new()
var rng := RandomNumberGenerator.new()

func _init(model: Model) -> void:
	m = model
	borough = QUARTIERS.new(model)
	street.shader = PAVAGE
	square.shader = PAVAGE
	square.set_shader_parameter("parvis", true)
	rng.seed = 28571

func _river_distance(p: Vector2) -> float:
	var nearest := INF
	for k in range(1, RIVER.size()):
		var a: Vector2 = RIVER[k-1]
		var b: Vector2 = RIVER[k]
		# La boîte englobante évite les projections inutiles.
		if p.x < minf(a.x,b.x)-5 or p.x > maxf(a.x,b.x)+5 or p.y < minf(a.y,b.y)-5 or p.y > maxf(a.y,b.y)+5:
			continue
		var point := Geometry2D.get_closest_point_to_segment(p,a,b)
		nearest = minf(nearest,p.distance_to(point))
	return nearest

func _elevation(x: float, z: float, distance: float) -> float:
	var edge := maxf(absf(x)-24.4, maxf(-z-35.3,z-38.5))
	var hill := smoothstep(.5,11,edge)
	var undulation := 1.65+.86*sin(x*.21+z*.13)+.79*cos(z*.31-x*.095)
	undulation += smoothstep(7,32,edge)*(3.1+2.55*sin(z*.13)+2.35*cos(x*.17))
	return lerpf(-.87,hill*undulation-.065,smoothstep(.83,2.4,distance))

func height_at(x: float, z: float) -> float:
	return _elevation(x,z,_river_distance(Vector2(x,z)))

func ground(root: Node3D) -> void:
	var land := StandardMaterial3D.new()
	land.vertex_color_use_as_albedo = true
	land.roughness = 1.0
	for sz in range(-4,4):
		for sx in range(-3,3):
			_ground_sector(root,land,Rect2i(sx*16,sz*16,16,16),1)
	# Quatre bandes grossières couvrent les vues globales, sans centaines de petits lots lointains.
	for border: Rect2i in [Rect2i(-144,-160,288,96),Rect2i(-144,64,288,96),
			Rect2i(-144,-64,96,128),Rect2i(48,-64,96,128)]:
		_ground_sector(root,land,border,4)
	# Au loin une base mate évite que l'on voie sous le relief à l'angle rasant.
	var plain := m._box(root,Vector3(0,-2.7,0),Vector3(1500,.4,1500),"#596b65")
	plain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in range(1,RIVER.size()):
		var a: Vector2 = RIVER[i-1]
		var b: Vector2 = RIVER[i]
		var mid := (a+b)*.5
		var length := a.distance_to(b)
		var water := m._box(root,Vector3(mid.x,-.42,mid.y),Vector3(4.5,.04,length+.72),"#426e76")
		water.rotation.y = atan2(b.x-a.x,b.y-a.y)
		water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _ground_sector(root: Node3D, material: Material, patch: Rect2i, step: int) -> void:
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var cols := floori(float(patch.size.x)/step)
	var rows := floori(float(patch.size.y)/step)
	for iz in range(rows+1):
		for ix in range(cols+1):
			var x := float(patch.position.x + ix*step)
			var z := float(patch.position.y + iz*step)
			var near_water := _river_distance(Vector2(x,z))
			var h := _elevation(x,z,near_water)
			# Raccorder les sommets de bordure au pas des quatre bandes lointaines.
			if step==1 and (absf(x)==48 or absf(z)==64):
				if absf(x)==48:
					var z0 := floorf(z/4)*4
					h = lerpf(height_at(x,z0),height_at(x,z0+4),(z-z0)*.25)
				else:
					var x0 := floorf(x/4)*4
					h = lerpf(height_at(x0,z),height_at(x0+4,z),(x-x0)*.25)
			verts.append(Vector3(ix*step,h,iz*step))
			var hue := .5 + .21*sin(x*.48+z*.31)+.17*cos(z*.47)+.10*sin(x*1.22-z*.87)
			var col := Color("#597161").lerp(Color("#84916d"),hue)
			col = col.lerp(Color("#837987"),smoothstep(1.0,6.0,h)*.70)
			col = Color("#a49d83").lerp(col,smoothstep(1.05,2.90,near_water))
			colors.append(col)
			if iz<rows and ix<cols:
				var k := iz*(cols+1)+ix
				indices.append_array(PackedInt32Array([k,k+1,k+cols+2,k,k+cols+2,k+cols+1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var surface := SurfaceTool.new()
	surface.create_from_arrays(arrays)
	surface.generate_normals()
	var tile := MeshInstance3D.new()
	tile.mesh = surface.commit()
	tile.material_override = material
	tile.position = Vector3(patch.position.x,0,patch.position.y)
	tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(tile)

func tree(root: Node3D, p: Vector3, h: float, fir: bool, shade: int) -> void:
	var leaf: String = ["#516e62","#6f866b","#79835f","#907968","#617e77"][shade % 5]
	m._cylinder(root,p+Vector3.UP*h*.29,.064*h,.087*h,h*.59,"#665651",7)
	if fir:
		for j in 3:
			m._cylinder(root,p+Vector3.UP*h*(.48+j*.21),0.012,h*(.35-j*.072),h*(.64-j*.10),leaf,7).rotation.y = j*.53
	else:
		for j in 3:
			var angle := j*2.1+shade*.5
			var crown := p+Vector3(cos(angle)*.17,.71+j*.085,sin(angle)*.19)*h
			m._solid(root,crown,Vector3(.62,.67,.67)*h,leaf,7).rotation.y = angle

func _grove(root: Node3D, groups: Dictionary, p: Vector2) -> Node3D:
	var key := Vector2i(floori(p.x/8.0),floori(p.y/8.0))
	if not groups.has(key):
		var g := Node3D.new()
		g.position = Vector3(key.x*8,0,key.y*8)
		root.add_child(g)
		groups[key] = g
	return groups[key]

func woods(root: Node3D) -> void:
	var groups := {}
	rng.seed = 28571
	for i in 920:
		var x := rng.randf_range(-48,48)
		var z := rng.randf_range(-57,57)
		var p := Vector2(x,z)
		var dist := _river_distance(p)
		if dist < 2.4: continue
		# Conserver l'ensemble des clairières à l'âge V, y compris les rues futures.
		var reserve := false
		for zone: Array in Plan.UNLOCK_ZONES:
			var r: Rect2 = zone[1]
			if r.grow(.5).has_point(p):
				reserve = true
				break
		if reserve or (absf(x)<3.1 and z>-7 and z<37): continue
		var clump := sin(x*.23+z*.35)+cos(z*.31-x*.17)
		if clump < -.25 or (absf(x)<23.5 and z>-32 and z<36 and clump<.88): continue
		# Les silhouettes proches du bourg sont feuillues, les conifères marquent les crêtes.
		var g := _grove(root,groups,p)
		var pos := Vector3(x,height_at(x,z),z)-g.position
		tree(g,pos,rng.randf_range(1.4,3.8),clump>.49,rng.randi_range(0,4))
	for point: Vector2 in [Vector2(-3.3,-4.8),Vector2(-3.65,-3.3),Vector2(3.55,-4.1),Vector2(-3.37,0),Vector2(3.45,-1.2)]:
		var g := _grove(root,groups,point)
		tree(g,Vector3(point.x,.0,point.y)-g.position,rng.randf_range(1.5,2.05),false,rng.randi_range(0,2))
	for j in range(1,RIVER.size()):
		var a: Vector2 = RIVER[j-1]
		var b: Vector2 = RIVER[j]
		if absf(a.x)>48 or absf(a.y)>55: continue
		var along := (b-a).normalized()
		var lateral := Vector2(-along.y,along.x)
		for i in ceili(a.distance_to(b)*1.5):
			var p := a.lerp(b,rng.randf())+lateral*rng.randf_range(-2.2,2.2)
			if absf(p.x)<1.5 and absf(p.y-26.8)<3: continue
			var g := _grove(root,groups,p)
			var y := height_at(p.x,p.y)
			var pos := Vector3(p.x,maxf(y,-.39),p.y)-g.position
			if y<-.48:
				var glint := m._box(g,pos,Vector3(.024,.012,rng.randf_range(.27,.75)),"#89aaa4")
				glint.rotation.y = atan2(along.x,along.y)
			else:
				m._solid(g,pos,Vector3(.41,.37,.48)*rng.randf_range(.65,1.4),"#8c9084",6)

# Des rectangles à coordonnées centimétriques décrivent rues et places sans raccord flottant.
# La grille de leurs arêtes produit une chaussée continue et ses seules bordures extérieures.
func _streets(rank: int) -> Array:
	var paths := [
		[Rect2(-2.95,-1.96,5.90,3.98),2],
		[Rect2(-.86,1.9,1.72,4.7),1],
		[Rect2(-3.65,4.62,7.30,1.34),1],
	]
	if rank>=2:
		paths.append_array([
			[Rect2(-11.8,4.62,22.3,1.34),1],
			[Rect2(10.0,2.0,7.85,6.25),2],
			[Rect2(17.8,6.58,2.72,.96),1],
		])
	if rank>=3:
		paths.append_array([
			[Rect2(-22.5,4.62,12.0,1.34),1],
			[Rect2(-16.67,4.8,1.34,15.87),1],
			[Rect2(-22.5,12.33,37.36,1.34),1],
			[Rect2(-22.5,19.33,7.17,1.34),1],
			[Rect2(-22.5,4.87,1.12,15.80),1],
			[Rect2(-.86,5.9,1.72,14.77),1],
			[Rect2(13.45,8.15,1.41,5.52),1],
		])
	if rank>=4:
		paths.append_array([
			[Rect2(-6.62,-25.6,1.24,30.89),1],
			[Rect2(-18.8,-25.60,13.2,1.20),1],
			[Rect2(-14.55,-32.60,1.10,7.7),1],
			[Rect2(-18.5,-32.60,10.15,1.1),1],
			[Rect2(-6.1,-16.67,22.27,1.34),1],
			[Rect2(14.83,-16.50,1.34,18.65),1],
			[Rect2(-6.1,-8.60,21.6,1.20),1],
		])
	if rank>=5:
		paths.append_array([
			[Rect2(-16.4,19.33,40.86,1.34),1],
			[Rect2(23.12,5.0,1.34,15.5),1],
			[Rect2(17.80,6.58,6.66,.96),1],
			[Rect2(-.86,20.45,1.72,15.22),1],
			[Rect2(-15.4,34.33,33.85,1.34),1],
		])
	return paths

func _deck(root: Node3D, x: float, z: float, w: float, d: float, kind: int) -> void:
	var nx := ceili(w/7.8)
	var nz := ceili(d/7.8)
	for i in nx:
		for j in nz:
			var size := Vector3(w/nx,.13,d/nz)
			var pos := Vector3(x+(i+.5)*size.x,-.012,z+(j+.5)*size.z)
			var part := m._box(root,pos,size,"#958981")
			part.material_override = square if kind==2 else street

func _curb(root: Node3D, fixed: float, a: float, b: float, horizontal: bool, rank: int) -> void:
	if b-a<.08: return
	var gaps := []
	for id: String in Plan.SITES:
		var s: Array = Plan.SITES[id]
		if s[1]>rank: continue
		var point: Vector2 = s[0]
		var side := Vector2(sin(deg_to_rad(s[2])),cos(deg_to_rad(s[2])))
		var threshold := point+side*1.05
		if horizontal and absf(threshold.y-fixed)<.32 and absf(side.y)>.9:
			gaps.append(point.x)
		elif not horizontal and absf(threshold.x-fixed)<.32 and absf(side.x)>.9:
			gaps.append(point.y)
	if horizontal and absf(fixed+1.96)<.01: gaps.append(0.)
	gaps.sort()
	var cursor := a
	for center: float in gaps:
		if center+.48<=cursor or center-.48>=b: continue
		_curb_stones(root,fixed,cursor,center-.48,horizontal)
		cursor=maxf(cursor,center+.48)
	_curb_stones(root,fixed,cursor,b,horizontal)

func _curb_stones(root: Node3D, fixed: float, a: float, b: float, horizontal: bool) -> void:
	if b-a<.08: return
	var count := ceili((b-a)/1.44)
	for i in count:
		var length := (b-a)/count
		var u := a+(i+.5)*length
		var p := Vector3(u,.057,fixed) if horizontal else Vector3(fixed,.057,u)
		var size := Vector3(length-.017,.087,.13) if horizontal else Vector3(.13,.087,length-.017)
		m._box(root,p,size,["#aba298","#a59d93","#b6ab98"][i%3])

static func housing_band(rank: int, population: int) -> int:
	return QUARTIERS.housing_band(rank,population)

func road_network(paving: Node3D, masonry: Node3D, rank: int, population: int = 192, housing: Node3D = null) -> void:
	var paths := _streets(rank)
	var xs: Array[int] = []
	var zs: Array[int] = []
	for row: Array in paths:
		var r: Rect2 = row[0]
		for v in [roundi(r.position.x*100),roundi(r.end.x*100)]:
			if not xs.has(v): xs.append(v)
		for v in [roundi(r.position.y*100),roundi(r.end.y*100)]:
			if not zs.has(v): zs.append(v)
	xs.sort()
	zs.sort()
	var cells := {}
	for j in zs.size()-1:
		for i in xs.size()-1:
			var mid := Vector2(xs[i]+xs[i+1],zs[j]+zs[j+1])*.005
			var mat := 0
			for row: Array in paths:
				var r: Rect2 = row[0]
				if r.has_point(mid): mat = maxi(mat,row[1])
			if mat: cells[Vector2i(i,j)] = mat
	var used := {}
	for cell: Vector2i in cells:
		if used.has(cell): continue
		var end_x := cell.x+1
		while cells.get(Vector2i(end_x,cell.y),0)==cells[cell] and not used.has(Vector2i(end_x,cell.y)):
			end_x+=1
		var end_z := cell.y
		var extend := true
		while extend:
			for i in range(cell.x,end_x):
				if cells.get(Vector2i(i,end_z),0)!=cells[cell] or used.has(Vector2i(i,end_z)):
					extend=false
					break
			if extend:
				for i in range(cell.x,end_x): used[Vector2i(i,end_z)] = true
				end_z+=1
		_deck(paving,xs[cell.x]*.01,zs[cell.y]*.01,(xs[end_x]-xs[cell.x])*.01,(zs[end_z]-zs[cell.y])*.01,cells[cell])
	for horizontal: bool in [true,false]:
		var across: Array[int] = xs if horizontal else zs
		var along: Array[int] = zs if horizontal else xs
		for j in along.size():
			var run := -1
			for i in across.size():
				var p := Vector2i(i,j) if horizontal else Vector2i(j,i)
				var previous := p-(Vector2i.DOWN if horizontal else Vector2i.RIGHT)
				var exposed := cells.has(p)!=cells.has(previous)
				if exposed and run<0: run=i
				if not exposed and run>=0:
					_curb(masonry,along[j]*.01,across[run]*.01,across[i]*.01,horizontal,rank)
					run=-1
	parvis_gardens(masonry)
	for x: float in [-2.81,2.81]: lamp(masonry,x,1.79)
	for i in 3:
		m._box(masonry,Vector3(0,.028+i*.034,-1.64-i*.15),Vector3(2.13,.08,.19),"#b9ad9c")
	for p: Vector2 in [Vector2(-3.49,4.53),Vector2(3.49,6.05)]: lamp(masonry,p.x,p.y)
	if rank>=2:
		for p: Vector2 in [Vector2(-10.9,6.12),Vector2(6.6,4.45),Vector2(10.21,2.15),Vector2(17.55,7.94)]:
			lamp(masonry,p.x,p.y)
	if rank>=3:
		for p: Vector2 in [Vector2(-16.93,6.21),Vector2(-15.1,13.9),Vector2(-21.61,19.11),Vector2(-.99,13.89),Vector2(12.99,12.1)]:
			lamp(masonry,p.x,p.y)
	if rank>=4:
		for p: Vector2 in [Vector2(-6.91,-8.85),Vector2(14.56,-15.08),Vector2(3.8,-8.81)]:
			lamp(masonry,p.x,p.y)
	if rank>=5:
		_bridge(masonry)
	borough.populate(masonry,rank,paths,population,housing)

func _bridge(root: Node3D) -> void:
	for side: float in [-1,1]:
		var x := side*.94
		m._box(root,Vector3(x,.23,26.8),Vector3(.18,.45,5.95),"#8e8984")
		m._box(root,Vector3(x,.49,26.8),Vector3(.25,.095,5.95),"#b9aa96")
		for z: float in [23.86,26.8,29.74]:
			m._box(root,Vector3(x,-.02,z),Vector3(.39,1.38,.40),"#a1958b")
			m._box(root,Vector3(x,.7,z),Vector3(.44,.12,.43),"#c3b39a")
	lamp(root,-.98,23.42)
	lamp(root,.98,30.18)

func parvis_gardens(root: Node3D) -> void:
	for side: float in [-1,1]:
		for i in 5:
			var x := side*(.93+i*.39)
			m._box(root,Vector3(x,.17,-1.69),Vector3(.38,.31,.31),"#8f8985")
			m._box(root,Vector3(x,.33,-1.68),Vector3(.40,.062,.36),"#b9ae98")
			for j in 2:
				m._solid(root,Vector3(x+j*.09,.36,-1.99),Vector3(.41,.36,.33),"#526c61",7)
				m._solid(root,Vector3(x+j*.11,.57,-1.98),Vector3(.08,.15,.07),"#a78eae",6)
		var x := side*2.56
		m._cylinder(root,Vector3(x,.68,-1.71),.034,.058,1.30,"#725c53",8)
		m._box(root,Vector3(x+side*.17,1.29,-1.71),Vector3(.4,.055,.06),"#b7a079")
		m._box(root,Vector3(x+side*.24,1.04,-1.71),Vector3(.27,.44,.036),"#627d87")
		m._box(root,Vector3(x+side*.24,.92,-1.68),Vector3(.10,.10,.018),"#e9c07d").rotation.z=.785

func lamp(root: Node3D, x: float, z: float) -> void:
	var p := Vector3(x,0,z)
	m._cylinder(root,p+Vector3.UP*.13,.105,.15,.26,"#8d8279",8)
	m._cylinder(root,p+Vector3.UP*.54,.044,.061,.9,"#594e52",8)
	m._box(root,p+Vector3(.095,.92,0),Vector3(.25,.055,.06),"#5d5050")
	p.x+=.18
	m._cylinder(root,p+Vector3.UP*.78,.118,.074,.20,"#ffcc7c",4,true).rotation.y=PI/4
	m._cylinder(root,p+Vector3.UP*.915,.036,.16,.095,"#524e5b",4).rotation.y=PI/4
	m._cylinder(root,p+Vector3.UP*.66,.108,.053,.055,"#605256",4).rotation.y=PI/4


