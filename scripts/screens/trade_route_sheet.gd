extends "res://scripts/screens/screen.gd"
## Tracer une route commerciale sur la carte, puis la suivre (commerce.gd ; interface du 2026-12-06).
##
## « Nouvelle route » (fiche du marché, market_routes.gd) ouvre la carte des Territoires : les marchés
## atteignables y sont mis en valeur (hex_atlas.gd, sync_trade) et la fiche en propose les plus
## rentables. Une destination choisie, la fiche dit avant de valider : gain estimé par heure, durée d’un
## aller-retour, cases étrangères traversées (plus lentes), risque (pillards, guerre) ; puis l’escorte,
## avec le rappel que ses soldats sont immobilisés. Valider ouvre la route ; la même fiche suit ensuite
## la route : sa caravane, son escorte (modifiable) et sa suppression.
##
## Principe de Kévin : épurer. Pas de bouton de filtre ni de légende : la carte montre où toucher, la
## croix de la fiche annule.

const Commerce = preload("res://scripts/commerce.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Map = preload("res://scripts/territory_map.gd")
const Format = preload("res://scripts/ui_format.gd")
const Market = preload("res://scripts/screens/market_routes.gd")
## Marchés proposés dans la fiche ; la carte montre tous les autres.
const LIST_LIMIT := 5
## Au-delà, le risque s’écrit en rouge.
const RISKY := 0.25

var opened := false
## Route suivie ; vide pendant le tracé d’une nouvelle route.
var route_id := ""
var destination := ""
## Escorte voulue {unité: effectif}, appliquée en validant.
var escort := {}
var confirm_close := false
## Marché d’une route demandée, en attendant la réponse (la vallée répond plus tard).
var _opening := ""
var _options: Array = []
var _options_key := 0
var _return := {}


func reset() -> void:
	opened = false
	route_id = ""
	destination = ""
	escort = {}
	confirm_close = false
	_opening = ""
	_options = []
	_options_key = 0
	_return = {}


## « Nouvelle route » ; market (facultatif) : destination déjà choisie (fiche d’une cité du jeu).
func start(market := "") -> void:
	if not opened:
		_remember()
	opened = true
	route_id = ""
	destination = ""
	escort = {}
	confirm_close = false
	_opening = ""
	_options_key = 0
	if not market.is_empty() and _option(market).get("blocker", "x").is_empty():
		destination = market
	_show()


## Fiche d’une route tenue (bloc « Routes » ou caravane touchée sur la carte).
func open_route(id: String) -> void:
	var route := _route(id)
	if route.is_empty():
		return
	if not opened:
		_remember()
	opened = true
	route_id = id
	destination = route["market"]
	escort = route["escort"].duplicate()
	confirm_close = false
	_opening = ""
	_show()


## Croix de la fiche ou « Annuler » : retour là où le tracé a commencé.
func close() -> void:
	if not opened:
		return
	var back := _return
	reset()
	context._feedback = ""
	match String(back.get("view", "territoires")):
		"cité":
			if String(back.get("site", "")).is_empty():
				context.navigate("cité")
			else:
				context.city.visit_site(back["site"])
		_:
			context.map.selected_cell = back.get("cell", "")
			context.render(false)


## Toucher la carte pendant le tracé : un marché mis en valeur devient la destination. Sur la fiche
## d’une route, la carte reprend la main.
func map_tap(id: String) -> void:
	if not route_id.is_empty() or not _opening.is_empty():
		reset()
		context.map.select_cell(id)
		return
	var row := _option(id)
	if not row.is_empty() and String(row["blocker"]).is_empty():
		choose(id)
		return
	context._order_failed = false
	context._feedback = String(row["blocker"]) if not row.is_empty() else "Touchez un marché mis en valeur."
	context.render(true)


func choose(market: String) -> void:
	destination = market
	context._feedback = ""
	context.render(true)
	_frame()


## Instant présent de la partie ; en vallée, l’état reçu vieillit jusqu’au suivant.
func now() -> int:
	if context._remote_play:
		return game_world.now + floori(maxi(0, Time.get_ticks_msec() - context._remote_snapshot_tick) / 1000.0)
	return game_world.now


## Ce que la carte met en valeur (hex_atlas.gd, sync_trade) : marchés atteignables et chemin prévu
## pendant le tracé, route suivie ensuite.
func plan_overlay() -> Dictionary:
	if not opened:
		return {}
	if not route_id.is_empty():
		return {"route": route_id}
	var markets := {}
	for row: Dictionary in options():
		markets[row["market"]] = String(row["blocker"]).is_empty()
	return {"markets": markets, "destination": destination, "path": _option(destination).get("path", [])}


## Routes possibles depuis la capitale (Commerce.route_options), recalculées quand la carte change.
func options() -> Array:
	var atlas: Dictionary = context.territory_map()
	var seat: String = context.territory_seat()
	var held := Commerce.routes_of(atlas, seat).map(func(id: String) -> String: return atlas[Commerce.KEY]["routes"][id]["market"])
	var key := hash([seat, held, Commerce.capacity(atlas, seat, game_world), atlas.get("tiles", {}).size(),
		atlas.get("kingdoms", {}).keys(), atlas.get("bot_tiles", {}).size(), atlas.get("wars", {}).keys(),
		atlas.get("seats", {}).keys(), Commerce.Blockades.blocked_cells(atlas, seat, now())])
	if key != _options_key:
		_options_key = key
		_options = Commerce.route_options(atlas, seat, now(), game_world)
	return _options


func refresh() -> void:
	if route_id.is_empty() and not _opening.is_empty():
		var found := _route_to(_opening)
		if not found.is_empty():
			route_id = found
			escort = _route(found)["escort"].duplicate()
			_opening = ""
		elif context._order_failed:
			_opening = ""
	if not route_id.is_empty() and _route(route_id).is_empty():
		# Route fermée entre-temps (marché perdu, autre appareil) : retour au tracé.
		route_id = ""
		destination = ""
		escort = {}
	if not route_id.is_empty():
		_show_route()
	elif destination.is_empty() or _option(destination).is_empty():
		destination = ""
		_show_choice()
	else:
		_show_plan(_option(destination))


# --- Étapes ---------------------------------------------------------------------------------------

func _show_choice() -> void:
	var parent: VBoxContainer = context.shell.options
	context.shell.heading("Nouvelle route", "", "Touchez un marché sur la carte", Ui.NAV_EMBLEMS["marché"])
	var all := options()
	var open := all.filter(func(row: Dictionary) -> bool: return String(row["blocker"]).is_empty())
	if open.is_empty():
		var reason := "Aucun marché n’est à portée de vos caravanes."
		if not all.is_empty():
			reason = all[0]["blocker"]
		var line := Fiche.words(reason, "body", Fiche.SECONDARY)
		line.name = "AucuneDestination"
		parent.add_child(line)
		return
	for row: Dictionary in open.slice(0, LIST_LIMIT):
		var choice := Fiche.selection("%s · %s" % [Market.short_name(row["name"]), Market.per_hour(row["gain_per_hour"])],
			"Destination_" + String(row["market"]).replace(":", "_"), false, choose.bind(row["market"]))
		parent.add_child(choice)
	if open.size() > LIST_LIMIT:
		parent.add_child(Fiche.words("%d autres marchés sur la carte." % (open.size() - LIST_LIMIT), "caption", Fiche.SECONDARY))


func _show_plan(row: Dictionary) -> void:
	var parent: VBoxContainer = context.shell.options
	context.shell.heading(Market.short_name(row["name"]), "", "Nouvelle route · " + _kind_text(row), Ui.NAV_EMBLEMS["marché"])
	_add_estimate(parent, row)
	_add_escort(parent, {})
	var order := ["commerce", "ouvrir", destination]
	if not escort.is_empty():
		order.append(escort.duplicate())
	var cancel := Fiche.button("Annuler")
	cancel.name = "AnnulerRoute"
	cancel.pressed.connect(close)
	var command := _footer("Ouvrir la route", _submit_open, cancel, func() -> String:
		var reason: String = context.shell.action_reason(order)
		return reason if not reason.is_empty() else String(_option(destination).get("blocker", "")))
	command.name = "OuvrirRoute"


func _show_route() -> void:
	var parent: VBoxContainer = context.shell.options
	var atlas: Dictionary = context.territory_map()
	var route := _route(route_id)
	var view := Commerce.route_view(atlas, route_id, now())
	context.shell.heading(Market.short_name(view["name"]), "", "Route commerciale", Ui.NAV_EMBLEMS["marché"])
	var status := Fiche.words("", "body", Fiche.GREEN)
	status.name = "EtatCaravane"
	parent.add_child(status)
	var update := func() -> void:
		var current := _route(route_id)
		if current.is_empty():
			return
		status.text = Market.status_text(current, now())
		Fiche.style_words(status, "body", Fiche.GREEN if current["status"] == "running" else Fiche.RED)
	update.call()
	context.live_updates.append(update)
	if not view["estimate"].is_empty():
		_add_estimate(parent, view["estimate"])
	if int(route["trips"]) + int(route["intercepted"]) > 0:
		var tally := "%d voyage%s · %s écus" % [route["trips"], "s" if int(route["trips"]) > 1 else "", Format.number(int(route["earned"]))]
		if int(route["intercepted"]) > 0:
			tally += " · %d caravane%s perdue%s" % [route["intercepted"], "s" if int(route["intercepted"]) > 1 else "",
				"s" if int(route["intercepted"]) > 1 else ""]
		var line := Fiche.words(tally, "caption", Fiche.SECONDARY)
		line.name = "BilanRoute"
		parent.add_child(line)
	_add_escort(parent, route["escort"])
	context.campaigns.add_attrition(parent, "escort/" + route_id)
	if escort != route["escort"]:
		var order := ["commerce", "escorte", route_id, escort.duplicate()]
		var undo := Fiche.button("Annuler")
		undo.name = "AnnulerEscorte"
		undo.pressed.connect(func() -> void:
			escort = _route(route_id).get("escort", {}).duplicate()
			context.render(true))
		var command := _footer("Valider l’escorte", context.submit_order.bind(order), undo, func() -> String:
			return context.shell.action_reason(order))
		command.name = "ValiderEscorte"
		return
	var remove := Fiche.button("Confirmer la suppression" if confirm_close else "Supprimer la route")
	remove.name = "SupprimerRoute"
	remove.pressed.connect(_delete)
	if confirm_close:
		for key in Ui.BUTTON_TEXT_STATES:
			remove.add_theme_color_override(key, Fiche.RED)
	Fiche.footer_row(context.shell.footer, null, remove)
	if confirm_close:
		context.shell.footer.add_child(Fiche.words("La caravane en route est perdue ; l’escorte rentre à la capitale.",
			"caption", Fiche.SECONDARY))


# --- Blocs ------------------------------------------------------------------------------------------

## Gain par heure, aller-retour, cases étrangères, risque : ce qu’il faut savoir avant de valider.
func _add_estimate(parent: VBoxContainer, estimate: Dictionary) -> void:
	var gain := Fiche.fact("Gain estimé", Market.per_hour(estimate["gain_per_hour"]), Fiche.GREEN)
	gain.name = "GainEstime"
	parent.add_child(gain)
	parent.add_child(Fiche.words("%s écus par voyage · %d cases" % [Format.number(int(estimate["gain"])), int(estimate["distance"])],
		"caption", Fiche.SECONDARY))
	var trip := Fiche.fact("Aller-retour", Format.duration(int(estimate["trip_seconds"])))
	trip.name = "AllerRetour"
	parent.add_child(trip)
	var foreign: int = estimate["foreign_cells"].size()
	var lands := Fiche.fact("Terres étrangères", "Aucune" if foreign == 0 else
		"%d case%s · 2× plus lente%s" % [foreign, "s" if foreign > 1 else "", "s" if foreign > 1 else ""])
	lands.name = "CasesEtrangeres"
	parent.add_child(lands)
	var danger: Dictionary = estimate["risk"]
	var total := float(danger["total"])
	var risk := Fiche.fact("Risque", "Aucun" if total <= 0.0 else "%d %%" % maxi(1, roundi(total * 100.0)),
		Fiche.RED if total >= RISKY else Fiche.INK)
	risk.name = "Risque"
	parent.add_child(risk)
	var detail := risk_detail(danger)
	if not detail.is_empty():
		var caption := Fiche.words(detail, "caption", Fiche.RED if total >= RISKY else Fiche.SECONDARY)
		caption.name = "DetailRisque"
		parent.add_child(caption)


## Origine du risque et assaillants à attendre, pour régler l’escorte.
func risk_detail(danger: Dictionary) -> String:
	var parts := PackedStringArray()
	if float(danger["war"]) > 0.0:
		var names := PackedStringArray()
		for civ: String in danger["hostile"]:
			names.append(Commerce._civ_name(context.territory_map(), civ))
		parts.append("Guerre (%s) · patrouille de %s" % [", ".join(names),
			context.battle.unit_list(Commerce.interceptor_force(danger["war_cells"].size()), ", ")])
	if float(danger["bandits"]) > 0.0:
		parts.append("Pillards · bande de %s" % context.battle.unit_list(Commerce.bandit_force(float(danger["exposure"])), ", "))
	return " · ".join(parts)


## Escorte : un compteur par unité disponible, et le rappel que ces soldats sont immobilisés.
func _add_escort(parent: VBoxContainer, assigned: Dictionary) -> void:
	parent.add_child(Fiche.rule())
	var title := Fiche.words("Escorte", "section")
	parent.add_child(title)
	var reserve := Strategy.army(game_world)
	var shown := 0
	for unit: String in Strategy.UNITS:
		var available := int(reserve.get(unit, 0)) + int(assigned.get(unit, 0))
		var wanted := int(escort.get(unit, 0))
		if available <= 0 and wanted <= 0:
			continue
		shown += 1
		var line := Ui.row(6)
		line.name = "Escorte_" + unit
		parent.add_child(line)
		var label := Fiche.words("%s · %s disponible%s" % [Strategy.UNITS[unit]["name"], Format.troops(available), "s" if available > 1 else ""])
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(label)
		# Armées de masse (P2) : un pas adapté à la réserve (army_units.gd).
		var step := Strategy.ArmyUnits.picker_step(available)
		var soldier := String(Strategy.UNITS[unit]["name"]).to_lower()
		var less := Fiche.icon_button("−", "%s de moins" % Format.soldiers(step, soldier))
		less.name = "Moins_" + unit
		less.disabled = wanted <= 0
		less.pressed.connect(_step.bind(unit, -step, available))
		line.add_child(less)
		var count := Fiche.words(Format.troops(wanted), "number")
		count.name = "Effectif"
		count.custom_minimum_size.x = 26
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(count)
		var more := Fiche.icon_button("+", "%s de plus" % Format.soldiers(step, soldier))
		more.name = "Plus_" + unit
		more.disabled = wanted >= available
		more.pressed.connect(_step.bind(unit, step, available))
		line.add_child(more)
	var note := Fiche.words("", "caption", Fiche.SECONDARY)
	note.name = "RappelEscorte"
	if shown == 0:
		note.text = "Aucun soldat en réserve : formez des gardes à l’Académie pour escorter vos caravanes."
	else:
		var soldiers := Commerce.escort_size(escort)
		note.text = "Immobilisés tant qu’ils escortent : ni expédition, ni campagne, ni renfort." if soldiers == 0 else \
			"%s soldat%s immobilisé%s tant qu’%s escorte%s cette route : ni expédition, ni campagne, ni renfort." % [Format.troops(soldiers),
				"s" if soldiers > 1 else "", "s" if soldiers > 1 else "", "ils" if soldiers > 1 else "il", "nt" if soldiers > 1 else ""]
	parent.add_child(note)


func _step(unit: String, change: int, available: int) -> void:
	var count := clampi(int(escort.get(unit, 0)) + change, 0, available)
	if count == 0:
		escort.erase(unit)
	else:
		escort[unit] = count
	confirm_close = false
	context._feedback = ""
	context.render(true)


## Pied de fiche : action secondaire à gauche (Annuler), action principale avec sa raison d’attente.
func _footer(title: String, action: Callable, secondary: Button, blocker: Callable) -> Button:
	var command := Fiche.button(title, true)
	command.pressed.connect(action)
	Fiche.footer_row(context.shell.footer, secondary, command)
	var reason := Fiche.words("", "caption", Fiche.RED)
	context.shell.footer.add_child(reason)
	var update := func() -> void:
		reason.text = blocker.call()
		var sending := reason.text == "Envoi en cours"
		command.text = reason.text if sending else title
		reason.visible = not reason.text.is_empty() and not sending
		Fiche.availability(command, reason.text)
	update.call()
	context.live_updates.append(update)
	return command


# --- Ordres -----------------------------------------------------------------------------------------

func _submit_open() -> void:
	var order := ["commerce", "ouvrir", destination]
	if not escort.is_empty():
		order.append(escort.duplicate())
	_opening = destination
	context.submit_order(order)


func _delete() -> void:
	if not confirm_close:
		confirm_close = true
		context.render(true)
		return
	var order := ["commerce", "fermer", route_id]
	close()
	context.submit_order(order)


# --- Outils -----------------------------------------------------------------------------------------

func _remember() -> void:
	_return = {"view": context.view, "cell": context.map.selected_cell if context.view == "territoires" else "",
		"site": context.city.selected_site if context.view == "cité" and context.city.inspecting else ""}


## Affiche la carte des Territoires avec la fiche du tracé, puis cadre ce qui compte.
func _show() -> void:
	context._feedback = ""
	context._resource_open = ""
	context.caravan.opened = false
	context.valley_screen.opened = false
	context.campaigns.clear_view()
	context.map.selected_cell = ""
	context.map.cell_only = false
	if context.view != "territoires":
		context.navigate("territoires")
	else:
		context.render(false)
	_frame()


## Cadre la carte sur la capitale et les marchés atteignables, ou sur le chemin de la route.
func _frame() -> void:
	var atlas: Dictionary = context.territory_map()
	var cells: Array = []
	var origin := Commerce.origin_of(atlas, context.territory_seat())
	if not route_id.is_empty():
		cells = _route(route_id).get("path", []).duplicate()
	elif not destination.is_empty():
		cells = _option(destination).get("path", []).duplicate()
	else:
		for row: Dictionary in options():
			if String(row["blocker"]).is_empty():
				cells.append(row["market"])
	if not origin.is_empty():
		cells.append(origin)
	var tree := context.get_tree()
	if tree == null:
		return
	# La fiche se pose d’abord : la carte se cadre dans la place qu’elle laisse.
	await tree.process_frame
	await tree.process_frame
	if is_instance_valid(context) and opened and is_instance_valid(context.map.atlas):
		context.map.atlas.frame_cells(cells)


func _route(id: String) -> Dictionary:
	var state: Variant = context.territory_map().get(Commerce.KEY)
	if not state is Dictionary or not state.get("routes") is Dictionary:
		return {}
	var route: Variant = state["routes"].get(id)
	return route if route is Dictionary and route.get("owner") == context.territory_seat() else {}


func _route_to(market: String) -> String:
	var atlas: Dictionary = context.territory_map()
	for id: String in Commerce.routes_of(atlas, context.territory_seat()):
		if atlas[Commerce.KEY]["routes"][id]["market"] == market:
			return id
	return ""


func _option(market: String) -> Dictionary:
	if market.is_empty():
		return {}
	for row: Dictionary in options():
		if row["market"] == market:
			return row
	return {}


func _kind_text(row: Dictionary) -> String:
	match String(row["kind"]):
		"cite":
			return "cité du jeu"
		"capitale":
			return "Marché des Halles"
	return "votre marché" if row["market_owner"] == context.territory_seat() else "marché d’une autre cité"
