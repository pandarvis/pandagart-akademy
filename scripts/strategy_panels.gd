extends RefCounted

const Ui = preload("res://scripts/ui.gd")
const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Combat = preload("res://scripts/combat.gd")

var market_city := "aube"
var _good := "bois"
var _quantity := 1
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
	var world := _world()
	for id in Strategy.HEROES:
		var spec: Dictionary = Strategy.HEROES[id]
		var state := Strategy.hero_status(world, id)
		_host._options.add_child(Ui.rule())
		var details := "%s · %s" % [spec["role"], spec["description"]]
		var entry: VBoxContainer = _host._entry(spec["name"], details, "academie")
		if state["selected"]:
			entry.add_child(Ui.label("À la tête de la troupe", 14, Ui.MOSS))
		elif state["trained"]:
			var deploy := Ui.button("Choisir " + String(spec["name"]).get_slice(" ", 0))
			entry.add_child(deploy)
			deploy.pressed.connect(_host._apply.bind(["select_hero", id]))
		elif state["training"]:
			_countdown(entry, "Formation", state["due_at"])
		else:
			_host._priced_action(entry, "Former " + String(spec["name"]).get_slice(" ", 0), spec["cost"], state["seconds"],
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


func add_market_link(parent: Container, city: String) -> void:
	var link := Ui.button("Ouvrir le marché", true)
	parent.add_child(link)
	link.pressed.connect(func() -> void:
		market_city = city
		_host._select_view("marché"))


func show_market() -> void:
	var world := _world()
	var parent: VBoxContainer = _host._options
	_host._heading("Marché", "Le prix et le délai dépendent de la cité choisie.")
	_choose_row(parent, {"aube": "Clairval", "cendres": "Cendrecime"}, market_city, select_market_city)
	var goods := GridContainer.new()
	goods.columns = 2
	goods.add_theme_constant_override("h_separation", 6)
	goods.add_theme_constant_override("v_separation", 5)
	parent.add_child(goods)
	for id in Strategy.TRADE_GOODS:
		var choice := Ui.button(World.RESOURCE_NAMES[id], id == _good, id)
		choice.name = "Marchandise_" + id
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		goods.add_child(choice)
		choice.pressed.connect(_choose_good.bind(id))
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
			World.RESOURCE_NAMES[trip["good"]].to_lower()], trip["due_at"])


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
	return Combat.state_valid(_world().strategy_data.get("combat", {}))


func add_battle_entry(site: String) -> void:
	var world := _world()
	var recruit := Strategy.selected_hero(world)
	var names := ""
	if not recruit.is_empty():
		names = Strategy.HEROES[recruit]["name"]
	var detail: String = names if not names.is_empty() else "Formez un héros à l’académie."
	var entry: VBoxContainer = _host._entry("Rencontre tactique", detail, "expéditions")
	var ranks := Strategy.army(world)
	var troops: PackedStringArray = []
	for id in Strategy.UNITS:
		if ranks[id] > 0:
			troops.append("%s × %s" % [ranks[id], Strategy.UNITS[id]["name"].to_lower()])
	if not troops.is_empty():
		entry.add_child(Ui.label(" · ".join(troops), 14, Ui.MOSS, false, true))
	_host._priced_action(entry, "Engager le combat", world.expedition_cost(site), 0,
		["start_battle", site], _battle_blocker.bind(site), "À vous de donner le premier ordre.")


func _battle_blocker(site: String) -> String:
	var world := _world()
	if Strategy.selected_hero(world).is_empty():
		return "Formez un héros à l’académie."
	if site == "tour" and world.building_level("academie") < 2:
		return "Académie niveau 2 requis."
	if world.jobs.has("expédition"):
		return "La patrouille est en cours."
	return ""


func show_battle() -> void:
	var world := _world()
	var state: Dictionary = world.strategy_data["combat"]
	var scene: Dictionary = Combat.SCENARIOS[state["site"]]
	var hero: Dictionary = Combat.HEROES[state["hero"]]
	var parent: VBoxContainer = _host._options
	var status: String = state["status"]
	_host._heading(scene["name"], "Tour %s" % int(state["turn"]) if status == "active"
		else ("Victoire" if status == "victory" else "Défaite"))
	_health(parent, hero["name"], state["player_hp"], state["player_max_hp"], Ui.MOSS)
	_health(parent, scene["enemy"], state["enemy_hp"], state["enemy_max_hp"], Ui.ALERT)
	if state["barrier"] > 0:
		parent.add_child(Ui.label("Barrière · %s dégâts absorbables" % int(state["barrier"]), 14, Ui.MOSS))
	if status == "active":
		var intent := Ui.panel(Ui.box(Color("#3a303e"), Ui.EDGE, 8, 8, 7))
		parent.add_child(intent)
		intent.add_child(Ui.label("Prépare · " + String(state["incoming"]), 15, Ui.TEXT, false, true))
		var orders := GridContainer.new()
		orders.columns = 2
		orders.add_theme_constant_override("h_separation", 7)
		orders.add_theme_constant_override("v_separation", 7)
		parent.add_child(orders)
		for id in Combat.ORDERS:
			var text: String = Combat.ORDERS[id]["name"] if id != "rituel" else hero["ability"]
			var hint: String = Combat.ORDERS[id]["description"] if id != "rituel" else hero["description"]
			var cell := Ui.stack(3)
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			orders.add_child(cell)
			var order := Ui.button(text, id == "rituel")
			order.add_theme_font_size_override("font_size", 14)
			cell.add_child(order)
			order.pressed.connect(_host._apply.bind(["battle_order", id]))
			order.disabled = not Combat.can_play(state, id)
			if order.disabled and id == "rituel":
				hint = "Recharge · %s tours" % int(state["ritual_cooldown"])
			cell.add_child(Ui.label(hint, 13, Ui.MUTED, false, true))
	else:
		if status == "victory":
			parent.add_child(Ui.label("Butin livré · " + _host._cost(state["reward"]), 15, Ui.MOSS, false, true))
		var finish := Ui.button("Revenir aux expéditions", true)
		parent.add_child(finish)
		finish.pressed.connect(_host._apply.bind(["end_battle"]))
	var combat_log: Array = state["log"]
	for index in range(maxi(0, combat_log.size() - 2), combat_log.size()):
		parent.add_child(Ui.label(combat_log[index], 13, Ui.MUTED, false, true))


func _health(parent: Container, name: String, hp: float, maximum: float, tint: Color) -> void:
	parent.add_child(Ui.label("%s · %s / %s PV" % [name, int(hp), int(maximum)], 14, Ui.TEXT, false, true))
	var meter := Ui.progress_bar()
	meter.custom_minimum_size.y = 6
	meter.add_theme_stylebox_override("fill", Ui.box(tint, Color.TRANSPARENT, 3))
	meter.max_value = maximum
	meter.value = hp
	parent.add_child(meter)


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


