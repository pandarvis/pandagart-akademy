extends RefCounted

const World = preload("res://scripts/world.gd")
const Territory = preload("res://scripts/territory.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const DAY := 86_400


static func new_city() -> Dictionary:
	return {"visits": [], "actions": [], "milestones": {}, "samples": [], "shortages": [],
		"refusals": {}, "combats": [], "blockages": [], "idle_since": -1, "idle_reasons": {},
		"longest_idle_seconds": 0, "shortage_counts": {}, "successes": {}}


static func events(notes: Dictionary, completed: Array, start: int) -> void:
	for event: Dictionary in completed:
		var title: String = event["title"]
		var seconds: int = int(event["at"]) - start
		var key := ""
		if title == "Amélioration · " + World.BUILDINGS["academie"]["name"]:
			key = "academie_" + String(event["detail"]).get_slice(" ", 1)
		elif title.begins_with("Bourg fondé · ") or title.begins_with("Recherche achevée · "):
			key = title
		if not key.is_empty():
			notes["milestones"][key] = {"seconds": seconds, "day": float(seconds) / DAY, "title": title}
		var outcome := ""
		if event["category"] == "combat":
			outcome = "gagné" if title.begins_with("Victoire") else ("perdu" if title.begins_with("Défaite") else "nul")
		elif event["category"] == "guerre":
			match title:
				"Victoire de l’assaillant": outcome = "gagné"
				"Assaut repoussé": outcome = "perdu"
				"Fin du siège · bataille indécise": outcome = "nul"
		if not outcome.is_empty():
			notes["combats"].append({"seconds": seconds, "outcome": outcome, "kind": event["category"],
				"title": title, "detail": event["detail"]})
		if title.begins_with("Pénurie · "):
			shortage(notes, seconds, "vivres", [title, event["detail"]])


static func shortage(notes: Dictionary, seconds: int, good: String, context: Array) -> void:
	notes["shortages"].append({"seconds": seconds, "resource": good, "context": context})
	_count(notes["shortage_counts"], good)


static func order(notes: Dictionary, seconds: int, command: String, args: Array, result: Dictionary) -> void:
	var message: String = result.get("message", "")
	notes["actions"].append({"seconds": seconds, "command": command, "args": args,
		"ok": result["ok"], "message": message})
	if result["ok"]:
		_count(notes["successes"], command)
	else:
		_count(notes["refusals"], message)


static func observe(notes: Dictionary, seconds: int, available: bool, reasons: PackedStringArray,
		threshold: float, final: bool) -> void:
	if not available:
		if notes["idle_since"] < 0:
			notes["idle_since"] = seconds
		for reason: String in reasons:
			_count(notes["idle_reasons"], reason)
	if (available or final) and notes["idle_since"] >= 0:
		var duration: int = seconds - int(notes["idle_since"])
		notes["longest_idle_seconds"] = maxi(notes["longest_idle_seconds"], duration)
		if duration > threshold:
			notes["blockages"].append({"start_seconds": notes["idle_since"], "end_seconds": seconds,
				"hours": duration / 3600.0, "main_reasons": _top(notes["idle_reasons"], 4),
				"ongoing": final and not available})
		notes["idle_since"] = -1
		notes["idle_reasons"].clear()


static func check_limits(journal: Dictionary, city: World, seat: String, seconds: int, expected_time: int) -> void:
	var violations: Array = journal["violations"]
	for good: String in city.resources:
		var stock: float = city.resources[good]
		if not is_finite(stock) or stock < -0.000001 or stock > city.storage_capacity(good) + 0.000001:
			violations.append({"seat": seat, "seconds": seconds, "kind": "stock", "id": good,
				"value": stock, "limit": city.storage_capacity(good)})
	for site: String in World.BUILDINGS.keys() + World.LOTS.keys():
		if city.building_level(site) > World.MAX_BUILDING_LEVEL:
			violations.append({"seat": seat, "seconds": seconds, "kind": "level", "id": site})
	if city.mages > city.mage_capacity() or city.free_workers() < 0:
		violations.append({"seat": seat, "seconds": seconds, "kind": "population"})
	var routes: Array = city.strategy_data["shipments"]
	if routes.size() > 1 + mini(city.building_level("marche"), 3):
		violations.append({"seat": seat, "seconds": seconds, "kind": "routes"})
	if city.now != expected_time:
		violations.append({"seat": seat, "seconds": seconds, "kind": "clock", "value": city.now})


static func sample(notes: Dictionary, city: World, atlas: Dictionary, seat: String, seconds: int) -> void:
	var capacity := {}
	for good: String in city.resources:
		capacity[good] = city.storage_capacity(good)
	var data := Territory.seat_view(atlas, seat, false)
	var bourgs := {}
	for id: String in data["cities"]:
		var settlement: Dictionary = data["cities"][id]
		if id != data["capital"] and settlement["seat"] == seat:
			var flow := Territory.food(city, id, data)
			bourgs[id] = {"name": settlement["name"], "food": settlement["food"],
				"population": settlement["population"], "level": data["tiles"][id]["level"], "flow": flow}
	var maximum := 0
	for site: String in World.BUILDINGS.keys() + World.LOTS.keys():
		if city.building_level(site) == World.MAX_BUILDING_LEVEL:
			maximum += 1
	notes["samples"].append({"seconds": seconds, "day": float(seconds) / DAY,
		"academie": city.building_level("academie"), "bourgs": bourgs, "population": city.population,
		"stocks": city.resources.duplicate(), "capacity": capacity, "production_per_hour": city.production_rates(true),
		"food_balance_per_hour": city.food_balance_per_hour(), "research": city.acquired_technologies(),
		"max_buildings": maximum})
	if city.resources["vivres"] <= 0.000001:
		shortage(notes, seconds, "vivres", ["Capitale sans vivres"])


static func write_profile(folder: String, journal: Dictionary) -> bool:
	var body := "# %s — %d jours à ×%d\n\n" % [journal["name"], journal["days"], journal["factor"]]
	body += "Relevés quotidiens. Une sonde toutes les %d min estime les périodes sans action utile pour ce profil. Seuil de signalement : %.1f h.\n\n" % [
		journal["probe_seconds"] / 60.0, journal["blocked_hours"]]
	for seat: String in journal["cities"]:
		var notes: Dictionary = journal["cities"][seat]
		var levels := progression(notes)
		body += "## Cité %s\n\n%s\n\n" % [seat, levels]
		body += "- Visites : %d.\n- Blocages : %s.\n- Pénuries et coûts manquants : %s.\n- Refus : %s.\n- Combats : %s.\n- Caravanes vers l’alliée : %d.\n\n" % [
			notes["visits"].size(), blockages(notes), _format_counts(notes["shortage_counts"]),
			_format_counts(notes["refusals"]), fights(notes), notes["successes"].get("caravane", 0)]
		body += "| Palier | Jour simulé |\n|---|---:|\n"
		for key: String in notes["milestones"]:
			var milestone: Dictionary = notes["milestones"][key]
			var label := "Académie " + key.trim_prefix("academie_") if key.begins_with("academie_") else key
			body += "| %s | %.3f |\n" % [label, milestone["day"]]
		body += "\n| Jour | Acad. | Bois | Herbes | Pierre | Écus | Cristaux | Vivres | Solde vivres/h |\n|---:|---:|---:|---:|---:|---:|---:|---:|---:|\n"
		for snapshot: Dictionary in notes["samples"]:
			var stocks: Dictionary = snapshot["stocks"]
			body += "| %d | %d | %.0f | %.0f | %.0f | %.0f | %.0f | %.1f | %.1f |\n" % [
				snapshot["day"], snapshot["academie"], stocks["bois"], stocks["herbes"], stocks["pierre"],
				stocks["ecus"], stocks["cristaux"], stocks["vivres"], snapshot["food_balance_per_hour"]]
		body += "\n"
	body += "Écarts de règles relevés : %d. Le journal JSON contient les ordres et les productions horaires.\n" % journal["violations"].size()
	return write(folder.path_join("journal.json"), JSON.stringify(journal, "\t")) \
		and write(folder.path_join("resume.md"), body)


static func write_results(path: String, journals: Array) -> bool:
	var first: Dictionary = journals.front()
	var days: int = first["days"]
	var factor: int = first["factor"]
	var table := "# Résultats du test grandeur nature\n\n"
	table += "%d jours simulés à ×%d. Le temps réel équivalent est de %.1f minutes par partie. Les visites sont rejouées sur une horloge déterministe. Une sonde toutes les %d min relève les périodes de plus de %.1f h sans action utile pour le profil.\n\n" % [
		days, factor, days * DAY / (factor * 60.0), first["probe_seconds"] / 60.0, first["blocked_hours"]]
	table += "| Profil | Cité | Progression à J%d | Blocages et manques | Combats | Caravanes alliées |\n" % days
	table += "|---|---:|---|---|---:|---:|\n"
	var violations := 0
	for journal: Dictionary in journals:
		violations += journal["violations"].size()
		for seat: String in journal["cities"]:
			var notes: Dictionary = journal["cities"][seat]
			table += "| %s | %s | %s | %s | %s | %d |\n" % [journal["name"], seat,
				progression(notes), blockages(notes), fights(notes), notes["successes"].get("caravane", 0)]
	table += "\n**Écarts de règles relevés** — %d. Les dates des paliers, stocks, productions et refus sont dans `build/playtest/<profil>/`.\n" % violations
	table += "\nLe jeu actuel ne définit pas de palier « Grand Maître ». Le jour d’accès à l’Académie 5 et la progression restante figurent dans le tableau.\n"
	return DirAccess.make_dir_recursive_absolute(path.get_base_dir()) == OK and write(path, table)


static func progression(notes: Dictionary) -> String:
	var final: Dictionary = notes["samples"].back()
	var reached: Dictionary = notes["milestones"].get("academie_5", {})
	var academy := "Académie %d" % final["academie"] if reached.is_empty() else "Académie 5 à J%.2f" % reached["day"]
	return "%s · %d bourg(s) · %d/%d recherches · %d/15 bâtiments au niveau 5" % [
		academy, final["bourgs"].size(), final["research"].size(), Tech.TECHNOLOGIES.size(), final["max_buildings"]]


static func blockages(notes: Dictionary) -> String:
	var dominant := {}
	for blockage: Dictionary in notes["blockages"]:
		for reason: String in blockage["main_reasons"]:
			dominant[reason] = dominant.get(reason, 0) + blockage["main_reasons"][reason]
	var base := "%d période(s), maximum %.2f h" % [notes["blockages"].size(), notes["longest_idle_seconds"] / 3600.0]
	if not dominant.is_empty():
		return base + " · " + _format_counts(dominant, 3)
	var shortages: Dictionary = notes["shortage_counts"]
	return base if shortages.is_empty() else base + " · manques aux visites : " + _format_counts(shortages, 3)


static func fights(notes: Dictionary) -> String:
	var counts := {}
	for fight: Dictionary in notes["combats"]:
		_count(counts, fight["outcome"])
	return "%d G / %d P / %d N" % [counts.get("gagné", 0), counts.get("perdu", 0), counts.get("nul", 0)]


static func write(path: String, contents: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("Impossible d’écrire ", path, " · ", error_string(FileAccess.get_open_error()))
		return false
	return file.store_string(contents) and file.get_error() == OK


static func _count(counts: Dictionary, key: String) -> void:
	counts[key] = counts.get(key, 0) + 1


static func _top(counts: Dictionary, limit: int) -> Dictionary:
	var keys := counts.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return counts[a] > counts[b] if counts[a] != counts[b] else a < b)
	var result := {}
	for key: String in keys.slice(0, limit):
		result[key] = counts[key]
	return result


static func _format_counts(counts: Dictionary, limit := 5) -> String:
	var values := PackedStringArray()
	var top := _top(counts, limit)
	for key: String in top:
		values.append("%s (%d)" % [key, top[key]])
	return "aucun" if values.is_empty() else ", ".join(values)
