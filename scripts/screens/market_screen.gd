extends "res://scripts/screens/screen.gd"

const Strategy = preload("res://scripts/strategy.gd")
const RouteDrawing = preload("res://scripts/screens/route_illustration.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const Format = preload("res://scripts/ui_format.gd")


var market_city := "aube"
var _good := "bois"
var _quantity := 1
var _side := "sell"


func select_market_city(city: String) -> void:
	market_city = city
	context._feedback = ""
	context.render(false)


func add_market_link(parent: Container, city: String, caption := "Ouvrir le marché") -> void:
	var link := Fiche.button(caption) if context.shell.on_paper else Ui.button(caption, false, "marché")
	parent.add_child(link)
	link.pressed.connect(func() -> void:
		market_city = city
		context.navigate("marché"))


func refresh() -> void:
	var world := game_world
	_clear_finished_notice(world)
	var parent: VBoxContainer = context.shell.options
	context.shell.heading("Marché", "", "Comptoirs des cités", Ui.NAV_EMBLEMS["marché"])
	var atlas: Dictionary = context.territory_map()
	var kingdoms: Dictionary = atlas["kingdoms"]
	var destinations := OptionButton.new()
	destinations.name = "DestinationMarche"
	destinations.accessibility_name = "Destination du marché"
	Fiche.style_picker(destinations)
	destinations.fit_to_longest_item = false
	destinations.clip_text = true
	destinations.add_theme_constant_override("icon_max_width", 20)
	var popup := destinations.get_popup()
	popup.add_theme_constant_override("icon_max_width", 20)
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
		parent.add_child(Fiche.words("Aucun comptoir n’est ouvert.", "caption", Fiche.RED))
		_add_shipments(parent, world)
		return
	destinations.select(maxi(0, selected))
	market_city = destinations.get_selected_metadata()
	destinations.item_selected.connect(func(index: int) -> void: select_market_city(destinations.get_item_metadata(index)))
	parent.add_child(destinations)
	_add_shipments(parent, world)
	var market_status := Fiche.words("", "caption", Fiche.GREEN)
	market_status.name = "StockComptoir"
	parent.add_child(market_status)
	var demand_hint := Fiche.words("Marchandises recherchées · prix de vente par unité", "caption", Fiche.GREEN)
	parent.add_child(demand_hint)
	var goods := GridContainer.new()
	goods.columns = 2
	goods.add_theme_constant_override("h_separation", 6)
	goods.add_theme_constant_override("v_separation", 5)
	parent.add_child(goods)
	var choices := {}
	for id: String in Strategy.MARKET_GOODS:
		var choice := Fiche.selection(world.resource_name(id), "Marchandise_" + id, id == _good, _choose_good.bind(id))
		choice.icon = Ui.RESOURCE_EMBLEMS[id]
		choice.add_theme_constant_override("icon_max_width", 19)
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		goods.add_child(choice)
		choices[id] = choice
	parent.add_child(Fiche.tabs(["Achat", "Vente"], 0 if _side == "buy" else 1, _choose_side))
	var count := Ui.row(6)
	parent.add_child(count)
	var caption := Fiche.words("%s unité%s" % [_quantity, "s" if _quantity > 1 else ""])
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count.add_child(caption)
	var lower := Fiche.icon_button("−", "Réduire la quantité")
	var higher := Fiche.icon_button("+", "Augmenter la quantité")
	for button in [lower, higher]:
		count.add_child(button)
	lower.pressed.connect(_adjust_quantity.bind(-1))
	higher.pressed.connect(_adjust_quantity.bind(1))
	var buying := _side == "buy"
	var resource := "ecus" if buying else _good
	var initial := Strategy.trade_quote(world, market_city, _good, _quantity)
	var price := Fiche.fact("Prix par unité", "")
	parent.add_child(price)
	var terms := Fiche.words("", "caption", Fiche.GREEN)
	parent.add_child(Fiche.rule())
	parent.add_child(Fiche.words("Coût", "section"))
	parent.add_child(Fiche.words("Stock / requis", "caption", Fiche.SECONDARY))
	var payment := Fiche.cost(resource, world.resource_name(resource), world.resources[resource],
		initial.get("buy_total", 0) if buying else _quantity)
	parent.add_child(payment)
	var command := footer_action("Acheter" if buying else "Vendre", _send_trade.bind(_side))
	context.shell.footer.add_child(terms)
	context.shell.footer.move_child(terms, command.get_index())
	var warning := Fiche.words("", "caption", Fiche.RED)
	context.shell.footer.add_child(warning)
	context.live_updates.append(func() -> void:
		_clear_finished_notice(world)
		var quote := Strategy.trade_quote(world, market_city, _good, _quantity)
		if not quote.has("stock"):
			for control in [demand_hint, goods, count, market_status, price, terms, payment]:
				control.hide()
			warning.text = quote["message"]
			warning.show()
			Fiche.availability(command, warning.text)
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
		market_status.text = "Stock %s · Demande %s · Frais %s %%" % [quote["stock"], quote["demand"], roundi(quote["tax"] * 100.0)]
		terms.show()
		price.get_node("Valeur").text = "%s écus" % quote[_side]
		var total := int(quote[_side + "_total"])
		terms.text = "%s · Livraison dans %s" % [
			"Vous payez %s écus" % total if buying else "Vous recevrez %s écus à l’arrivée" % total,
			Format.duration(quote["seconds"])]
		Fiche.update_cost(payment, resource, world.resources[resource], total if buying else _quantity)
		var reason: String = context.shell.action_reason(["trade", market_city, _good, _side, _quantity])
		if reason.is_empty():
			reason = quote["message"]
		if reason.is_empty() and int(quote["max_" + _side]) < _quantity:
			var partner_limit: int = quote["stock"] if buying else quote["demand"]
			if partner_limit < _quantity:
				reason = "Le partenaire n’a que %s unités en stock." % partner_limit if buying else "Le partenaire n’accepte que %s unités." % partner_limit
			else:
				reason = "Vous pouvez vendre vos surplus pour obtenir des écus." if buying else "Stock de marchandises insuffisant."
		Fiche.availability(command, reason)
		warning.text = reason
		warning.visible = not reason.is_empty())


func _clear_finished_notice(world: World) -> void:
	if not context._feedback.begins_with("Caravane en route vers "):
		return
	for trip: Dictionary in world.strategy_data["shipments"]:
		if context._feedback == "Caravane en route vers %s." % Strategy.CITIES[trip["city"]]["name"]:
			return
	context._feedback = ""


func _add_shipments(parent: Container, world: World) -> void:
	for trip in world.strategy_data["shipments"]:
		var receipt := Ui.stack(0)
		parent.add_child(receipt)
		var city: String = Strategy.CITIES[trip["city"]]["name"]
		var direction := "Achat" if trip["side"] == "buy" else "Vente"
		var caption := Fiche.words("", "caption", Fiche.GREEN)
		receipt.add_child(caption)
		var route := RouteDrawing.new()
		route.name = "TrajetCaravane"
		receipt.add_child(route)
		var start := int(trip["started_at"])
		var finish := int(trip["due_at"])
		var contract := "%s à %s · %s %s" % [direction, city, trip["quantity"], world.resource_name(trip["good"]).to_lower()]
		var amount := int(trip["total"])
		contract += " · %d écus" % amount
		var update := func() -> void:
			receipt.visible = world.now < finish
			if receipt.visible:
				caption.text = "%s · %s" % [contract, Format.duration(finish - world.now)]
				route.set_journey(start, finish, world.now)
		update.call()
		context.live_updates.append(update)


func _choose_side(index: int) -> void:
	_side = "buy" if index == 0 else "sell"
	context._feedback = ""
	context.render(true)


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
