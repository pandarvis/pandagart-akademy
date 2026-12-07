extends RefCounted
## Capacité d'influence : la population tient les terres.
##
## Chaque ville (capitale ou bourg) tient gratuitement sa propre case, le cœur.
## Toute autre case contrôlée consomme une unité de capacité :
##   capacité = ⌊habitants du siège / 2 000⌋ + 2 × niveau de l'Académie
## Les habitants du siège sont ceux de la capitale et de ses bourgs. Les gisements
## gardent en plus leurs travailleurs : une case exploitée consomme de la capacité
## et occupe ses habitants.
##
## Au-delà de la capacité, les cases en excès, les plus lointaines de leur ville
## d'abord, deviennent instables : production × 0,5 (Map.UNSTABLE_YIELD). Une case
## instable depuis 24 h de jeu redevient neutre. Une alerte part 3 h avant la perte.
## Si la population remonte avant, la case redevient stable.
##
## Les mêmes règles valent pour les deux sièges de la vallée (calcul côté serveur,
## dans Territory._advance_on_map) et pour les cités bots (Bots.advance), dont
## l'Académie est remplacée par leur rang, qui suit le rythme des sièges (bot_cities.gd).

const Map = preload("res://scripts/territory_map.gd")
const Format = preload("res://scripts/ui_format.gd")
const RESIDENTS_PER_TILE := 2_000
const TILES_PER_ACADEMY_LEVEL := 2
const GRACE := 24 * 3600
const WARNING_BEFORE := 3 * 3600
## Marque posée sur un siège dès que la règle s'applique. Son absence au chargement
## signale une ancienne sauvegarde, qui reçoit le délai complet de 24 h.
const RULE_KEY := "influence_rule"
const RULE_VERSION := 1
const GRACE_KEY := "influence_grace"
const SINCE := Map.UNSTABLE_KEY
const WARNED := "unstable_warned"
const STABILIZE_PERIOD := 24 * 3600
const STABILIZE_BASE_PRICE := 40
const STABILIZE_UNTIL := "stabilize_until"
const STABILIZE_COUNT := "stabilize_count"


static func capacity(population: int, academy: int) -> int:
	@warning_ignore("integer_division")
	return maxi(0, population) / RESIDENTS_PER_TILE + maxi(0, academy) * TILES_PER_ACADEMY_LEVEL


## Habitants supplémentaires nécessaires pour tenir `used` cases.
static func residents_needed(used: int, population: int, academy: int) -> int:
	var base := maxi(0, academy) * TILES_PER_ACADEMY_LEVEL
	return maxi(0, (used - base) * RESIDENTS_PER_TILE - maxi(0, population))


static func is_unstable(plot: Dictionary) -> bool:
	return plot.has(SINCE)


static func loss_at(plot: Dictionary) -> int:
	return int(plot[SINCE]) + GRACE + int(plot.get(STABILIZE_COUNT, 0)) * STABILIZE_PERIOD


static func loss_remaining(plot: Dictionary, now: int) -> int:
	return maxi(0, loss_at(plot) - maxi(now, int(plot.get(STABILIZE_UNTIL, 0))))


static func stabilize_price(plot: Dictionary, now: int) -> int:
	if not is_unstable(plot) or now >= loss_at(plot) or now < int(plot.get(STABILIZE_UNTIL, 0)):
		return 0
	var purchase := int(plot.get(STABILIZE_COUNT, 0)) + 1
	return STABILIZE_BASE_PRICE * purchase * purchase


static func stabilize(plot: Dictionary, now: int) -> void:
	plot[STABILIZE_COUNT] = int(plot.get(STABILIZE_COUNT, 0)) + 1
	plot[STABILIZE_UNTIL] = now + STABILIZE_PERIOD
	plot.erase(WARNED)


static func _warning_at(plot: Dictionary) -> int:
	return maxi(loss_at(plot) - WARNING_BEFORE, int(plot.get(STABILIZE_UNTIL, 0)))


## Population du siège : la capitale (monde du joueur) et ses bourgs.
static func seat_population(atlas: Dictionary, seat: String, capital_population: int) -> int:
	var total := maxi(0, capital_population)
	var capital: String = atlas["seats"][seat]["capital"]
	for id: String in atlas["cities"]:
		var settlement: Dictionary = atlas["cities"][id]
		if id != capital and settlement.get("seat") == seat:
			total += maxi(0, int(settlement.get("population", 0)))
	return total


## Cases tenues par le siège, hors cœurs de ville, les plus lointaines d'abord.
## Distance à la ville propriétaire, puis ordre axial décroissant pour départager.
static func held_tiles(atlas: Dictionary, seat: String) -> Array[String]:
	var held: Array[String] = []
	for id: String in atlas["tiles"]:
		var city: String = atlas["tiles"][id]["city"]
		if id != city and atlas["cities"].get(city, {}).get("seat") == seat:
			held.append(id)
	held.sort_custom(func(a: String, b: String) -> bool:
		return _farther(a, atlas["tiles"][a]["city"], b, atlas["tiles"][b]["city"]))
	return held


static func _farther(a: String, origin_a: String, b: String, origin_b: String) -> bool:
	var far_a := Map.distance(Map.coordinates(a), Map.coordinates(origin_a))
	var far_b := Map.distance(Map.coordinates(b), Map.coordinates(origin_b))
	if far_a != far_b:
		return far_a > far_b
	var first := Map.coordinates(a)
	var second := Map.coordinates(b)
	return first.y > second.y if first.x == second.x else first.x > second.x


## Bilan d'influence d'un siège, lisible côté client comme côté serveur.
## `missing` associe chaque case en excès aux habitants qui la stabiliseraient.
static func report(atlas: Dictionary, seat: String, capital_population: int, academy: int) -> Dictionary:
	var population := seat_population(atlas, seat, capital_population)
	var held := held_tiles(atlas, seat)
	var limit := capacity(population, academy)
	var excess := maxi(0, held.size() - limit)
	var missing := {}
	for index in excess:
		# La case de rang `index` reste tenue dès que la capacité couvre size - index cases.
		missing[held[index]] = residents_needed(held.size() - index, population, academy)
	return {"used": held.size(), "capacity": limit, "population": population, "excess": excess,
		"held": held, "missing": missing}


static func label(summary: Dictionary) -> String:
	return "Influence %d / %d" % [summary["used"], summary["capacity"]]


## Texte de la fiche d'une case instable.
static func tile_status(plot: Dictionary, missing: int, now: int) -> String:
	var text := "Instable : il manque %s" % Format.residents(missing)
	text += ". Production réduite de moitié."
	if is_unstable(plot):
		var pause := int(plot.get(STABILIZE_UNTIL, 0)) - now
		if pause > 0:
			text += " Compte à rebours suspendu encore %s." % Format.duration(pause)
		else:
			text += " Perdue dans %s sans renfort." % Format.duration(loss_remaining(plot, now))
	return text


## Pose la règle sur un siège venu d'une ancienne sauvegarde. Les cases déjà en
## excès ne comptent leur délai qu'à partir de `at`, la fin du rattrapage en cours :
## aucune perte immédiate au chargement, même après une longue absence.
static func adopt(player: Dictionary, at: int) -> void:
	if player.has(RULE_KEY):
		return
	player[RULE_KEY] = RULE_VERSION
	player[GRACE_KEY] = at


## Instant d'où partent les nouvelles instabilités du siège (-1 sans délai de grâce).
static func grace_from(player: Dictionary) -> int:
	return int(player.get(GRACE_KEY, -1))


## Le délai de grâce s'efface une fois le siège arrivé à son échéance.
static func settle_grace(player: Dictionary, at: int) -> void:
	if player.has(GRACE_KEY) and at >= int(player[GRACE_KEY]):
		player.erase(GRACE_KEY)


## Prochaine échéance (alerte ou perte) strictement après `after`, ou -1.
static func next_deadline(atlas: Dictionary, seat: String, after: int) -> int:
	var next := -1
	for item: Dictionary in deadlines(atlas, seat):
		var at: int = item["at"]
		if at > after and (next < 0 or at < next):
			next = at
	return next


## Point d'accroche des notifications locales : chaque case instable du siège
## annonce son alerte (3 h avant) et sa perte. Quand scripts/notifications.gd
## existera, il ajoutera ces échéances à sa liste ({tile, kind, at, title, body}).
static func deadlines(atlas: Dictionary, seat: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id: String in atlas["tiles"]:
		var plot: Dictionary = atlas["tiles"][id]
		if not is_unstable(plot) or atlas["cities"].get(plot["city"], {}).get("seat") != seat:
			continue
		var lost := loss_at(plot)
		if not plot.get(WARNED, false):
			result.append({"tile": id, "kind": "alerte", "at": _warning_at(plot),
				"title": "Case bientôt perdue · " + Map.title(id, Map.profile_of(atlas)),
				"body": "La case redeviendra bientôt neutre si la cité manque toujours d’habitants."})
		result.append({"tile": id, "kind": "perte", "at": lost, "title": "Case perdue · " + Map.title(id, Map.profile_of(atlas)),
			"body": "Faute d'habitants, la case redevient neutre."})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])
	return result


## Applique la règle au siège à l'instant `at`. Les nouvelles instabilités partent
## au plus tôt de `grace_from` (ancienne sauvegarde). `keep` dit si une case doit
## rester tenue malgré son échéance (siège en cours). Renvoie les entrées de Chronique.
static func update(atlas: Dictionary, seat: String, capital_population: int, academy: int, at: int,
		grace_from := -1, keep := Callable()) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var summary := report(atlas, seat, capital_population, academy)
	var over: Dictionary = summary["missing"]
	for id: String in summary["held"]:
		var plot: Dictionary = atlas["tiles"][id]
		if not over.has(id):
			if is_unstable(plot):
				plot.erase(SINCE)
				plot.erase(WARNED)
				plot.erase(STABILIZE_COUNT)
				plot.erase(STABILIZE_UNTIL)
				events.append(_event("Case stabilisée · " + Map.title(id, Map.profile_of(atlas)),
					"Assez d'habitants tiennent à nouveau cette case. Sa production reprend.", at))
			continue
		if not is_unstable(plot):
			plot[SINCE] = maxi(at, grace_from)
			var missing: int = over[id]
			events.append(_event("Case instable · " + Map.title(id, Map.profile_of(atlas)),
				"Il manque %s pour tenir cette case. Sa production baisse de moitié et elle redeviendra neutre dans 24 h." %
				Format.residents(missing), at))
			continue
		var lost := loss_at(plot)
		var warning := _warning_at(plot)
		if at >= warning and not plot.get(WARNED, false):
			plot[WARNED] = true
			events.append(_event("Case bientôt perdue · " + Map.title(id, Map.profile_of(atlas)),
				"Il reste %s avant que la case redevienne neutre." % Format.duration(lost - warning), warning))
		if at >= lost and not (keep.is_valid() and keep.call(id)):
			var city: String = plot["city"]
			atlas["tiles"].erase(id)
			var work: Dictionary = atlas["seats"][seat]["work"]
			var detail := "Faute d'habitants, la case quitte %s et redevient neutre." % atlas["cities"][city]["name"]
			if work.get(city, {}).get("tile") == id:
				work.erase(city)
				detail += " Le chantier en cours est abandonné."
			events.append(_event("Case perdue · " + Map.title(id, Map.profile_of(atlas)), detail, lost))
	return events


static func _event(title: String, detail: String, at: int) -> Dictionary:
	return {"category": "territoire", "title": title, "detail": detail, "at": at}


## Contrôle d'une sauvegarde : champs d'instabilité d'une case et marque du siège.
static func valid_plot(plot: Dictionary) -> bool:
	if plot.has(SINCE):
		var since: Variant = plot[SINCE]
		if not (since is int or since is float) or not is_finite(float(since)) or floorf(since) != since or since <= 0:
			return false
	if plot.has(STABILIZE_COUNT) or plot.has(STABILIZE_UNTIL):
		for key: String in [STABILIZE_COUNT, STABILIZE_UNTIL]:
			var value: Variant = plot.get(key)
			if not (value is int or value is float) or not is_finite(float(value)) or floorf(value) != value or value < 1:
				return false
		if not is_unstable(plot) or plot[STABILIZE_COUNT] > 1_000_000 \
				or plot[STABILIZE_UNTIL] < plot[SINCE] + STABILIZE_PERIOD \
				or plot[STABILIZE_UNTIL] >= loss_at(plot):
			return false
	return plot.get(WARNED, false) is bool and (plot.has(SINCE) or not plot.has(WARNED))


static func valid_seat(player: Dictionary) -> bool:
	for key: String in [RULE_KEY, GRACE_KEY]:
		var value: Variant = player.get(key, 1)
		if not (value is int or value is float) or not is_finite(float(value)) or floorf(value) != value or value < 1:
			return false
	return not player.has(GRACE_KEY) or player.has(RULE_KEY)


# --- Cités bots ---------------------------------------------------------------

## Terres d'une cité bot, hors capitale, les plus lointaines d'abord.
static func bot_lands(atlas: Dictionary, capital: String) -> Array[String]:
	var lands: Array[String] = []
	for id: String in atlas.get("bot_tiles", {}):
		if atlas["bot_tiles"][id] == capital:
			lands.append(id)
	lands.sort_custom(func(a: String, b: String) -> bool: return _farther(a, capital, b, capital))
	return lands


## Même règle pour un bot : les cases en excès deviennent instables puis neutres.
static func update_bot(atlas: Dictionary, capital: String, academy: int, at: int) -> void:
	var bot: Dictionary = atlas["kingdoms"][capital]
	var unstable: Dictionary = bot.get("unstable", {})
	var lands := bot_lands(atlas, capital)
	var excess := maxi(0, lands.size() - capacity(int(bot.get("population", 0)), academy))
	var next := {}
	for index in excess:
		var id := lands[index]
		var since := int(unstable.get(id, at))
		if at >= since + GRACE:
			atlas["bot_tiles"].erase(id)
		else:
			next[id] = since
	if next.is_empty():
		bot.erase("unstable")
	else:
		bot["unstable"] = next
