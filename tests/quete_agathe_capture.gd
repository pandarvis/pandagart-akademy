extends "res://tests/ui_heroes_test.gd"
## Quête pilote d’Agathe, « Le cachot oublié » : galerie avec l’indice, chaque étape du récit (appel du
## soir, enquête, indice, fouille, découverte, choix) et les deux fins. Captures 430 × 932 rangées dans le
## dossier passé en argument :
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/quete_agathe_capture.gd -- docs/captures/quete-agathe
## Sans dossier (ou en headless), le script rejoue seulement les contrôles (aussi joués par ui_heroes_test).


func _run() -> void:
	await _verify_agathe_quest(_test_folder.path_join("heroes-quest"), _screenshot_dir())
	_finish("captures de la quête d’Agathe (récit, Académie, Chronique, choix et deux fins)", ["heroes-quest"])
