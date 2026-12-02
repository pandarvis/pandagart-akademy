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
	_expect(AudioServer.is_bus_mute(0), "Le bus Master est muet au démarrage des tests")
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
		_verify_effect_assets()
		_verify_settings()
		await _verify_routes_and_pause()
		await _verify_verdict()
		await _verify_button_and_events()
		await _verify_effect_repetition()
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


func _verify_effect_assets() -> void:
	for id: String in Director.EFFECTS:
		var path := audio.asset_path("Effets", id)
		var frequent := id in ["bouton", "ouverture", "fermeture"]
		var stream := load(path) as AudioStreamWAV
		if frequent:
			_expect(stream.get_length() < 0.12, "Bruitages fréquents sous 120 ms · " + id)
		# En-tête PCM mono 16 bits des WAV du générateur. Mesure avant import et gains.
		var wav := FileAccess.open(path, FileAccess.READ)
		_expect(wav != null, "Fichier WAV source lisible · " + id)
		if wav == null:
			continue
		wav.seek(24)
		var rate := wav.get_32()
		_expect(rate == 22_050, "Fréquence du filtre de mesure · " + id)
		wav.seek(40)
		var byte_count := wav.get_32()
		var data := wav.get_buffer(byte_count)
		var frames := data.size() >> 1
		_expect(frames > 0 and data.size() == byte_count, "Trames PCM complètes · " + id)
		if frames == 0:
			continue
		var pcm := PackedFloat64Array()
		pcm.resize(frames)
		var peak := 0.0
		var onset := 0.0
		for i in frames:
			var sample := data.decode_s16(i * 2) / 32768.0
			pcm[i] = sample
			peak = maxf(peak, absf(sample))
			if i < 0.002 * rate:
				onset = maxf(onset, absf(sample))
		_expect(peak > 0.0 and peak <= db_to_linear(-18.0 if frequent else -12.0),
			"Crête sous le seuil · %s (%.2f dBFS)" % [id, linear_to_db(peak)])
		_expect(onset <= peak * 0.25, "Attaque progressive · " + id)
		var lufs := _effect_loudness(pcm)
		_expect(lufs <= (-29.9 if frequent else -23.9) and lufs >= (-33.0 if frequent else -27.0),
			"Sonie dans la plage cible · %s (%.2f LUFS)" % [id, lufs])


func _effect_loudness(pcm: PackedFloat64Array) -> float:
	# Pondération K à 22 050 Hz sur la durée du signal (échantillons < 3 s).
	for coeffs: Array in [
		[1.48120671, -2.18362681, 0.86826221, -1.34719967, 0.51304179],
		[0.99460674, -1.98921348, 0.99460674, -1.97839774, 0.97851458],
	]:
		var z1 := 0.0
		var z2 := 0.0
		for i in pcm.size():
			var sample := pcm[i]
			var filtered: float = coeffs[0] * sample + z1
			z1 = coeffs[1] * sample - coeffs[3] * filtered + z2
			z2 = coeffs[2] * sample - coeffs[4] * filtered
			pcm[i] = filtered
	var energy := 0.0
	for sample in pcm:
		energy += sample * sample
	return -0.691 + linear_to_db(sqrt(energy / pcm.size()))


func _verify_settings() -> void:
	audio.load_settings()
	_expect(AudioServer.is_bus_mute(0), "Le chargement des réglages garde le bus Master muet")
	_expect(is_zero_approx(AudioServer.get_bus_volume_db(0)), "Volume par défaut · Master")
	for pair: Array in [["Musique", 0.64], ["Effets", 0.6], ["Ambiance", 0.6 * 0.55]]:
		var index := AudioServer.get_bus_index(pair[0])
		_expect(not AudioServer.is_bus_mute(index) and is_equal_approx(
			db_to_linear(AudioServer.get_bus_volume_db(index)), pair[1]), "Volume par défaut · " + str(pair[0]))
	var legacy := ConfigFile.new()
	legacy.set_value("son", "muet", true)
	_expect(legacy.save(audio.settings_path) == OK, "Ancien réglage écrit dans le fichier de test")
	audio.load_settings()
	_expect(AudioServer.is_bus_mute(AudioServer.get_bus_index("Effets")) and
		not AudioServer.is_bus_mute(AudioServer.get_bus_index("Musique")), "L’ancienne coupure est reprise pour les bruitages")
	audio.set_levels(0.25, 0.81, true)
	var reloaded := Director.new()
	reloaded.settings_path = audio.settings_path
	reloaded.load_settings()
	_expect(is_equal_approx(reloaded.music_volume, 0.25) and is_equal_approx(reloaded.effects_volume, 0.81),
		"Les deux volumes reviennent du fichier de test")
	reloaded.free()
	for bus: String in ["Musique", "Ambiance", "Effets"]:
		_expect(AudioServer.is_bus_mute(AudioServer.get_bus_index(bus)) == (bus == "Effets"),
			"La coupure mémorisée agit uniquement sur les bruitages · " + bus)
	audio.play_effect("bouton")
	_expect(_playing("bouton") == 0, "Aucun bruitage ne démarre lorsque la case est cochée")
	audio.set_levels(0.25, 0.81, false)
	_expect(AudioServer.is_bus_mute(0), "La réactivation des bruitages garde le bus Master muet")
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
			_expect(sliders[0].accessibility_name == "Musique" and sliders[1].accessibility_name == "Bruitages",
				"Les deux curseurs portent leur libellé accessible")
			sliders[0].value = 37
			_expect(is_equal_approx(audio.music_volume, 0.37) and is_equal_approx(audio.effects_volume, 0.81),
				"Le curseur Musique laisse le niveau des bruitages en place")
			sliders[1].value = 44
			_expect(is_equal_approx(audio.music_volume, 0.37) and is_equal_approx(audio.effects_volume, 0.44),
				"Le curseur Bruitages laisse le niveau de la musique en place")
		var switches := dialog.find_children("*", "CheckButton", true, false)
		_expect(switches.size() == 1 and switches[0].text == "Couper les bruitages", "La coupure est accessible")
		if switches.size() == 1:
			switches[0].button_pressed = true
			_expect(AudioServer.is_bus_mute(AudioServer.get_bus_index("Effets")) and
				not AudioServer.is_bus_mute(AudioServer.get_bus_index("Musique")), "La case coupe le bus Effets")
			switches[0].button_pressed = false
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


func _verify_effect_repetition() -> void:
	audio.end_session()
	var pitches := {}
	for i in 4:
		audio.play_effect("ouverture")
		audio.play_effect("fermeture")
		audio.play_effect("ouverture")
		_expect(_playing("ouverture") == 1, "Une répétition immédiate du même bruitage est ignorée")
		_expect(_playing("fermeture") == 1, "Un autre bruitage peut démarrer dans les 80 ms")
		for voice in audio._effects:
			if voice.playing:
				_expect(voice.pitch_scale >= 0.97 - 0.00001 and voice.pitch_scale <= 1.03 + 0.00001,
					"La hauteur varie dans une plage de ±3 %")
				if voice.stream.resource_path == audio.asset_path("Effets", "ouverture"):
					pitches[voice.pitch_scale] = true
				voice.stop()
		await create_timer(0.09).timeout
	_expect(pitches.size() > 1, "Le même bruitage peut rejouer après 80 ms avec une autre hauteur")
