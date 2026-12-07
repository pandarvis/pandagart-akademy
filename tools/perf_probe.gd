extends "res://tests/support/muted_scene_tree.gd"
## Profil reproductible en portrait, avec le même scénario en headless et en GL Compatibility.

const Atlas = preload("res://scripts/hex_atlas.gd")
const City = preload("res://scripts/city_stage.gd")
const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Territory = preload("res://scripts/territory.gd")
const Map = preload("res://scripts/territory_map.gd")
const Strategy = preload("res://scripts/strategy.gd")
const WarMap = preload("res://scripts/war_map.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Demo = preload("res://scripts/city_demo.gd")
const START := 1_800_000_000
const FRAMES := 90
const PORTRAIT := Vector2i(390, 844)

var _headless := DisplayServer.get_name() == "headless"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Le scénario de référence envoie ses deux armées sur les repaires historiques.
	Map.new_games = Map.HISTORIC
	root.size = PORTRAIT
	root.content_scale_size = PORTRAIT
	root.gui_embed_subwindows = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	OS.low_processor_usage_mode = false
	print("Godot %s · %s · %s · %s" % [Engine.get_version_info()["string"],
		OS.get_name(), DisplayServer.get_name(), OS.get_processor_name()])
	await _frame()
	_memory("initial")
	var world := _load_advanced_game()
	if world == null:
		quit(1)
		return
	var atlas := Atlas.new()
	atlas.size = PORTRAIT
	atlas.sync(Territory.map_state(world), "1", "")
	atlas.sync_wars(WarMap.seat_view(Territory.map_state(world), "1"))
	root.add_child(atlas)
	atlas.show_overview()
	await _sample("vue d’ensemble au repos", func(_i: int) -> void: pass)
	atlas.restore_camera(Vector3(0, 0, 0.80))
	await _sample("zoom serré au repos", func(_i: int) -> void: pass)
	await _sample("glissement à 0,80", func(i: int) -> void:
		atlas.restore_camera(Vector3(sin(i * 0.037) * 650.0, i * 4.0, 0.80)))
	await _sample("zoom continu", func(i: int) -> void:
		atlas.restore_camera(Vector3(0, 0, lerpf(0.23, 1.28, float(i) / (FRAMES - 1)))))
	atlas.free()
	world = null
	await _frame()
	_memory("carte fermée")
	var city := City.new()
	var demo := Demo.create_world(START)
	city.size = PORTRAIT
	city.lots = demo.lots
	city.levels = demo.levels
	for id in demo.lots:
		city.lot_access[id] = true
	root.add_child(city)
	city.zoom_limit = Demo.CAMERA_ZOOM_LIMIT
	city.set_camera_view(Demo.CAMERA_CENTER, Demo.CAMERA_ZOOM)
	await _sample("cité développée animée", func(_i: int) -> void: pass)
	_mesh_counts(city)
	city.free()
	await _frame()
	_memory("cité fermée")
	quit()


func _load_advanced_game() -> World:
	var seed := Demo.create_world(START)
	var atlas := Territory.map_state(seed)
	var towns := ["0:0"]
	for r in range(-18, 19):
		for q in range(-18, 19):
			var cell := Vector2i(q, r)
			var id := Map.key(cell)
			if (atlas["tiles"].has(id) or atlas["kingdoms"].has(id) or id in Map.RAID_SITES
					or Map.terrain(cell) == "eau"):
				continue
			if q % 6 == 0 and r % 6 == 0:
				towns.append(id)
				atlas["cities"][id] = {"name": "Bourg " + id, "seat": "1", "population": 22,
					"food": 68.0, "specialty": "equilibre", "hungry": false}
				atlas["tiles"][id] = {"city": id, "building": "prevot", "level": 1}
			else:
				var building := "guet" if posmod(q + r, 5) == 0 else ""
				atlas["tiles"][id] = {"city": towns[-1], "building": building,
					"level": 1 if not building.is_empty() else 0}
	Strategy.ensure(seed)
	seed.strategy_data["units"]["garde"] = 320
	seed.strategy_data["heroes"]["runes"] = true
	seed.strategy_data["heroes"]["flamme"] = true
	Strategy.select_hero(seed, "runes")
	var siege := WarMap.perform(atlas, {"1": seed}, "1", ["envoyer", "2:0", {"garde": 120}])
	if not siege["ok"]:
		push_error("Échec du départ vers le siège : %s" % [siege])
		return null
	var saved_at: int = siege["arrival_at"]
	Actions.advance(seed, saved_at)
	Strategy.select_hero(seed, "flamme")
	var march := WarMap.perform(atlas, {"1": seed}, "1", ["envoyer", "-3:1", {"garde": 120}])
	var folder := "res://.godot/perf-probe-%s" % Time.get_ticks_usec()
	if not march["ok"] or not Store.new(folder).save(seed, saved_at):
		push_error("Échec de préparation de la sauvegarde du profil : %s" % [march])
		return null
	var times: Array[float] = []
	var loaded: World
	for i in 12:
		var before := Time.get_ticks_usec()
		loaded = Store.new(folder).load_world(saved_at)
		times.append((Time.get_ticks_usec() - before) / 1000.0)
	DirAccess.remove_absolute(folder.path_join("a.json"))
	DirAccess.remove_absolute(folder)
	var restored := Territory.map_state(loaded)
	var wars := WarMap.seat_view(restored, "1")
	if (restored["tiles"].size() != atlas["tiles"].size() or wars.get(siege["war_id"], {}).get("status") != "besieging"
			or wars.get(march["war_id"], {}).get("status") != "marching"):
		push_error("La sauvegarde avancée n’a pas été restaurée.")
		return null
	print("Chargement · %d terres, %d villes, %d campagnes (siège et marche) · %s" % [
		restored["tiles"].size(), restored["cities"].size(), wars.size(), _times(times)])
	return loaded


func _sample(label: String, update: Callable) -> void:
	for i in 8:
		await _frame()
	var times: Array[float] = []
	var draws := 0
	for i in FRAMES:
		var before := Time.get_ticks_usec()
		update.call(i)
		await _frame()
		times.append((Time.get_ticks_usec() - before) / 1000.0)
		if not _headless:
			draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	print("%s · %s · draw calls moy. %s" % [label, _times(times),
		"n/d (headless)" if _headless else "%.1f" % (float(draws) / FRAMES)])
	_memory(label)
	var capture_dir := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--captures="):
			capture_dir = arg.trim_prefix("--captures=")
	if not _headless and not capture_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(capture_dir)
		var image := root.get_texture().get_image()
		image.save_png(capture_dir.path_join(label.validate_filename() + ".png"))


func _frame() -> void:
	if _headless:
		await process_frame
	else:
		await RenderingServer.frame_post_draw
	# Resume outside the renderer callback so the next update reaches the following frame.
	await process_frame


func _times(times: Array[float]) -> String:
	times.sort()
	return "p50 %.2f ms · p95 %.2f ms · max %.2f ms" % [
		times[times.size() / 2], times[ceili(times.size() * 0.95) - 1], times[-1]]


func _memory(label: String) -> void:
	print("%s · nœuds %d · orphelins %d · mémoire Godot %.2f Mio · VRAM %.2f Mio" % [
		label, get_node_count(), Node.get_orphan_node_ids().size(), OS.get_static_memory_usage() / 1048576.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0])


func _mesh_counts(city: Node) -> void:
	var instances := city.find_children("*", "MeshInstance3D", true, false)
	var meshes := {}
	var materials := {}
	var surfaces := 0
	for part: MeshInstance3D in instances:
		meshes[part.mesh] = true
		for i in part.mesh.get_surface_count():
			surfaces += 1
			materials[part.get_active_material(i)] = true
	print("Cité · %d instances, %d maillages, %d surfaces, %d matériaux" % [
		instances.size(), meshes.size(), surfaces, materials.size()])
