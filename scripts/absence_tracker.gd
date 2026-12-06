extends RefCounted
## Relie le bilan à la sauvegarde solo et au dernier instantané reçu en vallée.

const PopulationMigration = preload("res://scripts/population_migration.gd")
const Report = preload("res://scripts/absence_report.gd")
const Influence = preload("res://scripts/territory_influence.gd")
const World = preload("res://scripts/world.gd")
const Territory = preload("res://scripts/territory.gd")
const Map = preload("res://scripts/territory_map.gd")
const WarMap = preload("res://scripts/war_map.gd")
const Goals = preload("res://scripts/academy_goals.gd")
const Strategy = preload("res://scripts/strategy.gd")
const SAVE_KEY := "last_absence_report"
const VALLEY_FILE := "absence_vallee.cfg"
const CHECKPOINT_INTERVAL := 15
const CHECKPOINT_VERSION := 2

var last_report: Dictionary = {}
var pending := false
var _checkpoint: Dictionary = {}
var _valley_key := ""
var _saved_at := 0


func solo(world: World, before: Dictionary, after: Dictionary, elapsed: int, finished: Array) -> void:
	var fresh := Report.build(before, after, elapsed, finished)
	pending = not fresh.is_empty()
	if pending:
		world.strategy_data[SAVE_KEY] = fresh
	last_report = _saved_report(world.strategy_data.get(SAVE_KEY))


func valley(folder: String, key: String, after: Dictionary, wall: int, finished: Array) -> void:
	if _checkpoint.is_empty() or key != _valley_key:
		pending = false
		last_report = {}
		_valley_key = key
		_checkpoint = _load_checkpoint(folder, key)
		_saved_at = int(_checkpoint.get("wall", 0))
		last_report = _saved_report(_checkpoint.get("report"))
	var before: Dictionary = _checkpoint.get("state", {})
	var elapsed := wall - int(_checkpoint.get("wall", wall))
	var fresh := Report.build(before, after, elapsed, finished)
	if not fresh.is_empty():
		last_report = fresh
		pending = true
	_checkpoint = {"version": CHECKPOINT_VERSION, "wall": wall, "state": after, "report": last_report}
	if pending or wall - _saved_at >= CHECKPOINT_INTERVAL:
		flush_valley(folder)


func flush_valley(folder: String) -> void:
	if _valley_key.is_empty() or _checkpoint.is_empty():
		return
	var file := ConfigFile.new()
	var path := folder.path_join(VALLEY_FILE)
	file.load(path)
	file.set_value(_valley_key, "checkpoint", _checkpoint)
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return
	var staged := "%s.%s.tmp" % [path, OS.get_process_id()]
	if file.save(staged) == OK and DirAccess.rename_absolute(staged, path) == OK:
		_saved_at = _checkpoint["wall"]
	else:
		DirAccess.remove_absolute(staged)


func leave_valley(folder: String) -> void:
	flush_valley(folder)
	_checkpoint = {}
	_valley_key = ""
	pending = false


static func valley_key(profile: Dictionary) -> String:
	var address: String = profile.get("address", "")
	if address.is_empty():
		return ""
	return ("%s|%s|%s" % [address.to_lower(), profile["port"], profile["seat"]]).sha256_text()


static func objectives(context: Node) -> Array:
	return _claimable_objectives(context.world)


static func _claimable_objectives(world: World) -> Array:
	var rows: Array[Dictionary] = []
	var day: int = Goals.state(world).get("day", -1)
	for objective: Dictionary in Goals.daily_rows(world):
		if not objective["ready"]:
			continue
		var id: String = objective["id"]
		# La même prime garde son identité lorsqu’elle passe dans les primes reportées.
		var earned_id := id if "/" in id else "%d/%s" % [day, id]
		rows.append({"earned_id": earned_id,
			"title": "Prime à récupérer",
			"detail": objective["label"], "action": {"label": "Récupérer la prime", "route": "objective",
				"target": id, "earned_id": earned_id}})
	return rows


static func snapshot(world: World, atlas: Dictionary, seat: String, routes := [], wars := {},
		in_valley := false, objectives: Variant = null) -> Dictionary:
	var result := world.absence_snapshot()
	result["population"] = Influence.seat_population(atlas, seat, world.population)
	result["battle_result"] = battle_result(Strategy.battle(world))
	if result["battle_result"].is_empty():
		result["battle_result"] = last_battle_result(world)
	result["seat"] = seat
	result["valley"] = in_valley
	result["caravans"] = routes.duplicate(true)
	result["objectives"] = _claimable_objectives(world) if objectives == null else objectives
	var territory := Territory.seat_view(atlas, seat, false)
	result["capital"] = territory["capital"]
	var cities := {}
	for id: String in territory["cities"]:
		var city: Dictionary = territory["cities"][id]
		var entry := {"name": city["name"], "seat": city["seat"]}
		if city["seat"] == seat and id != territory["capital"]:
			var food: Dictionary = atlas.get("bourg_food", {}).get(id, {})
			if food.is_empty():
				food = Territory.food(world, id, territory)
			var balance: float = food.get("balance", 0.0)
			if balance < 0.0:
				entry["reserve_seconds"] = ceili(float(food.get("stock", city["food"])) / -balance * World.SECONDS_PER_HOUR)
		cities[id] = entry
	result["cities"] = cities
	var places := {}
	var geography := Map.profile_of(atlas)
	for id: String in territory["tiles"].keys() + territory["bot_tiles"].keys() + territory["kingdoms"].keys() + Map.raid_sites(geography):
		places[id] = Map.title(id, geography)
	var work := {}
	for job: Dictionary in territory["work"].values():
		work[Territory.BUILDINGS[job["kind"]]["name"]] = job["tile"]
		places[job["tile"]] = Map.title(job["tile"], geography)
	result["territory_work"] = work
	result["wars"] = {}
	var campaigns := wars if in_valley else WarMap.seat_view(atlas, seat)
	for id: String in campaigns:
		var war: Dictionary = campaigns[id]
		places[war["target"]] = cities.get(war["target"], {}).get("name", Map.title(war["target"], geography))
		result["wars"][id] = {"target": war["target"], "status": war["status"], "lead": war["lead"],
			"defender": war.get("defender", ""), "invited": war.get("invited", ""),
			"expires_at": war.get("expires_at", 0), "marches": war.get("marches", []),
			"reinforcements": war.get("reinforcements", [])}
	result["places"] = places
	return result


static func last_battle_result(world: World) -> Dictionary:
	var saved: Variant = world.strategy_data.get("last_battle_result")
	return battle_result(saved) if saved is Dictionary else {}


static func battle_result(encounter: Dictionary) -> Dictionary:
	var site: String = encounter.get("site", "")
	var report: Variant = encounter.get("report", encounter)
	if (not report is Dictionary or not World.valid_number(report.get("duration_seconds"))
			or not World.EXPEDITIONS.has(site)):
		return {}
	var duration := ceili(float(report.get("duration_seconds", 0)))
	var at := int(encounter.get("at", encounter.get("finished_at", -1)))
	var state: Dictionary = encounter.get("state", {})
	if at < 0 and state.has("started_at"):
		at = int(state["started_at"]) + duration
	var result := {"site": site, "at": at, "duration": duration}
	var reward: Variant = encounter.get("reward")
	if reward is Dictionary:
		result["reward"] = reward.duplicate()
	return result


static func _load_checkpoint(folder: String, key: String) -> Dictionary:
	if key.is_empty():
		return {}
	var file := ConfigFile.new()
	if file.load(folder.path_join(VALLEY_FILE)) != OK:
		return {}
	var checkpoint: Variant = file.get_value(key, "checkpoint", {})
	if checkpoint is Dictionary and checkpoint.get("wall") is int and checkpoint.get("state") is Dictionary:
		if not checkpoint.has("version"):
			PopulationMigration.absence_state(checkpoint["state"])
			PopulationMigration.absence_report(checkpoint.get("report"))
		return checkpoint
	return {}


static func _saved_report(value: Variant) -> Dictionary:
	if (value is Dictionary and value.get("sections") is Array and value.get("recommendation") is Dictionary
			and World.valid_number(value.get("seconds")) and World.valid_number(value.get("simulated_seconds"))):
		return value
	return {}
