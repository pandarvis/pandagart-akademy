extends "res://scripts/screens/screen.gd"
## Fiche du marché (routes commerciales, commerce.gd ; interface du 2026-12-06).
##
## Le même bloc « Routes » se lit là où il sert : dans l’onglet Marché, sur la fiche du Marché des
## Halles (cité) et sur celle d’un marché bâti sur une case (territoires). Il donne les routes tenues
## sur les routes possibles (« 1 / 2 » : la somme des niveaux des marchés), chaque route avec son gain
## par heure et l’état de sa caravane, puis « Nouvelle route », qui se trace sur la carte
## (trade_route_sheet.gd). Toucher une route ouvre sa fiche : escorte, suppression.

const Commerce = preload("res://scripts/commerce.gd")
const Format = preload("res://scripts/ui_format.gd")
const ROMAN := ["", "I", "II", "III", "IV", "V"]

## Marché mis en avant : gardé pour la clé de la fiche (interface_shell.gd, detail_key).
var focus_market := ""


## Lien d’une fiche (cité du jeu, autre cité) vers le tracé d’une route jusqu’à ce marché.
func add_market_link(parent: Container, market: String, caption := "Tracer une route") -> Button:
	var link := Fiche.button(caption) if context.shell.on_paper else Ui.button(caption, false, "marché")
	link.name = "TracerRoute"
	parent.add_child(link)
	link.pressed.connect(func() -> void: context.trade.start(market))
	return link


## Onglet Marché : les marchés de la cité et leurs routes.
func refresh() -> void:
	var atlas: Dictionary = context.territory_map()
	var seat: String = context.territory_seat()
	var own := owned_markets(atlas, seat)
	var note := "Aucun marché"
	if own.size() == 1:
		note = "%s · niveau %s" % [String(own[0]["name"]).get_slice(" · ", 0), ROMAN[clampi(int(own[0]["level"]), 0, 5)]]
	elif own.size() > 1:
		note = "%d marchés · niveaux %s" % [own.size(), ", ".join(own.map(func(market: Dictionary) -> String:
			return ROMAN[clampi(int(market["level"]), 0, 5)]))]
	context.shell.heading("Marché", "", note, Ui.NAV_EMBLEMS["marché"])
	var parent: VBoxContainer = context.shell.options
	if own.is_empty():
		parent.add_child(Fiche.words("Bâtissez le Marché des Halles dans la cité ou un marché sur une case de vos terres : chaque niveau ouvre une route.",
			"body", Fiche.SECONDARY))
	add_routes(parent, true)
	var book := Commerce.ledger(game_world)
	if int(book["trips"]) + int(book["intercepted"]) > 0:
		var tally := "%d voyage%s · %s écus" % [book["trips"], "s" if int(book["trips"]) > 1 else "", Format.number(int(book["earned"]))]
		if int(book["intercepted"]) > 0:
			tally += " · %d interceptée%s" % [book["intercepted"], "s" if int(book["intercepted"]) > 1 else ""]
		var line := Fiche.words(tally, "caption", Fiche.SECONDARY)
		line.name = "BilanCommerce"
		parent.add_child(line)


## Marchés tenus par le siège, de la capitale aux cases : [{market, name, level, kind}].
static func owned_markets(atlas: Dictionary, seat: String, world = null) -> Array:
	var all := Commerce.markets(atlas, world, seat)
	var rows := []
	for id: String in all:
		if all[id]["owner"] == seat:
			var row: Dictionary = all[id].duplicate()
			row["market"] = id
			rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return [a["kind"] != "capitale", a["market"]] < [b["kind"] != "capitale", b["market"]])
	return rows


## Bloc « Routes » : compteur, routes tenues (gain par heure, caravane), « Nouvelle route ».
## primary : « Nouvelle route » devient l’action principale du pied de fiche (onglet Marché) ; sinon,
## un bouton du corps (fiche d’un marché, dont le pied porte déjà « Améliorer »).
func add_routes(parent: VBoxContainer, primary := false) -> void:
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
	if primary:
		var command := footer_action("Nouvelle route", context.trade.start.bind(""), func() -> String:
			return reason)
		command.name = "NouvelleRoute"
		return
	var button := action_button(block, "Nouvelle route", context.trade.start.bind(""), false, true)
	button.name = "NouvelleRoute"
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	button.disabled = not reason.is_empty()
	button.accessibility_description = reason
	if not reason.is_empty():
		block.add_child(Fiche.words(reason, "caption", Fiche.SECONDARY))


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
