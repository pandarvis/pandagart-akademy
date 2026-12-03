extends "res://tests/ui_heroes_test.gd"
## Retour iPhone sur l’écran des héros : défilement d’un doigt et stats principales en tête.
## Captures 430 × 932 rangées dans le dossier passé en argument :
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/heroes_stats_capture.gd -- docs/captures/heros-stats
## Sans dossier (ou en headless), le script rejoue seulement les contrôles (aussi joués par ui_heroes_test).


func _run() -> void:
	await _verify_touch_scrolling(_test_folder.path_join("heroes-touch"), _screenshot_dir())
	_finish("captures de l’écran des héros (défilement et stats)", ["heroes-touch"])
