extends "res://tests/ui_city_test.gd"
## Recette visuelle du lot 3 de la Ville v2 (états des parcelles branchés sur la partie). Captures 430 × 932
## rangées dans le dossier passé en argument :
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/city_lot3_capture.gd -- docs/ville-v2/lot-3
## Sans dossier (ou en headless), le script rejoue seulement les contrôles du lot 3 (aussi joués par ui_city_test).


func _run() -> void:
	await _verify_lot3(_screenshot_dir())
	_finish("recette du lot 3 de la ville v2", LOT3_FOLDERS)
