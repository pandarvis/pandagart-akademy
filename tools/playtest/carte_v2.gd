extends "res://tests/support/muted_scene_tree.gd"
## Carte v2 · lot 6 — protocole J1 → J45 sur les deux géographies.
##
##   Godot --headless --audio-driver Dummy --path . --script res://tools/playtest/carte_v2.gd
##     [-- --only=vallee-2:miroir] [--report] [--days=45]
##
## Sans option : les huit simulations (deux géographies × miroir, absent-1, absent-2, solo),
## puis le rapport docs/playtest/carte-v2.md. --only lance une seule simulation (pour
## répartir le travail entre plusieurs processus) ; --report relit les journaux écrits.

const Clock = preload("res://scripts/game_clock.gd")
const Map = preload("res://scripts/territory_map.gd")
const Simulation = preload("res://tools/playtest/simulation.gd")
const Audit = preload("res://tools/playtest/geography_audit.gd")
const CampaignReport = preload("res://tools/playtest/campaign_report.gd")
const OUTPUT := "res://build/playtest/carte-v2"
const RESULTS := "res://docs/playtest/carte-v2.md"
const DAY := 86_400


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var days := 45
	var only := ""
	var report_only := false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--days="):
			days = arg.trim_prefix("--days=").to_int()
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg == "--report":
			report_only = true
		else:
			printerr("Option inconnue · ", arg)
			quit(2)
			return
	if days < 1 or days > 120:
		printerr("Indiquez 1 à 120 jours.")
		quit(2)
		return
	var clean := true
	if not report_only:
		for run: Dictionary in CampaignReport.runs(days):
			var key := "%s:%s" % [run["geography"], run["scenario"]]
			if not only.is_empty() and key != only:
				continue
			print("Carte v2 · ", key, " · J", days)
			var started := Time.get_ticks_msec()
			var journal := Simulation.simulate(run["profile"], days, Clock.MAX_FACTOR,
				OUTPUT.path_join(run["geography"]), 8.0, run["options"])
			if journal.is_empty():
				printerr("Simulation interrompue · ", key)
				quit(1)
				return
			clean = clean and journal["violations"].is_empty()
			print("  %d s réelles · %d écart(s) de règles" % [(Time.get_ticks_msec() - started) / 1000,
				journal["violations"].size()])
	if not only.is_empty():
		quit(0 if clean else 1)
		return
	var audits := {}
	for geography: String in Map.GEOGRAPHIES:
		audits[geography] = Audit.audit(geography)
	var journals := CampaignReport.load_journals(OUTPUT, days)
	if not CampaignReport.write(RESULTS, audits, journals, days):
		quit(1)
		return
	print("Rapport · ", RESULTS)
	quit(0 if clean else 1)
