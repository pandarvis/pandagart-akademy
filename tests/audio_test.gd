extends "res://tests/support/ui_test.gd"

const Director = preload("res://scripts/audio/audio_director.gd")
const Game = preload("res://main.tscn")
const Strategy = preload("res://scripts/strategy.gd")
const MUSIC_DIR := "res://assets/audio/musique/"
const LOOP_FRAMES := {
	"cite": 6_350_400, "academie": 5_292_000, "recherche": 2_646_000,
	"carte": 2_822_400, "vallee": 2_886_545, "bataille": 2_352_000, "siege": 3_528_000,
}

var audio: Director


func _run() -> void:
	audio = root.get_node_or_null("AudioDirector")
	_expect(audio != null, "Le gestionnaire audio est chargé en autoload")
	if audio == null:
		_finish("audio", [])
		return
	var original_path := audio.settings_path
	DirAccess.make_dir_recursive_absolute(_test_folder)
	audio.settings_path = _test_folder.path_join("son.cfg")
	_verify_assets()
	if _failures == 0:
		_verify_settings()
		await _verify_routes_and_pause()
		await _verify_verdict()
		await _verify_button_and_events()
	audio.end_session()
	DirAccess.remove_absolute(audio.settings_path)
	audio.settings_path = original_path
	audio.load_settings()
	_finish("sons, boucles, navigation, réglages et reprise", [])


func _verify_assets() -> void:
	var music_files: PackedStringArray = DirAccess.get_files_at(MUSIC_DIR)
	var music_bytes := 0
	for file: String in music_files:
		if file.get_extension() in ["ogg", "wav", "mp3"]:
			music_bytes += FileAccess.get_size(MUSIC_DIR + file)
	_expect(music_bytes < 15_000_000, "Les musiques et cadences pèsent moins de 15 Mo")
	for id: String in LOOP_FRAMES:
		var path := MUSIC_DIR + id + ".ogg"
		_expect(audio.asset_path("Musique", id) == path, "Le directeur sélectionne l’OGG · " + id)
		_expect(music_files.has(id + ".ogg"), "Fichier OGG présent · " + id)
		_expect(not music_files.has(id + ".wav"), "Ancien WAV retiré de l’export · " + id)
		if not ResourceLoader.exists(path):
			_expect(false, "Ressource OGG importée · " + id)
			continue
		var stream := load(path) as AudioStreamOggVorbis
		_expect(stream != null, "Flux Vorbis lisible · " + id)
		if stream != null:
			_expect(stream.loop and is_zero_approx(stream.loop_offset), "Boucle OGG depuis la trame zéro · " + id)
			_expect(absf(stream.get_length() * 44_100.0 - LOOP_FRAMES[id]) < 1.0,
				"Le flux couvre toutes les trames de la partition · " + id)
	for bus: String in ["Musique", "Ambiance", "Effets"]:
		_expect(AudioServer.get_bus_index(bus) > 0, "Bus chargé · " + bus)
		var library: Array = {"Musique": Director.MUSIC, "Ambiance": Director.AMBIENCE, "Effets": Director.EFFECTS}[bus]
		for id: String in library:
			if bus == "Musique" and LOOP_FRAMES.has(id):
				continue
			var path := audio.asset_path(bus, id)
			_expect(ResourceLoader.exists(path), "Ressource présente · " + path)
			if not ResourceLoader.exists(path):
				continue
			var sample := load(path) as AudioStreamWAV
			_expect(sample != null and sample.get_length() > 0, "Échantillon lisible · " + path)
			if sample == null:
				continue
			if bus == "Ambiance":
				_expect(sample.loop_mode == AudioStreamWAV.LOOP_FORWARD and sample.loop_begin == 0,
					"Boucle en avant depuis le début · " + path)
				_expect(absf(sample.loop_end / float(sample.mix_rate) - sample.get_length()) < 0.001,
					"La boucle inclut la mesure entière · " + path)
			else:
				_expect(sample.loop_mode == AudioStreamWAV.LOOP_DISABLED, "Jeu unique · " + path)


func _verify_settings() -> void:
	audio.load_settings()
	for pair: Array in [["Master", 1.0], ["Musique", 0.64], ["Effets", 0.74], ["Ambiance", 0.74 * 0.55]]:
		var index := AudioServer.get_bus_index(pair[0])
		_expect(not AudioServer.is_bus_mute(index) and is_equal_approx(
			db_to_linear(AudioServer.get_bus_volume_db(index)), pair[1]), "Volume par défaut · " + str(pair[0]))
	audio.set_levels(0.25, 0.81, true)
	audio.music_volume = 0.9
	audio.effects_volume = 0.1
	audio.muted = false
	audio.load_settings()
	_expect(is_equal_approx(audio.music_volume, 0.25) and is_equal_approx(audio.effects_volume, 0.81)
		and audio.muted, "Les deux volumes et la coupure reviennent du fichier de test")
	for bus: String in ["Musique", "Ambiance", "Effets"]:
		_expect(AudioServer.is_bus_mute(AudioServer.get_bus_index(bus)), "Tout couper · " + bus)
	audio.set_levels(0.25, 0.81, false)
	for pair: Array in [["Musique", 0.25], ["Effets", 0.81], ["Ambiance", 0.81 * 0.55]]:
		var index := AudioServer.get_bus_index(pair[0])
		_expect(not AudioServer.is_bus_mute(index) and is_equal_approx(
			db_to_linear(AudioServer.get_bus_volume_db(index)), pair[1]), "Volume appliqué · " + str(pair[0]))


func _verify_routes_and_pause() -> void:
	var game = Game.instantiate()
	game.demo_city = true
	root.add_child(game)
	await process_frame
	var city_path := audio.asset_path("Musique", "cite")
	var map_path := audio.asset_path("Musique", "carte")
	_expect(audio.current_music == "cite" and audio.current_ambience == "ville", "La cité a son thème et sa rumeur")
	audio._process(1.0)
	var city_voice: AudioStreamPlayer = audio._layers[city_path]
	_expect(is_zero_approx(city_voice.volume_db), "Le lecteur musical atteint 0 dB en fin de fondu")
	_press(game, "Territoires")
	_expect(audio.current_music == "carte" and audio.current_ambience == "vent", "La navigation choisit le thème du voyage")
	audio._process(0.25)
	var map_voice: AudioStreamPlayer = audio._layers[map_path]
	_expect(city_voice.playing and map_voice.playing and city_voice.volume_linear < 1 and map_voice.volume_linear > 0,
		"Les deux thèmes se recouvrent pendant le fondu")
	_press(game, "Cité")
	_expect(audio._layers[city_path] == city_voice, "Un retour rapide conserve la position du premier lecteur")
	audio._process(1.0)
	_expect(not audio._layers.has(map_path), "Le lecteur sortant est libéré à la fin du fondu")
	city_voice.seek(city_voice.stream.get_length() - 0.15)
	await create_timer(0.5).timeout
	_expect(city_voice.playing and city_voice.get_playback_position() < 1.5, "Le lecteur traverse la jointure et continue")
	audio.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_expect(audio.suspended and city_voice.stream_paused, "Le fond sonore est suspendu")
	audio.play_effect("sort")
	_expect(_playing("sort") == 0, "Une action en arrière-plan reste silencieuse")
	audio.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	audio._process(0.3)
	_expect(not audio.suspended and city_voice.playing and not city_voice.stream_paused,
		"La musique reprend sur le même lecteur")
	game.city.select_site("academie")
	_expect(audio.current_music == "academie", "L’académie a son thème")
	game.city.select_site("academie", "technologies")
	_expect(audio.current_music == "recherche", "La recherche a sa variation")
	game.city.select_site("academie", "forge")
	_expect(audio.current_music == "academie" and audio.current_ambience == "feu", "Le thème de l’académie et le feu accompagnent la forge")
	game.navigate("territoires")
	game.valley_screen.open()
	_expect(audio.current_music == "vallee", "La vallée a son thème")
	game.valley_screen.opened = false
	game.caravan.opened = true
	game._sync_audio("")
	_expect(audio.current_music == "vallee", "La préparation d’une caravane garde le thème de la vallée")
	game.navigate("expéditions")
	_expect(audio.current_music == "carte", "La préparation d’expédition garde le thème de la carte")
	# Préparer les états de jeu lus par le routage, sans faire avancer la simulation.
	game.world.strategy_data["battle"] = {
		"site": Strategy.ENCOUNTERS.keys()[0], "reward": {}, "state": {"forces": {}}, "log": [],
	}
	game._sync_audio("")
	_expect(audio.current_music == "bataille", "La bataille en cours a son thème")
	game.world.strategy_data.erase("battle")
	game.campaigns.opened = true
	game.campaigns.selected_campaign = "siege-test"
	game.campaigns.wars["siege-test"] = {"status": "besieging"}
	game._sync_audio("")
	_expect(audio.current_music == "siege" and audio.current_ambience == "vent", "Le siège en cours a son thème et son vent")
	game.campaigns.wars.erase("siege-test")
	game.navigate("chronique")
	_press(game, "Son")
	var dialog := audio.get_child(-1) as AcceptDialog
	_expect(dialog != null and dialog.visible, "Le panneau Son s’ouvre depuis la Chronique")
	if dialog != null:
		var sliders := dialog.find_children("*", "HSlider", true, false)
		_expect(sliders.size() == 2, "Les deux réglages de volume sont accessibles")
		if sliders.size() == 2:
			sliders[0].value = 37
			_expect(is_equal_approx(audio.music_volume, 0.37), "Le curseur règle le mixage")
		dialog.hide()
		dialog.queue_free()
	game.free()
	audio._process(1.0)
	await process_frame


func _playing(id: String) -> int:
	var count := 0
	for child in audio.get_children():
		if child is AudioStreamPlayer and child.bus == &"Effets" and child.playing:
			if child.stream.resource_path == audio.asset_path("Effets", id):
				count += 1
	return count


func _verify_verdict() -> void:
	var siege := {"defender": "2", "result": {"winner": "defender"}}
	_expect(audio.siege_verdict(siege) == "victoire", "Une défense alliée victorieuse reçoit la bonne cadence")
	siege["result"]["winner"] = "attacker"
	_expect(audio.siege_verdict(siege) == "defaite", "La prise par un bot donne une défaite aux défenseurs")
	audio.set_scene("victoire")
	var path := audio.asset_path("Musique", "victoire")
	var voice: AudioStreamPlayer = audio._layers[path]
	voice.seek(voice.stream.get_length() - 0.15)
	await create_timer(0.5).timeout
	audio.set_scene("victoire")
	_expect(not audio._layers.has(path) and audio._layers.has(audio.asset_path("Musique", "carte")),
		"À la fin de la cadence, le voyage reprend et actualiser le bilan ne la relance pas")
	audio.end_session()


func _verify_button_and_events() -> void:
	await create_timer(1.8).timeout
	var button := Button.new()
	root.add_child(button)
	root.remove_child(button)
	root.add_child(button)
	button.pressed.emit()
	_expect(_playing("bouton") == 1, "Un bouton ajouté puis réinséré joue exactement un clic")
	button.free()
	audio.order_result(["forge", "objet"], {"ok": false})
	_expect(_playing("forge") == 0, "Un ordre refusé reste silencieux")
	audio.order_result(["forge", "objet"], {"ok": true})
	_expect(_playing("forge") == 1, "Une forge confirmée déclenche le marteau")
	audio.raid_notice("bot-1")
	audio.raid_notice("bot-1")
	_expect(_playing("alerte") == 1, "Le même raid ne sonne qu’une fois")
	var force := {"strikes": 0, "hero_activations": 0}
	var state := {"started_at": 42, "forces": {"attacker": force}}
	audio.battle_tick(state)
	force["strikes"] = 1
	audio.battle_tick(state)
	audio.battle_tick(state)
	_expect(_playing("frappe") == 1, "Une frappe ne sonne pas à chaque rendu")
	force["hero_activations"] = 1
	audio.battle_tick(state)
	_expect(_playing("sort") == 1, "Une activation joue son sort")
