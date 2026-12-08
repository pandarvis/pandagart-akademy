extends RefCounted
## Les six cités du jeu (bots) partagent une échéance quotidienne, conservée dans la carte.
##
## Une base saine (consignes de Kévin, 2026-12-06) : « pas des bots hyper expansionnistes ;
## ils évoluent à notre rythme ».
##
## - Rythme : le rang d’une cité (son niveau, qui tient lieu d’Académie) suit le niveau d’Académie
##   moyen des sièges (PACE_*), d’un rang par jour au plus ; sa population vise une part de la
##   population moyenne des sièges (POPULATION_*). Aucun calendrier propre : les cités ne distancent
##   pas les joueurs et ne sont pas écrasées. Le niveau d’Académie des sièges est relevé par l’horloge
##   de la carte (observe_players, territory.gd) et gardé dans atlas[PACE_KEY].
## - Influence : même règle que les joueurs, ⌊habitants / 2⌋ + 2 × rang (territory_influence.gd).
## - Expansion modérée : une case tous les EXPANSION_DAYS jours au plus, LANDS_PER_RANK cases par rang
##   (MAX_LAND au plus) ; d’abord vers les essences, sinon le meilleur gisement à HOME_RADIUS pas.
## - Aube et Cendres : prospérité et commerce. Jamais de guerre offensive ; leur marché grandit avec le
##   trésor de leurs routes (commerce.gd) et leur garnison les défend.
## - Humains : plus belliqueux mais mesurés (réglages HUMAN_*) : armée plus forte, raids sur les cases
##   de joueurs à leurs frontières, jamais contre un siège dont l’Académie n’atteint pas
##   HUMAN_THREAT_ACADEMY, ni contre un siège en difficulté (spared_reason).

const Mind = preload("res://scripts/bot_mind.gd")
const PopulationUnits = preload("res://scripts/population_units.gd")
const World = preload("res://scripts/world.gd")
const ArmyUnits = preload("res://scripts/army_units.gd")
const Map = preload("res://scripts/territory_map.gd")
const Influence = preload("res://scripts/territory_influence.gd")
const DAY := 86_400
const GARRISON_STANCE := "garrison_stance"
const GARRISON_STANCE_STEP := 0.25

# --- Rythme des joueurs ---------------------------------------------------------------------------
## Clé de la carte : {"academy": {siège: niveau}, "raided": {siège: instant du dernier raid}}.
const PACE_KEY := "bot_pace"
## Académie de référence quand aucun siège n’a encore été relevé (ancienne carte, tests sans cité).
const DEFAULT_ACADEMY := 2
## Rang = niveau d’Académie moyen des sièges, arrondi, + PACE_MARGIN (négatif : les cités restent en retrait).
const PACE_MARGIN := 0
const MIN_RANK := 1
const MAX_RANK := 5
## Le rang monte d’au plus RANK_STEP par jour : une Académie qui bondit n’entraîne pas un saut des cités.
const RANK_STEP := 1
## Population visée : cette part de la population moyenne d’un siège (capitale et bourgs).
const POPULATION_SHARE := 0.25
const START_POPULATION := 12_000
const MAX_POPULATION := 120_000
## Habitants gagnés ou perdus par jour au plus, vers la population visée.
const DAILY_GROWTH := 3_000

# --- Expansion modérée ------------------------------------------------------------------------------
## Terres hors capitale : LANDS_PER_RANK par rang, MAX_LAND au plus, et jamais au-delà de l’influence.
const LANDS_PER_RANK := 2
const MAX_LAND := 10
## Une nouvelle case tous les EXPANSION_DAYS jours au plus.
const EXPANSION_DAYS := 2
## Les essences sont convoitées jusqu’à ESSENCE_RADIUS pas ; les autres cases restent à HOME_RADIUS pas.
const ESSENCE_RADIUS := 8
const HOME_RADIUS := 3

# --- Armées (les mêmes pour l’attaque d’une cité, ses escortes et ses raids) --------------------------
## Garnison de la capitale et de chaque case, en gardes, du rang I au rang V. Elle suit l’échelle des
## armées de masse des joueurs (P2) : petite aux rangs I–II (30 et 60, comme avant), des milliers aux
## rangs III–IV, des dizaines de milliers au rang V. Prendre une case en fin de partie demande l’armée
## d’un joueur qui a investi dans la sienne (le Guerrier des robots en aligne 20 000).
const GARRISON_BY_RANK := [3 * ArmyUnits.COMPANY, 6 * ArmyUnits.COMPANY, 1_000, 4_000, 12_000]
## Une garnison ne dépasse jamais cette part de la population de la cité (12 000 à 120 000 habitants).
const GARRISON_POPULATION_SHARE := 0.4
## Garnison gardée dans la cité, recalculée à chaque relevé quotidien (_grow).
const GARRISON_KEY := "garrison"
## Recette quotidienne par poste de garnison prévu et par case (capitale comprise).
const ECUS_PER_GARRISON_POST := 0.105
## Recette quotidienne supplémentaire par rang pour les escortes et les raids.
const ECUS_PER_RANK_FOR_AWAY := 12
## Ancienne garnison (effectif fixe par rang) : celle d’une carte enregistrée avant la courbe, gardée
## jusqu’à son prochain relevé quotidien.
const LEGACY_GARRISON_PER_RANK := {"garde": 3 * ArmyUnits.COMPANY}
const LEGACY_HUMAN_FUSILIERS_PER_RANK := 2 * ArmyUnits.COMPANY
const ESCORT_PER_RANK := {"garde": 2 * ArmyUnits.COMPANY}

# --- Prospérité et commerce (Aube, Cendres) ---------------------------------------------------------
const TRADING_FACTIONS := ["aube", "cendres"]
## Marché d’une cité marchande : niveau de départ, puis +1 quand son trésor paie l’amélioration,
## jusqu’à rang + MARKET_OVER_RANK (MAX_MARKET au plus). Une route par niveau.
const TRADER_MARKET_START := 2
const MARKET_OVER_RANK := 1
const MAX_MARKET := 5
## Écus du trésor dépensés pour atteindre chaque niveau.
const MARKET_UPGRADE_COST := {3: 1_500, 4: 4_000, 5: 8_000}

# --- Humains : plus belliqueux mais mesurés (« attention particulière » de Kévin) -----------------------
const RAIDING_FACTIONS := ["humains"]
## Agressivité de départ par faction (0 : jamais de guerre offensive).
const FACTION_AGGRESSIVENESS := {"aube": 0.0, "cendres": 0.0, "humains": 0.8}
## Les humains ne menacent pas un siège dont l’Académie est sous ce niveau.
const HUMAN_THREAT_ACADEMY := Mind.HUMAN_THREAT_ACADEMY
## Garnison et escortes des humains : gardes des autres cités × HUMAN_ARMY_FACTOR ; leur garnison
## compte en plus des fusiliers, du rang I au rang V (20 et 40 aux rangs I–II, comme avant).
const HUMAN_ARMY_FACTOR := 1.5
const HUMAN_FUSILIERS_BY_RANK := [2 * ArmyUnits.COMPANY, 4 * ArmyUnits.COMPANY, 300, 1_000, 3_000]
## Raid : gardes et fusiliers par rang (rang 3 : 180 gardes et 60 fusiliers).
const HUMAN_RAID_PER_RANK := {"garde": 6 * ArmyUnits.COMPANY, "fusilier": 2 * ArmyUnits.COMPANY}
## Une case de joueur est à portée de raid à HUMAN_RAID_REACH pas au plus des terres humaines
## (1 : seules les cases qui touchent leurs terres, à leur frontière).
const HUMAN_RAID_REACH := 1
const RAID_MIN_THREAT := 0.30
## Délai entre deux raids d’une même cité humaine.
const RAID_COOLDOWN := 12 * DAY
## Répit d’un siège après un raid, quelle que soit la cité : pas d’acharnement.
const SEAT_RESPITE := 10 * DAY
## Un siège dont l’Académie a LAGGING_GAP niveaux de retard sur l’autre est épargné.
const LAGGING_GAP := 2

# --- Menace (fiche de la cité et raids) ---------------------------------------------------------------
## menace = agressivité / (1 + production / (ECONOMY_RESPECT × rang) + DEFENSE_WEIGHT × défenses)
## La production du siège (unités par heure) se compare à celle qu’on attend à ce rang ; chaque niveau
## de mur, de fortin ou de guet intact compte une défense.
const ECONOMY_RESPECT := 200.0
const DEFENSE_WEIGHT := 0.5

## Version des réglages de tempérament : une carte plus ancienne reçoit l’agressivité de sa faction.
const TEMPER_KEY := "temper"
const TEMPER_VERSION := 2
const NEEDS := {"bois": 16.0, "herbes": 12.0, "cristaux": 4.0, "pierre": 16.0, "vivres": 24_000.0, "fer": 9.0}
const CAPITAL_FIELDS_KEY := "capital_fields"
## Valeur de référence de chaque bien, en écus : elle guide le choix de la spécialité d’une cité bot.
const PRICES := {"bois": 7, "herbes": 4, "cristaux": 9, "pierre": 6, "vivres": 0.002, "fer": 8}


static func ensure(atlas: Dictionary) -> void:
	if not atlas.has("bots_at"):
		var start := INF
		for seat: Dictionary in atlas["seats"].values():
			start = minf(start, seat["at"])
		atlas["bots_at"] = int(start)
	if not atlas.has("bot_tiles"):
		atlas["bot_tiles"] = {}
	var target := -1
	for id: String in atlas["kingdoms"]:
		var bot: Dictionary = atlas["kingdoms"][id]
		if not bot.has("faction"):
			bot["faction"] = _faction(bot["id"], Map.profile_of(atlas))
		if int(bot.get(TEMPER_KEY, 0)) < TEMPER_VERSION:
			bot["aggressiveness"] = FACTION_AGGRESSIVENESS.get(bot["faction"], 0.0)
			bot[TEMPER_KEY] = TEMPER_VERSION
		if not bot.has("grievances"):
			bot["grievances"] = {}
		# Une cité déjà classée vient d’une carte enregistrée avant la courbe des garnisons.
		var settled := bot.has("rank")
		if not settled:
			if target < 0:
				target = pace_rank(atlas)
			bot["rank"] = target
		if not bot.has("population"):
			# Une ancienne carte garde ses terres : la population couvre au moins celles déjà tenues.
			var held := Influence.bot_lands(atlas, id).size()
			bot["population"] = maxi(START_POPULATION, Influence.residents_needed(held, 0, rank(bot)))
		# Migration : une ancienne cité garde sa garnison d’avant jusqu’au prochain relevé quotidien,
		# qui lui donne celle de son rang ; une nouvelle cité reçoit tout de suite celle de son rang.
		if not bot.get(GARRISON_KEY) is Dictionary:
			bot[GARRISON_KEY] = _legacy_garrison(bot) if settled else garrison_for(bot)
		if not bot.has("balance") or not bot.get(CAPITAL_FIELDS_KEY, false):
			bot.merge(_economy(atlas, id, bot.get("specialty", "")), true)
			bot[CAPITAL_FIELDS_KEY] = true
	Mind.adopt(atlas)


static func next_tick(atlas: Dictionary) -> int:
	return int(atlas["bots_at"]) + DAY


static func _faction(city: String, geography: String) -> String:
	for spec: Array in Map.kingdoms(geography).values():
		if spec[0] == city:
			return spec[2]
	return "humains"


# --- Rythme -------------------------------------------------------------------------------------------

## Relève le niveau d’Académie de chaque siège connu (worlds : siège → cité).
static func observe_players(atlas: Dictionary, worlds: Dictionary) -> void:
	var pace := _pace_state(atlas)
	for seat: String in worlds:
		if atlas.get("seats", {}).has(seat):
			pace["academy"][seat] = int(worlds[seat].building_level("academie"))


static func _pace_state(atlas: Dictionary) -> Dictionary:
	if not atlas.get(PACE_KEY) is Dictionary:
		atlas[PACE_KEY] = {}
	var pace: Dictionary = atlas[PACE_KEY]
	for key in ["academy", "raided"]:
		if not pace.get(key) is Dictionary:
			pace[key] = {}
	return pace


## Rythme des sièges : Académie moyenne et population moyenne (capitale et bourgs).
static func pace(atlas: Dictionary) -> Dictionary:
	var levels: Dictionary = atlas.get(PACE_KEY, {}).get("academy", {})
	var seats: Dictionary = atlas.get("seats", {})
	var academy := 0.0
	var population := 0.0
	var cities: Dictionary = atlas.get("cities", {})
	for seat: String in seats:
		academy += float(levels.get(seat, DEFAULT_ACADEMY))
		# Population du siège : sa capitale et ses bourgs (Influence.seat_population, sans la cité).
		for id: String in cities:
			if cities[id].get("seat") == seat:
				population += maxi(0, int(cities[id].get("population", 0)))
	if seats.is_empty():
		return {"academy": float(DEFAULT_ACADEMY), "population": 0.0}
	return {"academy": academy / seats.size(), "population": population / seats.size()}


## Rang visé par les cités du jeu d’après le rythme des sièges.
static func pace_rank(atlas: Dictionary) -> int:
	return clampi(roundi(float(pace(atlas)["academy"])) + PACE_MARGIN, MIN_RANK, MAX_RANK)


## Population visée par les cités du jeu d’après le rythme des sièges.
static func pace_population(atlas: Dictionary) -> int:
	return clampi(roundi(POPULATION_SHARE * float(pace(atlas)["population"]) / PopulationUnits.COHORT) * PopulationUnits.COHORT, START_POPULATION, MAX_POPULATION)


static func rank(bot: Dictionary) -> int:
	return clampi(int(bot.get("rank", DEFAULT_ACADEMY)), MIN_RANK, MAX_RANK)


## Un jour de croissance : le rang et la population se rapprochent du rythme des sièges, puis la
## garnison reprend celle du nouveau rang (un rang par jour au plus : pas de saut brutal).
static func _grow(bot: Dictionary, target_rank: int, target_population: int) -> void:
	var current := rank(bot)
	bot["rank"] = mini(target_rank, current + RANK_STEP) if target_rank > current else maxi(target_rank, current - RANK_STEP)
	var people := int(bot.get("population", START_POPULATION))
	bot["population"] = clampi(target_population, people - DAILY_GROWTH, people + DAILY_GROWTH)
	bot[GARRISON_KEY] = garrison_for(bot)


## Capacité d'influence d'une cité bot, avec la formule des joueurs (le rang tient lieu d’Académie).
static func land_capacity(bot: Dictionary) -> int:
	return Influence.capacity(int(bot.get("population", START_POPULATION)), rank(bot))


## Terres hors capitale que la cité cherche à tenir : rang et influence la bornent.
static func land_limit(bot: Dictionary) -> int:
	return mini(mini(MAX_LAND, LANDS_PER_RANK * rank(bot)), land_capacity(bot))


# --- Factions, armées et marché -------------------------------------------------------------------------

static func trades(bot: Dictionary) -> bool:
	return bot.get("faction", "") in TRADING_FACTIONS


static func is_raider(bot: Dictionary) -> bool:
	return bot.get("faction", "") in RAIDING_FACTIONS and float(bot.get("aggressiveness", 0.0)) > 0.0


## Garnison qui défend la capitale et chaque case d’une cité du jeu : celle du dernier relevé quotidien.
static func garrison(bot: Dictionary) -> Dictionary:
	var kept: Variant = bot.get(GARRISON_KEY)
	if not kept is Dictionary:
		return garrison_for(bot)
	# Une carte relue depuis JSON garde ses effectifs en nombres flottants : le combat compte des soldats.
	var units := {}
	for unit: String in kept:
		units[unit] = int(kept[unit])
	return units


## Garnison du rang d’une cité (GARRISON_BY_RANK, × HUMAN_ARMY_FACTOR et fusiliers chez les humains),
## bornée à GARRISON_POPULATION_SHARE de sa population, arrondie à la compagnie.
static func garrison_for(bot: Dictionary) -> Dictionary:
	var step := rank(bot) - MIN_RANK
	var guards := int(GARRISON_BY_RANK[step])
	var stance := clampi(int(bot.get(GARRISON_STANCE, 0)), -1, 1)
	guards = maxi(ArmyUnits.COMPANY, roundi(guards * (1.0 + stance * GARRISON_STANCE_STEP) / ArmyUnits.COMPANY) * ArmyUnits.COMPANY)
	var units := {"garde": guards}
	if bot.get("faction", "") == "humains":
		# Les humains arrondissent leur renfort à la compagnie supérieure, comme l’ancien effectif à l’unité.
		units["garde"] = ceili(guards * HUMAN_ARMY_FACTOR / ArmyUnits.COMPANY) * ArmyUnits.COMPANY
		units["fusilier"] = int(HUMAN_FUSILIERS_BY_RANK[step])
	var people := maxi(START_POPULATION, int(bot.get("population", START_POPULATION)))
	var limit := floori(GARRISON_POPULATION_SHARE * people / ArmyUnits.COMPANY) * ArmyUnits.COMPANY
	var total := army_size(units)
	if total > limit:
		for unit: String in units:
			units[unit] = floori(float(units[unit]) * limit / total / ArmyUnits.COMPANY) * ArmyUnits.COMPANY
	return units


## Garnison d’avant la courbe : 30 gardes par rang (× 1,5 et 20 fusiliers par rang chez les humains).
static func _legacy_garrison(bot: Dictionary) -> Dictionary:
	var units := _army(bot, LEGACY_GARRISON_PER_RANK)
	if bot.get("faction", "") == "humains":
		units["fusilier"] = LEGACY_HUMAN_FUSILIERS_PER_RANK * rank(bot)
	return units


## Escorte de chaque caravane d’une cité du jeu, remise à niveau chaque jour.
static func escort(bot: Dictionary) -> Dictionary:
	return _army(bot, ESCORT_PER_RANK)


## Armée d’un raid humain.
static func raid_force(bot: Dictionary) -> Dictionary:
	var units := {}
	for unit: String in HUMAN_RAID_PER_RANK:
		units[unit] = int(HUMAN_RAID_PER_RANK[unit]) * rank(bot)
	return units


static func _army(bot: Dictionary, per_rank: Dictionary) -> Dictionary:
	var units := {}
	var human: bool = bot.get("faction", "") == "humains"
	for unit: String in per_rank:
		var count := int(per_rank[unit]) * rank(bot)
		# Les humains arrondissent leur renfort à la compagnie supérieure, comme l’ancien effectif à l’unité.
		units[unit] = ceili(count * HUMAN_ARMY_FACTOR / ArmyUnits.COMPANY) * ArmyUnits.COMPANY if human else count
	return units


static func army_size(units: Dictionary) -> int:
	var total := 0
	for unit: String in units:
		total += int(units[unit])
	return total


## Niveau du marché au cœur de la cité : une route par niveau.
static func market_level(bot: Dictionary) -> int:
	if not trades(bot):
		return 1
	return clampi(int(bot.get("market", TRADER_MARKET_START)), 1, MAX_MARKET)


## Niveau que le trésor d’une cité marchande peut payer maintenant, 0 sinon.
static func market_upgrade(bot: Dictionary, treasury: float) -> int:
	var next := market_level(bot) + 1
	if not trades(bot) or next > mini(MAX_MARKET, rank(bot) + MARKET_OVER_RANK):
		return 0
	return next if treasury >= int(MARKET_UPGRADE_COST.get(next, 0)) else 0


static func pay_army(bot: Dictionary, treasury: float, holdings: int, away: int, population_limit: int) -> float:
	var baseline := bot.duplicate()
	baseline.erase(GARRISON_STANCE)
	var posts := army_size(garrison_for(baseline))
	var available := treasury + ECUS_PER_GARRISON_POST * posts * holdings + ECUS_PER_RANK_FOR_AWAY * rank(bot)
	var posted := army_size(garrison(bot))
	var strength := posted * holdings + away
	var due := ArmyUnits.daily_pay(strength)
	var paid := minf(available, due)
	bot["payroll_paid"] = float(bot.get("payroll_paid", 0.0)) + paid
	if available < due:
		var leaving := ceili(float(ArmyUnits.unpaid_departures(strength)) / holdings)
		var gone := ArmyUnits.remove(bot[GARRISON_KEY], leaving) * holdings
		welcome_veterans(bot, gone, population_limit)
	return available - paid


## Les vétérans occupent les places que le rythme des sièges permet à cette cité de tenir.
static func welcome_veterans(bot: Dictionary, count: int, population_limit: int) -> void:
	var residents := int(bot["population"])
	bot["population"] = residents + mini(count, maxi(0, population_limit - residents))


# --- Tour quotidien -----------------------------------------------------------------------------------

## Les réservations des deux sièges sont protégées. Les intentions d’un jour
## sont calculées ensemble, puis départagées par q et r croissants.
static func advance(atlas: Dictionary, timestamp: int, decide := Callable()) -> void:
	ensure(atlas)
	var capitals: Array = atlas["kingdoms"].keys()
	capitals.sort_custom(_axial_before)
	var reserved := {}
	for seat: Dictionary in atlas["seats"].values():
		for claim: Dictionary in seat["claims"].values():
			reserved[claim["tile"]] = true
	var essences := Map.essence_deposits(Map.profile_of(atlas))
	while next_tick(atlas) <= timestamp:
		var at := next_tick(atlas)
		var target_rank := pace_rank(atlas)
		var target_population := pace_population(atlas)
		var intentions := {}
		for capital: String in capitals:
			_grow(atlas["kingdoms"][capital], target_rank, target_population)
		for capital: String in capitals:
			var bot: Dictionary = atlas["kingdoms"][capital]
			var rested := at >= int(bot.get("expanded_at", 0)) + EXPANSION_DAYS * DAY
			intentions[capital] = _plan_expansion(atlas, capital, reserved, essences) if rested else {}
		if decide.is_valid():
			for capital: String in capitals:
				if not decide.call(capital, intentions[capital], at):
					intentions[capital]["tile"] = ""
		for capital: String in capitals:
			var id: String = intentions[capital].get("tile", "")
			if not id.is_empty() and not atlas["bot_tiles"].has(id):
				atlas["bot_tiles"][id] = capital
				atlas["kingdoms"][capital]["expanded_at"] = at
		for capital: String in capitals:
			Influence.update_bot(atlas, capital, rank(atlas["kingdoms"][capital]), at)
		for capital: String in capitals:
			var bot: Dictionary = atlas["kingdoms"][capital]
			for essence: String in intentions[capital].get("essences", []):
				var winner: String = atlas["bot_tiles"].get(essence, "")
				if not winner.is_empty() and winner != capital:
					if bot["grievances"].get(essence, {}).get("against") != winner:
						Mind.note(atlas, capital, winner, "rivalry", at)
					bot["grievances"][essence] = {"against": winner, "at": at}
			bot.merge(_economy(atlas, capital, bot["specialty"]), true)
		atlas["bots_at"] = at


static func market_capital(atlas: Dictionary, city: String) -> String:
	var kingdoms: Dictionary = atlas.get("kingdoms", {})
	for capital: String in kingdoms:
		if kingdoms[capital]["id"] == city:
			return capital
	return ""


static func market_balance(atlas: Dictionary, city: String, capital: String) -> Dictionary:
	# Seuls les appels sans carte peuvent utiliser les gisements du site d’origine.
	if atlas.is_empty():
		return _economy({}, capital, "")["balance"]
	var current := market_capital(atlas, city)
	if current.is_empty():
		return {}
	var bot: Dictionary = atlas["kingdoms"][current]
	return _economy(atlas, current, bot.get("specialty", ""))["balance"]


# --- Menace et raids -----------------------------------------------------------------------------------

## Menace normalisée pour un siège, dont les productions sont en unités par heure.
static func threat(bot: Dictionary, production: Dictionary, defenses: int) -> float:
	var output := 0.0
	for good: String in NEEDS:
		output += maxf(0.0, float(production.get(good, 0.0))) / PopulationUnits.resource_scale(good)
	output += maxf(0.0, float(production.get("ecus", 0.0)))
	var aggression := clampf(float(bot.get("aggressiveness", 0.0)), 0.0, 1.0)
	return aggression / (1.0 + output / (ECONOMY_RESPECT * rank(bot)) + DEFENSE_WEIGHT * maxi(0, defenses))


## Pourquoi un siège est épargné par les raids à `at`, vide s’il peut être visé.
## worlds : siège → cité, pour l’Académie de chacun.
static func spared_reason(atlas: Dictionary, worlds: Dictionary, seat: String, at: int) -> String:
	if not worlds.has(seat):
		return "absent"
	var academy := int(worlds[seat].building_level("academie"))
	if academy < HUMAN_THREAT_ACADEMY:
		return "academie"
	var best := academy
	for other: String in worlds:
		best = maxi(best, int(worlds[other].building_level("academie")))
	if academy <= best - LAGGING_GAP:
		return "retard"
	var raided: Variant = atlas.get(PACE_KEY, {}).get("raided", {}).get(seat)
	if raided != null and at < int(raided) + SEAT_RESPITE:
		return "repit"
	var capital: String = atlas["seats"].get(seat, {}).get("capital", "")
	if atlas["cities"].get(capital, {}).get("hungry", false):
		return "famine"
	for plot: Dictionary in atlas["tiles"].values():
		if Influence.is_unstable(plot) and atlas["cities"].get(plot["city"], {}).get("seat") == seat:
			return "instable"
	return ""


static func note_raid(atlas: Dictionary, seat: String, at: int) -> void:
	_pace_state(atlas)["raided"][seat] = at


## Terres d’une cité du jeu, capitale comprise.
static func lands_of(atlas: Dictionary, capital: String) -> Array[String]:
	var lands: Array[String] = [capital]
	lands.append_array(Influence.bot_lands(atlas, capital))
	return lands


## Contrôle d’une sauvegarde : le relevé du rythme, s’il existe.
static func valid_pace(atlas: Dictionary) -> bool:
	if not atlas.has(PACE_KEY):
		return true
	var pace: Variant = atlas[PACE_KEY]
	if not pace is Dictionary:
		return false
	for key: String in ["academy", "raided"]:
		var values: Variant = pace.get(key, {})
		if not values is Dictionary:
			return false
		for seat: Variant in values:
			var value: Variant = values[seat]
			if not seat is String or not (value is int or value is float) or not is_finite(float(value)) or value < 0:
				return false
	return true


# --- Économie et expansion ------------------------------------------------------------------------------

static func _economy(atlas: Dictionary, capital: String, specialty: String) -> Dictionary:
	var owned: Dictionary = atlas.get("bot_tiles", {})
	var plots: Dictionary = atlas.get("tiles", {})
	# Sans carte (client de vallée, ancienne sauvegarde), le profil actif fait foi.
	var geography := "" if atlas.is_empty() else Map.profile_of(atlas)
	var kingdoms: Dictionary = atlas.get("kingdoms", Map.kingdoms(geography))
	# Deux équipes par case rattachée. Une équipe peut aussi récolter dans chaque
	# gisement ordinaire libre du premier anneau de la capitale.
	var sites := {capital: 2.0}
	var unstable: Dictionary = atlas.get("kingdoms", {}).get(capital, {}).get("unstable", {})
	for id: String in owned:
		if owned[id] == capital:
			# Une terre instable produit moitié moins, comme chez les joueurs.
			sites[id] = 2.0 * (Map.UNSTABLE_YIELD if unstable.has(id) else 1.0)
	var center := Map.coordinates(capital)
	for step: Vector2i in Map.NEIGHBORS:
		var id := Map.key(center + step)
		if not owned.has(id) and not plots.has(id) and not kingdoms.has(id):
			var deposit := Map.deposit(id, geography)
			if NEEDS.has(deposit.get("resource")):
				sites[id] = 1
	var production := {}
	for id: String in sites:
		var deposit := Map.deposit(id, geography)
		if not deposit.is_empty():
			var resource: String = deposit["resource"]
			production[resource] = float(production.get(resource, 0.0)) + float(sites[id]) * float(deposit["richness"])
	if not NEEDS.has(specialty) or _specialty_profit(production, specialty) <= 0.0:
		var best := -INF
		for good: String in NEEDS:
			var profit := _specialty_profit(production, good)
			if profit > best:
				best = profit
				specialty = good
	production[specialty] = 1.5 * float(production.get(specialty, 0.0))
	# La récolte des champs ne dépend ni des gisements ni de la spécialité du marché.
	production["vivres"] = float(production.get("vivres", 0.0)) + World.CAPITAL_FIELDS_FOOD_PER_HOUR
	var balance := {}
	for good: String in NEEDS:
		balance[good] = float(production.get(good, 0.0)) - NEEDS[good]
	return {"specialty": specialty, "production": production, "balance": balance}


static func _specialty_profit(production: Dictionary, good: String) -> float:
	return (1.5 * float(production.get(good, 0.0)) - NEEDS[good]) * PRICES[good]


## Case visée aujourd’hui : la première étape vers l’essence libre la plus proche, sinon le
## meilleur gisement à HOME_RADIUS pas (spécialité et biens qui manquent d’abord).
static func _plan_expansion(atlas: Dictionary, capital: String, reserved: Dictionary, essences: Dictionary) -> Dictionary:
	var owned: Dictionary = atlas["bot_tiles"]
	var lands := [capital]
	for id: String in owned:
		if owned[id] == capital:
			lands.append(id)
	var bot: Dictionary = atlas["kingdoms"][capital]
	# Une cité n'étend pas son influence au-delà de son rang ni de ce que sa population peut tenir.
	if lands.size() - 1 >= land_limit(bot):
		return {}
	lands.sort_custom(_axial_before)
	var center := Map.coordinates(capital)
	var balance: Dictionary = bot.get("balance", {})
	var first_steps := {}
	var frontier: Array[String] = []
	var fallback := ""
	var best := -INF
	for id: String in lands:
		for step: Vector2i in Map.NEIGHBORS:
			var point := Map.coordinates(id) + step
			var neighbor := Map.key(point)
			if first_steps.has(neighbor) or Map.distance(point, center) > ESSENCE_RADIUS \
					or not _free(atlas, reserved, neighbor):
				continue
			first_steps[neighbor] = neighbor
			frontier.append(neighbor)
			if Map.distance(point, center) > HOME_RADIUS:
				continue
			var deposit := Map.deposit(neighbor, Map.profile_of(atlas))
			var resource: String = deposit["resource"]
			var score := float(deposit["richness"]) / PopulationUnits.resource_scale(resource) * (1.5 if resource == bot["specialty"] else 1.0) \
				* (1.25 if float(balance.get(resource, 0.0)) < 0.0 else 1.0)
			if score > best:
				best = score
				fallback = neighbor
	var targets := {}
	for id: String in essences:
		if Map.distance(Map.coordinates(id), center) <= ESSENCE_RADIUS and _free(atlas, reserved, id):
			targets[id] = true
	# Le parcours en largeur trouve les essences accessibles depuis la frontière.
	# La plus proche guide le rattachement et les autres restent convoitées.
	var coveted: Array[String] = []
	var index := 0
	while index < frontier.size() and not targets.is_empty():
		var id := frontier[index]
		index += 1
		if targets.erase(id):
			if coveted.is_empty():
				fallback = first_steps[id]
			coveted.append(id)
		for step: Vector2i in Map.NEIGHBORS:
			var point := Map.coordinates(id) + step
			var neighbor := Map.key(point)
			if not first_steps.has(neighbor) and Map.distance(point, center) <= ESSENCE_RADIUS \
					and _free(atlas, reserved, neighbor):
				first_steps[neighbor] = first_steps[id]
				frontier.append(neighbor)
	return {"tile": fallback, "essences": coveted}


static func _free(atlas: Dictionary, reserved: Dictionary, id: String) -> bool:
	return Map.valid(id) and not atlas["tiles"].has(id) and not atlas["kingdoms"].has(id) \
		and not atlas["bot_tiles"].has(id) and not reserved.has(id) \
		and Map.terrain(Map.coordinates(id), Map.profile_of(atlas)) != "eau"


static func _axial_before(a: String, b: String) -> bool:
	var first := Map.coordinates(a)
	var second := Map.coordinates(b)
	return first.y < second.y if first.x == second.x else first.x < second.x
