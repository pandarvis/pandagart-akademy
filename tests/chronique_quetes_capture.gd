extends "res://tests/support/ui_test.gd"
## Captures 430 × 932 de la Chronique devenue l’écran des quêtes (revue de Kévin du 2026-12-06), avant/après :
##   Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 \
##     --script res://tests/chronique_quetes_capture.gd -- docs/captures/chronique-quetes/apres
## Sans dossier (ou en headless), rien n’est capturé. Le script n’emploie que des appels communs
## à l’ancienne et à la nouvelle version, pour produire aussi les captures « avant ».

const Game = preload("res://main.tscn")
const Store = preload("res://scripts/world_store.gd")
const CityFixture = preload("res://tests/support/city_fixture.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const StoryQuests = preload("res://scripts/story_quests.gd")


func _run() -> void:
	root.content_scale_size = Vector2i(430, 932)
	root.size = Vector2i(430, 932)
	await process_frame
	var folder := _screenshot_dir()
	var saves := _test_folder.path_join("chronique-quetes")
	var city := CityFixture.established(int(Time.get_unix_time_from_system()) - 60)
	city.levels["academie"] = 3
	city.strategy_data["premiere_lanterne"] = {"phase": "done", "skipped": true, "visits": {}}
	# Quête d’Agathe à l’étape de l’enquête, Ysée à 6 caravanes sur 10, Bastien déjà arrivé.
	StoryQuests.advance(city)
	StoryQuests.state("cachot", city)["read"] = "appel"
	HeroEvents.grant(city, "bastien", city.now - 3600, HeroEvents.SOURCE_EVENT)
	city.strategy_data[HeroEvents.KEY]["caravans"] = 6
	city.strategy_data[HeroEvents.KEY]["joined"]["bastien"]["welcome"] = false
	city.record("cité", "Amélioration · Camp de bûcherons", "Niveau 2 atteint.", city.now - 120)
	city.record("commerce", "Caravane arrivée · Bourg du Gué", "Livraison depuis Pandagart · 25 × Vivres.", city.now - 60)
	_expect(Store.new(saves).save(city), "Sauvegarde de la cité")
	var game = Game.instantiate()
	game.save_folder = saves
	root.add_child(game)
	game.set_process(false)
	game.safe_insets = Vector4i(0, 59, 0, 34)
	game.shell.fit_safe_area()
	game.navigate("chronique")
	game.render(true)
	await _settle()
	await _capture(folder, "1-chronique-haut")
	if "show_obtained" in game.chronicle:
		# Nouvelle Chronique : les héros déjà obtenus, dépliés.
		game.chronicle.show_obtained = true
		game.render(true)
		await _settle()
	game.shell.scroll.scroll_vertical = 430
	await _settle()
	await _capture(folder, "2-chronique-milieu")
	game.shell.scroll.scroll_vertical = 100000
	await _settle()
	await _capture(folder, "3-chronique-bas")
	game.goals.open_daily()
	await _settle()
	await _capture(folder, "4-objectifs-du-jour")
	game.free()
	await process_frame
	_finish("captures de la Chronique des quêtes", ["chronique-quetes"])


func _settle() -> void:
	for frame in 8:
		await process_frame
	await create_timer(0.4).timeout
