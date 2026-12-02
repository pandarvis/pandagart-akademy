extends "res://scripts/screens/screen.gd"

const Strategy = preload("res://scripts/strategy.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const Format = preload("res://scripts/ui_format.gd")


var market_city := "aube"
var _good := "bois"
var _quantity := 1


func select_market_city(city: String) -> void:
	market_city = city
	context._feedback = ""
	context.render(false)


func add_market_link(parent: Container, city: String, caption := "Ouvrir le marché") -> void:
	var link := Ui.button(caption, true, "marché")
	parent.add_child(link)
	link.pressed.connect(func() -> void:
		market_city = city
		context.navigate("marché"))


func refresh() -> void:
	var world := game_world
	var parent: VBoxContainer = context.shell.options
	context.shell.heading("Marché", "")
	var atlas: Dictionary = context.territory_map()
	var kingdoms: Dictionary = atlas["kingdoms"]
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
	var selected := -1
	for city: String in Strategy.CITIES:
		var capital := Bots.market_capital(atlas, city)
		if capital.is_empty():
			continue
		var bot: Dictionary = kingdoms[capital]
		var faction: Dictionary = Ui.BOT_FACTIONS[bot["faction"]]
		var caption := "%s · %s · %s" % [bot["name"], faction["name"], world.resource_name(bot["specialty"])]
		destinations.add_icon_item(faction["emblem"], caption)
		var index := destinations.item_count - 1
		destinations.set_item_metadata(index, city)
		if city == market_city:
			selected = index
	if destinations.item_count == 0:
		destinations.free()
		parent.add_child(Ui.label("Aucun comptoir n’est ouvert.", 14, Ui.ALERT))
		_add_shipments(parent, world)
		return
	destinations.select(maxi(0, selected))
	market_city = destinations.get_selected_metadata()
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
		if id != _good and Strategy.trade_quote(world, market_city, id).get("balance", 0) < 0:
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
	context.live_updates.append(func() -> void:
		var quote := Strategy.trade_quote(world, market_city, _good, _quantity)
		if not quote.has("stock"):
			for control in [demand_hint, goods, count, market_status, terms, actions]:
				control.hide()
			warning.text = quote["message"]
			warning.show()
			return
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
		terms.text = "Vous payez %s écus\nVous recevrez %s écus à l’arrivée de la caravane, dans %s" % [
			quote["buy_total"], quote["sell_total"], Format.duration(quote["seconds"])]
		var reason: String = quote["message"]
		if reason.is_empty() and buy.disabled and world.resources["ecus"] < quote["buy_total"]:
			reason = "Vous pouvez vendre vos surplus pour obtenir des écus."
		warning.text = reason
		warning.visible = not reason.is_empty())
	_add_shipments(parent, world)


func _add_shipments(parent: Container, world: World) -> void:
	for trip in world.strategy_data["shipments"]:
		parent.add_child(Ui.rule())
		var city: String = Strategy.CITIES[trip["city"]]["name"]
		var label := "Achat" if trip["side"] == "buy" else "Vente"
		context.shell.countdown(parent, "%s à %s · %s %s" % [label, city, trip["quantity"],
			world.resource_name(trip["good"]).to_lower()], trip["due_at"])


func _choose_good(good: String) -> void:
	_good = good
	context._feedback = ""
	context.render(true)


func _adjust_quantity(amount: int) -> void:
	var quote := Strategy.trade_quote(game_world, market_city, _good, _quantity)
	_quantity = clampi(_quantity + amount, 1, int(quote.get("capacity", 1)))
	context._feedback = ""
	context.render(true)


func _send_trade(side: String) -> void:
	context.submit_order(["trade", market_city, _good, side, _quantity])
