extends RefCounted
## Campagnes sur la carte commune. Les échéances sont appliquées après la production.

const Map = preload("res://scripts/territory_map.gd")
const March = preload("res://scripts/war_march.gd")
const Siege = preload("res://scripts/war_siege.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Daily = preload("res://scripts/daily_goals.gd")
const World = preload("res://scripts/world.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const Format = preload("res://scripts/ui_format.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const ArmyUnits = preload("res://scripts/army_units.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const Blockades = preload("res://scripts/blockades.gd")
const Attrition = preload("res://scripts/army_attrition.gd")

const INVITATION_SECONDS := 24 * 3600
const HISTORY_LIMIT := 36
const RETURN_RETRY_SECONDS := 3600
## Ordres de campagne, puis ordres diplomatiques (diplomacy.gd) : [action, nation].
const ARITY := {"envoyer": 3, "inviter": 3, "rejoindre": 3, "renfort": 3, "evacuer": 2,
	"retirer": 2, "decliner": 2, "declarer": 2, "paix": 2, "accepter": 2, "refuser": 2}
const INVITATION_ENDS := {"expired": "Invitation expirée", "withdrawn": "Invitation retirée",
	"declined": "Invitation déclinée"}
const JOINT_VICTORY := "Victoire commune comptée pour vos deux Académies."
const LATE_REINFORCEMENTS := "Vos renforts arriveront après l'assaut."


static func perform(atlas: Dictionary, worlds: Dictionary, seat: String, args: Array) -> Dictionary:
	if not worlds.has(seat) or args.size() < 2 or not args[0] is String \
			or args.size() != ARITY.get(args[0], Blockades.ORDERS.get(args[0], -1)) \
			or not args[1] is String or args[1].length() > 32:
		return _failure("Ordre de guerre invalide.")
	var world: World = worlds[seat]
	var action: String = args[0]
	if action in Diplomacy.ORDERS:
		return Diplomacy.perform(atlas, worlds, seat, args)
	if action in Blockades.ORDERS:
		return _blockade_order(atlas, worlds, seat, action, args)
	var reference: String = args[1]
	var wars: Dictionary = atlas.get("wars", {})
	var campaign: Dictionary = wars.get(reference, {})
	if action == "evacuer":
		return _evacuate(atlas, worlds, seat, reference, campaign)
	if action in ["retirer", "decliner"]:
		var role := "lead" if action == "retirer" else "invited"
		if _status(campaign) != "invited" or campaign[role] != seat or world.now >= int(campaign["expires_at"]):
			return _failure("Cette invitation n’est pas disponible pour votre siège.")
		var outcome := "withdrawn" if action == "retirer" else "declined"
		_close_invitation(worlds, reference, campaign, outcome, world.now)
		return _success(reference, INVITATION_ENDS[outcome] + ".")
	if not args[2] is Dictionary or args[2].size() > Strategy.UNITS.size():
		return _failure("Effectifs invalides.")
	Strategy.ensure(world)
	var units := Strategy.war_troops(world, args[2])
	if units.is_empty():
		return _failure(Strategy.INVALID_ARMY)
	var capital: String = atlas["seats"][seat]["capital"]
	if action == "renfort":
		return _reinforce(atlas, worlds, seat, capital, reference, campaign, units)
	var hero := Strategy.selected_hero(world)
	if hero.is_empty() or Strategy.hero_in_war(world, hero) or Strategy.battle_active(world):
		return _failure("Choisissez un héros formé et disponible.")
	var army := {"owner": seat, "home_city": capital, "units": units,
		"hero": hero, "context": Strategy.combat_context(world, hero), "allies": _march_allies(atlas, seat)}
	if action == "rejoindre":
		return _join(atlas, worlds, seat, reference, campaign, army)
	if not Map.valid(reference) or _busy_target(atlas, reference):
		return _failure("Cette case est inconnue ou fait déjà l’objet d’une campagne.")
	var enemy := _owner(atlas, reference)
	var blockade := Blockades.hostile(atlas, reference, seat, world.now)
	var assault_blockade := not blockade.is_empty() and action == "envoyer"
	if assault_blockade:
		enemy = blockade["army"]["owner"]
	if enemy.is_empty() or enemy == seat:
		return _failure("Choisissez un repaire ou une case d’une autre nation.")
	var refusal := attack_blocker(atlas, seat, enemy, world.now)
	if not refusal.is_empty():
		return _failure(refusal)
	var tiles := _battlefield(atlas, reference)
	if assault_blockade and not tiles.has(reference):
		tiles[reference] = {"terrain": Map.terrain(Map.coordinates(reference), Map.profile_of(atlas))}
	var trip := _trip(tiles, atlas, capital, reference, army, world.now)
	if trip.is_empty():
		return _failure("Aucun trajet terrestre autorisé vers cette case.")
	var ally := "2" if seat == "1" else "1"
	if action == "inviter" and not worlds.has(ally):
		return _failure("Cette expédition commune requiert une seconde cité dans la vallée.")
	var id := _allocate_id(atlas)
	campaign = {"target": reference, "enemy": enemy, "lead": seat, "invited": "",
		"state": {}, "finished_at": 0}
	if assault_blockade:
		campaign["assault_blockade"] = true
	if action == "inviter":
		campaign.merge({"army": army, "expires_at": world.now + INVITATION_SECONDS, "invited": ally}, true)
	else:
		campaign["state"] = _begin_campaign(tiles, [trip], world.now)
		if campaign["state"].is_empty():
			return _failure("Impossible d’engager cette armée.")
	atlas["wars"][id] = campaign
	Strategy.reserve_for_war(world, units, hero, id)
	if action == "inviter":
		_record(worlds, id, campaign, "Invitation à une expédition commune", world.now)
		return _success(id, "Invitation envoyée.", {"expires_at": campaign["expires_at"],
			"conquest_recipient": conquest_recipient(atlas, reference, seat)})
	var notice := _reserve_lair_reward(campaign, worlds, [seat])
	_record(worlds, id, campaign, "Départ d’une armée", world.now)
	return _success(id, "Armée en marche." if notice.is_empty() else notice, {"arrival_at": _arrival(trip)})


static func _blockade_order(atlas: Dictionary, worlds: Dictionary, seat: String, action: String, args: Array) -> Dictionary:
	var cell: String = args[1]
	var world: World = worlds[seat]
	var row: Dictionary = Blockades.rows(atlas).get(cell, {})
	var owned: bool = not row.is_empty() and row["army"]["owner"] == seat
	if action == "lever_blocus":
		if not owned or row.has("fight") or row.has("stationing"):
			return _failure("Ce poste ou ce détachement ne peut pas être retiré.")
		Blockades.remove(atlas, worlds, cell, world.now)
		return _success("", "Les soldats rentrent à la capitale.")
	if Diplomacy.enemies(atlas, seat, world.now).is_empty():
		return _failure("Vous devez être en guerre pour poser un blocus.")
	if action == "bloquer":
		if not owned or row["kind"] != "troops" or row.has("stationing") or not Blockades.neutral(atlas, cell) \
				or ArmyUnits.count(row["army"]["units"]) == 0:
			return _failure("Une armée doit stationner sur cette case neutre.")
		row["enabled"] = true
		Blockades.announce(atlas, worlds, cell, world.now)
		return _success("", "L’armée bloque la case.")
	if not args[2] is Dictionary or args[2].size() > Strategy.UNITS.size():
		return _failure("Effectifs invalides.")
	Strategy.ensure(world)
	var units := Strategy.war_troops(world, args[2])
	if units.is_empty():
		return _failure(Strategy.INVALID_ARMY)
	var capital: String = atlas["seats"][seat]["capital"]
	var army := {"owner": seat, "home_city": capital, "units": units}
	match action:
		"poste_blocus":
			var blocker := Blockades.post_blocker(atlas, seat, cell, world.now)
			if not blocker.is_empty():
				return _failure(blocker)
			if not world.spend(Blockades.POST_PRICE):
				return _failure("Les ressources du chantier sont insuffisantes.")
			Blockades.add(atlas, cell, army, "post", world.now)
		"garnir_blocus":
			if not owned or row["kind"] != "post" or row.has("fight") \
					or Diplomacy.owner_of(atlas, cell) != seat:
				return _failure("Ce poste ne peut pas recevoir de garnison.")
			var garrison: Dictionary = row["army"]["units"]
			for unit: String in units:
				if int(garrison.get(unit, 0)) + int(units[unit]) > Strategy.ArmyStats.MAX_UNIT_COUNT:
					return _failure("La garnison ne peut pas recevoir autant de soldats de ce type.")
			for unit: String in units:
				garrison[unit] = int(garrison.get(unit, 0)) + int(units[unit])
		"stationner":
			if not row.is_empty() or not Blockades.neutral(atlas, cell):
				return _failure("Choisissez une case neutre sans troupe.")
			var tiles := _battlefield(atlas)
			tiles[cell] = {"terrain": Map.terrain(Map.coordinates(cell), Map.profile_of(atlas))}
			var trip := _trip(tiles, atlas, capital, cell, army, world.now, false)
			if trip.is_empty():
				return _failure("Aucun trajet terrestre autorisé vers cette case.")
			var id := _allocate_id(atlas)
			var state := _begin_campaign(tiles, [trip], world.now)
			if state.is_empty():
				return _failure("Impossible d’engager cette armée.")
			atlas["wars"][id] = {"target": cell, "enemy": "", "lead": seat, "invited": "",
				"state": state, "stationing": true, "finished_at": 0}
			var stationed := Blockades.add(atlas, cell, army.merged({"units": {}}, true), "troops", world.now)
			stationed["stationing"] = id
			Strategy.reserve_for_war(world, units, "", id)
			return _success(id, "L’armée part stationner sur la case.", {"arrival_at": _arrival(trip)})
	Strategy.reserve_for_war(world, units, "", "")
	return _success("", "Chantier du poste lancé." if action == "poste_blocus" else "Garnison renforcée.")


## Raison qui empêche seat d’attaquer une case de enemy à l’instant at, vide s’il le peut. Un repaire
## s’attaque toujours ; une nation seulement en guerre effective (préavis de 12 h écoulé, diplomacy.gd).
static func attack_blocker(atlas: Dictionary, seat: String, enemy: String, at: int) -> String:
	if not Diplomacy.is_nation(atlas, enemy) or Diplomacy.at_war(atlas, seat, enemy, at):
		return ""
	var name := Diplomacy.name_of(atlas, enemy)
	if Diplomacy.declared(atlas, seat, enemy, at):
		return "Guerre déclarée à %s : attaque possible dans %s." % [name,
			Format.duration(Diplomacy.effective_at(atlas, seat, enemy) - at)]
	if Diplomacy.relation(atlas, seat, enemy, at) == Diplomacy.FRIEND:
		return "%s combat dans votre camp." % name
	return "Vous êtes en paix avec %s. Déclarez-lui la guerre depuis sa fiche (préavis de 12 h)." % name


## Nations dont une armée de seat traverse les terres sans les attaquer : l’autre siège s’il n’est pas
## en guerre contre lui, et les nations de son camp.
static func _march_allies(atlas: Dictionary, seat: String) -> Array:
	var allies := Diplomacy.camp_allies(atlas, seat)
	for player: String in atlas["seats"]:
		if player != seat and player not in allies and not Diplomacy.opposed(atlas, seat, player):
			allies.append(player)
	return allies


static func conquest_recipient(atlas: Dictionary, target: String, lead: String) -> Dictionary:
	var owner := _owner(atlas, target)
	# Personne ne perd sa cité : une capitale prise fait capituler sa nation (diplomacy.gd).
	if atlas["kingdoms"].has(owner) and not atlas["kingdoms"].has(target) and atlas["seats"].has(lead):
		return {"seat": lead, "city": atlas["seats"][lead]["capital"]}
	return {}


static func _close_invitation(worlds: Dictionary, id: String, campaign: Dictionary,
		outcome: String, at: int, events := {}) -> void:
	_return_army(worlds, id, campaign["army"])
	campaign.erase("army")
	campaign["state"] = {"status": "finished", "result": {"outcome": outcome}}
	campaign["finished_at"] = at
	_record(worlds, id, campaign, INVITATION_ENDS[outcome], at, events)


static func _join(atlas: Dictionary, worlds: Dictionary, seat: String, id: String,
		campaign: Dictionary, army: Dictionary) -> Dictionary:
	var world: World = worlds[seat]
	if _status(campaign) != "invited" or campaign["invited"] != seat or world.now >= int(campaign["expires_at"]):
		return _failure("Cette invitation n’est pas disponible pour votre siège.")
	var target: String = campaign["target"]
	if _owner(atlas, target) != campaign["enemy"]:
		return _failure("La cible de l’expédition a changé de propriétaire.")
	var refusal := attack_blocker(atlas, seat, campaign["enemy"], world.now)
	if not refusal.is_empty():
		return _failure(refusal)
	var lead: Dictionary = campaign["army"]
	var tiles := _battlefield(atlas, target)
	var first := _trip(tiles, atlas, lead["home_city"], target, lead, world.now)
	var second := _trip(tiles, atlas, army["home_city"], target, army, world.now)
	if first.is_empty() or second.is_empty():
		return _failure("Les deux armées doivent disposer d’un trajet terrestre autorisé.")
	var state := _begin_campaign(tiles, [first, second], world.now)
	if state.is_empty():
		return _failure("Impossible d’engager cette expédition.")
	campaign["state"] = state
	campaign.erase("army")
	Strategy.reserve_for_war(world, army["units"], army["hero"], id)
	var notice := _reserve_lair_reward(campaign, worlds, [campaign["lead"], seat])
	_record(worlds, id, campaign, "Départ de l’expédition commune", world.now)
	return _success(id, "Les deux armées sont en marche." if notice.is_empty() else notice,
		{"arrival_at": maxi(_arrival(first), _arrival(second)),
			"conquest_recipient": conquest_recipient(atlas, target, campaign["lead"])})


static func _reserve_lair_reward(campaign: Dictionary, worlds: Dictionary, seats: Array) -> String:
	if campaign["state"]["tile"].get("kind") != "lair":
		return ""
	var reserved := {}
	var wait := 0
	for seat: String in seats:
		var home: World = worlds[seat]
		reserved[seat] = home.reserve_expedition_reward()
		if not reserved[seat]:
			wait = maxi(wait, home.expedition_reward_wait())
	campaign["reward_reservations"] = reserved
	return Format.expedition_reward_notice(wait) if wait > 0 else ""


static func _reinforce(atlas: Dictionary, worlds: Dictionary, seat: String, capital: String,
		id: String, campaign: Dictionary, units: Dictionary) -> Dictionary:
	var status := _status(campaign)
	if status not in ["marching", "besieging"]:
		return _failure("Ce siège ne peut pas recevoir vos renforts.")
	var defender: String = campaign.get("enemy", "")
	var world: World = worlds[seat]
	var state: Dictionary = campaign["state"]
	var side := can_reinforce(atlas, seat, campaign["lead"], defender, status, world.now, _contingent_owners(state))
	if side.is_empty():
		return _failure("Ce siège ne peut pas recevoir vos renforts.")
	var target: String = campaign["target"]
	var army := {"owner": seat, "home_city": capital, "units": units}
	var tiles := _battlefield(atlas, target)
	var trip := _reinforcement_trip(atlas, tiles, target, defender if side == "defender" else "", capital, army, world.now)
	# Un allié de camp entré dans la guerre après le départ de l’armée est inscrit à son camp.
	var force: Dictionary = state["battle"]["forces"][side] if status == "besieging" \
		else (state["defender"] if side == "defender" else state["contingents"][0])
	if status == "marching" and side == "defender":
		force["allies"] = _defender_allies(atlas, defender)
	if seat != force.get("owner", "") and seat not in force.get("allies", []):
		force["allies"] = force.get("allies", []) + [seat]
	if trip.is_empty() or not Siege.send_reinforcement(state, capital, army, tiles, trip, side):
		return _failure("Aucun trajet de renfort autorisé.")
	Strategy.reserve_for_war(world, units, "", id)
	_record(worlds, id, campaign, "Renforts envoyés", world.now)
	if status == "besieging" and trip["status"] == "arrived":
		_record(worlds, id, campaign, "Renforts arrivés", world.now)
	var arrival := _arrival(trip)
	var message := "Renforts engagés."
	if status == "marching" and arrival > _arrival(state["marches"][0]):
		message = LATE_REINFORCEMENTS
	return _success(id, message, {"arrival_at": arrival})


## Camp que seat peut renforcer dans une campagne (« defender » ou « attacker »), vide sinon. Les renforts
## d’un siège : le défenseur lui-même et les nations de son camp (diplomacy.gd). Côté assaillant : une
## nation du camp de l’assaillant, elle-même en guerre effective contre le défenseur.
static func can_reinforce(atlas: Dictionary, seat: String, lead: String, defender: String, status: String,
		at: int, contingents := []) -> String:
	if status not in ["marching", "besieging"] or not atlas.get("seats", {}).has(seat) or defender.is_empty():
		return ""
	if seat == defender or (Diplomacy.is_nation(atlas, defender)
			and Diplomacy.relation(atlas, seat, defender, at) == Diplomacy.FRIEND):
		return "defender"
	if seat != lead and seat not in contingents and Diplomacy.is_nation(atlas, defender) \
			and Diplomacy.relation(atlas, seat, lead, at) == Diplomacy.FRIEND \
			and Diplomacy.at_war(atlas, seat, defender, at):
		return "attacker"
	return ""


static func _contingent_owners(state: Dictionary) -> Array:
	return state.get("contingents", []).map(func(army: Dictionary) -> String: return army["owner"])


static func _reinforcement_trip(atlas: Dictionary, tiles: Dictionary, target: String, defender: String,
		capital: String, army: Dictionary, at: int) -> Dictionary:
	var trip: Dictionary = {}
	# Les renforts alliés rejoignent le siège depuis le bord de la case défendue.
	var approaches := [target] if defender == army["owner"] else March.neighbors(target)
	for endpoint: String in approaches:
		var candidate := _trip(tiles, atlas, capital, endpoint, army, at, false)
		if not candidate.is_empty() and (trip.is_empty() or candidate["duration_ms"] < trip["duration_ms"]):
			trip = candidate
	return trip


## Alliés inscrits au camp du défenseur d’une case : les nations de son camp, et pour un siège l’autre
## siège s’il n’est pas en guerre contre lui (il traverse ses terres ; renforcer exige d’être du camp).
static func _defender_allies(atlas: Dictionary, defender: String) -> Array:
	var allies := Diplomacy.camp_allies(atlas, defender)
	if atlas["seats"].has(defender):
		for player: String in atlas["seats"]:
			if player != defender and player not in allies and not Diplomacy.opposed(atlas, defender, player):
				allies.append(player)
	return allies


static func _evacuate(atlas: Dictionary, worlds: Dictionary, seat: String,
		id: String, campaign: Dictionary) -> Dictionary:
	if _status(campaign) != "besieging" or campaign["enemy"] != seat or campaign.has("blockade_fight"):
		return _failure("Vous devez être propriétaire de la case assiégée.")
	var state: Dictionary = campaign["state"]
	var target: String = campaign["target"]
	var tile: Dictionary = atlas["tiles"][target]
	var city: String = tile["city"]
	var world: World = worlds[seat]
	var workers := int(world.worker_assignments().get(target, 0))
	var residents := int(tile.get("population", 0))
	state["tile"]["city"] = city
	state["tile"]["building"] = tile["building"]
	state["tile"]["population"] = residents + workers
	var effect := Siege.evacuate(state, seat)
	if effect.is_empty():
		return _failure("Cette case a déjà été évacuée.")
	if workers > 0:
		world.release_workers(target, workers)
	_receive_residents(atlas, world, seat, city, residents, false)
	_clear_work(atlas, seat, city, target)
	atlas["tiles"][target] = {"city": city, "building": "", "level": 0}
	_record(worlds, id, campaign, "Évacuation", world.now)
	# Tous les villageois de la case (résidents et travailleurs) regagnent leur cité, sans perte.
	HeroEvents.note_evacuation(world, residents + workers, world.now)
	return _success(id, "Les habitants ont regagné leur cité.", {"evacuation": effect})


static func attrition_armies(atlas: Dictionary, worlds := {}) -> Array:
	var result := []
	var wars: Dictionary = atlas.get("wars", {})
	var ids := wars.keys()
	ids.sort()
	for id: String in ids:
		var campaign: Dictionary = wars[id]
		var state: Dictionary = campaign["state"]
		var phase := _status(campaign)
		var hold: Dictionary = campaign.get("interrupted", {})
		var held := _interrupted_trip(state, hold) if not hold.get("fight", "").is_empty() else {}
		if phase in ["marching", "arrived"]:
			for index in state["marches"].size():
				var trip: Dictionary = state["marches"][index]
				var army: Dictionary = state["contingents"][index]
				if not is_same(trip, held):
					var entry := _attrition_entry(army, March.position(trip), "march/" + id + "/" + army["owner"])
					entry["after_loss"] = _attrition_march.bind(atlas, worlds, id, campaign, trip, army)
					result.append(entry)
		if phase == "besieging":
			_attrition_battle(atlas, worlds, id, campaign, result)
		if phase in ["marching", "arrived", "besieging"]:
			for order: Dictionary in state["reinforcements"]:
				var trip: Dictionary = order["march"]
				if order["status"] in ["marching", "blocked", "rejected"] and not is_same(trip, held):
					var entry := _attrition_trip(trip, "reinforcement/" + id + "/" + trip["army"]["owner"])
					entry["after_loss"] = _attrition_reinforcement.bind(worlds, id, order)
					result.append(entry)
		for trip: Dictionary in state.get("retreats", []):
			if trip["status"] in ["marching", "waiting"] and not is_same(trip, held):
				var entry := _attrition_trip(trip, "return/" + id + "/" + trip["army"]["owner"])
				entry["after_loss"] = _attrition_return.bind(worlds, id, trip)
				result.append(entry)
	var cells := Blockades.rows(atlas).keys()
	cells.sort()
	for cell: String in cells:
		var row: Dictionary = Blockades.rows(atlas)[cell]
		if not row.has("stationing") and not row.has("fight"):
			var entry := _attrition_entry(row["army"], cell, "blockade/" + cell)
			entry["after_loss"] = _attrition_garrison.bind(worlds, row["army"])
			result.append(entry)
	return result


static func _attrition_entry(army: Dictionary, cell: String, key: String) -> Dictionary:
	return {"clock": army, "owner": army["owner"], "home": army["home_city"], "cell": cell,
		"id": key, "units": army["units"], "wounded": army.get("wounded", {})}


static func _attrition_trip(trip: Dictionary, key: String) -> Dictionary:
	return _attrition_entry(trip["army"], March.position(trip), key)


static func _attrition_battle(atlas: Dictionary, worlds: Dictionary, id: String, campaign: Dictionary, result: Array) -> void:
	var state: Dictionary = campaign["state"]
	var battle: Dictionary = state["battle"]
	if battle.get("status") != "active":
		return
	var target: String = campaign["target"]
	var origins: Dictionary = campaign.get("blockade_fight", {})
	for role: String in Battle.ROLES:
		var armies := {}
		if role == "attacker":
			for army: Dictionary in state["contingents"]:
				armies[army["owner"]] = army
		else:
			var defender: Dictionary = state["defender"]
			armies[campaign["enemy"]] = defender
		for order: Dictionary in state["reinforcements"]:
			if order["status"] == "joined" and order.get("side", "defender") == role:
				var army: Dictionary = order["march"]["army"]
				if not armies.has(army["owner"]):
					armies[army["owner"]] = army
		for owner: String in battle["forces"][role]["sources"]:
			if not armies.has(owner):
				continue
			var army: Dictionary = armies[owner]
			var clock := army
			var deployed := army
			var hero_war := id
			if not origins.is_empty():
				if role == "defender" and owner == campaign["enemy"]:
					clock = Blockades.rows(atlas)[target]["army"]
				elif role == "attacker" and owner == campaign["lead"]:
					if origins.has("campaign"):
						hero_war = origins["campaign"]
						var parent: Dictionary = atlas["wars"][hero_war]
						var hold: Dictionary = parent["interrupted"]
						deployed = _interrupted_trip(parent["state"], hold)["army"]
						clock = deployed
						if hold["group"] == "marches":
							clock = parent["state"]["contingents"][int(hold["index"])]
					elif origins.has("route"):
						clock = atlas["commerce"]["routes"][origins["route"]]
			var source: Dictionary = battle["forces"][role]["sources"][owner]
			var key := "battle/" + id + "/" + owner
			if role == "defender" and owner == campaign["enemy"] and not origins.is_empty():
				key = "blockade/" + target
			elif role == "attacker" and owner == campaign["lead"] and origins.has("route"):
				key = "escort/" + str(origins["route"])
			result.append({"clock": clock, "owner": owner, "home": army.get("home_city", target),
				"cell": target, "id": key, "war": id, "units": source["survivors"],
				"wounded": source["wounded"], "battle": battle, "role": role,
				"after_loss": _attrition_fighter.bind(worlds, hero_war, [army, clock, deployed],
					source, battle["forces"][role], owner)})


static func _attrition_march(at: int, atlas: Dictionary, worlds: Dictionary, id: String,
		campaign: Dictionary, trip: Dictionary, army: Dictionary) -> void:
	trip["army"]["units"] = army["units"].duplicate()
	trip["army"]["wounded"] = army.get("wounded", {}).duplicate()
	if not _attrition_empty(army):
		return
	_attrition_release(worlds, army, id)
	var state: Dictionary = campaign["state"]
	var index: int = state["marches"].find(trip)
	var hold: Dictionary = campaign.get("interrupted", {})
	if hold.get("group") == "marches" and int(hold["index"]) >= index:
		if int(hold["index"]) == index:
			campaign.erase("interrupted")
		else:
			hold["index"] = int(hold["index"]) - 1
	state["marches"].remove_at(index)
	state["contingents"].remove_at(index)
	var reserved: Dictionary = campaign.get("reward_reservations", {})
	var owner: String = army["owner"]
	if reserved.get(owner, false) and worlds.has(owner):
		worlds[owner].refund_expedition_reward()
	reserved.erase(owner)
	if state["marches"].is_empty():
		Siege.recall(state, at * 1000)
		campaign.erase("reward_reservations")
		if campaign.get("stationing", false):
			Blockades.rows(atlas).erase(campaign["target"])
		if state["status"] == "finished":
			campaign["finished_at"] = at
	elif campaign["lead"] == army["owner"]:
		campaign["lead"] = state["contingents"][0]["owner"]


static func _attrition_reinforcement(_at: int, worlds: Dictionary, id: String, order: Dictionary) -> void:
	var army: Dictionary = order["march"]["army"]
	if _attrition_empty(army):
		_attrition_release(worlds, army, id)
		order["status"] = "recalled"


static func _attrition_return(_at: int, worlds: Dictionary, id: String, trip: Dictionary) -> void:
	if _attrition_empty(trip["army"]):
		_attrition_release(worlds, trip["army"], id)
		trip["status"] = "arrived"
		trip["credited"] = true


static func _attrition_garrison(_at: int, worlds: Dictionary, army: Dictionary) -> void:
	if _attrition_empty(army):
		_attrition_release(worlds, army, army.get("war_id", ""))


static func _attrition_fighter(_at: int, worlds: Dictionary, id: String, armies: Array,
		source: Dictionary, force: Dictionary, owner: String) -> void:
	if ArmyUnits.count(source["survivors"]) + ArmyUnits.count(source["wounded"]) > 0:
		return
	for army: Dictionary in armies:
		if army.has("hero"):
			_attrition_release(worlds, army, army.get("war_id", id))
	if force["owner"] == owner:
		force["context"].erase("hero")


static func _attrition_empty(army: Dictionary) -> bool:
	return ArmyUnits.count(army["units"]) + ArmyUnits.count(army.get("wounded", {})) == 0


static func _attrition_release(worlds: Dictionary, army: Dictionary, id: String) -> void:
	if worlds.has(army["owner"]):
		Strategy.release_war_hero(worlds[army["owner"]], army.get("hero", ""), id)
	army.erase("hero")


static func next_boundary(atlas: Dictionary, from: int, limit: int) -> int:
	# Tributs et attaques des cités du jeu à la fin de leur préavis (diplomacy.gd).
	var next := Blockades.next_boundary(atlas, from, Diplomacy.next_boundary(atlas, from, limit))
	for campaign: Dictionary in atlas.get("wars", {}).values():
		if campaign.get("blockade_recall", false) or (_status(campaign) == "finished" \
				and campaign.has("blockade_fight") and not campaign["blockade_fight"].get("settled", false)):
			next = mini(next, from + 1)
		if campaign.has("interrupted"):
			var hold: Dictionary = campaign["interrupted"]
			if hold.get("fight", "").is_empty() and not Blockades.rows(atlas).get(hold["cell"], {}).has("fight"):
				next = mini(next, from + 1)
			continue
		match _status(campaign):
			"invited":
				next = mini(next, int(campaign["expires_at"]))
			"marching", "besieging", "retreating":
				var state: Dictionary = campaign["state"]
				var elapsed := Siege.next_event_ms(state, (next - from) * 1000)
				next = mini(next, from + maxi(1, ceili(elapsed / 1000.0)))
				for trip: Dictionary in state["retreats"]:
					if trip["status"] == "waiting":
						next = mini(next, maxi(from + 1, int(trip["retry_at"])))
	return next


static func advance(atlas: Dictionary, worlds: Dictionary, from: int, at: int, events: Dictionary) -> void:
	var wars: Dictionary = atlas.get("wars", {})
	Blockades.advance(atlas, worlds, at, events)
	for id: String in wars.keys():
		var campaign: Dictionary = wars[id]
		if campaign.has("blockade_fight") and not campaign["blockade_fight"].get("settled", false):
			_advance_blockade_fight(atlas, worlds, id, campaign, at, at - from, events)
			continue
		match _status(campaign):
			"invited":
				if at >= int(campaign["expires_at"]):
					_close_invitation(worlds, id, campaign, "expired", at, events)
			"marching", "besieging", "retreating":
				_advance_campaign(atlas, worlds, id, campaign, at, at - from, events)
	_prune(wars)
	Diplomacy.advance(atlas, worlds, at, events)
	launch_bot_attacks(atlas, worlds, at, events)


static func _advance_campaign(atlas: Dictionary, worlds: Dictionary, id: String, campaign: Dictionary,
		at: int, seconds: int, events: Dictionary) -> void:
	var state: Dictionary = campaign["state"]
	var previous: String = state["status"]
	var previous_joins := _joined_count(state)
	var was_zone := not Siege.zone_penalty(state).is_empty()
	var had_result: bool = not state["result"].is_empty()
	if _wait_for_blockade(atlas, worlds, id, campaign, at, seconds, events):
		return
	var gate := {} if campaign.get("blockade_recall", false) else _next_blockade(atlas, state, at, seconds * 1000)
	if not gate.is_empty():
		var before := maxi(0, int(gate["step"]) - 1)
		Siege.advance(state, before / 1000.0)
		if state["status"] == previous and (state["result"].is_empty() or state["status"] == "retreating"):
			campaign["interrupted"] = gate
			_try_interception(atlas, worlds, id, campaign, at, events)
			return
		seconds = 0
	var arrivals: Array = []
	var waiting: Array = []
	if previous == "marching":
		arrivals = state["marches"].filter(func(trip: Dictionary) -> bool: return trip["status"] == "marching")
	elif previous == "retreating":
		for trip: Dictionary in state["retreats"]:
			if trip["status"] == "waiting" and at >= int(trip["retry_at"]):
				waiting.append(trip)
	if campaign.get("blockade_recall", false):
		campaign.erase("blockade_recall")
		Siege.recall(state, at * 1000)
	elif previous == "marching" and _outbound_blocked(atlas, campaign, seconds * 1000):
		Siege.advance(state, seconds - 0.001)
		Siege.recall(state, at * 1000)
	else:
		Siege.advance(state, seconds)
	for trip: Dictionary in arrivals:
		if trip["status"] == "arrived":
			var home: String = trip["army"]["home_city"]
			var name: String = atlas["cities"].get(home, {}).get("name", Map.title(home))
			_record(worlds, id, campaign, "Arrivée de l’armée · " + name, at, events)
	if state["status"] == "arrived":
		_open_siege(atlas, worlds, id, campaign, at, events)
		if state["result"].get("outcome") == "stationed":
			return
	for trip: Dictionary in waiting:
		var army: Dictionary = trip["army"]
		var replan := _trip(_battlefield(atlas), atlas, March.position(trip), army["home_city"], army, at, false, true)
		if not replan.is_empty():
			trip.clear()
			trip.merge(replan)
		else:
			trip["retry_at"] = at + RETURN_RETRY_SECONDS
	if not was_zone and not Siege.zone_penalty(state).is_empty():
		_record(worlds, id, campaign, "Guerre de zone", at, events)
	if _joined_count(state) > previous_joins:
		_record(worlds, id, campaign, "Renforts arrivés", at, events)
	if not had_result and not state["result"].is_empty():
		# Faction du royaume visé, lue avant une éventuelle prise de sa capitale.
		var faction := _bot_faction(atlas, campaign)
		_settle_battle(atlas, worlds, id, campaign, at, events)
		var outcome: String = state["result"]["outcome"]
		if campaign.get("stationing", false):
			Blockades.rows(atlas).erase(campaign["target"])
		if outcome == "victory" and not faction.is_empty():
			for army: Dictionary in state.get("contingents", []):
				if worlds.has(army["owner"]):
					HeroEvents.note_campaign_victory(worlds[army["owner"]], faction, at)
		_award_heroes(worlds, campaign, at, events)
		var lair_victory := _lair_victory(state)
		if not lair_victory:
			var reserved: Dictionary = campaign.get("reward_reservations", {})
			for seat: String in reserved:
				if reserved[seat] and worlds.has(seat):
					worlds[seat].refund_expedition_reward()
			campaign.erase("reward_reservations")
		var titles := {"victory": "Victoire de l’assaillant", "rout": "Assaut repoussé",
			"draw": "Fin du siège · bataille indécise", "recalled": "Armée rappelée"}
		for seat: String in council_victors(campaign):
			var home: World = worlds.get(seat)
			if home != null:
				Daily.note(home.academy_goals, "victory", 1)
		if outcome == "victory" and state["contingents"].size() == 2:
			titles["victory"] = JOINT_VICTORY
		_record(worlds, id, campaign, titles[outcome], at, events, {"lair_victory": true} if lair_victory else {})
	for trip: Dictionary in state["retreats"]:
		if trip["status"] == "arrived" and not trip.get("credited", false):
			var army: Dictionary = trip["army"]
			_return_army(worlds, id, army)
			if _lair_victory(state) \
					and campaign.get("reward_reservations", {}).get(army["owner"], true):
				var home: World = worlds[army["owner"]]
				var rewards := home.expedition_loot(Map.lair_site(campaign["target"], Map.profile_of(atlas)))
				for resource in rewards:
					home.resources[resource] += rewards[resource]
			trip["credited"] = true
			_record(worlds, id, campaign, "Retour de l’armée", at, events)
	if state["status"] == "finished" or (state["status"] == "retreating"
			and state["retreats"].all(func(trip: Dictionary) -> bool: return trip["status"] == "arrived")):
		state["status"] = "finished"
		campaign["finished_at"] = at


## Expérience des héros des joueurs après une bataille de campagne : chaque contingent assaillant mené
## par un héros (expédition sur la carte, seule ou commune) et le héros qui défendait la case. Une
## armée rappelée sans combat ne gagne rien ; une défaite rapporte un peu et ne retire rien.
static func _award_heroes(worlds: Dictionary, campaign: Dictionary, at: int, events: Dictionary) -> void:
	var state: Dictionary = campaign["state"]
	var report := Siege.battle_report(state)
	if report.is_empty():
		return
	var outcome: String = state["result"]["outcome"]
	var sides := {"victory": ["victory", "defeat"], "rout": ["defeat", "victory"], "draw": ["draw", "draw"]}
	if not sides.has(outcome):
		return
	var fighters := []
	for army: Dictionary in state.get("contingents", []):
		fighters.append([army["owner"], army.get("hero", ""), sides[outcome][0], Strategy.engaged(report, "defender")])
	var defense: Dictionary = state.get("defender", {})
	fighters.append([campaign["enemy"], defense.get("hero", ""), sides[outcome][1], Strategy.engaged(report, "attacker")])
	for fighter: Array in fighters:
		var seat: String = fighter[0]
		if fighter[1].is_empty() or not worlds.has(seat):
			continue
		var gain := Strategy.award_battle_xp(worlds[seat], fighter[1], fighter[2], fighter[3], at)
		if not gain.is_empty() and events.has(seat):
			events[seat].append_array(gain["events"])


## Faction du royaume dont la campagne attaque une cité ou une case (kind « bot »), sinon vide.
static func _bot_faction(atlas: Dictionary, campaign: Dictionary) -> String:
	if campaign["state"].get("tile", {}).get("kind") != "bot":
		return ""
	var faction: Variant = atlas.get("kingdoms", {}).get(campaign.get("enemy", ""), {}).get("faction", "")
	return faction if faction is String else ""


static func _lair_victory(state: Dictionary) -> bool:
	return state.get("result", {}).get("outcome") == "victory" and state.get("tile", {}).get("kind") == "lair"


static func council_victors(campaign: Dictionary) -> Array:
	var state: Dictionary = campaign["state"]
	var contingents: Array = state.get("contingents", [])
	if state.get("result", {}).get("outcome") != "victory" or (not _lair_victory(state) and contingents.size() != 2):
		return []
	var seats := []
	for army: Dictionary in contingents:
		if army["owner"] not in seats:
			seats.append(army["owner"])
	return seats


static func _open_siege(atlas: Dictionary, worlds: Dictionary, id: String, campaign: Dictionary,
		at: int, events: Dictionary) -> void:
	var state: Dictionary = campaign["state"]
	var target: String = campaign["target"]
	var defender: String = campaign["enemy"]
	if campaign.get("stationing", false) and Blockades.neutral(atlas, target):
		var row: Dictionary = Blockades.rows(atlas)[target]
		var army: Dictionary = state["contingents"][0]
		if ArmyUnits.count(army["units"]) > 0:
			row["army"] = army
			row.erase("stationing")
			state["status"] = "finished"
			state["result"] = {"outcome": "stationed", "winner": "", "ownership_change": {}}
			campaign["finished_at"] = at
			_record(worlds, id, campaign, "Armée stationnée", at, events)
			return
	if campaign.get("stationing", false) or campaign.get("assault_blockade", false):
		Siege.recall(state, at * 1000)
		return
	# La case a changé de mains, ou la paix a été signée pendant la marche : l’armée rentre.
	if _owner(atlas, target) != defender or (Diplomacy.is_nation(atlas, defender)
			and not Diplomacy.at_war(atlas, campaign["lead"], defender, at)):
		Siege.recall(state, at * 1000)
		return
	var tiles := _battlefield(atlas, target)
	if tiles[target].has("defender"):
		tiles[target]["defender"]["allies"] = _defender_allies(atlas, defender)
	if worlds.has(defender):
		var world: World = worlds[defender]
		Strategy.ensure(world)
		var hero := Strategy.selected_hero(world)
		if Strategy.hero_in_war(world, hero) or Strategy.battle_active(world):
			hero = ""
		var units := Strategy.garrison(world)
		if units.is_empty():
			hero = ""
		tiles[target]["defender"] = {"units": units, "hero": hero, "home_city": tiles[target]["city"],
			"context": Strategy.combat_context(world, hero),
			"allies": _defender_allies(atlas, defender)}
		Strategy.reserve_for_war(world, units, hero, id)
	_record(worlds, id, campaign, "Début du siège", at, events)
	Siege.open_siege(state, tiles)


static func _settle_battle(atlas: Dictionary, worlds: Dictionary, id: String, campaign: Dictionary, at: int,
		events := {}) -> void:
	var state: Dictionary = campaign["state"]
	var report := Siege.battle_report(state)
	if report.is_empty():
		return
	var defender: String = campaign["enemy"]
	var lead: String = campaign["lead"]
	if worlds.has(defender):
		var sources: Dictionary = report["forces"]["defender"]["sources"]
		var world: World = worlds[defender]
		var native: Dictionary = sources.get(defender, {})
		_return_defenders(atlas, world, defender, state["defender"]["home_city"], native)
		Strategy.release_war_hero(world, state["defender"].get("hero", ""), id)
	# Renforts arrivés au combat, des deux camps : leurs survivants et blessés rentrent.
	var returned := {}
	for reinforcement: Dictionary in state["reinforcements"]:
		var side: String = reinforcement.get("side", "defender")
		var trip: Dictionary = reinforcement["march"]
		var seat: String = trip["army"]["owner"]
		if (side == "defender" and seat == defender) or returned.has(side + seat) or reinforcement["status"] != "joined":
			continue
		returned[side + seat] = true
		var source: Dictionary = report["forces"][side]["sources"].get(seat, {})
		var army: Dictionary = trip["army"].merged({"units": source.get("survivors", {}), "wounded": source.get("wounded", {})}, true)
		var returning := March.return_from(trip, army, at * 1000)
		state["retreats"].append(returning)
		if returning["status"] == "marching":
			state["status"] = "retreating"
	var outcome: String = state["result"]["outcome"]
	if Diplomacy.is_nation(atlas, defender) and Diplomacy.is_nation(atlas, lead):
		var winner := lead if outcome == "victory" else (defender if outcome == "rout" else "")
		Diplomacy.note_battle(atlas, lead, defender, winner, at)
	var transfer: Dictionary = state["result"]["ownership_change"]
	var fallen := Diplomacy.nation_of_capital(atlas, campaign["target"])
	if outcome == "victory" and not fallen.is_empty() and fallen == defender and Diplomacy.opposed(atlas, lead, defender):
		# Capitulation (diplomacy.gd) : personne ne perd sa cité, le camp vaincu verse un tribut.
		state["result"]["ownership_change"] = {}
		var payers := Diplomacy.capitulate(atlas, worlds, defender, lead, at)
		state["result"]["capitulation"] = payers
		var names := ", ".join(payers.map(func(nation: String) -> String: return Diplomacy.name_of(atlas, nation)))
		_record(worlds, id, campaign, "Capitulation · " + names, at, events)
	elif not transfer.is_empty() and not _transfer(atlas, worlds, transfer):
		state["result"]["ownership_change"] = {}


static func _transfer(atlas: Dictionary, worlds: Dictionary, change: Dictionary) -> bool:
	var target: String = change["tile"]
	var old_owner: String = change["from_owner"]
	if _owner(atlas, target) != old_owner:
		return false
	# Personne ne perd sa cité : capitales et bourgs ne changent jamais de mains (la capitale d’une nation
	# vaincue la fait capituler, _settle_battle).
	if atlas["cities"].has(target) or atlas["kingdoms"].has(target):
		return false
	var owner: String = change["to_owner"]
	if worlds.has(owner):
		if atlas["tiles"].has(target):
			# Case d’un autre siège : ses chantiers et ses ouvriers sur la case s’arrêtent.
			_clear_work(atlas, old_owner, atlas["tiles"][target]["city"], target)
		else:
			atlas["bot_tiles"].erase(target)
		atlas["tiles"][target] = {"city": change["to_city"], "building": "", "level": 0}
		if worlds.has(old_owner) and old_owner != owner:
			worlds[old_owner].sync_deposit_workers()
	elif atlas["kingdoms"].has(owner):
		# Les raids bots prennent les exploitations frontalières. Les sièges de cité subsistent.
		var world: World = worlds[old_owner]
		_clear_work(atlas, old_owner, atlas["tiles"][target]["city"], target)
		atlas["tiles"].erase(target)
		atlas["bot_tiles"][target] = owner
		world.sync_deposit_workers()
	else:
		return false
	return true


static func _return_defenders(atlas: Dictionary, world: World, seat: String, city: String, source: Dictionary) -> void:
	var wounded := 0
	for quantity in source.get("wounded", {}).values():
		wounded += int(quantity)
	_receive_residents(atlas, world, seat, city, wounded, true)
	Strategy.return_troops(world, {"survivors": source.get("survivors", {})})


static func _receive_residents(atlas: Dictionary, world: World, seat: String, city: String, count: int, wounded: bool) -> void:
	if city == atlas["seats"][seat]["capital"]:
		if wounded:
			world.receive_wounded(count)
		else:
			world.population += count
		atlas["cities"][city]["population"] = world.population
	else:
		var settlement: Dictionary = atlas["cities"][city]
		if wounded:
			world.receive_bourg_wounded(count, settlement, int(atlas["tiles"][city]["level"]))
		else:
			settlement["population"] = int(settlement["population"]) + count


static func _return_army(worlds: Dictionary, id: String, army: Dictionary) -> void:
	if worlds.has(army["owner"]):
		var world: World = worlds[army["owner"]]
		Strategy.return_troops(world, {"survivors": army["units"], "wounded": army.get("wounded", {})})
		Strategy.release_war_hero(world, army.get("hero", ""), id)


static func _clear_work(atlas: Dictionary, seat: String, city: String, target: String) -> void:
	var work: Dictionary = atlas["seats"][seat]["work"]
	if work.get(city, {}).get("tile") == target:
		work.erase(city)


static func _outbound_blocked(atlas: Dictionary, campaign: Dictionary, milliseconds: int) -> bool:
	if not atlas["seats"].has(campaign["lead"]) and not atlas["kingdoms"].has(campaign["lead"]):
		return true
	for trip: Dictionary in campaign["state"]["marches"]:
		var next := March.next_step_ms(trip)
		if next == 0 or next > milliseconds:
			continue
		var cell: String = trip["path"][int(trip["index"]) + 1]
		var owner := _owner(atlas, cell)
		var allowed: String = campaign["enemy"] if cell == campaign["target"] else ""
		if owner != allowed and not _allows_passage(atlas, trip["army"]["owner"], owner):
			return true
	return false


static func _moves(state: Dictionary) -> Array:
	var moves := []
	var status: String = state["status"]
	for group: String in ["marches", "retreats", "reinforcements"]:
		if (group == "marches" and status != "marching") or (group == "retreats" and status != "retreating") \
				or (group == "reinforcements" and status not in ["marching", "besieging"]):
			continue
		for i in state[group].size():
			var row: Dictionary = state[group][i]
			var trip: Dictionary = row["march"] if group == "reinforcements" else row
			if row["status"] == "marching" and trip["status"] == "marching":
				moves.append({"group": group, "index": i, "trip": trip})
	return moves


static func _next_blockade(atlas: Dictionary, state: Dictionary, at: int, elapsed: int) -> Dictionary:
	if Blockades.rows(atlas).is_empty():
		return {}
	var first := {}
	for moving: Dictionary in _moves(state):
		var trip: Dictionary = moving["trip"]
		var step := March.next_step_ms(trip)
		if step == 0 or step > elapsed or step >= int(first.get("step", elapsed + 1)):
			continue
		var cell: String = trip["path"][int(trip["index"]) + 1]
		if not Blockades.hostile(atlas, cell, trip["army"]["owner"], at).is_empty():
			first = {"group": moving["group"], "index": moving["index"], "cell": cell, "step": step}
	return first


static func _interrupted_trip(state: Dictionary, hold: Dictionary) -> Dictionary:
	var group: String = hold["group"]
	var row: Dictionary = state[group][int(hold["index"])]
	return row["march"] if group == "reinforcements" else row


static func _wait_for_blockade(atlas: Dictionary, worlds: Dictionary, id: String, campaign: Dictionary,
		at: int, seconds: int, events: Dictionary) -> bool:
	if not campaign.has("interrupted"):
		return false
	var state: Dictionary = campaign["state"]
	state["elapsed_ms"] = int(state["elapsed_ms"]) + seconds * 1000
	for moving: Dictionary in _moves(state):
		var trip: Dictionary = moving["trip"]
		trip["started_at_ms"] = int(trip["started_at_ms"]) + seconds * 1000
	_try_interception(atlas, worlds, id, campaign, at, events)
	return true


static func _try_interception(atlas: Dictionary, worlds: Dictionary, id: String, campaign: Dictionary,
		at: int, events: Dictionary) -> void:
	var hold: Dictionary = campaign["interrupted"]
	if not hold.get("fight", "").is_empty():
		return
	var trip := _interrupted_trip(campaign["state"], hold)
	var army: Dictionary = trip["army"]
	var row := Blockades.hostile(atlas, hold["cell"], army["owner"], at)
	if row.is_empty():
		campaign.erase("interrupted")
	elif row.has("fight") and campaign.has("blockade_fight"):
		# Une bataille de blocus ne peut pas attendre les renforts d’une autre bataille déjà engagée.
		_resume_interception(atlas, campaign, {}, false, at, worlds)
	elif not row.has("fight"):
		var fight := engage_blockade(atlas, worlds, hold["cell"], army, {"campaign": id}, at, events)
		if fight.is_empty():
			_resume_interception(atlas, campaign, {}, false, at)
		else:
			hold["fight"] = fight


## Une armée ou une escorte reste au bord de la case jusqu'à l'issue de ce combat.
static func engage_blockade(atlas: Dictionary, worlds: Dictionary, cell: String, army: Dictionary,
		origin: Dictionary, at: int, events: Dictionary) -> String:
	var row := Blockades.hostile(atlas, cell, army["owner"], at)
	if row.is_empty() or row.has("fight"):
		return ""
	var defender: Dictionary = row["army"].duplicate(true)
	var enemy: String = defender["owner"]
	defender["allies"] = _defender_allies(atlas, enemy)
	var home: World = worlds.get(enemy)
	if home != null:
		defender["context"] = Strategy.combat_context(home, "")
	if row["kind"] == "post":
		defender["fortifications"] = [{"flat": {"defense": Blockades.FORTIFICATION_DEFENSE}}]
	var attacker := army.merged({"allies": _march_allies(atlas, army["owner"])}, true)
	var terrain := Map.terrain(Map.coordinates(cell), Map.profile_of(atlas))
	var tiles := {cell: {"terrain": terrain, "owner": enemy, "defender": defender}}
	var trip := March.begin([cell], attacker, func(_id: String) -> int: return 1, at * 1000)
	var state := _begin_campaign(tiles, [trip], at)
	if state.is_empty():
		return ""
	state["blockade_fight"] = true
	Siege.open_siege(state, tiles)
	var id := _allocate_id(atlas)
	var campaign := {"target": cell, "enemy": enemy, "lead": army["owner"], "invited": "",
		"state": state, "finished_at": 0, "blockade_fight": origin}
	atlas["wars"][id] = campaign
	row["fight"] = id
	_record(worlds, id, campaign, "Blocus attaqué", at, events)
	return id


static func _advance_blockade_fight(atlas: Dictionary, worlds: Dictionary, id: String, campaign: Dictionary,
		at: int, seconds: int, events: Dictionary) -> void:
	var state: Dictionary = campaign["state"]
	if _wait_for_blockade(atlas, worlds, id, campaign, at, seconds, events):
		return
	var had_joined := _joined_count(state)
	var gate := _next_blockade(atlas, state, at, seconds * 1000)
	if gate.is_empty():
		Siege.advance(state, seconds)
	else:
		Siege.advance(state, maxi(0, int(gate["step"]) - 1) / 1000.0)
		if state["status"] == "besieging":
			campaign["interrupted"] = gate
			_try_interception(atlas, worlds, id, campaign, at, events)
			return
	if _joined_count(state) > had_joined:
		_record(worlds, id, campaign, "Renforts arrivés", at, events)
	if state["result"].is_empty():
		return
	var meta: Dictionary = campaign["blockade_fight"]
	var report := Siege.battle_report(state)
	var won: bool = report["winner"] == "attacker"
	var defender: String = campaign["enemy"]
	var lead: String = campaign["lead"]
	var cell: String = campaign["target"]
	var row: Dictionary = Blockades.rows(atlas)[cell]
	var defence: Dictionary = report["forces"]["defender"]["sources"].get(defender, {})
	var offence: Dictionary = report["forces"]["attacker"]["sources"].get(lead, {})
	row.erase("fight")
	row["army"]["units"] = defence.get("survivors", {})
	var home: World = worlds.get(defender)
	if home != null:
		home.receive_wounded(ArmyUnits.count(defence.get("wounded", {})))
	if won or (row["kind"] == "troops" and ArmyUnits.count(row["army"]["units"]) == 0):
		Blockades.remove(atlas, worlds, cell, at, events)
	var parent: Dictionary = atlas["wars"].get(meta.get("campaign", ""), {})
	if not parent.is_empty():
		_resume_interception(atlas, parent, offence, won, at, worlds)
	meta["settled"] = true
	_settle_blockade_reinforcements(worlds, id, state, report, defender, at)
	_award_heroes(worlds, campaign, at, events)
	var winner := lead if won else (defender if report["winner"] == "defender" else "")
	Diplomacy.note_battle(atlas, lead, defender, winner, at)
	if not won:
		_record(worlds, id, campaign, "Le blocus tient", at, events)
	if state["status"] == "finished":
		campaign["finished_at"] = at


static func _settle_blockade_reinforcements(worlds: Dictionary, id: String, state: Dictionary,
		report: Dictionary, defender: String, at: int) -> void:
	var returned := {}
	for order: Dictionary in state["reinforcements"]:
		var trip: Dictionary = order["march"]
		var seat: String = trip["army"]["owner"]
		var side: String = order.get("side", "defender")
		if seat == defender or returned.has(seat) or order["status"] != "joined":
			continue
		returned[seat] = true
		var source: Dictionary = report["forces"][side]["sources"].get(seat, {})
		var army: Dictionary = trip["army"].merged({"units": source.get("survivors", {}),
			"wounded": source.get("wounded", {})}, true)
		state["retreats"].append(March.return_from(trip, army, at * 1000))
	for trip: Dictionary in state["retreats"]:
		if trip["status"] == "arrived":
			_return_army(worlds, id, trip["army"])
			trip["credited"] = true
	Siege._update_return_status(state)


static func _resume_interception(atlas: Dictionary, campaign: Dictionary, source: Dictionary, won: bool,
		at: int, worlds := {}) -> void:
	var hold: Dictionary = campaign["interrupted"]
	var state: Dictionary = campaign["state"]
	var trip := _interrupted_trip(state, hold)
	var army: Dictionary = trip["army"]
	var units: Dictionary = source.get("survivors", army["units"])
	var wounds: Dictionary = army.get("wounded", {})
	for unit: String in source.get("wounded", {}):
		wounds[unit] = int(wounds.get(unit, 0)) + int(source["wounded"][unit])
	army["units"] = units
	army["wounded"] = wounds
	campaign.erase("interrupted")
	if hold["group"] == "marches":
		var previous: Dictionary = state["contingents"][int(hold["index"])]
		state["contingents"][int(hold["index"])] = previous.merged(army, true)
		if not won or ArmyUnits.count(units) == 0:
			# Le règlement normal remboursera, le cas échéant, la sortie vers un repaire.
			campaign["blockade_recall"] = true
	elif hold["group"] == "reinforcements":
		if worlds.has(army["owner"]):
			worlds[army["owner"]].receive_wounded(ArmyUnits.count(wounds))
			army.erase("wounded")
		if not won or ArmyUnits.count(units) == 0:
			state["reinforcements"][int(hold["index"])]["status"] = "blocked"
	elif hold["group"] == "retreats" and not won:
		var home := _trip(_battlefield(atlas), atlas, March.position(trip), army["home_city"], army, at, false, true)
		if home.is_empty():
			trip["status"] = "waiting"
			trip["retry_at"] = at + RETURN_RETRY_SECONDS
		else:
			trip.clear()
			trip.merge(home)


## Une armée traverse ses terres, les cases libres, les terres des nations de son camp et celles de
## l’autre siège tant qu’ils ne sont pas en guerre (diplomacy.gd). Jamais les terres d’un ennemi.
static func _allows_passage(atlas: Dictionary, seat: String, owner: String) -> bool:
	if owner.is_empty() or owner == seat:
		return true
	if not Diplomacy.is_nation(atlas, owner) or not Diplomacy.is_nation(atlas, seat) or Diplomacy.opposed(atlas, seat, owner):
		return false
	return (atlas["seats"].has(seat) and atlas["seats"].has(owner)) or owner in Diplomacy.camp_allies(atlas, seat)


## Attaques des cités du jeu, au tour quotidien : mêmes règles que les joueurs (guerre, 2026-12-07). Seules
## les cités humaines attaquent (Bots.is_raider) : la case de joueur la plus menacée à Bots.HUMAN_RAID_REACH
## pas de leurs terres, jamais celle d’un siège épargné (Académie sous le seuil, retard, répit après une
## attaque, famine, terres instables). La décision d’attaquer devient une déclaration de guerre (préavis de
## 12 h, diplomacy.gd) ; l’armée part à la fin du préavis (launch_bot_attacks). Une cité déjà en guerre
## effective contre ce siège attaque tout de suite. La fréquence reste celle des raids d’avant
## (Bots.can_raid, RAID_COOLDOWN). Puis le conseil de paix des cités (Diplomacy.bot_peace).
static func launch_bot_raids(atlas: Dictionary, worlds: Dictionary, at: int, events: Dictionary) -> void:
	var capitals: Array = atlas["kingdoms"].keys()
	capitals.sort()
	var strength := {}
	var spared := {}
	for seat: String in worlds:
		strength[seat] = worlds[seat].production_rates(true)
		spared[seat] = not Bots.spared_reason(atlas, worlds, seat, at).is_empty()
	var map_tiles := _battlefield(atlas)
	for capital: String in capitals:
		var bot: Dictionary = atlas["kingdoms"][capital]
		if not Bots.is_raider(bot) or at < int(bot.get("raid_again_at", 0)) or not Diplomacy.plan_of(atlas, capital).is_empty():
			continue
		var choice := _raid_target(atlas, capital, bot, map_tiles, strength,
			func(seat: String) -> bool: return not spared.get(seat, true))
		if choice.is_empty() or not Bots.can_raid(bot, capital, at, float(choice["danger"])):
			continue
		var seat: String = map_tiles[choice["target"]]["owner"]
		var war := Diplomacy.at_war(atlas, capital, seat, at)
		if not war and not Diplomacy.opposed(atlas, capital, seat) \
				and not Diplomacy.declare_blocker(atlas, capital, seat).is_empty():
			continue
		bot["raid_again_at"] = at + Bots.RAID_COOLDOWN
		Bots.note_raid(atlas, seat, at)
		if war:
			_launch_raid(atlas, worlds, capital, choice, map_tiles, at, events)
		elif Diplomacy.opposed(atlas, capital, seat):
			Diplomacy.set_plan(atlas, capital, seat, Diplomacy.effective_at(atlas, capital, seat))
		else:
			var declared := Diplomacy.declare(atlas, capital, seat, at)
			Diplomacy.set_plan(atlas, capital, seat, int(declared["effective_at"]))
			Diplomacy.record_bot_declaration(atlas, worlds, capital, seat, at, events)
	Diplomacy.bot_peace(atlas, worlds, at, events)


## Fin du préavis d’une cité du jeu : son armée part au rythme normal des batailles contre la case la
## plus menacée du siège visé, si la guerre est toujours effective et le siège toujours attaquable (le
## répit compté depuis la déclaration ne l’arrête pas).
static func launch_bot_attacks(atlas: Dictionary, worlds: Dictionary, at: int, events: Dictionary) -> void:
	var plans: Dictionary = atlas.get(Diplomacy.KEY, {}).get("plans", {})
	var due: Array = plans.keys().filter(func(capital: String) -> bool: return int(plans[capital]["at"]) <= at)
	if due.is_empty():
		return
	due.sort()
	var map_tiles := _battlefield(atlas)
	for capital: String in due:
		var seat: String = plans[capital]["seat"]
		Diplomacy.clear_plan(atlas, capital)
		var bot: Dictionary = atlas["kingdoms"].get(capital, {})
		if bot.is_empty() or not worlds.has(seat) or not Diplomacy.at_war(atlas, capital, seat, at) \
				or Bots.spared_reason(atlas, worlds, seat, at) not in ["", "repit"]:
			continue
		var choice := _raid_target(atlas, capital, bot, map_tiles, {seat: worlds[seat].production_rates(true)},
			func(player: String) -> bool: return player == seat)
		if not choice.is_empty():
			_launch_raid(atlas, worlds, capital, choice, map_tiles, at, events)


## Case de joueur la plus menacée par une cité du jeu ; à menace égale, la plus proche de ses terres.
## eligible : les sièges visables. Renvoie {origin, target, danger}, vide sans cible.
static func _raid_target(atlas: Dictionary, capital: String, bot: Dictionary, map_tiles: Dictionary,
		strength: Dictionary, eligible: Callable) -> Dictionary:
	var plots: Array = atlas["tiles"].keys()
	plots.sort()
	var lands := Bots.lands_of(atlas, capital)
	var danger := 0.0
	var closest := Bots.HUMAN_RAID_REACH + 1
	var origin := ""
	var target := ""
	for cell: String in plots:
		if atlas["cities"].has(cell) or _busy_target(atlas, cell):
			continue
		var seat: String = map_tiles[cell]["owner"]
		if not strength.has(seat) or not eligible.call(seat):
			continue
		var threat := Bots.threat(bot, strength[seat], March.defenses(map_tiles, cell).size())
		if threat < danger:
			continue
		var nearest := ""
		var reach := Bots.HUMAN_RAID_REACH + 1
		for land: String in lands:
			var steps := Map.distance(Map.coordinates(land), Map.coordinates(cell))
			if steps < reach:
				nearest = land
				reach = steps
		if not nearest.is_empty() and (threat > danger or reach < closest):
			origin = nearest
			target = cell
			danger = threat
			closest = reach
	return {} if target.is_empty() else {"origin": origin, "target": target, "danger": danger}


static func _launch_raid(atlas: Dictionary, worlds: Dictionary, capital: String, choice: Dictionary,
		map_tiles: Dictionary, at: int, events: Dictionary) -> void:
	var bot: Dictionary = atlas["kingdoms"][capital]
	var origin: String = choice["origin"]
	var target: String = choice["target"]
	var army := {"owner": capital, "home_city": capital, "units": Bots.raid_force(bot),
		"allies": Diplomacy.camp_allies(atlas, capital)}
	var trip := {}
	if Map.distance(Map.coordinates(origin), Map.coordinates(target)) == 1:
		var cost := func(cell: String) -> int: return March.tile_seconds(map_tiles, cell)
		trip = March.begin([origin, target], army, cost, at * 1000)
	else:
		trip = _trip(map_tiles, atlas, origin, target, army, at, true, true)
		if trip.is_empty():
			trip = _trip(map_tiles, atlas, origin, target, army, at)
	if trip.is_empty():
		return
	var state := _begin_campaign(map_tiles, [trip], at)
	if state.is_empty():
		return
	var id := _allocate_id(atlas)
	var campaign := {"target": target, "enemy": map_tiles[target]["owner"], "lead": capital,
		"invited": "", "state": state, "finished_at": 0}
	atlas["wars"][id] = campaign
	_record(worlds, id, campaign, "Départ d’une armée bot", at, events)


## Les villes proches des combats choisissent d'abord une case empruntée par un ennemi.
static func plan_bot_blockades(atlas: Dictionary, worlds: Dictionary, at: int, events: Dictionary) -> void:
	var posts := Blockades.rows(atlas)
	var routes: Dictionary = atlas.get("commerce", {}).get("routes", {})
	var castles: Array = atlas["kingdoms"].keys()
	castles.sort()
	for capital: String in castles:
		var bot: Dictionary = atlas["kingdoms"][capital]
		var held := posts.keys().filter(func(cell: String) -> bool: return posts[cell]["army"]["owner"] == capital)
		var enemies := Diplomacy.enemies(atlas, capital, at)
		if enemies.is_empty():
			for cell: String in held:
				if not posts[cell].has("fight"):
					Blockades.remove(atlas, worlds, cell, at, events)
			continue
		if not held.is_empty() or at < int(bot.get("blockade_again_at", 0)):
			continue
		var chance := Blockades.BOT_HUMAN_CHANCE if Bots.is_raider(bot) else Blockades.BOT_OTHER_CHANCE
		if posmod(hash([capital, floori(at / float(Diplomacy.DAY))]), 100) >= chance:
			continue
		var land := Bots.lands_of(atlas, capital)
		var best := ""
		var score := 0
		for cell: String in land:
			if not Blockades.post_blocker(atlas, capital, cell, at).is_empty():
				continue
			var useful := 0
			for route: Dictionary in routes.values():
				if enemies.has(route["owner"]) and cell in route["path"] \
						and not Diplomacy.at_war(atlas, route["owner"], Diplomacy.owner_of(atlas, route["market"]), at):
					useful += 10
			if useful == 0:
				for enemy: String in enemies:
					var destination := Diplomacy.capital_of(atlas, enemy)
					var distance := Map.distance(Map.coordinates(cell), Map.coordinates(destination))
					useful = maxi(useful, Bots.HUMAN_RAID_REACH + 2 - distance)
			if useful > score:
				score = useful
				best = cell
		var guards := mini(600, floori(int(Bots.garrison(bot).get("garde", 0)) / 4.0))
		var bank: Dictionary = atlas.get("commerce", {}).get("treasuries", {})
		if best.is_empty() or guards < ArmyUnits.COMPANY \
				or float(bank.get(capital, 0.0)) < Blockades.BOT_BUILD_ECUS + Blockades.DAILY_ECUS \
				or not Blockades.pay(atlas, worlds, capital, Blockades.BOT_BUILD_ECUS):
			continue
		Blockades.add(atlas, best, {"owner": capital, "home_city": capital, "units": {"garde": guards}}, "post", at)
		bot["blockade_again_at"] = at + Blockades.BOT_RETRY_DAYS * Diplomacy.DAY


static func production_effects(atlas: Dictionary) -> Dictionary:
	var effects := {}
	for campaign: Dictionary in atlas.get("wars", {}).values():
		var state: Dictionary = campaign["state"]
		var zone := Siege.zone_penalty(state)
		for tile: String in zone.get("tiles", []):
			if _owner(atlas, tile) == campaign["enemy"] and not effects.has(tile):
				effects[tile] = zone["production_multiplier"]
		for tile: String in Siege.attacked_tiles(state):
			effects[tile] = 0.0
	return effects


static func has_activity(atlas: Dictionary) -> bool:
	if not Blockades.rows(atlas).is_empty():
		return true
	var diplomacy: Dictionary = atlas.get(Diplomacy.KEY, {})
	if not diplomacy.get("plans", {}).is_empty() or not diplomacy.get("tributes", []).is_empty():
		return true
	return atlas.get("wars", {}).values().any(func(campaign: Dictionary) -> bool: return _status(campaign) != "finished")


## Échéances que l’iPhone connaît avant de passer en arrière-plan.
static func blockade_deadlines(atlas: Dictionary, seat: String, at: int) -> Array:
	var upcoming := []
	var posts := Blockades.rows(atlas)
	if posts.is_empty():
		return upcoming
	for cell: String in posts:
		var row: Dictionary = posts[cell]
		if row["kind"] == "post" and int(row["built_at"]) > at \
				and Diplomacy.at_war(atlas, seat, row["army"]["owner"], int(row["built_at"])):
			upcoming.append({"id": "pose." + cell, "title": "Blocus prévu contre vous", "cell": cell, "at": row["built_at"]})
	for id: String in atlas.get("wars", {}):
		var war: Dictionary = atlas["wars"][id]
		var status := _status(war)
		var state: Dictionary = war["state"]
		if status == "besieging" and war.has("blockade_fight") and seat in [war["lead"], war["enemy"]]:
			var simulation := state.duplicate(true)
			Siege.advance(simulation, float(state["battle_limit_ms"]) / 1000.0)
			if simulation["result"].get("winner") == "attacker":
				var due := at + ceili((int(simulation["elapsed_ms"]) - int(state["elapsed_ms"])) / 1000.0)
				upcoming.append({"id": "chute." + id, "title": "Blocus tombé", "cell": war["target"], "at": due})
		elif status in ["marching", "retreating"] and not war.has("interrupted"):
			for move: Dictionary in _moves(state):
				var trip: Dictionary = move["trip"]
				var due := at + ceili(March.next_step_ms(trip) / 1000.0)
				var cell: String = trip["path"][int(trip["index"]) + 1]
				var row := Blockades.hostile(atlas, cell, trip["army"]["owner"], due)
				if not row.is_empty() and seat in [trip["army"]["owner"], row["army"]["owner"]]:
					upcoming.append({"id": "attaque." + id, "title": "Blocus attaqué", "cell": cell, "at": due})
	return upcoming


## Ouverture d’une carte (solo ou vallée) : les campagnes au « rythme de siège » d’avant la guerre
## passent au rythme normal (Siege.convert_legacy_rhythm) et l’état diplomatique est préparé (les
## campagnes en cours entre nations reçoivent une guerre déjà effective, diplomacy.gd).
static func migrate(atlas: Dictionary) -> void:
	for campaign: Variant in atlas.get("wars", {}).values():
		if campaign is Dictionary and campaign.get("state") is Dictionary \
				and campaign["state"].get("status") in ["marching", "arrived", "besieging"]:
			Siege.convert_legacy_rhythm(campaign["state"])
	# La carte ne reçoit son état diplomatique qu’à la première déclaration, ou tout de suite si une
	# campagne entre nations est en cours (elle reçoit sa guerre, déjà effective).
	if Diplomacy.needs_adoption(atlas):
		Diplomacy.ensure(atlas)
	Diplomacy.normalize(atlas)


static func valid_save(atlas: Dictionary) -> bool:
	var wars: Variant = atlas.get("wars", {})
	var next: Variant = atlas.get("next_war_id", 1)
	var effects: Variant = atlas.get("war_effects", {})
	if not wars is Dictionary or not _whole(next, 1) or not effects is Dictionary \
			or not Diplomacy.valid_save(atlas) or not Blockades.valid_save(atlas):
		return false
	for tile in effects:
		if not tile is String or not Map.valid(tile) or effects[tile] not in [0.0, Siege.ZONE_PRODUCTION_MULTIPLIER]:
			return false
	for id in wars:
		if not id is String or not id.is_valid_int() or str(int(id)) != id or int(id) < 1 or int(id) >= int(next):
			return false
		var campaign: Variant = wars[id]
		if not campaign is Dictionary or not campaign.get("state") is Dictionary:
			return false
		for key in ["target", "enemy", "lead", "invited"]:
			if not campaign.get(key) is String:
				return false
		if not Map.valid(campaign["target"]) or not _whole(campaign.get("finished_at"), 0):
			return false
		if campaign.has("reward_reservations"):
			var reserved: Variant = campaign["reward_reservations"]
			if not reserved is Dictionary or campaign["target"] not in Map.raid_sites(Map.profile_of(atlas)):
				return false
			for seat in reserved:
				if seat not in ["1", "2"] or not reserved[seat] is bool:
					return false
		var state: Dictionary = campaign["state"]
		match _status(campaign):
			"invited":
				if not _whole(campaign.get("expires_at"), 1) or not _valid_army(campaign.get("army")):
					return false
			"finished":
				if not _whole(campaign["finished_at"], 1) or not state.get("result") is Dictionary:
					return false
				if not INVITATION_ENDS.has(state["result"].get("outcome")) and not _valid_campaign(state):
					return false
			"marching", "besieging", "retreating":
				if not _valid_campaign(state):
					return false
			_:
				return false
	return true


static func _valid_campaign(state: Dictionary) -> bool:
	for key in ["marches", "retreats", "reinforcements", "contingents", "zone_tiles"]:
		if not state.get(key) is Array:
			return false
	for key in ["tile", "defender", "battle", "result", "evacuation", "unopposed_partner"]:
		if not state.get(key) is Dictionary:
			return false
	if not state.get("target") is String or not Map.valid(state["target"]) \
			or not _whole(state.get("started_at"), 1) or not _whole(state.get("elapsed_ms"), 0) \
			or not _whole(state.get("battle_limit_ms"), 1) or not _whole(state.get("battle_time_factor", 1), 1) \
			or not _whole(state.get("siege_elapsed_ms"), 0) or state["marches"].size() > 2 \
			or state["marches"].size() != state["contingents"].size():
		return false
	if state["marches"].is_empty() and state.get("result", {}).get("outcome") != "recalled":
		return false
	for army in state["contingents"]:
		if not _valid_army(army):
			return false
	for trip in state["marches"] + state["retreats"]:
		if not _valid_trip(trip):
			return false
	for reinforcement in state["reinforcements"]:
		if not reinforcement is Dictionary or reinforcement.get("status") not in ["marching", "joined", "blocked", "recalled"] \
				or reinforcement.get("side", "defender") not in Battle.ROLES or not _valid_trip(reinforcement.get("march")):
			return false
	var battle: Dictionary = state["battle"]
	if battle.is_empty():
		return state["status"] != "besieging"
	if not battle.get("forces") is Dictionary or battle.get("status") not in ["active", "finished"] \
			or not _whole(battle.get("started_at"), 1) or not _whole(battle.get("elapsed_ms"), 0):
		return false
	for role in ["attacker", "defender"]:
		var force: Variant = battle["forces"].get(role)
		if not force is Dictionary or not force.get("sources") is Dictionary or not force.get("context") is Dictionary:
			return false
		for source in force["sources"].values():
			if not source is Dictionary:
				return false
			for key in ["initial", "reinforcements", "survivors", "wounded", "dead"]:
				if not source.get(key) is Dictionary:
					return false
	return true


static func _valid_trip(trip: Variant) -> bool:
	if not trip is Dictionary or not _valid_army(trip.get("army")) \
			or trip.get("status") not in ["marching", "arrived", "waiting"] \
			or not trip.get("path") is Array or not trip.get("step_ms") is Array \
			or not _whole(trip.get("index"), 0) or int(trip["index"]) >= trip["path"].size() \
			or trip["path"].size() != trip["step_ms"].size():
		return false
	for key in ["started_at_ms", "step_elapsed_ms", "elapsed_ms", "duration_ms"]:
		if not _whole(trip.get(key), 0):
			return false
	if trip["status"] != "arrived" and int(trip["index"]) + 1 >= trip["path"].size():
		return false
	if trip["status"] == "waiting" and not _whole(trip.get("retry_at"), 1):
		return false
	for index in trip["path"].size():
		if not trip["path"][index] is String or not Map.valid(trip["path"][index]) or not _whole(trip["step_ms"][index], 1):
			return false
	return true


static func _valid_army(army: Variant) -> bool:
	return army is Dictionary and army.get("owner") is String and army.get("home_city") is String \
		and Map.valid(army["home_city"]) and army.get("units") is Dictionary


static func _whole(value: Variant, minimum: int) -> bool:
	return World.valid_number(value) and value >= minimum and value <= 9_007_199_254_740_991 and int(value) == value


static func seat_view(atlas: Dictionary, seat: String) -> Dictionary:
	var result := {}
	for id: String in atlas.get("wars", {}):
		var campaign: Dictionary = atlas["wars"][id]
		var at := int(atlas["seats"].get(seat, {}).get("at", 0))
		var can_join_blockade := campaign.has("blockade_fight") and not can_reinforce(atlas, seat,
			campaign["lead"], campaign["enemy"], _status(campaign), at).is_empty()
		if not can_join_blockade and seat not in _observers(campaign, atlas["seats"]):
			continue
		var state: Dictionary = campaign["state"]
		var row := {"status": _status(campaign), "target": campaign["target"], "lead": campaign["lead"],
			"defender": campaign["enemy"], "invited": campaign["invited"], "marches": [],
			"reinforcements": [], "returns": [], "battle": Siege.battle_report(state),
			"attacked_tiles": Siege.attacked_tiles(state), "zone": Siege.zone_penalty(state),
			"result": state.get("result", {}), "evacuation": state.get("evacuation", {}),
			"finished_at": int(campaign["finished_at"])}
		if campaign.has("blockade_fight"):
			row["blockade_fight"] = true
		if campaign.has("interrupted"):
			row["interrupted"] = true
		var battle: Dictionary = state.get("battle", {})
		if row["status"] == "besieging" and not battle.is_empty() and state.has("battle_limit_ms"):
			# Fin au plus tard de la bataille : BATTLE_LIMIT_TURNS tours à son rythme.
			row["limit_at"] = int(battle["started_at"]) + ceili(int(state["battle_limit_ms"]) / 1000.0)
			# Première seconde de la guerre de zone (ZONE_AFTER_TURNS tours révolus).
			row["zone_at"] = int(battle["started_at"]) + floori(Siege._zone_after_ms(state) / 1000.0) + 1
		if row["status"] == "invited":
			row["expires_at"] = int(campaign["expires_at"])
			row["conquest_recipient"] = conquest_recipient(atlas, campaign["target"], campaign["lead"])
		for trip: Dictionary in state.get("marches", []):
			row["marches"].append(_trip_view(trip, seat))
		for reinforcement: Dictionary in state.get("reinforcements", []):
			var view := _trip_view(reinforcement["march"], seat)
			if reinforcement["status"] != "marching":
				view["status"] = reinforcement["status"]
			row["reinforcements"].append(view)
		for trip: Dictionary in state.get("retreats", []):
			row["returns"].append(_trip_view(trip, seat))
		result[id] = row
	return result


## Soldats d’un siège engagés dans les campagnes de la carte (P2 : sa capitale les nourrit) : armée qui
## attend un allié, contingents en marche, survivants et blessés d’un siège, renforts en route, retours.
static func soldiers_of(atlas: Dictionary, seat: String, offensive_only := false) -> int:
	return _campaign_troops(atlas, seat, offensive_only, -1) + _blockade_troops(atlas, seat, -1)


static func desert(atlas: Dictionary, seat: String, quantity: int) -> int:
	var gone := _campaign_troops(atlas, seat, false, quantity)
	return gone + _blockade_troops(atlas, seat, quantity - gone)


static func _blockade_troops(atlas: Dictionary, seat: String, quantity: int) -> int:
	var total := 0
	var cells := Blockades.rows(atlas).keys()
	cells.sort()
	for cell: String in cells:
		var row: Dictionary = Blockades.rows(atlas)[cell]
		var army: Dictionary = row["army"]
		if army["owner"] == seat and not row.has("fight"):
			total += _army_troops(army, "units", quantity - total)
	return total


static func _campaign_troops(atlas: Dictionary, seat: String, offensive_only: bool, quantity: int) -> int:
	var total := 0
	var wars: Dictionary = atlas.get("wars", {})
	var ids := wars.keys()
	if quantity >= 0:
		ids.sort()
	for id in ids:
		var campaign: Variant = wars[id]
		if not campaign is Dictionary:
			continue
		if offensive_only and campaign.get("lead") != seat \
				and not (campaign.has("blockade_fight") and campaign.get("enemy") == seat):
			continue
		var pending: Variant = campaign.get("army")
		if pending is Dictionary and pending.get("owner") == seat:
			total += _army_troops(pending, "units", quantity - total)
		var state: Variant = campaign.get("state")
		if not state is Dictionary:
			continue
		var status: String = str(state.get("status", "finished"))
		var hold: Dictionary = campaign.get("interrupted", {})
		var fighting: bool = not hold.get("fight", "").is_empty()
		var held: Dictionary = _interrupted_trip(state, hold) if fighting else {}
		if status in ["marching", "arrived"]:
			for army: Variant in state.get("contingents", []):
				if army is Dictionary and army.get("owner") == seat:
					if hold.get("group") == "marches" and held.get("army", {}).get("owner") == seat:
						if quantity < 0:
							total += _army_troops(army, "wounded", -1)
						continue
					var soldiers := _army_troops(army, "units", quantity - total)
					total += soldiers
					total += _army_troops(army, "wounded", quantity - total)
					if soldiers > 0 and quantity >= 0:
						# Une marche relue depuis JSON possède sa propre copie de l’effectif.
						for trip: Dictionary in Siege._outbound(state):
							if trip["army"]["owner"] == seat:
								trip["army"]["units"] = army["units"].duplicate()
		elif status == "besieging" and state.get("battle") is Dictionary:
			if quantity >= 0:
				total += Siege.Battle.desert(state["battle"], seat, quantity - total)
			else:
				for force: Variant in state["battle"].get("forces", {}).values():
					var source: Variant = force.get("sources", {}).get(seat) if force is Dictionary else null
					if source is Dictionary:
						total += ArmyUnits.count(source.get("survivors")) + ArmyUnits.count(source.get("wounded"))
		if status in ["marching", "arrived", "besieging"]:
			for order: Variant in state.get("reinforcements", []):
				if order is Dictionary and order.get("status") == "marching" and order.get("march") is Dictionary:
					if is_same(order["march"], held):
						continue
					var army: Variant = order["march"].get("army")
					if army is Dictionary and army.get("owner") == seat:
						total += _army_troops(army, "units", quantity - total)
		for retreat: Variant in state.get("retreats", []):
			var back: Variant = retreat.get("army") if retreat is Dictionary else null
			if back is Dictionary and retreat.get("status") in ["marching", "waiting"] and back.get("owner") == seat:
				if not is_same(retreat, held):
					total += _army_troops(back, "units", quantity - total)
				total += _army_troops(back, "wounded", quantity - total)
		if total == quantity:
			break
	return total


static func _army_troops(army: Dictionary, key: String, quantity: int) -> int:
	var units: Dictionary = army.get(key, {})
	return ArmyUnits.count(units) if quantity < 0 else ArmyUnits.remove(units, quantity)


static func _trip_view(trip: Dictionary, viewer: String) -> Dictionary:
	var army: Dictionary = trip["army"]
	var row := {"seat": army["owner"], "hero": army.get("hero", ""),
		"origin": trip["path"][0], "destination": trip["path"][-1], "position": March.position(trip),
		"path": trip["path"], "status": trip["status"], "arrival_at": _arrival(trip)}
	if viewer == army["owner"]:
		var index := int(trip["index"])
		var fraction := 0.0
		if index + 1 < trip["step_ms"].size():
			fraction = float(trip["step_elapsed_ms"]) / maxi(1, int(trip["step_ms"][index + 1]))
		var strength := 0
		for count in army["units"].values():
			strength += int(count)
		row["strength"] = strength
		row["fraction"] = fraction
	return row


static func _arrival(trip: Dictionary) -> int:
	return ceili((int(trip["started_at_ms"]) + int(trip["duration_ms"])) / 1000.0)


static func _trip(tiles: Dictionary, atlas: Dictionary, origin: String, target: String, army: Dictionary,
		at: int, assault := true, avoid_blockades := false) -> Dictionary:
	var profile := Map.profile_of(atlas)
	var blocks := Blockades.blocked_cells(atlas, army["owner"], at) if avoid_blockades else {}
	var cost := func(id: String) -> int:
		if id != origin and blocks.has(id):
			return 0
		var owner: String = tiles.get(id, {}).get("owner", "")
		if id != origin and not _allows_passage(atlas, army["owner"], owner) and (not assault or id != target):
			return 0
		return March.tile_seconds(tiles, id, Map.terrain(Map.coordinates(id), profile))
	return March.begin(March.find_path(origin, target, cost), army, cost, at * 1000)


## Toutes les campagnes, des joueurs comme des cités du jeu, suivent le rythme normal des batailles :
## la durée d’un tour dépend des soldats engagés (Battle.turn_seconds_for), BATTLE_LIMIT_TURNS tours au
## plus (war_siege.gd). Le « rythme de siège » à part des raids (×24, jusqu’à 72 h) n’existe plus.
static func _begin_campaign(tiles: Dictionary, trips: Array, at: int) -> Dictionary:
	var first: Dictionary = trips[0]
	var origin: String = first["path"][0]
	var target: String = first["path"][-1]
	var options := {"marches": trips, "battle_limit_ms": Siege.BATTLE_LIMIT_TURNS * Battle.BASE_TURN_MS,
		"company": ArmyUnits.COMPANY}
	if trips.size() == 2:
		return Siege.begin_joint(origin, target, first["army"], trips[1]["army"], tiles, at, options)
	return Siege.begin(origin, target, first["army"], tiles, at, options)


static func _battlefield(atlas: Dictionary, target := "") -> Dictionary:
	var profile := Map.profile_of(atlas)
	var tiles := {}
	for id: String in atlas["tiles"]:
		var tile: Dictionary = atlas["tiles"][id]
		tiles[id] = tile.merged({"owner": atlas["cities"][tile["city"]]["seat"],
			"terrain": Map.terrain(Map.coordinates(id), profile)}, true)
	for id: String in atlas["kingdoms"]:
		tiles[id] = _bot_tile(id, id, profile)
	for id: String in atlas["bot_tiles"]:
		tiles[id] = _bot_tile(id, atlas["bot_tiles"][id], profile)
	for id: String in Map.raid_sites(profile):
		if not tiles.has(id):
			var spec: Dictionary = Strategy.ENCOUNTERS[Map.lair_site(id, profile)]
			tiles[id] = {"owner": id, "kind": "lair", "terrain": Map.terrain(Map.coordinates(id), profile),
				"defender": {"units": spec["units"], "context": {"hero": spec.get("hero", "")}}}
	if not target.is_empty() and tiles.get(target, {}).get("kind") == "bot":
		tiles[target]["defender"] = {"units": Bots.garrison(atlas["kingdoms"].get(tiles[target]["owner"], {}))}
	return tiles


static func _bot_tile(id: String, capital: String, profile := "") -> Dictionary:
	return {"owner": capital, "city": capital, "kind": "bot", "terrain": Map.terrain(Map.coordinates(id), profile)}


static func _owner(atlas: Dictionary, id: String) -> String:
	if atlas["tiles"].has(id):
		return atlas["cities"][atlas["tiles"][id]["city"]]["seat"]
	if atlas["kingdoms"].has(id):
		return id
	return atlas["bot_tiles"].get(id, id if id in Map.raid_sites(Map.profile_of(atlas)) else "")


static func _joined_count(state: Dictionary) -> int:
	return state["reinforcements"].filter(func(order: Dictionary) -> bool: return order["status"] == "joined").size()


static func _busy_target(atlas: Dictionary, id: String) -> bool:
	for campaign: Dictionary in atlas.get("wars", {}).values():
		if campaign["target"] == id and not campaign.has("blockade_fight") \
				and _status(campaign) in ["invited", "marching", "besieging"]:
			return true
	return false


static func _status(campaign: Dictionary) -> String:
	return "missing" if campaign.is_empty() else campaign["state"].get("status", "invited")


static func _allocate_id(atlas: Dictionary) -> String:
	if not atlas.has("wars"):
		atlas["wars"] = {}
	var next := int(atlas.get("next_war_id", 1))
	atlas["next_war_id"] = next + 1
	return str(next)


static func _prune(wars: Dictionary) -> void:
	var finished := wars.keys().filter(func(id: String) -> bool: return _status(wars[id]) == "finished")
	if finished.size() <= HISTORY_LIMIT:
		return
	finished.sort_custom(func(a: String, b: String) -> bool:
		var left := int(wars[a]["finished_at"])
		var right := int(wars[b]["finished_at"])
		return left < right if left != right else int(a) < int(b))
	for index in finished.size() - HISTORY_LIMIT:
		wars.erase(finished[index])


static func _observers(campaign: Dictionary, seats: Dictionary) -> Array:
	if seats.has(campaign["enemy"]):
		return seats.keys()
	var observers := [campaign["lead"], campaign["invited"]]
	# Un allié de camp qui renforce l’attaque suit la campagne.
	for order: Variant in campaign.get("state", {}).get("reinforcements", []):
		var owner: Variant = order.get("march", {}).get("army", {}).get("owner") if order is Dictionary else null
		if owner is String and seats.has(owner) and owner not in observers:
			observers.append(owner)
	return observers


static func _record(worlds: Dictionary, id: String, campaign: Dictionary, title: String, at: int,
		events := {}, fields := {}) -> void:
	var detail := Map.title(campaign["target"])
	for seat: String in _observers(campaign, worlds):
		if worlds.has(seat):
			var entry: Dictionary = worlds[seat].record("guerre", title, detail, at)
			entry["war_id"] = id
			entry.merge(fields)
			if events.has(seat):
				events[seat].append(entry)


static func _success(id: String, message: String, extra := {}) -> Dictionary:
	return {"ok": true, "message": message, "war_id": id}.merged(extra)


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "message": message}
