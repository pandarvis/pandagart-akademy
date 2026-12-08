extends RefCounted
## Postes et détachements sur la carte commune. Les combats sont réglés par war_map.gd.

const Map = preload("res://scripts/territory_map.gd")
const March = preload("res://scripts/war_march.gd")
const Mind = preload("res://scripts/bot_mind.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const ArmyUnits = preload("res://scripts/army_units.gd")

const KEY := "blockades"
const POST_PRICE := {"bois": 300, "pierre": 200, "ecus": 600}
const POST_SECONDS := 3 * 3600
const DAILY_ECUS := 2_000
const FORTIFICATION_DEFENSE := 4.0
const BOT_BUILD_ECUS := 1100
const BOT_RETRY_DAYS := 10
const ORDERS := {"poste_blocus": 3, "stationner": 3, "bloquer": 2, "lever_blocus": 2, "garnir_blocus": 3}


static func rows(atlas: Dictionary) -> Dictionary:
	return atlas.get(KEY, {})


static func neutral(atlas: Dictionary, cell: String) -> bool:
	var profile := Map.profile_of(atlas)
	return Map.valid(cell) and Diplomacy.owner_of(atlas, cell).is_empty() \
		and cell not in Map.raid_sites(profile) and Map.terrain(Map.coordinates(cell), profile) != "eau"


static func post_blocker(atlas: Dictionary, owner: String, cell: String, at: int) -> String:
	if not Map.valid(cell) or Diplomacy.owner_of(atlas, cell) != owner \
			or Map.terrain(Map.coordinates(cell), Map.profile_of(atlas)) == "eau":
		return "Un poste de blocus doit rester sous votre influence."
	if Diplomacy.enemies(atlas, owner, at).is_empty():
		return "Vous devez être en guerre pour construire un poste de blocus."
	if rows(atlas).has(cell):
		return "Cette case accueille déjà un poste ou des troupes."
	return ""


static func add(atlas: Dictionary, cell: String, army: Dictionary, kind: String, at: int) -> Dictionary:
	if not atlas.has(KEY):
		atlas[KEY] = {}
	var row := {"kind": kind, "army": army, "built_at": at + POST_SECONDS if kind == "post" else at,
		"paid": false, "upkeep_at": at + POST_SECONDS if kind == "post" else 0,
		"enabled": false, "notified": []}
	atlas[KEY][cell] = row
	return row


static func active(atlas: Dictionary, cell: String, row: Dictionary, at: int) -> bool:
	if not row.get("enabled", false) or int(row["built_at"]) > at:
		return false
	var owner: String = row["army"]["owner"]
	if ArmyUnits.count(row["army"]["units"]) == 0 and not row.has("fight"):
		return false
	if row["kind"] == "post":
		return row["paid"] and Diplomacy.owner_of(atlas, cell) == owner
	return neutral(atlas, cell)


static func hostile(atlas: Dictionary, cell: String, traveler: String, at: int) -> Dictionary:
	var row: Dictionary = rows(atlas).get(cell, {})
	if row.is_empty() or not active(atlas, cell, row, at):
		return {}
	return row if Diplomacy.at_war(atlas, traveler, row["army"]["owner"], at) else {}


static func blocked_cells(atlas: Dictionary, traveler: String, at: int) -> Dictionary:
	var cells := {}
	for cell: String in rows(atlas):
		if not hostile(atlas, cell, traveler, at).is_empty():
			cells[cell] = true
	return cells


static func next_boundary(atlas: Dictionary, from: int, limit: int) -> int:
	for row: Dictionary in rows(atlas).values():
		var due := int(row["upkeep_at"])
		if due > from:
			limit = mini(limit, due)
	return limit


static func advance(atlas: Dictionary, worlds: Dictionary, at: int, events: Dictionary) -> void:
	var posts := rows(atlas)
	for cell: String in posts.keys():
		var row: Dictionary = posts[cell]
		if row.has("stationing"):
			continue
		var army: Dictionary = row["army"]
		var owner: String = army["owner"]
		var placed := Diplomacy.owner_of(atlas, cell) == owner if row["kind"] == "post" else neutral(atlas, cell)
		if not placed or (row["kind"] == "troops" and ArmyUnits.count(army["units"]) == 0):
			if not row.has("fight"):
				remove(atlas, worlds, cell, at, events)
			continue
		if row["kind"] == "post" and int(row["upkeep_at"]) <= at:
			row["enabled"] = true
			row["paid"] = false
			row["upkeep_at"] = at + Diplomacy.DAY
			if ArmyUnits.count(army["units"]) > 0 and not Diplomacy.enemies(atlas, owner, at).is_empty():
				row["paid"] = pay(atlas, worlds, owner, DAILY_ECUS)
		announce(atlas, worlds, cell, at, events)


static func pay(atlas: Dictionary, worlds: Dictionary, owner: String, amount: int) -> bool:
	if amount == 0:
		return true
	if worlds.has(owner):
		return worlds[owner].spend({"ecus": amount})
	var bank: Dictionary = atlas.get("commerce", {}).get("treasuries", {})
	if float(bank.get(owner, 0.0)) < amount:
		return false
	bank[owner] = float(bank[owner]) - amount
	return true


static func announce(atlas: Dictionary, worlds: Dictionary, cell: String, at: int, events := {}) -> void:
	var row: Dictionary = rows(atlas)[cell]
	var enemies := Diplomacy.enemies(atlas, row["army"]["owner"], at) if active(atlas, cell, row, at) else {}
	var notified: Array = row["notified"]
	if not notified.is_empty() and enemies.is_empty() and not Diplomacy.enemies(atlas, row["army"]["owner"], at).is_empty():
		notice(atlas, worlds, cell, notified + [row["army"]["owner"]], "Blocus tombé", at, events)
	for enemy: String in enemies:
		if enemy not in notified:
			Mind.note(atlas, enemy, row["army"]["owner"], "blockade", at)
			notice(atlas, worlds, cell, [enemy], "Blocus posé contre vous", at, events)
	row["notified"] = enemies.keys()


static func remove(atlas: Dictionary, worlds: Dictionary, cell: String, at: int, events := {}) -> void:
	var row: Dictionary = rows(atlas)[cell]
	var army: Dictionary = row["army"]
	var affected: Array = row["notified"] + [army["owner"]]
	if row.get("enabled", false):
		notice(atlas, worlds, cell, affected, "Blocus tombé", at, events)
	if worlds.has(army["owner"]):
		var world = worlds[army["owner"]]
		world.receive_wounded(ArmyUnits.count(army.get("wounded", {})))
		var stock: Dictionary = world.strategy_data["units"]
		for unit: String in army["units"]:
			stock[unit] = int(stock.get(unit, 0)) + int(army["units"][unit])
	rows(atlas).erase(cell)


static func notice(atlas: Dictionary, worlds: Dictionary, cell: String, recipients: Array, title: String,
		at: int, events: Dictionary) -> void:
	for seat: String in recipients:
		if worlds.has(seat):
			var entry: Dictionary = worlds[seat].record("guerre", title, Map.title(cell, Map.profile_of(atlas)), at)
			entry["diplomacy"] = {"cell": cell}
			if events.has(seat):
				events[seat].append(entry)


static func valid_save(atlas: Dictionary) -> bool:
	var posts: Variant = atlas.get(KEY, {})
	if not posts is Dictionary:
		return false
	for cell in posts:
		var row: Variant = posts[cell]
		if not cell is String or not Map.valid(cell) or not row is Dictionary \
				or row.get("kind") not in ["post", "troops"] or not row.get("army") is Dictionary:
			return false
		var army: Dictionary = row["army"]
		if not army.get("owner") is String or not Diplomacy.is_nation(atlas, army["owner"]) \
				or not army.get("home_city") is String or not Map.valid(army["home_city"]) \
				or not army.get("units") is Dictionary or not row.get("notified") is Array \
				or not row.get("paid") is bool or not row.get("enabled") is bool:
			return false
		for key in ["built_at", "upkeep_at"]:
			var value: Variant = row.get(key)
			if not (value is int or value is float) or not is_finite(float(value)) or value < 0:
				return false
		for key in ["fight", "stationing"]:
			if row.has(key) and (not row[key] is String or not atlas.get("wars", {}).has(row[key])):
				return false
		for enemy in row["notified"]:
			if not enemy is String:
				return false
		for unit in army["units"]:
			var count: Variant = army["units"][unit]
			if not unit is String or not (count is int or count is float) or not is_finite(float(count)) \
					or count < 0 or count != floorf(count):
				return false
	return true
