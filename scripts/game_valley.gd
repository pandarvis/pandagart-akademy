extends "res://scripts/valley_session.gd"

const BotChronicle = preload("res://scripts/bot_chronicle.gd")


func _advance_cities(at: int) -> Dictionary:
	var reports := BotChronicle.advance(territory_map, _war_worlds(), at)
	return {1: reports["1"], 2: reports["2"]}
