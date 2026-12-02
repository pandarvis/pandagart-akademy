extends SceneTree

const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")

var _failures := 0


func _initialize() -> void:
	var next_step := load("res://scripts/next_step.gd") as Script if ResourceLoader.exists("res://scripts/next_step.gd") else null
	if next_step == null:
		_expect(false, "Le conseiller de cité est disponible sans interface")
		quit(_failures)
		return
	var world := World.new(1000)
	Strategy.ensure(world)
	var data := Territory.seat_view(Territory.map_state(world), "1")
	var advice: Dictionary = next_step.recommend(world, data, false, world.food_balance_per_hour(), world.worker_assignments())
	_expect(advice.get("action") == "upgrade" and advice.get("target") == "futaie",
		"Une cité sans chantier recommande l’amélioration utile la moins chère")

	world.strategy_data["heroes"]["flamme"] = true
	Strategy.select_hero(world, "flamme")
	world.strategy_data["units"]["garde"] = 2
	advice = next_step.recommend(world, data, false, world.food_balance_per_hour(), world.worker_assignments())
	_expect(advice.get("action") == "expedition" and advice.get("target") == "foret",
		"Une troupe prête est orientée vers le repaire accessible")

	world.release_workers("serre", 1)
	advice = next_step.recommend(world, data, false, world.food_balance_per_hour(), world.worker_assignments())
	_expect(advice.get("action") == "population" and String(advice.get("text", "")).contains("3 par heure"),
		"La perte réelle de trois vivres par heure passe avant l’expédition")
	advice = next_step.recommend(world, data, true, world.food_balance_per_hour(), world.worker_assignments())
	_expect(advice.is_empty(), "Le parcours d’Iris masque le conseil même en cas de pénurie")

	world.assign_workers("serre", 1)
	world.strategy_data["units"]["garde"] = 0
	world.start_upgrade("futaie")
	advice = next_step.recommend(world, data, false, world.food_balance_per_hour(), world.worker_assignments())
	_expect(advice.get("action") == "research" and advice.get("target") == "sylviculture",
		"Pendant le chantier, la cité oriente vers une recherche accessible")
	world.start_research("sylviculture")
	advice = next_step.recommend(world, data, false, world.food_balance_per_hour(), world.worker_assignments())
	_expect(advice.get("action") == "claim" and not Territory.claim_sources_in(data, advice["target"]).is_empty(),
		"L’Atlas prend le relais quand chantier et recherche sont lancés")

	if _failures == 0:
		print("OK — conseils de la Cité")
	quit(_failures)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("ÉCHEC — ", message)
