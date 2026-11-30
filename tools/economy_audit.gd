extends SceneTree

const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Territory = preload("res://scripts/territory.gd")
const START := 1_800_000_000
const HORIZONS := [600, 3600, 28800, 604800]
const CITY_ROUTE := [
	["academie"], ["clos", "scierie"], ["rives", "carriere"], ["porte", "marche"],
	["academie"], ["belvedere", "mur"], ["halles", "caserne"], ["remparts", "ecurie"],
	["estacade", "jardin"], ["academie"], ["bosquet", "bibliotheque"], ["coteau", "observatoire"],
	["academie"], ["hauts", "infirmerie"], ["tours", "grenier"],
]


func _initialize() -> void:
	for approach in ["construction", "commerce", "académie et PvE"]:
		_simulate(approach)
	quit()


func _simulate(approach: String) -> void:
	var city := World.new(START)
	Strategy.ensure(city)
	Territory.prepare(city, START)
	var next_action := 0
	var next_sample := 0
	var timestamp := START
	var first_shortage := ""
	var sale_sent := false
	var purchase_sent := false
	var training_started := false
	var academy_opened := -1
	var sale_arrived := -1
	var battle_won := -1
	var all_built := -1

	print("\nParcours ", approach)
	while next_sample < HORIZONS.size():
		Actions.advance(city, timestamp)
		var elapsed := timestamp - START
		if academy_opened < 0 and city.building_level("academie") >= 2:
			academy_opened = elapsed
		if all_built < 0 and city.lot_levels.size() == World.LOTS.size():
			all_built = elapsed
		if approach == "commerce":
			if not sale_sent:
				var sale := Strategy.dispatch_trade(city, "aube", "bois", "sell", 4)
				sale_sent = sale["ok"]
				if sale_sent:
					sale_arrived = int(sale["due_at"]) - START
			elif not purchase_sent and city.strategy_data["shipments"].is_empty():
				purchase_sent = Strategy.dispatch_trade(city, "cendres", "pierre", "buy", 1)["ok"]
		elif approach == "académie et PvE":
			if not training_started:
				training_started = Strategy.train_hero(city, "flamme")["ok"]
			elif battle_won < 0 and Strategy.selected_hero(city) == "flamme":
				var battle := Strategy.battle(city)
				if battle.is_empty():
					var scouts := int(Strategy.army(city)["eclaireur"])
					if scouts < 6:
						Strategy.train_units(city, "eclaireur", mini(4, 6 - scouts))
					else:
						Actions.perform(city, "start_battle", ["foret"])
				elif battle.get("report", {}).get("winner") == "attacker":
					battle_won = int(battle["report"]["started_at"]) - START + ceili(battle["report"]["duration_seconds"])

		if next_action < CITY_ROUTE.size() and not city.jobs.has("construction"):
			var step: Array = CITY_ROUTE[next_action]
			var began := city.start_upgrade(step[0]) if step.size() == 1 else city.build_on(step[0], step[1])
			if began:
				next_action += 1
			elif first_shortage.is_empty():
				var price: Dictionary = city.upgrade_cost(step[0]) if step.size() == 1 else World.LOT_BUILDINGS[step[1]]["cost"]
				first_shortage = _limiting_resource(city, price)
		if elapsed == HORIZONS[next_sample]:
			_print_state(city, elapsed)
			next_sample += 1
			if next_sample == HORIZONS.size():
				break

		var limit: int = HORIZONS[next_sample]
		var interval := 5 if elapsed < 600 else (30 if elapsed < 3600 else (120 if elapsed < 28800 else 600))
		timestamp = START + mini(limit, elapsed + interval)
		for job in city.jobs.values():
			timestamp = mini(timestamp, int(job["end"]))
		for queue in ["training", "shipments"]:
			for job in city.strategy_data[queue]:
				timestamp = mini(timestamp, int(job["due_at"]))
	print("Académie 2 : ", _time(academy_opened), " · premier manque : ", first_shortage,
		" · vente livrée : ", _time(sale_arrived), " · victoire : ", _time(battle_won),
		" · quinze bâtiments : ", _time(all_built))


func _print_state(city: World, elapsed: int) -> void:
	var result: PackedStringArray = []
	for resource in World.RESOURCE_NAMES:
		result.append("%s %s" % [floori(city.resources[resource]), World.RESOURCE_NAMES[resource].to_lower()])
	print(_time(elapsed), " : académie ", city.building_level("academie"),
		" · ", city.lot_levels.size() + World.BUILDINGS.size(), " bâtiments · ", ", ".join(result))


func _limiting_resource(city: World, price: Dictionary) -> String:
	var rates := city.production_rates()
	var slowest := ""
	var lead := 0.0
	for id in price:
		var deficit := float(price[id]) - float(city.resources[id])
		if deficit <= 0.0:
			continue
		var wait := deficit / float(rates[id]) if rates[id] > 0.0 else INF
		if wait > lead:
			lead = wait
			slowest = World.RESOURCE_NAMES[id]
	return slowest


func _time(seconds: int) -> String:
	if seconds < 0:
		return "—"
	return "%s h %02d min %02d s" % [floori(seconds / 3600.0), floori((seconds % 3600) / 60.0), seconds % 60]
