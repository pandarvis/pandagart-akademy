extends "res://tests/support/muted_scene_tree.gd"

const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Map = preload("res://scripts/territory_map.gd")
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
	_check_hex_expansion()
	_check_damage()
	_check_borough()
	_check_offline_clock()
	_check_old_hex_save()
	_check_partly_migrated_solo(false)
	_check_partly_migrated_solo(true)
	_check_legacy_compensation()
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
	saved["resources"]["bois"] = 123.5
	saved["strategy"]["frontier"] = {"epoch": START - 3600, "claims": {
		"futaies_basses": {"owner": "1", "at": START - 3600},
		"prairie_lunaire": {"owner": "1", "at": START - 1800},
		"schiste": {"owner": "1", "at": START - 1800},
	}}
	saved["strategy"]["frontier_harvest"] = {"futaies_basses": START - 1800}
	saved["strategy"]["territoires_hexagones"] = {
		"at": START, "population_at": START + 3600, "supplies": {},
		"claims": {"0:0": {"tile": "1:-1", "start": START, "remaining": 500.0}},
		"research": {}, "surveyed": false,
		"work": {"1:1": {"tile": "1:0", "kind": "scierie", "action": "build", "start": START, "end": START + 40}},
		"cities": {
			"0:0": {"name": "Pandagart", "population": 24, "food": 68.0, "specialty": "equilibre", "hungry": false},
			"1:1": {"name": "Bourg du Gué", "population": 12, "food": 150.0, "specialty": "equilibre", "hungry": false},
		},
		"tiles": {
			"0:0": {"city": "0:0", "building": "academie", "level": 1},
			"0:1": {"city": "0:0", "building": "ferme", "level": 1},
			"1:0": {"city": "1:1", "building": "", "level": 0},
			"1:1": {"city": "1:1", "building": "prevot", "level": 1},
		},
	}
	var folder := _write_legacy_solo(saved)
	var store := Store.new(folder)
	var restored: World = store.load_world(START)
	var atlas: Dictionary = restored.strategy_data.get("territoires_hexagones", {})
	_expect(Territory.valid_map(atlas, ["1"]), "Le chargement solo convertit la carte au format partagé")
	_expect(restored.resources["bois"] == 123.5, "La migration conserve le stock solo")
	_expect(not restored.strategy_data.has("frontier") and not restored.strategy_data.has("frontier_harvest"),
		"Le chargement retire les anciennes données du registre solo")
	var occupied: Dictionary = Territory.tile(restored, "1:0")
	_expect(occupied.get("city") == "1:1" and occupied.get("building") == "" and occupied.get("level") == 0,
		"La migration préserve la parcelle déjà occupée et son chantier")
	_expect(Territory.tile(restored, "2:-1").get("city") == "0:0", "L’avant-poste en conflit rejoint la case libre la plus proche")
	_expect(Territory.tile(restored, "2:1").get("city") == "0:0", "Un avant-poste rejoint son hexagone de référence")
	_expect(Territory.tile(restored, "2:0").get("city") == "0:0",
		"Un avant-poste déplacé par la migration d’un autre avant-poste reçoit lui aussi une case")
	_tick(restored, 40)
	_expect(Territory.tile(restored, "1:0").get("building") == "scierie", "L’ancien chantier reprend après le chargement")
	_expect(Territory.perform(restored, ["build", "2:1", "ferme"])["ok"], "Une case migrée accepte un ordre hexagonal")
	_expect(store.save(restored), "La sauvegarde solo réécrit la carte migrée")
	var reopened: World = Store.new(folder).load_world(restored.now)
	_expect(Territory.map_state(reopened) == JSON.parse_string(JSON.stringify(Territory.map_state(restored), "", false, true)),
		"La relance n’ajoute aucune autre case")
	_remove_solo_save(folder)


func _check_partly_migrated_solo(shared: bool) -> void:
	var saved := World.new(START).snapshot()
	var atlas: Dictionary = Territory.new_map(START)
	atlas["tiles"]["1:0"] = {"city": "0:0", "building": "scierie", "level": 1}
	saved["strategy"]["territoires_hexagones"] = atlas if shared else _old_solo_map(atlas)
	saved["strategy"]["frontier"] = {"epoch": START - 3600, "claims": {
		"futaies_basses": {"owner": "1", "at": START - 3600},
		"prairie_lunaire": {"owner": "1", "at": START - 1800},
	}}
	var folder := _write_legacy_solo(saved)
	var restored: World = Store.new(folder).load_world(START)
	var tiles: Dictionary = Territory.map_state(restored)["tiles"]
	_expect(tiles.size() == atlas["tiles"].size() + 1 and tiles.get("1:0", {}).get("building") == "scierie",
		"Une case déjà reprise dans la carte partagée conserve son bâtiment sans être attribuée deux fois")
	_expect(tiles.get("2:1", {}).get("city") == "0:0", "Un avant-poste absent de la carte partagée est repris")
	_remove_solo_save(folder)


func _check_legacy_compensation() -> void:
	var saved := World.new(START).snapshot()
	var atlas: Dictionary = Territory.new_map(START)
	atlas["cities"]["1:1"] = atlas["cities"]["0:0"].duplicate()
	atlas["cities"]["1:1"]["name"] = "Bourg du Gué"
	atlas["tiles"]["1:1"] = {"city": "1:1", "building": "prevot", "level": 1}
	atlas["tiles"]["1:0"] = {"city": "1:1", "building": "scierie", "level": 1}
	for q in range(-Map.RADIUS, Map.RADIUS + 1):
		for r in range(-Map.RADIUS, Map.RADIUS + 1):
			var cell := Vector2i(q, r)
			var id := Map.key(cell)
			if Map.distance(cell) <= Map.RADIUS and Map.terrain(cell) != "eau" \
					and not atlas["tiles"].has(id) and not atlas["kingdoms"].has(id):
				atlas["tiles"][id] = {"city": "0:0", "building": "", "level": 0}
	saved["strategy"]["territoires_hexagones"] = atlas
	saved["strategy"]["frontier"] = {"epoch": START, "claims": {"futaies_basses": {"owner": "1", "at": START}}}
	var folder := _write_legacy_solo(saved)
	var store := Store.new(folder)
	var restored: World = store.load_world(START + 60)
	_expect(restored.resources["ecus"] == saved["resources"]["ecus"] + 25, "Une carte pleine compense l’avant-poste en écus")
	_expect(Territory.map_state(restored) == JSON.parse_string(JSON.stringify(atlas)), "La compensation préserve toutes les cases")
	_expect(restored.chronicle.any(func(entry: Dictionary) -> bool: return "25 écus" in entry["detail"] and entry["at"] == START + 60),
		"La compensation apparaît dans la chronique")
	_expect(store.save(restored), "Le paiement de la compensation est sauvegardé")
	var reopened: World = Store.new(folder).load_world(START)
	_expect(reopened.resources["ecus"] == restored.resources["ecus"], "La compensation ne se répète pas à la relance")
	_remove_solo_save(folder)


func _old_solo_map(atlas: Dictionary) -> Dictionary:
	var old_map: Dictionary = atlas["seats"]["1"].duplicate()
	old_map.erase("capital")
	old_map["tiles"] = atlas["tiles"].duplicate(true)
	old_map["cities"] = atlas["cities"].duplicate(true)
	for city: Dictionary in old_map["cities"].values():
		city.erase("seat")
	return old_map


func _write_legacy_solo(saved: Dictionary) -> String:
	var folder := "user://territory-legacy-test-%s" % Time.get_ticks_usec()
	_expect(DirAccess.make_dir_recursive_absolute(folder) == OK, "Le dossier de sauvegarde solo est accessible")
	var file := FileAccess.open(folder.path_join("a.json"), FileAccess.WRITE)
	if file == null:
		_expect(false, "Le test peut écrire la sauvegarde solo historique")
	else:
		file.store_string(JSON.stringify({"version": 1, "revision": 1, "world": saved}))
		file.close()
	return folder


func _remove_solo_save(folder: String) -> void:
	for slot in ["a.json", "b.json"]:
		DirAccess.remove_absolute(folder.path_join(slot))
	DirAccess.remove_absolute(folder)


func _fixture() -> World:
	var world := World.new(START)
	for id in world.resources:
		world.resources[id] = 10000.0
	Territory.prepare(world, START)
	return world


func _check_hex_expansion() -> void:
	var world := _fixture()
	world.resources["bois"] = 1000.0
	_expect(Territory.tile(world, "0:0").get("building") == "academie", "La capitale se trouve sur un hexagone")
	_expect(not Territory.perform(world, ["claim", "2:0", "0:0"])["ok"], "Une case lointaine exige une frontière contiguë")
	_expect(not Territory.perform(world, ["build", "1:0", "scierie"])["ok"], "Une exploitation demande la maîtrise de sa case")
	_claim(world, "1:0")
	var before: float = Territory.pressure(world, "0:0", "1:-1")
	_expect(not Territory.perform(world, ["build", "1:0", "mine"])["ok"], "Une forêt ne reçoit pas une mine")
	_build(world, "1:0", "scierie")
	_expect(Territory.pressure(world, "0:0", "1:-1") > before, "La scierie émet de l’influence sur un hexagone voisin")
	_expect(world.assign_workers("1:0", 1), "La scierie accueille un bûcheron")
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
	_remove_solo_save(folder)


func _check_damage() -> void:
	var world := _fixture()
	_claim(world, "1:0")
	_claim(world, "2:0")
	_build(world, "2:0", "scierie")
	_expect(world.assign_workers("2:0", 1), "La scierie accueille un bûcheron avant le raid")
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


func _check_offline_clock() -> void:
	var offline := _fixture()
	_claim(offline, "1:0")
	_build(offline, "1:0", "scierie")
	_expect(offline.assign_workers("1:0", 1), "La scierie livre du bois pendant l’absence")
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


func _expect(result: bool, message: String) -> void:
	if not result:
		failures += 1
		printerr("ÉCHEC — ", message)
