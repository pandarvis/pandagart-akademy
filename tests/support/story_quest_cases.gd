extends RefCounted
## Quêtes scénarisées (story_quests.gd) et quête pilote d’Agathe, « Le cachot oublié » : déclenchement à
## l’Académie III, enchaînement des étapes (durées, coût), les deux choix et leurs effets (expiration à
## 24 h comprise), Agathe obtenue ou perdue, sauvegarde et reprise au milieu de chaque étape, vallée par
## joueur (calcul côté serveur) et anciennes sauvegardes.
## Joué par tests/strategy_test.gd (suite de vérification) et tests/quest_test.gd (seul).

const CityFixture = preload("res://tests/support/city_fixture.gd")
const World = preload("res://scripts/world.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Strategy = preload("res://scripts/strategy.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const StoryQuests = preload("res://scripts/story_quests.gd")
const Gallery = preload("res://scripts/hero_gallery.gd")
const Notifications = preload("res://scripts/notifications.gd")
const Report = preload("res://scripts/absence_report.gd")
const Clock = preload("res://scripts/game_clock.gd")
const START := 1_800_000_000
const QUEST := "cachot"
const DAY := 24 * 3600

class Valley extends "res://scripts/game_valley.gd":
	var tick := 0
	var wall_msec := START * 1000

	func _monotonic_msec() -> int:
		return tick

	func _wall_msec() -> int:
		return wall_msec


var failures := 0
var _tree: SceneTree


func run(tree: SceneTree) -> int:
	_tree = tree
	var city := _trigger()
	var choice := _steps(city)
	if not choice.is_empty():
		_denounce(_copy(choice))
		_engage(_copy(choice))
	_old_saves()
	_valley()
	return failures


## Académie II → III : la quête commence, annoncée par la Chronique et par une notification.
func _trigger() -> World:
	var city := CityFixture.established(START)
	city.levels["academie"] = 2
	Strategy.ensure(city)
	Actions.advance(city, START + 10)
	_expect(StoryQuests.state(QUEST, city).is_empty() and StoryQuests.story(city).is_empty(),
		"Quête · rien ne se passe avant l’Académie III")
	_expect(not Strategy.train_hero(city, "agathe")["ok"] and Strategy.hero_status(city, "agathe")["message"] == "Rejoint l’Académie au terme d’une quête."
		and Strategy.joins_by_event("agathe") and Strategy.joins_by_quest("agathe") and not HeroEvents.is_event_hero("agathe"),
		"Quête · Agathe ne se forme plus : elle se mérite par la quête")
	var states := Gallery.states_for(city)
	_expect(states["agathe"]["state"] == "event" and states["agathe"]["event"]["short"] == "une affaire troublante à l’Académie (niveau III)",
		"Quête · la galerie grise Agathe avec l’indice « Une affaire troublante à l’Académie (niveau III) »")
	city.jobs["construction"] = {"id": "academie", "start": city.now, "end": city.now + 90}
	var wall := 1_900_000_000
	var notices := Notifications.deadlines(city, city.now, wall)
	var coming := notices.filter(func(event: Dictionary) -> bool: return event["id"] == "quete.cachot.debut")
	_expect(coming.size() == 1 and coming[0]["titre"] == "Trois élèves manquent à l’appel du soir." and coming[0]["date"] == wall + 90,
		"Quête · une notification annonce l’appel manqué à la fin du chantier de l’Académie III")
	var finished: Array = Actions.advance(city, city.now + 90)["finished"]
	var quest := StoryQuests.state(QUEST, city)
	_expect(city.building_level("academie") == 3 and quest.get("status") == "active" and quest.get("step") == "appel",
		"Quête · l’Académie III déclenche « Le cachot oublié »")
	var started := finished.filter(func(entry: Dictionary) -> bool: return entry.get("type") == "quest")
	_expect(started.size() == 1 and started[0]["title"] == "Quête · Le cachot oublié"
		and String(started[0]["detail"]).begins_with("Trois élèves manquent à l’appel du soir."),
		"Quête · la Chronique annonce les trois élèves manquants")
	var report := Report.build({"now": START, "resources": {}}, {"now": city.now, "resources": {}}, 3600, started)
	_expect(report["sections"].any(func(section: Dictionary) -> bool: return section["id"] == "quetes"),
		"Quête · le bilan d’absence range l’entrée sous « Quêtes »")
	_expect(StoryQuests.story(city).get("key") == "cachot/appel" and StoryQuests.journal(city).size() == 1
		and StoryQuests.journal(city)[0]["action"] == "Ouvrir l’enquête", "Quête · récit et carte de l’étape « Ouvrir l’enquête »")
	Actions.advance(city, city.now + 60)
	_expect(_count(city, "Quête · Le cachot oublié") == 1, "Quête · elle ne se déclenche qu’une fois")
	return city


## Enquête (30 min), fouille de la loge (herbes, 1 h), découverte, puis choix. Sauvegarde et reprise au
## milieu de chaque étape. Renvoie l’instantané de la cité au moment du choix.
func _steps(city: World) -> Dictionary:
	_expect(not Actions.perform(city, "story_quest", [QUEST, "denoncer"])["ok"]
		and not Actions.perform(city, "story_quest", ["inconnue", "act"])["ok"], "Quête · pas de choix ni de quête inventés")
	var opened := Actions.perform(city, "story_quest", [QUEST, "act"])
	_expect(opened["ok"] and int(opened["due_at"]) == city.now + 1800 and StoryQuests.story(city).is_empty(),
		"Enquête · « Ouvrir l’enquête » dure 30 min, sans coût")
	_expect(not Actions.perform(city, "story_quest", [QUEST, "act"])["ok"], "Enquête · une seule enquête à la fois")
	var due := int(opened["due_at"])
	var notices := Notifications.deadlines(city, city.now, 1_900_000_000)
	var closing := notices.filter(func(event: Dictionary) -> bool: return event["id"] == "quete.cachot.appel")
	_expect(closing.size() == 1 and closing[0]["titre"] == "L’enquête est close" and closing[0]["date"] == 1_900_000_000 + 1800
		and closing[0]["texte"] == "Des traces mènent à la loge de la concierge.",
		"Enquête · une notification annonce la fin de l’enquête")
	var reopened := _copy(city.snapshot())
	_expect(StoryQuests.job(reopened, QUEST).get("due_at") == due, "Enquête · la sauvegarde garde l’enquête en cours")
	Actions.advance(reopened, due - 1)
	_expect(StoryQuests.state(QUEST, reopened)["step"] == "appel", "Enquête · pas d’indice avant 30 min")
	Actions.advance(reopened, due)
	var quest := StoryQuests.state(QUEST, reopened)
	_expect(quest["step"] == "indice" and int(quest["step_at"]) == due and _count(reopened, "Le cachot oublié · L’enquête est close") == 1
		and StoryQuests.story(reopened).get("key") == "cachot/indice",
		"Indice · « Des traces mènent à la loge de la concierge. » à la fin de l’enquête")
	reopened.resources["herbes"] = 10.0
	_expect(Actions.perform(reopened, "story_quest", [QUEST, "act"])["message"] == "Ressources insuffisantes.",
		"Fouille · il faut des herbes pour les lanternes")
	reopened.resources["herbes"] = 100.0
	var search := Actions.perform(reopened, "story_quest", [QUEST, "act"])
	_expect(search["ok"] and is_equal_approx(reopened.resources["herbes"], 60.0) and int(search["due_at"]) == reopened.now + 3600,
		"Fouille · 40 herbes et 1 h")
	var middle := _copy(reopened.snapshot())
	# Long rattrapage hors ligne : l’étape suivante arrive à l’heure de l’échéance.
	Actions.advance(middle, int(search["due_at"]) + 5 * 3600)
	quest = StoryQuests.state(QUEST, middle)
	_expect(quest["step"] == "decouverte" and int(quest["step_at"]) == int(search["due_at"]),
		"Découverte · la fouille se termine à l’heure, même après une longue absence")
	var page := StoryQuests.story(middle)
	_expect(page.get("key") == "cachot/decouverte" and page.get("quote") == "On vous entendait jusque dans la cour. Ici, vous pourrez crier."
		and page.get("reveal") == true and page.get("hero") == "agathe", "Découverte · Agathe apparaît, avec sa citation")
	var resumed := _copy(middle.snapshot())
	_expect(StoryQuests.story(resumed).get("key") == "cachot/decouverte", "Découverte · la reprise garde le récit à lire")
	_expect(Actions.perform(resumed, "story_quest", [QUEST, "act"])["ok"] and StoryQuests.state(QUEST, resumed)["step"] == "choix",
		"Choix · « Décider de son sort » mène au choix")
	page = StoryQuests.story(resumed)
	var buttons: Array = page.get("buttons", [])
	_expect(page.get("key") == "cachot/choix" and buttons.size() == 2 and buttons[0]["label"] == "La dénoncer"
		and buttons[1]["label"] == "L’engager", "Choix · deux options : la dénoncer ou l’engager")
	var choice := _copy(resumed.snapshot())
	_expect(StoryQuests.story(choice).get("key") == "cachot/choix", "Choix · la reprise garde le choix à faire")
	choice.population = mini(choice.population, choice.housing_capacity() - 4_000)
	choice.resources["vivres"] = 400_000.0
	choice.resources["bois"] = 0.0
	return choice.snapshot()


## La dénoncer : Agathe perdue pour la partie, +2 habitants, production +10 % pendant 24 h.
func _denounce(city: World) -> void:
	var before := city.production_rates(true)
	var population := city.population
	var at := city.now
	var result := Actions.perform(city, "story_quest", [QUEST, "denoncer"])
	_expect(result["ok"] and StoryQuests.is_done(city, QUEST) and StoryQuests.outcome(city, QUEST) == "denoncer",
		"Dénoncer · la quête se termine")
	_expect(city.population == population + 2_000, "Dénoncer · deux habitants arrivent")
	var after := city.production_rates(true)
	_expect(is_equal_approx(after["bois"], before["bois"] * 1.1) and is_equal_approx(after["herbes"], before["herbes"] * 1.1)
		and is_equal_approx(after["vivres"], before["vivres"]), "Dénoncer · production +10 % (sauf vivres)")
	_expect(StoryQuests.is_lost(city, "agathe") and Strategy.hero_status(city, "agathe")["message"] == "A quitté l’Académie."
		and Gallery.states_for(city)["agathe"]["state"] == "lost" and not Strategy.hero_status(city, "agathe")["trained"],
		"Dénoncer · Agathe quitte l’Académie (grisée « A quitté l’Académie »)")
	_expect(StoryQuests.story(city).get("key") == "cachot/fin" and StoryQuests.journal(city).is_empty()
		and _count(city, "Le cachot oublié · Agathe dénoncée") == 1, "Dénoncer · récit de fin et Chronique")
	_expect(Actions.perform(city, "story_quest", [QUEST, StoryQuests.READ])["ok"] and StoryQuests.story(city).is_empty(),
		"Dénoncer · le récit de fin se lit une fois")
	var saved := _copy(city.snapshot())
	_expect(StoryQuests.is_lost(saved, "agathe") and is_equal_approx(saved.production_rates(true)["bois"], before["bois"] * 1.1),
		"Dénoncer · la sauvegarde garde la perte et le bonus")
	_expect(is_equal_approx(_bonus(saved, at + DAY - 1), 1.1) and is_equal_approx(_bonus(saved, at + DAY), 1.0),
		"Dénoncer · le bonus s’arrête à 24 h")
	# 30 h hors ligne d’un coup : 24 h à +10 %, puis 6 h au rythme normal.
	saved.advance_to(at + 30 * 3600)
	var expected: float = before["bois"] * (24.0 * 1.1 + 6.0)
	_expect(absf(saved.resources["bois"] - expected) < expected * 0.005,
		"Dénoncer · le rattrapage applique le bonus à l’heure exacte (%.1f bois pour %.1f attendus)" % [saved.resources["bois"], expected])
	Actions.advance(saved, saved.now + 60)
	_expect(StoryQuests.effects(saved).is_empty() and is_equal_approx(saved.production_rates(true)["bois"], before["bois"]),
		"Dénoncer · le bonus expiré disparaît de la sauvegarde")
	_expect(not Strategy.train_hero(saved, "agathe")["ok"] and not StoryQuests.can_trigger(saved, QUEST)
		and not Actions.perform(saved, "story_quest", [QUEST, "engager"])["ok"] and Gallery.states_for(saved)["agathe"]["state"] == "lost",
		"Dénoncer · Agathe n’est plus jamais obtenable dans cette partie")


## L’engager : Agathe rejoint l’Académie (niveau 1, scène d’arrivée), croissance −10 % pendant 24 h.
func _engage(city: World) -> void:
	# Serre de la cité de test : 18 vivres par heure ; 14 habitants laissent un excédent pour grandir.
	city.population = city.housing_capacity() - 10_000
	var at := city.now
	var result := Actions.perform(city, "story_quest", [QUEST, "engager"])
	Strategy.ensure(city)
	_expect(result["ok"] and Strategy.hero_status(city, "agathe")["trained"] and Strategy.hero_level(city, "agathe") == 1
		and HeroEvents.joined(city)["agathe"]["source"] == StoryQuests.SOURCE and "agathe" in HeroEvents.welcomed(city)
		and _count(city, "Agathe Cléclose rejoint l’Académie") == 1, "Engager · Agathe rejoint l’Académie au niveau 1, avec sa scène d’arrivée")
	_expect(Gallery.states_for(city)["agathe"]["state"] == "trained" and not StoryQuests.is_lost(city, "agathe"),
		"Engager · Agathe en couleurs dans la galerie")
	_expect(city.growth_period() == 4000 and StoryQuests.story(city).get("key") == "cachot/fin"
		and _count(city, "Le cachot oublié · Agathe engagée") == 1, "Engager · croissance −10 % : un habitant toutes les 66 min 40 s")
	_expect(city.food_balance_per_hour() > 0.0 and city.population < city.housing_capacity() - 2,
		"Engager · la cité de test grandit (vivres et logements)")
	var population := city.population
	city._population_progress = 0
	city.advance_to(at + 3600)
	_expect(city.population == population, "Engager · pas d’habitant après une heure pendant le malus")
	city.advance_to(at + 4000)
	_expect(city.population == population + 1_000, "Engager · un habitant après 66 min 40 s")
	var saved := _copy(city.snapshot())
	saved.advance_to(at + DAY - 100)
	# Au rythme du malus, la cité a rattrapé ses vivres : on la remet en excédent pour la mesure.
	saved.population = saved.housing_capacity() - 10_000
	saved.resources["vivres"] = 400_000.0
	saved._population_progress = 3800
	population = saved.population
	saved.advance_to(at + DAY - 1)
	_expect(saved.population == population, "Engager · encore le malus juste avant 24 h")
	saved.advance_to(at + DAY + 1)
	_expect(saved.population == population + 1_000 and saved.growth_period() == 3600,
		"Engager · à 24 h, le malus s’arrête et la croissance reprend son rythme")
	Actions.advance(saved, saved.now + 10)
	_expect(StoryQuests.effects(saved).is_empty() and Strategy.hero_status(saved, "agathe")["trained"]
		and not StoryQuests.can_trigger(saved, QUEST), "Engager · Agathe reste, la quête ne revient pas")


## Anciennes sauvegardes : sans état de quête, la quête démarre à l’Académie III ; Agathe déjà formée (ou
## en formation) le reste et la quête ne se déclenche pas.
func _old_saves() -> void:
	var city := CityFixture.established(START)
	city.levels["academie"] = 3
	Strategy.ensure(city)
	var legacy := city.snapshot()
	legacy["strategy"].erase(StoryQuests.KEY)
	var reopened := _copy(legacy)
	_expect(reopened.production_rates(true)["bois"] > 0.0 and reopened.growth_period() == 3600,
		"Ancienne sauvegarde · sans quête, production et croissance normales")
	Actions.advance(reopened, START + 60)
	_expect(StoryQuests.is_active(reopened, QUEST), "Ancienne sauvegarde · l’Académie III déjà atteinte déclenche la quête au retour")
	var trained := legacy.duplicate(true)
	trained["strategy"]["heroes"]["agathe"] = true
	var kept := _copy(trained)
	Actions.advance(kept, START + 60)
	_expect(Strategy.hero_status(kept, "agathe")["trained"] and StoryQuests.state(QUEST, kept).is_empty()
		and Gallery.states_for(kept)["agathe"]["state"] == "trained", "Ancienne sauvegarde · Agathe déjà formée reste, sans quête")
	var training := legacy.duplicate(true)
	training["strategy"]["training"].append({"kind": "hero", "id": "agathe", "quantity": 1, "started_at": START, "due_at": START + 600})
	var waiting := _copy(training)
	Actions.advance(waiting, START + 60)
	_expect(StoryQuests.state(QUEST, waiting).is_empty() and Strategy.hero_status(waiting, "agathe")["training"],
		"Ancienne sauvegarde · une formation d’Agathe en cours continue, sans quête")
	Actions.advance(waiting, START + 700)
	_expect(Strategy.hero_status(waiting, "agathe")["trained"] and StoryQuests.state(QUEST, waiting).is_empty(),
		"Ancienne sauvegarde · la formation d’Agathe lancée avant la décision se termine")
	var broken := legacy.duplicate(true)
	broken["strategy"][StoryQuests.KEY] = {"quests": {QUEST: {"status": "active", "step": "???"}}, "effects": [{"kind": "production"}]}
	var repaired := _copy(broken)
	_expect(is_equal_approx(StoryQuests.Effects.production_factor(repaired, START), 1.0), "Sauvegarde abîmée · un effet invalide est ignoré")


## Vallée : le serveur calcule les quêtes de chaque siège ; l’autre siège n’en voit rien. Reprise du
## serveur au milieu d’une étape.
func _valley() -> void:
	var folder := "res://build/quete-vallee-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var codes := PackedStringArray(["quete-un", "quete-deux"])
	var host := Valley.new()
	host._host_clock = Clock.new(1000)
	_tree.root.add_child(host)
	var error := host.serve("127.0.0.1", 0, folder, codes)
	_expect(error == OK, "Vallée · le serveur de test démarre")
	if error != OK:
		host.free()
		return
	var first: World = host._worlds[1]
	var second: World = host._worlds[2]
	first.levels["academie"] = 3
	second.levels["academie"] = 2
	host.tick += 10
	host._advance(1)
	_expect(StoryQuests.is_active(host._worlds[1], QUEST) and StoryQuests.state(QUEST, host._worlds[2]).is_empty(),
		"Vallée · seul le siège à l’Académie III reçoit la quête")
	var refused := host._commit_order(2, "story_quest", [QUEST, "act"], "quete-refus", host._order_requests["2"])
	var opened := host._commit_order(1, "story_quest", [QUEST, "act"], "quete-enquete", host._order_requests["1"])
	_expect(not refused["ok"] and opened["ok"] and not StoryQuests.job(host._worlds[1], QUEST).is_empty(),
		"Vallée · le serveur lance l’enquête du siège 1 et refuse celle du siège 2")
	var due := int(opened["due_at"])
	host.tick += 600
	host._advance(1)
	host.free()
	# Redémarrage du serveur au milieu de l’enquête : l’échéance est conservée.
	host = Valley.new()
	host._host_clock = Clock.new(1000)
	host.tick = 0
	host.wall_msec += 1300
	_tree.root.add_child(host)
	error = host.serve("127.0.0.1", 0, folder, codes)
	_expect(error == OK and StoryQuests.job(host._worlds[1], QUEST).get("due_at") == due,
		"Vallée · la sauvegarde du serveur garde l’enquête en cours")
	if error == OK:
		host.tick += 600
		host._advance(1)
		_expect(StoryQuests.state(QUEST, host._worlds[1]).get("step") == "indice" and int(StoryQuests.state(QUEST, host._worlds[1])["step_at"]) == due,
			"Vallée · l’enquête se termine côté serveur, à l’heure")
		host._worlds[2].levels["academie"] = 3
		host._advance(2)
		_expect(StoryQuests.state(QUEST, host._worlds[2]).get("step") == "appel"
			and StoryQuests.state(QUEST, host._worlds[1]).get("step") == "indice", "Vallée · chaque joueur suit sa propre quête")
	host.free()
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


static func _bonus(world: World, at: int) -> float:
	return StoryQuests.Effects.production_factor(world, at)


func _copy(snapshot: Dictionary) -> World:
	var world := World.new(START)
	_expect(world.restore(JSON.parse_string(JSON.stringify(snapshot))), "Sauvegarde · la cité se recharge")
	Strategy.ensure(world)
	return world


func _count(world: World, title: String) -> int:
	return world.chronicle.filter(func(event: Dictionary) -> bool: return event["title"] == title).size()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)
