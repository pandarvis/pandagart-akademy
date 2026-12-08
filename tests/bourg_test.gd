extends "res://tests/support/muted_scene_tree.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const World = preload("res://scripts/world.gd")
const Map = preload("res://scripts/territory_map.gd")
const Session = preload("res://scripts/valley_session.gd")
const Territory = preload("res://scripts/territory.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Strategy = preload("res://scripts/strategy.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const START := 1_800_000_000
const BOURG := "1:1"

class TestHost extends Session:
	func _timestamp() -> int:
		return START

var failures := 0


func _initialize() -> void:
	# Ces scénarios sont écrits sur la géographie historique ; la vallée v2 a ses propres tests.
	Map.new_games = Map.HISTORIC
	call_deferred("_run")


func _run() -> void:
	_check_rename_and_expansion()
	_check_report()
	_check_advice()
	_check_local_supply_overflow()
	_check_bourg_farm()
	_check_territory_refusals()
	_check_fever_cured()
	_check_fever_missed()
	_check_fever_valley()
	await _check_valley()
	if failures == 0:
		print("OK — nom, influence, rapport et conseils des bourgs par siège")
	quit(failures)


func _check_rename_and_expansion() -> void:
	var world := CityFixture.established(START)
	var atlas: Dictionary = Territory.map_state(world)
	atlas["tiles"][BOURG] = _plot("0:0")
	_expect(Territory.perform(world, ["build", BOURG, "prevot"])["ok"], "Le prévôt lance la fondation du bourg")
	Territory.advance(world, START + 60)
	_expect(Territory.perform(world, ["rename", BOURG, "                      Les   Prés  "])["ok"],
		"Le prévôt peut renommer le bourg après normalisation des espaces")
	_expect(Territory.city(world, BOURG).get("name") == "Les Prés", "Le nouveau nom est conservé dans la carte")
	_expect(Territory.perform(world, ["rename", BOURG, "LES PRÉS"])["ok"], "Le bourg peut changer la casse de son propre nom")
	for name: String in ["  ", "À", "a".repeat(25), "pAnDaGaRt", "clairval", "Nom\n", "Nom\u0085"]:
		var result: Dictionary = Territory.perform(world, ["rename", BOURG, name])
		_expect(not result["ok"] and not result["message"].is_empty(), "Le nom invalide est refusé avec un motif · " + name)
	_expect(Territory.city(world, BOURG).get("name") == "LES PRÉS", "Les refus préservent le nom du bourg")
	_expect(Territory.perform(world, ["rename", "0:0", "é".repeat(24)])["ok"], "La capitale accepte aussi un nom de 24 caractères")
	_expect(Territory.perform(world, ["claim", "2:1", BOURG])["ok"], "Le bourg peut rattacher une case voisine")
	Territory.advance(world, START + 120)
	_expect(Territory.tile(world, "2:1").get("city") == BOURG, "La case rattachée revient au bourg")
	_expect(BOURG in Territory.claim_sources(world, "3:1"), "Une case du bourg prolonge sa frontière au-delà de son centre")
	_expect(Territory.perform(world, ["claim", "3:1", BOURG])["ok"], "Le bourg rayonne depuis sa nouvelle frontière")
	atlas["tiles"]["-1:1"] = _plot("0:0")
	_expect(Territory.perform(world, ["rename", "0:0", "Bourg de la Source"])["ok"]
		and Territory.perform(world, ["build", "-1:1", "prevot"])["ok"], "Une autre fondation est possible après un renommage")
	Territory.advance(world, START + 180)
	_expect(Territory.city(world, "-1:1").get("name") != "Bourg de la Source"
		and Territory.city(world, "0:0").get("name") == "Bourg de la Source",
		"Un nouveau bourg reçoit un nom libre si son nom habituel est déjà pris")


func _check_report() -> void:
	var world := CityFixture.established(START)
	var atlas: Dictionary = Territory.new_map(START, true)
	_add_bourg(atlas, BOURG, "1")
	atlas["tiles"]["1:0"] = _plot(BOURG, "scierie", 1)
	atlas["tiles"]["7:-6"] = _plot(BOURG)
	atlas["tiles"]["2:1"] = _plot("2:2")
	world.bind_deposit_map(atlas, "1")
	_expect(world.assign_workers("1:0", 2_000), "Deux habitants travaillent au bois du bourg")
	var data: Dictionary = Territory.seat_view(atlas, "1")
	var report: Dictionary = Territory.zone_report(world, BOURG, data)
	var wood: Dictionary = report.get("deposits", {}).get("1:0", {})
	_expect(wood.get("resource") == "bois" and wood.get("richness") == 13.0 and wood.get("slots") == 4_000
		and wood.get("workers") == 2_000 and wood.get("production") == 26.0 and wood.get("city") == BOURG,
		"Le rapport détaille le gisement exploité et le rattache au bourg")
	_expect(report.get("deposits", {}).has("7:-6") and not report.get("deposits", {}).has("-22:0"),
		"Le rapport suit toutes les terres du bourg dans un rayon limité")
	_expect(report.get("essences", {}).get("8:-7", {}).get("resource") == "ambre_de_lisiere",
		"Une essence dans le rayon d’une terre du bourg figure dans le rapport")
	_expect(report.get("population") == 12_000 and report.get("workers") == 2_000 and report.get("unassigned") == 10_000,
		"Le rapport compte les habitants du bourg et les postes occupés sur ses terres")
	var food: Dictionary = report.get("food", {})
	_expect(is_equal_approx(food.get("stock", 0.0), 39_200.0) and is_equal_approx(food.get("balance", 0.0), -7_840.0)
		and is_equal_approx(food.get("hours", 0.0), 5.0), "Le rapport donne le stock, le solde horaire et l’autonomie")
	Territory.perform_on_map(world, atlas, "1", ["specialty", BOURG, "vivres"])
	var fed: Dictionary = Territory.zone_report(world, BOURG, data)
	_expect(fed.get("food", {}).get("hours") == INF, "Un bourg excédentaire a une autonomie illimitée")
	var threats: Array = report.get("threats", [])
	_expect(_has_threat(threats, "kingdom", "2:-2"), "Une cité bot proche est signalée")
	_expect(_has_threat(threats, "border", "2:1") and not _has_threat(threats, "border", "2:2"),
		"Seules les cases adverses contiguës figurent dans les menaces de frontière")
	_expect(_has_threat(threats, "raid", "2:0") and not _has_threat(threats, "raid", "-3:1"),
		"Le rapport signale les sites de raid dans le rayon du bourg")
	atlas["tiles"]["2:0"] = _plot(BOURG, "scierie", 1)
	atlas["tiles"]["2:0"]["raid_at"] = START + 480
	var raid := _find_threat(Territory.zone_report(world, BOURG, data)["threats"], "raid", "2:0")
	_expect(not raid.has("raid_at"), "Un raid à venir reste inconnu sans tour de guet")
	atlas["tiles"]["1:0"] = _plot(BOURG, "guet", 1)
	raid = _find_threat(Territory.zone_report(world, BOURG, data)["threats"], "raid", "2:0")
	_expect(raid.get("raid_at") == START + 480, "La tour de guet révèle la date du raid")


func _check_advice() -> void:
	var world := CityFixture.established(START)
	var atlas: Dictionary = Territory.map_state(world)
	_add_bourg(atlas, BOURG, "1")
	atlas["tiles"]["1:0"] = _plot(BOURG)
	var without_supply: Array = Territory.zone_advice(world, BOURG)
	_expect(not without_supply.is_empty() and without_supply[0].get("order") == ["specialty", BOURG, "vivres"],
		"Si le grenier de la capitale est trop bas, le premier conseil propose la spécialité vivres")
	_expect("5 h" in without_supply[0]["text"] and "6 000 repas" in without_supply[0]["text"]
		and "+14 k repas/h" in without_supply[0]["text"],
		"Le conseil urgent chiffre les vivres manquants et le gain de la spécialité")
	world.resources["vivres"] = 60_000.0
	var advice: Array = Territory.zone_advice(world, BOURG)
	_expect(advice.size() >= 3 and advice.size() <= 4, "Les conseils prioritaires tiennent en quatre entrées")
	if advice.size() < 3:
		return
	_expect(advice[0].get("order") == ["supply", BOURG], "Les vivres à cinq heures d’autonomie passent en premier")
	_expect(advice[0]["text"] == "Il reste 5 h de réserve à Bourg d’essai 1:1. Envoyez 30 000 repas depuis Pandagart. Arrivée dans 1 min 26 s.",
		"Le conseil d’envoi précise la réserve, le départ, la quantité et le trajet")
	var staffing: Array = advice[1].get("order", [])
	_expect(staffing.size() == 3 and staffing[0] == "workers" and int(staffing[2]) > 0,
		"Les habitants sans poste déclenchent un conseil d’affectation")
	var claim: Array = advice[2].get("order", [])
	_expect(claim.size() == 3 and claim[0] == "claim" and claim[2] == BOURG
		and Map.quality(Map.coordinates(claim[1])) == 3, "Un gisement riche et libre est proposé au bourg")
	for item: Dictionary in advice:
		_expect(not item.get("text", "").is_empty() and (item.has("order") != item.has("focus")),
			"Chaque conseil contient du texte et une action exploitable")
		if item.has("order"):
			_expect(Territory.perform(world, item["order"])["ok"], "L’ordre conseillé peut être passé tel quel")
		else:
			_expect(Map.valid(item["focus"]), "La cible du conseil est une case de la carte")
	var pending: Array = Territory.zone_advice(world, BOURG)
	_expect(not pending.is_empty() and pending[0].get("focus") == BOURG,
		"Un ravitaillement en cours est signalé sans proposer un doublon")
	_expect("La caravane livrera 30 000 repas dans 1 min 26 s." in pending[0]["text"],
		"Le bourg indique l’arrivée du ravitaillement en cours")
	atlas["cities"][BOURG]["food"] = 100.0
	var late: Array = Territory.zone_advice(world, BOURG)
	_expect("46 s" in late[0]["text"] and "1 min 26 s" in late[0]["text"] and "après" in late[0]["text"],
		"Une caravane en retard indique le délai avant la pénurie et celui avant l’arrivée")
	atlas["cities"][BOURG]["food"] = 150_000.0
	for id in ["2:0", "3:0"]:
		atlas["tiles"][id] = _plot(BOURG)
	var well_fed: Array = Territory.zone_advice(world, BOURG)
	_expect(well_fed.any(func(item: Dictionary) -> bool: return item.get("order") == ["specialty", BOURG, "bois"]),
		"Trois forêts riches et une réserve suffisante motivent la spécialité bois")
	_expect(well_fed.any(func(item: Dictionary) -> bool:
		return item.get("order") == ["specialty", BOURG, "bois"] and "+50 %" in item["text"] and "repas/h" in item["text"]),
		"Le conseil de spécialité bois chiffre son bénéfice et son bilan vivrier")
	Territory.perform(world, ["specialty", BOURG, "vivres"])
	atlas["cities"][BOURG]["food"] = 31_000.0
	var dependent_on_food: Array = Territory.zone_advice(world, BOURG)
	_expect(not dependent_on_food.any(func(item: Dictionary) -> bool: return item.get("order") == ["specialty", BOURG, "bois"]),
		"Le bois n’est pas conseillé si ce changement provoquerait une pénurie en moins de six heures")


func _check_local_supply_overflow() -> void:
	var world := CityFixture.established(START)
	var atlas := Territory.map_state(world)
	_add_bourg(atlas, BOURG, "1")
	var bourg: Dictionary = atlas["cities"][BOURG]
	bourg["population"] = 0
	bourg["food"] = 179_000.0
	world.resources["vivres"] = 60_000.0
	_expect(Territory.perform(world, ["supply", BOURG])["ok"] and world.resources["vivres"] == 30_000.0,
		"I03 · la caravane débite son chargement au départ")
	var events := Territory.advance(world, START + 86)
	_expect(bourg["food"] == 180_000.0 and is_equal_approx(world.resources["vivres"], 59_000.0 + 10_000.0 * 86.0 / 3600.0),
		"I03 · le bourg garde un vivre et la capitale récupère les vingt-neuf autres")
	_expect(events.any(func(event: Dictionary) -> bool:
		return "1 000 repas livrés" in event["detail"] and "29 k rapportés à Pandagart" in event["detail"]),
		"I03 · la chronique distingue les quantités livrées et rapportées")


func _check_bourg_farm() -> void:
	var world := CityFixture.established(START)
	var atlas := Territory.map_state(world)
	atlas["tiles"][BOURG] = _plot("0:0")
	_expect(Territory.perform(world, ["build", BOURG, "prevot"])["ok"], "I04 · la fondation du Gué démarre")
	Territory.advance(world, START + 60)
	var farm := "2:1"
	_expect(Territory.perform(world, ["claim", farm, BOURG])["ok"], "I04 · le Gué rattache la Prairie Lunaire")
	Territory.advance(world, START + 120)
	_expect(Territory.perform(world, ["build", farm, "ferme"])["ok"], "I04 · le Gué construit une ferme")
	Territory.advance(world, START + 160)
	_expect(Territory.perform(world, ["workers", farm, "1000"])["ok"], "I04 · un habitant travaille à la ferme du Gué")
	var bourg: Dictionary = atlas["cities"][BOURG]
	bourg["food"] = 40_000.0
	_expect(is_equal_approx(Territory.food(world, BOURG)["made"], 16_160.0)
		and Territory.food(world, "0:0")["made"] == 22_000.0 and world.food_balance_per_hour() == 10_000.0,
		"I04 · les douze vivres par heure de la ferme reviennent au Gué")
	_expect(Territory.zone_report(world, BOURG)["food"]["hours"] == INF
		and Territory.zone_advice(world, BOURG)[0].get("order") != ["supply", BOURG],
		"I04 · le rapport et les conseils lisent le solde excédentaire du Gué")
	var capital_stock: float = world.resources["vivres"]
	Territory.advance(world, START + 1960)
	_expect(is_equal_approx(bourg["food"], 42_080.0) and is_equal_approx(world.resources["vivres"], capital_stock + 5_000.0),
		"I04 · le rattrapage crédite chaque grenier de sa propre récolte")


func _check_territory_refusals() -> void:
	var world := CityFixture.established(START)
	var atlas := Territory.map_state(world)
	_add_bourg(atlas, BOURG, "1")
	atlas["tiles"]["1:0"] = _plot(BOURG, "scierie", 1)
	var busy := Territory.perform(world, ["claim", "1:-1", BOURG])
	_expect(busy["ok"], "Le bourg commence son rattachement")
	var second := Territory.perform(world, ["claim", "2:1", BOURG])
	_expect(not second["ok"] and second["message"] == "Bourg d’essai 1:1 rattache déjà Col des Veilleurs. Encore 29 s.",
		"Le refus de rattachement cite la ville, le terrain en cours et le temps restant")
	var reserved := Territory.perform(world, ["claim", "1:-1", "0:0"])
	_expect(not reserved["ok"] and reserved["message"] ==
		"Bourg d’essai 1:1 rattache déjà ce terrain. Choisissez une autre case marquée d'un point doré.",
		"Le refus pour une case réservée nomme la ville et indique comment repérer une autre case")
	_expect(Territory.building_blocker(world, "upgrade", "1:0") ==
		"Pour passer au niveau 2, améliorez d'abord l’Académie de Pandagart.",
		"Le refus d’amélioration cite l’Académie quand elle limite le bourg")
	world.levels["academie"] = 2
	_expect(Territory.building_blocker(world, "upgrade", "1:0") ==
		"Pour passer au niveau 2, améliorez d'abord la Maison du prévôt de Bourg d’essai 1:1.",
		"Le refus d’amélioration cite la Maison du prévôt quand elle limite le bourg")
	atlas["tiles"]["1:0"]["damaged"] = true
	_expect(Territory.building_blocker(world, "upgrade", "1:0") == "Réparez le bâtiment avant de l'améliorer.",
		"Le refus d’amélioration d’une exploitation endommagée indique la réparation")


func _check_valley() -> void:
	var folder := "res://bourg-valley-%s.tmp" % Time.get_ticks_usec()
	var port := 32000 + randi_range(0, 9000)
	var host := TestHost.new()
	var client := Session.new()
	root.add_child(host)
	root.add_child(client)
	var started := host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"])
	_expect(started == OK, "Le serveur de la vallée démarre")
	if started == OK:
		_add_bourg(host.territory_map, BOURG, "1")
		_add_bourg(host.territory_map, "2:1", "2")
		host.territory_map["tiles"]["1:2"] = _plot("2:2")
		host.territory_map["seats"]["1"]["claims"][BOURG] = {"tile": "2:0", "start": START, "remaining": 42.0}
		client.join("127.0.0.1", port, 2, "forme-deux")
		await _wait(func() -> bool: return client.state == "connected")
		_expect(client.state == "connected", "Le siège 2 reçoit la carte de la vallée")
		if client.state == "connected":
			await _rename_valley(client, BOURG, "Secret", false)
			await _rename_valley(client, "2:1", "pandagart", false)
			await _rename_valley(client, "2:1", "Val d’Argent", true)
			_expect(client.territory_map["cities"][BOURG]["name"] == "Bourg d’essai " + BOURG,
				"Le nom de l’autre bourg demeure inchangé")
			var world := CityFixture.established(START)
			_expect(world.restore(client.snapshot), "Le client recharge le monde de son siège")
			var data: Dictionary = Territory.seat_view(client.territory_map, "2")
			_expect(Territory.zone_report(world, BOURG, data).is_empty()
				and Territory.zone_advice(world, BOURG, data).is_empty(), "Le siège 2 n’obtient aucun détail sur le bourg du siège 1")
			var advice: Array = Territory.zone_advice(world, "2:1", data)
			_expect(Territory.zone_report(world, "2:1", data).get("name") == "Val d’Argent"
				and not advice.is_empty(), "Le siège 2 voit le rapport et les conseils de son bourg renommé")
			_expect(not advice.any(func(item: Dictionary) -> bool: return item.get("order") == ["claim", "2:0", "2:1"]),
				"Le conseil de rattachement écarte les cases visées par l’autre siège")
	client.free()
	host.free()
	DirAccess.remove_absolute(folder.path_join(Session.SAVE_FILE))
	DirAccess.remove_absolute(folder)


func _rename_valley(client: Session, id: String, name: String, accepted: bool) -> void:
	var result := {}
	var on_updated := func(update: Dictionary) -> void: result.merge(update["order"], true)
	client.updated.connect(on_updated)
	_expect(client.send_order("territoire", ["rename", id, name]), "Le client transmet l’ordre territorial")
	await _wait(func() -> bool: return not result.is_empty())
	client.updated.disconnect(on_updated)
	_expect(result.get("ok") == accepted and not result.get("message", "").is_empty(), "Le serveur vérifie le siège et répond avec un message")


func _wait(done: Callable) -> void:
	var deadline := Time.get_ticks_msec() + 20000  # Large : la vérification tourne parfois sur une machine chargée.
	while not done.call() and Time.get_ticks_msec() < deadline:
		await process_frame


## Izel (hero_events.gd) : une fièvre rare frappe un bourg après le niveau III ; des herbes livrées à
## temps la soignent et Izel rejoint l’Académie, une seule fois.
func _check_fever_cured() -> void:
	var world := CityFixture.established(START)
	var atlas := Territory.map_state(world)
	_add_bourg(atlas, BOURG, "1")
	world.levels["academie"] = 2
	Actions.advance(world, START + 60)
	_expect(HeroEvents.scheduled_fever(world).is_empty() and HeroEvents.fever_view(world).is_empty(),
		"Fièvre · rien avant le niveau III de l’Académie")
	world.levels["academie"] = 3
	Actions.advance(world, START + 120)
	var coming := HeroEvents.scheduled_fever(world)
	var first_delay: Array = HeroEvents.FEVER_FIRST_DELAY
	_expect(not coming.is_empty() and coming["city"] == BOURG and HeroEvents.fever_view(world).is_empty()
		and int(coming["at"]) >= START + 120 + int(first_delay[0])
		and int(coming["at"]) < START + 120 + int(first_delay[0]) + int(first_delay[1]),
		"Fièvre · programmée quelques heures après le niveau III, sans être encore annoncée")
	if coming.is_empty():
		return
	var start := int(coming["at"])
	Actions.advance(world, start - 1)
	_expect(HeroEvents.active_fever(world, BOURG).is_empty(), "Fièvre · rien avant son heure")
	world.resources["herbes"] = 10.0
	Actions.advance(world, start + 30)
	var fever := HeroEvents.active_fever(world, BOURG)
	_expect(not fever.is_empty() and int(fever["deadline"]) == start + HeroEvents.FEVER_SECONDS
		and _titles(world, "Fièvre · Bourg d’essai " + BOURG) == 1, "Fièvre · déclarée à son heure, une entrée de Chronique")
	var refused := Territory.perform(world, ["remedy", BOURG])
	_expect(not refused["ok"] and "herbes" in refused["message"] and world.resources["herbes"] > 9.0,
		"Fièvre · l’envoi exige %d herbes à la capitale" % HeroEvents.FEVER_HERBS)
	_expect(not Territory.perform(world, ["remedy", "0:0"])["ok"], "Fièvre · la capitale ne reçoit pas d’herbes")
	world.resources["herbes"] = 100.0
	var sent := Territory.perform(world, ["remedy", BOURG])
	fever = HeroEvents.active_fever(world, BOURG)
	_expect(sent["ok"] and is_equal_approx(world.resources["herbes"], 100.0 - HeroEvents.FEVER_HERBS) and fever.has("remedy")
		and int(fever["remedy"]["arrives_at"]) <= int(fever["deadline"]), "Fièvre · les herbes partent de la capitale")
	_expect(not Territory.perform(world, ["remedy", BOURG])["ok"], "Fièvre · un seul envoi d’herbes")
	if not fever.has("remedy"):
		return
	var arrival := int(fever["remedy"]["arrives_at"])
	Actions.advance(world, arrival - 1)
	_expect(not Strategy.hero_status(world, "izel")["trained"], "Fièvre · Izel attend l’arrivée des herbes")
	var caravans_before := HeroEvents.caravans(world)
	var report := Actions.advance(world, arrival + 5)
	_expect(Strategy.hero_status(world, "izel")["trained"] and HeroEvents.has_joined(world, "izel")
		and "izel" in HeroEvents.welcomed(world) and _titles(world, "Izel Lieverre rejoint l’Académie") == 1
		and report["finished"].any(func(event: Dictionary) -> bool: return event.get("hero") == "izel"),
		"Fièvre · les herbes arrivées à temps font venir Izel, annoncée dans la Chronique")
	_expect(HeroEvents.caravans(world) == caravans_before + 1, "Fièvre · la caravane d’herbes compte pour les caravanes sans perte")
	_expect(HeroEvents.food_factor(world, BOURG, arrival + 3600) == 1.0, "Fièvre · un bourg soigné ne perd rien")
	Actions.advance(world, arrival + 12 * 86_400)
	_expect(_titles(world, "Izel Lieverre rejoint l’Académie") == 1 and HeroEvents.scheduled_fever(world).is_empty()
		and HeroEvents.fever_view(world).get("status") == "cured", "Fièvre · Izel ne vient qu’une fois, plus aucune fièvre ensuite")
	var reopened := World.new(START)
	_expect(reopened.restore(JSON.parse_string(JSON.stringify(world.snapshot()))) and HeroEvents.has_joined(reopened, "izel")
		and Strategy.hero_status(reopened, "izel")["trained"], "Fièvre · l’arrivée d’Izel est sauvegardée")


## Une fièvre manquée : petite baisse de production du bourg pendant un jour, puis une autre fièvre plus tard.
func _check_fever_missed() -> void:
	var world := CityFixture.established(START)
	var atlas := Territory.map_state(world)
	_add_bourg(atlas, BOURG, "1")
	# Un bourg nourri garde ses habitants : sa production de vivres reste mesurable.
	atlas["cities"][BOURG].merge({"specialty": "vivres", "food": 180_000.0}, true)
	world.levels["academie"] = 3
	Actions.advance(world, START + 60)
	var coming := HeroEvents.scheduled_fever(world)
	if coming.is_empty():
		_expect(false, "Fièvre manquée · une fièvre est programmée")
		return
	var start := int(coming["at"])
	var deadline := start + HeroEvents.FEVER_SECONDS
	Actions.advance(world, deadline - 30)
	var healthy := Territory.food(world, BOURG)
	world.resources["herbes"] = 500.0
	var late := Territory.perform(world, ["remedy", BOURG])
	_expect(not late["ok"] and late["message"].begins_with("Trop tard"), "Fièvre manquée · une caravane qui arriverait trop tard est refusée")
	Actions.advance(world, deadline + 3600)
	var weakened := Territory.food(world, BOURG)
	print("DEBUG ", _titles(world, "Fièvre passée · Bourg d’essai " + BOURG), " ", HeroEvents.penalty(world, BOURG), " ", HeroEvents.food_factor(world, BOURG, deadline + 3600), " ", healthy, " ", weakened, " ", world.now, " ", deadline)
	_expect(_titles(world, "Fièvre passée · Bourg d’essai " + BOURG) == 1 and not HeroEvents.penalty(world, BOURG).is_empty()
		and HeroEvents.food_factor(world, BOURG, deadline + 3600) == HeroEvents.FEVER_PRODUCTION
		and not weakened.is_empty() and float(weakened["made"]) < float(healthy["made"]) * 0.9,
		"Fièvre manquée · le bourg produit moins de vivres et la Chronique l’annonce")
	_expect(not Strategy.hero_status(world, "izel")["trained"] and not HeroEvents.has_joined(world, "izel")
		and world.population > 0 and atlas["cities"].has(BOURG), "Fièvre manquée · pas d’Izel, et le bourg reste à la cité")
	var next := HeroEvents.scheduled_fever(world)
	_expect(not next.is_empty() and int(next["at"]) >= deadline + int(HeroEvents.FEVER_RETRY_DELAY[0]),
		"Fièvre manquée · une autre fièvre viendra des jours plus tard")
	Actions.advance(world, deadline + HeroEvents.FEVER_PENALTY_SECONDS + 60)
	_expect(HeroEvents.food_factor(world, BOURG, world.now) == 1.0 and HeroEvents.penalty(world, BOURG).is_empty(),
		"Fièvre manquée · la production revient après un jour")
	# Un long rattrapage hors ligne applique la baisse à l’heure : même bilan qu’heure par heure.
	var stepped := CityFixture.established(START)
	_add_bourg(Territory.map_state(stepped), BOURG, "1")
	Territory.map_state(stepped)["cities"][BOURG].merge({"specialty": "vivres", "food": 180_000.0}, true)
	stepped.levels["academie"] = 3
	var offline := CityFixture.established(START)
	_add_bourg(Territory.map_state(offline), BOURG, "1")
	Territory.map_state(offline)["cities"][BOURG].merge({"specialty": "vivres", "food": 180_000.0}, true)
	offline.levels["academie"] = 3
	Actions.advance(stepped, START + 60)
	Actions.advance(offline, START + 60)
	for hour in range(1, 49):
		Actions.advance(stepped, START + 60 + hour * 3600)
	Actions.advance(offline, START + 60 + 48 * 3600)
	var stepped_food := float(Territory.state(stepped)["cities"][BOURG]["food"])
	_expect(stepped_food > 0.0 and is_equal_approx(stepped_food, float(Territory.state(offline)["cities"][BOURG]["food"]))
		and _titles(offline, "Fièvre passée · Bourg d’essai " + BOURG) == 1,
		"Fièvre manquée · le rattrapage hors ligne donne les mêmes vivres qu’heure par heure")


## Vallée : chaque siège a sa fièvre, ses herbes et son Izel.
func _check_fever_valley() -> void:
	var atlas: Dictionary = Territory.new_map(START, true)
	_add_bourg(atlas, BOURG, "1")
	_add_bourg(atlas, "2:1", "2")
	var first := CityFixture.established(START)
	var second := CityFixture.established(START)
	first.levels["academie"] = 3
	second.levels["academie"] = 1
	var worlds := {"1": first, "2": second}
	for seat: String in worlds:
		worlds[seat].bind_deposit_map(atlas, seat)
	Actions.advance_map(worlds, START + 60, atlas)
	var coming := HeroEvents.scheduled_fever(first)
	_expect(not coming.is_empty() and coming["city"] == BOURG and HeroEvents.scheduled_fever(second).is_empty(),
		"Fièvre en vallée · seul le siège à l’Académie III attend une fièvre, dans son propre bourg")
	if coming.is_empty():
		return
	Actions.advance_map(worlds, int(coming["at"]) + 10, atlas)
	first.resources["herbes"] = 100.0
	second.resources["herbes"] = 100.0
	_expect(not Territory.perform_on_map(second, atlas, "2", ["remedy", BOURG])["ok"]
		and not Territory.perform_on_map(second, atlas, "2", ["remedy", "2:1"])["ok"],
		"Fièvre en vallée · l’autre siège ne peut ni soigner ce bourg ni inventer une fièvre chez lui")
	_expect(Territory.perform_on_map(first, atlas, "1", ["remedy", BOURG])["ok"], "Fièvre en vallée · le siège 1 envoie ses herbes")
	Actions.advance_map(worlds, int(coming["at"]) + HeroEvents.FEVER_SECONDS, atlas)
	_expect(HeroEvents.has_joined(first, "izel") and not HeroEvents.has_joined(second, "izel")
		and not Strategy.hero_status(second, "izel")["trained"], "Fièvre en vallée · Izel rejoint le seul siège qui a soigné son bourg")


func _titles(world: World, title: String) -> int:
	return world.chronicle.filter(func(event: Dictionary) -> bool: return event["title"] == title).size()


func _add_bourg(atlas: Dictionary, id: String, seat: String) -> void:
	atlas["cities"][id] = {"name": "Bourg d’essai " + id, "seat": seat, "population": 12_000,
		"food": 39_200.0, "specialty": "equilibre", "hungry": false}
	atlas["tiles"][id] = _plot(id, "prevot", 1)


func _plot(city: String, building := "", level := 0) -> Dictionary:
	return {"city": city, "building": building, "level": level}


func _has_threat(threats: Array, kind: String, tile: String) -> bool:
	return not _find_threat(threats, kind, tile).is_empty()


func _find_threat(threats: Array, kind: String, tile: String) -> Dictionary:
	for item: Dictionary in threats:
		if item["kind"] == kind and item["tile"] == tile:
			return item
	return {}


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)
