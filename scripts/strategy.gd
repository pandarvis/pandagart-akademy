extends RefCounted

const Battle = preload("res://scripts/battle_engine.gd")
const ArmyLoadout = preload("res://scripts/army_loadout.gd")
const ArmyStats = preload("res://scripts/army_stats.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const RelicCatalog = preload("res://scripts/relic_catalog.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const Format = preload("res://scripts/ui_format.gd")
const DailyGoals = preload("res://scripts/daily_goals.gd")
const Map = preload("res://scripts/territory_map.gd")
const Progress = preload("res://scripts/hero_progress.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const StoryQuests = preload("res://scripts/story_quests.gd")

## Expérience des héros formés : {héros: {xp, level, rank}}. Le niveau et le rang se déduisent de l’XP
## (hero_progress.gd) ; ils sont enregistrés pour être lisibles dans la sauvegarde et la vallée.
## Une ancienne sauvegarde démarre chaque héros formé au niveau 1 avec 0 XP.
const PROGRESS_KEY := "hero_progress"
## Héros à l’étude à l’Académie : {héros: seconde de partie depuis laquelle l’étude n’a pas encore
## produit de point d’expérience}. Un héros à l’étude ne mène aucune troupe.
const STUDY_KEY := "hero_study"

## Plafond d’un combat d’expédition, en temps moteur (72 tours de référence) : le
## rythme selon la taille des armées change sa durée réelle, jamais son issue.
const BATTLE_LIMIT_SECONDS := 6 * 3600
const BATTLE_LIMIT_TURNS := 72
const GUIDED_GUARD_COUNT := 3
const INVALID_ARMY := "Choisissez des unités disponibles et indiquez un nombre entier positif pour chacune."
const ENCOUNTERS := {
	"foret": {"enemy": "Esprits des Lanternes", "terrain": "foret", "units": {"cerf_lanterne": 2}},
	"tour": {"enemy": "Garnison du Voile", "terrain": "colline",
		"description": "La garnison tient les hauteurs et garde l’accès au dépôt de cristaux.",
		"hero": "bastien", "units": {"fusilier": 4, "artilleur": 2}},
	# Premières minutes : battue par Maëlys et ses cinq gardes en une minute environ,
	# trop forte pour cinq gardes sans héros. Le terrain est celui de la case menacée.
	"pillards": {"enemy": "Bande de pillards", "terrain": "plaine",
		"description": "Une petite bande rôde à la lisière de vos terres. Elle ne détruit rien, mais la case reste menacée tant qu’elle y campe.",
		"units": {"fusilier": 4, "tirailleur": 1}},
}
const PILLAGERS := "pillards"
## Clé de strategy_data tenue par first_steps.gd (cadeau de Maëlys et pillards).
const FIRST_STEPS_KEY := "first_steps"

## Héros d’événement (hero_events.gd) : ils ne se forment pas et rejoignent l’Académie sur un exploit
## du joueur, une fois par partie. Leur fiche n’a ni niveau requis, ni durée, ni prix de formation.
## Les autres héros se forment au niveau d’Académie requis ; Maëlys est aussi offerte (first_steps.gd).
const JOIN_EVENT := "event"
## Héros de quête (story_quests.gd) : ils ne se forment pas non plus et rejoignent l’Académie au terme
## d’une quête scénarisée, selon le choix du joueur. Agathe est la première (décision du 2026-12-05).
const JOIN_QUEST := "quest"

## Formation d’un héros selon son niveau d’académie requis (indice 1 à 4), avant
## l’accélération de la bibliothèque. Un héros vaut 20 à 40 % d’effectifs en plus
## (army_catalog.gd) : il se forme en heures et coûte environ cinq gardes au niveau I.
## Une formation en cours garde l’échéance enregistrée à son lancement.
const HERO_TRAINING_SECONDS := [0, 2 * 3600, 4 * 3600, 8 * 3600, 12 * 3600]
const HEROES := {
	"flamme": {"name": "Maëlys Braisevive", "role": "Assaut", "description": "Concentre ses flammes pour infliger des dégâts immédiats.",
		"level": 1, "seconds": HERO_TRAINING_SECONDS[1], "cost": {"bois": 42, "herbes": 27}},
	"runes": {"name": "Orren Scriptorune", "role": "Barrière", "description": "Trace une barrière runique pour protéger sa troupe.",
		"level": 1, "seconds": HERO_TRAINING_SECONDS[1], "cost": {"bois": 54, "cristaux": 6}},
	"vie": {"name": "Liora Sèveclaire", "role": "Soin", "description": "Restaure la vigueur de ses compagnons pendant le combat.",
		"level": 2, "seconds": HERO_TRAINING_SECONDS[2], "cost": {"herbes": 60, "cristaux": 9}},
	"givre": {"name": "Nérée Gelargent", "role": "Contrôle", "description": "Gèle l’ennemi et interrompt sa riposte.",
		"level": 2, "seconds": HERO_TRAINING_SECONDS[2], "cost": {"pierre": 30, "cristaux": 12}},
	"ombre": {"name": "Sélène Pasdombre", "role": "Précision", "description": "Exploite les brèches dans les défenses adverses.",
		"level": 3, "seconds": HERO_TRAINING_SECONDS[3], "cost": {"bois": 72, "cristaux": 18}},
	"agathe": {"name": Catalog.HEROES["agathe"]["name"], "role": Catalog.HEROES["agathe"]["role"],
		"description": Catalog.HEROES["agathe"]["active"]["description"], "join": JOIN_QUEST},
	"silve": {"name": Catalog.HEROES["silve"]["name"], "role": Catalog.HEROES["silve"]["role"],
		"description": Catalog.HEROES["silve"]["active"]["description"],
		"level": 4, "seconds": HERO_TRAINING_SECONDS[4], "cost": {"herbes": 420, "cristaux": 72}},
	"izel": {"name": Catalog.HEROES["izel"]["name"], "role": Catalog.HEROES["izel"]["role"],
		"description": Catalog.HEROES["izel"]["active"]["description"], "join": JOIN_EVENT},
	"aubin": {"name": Catalog.HEROES["aubin"]["name"], "role": Catalog.HEROES["aubin"]["role"],
		"description": Catalog.HEROES["aubin"]["active"]["description"],
		"level": 4, "seconds": HERO_TRAINING_SECONDS[4], "cost": {"herbes": 360, "cristaux": 60}},
	"ysee": {"name": Catalog.HEROES["ysee"]["name"], "role": Catalog.HEROES["ysee"]["role"],
		"description": Catalog.HEROES["ysee"]["active"]["description"], "join": JOIN_EVENT},
	"constance": {"name": Catalog.HEROES["constance"]["name"], "role": Catalog.HEROES["constance"]["role"],
		"description": Catalog.HEROES["constance"]["active"]["description"], "join": JOIN_EVENT},
	"bastien": {"name": Catalog.HEROES["bastien"]["name"], "role": Catalog.HEROES["bastien"]["role"],
		"description": Catalog.HEROES["bastien"]["active"]["description"], "join": JOIN_EVENT},
}

const UNITS := {
	"garde": {"name": "Garde", "role": "Défense", "description": "Protège la première ligne avec son bouclier d’ardoise.",
		"level": 1, "seconds": 16, "cost": Catalog.GUARD_TRAINING_COST},
	"arcaniste": {"name": "Arcaniste", "role": "Soutien magique", "description": "Frappe avec un prisme dont la magie s’amplifie en forêt.",
		"level": 2, "seconds": 24, "cost": {"herbes": 5, "cristaux": 2}},
	"eclaireur": {"name": "Éclaireur", "role": "Mobilité", "description": "Prend l’initiative et tire rapidement à l’arc court.",
		"level": 1, "seconds": 13, "cost": {"bois": 5, "herbes": 3}},
	"veille_vitrail": {"name": Catalog.UNITS["veille_vitrail"]["name"], "role": "Élite · Cercle de l’Aube",
		"description": Catalog.UNITS["veille_vitrail"]["description"],
		"level": 5, "seconds": 180, "cost": {"cristaux": 40, "ambre_de_lisiere": 8}},
	"portier_du_four": {"name": Catalog.UNITS["portier_du_four"]["name"], "role": "Élite · Pacte des Cendres",
		"description": Catalog.UNITS["portier_du_four"]["description"],
		"level": 5, "seconds": 180, "cost": {"cristaux": 40, "givre_de_scories": 8}},
	"guide_du_relais": {"name": Catalog.UNITS["guide_du_relais"]["name"], "role": "Élite · Royaumes humains",
		"description": Catalog.UNITS["guide_du_relais"]["description"],
		"level": 5, "seconds": 180, "cost": {"cristaux": 40, "foudre_de_veine": 8}},
}

const TRADE_GOODS := ["bois", "herbes", "cristaux", "pierre"]
# Les vivres et le fer sont cotés par le modèle. La liste de l’interface
# actuelle reste limitée aux ressources qu’elle sait afficher.
const MARKET_GOODS := ["bois", "herbes", "cristaux", "pierre", "vivres", "fer"]
const CITIES := {
	"aube": {"name": "Clairval", "seconds": 28, "tax": 0.08, "storage": 36, "offset": 0},
	"cendres": {"name": "Cendrecime", "seconds": 42, "tax": 0.13, "storage": 42, "offset": 2},
	"regain": {"name": "Haut-Regain", "seconds": 100, "tax": 0.09, "storage": 42, "offset": 1},
	"silex": {"name": "Silexbourg", "seconds": 138, "tax": 0.10, "storage": 44, "offset": 3},
	"brume": {"name": "Brumelac", "seconds": 160, "tax": 0.12, "storage": 38, "offset": 4},
	"cerf": {"name": "Val-du-Cerf", "seconds": 154, "tax": 0.08, "storage": 36, "offset": 5},
}

const MARKET_PERIOD := 90
const SUPPLY_SWING := [0, 3, 6, 2, -4, -2]
const TRADE_SPREAD := 0.10


static func ensure(world) -> void:
	var data: Dictionary = world.strategy_data
	for key in ["heroes", "units", "markets"]:
		if not data.get(key) is Dictionary:
			data[key] = {}
	for key in ["training", "shipments"]:
		if not data.get(key) is Array:
			data[key] = []
	for id in UNITS:
		var count: Variant = data["units"].get(id, 0)
		data["units"][id] = maxi(int(count), 0) if _number(count) else 0
	var active: Variant = data.get("selected_hero", "")
	if not active is String or not HEROES.has(active) or data["heroes"].get(active) != true:
		data["selected_hero"] = ""
	_ensure_progress(world)
	data["training"] = data["training"].filter(_valid_training)
	data["shipments"] = data["shipments"].filter(_valid_shipment)
	for queue in ["training", "shipments"]:
		for job in data[queue]:
			var started: Variant = job.get("started_at")
			var finish := int(job["due_at"])
			if not _number(started) or int(started) <= 0 or int(started) >= finish:
				job["started_at"] = maxi(1, mini(world.now, finish - 1))
	sync_markets(world, world._deposit_map(), world.now)
	_migrate_combat(world)


static func selected_hero(world) -> String:
	return world.strategy_data["selected_hero"]


static func army(world) -> Dictionary:
	var available := {}
	for id in UNITS:
		available[id] = world.strategy_data["units"][id]
	return available


static func valid_saved_battle(data: Dictionary) -> bool:
	if not data.has("battle"):
		return true
	var encounter: Variant = data["battle"]
	if not encounter is Dictionary or not ENCOUNTERS.has(encounter.get("site")) or not encounter.get("reward") is Dictionary:
		return false
	for good in encounter["reward"]:
		var amount: Variant = encounter["reward"][good]
		if good not in ["bois", "herbes", "cristaux"] or not _number(amount) or amount < 0:
			return false
	if encounter.has("report"):
		return Battle.valid_saved_report(encounter["report"])
	var log_entries: Variant = encounter.get("log")
	if not log_entries is Array or not Battle.valid_saved_state(encounter.get("state")):
		return false
	var state: Dictionary = encounter["state"]
	if encounter.has("reward_reserved") and not encounter["reward_reserved"] is bool:
		return false
	if state["elapsed_ms"] > BATTLE_LIMIT_SECONDS * 1000:
		return false
	for entry in log_entries:
		if not entry is Dictionary or entry.get("role") not in Battle.ROLES \
				or not entry.get("struck") is bool or not entry.get("activated") is bool \
				or not _number(entry.get("losses")) or entry["losses"] < 0:
			return false
	return true


static func battle(world) -> Dictionary:
	var encounter: Variant = world.strategy_data.get("battle")
	if not encounter is Dictionary or not ENCOUNTERS.has(encounter.get("site")) or not encounter.get("reward") is Dictionary:
		return {}
	if encounter.has("report"):
		return encounter if encounter["report"] is Dictionary and encounter["report"].get("forces") is Dictionary else {}
	var state: Variant = encounter.get("state")
	if not state is Dictionary or not encounter.get("log") is Array or not state.get("forces") is Dictionary:
		return {}
	return encounter


static func battle_active(world) -> bool:
	var encounter := battle(world)
	return not encounter.is_empty() and not encounter.has("report")


static func battle_blocker(world, site: String) -> String:
	if not ENCOUNTERS.has(site):
		return "Repère inconnu."
	if not battle(world).is_empty() or world.jobs.has("expédition"):
		return "Une expédition est déjà engagée."
	if site == "tour" and world.building_level("academie") < 2:
		return "Académie niveau 2 requis."
	if site == PILLAGERS and pillagers(world).get("status") != "threat":
		return "Aucun pillard en vue."
	if selected_hero(world).is_empty():
		if not studying(world).is_empty():
			return "Votre héros étudie à l’Académie : rappelez-le ou choisissez-en un autre."
		return "Formez un héros à l’académie."
	if hero_in_war(world, selected_hero(world)):
		return "Ce héros est déjà engagé sur la carte."
	if garrison(world).is_empty():
		return "Formez des unités à l’académie."
	return ""


static func start_battle(world, site: String, requested: Dictionary) -> Dictionary:
	var blocker := battle_blocker(world, site)
	if not blocker.is_empty():
		return _failure(blocker)
	var troops := _available_units(world, requested)
	if troops.is_empty():
		return _failure(INVALID_ARMY)
	var data: Dictionary = world.strategy_data
	var context := combat_context(world, selected_hero(world))
	var encounter: Dictionary = ENCOUNTERS[site]
	var terrain: String = encounter["terrain"]
	if site == PILLAGERS:
		terrain = Map.terrain(Map.coordinates(pillagers(world)["tile"]))
	var state := Battle.begin({"units": troops, "context": context},
		{"units": encounter["units"], "context": {"hero": encounter.get("hero", "")}}, terrain, world.now)
	Battle.pace_by_size(state)
	if not world.spend(world.expedition_cost(site)):
		return _failure("Ressources insuffisantes.")
	_reserve_units(world, troops)
	# Chasser les pillards ne consomme aucun crédit de butin : leur prime est offerte.
	var reserved: bool = site == PILLAGERS or world.reserve_expedition_reward()
	data["battle"] = {"site": site, "state": state, "log": [], "reward": {}, "reward_reserved": reserved}
	return {"ok": true} if reserved else {"ok": true, "message": Format.expedition_reward_notice(world.expedition_reward_wait())}


static func reinforce_battle(world, id: String, count: int) -> Dictionary:
	var encounter := battle(world)
	var troops := _available_units(world, {id: count})
	if troops.is_empty():
		return _failure("Ces unités ne sont pas disponibles en réserve.")
	var state: Dictionary = encounter.get("state", {})
	if not Battle.reinforce(state, "attacker", "attacker", troops):
		return _failure("Cette bataille est terminée.")
	_reserve_units(world, troops)
	return {"ok": true, "message": "Les renforts ont rejoint la bataille."}


static func close_battle(world) -> bool:
	var encounter := battle(world)
	if not encounter.has("report"):
		return false
	var summary := {}
	for key in ["site", "report", "reward", "wounded_return", "finished_at", "legacy", "hero_xp"]:
		if encounter.has(key):
			summary[key] = encounter[key]
	world.strategy_data["last_battle_result"] = summary.duplicate(true)
	return world.strategy_data.erase("battle")


static func last_battle_result(world, site := "", finished_at := 0) -> Dictionary:
	var summary: Variant = world.strategy_data.get("last_battle_result")
	if not summary is Dictionary or not summary.has("report") or not valid_saved_battle({"battle": summary}):
		return {}
	if not site.is_empty() and summary["site"] != site:
		return {}
	if finished_at > 0 and summary.get("finished_at", 0) != finished_at:
		return {}
	return summary


## Met à jour la bataille et indique la seconde où la cité doit recevoir les
## blessés. Le moteur conserve la durée précise au millième dans son bilan.
static func advance_battle(world, timestamp: int) -> int:
	var encounter := battle(world)
	if encounter.is_empty() or encounter.has("report"):
		return -1
	var state: Dictionary = encounter["state"]
	var started_at := int(state["started_at"])
	var elapsed_ms := int(state["elapsed_ms"])
	var limit_ms := BATTLE_LIMIT_SECONDS * 1000
	# L’horloge réelle devient du temps moteur au rythme propre de la bataille.
	var target_ms := mini(Battle.engine_ms_at(state, (timestamp - started_at) * 1000), limit_ms)
	if target_ms > elapsed_ms:
		Battle.advance_logged(state, (target_ms - elapsed_ms) / 1000.0, encounter["log"])
	elapsed_ms = int(state["elapsed_ms"])
	if elapsed_ms == limit_ms:
		state["status"] = "finished"
	if state["status"] == "finished":
		return maxi(world.now, started_at + ceili(Battle.real_ms_of(state, elapsed_ms) / 1000.0))
	return -1


## Clôt la bataille d’expédition. Le héros qui la menait gagne de l’expérience selon l’issue et la
## taille de l’adversaire, sans rien perdre en cas de défaite ; ses passages de niveau sont ajoutés
## à level_events (entrées de chronique).
static func settle_battle(world, level_events: Array = []) -> Dictionary:
	var encounter := battle(world)
	var report := Battle.report(encounter["state"])
	var player: Dictionary = report["forces"]["attacker"]
	encounter["wounded_return"] = return_troops(world, player["sources"][player["owner"]])
	var hero: String = encounter["state"]["forces"]["attacker"]["context"].get("hero", "")
	var outcome := {"attacker": "victory", "defender": "defeat"}.get(report["winner"], "draw") as String
	var gain := award_battle_xp(world, hero, outcome, engaged(report, "defender"), world.now)
	if not gain.is_empty():
		level_events.append_array(gain["events"])
		encounter["hero_xp"] = gain.duplicate()
		encounter["hero_xp"].erase("events")
	var result := "Bataille indécise"
	match report["winner"]:
		"attacker":
			result = "Victoire"
			DailyGoals.note(world.academy_goals, "victory", 1)
			HeroEvents.note_expedition_victory(world, encounter["site"], world.now)
			if encounter.get("reward_reserved", true):
				encounter["reward"] = world.expedition_loot(encounter["site"])
			for resource in encounter["reward"]:
				world.resources[resource] += encounter["reward"][resource]
		"defender":
			result = "Défaite"
	var site: String = encounter["site"]
	if report["winner"] != "attacker" and encounter.get("reward_reserved", false) and site != PILLAGERS:
		world.refund_expedition_reward()
	if site == PILLAGERS and report["winner"] == "attacker":
		var camp := pillagers(world)
		camp["status"] = "defeated"
		camp["defeated_at"] = world.now
	encounter["report"] = report
	encounter["finished_at"] = world.now
	encounter.erase("reward_reserved")
	var detail := "%s survivants · %s blessés rentrés · %s morts" % [player["survivors"], player["wounded"], player["dead"]]
	if site == PILLAGERS and report["winner"] == "attacker":
		detail += " · La case est libre : vous pouvez la rattacher."
	# L’XP gagnée reste hors du détail, que le bilan d’absence relit (pertes) : le résultat du combat
	# l’affiche (hero_xp) et chaque niveau atteint a sa propre entrée de chronique.
	return world.record("combat", result + " · " + world.EXPEDITIONS[site]["name"], detail)


## Bande de pillards des premières minutes : {tile, since, status (threat ou
## defeated), defeated_at?}. Vide tant qu’elle n’est pas apparue.
static func pillagers(world) -> Dictionary:
	var steps: Variant = world.strategy_data.get(FIRST_STEPS_KEY)
	var camp: Variant = steps.get("pillagers") if steps is Dictionary else null
	return camp if camp is Dictionary and camp.get("tile") is String and Map.valid(camp["tile"]) else {}


static func _available_units(world, requested: Dictionary) -> Dictionary:
	var troops := {}
	var stock: Dictionary = world.strategy_data["units"]
	for id in requested:
		var count: Variant = requested[id]
		if not UNITS.has(id) or not _number(count) or count != floorf(count) \
			or count < 1 or count > mini(int(stock[id]), ArmyStats.MAX_UNIT_COUNT):
			return {}
		troops[id] = int(count)
	return troops


static func _reserve_units(world, troops: Dictionary) -> void:
	for id in troops:
		world.strategy_data["units"][id] = int(world.strategy_data["units"][id]) - troops[id]


static func combat_context(world, hero: String) -> Dictionary:
	var data: Dictionary = world.strategy_data
	var artifacts: Variant = data.get("hero_artifacts", {})
	artifacts = artifacts.get(hero, []) if artifacts is Dictionary else []
	var weapons: Variant = data.get("equipped_weapons", {})
	var base := {"hero": hero}
	if not hero.is_empty():
		base["hero_level"] = hero_level(world, hero)
	return ArmyLoadout.context_for(world.military_technologies(), artifacts if artifacts is Array else [],
		weapons if weapons is Dictionary else {}, base)


static func hero_artifact(world, hero: String) -> String:
	var assignments := _equipment(world, "hero_artifacts")
	var items: Variant = assignments.get(hero)
	if items is Array and not items.is_empty() and items[0] is String:
		return items[0]
	return ""


static func unit_weapon(world, unit: String) -> String:
	var id: Variant = _equipment(world, "equipped_weapons").get(unit)
	return id if id is String else ""


static func artifact_blocker(world, hero: String, id: String) -> String:
	var roster: Variant = world.strategy_data.get("heroes")
	if not HEROES.has(hero) or not roster is Dictionary or roster.get(hero) != true:
		return "Ce héros doit terminer sa formation."
	if hero_in_war(world, hero) or (battle_active(world) and selected_hero(world) == hero):
		return "Ce héros est déjà engagé."
	if id.is_empty():
		return "Aucun artefact porté." if hero_artifact(world, hero).is_empty() else ""
	var spec: Dictionary = RelicCatalog.ARTIFACTS.get(id, {})
	if spec.is_empty() or id not in world.forged_items():
		return "Cet artefact n’est pas dans la réserve."
	if not RelicCatalog.fits_hero(spec, hero):
		if spec.has("hero"):
			return "Réservé à %s." % Catalog.HEROES[spec["hero"]]["name"]
		return "Cet artefact est réservé à une autre faction."
	for bearer: String in _equipment(world, "hero_artifacts"):
		if bearer != hero and hero_artifact(world, bearer) == id:
			return "Déjà porté par %s." % Catalog.HEROES.get(bearer, {}).get("name", bearer)
	return ""


static func equip_artifact(world, hero: String, id: String) -> Dictionary:
	var blocker := artifact_blocker(world, hero, id)
	if not blocker.is_empty():
		return _failure(blocker)
	var assignments := _equipment(world, "hero_artifacts")
	if id.is_empty():
		assignments.erase(hero)
	else:
		assignments[hero] = [id]
	world.strategy_data["hero_artifacts"] = assignments
	return {"ok": true, "message": "Artefact retiré." if id.is_empty() else "Artefact équipé."}


static func weapon_blocker(world, unit: String, id: String) -> String:
	if not UNITS.has(unit):
		return "Ce type d’unité ne peut pas être recruté dans la cité."
	if id.is_empty():
		return "Aucune arme affectée." if unit_weapon(world, unit).is_empty() else ""
	var spec: Dictionary = RelicCatalog.WEAPONS.get(id, {})
	if spec.is_empty() or id not in world.forged_items():
		return "Cette arme n’est pas dans la réserve."
	var faction: String = Catalog.UNITS[unit]["faction"]
	if unit not in spec["units"] or spec.get("faction", faction) != faction:
		return "Cette arme est incompatible avec ce type d’unité."
	for target: String in _equipment(world, "equipped_weapons"):
		if target != unit and unit_weapon(world, target) == id:
			return "Déjà attribuée à %s." % Catalog.UNITS.get(target, {}).get("name", target)
	return ""


static func equip_weapon(world, unit: String, id: String) -> Dictionary:
	var blocker := weapon_blocker(world, unit, id)
	if not blocker.is_empty():
		return _failure(blocker)
	var assignments := _equipment(world, "equipped_weapons")
	if id.is_empty():
		assignments.erase(unit)
	else:
		assignments[unit] = id
	world.strategy_data["equipped_weapons"] = assignments
	return {"ok": true, "message": "Arme retirée." if id.is_empty() else "Arme attribuée."}


static func _equipment(world, key: String) -> Dictionary:
	var assignments: Variant = world.strategy_data.get(key)
	return assignments if assignments is Dictionary else {}


static func hero_in_war(world, hero: String) -> bool:
	return world.strategy_data.get("war_heroes", {}).has(hero)


static func war_troops(world, requested: Dictionary) -> Dictionary:
	return _available_units(world, requested)


static func garrison(world) -> Dictionary:
	var troops := {}
	for id: String in UNITS:
		var count := mini(int(world.strategy_data["units"][id]), ArmyStats.MAX_UNIT_COUNT)
		if count > 0:
			troops[id] = count
	return troops


static func reserve_for_war(world, troops: Dictionary, hero: String, war_id: String) -> void:
	_reserve_units(world, troops)
	if not hero.is_empty():
		if not world.strategy_data.has("war_heroes"):
			world.strategy_data["war_heroes"] = {}
		world.strategy_data["war_heroes"][hero] = war_id


static func release_war_hero(world, hero: String, war_id: String) -> void:
	var reserved: Dictionary = world.strategy_data.get("war_heroes", {})
	if reserved.get(hero) == war_id:
		reserved.erase(hero)
	if reserved.is_empty():
		world.strategy_data.erase("war_heroes")


static func return_troops(world, source: Dictionary) -> Dictionary:
	var stock: Dictionary = world.strategy_data["units"]
	for id in source.get("survivors", {}):
		stock[id] = int(stock.get(id, 0)) + int(source["survivors"][id])
	var wounded := 0
	for quantity in source.get("wounded", {}).values():
		wounded += int(quantity)
	var admitted: int = world.receive_wounded(wounded)
	return {"admitted": admitted, "waiting": wounded - admitted}


static func _migrate_combat(world) -> void:
	var data: Dictionary = world.strategy_data
	var legacy: Variant = data.get("combat")
	data.erase("combat")
	if not legacy is Dictionary or not battle(world).is_empty() or not ENCOUNTERS.has(legacy.get("site")):
		return
	var troops: Variant = legacy.get("army", {})
	# L’ancien état contenait une copie de la réserve, sans en retirer d’unités.
	var state := Battle.begin({"units": troops if troops is Dictionary else {}}, {}, "", world.now)
	state["status"] = "finished"
	state["winner"] = ""
	var status: String = legacy.get("status", "") if legacy.get("status") is String else ""
	data["battle"] = {"site": legacy["site"], "legacy": true, "reward": {},
		"report": Battle.report(state)}
	if status == "victory" or status == "defeat":
		data["battle"]["report"]["winner"] = "attacker" if status == "victory" else "defender"
		if status == "victory" and legacy.get("reward") is Dictionary:
			data["battle"]["reward"] = legacy["reward"].duplicate()


static func hero_status(world, id: String) -> Dictionary:
	var status := {"trained": false, "selected": false, "training": false, "due_at": 0, "can_train": false, "can_select": false, "message": "Héros inconnu."}
	if not HEROES.has(id):
		return status
	var spec: Dictionary = HEROES[id]
	var job := _training_job(world, "hero")
	status["trained"] = world.strategy_data["heroes"].get(id) == true
	status["selected"] = selected_hero(world) == id
	status["studying"] = is_studying(world, id)
	var deployed := battle_active(world) or hero_in_war(world, id)
	status["can_select"] = status["trained"] and not deployed and not status["studying"]
	status["training"] = job.get("id") == id
	status["due_at"] = int(job["due_at"]) if status["training"] else 0
	status["seconds"] = _faster(int(spec.get("seconds", 0)), world.building_level("bibliotheque"), 0.12)
	status["event"] = joins_by_event(id)
	status["quest"] = joins_by_quest(id)
	status["lost"] = status["quest"] and not status["trained"] and StoryQuests.is_lost(world, id)
	if status["selected"]:
		status["message"] = "En bataille." if deployed else "À la tête de la troupe"
	elif status["studying"]:
		status["message"] = "À l’étude à l’Académie."
	elif status["trained"]:
		status["message"] = "Votre héros combat déjà." if deployed else "Prêt à partir."
	elif status["training"]:
		status["message"] = "Formation en cours."
	elif status["lost"]:
		status["message"] = "A quitté l’Académie."
	elif status["quest"]:
		# Pas de formation : le héros rejoint l’Académie au terme d’une quête (story_quests.gd).
		status["message"] = "Rejoint l’Académie au terme d’une quête."
	elif status["event"]:
		# Pas de formation : le héros rejoint l’Académie sur un exploit (hero_events.gd).
		status["message"] = "Rejoint l’Académie sur un exploit."
	else:
		status["message"] = _training_requirement(world, "hero", spec, job)
		if status["message"].is_empty() and not _can_afford(world, spec["cost"]):
			status["message"] = "Ressources insuffisantes."
		status["can_train"] = status["message"].is_empty()
	return status


## Vrai pour un héros qui ne se forme pas : il rejoint l’Académie sur un exploit (hero_events.gd) ou au
## terme d’une quête (story_quests.gd).
static func joins_by_event(id: String) -> bool:
	return HEROES.get(id, {}).get("join", "") in [JOIN_EVENT, JOIN_QUEST]


## Vrai pour un héros qui rejoint l’Académie au terme d’une quête scénarisée (story_quests.gd).
static func joins_by_quest(id: String) -> bool:
	return HEROES.get(id, {}).get("join", "") == JOIN_QUEST


static func unit_status(world, id: String) -> Dictionary:
	var status := {"count": 0, "training": false, "quantity": 0, "due_at": 0, "can_train": false, "max_train": 0, "message": "Troupe inconnue."}
	if not UNITS.has(id):
		return status
	var spec: Dictionary = UNITS[id]
	var job := _training_job(world, "unit")
	status["count"] = int(world.strategy_data["units"][id])
	status["training"] = job.get("id") == id
	status["due_at"] = int(job["due_at"]) if status["training"] else 0
	status["quantity"] = int(job["quantity"]) if status["training"] else 0
	status["seconds"] = _faster(int(spec["seconds"]), world.building_level("caserne"), 0.12)
	status["message"] = _training_requirement(world, "unit", spec, job)
	if status["message"].is_empty():
		var limit := 2 + 2 * clampi(world.building_level("academie"), 1, 24)
		for resource in spec["cost"]:
			limit = _affordable_quantity(world, resource, int(spec["cost"][resource]), limit)
		status["max_train"] = limit
		status["can_train"] = limit > 0
		if limit == 0:
			status["message"] = "Ressources insuffisantes."
	return status


static func train_hero(world, id: String) -> Dictionary:
	var status := hero_status(world, id)
	if not status["can_train"]:
		return _failure(status["message"])
	var spec: Dictionary = HEROES[id]
	if not world.spend(spec["cost"]):
		return _failure("Ressources insuffisantes.")
	var due_at: int = world.now + int(status["seconds"])
	world.strategy_data["training"].append({"kind": "hero", "id": id, "quantity": 1, "started_at": world.now, "due_at": due_at})
	return {"ok": true, "message": "Formation de %s lancée." % spec["name"], "due_at": due_at}


static func select_hero(world, id: String) -> Dictionary:
	if not HEROES.has(id) or world.strategy_data["heroes"].get(id) != true:
		return _failure("Ce héros doit terminer sa formation.")
	if id != selected_hero(world) and battle_active(world):
		return _failure("Votre héros combat déjà.")
	if hero_in_war(world, id):
		return _failure("Ce héros est déjà engagé sur la carte.")
	if is_studying(world, id):
		return _failure("Ce héros étudie à l’Académie : rappelez-le d’abord.")
	world.strategy_data["selected_hero"] = id
	return {"ok": true, "message": "%s dirige votre troupe." % HEROES[id]["name"]}


static func train_units(world, id: String, quantity: int = 1) -> Dictionary:
	var status := unit_status(world, id)
	if not status["can_train"]:
		return _failure(status["message"])
	if quantity < 1 or quantity > int(status["max_train"]):
		return _failure("Vous pouvez former de 1 à %s unités." % status["max_train"])
	var spec: Dictionary = UNITS[id]
	var price := {}
	for resource in spec["cost"]:
		price[resource] = int(spec["cost"][resource]) * quantity
	if not world.spend(price):
		return _failure("Ressources insuffisantes.")
	var duration := int(status["seconds"]) * quantity
	var due_at: int = world.now + duration
	world.strategy_data["training"].append({"kind": "unit", "id": id, "quantity": quantity, "started_at": world.now, "due_at": due_at})
	return {"ok": true, "message": "Formation lancée pour %s × %s." % [quantity, spec["name"]], "due_at": due_at}


static func trade_quote(world, city: String, good: String, quantity: int = 1) -> Dictionary:
	if not CITIES.has(city) or not MARKET_GOODS.has(good):
		return _failure("Destination ou marchandise inconnue.")
	var spec: Dictionary = CITIES[city]
	var market := _update_market(world, city, world._deposit_map(), world.now)
	if market.is_empty():
		return _failure("Le comptoir de %s est fermé depuis la conquête du royaume." % spec["name"])
	var stock := int(market["stock"][good])
	var market_level := clampi(world.building_level("marche"), 0, 10)
	var storage := int(spec["storage"])
	var demand := maxi(0, storage - stock)
	var balance := float(market["balance"][good])
	var cycle := int(market["cycle"])
	var season := float(SUPPLY_SWING[posmod(cycle + int(spec["offset"]) + MARKET_GOODS.find(good), SUPPLY_SWING.size())])
	var scarcity := clampf(-balance / 100.0, -0.3, 0.3)
	var priced_stock := mini(stock, storage)
	var reference := float(Bots.PRICES[good]) * (1.0 + scarcity + 0.6 * (0.5 - float(priced_stock) / storage) - season * 0.025)
	var tax := maxf(0.03, float(spec["tax"]) - 0.01 * market_level)
	var prices := Bots.trade_prices(good, ceili(reference * (1.0 + TRADE_SPREAD + tax)),
		floori(reference * (1.0 - TRADE_SPREAD - tax)))
	var buy := prices.x
	var sell := prices.y
	var capacity := 6 + 4 * market_level
	var route_limit := 1 + mini(market_level, 3)
	var open_routes: int = world.strategy_data["shipments"].size()
	var available_capacity := capacity if open_routes < route_limit else 0
	var max_buy := _affordable_quantity(world, "ecus", buy, mini(available_capacity, stock))
	var max_sell := _affordable_quantity(world, good, 1, mini(available_capacity, demand))
	var seconds := _faster(int(spec["seconds"]), world.building_level("ecurie"), 0.10)
	var valid_quantity := quantity >= 1 and quantity <= capacity
	var priced_quantity := quantity if valid_quantity else 0
	var message := ""
	if not valid_quantity:
		message = "Une caravane peut transporter de 1 à %s unités." % capacity
	elif available_capacity == 0:
		message = "Toutes les caravanes sont en route."
	return {"ok": valid_quantity, "message": message, "city": city, "good": good, "quantity": quantity,
		"buy": buy, "sell": sell, "buy_total": buy * priced_quantity, "sell_total": sell * priced_quantity,
		"stock": stock, "demand": demand, "balance": balance, "capacity": capacity, "seconds": seconds, "tax": tax,
		"max_buy": max_buy, "max_sell": max_sell, "open_routes": open_routes, "route_limit": route_limit}


static func dispatch_trade(world, city: String, good: String, side: String, quantity: int = 1) -> Dictionary:
	if side != "buy" and side != "sell":
		return _failure("Choisissez un achat ou une vente.")
	var quote := trade_quote(world, city, good, quantity)
	if not quote["ok"] or quote["open_routes"] >= quote["route_limit"]:
		return _failure(quote["message"])
	var is_buy := side == "buy"
	var total := int(quote[side + "_total"])
	var stock_limit := int(quote["stock"] if is_buy else quote["demand"])
	if quantity > stock_limit:
		return _failure("Le partenaire n’a que %s unités en stock." % stock_limit if is_buy else "Le partenaire n’accepte que %s unités." % stock_limit)
	var due_at: int = world.now + int(quote["seconds"])
	var shipment := {"city": city, "good": good, "side": side, "quantity": quantity,
		"total": total, "unit_price": int(quote[side]), "started_at": world.now, "due_at": due_at}
	if not _valid_shipment(shipment):
		return _failure("Ce contrat ne peut pas être enregistré. Demandez une nouvelle cotation.")
	var payment := {"ecus": total} if is_buy else {good: quantity}
	if not world.spend(payment):
		return _failure("Écus insuffisants." if is_buy else "Marchandises insuffisantes.")
	var market: Dictionary = world.strategy_data["markets"][city]
	market["stock"][good] = int(quote["stock"]) + (-quantity if is_buy else quantity)
	world.strategy_data["shipments"].append(shipment)
	return {"ok": true, "message": "Caravane en route vers %s." % CITIES[city]["name"], "due_at": due_at, "total": total}


static func advance(world, _since: int) -> Array:
	var data: Dictionary = world.strategy_data
	var ready: Array = []
	for queue in ["training", "shipments"]:
		var pending: Array = []
		for job in data[queue]:
			if int(job["due_at"]) <= world.now:
				ready.append(job.merged({"kind": "shipment"}, true) if queue == "shipments" else job)
			else:
				pending.append(job)
		data[queue] = pending
	ready.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["due_at"]) < int(b["due_at"]))
	var events: Array = []
	for job in ready:
		var due_at := int(job["due_at"])
		var quantity := int(job["quantity"])
		match job.get("kind", "shipment"):
			"hero":
				var id: String = job["id"]
				data["heroes"][id] = true
				_ensure_progress(world)
				if selected_hero(world).is_empty():
					data["selected_hero"] = id
				events.append(world.record("académie", "%s termine sa formation" % HEROES[id]["name"], "Le héros est prêt pour les expéditions.", due_at))
			"unit":
				var id: String = job["id"]
				data["units"][id] = int(data["units"][id]) + quantity
				events.append(world.record("académie", "Une troupe rejoint l’armée", "%s × %s disponibles pour les expéditions." % [quantity, UNITS[id]["name"]], due_at))
			"shipment":
				HeroEvents.note_caravan(world, due_at)
				var good: String = job["good"]
				var total := int(job["total"])
				var detail: String
				if job["side"] == "buy":
					world.resources[good] = float(world.resources[good]) + quantity
					detail = "Livraison de %s × %s pour %s écus réglés au départ." % [quantity, good, total]
				else:
					world.resources["ecus"] = float(world.resources["ecus"]) + total
					detail = "Vente de %s × %s pour %s écus." % [quantity, good, total]
				events.append(world.record("commerce", "Retour de %s" % CITIES[job["city"]]["name"], detail, due_at))
	events.append_array(_accrue_study(world))
	sync_markets(world, world._deposit_map(), world.now)
	return events


# --- Progression des héros : expérience, niveaux, rangs et étude à l’Académie -----------------

static func _progress_book(world) -> Dictionary:
	var book: Variant = world.strategy_data.get(PROGRESS_KEY)
	return book if book is Dictionary else {}


static func hero_xp(world, id: String) -> int:
	var entry: Variant = _progress_book(world).get(id)
	return int(entry.get("xp", 0)) if entry is Dictionary and _number(entry.get("xp")) else 0


static func hero_level(world, id: String) -> int:
	return Progress.level_for(hero_xp(world, id))


static func hero_rank(world, id: String) -> int:
	return Progress.rank_for(hero_level(world, id))


## Fiche de progression : Progress.describe (niveau, rang, barre d’XP), plus l’étude en cours et, pour un
## héros à l’étude, la seconde de partie où il atteindra le prochain niveau (level_at) et le prochain
## rang (next_rank, rank_at).
static func hero_progress(world, id: String) -> Dictionary:
	var xp := hero_xp(world, id)
	var info := Progress.describe(xp)
	info["studying"] = is_studying(world, id)
	if info["studying"] and info["level"] < Progress.MAX_LEVEL:
		var mark := int(_study_book(world)[id])
		info["level_at"] = Progress.study_eta(xp, mark, int(info["next"]))
		var next_rank: int = mini(int(info["rank"]) + 1, Progress.MAX_RANK)
		info["next_rank"] = next_rank
		info["rank_at"] = Progress.study_eta(xp, mark, Progress.xp_for(next_rank * Progress.RANK_EVERY))
	return info


## Combattants engagés par un camp d’une bataille (effectifs initiaux et renforts).
static func engaged(report: Dictionary, role: String) -> int:
	var force: Dictionary = report.get("forces", {}).get(role, {})
	return int(force.get("initial", 0)) + int(force.get("reinforcements", 0))


## Expérience d’une bataille menée par un héros du joueur (expédition, campagne ou défense d’une case).
## outcome : victory, draw ou defeat vu de son camp ; une défaite rapporte un peu et ne retire rien.
static func award_battle_xp(world, hero: String, outcome: String, enemies: int, at: int) -> Dictionary:
	return gain_xp(world, hero, Progress.battle_xp(outcome, enemies), at)


## Ajoute de l’expérience à un héros formé. Renvoie {} si rien n’est gagné, sinon {hero, xp, from_level,
## to_level, from_rank, to_rank, events} ; events contient une entrée de chronique par niveau atteint.
static func gain_xp(world, hero: String, amount: int, at: int) -> Dictionary:
	var roster: Variant = world.strategy_data.get("heroes")
	if amount <= 0 or not HEROES.has(hero) or not roster is Dictionary or roster.get(hero) != true:
		return {}
	var before := hero_xp(world, hero)
	var after := mini(before + amount, Progress.xp_for(Progress.MAX_LEVEL))
	if after == before:
		return {}
	_write_progress(world, hero, after)
	var from_level := Progress.level_for(before)
	var to_level := Progress.level_for(after)
	var events: Array = []
	for level in range(from_level + 1, to_level + 1):
		events.append(_level_record(world, hero, level, at))
	return {"hero": hero, "xp": after - before, "from_level": from_level, "to_level": to_level,
		"from_rank": Progress.rank_for(from_level), "to_rank": Progress.rank_for(to_level), "events": events}


## « Maëlys +14 XP », suivi du nouveau niveau et du rang s’il change.
static func xp_caption(gain: Dictionary) -> String:
	var first_name := String(HEROES[gain["hero"]]["name"]).get_slice(" ", 0)
	var caption := "%s +%d XP" % [first_name, int(gain["xp"])]
	if int(gain["to_level"]) > int(gain["from_level"]):
		caption += " · niveau %d" % int(gain["to_level"])
		if int(gain["to_rank"]) > int(gain["from_rank"]):
			caption += " · rang " + Progress.rank_name(int(gain["to_rank"]))
	return caption


static func _level_record(world, hero: String, level: int, at: int) -> Dictionary:
	var name: String = HEROES[hero]["name"]
	if level % Progress.RANK_EVERY == 0:
		return world.record("académie", "%s atteint le rang %s" % [name, Progress.rank_name(Progress.rank_for(level))],
			"Niveau %d : sa passive et son active se renforcent." % level, at)
	return world.record("académie", "%s passe au niveau %d" % [name, level], "Son apport à l’armée grandit un peu.", at)


static func _write_progress(world, hero: String, xp: int) -> void:
	if not world.strategy_data.get(PROGRESS_KEY) is Dictionary:
		world.strategy_data[PROGRESS_KEY] = {}
	var level := Progress.level_for(xp)
	world.strategy_data[PROGRESS_KEY][hero] = {"xp": xp, "level": level, "rank": Progress.rank_for(level)}


## Migration douce : chaque héros formé a une entrée (niveau 1 et 0 XP pour une ancienne sauvegarde) ;
## le niveau et le rang enregistrés suivent toujours l’XP. L’étude ne garde que des héros formés, libres,
## dans la limite des places ; une marque dans le futur (horloge reculée) repart de maintenant.
static func _ensure_progress(world) -> void:
	var data: Dictionary = world.strategy_data
	var saved := _progress_book(world)
	var book := {}
	var cap := Progress.xp_for(Progress.MAX_LEVEL)
	for id: String in HEROES:
		if data["heroes"].get(id) != true:
			continue
		var entry: Variant = saved.get(id)
		var xp := 0
		if entry is Dictionary and _number(entry.get("xp")):
			xp = clampi(int(entry["xp"]), 0, cap)
		var level := Progress.level_for(xp)
		book[id] = {"xp": xp, "level": level, "rank": Progress.rank_for(level)}
	data[PROGRESS_KEY] = book
	var study := {}
	var stored: Variant = data.get(STUDY_KEY)
	if stored is Dictionary:
		var ids: Array = stored.keys()
		ids.sort()
		for id: Variant in ids:
			var mark: Variant = stored[id]
			if study.size() >= Progress.STUDY_SEATS or not id is String or not book.has(id) or not _number(mark) \
					or data.get("selected_hero") == id or hero_in_war(world, id) or int(book[id]["xp"]) >= cap:
				continue
			study[id] = clampi(int(mark), 0, maxi(int(world.now), 0))
	if study.is_empty():
		data.erase(STUDY_KEY)
	else:
		data[STUDY_KEY] = study


static func _study_book(world) -> Dictionary:
	var study: Variant = world.strategy_data.get(STUDY_KEY)
	return study if study is Dictionary else {}


static func studying(world) -> Array:
	return _study_book(world).keys()


static func is_studying(world, id: String) -> bool:
	return _study_book(world).has(id)


## Raison qui empêche de mettre ce héros à l’étude, vide s’il le peut.
static func study_blocker(world, id: String) -> String:
	var roster: Variant = world.strategy_data.get("heroes")
	if not HEROES.has(id) or not roster is Dictionary or roster.get(id) != true:
		return "Ce héros doit terminer sa formation."
	if is_studying(world, id):
		return "Ce héros étudie déjà à l’Académie."
	if hero_level(world, id) >= Progress.MAX_LEVEL:
		return "Niveau maximal atteint."
	if hero_in_war(world, id) or (battle_active(world) and selected_hero(world) == id):
		return "Ce héros est déjà engagé."
	var seated := studying(world)
	if seated.size() >= Progress.STUDY_SEATS:
		return "%s occupe déjà la salle d’étude." % String(HEROES[seated[0]]["name"]).get_slice(" ", 0)
	return ""


## Met un héros à l’étude : il quitte la tête de la troupe, qu’un autre héros libre reprend s’il y en a.
static func start_study(world, id: String) -> Dictionary:
	var blocker := study_blocker(world, id)
	if not blocker.is_empty():
		return _failure(blocker)
	var data: Dictionary = world.strategy_data
	var study := _study_book(world)
	study[id] = int(world.now)
	data[STUDY_KEY] = study
	if selected_hero(world) == id:
		data["selected_hero"] = ""
		for other: String in HEROES:
			if other != id and data["heroes"].get(other) == true and not hero_in_war(world, other):
				data["selected_hero"] = other
				break
	return {"ok": true, "message": "%s étudie à l’Académie." % String(HEROES[id]["name"]).get_slice(" ", 0)}


## Rappelle un héros de l’étude : l’expérience acquise reste ; s’il n’y a plus de chef, il le redevient.
static func recall_study(world, id: String) -> Dictionary:
	if not is_studying(world, id):
		return _failure("Ce héros n’est pas à l’étude.")
	_accrue_study(world)
	var data: Dictionary = world.strategy_data
	var study := _study_book(world)
	study.erase(id)
	if study.is_empty():
		data.erase(STUDY_KEY)
	if selected_hero(world).is_empty():
		data["selected_hero"] = id
	return {"ok": true, "message": "%s quitte la salle d’étude." % String(HEROES[id]["name"]).get_slice(" ", 0)}


## Expérience de l’étude jusqu’à world.now, avec une entrée de chronique à la seconde exacte de chaque
## niveau atteint. Au niveau 20, l’étude s’achève d’elle-même.
static func _accrue_study(world) -> Array:
	var events: Array = []
	var study := _study_book(world)
	var cap := Progress.xp_for(Progress.MAX_LEVEL)
	for id: String in study.keys():
		var mark := int(study[id])
		var gain := Progress.study_gain(mark, int(world.now))
		if gain.x <= 0:
			continue
		var xp := hero_xp(world, id)
		var after := mini(xp + gain.x, cap)
		_write_progress(world, id, after)
		study[id] = gain.y
		for level in range(Progress.level_for(xp) + 1, Progress.level_for(after) + 1):
			events.append(_level_record(world, id, level, Progress.study_eta(xp, mark, Progress.xp_for(level))))
		if after >= cap:
			study.erase(id)
			if selected_hero(world).is_empty():
				world.strategy_data["selected_hero"] = id
	if study.is_empty():
		world.strategy_data.erase(STUDY_KEY)
	return events


static func _training_job(world, kind: String) -> Dictionary:
	for job in world.strategy_data["training"]:
		if job["kind"] == kind:
			return job
	return {}


static func _training_requirement(world, kind: String, spec: Dictionary, job: Dictionary) -> String:
	if int(world.building_level("academie")) < int(spec["level"]):
		return "Académie de niveau %s requise." % spec["level"]
	if not job.is_empty():
		return "Une formation de héros est en cours." if kind == "hero" else "Une formation de troupes est en cours."
	return ""


static func _can_afford(world, price: Dictionary) -> bool:
	for resource in price:
		if _affordable_quantity(world, resource, int(price[resource]), 1) == 0:
			return false
	return true


static func _affordable_quantity(world, resource: String, unit_cost: int, limit: int) -> int:
	var owned := float(world.available_stock(resource))
	return floori(clampf((owned + 0.000001) / float(unit_cost), 0.0, float(limit)))


static func _faster(seconds: int, level: int, benefit: float) -> int:
	return ceili(seconds * maxf(0.4, 1.0 - maxi(0, level) * benefit))


## Les villes des joueurs conservent leurs stocks et leurs contrats par siège.
## Leurs marchés lisent tous le même solde de production de chaque cité bot.
static func sync_markets(world, atlas: Dictionary, timestamp: int) -> void:
	if not world.strategy_data.get("markets") is Dictionary:
		return
	for city: String in CITIES:
		_update_market(world, city, atlas, timestamp)


static func _update_market(world, city: String, atlas: Dictionary, timestamp: int) -> Dictionary:
	var markets: Dictionary = world.strategy_data["markets"]
	var spec: Dictionary = CITIES[city]
	var cycle := floori(float(timestamp) / MARKET_PERIOD)
	var market: Variant = markets.get(city)
	var balance: Variant
	if not atlas.is_empty():
		balance = Bots.market_balance(atlas, city, Map.kingdom_tile(city))
		if balance.is_empty():
			markets.erase(city)
			return {}
	if not market is Dictionary or not market.get("stock") is Dictionary or not _number(market.get("cycle")):
		market = {"cycle": cycle, "stock": {}}
		markets[city] = market
	# Un client de vallée reçoit les soldes avec les stocks, sans lier sa carte
	# au monde local. Les anciennes sauvegardes recalculent ces soldes.
	if atlas.is_empty():
		balance = market.get("balance")
		if not balance is Dictionary or MARKET_GOODS.any(func(good: String) -> bool: return not _number(balance.get(good))):
			balance = Bots.market_balance(atlas, city, Map.kingdom_tile(city))
	market["balance"] = balance
	var changes := mini(maxi(0, cycle - int(market["cycle"])), 30)
	var storage := int(spec["storage"])
	for good: String in MARKET_GOODS:
		# Une petite réserve garde les achats d’appoint possibles, même en déficit.
		var target := clampi(10 + roundi(float(balance[good]) * 0.5), 1, storage - 2)
		var old: Variant = market["stock"].get(good)
		var result := target
		if _number(old):
			# Les anciens marchés pouvaient gagner 29 places avec leur rang.
			result = clampi(int(old), 0, storage + 29)
			var adjustment := clampi(target - result, -changes * 3, changes * 3)
			result += adjustment
		market["stock"][good] = result
	market["cycle"] = maxi(int(market["cycle"]), cycle)
	return market


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "message": message}


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _valid_training(job: Variant) -> bool:
	if not job is Dictionary or not _number(job.get("due_at")) or not _number(job.get("quantity")):
		return false
	if int(job["due_at"]) <= 1:
		return false
	var quantity := int(job["quantity"])
	return (job.get("kind") == "hero" and HEROES.has(job.get("id")) and quantity == 1) or (
		job.get("kind") == "unit" and UNITS.has(job.get("id")) and quantity >= 1 and quantity <= 50)


static func _valid_shipment(job: Variant) -> bool:
	if not job is Dictionary or not CITIES.has(job.get("city")) or not MARKET_GOODS.has(job.get("good")):
		return false
	if not _number(job.get("due_at")) or not _number(job.get("quantity")) or not _number(job.get("unit_price")) or not _number(job.get("total")):
		return false
	if int(job["due_at"]) <= 1:
		return false
	var quantity := int(job["quantity"])
	var price := int(job["unit_price"])
	return job.get("side") in ["buy", "sell"] and quantity >= 1 and quantity <= 46 and price >= 1 and price <= 100 and int(job["total"]) == price * quantity
