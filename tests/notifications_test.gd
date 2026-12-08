extends "res://tests/support/muted_scene_tree.gd"
## Notifications locales iOS : échéances, regroupement, heures calmes, plafond, fichier JSON et interrupteur.

const CityFixture = preload("res://tests/support/city_fixture.gd")
const Notifications = preload("res://scripts/notifications.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Progress = preload("res://scripts/hero_progress.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const World = preload("res://scripts/world.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Motion = preload("res://scripts/ui_motion.gd")
const Game = preload("res://main.tscn")
const Territory = preload("res://scripts/territory.gd")
const Commerce = preload("res://scripts/commerce.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")

## 2027-01-15 12:00:00 UTC : midi, hors des heures calmes en UTC.
const NOON := 1_800_014_400

var failures := 0
var _folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_folder = OS.get_user_data_dir().path_join("test-notifications-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_folder)
	_check_construction()
	_check_training_research_expedition()
	_check_study_rank()
	_check_fever()
	_check_caravans_and_stock()
	_check_unpaid_payroll()
	_check_interception()
	_check_valley_owner()
	_check_diplomacy_targets()
	_check_bot_letter()
	_check_quiet_hours()
	_check_grouping_and_cap()
	_check_json_round_trip()
	_check_switch_off()
	_check_device_state()
	await _check_game_file()
	_remove(_folder)
	if failures == 0:
		print("OK — échéances, regroupement, heures calmes, plafond, fichier JSON et interrupteur des notifications")
	quit(failures)


func _city(at := NOON) -> World:
	var city := CityFixture.established(at)
	Strategy.ensure(city)
	# Pas d’entrepôt plein parasite : production nulle sauf mention contraire.
	for site in ["futaie", "serre", "atelier"]:
		city.release_workers(site, int(city.worker_assignments().get(site, 0)))
	return city


func _check_unpaid_payroll() -> void:
	var city := _city()
	city.strategy_data["units"]["garde"] = 100
	city.resources["ecus"] = 2.0
	var pending := Notifications.deadlines(city, city.now, NOON)
	_expect(pending.size() == 1 and pending[0]["kind"] == "solde" and pending[0]["date"] == NOON + 86_400,
		"L’iPhone reçoit l’échéance du premier risque de désertion")
	city.resources["ecus"] = 100.0
	_expect(Notifications.deadlines(city, city.now, NOON).is_empty(),
		"Rétablir la réserve d’écus retire l’avis de désertion prévu")


func _check_construction() -> void:
	var city := _city()
	city.resources.merge({"bois": 5000.0, "herbes": 5000.0, "cristaux": 500.0, "pierre": 500.0, "ecus": 500.0}, true)
	city.levels["futaie"] = 0
	_expect(city.start_upgrade("futaie"), "Le chantier du Camp de bûcherons démarre")
	# Le Camp de bûcherons se construit en 45 s : trop court pour être annoncé, le joueur la verra en jeu.
	_expect(Notifications.deadlines(city, city.now, NOON).is_empty(), "Une échéance de moins d’une minute n’est pas annoncée")
	city.jobs["construction"]["end"] = city.now + 1800
	var events := Notifications.deadlines(city, city.now, NOON)
	_expect(events.size() == 1 and events[0]["kind"] == "chantier" and int(events[0]["date"]) == NOON + 1800, "La date absolue suit la fin du chantier")
	_expect(events[0]["titre"] == "Le Camp de bûcherons est terminé", "Le titre annonce le Camp de bûcherons terminé : %s" % events[0]["titre"])
	_expect(events[0]["id"] == "chantier.futaie.1", "L’identifiant est stable : %s" % events[0]["id"])
	# Temps accéléré (PC) : 10 secondes de partie par seconde réelle.
	events = Notifications.deadlines(city, city.now, NOON, 10)
	_expect(int(events[0]["date"]) == NOON + 180, "La vitesse de la partie convertit l’échéance en heure réelle")
	city.jobs.erase("construction")
	city.levels["futaie"] = 2
	_expect(city.start_upgrade("futaie"), "L’amélioration du Camp de bûcherons démarre")
	events = Notifications.deadlines(city, city.now, NOON)
	_expect(events[0]["titre"] == "Le Camp de bûcherons passe au niveau 3" and events[0]["id"] == "chantier.futaie.3",
		"Une amélioration annonce le niveau atteint : %s" % events[0]["titre"])
	_expect(Notifications.long_construction(city), "Un chantier de plus de 10 minutes fait demander l’autorisation")
	city.jobs["construction"]["end"] = int(city.jobs["construction"]["start"]) + 300
	_expect(not Notifications.long_construction(city), "Un chantier court ne fait rien demander")
	# Au-delà du rattrapage hors ligne solo (24 h), l’échéance ne serait pas tenue.
	city.jobs["construction"]["end"] = city.now + 30 * 3600
	_expect(Notifications.deadlines(city, city.now, NOON).is_empty(), "Une échéance au-delà de 24 h n’est pas annoncée en solo")
	city.levels["academie"] = 2
	city.levels["serre"] = 2
	_expect(city.start_upgrade("serre"), "La serre utilise la deuxième file")
	events = Notifications.deadlines(city, city.now, NOON, 1, {}, 2 * 86_400)
	var ids := events.map(func(event: Dictionary) -> String: return event["id"])
	_expect(ids.has("chantier.futaie.3") and ids.has("chantier.serre.3"), "Chaque chantier a sa notification de fin")


func _check_training_research_expedition() -> void:
	var city := _city()
	city.jobs["formation"] = {"id": "mage", "start": city.now, "end": city.now + 900}
	city.jobs["expédition"] = {"id": "foret", "start": city.now, "end": city.now + 2400}
	city._research = {"id": "manoeuvres_de_place", "start": city.now, "end": city.now + 3600}
	city.strategy_data["training"].append({"kind": "hero", "id": "flamme", "quantity": 1, "started_at": city.now,
		"due_at": city.now + 600})
	city.strategy_data["training"].append({"kind": "unit", "id": "garde", "quantity": 4, "started_at": city.now,
		"due_at": city.now + 1200})
	var events := Notifications.deadlines(city, city.now, NOON)
	var titles := events.map(func(event: Dictionary) -> String: return event["titre"])
	_expect(titles == ["Maëlys a fini sa formation", "Un mage a fini sa formation", "Une troupe est prête",
		"Vos mages sont de retour", "Recherche terminée"], "Formations, expédition et recherche dans l’ordre : %s" % [titles])
	_expect(String(events[2]["texte"]).begins_with("4 × Garde rejoignent"), "La troupe annonce son effectif")
	_expect(String(events[4]["texte"]).contains("Manœuvres de la place"), "La recherche est nommée")
	_expect(String(events[3]["texte"]).begins_with("Bois des Lanternes"), "L’expédition nomme son lieu")
	_expect(int(events[1]["date"]) == NOON + 900 and int(events[4]["date"]) == NOON + 3600, "Chaque échéance garde sa date")


## Un héros à l’étude : son passage de rang est annoncé à sa date exacte (l’étude avance à rythme fixe).
func _check_study_rank() -> void:
	var city := _city()
	city.strategy_data["heroes"]["runes"] = true
	Strategy.ensure(city)
	var almost := Progress.xp_for(5) - 3
	city.strategy_data[Strategy.PROGRESS_KEY]["runes"]["xp"] = almost
	Strategy.ensure(city)
	_expect(Strategy.start_study(city, "runes")["ok"], "Étude · Orren entre dans la salle d’étude")
	var events := Notifications.deadlines(city, city.now, NOON)
	var rank := events.filter(func(event: Dictionary) -> bool: return event["kind"] == "etude")
	_expect(rank.size() == 1 and rank[0]["titre"] == "Orren atteint le rang I"
		and int(rank[0]["date"]) == NOON + 3 * Progress.STUDY_SECONDS_PER_XP and rank[0]["id"] == "etude.runes.rang1",
		"Étude · le passage au rang I est annoncé à son échéance : %s" % [rank])
	Strategy.recall_study(city, "runes")
	_expect(Notifications.deadlines(city, city.now, NOON).all(func(event: Dictionary) -> bool: return event["kind"] != "etude"),
		"Étude · un héros rappelé n’annonce plus de rang")


## Routes commerciales : seule la caravane qui sera prise est annoncée (tirage et combat déterministes,
## Commerce.forecast) ; une escorte assez forte la sauve et l’annonce disparaît.
func _check_interception() -> void:
	var city := _city()
	city.lots["porte"] = "marche"
	city.lot_levels["porte"] = 2
	var opened := Actions.perform(city, "commerce", ["ouvrir", "-12:10"])
	var atlas := Territory.map_state(city)
	var id: String = opened.get("route_id", "")
	_expect(opened["ok"], "Interception · route vers Haut-Regain")
	if id.is_empty():
		return
	var route: Dictionary = atlas[Commerce.KEY]["routes"][id]
	var danger := Commerce.risk(atlas, "1", route["path"], city.now)
	var due := int(route["trip_due_at"])
	while Commerce.roll_for(id, due) >= float(danger["total"]):
		due += 1
	route["trip_due_at"] = due
	var lost := Notifications.deadlines(city, city.now, NOON).filter(func(event: Dictionary) -> bool: return event["kind"] == "interception")
	_expect(lost.size() == 1 and int(lost[0]["date"]) == NOON + due - city.now and lost[0]["titre"] == "Caravane interceptée"
		and String(lost[0]["texte"]).contains(String(atlas["kingdoms"]["-12:10"]["name"])) and String(lost[0]["texte"]).contains("reprend dans " + Notifications.Format.duration(Commerce.HALT_SECONDS)),
		"Interception · la caravane qui sera prise est annoncée à son retour : %s" % [lost])
	# Armées de masse (P2) : 400 gardes, comme 40 avant.
	city.strategy_data["units"]["garde"] = 400
	_expect(Actions.perform(city, "commerce", ["escorte", id, {"garde": 400}])["ok"]
		and Notifications.deadlines(city, city.now, NOON).all(func(event: Dictionary) -> bool: return event["kind"] != "interception"),
		"Interception · une escorte qui repoussera les pillards retire l’annonce")


func _check_caravans_and_stock() -> void:
	var city := _city()
	# Les routes commerciales tournent en boucle : leurs retours ne sont pas annoncés.
	city.lots["porte"] = "marche"
	city.lot_levels["porte"] = 1
	_expect(Actions.perform(city, "commerce", ["ouvrir", "2:-2"])["ok"] and Notifications.deadlines(city, city.now, NOON).is_empty(),
		"Une route commerciale n’ajoute aucune notification")
	# Production de bois connue : l’entrepôt se remplit dans 2 h.
	city.assign_workers("futaie", city.worker_slots("futaie"))
	var rate := float(city.production_rates(true)["bois"])
	city.resources["bois"] = city.storage_capacity("bois") - rate * 2
	for id in ["herbes", "pierre", "cristaux", "ecus"]:
		city.resources[id] = float(city.storage_capacity(id))
	var events := Notifications.deadlines(city, city.now, NOON)
	_expect(events.size() == 1 and events[0]["kind"] == "entrepot" and absi(int(events[0]["date"]) - (NOON + 7200)) <= 1,
		"L’entrepôt de bois plein est prévu dans 2 h")
	_expect(String(events[0]["texte"]).begins_with("Le bois atteint la limite"), "Le texte nomme la ressource : %s" % events[0]["texte"])
	city.resources["bois"] = 0.0
	_expect(Notifications.deadlines(city, city.now, NOON).is_empty(), "Un entrepôt loin d’être plein n’est pas annoncé")


func _check_valley_owner() -> void:
	var city := _city()
	city.now = NOON - 30
	var routes := [
		{"request_id": "a", "from_seat": 2, "to_seat": 1, "destination": "c2", "due_at": NOON + 600, "cargo": {}},
		{"request_id": "b", "from_seat": 1, "to_seat": 2, "destination": "c2", "due_at": NOON + 900, "cargo": {}},
		{"request_id": "c", "from_seat": 1, "to_seat": 2, "destination": "c1", "due_at": NOON + 900, "cargo": {},
			"returning": true},
	]
	var cities := {"c1": {"name": "Pandagart"}, "c2": {"name": "Lunargent"}}
	var events := Notifications.deadlines(city, NOON, NOON, 1, {"seat": 1, "routes": routes, "cities": cities})
	_expect(events.size() == 1 and events[0]["id"] == "caravane.vallee.b" and events[0]["texte"].contains("Lunargent"),
		"En vallée, seule la caravane envoyée par ce joueur est annoncée")
	_expect(Notifications.deadlines(city, NOON, NOON, 1, {"seat": 0, "routes": routes, "cities": cities}).is_empty(),
		"Sans siège connu, aucune caravane de la vallée n’est annoncée")
	_expect(Notifications.deadlines(null, NOON, NOON).is_empty(), "Sans partie, rien n’est annoncé")


func _check_quiet_hours() -> void:
	var at_23 := NOON + 11 * 3600
	var at_3 := NOON + 15 * 3600
	var next_8 := NOON + 20 * 3600
	_expect(Notifications.quiet_shift(at_23, 0) == next_8, "23 h est décalé au lendemain 8 h")
	_expect(Notifications.quiet_shift(NOON + 10 * 3600, 0) == next_8, "22 h pile est décalé au lendemain 8 h")
	_expect(Notifications.quiet_shift(NOON - 4 * 3600 - 1, 0) == NOON - 4 * 3600, "7 h 59 est décalé à 8 h")
	_expect(Notifications.quiet_shift(at_3, 0) == next_8, "3 h est décalé à 8 h")
	_expect(Notifications.quiet_shift(NOON, 0) == NOON, "Midi n’est pas décalé")
	_expect(Notifications.quiet_shift(NOON + 10 * 3600 - 1, 0) == NOON + 10 * 3600 - 1, "21 h 59 n’est pas décalé")
	# Paris en hiver (UTC+1) : 21 h 30 UTC = 22 h 30 locale, décalée à 8 h locale = 7 h UTC.
	_expect(Notifications.quiet_shift(NOON + 9 * 3600 + 1800, 60) == NOON + 19 * 3600, "Les heures calmes suivent l’heure de l’appareil")
	var arranged := Notifications.arrange(_one(_event("x", at_23)), 0)
	_expect(int(arranged[0]["date"]) == next_8, "Les notifications des heures calmes sonnent à 8 h")


func _check_grouping_and_cap() -> void:
	var events: Array[Dictionary] = [
		_event("a", NOON + 600, "chantier"), _event("b", NOON + 700, "chantier"), _event("c", NOON + 880, "chantier"),
		_event("d", NOON + 3600, "formation"), _event("e", NOON + 3700, "caravane"),
	]
	var arranged := Notifications.arrange(events, 0)
	_expect(arranged.size() == 2, "Les échéances à moins de 5 min sont regroupées")
	_expect(arranged[0]["titre"] == "3 chantiers sont terminés" and int(arranged[0]["date"]) == NOON + 880,
		"Le groupe annonce 3 chantiers quand le dernier est terminé : %s" % arranged[0]["titre"])
	_expect(arranged[1]["titre"] == "2 travaux sont terminés", "Un groupe mêlé reste lisible : %s" % arranged[1]["titre"])
	var many: Array[Dictionary] = []
	for index in 10:
		many.append(_event("n%d" % index, NOON + 3600 + index * 1800))
	arranged = Notifications.arrange(many, 0)
	_expect(arranged.size() == 6 and arranged[0]["id"] == "n0" and arranged[5]["id"] == "n5",
		"Au plus 6 notifications, les plus proches d’abord")
	var night: Array[Dictionary] = [_event("p", NOON + 11 * 3600), _event("q", NOON + 15 * 3600)]
	arranged = Notifications.arrange(night, 0)
	_expect(arranged.size() == 1 and arranged[0]["titre"].begins_with("2 "), "Les notifications de la nuit sonnent ensemble à 8 h")


func _check_json_round_trip() -> void:
	var path := _folder.path_join(Notifications.FILE)
	var events := Notifications.arrange(_one(_event("x", NOON + 1200, "chantier", "La Futaie est terminée")), 0)
	var doc := Notifications.document(events, true, true, NOON)
	_expect(Notifications.write(path, doc), "Le fichier des notifications est écrit")
	var read := Notifications.read(path)
	var items: Array = read.get("notifications", [])
	_expect(read.get("actives") == true and read.get("demander_autorisation") == true and items.size() == 1,
		"Le fichier relu garde l’état et la demande d’autorisation")
	_expect(items[0]["id"] == "pandagart.x" and int(items[0]["date"]) == NOON + 1200
		and items[0]["titre"] == "La Futaie est terminée" and items[0]["texte"] == "texte",
		"Chaque notification garde son identifiant stable, sa date absolue, son titre et son texte")
	var stamp := FileAccess.get_modified_time(path)
	var jitter := Notifications.document(Notifications.arrange(_one(_event("x", NOON + 1201, "chantier",
		"La Futaie est terminée")), 0), true, true, NOON + 15)
	_expect(Notifications.same(read, jitter) and Notifications.write(path, jitter)
		and FileAccess.get_modified_time(path) == stamp and int(Notifications.read(path)["notifications"][0]["date"]) == NOON + 1200,
		"Une seconde d’écart ne réécrit pas le fichier")
	_expect(not FileAccess.file_exists(path + ".tmp"), "Le fichier temporaire est remplacé atomiquement")


func _check_switch_off() -> void:
	var doc := Notifications.document(_one(_event("x", NOON + 1200)), false, true, NOON)
	_expect(doc["notifications"].is_empty() and doc["actives"] == false and doc["demander_autorisation"] == false,
		"Interrupteur coupé : liste vide et aucune demande d’autorisation")
	var settings := Notifications.Settings.new(_folder)
	_expect(settings.enabled and not settings.ask_permission, "Par défaut, les notifications sont actives")
	settings.enabled = false
	settings.ask_permission = true
	_expect(settings.save(), "Les réglages des notifications s’enregistrent")
	var reloaded := Notifications.Settings.new(_folder)
	_expect(not reloaded.enabled and reloaded.ask_permission, "L’interrupteur coupé est retrouvé au lancement suivant")
	DirAccess.remove_absolute(_folder.path_join(Notifications.SETTINGS_FILE))


func _check_device_state() -> void:
	_expect(Motion.Transition.parse_device_state('{"economie_energie": true, "reduire_animations": false, "x": 1}')
		== {"economie_energie": true, "reduire_animations": false}, "L’état de l’appareil garde les deux booléens connus")
	_expect(Motion.Transition.parse_device_state("pas du json").is_empty(), "Un fichier illisible est ignoré")
	var path := _folder.path_join("appareil-ios.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string('{"economie_energie": true, "reduire_animations": true}')
	file.close()
	Motion.Transition.set_device_state_path(path)
	_expect(Motion.power_saving(), "Le fichier du plugin PandagartEnergie active l’économie d’énergie")
	if DisplayServer.accessibility_should_reduce_animation() < 0:
		_expect(Motion.Transition.system_preference() == 1, "Le fichier du plugin transmet « Réduire les animations »")
	Motion.Transition.set_device_state_path()
	_expect(not Motion.power_saving(), "Sans plugin (PC), l’économie d’énergie reste désactivée")
	DirAccess.remove_absolute(path)


func _check_game_file() -> void:
	root.content_scale_size = Vector2i(390, 844)
	root.size = Vector2i(390, 844)
	var folder := _folder.path_join("partie")
	DirAccess.make_dir_recursive_absolute(folder)
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	var path := folder.path_join(Notifications.FILE)
	_expect(FileAccess.file_exists(path), "La partie écrit user://notifications.json dès l’enregistrement")
	var world: World = game.world
	world.resources.merge({"bois": 5000.0, "herbes": 5000.0, "cristaux": 500.0, "pierre": 500.0, "ecus": 500.0}, true)
	world.jobs.erase("construction")
	world.jobs["construction"] = {"id": "academie", "start": world.now, "end": world.now + 1500}
	_expect(game.sync_notifications(), "Le fichier est réécrit après un changement")
	var doc := Notifications.read(path)
	var ids: Array = doc.get("notifications", []).map(func(item: Dictionary) -> String: return item["id"])
	_expect(doc.get("actives") == true and "pandagart.chantier.academie.2" in ids,
		"Le chantier de l’Académie figure dans le fichier : %s" % [ids])
	_expect(doc.get("demander_autorisation") == true, "Le premier chantier de plus de 10 minutes demande l’autorisation")
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_expect(Notifications.read(path).get("notifications", []).size() == ids.size(), "Le passage en arrière-plan réécrit le fichier")
	game.settings.open()
	await process_frame
	var toggle := game.settings.find_child("InterrupteurNotifications", true, false) as CheckButton
	_expect(toggle != null and toggle.button_pressed, "L’écran Réglages montre l’interrupteur Notifications")
	if toggle != null:
		toggle.button_pressed = false
		doc = Notifications.read(path)
		_expect(doc.get("actives") == false and doc.get("notifications", [1]).is_empty(),
			"Couper l’interrupteur vide la liste des notifications")
		_expect(not Notifications.Settings.new(folder).enabled, "L’interrupteur coupé est enregistré")
	game.settings.close()
	var atlas: Dictionary = game.territory_map()
	var nation: String = atlas["kingdoms"].keys()[0]
	var tap := FileAccess.open(folder.path_join(Notifications.OPEN_FILE), FileAccess.WRITE)
	tap.store_string(JSON.stringify({"nation": nation}))
	tap.close()
	_expect(game._open_diplomacy_notification() and game.view == "diplomatie" and game.diplomacy.selected_nation == nation,
		"Un appui sur la notification ouvre la bonne nation dans Diplomatie")
	_expect(not game._open_diplomacy_notification(), "Le lien de la notification n’est consommé qu’une fois")
	game.free()
	await process_frame
	_remove(folder)


func _check_diplomacy_targets() -> void:
	var city := _city()
	var atlas := Territory.new_map(NOON, true)
	var enemy: String = atlas["kingdoms"].keys()[0]
	Diplomacy.declare(atlas, "1", enemy, NOON)
	var events := Notifications.deadlines(city, NOON, NOON, 1, {"atlas": atlas, "seat": 1})
	var war: Array = events.filter(func(event: Dictionary) -> bool: return event["kind"] == "guerre")
	var items: Array = Notifications.document(war, true, true, NOON)["notifications"]
	_expect(items.size() == 1 and items[0].get("diplomacy") == {"nation": enemy},
		"La notification de fin de préavis conserve l’identifiant de la nation")
	var other: String = atlas["kingdoms"].keys()[1]
	Diplomacy.declare(atlas, other, "1", NOON)
	events = Notifications.deadlines(city, NOON, NOON, 1, {"atlas": atlas, "seat": 1})
	war = Notifications.arrange(events.filter(func(event: Dictionary) -> bool: return event["kind"] == "guerre"), 0)
	_expect(war.size() == 2, "Deux alertes simultanées visant des nations différentes gardent chacune leur lien")


func _one(event: Dictionary) -> Array[Dictionary]:
	var events: Array[Dictionary] = [event]
	return events


func _event(id: String, date: int, kind := "chantier", title := "") -> Dictionary:
	return {"kind": kind, "id": id, "date": date, "titre": title if not title.is_empty() else id, "texte": "texte"}


func _remove(folder: String) -> void:
	for directory in DirAccess.get_directories_at(folder):
		_remove(folder.path_join(directory))
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)


## Fièvre d’un bourg (hero_events.gd) : annoncée à son début, puis rappelée trois heures avant sa fin tant
## que les herbes ne sont pas parties.
func _check_fever() -> void:
	var city := _city()
	Strategy.ensure(city)
	city.strategy_data[HeroEvents.KEY] = {"caravans": 0, "earned": {}, "joined": {}, "fever": {"status": "scheduled",
		"city": "1:1", "name": "", "at": NOON + 7200, "deadline": NOON + 7200 + HeroEvents.FEVER_SECONDS, "attempt": 0}}
	var fever := Notifications.deadlines(city, city.now, NOON).filter(func(event: Dictionary) -> bool:
		return event["kind"] == "fievre")
	_expect(fever.size() == 1 and int(fever[0]["date"]) == NOON + 7200 and fever[0]["titre"] == "Une fièvre frappe un de vos bourgs",
		"Fièvre · la notification prévient au début de la fièvre : %s" % [fever])
	var saved: Dictionary = city.strategy_data[HeroEvents.KEY]["fever"]
	saved.merge({"status": "active", "name": "Bourg du Gué", "at": NOON - 3600,
		"deadline": NOON - 3600 + HeroEvents.FEVER_SECONDS}, true)
	fever = Notifications.deadlines(city, city.now, NOON).filter(func(event: Dictionary) -> bool: return event["kind"] == "fievre")
	_expect(fever.size() == 1 and fever[0]["titre"] == "La fièvre gagne le Bourg du Gué"
		and int(fever[0]["date"]) == int(saved["deadline"]) - Notifications.FEVER_REMINDER,
		"Fièvre · un rappel tombe trois heures avant la fin : %s" % [fever])
	saved["remedy"] = {"sent_at": NOON, "arrives_at": NOON + 90}
	_expect(Notifications.deadlines(city, city.now, NOON).all(func(event: Dictionary) -> bool: return event["kind"] != "fievre"),
		"Fièvre · plus de rappel une fois les herbes parties")


func _check_bot_letter() -> void:
	var world := _city()
	var other := _city()
	var entry := world.record("guerre", "Message de Clairval", "Nos gens espèrent la paix.")
	entry["diplomacy"] = {"nation": "-3:0"}
	entry["bot_message"] = "peace"
	var letters := Notifications.deadlines(world, world.now, NOON).filter(func(row: Dictionary) -> bool:
		return row["kind"] == "lettre")
	_expect(letters.size() == 1 and letters[0].get("diplomacy") == {"nation": "-3:0"}
		and letters[0]["texte"] == entry["detail"], "La lettre reçue donne une notification qui ouvre la fiche")
	_expect(not Notifications.deadlines(other, other.now, NOON).any(func(row: Dictionary) -> bool:
		return row["kind"] == "lettre"), "Un autre siège ne reçoit pas cette notification")
