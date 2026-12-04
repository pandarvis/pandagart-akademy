extends Node
## Capture the actual Territoires tab using the same two-seat snapshot path as the client.
const Game = preload("res://main.tscn")
const Fixture = preload("res://tests/support/city_fixture.gd")
const Territory = preload("res://scripts/territory.gd")
const Map = preload("res://scripts/territory_map.gd")
const Strategy = preload("res://scripts/strategy.gd")

var game
var board: Dictionary
var local_city: String
var second_city: String
var measures := {}
var watching_case := false
var case_peak := 0


func _observe_draw() -> void:
	if watching_case:
		case_peak = maxi(case_peak, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))


func _ready() -> void:
	if "--atlas-capture" in OS.get_cmdline_user_args():
		call_deferred("_run")


func _settle(frames := 4) -> void:
	for i in frames:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw


func _frame(key: String) -> void:
	await _settle(2)
	var pixels := get_viewport().get_texture().get_image()
	var calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var primitives := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	if "/" not in key:
		measures[key] = {"calls":calls, "primitives":primitives, "width":pixels.get_width(), "height":pixels.get_height()}
	var bytes := pixels.save_png_to_buffer()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.atlasFrame(%s,%s)" % [JSON.stringify(key), JSON.stringify(Marshalls.raw_to_base64(bytes))], true)
	else:
		var folder := OS.get_environment("PANDAGART_ATLAS_CAPTURES")
		DirAccess.make_dir_recursive_absolute(folder.path_join(key).get_base_dir())
		pixels.save_png(folder.path_join(key + ".png"))


func _detail(id: String, key: String) -> void:
	case_peak = 0
	watching_case = true
	game.map.select_cell(id)
	await get_tree().create_timer(0.52).timeout
	await _frame(key)
	watching_case = false
	measures[key]["opening_peak_calls"] = case_peak


func _back() -> void:
	game.dismiss_details()
	await get_tree().create_timer(0.40).timeout
	await _settle()


func _run() -> void:
	RenderingServer.frame_post_draw.connect(_observe_draw)
	game = Game.instantiate()
	game.save_folder = "user://recette-atlas-integration"
	add_child(game)
	game.set_process(false)
	game._valley.set_process(false)
	var now := int(Time.get_unix_time_from_system())
	var city = Fixture.established(now)
	Strategy.ensure(city)
	city.strategy_data["premiere_lanterne"] = {"phase":"done","skipped":true,"visits":{}}
	city.levels["academie"] = 4
	city.allegiance = "aube"
	board = Territory.new_map(now, true, Map.new_games)
	Map.use_map(board)
	local_city = board.seats["1"].capital
	second_city = board.seats["2"].capital
	board.cities[local_city].name = "Aubefeuille"
	board.cities[second_city].name = "Lunargent"
	var origin := Map.coordinates(local_city)
	var bourg := Map.key(origin + Vector2i(-2,1))
	board.cities[bourg] = board.cities[local_city].duplicate(true)
	board.cities[bourg].merge({"name":"Bourg du Saule", "population":0}, true)
	board.tiles[bourg] = {"city":bourg,"building":"prevot","level":2}
	var influence = preload("res://scripts/territory_influence.gd")
	for radius in range(1,4):
		for q in range(-radius,radius+1):
			for r in range(-radius,radius+1):
				var axial := origin + Vector2i(q,r)
				var id := Map.key(axial)
				if Map.distance(axial,origin) != radius or board.tiles.has(id) or Map.is_river(axial):
					continue
				if influence.held_tiles(board,"1").size() >= influence.capacity(city.population,4) + 1:
					break
				board.tiles[id] = {"city":local_city,"building":"","level":0}
	var frontier: String = influence.held_tiles(board,"1")[0]
	board.tiles[frontier][Map.UNSTABLE_KEY] = now
	game._valley_seat = 1
	game._valley.state = "connecting"
	game._valley._deliver(city.snapshot(), {"seat":2, "online":true,"level":3}, board,
		{"finished":[], "rivals":[]}, {})
	game.navigate("territoires")
	game.render(true)
	var atlas = game.map.atlas
	await _settle(6)
	atlas.show_overview()
	await _frame("01-vallee")
	measures["overview_cities"] = atlas._label_rects.keys()
	atlas.show_region()
	await _frame("02-region")
	measures["region_labels"] = {"visible": atlas._label_rects.keys(), "free":str(game.shell.stage_space.get_global_rect()), "covered":str(atlas._occlusion)}
	for hour: int in [7, 12, 17, 22]:
		atlas.local_clock = func() -> Dictionary: return {"month":12, "hour":hour, "minute":0}
		atlas._set_light()
		await _frame("decembre-%02dh" % hour)
	for i in 12:
		var simulated_hour := (6 + i * 2) % 24
		atlas.local_clock = func() -> Dictionary: return {"month":12, "hour":simulated_hour, "minute":0}
		atlas._set_light()
		await _frame("lumiere/%03d" % i)
	atlas.local_clock = Callable()
	atlas._set_light()
	atlas.show_local()
	await _frame("03-local")
	for i in 3:
		game.map._filter_toggles[i].button_pressed = true
	await _frame("04-filtres")
	for i in 3:
		game.map._filter_toggles[i].button_pressed = false
	await _detail(local_city, "05-capitale")
	var diorama = game.map._inspection
	diorama._begin(0, Vector2(26,80))
	for i in 12:
		diorama._drag(Vector2(26+12*i,80))
		await _frame("rotation/%03d" % i)
	await _back()
	await _detail(second_city, "06-lunargent")
	await _back()
	var bot: String = board.kingdoms.keys()[0]
	await _detail(bot, "07-cite-du-jeu")
	await _back()
	await _detail(bourg, "08-bourg")
	await _back()
	await _detail(frontier, "09-instable")
	await _back()
	atlas.show_region()
	await _frame("plongee/%03d" % 0)
	var speed := Engine.time_scale
	Engine.time_scale = 0.30
	game.map.select_cell(frontier)
	for i in range(1,6):
		await _frame("plongee/%03d" % i)
	await get_tree().create_timer(0.45).timeout
	var tile = game.map._inspection
	tile._begin(0,Vector2(70,80))
	for i in range(6,9):
		tile._drag(Vector2(70 + 25*(i-5),80))
		await _frame("plongee/%03d" % i)
	game.dismiss_details()
	for i in range(9,12):
		await _frame("plongee/%03d" % i)
	Engine.time_scale = speed
	await _settle(6)
	for rank in range(1,6):
		city.levels["academie"] = rank
		game._valley._deliver(city.snapshot(), {"seat":2,"online":true,"level":3}, board, {"finished":[],"rivals":[]},{})
		await _detail(local_city, "rang-%d" % rank)
		await _back()
	atlas.show_region()
	var start: Vector3 = atlas.camera_state()
	atlas.show_local()
	var finish: Vector3 = atlas.camera_state()
	for i in 12:
		atlas.restore_camera(start.lerp(finish, smoothstep(0.0,11.0,float(i))))
		await _frame("travelling/%03d" % i)
	var path := [Map.key(origin+Vector2i(-2,2)), Map.key(origin+Vector2i(-1,2)), Map.key(origin+Vector2i(0,2))]
	var trip := {"seat":"1","status":"marching","origin":local_city, "destination":second_city, "position":path[0], "path":path, "arrival_at":now+300, "strength":8}
	var snapshot: Dictionary = city.snapshot()
	snapshot["wars"] = {"marche":{"lead":"1","status":"marching","target":second_city,"marches":[trip]}}
	game.map._filter_toggles[1].button_pressed = true
	for i in 12:
		var step := 0 if i < 6 else 1
		trip.position = path[step]
		trip.fraction = float(i%6) / 5.0
		game._valley._deliver(snapshot, {"seat":2, "level":3, "online":true}, board, {"finished":[], "rivals":[]}, {})
		await _frame("marche/%03d" % i)
	await _frame("10-armee")
	var distances := {}
	for id: String in board.kingdoms:
		distances[board.kingdoms[id].name] = [Map.distance(origin, Map.coordinates(id)), Map.distance(Map.coordinates(second_city), Map.coordinates(id))]
	measures["geometry"] = {"profile":Map.profile_of(board),"distances_from_seats": distances,"capital":local_city,"second":second_city,"second_distance": Map.distance(Map.coordinates(local_city), Map.coordinates(second_city)), "kingdom":bot}
	get_window().size = Vector2i(390,844)
	await _settle(5)
	atlas.show_region()
	await _frame("11-region-390")
	var peak := 0
	for entry in measures.values():
		if entry is Dictionary:
			peak = maxi(peak, maxi(int(entry.get("calls", 0)), int(entry.get("opening_peak_calls", 0))))
	var within_ceiling := peak > 0 and peak <= 302
	measures["budget"] = {"peak":peak, "ceiling":302, "within_ceiling":within_ceiling}
	if not within_ceiling:
		push_error("Budget graphique du panorama dépassé : %d / 302" % peak)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.atlasData=%s;window.atlasDone=true" % JSON.stringify(measures),true)
	else:
		var out := FileAccess.open(OS.get_environment("PANDAGART_ATLAS_CAPTURES").path_join("mesures.json"), FileAccess.WRITE)
		out.store_string(JSON.stringify(measures, "  "))
		get_tree().quit(0 if within_ceiling else 1)
