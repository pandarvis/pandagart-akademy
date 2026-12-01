extends RefCounted

const Ui = preload("res://scripts/ui.gd")
const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Portraits = preload("res://scripts/hero_portraits.gd")
const HeroGallery = preload("res://scripts/hero_gallery.gd")

var market_city := "aube"
var _good := "bois"
var _quantity := 1
var _reinforcements_open := false
var _deployment := {}
var _hero_gallery: HeroGallery
var _hero_page := ""
var _choosing_hero := false
var _requested_hero := ""
var _host: Control


func _init(host: Control) -> void:
	_host = host


func _world() -> World:
	return _host.world


func academy_tabs() -> void:
	_choose_row(_host._options, {"bâtiment": "Bâtiment", "héros": "Héros", "unités": "Unités"},
		_host.academy_mode, _select_academy_tab)


func _select_academy_tab(tab: String) -> void:
	_host.academy_mode = tab
	_host._feedback = ""
	_host._render(false)


func show_heroes() -> void:
	_add_hero_choice(_host._options, "Ouvrir la galerie des héros", false)


func _add_hero_choice(parent: Container, caption: String, choosing: bool) -> void:
	var id := Strategy.selected_hero(_world())
	var hero: Dictionary = Catalog.HEROES.get(id, {})
	var row := Ui.row(10)
	parent.add_child(row)
	if not id.is_empty():
		var portrait := Ui.texture_icon(Portraits.texture_for(id), 62)
		portrait.name = "PortraitChef"
		portrait.accessibility_name = hero["name"]
		row.add_child(portrait)
	var words := Ui.stack(4)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	words.add_child(Ui.label(hero.get("name", "Héros à former"), 24, Ui.TEXT, true, true))
	if not choosing and not id.is_empty():
		words.add_child(Ui.label(Strategy.hero_status(_world(), id)["message"], 14, Ui.MOSS, false, true))
	var open := Ui.button(caption)
	open.pressed.connect(_open_hero_gallery.bind(choosing))
	words.add_child(open)


func _open_hero_gallery(choosing: bool) -> void:
	if _hero_gallery == null:
		_hero_gallery = HeroGallery.new()
		_host.add_child(_hero_gallery)
		_hero_gallery.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_hero_gallery.hero_opened.connect(_open_hero_detail)
		_hero_gallery.back_requested.connect(_back_from_heroes)
	_choosing_hero = choosing
	_hero_page = ""
	_host._feedback = ""
	_host._render(true)


func _open_hero_detail(id: String) -> void:
	_hero_page = id
	_host._feedback = ""
	_host._render(true)


func _back_from_heroes() -> void:
	if _hero_page.is_empty():
		close_hero_gallery()
	else:
		_hero_page = ""
	_host._feedback = ""
	_host._render(true)


func close_hero_gallery() -> void:
	if _hero_gallery == null:
		return
	_host.remove_child(_hero_gallery)
	_hero_gallery.queue_free()
	_hero_gallery = null
	_requested_hero = ""
	_host._frame.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if _host._sheet.visible:
		_host._sheet.surface.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED


func refresh_hero_gallery() -> void:
	if _hero_gallery == null:
		return
	var selected := Strategy.selected_hero(_world())
	if not _requested_hero.is_empty() and _requested_hero == selected:
		close_hero_gallery()
		return
	if not _requested_hero.is_empty() and _host._remote_play and _host._valley.state != "connected":
		_host._feedback = _host._valley.message
		_host._order_failed = true
	if _host._order_failed:
		_requested_hero = ""
	_host._frame.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_host._sheet.surface.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	var footer := _hero_gallery.display(_hero_page, selected, _choosing_hero, _host._academy_workshop.show_hero_equipment)
	if not _hero_page.is_empty():
		_hero_actions(footer, _hero_page)


func _hero_actions(footer: VBoxContainer, id: String) -> void:
	if not Strategy.HEROES.has(id):
		footer.add_child(Ui.label("Réservé aux Royaumes humains", 16, Ui.MUTED, false, true))
		return
	if not _host._feedback.is_empty():
		footer.add_child(Ui.label(_host._feedback, 15, Ui.ALERT if _host._order_failed else Ui.MOSS, false, true))
	var state := Strategy.hero_status(_world(), id)
	var spec: Dictionary = Strategy.HEROES[id]
	var first_name := String(spec["name"]).get_slice(" ", 0)
	if state["selected"]:
		footer.add_child(Ui.label(state["message"], 16, Ui.MOSS, false, true))
		if _choosing_hero:
			var keep := Ui.button("Garder " + first_name, true)
			footer.add_child(keep)
			keep.pressed.connect(func() -> void:
				close_hero_gallery()
				_host._render(true))
	elif state["trained"]:
		var deploy := Ui.button("Choisir " + first_name, true)
		deploy.disabled = not state["can_select"] or not _requested_hero.is_empty()
		footer.add_child(deploy)
		deploy.pressed.connect(func() -> void:
			if _choosing_hero:
				_requested_hero = id
			_host._apply(["select_hero", id]))
		if not state["can_select"]:
			footer.add_child(Ui.label(state["message"], 14, Ui.MUTED, false, true))
	elif state["training"]:
		_countdown(footer, "Formation", state["due_at"])
	else:
		_host._priced_action(footer, "Former " + first_name, spec["cost"], state["seconds"],
			["train_hero", id], _hero_blocker.bind(id), "La formation du héros commence.")


func _hero_blocker(id: String) -> String:
	var state := Strategy.hero_status(_world(), id)
	return "" if state["can_train"] else state["message"]


func show_units() -> void:
	var world := _world()
	for id in Strategy.UNITS:
		var spec: Dictionary = Strategy.UNITS[id]
		var state := Strategy.unit_status(world, id)
		_host._options.add_child(Ui.rule())
		var details := "%s · %s dans la troupe. %s" % [spec["role"], state["count"], spec["description"]]
		var entry: VBoxContainer = _host._entry(spec["name"], details, "cité")
		if state["training"]:
			_countdown(entry, "Recrutement", state["due_at"])
		else:
			_host._priced_action(entry, "Recruter un " + spec["name"].to_lower(), spec["cost"], state["seconds"],
				["train_unit", id], _unit_blocker.bind(id), "Le recrutement a commencé.")


func _unit_blocker(id: String) -> String:
	var state := Strategy.unit_status(_world(), id)
	return "" if state["can_train"] else state["message"]


func select_market_city(city: String) -> void:
	market_city = city
	_host._feedback = ""
	_host._render(false)


func add_market_link(parent: Container, city: String, caption := "Ouvrir le marché") -> void:
	var link := Ui.button(caption, true, "marché")
	parent.add_child(link)
	link.pressed.connect(func() -> void:
		market_city = city
		_host._select_view("marché"))


func show_market() -> void:
	var world := _world()
	var parent: VBoxContainer = _host._options
	_host._heading("Marché", "")
	var kingdoms: Dictionary = _host._territory_map()["kingdoms"]
	var destinations := OptionButton.new()
	destinations.name = "DestinationMarche"
	destinations.accessibility_name = "Destination du marché"
	destinations.custom_minimum_size.y = 46
	destinations.fit_to_longest_item = false
	destinations.clip_text = true
	destinations.add_theme_font_size_override("font_size", 14)
	destinations.add_theme_constant_override("icon_max_width", 20)
	var popup := destinations.get_popup()
	popup.add_theme_font_size_override("font_size", 14)
	popup.add_theme_constant_override("v_separation", 14)
	popup.add_theme_constant_override("icon_max_width", 20)
	popup.add_theme_stylebox_override("panel", Ui.box(Ui.SURFACE, Ui.EDGE, 10, 8, 8))
	for city: String in Strategy.CITIES:
		var destination: Dictionary = Strategy.CITIES[city]
		var bot: Dictionary = kingdoms.get(destination["tile"], {})
		if bot.is_empty():
			destinations.add_icon_item(Ui.NAV_EMBLEMS["marché"], "%s · Comptoir" % destination["name"])
		else:
			var faction: Dictionary = Ui.BOT_FACTIONS[bot["faction"]]
			var caption := "%s · %s · %s" % [bot["name"], faction["name"], world.resource_name(bot["specialty"])]
			destinations.add_icon_item(faction["emblem"], caption)
		var index := destinations.item_count - 1
		destinations.set_item_metadata(index, city)
		if city == market_city:
			destinations.select(index)
	destinations.item_selected.connect(func(index: int) -> void: select_market_city(destinations.get_item_metadata(index)))
	parent.add_child(destinations)
	var demand_hint := Ui.label("Marchandises recherchées · prix de vente par unité", 14, Ui.GOLD, false, true)
	parent.add_child(demand_hint)
	var goods := GridContainer.new()
	goods.columns = 2
	goods.add_theme_constant_override("h_separation", 6)
	goods.add_theme_constant_override("v_separation", 5)
	parent.add_child(goods)
	var choices := {}
	for id: String in Strategy.MARKET_GOODS:
		var choice := Ui.button(world.resource_name(id), id == _good)
		choice.icon = Ui.RESOURCE_EMBLEMS[id]
		choice.add_theme_constant_override("icon_max_width", 19)
		choice.add_theme_font_size_override("font_size", 14)
		if id != _good and Strategy.trade_quote(world, market_city, id)["balance"] < 0:
			Ui.button_surfaces(choice, Ui.box(Color("#3d453f"), Color("#d5bb898f"), 12, 9, 8),
				Ui.box(Color("#46504a"), Ui.GOLD, 12, 9, 8))
		choice.name = "Marchandise_" + id
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		goods.add_child(choice)
		choice.pressed.connect(_choose_good.bind(id))
		choices[id] = choice
	var count := Ui.row(6)
	parent.add_child(count)
	var caption := Ui.label("%s unité%s" % [_quantity, "s" if _quantity > 1 else ""], 16)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count.add_child(caption)
	var lower := Ui.button("−")
	var higher := Ui.button("+")
	for button in [lower, higher]:
		button.custom_minimum_size.x = 48
		count.add_child(button)
	lower.accessibility_name = "Réduire la quantité"
	higher.accessibility_name = "Augmenter la quantité"
	lower.pressed.connect(_adjust_quantity.bind(-1))
	higher.pressed.connect(_adjust_quantity.bind(1))
	var market_status := Ui.label("", 14, Ui.MUTED, false, true)
	parent.add_child(market_status)
	var terms := Ui.label("", 14, Ui.MOSS, false, true)
	parent.add_child(terms)
	var actions := Ui.row(6)
	parent.add_child(actions)
	var buy := Ui.button("Acheter", true)
	var sell := Ui.button("Vendre", true)
	for button in [buy, sell]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(button)
	buy.pressed.connect(_send_trade.bind("buy"))
	sell.pressed.connect(_send_trade.bind("sell"))
	var warning := Ui.label("", 13, Ui.ALERT, false, true)
	parent.add_child(warning)
	_host._live_updates.append(func() -> void:
		var quote := Strategy.trade_quote(world, market_city, _good, _quantity)
		var has_deficit := false
		for id: String in choices:
			var offer := quote if id == _good else Strategy.trade_quote(world, market_city, id)
			var sought: bool = offer["balance"] < 0
			var choice: Button = choices[id]
			var name := world.resource_name(id)
			choice.text = "%s · %s écus" % [name, offer["sell"]] if sought else name
			choice.accessibility_name = "%s, Recherché, %s écus à la vente" % [name, offer["sell"]] if sought else name
			has_deficit = has_deficit or sought
		demand_hint.visible = has_deficit
		lower.disabled = _quantity <= 1
		higher.disabled = _quantity >= int(quote["capacity"])
		buy.disabled = quote["max_buy"] < _quantity
		sell.disabled = quote["max_sell"] < _quantity
		market_status.text = "Stock %s · Demande %s · Frais %s %%" % [quote["stock"], quote["demand"], roundi(quote["tax"] * 100.0)]
		terms.text = "Achat %s écus · Vente %s écus · %s de trajet" % [quote["buy_total"], quote["sell_total"], _host._duration(quote["seconds"])]
		var reason: String = quote["message"]
		if reason.is_empty() and buy.disabled and world.resources["ecus"] < quote["buy_total"]:
			reason = "Vendez des marchandises pour obtenir des écus."
		warning.text = reason
		warning.visible = not reason.is_empty())
	for trip in world.strategy_data["shipments"]:
		parent.add_child(Ui.rule())
		var city: String = Strategy.CITIES[trip["city"]]["name"]
		var label := "Achat" if trip["side"] == "buy" else "Vente"
		_countdown(parent, "%s à %s · %s %s" % [label, city, trip["quantity"],
			world.resource_name(trip["good"]).to_lower()], trip["due_at"])


func _choose_good(good: String) -> void:
	_good = good
	_host._feedback = ""
	_host._render(true)


func _adjust_quantity(amount: int) -> void:
	var quote := Strategy.trade_quote(_world(), market_city, _good, _quantity)
	_quantity = clampi(_quantity + amount, 1, int(quote["capacity"]))
	_host._feedback = ""
	_host._render(true)


func _send_trade(side: String) -> void:
	_host._apply(["trade", market_city, _good, side, _quantity])


func has_battle() -> bool:
	return not Strategy.battle(_world()).is_empty()


func add_battle_entry(site: String) -> void:
	var world := _world()
	var encounter: Dictionary = Strategy.ENCOUNTERS[site]
	var hero := Strategy.selected_hero(world)
	var parent: VBoxContainer = _host._options
	_host._entry(encounter["enemy"], _unit_list(encounter["units"]), "expéditions")
	parent.add_child(Ui.label("Butin · " + _host._cost(world.expedition_reward(site)), 14, Ui.MOSS, false, true))
	parent.add_child(Ui.rule())
	parent.add_child(Ui.label("Votre armée", 27, Ui.TEXT, true))
	_add_hero_choice(parent, "Choisir un héros" if hero.is_empty() else "Changer de héros", true)
	var selection := Strategy.army(world)
	for id in selection:
		if int(selection[id]) > 0:
			var maximum := int(selection[id])
			selection[id] = mini(int(_deployment.get(id, maximum)), maximum)
			_deployment_row(parent, selection, id, maximum)
	var blocker := func() -> String:
		var message := Strategy.battle_blocker(_world(), site)
		if message.is_empty() and not selection.values().any(func(count: int) -> bool: return count > 0):
			return "Choisissez au moins une unité."
		return message
	_host._priced_action(parent, "Engager le combat", world.expedition_cost(site), 0,
		["start_battle", site, selection], blocker, "")


func _deployment_row(parent: Container, selection: Dictionary, id: String, maximum: int) -> void:
	var row := Ui.row(5)
	parent.add_child(row)
	var title := Ui.label(Strategy.UNITS[id]["name"], 15, Ui.TEXT, false, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var less := Ui.button("−")
	less.name = "Retirer_" + id
	less.accessibility_name = "Retirer une unité · " + title.text
	row.add_child(less)
	var count := Ui.label("", 15, Ui.GOLD)
	count.custom_minimum_size.x = 32
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(count)
	var more := Ui.button("+")
	more.accessibility_name = "Ajouter une unité · " + title.text
	row.add_child(more)
	var adjust := func(change: int) -> void:
		var chosen := clampi(int(selection[id]) + change, 0, maximum)
		selection[id] = chosen
		_deployment[id] = chosen
		count.text = "%s / %s" % [chosen, maximum]
		less.disabled = chosen == 0
		more.disabled = chosen == maximum
		_host._update_live()
	less.pressed.connect(adjust.bind(-1))
	more.pressed.connect(adjust.bind(1))
	count.text = "%s / %s" % [selection[id], maximum]
	less.disabled = selection[id] == 0
	more.disabled = selection[id] == maximum


func show_battle() -> void:
	var battle := Strategy.battle(_world())
	_deployment.clear()
	var site: String = battle["site"]
	var parent: VBoxContainer = _host._options
	if battle.has("report"):
		_show_battle_report(parent, site, battle)
		return

	_host._heading(World.EXPEDITIONS[site]["name"], "Bataille en cours")
	var state: Dictionary = battle["state"]
	var line := Ui.row(8)
	parent.add_child(line)
	_battle_force(line, "attacker", "Votre armée", state["forces"]["attacker"], Ui.MOSS)
	_battle_force(line, "defender", Strategy.ENCOUNTERS[site]["enemy"], state["forces"]["defender"], Ui.ALERT)

	parent.add_child(Ui.label("Dernières frappes", 18, Ui.TEXT, true))
	var log := Ui.label("", 14, Ui.MUTED, false, true)
	log.name = "JournalBataille"
	parent.add_child(log)
	_host._live_updates.append(func() -> void:
		log.text = _battle_log(Strategy.battle(_world()), site))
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
	_host._live_updates.append(func() -> void:
		var current: Dictionary = Strategy.battle(_world())["state"]["forces"][role]
		initiative.value = 100.0 * float(current["initiative"]) / Battle.INITIATIVE_LIMIT
		if charge != null:
			charge.value = 100.0 * float(current["hero_charge"]) / (int(active["recharge"]["max"]) * Battle.BASE_TURN_MS)
		var source: Dictionary = current["sources"][current["owner"]]
		var units: Dictionary = source["initial"].merged(source["reinforcements"])
		for id in units:
			units[id] = int(source["survivors"].get(id, 0))
		counts.text = _unit_list(units, "\n"))


func _unit_list(units: Dictionary, separator := " · ") -> String:
	var entries := PackedStringArray()
	for id in Catalog.UNITS:
		if units.has(id):
			var unit: Dictionary = Strategy.UNITS.get(id, Catalog.UNITS[id])
			entries.append("%s × %s" % [int(units[id]), unit["name"]])
	return separator.join(entries)


func _battle_log(battle: Dictionary, site: String) -> String:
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
	var stock := Strategy.army(_world())
	var available := stock.values().any(func(count: int) -> bool: return count > 0)
	var toggle := Ui.button("Masquer les renforts" if _reinforcements_open and available else "Envoyer des renforts", true)
	toggle.disabled = not available
	toggle.pressed.connect(func() -> void:
		_reinforcements_open = not _reinforcements_open
		_host._render(true))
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
	_host._apply(["battle_reinforce", id, count])


func _show_battle_report(parent: Container, site: String, battle: Dictionary) -> void:
	_reinforcements_open = false
	var report: Dictionary = battle["report"]
	var verdict := "Bataille indécise"
	match report["winner"]:
		"attacker": verdict = "Victoire"
		"defender": verdict = "Défaite"
	var title := "Ancienne expédition close" if battle.get("legacy", false) and report["winner"] == "" else verdict
	var duration: String = _host._duration(ceili(float(report["duration_seconds"])))
	_host._heading(World.EXPEDITIONS[site]["name"], title if battle.get("legacy", false) else title + " · " + duration)
	var forces: Dictionary = report["forces"]
	_add_casualties(parent, "Votre armée", forces["attacker"])
	if not battle.get("legacy", false):
		_add_casualties(parent, Strategy.ENCOUNTERS[site]["enemy"], forces["defender"])
	parent.add_child(Ui.label("Butin livré · " + _host._cost(battle["reward"]) if not battle["reward"].is_empty()
		else "Aucun butin", 15, Ui.MOSS, false, true))
	var finish := Ui.button("Revenir aux expéditions", true)
	finish.pressed.connect(_host._apply.bind(["end_battle"]))
	parent.add_child(finish)


func _add_casualties(parent: Container, camp: String, force: Dictionary) -> void:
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


func _choose_row(parent: Container, values: Dictionary, active: String, select: Callable) -> void:
	var row := Ui.row(5)
	parent.add_child(row)
	for id in values:
		var button := Ui.button(values[id], id == active)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 14)
		row.add_child(button)
		button.pressed.connect(select.bind(id))


func _countdown(parent: Container, title: String, end: int) -> void:
	var line := Ui.label("", 14, Ui.MOSS, false, true)
	parent.add_child(line)
	_host._live_updates.append(func() -> void:
		line.text = "%s · %s" % [title, _host._duration(end - _world().now)])


