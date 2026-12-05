extends "res://tests/ui_heroes_test.gd"
## Héros d’événement : galerie grisée avec indices et progression, fiche d’Ysée, fièvre dans un bourg et
## arrivée d’Izel. Captures 430 × 932 rangées dans le dossier passé en argument :
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/heros_evenements_capture.gd -- docs/captures/heros-evenements
## Sans dossier (ou en headless), le script rejoue seulement les contrôles (aussi joués par ui_heroes_test).


func _run() -> void:
	await _verify_event_heroes(_test_folder.path_join("heroes-events"), _screenshot_dir())
	_finish("captures des héros d’événement (galerie, fièvre d’un bourg, arrivée d’Izel)", ["heroes-events"])
