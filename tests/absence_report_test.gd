extends "res://tests/support/muted_scene_tree.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const START := 1_800_000_000
const RETURN := START + 8 * 3600
const Report = preload("res://scripts/absence_report.gd")
const Tracker = preload("res://scripts/absence_tracker.gd")
const WarMap = preload("res://scripts/war_map.gd")
const World = preload("res://scripts/world.gd")
const Game = preload("res://main.tscn")
const GameValley = preload("res://scripts/game_valley.gd")
const Goals = preload("res://scripts/academy_goals.gd")
const Daily = preload("res://scripts/daily_goals.gd")
const Project = preload("res://scripts/valley_project.gd")
const Store = preload("res://scripts/world_store.gd")
const Territory = preload("res://scripts/territory.gd")
const Strategy = preload("res://scripts/strategy.gd")

class TestGame extends "res://scripts/game.gd":
	var wall: int

	func _wall_timestamp() -> int:
		return wall

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.content_scale_size = Vector2i(390, 844)
	root.size = Vector2i(390, 844)
	_check_duration()
	_check_population_change()
	_check_grouped_primes()
	_check_solo_report()
	_check_completed_projects_and_shortage()
	_check_defeat()
	_check_battle_links()
	_check_ally()
	_check_ally_raid_and_expiration()
	_check_bourg_delivery()
	_check_sections()
	_check_valley_checkpoint()
	for carried in [false, true]:
		await _check_goal_reward(false, carried)
		await _check_goal_reward(true, carried)
	_check_council_and_project()
	await create_timer(0.25).timeout
	if failures == 0:
		print("OK — durée réelle, chantiers, pénuries, combats, alliée et priorités du bilan d’absence")
	quit(failures)


func _check_population_change() -> void:
	var city := World.new(START)
	var atlas := Territory.map_state(city)
	var before := Tracker.snapshot(city, atlas, "1")
	city.advance_to(RETURN)
	city.population += 2_000
	var after := Tracker.snapshot(city, atlas, "1")
	var section := _rows(Report.build(before, after, RETURN - START), "population")
	_expect(section.size() == 1 and section[0]["title"] == "Population en hausse"
		and section[0]["detail"] == "+2 000 · 6 000 habitants au retour",
		"Le bilan montre la variation d’habitants et la population totale au retour")


func _check_grouped_primes() -> void:
	var objectives := []
	for id in ["bois", "herbes"]:
		objectives.append({"earned_id": "1/" + id, "title": "Prime à récupérer",
			"detail": Daily.CATALOG[id]["label"], "action": {"label": "Voir cette prime",
				"route": "objective", "target": id, "earned_id": "1/" + id}})
	var before := {"now": START, "objectives": [objectives[0]]}
	var after := {"now": RETURN, "objectives": objectives}
	var single := Report.build(before, after, RETURN - START)
	_expect(single["recommendation"]["label"] == "Récupérer la prime"
		and single["recommendation"].get("earned_id") == "1/herbes",
		"Une prime seule garde son lien précis, même si d’autres étaient déjà disponibles")
	var multiple := Report.build({"now": START}, after, RETURN - START)
	_expect(multiple["recommendation"]["label"] == "Récupérer 2 primes"
		and multiple["recommendation"].get("earned_id") == "1/bois"
		and _rows(multiple, "objectifs").size() == 2,
		"Le bilan recommande les deux primes sans perdre les événements ni le lien vers le Conseil")
	_expect(Report.refresh_saved_links(multiple)["recommendation"] == multiple["recommendation"],
		"La recommandation groupée se retrouve à la réouverture depuis la Chronique")


func _check_goal_reward(in_valley: bool, carried: bool) -> void:
	var zone := int(Time.get_time_zone_from_system()["bias"])
	var midnight := Daily.day_at(START, zone) * Daily.DAY - zone * 60
	var start := midnight - 600 if carried else midnight + 3600
	var end := start + 1200
	var day := Daily.day_at(start, zone)
	var city := CityFixture.established(start)
	Daily.open_day(city.academy_goals, day, 1, [])
	Goals.note(city, "bois", 199)
	Goals.note(city, "herbes", 120)
	var folder := "res://.godot/qa7-absence-%s" % Time.get_ticks_usec()
	var game = Game.instantiate()
	game.set_script(TestGame)
	game.save_folder = folder
	game.wall = start if in_valley else end
	if not in_valley:
		_expect(Store.new(folder).save(city, start), "P2-04 · La cité est sauvegardée avant l’absence")
	root.add_child(game)
	game.set_process(false)
	if in_valley:
		# L’appareil neuf commence le parcours d’Iris (plus d’accueil à nommer) ; ce bilan se lit hors tutoriel.
		game.tutorial.skip()
		var host := GameValley.new()
		host.territory_map = Territory.new_map(start, true)
		host._worlds = {1: city, 2: World.new(start)}
		game._valley.set_process(false)
		game._valley.connection_path = ""
		game._valley._profile = {"address": "vallee.local", "port": 18910, "seat": 1}
		game._valley.state = "connecting"
		var neighbor := {"seat": 2, "online": false, "level": 1}
		game._valley._deliver(city.snapshot(), neighbor, host.territory_map, host._empty_report(), {})
		game.wall = end
		var reports := host._advance_cities(end)
		game._valley._deliver(city.snapshot(), neighbor, host.territory_map, reports[1], {})
		host.free()
	var label := "%s, prime %s" % ["vallée" if in_valley else "solo", "reportée" if carried else "du jour"]
	var objective_id := "%s/bois" % day if carried else "bois"
	var rows := Goals.daily_rows(game.world)
	_expect(rows.any(func(row: Dictionary) -> bool: return row["id"] == objective_id and row["ready"]),
		"P2-04 · La progression rend la bonne prime réclamable · " + label)
	var report_rows := _rows(game.resume_report.last_report, "objectifs")
	var button: Button = game.chronicle.report_view._primary
	var ready: bool = (game.chronicle.report_view.visible and report_rows.size() == 1
		and report_rows[0]["title"] == "Prime à récupérer"
		and report_rows[0]["detail"].begins_with("Produisez 200 bois") and button.text == "Récupérer la prime")
	_expect(ready, "P2-04 · Le bilan présente la nouvelle prime et un accès au Conseil · " + label)
	if ready:
		button.pressed.emit()
		await process_frame
		await process_frame
		await process_frame
		var claimable: Button
		for claim: Button in game.shell.footer.find_children("*", "Button", true, false):
			if claim.text == "Réclamer" and claim.accessibility_name.begins_with("Produisez 200 bois"):
				claimable = claim
		_expect(game.view == "chronique" and game.goals._page == "daily" and claimable != null
			and not game.chronicle.report_view.visible, "P2-04 · Le bouton ouvre la page qui permet de réclamer · " + label)
		if claimable != null:
			_expect(game.shell.footer.get_global_rect().encloses(claimable.get_global_rect()),
				"Le Conseil affiche la commande fixe de la prime ciblée · " + label)
	game.free()
	for file in ["a.json", "b.json", Tracker.VALLEY_FILE]:
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


func _check_council_and_project() -> void:
	var city := World.new(START)
	var ally := World.new(START)
	var before := {"now": START, "chronicle": city.chronicle.duplicate()}
	Daily.open_day(city.academy_goals, 1, 1, [])
	city.now = START + 1
	_expect(Goals.perform(city, "academy_quest", ["visitor"])["ok"], "P3-01 · La quête de la visiteuse est terminée")
	var worlds := {1: city, 2: ally}
	Project.contribute(worlds, 1, START + 2, "Premier bourg ravitaillé.")
	var mentions := Project.contribute(worlds, 2, START + 3, "Second bourg ravitaillé.")
	var after := {"now": RETURN, "chronicle": city.chronicle, "valley": true}
	var result := Report.build(before, after, RETURN - START, [mentions[1]])
	var council := _rows(result, "conseil")
	var project := _rows(result, "projet")
	_expect(_rows(result, "formations").is_empty() and council.size() == 1
		and council[0]["title"] == "La visiteuse du soir" and council[0]["action"]["route"] == "objective",
		"P3-01 · La quête apparaît une fois et mène au Conseil")
	_expect(project.size() == 1 and project[0]["title"] == Project.REWARD
		and project[0]["action"]["route"] == "caravan",
		"P3-01 · La réussite du projet apparaît une fois et mène à la page de vallée")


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
	_expect(projects.size() == 2 and projects[0]["action"].get("target") == "futaie"
		and projects[0]["action"]["label"] == "Voir le camp de bûcherons",
		"Les deux chantiers apparaissent et celui de la cité (ancien titre « Futaie ») renvoie au camp de bûcherons")
	_expect(result.get("recommendation", {}).get("route") == "population",
		"La pénurie passe devant la relance d’un chantier")
	after["resources"]["vivres"] = 42
	var no_shortage := Report.build(before, after, 8 * 3600, [events[0]])
	_expect(no_shortage["recommendation"]["route"] != "construction",
		"Un chantier terminé sans amélioration accessible reste un lien de consultation")


func _check_defeat() -> void:
	var defeat := _event("combat", "Défaite · Bois des Lanternes", "0 survivants · 1 blessés rentrés · 0 morts")
	var result := Report.build({"now": START}, {
		"now": RETURN, "chronicle": [defeat], "battle_site": "foret"}, 8 * 3600, [defeat])
	var rows := _rows(result, "combats")
	_expect(rows.size() == 1 and rows[0]["title"] == defeat["title"]
		and rows[0]["detail"] == "0 combattant apte · 1 blessé · 0 mort"
		and rows[0]["action"]["label"] == "Voir le résultat des Lanternes",
		"Une défaite présente dans le journal et le rattrapage apparaît une fois, avec son issue")
	_expect(result.get("recommendation", {}).get("route") == "battle_result", "La défaite ouvre le résultat de combat")


func _check_battle_links() -> void:
	var folder := "res://.godot/qa-absence-combat-%s" % Time.get_ticks_usec()
	var city := CityFixture.established(START)
	Strategy.ensure(city)
	city.strategy_data["units"]["garde"] = 1
	city.strategy_data["heroes"]["flamme"] = true
	Strategy.select_hero(city, "flamme")
	var started := Strategy.start_battle(city, "foret", {"garde": 1})
	_expect(started["ok"], "Le combat des Lanternes est engagé avant l’absence")
	if not started["ok"]:
		return
	_expect(Store.new(folder).save(city, START), "Le combat est enregistré avant l’absence")
	var game = Game.instantiate()
	game.set_script(TestGame)
	game.save_folder = folder
	game.wall = RETURN
	root.add_child(game)
	game.set_process(false)
	var view = game.chronicle.report_view
	view._primary.pressed.emit()
	_expect(game.view == "expéditions" and Strategy.battle(game.world).has("report"),
		"Le bilan ouvre le résultat encore actif")
	_expect(Strategy.close_battle(game.world), "Le résultat actif peut être clôturé")
	game.navigate("chronique")
	var saved_report: Dictionary = game.resume_report.last_report
	var completed: Dictionary = _rows(saved_report, "combats")[0]["action"]
	var event_at: int = completed["at"]
	_expect(completed.get("result", {}).has("duration"), "Le bilan conserve les détails du résultat actif")
	# Ancien bilan dépourvu de date et de données de combat.
	var old_row: Dictionary = _rows(saved_report, "combats")[0]
	old_row["detail"] = "0 survivants · 1 blessés rentrés · 0 morts"
	old_row["action"] = {"route": "battle", "label": "Voir le combat", "target": "foret"}
	saved_report["recommendation"] = old_row["action"]
	game.chronicle.open_last_report()
	view._primary.pressed.emit()
	_expect(view.visible and game.view == "chronique" and Strategy.battle(game.world).is_empty(),
		"Après la clôture, le lien ouvre la fiche historique depuis la Chronique")
	var summary_found := false
	for label: Label in view.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and "combattant apte" in label.text and "1 blessé" in label.text:
			summary_found = true
	_expect(summary_found, "La fiche historique affiche les pertes de ce combat")
	view._primary.pressed.emit()
	game.world.strategy_data["last_battle_result"] = {
		"site": "foret", "at": event_at, "duration_seconds": 367, "reward": {}}
	view._primary.pressed.emit()
	_expect(view._duration.text.ends_with("6 min 07 s"), "Un résultat conservé enrichit le résumé d’un ancien bilan")
	game.free()
	for file in ["a.json", "b.json"]:
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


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
		"Une armée marche vers Col d’Aube, chez l’autre cité. Arrivée dans 2 h."
		and result["recommendation"]["target"] == "raid", "La marche chez l’autre cité arrive en tête du bilan")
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
		"destination": "1:1", "bourg": true, "delivered": {"vivres": 100_000}, "returned": {}}
	var after := {"now": RETURN, "valley": true, "seat": "2",
		"cities": {"0:0": {"name": "Pandagart", "seat": "1"}, "1:1": {"name": "Bourg du Gué", "seat": "2"}}}
	var result := Report.build({"now": START}, after, RETURN - START, [event])
	var rows := _rows(result, "caravanes")
	_expect(rows.size() == 1 and rows[0]["detail"] == "Pandagart a livré 100 000 repas au Bourg du Gué."
		and rows[0]["action"] == {"route": "bourg", "label": "Ouvrir le bourg", "target": "1:1"},
		"Le bilan ouvre le bourg reçu dans l’événement de livraison")
	var known := {"request_id": "bourg-gue", "from_seat": 1, "to_seat": 2, "origin": "0:0",
		"destination": "1:1", "due_at": START + 1800, "cargo": {"vivres": 100_000}}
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
