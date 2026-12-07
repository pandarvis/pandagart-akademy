extends "res://tests/support/muted_scene_tree.gd"

const START := 1_800_000_000
const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Territory = preload("res://scripts/territory.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Actions = preload("res://scripts/city_actions.gd")
const CityFixture = preload("res://tests/support/city_fixture.gd")
var failures := 0


func _initialize() -> void:
	var world_script: Script = load("res://scripts/world.gd")
	var store_script: Script = load("res://scripts/world_store.gd")
	if world_script == null or store_script == null:
		quit(1)
		return

	_check_founding()
	_check_parallel_construction()
	_check_guided_training()
	var fresh := CityFixture.established(START)
	var before: float = fresh.resources["bois"]
	var cost: int = fresh.upgrade_cost("futaie")["bois"]
	_expect(fresh.start_upgrade("futaie"), "Un chantier peut être lancé")
	_expect(not fresh.start_upgrade("serre"), "Un seul chantier est actif")
	var boundary: int = fresh.jobs["construction"]["end"]
	var old_rate: float = fresh.production_rates()["bois"]
	var folder := "user://world-test-%s" % Time.get_ticks_usec()
	var store = store_script.new(folder)
	_expect(store.save(fresh), "La partie avec chantier est enregistrée")
	var other_process = store_script.new(folder)
	var reopened = other_process.load_world(START + 3600)
	var report: Dictionary = reopened.advance_to(START + 3600)
	_expect(reopened.levels["futaie"] == 2, "L’amélioration se termine en l’absence du joueur")
	_expect(report["finished"].size() == 1, "Le bilan contient le chantier terminé")
	var new_rate: float = reopened.production_rates()["bois"]
	var expected: float = before - cost + (old_rate * (boundary - START) + new_rate * (3600 + START - boundary)) / 3600.0
	_expect(is_equal_approx(expected, reopened.resources["bois"]), "La production tient compte de l’heure du chantier")
	_expect(reopened.rivals["aube"]["level"] != reopened.rivals["cendres"]["level"], "Les rivaux progressent à des rythmes distincts")
	_expect(not report["rivals"].is_empty(), "Le bilan décrit les changements chez les rivaux")
	_expect(other_process.save(reopened), "La nouvelle progression est enregistrée")
	var next_open = store_script.new(folder).load_world(START + 3600)
	_expect(next_open.advance_to(START + 3600)["seconds"] == 0, "Rouvrir ne double pas la production")
	_expect(next_open.advance_to(START - 100)["seconds"] == 0 and next_open.now == START + 3600, "Reculer l’horloge ne recule pas le monde")
	var damaged := FileAccess.open(folder.path_join("b.json"), FileAccess.WRITE)
	damaged.store_string("{")
	damaged.close()
	var recovered = store_script.new(folder).load_world(START + 3600)
	_expect(recovered.now == START and recovered.jobs.has("construction"), "Un fichier endommagé laisse la sauvegarde précédente récupérable")
	_write(folder.path_join("b.json"), '{"version":{},"revision":2,"world":{}}')
	recovered = store_script.new(folder).load_world(START + 3600)
	_expect(recovered.jobs.has("construction"), "L’en-tête JSON incorrect laisse lire l’autre sauvegarde")
	_write(folder.path_join("b.json"), '{"version":1,"revision":2,"world":{"now":1800000000,"mages":1,"allegiance":"","resources":{"bois":{}},"levels":{},"jobs":{},"rivals":{},"chronicle":[]}}')
	var writer = store_script.new(folder)
	var winner = writer.load_world(START + 3600)
	_expect(winner.jobs.has("construction"), "Une valeur de progression incorrecte laisse lire l’autre sauvegarde")
	_expect(writer.load_world(START + 3600).jobs.has("construction"), "Relire la même sauvegarde n’efface pas la progression")
	var other_writer = store_script.new(folder)
	var stale = other_writer.load_world(START)
	winner.pledge("aube")
	_expect(writer.save(winner), "La session active enregistre son allégeance")
	stale.pledge("cendres")
	_expect(not other_writer.save(stale), "Une session obsolète ne peut pas remplacer la sauvegarde")
	_expect(store_script.new(folder).load_world(START).allegiance == "aube", "La partie conserve l’allégeance déjà enregistrée")

	var city := CityFixture.established(START)
	_expect(city.build_on("clos", "jardin"), "Le joueur choisit où construire une nouvelle source de production")
	var placed: Dictionary = city.advance_to(START + 70)
	_expect(city.lots["clos"] == "jardin" and placed["finished"].size() == 1, "La parcelle se bâtit à l’échéance")
	_expect(city.production_rates()["herbes"] == 90.0, "Le jardin bâti augmente la production en herbes")
	_expect(not city.build_on("clos", "observatoire"), "Un terrain construit reste occupé")
	_expect(city.pledge("aube") and not city.pledge("cendres"), "Le héros reste exclusif à l’allégeance choisie")
	_expect(city.start_training() and city.start_expedition("foret"), "Former un mage et partir en expédition sont compatibles")
	var mages: int = city.mages
	var expedition_report: Dictionary = city.advance_to(START + 500)
	_expect(city.mages == mages + 1 and expedition_report["finished"].size() == 2, "Formation et expédition se terminent pendant l’absence")
	_expect(city.trade("cendres"), "Le commerce avec une autre faction reste possible")
	var trading_rival = city.rivals["cendres"]["level"]
	city.advance_to(START + 365 * 86400)
	_expect(city.rivals["cendres"]["level"] > trading_rival, "Les cités continuent à évoluer sur de longues périodes")

	DirAccess.remove_absolute(folder.path_join("a.json"))
	DirAccess.remove_absolute(folder.path_join("b.json"))
	DirAccess.remove_absolute(folder)
	_check_solo_recovery()
	_check_write_lock()
	if failures == 0:
		print("OK — simulation, sauvegarde, allégeance, formation, commerce et PvE")
	quit(failures)


func _check_founding() -> void:
	var city := World.new(START)
	_expect(city.levels == {"academie": 1, "futaie": 0, "serre": 0, "atelier": 0}
		and city.lot_levels.is_empty() and city.population == 4_000 and city.free_workers() == 4_000,
		"La fondation ne possède que l’Académie et loge quatre habitants sans poste")
	_expect(city.housing_capacity() >= city.population and city.production_rates()["bois"] == 0.0,
		"L’Académie loge les habitants et une parcelle vide ne produit rien")
	if city.building_level("futaie") != 0:
		return
	var initial := city.resources.duplicate()
	# La fondation finance tout le début ; la réserve des deux premiers bâtiments tient toujours.
	city.resources["bois"] = 70.0
	city.resources["herbes"] = 20.0
	_expect(not city.build_on("clos", "scierie") and city.resources["bois"] == 70.0,
		"Un chantier concurrent ne peut pas consommer la réserve des deux premiers bâtiments")
	city.resources["bois"] = 73.0
	Strategy.ensure(city)
	_expect(is_equal_approx(city.available_stock("bois"), 3.0),
		"Seul le bois qui dépasse les deux premiers chantiers est disponible")
	city.resources = initial
	_expect(city.resources["cristaux"] >= World.BUILDINGS["academie"]["cost"]["cristaux"],
		"La fondation finance aussi l’Académie II des premières minutes")
	_expect(Actions.perform(city, "upgrade", ["futaie"])["ok"], "La Futaie peut être construite au niveau 1")
	city.advance_to(START + 19)
	_expect(city.building_level("futaie") == 0 and city.jobs.has("construction"), "La Futaie attend la fin de son chantier")
	var saved := World.new(START)
	_expect(saved.restore(JSON.parse_string(JSON.stringify(city.snapshot()))), "Une cité vide avec chantier peut être rechargée")
	saved.advance_to(START + 20)
	_expect(saved.building_level("futaie") == 1 and saved.worker_assignments().get("futaie") == 1_000
		and saved.production_rates()["bois"] > 0.0 and saved.assign_workers("futaie", 1_000),
		"La Futaie livrée en 20 s emploie un bûcheron et garde un poste que le joueur peut pourvoir")
	_expect(Actions.perform(saved, "upgrade", ["serre"])["ok"], "La Serre peut suivre immédiatement la Futaie")
	saved.advance_to(START + 50)
	_expect(saved.building_level("serre") == 1 and saved.food_balance_per_hour() > 0.0,
		"La Serre produit assez de vivres pour les quatre habitants")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)


func _write(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()


func _check_solo_recovery() -> void:
	var folder := "user://world-recovery-%s" % Time.get_ticks_usec()
	var healthy := World.new(START)
	Territory.prepare(healthy, START)
	Strategy.ensure(healthy)
	healthy.resources["ecus"] = 50.0
	healthy.strategy_data["heroes"]["flamme"] = true
	Strategy.select_hero(healthy, "flamme")
	healthy.strategy_data["units"]["eclaireur"] = 60
	_expect(Store.new(folder).save(healthy), "La révision saine est sauvegardée")
	var newer := healthy.snapshot()
	newer["resources"]["ecus"] = 75.0
	var atlas: Dictionary = newer["strategy"][Territory.KEY]
	var cities: Dictionary = atlas["cities"]
	atlas.erase("cities")
	_expect_recovery(folder, newer, "B01 · carte sans villes")
	atlas["cities"] = cities
	atlas["tiles"]["0:0"]["city"] = "9:9"
	_expect_recovery(folder, newer, "B01 · capitale sans ville liée")
	atlas["tiles"]["0:0"]["city"] = "0:0"
	atlas["wars"] = []
	_expect_recovery(folder, newer, "B01 · guerres mal formées")
	atlas.erase("wars")
	newer["research"] = {"id": "greniers_de_relais", "start": START, "end": START + 10}
	_expect_recovery(folder, newer, "B01 · recherche sans prérequis")
	newer["research"] = {}
	newer["forged_items"] = ["objet inconnu"]
	_expect_recovery(folder, newer, "B01 · forge avec un objet inconnu")
	newer["forged_items"] = []
	newer["strategy"]["hero_artifacts"] = {"flamme": ["montre_des_passes"]}
	_expect_recovery(folder, newer, "B01 · artefact équipé absent de l’inventaire")
	newer["strategy"].erase("hero_artifacts")
	newer["resources"]["vivres"] = 3_000_000_000_000.0
	_expect_recovery(folder, newer, "M04 · stock de vivres hors limites")
	newer["resources"]["vivres"] = healthy.resources["vivres"]

	_expect(Strategy.start_battle(healthy, "foret", {"eclaireur": 60})["ok"], "Une expédition engage les unités")
	var intact := healthy.snapshot()["strategy"] as Dictionary
	newer["strategy"] = intact.duplicate(true)
	var forces: Dictionary = newer["strategy"]["battle"]["state"]["forces"]
	forces.erase("defender")
	_expect_recovery(folder, newer, "I08 · bataille sans défenseur")
	forces["defender"] = intact["battle"]["state"]["forces"]["defender"].duplicate(true)
	forces["attacker"]["sources"]["attacker"]["survivors"]["eclaireur"] = 61
	_expect_recovery(folder, newer, "I08 · effectif supérieur aux unités engagées")
	forces["attacker"]["sources"]["attacker"]["survivors"]["eclaireur"] = 60
	newer["resources"]["herbes"] = healthy.resources["herbes"]
	_write_revision(folder, newer)
	var store := Store.new(folder)
	var resumed := store.load_world(START)
	_expect(not store.recovered and Strategy.battle_active(resumed) and Strategy.army(resumed)["eclaireur"] == 0,
		"I08 · une bataille saine garde les unités engagées")
	Actions.advance(resumed, START + 6 * 3600)
	var survivors: Dictionary = Strategy.army(resumed)
	_expect(not Strategy.battle_active(resumed) and survivors["eclaireur"] > 0
		and survivors["eclaireur"] <= 60, "I08 · la bataille saine rend ses survivants")
	_expect(store.save(resumed), "I08 · le bilan se sauvegarde")
	resumed = Store.new(folder).load_world(START + 6 * 3600)
	Actions.advance(resumed, START + 6 * 3600 + 1)
	_expect(Strategy.army(resumed) == survivors, "I08 · le bilan ne rend pas les survivants une seconde fois")
	for slot in ["a.json", "b.json"]:
		DirAccess.remove_absolute(folder.path_join(slot))
	DirAccess.remove_absolute(folder)


func _expect_recovery(folder: String, damaged: Dictionary, label: String) -> void:
	_write_revision(folder, damaged)
	var store := Store.new(folder)
	var recovered := store.load_world(START)
	var restored: bool = store.recovered and recovered.resources["ecus"] == 50.0
	_expect(restored, label + " laisse la révision saine récupérable")
	if restored:
		Actions.advance(recovered, START + 60)
		_expect(recovered.now == START + 60 and Strategy.army(recovered)["eclaireur"] == 60,
			label + " permet de reprendre avec les unités de la révision saine")


func _write_revision(folder: String, state: Dictionary) -> void:
	_write(folder.path_join("b.json"), JSON.stringify({"version": Store.SAVE_VERSION, "revision": 2, "world": state}))


func _check_parallel_construction() -> void:
	var city := World.new(START)
	for resource: String in city.resources:
		city.resources[resource] = city.storage_capacity(resource)
	_expect(city.start_upgrade("academie") and not city.start_upgrade("futaie"),
		"L’Académie I ne permet qu’un chantier, amélioration de l’Académie comprise")
	var saved := World.new(START)
	var legacy: Dictionary = JSON.parse_string(JSON.stringify(city.snapshot()))
	var restored_legacy := saved.restore(legacy)
	var first := saved.construction_at("academie")
	_expect(restored_legacy and saved.jobs.has("construction") and not saved.jobs.has("construction_2")
		and first.get("id") == "academie" and int(first.get("start", 0)) == START
		and int(first.get("end", 0)) == int(city.construction_at("academie")["end"]),
		"Une sauvegarde à chantier unique conserve la première file")
	saved.advance_to(int(saved.jobs["construction"]["end"]))
	_expect(saved.start_upgrade("futaie") and not saved.start_upgrade("futaie")
		and saved.build_on("clos", "jardin") and not saved.start_upgrade("serre"),
		"L’Académie II permet deux chantiers, sur des parcelles distinctes")
	var restored := World.new(START)
	_expect(restored.restore(saved.snapshot()) and restored.jobs == saved.jobs,
		"Les deux échéances survivent à la sauvegarde")
	restored.levels["academie"] = 1
	var completed := restored.advance_to(restored.now + 120)
	_expect(restored.building_level("futaie") == 1 and restored.building_level("clos") == 1
		and completed["finished"].size() == 2, "Les deux chantiers se terminent même si l’Académie redescend")


func _check_guided_training() -> void:
	var city := World.new(START)
	for resource: String in city.resources:
		city.resources[resource] = city.storage_capacity(resource)
	Strategy.ensure(city)
	var free := World.new(START)
	_expect(free.restore(city.snapshot()), "La réserve d’essai se recharge")
	var count := int(Strategy.ArmyUnits.TRAINING_LOTS[0])
	var guided := Actions.perform(city, "train_unit", ["garde", count], true)
	var normal := Actions.perform(free, "train_unit", ["garde", count])
	_expect(guided.get("ok", false) and guided.get("due_at") == START + 5 and normal.get("ok", false)
		and int(normal.get("due_at", 0)) > START + 5, "Seul le premier recrutement guidé dure cinq secondes")
	_expect(Actions.perform(city, "build", ["clos", "jardin"], true)["ok"]
		and int(city.construction_at("clos")["end"]) == START + 5 and World.build_duration("jardin") == 35,
		"Le jardin conserve son délai normal en dehors de son étape")


func _check_write_lock() -> void:
	var folder := "user://world-lock-%s" % Time.get_ticks_usec()
	var lock := folder.path_join(".write-lock")
	DirAccess.make_dir_recursive_absolute(lock)
	var store := Store.new(folder)
	var city := store.load_world(START)
	_expect(store.save(city), "I09 · un ancien verrou vide ne bloque pas une nouvelle écriture")
	DirAccess.make_dir_absolute(lock)
	var owner := lock.path_join("%s-test" % OS.get_process_id())
	_write(owner, "")
	_expect(not store.save(city) and not store.read_only and FileAccess.file_exists(owner),
		"I09 · le propriétaire actif conserve l’exclusion")
	DirAccess.remove_absolute(owner)
	var orphan := lock.path_join("2147483647-test")
	_write(orphan, "")
	_expect(not OS.is_process_running(2147483647) and store.save(city),
		"I09 · le verrou d’un processus disparu est repris immédiatement")
	DirAccess.remove_absolute(orphan)
	DirAccess.remove_absolute(lock)
	for slot in ["a.json", "b.json"]:
		DirAccess.remove_absolute(folder.path_join(slot))
	DirAccess.remove_absolute(folder)
