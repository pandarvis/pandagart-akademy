extends RefCounted
## Calcul pur des statistiques par combattant, avec les identifiants du catalogue.

const Catalog = preload("res://scripts/army_catalog.gd")
const Progress = preload("res://scripts/hero_progress.gd")
const MAX_UNIT_COUNT := 1_000_000_000


## Contexte facultatif : hero et terrain (identifiants), hero_level (1 à 20, 1 par défaut :
## les passives du héros sont renforcées selon hero_progress.gd), morale (0 à 100),
## technologies, artifacts et weapons (listes ordonnées de modificateurs).
## Ordre : base, moral, passives du héros (toutes factions), terrain, technologies,
## artefacts, armes, puis bornes finales. Les résultats restent décimaux.
## Le moral courant (celui de la base par défaut) multiplie uniquement l’attaque
## et la défense par morale / 100. Un bonus de moral change la valeur renvoyée,
## sans recalculer la pénalité de moral pendant le même appel.
## Un modificateur ajoute flat[stat], puis multiplie par 1 + percent[stat] / 100.
## Sur le moral et l’efficacité, flat ajoute des points de pourcentage.
## Les conditions facultatives unit, faction, role, tag et terrain sont cumulatives.
## Un identifiant d’unité inconnu renvoie un dictionnaire vide.
static func effective_unit(unit_id: String, context: Dictionary = {}) -> Dictionary:
	if not Catalog.UNITS.has(unit_id):
		return {}
	var unit: Dictionary = Catalog.UNITS[unit_id]
	var base: Dictionary = unit["stats"]
	var stats: Dictionary = {}
	for key in Catalog.STAT_KEYS:
		stats[key] = float(base[key])
	var morale := clampf(_number(context.get("morale"), stats["morale"]), 0.0, 100.0)
	stats["morale"] = morale
	stats["attack"] *= morale / 100.0
	stats["defense"] *= morale / 100.0

	var terrain: String = context.get("terrain", "")
	var selectors := {"unit": unit_id, "faction": unit["faction"], "role": unit["role"], "terrain": terrain}
	var tags: Array = unit["tags"]
	var hero: Dictionary = Catalog.HEROES.get(context.get("hero", ""), {})
	if not hero.is_empty():
		_apply_modifiers(stats, hero["passives"], selectors, tags,
			Progress.passive_factor(Progress.context_level(context), favored(hero, unit_id)))
	_apply_modifiers(stats, Catalog.TERRAIN_MODIFIERS.get(terrain, []), selectors, tags)
	for source in ["technologies", "artifacts", "weapons"]:
		_apply_modifiers(stats, context.get(source, []), selectors, tags)

	for key in Catalog.STAT_KEYS:
		stats[key] = maxf(stats[key], 0.0)
	stats["morale"] = minf(stats["morale"], 100.0)
	stats["efficiency"] = minf(stats["efficiency"], 100.0)
	return stats


## Reçoit les effectifs par identifiant et renvoie {id: {count, stats}}.
## Chaque groupe reçoit le même contexte et conserve les stats par combattant.
## Les unités inconnues et les effectifs hors de 1 à MAX_UNIT_COUNT sont omis,
## ainsi que les valeurs fractionnaires. Un entier issu du JSON est accepté.
static func effective_army(army: Dictionary, context: Dictionary = {}) -> Dictionary:
	var groups: Dictionary = {}
	for unit_id in Catalog.UNITS:
		var count := _number(army.get(unit_id))
		if count >= 1.0 and count <= MAX_UNIT_COUNT and count == floorf(count):
			groups[unit_id] = {"count": int(count), "stats": effective_unit(unit_id, context)}
	return groups


## Troupe de prédilection du héros : une de ses passives conditionnelles vise cette unité.
## Ces troupes, déjà favorisées au niveau 1, progressent moins avec le niveau (hero_progress.gd).
static func favored(hero: Dictionary, unit_id: String) -> bool:
	var unit: Dictionary = Catalog.UNITS.get(unit_id, {})
	if unit.is_empty():
		return false
	var selectors := {"unit": unit_id, "faction": unit["faction"], "role": unit["role"]}
	for passive: Dictionary in hero.get("passives", []):
		var conditions: Dictionary = passive.get("conditions", {})
		if not conditions.is_empty() and _matches(conditions, selectors, unit["tags"]):
			return true
	return false


## strength multiplie les bonus (flat et percent) : niveau du héros pour ses passives, 1 sinon.
static func _apply_modifiers(stats: Dictionary, modifiers: Array, selectors: Dictionary, tags: Array,
		strength := 1.0) -> void:
	for modifier in modifiers:
		if not _matches(modifier.get("conditions", {}), selectors, tags):
			continue
		var flat: Dictionary = modifier.get("flat", {})
		var percent: Dictionary = modifier.get("percent", {})
		for key in Catalog.STAT_KEYS:
			var points := _number(flat.get(key)) * strength
			var factor := 1.0 + _number(percent.get(key)) * strength / 100.0
			stats[key] = (stats[key] + points) * factor


static func _matches(conditions: Dictionary, selectors: Dictionary, tags: Array) -> bool:
	for key in conditions:
		if key == "tag":
			if conditions[key] not in tags:
				return false
		elif not selectors.has(key) or conditions[key] != selectors[key]:
			return false
	return true


static func _number(value: Variant, fallback := 0.0) -> float:
	if (value is int or value is float) and is_finite(float(value)):
		return float(value)
	return fallback
