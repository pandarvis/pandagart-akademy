extends "res://tests/support/muted_scene_tree.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const Actions = preload("res://scripts/city_actions.gd")
const Strategy = preload("res://scripts/strategy.gd")
const World = preload("res://scripts/world.gd")
const Territory = preload("res://scripts/territory.gd")
const Progress = preload("res://scripts/hero_progress.gd")
const ArmyStats = preload("res://scripts/army_stats.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const Gallery = preload("res://scripts/hero_gallery.gd")
const StoryQuestCases = preload("res://tests/support/story_quest_cases.gd")
const CommerceCases = preload("res://tests/support/commerce_cases.gd")
const Commerce = preload("res://scripts/commerce.gd")
const START := 1_800_000_000
var failures := 0


func _initialize() -> void:
	var strategy: Script = load("res://scripts/strategy.gd")
	if strategy == null:
		_expect(false, "Le service de stratégie est disponible")
		quit(failures)
		return
	var world: Script = load("res://scripts/world.gd")
	_test_roster(strategy, world)
	failures += CommerceCases.new().run()
	_test_order_refusals(world)
	_test_hero_levels()
	_test_hero_battle_xp()
	_test_hero_study()
	_test_hero_saves()
	_test_event_heroes_gate()
	_test_ysee_caravans()
	_test_bastien_and_constance()
	_test_event_heroes_old_save()
	# Quêtes scénarisées et quête pilote d’Agathe : après l’initialisation, car le serveur de vallée de
	# test a besoin de l’arbre de scène prêt (tests/support/story_quest_cases.gd).
	_finish.call_deferred()


func _finish() -> void:
	failures += StoryQuestCases.new().run(self)
	if failures == 0:
		print("OK — académie, routes commerciales, niveaux et étude des héros, quêtes")
	quit(failures)


func _test_roster(strategy: Script, world_script: Script) -> void:
	var city = CityFixture.established(START)
	strategy.ensure(city)
	_expect(not strategy.select_hero(city, "flamme")["ok"], "Un héros doit terminer sa formation avant d’être sélectionné")
	_expect(not strategy.train_hero(city, "ombre")["ok"], "L’académie de départ ne forme pas les héros avancés")
	var training: Dictionary = strategy.train_hero(city, "flamme")
	_expect(training["ok"] and strategy.hero_status(city, "flamme")["training"], "Le premier héros est accessible dès la fondation")
	_expect(not strategy.train_hero(city, "runes")["ok"], "Une formation de héros à la fois")
	var soldiers: Dictionary = strategy.train_units(city, "garde", 50)
	_expect(soldiers["ok"] and strategy.army(city)["garde"] == 0, "Une troupe est formée indépendamment du héros et rejoint son armée à l’échéance")
	city.strategy_data["training"][0].erase("started_at")
	var reopened = world_script.new(START)
	_expect(reopened.restore(JSON.parse_string(JSON.stringify(city.snapshot()))), "La relève conserve les formations enregistrées")
	strategy.ensure(reopened)
	_expect(reopened.strategy_data["training"][0]["started_at"] == START, "Une formation sans date de départ retrouve un compte à rebours utilisable")
	reopened.advance_to(START + 5)
	_expect(strategy.advance(reopened, START).is_empty(), "Une formation ne se termine pas avant son échéance")
	_expect(int(training["due_at"]) - START >= 3600 and int(training["due_at"]) - START <= 2 * 3600,
		"Maëlys, héroïne de niveau I, se forme en heures (deux heures au plus)")
	reopened.advance_to(START + 150)
	_expect(strategy.advance(reopened, START + 5).size() == 1 and strategy.hero_status(reopened, "flamme")["training"],
		"Les gardes reviennent en quelques minutes, Maëlys se forme encore")
	reopened.advance_to(int(training["due_at"]))
	_expect(strategy.advance(reopened, START + 150).size() == 1, "La formation du héros est signalée à son échéance")
	_expect(strategy.select_hero(reopened, "flamme")["ok"] and strategy.selected_hero(reopened) == "flamme", "Le héros formé peut être déployé")
	_expect(strategy.army(reopened)["garde"] == 50 and strategy.advance(reopened, START + 150).is_empty(), "Les gardes ne rejoignent l’armée qu’une fois")


func _test_order_refusals(world_script: Script) -> void:
	var city = CityFixture.established(START)
	for order in [["upgrade", "inconnu"], ["build", "inconnu", "marche"], ["build", "porte", "inconnu"],
			["trade", "aube", "bois", "sell", 0], ["trade", "aube", "bois", "sell", -1],
			["battle_reinforce", "garde", 0], ["build", "porte"], ["upgrade", 5],
			["train_mage", "argument"], ["pledge", "inconnue"], ["end_battle"], ["inconnu"]]:
		var result := Actions.perform(city, order[0], order.slice(1))
		_expect(not result["ok"] and not str(result.get("message", "")).is_empty(),
			"L’ordre refusé explique le motif · %s" % [order])


# --- Héros : niveaux 1 à 20, rangs tous les cinq niveaux, XP des batailles et de l’étude -------------

func _city_with_heroes(heroes: Array) -> World:
	var city := CityFixture.established(START)
	Strategy.ensure(city)
	Territory.prepare(city, START)
	for id: String in heroes:
		city.strategy_data["heroes"][id] = true
	Strategy.ensure(city)
	Strategy.select_hero(city, heroes[0])
	return city


func _test_hero_levels() -> void:
	_expect(Progress.LEVEL_XP.size() == Progress.MAX_LEVEL + 1 and Progress.xp_for(1) == 0,
		"Héros · vingt niveaux, le premier sans XP")
	for level in range(2, Progress.MAX_LEVEL + 1):
		_expect(Progress.xp_for(level) > Progress.xp_for(level - 1)
			and Progress.xp_for(level) - Progress.xp_for(level - 1) >= Progress.xp_for(level - 1) - Progress.xp_for(maxi(level - 2, 1)),
			"Héros · chaque niveau coûte au moins autant que le précédent · %d" % level)
		_expect(Progress.level_for(Progress.xp_for(level)) == level and Progress.level_for(Progress.xp_for(level) - 1) == level - 1,
			"Héros · le seuil d’XP fait passer au niveau %d, pas un point avant" % level)
	_expect(Progress.level_for(1_000_000) == Progress.MAX_LEVEL, "Héros · le niveau 20 est le dernier")
	var ranks := {1: 0, 4: 0, 5: 1, 9: 1, 10: 2, 14: 2, 15: 3, 19: 3, 20: 4}
	for level: int in ranks:
		_expect(Progress.rank_for(level) == ranks[level], "Héros · rang %d au niveau %d" % [ranks[level], level])
	_expect(Progress.rank_name(1) == "I" and Progress.rank_name(4) == "IV", "Héros · insignes de rang I à IV")
	# Effets : identiques au niveau 1, plus forts à chaque niveau, avec un palier à chaque rang.
	_expect(Progress.passive_factor(1) == 1.0 and Progress.passive_factor(1, true) == 1.0 and Progress.active_factor(1) == 1.0,
		"Héros · le niveau 1 garde les effets du catalogue")
	for level in range(2, Progress.MAX_LEVEL + 1):
		var step := Progress.passive_factor(level) - Progress.passive_factor(level - 1)
		var previous := Progress.passive_factor(level - 1) - Progress.passive_factor(maxi(level - 2, 1))
		_expect(step > 0.0 and Progress.active_factor(level) > Progress.active_factor(level - 1)
			and Progress.passive_factor(level, true) > Progress.passive_factor(level - 1, true),
			"Héros · le niveau %d renforce un peu la passive et l’active" % level)
		if level % Progress.RANK_EVERY == 0 and level > 2:
			_expect(step > 2.0 * previous or level == 5 and step > 2.0 * (Progress.passive_factor(4) - Progress.passive_factor(3)),
				"Héros · le rang du niveau %d renforce davantage qu’un niveau" % level)
	var plain := ArmyStats.effective_unit("garde", {"hero": "flamme"})
	var first := ArmyStats.effective_unit("garde", {"hero": "flamme", "hero_level": 1})
	var fifth := ArmyStats.effective_unit("garde", {"hero": "flamme", "hero_level": 5})
	var last := ArmyStats.effective_unit("garde", {"hero": "flamme", "hero_level": 20})
	_expect(plain == first and fifth["attack"] > first["attack"] and last["attack"] > fifth["attack"]
		and last["hp"] > fifth["hp"], "Héros · la passive de Maëlys grandit avec son niveau, sans changer de nature")
	var brasier: Dictionary = Catalog.HEROES["flamme"]["active"]["effect"]
	var strong := Progress.scaled_effect(brasier, 10)
	_expect(strong["kind"] == brasier["kind"] and float(strong["percent"]) > float(brasier["percent"])
		and Progress.scaled_effect(brasier, 1) == brasier, "Héros · l’active garde son identité et frappe plus fort au rang II")
	var frost := Progress.scaled_effect({"kind": "interrupt_retaliation", "percent": 90}, 20)
	var pierce := Progress.scaled_effect({"kind": "piercing_strike", "percent": 50, "shield_bypass_percent": 100}, 20)
	_expect(frost["percent"] <= 100.0 and pierce["shield_bypass_percent"] <= 100.0,
		"Héros · une retenue de riposte et une percée restent sous 100 %")
	# Expérience des batailles : victoire > issue indécise > défaite > 0, selon la taille de l’adversaire.
	# Armées de masse (P2) : effectifs en soldats, socle contre 60 soldats.
	for enemies: int in [20, 60, 240, 960]:
		_expect(Progress.battle_xp("victory", enemies) > Progress.battle_xp("draw", enemies)
			and Progress.battle_xp("draw", enemies) > Progress.battle_xp("defeat", enemies)
			and Progress.battle_xp("defeat", enemies) > 0, "Héros · la victoire rapporte plus qu’une défaite · %d" % enemies)
	_expect(Progress.battle_xp("victory", 240) > Progress.battle_xp("victory", 60)
		and Progress.battle_xp("victory", 60) > Progress.battle_xp("victory", 20)
		and Progress.battle_xp("victory", 60) == Progress.BATTLE_XP["victory"],
		"Héros · un adversaire plus nombreux rapporte plus d’XP")
	_expect(Progress.battle_xp("victory", 1_000_000) == roundi(Progress.BATTLE_XP["victory"] * Progress.MAX_SIZE_FACTOR),
		"Héros · l’XP d’une bataille reste bornée")


func _test_hero_battle_xp() -> void:
	var city := _city_with_heroes(["flamme", "runes"])
	city.strategy_data["units"]["eclaireur"] = 60
	var context := Strategy.combat_context(city, "flamme")
	_expect(context.get("hero_level") == 1, "Héros · le contexte de combat porte le niveau du héros")
	_expect(Actions.perform(city, "start_battle", ["foret"])["ok"], "Héros · Maëlys mène une expédition")
	Actions.advance(city, START + 6 * 3600)
	var expected := Progress.battle_xp("victory", 20)
	_expect(Strategy.battle(city).get("report", {}).get("winner") == "attacker" and Strategy.hero_xp(city, "flamme") == expected,
		"Héros · une expédition victorieuse rapporte l’XP d’une victoire contre deux cerfs")
	_expect(Strategy.hero_xp(city, "runes") == 0, "Héros · un héros au repos sans étude ne gagne rien")
	_expect(Strategy.xp_caption(Strategy.battle(city).get("hero_xp", {"hero": "flamme", "xp": 0, "from_level": 1, "to_level": 1,
		"from_rank": 0, "to_rank": 0})) == "Maëlys +%d XP" % expected, "Héros · le bilan de la bataille annonce l’XP gagnée")
	_expect(Actions.perform(city, "end_battle", [])["ok"]
		and Strategy.last_battle_result(city).get("hero_xp", {}).get("xp") == expected,
		"Héros · le dernier bilan garde l’XP gagnée")
	# Défaite : un peu d’XP, rien de perdu, ni blessure ni mort du héros.
	var beaten := _city_with_heroes(["flamme"])
	beaten.strategy_data[Strategy.PROGRESS_KEY]["flamme"]["xp"] = Progress.xp_for(5) - 1
	Strategy.ensure(beaten)
	beaten.strategy_data["units"]["garde"] = 10
	_expect(Actions.perform(beaten, "start_battle", ["foret"])["ok"], "Héros · dix gardes seuls tentent les Lanternes")
	Actions.advance(beaten, START + 6 * 3600)
	_expect(Strategy.battle(beaten).get("report", {}).get("winner") == "defender", "Héros · dix gardes seuls perdent aux Lanternes")
	_expect(Strategy.hero_xp(beaten, "flamme") == Progress.xp_for(5) - 1 + Progress.battle_xp("defeat", 20),
		"Héros · une défaite rapporte un peu d’XP et n’en retire aucune")
	_expect(Strategy.hero_level(beaten, "flamme") == 5 and beaten.chronicle.any(func(event: Dictionary) -> bool:
		return event["title"] == "Maëlys Braisevive atteint le rang I"), "Héros · même une défaite peut faire passer un rang")
	Actions.perform(beaten, "end_battle", [])
	_expect(Strategy.hero_status(beaten, "flamme")["trained"] and Strategy.selected_hero(beaten) == "flamme"
		and Strategy.hero_status(beaten, "flamme")["can_select"], "Héros · après la défaite, Maëlys reste formée et disponible")
	_expect(Strategy.combat_context(beaten, "flamme")["hero_level"] == 5, "Héros · la prochaine bataille part au niveau atteint")


func _test_hero_study() -> void:
	var city := _city_with_heroes(["flamme", "runes", "vie"])
	_expect(not Strategy.is_studying(city, "runes") and Strategy.studying(city).is_empty(), "Héros · personne n’étudie au départ")
	_expect(Actions.perform(city, "study_hero", ["runes"])["ok"] and Strategy.is_studying(city, "runes"),
		"Héros · Orren est mis à l’étude")
	_expect(not Strategy.hero_status(city, "runes")["can_select"] and not Actions.perform(city, "select_hero", ["runes"])["ok"],
		"Héros · un héros à l’étude ne mène pas de troupe")
	_expect(not Actions.perform(city, "study_hero", ["vie"])["ok"]
		and Strategy.study_blocker(city, "vie") == "Orren occupe déjà la salle d’étude.",
		"Héros · un seul héros à la fois dans la salle d’étude")
	Actions.advance(city, START + 7 * 86_400)
	var week := floori(7.0 * 86_400 / Progress.STUDY_SECONDS_PER_XP)
	_expect(Strategy.hero_xp(city, "runes") == week and Strategy.hero_xp(city, "vie") == 0 and Strategy.hero_xp(city, "flamme") == 0,
		"Héros · l’étude rapporte lentement, à rythme fixe ; les autres héros au repos ne gagnent rien")
	# La sauvegarde garde l’étude ; la reprendre après rechargement donne la même XP.
	var reopened := World.new(START)
	_expect(reopened.restore(JSON.parse_string(JSON.stringify(city.snapshot()))), "Héros · la partie à l’étude se recharge")
	Strategy.ensure(reopened)
	Actions.advance(city, START + 30 * 86_400)
	Actions.advance(reopened, START + 30 * 86_400)
	_expect(Strategy.hero_xp(reopened, "runes") == Strategy.hero_xp(city, "runes") and Strategy.is_studying(reopened, "runes"),
		"Héros · l’étude continue à l’identique après rechargement")
	var rank_one := Progress.study_eta(0, START, Progress.xp_for(5))
	_expect(city.chronicle.any(func(event: Dictionary) -> bool:
		return event["title"] == "Orren Scriptorune atteint le rang I" and event["at"] == rank_one),
		"Héros · le passage de rang par l’étude est daté à la seconde près")
	_expect(rank_one - START >= 18 * 86_400 and rank_one - START <= 24 * 86_400,
		"Héros · par l’étude seule, le premier rang demande environ trois semaines")
	var info := Strategy.hero_progress(city, "runes")
	_expect(info["studying"] and info["rank_at"] > city.now and info["level_at"] > city.now,
		"Héros · la fiche connaît la date du prochain niveau et du prochain rang")
	var xp := Strategy.hero_xp(city, "runes")
	_expect(Actions.perform(city, "recall_hero", ["runes"])["ok"] and not Strategy.is_studying(city, "runes")
		and Strategy.hero_xp(city, "runes") == xp, "Héros · le rappel garde toute l’XP acquise")
	Actions.advance(city, START + 40 * 86_400)
	_expect(Strategy.hero_xp(city, "runes") == xp and Actions.perform(city, "select_hero", ["runes"])["ok"],
		"Héros · rappelé, Orren ne gagne plus rien au repos et peut de nouveau mener la troupe")
	# Le chef mis à l’étude laisse la troupe à un autre héros libre.
	_expect(Actions.perform(city, "study_hero", ["runes"])["ok"] and Strategy.selected_hero(city) == "flamme",
		"Héros · le chef qui part étudier laisse la troupe à un autre héros")
	_expect(not Actions.perform(city, "recall_hero", ["vie"])["ok"], "Héros · on ne rappelle qu’un héros à l’étude")
	# Un héros engagé (bataille en cours) ne peut pas partir à l’étude.
	var busy := _city_with_heroes(["flamme"])
	busy.strategy_data["units"]["eclaireur"] = 60
	Actions.perform(busy, "start_battle", ["foret"])
	_expect(not Actions.perform(busy, "study_hero", ["flamme"])["ok"], "Héros · un héros en bataille ne peut pas étudier")


func _test_hero_saves() -> void:
	# Ancienne sauvegarde : héros formés sans progression → niveau 1, XP 0, sans étude.
	var city := _city_with_heroes(["flamme", "runes"])
	var legacy := city.snapshot()
	legacy["strategy"].erase(Strategy.PROGRESS_KEY)
	legacy["strategy"].erase(Strategy.STUDY_KEY)
	var restored := World.new(START)
	_expect(restored.restore(JSON.parse_string(JSON.stringify(legacy))), "Héros · l’ancienne sauvegarde se recharge")
	Strategy.ensure(restored)
	_expect(restored.strategy_data[Strategy.PROGRESS_KEY] == {"flamme": {"xp": 0, "level": 1, "rank": 0},
		"runes": {"xp": 0, "level": 1, "rank": 0}} and Strategy.studying(restored).is_empty(),
		"Héros · les héros d’une ancienne sauvegarde démarrent au niveau 1 avec 0 XP")
	# Sauvegarde abîmée : XP négative, texte, au-delà du maximum, étude d’un héros inconnu ou du chef.
	var damaged := city.snapshot()
	damaged["strategy"][Strategy.PROGRESS_KEY] = {"flamme": {"xp": 999_999, "level": 2}, "runes": {"xp": "beaucoup"},
		"inconnu": {"xp": 50}}
	damaged["strategy"][Strategy.STUDY_KEY] = {"inconnu": START, "flamme": START}
	var repaired := World.new(START)
	repaired.restore(JSON.parse_string(JSON.stringify(damaged)))
	Strategy.ensure(repaired)
	_expect(Strategy.hero_level(repaired, "flamme") == Progress.MAX_LEVEL
		and repaired.strategy_data[Strategy.PROGRESS_KEY]["flamme"]["rank"] == Progress.MAX_RANK
		and Strategy.hero_xp(repaired, "runes") == 0 and not repaired.strategy_data[Strategy.PROGRESS_KEY].has("inconnu")
		and Strategy.studying(repaired).is_empty(), "Héros · une progression invalide est réparée au chargement")
	# Une formation qui s’achève crée la progression du nouveau héros.
	var fresh := CityFixture.established(START)
	Strategy.ensure(fresh)
	var training := Strategy.train_hero(fresh, "flamme")
	fresh.advance_to(int(training["due_at"]))
	Strategy.advance(fresh, START)
	_expect(fresh.strategy_data[Strategy.PROGRESS_KEY].get("flamme") == {"xp": 0, "level": 1, "rank": 0},
		"Héros · un héros fraîchement formé commence au niveau 1")


## Décision du 2026-12-05 : Izel, Bastien, Ysée et Constance ne se forment plus ; les autres héros si.
func _test_event_heroes_gate() -> void:
	var city := CityFixture.established(START)
	city.levels["academie"] = 4
	for resource: String in ["bois", "herbes", "cristaux", "pierre"]:
		city.resources[resource] = 2000.0
	Strategy.ensure(city)
	var states := Gallery.states_for(city)
	for id: String in Catalog.HEROES:
		var event := id in ["izel", "bastien", "ysee", "constance"]
		# Agathe se mérite par une quête (story_quests.gd) : elle ne se forme pas non plus.
		var quest := id == "agathe"
		_expect(Strategy.HEROES.has(id) and Strategy.joins_by_event(id) == (event or quest) and HeroEvents.is_event_hero(id) == event
			and Strategy.joins_by_quest(id) == quest,
			"Exploit · %s %s" % [id, "rejoint l’Académie sur un exploit" if event else "au terme d’une quête" if quest else "se forme à l’Académie"])
		if quest:
			_expect(not Strategy.train_hero(city, id)["ok"] and states[id]["state"] == "event", "Quête · Agathe ne se forme pas")
		if event:
			var status := Strategy.hero_status(city, id)
			_expect(not status["can_train"] and not Strategy.train_hero(city, id)["ok"] and status["message"] == "Rejoint l’Académie sur un exploit."
				and states[id]["state"] == "event" and Gallery.GREYED.has("event"),
				"Exploit · %s ne se forme pas et reste grisé dans la galerie" % id)
	_expect(Strategy.train_hero(city, "silve")["ok"], "Exploit · les autres héros gardent la formation au niveau d’Académie")


## Ysée : dix caravanes du joueur arrivées sans perte, cumulées (marché, ravitaillement, autres envois).
func _test_ysee_caravans() -> void:
	var city := CityFixture.established(START)
	Strategy.ensure(city)
	city.strategy_data["heroes"]["flamme"] = true
	city.strategy_data["selected_hero"] = "flamme"
	city.resources["bois"] = 500.0
	city.lots["porte"] = "marche"
	city.lot_levels["porte"] = 1
	var opened := Actions.perform(city, "commerce", ["ouvrir", "2:-2"])
	_expect(opened["ok"], "Ysée · une route commerciale part vers Cendrecime")
	var atlas := Territory.map_state(city)
	var route: Dictionary = atlas[Commerce.KEY]["routes"].get(opened.get("route_id", ""), {})
	Actions.advance(city, int(route.get("trip_due_at", START + 60)))
	_expect(HeroEvents.caravans(city) == 1, "Ysée · une caravane de route commerciale arrivée compte")
	Actions.perform(city, "commerce", ["fermer", opened.get("route_id", "")])
	atlas["cities"]["1:1"] = {"name": "Bourg du Gué", "seat": "1", "population": 12_000, "food": 30_000.0,
		"specialty": "equilibre", "hungry": false}
	atlas["tiles"]["1:1"] = {"city": "1:1", "building": "prevot", "level": 1}
	city.resources["vivres"] = 100_000.0
	_expect(Territory.perform(city, ["supply", "1:1"])["ok"], "Ysée · un ravitaillement part vers le bourg")
	Actions.advance(city, city.now + 3600)
	_expect(HeroEvents.caravans(city) == 2, "Ysée · le ravitaillement arrivé compte aussi")
	for i in 4:
		HeroEvents.note_caravan(city, city.now)
	HeroEvents.note_caravan(city, city.now, true)
	_expect(HeroEvents.caravans(city) == 6 and HeroEvents.progress(city, "ysee")["text"] == "Caravanes sans perte : 6 / 10",
		"Ysée · une caravane perdue ne compte pas ; la progression se lit « 6 / 10 »")
	var reopened := World.new(START)
	_expect(reopened.restore(JSON.parse_string(JSON.stringify(city.snapshot()))) and HeroEvents.caravans(reopened) == 6
		and Gallery.states_for(reopened)["ysee"]["event"]["value"] == 6, "Ysée · la progression est sauvegardée")
	for i in 3:
		HeroEvents.note_caravan(reopened, reopened.now)
	Actions.advance(reopened, reopened.now + 1)
	_expect(not Strategy.hero_status(reopened, "ysee")["trained"], "Ysée · neuf caravanes ne suffisent pas")
	HeroEvents.note_caravan(reopened, reopened.now)
	var report := Actions.advance(reopened, reopened.now + 2)
	_expect(Strategy.hero_status(reopened, "ysee")["trained"] and Strategy.selected_hero(reopened) == "flamme"
		and report["finished"].any(func(event: Dictionary) -> bool: return event.get("hero") == "ysee")
		and _titles(reopened, "Ysée Courteplume rejoint l’Académie") == 1 and "ysee" in HeroEvents.welcomed(reopened),
		"Ysée · la dixième caravane la fait venir, sans changer le chef de la troupe, avec une entrée de Chronique")
	for i in 12:
		HeroEvents.note_caravan(reopened, reopened.now)
	Actions.advance(reopened, reopened.now + 60)
	_expect(_titles(reopened, "Ysée Courteplume rejoint l’Académie") == 1 and HeroEvents.grant(reopened, "ysee", reopened.now, "event").is_empty()
		and not HeroEvents.earn(reopened, "ysee", reopened.now), "Ysée · l’exploit ne se déclenche qu’une fois par partie")
	_expect(HeroEvents.progress(reopened, "ysee")["text"] == "Caravanes sans perte : 10 / 10" and HeroEvents.rows(reopened).all(
		func(row: Dictionary) -> bool: return row["hero"] != "ysee"), "Ysée · arrivée, elle quitte la liste des héros à mériter")


## Bastien : première victoire contre une garnison ou une cité humaine. Constance : évacuation sans perte.
func _test_bastien_and_constance() -> void:
	var city := CityFixture.established(START)
	city.levels["academie"] = 2
	Strategy.ensure(city)
	city.strategy_data["heroes"]["flamme"] = true
	city.strategy_data["selected_hero"] = "flamme"
	city.strategy_data["units"]["garde"] = 400
	HeroEvents.note_expedition_victory(city, "foret", city.now)
	HeroEvents.note_expedition_victory(city, Strategy.PILLAGERS, city.now)
	HeroEvents.note_campaign_victory(city, "aube", city.now)
	HeroEvents.note_evacuation(city, 0, city.now)
	Actions.advance(city, city.now + 1)
	_expect(not Strategy.hero_status(city, "bastien")["trained"] and not Strategy.hero_status(city, "constance")["trained"],
		"Bastien et Constance · ni les esprits, ni les pillards, ni une case vide évacuée ne les font venir")
	var order := Actions.perform(city, "start_battle", ["tour", {"garde": 400}])
	_expect(order["ok"], "Bastien · l’assaut de la Garnison du Voile commence")
	Actions.advance(city, START + 6 * 3600)
	var won: bool = Strategy.battle(city).get("report", {}).get("winner") == "attacker"
	_expect(won and Strategy.hero_status(city, "bastien")["trained"] and _titles(city, "Bastien Rivet rejoint l’Académie") == 1,
		"Bastien · la victoire contre la garnison humaine du Voile le fait venir")
	HeroEvents.note_campaign_victory(city, "humains", city.now)
	Actions.advance(city, city.now + 60)
	_expect(_titles(city, "Bastien Rivet rejoint l’Académie") == 1, "Bastien · une seconde victoire ne le fait pas revenir")
	HeroEvents.note_evacuation(city, 3, city.now)
	Actions.advance(city, city.now + 1)
	HeroEvents.note_evacuation(city, 5, city.now)
	Actions.advance(city, city.now + 1)
	_expect(Strategy.hero_status(city, "constance")["trained"] and _titles(city, "Constance Delorme rejoint l’Académie") == 1,
		"Constance · l’évacuation sans perte la fait venir, une seule fois")


## Ancienne sauvegarde : un héros d’événement déjà formé le reste ; une formation lancée avant la décision
## se termine ; si l’exploit arrive avant, elle est remboursée. Une sauvegarde sans suivi démarre à zéro.
func _test_event_heroes_old_save() -> void:
	var city := CityFixture.established(START)
	city.levels["academie"] = 3
	Strategy.ensure(city)
	city.strategy_data["heroes"]["izel"] = true
	city.strategy_data["selected_hero"] = "izel"
	city.strategy_data["training"].append({"kind": "hero", "id": "ysee", "quantity": 1, "started_at": START, "due_at": START + 3600})
	var legacy := city.snapshot()
	legacy["strategy"].erase(HeroEvents.KEY)
	var reopened := World.new(START)
	_expect(reopened.restore(JSON.parse_string(JSON.stringify(legacy))), "Ancienne sauvegarde · elle se recharge")
	Strategy.ensure(reopened)
	_expect(Strategy.hero_status(reopened, "izel")["trained"] and Strategy.selected_hero(reopened) == "izel"
		and Strategy.hero_status(reopened, "ysee")["training"] and HeroEvents.caravans(reopened) == 0
		and Gallery.states_for(reopened)["constance"]["state"] == "event",
		"Ancienne sauvegarde · Izel reste formée, la formation d’Ysée continue, le suivi démarre à zéro")
	var herbs: float = reopened.resources["herbes"]
	for i in 10:
		HeroEvents.note_caravan(reopened, reopened.now)
	Actions.advance(reopened, reopened.now + 1)
	print("DEBUG ", herbs, " ", reopened.resources["herbes"], " ", reopened.storage_capacity("herbes"), " ", reopened.strategy_data["training"], " ", Strategy.hero_status(reopened, "ysee")["trained"])
	_expect(Strategy.hero_status(reopened, "ysee")["trained"] and reopened.strategy_data["training"].is_empty()
		and absf(reopened.resources["herbes"] - (herbs + 315.0)) < 1.0, "Ancienne sauvegarde · l’exploit d’Ysée rembourse sa formation en cours")
	var izel_save := World.new(START)
	_expect(izel_save.restore(JSON.parse_string(JSON.stringify(legacy))), "Ancienne sauvegarde · Izel formée se recharge")
	Actions.advance(izel_save, START + 600)
	_expect(not HeroEvents.has_joined(izel_save, "izel") and _titles(izel_save, "Izel Lieverre rejoint l’Académie") == 0,
		"Ancienne sauvegarde · Izel déjà formée n’a pas de seconde arrivée")
	Actions.advance(izel_save, START + 3600)
	_expect(Strategy.hero_status(izel_save, "ysee")["trained"] and not HeroEvents.has_joined(izel_save, "ysee"),
		"Ancienne sauvegarde · la formation d’Ysée lancée avant la décision se termine")


func _titles(world, title: String) -> int:
	return world.chronicle.filter(func(event: Dictionary) -> bool: return event["title"] == title).size()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)
