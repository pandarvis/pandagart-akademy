extends "res://scripts/screens/screen.gd"

const Strategy = preload("res://scripts/strategy.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const Battlefield = preload("res://scripts/screens/battlefield.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const ArmyStats = preload("res://scripts/army_stats.gd")
const Portraits = preload("res://scripts/hero_portraits.gd")
const Format = preload("res://scripts/ui_format.gd")
const TutorialText = preload("res://scripts/tutorial/texts.gd")


var _reinforcements_open := false
var _selected_reinforcement := ""
var _last_result: Dictionary = {}
var _result_world: World


func has_battle() -> bool:
	return not Strategy.battle(game_world).is_empty()


## Destination pour la Chronique et les bilans d’absence.
func open_last_result(site := "", finished_at := 0) -> bool:
	var result := Strategy.last_battle_result(game_world, site, finished_at)
	if result.is_empty():
		return false
	_last_result = result
	_result_world = game_world
	context.navigate("expéditions")
	context._resource_open = ""
	context.campaigns.clear_view()
	context.render(false)
	return true


func close_last_result() -> void:
	_last_result = {}
	_result_world = null


func show_last_result() -> bool:
	if _result_world != game_world or _last_result.is_empty():
		return false
	_show_battle_report(context.shell.options, _last_result["site"], _last_result, true)
	return true


func refresh() -> void:
	var battle := Strategy.battle(game_world)
	context.expedition._deployment.clear()
	var site: String = battle["site"]
	var parent: VBoxContainer = context.shell.options
	if battle.has("report"):
		_show_battle_report(parent, site, battle)
		return

	context.shell.heading(World.EXPEDITIONS[site]["name"], "", "Bataille en cours", Ui.NAV_EMBLEMS["expéditions"])
	var state: Dictionary = battle["state"]
	var field := Battlefield.new()
	field.rival_name = Strategy.ENCOUNTERS[site]["enemy"]
	context.shell.stage_space.add_child(field)
	field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Les boutons de destination appartiennent à la carte d’expédition, que
	# la coque reconstruit au prochain changement de fiche.
	for marker: Button in context.shell._stage.find_children("*", "Button", true, false):
		marker.hide()
	# La durée de vie de la scène suit celle des commandes de cette bataille.
	parent.tree_exiting.connect(func() -> void:
		if is_instance_valid(field):
			field.name = "AncienChamp_%d" % field.get_instance_id()
			field.hide()
			field.queue_free(), CONNECT_ONE_SHOT)
	field.present(battle)
	context.live_updates.append(func() -> void: field.present(Strategy.battle(game_world)))
	var line := Ui.row(8)
	parent.add_child(line)
	_battle_force(line, "attacker", "Votre armée", state["forces"]["attacker"], Fiche.GREEN)
	_battle_force(line, "defender", Strategy.ENCOUNTERS[site]["enemy"], state["forces"]["defender"], Fiche.RED)

	parent.add_child(Fiche.words("Dernières frappes", "section"))
	var log := Fiche.words("", "caption", Fiche.SECONDARY)
	log.name = "JournalBataille"
	parent.add_child(log)
	context.live_updates.append(func() -> void:
		log.text = _battle_log(Strategy.battle(game_world), site))
	_show_reinforcements(parent)


func _battle_force(parent: Container, role: String, camp: String, force: Dictionary, tint: Color) -> void:
	var card := Ui.panel(Ui.box(Fiche.CLEAR, Fiche.RULE, 7, 9, 8))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	var column := Ui.stack(4)
	card.add_child(column)
	var caption := Fiche.words(camp, "caption", tint)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(caption)
	var hero_id: String = force["context"].get("hero", "")
	var hero: Dictionary = Catalog.HEROES.get(hero_id, {})
	var portrait := Ui.texture_icon(Ui.image("expéditions"), 56) if hero.is_empty() else Portraits.icon(hero_id, 56)
	portrait.name = "Portrait_" + role
	portrait.accessibility_name = hero.get("name", camp)
	column.add_child(portrait)
	var leader := Fiche.words(hero.get("name", "Sans héros"), "section")
	leader.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(leader)
	var current_force := func() -> Dictionary:
		return Strategy.battle(game_world).get("state", {}).get("forces", {}).get(role, {})
	_add_combat_gauges(column, role, camp, hero, tint, current_force)
	column.add_child(Fiche.rule())
	var counts := Fiche.words("", "caption")
	column.add_child(counts)
	context.live_updates.append(func() -> void:
		var current: Dictionary = current_force.call()
		if current.is_empty():
			return
		var source: Dictionary = current["sources"][current["owner"]]
		var units: Dictionary = source["initial"].merged(source["reinforcements"])
		for id in units:
			units[id] = int(source["survivors"].get(id, 0))
		counts.text = unit_list(units, "\n"))


func _add_combat_gauges(parent: Container, role: String, camp: String, hero: Dictionary, tint: Color,
		current_force: Callable) -> void:
	parent.add_child(Fiche.words("Prochaine frappe", "caption"))
	var initiative := Ui.battle_gauge("Prochaine frappe · " + camp, tint)
	initiative.name = "Initiative_" + role
	initiative.step = 0.0
	Fiche.style_progress(initiative, tint)
	parent.add_child(initiative)
	var active: Dictionary = hero.get("active", {})
	var charge: ProgressBar
	var ready: Label
	if not active.is_empty():
		var caption := "Pouvoir de %s" % hero["name"]
		parent.add_child(Fiche.words(caption, "caption"))
		charge = Ui.battle_gauge(caption, Fiche.GREEN)
		charge.name = "Capacite_" + role
		charge.step = 0.0
		Fiche.style_progress(charge)
		charge.tooltip_text = "%s · %s" % [active["name"], active["description"]]
		charge.accessibility_description = charge.tooltip_text
		parent.add_child(charge)
		ready = Fiche.words("se déclenche à la prochaine frappe", "caption", Fiche.GREEN)
		parent.add_child(ready)
	context.live_updates.append(func() -> void:
		var force: Dictionary = current_force.call()
		if force.is_empty():
			return
		initiative.value = 100.0 * float(force["initiative"]) / Battle.INITIATIVE_LIMIT
		if charge != null:
			var full := int(active["recharge"]["max"]) * Battle.BASE_TURN_MS
			charge.value = 100.0 * float(force["hero_charge"]) / full
			ready.visible = int(force["hero_charge"]) >= full)


func unit_list(units: Dictionary, separator := " · ") -> String:
	var entries := PackedStringArray()
	for id in Catalog.UNITS:
		if units.has(id):
			var unit: Dictionary = Strategy.UNITS.get(id, Catalog.UNITS[id])
			entries.append("%s × %s" % [Format.troops(int(units[id])), unit["name"]])
	return separator.join(entries)


func _battle_log(battle: Dictionary, site: String) -> String:
	if not battle.has("state") or battle.has("report"):
		return ""
	context.audio.battle_tick(battle["state"])
	var entries := PackedStringArray()
	for event in battle["log"]:
		var player: bool = event["role"] == "attacker"
		var camp: String = "Votre armée" if player else Strategy.ENCOUNTERS[site]["enemy"]
		var actions := PackedStringArray()
		if event["struck"]:
			var losses := int(event["losses"])
			actions.append("frappe" if losses == 0 else "frappe · %s hors de combat" % Format.troops(losses))
		if event["activated"]:
			var hero: String = battle["state"]["forces"][event["role"]]["context"]["hero"]
			actions.append(Catalog.HEROES[hero]["active"]["name"])
		entries.append(camp + " · " + " · ".join(actions))
	return "\n".join(entries) if not entries.is_empty() else "En attente de la première frappe."


func _show_reinforcements(parent: Container) -> void:
	var stock := Strategy.army(game_world)
	var reserve := reserve_count(stock)
	if reserve == 0:
		_reinforcements_open = false
	var blocker := func() -> String:
		var reason: String = context.campaigns.order_blocker()
		return "Aucune troupe en réserve" if reason.is_empty() and reserve == 0 else reason
	var caption := "Envoyer des renforts"
	if reserve > 0:
		caption += " · %s en réserve" % Format.troops(reserve)
	if not _reinforcements_open or not blocker.call().is_empty():
		footer_action(caption, _toggle_reinforcements, blocker)
		var reason: String = context.campaigns.order_blocker()
		if not reason.is_empty():
			context.campaigns.add_order_blocker(parent, reason)
		elif reserve == 0:
			context.campaigns.add_empty_reserve(parent)
		else:
			parent.add_child(Fiche.words("Les troupes choisies rejoignent immédiatement votre armée.",
				"caption", Fiche.SECONDARY))
		return
	action_button(parent, "Masquer les renforts · %s en réserve" % Format.troops(reserve), _toggle_reinforcements, false, true)
	if int(stock.get(_selected_reinforcement, 0)) <= 0:
		for id: String in Strategy.UNITS:
			if int(stock[id]) > 0:
				_selected_reinforcement = id
				break
	for id: String in Strategy.UNITS:
		var count := mini(int(stock[id]), ArmyStats.MAX_UNIT_COUNT)
		if count > 0:
			parent.add_child(Fiche.selection("%s · %s" % [Strategy.UNITS[id]["name"], Format.troops(count)],
				"Renfort_" + id, id == _selected_reinforcement, _select_reinforcement.bind(id)))
	var id := _selected_reinforcement
	var count := mini(int(stock[id]), ArmyStats.MAX_UNIT_COUNT)
	var send := footer_action("Envoyer %s" % Format.troops(count), _send_reinforcements.bind(id, count), blocker)
	send.accessibility_name = "Envoyer %s en renfort · %s" % [Format.grouped(count), Strategy.UNITS[id]["name"]]


func _select_reinforcement(id: String) -> void:
	_selected_reinforcement = id
	context.render(true)


func reserve_count(stock: Dictionary) -> int:
	var total := 0
	for count in stock.values():
		total += int(count)
	return total


func _toggle_reinforcements() -> void:
	_reinforcements_open = not _reinforcements_open
	context._feedback = ""
	context.render(true)


func _send_reinforcements(id: String, count: int) -> void:
	context.submit_order(["battle_reinforce", id, count])


func _show_battle_report(parent: Container, site: String, battle: Dictionary, archived := false) -> void:
	_reinforcements_open = false
	if not archived:
		context.tutorial.battle_result_opened(site)
	var report: Dictionary = battle["report"]
	var verdict := "Bataille indécise"
	match report["winner"]:
		"attacker": verdict = "Victoire"
		"defender": verdict = "Défaite"
	var title := "Ancienne expédition close" if battle.get("legacy", false) and report["winner"] == "" else verdict
	var duration: String = Format.duration(ceili(float(report["duration_seconds"])))
	context.shell.heading(World.EXPEDITIONS[site]["name"], "",
		title if battle.get("legacy", false) else title + " · " + duration, Ui.NAV_EMBLEMS["expéditions"])
	var parchment := Ui.panel(Ui.box(Fiche.CLEAR, Fiche.RULE, 7, 10, 8))
	parent.add_child(parchment)
	var summary := Ui.stack(5)
	parchment.add_child(summary)
	var forces: Dictionary = report["forces"]
	var rival: String = Strategy.ENCOUNTERS[site]["enemy"]
	if report["winner"] == "attacker":
		summary.add_child(Fiche.words("Vainqueur : votre armée", "section"))
	elif report["winner"] == "defender":
		summary.add_child(Fiche.words("Vainqueur : " + rival, "section"))
	var player: Dictionary = forces["attacker"]
	summary.add_child(Fiche.words("Votre armée", "section"))
	summary.add_child(Fiche.words("%s · %s · %s." % [
		_count_with_label(int(player["survivors"]), "combattant apte", "combattants aptes"),
		_count_with_label(int(player["wounded"]), "blessé", "blessés"),
		_count_with_label(int(player["dead"]), "mort", "morts")]))
	if not battle.get("legacy", false):
		_add_loss_total(summary, rival, forces["defender"])
	summary.add_child(Fiche.words("Butin livré · " + Format.cost(battle["reward"]) if not battle["reward"].is_empty()
		else "Aucun butin"))
	# Expérience du héros : gagnée même en cas de défaite, sans rien perdre.
	var gain: Variant = battle.get("hero_xp")
	if gain is Dictionary and Strategy.HEROES.has(gain.get("hero")):
		var experience := Fiche.words("Expérience · " + Strategy.xp_caption(gain), "body", Fiche.GREEN)
		experience.name = "ExperienceHeros"
		summary.add_child(experience)
	_show_wounded_return(summary, parent, player, battle.get("wounded_return", {}))
	var retry: bool = site == "foret" and report["winner"] == "defender"
	var check := func() -> String: return "" if archived else context.campaigns.order_blocker()
	var finish: Callable = _leave_last_result if archived else context.submit_order.bind(["end_battle"])
	if retry:
		parent.add_child(Fiche.words(TutorialText.RETRY_LANTERNS))
		footer_action(TutorialText.TRAIN_GUARDS, _train_guards.bind(archived), check)
		var back := action_button(parent, "Revenir aux expéditions", finish, false, true)
		back.name = "RetourCombat"
		back.disabled = not check.call().is_empty()
	else:
		var back := footer_action("Revenir aux expéditions", finish, check)
		back.name = "RetourCombat"
	if not check.call().is_empty():
		context.campaigns.add_order_blocker(parent, check.call())


func _show_wounded_return(summary: Container, parent: Container, player: Dictionary, arrival: Variant) -> void:
	var wounded := int(player["wounded"])
	if wounded == 0:
		return
	if arrival is Dictionary and arrival.has("admitted") and arrival.has("waiting"):
		var admitted := int(arrival["admitted"])
		var waiting := int(arrival["waiting"])
		if admitted > 0:
			var source: Dictionary = player["sources"][player["owner"]]
			var name := "Le garde blessé" if wounded == 1 and source["wounded"].has("garde") else "Le blessé"
			var message := name + " a rejoint la population." if admitted == 1 \
				else "%s blessés ont rejoint la population." % Format.troops(admitted)
			summary.add_child(Fiche.words(message))
		if waiting > 0:
			var message := "1 blessé en convalescence. Il rejoindra la population quand une place et des vivres seront disponibles." \
				if waiting == 1 else "%s blessés en convalescence. Ils rejoindront la population quand des places et des vivres seront disponibles." % Format.troops(waiting)
			summary.add_child(Fiche.words(message))
	else:
		var message := "1 blessé de votre armée est rentré." if wounded == 1 else "%s blessés de votre armée sont rentrés." % Format.troops(wounded)
		summary.add_child(Fiche.words(message))
	action_button(parent, "Voir Population", context._select_resource.bind("population"), false, true)


func _count_with_label(count: int, singular: String, plural: String) -> String:
	return "%s %s" % [Format.troops(count), plural if count > 1 else singular]


func _train_guards(archived: bool) -> void:
	if archived:
		close_last_result()
	else:
		context.submit_order(["end_battle"])
	context.city.visit_site("academie", "unités")


func _leave_last_result() -> void:
	close_last_result()
	context.render(false)


func _add_loss_total(parent: Container, camp: String, force: Dictionary) -> void:
	parent.add_child(Fiche.words("%s · %s morts · %s blessés" % [camp, Format.troops(int(force["dead"])), Format.troops(int(force["wounded"]))]))


func add_casualties(parent: Container, camp: String, force: Dictionary) -> void:
	var card := Ui.panel(Ui.box(Fiche.CLEAR, Fiche.RULE, 7, 10, 8))
	parent.add_child(card)
	var content := Ui.stack(4)
	card.add_child(content)
	content.add_child(Fiche.words(camp, "section"))
	_casualty_row(content, "Unité", ["Survivants", "Blessés", "Morts"], Fiche.SECONDARY)
	var source: Dictionary = force["sources"][force["owner"]]
	var units: Dictionary = source["initial"].merged(source["reinforcements"])
	for id in units:
		var unit: Dictionary = Strategy.UNITS.get(id, Catalog.UNITS[id])
		_casualty_row(content, unit["name"], [int(source["survivors"].get(id, 0)),
			int(source["wounded"].get(id, 0)), int(source["dead"].get(id, 0))], Fiche.INK)
	_casualty_row(content, "Total", [int(force["survivors"]), int(force["wounded"]), int(force["dead"])], Fiche.GREEN)


func _casualty_row(parent: Container, unit: String, values: Array, tint: Color) -> void:
	var row := Ui.row(5)
	parent.add_child(row)
	var name_cell := Fiche.words(unit, "caption", tint)
	name_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_cell)
	for value in values:
		var cell := Fiche.words(Format.troops(value) if value is int else str(value), "caption", tint)
		cell.custom_minimum_size.x = 64
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(cell)


func show_siege(id: String, war: Dictionary) -> void:
	var battle: Dictionary = war["battle"]
	context.shell.heading(context.campaigns.war_place(war["target"]), "", "Bataille du siège", Ui.NAV_EMBLEMS["expéditions"])
	var parent: VBoxContainer = context.shell.options
	context.campaigns.show_status(parent, war)
	var forces: Dictionary = battle.get("forces", {})
	var hero_id := ""
	for march: Dictionary in war.get("marches", []):
		if march["seat"] == war["lead"]:
			hero_id = march.get("hero", "")
			break
	# La vallée livre le bilan, tandis qu'en solo l'état complet est disponible.
	var line := Ui.row(8)
	parent.add_child(line)
	for role: String in ["attacker", "defender"]:
		var force: Dictionary = forces.get(role, {})
		var camp: String = context.campaigns.war_camp(force.get("owner", ""))
		var tint := Fiche.GREEN if role == "attacker" else Fiche.GREEN
		var card := Ui.panel(Ui.box(Fiche.CLEAR, Fiche.RULE, 7, 9, 8))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(card)
		var content := Ui.stack(5)
		card.add_child(content)
		content.add_child(Fiche.words("Attaque" if role == "attacker" else "Défense", "caption", tint))
		content.add_child(Fiche.words(camp, "section"))
		var live := _solo_siege_force(id, role) if war["status"] == "besieging" else {}
		var leader: String = live.get("context", {}).get("hero", hero_id if role == "attacker" else "")
		if Strategy.HEROES.has(leader):
			content.add_child(Portraits.icon(leader, 62))
			content.add_child(Fiche.words(Strategy.HEROES[leader]["name"], "caption", Fiche.SECONDARY))
		if not live.is_empty():
			_add_combat_gauges(content, role, camp, Catalog.HEROES.get(leader, {}), tint, _solo_siege_force.bind(id, role))
		var remaining := int(force.get("survivors", 0))
		var engaged := int(force.get("initial", 0)) + int(force.get("reinforcements", 0))
		content.add_child(Fiche.words("%s combattants debout" % Format.troops(remaining), "caption"))
		var gauge := Ui.battle_gauge("Combattants debout · " + camp, tint)
		Fiche.style_progress(gauge, tint)
		gauge.value = 100.0 * float(remaining) / maxi(1, engaged)
		content.add_child(gauge)
	context.campaigns.add_siege_actions(parent, id, war, true)
	show_siege_casualties(parent, battle)


func _solo_siege_force(id: String, role: String) -> Dictionary:
	if context._remote_play:
		return {}
	var atlas: Dictionary = game_world.strategy_data.get(Territory.KEY, {})
	return atlas.get("wars", {}).get(id, {}).get("state", {}).get("battle", {}).get("forces", {}).get(role, {})


func show_siege_casualties(parent: Container, battle: Dictionary) -> void:
	if battle.is_empty():
		return
	parent.add_child(Fiche.rule())
	parent.add_child(Fiche.words("Bilan par provenance", "section"))
	for role: String in ["attacker", "defender"]:
		var force: Dictionary = battle.get("forces", {}).get(role, {})
		for seat: String in force.get("sources", {}):
			var source: Dictionary = force["sources"][seat]
			var contingent := {"owner": seat, "sources": {seat: source}}
			for key: String in ["survivors", "wounded", "dead"]:
				var total := 0
				for count in source[key].values():
					total += int(count)
				contingent[key] = total
			add_casualties(parent, context.campaigns.war_camp(seat), contingent)
