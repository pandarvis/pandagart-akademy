extends "res://tests/support/muted_scene_tree.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const Daily = preload("res://scripts/daily_goals.gd")

var _failures := 0


func _initialize() -> void:
	var next_step := load("res://scripts/next_step.gd") as Script if ResourceLoader.exists("res://scripts/next_step.gd") else null
	if next_step == null:
		_expect(false, "Le conseiller de cité est disponible sans interface")
		quit(_failures)
		return
	var opening := World.new(1000)
	var opening_map := Territory.seat_view(Territory.map_state(opening), "1")
	var first: Dictionary = next_step.recommend(opening, opening_map, false,
		opening.food_balance_per_hour(), opening.worker_assignments())
	_expect(first.get("action") == "build" and first.get("target") == "futaie",
		"Sans Iris, le premier conseil ouvre la parcelle de la futaie")
	var world := CityFixture.established(1000)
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

	_check_empty_loot(next_step)
	if _failures == 0:
		print("OK — conseils de la Cité")
	quit(_failures)


func _check_empty_loot(next_step: Script) -> void:
	var world := CityFixture.established(1000)
	Strategy.ensure(world)
	world.strategy_data["heroes"]["runes"] = true
	Strategy.select_hero(world, "runes")
	world.strategy_data["units"]["garde"] = 20
	for _credit in World.EXPEDITION_CREDIT_LIMIT:
		world.reserve_expedition_reward()
	var data := Territory.seat_view(Territory.map_state(world), "1")
	Daily.open_day(world.academy_goals, 1, 1, [])
	var workers := world.worker_assignments()
	var advice: Dictionary = next_step.recommend(world, data, false, 1.0, workers)
	_expect(advice.get("action") == "upgrade", "P2-05 · Un chantier utile passe avant une expédition sans butin")

	Daily.open_day(world.academy_goals, 2, 1, ["victory"])
	advice = next_step.recommend(world, data, false, 1.0, workers)
	var message: String = advice.get("text", "")
	_expect(advice.get("action") == "expedition" and "8 herbes" in message and "objectif" in message and "3 h" in message,
		"P2-05 · Une victoire qui valide l’objectif justifie le coût et précise le délai du butin")
	Daily.note(world.academy_goals, "victory", 1)
	advice = next_step.recommend(world, data, false, 1.0, workers)
	_expect(advice.get("action") == "upgrade", "P2-05 · L’objectif déjà validé ne justifie plus le départ")

	world.levels["academie"] = 3
	world.academy_goals["chapter"] = 2
	world.academy_goals["won"] = false
	advice = next_step.recommend(world, data, false, 1.0, workers)
	message = advice.get("text", "")
	_expect(advice.get("action") == "expedition" and "8 herbes" in message and "Le familier de papier" in message
		and "3 h" in message, "P2-05 · La victoire peut aussi débloquer la quête du familier")
	world.academy_goals["won"] = true
	advice = next_step.recommend(world, data, false, 1.0, workers)
	_expect(advice.get("action") == "upgrade", "P2-05 · Une quête prête ne requiert plus de victoire")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("ÉCHEC — ", message)
