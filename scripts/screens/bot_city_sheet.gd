extends "res://scripts/screens/screen.gd"

const Strategy = preload("res://scripts/strategy.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const Map = preload("res://scripts/territory_map.gd")
const Format = preload("res://scripts/ui_format.gd")


var selected_faction := "aube"


func show_allegiance(id: String) -> void:
	selected_faction = id
	context.shell.options.add_child(Ui.rule())
	var selector := Ui.row(7)
	context.shell.options.add_child(selector)
	for other: String in World.FACTIONS:
		var button := Ui.button(World.FACTIONS[other]["city"], other == id, other)
		button.custom_minimum_size.y = 49
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		selector.add_child(button)
		button.pressed.connect(context.map._choose_faction.bind(other))

	var faction: Dictionary = World.FACTIONS[id]
	var rival: Dictionary = game_world.rivals[id]
	var evolution := Ui.label("", 14, Ui.MOSS, false, true)
	context.shell.options.add_child(evolution)
	context.live_updates.append(func() -> void:
		evolution.text = "Rang %s · prochain développement dans %s" % [int(rival["level"]), Format.duration(int(rival["next"]) - game_world.now)])

	context.shell.options.add_child(Ui.rule())
	context.shell.entry(faction["hero"], "Émissaire · " + faction["gift"], "academie")
	if game_world.allegiance.is_empty():
		var pledge := Ui.button("Prêter allégeance", true)
		pledge.custom_minimum_size.y = 49
		context.shell.options.add_child(pledge)
		pledge.pressed.connect(_confirm_pledge.bind(id))
	elif game_world.allegiance == id:
		context.shell.options.add_child(Ui.label("L’émissaire a rejoint %s." % context.capital_name(), 14, Ui.MOSS, false, true))
	else:
		context.shell.options.add_child(Ui.label("Vous avez prêté allégeance au " + World.FACTIONS[game_world.allegiance]["name"] + ".", 14, Ui.MUTED, false, true))


func _confirm_pledge(id: String) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "Prêter allégeance"
	dialog.dialog_text = "%s rejoindra votre cité. Ce choix d’allégeance est définitif pour cette partie." % World.FACTIONS[id]["hero"]
	dialog.ok_button_text = "Confirmer"
	dialog.cancel_button_text = "Revenir"
	dialog.theme = context.theme
	Ui.seal(dialog.get_ok_button(), "action")
	dialog.get_cancel_button().custom_minimum_size.y = 49
	dialog.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	context.add_child(dialog)
	dialog.confirmed.connect(func() -> void:
		context.submit_order(["pledge", id], "Votre émissaire vous attend à %s." % context.capital_name())
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(335, 155))


func refresh(capital: String, bot: Dictionary, data: Dictionary) -> void:
	var world: World = game_world
	var parent: VBoxContainer = context.shell.options
	var faction_id: String = bot["faction"]
	var faction: Dictionary = Ui.BOT_FACTIONS[faction_id]
	context.shell.heading(bot["name"], "")
	var identity := Ui.row(11)
	parent.add_child(identity)
	var tint: Color = faction["tint"].lightened(0.35)
	identity.add_child(Ui.crest(faction_id, 64))
	var words := Ui.stack(2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	identity.add_child(words)
	var caption := Ui.row(6)
	words.add_child(caption)
	caption.add_child(Ui.texture_icon(faction["emblem"], 24, tint))
	var faction_name := Ui.label(faction["name"], 19, tint, false, true)
	faction_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.add_child(faction_name)
	words.add_child(Ui.label(faction["motto"], 22, Ui.TEXT, true, true))
	parent.add_child(Ui.label(faction["lore"], 14, Ui.MUTED, false, true))
	var lands: int = 1 + data["bot_tiles"].values().count(capital)
	var specialty := world.resource_name(bot["specialty"])
	parent.add_child(Ui.label("Spécialité · %s · %s case%s" % [specialty, lands, "s" if lands > 1 else ""],
		16, Ui.TEXT, false, true))
	parent.add_child(Ui.rule())
	var outgoing := PackedStringArray()
	var incoming := PackedStringArray()
	var balance := Bots.market_balance(data, bot["id"], capital)
	for good: String in Strategy.MARKET_GOODS:
		var rate: float = balance[good]
		if not is_zero_approx(rate):
			var lot := "%s · %s/h" % [world.resource_name(good), String.num(absf(rate), 2).replace(".", ",")]
			if rate > 0.0:
				outgoing.append(lot)
			else:
				incoming.append(lot)
	var trade := Ui.row(12)
	parent.add_child(trade)
	_bot_trade_column(trade, "Vend", outgoing, Ui.MOSS)
	_bot_trade_column(trade, "Recherche", incoming, Ui.GOLD)
	context.market.add_market_link(parent, bot["id"], "Commercer")
	parent.add_child(Ui.rule())
	var threat := _bot_threat(bot, world, data)
	var status := "Pacifique"
	var status_tint := Ui.MOSS
	if threat >= Bots.RAID_MIN_THREAT:
		status = "Hostile"
		status_tint = Ui.ALERT
	elif threat >= 0.15:
		status = "Méfiante"
		status_tint = Ui.GOLD
	var danger := Ui.row(8)
	parent.add_child(danger)
	var seat_name: String = data["cities"][data["capital"]]["name"]
	var title := Ui.label("Menace pour %s" % seat_name, 16, Ui.TEXT, false, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	danger.add_child(title)
	danger.add_child(Ui.label(status, 16, status_tint))
	parent.add_child(Ui.label("Une économie forte et des fortins découragent %s." % bot["name"],
		14, Ui.MUTED, false, true))
	parent.add_child(Ui.label("Griefs connus", 16))
	var grievances: Dictionary = bot.get("grievances", {})
	if grievances.is_empty():
		parent.add_child(Ui.label("Aucun grief connu.", 14, Ui.MUTED))
	for site: String in grievances:
		var essence := world.resource_name(Map.deposit(site).get("resource", ""))
		if essence.is_empty():
			continue
		var rival: Dictionary = data["kingdoms"].get(grievances[site]["against"], {})
		var holder := " · terres de %s" % rival["name"] if not rival.is_empty() else ""
		parent.add_child(Ui.label("Convoite « %s » à %s%s." % [essence, Map.title(site), holder],
			14, Ui.MUTED, false, true))
	context.campaigns.add_war_actions(parent, capital)
	context.deposit.refresh(capital, Territory.deposit(world, capital, data))
	if World.FACTIONS.has(bot["id"]):
		show_allegiance(bot["id"])


func _bot_trade_column(parent: Container, title: String, goods: PackedStringArray, tint: Color) -> void:
	var column := Ui.stack(2)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	column.add_child(Ui.label(title, 16, tint))
	column.add_child(Ui.label("Aucune marchandise" if goods.is_empty() else "\n".join(goods),
		14, Ui.MUTED, false, true))


func _bot_threat(bot: Dictionary, world: World, data: Dictionary) -> float:
	# Même production et mêmes défenses du siège que Territory.zone_report.
	var production := world.production_rates()
	var deposits := Territory.yield_rates(world, data)
	for resource: String in deposits:
		production[resource] += deposits[resource]
	var defenses := world.building_level("mur")
	for plot: Dictionary in data["tiles"].values():
		if plot["building"] in ["fortin", "guet"] and not plot.get("damaged", false) \
				and data["cities"][plot["city"]]["seat"] == data["seat"]:
			defenses += int(plot["level"])
	return Bots.threat(bot, production, defenses)
