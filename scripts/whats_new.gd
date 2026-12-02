extends RefCounted
## Les entrées « builds » associent un numéro de build à ses propres nouveautés.

const SETTINGS_PATH := "user://appareil.cfg"
const RELEASES := {
	"0.9.0": {
		"notes": [
			"Découvrez les nouveaux blasons, les parchemins et les familiers des héros.",
			"Iris vous guide jusqu’au premier combat et le Grimoire répond à vos questions.",
			"Relevez les objectifs du jour et progressez vers le titre de Grand Maître.",
			"À votre retour, retrouvez les travaux terminés et les urgences de votre cité dans un bilan.",
			"Dans la vallée à deux, combattez ensemble et retrouvez vos livraisons dans la Chronique.",
		],
	},
}

var _settings := ConfigFile.new()
var _path: String
var _releases: Dictionary


func _init(path := SETTINGS_PATH, releases := RELEASES) -> void:
	_path = path
	_releases = releases
	_settings.load(path)


func pending(marketing: String, build: String) -> Array:
	var seen_marketing := str(_settings.get_value("nouveautes", "marketing", ""))
	var seen_build := str(_settings.get_value("nouveautes", "build", ""))
	var specific := build_notes(marketing, build, _releases)
	if not specific.is_empty() and (marketing != seen_marketing or build != seen_build):
		return specific
	return release_notes(marketing, _releases) if marketing != seen_marketing else []


func remember(marketing: String, build: String) -> Error:
	_settings.set_value("nouveautes", "marketing", marketing)
	_settings.set_value("nouveautes", "build", build)
	return _settings.save(_path)


static func release_notes(marketing: String, releases := RELEASES) -> Array:
	return releases.get(marketing, {}).get("notes", [])


static func build_notes(marketing: String, build: String, releases := RELEASES) -> Array:
	return releases.get(marketing, {}).get("builds", {}).get(build, [])
