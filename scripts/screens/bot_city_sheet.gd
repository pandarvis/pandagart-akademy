extends "res://scripts/screens/screen.gd"

const Strategy = preload("res://scripts/strategy.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const Map = preload("res://scripts/territory_map.gd")
const Format = preload("res://scripts/ui_format.gd")


var selected_faction := "aube"


func show_allegiance(id: String) -> void:
	selected_faction = id
	context.shell.options.add_child(Fiche.rule())
	var selector := Ui.row(7)
	context.shell.options.add_child(selector)
	for other: String in World.FACTIONS:
		var button := Fiche.selection(World.FACTIONS[other]["city"], "Faction_" + other, other == id, context.map._choose_faction.bind(other))
		button.custom_minimum_size.y = 49
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		selector.add_child(button)

	var faction: Dictionary = World.FACTIONS[id]
	var rival: Dictionary = game_world.rivals[id]
	var evolution := Fiche.words("", "caption", Fiche.GREEN)
	context.shell.options.add_child(evolution)
	context.live_updates.append(func() -> void:
		evolution.text = "Rang %s · prochain développement dans %s" % [int(rival["level"]), Format.duration(int(rival["next"]) - game_world.now)])

	context.shell.options.add_child(Fiche.rule())
	context.shell.entry(faction["hero"], "Émissaire · " + faction["gift"], "academie")
	if game_world.allegiance.is_empty():
		footer_action("Prêter allégeance", _confirm_pledge.bind(id),
			func() -> String: return context.shell.action_reason(["pledge", id]))
	elif game_world.allegiance == id:
		context.shell.options.add_child(Fiche.words("L’émissaire a rejoint %s." % context.capital_name(), "caption", Fiche.GREEN))
	else:
		context.shell.options.add_child(Fiche.words("Vous avez prêté allégeance au " + World.FACTIONS[game_world.allegiance]["name"] + ".", "caption", Fiche.SECONDARY))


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
	context.shell.heading(bot["name"], faction["lore"], faction["name"], faction["crest"])
	context.shell._paper_emblem.name = "Blason_" + faction_id
	parent.add_child(Fiche.words(faction["motto"], "section"))
	var lands: int = 1 + data["bot_tiles"].values().count(capital)
	var specialty := world.resource_name(bot["specialty"])
	parent.add_child(Fiche.fact("Spécialité", specialty))
	parent.add_child(Fiche.fact("Territoire", "%s case%s" % [lands, "s" if lands > 1 else ""]))
	parent.add_child(Fiche.fact("Influence", "%d / %d · %d habitants" % [lands - 1, Bots.land_capacity(bot),
		int(bot.get("population", Bots.START_POPULATION))]))

	parent.add_child(Fiche.rule())
	var outgoing := PackedStringArray()
	var incoming := PackedStringArray()
	var balance := Bots.market_balance(data, bot["id"], capital)
	for good: String in Bots.NEEDS:
		var rate: float = balance[good]
		if not is_zero_approx(rate):
			var lot := "%s · %s/h" % [world.resource_name(good), String.num(absf(rate), 2).replace(".", ",")]
			if rate > 0.0:
				outgoing.append(lot)
			else:
				incoming.append(lot)
	var trade := Ui.row(12)
	parent.add_child(trade)
	_bot_trade_column(trade, "Vend", outgoing, Fiche.GREEN)
	_bot_trade_column(trade, "Recherche", incoming, Fiche.GREEN)
	context.market.add_market_link(parent, capital, "Tracer une route")
	parent.add_child(Fiche.rule())
	var threat := _bot_threat(bot, world, data)
	var status := "Pacifique"
	var status_tint := Fiche.GREEN
	if threat >= Bots.RAID_MIN_THREAT:
		status = "Hostile"
		status_tint = Fiche.RED
	elif threat >= 0.15:
		status = "Méfiante"
		status_tint = Fiche.GREEN
	var seat_name: String = data["cities"][data["capital"]]["name"]
	parent.add_child(Fiche.fact("Menace pour %s" % seat_name, status, status_tint))
	parent.add_child(Fiche.words("Une économie forte et des fortins découragent %s." % bot["name"], "caption", Fiche.SECONDARY))
	parent.add_child(Fiche.words("Griefs connus"))
	var grievances: Dictionary = bot.get("grievances", {})
	if grievances.is_empty():
		parent.add_child(Fiche.words("Aucun grief connu.", "caption", Fiche.SECONDARY))
	for site: String in grievances:
		var essence := world.resource_name(Map.deposit(site).get("resource", ""))
		if essence.is_empty():
			continue
		var rival: Dictionary = data["kingdoms"].get(grievances[site]["against"], {})
		var holder := " · terres de %s" % rival["name"] if not rival.is_empty() else ""
		parent.add_child(Fiche.words("Convoite « %s » à %s%s." % [essence, Map.title(site), holder], "caption", Fiche.SECONDARY))
	context.campaigns.add_war_actions(parent, capital)
	# Guerre (diplomacy.gd) : déclarer, proposer ou accepter la paix, tribut, sur cette même fiche.
	context.campaigns.add_diplomacy(parent, capital)
	context.deposit.refresh(capital, Territory.deposit(world, capital, data))
	if World.FACTIONS.has(bot["id"]):
		show_allegiance(bot["id"])


func _bot_trade_column(parent: Container, title: String, goods: PackedStringArray, tint: Color) -> void:
	var column := Ui.stack(2)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	column.add_child(Fiche.words(title, "body", tint))
	column.add_child(Fiche.words("Aucune marchandise" if goods.is_empty() else "\n".join(goods), "caption", Fiche.SECONDARY))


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
