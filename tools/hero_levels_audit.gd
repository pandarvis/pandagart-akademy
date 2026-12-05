extends "res://tests/support/muted_scene_tree.gd"
## Apport des héros par niveau : plus grand effectif de la même troupe, sans héros, que N combattants
## menés battent en attaquant et en défendant (moteur de combat, hors terrain et équipement).
## Mesures recopiées dans docs/equilibrage.md (section Héros).
##
## Godot --headless --audio-driver Dummy --path . --script res://tools/hero_levels_audit.gd [-- --levels=1,5,20 --count=20]

const Battle = preload("res://scripts/battle_engine.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Gallery = preload("res://scripts/hero_gallery.gd")
const Progress = preload("res://scripts/hero_progress.gd")


func _initialize() -> void:
	var levels := [1, 5, 10, 15, 20]
	var counts := [20, 80]
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--levels="):
			levels = Array(arg.trim_prefix("--levels=").split(",")).map(func(v: String) -> int: return v.to_int())
		elif arg.begins_with("--count="):
			counts = [arg.trim_prefix("--count=").to_int()]
	var header := "| Héros | Troupe | Effectif |"
	for level: int in levels:
		header += " N%d |" % level
	print(header)
	var lowest := {}
	var highest := {}
	for id: String in Strategy.HEROES:
		var troops := ["garde"]
		var favorite := Gallery.favorite_unit(id)
		if favorite != "garde":
			troops.append(favorite)
		for unit: String in troops:
			for count: int in counts:
				var line := "| %s | %s | %d |" % [id, unit, count]
				for level: int in levels:
					var attack := beaten(id, unit, count, level, "attacker")
					var defense := beaten(id, unit, count, level, "defender")
					var worth := maxi(attack, defense)
					var share := 100.0 * (worth - count) / count
					line += " %+.0f / %+.0f %% |" % [100.0 * (attack - count) / count, 100.0 * (defense - count) / count]
					lowest[level] = minf(lowest.get(level, 999.0), share)
					highest[level] = maxf(highest.get(level, -999.0), share)
				print(line)
	for level: int in levels:
		print("Niveau %d · passives ×%.2f (prédilection ×%.2f) · active ×%.2f · apport de %+.0f %% à %+.0f %%" % [
			level, Progress.passive_factor(level), Progress.passive_factor(level, true), Progress.active_factor(level),
			lowest[level], highest[level]])
	quit(0)


## Plus grand effectif adverse battu par count combattants menés au niveau donné.
static func beaten(id: String, unit: String, count: int, level: int, role: String) -> int:
	var opponents := count
	while opponents <= 3 * count and wins(id, unit, count, opponents + 1, level, role):
		opponents += 1
	return opponents


static func wins(id: String, unit: String, count: int, opponents: int, level: int, role: String) -> bool:
	var led := {"units": {unit: count}, "context": {"hero": id, "hero_level": level}}
	var plain := {"units": {unit: opponents}}
	var state: Dictionary = Battle.begin(led, plain) if role == "attacker" else Battle.begin(plain, led)
	Battle.advance(state, 24 * 3600)
	return state["winner"] == role
