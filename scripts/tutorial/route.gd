extends RefCounted

const Text = preload("res://scripts/tutorial/texts.gd")
const Map = preload("res://scripts/territory_map.gd")
const Territory = preload("res://scripts/territory.gd")
const Strategy = preload("res://scripts/strategy.gd")
const World = preload("res://scripts/world.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const Format = preload("res://scripts/ui_format.gd")

const FIRST_CELL := "1:0"
const RESEARCH := "sylviculture"
const HERO := "flamme"
const GUARD := "garde"
const ENCOUNTER := "foret"


static func matches(step: String, order: Array, target: String) -> bool:
	match step:
		"upgrade", "build_futaie": return order == ["upgrade", "futaie"]
		"build_serre": return order == ["upgrade", "serre"]
		"assign": return order == ["assign_worker", "futaie"]
		"claim": return order.size() >= 4 and order.slice(0, 2) == ["territoire", "claim"]
		"deposit": return not target.is_empty() and order.size() >= 4 and order.slice(0, 3) == ["territoire", "workers", target] and int(order[3]) > 0
		"research": return order == ["research", RESEARCH]
		"recruit": return order == ["train_unit", GUARD]
		"battle": return order.slice(0, 2) == ["start_battle", ENCOUNTER]
		"caravan": return order == ["caravane"]
	return false



static func topic(game: Control) -> String:
	if game.heroes._hero_gallery != null:
		return "heroes"
	if game.settlement.is_open():
		return "settlement"
	if game._resource_open != "":
		return "population"
	if game.campaigns.order_action != "" or game.campaigns.opened:
		return "campaigns"
	match game.view:
		"territoires":
			if game.caravan.opened:
				return "caravan"
			if game.valley_screen.opened:
				return "valley"
			if game.map.selected_cell == "":
				return "map"
			return "bot" if game.territory_map()["kingdoms"].has(game.map.selected_cell) else "tile"
		"expéditions": return "battle" if game.battle.has_battle() else "expedition"
		"marché": return "market"
		"chronique": return "chronicle"
	if game.city.inspecting and game.city.selected_site == "academie":
		return {"héros": "heroes", "unités": "units", "recherche": "research",
			"technologies": "research", "forge": "forge", "armurerie": "armory"}.get(game.city.academy_mode, "city")
	return "city"


# Conseil et libellé du raccourci, dans l’ordre.
static func lesson(game: Control, spec: Array, state: Dictionary) -> Array:
	var words: String = spec[2]
	var action: String = spec[1]
	var world: World = game.world
	match spec[0]:
		"upgrade":
			var posts := World.WORKER_SLOTS_PER_LEVEL
			words %= ["deux" if posts == 2 else str(posts), Format.duration(world.upgrade_duration("futaie"))]
		"assign":
			if world.building_level("futaie") == 0:
				var work: Dictionary = world.jobs.get("construction", {})
				if work.get("id") == "futaie":
					return [Text.WAIT_FUTAIE % Format.duration(int(work["end"]) - world.now), ""]
				return ["Construisez la futaie pour y ouvrir des postes.", "Voir la parcelle"]
			if assignment_order(world)[0] == "release_worker":
				words = Text.WAIT_WORK
			elif state.get("futaie_released", false):
				words = Text.RETURN_WORKER
		"claim":
			var data := territory(game)
			var cell := claim_cell(data)
			if topic(game) in ["tile", "bot", "settlement"]:
				cell = game.map.selected_cell
			var sources := claim_sources(data, cell)
			words = Text.FIND_BORDER if sources.is_empty() else words % data["cities"][sources[0]]["name"]
		"deposit":
			var cell: String = state.get("deposit_target", "")
			if cell.is_empty():
				return [Text.MISSING_DEPOSIT, "Voir l’atlas"]
			var data := territory(game)
			var pending := pending_claim(data, cell)
			if not pending.is_empty():
				action = Text.CLAIM_FOLLOW
				# Le compte à rebours figure sur la fiche quand elle est ouverte.
				words = "" if topic(game) == "tile" and game.map.selected_cell == cell else claim_message(world, data, cell, pending)
			else:
				var resource: String = Map.deposit(cell)["resource"]
				var goods := _deposit_goods(world, resource)
				if cell != state.get("claimed", FIRST_CELL):
					var place: String = data["cities"].get(cell, {}).get("name", Map.title(cell))
					words = "À « %s », touchez + pour récolter %s." % [place, goods]
				elif not state.get("opening", false):
					words %= [goods, goods]
		"research":
			if not state.get("opening", false):
				var study: Dictionary = Tech.TECHNOLOGIES[RESEARCH]
				words %= [study["name"], Format.duration(study["duration"]), study["economic_effects"][0]["percent"]]
		"recruit":
			if state.get("opening", false):
				if not world.can_afford(Strategy.UNITS[GUARD]["cost"]) and assignment_order(world)[0] == "assign_worker":
					return [Text.STAFF_GROVE, "Voir la population"]
			else:
				words %= Strategy.GUIDED_GUARD_COUNT
		"battle":
			var hero := Strategy.hero_status(world, HERO)
			var guard := Strategy.unit_status(world, GUARD)
			var required := Strategy.GUIDED_GUARD_COUNT
			if hero["training"]:
				return [Text.WAIT_HERO % Format.duration(int(hero["due_at"]) - world.now), ""]
			if int(guard["count"]) < required and not guard["training"]:
				return [Text.FORM_GUARDS % required, "Voir les unités"]
			if not hero["trained"]:
				return [Text.HERO_TIP, "Voir Maëlys"]
			if not hero["selected"]:
				return ["Choisissez Maëlys comme chef sur sa fiche.", "Voir Maëlys"]
			if int(guard["count"]) < required:
				return [Text.WAIT_GUARD % [guard["count"], required,
					Format.duration(int(guard["due_at"]) - world.now)], ""]
			words %= [required] if state.get("opening", false) else [required, required]
	return [words, action]


static func assignment_order(world: World) -> Array:
	var workers: int = world.worker_assignments().get("futaie", 0)
	return ["assign_worker" if workers < world.worker_slots("futaie") and world.free_workers() > 0
		else "release_worker", "futaie"]


static func visit(game: Control, step: String, target: String, action: String) -> void:
	game.heroes.close_hero_gallery()
	match step:
		"upgrade", "build_futaie": game.city.visit_site("futaie")
		"build_serre": game.city.visit_site("serre")
		"assign":
			if action == "Voir la parcelle":
				game.city.visit_site("futaie")
			elif game._resource_open != "population":
				game._select_resource("population")
			else:
				game.render(true)
		"claim":
			game.map.focus_cell_details(_claim_destination(game))
		"deposit": game.map.focus_cell_details(target)
		"research":
			game.research.select_study(RESEARCH)
			game.city.visit_site("academie", "technologies")
		"recruit":
			if action == "Voir la population":
				if game._resource_open != "population":
					game._select_resource("population")
				else:
					game.render(true)
			else:
				game.units.selected = GUARD
				game.city.visit_site("academie", "unités")
		"battle":
			match action:
				"Voir Maëlys":
					game.city.visit_site("academie", "héros")
					game.heroes._open_hero_gallery(false)
					game.heroes._open_hero_detail(HERO)
				"Voir les unités":
					game.units.selected = GUARD
					game.city.visit_site("academie", "unités")
				"Aller aux Lanternes":
					game.expedition.visit_lanterns()
		"caravan":
			game.navigate("territoires")
			game._resource_open = ""
			game.valley_screen.open()
			game.caravan._open_caravan("")


static func territory(game: Control) -> Dictionary:
	return Territory.seat_view(game.territory_map(), game.territory_seat(), false)


static func claim_action_label(game: Control) -> String:
	var cell := _claim_destination(game)
	if cell.is_empty():
		return "Chercher un terrain à rattacher"
	return "Rattacher le %s" % Map.title(cell) if cell == FIRST_CELL else "Rattacher « %s »" % Map.title(cell)


static func _claim_destination(game: Control) -> String:
	var data := territory(game)
	var selected: String = game.map.selected_cell if game.view == "territoires" else ""
	return claim_cell(data) if claim_sources(data, selected).is_empty() else selected


static func claim_sources(data: Dictionary, id: String) -> Array[String]:
	var sources: Array[String] = []
	if not data["reserved_claims"].has(id):
		for city in Territory.claim_sources_in(data, id):
			if not data["claims"].has(city):
				sources.append(city)
	return sources


static func claim_cell(data: Dictionary) -> String:
	if not claim_sources(data, FIRST_CELL).is_empty():
		return FIRST_CELL
	for owned: String in data["tiles"]:
		if data["cities"][data["tiles"][owned]["city"]]["seat"] != data["seat"]:
			continue
		for offset: Vector2i in Map.NEIGHBORS:
			var id := Map.key(Map.coordinates(owned) + offset)
			if not claim_sources(data, id).is_empty():
				return id
	return ""


static func pending_claim(data: Dictionary, id: String) -> String:
	for city: String in data["claims"]:
		if data["claims"][city]["tile"] == id:
			return city
	return ""


static func claim_message(world: World, data: Dictionary, id: String, city: String) -> String:
	var progress: float = data["claims"][city]["remaining"]
	var seconds := ceili(progress / Territory.pressure(world, city, id, 0, data))
	var place := Map.title(id)
	# Le nom de ce lieu se dit avec un article dans une phrase.
	if id == FIRST_CELL:
		place = "Le " + place
	return Text.CLAIM_PENDING % [place, Format.duration(seconds)]


static func deposit_target(world: World, data: Dictionary, preferred: String) -> String:
	if not pending_claim(data, preferred).is_empty() or _can_staff(world, data, preferred):
		return preferred
	var fallback := ""
	for id: String in data["tiles"]:
		if not _can_staff(world, data, id):
			continue
		if Map.deposit(id)["resource"] == "bois":
			return id
		if fallback.is_empty():
			fallback = id
	return fallback


static func _can_staff(world: World, data: Dictionary, id: String) -> bool:
	if not data["tiles"].has(id) or data["cities"][data["tiles"][id]["city"]]["seat"] != data["seat"]:
		return false
	var deposit := Territory.deposit(world, id, data)
	return int(deposit.get("slots", 0)) > int(deposit.get("workers", 0))


static func _deposit_goods(world: World, id: String) -> String:
	var article: String = {"bois": "du ", "pierre": "de la ", "herbes": "des ", "vivres": "des ",
		"cristaux": "des ", "ambre_de_lisiere": "de l’", "foudre_de_veine": "de la "}.get(id, "du ")
	return article + world.resource_name(id).to_lower()
