extends "res://tests/support/muted_scene_tree.gd"
## Cités du jeu (bots) — relevés J1 → J45 dans la vallée v3 : rang, population, terres, marché,
## routes, trésor, garnison et raids, à côté du rythme des sièges (Académie, population, terres).
##
##   Godot --headless --audio-driver Dummy --path . --script res://tools/playtest/bots.gd
##     [-- --only=miroir] [--report] [--days=45]
##
## Sans option : les trois parties (miroir, absent-1, solo), puis le rapport docs/playtest/bots.md.
## --only lance une seule partie (pour répartir le travail entre plusieurs processus) ; --report relit
## les journaux écrits. Les réglages sont dans scripts/bot_cities.gd ; le tableau avant/après est
## recopié dans docs/equilibrage.md (section Cités du jeu).

const Clock = preload("res://scripts/game_clock.gd")
const Map = preload("res://scripts/territory_map.gd")
const Simulation = preload("res://tools/playtest/simulation.gd")
const OUTPUT := "res://build/playtest/bots"
const REPORT := "res://docs/playtest/bots.md"
const DAY := 86_400
const CHECKPOINTS := [1, 7, 14, 30, 45]
## Partie → [profil, description].
const SCENARIOS := {
	"miroir": ["couple", "Les deux sièges jouent (profil Couple)."],
	"absent-1": ["couple", "Siège 1 absent de J7 à J30 : un seul siège avance pendant 23 jours."],
	"solo": ["prudent", "Solo Prudent : un seul siège, joueur plus lent."],
}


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
	if days < 1 or days > 120 or (not only.is_empty() and not SCENARIOS.has(only)):
		printerr("Indiquez 1 à 120 jours et une partie connue (%s)." % ", ".join(SCENARIOS.keys()))
		quit(2)
		return
	var checkpoints := CHECKPOINTS.filter(func(day: int) -> bool: return day <= days)
	if not days in checkpoints:
		checkpoints.append(days)
	var clean := true
	if not report_only:
		for scenario: String in SCENARIOS:
			if not only.is_empty() and scenario != only:
				continue
			var options := {"geography": Map.VALLEY_V3, "checkpoints": checkpoints, "label": scenario}
			if scenario == "absent-1":
				@warning_ignore("integer_division")
				options["absences"] = {"1": [mini(7, days / 3) * DAY, mini(30, days * 2 / 3) * DAY]}
			print("Bots · vallée v3 · ", scenario, " · J", days)
			var started := Time.get_ticks_msec()
			var journal := Simulation.simulate(SCENARIOS[scenario][0], days, Clock.MAX_FACTOR, OUTPUT, 8.0, options)
			if journal.is_empty():
				printerr("Simulation interrompue · ", scenario)
				quit(1)
				return
			clean = clean and journal["violations"].is_empty()
			print("  %d s réelles · %d écart(s) de règles" % [(Time.get_ticks_msec() - started) / 1000,
				journal["violations"].size()])
	if not only.is_empty():
		quit(0 if clean else 1)
		return
	var text := _report(days)
	var file := FileAccess.open(REPORT, FileAccess.WRITE)
	if file == null:
		printerr("Rapport impossible à écrire · ", REPORT)
		quit(1)
		return
	file.store_string(text)
	file.close()
	print(text)
	quit(0 if clean else 1)


func _report(days: int) -> String:
	var lines := ["# Cités du jeu — rythme, commerce et raids (vallée v3, J1 → J%d)" % days, "",
		"Généré par `tools/playtest/bots.gd` (×%d, robots du protocole carte v2). Réglages : `scripts/bot_cities.gd`." % Clock.MAX_FACTOR,
		"Cellule des cités : terres hors capitale · rang · population · marché (routes, dont vers un joueur) · trésor · garnison · distance à la case de joueur la plus proche.", ""]
	for scenario: String in SCENARIOS:
		var path := OUTPUT.path_join(scenario).path_join("journal.json")
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		lines.append("## %s" % scenario)
		lines.append("")
		lines.append(SCENARIOS[scenario][1])
		lines.append("")
		if not data is Dictionary or not data.has("campaign"):
			lines.append("Aucun journal : lancer `--only=%s`." % scenario)
			lines.append("")
			continue
		var marks: Dictionary = data["campaign"]["checkpoints"]
		var columns: Array = marks.keys()
		columns.sort_custom(func(a: String, b: String) -> bool: return int(a) < int(b))
		var header := "| | " + " | ".join(columns.map(func(day: String) -> String: return "J" + day)) + " |"
		lines.append(header)
		lines.append("|---|" + "---:|".repeat(columns.size()))
		var seats: Array = marks[columns[0]]["seats"].keys()
		seats.sort()
		for seat: String in seats:
			var cells := columns.map(func(day: String) -> String:
				var row: Dictionary = marks[day]["seats"][seat]
				return "Acad. %d · %d hab. · %d terres" % [int(row["academie"]), int(row["population"]), int(row["lands"])])
			lines.append("| Siège %s | %s |" % [seat, " | ".join(cells)])
		var names: Array = marks[columns[0]]["bots"].keys()
		names.sort()
		for name: String in names:
			var faction: String = marks[columns[0]]["bots"][name].get("faction", "")
			var cells := columns.map(func(day: String) -> String:
				var row: Dictionary = marks[day]["bots"][name]
				return "%d · R%d · %d hab. · M%d (%d, %d) · %d écus · %d · %d pas" % [int(row["lands"]), int(row.get("rank", 0)),
					int(row["population"]), int(row.get("market", 0)), int(row.get("routes", 0)), int(row.get("routes_to_players", 0)),
					int(row.get("treasury", 0)), int(row.get("garrison", 0)), int(row.get("nearest_seat", -1))])
			lines.append("| %s (%s) | %s |" % [name, faction, " | ".join(cells)])
		lines.append("")
		var raids: Array = data["campaign"].get("raids", [])
		lines.append("Raids : " + ("aucun." if raids.is_empty() else ", ".join(raids.map(func(raid: Dictionary) -> String:
			return "%s → siège %s (J%.1f)" % [raid["bot"], raid["seat"], float(raid["day"])]))))
		lines.append("")
	return "\n".join(lines)
