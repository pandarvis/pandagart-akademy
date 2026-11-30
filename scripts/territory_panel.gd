extends RefCounted

const Map = preload("res://scripts/territory_map.gd")
const Territory = preload("res://scripts/territory.gd")
const Ui = preload("res://scripts/ui.gd")
const World = preload("res://scripts/world.gd")

var _game: Control


func _init(game: Control) -> void:
	_game = game


func show_cell(id: String) -> void:
	if not Map.valid(id):
		return
	var world: World = _game.world
	var terrain := Map.terrain(Map.coordinates(id))
	var desc: String = Map.TERRAINS[terrain]
	var kingdom: Array = Map.KINGDOMS.get(id, [])
	if not kingdom.is_empty():
		_game._heading(kingdom[1], "Cité indépendante")
		_game._options.add_child(Ui.label("Un bourg humain du Val.", 15, Ui.MUTED, false, true))
		return
	var owned := Territory.tile(world, id)
	var settlement := Territory.city(world, id)
	var status := "Territoire neutre"
	if not settlement.is_empty():
		status = "Capitale" if id == Map.ORIGIN else "Bourg autonome"
	elif not owned.is_empty():
		status = _owner_name(world, owned["city"])
	_game._heading(settlement["name"] if not settlement.is_empty() else Map.title(id),
		"%s · %s" % [desc, status])
	if terrain == "eau":
		return
	if id in Map.RAID_SITES:
		_risk(id, owned)
	if owned.is_empty():
		_influence(id)
		return
	if not settlement.is_empty():
		_settlement(id, owned, settlement)
	var work: Dictionary = Territory.state(world)["work"].get(owned["city"], {})
	if work.get("tile", "") == id:
		_clock("%s · Chantier" % Territory.BUILDINGS[work["kind"]]["name"], work["end"])
		return
	var building: String = owned["building"]
	if building == "academie":
		return
	if not building.is_empty():
		_structure(id, owned)
		return
	for kind in Territory.build_options(world, id):
		var spec: Dictionary = Territory.BUILDINGS[kind]
		var entry: VBoxContainer = _game._entry(spec["name"], spec["detail"], spec["icon"])
		_game._priced_action(entry, "Construire · " + String(spec["name"]), Territory.building_price(world, "build", id, kind),
			spec["seconds"], ["territoire", "build", id, kind], Territory.building_blocker.bind(world, "build", id), "")
		_game._options.add_child(Ui.rule())


func _owner_name(world: World, id: String) -> String:
	return Territory.city(world, id)["name"]


func _influence(id: String) -> void:
	var world: World = _game.world
	var data := Territory.state(world)
	for settlement in data["claims"]:
		var claim: Dictionary = data["claims"][settlement]
		if claim["tile"] != id:
			continue
		var progress := Ui.progress_bar()
		progress.max_value = Territory.claim_effort(id)
		var caption := Ui.label("", 14, Ui.MOSS, false, true)
		_game._options.add_child(progress)
		_game._options.add_child(caption)
		_game._live_updates.append(func() -> void:
			var remaining: float = float(claim["remaining"])
			progress.value = progress.max_value - remaining
			caption.text = "Rattachement à %s · %s" % [_owner_name(world, settlement),
				_game._duration(ceili(remaining / Territory.pressure(world, settlement, id)))])
		return
	var choices := Territory.claim_sources(world, id)
	if choices.is_empty():
		_game._options.add_child(Ui.label("Étendez d’abord la frontière d’une ville jusqu’à cette case.", 15, Ui.MUTED, false, true))
		return
	for settlement in choices:
		var seconds := ceili(Territory.claim_effort(id) / Territory.pressure(world, settlement, id))
		var option := Ui.button("Rattacher à " + _owner_name(world, settlement), true, "territoires")
		option.pressed.connect(_game._apply.bind(["territoire", "claim", id, settlement]))
		var busy: bool = data["claims"].has(settlement)
		option.disabled = busy
		_game._options.add_child(option)
		_game._options.add_child(Ui.label("Une autre case est en cours de rattachement." if busy
			else "Influence nécessaire · env. " + _game._duration(seconds), 14, Ui.MUTED, false, true))


func _structure(id: String, owned: Dictionary) -> void:
	var world: World = _game.world
	var kind: String = owned["building"]
	var spec: Dictionary = Territory.BUILDINGS[kind]
	var note: String = spec["detail"]
	if owned.get("damaged", false):
		note = "Endommagé. Les rendements et l’influence reprennent après réparation."
	elif kind in ["scierie", "ferme", "carriere"]:
		note = "Qualité du terrain %s/3 · %s" % [Map.quality(Map.coordinates(id)), note]
	var entry: VBoxContainer = _game._entry("%s · Niveau %s" % [spec["name"], owned["level"]], note, spec["icon"])
	if Territory.is_protected(world, id) and kind != "fortin":
		entry.add_child(Ui.label("Sous la protection d’un fortin", 14, Ui.MOSS))
	var action := "repair" if owned.get("damaged", false) else "upgrade"
	_game._priced_action(entry, "Réparer" if action == "repair" else "Améliorer",
		Territory.building_price(world, action, id), Territory.building_duration(world, action, id),
		["territoire", action, id], Territory.building_blocker.bind(world, action, id), "")


func _risk(id: String, owned: Dictionary) -> void:
	var world: World = _game.world
	var text := "Frontière exposée à des raids. Un fortin voisin peut couvrir cette case."
	if Territory.is_protected(world, id):
		text = "Case couverte par un fortin."
	elif owned.get("damaged", false) and int(owned.get("raid_at", 0)) > 0:
		text = "Une nouvelle attaque menace la structure dans %s." % _game._duration(int(owned["raid_at"]) - world.now)
	elif int(owned.get("raid_at", 0)) > 0 and Territory.has_watch(world, id):
		text = "La tour de guet a repéré un raid dans %s." % _game._duration(int(owned["raid_at"]) - world.now)
	_game._options.add_child(Ui.label(text, 14, Ui.ALERT if not Territory.is_protected(world, id) else Ui.MOSS, false, true))


func _settlement(id: String, owned: Dictionary, settlement: Dictionary) -> void:
	var world: World = _game.world
	var capital := id == Map.ORIGIN
	var census := Ui.label("", 16, Ui.TEXT, false, true)
	var granary := Ui.label("", 14, Ui.MOSS, false, true)
	_game._options.add_child(census)
	_game._options.add_child(granary)
	_game._live_updates.append(func() -> void:
		var rates := Territory.food(world, id)
		var balance := float(rates["balance"])
		var store := float(settlement["food"])
		var population := int(settlement["population"])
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
	var data := Territory.state(world)
	if data["supplies"].has(id):
		_clock("Caravane de vivres", data["supplies"][id]["end"])
	else:
		var shipment := Ui.stack(3)
		_game._options.add_child(shipment)
		var supply := Ui.button("Envoyer %s vivres" % Territory.SUPPLY_AMOUNT, false, "marché")
		supply.pressed.connect(_game._apply.bind(["territoire", "supply", id]))
		shipment.add_child(supply)
		var source := Ui.label("Depuis le grenier de Pandagart", 13, Ui.MUTED)
		source.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		shipment.add_child(source)
		_game._live_updates.append(func() -> void:
			supply.disabled = float(data["cities"][Map.ORIGIN]["food"]) < Territory.SUPPLY_AMOUNT)
	if settlement["specialty"] == "recherche":
		_game._options.add_child(Ui.label("Les savants accélèrent la recherche financée à Pandagart.", 14, Ui.MOSS, false, true))


func show_research() -> void:
	var world: World = _game.world
	var data := Territory.state(world)
	_game._options.add_child(Ui.rule())
	var entry: VBoxContainer = _game._entry("Cartographie runique",
		"Les caravanes de vivres mettent 20 % de temps en moins. Les bourgs savants accélèrent l’étude.", "academie")
	if data["surveyed"]:
		entry.add_child(Ui.label("Étude achevée", 14, Ui.MOSS))
	elif not data["research"].is_empty():
		var text := Ui.label("", 14, Ui.MOSS)
		entry.add_child(text)
		_game._live_updates.append(func() -> void:
			text.text = "En cours · " + _game._duration(ceili(float(data["research"]["remaining"]) / Territory.research_rate(world))))
	else:
		_game._priced_action(entry, "Financer la recherche", Territory.RESEARCH_PRICE,
			ceili(Territory.RESEARCH_EFFORT / Territory.research_rate(world)), ["territoire", "research"], func() -> String: return "", "")


func _clock(title: String, due: int) -> void:
	var text := Ui.label("", 15, Ui.MOSS, false, true)
	_game._options.add_child(text)
	_game._live_updates.append(func() -> void:
		text.text = title + " · " + _game._duration(due - _game.world.now))
