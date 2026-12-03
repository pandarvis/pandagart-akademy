extends RefCounted
## L'écran Réglages, la scène de titre et le jeu partagent les mêmes préférences locales.

const Motion = preload("res://scripts/ui_motion.gd")
const Preferences = preload("res://scripts/presentation_preferences.gd")
const FILE := Preferences.FILE


static func path_in(folder: String) -> String:
	return folder.path_join(FILE)


static func saved_reduce_motion(path: String) -> bool:
	return Preferences.new(path).reduce_motion


static func restore(path: String) -> void:
	Motion.Transition.preferences = Preferences.new(path)


static func set_reduce_motion(path: String, reduce: bool) -> bool:
	if Motion.preferences.path != path:
		restore(path)
	Motion.preferences.reduce_motion = reduce
	return Motion.preferences.save()


static func release() -> void:
	Motion.Transition.preferences = Preferences.new()
