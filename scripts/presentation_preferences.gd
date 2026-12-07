extends RefCounted
## Préférences locales communes au titre et à la cité. Le fichier du prototype sert de repli.

const FILE := "affichage.cfg"

var reduce_motion := false
var vibrations := true
var photo := true
var weather := true
var tutorial_zoom := false
var path: String


func _init(file_path := "user://affichage.cfg") -> void:
	path = file_path
	var config := ConfigFile.new()
	config.load(path)
	var legacy := ConfigFile.new()
	legacy.load(path.get_base_dir().path_join("presentation.cfg"))
	reduce_motion = _read(config, "reduire_animations", _read(legacy, "mouvement_reduit", false, "presentation"))
	vibrations = _read(config, "vibrations", _read(legacy, "vibrations", true, "presentation"))
	photo = _read(config, "mode_photo", true)
	weather = _read(config, "meteo", true)
	tutorial_zoom = _read(config, "tutoriel_zoom", false)


func _read(config: ConfigFile, key: String, fallback: bool, section := "affichage") -> bool:
	var value: Variant = config.get_value(section, key, fallback)
	return value if value is bool else fallback


func save() -> bool:
	var config := ConfigFile.new()
	config.load(path)
	config.set_value("affichage", "reduire_animations", reduce_motion)
	config.set_value("affichage", "vibrations", vibrations)
	config.set_value("affichage", "mode_photo", photo)
	config.set_value("affichage", "meteo", weather)
	config.set_value("affichage", "tutoriel_zoom", tutorial_zoom)
	if config.save(path) == OK:
		return true
	push_warning("Impossible d’enregistrer les préférences d’affichage.")
	return false
