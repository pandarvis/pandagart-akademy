extends "res://tests/support/ui_test.gd"

const Director = preload("res://scripts/audio/audio_director.gd")
const Game = preload("res://main.tscn")
const Title = preload("res://titre.tscn")
const MUSIC_DIR := "res://assets/audio/musique/"
const THEME := MUSIC_DIR + "theme.ogg"
const PRIVATE_THEME := "res://assets/audio/musique-privee/theme.ogg"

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
	_verify_music_path()
	_verify_effect_assets()
	_verify_settings()
	await _verify_playback()
	_verify_siege_effect()
	await _verify_button_and_events()
	await _verify_effect_repetition()
	audio.end_session()
	for voice in _background_players():
		voice.stop()
	DirAccess.remove_absolute(audio.settings_path)
	audio.settings_path = original_path
	audio.load_settings()
	_finish("sons, boucles, navigation, réglages et reprise", [])


func _verify_assets() -> void:
	var music_files := DirAccess.get_files_at(MUSIC_DIR)
	_expect(music_files == PackedStringArray(["theme.ogg", "theme.ogg.import"]), "Un seul morceau est livré")
	var ambience_dir := "res://assets/audio/ambiance"
	_expect(not DirAccess.dir_exists_absolute(ambience_dir) or DirAccess.get_files_at(ambience_dir).is_empty(),
		"Les WAV d’ambiance et leurs imports ont été retirés")
	if not ResourceLoader.exists(THEME):
		_expect(false, "Le thème est importé")
		return
	var stream := load(THEME) as AudioStreamOggVorbis
	_expect(stream != null and stream.get_length() > 0.0, "Le flux Vorbis est lisible")
	if stream != null:
		_expect(stream.loop and is_zero_approx(stream.loop_offset), "Le thème boucle depuis le début du flux")


func _verify_music_path() -> void:
	_expect(Director._music_path(func(path: String) -> bool: return path == PRIVATE_THEME) == PRIVATE_THEME,
		"Le thème privé est prioritaire quand il est disponible")
	_expect(Director._music_path(func(_path: String) -> bool: return false) == THEME,
		"Le thème livré est choisi en l’absence du thème privé")


func _verify_effect_assets() -> void:
	for id: String in Director.EFFECTS:
		var path := audio.effect_path(id)
		var frequent := id in ["bouton", "ouverture", "fermeture"]
		if not ResourceLoader.exists(path):
			_expect(false, "Ressource présente · " + path)
			continue
		var stream := load(path) as AudioStreamWAV
		_expect(stream != null and stream.get_length() > 0.0, "Échantillon lisible · " + path)
		if stream == null:
			continue
		_expect(stream.loop_mode == AudioStreamWAV.LOOP_DISABLED, "Jeu unique · " + path)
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
	for pair: Array in [["Musique", 0.64], ["Effets", 0.6]]:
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
	for bus: String in ["Musique", "Effets"]:
		_expect(AudioServer.is_bus_mute(AudioServer.get_bus_index(bus)) == (bus == "Effets"),
			"La coupure mémorisée agit uniquement sur les bruitages · " + bus)
	audio.play_effect("bouton")
	_expect(_playing("bouton") == 0, "Aucun bruitage ne démarre lorsque la case est cochée")
	audio.set_levels(0.25, 0.81, false)
	_expect(AudioServer.is_bus_mute(0), "La réactivation des bruitages garde le bus Master muet")
	for pair: Array in [["Musique", 0.25], ["Effets", 0.81]]:
		var index := AudioServer.get_bus_index(pair[0])
		_expect(not AudioServer.is_bus_mute(index) and is_equal_approx(
			db_to_linear(AudioServer.get_bus_volume_db(index)), pair[1]), "Volume appliqué · " + str(pair[0]))
	_verify_game_sound_switch()


## « Son du jeu » : la coupure générale agit sur le bus Master, revient du fichier et ne touche pas aux
## volumes. Le silence imposé aux tests (PANDAGART_MUET) est levé le temps de voir le bus Master suivre
## l’interrupteur, sous le pilote Dummy.
func _verify_game_sound_switch() -> void:
	_expect(audio.sound_on, "Le son du jeu est actif par défaut")
	OS.set_environment("PANDAGART_MUET", "")
	audio.set_sound_on(true)
	_expect(not AudioServer.is_bus_mute(0), "Son du jeu actif : le bus Master joue")
	audio.set_sound_on(false)
	_expect(AudioServer.is_bus_mute(0), "Son du jeu coupé : le bus Master est muet")
	_expect(is_equal_approx(audio.music_volume, 0.25) and is_equal_approx(audio.effects_volume, 0.81)
		and not audio.effects_muted, "La coupure générale garde les volumes et la case des bruitages")
	audio.play_effect("ouverture")
	_expect(_playing("ouverture") == 0, "Aucun bruitage ne démarre quand le son du jeu est coupé")
	var saved := ConfigFile.new()
	_expect(saved.load(audio.settings_path) == OK and saved.get_value("son", "jeu", true) == false,
		"La coupure générale est écrite dans le fichier des réglages du son")
	# Relancement : un gestionnaire neuf relit le fichier et rend le bus Master muet de lui-même.
	audio.sound_on = true
	audio._apply_mix()
	_expect(not AudioServer.is_bus_mute(0), "Le bus Master rejoue avant le rechargement")
	var reloaded := Director.new()
	reloaded.settings_path = audio.settings_path
	reloaded.load_settings()
	_expect(not reloaded.sound_on and AudioServer.is_bus_mute(0),
		"Après rechargement, le son du jeu reste coupé et le bus Master muet")
	reloaded.free()
	audio.load_settings()
	_expect(not audio.sound_on and AudioServer.is_bus_mute(0), "Le gestionnaire du jeu reprend la coupure au lancement")
	audio.set_sound_on(true)
	_expect(not AudioServer.is_bus_mute(0), "Son du jeu rétabli : le bus Master rejoue")
	var legacy := ConfigFile.new()
	legacy.set_value("son", "musique", 0.5)
	legacy.set_value("son", "jeu", "oui")
	_expect(legacy.save(audio.settings_path) == OK, "Réglage illisible écrit dans le fichier de test")
	audio.load_settings()
	_expect(audio.sound_on and not AudioServer.is_bus_mute(0), "Un réglage ancien ou illisible laisse le son du jeu actif")
	OS.set_environment("PANDAGART_MUET", "1")
	audio.set_levels(0.25, 0.81, false, true)
	_expect(AudioServer.is_bus_mute(0), "Le silence des tests revient sur le bus Master")


func _verify_playback() -> void:
	var title := Title.instantiate()
	title.news_settings_path = _test_folder.path_join("nouveautes.cfg")
	title.launch_mode = {"kind": "solo", "link": {}}
	root.add_child(title)
	await process_frame
	var title_players := _background_players()
	_expect(title_players.size() == 1, "Un seul lecteur de fond dès l’écran titre")
	var voice: AudioStreamPlayer = title_players[0] if title_players.size() == 1 else null
	var before := 0.0
	if voice != null:
		var expected_theme := PRIVATE_THEME if ResourceLoader.exists(PRIVATE_THEME) else THEME
		var plays_theme := voice.bus == &"Musique" and voice.playing and voice.stream != null and voice.stream.resource_path == expected_theme
		_expect(plays_theme,
			"Le thème disponible joue sur le bus Musique · " + expected_theme)
		if not plays_theme:
			voice = null
	if voice != null:
		var seek_position := minf(25.0, voice.stream.get_length() / 4.0)
		voice.seek(seek_position)
		await create_timer(0.15).timeout
		before = voice.get_playback_position()
		_expect(before >= seek_position, "Le thème avance sur l’écran titre")
	title.free()

	var game = Game.instantiate()
	game.demo_city = true
	root.add_child(game)
	await process_frame
	if is_instance_valid(voice):
		_expect(_background_players() == [voice] and voice.playing and voice.get_playback_position() >= before,
			"La cité conserve la lecture de l’écran titre")
		before = voice.get_playback_position()
	_press(game, "Territoires")
	await create_timer(0.15).timeout
	if is_instance_valid(voice):
		_expect(_background_players() == [voice] and voice.playing and voice.get_playback_position() > before,
			"Le même lecteur avance de la cité aux territoires")

	audio.set_scene("victoire")
	audio.set_scene("defaite")
	if is_instance_valid(voice):
		_expect(_background_players() == [voice] and voice.playing and voice.get_playback_position() > before,
			"Les verdicts laissent jouer le thème sans ajouter de lecteur")
		voice.seek(voice.stream.get_length() - 0.15)
		await create_timer(0.5).timeout
		_expect(voice.playing and voice.get_playback_position() < 1.5, "Le thème boucle pendant la lecture")
		audio.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		_expect(audio.suspended and voice.stream_paused, "Le thème se met en pause en arrière-plan")
		audio.play_effect("sort")
		_expect(_playing("sort") == 0, "Une action en arrière-plan reste silencieuse")
		audio.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		await create_timer(0.3).timeout
		_expect(not audio.suspended and voice.playing and not voice.stream_paused,
			"Le thème reprend sur le même lecteur")

	_verify_sound_panel(game)
	game.free()
	await process_frame
	if is_instance_valid(voice):
		_expect(_background_players() == [voice] and voice.playing, "Le thème continue à la sortie du jeu")
	else:
		_expect(false, "Le lecteur du thème survit à la sortie du jeu")


func _background_players() -> Array[AudioStreamPlayer]:
	var players: Array[AudioStreamPlayer] = []
	for child in audio.get_children():
		if child is AudioStreamPlayer and child.bus != &"Effets":
			players.append(child)
	return players


func _verify_sound_panel(game: Control) -> void:
	game.navigate("chronique")
	_expect(_find_button(game.shell.options, "Son") == null and _find_button(game.shell.options, "Son du jeu") == null,
		"Le son ne se règle plus depuis la Chronique")
	game.shell.settings_button.pressed.emit()
	var dialog: Control = game.settings
	_expect(dialog.visible and dialog.find_child("SectionSon", true, false) != null,
		"La section Son s’ouvre depuis le bouton ⚙ des Réglages")
	if dialog.visible:
		_expect(_find_label(dialog, "Musique : Willow Lane Waltz — turning_pages (Pixabay)") != null,
			"Le panneau affiche le crédit de la musique")
		var sliders := dialog.find_children("*", "HSlider", true, false)
		_expect(sliders.size() == 2, "Les deux réglages de volume sont accessibles")
		if sliders.size() == 2:
			_expect(sliders[0].accessibility_name == "Musique" and sliders[1].accessibility_name == "Bruitages",
				"Les deux curseurs portent leur libellé accessible")
			sliders[0].value = 37
			_expect(is_equal_approx(audio.music_volume, 0.37) and is_equal_approx(audio.effects_volume, 0.81),
				"Le curseur Musique laisse le niveau des bruitages en place")
			var music_bus := AudioServer.get_bus_index("Musique")
			_expect(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(music_bus)), 0.37),
				"Le curseur Musique règle le bus du thème")
			sliders[1].value = 44
			_expect(is_equal_approx(audio.music_volume, 0.37) and is_equal_approx(audio.effects_volume, 0.44),
				"Le curseur Bruitages laisse le niveau de la musique en place")
		var section := dialog.find_child("SectionSon", true, false) as Control
		var switches: Array = section.find_children("*", "CheckButton", true, false) if section != null else []
		_expect(switches.size() == 2 and switches[0].text == "Son du jeu" and switches[1].text == "Couper les bruitages",
			"« Son du jeu » vient en tête, puis la coupure des bruitages")
		if switches.size() == 2:
			var master: CheckButton = switches[0]
			var effects: CheckButton = switches[1]
			_expect(master.button_pressed and not sliders.is_empty()
				and master.get_index() < (sliders[0] as Control).get_parent().get_index(),
				"L’interrupteur général est actif et placé au-dessus des volumes")
			effects.button_pressed = true
			_expect(AudioServer.is_bus_mute(AudioServer.get_bus_index("Effets")) and
				not AudioServer.is_bus_mute(AudioServer.get_bus_index("Musique")), "La case coupe le bus Effets")
			effects.button_pressed = false
			OS.set_environment("PANDAGART_MUET", "")
			audio._apply_mix()
			master.button_pressed = false
			var silent := dialog.find_child("SonCoupe", true, false) as Control
			_expect(AudioServer.is_bus_mute(0) and not audio.sound_on and silent != null and silent.visible,
				"Un geste sur « Son du jeu » coupe le bus Master et l’écran le signale")
			_expect(is_equal_approx(audio.music_volume, 0.37) and is_equal_approx(audio.effects_volume, 0.44),
				"Les volumes restent en place sous la coupure générale")
			var reloaded := Director.new()
			reloaded.settings_path = audio.settings_path
			reloaded.load_settings()
			_expect(not reloaded.sound_on, "La coupure faite à l’écran est mémorisée pour le prochain lancement")
			reloaded.free()
			master.button_pressed = true
			_expect(not AudioServer.is_bus_mute(0) and audio.sound_on and not silent.visible,
				"Un second geste rétablit la musique et les bruitages")
			OS.set_environment("PANDAGART_MUET", "1")
			audio._apply_mix()
		_press(dialog, "Retour")
		_expect(not dialog.visible, "Le retour ‹ ferme les Réglages")


func _playing(id: String) -> int:
	var count := 0
	for child in audio.get_children():
		if child is AudioStreamPlayer and child.bus == &"Effets" and child.playing:
			if child.stream.resource_path == audio.effect_path(id):
				count += 1
	return count


func _verify_siege_effect() -> void:
	var siege := {"defender": "2", "result": {"winner": "defender"}}
	_expect(audio.siege_verdict(siege) == "victoire", "Une défense alliée victorieuse reçoit le bon signal")
	siege["result"]["winner"] = "attacker"
	_expect(audio.siege_verdict(siege) == "defaite", "La prise par un bot donne une défaite aux défenseurs")
	audio.siege_changes({"test": {}}, {"test": siege})
	_expect(_playing("defaite") == 1, "Le signal de défaite du bus Effets est conservé")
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
				if voice.stream.resource_path == audio.effect_path("ouverture"):
					pitches[voice.pitch_scale] = true
				voice.stop()
		await create_timer(0.09).timeout
	_expect(pitches.size() > 1, "Le même bruitage peut rejouer après 80 ms avec une autre hauteur")
