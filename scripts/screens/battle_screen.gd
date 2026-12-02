extends "res://scripts/screens/screen.gd"

const Strategy = preload("res://scripts/strategy.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const ArmyStats = preload("res://scripts/army_stats.gd")
const Portraits = preload("res://scripts/hero_portraits.gd")
const Format = preload("res://scripts/ui_format.gd")


var _reinforcements_open := false


func has_battle() -> bool:
	return not Strategy.battle(game_world).is_empty()


func refresh() -> void:
	var battle := Strategy.battle(game_world)
	context.expedition._deployment.clear()
	var site: String = battle["site"]
	var parent: VBoxContainer = context.shell.options
	if battle.has("report"):
		_show_battle_report(parent, site, battle)
		return

	context.shell.heading(World.EXPEDITIONS[site]["name"], "Bataille en cours")
	var state: Dictionary = battle["state"]
	var line := Ui.row(8)
	parent.add_child(line)
	_battle_force(line, "attacker", "Votre armée", state["forces"]["attacker"], Ui.MOSS)
	_battle_force(line, "defender", Strategy.ENCOUNTERS[site]["enemy"], state["forces"]["defender"], Ui.ALERT)

	parent.add_child(Ui.label("Dernières frappes", 18, Ui.TEXT, true))
	var log := Ui.label("", 14, Ui.MUTED, false, true)
	log.name = "JournalBataille"
	parent.add_child(log)
	context.live_updates.append(func() -> void:
		log.text = _battle_log(Strategy.battle(game_world), site))
	_show_reinforcements(parent)


func _battle_force(parent: Container, role: String, camp: String, force: Dictionary, tint: Color) -> void:
	var card := Ui.panel(Ui.box(Ui.PANEL, Ui.LINE, 10, 9, 8))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	var column := Ui.stack(4)
	card.add_child(column)
	var caption := Ui.label(camp, 13, tint, false, true)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(caption)
	var hero_id: String = force["context"].get("hero", "")
	var hero: Dictionary = Catalog.HEROES.get(hero_id, {})
	var portrait := Ui.texture_icon(Ui.image("expéditions") if hero.is_empty() else Portraits.texture_for(hero_id), 56)
	portrait.name = "Portrait_" + role
	portrait.accessibility_name = hero.get("name", camp)
	column.add_child(portrait)
	var leader := Ui.label(hero.get("name", "Sans héros"), 18, Ui.TEXT, true, true)
	leader.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(leader)
	var current_force := func() -> Dictionary:
		return Strategy.battle(game_world).get("state", {}).get("forces", {}).get(role, {})
	_add_combat_gauges(column, role, camp, hero, tint, current_force)
	column.add_child(Ui.rule())
	var counts := Ui.label("", 14, Ui.TEXT, false, true)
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
	parent.add_child(Ui.label("Prochaine frappe", 13, Ui.TEXT, false, true))
	var initiative := Ui.battle_gauge("Prochaine frappe · " + camp, tint)
	initiative.name = "Initiative_" + role
	initiative.step = 0.0
	parent.add_child(initiative)
	var active: Dictionary = hero.get("active", {})
	var charge: ProgressBar
	var ready: Label
	if not active.is_empty():
		var caption := "Pouvoir de %s" % hero["name"]
		parent.add_child(Ui.label(caption, 13, Ui.TEXT, false, true))
		charge = Ui.battle_gauge(caption, Ui.GOLD)
		charge.name = "Capacite_" + role
		charge.step = 0.0
		charge.tooltip_text = "%s · %s" % [active["name"], active["description"]]
		parent.add_child(charge)
		ready = Ui.label("se déclenche à la prochaine frappe", 12, Ui.GOLD, false, true)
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
			entries.append("%s × %s" % [int(units[id]), unit["name"]])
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
			actions.append("frappe" if losses == 0 else "frappe · %s hors de combat" % losses)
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
	var caption := "Masquer les renforts" if _reinforcements_open else "Envoyer des renforts"
	if reserve > 0:
		caption += " · %s en réserve" % reserve
	var toggle := action_button(parent, caption, _toggle_reinforcements, true)
	var blocker: String = context.campaigns.order_blocker()
	toggle.disabled = reserve == 0 or not blocker.is_empty()
	if not blocker.is_empty():
		context.campaigns.add_order_blocker(parent, blocker)
	elif reserve == 0:
		context.campaigns.add_empty_reserve(parent)
	else:
		parent.add_child(Ui.label("Les troupes choisies rejoignent immédiatement votre armée.", 14, Ui.MUTED, false, true))
	if toggle.disabled or not _reinforcements_open:
		return
	for id in Strategy.UNITS:
		var count := mini(int(stock[id]), ArmyStats.MAX_UNIT_COUNT)
		if count <= 0:
			continue
		var row := Ui.row(7)
		parent.add_child(row)
		var title := Ui.label(Strategy.UNITS[id]["name"], 15, Ui.TEXT, false, true)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(title)
		var send := Ui.button("Envoyer %s" % count)
		send.accessibility_name = "Envoyer %s en renfort · %s" % [count, title.text]
		send.pressed.connect(_send_reinforcements.bind(id, count))
		row.add_child(send)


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


func _show_battle_report(parent: Container, site: String, battle: Dictionary) -> void:
	_reinforcements_open = false
	var report: Dictionary = battle["report"]
	var verdict := "Bataille indécise"
	match report["winner"]:
		"attacker": verdict = "Victoire"
		"defender": verdict = "Défaite"
	var title := "Ancienne expédition close" if battle.get("legacy", false) and report["winner"] == "" else verdict
	var duration: String = Format.duration(ceili(float(report["duration_seconds"])))
	context.shell.heading(World.EXPEDITIONS[site]["name"], title if battle.get("legacy", false) else title + " · " + duration)
	var parchment := Ui.panel(Ui.parchment(24, 15))
	parent.add_child(parchment)
	var summary := Ui.stack(5)
	parchment.add_child(summary)
	var forces: Dictionary = report["forces"]
	var rival: String = Strategy.ENCOUNTERS[site]["enemy"]
	if report["winner"] == "attacker":
		summary.add_child(Ui.label("Vainqueur : votre armée", 20, Ui.INK, true, true))
	elif report["winner"] == "defender":
		summary.add_child(Ui.label("Vainqueur : " + rival, 20, Ui.INK, true, true))
	_add_loss_total(summary, "Votre armée", forces["attacker"])
	if not battle.get("legacy", false):
		_add_loss_total(summary, rival, forces["defender"])
	summary.add_child(Ui.label("Butin livré · " + Format.cost(battle["reward"]) if not battle["reward"].is_empty()
		else "Aucun butin", 15, Ui.INK, false, true))
	var wounded := int(forces["attacker"]["wounded"])
	var returned := "%s blessés de votre armée sont rentrés." % wounded
	if wounded == 1:
		returned = "1 blessé de votre armée est rentré."
	elif wounded == 0:
		returned = "Aucun blessé à ramener."
	summary.add_child(Ui.label(returned, 15, Ui.INK, false, true))
	var blocker: String = context.campaigns.order_blocker()
	if not blocker.is_empty():
		context.campaigns.add_order_blocker(parent, blocker)
	var finish := Ui.button("Revenir aux expéditions", true)
	finish.disabled = not blocker.is_empty()
	finish.pressed.connect(context.submit_order.bind(["end_battle"]))
	parent.add_child(finish)


func _add_loss_total(parent: Container, camp: String, force: Dictionary) -> void:
	parent.add_child(Ui.label("%s · %s morts · %s blessés" % [camp, force["dead"], force["wounded"]],
		15, Ui.INK, false, true))


func add_casualties(parent: Container, camp: String, force: Dictionary) -> void:
	var card := Ui.panel(Ui.box(Ui.PANEL, Ui.LINE, 10, 10, 8))
	parent.add_child(card)
	var content := Ui.stack(4)
	card.add_child(content)
	content.add_child(Ui.label(camp, 19, Ui.TEXT, true, true))
	_casualty_row(content, "Unité", ["Survivants", "Blessés", "Morts"], Ui.MUTED)
	var source: Dictionary = force["sources"][force["owner"]]
	var units: Dictionary = source["initial"].merged(source["reinforcements"])
	for id in units:
		var unit: Dictionary = Strategy.UNITS.get(id, Catalog.UNITS[id])
		_casualty_row(content, unit["name"], [int(source["survivors"].get(id, 0)),
			int(source["wounded"].get(id, 0)), int(source["dead"].get(id, 0))], Ui.TEXT)
	_casualty_row(content, "Total", [int(force["survivors"]), int(force["wounded"]), int(force["dead"])], Ui.MOSS)


func _casualty_row(parent: Container, unit: String, values: Array, tint: Color) -> void:
	var row := Ui.row(5)
	parent.add_child(row)
	var name_cell := Ui.label(unit, 14, tint, false, true)
	name_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_cell)
	for value in values:
		var cell := Ui.label(str(value), 13, tint)
		cell.custom_minimum_size.x = 64
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(cell)


func show_siege(id: String, war: Dictionary) -> void:
	var battle: Dictionary = war["battle"]
	context.shell.heading(context.campaigns.war_place(war["target"]), "Bataille du siège")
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
		var tint := Ui.GOLD if role == "attacker" else Ui.MOSS
		var card := Ui.panel(Ui.box(Ui.PANEL, Ui.LINE, 10, 9, 8))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(card)
		var content := Ui.stack(5)
		card.add_child(content)
		content.add_child(Ui.label("Attaque" if role == "attacker" else "Défense", 13, tint))
		content.add_child(Ui.label(camp, 21, Ui.TEXT, true, true))
		var live := _solo_siege_force(id, role) if war["status"] == "besieging" else {}
		var leader: String = live.get("context", {}).get("hero", hero_id if role == "attacker" else "")
		if Strategy.HEROES.has(leader):
			content.add_child(Ui.texture_icon(Portraits.texture_for(leader), 62))
			content.add_child(Ui.label(Strategy.HEROES[leader]["name"], 14, Ui.MUTED, false, true))
		if not live.is_empty():
			_add_combat_gauges(content, role, camp, Catalog.HEROES.get(leader, {}), tint, _solo_siege_force.bind(id, role))
		var remaining := int(force.get("survivors", 0))
		var engaged := int(force.get("initial", 0)) + int(force.get("reinforcements", 0))
		content.add_child(Ui.label("%s combattants debout" % remaining, 14, Ui.TEXT, false, true))
		var gauge := Ui.battle_gauge("Combattants debout · " + camp, tint)
		gauge.value = 100.0 * float(remaining) / maxi(1, engaged)
		content.add_child(gauge)
	context.campaigns.add_siege_actions(parent, id, war)
	show_siege_casualties(parent, battle)


func _solo_siege_force(id: String, role: String) -> Dictionary:
	if context._remote_play:
		return {}
	var atlas: Dictionary = game_world.strategy_data.get(Territory.KEY, {})
	return atlas.get("wars", {}).get(id, {}).get("state", {}).get("battle", {}).get("forces", {}).get(role, {})


func show_siege_casualties(parent: Container, battle: Dictionary) -> void:
	if battle.is_empty():
		return
	parent.add_child(Ui.rule())
	parent.add_child(Ui.label("Bilan par provenance", 21, Ui.TEXT, true))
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
