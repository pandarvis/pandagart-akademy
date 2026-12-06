extends RefCounted
## Quêtes de la Chronique (revue de Kévin du 2026-12-06) : « les Chroniques sont les quêtes du serveur et
## les quêtes des héros ». Le journal des événements n’est plus affiché ; ce script rassemble, sans rien
## changer aux règles, ce que la Chronique présente comme des quêtes :
## - quêtes des héros : quêtes scénarisées (story_quests.gd, Agathe) et héros d’un exploit (hero_events.gd :
##   Izel, Bastien, Ysée, Constance), puis les héros déjà obtenus par ces voies ;
## - quêtes du serveur : objectifs du jour, quête de l’Académie et chemin vers le titre de Grand Maître
##   (academy_goals.gd), groupés ; le groupe « vallee » accueillera les quêtes-événements communes de la
##   vallée (valley_events) quand Kévin les aura imaginées.
##
## Ligne de quête : {id, kind, title, goal, hero?, step?, value?, target?, meter?, reward?, state?, ready?,
## due_at?, running?, reveal?, route, target_id?}. route dit où mène le toucher : « academie » (fiche de
## l’Académie), « hero » (fiche du héros target_id), « bourg » (fiche du bourg target_id), « daily »
## (objectifs du jour, objectif target_id), « progress » (chemin vers le titre).

const Goals = preload("res://scripts/academy_goals.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const StoryQuests = preload("res://scripts/story_quests.gd")
const Catalog = preload("res://scripts/army_catalog.gd")

const GRAND_TITLE := "Grand Maître de l’Académie"


# --- Quêtes des héros ---------------------------------------------------------------------------------

## Quêtes des héros en cours ou à venir : quêtes scénarisées d’abord, puis héros d’un exploit.
static func hero_quests(world) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id: String in StoryQuests.QUESTS:
		var spec: Dictionary = StoryQuests.QUESTS[id]
		var hero := str(spec.get("hero", ""))
		var quest := StoryQuests.state(id, world)
		if quest.get("status") == "active":
			var row := _story_row(world, id)
			if not row.is_empty():
				result.append(row)
		elif quest.is_empty() and not hero.is_empty() and not StoryQuests._hero_taken(world, hero):
			# Quête pas encore déclenchée : son indice dit comment la faire venir.
			result.append({"id": "quete_" + id, "kind": "story", "quest": id, "hero": hero,
				"title": str(spec["title"]), "goal": _sentence(str(spec["short"])), "reveal": false,
				"route": "hero", "target_id": hero})
	for deed: Dictionary in HeroEvents.rows(world):
		var hero: String = deed["hero"]
		var row := {"id": "exploit_" + hero, "kind": "event", "hero": hero, "title": str(deed["name"]),
			"goal": _sentence(str(deed["hint"])), "reveal": false, "route": "hero", "target_id": hero}
		if deed.has("target"):
			# « Caravanes sans perte : 6 / 10 » sert de légende à la jauge.
			row["value"] = int(deed["value"])
			row["target"] = int(deed["target"])
			row["meter"] = str(deed["text"])
		elif deed.has("text"):
			row["state"] = str(deed["text"])
		var fever := HeroEvents.fever_view(world)
		if hero == "izel" and not fever.is_empty() and fever.get("status") == "active":
			# La fièvre se soigne depuis la fiche du bourg : le toucher y mène.
			row["route"] = "bourg"
			row["target_id"] = str(fever.get("city", ""))
		result.append(row)
	return result


static func _story_row(world, id: String) -> Dictionary:
	for line: Dictionary in StoryQuests.journal(world):
		if line["id"] != id:
			continue
		var row := {"id": "quete_" + id, "kind": "story", "quest": id, "hero": str(line["hero"]),
			"title": str(line["title"]), "step": str(line["step_title"]), "goal": str(line["todo"]),
			"reveal": bool(line["reveal"]), "route": "academie"}
		if line.has("job"):
			row["due_at"] = int(line["job"]["due_at"])
			row["started_at"] = int(line["job"]["started_at"])
			row["running"] = str(line["running"])
		return row
	return {}


## Héros déjà obtenus par un exploit ou une quête, du plus récent au plus ancien.
static func obtained_heroes(world) -> Array[Dictionary]:
	var registry := HeroEvents.joined(world)
	var heroes: Array = []
	for hero: String in registry:
		if registry[hero] is Dictionary and Catalog.HEROES.has(hero) \
				and (HeroEvents.EVENTS.has(hero) or StoryQuests.is_quest_hero(hero)):
			heroes.append(hero)
	heroes.sort_custom(func(a: String, b: String) -> bool:
		return [-int(registry[a].get("at", 0)), a] < [-int(registry[b].get("at", 0)), b])
	var result: Array[Dictionary] = []
	for hero: String in heroes:
		var source := str(registry[hero].get("source", ""))
		var quest := StoryQuests.quest_for_hero(hero)
		var how := "Quête « %s » terminée" % StoryQuests.QUESTS[quest]["title"] if source == StoryQuests.SOURCE \
			and not quest.is_empty() else "Exploit accompli"
		result.append({"id": "obtenu_" + hero, "kind": "obtained", "hero": hero,
			"title": str(Catalog.HEROES[hero]["name"]), "goal": how + " · a rejoint l’Académie", "reveal": true,
			"route": "hero", "target_id": hero})
	return result


# --- Quêtes du serveur --------------------------------------------------------------------------------

## Groupes de quêtes du serveur : [{id, title, rows}], dans l’ordre d’affichage ; un groupe vide est omis.
static func server_quests(world, atlas: Dictionary, seat: String) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	for group: Dictionary in [
			{"id": "vallee", "title": "Événements de la vallée", "rows": valley_events(world, atlas, seat)},
			{"id": "objectifs", "title": "Objectifs du jour · nouveaux à minuit", "rows": daily_quests(world)},
			{"id": "academie", "title": "Quête de l’Académie", "rows": academy_quest(world)},
			{"id": "titre", "title": "Titre du conseil", "rows": [title_quest(world, atlas, seat)]}]:
		if not group["rows"].is_empty():
			groups.append(group)
	return groups


## Quêtes-événements communes de la vallée (pillards qui montent en puissance…) : rien pour l’instant.
## Kévin les imaginera plus tard ; chaque ligne suivra le format commun (title, goal, value/target,
## reward, route) et s’affichera en tête des quêtes du serveur sans autre changement de l’écran.
static func valley_events(_world, _atlas: Dictionary, _seat: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	return result


## Objectifs du jour (et récompenses des jours passés encore à réclamer).
static func daily_quests(world) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for objective: Dictionary in Goals.daily_rows(world):
		var id: String = objective["id"]
		var state := "Réclamé" if objective["claimed"] else ("Récompense à réclamer" if objective["ready"] else "À faire")
		result.append({"id": "objectif_" + id.replace("/", "_"), "kind": "daily", "title": str(objective["label"]),
			"goal": "", "value": int(objective["progress"]),
			"target": int(objective["target"]), "reward": _reward(world, objective), "state": state,
			"ready": bool(objective["ready"]), "claimed": bool(objective["claimed"]), "route": "daily", "target_id": id})
	return result


## Chapitre en cours de la quête de l’Académie (registre des lanternes), s’il en reste un.
static func academy_quest(world) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var chapter := Goals.quest(world)
	if chapter.is_empty():
		return result
	var goal := str(chapter["story"])
	var state := "Prête : %s" % chapter["action"]
	if not chapter["unlocked"]:
		state = "Académie niveau %s requis." % chapter["level"]
	elif not chapter["ready"]:
		state = str(chapter.get("hint", ""))
	result.append({"id": "academie_" + str(chapter["id"]), "kind": "academy", "title": str(chapter["name"]),
		"goal": goal, "state": state, "reward": _reward(world, chapter), "ready": bool(chapter["ready"]),
		"route": "daily", "target_id": "quest"})
	return result


## Chemin vers le titre de Grand Maître : conditions remplies sur quatre, titre actuel.
static func title_quest(world, atlas: Dictionary, seat: String) -> Dictionary:
	var progress := Goals.progression(world, atlas, seat)
	var met := 0
	for condition: Dictionary in progress["rows"]:
		if int(condition["value"]) >= int(condition["target"]):
			met += 1
	var saved := Goals.state(world)
	var ceremony: bool = saved.get("attained", false) and not saved.get("celebrated", false)
	var state := "Titre actuel · " + str(Goals.TITLES[progress["rank"]])
	if ceremony:
		state = "Cérémonie du conseil prête"
	return {"id": "titre_grand_maitre", "kind": "title", "title": GRAND_TITLE,
		"goal": "Académie au niveau maximal, toutes les recherches, %d bourgs et un artefact légendaire." % Goals.BOURGS_REQUIRED,
		"value": met, "target": progress["rows"].size(), "reward": "Insignes de Grand Maître", "state": state,
		"ready": ceremony, "route": "progress"}


static func _reward(world, spec: Dictionary) -> String:
	return "+%d %s" % [spec["amount"], world.resource_name(spec["good"]).to_lower()]


static func _sentence(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)
