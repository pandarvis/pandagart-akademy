extends RefCounted
## Choisit une action à partir de la cité, de son siège et des rendements déjà calculés.

const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const Map = preload("res://scripts/territory_map.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const Format = preload("res://scripts/ui_format.gd")


static func recommend(world: World, data: Dictionary, tutorial_active: bool, food_balance: float, workers: Dictionary) -> Dictionary:
	if tutorial_active:
		return {}
	if food_balance < 0.0:
		var instruction := "Vérifiez les affectations de la serre."
		if int(workers.get("serre", 0)) < world.worker_slots("serre"):
			var assigned := 0
			for count: int in workers.values():
				assigned += count
			instruction = "Affectez un habitant à la serre." if assigned < world.population \
				else "Réaffectez un habitant à la serre."
		return _advice("population", "Ouvrir Population",
			"Vos vivres baissent de %s par heure. %s" % [Format.decimal(-food_balance), instruction])

	for site: String in World.EXPEDITIONS:
		if Strategy.battle_blocker(world, site).is_empty() and world.can_afford(world.expedition_cost(site)):
			return _advice("expedition", "Voir le repaire", "Votre troupe est prête. Lancez une expédition.", site)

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


static func _cheapest_upgrade(world: World) -> String:
	var cheapest := ""
	var minimum := INF
	for site: String in World.BUILDINGS.keys() + World.LOTS.keys():
		var level := world.building_level(site)
		if level <= 0 or level >= World.MAX_BUILDING_LEVEL:
			continue
		var price := world.upgrade_cost(site)
		if price.is_empty() or not world.can_afford(price):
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
