extends "res://scripts/screens/screen.gd"

const Map = preload("res://scripts/territory_map.gd")
const Format = preload("res://scripts/ui_format.gd")
const Route = preload("res://scripts/tutorial/route.gd")
const Text = preload("res://scripts/tutorial/texts.gd")


func refresh(id: String) -> void:
	if not Map.valid(id):
		return
	var world: World = game_world
	var atlas: Dictionary = context.territory_map()
	var data = Territory.seat_view(atlas, context.territory_seat())
	var terrain := Map.terrain(Map.coordinates(id))
	var desc: String = Map.TERRAINS[terrain]
	var kingdom: Dictionary = data["kingdoms"].get(id, {})
	if not kingdom.is_empty():
		context.bot_city.refresh(id, kingdom, data)
		return
	var owned: Dictionary = data["tiles"].get(id, {})
	var settlement: Dictionary = data["cities"].get(id, {})
	var owner: Dictionary = data["cities"].get(owned.get("city", ""), {})
	if not owner.is_empty() and owner["seat"] != data["seat"]:
		_show_ally(id, desc, owned, owner, atlas["seats"][owner["seat"]]["capital"])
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
	context.shell.heading(settlement["name"] if not settlement.is_empty() else Map.title(id),
		"%s · %s" % [desc, status])
	if data["bot_tiles"].has(id):
		action_button(context.shell.options, "Voir la cité", context.map.select_cell.bind(data["bot_tiles"][id]))
	if terrain == "eau":
		return
	context.campaigns.add_war_actions(context.shell.options, id)
	context.deposit.refresh(id, Territory.deposit(world, id, data))
	if id in Map.RAID_SITES:
		_risk(id, owned, data)
	if owned.is_empty():
		_influence(id, data, atlas["seats"])
		return
	if not settlement.is_empty() and id != data["capital"] and data["supplies"].has(id):
		context.shell.territory_clock("Caravane de vivres", data["supplies"][id]["end"])
	var work: Dictionary = data["work"].get(owned["city"], {})
	if work.get("tile", "") == id:
		context.shell.territory_clock("%s · Chantier" % Territory.BUILDINGS[work["kind"]]["name"], work["end"])
		return
	var building: String = owned["building"]
	if building == "academie":
		return
	if not building.is_empty():
		_structure(id, owned, data)
		return
	for kind in Territory.build_options(world, id, data):
		var spec: Dictionary = Territory.BUILDINGS[kind]
		var entry: VBoxContainer = context.shell.entry(spec["name"], spec["detail"], spec["icon"])
		context.shell.priced_action(entry, "Construire · " + String(spec["name"]), Territory.building_price(world, "build", id, kind, data),
			spec["seconds"], ["territoire", "build", id, kind], Territory.building_blocker.bind(world, "build", id, data), "")
		context.shell.options.add_child(Ui.rule())


func _show_ally(id: String, terrain: String, plot: Dictionary, owner: Dictionary, capital: String) -> void:
	var is_city: bool = id == plot["city"]
	var status := "Capitale alliée" if id == capital else ("Bourg allié" if is_city else "Terres de l’alliée · " + String(owner["name"]))
	context.shell.heading(owner["name"] if is_city else Map.title(id), "%s · %s" % [terrain, status])
	context.shell.options.add_child(Ui.label("Lecture seule", 14, Ui.MUTED))
	if is_city:
		if id != capital and context._remote_play and session.state == "connected":
			context.caravan.add_send_button(context.shell.options, id)
		var census := Ui.label("", 15, Ui.TEXT)
		context.shell.options.add_child(census)
		context.live_updates.append(func() -> void:
			var settlement: Dictionary = territory_data()["cities"][id]
			census.text = "%s habitants" % int(settlement["population"]))
	var kind: String = plot["building"]
	if Territory.BUILDINGS.has(kind):
		var spec: Dictionary = Territory.BUILDINGS[kind]
		context.shell.entry("%s · Niveau %s" % [spec["name"], plot["level"]],
			"Endommagé" if plot.get("damaged", false) else spec["detail"], spec["icon"])


func _influence(id: String, data: Dictionary, seats: Dictionary) -> void:
	var world: World = game_world
	for seat in seats:
		for settlement in seats[seat]["claims"]:
			var claim: Dictionary = seats[seat]["claims"][settlement]
			if claim["tile"] != id:
				continue
			var city_name: String = data["cities"][settlement]["name"]
			if seat != data["seat"]:
				context.shell.options.add_child(Ui.label("L’alliée rattache cette case à " + city_name + ".", 14, Ui.MUTED, false, true))
				return
			var progress := Ui.progress_bar()
			progress.max_value = Territory.claim_effort(id)
			var caption := Ui.label("", 14, Ui.MOSS, false, true)
			var guided: bool = context.tutorial.step_id() == "deposit" and context.tutorial.state.get("claimed") == id
			if guided:
				caption.name = "SuiviDuRattachement"
			context.shell.options.add_child(progress)
			context.shell.options.add_child(caption)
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
						Format.duration(ceili(remaining / Territory.pressure(world, settlement, id, 0, current)))])
			return
	var choices := Territory.claim_sources_in(data, id)
	if choices.is_empty():
		context.shell.options.add_child(Ui.label("Étendez d’abord la frontière d’une ville jusqu’à cette case.", 15, Ui.MUTED, false, true))
		return
	for settlement in choices:
		var seconds := ceili(Territory.claim_effort(id) / Territory.pressure(world, settlement, id, 0, data))
		var option := Ui.button("Rattacher à " + String(data["cities"][settlement]["name"]), true, "territoires")
		option.set_meta("guide_order", ["territoire", "claim", id, settlement])
		option.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		option.pressed.connect(context.submit_order.bind(["territoire", "claim", id, settlement]))
		var busy: bool = data["claims"].has(settlement)
		option.disabled = busy
		context.shell.options.add_child(option)
		context.shell.options.add_child(Ui.label("Une autre case est en cours de rattachement." if busy
			else Text.CLAIM_HINT % Format.duration(seconds), 14, Ui.MUTED, false, true))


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
		entry.add_child(Ui.label("Sous la protection d’un fortin", 14, Ui.MOSS))
	if int(owned["level"]) >= World.MAX_BUILDING_LEVEL:
		entry.add_child(Ui.label("Niveau maximum", 15, Ui.MOSS))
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
	context.shell.options.add_child(Ui.label(text, 14, Ui.ALERT if not protected else Ui.MOSS, false, true))
