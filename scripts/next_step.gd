extends RefCounted
## Choisit une action à partir de la cité, de son siège et des rendements déjà calculés.

const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const Map = preload("res://scripts/territory_map.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const Format = preload("res://scripts/ui_format.gd")
const Goals = preload("res://scripts/academy_goals.gd")
const Daily = preload("res://scripts/daily_goals.gd")


static func recommend(world: World, data: Dictionary, tutorial_active: bool, food_balance: float, workers: Dictionary) -> Dictionary:
	if tutorial_active:
		return {}
	if world.building_level("futaie") > 0 and world.building_level("atelier") == 0 \
			and int(workers.get("futaie", 0)) == 0 and world.free_workers() > 0:
		return _advice("population", "Ouvrir Population", "Affectez un habitant à la futaie pour produire du bois.")
	if not world.jobs.has("construction"):
		for site: String in World.FIRST_BUILDINGS:
			if world.building_level(site) == 0 and world.can_afford(world.upgrade_cost(site), site):
				return _advice("build", "Voir la parcelle", "Construisez · %s" % world.construction_name(site), site)
	if food_balance < 0.0:
		if world.building_level("serre") == 0:
			return _advice("build", "Voir la parcelle", "La serre lunaire fournira des vivres à votre cité.", "serre")
		var instruction := "Vérifiez les affectations de la serre."
		if int(workers.get("serre", 0)) < world.worker_slots("serre"):
			var assigned := 0
			for count: int in workers.values():
				assigned += count
			instruction = "Affectez un habitant à la serre." if assigned < world.population \
				else "Réaffectez un habitant à la serre."
		return _advice("population", "Ouvrir Population",
			"Vos vivres baissent de %s par heure. %s" % [Format.decimal(-food_balance), instruction])

	var wait := world.expedition_reward_wait()
	var purpose := _victory_purpose(world) if wait > 0 else ""
	if wait == 0 or not purpose.is_empty():
		for site: String in World.EXPEDITIONS:
			var price := world.expedition_cost(site)
			if Strategy.battle_blocker(world, site).is_empty() and world.can_afford(price):
				var text := "Votre troupe est prête. Lancez une expédition."
				if wait > 0:
					text = "Départ sans butin pour %s. Coût du départ · %s. Prochain butin dans %s." % [
						purpose, Format.cost(price), Format.duration(wait)]
				return _advice("expedition", "Voir le repaire", text, site)

	if not world.jobs.has("construction"):
		var site := _cheapest_upgrade(world)
		if not site.is_empty():
			var id := site if World.BUILDINGS.has(site) else site + "/" + String(world.lots[site])
			return _advice("upgrade", "Voir le bâtiment",
				"Aucun chantier en cours. Améliorez le bâtiment « %s »." % world.construction_name(id), site)

	if world.research_in_progress().is_empty() and data.get("research", {}).is_empty():
		for id: String in Tech.TECHNOLOGIES:
			if world.can_research(id):
				return _advice("research", "Ouvrir Recherches",
					"Lancez une recherche. %s est accessible." % Tech.TECHNOLOGIES[id]["name"], id)
		if not data.get("surveyed", false) and world.can_afford(Territory.RESEARCH_PRICE):
			return _advice("survey", "Ouvrir Recherche", "Lancez l’étude de la cartographie runique.")

	var tile := _claimable_tile(data)
	if not tile.is_empty():
		return _advice("claim", "Ouvrir l’Atlas", "Un terrain doré vous attend sur l’Atlas.", tile)
	return {}


static func _victory_purpose(world: World) -> String:
	var goals := PackedStringArray()
	for card: Dictionary in Goals.state(world).get("cards", []):
		if card["id"] == "victory" and not card["claimed"] and not Daily.completed(card):
			goals.append("valider l’objectif du jour")
	var quest := Goals.quest(world)
	if quest.get("id") == "familiar" and quest["unlocked"] and not quest["ready"]:
		goals.append("débloquer la quête « %s »" % quest["name"])
	return " et ".join(goals)


static func _cheapest_upgrade(world: World) -> String:
	var cheapest := ""
	var minimum := INF
	for site: String in World.BUILDINGS.keys() + World.LOTS.keys():
		var level := world.building_level(site)
		if level <= 0 or level >= World.MAX_BUILDING_LEVEL:
			continue
		var price := world.upgrade_cost(site)
		if price.is_empty() or not world.can_afford(price, site):
			continue
		var total := 0.0
		for amount in price.values():
			total += float(amount)
		if total < minimum:
			minimum = total
			cheapest = site
	return cheapest


static func _claimable_tile(data: Dictionary) -> String:
	for id: String in data["tiles"]:
		var owner: String = data["tiles"][id]["city"]
		if data["cities"].get(owner, {}).get("seat") != data["seat"] or data["claims"].has(owner):
			continue
		var point := Map.coordinates(id)
		for step: Vector2i in Map.NEIGHBORS:
			var neighbor := Map.key(point + step)
			if not data["reserved_claims"].has(neighbor) and owner in Territory.claim_sources_in(data, neighbor):
				return neighbor
	return ""


static func _advice(action: String, button: String, text: String, target := "") -> Dictionary:
	return {"action": action, "button": button, "text": text, "target": target}


static func compact(advice: Dictionary, world: World) -> PackedStringArray:
	var caption := "Prochaine étape"
	var destination: String = advice["button"]
	var target: String = advice["target"]
	match advice["action"]:
		"build":
			caption = "Iris · Une parcelle à construire"
			destination = "Voir la parcelle libre"
		"upgrade":
			caption = "Iris · Aucun chantier en cours"
			var site := target if World.BUILDINGS.has(target) else target + "/" + String(world.lots[target])
			var name := world.construction_name(site)
			var article := "la " if name == "Futaie" or name == "Serre lunaire" else ""
			destination = "Voir " + article + name
		"expedition":
			caption = "Iris · Expédition disponible"
		"research", "survey":
			caption = "Iris · Recherche disponible"
		"claim":
			caption = "Iris · Un terrain à revendiquer"
	return PackedStringArray([caption, destination])
