extends RefCounted
## Identité de l’application installée, indépendante de la sauvegarde et du protocole.

const BUILD_FILE := "res://version_build.json"
const DEV := "dev"
static var _installed := read_build()


static func marketing() -> String:
	return String(ProjectSettings.get_setting("application/config/version"))


static func build() -> String:
	return _installed["build"]


static func commit() -> String:
	return _installed["commit"]


static func info() -> Dictionary:
	return {"marketing": marketing(), "build": build(), "commit": commit()}


static func label() -> String:
	return format_label(info())


static func format_label(version: Dictionary) -> String:
	return "%s (build %s)" % [version["marketing"], version["build"]]


static func read_build(path := BUILD_FILE) -> Dictionary:
	var fallback := {"build": DEV, "commit": DEV}
	if not FileAccess.file_exists(path):
		return fallback
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return fallback
	var data: Dictionary = json.data
	var number: Variant = data.get("build")
	if number is float and number >= 0 and number <= 2147483647 and number == floorf(number):
		number = str(int(number))
	var hash: Variant = data.get("commit")
	if not _valid_number(number) or not _valid_commit(hash):
		return fallback
	return {"build": number, "commit": hash}


static func valid_peer_version(version: Variant) -> bool:
	if not version is Dictionary:
		return false
	var release: Variant = version.get("marketing")
	if not release is String or release.length() > 32:
		return false
	var components := String(release).split(".")
	if components.size() != 3:
		return false
	for part in components:
		if not _valid_number(part):
			return false
	var number: Variant = version.get("build")
	var hash: Variant = version.get("commit")
	return (number == DEV and hash == DEV) or (_valid_number(number) and _valid_commit(hash))


static func _valid_number(value: Variant) -> bool:
	return value is String and value.length() <= 10 and value.is_valid_int() and str(maxi(0, value.to_int())) == value


static func _valid_commit(value: Variant) -> bool:
	return (value is String and value.length() >= 4 and value.length() <= 64
		and value.is_valid_hex_number(false) and value[0] != "-" and value[0] != "+")
