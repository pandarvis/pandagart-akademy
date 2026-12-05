extends "res://tests/support/muted_scene_tree.gd"
## Quêtes scénarisées seules (story_quests.gd). La suite de vérification les joue dans
## tests/strategy_test.gd ; ce script permet de les relancer à part :
##   Godot_v4.7.1-stable_mono_win64_console.exe --headless --audio-driver Dummy --path . --script res://tests/quest_test.gd

const Cases = preload("res://tests/support/story_quest_cases.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var failures: int = Cases.new().run(self)
	if failures == 0:
		print("OK — quêtes scénarisées : cachot d’Agathe, effets, sauvegardes, vallée")
	quit(failures)
