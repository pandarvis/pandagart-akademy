extends "res://tests/support/muted_scene_tree.gd"

const Clock = preload("res://scripts/game_clock.gd")
const Robot = preload("res://tools/playtest/robot.gd")
const Simulation = preload("res://tools/playtest/simulation.gd")
const Report = preload("res://tools/playtest/report.gd")
const Map = preload("res://scripts/territory_map.gd")
const OUTPUT := "res://build/playtest"
const RESULTS := "res://docs/playtest/resultats.md"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var days := 60
	var blocked_hours := 8.0
	var profile := ""
	var output := OUTPUT
	var options := {}
	var args := OS.get_cmdline_user_args()
	for arg: String in args:
		if arg.begins_with("--days="):
			days = arg.trim_prefix("--days=").to_int()
		elif arg.begins_with("--blocked-hours="):
			blocked_hours = arg.trim_prefix("--blocked-hours=").to_float()
		elif arg.begins_with("--profile="):
			profile = arg.trim_prefix("--profile=")
		elif arg.begins_with("--geography="):
			options["geography"] = arg.trim_prefix("--geography=")
		elif arg.begins_with("--seed=") and arg.trim_prefix("--seed=").is_valid_int():
			options["bot_seed"] = arg.trim_prefix("--seed=").to_int()
		elif arg.begins_with("--output="):
			output = OUTPUT.path_join(arg.trim_prefix("--output=").validate_filename())
		elif arg == "--tgn4":
			options["tgn4"] = true
		elif not arg.begins_with("--time-scale="):
			printerr("Option inconnue · ", arg)
			quit(2)
			return
	if days < 1 or days > 365 or not is_finite(blocked_hours) or blocked_hours <= 0.0 \
			or (not profile.is_empty() and not Robot.PROFILES.has(profile)) \
			or (options.has("geography") and not Map.known(options["geography"])):
		printerr("Indiquez 1–365 jours, un seuil positif et éventuellement un profil de ", Robot.PROFILES.keys())
		quit(2)
		return
	var factor := Clock.factor(args, str(Clock.MAX_FACTOR), OS.has_feature("ios"), OS.is_debug_build())
	var journals: Array[Dictionary] = []
	var clean := true
	for id: String in Robot.PROFILES if profile.is_empty() else [profile]:
		print("Playtest · ", Robot.PROFILES[id]["name"], " · J", days)
		var journal := Simulation.simulate(id, days, factor, output, blocked_hours, options)
		if journal.is_empty():
			printerr("Simulation ou écriture interrompue · ", id)
			quit(1)
			return
		journals.append(journal)
		clean = clean and journal["violations"].is_empty()
		for seat: String in journal["cities"]:
			var notes: Dictionary = journal["cities"][seat]
			print("  Cité ", seat, " · ", Report.progression(notes), " · ", Report.blockages(notes))
	if profile.is_empty():
		var historical := days == 60 and factor == 1000 and blocked_hours == 8.0 and output == OUTPUT and options.is_empty()
		var path := RESULTS if historical else output.path_join("resultats.md")
		if not Report.write_results(path, journals):
			quit(1)
			return
	quit(0 if clean else 1)
