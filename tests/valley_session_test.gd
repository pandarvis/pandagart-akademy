extends SceneTree

const Frontier = preload("res://scripts/frontier.gd")
const World = preload("res://scripts/world.gd")
const Session = preload("res://scripts/valley_session.gd")

class TestHost extends Session:
	var clock := 1_800_000_000

	func _timestamp() -> int:
		return clock

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_harvest()
	await _check_hex_map()
	var folder := "user://valley-test-%s" % Time.get_ticks_usec()
	var port := 32000 + randi_range(0, 9000)
	var host: Node = Session.new()
	host.name = "Host"
	root.add_child(host)
	_expect(host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"]) == OK, "Le serveur démarre")
	var first: Node = Session.new()
	var second: Node = Session.new()
	root.add_child(first)
	root.add_child(second)
	first.join("127.0.0.1", port, 1, "forme-une")
	second.join("127.0.0.1", port, 2, "forme-deux")
	await _wait(func() -> bool: return first.state == "connected" and second.state == "connected")
	_expect(first.state == "connected" and second.state == "connected", "Deux clients rejoignent la même vallée")
	if first.state != "connected" or second.state != "connected":
		quit(failures)
		return
	first.send_order("upgrade", ["academie"])
	second.send_order("upgrade", ["futaie"])
	await _wait(func() -> bool:
		return first.snapshot["jobs"].has("construction") and second.snapshot["jobs"].has("construction"))
	_expect(first.snapshot["jobs"].get("construction", {}).get("id") == "academie", "La première cité lance son chantier")
	_expect(second.snapshot["jobs"].get("construction", {}).get("id") == "futaie", "La seconde cité gère son propre chantier")
	first.refresh()
	second.refresh()
	await _wait(func() -> bool: return first.neighbor.get("online", false) and second.neighbor.get("online", false))
	_expect(first.neighbor.get("online") and second.neighbor.get("online"), "Chaque client voit l’autre en ligne")
	if not first.get("frontier") is Dictionary:
		_expect(false, "La carte du monde est partagée entre les deux clients")
		quit(failures)
		return
	first.send_order("claim", ["futaies_basses"])
	await _wait(func() -> bool: return not first.busy)
	second.refresh()
	await _wait(func() -> bool: return second.frontier.get("claims", {}).has("futaies_basses"))
	_expect(second.frontier.get("claims", {}).get("futaies_basses", {}).get("owner") == "1", "La revendication apparaît chez l’allié")
	second.send_order("claim", ["futaies_basses"])
	await _wait(func() -> bool: return not second.busy)
	_expect(second.frontier.get("claims", {}).get("futaies_basses", {}).get("owner") == "1", "Un allié ne peut pas prendre le territoire du premier joueur")
	var rejected: Node = Session.new()
	root.add_child(rejected)
	rejected.join("127.0.0.1", port, 1, "code-errone")
	await _wait(func() -> bool: return rejected.state == "failed")
	_expect(rejected.state == "failed" and rejected.snapshot.is_empty(), "Le mauvais code ne donne aucun accès à une cité")
	rejected.free()
	first.free()
	second.free()
	host.free()
	var reopened: Node = Session.new()
	root.add_child(reopened)
	_expect(reopened.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"]) == OK, "Le serveur peut redémarrer")
	first = Session.new()
	root.add_child(first)
	first.join("127.0.0.1", port, 1, "forme-une")
	await _wait(func() -> bool: return first.state == "connected")
	_expect(first.snapshot.get("jobs", {}).get("construction", {}).get("id") == "academie", "Le chantier est retrouvé sur le serveur après relance")
	_expect(first.frontier.get("claims", {}).get("futaies_basses", {}).get("owner") == "1", "Le territoire reste contrôlé après redémarrage")
	first.free()
	reopened.free()
	_remove_save(folder)
	if failures == 0:
		print("OK — deux clients, deux cités, contrôle des accès et reprise côté serveur")
	quit(failures)


func _check_hex_map() -> void:
	var folder := "user://valley-hex-test-%s" % Time.get_ticks_usec()
	var port := 32000 + randi_range(0, 9000)
	var host := TestHost.new()
	var first := Session.new()
	var second := Session.new()
	root.add_child(host)
	root.add_child(first)
	root.add_child(second)
	_expect(host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"]) == OK, "Le serveur de la carte hexagonale démarre")
	first.join("127.0.0.1", port, 1, "forme-une")
	second.join("127.0.0.1", port, 2, "forme-deux")
	await _wait(func() -> bool: return first.state == "connected" and second.state == "connected")
	if first.state != "connected" or second.state != "connected":
		_expect(false, "Les deux clients reçoivent la carte hexagonale du serveur")
		first.free()
		second.free()
		host.free()
		_remove_save(folder)
		return
	var atlas := first.territory_map
	_expect(atlas == second.territory_map, "Les deux sièges reçoivent la même carte")
	_expect(atlas["kingdoms"].get("2:-2", {}).get("id") == "cendres", "Cendrecime figure sur la carte commune")
	await _hex_order(first, ["claim", "-1:0", "2:2"], false)
	await _hex_order(first, ["claim", "1:0", "0:0"], true)
	await _hex_order(second, ["claim", "2:1", "2:2"], true)
	host.clock += 60
	second.refresh()
	await _wait(func() -> bool: return second.snapshot["now"] == host.clock)
	atlas = second.territory_map
	_expect(atlas["tiles"].get("1:0", {}).get("city") == "0:0", "Le second siège voit la case rattachée par le premier")
	_expect(atlas["tiles"].get("2:1", {}).get("city") == "2:2", "Le second siège rattache une case sur la même carte")
	var completions := []
	var on_updated := func(update: Dictionary) -> void: completions.append_array(update["report"]["finished"])
	first.updated.connect(on_updated)
	first.refresh()
	await _wait(func() -> bool: return first.snapshot["now"] == host.clock)
	first.updated.disconnect(on_updated)
	_expect(completions.any(func(event: Dictionary) -> bool: return event["title"] == "Rattachement · Bois des Lanternes"),
		"Le premier siège reçoit son achèvement même si le second a actualisé la carte en premier")
	var first_stock: Dictionary = first.snapshot["resources"].duplicate()
	var second_stock: Dictionary = second.snapshot["resources"].duplicate()
	await _hex_order(first, ["build", "2:1", "prevot"], false)
	await _hex_order(first, ["build", "1:0", 5], false)
	await _hex_order(first, ["claim", "1:1", "0:0"], true)
	await _hex_order(second, ["claim", "1:1", "2:2"], false)
	_expect(first.snapshot["resources"] == first_stock, "Un ordre refusé préserve le stock du demandeur")
	var staged := folder.path_join(Session.SAVE_FILE + ".next")
	_expect(DirAccess.make_dir_absolute(staged) == OK, "Le test rend l’écriture temporairement impossible")
	await _hex_order(first, ["build", "1:0", "scierie"], false)
	_expect(first.snapshot["resources"] == first_stock and first.territory_map["seats"]["1"]["work"].is_empty(),
		"Un échec d’écriture annule le chantier et le débit")
	DirAccess.remove_absolute(staged)
	await _hex_order(first, ["build", "1:0", "scierie"], true)
	second.refresh()
	await _wait(func() -> bool: return second.territory_map == first.territory_map)
	_expect(second.snapshot["resources"] == second_stock, "Le chantier du premier siège ne dépense aucune ressource du second")
	_expect(is_equal_approx(first.snapshot["resources"]["bois"], first_stock["bois"] - 18), "La scierie est payée par le premier siège")
	first_stock = first.snapshot["resources"].duplicate()
	await _hex_order(second, ["build", "2:1", "prevot"], true)
	first.refresh()
	await _wait(func() -> bool: return first.territory_map == second.territory_map)
	_expect(first.snapshot["resources"] == first_stock, "Le chantier du second siège ne dépense aucune ressource du premier")
	_expect(is_equal_approx(second.snapshot["resources"]["bois"], second_stock["bois"] - 36), "Le prévôt est payé par le second siège")
	_expect(not first.snapshot["strategy"].has("territoires_hexagones"), "Les sauvegardes des cités ne contiennent pas de carte parallèle")
	atlas = first.territory_map
	_expect(atlas["seats"]["1"]["work"].has("0:0") and atlas["seats"]["2"]["work"].has("2:2"), "Les deux chantiers figurent dans le même instantané")
	first.free()
	second.free()
	var clock := host.clock
	host.free()

	host = TestHost.new()
	host.clock = clock
	first = Session.new()
	root.add_child(host)
	root.add_child(first)
	_expect(host.serve("127.0.0.1", port, folder, ["forme-une", "forme-deux"]) == OK, "Le serveur recharge la carte")
	first.join("127.0.0.1", port, 1, "forme-une")
	await _wait(func() -> bool: return first.state == "connected")
	var restored := first.territory_map
	_expect(restored.get("seats", {}).size() == 2, "Les deux sièges sont présents après relance")
	if restored.is_empty():
		first.free()
		host.free()
		_remove_save(folder)
		return
	for seat in ["1", "2"]:
		var capital: String = atlas["seats"][seat]["capital"]
		var job: Dictionary = restored["seats"][seat]["work"].get(capital, {})
		var original: Dictionary = atlas["seats"][seat]["work"][capital]
		_expect(job.get("kind") == original["kind"] and job.get("tile") == original["tile"] and job.get("end") == original["end"],
			"Le chantier du siège %s et sa date survivent à la relance" % seat)
		_expect(restored["tiles"].get(original["tile"], {}).get("city") == capital,
			"La case rattachée par le siège %s survit à la relance" % seat)
	_expect(is_equal_approx(first.snapshot["resources"]["bois"], first_stock["bois"]), "Le débit du chantier survit avec la carte")
	host.clock += 120
	first.refresh()
	await _wait(func() -> bool: return first.snapshot["now"] == host.clock)
	atlas = first.territory_map
	_expect(atlas["tiles"].get("1:1", {}).get("city") == "0:0", "Le rattachement en attente reprend pour le seul siège qui l’a lancé")
	_expect(atlas["tiles"]["1:0"]["building"] == "scierie", "Le chantier du premier siège s’achève")
	_expect(atlas["cities"].get("2:1", {}).get("seat") == "2", "Le bourg du second siège s’achève sans que ce siège soit connecté")
	await _hex_order(first, ["supply", "2:1"], false)
	first.free()
	host.free()
	_remove_save(folder)


func _hex_order(client: Session, args: Array, accepted: bool) -> void:
	var result := {}
	var on_updated := func(update: Dictionary) -> void: result.merge(update["order"], true)
	client.updated.connect(on_updated)
	_expect(client.send_order("territoire", args), "L’ordre territorial est envoyé")
	await _wait(func() -> bool: return not client.busy)
	client.updated.disconnect(on_updated)
	_expect(result.get("ok") == accepted and not result.get("message", "").is_empty(),
		"L’ordre territorial %s reçoit le résultat attendu et un motif" % [args])


func _remove_save(folder: String) -> void:
	for seat in [1, 2]:
		for slot in ["a.json", "b.json"]:
			DirAccess.remove_absolute(folder.path_join("cite-%s" % seat).path_join(slot))
		DirAccess.remove_absolute(folder.path_join("cite-%s" % seat))
	for file in [Session.SAVE_FILE, "territoires.json"]:
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


func _wait(condition: Callable) -> void:
	var until := Time.get_ticks_msec() + 6000
	while not condition.call() and Time.get_ticks_msec() < until:
		await process_frame


func _check_harvest() -> void:
	var city := World.new(1_800_000_000)
	var state := Frontier.new_state(city.now)
	var id := "futaies_basses"
	_expect(Frontier.perform(state, city, "1", "claim", id)["ok"], "Un joueur peut contrôler un site de niveau 1")
	_expect(not Frontier.perform(state, city, "1", "harvest", id)["ok"], "La première récolte attend son premier cycle")
	city.now += Frontier.PERIOD * 2
	var prior: float = city.resources["bois"]
	_expect(not Frontier.perform(state, city, "2", "harvest", id)["ok"], "L’allié ne peut pas retirer la récolte d’un autre")
	_expect(Frontier.perform(state, city, "1", "harvest", id)["ok"] and city.resources["bois"] == prior + 22,
		"Deux cycles donnent la quantité attendue")
	_expect(not Frontier.perform(state, city, "1", "harvest", id)["ok"], "La récolte n’est créditée qu’une fois")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)
