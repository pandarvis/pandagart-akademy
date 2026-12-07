extends "res://tests/support/muted_scene_tree.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const World = preload("res://scripts/world.gd")
const Strategy = preload("res://scripts/strategy.gd")
const HeroEvents = preload("res://scripts/hero_events.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Territory = preload("res://scripts/territory.gd")
const Commerce = preload("res://scripts/commerce.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const Tech = preload("res://scripts/tech_catalog.gd")
const MassArmyCases = preload("res://tests/support/mass_army_cases.gd")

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
	_test_recruits()
	_test_morale()
	_test_modifier_order()
	_test_modifier_conditions()
	_test_stat_bounds()
	_test_army()
	_test_payroll()
	_test_unpaid_payroll()
	_test_payroll_reload()
	_test_unpaid_escort()
	failures += MassArmyCases.new().run()
	if failures == 0:
		print("OK — factions, unités, héros, portraits, moral, bouclier, ordre des bonus, statistiques d’armée et armées de masse")
	quit(failures)


func _test_payroll() -> void:
	var city := World.new(1_800_000_000)
	city.resources["ecus"] = 100.0
	city.resources["vivres"] = 1_000_000.0
	city.strategy_data = {"units": {"garde": 400}, World.SOLDIERS_AWAY_KEY: 300,
		"training": [{"kind": "unit", "quantity": 300}]}
	city.advance_to(city.now + 43_200)
	_expect(is_equal_approx(city.resources["ecus"], 50.0),
		"La réserve, les recrues, les escortes et les campagnes coûtent ensemble 50 écus pour 1 000 soldats sur une demi-journée")


func _test_unpaid_payroll() -> void:
	var city := World.new(1_800_000_000)
	city.resources["ecus"] = 0.1
	city.resources["vivres"] = 1_000_000.0
	city.population = city.housing_capacity() - 3
	city.strategy_data["units"] = {"garde": 100}
	city.advance_to(city.now + 86_400)
	_expect(city.resources["ecus"] == 0.0, "La solde épuise les écus sans créer de dette")
	_expect(city.home_soldiers() == 90 and city.population == city.housing_capacity(),
		"Dix soldats désertent pour solde impayée, trois redeviennent habitants et les autres partent")


func _test_payroll_reload() -> void:
	var city := World.new(1_800_000_000)
	city.resources["ecus"] = 1.0
	city.resources["vivres"] = 1_000_000.0
	city.strategy_data["units"] = {"garde": 100}
	var midnight := city.now + 86_400
	city.advance_to(midnight - 1)
	var reopened := World.new(city.now)
	_expect(reopened.restore(JSON.parse_string(JSON.stringify(city.snapshot()))),
		"Une paie partiellement acquittée peut être enregistrée")
	var results := reopened.advance_to(midnight)
	_expect(reopened.resources["ecus"] == 0.0 and reopened.home_soldiers() == 90
		and results["finished"].size() == 1 and results["finished"][0]["at"] == midnight,
		"Recharger avant le relevé ne reporte ni ne double les désertions")
	reopened.advance_to(midnight)
	_expect(reopened.home_soldiers() == 90, "Rejouer le même instant ne provoque aucune nouvelle désertion")


func _test_unpaid_escort() -> void:
	var city := World.new(1_800_000_000)
	city.lots["porte"] = "marche"
	city.lot_levels["porte"] = 1
	Strategy.ensure(city)
	city.strategy_data["units"]["garde"] = 100
	city.resources["ecus"] = 0.0
	city.resources["vivres"] = 1_000_000.0
	var residents := city.population
	var atlas := Territory.map_state(city)
	var opened := Actions.perform(city, "commerce", ["ouvrir", "-3:0", {"garde": 100}])
	_expect(opened["ok"] and city.home_soldiers() == 0, "Les cent gardes sont réservés en escorte")
	if not opened["ok"]:
		return
	var route: Dictionary = Commerce.ensure(atlas)["routes"][Commerce.routes_of(atlas, "1")[0]]
	route["status"] = "halted"
	route["resume_at"] = city.now + 2 * 86_400
	Actions.advance(city, city.now + 86_400)
	_expect(Commerce.escort_size(Commerce.escorts(atlas, "1")) == 90
		and city.population == residents + 10 and city.soldiers() == 90,
		"Une escorte impayée perd dix gardes, qui rentrent dans la cité comme habitants")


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
		_expect(catalog.FACTIONS.has(faction) and unit_counts[faction] == 5,
			"%s possède cinq types d’unités" % faction)


func _test_hero_catalog() -> void:
	var hero_counts := {"aube": 0, "cendres": 0, "humains": 0}
	var villains := {}
	var humans := {}
	for hero_id in catalog.HEROES:
		var hero: Dictionary = catalog.HEROES[hero_id]
		var faction: String = hero.get("faction", "")
		_expect(hero_counts.has(faction), "%s appartient à une faction connue" % hero_id)
		if hero_counts.has(faction):
			hero_counts[faction] += 1
		_expect(hero.get("alignment") in ["héroïque", "ambigu", "méchant"] and hero.get("origin") in ["mage", "humain"],
			"Allégeance et origine connues · " + hero_id)
		if hero.get("alignment") == "méchant":
			villains[faction] = true
		if hero.get("origin") == "humain":
			humans[faction] = true
		var active: Dictionary = hero.get("active", {})
		_expect(not str(active.get("name", "")).is_empty() and not str(active.get("description", "")).is_empty(),
			"Capacité nommée et décrite · " + hero_id)
		var recharge: Dictionary = active.get("recharge", {})
		_expect(not active.get("effect", {}).is_empty() and recharge.get("max", 0) > 0
			and recharge.get("per_turn", 0) > 0 and recharge.get("initial", -1) >= 0
			and recharge.get("initial", -1) <= recharge.get("max", 0),
			"%s possède une capacité active avec une jauge de recharge valide" % hero_id)
		var passives: Array = hero.get("passives", [])
		_expect(passives.size() >= 2 and passives[0].get("conditions", {}).is_empty()
			and passives.slice(1).all(func(passive: Dictionary) -> bool: return not passive.get("conditions", {}).is_empty()),
			"%s possède une part générale, puis une passive pour ses troupes de prédilection" % hero_id)
		_expect(passives.all(func(passive: Dictionary) -> bool:
				return passive.get("flat", {}).is_empty() and not passive.get("percent", {}).is_empty()),
			"Les passives de %s sont en pourcentage, sans points fixes" % hero_id)
		var effect: Dictionary = active["effect"]
		var share := float(effect.get("percent", 0))
		match effect.get("kind"):
			"heal", "barrier":
				_expect(share > 0 and share <= 100 and effect.get("target") == "allies", "Soutien proportionnel · " + hero_id)
			"restore_morale":
				_expect(effect.get("amount", 0) > 0 and effect.get("target") == "allies", "Ralliement valide · " + hero_id)
			"bonus_damage":
				_expect(share > 0 and effect.get("target") == "enemy", "Assaut proportionnel · " + hero_id)
			"piercing_strike":
				var bypass := int(effect.get("shield_bypass_percent", 0))
				_expect(bypass > 0 and bypass <= 100 and share > 0 and effect.get("target") == "enemy", "Percée valide · " + hero_id)
			"interrupt_retaliation":
				_expect(share > 0 and share <= 100 and effect.get("target") == "enemy", "Interruption valide · " + hero_id)
			_:
				_expect(false, "Effet actif inconnu · " + hero_id)
		var affected := false
		for unit_id in catalog.UNITS:
			if catalog.UNITS[unit_id]["faction"] == faction \
					and stats.effective_unit(unit_id) != stats.effective_unit(unit_id, {"hero": hero_id}):
				affected = true
				break
		_expect(affected, "La passive modifie ses troupes · " + hero_id)
		var design: Dictionary = hero.get("chara_design", {})
		for key in ["silhouette", "outfit", "palette", "posture", "features", "personality", "quote"]:
			_expect(not str(design.get(key, "")).is_empty(), "%s possède une fiche détaillant %s" % [hero_id, key])
	for faction in hero_counts:
		_expect(hero_counts[faction] == 4 and villains.has(faction) and humans.has(faction),
			"%s compte quatre héros dont un méchant et un humain" % faction)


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
			and portrait.resource_path == "res://assets/heroes/portraits/%s.webp" % hero_id,
			"%s charge son propre portrait de 320 × 320" % hero_id)
		var illustration: Texture2D = portraits.illustration_for(hero_id)
		_expect(illustration != null and illustration.get_size() == Vector2(768, 1152)
			and illustration.resource_path == "res://assets/heroes/illustrations/%s.webp" % hero_id,
			"%s charge son illustration entière de 768 × 1152" % hero_id)
		var face: Vector2 = portraits.face_focus(hero_id)
		_expect(face.x > 0.0 and face.x < 1.0 and face.y > 0.0 and face.y < 0.6,
			"%s a un cadre de visage dans la moitié haute de l’illustration" % hero_id)
		# Héros anime en pied : un cadre carré de 260 à 400 px de l’original garde le visage entier.
		var frame: Rect2i = portraits.FACES.get(hero_id, Rect2i())
		_expect(frame.size.x == frame.size.y and frame.size.x >= 260 and frame.size.x <= 400
			and Rect2i(Vector2i.ZERO, portraits.SOURCE_SIZE).encloses(frame),
			"%s a un cadre de portrait carré à l’échelle d’un visage anime" % hero_id)
		var motif: Array = portraits.Illustration.MOTIFS.get(hero_id, [])
		# Même mesure que la garde du shader : l’éclat ne doit pas teinter le visage.
		_expect(motif.size() == 3 and (((motif[0] as Vector2) - face) * Vector2(1.0, 1.5)).length() >= 0.2,
			"%s a un éclat animé posé loin de son visage" % hero_id)
	_expect(portraits.illustration_for("heros_inconnu") == null, "Un identifiant inconnu n’a pas d’illustration")


func _test_recruits() -> void:
	var elites := {"aube": "veille_vitrail", "cendres": "portier_du_four", "humains": "guide_du_relais"}
	var city := CityFixture.established(1_800_000_000)
	Strategy.ensure(city)
	for faction: String in elites:
		var id: String = elites[faction]
		var spec: Dictionary = Strategy.UNITS[id]
		_expect(catalog.UNITS[id]["faction"] == faction, "Élite du bon ordre · " + id)
		city.levels["academie"] = spec["level"]
		for resource: String in spec["cost"]:
			city.resources[resource] = 0 if Tech.ESSENCES.has(resource) else spec["cost"][resource]
		_expect(not Actions.perform(city, "train_unit", [id])["ok"], "Formation impossible sans essence · " + id)
		for resource: String in spec["cost"]:
			city.resources[resource] = spec["cost"][resource]
		var job := Actions.perform(city, "train_unit", [id])
		_expect(job["ok"], "Recrutement de l’élite · " + id)
		if job["ok"]:
			Actions.advance(city, job["due_at"])
			_expect(Strategy.army(city)[id] == Strategy.ArmyUnits.TRAINING_LOTS[0], "Élite livrée dans la réserve (plus petit lot) · " + id)
	for id: String in ["agathe", "silve", "izel", "aubin", "ysee", "constance", "bastien"]:
		var spec: Dictionary = Strategy.HEROES[id]
		if Strategy.joins_by_quest(id):
			# Héros de quête : jamais formé, il rejoint l’Académie au terme d’une quête (story_quests.gd).
			_expect(not Actions.perform(city, "train_hero", [id])["ok"], "Aucune formation pour un héros de quête · " + id)
			HeroEvents.grant(city, id, city.now, "quest")
		elif Strategy.joins_by_event(id):
			# Héros d’événement : jamais formé, il rejoint l’Académie sur un exploit (hero_events.gd).
			_expect(not Actions.perform(city, "train_hero", [id])["ok"], "Aucune formation pour un héros d’exploit · " + id)
			HeroEvents.earn(city, id, city.now)
			Actions.advance(city, city.now + 1)
		else:
			city.levels["academie"] = spec["level"]
			for resource: String in spec["cost"]:
				city.resources[resource] = spec["cost"][resource]
			var job := Actions.perform(city, "train_hero", [id])
			_expect(job["ok"], "Formation du héros · " + id)
			if not job["ok"]:
				continue
			Actions.advance(city, job["due_at"])
		_expect(Actions.perform(city, "select_hero", [id])["ok"], "Héros disponible après formation ou exploit · " + id)
		var elite: String = elites[catalog.HEROES[id]["faction"]]
		var state := Battle.begin({"units": {elite: 4}, "context": Strategy.combat_context(city, id)},
			{"units": {"garde": 2}})
		Battle.advance(state, 3600)
		_expect(state["status"] == "finished" and Battle.report(state)["winner"] == "attacker"
			and state["forces"]["attacker"]["hero_activations"] > 0, "Bataille avec capacité active · " + id)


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
	# Arcaniste : 18 × 0,50 = 9, puis les passives de Maëlys (+10 % pour toute troupe, +4 % pour les mages)
	# et la forêt × 1,25.
	var passives := 9.0 * 1.10 * 1.04
	var combined: Dictionary = stats.effective_unit("arcaniste", context)
	_expect(is_equal_approx(combined.get("attack", -1.0), passives * 1.25), "Le moral précède les passives, puis la forêt multiplie le résultat")
	context["technologies"] = [{"flat": {"attack": 5}}]
	context["artifacts"] = [{"percent": {"attack": 10}}]
	context["weapons"] = [{"flat": {"attack": 2}}]
	var equipped: Dictionary = stats.effective_unit("arcaniste", context)
	var before_weapons := (passives * 1.25 + 5.0) * 1.10
	_expect(is_equal_approx(equipped.get("attack", -1.0), before_weapons + 2.0), "Les technologies, artefacts et armes s’appliquent après le terrain, dans cet ordre")
	context["weapons"] = [{"flat": {"attack": 2}, "percent": {"attack": 25}}]
	equipped = stats.effective_unit("arcaniste", context)
	_expect(is_equal_approx(equipped.get("attack", -1.0), (before_weapons + 2.0) * 1.25), "Un modificateur ajoute ses points avant d’appliquer son pourcentage")


func _test_modifier_conditions() -> void:
	var guard: Dictionary = stats.effective_unit("garde", {"morale": 100, "hero": "flamme", "terrain": "foret"})
	_expect(is_equal_approx(guard.get("attack"), 11.0),
		"Le garde sans magie ne reçoit que la part générale de Maëlys, sans la part des mages ni le bonus de forêt")
	var ash_mage: Dictionary = stats.effective_unit("cendromancien", {"morale": 100, "hero": "flamme"})
	_expect(is_equal_approx(ash_mage.get("attack"), 20.0 * 1.10 * 1.04),
		"Les passives d’un héros s’appliquent aussi aux troupes des autres factions")
	var shooters: Dictionary = stats.effective_unit("tirailleur", {"morale": 100, "hero": "ysee"})
	var guards: Dictionary = stats.effective_unit("garde", {"morale": 100, "hero": "ysee"})
	_expect(guards.get("attack") > 10.0 and guards.get("hp") > 34.0 and shooters.get("attack") / 16.0 > guards.get("attack") / 10.0,
		"Ysée renforce aussi les gardes, et davantage ses tireurs de prédilection")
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
	_expect(is_equal_approx(effective.get("arcaniste", {}).get("stats", {}).get("attack", 0.0), 9.0 * 1.10 * 1.04 * 1.25),
		"Les statistiques de l’armée restent exprimées par unité de chaque type")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — " + message)
