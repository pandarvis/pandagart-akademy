extends "res://tests/support/muted_scene_tree.gd"
## Carte v2 · lot 6 — protocole J1 → J45 sur les géographies, puis rapports comparés.
##
##   Godot --headless --audio-driver Dummy --path . --script res://tools/playtest/carte_v2.gd
##     [-- --only=vallee-3:miroir] [--report] [--pair=vallee-2:vallee-3] [--days=45]
##
## Sans option : les douze simulations (trois géographies × miroir, absent-1, absent-2, solo),
## puis les deux rapports : docs/playtest/carte-v2.md (historique → vallée v2) et
## docs/playtest/geographie-v3.md (vallée v2 → vallée v3). --only lance une seule
## simulation (pour répartir le travail entre plusieurs processus) ; --report relit les
## journaux écrits ; --pair n’écrit que le rapport de cette paire.

const Clock = preload("res://scripts/game_clock.gd")
const Map = preload("res://scripts/territory_map.gd")
const Simulation = preload("res://tools/playtest/simulation.gd")
const Audit = preload("res://tools/playtest/geography_audit.gd")
const CampaignReport = preload("res://tools/playtest/campaign_report.gd")
const OUTPUT := "res://build/playtest/carte-v2"
## Rapport → [ancienne géographie, nouvelle].
const REPORTS := {
	"res://docs/playtest/carte-v2.md": ["historique", "vallee-2"],
	"res://docs/playtest/geographie-v3.md": ["vallee-2", "vallee-3"],
}
const DAY := 86_400


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var days := 45
	var only := ""
	var pair := ""
	var report_only := false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--days="):
			days = arg.trim_prefix("--days=").to_int()
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg.begins_with("--pair="):
			pair = arg.trim_prefix("--pair=")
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
	var reports := {}
	for path: String in REPORTS:
		if pair.is_empty() or ":".join(REPORTS[path]) == pair:
			reports[path] = REPORTS[path]
	if reports.is_empty():
		printerr("Paire inconnue · ", pair)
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
	for path: String in reports:
		if not CampaignReport.write(path, audits, journals, days, reports[path]):
			quit(1)
			return
		print("Rapport · ", path)
	quit(0 if clean else 1)
