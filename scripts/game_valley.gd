extends "res://scripts/valley_session.gd"

const Goals = preload("res://scripts/academy_goals.gd")
const GoalClock = preload("res://scripts/academy_goal_clock.gd")
const Daily = preload("res://scripts/daily_goals.gd")

var _visit_at := 0


func _advance_valley(now: int, starting := false) -> Dictionary:
	_visit_at = now
	return super._advance_valley(now, starting)


func _advance_cities(at: int) -> Dictionary:
	var worlds := _war_worlds()
	var zone := int(Time.get_time_zone_from_system()["bias"])
	var day := Daily.day_at(at, zone)
	var opened := mini(Goals.state(_worlds[1]).get("day", day), Goals.state(_worlds[2]).get("day", day))
	var oldest := Daily.day_at(maxi(at, _visit_at), zone) - Daily.REWARD_DAYS
	var first := maxi(maxi(opened + 1, oldest), Daily.day_at(_worlds[1].now, zone))
	if first >= day:
		return _advance_goal_day(worlds, at)

	var reports := {1: _empty_report(), 2: _empty_report()}
	var before := {1: _worlds[1].resources.duplicate(), 2: _worlds[2].resources.duplicate()}
	# Rattraper les jours encore réclamables dans l’ordre de leurs minuits.
	for date in range(first, day):
		var midnight := date * Daily.DAY - zone * 60
		_merge_reports(reports, _advance_goal_day(worlds, midnight))
	_merge_reports(reports, _advance_goal_day(worlds, at))
	for seat in [1, 2]:
		for good: String in _worlds[seat].resources:
			reports[seat]["gains"][good] = maxi(0, floori(_worlds[seat].resources[good] + 0.000001)
				- floori(before[seat][good] + 0.000001))
	return reports


func _advance_goal_day(worlds: Dictionary, at: int) -> Dictionary:
	var reports := GoalClock.advance(territory_map, worlds, at, at)
	return {1: reports["1"], 2: reports["2"]}


func _deliver_caravan(caravan: Dictionary, reports: Dictionary) -> void:
	var from: int = caravan["from_seat"]
	var to: int = caravan["to_seat"]
	var destination: String = caravan["destination"]
	var capital := destination == _capital(to)
	var stock: Dictionary = _worlds[to].resources if capital else territory_map["cities"][destination]
	var goods: Array = caravan["cargo"].keys() if capital else ["food"]
	var before := {}
	for good: String in goods:
		before[good] = float(stock[good])
	super._deliver_caravan(caravan, reports)
	var accepted := 0.0
	for good: String in goods:
		accepted += float(stock[good]) - before[good]
	var day := Daily.day_at(int(caravan["due_at"]), int(Time.get_time_zone_from_system()["bias"]))
	if accepted + 0.000001 >= Daily.CARAVAN_MIN_DELIVERY and Goals.state(_worlds[from]).get("day") == day:
		Goals.note(_worlds[from], "caravan", 1)
