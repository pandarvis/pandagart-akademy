extends SceneTree

const World = preload("res://scripts/world.gd")
const Audit = preload("res://tools/economy_audit.gd")
const Territory = preload("res://scripts/territory.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const DAY := 86_400
var failures := 0


func _initialize() -> void:
	_check_construction_curve()
	_check_storage()
	_check_fortifications()
	_check_playthroughs()
	if failures == 0:
		print("OK — progression jusqu’à J120, recherche, forge, actions utiles et dépenses")
	quit(failures)


func _check_construction_curve() -> void:
	var city := World.new(Audit.START)
	_expect(city.upgrade_duration("academie") <= 5 * 60, "Le premier chantier de l’académie dure quelques minutes")
	var seconds := 0
	var sites := World.BUILDINGS.keys() + World.LOTS.keys()
	city.lots = Audit.LOT_PLAN.duplicate()
	for level in range(1, 5):
		for site: String in sites:
			if World.BUILDINGS.has(site):
				city.levels[site] = level
			else:
				city.lot_levels[site] = level
		# La bibliothèque reste au niveau 5 dans ce calcul, même avant sa construction.
		city.lot_levels["bosquet"] = 5
		seconds += city.upgrade_duration("academie")
		city.lot_levels["bosquet"] = level
		for site: String in sites:
			if site != "academie":
				seconds += city.upgrade_duration(site)
	_expect(seconds >= 30 * DAY, "Même une file de chantiers sans pause demande au moins trente jours")
	city.levels["academie"] = 5
	for resource: String in city.resources:
		city.resources[resource] = city.storage_capacity(resource)
	_expect(not city.start_upgrade("academie"), "Le niveau maximal est appliqué même si le chantier serait finançable")


func _check_storage() -> void:
	var city := World.new(Audit.START)
	var capacity := city.storage_capacity("bois")
	var saved := city.snapshot()
	var savings := capacity + 12.5
	saved["resources"]["bois"] = savings
	_expect(city.restore(saved) and city.resources["bois"] == savings, "La sauvegarde garde son stock au-dessus du plafond")
	city.advance_to(Audit.START + DAY)
	_expect(city.resources["bois"] == savings, "Un stock au-dessus du plafond ne perd rien pendant la production")
	city.spend({"bois": 100})
	city.advance_to(Audit.START + 2 * DAY)
	_expect(city.resources["bois"] == capacity, "Après la dépense, la production remplit la réserve jusqu’au plafond")
	_expect(city.start_upgrade("academie"), "Le plafond peut changer pendant une absence")
	var stepped := World.new(city.now)
	_expect(stepped.restore(city.snapshot()), "Le chantier qui agrandit la réserve peut être rechargé")
	var due: int = city.jobs["construction"]["end"]
	city.advance_to(due + DAY)
	stepped.advance_to(due)
	stepped.advance_to(due + DAY)
	_expect(city.resources == stepped.resources and city.storage_capacity("bois") > capacity,
		"Le chantier agrandit la réserve à la même seconde en ligne et hors ligne")


func _check_playthroughs() -> void:
	var model := Audit.simulate(Audit.VISITS, [30, 60, 90, 120])
	var active := Audit.simulate(Audit.ACTIVE_VISITS, [30, 60, 90, 120])
	_expect(model["maximum"] >= 35 * DAY and model["maximum"] <= 60 * DAY,
		"Quatre visites par jour terminent la capitale entre J35 et J60")
	_expect(active["maximum"] >= 35 * DAY and active["maximum"] <= 60 * DAY
		and active["samples"][0]["max_buildings"] < 15,
		"Six visites par jour laissent la capitale inachevée à J30 et la terminent entre J35 et J60")
	var day_30: Dictionary = model["samples"][0]
	var day_60: Dictionary = model["samples"][1]
	var day_90: Dictionary = model["samples"][2]
	var day_120: Dictionary = model["samples"][3]
	var share_30: float = day_30["research_share"]
	var share_60: float = day_60["research_share"]
	_expect(share_30 >= 0.55 and share_30 <= 0.70, "Environ 60 % des recherches sont acquises à J30")
	_expect(share_60 >= 0.80 and share_60 <= 0.90, "Environ 85 % des recherches sont acquises à J60")
	_expect(day_90["research_share"] < 1.0 and day_120["technologies"].size() == Tech.TECHNOLOGIES.size(),
		"Les dernières recherches se terminent entre J90 et J120")
	var first_weapon: int = model["first_weapon"]
	var first_artifact: int = model["first_artifact"]
	_expect(first_weapon >= 10 * DAY and first_weapon < 16 * DAY, "La première arme est forgée vers J10–J15")
	_expect(first_artifact >= 20 * DAY and first_artifact < 26 * DAY, "Le premier artefact est forgé vers J20–J25")
	_expect(day_30["weapons"].get("arcaniste") == Audit.FIRST_WEAPON and day_30["artifact"] == Audit.FIRST_ARTIFACT,
		"La cité équipe sa première arme et son premier artefact")
	_expect(day_60["forged"].size() > day_30["forged"].size() and day_90["forged"].size() > day_60["forged"].size()
		and day_120["forged"].size() > day_90["forged"].size(), "La forge s’enrichit après chaque relevé de J30 à J120")
	var storage := World.new(Audit.START)
	storage.levels["academie"] = World.MAX_BUILDING_LEVEL
	for sample: Dictionary in [day_30, day_60, day_90, day_120]:
		for resource: String in sample["essences"]:
			_expect(sample["essences"][resource] < storage.storage_capacity(resource) * 0.6,
				"%s reste sous 60 %% de la réserve à J%d" % [resource, sample["day"]])
	for result: Dictionary in [model, active]:
		_expect(result["idle_bound"] < 8 * Audit.HOUR, "Une action utile est accessible en moins de huit heures sur J0–J120")
		_expect(result["min_food"] > 0.0 and result["departures"] == 0 and result["bourg_shortages"] == 0,
			"Les habitants de la capitale et des bourgs disposent toujours de vivres")
		for resource: String in result["spent"]:
			_expect(result["samples"][1]["spent"][resource] > 0.0, "%s finance au moins une action avant J60" % resource)
			_expect(result["spent"][resource] > result["samples"][1]["spent"][resource],
				"%s finance encore une action après J60" % resource)
		var deposits: Dictionary = result["samples"].back()["deposit_rates"]
		_expect(deposits["bois"] > 0 and deposits["pierre"] > 0, "Les chantiers de carte alimentent aussi les stocks de bois et de pierre")


func _check_fortifications() -> void:
	var materials := {"fortin": ["fer", "givre_de_scories"], "guet": ["ambre_de_lisiere", "foudre_de_veine"]}
	for kind: String in materials:
		var city := World.new(Audit.START)
		city.levels["academie"] = 5
		var atlas := Territory.map_state(city)
		var site := "1:-1"
		atlas["tiles"][site] = {"city": "0:0", "building": kind, "level": 4}
		var price := Territory.building_price(city, "upgrade", site)
		var before := city.resources.duplicate()
		var refusal := Territory.perform(city, ["upgrade", site])
		_expect(not refusal["ok"] and city.resources == before, "Un ouvrage sans matériaux ne débite rien")
		for resource: String in materials[kind]:
			_expect(price.get(resource, 0) > 0 and city.resource_name(resource) in refusal["message"],
				"%s est requis et signalé avant l’amélioration du %s" % [resource, kind])
		for resource: String in price:
			city.resources[resource] = price[resource]
		_expect(Territory.perform(city, ["upgrade", site])["ok"], "Le chantier rare démarre dès qu’il est financé")
		for resource: String in price:
			_expect(city.resources[resource] == 0, "%s est débité au départ du chantier" % resource)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)
