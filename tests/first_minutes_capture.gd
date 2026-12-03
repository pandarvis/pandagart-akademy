extends "res://tests/support/ui_test.gd"
## Captures 430 × 932 des premières minutes, jouées dans le vrai jeu avec les décisions
## du joueur simple de tests/support/first_minutes.gd (Futaie, Serre, Futaie II,
## Académie II, pillards, rattachement). Chaque fichier porte la minute de jeu.
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/first_minutes_capture.gd -- docs/captures/premieres-minutes
## Sans dossier (ou en headless), rien n’est capturé ; le tableau minute par minute est imprimé.

const Game = preload("res://main.tscn")
const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const FirstSteps = preload("res://scripts/first_steps.gd")
const Format = preload("res://scripts/ui_format.gd")

var game: Control
var folder := ""
var rows: Array[String] = []


func _run() -> void:
	root.content_scale_size = Vector2i(430, 932)
	root.size = Vector2i(430, 932)
	await process_frame
	folder = _screenshot_dir()
	game = Game.instantiate()
	game.save_folder = _test_folder.path_join("premieres-minutes")
	root.add_child(game)
	game.set_process(false)
	game.safe_insets = Vector4i(0, 59, 0, 34)
	game.shell.fit_safe_area()
	game.render(true)
	await _settle()
	await _shot("ouverture", "Académie seule, 4 habitants. Aucun tutoriel ne s’ouvre.")
	game.city.visit_site("futaie")
	await _settle()
	var choice := game.shell.options.find_child("Batiment_futaie", true, false) as Button
	if choice != null:
		choice.pressed.emit()
	await _settle()
	await _shot("futaie-devis", "Premier chantier : la Futaie, 20 s. Un contour discret marque l’action conseillée.")
	_order(["upgrade", "futaie"])
	await _deliver("futaie", "futaie-livree", "Futaie livrée, un bûcheron au travail : le bois arrive.")
	_order(["upgrade", "serre"])
	await _deliver("serre", "serre-livree", "Serre lunaire livrée : herbes et vivres.")
	game.dismiss_details()
	game.city.visit_site("futaie")
	await _settle()
	await _shot("futaie-2-devis", "Première amélioration : Futaie II, 45 s.")
	_order(["upgrade", "futaie"])
	await _finish_work()
	game.dismiss_details()
	game.city.visit_site("academie")
	await _settle()
	game.navigate("chronique")
	game.render(true)
	await _settle()
	await _shot("chronique-objectif", "Pour qui veut : la Chronique indique le prochain objectif.")
	game.navigate("cité")
	game.city.visit_site("academie")
	await _settle()
	await _shot("academie-2-devis", "L’Académie niveau II est à portée : 2 min de chantier.")
	_order(["upgrade", "academie"])
	await _finish_work()
	game.dismiss_details()
	game.navigate("cité")
	await _settle()
	await _shot("maelys-arrivee", "Académie II : Maëlys rejoint l’Académie gratuitement avec 5 gardes.")
	_close_arrival()
	await create_timer(0.3).timeout
	await _shot("academie-2-cite", "La cité passe au niveau II.")
	game._advance_world(game.world.now + FirstSteps.PILLAGERS_DELAY)
	var camp := Strategy.pillagers(game.world)
	game.navigate("territoires")
	game.map.focus_cell_details(camp["tile"])
	await _settle()
	await _shot("pillards-case", "Des pillards campent sur la case voisine : la carte les montre.")
	game.expedition.visit_pillagers()
	await _settle()
	await _shot("pillards-depart", "Une ligne explique le Brasier de Maëlys. Toutes les forces partent.")
	_order(["start_battle", Strategy.PILLAGERS, Strategy.garrison(game.world)])
	game._advance_world(game.world.now + 20)
	game.render(true)
	await _settle()
	await _shot("pillards-combat", "Escarmouche : un tour dure une dizaine de secondes.")
	for i in range(60):
		if Strategy.battle(game.world).has("report"):
			break
		game._advance_world(game.world.now + 5)
	game.render(true)
	await _settle()
	var report: Dictionary = Strategy.battle(game.world).get("report", {})
	await _shot("pillards-victoire", "Victoire en %s, butin modeste. La case est libre." % Format.duration(
		ceili(float(report.get("duration_seconds", 0)))))
	game.navigate("territoires")
	game.map.focus_cell_details(camp["tile"])
	await _settle()
	_order(["territoire", "claim", camp["tile"], game.territory_map()["seats"]["1"]["capital"]])
	game.render(true)
	await _settle()
	await _shot("rattachement", "La case libérée rejoint la cité : premier territoire.")
	var claim: Dictionary = game.territory_map()["seats"]["1"]["claims"].values().front() \
		if not game.territory_map()["seats"]["1"]["claims"].is_empty() else {}
	game._advance_world(game.world.now + 60)
	game.navigate("chronique")
	game.render(true)
	await _settle()
	await _shot("chronique", "La Chronique garde la trace de chaque étape, pour qui veut la relire.")
	print("\n| Minute | Ce qui se passe |\n|---|---|")
	for row: String in rows:
		print(row)
	_expect(not claim.is_empty() or game.territory_map()["tiles"].has(camp["tile"]), "La case libérée est rattachée")
	game.free()
	await process_frame
	_finish("captures des premières minutes", ["premieres-minutes"])


func _order(order: Array) -> void:
	game.submit_order(order)
	_expect(not game._order_failed, "Ordre accepté · %s" % [order])


func _finish_work() -> void:
	var work: Dictionary = game.world.jobs.get("construction", {})
	if not work.is_empty():
		game._advance_world(int(work["end"]))
		game.render(true)
	await _settle()


func _deliver(site: String, name: String, caption: String) -> void:
	await _finish_work()
	game.city.visit_site(site)
	await _settle()
	await _shot(name, caption)
	game.dismiss_details()


func _close_arrival() -> void:
	var center: Vector2 = root.get_visible_rect().get_center()
	_send_mouse_button(center, true)
	_send_mouse_button(center, false)


func _settle() -> void:
	for i in range(6):
		await process_frame


func _shot(name: String, caption: String) -> void:
	var seconds: int = game.world.now - game.world.founded_at
	var minutes := floori(seconds / 60.0)
	var stamp := "%02d-%02d" % [minutes, seconds % 60]
	rows.append("| %d:%02d | %s (`%s-%s.png`) |" % [minutes, seconds % 60, caption, stamp, name])
	await _capture(folder, "%s-%s" % [stamp, name])
