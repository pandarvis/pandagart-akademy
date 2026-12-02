extends RefCounted

const Feedback = preload("res://scripts/feedback.gd")
const LIMIT := 50
const JSON_FILE_LIMIT := Feedback.JSON_LIMIT * 2

var _root: String
var _pending: String


func _init(folder := "user://retours") -> void:
	_root = folder
	_pending = folder.path_join("en_attente")


func enqueue(report: Dictionary, png: PackedByteArray) -> Error:
	if not Feedback.valid_report(report) or not Feedback.valid_capture(png):
		return ERR_INVALID_DATA
	var waiting := _reports(_pending)
	var id: String = report["id"]
	if not _find(waiting, id).is_empty():
		return OK
	if waiting.size() >= LIMIT:
		return ERR_BUSY
	var seat := int(report.get("seat", 0))
	if seat == 0:
		var error := _write_pair(_root, _stem(report, 0), report, png)
		if error != OK:
			return error
	return _write_pair(_pending, _stem(report, seat), report, png)


func oldest() -> Dictionary:
	# DirAccess renvoie les noms par ordre alphabétique, donc par date UTC.
	for file: String in _reports(_pending):
		var path := _pending.path_join(file)
		var json := FileAccess.open(path, FileAccess.READ)
		if json == null or json.get_length() > JSON_FILE_LIMIT:
			continue
		var report: Variant = JSON.parse_string(json.get_as_text())
		if not report is Dictionary or not Feedback.valid_report(report) or not _fits_wire(report):
			continue
		var png := FileAccess.get_file_as_bytes(path.get_basename() + ".png")
		if Feedback.valid_capture(png) and Image.new().load_png_from_buffer(png) == OK:
			return {"report": report, "png": png}
	return {}


func acknowledge(id: String) -> bool:
	var file := _find(_reports(_pending), id)
	if file.is_empty():
		return true
	var path := _pending.path_join(file)
	if DirAccess.remove_absolute(path) != OK:
		return false
	DirAccess.remove_absolute(path.get_basename() + ".png")
	return true


static func receive(folder: String, report: Dictionary, png: PackedByteArray, seat: int) -> bool:
	if not Feedback.valid_report(report) or not Feedback.valid_capture(png):
		return false
	var file := _find(_reports(folder), report["id"])
	if not file.is_empty() and FileAccess.file_exists(folder.path_join(file.get_basename() + ".png")):
		return true
	if Image.new().load_png_from_buffer(png) != OK:
		return false
	var received := report.duplicate()
	received["received_seat"] = seat
	return _write_pair(folder, _stem(report, seat), received, png) == OK


static func _reports(folder: String) -> PackedStringArray:
	var result := PackedStringArray()
	if DirAccess.dir_exists_absolute(folder):
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".json"):
				result.append(file)
	return result


static func _find(files: PackedStringArray, id: String) -> String:
	var suffix := "-" + id + ".json"
	for file in files:
		if file.ends_with(suffix):
			return file
	return ""


static func _stem(report: Dictionary, seat: int) -> String:
	return "%s-cite%d-%s" % [report["date"].replace(":", "-"), seat, report["id"]]


static func _write_pair(folder: String, stem: String, report: Dictionary, png: PackedByteArray) -> Error:
	var json := (JSON.stringify(report, "  ", true) + "\n").to_utf8_buffer()
	if json.size() > JSON_FILE_LIMIT or not _fits_wire(report):
		return ERR_INVALID_DATA
	var error := DirAccess.make_dir_recursive_absolute(folder)
	if error != OK:
		return error
	var path := folder.path_join(stem)
	error = _write_file(path + ".png", png)
	if error != OK:
		return error
	# Le JSON publié en dernier indique que la paire est complète.
	error = _write_file(path + ".json", json)
	if error != OK:
		DirAccess.remove_absolute(path + ".png")
	return error


static func _fits_wire(report: Dictionary) -> bool:
	return JSON.stringify(report).to_utf8_buffer().size() <= Feedback.JSON_LIMIT


static func _write_file(path: String, bytes: PackedByteArray) -> Error:
	# Le temporaire reste dans le même dossier pour publier le fichier d’un seul renommage.
	var staged := "%s.%s.tmp" % [path, Crypto.new().generate_random_bytes(8).hex_encode()]
	var file := FileAccess.open(staged, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var written := file.store_buffer(bytes)
	file.flush()
	written = written and file.get_error() == OK
	file.close()
	var error := DirAccess.rename_absolute(staged, path) if written else ERR_FILE_CANT_WRITE
	if error != OK:
		DirAccess.remove_absolute(staged)
	return error
