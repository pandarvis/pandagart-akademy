extends "res://scripts/screens/screen.gd"

const DioramaData = preload("res://scripts/tile_diorama_data.gd")
const Map = preload("res://scripts/territory_map.gd")
const Format = preload("res://scripts/ui_format.gd")
const Route = preload("res://scripts/tutorial/route.gd")
const FirstSteps = preload("res://scripts/first_steps.gd")
const Influence = preload("res://scripts/territory_influence.gd")


var _selected_building := ""
var _selected_owner := ""


func reset_choices() -> void:
	_selected_building = ""
	_selected_owner = ""


func refresh(id: String) -> void:
	if not Map.valid(id):
		return
	var world: World = game_world
	var atlas: Dictionary = context.territory_map()
	var data = Territory.seat_view(atlas, context.territory_seat())
	var display := DioramaData.read(context, id)
	var city_info: Dictionary = display.city
	if not city_info.is_empty():
		context.shell.options.add_child(Fiche.words(city_info.rank_text, "caption", Fiche.SECONDARY))
	for group: Dictionary in display.troops:
		context.shell.options.add_child(Fiche.words(DioramaData.army_text(group), "body"))
	var terrain := Map.terrain(Map.coordinates(id))
	var desc: String = Map.TERRAINS[terrain]
	var kingdom: Dictionary = data["kingdoms"].get(id, {})
	if not kingdom.is_empty():
		context.bot_city.refresh(id, kingdom, data)
		context.campaigns.add_blockade_actions(context.shell.options, id)
		return
	var owned: Dictionary = data["tiles"].get(id, {})
	var settlement: Dictionary = data["cities"].get(id, {})
	var owner: Dictionary = data["cities"].get(owned.get("city", ""), {})
	if not owner.is_empty() and owner["seat"] != data["seat"]:
		_show_ally(id, desc, owned, owner, atlas["seats"][owner["seat"]]["capital"])
		context.campaigns.add_blockade_actions(context.shell.options, id)
		context.campaigns.add_war_actions(context.shell.options, id)
		context.deposit.refresh(id, Territory.deposit(world, id, data), false, Map.deposit_slots(id, owned))
		return
	var status := "Territoire neutre"
	if not settlement.is_empty():
		status = "Capitale" if id == data["capital"] else "Bourg autonome"
	elif not owned.is_empty():
		status = owner["name"]
	elif data["bot_tiles"].has(id):
		status = "Terres de %s" % context.campaigns.war_place(data["bot_tiles"][id])
	elif id in Map.RAID_SITES:
		status = "Repaire"
	var raided := owned.is_empty() and FirstSteps.threatening(world, id)
	if raided:
		status = "Pillards"
	context.shell.heading(settlement["name"] if not settlement.is_empty() else Map.title(id),
		"", "%s · %s" % [desc, status], Ui.NAV_EMBLEMS["territoires"])
	if not owned.is_empty() and settlement.is_empty():
		_stability(id)
	if data["bot_tiles"].has(id):
		action_button(context.shell.options, "Voir la cité", context.map.select_cell.bind(data["bot_tiles"][id]), false, true)
	if terrain == "eau":
		return
	context.campaigns.add_blockade_actions(context.shell.options, id)
	context.campaigns.add_war_actions(context.shell.options, id)
	context.deposit.refresh(id, Territory.deposit(world, id, data))
	if id in Map.RAID_SITES:
		_risk(id, owned, data)
	if raided:
		_pillagers()
		return
	if owned.is_empty():
		_influence(id, data, atlas["seats"])
		return
	if not settlement.is_empty() and id != data["capital"] and data["supplies"].has(id):
		context.shell.territory_clock("Caravane de vivres", data["supplies"][id]["end"])
	var work: Dictionary = data["work"].get(owned["city"], {})
	if work.get("tile", "") == id:
		context.shell.show_progress(context.shell.footer, "%s · Chantier" % Territory.BUILDINGS[work["kind"]]["name"], work["start"], work["end"])
		return
	var building: String = owned["building"]
	if building == "academie":
		return
	if not building.is_empty():
		_structure(id, owned, data)
		return
	var choices := Territory.build_options(world, id, data)
	if choices.is_empty():
		return
	if _selected_building not in choices:
		_selected_building = choices[0]
	context.shell.options.add_child(Fiche.words("Chantier", "section"))
	for kind in choices:
		var spec: Dictionary = Territory.BUILDINGS[kind]
		context.shell.options.add_child(Fiche.selection(spec["name"], "Chantier_" + kind,
			kind == _selected_building, _choose_building.bind(kind)))
	var kind := _selected_building
	var spec: Dictionary = Territory.BUILDINGS[kind]
	context.shell.options.add_child(Fiche.words(spec["detail"]))
	context.shell.priced_action(context.shell.options, "Construire · " + String(spec["name"]),
		Territory.building_price(world, "build", id, kind, data), spec["seconds"],
		["territoire", "build", id, kind], Territory.building_blocker.bind(world, "build", id, data), "")


## Une bande des premières minutes campe ici : on la chasse avant de rattacher la case.
func _pillagers() -> void:
	var encounter: Dictionary = FirstSteps.Strategy.ENCOUNTERS[FirstSteps.SITE]
	context.shell.entry(encounter["enemy"], context.battle.unit_list(encounter["units"]), "expéditions")
	context.shell.options.add_child(Fiche.words(
		"Ils ne détruisent rien, mais la case ne peut pas rejoindre vos terres tant qu’ils y campent.",
		"caption", Fiche.SECONDARY))
	var challenge := action_button(context.shell.options, "Chasser les pillards", context.expedition.visit_pillagers, true, true)
	challenge.name = "ChasserPillards"


## Case tenue au-delà de la capacité d'influence : habitants manquants et délai avant la perte.
func _stability(id: String) -> void:
	var line := Fiche.words("", "body", Fiche.RED)
	line.name = "CaseInstable"
	context.shell.options.add_child(line)
	var remaining := ProgressBar.new()
	remaining.show_percentage = false
	remaining.custom_minimum_size.y = 5
	remaining.max_value = Influence.GRACE
	Fiche.style_progress(remaining, Fiche.RED)
	context.shell.options.add_child(remaining)
	var update := func() -> void:
		var plot: Dictionary = context.territory_map()["tiles"].get(id, {})
		var missing: int = context.map.influence_summary()["missing"].get(id, -1)
		if missing >= 0:
			line.text = Influence.tile_status(plot, missing, game_world.now)
		elif Influence.is_unstable(plot):
			line.text = "Instable : la population suffit de nouveau. La case se stabilise à la prochaine heure."
		else:
			line.text = ""
		line.visible = not line.text.is_empty()
		remaining.visible = Influence.is_unstable(plot) and missing >= 0
		if remaining.visible:
			remaining.value = Influence.loss_remaining(plot, game_world.now)
			remaining.accessibility_name = "Délai avant perte · " + Format.duration(int(remaining.value))
	update.call()
	context.live_updates.append(update)
	_influence_button("Stabiliser", ["territoire", "stabilize", id], func() -> int:
		if not context.map.influence_summary()["missing"].has(id):
			return 0
		return Influence.stabilize_price(context.territory_map()["tiles"].get(id, {}), game_world.now))


func _influence_button(title: String, order: Array, price_for: Callable) -> void:
	var button := action_button(context.shell.options, title, context.submit_order.bind(order, ""), true, true)
	button.name = title.replace("é", "e")
	var update := func() -> void:
		var price: int = price_for.call()
		button.visible = price > 0
		if not button.visible:
			return
		button.text = "%s · %s écus" % [title, Format.grouped(price)]
		var blocker: String = context.shell.action_reason(order)
		if blocker.is_empty() and not game_world.can_afford({"ecus": price}):
			blocker = "Il manque des écus."
		button.disabled = not blocker.is_empty()
		button.tooltip_text = blocker
	update.call()
	context.live_updates.append(update)


func _choose_building(kind: String) -> void:
	_selected_building = kind
	context.render(true)


func _choose_owner(id: String) -> void:
	_selected_owner = id
	context.render(true)


func _show_ally(id: String, terrain: String, plot: Dictionary, owner: Dictionary, capital: String) -> void:
	var is_city: bool = id == plot["city"]
	var capital_name: String = context.territory_map().cities[capital].name
	var status := "Capitale" if id == capital else ("Bourg" if is_city else "Terres")
	status += " · La cité de " + capital_name
	context.shell.heading(owner["name"] if is_city else Map.title(id), "", "%s · %s" % [terrain, status], Ui.NAV_EMBLEMS["territoires"])
	context.shell.options.add_child(Fiche.words("Lecture seule", "caption", Fiche.SECONDARY))
	if Influence.is_unstable(plot):
		context.shell.options.add_child(Fiche.words("La cité de %s manque d’habitants pour tenir cette case." % capital_name,
			"caption", Fiche.RED))
	if is_city:
		if id != capital and context._remote_play and session.state == "connected":
			context.caravan.add_send_button(context.shell.options, id)
		var census := Fiche.words("")
		context.shell.options.add_child(census)
		context.live_updates.append(func() -> void:
			var settlement: Dictionary = territory_data()["cities"][id]
			census.text = "%s habitants" % int(settlement["population"]))
	var kind: String = plot["building"]
	if Territory.BUILDINGS.has(kind):
		var spec: Dictionary = Territory.BUILDINGS[kind]
		var entry: VBoxContainer = context.shell.entry("%s · Niveau %s" % [spec["name"], plot["level"]],
			"Endommagé" if plot.get("damaged", false) else spec["detail"], spec["icon"])
		if kind == "marche":
			# Marché de l’autre cité : une destination de vos routes commerciales.
			context.market.add_market_link(entry, id)


func _influence(id: String, data: Dictionary, seats: Dictionary) -> void:
	var world: World = game_world
	for seat in seats:
		for settlement in seats[seat]["claims"]:
			var claim: Dictionary = seats[seat]["claims"][settlement]
			if claim["tile"] != id:
				continue
			var city_name: String = data["cities"][settlement]["name"]
			if seat != data["seat"]:
				context.shell.options.add_child(Fiche.words("La cité de %s rattache cette case à %s." % [data.cities[seats[seat].capital].name, city_name], "caption", Fiche.SECONDARY))
				return
			var progress := Ui.progress_bar()
			Fiche.style_progress(progress)
			# Une revendication lancée avant la règle actuelle garde son reste : la barre l’englobe.
			progress.max_value = maxf(Territory.claim_effort(id, settlement), float(claim["remaining"]))
			var caption := Fiche.words("", "caption", Fiche.GREEN)
			var guided: bool = context.tutorial.step_id() == "deposit" and context.tutorial.state.get("claimed") == id
			if guided:
				caption.name = "SuiviDuRattachement"
			context.shell.footer.show()
			context.shell.footer.add_child(Fiche.rule())
			context.shell.footer.add_child(caption)
			context.shell.footer.add_child(progress)
			_influence_button("Accélérer", ["territoire", "accelerate_claim", id], func() -> int:
				return int(Territory.claim_acceleration(game_world, territory_data(), id).get("price", 0)))
			context.live_updates.append(func() -> void:
				var current := territory_data()
				if current["claims"].get(settlement, {}).get("tile") != id:
					return
				var remaining: float = float(current["claims"][settlement]["remaining"])
				progress.value = progress.max_value - remaining
				if guided:
					caption.text = Route.claim_message(world, current, id, settlement)
				else:
					caption.text = "Rattachement à %s · %s" % [city_name,
						Format.duration(ceili(remaining / Territory.pressure(world, settlement, id, 0, current)))]
				progress.accessibility_name = caption.text)
			return
	var choices := Territory.claim_sources_in(data, id)
	if choices.is_empty():
		context.shell.options.add_child(Fiche.words("Étendez d’abord la frontière d’une ville jusqu’à cette case.", "body", Fiche.SECONDARY))
		return
	if _selected_owner not in choices:
		# Ville proposée d’office : la plus proche de la case (la capitale à égalité),
		# celle dont l’effort de rattachement est le plus faible.
		_selected_owner = Territory.nearest_claim_city(data, id)
	if choices.size() > 1:
		context.shell.options.add_child(Fiche.words("Ville de rattachement", "section"))
		for settlement: String in choices:
			context.shell.options.add_child(Fiche.selection(data["cities"][settlement]["name"],
				"Rattachement_" + settlement, settlement == _selected_owner, _choose_owner.bind(settlement)))
	var settlement := _selected_owner
	var summary: Dictionary = context.map.influence_summary()
	if int(summary["used"]) >= int(summary["capacity"]):
		var missing := Influence.residents_needed(int(summary["used"]) + 1, int(summary["population"]),
			world.building_level("academie"))
		var warning := Fiche.words("%s : au-delà de la capacité, la case la plus lointaine deviendra instable. Il manquera %d habitant%s." %
			[Influence.label(summary), missing, "s" if missing > 1 else ""], "caption", Fiche.RED)
		warning.name = "AlerteInfluence"
		context.shell.options.add_child(warning)
	var seconds := ceili(Territory.claim_effort(id, settlement) / Territory.pressure(world, settlement, id, 0, data))
	var order := ["territoire", "claim", id, settlement]
	context.shell.folio_action(context.shell.options, context.shell.footer,
		"Rattacher à " + String(data["cities"][settlement]["name"]), {}, seconds, order,
		func() -> String:
			return "Une autre case est en cours de rattachement." if territory_data()["claims"].has(settlement) else "")



func _structure(id: String, owned: Dictionary, data: Dictionary) -> void:
	var world: World = game_world
	var kind: String = owned["building"]
	var spec: Dictionary = Territory.BUILDINGS[kind]
	var note: String = spec["detail"]
	if owned.get("damaged", false):
		note = "Endommagé. Les rendements et l’influence reprennent après réparation."
	elif kind in ["scierie", "ferme", "carriere"]:
		note = "Qualité du terrain %s/3 · %s" % [Map.quality(Map.coordinates(id)), note]
	var entry: VBoxContainer = context.shell.entry("%s · Niveau %s" % [spec["name"], owned["level"]], note, spec["icon"])
	if Territory.is_protected_in(data, id) and kind != "fortin":
		entry.add_child(Fiche.words("Sous la protection d’un fortin", "caption", Fiche.GREEN))
	if kind == "marche":
		# Fiche du marché : routes tenues sur routes possibles, gain par heure, « Nouvelle route ».
		context.market.add_routes(entry)
	if int(owned["level"]) >= World.MAX_BUILDING_LEVEL:
		entry.add_child(Fiche.words("Niveau maximum", "body", Fiche.GREEN))
		if not owned.get("damaged", false):
			return
	var action := "repair" if owned.get("damaged", false) else "upgrade"
	context.shell.priced_action(entry, "Réparer" if action == "repair" else "Améliorer",
		Territory.building_price(world, action, id, "", data), Territory.building_duration(world, action, id, "", data),
		["territoire", action, id], Territory.building_blocker.bind(world, action, id, data), "")


func _risk(id: String, owned: Dictionary, data: Dictionary) -> void:
	var world: World = game_world
	var text := "Frontière exposée à des raids. Un fortin voisin peut couvrir cette case."
	var protected := Territory.is_protected_in(data, id)
	if protected:
		text = "Case couverte par un fortin."
	elif owned.get("damaged", false) and int(owned.get("raid_at", 0)) > 0:
		text = "Une nouvelle attaque menace la structure dans %s." % Format.duration(int(owned["raid_at"]) - world.now)
	elif int(owned.get("raid_at", 0)) > 0 and Territory.has_watch(world, id, data):
		text = "La tour de guet a repéré un raid dans %s." % Format.duration(int(owned["raid_at"]) - world.now)
	context.shell.options.add_child(Fiche.words(text, "caption", Fiche.RED if not protected else Fiche.GREEN))
