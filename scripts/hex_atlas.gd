extends Control
## Carte de la vallée. Le terrain, les trajets, les cibles et le toucher partagent la projection axiale.
signal location_selected(id: String)
signal map_view_changed
## Une caravane de route commerciale touchée sur la carte (fiche de sa route).
signal trade_route_selected(id: String)
const Map = preload("res://scripts/territory_map.gd")
const Territory = preload("res://scripts/territory.gd")
const Influence = preload("res://scripts/territory_influence.gd")
const Ui = preload("res://scripts/ui.gd")
const SafeArea = preload("res://scripts/safe_area.gd")
const Art = preload("res://scripts/hex_atlas_art.gd")
const Topography = preload("res://scripts/atlas_topography.gd")
const City = preload("res://scripts/map_city_art.gd")
const Commerce = preload("res://scripts/commerce.gd")
const Format = preload("res://scripts/ui_format.gd")
const TRADE_GOLD := Color("#f2cf7a")
const TRADE_LOST := Color("#b4503f")
const TRADE_TRAIL := Color("#f4e4b8")
const CELL := 64.0
const SQRT_THREE := 1.7320508075688772
const PITCH := 0.88
const DEFAULT_ZOOM := 0.176
const KINGDOM_TINT := Color("#986881")
const SEAT_TINTS := {"1":Color("#b88735"),"2":Color("#39877f")}
const BOT_COLORS := {"aube":Color("#527392"),"cendres":Color("#986881"),"silex":Color("#8e7c56"),
	"brume":Color("#a4604e"),"cerf":Color("#668049"),"regain":Color("#78688c")}
const TERRAIN_COLORS := {"plaine":Color("#84906d"),"foret":Color("#47755b"),"colline":Color("#849174"),
	"montagne":Color("#78868b"),"lande":Color("#98848d"),"eau":Color("#487987")}
const PAPER := Color("#f0e2c5")
const INK := Color("#263b38")

var _data: Dictionary = {}
var _stamp := -1
var _received_plots := -1
var _painted_plots := -1
var _owned_plots := -1
var _ownership_input := -1
var _pending_claim := false
var _routes_stamp := -1
var _seat := "1"
var _selected := ""
var _city_context := {"rank":1,"order":"","neighbor":{}}
var _city_info := {}
var _cities_by_row: Array = []
var _cities_by_priority: Array = []
var _routes: Array = []
var _army_markers: Array[Dictionary] = []
var _attrition_cells := {}
var _sieges := {}
var _caravan_destinations := {}
var _caravans: Array = []
var _blockade_stamp := 0
var _trade_routes: Array = []
var _trade_plan := {}
var _trade: Node2D
var _trade_marks: Node2D
var _profile := ""
var _essences := {}
var _deposit_cache := {}
var _flakes := -1.0
var _band := "region"
var _corners := PackedVector2Array()
var _zoom := DEFAULT_ZOOM
var _center := Vector2.ZERO
var _was_placed := false
var _touches := {}
var _pointer_down := false
var _dragged := false
var _double_tap := false
var _starting := Vector2.ZERO
var _labels := {}
var _label_rects := {}
var _city_boxes := {}
var _occlusion: Array[Rect2] = []
var _flat_cells: Array[Vector2i] = []
var _world_window := Rect2()
var _captured_area:=0.0
const Sectors = preload("res://scripts/atlas_sector_cache.gd")
var _relief_sectors:=Sectors.new()
var _ownership_sectors:=Sectors.new()
var _building_sectors:=Sectors.new()
var _relief_meshes:Dictionary={}
var _building_meshes:Dictionary={}
var _sectors_dirty:=true
var _boundaries:Dictionary={}
var _boundary_stamp:=-1
var _edge_strokes:=ShaderMaterial.new()
var _landform_draws := 0
var _deposit_draws := 0
var _deposit_markers := {}
## Gisements des cases retenues (_flat_cells), position monde comprise : relus seulement quand la
## fenêtre de cases ou les terres changent, puis seulement projetés à chaque image du geste.
var _deposit_sites: Array = []
var _deposit_sites_dirty := true
var _secondary: Array = []
var _back: ColorRect
var _mat := ShaderMaterial.new()
var _terrain: Node2D
var _paths: Node2D
var _lands: Node2D
var _buildings: Node2D
var _features: Node2D
var _captions: Node2D
var _objects: Node2D
var _nameplate: StyleBoxFlat
var _phase := 0.0
var _ambient_left := 0.0
var _ambient_tick := 0.0
var _paused := false
var _night := 0.0
var _winter := false
var _light_key := ""
var local_clock := Callable()
var safe_insets := Vector4i.ZERO:
	set(value):
		safe_insets=value
		_refresh()

func _ready() -> void:
	name="CarteHexagonale"
	clip_contents=true
	mouse_filter=Control.MOUSE_FILTER_STOP
	for i in 6:
		_corners.append(Vector2.from_angle(PI*i/3.0-PI/2.0)*CELL*Vector2(1,PITCH))
	_back=ColorRect.new()
	_back.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(_back)
	_back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mat.shader=preload("res://scripts/atlas_landscape.gdshader")
	_mat.set_shader_parameter("profile",Topography.profile())
	_mat.set_shader_parameter("river_mask",Topography.river_mask)
	_mat.set_shader_parameter("open_sea",0.0 if Map.column_rivers() else 1.0)
	_back.material=_mat
	_terrain=_layer()
	_paths=_layer(_draw_paths)
	_lands=_layer(_draw_lands)
	_edge_strokes.shader=preload("res://scripts/atlas_stroke.gdshader")
	_lands.material=_edge_strokes
	_paths.material=_edge_strokes
	_buildings=_layer()
	_trade=_layer(_draw_trade)
	_features=_layer(_draw_features)
	_trade_marks=_layer(_draw_trade_marks)
	_objects=_layer(_draw_secondary)
	_captions=_layer(_draw_labels)
	_nameplate=Ui.box(PAPER,Color("#5b6654"),3,0,0,1)
	_sync_cities()
	_rebuild_boundaries()
	_retain_building_state()
	resized.connect(_resized)
	visibility_changed.connect(_watch_ambience)
	show_region()
	_set_light()

func _layer(paint:=Callable()) -> Node2D:
	var node:=Node2D.new()
	add_child(node)
	if paint.is_valid(): node.draw.connect(paint)
	return node

func sync(atlas: Dictionary, seat: String, selected: String) -> void:
	var profile:=Map.profile_of(atlas)
	if _profile!=profile:
		_profile=profile
		_essences=Map.essence_deposits(profile)
		_deposit_cache.clear()
		_deposit_sites_dirty=true
		_repaint_ground()
	var old_ownership:=_ownership_input
	var plots_before:=_received_plots
	var stamp:=_presentation_stamp(atlas,profile,seat)
	var old_claim:=_pending_claim
	_pending_claim=_claim_at(atlas,selected)
	var was_seat:=_seat
	var blockade_stamp := hash([atlas.get("blockades", {}), atlas.get("diplomacy", {}),
		atlas.get("seats", {}).get(seat, {}).get("at", 0)]) if atlas.has("blockades") else 0
	var blockade_changed := blockade_stamp != _blockade_stamp
	_blockade_stamp = blockade_stamp
	var changed:=stamp!=_stamp
	var selection_changed:=selected!=_selected
	# Une case bâtie (ferme, scierie, carrière) change le rang de son gisement.
	if changed or _received_plots!=plots_before: _deposit_sites_dirty=true
	_data=atlas
	_seat=seat
	_selected=selected
	_stamp=stamp
	if not is_node_ready():
		return
	_set_light()
	_watch_ambience(false)
	if changed:
		_sync_cities()
		if old_ownership!=_ownership_input: _rebuild_boundaries()
		_retain_building_state()
	if was_seat!=seat:
		show_region()
	elif changed or selection_changed or _sectors_dirty:
		_refresh()
	if selection_changed or _pending_claim!=old_claim: _lands.queue_redraw()
	if blockade_changed: _objects.queue_redraw()

## Une autre géographie (passage du solo à une vallée) : nouveau fond peint, nouveaux
## reliefs et nouvelles routes. Le fond suit le profil actif (Map.use_map de l’appelant).
func _repaint_ground() -> void:
	_mat.set_shader_parameter("profile",Topography.profile())
	_mat.set_shader_parameter("river_mask",Topography.river_mask)
	_mat.set_shader_parameter("open_sea",0.0 if Map.column_rivers() else 1.0)
	_relief_sectors.clear()
	_routes_stamp=-1
	_world_window=Rect2()
	_sectors_dirty=true

func _presentation_stamp(atlas:Dictionary, profile:String, seat:String) -> int:
	# La révision économique du siège change à chaque livraison. Seules les données
	# peintes peuvent invalider les secteurs ou les listes accessibles.
	var plots:Dictionary=atlas.get("tiles",{})
	var received:=hash(plots)
	if received!=_received_plots:
		_received_plots=received
		var ownership:=[]
		var buildings:=[]
		for id:String in plots:
			var plot:Dictionary=plots[id]
			var unstable:=plot.has(Map.UNSTABLE_KEY)
			ownership.append([id,plot.get("city",""),unstable,unstable and bool(plot.get(Influence.WARNED,false))])
			if plot.has("level") or plot.has("building"):
				buildings.append([id,plot.get("building",""),plot.get("level",0),plot.get("damaged",false)])
		_owned_plots=hash(ownership)
		_painted_plots=hash(buildings)
	var domains:=[]
	var places:=[]
	for id:String in atlas.get("seats",{}):
		domains.append([id,atlas.seats[id].get("capital","")])
	for id:String in atlas.get("cities",{}):
		var town:Dictionary=atlas.cities[id]
		domains.append([id,town.get("seat","")])
		places.append([id,town.get("name",id)])
	for id:String in atlas.get("kingdoms",{}):
		var kingdom:Dictionary=atlas.kingdoms[id]
		domains.append([id,kingdom.get("id","")])
		places.append([id,kingdom.get("name",id),kingdom.get("faction",""),kingdom.get("academy_level",0)])
	_ownership_input=hash([_owned_plots,domains,atlas.get("bot_tiles",{})])
	return hash([profile,seat,_ownership_input,_painted_plots,places])

func _claim_at(atlas:Dictionary,id:String) -> bool:
	if id.is_empty(): return false
	for state:Dictionary in atlas.get("seats",{}).values():
		for order:Dictionary in state.get("claims",{}).values():
			if order.get("tile","")==id: return true
	return false

func set_city_context(local_level:int, local_order:String, neighbor:Dictionary={}) -> void:
	var public_info:={}
	for field:String in ["seat","level","allegiance"]:
		if neighbor.has(field): public_info[field]=neighbor[field]
	var next:={"rank":local_level,"order":local_order,"neighbor":public_info}
	if next==_city_context:
		return
	_city_context=next
	if is_node_ready():
		_sync_cities()
		_refresh()

func _sync_cities() -> void:
	_city_info.clear()
	var ids: Array=_data.get("cities",{}).keys()+_data.get("kingdoms",{}).keys()
	for id: String in ids:
		var info:Dictionary=City.describe(_data,id,_seat,_city_context.rank,_city_context.order,_city_context.neighbor)
		if info.is_empty(): continue
		var width := Ui.SANS.get_string_size(info.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		info["label_size"] = Vector2(clampf(width + 27, 49, 139), 20)
		info["offsets"] = {}
		_city_info[id]=info
		if not _labels.has(id):
			var button:=Ui.button("")
			button.name="Hexagone_"+id.replace(":","_")
			button.mouse_filter=Control.MOUSE_FILTER_IGNORE
			button.modulate.a=0.0
			button.pressed.connect(location_selected.emit.bind(id))
			add_child(button)
			_labels[id]=button
		var b:Button=_labels[id]
		b.text=str(info.name)
		b.accessibility_name=str(info.accessibility)
	for id in _labels.keys():
		if not _city_info.has(id):
			_labels[id].queue_free()
			_labels.erase(id)
	_cities_by_row = ids.duplicate()
	_cities_by_row.sort_custom(func(a: String, b: String) -> bool:
		var row_a := Map.coordinates(a).y
		var row_b := Map.coordinates(b).y
		return row_a < row_b if row_a != row_b else a < b)
	_cities_by_priority = ids.duplicate()
	_cities_by_priority.sort_custom(func(a: String, b: String) -> bool:
		var first := _priority(a)
		var second := _priority(b)
		return first < second if first != second else a < b)
	ids.sort()
	var stamp:=hash(ids)
	if _routes_stamp!=stamp:
		_routes_stamp=stamp
		_routes=Topography.city_routes(ids)
		_paths.queue_redraw()

func sync_wars(wars: Dictionary) -> void:
	var armies: Array[Dictionary]=[]
	var sieges:={}
	for war:Dictionary in wars.values():
		for id:String in war.get("attacked_tiles",[]):
			if Map.valid(id): sieges[id]=true
		for group:String in ["marches","reinforcements","returns"]:
			for trip:Dictionary in war.get(group,[]):
				var cell:String=trip.get("position","")
				var path:Array=trip.get("path",[])
				var step:=path.find(cell)
				if trip.get("status")!="marching" or step<0 or not Map.valid(cell): continue
				var route:=path.slice(step)
				armies.append({"cell":cell,"path":route,"seat":str(trip.get("seat","")),"status":"marching",
					"fraction":clampf(float(trip.get("fraction",0)),0,1),"strength":int(trip.get("strength",-1))})
	if armies==_army_markers and sieges==_sieges: return
	_army_markers=armies
	_sieges=sieges
	_refresh()

func army_markers() -> Array[Dictionary]:
	return _army_markers.duplicate(true)

func sync_attrition(statuses: Array) -> void:
	var cells := {}
	for status: Dictionary in statuses:
		if status["active"]:
			cells[status["cell"]] = true
	if cells != _attrition_cells:
		_attrition_cells = cells
		_objects.queue_redraw()

func sync_caravans(routes:Array) -> void:
	if _caravans==routes: return
	_caravans=routes.duplicate(true)
	_caravan_destinations.clear()
	for trip:Dictionary in routes:
		var id:String=str(trip.get("destination",""))
		if Map.valid(id): _caravan_destinations[id]=true
	_refresh()

## Routes commerciales du siège (commerce.gd) et tracé en cours (trade_route_sheet.gd, plan_overlay) :
## chaque route en trait discret, sa caravane qui avance, ou la caravane perdue jusqu’à la reprise.
## plan : {markets: {case: atteignable}, destination, path} pendant le tracé, {route} sur la fiche d’une
## route, vide sinon. Les caravanes suivent l’échelle comme les armées (filters_state, sans bascule).
func sync_trade(plan:Dictionary, now:int) -> void:
	var routes:=[]
	var state:Variant=_data.get(Commerce.KEY)
	if state is Dictionary and state.get("routes") is Dictionary:
		var ids:Array=state.routes.keys()
		ids.sort_custom(func(a:String,b:String)->bool: return int(a)<int(b))
		for id:String in ids:
			var route:Variant=state.routes[id]
			if not route is Dictionary or route.get("owner")!=_seat or not route.get("path") is Array: continue
			var path:Array=route.path.filter(func(cell:Variant)->bool: return cell is String and Map.valid(cell))
			var running:bool=route.get("status")=="running"
			var spot:={}
			if running:
				spot=Commerce.caravan_position(_data,route,now)
				# Un 64e de case par pas : le repère ne se replace que quand il bouge à l’écran.
				if not spot.is_empty(): spot.fraction=snappedf(float(spot.fraction),1.0/64.0)
			var lost:=str(route.get("lost_cell",""))
			if running: lost=""
			elif not Map.valid(lost) and not path.is_empty(): lost=path[floori(path.size()/2.0)]
			routes.append({"id":id,"path":path,"running":running,"spot":spot,"lost":lost,
				"escort":Commerce.escort_size(route.get("escort",{})),"blocked":bool(route.get("blocked",false)),
				"wait":ceili(maxi(0,int(route.get("resume_at",0))-now)/60.0) if not running else 0})
	if routes==_trade_routes and plan==_trade_plan: return
	var lines_changed:=plan!=_trade_plan or routes.map(func(r:Dictionary)->Array: return [r.id,r.path,r.running]) \
		!=_trade_routes.map(func(r:Dictionary)->Array: return [r.id,r.path,r.running])
	_trade_routes=routes
	_trade_plan=plan.duplicate(true)
	if lines_changed and is_instance_valid(_trade):
		_trade.queue_redraw()
		_trade_marks.queue_redraw()
	if is_instance_valid(_objects) and size.x>1:
		_plan_secondary()
		_objects.queue_redraw()

func trade_routes() -> Array:
	return _trade_routes.duplicate(true)

func trade_plan() -> Dictionary:
	return _trade_plan.duplicate(true)

## Cadre la carte sur ces cases, dans la partie libre (sous le bandeau, au-dessus de la fiche).
func frame_cells(ids:Array) -> void:
	var box:=Rect2()
	var first:=true
	for id:Variant in ids:
		if not id is String or not Map.valid(id): continue
		var p:=_position(Map.coordinates(id))
		if first: box=Rect2(p,Vector2.ZERO)
		else: box=box.expand(p)
		first=false
	if first or size.x<=1: return
	box=box.grow(CELL*1.3)
	var free:=free_area()
	if free.size.x<=1 or free.size.y<=1: return
	_zoom=clampf(minf(free.size.x/box.size.x,free.size.y/box.size.y),_minimum_zoom(),_for_width(63.0))
	_center=box.get_center()-(free.get_center()-_anchor())/_zoom
	_was_placed=true
	_limit_camera()

## Partie de la carte que ni le bandeau ni la fiche ne couvrent.
func free_area() -> Rect2:
	var free:=SafeArea.bounds(size,safe_insets)
	for blocker:Rect2 in _occlusion:
		if not blocker.has_area(): continue
		if blocker.position.y<=0.5:
			var top:=maxf(free.position.y,blocker.end.y)
			free=Rect2(free.position.x,top,free.size.x,maxf(0.0,free.end.y-top))
		else:
			free.size.y=maxf(0.0,minf(free.size.y,blocker.position.y-free.position.y))
	return free

func _screen_path(path:Array) -> PackedVector2Array:
	var points:=PackedVector2Array()
	for cell:Variant in path:
		if cell is String and Map.valid(cell): points.append(screen_for_cell(cell))
	return points

func _dashes(points:PackedVector2Array,color:Color,width:float,dash:float) -> void:
	for i in range(1,points.size()):
		_trade.draw_dashed_line(points[i-1],points[i],color,width,dash,true,true)

## Routes en sentier discret, sous les villes : liseré sombre et tirets clairs (brique quand la caravane
## est perdue), plus fins sur la vallée entière ; la route suivie ressort, les autres s’effacent.
func _draw_trade() -> void:
	if _trade_routes.is_empty(): return
	var unit:=1.0/_points()
	var followed:=str(_trade_plan.get("route",""))
	var quiet:=_trade_plan.has("markets") or not followed.is_empty()
	var thin:=_band=="vallee"
	for route:Dictionary in _trade_routes:
		var points:=_screen_path(route.path)
		if points.size()<2: continue
		var light:Color=TRADE_TRAIL if route.running else TRADE_LOST.lightened(.2)
		var focus:bool=route.id==followed
		var alpha:=1.0 if focus else (.38 if quiet else (.6 if thin else .9))
		var width:=(2.4 if focus else (1.1 if thin else 1.7))*unit
		_trade.draw_polyline(points,Color(INK,.42*alpha),width+2.2*unit,true)
		_dashes(points,Color(light,alpha),width,(4 if thin else 6)*unit)

## Pendant le tracé, au-dessus des villes : chemin prévu en trait d’or, marchés atteignables cerclés
## d’or (pulsation douce, figée par « Réduire les animations »), marchés déjà reliés cerclés de gris.
func _draw_trade_marks() -> void:
	if not _trade_plan.has("markets"): return
	var unit:=1.0/_points()
	var path:Array=_trade_plan.get("path",[])
	if path.size()>1:
		var points:=_screen_path(path)
		_trade_marks.draw_polyline(points,Color(INK,.55),4.6*unit,true)
		_trade_marks.draw_polyline(points,TRADE_GOLD,2.4*unit,true)
	var markets:Dictionary=_trade_plan.markets
	var chosen:=str(_trade_plan.get("destination",""))
	var radius:=clampf(SQRT_THREE*CELL*_zoom*.44,14*unit,28*unit)
	var pulse:=1.0+.07*sin(_phase*3.2) if ambient_active() else 1.0
	var view:=Rect2(Vector2.ZERO,size).grow(radius*2)
	for id:String in markets:
		var p:=screen_for_cell(id)
		if not view.has_point(p): continue
		if not markets[id]:
			_trade_marks.draw_arc(p,radius*.8,0,TAU,24,Color(PAPER,.6),1.2*unit,true)
			continue
		var r:=radius*(1.0 if id==chosen else pulse)
		_trade_marks.draw_circle(p,r,Color(TRADE_GOLD,.34 if id==chosen else .16))
		_trade_marks.draw_arc(p,r,0,TAU,32,Color(INK,.75),(4.6 if id==chosen else 3.6)*unit,true)
		_trade_marks.draw_arc(p,r,0,TAU,32,TRADE_GOLD,(2.8 if id==chosen else 2.0)*unit,true)

## Repères secondaires choisis par l’échelle, sans bascule à toucher (écran Territoires épuré) :
## vallée entière, aucun ; région, armées en marche, sièges et caravanes ; vue locale, les mêmes
## plus le gisement de chaque case visible (_place_deposits).
func filters_state() -> Dictionary:
	return {"deposits":_band=="local","armies":_band!="vallee","commerce":_band!="vallee"}

func secondary_count() -> int:
	return _secondary.size()

func zoom_band() -> String:
	return _band

func set_ui_occlusion(rects:Array[Rect2]) -> void:
	if rects==_occlusion: return
	_occlusion=rects.duplicate()
	_refresh()

func _position(cell:Vector2i) -> Vector2:
	return Vector2(SQRT_THREE*(cell.x+cell.y*.5),1.5*cell.y*PITCH)*CELL

func _surface(cell:Vector2i) -> Vector2:
	return _position(cell)

func _anchor() -> Vector2:
	return size*Vector2(.54,.48)

func _world(point:Vector2) -> Vector2:
	return _center+(point-_anchor())/_zoom

func _screen(position:Vector2) -> Vector2:
	return _anchor()+(position-_center)*_zoom

func screen_for_cell(id:String) -> Vector2:
	return _screen(_position(Map.coordinates(id)))

func _cell_at(point:Vector2) -> Vector2i:
	var p:=_world(point)/(Vector2(1,PITCH)*CELL)
	var q:=p.x/SQRT_THREE-p.y/3.0
	var r:=p.y*2/3.0
	var t:=-q-r
	var x:=roundi(q)
	var y:=roundi(r)
	var z:=roundi(t)
	if absf(x-q)>maxf(absf(y-r),absf(z-t)): x=-y-z
	elif absf(y-r)>absf(z-t): y=-x-z
	return Vector2i(x,y)

func _points() -> float:
	return Ui.point_scale(self) if is_inside_tree() else 1.0

func cell_width_points() -> float:
	return SQRT_THREE*CELL*_zoom*_points()

func _for_width(points:float) -> float:
	return points/(SQRT_THREE*CELL*_points())

func _region_width() -> float:
	return clampf(18.0+(size.x*_points()-390.0)*.0375,17.0,21.0)

func _home_center() -> Vector2:
	var id:String=_data.get("seats",{}).get(_seat,{}).get("capital",Map.ORIGIN)
	return _position(Map.coordinates(id))

func reset_camera() -> void:
	show_region()

func show_region() -> void:
	_center=_home_center()
	_zoom=_for_width(_region_width())
	_band="region"
	_was_placed=false
	_refresh()

func show_local() -> void:
	_zoom=_for_width(63.0)
	_band="local"
	_was_placed=true
	_refresh()

func show_overview() -> void:
	_zoom=_minimum_zoom()
	_center=(_anchor()-size*.5)/_zoom
	_band="vallee"
	_was_placed=true
	_refresh()

func _minimum_zoom() -> float:
	var width:=SQRT_THREE*CELL*(2*Map.radius()+1)
	var height:=CELL*PITCH*(3*Map.radius()+2)
	return maxf(.01,minf((size.x-8.0/_points())/width,(size.y-12.0/_points())/height))

func camera_state() -> Vector3:
	return Vector3(_center.x,_center.y,_zoom)

func restore_camera(saved:Vector3) -> void:
	if saved.z<=0: return
	_center=Vector2(saved.x,saved.y)
	_zoom=saved.z
	_was_placed=true
	_refresh()

func focus_cell(id:String,placement:=Vector2(.5,.47)) -> void:
	if not Map.valid(id): return
	_zoom=maxf(_zoom,_for_width(63.0))
	_center=_position(Map.coordinates(id))+(_anchor()-size*placement)/_zoom
	_was_placed=true
	_refresh()

func guide_camera(id: String) -> Vector3:
	var zoom := maxf(_for_width(63.0), _zoom)
	var center := _position(Map.coordinates(id)) + (_anchor() - size * Vector2(0.5, 0.44)) / zoom
	return Vector3(center.x, center.y, zoom)

func is_camera_offset() -> bool:
	return _center.distance_squared_to(_home_center())>1 or absf(cell_width_points()-_region_width())>.05

func _resized() -> void:
	if not _was_placed: show_region()
	else: _refresh()

func _limit_camera() -> void:
	var cell:=_cell_at(_anchor())
	if Map.distance(cell)>Map.radius():
		var scale_back:=Map.radius()/float(Map.distance(cell))
		_center*=scale_back
	_refresh()

func _update_band() -> void:
	var w:=cell_width_points()
	if _band=="vallee" and w>=16.0: _band="region"
	if _band=="region":
		if w<12.0: _band="vallee"
		elif w>=46.0: _band="local"
	if _band=="local" and w<42.0: _band="vallee" if w<12 else "region"

func _refresh() -> void:
	if not is_instance_valid(_objects) or size.x<=1 or size.y<=1: return
	var former_band:=_band
	_update_band()
	if former_band!=_band: _sectors_dirty=true
	_buildings.visible=_band=="local"
	var a:=_world(Vector2.ZERO)
	var scale_world:=Vector2(CELL,CELL*PITCH)
	_mat.set_shader_parameter("origin",a/scale_world)
	_mat.set_shader_parameter("extent",size/_zoom/scale_world)
	_mat.set_shader_parameter("local_grid",1.0 if _band=="local" else 0.0)
	_edge_strokes.set_shader_parameter("width_scale",1.0/(_zoom*_points()))
	var trans:=Transform2D(0.0,Vector2.ONE*_zoom,0.0,_anchor()-_center*_zoom)
	for layer in [_terrain,_paths,_lands,_buildings]:
		layer.transform=trans
	var area:=Rect2(a,size/_zoom)
	if not _world_window.encloses(area) or _captured_area>area.get_area()*2.5:
		_captured_area=area.get_area()
		_world_window=area.grow(maxf(CELL*4.0,minf(area.size.x,area.size.y)*.45))
		_flat_cells=_visible_cells(_world_window.grow(CELL))
		_deposit_sites_dirty=true
		_sectors_dirty=true
	if _sectors_dirty:
		_sectors_dirty=false
		var lod:=0 if _band=="vallee" else (1 if _band=="region" else 2)
		_relief_sectors.display(_terrain,_flat_cells,lod+3*int(_winter),12 if lod==0 else 5,_paint_relief_sector)
		_ownership_sectors.display(_lands,_flat_cells,0,8,_paint_ownership_sector)
		if _band=="local": _building_sectors.display(_buildings,_flat_cells,0,5,_paint_building_sector)
	_layout_labels()
	_plan_secondary()
	_features.queue_redraw()
	_trade.queue_redraw()
	_trade_marks.queue_redraw()
	_objects.queue_redraw()
	_captions.queue_redraw()
	_watch_ambience()
	map_view_changed.emit()

func _visible_cells(rect:Rect2) -> Array[Vector2i]:
	var cells:Array[Vector2i]=[]
	var top:=maxi(-Map.radius(),floori(rect.position.y/(1.5*PITCH*CELL)))
	var bottom:=mini(Map.radius(),ceili(rect.end.y/(1.5*PITCH*CELL)))
	for r in range(top,bottom+1):
		var low:=maxi(maxi(-Map.radius(),-r-Map.radius()),floori(rect.position.x/(CELL*SQRT_THREE)-r*.5))
		var high:=mini(mini(Map.radius(),-r+Map.radius()),ceili(rect.end.x/(CELL*SQRT_THREE)-r*.5))
		for q in range(low,high+1): cells.append(Vector2i(q,r))
	return cells

func render_cache_stats() -> Dictionary:
	return {"terrain_cells":_flat_cells.size(),"landform_draws":_landform_draws,"deposit_draws":_deposit_draws}


func _paint_relief_sector(target:RID,cells:Array[Vector2i],detail:int) -> void:
	_landform_draws+=1
	var batch:=Art.Ink.new(target)
	var lod:=detail%3
	var step:=9 if lod==0 else (3 if lod==1 else 1)
	for coord in cells:
		var seed_value:=posmod(hash(coord),429496729)
		if seed_value%step!=0: continue
		var id:=Map.key(coord)
		if _city_info.has(id) or not str(_data.get("tiles",{}).get(id,{}).get("building","")).is_empty(): continue
		var kind:=Map.terrain(coord)
		if kind=="colline" and seed_value%4!=0: continue
		if kind not in ["foret","montagne","colline"]: continue
		# Lisière : une case bordée de peu de cases du même terrain n’a qu’une chance sur
		# deux de porter son décor, et la région s’éclaircit vers sa voisine.
		if seed_value%2==1 and _edge_of_region(coord,kind): continue
		var key:="%s/%s/%s"%[kind,detail,seed_value%7]
		if not _relief_meshes.has(key):
			var ink:=Art.Ink.new(RID())
			Art.new(ink).valley_detail(Vector2.ZERO,Vector2i(seed_value%7,3),kind,detail>=3,lod==0)
			_relief_meshes[key]=ink.triangles()
		batch.place(_relief_meshes[key],_position(coord))
	batch.flush_models()

func _edge_of_region(coord:Vector2i,kind:String) -> bool:
	var same:=0
	for step:Vector2i in Map.NEIGHBORS:
		if Map.terrain(coord+step)==kind: same+=1
	return same<=3

func _draw_paths() -> void:
	var ink:=Art.Ink.new(_paths.get_canvas_item(),true)
	for path:Array in _routes:
		var points:=PackedVector2Array()
		for i in path.size():
			var p:=_position(path[i])
			if i==0 or i==path.size()-1:
				points.append(p)
			else:
				var a:=p.lerp(_position(path[i-1]),.32)
				var b:=p.lerp(_position(path[i+1]),.32)
				points.append(a)
				points.append(a.lerp(p,.5).lerp(p.lerp(b,.5),.5))
				points.append(b)
		ink.draw_polyline(points,Color("#655a466f"),1.35,true,true)
		ink.draw_polyline(points,Color("#c8b188d0"),.80,true,true)
	ink.flush()

func _owner_id(id:String) -> String:
	if _data.get("tiles",{}).has(id): return str(_data.tiles[id].city)
	if _data.get("kingdoms",{}).has(id): return id
	return str(_data.get("bot_tiles",{}).get(id,""))

func _bot_tint(id:String) -> Color:
	var cap:String=_data.get("bot_tiles",{}).get(id,id)
	var kingdom:Dictionary=_data.get("kingdoms",{}).get(cap,{})
	return BOT_COLORS.get(kingdom.get("id",""),KINGDOM_TINT) if not kingdom.is_empty() else Color.TRANSPARENT

func _owner_color(city:String) -> Color:
	var settlement:Dictionary=_data.get("cities",{}).get(city,{})
	if settlement.is_empty(): return _bot_tint(city)
	var seat:String=settlement.get("seat","1")
	var base:Color=SEAT_TINTS.get(seat,SEAT_TINTS["1"])
	if _is_capital(city): return base
	var salt:=posmod(city.hash(),11)/10.0
	return base.lerp(Color("#a37782") if salt<.5 else Color("#bcaa79"),.20+salt*.23)

func _is_capital(id:String) -> bool:
	var seat:String=_data.get("cities",{}).get(id,{}).get("seat","")
	return _data.get("seats",{}).get(seat,{}).get("capital","")==id

func _hex(origin:Vector2, factor:=1.0, closed:=false) -> PackedVector2Array:
	var polygon:=PackedVector2Array()
	for v in _corners: polygon.append(origin+v*factor)
	if closed: polygon.append(polygon[0])
	return polygon

func _rebuild_boundaries() -> void:
	var owners:={}
	for id:String in _data.get("kingdoms",{}): owners[id]=id
	for id:String in _data.get("bot_tiles",{}): owners[id]=_data.bot_tiles[id]
	for id:String in _data.get("tiles",{}): owners[id]=_data.tiles[id].city
	var towns:={}
	for owner:String in owners.values():
		if not towns.has(owner): towns[owner]=_owner_color(owner)
	var signature:=hash([owners,towns])
	var unstable:={}
	for id:String in _data.get("tiles",{}):
		var plot:Dictionary=_data.tiles[id]
		if plot.has(Map.UNSTABLE_KEY): unstable[id]=bool(plot.get(Influence.WARNED,false))
	signature=hash([signature,unstable])
	if signature==_boundary_stamp: return
	_boundary_stamp=signature
	_ownership_sectors.clear()
	_sectors_dirty=true
	_boundaries.clear()
	for id:String in owners:
		var owner:String=owners[id]
		var coord:=Map.coordinates(id)
		var tint:Color=towns[owner]
		var p:=_position(coord)
		var edges:=[]
		for side in 6:
			var adjacent:=Map.key(coord+Map.NEIGHBORS[(7-side)%6])
			var next:String=owners.get(adjacent,"")
			if next==owner or (not next.is_empty() and id>adjacent): continue
			var color:Color=tint if next.is_empty() else tint.lerp(towns[next],.5)
			edges.append([p+_corners[side],p+_corners[(side+1)%6],color])
		_boundaries[coord]={"p":p,"tint":tint,"edges":edges,"unstable":unstable.has(id),"warned":unstable.get(id,false)}
	_lands.queue_redraw()

func _paint_ownership_sector(target:RID,cells:Array[Vector2i],_detail:int) -> void:
	var ink:=Art.Ink.new(target,true)
	var visible:=[]
	for coord in cells:
		if _boundaries.has(coord):
			var land:Dictionary=_boundaries[coord]
			visible.append(land)
			ink.draw_hex_face(_hex(land.p),Color(land.tint,.21))
			if land.unstable: _draw_unstable(ink,land.p,1.0,land.warned)
	for land:Dictionary in visible:
		for edge:Array in land.edges:
			ink.draw_line(edge[0],edge[1],(edge[2] as Color).darkened(.39),1.5,true,true)
			ink.draw_line(edge[0],edge[1],edge[2],.91,true,true)
	ink.flush()

func _draw_lands() -> void:
	var ink:=Art.Ink.new(_lands.get_canvas_item(),true)
	var line:=1.0
	if Map.valid(_selected):
		var p:=_position(Map.coordinates(_selected))
		ink.draw_polyline(_hex(p,.94,true),Color("#183b37"),line*3.1,true,true)
		ink.draw_polyline(_hex(p,.94,true),Color("#f7d985"),line*1.5,true,true)
		if _pending_claim:
			for k in 6:
				for j in 3:
					var a:=p+_corners[k]*.80
					var b:=p+_corners[(k+1)%6]*.80
					ink.draw_line(a.lerp(b,j/3.0),a.lerp(b,(j+.55)/3.0),PAPER,line*1.5,true,true)
	ink.flush()

func _draw_unstable(ink:Art.Ink,p:Vector2,line:float,warned:bool) -> void:
	var hex:=_hex(p,.90)
	ink.draw_colored_polygon(hex,Color("#f0ddd43c"))
	for j in range(-4,5):
		var offset:=Vector2(j*CELL*.25,0)
		var stroke:=PackedVector2Array([p+offset+Vector2(-45,40),p+offset+Vector2(45,-40)])
		for cut:PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(stroke,hex):
			if cut.size()>1: ink.draw_line(cut[0],cut[-1],Color("#a45045") if warned else Color("#965a50"),line*.82,true,true)
	for j in 6:
		for k in 3:
			ink.draw_line(hex[j].lerp(hex[(j+1)%6],k/3.0),hex[j].lerp(hex[(j+1)%6],(k+.62)/3.0),Color("#954d47"),line*1.15,true,true)

func _city_width(info:Dictionary) -> float:
	var width:=13.0 if _band=="vallee" else (24.0 if _band=="region" else 50.0)
	if info.kind=="bourg": width*=.73
	return width/_points()

var _occupancy_stamp:=-1
var _building_stamp:=-1

func _retain_building_state() -> void:
	var occupied:=_city_info.keys()
	var models:=[]
	for id:String in _data.get("tiles",{}):
		var plot:Dictionary=_data.tiles[id]
		var kind:=str(plot.get("building",""))
		if kind.is_empty(): continue
		occupied.append(id)
		models.append([id,kind,plot.get("level",0),plot.get("damaged",false),_owner_color(plot.city)])
	var cover:=hash(occupied)
	var buildings:=hash(models)
	if cover!=_occupancy_stamp:
		_occupancy_stamp=cover
		_relief_sectors.clear()
		_sectors_dirty=true
	if buildings!=_building_stamp:
		_building_stamp=buildings
		_building_sectors.clear()
		_sectors_dirty=true

func _paint_building_sector(target:RID,cells:Array[Vector2i],_detail:int) -> void:
	var batch:=Art.Ink.new(target)
	for cell in cells:
		var id:=Map.key(cell)
		if _city_info.has(id): continue
		var plot:Dictionary=_data.get("tiles",{}).get(id,{})
		if str(plot.get("building","")).is_empty(): continue
		var pigment:=_owner_color(plot.city)
		var key:="%s/%s/%s/%s"%[plot.building,plot.level,plot.get("damaged",false),pigment.to_html()]
		if not _building_meshes.has(key):
			var ink:=Art.Ink.new(RID())
			Art.new(ink).building(Vector2.ZERO,plot,pigment)
			_building_meshes[key]=ink.triangles()
		batch.place(_building_meshes[key],_position(cell))
	batch.flush_models()

func _exit_tree() -> void:
	_relief_sectors.clear()
	_building_sectors.clear()
	_ownership_sectors.clear()
	_sectors_dirty=true

func _draw_features() -> void:
	for id: String in _cities_by_row:
		if not _city_boxes.has(id): continue
		var info:Dictionary=_city_info[id]
		City.draw(_features,info,screen_for_cell(id),_city_width(info),_night)

func _priority(id:String) -> int:
	if _is_capital(id): return 1 if _data.cities[id].seat==_seat else 2
	return 3 if _data.get("kingdoms",{}).has(id) else 4

func _occluded(rect:Rect2) -> bool:
	for blocker in _occlusion:
		if blocker.intersects(rect): return true
	return false

func _layout_labels() -> void:
	_label_rects.clear()
	_city_boxes.clear()
	var unit:=1.0/_points()
	var safe:=SafeArea.bounds(size,safe_insets).grow(-2*unit)
	var ids := _cities_by_priority
	if _selected in ids and ids[0] != _selected:
		ids = ids.duplicate()
		ids.erase(_selected)
		ids.push_front(_selected)
	for id:String in ids:
		var base:=screen_for_cell(id)
		var info:Dictionary=_city_info[id]
		var w:=_city_width(info)
		if safe.grow(w).has_point(base):
			_city_boxes[id]=Rect2(base-Vector2(w*.48,w*.65),Vector2(w*.96,w*.79))
		var b:Button=_labels[id]
		if not safe.has_point(base):
			b.hide()
			continue
		var label_size: Vector2 = info.label_size
		var dims := label_size * unit
		var offsets: Dictionary = info.offsets
		if not offsets.has(_band):
			offsets[_band] = _label_candidates(label_size, w / unit)
		for offset: Vector2 in offsets[_band]:
			var at := base + offset * unit - dims * 0.5
			at.x=clampf(at.x,safe.position.x,maxf(safe.position.x,safe.end.x-dims.x))
			var rect:=Rect2(at.round(),dims)
			if not safe.encloses(rect) or _occluded(rect): continue
			var free:=true
			for occupied:Rect2 in _label_rects.values():
				if occupied.grow(2.2*unit).intersects(rect):
					free=false
					break
			if not free: continue
			_label_rects[id]=rect
			b.position=rect.position
			b.size=rect.size
			break
		b.visible = _label_rects.has(id)


func _label_candidates(dims: Vector2, width: float) -> Array[Vector2]:
	var result: Array[Vector2] = [
		Vector2(0, -width * 0.70 - dims.y * 0.5), Vector2(0, width * 0.20 + dims.y * 0.5),
		Vector2(-dims.x * 0.5 - width * 0.46, 0), Vector2(dims.x * 0.5 + width * 0.46, 0),
	]
	for radius in range(1, 6):
		for dir: Vector2 in [Vector2(-0.82, -1), Vector2(0.82, -1), Vector2(0.82, 1),
				Vector2(-0.82, 1), Vector2(0, -1), Vector2(0, 1)]:
			result.append(Vector2(dir.x * dims.x * 0.36, dir.y * (dims.y + 2)) * radius)
	return result

func _draw_labels() -> void:
	var unit:=1.0/_points()
	for id:String in _label_rects:
		var rect:Rect2=_label_rects[id]
		var p:=screen_for_cell(id)
		var nearest:=p.clamp(rect.position,rect.end)
		if nearest.distance_to(p)>14*unit:
			_captions.draw_line(p,nearest,Color("#58675cd9"),unit,true)
	for id:String in _label_rects:
		var rect:Rect2=_label_rects[id]
		var info:Dictionary=_city_info[id]
		var badge:=Rect2(rect.end-Vector2(20,18)*unit,Vector2(18,16)*unit)
		_captions.draw_style_box(_nameplate,rect)
		_captions.draw_string(Ui.SANS,rect.position+Vector2(5,14)*unit,str(info.name),
			HORIZONTAL_ALIGNMENT_LEFT,maxf(0,rect.size.x-25*unit),maxi(8,roundi(12*unit)),INK)
		_captions.draw_rect(badge,_owner_color(id).darkened(.24))
		_captions.draw_string(Ui.SANS,badge.position+Vector2(0,12)*unit,str(info.rank) if int(info.rank)>0 else "?",
			HORIZONTAL_ALIGNMENT_CENTER,badge.size.x,maxi(8,roundi(11*unit)),Color.WHITE)


func _candidate(list:Array,family:String,kind:String,id:String,priority:int,resource:="",extra:Dictionary={}) -> void:
	if not Map.valid(id): return
	var base:=screen_for_cell(id)
	if kind=="army":
		var path:Array=extra.get("path",[])
		if path.size()>1 and Map.valid(str(path[1])):
			base=base.lerp(screen_for_cell(str(path[1])),float(extra.get("fraction",0)))
	elif kind=="trade" and Map.valid(str(extra.get("next",""))):
		base=base.lerp(screen_for_cell(str(extra.next)),float(extra.get("fraction",0)))
	if not Rect2(Vector2.ZERO,size).grow(-3.0).has_point(base): return
	list.append({"family":family,"kind":kind,"id":id,"priority":priority,"resource":resource,
		"extra":extra,"base":base,"distance":base.distance_squared_to(size*.5)})

func _plan_secondary() -> void:
	_secondary.clear()
	_deposit_markers.clear()
	var shown:=filters_state()
	if not shown.values().has(true): return
	var limit:=6 if _band=="region" else 8
	var candidates:=[]
	if shown.armies:
		for army:Dictionary in _army_markers: _candidate(candidates,"armies","army",army.cell,0,"",army)
		for id:String in _sieges: _candidate(candidates,"armies","siege",id,0)
		for id:String in Map.raid_sites(_profile): _candidate(candidates,"armies","raid",id,1)
	if shown.commerce:
		for trip:Dictionary in _caravans:
			var dest:String=trip.get("destination","")
			var position_id:String=trip.get("position","")
			var cell:=position_id if Map.valid(position_id) else dest
			_candidate(candidates,"commerce","caravan",cell,1,"",trip)
		for route:Dictionary in _trade_routes:
			if route.running and not route.spot.is_empty():
				_candidate(candidates,"commerce","trade",route.spot.cell,1,"",{"route":route.id,"next":route.spot.next,
					"fraction":route.spot.fraction,"leg":route.spot.leg,"escort":route.escort,"seat":_seat})
			elif not route.running and Map.valid(route.lost):
				_candidate(candidates,"commerce","trade_lost",route.lost,0,"",{"route":route.id,"wait":route.wait,
					"blocked":route.blocked,"seat":_seat})
	candidates.sort_custom(func(a:Dictionary,b:Dictionary)->bool:
		if (a.id==_selected)!=(b.id==_selected): return a.id==_selected
		if a.priority!=b.priority: return a.priority<b.priority
		if a.distance!=b.distance: return a.distance<b.distance
		return str(a.id)+str(a.kind)<str(b.id)+str(b.kind))
	var considered:={}
	# Une famille ne peut pas épuiser le budget avant qu’une famille suivante ait trouvé une place.
	for family in ["armies","commerce"]:
		for k in candidates.size():
			var item:Dictionary=candidates[k]
			if item.family!=family: continue
			considered[k]=true
			if _place_secondary(item,limit): break
	for k in candidates.size():
		if not considered.has(k):
			_place_secondary(candidates[k],limit)
	if shown.deposits: _place_deposits()
	_deposit_draws+=1

## Vue locale : un repère par case à ressource visible (avec une marge d’un repère autour de
## l’écran), toujours à la même place dans sa case. Ni budget ni tri par distance au centre : la
## couverture est homogène et stable pendant le glissement et le pincement (bug de Kévin, 2026-12-06 :
## 7 ou 8 repères en tache autour du centre). Les cases d’une vue locale font au moins 42 pt de
## large et les repères 23 pt : deux repères voisins ne se chevauchent jamais. Le bandeau, la
## légende et les cartouches se dessinent par-dessus ; le toucher ignore déjà ces zones.
func _place_deposits() -> void:
	if _deposit_sites_dirty: _collect_deposit_sites()
	var unit:=1.0/_points()
	var radius:=11.5*unit
	var view:=Rect2(Vector2.ZERO,size).grow(radius)
	# Sous le relief de la case, pour que montagnes, forêts et bâtiments restent lisibles.
	var lowered:=Vector2(0,SQRT_THREE*CELL*_zoom*.22)
	var beside_city:=Vector2(12,13)*unit
	for site:Dictionary in _deposit_sites:
		var base:=_screen(site.world)
		if not view.has_point(base): continue
		var point:=base+(beside_city if _city_boxes.has(site.id) else lowered)
		var rect:=Rect2(point-Vector2.ONE*radius,Vector2.ONE*radius*2.0)
		_secondary.append({"family":"deposits","kind":site.kind,"id":site.id,"priority":site.priority,
			"resource":site.resource,"extra":{},"base":base,"rect":rect,"members":[site.id]})
		_deposit_markers[site.id]=rect

func _collect_deposit_sites() -> void:
	_deposit_sites_dirty=false
	_deposit_sites.clear()
	var plots:Dictionary=_data.get("tiles",{})
	for cell in _flat_cells:
		var id:=Map.key(cell)
		var site:={"id":id,"world":_position(cell),"kind":"deposit"}
		if _essences.has(id):
			site.kind="essence"
			site.resource=str(_essences[id].resource)
			site.priority=2
		else:
			if not _deposit_cache.has(id): _deposit_cache[id]=Map.deposit(id,_profile)
			var deposit:Dictionary=_deposit_cache[id]
			if deposit.is_empty(): continue
			site.resource=str(deposit.resource)
			site.priority=3 if plots.get(id,{}).get("building","") in ["ferme","scierie","carriere"] else 4
		_deposit_sites.append(site)
	# Regroupés par emblème : le dessin enchaîne les mêmes textures (moins d’appels de rendu).
	_deposit_sites.sort_custom(func(a:Dictionary,b:Dictionary)->bool: return a.resource<b.resource)

func _place_secondary(item:Dictionary,limit:int) -> bool:
	var point:Vector2=item.base
	var unit:=1.0/_points()
	var radius:=11.5*unit
	for placed:Dictionary in _secondary:
		if placed.family==item.family and point.distance_to(placed.base)<radius*1.65:
			placed.members.append(item.id)
			return true
	if _secondary.size()>=limit: return false
	var offset:=Vector2(12,13)*unit if _city_boxes.has(item.id) else Vector2.ZERO
	var offsets:=[offset,offset+Vector2(0,18)*unit,offset+Vector2(-19,-8)*unit,offset+Vector2(20,-8)*unit]
	for ring in [1,2]:
		for direction:Vector2 in [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP,Vector2(.71,.71),Vector2(-.71,.71)]:
			offsets.append(direction*(18+ring*17)*unit)
	for step:Vector2 in offsets:
		var rect:=Rect2(point+step-Vector2.ONE*radius,Vector2.ONE*radius*2.0)
		if not SafeArea.bounds(size,safe_insets).encloses(rect) or _occluded(rect): continue
		var blocked:=false
		for r:Rect2 in _label_rects.values():
			if r.intersects(rect):
				blocked=true
				break
		if blocked: continue
		for placed:Dictionary in _secondary:
			if (placed.rect as Rect2).intersects(rect):
				blocked=true
				break
		if blocked: continue
		item["rect"]=rect
		item["members"]=[item.id]
		_secondary.append(item)
		return true
	return false

func _draw_blockades(unit: float) -> void:
	var at := int(_data.get("seats", {}).get(_seat, {}).get("at", 0))
	for cell: String in Commerce.Blockades.rows(_data):
		var row: Dictionary = Commerce.Blockades.rows(_data)[cell]
		if not Commerce.Blockades.active(_data, cell, row, at) \
				or Commerce.Diplomacy.enemies(_data, row["army"]["owner"], at).is_empty():
			continue
		var point := screen_for_cell(cell) + Vector2(0, -minf(13.0 * unit, cell_width_points() * unit * 0.3))
		if not Rect2(Vector2.ZERO, size).has_point(point):
			continue
		var radius := 8.0 * unit
		_objects.draw_circle(point, radius, Color("#71362f"), true, -1.0, true)
		_objects.draw_arc(point, radius, 0.0, TAU, 20, Color("#ffdd9c"), unit, true)
		var bar := Vector2(4.0, 0.0) * unit
		_objects.draw_line(point - bar, point + bar, Color("#ffdd9c"), 2.0 * unit, true)


func _draw_secondary() -> void:
	var art:=Art.new(_objects)
	var unit:=1.0/_points()
	_draw_blockades(unit)
	var unmarked := _attrition_cells.duplicate()
	for item:Dictionary in _secondary:
		var tint:Color=SEAT_TINTS.get(str(item.extra.get("seat","1")),KINGDOM_TINT)
		if item.kind=="army":
			var path:Array=item.extra.path
			for i in range(1,path.size()):
				if Map.valid(str(path[i])) and Map.valid(str(path[i-1])):
					_objects.draw_dashed_line(screen_for_cell(path[i-1]),screen_for_cell(path[i]),Color(tint,.86),1.25*unit,4*unit,true,true)
		if item.kind=="caravan":
			var origin:String=item.extra.get("origin","")
			var dest:String=item.extra.get("destination","")
			if Map.valid(origin) and Map.valid(dest):
				_objects.draw_dashed_line(screen_for_cell(origin),screen_for_cell(dest),Color("#8c684e"),1.4*unit,5*unit,true,true)
	_draw_deposit_pins(unit)
	for item:Dictionary in _secondary:
		if item.family=="deposits": continue
		var rect:Rect2=item.rect
		var point:=rect.get_center()
		var base:Vector2=item.base
		if point.distance_to(base)>8*unit: _objects.draw_line(base,point,Color("#4f615a"),unit,true)
		var edge:=TRADE_LOST.lightened(.25) if item.kind=="trade_lost" else Color("#edd093")
		_objects.draw_circle(point,9.5*unit,Color("#284440"),true,-1,true)
		_objects.draw_arc(point,9.5*unit,0,TAU,24,edge,(1.6 if item.kind=="trade_lost" else 1.0)*unit,true)
		match item.kind:
			"army":
				var path:Array=item.extra.path
				var heading:=(screen_for_cell(path[1])-base).normalized() if path.size()>1 else Vector2.RIGHT
				_objects.draw_set_transform(point,0,Vector2.ONE*unit*.65)
				art.marching_company(Vector2(2,7),heading,SEAT_TINTS.get(item.extra.seat,KINGDOM_TINT),item.extra.strength,_phase if ambient_active() else 0)
				_objects.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
			"raid","siege":
				_objects.draw_texture_rect(Ui.image("expéditions"),Rect2(point-Vector2.ONE*7*unit,Vector2.ONE*14*unit),false)
			"caravan":
				_objects.draw_texture_rect(Ui.image("marché"),Rect2(point-Vector2.ONE*7*unit,Vector2.ONE*14*unit),false)
			"trade":
				var ahead:=screen_for_cell(str(item.extra.next))-screen_for_cell(item.id)
				var heading:=ahead.normalized() if ahead.length()>.5 else Vector2.RIGHT
				var walking:bool=ambient_active() and item.extra.leg in ["aller","retour"]
				_objects.draw_set_transform(point,0,Vector2.ONE*unit*.6)
				art.trade_caravan(Vector2(0,7),heading,SEAT_TINTS.get(_seat,SEAT_TINTS["1"]),int(item.extra.escort),_phase if walking else 0.0)
				_objects.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
			"trade_lost":
				_objects.draw_line(point+Vector2(-4.5,-4.5)*unit,point+Vector2(4.5,4.5)*unit,TRADE_LOST.lightened(.35),2.2*unit,true)
				_objects.draw_line(point+Vector2(4.5,-4.5)*unit,point+Vector2(-4.5,4.5)*unit,TRADE_LOST.lightened(.35),2.2*unit,true)
				var caption:="%s · %s"%["Sans chemin" if item.extra.blocked else "Reprise",Format.duration(int(item.extra.wait)*60)]
				var font:=maxi(8,roundi(10*unit))
				var width:=Ui.SANS.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,font).x+8*unit
				var plate:=Rect2(point+Vector2(-width*.5,11.5*unit),Vector2(width,14*unit))
				plate.position.x=clampf(plate.position.x,0,maxf(0,size.x-width))
				_objects.draw_style_box(_nameplate,plate)
				_objects.draw_string(Ui.SANS,plate.position+Vector2(4*unit,10.5*unit),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,font,TRADE_LOST.darkened(.25))
		if item.members.size()>1:
			var at:=point+Vector2(7,-7)*unit
			_objects.draw_circle(at,6.8*unit,Color("#f0dfc1"))
			_objects.draw_string(Ui.SANS,at+Vector2(-7,3.8)*unit,str(item.members.size()),
				HORIZONTAL_ALIGNMENT_CENTER,14*unit,maxi(8,roundi(9*unit)),INK)
		if item.kind in ["army", "trade", "siege"] and unmarked.erase(item.id):
			_draw_attrition_dot(point, unit)
	for cell: String in unmarked:
		var point := screen_for_cell(cell)
		if Rect2(Vector2.ZERO, size).has_point(point):
			_draw_attrition_dot(point, unit)


func _draw_attrition_dot(point: Vector2, unit: float) -> void:
	_objects.draw_circle(point + Vector2(7.0, -7.0) * unit, 2.5 * unit, Color("#df9b63"), true, -1.0, true)

## Repères de gisement dessinés en deux passes : la pastille (disque et liseré cuits une fois dans
## une texture partagée), puis les emblèmes déjà rangés par ressource. Une centaine de repères ne
## coûte ainsi que quelques lots de rendu (un par texture), sous les armées et les caravanes.
func _draw_deposit_pins(unit:float) -> void:
	var pins:=_secondary.filter(func(item:Dictionary)->bool: return item.family=="deposits")
	if pins.is_empty(): return
	for item:Dictionary in pins:
		if _city_boxes.has(item.id): _objects.draw_line(item.base,(item.rect as Rect2).get_center(),Color("#4f615a"),unit,true)
	var disc:=_pin_texture()
	for item:Dictionary in pins:
		var point:=(item.rect as Rect2).get_center()
		_objects.draw_texture_rect(disc,Rect2(point-Vector2.ONE*PIN_REACH*unit,Vector2.ONE*PIN_REACH*2.0*unit),false)
	for item:Dictionary in pins:
		var point:=(item.rect as Rect2).get_center()
		var picture:Texture2D=Ui.RESOURCE_EMBLEMS.get(item.resource)
		if picture!=null: _objects.draw_texture_rect(picture,Rect2(point-Vector2.ONE*6.8*unit,Vector2.ONE*13.6*unit),false)
		else: _objects.draw_circle(point,4*unit,Art.ESSENCE_LIGHT.get(item.resource,PAPER))

## Demi-largeur de la pastille d’un gisement (pt) : disque de 9,5 pt et liseré d’un point.
const PIN_REACH := 10.5
var _pin_disc: ImageTexture

## Pastille d’un gisement (disque #284440, liseré #bedbbc d’un point à 9,5 pt), lissée, à plus de
## 3 pixels par point pour rester nette sur iPhone. Cuite une fois par carte (environ 5 000 pixels).
func _pin_texture() -> ImageTexture:
	if _pin_disc!=null: return _pin_disc
	const SIDE := 72
	var image:=Image.create_empty(SIDE,SIDE,false,Image.FORMAT_RGBA8)
	var per_pixel:=PIN_REACH*2.0/SIDE
	var fill:=Color("#284440")
	var edge:=Color("#bedbbc")
	for y in SIDE:
		for x in SIDE:
			var r:=Vector2(x+.5-SIDE*.5,y+.5-SIDE*.5).length()*per_pixel
			var disc:=clampf((9.5-r)/per_pixel+.5,0.0,1.0)
			var ring:=clampf((10.0-r)/per_pixel+.5,0.0,1.0)*(1.0-clampf((9.0-r)/per_pixel+.5,0.0,1.0))
			var alpha:=ring+disc*(1.0-ring)
			if alpha<=0.0: continue
			var tint:=(edge*ring+fill*disc*(1.0-ring))/alpha
			image.set_pixel(x,y,Color(tint.r,tint.g,tint.b,alpha))
	image.generate_mipmaps()
	_pin_disc=ImageTexture.create_from_image(image)
	return _pin_disc

func _set_light() -> void:
	var date:Dictionary=local_clock.call() if local_clock.is_valid() else Time.get_datetime_dict_from_system(false)
	var weather:bool=Ui.Motion.preferences.weather
	var hour:=int(date.hour)+int(date.minute)/60.0
	var key:="%s/%s/%s/%s"%[date.month,date.hour,date.minute,weather]
	if key==_light_key: return
	_light_key=key
	var winter:bool=int(date.month) in [12,1,2] and weather
	if _winter!=winter:
		_winter=winter
		_sectors_dirty=true
	_night=1.0-smoothstep(4.5,8.0,hour) if hour<12.0 else smoothstep(18.5,22.0,hour)
	var dawn:=exp(-pow((hour-6.75)/1.35,2))
	var evening:=exp(-pow((hour-18.5)/1.5,2))
	var light:=Color.WHITE.lerp(Color("#ffd8c6"),dawn*.60).lerp(Color("#ffcd96"),evening*.63)
	_mat.set_shader_parameter("mist",dawn if weather else 0.0)
	_mat.set_shader_parameter("daylight",light)
	_mat.set_shader_parameter("snow",1.0 if _winter else 0.0)
	_mat.set_shader_parameter("night",_night)
	_mat.set_shader_parameter("weather",1.0 if weather else 0.0)
	_features.queue_redraw()

func ambient_active() -> bool:
	return is_processing() and _ambient_left>0 and not _paused and is_visible_in_tree() and Ui.Motion.has_movement() and not Ui.Motion.power_saving()

func _watch_ambience(wake:=true) -> void:
	if not is_inside_tree() or not is_instance_valid(_back): return
	var active:=is_visible_in_tree() and not _paused and Ui.Motion.has_movement() and not Ui.Motion.power_saving() and RenderingServer.render_loop_enabled
	var amount:=1.0 if active and _winter else 0.0
	if _flakes!=amount:
		_flakes=amount
		_mat.set_shader_parameter("flakes",amount)
	if not active:
		_ambient_left=0
		set_process(false)
	elif wake:
		_ambient_left=10.0
		set_process(true)

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_PAUSED:
		_paused=true
		cancel_gesture()
		_watch_ambience()
	elif what==NOTIFICATION_APPLICATION_RESUMED:
		_paused=false
		if is_instance_valid(_terrain): _set_light()
		_watch_ambience()

func _process(delta:float) -> void:
	_watch_ambience(false)
	_ambient_left-=delta
	if _ambient_left<=0:
		set_process(false)
		return
	_ambient_tick+=delta
	if _ambient_tick<1.0/15.0: return
	_phase+=_ambient_tick
	_ambient_tick=0
	_mat.set_shader_parameter("clock",_phase)
	if not _army_markers.is_empty() or _trade_routes.any(func(route:Dictionary)->bool: return route.running):
		_objects.queue_redraw()
	if _trade_plan.has("markets"): _trade_marks.queue_redraw()

func cancel_gesture() -> void:
	_touches.clear()
	_pointer_down=false
	_dragged=false

func is_gesture_active() -> bool:
	return _pointer_down or not _touches.is_empty()

func _gui_input(event:InputEvent) -> void:
	if event is InputEventMouseButton and event.device!=InputEvent.DEVICE_ID_EMULATION:
		if event.button_index==MOUSE_BUTTON_LEFT: _pointer(event.position,event.pressed,event.double_click)
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom_at(event.position,1.17 if event.button_index==MOUSE_BUTTON_WHEEL_UP else .855)
		accept_event()
	elif event is InputEventMouseMotion and event.device!=InputEvent.DEVICE_ID_EMULATION and _pointer_down:
		_pan(event.position,event.relative)
		accept_event()
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index]=event.position
			if _touches.size()==1: _pointer(event.position,true,event.double_tap)
			else: _dragged=true
		else:
			_touches.erase(event.index)
			_dragged=_dragged or event.canceled
			if _touches.is_empty(): _pointer(event.position,false)
		accept_event()
	elif event is InputEventScreenDrag and _touches.has(event.index):
		if _touches.size()==2:
			var former:=_touches.values()
			var old:Vector2=(former[0]+former[1])*.5
			var distance:float=former[0].distance_to(former[1])
			_touches[event.index]=event.position
			var now:=_touches.values()
			var spread:float=now[0].distance_to(now[1])
			if distance>4 and spread>4:
				var center:Vector2=(now[0]+now[1])*.5
				_zoom_between(old,center,spread/distance)
		else:
			_touches[event.index]=event.position
			_pan(event.position,event.relative)
		accept_event()

func _zoom_at(point:Vector2,ratio:float) -> void:
	_zoom_between(point,point,ratio)

func _zoom_between(old:Vector2,now:Vector2,ratio:float) -> void:
	var anchor:=_world(old)
	_zoom=clampf(_zoom*ratio,_minimum_zoom(),_for_width(145))
	_center=anchor-(now-_anchor())/_zoom
	_was_placed=true
	_limit_camera()

func _pan(point:Vector2,relative:Vector2) -> void:
	_dragged=_dragged or point.distance_to(_starting)>=6.0/_points()
	if _dragged:
		_center-=relative/_zoom
		_was_placed=true
		_limit_camera()

func _pointer(point:Vector2,down:bool,double_tap:=false) -> void:
	if down:
		_pointer_down=true
		_dragged=false
		_starting=point
		_double_tap=double_tap
		return
	if not _pointer_down: return
	_pointer_down=false
	if _dragged or _occluded(Rect2(point,Vector2.ONE)) or not SafeArea.bounds(size,safe_insets).has_point(point): return
	if _double_tap:
		if is_camera_offset(): show_region()
		else: show_overview()
		return
	var cell:=Map.key(_cell_at(point))
	if _trade_plan.get("markets",{}).get(cell,false):
		location_selected.emit(cell)
		return
	if _city_boxes.has(cell) and point.distance_to(screen_for_cell(cell))<6/_points():
		location_selected.emit(cell)
		return
	for id:String in _label_rects:
		if (_label_rects[id] as Rect2).has_point(point):
			location_selected.emit(id)
			return
	var closest:=""
	var distance:=INF
	for id:String in _city_boxes:
		if (_city_boxes[id] as Rect2).has_point(point):
			var dist:=screen_for_cell(id).distance_squared_to(point)
			if dist<distance:
				distance=dist
				closest=id
	if closest!="":
		location_selected.emit(closest)
		return
	for item:Dictionary in _secondary:
		if (item.rect as Rect2).has_point(point):
			_open_secondary(item)
			return
	var route:=_trade_route_at(point)
	if not route.is_empty():
		trade_route_selected.emit(route)
		return
	# Cartouches (20 pt) et repères (23 pt) se dessinent petits, mais leur cible fait
	# au moins 44 × 44 pt : un toucher voisin choisit la cible la plus proche.
	var nearest:Variant=null
	var best:=INF
	for id:String in _label_rects:
		var rect:Rect2=_label_rects[id]
		if touch_rect(rect).has_point(point) and rect.get_center().distance_squared_to(point)<best:
			best=rect.get_center().distance_squared_to(point)
			nearest=id
	for item:Dictionary in _secondary:
		var rect:Rect2=item.rect
		if touch_rect(rect).has_point(point) and rect.get_center().distance_squared_to(point)<best:
			best=rect.get_center().distance_squared_to(point)
			nearest=item
	if nearest is String:
		location_selected.emit(nearest)
		return
	if nearest is Dictionary:
		_open_secondary(nearest)
		return
	# Au-delà du rayon peint de la géographie, la mer décorative ne répond pas.
	if Map.valid(cell) and Map.distance(Map.coordinates(cell))<=Map.radius(): location_selected.emit(cell)


## Choisit le tracé le plus proche, en laissant les marchés prendre la main pendant le tracé.
func _trade_route_at(point:Vector2) -> String:
	if _trade_plan.has("markets"): return ""
	var closest:=""
	var reach:=10.0/_points()
	var best:=reach*reach
	for route:Dictionary in _trade_routes:
		var path:=_screen_path(route.path)
		for i in range(1,path.size()):
			var on_route:=Geometry2D.get_closest_point_to_segment(point,path[i-1],path[i])
			var distance:=point.distance_squared_to(on_route)
			if distance<best:
				closest=route.id
				best=distance
	return closest


## Zone tactile d’un cartouche ou d’un repère : son dessin, agrandi à 44 × 44 pt au minimum.
func touch_rect(rect:Rect2) -> Rect2:
	var minimum:=44.0/_points()
	var grow:=Vector2(maxf(0.0,minimum-rect.size.x),maxf(0.0,minimum-rect.size.y))*.5
	return rect.grow_individual(grow.x,grow.y,grow.x,grow.y)


func _open_secondary(item:Dictionary) -> void:
	var distinct:={}
	for member:String in item.members: distinct[member]=true
	if item.kind in ["trade","trade_lost"] and distinct.size()==1:
		trade_route_selected.emit(str(item.extra.route))
		return
	if distinct.size()>1:
		var average:=Vector2.ZERO
		for member:String in distinct:
			average+=_position(Map.coordinates(member))
		_center=average/float(distinct.size())
		_zoom=maxf(_for_width(63.0),minf(_for_width(145.0),_zoom*1.65))
		_was_placed=true
		_refresh()
	else:
		location_selected.emit(item.id)
