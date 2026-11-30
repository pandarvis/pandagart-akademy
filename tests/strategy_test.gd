extends SceneTree

const START := 1_800_000_000
var failures := 0


func _initialize() -> void:
	var strategy: Script = load("res://scripts/strategy.gd")
	if strategy == null:
		_expect(false, "Le service de stratégie est disponible")
		quit(failures)
		return
	var world: Script = load("res://scripts/world.gd")
	_test_roster(strategy, world)
	_test_trade(strategy, world)
	_test_market_building(strategy, world)
	if failures == 0:
		print("OK — académie, prix locaux, stocks et caravanes persistantes")
	quit(failures)


func _test_roster(strategy: Script, world_script: Script) -> void:
	var city = world_script.new(START)
	strategy.ensure(city)
	_expect(not strategy.select_hero(city, "flamme")["ok"], "Un héros doit terminer sa formation avant d’être sélectionné")
	_expect(not strategy.train_hero(city, "ombre")["ok"], "L’académie de départ ne forme pas les héros avancés")
	var training: Dictionary = strategy.train_hero(city, "flamme")
	_expect(training["ok"] and strategy.hero_status(city, "flamme")["training"], "Le premier héros est accessible dès la fondation")
	_expect(not strategy.train_hero(city, "runes")["ok"], "Une formation de héros à la fois")
	var soldiers: Dictionary = strategy.train_units(city, "garde", 2)
	_expect(soldiers["ok"] and strategy.army(city)["garde"] == 0, "Une troupe est formée indépendamment du héros et rejoint son armée à l’échéance")
	city.strategy_data["training"][0].erase("started_at")
	var reopened = world_script.new(START)
	_expect(reopened.restore(JSON.parse_string(JSON.stringify(city.snapshot()))), "La relève conserve les formations enregistrées")
	strategy.ensure(reopened)
	_expect(reopened.strategy_data["training"][0]["started_at"] == START, "Une formation sans date de départ retrouve un compte à rebours utilisable")
	reopened.advance_to(START + 5)
	_expect(strategy.advance(reopened, START).is_empty(), "Une formation ne se termine pas avant son échéance")
	reopened.advance_to(START + 150)
	_expect(strategy.advance(reopened, START + 5).size() == 2, "Les deux formations sont signalées au retour")
	_expect(strategy.select_hero(reopened, "flamme")["ok"] and strategy.selected_hero(reopened) == "flamme", "Le héros formé peut être déployé")
	_expect(strategy.army(reopened)["garde"] == 2 and strategy.advance(reopened, START + 150).is_empty(), "Les gardes ne rejoignent l’armée qu’une fois")


func _test_trade(strategy: Script, world_script: Script) -> void:
	var city = world_script.new(START)
	strategy.ensure(city)
	var quote: Dictionary = strategy.trade_quote(city, "aube", "bois", 2)
	var rival_quote: Dictionary = strategy.trade_quote(city, "cendres", "bois", 2)
	_expect(quote["buy"] > quote["sell"] and quote["sell"] > 0, "La marge et le péage apparaissent dans la cotation")
	_expect(quote["buy"] != rival_quote["buy"] and quote["stock"] != rival_quote["stock"], "Les deux cités ont des prix et stocks propres")
	var wood: float = city.resources["bois"]
	var coins: float = city.resources["ecus"]
	_expect(not strategy.dispatch_trade(city, "aube", "herbes", "buy", 1)["ok"] and city.resources["ecus"] == coins,
		"Un achat sans écus ne prélève rien et laisse une place dans la caravane")
	_expect(not strategy.dispatch_trade(city, "aube", "bois", "sell", int(quote["capacity"]) + 1)["ok"] and city.resources["bois"] == wood,
		"Un transport trop chargé est refusé avant de prélever les marchandises")
	var shipment: Dictionary = strategy.dispatch_trade(city, "aube", "bois", "sell", 2)
	_expect(shipment["ok"] and city.resources["bois"] == wood - 2 and city.resources["ecus"] == coins, "Une vente prélève les marchandises et paie au retour")
	_expect(strategy.trade_quote(city, "aube", "bois")["stock"] == quote["stock"] + 2, "La vente réserve une place dans le stock du partenaire")
	_expect(not strategy.dispatch_trade(city, "cendres", "bois", "sell", 1)["ok"], "Une caravane occupe la route de départ")
	var reopened = world_script.new(START)
	_expect(reopened.restore(JSON.parse_string(JSON.stringify(city.snapshot()))), "La relève conserve la caravane enregistrée")
	strategy.ensure(reopened)
	reopened.advance_to(START + 900)
	var coins_before: float = reopened.resources["ecus"]
	var returned: Array = strategy.advance(reopened, START)
	_expect(returned.size() == 1 and int(returned[0]["at"]) == int(shipment["due_at"]) and reopened.resources["ecus"] == coins_before + float(quote["sell_total"]),
		"Le rapport de retour débloque exactement le prix convenu malgré les fluctuations du marché")
	var evolved: Dictionary = strategy.trade_quote(reopened, "aube", "bois", 2)
	_expect(evolved["buy"] != quote["buy"] or evolved["stock"] != quote["stock"] + 2, "Le marché évolue après plusieurs cycles")
	var bought: Dictionary = strategy.dispatch_trade(reopened, "aube", "herbes", "buy", 1)
	_expect(bought["ok"], "Les écus de la première vente peuvent financer un achat")
	reopened.advance_to(int(bought["due_at"]))
	var herbs: float = reopened.resources["herbes"]
	_expect(strategy.advance(reopened, START + 900).size() == 1 and reopened.resources["herbes"] == herbs + 1, "La caravane livre les marchandises achetées")
	_expect(strategy.advance(reopened, START + 900).is_empty(), "Un convoi livré ne peut pas être encaissé deux fois")


func _test_market_building(strategy: Script, world_script: Script) -> void:
	var city = world_script.new(START)
	strategy.ensure(city)
	var starter: Dictionary = strategy.trade_quote(city, "aube", "bois")
	_expect(city.start_upgrade("academie"), "L’Académie peut être améliorée depuis le niveau de départ")
	city.advance_to(START + 2_000)
	_expect(city.build_on("porte", "marche"), "Le marché peut être construit après l’amélioration de l’Académie")
	city.advance_to(START + 2_500)
	strategy.advance(city, START)
	var after: Dictionary = strategy.trade_quote(city, "aube", "bois")
	_expect(after["capacity"] > starter["capacity"] and after["route_limit"] > starter["route_limit"], "Le marché augmente la charge et le nombre de caravanes")
	var first: Dictionary = strategy.dispatch_trade(city, "aube", "bois", "sell", int(starter["capacity"]) + 1)
	var second: Dictionary = strategy.dispatch_trade(city, "cendres", "herbes", "sell", 1)
	_expect(first["ok"] and second["ok"], "Le marché ouvre une seconde caravane pendant que la première est en route")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)
