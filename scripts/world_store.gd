extends RefCounted

const PopulationMigration = preload("res://scripts/population_migration.gd")
const ArmyMigration = preload("res://scripts/army_migration.gd")
const World = preload("res://scripts/world.gd")
const TerritoryMigration = preload("res://scripts/territory_migration.gd")
const Territory = preload("res://scripts/territory.gd")
const Strategy = preload("res://scripts/strategy.gd")
const WarMap = preload("res://scripts/war_map.gd")
const Commerce = preload("res://scripts/commerce.gd")
const TerritoryMap = preload("res://scripts/territory_map.gd")
## 2 : habitants en personnes (P1). 3 : troupes en soldats (P2, armées de masse).
const SAVE_VERSION := 3
const MAX_OFFLINE_SECONDS := 24 * 3600

var recovered := false
var new_city := false
var read_only := false
var _folder: String
var _revision := 0
var _solo := true
var _resume_at := 0


func _init(folder := "user://") -> void:
	_folder = folder


func load_world(timestamp: int, solo := true) -> RefCounted:
	var world := World.new(timestamp)
	_solo = solo
	var checked := _read_disk(timestamp)
	_revision = checked["revision"]
	_resume_at = checked.get("resume_at", timestamp)
	recovered = checked["recovered"]
	read_only = checked["read_only"]
	new_city = not checked.has("world") and not read_only
	if checked.has("world"):
		world = checked["world"]
		var atlas: Variant = world.strategy_data.get(TerritoryMap.SOLO_KEY)
		if atlas is Dictionary and atlas.has("seats") and not atlas.has(WarMap.Attrition.MIGRATION_KEY) \
				and (not WarMap.attrition_armies(atlas).is_empty() or not Commerce.attrition_escorts(atlas, world.now).is_empty()):
			WarMap.Attrition.migrate(atlas, world.now + offline_seconds(timestamp))
	elif new_city and _solo:
		# Seule une nouvelle partie solo reçoit la géographie courante ; une sauvegarde
		# existante garde celle de sa carte, historique si elle n’en porte pas.
		Territory.map_state(world, timestamp, TerritoryMap.new_games)
	return world


func offline_seconds(wall_time: int) -> int:
	return clampi(wall_time - _resume_at, 0, MAX_OFFLINE_SECONDS)


func _read_disk(timestamp: int) -> Dictionary:
	var result := {"revision": 0, "read_only": false, "recovered": false}
	var loaded_count := 0
	var present_count := 0
	for slot in ["a.json", "b.json"]:
		var path := _folder.path_join(slot)
		if not FileAccess.file_exists(path):
			continue
		present_count += 1
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			continue
		var parser := JSON.new()
		if parser.parse(file.get_as_text()) != OK or not parser.data is Dictionary:
			continue
		var data: Dictionary = parser.data
		if not World.valid_number(data.get("version")):
			continue
		if int(data["version"]) > SAVE_VERSION:
			result["read_only"] = true
		var version := int(data["version"])
		if data["version"] != version or version not in [1, 2, SAVE_VERSION] or not data.get("world") is Dictionary:
			continue
		if not World.valid_number(data.get("revision")) or floorf(data["revision"]) != data["revision"]:
			continue
		var revision := int(data["revision"])
		if revision <= 0:
			continue
		if version == 1:
			PopulationMigration.world(data["world"])
		if version < SAVE_VERSION:
			ArmyMigration.world(data["world"])
		var candidate := World.new(timestamp)
		if not candidate.restore(data["world"]):
			continue
		var resume_at: Variant = data.get("resume_at", candidate.now)
		if not World.valid_number(resume_at) or resume_at <= 0 or resume_at > 9_007_199_254_740_991 \
				or floorf(resume_at) != resume_at:
			continue
		var atlas: Variant = candidate.strategy_data.get(TerritoryMap.SOLO_KEY)
		if _solo:
			if candidate.strategy_data.has(TerritoryMap.SOLO_KEY) and not Territory.valid_solo_migration_input(atlas):
				continue
			var migration_at := candidate.now + clampi(timestamp - int(resume_at), 0, MAX_OFFLINE_SECONDS)
			TerritoryMigration.migrate_solo(candidate, migration_at)
			if candidate.strategy_data.has(TerritoryMap.SOLO_KEY) \
					and not Territory.valid_map(candidate.strategy_data[TerritoryMap.SOLO_KEY], ["1"]):
				continue
			if not Strategy.valid_saved_battle(candidate.strategy_data):
				continue
		elif atlas is Dictionary and atlas.has("wars") and not WarMap.valid_save(atlas):
			continue
		loaded_count += 1
		if revision > result["revision"]:
			result["revision"] = revision
			result["world"] = candidate
			result["resume_at"] = int(resume_at)
	result["recovered"] = present_count > loaded_count and loaded_count > 0
	result["read_only"] = result["read_only"] or (present_count > 0 and loaded_count == 0)
	return result


func save(world, wall_time := -1) -> bool:
	if read_only:
		return false
	if DirAccess.make_dir_recursive_absolute(_folder) != OK:
		return false
	var lock := _folder.path_join(".write-lock")
	var owner := _take_lock(lock)
	if owner.is_empty():
		return false
	var saved := _save_locked(world, world.now if wall_time < 0 else wall_time)
	DirAccess.remove_absolute(lock.path_join(owner))
	DirAccess.remove_absolute(lock)
	return saved


func _take_lock(path: String) -> String:
	var owner := "%s-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec(), randi()]
	var staging := path + "-" + owner
	if DirAccess.make_dir_absolute(staging) != OK:
		return ""
	var marker := staging.path_join(owner)
	var file := FileAccess.open(marker, FileAccess.WRITE)
	if file == null:
		DirAccess.remove_absolute(staging)
		return ""
	file.close()
	# Publier le répertoire et son propriétaire en une opération évite tout verrou sans PID.
	if DirAccess.rename_absolute(staging, path) == OK:
		return owner
	_clear_orphaned_lock(path)
	if DirAccess.rename_absolute(staging, path) == OK:
		return owner
	DirAccess.remove_absolute(marker)
	DirAccess.remove_absolute(staging)
	return ""


func _clear_orphaned_lock(path: String) -> void:
	var directory := DirAccess.open(path)
	if directory == null or not directory.get_directories().is_empty():
		return
	var files := directory.get_files()
	if files.size() > 1:
		return
	if files.size() == 1:
		var process := files[0].get_slice("-", 0)
		if not process.is_valid_int() or int(process) < 0:
			return
		var pid := int(process)
		if pid == OS.get_process_id() or OS.is_process_running(pid):
			return
		DirAccess.remove_absolute(path.path_join(files[0]))
	# Un autre écrivain peut avoir publié son verrou entre-temps. Il n'est jamais vide.
	DirAccess.remove_absolute(path)


func _save_locked(world, wall_time: int) -> bool:
	var disk := _read_disk(world.now)
	if disk["read_only"] or disk["revision"] > _revision:
		read_only = true
		return false
	var next := _revision + 1
	var slot := "a.json" if next % 2 == 1 else "b.json"
	var file := FileAccess.open(_folder.path_join(slot), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"version": SAVE_VERSION, "revision": next,
		"resume_at": wall_time, "world": world.snapshot()}, "", false, true))
	file.flush()
	var succeeded := file.get_error() == OK
	file.close()
	if succeeded:
		_revision = next
	return succeeded
