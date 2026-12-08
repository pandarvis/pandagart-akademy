extends RefCounted
## Notifications locales iOS : prochaines échéances de la partie du joueur.
##
## Le jeu calcule ici les échéances (chantiers et améliorations, formations de mages, de héros et de troupes,
## recherche, retour d’expédition, caravanes envoyées par le joueur, caravane d’une route commerciale qui sera
## interceptée (tirage déterministe, commerce.gd), entrepôt plein prévisible, passage de rang
## d’un héros à l’étude, quête scénarisée qui commence ou dont une étape longue se termine, fin du préavis
## de 12 h d’une guerre déclarée, par le siège ou contre lui, diplomacy.gd) et les écrit
## dans user://notifications.json (= Documents/notifications.json sur iOS). Le plugin natif
## ios/plugins/pandagart_notifications lit ce fichier quand l’app passe en arrière-plan et programme les
## notifications sur l’appareil ; aucune notification n’est envoyée par un serveur (compte Apple gratuit).
##
## Règles de confort : au plus MAX_NOTIFICATIONS, regroupement des échéances à moins de GROUP_WINDOW secondes
## d’écart, heures calmes de QUIET_START à QUIET_END (heure de l’appareil) décalées à QUIET_END.

const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const TechCatalog = preload("res://scripts/tech_catalog.gd")
const Store = preload("res://scripts/world_store.gd")
const Progress = preload("res://scripts/hero_progress.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const StoryQuests = preload("res://scripts/story_quests.gd")
const Format = preload("res://scripts/ui_format.gd")
const Commerce = preload("res://scripts/commerce.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const WarMap = preload("res://scripts/war_map.gd")
const Territory = preload("res://scripts/territory.gd")
## Carte de la partie solo dans world.strategy_data (territory.gd, KEY).
const MAP_KEY := preload("res://scripts/territory_map.gd").SOLO_KEY
## Rappel d’une fièvre sans herbes envoyées, avant sa fin.
const FEVER_REMINDER := 3 * 3600

const FILE := "notifications.json"
const OPEN_FILE := "notification-action.json"
const SETTINGS_FILE := "notifications.cfg"
const FORMAT := 1
const ID_PREFIX := "pandagart."
const MAX_NOTIFICATIONS := 6
const GROUP_WINDOW := 5 * 60
const QUIET_START := 22
const QUIET_END := 8
## Le premier chantier plus long que ce seuil (secondes réelles) fait demander l’autorisation au retour.
const PERMISSION_THRESHOLD := 10 * 60
## Une échéance plus proche n’est pas annoncée : le joueur la verra en jeu.
const MIN_DELAY := 60
## Une lettre reçue peut être annoncée si le joueur quitte l’application peu après.
const BOT_MESSAGE_DELAY := 10 * 60
## L’entrepôt plein n’est annoncé que dans cet horizon : au-delà, la production aura changé.
const STOCK_HORIZON := 12 * 3600
const STOCK_RESOURCES := ["bois", "herbes", "pierre", "cristaux", "ecus"]
const TEXT_LIMIT := 160

## Article et accord des bâtiments, pour « Le Camp de bûcherons est terminé ».
const BUILDING_WORDS := {
	"futaie": ["Le Camp de bûcherons", "m"], "serre": ["La Serre lunaire", "f"], "atelier": ["L’Atelier d’alchimie", "m"],
	"academie": ["L’Académie", "f"], "jardin": ["Le Jardin des simples", "m"], "observatoire": ["L’Étude des astres", "f"],
	"scierie": ["La Scierie du Val", "f"], "carriere": ["La Carrière de pierre-lune", "f"],
	"marche": ["Le Marché des Halles", "m"], "mur": ["Le Mur d’enceinte", "m"], "infirmerie": ["L’Infirmerie", "f"],
	"caserne": ["La Caserne", "f"], "ecurie": ["L’Écurie", "f"], "bibliotheque": ["La Bibliothèque des arcanes", "f"],
	"grenier": ["Le Grenier enchanté", "m"],
}
const STOCK_WORDS := {"bois": "Le bois", "herbes": "Les herbes", "pierre": "La pierre", "cristaux": "Les cristaux",
	"ecus": "Les écus"}
const GROUP_TITLES := {
	"chantier": "%d chantiers sont terminés", "formation": "%d formations sont terminées",
	"caravane": "%d caravanes sont arrivées", "entrepot": "%d entrepôts sont pleins",
	"interception": "%d caravanes interceptées",
	"guerre": "%d guerres commencent",
}


## Échéances de la partie, en dates murales absolues (secondes Unix).
## sim_now : temps de la partie au moment du calcul ; wall_now : heure de l’appareil ; speed : secondes de partie
## par seconde réelle. valley : {"seat": 1|2, "routes": [...], "cities": {...}, "atlas": carte} en vallée, vide en solo.
## horizon : au-delà, rien n’est annoncé (en solo, le rattrapage hors ligne est plafonné à 24 h).
static func deadlines(world: World, sim_now: int, wall_now: int, speed := 1, valley := {},
		horizon := Store.MAX_OFFLINE_SECONDS) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if world == null:
		return events
	var scale := maxi(1, speed)
	var at := func(due: int) -> int:
		return wall_now + ceili(float(due - sim_now) / scale)
	for construction: Dictionary in world.construction_jobs().values():
		events.append(_construction(world, construction, at.call(int(construction["end"]))))
	var formation: Dictionary = world.jobs.get("formation", {})
	if not formation.is_empty():
		events.append(_event("formation", "formation.mage." + str(int(formation["end"])), at.call(int(formation["end"])),
			"Un mage a fini sa formation", "Il est prêt à partir en expédition."))
	var expedition: Dictionary = world.jobs.get("expédition", {})
	if not expedition.is_empty():
		var place: String = World.EXPEDITIONS.get(expedition["id"], {}).get("name", "l’expédition")
		events.append(_event("expedition", "expedition." + str(expedition["id"]), at.call(int(expedition["end"])),
			"Vos mages sont de retour", "%s : venez découvrir ce qu’ils rapportent." % place))
	var research := world.research_in_progress()
	if not research.is_empty() and TechCatalog.TECHNOLOGIES.has(research.get("id")):
		var study: String = TechCatalog.TECHNOLOGIES[research["id"]]["name"]
		events.append(_event("recherche", "recherche." + str(research["id"]), at.call(int(research["end"])),
			"Recherche terminée", "« %s » est acquise. Choisissez la prochaine étude." % study))
	for entry: Dictionary in Diplomacy.letters(world):
		var written := int(entry["at"])
		if written > sim_now:
			continue
		var date := int(at.call(written)) + BOT_MESSAGE_DELAY
		var target: Dictionary = entry["diplomacy"]
		var id := "lettre.%s.%s.%d" % [target.get("nation", ""), entry["bot_message"], written]
		events.append(_event("lettre", id, date, entry["title"], entry["detail"], target))
	var data: Dictionary = world.strategy_data
	for job: Variant in data.get("training", []):
		if job is Dictionary:
			var training := _training(job, at.call(int(job.get("due_at", 0))))
			if not training.is_empty():
				events.append(training)
	events.append_array(_study_ranks(world, at))
	events.append_array(_fever(world, at))
	events.append_array(_quests(world, at))
	# Les routes commerciales tournent en boucle (commerce.gd) : leurs retours ne sont pas annoncés, seule
	# une caravane qui sera prise l’est.
	var atlas: Variant = valley.get("atlas") if not valley.is_empty() else world.strategy_data.get(MAP_KEY)
	if atlas is Dictionary and atlas.get("seats") is Dictionary:
		events.append_array(_interceptions(world, atlas, str(valley.get("seat", 1)), at))
		events.append_array(_wars(atlas, str(valley.get("seat", 1)), at))
		var seat := str(valley.get("seat", 1))
		var blockades: Array = atlas["blockade_deadlines"] if atlas.has("blockade_deadlines") \
			else WarMap.blockade_deadlines(atlas, seat, sim_now)
		for row: Dictionary in blockades:
			events.append(_event("blocus", "blocus.%s.%d" % [row["id"], int(row["at"])], at.call(int(row["at"])),
				row["title"], WarMap.Map.title(row["cell"], WarMap.Map.profile_of(atlas)), {"cell": row["cell"]}))
		for row: Dictionary in Territory.attrition_view(atlas, seat, sim_now):
			if not row["notified"] and not row["active"]:
				var due := int(row["start"])
				events.append(_event("attrition", "attrition.%s.%d" % [String(row["id"]).replace("/", "."), due],
					at.call(due), WarMap.Attrition.NOTICE, "Des soldats rentreront à la cité."))
		for tribute: Dictionary in Diplomacy.tributes_of(atlas, seat):
			var payer: String = tribute["payer"]
			if tribute["receivers"].is_empty():
				continue
			var to: String = tribute["receivers"][0] if payer == seat else payer
			var due := int(tribute["next_at"])
			events.append(_event("tribut", "tribut.%s.%s.%d" % [payer, tribute.get("war", ""), due], at.call(due),
				"Versement du tribut", "Le prochain versement concerne %s." % Diplomacy.name_of(atlas, to), {"nation": to}))
	if not valley.is_empty():
		events.append_array(_valley_caravans(valley, at))
	var stock := _stock_full(world, at.call(world.now), scale)
	if not stock.is_empty():
		events.append(stock)
	var pay_rate := world.daily_pay() / 24.0 - float(world.production_rates(true)["ecus"])
	var hours_to_pay := (world.payroll_due - world.now) / 3600.0
	if world.soldiers() > 0 and pay_rate > 0.0 and hours_to_pay > 0.0 \
			and world.resources["ecus"] < pay_rate * hours_to_pay:
		events.append(_event("solde", "solde." + str(world.payroll_due), at.call(world.payroll_due),
			"Solde impayée : désertions possibles", "Si vos écus restent à zéro, des soldats quitteront l’armée."))
	var upcoming: Array[Dictionary] = []
	for event in events:
		var delay := int(event["date"]) - wall_now
		if delay >= MIN_DELAY and delay <= horizon:
			upcoming.append(event)
	upcoming.sort_custom(_earlier)
	return upcoming


## Règles de confort : heures calmes décalées à 8 h, regroupement à moins de 5 min, puis plafond.
## utc_bias_minutes : décalage de l’heure de l’appareil (Time.get_time_zone_from_system()["bias"]).
static func arrange(events: Array[Dictionary], utc_bias_minutes: int) -> Array[Dictionary]:
	var shifted: Array[Dictionary] = []
	for event in events:
		var moved := event.duplicate()
		moved["date"] = quiet_shift(int(event["date"]), utc_bias_minutes)
		shifted.append(moved)
	shifted.sort_custom(_earlier)
	var groups: Array[Dictionary] = []
	var current: Array[Dictionary] = []
	for event in shifted:
		if not current.is_empty() and (int(event["date"]) - int(current[0]["date"]) >= GROUP_WINDOW
				or event.get("diplomacy", {}) != current[0].get("diplomacy", {})
				or event["kind"] == "lettre" or current[0]["kind"] == "lettre"):
			groups.append(_merge(current))
			current = []
		current.append(event)
	if not current.is_empty():
		groups.append(_merge(current))
	return groups.slice(0, MAX_NOTIFICATIONS)


## Une date dans les heures calmes (22 h – 8 h, heure locale) est repoussée au prochain 8 h.
static func quiet_shift(date: int, utc_bias_minutes: int) -> int:
	var local := date + utc_bias_minutes * 60
	var day := local - posmod(local, 86_400)
	var hour := posmod(local, 86_400) / 3600.0
	if hour >= QUIET_START:
		return day + 86_400 + QUIET_END * 3600 - utc_bias_minutes * 60
	if hour < QUIET_END:
		return day + QUIET_END * 3600 - utc_bias_minutes * 60
	return date


## Document lu par le plugin natif. enabled faux : liste vide (le natif retire alors tout).
static func document(events: Array[Dictionary], enabled: bool, ask_permission: bool, wall_now: int) -> Dictionary:
	var items: Array = []
	if enabled:
		for event in events:
			var item := {"id": ID_PREFIX + String(event["id"]), "date": int(event["date"]),
				"titre": String(event["titre"]), "texte": String(event["texte"])}
			if event.has("diplomacy"):
				item["diplomacy"] = event["diplomacy"]
			items.append(item)
	return {"format": FORMAT, "ecrit_a": wall_now, "actives": enabled,
		"demander_autorisation": enabled and ask_permission, "notifications": items}


## Écrit le document seulement s’il a changé. Renvoie vrai si le fichier est à jour.
static func write(path: String, doc: Dictionary) -> bool:
	var text := JSON.stringify(doc, "\t", false)
	if FileAccess.file_exists(path) and same(read(path), doc):
		return true
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	file.close()
	# Remplacement atomique : le natif ne lit jamais un fichier à moitié écrit.
	return DirAccess.rename_absolute(temporary, path) == OK


## Même contenu, à quelques secondes près : l’horloge de la partie et celle de l’appareil avancent par
## secondes entières, une échéance peut donc glisser d’une seconde d’un calcul à l’autre.
static func same(previous: Dictionary, next: Dictionary) -> bool:
	for key in ["format", "actives", "demander_autorisation"]:
		if previous.get(key) != next.get(key):
			return false
	var before: Variant = previous.get("notifications")
	var after: Array = next.get("notifications", [])
	if not before is Array or before.size() != after.size():
		return false
	for index in after.size():
		var old: Variant = before[index]
		var new: Dictionary = after[index]
		if not old is Dictionary or absi(int(old.get("date", 0)) - int(new["date"])) > 5:
			return false
		for key in ["id", "titre", "texte", "diplomacy"]:
			if old.get(key) != new.get(key):
				return false
	return true


static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	return json.data if json.data is Dictionary else {}


## Une construction en cours assez longue pour mériter une notification (secondes réelles).
static func long_construction(world: World, speed := 1) -> bool:
	if world == null:
		return false
	return world.construction_jobs().values().any(func(job: Dictionary) -> bool:
		return float(int(job["end"]) - int(job["start"])) / maxi(1, speed) > PERMISSION_THRESHOLD)


## Réglages persistants : interrupteur et demande d’autorisation déjà posée.
class Settings:
	var path: String
	var enabled := true
	var ask_permission := false

	func _init(folder: String) -> void:
		path = folder.path_join(SETTINGS_FILE)
		var config := ConfigFile.new()
		if config.load(path) == OK:
			var saved: Variant = config.get_value("notifications", "actives", true)
			enabled = not saved is bool or saved
			var asked: Variant = config.get_value("notifications", "demander_autorisation", false)
			ask_permission = asked is bool and asked

	func save() -> bool:
		var config := ConfigFile.new()
		config.set_value("notifications", "actives", enabled)
		config.set_value("notifications", "demander_autorisation", ask_permission)
		return config.save(path) == OK


static func _construction(world: World, job: Dictionary, date: int) -> Dictionary:
	var id := String(job["id"])
	var site := world.construction_site(id)
	var building := id.get_slice("/", 1) if "/" in id else id
	var words: Array = BUILDING_WORDS.get(building, [world.construction_name(id), "m"])
	var level := world.building_level(site) if not site.is_empty() else 0
	var feminine: bool = words[1] == "f"
	var title := "%s est %s" % [words[0], "terminée" if feminine else "terminé"]
	var text := "Le chantier est achevé. Lancez le suivant depuis la cité."
	if level > 0:
		title = "%s passe au niveau %d" % [words[0], level + 1]
		text = "L’amélioration est achevée. Lancez le prochain chantier depuis la cité."
	return _event("chantier", "chantier.%s.%d" % [id.replace("/", "."), level + 1], date, title, text)


static func _training(job: Dictionary, date: int) -> Dictionary:
	var id := String(job.get("id", ""))
	match job.get("kind", ""):
		"hero":
			if not Strategy.HEROES.has(id):
				return {}
			var first_name := String(Strategy.HEROES[id]["name"]).get_slice(" ", 0)
			return _event("formation", "formation.heros." + id, date, "%s a fini sa formation" % first_name,
				"Rendez-vous à l’Académie pour l’envoyer en expédition.")
		"unit":
			if not Strategy.UNITS.has(id):
				return {}
			var quantity := maxi(1, int(job.get("quantity", 1)))
			var unit: String = Strategy.UNITS[id]["name"]
			return _event("formation", "formation.troupe.%s.%d" % [id, int(job["due_at"])], date,
				"Une troupe est prête", "%d × %s %s votre armée." % [quantity, unit,
					"rejoignent" if quantity > 1 else "rejoint"])
	return {}


## Caravanes envoyées par ce joueur seulement (jamais celles de l’autre cité de la vallée).
static func _valley_caravans(valley: Dictionary, at: Callable) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var seat := int(valley.get("seat", 0))
	if seat not in [1, 2]:
		return events
	var cities: Dictionary = valley.get("cities", {})
	for route: Variant in valley.get("routes", []):
		if not route is Dictionary or int(route.get("from_seat", 0)) != seat or route.get("returning", false):
			continue
		var destination := String(route.get("destination", ""))
		var city := String(cities.get(destination, {}).get("name", ""))
		var text := "Votre caravane a atteint %s." % city if not city.is_empty() else "Votre caravane est arrivée."
		events.append(_event("caravane", "caravane.vallee." + str(route.get("request_id", destination)),
			at.call(int(route.get("due_at", 0))), "Caravane arrivée", text))
	return events


## Routes commerciales du siège : la caravane en route dont le retour sera intercepté (pillards ou guerre,
## escorte battue). Le tirage et le combat sont déterministes ; l’annonce suit l’état actuel.
static func _interceptions(world: World, atlas: Dictionary, seat: String, at: Callable) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if not atlas.get(Commerce.KEY) is Dictionary:
		return events
	for id: String in Commerce.routes_of(atlas, seat):
		var next := Commerce.forecast(atlas, id, world)
		if not next.get("lost", false):
			continue
		events.append(_event("interception", "commerce.%s.%d" % [id, int(next["at"])], at.call(int(next["at"])),
			"Caravane interceptée", "%s ont pris la caravane de %s. La route reprend dans %s." % [next["enemy"],
				next["market"], Format.duration(Commerce.HALT_SECONDS)]))
	return events


## Guerres du siège dont le préavis court encore (diplomacy.gd) : la fin du préavis, quand les attaques
## deviennent possibles, de son côté comme de celui de l’ennemi.
static func _wars(atlas: Dictionary, seat: String, at: Callable) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for row: Dictionary in Diplomacy.wars_of(atlas, seat):
		for foe: String in Diplomacy.side_of(row["war"], Diplomacy.other_side(row["side"])):
			var members: Dictionary = row["war"]["members"]
			var due := maxi(int(members[seat]["effective_at"]), int(members[foe]["effective_at"]))
			events.append(_event("guerre", "guerre.%s.%s.%d" % [row["id"], foe, due], at.call(due),
				"La guerre commence", "Le préavis contre %s est écoulé : les attaques sont possibles." % Diplomacy.name_of(atlas, foe),
				{"nation": foe}))
	return events


## Premier entrepôt plein, si la production actuelle le rend prévisible.
static func _stock_full(world: World, wall_at_world: int, speed: int) -> Dictionary:
	var rates := world.production_rates(true)
	rates["ecus"] -= world.daily_pay() / 24.0
	var best := {}
	for id: String in STOCK_RESOURCES:
		var rate := float(rates.get(id, 0.0))
		var stock := float(world.resources.get(id, 0.0))
		var capacity := float(world.storage_capacity(id))
		if rate <= 0.0 or stock >= capacity:
			continue
		var seconds := ceili((capacity - stock) * World.SECONDS_PER_HOUR / rate / speed)
		if seconds <= STOCK_HORIZON and (best.is_empty() or seconds < int(best["seconds"])):
			best = {"id": id, "seconds": seconds}
	if best.is_empty():
		return {}
	var resource: String = best["id"]
	var words: String = STOCK_WORDS[resource]
	var article := words.get_slice(" ", 0).to_lower()
	return _event("entrepot", "entrepot." + resource, wall_at_world + int(best["seconds"]), "Entrepôt plein",
		"%s %s la limite de vos réserves : dépensez-%s avant de perdre la production." % [words,
			"atteignent" if article == "les" else "atteint", article])


## Héros à l’étude : l’échéance de son prochain rang (l’étude avance à rythme fixe, la date est sûre).
static func _study_ranks(world: World, at: Callable) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for id: String in Strategy.studying(world):
		var info := Strategy.hero_progress(world, id)
		if not info.has("rank_at") or int(info["next_rank"]) <= int(info["rank"]):
			continue
		var first_name := String(Strategy.HEROES[id]["name"]).get_slice(" ", 0)
		var roman := Progress.rank_name(int(info["next_rank"]))
		events.append(_event("etude", "etude.%s.rang%d" % [id, int(info["next_rank"])], at.call(int(info["rank_at"])),
			"%s atteint le rang %s" % [first_name, roman],
			"Son étude à l’Académie porte ses fruits : passive et active renforcées."))
	return events


static func _event(kind: String, id: String, date: int, title: String, text: String, target := {}) -> Dictionary:
	var event := {"kind": kind, "id": id, "date": date, "titre": title, "texte": text}
	if not target.is_empty():
		event["diplomacy"] = target
	return event


static func _merge(events: Array[Dictionary]) -> Dictionary:
	if events.size() == 1:
		return events[0]
	var kind: String = events[0]["kind"]
	var titles := PackedStringArray()
	var latest := 0
	for event in events:
		if event["kind"] != kind:
			kind = ""
		titles.append(String(event["titre"]))
		latest = maxi(latest, int(event["date"]))
	var title: String = GROUP_TITLES.get(kind, "%d travaux sont terminés") % events.size()
	var text := " · ".join(titles)
	if text.length() > TEXT_LIMIT:
		text = text.left(TEXT_LIMIT - 1) + "…"
	# Le groupe sonne quand tout est prêt : à la date la plus tardive.
	return _event(kind, "groupe." + String(events[0]["id"]), latest, title, text, events[0].get("diplomacy", {}))


static func _earlier(a: Dictionary, b: Dictionary) -> bool:
	return [int(a["date"]), String(a["id"])] < [int(b["date"]), String(b["id"])]


## Fièvre d’un bourg (hero_events.gd) : l’alerte à son début, puis un rappel avant sa fin tant que les
## herbes ne sont pas parties.
static func _fever(world: World, at: Callable) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var coming := HeroEvents.scheduled_fever(world)
	if not coming.is_empty():
		events.append(_event("fievre", "fievre.%d" % int(coming["at"]), at.call(int(coming["at"])),
			"Une fièvre frappe un de vos bourgs",
			"Envoyez %d herbes depuis la capitale avant %s : une guérisseuse pourrait répondre à l’appel." % [
				HeroEvents.FEVER_HERBS, Format.duration(HeroEvents.FEVER_SECONDS)]))
	var fever := HeroEvents.fever_view(world)
	if fever.get("status") == "active" and not fever.has("remedy"):
		var reminder := int(fever["deadline"]) - FEVER_REMINDER
		events.append(_event("fievre", "fievre.%d.rappel" % int(fever["at"]), at.call(reminder),
			"La fièvre gagne " + HeroEvents.the_place(fever["name"]),
			"Plus que %s pour y envoyer %d herbes depuis la capitale." % [Format.duration(FEVER_REMINDER), HeroEvents.FEVER_HERBS]))
	return events


## Quêtes scénarisées (story_quests.gd) : la quête qui commencera à la fin du chantier de l’Académie
## (« Trois élèves manquent à l’appel du soir. »), puis la fin de chaque action longue (enquête, fouille).
static func _quests(world: World, at: Callable) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for coming: Dictionary in StoryQuests.upcoming(world):
		var quest := StoryQuests.spec(coming["quest"])
		var first := StoryQuests.step_spec(coming["quest"], quest["first"])
		events.append(_event("quete", "quete.%s.debut" % coming["quest"], at.call(int(coming["at"])),
			String(first.get("notice", quest["title"])), "%s · %s" % [quest["title"], first.get("todo", "")]))
	for row: Dictionary in StoryQuests.journal(world):
		if not row.has("job"):
			continue
		var step := StoryQuests.step_spec(row["id"], row["step"])
		var act: Dictionary = step["action"]
		var next := StoryQuests.step_spec(row["id"], step.get("next", ""))
		events.append(_event("quete", "quete.%s.%s" % [row["id"], row["step"]], at.call(int(row["job"]["due_at"])),
			String(act.get("done", row["title"])), String(act.get("notice", next.get("text", "")))))
	return events
