extends RefCounted
## Nouvelles partagées et libellés de livraison construits à partir des données du serveur.

const Format = preload("res://scripts/ui_format.gd")
const Map = preload("res://scripts/territory_map.gd")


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
	var text := "%s a livré %s %s %s." % [sender, Format.cost(delivered), "au" if is_bourg(delivery) else "à", place]
	var returned: Dictionary = delivery.get("returned", {})
	if not returned.is_empty():
		text += " Retour à l’expéditrice · %s." % Format.cost(returned)
	return text
