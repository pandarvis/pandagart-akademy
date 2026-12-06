extends RefCounted
## Carte v2 · lot 6 — rapport comparé de deux géographies (docs/playtest/carte-v2.md, geographie-v3.md).

const Map = preload("res://scripts/territory_map.gd")
const Report = preload("res://tools/playtest/report.gd")
const DAY := 86_400
const CHECKPOINTS := [1, 7, 14, 30, 45]
const GOODS := ["vivres", "bois", "herbes", "pierre", "ecus", "cristaux", "fer",
	"ambre_de_lisiere", "givre_de_scories", "foudre_de_veine"]
const SHORT := {"vivres": "Vivres", "bois": "Bois", "herbes": "Herbes", "pierre": "Pierre", "ecus": "Écus",
	"cristaux": "Cristaux", "fer": "Fer", "ambre_de_lisiere": "Ambre", "givre_de_scories": "Givre",
	"foudre_de_veine": "Foudre"}
const NAMES := {"historique": "Historique", "vallee-2": "Vallée v2", "vallee-3": "Vallée v3"}
## Paire comparée par le rapport en cours : [ancienne géographie, nouvelle].
static var _old := "historique"
static var _new := "vallee-2"
const COUPLE := ["miroir", "absent-1", "absent-2"]
const SCENARIOS := {
	"miroir": "Les deux sièges jouent (profil Couple, visites à 0/4/10/14 h et 1/6/11/15 h).",
	"absent-1": "Siège 1 absent de J7 à J30, serveur relancé depuis sa sauvegarde au retour.",
	"absent-2": "Siège 2 absent de J7 à J30, serveur relancé depuis sa sauvegarde au retour.",
	"solo": "Solo Prudent : un seul siège, les sites du second bassin restent libres.",
}
const FIRSTS := ["rattachement", "ferme", "scierie", "carriere", "pillards", "pillards_partis", "bourg",
	"caravane", "filon", "filon_exploite", "filon_ambre_de_lisiere", "filon_givre_de_scories",
	"filon_foudre_de_veine", "production_fer", "production_ambre_de_lisiere",
	"production_givre_de_scories", "production_foudre_de_veine"]
const FIRST_LABELS := {"rattachement": "Premier rattachement", "ferme": "Première ferme construite",
	"scierie": "Première scierie", "carriere": "Première carrière", "pillards": "Pillards au camp",
	"pillards_partis": "Pillards chassés", "bourg": "Premier bourg", "caravane": "Première caravane vers l’autre cité",
	"filon": "Premier filon tenu", "filon_exploite": "Premier filon exploité",
	"filon_ambre_de_lisiere": "Ambre exploité", "filon_givre_de_scories": "Givre exploité",
	"filon_foudre_de_veine": "Foudre exploitée", "production_fer": "Production de fer",
	"production_ambre_de_lisiere": "Production d’ambre", "production_givre_de_scories": "Production de givre",
	"production_foudre_de_veine": "Production de foudre"}


static func runs(days: int) -> Array[Dictionary]:
	var checkpoints := []
	for day: int in CHECKPOINTS:
		if day <= days:
			checkpoints.append(day)
	if not days in checkpoints:
		checkpoints.append(days)
	@warning_ignore("integer_division")
	var away := [mini(7, days / 3) * DAY, mini(30, days * 2 / 3) * DAY]
	var result: Array[Dictionary] = []
	for geography: String in Map.GEOGRAPHIES:
		for scenario: String in SCENARIOS:
			var options := {"geography": geography, "checkpoints": checkpoints, "label": scenario}
			if scenario.begins_with("absent-"):
				options["absences"] = {scenario.trim_prefix("absent-"): away}
				options["reload_at"] = away[1]
			result.append({"geography": geography, "scenario": scenario,
				"profile": "prudent" if scenario == "solo" else "couple", "options": options})
	return result


static func load_journals(output: String, days: int) -> Dictionary:
	var result := {}
	for run: Dictionary in runs(days):
		var path := output.path_join(run["geography"]).path_join(run["scenario"]).path_join("journal.json")
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if not data is Dictionary or not data.has("campaign") or int(data.get("days", 0)) != days:
			continue
		for seat: String in data["cities"]:
			for action: Dictionary in data["cities"][seat]["actions"]:
				if action["command"] == "caravane" and action["ok"]:
					data["campaign"]["firsts"][seat]["caravane"] = float(action["seconds"]) / DAY
					break
		if not result.has(run["geography"]):
			result[run["geography"]] = {}
		result[run["geography"]][run["scenario"]] = data
	return result


## Écrit le rapport comparé de deux géographies : [ancienne, nouvelle].
## Historique contre vallée v2 : docs/playtest/carte-v2.md ; vallée v2 contre vallée v3 :
## docs/playtest/geographie-v3.md.
static func write(path: String, audits: Dictionary, journals: Dictionary, days: int,
		pair := ["historique", "vallee-2"]) -> bool:
	_old = pair[0]
	_new = pair[1]
	var text := _v3_header() if _new == "vallee-3" else _v2_header()
	text += _paths(audits)
	text += _bots_alone(audits)
	text += _protocol(journals, days)
	text += _alerts(journals, days)
	return DirAccess.make_dir_recursive_absolute(path.get_base_dir()) == OK and Report.write(path, text)


static func _v2_header() -> String:
	var text := "# Carte v2 — équilibre comparé des deux géographies\n\n"
	text += "Fichier produit par `tools/playtest/carte_v2.gd` (lot 6 de la carte v2). Les mesures lisent les règles actuelles sans en changer aucune. Les propositions chiffrées et les arbitrages attendus sont dans [Équilibrage · Carte v2](../equilibrage.md#carte-v2--écarts-entre-les-deux-géographies).\n\n"
	text += "**Appliqué : écart n° 1, option A** (Kévin, 2026-12-05). Le profil `vallee-2` donne à Lunargent une forêt `-9:-3` et une colline `-7:-4` au premier anneau et une montagne à fer `-8:-5` au deuxième, toutes de qualité 2 (`V2_TERRAIN`, `scripts/territory_map.gd`). Tous les relevés de la vallée v2 ci-dessous les incluent ; la géographie historique ne change pas.\n\n"
	text += "**Appliqué : écart n° 6, option B** (Kévin, 2026-12-05). Dans le profil `vallee-2`, les huit filons d’ambre passent en qualité 1 (0,04 /h par poste au lieu de 0,08, un poste de base au lieu de deux) ; givre et foudre restent en qualité 2 (`V2_ESSENCE_GRADE`, `scripts/territory_map.gd`). Tous les relevés de la vallée v2 ci-dessous l’incluent. Son effet sur le titre de Maître et la proposition suivante sont dans [Équilibrage · écart n° 6](../equilibrage.md#carte-v2--écarts-entre-les-deux-géographies).\n\n"
	return text


static func _v3_header() -> String:
	var text := "# Vallée v3 — vraie géographie comparée à la vallée v2\n\n"
	text += "Fichier produit par `tools/playtest/carte_v2.gd` : mêmes robots, mêmes scénarios et mêmes règles sur la vallée v2 (celle des parties créées jusqu’ici) et la vallée v3 (« vraie géographie », Kévin 2026-12-06 : régions naturelles et île plus grande). Aucun coefficient ne change entre les deux colonnes : seuls le terrain, la qualité des cases et la place des sites diffèrent. La lecture des écarts est dans [Équilibrage · Vallée v3](../equilibrage.md#vallée-v3--vraie-géographie).\n\n"
	text += "**Repris de la vallée v2.** Sièges, fermes et royaumes aux mêmes cases (Lunargent à 11 cases de Pandagart, chaque rivale à 22–35 cases des deux sièges) ; option 1A (forêt et colline au premier anneau, fer au deuxième, pour les deux sièges) ; option 6B (ambre en qualité 1, givre et foudre en qualité 2) ; rôles et pas des sites du plan 14 (repaire 3, ambre 5, foudre 6, givre 7), exacts pour les deux sièges.\n\n"
	text += "**Nouveau.** Terrain et qualité lus dans la carte figée `scripts/territory_v3_relief.gd` (générateur `tools/geography/valley_v3_generator.gd`) ; berceau et sites des deux sièges en symétrie centrale, chacun dans son arrière-pays ; sites des royaumes recalculés sur le nouveau terrain.\n\n"
	return text


# --- 1. Chemins et efforts ---------------------------------------------------

static func _paths(audits: Dictionary) -> String:
	var old: Dictionary = audits[_old]
	var new: Dictionary = audits[_new]
	var text := "## 1. Chemins, délais et efforts sur la carte neuve\n\nCarte neuve à deux sièges, sans défense ni possession hors capitale et ferme. Marches : coûts d’entrée de `war_march.gd` (1 h en plaine à 3 h en montagne, eau infranchissable, cités du jeu traversées seulement à l’arrivée). « Avec fortin » quadruple l’entrée de la cible et de ses six voisines. Rattachement : `claim_effort` et pression d’une capitale à l’Académie II avec la population de départ.\n\n"
	text += "| Mesure | Siège | %s | %s | Écart |\n|---|---|---|---|---|\n" % [NAMES[_old], NAMES[_new]]
	for seat: String in ["1", "2"]:
		var a: Dictionary = old["seats"][seat]
		var b: Dictionary = new["seats"][seat]
		var who := "%s · %s" % [seat, b["name"]]
		text += "| Capitale | %s | `%s` | `%s` | — |\n" % [who, a["capital"], b["capital"]]
		text += _row("Caravane vers l’autre cité, aller", who, a["caravan"]["outbound_seconds"], b["caravan"]["outbound_seconds"], " s")
		text += "| Retour du transporteur | %s | immédiat | immédiat | le surplus refusé rentre sans délai, l’envoi suivant n’attend pas |\n" % who
		text += _row("Premier anneau · effort médian", who, a["claims"]["effort"]["median"], b["claims"]["effort"]["median"], "")
		text += _row("Premier anneau · durée médiane", who, a["claims"]["seconds"]["median"], b["claims"]["seconds"]["median"], " s")
		text += "| Pillards des premières minutes | %s | %s | %s | effort %d → %d |\n" % [who, _place(a["pillagers"]),
			_place(b["pillagers"]), a["pillagers"].get("effort", 0), b["pillagers"].get("effort", 0)]
		for kind: String in ["repaire", "ambre_de_lisiere", "foudre_de_veine", "givre_de_scories"]:
			var x: Dictionary = a["basin"][kind]
			var y: Dictionary = b["basin"][kind]
			var label: String = "Repaire" if kind == "repaire" else SHORT[kind]
			text += "| %s le plus proche · pas / marche / effort | %s | %d pas · %s · %d%s | %d pas · %s · %d%s | %+d pas |\n" % [
				label, who, x["steps"], _hours(x["march_hours"]), x["effort"], "" if x["closest_capital"] else " · partagé",
				y["steps"], _hours(y["march_hours"]), y["effort"], "" if y["closest_capital"] else " · partagé",
				int(y["steps"]) - int(x["steps"])]
		for good: String in ["vivres", "bois", "pierre", "fer", "cristaux", "herbes"]:
			var x: Dictionary = a["ordinary"].get(good, {})
			var y: Dictionary = b["ordinary"].get(good, {})
			text += "| %s ordinaire · pas du plus proche / gisements à ≤ 3 pas | %s | %s | %s | %s |\n" % [SHORT[good], who,
				_deposit(x), _deposit(y), "—" if x.is_empty() or y.is_empty() else "%+d pas" % (int(y["steps"]) - int(x["steps"]))]
		var m1: Dictionary = a["march_to_other"]
		var m2: Dictionary = b["march_to_other"]
		text += "| Marche vers l’autre capitale | %s | %d pas · %s (fortin %s) | %d pas · %s (fortin %s) | %s |\n" % [who,
			m1["steps"], _hours(m1["hours"]), _hours(m1["fortified_hours"]), m2["steps"], _hours(m2["hours"]),
			_hours(m2["fortified_hours"]), _ratio(m1["hours"], m2["hours"])]
		var near_a := _nearest_bot(a["marches_to_bots"])
		var near_b := _nearest_bot(b["marches_to_bots"])
		text += "| Cité du jeu la plus proche par marche | %s | %s · %d pas · %s | %s · %d pas · %s | %s |\n" % [who,
			near_a["name"], near_a["steps"], _hours(near_a["hours"]), near_b["name"], near_b["steps"],
			_hours(near_b["hours"]), _ratio(near_a["hours"], near_b["hours"])]
		text += "| Influence de départ | %s | %d / %d | %d / %d | — |\n" % [who, a["influence"]["used"],
			a["influence"]["capacity"], b["influence"]["used"], b["influence"]["capacity"]]
	text += "\n### Marches vers les six cités du jeu\n\n| Depuis | Cité | %s | %s |\n|---|---|---|---|\n" % [NAMES[_old], NAMES[_new]]
	for seat: String in ["1", "2"]:
		for bot: String in new["seats"][seat]["marches_to_bots"]:
			var x: Dictionary = old["seats"][seat]["marches_to_bots"].get(bot, {})
			var y: Dictionary = new["seats"][seat]["marches_to_bots"][bot]
			text += "| %s | %s | %s | %s |\n" % [new["seats"][seat]["name"], bot, _march(x), _march(y)]
	return text + "\n"


# --- 2. Cités du jeu seules ---------------------------------------------------

static func _bots_alone(audits: Dictionary) -> String:
	var text := "## 2. Cités du jeu sans joueur actif\n\nExpansion quotidienne de `bot_cities.gd` sur la carte neuve, sièges limités à leur capitale et leur ferme, à l’Académie V (rythme des cités du jeu). Cellule : terres hors capitale / essences tenues.\n\n"
	text += "| Cité | Géographie | J1 | J7 | J14 | J30 | J45 | Premier contact avec un siège |\n|---|---|---:|---:|---:|---:|---:|---|\n"
	var names: Array = audits[_new]["bots"]["checkpoints"].values().back().keys()
	names.sort()
	for name: String in names:
		for geography: String in [_old, _new]:
			var bots: Dictionary = audits[geography]["bots"]
			var cells := PackedStringArray()
			for day: int in CHECKPOINTS:
				var row: Dictionary = bots["checkpoints"].get(day, {}).get(name, {})
				cells.append("%d / %d" % [row.get("lands", 0), row.get("essences", 0)])
			var contact: Dictionary = bots["first_contact"].get(name, {})
			text += "| %s | %s | %s | %s |\n" % [name, NAMES[geography], " | ".join(cells),
				"aucun à J45" if contact.is_empty() else "J%d · siège %s" % [contact["day"], contact["seat"]]]
	return text + "\n"


# --- 3. Protocole J1 → J45 ------------------------------------------------------

static func _protocol(journals: Dictionary, days: int) -> String:
	var text := "## 3. Protocole J1 → J%d\n\nMêmes robots, mêmes heures et même pas de simulation (×1000, sonde toutes les 15 min) sur les deux géographies. Scénarios :\n\n" % days
	for scenario: String in SCENARIOS:
		text += "- **%s** — %s\n" % [scenario, SCENARIOS[scenario]]
	var missing := []
	for geography: String in [_old, _new]:
		for scenario: String in SCENARIOS:
			if not journals.get(geography, {}).has(scenario):
				missing.append("%s/%s" % [geography, scenario])
	if not missing.is_empty():
		text += "\nJournaux absents : %s.\n" % ", ".join(missing)
	text += "\n### Bilan J30 — médiane [min–max] des trois parties à deux\n\nStocks à la capitale puis production horaire (gisements compris), par siège et par matière. Un tiret signale une matière jamais produite dans aucune des trois parties.\n\n"
	for measure: String in ["stocks", "production"]:
		text += "| %s | Siège | %s | %s | Écart des médianes |\n|---|---|---|---|---:|\n" % [
			"Stock J30" if measure == "stocks" else "Production J30 /h", NAMES[_old], NAMES[_new]]
		for good: String in GOODS:
			for seat: String in ["1", "2"]:
				var a := _values(journals, _old, seat, 30, measure, good)
				var b := _values(journals, _new, seat, 30, measure, good)
				text += "| %s | %s | %s | %s | %s |\n" % [SHORT[good], seat, _spread(a), _spread(b), _delta(a, b)]
		text += "\n"
	text += "### Terres, influence et filons à J30\n\n| Mesure | Siège | %s | %s |\n|---|---|---|---|\n" % [NAMES[_old], NAMES[_new]]
	for key: String in ["academie", "population", "lands", "capacity", "unstable", "bourgs", "deposit_workers"]:
		for seat: String in ["1", "2"]:
			text += "| %s | %s | %s | %s |\n" % [_seat_label(key), seat,
				_spread(_values(journals, _old, seat, 30, key, "")),
				_spread(_values(journals, _new, seat, 30, key, ""))]
	text += "\n### Progression par scénario\n\n| Géographie | Scénario | Siège | Recherches J30 / J%d | Académie 5 | Titre de Maître | Forge | Caravanes envoyées |\n|---|---|---|---|---:|---:|---:|---:|\n" % days
	for geography: String in [_old, _new]:
		for scenario: String in SCENARIOS:
			var journal: Dictionary = journals.get(geography, {}).get(scenario, {})
			for seat: String in journal.get("cities", {}):
				var notes: Dictionary = journal["cities"][seat]
				var at30 := {}
				for sample: Dictionary in notes["samples"]:
					if roundi(float(sample["day"])) == 30:
						at30 = sample
				var milestones: Dictionary = notes["milestones"]
				text += "| %s | %s | %s | %d / %d | %s | %s | %d | %d |\n" % [NAMES[geography], scenario, seat,
					at30.get("research", []).size(), notes["samples"].back()["research"].size(),
					_day(milestones.get("academie_5", {})), _day(milestones.get("title_2", {})),
					int(notes["successes"].get("forge", 0)), int(notes["successes"].get("caravane", 0))]
	text += "\n### Premières dates (jour simulé, médiane des trois parties à deux)\n\n| Étape | Siège | %s | %s | Écart |\n|---|---|---|---|---:|\n" % [NAMES[_old], NAMES[_new]]
	for key: String in FIRSTS:
		for seat: String in ["1", "2"]:
			var a := _firsts(journals, _old, seat, key)
			var b := _firsts(journals, _new, seat, key)
			text += "| %s | %s | %s | %s | %s |\n" % [FIRST_LABELS[key], seat, _dates(a), _dates(b), _date_delta(a, b)]
	text += "\n### Cités du jeu pendant la partie miroir\n\nTerres hors capitale / essences tenues.\n\n| Cité | Géographie | %s |\n|---|---|%s\n" % [
		" | ".join(CHECKPOINTS.map(func(day: int) -> String: return "J%d" % day)), "---:|".repeat(CHECKPOINTS.size())]
	var names := {}
	for geography: String in journals:
		for scenario: String in journals[geography]:
			for day: String in journals[geography][scenario]["campaign"]["checkpoints"]:
				for name: String in journals[geography][scenario]["campaign"]["checkpoints"][day]["bots"]:
					names[name] = true
	var sorted := names.keys()
	sorted.sort()
	for name: String in sorted:
		for geography: String in [_old, _new]:
			var campaign: Dictionary = journals.get(geography, {}).get("miroir", {}).get("campaign", {})
			var cells := PackedStringArray()
			for day: int in CHECKPOINTS:
				var row: Dictionary = campaign.get("checkpoints", {}).get(str(day), {}).get("bots", {}).get(name, {})
				cells.append("—" if row.is_empty() else "%d / %d" % [row["lands"], row["essences"].size()])
			text += "| %s | %s | %s |\n" % [name, NAMES[geography], " | ".join(cells)]
	text += "\n### Contacts, frontières et raids\n\n| Géographie | Scénario | Premiers contacts (cité · siège · jour) | Raids des cités du jeu |\n|---|---|---|---|\n"
	for geography: String in [_old, _new]:
		for scenario: String in SCENARIOS:
			var campaign: Dictionary = journals.get(geography, {}).get(scenario, {}).get("campaign", {})
			if campaign.is_empty():
				continue
			var contacts := PackedStringArray()
			var rows: Array = campaign["first_contact"].values()
			rows.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x["day"] < y["day"])
			for row: Dictionary in rows:
				contacts.append("%s · %s · J%.1f" % [row["bot"], row["seat"], row["day"]])
			var raids := PackedStringArray()
			for raid: Dictionary in campaign["raids"]:
				raids.append("%s → siège %s · J%.1f" % [raid["bot"], raid["seat"], raid["day"]])
			text += "| %s | %s | %s | %s |\n" % [NAMES[geography], scenario,
				"aucun" if contacts.is_empty() else ", ".join(contacts), "aucun" if raids.is_empty() else ", ".join(raids)]
	text += "\n### Absence, reconnexion et reprise du serveur\n\n| Géographie | Scénario | Siège absent | Bilan au retour | Reprise du serveur |\n|---|---|---|---|---|\n"
	for geography: String in [_old, _new]:
		for scenario: String in COUPLE:
			var campaign: Dictionary = journals.get(geography, {}).get(scenario, {}).get("campaign", {})
			for absence: Dictionary in campaign.get("absences", []):
				var sections := PackedStringArray()
				for section: Dictionary in absence["sections"]:
					sections.append("%s (%d)" % [section["title"], section["rows"]])
				var reload := "—"
				for entry: Dictionary in campaign.get("reloads", []):
					reload = "J%.0f · %s · %s" % [entry["day"], entry["geography"],
						"état identique" if entry["differences"].is_empty() else "écarts : " + ", ".join(entry["differences"])]
				text += "| %s | %s | %s (J%.0f → J%.0f) | %s · action proposée : %s | %s |\n" % [NAMES[geography], scenario,
					absence["seat"], absence["from_day"], absence["to_day"], ", ".join(sections), absence["recommendation"], reload]
	text += "\n### Relevés détaillés par scénario\n\n"
	for geography: String in [_old, _new]:
		for scenario: String in SCENARIOS:
			var journal: Dictionary = journals.get(geography, {}).get(scenario, {})
			if journal.is_empty():
				continue
			text += "#### %s · %s\n\nÉcarts de règles : %d.\n\n" % [NAMES[geography], scenario, journal["violations"].size()]
			text += "| Siège | Jour | Acad. | Terres / capacité | Instables | Filons | %s |\n|---|---:|---:|---|---:|---|%s\n" % [
				" | ".join(GOODS.map(func(good: String) -> String: return SHORT[good])), "---:|".repeat(GOODS.size())]
			for seat: String in journal["cities"]:
				for day: int in CHECKPOINTS:
					var row: Dictionary = journal["campaign"]["checkpoints"].get(str(day), {}).get("seats", {}).get(seat, {})
					if row.is_empty():
						continue
					var stocks := PackedStringArray()
					for good: String in GOODS:
						stocks.append("%.0f" % float(row["stocks"].get(good, 0.0)))
					text += "| %s | %d | %d | %d / %d | %d | %s | %s |\n" % [seat, day, row["academie"], row["lands"],
						row["capacity"], row["unstable"], _filons(row["filons"]), " | ".join(stocks)]
			text += "\n"
	return text


# --- 4. Alertes ------------------------------------------------------------------

static func _alerts(journals: Dictionary, days: int) -> String:
	var text := "## 4. Alertes par siège et par matière\n\n"
	var rows := PackedStringArray()
	for geography: String in [_old, _new]:
		for scenario: String in SCENARIOS:
			var journal: Dictionary = journals.get(geography, {}).get(scenario, {})
			if journal.is_empty():
				continue
			var final: Dictionary = journal["campaign"]["checkpoints"].get(str(days), {}).get("seats", {})
			for seat: String in final:
				var never := PackedStringArray()
				for good: String in GOODS:
					var produced: bool = journal["campaign"]["firsts"][seat].has("production_" + good)
					if not produced and float(final[seat]["stocks"].get(good, 0.0)) < 0.5:
						never.append(SHORT[good])
				if not never.is_empty():
					rows.append("- %s · %s · siège %s : jamais produit ni stocké à J%d — %s." % [NAMES[geography], scenario,
						seat, days, ", ".join(never)])
	for seat: String in ["1", "2"]:
		for key: String in FIRSTS:
			var a := _firsts(journals, _old, seat, key)
			var b := _firsts(journals, _new, seat, key)
			if a.size() == COUPLE.size() and b.size() == COUPLE.size() and _median(b) > _median(a) + 1.0:
				var later := true
				for index in a.size():
					later = later and b[index] >= a[index]
				if later:
					rows.append("- Siège %s · %s : retard systématique en %s (médiane J%.1f contre J%.1f)." % [
						seat, FIRST_LABELS[key], NAMES[_new].to_lower(), _median(b), _median(a)])
	if rows.is_empty():
		rows.append("- Aucune matière manquante ni retard systématique de plus d’un jour.")
	return text + "\n".join(rows) + "\n"


# --- Outils ------------------------------------------------------------------------

static func _values(journals: Dictionary, geography: String, seat: String, day: int, key: String, good: String) -> Array:
	var values := []
	for scenario: String in COUPLE:
		var row: Dictionary = journals.get(geography, {}).get(scenario, {}).get("campaign", {}) \
			.get("checkpoints", {}).get(str(day), {}).get("seats", {}).get(seat, {})
		if row.is_empty():
			continue
		values.append(float(row[key].get(good, 0.0)) if not good.is_empty() else float(row[key]))
	return values


static func _firsts(journals: Dictionary, geography: String, seat: String, key: String) -> Array:
	var values := []
	for scenario: String in COUPLE:
		var firsts: Dictionary = journals.get(geography, {}).get(scenario, {}).get("campaign", {}) \
			.get("firsts", {}).get(seat, {})
		if firsts.has(key):
			values.append(float(firsts[key]))
	return values


static func _median(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	@warning_ignore("integer_division")
	var middle := sorted.size() / 2
	return float(sorted[middle]) if sorted.size() % 2 == 1 else (float(sorted[middle - 1]) + float(sorted[middle])) / 2.0


static func _spread(values: Array) -> String:
	if values.is_empty():
		return "—"
	var sorted := values.duplicate()
	sorted.sort()
	var precision := "%.2f" if absf(float(sorted.back())) < 10.0 else "%.0f"
	return (precision + " [" + precision + "–" + precision + "]") % [_median(values), sorted.front(), sorted.back()]


static func _delta(a: Array, b: Array) -> String:
	if a.is_empty() or b.is_empty():
		return "—"
	var x := _median(a)
	var y := _median(b)
	if absf(x) < 0.005:
		return "—" if absf(y) < 0.005 else "nouveau"
	return "%+.0f %%" % ((y - x) / absf(x) * 100.0)


static func _dates(values: Array) -> String:
	if values.is_empty():
		return "jamais"
	var text := "J%.2f" % _median(values)
	return text if values.size() == COUPLE.size() else text + " (%d/%d)" % [values.size(), COUPLE.size()]


static func _date_delta(a: Array, b: Array) -> String:
	if a.is_empty() and b.is_empty():
		return "—"
	if a.is_empty():
		return "atteint en " + _short(_new)
	if b.is_empty():
		return "perdu en " + _short(_new)
	return "%+.2f j" % (_median(b) - _median(a))


static func _row(label: String, who: String, a: Variant, b: Variant, unit: String) -> String:
	return "| %s | %s | %s%s | %s%s | %s |\n" % [label, who, _number(a), unit, _number(b), unit, _ratio(float(a), float(b))]


static func _number(value: Variant) -> String:
	var number := float(value)
	return "%d" % number if is_equal_approx(number, roundf(number)) else "%.1f" % number


## Nom court d’une géographie dans les cellules : « v2 », « v3 », « historique ».
static func _short(geography: String) -> String:
	return NAMES[geography].trim_prefix("Vallée ").to_lower()


static func _ratio(a: float, b: float) -> String:
	if a <= 0.0:
		return "—"
	return "%+.0f %%" % ((b - a) / a * 100.0)


static func _hours(value: float) -> String:
	if value < 0.0:
		return "—"
	var minutes := roundi(value * 60.0)
	@warning_ignore("integer_division")
	return "%d h %02d" % [minutes / 60, minutes % 60]


static func _place(row: Dictionary) -> String:
	return "—" if row.is_empty() else "%s `%s` (%s)" % [row["title"], row["tile"], row["terrain"]]


static func _day(milestone: Dictionary) -> String:
	return "—" if milestone.is_empty() else "J%.1f" % float(milestone["day"])


static func _deposit(row: Dictionary) -> String:
	return "aucun à 12 pas" if row.is_empty() else "%d pas `%s` · %d" % [row["steps"], row["tile"], row["near"]]


static func _march(row: Dictionary) -> String:
	return "—" if row.is_empty() else "%d pas · %s · fortin %s" % [row["steps"], _hours(row["hours"]), _hours(row["fortified_hours"])]


static func _nearest_bot(rows: Dictionary) -> Dictionary:
	var best := {"name": "—", "steps": 0, "hours": -1.0}
	for name: String in rows:
		var row: Dictionary = rows[name]
		if not row.is_empty() and (best["hours"] < 0.0 or row["hours"] < best["hours"]):
			best = {"name": name, "steps": row["steps"], "hours": row["hours"]}
	return best


static func _filons(kinds: Array) -> String:
	if kinds.is_empty():
		return "—"
	var labels := PackedStringArray()
	for kind: String in kinds:
		labels.append(SHORT.get(kind, kind))
	return ", ".join(labels)


static func _seat_label(key: String) -> String:
	return {"academie": "Académie", "population": "Habitants", "lands": "Cases tenues", "capacity": "Capacité d’influence",
		"unstable": "Cases instables", "bourgs": "Bourgs", "deposit_workers": "Habitants sur les gisements"}[key]
