extends "res://tests/ui_city_test.gd"
## Recette du lot 6 de la Ville v2 (niveaux de détail, rejet hors champ, budgets et qualification).
## Captures 430 × 932 rangées dans le dossier passé en argument :
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/city_lot6_capture.gd -- docs/ville-v2/lot-6/captures
## Sans dossier (ou en headless), le script rejoue seulement les contrôles du lot 6 (aussi joués par ui_city_test).


func _run() -> void:
	var folder := _screenshot_dir()
	await _verify_lot6(folder)
	_finish("recette du lot 6 de la ville v2", LOT6_FOLDERS)
