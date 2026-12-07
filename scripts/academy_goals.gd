extends RefCounted
## Adaptation du conseil de l’Académie aux ordres et aux catalogues du jeu.

const Daily = preload("res://scripts/daily_goals.gd")
const World = preload("res://scripts/world.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const Relics = preload("res://scripts/relic_catalog.gd")
const Strategy = preload("res://scripts/strategy.gd")
const WarMap = preload("res://scripts/war_map.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const TITLES := ["Apprenti", "Compagnon", "Maître", "Grand Maître"]
const BOURGS_REQUIRED := 4
const QUESTS := [
	{"id": "visitor", "level": 1, "name": "La visiteuse du soir", "good": "bois", "amount": 18,
		"story": "Une relieuse arrive sous la pluie. Elle serre contre elle un livre qui refuse de s’ouvrir.",
		"action": "Accueillir la relieuse", "ending": "En séchant près du feu, le livre révèle le plan d’une salle condamnée."},
	{"id": "library", "level": 2, "name": "La bibliothèque oubliée", "good": "herbes", "amount": 16,
		"story": "Derrière les rayonnages, un registre porte le même signe que le livre de la relieuse.",
		"hint": "Terminez une recherche pour déchiffrer le signe.",
		"action": "Ouvrir le registre", "ending": "Un familier de papier jaillit du registre et s’enfuit par la fenêtre."},
	{"id": "familiar", "level": 3, "name": "Le familier de papier", "good": "cristaux", "amount": 3,
		"story": "Des empreintes d’encre s’éloignent dans la vallée. Iris en reconnaît les traces.",
		"hint": "Gagnez une expédition pour sécuriser le chemin.",
		"action": "Ramener le familier", "ending": "Le familier rentre avec le brouillon d’une ancienne charte de la vallée."},
	{"id": "charter", "level": 4, "name": "La charte des lanternes", "good": "ecus", "amount": 8,
		"story": "La relieuse répare la charte. Il reste à faire signer un prévôt avant de la déposer aux archives.",
		"hint": "Fondez un bourg en construisant une maison du prévôt.",
		"action": "Déposer la charte", "ending": "La charte rejoint le registre. Le familier de papier veille désormais sur les deux."},
]


static func state(world: World) -> Dictionary:
	return world.academy_goals


static func sync(world: World, day: int, atlas: Dictionary, seat: String, seconds_left := Daily.DAY) -> void:
	var saved := state(world)
	if saved.is_empty():
		var capital: String = atlas.get("seats", {}).get(seat, {}).get("capital", seat)
		var founded_at: int = world.now
		for event: Dictionary in world.chronicle:
			if event["category"] == "cité" and event["title"] == "Fondation de Pandagart":
				founded_at = int(event["at"])
				break
		Daily.open_day(saved, day, ("%s/%s" % [capital, founded_at]).hash(), _eligible(world, atlas, seconds_left))
	elif day > saved["day"]:
		Daily.open_day(saved, day, int(saved["seed"]), _eligible(world, atlas, seconds_left))
	if not saved["won"]:
		saved["won"] = world.chronicle.any(_past_victory) \
			or atlas.get("wars", {}).values().any(func(campaign: Dictionary) -> bool:
				return seat in WarMap.council_victors(campaign))
	saved["bourgs"] = mini(BOURGS_REQUIRED, _count_bourgs(atlas, seat))
	if not saved["attained"] and progression(world, atlas, seat)["rank"] == 3:
		saved["attained"] = true


static func _past_victory(event: Dictionary) -> bool:
	var title: String = event["title"]
	return (event["category"] == "combat" and title.begins_with("Victoire · ")) \
		or (event["category"] == "expédition" and title.begins_with("Retour des mages · ")) \
		or (event["category"] == "guerre" and (event.get("lair_victory") == true or title == WarMap.JOINT_VICTORY))


static func _eligible(world: World, atlas: Dictionary, seconds_left: int) -> Array[String]:
	var actions: Array[String] = []
	var available_in := 0
	if not world.has_construction_capacity():
		var ends := world.construction_jobs().values().map(func(job: Dictionary) -> int: return int(job["end"]))
		# Si une cité a perdu un niveau, les deux travaux peuvent devoir se terminer.
		var due := int(ends.max() if world.construction_capacity() == 1 else ends.min())
		available_in = maxi(0, due - world.now)
	if available_in < mini(43_200, seconds_left):
		var sites := 0
		var shortest := seconds_left
		for site: String in World.BUILDINGS.keys() + World.LOTS.keys():
			var level := world.building_level(site)
			var can_upgrade := level > 0 and level < World.MAX_BUILDING_LEVEL
			if can_upgrade:
				sites += 1
				shortest = mini(shortest, world.upgrade_duration(site))
			elif level == 0:
				var buildings := world.available_buildings(site)
				if not buildings.is_empty():
					sites += 1
					for building in buildings:
						shortest = mini(shortest, World.build_duration(building))
		if sites > 0:
			actions.append("build_twice" if sites >= 2 and shortest < mini(21_600, seconds_left - available_in) else "build")
	if world.research_in_progress().is_empty() and Tech.TECHNOLOGIES.keys().any(world.can_research):
		actions.append("research")
	var units: Dictionary = world.strategy_data.get("units", {})
	var hero: String = world.strategy_data.get("selected_hero", "")
	var has_army: bool = not hero.is_empty() and not Strategy.hero_in_war(world, hero) \
		and units.values().any(func(count: Variant) -> bool: return count > 0)
	if has_army or Strategy.battle_active(world) or world.jobs.has("expédition"):
		actions.append("victory")
	if atlas.get("seats", {}).size() == 2:
		actions.append("caravan")
	return actions


static func note(world: World, event: String, amount: float) -> void:
	Daily.note(state(world), event, amount)


static func daily_rows(world: World) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var saved := state(world)
	for card: Dictionary in saved.get("cards", []):
		var row: Dictionary = Daily.CATALOG[card["id"]].merged(card)
		row["progress"] = floori(float(card["progress"]) + 0.000001)
		row["ready"] = not card["claimed"] and Daily.completed(card)
		result.append(row)
	var archive: Dictionary = saved.get("unclaimed", {})
	for elapsed in range(1, Daily.REWARD_DAYS + 1):
		var day := int(saved.get("day", 0)) - elapsed
		for id: String in archive.get(str(day), []):
			var row: Dictionary = Daily.CATALOG[id].duplicate()
			row["id"] = "%s/%s" % [day, id]
			row["label"] += " · " + Time.get_date_string_from_unix_time(day * Daily.DAY)
			row["progress"] = row["target"]
			row["ready"] = true
			row["claimed"] = false
			result.append(row)
	return result


static func has_reward(world: World) -> bool:
	var saved := state(world)
	return not saved.get("unclaimed", {}).is_empty() or saved.get("cards", []).any(func(card: Dictionary) -> bool:
		return not card["claimed"] and Daily.completed(card))


static func quest(world: World) -> Dictionary:
	var saved := state(world)
	var chapter := int(saved.get("chapter", 0))
	if chapter >= QUESTS.size():
		return {}
	var next: Dictionary = QUESTS[chapter].duplicate()
	next["unlocked"] = world.building_level("academie") >= next["level"]
	var milestones := [true, not world.acquired_technologies().is_empty(), saved.get("won", false),
		int(saved.get("bourgs", 0)) > 0]
	next["ready"] = next["unlocked"] and milestones[chapter]
	return next


static func progression(world: World, atlas: Dictionary, seat: String) -> Dictionary:
	var level := world.building_level("academie")
	var research := world.acquired_technologies().size()
	var bourgs := _count_bourgs(atlas, seat)
	var forged := world.forged_items().any(func(id: String) -> bool:
		return Relics.ARTIFACTS.get(id, {}).get("rarity") == "legendaire")
	var rank := 0
	if level >= 2 and research >= 1:
		rank = 1
	if level >= 4 and research >= ceili(Tech.TECHNOLOGIES.size() / 2.0) and bourgs >= 2:
		rank = 2
	if level == World.MAX_BUILDING_LEVEL and research == Tech.TECHNOLOGIES.size() and bourgs >= BOURGS_REQUIRED and forged:
		rank = 3
	return {"rank": rank, "rows": [
		{"label": "Niveau de l’Académie", "value": level, "target": World.MAX_BUILDING_LEVEL, "icon": "academie"},
		{"label": "Recherches terminées", "value": research, "target": Tech.TECHNOLOGIES.size(), "icon": "chronique"},
		{"label": "Bourgs fondés", "value": bourgs, "target": BOURGS_REQUIRED, "icon": "cité"},
		{"label": "Artefact légendaire forgé", "value": int(forged), "target": 1, "icon": "atelier"},
	]}


static func _count_bourgs(atlas: Dictionary, seat: String) -> int:
	var capital: String = atlas.get("seats", {}).get(seat, {}).get("capital", "")
	var count := 0
	for id: String in atlas.get("cities", {}):
		if id != capital and atlas["cities"][id]["seat"] == seat:
			count += 1
	return count


static func perform(world: World, command: String, args: Array) -> Dictionary:
	var saved := state(world)
	if not saved.is_empty():
		match command:
			"goal_claim":
				return _claim_daily(world, saved, args[0], args[1])
			"academy_quest":
				var current := quest(world)
				if current.get("ready", false) and current["id"] == args[0]:
					saved["chapter"] = int(saved["chapter"]) + 1
					var result := _reward(world, current)
					var event := world.record("académie", current["name"], current["ending"])
					event["type"] = "council"
					result["message"] = current["ending"] + "\n" + result["message"]
					return result
			"academy_ceremony":
				if saved["attained"] and not saved["celebrated"]:
					saved["celebrated"] = true
					var event := world.record("académie", "Grand Maître de l’Académie", "Le conseil a remis les insignes de Grand Maître.")
					event["type"] = "council"
					return {"ok": true}
	return {"ok": false, "message": "Cette action de l’Académie n’est plus disponible."}


static func _claim_daily(world: World, saved: Dictionary, id: String, date: String) -> Dictionary:
	if date == str(int(saved["day"])):
		for card: Dictionary in saved["cards"]:
			if card["id"] == id and not card["claimed"] and Daily.completed(card):
				card["claimed"] = true
				return _reward(world, Daily.CATALOG[id])
		# Le tableau envoie le jour courant avec l’identifiant daté des primes reportées.
		var parts := id.split("/", true, 1)
		if parts.size() == 2:
			date = parts[0]
			id = parts[1]
	var archive: Dictionary = saved.get("unclaimed", {})
	var earned: Array = archive.get(date, [])
	if id in earned:
		earned.erase(id)
		if earned.is_empty():
			archive.erase(date)
		return _reward(world, Daily.CATALOG[id])
	return {"ok": false, "message": "Cette action de l’Académie n’est plus disponible."}


static func _reward(world: World, spec: Dictionary) -> Dictionary:
	var good: String = spec["good"]
	var amount := mini(int(spec["amount"]), floori(World.MAX_SAVED_STOCK - float(world.resources[good])))
	world.resources[good] += amount
	return {"ok": true, "message": "+%d %s" % [amount, world.resource_name(good).to_lower()]}


## Héros qui rejoignent l’Académie sur un exploit (hero_events.gd) et pas encore arrivés : nom, indice
## et, quand elle est mesurable, progression. La Chronique les montre avec les objectifs et les quêtes.
static func hero_rows(world: World) -> Array[Dictionary]:
	return HeroEvents.rows(world)
