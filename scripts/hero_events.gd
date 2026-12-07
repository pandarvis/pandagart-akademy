extends RefCounted
## Héros d’événement : Izel, Bastien, Ysée et Constance ne se forment pas. Chacun rejoint l’Académie
## une seule fois par partie, sur un exploit du joueur (décision du 2026-12-05). En vallée, chaque siège
## a sa cité, donc ses propres exploits.
##
## Façons d’obtenir un héros (clé « join » de Strategy.HEROES) :
## - formation (sans clé) : l’Académie atteint le niveau requis, puis le joueur forme le héros ;
## - « gift » : Maëlys, offerte au passage de l’Académie au niveau II (first_steps.gd) ;
## - « event » : un exploit suivi ici (EVENTS).
## Une arrivée sans formation passe toujours par grant() : le héros entre dans la troupe, la Chronique
## l’annonce et le registre « joined » déclenche la scène d’arrivée (heroes_screen.gd). Une autre façon
## d’obtenir un héros (par exemple une quête) appelle grant() avec sa propre source.
##
## État d’une cité, dans strategy_data[KEY] :
## - caravans : caravanes du joueur arrivées sans perte (cumul) ;
## - earned : {héros: seconde} exploits accomplis, que le prochain advance() change en arrivée ;
## - joined : {héros: {at, source, welcome}} héros arrivés, jamais retirés ;
## - fever : fièvre d’un bourg {status, city, name, at, deadline, remedy?, attempt}, status scheduled,
##   active, cured ou failed ; penalty : {city, from, until} baisse de production après une fièvre manquée.
## Ce script ne dépend pas de strategy.gd, qui le lit (pas de dépendance circulaire).

const Catalog = preload("res://scripts/army_catalog.gd")
const Map = preload("res://scripts/territory_map.gd")
const Format = preload("res://scripts/ui_format.gd")

const KEY := "hero_events"
const SOURCE_EVENT := "event"
## Indice complet (fiche du héros) et indice court (carte de la galerie), après « Rejoint l’Académie : ».
## counter et target : progression mesurable, affichée « label : valeur / cible ».
const EVENTS := {
	"izel": {"hint": "soignez à temps un de vos bourgs frappé par la fièvre.",
		"short": "un bourg soigné de la fièvre"},
	"bastien": {"hint": "remportez une victoire contre une cité ou une garnison des Royaumes humains.",
		"short": "une victoire sur les humains"},
	"ysee": {"hint": "menez dix caravanes à bon port, sans en perdre aucune.",
		"short": "10 caravanes sans perte", "counter": "caravans", "target": 10, "label": "Caravanes sans perte"},
	"constance": {"hint": "quand une de vos cases est attaquée, évacuez ses villageois sans en perdre.",
		"short": "une case attaquée évacuée"},
}
## Expédition d’une garnison humaine : la Garnison du Voile (fusiliers et artilleurs) de strategy.gd.
const HUMAN_GARRISONS := ["tour"]
const HUMAN_FACTION := "humains"

## Fièvre d’un bourg (Izel). Rare : au plus tôt après le niveau III de l’Académie, une à deux fois par
## partie au plus (une nouvelle fièvre seulement si la précédente a été manquée).
const FEVER_ACADEMY := 3
const FEVER_HERBS := 60
const FEVER_SECONDS := 12 * 3600
## Délai avant la première fièvre, puis entre une fièvre manquée et la suivante : [minimum, étendue].
const FEVER_FIRST_DELAY := [8 * 3600, 16 * 3600]
const FEVER_RETRY_DELAY := [3 * 86_400, 2 * 86_400]
## Petite conséquence d’une fièvre manquée : le bourg produit moins de vivres pendant un jour.
const FEVER_PENALTY_SECONDS := 24 * 3600
const FEVER_PRODUCTION := 0.75
## Formations lancées avant la décision du 2026-12-05 : remboursées si l’exploit arrive avant leur fin.
## Agathe (quête « Le cachot oublié », story_quests.gd) suit la même règle.
const LEGACY_TRAINING_COST := {"izel": {"herbes": 540, "cristaux": 90}, "ysee": {"herbes": 315, "cristaux": 48},
	"agathe": {"herbes": 270, "cristaux": 54}}


static func is_event_hero(hero: String) -> bool:
	return EVENTS.has(hero)


static func _state(world) -> Dictionary:
	var saved: Variant = world.strategy_data.get(KEY)
	return saved if saved is Dictionary else {}


## État écrit : crée les registres manquants (ancienne sauvegarde, valeurs abîmées).
static func _writable(world) -> Dictionary:
	var saved := _state(world)
	if saved.is_empty():
		world.strategy_data[KEY] = saved
	for key: String in ["earned", "joined"]:
		if not saved.get(key) is Dictionary:
			saved[key] = {}
	if not _number(saved.get("caravans")) or int(saved["caravans"]) < 0:
		saved["caravans"] = 0
	return saved


static func joined(world) -> Dictionary:
	var saved: Variant = _state(world).get("joined")
	return saved if saved is Dictionary else {}


static func has_joined(world, hero: String) -> bool:
	return joined(world).has(hero)


## Héros arrivés sans formation à présenter par la scène d’arrivée.
static func welcomed(world) -> Array[String]:
	var result: Array[String] = []
	var registry := joined(world)
	for hero: String in registry:
		if registry[hero] is Dictionary and registry[hero].get("welcome", false):
			result.append(hero)
	return result


static func caravans(world) -> int:
	var count: Variant = _state(world).get("caravans", 0)
	return maxi(0, int(count)) if _number(count) else 0


## Note un exploit accompli : l’arrivée est inscrite au prochain advance(), une seule fois par partie.
static func earn(world, hero: String, at: int) -> bool:
	if not EVENTS.has(hero) or has_joined(world, hero):
		return false
	var saved := _writable(world)
	if saved["earned"].has(hero):
		return false
	saved["earned"][hero] = at
	return true


## Une caravane du joueur est arrivée (marché, ravitaillement d’un bourg, livraison à l’autre cité, herbes
## contre la fièvre). lost : caravane perdue en route, qui ne compte pas.
static func note_caravan(world, at: int, lost := false) -> void:
	if lost:
		return
	var saved := _writable(world)
	saved["caravans"] = int(saved["caravans"]) + 1
	if int(saved["caravans"]) >= int(EVENTS["ysee"]["target"]):
		earn(world, "ysee", at)


## Victoire du joueur contre une expédition de strategy.gd (site) : la Garnison du Voile est humaine.
static func note_expedition_victory(world, site: String, at: int) -> void:
	if site in HUMAN_GARRISONS:
		earn(world, "bastien", at)


## Victoire d’une campagne de la carte contre une cité ou une case d’un royaume de cette faction.
static func note_campaign_victory(world, faction: String, at: int) -> void:
	if faction == HUMAN_FACTION:
		earn(world, "bastien", at)


## Évacuation d’une case attaquée : tous les villageois regagnent leur cité. Il faut en mettre au moins un
## à l’abri pour que l’exploit compte.
static func note_evacuation(world, saved: int, at: int) -> void:
	if saved > 0:
		earn(world, "constance", at)


## Inscrit un héros qui rejoint l’Académie sans formation. Renvoie l’entrée de Chronique, vide si le
## héros était déjà arrivé ainsi. Un héros déjà formé (ancienne sauvegarde) reste tel quel, sans scène.
## Une formation de ce héros encore en cours est remboursée : il arrive tout de suite.
static func grant(world, hero: String, at: int, source: String, title := "", detail := "") -> Dictionary:
	if not Catalog.HEROES.has(hero) or has_joined(world, hero):
		return {}
	var saved := _writable(world)
	var strategy: Dictionary = world.strategy_data
	if not strategy.get("heroes") is Dictionary:
		strategy["heroes"] = {}
	var already: bool = strategy["heroes"].get(hero) == true
	var queue: Variant = strategy.get("training")
	if queue is Array:
		for job: Variant in queue.duplicate():
			if job is Dictionary and job.get("kind") == "hero" and job.get("id") == hero:
				queue.erase(job)
				var price: Dictionary = LEGACY_TRAINING_COST.get(hero, {})
				for resource: String in price:
					world.resources[resource] = float(world.resources.get(resource, 0.0)) + price[resource]
	strategy["heroes"][hero] = true
	var leader: Variant = strategy.get("selected_hero", "")
	if not leader is String or leader.is_empty():
		strategy["selected_hero"] = hero
	saved["joined"][hero] = {"at": at, "source": source, "welcome": not already}
	saved["earned"].erase(hero)
	if already:
		return {}
	var name: String = Catalog.HEROES[hero]["name"]
	var entry: Dictionary = world.record("académie", title if not title.is_empty() else "%s rejoint l’Académie" % name,
		detail, at)
	entry["type"] = "hero_event"
	entry["hero"] = hero
	return entry


## Échéances jusqu’à world.now : fièvre d’un bourg, puis arrivées des héros mérités. atlas et seat
## désignent la carte et le siège de la cité (le solo a le siège « 1 »). Renvoie les entrées de Chronique.
static func advance(world, atlas: Dictionary, seat: String) -> Array:
	var events: Array = _advance_fever(world, atlas, seat)
	var returns: Array = _state(world).get("remedy_returns", [])
	for index in range(returns.size() - 1, -1, -1):
		if int(returns[index]) <= int(world.now):
			world.resources["herbes"] += FEVER_HERBS
			returns.remove_at(index)
	var earned: Variant = _state(world).get("earned")
	if earned is Dictionary and not earned.is_empty():
		var order: Array = earned.keys()
		order.sort_custom(func(a: String, b: String) -> bool: return [int(earned[a]), a] < [int(earned[b]), b])
		for hero: String in order:
			var entry := grant(world, hero, int(earned[hero]), SOURCE_EVENT, "", _join_detail(world, hero))
			if not entry.is_empty():
				events.append(entry)
	return events


static func _join_detail(world, hero: String) -> String:
	match hero:
		"izel":
			var fever := _fever(world)
			return "Les herbes sont arrivées à temps %s : Izel soigne les fiévreux et reste à l’Académie." % \
				at_place(str(fever.get("name", "")))
		"bastien":
			return "Votre victoire sur les Royaumes humains impressionne l’artilleur : il met sa batterie au service de l’Académie."
		"ysee":
			return "Dix caravanes arrivées sans perte : la postière Ysée rejoint l’Académie avec sa chouette."
		"constance":
			return "Vos villageois ont quitté la case attaquée sans une perte : Constance prend le fanion de l’Académie."
	return ""


# --- Ligne de la galerie et des objectifs ------------------------------------------------------------

## Indice et progression d’un héros d’événement pour l’affichage : {hint, short, text?, brief?, value?,
## target?}. text est la ligne de progression quand elle est mesurable (caravanes, fièvre en cours) ;
## brief, sa version courte pour une carte de la galerie.
static func progress(world, hero: String) -> Dictionary:
	if not EVENTS.has(hero):
		return {}
	var spec: Dictionary = EVENTS[hero]
	var result := {"hint": spec["hint"], "short": spec["short"], "joined": has_joined(world, hero)}
	if spec.has("counter"):
		var target := int(spec["target"])
		result["value"] = mini(caravans(world), target)
		result["target"] = target
		result["text"] = "%s : %d / %d" % [spec["label"], result["value"], target]
		result["brief"] = result["text"]
	elif hero == "izel":
		var fever := fever_view(world)
		if not fever.is_empty() and fever["status"] == "active":
			if fever.has("remedy"):
				var arrival := Format.duration(int(fever["remedy"]["arrives_at"]) - int(world.now))
				result["text"] = "Herbes en route vers %s · arrivée dans %s" % [the_place(fever["name"]), arrival]
				result["brief"] = "Herbes en route · " + arrival
			else:
				var left := Format.duration(int(fever["deadline"]) - int(world.now))
				result["text"] = "Fièvre %s : %d herbes à livrer, encore %s" % [at_place(fever["name"]), FEVER_HERBS, left]
				result["brief"] = "Fièvre en cours · encore " + left
	return result


## Héros d’événement pas encore arrivés, dans l’ordre d’EVENTS, avec leur progression.
static func rows(world) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var roster: Variant = world.strategy_data.get("heroes")
	for hero: String in EVENTS:
		if has_joined(world, hero) or (roster is Dictionary and roster.get(hero) == true):
			continue
		var row := progress(world, hero)
		row["hero"] = hero
		row["name"] = Catalog.HEROES[hero]["name"]
		result.append(row)
	return result


# --- Fièvre d’un bourg (Izel) -------------------------------------------------------------------------

static func _fever(world) -> Dictionary:
	var fever: Variant = _state(world).get("fever")
	return fever if fever is Dictionary and fever.get("status") is String and fever.get("city") is String \
		and _number(fever.get("at")) and _number(fever.get("deadline")) else {}


## Fièvre déclarée ou soignée (les fièvres à venir restent secrètes) : {status, city, name, at, deadline,
## remedy?}. Vide s’il n’y en a pas.
static func fever_view(world) -> Dictionary:
	var fever := _fever(world)
	if fever.is_empty() or fever["status"] == "scheduled":
		return {}
	return fever.duplicate(true)


## Fièvre en cours dans ce bourg (déclarée, pas encore soignée ni manquée), sinon vide.
static func active_fever(world, city: String) -> Dictionary:
	var fever := fever_view(world)
	return fever if fever.get("status") == "active" and fever["city"] == city else {}


## Prochaine fièvre programmée (pour les notifications), sinon vide.
static func scheduled_fever(world) -> Dictionary:
	var fever := _fever(world)
	return fever.duplicate() if fever.get("status") == "scheduled" else {}


## Bourg affaibli par une fièvre manquée : {city, from, until}, ou vide.
static func penalty(world, city := "", at := -1) -> Dictionary:
	var saved: Variant = _state(world).get("penalty")
	if not saved is Dictionary or not saved.get("city") is String or not _number(saved.get("until")):
		return {}
	var moment: int = int(world.now) if at < 0 else at
	if (not city.is_empty() and saved["city"] != city) or moment < int(saved.get("from", 0)) or moment >= int(saved["until"]):
		return {}
	return saved.duplicate()


## Facteur de production de vivres du bourg à cette seconde : réduit pendant le jour qui suit une fièvre
## manquée. Ne dépend que des échéances enregistrées : un long rattrapage hors ligne l’applique à l’heure.
static func food_factor(world, city: String, at: int) -> float:
	if not penalty(world, city, at).is_empty():
		return FEVER_PRODUCTION
	var fever := _fever(world)
	if fever.get("status") == "active" and fever["city"] == city and not fever.has("remedy") \
			and at >= int(fever["deadline"]) and at < int(fever["deadline"]) + FEVER_PENALTY_SECONDS:
		return FEVER_PRODUCTION
	return 1.0


## Prochaine seconde après from où la production d’un bourg change, au plus limit.
static func next_boundary(world, from: int, limit: int) -> int:
	var next := limit
	var marks: Array[int] = []
	var fever := _fever(world)
	if fever.get("status") == "active" and not fever.has("remedy"):
		marks.append_array([int(fever["deadline"]), int(fever["deadline"]) + FEVER_PENALTY_SECONDS])
	var saved: Variant = _state(world).get("penalty")
	if saved is Dictionary and _number(saved.get("from")) and _number(saved.get("until")):
		marks.append_array([int(saved["from"]), int(saved["until"])])
	for mark: int in marks:
		if mark > from:
			next = mini(next, mark)
	return next


## Raison qui empêche d’envoyer les herbes à ce bourg, vide si l’envoi est possible. arrives_at : arrivée
## de la caravane partie maintenant de la capitale (trajet d’un ravitaillement, territory.gd).
static func remedy_blocker(world, city: String, arrives_at: int) -> String:
	var fever := active_fever(world, city)
	if fever.is_empty() or int(world.now) < int(fever["at"]) or int(world.now) >= int(fever["deadline"]):
		return "Aucune fièvre ne frappe ce bourg."
	if fever.has("remedy"):
		return "Les herbes sont déjà en route."
	if arrives_at > int(fever["deadline"]):
		return "Trop tard : la caravane arriverait après la fin de la fièvre."
	if float(world.resources.get("herbes", 0.0)) + 0.000001 < FEVER_HERBS:
		return "Il manque des herbes à la capitale (%d requises)." % FEVER_HERBS
	return ""


## Envoie les herbes depuis la capitale. L’appelant a vérifié remedy_blocker().
static func send_remedy(world, city: String, arrives_at: int) -> bool:
	if not remedy_blocker(world, city, arrives_at).is_empty():
		return false
	world.resources["herbes"] = float(world.resources["herbes"]) - FEVER_HERBS
	_writable(world)["fever"]["remedy"] = {"sent_at": int(world.now), "arrives_at": arrives_at}
	return true


static func turn_back_remedy(world, return_at: int) -> void:
	var saved := _writable(world)
	saved["fever"].erase("remedy")
	if not saved.has("remedy_returns"):
		saved["remedy_returns"] = []
	saved["remedy_returns"].append(return_at)


## « le Bourg du Gué » ou « Val d’Argent » : nom d’un bourg dans une phrase (comme les caravanes).
static func the_place(name: String) -> String:
	if name.is_empty():
		return "votre bourg"
	return "le " + name if name.begins_with("Bourg ") else name


## « au Bourg du Gué » ou « à Val d’Argent ».
static func at_place(name: String) -> String:
	if name.is_empty():
		return "dans votre bourg"
	return "au " + name if name.begins_with("Bourg ") else "à " + name


static func _bourgs(atlas: Dictionary, seat: String) -> Array[String]:
	var capital: String = atlas.get("seats", {}).get(seat, {}).get("capital", "")
	var result: Array[String] = []
	for id: String in atlas.get("cities", {}):
		var city: Dictionary = atlas["cities"][id]
		if id != capital and str(city.get("seat", "")) == seat:
			result.append(id)
	# Le plus peuplé d’abord, puis l’ordre des identifiants : un choix stable en solo comme en vallée.
	result.sort_custom(func(a: String, b: String) -> bool:
		var pa := int(atlas["cities"][a].get("population", 0))
		var pb := int(atlas["cities"][b].get("population", 0))
		return pa > pb or (pa == pb and a < b))
	return result


static func _delay(world, atlas: Dictionary, seat: String, attempt: int, window: Array) -> int:
	var capital: String = atlas.get("seats", {}).get(seat, {}).get("capital", seat)
	var roll := absi(("fievre/%s/%s/%d" % [capital, world.founded_at, attempt]).hash())
	return int(window[0]) + roll % maxi(1, int(window[1]))


static func _schedule(world, atlas: Dictionary, seat: String, from: int, attempt: int, window: Array) -> void:
	var bourgs := _bourgs(atlas, seat)
	var at := from + _delay(world, atlas, seat, attempt, window)
	_writable(world)["fever"] = {"status": "scheduled", "city": bourgs[0] if not bourgs.is_empty() else "",
		"name": "", "at": at, "deadline": at + FEVER_SECONDS, "attempt": attempt}


static func _advance_fever(world, atlas: Dictionary, seat: String) -> Array:
	var events: Array = []
	var roster: Variant = world.strategy_data.get("heroes")
	var izel_here: bool = has_joined(world, "izel") or _state(world).get("earned", {}).has("izel") \
		or (roster is Dictionary and roster.get("izel") == true)
	var fever := _fever(world)
	var now := int(world.now)
	if fever.is_empty():
		# Une ancienne formation d’Izel (sauvegarde d’avant la décision) dispense de la fièvre.
		if izel_here or int(world.building_level("academie")) < FEVER_ACADEMY or _bourgs(atlas, seat).is_empty():
			return events
		_schedule(world, atlas, seat, now, 0, FEVER_FIRST_DELAY)
		fever = _fever(world)
	if fever["status"] == "scheduled":
		if izel_here:
			_state(world).erase("fever")
			return events
		if now < int(fever["at"]):
			return events
		var bourgs := _bourgs(atlas, seat)
		if bourgs.is_empty():
			# Plus aucun bourg : la fièvre attendra le prochain.
			_state(world).erase("fever")
			return events
		if fever["city"] not in bourgs:
			fever["city"] = bourgs[0]
		var start := int(fever["at"])
		fever["status"] = "active"
		fever["name"] = String(atlas["cities"][fever["city"]].get("name", Map.title(fever["city"], Map.profile_of(atlas))))
		var entry: Dictionary = world.record("territoire", "Fièvre · " + fever["name"],
			"Une fièvre frappe %s. Envoyez %d herbes depuis la capitale (fiche du bourg) avant %s : une guérisseuse pourrait répondre à l’appel." % [
				the_place(fever["name"]), FEVER_HERBS, Format.duration(FEVER_SECONDS)], start)
		entry["type"] = "fever"
		entry["city"] = fever["city"]
		events.append(entry)
	if fever["status"] == "active":
		var remedy: Variant = fever.get("remedy")
		if remedy is Dictionary and now >= int(remedy["arrives_at"]):
			var arrived := int(remedy["arrives_at"])
			fever["status"] = "cured"
			note_caravan(world, arrived)
			earn(world, "izel", arrived)
		elif not remedy is Dictionary and now >= int(fever["deadline"]):
			var deadline := int(fever["deadline"])
			_writable(world)["penalty"] = {"city": fever["city"], "from": deadline, "until": deadline + FEVER_PENALTY_SECONDS}
			var entry: Dictionary = world.record("territoire", "Fièvre passée · " + fever["name"],
				"Les herbes ne sont pas arrivées à temps. Les malades guérissent lentement : %s produit %d %% de vivres en moins pendant %s." % [
					the_place(fever["name"]), roundi(100.0 * (1.0 - FEVER_PRODUCTION)), Format.duration(FEVER_PENALTY_SECONDS)], deadline)
			entry["type"] = "fever"
			entry["city"] = fever["city"]
			events.append(entry)
			_schedule(world, atlas, seat, deadline, int(fever.get("attempt", 0)) + 1, FEVER_RETRY_DELAY)
	return events


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))
