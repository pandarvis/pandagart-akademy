extends Node
## Vallée v3 — captures de contrôle de l’onglet Territoires (vraie géographie).
##
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --rendering-method gl_compatibility \
##     --resolution 430x932 --path . res://tools/geography/valley_v3_capture.tscn -- --geography-capture
##
## Même chemin que le client d’une vallée à deux (instantané de valley_session) sur une
## carte v3 neuve dont chaque siège tient son premier anneau. Les images vont dans
## docs/captures/geographie-v3/ (ou PANDAGART_GEOGRAPHY_CAPTURES) : vallée entière, terres
## de chaque siège, la plus grande forêt et la plus longue chaîne de montagnes.

const Game = preload("res://main.tscn")
const Fixture = preload("res://tests/support/city_fixture.gd")
const Territory = preload("res://scripts/territory.gd")
const Map = preload("res://scripts/territory_map.gd")
const Strategy = preload("res://scripts/strategy.gd")
const FOLDER := "res://docs/captures/geographie-v3"

var game
var measures := {}


func _ready() -> void:
	if "--geography-capture" in OS.get_cmdline_user_args():
		call_deferred("_run")


func _settle(frames := 4) -> void:
	for i in frames:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw


func _folder() -> String:
	var chosen := OS.get_environment("PANDAGART_GEOGRAPHY_CAPTURES")
	return chosen if not chosen.is_empty() else ProjectSettings.globalize_path(FOLDER)


func _frame(key: String, detail: Dictionary) -> void:
	await _settle(3)
	var pixels := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(_folder())
	pixels.save_png(_folder().path_join(key + ".png"))
	detail["size"] = "%d × %d" % [pixels.get_width(), pixels.get_height()]
	detail["calls"] = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	measures[key] = detail


## Cadre la caméra sur une case, à la largeur de case donnée (points).
func _look(atlas, cell: Vector2i, width: float) -> void:
	var zoom: float = atlas._for_width(width)
	var position: Vector2 = atlas._position(cell)
	atlas.restore_camera(Vector3(position.x, position.y, zoom))


## Plus grande zone d’un seul tenant d’un terrain et sa case la plus centrale.
func _largest(kind: String) -> Dictionary:
	var seen := {}
	var best: Array[Vector2i] = []
	for q in range(-Map.RADIUS, Map.RADIUS + 1):
		for r in range(maxi(-Map.RADIUS, -q - Map.RADIUS), mini(Map.RADIUS, Map.RADIUS - q) + 1):
			var start := Vector2i(q, r)
			if seen.has(start) or Map.terrain(start, Map.VALLEY_V3) != kind:
				continue
			var part: Array[Vector2i] = [start]
			seen[start] = true
			var index := 0
			while index < part.size():
				var cell := part[index]
				index += 1
				for offset: Vector2i in Map.NEIGHBORS:
					var next := cell + offset
					if not seen.has(next) and Map.distance(next) <= Map.RADIUS and Map.terrain(next, Map.VALLEY_V3) == kind:
						seen[next] = true
						part.append(next)
			if part.size() > best.size():
				best = part
	var sum := Vector2.ZERO
	for cell in best:
		sum += Vector2(cell)
	var middle := sum / maxf(1.0, best.size())
	var center := best[0]
	for cell in best:
		if Vector2(cell).distance_to(middle) < Vector2(center).distance_to(middle):
			center = cell
	return {"cells": best.size(), "center": center}


func _run() -> void:
	game = Game.instantiate()
	game.save_folder = "user://recette-geographie-v3"
	add_child(game)
	game.set_process(false)
	game._valley.set_process(false)
	var now := int(Time.get_unix_time_from_system())
	var city = Fixture.established(now)
	Strategy.ensure(city)
	city.strategy_data["premiere_lanterne"] = {"phase": "done", "skipped": true, "visits": {}}
	city.levels["academie"] = 3
	city.allegiance = "aube"
	var board: Dictionary = Territory.new_map(now, true, Map.VALLEY_V3)
	Map.use_map(board)
	# Chaque siège tient son premier anneau : ses terres se lisent sur la carte.
	for seat: String in ["1", "2"]:
		var capital: String = board.seats[seat].capital
		for offset: Vector2i in Map.NEIGHBORS:
			var id := Map.key(Map.coordinates(capital) + offset)
			if not board.tiles.has(id) and Map.terrain(Map.coordinates(id), Map.VALLEY_V3) != "eau":
				board.tiles[id] = {"city": capital, "building": "", "level": 0}
	game._valley_seat = 1
	game._valley.state = "connecting"
	game._valley._deliver(city.snapshot(), {"seat": 2, "online": true, "level": 3}, board,
		{"finished": [], "rivals": []}, {})
	game.navigate("territoires")
	game.render(true)
	var atlas = game.map.atlas
	# Lumière de juin à 11 h : sans neige, les régions se lisent à leur couleur.
	atlas.local_clock = func() -> Dictionary: return {"month": 6, "hour": 11, "minute": 0}
	atlas._set_light()
	await _settle(6)
	atlas.show_overview()
	await _frame("01-vallee", {"vue": "vallée entière", "profil": Map.profile_of(board)})
	atlas.show_region()
	await _frame("02-terres-pandagart", {"vue": "terres du siège 1", "case": board.seats["1"].capital})
	var lunargent := Map.coordinates(board.seats["2"].capital)
	_look(atlas, lunargent, atlas._region_width())
	await _frame("03-terres-lunargent", {"vue": "terres du siège 2", "case": Map.key(lunargent)})
	var forest := _largest("foret")
	_look(atlas, forest["center"], 13.0)
	await _frame("04-region-foret", {"vue": "plus grande forêt", "case": Map.key(forest["center"]), "cases": forest["cells"]})
	var chain := _largest("montagne")
	_look(atlas, chain["center"], 13.0)
	await _frame("05-chaine-montagnes", {"vue": "plus grande chaîne", "case": Map.key(chain["center"]), "cases": chain["cells"]})
	_look(atlas, chain["center"], 24.0)
	await _frame("06-chaine-detail", {"vue": "chaîne de près", "case": Map.key(chain["center"])})
	var out := FileAccess.open(_folder().path_join("mesures.json"), FileAccess.WRITE)
	out.store_string(JSON.stringify(measures, "  "))
	out.close()
	get_tree().quit(0)
