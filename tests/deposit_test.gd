extends "res://tests/support/muted_scene_tree.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const World = preload("res://scripts/world.gd")
const Map = preload("res://scripts/territory_map.gd")
const Territory = preload("res://scripts/territory.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Store = preload("res://scripts/world_store.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const Session = preload("res://scripts/valley_session.gd")
const Strategy = preload("res://scripts/strategy.gd")
const START := 1_800_000_000
const HOUR := 3600

class TestHost extends Session:
	var clock := START

	func _timestamp() -> int:
		return clock

var failures := 0


func _initialize() -> void:
	# Ces scénarios sont écrits sur la géographie historique ; la vallée v2 a ses propres tests.
	Map.new_games = Map.HISTORIC
	call_deferred("_run")


func _run() -> void:
	_check_distribution()
	_check_workers()
	_check_damaged_assignment()
	_check_offline()
	_check_legacy_save()
	_check_legacy_frost_sites()
	await _check_valley()
	_check_v2_deposits()
	_check_historic_solo_reload()
	if failures == 0:
		print("OK — gisements, essences, main-d’œuvre, reprise et contrôle des sièges")
	quit(failures)


func _check_distribution() -> void:
	var types := {
		"foret": ["bois"], "colline": ["pierre"], "montagne": ["fer", "cristaux"],
		"plaine": ["vivres", "herbes"], "lande": ["herbes"],
	}
	var rare := Map.essence_deposits()
	var distances := {}
	var observed := {}
	for q in range(-Map.RADIUS, Map.RADIUS + 1):
		for r in range(maxi(-Map.RADIUS, -Map.RADIUS - q), mini(Map.RADIUS, Map.RADIUS - q) + 1):
			var point := Vector2i(q, r)
			var id := Map.key(point)
			var terrain := Map.terrain(point)
			var deposit := Map.deposit(id)
			if terrain == "eau":
				_expect(deposit.is_empty(), "L’eau ne contient pas de gisement " + id)
				continue
			var resource: String = deposit.get("resource", "")
			_expect(float(deposit.get("richness", 0.0)) > 0.0, "La richesse est positive " + id)
			if rare.has(id):
				var a := Map.distance(point, Vector2i.ZERO)
				var b := Map.distance(point, Vector2i(2, 2))
				_expect(mini(a, b) >= 6 and a != b and rare[id]["resource"] == resource,
					"L’essence est visible, éloignée et rattachable à un côté " + id)
				if not distances.has(resource):
					distances[resource] = [{}, {}]
				distances[resource][0 if a < b else 1][mini(a, b)] = deposit["richness"]
			else:
				_expect(resource in types[terrain], "Le gisement correspond au terrain " + id)
				observed[resource] = true
	_expect(observed.size() == 6 and rare.size() == 14, "La carte garde ses anciens filons et propose une paire de givres proche")
	for essence in Tech.ESSENCES:
		var pairs: Array = distances.get(essence, [{}, {}])
		var expected := 3 if essence == "givre_de_scories" else 2
		_expect(pairs[0].size() == expected and pairs[0] == pairs[1],
			"Les filons de %s sont répartis à distances et richesses égales." % essence)
		if essence == "givre_de_scories":
			_expect(pairs[0].has(8) and is_equal_approx(pairs[0].get(8, 0.0), 0.08),
				"Chaque capitale a un filon de givre lent à huit cases.")
	_expect(Map.essence_deposits() == rare and Map.deposit("0:1") == {"resource": "vivres", "richness": 10_000.0},
		"Le gisement est stable et sa richesse dépend de la qualité")


## Vallée v2 : 24 filons sur leur terrain naturel (ambre q1, givre et foudre q2), gisements ordinaires ailleurs.
func _check_v2_deposits() -> void:
	var v2 := Map.VALLEY_V2
	var rare := Map.essence_deposits(v2)
	_expect(rare.size() == 24, "v2 · 24 filons d’essence")
	for id: String in rare:
		# Écart n° 6, option B : l’ambre en qualité 1, givre et foudre en qualité 2.
		var grade := 1 if rare[id]["resource"] == "ambre_de_lisiere" else 2
		_expect(rare[id]["richness"] == grade * Map.ESSENCE_RATE, "v2 · le filon %s a la richesse de la qualité %d" % [id, grade])
	_expect(Map.deposit("-8:-2", v2) == {"resource": "vivres", "richness": 10_000.0}
		and Map.deposit("0:1", v2) == Map.deposit("0:1", Map.HISTORIC), "v2 · les deux fermes de départ sont des plaines de qualité 2")
	var world := CityFixture.established(START)
	world.strategy_data[Map.SOLO_KEY] = Territory.new_map(START, false, v2)
	Strategy.ensure(world)
	var atlas := Territory.map_state(world)
	# Une scierie posée sur le filon d’ambre du bassin de Pandagart.
	atlas["tiles"]["-5:1"] = {"city": "0:0", "building": "scierie", "level": 1}
	var site := Territory.deposit(world, "-5:1")
	_expect(site["resource"] == "ambre_de_lisiere" and site["slots"] == 2_000, "v2 · qualité 1 + scierie I = 2 postes sur l’ambre")
	_expect(world.assign_workers("-5:1", 2_000) and is_equal_approx(Territory.yield_rates(world).get("ambre_de_lisiere", 0.0), 0.08),
		"v2 · deux postes donnent 0,08 ambre par heure")
	_expect(Map.active == Map.HISTORIC and Territory.deposit(world, "8:-7")["resource"] == "bois",
		"v2 · la règle lit la géographie de la carte même quand l’affichage est historique")


## Un solo historique avec exploitation se recharge sans changer de géographie.
func _check_historic_solo_reload() -> void:
	var folder := "user://deposit-historic-%s" % Time.get_ticks_usec()
	var world := CityFixture.established(START)
	Strategy.ensure(world)
	var atlas := Territory.map_state(world)
	_expect(not atlas.has(Map.GEOGRAPHY_KEY), "Historique · la carte solo existante n’a pas d’identifiant")
	_expect(world.release_workers("serre", 1_000) and world.assign_workers("0:1", 1_000), "Historique · la ferme est exploitée")
	var store := Store.new(folder)
	store.load_world(START)
	_expect(store.save(world), "Historique · la partie s’enregistre")
	var reloaded: World = Store.new(folder).load_world(START)
	var loaded: Dictionary = reloaded.strategy_data.get(Map.SOLO_KEY, {})
	_expect(not loaded.has(Map.GEOGRAPHY_KEY) and loaded["kingdoms"].has("-3:0")
		and loaded["tiles"].get("0:1", {}).get("city") == "0:0", "Historique · la reprise garde la carte historique")
	_expect(reloaded.worker_assignments().get("0:1") == 1_000 and is_equal_approx(reloaded.resources["vivres"], world.resources["vivres"]),
		"Historique · l’exploitation et les stocks sont intacts")
	for slot in ["a.json", "b.json"]:
		DirAccess.remove_absolute(folder.path_join(slot))
	DirAccess.remove_absolute(folder)


func _check_workers() -> void:
	var world := CityFixture.established(START)
	Strategy.ensure(world)
	var farm := "0:1"
	var atlas := Territory.map_state(world)
	var view := Territory.deposit(world, farm)
	_expect(view["slots"] == 3_000 and view["workers"] == 0 and view["production"] == 0.0,
		"La ferme augmente les postes et reste inactive sans habitants")
	_expect(Territory.deposit(world, "1:0")["slots"] == 0 and not world.assign_workers("1:0", 1_000),
		"Une case neutre a un gisement visible et aucun poste accessible")
	_expect(world.production_rates()["vivres"] == 22_000.0, "La serre ajoute 18 000 repas aux 4 000 des champs")
	_expect(world.release_workers("serre", 1_000) and world.assign_workers(farm, 1_000),
		"Un serriste peut être envoyé à la ferme")
	_expect(world.production_rates()["vivres"] == 13_000.0 and Territory.yield_rates(world)["vivres"] == 10_000.0,
		"Le départ réduit la production en ville et augmente celle du gisement")
	_expect(world.assign_workers(farm, 2_000) and Territory.deposit(world, farm)["production"] == 30_000.0,
		"Trois hommes produisent trois fois la richesse de la case")
	_expect(not world.assign_workers(farm, 1_000), "On ne dépasse pas les trois postes de la ferme")
	var stock: float = world.resources["vivres"]
	Actions.advance(world, START + HOUR)
	_expect(is_equal_approx(world.resources["vivres"], stock + 13_000.0 + 30_000.0 - 12_000.0),
		"Les vivres du gisement alimentent une fois le stock de la cité")
	_expect(Territory.exploited_deposits(world, "0:0").keys() == [farm], "La cité expose les gisements occupés")
	var available := world.free_workers()
	atlas["tiles"].erase(farm)
	_expect(not world.release_workers(farm, 1_000), "Une case perdue a déjà libéré son effectif")
	_expect(world.free_workers() == available + 3_000 and not world.worker_assignments().has(farm),
		"La perte de la case libère les trois hommes")
	_expect(not world.assign_workers(farm, 1_000) and Territory.exploited_deposits(world, "0:0").is_empty(),
		"La case perdue ne peut plus être exploitée")
	var crowded := CityFixture.established(START)
	Territory.map_state(crowded)
	crowded.population = 7_000
	_expect(not crowded.assign_workers(farm, 2_000) and crowded.assign_workers(farm, 1_000),
		"Le nombre d’habitants libres limite l’affectation même si la ferme a des postes")


func _check_damaged_assignment() -> void:
	var world := CityFixture.established(START)
	var farm := "0:1"
	var atlas := Territory.map_state(world)
	_expect(Territory.perform(world, ["workers", farm, "1000"])["ok"], "M03 · la ferme accueille un habitant avant le raid")
	atlas["tiles"][farm]["damaged"] = true
	var available := world.free_workers()
	var result := Territory.perform(world, ["workers", farm, "1000"])
	var message := "Cette exploitation est endommagée. Réparez-la avant d'y affecter un habitant."
	_expect(not result["ok"] and result["message"] == message and world.free_workers() == available,
		"M03 · le site endommagé refuse une nouvelle affectation avec le motif de réparation")
	var city_result := Actions.perform(world, "assign_worker", [farm])
	_expect(not city_result["ok"] and city_result.get("message") == message,
		"M03 · l’ordre d’affectation de la cité applique le même refus au gisement")
	_expect(Territory.deposit(world, farm)["workers"] == 1_000 and Territory.deposit(world, farm)["production"] == 0.0,
		"M03 · l’effectif précédent reste visible pendant l’arrêt de la production")
	_expect(Territory.perform(world, ["workers", farm, "-1000"])["ok"] and world.free_workers() == available + 1_000,
		"M03 · retirer l’habitant du site endommagé reste possible")
	_expect(Territory.perform(world, ["repair", farm])["ok"], "M03 · la réparation de la ferme démarre")
	Territory.advance(world, START + 120)
	_expect(Territory.perform(world, ["workers", farm, "1000"])["ok"] and Territory.deposit(world, farm)["production"] == 10_000.0,
		"M03 · la ferme réparée accepte de nouveau un habitant et produit")


func _check_offline() -> void:
	var large := CityFixture.established(START)
	Strategy.ensure(large)
	var atlas := Territory.map_state(large)
	for id in ["2:0", "14:-14", "-5:-10"]:
		atlas["tiles"][id] = {"city": "0:0", "building": "", "level": 0}
	_expect(large.assign_workers("2:0", 2_000) and large.assign_workers("14:-14", 1_000)
		and large.assign_workers("-5:-10", 1_000), "La cité ouvre une forêt, une mine de fer et un gisement d’essence")
	_expect(large.assign_workers("0:1", 2_000), "La cité envoie aussi des ouvriers aux vivres")
	_expect(Territory.perform(large, ["build", "2:0", "scierie"])["ok"], "Une scierie démarre avant l’absence")
	_expect(large.start_research("sylviculture")["ok"], "La recherche économique démarre avant l’absence")
	var small := CityFixture.established(START)
	_expect(small.restore(large.snapshot()), "Les effectifs de la carte se rechargent")
	var until := START + 3 * 24 * HOUR
	Actions.advance(large, until)
	for offset in range(317, until - START, 317):
		Actions.advance(small, START + offset)
	Actions.advance(small, until)
	for resource in large.resources:
		_expect(is_equal_approx(float(large.resources[resource]), float(small.resources[resource])),
			"Trois jours groupés donnent le même stock que des visites courtes · " + resource)
	_expect(large.population == small.population and large.worker_assignments() == small.worker_assignments(),
		"Le rattrapage démographique conserve les mêmes affectations")
	var capital := Territory.city(large, "0:0")
	_expect(capital["population"] == large.population and is_equal_approx(capital["food"], large.resources["vivres"]),
		"La capitale de la carte partage la population et les vivres de la cité")
	_expect(large.resources["fer"] > 0.0 and large.resources["givre_de_scories"] > 0.0,
		"Le fer et les essences entrent réellement dans les stocks")

	var boosted := CityFixture.established(START)
	Strategy.ensure(boosted)
	Territory.map_state(boosted)["tiles"]["1:0"] = {"city": "0:0", "building": "", "level": 0}
	_expect(boosted.assign_workers("1:0", 1_000) and boosted.start_research("sylviculture")["ok"],
		"Un bûcheron est en poste avant la recherche")
	Actions.advance(boosted, START + 180)
	_expect(is_equal_approx(Territory.deposit(boosted, "1:0")["production"], 14.3),
		"La sylviculture bonifie le gisement après son achèvement")
	_expect(is_equal_approx(boosted.resources["bois"], 83.0 + (78.0 + 13.0) * 2.1 / 40.0),
		"Le rendement bonifié est limité à la seconde moitié des 180 secondes")


func _check_legacy_save() -> void:
	var world := CityFixture.established(START)
	Strategy.ensure(world)
	var atlas := Territory.map_state(world)
	atlas["seats"]["1"].erase("deposit_staffing")
	atlas["cities"]["0:0"]["population"] = 24_000
	atlas["tiles"]["1:0"] = {"city": "0:0", "building": "scierie", "level": 1}
	atlas["tiles"]["-1:0"] = {"city": "0:0", "building": "carriere", "level": 1}
	var saved := CityFixture.legacy_snapshot(world)
	saved["resources"].erase("fer")
	var folder := "res://deposit-legacy-%s.tmp" % Time.get_ticks_usec()
	_expect(DirAccess.make_dir_absolute(folder) == OK, "Le dossier de sauvegarde historique est créé")
	var file := FileAccess.open(folder.path_join("a.json"), FileAccess.WRITE)
	if file == null:
		_expect(false, "La sauvegarde historique peut être écrite")
		DirAccess.remove_absolute(folder)
		return
	file.store_string(JSON.stringify({"version": 1, "revision": 1, "world": saved}))
	file.close()
	var store := Store.new(folder)
	var restored: World = store.load_world(START + HOUR)
	var workers := restored.worker_assignments()
	_expect(workers.get("1:0") == 3_000 and workers.get("-1:0") == 3_000 and workers.get("futaie") == 2_000,
		"Les places libres rétablissent l’essentiel du rendement historique sans retirer de citadins")
	_expect(restored.resources["fer"] == 0.0, "La sauvegarde sans fer charge un stock nul")
	Actions.advance(restored, START + HOUR)
	_expect(is_equal_approx(restored.resources["bois"], 222.0) and is_equal_approx(restored.resources["pierre"], 30.0),
		"Le premier rattrapage crédite les cases de l’ancienne sauvegarde")
	_expect(restored.release_workers("1:0", 3_000) and store.save(restored), "Le retrait de la scierie est sauvegardé")
	var reopened: World = Store.new(folder).load_world(restored.now)
	_expect(not reopened.worker_assignments().has("1:0"), "La migration ne réaffecte pas après un retrait volontaire")
	for slot in ["a.json", "b.json"]:
		DirAccess.remove_absolute(folder.path_join(slot))
	DirAccess.remove_absolute(folder)


func _check_legacy_frost_sites() -> void:
	var atlas := Territory.new_map(START, true)
	var sites := {1: "0:-6", 2: "2:8"}
	var worlds := {}
	for seat: int in sites:
		var city := CityFixture.established(START)
		var id: String = sites[seat]
		atlas["tiles"][id] = Territory._plot(atlas["seats"][str(seat)]["capital"])
		city.bind_deposit_map(atlas, str(seat))
		_expect(city.assign_workers(id, 1_000), "P2-06 · Un habitant exploite " + id)
		worlds[str(seat)] = CityFixture.legacy_snapshot(city)
	for version in [4, 5]:
		var requests := {"1": {}, "2": {}}
		var data := {"version": version, "map": CityFixture.legacy_atlas(atlas), "worlds": worlds, "exchange": {"caravans": []}}
		if version == 4:
			data["exchange"]["requests"] = requests
		else:
			data["requests"] = requests
		var host := Session.new()
		var restored := host._restore_save(JSON.parse_string(JSON.stringify(data)), "res://.godot", START)
		_expect(restored, "P2-06 · La vallée v%d reprend les postes sauvegardés" % version)
		if restored:
			host._advance_cities(START + HOUR)
			for seat: int in sites:
				var city: World = host._worlds[seat]
				var id: String = sites[seat]
				var view := Territory.seat_view(host.territory_map, str(seat), false)
				var deposit := Territory.deposit(city, id, view)
				var resource := "pierre" if seat == 1 else "herbes"
				var rate := 6.0 if seat == 1 else 5.0
				_expect(deposit.get("workers") == 1_000 and deposit.get("resource") == resource and deposit.get("production") == rate
					and city.resources["givre_de_scories"] == 0.0,
					"P2-06 · La case %s garde son gisement et son débit en v%d" % [id, version])
		host.free()


func _check_valley() -> void:
	var folder := "res://deposit-valley-%s.tmp" % Time.get_ticks_usec()
	var port := 32000 + randi_range(0, 9000)
	var host := TestHost.new()
	var client := Session.new()
	root.add_child(host)
	root.add_child(client)
	var started := host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"])
	_expect(started == OK, "Le serveur de la vallée démarre")
	if started == OK:
		CityFixture.develop(host._worlds[2])
		client.join("127.0.0.1", port, 2, "forme-deux")
		await _wait(func() -> bool: return client.state == "connected")
		_expect(client.state == "connected", "Le client du siège 2 reçoit la carte")
		if client.state == "connected":
			await _valley_order(client, ["workers", "0:1", "1000"], false)
			await _valley_order(client, ["workers", "2:3", "9000"], false)
			await _valley_order(client, ["workers", "2:3", "2000"], true)
			_expect(client.snapshot["worker_assignments"].get("2:3") == 2_000
				and not client.snapshot["worker_assignments"].has("0:1"), "Seule la ferme du siège 2 reçoit des habitants")
			var restored := World.new(START)
			_expect(restored.restore(client.snapshot), "Le client recharge les affectations du serveur sans carte parallèle")
			var staged := folder.path_join(Session.SAVE_FILE + ".next")
			_expect(DirAccess.make_dir_absolute(staged) == OK, "Le test rend l’écriture serveur temporairement impossible")
			await _valley_order(client, ["workers", "2:3", "-1000"], false)
			_expect(client.snapshot["worker_assignments"].get("2:3") == 2_000, "Un échec d’écriture conserve l’effectif précédent")
			DirAccess.remove_absolute(staged)
			await _valley_order(client, ["workers", "2:3", "-1000"], true)
			_expect(client.snapshot["worker_assignments"].get("2:3") == 1_000, "L’ordre permet aussi le rappel des habitants")
			var stock: float = client.snapshot["resources"]["vivres"]
			host.clock += HOUR
			client.refresh()
			await _wait(func() -> bool: return client.snapshot["now"] == host.clock)
			_expect(is_equal_approx(client.snapshot["resources"]["vivres"], stock + 22_000.0),
				"Le serveur crédite les vivres du gisement à la bonne cité")
			var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(Session.SAVE_FILE)))
			_expect(saved["worlds"]["2"]["worker_assignments"].get("2:3") == 1_000,
				"L’effectif figure dans la sauvegarde du serveur")
	client.free()
	host.free()
	DirAccess.remove_absolute(folder.path_join(Session.SAVE_FILE))
	DirAccess.remove_absolute(folder)


func _valley_order(client: Session, args: Array, accepted: bool) -> void:
	var result := {}
	var on_updated := func(update: Dictionary) -> void: result.merge(update["order"], true)
	client.updated.connect(on_updated)
	_expect(client.send_order("territoire", args), "L’ordre d’affectation est envoyé")
	await _wait(func() -> bool: return not result.is_empty())
	client.updated.disconnect(on_updated)
	_expect(result.get("ok") == accepted, "Le serveur valide l’affectation pour le bon siège")


func _wait(done: Callable) -> void:
	var deadline := Time.get_ticks_msec() + 20000  # Large : la vérification tourne parfois sur une machine chargée.
	while not done.call() and Time.get_ticks_msec() < deadline:
		await process_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)
