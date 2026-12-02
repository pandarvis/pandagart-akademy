extends RefCounted


const World = preload("res://scripts/world.gd")


static func decimal(value: float) -> String:
	if value >= 10000.0:
		return number(value)
	if value > 0.0 and value < 0.001:
		return "< 0,001"
	return ("%.3f" % value).rstrip("0").trim_suffix(".").replace(".", ",")


static func cost(values: Dictionary) -> String:
	if values.has("expedition_reward_wait"):
		return expedition_reward_notice(int(values["expedition_reward_wait"]))
	var parts := PackedStringArray()
	for resource in World.RESOURCE_NAMES:
		var amount := int(values.get(resource, 0))
		if amount > 0:
			parts.append("%s %s" % [number(amount), World.RESOURCE_NAMES[resource].to_lower()])
	return " · ".join(parts)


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
