extends RefCounted

const World = preload("res://scripts/world.gd")
const TerritoryMigration = preload("res://scripts/territory_migration.gd")
const WarMap = preload("res://scripts/war_map.gd")
const TerritoryMap = preload("res://scripts/territory_map.gd")
const SAVE_VERSION := 1
const LOCK_EXPIRY := 60

var recovered := false
var new_city := false
var read_only := false
var _folder: String
var _revision := 0


func _init(folder := "user://") -> void:
	_folder = folder


func load_world(timestamp: int, solo := true) -> RefCounted:
	var world := World.new(timestamp)
	var checked := _read_disk(timestamp)
	_revision = checked["revision"]
	recovered = checked["recovered"]
	read_only = checked["read_only"]
	new_city = not checked.has("world") and not read_only
	if checked.has("world"):
		world = checked["world"]
		if solo:
			TerritoryMigration.migrate_solo(world, timestamp)
	return world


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
		if int(data["version"]) != SAVE_VERSION or not data.get("world") is Dictionary:
			continue
		if not World.valid_number(data.get("revision")):
			continue
		var revision := int(data["revision"])
		if revision <= 0:
			continue
		var candidate := World.new(timestamp)
		if not candidate.restore(data["world"]):
			continue
		var atlas: Variant = candidate.strategy_data.get(TerritoryMap.SOLO_KEY)
		if atlas is Dictionary and atlas.has("wars") and not WarMap.valid_save(atlas):
			continue
		loaded_count += 1
		if revision > result["revision"]:
			result["revision"] = revision
			result["world"] = candidate
	result["recovered"] = present_count > loaded_count and loaded_count > 0
	result["read_only"] = result["read_only"] or (present_count > 0 and loaded_count == 0)
	return result


func save(world) -> bool:
	if read_only:
		return false
	if DirAccess.make_dir_recursive_absolute(_folder) != OK:
		return false
	var lock := _folder.path_join(".write-lock")
	if not _take_lock(lock):
		return false
	var saved := _save_locked(world)
	DirAccess.remove_absolute(lock)
	return saved


func _take_lock(path: String) -> bool:
	var result := DirAccess.make_dir_absolute(path)
	if result == OK:
		return true
	if result != ERR_ALREADY_EXISTS:
		return false
	var age := int(Time.get_unix_time_from_system()) - FileAccess.get_modified_time(path)
	if age < LOCK_EXPIRY or DirAccess.remove_absolute(path) != OK:
		return false
	return DirAccess.make_dir_absolute(path) == OK


func _save_locked(world) -> bool:
	var disk := _read_disk(world.now)
	if disk["read_only"] or disk["revision"] > _revision:
		read_only = true
		return false
	var next := _revision + 1
	var slot := "a.json" if next % 2 == 1 else "b.json"
	var file := FileAccess.open(_folder.path_join(slot), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"version": SAVE_VERSION, "revision": next, "world": world.snapshot()}, "", false, true))
	file.flush()
	var succeeded := file.get_error() == OK
	file.close()
	if succeeded:
		_revision = next
	return succeeded
