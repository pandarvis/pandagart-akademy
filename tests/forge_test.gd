extends "res://tests/support/muted_scene_tree.gd"

const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const Stats = preload("res://scripts/army_stats.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const Relics = preload("res://scripts/relic_catalog.gd")
const Tech = preload("res://scripts/tech_catalog.gd")

const START := 1_800_000_000
const AMBER := "ambre_de_lisiere"
const SEAL := "sceau_des_lanternes"
const WEAPON := "prisme_ambre"
const BEFORE_TREMPE := [
	"manoeuvres_de_place", "sylviculture", "greffes_lunaires", "taille_de_carriere", "prismes_de_veille",
	"pavois_de_scories", "signaux_de_lisiere", "cadence_des_batteries", "remparts_de_vitrail",
	"distillation_des_prismes", "registres_de_foire", "chartes_des_bourgs", "rondes_des_cols", "gardes_des_convois"]
var failures := 0


func _initialize() -> void:
	_test_forge_and_save()
	_test_equip_and_battle()
	_test_deployment()
	_test_old_save()
	_test_advanced_recipe()
	_test_signatures()
	if failures == 0:
		print("OK — forge, inventaire et équipement en bataille")
	quit(failures)


func _test_forge_and_save() -> void:
	var city := World.new(START)
	_expect(not Actions.perform(city, "forge", [SEAL]).get("ok", false)
		and city.resources[AMBER] == 0.0, "La forge refuse un stock insuffisant")
	_stock(city, SEAL)
	_stock(city, WEAPON)
	city.resources[AMBER] += 1.5
	var after_seal: float = Relics.WEAPONS[WEAPON]["cost"][AMBER] + 1.5
	_expect(Actions.perform(city, "forge", [SEAL]).get("ok", false)
		and city.resources[AMBER] == after_seal and city.resources["givre_de_scories"] == 0.0,
		"Forger le sceau débite l’ambre et le givre")
	_expect(not Actions.perform(city, "forge", [SEAL]).get("ok", false)
		and city.resources[AMBER] == after_seal, "La forge refuse un second exemplaire sans débiter")
	_expect(not Actions.perform(city, "equip_weapon", ["garde", WEAPON]).get("ok", false),
		"Une arme doit être forgée avant l’affectation")
	_expect(Actions.perform(city, "forge", [WEAPON]).get("ok", false), "Une arme peut être forgée")
	_expect(not Actions.perform(city, "equip_weapon", ["garde", WEAPON]).get("ok", false),
		"Une arme forgée reste soumise à la compatibilité")
	_expect(Actions.perform(city, "equip_weapon", ["arcaniste", WEAPON]).get("ok", false),
		"Une arme équipe un type d’unité compatible")
	Strategy.ensure(city)
	city.strategy_data["heroes"]["flamme"] = true
	Actions.perform(city, "equip_artifact", ["flamme", SEAL])
	var folder := "user://forge-test-%s" % Time.get_ticks_usec()
	_expect(Store.new(folder).save(city), "La cité possède une sauvegarde")
	var loaded = Store.new(folder).load_world(START, false)
	_expect(loaded.snapshot().get("forged_items", []) == [SEAL, WEAPON]
		and loaded.resources[AMBER] == 1.5, "L’inventaire et le solde d’essences persistent")
	var context := Strategy.combat_context(loaded, "flamme")
	_expect(context["artifacts"].size() == 1 and context["weapons"].size() == 1,
		"Les affectations de l’artefact et de l’arme persistent")
	DirAccess.remove_absolute(folder.path_join("a.json"))
	DirAccess.remove_absolute(folder)


func _test_equip_and_battle() -> void:
	var city := World.new(START)
	Strategy.ensure(city)
	city.strategy_data["heroes"] = {"flamme": true, "runes": true}
	_stock(city, SEAL)
	Actions.perform(city, "forge", [SEAL])
	var base := Strategy.combat_context(city, "flamme")
	_expect(Actions.perform(city, "equip_artifact", ["flamme", SEAL]).get("ok", false),
		"Un héros formé peut porter un artefact forgé compatible")
	var equipped := Strategy.combat_context(city, "flamme")
	var before := Stats.effective_unit("arcaniste", base)
	var after := Stats.effective_unit("arcaniste", equipped)
	_expect(after["shield"] == before["shield"] + 2.0 and after["attack"] > before["attack"],
		"L’artefact du héros augmente l’attaque et le bouclier de ses arcanistes")
	_expect(not Actions.perform(city, "equip_artifact", ["runes", SEAL]).get("ok", false)
		and Strategy.combat_context(city, "runes")["artifacts"].is_empty(),
		"Un exemplaire ne peut pas équiper deux héros")

	var foe := {"units": {"eclaireur": 7}}
	var units := {"arcaniste": 5}
	var normal := Battle.report(Battle.advance(Battle.begin({"units": units, "context": base}, foe), 3600))
	var armed := Battle.report(Battle.advance(Battle.begin({"units": units, "context": equipped}, foe), 3600))
	_expect(normal["winner"] == "defender" and armed["winner"] == "attacker",
		"Le sceau renverse l’issue du duel des arcanistes contre les éclaireurs")
	_expect(Actions.perform(city, "equip_artifact", ["flamme", ""]).get("ok", false)
		and Actions.perform(city, "equip_artifact", ["runes", SEAL]).get("ok", false),
		"Retirer un artefact permet de l’attribuer à un autre héros")


func _test_old_save() -> void:
	var snapshot := World.new(START).snapshot()
	snapshot.erase("forged_items")
	var loaded := World.new(START + 1)
	_expect(loaded.restore(snapshot) and loaded.now == START and loaded.snapshot().get("forged_items", []) == [],
		"Une sauvegarde antérieure à la forge charge un inventaire vide")


func _test_deployment() -> void:
	var city := World.new(START)
	Strategy.ensure(city)
	city.strategy_data["heroes"]["flamme"] = true
	city.strategy_data["units"]["arcaniste"] = 2
	_stock(city, SEAL)
	_stock(city, WEAPON)
	Actions.perform(city, "select_hero", ["flamme"])
	Actions.perform(city, "forge", [SEAL])
	Actions.perform(city, "forge", [WEAPON])
	Actions.perform(city, "equip_artifact", ["flamme", SEAL])
	Actions.perform(city, "equip_weapon", ["arcaniste", WEAPON])
	var expedition := World.new(START)
	_expect(expedition.restore(city.snapshot()), "L’armée équipée peut être restaurée avant déploiement")
	_expect(Actions.perform(expedition, "start_battle", ["foret", {"arcaniste": 1}]).get("ok", false),
		"L’expédition part avec une armée équipée")
	var force: Dictionary = Strategy.battle(expedition).get("state", {}).get("forces", {}).get("attacker", {})
	var context: Dictionary = force.get("context", {})
	_expect(context.get("artifacts", []).size() == 1 and context.get("weapons", []).size() == 1,
		"La bataille d’expédition reçoit les deux équipements")
	_expect(not Actions.perform(expedition, "equip_artifact", ["flamme", ""]).get("ok", false),
		"Un héros en bataille conserve son artefact")

	var war := Actions.perform(city, "guerre", ["envoyer", "2:0", {"arcaniste": 1}])
	_expect(war.get("ok", false), "La guerre part avec une armée équipée")
	var campaign: Dictionary = Territory.map_state(city).get("wars", {}).get(war.get("war_id", ""), {})
	var contingents: Array = campaign.get("state", {}).get("contingents", [])
	if not contingents.is_empty():
		context = contingents[0]["context"]
	_expect(not contingents.is_empty() and context.get("artifacts", []).size() == 1
		and context.get("weapons", []).size() == 1, "Le contingent de guerre conserve les deux équipements")
	_expect(not Actions.perform(city, "equip_artifact", ["flamme", ""]).get("ok", false),
		"Un héros en marche conserve son artefact")


func _test_advanced_recipe() -> void:
	var city := World.new(START)
	var item := "cuirasse_des_trois_veines"
	var research := "trempe_des_trois_veines"
	_stock(city, item)
	var before := city.snapshot()
	var refusal := Actions.perform(city, "forge", [item])
	_expect(not refusal["ok"] and "Trempe des trois veines" in refusal["message"]
		and city.snapshot() == before, "La cuirasse reste verrouillée sans débiter de ressources avant la Trempe")
	# Le jeu recharge une cité qui a terminé le tronc des deux branches.
	before["acquired_technologies"] = BEFORE_TREMPE
	_expect(city.restore(before), "Le tronc historique et les deux études avancées survivent au chargement")
	for resource: String in Tech.TECHNOLOGIES[research]["cost"]:
		city.resources[resource] += Tech.TECHNOLOGIES[research]["cost"][resource]
	var started := city.start_research(research)
	_expect(started["ok"] and not city.forge_blocker(item).is_empty(), "La Trempe en cours ne déverrouille pas la recette")
	if not started["ok"]:
		return
	city.advance_to(started["due_at"])
	_expect(Actions.perform(city, "forge", [item])["ok"] and item in city.forged_items(),
		"La recette se déverrouille à la fin de la recherche")
	_expect(not Actions.perform(city, "forge", [item])["ok"], "La recette avancée reste limitée à un exemplaire")


func _test_signatures() -> void:
	var signatures := {"agathe": "clef_du_preau", "silve": "plaque_du_dernier_four", "izel": "fiole_jumelle",
		"aubin": "cachet_des_rations", "ysee": "lacet_des_depeches"}
	var city := World.new(START)
	Strategy.ensure(city)
	for hero: String in signatures:
		var id: String = signatures[hero]
		_stock(city, id)
		_expect(not Actions.perform(city, "forge", [id])["ok"], "La signature exige la recherche · " + id)
	var snapshot := city.snapshot()
	snapshot["acquired_technologies"] = BEFORE_TREMPE + ["ateliers_de_la_vallee", "greniers_de_relais",
		"alambics_a_contre_courant", "trempe_des_trois_veines", "ententes_des_gisements", "serment_des_compagnies"]
	_expect(city.restore(snapshot), "Cité de fin de partie")
	Strategy.ensure(city)
	for hero: String in signatures:
		var id: String = signatures[hero]
		city.strategy_data["heroes"][hero] = true
		_expect(Actions.perform(city, "forge", [id])["ok"], "Signature forgeable · " + id)
		_expect(Actions.perform(city, "equip_artifact", [hero, id])["ok"]
			and Strategy.combat_context(city, hero)["artifacts"].size() == 1, "Signature équipée · " + hero)
	city.strategy_data["heroes"]["runes"] = true
	Actions.perform(city, "equip_artifact", ["agathe", ""])
	_expect(not Actions.perform(city, "equip_artifact", ["runes", "clef_du_preau"])["ok"],
		"La clef est réservée à sa propriétaire même au sein du Cercle")


func _stock(city: World, id: String) -> void:
	var spec: Dictionary = Relics.ARTIFACTS.get(id, Relics.WEAPONS.get(id, {}))
	for resource: String in spec["cost"]:
		city.resources[resource] += spec["cost"][resource]


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)
