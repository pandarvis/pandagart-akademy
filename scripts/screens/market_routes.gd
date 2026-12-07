extends "res://scripts/screens/screen.gd"
## Bloc des routes commerciales, partagé par le Marché des Halles et les marchés de case.

const Commerce = preload("res://scripts/commerce.gd")
const Format = preload("res://scripts/ui_format.gd")


## Le comptoir des caravanes ramène au bâtiment, à son chantier ou à la parcelle prévue.
func open_capital() -> void:
	var built: Variant = game_world.lots.find_key(Commerce.MARKET_BUILDING)
	var site: String = built if built != null else ""
	if site.is_empty():
		for pending: Dictionary in game_world.construction_jobs().values():
			if pending["id"].get_slice("/", 1) == Commerce.MARKET_BUILDING:
				site = game_world.construction_site(pending["id"])
				break
	if site.is_empty():
		var planned: Variant = game_world.lot_plan().find_key(Commerce.MARKET_BUILDING)
		site = planned if planned != null else ""
	if not site.is_empty():
		context.city.visit_site(site)
	else:
		context.navigate("territoires")


## Depuis un bilan, un marché de case donne accès aux routes même sans Marché des Halles.
func open_routes() -> void:
	if game_world.building_level(Commerce.MARKET_BUILDING) == 0:
		var seat: String = context.territory_seat()
		var markets := Commerce.markets(context.territory_map(), game_world, seat)
		for id: String in markets:
			if markets[id]["owner"] == seat and markets[id]["kind"] == "case":
				context.map.focus_cell_details(id)
				return
	open_capital()


## Lien d’une fiche (cité du jeu, autre cité) vers le tracé d’une route jusqu’à ce marché.
func add_market_link(parent: Container, market: String, caption := "Tracer une route") -> Button:
	var link := Fiche.button(caption) if context.shell.on_paper else Ui.button(caption, false, "marché")
	link.name = "TracerRoute"
	parent.add_child(link)
	link.pressed.connect(func() -> void: context.trade.start(market))
	return link


## Routes tenues et capacité commune : chaque niveau d’un marché ouvre une route.
func add_routes(parent: VBoxContainer) -> void:
	var world: World = game_world
	var atlas: Dictionary = context.territory_map()
	var seat: String = context.territory_seat()
	var held := Commerce.routes_view(atlas, seat, world.now)
	var limit := Commerce.capacity(atlas, seat, world)
	var block := Ui.stack(4)
	block.name = "RoutesDuMarche"
	parent.add_child(block)
	var count := Fiche.fact("Routes", "%d / %d" % [held.size(), limit])
	count.name = "RoutesTenues"
	block.add_child(count)
	for route: Dictionary in held:
		_add_route(block, route)
	var reason := new_route_blocker(held.size(), limit)
	var button := action_button(block, "Nouvelle route", context.trade.start.bind(""), false, true)
	button.name = "NouvelleRoute"
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	button.disabled = not reason.is_empty()
	button.accessibility_description = reason
	if not reason.is_empty():
		block.add_child(Fiche.words(reason, "caption", Fiche.SECONDARY))
	var book := Commerce.ledger(world)
	if int(book["trips"]) + int(book["intercepted"]) > 0:
		var tally := "%d voyage%s · %s écus" % [book["trips"], "s" if int(book["trips"]) > 1 else "", Format.number(int(book["earned"]))]
		if int(book["intercepted"]) > 0:
			tally += " · %d interceptée%s" % [book["intercepted"], "s" if int(book["intercepted"]) > 1 else ""]
		var line := Fiche.words(tally, "caption", Fiche.SECONDARY)
		line.name = "BilanCommerce"
		block.add_child(line)


static func new_route_blocker(held: int, limit: int) -> String:
	if limit == 0:
		return "Bâtissez un marché : chaque niveau ouvre une route."
	if held >= limit:
		return "Toutes vos routes sont tracées. Améliorez un marché pour en ouvrir une autre."
	return ""


## Une route : sa destination et son gain par heure (toucher ouvre sa fiche), puis sa caravane.
func _add_route(parent: VBoxContainer, route: Dictionary) -> void:
	var entry := Ui.stack(0)
	entry.name = "Route_" + String(route["id"])
	parent.add_child(entry)
	var row := Ui.row(6)
	entry.add_child(row)
	var link := Fiche.link(short_name(route["name"]), context.trade.open_route.bind(String(route["id"])), true)
	link.name = "OuvrirRoute_" + String(route["id"])
	link.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	link.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	link.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(link)
	var estimate: Dictionary = route["estimate"]
	var rate := Fiche.words(per_hour(estimate.get("gain_per_hour", 0.0)) if not estimate.is_empty() else "—", "number", Fiche.GREEN)
	rate.name = "GainParHeure"
	rate.autowrap_mode = TextServer.AUTOWRAP_OFF
	rate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(rate)
	link.accessibility_description = rate.text
	var status := Fiche.words("", "caption", Fiche.SECONDARY)
	entry.add_child(status)
	var update := func() -> void:
		status.text = status_text(route, game_world.now)
		Fiche.style_words(status, "caption", Fiche.RED if route["status"] != "running" else Fiche.SECONDARY)
	update.call()
	context.live_updates.append(update)


## « ≈ 24,6 écus/h ».
static func per_hour(value: float) -> String:
	return "≈ %s écus/h" % String.num(value, 1).replace(".", ",")


## État de la caravane d’une route, en une ligne courte.
static func status_text(route: Dictionary, now: int) -> String:
	var soldiers := Commerce.escort_size(route.get("escort", {}))
	var guard := " · escortée (%s)" % Format.troops(soldiers) if soldiers > 0 else ""
	if route["status"] == "running":
		return "Retour dans %s · %s écus%s" % [Format.duration(maxi(0, int(route["trip_due_at"]) - now)),
			Format.number(int(route["gain"])), guard]
	var wait := Format.duration(maxi(0, int(route["resume_at"]) - now))
	if route.get("blocked", false):
		return "Aucun chemin · nouvel essai dans " + wait
	return "Caravane perdue · reprise dans " + wait


## Nom court d’un marché : « Marché · Les Prés » → « Les Prés », « Marché des Halles · Lunargent »
## → « Lunargent » ; une cité du jeu garde son nom.
static func short_name(name: String) -> String:
	return name.get_slice(" · ", 1) if name.begins_with("Marché") and name.contains(" · ") else name
