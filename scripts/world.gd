extends RefCounted

const PopulationUnits = preload("res://scripts/population_units.gd")
const TechCatalog = preload("res://scripts/tech_catalog.gd")
const RelicCatalog = preload("res://scripts/relic_catalog.gd")
const TerritoryMap = preload("res://scripts/territory_map.gd")
const DailyGoals = preload("res://scripts/daily_goals.gd")
const ArmyCatalog = preload("res://scripts/army_catalog.gd")
const ArmyUnits = preload("res://scripts/army_units.gd")
const BattleEngine = preload("res://scripts/battle_engine.gd")
const QuestEffects = preload("res://scripts/quest_effects.gd")

const BUILDINGS := {
	"futaie": {"name": "Camp de bûcherons", "description": "Les bûcherons abattent les arbres enchantés et fournissent le bois de la cité.", "resource": "bois", "rate": 78, "cost": {"bois": 30, "herbes": 12}, "duration": 45},
	"serre": {"name": "Serre lunaire", "description": "Les plantes rares servent aux potions et aux rituels.", "resource": "herbes", "rate": 58, "food_per_worker": 9, "cost": {"bois": 40, "herbes": 8}, "duration": 60},
	"atelier": {"name": "Atelier d’alchimie", "description": "Les alchimistes affinent des cristaux de magie brute.", "resource": "cristaux", "rate": 12, "cost": {"bois": 50, "herbes": 30}, "duration": 90},
	"academie": {"name": "Académie", "description": "L’académie forme les mages et dissipe le voile qui recouvre la cité.", "cost": {"bois": 65, "herbes": 32, "cristaux": 4}, "duration": 120},
}
const FIRST_BUILDINGS := ["futaie", "serre"]
## Ancien nom affiché du camp de bûcherons (identifiant interne « futaie », conservé pour les sauvegardes).
const LEGACY_GROVE_NAME := "Futaie"
## Premières minutes : la construction initiale de ces bâtiments est très courte.
## Les améliorations gardent la durée de base du catalogue (Futaie II : 45 s,
## Académie II : 2 min), puis la courbe s’allonge (facteurs UPGRADE_TIME_FACTORS).
const OPENING_DURATIONS := {"futaie": 20, "serre": 30, "jardin": 35}
const GUIDED_CONSTRUCTION_SECONDS := 5
## La clé historique reste la première file, y compris dans les sauvegardes.
const CONSTRUCTION_QUEUES := ["construction", "construction_2"]
## Marge de la fondation au-delà des chantiers de départ (bois et herbes).
const OPENING_MARGIN := {"bois": 16, "herbes": 6}
const STARTING_ECUS := 12.0
## Clé de strategy_data où l’Académie note l’heure de son passage au niveau II.
const FIRST_STEPS_KEY := "first_steps"
const LEGACY_FOOD_STOCK := 24_000.0
const RESOURCE_STOCK := {"bois": 0.0, "herbes": 0.0, "cristaux": 0.0, "pierre": 0.0, "ecus": 0.0, "vivres": 0.0, "fer": 0.0}
# La barre de ressources actuelle lit cette liste. Les vivres, le fer et les essences sont exposés par le modèle.
const RESOURCE_NAMES := {"bois": "Bois", "herbes": "Herbes", "cristaux": "Cristaux", "pierre": "Pierre", "ecus": "Écus"}
const SECONDS_PER_HOUR := 3600
const MAX_BUILDING_LEVEL := 5
# Indexés par niveau actuel, de 1 à 4. La durée de base dépend du bâtiment.
const UPGRADE_COST_FACTORS := [1.0, 7.0, 28.0, 145.0]
const LEVEL_IV_TIME_FACTOR := 800
const LEVEL_V_TIME_FACTOR := 2640
const UPGRADE_TIME_FACTORS := [1, 72, LEVEL_IV_TIME_FACTOR, LEVEL_V_TIME_FACTOR]
const BASE_STORAGE := {"bois": 3000, "herbes": 2400, "pierre": 1900,
	"ecus": 1400, "cristaux": 600, "vivres": 750, "fer": 100}
const ESSENCE_STORAGE := 16
const STORAGE_GROWTH := 1.6
const FOOD_RATE_SCALE := 1000
# À cette borne, le stock en millièmes de vivres-secondes reste exact
# en entier et dans la plage de précision du nombre JSON.
const MAX_SAVED_STOCK := 1_000_000_000.0
const MAX_SAVED_FOOD := MAX_SAVED_STOCK * PopulationUnits.COHORT
const STARTING_POPULATION := 4 * PopulationUnits.COHORT
const LEGACY_POPULATION := 12 * PopulationUnits.COHORT
const MIN_POPULATION := 2 * PopulationUnits.COHORT
const LEGACY_FREE_RESIDENTS := 6 * PopulationUnits.COHORT
const BASE_HOUSING := 6 * PopulationUnits.COHORT
const HOUSING_PER_ACADEMY_LEVEL := 4 * PopulationUnits.COHORT
const HOUSING_PER_PRODUCTION_POST := 1
const WORKER_SLOTS_PER_LEVEL := 2 * PopulationUnits.COHORT
const PRODUCTION_LEVEL_EXPONENT := 0.9
const PRODUCTION_STAFFING_EXPONENT := 0.8
const FOOD_PER_RESIDENT := 1
## Récolte horaire fixe de la capitale, sans travailleurs ni bonus de production.
const CAPITAL_FIELDS_FOOD_PER_HOUR := STARTING_POPULATION * FOOD_PER_RESIDENT
## Armées de masse (P2) : un soldat mange deux fois plus qu’un habitant.
const FOOD_PER_SOLDIER := ArmyUnits.FOOD_PER_SOLDIER * FOOD_PER_RESIDENT
## Clé de strategy_data : soldats de la cité hors de ses murs (campagnes sur la carte, escortes des
## routes), relevés par l’horloge de la carte (territory.gd) pour la consommation de vivres.
const SOLDIERS_AWAY_KEY := "soldiers_away"
const STARTING_FOOD_STOCK := float(STARTING_POPULATION * FOOD_PER_RESIDENT * 6)
const GROWTH_FOOD_RESERVE := 12 * PopulationUnits.COHORT
const POPULATION_STEP := SECONDS_PER_HOUR
const SHORTAGE_STEP := 6 * SECONDS_PER_HOUR
const DEPARTURE_RATIO := 0.07
const EXPEDITION_CREDIT_LIMIT := 8
const EXPEDITION_RECHARGE := 3 * SECONDS_PER_HOUR
const LOTS := {
	"clos": "Le Clos des Lanternes",
	"belvedere": "Le Belvédère",
	"porte": "La Porte de l’Aube",
	"rives": "Les Rives d’Argent",
	"halles": "Les Hautes Halles",
	"remparts": "Le Promontoire des Remparts",
	"estacade": "L’Estacade",
	"bosquet": "Le Bosquet du Savoir",
	"coteau": "Le Coteau des Veilleurs",
	"hauts": "Les Hauts-du-Val",
	"tours": "Le Plateau des Tours",
}
const LOT_REQUIREMENTS := {
	"clos": 1, "belvedere": 2, "porte": 2, "rives": 2,
	"halles": 3, "remparts": 3, "estacade": 3,
	"bosquet": 4, "coteau": 4, "hauts": 5, "tours": 5,
}
const HARVEST_LOTS := ["clos", "rives", "estacade", "coteau"]
const HARVEST_BUILDINGS := ["jardin", "observatoire", "scierie", "carriere"]
## Parcelles dédiées (décision de Kévin, 2026-12-06) : chaque emplacement accueille un seul bâtiment
## prévu, choisi parmi les bâtiments réels de LOT_BUILDINGS (pas de « Maison » ni de « Forge » : ce ne sont
## que les habillages de SERVICE_DRESS dans city_stage.gd). Chaque bâtiment a exactement un emplacement de
## son quartier (_matches_district), d’après le cadastre de la ville v2 (ville/PROPOSITION.md) : Grenier
## aux Halles, Bibliothèque au Bosquet, Observatoire au Coteau, Marché à la Porte, Carrière aux Rives.
## Le niveau d’Académie de chaque bâtiment reste celui des règles, sauf l’infirmerie et l’écurie (III),
## simples bonus, aux Hauts-du-Val et au Plateau des Tours (V) : deux bâtiments doivent attendre le
## niveau V puisque ces deux terrains s’ouvrent à ce niveau. Mur (II) et caserne (III), utiles à la
## défense et au recrutement, ne perdent rien au Belvédère et aux Remparts.
const LOT_PLAN := {
	"clos": "jardin", "belvedere": "mur", "porte": "marche", "rives": "carriere",
	"halles": "grenier", "remparts": "caserne", "estacade": "scierie",
	"bosquet": "bibliotheque", "coteau": "observatoire", "hauts": "infirmerie", "tours": "ecurie",
}
const LOT_BUILDINGS := {
	"jardin": {"name": "Jardin des simples", "description": "Un jardin d’herbes à potions bordé de petites haies.", "resource": "herbes", "rate": 32, "food_per_worker": 6, "cost": {"bois": 28, "herbes": 12}, "duration": 70},
	"observatoire": {"name": "Étude des astres", "description": "Une coupole légère pour recueillir la poussière des étoiles.", "resource": "cristaux", "rate": 7, "cost": {"bois": 34, "herbes": 19}, "duration": 100},
	"scierie": {"name": "Scierie du Val", "description": "La roue du moulin actionne les scies qui fournissent du bois à la cité.", "resource": "bois", "rate": 52, "cost": {"bois": 42, "herbes": 14}, "duration": 85},
	"carriere": {"name": "Carrière de pierre-lune", "description": "Des tailleurs de pierre approvisionnent les chantiers fortifiés.", "resource": "pierre", "rate": 45, "cost": {"bois": 54, "herbes": 21}, "duration": 100, "academy": 2},
	"marche": {"name": "Marché des Halles", "description": "Le Marché des Halles rapporte des écus et chaque niveau ouvre une route commerciale.", "resource": "ecus", "rate": 26, "cost": {"bois": 55, "herbes": 27}, "duration": 120, "academy": 2},
	"mur": {"name": "Mur d’enceinte", "description": "Les sentinelles rapportent un cristal supplémentaire par niveau à chaque expédition.", "cost": {"bois": 48, "pierre": 18}, "duration": 110, "academy": 2},
	"infirmerie": {"name": "Infirmerie", "description": "Les soigneurs réduisent la quantité d’herbes nécessaire aux expéditions.", "cost": {"bois": 60, "herbes": 42}, "duration": 135, "academy": 3},
	"caserne": {"name": "Caserne", "description": "Les instructeurs accélèrent le recrutement des unités et la formation des mages.", "cost": {"bois": 80, "herbes": 32, "pierre": 22}, "duration": 170, "academy": 3},
	"ecurie": {"name": "Écurie", "description": "Les montures raccourcissent les voyages des caravanes et des mages.", "cost": {"bois": 90, "herbes": 45, "ecus": 25}, "duration": 160, "academy": 3},
	"bibliotheque": {"name": "Bibliothèque des arcanes", "description": "Les archives accélèrent le recrutement des héros et les travaux de l’académie.", "cost": {"bois": 115, "pierre": 28, "cristaux": 18}, "duration": 220, "academy": 4},
	"grenier": {"name": "Grenier enchanté", "description": "Des glyphes de conservation augmentent de 8 % par niveau la production d’herbes.", "cost": {"bois": 95, "herbes": 60, "ecus": 30}, "duration": 175, "academy": 4},
}
const FACTIONS := {
	"aube": {"name": "Cercle de l’Aube", "city": "Clairval", "hero": "Élaïa, la Veilleuse", "gift": "Son bouclier protège les mages lors des expéditions.", "description": "Protège les villages de la vallée et tisse des alliances.", "first": 480, "period": 2400, "projects": ["une serre de soin", "un refuge pour voyageurs", "une bibliothèque"]},
	"cendres": {"name": "Pacte des Cendres", "city": "Cendrecime", "hero": "Varyn, le Lieur", "gift": "Ses pactes rapportent 2 cristaux de plus par expédition.", "description": "Étend son influence depuis les hauteurs volcaniques.", "first": 1100, "period": 4000, "projects": ["un atelier runique", "un poste sur la crête", "une salle des pactes"]},
}
const EXPEDITIONS := {
	"foret": {"name": "Bois des Lanternes", "description": "Écarte les esprits errants et rapporte des plantes et quelques cristaux.", "mages": 1, "duration": 80, "cost": {"herbes": 8}, "reward": {"herbes": 24, "cristaux": 7}},
	"tour": {"name": "Tour du Voile", "description": "Affronte un gardien de pierre pour ouvrir un ancien dépôt de cristaux.", "mages": 3, "duration": 220, "cost": {"herbes": 22, "bois": 12}, "reward": {"bois": 30, "cristaux": 21}},
	# Premières minutes : la bande n’apparaît qu’au niveau II (first_steps.gd), sans frais ni crédit de butin.
	"pillards": {"name": "Pillards du val", "description": "Chasse la bande qui campe sur une case voisine et récupère son maigre butin.", "mages": 1, "duration": 60, "cost": {"herbes": 0}, "reward": {"bois": 30, "herbes": 20, "cristaux": 3}},
}
const TRAINING_COST := {"bois": 20, "herbes": 25}
const TRADE_COST := {"bois": 25, "herbes": 12}
const MAX_LOG := 36
const FOUNDATION_ID := "foundation"
const FOUNDATION_SAVE_TITLE := "Fondation de Pandagart"

var now: int
var founded_at: int
var resources := RESOURCE_STOCK.duplicate()
var population := STARTING_POPULATION
# Une clé désigne un site précis : bâtiment de fondation, parcelle ou case q:r.
var _worker_assignments: Dictionary = {}
var _valley_deposit_map: Dictionary = {}
var _deposit_seat := "1"
# Secondes consécutives de croissance (positives) ou de pénurie (négatives).
var _population_progress := 0
var payroll_due: int
var payroll_paid := 0.0
var _payroll_unpaid := false
var levels := {"futaie": 0, "serre": 0, "atelier": 0, "academie": 1}
var lots: Dictionary = {}
var lot_levels: Dictionary = {}
var mages := 1
var allegiance := ""
var jobs: Dictionary = {}
var rivals: Dictionary = {}
var chronicle: Array = []
var strategy_data: Dictionary = {}
var academy_goals: Dictionary = {}
var _defer_rivals := false
var _acquired_technologies: Array[String] = []
var _research: Dictionary = {}
var _forged_items: Array[String] = []


func _init(timestamp: int) -> void:
	now = timestamp
	founded_at = timestamp
	payroll_due = timestamp + ArmyUnits.PAY_PERIOD
	# La fondation couvre les premières minutes : Futaie, Serre lunaire, Futaie II et
	# Académie II (la part de la première étude et une petite marge paient la Futaie II).
	# La production seule n’y suffirait pas : elle se compte en unités par heure.
	for price: Dictionary in [BUILDINGS["futaie"]["cost"], BUILDINGS["serre"]["cost"],
			BUILDINGS["academie"]["cost"], TechCatalog.TECHNOLOGIES["sylviculture"]["cost"], OPENING_MARGIN]:
		for resource: String in price:
			resources[resource] += price[resource]
	resources["vivres"] = STARTING_FOOD_STOCK
	resources["ecus"] = STARTING_ECUS
	for essence in TechCatalog.ESSENCES:
		resources[essence] = 0.0
	for lot in LOTS:
		lots[lot] = ""
	for id in FACTIONS:
		rivals[id] = {"level": 1, "next": now + FACTIONS[id]["first"]}
	var foundation := _log("cité", FOUNDATION_SAVE_TITLE, "Les premiers apprentis arrivent dans la vallée.", now)
	foundation["id"] = FOUNDATION_ID


static func is_foundation(event: Dictionary) -> bool:
	# Les sauvegardes antérieures identifient la fondation par le titre qui sert à la graine du Conseil.
	return event.get("category") == "cité" and (event.get("id") == FOUNDATION_ID
		or (not event.has("id") and event.get("title") == FOUNDATION_SAVE_TITLE))


func production_rates(include_deposits := false, ignore_war := false) -> Dictionary:
	var rates := {}
	for resource in RESOURCE_STOCK.keys() + TechCatalog.ESSENCES.keys():
		rates[resource] = 0.0
	sync_deposit_workers()
	var atlas := _deposit_map()
	var capital: String = atlas.get("seats", {}).get(_deposit_seat, {}).get("capital", "")
	var city_factor := 1.0 if ignore_war else TerritoryMap.production_multiplier(atlas, capital)
	for id in _worker_assignments:
		var workers: int = _worker_assignments[id]
		if ":" in id:
			if include_deposits:
				var output := _deposit_output(id, workers)
				for resource in output:
					if resource != "vivres" or atlas["tiles"][id]["city"] == capital:
						rates[resource] += output[resource] * (1.0 if ignore_war else TerritoryMap.production_multiplier(atlas, id))
			continue
		var spec := _site_spec(id, lots)
		var level := building_level(id)
		# Les productions sont nulles sans personnel. À plein effectif, le rendement historique s’applique.
		if spec.has("resource"):
			var staffed_fraction := float(workers) / _slots_for(spec, level)
			# Un chantier améliore aussi le rendement des ouvriers déjà sur place.
			var productivity := pow(float(level), PRODUCTION_LEVEL_EXPONENT) * pow(staffed_fraction, PRODUCTION_STAFFING_EXPONENT)
			rates[spec["resource"]] += float(spec["rate"]) * productivity * city_factor
		rates["vivres"] += int(spec.get("food_per_worker", 0)) * workers * city_factor
	var bonuses := production_multipliers()
	for resource in bonuses:
		rates[resource] *= bonuses[resource]
	rates["vivres"] += CAPITAL_FIELDS_FOOD_PER_HOUR
	return rates


func production_multipliers() -> Dictionary:
	# Rendements des postes, puis grenier, puis somme des bonus de recherche par ressource.
	var bonuses := {"herbes": 1.0 + 0.08 * building_level("grenier")}
	var research_bonus := {}
	for id in _acquired_technologies:
		for effect: Dictionary in TechCatalog.TECHNOLOGIES[id].get("economic_effects", []):
			var resource: String = effect["resource"]
			research_bonus[resource] = research_bonus.get(resource, 0.0) + effect["percent"]
	for resource in research_bonus:
		bonuses[resource] = float(bonuses.get(resource, 1.0)) * (1.0 + float(research_bonus[resource]) / 100.0)
	# Bonus temporaire d’une quête (quest_effects.gd), à la seconde courante : toutes les productions sauf
	# les vivres. _produce_until s’arrête à son début et à sa fin.
	var quest := QuestEffects.production_factor(self, now)
	if not is_equal_approx(quest, 1.0):
		for resource in RESOURCE_STOCK.keys() + TechCatalog.ESSENCES.keys():
			if resource not in QuestEffects.UNBOOSTED:
				bonuses[resource] = float(bonuses.get(resource, 1.0)) * quest
	return bonuses


## Délai d’arrivée de 1 000 habitants quand la cité grandit : une heure, plus long pendant un malus de
## croissance d’une quête (quest_effects.gd).
func growth_period() -> int:
	return maxi(1, roundi(POPULATION_STEP / QuestEffects.growth_factor(self, now)))


func resource_name(id: String) -> String:
	if TechCatalog.ESSENCES.has(id):
		return TechCatalog.ESSENCES[id]["name"]
	if id == "fer":
		return "Fer"
	return "Repas" if id == "vivres" else RESOURCE_NAMES.get(id, "")


func acquired_technologies() -> Array[String]:
	return _acquired_technologies.duplicate()


func military_technologies() -> Array[String]:
	var military: Array[String] = []
	for id in _acquired_technologies:
		if TechCatalog.TECHNOLOGIES[id]["branch"] == "militaire":
			military.append(id)
	return military


func research_in_progress() -> Dictionary:
	return _research.duplicate()


func can_research(id: String) -> bool:
	return research_blocker(id).is_empty()


func start_research(id: String) -> Dictionary:
	var blocker := research_blocker(id)
	if not blocker.is_empty():
		return {"ok": false, "message": blocker}
	var spec: Dictionary = TechCatalog.TECHNOLOGIES[id]
	spend(spec["cost"])
	# L’arbre de la cité avance à une seconde par seconde réelle. Les bourgs accélèrent la cartographie territoriale.
	var due_at := now + int(spec["duration"])
	_research = {"id": id, "start": now, "end": due_at}
	DailyGoals.note(academy_goals, "research", 1)
	return {"ok": true, "message": "Recherche lancée · " + spec["name"], "due_at": due_at}


func research_blocker(id: String) -> String:
	if not TechCatalog.TECHNOLOGIES.has(id):
		return "Recherche inconnue."
	if id in _acquired_technologies:
		return "Recherche déjà acquise."
	var missing := missing_research_prerequisites(id)
	if not missing.is_empty():
		return "Prérequis manquant · " + TechCatalog.TECHNOLOGIES[missing[0]]["name"]
	if not _research.is_empty():
		return "Une recherche est déjà en cours."
	if not can_afford(TechCatalog.TECHNOLOGIES[id]["cost"]):
		return "Ressources insuffisantes."
	return ""


func missing_research_prerequisites(id: String) -> Array[String]:
	var missing: Array[String] = []
	for prerequisite: String in TechCatalog.TECHNOLOGIES.get(id, {}).get("prerequisites", []):
		if prerequisite not in _acquired_technologies:
			missing.append(prerequisite)
	return missing


static func _missing_prerequisite(id: String, acquired: Array[String]) -> String:
	for prerequisite: String in TechCatalog.TECHNOLOGIES[id]["prerequisites"]:
		if prerequisite not in acquired:
			return prerequisite
	return ""


func forged_items() -> Array[String]:
	return _forged_items.duplicate()


func forge_blocker(id: String) -> String:
	var spec := _forge_spec(id)
	if spec.is_empty():
		return "Objet inconnu."
	if id in _forged_items:
		return "Cet objet est déjà forgé."
	var research: String = spec.get("research", "")
	if not research.is_empty() and research not in _acquired_technologies:
		return "Recherche requise · " + TechCatalog.TECHNOLOGIES[research]["name"]
	if not can_afford(spec["cost"]):
		return "Ressources insuffisantes."
	return ""


func forge(id: String) -> Dictionary:
	var blocker := forge_blocker(id)
	if not blocker.is_empty():
		return {"ok": false, "message": blocker}
	var spec := _forge_spec(id)
	spend(spec["cost"])
	_forged_items.append(id)
	return {"ok": true, "message": "Objet forgé · " + spec["name"]}


static func _forge_spec(id: String) -> Dictionary:
	return RelicCatalog.ARTIFACTS.get(id, RelicCatalog.WEAPONS.get(id, {}))


func housing_capacity() -> int:
	return _housing(int(levels["academie"]), _worker_positions(levels, lots, lot_levels))


func free_workers() -> int:
	sync_deposit_workers()
	return population - _worker_total(_worker_assignments)


## Les blessés sans logement attendent hors de la population active.
func receive_wounded(count: int) -> int:
	var admitted := mini(maxi(0, count), maxi(0, housing_capacity() - population))
	population += admitted
	if count <= admitted:
		return admitted
	var waiting: Dictionary = strategy_data.get("convalescence", {"count": 0, "next_at": now + SECONDS_PER_HOUR})
	waiting["count"] = int(waiting["count"]) + count - admitted
	strategy_data["convalescence"] = waiting
	record("population", "Retour des blessés", "%s blessés en convalescence." % waiting["count"])
	return admitted


static func bourg_housing_capacity(level: int) -> int:
	return (12 + 12 * level) * PopulationUnits.COHORT


func receive_bourg_wounded(count: int, settlement: Dictionary, level: int) -> void:
	var population := int(settlement["population"])
	var admitted := mini(maxi(0, count), maxi(0, bourg_housing_capacity(level) - population))
	settlement["population"] = population + admitted
	if count <= admitted:
		return
	var waiting: Dictionary = settlement.get("convalescence", {"count": 0, "next_at": now + SECONDS_PER_HOUR})
	waiting["count"] = int(waiting["count"]) + count - admitted
	settlement["convalescence"] = waiting
	record("population", "Retour des blessés",
		"%s blessés en convalescence à %s." % [waiting["count"], settlement["name"]])


func _admit_convalescents(waiting: Dictionary, report: Dictionary) -> void:
	var admitted := mini(int(waiting["count"]), maxi(0, housing_capacity() - population))
	admitted = mini(admitted, floori(resources["vivres"]))
	if admitted > 0:
		resources["vivres"] -= admitted
		population += admitted
		waiting["count"] = int(waiting["count"]) - admitted
		report["finished"].append(record("population", "Accueil de blessés",
			"%s blessés ont rejoint la cité · %s blessés en convalescence." % [admitted, waiting["count"]]))
	if waiting["count"] == 0:
		strategy_data.erase("convalescence")
	else:
		waiting["next_at"] = now + SECONDS_PER_HOUR


func worker_assignments() -> Dictionary:
	sync_deposit_workers()
	return _worker_assignments.duplicate()


func worker_slots(site: String) -> int:
	if ":" in site:
		return TerritoryMap.deposit_slots(site, _controlled_deposit_plot(site), TerritoryMap.profile_of(_deposit_map()))
	return _slots_for(_site_spec(site, lots), building_level(site))


func assign_workers(site: String, count: int) -> bool:
	var free := free_workers()
	var assigned: int = _worker_assignments.get(site, 0)
	if count <= 0 or count > free or count > worker_slots(site) - assigned:
		return false
	_worker_assignments[site] = assigned + count
	return true


func release_workers(site: String, count: int) -> bool:
	if ":" in site:
		sync_deposit_workers()
	var assigned: int = _worker_assignments.get(site, 0)
	if count <= 0 or count > assigned:
		return false
	if count == assigned:
		_worker_assignments.erase(site)
	else:
		_worker_assignments[site] = assigned - count
	return true


func food_balance_per_hour() -> float:
	return float(_food_balance_scaled(production_rates(true)["vivres"], soldiers())) / FOOD_RATE_SCALE


## Repas consommés par heure à la capitale : habitants et soldats de la cité.
func food_consumption_per_hour() -> int:
	return population * FOOD_PER_RESIDENT + soldiers() * FOOD_PER_SOLDIER


func _food_balance_scaled(produced: float, army: int) -> int:
	return roundi(produced * FOOD_RATE_SCALE) - (population * FOOD_PER_RESIDENT + army * FOOD_PER_SOLDIER) * FOOD_RATE_SCALE


## Soldats que la capitale nourrit (P2) : réserve, recrues en formation, troupe d’expédition et soldats
## hors des murs (campagnes, escortes ; SOLDIERS_AWAY_KEY).
func soldiers() -> int:
	var total := home_soldiers() + maxi(0, int(strategy_data.get(SOLDIERS_AWAY_KEY, 0)))
	var training: Variant = strategy_data.get("training")
	if training is Array:
		for job: Variant in training:
			if job is Dictionary and job.get("kind") == "unit" and valid_number(job.get("quantity")):
				total += maxi(0, int(job["quantity"]))
	var battle: Variant = strategy_data.get("battle")
	if battle is Dictionary and not battle.has("report") and battle.get("state") is Dictionary:
		var attacker: Variant = battle["state"].get("forces", {}).get("attacker")
		if attacker is Dictionary and attacker.get("sources") is Dictionary:
			var source: Variant = attacker["sources"].get(attacker.get("owner", ""))
			if source is Dictionary:
				total += ArmyUnits.count(source.get("survivors")) + ArmyUnits.count(source.get("wounded"))
	return total


## Soldats en réserve à la caserne.
func home_soldiers() -> int:
	return ArmyUnits.count(strategy_data.get("units"))


func daily_pay() -> float:
	return ArmyUnits.daily_pay(soldiers())


## Des habitants s’engagent : ils quittent la population, et les postes qu’ils tenaient se vident si les
## habitants sans poste ne suffisent pas (postes vivriers en dernier).
func enlist(quantity: int) -> void:
	population = maxi(MIN_POPULATION, population - maxi(quantity, 0))
	_release_surplus_workers()


## Des soldats rendus à la vie civile redeviennent habitants dans la limite des logements libres ; les
## autres quittent la cité. Renvoie le nombre d’habitants accueillis.
func welcome_veterans(quantity: int) -> int:
	var housed := mini(maxi(quantity, 0), maxi(0, housing_capacity() - population))
	population += housed
	return housed


func food_reserve_hours() -> float:
	var balance := food_balance_per_hour()
	return float(resources["vivres"]) / -balance if balance < 0.0 else INF


func bind_deposit_map(atlas: Dictionary, seat: String) -> void:
	# En solo, la carte est déjà dans strategy_data. En vallée, seul le serveur la persiste.
	_valley_deposit_map = {} if is_same(atlas, strategy_data.get(TerritoryMap.SOLO_KEY)) else atlas
	_deposit_seat = seat
	sync_deposit_workers()


func sync_deposit_workers() -> void:
	# Un instantané de vallée peut être lu avant que sa carte soit disponible.
	if _deposit_map().is_empty():
		return
	for site: String in _worker_assignments.keys():
		if ":" in site:
			var slots := worker_slots(site)
			if slots == 0:
				_worker_assignments.erase(site)
			elif int(_worker_assignments[site]) > slots:
				_worker_assignments[site] = slots


func _deposit_map() -> Dictionary:
	var solo: Variant = strategy_data.get(TerritoryMap.SOLO_KEY)
	if not _valley_deposit_map.is_empty():
		return _valley_deposit_map
	return solo if solo is Dictionary and solo.has("seats") else {}


func _controlled_deposit_plot(site: String) -> Dictionary:
	var atlas := _deposit_map()
	var plot: Dictionary = atlas.get("tiles", {}).get(site, {})
	var settlement: Dictionary = atlas.get("cities", {}).get(plot.get("city", ""), {})
	return plot if settlement.get("seat") == _deposit_seat else {}


func _deposit_output(site: String, workers: int) -> Dictionary:
	var plot := _controlled_deposit_plot(site)
	if plot.is_empty():
		return {}
	var specialty: String = _deposit_map()["cities"][plot["city"]].get("specialty", "")
	return TerritoryMap.deposit_output(site, plot, specialty, workers, TerritoryMap.profile_of(_deposit_map()))


static func _site_spec(site: String, layout: Dictionary) -> Dictionary:
	return BUILDINGS.get(site, LOT_BUILDINGS.get(layout.get(site, ""), {}))


static func _slots_for(spec: Dictionary, level: int) -> int:
	return level * WORKER_SLOTS_PER_LEVEL if spec.has("resource") or spec.has("food_per_worker") else 0


static func _worker_positions(core: Dictionary, layout: Dictionary, plots: Dictionary) -> Dictionary:
	var positions := {}
	for site in BUILDINGS.keys() + LOTS.keys():
		var count := _slots_for(_site_spec(site, layout), int(core.get(site, plots.get(site, 0))))
		if count > 0:
			positions[site] = count
	return positions


static func _worker_total(assignments: Dictionary) -> int:
	var total := 0
	for count in assignments.values():
		total += int(count)
	return total


static func _housing(academy: int, positions: Dictionary) -> int:
	return BASE_HOUSING + academy * HOUSING_PER_ACADEMY_LEVEL + _worker_total(positions) * HOUSING_PER_PRODUCTION_POST


func city_stage() -> String:
	var experience: int = levels["futaie"] + levels["serre"] + levels["atelier"] + levels["academie"]
	for level in lot_levels.values():
		experience += int(level)
	if experience >= 24:
		return "Capitale arcanique"
	if experience >= 12:
		return "Cité enchantée"
	if experience >= 7:
		return "Bourg magique"
	return "Hameau des mages"


func upgrade_cost(id: String) -> Dictionary:
	var level := building_level(id)
	if level == 0:
		return BUILDINGS[id]["cost"].duplicate() if BUILDINGS.has(id) else {}
	if not BUILDINGS.has(id) and not LOTS.has(id):
		return {}
	var spec: Dictionary = BUILDINGS[id] if BUILDINGS.has(id) else LOT_BUILDINGS[lots[id]]
	var price := {}
	var tier := mini(level, MAX_BUILDING_LEVEL - 1)
	var factor: float = UPGRADE_COST_FACTORS[tier - 1]
	if tier == 1 and LOTS.has(id):
		factor = 1.46
	for resource in spec["cost"]:
		price[resource] = ceili(spec["cost"][resource] * factor)
	# Les grands travaux font travailler la carrière, le marché et l’alchimie.
	if tier >= 2:
		price["pierre"] = price.get("pierre", 0) + ceili(spec["duration"] * factor * 0.25)
		price["ecus"] = price.get("ecus", 0) + ceili(spec["duration"] * factor * 0.12)
	if tier >= 3:
		price["cristaux"] = price.get("cristaux", 0) + ceili(spec["duration"] * factor * 0.025)
	return price


func upgrade_duration(id: String, guided := false) -> int:
	var level := building_level(id)
	if guided and ((id == "academie" and level == 1) or (id == "futaie" and level in [0, 1]) or (id == "serre" and level == 0)):
		return GUIDED_CONSTRUCTION_SECONDS
	if level == 0:
		return build_duration(id) if BUILDINGS.has(id) else 0
	if not BUILDINGS.has(id) and not LOTS.has(id):
		return 0
	var spec: Dictionary = BUILDINGS[id] if BUILDINGS.has(id) else LOT_BUILDINGS[lots[id]]
	var factor := float(UPGRADE_TIME_FACTORS[mini(level, MAX_BUILDING_LEVEL - 1) - 1])
	if level == 1 and LOTS.has(id):
		factor = 1.58
	if id == "academie":
		factor *= _time_multiplier("bibliotheque", 0.12)
	return ceili(spec["duration"] * factor)


## Durée de la construction initiale d’un bâtiment du cœur ou d’une parcelle.
static func build_duration(id: String, guided := false) -> int:
	var spec: Dictionary = BUILDINGS.get(id, LOT_BUILDINGS.get(id, {}))
	if guided and OPENING_DURATIONS.has(id):
		return GUIDED_CONSTRUCTION_SECONDS
	return int(OPENING_DURATIONS.get(id, spec.get("duration", 0)))


func storage_capacity(id: String) -> int:
	var rank := clampi(building_level("academie"), 1, MAX_BUILDING_LEVEL)
	var capacity := ceili(BASE_STORAGE.get(id, ESSENCE_STORAGE) * pow(STORAGE_GROWTH, rank - 1))
	return capacity * PopulationUnits.resource_scale(id)


static func store_cargo(stock: Dictionary, key: String, capacity: float, amount: float) -> float:
	var stored := minf(amount, maxf(0.0, capacity - float(stock[key])))
	stock[key] += stored
	return stored


func can_afford(price: Dictionary, construction := "") -> bool:
	for resource in price:
		if not resources.has(resource) or not valid_number(price[resource]) or price[resource] < 0:
			return false
		if available_stock(resource, construction) + 0.000001 < float(price[resource]):
			return false
	return true


func available_stock(resource: String, construction := "") -> float:
	var available := float(resources.get(resource, 0))
	if levels["futaie"] > 0 and levels["serre"] > 0:
		return available
	# Le stock d’un chantier payé a déjà été débité. Le reste garantit les deux productions de départ.
	for site: String in FIRST_BUILDINGS:
		if site != construction and construction_at(site).is_empty() and levels[site] == 0:
			available -= BUILDINGS[site]["cost"].get(resource, 0)
	return maxf(0.0, available)


func spend(price: Dictionary, construction := "") -> bool:
	if not can_afford(price, construction):
		return false
	for resource in price:
		resources[resource] = maxf(0.0, float(resources[resource]) - float(price[resource]))
	return true


func building_level(id: String) -> int:
	if BUILDINGS.has(id):
		return int(levels[id])
	if LOTS.has(id):
		return int(lot_levels.get(id, 0))
	var highest := 0
	for lot in lot_levels:
		if lots[lot] == id:
			highest = maxi(highest, int(lot_levels[lot]))
	return highest


func lot_unlocked(lot: String) -> bool:
	if not LOTS.has(lot):
		return false
	return int(levels["academie"]) >= LOT_REQUIREMENTS[lot] or not lots[lot].is_empty() or not construction_at(lot).is_empty()


## Parcelle dédiée : le seul bâtiment que ce terrain peut recevoir maintenant (liste vide ou d’un élément).
## Vide si le terrain est voilé, bâti, en chantier, ou si l’Académie n’a pas le niveau du bâtiment prévu.
func available_buildings(lot: String) -> Array[String]:
	var available: Array[String] = []
	if not lot_unlocked(lot) or not lots[lot].is_empty():
		return available
	if not construction_at(lot).is_empty():
		return available
	var building := planned_building(lot)
	if not building.is_empty() and int(levels["academie"]) >= int(LOT_BUILDINGS[building].get("academy", 1)):
		available.append(building)
	return available


## Bâtiment prévu sur un terrain libre (LOT_PLAN), « » si le terrain est occupé ou n’a plus rien à recevoir.
func planned_building(lot: String) -> String:
	return String(lot_plan().get(lot, ""))


## Niveau d’Académie à partir duquel le bâtiment prévu peut se construire ici (voile et bâtiment).
func planned_requirement(lot: String) -> int:
	var building := planned_building(lot)
	var needed := int(LOT_REQUIREMENTS.get(lot, 1))
	if not building.is_empty():
		needed = maxi(needed, int(LOT_BUILDINGS[building].get("academy", 1)))
	return needed


## Plan des terrains libres : terrain → bâtiment prévu. Une ancienne partie (avant les parcelles dédiées)
## garde ses bâtiments où qu’ils soient ; un bâtiment dont l’emplacement prévu est déjà pris par un autre
## reçoit alors un terrain libre dont le bâtiment prévu existe déjà ailleurs : d’abord un terrain de son
## quartier (_matches_district), sinon le premier restant. Ainsi chaque bâtiment du catalogue reste
## constructible, une seule fois.
func lot_plan() -> Dictionary:
	var placed := {}
	for lot: String in lots:
		if not String(lots[lot]).is_empty():
			placed[lots[lot]] = lot
	var pending := construction_jobs()
	for site: String in pending:
		if LOTS.has(site) and String(lots.get(site, "")).is_empty():
			placed[pending[site]["id"].get_slice("/", 1)] = site
	var plan := {}
	var waiting: Array[String] = []
	for lot: String in LOTS:
		if not String(lots.get(lot, "")).is_empty() or pending.has(lot):
			continue
		if placed.has(LOT_PLAN[lot]):
			waiting.append(lot)
		else:
			plan[lot] = LOT_PLAN[lot]
	if waiting.is_empty():
		return plan
	var homeless: Array[String] = []
	for building: String in LOT_BUILDINGS:
		if not placed.has(building) and not plan.values().has(building):
			homeless.append(building)
	for same_district: bool in [true, false]:
		for building in homeless.duplicate():
			for lot in waiting:
				if not same_district or _matches_district(lot, building):
					plan[lot] = building
					waiting.erase(lot)
					homeless.erase(building)
					break
	return plan


func lot_district(lot: String) -> String:
	if lot == "rives":
		return "Lisière de la carrière"
	return "Lisière de récolte" if lot in HARVEST_LOTS else "Centre-ville"


## Quartiers : la carrière aux Rives d’Argent seulement, les bâtiments de récolte sur les lisières de
## récolte, les services en centre-ville. LOT_PLAN respecte cette règle (tests/city_progress_test.gd).
static func _matches_district(lot: String, building: String) -> bool:
	if lot == "rives" or building == "carriere":
		return lot == "rives" and building == "carriere"
	return (lot in HARVEST_LOTS) == (building in HARVEST_BUILDINGS)


func start_upgrade(id: String, guided := false) -> bool:
	var duration := upgrade_duration(id, guided)
	if duration == 0 or building_level(id) >= MAX_BUILDING_LEVEL:
		return false
	var target: String = id if BUILDINGS.has(id) else id + "/" + String(lots[id])
	return _schedule_construction(target, upgrade_cost(id), duration, guided and id == "academie" and building_level(id) == 1)


func build_on(lot: String, id: String, guided := false) -> bool:
	if not available_buildings(lot).has(id):
		return false
	var spec: Dictionary = LOT_BUILDINGS[id]
	return _schedule_construction(lot + "/" + id, spec["cost"], build_duration(id, guided))


func construction_name(id: String) -> String:
	if BUILDINGS.has(id):
		return BUILDINGS[id]["name"]
	var spec: Dictionary = LOT_BUILDINGS.get(id.get_slice("/", 1), {})
	return spec.get("name", "")


func construction_site(id: String) -> String:
	var site := id.get_slice("/", 0)
	return site if BUILDINGS.has(site) or LOTS.has(site) else ""


func construction_jobs() -> Dictionary:
	var active := {}
	for queue: String in CONSTRUCTION_QUEUES:
		if jobs.has(queue):
			var job: Dictionary = jobs[queue]
			active[construction_site(job["id"])] = job
	return active


func construction_at(site: String) -> Dictionary:
	for queue: String in CONSTRUCTION_QUEUES:
		var job: Dictionary = jobs.get(queue, {})
		if not job.is_empty() and construction_site(job["id"]) == site:
			return job
	return {}


func construction_capacity() -> int:
	return 2 if building_level("academie") >= 2 else 1


func has_construction_capacity() -> bool:
	var active := int(jobs.has(CONSTRUCTION_QUEUES[0])) + int(jobs.has(CONSTRUCTION_QUEUES[1]))
	return active < construction_capacity()


func construction_blocker(site: String) -> String:
	if not construction_at(site).is_empty():
		return "Les travaux sont en cours ici."
	if has_construction_capacity():
		return ""
	return "Deux chantiers sont déjà en cours." if construction_capacity() == 2 \
		else "Un chantier est déjà en cours. L'Académie II ouvre un deuxième chantier."


func _schedule_construction(id: String, price: Dictionary, duration: int, guided_academy := false) -> bool:
	if not construction_blocker(construction_site(id)).is_empty() or not spend(price, id):
		return false
	var queue: String = CONSTRUCTION_QUEUES[1] if jobs.has(CONSTRUCTION_QUEUES[0]) else CONSTRUCTION_QUEUES[0]
	jobs[queue] = {"id": id, "start": now, "end": now + duration}
	if guided_academy:
		jobs[queue]["guided"] = true
	DailyGoals.note(academy_goals, "construction", 1)
	return true


func start_training() -> bool:
	return mages < mage_capacity() and _schedule("formation", "mage", TRAINING_COST, training_duration())


func training_duration() -> int:
	return ceili(55.0 * _time_multiplier("caserne", 0.12))


func mage_capacity() -> int:
	return int(levels["academie"]) * 2


func expedition_requirement(id: String) -> int:
	var required: int = EXPEDITIONS[id]["mages"]
	return maxi(1, required - int(allegiance == "aube"))


func start_expedition(id: String) -> bool:
	if not EXPEDITIONS.has(id) or mages < expedition_requirement(id):
		return false
	if not _schedule("expédition", id, expedition_cost(id), expedition_duration(id)):
		return false
	jobs["expédition"]["reward_reserved"] = reserve_expedition_reward()
	return true


func expedition_cost(id: String) -> Dictionary:
	var price: Dictionary = EXPEDITIONS[id]["cost"].duplicate()
	price["herbes"] = roundi(float(price["herbes"]) * _time_multiplier("infirmerie", 0.1))
	return price


func expedition_duration(id: String) -> int:
	return ceili(float(EXPEDITIONS[id]["duration"]) * _time_multiplier("ecurie", 0.1))


func expedition_reward(id: String) -> Dictionary:
	# Aperçu du départ. Le règlement utilise le crédit réservé et expedition_loot().
	var wait := expedition_reward_wait()
	return {"expedition_reward_wait": wait} if wait > 0 else expedition_loot(id)


func expedition_loot(id: String) -> Dictionary:
	var reward: Dictionary = EXPEDITIONS[id]["reward"].duplicate()
	reward["cristaux"] += building_level("mur") + (2 if allegiance == "cendres" else 0)
	return reward


func _expedition_credits() -> Dictionary:
	var saved: Dictionary = strategy_data.get("expedition_credits", {})
	var count := int(saved.get("count", EXPEDITION_CREDIT_LIMIT))
	var next_at := int(saved.get("next_at", 0))
	if count < EXPEDITION_CREDIT_LIMIT and next_at <= now:
		@warning_ignore("integer_division")
		var elapsed_credits := 1 + (now - next_at) / EXPEDITION_RECHARGE
		count = mini(EXPEDITION_CREDIT_LIMIT, count + elapsed_credits)
		next_at += elapsed_credits * EXPEDITION_RECHARGE
	return {"count": count, "next_at": 0 if count == EXPEDITION_CREDIT_LIMIT else next_at}


func expedition_reward_wait() -> int:
	var credits := _expedition_credits()
	return int(credits["next_at"]) - now if credits["count"] == 0 else 0


func reserve_expedition_reward() -> bool:
	var credits := _expedition_credits()
	if credits["count"] == 0:
		return false
	if credits["count"] == EXPEDITION_CREDIT_LIMIT:
		credits["next_at"] = now + EXPEDITION_RECHARGE
	credits["count"] = int(credits["count"]) - 1
	strategy_data["expedition_credits"] = credits
	return true


func refund_expedition_reward() -> void:
	var credits := _expedition_credits()
	credits["count"] = mini(EXPEDITION_CREDIT_LIMIT, int(credits["count"]) + 1)
	if credits["count"] == EXPEDITION_CREDIT_LIMIT:
		credits["next_at"] = 0
	strategy_data["expedition_credits"] = credits


func _time_multiplier(id: String, reduction: float) -> float:
	return maxf(0.4, 1.0 - reduction * building_level(id))


func pledge(id: String) -> bool:
	if not allegiance.is_empty() or not FACTIONS.has(id):
		return false
	allegiance = id
	_log("alliance", FACTIONS[id]["hero"] + " rejoint votre capitale", "Allégeance au " + FACTIONS[id]["name"] + ".", now)
	return true


func trade(id: String) -> bool:
	if not FACTIONS.has(id) or not spend(TRADE_COST):
		return false
	var amount := 5 + mini(int(rivals[id]["level"]) / 3, 5)
	resources["cristaux"] += amount
	_log("commerce", "Échange avec " + FACTIONS[id]["city"], "%s cristaux reçus." % amount, now)
	return true


func advance_to(timestamp: int, advance_territory := Callable(), desert_away := Callable()) -> Dictionary:
	var start := now
	var report := {"seconds": maxi(0, timestamp - start), "gains": {}, "finished": [], "rivals": []}
	var produce_to := _advance_production.bind(report, desert_away)
	if timestamp <= start:
		if advance_territory.is_valid():
			advance_territory.call(produce_to)
		return report

	var before := resources.duplicate()
	if advance_territory.is_valid():
		advance_territory.call(produce_to)
	produce_to.call(timestamp)
	advance_rivals(report["rivals"])

	for id in RESOURCE_STOCK.keys() + TechCatalog.ESSENCES.keys():
		report["gains"][id] = maxi(0, floori(resources[id] + 0.000001) - floori(before[id] + 0.000001))
	return report


## Les frontières internes de la carte ne publient qu'un bilan par visite.
func advance_rivals(events: Array) -> void:
	for id in FACTIONS if not _defer_rivals else {}:
		var rival: Dictionary = rivals[id]
		var due: int = rival["next"]
		if due > now:
			continue
		var period: int = FACTIONS[id]["period"]
		@warning_ignore("integer_division")
		var steps := (now - due) / period + 1
		rival["level"] = int(rival["level"]) + steps
		rival["next"] = due + steps * period
		var projects: Array = FACTIONS[id]["projects"]
		var title := "%s atteint le rang %s" % [FACTIONS[id]["city"], rival["level"]]
		var detail := "La cité a ouvert %s." % projects[(int(rival["level"]) - 2) % projects.size()]
		if steps > 1:
			detail = "%s étapes de développement. Le dernier projet a ouvert %s." % [steps, projects[(int(rival["level"]) - 2) % projects.size()]]
		events.append(_log("territoire", title, detail, int(rival["next"]) - period))


func _advance_production(timestamp: int, report: Dictionary, desert_away: Callable) -> void:
	while true:
		var next: int = timestamp + 1
		for job in jobs.values():
			next = mini(next, int(job["end"]))
		if not _research.is_empty():
			next = mini(next, _research["end"])
		var waiting: Dictionary = strategy_data.get("convalescence", {})
		if not waiting.is_empty():
			next = mini(next, int(waiting["next_at"]))
		if next > timestamp:
			break
		_produce_until(maxi(next, now), report, desert_away)
		for category in jobs.keys():
			if int(jobs[category]["end"]) <= now:
				var job: Dictionary = jobs[category]
				var completed := _finish(category, job["id"], job.get("guided", false))
				if category in CONSTRUCTION_QUEUES:
					completed["construction_site"] = construction_site(job["id"])
				report["finished"].append(completed)
				jobs.erase(category)
		if not _research.is_empty() and _research["end"] <= now:
			var id: String = _research["id"]
			_acquired_technologies.append(id)
			_research.clear()
			report["finished"].append(_log("recherche", "Recherche achevée · " + TechCatalog.TECHNOLOGIES[id]["name"], "La cité maîtrise cette technologie.", now))
		if not waiting.is_empty() and waiting["next_at"] <= now:
			_admit_convalescents(waiting, report)
	_produce_until(timestamp, report, desert_away)
	if strategy_data.has("expedition_credits"):
		var previous: Dictionary = strategy_data["expedition_credits"]
		var credits := _expedition_credits()
		strategy_data["expedition_credits"] = credits
		if previous["count"] == 0 and credits["count"] > 0:
			report["finished"].append(record("expédition", "Butin disponible",
				"Les repaires contiennent à nouveau du butin.", int(previous["next_at"])))


func absence_snapshot() -> Dictionary:
	return {"now": now, "resources": resources.duplicate(), "food_balance": food_balance_per_hour(),
		"battle_site": strategy_data.get("battle", {}).get("site", ""), "chronicle": chronicle.duplicate(),
		"commerce": strategy_data.get("commerce", {}).duplicate()}


func snapshot() -> Dictionary:
	return {"now": now, "founded_at": founded_at, "resources": resources.duplicate(), "levels": levels.duplicate(), "lots": lots.duplicate(),
		"lot_levels": lot_levels.duplicate(), "mages": mages, "allegiance": allegiance, "jobs": jobs.duplicate(true),
		"rivals": rivals.duplicate(true), "chronicle": chronicle.duplicate(true), "strategy": strategy_data.duplicate(true),
		"population": population, "worker_assignments": worker_assignments(), "population_progress": _population_progress,
		"payroll_due": payroll_due, "payroll_paid": payroll_paid, "payroll_unpaid": _payroll_unpaid,
		"unhoused_wounded": maxi(0, population - housing_capacity()),
		"acquired_technologies": acquired_technologies(), "research": research_in_progress(),
		"forged_items": forged_items(), "academy_goals": academy_goals.duplicate(true)}


func restore(data: Dictionary) -> bool:
	var saved_payroll_due: Variant = data.get("payroll_due", 0)
	var saved_payroll_paid: Variant = data.get("payroll_paid", 0.0)
	var saved_payroll_unpaid: Variant = data.get("payroll_unpaid", false)
	if not _integer_in_range(saved_payroll_due, 0, 9_007_199_254_740_991) or not saved_payroll_unpaid is bool \
			or not valid_number(saved_payroll_paid) or saved_payroll_paid < 0.0:
		return false
	for key in ["resources", "levels", "jobs", "rivals"]:
		if not data.get(key) is Dictionary:
			return false
	if not data.get("chronicle") is Array or not data.get("allegiance") is String:
		return false
	var saved_strategy: Variant = data.get("strategy", {})
	if not saved_strategy is Dictionary:
		return false
	var saved_goals: Variant = data.get("academy_goals", {})
	if not DailyGoals.valid(saved_goals):
		return false
	if not valid_number(data.get("now")) or not valid_number(data.get("mages")):
		return false
	if int(data["now"]) <= 0 or int(data["mages"]) < 1:
		return false
	var saved_foundation: Variant = data.get("founded_at", -1)
	if not _integer_in_range(saved_foundation, -1, int(data["now"])):
		return false
	if not _valid_saved_expedition_state(saved_strategy, int(data["now"])):
		return false
	if not data["allegiance"].is_empty() and not FACTIONS.has(data["allegiance"]):
		return false
	var saved_items: Variant = data.get("forged_items", [])
	if not saved_items is Array:
		return false
	var restored_items: Array[String] = []
	for id in saved_items:
		if not id is String or _forge_spec(id).is_empty() or id in restored_items:
			return false
		restored_items.append(id)
	if not _valid_saved_equipment(saved_strategy, restored_items):
		return false
	var restored_resources := {}
	for id in RESOURCE_STOCK:
		var fallback: Variant = RESOURCE_STOCK[id] if id in ["pierre", "ecus", "vivres", "fer"] else null
		if id == "vivres":
			fallback = LEGACY_FOOD_STOCK
		var stock: Variant = data["resources"].get(id, fallback)
		var maximum := MAX_SAVED_FOOD if id == "vivres" else MAX_SAVED_STOCK
		if not valid_number(stock) or stock < 0.0 or stock > maximum:
			return false
		restored_resources[id] = float(stock)
	for essence in TechCatalog.ESSENCES:
		var stock: Variant = data["resources"].get(essence, 0.0)
		if not valid_number(stock) or stock < 0.0 or stock > MAX_SAVED_STOCK:
			return false
		restored_resources[essence] = float(stock)
	var saved_technologies: Variant = data.get("acquired_technologies", [])
	var saved_research: Variant = data.get("research", {})
	if not saved_technologies is Array or not saved_research is Dictionary:
		return false
	var restored_technologies: Array[String] = []
	for id in saved_technologies:
		if not id is String or not TechCatalog.TECHNOLOGIES.has(id) or id in restored_technologies:
			return false
		if not _missing_prerequisite(id, restored_technologies).is_empty():
			return false
		restored_technologies.append(id)
	var restored_research := {}
	if not saved_research.is_empty():
		var id: Variant = saved_research.get("id")
		if not id is String or not TechCatalog.TECHNOLOGIES.has(id) or id in restored_technologies:
			return false
		if not _missing_prerequisite(id, restored_technologies).is_empty():
			return false
		var saved_now := int(data["now"])
		var start: Variant = saved_research.get("start")
		var end: Variant = saved_research.get("end")
		if not _integer_in_range(start, 1, saved_now) or not valid_number(end) or int(end) != end or end <= saved_now:
			return false
		restored_research = {"id": id, "start": int(start), "end": int(end)}
	for id in BUILDINGS:
		var level: Variant = data["levels"].get(id)
		var empty_plot: bool = id != "academie" and level == 0
		if not valid_number(level) or (not empty_plot and int(level) < 1):
			return false
	var saved_lots: Variant = data.get("lots", {})
	var saved_lot_levels: Variant = data.get("lot_levels", {})
	if not saved_lots is Dictionary or not saved_lot_levels is Dictionary:
		return false
	var restored_lots := {}
	var restored_lot_levels := {}
	for key in LOTS:
		var id: Variant = saved_lots.get(key, "")
		if not id is String or (not id.is_empty() and not LOT_BUILDINGS.has(id)):
			return false
		restored_lots[key] = id
		if not id.is_empty():
			var level: Variant = saved_lot_levels.get(key, 1)
			if not valid_number(level) or int(level) < 1:
				return false
			restored_lot_levels[key] = int(level)
	for id in FACTIONS:
		var rival: Variant = data["rivals"].get(id)
		if not rival is Dictionary or not valid_number(rival.get("level")) or not valid_number(rival.get("next")):
			return false
		if int(rival["level"]) < 1 or int(rival["next"]) <= 0:
			return false
	var pending_sites := {}
	for category in data["jobs"]:
		var job: Variant = data["jobs"][category]
		if not job is Dictionary or not job.get("id") is String:
			return false
		if not valid_number(job.get("start")) or not valid_number(job.get("end")):
			return false
		if float(job["end"]) <= float(job["start"]) or not _valid_job(category, job["id"]):
			return false
		if category == "expédition" and job.has("reward_reserved") and not job["reward_reserved"] is bool:
			return false
		if job.has("guided") and (category not in CONSTRUCTION_QUEUES or job["id"] != "academie" or not job["guided"] is bool):
			return false
		if category in CONSTRUCTION_QUEUES:
			var site := construction_site(job["id"])
			if pending_sites.has(site):
				return false
			pending_sites[site] = true
			if LOTS.has(site):
				var built: String = restored_lots[site]
				if not built.is_empty() and built != job["id"].get_slice("/", 1):
					return false
	for entry in data["chronicle"]:
		if not entry is Dictionary or not entry.get("category") is String:
			return false
		if not entry.get("title") is String or not entry.get("detail") is String or not valid_number(entry.get("at")):
			return false
	var positions := _worker_positions(data["levels"], restored_lots, restored_lot_levels)
	var housing := _housing(int(data["levels"]["academie"]), positions)
	var restored_population := mini(housing, maxi(LEGACY_POPULATION, _worker_total(positions) + LEGACY_FREE_RESIDENTS))
	var restored_assignments := positions
	var restored_progress := 0
	if data.has("population"):
		var residents: Variant = data["population"]
		var assignments: Variant = data.get("worker_assignments")
		var progress: Variant = data.get("population_progress", 0)
		var unhoused: Variant = data.get("unhoused_wounded", 0)
		if not _integer_in_range(unhoused, 0, 9_007_199_254_740_991 - housing):
			return false
		if not _integer_in_range(residents, MIN_POPULATION, housing + int(unhoused)) or not assignments is Dictionary:
			return false
		if maxi(0, int(residents) - housing) != int(unhoused):
			return false
		var longest_growth := roundi(POPULATION_STEP / QuestEffects.MIN_GROWTH_FACTOR)
		# Un malus peut avoir pris fin à l’instant de la sauvegarde, avant le prochain calcul.
		if not _integer_in_range(progress, 1 - SHORTAGE_STEP, longest_growth - 1):
			return false
		restored_population = int(residents)
		restored_progress = int(progress)
		restored_assignments = {}
		for site in assignments:
			var slots: int = positions.get(site, 0)
			# Les postes de vallée sont vérifiés dès que le serveur rattache sa carte.
			if site is String and not TerritoryMap.deposit(site).is_empty():
				slots = restored_population
			if not _integer_in_range(assignments[site], 1, slots):
				return false
			restored_assignments[site] = int(assignments[site])
		if _worker_total(restored_assignments) > restored_population:
			return false
	now = int(data["now"])
	payroll_due = int(saved_payroll_due) if saved_payroll_due > 0 else now + ArmyUnits.PAY_PERIOD
	payroll_paid = float(saved_payroll_paid)
	_payroll_unpaid = saved_payroll_unpaid
	founded_at = int(saved_foundation)
	resources = restored_resources
	_acquired_technologies = restored_technologies
	_research = restored_research
	_forged_items = restored_items
	population = restored_population
	_worker_assignments = restored_assignments
	_population_progress = restored_progress
	levels = data["levels"].duplicate()
	lots = restored_lots
	lot_levels = restored_lot_levels
	mages = int(data["mages"])
	allegiance = data["allegiance"]
	jobs = data["jobs"].duplicate(true)
	rivals = data["rivals"].duplicate(true)
	chronicle = data["chronicle"].duplicate(true)
	for event: Dictionary in chronicle:
		if is_foundation(event):
			# Le Conseil des anciennes sauvegardes attend encore ce titre pour sa graine.
			event["id"] = FOUNDATION_ID
			event["title"] = FOUNDATION_SAVE_TITLE
			if founded_at < 0 and event["at"] >= 0 and event["at"] <= now:
				founded_at = int(event["at"])
		elif String(event["title"]).ends_with(" · " + LEGACY_GROVE_NAME):
			# « Futaie » est devenue « Camp de bûcherons » (2026-12-06) : la Chronique suit le nouveau nom.
			event["title"] = String(event["title"]).trim_suffix(LEGACY_GROVE_NAME) + BUILDINGS["futaie"]["name"]
	strategy_data = saved_strategy.duplicate(true)
	academy_goals = saved_goals.duplicate(true)
	for key in ["convalescence", "expedition_credits"]:
		if strategy_data.has(key):
			var state: Dictionary = strategy_data[key]
			state["count"] = int(state["count"])
			state["next_at"] = int(state["next_at"])
	_valley_deposit_map = {}
	_deposit_seat = "1"
	return true


static func _valid_saved_expedition_state(data: Dictionary, at: int) -> bool:
	if data.has("convalescence"):
		var waiting: Variant = data["convalescence"]
		if not waiting is Dictionary or not _integer_in_range(waiting.get("count"), 1, 9_007_199_254_740_991) \
				or not _integer_in_range(waiting.get("next_at"), at + 1, at + SECONDS_PER_HOUR):
			return false
	if data.has("expedition_credits"):
		var credits: Variant = data["expedition_credits"]
		if not credits is Dictionary or not _integer_in_range(credits.get("count"), 0, EXPEDITION_CREDIT_LIMIT):
			return false
		if credits["count"] == EXPEDITION_CREDIT_LIMIT:
			return _integer_in_range(credits.get("next_at"), 0, 0)
		return _integer_in_range(credits.get("next_at"), at + 1, at + EXPEDITION_RECHARGE)
	return true


static func _valid_saved_equipment(data: Dictionary, inventory: Array[String]) -> bool:
	var artifacts: Variant = data.get("hero_artifacts", {})
	var weapons: Variant = data.get("equipped_weapons", {})
	if not artifacts is Dictionary or not weapons is Dictionary:
		return false
	var assigned := {}
	for items in artifacts.values():
		if not items is Array or items.size() != 1:
			return false
		var id: Variant = items[0]
		if not RelicCatalog.ARTIFACTS.has(id) or id not in inventory or assigned.has(id):
			return false
		assigned[id] = true
	for unit in weapons:
		var id: Variant = weapons[unit]
		if not RelicCatalog.WEAPONS.has(id) or id not in inventory or assigned.has(id) \
				or unit not in RelicCatalog.WEAPONS[id]["units"]:
			return false
		assigned[id] = true
	return true


static func valid_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _integer_in_range(value: Variant, lower: int, upper: int) -> bool:
	return valid_number(value) and value >= lower and value <= upper and int(value) == value


func _valid_job(category: String, id: String) -> bool:
	match category:
		"construction", "construction_2":
			return BUILDINGS.has(id) or (id.get_slice_count("/") == 2 and LOTS.has(id.get_slice("/", 0)) and LOT_BUILDINGS.has(id.get_slice("/", 1)))
		"formation": return id == "mage"
		"expédition": return EXPEDITIONS.has(id)
	return false


func _schedule(category: String, id: String, price: Dictionary, duration: int) -> bool:
	if jobs.has(category) or not spend(price):
		return false
	jobs[category] = {"id": id, "start": now, "end": now + duration}
	return true


func _produce_until(timestamp: int, report: Dictionary, desert_away: Callable) -> void:
	if timestamp <= now:
		return
	# Le stock entier en millièmes de vivres-secondes conserve les pertes
	# fractionnaires de guerre entre deux seuils démographiques.
	var stock_scale := FOOD_RATE_SCALE * SECONDS_PER_HOUR
	var stock := roundi(float(resources["vivres"]) * stock_scale)
	var storage := storage_capacity("vivres") * stock_scale
	var growth_stock := GROWTH_FOOD_RESERVE * stock_scale
	var housing := housing_capacity()
	var army := soldiers()
	if payroll_due <= now:
		payroll_due = now + ArmyUnits.PAY_PERIOD
	while now < timestamp:
		var rates := production_rates(true)
		var balance := _food_balance_scaled(rates["vivres"], army)
		var seconds := timestamp - now
		if army > 0:
			seconds = mini(seconds, payroll_due - now)
		var trend := 0
		if balance > 0 and population < housing:
			if stock >= growth_stock:
				trend = 1
			else:
				seconds = mini(seconds, _seconds_to_threshold(growth_stock - stock, balance))
		elif balance < 0 and (population > MIN_POPULATION or home_soldiers() > 0):
			if stock == 0:
				trend = -1
			else:
				seconds = mini(seconds, _seconds_to_threshold(stock, -balance))

		if _population_progress * trend <= 0:
			_population_progress = 0
		var period := growth_period() if trend > 0 else SHORTAGE_STEP
		if trend != 0:
			if absi(_population_progress) >= period:
				# Fin d’un malus de croissance : l’attente déjà faite suffit au délai normal.
				_change_population(trend)
				_population_progress = 0
				army = soldiers()
				continue
			seconds = mini(seconds, period - absi(_population_progress))
		# Effets temporaires d’une quête : production et croissance changent à l’heure exacte.
		seconds = mini(seconds, QuestEffects.next_boundary(self, now, timestamp) - now)
		var hours := float(seconds) / SECONDS_PER_HOUR
		for resource in rates:
			if resource != "vivres":
				var current := float(resources[resource])
				var available: float = current + hours * rates[resource]
				if resource == "ecus":
					var due := ArmyUnits.daily_pay(army) * seconds / ArmyUnits.PAY_PERIOD
					var paid := minf(available, due)
					_payroll_unpaid = _payroll_unpaid or paid < due - 0.000000001
					payroll_paid += paid
					available -= paid
				resources[resource] = minf(available, maxf(current, storage_capacity(resource)))
				if not academy_goals.is_empty() and resource in DailyGoals.HARVESTS:
					DailyGoals.note(academy_goals, resource, hours * rates[resource])
		# Une réserve héritée ou livrée au-delà du plafond reste disponible.
		stock = clampi(stock + balance * seconds, 0, maxi(stock, storage))
		now += seconds
		_population_progress += trend * seconds
		if absi(_population_progress) == period:
			_change_population(trend)
			_population_progress = 0
			army = soldiers()
		if now >= payroll_due:
			if army > 0 and _payroll_unpaid and resources["ecus"] <= 0.000000001:
				var event := _review_payroll(army, desert_away)
				if not event.is_empty():
					report["finished"].append(event)
				army = soldiers()
			_payroll_unpaid = false
			payroll_due = now + ArmyUnits.PAY_PERIOD - (now - payroll_due) % ArmyUnits.PAY_PERIOD
	resources["vivres"] = float(stock) / stock_scale


func _review_payroll(army: int, desert_away: Callable) -> Dictionary:
	var due := ArmyUnits.unpaid_departures(army)
	var gone := ArmyUnits.remove(strategy_data.get("units", {}), due, true)
	var training: Array = strategy_data.get("training", [])
	for job: Dictionary in training.duplicate():
		if gone == due:
			break
		if job.get("kind") == "unit":
			var leaving := mini(int(job["quantity"]), due - gone)
			job["quantity"] = int(job["quantity"]) - leaving
			gone += leaving
			if job["quantity"] == 0:
				training.erase(job)
	var battle: Dictionary = strategy_data.get("battle", {})
	if gone < due and not battle.has("report") and battle.has("state"):
		var state: Dictionary = battle["state"]
		gone += BattleEngine.desert(state, state["forces"]["attacker"]["owner"], due - gone)
	if gone < due and desert_away.is_valid():
		var returning: int = desert_away.call(due - gone)
		strategy_data[SOLDIERS_AWAY_KEY] = maxi(0, int(strategy_data.get(SOLDIERS_AWAY_KEY, 0)) - returning)
		gone += returning
	if gone == 0:
		return {}
	var housed := welcome_veterans(gone)
	var detail := "%d soldats quittent l’armée. %d redeviennent habitants." % [gone, housed]
	if housed < gone:
		detail += " %d partent faute de logement." % (gone - housed)
	return record("population", "Solde impayée · désertions", detail)


static func _seconds_to_threshold(distance: int, speed: int) -> int:
	@warning_ignore("integer_division")
	return (distance - 1) / speed + 1


func _change_population(trend: int) -> void:
	if trend > 0:
		population = mini(housing_capacity(), population + PopulationUnits.COHORT)
		return
	var departures := PopulationUnits.departures(population, DEPARTURE_RATIO)
	population = maxi(MIN_POPULATION, population - departures)
	_desert(DEPARTURE_RATIO)
	_release_surplus_workers()


## La disette touche aussi l’armée (P2) : à chaque départ d’habitants, la même part des soldats de la
## réserve quitte la caserne (arrondie au soldat supérieur), troupe par troupe dans l’ordre du catalogue.
func _desert(ratio: float) -> void:
	var units: Variant = strategy_data.get("units")
	var home := home_soldiers()
	if home <= 0 or not units is Dictionary:
		return
	# 100 × 0,07 vaut 7,000…01 en virgule flottante : la marge évite un déserteur de trop.
	var leaving := mini(home, ceili(home * ratio - 0.000001))
	var gone := leaving
	for unit: String in ArmyCatalog.UNITS:
		if leaving <= 0:
			break
		var present := maxi(0, int(units.get(unit, 0)))
		var lost := mini(present, ceili(present * ratio - 0.000001))
		lost = mini(lost, leaving)
		if lost > 0:
			units[unit] = present - lost
			leaving -= lost
	record("population", "Désertions", "La disette frappe la caserne : %s soldats quittent l’armée." % (gone - leaving))


func _release_surplus_workers() -> void:
	var surplus := -free_workers()
	if surplus <= 0:
		return
	# On conserve les postes vivriers tant que les départs peuvent être absorbés ailleurs.
	var sites := _worker_assignments.keys()
	sites.sort()
	for food_jobs in [false, true]:
		for site in sites:
			var feeds_city := _site_spec(site, lots).has("food_per_worker") or _deposit_output(site, 1).has("vivres")
			if feeds_city != food_jobs:
				continue
			var count := mini(surplus, int(_worker_assignments[site]))
			release_workers(site, count)
			surplus -= count
			if surplus == 0:
				return


func _staff_new_posts(site: String, previous_slots: int) -> void:
	# Le chantier pourvoit les nouveaux postes si possible. Les anciennes vacances restent libres.
	var opened := worker_slots(site) - previous_slots
	if opened > 0:
		assign_workers(site, mini(opened, free_workers()))


func _finish(category: String, id: String, guided := false) -> Dictionary:
	match category:
		"construction", "construction_2":
			var site := construction_site(id)
			var previous_slots := worker_slots(site)
			if not BUILDINGS.has(id):
				if not lots[site].is_empty():
					lot_levels[site] = int(lot_levels[site]) + 1
					_staff_new_posts(site, previous_slots)
					var detail := "Niveau %s atteint sur le terrain « %s »." % [lot_levels[site], LOTS[site]]
					return _log("cité", "Amélioration · " + construction_name(id), detail, now)
				lots[site] = id.get_slice("/", 1)
				lot_levels[site] = 1
				_staff_new_posts(site, previous_slots)
				return _log("cité", "Construction · " + construction_name(id), "Chantier achevé sur le terrain « %s »." % LOTS[site], now)
			var unveiled := PackedStringArray()
			if id == "academie":
				for lot in LOTS:
					if LOT_REQUIREMENTS[lot] == int(levels[id]) + 1 and not lot_unlocked(lot):
						unveiled.append(LOTS[lot])
			var first_build := int(levels[id]) == 0
			levels[id] = int(levels[id]) + 1
			if id == "academie" and int(levels[id]) == 2 and not strategy_data.has(FIRST_STEPS_KEY):
				# Une fois par partie : Maëlys et ses gardes rejoignent l’Académie (first_steps.gd).
				strategy_data[FIRST_STEPS_KEY] = {"academy_at": now}
				if guided:
					strategy_data[FIRST_STEPS_KEY]["guided"] = true
			if first_build and id in FIRST_BUILDINGS:
				# Un bûcheron et un serriste : le bois arrive dès la livraison, la fondation
				# est nourrie, et des bras restent libres pour les autres chantiers.
				assign_workers(site, mini(PopulationUnits.COHORT, free_workers()))
			else:
				_staff_new_posts(site, previous_slots)
			if first_build:
				return _log("cité", "Construction · " + construction_name(id), "Chantier achevé.", now)
			var detail := "Niveau %s atteint." % levels[id]
			if not unveiled.is_empty():
				detail += " Le voile se lève sur %s." % ", ".join(unveiled)
			return _log("cité", "Amélioration · " + BUILDINGS[id]["name"], detail, now)
		"formation":
			mages += 1
			return _log("académie", "Un mage a terminé sa formation", "%s mages sont prêts à partir." % mages, now)
		"expédition":
			DailyGoals.note(academy_goals, "victory", 1)
			if not jobs[category].get("reward_reserved", true):
				return _log("expédition", "Retour des mages · " + EXPEDITIONS[id]["name"], "Expédition sans butin.", now)
			var reward := expedition_loot(id)
			for resource in reward:
				resources[resource] += reward[resource]
			return _log("expédition", "Retour des mages · " + EXPEDITIONS[id]["name"], "%s cristaux rapportés à la cité." % reward["cristaux"], now)
	return {}


func record(category: String, title: String, detail: String, timestamp: int = -1) -> Dictionary:
	return _log(category, title, detail, now if timestamp < 0 else timestamp)


func _log(category: String, title: String, detail: String, timestamp: int) -> Dictionary:
	var entry := {"category": category, "title": title, "detail": detail, "at": timestamp}
	var index := 0
	while index < chronicle.size() and chronicle[index]["at"] > timestamp:
		index += 1
	chronicle.insert(index, entry)
	if chronicle.size() > MAX_LOG:
		chronicle.resize(MAX_LOG)
	return entry
