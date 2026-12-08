extends RefCounted
## Projet facultatif, évalué et sauvegardé par le serveur avec les deux cités.

const World = preload("res://scripts/world.gd")
const Daily = preload("res://scripts/daily_goals.gd")
const KEY := "valley_project"
const RESET_KEY := "valley_project_after_reset"
const WEEK := 7 * Daily.DAY
const MONDAY := 4 * Daily.DAY # Le premier lundi après l’époque Unix.
const PopulationUnits = preload("res://scripts/population_units.gd")
const SUPPLY_MIN := Daily.CARAVAN_MIN_DELIVERY * PopulationUnits.COHORT
const TITLE := "Rétablir la route du Gué"
const REWARD := "Projet de la semaine accompli"


static func _week_start(at: int) -> int:
	return at - posmod(at - MONDAY, WEEK)


## Le registre est hébergé dans la cité 1. Reporter l’édition commune au démarrage du serveur
## permet de préserver les octets de l’autre cité pendant la remise à neuf hors ligne.
static func stage_seat_reset(atlas: Dictionary, keeper: Dictionary, seat: String) -> void:
	var saved: Variant = atlas.get(RESET_KEY, keeper.get("strategy", {}).get(KEY))
	if saved is Dictionary and saved.get("contributions") is Dictionary:
		var remaining: Dictionary = saved.duplicate(true)
		remaining["contributions"].erase(seat)
		atlas[RESET_KEY] = remaining


static func settle_seat_reset(atlas: Dictionary, keeper: World) -> void:
	var saved: Variant = atlas.get(RESET_KEY)
	if saved is Dictionary:
		keeper.strategy_data[KEY] = saved
	atlas.erase(RESET_KEY)


static func view(world: World, at: int) -> Dictionary:
	var start := _week_start(at)
	var saved: Variant = world.strategy_data.get(KEY, {})
	var contributions: Dictionary = {}
	if saved is Dictionary and saved.get("week") == start and saved.get("contributions") is Dictionary:
		contributions = saved["contributions"]
	return {"ends_at": start + WEEK, "contributions": contributions.duplicate(true)}


static func contribute(worlds: Dictionary, seat: int, at: int, text: String) -> Dictionary:
	var keeper: World = worlds[1]
	var contributions: Dictionary = view(keeper, at)["contributions"]
	if contributions.has(str(seat)):
		return {}
	contributions[str(seat)] = {"at": at, "text": text}
	keeper.strategy_data[KEY] = {"week": _week_start(at), "contributions": contributions}
	var mentions := {}
	if contributions.size() == 2:
		for player in [1, 2]:
			var world: World = worlds[player]
			var event := world.record("vallée", REWARD, TITLE, at)
			event["type"] = "valley_project"
			mentions[player] = event
	return mentions
