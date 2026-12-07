extends RefCounted


const World = preload("res://scripts/world.gd")
const TechCatalog = preload("res://scripts/tech_catalog.gd")


static func decimal(value: float) -> String:
	if absf(value) >= 10_000.0:
		return number(value)
	if value > 0.0 and value < 0.001:
		return "< 0,001"
	return ("%.3f" % value).rstrip("0").trim_suffix(".").replace(".", ",")


static func payroll(daily_cost: float) -> String:
	return "Solde : −%s écus/jour" % decimal(daily_cost)


static func delivery_quantity(value: float) -> float:
	return roundf(value * 100.0) / 100.0


static func delivery_amount(value: float) -> String:
	var quantity := delivery_quantity(value)
	return "< 0,01" if value > 0.0 and quantity == 0.0 else decimal(quantity)


static func delivery_resource_amount(id: String, value: float) -> String:
	if id != "vivres" or absf(value) < 1_000.0:
		return delivery_amount(value)
	var whole := floori(delivery_quantity(value))
	var fraction := delivery_quantity(value) - whole
	return grouped(whole) + (decimal(fraction).trim_prefix("0") if fraction > 0.000001 else "")


static func delivery_cargo(values: Dictionary) -> String:
	var parts := PackedStringArray()
	for id: String in values:
		parts.append("%s %s" % [delivery_resource_amount(id, values[id]), _resource_caption(id)])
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
	return "%s %s" % [resource_quantity(id, amount), _resource_caption(id)]


static func resource_quantity(id: String, amount: float) -> String:
	if id == "vivres" and absf(amount) >= 1_000.0 and absf(amount) < 10_000.0:
		return grouped(roundi(amount))
	return decimal(amount)


static func cost_stock(id: String, held: float, required: float) -> String:
	var stock := number(held)
	if TechCatalog.ESSENCES.has(id) or required != floorf(required):
		stock = decimal(held)
	return "%s : %s / %s" % [_resource_name(id), stock, resource_quantity(id, required)]


static func cost_shortage(values: Dictionary) -> String:
	var parts := PackedStringArray()
	for id: String in values:
		var amount := decimal(values[id]) if TechCatalog.ESSENCES.has(id) else rate(values[id])
		parts.append("%s %s" % [amount, _resource_caption(id)])
	return " · ".join(parts)


static func _resource_name(id: String) -> String:
	if id == "fer":
		return "Fer"
	if id == "vivres":
		return "Repas"
	return TechCatalog.ESSENCES.get(id, {}).get("name", World.RESOURCE_NAMES.get(id, id))


static func _resource_caption(id: String) -> String:
	return _resource_name(id).to_lower()


static func missing_cost(price: Dictionary, stock: Dictionary) -> Dictionary:
	var missing := {}
	for id: String in price:
		var remaining := float(price[id]) - float(stock.get(id, 0.0))
		if remaining > 0.000001:
			missing[id] = ceilf(remaining * 1000.0 - 0.000001) / 1000.0
	return missing


static func rate(value: float) -> String:
	if absf(value) < 0.1 or absf(value) >= 10000.0:
		return decimal(value)
	var rounded := ("%.1f" % value).trim_suffix(".0")
	if absf(value) >= 1_000.0:
		var whole := rounded.get_slice(".", 0)
		rounded = grouped(int(whole)) + rounded.trim_prefix(whole)
	return rounded.replace(".", ",")


static func signed(value: float) -> String:
	var sign_text := "−" if value < 0.0 else ("+" if value > 0.0 else "")
	var amount := rate(absf(value))
	if amount.begins_with("< "):
		return "< " + sign_text + amount.trim_prefix("< ") if value > 0.0 else "> −" + amount.trim_prefix("< ")
	return sign_text + amount


static func depletion(stock: float, rate: float) -> String:
	if rate >= 0.0:
		return ""
	return "Vide dans %s" % duration(ceili(stock / -rate * World.SECONDS_PER_HOUR))


static func population(habitants: int, housing: int) -> String:
	return "%s · %s %s" % [residents(habitants), grouped(housing), "place" if housing == 1 else "places"]


static func residents(count: int) -> String:
	return "%s %s" % [grouped(count), "habitant" if count == 1 else "habitants"]


static func grouped(value: int) -> String:
	var digits := str(absi(value))
	var result := ""
	while digits.length() > 3:
		result = " " + digits.right(3) + result
		digits = digits.left(-3)
	return ("−" if value < 0 else "") + digits + result


## Effectif d’une armée, compact dès mille soldats (P2) : « 850 », « 1,2 k », « 34 k », « 1,2 M ».
static func troops(count: int) -> String:
	if absi(count) >= 999_950:
		return _compact(count / 1_000_000.0, "M")
	if absi(count) >= 1_000:
		return _compact(count / 1_000.0, "k")
	return str(count)


## « 1 garde », « 850 gardes », « 1,2 k gardes » ; name est le nom d’un soldat au singulier.
static func soldiers(count: int, name := "soldat") -> String:
	if absi(count) <= 1:
		return "%d %s" % [count, name]
	var words := name.split(" ")
	if not words[0].ends_with("s") and not words[0].ends_with("x"):
		words[0] += "s"
	return "%s %s" % [troops(count), " ".join(words)]


static func people_pair(used: int, capacity: int) -> String:
	return "%s / %s" % [grouped(used), grouped(capacity)]


static func expedition_reward_notice(wait: int) -> String:
	return "Les repaires se sont vidés. Prochain butin dans %s." % duration(wait)


static func number(value: float, round_up := false) -> String:
	if absf(value) >= 999_950.0:
		return _compact(value / 1_000_000.0, "M")
	if absf(value) >= 10_000.0:
		return _compact(value / 1_000.0, "k")
	return str(roundi(value) if round_up else floori(value + 0.000001))


## Compte à rebours court, posé au-dessus d’un chantier de la cité : « 0:18 », « 12:05 », « 2 h 14 », « 3 j 4 h ».
static func countdown(value: int) -> String:
	var seconds := maxi(0, value)
	if seconds >= 86400:
		return "%s j %s h" % [floori(seconds / 86400.0), floori((seconds % 86400) / 3600.0)]
	if seconds >= 3600:
		return "%s h %02d" % [floori(seconds / 3600.0), floori((seconds % 3600) / 60.0)]
	return "%s:%02d" % [floori(seconds / 60.0), seconds % 60]


static func _compact(value: float, suffix: String) -> String:
	return ("%.1f" % value).trim_suffix(".0").replace(".", ",") + " " + suffix


static func duration(value: int) -> String:
	var seconds := maxi(0, value)
	if seconds >= 86400:
		return "%s j %s h" % [floori(seconds / 86400.0), floori((seconds % 86400) / 3600.0)]
	if seconds >= 3600:
		var minutes := floori((seconds % 3600) / 60.0)
		var hours := floori(seconds / 3600.0)
		return "%s h %02d min" % [hours, minutes] if minutes > 0 else "%s h" % hours
	if seconds >= 60:
		var minutes := floori(seconds / 60.0)
		return "%s min %02d s" % [minutes, seconds % 60] if seconds % 60 > 0 else "%s min" % minutes
	return "%s s" % seconds
