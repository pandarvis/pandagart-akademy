extends "res://scripts/screens/screen.gd"

const Strategy = preload("res://scripts/strategy.gd")
const Map = preload("res://scripts/territory_map.gd")
const ArmyStats = preload("res://scripts/army_stats.gd")
const March = preload("res://scripts/war_march.gd")
const WarMap = preload("res://scripts/war_map.gd")
const WAR_PHASES := {"invited": "Invitation en attente", "marching": "En marche",
	"waiting": "Attend l’autre armée", "arrived": "Arrivée", "besieging": "Siège en cours",
	"retreating": "En retour", "finished": "Terminée", "joined": "Au combat",
	"blocked": "Marche bloquée", "rejected": "Renfort refusé", "recalled": "Rappelée"}
const WAR_OUTCOMES := {"victory": "Victoire de l’attaque", "rout": "La défense a repoussé l’attaque",
	"draw": "Siège sans vainqueur", "expired": "Invitation expirée", "recalled": "Armée rappelée",
	"arrived": "Armée arrivée"}
const Format = preload("res://scripts/ui_format.gd")


var wars: Dictionary = {}
var opened := false
var selected_campaign := ""
var siege_battle_open := false
var order_action := ""
var order_target := ""
var _war_units: Dictionary = {}
var order_pending := false
var notice: VBoxContainer
var _war_raid: HBoxContainer
var _war_raid_text: Label
var _war_raid_link: Button
var _war_invitation: HBoxContainer
var _war_invitation_text: Label
var _war_invitation_link: Button


func sync_solo() -> bool:
	return receive_wars(Territory.state(game_world)["wars"])


func receive_wars(snapshot: Dictionary) -> bool:
	var current := snapshot.duplicate(true)
	# Elapsed combat time is not displayed. Keep the controls stable between strikes.
	for campaign: Dictionary in current.values():
		if campaign.has("battle"):
			campaign["battle"].erase("duration_seconds")
	if wars == current:
		return false
	context.audio.siege_changes(wars, current)
	wars = current
	return true


func is_viewing() -> bool:
	return opened or (context.view == "territoires" and not context.map.selected_cell.is_empty())


func clear_view() -> void:
	order_action = ""
	_war_units.clear()
	opened = false
	selected_campaign = ""
	siege_battle_open = false


func add_link() -> void:
	var button := Ui.button("Campagnes", false, "territoires")
	button.pressed.connect(_open_campaigns.bind(""))
	context.shell.options.add_child(button)


func _open_campaigns(id: String) -> void:
	_enter_campaigns(id)
	context._feedback = ""
	context.render(false)


func _enter_campaigns(id: String) -> void:
	context.heroes.close_hero_gallery()
	clear_view()
	context.view = "expéditions"
	opened = true
	selected_campaign = id
	context._resource_open = ""
	context.caravan.opened = false
	context.city.inspecting = false


func _open_siege_battle() -> void:
	siege_battle_open = true
	context._feedback = ""
	context.render(false)


func _show_war_on_map(cell: String) -> void:
	context.map.selected_cell = ""
	context.valley_screen.opened = false
	context.navigate("territoires")
	context.map.atlas.focus_cell(cell)


func _compose_war(action: String, reference: String) -> void:
	if order_pending:
		return
	order_action = action
	order_target = reference
	_war_units.clear()
	context._feedback = ""
	context.render(false)


func finish_order(result: Dictionary) -> bool:
	order_pending = false
	context._order_failed = not result.get("ok", false)
	context._feedback = result.get("message", "Cet ordre n’est plus disponible.")
	if not context._order_failed and is_viewing():
		_enter_campaigns(result["war_id"])
		return true
	return false


func _war_now() -> int:
	if not context._remote_play:
		return game_world.now
	return game_world.now + floori((Time.get_ticks_msec() - context._remote_snapshot_tick) / 1000.0)


func mount_notices(parent: VBoxContainer) -> void:
	notice = Ui.stack(5)
	parent.add_child(notice)
	_war_raid = _war_notice_row(Ui.ALERT)
	_war_raid_text = _war_raid.get_child(0)
	_war_raid_link = _war_raid.get_child(1)
	_war_invitation = _war_notice_row(Ui.GOLD)
	_war_invitation_text = _war_invitation.get_child(0)
	_war_invitation_link = _war_invitation.get_child(1)
	_war_raid_link.pressed.connect(func() -> void: _open_campaigns(_war_raid_link.get_meta("campaign", "")))
	_war_invitation_link.pressed.connect(func() -> void: _open_campaigns(_war_invitation_link.get_meta("campaign", "")))


func _war_notice_row(tint: Color) -> HBoxContainer:
	var panel := Ui.panel(Ui.box(Ui.HUD, tint.darkened(0.35), 11, 9, 5))
	notice.add_child(panel)
	var row := Ui.row(8)
	panel.add_child(row)
	var words := Ui.label("", 14, Ui.TEXT, false, true)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(words)
	row.add_child(Ui.button("Voir"))
	return row


func update_notices() -> void:
	var raid_id := ""
	var raid_at := 0
	var invitation_id := ""
	for id: String in wars:
		var war: Dictionary = wars[id]
		if can_join(war) and invitation_id.is_empty():
			invitation_id = id
		var arrival := incoming_raid_at(war)
		if arrival > 0 and (raid_id.is_empty() or arrival < raid_at):
			raid_id = id
			raid_at = arrival
	context.audio.raid_notice(raid_id)
	_war_raid.get_parent().visible = not raid_id.is_empty() and selected_campaign != raid_id
	if _war_raid.get_parent().visible:
		var target := war_place(wars[raid_id]["target"])
		_war_raid_text.text = "Une armée bot marche vers %s.\nArrivée %s · Préparez des renforts." % [target, war_date(raid_at)]
		_war_raid_link.set_meta("campaign", raid_id)
		_war_raid_link.accessibility_name = "Voir la marche du bot"
	_war_invitation.get_parent().visible = not invitation_id.is_empty() and selected_campaign != invitation_id
	if _war_invitation.get_parent().visible:
		var target := war_place(wars[invitation_id]["target"])
		_war_invitation_text.text = "Invitation de l’alliée · %s" % target
		_war_invitation_link.set_meta("campaign", invitation_id)
		_war_invitation_link.accessibility_name = "Voir l’invitation de l’alliée"
	notice.visible = _war_raid.get_parent().visible or _war_invitation.get_parent().visible


func add_war_actions(parent: Container, tile: String) -> void:
	var atlas: Dictionary = context.territory_map()
	var active := false
	for id: String in wars:
		var war: Dictionary = wars[id]
		if war["target"] != tile or war["status"] in ["finished", "retreating"]:
			continue
		active = true
		var label := "Voir le siège" if war["status"] == "besieging" else "Suivre la campagne"
		action_button(parent, label, _open_campaigns.bind(id))
		add_siege_actions(parent, id, war)
	if not active and not atlas["tiles"].has(tile) and (tile in Map.RAID_SITES
			or atlas["kingdoms"].has(tile) or atlas.get("bot_tiles", {}).has(tile)):
		action_button(parent, "Envoyer une armée", _compose_war.bind("envoyer", tile), true)


func show_army_composition() -> void:
	var action: String = order_action
	var reference: String = order_target
	var war: Dictionary = wars.get(reference, {})
	var target: String = reference if action == "envoyer" else war.get("target", "")
	var parent: VBoxContainer = context.shell.options
	var title := {"envoyer": "Envoyer une armée", "rejoindre": "Rejoindre l’expédition",
		"renfort": "Envoyer des renforts"}
	context.shell.heading(title[action], war_place(target))
	var hero := Strategy.selected_hero(game_world)
	var hero_blocked := false
	if action != "renfort":
		context.heroes.add_hero_choice(parent, "Galerie des héros", true)
		hero_blocked = hero.is_empty() or Strategy.hero_in_war(game_world, hero) or Strategy.battle_active(game_world)
		if hero_blocked:
			parent.add_child(Ui.label("Choisissez un héros formé et disponible.", 14, Ui.ALERT, false, true))
	parent.add_child(Ui.rule())
	parent.add_child(Ui.label("Unités disponibles", 20, Ui.TEXT, true))
	var available := Strategy.army(game_world)
	var units: Dictionary = _war_units
	var refresh_rows: Array[Callable] = []
	var seconds := _estimate_march(target, action, war)
	var estimate := "Estimation de marche · %s" % Format.duration(seconds)
	if seconds == 0:
		estimate = "Arrivée immédiate"
	elif seconds < 0:
		estimate = "Aucun trajet terrestre autorisé."
	var submit := Ui.button("Envoyer" if action == "envoyer" else title[action], true)
	var invite: Button
	if action == "envoyer" and context._remote_play:
		invite = Ui.button("Proposer une expédition commune")
	var refresh_submit := func() -> void:
		var blocked: bool = order_pending or units.is_empty() or hero_blocked or seconds < 0 \
			or (context._remote_play and session.state != "connected")
		blocked = blocked or (action == "rejoindre" and not can_join(war)) \
			or (action == "renfort" and not _can_reinforce(war))
		submit.disabled = blocked
		if invite != null:
			invite.disabled = blocked
	for id: String in available:
		var maximum := mini(int(available[id]), ArmyStats.MAX_UNIT_COUNT)
		if maximum <= 0:
			units.erase(id)
			continue
		refresh_rows.append(_army_unit(parent, id, maximum, units, refresh_submit))
	if refresh_rows.is_empty():
		parent.add_child(Ui.label("Aucune unité en réserve.", 14, Ui.MUTED))
	parent.add_child(Ui.label(estimate, 14, Ui.ALERT if seconds < 0 else Ui.GOLD, false, true))
	parent.add_child(submit)
	submit.pressed.connect(func() -> void:
		if not submit.disabled:
			context.submit_order(["guerre", action, reference, units.duplicate()]))
	if invite != null:
		parent.add_child(invite)
		invite.pressed.connect(func() -> void:
			if not invite.disabled:
				context.submit_order(["guerre", "inviter", reference, units.duplicate()]))
	for refresh in refresh_rows:
		refresh.call(0)
	refresh_submit.call()
	context.live_updates.append(refresh_submit)


func _army_unit(parent: Container, id: String, maximum: int, units: Dictionary, update: Callable) -> Callable:
	var row := Ui.row(5)
	row.name = "Armee_" + id
	parent.add_child(row)
	var title := Ui.label(Strategy.UNITS[id]["name"], 15, Ui.TEXT, false, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(title)
	var less := Ui.button("−")
	less.accessibility_name = "Retirer une unité · " + title.text
	row.add_child(less)
	var count := Ui.label("", 14, Ui.GOLD)
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(count)
	var more := Ui.button("+")
	more.accessibility_name = "Ajouter une unité · " + title.text
	row.add_child(more)
	var change := func(step: int) -> void:
		if order_pending and step != 0:
			return
		var amount := clampi(int(units.get(id, 0)) + step, 0, maximum)
		if amount > 0:
			units[id] = amount
		else:
			units.erase(id)
		count.text = "%s / %s" % [amount, maximum]
		less.disabled = order_pending or amount == 0
		more.disabled = order_pending or amount == maximum
		update.call()
	less.pressed.connect(change.bind(-1))
	more.pressed.connect(change.bind(1))
	return change


func _estimate_march(target: String, action: String, war: Dictionary) -> int:
	if not Map.valid(target):
		return -1
	var atlas: Dictionary = context.territory_map()
	var seat: String = context.territory_seat()
	var tiles := WarMap._battlefield(atlas, target)
	var endpoints: Array = [target]
	if action == "renfort" and war.get("defender") != seat:
		endpoints = March.neighbors(target)
	var fastest := -1
	for endpoint: String in endpoints:
		var trip := WarMap._trip(tiles, atlas, atlas["seats"][seat]["capital"], endpoint,
			{"owner": seat}, 0, action != "renfort")
		if not trip.is_empty() and (fastest < 0 or WarMap._arrival(trip) < fastest):
			fastest = WarMap._arrival(trip)
	if action == "rejoindre" and fastest >= 0:
		var lead: String = war["lead"]
		var trip := WarMap._trip(tiles, atlas, atlas["seats"][lead]["capital"], target, {"owner": lead}, 0)
		return -1 if trip.is_empty() else maxi(fastest, WarMap._arrival(trip))
	return fastest


func refresh() -> void:
	var id := selected_campaign
	var battle_open := siege_battle_open
	var parent: VBoxContainer = context.shell.options
	var wars: Dictionary = wars
	if not id.is_empty() and wars.has(id):
		var war: Dictionary = wars[id]
		if battle_open and not war.get("battle", {}).is_empty():
			context.battle.show_siege(id, war)
		else:
			_show_campaign(id, war)
		return
	context.shell.heading("Campagnes", "")
	if not id.is_empty():
		parent.add_child(Ui.label("Cette campagne n’est plus disponible.", 14, Ui.MUTED, false, true))
	if wars.is_empty():
		parent.add_child(Ui.label("Aucune campagne en cours ou récente.", 15, Ui.MUTED, false, true))
		return
	var active: Array[String] = []
	var recent: Array[String] = []
	for key: String in wars:
		if wars[key]["status"] == "finished":
			recent.append(key)
		else:
			active.append(key)
	active.sort_custom(func(a: String, b: String) -> bool:
		var first := _campaign_deadline(wars[a])
		var second := _campaign_deadline(wars[b])
		return first < second if first != second else a < b)
	recent.sort_custom(func(a: String, b: String) -> bool: return int(wars[a]["finished_at"]) > int(wars[b]["finished_at"]))
	for group in [[active, "En cours"], [recent, "Récentes"]]:
		if group[0].is_empty():
			continue
		parent.add_child(Ui.label(group[1], 21, Ui.TEXT, true))
		for key: String in group[0]:
			var war: Dictionary = wars[key]
			var card := Ui.panel(Ui.box(Ui.PANEL, Ui.LINE, 10, 10, 7))
			parent.add_child(card)
			var content := Ui.stack(5)
			card.add_child(content)
			content.add_child(Ui.label(war_place(war["target"]), 23, Ui.TEXT, true, true))
			show_status(content, war)
			if can_join(war):
				_add_invitation(content, key, war)
			action_button(content, "Voir la campagne", _open_campaigns.bind(key))


func _show_campaign(id: String, war: Dictionary) -> void:
	var parent: VBoxContainer = context.shell.options
	var target: String = war["target"]
	context.shell.heading(war_place(target), "Siège" if war["status"] == "besieging" else "Campagne")
	show_status(parent, war)
	parent.add_child(Ui.label("%s attaque · %s défend" % [war_camp(war["lead"]), war_camp(war.get("defender", target))],
		14, Ui.MUTED, false, true))
	if can_join(war):
		_add_invitation(parent, id, war)
	if incoming_raid_at(war) > 0:
		var advice := "Préparez vos troupes. Dès le siège, vous pourrez renforcer ou évacuer la case."
		if context._remote_play:
			advice += " Votre alliée peut aussi envoyer des renforts."
		parent.add_child(Ui.label(advice, 14, Ui.ALERT, false, true))
	if not war.get("battle", {}).is_empty():
		action_button(parent, "Ouvrir la bataille du siège", _open_siege_battle, true)
	add_siege_actions(parent, id, war)
	var map_cell := target
	for trip: Dictionary in war.get("marches", []):
		if trip["status"] == "marching":
			map_cell = trip["position"]
			break
	action_button(parent, "Voir sur la carte", _show_war_on_map.bind(map_cell))
	show_war_trips(parent, "Marches", war.get("marches", []))
	show_war_trips(parent, "Renforts", war.get("reinforcements", []))
	show_war_trips(parent, "Retours", war.get("returns", []))
	var zone: Dictionary = war.get("zone", {})
	if not zone.get("tiles", []).is_empty():
		var percent := roundi(float(zone["production_multiplier"]) * 100.0)
		parent.add_child(Ui.label("Guerre de zone · %s cases voisines à %s %% de production" % [zone["tiles"].size(), percent],
			14, Ui.ALERT, false, true))
	var evacuation: Dictionary = war.get("evacuation", {})
	if not evacuation.is_empty():
		parent.add_child(Ui.label("Case évacuée", 20, Ui.TEXT, true))
		parent.add_child(Ui.label(_evacuation_summary(evacuation), 14, Ui.MUTED, false, true))
	var outcome: String = war.get("result", {}).get("outcome", "")
	if not outcome.is_empty():
		parent.add_child(Ui.label(WAR_OUTCOMES.get(outcome, "Campagne terminée"), 20, Ui.GOLD, true, true))
		var transfer: Dictionary = war["result"].get("ownership_change", {})
		if not transfer.is_empty():
			parent.add_child(Ui.label("Case rattachée à %s" % war_place(transfer["to_city"]), 14, Ui.MUTED, false, true))
	context.battle.show_siege_casualties(parent, war.get("battle", {}))


func show_status(parent: Container, war: Dictionary) -> void:
	var status: String = war["status"]
	parent.add_child(Ui.label(WAR_PHASES.get(status, "Campagne"), 15, Ui.GOLD))
	var due := _campaign_deadline(war)
	if due <= 0 or status == "invited":
		if status == "invited" and not can_join(war) and due > 0:
			war_pair(parent, "Expire le", war_date(due))
		return
	var captions := {"marching": "Arrivée prévue", "arrived": "Arrivée prévue",
		"retreating": "Retour prévu", "besieging": "Fin au plus tard", "finished": "Terminée le"}
	war_pair(parent, captions.get(status, "Échéance"), war_date(due))


func _campaign_deadline(war: Dictionary) -> int:
	match war["status"]:
		"invited": return int(war.get("expires_at", 0))
		"besieging":
			var start := int(war.get("battle", {}).get("started_at", 0))
			return start + WarMap.SIEGE_LIMIT_SECONDS if start > 0 else 0
		"finished": return int(war.get("finished_at", 0))
		"marching", "arrived": return _last_arrival(war.get("marches", []))
		"retreating": return _last_arrival(war.get("returns", []))
	return 0


func _last_arrival(trips: Array) -> int:
	var due := 0
	for trip: Dictionary in trips:
		due = maxi(due, int(trip.get("arrival_at", 0)))
	return due


func show_war_trips(parent: Container, heading: String, trips: Array) -> void:
	if trips.is_empty():
		return
	parent.add_child(Ui.rule())
	parent.add_child(Ui.label(heading, 20, Ui.TEXT, true))
	for trip: Dictionary in trips:
		var status: String = trip["status"]
		var caption := "%s · %s" % [war_camp(trip["seat"]), WAR_PHASES.get(status, "En route")]
		parent.add_child(Ui.label(caption, 15, Ui.TEXT, false, true))
		var position := "À %s · vers %s" % [war_place(trip["position"]), war_place(trip["destination"])]
		if status == "marching":
			position += " · " + war_date(int(trip["arrival_at"]))
		parent.add_child(Ui.label(position, 14, Ui.MUTED, false, true))


func _add_invitation(parent: Container, id: String, war: Dictionary) -> void:
	parent.add_child(Ui.label("Invitation de %s" % war_camp(war["lead"]), 15, Ui.TEXT, false, true))
	var countdown := war_pair(parent, "Expire dans", "")
	var join := action_button(parent, "Rejoindre l’expédition", _compose_war.bind("rejoindre", id), true)
	context.live_updates.append(func() -> void:
		var remaining: int = int(war["expires_at"]) - _war_now()
		countdown.text = Format.duration(remaining) if remaining > 0 else "Expirée"
		join.disabled = remaining <= 0 or order_pending)


func can_join(war: Dictionary) -> bool:
	return context._remote_play and war.get("status") == "invited" and war.get("invited") == context.territory_seat() \
		and war.get("lead") == str(3 - context._valley_seat) and int(war.get("expires_at", 0)) > _war_now()


func incoming_raid_at(war: Dictionary) -> int:
	if war.get("status") != "marching" or war.get("defender") != context.territory_seat() \
			or not context.territory_map()["kingdoms"].has(war.get("lead")):
		return 0
	return _last_arrival(war.get("marches", []))


func _can_reinforce(war: Dictionary) -> bool:
	return war.get("status") == "besieging" and (war.get("defender") == context.territory_seat() \
		or (context._remote_play and war.get("defender") == str(3 - context._valley_seat)))


func _can_evacuate(war: Dictionary) -> bool:
	return war.get("status") == "besieging" and war.get("defender") == context.territory_seat() \
		and war.get("evacuation", {}).is_empty()


func add_siege_actions(parent: Container, id: String, war: Dictionary) -> void:
	if _can_reinforce(war):
		var reinforce := action_button(parent, "Envoyer des renforts", _compose_war.bind("renfort", id))
		reinforce.disabled = order_pending
	if _can_evacuate(war):
		var evacuate := action_button(parent, "Évacuer", _confirm_evacuation.bind(id))
		evacuate.disabled = order_pending


func _confirm_evacuation(id: String) -> void:
	var war: Dictionary = wars.get(id, {})
	if not _can_evacuate(war) or order_pending:
		return
	var target: String = war["target"]
	var tile: Dictionary = context.territory_map()["tiles"].get(target, {})
	if tile.is_empty():
		return
	var building: String = tile.get("building", "")
	var people: int = int(tile.get("population", 0)) + int(game_world.worker_assignments().get(target, 0))
	var preview := {"buildings_lost": [] if building.is_empty() else [building],
		"residents_saved": {tile["city"]: people} if people > 0 else {}}
	var dialog := ConfirmationDialog.new()
	dialog.title = "Évacuer cette case"
	dialog.dialog_text = war_place(target) + "\n" + _evacuation_summary(preview)
	dialog.ok_button_text = "Évacuer"
	dialog.cancel_button_text = "Revenir"
	dialog.theme = context.theme
	dialog.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	context.add_child(dialog)
	dialog.confirmed.connect(func() -> void:
		context.submit_order(["guerre", "evacuer", id])
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(320, 164))


func _evacuation_summary(effect: Dictionary) -> String:
	var losses := PackedStringArray()
	for id: String in effect.get("buildings_lost", []):
		losses.append(Territory.BUILDINGS.get(id, {}).get("name", id.capitalize()))
	var saved := PackedStringArray()
	var residents: Dictionary = effect.get("residents_saved", {})
	for city: String in residents:
		var count := int(residents[city])
		saved.append("%s habitant%s vers %s" % [count, "s" if count != 1 else "", war_place(city)])
	return "Bâtiments perdus · %s\nHabitants sauvés · %s" % [
		", ".join(losses) if not losses.is_empty() else "Aucun",
		", ".join(saved) if not saved.is_empty() else "Aucun"]


func war_pair(parent: Container, caption: String, value: String) -> Label:
	var row := Ui.row(8)
	parent.add_child(row)
	row.add_child(Ui.label(caption, 14, Ui.MUTED))
	var detail := Ui.label(value, 14, Ui.TEXT, false, true)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(detail)
	return detail


func war_date(at: int) -> String:
	var local := Time.get_datetime_dict_from_unix_time(at + int(Time.get_time_zone_from_system()["bias"]) * 60)
	return "%02d/%02d à %02d h %02d" % [local["day"], local["month"], local["hour"], local["minute"]]


func war_place(id: String) -> String:
	var atlas: Dictionary = context.territory_map()
	if atlas["cities"].has(id):
		return atlas["cities"][id]["name"]
	if atlas["kingdoms"].has(id):
		return atlas["kingdoms"][id]["name"]
	return Map.title(id) if Map.valid(id) else "Lieu inconnu"


func war_camp(seat: String) -> String:
	var atlas: Dictionary = context.territory_map()
	if atlas["seats"].has(seat):
		return war_place(atlas["seats"][seat]["capital"])
	return war_place(seat)


func dismiss() -> bool:
	if not order_action.is_empty():
		order_action = ""
		_war_units.clear()
		return true
	elif opened and context.view == "expéditions":
		if siege_battle_open:
			siege_battle_open = false
		elif not selected_campaign.is_empty():
			selected_campaign = ""
		else:
			opened = false
		return true
	return false


func reset() -> void:
	wars.clear()
	order_pending = false
	clear_view()
