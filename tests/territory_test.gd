extends SceneTree

const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const START := 1_800_000_000
var failures := 0
var Territory: GDScript


func _initialize() -> void:
	if not ResourceLoader.exists("res://scripts/territory.gd"):
		_expect(false, "Le moteur doit permettre de rattacher et construire sur une case")
		quit(failures)
		return
	Territory = load("res://scripts/territory.gd")
	_check_shared_format()
	_check_frontier()
	_check_damage()
	_check_borough()
	_check_legacy_and_clock()
	_check_old_hex_save()
	if failures == 0:
		print("OK — cases, influence locale, chantier, fortin, bourgs et recherche hors ligne")
	quit(failures)


func _check_shared_format() -> void:
	var world := World.new(START)
	var atlas: Dictionary = Territory.map_state(world)
	_expect(atlas["seats"].keys() == ["1"], "Une partie solo a un seul siège")
	_expect(atlas["seats"]["1"]["capital"] == "0:0", "Le siège solo gouverne Pandagart")
	_expect(atlas["kingdoms"].get("-3:0", {}).get("id") == "aube", "Clairval figure sur la carte solo")
	_expect(Territory.perform(world, ["claim", "1:0", "0:0"])["ok"], "Le siège solo émet un ordre sur cette carte")
	_expect(atlas["seats"]["1"]["claims"].has("0:0"), "Le rattachement solo est enregistré dans la carte commune")


func _check_old_hex_save() -> void:
	var saved := World.new(START).snapshot()
	saved["strategy"]["territoires_hexagones"] = {
		"at": START, "population_at": START + 3600, "claims": {}, "supplies": {},
		"research": {}, "surveyed": false,
		"work": {"0:0": {"tile": "1:0", "kind": "scierie", "action": "build", "start": START, "end": START + 40}},
		"cities": {"0:0": {"name": "Pandagart", "population": 24, "food": 68.0, "specialty": "equilibre", "hungry": false}},
		"tiles": {"0:0": {"city": "0:0", "building": "academie", "level": 1}, "1:0": {"city": "0:0", "building": "", "level": 0}},
	}
	var restored := World.new(START)
	_expect(restored.restore(JSON.parse_string(JSON.stringify(saved))), "La sauvegarde solo hexagonale existante est lisible")
	_tick(restored, 40)
	_expect(Territory.tile(restored, "1:0").get("building") == "scierie", "L’ancien chantier reprend après le chargement")


func _fixture() -> World:
	var world := World.new(START)
	for id in world.resources:
		world.resources[id] = 10000.0
	Territory.prepare(world, START)
	return world


func _check_frontier() -> void:
	var world := _fixture()
	_expect(Territory.tile(world, "0:0").get("building") == "academie", "La capitale se trouve sur un hexagone")
	_expect(not Territory.perform(world, ["claim", "2:0", "0:0"])["ok"], "Une case lointaine exige une frontière contiguë")
	_expect(not Territory.perform(world, ["build", "1:0", "scierie"])["ok"], "Une exploitation demande la maîtrise de sa case")
	_claim(world, "1:0")
	var before: float = Territory.pressure(world, "0:0", "1:-1")
	_expect(not Territory.perform(world, ["build", "1:0", "mine"])["ok"], "Une forêt ne reçoit pas une mine")
	_build(world, "1:0", "scierie")
	_expect(Territory.pressure(world, "0:0", "1:-1") > before, "La scierie émet de l’influence sur un hexagone voisin")
	var wood: float = world.resources["bois"]
	var hourly: float = world.production_rates()["bois"] + Territory.yield_rates(world)["bois"]
	_tick(world, 60)
	_expect(is_equal_approx(world.resources["bois"], wood + hourly / 60.0), "La scierie livre son bois une fois")
	_claim(world, "1:-1")
	_build(world, "1:-1", "fortin")
	_expect(Territory.is_protected(world, "1:0"), "Un fortin protège la scierie voisine")

	var folder := "user://territory-test-%s" % Time.get_ticks_usec()
	_expect(Store.new(folder).save(world), "La carte et les bâtiments sont sauvegardés")
	var restored: World = Store.new(folder).load_world(world.now)
	_expect(Territory.tile(restored, "1:0").get("building") == "scierie", "La relance retrouve le bâtiment et sa case")
	_expect(Territory.is_protected(restored, "1:0"), "La relance reconstruit la protection")
	for slot in ["a.json", "b.json"]:
		DirAccess.remove_absolute(folder.path_join(slot))
	DirAccess.remove_absolute(folder)


func _check_damage() -> void:
	var world := _fixture()
	_claim(world, "1:0")
	_claim(world, "2:0")
	_build(world, "2:0", "scierie")
	var raid := int(Territory.tile(world, "2:0")["raid_at"])
	_tick(world, raid - world.now + 1)
	_expect(Territory.tile(world, "2:0").get("damaged", false), "Un raid annoncé peut endommager une exploitation")
	_expect(Territory.yield_rates(world).get("bois", 0.0) == 0.0, "Une scierie endommagée interrompt sa production")
	_expect(Territory.perform(world, ["repair", "2:0"])["ok"], "Une exploitation peut être réparée")
	_tick(world, 360)
	_expect(Territory.yield_rates(world).get("bois", 0.0) > 0.0, "La réparation rétablit la production")
	_expect(not Territory.tile(world, "2:0").has("raid_at"), "Une réparation entraîne la levée de la seconde menace")

	var protected := _fixture()
	_claim(protected, "1:0")
	_build(protected, "1:0", "fortin")
	_claim(protected, "2:0")
	_build(protected, "2:0", "scierie")
	_tick(protected, int(Territory.tile(protected, "2:0")["raid_at"]) - protected.now + 1)
	_expect(not Territory.tile(protected, "2:0").get("damaged", false), "Le fortin repousse un raid sur une case voisine")

	var exposed := _fixture()
	_claim(exposed, "1:0")
	_claim(exposed, "2:0")
	_build(exposed, "2:0", "scierie")
	var second: int = int(Territory.tile(exposed, "2:0")["raid_at"]) + Territory.FOLLOW_UP_RAID
	_tick(exposed, second - exposed.now + 1)
	var ruins: Dictionary = Territory.tile(exposed, "2:0")
	_expect(ruins["building"].is_empty() and ruins["city"] == "0:0", "La seconde attaque détruit l’exploitation exposée et laisse son emplacement")


func _check_borough() -> void:
	var world := _fixture()
	_claim(world, "1:1")
	_build(world, "1:1", "prevot")
	_expect(Territory.city(world, "1:1").get("population", 0) > 0, "Une Maison du prévôt fonde un bourg")
	_expect(Territory.perform(world, ["claim", "2:1", "1:1"])["ok"], "Le bourg peut diriger sa propre expansion")
	_expect(Territory.perform(world, ["specialty", "1:1", "recherche"])["ok"], "Le bourg peut se spécialiser en recherche")
	_expect(Territory.perform(world, ["research"])["ok"], "L’académie peut lancer une étude")
	var rate: float = Territory.research_rate(world)
	_expect(rate > Territory.base_research_rate(), "Le bourg savant accélère le projet")
	var finish: int = int(Territory.state(world)["research"]["remaining"] / rate) + 2
	_tick(world, finish)
	_expect(Territory.state(world)["surveyed"], "Le projet avance pendant l’absence")
	_expect(Territory.perform(world, ["supply", "1:1"])["ok"], "Une caravane peut partir de la capitale")
	var before: float = Territory.city(world, "1:1")["food"]
	_tick(world, 180)
	_expect(Territory.city(world, "1:1")["food"] > before, "La livraison ravitaille le bourg")
	var population: int = Territory.city(world, "1:1")["population"]
	_tick(world, 3 * 86400)
	_expect(Territory.city(world, "1:1")["population"] < population, "Une pénurie prolongée réduit la population")
	_expect(Territory.tile(world, "2:1").get("city") == "1:1", "La nouvelle case relève du bourg")
	_expect(Territory.perform(world, ["build", "2:1", "ferme"])["ok"], "Le bourg peut établir sa propre exploitation")
	Territory.perform(world, ["specialty", "1:1", "vivres"])
	_expect(Territory.perform(world, ["supply", "1:1"])["ok"], "Un bourg après la pénurie peut être ravitaillé de nouveau")
	_tick(world, 3 * 86400)
	_expect(Territory.city(world, "1:1")["population"] > 0, "Une ferme et le ravitaillement permettent un repeuplement")


func _check_legacy_and_clock() -> void:
	var world := World.new(START)
	world.strategy_data["frontier"] = {"claims": {"futaies_basses": {"owner": "1", "at": START - 3600}}}
	Territory.prepare(world, START)
	_expect(Territory.tile(world, "1:0").get("city") == "0:0", "Un avant-poste d’une ancienne sauvegarde reste détenu")
	var offline := _fixture()
	_claim(offline, "1:0")
	_build(offline, "1:0", "scierie")
	_expect(Territory.perform(offline, ["claim", "1:-1", "0:0"])["ok"], "Le prochain rattachement peut rester en cours")
	var resumed := World.new(offline.now)
	_expect(resumed.restore(offline.snapshot().duplicate(true)), "Le reste du chantier et ses dates se rechargent")
	_tick(offline, 6 * 3600)
	for hour in 6:
		_tick(resumed, 3600)
	_expect(is_equal_approx(offline.resources["bois"], resumed.resources["bois"]),
		"Un rattrapage groupé livre le même bois que plusieurs visites")
	var offline_state: Dictionary = Territory.state(offline)
	var resumed_state: Dictionary = Territory.state(resumed)
	_expect(offline_state["tiles"] == resumed_state["tiles"] and offline_state["claims"] == resumed_state["claims"],
		"Les rattachements sont identiques avec ou sans relances")
	var offline_city: Dictionary = Territory.city(offline, "0:0")
	var resumed_city: Dictionary = Territory.city(resumed, "0:0")
	_expect(offline_city["population"] == resumed_city["population"] and is_equal_approx(offline_city["food"], resumed_city["food"]),
		"La population et le grenier avancent au même rythme avec ou sans visites")


func _claim(world: World, id: String) -> void:
	_expect(Territory.perform(world, ["claim", id, "0:0"])["ok"], "La capitale vise la case " + id)
	_tick(world, 500)
	_expect(Territory.tile(world, id).get("city") == "0:0", "La case rejoint la capitale " + id)


func _build(world: World, id: String, kind: String) -> void:
	_expect(Territory.perform(world, ["build", id, kind])["ok"], "Le chantier extérieur peut démarrer " + kind)
	_tick(world, 500)
	_expect(Territory.tile(world, id).get("building") == kind, "Le chantier achève " + kind)


func _tick(world: World, seconds: int) -> void:
	Territory.advance(world, world.now + seconds)
	world.advance_to(world.now + seconds)


func _expect(result: bool, message: String) -> void:
	if not result:
		failures += 1
		printerr("ÉCHEC — ", message)
