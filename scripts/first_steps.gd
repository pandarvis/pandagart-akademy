extends RefCounted
## Arrivée de Maëlys et des pillards dans les premières minutes d’une partie.
##
## L’Académie note l’heure de son passage au niveau II (world.gd, clé first_steps).
## À ce moment, Maëlys rejoint gratuitement l’Académie avec cinquante gardes (une petite troupe venue
## avec elle, pas des habitants de la cité ; P2) : une seule
## fois par partie et par siège en vallée. Les pillards campent sur une case voisine
## de la capitale après 2 s pendant le tutoriel, ou 60 s pendant le jeu libre. Elle ne détruit rien. Battue (combat « pillards » de strategy.gd), elle
## laisse la case libre pour un premier rattachement. Ignorée, elle reste là.
## Les sauvegardes qui ont passé le niveau II avant cette règle ne reçoivent rien.

const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Map = preload("res://scripts/territory_map.gd")
const ArmyUnits = preload("res://scripts/army_units.gd")

const KEY := World.FIRST_STEPS_KEY
const HERO := "flamme"
const GUARD := "garde"
const GUARDS := 5 * ArmyUnits.COMPANY
const PILLAGERS_DELAY := 60
const GUIDED_PILLAGERS_DELAY := 2
const SITE := Strategy.PILLAGERS
## Une ligne au plus sur l’attaque spéciale du héros, montrée avant le combat.
const HERO_TIP := "Brasier de Maëlys : dès le premier assaut, sa frappe inflige 50 % de dégâts en plus, puis tous les trois tours."


static func state(world: World) -> Dictionary:
	var saved: Variant = world.strategy_data.get(KEY)
	return saved if saved is Dictionary else {}


static func pillagers_due(data: Dictionary) -> int:
	return int(data["academy_at"]) + (GUIDED_PILLAGERS_DELAY if data.get("guided") == true else PILLAGERS_DELAY)


## Les échéances du siège existent même en l’absence de requête de son client.
static func needs_advance(world: World, atlas: Dictionary, seat: String, timestamp: int) -> bool:
	var academy := world.construction_at("academie")
	if world.building_level("academie") == 1 and not academy.is_empty() and int(academy["end"]) <= timestamp:
		return true
	var data := state(world)
	return World.valid_number(data.get("academy_at")) and (not data.has("gift_at") \
		or (not data.has("pillagers") and timestamp >= pillagers_due(data) and not pillagers_tile(atlas, seat).is_empty()))


## Applique les échéances dues jusqu’à world.now et renvoie les entrées de chronique.
static func advance(world: World, atlas: Dictionary, seat: String) -> Array:
	var data := state(world)
	if not World.valid_number(data.get("academy_at")):
		return []
	var events: Array = []
	var since := int(data["academy_at"])
	if not data.has("gift_at"):
		events.append(_welcome(world, data, since))
	var due := pillagers_due(data)
	if not data.has("pillagers") and world.now >= due and atlas.get("seats", {}).has(seat):
		var tile := pillagers_tile(atlas, seat)
		if not tile.is_empty():
			data["pillagers"] = {"tile": tile, "since": due, "status": "threat"}
			events.append(world.record("combat", "Des pillards rôdent · " + Map.title(tile, Map.profile_of(atlas)),
				"Une petite bande campe à côté de la capitale. Elle ne détruit rien, mais la case reste menacée.", due))
	return events


static func _welcome(world: World, data: Dictionary, at: int) -> Dictionary:
	Strategy.ensure(world)
	var strategy: Dictionary = world.strategy_data
	var already: bool = strategy["heroes"].get(HERO) == true
	# Une formation de Maëlys déjà lancée est remboursée : elle arrive tout de suite.
	for job: Dictionary in strategy["training"].duplicate():
		if job.get("kind") == "hero" and job.get("id") == HERO:
			strategy["training"].erase(job)
			for resource: String in Strategy.HEROES[HERO]["cost"]:
				world.resources[resource] += Strategy.HEROES[HERO]["cost"][resource]
	strategy["heroes"][HERO] = true
	if Strategy.selected_hero(world).is_empty():
		strategy["selected_hero"] = HERO
	strategy["units"][GUARD] = int(strategy["units"][GUARD]) + GUARDS
	data["gift_at"] = at
	if not already:
		data["welcome_hero"] = HERO
	var hero: String = Strategy.HEROES[HERO]["name"]
	var detail := "L’Académie atteint le niveau II. %s et %s gardes s’installent à la caserne." % [hero, GUARDS]
	if already:
		detail = "L’Académie atteint le niveau II. %s gardes rejoignent %s à la caserne." % [GUARDS, hero]
	detail += " Vous pouvez maintenant mener deux chantiers à la fois."
	var entry := world.record("académie", "%s rejoint l’Académie" % hero, detail, at)
	entry["type"] = "first_steps"
	return entry


## Première case libre voisine de la capitale du siège, dans l’ordre des voisins.
static func pillagers_tile(atlas: Dictionary, seat: String) -> String:
	var capital: String = atlas["seats"][seat]["capital"]
	var lairs := Map.raid_sites(Map.profile_of(atlas))
	var reserved := {}
	for player: Dictionary in atlas["seats"].values():
		for city: String in player.get("claims", {}):
			reserved[player["claims"][city]["tile"]] = true
	for offset: Vector2i in Map.NEIGHBORS:
		var cell := Map.coordinates(capital) + offset
		var id := Map.key(cell)
		if not Map.valid(id) or Map.terrain(cell, Map.profile_of(atlas)) == "eau" or reserved.has(id) or id in lairs \
				or atlas["tiles"].has(id) or atlas.get("kingdoms", {}).has(id) or atlas.get("bot_tiles", {}).has(id):
			continue
		return id
	return ""


static func pillagers(world: World) -> Dictionary:
	return Strategy.pillagers(world)


## Vrai tant que la bande campe sur sa case.
static func threatening(world: World, tile := "") -> bool:
	var camp := pillagers(world)
	return camp.get("status") == "threat" and (tile.is_empty() or camp["tile"] == tile)


## Le héros offert à présenter avec la scène d’arrivée (vide si déjà formé avant).
static func welcome_hero(world: World) -> String:
	return str(state(world).get("welcome_hero", ""))
