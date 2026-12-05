extends RefCounted
## Quêtes scénarisées : certains héros se méritent par une histoire en plusieurs étapes, plus dure qu’un
## exploit, qui se termine par un choix moral (décision de Kévin du 2026-12-05). Ce script est le moteur,
## piloté par les données de QUESTS ; la quête pilote est « Le cachot oublié » (Agathe Cléclose).
##
## Une quête = des étapes (steps), dans l’ordre de « next » :
## - étape d’action : texte de récit, consigne (todo) et action du joueur (bouton « label » dans la fiche
##   de l’Académie et l’écran de récit), avec un coût et une durée éventuels. Une durée nulle passe tout de
##   suite à l’étape suivante ; sinon l’étape suivante arrive à l’échéance, même hors ligne ;
## - étape de choix : deux options (choices), chacune avec sa fin (ending) et ses conséquences (effects).
## Le déclenchement (trigger) est un niveau de bâtiment ; une quête liée à un héros (hero) ne se déclenche
## pas s’il est déjà dans la troupe ou en formation (ancienne sauvegarde).
##
## Conséquences (effects) :
## - production : +percent % sur toutes les productions de la cité sauf les vivres, pendant seconds ;
## - growth : délai d’arrivée d’un habitant divisé par (1 + percent %), pendant seconds (−10 % : un
##   habitant toutes les 66 min 40 s au lieu de 60 min) ;
## - population : amount habitants arrivent tout de suite, dans la limite des logements libres ;
## - hero_join : le héros rejoint l’Académie (HeroEvents.grant, scène d’arrivée) ;
## - hero_lost : le héros quitte l’Académie et ne la rejoindra jamais dans cette partie.
##
## État d’une cité, dans strategy_data[KEY] (solo et vallée : chaque siège a sa cité, donc ses quêtes) :
## - quests : {quête: {status, step, started_at, step_at, job?, read, outcome?, ended_at?}}, status
##   « active » ou « done » ; job {started_at, due_at} action en cours ; read : étape (ou « fin ») dont le
##   récit a été lu ;
## - effects : [{kind, percent, from, until, quest}] effets temporaires, retirés après leur fin ;
## - lost : {héros: seconde} héros perdus pour la partie.
## Ce script ne dépend ni de world.gd ni de strategy.gd, qui le lisent.

const HeroEvents = preload("res://scripts/hero_events.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Format = preload("res://scripts/ui_format.gd")
const Effects = preload("res://scripts/quest_effects.gd")

const KEY := Effects.KEY
const SOURCE := "quest"
## Commande de cité (city_actions.gd) : ["story_quest", quête, action], action « act », « read » ou
## l’identifiant d’une option de choix.
const COMMAND := "story_quest"
const ACT := "act"
const READ := "read"
## Marqueur de lecture du récit de fin.
const ENDING := "fin"
const KINDS := ["production", "growth", "population", "hero_join", "hero_lost"]
const UNBOOSTED := Effects.UNBOOSTED

const QUESTS := {
	"cachot": {
		"title": "Le cachot oublié",
		"hero": "agathe",
		## Indice de la galerie, après « Rejoint l’Académie : ».
		"short": "une affaire troublante à l’Académie (niveau III)",
		"hint": "une affaire troublante à l’Académie (niveau III). Une quête en plusieurs étapes, qui se termine par un choix.",
		"trigger": {"building": "academie", "level": 3},
		"first": "appel",
		"steps": {
			"appel": {
				"title": "L’appel du soir",
				## Notification de déclenchement (notifications.gd).
				"notice": "Trois élèves manquent à l’appel du soir.",
				"text": "Trois élèves manquent à l’appel du soir. Leurs lits n’ont pas été défaits, et personne ne les a vus quitter l’Académie.",
				"todo": "Ouvrez l’enquête depuis la fiche de l’Académie.",
				"action": {"label": "Ouvrir l’enquête", "cost": {}, "seconds": 30 * 60,
					"running": "Enquête en cours", "started": "L’enquête commence.",
					"done": "L’enquête est close", "notice": "Des traces mènent à la loge de la concierge."},
				"next": "indice",
			},
			"indice": {
				"title": "Des traces dans la cour",
				"text": "Des traces mènent à la loge de la concierge. Derrière, un escalier descend dans le noir.",
				"todo": "Fouillez la loge, lanternes allumées.",
				"action": {"label": "Fouiller la loge", "cost": {"herbes": 40}, "seconds": 3600,
					"cost_note": "Herbes pour les lanternes", "running": "Fouille de la loge",
					"started": "Les lanternes descendent dans la loge.", "done": "La fouille de la loge est finie",
					"notice": "Une sonnette murée, un cachot… et trois élèves retrouvés."},
				"next": "decouverte",
			},
			"decouverte": {
				"title": "La sonnette murée",
				"text": "Au bas de l’escalier, une sonnette murée, puis un cachot : les trois élèves y sont, transis mais sains et saufs. Agathe Cléclose, la concierge, descend derrière vous, son trousseau contre la poitrine.",
				"quote": "On vous entendait jusque dans la cour. Ici, vous pourrez crier.",
				"reveal": true,
				"todo": "Décidez du sort d’Agathe.",
				"action": {"label": "Décider de son sort", "cost": {}, "seconds": 0},
				"next": "choix",
			},
			"choix": {
				"title": "Le sort d’Agathe",
				"text": "Les élèves attendent votre décision. Agathe ne dit rien : son index cherche une clef dans l’anneau du trousseau.",
				"reveal": true,
				"todo": "Dénoncez Agathe ou engagez-la.",
				"choices": [
					{"id": "denoncer", "label": "La dénoncer",
						"summary": "Agathe quitte l’Académie pour de bon. +2 habitants, production +10 % pendant 24 h.",
						"title": "Agathe dénoncée",
						"ending": "Le conseil chasse Agathe de l’Académie ; elle ne reviendra pas. Soulagés, les élèves en parlent à leurs familles : deux nouveaux habitants s’installent, et l’Académie travaille avec ardeur.",
						"effects": [{"kind": "hero_lost", "hero": "agathe"}, {"kind": "population", "amount": 2},
							{"kind": "production", "percent": 10, "seconds": 24 * 3600}]},
					{"id": "engager", "label": "L’engager",
						"summary": "Agathe rejoint l’Académie (héroïne niveau 1). Croissance de la population −10 % pendant 24 h.",
						"title": "Agathe engagée",
						"ending": "Agathe range son trousseau et prend la discipline de vos troupes. Les élèves l’évitent dans les couloirs ; les familles hésitent à s’installer.",
						"effects": [{"kind": "hero_join", "hero": "agathe"},
							{"kind": "growth", "percent": -10, "seconds": 24 * 3600}]},
				],
			},
		},
	},
}


# --- Données ------------------------------------------------------------------------------------------

static func has_quest(id: String) -> bool:
	return QUESTS.has(id)


static func spec(id: String) -> Dictionary:
	return QUESTS.get(id, {})


static func step_spec(id: String, step: String) -> Dictionary:
	return spec(id).get("steps", {}).get(step, {})


## Quête qui fait venir ce héros, sinon vide.
static func quest_for_hero(hero: String) -> String:
	for id: String in QUESTS:
		if QUESTS[id].get("hero", "") == hero:
			return id
	return ""


static func is_quest_hero(hero: String) -> bool:
	return not quest_for_hero(hero).is_empty()


static func choice_spec(id: String, choice: String) -> Dictionary:
	for option: Dictionary in _all_choices(id):
		if option["id"] == choice:
			return option
	return {}


static func _all_choices(id: String) -> Array:
	var result: Array = []
	for step: String in spec(id).get("steps", {}):
		result.append_array(spec(id)["steps"][step].get("choices", []))
	return result


# --- État ---------------------------------------------------------------------------------------------

static func _root(world) -> Dictionary:
	if world == null:
		return {}
	var saved: Variant = world.strategy_data.get(KEY)
	return saved if saved is Dictionary else {}


## État écrit : crée les registres manquants (ancienne sauvegarde, valeurs abîmées).
static func _writable(world) -> Dictionary:
	var saved := _root(world)
	if saved.is_empty():
		world.strategy_data[KEY] = saved
	if not saved.get("quests") is Dictionary:
		saved["quests"] = {}
	if not saved.get("effects") is Array:
		saved["effects"] = []
	if not saved.get("lost") is Dictionary:
		saved["lost"] = {}
	return saved


## État d’une quête dans cette cité, vide si elle n’a pas commencé (ou si l’état est abîmé).
static func state(id: String, world) -> Dictionary:
	var quests: Variant = _root(world).get("quests")
	if not quests is Dictionary:
		return {}
	var quest: Variant = quests.get(id)
	if not quest is Dictionary or quest.get("status") not in ["active", "done"] \
			or step_spec(id, str(quest.get("step", ""))).is_empty():
		return {}
	return quest


static func is_active(world, id: String) -> bool:
	return state(id, world).get("status") == "active"


static func is_done(world, id: String) -> bool:
	return state(id, world).get("status") == "done"


static func job(world, id: String) -> Dictionary:
	var running: Variant = state(id, world).get("job")
	return running if running is Dictionary and _number(running.get("started_at")) \
		and _number(running.get("due_at")) else {}


static func outcome(world, id: String) -> String:
	return str(state(id, world).get("outcome", ""))


static func lost(world) -> Dictionary:
	var saved: Variant = _root(world).get("lost")
	return saved if saved is Dictionary else {}


## Héros perdu pour la partie (dénoncé au terme de sa quête).
static func is_lost(world, hero: String) -> bool:
	return lost(world).has(hero)


## Effets temporaires valides enregistrés (quest_effects.gd, que world.gd applique).
static func effects(world) -> Array[Dictionary]:
	return Effects.all(world)


## Effets en cours à cette seconde.
static func active_effects(world, at: int) -> Array[Dictionary]:
	return Effects.active(world, at)


# --- Déclenchement et échéances -----------------------------------------------------------------------

## La quête peut-elle commencer dans cette cité ? Condition de déclenchement atteinte, quête jamais
## commencée, héros ni présent, ni en formation, ni perdu.
static func can_trigger(world, id: String) -> bool:
	var quest := spec(id)
	if quest.is_empty() or not state(id, world).is_empty():
		return false
	var trigger: Dictionary = quest.get("trigger", {})
	if int(world.building_level(str(trigger.get("building", "academie")))) < int(trigger.get("level", 1)):
		return false
	var hero := str(quest.get("hero", ""))
	return hero.is_empty() or not _hero_taken(world, hero)


## Héros déjà là (formé, arrivé), en formation (ancienne sauvegarde) ou perdu.
static func _hero_taken(world, hero: String) -> bool:
	var roster: Variant = world.strategy_data.get("heroes")
	if roster is Dictionary and roster.get(hero) == true:
		return true
	if HeroEvents.has_joined(world, hero) or is_lost(world, hero):
		return true
	var queue: Variant = world.strategy_data.get("training")
	if queue is Array:
		for entry: Variant in queue:
			if entry is Dictionary and entry.get("kind") == "hero" and entry.get("id") == hero:
				return true
	return false


## Quêtes qui commenceraient à la fin du chantier en cours (pour la notification de déclenchement) :
## [{quest, at}] avec at la fin du chantier.
static func upcoming(world) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var construction: Variant = world.jobs.get("construction")
	if not construction is Dictionary or not _number(construction.get("end")):
		return result
	for id: String in QUESTS:
		var trigger: Dictionary = QUESTS[id].get("trigger", {})
		var building := str(trigger.get("building", "academie"))
		if construction.get("id") != building or not state(id, world).is_empty():
			continue
		if int(world.building_level(building)) + 1 != int(trigger.get("level", 1)):
			continue
		var hero := str(QUESTS[id].get("hero", ""))
		if hero.is_empty() or not _hero_taken(world, hero):
			result.append({"quest": id, "at": int(construction["end"])})
	return result


## Échéances jusqu’à world.now : déclenchement des quêtes, fin des actions en cours, effets expirés.
## Renvoie les entrées de Chronique.
static func advance(world) -> Array:
	var events: Array = []
	var now := int(world.now)
	for id: String in QUESTS:
		if can_trigger(world, id):
			events.append(_start(world, id, now))
		var quest := state(id, world)
		if quest.get("status") != "active":
			continue
		var running := job(world, id)
		if not running.is_empty() and now >= int(running["due_at"]):
			var due := int(running["due_at"])
			quest.erase("job")
			events.append(_enter(world, id, str(step_spec(id, quest["step"]).get("next", "")), due))
	_prune(world, now)
	return events


static func _start(world, id: String, at: int) -> Dictionary:
	var quest := {"status": "active", "step": "", "started_at": at, "step_at": at, "read": ""}
	_writable(world)["quests"][id] = quest
	var first := str(QUESTS[id]["first"])
	quest["step"] = first
	var step := step_spec(id, first)
	var entry: Dictionary = world.record("académie", "Quête · " + QUESTS[id]["title"],
		"%s %s" % [step["text"], step.get("todo", "")], at)
	entry["type"] = "quest"
	entry["quest"] = id
	return entry


## Passe à l’étape suivante à cette seconde et l’inscrit dans la Chronique.
static func _enter(world, id: String, next: String, at: int) -> Dictionary:
	var quest := state(id, world)
	var previous := step_spec(id, quest["step"])
	quest["step"] = next
	quest["step_at"] = at
	var step := step_spec(id, next)
	var done := str(previous.get("action", {}).get("done", ""))
	var title := "%s · %s" % [QUESTS[id]["title"], done if not done.is_empty() else str(step["title"])]
	var entry: Dictionary = world.record("académie", title, "%s %s" % [step["text"], step.get("todo", "")], at)
	entry["type"] = "quest"
	entry["quest"] = id
	return entry


## Retire les effets terminés (la sauvegarde reste courte). Un effet n’agit qu’avant until : le
## retirer ensuite ne change rien au calcul.
static func _prune(world, now: int) -> void:
	var saved: Variant = _root(world).get("effects")
	if not saved is Array:
		return
	for effect: Variant in saved.duplicate():
		if not effect is Dictionary or not _number(effect.get("until")) or now >= int(effect["until"]):
			saved.erase(effect)


# --- Ordres du joueur ---------------------------------------------------------------------------------

## Raison qui empêche l’action, vide si elle est possible.
static func blocker(world, id: String, action: String) -> String:
	var quest := state(id, world)
	if quest.is_empty():
		return "Cette quête n’a pas commencé." if has_quest(id) else "Quête inconnue."
	if action == READ:
		return ""
	if quest["status"] != "active":
		return "Cette quête est terminée."
	var step := step_spec(id, quest["step"])
	if action == ACT:
		if not step.has("action"):
			return "Faites votre choix."
		if not job(world, id).is_empty():
			return str(step["action"].get("running", "Action")) + "."
		var price: Dictionary = step["action"].get("cost", {})
		for resource: String in price:
			if float(world.resources.get(resource, 0.0)) + 0.000001 < float(price[resource]):
				return "Ressources insuffisantes."
		return ""
	for option: Dictionary in step.get("choices", []):
		if option["id"] == action:
			return ""
	return "Ce choix n’est pas possible maintenant."


## Ordre du joueur : action de l’étape (ACT), lecture du récit (READ) ou option d’un choix.
static func perform(world, id: String, action: String) -> Dictionary:
	var reason := blocker(world, id, action)
	if not reason.is_empty():
		return {"ok": false, "message": reason}
	var quest := state(id, world)
	if action == READ:
		quest["read"] = ENDING if quest["status"] == "done" else quest["step"]
		return {"ok": true, "message": ""}
	var step := step_spec(id, quest["step"])
	if action == ACT:
		var act: Dictionary = step["action"]
		var price: Dictionary = act.get("cost", {})
		if not price.is_empty() and not world.spend(price):
			return {"ok": false, "message": "Ressources insuffisantes."}
		quest["read"] = quest["step"]
		var seconds := int(act.get("seconds", 0))
		if seconds <= 0:
			var entry := _enter(world, id, str(step["next"]), int(world.now))
			# Récit immédiat : l’écran de récit enchaîne sur l’étape suivante.
			return {"ok": true, "message": "", "event": entry}
		var due: int = int(world.now) + seconds
		quest["job"] = {"started_at": int(world.now), "due_at": due}
		return {"ok": true, "message": str(act.get("started", "")), "due_at": due}
	return _choose(world, id, action)


static func _choose(world, id: String, choice: String) -> Dictionary:
	var quest := state(id, world)
	var option := choice_spec(id, choice)
	var at := int(world.now)
	quest["status"] = "done"
	quest["outcome"] = choice
	quest["ended_at"] = at
	quest["read"] = quest["step"]
	var notes := PackedStringArray()
	for effect: Dictionary in option.get("effects", []):
		var note := _apply(world, id, effect, at)
		if not note.is_empty():
			notes.append(note)
	var entry: Dictionary = world.record("académie", "%s · %s" % [QUESTS[id]["title"], option["title"]],
		"%s %s" % [option["ending"], " ".join(notes)] if not notes.is_empty() else str(option["ending"]), at)
	entry["type"] = "quest"
	entry["quest"] = id
	return {"ok": true, "message": str(option["title"]) + ".", "outcome": choice}


## Applique une conséquence ; renvoie sa ligne de bilan (vide si rien à dire).
static func _apply(world, id: String, effect: Dictionary, at: int) -> String:
	match str(effect.get("kind", "")):
		"production", "growth":
			var percent := int(effect.get("percent", 0))
			var seconds := int(effect.get("seconds", 0))
			if percent == 0 or seconds <= 0:
				return ""
			_writable(world)["effects"].append({"kind": effect["kind"], "percent": percent, "from": at,
				"until": at + seconds, "quest": id})
			return "%s %+d %% pendant %s." % ["Production" if effect["kind"] == "production" else "Croissance de la population",
				percent, Format.duration(seconds)]
		"population":
			var room := maxi(0, int(world.housing_capacity()) - int(world.population))
			var arrived := mini(maxi(0, int(effect.get("amount", 0))), room)
			world.population = int(world.population) + arrived
			if arrived == 0:
				return "Faute de logement libre, aucune famille ne s’installe."
			return "+%d habitant%s." % [arrived, "s" if arrived > 1 else ""]
		"hero_join":
			var hero := str(effect.get("hero", ""))
			var name: String = Catalog.HEROES.get(hero, {}).get("name", hero)
			HeroEvents.grant(world, hero, at, SOURCE, "%s rejoint l’Académie" % name,
				"Au terme de la quête « %s », %s rejoint l’Académie." % [QUESTS[id]["title"], name])
			return ""
		"hero_lost":
			var hero := str(effect.get("hero", ""))
			_writable(world)["lost"][hero] = at
			return ""
	return ""


# --- Vues : Chronique, fiche de l’Académie, écran de récit, galerie -----------------------------------

## Quêtes en cours, pour la Chronique et la fiche de l’Académie : {id, title, hero, step, step_title,
## text, todo, action?, cost?, seconds?, job?, choices?}.
static func journal(world) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id: String in QUESTS:
		var quest := state(id, world)
		if quest.get("status") != "active":
			continue
		var step := step_spec(id, quest["step"])
		var row := {"id": id, "title": QUESTS[id]["title"], "hero": QUESTS[id].get("hero", ""),
			"step": quest["step"], "step_title": step["title"], "text": step["text"], "todo": step.get("todo", ""),
			"reveal": step.get("reveal", false)}
		if step.has("action"):
			row["action"] = step["action"]["label"]
			row["cost"] = step["action"].get("cost", {})
			row["seconds"] = int(step["action"].get("seconds", 0))
			var running := job(world, id)
			if not running.is_empty():
				row["job"] = running
				row["running"] = step["action"].get("running", step["action"]["label"])
				row["todo"] = "%s : encore %s." % [row["running"], Format.duration(int(running["due_at"]) - int(world.now))]
		if step.has("choices"):
			row["choices"] = step["choices"]
		result.append(row)
	return result


## Récit à montrer : la première quête dont l’étape (ou la fin) n’a pas été lue. {id, key, title, hero,
## heading, text, quote?, reveal, buttons: [{label, action, summary?, cost?, seconds?}]} ; vide sinon.
## key change à chaque nouveau récit.
static func story(world) -> Dictionary:
	for id: String in QUESTS:
		var quest := state(id, world)
		if quest.is_empty():
			continue
		var done: bool = quest["status"] == "done"
		var mark := ENDING if done else str(quest["step"])
		if str(quest.get("read", "")) == mark or (not done and not job(world, id).is_empty()):
			continue
		return page(world, id)
	return {}


## Page de récit d’une quête, lue ou non (bouton « Relire le récit »).
static func page(world, id: String) -> Dictionary:
	var quest := state(id, world)
	if quest.is_empty():
		return {}
	var base := {"id": id, "title": QUESTS[id]["title"], "hero": QUESTS[id].get("hero", "")}
	if quest["status"] == "done":
		var option := choice_spec(id, str(quest.get("outcome", "")))
		return base.merged({"key": "%s/%s" % [id, ENDING], "heading": option.get("title", ""),
			"text": option.get("ending", ""), "reveal": true, "ending": quest.get("outcome", ""),
			"buttons": [{"label": "Continuer", "action": READ}]})
	var step := step_spec(id, quest["step"])
	var page_data := base.merged({"key": "%s/%s" % [id, quest["step"]], "heading": step["title"],
		"text": step["text"], "reveal": step.get("reveal", false), "todo": step.get("todo", "")})
	if step.has("quote"):
		page_data["quote"] = step["quote"]
	var buttons: Array = []
	if step.has("choices"):
		for option: Dictionary in step["choices"]:
			buttons.append({"label": option["label"], "action": option["id"], "summary": option.get("summary", "")})
	elif step.has("action"):
		var act: Dictionary = step["action"]
		var running := job(world, id)
		if running.is_empty():
			buttons.append({"label": act["label"], "action": ACT, "cost": act.get("cost", {}),
				"seconds": int(act.get("seconds", 0)), "cost_note": act.get("cost_note", "")})
			if int(act.get("seconds", 0)) > 0:
				buttons.append({"label": "Plus tard", "action": READ})
		else:
			page_data["job"] = running
			page_data["running"] = act.get("running", "")
			buttons.append({"label": "Fermer", "action": READ})
	page_data["buttons"] = buttons
	return page_data


## Indice et progression d’un héros de quête pour la galerie (comme HeroEvents.progress) : {hint, short,
## text?, brief?, lost?}.
static func hero_progress(world, hero: String) -> Dictionary:
	var id := quest_for_hero(hero)
	if id.is_empty():
		return {}
	var quest: Dictionary = QUESTS[id]
	var result := {"hint": quest["hint"], "short": quest["short"], "quest": id}
	if is_lost(world, hero):
		result["lost"] = true
		return result
	var current := state(id, world)
	if current.get("status") == "active":
		var step := step_spec(id, current["step"])
		var running := job(world, id)
		if running.is_empty():
			result["text"] = "« %s » · %s" % [quest["title"], step["title"]]
			result["brief"] = "Quête en cours · " + str(step["title"])
		else:
			var left := Format.duration(int(running["due_at"]) - int(world.now))
			result["text"] = "« %s » · %s, encore %s" % [quest["title"], step["action"].get("running", ""), left]
			result["brief"] = "%s · encore %s" % [step["action"].get("running", ""), left]
	return result


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))
