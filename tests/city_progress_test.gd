extends "res://tests/support/muted_scene_tree.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Game = preload("res://main.tscn")
const START := 1_800_000_000

class ControlledGame extends "res://scripts/game.gd":
	var wall: int
	var ticks := 0

	func _wall_timestamp() -> int:
		return wall

	func _monotonic_msec() -> int:
		return ticks

var failures := 0


func _initialize() -> void:
	var world = World.new(START)
	_expect(World.BUILDINGS.size() + World.LOT_BUILDINGS.size() == 15, "La cité possède quinze types de bâtiment")
	if not world.has_method("lot_unlocked"):
		_expect(false, "Le monde expose l’état des terrains")
		quit(failures)
		return

	_check_expansion(world)
	_check_districts()
	_check_construction()
	_check_full_city()
	_check_legacy_save()
	_check_economy()
	_check_solo_clock.call_deferred()


func _check_solo_clock() -> void:
	var folder := "user://city-clock-%s" % Time.get_ticks_usec()
	var future := int(Time.get_unix_time_from_system())
	var real_time := future - 8 * 86400
	var seeded := CityFixture.established(real_time)
	_expect(Store.new(folder).save(seeded), "I01 · une cité est sauvegardée avant le saut d’horloge")
	var game := _open_solo(folder, future)
	var resumed_at: int = game.world.now
	_expect(resumed_at <= real_time + 86400, "I01 · une avance de huit jours borne le rattrapage")
	_expect(game.world.build_on("clos", "jardin"), "I01 · un chantier peut être payé après le saut")
	var due: int = game.world.jobs["construction"]["end"]
	game.wall = real_time
	game.ticks = 15_000
	game._catch_up()
	_expect(game.world.now == resumed_at + 15 and int(game.world.jobs["construction"]["end"]) == due,
		"I01 · la correction en session conserve la progression et l’échéance")
	game._save()
	var stock: float = game.world.resources["bois"]
	var saved_at: int = game.world.now
	game.free()

	game = _open_solo(folder, real_time)
	_expect(game.world.now == saved_at and is_equal_approx(game.world.resources["bois"], stock),
		"I01 · la relance après correction ne rejoue aucune seconde")
	var remaining := maxi(2, due - saved_at)
	game.ticks = (remaining - 1) * 1000
	game._catch_up()
	_expect(game.world.jobs.has("construction") and game.world.resources["bois"] > stock,
		"I01 · la production reprend et le chantier attend son échéance")
	game._save()
	game.free()
	game = _open_solo(folder, real_time + remaining)
	_expect(game.world.now == due and game.world.lots["clos"] == "jardin" and not game.world.jobs.has("construction"),
		"I01 · une relance normale termine le chantier déjà payé à son échéance")
	game.free()
	_remove_save(folder)
	_check_autosave_retry(real_time)
	if failures == 0:
		print("OK — expansion, construction, progression hors ligne et anciens terrains")
	quit(failures)


func _check_autosave_retry(wall: int) -> void:
	var folder := "user://city-retry-%s" % Time.get_ticks_usec()
	var lock := folder.path_join(".write-lock")
	DirAccess.make_dir_recursive_absolute(lock)
	var owner := lock.path_join("%s-test" % OS.get_process_id())
	var marker := FileAccess.open(owner, FileAccess.WRITE)
	marker.close()
	var game := _open_solo(folder, wall)
	_expect(not game._save_ok, "I09 · l’écriture initiale attend le verrou actif")
	_expect(game.world.start_upgrade("futaie"), "I09 · le premier chantier est payé pendant l’attente")
	game._save()
	DirAccess.remove_absolute(owner)
	DirAccess.remove_absolute(lock)
	game.ticks = 500
	game._process(0.5)
	var store := Store.new(folder)
	_expect(game._save_ok and store.load_world(wall).jobs.has("construction"),
		"I09 · le premier cycle après libération sauvegarde le chantier")
	game.world.resources["ecus"] = 50.0
	game.wall += 8 * 86400
	game.ticks = 15_499
	game._process(0.5)
	_expect(store.load_world(wall).resources["ecus"] == 0.0, "I09 · le délai démarre à la dernière écriture réussie")
	game.ticks = 15_500
	game._process(0.5)
	_expect(store.load_world(wall).resources["ecus"] == 50.0, "I09 · l’écriture automatique suit l’horloge monotone")
	game.free()
	_remove_save(folder)


func _open_solo(folder: String, wall: int) -> ControlledGame:
	var game := Game.instantiate()
	game.set_script(ControlledGame)
	var controlled := game as ControlledGame
	controlled.save_folder = folder
	controlled.wall = wall
	root.add_child(controlled)
	return controlled


func _remove_save(folder: String) -> void:
	for slot in ["a.json", "b.json"]:
		DirAccess.remove_absolute(folder.path_join(slot))
	DirAccess.remove_absolute(folder)


func _check_expansion(world) -> void:
	_expect(world.lot_unlocked("clos") and not world.lot_unlocked("belvedere"), "Seul le Clos est accessible à la fondation")
	_expect(not world.lot_unlocked("absent") and not world.build_on("belvedere", "jardin"), "Une parcelle voilée ou inconnue reste inutilisable")
	_expect(world.available_buildings("clos").has("jardin") and not world.available_buildings("clos").has("carriere"), "Une parcelle révèle les constructions du rang actuel")
	var groups := [["belvedere", "porte", "rives"], ["halles", "remparts", "estacade"], ["bosquet", "coteau"], ["hauts", "tours"]]
	for group in groups:
		for lot in group:
			_expect(not world.lot_unlocked(lot), "La parcelle %s attend le prochain niveau" % lot)
		for resource in world.resources:
			world.resources[resource] = 10000.0
		var due: int = world.now + world.upgrade_duration("academie")
		_expect(world.start_upgrade("academie"), "L’amélioration de l’académie démarre")
		world.advance_to(due - 1)
		_expect(not world.lot_unlocked(group[0]), "Le voile reste en place avant l’échéance")
		var report: Dictionary = world.advance_to(due)
		_expect(report["finished"].size() == 1, "Le bilan rapporte un événement par amélioration")
		var detail: String = report["finished"][0]["detail"]
		for lot in group:
			_expect(world.lot_unlocked(lot) and detail.contains(World.LOTS[lot]), "La fin du chantier révèle et annonce %s" % lot)


func _check_districts() -> void:
	var world = World.new(START)
	world.levels["academie"] = 2
	_expect(world.available_buildings("rives") == ["carriere"], "Au niveau 2, la carrière a un terrain réservé en lisière")
	_expect(world.available_buildings("porte").has("marche"), "Le marché peut s’installer dans le centre")
	_expect(not world.available_buildings("porte").has("scierie"), "Une scierie ne se construit pas en centre-ville")
	_expect(not world.available_buildings("clos").has("marche"), "Les parcelles agricoles restent dédiées à la récolte")


func _check_construction() -> void:
	var world = CityFixture.established(START)
	for resource in world.resources:
		world.resources[resource] = 150.0
	_expect(world.start_upgrade("academie"), "L’académie peut évoluer dès la fondation")
	world.advance_to(world.jobs["construction"]["end"])
	_expect(world.build_on("rives", "carriere"), "La carrière occupe sa parcelle de lisière")
	var job: Dictionary = world.jobs["construction"]
	_expect(world.construction_site(job["id"]) == "rives" and world.available_buildings("rives").is_empty(), "Le chantier désigne et réserve sa parcelle")
	var folder := "user://city-test-%s" % Time.get_ticks_usec()
	world.strategy_data = {"guild": {"name": "Aube"}}
	_expect(Store.new(folder).save(world), "Une partie avec nouvelle construction s’enregistre")
	var store := Store.new(folder)
	var loaded = store.load_world(START)
	_expect(loaded.strategy_data == world.strategy_data, "Les données stratégiques survivent à la sauvegarde")
	loaded.advance_to(int(job["end"]) + 3600)
	var quarry: Dictionary = World.LOT_BUILDINGS.get("carriere", {})
	var first_rate: float = float(quarry["rate"])
	_expect(loaded.lots["rives"] == "carriere" and loaded.building_level("carriere") == 1, "La carrière s’achève pendant l’absence")
	_expect(is_equal_approx(loaded.resources["pierre"], world.resources["pierre"] + first_rate), "La pierre n’est produite qu’après la construction")
	_expect(not loaded.available_buildings("porte").has("carriere"), "Une nouvelle parcelle ne propose que les types encore absents")
	_expect(loaded.start_upgrade("rives"), "Une construction de parcelle peut être améliorée")
	var due: int = loaded.jobs["construction"]["end"]
	_expect(store.save(loaded), "L’amélioration d’une parcelle s’enregistre")
	loaded = Store.new(folder).load_world(due)
	loaded.advance_to(due)
	_expect(loaded.building_level("rives") == 2 and loaded.production_rates()["pierre"] > first_rate, "L’amélioration hors ligne accroît la production")
	DirAccess.remove_absolute(folder.path_join("a.json"))
	DirAccess.remove_absolute(folder.path_join("b.json"))
	DirAccess.remove_absolute(folder)


func _check_legacy_save() -> void:
	var world = CityFixture.established(START)
	var legacy: Dictionary = world.snapshot()
	legacy.erase("strategy")
	legacy.erase("lot_levels")
	legacy["resources"].erase("pierre")
	legacy["resources"].erase("ecus")
	legacy["lots"] = {"clos": "", "belvedere": "jardin"}
	_expect(world.restore(legacy), "Une sauvegarde d’origine demeure compatible")
	_expect(world.levels == {"academie": 1, "futaie": 1, "serre": 1, "atelier": 1}
		and world.population == 12 and world.resources["bois"] == 105.0,
		"La reprise conserve les bâtiments, la population et les stocks de l’ancienne cité")
	_expect(world.lot_unlocked("belvedere") and world.building_level("belvedere") == 1 and world.resources["pierre"] == 0.0, "Un ancien terrain bâti reste accessible")
	legacy["lots"]["belvedere"] = ""
	legacy["jobs"]["construction"] = {"id": "belvedere/observatoire", "start": START, "end": START + 100}
	_expect(world.restore(legacy) and world.lot_unlocked("belvedere"), "Un ancien chantier reste accessible")
	_expect(world.strategy_data.is_empty(), "Une sauvegarde d’origine reçoit un état stratégique vide")
	world.advance_to(START + 100)
	_expect(world.lots["belvedere"] == "observatoire" and world.lot_unlocked("belvedere"), "Un ancien chantier termine sous le niveau requis aujourd’hui")
	world.levels["academie"] = 2
	_expect(world.available_buildings("clos").has("marche"), "Une partie déjà bâtie peut utiliser ses places libres malgré une ancienne affectation")
	legacy["levels"]["futaie"] = 6
	_expect(world.restore(legacy) and world.building_level("futaie") == 6,
		"Un niveau atteint avant l’introduction du plafond est conservé")


func _check_full_city() -> void:
	var world = CityFixture.established(START)
	for resource in world.resources:
		world.resources[resource] = 15000.0
	for level in range(1, 5):
		_expect(world.start_upgrade("academie"), "L’académie atteint le niveau %s" % (level + 1))
		world.advance_to(world.jobs["construction"]["end"])
	var starting_rates: Dictionary = world.production_rates()
	var training_duration: int = world.training_duration()
	var academy_duration: int = world.upgrade_duration("academie")
	var expedition_duration: int = world.expedition_duration("foret")
	var expedition_herbs: int = world.expedition_cost("foret")["herbes"]
	for lot in World.LOTS:
		var choices: Array[String] = world.available_buildings(lot)
		_expect(not choices.is_empty(), "Il reste une construction pour la parcelle %s" % lot)
		if not choices.is_empty():
			_expect(world.build_on(lot, choices[0]), "La cité complète peut construire %s" % choices[0])
			world.advance_to(world.jobs["construction"]["end"])
	_expect(world.lot_levels.size() == World.LOTS.size(), "Les quinze bâtiments font partie de la ville finale")
	_expect(world.production_rates()["ecus"] > 0 and world.production_rates()["pierre"] > 0, "Le marché et la carrière produisent leurs ressources")
	_expect(is_equal_approx(world.production_rates()["herbes"], (starting_rates["herbes"] + 32.0) * 1.08), "Le grenier bonifie la production du jardin et de la serre")
	_expect(world.training_duration() < training_duration and world.upgrade_duration("academie") < academy_duration, "La caserne accélère la formation et la bibliothèque les travaux de l’académie")
	_expect(world.expedition_duration("foret") < expedition_duration and world.expedition_cost("foret")["herbes"] < expedition_herbs, "L’écurie et l’infirmerie améliorent les expéditions")
	if world.has_method("expedition_reward"):
		_expect(world.expedition_reward("foret")["cristaux"] > World.EXPEDITIONS["foret"]["reward"]["cristaux"], "Les sentinelles bonifient les récompenses")
	else:
		_expect(false, "Le mur a un effet sur le rendement des expéditions")


func _check_economy() -> void:
	var world = World.new(START)
	var before: Dictionary = world.resources.duplicate()
	_expect(not world.spend({"bois": 1, "pierre": 1}) and world.resources == before, "Une dépense impossible ne débite aucune ressource")
	_expect(not world.spend({"bois": -1}) and not world.spend({"absent": 1}), "Une dépense invalide n’altère pas le stock")
	_expect(world.spend({"bois": 1}) and world.resources["bois"] == before["bois"] - 1, "Une dépense financée débite le stock")
	var entry: Dictionary = world.record("commerce", "Un échange", "Deux ballots")
	_expect(entry["at"] == START and world.chronicle.has(entry), "Le journal public enregistre à l’heure du monde")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)
