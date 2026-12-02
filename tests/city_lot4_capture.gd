extends "res://tests/ui_city_test.gd"
## Recette du lot 4 de la Ville v2 (gestes iPhone, plan et raccourcis de quartier). Captures à 430 × 932
## et 390 × 844 rangées dans le dossier passé en argument :
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/city_lot4_capture.gd -- docs/ville-v2/lot-4
## Sans dossier (ou en headless), le script rejoue seulement les contrôles du lot 4 (aussi joués par ui_city_test).


func _run() -> void:
	await _verify_lot4(_screenshot_dir())
	_finish("recette du lot 4 de la ville v2", LOT4_FOLDERS)
