extends "res://tests/ui_map_test.gd"
## Captures 430 × 932 de l’interface des routes commerciales (2026-12-06), avec le scénario de recette
## de tests/ui_map_test.gd (_verify_trade_routes) :
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/commerce_capture.gd -- docs/captures/commerce
## Sans dossier (ou en headless), rien n’est capturé.


func _run() -> void:
	HexMap.new_games = HexMap.HISTORIC
	var shots := _screenshot_dir()
	await _verify_trade_routes(Vector2i(430, 932), _test_folder.path_join("commerce-captures"), shots)
	await _finish("captures des routes commerciales", ["commerce-captures"])
