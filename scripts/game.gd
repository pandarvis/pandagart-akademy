extends Control

const World = preload("res://scripts/world.gd")
const GameClock = preload("res://scripts/game_clock.gd")
const Store = preload("res://scripts/world_store.gd")
const Ui = preload("res://scripts/ui.gd")
const SafeArea = preload("res://scripts/safe_area.gd")
const CityDemo = preload("res://scripts/city_demo.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Commerce = preload("res://scripts/commerce.gd")
const Actions = preload("res://scripts/city_actions.gd")
const AcademyGoals = preload("res://scripts/academy_goals.gd")
const DailyGoals = preload("res://scripts/daily_goals.gd")
const Valley = preload("res://scripts/valley_session.gd")
const INTERRUPTED_ORDER_PREFIX := "Connexion interrompue."
const Territory = preload("res://scripts/territory.gd")
const GameValley = preload("res://scripts/game_valley.gd")
const BotChronicle = preload("res://scripts/bot_chronicle.gd")
const AbsenceTracker = preload("res://scripts/absence_tracker.gd")
const AUTOSAVE_INTERVAL_MSEC := 15_000
const RENDER_IDLE_DELAY := 0.5
const Audio = preload("res://scripts/audio/audio_director.gd")
const FeedbackSheet = preload("res://scripts/screens/feedback_sheet.gd")
const SettingsScreen = preload("res://scripts/screens/settings_screen.gd")
const DisplaySettings = preload("res://scripts/display_settings.gd")
const CityBench = preload("res://scripts/city_bench.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const Notifications = preload("res://scripts/notifications.gd")
const Preparation = preload("res://scripts/boot/boot_preparation.gd")
const StartupWatch = preload("res://scripts/boot/startup_watch.gd")
const Link = preload("res://scripts/valley_link.gd")
## Un seul monde : en pleine partie, une coupure plus longue que ce délai ouvre l’écran d’attente
## « La vallée est hors de portée » (une coupure brève laisse la partie à l’écran).
const OUT_OF_REACH_DELAY_MSEC := 6_000
## Après un refus du serveur (code, siège, version), l’écran d’attente retente toutes les 30 s.
const REFUSED_RETRY_MSEC := GameValley.REFUSED_RETRY_MSEC
## En vallée, le serveur avance sans la partie : les échéances restent valables au-delà du rattrapage solo.
const VALLEY_NOTIFICATION_HORIZON := 7 * 86_400


var save_folder := "user://"
var simulated_safe_area := Rect2()
var safe_insets := Vector4i.ZERO
var demo_city := false
## Mode de lancement (scripts/valley_link.gd) : {"kind": "vallee"|"sans_liaison"|"solo", "link": {…}}.
## Vide : détecté au lancement (fichier de liaison du déploiement, arguments de développement sur PC).
var launch_mode: Dictionary = {}
## Un seul monde : cet appareil joue sa cité de la vallée. Aucune partie solo, aucune ancienne sauvegarde
## solo n’est chargée ; seul le carnet du guide reste sur l’appareil (Link.DEVICE_FOLDER).
var valley_only := false
var world: World
var store: Store
var view := "cité"
var resume_report := AbsenceTracker.new()
# The scene owns callbacks so a screen cannot retain itself.
var live_updates: Array[Callable] = []
var _clock := 0.0
var _clock_speed := GameClock.configured_factor()
var _simulation_anchor := 0
var _wall_anchor := 0
var _clock_started_msec := 0
var _paused_at_msec := -1
var _last_save_msec := -1
var _background := false
var _render_idle := 0.0
var _initial_low_power := false
var _initial_idle_sleep := 0
var _render_loop_was_enabled := true
var _built := false
var _resource_open := ""
var _save_ok := true
var _feedback := ""
var _latest_completion := ""
var _completion_diplomacy := {}
var _completion_until := 0
var _valley: Valley
## Livraisons reçues pendant l’accueil, avant que le bilan de la partie soit prêt.
var _entry_finished: Array = []
var _remote_play := false
var _valley_seat := 1
var _valley_reconnecting := false
var _remote_feedback := ""
var _remote_order_pending := false
var _order_failed := false
var _ally_summary: Dictionary = {}
var _remote_territory: Dictionary = {}
var _remote_snapshot_tick := 0
var _skip_away_presentations := false
@onready var audio: Audio = get_node("/root/AudioDirector")
var _audio_detail := ""
var _remote_audio_order: Array = []
var _hero_counter_focus := false
var _offline_since := -1
var _refused_at := -1

var shell := preload("res://scripts/interface_shell.gd").new()
var city := preload("res://scripts/screens/city_screen.gd").new()
var resource := preload("res://scripts/screens/resource_screen.gd").new()
var population := preload("res://scripts/screens/population_screen.gd").new()
var map := preload("res://scripts/screens/map_screen.gd").new()
var bot_city := preload("res://scripts/screens/bot_city_sheet.gd").new()
var diplomacy := preload("res://scripts/screens/diplomacy_screen.gd").new()
var expedition := preload("res://scripts/screens/expedition_screen.gd").new()
var chronicle := preload("res://scripts/screens/chronicle_screen.gd").new()
var goals := preload("res://scripts/screens/goals_screen.gd").new()
var valley_screen := preload("res://scripts/screens/valley_screen.gd").new()
var caravan := preload("res://scripts/screens/caravan_screen.gd").new()
var campaigns := preload("res://scripts/screens/campaigns_screen.gd").new()
var settlement := preload("res://scripts/screens/settlement_sheet.gd").new()
var tile := preload("res://scripts/screens/tile_sheet.gd").new()
var deposit := preload("res://scripts/screens/deposit_sheet.gd").new()
var research := preload("res://scripts/screens/research_screen.gd").new()
var heroes := preload("res://scripts/screens/heroes_screen.gd").new()
var quests := preload("res://scripts/screens/quests_screen.gd").new()
var units := preload("res://scripts/screens/units_screen.gd").new()
var market := preload("res://scripts/screens/market_routes.gd").new()
## Tracé et fiche d’une route commerciale, sur la carte des Territoires (trade_route_sheet.gd).
var trade := preload("res://scripts/screens/trade_route_sheet.gd").new()
var battle := preload("res://scripts/screens/battle_screen.gd").new()
var forge := preload("res://scripts/screens/forge_screen.gd").new()
var armory := preload("res://scripts/screens/armory_screen.gd").new()
var workshop_controls := preload("res://scripts/screens/workshop_controls.gd").new()
var tutorial := preload("res://scripts/tutorial/guide.gd").new()
var coach := preload("res://scripts/tutorial/opening.gd").new()
var feedback: FeedbackSheet
var notification_settings: Notifications.Settings
## Écran Réglages, ouvert par le bouton ⚙ du bandeau.
var settings: SettingsScreen


func _ready() -> void:
	var joined_at_title := is_instance_valid(_valley)
	if not joined_at_title:
		_valley = GameValley.new()
		_valley.name = "Vallee"
		add_child(_valley)
	else:
		_valley.move_client(self)
	if "--serve" in OS.get_cmdline_user_args():
		_start_valley_server()
		return
	_initial_low_power = OS.low_processor_usage_mode
	_initial_idle_sleep = OS.low_processor_usage_mode_sleep_usec
	_valley.updated.connect(_receive_valley)
	_valley.status_changed.connect(_valley_status_changed)
	theme = Ui.theme()
	# « Réduire les animations » (écran Réglages) s’applique dès le lancement, avant la coque.
	DisplaySettings.restore(DisplaySettings.path_in(save_folder))
	demo_city = demo_city or CityDemo.requested()
	if launch_mode.is_empty():
		launch_mode = {"kind": Link.SOLO, "link": {}} if demo_city or OS.has_feature("web") else Link.detect(save_folder)
	valley_only = not demo_city and launch_mode.get("kind", Link.SOLO) != Link.SOLO
	if demo_city:
		var wall := _wall_timestamp()
		_start_clock(wall, wall)
		world = CityDemo.create_world(wall)
	elif valley_only:
		# La cité vient du serveur ; ce monde local ne garde que le carnet du guide et reste caché
		# derrière l’écran d’attente jusqu’au premier état reçu.
		var device := Link.device_folder(save_folder)
		DirAccess.make_dir_recursive_absolute(device)
		store = Store.new(device)
		_load_solo_clock()
	else:
		store = Store.new(save_folder)
		_load_solo_clock()
	notification_settings = Notifications.Settings.new(save_folder)
	Strategy.ensure(world)
	Territory.prepare(world, world.now)
	# L’atlas et les fiches lisent la géographie de la partie chargée.
	Territory.Map.use_map(territory_map())
	for component in [shell, city, map, resource, population, heroes, units, market, trade, expedition, battle,
			campaigns, diplomacy, valley_screen, caravan, chronicle, goals, research, forge, armory, workshop_controls,
			settlement, tile, bot_city, deposit, quests]:
		component.setup(self)
	_catch_up(0 if demo_city or valley_only else _wall_anchor - store._resume_at)
	campaigns.sync_solo()
	tutorial.setup(self)
	_save()
	shell.mount()
	goals.mount()
	tutorial.mount()
	chronicle.mount_report()
	feedback = FeedbackSheet.new()
	add_child(feedback)
	settings = SettingsScreen.new(self)
	add_child(settings)
	add_child(coach)
	coach.mount(self)
	_built = true
	get_viewport().size_changed.connect(_resize)
	_resize()
	# Démarrage : la cité préparée par l’écran de chargement vient d’être reprise (_resize → render) ;
	# plus aucune préparation ensuite, et le relevé des 30 premières secondes de jeu commence.
	var loaded := not Preparation.last_report.is_empty() and not Preparation.sealed
	Preparation.enter_game()
	if loaded:
		StartupWatch.watch(self)
	if valley_only:
		# Un seul monde : la cité de la liaison, directement, derrière l’écran d’attente.
		_valley.connection_path = save_folder.path_join(Valley.CONNECTION_FILE)
		if launch_mode["kind"] == Link.VALLEY:
			_valley_seat = int(launch_mode["link"]["seat"])
			if not joined_at_title:
				_valley.link_to(launch_mode["link"])
		if joined_at_title and _valley.state == "connected":
			_receive_valley({"order": {}, "report": {"finished": [], "rivals": []}})
		if not _remote_play:
			valley_screen.show_waiting()
			if joined_at_title and _valley.state == "failed":
				_refused_at = Time.get_ticks_msec()
	if not valley_screen.waiting_visible() and _valley.state != "connecting":
		if not _open_diplomacy_notification():
			chronicle.present_pending_report()


func _process(delta: float) -> void:
	if not _built or _background:
		return
	shell.refresh_motion_preference()
	_update_render_power(delta)
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		settlement.fit_keyboard(DisplayServer.virtual_keyboard_get_height())
	_clock += delta
	if _clock < (1.0 if _remote_play or valley_only else 0.5):
		return
	_clock = 0.0
	watch_reach()
	if valley_only and not _remote_play:
		return
	_open_diplomacy_notification()
	if _remote_play:
		goals.update_display()
		caravan.update_time()
		campaigns.update_notices()
		if campaigns.opened or view == "diplomatie":
			for update in live_updates:
				update.call()
		return
	var report := _advance_world(_timestamp())
	var wars_changed := campaigns.sync_solo()
	if not report["finished"].is_empty() or not report["rivals"].is_empty():
		_note_completion(report)
		_save()
		render(true)
	elif wars_changed and (campaigns.is_viewing() or view == "diplomatie"):
		render(true)
	if not demo_city and not store.read_only and (not _save_ok or _last_save_msec < 0 \
			or _monotonic_msec() - _last_save_msec >= AUTOSAVE_INTERVAL_MSEC):
		_save()
	shell.refresh_live(true)
	goals.update_display()


func _input(event: InputEvent) -> void:
	if _built and not _background and (event is InputEventScreenTouch or event is InputEventScreenDrag
			or event is InputEventMouse or event.is_pressed()):
		_wake_rendering()
		if is_instance_valid(city.photo) or is_instance_valid(heroes.arrival):
			return
		shell.handle_drawer_gesture(event)
		shell.dismiss_reserve_outside(event)


## Un seul monde : l’écran d’attente couvre la partie après une coupure prolongée et, après un refus du
## serveur, relance un essai toutes les REFUSED_RETRY_MSEC. Appelé chaque seconde par _process.
func watch_reach(now := Time.get_ticks_msec()) -> void:
	if not valley_only or launch_mode.get("kind") != Link.VALLEY:
		return
	if _valley.state == "connected":
		_offline_since = -1
		return
	if _offline_since < 0:
		_offline_since = now
	if not valley_screen.waiting_visible() and now - _offline_since >= OUT_OF_REACH_DELAY_MSEC:
		valley_screen.show_waiting()
	if _valley.state == "failed" and _refused_at >= 0 and now - _refused_at >= REFUSED_RETRY_MSEC:
		_refused_at = -1
		valley_screen.retry_now()


func _wake_rendering() -> void:
	_render_idle = 0.0
	OS.low_processor_usage_mode = false
	OS.low_processor_usage_mode_sleep_usec = _initial_idle_sleep


func _update_render_power(delta: float) -> void:
	var stage := city.stage
	# Lot 6 : le banc de mesure de la cité garde le moteur éveillé.
	if CityBench.running:
		_wake_rendering()
		return
	# Lot 5 : une cité immobile dont l’ambiance est au repos (mouvement réduit, économie d’énergie, plan
	# sans cultures) laisse le moteur se reposer ; un toucher, un trajet ou l’ambiance le réveillent.
	if (is_instance_valid(stage) and stage.is_visible_in_tree() and stage.is_processing() and stage.wants_frames()
			or is_instance_valid(map.atlas) and map.atlas.is_gesture_active()):
		_wake_rendering()
		return
	_render_idle += delta
	if _render_idle < RENDER_IDLE_DELAY:
		return
	if get_tree().get_processed_tweens().any(func(tween: Tween) -> bool: return tween.is_running()):
		_wake_rendering()
	else:
		OS.low_processor_usage_mode_sleep_usec = 33_333
		OS.low_processor_usage_mode = true


func _note_completion(report: Dictionary) -> void:
	var finished: Array = report["finished"]
	audio.completions(finished)
	if _note_bot_messages(finished):
		return
	for index in range(finished.size() - 1, -1, -1):
		var event: Dictionary = finished[index]
		if event.get("category") == BotChronicle.BOT_EVENT:
			continue
		if _remote_play and caravan.is_arrival(event):
			continue
		_latest_completion = event["title"]
		_completion_diplomacy.clear()
		_completion_until = world.now + 14
		break


func _note_bot_messages(events: Array) -> bool:
	for index in range(events.size() - 1, -1, -1):
		var entry: Dictionary = events[index]
		if entry.has("bot_message"):
			_note_bot_message(entry)
			return true
	return false


func _note_bot_message(message: Dictionary) -> void:
	_latest_completion = message["title"]
	_completion_diplomacy = message["diplomacy"].duplicate()
	_completion_until = world.now + 14


func _note_new_bot_messages(previous: Array) -> void:
	for entry: Dictionary in Diplomacy.letters(world):
		if entry not in previous:
			_note_bot_message(entry)
			return


func _notification(what: int) -> void:
	if not _built:
		return
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			if not _background:
				_render_loop_was_enabled = RenderingServer.render_loop_enabled
			RenderingServer.render_loop_enabled = false
			OS.low_processor_usage_mode = true
			_background = true
			_skip_away_presentations = _remote_play
			heroes.dismiss_presentations()
			_paused_at_msec = _monotonic_msec()
			cancel_pointer_gestures()
			# The next visit's recap starts at the last simulation tick the player saw.
			_save()
			if _remote_play:
				resume_report.flush_valley(save_folder)
			# Le plugin natif lit ce fichier juste après, à l’entrée en arrière-plan.
			sync_notifications()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			coach.cancel_pointer()
			shell.cancel_drawer_gesture()
			sync_notifications()
		NOTIFICATION_APPLICATION_RESUMED:
			RenderingServer.render_loop_enabled = _render_loop_was_enabled
			_wake_rendering()
			_background = false
			shell.refresh_motion_preference()
			_update_safe_area()
			if _remote_play or valley_only:
				# La reconnexion du retour laisse son délai avant l’écran d’attente.
				_offline_since = -1
				return
			var elapsed := floori((_monotonic_msec() - _paused_at_msec) / 1000.0) if _paused_at_msec >= 0 else 0
			_resume_clock()
			_catch_up(elapsed)
			heroes.watch_arrivals(false)
			campaigns.sync_solo()
			_save()
			render(true)
			chronicle.present_pending_report()
		NOTIFICATION_WM_CLOSE_REQUEST:
			_save()
			if _remote_play:
				resume_report.flush_valley(save_folder)


func cancel_pointer_gestures() -> void:
	coach.cancel_pointer()
	shell.cancel_drawer_gesture()
	if is_instance_valid(city.stage):
		city.stage.cancel_gesture()
	if is_instance_valid(map.atlas):
		map.atlas.cancel_gesture()


func _catch_up(elapsed := 0) -> void:
	var before := {}
	if elapsed > AbsenceTracker.Report.MIN_ABSENCE_SECONDS:
		before = AbsenceTracker.snapshot(world, territory_map(), "1")
	var report := _advance_world(_timestamp(), false)
	_note_bot_messages(report["finished"])
	goals.watch_rewards(true)
	var finished: Array = report["finished"].filter(func(event: Dictionary) -> bool: return event["category"] != BotChronicle.BOT_EVENT)
	var after := {} if before.is_empty() else AbsenceTracker.snapshot(world, territory_map(), "1",
		[], {}, false, AbsenceTracker.objectives(self))
	resume_report.solo(world, before, after, elapsed, finished)


func _advance_world(timestamp: int, audible := true) -> Dictionary:
	var population_before := world.population
	var earned_before: int = Commerce.ledger(world)["earned"]
	var battle_before := Strategy.battle(world).has("report")
	var report: Dictionary = goals.advance_daily(timestamp, _wall_timestamp())
	if audible:
		if world.population > population_before:
			audio.play_effect("habitant")
		_show_completed_gains(earned_before, battle_before)
	return report


## earned_before : écus des routes commerciales avant l’avance (Commerce.ledger) ; les retours de
## caravanes apparaissent comme un gain d’écus confirmé.
func _show_completed_gains(earned_before: int, had_battle_report: bool) -> void:
	var earned := int(Commerce.ledger(world)["earned"]) - earned_before
	if earned > 0:
		shell.queue_confirmed_gains({"ecus": earned})
	var battle_state := Strategy.battle(world)
	if not had_battle_report and battle_state.has("report"):
		shell.queue_confirmed_gains(battle_state.get("reward", {}))


func _show_order_gain(order: Array, result: Dictionary) -> void:
	if order.size() < 2 or order[0] not in ["goal_claim", "academy_quest"] or not result.get("ok", false):
		return
	var spec := {}
	var id := String(order[1])
	match order[0]:
		"goal_claim":
			spec = DailyGoals.CATALOG.get(id.rsplit("/", true, 1)[-1], {})
		"academy_quest":
			for quest: Dictionary in AcademyGoals.QUESTS:
				if quest["id"] == id:
					spec = quest
					break
	if not spec.is_empty():
		# L’accusé de l’Académie indique la prime versée, même si l’instantané contient aussi de la production.
		var line: String = String(result.get("message", "")).strip_edges().rsplit("\n", true, 1)[-1]
		var quantity := line.get_slice(" ", 0)
		if quantity.begins_with("+") and quantity.substr(1).is_valid_int():
			var credited := int(quantity)
			if credited > 0 and credited <= int(spec["amount"]):
				shell.queue_confirmed_gains({spec["good"]: credited}, true)


func _save() -> void:
	if _remote_play or demo_city:
		return
	# Enregistre le repère mural correspondant à la dernière seconde simulée.
	var real_elapsed := GameClock.seconds(_monotonic_msec() - _clock_started_msec, 1)
	var simulated_elapsed := floori(float(world.now - _simulation_anchor) / _clock_speed)
	_save_ok = store.save(world, _wall_anchor + mini(real_elapsed, simulated_elapsed))
	if _save_ok:
		_last_save_msec = _monotonic_msec()
	sync_notifications()


## Écrit user://notifications.json (prochaines échéances de la partie du joueur) pour le plugin iOS.
## Appelé à chaque enregistrement solo, à chaque état reçu de la vallée et au passage en arrière-plan.
func sync_notifications() -> bool:
	if demo_city or world == null or notification_settings == null or store == null:
		return false
	var wall := _wall_timestamp()
	var events: Array[Dictionary] = []
	if valley_only and not _remote_play:
		# Avant le premier état de la vallée, rien n’est annoncé (jamais d’échéance d’une partie locale).
		pass
	elif _remote_play:
		# Seule la cité de ce joueur (son siège) est annoncée, jamais celle de l’autre joueur de la vallée.
		if _valley_seat in [1, 2]:
			var received := floori(maxi(0, Time.get_ticks_msec() - _remote_snapshot_tick) / 1000.0)
			var cities: Dictionary = _remote_territory.get("cities", {})
			events = Notifications.deadlines(world, world.now + received, wall, 1,
				{"seat": _valley_seat, "routes": caravan.routes, "cities": cities, "atlas": _remote_territory},
				VALLEY_NOTIFICATION_HORIZON)
	else:
		events = Notifications.deadlines(world, _timestamp(), wall, _clock_speed)
	if notification_settings.enabled and not notification_settings.ask_permission and (_remote_play or not valley_only) \
			and Notifications.long_construction(world, 1 if _remote_play else _clock_speed):
		notification_settings.ask_permission = true
		notification_settings.save()
	var zone := int(Time.get_time_zone_from_system()["bias"])
	var doc := Notifications.document(Notifications.arrange(events, zone), notification_settings.enabled,
		notification_settings.ask_permission, wall)
	return Notifications.write(save_folder.path_join(Notifications.FILE), doc)


## Interrupteur « Notifications » des Réglages.
func set_notifications_enabled(enabled: bool) -> void:
	if notification_settings == null:
		return
	notification_settings.enabled = enabled
	notification_settings.save()
	sync_notifications()


func _open_diplomacy_notification() -> bool:
	var path := save_folder.path_join(Notifications.OPEN_FILE)
	if demo_city or not FileAccess.file_exists(path):
		return false
	var target := Notifications.read(path)
	DirAccess.remove_absolute(path)
	var nation: Variant = target.get("nation", "")
	var cell: Variant = target.get("cell", "")
	if not nation is String or not cell is String or nation.length() > 32 or cell.length() > 32:
		return false
	if nation.is_empty() and cell.is_empty():
		return false
	chronicle.report_view.close()
	resume_report.pending = false
	diplomacy.open(target)
	return true


func _load_solo_clock() -> void:
	var wall := _wall_timestamp()
	world = store.load_world(wall)
	_start_clock(world.now + store.offline_seconds(wall) * _clock_speed, wall)


func _start_clock(simulation_time: int, wall_time: int) -> void:
	_simulation_anchor = simulation_time
	_wall_anchor = wall_time
	_clock_started_msec = _monotonic_msec()
	_paused_at_msec = -1


func _resume_clock() -> void:
	if _paused_at_msec < 0:
		return
	@warning_ignore("integer_division")
	var paused_seconds := (_monotonic_msec() - _paused_at_msec) / 1000
	if paused_seconds > Store.MAX_OFFLINE_SECONDS:
		var real_elapsed := GameClock.seconds(_monotonic_msec() - _clock_started_msec, 1)
		var catch_up := (paused_seconds - Store.MAX_OFFLINE_SECONDS) * _clock_speed
		_start_clock(_timestamp() - catch_up, _wall_anchor + real_elapsed)
	_paused_at_msec = -1


func _timestamp() -> int:
	return _simulation_anchor + _clock_elapsed_seconds()


func _clock_elapsed_seconds() -> int:
	return GameClock.seconds(_monotonic_msec() - _clock_started_msec, _clock_speed)


func _monotonic_msec() -> int:
	return Time.get_ticks_msec()


func _wall_timestamp() -> int:
	return int(Time.get_unix_time_from_system())


func _start_valley_server() -> void:
	var port_text := OS.get_environment("PANDAGART_VALLEY_PORT")
	var port := Valley.PORT if port_text.is_empty() else port_text.to_int()
	if port < 1024 or port > 65535:
		printerr("Pandagart · le port de la vallée doit être compris entre 1024 et 65535.")
		get_tree().quit(1)
		return
	var folder := OS.get_environment("PANDAGART_VALLEY_DIR")
	var address := OS.get_environment("PANDAGART_VALLEY_BIND")
	var codes := PackedStringArray([OS.get_environment("PANDAGART_CITE_1"), OS.get_environment("PANDAGART_CITE_2")])
	# Noms des capitales d’une vallée neuve (LaunchAgent, d’après ~/.config/pandagart/deploiement.conf).
	_valley.capital_names = PackedStringArray([OS.get_environment("PANDAGART_CAPITALE_1"),
		OS.get_environment("PANDAGART_CAPITALE_2")])
	var error := _valley.serve("*" if address.is_empty() else address, port, "user://vallee" if folder.is_empty() else folder, codes)
	if error != OK:
		printerr("Pandagart · démarrage impossible. Vérifiez les deux codes distincts, le port et les sauvegardes. ", error_string(error))
		get_tree().quit(1)
		return
	print("Pandagart · vallée prête, port UDP ", port, " · deux cités")


## Moteur solo interne (tests) : quitte la vallée et reprend la partie locale. Aucun bouton ne le
## propose au joueur (un seul monde).
func _leave_valley() -> void:
	var cold := valley_screen.waiting_visible()
	_skip_away_presentations = false
	heroes.dismiss_presentations()
	tutorial.leave_valley()
	_valley.leave()
	_remote_audio_order.clear()
	_valley_reconnecting = false
	_remote_order_pending = false
	caravan.reset()
	trade.reset()
	_ally_summary.clear()
	_remote_territory.clear()
	campaigns.reset()
	map.selected_cell = ""
	_valley_seat = 1
	valley_screen.reset()
	if _remote_play:
		resume_report.leave_valley(save_folder)
		chronicle.report_view.close()
		_remote_play = false
		_load_solo_clock()
		Strategy.ensure(world)
		Territory.prepare(world, world.now)
		Territory.Map.use_map(territory_map())
		_latest_completion = ""
		_completion_until = 0
		_catch_up(_wall_anchor - store._resume_at)
		campaigns.sync_solo()
		_save()
		navigate("cité")
		tutorial.refresh()
		coach.sync_city()
		map.camera_state = Vector3.ZERO
		chronicle.present_pending_report()
	elif cold:
		navigate("cité")
		render(false)
		chronicle.present_pending_report()
	else:
		render(false)


func _valley_status_changed() -> void:
	if _built:
		valley_screen.note_connection_status()
		if not _remote_play and _valley.state != "connecting" and not valley_screen.waiting_visible():
			chronicle.present_pending_report()
		if _valley.state == "failed":
			_refused_at = Time.get_ticks_msec()
		if _valley.state != "connected":
			tutorial.clear_pending()
			settlement.finish_rename(false)
			_valley_reconnecting = _remote_play
			caravan.connection_lost()
			if _remote_order_pending:
				_remote_order_pending = false
				_feedback = interrupted_order_message(_order_check_location(_remote_audio_order))
				_remote_audio_order.clear()
				campaigns.order_pending = false
				_order_failed = true
			render(true)
		else:
			shell.update_status()


func interrupted_order_message(location: String) -> String:
	return INTERRUPTED_ORDER_PREFIX + " Attendez le retour de l'état En ligne, puis vérifiez %s avant de refaire l'action." % location


func _order_check_location(order: Array) -> String:
	match order.front() if not order.is_empty() else "":
		"territoire": return "la fiche du territoire concerné"
		"guerre", "start_battle", "battle_reinforce": return "les expéditions"
		"commerce": return "les routes commerciales"
	return "l’activité de votre cité"


func _wrap_interrupted_feedback(label: Label) -> void:
	if label.text.begins_with(INTERRUPTED_ORDER_PREFIX):
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		label.tooltip_text = ""


func _receive_valley(response: Dictionary) -> void:
	var data: Dictionary = _valley.snapshot
	var result: Dictionary = response["order"]
	var caravan_result := caravan.matches_reply(result)
	var first := not _remote_play
	if first and _valley.requested_seat() in [1, 2]:
		_valley_seat = _valley.requested_seat()
	var routes: Array = data.get("caravans", [])
	var wars: Dictionary = data.get("wars", {})
	var viewing_territory: bool = view in ["territoires", "chronique", "diplomatie"] or (view == "cité" and city.inspecting
		and (world.lots.get(city.selected_site) == Commerce.MARKET_BUILDING
			or (city.selected_site == "academie" and city.academy_mode == "recherche")))
	var redraw := first or _valley_reconnecting or not result.is_empty() or (valley_screen.opened and _ally_summary != _valley.neighbor)
	redraw = redraw or (valley_screen.opened and caravan.routes != routes)
	redraw = redraw or (viewing_territory and map.territory_changed(_valley.territory_map))
	if view == "diplomatie":
		redraw = (redraw or _remote_territory.get("diplomacy") != _valley.territory_map.get("diplomacy")
			or floorf(float(world.resources["ecus"])) != floorf(float(data.get("resources", {}).get("ecus", 0))))
	for key in ["levels", "lots", "lot_levels", "jobs", "rivals", "chronicle"]:
		redraw = redraw or world.get(key) != data.get(key)
	if city.workshop_open():
		redraw = redraw or world.acquired_technologies() != data.get("acquired_technologies", []) \
			or world.research_in_progress() != data.get("research", {}) or world.forged_items() != data.get("forged_items", [])
	if settlement.is_open():
		redraw = redraw or world.worker_assignments() != data.get("worker_assignments")
	var previous_strategy := world.strategy_data.duplicate()
	previous_strategy.erase("battle")
	var incoming: Variant = data.get("strategy")
	var incoming_strategy: Dictionary = incoming.duplicate() if incoming is Dictionary else {}
	var incoming_battle: Variant = incoming_strategy.get("battle", {})
	incoming_strategy.erase("battle")
	var previous_battle := Strategy.battle(world)
	if not incoming_battle is Dictionary:
		incoming_battle = {}
	redraw = redraw or previous_strategy != incoming_strategy or previous_battle.is_empty() != incoming_battle.is_empty() \
		or previous_battle.has("report") != incoming_battle.has("report")
	var target := World.new(_timestamp()) if first else world
	var population_before := target.population
	var previous_chronicle := world.chronicle.duplicate()
	var previous_letters := Diplomacy.letters(world)
	var previous_earned: int = Commerce.ledger(world)["earned"]
	var reconnecting := _valley_reconnecting
	if not target.restore(data):
		_valley.fail("La vallée a envoyé une sauvegarde illisible.")
		return
	var reset_city := tutorial.receive_city_reset(target)
	_ally_summary = _valley.neighbor.duplicate()
	# Keep the last received map visible if the transport clears its snapshot on disconnect.
	_remote_territory = _valley.territory_map.duplicate()
	var wars_changed := campaigns.receive_wars(wars)
	wars_changed = campaigns.sync_attrition() or wars_changed
	if reconnecting and not first:
		goals.watch_rewards(true)
	redraw = redraw or (wars_changed and campaigns.is_viewing())
	target.bind_deposit_map(_remote_territory, str(_valley_seat))
	Strategy.ensure(target)
	caravan.receive_routes(routes)
	_remote_snapshot_tick = Time.get_ticks_msec()
	if _feedback == Valley.OFFLINE_ORDER:
		_feedback = ""
		_order_failed = false
	_valley_reconnecting = false
	_offline_since = -1
	_refused_at = -1
	valley_screen.close_waiting()
	if first or reset_city:
		_save()
		chronicle.report_view.close()
		_remote_play = true
		valley_screen.opened = false
		map.selected_cell = ""
		trade.reset()
		world = target
		if is_instance_valid(city.stage):
			city.stage.climate.remember_city(save_folder, target.founded_at)
		var report: Dictionary = response["report"]
		if not _entry_finished.is_empty():
			report = report.duplicate()
			report["finished"] = _entry_finished + report["finished"]
			_entry_finished.clear()
		_update_valley_absence(routes, wars, report)
		_latest_completion = ""
		_completion_until = 0
		_note_bot_messages(response["report"]["finished"])
		var already_in_city := view == "cité"
		navigate("cité")
		if already_in_city:
			# La cité était déjà à l’écran : elle se redessine sur l’instantané accepté (parcelles,
			# chantiers, niveaux et accès), sans attendre le prochain ordre.
			render(false)
			city.stage.reset_camera()
		tutorial.refresh()
		map.camera_state = Vector3.ZERO
	else:
		_update_valley_absence(routes, wars, response["report"])
		if _skip_away_presentations:
			# Le premier instantané du retour peut inclure des déblocages survenus pendant l’absence.
			_skip_away_presentations = false
			heroes.watch_arrivals(false)
		if not reconnecting:
			_show_completed_gains(previous_earned, previous_battle.has("report"))
			_show_order_gain(_remote_audio_order, result)
			for entry: Dictionary in world.chronicle:
				var delivery: Dictionary = entry.get("delivery", {})
				if not delivery.is_empty() and not delivery.get("bourg", false) \
						and int(delivery["to_seat"]) == _valley_seat and entry not in previous_chronicle:
					shell.queue_confirmed_gains(delivery["delivered"])
		caravan.note_arrivals(previous_chronicle)
		if target.population > population_before:
			audio.play_effect("habitant")
		if not caravan_result:
			coach.accept_result(tutorial.pending, result)
		tutorial.receive_reply(result, caravan_result)
		_note_completion(response["report"])
		_note_new_bot_messages(previous_letters)
		var followed_caravan := caravan_result and caravan.finish_order(result)
		var followed_war := false
		if campaigns.order_pending and not caravan_result and not result.is_empty():
			followed_war = campaigns.finish_order(result)
		elif not caravan_result and not result.is_empty():
			_order_failed = not result.get("ok", false)
			_feedback = result.get("message", "Cet ordre n’est plus disponible." if _order_failed else _remote_feedback)
			settlement.finish_rename(not _order_failed)
		if not caravan_result and not result.is_empty():
			audio.order_result(_remote_audio_order, result)
			_remote_audio_order.clear()
			_remote_order_pending = false
		if redraw or resume_report.pending:
			render(not followed_caravan and not followed_war)
		else:
			shell.refresh_live(true)
	if not _open_diplomacy_notification():
		chronicle.present_pending_report()
	sync_notifications()


func _update_valley_absence(routes: Array, wars: Dictionary, report: Dictionary) -> void:
	var state := AbsenceTracker.snapshot(world, _remote_territory, territory_seat(), routes, wars, true,
		AbsenceTracker.objectives(self))
	resume_report.valley(save_folder, AbsenceTracker.valley_key(_valley._profile), state, _wall_timestamp(), report["finished"])


func _resize() -> void:
	_update_safe_area()
	render(true)


func _update_safe_area() -> void:
	var insets := SafeArea.viewport_margins(get_viewport(), simulated_safe_area)
	var changed := safe_insets != insets
	safe_insets = insets
	shell.fit_safe_area()
	if not changed:
		return
	settlement.fit_safe_area()
	valley_screen.fit_safe_area()
	heroes.fit_safe_area()
	quests.fit_safe_area()
	tutorial.fit_safe_area()
	SafeArea.apply(chronicle.report_view, insets)
	if is_instance_valid(settings):
		settings.fit_safe_area()
	if is_instance_valid(city.stage):
		city.stage.safe_insets = insets
	if is_instance_valid(city.photo):
		city.photo.fit_safe_area(insets)
	if is_instance_valid(map.atlas):
		map.atlas.safe_insets = insets


func navigate(next: String) -> void:
	if not shell.TABS.has(next):
		return
	if next == "diplomatie" and coach.counter_held("diplomatie"):
		return
	if is_instance_valid(city.photo):
		city.photo.close()
	if next == view:
		if shell.close_reserve():
			return
		if next in ["cité", "territoires"] or campaigns.opened or not _resource_open.is_empty():
			dismiss_details()
		return
	shell.close_reserve()
	_hero_counter_focus = false
	heroes.close_hero_gallery()
	campaigns.clear_view()
	shell.begin_tab_change()
	view = next
	if next != "territoires":
		trade.reset()
	caravan.opened = false
	city.inspecting = false
	_resource_open = ""
	_feedback = ""
	render(false)


func dismiss_details() -> void:
	if shell.close_reserve():
		return
	if not _resource_open.is_empty():
		if _resource_open == "population":
			_feedback = ""
		_resource_open = ""
		render(false)
	elif campaigns.dismiss():
		_feedback = ""
		render(false)
	elif view == "territoires":
		if trade.opened:
			trade.close()
			return
		if caravan.opened:
			caravan.opened = false
			render(false)
			return
		map.selected_cell = ""
		valley_screen.opened = false
		_feedback = ""
		render(false)
	elif view != "cité":
		navigate("cité")
	elif city.workshop_open():
		city.select_site("academie", "bâtiment")
	elif city.inspecting:
		city.inspecting = false
		render(false)


func _select_resource(id: String) -> void:
	if id == "héros":
		shell.close_reserve()
		_hero_counter_focus = true
		heroes._open_hero_gallery(false)
		return
	if id != "population":
		shell.select_reserve(id)
		return
	shell.close_reserve()
	if _resource_open != id:
		shell.remember_sheet_caller(shell._counter_buttons[id], false)
	_feedback = ""
	_resource_open = "" if _resource_open == id else id
	render(false)


func render(keep_scroll: bool) -> void:
	var had_sheet := shell.sheet.visible
	var old_scroll := shell.scroll.scroll_vertical if keep_scroll else 0
	var former_focus := get_viewport().gui_get_focus_owner()
	var focus_name := &""
	if keep_scroll and shell.options != null and former_focus != null and shell.options.is_ancestor_of(former_focus):
		if not String(former_focus.name).begins_with("@"):
			focus_name = former_focus.name
	live_updates.clear()
	caravan.clear_countdowns()
	shell.update_stage()

	var composing := view == "territoires" and caravan.opened and _resource_open.is_empty()
	var composing_war := not campaigns.order_action.is_empty() and _resource_open.is_empty()
	var workshop := city.workshop_open()
	var paper := _resource_open.is_empty() or _resource_open == "population"
	var back := _resource_open.is_empty() and (composing_war or campaigns.opened or workshop
		or population.can_return_from_deposit())
	var settlement_id := ""
	if view == "territoires" and not composing and not composing_war and not map.cell_only and not valley_screen.opened \
			and not trade.opened and _resource_open.is_empty():
		if territory_map()["cities"].has(map.selected_cell):
			settlement_id = map.selected_cell
	settlement.present(settlement_id, keep_scroll)
	settlement.place_war_notice(campaigns.notice, caravan.arrival_notice)
	shell.frame.visible = settlement_id.is_empty()
	caravan.footer.visible = composing
	var wanted := (not _resource_open.is_empty() or (view == "cité" and city.inspecting)
		or (view == "territoires" and settlement_id.is_empty() and (composing or composing_war or valley_screen.opened
			or trade.opened or not map.selected_cell.is_empty()))
		or view in ["expéditions", "chronique", "diplomatie"])
	var destination := shell.detail_key() if wanted else ""
	var changed_destination := destination != shell.sheet_context
	if wanted:
		shell.prepare_sheet(paper, back, composing or composing_war)
	if changed_destination:
		shell.reset_drawer()
	if wanted and not had_sheet and not keep_scroll:
		shell.remember_sheet_caller(former_focus, false)
	shell.sheet.present(wanted)
	if shell.sheet.visible:
		if shell.options != null:
			shell.scroll.remove_child(shell.options)
			shell.options.queue_free()
		shell.options = Ui.stack(8 if paper else 7)
		shell.options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		shell.scroll.add_child(shell.options)
		if _resource_open == "population":
			population.refresh()
		elif composing_war:
			campaigns.show_army_composition()
		else:
			match view:
				"cité": city.refresh()
				"territoires": map.refresh()
				"expéditions": expedition.refresh()
				"chronique": chronicle.refresh()
				"diplomatie": diplomacy.refresh()
		if _feedback.begins_with(INTERRUPTED_ORDER_PREFIX):
			for label: Label in shell.options.find_children("*", "Label", true, false):
				_wrap_interrupted_feedback(label)
			live_updates.append(_wrap_interrupted_feedback.bind(shell._sheet_feedback))
		var room := 280.0 if view == "cité" else (540.0 if view == "chronique" else 460.0)
		var battle_sheet := view == "expéditions" and _resource_open.is_empty() and not campaigns.opened and battle.has_battle()
		if battle_sheet or composing_war or campaigns.opened or workshop:
			room = 520.0
		if paper:
			room = 640.0 if battle_sheet else 590.0
			if view == "cité" and not composing_war and _resource_open.is_empty():
				room = city.sheet_height()
		shell.sheet_ceiling = room
		shell.options.minimum_size_changed.connect(shell.queue_sheet_fit)
		var restore_scroll := 0 if changed_destination else old_scroll
		shell.queue_sheet_fit(population.take_scroll(restore_scroll) if _resource_open == "population" else restore_scroll)
		if not focus_name.is_empty():
			var focus := shell.options.find_child(String(focus_name), true, false) as Control
			if focus != null:
				_restore_fiche_focus.call_deferred(weakref(focus))
		if had_sheet and changed_destination:
			shell.reveal_destination()
	shell.sheet_context = destination
	shell.sync_navigation()
	heroes.refresh_hero_gallery()
	heroes.watch_arrivals()
	# Quêtes scénarisées : l’écran de récit s’ouvre à chaque nouvelle étape (story_quests.gd).
	quests.watch()
	goals.watch_rewards()
	if _hero_counter_focus and not is_instance_valid(heroes._hero_gallery):
		_hero_counter_focus = false
		shell._counter_buttons["héros"].grab_focus()
	_sync_audio(settlement_id)
	shell.refresh_live()
	tutorial.refresh()
	coach.sync_city()
	if had_sheet and not wanted:
		shell.restore_sheet_caller()


func _restore_fiche_focus(previous: WeakRef) -> void:
	var control := previous.get_ref() as Control
	if control != null and control.is_visible_in_tree():
		control.grab_focus()


func _sync_audio(settlement_id: String) -> void:
	var detail := shell.detail_key() if shell.sheet.visible else settlement_id
	audio.sheet_changed(_audio_detail, detail)
	_audio_detail = detail
	match view:
		"territoires":
			if valley_screen.opened or caravan.opened:
				audio.set_scene("vallee", "oiseaux")
			else:
				audio.set_scene("carte", "vent")
		"expéditions":
			var war: Dictionary = campaigns.wars.get(campaigns.selected_campaign, {})
			if campaigns.opened and not war.is_empty():
				var verdict := audio.siege_verdict(war)
				if not verdict.is_empty():
					audio.set_scene(verdict)
				elif war.get("status") == "besieging" or campaigns.siege_battle_open:
					audio.set_scene("siege", "vent")
				else:
					audio.set_scene("carte", "vent")
			elif not campaigns.opened and battle.has_battle():
				var encounter := Strategy.battle(world)
				if encounter.has("report"):
					var winner: String = encounter["report"]["winner"]
					audio.set_scene({"attacker": "victoire", "defender": "defaite"}.get(winner, "carte"))
				else:
					audio.set_scene("bataille")
			else:
				audio.set_scene("carte", "vent")
		"cité":
			if city.inspecting and city.selected_site == "academie" and _resource_open.is_empty():
				var theme_id := "recherche" if city.academy_mode in ["technologies", "recherche"] else "academie"
				audio.set_scene(theme_id, "feu" if city.academy_mode == "forge" else "")
			else:
				audio.set_scene("cite", "ville")
		_:
			audio.set_scene("cite", "ville")


func _exit_tree() -> void:
	if _built:
		if _remote_play:
			resume_report.flush_valley(save_folder)
		OS.low_processor_usage_mode = _initial_low_power
		OS.low_processor_usage_mode_sleep_usec = _initial_idle_sleep
		if _background:
			RenderingServer.render_loop_enabled = _render_loop_was_enabled
	if _built:
		DisplaySettings.release()
	if _built and is_instance_valid(audio):
		audio.end_session()


func territory_map() -> Dictionary:
	return _remote_territory if _remote_play else Territory.map_state(world)


func territory_seat() -> String:
	return str(_valley_seat) if _remote_play else "1"


func capital_name() -> String:
	var atlas := territory_map()
	return atlas["cities"][atlas["seats"][territory_seat()]["capital"]]["name"]


func guided_order(order: Array) -> bool:
	if world.building_level("academie") > 2:
		return false
	if coach.active():
		return coach.shortens_order(order)
	return order.slice(0, 2) == ["train_unit", "garde"] and tutorial.step_id() in ["recruit", "battle"]


func submit_order(order: Array, feedback := "") -> void:
	_order_failed = false
	var territorial_order: bool = order[0] == "territoire"
	var rename: bool = territorial_order and order[1] == "rename"
	var war_order: bool = order[0] == "guerre"
	if war_order and campaigns.order_pending:
		return
	if _remote_play or valley_only or valley_screen.waiting_visible() or _valley.state in ["connecting", "retrying", "paused"]:
		if _valley.send_order(order[0], order.slice(1), "", guided_order(order)):
			tutorial.pending = order.duplicate(true)
			_remote_order_pending = true
			_remote_audio_order = order.duplicate()
			campaigns.order_pending = war_order
			if rename:
				settlement.wait_for_rename()
			_remote_feedback = feedback
			_feedback = "Ordre envoyé à la vallée…"
		else:
			_order_failed = true
			if _valley.state != "connected":
				if not _feedback.begins_with(INTERRUPTED_ORDER_PREFIX):
					_feedback = _valley.message if _valley.state == "failed" else Valley.OFFLINE_ORDER
			elif _valley.busy:
				_feedback = "Un autre ordre est en cours."
			else:
				_feedback = "L’ordre n’a pas pu être envoyé. Réessayez."
		render(true)
		return
	var report := _advance_world(_timestamp())
	_note_completion(report)
	var previous := Diplomacy.letters(world) if order[0] in ["guerre", "subside"] else []
	var result := Territory.perform(world, order.slice(1)) if territorial_order else Actions.perform(world, order[0], order.slice(1), guided_order(order))
	if order[0] in ["guerre", "subside"]:
		_note_new_bot_messages(previous)
	_show_order_gain(order, result)
	audio.order_result(order, result)
	var followed_war := false
	if war_order:
		campaigns.sync_solo()
		followed_war = campaigns.finish_order(result)
	_order_failed = not result.get("ok", false)
	tutorial.accept_result(order, result)
	coach.accept_result(order, result)
	if rename:
		if not _order_failed:
			world.record("territoire", "Ville renommée", result["message"])
		settlement.wait_for_rename()
		settlement.finish_rename(not _order_failed)
	var pending_territory: bool = territorial_order and not _order_failed and order[1] not in ["specialty", "rename"]
	_feedback = "" if pending_territory else result.get("message", feedback if result.get("ok", false) else "")
	if result.get("ok", false) or not report["finished"].is_empty() or not report["rivals"].is_empty():
		_save()
	render(not followed_war)
