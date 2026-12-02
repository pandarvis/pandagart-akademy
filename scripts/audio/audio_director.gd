extends Node
## Les transitions suivent les lecteurs, y compris si l’on revient sur un écran en plein fondu.

const MUSIC_LOOPS := ["cite", "carte", "academie", "recherche", "vallee", "bataille", "siege"]
const MUSIC := MUSIC_LOOPS + ["victoire", "defaite"]
const AMBIENCE := ["ville", "vent", "oiseaux", "feu"]
const EFFECTS := ["bouton", "ouverture", "fermeture", "chantier_lance", "chantier_termine", "ressources",
	"habitant", "recherche_terminee", "forge", "caravane", "frappe", "sort", "alerte", "victoire", "defaite"]
const FADE_SECONDS := 0.85
const DEFAULT_MUSIC_VOLUME := 0.64
const DEFAULT_EFFECTS_VOLUME := 0.60
const AMBIENCE_GAIN := 0.55
const EFFECT_COOLDOWN_MS := 80
const EFFECT_PITCH_VARIATION := 0.03

var settings_path := "user://son.cfg"
var music_volume := DEFAULT_MUSIC_VOLUME
var effects_volume := DEFAULT_EFFECTS_VOLUME
var effects_muted := false
var suspended := false
var current_music := ""
var current_ambience := ""
var _targets := {"Musique": "", "Ambiance": ""}
var _layers: Dictionary = {}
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
	for id: String in EFFECTS:
		_samples[id] = load(asset_path("Effets", id))
	for i in 6:
		var voice := AudioStreamPlayer.new()
		voice.bus = &"Effets"
		voice.volume_db = -6.0
		add_child(voice)
		_effects.append(voice)
	get_tree().node_added.connect(_attach_button)


func asset_path(bus: String, id: String) -> String:
	var extension := "ogg" if bus == "Musique" and id in MUSIC_LOOPS else "wav"
	return "res://assets/audio/%s/%s.%s" % [bus.to_lower(), id, extension]


func _attach_button(node: Node) -> void:
	if node is Button:
		var click := play_effect.bind("bouton")
		if not node.pressed.is_connected(click):
			node.pressed.connect(click)


func play_effect(id: String) -> void:
	if suspended or effects_muted or effects_volume <= 0.0 or not _samples.has(id):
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


func set_scene(music: String, ambience := "") -> void:
	if music != current_music:
		current_music = music
		_target("Musique", music)
	if ambience != current_ambience:
		current_ambience = ambience
		_target("Ambiance", ambience)
	if music != "bataille":
		_battle_start = -1


func end_session() -> void:
	set_scene("")
	_last_raid = ""
	for voice in _effects:
		voice.stop()
	for voice: AudioStreamPlayer in _layers.values():
		voice.stop()
		voice.queue_free()
	_layers.clear()


func _target(bus: String, id: String) -> void:
	var path := "" if id.is_empty() else asset_path(bus, id)
	_targets[bus] = path
	if not path.is_empty() and not _layers.has(path):
		var voice := AudioStreamPlayer.new()
		voice.stream = load(path)
		voice.bus = bus
		voice.volume_linear = 0.0
		add_child(voice)
		_layers[path] = voice
		voice.finished.connect(_music_finished.bind(path))
		voice.play()
		voice.stream_paused = suspended
	set_process(not suspended)


func _music_finished(path: String) -> void:
	var voice: AudioStreamPlayer = _layers[path]
	_layers.erase(path)
	voice.queue_free()
	if path == _targets["Musique"]:
		_target("Musique", "carte")


func _process(delta: float) -> void:
	if suspended:
		return
	if _resume_gain < 1.0:
		_resume_gain = move_toward(_resume_gain, 1.0, delta / 0.22)
		_apply_mix()
	var fading := false
	for path: String in _layers.keys():
		var voice: AudioStreamPlayer = _layers[path]
		var target := 1.0 if _targets[voice.bus] == path else 0.0
		var gain := move_toward(voice.volume_linear, target, delta / FADE_SECONDS)
		voice.volume_linear = gain
		if target == 0.0 and gain == 0.0:
			voice.stop()
			voice.queue_free()
			_layers.erase(path)
		elif not is_equal_approx(gain, target):
			fading = true
	set_process(fading or _resume_gain < 1.0)


func _notification(what: int) -> void:
	if not is_node_ready() or _effects.is_empty():
		return
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			suspended = true
			_resume_gain = 0.0
			_apply_mix()
			for voice in _effects:
				voice.stop()
			for voice: AudioStreamPlayer in _layers.values():
				voice.stream_paused = true
			set_process(false)
		NOTIFICATION_APPLICATION_RESUMED:
			if suspended:
				suspended = false
				for voice: AudioStreamPlayer in _layers.values():
					voice.stream_paused = false
				set_process(true)


func load_settings() -> void:
	var config := ConfigFile.new()
	config.load(settings_path)
	music_volume = _volume(config.get_value("son", "musique", DEFAULT_MUSIC_VOLUME), DEFAULT_MUSIC_VOLUME)
	effects_volume = _volume(config.get_value("son", "effets", DEFAULT_EFFECTS_VOLUME), DEFAULT_EFFECTS_VOLUME)
	var saved_mute: Variant = config.get_value("son", "effets_coupes", config.get_value("son", "muet", false))
	effects_muted = saved_mute is bool and saved_mute
	_apply_mix()


func _volume(value: Variant, fallback: float) -> float:
	if (value is float or value is int) and is_finite(float(value)):
		return clampf(float(value), 0.0, 1.0)
	return fallback


func set_levels(music: float, effects: float, mute_effects: bool) -> void:
	music_volume = _volume(music, music_volume)
	effects_volume = _volume(effects, effects_volume)
	effects_muted = mute_effects
	_apply_mix()
	if effects_muted:
		for voice in _effects:
			voice.stop()
	var config := ConfigFile.new()
	config.set_value("son", "musique", music_volume)
	config.set_value("son", "effets", effects_volume)
	config.set_value("son", "effets_coupes", effects_muted)
	if config.save(settings_path) != OK:
		push_warning("Impossible d’enregistrer les réglages du son.")


func _apply_mix() -> void:
	if OS.get_environment("PANDAGART_MUET") == "1":
		AudioServer.set_bus_mute(0, true)
	_bus_gain("Musique", music_volume)
	_bus_gain("Ambiance", effects_volume * AMBIENCE_GAIN)
	_bus_gain("Effets", effects_volume, effects_muted)


func _bus_gain(bus: StringName, level: float, muted := false) -> void:
	var index := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(0.0001, level * _resume_gain)))
	AudioServer.set_bus_mute(index, muted or suspended or level <= 0.0)


func add_settings_button(parent: Control) -> void:
	var panel = load("res://scripts/audio/sound_panel.gd")
	panel.add_launcher(self, parent)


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
			play_effect(id)
			heard[id] = true
		var delivery := (category == "commerce" and title != "Caravane arrivée") or (category == "territoire" and title == "Caravane arrivée")
		if (delivery or (category == "combat" and id == "victoire")) and not heard.has("ressources"):
			play_effect("ressources")
			heard["ressources"] = true
