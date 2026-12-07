extends RefCounted
## Pure lecture de la case et de l'instantané militaire déjà filtré pour le siège.
const Map = preload("res://scripts/territory_map.gd")
const Format = preload("res://scripts/ui_format.gd")
const Motion = preload("res://scripts/ui_motion.gd")
const Cities = preload("res://scripts/map_city_art.gd")

static func read(context: Control, id: String) -> Dictionary:
	if not Map.valid(id):
		return {}
	var atlas: Dictionary = context.territory_map()
	var seat: String = context.territory_seat()
	var city := Cities.describe(atlas, id, seat, context.world.building_level("academie"),
		context.world.allegiance, context._ally_summary)
	var plot: Dictionary = atlas.tiles.get(id, {})
	var owner: Dictionary = atlas.cities.get(plot.get("city", ""), {})
	var owner_seat: String = owner.get("seat", "")
	var pig: Color = Cities.NEUTRAL
	if not city.is_empty():
		pig = city.tint if city.rank > 0 else Cities.NEUTRAL
	elif not owner_seat.is_empty():
		pig = Cities.SEATS.get(owner_seat, pig)
	elif atlas.get("bot_tiles", {}).has(id):
		var kingdom: Dictionary = atlas.kingdoms.get(atlas.bot_tiles[id], {})
		pig = Cities.KINGDOMS.get(kingdom.get("id", ""), pig)
	var date := Time.get_datetime_dict_from_system(false)
	return {"id": id, "ground": Map.terrain(Map.coordinates(id), Map.profile_of(atlas)), "resource": Map.deposit(id, Map.profile_of(atlas)).get("resource", ""),
		"building": plot.get("building", ""), "level": plot.get("level", 0), "damaged": plot.get("damaged", false),
		"unstable": plot.has(Map.UNSTABLE_KEY), "city": city, "tint": pig,
		"troops": troops(context.campaigns.wars, id, seat), "winter": Motion.preferences.weather and int(date.month) in [12, 1, 2],
		"hour": float(date.hour) + floori(int(date.minute) / 15.0) * 0.25}

static func troops(wars: Dictionary, id: String, viewer: String) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	for war: Dictionary in wars.values():
		if war.get("status", "") == "finished":
			continue
		for role: String in ["marches", "reinforcements", "returns"]:
			for trip: Dictionary in war.get(role, []):
				if trip.get("position", "") != id or trip.get("status", "") not in ["marching", "waiting"]:
					continue
				var owner: String = trip.get("seat", "")
				var strength := int(trip.get("strength", -1)) if owner == viewer else -1
				var state := "En attente" if trip.status == "waiting" else "En marche"
				if role == "returns":
					state = "En retour"
				groups.append({"mine": owner == viewer, "strength": strength, "status": state,
					"tint": Cities.SEATS.get(owner, Cities.NEUTRAL)})
	return groups

static func army_text(group: Dictionary) -> String:
	var count: int = group.strength
	var strength := "Effectif inconnu" if count < 0 else "%s soldat%s" % [Format.troops(count), "" if count == 1 else "s"]
	return "%s · %s · %s" % ["Votre armée" if group.mine else "Armée en vue", group.status, strength]
