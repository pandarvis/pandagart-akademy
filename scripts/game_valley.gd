extends "res://scripts/valley_session.gd"

const Goals = preload("res://scripts/academy_goals.gd")
const GoalClock = preload("res://scripts/academy_goal_clock.gd")

var _visit_at := 0


func _advance_valley(now: int, starting := false) -> Dictionary:
	_visit_at = now
	return super._advance_valley(now, starting)


func _advance_cities(at: int) -> Dictionary:
	var reports := GoalClock.advance(territory_map, _war_worlds(), at, maxi(at, _visit_at))
	return {1: reports["1"], 2: reports["2"]}


func _exchange_order(seat: int, parameters: Array, id: String) -> Dictionary:
	var result := super._exchange_order(seat, parameters, id)
	if result["ok"]:
		Goals.note(_worlds[seat], "caravan", 1)
	return result
