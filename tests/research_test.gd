extends "res://tests/support/muted_scene_tree.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const TechCatalog = preload("res://scripts/tech_catalog.gd")
const ArmyLoadout = preload("res://scripts/army_loadout.gd")
const ArmyStats = preload("res://scripts/army_stats.gd")
const START := 1_800_000_000
const ECONOMY := "sylviculture"
const MILITARY := "manoeuvres_de_place"
const ESSENCE := "ambre_de_lisiere"

var failures := 0


func _initialize() -> void:
	_test_timing_and_production()
	_test_refusals_and_army()
	_test_stacked_bonuses()
	_test_save()
	if failures == 0:
		print("OK — recherche en temps réel, essences, bonus et sauvegarde")
	quit(0 if failures == 0 else 1)


func _test_timing_and_production() -> void:
	var city = CityFixture.established(START)
	city.release_workers("futaie", 1_000)
	var before: Dictionary = city.resources.duplicate()
	var rates: Dictionary = city.production_rates()
	for essence in TechCatalog.ESSENCES:
		_expect(before.get(essence) == 0.0 and rates.get(essence) == 0.0, "%s est une réserve initialement vide et sans production" % essence)
		_expect(city.resource_name(essence) == TechCatalog.ESSENCES[essence]["name"], "%s porte le nom de son catalogue" % essence)
	_expect(city.can_research(ECONOMY), "La recherche économique initiale est disponible sans essence")
	var result: Dictionary = city.start_research(ECONOMY)
	var due: int = START + TechCatalog.TECHNOLOGIES[ECONOMY]["duration"]
	_expect(result.get("ok", false) and result.get("due_at") == due, "La recherche commence avec sa durée nominale")
	_expect(city.resources["bois"] == before["bois"] - 22 and city.resources["herbes"] == before["herbes"] - 12,
		"Le coût est débité immédiatement")
	var offline = World.new(START)
	_expect(offline.restore(city.snapshot()), "Une recherche en cours peut être restaurée")
	city.advance_to(due - 1)
	_expect(city.acquired_technologies().is_empty() and city.production_rates() == rates, "Avant l’échéance, le rendement reste identique")
	var exact: Dictionary = city.advance_to(due)
	_expect(city.research_in_progress().is_empty() and city.acquired_technologies() == [ECONOMY], "La recherche est acquise à l’échéance exacte")
	var new_rates: Dictionary = city.production_rates()
	for resource in rates:
		var expected: float = rates[resource] * 1.10 if resource == "bois" else rates[resource]
		_expect(is_equal_approx(new_rates[resource], expected), "La production de %s tient compte du bonus ciblé et des ouvriers" % resource)
	var finish := due + 600
	city.advance_to(finish)
	var report: Dictionary = offline.advance_to(finish)
	_expect(report["finished"] == exact["finished"] and report["finished"].size() == 1 and report["finished"][0]["at"] == due,
		"Le rattrapage rapporte une seule fin de recherche à la bonne date")
	_expect(offline.acquired_technologies() == [ECONOMY] and offline.research_in_progress().is_empty(), "Le rattrapage termine la recherche en cours")
	var expected_wood: float = before["bois"] - 22 + rates["bois"] * (due - START + 600 * 1.10) / 3600.0
	_expect(is_equal_approx(offline.resources["bois"], expected_wood) and is_equal_approx(city.resources["bois"], expected_wood),
		"Les deux simulations appliquent le bonus uniquement aux secondes suivant l’échéance")


func _test_refusals_and_army() -> void:
	var city = CityFixture.established(START)
	city.resources["ecus"] = 0.0
	_test_refusal(city, "inconnue", "inconnue")
	_test_refusal(city, "greffes_lunaires", "Prérequis")
	_test_refusal(city, MILITARY, "Ressources")
	city.resources["ecus"] = 6.0
	_expect(city.start_research(ECONOMY).get("ok", false), "La première recherche est lancée")
	_test_refusal(city, MILITARY, "en cours")
	city.advance_to(START + 90)
	_test_refusal(city, ECONOMY, "déjà acquise")
	_expect(city.can_research(MILITARY) and city.start_research(MILITARY).get("ok", false), "La recherche militaire initiale démarre sans essence")
	_expect(city.military_technologies().is_empty(), "Une recherche militaire en cours ne renforce pas encore l’armée")
	city.advance_to(START + 210)
	_expect(city.military_technologies() == [MILITARY], "Seules les recherches militaires terminées sont exposées à l’armée")
	var units := {"garde": 2, "arcaniste": 1}
	var normal := ArmyStats.effective_army(units)
	var context := ArmyLoadout.context_for(city.military_technologies(), [], {})
	var boosted := ArmyStats.effective_army(units, context)
	_expect(boosted["garde"]["stats"]["defense"] == normal["garde"]["stats"]["defense"] + 2.0 and boosted["arcaniste"] == normal["arcaniste"],
		"Les manœuvres augmentent de deux points la défense des unités de ligne")
	_test_refusal(city, "prismes_de_veille", "Ressources")
	var crystals: float = city.resources["cristaux"]
	city.resources[ESSENCE] = 2.0
	_expect(city.start_research("prismes_de_veille").get("ok", false), "La recherche avec essence peut être lancée après l’obtention du prérequis")
	_expect(city.resources[ESSENCE] == 1.0 and is_equal_approx(city.resources["cristaux"], crystals - 8.0),
		"L’essence est débitée avec les cristaux")


func _test_refusal(city: World, id: String, reason: String) -> void:
	var before: Dictionary = city.snapshot()
	_expect(not city.can_research(id), "%s est signalée comme indisponible" % id)
	var result: Dictionary = city.start_research(id)
	_expect(not result.get("ok", true) and reason in result.get("message", ""), "%s est refusée avec un motif explicite (%s)" % [id, reason])
	_expect(city.snapshot() == before, "Un refus ne débite rien et ne change pas la recherche en cours")


func _test_stacked_bonuses() -> void:
	var city := CityFixture.established(START)
	city.resources.merge({"bois": 500.0, "herbes": 300.0, "cristaux": 55.0, "pierre": 410.0,
		"ecus": 320.0, "vivres": 200_000.0, "givre_de_scories": 5.0, "foudre_de_veine": 7.0}, true)
	var rates := city.production_rates()
	for id in [ECONOMY, "greffes_lunaires", "taille_de_carriere", "distillation_des_prismes", "registres_de_foire", "chartes_des_bourgs"]:
		var result := city.start_research(id)
		_expect(result["ok"], "%s peut être étudiée après ses prérequis" % id)
		if not result["ok"]:
			return
		city.advance_to(result["due_at"])
	var boosted := city.production_rates()
	_expect(is_equal_approx(boosted["bois"], rates["bois"] * 1.16), "Les bonus de 10 % et 6 % s’additionnent sur le bois")
	_expect(is_equal_approx(boosted["herbes"], rates["herbes"] * 1.12) and is_equal_approx(boosted["cristaux"], rates["cristaux"] * 1.15),
		"Les bonus sur les herbes et cristaux s’appliquent séparément")
	_expect(boosted["pierre"] == 0.0 and boosted["ecus"] == 0.0, "Les bonus ne créent pas de production sans ouvriers")


func _test_save() -> void:
	var city = CityFixture.established(START)
	_expect(city.start_research(ECONOMY).get("ok", false), "La cité à sauvegarder lance la sylviculture")
	city.advance_to(START + 90)
	_expect(city.start_research("greffes_lunaires").get("ok", false), "La cité à sauvegarder lance une deuxième recherche")
	city.advance_to(START + 120)
	city.resources[ESSENCE] = 3.0
	var folder := "user://research-test-%s" % Time.get_ticks_usec()
	var store := Store.new(folder)
	_expect(store.save(city), "La sauvegarde enregistre la recherche acquise et la recherche en cours")
	var loaded = Store.new(folder).load_world(START + 600)
	_expect(loaded.now == START + 120 and loaded.acquired_technologies() == [ECONOMY], "Le rechargement retrouve la recherche acquise")
	_expect(loaded.research_in_progress() == {"id": "greffes_lunaires", "start": START + 90, "end": START + 240},
		"La recherche en cours conserve ses dates après rechargement")
	_expect(loaded.resources.get(ESSENCE) == 3.0, "Le stock d’essence survit au rechargement")
	loaded.advance_to(START + 600)
	_expect(loaded.acquired_technologies() == [ECONOMY, "greffes_lunaires"] and loaded.research_in_progress().is_empty(),
		"La recherche sauvegardée se termine pendant l’absence")

	var legacy_path := folder.path_join("a.json")
	var old_city = CityFixture.established(START)
	old_city.resources["bois"] = 42.0
	var legacy: Dictionary = CityFixture.legacy_snapshot(old_city)
	legacy.erase("acquired_technologies")
	legacy.erase("research")
	for essence in TechCatalog.ESSENCES:
		legacy["resources"].erase(essence)
	var file := FileAccess.open(legacy_path, FileAccess.WRITE)
	_expect(file != null, "Une sauvegarde antérieure à la recherche peut être écrite")
	if file != null:
		file.store_string(JSON.stringify({"version": 1, "revision": 1, "world": legacy}))
		file.close()
		loaded = Store.new(folder).load_world(START + 600)
		_expect(loaded.resources["bois"] == 42.0 and loaded.acquired_technologies().is_empty() and loaded.research_in_progress().is_empty(),
			"L’ancienne sauvegarde charge son stock et démarre avec un arbre vierge")
		for essence in TechCatalog.ESSENCES:
			_expect(loaded.resources.get(essence) == 0.0, "L’ancienne sauvegarde reçoit un stock vide de %s" % essence)
	DirAccess.remove_absolute(legacy_path)
	DirAccess.remove_absolute(folder)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)
