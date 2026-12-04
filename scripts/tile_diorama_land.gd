extends MeshInstance3D
## Une surface opaque pour le terrain, la coupe géologique et les accessoires de la parcelle.
const Mini = preload("res://scripts/map_city_model.gd")
const SOIL := {"eau":"36858e", "foret":"6f8b65", "colline":"8b956c",
	"montagne":"91938c", "plaine":"8f9e67", "lande":"95906d"}
var _surface: SurfaceTool
var _rng := RandomNumberGenerator.new()
var _top_tint := Color.WHITE
var _snow := false
var _broken := false

func build(info: Dictionary, night: float) -> void:
	_rng.seed = hash(info.id)
	_snow = info.winter
	_broken = info.damaged
	_surface = SurfaceTool.new()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Color(SOIL[info.ground])
	if _snow and info.ground != "eau":
		top = top.lerp(Color("#c6d0bc"), 0.62)
	if info.unstable:
		top = top.lerp(Color("#8d8279"), 0.52)
	_top_tint = top.lightened(.027)
	_band(Vector3(0,-0.43,0), 0.93, 1.08, 0.18, 6, Color("#555e62"))
	_band(Vector3(0,-0.25,0), 1.08, 1.13, 0.10, 6, Color("#947e69"))
	_band(Vector3(0,-0.15,0), 1.13, 1.15, 0.09, 6, Color("#797a70"))
	_band(Vector3(0,-0.06,0), 1.15, 1.14, 0.035, 6, info.tint)
	_band(Vector3(0,-0.025,0), 1.14, 1.13, 0.06, 6, top)
	if not info.city.is_empty():
		var city := Mini.new()
		add_child(city)
		city.name = "Ville"
		city.position.y = 0.036
		city.build(info.city)
		city.climate(night)
	else:
		_terrain(info, top)
		if not String(info.building).is_empty():
			_building(info.building, info.level)
		if info.damaged:
			for i in 6:
				_rock(Vector3(0.25 + 0.29 * _rng.randf(),0.05,0.11+0.28*_rng.randf()), 0.10, Color("#625f55"))
	if not info.troops.is_empty():
		for i in mini(2, info.troops.size()):
			_company(info.troops[i], Vector3(-0.15+i*0.52,0.04,0.54-i*0.06))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.93
	_surface.set_material(mat)
	_surface.index()
	mesh = _surface.commit()
	_surface = null

func _terrain(info: Dictionary, top: Color) -> void:
	var ground: String = info.ground
	var resource: String = info.resource
	if ground == "eau":
		for i in 11:
			var p := _spot(0.83)
			_box(p, Vector3(_rng.randf_range(0.06,0.23),0.008,0.015), Color("#80b6b7"))
		return
	for i in (11 if ground == "foret" else 3):
		var p := _spot(0.85)
		if p.z > 0.08 and absf(p.x) < 0.55:
			p.z = -absf(p.z)
		if ground == "foret" or (_snow and i == 0):
			_tree(p, _rng.randf_range(0.31,0.76))
		else:
			_rock(p, _rng.randf_range(0.09,0.17), top.darkened(0.18))
	if ground in ["montagne", "colline"]:
		for i in 6:
			var p := Vector3(-0.56 + i * 0.21, 0.036, -0.22+_rng.randf_range(-0.12,0.12))
			var peak := _rng.randf_range(0.20,0.39) * (1.45 if ground == "montagne" else 1.0)
			_band(p, peak*0.95, peak*0.38, peak*0.74, 5, Color("#778178"))
			_band(p+Vector3.UP*peak*0.74, peak*0.38, 0.015, peak*0.39, 5, Color("#c4cbc0") if _snow else Color("#97978b"))
	if resource in ["pierre","fer","cristaux","givre_de_scories","foudre_de_veine"]:
		var ore := Color("#e1b870") if resource == "foudre_de_veine" else Color("#85b9bb")
		if resource == "pierre" or resource == "fer":
			ore = Color("#b2aca1")
		for i in 6:
			var p := Vector3(-0.48 + i*0.11,0.04,0.08+_rng.randf()*0.13)
			_rock(p, _rng.randf_range(0.10,0.19), ore.darkened(_rng.randf()*0.17))
	elif resource == "ambre_de_lisiere":
		for i in 4:
			_rock(Vector3(-0.31+i*0.10, 0.05,0.18),0.085,Color("#d49c4a"))
	elif resource in ["vivres","herbes"]:
		for i in 5:
			var p := _spot(0.67)
			_band(p,0.028,0.009,_rng.randf_range(0.05,0.10),5,Color("#9a9761"))
			if resource == "herbes":
				_rock(p+Vector3.UP*0.059,0.025,Color("#bc9bb6"))

func _building(kind: String, level: int) -> void:
	var p := Vector3(0.12,0.038,0.25)
	_contact(p,Vector2(.31,.22))
	var masonry := Color("#8e8171")
	var timber := Color("#7d5743")
	var roof := Color("#78584a") if not _broken else Color("#514b47")
	if kind == "carriere":
		_rock(p + Vector3(0,0.02,-0.08), 0.31, masonry)
		_box(p+Vector3(0,0.10,0.09), Vector3(0.23,0.21,0.07), Color("#403d38"))
		for side in [-1,1]:
			_box(p+Vector3(side*0.13,0.11,0.12),Vector3(0.045,0.23,0.055),timber)
		_box(p+Vector3(0,0.24,0.12),Vector3(0.32,0.047,0.065),timber)
		for side in [-1,1]:
			_box(p+Vector3(side*0.057,0.015,0.27),Vector3(0.017,0.02,0.31),timber)
	elif kind in ["guet","fortin"]:
		var h := 0.28+0.04*mini(level,4)
		_band(p,0.22,0.16,h,6,masonry)
		_band(p+Vector3.UP*h,0.21,0.21,0.11,6,timber)
		if not _broken:
			_band(p+Vector3.UP*(h+0.11),0.25,0.025,0.19,6,roof)
	else:
		_box(p+Vector3.UP*0.11,Vector3(0.39,0.23,0.30),Color("#cab68c"))
		for x in [-0.16,0,0.16]:
			_box(p+Vector3(x,0.11,0.153),Vector3(0.029,0.22,0.025),timber)
		var a := p+Vector3(-0.24,0.22,-0.20)
		var b := p+Vector3(0.24,0.22,-0.20)
		var c := p+Vector3(0.24,0.22,0.20)
		var d := p+Vector3(-0.24,0.22,0.20)
		var e := p+Vector3(-0.24,0.39,0)
		var f := p+Vector3(0.24,0.39,0)
		_quad(a,b,f,e,roof.darkened(.12))
		if not _broken:
			_quad(d,e,f,c,roof)
		_tri(a,e,d,timber)
		_tri(b,c,f,timber)
		if kind == "ferme":
			for i in 4:
				_box(p+Vector3(-0.40,0.012,i*0.07-0.1),Vector3(0.32,0.02,0.035),Color("#ad985e"))
		if kind == "scierie":
			for i in 3:
				_box(p+Vector3(-0.31,0.04+i*0.029,0.04),Vector3(0.08,0.052,0.32),timber.lightened(i*0.035))

func _company(group: Dictionary, p: Vector3) -> void:
	var tint: Color = group.tint
	_contact(p+Vector3(0,0,.10),Vector2(.16,.18))
	# A lone standard represents a force whose numbers the viewer cannot see.
	_box(p+Vector3.UP*0.24,Vector3(0.023,0.48,0.023),Color("#795d40"))
	_quad(p+Vector3(0,.46,0),p+Vector3(.20,.44,.03),p+Vector3(.16,.33,.02),p+Vector3(0,.34,0),tint)
	for i in clampi(group.strength, 0, 4):
		var at := p+Vector3((i%2-0.5)*0.15,0.0,0.11+floori(i/2.0)*0.15)
		_band(at,0.041,0.038,0.10,6,Color("#4f4641"))
		_band(at+Vector3.UP*.1,.059,.044,.10,6,tint)
		_band(at+Vector3.UP*.20,.042,.032,.056,6,Color("#d4ac81"))
		_band(at+Vector3.UP*.25,.052,.012,.05,6,Color("#849393"))

func _spot(radius: float) -> Vector3:
	var t := Vector2.from_angle(_rng.randf()*TAU) * radius * sqrt(_rng.randf())
	return Vector3(t.x,0.039,t.y)

func _contact(p: Vector3, radii: Vector2) -> void:
	var center := Vector3(p.x+0.02,0.038,p.z+0.022)
	for i in 9:
		var a := Vector2.from_angle(i*TAU/9.0)*radii
		var b := Vector2.from_angle((i+1)*TAU/9.0)*radii
		var va := Vector3(a.x,0,a.y)
		var vb := Vector3(b.x,0,b.y)
		_tri(center,center+va*.53,center+vb*.53,_top_tint.darkened(.24))
		_quad(center+va*.53,center+va,center+vb,center+vb*.53,_top_tint.darkened(.12))

func _tree(p: Vector3, h: float) -> void:
	_contact(p,Vector2(h*.32,h*.27))
	_band(p,h*.06,h*.04,h*.48,5,Color("#75654c"))
	for i in 3:
		var y := h*(0.16+i*0.21)
		var radius := h*(0.34-i*0.065)
		_band(p+Vector3.UP*y,radius,0.004,h*.43,6,Color("#3b6659").lightened(i*.035))
		if _snow:
			_band(p+Vector3.UP*(y+h*.16),radius*.65,0.003,h*.28,6,Color("#c1d0c4"))

func _rock(p: Vector3,r: float,c: Color) -> void:
	_band(p,r,r*.75,r*.72,5,c)
	_band(p+Vector3.UP*r*.72,r*.75,r*.25,r*.35,5,c.lightened(.07))

func _band(p: Vector3, bottom: float, top: float, h: float, sides: int, color: Color) -> void:
	for i in sides:
		var a := Vector2.from_angle(PI/6 + i*TAU/sides)
		var b := a.rotated(TAU/sides)
		var aa := p+Vector3(a.x*bottom,0,a.y*bottom)
		var ab := p+Vector3(b.x*bottom,0,b.y*bottom)
		var ba := p+Vector3(a.x*top,h,a.y*top)
		var bb := p+Vector3(b.x*top,h,b.y*top)
		_quad(aa,ab,bb,ba,color.darkened((i%3)*0.037))
		_tri(p+Vector3.UP*h,ba,bb,color.lightened(.027))

func _box(p: Vector3, s: Vector3, c: Color) -> void:
	var d := s*.5
	var a := p+Vector3(-d.x,-d.y,-d.z)
	var b := p+Vector3(d.x,-d.y,-d.z)
	var e := p+Vector3(-d.x,-d.y,d.z)
	var f := p+Vector3(d.x,-d.y,d.z)
	var up := Vector3.UP*s.y
	_quad(a,b,b+up,a+up,c.darkened(.06))
	_quad(b,f,f+up,b+up,c)
	_quad(f,e,e+up,f+up,c.darkened(.03))
	_quad(e,a,a+up,e+up,c)
	_quad(a+up,b+up,f+up,e+up,c.lightened(.05))

func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color) -> void:
	_tri(a,b,c,tint)
	_tri(a,c,d,tint)

func _tri(a: Vector3,b: Vector3,c: Vector3,tint: Color) -> void:
	var normal := (c-a).cross(b-a).normalized()
	for pos: Vector3 in [a,b,c]:
		_surface.set_color(tint)
		_surface.set_normal(normal)
		_surface.add_vertex(pos)
