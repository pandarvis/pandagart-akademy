extends RefCounted
## Construit un bilan à partir d’instantanés et d’événements, sans lire l’horloge ni modifier le monde.

const Format = preload("res://scripts/ui_format.gd")
const Activity = preload("res://scripts/valley_activity.gd")
const Map = preload("res://scripts/territory_map.gd")
const WarMap = preload("res://scripts/war_map.gd")
const World = preload("res://scripts/world.gd")
const EXPIRED_INVITATION := "L'invitation a expiré. Les troupes ont retrouvé leur cité."
const MIN_ABSENCE_SECONDS := 15 * 60
const PREVIEW_LIMIT := 8
const LOW_FOOD_SECONDS := 3 * 3600
const SECTIONS := {
	"menaces": "Menaces et pénuries",
	"combats": "Combats et expéditions",
	"objectifs": "Objectifs du jour",
	"conseil": "Conseil de l’Académie",
	"quetes": "Quêtes",
	"projet": "Projet de la semaine",
	"chantiers": "Chantiers terminés",
	"recherches": "Recherches terminées",
	"formations": "Formations terminées",
	"population": "Population",
	"caravanes": "Caravanes",
	"alliee": "L’autre cité",
	"ressources": "Variation des réserves",
	"territoire": "Territoires",
}


static func build(before: Dictionary, after: Dictionary, elapsed: int, finished: Array = []) -> Dictionary:
	if elapsed <= MIN_ABSENCE_SECONDS or not before.has("now") or int(after.get("now", -1)) < int(before["now"]):
		return {}
	var groups := {}
	_add_threats(groups, after)
	var events := _new_events(before, after, finished)
	for event: Dictionary in events:
		_add_event(groups, before, after, event)
	_add_valley_routes(groups, before, after, events)
	_add_population_change(groups, before, after)
	_add_commerce(groups, before, after)
	var already_earned := {}
	for objective: Dictionary in before.get("objectives", []):
		if objective.has("earned_id"):
			already_earned[objective["earned_id"]] = true
	for objective: Dictionary in after.get("objectives", []):
		if not already_earned.has(objective.get("earned_id")):
			_add(groups, "objectifs", objective["title"], objective.get("detail", ""), objective["action"])
	var stocks := _add_stock_changes(groups, before.get("resources", {}), after.get("resources", {}))
	var sections: Array[Dictionary] = []
	for id: String in SECTIONS:
		if groups.has(id):
			sections.append({"id": id, "title": SECTIONS[id], "rows": groups[id]})
	return {"seconds": elapsed, "simulated_seconds": int(after["now"]) - int(before["now"]),
		"sections": sections, "recommendation": _recommendation(sections), "gains": stocks["gains"], "losses": stocks["losses"]}


static func _recommendation(sections: Array) -> Dictionary:
	for section: Dictionary in sections:
		if section["id"] == "objectifs":
			return prime_action(section["rows"])
		# La consultation d’un chantier achevé ne garantit pas une nouvelle amélioration.
		if section["id"] != "chantiers":
			return section["rows"][0]["action"]
	return _action("cité", "Reprendre la cité")


static func prime_action(rows: Array) -> Dictionary:
	var action: Dictionary = rows[0]["action"].duplicate()
	action["label"] = "Récupérer la prime" if rows.size() == 1 else "Récupérer %s primes" % rows.size()
	return action


static func prime_heading(count: int) -> String:
	return "1 prime à récupérer" if count == 1 else "%s primes à récupérer" % count


static func refresh_saved_links(report: Dictionary) -> Dictionary:
	var current := report.duplicate(true)
	for section: Dictionary in current["sections"]:
		for row: Dictionary in section["rows"]:
			var action: Dictionary = row["action"]
			match action["route"]:
				"construction":
					row["action"] = _construction_link(row["title"], row["detail"], action["target"])
				"battle":
					row["detail"] = battle_casualties(row["detail"])
					row["action"] = _battle_link(row["title"], row["detail"], -1)
	current["recommendation"] = _recommendation(current["sections"])
	return current


static func refresh_invitations(report: Dictionary, wars: Dictionary, seat: String, now: int) -> Dictionary:
	var current := report.duplicate(true)
	for section: Dictionary in current["sections"]:
		for row: Dictionary in section["rows"]:
			var action: Dictionary = row["action"]
			if action["label"] != "Voir l’invitation":
				continue
			var war: Dictionary = wars.get(action["target"], {})
			if _invitation_active(war, seat, now):
				continue
			if war.get("result", {}).get("outcome") == "expired" \
					or (war.get("status") == "invited" and int(war.get("expires_at", 0)) <= now):
				row["title"] = EXPIRED_INVITATION
			var fallback := _action("campaign", "Voir la campagne", action["target"])
			if action == current["recommendation"]:
				current["recommendation"] = fallback
			row["action"] = fallback
	return current


static func _invitation_active(war: Dictionary, seat: String, now: int) -> bool:
	return war.get("status") == "invited" and int(war.get("expires_at", 0)) > now \
		and war.get("invited") == seat and war.get("lead") != seat


static func _new_events(before: Dictionary, after: Dictionary, finished: Array) -> Array[Dictionary]:
	var old: Array = before.get("chronicle", []).duplicate()
	var unmerged := finished.duplicate()
	var events: Array[Dictionary] = []
	for event: Dictionary in finished:
		if _in_interval(event, before, after):
			events.append(event)
	for event: Dictionary in after.get("chronicle", []):
		if old.has(event):
			old.erase(event)
		elif unmerged.has(event):
			unmerged.erase(event)
		elif _in_interval(event, before, after):
			events.append(event)
	return events


static func _in_interval(event: Dictionary, before: Dictionary, after: Dictionary) -> bool:
	var at := int(event.get("at", -1))
	return at >= int(before["now"]) and at <= int(after["now"])


static func _add_threats(groups: Dictionary, after: Dictionary) -> void:
	var seat: String = after.get("seat", "1")
	var places: Dictionary = after.get("places", {})
	var wars: Dictionary = after.get("wars", {})
	var allied := ally_threats(wars, places, seat, int(after["now"])) if after.get("valley", false) else []
	for status in ["besieging", "marching"]:
		for id: String in wars:
			var war: Dictionary = wars[id]
			if war.get("defender") != seat or war.get("status") != status:
				continue
			_add(groups, "menaces", "Siège en cours" if status == "besieging" else "Une armée ennemie approche",
				places.get(war["target"], war["target"]), _action("campaign", "Voir le siège" if status == "besieging" else "Voir la marche", id))
		for row: Dictionary in allied:
			if wars[row["action"]["target"]]["status"] == status:
				_add(groups, "menaces", row["title"], row["detail"], row["action"])
	var stock: Dictionary = after.get("resources", {})
	if stock.get("vivres", 1) <= 0.000001 and after.get("food_balance", 0) < 0:
		_add(groups, "menaces", "Pénurie à la capitale", "Les réserves de vivres sont épuisées.",
			_action("population", "Gérer les vivres"))
	for id: String in after.get("cities", {}):
		var city: Dictionary = after["cities"][id]
		if id == after.get("capital") or city.get("seat") != seat:
			continue
		var reserve := int(city.get("reserve_seconds", -1))
		if reserve < 0 or reserve > LOW_FOOD_SECONDS:
			continue
		var title := "Pénurie à " + String(city["name"]) if reserve == 0 else String(city["name"]) + " manque de vivres"
		var detail := "Les réserves sont épuisées." if reserve == 0 else "Réserves pour encore %s." % Format.duration(reserve)
		_add(groups, "menaces", title, detail, _action("bourg", "Voir le bourg", id))


static func ally_threats(wars: Dictionary, places: Dictionary, seat: String, now: int) -> Array:
	var ally := "2" if seat == "1" else "1"
	var rows: Array = []
	for status in ["besieging", "marching"]:
		for id: String in wars:
			var war: Dictionary = wars[id]
			if war.get("defender") != ally or war.get("status") != status:
				continue
			var place: String = places.get(war["target"], war["target"])
			if status == "besieging":
				rows.append({"title": "Le siège a commencé. Envoyer des renforts.",
					"detail": place + " · Chez l’autre cité", "action": _action("campaign", "Voir le siège", id)})
			else:
				var arrival := 0
				for trip: Dictionary in war.get("marches", []):
					arrival = maxi(arrival, int(trip.get("arrival_at", 0)))
				var title := "Une armée marche vers %s, chez l’autre cité." % place
				if arrival > 0:
					title += " Arrivée dans %s." % Format.duration(arrival - now)
				rows.append({"title": title, "detail": "", "action": _action("campaign", "Voir la marche", id)})
	return rows


static func _add_event(groups: Dictionary, before: Dictionary, after: Dictionary, event: Dictionary) -> void:
	var title: String = event["title"]
	var detail: String = event["detail"]
	match event.get("type"):
		"council":
			_add(groups, "conseil", title, detail, _action("objective", "Ouvrir le Conseil"))
			return
		"quest":
			# Quête scénarisée (story_quests.gd) : sa carte est dans la fiche de l’Académie.
			_add(groups, "quetes", title, detail, _action("construction", "Voir l’Académie", "academie"))
			return
		"valley_project":
			_add(groups, "projet", title, detail, _action("caravan", "Voir le projet"))
			return
	var category: String = event["category"]
	match category:
		"cité":
			if title.begins_with("Amélioration · ") or title.begins_with("Construction · "):
				_add(groups, "chantiers", title, detail, _construction_link(title, detail, event.get("construction_site", before.get("construction_site", ""))))
		"recherche":
			_add(groups, "recherches", title, detail, _action("research", "Voir les recherches"))
		"académie":
			_add(groups, "formations", title, detail, _action("training", "Voir les formations",
				"unités" if title.begins_with("Une troupe") else "héros" if not title.begins_with("Un mage") else ""))
		"population":
			if title == "Retour des blessés":
				var waiting := int(detail.get_slice(" ", 0))
				var status := "1 blessé en convalescence" if waiting == 1 else "%s blessés en convalescence" % waiting
				_add(groups, "population", title, status, _action("population", "Voir Population"))
		"combat":
			detail = battle_casualties(detail)
			var action := _battle_link(title, detail, int(event["at"]))
			var result: Dictionary = after.get("battle_result", {})
			if result.get("site") == action["target"] and result.get("at") == action["at"]:
				action["result"] = result
			_add(groups, "combats", title, detail, action)
		"expédition":
			_add(groups, "combats", title, detail, _action("expéditions", "Voir les expéditions"))
		"commerce":
			_add_caravan(groups, after, title, detail, event.get("delivery", {}))
		"guerre":
			_add_war_event(groups, after, event)
		"territoire":
			var subject := title.get_slice(" · ", 1)
			var city_id := _city_id(after, subject)
			if title.begins_with("Pénurie · "):
				var city: Dictionary = after.get("cities", {}).get(city_id, {})
				if (not city.is_empty() and city.get("reserve_seconds", -1) == 0
						and city.get("seat") == after.get("seat")):
					return
				_add(groups, "menaces", title, detail, _action("bourg", "Voir le bourg", city_id))
			elif title.begins_with("Fièvre"):
				# Fièvre d’un bourg (hero_events.gd) : la fiche du bourg envoie les herbes.
				_add(groups, "menaces", title, detail, _action("bourg", "Voir le bourg", city_id))
			elif title.begins_with("Caravane arrivée · "):
				_add(groups, "caravanes", title, detail, _action("bourg", "Voir le bourg ravitaillé", city_id))
			elif title.begins_with("Recherche achevée"):
				_add(groups, "recherches", title, detail, _action("survey", "Voir la cartographie"))
			elif (title.begins_with("Construction · ") or title.begins_with("Amélioration · ")
					or title.begins_with("Réparation · ") or title.begins_with("Bourg fondé · ")):
				var target := _place_id(after, subject)
				if target.is_empty():
					target = before.get("territory_work", {}).get(subject, "")
				_add(groups, "chantiers", title, detail, _action("tile", "Voir le chantier", target if city_id.is_empty() else city_id))
			elif title.begins_with("Rattachement · ") or title.begins_with("Reprise · "):
				_add(groups, "territoire", title, detail, _action("tile", "Voir sur la carte", _place_id(after, subject)))
			elif title.begins_with("Raid repoussé") or title.begins_with("Exploitation "):
				_add(groups, "combats", title, detail, _action("tile", "Voir sur la carte", _place_id(after, subject)))


static func _construction_link(title: String, detail: String, fallback: String) -> Dictionary:
	var subject := title.get_slice(" · ", 1)
	if subject == World.LEGACY_GROVE_NAME:
		# Événement d’avant le renommage (2026-12-06) : le lien parle du camp de bûcherons.
		subject = World.BUILDINGS["futaie"]["name"]
	var site := fallback
	for id: String in World.BUILDINGS:
		if World.BUILDINGS[id]["name"] == subject:
			site = id
			break
	var lot: Variant = World.LOTS.find_key(detail.get_slice("« ", 1).get_slice(" »", 0))
	if lot != null:
		site = lot
	if subject.is_empty():
		return _action("construction", "Voir le chantier", site)
	var subject_lower := subject.to_lower()
	var article := "la "
	if (subject_lower.begins_with("camp") or subject_lower.begins_with("jardin") or subject_lower.begins_with("marché")
			or subject_lower.begins_with("mur") or subject_lower.begins_with("grenier")):
		article = "le "
	elif subject_lower.left(1) in ["a", "é", "i", "o"]:
		article = "l’"
	return _action("construction", "Voir " + article + subject_lower, site)


static func _battle_link(title: String, detail: String, at: int) -> Dictionary:
	var place := title.get_slice(" · ", 1)
	var target := ""
	for id: String in World.EXPEDITIONS:
		if World.EXPEDITIONS[id]["name"] == place:
			target = id
			break
	var label := "Voir le résultat"
	if target == "foret":
		label += " des Lanternes"
	elif target == "tour":
		label += " de la Tour du Voile"
	var action := _action("battle_result", label, target)
	action.merge({"title": title, "detail": detail, "at": at})
	return action


static func battle_casualties(detail: String) -> String:
	var brief := PackedStringArray()
	for item: String in detail.split(" · "):
		var count := item.get_slice(" ", 0)
		# Effectif compact d’une armée de masse (P2) : « 1,2 k survivants » (espace insécable avant k).
		var digits := count.get_slice(" ", 0)
		var compact := digits != count and digits.replace(",", "").is_valid_int() \
			and count.get_slice(" ", 1) in ["k", "M"]
		if count.is_valid_int() or compact:
			var plural := compact or int(count) > 1
			match item.get_slice(" ", 1):
				"survivant", "survivants":
					item = count + (" combattants aptes" if plural else " combattant apte")
				"blessé", "blessés":
					# Le nouveau journal peut déjà préciser la suite de la convalescence.
					if item in [count + " blessé", count + " blessés", count + " blessés rentrés", count + " blessé rentré"]:
						item = count + (" blessés" if plural else " blessé")
				"mort", "morts":
					if item in [count + " mort", count + " morts"]:
						item = count + (" morts" if plural else " mort")
		brief.append(item)
	return " · ".join(brief)


static func _add_war_event(groups: Dictionary, after: Dictionary, event: Dictionary) -> void:
	var wars: Dictionary = after.get("wars", {})
	var title: String = event["title"]
	var detail: String = event["detail"]
	var target: Dictionary = event.get("diplomacy", {})
	if not target.is_empty():
		_add(groups, "combats", title, detail, _action("diplomatie", "Voir la diplomatie").merged(target))
		return
	var id: String = event.get("war_id", "")
	if id.is_empty():
		# Les anciennes chroniques n’ont pas d’identifiant de campagne.
		var place := _place_id(after, detail)
		for key: String in wars:
			var war: Dictionary = wars[key]
			if place == war.get("target") or detail == Map.title(war["target"]):
				if title == "Invitation à une expédition commune" \
						and int(war.get("expires_at", 0)) - WarMap.INVITATION_SECONDS != int(event["at"]):
					continue
				id = key
				if war.get("status") != "finished":
					break
	var seat: String = after.get("seat", "1")
	var campaign: Dictionary = wars.get(id, {})
	if title == "Invitation à une expédition commune":
		if after.get("valley", false) and _invitation_active(campaign, seat, int(after["now"])):
			_add(groups, "alliee", "L’autre cité propose une expédition", detail, _action("campaign", "Voir l’invitation", id))
		return
	if title == "Invitation expirée" and after.get("valley", false):
		_add(groups, "alliee", EXPIRED_INVITATION, detail, _action("campaign", "Voir la campagne", id))
		return
	if title == "Renforts arrivés" and after.get("valley", false):
		for trip: Dictionary in campaign.get("reinforcements", []):
			if trip.get("seat") != seat and trip.get("status") == "joined":
				_add(groups, "alliee", "Renforts de l’autre cité", detail, _action("campaign", "Voir la campagne", id))
				return
	if (campaign.get("status") in ["marching", "besieging"]
			and (campaign.get("defender") == seat or (after.get("valley", false) and campaign.get("defender") in ["1", "2"]))
			and title in ["Départ d’une armée bot", "Début du siège"]):
		return
	_add(groups, "combats", title, detail, _action("campaign", "Voir la campagne", id))


static func _add_caravan(groups: Dictionary, after: Dictionary, title: String, detail: String, delivery := {}) -> void:
	if title.begins_with("Caravane arrivée · "):
		var destination: String = delivery.get("destination", "")
		if destination.is_empty():
			destination = _city_id(after, title.get_slice(" · ", 1))
		var recipient: Dictionary = after.get("cities", {}).get(destination, {})
		var to_seat: String = str(int(delivery["to_seat"])) if not delivery.is_empty() else recipient.get("seat", "")
		if after.get("valley", false) and to_seat == after.get("seat"):
			title = "Aide reçue · " + title
		if not delivery.is_empty():
			detail = Activity.delivery_text({"title": title.trim_prefix("Aide reçue · "), "detail": detail, "delivery": delivery},
				after.get("cities", {}))
		var bourg := not destination.is_empty() and Activity.is_bourg(delivery if not delivery.is_empty() else {"destination": destination})
		var action := _action("bourg", "Ouvrir le bourg", destination) if bourg \
			else _action("caravan", "Ouvrir la caravane", destination)
		_add(groups, "caravanes", title, detail, action)
	elif title.begins_with("Route fermée · ") or title.begins_with("Route bloquée · ") or title == "Comptoirs fermés" 			or title.begins_with("Route suspendue · ") or title.begins_with("Route rétablie · "):
		_add(groups, "caravanes", title, detail, _action("market", "Voir les routes"))


## Routes commerciales (commerce.gd) : un seul résumé des voyages, des écus gagnés et des caravanes
## défendues ou interceptées pendant l’absence, d’après le bilan commercial des deux instantanés.
static func _add_commerce(groups: Dictionary, before: Dictionary, after: Dictionary) -> void:
	if not before.get("commerce") is Dictionary or not after.get("commerce") is Dictionary:
		return
	var change := {}
	for key: String in ["trips", "earned", "intercepted", "defended"]:
		change[key] = maxi(0, int(after["commerce"].get(key, 0)) - int(before["commerce"].get(key, 0)))
	if change["trips"] == 0 and change["intercepted"] == 0 and change["defended"] == 0:
		return
	var parts := PackedStringArray()
	if change["trips"] > 0:
		parts.append("%d voyage%s · %d écus gagnés" % [change["trips"], "s" if change["trips"] > 1 else "", change["earned"]])
	if change["defended"] > 0:
		parts.append("%d caravane%s défendue%s par l’escorte" % [change["defended"], _plural(change["defended"]), _plural(change["defended"])])
	if change["intercepted"] > 0:
		parts.append("%d caravane%s interceptée%s" % [change["intercepted"], _plural(change["intercepted"]), _plural(change["intercepted"])])
	var section := "menaces" if change["intercepted"] > 0 else "caravanes"
	_add(groups, section, "Routes commerciales", " · ".join(parts), _action("market", "Voir les routes"))


static func _plural(count: int) -> String:
	return "s" if count > 1 else ""


static func _add_valley_routes(groups: Dictionary, before: Dictionary, after: Dictionary, events: Array) -> void:
	if not after.get("valley", false):
		return
	var previous := {}
	for route: Dictionary in before.get("caravans", []):
		if not route.get("returning", false):
			previous[_caravan_key(route)] = route
	for route: Dictionary in after.get("caravans", []):
		var known := previous.erase(_caravan_key(route))
		if known or route.get("returning", false):
			continue
		if (str(int(route["to_seat"])) != after.get("seat")
				or int(route["started_at"]) < int(before["now"])):
			continue
		var destination: String = route["destination"]
		var city: Dictionary = after.get("cities", {}).get(destination, {})
		_add(groups, "alliee", "L’autre cité a envoyé une caravane", city.get("name", destination),
			_action("caravan", "Ouvrir la caravane", destination))
	# Une route disparaît de la liste à la livraison. Le journal peut avoir
	# déjà défilé si l’autre cité a continué à jouer pendant l’absence.
	var arrivals := {}
	var delivered := {}
	for event: Dictionary in events:
		if event["category"] == "commerce" and String(event["title"]).begins_with("Caravane arrivée · "):
			if event.has("delivery"):
				delivered[_caravan_key(event["delivery"])] = true
				continue
			var key := "%s|%s" % [int(event["at"]), event["title"]]
			arrivals[key] = int(arrivals.get(key, 0)) + 1
	var cities: Dictionary = after.get("cities", {})
	for route_key: String in previous:
		if delivered.has(route_key):
			continue
		var route: Dictionary = previous[route_key]
		var due := int(route["due_at"])
		if due < int(before["now"]) or due > int(after["now"]) or not cities.has(route["destination"]):
			continue
		var title := "Caravane arrivée · " + String(cities[route["destination"]]["name"])
		var key := "%s|%s" % [due, title]
		if arrivals.get(key, 0) > 0:
			arrivals[key] -= 1
			continue
		var origin: String = cities.get(route["origin"], {}).get("name", route["origin"])
		_add_caravan(groups, after, title, "Caravane partie de %s avec %s." % [origin, Format.cost(route["cargo"])])


static func _caravan_key(route: Dictionary) -> String:
	return "%s|%s" % [int(route.get("from_seat", 0)), route.get("request_id", "")]


static func _add_population_change(groups: Dictionary, before: Dictionary, after: Dictionary) -> void:
	if not before.has("population") or not after.has("population"):
		return
	var residents := int(after["population"])
	var change := residents - int(before["population"])
	if change != 0:
		var direction := "Population en hausse" if change > 0 else "Population en baisse"
		_add(groups, "population", direction, "%s%s" % ["+" if change > 0 else "−", Format.grouped(absi(change))]
			+ " · " + Format.residents(residents) + " au retour", _action("population", "Voir Population"))


static func _add_stock_changes(groups: Dictionary, before: Dictionary, after: Dictionary) -> Dictionary:
	var gains := {}
	var losses := {}
	for id: String in after:
		if not before.has(id):
			continue
		var difference := floori(float(after[id]) + 0.000001) - floori(float(before[id]) + 0.000001)
		if difference > 0:
			gains[id] = difference
		elif difference < 0:
			losses[id] = -difference
	if not losses.is_empty():
		_add(groups, "ressources", "Ressources perdues", Format.cost(losses), _action("stock", "Voir les réserves", losses.keys()[0]))
	if not gains.is_empty():
		_add(groups, "ressources", "Ressources gagnées", Format.cost(gains), _action("stock", "Voir les réserves", gains.keys()[0]))
	return {"gains": gains, "losses": losses}


static func _city_id(snapshot: Dictionary, place: String) -> String:
	var cities: Dictionary = snapshot.get("cities", {})
	for id: String in cities:
		if cities[id]["name"] == place:
			return id
	return ""


static func _place_id(snapshot: Dictionary, place: String) -> String:
	var places: Dictionary = snapshot.get("places", {})
	var id: Variant = places.find_key(place)
	return "" if id == null else id


static func _action(route: String, label: String, target := "") -> Dictionary:
	return {"route": route, "label": label, "target": target}


static func _add(groups: Dictionary, section: String, title: String, detail: String, action: Dictionary) -> void:
	if not groups.has(section):
		groups[section] = []
	groups[section].append({"title": title, "detail": detail, "action": action})
