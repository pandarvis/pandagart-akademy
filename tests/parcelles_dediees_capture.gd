extends "res://tests/support/ui_test.gd"
## Captures 430 × 932 des parcelles dédiées (2026-12-06) : fiche d’un emplacement libre (un seul bâtiment
## prévu), Camp de bûcherons, chantier puis amélioration avec leur compte à rebours, en rue et sur le plan.
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/parcelles_dediees_capture.gd -- docs/captures/parcelles-dediees
## Sans dossier (ou en headless), rien n’est capturé : seuls les contrôles tournent.

const Game = preload("res://main.tscn")
const World = preload("res://scripts/world.gd")

var game: Control
var folder := ""


func _run() -> void:
	root.content_scale_size = Vector2i(430, 932)
	root.size = Vector2i(430, 932)
	await process_frame
	folder = _screenshot_dir()
	game = Game.instantiate()
	game.save_folder = _test_folder.path_join("parcelles-dediees")
	root.add_child(game)
	game.set_process(false)
	game.safe_insets = Vector4i(0, 59, 0, 34)
	game.shell.fit_safe_area()
	game.tutorial.skip()
	game.render(true)
	await _settle()

	# Le premier emplacement de la fondation : le Camp de bûcherons, son coût et sa durée, « Construire ».
	game.city.visit_site("futaie")
	await _settle()
	_expect(game.shell.sheet_title.text == "Camp de bûcherons", "La fiche nomme le Camp de bûcherons")
	await _capture(folder, "01-camp-de-bucherons-fiche")
	_order(["upgrade", "futaie"])
	game.dismiss_details()
	await _settle()
	game.city.stage.focus_site("futaie")
	await _settle()
	_expect(game.city.stage.countdown_text().contains(":"), "Le chantier du camp affiche son compte à rebours")
	await _capture(folder, "02-camp-de-bucherons-chantier")
	_finish_work()
	game.city.visit_site("futaie")
	await _settle()
	await _capture(folder, "03-camp-de-bucherons-livre")
	game.dismiss_details()

	# Académie II : la Porte de l’Aube ne propose que le Marché des Halles.
	game.world.levels["academie"] = 2
	game.world.resources.merge({"bois": 900.0, "herbes": 900.0, "cristaux": 90.0, "pierre": 90.0, "ecus": 90.0}, true)
	game.render(true)
	game.city.stage.complete_age_transition()
	game.city.visit_site("porte")
	await _settle()
	_expect(game.shell.sheet_title.text == "Marché des Halles"
		and game.shell.options.find_children("Batiment_*", "Button", true, false).is_empty(),
		"L’emplacement libre ne montre que son bâtiment prévu")
	await _capture(folder, "04-emplacement-libre-porte")
	_order(["build", "porte", "marche"])
	game.dismiss_details()
	await _settle()
	var stage = game.city.stage
	stage.focus_site("porte")
	await _settle()
	_expect(stage.countdown_text() == "2:00" or stage.countdown_text() == "1:59", "Le chantier du marché affiche 2:00")
	await _capture(folder, "05-chantier-compte-a-rebours-rue")
	game._advance_world(game.world.now + 42)
	game.render(true)
	await _settle()
	_expect(stage.countdown_text() == "1:18" or stage.countdown_text() == "1:17", "Le compte à rebours diminue (1:18)")
	await _capture(folder, "06-chantier-compte-a-rebours-rue-plus-tard")
	stage.set_camera_view(stage.SITES["porte"]["position"], 60.0)
	await _settle()
	await _capture(folder, "07-chantier-compte-a-rebours-plan")
	_finish_work()
	_expect(stage.countdown_text().is_empty(), "Le compte à rebours disparaît à la livraison")
	stage.focus_site("porte")
	await _settle()
	await _capture(folder, "08-marche-livre-sans-compte-a-rebours")

	# Amélioration : le même compte à rebours, en heures pour un long chantier.
	game.world.levels["academie"] = 3
	game.world.lot_levels["porte"] = 2
	for good: String in game.world.resources:
		game.world.resources[good] = float(game.world.storage_capacity(good))
	game.render(true)
	stage.complete_age_transition()
	_order(["upgrade", "porte"])
	game.render(true)
	await _settle()
	# La quête d’Académie du niveau III s’annonce : « Plus tard » la referme pour la capture.
	var later := _find_button(game, "Plus tard")
	if later != null:
		later.pressed.emit()
	await _settle()
	stage.focus_site("porte")
	await create_timer(0.6).timeout
	stage.focus_site("porte")
	await _settle()
	_expect(stage.countdown_text().contains(":") or stage.countdown_text().contains(" h "), "L’amélioration affiche son compte à rebours")
	await _capture(folder, "09-amelioration-compte-a-rebours")
	game.free()
	await process_frame
	_finish("captures des parcelles dédiées", ["parcelles-dediees"])


func _order(order: Array) -> void:
	game.submit_order(order)
	_expect(not game._order_failed, "Ordre accepté · %s" % [order])


func _finish_work() -> void:
	var work: Dictionary = game.world.jobs.get("construction", {})
	if not work.is_empty():
		game._advance_world(int(work["end"]))
		game.render(true)


func _settle() -> void:
	for i in range(6):
		await process_frame
