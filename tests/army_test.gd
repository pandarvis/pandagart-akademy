extends SceneTree

var catalog: Script
var stats: Script
var failures := 0


func _initialize() -> void:
	if not ResourceLoader.exists("res://scripts/army_catalog.gd") or not ResourceLoader.exists("res://scripts/army_stats.gd"):
		_expect(false, "Le catalogue et le calcul des statistiques d’armée sont disponibles")
		quit(failures)
		return
	catalog = load("res://scripts/army_catalog.gd")
	stats = load("res://scripts/army_stats.gd")
	_test_unit_catalog()
	_test_hero_catalog()
	_test_hero_portraits()
	_test_morale()
	_test_modifier_order()
	_test_modifier_conditions()
	_test_stat_bounds()
	_test_army()
	if failures == 0:
		print("OK — factions, unités, héros, portraits, moral, bouclier, ordre des bonus et statistiques d’armée")
	quit(failures)


func _test_unit_catalog() -> void:
	var faction_ids := ["aube", "cendres", "humains"]
	var unit_counts := {"aube": 0, "cendres": 0, "humains": 0}
	var ranges := {
		"attack": [1, 100], "defense": [1, 100], "shield": [0, 100], "hp": [1, 200],
		"morale": [0, 100], "initiative": [1, 100], "efficiency": [0, 100],
	}
	_expect(catalog.FACTIONS.size() == faction_ids.size(), "Le catalogue contient exactement trois factions")
	for unit_id in catalog.UNITS:
		var unit: Dictionary = catalog.UNITS[unit_id]
		var faction: String = unit.get("faction", "")
		_expect(faction in faction_ids, "%s appartient à une faction connue" % unit_id)
		if faction in faction_ids:
			unit_counts[faction] += 1
		var base: Dictionary = unit.get("stats", {})
		for key in ranges:
			var value: Variant = base.get(key)
			_expect((value is int or value is float) and value >= ranges[key][0] and value <= ranges[key][1],
				"%s possède une statistique %s dans ses bornes" % [unit_id, key])
	for faction in faction_ids:
		_expect(catalog.FACTIONS.has(faction) and unit_counts[faction] >= 3 and unit_counts[faction] <= 4,
			"%s possède trois à quatre types d’unités" % faction)


func _test_hero_catalog() -> void:
	var hero_counts := {"aube": 0, "cendres": 0, "humains": 0}
	for hero_id in catalog.HEROES:
		var hero: Dictionary = catalog.HEROES[hero_id]
		var faction: String = hero.get("faction", "")
		_expect(hero_counts.has(faction), "%s appartient à une faction connue" % hero_id)
		if hero_counts.has(faction):
			hero_counts[faction] += 1
		var active: Dictionary = hero.get("active", {})
		var recharge: Dictionary = active.get("recharge", {})
		_expect(not active.get("effect", {}).is_empty() and recharge.get("max", 0) > 0
			and recharge.get("per_turn", 0) > 0 and recharge.get("initial", -1) >= 0
			and recharge.get("initial", -1) <= recharge.get("max", 0),
			"%s possède une capacité active avec une jauge de recharge valide" % hero_id)
		_expect(not hero.get("passives", []).is_empty(), "%s possède une passive" % hero_id)
		var design: Dictionary = hero.get("chara_design", {})
		for key in ["silhouette", "outfit", "palette", "posture", "features", "personality", "quote"]:
			_expect(not str(design.get(key, "")).is_empty(), "%s possède une fiche détaillant %s" % [hero_id, key])
	for faction in hero_counts:
		_expect(hero_counts[faction] >= 2, "%s possède au moins deux héros" % faction)


func _test_hero_portraits() -> void:
	var script_path := "res://scripts/hero_portraits.gd"
	if not ResourceLoader.exists(script_path):
		_expect(false, "Le chargeur de portraits est disponible")
		return
	var portraits: Script = load(script_path)
	var fallback: Texture2D = portraits.texture_for("heros_inconnu")
	_expect(fallback != null and fallback.get_size() == Vector2(320, 320),
		"Un identifiant inconnu donne un portrait de repli de 320 × 320")
	for hero_id in catalog.HEROES:
		var portrait: Texture2D = portraits.texture_for(hero_id)
		_expect(portrait != null and portrait != fallback and portrait.get_size() == Vector2(320, 320)
			and portrait.resource_path == "res://assets/heroes/%s.svg" % hero_id,
			"%s charge son propre portrait de 320 × 320" % hero_id)


func _test_morale() -> void:
	var full: Dictionary = stats.effective_unit("garde", {"morale": 100})
	var low: Dictionary = stats.effective_unit("garde", {"morale": 35})
	_expect(is_equal_approx(low.get("attack", -1.0), full.get("attack", 0.0) * 0.35), "À 35 de moral, l’attaque baisse de 65 %")
	_expect(is_equal_approx(low.get("defense", -1.0), full.get("defense", 0.0) * 0.35), "À 35 de moral, la défense baisse de 65 %")
	for key in ["shield", "hp", "initiative", "efficiency"]:
		var base: float = full.get(key, 0.0)
		_expect(base > 0 and low.get(key) == base, "Le moral ne réduit pas la statistique %s" % key)
	var normal: Dictionary = stats.effective_unit("garde")
	_expect(normal.get("morale") == catalog.UNITS["garde"]["stats"]["morale"], "Le moral de base sert par défaut")


func _test_modifier_order() -> void:
	var context := {"hero": "flamme", "terrain": "foret", "morale": 50}
	# Arcaniste : 18 × 0,50 = 9, puis Brasier de veille +3 et forêt × 1,25.
	var combined: Dictionary = stats.effective_unit("arcaniste", context)
	_expect(is_equal_approx(combined.get("attack", -1.0), 15.0), "Le moral précède la passive, puis la forêt multiplie le résultat")
	context["technologies"] = [{"flat": {"attack": 5}}]
	context["artifacts"] = [{"percent": {"attack": 10}}]
	context["weapons"] = [{"flat": {"attack": 2}}]
	var equipped: Dictionary = stats.effective_unit("arcaniste", context)
	_expect(is_equal_approx(equipped.get("attack", -1.0), 24.0), "Les technologies, artefacts et armes s’appliquent après le terrain, dans cet ordre")
	context["weapons"] = [{"flat": {"attack": 2}, "percent": {"attack": 25}}]
	equipped = stats.effective_unit("arcaniste", context)
	_expect(is_equal_approx(equipped.get("attack", -1.0), 30.0), "Un modificateur ajoute ses points avant d’appliquer son pourcentage")


func _test_modifier_conditions() -> void:
	var guard: Dictionary = stats.effective_unit("garde", {"morale": 100, "hero": "flamme", "terrain": "foret"})
	_expect(guard.get("attack") == 10.0, "Le garde sans magie ne reçoit ni la passive de Maëlys ni le bonus de forêt")
	var ash_mage: Dictionary = stats.effective_unit("cendromancien", {"morale": 100, "hero": "flamme"})
	_expect(ash_mage.get("attack") == 20.0, "Une passive de héros s’applique seulement à sa faction")
	var creature: Dictionary = stats.effective_unit("cerf_lanterne", {"morale": 100, "terrain": "foret"})
	_expect(creature.get("attack") == 20.0, "La forêt renforce aussi les créatures magiques")
	var modifiers := [{"conditions": {"terrain": "plaine", "role": "ligne"}, "flat": {"shield": 3}}]
	var on_plain: Dictionary = stats.effective_unit("garde", {"terrain": "plaine", "weapons": modifiers})
	var in_forest: Dictionary = stats.effective_unit("garde", {"terrain": "foret", "weapons": modifiers})
	_expect(on_plain.get("shield") == 9.0 and in_forest.get("shield") == 6.0,
		"Un bonus de bouclier exige toutes ses conditions")


func _test_stat_bounds() -> void:
	var keys := ["attack", "defense", "shield", "hp", "morale", "initiative", "efficiency"]
	var penalty := {}
	for key in keys:
		penalty[key] = -999
	var reduced: Dictionary = stats.effective_unit("arcaniste", {"weapons": [{"flat": penalty}]})
	for key in keys:
		_expect(reduced.get(key) == 0.0, "La statistique %s est bornée à zéro malgré les malus" % key)
	var boosted: Dictionary = stats.effective_unit("garde", {
		"morale": 150, "weapons": [{"flat": {"efficiency": 100}}],
	})
	_expect(boosted.get("morale") == 100.0 and boosted.get("attack") == 10.0 and boosted.get("efficiency") == 100.0,
		"Le moral et l’efficacité sont plafonnés à 100 %")
	var routed: Dictionary = stats.effective_unit("garde", {"morale": -10})
	_expect(routed.get("morale") == 0.0 and routed.get("attack") == 0.0 and routed.get("defense") == 0.0,
		"Un moral négatif équivaut à zéro avant le calcul des statistiques")


func _test_army() -> void:
	var army := {"garde": 3, "arcaniste": 2.0, "eclaireur": 0, "cerf_lanterne": 1.5, "inconnu": 9}
	var context := {"hero": "flamme", "terrain": "foret", "morale": 50}
	var effective: Dictionary = stats.effective_army(army, context)
	_expect(effective.size() == 2 and effective.get("garde", {}).get("count") == 3
		and effective.get("arcaniste", {}).get("count") == 2, "L’armée conserve les effectifs entiers des unités présentes")
	_expect(effective.get("arcaniste", {}).get("stats", {}).get("attack") == 15.0,
		"Les statistiques de l’armée restent exprimées par unité de chaque type")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — " + message)
