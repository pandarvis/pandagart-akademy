extends RefCounted

const Map = preload("res://scripts/territory_map.gd")
const Territory = preload("res://scripts/territory.gd")
const Ui = preload("res://scripts/ui.gd")
const World = preload("res://scripts/world.gd")

var _game: Control


func _init(game: Control) -> void:
	_game = game


func _data() -> Dictionary:
	return Territory.seat_view(_game._territory_map(), _game._territory_seat())


func show_cell(id: String) -> void:
	if not Map.valid(id):
		return
	var world: World = _game.world
	var atlas: Dictionary = _game._territory_map()
	var data := Territory.seat_view(atlas, _game._territory_seat())
	var terrain := Map.terrain(Map.coordinates(id))
	var desc: String = Map.TERRAINS[terrain]
	var kingdom: Dictionary = data["kingdoms"].get(id, {})
	if not kingdom.is_empty():
		_game._heading(kingdom["name"], "Cité indépendante")
		show_deposit(id, Territory.deposit(world, id, data))
		_game._options.add_child(Ui.label("Un bourg humain du Val.", 15, Ui.MUTED, false, true))
		return
	var owned: Dictionary = data["tiles"].get(id, {})
	var settlement: Dictionary = data["cities"].get(id, {})
	var owner: Dictionary = data["cities"].get(owned.get("city", ""), {})
	if not owner.is_empty() and owner["seat"] != data["seat"]:
		_show_ally(id, desc, owned, owner, atlas["seats"][owner["seat"]]["capital"])
		show_deposit(id, Territory.deposit(world, id, data), false, Map.deposit_slots(id, owned))
		return
	var status := "Territoire neutre"
	if not settlement.is_empty():
		status = "Capitale" if id == data["capital"] else "Bourg autonome"
	elif not owned.is_empty():
		status = owner["name"]
	_game._heading(settlement["name"] if not settlement.is_empty() else Map.title(id),
		"%s · %s" % [desc, status])
	if terrain == "eau":
		return
	show_deposit(id, Territory.deposit(world, id, data))
	if id in Map.RAID_SITES:
		_risk(id, owned, data)
	if owned.is_empty():
		_influence(id, data, atlas["seats"])
		return
	if not settlement.is_empty():
		_settlement(id, owned, settlement, data)
	var work: Dictionary = data["work"].get(owned["city"], {})
	if work.get("tile", "") == id:
		_clock("%s · Chantier" % Territory.BUILDINGS[work["kind"]]["name"], work["end"])
		return
	var building: String = owned["building"]
	if building == "academie":
		return
	if not building.is_empty():
		_structure(id, owned, data)
		return
	for kind in Territory.build_options(world, id, data):
		var spec: Dictionary = Territory.BUILDINGS[kind]
		var entry: VBoxContainer = _game._entry(spec["name"], spec["detail"], spec["icon"])
		_game._priced_action(entry, "Construire · " + String(spec["name"]), Territory.building_price(world, "build", id, kind, data),
			spec["seconds"], ["territoire", "build", id, kind], Territory.building_blocker.bind(world, "build", id, data), "")
		_game._options.add_child(Ui.rule())


func show_deposit(id: String, site: Dictionary, in_population := false, ally_slots := -1) -> void:
	if site.is_empty():
		return
	var world: World = _game.world
	var resource: String = site["resource"]
	var resource_name := world.resource_name(resource)
	var cell_name := Map.title(id)
	var panel := Ui.panel(Ui.box(Ui.PANEL, Ui.LINE, 10, 8, 6))
	_game._options.add_child(panel)
	var content := Ui.stack(5)
	panel.add_child(content)
	var row := Ui.row(7)
	content.add_child(row)
	row.add_child(Ui.texture_icon(Ui.RESOURCE_EMBLEMS[resource], 26))
	var info := Ui.stack(1)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	if in_population:
		info.add_child(Ui.label(cell_name, 16, Ui.TEXT, false, true))
	info.add_child(Ui.label(resource_name, 13 if in_population else 17, Ui.TEXT, false, true))
	if not in_population:
		info.add_child(Ui.label("Richesse · %s par homme et par heure" % _game._decimal(site["richness"]),
			13, Ui.MUTED, false, true))
	if ally_slots >= 0:
		info.add_child(Ui.label("%s postes · Effectif et production privés" % ally_slots, 13, Ui.MUTED, false, true))
		return

	var staffing := Ui.label("", 13, Ui.MUTED)
	var output := Ui.label("", 14, Ui.MOSS, false, true)
	info.add_child(staffing)
	info.add_child(output)
	var controlled: bool = site["slots"] > 0
	var release: Button
	var assign: Button
	var available: Label
	var empty: Label
	if controlled:
		release = Ui.worker_button(id, cell_name, -1)
		assign = Ui.worker_button(id, cell_name, 1)
		for count in [-1, 1]:
			var button := assign if count > 0 else release
			button.pressed.connect(_game._apply.bind(["territoire", "workers", id, str(count)]))
			row.add_child(button)
		if not in_population:
			available = Ui.label("", 13, Ui.MOSS)
			content.add_child(available)
			empty = Ui.label("Sans homme, ce gisement ne produit rien.", 13, Ui.MUTED, false, true)
			content.add_child(empty)
	if in_population:
		var visit := Ui.button("Voir sur la carte", false, "territoires")
		visit.accessibility_name = "Voir %s sur la carte" % cell_name
		visit.pressed.connect(_game._open_deposit_cell.bind(id))
		content.add_child(visit)
	_game._live_updates.append(func() -> void:
		var current := Territory.deposit(world, id, _data())
		var workers: int = current["workers"]
		var slots: int = current["slots"]
		staffing.text = "%s / %s postes" % [workers, slots]
		output.text = "%s %s/h" % [_game._decimal(current["production"]), resource_name.to_lower()]
		if controlled:
			var free := world.free_workers()
			release.disabled = workers <= 0
			assign.disabled = workers >= slots or free <= 0
			if available != null:
				available.text = "1 habitant libre" if free == 1 else "%s habitants libres" % free
				empty.visible = workers == 0)


func _show_ally(id: String, terrain: String, plot: Dictionary, owner: Dictionary, capital: String) -> void:
	var is_city: bool = id == plot["city"]
	var status := "Capitale alliée" if id == capital else ("Bourg allié" if is_city else "Terres de l’alliée · " + String(owner["name"]))
	_game._heading(owner["name"] if is_city else Map.title(id), "%s · %s" % [terrain, status])
	_game._options.add_child(Ui.label("Lecture seule", 14, Ui.MUTED))
	if is_city:
		var census := Ui.label("", 15, Ui.TEXT)
		_game._options.add_child(census)
		_game._live_updates.append(func() -> void:
			var settlement: Dictionary = _data()["cities"][id]
			census.text = "%s habitants · %s vivres en réserve" % [int(settlement["population"]), _game._number(settlement["food"])])
		if id != capital:
			_game._options.add_child(Ui.label("Spécialité · " + Territory.SPECIALTIES[owner["specialty"]], 14, Ui.MUTED))
	var kind: String = plot["building"]
	if Territory.BUILDINGS.has(kind):
		var spec: Dictionary = Territory.BUILDINGS[kind]
		_game._entry("%s · Niveau %s" % [spec["name"], plot["level"]],
			"Endommagé" if plot.get("damaged", false) else spec["detail"], spec["icon"])


func _influence(id: String, data: Dictionary, seats: Dictionary) -> void:
	var world: World = _game.world
	for seat in seats:
		for settlement in seats[seat]["claims"]:
			var claim: Dictionary = seats[seat]["claims"][settlement]
			if claim["tile"] != id:
				continue
			var city_name: String = data["cities"][settlement]["name"]
			if seat != data["seat"]:
				_game._options.add_child(Ui.label("L’alliée rattache cette case à " + city_name + ".", 14, Ui.MUTED, false, true))
				return
			var progress := Ui.progress_bar()
			progress.max_value = Territory.claim_effort(id)
			var caption := Ui.label("", 14, Ui.MOSS, false, true)
			_game._options.add_child(progress)
			_game._options.add_child(caption)
			_game._live_updates.append(func() -> void:
				var current := _data()
				var remaining: float = float(current["claims"][settlement]["remaining"])
				progress.value = progress.max_value - remaining
				caption.text = "Rattachement à %s · %s" % [city_name,
					_game._duration(ceili(remaining / Territory.pressure(world, settlement, id, 0, current)))])
			return
	var choices := Territory.claim_sources_in(data, id)
	if choices.is_empty():
		_game._options.add_child(Ui.label("Étendez d’abord la frontière d’une ville jusqu’à cette case.", 15, Ui.MUTED, false, true))
		return
	for settlement in choices:
		var seconds := ceili(Territory.claim_effort(id) / Territory.pressure(world, settlement, id, 0, data))
		var option := Ui.button("Rattacher à " + String(data["cities"][settlement]["name"]), true, "territoires")
		option.pressed.connect(_game._apply.bind(["territoire", "claim", id, settlement]))
		var busy: bool = data["claims"].has(settlement)
		option.disabled = busy
		_game._options.add_child(option)
		_game._options.add_child(Ui.label("Une autre case est en cours de rattachement." if busy
			else "Influence nécessaire · env. " + _game._duration(seconds), 14, Ui.MUTED, false, true))


func _structure(id: String, owned: Dictionary, data: Dictionary) -> void:
	var world: World = _game.world
	var kind: String = owned["building"]
	var spec: Dictionary = Territory.BUILDINGS[kind]
	var note: String = spec["detail"]
	if owned.get("damaged", false):
		note = "Endommagé. Les rendements et l’influence reprennent après réparation."
	elif kind in ["scierie", "ferme", "carriere"]:
		note = "Qualité du terrain %s/3 · %s" % [Map.quality(Map.coordinates(id)), note]
	var entry: VBoxContainer = _game._entry("%s · Niveau %s" % [spec["name"], owned["level"]], note, spec["icon"])
	if Territory.is_protected_in(data, id) and kind != "fortin":
		entry.add_child(Ui.label("Sous la protection d’un fortin", 14, Ui.MOSS))
	var action := "repair" if owned.get("damaged", false) else "upgrade"
	_game._priced_action(entry, "Réparer" if action == "repair" else "Améliorer",
		Territory.building_price(world, action, id, "", data), Territory.building_duration(world, action, id, "", data),
		["territoire", action, id], Territory.building_blocker.bind(world, action, id, data), "")


func _risk(id: String, owned: Dictionary, data: Dictionary) -> void:
	var world: World = _game.world
	var text := "Frontière exposée à des raids. Un fortin voisin peut couvrir cette case."
	var protected := Territory.is_protected_in(data, id)
	if protected:
		text = "Case couverte par un fortin."
	elif owned.get("damaged", false) and int(owned.get("raid_at", 0)) > 0:
		text = "Une nouvelle attaque menace la structure dans %s." % _game._duration(int(owned["raid_at"]) - world.now)
	elif int(owned.get("raid_at", 0)) > 0 and Territory.has_watch(world, id, data):
		text = "La tour de guet a repéré un raid dans %s." % _game._duration(int(owned["raid_at"]) - world.now)
	_game._options.add_child(Ui.label(text, 14, Ui.ALERT if not protected else Ui.MOSS, false, true))


func _settlement(id: String, owned: Dictionary, settlement: Dictionary, data: Dictionary) -> void:
	var world: World = _game.world
	var capital: bool = id == data["capital"]
	var census := Ui.label("", 16, Ui.TEXT, false, true)
	var granary := Ui.label("", 14, Ui.MOSS, false, true)
	_game._options.add_child(census)
	_game._options.add_child(granary)
	_game._live_updates.append(func() -> void:
		var current := _data()
		var residents: Dictionary = current["cities"][id]
		var rates := Territory.food(world, id, current)
		var balance := float(rates["balance"])
		var store := float(residents["food"])
		var population := int(residents["population"])
		census.text = "%s / %s habitants · %s niveau %s" % [population, rates["housing"],
			"Académie" if capital else "Prévôté", world.building_level("academie") if capital else owned["level"]]
		var variation := ("%s%.1f/h" % ["+" if balance >= 0.0 else "", balance]).replace(".0/h", "/h").replace(".", ",")
		granary.text = "%s vivres en réserve · %s" % [_game._number(store), variation]
		granary.add_theme_color_override("font_color", Ui.ALERT if balance < 0.0 else Ui.MOSS)
		if balance < 0.0:
			granary.text += " · " + ("Pénurie" if store <= 0.00001
				else "Réserves pour " + _game._duration(ceili(store / -balance * 3600.0))))
	if capital:
		var enter := Ui.button("Entrer dans la cité", true)
		enter.pressed.connect(_game._select_view.bind("cité"))
		_game._options.add_child(enter)
		show_research()
		return
	_game._options.add_child(Ui.label("Spécialité du bourg", 15, Ui.TEXT))
	var specialties := GridContainer.new()
	specialties.columns = 2
	specialties.add_theme_constant_override("h_separation", 6)
	specialties.add_theme_constant_override("v_separation", 6)
	_game._options.add_child(specialties)
	for kind in Territory.SPECIALTIES:
		var choice := Ui.button(Territory.SPECIALTIES[kind], settlement["specialty"] == kind)
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.pressed.connect(_game._apply.bind(["territoire", "specialty", id, kind]))
		specialties.add_child(choice)
	var home: Dictionary = data["cities"][data["capital"]]
	if data["supplies"].has(id):
		_clock("Caravane de vivres", data["supplies"][id]["end"])
	else:
		var shipment := Ui.stack(3)
		_game._options.add_child(shipment)
		var supply := Ui.button("Envoyer %s vivres" % Territory.SUPPLY_AMOUNT, false, "marché")
		supply.pressed.connect(_game._apply.bind(["territoire", "supply", id]))
		shipment.add_child(supply)
		var source := Ui.label("Depuis le grenier de " + String(home["name"]), 13, Ui.MUTED)
		source.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		shipment.add_child(source)
		_game._live_updates.append(func() -> void:
			supply.disabled = float(_data()["cities"][data["capital"]]["food"]) < Territory.SUPPLY_AMOUNT)
	if settlement["specialty"] == "recherche":
		_game._options.add_child(Ui.label("Les savants accélèrent la recherche financée à " + String(home["name"]) + ".",
			14, Ui.MOSS, false, true))


func show_research() -> void:
	var world: World = _game.world
	var data := _data()
	var rate := Territory.research_rate(world, data)
	_game._options.add_child(Ui.rule())
	var entry: VBoxContainer = _game._entry("Cartographie runique",
		"Les caravanes de vivres mettent 20 % de temps en moins. Les bourgs savants accélèrent l’étude.", "academie")
	if data["surveyed"]:
		entry.add_child(Ui.label("Étude achevée", 14, Ui.MOSS))
	elif not data["research"].is_empty():
		var text := Ui.label("", 14, Ui.MOSS)
		entry.add_child(text)
		_game._live_updates.append(func() -> void:
			text.text = "En cours · " + _game._duration(ceili(float(_data()["research"]["remaining"]) / rate)))
	else:
		_game._priced_action(entry, "Financer la recherche", Territory.RESEARCH_PRICE,
			ceili(Territory.RESEARCH_EFFORT / rate), ["territoire", "research"], func() -> String: return "", "")


func _clock(title: String, due: int) -> void:
	var text := Ui.label("", 15, Ui.MOSS, false, true)
	_game._options.add_child(text)
	_game._live_updates.append(func() -> void:
		text.text = title + " · " + _game._duration(due - _game.world.now))
