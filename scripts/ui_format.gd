extends RefCounted


const World = preload("res://scripts/world.gd")
const TechCatalog = preload("res://scripts/tech_catalog.gd")


static func decimal(value: float) -> String:
	if value >= 10000.0:
		return number(value)
	if value > 0.0 and value < 0.001:
		return "< 0,001"
	return ("%.3f" % value).rstrip("0").trim_suffix(".").replace(".", ",")


static func delivery_quantity(value: float) -> float:
	return roundf(value * 100.0) / 100.0


static func delivery_amount(value: float) -> String:
	var quantity := delivery_quantity(value)
	return "< 0,01" if value > 0.0 and quantity == 0.0 else decimal(quantity)


static func delivery_cargo(values: Dictionary) -> String:
	var parts := PackedStringArray()
	for id: String in values:
		parts.append("%s %s" % [delivery_amount(values[id]), _resource_caption(id)])
	return " · ".join(parts)


static func cost(values: Dictionary) -> String:
	if values.has("expedition_reward_wait"):
		return expedition_reward_notice(int(values["expedition_reward_wait"]))
	var parts := PackedStringArray()
	for id: String in values:
		if float(values[id]) > 0.0:
			parts.append(resource_amount(id, values[id]))
	return " · ".join(parts)


static func resource_amount(id: String, amount: float) -> String:
	return "%s %s" % [decimal(amount), _resource_caption(id)]


static func _resource_caption(id: String) -> String:
	var caption: String = TechCatalog.ESSENCES.get(id, {}).get("name", World.RESOURCE_NAMES.get(id, id))
	return caption.to_lower()


static func missing_cost(price: Dictionary, stock: Dictionary) -> Dictionary:
	var missing := {}
	for id: String in price:
		var remaining := float(price[id]) - float(stock.get(id, 0.0))
		if remaining > 0.000001:
			missing[id] = ceilf(remaining * 1000.0 - 0.000001) / 1000.0
	return missing


static func signed(value: float) -> String:
	return ("−" if value < 0.0 else ("+" if value > 0.0 else "")) + decimal(absf(value))


static func depletion(stock: float, rate: float) -> String:
	if rate >= 0.0:
		return ""
	return "Vide dans %s" % duration(ceili(stock / -rate * World.SECONDS_PER_HOUR))


static func population(habitants: int, housing: int) -> String:
	return "%s · %s %s" % [residents(habitants), number(housing), "place" if housing == 1 else "places"]


static func residents(count: int) -> String:
	return "%s %s" % [number(count), "habitant" if count == 1 else "habitants"]


static func expedition_reward_notice(wait: int) -> String:
	return "Les repaires se sont vidés. Prochain butin dans %s." % duration(wait)


static func number(value: float, round_up := false) -> String:
	if value >= 1000000.0:
		return ("%.1f M" % (value / 1000000.0)).replace(".", ",")
	if value >= 10000.0:
		return ("%.1f k" % (value / 1000.0)).replace(".", ",")
	return str(roundi(value) if round_up else floori(value + 0.000001))


static func duration(value: int) -> String:
	var seconds := maxi(0, value)
	if seconds >= 86400:
		return "%s j %s h" % [floori(seconds / 86400.0), floori((seconds % 86400) / 3600.0)]
	if seconds >= 3600:
		var minutes := floori((seconds % 3600) / 60.0)
		var hours := floori(seconds / 3600.0)
		return "%s h %02d min" % [hours, minutes] if minutes > 0 else "%s h" % hours
	if seconds >= 60:
		var minutes := floori(seconds / 60.0)
		return "%s min %02d s" % [minutes, seconds % 60] if seconds % 60 > 0 else "%s min" % minutes
	return "%s s" % seconds
