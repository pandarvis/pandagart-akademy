extends Node3D
## Trois géométries opaques partagées. Les volutes translucides ont leur propre passe.
const Plan = preload("res://ville/plan.gd")
const Plots = preload("res://ville/parcelles.gd")
const BOX := 0
const ROUND := 1
const DRUM := 2
const VAPOR := 3
const OAK := "#a37d58"
const WOOD := "#685247"
const IRON := "#505666"
const BRASS := "#ceaa70"

enum Motion { STILL, WHEEL, SAW, SMOKE, EXHAUST, STEAM, STRIKE, EMBER, DROP, LAMP, GLASS, BOUGH, BIRD, HAMMER, LOAD, ROPE, BEE, SCALE_BEAM, PAGE, SKY_DIAL }

class Station:
	var frame: Transform3D
	var radius: float
	var limit: float
	var working: bool
	var joints: Array[Joint] = []

class Joint:
	var origin: Transform3D
	var motion: Motion
	var phase: float
	var pieces: Array[Piece] = []

class Piece:
	var kind: int
	var pose: Transform3D
	var color: Color

var stations: Array[Station] = []
var pools: Array[MultiMesh] = []
var capacities := PackedInt32Array([0,0,0,0])
var used := PackedInt32Array([0,0,0,0])
var previous_view := Transform3D()
var previous_width := -1.0
var previous_height := -1.0
var previous_tick := -1
var visible_stations := 0

func _init() -> void:
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """shader_type spatial;
	render_mode specular_disabled;
	void fragment() {
		ALBEDO = COLOR.rgb;
		ROUGHNESS = 1.0;
		EMISSION = COLOR.rgb * COLOR.a * 0.75;
	}"""
	var blob := SphereMesh.new()
	blob.radial_segments = 7
	blob.rings = 2
	var drum := CylinderMesh.new()
	drum.height = 1.0
	drum.radial_segments = 12
	drum.rings = 0
	var mist := ShaderMaterial.new()
	mist.shader = Shader.new()
	mist.shader.code = """shader_type spatial;
	render_mode unshaded, shadows_disabled, depth_draw_never;
	void fragment() {
		float rim = smoothstep(0.05, 0.9, abs(dot(normalize(NORMAL), normalize(VIEW))));
		ALBEDO = COLOR.rgb;
		ALPHA = COLOR.a * rim;
	}"""
	for shape: Mesh in [BoxMesh.new(),blob,drum,blob]:
		var pool := MultiMesh.new()
		pool.transform_format = MultiMesh.TRANSFORM_3D
		pool.use_colors = true
		pool.mesh = shape
		var draw := MultiMeshInstance3D.new()
		draw.multimesh = pool
		draw.material_override = mist if pools.size()==VAPOR else material
		draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		draw.add_to_group("mobile_city")
		add_child(draw)
		pools.append(pool)

func _station(at: Transform3D, radius: float, limit := 19.0, working := true) -> Station:
	var site := Station.new()
	site.frame = at
	var scale_axes := at.basis.get_scale().abs()
	site.radius = radius * scale_axes[scale_axes.max_axis_index()]
	site.limit = limit
	site.working = working
	stations.append(site)
	return site

func _joint(site: Station, at: Vector3, motion := Motion.STILL, phase := 0.0) -> Joint:
	var joint := Joint.new()
	joint.origin = site.frame.translated_local(at)
	joint.motion = motion
	joint.phase = phase
	site.joints.append(joint)
	return joint

func _piece(joint: Joint, kind: int, at: Vector3, size: Vector3, tint: String,
		rotation := Vector3.ZERO, glow := 0.0) -> void:
	var piece := Piece.new()
	piece.kind = kind
	piece.pose = Transform3D(Basis.from_euler(rotation).scaled_local(size),at)
	piece.color = Color(tint)
	piece.color.a = glow
	joint.pieces.append(piece)
	capacities[kind] += 1

func _frame(at: Vector3, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP,yaw),at)

func configure(rank: int, levels: Dictionary, producing: Dictionary = {}) -> void:
	stations.clear()
	capacities.fill(0)
	previous_width = -1.0
	_fountain()
	for point: Vector3 in [Vector3(-3.37,0,0),Vector3(3.45,0,-1.2),Vector3(-3.65,0,-3.3)]:
		_branch(point)
	for point: Vector2 in [Vector2(-2.81,1.79),Vector2(2.81,1.79),Vector2(-3.49,4.53),Vector2(3.49,6.05)]:
		_lamp(point)
	_birds(Vector3(0,3.8,-3.2))
	if rank >= 2:
		_lamp(Vector2(17.55,7.94))
		# La cheminée du logis marchand est décalée vers l'arrière du faîte.
		_plume(_frame(Vector3(5.09+.30*1.40,2.19,3.57-1.55*.25)),Motion.SMOKE,"#bec2b9",true)
	if rank >= 3:
		_lamp(Vector2(-16.93,6.21))
		_lamp(Vector2(-21.61,19.11))
		_birds(Vector3(-21.8,2.9,22.0))
		var quay := _frame(Vector3(-23.10,.40,22.05),-1.05)
		_waterwheel(quay,levels.get("estacade",0)>0 and producing.get("estacade",true))
	for id: String in Plan.SITES:
		var spec: Array = Plan.SITES[id]
		if int(spec[1]) > rank: continue
		var level := int(levels.get(id,0))
		var plot := _frame(Plan.location(id),deg_to_rad(spec[2]))
		if level == -1:
			_builder(plot)
		if level <= 0: continue
		var model := plot.translated_local(Vector3(0,.049,-.04)).scaled_local(Plots.model_scale(level))
		var running: bool = producing.get(id,true)
		match spec[4]:
			"bois": _saw(model,running)
			"scierie":
				var axle := model.translated_local(Vector3(.39,.60,-.52))
				_waterwheel(axle.scaled_local(Vector3.ONE*(.52/.82)),running,false)
			"serre": _greenhouse(model,running)
			"atelier":
				var outlet := Vector3(.65,1.46,-.17) if level == 1 else Vector3(.90,1.33,-.07)
				_plume(model.translated_local(outlet),Motion.STEAM,"#a4d3c7",running)
			"forge":
				var w := 1.24+.11*mini(level-1,2)
				var top := .93+.14*(level-1)+1.29+(.22 if level==5 else .06)
				_plume(model.translated_local(Vector3(-w*.36,top,-.57)),Motion.EXHAUST,"#d1c5ba",running)
				_blacksmith(model,running)
			"carriere": _quarry(model,running)
			"jardin", "grenier", "marche", "bibliotheque", "observatoire":
				_civic(model,spec[4],level,running)
			"maison": _plume(model.translated_local(Vector3(-.35,1.56+.14*(level-1),-.19)),Motion.SMOKE,"#bcc0b5",true)
	for k in pools.size():
		pools[k].instance_count = capacities[k]
		pools[k].visible_instance_count = 0

func _fountain() -> void:
	var basin := _station(_frame(Plan.PLAZA+Vector3.UP*.75),1.2,21)
	# Quatre filets quittent la vasque supérieure et retombent dans le bassin de pierre.
	for i in 4:
		var angle := TAU*i/4+.22
		var direction := Vector3(cos(angle),0,sin(angle))
		for k in 3:
			var drop := _joint(basin,direction*.165,Motion.DROP,k/3.+i*.07)
			drop.origin.basis = Basis(Vector3.UP,-angle)
			_piece(drop,ROUND,Vector3.ZERO,Vector3(.080,.107,.079),"#a7ded9",Vector3.ZERO,.40)

func _branch(at: Vector3) -> void:
	var site := _station(_frame(at+Vector3.UP*.83,at.z*.46),1.5,17)
	var twig := _joint(site,Vector3.ZERO,Motion.BOUGH,at.x)
	_piece(twig,BOX,Vector3(.22,.15,0),Vector3(.59,.078,.073),WOOD,Vector3(0,0,.54))
	_piece(twig,ROUND,Vector3(.49,.29,.04),Vector3(.47,.35,.37),"#748d70")
	_piece(twig,ROUND,Vector3(.64,.36,-.04),Vector3(.32,.23,.26),"#879875")

func _lamp(point: Vector2) -> void:
	var site := _station(_frame(Vector3(point.x+.18,.78,point.y)),.23,16)
	var wick := _joint(site,Vector3.ZERO,Motion.LAMP,point.x*.8)
	_piece(wick,ROUND,Vector3.ZERO,Vector3(.175,.116,.175),"#ffda88",Vector3.ZERO,1.0)

func _birds(at: Vector3) -> void:
	var site := _station(_frame(at),4.0,21)
	for i in 2:
		var bird := _joint(site,Vector3(.60*i,.22*i,-.37*i),Motion.BIRD,i*.65)
		_piece(bird,ROUND,Vector3.ZERO,Vector3(.075,.070,.26),"#545b63")
		# La première pièce est le corps. Chaque aile pivote à l'épaule.
		for side: float in [-1,1]:
			_piece(bird,ROUND,Vector3(side*.142,0,.018),Vector3(.34,.053,.126),"#66717a",Vector3(0,side*.26,0))

func _plume(at: Transform3D, motion: Motion, tint: String, running: bool) -> void:
	var site := _station(at,2.5 if motion==Motion.EXHAUST else 1.6,22,running)
	for i in 3:
		var puff := _joint(site,Vector3.ZERO,motion,i/3.)
		# Deux filaments légèrement arqués forment une volute qui se dissipe en s'étirant.
		_piece(puff,VAPOR,Vector3.ZERO,Vector3(.19,.42,.18),tint,Vector3(0,0,-.54),.62)
		_piece(puff,VAPOR,Vector3(.103,.13,0),Vector3(.25,.15,.13),tint,Vector3(0,0,.24),.46)

func _blacksmith(at: Transform3D, running: bool) -> void:
	# Origine sur la table de l'enclume. Le forgeron frappe le lopin chauffé.
	var site := _station(at.translated_local(Vector3(.55,.817,-.27)),1.6,20,running)
	var body := _joint(site,Vector3(.34,-.71,-.19))
	for side: float in [-1,1]:
		_piece(body,BOX,Vector3(side*.072,.10,0),Vector3(.112,.21,.15),"#4c5153")
	_piece(body,ROUND,Vector3(0,.35,0),Vector3(.30,.39,.23),"#866653")
	_piece(body,BOX,Vector3(-.047,.33,.079),Vector3(.21,.29,.072),"#695345")
	_piece(body,ROUND,Vector3(0,.64,0),Vector3(.20,.22,.21),"#c59e83")
	_piece(body,ROUND,Vector3(.015,.71,-.022),Vector3(.217,.116,.206),"#6c5347")
	var hammer := _joint(site,Vector3(.29,.12,-.06),Motion.STRIKE)
	_piece(hammer,BOX,Vector3(-.14,.033,.026),Vector3(.31,.045,.052),OAK,Vector3(0,0,-.17))
	_piece(hammer,ROUND,Vector3(-.052,.014,0),Vector3(.12,.10,.10),"#bd9076")
	_piece(hammer,BOX,Vector3(-.31,.055,.06),Vector3(.12,.12,.19),IRON)
	if running:
		var blank := _joint(site,Vector3.ZERO)
		_piece(blank,BOX,Vector3.UP*.025,Vector3(.27,.055,.080),"#ff9b55",Vector3(0,.14,0),.9)
	for i in 4:
		var spark := _joint(site,Vector3.ZERO,Motion.EMBER,float(i))
		_piece(spark,ROUND,Vector3.ZERO,Vector3(.074,.143,.074),"#ffce78",Vector3.ZERO,1.0)

func _greenhouse(at: Transform3D, running: bool) -> void:
	var site := _station(at,2.1,19,running)
	var windows := _joint(site,Vector3.ZERO,Motion.GLASS)
	for side: float in [-1,1]:
		for bay: float in [-.355,.355]:
			var a := PI*(3.5 if side>0 else 6.5)/10.
			var pane := Vector3(.83*cos(a),.69+.83*sin(a),bay)
			_piece(windows,BOX,pane,Vector3(.19,.012,.59),"#9edfc2",Vector3(0,0,a+PI*.5),.9)

func _saw(at: Transform3D, running: bool) -> void:
	var site := _station(at.translated_local(Vector3(.29,.44,.82)),1.0,20,running)
	var stand := _joint(site,Vector3.ZERO)
	_piece(stand,BOX,Vector3(0,-.17,.03),Vector3(.49,.09,.19),WOOD)
	for x: float in [-.18,.18]:
		_piece(stand,BOX,Vector3(x,-.29,.03),Vector3(.074,.27,.15),OAK)
	var blade := _joint(site,Vector3.ZERO,Motion.SAW)
	_piece(blade,DRUM,Vector3.ZERO,Vector3(.46,.052,.46),"#929fa3",Vector3(PI*.5,0,0))
	for i in 10:
		var a := i*TAU/10
		var radial := Vector3(cos(a),sin(a),0)
		_piece(blade,BOX,radial*.229,Vector3(.073,.073,.040),"#cbd2c7",Vector3(0,0,a+.28))
	for i in 3:
		var a := i*TAU/3+.26
		_piece(blade,ROUND,Vector3(.126*cos(a),.126*sin(a),.029),Vector3(.053,.039,.014),IRON)
	_piece(blade,DRUM,Vector3(0,0,.037),Vector3(.107,.067,.107),BRASS,Vector3(PI*.5,0,0))

func _waterwheel(at: Transform3D, running: bool, on_quay := true) -> void:
	var site := _station(at,2.1,24,running)
	var mount := _joint(site,Vector3.ZERO)
	# Le palier porte sur le ponton de l'Estacade. L'arbre traverse la roue jusqu'au quai.
	if on_quay:
		_piece(mount,BOX,Vector3(0,-.36,-.82),Vector3(.22,.94,.20),WOOD)
	_piece(mount,DRUM,Vector3(0,0,-.36),Vector3(.20,1.10,.20),WOOD,Vector3(PI*.5,0,0))
	var wheel := _joint(site,Vector3.ZERO,Motion.WHEEL)
	for i in 12:
		var a := TAU*i/12
		var radial := Vector3(cos(a),sin(a),0)
		for side: float in [-1,1]:
			_piece(wheel,BOX,radial*.71+Vector3.BACK*side*.17,Vector3(.092,.42,.071),OAK,Vector3(0,0,a))
		_piece(wheel,BOX,radial*.82,Vector3(.20,.083,.47),"#c19c6e",Vector3(0,0,a-.20))
	for i in 4:
		_piece(wheel,BOX,Vector3.ZERO,Vector3(1.48,.085,.14),WOOD,Vector3(0,0,PI*i/4))
	_piece(wheel,DRUM,Vector3.ZERO,Vector3(.29,.57,.29),BRASS,Vector3(PI*.5,0,0))

func _quarry(at: Transform3D, running: bool) -> void:
	var site := _station(at.translated_local(Vector3(-.66,1.22,.63)),1.6,18,running)
	var jib := _joint(site,Vector3.ZERO)
	_piece(jib,BOX,Vector3(-.035,0,-.41),Vector3(.102,.11,.99),OAK)
	_piece(jib,BOX,Vector3(-.035,-.26,-.43),Vector3(.070,.075,.94),WOOD,Vector3(-.57,0,0))
	_piece(jib,DRUM,Vector3.ZERO,Vector3(.18,.14,.18),IRON,Vector3(0,0,PI*.5))
	var cord := _joint(site,Vector3.ZERO,Motion.ROPE)
	_piece(cord,BOX,Vector3.DOWN*.5,Vector3(.025,1,.025),"#d0b38b")
	var block := _joint(site,Vector3.ZERO,Motion.LOAD)
	_piece(block,BOX,Vector3.DOWN*.09,Vector3(.29,.18,.27),"#b9b9ae")
	for side: float in [-1,1]:
		_piece(block,BOX,Vector3(side*.082,-.024,0),Vector3(.038,.061,.30),WOOD)

func _civic(at: Transform3D, kind: String, level: int, running: bool) -> void:
	var site := _station(at,2.15,17,running)
	match kind:
		"jardin":
			for i in 3:
				var insect := _joint(site,Vector3((i-1)*.34,.48,.19),Motion.BEE,i*1.8)
				_piece(insect,ROUND,Vector3.ZERO,Vector3(.13,.078,.09),"#d9b469")
				_piece(insect,ROUND,Vector3(0,.048,0),Vector3(.075,.034,.15),"#e2ddc7")
		"grenier":
			# Palan à sacs, sur le côté libre du silo, au-dessus du seuil.
			var sheave := Vector3(.66,1.06,.53)
			var stand := _joint(site,sheave)
			_piece(stand,BOX,Vector3(-.23,-.47,-.15),Vector3(.091,1.02,.089),WOOD)
			_piece(stand,BOX,Vector3(-.10,0,-.06),Vector3(.35,.085,.085),OAK,Vector3(0,-.50,0))
			var cord := _joint(site,sheave,Motion.ROPE)
			_piece(cord,BOX,Vector3.DOWN*.5,Vector3(.027,1,.027),WOOD)
			var sack := _joint(site,sheave,Motion.LOAD)
			_piece(sack,ROUND,Vector3.DOWN*.11,Vector3(.29,.33,.23),"#c4a676")
			_piece(sack,DRUM,Vector3.UP*.016,Vector3(.13,.055,.13),WOOD)
		"marche":
			var base := _joint(site,Vector3(.48,.57,.72))
			_piece(base,BOX,Vector3.UP*.22,Vector3(.05,.46,.05),BRASS)
			var balance := _joint(site,Vector3(.48,1.00,.72),Motion.SCALE_BEAM)
			_piece(balance,BOX,Vector3.ZERO,Vector3(.54,.048,.045),BRASS)
			for side: float in [-1,1]:
				_piece(balance,BOX,Vector3(side*.225,-.10,0),Vector3(.021,.19,.021),BRASS)
				_piece(balance,ROUND,Vector3(side*.225,-.195,0),Vector3(.20,.057,.18),"#baa372")
		"bibliotheque":
			# Le pupitre des niveaux II–V porte déjà le livre ouvert.
			if level == 1:
				var desk := _joint(site,Vector3(0,0,-.78))
				_piece(desk,BOX,Vector3.UP*.28,Vector3(.20,.56,.20),WOOD)
				_piece(desk,BOX,Vector3.UP*.59,Vector3(.66,.066,.45),WOOD)
			var page := _joint(site,Vector3(0,.68,-.78),Motion.PAGE)
			_piece(page,BOX,Vector3(.16,.008,0),Vector3(.32,.021,.40),"#e4d4a9")
			for i in 3:
				_piece(page,BOX,Vector3(.15,.021,(i-1)*.065),Vector3(.22,.009,.017),"#a3987d")
		"observatoire":
			# Alidade de la lunette, avec un contrepoids opposé au viseur.
			var pivot := _joint(site,Vector3(.65,.09,.49))
			_piece(pivot,DRUM,Vector3.UP*.27,Vector3(.12,.54,.12),BRASS)
			_piece(pivot,DRUM,Vector3.UP*.56,Vector3(.48,.055,.48),IRON)
			var dial := _joint(site,Vector3(.65,.69,.49),Motion.SKY_DIAL)
			_piece(dial,BOX,Vector3.ZERO,Vector3(.49,.067,.068),BRASS,Vector3(0,0,.24))
			_piece(dial,ROUND,Vector3(-.21,-.055,0),Vector3(.136,.134,.134),WOOD)
			_piece(dial,DRUM,Vector3(.20,.053,0),Vector3(.12,.10,.12),BRASS,Vector3(0,0,PI*.42))

func _builder(at: Transform3D) -> void:
	# Une poulie fixée au montant de la cour lève un petit paquet de planches.
	var lift := _station(at.translated_local(Vector3(.53,1.52,-.38)),1.6,20)
	var jib := _joint(lift,Vector3.ZERO)
	_piece(jib,BOX,Vector3(.39,-.10,-.23),Vector3(.080,.47,.080),OAK)
	_piece(jib,BOX,Vector3(.195,0,-.115),Vector3(.54,.080,.09),OAK,Vector3(0,.53,0))
	_piece(jib,DRUM,Vector3.ZERO,Vector3(.14,.08,.14),IRON,Vector3(0,0,PI*.5))
	var rope := _joint(lift,Vector3.ZERO,Motion.ROPE)
	_piece(rope,BOX,Vector3.DOWN*.5,Vector3(.032,1,.032),"#d0b38b")
	var boards := _joint(lift,Vector3.ZERO,Motion.LOAD)
	_piece(boards,BOX,Vector3.DOWN*.06,Vector3(.46,.13,.18),"#bb8d58")
	for x: float in [-.13,.13]:
		_piece(boards,BOX,Vector3(x,-.06,0),Vector3(.032,.15,.19),WOOD)
	var site := _station(at.translated_local(Vector3(-.68,.06,.88)),1.65,21)
	var body := _joint(site,Vector3.ZERO)
	for x: float in [-.082,.082]:
		_piece(body,BOX,Vector3(x,.098,-.04),Vector3(.099,.19,.14),"#4c5153")
	_piece(body,ROUND,Vector3(0,.29,-.06),Vector3(.30,.34,.20),"#728b86")
	_piece(body,BOX,Vector3(0,.27,.014),Vector3(.17,.21,.067),"#a57850")
	_piece(body,ROUND,Vector3(0,.52,-.045),Vector3(.182,.196,.18),"#c09a79")
	_piece(body,ROUND,Vector3(0,.59,-.068),Vector3(.22,.11,.21),"#8c624b")
	var arm := _joint(site,Vector3(.143,.402,-.047),Motion.HAMMER)
	_piece(arm,BOX,Vector3(0,-.038,.077),Vector3(.084,.085,.18),"#728b86",Vector3(.31,0,0))
	_piece(arm,ROUND,Vector3(0,-.063,.16),Vector3(.089,.087,.092),"#c09a79")
	_piece(arm,BOX,Vector3(0,.061,.188),Vector3(.041,.29,.047),OAK,Vector3(.17,0,0))
	_piece(arm,BOX,Vector3(0,.193,.21),Vector3(.105,.087,.19),IRON)

## Aucune horloge interne. Les caméras immobiles ne mettent à jour qu'à 24 Hz.
func sample(t: float, camera: Camera3D, width: float, active: bool) -> void:
	# Le seuil de sortie du plan est aussi sa limite pendant l'hystérésis du zoom.
	if width >= 22.0 or camera == null:
		if visible:
			used.fill(0)
			for pool in pools: pool.visible_instance_count = 0
		visible = false
		visible_stations = 0
		previous_width = -1
		return
	var tick := floori(t*24) if active else -1
	var view := camera.global_transform
	var height := camera.size
	if previous_tick == tick and previous_view == view and previous_width == width and previous_height == height:
		return
	previous_tick = tick
	previous_view = view
	previous_width = width
	previous_height = height
	visible = true
	visible_stations = 0
	used.fill(0)
	for site in stations:
		if width > site.limit: continue
		var offset := site.frame.origin-view.origin
		if absf(offset.dot(view.basis.x)) > width*.5+site.radius: continue
		if absf(offset.dot(view.basis.y)) > height*.5+site.radius: continue
		var depth := -offset.dot(view.basis.z)
		if depth+site.radius < camera.near or depth-site.radius > camera.far: continue
		visible_stations += 1
		for joint in site.joints:
			_sample_joint(joint,t,active and site.working)
	for k in pools.size():
		pools[k].visible_instance_count = used[k]

func _sample_joint(joint: Joint, t: float, running: bool) -> void:
	var clock := t if running else 0.0
	var pose := joint.origin
	var p := joint.phase
	var intensity := 1.0
	var opacity := 1.0
	var flap := 0.0
	match joint.motion:
		Motion.WHEEL: pose = pose.rotated_local(Vector3.BACK,clock*.67)
		Motion.SAW: pose = pose.rotated_local(Vector3.BACK,clock*5.7)
		Motion.HAMMER: pose = pose.rotated_local(Vector3.RIGHT,.16+1.14*pow(.5+.5*cos(clock*4.9),2.1))
		Motion.STRIKE: pose = pose.rotated_local(Vector3.BACK,-.28+.84*cos(TAU*clock/1.10))
		Motion.SCALE_BEAM: pose = pose.rotated_local(Vector3.BACK,.24*sin(clock*1.65))
		Motion.PAGE: pose = pose.rotated_local(Vector3.BACK,.18+2.50*pow(.5-.5*cos(clock*1.21),3.0))
		Motion.SKY_DIAL: pose = pose.rotated_local(Vector3.UP,clock*.68)
		Motion.BEE:
			if not running: return
			pose = pose.translated_local(Vector3(.21*cos(clock*2+p),.13*sin(clock*2.7+p),.34*sin(clock*1.7+p)))
		Motion.BOUGH: pose = pose.rotated_local(Vector3.BACK,.08*sin(clock*1.8+p)+.045*sin(clock*3.1+p))
		Motion.SMOKE, Motion.EXHAUST, Motion.STEAM:
			if not running: return
			var steam := joint.motion == Motion.STEAM
			var q := fposmod(clock*(.63 if steam else .36)+p,1.0)
			var rise := 1.35 if joint.motion==Motion.EXHAUST else (.74 if steam else 1.02)
			var drift := (.30*q+.75*q*q) if joint.motion==Motion.EXHAUST else .39*q*q
			var size := .82 if steam else 1.0
			pose = pose.translated_local(Vector3(drift,.09+q*rise,.083*sin(q*TAU)))
			pose = pose.rotated_local(Vector3.BACK,-.24*q)
			pose = pose.scaled_local(Vector3.ONE*size*(.40+.84*q))
			opacity = smoothstep(0,.12,q)*(1.-smoothstep(.62,1.,q))
		Motion.EMBER:
			if not running: return
			var q := fposmod(clock-.010*p,1.10)/.38
			if q>=1.0: return
			var direction := Vector3(cos(p*1.62+.3),0,sin(p*1.62+.3))
			pose = pose.translated_local(direction*(.45+.10*p)*q+Vector3.UP*(.83+.11*p)*q*(1.9-2.0*q))
			pose = pose.rotated_local(Vector3.BACK,-direction.x*(.52+q))
			pose = pose.scaled_local(Vector3.ONE*(1.-q*.72))
		Motion.DROP:
			if not running: return
			var q := fposmod(clock*1.2+p,1.)
			pose = pose.translated_local(Vector3(.29*q,.25*q-.54*q*q,0))
		Motion.LAMP: intensity = .78+.14*sin(clock*5.1+p)+.08*sin(clock*9.3-p)
		Motion.GLASS: intensity = .68+.32*sin(clock*1.9) if running else .38
		Motion.BIRD:
			if not running: return
			var angle := clock*.66+p
			pose = pose.translated_local(Vector3(2.35*sin(angle),.27*sin(2*angle),1.28*cos(angle)))
			pose = pose.rotated_local(Vector3.UP,atan2(2.35*cos(angle),-1.28*sin(angle)))
			flap = .15+.62*sin(clock*6.4+p)
		Motion.LOAD, Motion.ROPE:
			var length := .43+.24*sin(clock*1.15)
			if joint.motion == Motion.ROPE: pose = pose.scaled_local(Vector3(1,length,1))
			else: pose = pose.translated_local(Vector3.DOWN*length)
	for piece in joint.pieces:
		var local := piece.pose
		if joint.motion == Motion.BIRD and local.origin.x != 0:
			local = local.rotated(Vector3.BACK,signf(local.origin.x)*flap)
		var k := piece.kind
		var color := piece.color
		color.a *= opacity
		if intensity != 1.0:
			color = Color(color.r*intensity,color.g*intensity,color.b*intensity,color.a*intensity)
		pools[k].set_instance_transform(used[k],pose*local)
		pools[k].set_instance_color(used[k],color)
		used[k] += 1
