extends "res://scripts/screens/screen.gd"

const Strategy = preload("res://scripts/strategy.gd")
const Map = preload("res://scripts/territory_map.gd")
const ArmyStats = preload("res://scripts/army_stats.gd")
const ArmyUnits = preload("res://scripts/army_units.gd")
const WarMap = preload("res://scripts/war_map.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const AbsenceReport = preload("res://scripts/absence_report.gd")
const WAR_PHASES := {"invited": "Invitation en attente", "marching": "En marche",
	"waiting": "Attend l’autre armée", "arrived": "Arrivée", "besieging": "Siège en cours",
	"retreating": "En retour", "finished": "Terminée", "joined": "Au combat",
	"blocked": "Marche bloquée", "rejected": "Renfort refusé", "recalled": "Rappelée"}
const WAR_OUTCOMES := {"victory": "Victoire de l’attaque", "rout": "La défense a repoussé l’attaque",
	"draw": "Siège sans vainqueur", "expired": AbsenceReport.EXPIRED_INVITATION, "recalled": "Armée rappelée",
	"withdrawn": "Invitation retirée", "declined": "Invitation déclinée",
	"arrived": "Armée arrivée", "stationed": "Armée stationnée"}
const Format = preload("res://scripts/ui_format.gd")
const EVACUATION_WARNING := "Évacuer protège les habitants. Les bâtiments de la case seront perdus."


var wars: Dictionary = {}
var _attrition: Array = []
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
	var changed := receive_wars(Territory.state(game_world)["wars"])
	return sync_attrition() or changed


func sync_attrition() -> bool:
	var current := Territory.attrition_view(context.territory_map(), context.territory_seat(), game_world.now)
	if _attrition == current:
		return false
	_attrition = current
	return true


func receive_wars(snapshot: Dictionary) -> bool:
	var current := snapshot.duplicate(true)
	# Elapsed combat time is not displayed. Keep the controls stable between strikes.
	for campaign: Dictionary in current.values():
		if campaign.has("battle"):
			campaign["battle"].erase("duration_seconds")
	# L’atlas suit la fraction de l’étape. Les commandes de la fiche ne
	# changent qu’à la prochaine case, à l’arrivée ou à un autre ordre.
	for id in current:
		if not wars.has(id):
			continue
		for group in ["marches", "reinforcements", "returns"]:
			var before: Array = wars[id].get(group, [])
			var after: Array = current[id].get(group, [])
			for i in mini(before.size(), after.size()):
				if before[i].has("fraction") and after[i].has("fraction"):
					before[i]["fraction"] = after[i]["fraction"]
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
	var button := Fiche.button("Campagnes")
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
	context.valley_screen.opened = false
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
	order_action = action
	order_target = reference
	_war_units.clear()
	context._feedback = ""
	context.render(false)


func finish_order(result: Dictionary) -> bool:
	order_pending = false
	context._order_failed = not result.get("ok", false)
	context._feedback = result.get("message", "Cet ordre n’est plus disponible.")
	if not context._order_failed and order_action in ["poste_blocus", "garnir_blocus", "stationner"]:
		order_action = ""
		order_target = ""
		return false
	# Les ordres diplomatiques (déclarer, paix) laissent la fiche ouverte : ils n’ouvrent aucune campagne.
	if not context._order_failed and is_viewing() and not str(result.get("war_id", "")).is_empty():
		_enter_campaigns(result["war_id"])
		return true
	return false


func _war_now() -> int:
	if not context._remote_play:
		return game_world.now
	return game_world.now + floori((Time.get_ticks_msec() - context._remote_snapshot_tick) / 1000.0)


func order_blocker() -> String:
	if _valley_unavailable():
		return "La connexion à la vallée est interrompue."
	if order_pending or context._remote_order_pending or (context._remote_play and session.busy):
		return "Attendez la réponse à l’ordre en cours."
	return ""


func _valley_unavailable() -> bool:
	return session.state in ["connecting", "retrying", "paused"] or (context._remote_play and session.state != "connected")


func add_order_blocker(parent: Container, blocker: String) -> void:
	parent.add_child(Fiche.words(blocker, "caption", Fiche.RED))
	if _valley_unavailable():
		action_button(parent, "Ouvrir la vallée", _open_valley, false, true)


func add_empty_reserve(parent: Container) -> void:
	parent.add_child(Fiche.words("Aucune troupe en réserve", "caption", Fiche.RED))
	action_button(parent, "Ouvrir les unités", _open_academy.bind("unités"), false, true)


func _open_valley() -> void:
	clear_view()
	context._feedback = ""
	context.navigate("territoires")
	context.valley_screen.open()


func _open_academy(tab: String) -> void:
	clear_view()
	context.navigate("cité")
	context.city.select_site("academie", tab)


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
		_war_raid_text.text = "Cités rivales · Une armée marche vers %s.\nArrive dans %s · Préparez des renforts." % [
			target, Format.duration(raid_at - _war_now())]
		_war_raid_link.set_meta("campaign", raid_id)
		_war_raid_link.accessibility_name = "Voir la marche de la cité rivale"
	_war_invitation.get_parent().visible = not invitation_id.is_empty() and selected_campaign != invitation_id
	if _war_invitation.get_parent().visible:
		var target := war_place(wars[invitation_id]["target"])
		_war_invitation_text.text = "Invitation de l’autre cité · %s" % target
		_war_invitation_link.set_meta("campaign", invitation_id)
		_war_invitation_link.accessibility_name = "Voir l’invitation de l’autre cité"
	notice.visible = _war_raid.get_parent().visible or _war_invitation.get_parent().visible


func add_war_actions(parent: Container, tile: String) -> void:
	var atlas: Dictionary = context.territory_map()
	var active := false
	for id: String in wars:
		var war: Dictionary = wars[id]
		if war["target"] != tile or war["status"] in ["finished", "retreating"]:
			continue
		active = true
		var label := "Voir la bataille du blocus" if war.get("blockade_fight", false) \
			else ("Voir le siège" if war["status"] == "besieging" else "Suivre la campagne")
		action_button(parent, label, _open_campaigns.bind(id), false, true)
		add_siege_actions(parent, id, war)
	if active:
		return
	var seat: String = context.territory_seat()
	var owner := Diplomacy.owner_of(atlas, tile)
	if not WarMap.Blockades.hostile(atlas, tile, seat, _war_now()).is_empty():
		action_button(parent, "Attaquer le blocus", _compose_war.bind("envoyer", tile), false, true)
		return
	if tile in Map.RAID_SITES and owner.is_empty():
		action_button(parent, "Envoyer une armée", _compose_war.bind("envoyer", tile), false, true)
	elif Diplomacy.is_nation(atlas, owner) and owner != seat:
		# Guerre (diplomacy.gd) : on n’attaque une nation qu’en guerre effective, préavis de 12 h écoulé.
		var refusal := WarMap.attack_blocker(atlas, seat, owner, _war_now())
		if refusal.is_empty():
			action_button(parent, "Envoyer une armée", _compose_war.bind("envoyer", tile), false, true)
		elif Diplomacy.capital_of(atlas, owner) != tile:
			parent.add_child(Fiche.words(refusal, "caption", Fiche.SECONDARY))


func add_blockade_actions(parent: Container, cell: String) -> void:
	var atlas: Dictionary = context.territory_map()
	var seat: String = context.territory_seat()
	var at := _war_now()
	var blocks := WarMap.Blockades.rows(atlas)
	var row: Dictionary = blocks.get(cell, {})
	var at_war := not Diplomacy.enemies(atlas, seat, at).is_empty()
	if row.is_empty():
		if not at_war:
			return
		if WarMap.Blockades.post_blocker(atlas, seat, cell, at).is_empty():
			action_button(parent, "Construire un poste de blocus", _compose_war.bind("poste_blocus", cell), false, true)
		elif WarMap.Blockades.neutral(atlas, cell):
			action_button(parent, "Faire stationner une armée", _compose_war.bind("stationner", cell), false, true)
		return
	var army: Dictionary = row["army"]
	var post: bool = row["kind"] == "post"
	var friendly: bool = army["owner"] == seat
	var ready: bool = WarMap.Blockades.active(atlas, cell, row, at)
	var title := "Poste de blocus" if post else "Armée stationnée"
	var count := WarMap.ArmyUnits.count(army["units"])
	if row.has("stationing"):
		if friendly:
			parent.add_child(Fiche.words("Une armée est en route vers cette case.", "caption", Fiche.SECONDARY))
		return
	parent.add_child(Fiche.words(title, "section"))
	var nation := Diplomacy.name_of(atlas, army["owner"])
	parent.add_child(Fiche.words("%s · %s soldats" % [nation, Format.troops(count)], "body"))
	if friendly:
		add_attrition(parent, "blockade/" + cell)
	if post:
		parent.add_child(Fiche.words("Entretien quotidien · %s écus" % Format.grouped(WarMap.Blockades.DAILY_ECUS), "caption"))
		if at < int(row["built_at"]):
			context.shell.territory_clock("Chantier du poste", int(row["built_at"]))
		elif count == 0:
			parent.add_child(Fiche.words("Garnison nécessaire", "caption", Fiche.RED))
		elif not row["paid"]:
			parent.add_child(Fiche.words("Entretien en attente", "caption", Fiche.SECONDARY))
	var enemies := Diplomacy.enemies(atlas, army["owner"], at).keys() if ready else []
	if not enemies.is_empty():
		parent.add_child(Fiche.words("Arrête les armées et les caravanes de %s." % _nation_names(atlas, enemies), "body"))
	if friendly and not row.has("fight"):
		if at_war and not post and not row["enabled"] and count > 0:
			action_button(parent, "Bloquer", func() -> void: context.submit_order(["guerre", "bloquer", cell]), false, true)
		if at_war and post and count == 0:
			action_button(parent, "Garnir le poste", _compose_war.bind("garnir_blocus", cell), false, true)
		action_button(parent, "Démonter le poste" if post else "Rappeler l’armée",
			func() -> void: context.submit_order(["guerre", "lever_blocus", cell]), false, true)


## Diplomatie minimale (guerre, 2026-12-07) sur une fiche existante : celle d’une cité du jeu ou de la
## capitale de l’autre siège (relation, préavis, déclaration, paix séparée, tribut), ou celle de sa propre
## capitale (ses guerres et ses tributs). Pas de panneau en plus : l’onglet Diplomatie viendra ensuite.
func add_diplomacy(parent: Container, nation: String) -> void:
	var atlas: Dictionary = context.territory_map()
	var seat: String = context.territory_seat()
	if not Diplomacy.is_nation(atlas, nation):
		return
	var now := _war_now()
	parent.add_child(Fiche.rule())
	if nation == seat:
		_own_diplomacy(parent, atlas, seat, now)
		return
	var view := Diplomacy.summary(atlas, seat, nation, now)
	var name := Diplomacy.name_of(atlas, nation)
	var status := "En paix"
	var tint := Fiche.GREEN
	if view["relation"] == Diplomacy.ENEMY:
		status = "En guerre"
		tint = Fiche.RED
	elif view["declared"]:
		status = "Guerre déclarée"
		tint = Fiche.RED
	elif view["relation"] == Diplomacy.FRIEND:
		status = "Dans votre camp"
	parent.add_child(Fiche.fact("Diplomatie", status, tint))
	if view["declared"]:
		var countdown := war_pair(parent, "Attaques possibles dans", "")
		var due := int(view["effective_at"])
		context.live_updates.append(func() -> void: countdown.text = Format.duration(maxi(0, due - _war_now())))
	var camp: Array = view["camp"].filter(func(other: String) -> bool: return other != seat)
	if not camp.is_empty() and view["relation"] != Diplomacy.FRIEND:
		parent.add_child(Fiche.words("Son camp : " + _nation_names(atlas, camp), "caption", Fiche.SECONDARY))
	_add_tributes(parent, atlas, nation)
	var blocker := order_blocker()
	var buttons: Array[Button] = []
	if not view["offer_from"].is_empty():
		parent.add_child(Fiche.words("%s vous propose la paix : en acceptant, vous la laissez quitter la guerre." % name,
			"caption", Fiche.GREEN))
		buttons.append(action_button(parent, "Accepter la paix", context.submit_order.bind(["guerre", "accepter", nation]), false, true))
		buttons.append(action_button(parent, "Refuser", context.submit_order.bind(["guerre", "refuser", nation]), false, true))
	elif not view["war"].is_empty():
		if not view["offer_to"].is_empty():
			parent.add_child(Fiche.words("Votre proposition de paix attend la réponse de %s." % name, "caption", Fiche.SECONDARY))
		else:
			buttons.append(action_button(parent, "Proposer la paix", context.submit_order.bind(["guerre", "paix", nation]), false, true))
			parent.add_child(Fiche.words("Si %s accepte, vous quittez la guerre. Les autres nations de votre camp continuent." % name,
				"caption", Fiche.SECONDARY))
	elif view["relation"] != Diplomacy.FRIEND:
		var reason := Diplomacy.declare_blocker(atlas, seat, nation)
		var declare := action_button(parent, "Déclarer la guerre", _confirm_declaration.bind(nation), false, true)
		buttons.append(declare)
		if not reason.is_empty():
			declare.disabled = true
			declare.accessibility_description = reason
			parent.add_child(Fiche.words(reason, "caption", Fiche.SECONDARY))
	if not blocker.is_empty() and not buttons.is_empty():
		for button: Button in buttons:
			button.disabled = true
			button.accessibility_description = blocker
		add_order_blocker(parent, blocker)


func _own_diplomacy(parent: Container, atlas: Dictionary, seat: String, now: int) -> void:
	var rows := Diplomacy.wars_of(atlas, seat)
	if rows.is_empty() and Diplomacy.tributes_of(atlas, seat).is_empty():
		parent.add_child(Fiche.fact("Diplomatie", "En paix", Fiche.GREEN))
		return
	for row: Dictionary in rows:
		var war: Dictionary = row["war"]
		var foes := Diplomacy.side_of(war, Diplomacy.other_side(row["side"]))
		var effective := foes.any(func(foe: String) -> bool: return Diplomacy.at_war(atlas, seat, foe, now))
		parent.add_child(Fiche.fact("En guerre contre" if effective else "Guerre déclarée à", _nation_names(atlas, foes), Fiche.RED))
		var allies: Array = Diplomacy.side_of(war, row["side"]).filter(func(other: String) -> bool: return other != seat)
		if not allies.is_empty():
			parent.add_child(Fiche.words("Votre camp : " + _nation_names(atlas, allies), "caption", Fiche.SECONDARY))
	_add_tributes(parent, atlas, seat)


## Tributs d’une capitulation (diplomacy.gd) : montant restant et jours restants, sur la fiche de la nation.
func _add_tributes(parent: Container, atlas: Dictionary, nation: String) -> void:
	for tribute: Dictionary in Diplomacy.tributes_of(atlas, nation):
		var days := int(tribute["left"])
		var rest := "%d écus restants · %d jour%s" % [int(tribute["remaining"]), days, "s" if days > 1 else ""]
		if tribute["payer"] == nation:
			parent.add_child(Fiche.fact("Tribut versé à " + _nation_names(atlas, tribute["receivers"]), rest, Fiche.RED))
		else:
			parent.add_child(Fiche.fact("Tribut reçu de " + Diplomacy.name_of(atlas, tribute["payer"]), rest, Fiche.GREEN))


func _nation_names(atlas: Dictionary, nations: Array) -> String:
	return ", ".join(nations.map(func(nation: String) -> String: return Diplomacy.name_of(atlas, nation)))


func _confirm_declaration(nation: String) -> void:
	var atlas: Dictionary = context.territory_map()
	var dialog := ConfirmationDialog.new()
	dialog.title = "Déclarer la guerre"
	var text := "%s sera prévenue tout de suite. Vos armées pourront l’attaquer dans 12 h. Vos routes commerciales avec elle seront suspendues pendant la guerre." % Diplomacy.name_of(atlas, nation)
	if not Diplomacy.wars_of(atlas, nation).is_empty():
		text += " Elle est déjà en guerre : vous rejoignez le camp opposé au sien."
	dialog.dialog_text = text
	dialog.ok_button_text = "Déclarer"
	dialog.cancel_button_text = "Revenir"
	dialog.theme = context.theme
	Ui.seal(dialog.get_ok_button(), "action")
	dialog.get_cancel_button().custom_minimum_size.y = 49
	dialog.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	context.add_child(dialog)
	dialog.confirmed.connect(func() -> void:
		context.submit_order(["guerre", "declarer", nation])
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(335, 175))


func show_army_composition() -> void:
	var action: String = order_action
	var reference: String = order_target
	var war: Dictionary = wars.get(reference, {})
	var cell_order: bool = action in ["poste_blocus", "garnir_blocus", "stationner"]
	var target: String = reference if action == "envoyer" or cell_order else war.get("target", "")
	var parent: VBoxContainer = context.shell.options
	var title := {"envoyer": "Envoyer une armée", "rejoindre": "Rejoindre l’expédition",
		"renfort": "Envoyer des renforts", "stationner": "Faire stationner une armée",
		"poste_blocus": "Construire un poste de blocus", "garnir_blocus": "Garnir le poste"}
	context.shell.heading(title[action], "", war_place(target), Ui.NAV_EMBLEMS["expéditions"])
	var hero := Strategy.selected_hero(game_world)
	var hero_blocker := ""
	if action != "renfort" and not cell_order:
		if hero.is_empty():
			hero_blocker = "Il vous faut un héros formé."
			parent.add_child(Fiche.words(hero_blocker, "caption", Fiche.RED))
			action_button(parent, "Ouvrir Héros", _open_academy.bind("héros"), false, true)
		else:
			context.heroes.add_hero_choice(parent, "Galerie des héros", true)
			if Strategy.battle_active(game_world):
				hero_blocker = "Votre armée est déjà en bataille. Attendez la fin du combat."
			elif Strategy.hero_in_war(game_world, hero):
				hero_blocker = "Ce héros est déjà en campagne. Choisissez un autre héros dans la galerie."
			if not hero_blocker.is_empty():
				parent.add_child(Fiche.words(hero_blocker, "caption", Fiche.RED))
	parent.add_child(Fiche.rule())
	parent.add_child(Fiche.words("Unités disponibles", "section"))
	var available := Strategy.army(game_world)
	var has_reserve: bool = context.battle.reserve_count(available) > 0
	var units: Dictionary = _war_units
	var refresh_rows: Array[Callable] = []
	var seconds := WarMap.Blockades.POST_SECONDS if action == "poste_blocus" \
		else (0 if action == "garnir_blocus" else _estimate_march(target, action, war))
	var estimate := "Estimation de marche · %s" % Format.duration(seconds)
	if seconds == 0:
		estimate = "Arrivée immédiate"
	elif seconds < 0:
		estimate = "Aucun trajet terrestre autorisé."
	if action == "poste_blocus":
		estimate = "Chantier · %s" % Format.duration(seconds)
		var price: Dictionary = WarMap.Blockades.POST_PRICE
		parent.add_child(Fiche.words("%d bois · %d pierre · %d écus" % [price["bois"], price["pierre"], price["ecus"]], "body"))
		parent.add_child(Fiche.words("%d écus par jour, en plus de la solde." % WarMap.Blockades.DAILY_ECUS, "caption"))
	var arrival_label := Fiche.words(estimate, "caption", Fiche.RED if seconds < 0 else Fiche.GREEN)
	var late_warning: Label
	var assault_at := 0
	if action == "renfort":
		late_warning = Fiche.words(WarMap.LATE_REINFORCEMENTS, "caption", Fiche.RED)
		late_warning.hide()
		if war.get("status") == "marching":
			assault_at = _last_arrival(war.get("marches", []))
	var submit := Fiche.footer_button(context.shell.footer, "Envoyer" if action == "envoyer" else title[action],
		func() -> void: context.submit_order(["guerre", action, reference, units.duplicate()]))
	var instruction := Fiche.words("", "caption", Fiche.RED)
	var invite: Button
	if action == "envoyer" and context._remote_play:
		invite = Fiche.button("Proposer une expédition commune")
	var refresh_submit := func() -> void:
		if late_warning != null and seconds >= 0:
			var arrival := _war_now() + seconds
			arrival_label.text = "Arrivée prévue · %s" % war_date(arrival)
			late_warning.visible = assault_at > 0 and arrival > assault_at
		var blocker := order_blocker()
		if blocker.is_empty() and action == "poste_blocus" and not game_world.can_afford(WarMap.Blockades.POST_PRICE):
			blocker = "Il manque des ressources pour construire le poste."
		if blocker.is_empty() and action == "rejoindre" and not can_join(war):
			blocker = "Cette invitation n’est plus disponible. Revenez aux campagnes."
		elif blocker.is_empty() and action == "renfort" and not _can_reinforce(war):
			blocker = "Ce siège ne peut plus recevoir de renforts. Revenez aux campagnes."
		elif blocker.is_empty() and units.is_empty() and has_reserve and hero_blocker.is_empty() and seconds >= 0:
			blocker = "Ajoutez au moins une unité avec le bouton +."
		if blocker.is_empty():
			if not hero_blocker.is_empty():
				blocker = hero_blocker
			elif seconds < 0:
				blocker = estimate
			elif units.is_empty():
				blocker = "Aucune troupe en réserve"
		instruction.text = blocker
		instruction.visible = not blocker.is_empty()
		Fiche.availability(submit, blocker)
		if invite != null:
			invite.disabled = submit.disabled
	for id: String in available:
		var maximum := mini(int(available[id]), ArmyStats.MAX_UNIT_COUNT)
		if maximum <= 0:
			units.erase(id)
			continue
		refresh_rows.append(_army_unit(parent, id, maximum, units, refresh_submit))
	if refresh_rows.is_empty():
		add_empty_reserve(parent)
	context.shell.footer.add_child(arrival_label)
	context.shell.footer.move_child(arrival_label, submit.get_index())
	if late_warning != null:
		context.shell.footer.add_child(late_warning)
	context.shell.footer.add_child(instruction)
	if _valley_unavailable():
		action_button(parent, "Ouvrir la vallée", _open_valley, false, true)
	if seconds < 0 or (context._order_failed and not context._feedback.is_empty()):
		if action == "envoyer":
			action_button(parent, "Choisir une autre case", _show_war_on_map.bind(target), false, true)
		else:
			action_button(parent, "Voir les campagnes", _open_campaigns.bind(""), false, true)
	if action == "rejoindre":
		_show_conquest_recipient(parent, target, war.get("conquest_recipient", {}))
	if invite != null:
		parent.add_child(Fiche.words("L’autre cité a 24 h pour répondre. Votre héros et vos unités restent en réserve pour cette expédition.", "caption", Fiche.SECONDARY))
		_show_conquest_recipient(parent, target, WarMap.conquest_recipient(context.territory_map(), target, context.territory_seat()))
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
	var title := Fiche.words(Strategy.UNITS[id]["name"])
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(title)
	# Armées de masse (P2) : chaque pression ajoute ou retire un pas adapté à la réserve (army_units.gd).
	var step := ArmyUnits.picker_step(maximum)
	var less := Fiche.button("−")
	less.accessibility_name = "Retirer %s · %s" % [Format.soldiers(step), title.text]
	row.add_child(less)
	var count := Fiche.words("", "caption", Fiche.GREEN)
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(count)
	var more := Fiche.button("+")
	more.accessibility_name = "Ajouter %s · %s" % [Format.soldiers(step), title.text]
	row.add_child(more)
	var change := func(step: int) -> void:
		if order_pending and step != 0:
			return
		var amount := clampi(int(units.get(id, 0)) + step, 0, maximum)
		if step < 0 and amount > 0 and amount % absi(step) != 0 and int(units.get(id, 0)) == maximum:
			# Depuis le maximum, le premier retrait revient au pas rond inférieur.
			amount = maxi(0, amount - amount % absi(step) + absi(step))
		if amount > 0:
			units[id] = amount
		else:
			units.erase(id)
		count.text = "%s / %s" % [Format.troops(amount), Format.troops(maximum)]
		less.disabled = order_pending or amount == 0
		more.disabled = order_pending or amount == maximum
		update.call()
	less.pressed.connect(change.bind(-step))
	more.pressed.connect(change.bind(step))
	return change


func _estimate_march(target: String, action: String, war: Dictionary) -> int:
	if not Map.valid(target):
		return -1
	var atlas: Dictionary = context.territory_map()
	var seat: String = context.territory_seat()
	var tiles := WarMap._battlefield(atlas, target)
	var capital: String = atlas["seats"][seat]["capital"]
	var defender: String = war.get("defender", "") if _reinforce_side(war) == "defender" else ""
	var order := WarMap._reinforcement_trip(atlas, tiles, target, defender, capital, {"owner": seat}, 0) \
		if action == "renfort" else WarMap._trip(tiles, atlas, capital, target, {"owner": seat}, 0)
	var fastest := -1 if order.is_empty() else WarMap._arrival(order)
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
	context.shell.heading("Campagnes", "", "Marches et sièges", Ui.NAV_EMBLEMS["territoires"])
	if not id.is_empty():
		parent.add_child(Fiche.words("Cette campagne n’est plus disponible.", "caption", Fiche.SECONDARY))
	if wars.is_empty():
		parent.add_child(Fiche.words("Aucune campagne en cours ou récente.", "body", Fiche.SECONDARY))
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
		parent.add_child(Fiche.words(group[1], "section"))
		for key: String in group[0]:
			var war: Dictionary = wars[key]
			var card := Ui.panel(Ui.box(Fiche.CLEAR, Fiche.RULE, 7, 10, 7))
			parent.add_child(card)
			var content := Ui.stack(5)
			card.add_child(content)
			content.add_child(Fiche.words(war_place(war["target"]), "section"))
			show_status(content, war)
			for trips in [war.get("marches", []), war.get("reinforcements", []), war.get("returns", [])]:
				for trip: Dictionary in trips:
					if trip["status"] == "marching":
						_add_arrival_countdown(content, trip)
			if can_join(war):
				_add_invitation(content, key, war)
			action_button(content, "Voir la campagne", _open_campaigns.bind(key), false, true)


func _show_campaign(id: String, war: Dictionary) -> void:
	var parent: VBoxContainer = context.shell.options
	var target: String = war["target"]
	context.shell.heading(war_place(target), "", "Siège" if war["status"] == "besieging" else "Campagne",
		Ui.NAV_EMBLEMS["territoires"])
	show_status(parent, war)
	for status: Dictionary in Territory.attrition_view(context.territory_map(), context.territory_seat(), _war_now()):
		if status["war"] == id and not status["id"].begins_with("blockade/") and not status["id"].begins_with("escort/"):
			_add_attrition_line(parent, status)
	parent.add_child(Fiche.words("%s attaque · %s défend" % [war_camp(war["lead"]), war_camp(war.get("defender", target))], "caption", Fiche.SECONDARY))
	if can_join(war):
		_add_invitation(parent, id, war, true)
	elif war["status"] == "invited" and war["lead"] == context.territory_seat():
		_show_conquest_recipient(parent, target, war.get("conquest_recipient", {}))
		footer_action("Retirer l'invitation", context.submit_order.bind(["guerre", "retirer", id]),
			func() -> String:
				return AbsenceReport.EXPIRED_INVITATION if int(war.get("expires_at", 0)) <= _war_now() else order_blocker())
	if war["status"] == "marching" and _can_reinforce(war):
		parent.add_child(Fiche.words("Envoyez des renforts pour qu’ils soient en place au début de l’assaut.", "caption", Fiche.RED))
	if not war.get("battle", {}).is_empty():
		footer_action("Ouvrir la bataille du siège", _open_siege_battle)
	add_siege_actions(parent, id, war, not context.shell.footer.visible)
	var map_cell := target
	for trip: Dictionary in war.get("marches", []):
		if trip["status"] == "marching":
			map_cell = trip["position"]
			break
	action_button(parent, "Voir sur la carte", _show_war_on_map.bind(map_cell), false, true)
	show_war_trips(parent, "Marches", war.get("marches", []))
	show_war_trips(parent, "Renforts", war.get("reinforcements", []))
	show_war_trips(parent, "Retours", war.get("returns", []))
	var zone: Dictionary = war.get("zone", {})
	if not zone.get("tiles", []).is_empty():
		var percent := roundi(float(zone["production_multiplier"]) * 100.0)
		parent.add_child(Fiche.words("Guerre de zone · %s cases voisines à %s %% de production" % [zone["tiles"].size(), percent], "caption", Fiche.RED))
	var evacuation: Dictionary = war.get("evacuation", {})
	if not evacuation.is_empty():
		parent.add_child(Fiche.words("Case évacuée", "section"))
		parent.add_child(Fiche.words(_evacuation_summary(evacuation), "caption", Fiche.SECONDARY))
	var outcome: String = war.get("result", {}).get("outcome", "")
	if not outcome.is_empty():
		parent.add_child(Fiche.words(WAR_OUTCOMES.get(outcome, "Campagne terminée"), "section", Fiche.GREEN))
		var transfer: Dictionary = war["result"].get("ownership_change", {})
		if not transfer.is_empty():
			parent.add_child(Fiche.words("Case rattachée à %s" % war_place(transfer["to_city"]), "caption", Fiche.SECONDARY))
	context.battle.show_siege_casualties(parent, war.get("battle", {}))


func add_attrition(parent: Container, key: String) -> void:
	for status: Dictionary in Territory.attrition_view(context.territory_map(), context.territory_seat(), _war_now()):
		if status["id"] == key:
			_add_attrition_line(parent, status)
			return


func _add_attrition_line(parent: Container, status: Dictionary) -> void:
	var label := Fiche.words(WarMap.Attrition.text(status, _war_now()), "caption", Fiche.SECONDARY)
	parent.add_child(label)
	if not status["active"]:
		context.live_updates.append(func() -> void: label.text = WarMap.Attrition.text(status, _war_now()))


func show_status(parent: Container, war: Dictionary) -> void:
	var status: String = war["status"]
	var battle_at_blockade: bool = war.get("blockade_fight", false)
	var caption: String = WAR_PHASES.get(status, "Campagne")
	if war.get("interrupted", false):
		parent.add_child(Fiche.words("Armée arrêtée par un blocus", "body", Fiche.RED))
		return
	if status == "besieging" and battle_at_blockade:
		caption = "Bataille du blocus en cours"
	parent.add_child(Fiche.words(caption, "body", Fiche.GREEN))
	if status == "besieging" and not battle_at_blockade:
		parent.add_child(Fiche.words("Siège : la production de cette case est arrêtée.", "caption", Fiche.RED))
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
		"besieging": return int(war.get("limit_at", 0))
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
	parent.add_child(Fiche.rule())
	parent.add_child(Fiche.words(heading, "section"))
	for trip: Dictionary in trips:
		var status: String = trip["status"]
		var caption := "%s · %s" % [war_camp(trip["seat"]), WAR_PHASES.get(status, "En route")]
		parent.add_child(Fiche.words(caption))
		var position := "À %s · vers %s" % [war_place(trip["position"]), war_place(trip["destination"])]
		parent.add_child(Fiche.words(position, "caption", Fiche.SECONDARY))
		if status == "marching":
			_add_arrival_countdown(parent, trip)


func _add_arrival_countdown(parent: Container, trip: Dictionary) -> void:
	var arrival := int(trip["arrival_at"])
	var countdown := war_pair(parent, "Arrive dans", "")
	context.live_updates.append(func() -> void:
		countdown.text = Format.duration(arrival - _war_now()))


func _add_invitation(parent: Container, id: String, war: Dictionary, in_footer := false) -> void:
	parent.add_child(Fiche.words("Invitation de %s" % war_camp(war["lead"])))
	var countdown := war_pair(parent, "Expire dans", "")
	_show_conquest_recipient(parent, war["target"], war.get("conquest_recipient", {}))
	var join := footer_action("Rejoindre l’expédition", _compose_war.bind("rejoindre", id)) if in_footer \
		else action_button(parent, "Rejoindre l’expédition", _compose_war.bind("rejoindre", id), false, true)
	var decline := action_button(parent, "Décliner", context.submit_order.bind(["guerre", "decliner", id]), false, true)
	var instruction := Fiche.words("", "caption", Fiche.RED)
	var hint_host: Container = context.shell.footer if in_footer else parent
	hint_host.add_child(instruction)
	var valley := action_button(parent, "Ouvrir la vallée", _open_valley, false, true)
	context.live_updates.append(func() -> void:
		var remaining: int = int(war["expires_at"]) - _war_now()
		var blocker := order_blocker()
		countdown.text = Format.duration(remaining) if remaining > 0 else "Expirée"
		instruction.text = AbsenceReport.EXPIRED_INVITATION if remaining <= 0 else blocker
		if in_footer:
			Fiche.availability(join, instruction.text)
		else:
			join.disabled = not instruction.text.is_empty()
			join.accessibility_description = instruction.text
		decline.disabled = join.disabled
		instruction.visible = join.disabled
		valley.visible = _valley_unavailable())


func _show_conquest_recipient(parent: Container, target: String, recipient: Dictionary) -> void:
	if not recipient.is_empty():
		parent.add_child(Fiche.words("En cas de victoire, %s rejoint %s. Les deux cités participent au combat."
			% [war_place(target), war_place(recipient["city"])], "caption", Fiche.SECONDARY))


func can_join(war: Dictionary) -> bool:
	return context._remote_play and war.get("status") == "invited" and war.get("invited") == context.territory_seat() \
		and war.get("lead") == str(3 - context._valley_seat) and int(war.get("expires_at", 0)) > _war_now()


func incoming_raid_at(war: Dictionary) -> int:
	if war.get("status") != "marching" or war.get("defender") != context.territory_seat() \
			or not context.territory_map()["kingdoms"].has(war.get("lead")):
		return 0
	return _last_arrival(war.get("marches", []))


func _can_reinforce(war: Dictionary) -> bool:
	return not _reinforce_side(war).is_empty()


## Camp que ce siège peut renforcer (diplomacy.gd : le défenseur et son camp, ou le camp de l’assaillant).
func _reinforce_side(war: Dictionary) -> String:
	var contingents: Array = war.get("marches", []).map(func(trip: Dictionary) -> String: return trip.get("seat", ""))
	return WarMap.can_reinforce(context.territory_map(), context.territory_seat(), war.get("lead", ""),
		war.get("defender", ""), war.get("status", ""), _war_now(), contingents)


func _can_evacuate(war: Dictionary) -> bool:
	return war.get("status") == "besieging" and war.get("defender") == context.territory_seat() \
		and war.get("evacuation", {}).is_empty() and not war.get("blockade_fight", false)


func add_siege_actions(parent: Container, id: String, war: Dictionary, in_footer := false) -> void:
	if not _can_reinforce(war) and not _can_evacuate(war):
		return
	var blocker := order_blocker()
	if not blocker.is_empty():
		add_order_blocker(parent, blocker)
	if _can_reinforce(war):
		var reserve: int = context.battle.reserve_count(Strategy.army(game_world))
		var reinforce_action := _compose_war.bind("renfort", id)
		var reason := "Aucune troupe en réserve" if blocker.is_empty() and reserve == 0 else blocker
		if in_footer:
			footer_action("Envoyer des renforts", reinforce_action, func() -> String:
				var pending := order_blocker()
				return pending if not pending.is_empty() else ("Aucune troupe en réserve" if reserve == 0 else ""))
		else:
			var reinforce := action_button(parent, "Envoyer des renforts", reinforce_action, false, true)
			reinforce.disabled = not reason.is_empty()
			reinforce.accessibility_description = reason
		if reserve == 0:
			add_empty_reserve(parent)
		else:
			var joins := "l’attaque" if _reinforce_side(war) == "attacker" else "la défense"
			parent.add_child(Fiche.words("%s en réserve. Les renforts rejoignent %s à leur arrivée." % [reserve, joins], "caption", Fiche.SECONDARY))
	if _can_evacuate(war):
		parent.add_child(Fiche.words(EVACUATION_WARNING, "caption", Fiche.RED))
		if in_footer and not context.shell.footer.visible:
			footer_action("Évacuer", _confirm_evacuation.bind(id), order_blocker)
		else:
			var evacuate := action_button(parent, "Évacuer", _confirm_evacuation.bind(id), false, true)
			evacuate.disabled = not blocker.is_empty()
			evacuate.accessibility_description = blocker


func _evacuation_blocker(war: Dictionary) -> String:
	var blocker := order_blocker()
	if not blocker.is_empty():
		return blocker
	if not war.get("evacuation", {}).is_empty():
		return "Cette case a déjà été évacuée."
	if not _can_evacuate(war):
		return "Cette case ne peut plus être évacuée. Consultez l’état du siège."
	if not context.territory_map()["tiles"].has(war["target"]):
		return "Cette case a changé de propriétaire. Consultez l’état du siège."
	return ""


func _check_evacuation(war: Dictionary) -> bool:
	var blocker := _evacuation_blocker(war)
	if blocker.is_empty():
		return true
	context._order_failed = true
	context._feedback = blocker
	context.render(true)
	return false


func _confirm_evacuation(id: String) -> void:
	var war: Dictionary = wars.get(id, {})
	if not _check_evacuation(war):
		return
	var target: String = war["target"]
	var tile: Dictionary = context.territory_map()["tiles"][target]
	var building: String = tile.get("building", "")
	var people: int = int(tile.get("population", 0)) + int(game_world.worker_assignments().get(target, 0))
	var preview := {"buildings_lost": [] if building.is_empty() else [building],
		"residents_saved": {tile["city"]: people} if people > 0 else {}}
	var dialog := ConfirmationDialog.new()
	dialog.title = "Évacuer cette case"
	dialog.dialog_text = "%s\n%s\n\n%s" % [war_place(target), EVACUATION_WARNING, _evacuation_summary(preview)]
	dialog.ok_button_text = "Évacuer"
	dialog.cancel_button_text = "Revenir"
	dialog.theme = context.theme
	Ui.seal(dialog.get_ok_button(), "danger")
	dialog.get_cancel_button().custom_minimum_size.y = 49
	dialog.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	context.add_child(dialog)
	dialog.confirmed.connect(func() -> void:
		if _check_evacuation(wars.get(id, {})):
			context.submit_order(["guerre", "evacuer", id])
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(320, 220))


func _evacuation_summary(effect: Dictionary) -> String:
	var losses := PackedStringArray()
	for id: String in effect.get("buildings_lost", []):
		losses.append(Territory.BUILDINGS.get(id, {}).get("name", id.capitalize()))
	var saved := PackedStringArray()
	var residents: Dictionary = effect.get("residents_saved", {})
	for city: String in residents:
		var count := int(residents[city])
		saved.append("%s vers %s" % [Format.residents(count), war_place(city)])
	return "Bâtiments perdus · %s\nHabitants sauvés · %s" % [
		", ".join(losses) if not losses.is_empty() else "Aucun",
		", ".join(saved) if not saved.is_empty() else "Aucun"]


func war_pair(parent: Container, caption: String, value: String) -> Label:
	var row := Fiche.fact(caption, value)
	parent.add_child(row)
	return row.get_node("Valeur") as Label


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
	if atlas["kingdoms"].has(seat):
		return "%s (cité rivale)" % war_place(seat)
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
