extends "res://tests/support/ui_test.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const World = preload("res://scripts/world.gd")
const Game = preload("res://main.tscn")
const Territory = preload("res://scripts/territory.gd")
const GameValley = preload("res://scripts/game_valley.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Store = preload("res://scripts/world_store.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const Daily = preload("res://scripts/daily_goals.gd")
const ChronicleQuests = preload("res://scripts/chronicle_quests.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const StoryQuests = preload("res://scripts/story_quests.gd")
const START := 1_800_000_000
const DAY := 86_400


func _run() -> void:
	var goals := load("res://scripts/academy_goals.gd") as GDScript
	if goals == null:
		_expect(false, "Le suivi de l’Académie est disponible")
		quit(1)
		return
	_test_daily(goals)
	_test_expired_daily_reward(goals)
	_test_action_progress(goals)
	_test_midnight_progress(goals)
	_test_valley_reward_rollover(goals)
	_test_valley_caravan(goals)
	_test_quests_and_title(goals)
	_test_research_floor(goals)
	_test_chronicle_quests(goals)
	_test_legacy_journal()
	await _test_screen(goals)
	await _finish("objectifs, quêtes, Grand Maître et durée minimale", [])


func _test_daily(goals: GDScript) -> void:
	var city := World.new(START)
	var twin := World.new(START)
	var atlas := Territory.new_map(START, true)
	goals.sync(city, 200, atlas, "1")
	goals.sync(twin, 200, atlas, "1")
	var cards: Array = goals.daily_rows(city)
	_expect(cards.size() == 3 and cards == goals.daily_rows(twin), "Trois objectifs déterministes pour la même cité et le même jour")
	var ally := World.new(START)
	goals.sync(ally, 200, atlas, "2")
	_expect(goals.state(city)["seed"] != goals.state(ally)["seed"], "Les sièges de la vallée ont des graines distinctes")
	var legacy := World.new(START)
	var old_save := legacy.snapshot()
	old_save["chronicle"][0].erase("id")
	_expect(legacy.restore(old_save) and World.is_foundation(legacy.chronicle[0]), "La fondation des anciennes sauvegardes reste reconnue")
	var localized := legacy.snapshot()
	localized["chronicle"][0]["title"] = "Fondation de Lunargent"
	localized["now"] += 60
	_expect(legacy.restore(localized), "Un libellé de fondation associé à son identifiant se recharge")
	goals.sync(legacy, 200, atlas, "2")
	_expect(goals.state(legacy)["seed"] == goals.state(ally)["seed"], "L’identifiant de fondation conserve la graine de Lunargent")
	if cards.is_empty():
		return
	var card: Dictionary = cards[0]
	_expect(not Actions.perform(city, "goal_claim", [card["id"], "200"])["ok"], "Un objectif incomplet ne paie rien")
	goals.note(city, card["event"], card["target"])
	var good: String = card["good"]
	var before: float = city.resources[good]
	_expect(goals.has_reward(city) and Actions.perform(city, "goal_claim", [card["id"], "200"])["ok"],
		"La récompense devient réclamable")
	_expect(city.resources[good] == before + card["amount"], "La récompense est créditée une fois")
	_expect(not Actions.perform(city, "goal_claim", [card["id"], "200"])["ok"] and not goals.has_reward(city),
		"Une seconde réclamation est refusée")
	var other: Dictionary = cards[1]
	goals.note(city, other["event"], other["target"])
	goals.note(city, cards[2]["event"], cards[2]["target"] / 2.0)
	var saved_rows: Array = goals.daily_rows(city)
	_expect(Store.new(_test_folder).save(city), "La sauvegarde contient le tirage et les récompenses")
	var restored: World = Store.new(_test_folder).load_world(START + 7 * DAY)
	_expect(goals.daily_rows(restored) == saved_rows and goals.has_reward(restored),
		"Le tirage, la progression partielle et la réclamation survivent au chargement")
	goals.sync(restored, 203, atlas, "1")
	var retained: Array = goals.daily_rows(restored)
	_expect(retained.size() == 4 and retained[3]["ready"] and goals.has_reward(restored),
		"Seule la prime terminée non réclamée reste disponible après une absence")
	var after_rollover := World.new(START)
	_expect(after_rollover.restore(JSON.parse_string(JSON.stringify(restored.snapshot()))),
		"Les primes reportées survivent à la sauvegarde")
	_expect(Actions.perform(after_rollover, "goal_claim", [other["id"], "200"])["ok"]
		and not Actions.perform(after_rollover, "goal_claim", [other["id"], "200"])["ok"]
		and not Actions.perform(ally, "goal_claim", [other["id"], "200"])["ok"],
		"Une prime est réclamable une seule fois par cité, date et objectif")
	if retained.size() == 4:
		_expect(Actions.perform(restored, "goal_claim", [retained[3]["id"], "203"])["ok"],
			"Le tableau peut réclamer une prime datée avec le jour courant")
	goals.sync(restored, 207, atlas, "1")
	goals.sync(restored, 206, atlas, "1")
	_expect(goals.state(restored)["day"] == 207, "Un recul d’horloge ne rouvre aucun jour")
	_expect(Daily.day_at(DAY - 3601, 60) == 0 and Daily.day_at(DAY - 3600, 60) == 1,
		"Le tirage change à minuit local")
	var late := World.new(START)
	late.start_upgrade("academie")
	goals.sync(late, 200, Territory.new_map(START), "1", 60)
	_expect(goals.daily_rows(late).all(func(row: Dictionary) -> bool: return row["event"] != "construction"),
		"Un chantier qui libère la file après minuit est écarté du tirage")


func _test_expired_daily_reward(goals: GDScript) -> void:
	var city := CityFixture.established(START)
	var atlas := Territory.new_map(START)
	Daily.open_day(city.academy_goals, 200, 1, [])
	goals.note(city, "herbes", 120)
	goals.sync(city, 207, atlas, "1")
	_expect(goals.has_reward(city), "Une prime reste disponible le septième jour suivant")
	goals.sync(city, 208, atlas, "1")
	_expect(not goals.has_reward(city) and not Actions.perform(city, "goal_claim", ["herbes", "200"])["ok"],
		"La prime est retirée après sept jours de report")


func _test_action_progress(goals: GDScript) -> void:
	var city := CityFixture.established(START)
	Daily.open_day(city.academy_goals, 200, 1, ["build_twice"])
	_expect(city.start_upgrade("futaie"), "Le premier chantier est lancé")
	_expect(not city.start_upgrade("academie") and goals.daily_rows(city)[0]["progress"] == 1,
		"Un chantier refusé n’est pas compté")
	city.advance_to(city.jobs["construction"]["end"])
	_expect(city.start_upgrade("academie") and goals.daily_rows(city)[0]["ready"],
		"Deux vrais chantiers ouvrent la réclamation")
	var harvest_city := CityFixture.established(START)
	Daily.open_day(harvest_city.academy_goals, 200, 1, [])
	harvest_city.advance_to(START + 7 * 3600)
	_expect(goals.daily_rows(harvest_city).all(func(row: Dictionary) -> bool: return row["ready"]),
		"La production réelle fait progresser les trois récoltes")


func _test_midnight_progress(goals: GDScript) -> void:
	var clock := load("res://scripts/academy_goal_clock.gd") as GDScript
	if clock == null:
		_expect(false, "Le rattrapage doit répartir les évènements de part et d’autre de minuit")
		return
	var midnight := START
	var offset := int(Time.get_time_zone_from_system()["bias"]) * 60
	var wall_midnight := 207 * DAY - offset
	var city := CityFixture.established(midnight - 120)
	var atlas := Territory.new_map(city.now)
	city.rivals["aube"]["next"] = midnight - 30
	Daily.open_day(city.academy_goals, 200, 1, [])
	for card: Dictionary in goals.daily_rows(city):
		goals.note(city, card["event"], card["target"])
	city.jobs["construction"] = {"id": "futaie", "start": city.now, "end": midnight + DAY}
	city.start_research("sylviculture")
	city._research["end"] = midnight + DAY
	_expect(city.start_expedition("foret"), "L’expédition du test est lancée")
	city.jobs["expédition"]["end"] = midnight
	var report: Dictionary = clock.advance(atlas, {"1": city}, midnight + 3600, wall_midnight + 3600,
		midnight - wall_midnight)["1"]
	var rows: Array = goals.daily_rows(city)
	_expect(goals.state(city)["day"] == 207 and rows[0]["id"] == "victory" and rows[0]["ready"],
		"La victoire de minuit valide l’objectif du nouveau jour")
	_expect(rows[1]["progress"] > 0 and not rows[1]["ready"] and rows[2]["progress"] > 0 and not rows[2]["ready"],
		"La production après minuit compte pour les cartes du nouveau jour")
	_expect(report["seconds"] == 3720 and report["finished"].size() == 1, "Le bilan réunit les deux côtés de minuit")
	_expect(report["rivals"].size() == 2, "La coupure de minuit conserve un bilan par rival")


func _test_valley_reward_rollover(goals: GDScript) -> void:
	var day := Daily.day_at(START, int(Time.get_time_zone_from_system()["bias"]))
	var start := (day + 1) * DAY - int(Time.get_time_zone_from_system()["bias"]) * 60 - 30
	var host := GameValley.new()
	host.territory_map = Territory.new_map(start, true)
	var first := World.new(start)
	var second := World.new(start)
	host._worlds = {1: first, 2: second}
	for city in [first, second]:
		Daily.open_day(city.academy_goals, day, 1, [])
	goals.note(second, "herbes", 120)
	host._advance_cities(start + 82 * 3600)
	_expect(not Actions.perform(first, "goal_claim", ["herbes", str(day)])["ok"],
		"La production des jours suivants ne termine pas une ancienne carte")
	_expect(Actions.perform(second, "goal_claim", ["herbes", str(day)])["ok"],
		"La prime déjà acquise reste réclamable dans la vallée après 82 heures")
	host.free()


func _test_valley_caravan(goals: GDScript) -> void:
	var host := GameValley.new()
	host.territory_map = Territory.new_map(START, true)
	var sender := CityFixture.established(START)
	var ally := CityFixture.established(START)
	host._worlds = {1: sender, 2: ally}
	var day := Daily.day_at(START, int(Time.get_time_zone_from_system()["bias"]))
	for city in [sender, ally]:
		Daily.open_day(city.academy_goals, day, 1, ["caravan"])
	var destination: String = host.territory_map["seats"]["2"]["capital"]
	var invalid := host._exchange_order(1, [destination, {"bois": 150}, "invalid"], "invalid")
	_expect(not invalid["ok"] and not goals.has_reward(sender), "Un envoi refusé ne valide pas l’objectif")
	for index in 2:
		var id := "symbolique-%s" % index
		var small := host._exchange_order(1, [destination, {"bois": 10}, id], id)
		_expect(small["ok"] and not goals.has_reward(sender), "Le départ ne valide pas l’objectif")
		_deliver_goal_caravan(host)
		_expect(not goals.has_reward(sender), "Les livraisons symboliques ne se cumulent pas")
	var bourg: Dictionary = Territory._settlement("Bourg Lunaire", 0, 179_000.0, "2")
	host.territory_map["cities"]["2:1"] = bourg
	host.territory_map["tiles"]["2:1"] = Territory._plot("2:1", "prevot", 1)
	sender.resources["vivres"] = 100_000.0
	var capped := host._exchange_order(1, ["2:1", {"vivres": 30_000}, "surplus"], "surplus")
	_expect(capped["ok"], "La caravane de vivres peut partir vers le bourg")
	_deliver_goal_caravan(host)
	_expect(bourg["food"] == 180_000.0 and not goals.has_reward(sender), "Le surplus rendu par le bourg ne compte pas")
	sender.resources["fer"] = 8.0
	var dispatch := host._exchange_order(1, [destination, {"bois": 12, "fer": 8}, "dispatch"], "dispatch")
	_expect(dispatch["ok"] and not goals.has_reward(sender), "Vingt unités en route ne valident pas encore l’objectif")
	_deliver_goal_caravan(host)
	_expect(goals.has_reward(sender) and not goals.has_reward(ally), "Vingt unités livrées valident l’objectif de l’expéditrice")
	_expect(Actions.perform(sender, "goal_claim", ["caravan", str(day)])["ok"] and sender.resources["ecus"] == World.STARTING_ECUS + 5,
		"L’ordre partagé crédite la récompense dans le monde du serveur")
	host.free()


func _deliver_goal_caravan(host: GameValley) -> void:
	var outgoing := host._caravans.filter(func(entry: Dictionary) -> bool: return not entry.get("returning", false))
	if outgoing.is_empty():
		return
	var caravan: Dictionary = outgoing[0]
	host._advance_arrivals(caravan["due_at"], [caravan])


func _test_quests_and_title(goals: GDScript) -> void:
	var city := World.new(START)
	var atlas := Territory.new_map(START, true)
	goals.sync(city, 200, atlas, "1")
	_expect(goals.progression(city, atlas, "1")["rank"] == 0, "La cité commence Apprenti")
	_expect(not Actions.perform(city, "academy_quest", ["library"])["ok"], "Les chapitres suivent l’ordre du récit")
	_expect(Actions.perform(city, "academy_quest", ["visitor"])["ok"]
		and not Actions.perform(city, "academy_quest", ["visitor"])["ok"], "Une quête ne paie qu’une fois")
	_expect(not Actions.perform(city, "academy_quest", ["library"])["ok"], "La bibliothèque requiert l’Académie 2")
	city.levels["academie"] = 2
	city._acquired_technologies.assign(["sylviculture"])
	_expect(goals.progression(city, atlas, "1")["rank"] == 1, "Le niveau 2 et une recherche donnent le titre de Compagnon")
	_expect(Actions.perform(city, "academy_quest", ["library"])["ok"], "Le deuxième chapitre s’achève après une recherche")
	city.levels["academie"] = 5
	_unlock_research(city)
	_add_bourgs(atlas)
	city._forged_items.assign(["sceau_des_lanternes"])
	goals.sync(city, 201, atlas, "1")
	_expect(goals.progression(city, atlas, "1")["rank"] == 2, "Un artefact rare ne suffit pas")
	city._forged_items.append("vitrail_des_serments")
	_expect(goals.progression(city, atlas, "2")["rank"] < 3, "Les bourgs de l’alliée et les capitales ne comptent pas")
	goals.sync(city, 201, atlas, "1")
	_expect(goals.progression(city, atlas, "1")["rank"] == 3, "Les quatre conditions donnent le titre de Grand Maître")
	_expect(Actions.perform(city, "academy_ceremony", [])["ok"]
		and not Actions.perform(city, "academy_ceremony", [])["ok"], "La célébration ne se rejoue pas automatiquement")
	var reloaded := World.new(START)
	_expect(reloaded.restore(JSON.parse_string(JSON.stringify(city.snapshot())))
		and goals.state(reloaded)["celebrated"] and not Actions.perform(reloaded, "academy_ceremony", [])["ok"],
		"Le titre et la cérémonie restent acquis après rechargement")


## Chronique = écran des quêtes (revue de Kévin du 2026-12-06) : quêtes des héros et quêtes du serveur.
func _test_chronicle_quests(goals: GDScript) -> void:
	var city := CityFixture.established(START)
	var atlas := Territory.new_map(START, true)
	goals.sync(city, 200, atlas, "1")
	var heroes := ChronicleQuests.hero_quests(city)
	var ids := heroes.map(func(row: Dictionary) -> String: return row["id"])
	_expect(ids == ["quete_cachot", "exploit_izel", "exploit_bastien", "exploit_ysee", "exploit_constance"],
		"Quêtes des héros · la quête d’Agathe puis les quatre héros d’un exploit")
	_expect(heroes[0]["route"] == "hero" and heroes[0]["target_id"] == "agathe" and not heroes[0].has("step")
		and String(heroes[0]["goal"]).begins_with("Une affaire troublante à l’Académie (niveau III)"),
		"Avant l’Académie III, la quête d’Agathe donne son indice et mène à sa fiche")
	var ysee: Dictionary = heroes[3]
	_expect(ysee["value"] == 0 and ysee["target"] == 10 and ysee["meter"] == "Caravanes sans perte : 0 / 10"
		and ysee["route"] == "hero" and ysee["target_id"] == "ysee", "Ysée · la progression des caravanes sans perte")
	city.levels["academie"] = 3
	StoryQuests.advance(city)
	HeroEvents.grant(city, "bastien", START - 60, HeroEvents.SOURCE_EVENT)
	city.strategy_data[HeroEvents.KEY]["caravans"] = 6
	city.strategy_data[HeroEvents.KEY]["fever"] = {"status": "active", "city": "1:1", "name": "Bourg du Gué",
		"at": START, "deadline": START + 3600, "attempt": 1}
	heroes = ChronicleQuests.hero_quests(city)
	ids = heroes.map(func(row: Dictionary) -> String: return row["id"])
	var agathe: Dictionary = heroes[0]
	_expect(ids == ["quete_cachot", "exploit_izel", "exploit_ysee", "exploit_constance"]
		and agathe["step"] == "L’appel du soir" and agathe["goal"] == "Ouvrez l’enquête depuis la fiche de l’Académie."
		and agathe["route"] == "academie", "Quête d’Agathe en cours · étape, consigne, et toucher vers l’Académie")
	_expect(heroes[1]["route"] == "bourg" and heroes[1]["target_id"] == "1:1"
		and String(heroes[1]["state"]).begins_with("Fièvre au Bourg du Gué"), "Izel · la fièvre mène à la fiche du bourg")
	_expect(heroes[2]["meter"] == "Caravanes sans perte : 6 / 10" and heroes[2]["value"] == 6, "Ysée · 6 caravanes sur 10")
	_expect(Actions.perform(city, StoryQuests.COMMAND, ["cachot", StoryQuests.ACT])["ok"], "L’enquête commence")
	agathe = ChronicleQuests.hero_quests(city)[0]
	_expect(agathe["running"] == "Enquête en cours" and agathe["due_at"] == START + 30 * 60,
		"Quête d’Agathe · le temps restant de l’enquête")
	var obtained := ChronicleQuests.obtained_heroes(city)
	_expect(obtained.size() == 1 and obtained[0]["id"] == "obtenu_bastien" and obtained[0]["route"] == "hero"
		and obtained[0]["target_id"] == "bastien", "Les héros déjà obtenus mènent à leur fiche")
	var groups := ChronicleQuests.server_quests(city, atlas, "1")
	_expect(groups.map(func(group: Dictionary) -> String: return group["id"]) == ["objectifs", "academie", "titre"],
		"Quêtes du serveur · objectifs du jour, quête de l’Académie et titre ; aucun événement de vallée pour l’instant")
	var daily: Array = groups[0]["rows"]
	var first: Dictionary = goals.daily_rows(city)[0]
	_expect(daily.size() == 3 and daily[0]["target_id"] == first["id"] and daily[0]["route"] == "daily"
		and daily[0]["target"] == first["target"] and daily[0]["state"] == "À faire"
		and String(daily[0]["reward"]).begins_with("+%d " % first["amount"]), "Chaque objectif du jour est une quête avec récompense")
	goals.note(city, first["event"], first["target"])
	daily = ChronicleQuests.daily_quests(city)
	_expect(daily[0]["ready"] and daily[0]["state"] == "Récompense à réclamer" and daily[0]["value"] == first["target"],
		"Un objectif atteint signale sa récompense")
	var chapter: Dictionary = groups[1]["rows"][0]
	_expect(chapter["title"] == "La visiteuse du soir" and chapter["ready"] and chapter["target_id"] == "quest"
		and chapter["reward"] == "+18 bois", "La quête de l’Académie est prête et mène à son action")
	var title: Dictionary = groups[2]["rows"][0]
	_expect(title["title"] == "Grand Maître de l’Académie" and title["target"] == 4 and title["value"] == 0
		and title["state"] == "Titre actuel · Apprenti" and title["route"] == "progress", "Le chemin vers le titre de Grand Maître")
	_expect(ChronicleQuests.valley_events(city, atlas, "1").is_empty(), "Les quêtes-événements de la vallée restent à imaginer")


## Une ancienne sauvegarde au journal rempli se charge ; la Chronique n’en affiche rien.
func _test_legacy_journal() -> void:
	var city := World.new(START)
	for i in World.MAX_LOG + 4:
		city.record("territoire", "Ville renommée", "Ancien nom %d s’appelle désormais Nouveau nom." % i, START + i)
	var save := JSON.parse_string(JSON.stringify(city.snapshot())) as Dictionary
	_expect(save["chronicle"].size() == World.MAX_LOG, "L’ancienne sauvegarde porte un journal plein")
	var reloaded := World.new(START)
	_expect(reloaded.restore(save), "Une sauvegarde avec journal se recharge sans erreur")
	var store := Store.new(_test_folder.path_join("journal"))
	_expect(store.save(reloaded), "La sauvegarde au journal est réécrite")
	_expect(store.load_world(START + 60) != null, "Elle se relit ensuite")
	_remove_saves(_test_folder.path_join("journal"))


func _test_research_floor(goals: GDScript) -> void:
	# Comme dans le plancher des chantiers de balance_test, tous les frais sont préfinancés.
	# Les trois autres conditions sont déjà remplies et chaque prime est encaissée.
	var city := World.new(START)
	city.levels["academie"] = 5
	var atlas := Territory.new_map(START)
	_add_bourgs(atlas)
	_fund(city)
	_expect(city.forge("vitrail_des_serments")["ok"], "L’artefact de la simulation est forgé")
	goals.sync(city, 200, atlas, "1")
	goals.note(city, "victory", 1)
	var daily_claims := 0
	var quest_claims := 0
	var days_simulated := 0
	var completed := false
	for day in 121:
		var end := START + (day + 1) * DAY
		days_simulated += 1
		goals.sync(city, 200 + day, atlas, "1")
		for card: Dictionary in goals.daily_rows(city):
			# Borne optimiste : même les objectifs d’action sont prêts dès l’ouverture.
			goals.note(city, card["event"], card["target"])
			if Actions.perform(city, "goal_claim", [card["id"], str(200 + day)])["ok"]:
				daily_claims += 1
		while city.now < end and city.acquired_technologies().size() < Tech.TECHNOLOGIES.size():
			if city.research_in_progress().is_empty():
				_fund(city)
				var id: String = _next_research(city)
				if not city.start_research(id)["ok"]:
					_expect(false, "Le joueur parfait doit enchaîner les recherches · " + id)
					return
			city.advance_to(mini(end, city.research_in_progress()["end"]))
		goals.sync(city, 200 + day, atlas, "1")
		while goals.quest(city).get("ready", false):
			if not Actions.perform(city, "academy_quest", [goals.quest(city)["id"]])["ok"]:
				_expect(false, "La quête disponible doit être réclamable")
				return
			quest_claims += 1
		completed = goals.progression(city, atlas, "1")["rank"] == 3
		if day < 30:
			_expect(not completed, "Le titre reste inaccessible avant trente jours")
		if completed:
			break
	_expect(completed and city.now >= START + 30 * DAY, "Le joueur parfait termine réellement le parcours après J30")
	_expect(daily_claims == 3 * days_simulated and quest_claims == 4, "Le parcours parfait encaisse toutes ses récompenses")


func _add_bourgs(atlas: Dictionary) -> void:
	for id in ["1:0", "1:1", "1:-1", "0:1"]:
		atlas["cities"][id] = Territory._settlement("Bourg " + id, 12, 150.0, "1")
		atlas["tiles"][id] = Territory._plot(id, "prevot", 1)


func _next_research(city: World) -> String:
	for id: String in Tech.TECHNOLOGIES:
		if city.can_research(id):
			return id
	return ""


func _unlock_research(city: World) -> void:
	_fund(city)
	while city.acquired_technologies().size() < Tech.TECHNOLOGIES.size():
		var id := _next_research(city)
		if id.is_empty():
			_expect(false, "Les recherches du catalogue restent accessibles")
			return
		city._acquired_technologies.append(id)


func _fund(city: World) -> void:
	for good: String in city.resources:
		city.resources[good] = city.storage_capacity(good)


func _test_screen(goals: GDScript) -> void:
	var screenshot_dir := _screenshot_dir()
	root.content_scale_size = Vector2i(390, 844)
	root.size = Vector2i(390, 844)
	var game := Game.instantiate()
	game.save_folder = _test_folder.path_join("portrait")
	root.add_child(game)
	await process_frame
	var city: World = game.world
	var badge := game.find_child("GoalsRewardBadge", true, false) as Panel
	_expect(badge != null and not badge.visible, "La pastille est masquée sans récompense")
	var card: Dictionary = goals.daily_rows(city)[0]
	goals.note(city, card["event"], card["target"])
	game.goals.update_display()
	_expect(badge != null and badge.visible, "La navigation signale un objectif réclamable")
	_press(game, "Chronique")
	# Chronique = écran des quêtes : quêtes des héros puis quêtes du serveur, sans journal des événements.
	var heroes := game.find_child("QuetesDesHeros", true, false) as Control
	var server := game.find_child("QuetesDuServeur", true, false) as Control
	_expect(heroes != null and heroes.is_visible_in_tree() and goals.hero_rows(city).size() == 4
		and heroes.find_child("Quete_exploit_ysee", true, false) != null
		and _find_label(heroes, "Caravanes sans perte : 0 / 10") != null
		and _find_label(heroes, "Constance Delorme") != null, "La Chronique liste les héros à mériter et la progression d’Ysée")
	_expect(server != null and server.find_child("Quete_objectif_" + String(card["id"]), true, false) != null
		and server.find_child("Quete_titre_grand_maitre", true, false) != null
		and _find_label(server, "Récompense à réclamer") != null, "La Chronique liste les quêtes du serveur")
	_expect(_find_label(game.shell.options, "Événements récents") == null
		and _find_label(game.shell.options, "Fondation de Pandagart") == null, "Le journal des événements n’est plus affiché")
	await _capture(screenshot_dir, "mobile-chronique-quetes")
	_open_quest(game, "exploit_ysee")
	_expect(game.heroes._hero_page == "ysee" and is_instance_valid(game.heroes._hero_gallery),
		"Toucher une quête de héros ouvre sa fiche")
	game.heroes.close_hero_gallery()
	game.render(true)
	_open_quest(game, "objectif_" + String(card["id"]))
	_expect(game.goals._page == "daily" and game.goals._selected_goal == card["id"],
		"Toucher un objectif du jour l’ouvre, prêt à réclamer")
	await _expect_war_layout(game, "Les objectifs du jour")
	await _capture(screenshot_dir, "mobile-objectifs")
	_expect(game.find_child("HerosAMeriter", true, false) == null, "Les héros à mériter ne sont plus répétés dans les objectifs")
	_press(game, "Réclamer")
	_expect(badge != null and not badge.visible and not goals.has_reward(city), "Réclamer efface la pastille")
	_press(game, "Retour à la Chronique")
	_open_quest(game, "academie_visitor")
	_expect(game.goals._page == "daily" and game.goals._selected_goal == "quest", "Toucher la quête de l’Académie la sélectionne")
	_press(game, "Accueillir la relieuse")
	_expect(goals.quest(city)["id"] == "library", "L’action ouvre le chapitre suivant")
	_press(game, "Retour à la Chronique")
	_open_quest(game, "titre_grand_maitre")
	_expect(game.goals._page == "progress", "Toucher le titre ouvre le chemin vers Grand Maître")
	await _expect_war_layout(game, "La progression")
	var milestone := _find_label(game.shell.options, "Apprenti · Fondation de la cité")
	_expect(milestone != null and milestone.size.x > 150, "Les titres se lisent à la largeur de la fiche")
	await _capture(screenshot_dir, "mobile-grand-maitre")
	city.levels["academie"] = 5
	_unlock_research(city)
	_add_bourgs(game.territory_map())
	_expect(city.forge("vitrail_des_serments")["ok"], "Le dernier prérequis est rempli")
	goals.sync(city, int(goals.state(city)["day"]), game.territory_map(), "1")
	game.goals.update_display()
	_expect(game.shell.sheet_title.text == "Cérémonie du conseil", "Le titre ouvre la célébration depuis la progression")
	_press(game, "Poursuivre la partie")
	_expect(game.shell.sheet_title.text == "Grand Maître de l’Académie" and goals.state(city)["celebrated"],
		"Le jeu continue après la cérémonie")
	game.free()
	await process_frame
	_remove_saves(_test_folder.path_join("portrait"))


## Touche une carte de quête de la Chronique (le bouton qui la couvre).
func _open_quest(game: Control, id: String) -> void:
	var card := game.shell.options.find_child("Quete_" + id, true, false) as Control
	var touch := card.find_child("OuvrirQuete", true, false) as Button if card != null else null
	_expect(touch != null and touch.accessibility_name.length() > 0, "La quête %s se touche" % id)
	if touch != null:
		touch.pressed.emit()
