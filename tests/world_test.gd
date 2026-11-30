extends SceneTree

const START := 1_800_000_000
var failures := 0


func _initialize() -> void:
	var world_script: Script = load("res://scripts/world.gd")
	var store_script: Script = load("res://scripts/world_store.gd")
	if world_script == null or store_script == null:
		quit(1)
		return

	var fresh = world_script.new(START)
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
	_expect(reopened.levels["futaie"] == 2, "Le chantier se termine en l’absence du joueur")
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

	var city = world_script.new(START)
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
	if failures == 0:
		print("OK — simulation, sauvegarde, allégeance, formation, commerce et PvE")
	quit(failures)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)


func _write(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()
