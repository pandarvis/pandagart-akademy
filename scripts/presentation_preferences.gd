extends RefCounted

var reduce_motion := false
var vibrations := true
var _path: String


func _init(path := "user://presentation.cfg") -> void:
	_path = path
	var file := ConfigFile.new()
	if file.load(path) == OK:
		reduce_motion = file.get_value("presentation", "mouvement_reduit", false) == true
		vibrations = file.get_value("presentation", "vibrations", true) == true


func save() -> void:
	var file := ConfigFile.new()
	file.set_value("presentation", "mouvement_reduit", reduce_motion)
	file.set_value("presentation", "vibrations", vibrations)
	if file.save(_path) != OK:
		push_warning("Impossible d’enregistrer les préférences de présentation.")
