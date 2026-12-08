extends RefCounted
## L’état de guerre entre nations (règles de Kévin, séance du 2026-12-07).
##
## - Guerre ≠ bataille : une guerre est un ÉTAT entre nations (les sièges des joueurs « 1 » et « 2 » et
##   les cités du jeu, désignées par leur capitale). Elle ouvre et ferme des possibilités ; une bataille
##   (war_map.gd, war_siege.gd) est un combat précis à l’intérieur d’une guerre. Par défaut, tout le
##   monde est en paix : pas d’alliance imposée, les alliances naissent des camps.
## - Déclaration libre : une nation déclare la guerre à une autre sans l’accord de personne. Préavis de
##   NOTICE_SECONDS (12 h) : la guerre ne prend effet (attaques possibles) qu’après ; la nation visée est
##   prévenue tout de suite (Chronique, et notification locale à la fin du préavis, notifications.gd).
## - Deux camps : chaque guerre a un camp « a » et un camp « b », chacun mené par un chef (le premier
##   membre restant). Déclarer la guerre à une nation déjà en guerre, c’est rejoindre le camp opposé au
##   sien (la plus ancienne de ses guerres) et devenir l’ennemi de tout ce camp. Une nation n’est jamais
##   dans les deux camps d’une même guerre et ne déclare pas la guerre à un allié de camp.
## - Paix séparée (décision de Kévin du 2026-12-07) : chacun pour soi. Une nation propose la paix à une
##   nation du camp adverse ; si celle-ci accepte, la nation qui l’a proposée QUITTE la guerre, les autres
##   membres continuent. La guerre se termine quand un des deux camps est vide.
## - Capitulation = tribut (même séance) : quand la capitale d’un chef de camp tombe, la guerre se termine
##   et chaque nation du camp vaincu verse aux vainqueurs TRIBUTE_SHARE (20 %) de ses rentrées d’écus
##   pendant TRIBUTE_DAYS (5) jours, partagés entre les nations du camp vainqueur. Personne ne perd sa
##   cité. La capitale d’un simple membre qui tombe : ce membre capitule seul (il quitte la guerre et
##   verse le même tribut), la guerre continue pour les autres.
## - Le conseil des cités (bot_council.gd) utilise ces mêmes ordres et le même préavis.
##
## Points d’appui des tickets Blocus et Attrition : relation() (ami, ennemi, neutre) et
## friendly_territory() (la case est-elle à soi ou à une nation de son camp ?).
##
## L’état vit dans la carte (atlas[KEY]) : le solo et le serveur de vallée le calculent sur la même
## horloge (territory.gd, run_map_clock) et l’instantané de la vallée le transmet tel quel aux iPhone.

const Mind = preload("res://scripts/bot_mind.gd")
const Voice = preload("res://scripts/bot_voice.gd")

const DAY := 86_400
const KEY := "diplomacy"
const LETTERS_KEY := "bot_letters"
const LETTERS_LIMIT := 48
## Préavis entre la déclaration et l’effet de la guerre.
const NOTICE_SECONDS := 12 * 3600
## Capitulation : part des rentrées d’écus versée chaque jour, pendant TRIBUTE_DAYS jours.
const TRIBUTE_SHARE := 0.2
const TRIBUTE_DAYS := 5
## Un humain propose ou accepte la paix après ce nombre de jours sans bataille contre l’ennemi.
const BOT_PEACE_QUIET_DAYS := 4
## Guerres terminées gardées pour la Chronique et la fiche (les plus récentes).
const HISTORY_LIMIT := 12
## Ordres diplomatiques, passés par la commande « guerre » (war_map.gd, perform).
const ORDERS := ["declarer", "paix", "accepter", "refuser"]
## Relations entre deux nations (relation()).
const FRIEND := "ami"
const ENEMY := "ennemi"
const NEUTRAL := "neutre"
const SIDES := ["a", "b"]
## Factions qui ne cherchent jamais la guerre (bot_cities.gd, TRADING_FACTIONS).
const PEACEFUL_FACTIONS := ["aube", "cendres"]
## Subsides (écus) : prix pour une cité de rang I, puis supplément par rang et par adversaire net.
const SUBSIDY_PEACE_PEACEFUL := 500
const SUBSIDY_PEACE_HUMAN := 1800
const SUBSIDY_WAR_PEACEFUL := 3600
const SUBSIDY_WAR_HUMAN := 1000
const SUBSIDY_PER_RANK := 450
const SUBSIDY_CAMP_PRESSURE := 250
const SUBSIDY_MIN_PRICE := 250
const BOT_SUBSIDY_AMOUNT := 300
const BOT_SUBSIDY_RESERVE_PER_RANK := 2500


# --- État ---------------------------------------------------------------------------------------------

## Campagne en cours entre deux nations (une carte d’avant la diplomatie doit en recevoir la guerre).
static func needs_adoption(atlas: Dictionary) -> bool:
	if atlas.has(KEY):
		return false
	for campaign: Variant in atlas.get("wars", {}).values():
		if campaign is Dictionary and campaign.get("state") is Dictionary 				and str(campaign["state"].get("status", "invited")) not in ["finished", "retreating"] 				and is_nation(atlas, str(campaign.get("enemy", ""))) and is_nation(atlas, str(campaign.get("lead", ""))):
			return true
	return false


## Prépare atlas[KEY]. Une carte d’avant la diplomatie reçoit, pour chaque campagne en cours entre deux
## nations, une guerre déjà effective depuis le départ de l’armée (aucune troupe n’est perdue).
static func ensure(atlas: Dictionary) -> Dictionary:
	var state: Variant = atlas.get(KEY)
	if state is Dictionary:
		for key in ["wars", "plans"]:
			if not state.get(key) is Dictionary:
				state[key] = {}
		for key in ["tributes", "ended"]:
			if not state.get(key) is Array:
				state[key] = []
		if not _whole(state.get("next_id"), 1):
			state["next_id"] = 1
		return state
	state = {"wars": {}, "next_id": 1, "tributes": [], "plans": {}, "ended": []}
	atlas[KEY] = state
	_adopt_campaigns(atlas)
	return state


static func _adopt_campaigns(atlas: Dictionary) -> void:
	var ids: Array = atlas.get("wars", {}).keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return int(a) < int(b))
	for id: String in ids:
		var campaign: Variant = atlas["wars"][id]
		if not campaign is Dictionary or not campaign.get("state") is Dictionary:
			continue
		var status: String = str(campaign["state"].get("status", "invited"))
		if status in ["finished", "retreating"]:
			continue
		var enemy: String = str(campaign.get("enemy", ""))
		var lead: String = str(campaign.get("lead", ""))
		if not is_nation(atlas, enemy) or not is_nation(atlas, lead) or opposed(atlas, lead, enemy):
			continue
		var started := int(campaign["state"].get("started_at", campaign.get("expires_at", 0)))
		_declare(atlas, lead, enemy, started - NOTICE_SECONDS)
		for army: Variant in campaign["state"].get("contingents", []):
			var owner: String = str(army.get("owner", "")) if army is Dictionary else ""
			if owner != lead and is_nation(atlas, owner) and not opposed(atlas, owner, enemy):
				_declare(atlas, owner, enemy, started - NOTICE_SECONDS)


static func _state(atlas: Dictionary) -> Dictionary:
	var state: Variant = atlas.get(KEY)
	return state if state is Dictionary else {}


static func _wars(atlas: Dictionary) -> Dictionary:
	var wars: Variant = _state(atlas).get("wars")
	return wars if wars is Dictionary else {}


# --- Nations ------------------------------------------------------------------------------------------

## Un siège de joueur ou une cité du jeu (sa capitale).
static func is_nation(atlas: Dictionary, nation: String) -> bool:
	return atlas.get("seats", {}).has(nation) or atlas.get("kingdoms", {}).has(nation)


static func capital_of(atlas: Dictionary, nation: String) -> String:
	if atlas.get("seats", {}).has(nation):
		return str(atlas["seats"][nation].get("capital", ""))
	return nation if atlas.get("kingdoms", {}).has(nation) else ""


## Nation dont c’est la capitale (siège ou cité du jeu), vide sinon.
static func nation_of_capital(atlas: Dictionary, cell: String) -> String:
	if atlas.get("kingdoms", {}).has(cell):
		return cell
	for seat: String in atlas.get("seats", {}):
		if atlas["seats"][seat].get("capital") == cell:
			return seat
	return ""


static func name_of(atlas: Dictionary, nation: String) -> String:
	if atlas.get("kingdoms", {}).has(nation):
		return str(atlas["kingdoms"][nation].get("name", nation))
	var capital := capital_of(atlas, nation)
	return str(atlas.get("cities", {}).get(capital, {}).get("name", "la cité " + nation))


## Propriétaire d’une case : siège, capitale d’une cité du jeu, repaire (son identifiant) ou vide.
static func owner_of(atlas: Dictionary, cell: String) -> String:
	if atlas.get("tiles", {}).has(cell):
		return str(atlas["cities"][atlas["tiles"][cell]["city"]]["seat"])
	if atlas.get("kingdoms", {}).has(cell):
		return cell
	return str(atlas.get("bot_tiles", {}).get(cell, ""))


# --- Relations (points d’appui des tickets Blocus et Attrition) ----------------------------------------

## Guerre (déclarée ou effective) où a et b sont dans des camps opposés, vide sinon.
static func war_between(atlas: Dictionary, a: String, b: String) -> String:
	if a == b:
		return ""
	# Appelée à chaque case d’un calcul de trajet : pas de tri, la plus ancienne guerre l’emporte.
	var found := ""
	var wars := _wars(atlas)
	for id: String in wars:
		var members: Dictionary = wars[id]["members"]
		if members.has(a) and members.has(b) and members[a]["side"] != members[b]["side"] 				and (found.is_empty() or int(id) < int(found)):
			found = id
	return found


## Instant où la guerre entre a et b prend effet (la plus tardive des deux entrées), -1 sans guerre.
static func effective_at(atlas: Dictionary, a: String, b: String) -> int:
	var id := war_between(atlas, a, b)
	if id.is_empty():
		return -1
	var members: Dictionary = _wars(atlas)[id]["members"]
	return maxi(int(members[a]["effective_at"]), int(members[b]["effective_at"]))


## Ces deux nations sont-elles amies, ennemies ou neutres à l’instant at ?
## Ami : la même nation, ou le même camp d’une guerre. Ennemi : camps opposés d’une guerre effective
## (préavis écoulé). Neutre : le reste, y compris pendant le préavis (declared() le distingue).
## L’inimitié prime : deux nations ennemies dans une guerre restent ennemies même alliées dans une autre.
static func relation(atlas: Dictionary, a: String, b: String, at: int) -> String:
	if a == b:
		return FRIEND
	var due := effective_at(atlas, a, b)
	if due >= 0 and at >= due:
		return ENEMY
	if due < 0:
		for war: Dictionary in _wars(atlas).values():
			var members: Dictionary = war["members"]
			if members.has(a) and members.has(b) and members[a]["side"] == members[b]["side"]:
				return FRIEND
	return NEUTRAL


static func at_war(atlas: Dictionary, a: String, b: String, at: int) -> bool:
	return relation(atlas, a, b, at) == ENEMY


## Guerre déclarée entre a et b, que le préavis soit écoulé ou non.
static func opposed(atlas: Dictionary, a: String, b: String) -> bool:
	return not war_between(atlas, a, b).is_empty()


## Guerre déclarée dont le préavis court encore.
static func declared(atlas: Dictionary, a: String, b: String, at: int) -> bool:
	var due := effective_at(atlas, a, b)
	return due >= 0 and at < due


## Cette case est-elle en territoire ami de nation : la sienne, ou celle d’une nation de son camp ?
static func friendly_territory(atlas: Dictionary, nation: String, cell: String, at: int) -> bool:
	var owner := owner_of(atlas, cell)
	return not owner.is_empty() and is_nation(atlas, owner) and relation(atlas, nation, owner, at) == FRIEND


## Nations du même camp que nation, dans toutes ses guerres (sans elle-même).
static func camp_allies(atlas: Dictionary, nation: String) -> Array:
	var result := []
	for war: Dictionary in _wars(atlas).values():
		var members: Dictionary = war["members"]
		if not members.has(nation):
			continue
		for other: String in members:
			if other != nation and members[other]["side"] == members[nation]["side"] and other not in result \
					and not opposed(atlas, nation, other):
				result.append(other)
	result.sort()
	return result


## Nations en guerre effective contre nation : {nation: true}.
static func enemies(atlas: Dictionary, nation: String, at: int) -> Dictionary:
	var result := {}
	for war: Dictionary in _wars(atlas).values():
		var members: Dictionary = war["members"]
		if not members.has(nation):
			continue
		for other: String in members:
			if members[other]["side"] != members[nation]["side"] \
					and at >= maxi(int(members[other]["effective_at"]), int(members[nation]["effective_at"])):
				result[other] = true
	return result


## Guerres de nation : [{id, side, war}], de la plus ancienne à la plus récente.
static func wars_of(atlas: Dictionary, nation: String) -> Array:
	var result := []
	var wars := _wars(atlas)
	for id: String in _sorted(wars.keys()):
		if wars[id]["members"].has(nation):
			result.append({"id": id, "side": wars[id]["members"][nation]["side"], "war": wars[id]})
	return result


## Guerres du monde, y compris les déclarations dont le préavis court encore.
static func world_wars(atlas: Dictionary) -> Dictionary:
	return _wars(atlas)


static func side_of(war: Dictionary, side: String) -> Array:
	var members: Dictionary = war["members"]
	return members.keys().filter(func(nation: String) -> bool: return members[nation]["side"] == side)


static func leader_of(war: Dictionary, side: String) -> String:
	var members := side_of(war, side)
	return members[0] if not members.is_empty() else ""


static func other_side(side: String) -> String:
	return "b" if side == "a" else "a"


# --- Déclaration --------------------------------------------------------------------------------------

## Raison qui empêche from de déclarer la guerre à to, vide s’il le peut.
static func declare_blocker(atlas: Dictionary, from: String, to: String) -> String:
	if not is_nation(atlas, from) or not is_nation(atlas, to):
		return "Cette nation n’existe pas."
	if from == to:
		return "Une nation ne se déclare pas la guerre."
	if opposed(atlas, from, to):
		return "Vous êtes déjà en guerre contre %s." % name_of(atlas, to)
	if to in camp_allies(atlas, from):
		return "%s combat dans votre camp." % name_of(atlas, to)
	var joined := _joined_war(atlas, to)
	if not joined.is_empty():
		var war: Dictionary = _wars(atlas)[joined]
		if war["members"].has(from):
			return "Vous êtes déjà dans cette guerre, dans le camp de %s." % name_of(atlas, to)
	return ""


## Déclare la guerre : une nouvelle guerre, ou l’entrée dans le camp opposé de la plus ancienne guerre
## de la nation visée. Renvoie {ok, message, diplomacy_war, effective_at, joined}.
static func declare(atlas: Dictionary, from: String, to: String, at: int) -> Dictionary:
	ensure(atlas)
	var blocker := declare_blocker(atlas, from, to)
	if not blocker.is_empty():
		return _failure(blocker)
	return _declare(atlas, from, to, at)


static func _declare(atlas: Dictionary, from: String, to: String, at: int) -> Dictionary:
	var state := ensure(atlas)
	var due := at + NOTICE_SECONDS
	var id := _joined_war(atlas, to)
	var joined := not id.is_empty()
	if joined:
		var war: Dictionary = state["wars"][id]
		war["members"][from] = {"side": other_side(war["members"][to]["side"]), "declared_at": at, "effective_at": due}
	else:
		id = str(int(state["next_id"]))
		state["next_id"] = int(state["next_id"]) + 1
		state["wars"][id] = {"started_at": at, "offers": {}, "battles": {}, "members": {
			from: {"side": "a", "declared_at": at, "effective_at": due},
			to: {"side": "b", "declared_at": at, "effective_at": due}}}
	var members: Dictionary = state["wars"][id]["members"]
	members[from]["initiated"] = true
	var friends := side_of(state["wars"][id], members[from]["side"])
	for friend: String in friends:
		Mind.remember_ally(atlas, from, friend, at)
		Mind.remember_ally(atlas, friend, from, at)
	for foe: String in side_of(state["wars"][id], other_side(members[from]["side"])):
		var betrayed := former_ally(atlas, from, foe) or former_ally(atlas, foe, from)
		Mind.note(atlas, foe, from, "betrayal" if betrayed else "declaration", at)
	var message := "Guerre déclarée à %s. Préavis de 12 h : les attaques seront possibles ensuite." % name_of(atlas, to)
	if joined:
		message = "Vous entrez dans la guerre contre %s et son camp. Préavis de 12 h." % name_of(atlas, to)
	return {"ok": true, "message": message, "diplomacy_war": id, "effective_at": due, "joined": joined}


## La plus ancienne guerre de nation, vide si elle est en paix.
static func _joined_war(atlas: Dictionary, nation: String) -> String:
	var found := ""
	var wars := _wars(atlas)
	for id: String in wars:
		if wars[id]["members"].has(nation) and (found.is_empty() or int(id) < int(found)):
			found = id
	return found


# --- Paix séparée -------------------------------------------------------------------------------------

## Propose la paix à une nation du camp adverse. Si elle accepte, from quitte la guerre.
static func propose_peace(atlas: Dictionary, from: String, to: String, at: int) -> Dictionary:
	var id := war_between(atlas, from, to)
	if id.is_empty():
		return _failure("Vous n’êtes pas en guerre contre %s." % name_of(atlas, to))
	var war: Dictionary = _wars(atlas)[id]
	if war["offers"].has(from):
		return _failure("Votre proposition de paix attend déjà la réponse de %s." % name_of(atlas, war["offers"][from]["to"]))
	war["offers"][from] = {"to": to, "at": at}
	return {"ok": true, "message": "Paix proposée à %s." % name_of(atlas, to), "diplomacy_war": id}


## accepter accepte la paix que proposer lui a offerte : proposer quitte la guerre.
static func accept_peace(atlas: Dictionary, accepter: String, proposer: String, at: int) -> Dictionary:
	var id := war_between(atlas, accepter, proposer)
	var war: Dictionary = _wars(atlas).get(id, {})
	if war.is_empty() or war["offers"].get(proposer, {}).get("to") != accepter:
		return _failure("Aucune proposition de paix de %s." % name_of(atlas, proposer))
	_leave(atlas, id, proposer, at, "paix")
	return {"ok": true, "message": "Paix conclue : %s quitte la guerre." % name_of(atlas, proposer), "diplomacy_war": id}


static func decline_peace(atlas: Dictionary, decliner: String, proposer: String) -> Dictionary:
	var id := war_between(atlas, decliner, proposer)
	var war: Dictionary = _wars(atlas).get(id, {})
	if war.is_empty() or war["offers"].get(proposer, {}).get("to") != decliner:
		return _failure("Aucune proposition de paix de %s." % name_of(atlas, proposer))
	war["offers"].erase(proposer)
	return {"ok": true, "message": "Proposition de paix refusée.", "diplomacy_war": id}


## Proposition de paix reçue par nation de la part de other, vide sinon.
static func offer_from(atlas: Dictionary, nation: String, other: String) -> Dictionary:
	var id := war_between(atlas, nation, other)
	if id.is_empty():
		return {}
	var offer: Dictionary = _wars(atlas)[id]["offers"].get(other, {})
	return offer if offer.get("to") == nation else {}


## Proposition de paix envoyée par nation à other, vide sinon.
static func offer_to(atlas: Dictionary, nation: String, other: String) -> Dictionary:
	return offer_from(atlas, other, nation)


## nation quitte la guerre id ; la guerre se termine quand un camp est vide.
static func _leave(atlas: Dictionary, id: String, nation: String, at: int, reason: String) -> void:
	var state := ensure(atlas)
	var war: Dictionary = state["wars"][id]
	var side: String = war["members"][nation]["side"]
	war["members"].erase(nation)
	war["offers"].erase(nation)
	for proposer: String in war["offers"].keys():
		if war["offers"][proposer]["to"] == nation:
			war["offers"].erase(proposer)
	war["battles"].erase(nation)
	_note_end(atlas, state, id, war, nation, side, at, reason)
	if side_of(war, "a").is_empty() or side_of(war, "b").is_empty():
		_end(atlas, id, at, reason)


static func _end(atlas: Dictionary, id: String, at: int, reason: String) -> void:
	var state := ensure(atlas)
	var war: Dictionary = state["wars"][id]
	state["wars"].erase(id)
	for nation: String in war["members"]:
		_note_end(atlas, state, id, war, nation, war["members"][nation]["side"], at, reason)


static func _note_end(atlas: Dictionary, state: Dictionary, id: String, war: Dictionary, nation: String, side: String, at: int,
		reason: String) -> void:
	var foes := side_of(war, other_side(side))
	for foe: String in foes:
		Mind.remember_peace(atlas, nation, foe, at)
		Mind.remember_peace(atlas, foe, nation, at)
	state["ended"].append({"war": id, "nation": nation, "against": foes, "at": at, "reason": reason})
	while state["ended"].size() > HISTORY_LIMIT * 4:
		state["ended"].pop_front()


## Dernière sortie de guerre de nation (paix, capitulation, fin de guerre), vide sinon.
static func last_peace(atlas: Dictionary, nation: String) -> Dictionary:
	var ended: Array = _state(atlas).get("ended", [])
	for index in range(ended.size() - 1, -1, -1):
		if ended[index]["nation"] == nation:
			return ended[index]
	return {}


# --- Batailles et capitulation -------------------------------------------------------------------------

## Une bataille entre nations vient de se terminer (war_map.gd) : la règle de paix des bots s’en sert.
## winner : la nation victorieuse, vide pour une bataille indécise.
static func note_battle(atlas: Dictionary, attacker: String, defender: String, winner: String, at: int) -> void:
	var id := war_between(atlas, attacker, defender)
	if id.is_empty():
		return
	var battles: Dictionary = _wars(atlas)[id]["battles"]
	battles[attacker] = {"at": at, "lost": winner == defender}
	battles[defender] = {"at": at, "lost": winner == attacker}


## La capitale de nation est tombée devant victor : si nation mène son camp, la guerre se termine et tout
## son camp verse le tribut au camp de victor ; sinon, nation capitule seule (elle quitte la guerre et
## verse le tribut). worlds : siège → cité, pour les rentrées d’écus. Renvoie les nations qui versent.
static func capitulate(atlas: Dictionary, worlds: Dictionary, nation: String, victor: String, at: int) -> Array:
	var id := war_between(atlas, nation, victor)
	if id.is_empty():
		return []
	var state := ensure(atlas)
	var war: Dictionary = state["wars"][id]
	var side: String = war["members"][nation]["side"]
	var winners := side_of(war, other_side(side))
	var losers := side_of(war, side) if leader_of(war, side) == nation else [nation]
	for payer: String in losers:
		_start_tribute(atlas, worlds, payer, winners, id, at)
	if losers.size() > 1 or side_of(war, side).size() == 1:
		_end(atlas, id, at, "capitulation")
	else:
		_leave(atlas, id, nation, at, "capitulation")
	return losers


static func _start_tribute(atlas: Dictionary, worlds: Dictionary, payer: String, receivers: Array, war: String,
		at: int) -> void:
	var total := roundi(TRIBUTE_SHARE * daily_income(atlas, worlds, payer) * TRIBUTE_DAYS)
	if total <= 0 or receivers.is_empty():
		return
	ensure(atlas)["tributes"].append({"payer": payer, "receivers": receivers.duplicate(), "war": war,
		"total": total, "paid": 0, "left": TRIBUTE_DAYS, "started_at": at, "next_at": at + DAY})


## Rentrées d’écus d’une nation sur un jour : production de la cité (Marché des Halles) et voyages de
## ses routes commerciales (gain d’un voyage rapporté à sa durée).
static func daily_income(atlas: Dictionary, worlds: Dictionary, nation: String) -> float:
	var income := 0.0
	var world: Variant = worlds.get(nation)
	if world != null:
		income += maxf(0.0, float(world.production_rates(true).get("ecus", 0.0))) * 24.0
	var routes: Variant = atlas.get("commerce", {}).get("routes", {})
	if routes is Dictionary:
		for route: Variant in routes.values():
			if not route is Dictionary or route.get("owner") != nation or route.get("status") != "running":
				continue
			var seconds := int(route.get("trip_due_at", 0)) - int(route.get("trip_started_at", 0))
			if seconds > 0:
				income += float(route.get("gain", 0)) * DAY / seconds
	return income


## Tributs où nation verse ou reçoit : [{payer, receivers, total, paid, left, next_at, remaining}].
static func tributes_of(atlas: Dictionary, nation: String) -> Array:
	var result := []
	for tribute: Dictionary in _state(atlas).get("tributes", []):
		if tribute["payer"] == nation or nation in tribute["receivers"]:
			var row := tribute.duplicate(true)
			row["remaining"] = maxi(0, int(tribute["total"]) - int(tribute["paid"]))
			result.append(row)
	return result


# --- Horloge ------------------------------------------------------------------------------------------

## Prochaine échéance diplomatique après from (versement d’un tribut, fin d’un préavis), bornée par limit.
static func next_boundary(atlas: Dictionary, from: int, limit: int) -> int:
	var next := limit
	var state := _state(atlas)
	for war: Dictionary in state.get("wars", {}).values():
		for member: Dictionary in war["members"].values():
			var due := int(member["effective_at"])
			if due > from:
				next = mini(next, due)
	for tribute: Dictionary in state.get("tributes", []):
		if int(tribute["next_at"]) > from:
			next = mini(next, int(tribute["next_at"]))
	for plan: Dictionary in state.get("plans", {}).values():
		if int(plan["at"]) > from:
			next = mini(next, int(plan["at"]))
	return next


## Verse les tributs échus jusqu’à at. Un versement = ce qui reste dû / jours restants, plafonné aux écus
## du payeur (jamais de ressource négative) ; ce qui manque est reporté, puis effacé au dernier jour.
static func advance(atlas: Dictionary, worlds: Dictionary, at: int, events: Dictionary) -> void:
	var state := _state(atlas)
	var tributes: Array = state.get("tributes", [])
	var index := 0
	while index < tributes.size():
		var tribute: Dictionary = tributes[index]
		while int(tribute["left"]) > 0 and int(tribute["next_at"]) <= at:
			_pay_installment(atlas, worlds, tribute, int(tribute["next_at"]), events)
		if int(tribute["left"]) <= 0:
			tributes.remove_at(index)
		else:
			index += 1


static func _pay_installment(atlas: Dictionary, worlds: Dictionary, tribute: Dictionary, due_at: int,
		events: Dictionary) -> void:
	var left := int(tribute["left"])
	var owed := ceili(float(int(tribute["total"]) - int(tribute["paid"])) / left)
	var payer: String = tribute["payer"]
	var paid := mini(owed, floori(_ecus(atlas, worlds, payer)))
	paid = maxi(0, paid)
	_add_ecus(atlas, worlds, payer, -paid)
	var receivers: Array = tribute["receivers"].filter(func(nation: String) -> bool: return is_nation(atlas, nation))
	var credits := {}
	if not receivers.is_empty():
		@warning_ignore("integer_division")
		var share := paid / receivers.size()
		for i in receivers.size():
			var nation: String = receivers[i]
			var before := _ecus(atlas, worlds, nation)
			_add_ecus(atlas, worlds, nation, share + (paid - share * receivers.size() if i == 0 else 0))
			credits[nation] = _ecus(atlas, worlds, nation) - before
	tribute["paid"] = int(tribute["paid"]) + paid
	tribute["left"] = left - 1
	tribute["next_at"] = due_at + DAY
	var detail := "%d écus versés à %s. %s" % [paid, ", ".join(receivers.map(func(n: String) -> String: return name_of(atlas, n))),
		"Dernier versement." if int(tribute["left"]) == 0 else "Encore %d jour%s." % [int(tribute["left"]), "s" if int(tribute["left"]) > 1 else ""]]
	if not receivers.is_empty():
		_notify(worlds, events, payer, "Tribut versé", detail, due_at, {"nation": receivers[0], "ecus": paid})
	for nation: String in receivers:
		_notify(worlds, events, nation, "Tribut reçu · " + name_of(atlas, payer),
			"%d écus du tribut de %s." % [floori(credits[nation] + 0.000001), name_of(atlas, payer)], due_at,
			{"nation": payer, "ecus": credits[nation]})


static func _ecus(atlas: Dictionary, worlds: Dictionary, nation: String) -> float:
	if worlds.has(nation):
		return maxf(0.0, float(worlds[nation].resources.get("ecus", 0.0)))
	if atlas.get("kingdoms", {}).has(nation):
		return maxf(0.0, float(_treasuries(atlas).get(nation, 0)))
	return 0.0


## Crédite ou débite des écus : la cité d’un siège (plafonnée à son entrepôt, comme une route), ou le
## trésor commercial d’une cité du jeu (commerce.gd, treasuries).
static func _add_ecus(atlas: Dictionary, worlds: Dictionary, nation: String, amount: int) -> void:
	if amount == 0:
		return
	if worlds.has(nation):
		var world = worlds[nation]
		var before := float(world.resources.get("ecus", 0.0))
		if amount > 0:
			world.resources["ecus"] = minf(before + amount, maxf(before, float(world.storage_capacity("ecus"))))
		else:
			world.resources["ecus"] = maxf(0.0, before + amount)
	elif atlas.get("kingdoms", {}).has(nation):
		var treasuries := _treasuries(atlas)
		treasuries[nation] = maxf(0.0, float(treasuries.get(nation, 0)) + amount)


static func _treasuries(atlas: Dictionary) -> Dictionary:
	# Même clé que commerce.gd (KEY, « treasuries ») : la diplomatie ne précharge pas le commerce.
	if not atlas.get("commerce") is Dictionary:
		atlas["commerce"] = {}
	if not atlas["commerce"].get("treasuries") is Dictionary:
		atlas["commerce"]["treasuries"] = {}
	return atlas["commerce"]["treasuries"]


# --- Bots ---------------------------------------------------------------------------------------------

## Attaque prévue d’une cité du jeu après son préavis : {seat, at}, vide sinon.
static func plan_of(atlas: Dictionary, capital: String) -> Dictionary:
	return _state(atlas).get("plans", {}).get(capital, {})


static func set_plan(atlas: Dictionary, capital: String, seat: String, at: int) -> void:
	ensure(atlas)["plans"][capital] = {"seat": seat, "at": at}


static func clear_plan(atlas: Dictionary, capital: String) -> void:
	_state(atlas).get("plans", {}).erase(capital)


## Ancien partenaire de camp, même après une paix séparée.
static func former_ally(atlas: Dictionary, nation: String, other: String) -> bool:
	return atlas.get("kingdoms", {}).get(nation, {}).get(Mind.KEY, {}).get("allies", {}).has(other)


static func offensive_wars(atlas: Dictionary, nation: String) -> int:
	var count := 0
	for row: Dictionary in wars_of(atlas, nation):
		var member: Dictionary = row["war"]["members"][nation]
		if member.get("initiated", _legacy_initiated(row["war"], nation)):
			count += 1
	return count


## Dans une ancienne guerre, seul le défenseur initial a été engagé d’office.
static func _legacy_initiated(war: Dictionary, nation: String) -> bool:
	var member: Dictionary = war["members"][nation]
	return member["side"] == "a" or leader_of(war, "b") != nation \
		or int(member["declared_at"]) > int(war["started_at"])


static func protected_player(worlds: Dictionary, nation: String) -> bool:
	return worlds.has(nation) and int(worlds[nation].building_level("academie")) < Mind.HUMAN_THREAT_ACADEMY


## Le prochain ordre « déclarer » vise tout le camp, y compris pendant le préavis.
static func declaration_foes(atlas: Dictionary, target: String) -> Array:
	var id := _joined_war(atlas, target)
	if id.is_empty():
		return [target]
	var war: Dictionary = _wars(atlas)[id]
	return side_of(war, war["members"][target]["side"])


static func bot_declare_blocker(atlas: Dictionary, capital: String, foe: String, at: int) -> String:
	var blocked := declare_blocker(atlas, capital, foe)
	if not blocked.is_empty():
		return blocked
	if offensive_wars(atlas, capital) >= Mind.OFFENSIVE_WAR_LIMIT:
		return "Cette cité mène déjà une guerre."
	var bot: Dictionary = atlas["kingdoms"][capital]
	for enemy: String in declaration_foes(atlas, foe):
		if enemy in camp_allies(atlas, capital) or opposed(atlas, capital, enemy):
			return "Cette cité combat déjà avec cette nation ou contre elle."
		if at < Mind.rearm_at(bot, enemy):
			return "Cette cité respecte encore le répit de la dernière paix."
		# Historique des sauvegardes d’avant la mémoire des relations.
		for ended: Dictionary in _state(atlas).get("ended", []):
			if ended["nation"] == capital and enemy in ended["against"] and at < int(ended["at"]) + Mind.PEACE_RESPITE:
				return "Cette cité respecte encore le répit de la dernière paix."
	return ""


## Un conflit calme ou une défaite facilite la paix.
static func bot_wants_peace(atlas: Dictionary, capital: String, foe: String, at: int) -> bool:
	var bot: Dictionary = atlas.get("kingdoms", {}).get(capital, {})
	if bot.is_empty():
		return false
	if bot.get("faction", "") in PEACEFUL_FACTIONS or float(bot.get("aggressiveness", 0.0)) <= 0.0:
		return true
	if plan_of(atlas, capital).get("seat") == foe:
		return false
	var id := war_between(atlas, capital, foe)
	if id.is_empty():
		return false
	var war: Dictionary = _wars(atlas)[id]
	var last: Dictionary = war["battles"].get(capital, {})
	if last.get("lost", false):
		return true
	var since := int(last.get("at", effective_at(atlas, capital, foe)))
	return at - since >= BOT_PEACE_QUIET_DAYS * DAY


static func clear_finished_plans(atlas: Dictionary, at: int) -> void:
	var plans: Dictionary = _state(atlas).get("plans", {})
	for capital: String in plans.keys():
		if not opposed(atlas, capital, plans[capital]["seat"]) and int(plans[capital]["at"]) <= at:
			plans.erase(capital)


# --- Subsides -----------------------------------------------------------------------------------------

## Prix de l’accord dans l’état actuel de la guerre. La déclaration suit la règle du camp opposé.
static func subsidy_quote(atlas: Dictionary, payer: String, recipient: String, purpose: String, foe := "", at := -1) -> Dictionary:
	var bot: Dictionary = atlas.get("kingdoms", {}).get(recipient, {})
	if bot.is_empty() or payer == recipient or not is_nation(atlas, payer):
		return _failure("Choisissez une autre cité du jeu.")
	var peaceful: bool = bot.get("faction", "") in PEACEFUL_FACTIONS
	var price := (clampi(int(bot.get("rank", 1)), 1, 5) - 1) * SUBSIDY_PER_RANK
	var id := war_between(atlas, payer, recipient)
	if purpose == "paix":
		if id.is_empty() or not foe.is_empty():
			return _failure("Cette cité n’est pas en guerre contre vous.")
		var war: Dictionary = _wars(atlas)[id]
		if plan_of(atlas, recipient).get("seat") == payer:
			return _failure("Cette cité refuse de négocier tant qu’elle prépare une attaque contre vous.")
		price += SUBSIDY_PEACE_PEACEFUL if peaceful else SUBSIDY_PEACE_HUMAN
		price += _camp_pressure(war, recipient)
	elif purpose == "guerre":
		id = war_between(atlas, payer, foe)
		if id.is_empty() or id != _joined_war(atlas, foe):
			return _failure("Cette déclaration ne rejoindrait pas votre camp dans cette guerre.")
		if opposed(atlas, payer, recipient):
			return _failure("Cette cité refuse de combattre à vos côtés tant qu’elle est en guerre contre vous.")
		var blocked := bot_declare_blocker(atlas, recipient, foe, maxi(int(atlas.get("bots_at", 0)), at))
		if not blocked.is_empty():
			return _failure(blocked)
		price += SUBSIDY_WAR_PEACEFUL if peaceful else SUBSIDY_WAR_HUMAN
		price += _camp_pressure(_wars(atlas)[id], foe)
	else:
		return _failure("Accord diplomatique inconnu.")
	return {"ok": true, "price": maxi(SUBSIDY_MIN_PRICE, price), "diplomacy_war": id}


static func _camp_pressure(war: Dictionary, nation: String) -> int:
	var side: String = war["members"][nation]["side"]
	return SUBSIDY_CAMP_PRESSURE * (side_of(war, side).size() - side_of(war, other_side(side)).size())


## ["don"|"paix"|"guerre", bénéficiaire, adversaire ou "", montant], validé avant toute écriture.
static func perform_subsidy(atlas: Dictionary, worlds: Dictionary, seat: String, args: Array) -> Dictionary:
	if (args.size() != 4 or not args[0] in ["don", "paix", "guerre"] or not args[1] is String
			or not args[2] is String or args[1].length() > 32 or args[2].length() > 32
			or not _whole(args[3], 1) or not worlds.has(seat) or args[1] == seat):
		return _failure("Ordre de subside invalide.")
	var recipient: String = args[1]
	var at := int(worlds[seat].now)
	var amount := int(args[3])
	if args[0] == "don":
		if not is_nation(atlas, recipient) or not args[2].is_empty():
			return _failure("Cette cité ne peut pas recevoir votre don.")
		return donate(atlas, worlds, seat, recipient, amount, at, {})
	var quote := subsidy_quote(atlas, seat, recipient, args[0], args[2], at)
	if not quote["ok"]:
		return quote
	if quote["price"] != amount:
		return _failure("Le prix a changé. Vérifiez le nouveau montant avant de payer.")
	if worlds[seat].available_stock("ecus") < amount:
		return _failure("Vous n’avez pas assez d’écus pour cet accord.")
	var name := name_of(atlas, recipient)
	var message := ""
	if args[0] == "paix":
		_leave(atlas, quote["diplomacy_war"], seat, at, "paix")
		record_separate_peace(atlas, worlds, seat, recipient, at, {})
		message = "%s accepte votre subside de %d écus : vous quittez la guerre." % [name, amount]
	else:
		if atlas["kingdoms"][recipient].get("faction") == "humains":
			for enemy: String in declaration_foes(atlas, args[2]):
				if protected_player(worlds, enemy):
					return _failure("Cette cité humaine refuse de combattre un siège avant l’Académie III.")
		var result := declare(atlas, recipient, args[2], at)
		if not result["ok"]:
			return result
		record_bot_declaration(atlas, worlds, recipient, args[2], at, {})
		message = "%s rejoint votre camp pour %d écus. Son préavis dure 12 h." % [name, amount]
	_add_ecus(atlas, worlds, seat, -amount)
	_add_ecus(atlas, worlds, recipient, amount)
	Mind.note(atlas, recipient, seat, "aid", at)
	speak(atlas, worlds, recipient, seat, "thanks", at, {}, amount)
	_notify(worlds, {}, seat, "Subside versé", message, at, {"nation": recipient})
	return {"ok": true, "message": message}


## Un don arrive d’un seul tenant, à la capitale, dans la limite de la place disponible.
static func donate(atlas: Dictionary, worlds: Dictionary, payer: String, recipient: String,
		amount: int, at: int, events: Dictionary) -> Dictionary:
	if amount <= 0 or payer == recipient or not is_nation(atlas, recipient) or not is_nation(atlas, payer):
		return _failure("Cette cité ne peut pas recevoir votre don.")
	var stock := float(worlds[payer].available_stock("ecus")) if worlds.has(payer) else _ecus(atlas, worlds, payer)
	if stock < amount:
		return _failure("Vous n’avez pas assez d’écus pour ce don.")
	if worlds.has(recipient) and _ecus(atlas, worlds, recipient) + amount > worlds[recipient].storage_capacity("ecus"):
		return _failure("L’entrepôt de cette cité n’a pas assez de place pour ce don.")
	_add_ecus(atlas, worlds, payer, -amount)
	_add_ecus(atlas, worlds, recipient, amount)
	Mind.note(atlas, recipient, payer, "aid", at)
	speak(atlas, worlds, recipient, payer, "thanks", at, events, amount)
	speak(atlas, worlds, payer, recipient, "gift", at, events, amount)
	var message := "%d écus donnés à %s." % [amount, name_of(atlas, recipient)]
	_notify(worlds, events, payer, "Subside versé", message, at, {"nation": recipient, "ecus": amount})
	_notify(worlds, events, recipient, "Subside reçu · " + name_of(atlas, payer),
		"%s vous donne %d écus." % [name_of(atlas, payer), amount], at, {"nation": payer, "ecus": amount})
	return {"ok": true, "message": message}


# --- Ordres des joueurs -------------------------------------------------------------------------------

## Ordres diplomatiques d’un siège (commande « guerre ») : [action, nation].
static func perform(atlas: Dictionary, worlds: Dictionary, seat: String, args: Array) -> Dictionary:
	if args.size() != 2 or not args[0] in ORDERS or not args[1] is String or args[1].length() > 32 \
			or not worlds.has(seat):
		return _failure("Ordre diplomatique invalide.")
	ensure(atlas)
	var other: String = args[1]
	if not is_nation(atlas, other) or other == seat:
		return _failure("Choisissez une autre nation.")
	var at := int(worlds[seat].now)
	var events := {}
	for player: String in worlds:
		events[player] = []
	var result := {}
	match args[0]:
		"declarer":
			result = declare(atlas, seat, other, at)
			if result["ok"]:
				_record_declaration(atlas, worlds, seat, other, result, at)
		"paix":
			result = propose_peace(atlas, seat, other, at)
			if result["ok"]:
				_notify(worlds, events, other, "Proposition de paix · " + name_of(atlas, seat),
					"%s vous propose la paix. Répondez dans Diplomatie." % name_of(atlas, seat), at, {"nation": seat})
				var bot: Dictionary = atlas.get("kingdoms", {}).get(other, {})
				# Une cité disposée à signer peut répondre sur-le-champ à une offre reçue.
				if not bot.is_empty() and bot_wants_peace(atlas, other, seat, at) \
						and Mind.relation(bot, seat, at) > -0.75:
					accept_peace(atlas, other, seat, at)
					record_separate_peace(atlas, worlds, seat, other, at, events)
					result["message"] = "%s accepte la paix : vous quittez la guerre." % name_of(atlas, other)
		"accepter":
			result = accept_peace(atlas, seat, other, at)
			if result["ok"]:
				record_separate_peace(atlas, worlds, other, seat, at, events)
		"refuser":
			result = decline_peace(atlas, seat, other)
	return result


static func _record_declaration(atlas: Dictionary, worlds: Dictionary, from: String, to: String,
		result: Dictionary, at: int) -> void:
	var events := {}
	var war: Dictionary = _wars(atlas)[result["diplomacy_war"]]
	var detail := "%s déclare la guerre à %s. Les attaques seront possibles dans 12 h." % [name_of(atlas, from), name_of(atlas, to)]
	for nation: String in war["members"]:
		if worlds.has(nation):
			_notify(worlds, events, nation, "Déclaration de guerre", detail, at,
				{"nation": to if war["members"][nation]["side"] == war["members"][from]["side"] else from})


## Déclaration d’une cité du jeu (war_map.gd) : la Chronique des sièges concernés.
static func record_bot_declaration(atlas: Dictionary, worlds: Dictionary, from: String, to: String, at: int,
		events: Dictionary) -> void:
	var detail := "%s déclare la guerre à %s. Ses armées pourront attaquer dans 12 h." % [name_of(atlas, from), name_of(atlas, to)]
	var id := war_between(atlas, from, to)
	var members: Dictionary = _wars(atlas).get(id, {}).get("members", {})
	for nation: String in members:
		if worlds.has(nation):
			if members[nation]["side"] != members[from]["side"]:
				speak(atlas, worlds, from, nation, "betrayal" if former_ally(atlas, from, nation) else "declaration", at, events)
			else:
				_notify(worlds, events, nation, "Déclaration de guerre · " + name_of(atlas, from), detail, at, {"nation": to})


static func record_separate_peace(atlas: Dictionary, worlds: Dictionary, leaving: String, accepter: String,
		at: int, events: Dictionary) -> void:
	speak(atlas, worlds, accepter, leaving, "accepted", at, events)
	_notify(worlds, events, leaving, "Paix acceptée · " + name_of(atlas, accepter),
		"%s accepte la paix : vous quittez la guerre." % name_of(atlas, accepter), at, {"nation": accepter})
	_notify(worlds, events, accepter, "Paix conclue · " + name_of(atlas, leaving),
		"%s quitte la guerre." % name_of(atlas, leaving), at, {"nation": leaving})


## Les messages visent un seul siège. La Chronique les conserve avec le lien vers la fiche.
static func speak(atlas: Dictionary, worlds: Dictionary, from: String, to: String, kind: String,
		at: int, events: Dictionary, amount := 0) -> void:
	var bot: Dictionary = atlas.get("kingdoms", {}).get(from, {})
	if bot.is_empty() or not worlds.has(to):
		return
	var stream := Mind.rng(atlas)
	var detail := Voice.message({"kind": kind, "variant": stream.randi_range(0, 1),
		"faction": bot.get("faction"), "prudence": Mind.trait_value(bot, "prudence"), "amount": amount,
		"anger": Mind.mood(bot, "anger", at), "fear": Mind.mood(bot, "fear", at)})
	Mind.keep(atlas, stream)
	var world = worlds[to]
	var archive := letters(world)
	var entry: Dictionary = world.record("guerre", "Message de " + name_of(atlas, from), detail, at)
	entry["diplomacy"] = {"nation": from}
	entry["bot_message"] = kind
	archive.push_front(entry)
	world.strategy_data[LETTERS_KEY] = archive.slice(0, LETTERS_LIMIT)
	if events.has(to):
		events[to].append(entry)


## Le courrier reste dans la sauvegarde du siège après le roulement de la Chronique.
static func letters(world) -> Array:
	var archive: Variant = world.strategy_data.get(LETTERS_KEY, world.chronicle)
	if not archive is Array:
		return []
	return archive.filter(func(entry: Variant) -> bool:
		return entry is Dictionary and entry.has("bot_message") and entry.get("detail") is String \
			and entry.get("title") is String and entry.get("diplomacy") is Dictionary \
			and entry["diplomacy"].get("nation") is String and _whole(entry.get("at"), 0))


## Une entrée de Chronique (catégorie « guerre ») pour un siège présent.
static func _notify(worlds: Dictionary, events: Dictionary, nation: String, title: String, detail: String,
		at: int, target: Dictionary) -> void:
	if not worlds.has(nation):
		return
	var entry: Dictionary = worlds[nation].record("guerre", title, detail, at)
	entry["diplomacy"] = target
	if events.has(nation):
		events[nation].append(entry)


# --- Vue et sauvegarde --------------------------------------------------------------------------------

## Résumé de la relation de viewer avec nation pour une fiche : {relation, declared, effective_at, war,
## offer_from, offer_to, tributes}.
static func summary(atlas: Dictionary, viewer: String, nation: String, at: int) -> Dictionary:
	return {"relation": relation(atlas, viewer, nation, at), "declared": declared(atlas, viewer, nation, at),
		"effective_at": effective_at(atlas, viewer, nation), "war": war_between(atlas, viewer, nation),
		"offer_from": offer_from(atlas, viewer, nation), "offer_to": offer_to(atlas, viewer, nation),
		"tributes": tributes_of(atlas, nation), "camp": camp_allies(atlas, nation)}


static func valid_save(atlas: Dictionary) -> bool:
	if not atlas.has(KEY):
		return true
	var state: Variant = atlas[KEY]
	if not state is Dictionary or not state.get("wars", {}) is Dictionary or not state.get("plans", {}) is Dictionary \
			or not state.get("tributes", []) is Array or not state.get("ended", []) is Array \
			or not _whole(state.get("next_id", 1), 1):
		return false
	for id: Variant in state.get("wars", {}):
		var war: Variant = state["wars"][id]
		if not id is String or not id.is_valid_int() or not war is Dictionary or not war.get("members") is Dictionary \
				or not war.get("offers") is Dictionary or not war.get("battles") is Dictionary \
				or not _whole(war.get("started_at"), 0):
			return false
		for nation: Variant in war["members"]:
			var member: Variant = war["members"][nation]
			if not nation is String or not member is Dictionary or member.get("side") not in SIDES \
					or not _whole(member.get("declared_at"), 0) or not _whole(member.get("effective_at"), 0):
				return false
		for proposer: Variant in war["offers"]:
			var offer: Variant = war["offers"][proposer]
			if not proposer is String or not offer is Dictionary or not offer.get("to") is String \
					or not _whole(offer.get("at"), 0):
				return false
		for nation: Variant in war["battles"]:
			var battle: Variant = war["battles"][nation]
			if not battle is Dictionary or not _whole(battle.get("at"), 0) or not battle.get("lost") is bool:
				return false
	for tribute: Variant in state.get("tributes", []):
		if not tribute is Dictionary or not tribute.get("payer") is String or not tribute.get("receivers") is Array:
			return false
		for key in ["total", "paid", "left", "next_at", "started_at"]:
			if not _whole(tribute.get(key), 0):
				return false
	for capital: Variant in state.get("plans", {}):
		var plan: Variant = state["plans"][capital]
		if not plan is Dictionary or not plan.get("seat") is String or not _whole(plan.get("at"), 0):
			return false
	return true


## Une carte relue en JSON porte des nombres flottants : instants et montants redeviennent entiers.
static func normalize(atlas: Dictionary) -> void:
	var state := _state(atlas)
	if state.is_empty():
		return
	state["next_id"] = int(state.get("next_id", 1))
	for war: Dictionary in state.get("wars", {}).values():
		war["started_at"] = int(war["started_at"])
		for nation: String in war["members"]:
			var member: Dictionary = war["members"][nation]
			if not member.has("initiated"):
				member["initiated"] = _legacy_initiated(war, nation)
			member["declared_at"] = int(member["declared_at"])
			member["effective_at"] = int(member["effective_at"])
		for offer: Dictionary in war["offers"].values():
			offer["at"] = int(offer["at"])
		for battle: Dictionary in war["battles"].values():
			battle["at"] = int(battle["at"])
	for tribute: Dictionary in state.get("tributes", []):
		for key in ["total", "paid", "left", "next_at", "started_at"]:
			tribute[key] = int(tribute[key])
	for plan: Dictionary in state.get("plans", {}).values():
		plan["at"] = int(plan["at"])


static func _sorted(ids: Array) -> Array:
	var result := ids.duplicate()
	result.sort_custom(func(a: String, b: String) -> bool: return int(a) < int(b))
	return result


static func _whole(value: Variant, minimum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= minimum \
		and value <= 9_007_199_254_740_991 and int(value) == value


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "message": message}
