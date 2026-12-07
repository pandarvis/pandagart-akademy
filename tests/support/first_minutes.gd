extends RefCounted
## Partie rapide : un joueur simple qui regarde sa cité toutes les cinq secondes.
## Il construit la Futaie, la Serre lunaire (vivres), améliore la Futaie puis
## l’Académie, chasse les pillards avec toutes ses forces et rattache la case
## libérée. Chaque repère est noté en secondes depuis la fondation.
## Sert au test d’équilibrage et aux captures des premières minutes.

const World = preload("res://scripts/world.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const FirstSteps = preload("res://scripts/first_steps.gd")

const LOOK_EVERY := 5
const LIMIT := 20 * 60
## Chantiers du joueur simple, dans l’ordre : [ordre, repère].
const PLAN := [
	[["upgrade", "futaie"], "futaie"],
	[["upgrade", "serre"], "serre"],
	[["upgrade", "futaie"], "futaie_2"],
	[["upgrade", "academie"], "academie_2"],
]


## Joue jusqu’au repère stop ou LIMIT. on_step(world, seconds) est appelé à chaque regard.
## Sans fight, le joueur ignore les pillards.
static func play(world: World, stop := "claimed", on_step := Callable(), fight := true, guided := true) -> Dictionary:
	var start := world.founded_at
	var marks := {}
	var plan := 0
	var building := ""
	var claimed := ""
	while world.now - start < LIMIT and not marks.has(stop):
		var seconds := world.now - start
		if not world.jobs.has("construction") and plan < PLAN.size():
			var order: Array = PLAN[plan][0]
			if Actions.perform(world, order[0], order.slice(1), guided)["ok"]:
				building = PLAN[plan][1]
				marks[building + "_start"] = seconds
				plan += 1
		var steps := FirstSteps.state(world)
		if steps.has("gift_at") and not marks.has("maelys"):
			marks["maelys"] = int(steps["gift_at"]) - start
			marks["gardes"] = int(Strategy.army(world)["garde"])
			marks["heros"] = Strategy.selected_hero(world)
		var camp := Strategy.pillagers(world)
		if not camp.is_empty() and not marks.has("pillards"):
			marks["pillards"] = int(camp["since"]) - start
			marks["pillards_case"] = camp["tile"]
		if fight and FirstSteps.threatening(world) and Strategy.battle(world).is_empty():
			var army := Strategy.garrison(world)
			if Actions.perform(world, "start_battle", ["pillards", army], guided)["ok"]:
				marks["combat_start"] = seconds
				marks["combat_effectifs"] = army
		var battle := Strategy.battle(world)
		if battle.has("report") and battle["site"] == "pillards":
			marks["combat_fin"] = int(battle["finished_at"]) - start
			marks["combat_duree"] = float(battle["report"]["duration_seconds"])
			marks["combat_vainqueur"] = battle["report"]["winner"]
			marks["combat_butin"] = battle["reward"].duplicate()
			Actions.perform(world, "end_battle", [])
		if camp.get("status") == "defeated" and claimed.is_empty():
			var data := Territory.state(world)
			if Territory.perform(world, ["claim", camp["tile"], data["capital"]])["ok"]:
				claimed = camp["tile"]
				marks["rattachement_start"] = seconds
		if not claimed.is_empty() and Territory.state(world)["tiles"].has(claimed) and not marks.has("claimed"):
			marks["claimed"] = seconds
		if on_step.is_valid():
			on_step.call(world, seconds)
		var job: Dictionary = world.jobs.get("construction", {}).duplicate()
		Actions.advance(world, world.now + LOOK_EVERY)
		if not job.is_empty() and world.jobs.get("construction", {}).get("end") != job["end"]:
			marks[building + "_fin"] = int(job["end"]) - start
	marks["fin"] = world.now - start
	return marks
