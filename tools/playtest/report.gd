extends RefCounted

const World = preload("res://scripts/world.gd")
const Territory = preload("res://scripts/territory.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const Goals = preload("res://scripts/academy_goals.gd")
const Commerce = preload("res://scripts/commerce.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const Siege = preload("res://scripts/war_siege.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const Blockades = preload("res://scripts/blockades.gd")
const Attrition = preload("res://scripts/army_attrition.gd")
const DAY := 86_400
const FIRST_PASS := "## Passage 1 — 35 jours"


static func new_city() -> Dictionary:
	return {"visits": [], "actions": [], "milestones": {}, "samples": [], "shortages": [],
		"refusals": {}, "combats": [], "blockages": [], "idle_since": -1, "idle_reasons": {},
		"longest_idle_seconds": 0, "shortage_counts": {}, "successes": {}, "reward_ceiling": {},
		"title_rank": -1, "preparations": 0, "famines": [], "lost_tiles": [], "diplomacy": [],
		"wars": {}, "trade_interruptions": [], "subsidies": {"sent": 0, "received": 0, "from_bots": 0},
		"tributes": {"sent": 0, "received": 0},
		"attrition": {"notices": [], "stationed_withdrawals": 0, "battle_withdrawals": 0}, "blockades": [],
		"blockade_upkeep": 0, "observed_posts": {}, "dual_construction_starts": 0}


static func titles(notes: Dictionary, city: World, atlas: Dictionary, seat: String, seconds: int) -> void:
	if notes["title_rank"] == Goals.TITLES.size() - 1:
		return
	var rank: int = Goals.progression(city, atlas, seat)["rank"]
	for index in range(notes["title_rank"] + 1, rank + 1):
		notes["milestones"]["title_%d" % index] = {
			"seconds": seconds, "day": float(seconds) / DAY, "title": Goals.TITLES[index]}
	notes["title_rank"] = maxi(notes["title_rank"], rank)


static func events(notes: Dictionary, completed: Array, start: int, city: World, atlas: Dictionary, seat: String) -> void:
	for event: Dictionary in completed:
		var title: String = event["title"]
		var seconds: int = int(event["at"]) - start
		var key := ""
		if title == "Amélioration · " + World.BUILDINGS["academie"]["name"]:
			key = "academie_" + String(event["detail"]).get_slice(" ", 1)
		elif title.begins_with("Bourg fondé · ") or title.begins_with("Recherche achevée · "):
			key = title
		elif event["category"] == "académie" and (" passe au niveau " in title or " atteint le rang " in title):
			# Progression des héros : premier héros de la cité à atteindre chaque niveau.
			var level := int(String(event["detail"]).get_slice(" ", 1).trim_suffix(":")) if " atteint le rang " in title \
				else title.get_slice(" passe au niveau ", 1).to_int()
			if level > 1 and not notes["milestones"].has("hero_level_%d" % level):
				key = "hero_level_%d" % level
				title = "Héros niveau %d · %s" % [level, title]
		if not key.is_empty():
			notes["milestones"][key] = {"seconds": seconds, "day": float(seconds) / DAY, "title": title}
		if event["category"] == "guerre" and (title.begins_with("Déclaration de guerre") or title.begins_with("Proposition de paix")
				or title.begins_with("Paix acceptée") or title.begins_with("Paix conclue") or title.begins_with("Tribut")
				or title.begins_with("Capitulation") or title.begins_with("Subside")
				or title == "Départ d’une armée bot"):
			# Guerre (diplomacy.gd) : déclarations, paix, tributs et attaques des cités du jeu.
			notes["diplomacy"].append({"seconds": seconds, "title": title, "detail": event["detail"],
				"data": event.get("diplomacy", {})})
		if title.begins_with("Tribut versé") or title.begins_with("Tribut reçu"):
			var direction := "sent" if title.begins_with("Tribut versé") else "received"
			notes["tributes"][direction] += event.get("diplomacy", {}).get("ecus", 0)
		if title.begins_with("Subside reçu") and atlas["kingdoms"].has(event.get("diplomacy", {}).get("nation", "")):
			notes["subsidies"]["from_bots"] += event["diplomacy"].get("ecus", 0)
		if title.begins_with("Route suspendue · ") or title.begins_with("Route rétablie · "):
			notes["trade_interruptions"].append({"seconds": seconds, "title": title})
		if title == Attrition.NOTICE:
			notes["attrition"]["notices"].append({"seconds": seconds, "place": event["detail"]})
		if title in ["Blocus posé contre vous", "Blocus attaqué", "Blocus tombé", "Le blocus tient"] \
				or title.begins_with("Caravane refoulée"):
			notes["blockades"].append({"seconds": seconds, "title": title, "detail": event["detail"]})
		var outcome := ""
		if event["category"] == "combat" and (title.begins_with("Victoire · ") or title.begins_with("Défaite · ")
				or title.begins_with("Bataille indécise · ")):
			outcome = "gagné" if title.begins_with("Victoire") else ("perdu" if title.begins_with("Défaite") else "nul")
		elif event["category"] == "guerre":
			match title:
				"Victoire de l’assaillant", "Victoire commune comptée pour vos deux Académies.": outcome = "gagné"
				"Assaut repoussé": outcome = "perdu"
				"Fin du siège · bataille indécise": outcome = "nul"
		if not outcome.is_empty():
			var fight := {"seconds": seconds, "outcome": outcome, "kind": event["category"],
				"title": title, "detail": event["detail"]}
			var report := {}
			if event["category"] == "combat":
				report = Strategy.battle(city).get("report", {})
			else:
				var campaign: Dictionary = atlas.get("wars", {}).get(event.get("war_id", ""), {})
				if not campaign.is_empty():
					var state: Dictionary = campaign["state"]
					report = Siege.battle_report(state)
					var transfer: Dictionary = state["result"].get("ownership_change", {})
					if transfer.get("from_owner") == seat:
						notes["lost_tiles"].append({"seconds": seconds, "title": event["detail"],
							"tile": transfer["tile"], "cause": "combat"})
			if not report.is_empty():
				fight["duration_seconds"] = report["duration_seconds"]
				var forces := {}
				for role: String in report["forces"]:
					var force: Dictionary = report["forces"][role]
					forces[role] = {"initial": force["initial"], "reinforcements": force["reinforcements"],
						"dead": force["dead"], "wounded": force["wounded"]}
					if event["category"] == "guerre" and force["sources"].has(seat):
						if not report["winner"].is_empty():
							fight["outcome"] = "gagné" if report["winner"] == role else "perdu"
						notes["attrition"]["battle_withdrawals"] += Strategy.ArmyUnits.count(force["sources"][seat].get("attrition", {}))
				fight["forces"] = forces
			notes["combats"].append(fight)
		if title.begins_with("Pénurie · "):
			notes["famines"].append({"seconds": seconds, "title": title})
			shortage(notes, seconds, "vivres", [title, event["detail"]])
		if title.begins_with("Case perdue · "):
			notes["lost_tiles"].append({"seconds": seconds, "title": title, "cause": "influence"})


static func observe_war(notes: Dictionary, atlas: Dictionary, seat: String, start: int, now: int) -> void:
	var known: Dictionary = notes["wars"]
	var diplomacy: Dictionary = atlas.get(Diplomacy.KEY, {})
	for row: Dictionary in Diplomacy.wars_of(atlas, seat):
		var war: Dictionary = row["war"]
		var opponents := Diplomacy.side_of(war, Diplomacy.other_side(row["side"]))
		var member: Dictionary = war["members"][seat]
		var first_effective := now + Diplomacy.NOTICE_SECONDS
		for foe: String in opponents:
			first_effective = mini(first_effective, Diplomacy.effective_at(atlas, seat, foe))
		var tracked: Dictionary = known.get_or_add(row["id"], {"declaration": int(member["declared_at"]) - start,
			"effective": first_effective - start, "opponents": []})
		for foe: String in opponents:
			if foe not in tracked["opponents"]:
				tracked["opponents"].append(foe)
	for ended: Dictionary in diplomacy.get("ended", []):
		if ended["nation"] == seat and known.has(ended["war"]):
			known[ended["war"]]["end"] = int(ended["at"]) - start
			known[ended["war"]]["reason"] = ended["reason"]
	var observed := {}
	for cell: String in Blockades.rows(atlas):
		var row: Dictionary = Blockades.rows(atlas)[cell]
		var army: Dictionary = row["army"]
		if army["owner"] != seat:
			continue
		var units := Strategy.ArmyUnits.count(army["units"]) + Strategy.ArmyUnits.count(army.get("wounded", {}))
		var previous: Dictionary = notes["observed_posts"].get(cell, {})
		if row["kind"] == "post" and row["paid"] and previous.get("due", 0) != row["upkeep_at"]:
			notes["blockade_upkeep"] += Blockades.DAILY_ECUS
		var stationary: bool = row["kind"] == "troops" and not row.has("fight") and not row.has("stationing")
		var attrition: Dictionary = army.get(Attrition.KEY, {})
		var due := int(attrition.get("due", 0))
		if stationary and previous.get("stationary", false) and due > previous.get("attrition_due", 0):
			notes["attrition"]["stationed_withdrawals"] += maxi(0, int(previous["units"]) - units)
		observed[cell] = {"due": row["upkeep_at"], "units": units, "stationary": stationary, "attrition_due": due}
	notes["observed_posts"] = observed


static func shortage(notes: Dictionary, seconds: int, good: String, context: Array) -> void:
	notes["shortages"].append({"seconds": seconds, "resource": good, "context": context})
	_count(notes["shortage_counts"], good)


static func order(notes: Dictionary, seconds: int, command: String, args: Array, result: Dictionary,
		preparation: bool) -> void:
	var message: String = result.get("message", "")
	notes["actions"].append({"seconds": seconds, "command": command, "args": args,
		"ok": result["ok"], "message": message, "preparation": preparation})
	if result["ok"]:
		_count(notes["successes"], command)
		notes["preparations"] += int(preparation)
	else:
		_count(notes["refusals"], message)


static func observe(notes: Dictionary, seconds: int, available: bool, reasons: PackedStringArray,
		threshold: float, final: bool) -> void:
	if not available:
		if notes["idle_since"] < 0:
			notes["idle_since"] = seconds
		if reasons.is_empty():
			reasons.append("Aucun ordre utile disponible.")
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
	var reward_ceiling: Dictionary = journal["cities"][seat]["reward_ceiling"]
	for good: String in city.resources:
		var stock: float = city.resources[good]
		var capacity := city.storage_capacity(good)
		var limit := maxf(capacity, reward_ceiling.get(good, 0.0))
		if not is_finite(stock) or stock < -0.000001 or stock > limit + 0.000001:
			violations.append({"seat": seat, "seconds": seconds, "kind": "stock", "id": good,
				"value": stock, "limit": limit})
		if stock <= capacity:
			reward_ceiling.erase(good)
		elif reward_ceiling.has(good):
			reward_ceiling[good] = minf(stock, limit)
	for site: String in World.BUILDINGS.keys() + World.LOTS.keys():
		if city.building_level(site) > World.MAX_BUILDING_LEVEL:
			violations.append({"seat": seat, "seconds": seconds, "kind": "level", "id": site})
	if city.mages > city.mage_capacity() or city.free_workers() < 0:
		violations.append({"seat": seat, "seconds": seconds, "kind": "population"})
	# Routes commerciales : jamais plus que la somme des niveaux des marchés, escortes comprises dans l’armée.
	var atlas: Dictionary = city._deposit_map()
	if not atlas.is_empty() and Commerce.routes_of(atlas, seat).size() > Commerce.capacity(atlas, seat, city):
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
	var bots := {}
	for id: String in atlas["kingdoms"]:
		var bot: Dictionary = atlas["kingdoms"][id]
		bots[id] = {"rank": Bots.rank(bot), "population": bot["population"],
			"lands": Bots.lands_of(atlas, id).size() - 1, "payroll_paid": bot.get("payroll_paid", 0.0),
			"treasury": Commerce.treasury(atlas, id)}
	notes["samples"].append({"seconds": seconds, "day": float(seconds) / DAY,
		"academie": city.building_level("academie"), "bourgs": bourgs, "population": city.population,
		"soldiers": city.soldiers(), "bots": bots, "bot_target_rank": Bots.pace_rank(atlas),
		"stocks": city.resources.duplicate(), "capacity": capacity, "reward_ceiling": notes["reward_ceiling"].duplicate(),
		"production_per_hour": city.production_rates(true),
		"food_balance_per_hour": city.food_balance_per_hour(), "research": city.acquired_technologies(),
		"fields_per_hour": World.CAPITAL_FIELDS_FOOD_PER_HOUR,
		"max_buildings": maximum, "heroes": _hero_xp(city), "commerce": Commerce.ledger(city),
		"payroll_paid": city.payroll_paid, "influence_spent": city.strategy_data.get(Territory.INFLUENCE_SPENT, 0),
		"routes": Commerce.routes_of(atlas, seat).size()})
	if city.resources["vivres"] <= 0.000001:
		shortage(notes, seconds, "vivres", ["Capitale sans vivres"])


## Expérience de chaque héros formé : {héros: xp}.
static func _hero_xp(city: World) -> Dictionary:
	var result := {}
	for id: String in Strategy.HEROES:
		if city.strategy_data.get("heroes", {}).get(id) == true:
			result[id] = Strategy.hero_xp(city, id)
	return result


static func write_profile(folder: String, journal: Dictionary) -> bool:
	var body := "# %s — %d jours à ×%d\n\n" % [journal["name"], journal["days"], journal["factor"]]
	body += "Relevés quotidiens. Une sonde toutes les %d min estime les périodes sans action utile pour ce profil. Seuil de signalement : %.1f h.\n\n" % [
		journal["probe_seconds"] / 60.0, journal["blocked_hours"]]
	for seat: String in journal["cities"]:
		var notes: Dictionary = journal["cities"][seat]
		var levels := progression(notes)
		body += "## Cité %s\n\n%s\n\n" % [seat, levels]
		body += "- Visites : %d.\n- Blocages : %s.\n- Pénuries et coûts manquants : %s.\n- Refus : %s.\n- Combats : %s.\n- Caravanes vers l’alliée : %d.\n- Préparatifs territoriaux : %d.\n\n" % [
			notes["visits"].size(), blockages(notes), _format_counts(notes["shortage_counts"]),
			_format_counts(notes["refusals"]), fights(notes), notes["successes"].get("caravane", 0), notes["preparations"]]
		body += "| Palier | Jour simulé |\n|---|---:|\n"
		for key: String in notes["milestones"]:
			var milestone: Dictionary = notes["milestones"][key]
			var label: String = milestone["title"]
			if key.begins_with("academie_"):
				label = "Académie " + key.trim_prefix("academie_")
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
	table += "## Passage 2 — %d jours\n\n" % days
	table += "%d jours simulés à ×%d, soit %.1f minutes sur l’horloge accélérée. Le profil 24 h/24 tente ses ordres toutes les 5 min. Pour les autres profils, la simulation vérifie aussi les possibilités entre les visites toutes les %d min. Les périodes de plus de %.1f h sont détaillées dans les journaux.\n\n" % [
		days, factor, days * DAY / (factor * 60.0), first["probe_seconds"] / 60.0, first["blocked_hours"]]
	table += "| Profil | Cité | Progression à J%d | Apprenti | Compagnon | Maître | Grand Maître | Blocages et manques | Objectifs / quêtes | Préparatifs | Combats | Caravanes alliées | Routes commerciales |\n" % days
	table += "|---|---:|---|---:|---:|---:|---:|---|---:|---:|---:|---:|---|\n"
	var violations := 0
	for journal: Dictionary in journals:
		violations += journal["violations"].size()
		for seat: String in journal["cities"]:
			var notes: Dictionary = journal["cities"][seat]
			var successes: Dictionary = notes["successes"]
			table += "| %s | %s | %s | %s | %s | %d / %d | %d | %s | %d | %s |\n" % [journal["name"], seat,
				progression(notes), " | ".join(_title_days(notes)), blockages(notes), successes.get("goal_claim", 0),
				successes.get("academy_quest", 0), notes["preparations"], fights(notes), successes.get("caravane", 0), trade(notes)]
	table += "\n**Écarts de règles relevés** — %d. Les dates des paliers, stocks, productions et refus sont dans `build/playtest/<profil>/`.\n" % violations
	table += "\n« — » indique un titre encore hors d’atteinte à la fin du passage. Les huit études longues prennent à elles seules 93 jours sur la file unique. Voir [Équilibrage](../equilibrage.md) pour les raisons des attentes et les réglages.\n"
	var existing := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	var history := existing.find(FIRST_PASS)
	if history >= 0:
		table += "\n" + existing.substr(history)
	return DirAccess.make_dir_recursive_absolute(path.get_base_dir()) == OK and write(path, table)


static func _title_days(notes: Dictionary) -> PackedStringArray:
	var days := PackedStringArray()
	for index in Goals.TITLES.size():
		var milestone: Dictionary = notes["milestones"].get("title_%d" % index, {})
		days.append("—" if milestone.is_empty() else "J%.2f" % milestone["day"])
	return days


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


## Routes commerciales à la fin du passage : routes tenues, voyages, écus gagnés, caravanes défendues et prises.
static func trade(notes: Dictionary) -> String:
	var final: Dictionary = notes["samples"].back() if not notes["samples"].is_empty() else {}
	var book: Dictionary = final.get("commerce", {})
	return "%d route(s) · %d voyages · %d écus · %d défendues · %d prises" % [final.get("routes", 0),
		book.get("trips", 0), book.get("earned", 0), book.get("defended", 0), book.get("intercepted", 0)]
