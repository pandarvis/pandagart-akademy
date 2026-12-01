extends "res://scripts/screens/screen.gd"

const Strategy = preload("res://scripts/strategy.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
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
	var portrait := Ui.texture_icon(Ui.image("expéditions") if hero.is_empty() else Portraits.texture_for(hero_id), 68)
	portrait.name = "Portrait_" + role
	portrait.accessibility_name = hero.get("name", camp)
	column.add_child(portrait)
	var leader := Ui.label(hero.get("name", "Sans héros"), 18, Ui.TEXT, true, true)
	leader.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(leader)
	column.add_child(Ui.label("Initiative", 13, Ui.MUTED))
	var initiative := Ui.battle_gauge("Initiative · " + camp, tint)
	initiative.name = "Initiative_" + role
	column.add_child(initiative)
	var active: Dictionary = hero.get("active", {})
	var charge: ProgressBar
	var ability := Ui.stack(4)
	column.add_child(ability)
	if not active.is_empty():
		ability.add_child(Ui.label(active["name"], 13, Ui.TEXT, false, true))
		charge = Ui.battle_gauge(active["name"] + " · " + camp, Ui.GOLD)
		charge.name = "Capacite_" + role
		charge.tooltip_text = active["description"]
		ability.add_child(charge)
	else:
		# Réserve la hauteur de la capacité pour aligner les deux listes d’unités.
		ability.custom_minimum_size.y = 28
	column.add_child(Ui.rule())
	var counts := Ui.label("", 14, Ui.TEXT, false, true)
	column.add_child(counts)
	context.live_updates.append(func() -> void:
		var current: Dictionary = Strategy.battle(game_world)["state"]["forces"][role]
		initiative.value = 100.0 * float(current["initiative"]) / Battle.INITIATIVE_LIMIT
		if charge != null:
			charge.value = 100.0 * float(current["hero_charge"]) / (int(active["recharge"]["max"]) * Battle.BASE_TURN_MS)
		var source: Dictionary = current["sources"][current["owner"]]
		var units: Dictionary = source["initial"].merged(source["reinforcements"])
		for id in units:
			units[id] = int(source["survivors"].get(id, 0))
		counts.text = unit_list(units, "\n"))


func unit_list(units: Dictionary, separator := " · ") -> String:
	var entries := PackedStringArray()
	for id in Catalog.UNITS:
		if units.has(id):
			var unit: Dictionary = Strategy.UNITS.get(id, Catalog.UNITS[id])
			entries.append("%s × %s" % [int(units[id]), unit["name"]])
	return separator.join(entries)


func _battle_log(battle: Dictionary, site: String) -> String:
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
	var available := stock.values().any(func(count: int) -> bool: return count > 0)
	var toggle := Ui.button("Masquer les renforts" if _reinforcements_open and available else "Envoyer des renforts", true)
	toggle.disabled = not available
	toggle.pressed.connect(func() -> void:
		_reinforcements_open = not _reinforcements_open
		context.render(true))
	parent.add_child(toggle)
	if not available:
		parent.add_child(Ui.label("Aucune unité en réserve.", 13, Ui.MUTED))
	elif _reinforcements_open:
		for id in Strategy.UNITS:
			var count := int(stock[id])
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


func _send_reinforcements(id: String, count: int) -> void:
	_reinforcements_open = false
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
	var forces: Dictionary = report["forces"]
	add_casualties(parent, "Votre armée", forces["attacker"])
	if not battle.get("legacy", false):
		add_casualties(parent, Strategy.ENCOUNTERS[site]["enemy"], forces["defender"])
	parent.add_child(Ui.label("Butin livré · " + Format.cost(battle["reward"]) if not battle["reward"].is_empty()
		else "Aucun butin", 15, Ui.MOSS, false, true))
	var finish := Ui.button("Revenir aux expéditions", true)
	finish.pressed.connect(context.submit_order.bind(["end_battle"]))
	parent.add_child(finish)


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
	# The snapshot carries the battle's report. Display live survivor totals as the report updates.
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
		var leader := hero_id if role == "attacker" else ""
		if Strategy.HEROES.has(leader):
			content.add_child(Ui.texture_icon(Portraits.texture_for(leader), 62))
			content.add_child(Ui.label(Strategy.HEROES[leader]["name"], 14, Ui.MUTED, false, true))
		var remaining := int(force.get("survivors", 0))
		var engaged := int(force.get("initial", 0)) + int(force.get("reinforcements", 0))
		content.add_child(Ui.label("%s combattants debout" % remaining, 14, Ui.TEXT, false, true))
		var gauge := Ui.battle_gauge("Combattants debout · " + camp, tint)
		gauge.value = 100.0 * float(remaining) / maxi(1, engaged)
		content.add_child(gauge)
	context.campaigns.add_siege_actions(parent, id, war)
	show_siege_casualties(parent, battle)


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
