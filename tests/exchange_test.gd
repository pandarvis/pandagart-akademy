extends "res://tests/support/muted_scene_tree.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const World = preload("res://scripts/world.gd")
const Session = preload("res://scripts/valley_session.gd")
const Territory = preload("res://scripts/territory.gd")
const AbsenceReport = preload("res://scripts/absence_report.gd")
const AbsenceTracker = preload("res://scripts/absence_tracker.gd")
const CODES := ["forme-une", "forme-deux"]
const START := 1_800_000_000

class TestHost extends Session:
	var clock := 0

	func _timestamp() -> int:
		return clock

var failures := 0
var folder := "res://.godot/exchange-test-%s" % Time.get_ticks_usec()
var port := 32000 + randi_range(0, 9000)
var host: TestHost
var first: Session
var second: Session


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if _seed_valley() and _start_host(START):
		first = _client(1)
		second = _client(2)
		if _expect(await _wait(func() -> bool: return first.state == "connected" and second.state == "connected"),
				"Les deux sièges se connectent à la vallée"):
			await _check_exchange()
	_finish()


func _check_exchange() -> void:
	await _check_refusals()
	var args := ["2:2", {"fer": 18}, "premier-trajet"]
	var accepted := await _order(first, "caravane", args)
	if not _expect(accepted.get("ok") == true, "La caravane vers la capitale alliée est acceptée"):
		return
	var due := START + 68 + 4 * 9
	_expect(accepted.get("due_at") == due and accepted.get("request_id") == "premier-trajet",
		"La réponse identifie la demande et donne l’échéance à quatre cases")
	_expect(first.snapshot["resources"]["fer"] == 32, "Le fer est débité dès le départ")
	var expected := [{"request_id": "premier-trajet", "from_seat": 1, "to_seat": 2,
		"origin": "0:0", "destination": "2:2", "cargo": {"fer": 18}, "started_at": START, "due_at": due}]
	_expect(first.snapshot.get("caravans") == expected, "Le départ et le chargement sont visibles chez l’expéditeur")
	await _refresh(second)
	_expect(second.snapshot.get("caravans") == expected and second.snapshot["resources"]["fer"] == 0,
		"Le destinataire voit la caravane sans recevoir le fer avant l’arrivée")
	_expect(await _order(first, "caravane", args) == accepted, "La demande répétée renvoie la réponse initiale")
	_expect(first.snapshot["resources"]["fer"] == 32 and first.snapshot.get("caravans") == expected,
		"Une seule caravane et un seul débit pour le même identifiant")

	first.free()
	second.free()
	host.free()
	if not _save_as_version_4():
		return
	if not _start_host(due - 1):
		return
	first = _client(1)
	if not _expect(await _wait(func() -> bool: return first.state == "connected"), "L’expéditeur se reconnecte"):
		return
	_expect(first.snapshot.get("caravans") == expected, "La caravane est encore en route après redémarrage")
	_expect(await _order(first, "caravane", args) == accepted and first.snapshot["resources"]["fer"] == 32,
		"La réponse et le débit unique survivent au redémarrage")
	host.clock = due
	_expect(await _wait(func() -> bool: return _saved_iron("2") == 18),
		"Le serveur enregistre la livraison à l’échéance alors que le destinataire est hors ligne")
	await _refresh(first)
	second = _client(2)
	if not _expect(await _wait(func() -> bool: return second.state == "connected"), "Le destinataire se reconnecte"):
		return
	_expect(second.snapshot["resources"]["fer"] == 18, "Le destinataire retrouve la livraison à sa reconnexion")
	for client in [first, second]:
		_expect(client.snapshot.get("caravans") == [] and _arrival_count(client, due) == 1,
			"La livraison quitte la liste des trajets et figure une fois dans chaque chronique")
	# Ysée (hero_events.gd) : la caravane arrivée compte pour son expéditeur seulement.
	_expect(int(first.snapshot["strategy"].get("hero_events", {}).get("caravans", 0)) == 1
		and int(second.snapshot["strategy"].get("hero_events", {}).get("caravans", 0)) == 0,
		"La caravane arrivée compte pour les caravanes sans perte de l’expéditeur, pas du destinataire")
	_expect(await _order(first, "caravane", ["2:2", {"fer": 5}, "premier-trajet"]) == accepted,
		"L’identifiant déjà traité renvoie la réponse initiale même si le contenu change")
	await _refresh(second)
	_expect(first.snapshot["resources"]["fer"] == 32 and second.snapshot["resources"]["fer"] == 18,
		"Répéter l’ordre après livraison préserve les deux stocks")
	await _check_bourg()
	await _check_bourg_overflow()
	await _check_bourg_balance()
	await _check_capital_overflow()


func _check_refusals() -> void:
	var stock: Dictionary = first.snapshot["resources"].duplicate()
	var invalid := [
		["2:2", {"fer": 51}, "stock"],
		["2:2", {"fer": 1.5}, "fraction"],
		["2:2", {"fer": 0}, "zero"],
		["2:2", {"fer": -3}, "negatif"],
		["2:2", {"fer": "3"}, "texte"],
		["2:2", {}, "vide"],
		["2:2", {"argent": 1}, "ressource"],
		["2:2", {"bois": 100, "fer": 1}, "plafond"],
		["0:0", {"fer": 4}, "propre-capitale"],
		["2:-2", {"fer": 4}, "royaume"],
		["2:1", {"fer": 4}, "bourg-fer"],
	]
	for args: Array in invalid:
		var result := await _order(first, "caravane", args)
		_expect(result.get("ok") == false and result.get("message", "") != "", "Refus motivé · %s" % args[2])
		_expect(first.snapshot["resources"] == stock and first.snapshot.get("caravans") == [],
			"Le refus ne débite rien et ne crée aucun trajet · %s" % args[2])
	var refused := await _order(first, "caravane", invalid[0])
	_expect(await _order(first, "caravane", ["2:2", {"fer": 1}, "stock"]) == refused,
		"Le siège retrouve aussi le résultat d’une demande refusée")
	var staged := folder.path_join(Session.SAVE_FILE + ".next")
	_expect(DirAccess.make_dir_absolute(staged) == OK, "Le test bloque temporairement l’écriture de la réservation")
	var failed_write := await _order(first, "caravane", ["2:2", {"fer": 18}, "premier-trajet"])
	DirAccess.remove_absolute(staged)
	_expect(failed_write.get("ok") == false and first.snapshot["resources"] == stock and first.snapshot.get("caravans") == [],
		"Un échec d’écriture annule la réservation et permet de réessayer avec le même identifiant")


func _check_bourg() -> void:
	var checkpoint := AbsenceTracker.snapshot(host._worlds[2], host.territory_map, "2", [], {}, true)
	var due := host.clock + 68 + 3 * 9
	var accepted := await _order(first, "caravane", ["2:1", {"vivres": 12_000}, "vivres"])
	if not _expect(accepted.get("ok") == true and accepted.get("due_at") == due,
			"Le bourg allié peut recevoir des vivres et détermine la durée du trajet"):
		return
	var reverse := await _order(second, "caravane", ["0:0", {"fer": 3}, "vivres"])
	_expect(reverse.get("ok") == true and second.snapshot.get("caravans", []).size() == 2,
		"Les identifiants sont propres au siège et les deux sens sont visibles")
	host.clock = due - 1
	await _refresh(second)
	var before := float(second.territory_map["cities"]["2:1"]["food"])
	var capital := float(second.snapshot["resources"]["vivres"])
	var staged := folder.path_join(Session.SAVE_FILE + ".next")
	_expect(DirAccess.make_dir_absolute(staged) == OK, "Le test bloque temporairement l’écriture de l’arrivée")
	host.clock = due
	await _refresh(second)
	_expect(second.territory_map["cities"]["2:1"]["food"] == before and _arrival_count(second, due) == 0
		and second.snapshot.get("caravans", []).size() == 2, "Une écriture impossible laisse le bourg et le trajet intacts")
	DirAccess.remove_absolute(staged)
	await _refresh(second)
	var after := float(second.territory_map["cities"]["2:1"]["food"])
	_expect(absf(after - before - 12_000.0) < 20.0 and _arrival_count(second, due) == 1,
		"Les vivres de la caravane sont ajoutés une fois au stock local du bourg")
	_expect(absf(float(second.snapshot["resources"]["vivres"]) - capital) < 20.0,
		"Le grenier de la capitale alliée suit son évolution ordinaire")
	var event: Dictionary = second.snapshot["chronicle"][0]
	var delivery: Dictionary = event.get("delivery", {})
	_expect(delivery.get("origin") == "0:0" and delivery.get("destination") == "2:1"
		and delivery.get("delivered") == {"vivres": 12_000.0} and delivery.get("returned") == {}
		and event["detail"] == "Pandagart a livré 12 000 repas au Bourg Lunaire. Livraison sous le seuil de 20 000 repas.",
		"C08 · la livraison identifie les deux cités et les quantités réellement livrées ou rendues")
	var returned_to_game := AbsenceTracker.snapshot(host._worlds[2], second.territory_map, "2", [], {}, true)
	var report := AbsenceReport.build(checkpoint, returned_to_game, 8 * 3600)
	var rows: Array = []
	for section: Dictionary in report.get("sections", []):
		if section["id"] == "caravanes":
			rows = section["rows"]
	_expect(rows.any(func(row: Dictionary) -> bool:
		return (row["detail"] == event["detail"] and row["action"].get("route") == "bourg"
			and row["action"].get("target") == "2:1")), "C08 · le bilan d’absence ouvre le bourg ravitaillé")
	await _refresh(second)
	_expect(second.territory_map["cities"]["2:1"]["food"] == after, "Une actualisation ne redélivre pas les vivres")


func _check_bourg_overflow() -> void:
	var bourg: Dictionary = host.territory_map["cities"]["2:1"]
	bourg["population"] = 0
	bourg["food"] = 179_000.0
	await _refresh(first)
	var before := float(first.snapshot["resources"]["vivres"])
	var accepted := await _order(first, "caravane", ["2:1", {"vivres": 30_000}, "surplus"])
	if not _expect(accepted.get("ok") == true and is_equal_approx(first.snapshot["resources"]["vivres"], before - 30_000.0),
			"I03 · la capitale débite trente vivres pour la livraison au bourg allié"):
		return
	var due: int = accepted["due_at"]
	host.clock = due
	await _refresh(second)
	await _refresh(first)
	_expect(second.territory_map["cities"]["2:1"]["food"] == 180_000.0
		and is_equal_approx(first.snapshot["resources"]["vivres"], before - 1_000.0 + 10_000.0 * 95.0 / 3600.0),
		"I03 · le grenier allié est plafonné dès l’arrivée et le surplus revient à l’expéditeur")
	for client in [first, second]:
		_expect(client.snapshot["chronicle"].any(func(event: Dictionary) -> bool:
			return (event["at"] == due and "Pandagart a livré 1 000 repas au Bourg Lunaire." in event["detail"]
				and event.get("delivery", {}).get("returned") == {"vivres": 29_000.0})),
			"I03 · les deux chroniques indiquent les vivres livrés et rendus")


func _check_bourg_balance() -> void:
	var bourg: Dictionary = host.territory_map["cities"]["2:1"]
	bourg.merge({"population": 12_000, "food": 12_000.0, "specialty": "recherche"}, true)
	host.territory_map["tiles"]["1:1"] = {"city": "2:1", "building": "ferme", "level": 1}
	var owner: World = host._worlds[2]
	_expect(owner.assign_workers("1:1", 2_000), "C04 · deux travailleurs de la propriétaire à la ferme")
	var data := Territory.seat_view(host.territory_map, "2")
	_expect(is_equal_approx(Territory.food(owner, "2:1", data)["balance"], 16_160.0)
		and is_equal_approx(Territory.food(host._worlds[1], "2:1", data)["balance"], -7_840.0),
		"C04 · calculer avec les travailleurs de l’expéditrice inverse le solde horaire")
	for client in [first, second]:
		await _refresh(client)
		var estimate: Dictionary = client.territory_map.get("bourg_food", {}).get("2:1", {})
		_expect(estimate.get("stock") == 12_000.0 and is_equal_approx(estimate.get("balance", 0.0), 16_160.0)
			and estimate.get("at") == host.clock, "C04 · les deux sièges reçoivent le solde de la propriétaire daté")


func _check_capital_overflow() -> void:
	var sender: World = host._worlds[1]
	sender.levels["academie"] = 3
	sender.resources["fer"] = 200.0
	host._worlds[2].resources["fer"] = 60.0
	var one := await _order(first, "caravane", ["2:2", {"fer": 100}, "fer-un"])
	var two := await _order(first, "caravane", ["2:2", {"fer": 100}, "fer-deux"])
	if not _expect(one.get("ok", false) and two.get("ok", false) and one.get("due_at") == two.get("due_at"),
			"C03 · deux caravanes de fer arrivent à la même seconde"):
		return
	sender.resources["fer"] = float(sender.storage_capacity("fer"))
	var capacity := float(sender.storage_capacity("fer"))
	var due: int = one["due_at"]
	host.clock = due
	await _refresh(second)
	await _refresh(first)
	_expect(second.snapshot["resources"]["fer"] == 100.0 and first.snapshot["resources"]["fer"] == capacity,
		"C03 · les deux arrivées respectent la place chez l’alliée et le retour attend quand l’expéditrice a rempli son stock")
	for client in [first, second]:
		var detail := ("40 unités de fer livrées à Lunargent. Son entrepôt est plein. Les 60 autres vous reviennent."
			if client == first else "40 unités de fer livrées à Lunargent. Votre entrepôt est plein. Les 60 autres reviennent à Pandagart.")
		_expect(_arrival_count(client, due) == 2 and client.snapshot["chronicle"].any(func(event: Dictionary) -> bool:
			return event["at"] == due and event["detail"] == detail),
			"C03 · chaque chronique indique le reçu partiel et le surplus")
	first.free()
	second.free()
	host.free()
	if not _start_host(due):
		return
	first = _client(1)
	if not _expect(await _wait(func() -> bool: return first.state == "connected"), "C03 · reconnexion après le retour bloqué"):
		return
	sender = host._worlds[1]
	sender.resources["fer"] -= 70.0
	await _refresh(first)
	_expect(first.snapshot["resources"]["fer"] == capacity, "C03 · le retour utilise la place libérée après rechargement")
	sender.resources["fer"] = 0.0
	await _refresh(first)
	_expect(first.snapshot["resources"]["fer"] == 90.0 and first.snapshot["caravans"].is_empty()
		and _arrival_count(first, due) == 2, "C03 · les 160 unités reviennent une fois, même en plusieurs crédits")


func _seed_valley() -> bool:
	if not _expect(DirAccess.make_dir_recursive_absolute(folder) == OK, "Le dossier de test est créé"):
		return false
	var sender := CityFixture.established(START)
	sender.resources["fer"] = 50.0
	sender.resources["vivres"] = 60_000.0
	var atlas := Territory.new_map(START, true)
	atlas["cities"]["2:1"] = {"seat": "2", "name": "Bourg Lunaire", "population": 12_000, "food": 150_000.0, "specialty": "equilibre"}
	atlas["tiles"]["2:1"] = {"city": "2:1", "building": "prevot", "level": 1}
	var file := FileAccess.open(folder.path_join(Session.SAVE_FILE), FileAccess.WRITE)
	if not _expect(file != null, "Une sauvegarde version 2 sans échanges est créée"):
		return false
	file.store_string(JSON.stringify({"version": 2, "map": CityFixture.legacy_atlas(atlas),
		"worlds": {"1": CityFixture.legacy_snapshot(sender), "2": CityFixture.legacy_snapshot(CityFixture.established(START))}}))
	file.close()
	return true


func _start_host(at: int) -> bool:
	host = TestHost.new()
	host.clock = at
	root.add_child(host)
	return _expect(host.serve("127.0.0.1", port, folder, PackedStringArray(CODES)) == OK, "Le serveur ENet ouvre la sauvegarde")


func _client(seat: int) -> Session:
	var client := Session.new()
	root.add_child(client)
	client.join("127.0.0.1", port, seat, CODES[seat - 1])
	return client


func _order(client: Session, family: String, args: Array) -> Dictionary:
	var response := {}
	var collect := func(update: Dictionary) -> void: response.merge(update["order"], true)
	client.updated.connect(collect)
	if _expect(client.send_order(family, args), "L’ordre part sur le réseau"):
		_expect(await _wait(func() -> bool: return not response.is_empty()), "Le serveur répond à l’ordre")
	client.updated.disconnect(collect)
	return response


func _refresh(client: Session) -> void:
	var replies := []
	var collect := func(update: Dictionary) -> void: replies.append(update)
	client.updated.connect(collect)
	client.refresh()
	_expect(await _wait(func() -> bool: return not replies.is_empty()), "Le client reçoit une actualisation")
	client.updated.disconnect(collect)


func _saved_iron(seat: String) -> float:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(Session.SAVE_FILE)))
	return float(data["worlds"][seat]["resources"]["fer"]) if data is Dictionary else -1.0


func _save_as_version_4() -> bool:
	var path := folder.path_join(Session.SAVE_FILE)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not _expect(data is Dictionary and data.has("requests"), "La sauvegarde contient les reçus"):
		return false
	data["version"] = 4
	data["map"] = CityFixture.legacy_atlas(data["map"])
	for seat: String in data["worlds"]:
		data["worlds"][seat] = CityFixture.legacy_world(data["worlds"][seat])
	for trip: Dictionary in data["exchange"]["caravans"]:
		if trip["cargo"].has("vivres"):
			trip["cargo"]["vivres"] /= 1_000.0
	data["exchange"]["requests"] = data["requests"]
	data.erase("requests")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not _expect(file != null, "La sauvegarde au format 4 peut être écrite"):
		return false
	file.store_string(JSON.stringify(data))
	file.close()
	return true


func _arrival_count(client: Session, due: int) -> int:
	return client.snapshot["chronicle"].filter(func(event: Dictionary) -> bool:
		return event["category"] == "commerce" and event["at"] == due).size()


func _wait(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 20000  # Large : la vérification tourne parfois sur une machine chargée.
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return condition.call()


func _expect(condition: bool, label: String) -> bool:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", label)
	return condition


func _finish() -> void:
	for node in [first, second, host]:
		if is_instance_valid(node):
			node.free()
	DirAccess.remove_absolute(folder.path_join(Session.SAVE_FILE + ".next"))
	DirAccess.remove_absolute(folder.path_join(Session.SAVE_FILE))
	DirAccess.remove_absolute(folder)
	if failures == 0:
		print("OK — caravanes entre alliés, idempotence, reprise, livraison hors ligne et ravitaillement")
	quit(failures)
