extends SceneTree
## Réécrit le fichier principal d’une vallée arrêtée. Le script Mac protège la sauvegarde et le service.

const Session = preload("res://scripts/valley_session.gd")
const Link = preload("res://scripts/valley_link.gd")
const World = Session.World
const Territory = Session.Territory
const Map = Session.Map
const WarMap = Session.WarMap
const Blockades = WarMap.Blockades
const Diplomacy = Session.Diplomacy
const Commerce = Session.Commerce
const Bots = Session.Bots


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] not in ["1", "2"] or args[1].get_file() != Session.SAVE_FILE:
		printerr("Usage : --script res://tools/reset_seat.gd -- <1|2> <chemin vers carte-vallee.json>")
		quit(1)
		return
	var error := reset_seat(args[0], args[1])
	if not error.is_empty():
		printerr(error)
		quit(1)
	else:
		quit(0)


static func reset_seat(seat: String, path: String) -> String:
	var source := FileAccess.get_file_as_string(path)
	var before: Variant = JSON.parse_string(source)
	if not before is Dictionary or before.get("version") != Session.SAVE_VERSION or not _valid_save(before, path):
		return "Sauvegarde principale illisible ou d’une autre version. Démarrez la vallée avec la version actuelle avant de réessayer."
	var data: Dictionary = before.duplicate(true)
	var atlas: Dictionary = data["map"]
	# Même repère de simulation que le point de sauvegarde. Le serveur rattrapera le temps écoulé.
	var at := maxi(int(data["worlds"]["1"]["now"]), int(data["worlds"]["2"]["now"]))
	var geography := Map.profile_of(atlas)
	var start := Territory.new_map(at, true, geography)
	var capital: String = atlas["seats"][seat]["capital"]
	var farm: String = Map.capitals(geography)[seat][2]
	var other := "2" if seat == "1" else "1"
	if capital != start["seats"][seat]["capital"] or Diplomacy.owner_of(atlas, farm) == other:
		return "Impossible de restituer les cases de départ sans toucher à l’autre cité."
	for claim: Dictionary in atlas["seats"][other]["claims"].values():
		if claim["tile"] == farm:
			return "L’autre cité est en train de rattacher la ferme de départ. Attendez la résolution de cet ordre."

	var plots := {}
	for id: String in atlas["tiles"]:
		if Diplomacy.owner_of(atlas, id) == seat:
			plots[id] = true
	plots[farm] = true
	var capital_name: String = atlas["cities"][capital]["name"]
	_clear_shared_state(atlas, seat, other, plots, at)
	for id: String in plots:
		atlas["tiles"].erase(id)
		atlas["cities"].erase(id)
	var bots: Dictionary = atlas.get("bot_tiles", {})
	if bots.has(farm):
		atlas["kingdoms"][bots[farm]].get("unstable", {}).erase(farm)
		bots.erase(farm)
	atlas["seats"][seat] = start["seats"][seat]
	atlas["cities"][capital] = start["cities"][capital]
	atlas["cities"][capital]["name"] = capital_name
	for id: String in [capital, farm]:
		atlas["tiles"][id] = start["tiles"][id]
	if atlas.has("war_effects") or atlas.has("wars"):
		atlas["war_effects"] = WarMap.production_effects(atlas)

	var world := World.new(at)
	var marker := Crypto.new().generate_random_bytes(16).hex_encode()
	if marker.is_empty():
		return "Impossible de créer le marqueur de remise à neuf."
	world.strategy_data[Link.CITY_RESET_KEY] = marker
	Session.Project.stage_seat_reset(atlas, data["worlds"]["1"], seat)
	data["worlds"][seat] = world.snapshot()
	data["requests"][seat] = {}
	var returns: Array = []
	for caravan: Dictionary in data["exchange"]["caravans"]:
		if int(caravan["from_seat"]) == int(other):
			# Le chargement de l’autre cité revient à son expéditeur via le circuit habituel.
			caravan["destination"] = capital
			caravan["returning"] = true
			caravan.erase("blockade_return_at")
			returns.append(caravan)
	data["exchange"]["caravans"] = returns

	var tokens := RegEx.create_from_string(r'"(?:\\.|[^"\\])*"|[{}\[\]:,]')
	var contents := _preserve_json(data, before, source, Vector2i(0, source.length()), tokens)
	if not _valid_save(JSON.parse_string(contents), path):
		return "La sauvegarde obtenue n’est pas rechargeable par la vallée. Remise à neuf annulée."
	var staged := path + ".reset-" + marker + ".tmp"
	if not Session._write_save(staged, contents):
		return "Impossible d’écrire la sauvegarde de la cité remise à neuf."
	if DirAccess.rename_absolute(staged, path) != OK:
		DirAccess.remove_absolute(staged)
		return "Impossible de remplacer la sauvegarde principale."
	print("Siège %s (%s) remis à neuf dans la sauvegarde." % [seat, capital_name])
	return ""


static func _valid_save(data: Dictionary, path: String) -> bool:
	var reader := Session.new()
	# Le chargeur convertit certains nombres et complète les caravanes. Garder les données brutes à écrire.
	var valid := reader._restore_save(data.duplicate(true), path.get_base_dir(), 0)
	reader.free()
	return valid


## JSON convertit les nombres lus en flottants. Recopier le texte des valeurs inchangées garde
## aussi les entiers, la précision et l’ordre du monde et des cases de l’autre siège.
static func _preserve_json(value: Variant, before: Variant, source: String, span: Vector2i, tokens: RegEx) -> String:
	if span.x >= 0 and value == before:
		return source.substr(span.x, span.y - span.x)
	if span.x < 0 or not value is Dictionary or not before is Dictionary:
		return JSON.stringify(value, "", false, true)
	var members := _json_members(source, span, tokens)
	var fields := PackedStringArray()
	for key: String in value:
		fields.append(JSON.stringify(key) + ":" + _preserve_json(value[key], before.get(key), source,
			members.get(key, Vector2i(-1, -1)), tokens))
	return "{" + ",".join(fields) + "}"


## Repère les valeurs des membres immédiats d’un objet JSON déjà validé, sans ouvrir les chaînes.
static func _json_members(source: String, span: Vector2i, tokens: RegEx) -> Dictionary:
	var members := {}
	var opening := tokens.search(source, span.x, span.y)
	var token := tokens.search(source, opening.get_end(), span.y)
	var depth := 0
	var start := -1
	var key := ""
	while token != null:
		var symbol := token.get_string()[0]
		if depth == 0:
			match symbol:
				'"':
					if start == -1:
						key = JSON.parse_string(token.get_string())
				':': start = token.get_end()
				',', '}':
					if start != -1:
						members[key] = Vector2i(start, token.get_start())
						start = -1
					if symbol == '}':
						break
		if symbol in ['{', '[']:
			depth += 1
		elif symbol in ['}', ']']:
			depth -= 1
		token = tokens.search(source, token.get_end(), span.y)
	return members


static func _clear_shared_state(atlas: Dictionary, seat: String, other: String, plots: Dictionary, at: int) -> void:
	var returns: Dictionary = atlas.get(Session.RESET_RETURNS_KEY, {})
	returns.erase(seat)
	var pending: Dictionary = returns.get(other, {"survivors": {}, "wounded": {}, "wars": [], "credits": 0})
	var commerce: Dictionary = atlas.get(Commerce.KEY, {})
	var routes: Dictionary = commerce.get("routes", {})
	var closed := {}
	for id: String in routes:
		var route: Dictionary = routes[id]
		if route["owner"] == seat or plots.has(route["market"]):
			closed[id] = true
	var wars: Dictionary = atlas.get("wars", {})
	var canceled := {}
	for id: String in wars.keys():
		var campaign: Dictionary = wars[id]
		if _in_campaign(campaign, seat, plots) or closed.has(campaign.get("blockade_fight", {}).get("route")):
			canceled[id] = true
	# Une interception ne peut pas survivre à l’annulation de la marche qu’elle retient.
	var previous := -1
	while previous != canceled.size():
		previous = canceled.size()
		for id: String in wars:
			if canceled.has(wars[id].get("blockade_fight", {}).get("campaign")):
				canceled[id] = true
	for id: String in canceled:
		_recover_interception(atlas, wars, routes, id, other, pending, at)
	for id: String in canceled:
		_collect_recalled_armies(wars[id], other, pending)
		pending["wars"].append(id)
		wars.erase(id)
	for campaign: Dictionary in wars.values():
		var hold: Dictionary = campaign.get("interrupted", {})
		if not hold.is_empty() and (plots.has(hold["cell"]) or (not hold.get("fight", "").is_empty() and not wars.has(hold["fight"]))):
			campaign.erase("interrupted")
	var posts := Blockades.rows(atlas)
	for cell: String in posts.keys():
		var row: Dictionary = posts[cell]
		if row["army"]["owner"] == seat or plots.has(cell) or (row.has("stationing") and not wars.has(row["stationing"])):
			if row["army"]["owner"] == other and not row.has("stationing"):
				_add_troops(pending, row["army"]["units"], row["army"].get("wounded", {}))
			posts.erase(cell)
			continue
		if row.has("fight") and not wars.has(row["fight"]):
			row.erase("fight")
		row["notified"].erase(seat)
	for id: String in closed:
		if routes[id]["owner"] == other:
			_add_troops(pending, routes[id]["escort"], {})
		routes.erase(id)
	for route: Dictionary in routes.values():
		var hold: Dictionary = route.get("blockade_fight", {})
		if not hold.is_empty() and (plots.has(hold["cell"]) or (not hold.get("id", "").is_empty() and not wars.has(hold["id"]))):
			route.erase("blockade_fight")
	for key: String in ["capitals", "treasuries"]:
		commerce.get(key, {}).erase(seat)
	if not pending["wars"].is_empty() or not pending["survivors"].is_empty() or not pending["wounded"].is_empty():
		returns[other] = pending
	if returns.is_empty():
		atlas.erase(Session.RESET_RETURNS_KEY)
	else:
		atlas[Session.RESET_RETURNS_KEY] = returns
	_clear_diplomacy(atlas, seat, at)
	var pace := Bots._pace_state(atlas)
	pace["academy"][seat] = 1
	pace["raided"].erase(seat)
	var capital: String = atlas["seats"][seat]["capital"]
	for bot: Dictionary in atlas["kingdoms"].values():
		var grievances: Dictionary = bot.get("grievances", {})
		for cell: String in grievances.keys():
			if grievances[cell]["against"] == capital:
				grievances.erase(cell)


static func _recover_interception(atlas: Dictionary, wars: Dictionary, routes: Dictionary, id: String,
		seat: String, pending: Dictionary, at: int) -> void:
	var campaign: Dictionary = wars[id]
	var fight: Dictionary = campaign.get("blockade_fight", {})
	if fight.is_empty() or campaign["state"].get("battle", {}).is_empty():
		return
	var report := WarMap.Siege.battle_report(campaign["state"])
	if campaign["lead"] == seat:
		var source: Dictionary = report["forces"]["attacker"]["sources"].get(seat, {})
		var parent: Dictionary = wars.get(fight.get("campaign"), {})
		if parent.get("interrupted", {}).get("fight") == id:
			WarMap._resume_interception(atlas, parent, source, true, at)
		var route: Dictionary = routes.get(fight.get("route"), {})
		var hold: Dictionary = route.get("blockade_fight", {})
		if hold.get("id") == id:
			route["escort"] = source.get("survivors", {})
			_add_troops(pending, {}, source.get("wounded", {}))
			var duration := maxi(0, at - int(hold["at"]))
			route["trip_started_at"] += duration
			route["trip_due_at"] += duration
			route.erase("blockade_fight")
	var post: Dictionary = Blockades.rows(atlas).get(campaign["target"], {})
	if campaign["enemy"] == seat and post.get("fight") == id and not fight.get("settled", false):
		var source: Dictionary = report["forces"]["defender"]["sources"].get(seat, {})
		var army: Dictionary = post["army"]
		army["units"] = source.get("survivors", {})
		var wounded: Dictionary = army.get("wounded", {})
		for unit: String in source.get("wounded", {}):
			wounded[unit] = int(wounded.get(unit, 0)) + int(source["wounded"][unit])
		army["wounded"] = wounded


static func _collect_recalled_armies(campaign: Dictionary, seat: String, pending: Dictionary) -> void:
	var state: Dictionary = campaign["state"]
	var status := WarMap._status(campaign)
	if status == "finished":
		return
	if state.get("result", {}).is_empty() and campaign.get("reward_reservations", {}).get(seat, false):
		pending["credits"] += 1
	if status == "invited":
		_collect_army(campaign["army"], seat, pending)
		return
	var interception := campaign.has("blockade_fight")
	if status == "besieging":
		var report := WarMap.Siege.battle_report(state)
		for role: String in ["attacker", "defender"]:
			# L’armée et le poste à l’origine du combat gardent leurs propres effectifs.
			if interception and seat == campaign["lead" if role == "attacker" else "enemy"]:
				continue
			var source: Dictionary = report["forces"][role]["sources"].get(seat, {})
			_add_troops(pending, source.get("survivors", {}), source.get("wounded", {}))
	elif status == "marching":
		for army: Dictionary in state["contingents"]:
			_collect_army(army, seat, pending)
	for order: Dictionary in state["reinforcements"]:
		if order["status"] in ["marching", "blocked", "rejected"]:
			_collect_army(order["march"]["army"], seat, pending)
	for trip: Dictionary in state["retreats"]:
		if not trip.get("credited", false):
			_collect_army(trip["army"], seat, pending)


static func _collect_army(army: Dictionary, seat: String, pending: Dictionary) -> void:
	if army["owner"] == seat:
		_add_troops(pending, army["units"], army.get("wounded", {}))


static func _add_troops(pending: Dictionary, survivors: Dictionary, wounded: Dictionary) -> void:
	for unit: String in survivors:
		pending["survivors"][unit] = int(pending["survivors"].get(unit, 0)) + int(survivors[unit])
	for unit: String in wounded:
		pending["wounded"][unit] = int(pending["wounded"].get(unit, 0)) + int(wounded[unit])


static func _in_campaign(campaign: Dictionary, seat: String, plots: Dictionary) -> bool:
	if seat in [campaign["lead"], campaign["invited"], campaign["enemy"]] or plots.has(campaign["target"]):
		return true
	var state: Dictionary = campaign["state"]
	for army: Dictionary in state.get("contingents", []):
		if army["owner"] == seat:
			return true
	for trip: Dictionary in state.get("retreats", []):
		if trip["army"]["owner"] == seat:
			return true
	for order: Dictionary in state.get("reinforcements", []):
		if order["march"]["army"]["owner"] == seat:
			return true
	return false


static func _clear_diplomacy(atlas: Dictionary, seat: String, at: int) -> void:
	if not atlas.has(Diplomacy.KEY):
		return
	var diplomacy := Diplomacy.ensure(atlas)
	for id: String in diplomacy["wars"].keys():
		if diplomacy["wars"][id]["members"].has(seat):
			Diplomacy._leave(atlas, id, seat, at, "remise à neuf")
	diplomacy["tributes"] = diplomacy["tributes"].filter(func(tribute: Dictionary) -> bool:
		return tribute["payer"] != seat and seat not in tribute["receivers"])
	diplomacy["ended"] = diplomacy["ended"].filter(func(entry: Dictionary) -> bool:
		return entry.get("nation") != seat and seat not in entry.get("against", []))
	for bot: String in diplomacy["plans"].keys():
		if diplomacy["plans"][bot]["seat"] == seat:
			diplomacy["plans"].erase(bot)
