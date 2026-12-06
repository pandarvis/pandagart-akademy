extends "res://scripts/screens/screen.gd"
## Marché : routes commerciales de la capitale (commerce.gd). L’ancien écran d’achat et de vente aux
## comptoirs a été retiré le 2026-12-06. Cette fiche sobre précède l’interface dédiée aux routes :
## routes tenues (retour, gain par heure, risque, escorte), puis routes possibles les plus rentables.

const Commerce = preload("res://scripts/commerce.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Format = preload("res://scripts/ui_format.gd")
const OPTION_LIMIT := 8

## Marché mis en avant (case), choisi depuis la fiche d’une cité bot ou la barre d’activité.
var focus_market := ""


func add_market_link(parent: Container, market: String, caption := "Voir les routes") -> void:
	var link := Fiche.button(caption) if context.shell.on_paper else Ui.button(caption, false, "marché")
	parent.add_child(link)
	link.pressed.connect(func() -> void:
		focus_market = market
		context.navigate("marché"))


func refresh() -> void:
	var world := game_world
	var atlas: Dictionary = context.territory_map()
	var seat: String = context.territory_seat()
	var parent: VBoxContainer = context.shell.options
	context.shell.heading("Marché", "", "Routes commerciales", Ui.NAV_EMBLEMS["marché"])
	var held := Commerce.routes_view(atlas, seat, world.now)
	var limit := Commerce.capacity(atlas, seat, world)
	var count := Fiche.fact("Routes tenues", "%d / %d" % [held.size(), limit])
	count.name = "RoutesTenues"
	parent.add_child(count)
	if limit == 0:
		parent.add_child(Fiche.words("Bâtissez le Marché des Halles dans la cité ou un marché sur une case : chaque niveau ouvre une route.",
			"caption", Fiche.SECONDARY))
	var book := Commerce.ledger(world)
	if int(book["trips"]) + int(book["intercepted"]) > 0:
		parent.add_child(Fiche.fact("Bilan", "%d voyages · %d écus · %d interceptions" % [book["trips"], book["earned"], book["intercepted"]]))
	for route: Dictionary in held:
		_add_route(parent, world, route)
	parent.add_child(Fiche.rule())
	parent.add_child(Fiche.words("Routes possibles", "section"))
	var options := Commerce.route_options(atlas, seat, world.now, world)
	var focused := options.filter(func(row: Dictionary) -> bool: return row["market"] == focus_market)
	var shown := focused + options.filter(func(row: Dictionary) -> bool: return row["market"] != focus_market).slice(0, OPTION_LIMIT)
	if shown.is_empty():
		parent.add_child(Fiche.words("Aucun marché n’est à portée de vos caravanes.", "caption", Fiche.SECONDARY))
	for row: Dictionary in shown:
		_add_option(parent, row)
	# Action principale : le marché choisi, sinon la route ouverte la plus rentable par heure.
	var target: Dictionary = focused[0] if not focused.is_empty() else {}
	for row: Dictionary in options:
		if target.is_empty() and row["blocker"].is_empty():
			target = row
	if target.is_empty() and not options.is_empty():
		target = options[0]
	if not target.is_empty():
		context.shell.footer.add_child(Fiche.words(target["name"], "caption", Fiche.SECONDARY))
	footer_action("Ouvrir la route", func() -> void: context.submit_order(["commerce", "ouvrir", target.get("market", "")]),
		func() -> String:
			if target.is_empty():
				return "Aucun marché n’est à portée de vos caravanes."
			var reason: String = context.shell.action_reason(["commerce", "ouvrir", target["market"]])
			return reason if not reason.is_empty() else String(target["blocker"]))


func _add_route(parent: Container, world: World, route: Dictionary) -> void:
	var entry := Ui.stack(3)
	entry.name = "Route_" + String(route["id"])
	parent.add_child(entry)
	entry.add_child(Fiche.words(route["name"], "section"))
	var estimate: Dictionary = route["estimate"]
	if not estimate.is_empty():
		entry.add_child(Fiche.words(_summary(estimate), "caption", Fiche.SECONDARY))
	var status := Fiche.words("", "caption", Fiche.GREEN)
	entry.add_child(status)
	var update := func() -> void:
		if route["status"] == "running":
			status.text = "Retour dans %s · %d écus" % [Format.duration(maxi(0, int(route["trip_due_at"]) - world.now)), route["gain"]]
		else:
			status.text = "Interrompue · reprise dans %s" % Format.duration(maxi(0, int(route["resume_at"]) - world.now))
	update.call()
	context.live_updates.append(update)
	var soldiers := 0
	for unit: String in route["escort"]:
		soldiers += int(route["escort"][unit])
	entry.add_child(Fiche.words("Escorte · %d soldat%s immobilisé%s" % [soldiers, "s" if soldiers > 1 else "", "s" if soldiers > 1 else ""],
		"caption", Fiche.SECONDARY))
	var controls := Ui.row(6)
	entry.add_child(controls)
	var reserve := Strategy.army(world)
	var recruit := ""
	for unit: String in Strategy.UNITS:
		if int(reserve.get(unit, 0)) > 0:
			recruit = unit
			break
	var more := action_button(controls, "Escorte +", _escort.bind(route, recruit, 1), false, context.shell.on_paper)
	more.disabled = recruit.is_empty()
	var dismissed := ""
	for unit: String in route["escort"]:
		dismissed = unit
	var less := action_button(controls, "Escorte −", _escort.bind(route, dismissed, -1), false, context.shell.on_paper)
	less.disabled = dismissed.is_empty()
	action_button(controls, "Fermer", func() -> void: context.submit_order(["commerce", "fermer", route["id"]]), false,
		context.shell.on_paper)


func _add_option(parent: Container, row: Dictionary) -> void:
	var entry := Ui.stack(3)
	entry.name = "Marche_" + String(row["market"]).replace(":", "_")
	parent.add_child(entry)
	entry.add_child(Fiche.words(row["name"], "section"))
	entry.add_child(Fiche.words(_summary(row), "caption", Fiche.SECONDARY))
	if not row["blocker"].is_empty():
		entry.add_child(Fiche.words(row["blocker"], "caption", Fiche.RED))
		return
	action_button(entry, "Ouvrir", func() -> void: context.submit_order(["commerce", "ouvrir", row["market"]]),
		false, context.shell.on_paper)


static func _summary(row: Dictionary) -> String:
	var foreign: int = row["foreign_cells"].size()
	var text := "%d cases · aller-retour %s · %d écus · ≈ %s écus/h · risque %d %%" % [row["distance"],
		Format.duration(row["trip_seconds"]), row["gain"], String.num(row["gain_per_hour"], 1).replace(".", ","),
		roundi(float(row["risk"]["total"]) * 100.0)]
	if foreign > 0:
		text += " · %d case%s étrangère%s ralentie%s" % [foreign, "s" if foreign > 1 else "", "s" if foreign > 1 else "", "s" if foreign > 1 else ""]
	return text


func _escort(route: Dictionary, unit: String, change: int) -> void:
	var wanted: Dictionary = route["escort"].duplicate()
	wanted[unit] = maxi(0, int(wanted.get(unit, 0)) + change)
	context.submit_order(["commerce", "escorte", route["id"], wanted])
