extends SceneTree


func _init() -> void:
	OS.set_environment("PANDAGART_MUET", "1")
	AudioServer.set_bus_mute(0, true)
