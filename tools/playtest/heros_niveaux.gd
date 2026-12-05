extends "res://tests/support/muted_scene_tree.gd"
## Rythme des niveaux de héros (règles du 2026-12-05) : jour où le premier héros de la cité atteint
## chaque niveau dans les parties simulées (joueur actif = profil Guerrier), puis par l’étude seule.
## Les résultats sont recopiés dans docs/equilibrage.md (section Héros : niveaux et rangs).
##
## Godot --headless --audio-driver Dummy --path . --script res://tools/playtest/heros_niveaux.gd
##     [-- --days=60 --profiles=guerrier,prudent]

const Simulation = preload("res://tools/playtest/simulation.gd")
const Robot = preload("res://tools/playtest/robot.gd")
const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Progress = preload("res://scripts/hero_progress.gd")
const DAY := 86_400
const OUTPUT := "res://build/playtest"
const LEVELS := [2, 5, 10, 15, 20]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var days := 60
	var profiles := ["guerrier"]
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--days="):
			days = arg.trim_prefix("--days=").to_int()
		elif arg.begins_with("--profiles="):
			profiles = Array(arg.trim_prefix("--profiles=").split(",", false))
	print("| Parcours | Combats | XP à J7 | XP à J14 | XP à J21 | XP à J45 | XP à J%d | %s |" % [days,
		" | ".join(LEVELS.map(func(level: int) -> String: return "Niveau %d" % level))])
	for profile: String in profiles:
		var journal := Simulation.simulate(profile, days, 1000, OUTPUT, 8.0, {"label": "heros-" + profile})
		if journal.is_empty():
			printerr("Simulation interrompue · ", profile)
			quit(1)
			return
		for seat: String in journal["cities"]:
			var notes: Dictionary = journal["cities"][seat]
			var xp := []
			for day: int in [7, 14, 21, 45, days]:
				xp.append(str(_best_xp(notes, day)))
			print("| %s (cité %s) | %d | %s | %s |" % [Robot.PROFILES[profile]["name"], seat, notes["combats"].size(),
				" | ".join(xp), " | ".join(LEVELS.map(func(level: int) -> String: return _day(notes, level)))])
	print("| Étude seule | 0 | %s |" % _study_row(days))
	quit(0)


## XP du héros le plus avancé au relevé quotidien le plus proche du jour donné.
static func _best_xp(notes: Dictionary, day: int) -> int:
	var best := 0
	for sample: Dictionary in notes["samples"]:
		if float(sample["day"]) <= day + 0.01:
			best = 0
			for xp: int in sample.get("heroes", {}).values():
				best = maxi(best, xp)
	return best


static func _day(notes: Dictionary, level: int) -> String:
	var milestone: Dictionary = notes["milestones"].get("hero_level_%d" % level, {})
	return "—" if milestone.is_empty() else "J%.1f" % milestone["day"]


## Un héros formé mis à l’étude dès le premier jour, sans aucune bataille : la cité avance jour par jour
## avec les règles du jeu (CityActions.advance), et la chronique donne la date de chaque niveau.
static func _study_row(days: int) -> String:
	var start := Simulation.START
	var city := World.new(start)
	Strategy.ensure(city)
	city.strategy_data["heroes"]["runes"] = true
	city.strategy_data["heroes"]["flamme"] = true
	city.strategy_data["selected_hero"] = "flamme"
	Strategy.ensure(city)
	var result := Strategy.start_study(city, "runes")
	if not result["ok"]:
		return "étude impossible · " + result["message"]
	var reached := {}
	var xp := {}
	var horizon := maxi(days, 240)
	# Relevé toutes les trois heures : la date d’un niveau est connue à trois heures près.
	for step in range(1, horizon * 8 + 1):
		Actions.advance(city, start + step * DAY / 8)
		var level := Strategy.hero_level(city, "runes")
		for target: int in LEVELS:
			if level >= target and not reached.has(target):
				reached[target] = step / 8.0
		if step % 8 == 0 and int(step / 8.0) in [7, 14, 21, 45, days]:
			xp[step / 8] = Strategy.hero_xp(city, "runes")
		if reached.has(LEVELS.back()):
			break
	var cells := []
	for day: int in [7, 14, 21, 45, days]:
		cells.append(str(xp.get(day, 0)))
	for level: int in LEVELS:
		cells.append("J%.1f" % reached[level] if reached.has(level) else "> J%d" % horizon)
	return " | ".join(cells)
