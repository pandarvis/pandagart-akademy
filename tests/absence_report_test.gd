extends SceneTree

const START := 1_800_000_000
const RETURN := START + 8 * 3600
const Report = preload("res://scripts/absence_report.gd")
const Tracker = preload("res://scripts/absence_tracker.gd")
const WarMap = preload("res://scripts/war_map.gd")
const World = preload("res://scripts/world.gd")

var failures := 0


func _initialize() -> void:
	_check_duration()
	_check_solo_report()
	_check_completed_projects_and_shortage()
	_check_defeat()
	_check_ally()
	_check_ally_raid_and_expiration()
	_check_bourg_delivery()
	_check_sections()
	_check_valley_checkpoint()
	if failures == 0:
		print("OK — durée réelle, chantiers, pénuries, combats, alliée et priorités du bilan d’absence")
	quit(failures)


func _check_duration() -> void:
	var before := {"now": START}
	var after := {"now": RETURN}
	_expect(Report.build(before, after, 900).is_empty(),
		"Quinze minutes réelles ne déclenchent pas le bilan, même si la simulation a plus avancé")
	var capped := Report.build(before, after, 48 * 3600)
	_expect(capped.get("seconds") == 48 * 3600 and capped.get("simulated_seconds") == 8 * 3600,
		"La durée réelle reste distincte du temps rattrapé")


func _check_solo_report() -> void:
	var world := World.new(START)
	var tracker := Tracker.new()
	var before := {"now": START}
	var after := {"now": RETURN}
	var finished := [_event("cité", "Amélioration · Futaie", "", START + 60)]
	tracker.solo(world, before, after, 900, finished)
	_expect(not tracker.pending and tracker.last_report.is_empty() and not world.strategy_data.has(Tracker.SAVE_KEY),
		"Même avec un chantier terminé, quinze minutes ne créent pas de bilan")
	tracker.solo(world, before, after, 901, finished)
	var latest := tracker.last_report
	_expect(tracker.pending and latest.get("seconds") == 901 and _rows(latest, "chantiers").size() == 1,
		"Une seconde de plus suffit pour créer le bilan avec le chantier terminé")
	tracker = Tracker.new()
	tracker.solo(world, before, after, 120, finished)
	_expect(not tracker.pending and tracker.last_report == latest,
		"Une relance courte conserve le dernier bilan solo sans l’annoncer de nouveau")


func _check_completed_projects_and_shortage() -> void:
	var before := {"now": START, "resources": {"bois": 18, "vivres": 42}, "construction_site": "futaie"}
	var after := {"now": RETURN, "resources": {"bois": 85, "vivres": 0}, "food_balance": -2}
	var events := [
		_event("cité", "Amélioration · Futaie", "Niveau 2 atteint."),
		_event("territoire", "Construction · Scierie", "Le bâtiment entre en service pour Clairval."),
		_event("recherche", "Recherche achevée · Runologie"),
		_event("académie", "Un mage a terminé sa formation")]
	var result := Report.build(before, after, 8 * 3600, events)
	for expected in ["menaces", "chantiers", "recherches", "formations", "ressources"]:
		_expect(_sections(result).has(expected), "Rubrique présente · " + expected)
	_expect(result.get("gains") == {"bois": 67} and result.get("losses") == {"vivres": 42},
		"Les gains et pertes sont calculés à partir des deux stocks")
	var projects := _rows(result, "chantiers")
	_expect(projects.size() == 2 and projects[0]["action"].get("target") == "futaie",
		"Les deux chantiers apparaissent et celui de la cité renvoie à la futaie")
	_expect(result.get("recommendation", {}).get("route") == "population",
		"La pénurie passe devant la relance d’un chantier")


func _check_defeat() -> void:
	var defeat := _event("combat", "Défaite · Bois des Murmures", "2 survivants · 6 morts")
	var result := Report.build({"now": START}, {
		"now": RETURN, "chronicle": [defeat], "battle_site": "foret"}, 8 * 3600, [defeat])
	var rows := _rows(result, "combats")
	_expect(rows.size() == 1 and rows[0]["title"] == defeat["title"] and rows[0]["detail"] == defeat["detail"],
		"Une défaite présente dans le journal et le rattrapage apparaît une fois, avec son issue")
	_expect(result.get("recommendation", {}).get("route") == "battle", "La défaite ouvre le bilan de combat")


func _check_ally() -> void:
	var arrival := _event("commerce", "Caravane arrivée · Clairval", "Livraison depuis Sereine · 8 × Bois.")
	var old := _event("guerre", "Invitation à une expédition commune", "Ancienne cible", START - 1)
	var invitation := _event("guerre", "Invitation à une expédition commune", "Col d’Aube")
	var after := {"now": RETURN, "seat": "1", "capital": "0:0", "valley": true,
		"cities": {"0:0": {"name": "Clairval", "seat": "1"}, "4:4": {"name": "Sereine", "seat": "2"}},
		"places": {"4:0": "Col d’Aube"},
		"caravans": [{"request_id": "incoming", "from_seat": 2, "to_seat": 1, "destination": "0:0",
			"started_at": START + 1200, "due_at": RETURN + 900}],
		"wars": {"war": {"status": "invited", "lead": "2", "invited": "1", "target": "4:0",
			"expires_at": int(invitation["at"]) + WarMap.INVITATION_SECONDS}},
		"chronicle": [arrival, invitation, old]}
	var before := {"now": START, "valley": true, "caravans": [
		{"request_id": "known", "origin": "4:4", "destination": "0:0", "due_at": START + 1800, "cargo": {"bois": 8}},
		{"request_id": "older", "origin": "4:4", "destination": "0:0", "due_at": START + 1000, "cargo": {"vivres": 4}},
	]}
	var result := Report.build(before, after, 8 * 3600)
	var ally := _rows(result, "alliee")
	_expect(ally.size() == 2 and ally.any(func(row: Dictionary) -> bool: return row["action"].get("target") == "war"),
		"Le bilan montre la caravane envoyée et la proposition de l’alliée, sans répéter une ancienne invitation")
	var arrivals := _rows(result, "caravanes")
	_expect(arrivals.size() == 2 and arrivals.all(func(row: Dictionary) -> bool: return "Aide reçue" in row["title"]),
		"Une livraison connue reste visible si elle a quitté le journal, sans répéter la livraison encore enregistrée")
	var refreshed := Report.refresh_invitations(result, after["wars"], "1", after["wars"]["war"]["expires_at"])
	_expect(_rows(refreshed, "alliee")[0]["title"] == Report.EXPIRED_INVITATION
		and _rows(refreshed, "alliee")[0]["action"]["label"] == "Voir la campagne",
		"Une invitation peut expirer entre l’enregistrement du bilan et sa consultation")


func _check_ally_raid_and_expiration() -> void:
	var invitation := _event("guerre", "Invitation à une expédition commune", "Col d’Aube")
	invitation["war_id"] = "expiree"
	var expired := _event("guerre", "Invitation expirée", "Col d’Aube", RETURN)
	expired["war_id"] = "expiree"
	var after := {"now": RETURN, "seat": "1", "valley": true, "places": {"4:0": "Col d’Aube"},
		"wars": {
			"expiree": {"status": "finished", "lead": "2", "invited": "1", "target": "4:0"},
			"raid": {"status": "marching", "lead": "bot", "defender": "2", "target": "4:0",
				"marches": [{"arrival_at": RETURN + 7200}]},
		}}
	var result := Report.build({"now": START}, after, RETURN - START, [invitation, expired])
	var threats := _rows(result, "menaces")
	_expect(threats.size() == 1 and threats[0]["title"] ==
		"Une armée marche vers Col d’Aube de votre alliée. Arrivée dans 2 h."
		and result["recommendation"]["target"] == "raid", "La marche chez l’alliée arrive en tête du bilan")
	var ally := _rows(result, "alliee")
	_expect(ally.size() == 1 and ally[0]["title"] == "L'invitation a expiré. Les troupes ont retrouvé leur cité."
		and ally[0]["action"]["label"] != "Voir l’invitation", "Une invitation expirée explique le retour des troupes")
	invitation.erase("war_id")
	after["wars"]["nouvelle"] = {"status": "invited", "lead": "2", "invited": "1", "target": "4:0",
		"expires_at": RETURN + WarMap.INVITATION_SECONDS}
	result = Report.build({"now": START}, after, RETURN - START, [invitation, expired])
	_expect(_rows(result, "alliee").size() == 1, "Une ancienne entrée sans identifiant ne renvoie pas à une nouvelle invitation")
	after["wars"]["siege"] = {"status": "besieging", "defender": "1", "target": "4:0"}
	result = Report.build({"now": START}, after, RETURN - START)
	_expect(result["recommendation"]["target"] == "siege" and _rows(result, "menaces").size() == 2,
		"Un siège en cours passe avant une marche, même lorsque l’alliée est menacée")


func _check_bourg_delivery() -> void:
	var event := _event("commerce", "Caravane arrivée · Bourg du Gué", "Ancien libellé.")
	event["delivery"] = {"request_id": "bourg-gue", "from_seat": 1, "to_seat": 2, "origin": "0:0",
		"destination": "1:1", "bourg": true, "delivered": {"vivres": 100}, "returned": {}}
	var after := {"now": RETURN, "valley": true, "seat": "2",
		"cities": {"0:0": {"name": "Pandagart", "seat": "1"}, "1:1": {"name": "Bourg du Gué", "seat": "2"}}}
	var result := Report.build({"now": START}, after, RETURN - START, [event])
	var rows := _rows(result, "caravanes")
	_expect(rows.size() == 1 and rows[0]["detail"] == "Pandagart a livré 100 vivres au Bourg du Gué."
		and rows[0]["action"] == {"route": "bourg", "label": "Ouvrir le bourg", "target": "1:1"},
		"Le bilan ouvre le bourg reçu dans l’événement de livraison")
	var known := {"request_id": "bourg-gue", "from_seat": 1, "to_seat": 2, "origin": "0:0",
		"destination": "1:1", "due_at": START + 1800, "cargo": {"vivres": 100}}
	result = Report.build({"now": START, "caravans": [known]}, after, RETURN - START)
	rows = _rows(result, "caravanes")
	_expect(rows.size() == 1 and rows[0]["action"]["target"] == "1:1" and rows[0]["action"]["route"] == "bourg",
		"Le bilan garde le lien du bourg si l’événement de livraison a quitté le journal")


func _check_sections() -> void:
	var before := {"now": START, "resources": {"bois": 5}}
	var after := {"now": RETURN, "seat": "1", "resources": {"bois": 20},
		"cities": {"1:1": {"name": "Clairval", "seat": "1", "reserve_seconds": 900}},
		"places": {"3:1": "Col d’Aube"},
		"wars": {"raid": {"status": "marching", "lead": "bot", "defender": "1", "target": "3:1"}},
		"objectives": [{"title": "Récolte du jour", "action": {"label": "Réclamer", "route": "objective", "target": "harvest"}}]}
	var result := Report.build(before, after, 8 * 3600,
		[_event("cité", "Amélioration · Serre"), _event("combat", "Défaite · Col d’Aube")])
	_expect(_sections(result) == ["menaces", "combats", "objectifs", "chantiers", "ressources"],
		"Les menaces, défaites et objectifs à réclamer précèdent la progression et les ressources")
	var threats := _rows(result, "menaces")
	_expect(threats.size() == 2 and threats[0]["action"].get("target") == "raid"
		and threats[1]["action"].get("target") == "1:1", "La marche ennemie précède le risque de pénurie au bourg")
	_expect(result.get("recommendation", {}).get("target") == "raid", "Une seule action est conseillée, celle de la menace prioritaire")


func _check_valley_checkpoint() -> void:
	var folder := "user://absence-report-%s" % Time.get_ticks_usec()
	var key := Tracker.valley_key({"address": "vallee.local", "port": 18910, "seat": 1})
	var tracker := Tracker.new()
	tracker.valley(folder, key, {"now": START, "resources": {"bois": 8}}, START, [])
	_expect(not tracker.pending, "La première visite en vallée établit le point de comparaison")
	tracker = Tracker.new()
	tracker.valley(folder, key, {"now": RETURN, "resources": {"bois": 15}}, RETURN, [])
	_expect(tracker.pending and tracker.last_report.get("gains") == {"bois": 7},
		"Une réouverture compare les ressources au dernier instantané du même siège")
	tracker = Tracker.new()
	tracker.valley(folder, key, {"now": RETURN + 30}, RETURN + 30, [])
	_expect(not tracker.pending and tracker.last_report.get("gains") == {"bois": 7},
		"Une visite courte conserve le bilan de vallée pour la chronique")
	var other := Tracker.valley_key({"address": "vallee.local", "port": 18910, "seat": 2})
	tracker.valley(folder, other, {"now": RETURN + 30}, RETURN + 30, [])
	_expect(not tracker.pending and tracker.last_report.is_empty(), "Deux sièges conservent leurs propres bilans")
	DirAccess.remove_absolute(folder.path_join(Tracker.VALLEY_FILE))
	DirAccess.remove_absolute(folder)


func _event(category: String, title: String, detail := "", at := START + 1800) -> Dictionary:
	return {"category": category, "title": title, "detail": detail, "at": at}


func _sections(report: Dictionary) -> Array:
	return report.get("sections", []).map(func(section: Dictionary) -> String: return section["id"])


func _rows(report: Dictionary, id: String) -> Array:
	for section: Dictionary in report.get("sections", []):
		if section["id"] == id:
			return section["rows"]
	return []


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)
