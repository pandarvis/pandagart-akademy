extends "res://tests/support/muted_scene_tree.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")
const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Map = preload("res://scripts/territory_map.gd")
const Influence = preload("res://scripts/territory_influence.gd")
const Actions = preload("res://scripts/city_actions.gd")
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
	_check_influence_capacity()
	_check_unstable_order_and_yield()
	_check_unstable_loss()
	_check_unstable_recovery()
	_check_unstable_offline()
	_check_influence_old_save()
	_check_purchased_stability()
	_check_paid_claim()
	_check_v2_layout()
	_check_v2_land_routes()
	_check_v2_maps()
	_check_new_solo()
	_check_v2_rules()
	_check_v2_lunargent_terrain()
	_check_v2_terrain_in_existing_game()
	_check_v2_essence_quality()
	_check_v2_amber_in_existing_game()
	_check_historic_untouched()
	_check_claim_effort_from_seat_capitals(Map.HISTORIC)
	_check_claim_effort_from_seat_capitals(V2)
	_check_claim_effort_from_seat_capitals(V3)
	_check_v3_frozen_map()
	_check_v3_layout()
	_check_v3_land_routes()
	_check_v3_regions()
	_check_v3_seats_mirror()
	_check_v3_rules()
	_check_claim_effort_from_bourg()
	if failures == 0:
		print("OK — cases, influence locale, chantier, fortin, bourgs, recherche hors ligne, capacité d’influence et géographies")
	quit(failures)


func _check_purchased_stability() -> void:
	var world := World.new(START)
	world.resources["ecus"] = 500.0
	var atlas: Dictionary = Territory.map_state(world)
	for id in ["1:0", "1:-1", "2:-1", "2:0", "3:0"]:
		atlas["tiles"][id] = {"city": "0:0", "building": "", "level": 0}
	Influence.update(atlas, "1", world.population, 1, START)
	var target := "3:0"
	_expect(Territory.perform(world, ["stabilize", target])["ok"], "Une case instable peut être stabilisée contre des écus")
	var first_price: float = 500.0 - world.resources["ecus"]
	_expect(first_price > 0 and not Territory.perform(world, ["stabilize", target])["ok"],
		"La protection payée ne peut être empilée d’avance")
	Influence.update(atlas, "1", world.population, 1, START + Influence.GRACE)
	_expect(atlas["tiles"].has(target), "Le délai de perte de la case est suspendu pendant la protection")
	world.now += Influence.GRACE
	var before: float = world.resources["ecus"]
	_expect(Territory.perform(world, ["stabilize", target])["ok"] and before - world.resources["ecus"] > first_price,
		"Le renouvellement consécutif coûte davantage")
	_expect(Territory.valid_map(atlas, ["1"]), "La protection payée peut être enregistrée dans la carte")
	Influence.update(atlas, "1", world.population, 1, START + 3 * Influence.GRACE)
	_expect(not atlas["tiles"].has(target), "Sans nouveau paiement la case retrouve son échéance de perte")


func _check_paid_claim() -> void:
	var world := World.new(START)
	var atlas: Dictionary = Territory.map_state(world)
	_expect(Territory.perform(world, ["claim", "1:0", "0:0"])["ok"], "Lancement du rattachement à accélérer")
	var claims: Dictionary = atlas["seats"]["1"]["claims"]
	var before: float = claims["0:0"]["remaining"]
	world.resources["ecus"] = 0.0
	_expect(not Territory.perform(world, ["accelerate_claim", "1:0"])["ok"] and claims["0:0"]["remaining"] == before,
		"Un ordre non finançable laisse le rattachement intact")
	world.resources["ecus"] = 100.0
	_expect(Territory.perform(world, ["accelerate_claim", "1:0"])["ok"]
		and is_equal_approx(claims["0:0"]["remaining"], before / 2.0) and world.resources["ecus"] < 100.0,
		"L’accélération débite les écus et écourte le rattachement en cours")
	Actions.advance(world, START + 25)
	_expect(atlas["tiles"].has("1:0"), "La ville termine plus tôt le rattachement accéléré")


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
			"0:0": {"name": "Pandagart", "population": 24_000, "food": 68_000.0, "specialty": "equilibre", "hungry": false},
			"1:1": {"name": "Bourg du Gué", "population": 12_000, "food": 150_000.0, "specialty": "equilibre", "hungry": false},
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
	_expect(Territory.state(restored)["claims"].get("0:0", {}).get("remaining") == 500.0,
		"Une revendication en cours garde son effort restant au chargement")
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
		file.store_string(JSON.stringify({"version": 1, "revision": 1, "world": CityFixture.legacy_world(saved)}))
		file.close()
	return folder


func _remove_solo_save(folder: String) -> void:
	for slot in ["a.json", "b.json"]:
		DirAccess.remove_absolute(folder.path_join(slot))
	DirAccess.remove_absolute(folder)


func _fixture() -> World:
	var world := World.new(START)
	for id in world.resources:
		world.resources[id] = 10_000_000.0 if id == "vivres" else 10_000.0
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
	_expect(world.assign_workers("1:0", 1_000), "La scierie accueille un bûcheron")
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
	_expect(world.assign_workers("2:0", 1_000), "La scierie accueille un bûcheron avant le raid")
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
	_expect(offline.assign_workers("1:0", 1_000), "La scierie livre du bois pendant l’absence")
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


## Capitale de 4 habitants, Académie 1 : capacité 2 + 2 = 4. La ferme de départ (0:1)
## et quatre cases tenues donnent 5 cases : la plus lointaine (3:-1, à 3 cases) déborde.
func _influence_fixture() -> World:
	var world := _fixture()
	var atlas: Dictionary = Territory.map_state(world)
	for id in ["0:-1", "-1:0", "2:-1", "3:-1"]:
		atlas["tiles"][id] = {"city": "0:0", "building": "", "level": 0}
	return world


func _titles(events: Array) -> Array:
	return events.map(func(event: Dictionary) -> String: return event["title"])


func _check_influence_capacity() -> void:
	_expect(Influence.capacity(4_000, 1) == 4 and Influence.capacity(12_000, 1) == 8 and Influence.capacity(13_000, 1) == 8,
		"Une case pour deux habitants, plus deux par niveau d’Académie")
	_expect(Influence.capacity(12_000, 3) == 12 and Influence.capacity(30_000, 5) == 25,
		"Le niveau de l’Académie majore la capacité d’influence")
	var world := _influence_fixture()
	var atlas: Dictionary = Territory.map_state(world)
	var summary := Influence.report(atlas, "1", world.population, world.building_level("academie"))
	_expect(summary["used"] == 5 and summary["capacity"] == 4 and summary["excess"] == 1,
		"La capitale et son cœur sont gratuits : 5 cases tenues pour une capacité de 4")
	_expect(Influence.label(summary) == "Influence 5 / 4", "L’écran des territoires affiche « Influence 5 / 4 »")
	atlas["cities"]["1:1"] = {"name": "Le Gué", "seat": "1", "population": 12_000, "food": 30_000.0, "specialty": "equilibre", "hungry": false}
	atlas["tiles"]["1:1"] = {"city": "1:1", "building": "prevot", "level": 1}
	summary = Influence.report(atlas, "1", world.population, world.building_level("academie"))
	_expect(summary["population"] == 16_000 and summary["capacity"] == 10 and summary["used"] == 5,
		"Les habitants des bourgs comptent et le cœur du bourg est gratuit")
	atlas["tiles"].erase("1:1")
	atlas["cities"].erase("1:1")
	world.levels["academie"] = 2
	summary = Influence.report(atlas, "1", world.population, world.building_level("academie"))
	_expect(summary["capacity"] == 6 and summary["excess"] == 0, "Un niveau d’Académie de plus absorbe le dépassement")


func _check_unstable_order_and_yield() -> void:
	var world := _influence_fixture()
	var atlas: Dictionary = Territory.map_state(world)
	atlas["tiles"]["3:-2"] = {"city": "0:0", "building": "", "level": 0}
	_expect(world.assign_workers("3:-1", 1_000) and world.assign_workers("2:-1", 1_000), "Deux gisements de pierre sont exploités")
	var before: float = Territory.deposit(world, "3:-1")["production"]
	var near_before: float = Territory.deposit(world, "2:-1")["production"]
	var events: Array = Territory.advance(world, START + 1)
	var plots: Dictionary = atlas["tiles"]
	_expect(int(plots["3:-1"].get(Influence.SINCE, 0)) == START + 1 and int(plots["3:-2"].get(Influence.SINCE, 0)) == START + 1,
		"Les deux cases les plus lointaines (3 cases) deviennent instables")
	_expect(not plots["2:-1"].has(Influence.SINCE) and not plots["0:-1"].has(Influence.SINCE),
		"Les cases plus proches restent stables")
	_expect(_titles(events).has("Case instable · Affleurement des Silex"), "La Chronique annonce l’entrée en instabilité")
	var summary := Influence.report(atlas, "1", world.population, 1)
	_expect(summary["missing"] == {"3:-1": 4_000, "3:-2": 2_000} or summary["missing"] == {"3:-2": 4_000, "3:-1": 2_000},
		"La fiche indique les habitants manquants pour chaque case instable")
	var after: float = Territory.deposit(world, "3:-1")["production"]
	_expect(before > 0.0 and is_equal_approx(after, before * 0.5), "Une case instable produit moitié moins")
	_expect(is_equal_approx(Territory.deposit(world, "2:-1")["production"], near_before), "Une case stable garde sa production")
	var text := Influence.tile_status(plots["3:-1"], int(summary["missing"]["3:-1"]), world.now)
	_expect(text.begins_with("Instable : il manque ") and "Perdue dans" in text, "La fiche de la case explique l’instabilité")


func _check_unstable_loss() -> void:
	var world := _influence_fixture()
	var atlas: Dictionary = Territory.map_state(world)
	_expect(world.assign_workers("3:-1", 1_000), "Un habitant exploite la case lointaine")
	Actions.advance(world, START + 1)
	var since := int(atlas["tiles"]["3:-1"].get(Influence.SINCE, 0))
	_expect(since == START + 1, "La case lointaine devient instable")
	var deadlines := Influence.deadlines(atlas, "1")
	_expect(deadlines.size() == 2 and deadlines[0]["at"] == since + (24 - 3) * 3600
		and deadlines[1]["at"] == since + 24 * 3600, "Les échéances d’alerte et de perte sont exposées aux notifications")
	Actions.advance(world, since + (24 - 3) * 3600)
	_expect(_chronicled(world, "Case bientôt perdue · Affleurement des Silex", since + (24 - 3) * 3600),
		"La Chronique prévient 3 h avant la perte")
	Actions.advance(world, since + 24 * 3600 - 1)
	_expect(atlas["tiles"].has("3:-1"), "La case tient jusqu’à la fin des 24 h")
	Actions.advance(world, since + 24 * 3600)
	_expect(not atlas["tiles"].has("3:-1"), "Après 24 h d’instabilité, la case redevient neutre")
	_expect(_chronicled(world, "Case perdue · Affleurement des Silex", since + 24 * 3600),
		"La Chronique annonce la perte de la case")
	_expect(not world.worker_assignments().has("3:-1"), "Les travailleurs du gisement perdu rentrent en ville")
	_expect(Influence.report(atlas, "1", world.population, 1)["excess"] == 0 and Territory.valid_map(atlas, ["1"]),
		"Après la perte, la carte est valide et dans sa capacité")
	_expect(not Territory.claim_sources(world, "3:-1").is_empty(), "La case perdue peut être rattachée de nouveau")


func _check_unstable_recovery() -> void:
	var world := _influence_fixture()
	var atlas: Dictionary = Territory.map_state(world)
	Territory.advance(world, START + 1)
	_expect(atlas["tiles"]["3:-1"].has(Influence.SINCE), "La case est instable avant la croissance")
	world.population = 6_000
	var events: Array = Territory.advance(world, START + 3600)
	_expect(not atlas["tiles"]["3:-1"].has(Influence.SINCE), "Deux habitants de plus stabilisent la case")
	_expect(_titles(events).has("Case stabilisée · Affleurement des Silex"), "La Chronique annonce le retour à la stabilité")
	Territory.advance(world, START + 2 * 24 * 3600)
	_expect(atlas["tiles"].has("3:-1") and not atlas["tiles"]["3:-1"].has(Influence.SINCE),
		"Une case stabilisée n’est plus menacée")
	# Un bourg fondé sur une case instable en fait un cœur de ville, toujours tenu.
	world.population = 4_000
	Territory.advance(world, world.now + 3600)
	_expect(atlas["tiles"]["3:-1"].has(Influence.SINCE), "La case redevient instable quand la population baisse")
	_expect(Territory.perform(world, ["build", "3:-1", "prevot"])["ok"], "Un prévôt peut s’installer sur la case instable")
	Territory.advance(world, world.now + 120)
	_expect(atlas["cities"].has("3:-1") and not atlas["tiles"]["3:-1"].has(Influence.SINCE)
		and Territory.valid_map(atlas, ["1"]), "Le bourg fondé sur une case instable est stable et la carte reste valide")


func _check_unstable_offline() -> void:
	var offline := _influence_fixture()
	var visited := _influence_fixture()
	var away: Array = Territory.advance(offline, START + 30 * 3600)
	var steps: Array[Dictionary] = []
	for hour in range(1, 31):
		steps.append_array(Territory.advance(visited, START + hour * 3600))
	_expect(_influence_events(away) == _influence_events(steps) and _influence_events(away).size() == 3,
		"Un rattrapage hors ligne donne les mêmes instabilité, alerte et perte que des visites horaires")
	_expect(not Territory.map_state(offline)["tiles"].has("3:-1")
		and Territory.map_state(offline)["tiles"] == Territory.map_state(visited)["tiles"],
		"La perte survient aussi pendant l’absence")


func _chronicled(world: World, title: String, at: int) -> bool:
	for entry: Dictionary in world.chronicle:
		if entry["title"] == title and int(entry["at"]) == at:
			return true
	return false


func _influence_events(events: Array) -> Array:
	var result := []
	for event: Dictionary in events:
		if String(event["title"]).begins_with("Case "):
			result.append([event["title"], event["at"]])
	return result


func _check_influence_old_save() -> void:
	var world := _influence_fixture()
	var atlas: Dictionary = Territory.map_state(world)
	atlas["seats"]["1"].erase(Influence.RULE_KEY)
	var restored := World.new(START)
	_expect(restored.restore(JSON.parse_string(JSON.stringify(world.snapshot()))), "L’ancienne sauvegarde se charge")
	var loaded: Dictionary = Territory.map_state(restored)
	_expect(Territory.valid_map(loaded, ["1"]), "L’ancienne carte sans règle d’influence reste valide")
	var opened := START + 3 * 24 * 3600
	Territory.advance(restored, opened)
	_expect(loaded["tiles"].has("3:-1") and int(loaded["tiles"]["3:-1"].get(Influence.SINCE, 0)) == opened,
		"Trois jours d’absence : la case en excès reçoit le délai complet à partir du chargement")
	_expect(not loaded["seats"]["1"].has(Influence.GRACE_KEY) and loaded["seats"]["1"].has(Influence.RULE_KEY),
		"La règle s’applique désormais normalement")
	Territory.advance(restored, opened + 24 * 3600 - 1)
	_expect(loaded["tiles"].has("3:-1"), "Pas de perte avant 24 h après le chargement")
	Territory.advance(restored, opened + 24 * 3600)
	_expect(not loaded["tiles"].has("3:-1"), "La case est perdue 24 h après le chargement")


# --- Géographie v2 (carte v2, lot 5) -------------------------------------------------

const V2 := Map.VALLEY_V2
const ESSENCE_TERRAINS := {"ambre_de_lisiere": "foret", "givre_de_scories": "montagne", "foudre_de_veine": "colline"}
const LAND_STEPS := {"repaire": 3, "ambre_de_lisiere": 5, "givre_de_scories": 7, "foudre_de_veine": 6}
## Carte v2, écart n° 6, option B (Kévin, 2026-12-05) : ambre en qualité 1, givre et foudre en 2.
const V2_ESSENCE_QUALITY := {"ambre_de_lisiere": 1, "givre_de_scories": 2, "foudre_de_veine": 2}


## Les huit capitales dans l’ordre du plan 14 : les deux sièges, puis les six royaumes.
func _v2_capitals() -> Array[String]:
	var capitals: Array[String] = [Map.capitals(V2)["1"][0], Map.capitals(V2)["2"][0]]
	for id: String in ["-33:4", "-1:-25", "18:-28", "22:-9", "3:21", "-32:22"]:
		capitals.append(id)
	return capitals


func _check_v2_layout() -> void:
	var seats := Map.capitals(V2)
	var kingdoms := Map.kingdoms(V2)
	var capitals := _v2_capitals()
	_expect(seats["1"] == ["0:0", "Pandagart", "0:1"] and seats["2"] == ["-8:-3", "Lunargent", "-8:-2"],
		"v2 · Pandagart et Lunargent ont leur capitale et leur ferme du plan 14")
	_expect(kingdoms.keys().size() == 6 and capitals.slice(2) == kingdoms.keys(), "v2 · six royaumes aux coordonnées du plan 14")
	var expected := {"-33:4": ["aube", "Clairval", "aube"], "-1:-25": ["cendres", "Cendrecime", "cendres"],
		"18:-28": ["silex", "Silexbourg", "humains"], "22:-9": ["brume", "Brumelac", "cendres"],
		"3:21": ["cerf", "Val-du-Cerf", "aube"], "-32:22": ["regain", "Haut-Regain", "humains"]}
	_expect(kingdoms == expected, "v2 · chaque royaume garde son identifiant, son nom et son ordre")
	var places: Array[String] = capitals.duplicate()
	places.append_array([seats["1"][2], seats["2"][2]])
	places.append_array(Map.raid_sites(V2))
	for ids: Array in Map.essence_sites(V2).values():
		places.append_array(ids)
	var unique := {}
	for id in places:
		unique[id] = true
	_expect(places.size() == 42 and unique.size() == 42, "v2 · huit capitales, deux fermes et 32 sites, tous distincts")
	for id in places:
		var cell := Map.coordinates(id)
		_expect(Map.valid(id) and Map.distance(cell) <= Map.RADIUS, "v2 · %s est dans le rayon 42" % id)
		_expect(Map.terrain(cell) != "eau", "v2 · %s est une case terrestre" % id)
	var pandagart := Map.coordinates(seats["1"][0])
	var lunargent := Map.coordinates(seats["2"][0])
	var couple := Map.distance(pandagart, lunargent)
	_expect(couple >= 10 and couple <= 12, "v2 · Lunargent à 10–12 cases de Pandagart (%d)" % couple)
	for id: String in kingdoms:
		var cell := Map.coordinates(id)
		for seat: Vector2i in [pandagart, lunargent]:
			var far := Map.distance(cell, seat)
			_expect(far >= 22 and far <= 35, "v2 · %s à 22–35 cases de chaque siège (%d)" % [kingdoms[id][1], far])
	for seat: String in seats:
		var farm: String = seats[seat][2]
		var cell := Map.coordinates(farm)
		_expect(Map.distance(cell, Map.coordinates(seats[seat][0])) == 1, "v2 · la ferme %s touche sa capitale" % farm)
		_expect(Map.terrain(cell) == "plaine" and Map.quality(cell, V2) == 2, "v2 · la ferme %s est une plaine de qualité 2" % farm)
	for essence: String in Map.essence_sites(V2):
		var ids: Array = Map.essence_sites(V2)[essence]
		_expect(ids.size() == 8, "v2 · huit filons de %s" % essence)
		for id: String in ids:
			var cell := Map.coordinates(id)
			var site := Map.deposit(id, V2)
			_expect(Map.terrain(cell) == ESSENCE_TERRAINS[essence], "v2 · %s repose sur son terrain naturel (%s)" % [id, essence])
			var grade: int = V2_ESSENCE_QUALITY[essence]
			_expect(Map.quality(cell, V2) == grade and site["resource"] == essence
				and is_equal_approx(site["richness"], grade * Map.ESSENCE_RATE), "v2 · %s est un filon de qualité %d" % [id, grade])
			_expect(Map.distance(cell) <= 37, "v2 · le filon %s reste à 37 cases au plus du centre" % id)
	_expect(Map.raid_sites(V2).size() == 8, "v2 · huit repaires")
	var names := {}
	for id in places:
		names[Map.title(id, V2)] = true
		_expect(not Map.title(id, V2).contains(" · "), "v2 · %s porte un nom de lieu (%s)" % [id, Map.title(id, V2)])
	_expect(names.size() == 42, "v2 · les 42 lieux ont des noms distincts")
	_expect(Map.title("-8:-3", V2) == "Lunargent" and Map.title("-8:-2", V2) == "Prés d’Argent",
		"v2 · la seconde capitale et sa ferme sont nommées")


## Parcours en largeur sur les six voisins terrestres depuis la capitale de chaque bassin.
func _check_v2_land_routes() -> void:
	var capitals := _v2_capitals()
	var sites := {"repaire": Map.raid_sites(V2)}
	sites.merge(Map.essence_sites(V2))
	for basin in capitals.size():
		var origin: String = capitals[basin]
		var steps := _land_steps(origin)
		for kind: String in sites:
			var id: String = sites[kind][basin]
			_expect(steps.get(id, -1) == LAND_STEPS[kind], "v2 · %s (%s) à %d pas terrestres de %s, trouvé %s" %
				[id, kind, LAND_STEPS[kind], origin, steps.get(id, -1)])
			var own := Map.distance(Map.coordinates(id), Map.coordinates(origin))
			for other: String in capitals:
				if other != origin:
					_expect(Map.distance(Map.coordinates(id), Map.coordinates(other)) > own,
						"v2 · %s est strictement plus proche de %s que de %s" % [id, origin, other])


func _land_steps(origin: String) -> Dictionary:
	var steps := {origin: 0}
	var queue: Array[String] = [origin]
	var index := 0
	while index < queue.size():
		var id := queue[index]
		index += 1
		for offset: Vector2i in Map.NEIGHBORS:
			var cell := Map.coordinates(id) + offset
			var next := Map.key(cell)
			if steps.has(next) or not Map.valid(next) or Map.terrain(cell) == "eau":
				continue
			steps[next] = int(steps[id]) + 1
			queue.append(next)
	return steps


func _check_v2_maps() -> void:
	var solo: Dictionary = Territory.new_map(START, false, V2)
	_expect(Map.profile_of(solo) == V2 and solo[Map.GEOGRAPHY_KEY] == V2, "v2 · la carte porte son identifiant de géographie")
	_expect(solo["seats"].keys() == ["1"] and solo["cities"].keys() == ["0:0"]
		and solo["tiles"].keys().size() == 2 and solo["tiles"]["0:1"]["building"] == "ferme",
		"v2 · en solo, seul Pandagart et sa ferme apparaissent")
	_expect(solo["kingdoms"].keys() == Map.kingdoms(V2).keys() and solo["kingdoms"]["-33:4"]["name"] == "Clairval",
		"v2 · les royaumes de la carte suivent le plan 14")
	var valley: Dictionary = Territory.new_map(START, true, V2)
	_expect(valley["seats"]["2"]["capital"] == "-8:-3" and valley["cities"]["-8:-3"]["name"] == "Lunargent"
		and valley["tiles"]["-8:-2"] == {"city": "-8:-3", "building": "ferme", "level": 1},
		"v2 · la vallée à deux ajoute Lunargent et sa ferme")
	_expect(Territory.valid_map(valley, ["1", "2"]) and Territory.valid_map(solo, ["1"]), "v2 · les cartes v2 sont valides")
	var view: Dictionary = Territory.seat_view(valley, "2")
	_expect(Map.profile_of(view) == V2, "v2 · la vue d’un siège transporte la géographie")
	var future := solo.duplicate(true)
	future[Map.GEOGRAPHY_KEY] = "vallee-99"
	_expect(not Territory.valid_map(future, ["1"]), "Une géographie inconnue est refusée sans être réinterprétée")
	var copied: Dictionary = JSON.parse_string(JSON.stringify(valley))
	_expect(Territory.valid_map(copied, ["1", "2"]) and Map.profile_of(copied) == V2,
		"v2 · la géographie survit à la sérialisation JSON")


func _check_new_solo() -> void:
	var folder := "user://territory-v3-%s" % Time.get_ticks_usec()
	var store := Store.new(folder)
	var world: World = store.load_world(START)
	_expect(store.new_city and Map.profile_of(world.strategy_data.get(Map.SOLO_KEY)) == Map.new_games,
		"Une nouvelle partie solo reçoit la géographie des nouvelles parties")
	_expect(Map.new_games == V3 and Map.CURRENT == V3, "Les nouvelles parties utilisent la vallée v3")
	var atlas: Dictionary = Territory.map_state(world)
	Map.use_map(atlas)
	_expect(Map.active == V3 and Map.KINGDOMS.has("22:-9") and Map.RAID_SITES.has("3:-1")
		and Map.essence_deposits().has("5:-2") and not Map.essence_deposits().has("-5:1"),
		"Le profil actif expose la géographie de la partie chargée")
	_claim(world, "1:0")
	_expect(store.save(world), "La nouvelle partie solo s’enregistre")
	var reloaded: World = Store.new(folder).load_world(START + 600)
	var loaded: Variant = reloaded.strategy_data.get(Map.SOLO_KEY)
	_expect(Map.profile_of(loaded) == V3 and loaded["tiles"].get("1:0", {}).get("city") == "0:0",
		"Le rechargement garde la géographie v3 et le rattachement")
	Map.use(Map.HISTORIC)
	_remove_solo_save(folder)
	DirAccess.remove_absolute(folder)


func _check_v2_rules() -> void:
	var world := World.new(START)
	world.strategy_data[Map.SOLO_KEY] = Territory.new_map(START, false, V2)
	var atlas: Dictionary = Territory.map_state(world)
	# Les règles lisent la géographie de la carte, pas le profil actif (resté historique).
	_expect(Map.active == Map.HISTORIC, "Le test garde le profil actif historique")
	_expect(Map.deposit("-5:1", V2)["resource"] == "ambre_de_lisiere" and Map.deposit("8:-7", V2)["resource"] == "bois",
		"v2 · les anciens filons redeviennent des gisements ordinaires")
	_expect(Map.title("2:2", V2) == "Colline · 2, 2" and Map.title("-3:0", V2) == "Plaine · -3, 0",
		"v2 · l’ancienne capitale et l’ancien royaume prennent leur nom de terrain")
	_expect(Map.lair_site("-1:3") == "foret" and Map.lair_site("-11:-2") == "tour"
		and Map.lair_site("2:0") == "foret" and Map.lair_site("-3:1") == "tour", "Le terrain du repaire choisit sa rencontre")
	var FirstSteps: GDScript = load("res://scripts/first_steps.gd")
	_expect(FirstSteps.pillagers_tile(atlas, "1") == "1:0", "v2 · les pillards campent à côté de Pandagart")
	var WarMap: GDScript = load("res://scripts/war_map.gd")
	var field: Dictionary = WarMap._battlefield(atlas)
	var lairs: Array = field.keys().filter(func(id: String) -> bool: return field[id].get("kind") == "lair")
	lairs.sort()
	var expected := Map.raid_sites(V2).duplicate()
	expected.sort()
	_expect(lairs == expected, "v2 · les repaires du champ de bataille sont ceux du plan 14")
	_expect(field["-33:4"]["kind"] == "bot" and not field.has("-3:0"), "v2 · les royaumes du champ de bataille suivent la carte")
	var Bots: GDScript = load("res://scripts/bot_cities.gd")
	Bots.advance(atlas, START + 20 * Bots.DAY)
	var strays: Array = atlas["bot_tiles"].keys().filter(func(id: String) -> bool:
		return Map.distance(Map.coordinates(id), Map.coordinates(atlas["bot_tiles"][id])) > Bots.ESSENCE_RADIUS)
	_expect(not atlas["bot_tiles"].is_empty() and strays.is_empty(), "v2 · les royaumes s’étendent autour de leurs capitales")
	var Commerce: GDScript = load("res://scripts/commerce.gd")
	_expect(not Bots.market_balance(atlas, "aube", Map.kingdom_tile("aube")).is_empty(),
		"v2 · le marché de Clairval retrouve sa cité sur la carte")
	_expect(atlas["kingdoms"].keys().all(func(capital: String) -> bool: return Commerce.markets(atlas).get(capital, {}).get("kind") == "cite"),
		"v2 · chaque royaume de la géographie tient un marché")
	var report: Dictionary = Territory.seat_view(atlas, "1")
	_expect(Territory.claim_sources_in(report, "1:0") == ["0:0"], "v2 · Pandagart rattache le Bois des Lanternes")
	var Route: GDScript = load("res://scripts/tutorial/route.gd")
	_expect(Route.claim_cell(report) == Route.FIRST_CELL, "v2 · le tutoriel propose le Bois des Lanternes")


## Carte v2, écart n° 1, option A : forêt, colline et fer proches de Lunargent.
const LUNARGENT_TERRAIN := {
	"-9:-3": {"terrain": "foret", "resource": "bois", "steps": 1},
	"-7:-4": {"terrain": "colline", "resource": "pierre", "steps": 1},
	"-8:-5": {"terrain": "montagne", "resource": "fer", "steps": 2},
}


func _check_v2_lunargent_terrain() -> void:
	_expect(Map.active == Map.HISTORIC, "Le test garde le profil actif historique")
	_expect(Map.V2_TERRAIN.keys().size() == LUNARGENT_TERRAIN.size()
		and Map.V2_TERRAIN.keys().all(func(id: String) -> bool: return LUNARGENT_TERRAIN.has(id)),
		"v2 · exactement trois exceptions de terrain, autour de Lunargent")
	var lunargent := Map.coordinates(Map.capitals(V2)["2"][0])
	var taken := {Map.capitals(V2)["2"][2]: "ferme de Lunargent", "-7:-3": "camp des pillards"}
	for id in _v2_capitals():
		taken[id] = "capitale"
	taken[Map.capitals(V2)["1"][2]] = "ferme de Pandagart"
	for id: String in Map.raid_sites(V2):
		taken[id] = "repaire"
	for ids: Array in Map.essence_sites(V2).values():
		for id: String in ids:
			taken[id] = "filon"
	for id: String in Map.V2_PLACES:
		taken[id] = taken.get(id, "lieu du plan 14")
	for id: String in LUNARGENT_TERRAIN:
		var cell := Map.coordinates(id)
		var expected: Dictionary = LUNARGENT_TERRAIN[id]
		_expect(not taken.has(id), "v2 · %s ne touche aucun site (%s)" % [id, taken.get(id, "")])
		_expect(not Map.HISTORIC_LANDMARKS.has(id) and not Map.landmarks(V2).has(id) and not Map.is_river(cell),
			"v2 · %s n’est ni un lieu nommé ni la rivière" % id)
		_expect(Map.relief(cell) == "lande" and Map.terrain(cell, Map.HISTORIC) == "lande",
			"v2 · %s était une lande du relief commun et le reste dans l’historique" % id)
		_expect(Map.terrain(cell, V2) == expected["terrain"] and Map.quality(cell, V2) == 2,
			"v2 · %s devient %s de qualité 2, trouvé %s q%d" % [id, expected["terrain"], Map.terrain(cell, V2), Map.quality(cell, V2)])
		var site := Map.deposit(id, V2)
		_expect(site.get("resource") == expected["resource"]
			and is_equal_approx(site["richness"], Map.DEPOSIT_RICHNESS[expected["resource"]][1]),
			"v2 · %s porte un gisement de %s de qualité 2" % [id, expected["resource"]])
		_expect(Map.deposit(id, Map.HISTORIC).get("resource") == "herbes", "v2 · %s reste des herbes dans l’historique" % id)
		_expect(Map.distance(cell, lunargent) == expected["steps"],
			"v2 · %s à %d pas de Lunargent (%d)" % [id, expected["steps"], Map.distance(cell, lunargent)])
		_expect(_land_steps(Map.ORIGIN).get(id, -1) > Map.distance(cell, lunargent),
			"v2 · %s est plus proche de Lunargent que de Pandagart" % id)
		_expect(Map.title(id, V2) == Map.TERRAINS[expected["terrain"]] + " · " + id.replace(":", ", "),
			"v2 · %s porte le nom de son nouveau terrain (%s)" % [id, Map.title(id, V2)])
	# Même accès que Pandagart : forêt et colline au premier anneau, fer au deuxième.
	var nearest := {}
	for q in range(-3, 4):
		for r in range(maxi(-3, -q - 3), mini(3, 3 - q) + 1):
			var id := Map.key(lunargent + Vector2i(q, r))
			var resource: String = Map.deposit(id, V2).get("resource", "")
			var steps := Map.distance(Vector2i(q, r))
			if steps > 0 and not resource.is_empty():
				nearest[resource] = mini(nearest.get(resource, 99), steps)
	_expect(nearest.get("bois") == 1 and nearest.get("pierre") == 1 and nearest.get("fer") == 2,
		"v2 · Lunargent a du bois et de la pierre à 1 pas, du fer à 2 (%s)" % nearest)
	# Les règles lisent la géographie de la carte, l’affichage le profil actif.
	_expect(Territory._build_options({"city": "-8:-3", "building": "", "level": 0}, "-9:-3", V2).has("scierie")
		and Territory._build_options({"city": "-8:-3", "building": "", "level": 0}, "-7:-4", V2).has("carriere")
		and Territory._build_options({"city": "-8:-3", "building": "", "level": 0}, "-8:-5", V2).has("carriere")
		and not Territory._build_options({"city": "-8:-3", "building": "", "level": 0}, "-9:-3", Map.HISTORIC).has("scierie"),
		"v2 · scierie et carrières se bâtissent sur les nouveaux terrains")
	_expect(Territory.claim_effort("-8:-5", "0:0", V2) == Territory.claim_effort("-8:-5", "0:0", Map.HISTORIC) + 12.0,
		"v2 · rattacher la montagne coûte l’effort de montagne")
	var valley: Dictionary = Territory.new_map(START, true, V2)
	var FirstSteps: GDScript = load("res://scripts/first_steps.gd")
	_expect(FirstSteps.pillagers_tile(valley, "2") == "-7:-3", "v2 · les pillards de Lunargent campent toujours en -7:-3")
	var WarMap: GDScript = load("res://scripts/war_map.gd")
	valley["tiles"]["-7:-4"] = {"city": "-8:-3", "building": "", "level": 0}
	_expect(WarMap._battlefield(valley)["-7:-4"]["terrain"] == "colline", "v2 · les marches lisent la colline de la carte")
	Map.use(V2)
	_expect(Map.terrain(Vector2i(-9, -3)) == "foret" and Map.quality(Vector2i(-8, -5)) == 2,
		"v2 · l’affichage d’une partie v2 montre les nouveaux terrains")
	Map.use(Map.HISTORIC)
	_expect(Map.terrain(Vector2i(-9, -3)) == "lande", "L’affichage historique garde la lande")


## Une partie v2 créée avant l’option A reçoit les trois cases telles quelles : sur une
## lande, seuls un guet ou un fortin pouvaient être bâtis, et ils restent permis.
func _check_v2_terrain_in_existing_game() -> void:
	for id: String in LUNARGENT_TERRAIN:
		var terrain: String = LUNARGENT_TERRAIN[id]["terrain"]
		for building: String in Territory.BUILDINGS:
			if "lande" in Territory.BUILDINGS[building]["terrains"]:
				_expect(terrain in Territory.BUILDINGS[building]["terrains"],
					"v2 · %s bâti sur la lande %s reste permis sur %s" % [building, id, terrain])
	var folder := "user://territory-v2-terrain-%s" % Time.get_ticks_usec()
	var store := Store.new(folder)
	# Une partie v2 existante : créée quand la vallée v2 était celle des nouvelles parties.
	var pinned := Map.new_games
	Map.new_games = V2
	var world: World = store.load_world(START)
	Map.new_games = pinned
	var atlas: Dictionary = Territory.map_state(world)
	_expect(Map.profile_of(atlas) == V2, "v2 · la partie solo de test est en vallée v2")
	# Une sauvegarde d’avant : un fortin et un habitant sur la lande devenue colline.
	atlas["tiles"]["-7:-4"] = {"city": "0:0", "building": "fortin", "level": 1, "population": 2_000}
	atlas["tiles"]["-9:-3"] = {"city": "0:0", "building": "", "level": 0}
	_expect(store.save(world), "v2 · la partie avec des cases sur les anciennes landes s’enregistre")
	var reloaded: World = Store.new(folder).load_world(START + 600)
	var loaded: Dictionary = Territory.map_state(reloaded)
	_expect(Territory.valid_map(loaded, ["1"]) and loaded["tiles"].get("-7:-4", {}).get("building") == "fortin"
		and loaded["tiles"].get("-9:-3", {}).get("city") == "0:0",
		"v2 · la partie existante se recharge avec ses cases et son fortin")
	_expect(Map.deposit_output("-7:-4", loaded["tiles"]["-7:-4"], "equilibre", 2, V2).keys() == ["pierre"],
		"v2 · l’habitant de l’ancienne lande extrait désormais de la pierre")
	_expect(Territory.build_options(reloaded, "-9:-3").has("scierie"), "v2 · la case libre de l’ancienne lande accepte une scierie")
	Map.use(Map.HISTORIC)
	_remove_solo_save(folder)
	DirAccess.remove_absolute(folder)


## Écart n° 6, option B : les huit filons d’ambre de la vallée v2 en qualité 1,
## les seize de givre et de foudre en qualité 2 ; l’historique ne bouge pas.
func _check_v2_essence_quality() -> void:
	_expect(Map.V2_ESSENCE_GRADE == V2_ESSENCE_QUALITY, "v2 · ambre en qualité 1, givre et foudre en qualité 2")
	var rare := Map.essence_deposits(V2)
	_expect(rare.size() == 24, "v2 · 24 filons d’essence (%d)" % rare.size())
	var counted := {1: 0, 2: 0}
	var empty := {"city": "0:0", "building": "", "level": 0}
	for essence: String in V2_ESSENCE_QUALITY:
		var grade: int = V2_ESSENCE_QUALITY[essence]
		for id: String in Map.essence_sites(V2)[essence]:
			var cell := Map.coordinates(id)
			counted[grade] = counted.get(grade, 0) + 1
			_expect(rare.get(id, {}).get("resource") == essence
				and is_equal_approx(float(rare[id]["richness"]), grade * Map.ESSENCE_RATE),
				"v2 · %s (%s) rend %.2f /h par poste" % [id, essence, grade * Map.ESSENCE_RATE])
			_expect(Map.quality(cell, V2) == grade and Map.landmarks(V2)[id][2] == grade,
				"v2 · le lieu %s porte la qualité %d (trouvé %d)" % [id, grade, Map.quality(cell, V2)])
			_expect(Map.deposit_slots(id, empty, V2) == grade * 1_000,
				"v2 · %s offre %d poste(s) sans bâtiment" % [id, grade])
			_expect(Map.quality(cell, Map.HISTORIC) == Map._relief_quality(cell),
				"Historique · %s garde la qualité du relief" % id)
	_expect(counted == {1: 8, 2: 16}, "v2 · 8 filons de qualité 1 et 16 de qualité 2 (%s)" % counted)
	var scierie := {"city": "0:0", "building": "scierie", "level": 1}
	_expect(Map.deposit_slots("-5:1", scierie, V2) == 2_000
		and is_equal_approx(Map.deposit_output("-5:1", scierie, "equilibre", 3_000, V2)["ambre_de_lisiere"], 0.08),
		"v2 · ambre qualité 1 + scierie I : deux postes et 0,08 /h")
	for id: String in Map.essence_sites(Map.HISTORIC)["ambre_de_lisiere"]:
		_expect(Map.quality(Map.coordinates(id), Map.HISTORIC) == 2
			and is_equal_approx(float(Map.deposit(id, Map.HISTORIC)["richness"]), 2 * Map.ESSENCE_RATE),
			"Historique · l’ambre %s reste en qualité 2" % id)
	# Les trois exceptions de terrain de Lunargent (écart n° 1) restent en place.
	_expect(Map.terrain(Vector2i(-9, -3), V2) == "foret" and Map.terrain(Vector2i(-7, -4), V2) == "colline"
		and Map.terrain(Vector2i(-8, -5), V2) == "montagne", "v2 · Lunargent garde forêt, colline et fer proches")


## Une partie v2 créée avant l’option B : l’ambre passe en qualité 1 au chargement. Le
## second habitant posté sur un filon sans bâtiment retourne parmi les habitants libres.
func _check_v2_amber_in_existing_game() -> void:
	var folder := "user://territory-v2-amber-%s" % Time.get_ticks_usec()
	var store := Store.new(folder)
	var pinned := Map.new_games
	Map.new_games = V2
	var world: World = store.load_world(START)
	Map.new_games = pinned
	var atlas: Dictionary = Territory.map_state(world)
	_expect(Map.profile_of(atlas) == V2, "v2 · la partie solo de test est en vallée v2")
	atlas["tiles"]["-5:1"] = {"city": "0:0", "building": "", "level": 0}
	for site: String in world.worker_assignments():
		if world.free_workers() >= 2_000:
			break
		world.release_workers(site, mini(2_000 - world.free_workers(), int(world.worker_assignments()[site])))
	var free_before := world.free_workers()
	_expect(free_before >= 2_000, "v2 · deux habitants sont libres")
	_expect(world.worker_slots("-5:1") == 1_000 and world.assign_workers("-5:1", 1_000) and not world.assign_workers("-5:1", 1_000),
		"v2 · un filon d’ambre sans bâtiment n’offre qu’un poste")
	_expect(store.save(world), "v2 · la partie avec un habitant sur l’ambre s’enregistre")
	# Sauvegarde d’avant l’option B : deux habitants sur le filon (deux postes en qualité 2).
	var path := folder.path_join("a.json")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	saved["world"]["worker_assignments"]["-5:1"] = 2_000
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(saved, "", false, true))
	file.close()
	var reloaded: World = Store.new(folder).load_world(START + 600)
	_expect(reloaded.worker_slots("-5:1") == 1_000 and reloaded.worker_assignments().get("-5:1") == 1_000,
		"v2 · le filon d’ambre garde un seul habitant (%s)" % reloaded.worker_assignments().get("-5:1"))
	_expect(reloaded.free_workers() == free_before - 1_000,
		"v2 · l’habitant en trop redevient libre (%d libres, attendu %d)" % [reloaded.free_workers(), free_before - 1_000])
	_expect(is_equal_approx(float(Territory.yield_rates(reloaded).get("ambre_de_lisiere", 0.0)), Map.ESSENCE_RATE),
		"v2 · l’ambre de la partie existante rend 0,04 /h")
	Map.use(Map.HISTORIC)
	_remove_solo_save(folder)
	DirAccess.remove_absolute(folder)


func _check_historic_untouched() -> void:
	var atlas: Dictionary = Territory.new_map(START, true)
	_expect(not atlas.has(Map.GEOGRAPHY_KEY) and Map.profile_of(atlas) == Map.HISTORIC,
		"Une carte historique ne porte pas d’identifiant de géographie")
	_expect(atlas["seats"]["2"]["capital"] == "2:2" and atlas["kingdoms"].has("-3:0") and atlas["tiles"].has("2:3"),
		"La géographie historique garde Lunargent en 2:2 et ses royaumes")
	_expect(Map.raid_sites(Map.HISTORIC) == ["2:0", "-3:1"] and Map.deposit("8:-7", Map.HISTORIC)["resource"] == "ambre_de_lisiere"
		and Map.quality(Vector2i(3, 4), Map.HISTORIC) == 3, "Le catalogue historique reste intact")
	var differing := 0
	for q in range(-Map.RADIUS, Map.RADIUS + 1):
		for r in range(maxi(-Map.RADIUS, -q - Map.RADIUS), mini(Map.RADIUS, Map.RADIUS - q) + 1):
			var id := Map.key(Vector2i(q, r))
			if Map.deposit(id, Map.HISTORIC) != Map.deposit(id, V2):
				differing += 1
	# 24 filons v2, 14 anciens filons (dont l’Éboulis du Givre, commun), Lunargent et ses trois exceptions de terrain.
	_expect(differing > 0 and differing <= 24 + 14 + 2 + 3, "Seuls les lieux du plan changent de gisement (%d cases)" % differing)


# --- Effort de rattachement mesuré depuis la ville qui rattache -----------------------

## Décision du 2026-12-05 : l’effort se mesure depuis la ville qui rattache, plus depuis
## l’origine 0:0. Le premier anneau coûte 40 (52 en montagne) autour des deux capitales.
func _check_claim_effort_from_seat_capitals(geography: String) -> void:
	var atlas: Dictionary = Territory.new_map(START, true, geography)
	Map.use_map(atlas)
	var efforts := {}
	for seat: String in ["1", "2"]:
		var capital: String = atlas["seats"][seat]["capital"]
		var view: Dictionary = Territory.seat_view(atlas, seat)
		var target := _plain_ring_tile(view, capital)
		_expect(not target.is_empty(), "%s · siège %s : une case de plaine borde la capitale" % [geography, seat])
		if target.is_empty():
			continue
		_expect(Territory.claim_effort(target, capital) == 40.0 and Territory.estimated_claim_effort(view, target) == 40.0,
			"%s · siège %s : le premier anneau coûte 40 depuis sa capitale" % [geography, seat])
		var world := World.new(START)
		_expect(Territory.perform_on_map(world, atlas, seat, ["claim", target, capital])["ok"],
			"%s · siège %s : la capitale lance le rattachement" % [geography, seat])
		efforts[seat] = atlas["seats"][seat]["claims"].get(capital, {}).get("remaining", -1.0)
		for step: Vector2i in Map.NEIGHBORS:
			var id := Map.key(Map.coordinates(capital) + step)
			if Map.valid(id) and Map.terrain(Map.coordinates(id)) != "eau":
				var expected := 52.0 if Map.terrain(Map.coordinates(id)) == "montagne" else 40.0
				_expect(Territory.claim_effort(id, capital) == expected,
					"%s · %s : effort %s depuis la capitale voisine" % [geography, id, expected])
	_expect(efforts.get("1") == 40.0 and efforts.get("2") == 40.0,
		"%s · les deux sièges paient le même effort pour leur premier anneau (%s)" % [geography, efforts])
	Map.use(Map.HISTORIC)


## Un bourg loin de l’origine rattache ses voisines au prix du premier anneau ;
## l’estimation sans ville choisie retient la ville du joueur la plus proche.
func _check_claim_effort_from_bourg() -> void:
	var world := _fixture()
	var atlas: Dictionary = Territory.map_state(world)
	var bourg := ""
	var target := ""
	for q in range(9, Map.RADIUS):
		var candidate := Map.key(Vector2i(q, -4))
		if not Map.valid(candidate) or atlas["tiles"].has(candidate) or atlas["kingdoms"].has(candidate) \
				or atlas.get("bot_tiles", {}).has(candidate) or Map.terrain(Map.coordinates(candidate)) == "eau":
			continue
		atlas["cities"][candidate] = Territory._settlement("Bourg lointain", 6, 40.0, "1")
		atlas["tiles"][candidate] = {"city": candidate, "building": "prevot", "level": 1}
		target = _plain_ring_tile(Territory.seat_view(atlas, "1"), candidate)
		if not target.is_empty():
			bourg = candidate
			break
		atlas["cities"].erase(candidate)
		atlas["tiles"].erase(candidate)
	_expect(not bourg.is_empty(), "Le test trouve un bourg lointain bordé d’une plaine libre")
	if bourg.is_empty():
		return
	var origin_steps := Map.distance(Map.coordinates(target))
	_expect(origin_steps >= 8, "La case visée est loin du centre (%d pas)" % origin_steps)
	var view: Dictionary = Territory.seat_view(atlas, "1")
	_expect(Territory.nearest_claim_city(view, target) == bourg and Territory.estimated_claim_effort(view, target) == 40.0,
		"L’estimation sans ville choisie part du bourg le plus proche")
	_expect(Territory.perform(world, ["claim", target, bourg])["ok"], "Le bourg lointain lance le rattachement")
	var claim: Dictionary = Territory.state(world)["claims"].get(bourg, {})
	_expect(claim.get("remaining") == 40.0,
		"Une case à %d pas du centre mais voisine du bourg coûte 40, pas %s" % [origin_steps, 38.0 + origin_steps * 2.0])
	_expect(Territory.claim_effort(target, "0:0") > Territory.claim_effort(target, bourg),
		"La même case rattachée par la capitale lointaine coûterait davantage")
	var restored := World.new(world.now)
	_expect(restored.restore(JSON.parse_string(JSON.stringify(world.snapshot()))), "La partie avec le bourg lointain se recharge")
	_expect(Territory.state(restored)["claims"].get(bourg, {}).get("remaining") == 40.0,
		"La revendication du bourg garde son effort au chargement")


## Première case de plaine libre et rattachable autour de `city_id`, ou "".
func _plain_ring_tile(view: Dictionary, city_id: String) -> String:
	for step: Vector2i in Map.NEIGHBORS:
		var id := Map.key(Map.coordinates(city_id) + step)
		if city_id in Territory.claim_sources_in(view, id) and Map.terrain(Map.coordinates(id)) == "plaine":
			return id
	return ""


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


# --- Vallée v3 (« vraie géographie », Kévin 2026-12-06) ------------------------------

const V3 := Map.VALLEY_V3


func _check_v3_frozen_map() -> void:
	var Bake: GDScript = load("res://tools/geography/valley_v3_bake.gd")
	var Gen: GDScript = load("res://tools/geography/valley_v3_generator.gd")
	var first: Dictionary = Gen.generate(Bake.anchors())
	var second: Dictionary = Gen.generate(Bake.anchors())
	_expect(first["terrain"] == second["terrain"] and first["quality"] == second["quality"]
		and first["river"] == second["river"], "v3 · le générateur rend deux fois la même vallée")
	# Les fins de ligne du clone (CRLF sous Windows) ne comptent pas.
	var frozen := FileAccess.get_file_as_string("res://scripts/territory_v3_relief.gd").replace("\r\n", "\n")
	_expect(Bake.source(Bake.rows(first)).replace("\r\n", "\n") == frozen,
		"v3 · la carte figée du jeu est celle du générateur (relancer valley_v3_bake.gd)")
	_expect(Map.Relief3.RADIUS == Map.RADIUS and Map.Relief3.TERRAIN.size() == 2 * Map.RADIUS + 1,
		"v3 · la carte figée couvre tout le rayon %d" % Map.RADIUS)
	# Les sites des deux sièges sont ceux que le générateur a placés en miroir.
	var sites := {"repaire": Map.raid_sites(V3)}
	sites.merge(Map.essence_sites(V3))
	for b in 2:
		var seat: String = Map.capitals(V3)[str(b + 1)][0]
		for kind: String in sites:
			_expect(Map.key(first["sites"][seat][kind]) == sites[kind][b],
				"v3 · %s de %s placé par le générateur (%s)" % [kind, seat, sites[kind][b]])


func _v3_capitals() -> Array[String]:
	var capitals: Array[String] = [Map.capitals(V3)["1"][0], Map.capitals(V3)["2"][0]]
	for id: String in Map.kingdoms(V3):
		capitals.append(id)
	return capitals


func _check_v3_layout() -> void:
	var seats := Map.capitals(V3)
	var kingdoms := Map.kingdoms(V3)
	var capitals := _v3_capitals()
	_expect(seats == Map.capitals(V2) and kingdoms == Map.kingdoms(V2),
		"v3 · sièges, fermes et royaumes gardent les places validées de la vallée v2")
	var places: Array[String] = capitals.duplicate()
	places.append_array([seats["1"][2], seats["2"][2]])
	places.append_array(Map.raid_sites(V3))
	for ids: Array in Map.essence_sites(V3).values():
		places.append_array(ids)
	var unique := {}
	for id in places:
		unique[id] = true
	_expect(places.size() == 42 and unique.size() == 42, "v3 · huit capitales, deux fermes et 32 sites, tous distincts")
	for id in places:
		_expect(Map.valid(id) and Map.terrain(Map.coordinates(id), V3) != "eau", "v3 · %s est une case terrestre" % id)
	var pandagart := Map.coordinates(seats["1"][0])
	var lunargent := Map.coordinates(seats["2"][0])
	var couple := Map.distance(pandagart, lunargent)
	_expect(couple >= 10 and couple <= 12, "v3 · Lunargent à 10–12 cases de Pandagart (%d)" % couple)
	for id: String in kingdoms:
		var cell := Map.coordinates(id)
		_expect(Map.terrain(cell, V3) == "plaine", "v3 · %s est bâtie en plaine" % kingdoms[id][1])
		for seat: Vector2i in [pandagart, lunargent]:
			var far := Map.distance(cell, seat)
			_expect(far >= 22 and far <= 35, "v3 · %s à 22–35 cases de chaque siège (%d)" % [kingdoms[id][1], far])
	for seat: String in seats:
		var cell := Map.coordinates(seats[seat][2])
		_expect(Map.distance(cell, Map.coordinates(seats[seat][0])) == 1
			and Map.terrain(cell, V3) == "plaine" and Map.quality(cell, V3) == 2,
			"v3 · la ferme %s touche sa capitale, en plaine de qualité 2" % seats[seat][2])
	var counted := {1: 0, 2: 0}
	for essence: String in Map.essence_sites(V3):
		var ids: Array = Map.essence_sites(V3)[essence]
		_expect(ids.size() == 8, "v3 · huit filons de %s" % essence)
		for id: String in ids:
			var cell := Map.coordinates(id)
			var site := Map.deposit(id, V3)
			var grade: int = V2_ESSENCE_QUALITY[essence]
			counted[grade] += 1
			_expect(Map.terrain(cell, V3) == ESSENCE_TERRAINS[essence], "v3 · %s repose sur son terrain naturel (%s)" % [id, essence])
			_expect(Map.quality(cell, V3) == grade and site["resource"] == essence
				and is_equal_approx(site["richness"], grade * Map.ESSENCE_RATE), "v3 · %s est un filon de qualité %d" % [id, grade])
	_expect(counted == {1: 8, 2: 16}, "v3 · ambre en qualité 1, givre et foudre en qualité 2 (option 6B) (%s)" % counted)
	_expect(Map.raid_sites(V3).size() == 8, "v3 · huit repaires")
	var names := {}
	for id in places:
		names[Map.title(id, V3)] = true
		_expect(not Map.title(id, V3).contains(" · "), "v3 · %s porte un nom de lieu (%s)" % [id, Map.title(id, V3)])
	_expect(names.size() == 42, "v3 · les 42 lieux ont des noms distincts")
	_expect(Map.title("1:0", V3) == "Bois des Lanternes" and Map.terrain(Vector2i(1, 0), V3) == "foret",
		"v3 · le Bois des Lanternes du tutoriel borde Pandagart")
	_expect(Map.title("-8:-3", V3) == "Lunargent" and Map.title("-8:-2", V3) == "Prés d’Argent"
		and Map.bourg_name("-8:-2", V3) == "Bourg d’Argent", "v3 · la seconde capitale, sa ferme et son bourg sont nommés")


func _land_steps_in(origin: String, profile: String) -> Dictionary:
	var steps := {origin: 0}
	var queue: Array[String] = [origin]
	var index := 0
	while index < queue.size():
		var id := queue[index]
		index += 1
		for offset: Vector2i in Map.NEIGHBORS:
			var cell := Map.coordinates(id) + offset
			var next := Map.key(cell)
			if steps.has(next) or not Map.valid(next) or Map.terrain(cell, profile) == "eau":
				continue
			steps[next] = int(steps[id]) + 1
			queue.append(next)
	return steps


## Les deux sièges : les pas exacts du plan 14 et chaque site plus proche de son siège.
## Les royaumes du jeu : un ou deux pas d’écart au plus, filons dans leur rayon de convoitise.
func _check_v3_land_routes() -> void:
	var capitals := _v3_capitals()
	var sites := {"repaire": Map.raid_sites(V3)}
	sites.merge(Map.essence_sites(V3))
	var Bots: GDScript = load("res://scripts/bot_cities.gd")
	for basin in capitals.size():
		var origin: String = capitals[basin]
		var steps := _land_steps_in(origin, V3)
		for kind: String in sites:
			var id: String = sites[kind][basin]
			var found: int = steps.get(id, -1)
			if basin < 2:
				_expect(found == LAND_STEPS[kind], "v3 · %s (%s) à %d pas terrestres de %s, trouvé %d" %
					[id, kind, LAND_STEPS[kind], origin, found])
				var other: String = capitals[1 - basin]
				_expect(Map.distance(Map.coordinates(id), Map.coordinates(other)) > Map.distance(Map.coordinates(id), Map.coordinates(origin)),
					"v3 · %s est plus proche de %s que de l’autre siège" % [id, origin])
			else:
				_expect(found > 0 and absi(found - int(LAND_STEPS[kind])) <= 2, "v3 · %s (%s) à %d±2 pas de %s, trouvé %d" %
					[id, kind, LAND_STEPS[kind], origin, found])
				if kind != "repaire":
					_expect(Map.distance(Map.coordinates(id), Map.coordinates(origin)) <= Bots.ESSENCE_RADIUS,
						"v3 · le filon %s est dans le rayon de convoitise de %s" % [id, origin])


## Régions d’un seul tenant, île plus grande, côte nette, îlots, lacs et rivières continues.
func _check_v3_regions() -> void:
	var land := {V2: 0, V3: 0}
	var same3 := {V2: 0, V3: 0}
	var all: Array[Vector2i] = []
	for q in range(-Map.RADIUS, Map.RADIUS + 1):
		for r in range(maxi(-Map.RADIUS, -q - Map.RADIUS), mini(Map.RADIUS, Map.RADIUS - q) + 1):
			var cell := Vector2i(q, r)
			all.append(cell)
			for profile: String in [V2, V3]:
				var ground := Map.terrain(cell, profile)
				if ground == "eau":
					continue
				land[profile] += 1
				var same := 0
				for offset: Vector2i in Map.NEIGHBORS:
					if Map.terrain(cell + offset, profile) == ground:
						same += 1
				if same >= 3:
					same3[profile] += 1
	var growth: float = float(land[V3]) / float(land[V2])
	_expect(growth >= 1.4 and growth <= 1.6, "v3 · la terre émergée grandit de 40 à 60 %% (%d → %d, ×%.2f)" % [land[V2], land[V3], growth])
	var share: float = float(same3[V3]) / float(land[V3])
	_expect(share >= 0.93 and share > float(same3[V2]) / land[V2],
		"v3 · %.1f %% des cases de terre ont au moins 3 voisines du même terrain (v2 : %.1f %%)"
		% [100.0 * share, 100.0 * same3[V2] / land[V2]])
	for cell in all:
		if Map.distance(cell) >= Map.RADIUS - 1:
			_expect(Map.terrain(cell, V3) == "eau", "v3 · la mer entoure l’île au bord du monde (%s)" % Map.key(cell))
	# Composantes d’un même terrain (six voisins).
	var parts := func(match_cell: Callable) -> Array:
		var seen := {}
		var sizes := []
		for start in all:
			if seen.has(start) or not match_cell.call(start):
				continue
			var queue: Array[Vector2i] = [start]
			seen[start] = true
			var index := 0
			while index < queue.size():
				var cell := queue[index]
				index += 1
				for offset: Vector2i in Map.NEIGHBORS:
					var next := cell + offset
					if not seen.has(next) and Map.distance(next) <= Map.RADIUS and match_cell.call(next):
						seen[next] = true
						queue.append(next)
			sizes.append(queue)
		return sizes
	var islands: Array = parts.call(func(cell: Vector2i) -> bool: return Map.terrain(cell, V3) != "eau")
	islands.sort_custom(func(a: Array, b: Array) -> bool: return a.size() > b.size())
	_expect(Vector2i.ZERO in islands[0] and islands[0].size() > 0.95 * land[V3],
		"v3 · une grande île porte les sièges (%d cases)" % islands[0].size())
	_expect(islands.size() >= 4 and islands[1].size() < 60, "v3 · des îlots autour de la grande île (%d)" % (islands.size() - 1))
	var forests: Array = parts.call(func(cell: Vector2i) -> bool: return Map.terrain(cell, V3) == "foret")
	var biggest := 0
	for part: Array in forests:
		biggest = maxi(biggest, part.size())
	_expect(biggest >= 150, "v3 · une grande forêt d’un seul tenant (%d cases)" % biggest)
	var chains: Array = parts.call(func(cell: Vector2i) -> bool: return Map.terrain(cell, V3) == "montagne")
	var ranges := chains.filter(func(part: Array) -> bool: return part.size() >= 12)
	_expect(ranges.size() >= 4, "v3 · au moins quatre chaînes de montagnes de 12 cases ou plus (%d)" % ranges.size())
	var rivers: Array = parts.call(func(cell: Vector2i) -> bool: return Map.is_river(cell, V3))
	_expect(rivers.size() >= 4, "v3 · au moins quatre rivières (%d)" % rivers.size())
	for river: Array in rivers:
		var mouth := false
		for cell: Vector2i in river:
			_expect(Map.terrain(cell, V3) == "eau" and Map.deposit(Map.key(cell), V3).is_empty(),
				"v3 · la rivière %s est de l’eau sans gisement" % Map.key(cell))
			for offset: Vector2i in Map.NEIGHBORS:
				if Map.terrain(cell + offset, V3) == "eau" and not Map.is_river(cell + offset, V3):
					mouth = true
		_expect(river.size() >= 6 and mouth, "v3 · une rivière de %d cases se jette dans la mer ou un lac" % river.size())
	var lakes: Array = parts.call(func(cell: Vector2i) -> bool:
		return Map.terrain(cell, V3) == "eau" and not Map.is_river(cell, V3))
	_expect(lakes.size() >= 3, "v3 · des lacs à l’intérieur des terres (%d)" % (lakes.size() - 1))


## Les deux sièges ont le même berceau (trois anneaux) en symétrie centrale et le même
## premier anneau.
func _check_v3_seats_mirror() -> void:
	var pandagart := Map.coordinates(Map.capitals(V3)["1"][0])
	var lunargent := Map.coordinates(Map.capitals(V3)["2"][0])
	for q in range(-3, 4):
		for r in range(maxi(-3, -q - 3), mini(3, 3 - q) + 1):
			var offset := Vector2i(q, r)
			var mine := pandagart + offset
			var theirs := lunargent - offset
			_expect(Map.terrain(mine, V3) == Map.terrain(theirs, V3) and Map.quality(mine, V3) == Map.quality(theirs, V3),
				"v3 · berceau en miroir : %s et %s (%s q%d / %s q%d)" % [Map.key(mine), Map.key(theirs),
				Map.terrain(mine, V3), Map.quality(mine, V3), Map.terrain(theirs, V3), Map.quality(theirs, V3)])
			if Map.distance(offset) == 1:
				_expect(Map.terrain(pandagart + offset, V3) == Map.terrain(lunargent + offset, V3),
					"v3 · premier anneau identique dans la direction %s" % offset)
	var sites := {"repaire": Map.raid_sites(V3)}
	sites.merge(Map.essence_sites(V3))
	for kind: String in sites:
		_expect(Map.coordinates(sites[kind][0]) - pandagart == lunargent - Map.coordinates(sites[kind][1]),
			"v3 · %s de Lunargent en miroir de celui de Pandagart" % kind)
	# Option 1A, pour les deux sièges : bois et pierre à 1 pas, fer à 2 ; et les mêmes
	# gisements ordinaires : vivres à 1 pas, herbes à 2, cristaux à 4.
	for seat in [pandagart, lunargent]:
		var nearest := {}
		for q in range(-4, 5):
			for r in range(maxi(-4, -q - 4), mini(4, 4 - q) + 1):
				var steps := Map.distance(Vector2i(q, r))
				var resource: String = Map.deposit(Map.key(seat + Vector2i(q, r)), V3).get("resource", "")
				if steps > 0 and not resource.is_empty():
					nearest[resource] = mini(nearest.get(resource, 99), steps)
		_expect(nearest.get("bois") == 1 and nearest.get("pierre") == 1 and nearest.get("fer") == 2
			and nearest.get("vivres") == 1 and nearest.get("herbes") == 2 and nearest.get("cristaux") == 4,
			"v3 · %s : bois, pierre et vivres à 1 pas, herbes et fer à 2, cristaux à 4 (%s)" % [Map.key(seat), nearest])
	var valley: Dictionary = Territory.new_map(START, true, V3)
	var FirstSteps: GDScript = load("res://scripts/first_steps.gd")
	var camps := [FirstSteps.pillagers_tile(valley, "1"), FirstSteps.pillagers_tile(valley, "2")]
	_expect(camps == ["1:0", "-7:-3"] and Map.terrain(Map.coordinates(camps[1]), V3) == "foret"
		and Map.quality(Map.coordinates(camps[0]), V3) == Map.quality(Map.coordinates(camps[1]), V3),
		"v3 · les pillards campent sur la même forêt à côté de chaque siège (%s)" % [camps])


func _check_v3_rules() -> void:
	_expect(Map.active == Map.HISTORIC, "Le test garde le profil actif historique")
	_expect(Map.GEOGRAPHIES == [Map.HISTORIC, V2, V3] and Map.known(V3), "v3 · la géographie v3 est connue")
	_expect(Map.radius(V3) == Map.RADIUS and Map.radius(V2) == Map.LEGACY_RADIUS and Map.radius(Map.HISTORIC) == 42,
		"Chaque géographie peint son rayon")
	_expect(not Map.column_rivers(V3) and Map.column_rivers(V2) and Map.column_rivers(Map.HISTORIC),
		"Seules les anciennes géographies suivent le cours en colonne")
	var beyond := 0
	for q in range(-Map.RADIUS, Map.RADIUS + 1):
		for r in range(maxi(-Map.RADIUS, -q - Map.RADIUS), mini(Map.RADIUS, Map.RADIUS - q) + 1):
			var cell := Vector2i(q, r)
			if Map.distance(cell) > Map.LEGACY_RADIUS:
				beyond += 1
				_expect(Map.terrain(cell, Map.HISTORIC) == "eau" and Map.terrain(cell, V2) == "eau",
					"Au-delà du rayon 42, l’historique et la v2 ne portent que de l’eau (%s)" % Map.key(cell))
	_expect(beyond > 0 and not Map.valid("53:0") and Map.valid("52:0"), "Le rayon des cases valides est 52")
	var valley: Dictionary = Territory.new_map(START, true, V3)
	_expect(Map.profile_of(valley) == V3 and Territory.valid_map(valley, ["1", "2"]), "v3 · la vallée à deux est valide")
	_expect(valley["tiles"]["-8:-2"] == {"city": "-8:-3", "building": "ferme", "level": 1}, "v3 · Lunargent a sa ferme")
	var copied: Dictionary = JSON.parse_string(JSON.stringify(valley))
	_expect(Territory.valid_map(copied, ["1", "2"]) and Map.profile_of(copied) == V3
		and Map.profile_of(Territory.seat_view(valley, "2")) == V3, "v3 · la géographie survit à la sérialisation et aux vues")
	var WarMap: GDScript = load("res://scripts/war_map.gd")
	var field: Dictionary = WarMap._battlefield(valley)
	var lairs: Array = field.keys().filter(func(id: String) -> bool: return field[id].get("kind") == "lair")
	_expect(lairs.size() == 8, "v3 · huit repaires sur le champ de bataille (%d)" % lairs.size())
	_expect(Map.lair_site("3:-1", V3) == "foret" and Map.lair_site("-11:-2", V3) == "foret" and Map.lair_site("21:-30", V3) == "tour",
		"v3 · le terrain du repaire choisit sa rencontre, la même pour les deux sièges")
	# Le profil actif n’entre pas dans les règles : le rattachement lit la vue du siège.
	var view: Dictionary = Territory.seat_view(valley, "1")
	_expect(Territory.claim_sources_in(view, "5:-2") == [] and not Territory.claim_sources_in(view, "1:-1").is_empty(),
		"v3 · la capitale rattache ses voisines, pas un filon lointain")
	Map.use(V3)
	_expect(Map.terrain(Vector2i(14, -5)) == "montagne" and Map.is_river(Vector2i.ZERO) == false,
		"v3 · l’affichage d’une partie v3 lit la carte figée")
	Map.use(Map.HISTORIC)
