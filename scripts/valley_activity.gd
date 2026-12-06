extends RefCounted
## Nouvelles partagées et libellés de livraison construits à partir des données du serveur.

const PopulationUnits = preload("res://scripts/population_units.gd")
const Format = preload("res://scripts/ui_format.gd")
const Map = preload("res://scripts/territory_map.gd")
const Daily = preload("res://scripts/daily_goals.gd")


static func published(chronicle: Array, seat: int) -> Array:
	return chronicle.filter(func(event: Dictionary) -> bool:
		var title: String = event["title"]
		var delivery: Dictionary = event.get("delivery", {})
		return event["category"] == "recherche" \
			or (event["category"] == "territoire" and (title.begins_with("Bourg fondé · ")
				or title.begins_with("Recherche achevée · "))) \
			or int(delivery.get("from_seat", 0)) == seat)


static func delivery_key(delivery: Dictionary) -> String:
	return "%s/%s" % [int(delivery["from_seat"]), delivery["request_id"]]


static func is_bourg(delivery: Dictionary) -> bool:
	return delivery.get("bourg", delivery.get("destination") not in [Map.CAPITALS["1"][0], Map.CAPITALS["2"][0]])


static func _delivery_total(delivery: Dictionary) -> float:
	var total := 0.0
	var delivered: Dictionary = delivery.get("delivered", {})
	for resource: String in delivered:
		total += float(delivered[resource]) / PopulationUnits.resource_scale(resource)
	return total


static func meets_delivery_threshold(delivery: Dictionary) -> bool:
	return Format.delivery_quantity(_delivery_total(delivery)) >= Daily.CARAVAN_MIN_DELIVERY


static func delivery_status(delivery: Dictionary) -> String:
	var lines := PackedStringArray()
	if delivery.get("delivered", {}).size() > 1:
		lines.append("Total livré · %s unités." % Format.delivery_amount(_delivery_total(delivery)))
	if not meets_delivery_threshold(delivery):
		var threshold := "%d unités de chargement" % Daily.CARAVAN_MIN_DELIVERY
		var delivered: Dictionary = delivery.get("delivered", {})
		if delivered.size() == 1 and delivered.has("vivres"):
			threshold = "%s repas" % Format.grouped(Daily.CARAVAN_MIN_DELIVERY * PopulationUnits.COHORT)
		lines.append("Livraison sous le seuil de %s." % threshold)
	return " ".join(lines)


static func delivery_text(event: Dictionary, cities: Dictionary) -> String:
	var delivery: Dictionary = event["delivery"]
	var delivered: Dictionary = delivery.get("delivered", {})
	if delivered.is_empty():
		return event["detail"]
	var origin: String = delivery.get("origin", "")
	var from: String = str(int(delivery["from_seat"]))
	var sender: String = cities.get(origin, {}).get("name", Map.CAPITALS[from][1])
	var destination: String = delivery.get("destination", "")
	var place: String = cities.get(destination, {}).get("name", String(event["title"]).get_slice(" · ", 1))
	var text := "%s a livré %s %s %s." % [sender, Format.delivery_cargo(delivered), "au" if is_bourg(delivery) else "à", place]
	var returned: Dictionary = delivery.get("returned", {})
	if not returned.is_empty():
		text += " Retour à l’expéditrice · %s." % Format.cost(returned)
	var status := delivery_status(delivery)
	if not status.is_empty():
		text += " " + status
	return text
