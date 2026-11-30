extends SceneTree

const Frontier = preload("res://scripts/frontier.gd")
const World = preload("res://scripts/world.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_harvest()
	if not ResourceLoader.exists("res://scripts/valley_session.gd"):
		_expect(false, "Deux clients peuvent se connecter à une vallée Godot")
		quit(failures)
		return
	var Session = load("res://scripts/valley_session.gd")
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
	for seat in [1, 2]:
		for slot in ["a.json", "b.json"]:
			DirAccess.remove_absolute(folder.path_join("cite-%s" % seat).path_join(slot))
		DirAccess.remove_absolute(folder.path_join("cite-%s" % seat))
	DirAccess.remove_absolute(folder.path_join("territoires.json"))
	DirAccess.remove_absolute(folder)
	if failures == 0:
		print("OK — deux clients, deux cités, contrôle des accès et reprise côté serveur")
	quit(failures)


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
