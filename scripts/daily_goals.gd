extends RefCounted
## Tirage et compteurs purs. Le jour et la graine sont fournis par la cité.

const DAY := 86_400
const COUNT := 3
const REWARD_DAYS := 7
const CARAVAN_MIN_DELIVERY := 20
const QUEST_COUNT := 4
const HARVESTS := ["bois", "herbes", "cristaux"]
const CATALOG := {
	"bois": {"label": "Produisez 200 bois", "event": "bois", "target": 200, "good": "herbes", "amount": 10},
	"herbes": {"label": "Produisez 120 herbes", "event": "herbes", "target": 120, "good": "bois", "amount": 12},
	"cristaux": {"label": "Produisez 30 cristaux", "event": "cristaux", "target": 30, "good": "herbes", "amount": 10},
	"build": {"label": "Lancez un chantier en cité", "event": "construction", "target": 1, "good": "herbes", "amount": 10},
	"build_twice": {"label": "Lancez deux chantiers en cité", "event": "construction", "target": 2, "good": "bois", "amount": 15},
	"research": {"label": "Lancez une recherche", "event": "research", "target": 1, "good": "bois", "amount": 12},
	"victory": {"label": "Gagnez une expédition", "event": "victory", "target": 1, "good": "herbes", "amount": 12},
	"caravan": {"label": "Livrez au moins %s unités de chargement à l’autre cité en une caravane" % CARAVAN_MIN_DELIVERY,
		"event": "caravan", "target": 1, "good": "ecus", "amount": 5},
}


static func day_at(wall_time: int, offset_minutes: int) -> int:
	return floori(float(wall_time + offset_minutes * 60) / DAY)


static func open_day(state: Dictionary, day: int, seed: int, actions: Array[String]) -> void:
	if not state.is_empty() and day <= state["day"]:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%s/%s" % [seed, day]).hash()
	var pool: Array[String] = []
	pool.assign(HARVESTS)
	pool.append_array(actions)
	var chosen: Array[String] = []
	if not actions.is_empty():
		var first := actions[rng.randi_range(0, actions.size() - 1)]
		chosen.append(first)
		pool.erase(first)
	while chosen.size() < COUNT:
		chosen.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	if state.is_empty():
		state.merge({"seed": seed, "chapter": 0, "won": false, "bourgs": 0,
			"attained": false, "celebrated": false})
	else:
		_archive_rewards(state, day)
	state["day"] = day
	state["cards"] = []
	for id in chosen:
		state["cards"].append({"id": id, "progress": 0.0, "claimed": false})


static func _archive_rewards(state: Dictionary, day: int) -> void:
	var archive: Dictionary = state.get("unclaimed", {})
	var oldest := day - REWARD_DAYS
	for date: String in archive.keys():
		if int(date) < oldest:
			archive.erase(date)
	if int(state["day"]) >= oldest:
		var earned := []
		for card: Dictionary in state["cards"]:
			if not card["claimed"] and completed(card):
				earned.append(card["id"])
		if not earned.is_empty():
			archive[str(int(state["day"]))] = earned
	state["unclaimed"] = archive


static func note(state: Dictionary, event: String, amount: float) -> void:
	if state.is_empty() or amount <= 0.0:
		return
	if event == "victory":
		state["won"] = true
	for card: Dictionary in state["cards"]:
		var spec: Dictionary = CATALOG[card["id"]]
		if spec["event"] == event and not card["claimed"]:
			card["progress"] = minf(spec["target"], float(card["progress"]) + amount)


static func completed(card: Dictionary) -> bool:
	return float(card["progress"]) + 0.000001 >= CATALOG[card["id"]]["target"]


static func valid(state: Variant) -> bool:
	if not state is Dictionary:
		return false
	if state.is_empty():
		return true
	if not _integer_in(state.get("seed"), 0, 0xffffffff) or not _integer_in(state.get("day"), 0, 100_000_000) \
			or not _integer_in(state.get("chapter"), 0, QUEST_COUNT) or not _integer_in(state.get("bourgs"), 0, 4):
		return false
	for field in ["won", "attained", "celebrated"]:
		if not state.get(field) is bool:
			return false
	if state["celebrated"] and not state["attained"]:
		return false
	var cards: Variant = state.get("cards")
	if not cards is Array or cards.size() != COUNT:
		return false
	var seen := {}
	for card in cards:
		if not card is Dictionary or not card.get("id") is String or not CATALOG.has(card["id"]) \
				or seen.has(card["id"]) or not card.get("claimed") is bool:
			return false
		var amount: Variant = card.get("progress")
		if not (amount is float or amount is int) or not is_finite(float(amount)) \
				or amount < 0 or amount > CATALOG[card["id"]]["target"] or (card["claimed"] and not completed(card)):
			return false
		seen[card["id"]] = true
	var archive: Variant = state.get("unclaimed", {})
	if not archive is Dictionary or archive.size() > REWARD_DAYS:
		return false
	var day := int(state["day"])
	for date in archive:
		if not date is String or not date.is_valid_int() or date != str(int(date)) \
				or int(date) < maxi(0, day - REWARD_DAYS) or int(date) >= day:
			return false
		var earned: Variant = archive[date]
		if not earned is Array or earned.is_empty() or earned.size() > COUNT:
			return false
		seen.clear()
		for id in earned:
			if not id is String or not CATALOG.has(id) or seen.has(id):
				return false
			seen[id] = true
	return true


static func _integer_in(value: Variant, lower: int, upper: int) -> bool:
	return (value is int or value is float) and value >= lower and value <= upper and int(value) == value
