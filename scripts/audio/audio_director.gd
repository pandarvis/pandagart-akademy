extends Node
## Le lecteur musical de l’autoload accompagne toute la navigation.

const THEME_PATH := "res://assets/audio/musique/theme.ogg"
const PRIVATE_THEME_PATH := "res://assets/audio/musique-privee/theme.ogg"
const Motion = preload("res://scripts/ui_motion.gd")
const EFFECTS := ["bouton", "ouverture", "fermeture", "chantier_lance", "chantier_termine", "ressources",
	"habitant", "recherche_terminee", "forge", "caravane", "frappe", "sort", "alerte", "victoire", "defaite", "carillon"]
const DEFAULT_MUSIC_VOLUME := 0.64
const DEFAULT_EFFECTS_VOLUME := 0.60
const EFFECT_COOLDOWN_MS := 80
const EFFECT_PITCH_VARIATION := 0.03

var settings_path := "user://son.cfg"
var music_volume := DEFAULT_MUSIC_VOLUME
var effects_volume := DEFAULT_EFFECTS_VOLUME
var effects_muted := false
## Interrupteur général « Son du jeu » des Réglages : faux coupe le bus Master (musique et bruitages).
var sound_on := true
var suspended := false
var _music_player: AudioStreamPlayer
var _effects: Array[AudioStreamPlayer] = []
var _samples: Dictionary = {}
var _last_effect_ms: Dictionary = {}
var _effect_random := RandomNumberGenerator.new()
var _resume_gain := 1.0
var _last_raid := ""
var _battle_start := -1
var _strikes := 0
var _casts := 0


func _ready() -> void:
	set_process(false)
	if "--serve" in OS.get_cmdline_user_args():
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	_music_player = AudioStreamPlayer.new()
	var music := load(_music_path(ResourceLoader.exists)) as AudioStreamOggVorbis
	if music != null:
		music.loop = true
	_music_player.stream = music
	_music_player.bus = &"Musique"
	add_child(_music_player)
	_music_player.play()
	for id: String in EFFECTS:
		_samples[id] = load(effect_path(id))
	for i in 6:
		var voice := AudioStreamPlayer.new()
		voice.bus = &"Effets"
		voice.volume_db = -6.0
		add_child(voice)
		_effects.append(voice)
	get_tree().node_added.connect(_attach_button)


static func _music_path(resource_exists: Callable) -> String:
	return PRIVATE_THEME_PATH if resource_exists.call(PRIVATE_THEME_PATH) else THEME_PATH


func effect_path(id: String) -> String:
	return "res://assets/audio/effets/%s.wav" % id


func _attach_button(node: Node) -> void:
	if node is Button:
		var click := play_effect.bind("bouton")
		if not node.pressed.is_connected(click):
			node.pressed.connect(click)


func play_effect(id: String) -> void:
	if suspended or not sound_on or effects_muted or effects_volume <= 0.0 or not _samples.has(id):
		return
	var now := Time.get_ticks_msec()
	var previous: int = _last_effect_ms.get(id, -EFFECT_COOLDOWN_MS)
	if now - previous < EFFECT_COOLDOWN_MS:
		return
	for voice in _effects:
		if not voice.playing:
			voice.stream = _samples[id]
			voice.pitch_scale = 1.0 + _effect_random.randf_range(-EFFECT_PITCH_VARIATION, EFFECT_PITCH_VARIATION)
			voice.play()
			_last_effect_ms[id] = now
			return


func set_scene(scene: String, _ambience := "") -> void:
	# Les appels de navigation servent encore à réinitialiser le suivi des frappes.
	if scene != "bataille":
		_battle_start = -1


func end_session() -> void:
	_battle_start = -1
	_last_raid = ""
	for voice in _effects:
		voice.stop()


func _process(delta: float) -> void:
	_resume_gain = move_toward(_resume_gain, 1.0, delta / 0.22)
	_apply_mix()
	set_process(_resume_gain < 1.0)


func _notification(what: int) -> void:
	if not is_node_ready() or not is_instance_valid(_music_player):
		return
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			suspended = true
			_resume_gain = 0.0
			_apply_mix()
			for voice in _effects:
				voice.stop()
			_music_player.stream_paused = true
			set_process(false)
		NOTIFICATION_APPLICATION_RESUMED:
			if suspended:
				suspended = false
				_music_player.stream_paused = false
				set_process(true)


func load_settings() -> void:
	var config := ConfigFile.new()
	config.load(settings_path)
	music_volume = _volume(config.get_value("son", "musique", DEFAULT_MUSIC_VOLUME), DEFAULT_MUSIC_VOLUME)
	effects_volume = _volume(config.get_value("son", "effets", DEFAULT_EFFECTS_VOLUME), DEFAULT_EFFECTS_VOLUME)
	var saved_mute: Variant = config.get_value("son", "effets_coupes", config.get_value("son", "muet", false))
	effects_muted = saved_mute is bool and saved_mute
	var saved_sound: Variant = config.get_value("son", "jeu", true)
	sound_on = saved_sound if saved_sound is bool else true
	_apply_mix()


func _volume(value: Variant, fallback: float) -> float:
	if (value is float or value is int) and is_finite(float(value)):
		return clampf(float(value), 0.0, 1.0)
	return fallback


## Volumes, coupure des bruitages et interrupteur général « Son du jeu » (faux : bus Master muet),
## mémorisés dans settings_path et repris au lancement par load_settings.
func set_levels(music: float, effects: float, mute_effects: bool, game_sound := sound_on) -> void:
	music_volume = _volume(music, music_volume)
	effects_volume = _volume(effects, effects_volume)
	effects_muted = mute_effects
	sound_on = game_sound
	_apply_mix()
	if effects_muted or not sound_on:
		for voice in _effects:
			voice.stop()
	var config := ConfigFile.new()
	config.set_value("son", "musique", music_volume)
	config.set_value("son", "effets", effects_volume)
	config.set_value("son", "effets_coupes", effects_muted)
	config.set_value("son", "jeu", sound_on)
	if config.save(settings_path) != OK:
		push_warning("Impossible d’enregistrer les réglages du son.")


## Coupe ou rétablit tout le son du jeu d’un geste, sans toucher aux volumes.
func set_sound_on(value: bool) -> void:
	set_levels(music_volume, effects_volume, effects_muted, value)


func _apply_mix() -> void:
	# Les tests imposent le silence (PANDAGART_MUET) ; sinon le bus Master suit « Son du jeu ».
	AudioServer.set_bus_mute(0, OS.get_environment("PANDAGART_MUET") == "1" or not sound_on)
	_bus_gain("Musique", music_volume)
	_bus_gain("Effets", effects_volume, effects_muted)


func _bus_gain(bus: StringName, level: float, muted := false) -> void:
	var index := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(0.0001, level * _resume_gain)))
	AudioServer.set_bus_mute(index, muted or suspended or level <= 0.0)


func sheet_changed(before: String, after: String) -> void:
	if before != after:
		play_effect("fermeture" if after.is_empty() else "ouverture")


func raid_notice(id: String) -> void:
	if id != _last_raid and not id.is_empty():
		play_effect("alerte")
	_last_raid = id


func siege_verdict(war: Dictionary) -> String:
	var winner: String = war.get("result", {}).get("winner", "")
	if winner not in ["attacker", "defender"]:
		return ""
	var defending := str(war.get("defender", "")) in ["1", "2"]
	return "victoire" if (winner == "defender") == defending else "defaite"


func siege_changes(previous: Dictionary, incoming: Dictionary) -> void:
	for id: String in incoming:
		if previous.has(id) and previous[id].get("result", {}).is_empty():
			var verdict := siege_verdict(incoming[id])
			if not verdict.is_empty():
				play_effect(verdict)


func battle_tick(state: Dictionary) -> void:
	var strikes := 0
	var casts := 0
	for force: Dictionary in state["forces"].values():
		strikes += int(force["strikes"])
		casts += int(force["hero_activations"])
	if _battle_start == state["started_at"]:
		if casts > _casts:
			play_effect("sort")
		elif strikes > _strikes:
			play_effect("frappe")
	_battle_start = state["started_at"]
	_strikes = strikes
	_casts = casts


func order_result(order: Array, result: Dictionary) -> void:
	if order.is_empty() or not result.get("ok", false):
		return
	if not suspended and order[0] in ["goal_claim", "academy_quest", "academy_ceremony"]:
		Motion.reward_pulse()
	if order[0] == "forge":
		play_effect("forge")
	elif order[0] in ["build", "upgrade"] or (order[0] == "territoire" and order[1] in ["build", "upgrade", "repair"]):
		play_effect("chantier_lance")


func completions(events: Array) -> void:
	# Une même livraison peut apparaître dans un lot de mises à jour.
	var heard := {}
	for event: Dictionary in events:
		var category: String = event["category"]
		var title: String = event["title"].get_slice(" · ", 0)
		var id := ""
		if category == "commerce" or title == "Caravane arrivée":
			id = "caravane"
		elif category == "expédition":
			id = "ressources"
		elif category == "combat":
			id = {"Victoire": "victoire", "Défaite": "defaite"}.get(title, "")
		elif category == "recherche" or title == "Recherche achevée":
			id = "recherche_terminee"
		elif title in ["Construction", "Amélioration", "Réparation", "Bourg fondé"]:
			id = "chantier_termine"
		if not id.is_empty() and not heard.has(id):
			if not suspended and id in ["chantier_termine", "victoire", "recherche_terminee", "caravane"]:
				Motion.reward_pulse()
			play_effect(id)
			heard[id] = true
		var delivery := (category == "commerce" and title != "Caravane arrivée") or (category == "territoire" and title == "Caravane arrivée")
		if (delivery or (category == "combat" and id == "victoire")) and not heard.has("ressources"):
			play_effect("ressources")
			heard["ressources"] = true
