extends RefCounted
## Prépare les bonus d’une armée à partir des identifiants des catalogues.

const Catalog = preload("res://scripts/army_catalog.gd")
const TechCatalog = preload("res://scripts/tech_catalog.gd")
const RelicCatalog = preload("res://scripts/relic_catalog.gd")


## Construit le contexte pour ArmyStats.effective_army ou le champ context d’un
## camp de BattleEngine.begin. Le contexte de base fournit hero, morale et terrain
## et peut déjà contenir des modificateurs, conservés en tête de chaque liste.
## Les technologies déjà acquises et les artefacts se cumulent dans l’ordre
## de leur catalogue, une seule fois par identifiant. Les prérequis concernent
## l’acquisition des recherches. Les artefacts sont portés par le héros du
## contexte et bénéficient aux unités de sa faction.
## Armes : {id_unité: id_arme}, une par type compatible dans cette armée.
## Les identifiants inconnus et les équipements incompatibles sont ignorés.
static func context_for(acquired_technologies: Array, hero_artifacts: Array, equipped_weapons: Dictionary,
		base_context: Dictionary = {}) -> Dictionary:
	var context := base_context.duplicate(true)
	var technologies: Array = context.get("technologies", [])
	var artifacts: Array = context.get("artifacts", [])
	var weapons: Array = context.get("weapons", [])
	context["technologies"] = technologies
	context["artifacts"] = artifacts
	context["weapons"] = weapons

	for id in TechCatalog.TECHNOLOGIES:
		if id in acquired_technologies:
			var effects: Array = TechCatalog.TECHNOLOGIES[id].get("military_effects", [])
			technologies.append_array(effects.duplicate(true))

	var hero: Dictionary = Catalog.HEROES.get(context.get("hero", ""), {})
	if not hero.is_empty():
		var faction: String = hero["faction"]
		for id in RelicCatalog.ARTIFACTS:
			var artifact: Dictionary = RelicCatalog.ARTIFACTS[id]
			if id in hero_artifacts and RelicCatalog.fits_hero(artifact, context["hero"]):
				artifacts.append(_with_conditions(artifact["modifier"], {"faction": faction}))

	for unit_id in equipped_weapons:
		var weapon: Dictionary = RelicCatalog.WEAPONS.get(equipped_weapons[unit_id], {})
		if weapon.is_empty() or unit_id not in weapon["units"]:
			continue
		var unit: Dictionary = Catalog.UNITS[unit_id]
		if weapon.get("faction", unit["faction"]) == unit["faction"]:
			weapons.append(_with_conditions(weapon["modifier"], {"unit": unit_id}))
	return context


static func _with_conditions(modifier: Dictionary, conditions: Dictionary) -> Dictionary:
	var scoped := modifier.duplicate(true)
	scoped["conditions"] = scoped.get("conditions", {}).merged(conditions, true)
	return scoped
