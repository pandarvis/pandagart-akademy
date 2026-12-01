extends RefCounted

const Text = preload("res://scripts/tutorial/texts.gd")
const Map = preload("res://scripts/territory_map.gd")
const Territory = preload("res://scripts/territory.gd")
const Strategy = preload("res://scripts/strategy.gd")
const World = preload("res://scripts/world.gd")


static func matches(step: String, order: Array) -> bool:
	if order.is_empty():
		return false
	match step:
		"upgrade": return order[0] == "upgrade"
		"assign": return order[0] == "assign_worker"
		"claim": return order.size() >= 4 and order.slice(0, 2) == ["territoire", "claim"]
		"deposit": return order.size() >= 4 and order.slice(0, 2) == ["territoire", "workers"] and int(order[3]) > 0
		"research": return order[0] == "research" or order == ["territoire", "research"]
		"recruit": return order[0] == "train_unit"
		"battle": return order[0] == "start_battle"
		"caravan": return order[0] == "caravane"
	return false


static func topic(game: Control) -> String:
	if game.heroes._hero_gallery != null:
		return "heroes"
	if game.settlement.is_open():
		return "settlement"
	if game._resource_open != "":
		return "population" if game._resource_open == "population" else "resource"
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


static func note(game: Control, step: String, default_text: String) -> String:
	if step == "assign":
		var workers: Dictionary = game.world.worker_assignments()
		for site in World.BUILDINGS.keys() + World.LOTS.keys():
			if game.world.worker_slots(site) > int(workers.get(site, 0)):
				return default_text
		return Text.WAIT_WORK
	if step == "battle" and Strategy.selected_hero(game.world).is_empty():
		for training: Dictionary in game.world.strategy_data["training"]:
			if training.get("kind") == "hero":
				return Text.WAIT_HERO
		return Text.HERO_TIP
	return default_text


static func visit(game: Control, step: String, claimed: String) -> void:
	game.heroes.close_hero_gallery()
	match step:
		"upgrade": game.city.visit_site("futaie")
		"assign":
			if game._resource_open != "population":
				game._select_resource("population")
			else:
				game.render(true)
		"claim", "deposit": game.map.focus_cell_details(_cell(game, step, claimed))
		"research":
			game.research._branch = "economie"
			game.city.visit_site("academie", "technologies")
		"recruit": game.city.visit_site("academie", "unités")
		"battle":
			if Strategy.selected_hero(game.world).is_empty():
				game.city.visit_site("academie", "héros")
				game.heroes._open_hero_gallery(false)
				game.heroes._open_hero_detail("flamme")
			else:
				game.navigate("expéditions")
				game._resource_open = ""
				game.campaigns.clear_view()
				game.expedition.select_expedition("foret")
		"caravan":
			game.navigate("territoires")
			game._resource_open = ""
			game.valley_screen.open()
			game.caravan._open_caravan("")


static func _cell(game: Control, step: String, claimed: String) -> String:
	var data := Territory.seat_view(game.territory_map(), game.territory_seat())
	var capital: String = data["capital"]
	if step == "deposit":
		for id in [claimed, capital] + data["tiles"].keys():
			if not data["tiles"].has(id):
				continue
			var site := Territory.deposit(game.world, id, data)
			if site.get("slots", 0) > site.get("workers", 0):
				return id
		return capital
	for owned in data["tiles"]:
		if data["cities"][data["tiles"][owned]["city"]]["seat"] != data["seat"]:
			continue
		for offset: Vector2i in Map.NEIGHBORS:
			var id := Map.key(Map.coordinates(owned) + offset)
			if not data["reserved_claims"].has(id) and not Territory.claim_sources_in(data, id).is_empty():
				return id
	return ""
