extends "res://tests/ui_heroes_test.gd"
## Niveaux des héros : galerie avec niveaux et rangs, fiche avec XP, passage de niveau, passage de rang
## et héros à l’étude. Captures 430 × 932 rangées dans le dossier passé en argument :
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/heros_niveaux_capture.gd -- docs/captures/heros-niveaux
## Sans dossier (ou en headless), le script rejoue seulement les contrôles (aussi joués par ui_heroes_test).


func _run() -> void:
	await _verify_hero_levels(_test_folder.path_join("heroes-levels"), _screenshot_dir())
	_finish("captures des niveaux de héros (fiche, passages de niveau et de rang, étude)", ["heroes-levels"])
