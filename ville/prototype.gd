extends Node3D
## Scène autonome. Les instantanés et les interventions restent en mémoire.

const Plan = preload("res://ville/plan.gd")
const Model = preload("res://ville/atelier_modele.gd")
const Batch = preload("res://ville/assemblage.gd")
const Scenery = preload("res://ville/paysage.gd")
const Plots = preload("res://ville/parcelles.gd")
const FOG = preload("res://ville/voile.gdshader")
const SERIF = preload("res://assets/Grenze.ttf")
const SANS = preload("res://assets/InstrumentSans.ttf")
const TITLES := ["Fondation","Trois bâtiments","Bourg","Grande cité"]
const ICONS := ["res://assets/navigation/citadelle.svg","res://assets/resources/bois.svg","res://assets/navigation/comptoir.svg","res://assets/interface/blason-academie.svg"]
const ANGLE := Vector3(.38,1.04,1.0)
var model := Model.new()
var batch := Batch.new()
var scenery := Scenery.new(model)
var plots := Plots.new(model,scenery)
var camera := Camera3D.new()
var fog := ShaderMaterial.new()
var veil := Node3D.new()
var visibility := preload("res://ville/visibilite.gd").new()
var sun := DirectionalLight3D.new()
var env := Environment.new()
var camera_speed := Vector3.ZERO
var last_drag_usec := 0
var multi_touch := false
var map_buttons := {}
var home_button := Button.new()
var map_button := Button.new()
const QUARTIERS := {"marche":"Place du marché","artisans":"Les Forges","cultures":"Les Cultures","habitations":"Hauts-du-Val"}
var district := Node3D.new()
var roads := Node3D.new()
var built_rank := 0
var built_housing_band := -1
var parcel_nodes := {}
var last_model := {}
var bearing := ANGLE
const World = preload("res://scripts/world.gd")
const WORK_SITES := ["futaie","serre","atelier","rives","remparts","estacade","clos","halles","porte","bosquet","coteau"]
const LIFE_INTERVAL := 1.0 / 24.0
const LANDSCAPE_MAP_INTERVAL := 1.0 / 6.0
const MATURE_POPULATION := 192
var farmland := preload("res://ville/cultures.gd").new()
var glasshouses := preload("res://ville/serres.gd").new()
var lit_windows := preload("res://ville/logements.gd").new()
var landscape_running := false
var census := Panel.new()
var census_label := Label.new()
var fewer_residents := Button.new()
var more_residents := Button.new()
var static_city := Node3D.new()
var residents := preload("res://ville/habitants.gd").new()
var activity := preload("res://ville/animations_metiers.gd").new()
var population := World.STARTING_POPULATION
var producing := {}
var work_destinations := {}
var power_saving := false
var life_running := false
var in_foreground := true
var clock := 0.0
var since_sample := 0.0
var power_button := Button.new()
var street_button := Button.new()
var work_button := Button.new()
var hit_bounds := {}
var motion_enabled := true
var rank := 1
var levels := {}
var chosen := ""
var scene_index := 0
var center := Vector3.ZERO
var width := 10.6
var fingers := {}
var pressed := false
var moved := false
var start := Vector2.ZERO
var previous := Vector2.ZERO
var hud := Control.new()
var title := Label.new()
var tabs: Array[Button] = []
var drawer := Panel.new()
var detail := Label.new()
var action := Button.new()
var hint := Button.new()

func _ready() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), true)
	get_viewport().msaa_3d = Viewport.MSAA_2X
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.far = 550
	add_child(camera)
	var world := WorldEnvironment.new()
	var sky_color := ProceduralSkyMaterial.new()
	sky_color.sky_top_color=Color("#354666")
	sky_color.sky_horizon_color=Color("#b3999e")
	sky_color.ground_horizon_color=Color("#aa969f")
	sky_color.ground_bottom_color=Color("#536174")
	var sky:=Sky.new()
	sky.sky_material=sky_color
	env.sky=sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#afb9d1")
	env.ambient_light_energy = .61
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 38
	env.fog_depth_end = 69
	env.fog_light_color = Color("#9b91a7")
	world.environment = env
	add_child(world)
	sun.rotation_degrees = Vector3(-48,-34,0)
	sun.light_color = Color("#dfcedc")
	sun.light_energy = .54
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 63
	add_child(sun)
	for loc: Vector3 in [Vector3(0,1.08,-1.80),Vector3(-2.61,.71,1.8)]:
		var glow := OmniLight3D.new()
		glow.position=loc
		glow.light_color=Color("#ffc175")
		glow.light_energy=1.35
		glow.omni_range=2.2
		add_child(glow)
	add_child(static_city)
	static_city.add_child(district)
	scenery.ground(static_city)
	var nature := Node3D.new()
	static_city.add_child(nature)
	scenery.woods(nature)
	batch.sectors(nature)
	district.add_child(roads)
	fog.shader=FOG
	static_city.add_child(veil)
	_make_veil()
	add_child(residents)
	add_child(activity)
	add_child(farmland)
	add_child(glasshouses)
	add_child(lit_windows)
	power_saving="--eco-ville" in OS.get_cmdline_user_args()
	motion_enabled=preload("res://scripts/ui_motion.gd").has_movement()
	plots.details.bake_mill_wheel=false
	_build_hud()
	get_viewport().size_changed.connect(_place)
	preset(0)
	if "--captures-ville" in OS.get_cmdline_user_args():
		call_deferred("_capture_series")

func _make_veil() -> void:
	# La brume épouse le même relief que les berges et se découpe au bord de l’écran.
	var area:=Plan.BOUNDS.grow(8)
	var cell:=12.0
	for ix in range(floori(area.position.x/cell),ceili(area.end.x/cell)):
		for iz in range(floori(area.position.y/cell),ceili(area.end.y/cell)):
			var tool:=SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			for x in 8:
				for z in 8:
					var pts:=PackedVector3Array()
					for offset: Vector2i in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.ONE,Vector2i.DOWN]:
						var gx:=ix*cell+(x+offset.x)*1.5
						var gz:=iz*cell+(z+offset.y)*1.5
						pts.append(Vector3(gx,scenery.height_at(gx,gz)+.38,gz))
					for k in [0,1,2,0,2,3]:
						tool.add_vertex(pts[k])
			tool.index()
			var tile:=MeshInstance3D.new()
			tile.mesh=tool.commit()
			tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			tile.material_override=fog
			tile.add_to_group("city_veil")
			veil.add_child(tile)

func _exit_tree() -> void:
	model.free()

func preset(index: int) -> void:
	scene_index=index
	rank=[1,1,3,5][index]
	population=[World.STARTING_POPULATION,12,32,MATURE_POPULATION][index]
	producing.clear()
	clock=0.0
	chosen=""
	levels.clear()
	for id: String in Plan.SITES:
		var ring: int=Plan.SITES[id][1]
		var level := 0
		if index==1 and id in ["futaie","serre","atelier"]: level=1
		if index==2 and ring<=rank: level=clampi(4-ring,1,3)
		if index==2 and id=="clos": level=-1
		if index==3: level=clampi(7-ring,2,5)
		levels[id]=level
	_rebuild()
	_home()
	if index>=2:
		center=Vector3(-3,.45,6.0) if index==2 else Vector3(-1,.35,1)
		width=20.0 if index==2 else 43.0
		_place()

func _home() -> void:
	bearing=ANGLE
	camera_speed=Vector3.ZERO
	center=Vector3(0,.25,2.4 if scene_index==1 else 2.15)
	width=11.8 if scene_index==1 else 10.9
	_place()

func _return_academy() -> void:
	_select("")
	_home()

func _overview() -> void:
	camera_speed=Vector3.ZERO
	bearing=ANGLE
	chosen=""
	width=Plan.OVERVIEW_WIDTH
	center=Plan.OVERVIEW_CENTER
	_place()
	_refresh_hud()

func _district_view(id: String) -> void:
	camera_speed=Vector3.ZERO
	bearing=ANGLE
	chosen=""
	if id=="habitations":
		center=Plan.location("hauts").lerp(Plan.location("tours"),.50)
		width=16.0
	else:
		var view: Array=Plan.DISTRICT_VIEWS[id]
		if id=="cultures": bearing=Vector3(-.12,1.08,1.0)
		center=view[0]
		width=view[1]
	_place()
	_refresh_hud()

func _rebuild_roads() -> void:
	for child in roads.get_children(): child.free()
	var paving:=Node3D.new()
	var masonry:=Node3D.new()
	var housing:=Node3D.new()
	roads.add_child(housing)
	roads.add_child(paving)
	roads.add_child(masonry)
	scenery.road_network(paving,masonry,rank,population,housing)
	scenery.borough.bake_housing(batch)
	_set_housing_density()
	var monuments:=Node3D.new()
	roads.add_child(monuments)
	plots.arch.square(monuments,Plan.PLAZA)
	var castle:=plots.pivot(monuments,Plan.ACADEMY)
	plots.academy(castle,rank)
	var academy_bounds:=AABB()
	for part: MeshInstance3D in castle.find_children("*","MeshInstance3D",true,false):
		var bounds:=part.global_transform*part.get_aabb()
		academy_bounds=bounds if not academy_bounds.has_volume() else academy_bounds.merge(bounds)
	hit_bounds["academie"]=academy_bounds
	batch.combine(monuments,true)
	batch.sectors(paving,true)
	batch.sectors(masonry)
	built_rank=rank

func _set_housing_density() -> void:
	scenery.borough.set_density(rank,population)
	lit_windows.configure(scenery.borough.occupied_windows)
	built_housing_band=scenery.housing_band(rank,population)
	visibility.housing_band=built_housing_band

func _rebuild() -> void:
	if built_rank!=rank:
		_rebuild_roads()
	elif built_housing_band!=scenery.housing_band(rank,population):
		_set_housing_density()
	
	for id: String in Plan.SITES:
		var entry: Array = Plan.SITES[id]
		var ring: int=entry[1]
		var state: int=levels[id] if ring<=rank else (-2 if ring==rank+1 else -3)
		if last_model.get(id,-99)==state: continue
		last_model[id]=state
		if parcel_nodes.has(id):
			parcel_nodes[id].free()
			parcel_nodes.erase(id)
		hit_bounds.erase(id)
		if state==-3: continue
		var base := plots.pivot(district,Plan.location(id))
		parcel_nodes[id]=base
		base.rotation.y=deg_to_rad(entry[2])
		if state==-2: plots.lock(base)
		elif state<=0: plots.prepared(base,state==-1)
		else:
			plots.plot(base,entry[4],state)
		batch.combine(base,true)
		var shape: MeshInstance3D=base.get_child(0)
		hit_bounds[id]=shape.global_transform*shape.get_aabb()
	var zones:=PackedVector4Array()
	for step: Array in Plan.UNLOCK_ZONES:
		if int(step[0])<=rank:
			var rect: Rect2=step[1]
			var mid:=rect.get_center()
			zones.append(Vector4(mid.x,mid.y,rect.size.x*.5,rect.size.y*.5))
	fog.set_shader_parameter("count",zones.size())
	zones.resize(24)
	fog.set_shader_parameter("zones",zones)
	veil.visible=rank<5
	visibility.index_scene(static_city)
	farmland.configure(rank)
	_sync_life()
	_place()
	_refresh_hud()

func _sync_life() -> void:
	work_destinations=levels.duplicate()
	for id: String in WORK_SITES:
		if int(levels.get(id,0))<=0:
			producing.erase(id)
		else:
			if not producing.has(id): producing[id]=true
			if not producing[id]: work_destinations[id]=0
	residents.configure(rank,work_destinations,population)
	activity.configure(rank,levels,producing)
	glasshouses.configure(rank,levels,producing)

func set_population(count: int) -> void:
	var next:=maxi(0,count)
	if next==population: return
	population=next
	if built_housing_band!=scenery.housing_band(rank,population):
		_set_housing_density()
	if residents.travelers.size()!=residents.count_for_population(population):
		residents.configure(rank,work_destinations,population)
	_place()
	_refresh_hud()

func set_power_saving(enabled: bool) -> void:
	power_saving=enabled
	_sample_life()
	_refresh_hud()

func _toggle_power() -> void:
	set_power_saving(not power_saving)

func _toggle_work() -> void:
	if not producing.has(chosen): return
	producing[chosen]=not producing[chosen]
	_sync_life()
	_sample_life()
	_refresh_hud()

func _allows_motion() -> bool:
	return in_foreground and motion_enabled and not power_saving and not OS.low_processor_usage_mode and RenderingServer.render_loop_enabled and is_visible_in_tree()

func _can_animate() -> bool:
	return _allows_motion() and not visibility.overview and width<26.0

func _sample_life() -> void:
	life_running=_can_animate()
	residents.sample(clock,camera,width,life_running)
	activity.sample(clock,camera,width,life_running)
	landscape_running=_allows_motion()
	farmland.sample(clock,camera,width,landscape_running)
	glasshouses.sample(clock,camera,width,landscape_running)
	lit_windows.sample(clock,camera,width,landscape_running)
	since_sample=0.0

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_PAUSED:
		in_foreground=false
	elif what==NOTIFICATION_APPLICATION_RESUMED:
		in_foreground=true

func _process(delta: float) -> void:
	if not pressed and fingers.is_empty():
		_coast(minf(delta,.05))
	var active:=_allows_motion()
	if active:
		clock+=delta
		since_sample+=delta
	var interval:=LANDSCAPE_MAP_INTERVAL if visibility.overview else LIFE_INTERVAL
	if active!=landscape_running or (active and since_sample>=interval):
		var remainder:=fmod(since_sample,interval)
		_sample_life()
		since_sample=remainder if active else 0.0

func _center_bounds() -> Rect2:
	var weight:=smoothstep(26.0,Plan.OVERVIEW_WIDTH,width)
	var map_center:=Vector2(Plan.OVERVIEW_CENTER.x,Plan.OVERVIEW_CENTER.z)
	return Rect2(Plan.BOUNDS.position.lerp(map_center-Vector2(2,3),weight),
		Plan.BOUNDS.size.lerp(Vector2(4,6),weight))

func _bounded(p: Vector3) -> Vector3:
	var bounds:=_center_bounds()
	return Vector3(clampf(p.x,bounds.position.x,bounds.end.x),p.y,clampf(p.z,bounds.position.y,bounds.end.y))

func _coast(dt: float) -> void:
	var target:=_bounded(center)
	if center.distance_squared_to(target)<.00001 and camera_speed.length_squared()<.001:
		return
	if motion_enabled:
		center+=camera_speed*dt
		camera_speed*=exp(-5.3*dt)
		var inset:=_bounded(center)
		if not center.is_equal_approx(inset):
			center=center.lerp(inset,1.0-exp(-14.0*dt))
			camera_speed*=exp(-10.0*dt)
	else:
		center=target
		camera_speed=Vector3.ZERO
	_place()

func _place() -> void:
	var screen:=get_viewport().get_visible_rect().size
	camera.size=width*screen.y/maxf(screen.x,1)
	var map_weight:=smoothstep(20.0,Plan.OVERVIEW_WIDTH,width)
	var axis:=bearing.normalized().lerp(Vector3(.10,2.75,1).normalized(),map_weight).normalized()
	var distance:=maxf(38.0,width*2.35)
	camera.position=center+axis*distance
	camera.look_at(center)
	env.ambient_light_energy=lerpf(.61,.80,map_weight)
	env.fog_depth_begin=distance+map_weight*width*.75
	env.fog_depth_end=env.fog_depth_begin+31.0+width*map_weight
	visibility.apply(camera,width,camera.size)
	_sample_life()
	sun.shadow_enabled=not visibility.overview
	if not tabs.is_empty():
		var insets:=preload("res://scripts/safe_area.gd").viewport_margins(get_viewport())
		preload("res://scripts/safe_area.gd").apply(hud,insets)
		_position_hint()
		_map_labels()

func _floor_point(screen: Vector2) -> Vector3:
	var o:=camera.project_ray_origin(screen)
	var d:=camera.project_ray_normal(screen)
	return o-d*(o.y/d.y)

func _pan(a: Vector2,b: Vector2) -> void:
	var change:=_floor_point(a)-_floor_point(b)
	var proposed:=center+change
	var bounded:=_bounded(proposed)
	# Une résistance progressive limite le dépassement pendant le contact.
	var excess:=proposed-bounded
	center=bounded+excess/(1.0+excess.length()/2.0)
	_place()

func _zoom_at(at: Vector2, factor: float) -> void:
	var old:=_floor_point(at)
	camera_speed=Vector3.ZERO
	width=clampf(width*factor,4.7,Plan.OVERVIEW_WIDTH)
	_place()
	center+=old-_floor_point(at)
	center=_bounded(center)
	_place()

# Une fois le geste commencé dans la 3D, récupérer aussi le relâchement sur le HUD.
func _input(e: InputEvent) -> void:
	if not pressed or e.device==InputEvent.DEVICE_ID_EMULATION: return
	var tracked: bool=(e is InputEventScreenDrag and fingers.has(e.index)) or (e is InputEventScreenTouch and not e.pressed and fingers.has(e.index))
	if fingers.is_empty():
		tracked=tracked or e is InputEventMouseMotion or (e is InputEventMouseButton and not e.pressed and e.button_index==MOUSE_BUTTON_LEFT)
	if tracked:
		_unhandled_input(e)
		get_viewport().set_input_as_handled()

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode>=KEY_1 and e.keycode<=KEY_4: preset(e.keycode-KEY_1)
		elif e.keycode==KEY_HOME: _return_academy()
		elif e.keycode==KEY_M: _overview()
		elif e.keycode==KEY_R: _street_view()
		elif e.keycode==KEY_E: _toggle_power()
		elif e.keycode==KEY_ESCAPE: _select("")
		return
	if e is InputEventScreenTouch:
		if e.device==InputEvent.DEVICE_ID_EMULATION: return
		if e.pressed:
			fingers[e.index]=e.position
			if fingers.size()==1: _begin(e.position)
			else:
				moved=true
				multi_touch=true
				camera_speed=Vector3.ZERO
		else:
			if fingers.has(e.index) and fingers.size()==1: _end(e.position)
			fingers.erase(e.index)
			if fingers.size()==1: previous=fingers.values()[0]
		return
	if e is InputEventScreenDrag and fingers.has(e.index):
		var old_points:=fingers.values()
		fingers[e.index]=e.position
		if fingers.size()==1: _drag(e.position)
		elif fingers.size()==2:
			var points:=fingers.values()
			var dist: float=points[0].distance_to(points[1])
			var mid: Vector2=(points[0]+points[1])*.5
			_pan((old_points[0]+old_points[1])*.5,mid)
			_zoom_at(mid,old_points[0].distance_to(old_points[1])/maxf(1,dist))
		return
	if e.device==InputEvent.DEVICE_ID_EMULATION: return
	if e is InputEventMouseButton:
		if e.pressed and e.button_index==MOUSE_BUTTON_WHEEL_UP: _zoom_at(e.position,.84)
		elif e.pressed and e.button_index==MOUSE_BUTTON_WHEEL_DOWN: _zoom_at(e.position,1.19)
		elif e.button_index==MOUSE_BUTTON_LEFT:
			if e.pressed: _begin(e.position)
			else: _end(e.position)
	elif e is InputEventMouseMotion and pressed: _drag(e.position)

func _begin(at: Vector2) -> void:
	pressed=true
	multi_touch=false
	camera_speed=Vector3.ZERO
	last_drag_usec=Time.get_ticks_usec()
	moved=false
	start=at
	previous=at

func _drag(at: Vector2) -> void:
	if not moved and start.distance_to(at)<7: return
	moved=true
	var old:=center
	_pan(previous,at)
	var now:=Time.get_ticks_usec()
	var elapsed:=clampf((now-last_drag_usec)*.000001,.012,.12)
	if not multi_touch and motion_enabled:
		var sample:=((center-old)/elapsed).limit_length(width*2.8)
		camera_speed=camera_speed.lerp(sample,.65)
	last_drag_usec=now
	previous=at

func _end(at: Vector2) -> void:
	if multi_touch or Time.get_ticks_usec()-last_drag_usec>100000: camera_speed=Vector3.ZERO
	if pressed and not moved and at.distance_to(start)<9: _select(_pick(at))
	pressed=false

func _pick(screen: Vector2) -> String:
	var o:=camera.project_ray_origin(screen)
	var ray:=camera.project_ray_normal(screen)
	var nearest:=INF
	var found:=""
	var sites:=Plan.SITES.keys()
	sites.append("academie")
	for id: String in sites:
		var p:=Plan.location(id)
		var dims:=Vector3(2.42,.34,1.95)
		if id=="academie": dims=Vector3(4.95,4.52,3.54)
		elif Plan.SITES[id][1]>rank:
			if Plan.SITES[id][1]>rank+1: continue
			dims=Vector3(1.05,1.1,1.05)
		elif levels[id]!=0: dims.y=1.38 if levels[id]==-1 else 2.26
		if id!="academie" and absi(int(Plan.SITES[id][2]))==90:
			dims=Vector3(dims.z,dims.y,dims.x)
		var bounds:=AABB(p-Vector3(dims.x,0,dims.z)*.5,dims)
		if hit_bounds.has(id):
			bounds=bounds.merge(hit_bounds[id])
		var hit: Variant=bounds.intersects_ray(o,ray)
		if hit!=null and o.distance_squared_to(hit)<nearest:
			nearest=o.distance_squared_to(hit)
			found=id
	return found

func _select(id: String) -> void:
	camera_speed=Vector3.ZERO
	chosen=id
	_refresh_hud()

func _act() -> void:
	if chosen=="": return
	if chosen=="academie":
		rank=mini(rank+1,5)
		_home()
	elif Plan.SITES[chosen][1]<=rank:
		var level: int=levels[chosen]
		levels[chosen]=-1 if level==0 else (1 if level==-1 else mini(5,level+1))
	_rebuild()

func _style(bg: String, edge: String="", radius:=0) -> StyleBoxFlat:
	var st:=StyleBoxFlat.new()
	st.bg_color=Color(bg)
	st.set_corner_radius_all(radius)
	if edge!="":
		st.border_color=Color(edge)
		st.set_border_width_all(1)
	return st

func _label(node: Label, font: Font, pts: int, color: String) -> void:
	node.add_theme_font_override("font",font)
	node.add_theme_font_size_override("font_size",pts)
	node.add_theme_color_override("font_color",Color(color))
	node.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	node.mouse_filter=Control.MOUSE_FILTER_IGNORE

func _button(node: Button) -> void:
	node.add_theme_font_override("font",SANS)
	node.add_theme_font_size_override("font_size",14)
	node.add_theme_color_override("font_color",Color("#f7eddb"))
	node.add_theme_stylebox_override("normal",_style("#30454b","#667774",6))
	node.add_theme_stylebox_override("hover",_style("#435955","#89968b",6))
	node.add_theme_stylebox_override("pressed",_style("#405858","#c9ad81",6))

func _build_hud() -> void:
	var layer:=CanvasLayer.new()
	add_child(layer)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter=Control.MOUSE_FILTER_IGNORE
	layer.add_child(hud)
	var top:=Panel.new()
	hud.add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom=48
	top.add_theme_stylebox_override("panel",_style("#1d3035"))
	top.add_child(home_button)
	_button(home_button)
	home_button.position=Vector2(4,2)
	home_button.size=Vector2(111,44)
	home_button.icon=preload("res://assets/interface/blason-academie.svg")
	home_button.add_theme_constant_override("icon_max_width",21)
	home_button.tooltip_text="Revenir à l’Académie"
	home_button.pressed.connect(_return_academy)
	_label(title,SERIF,22,"#f7eddb")
	top.add_child(title)
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.offset_left=120
	title.offset_right=-69
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(map_button)
	_button(map_button)
	map_button.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	map_button.offset_left=-65
	map_button.offset_right=-4
	map_button.offset_top=2
	map_button.offset_bottom=-2
	map_button.pressed.connect(_toggle_map)
	for id: String in QUARTIERS:
		var marker:=Button.new()
		hud.add_child(marker)
		_button(marker)
		marker.text=QUARTIERS[id]
		marker.custom_minimum_size=Vector2(85,44)
		marker.pressed.connect(_district_view.bind(id))
		map_buttons[id]=marker
	var bar:=HBoxContainer.new()
	hud.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top=-48
	bar.add_theme_constant_override("separation",0)
	for i in 4:
		var b:=Button.new()
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		b.custom_minimum_size=Vector2(0,48)
		b.icon=load(ICONS[i])
		b.add_theme_constant_override("icon_max_width",17)
		b.vertical_icon_alignment=VERTICAL_ALIGNMENT_TOP
		b.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
		b.text=["Fondation","Trois bât.","Bourg III","Cité V"][i]
		_button(b)
		b.pressed.connect(preset.bind(i))
		bar.add_child(b)
		tabs.append(b)
	hud.add_child(drawer)
	drawer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	drawer.offset_left=8
	drawer.offset_right=-8
	drawer.offset_top=-120
	drawer.offset_bottom=-54
	drawer.add_theme_stylebox_override("panel",_style("#21373a","#9f987e",8))
	drawer.add_child(detail)
	_label(detail,SANS,14,"#f7eddb")
	detail.position=Vector2(12,3)
	detail.size=Vector2(219,61)
	drawer.add_child(action)
	action.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	action.offset_left=-164
	action.offset_right=-8
	action.offset_top=8
	action.offset_bottom=58
	_button(action)
	action.pressed.connect(_act)
	for option: Button in [work_button,power_button,street_button]:
		drawer.add_child(option)
		_button(option)
		option.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		option.offset_left=9
		option.offset_right=-9
		option.offset_top=66
		option.offset_bottom=110
	street_button.anchor_right=.5
	street_button.offset_right=-4
	street_button.text="Voir la rue"
	street_button.pressed.connect(_street_view)
	power_button.anchor_left=.5
	power_button.offset_left=4
	power_button.tooltip_text="Suspendre les animations pour économiser l’énergie"
	work_button.pressed.connect(_toggle_work)
	power_button.pressed.connect(_toggle_power)
	hud.add_child(hint)
	_button(hint)
	hint.text="＋  Futaie"
	hint.custom_minimum_size=Vector2(86,44)
	hint.pressed.connect(_select.bind("futaie"))
	_build_census()

func _build_census() -> void:
	hud.add_child(census)
	census.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	census.offset_left=8
	census.offset_right=-8
	census.offset_top=-105
	census.offset_bottom=-54
	census.add_theme_stylebox_override("panel",_style("#21373a","#77877f",6))
	var row:=HBoxContainer.new()
	census.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left=4
	row.offset_right=-4
	row.offset_top=3
	row.offset_bottom=-3
	for control in [fewer_residents,census_label,more_residents]: row.add_child(control)
	_label(census_label,SANS,14,"#f7eddb")
	census_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	census_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for button: Button in [fewer_residents,more_residents]:
		_button(button)
		button.custom_minimum_size.x=54
	fewer_residents.text="− 32"
	more_residents.text="+ 32"
	fewer_residents.accessibility_name="Retirer 32 habitants dans la démonstration"
	more_residents.accessibility_name="Ajouter 32 habitants dans la démonstration"
	fewer_residents.pressed.connect(func(): set_population(maxi(0,population-32)))
	more_residents.pressed.connect(func(): set_population(mini(MATURE_POPULATION,population+32)))

func _toggle_map() -> void:
	if width>=Plan.OVERVIEW_WIDTH*.90: _return_academy()
	else: _overview()

func _map_labels() -> void:
	var at_plan:=width>=Plan.OVERVIEW_WIDTH*.90
	var visible_map:=at_plan and chosen==""
	map_button.text="Retour" if at_plan else "Plan"
	var nearest: String="Parvis des Veilleurs"
	var distance:=center.distance_to(Plan.PLAZA)
	for id: String in QUARTIERS:
		var at: Vector3
		if id=="habitations": at=Plan.location("hauts").lerp(Plan.location("tours"),.50)
		else: at=Plan.DISTRICT_VIEWS[id][0]
		var d:=at.distance_to(center)
		if d<distance:
			distance=d
			nearest=QUARTIERS[id]
		var marker: Button=map_buttons[id]
		var threshold: int={"marche":2,"artisans":3,"cultures":4,"habitations":5}[id]
		marker.visible=visible_map and rank>=threshold
		if marker.visible:
			var label_at:=at
			if id=="cultures": label_at+=Vector3(0,0,-12.5)
			elif id=="habitations": label_at+=Vector3(0,0,3.8)
			var spot:=camera.unproject_position(label_at)
			marker.global_position=spot-Vector2(marker.size.x*.5,marker.size.y+3 if id=="cultures" else -8)
			var safe:=hud.get_global_rect().grow_individual(0,-50,0,-50)
			marker.visible=safe.encloses(marker.get_global_rect())
	if width<11 and Vector2(center.x,center.z).distance_to(Vector2(0,5.29))<3.6:
		nearest="Rue de la Futaie"
	title.text="Plan de la cité" if visible_map else ("Grande cité" if width>35 else nearest)
	census.visible=chosen=="" and rank==5 and center.z>29 and width<24
	if census.visible:
		census_label.text="%d habitants · %d maisons"%[population,scenery.borough.house_count]
		fewer_residents.disabled=population<=0
		more_residents.disabled=population>=MATURE_POPULATION

func _position_hint() -> void:
	hint.global_position=camera.unproject_position(Plan.location("futaie")+Vector3.UP*.52)-Vector2(43,41)
	var h:=get_viewport().get_visible_rect().size.y
	hint.visible=width<26 and scene_index==0 and levels.get("futaie",0)==0 and chosen=="" and hint.position.y>50 and hint.position.y<h-98

func _refresh_hud() -> void:
	home_button.text="Académie "+["I","II","III","IV","V"][rank-1]
	_map_labels()
	for i in tabs.size():
		var st:=_style("#354b48" if i==scene_index else "#1d3035")
		st.border_width_top=2
		st.border_color=Color("#e2bd81" if i==scene_index else "#45585a")
		tabs[i].add_theme_stylebox_override("normal",st)
	drawer.visible=chosen!=""
	power_button.visible=chosen=="academie"
	street_button.visible=power_button.visible
	work_button.visible=producing.has(chosen)
	drawer.offset_top=-174 if power_button.visible or work_button.visible else -120
	power_button.text="Mode éco · "+("activé" if power_saving or OS.low_processor_usage_mode else "désactivé")
	if work_button.visible:
		work_button.text="Suspendre la production" if producing[chosen] else "Reprendre la production"
	_position_hint()
	if not drawer.visible: return
	if chosen=="academie":
		detail.text="Académie · niveau %d / 5\n%d habitants"%[rank,population]
		action.text="Étendre la cité" if rank<5 else "Niveau maximal"
		action.disabled=rank==5
		return
	var spec: Array=Plan.SITES[chosen]
	var sealed: bool=spec[1]>rank
	var level: int=levels[chosen]
	var state: String="Sous le voile" if sealed else ("Terrain préparé" if level==0 else ("Chantier en cours" if level==-1 else "Bâtiment · niveau %d"%level))
	detail.text="%s\n%s"%[spec[3],state]
	action.disabled=sealed or level==5
	action.text="Académie %d requise"%spec[1] if sealed else ("Construire" if level==0 else ("Livrer le chantier" if level==-1 else ("Améliorer" if level<5 else "Niveau maximal")))

func _street_view() -> void:
	camera_speed=Vector3.ZERO
	_select("")
	bearing=Vector3(.88,.81,.45)
	center=Vector3(.02,.42,5.25)
	width=7.1
	_place()

func _save_view(filename: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img:=get_viewport().get_texture().get_image()
	var error:=img.save_png("res://ville/maquettes/"+filename+".png")
	if error!=OK or img.get_size()!=Vector2i(430,932):
		push_error("Capture invalide "+filename)
	print("VUE ",filename," ",img.get_size()," appels=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," primitives=",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))

func _capture_series() -> void:
	set_process(false)
	for i in 4:
		preset(i)
		clock=21.0 if i==3 else .63
		_sample_life()
		await _save_view(["depart","trois-batiments","ville-moyenne","grande-ville"][i])
	_overview()
	await _save_view("vue-ensemble")
	for id: String in Plan.DISTRICT_VIEWS:
		_district_view(id)
		await _save_view("quartier-"+id)
	_district_view("habitations")
	await _save_view("quartier-residentiel")
	_street_view()
	await _save_view("rue")
	for i in 4:
		preset(0)
		rank=1 if i==0 else 2
		levels["porte"]=[0,0,-1,1][i]
		chosen="porte"
		_rebuild()
		center=Plan.location("porte")+Vector3(0,.32,.28)
		width=5.8
		_place()
		await _save_view(["parcelle-verrouillee","parcelle-libre","parcelle-chantier","parcelle-batie"][i])
	get_tree().quit()
