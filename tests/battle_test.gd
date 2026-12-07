extends "res://tests/support/muted_scene_tree.gd"

var battle: Script
var failures := 0
## Soldats par compagnie du jeu (army_units.gd).
const COMPANY := 10


func _initialize() -> void:
	if not ResourceLoader.exists("res://scripts/battle_engine.gd"):
		_expect(false, "Le moteur de bataille est disponible")
		quit(failures)
		return
	battle = load("res://scripts/battle_engine.gd")
	if battle == null:
		quit(1)
		return
	_test_initiative()
	_test_damage()
	_test_damage_carry()
	_test_mortality()
	_test_reinforcements()
	_test_offline_and_save()
	_test_hero_charge()
	_test_hero_effects()
	_test_end()
	_test_rhythm_by_size()
	_test_mass_battles()
	if failures == 0:
		print("OK — initiative, dégâts, pertes, renforts, rattrapage, héros, bilan, rythme selon la taille et armées de masse")
	quit(failures)


func _test_initiative() -> void:
	var state: Dictionary = battle.begin(
		_army("eclaireur", 1, {"morale": 0}), _army("garde", 1, {"morale": 0}))
	battle.advance(state, 600)
	_expect(_force(state, "attacker")["strikes"] == 4 and _force(state, "defender")["strikes"] == 2,
		"L’initiative effective détermine la fréquence des frappes")

	var attacker := _army("cendromancien", 1, {"hero": "givre", "morale": 0})
	var defender := _army("garde", 1, {"morale": 0})
	defender["fortifications"] = [{"flat": {"initiative": 9}}]
	state = battle.begin(attacker, defender, "lande")
	battle.advance(state, 510)
	_expect(_force(state, "attacker")["strikes"] == 2 and _force(state, "defender")["strikes"] == 3,
		"La lande et les fortifications modifient la cadence ; le gel de Givre retient une part de la riposte sans l’annuler")


func _test_damage() -> void:
	_expect(_arcanist_damage(100, 100) == 12.0,
		"Deux arcanistes infligent 2 × 18 − 6 de bouclier − (16 + 2) de défense")
	_expect(_arcanist_damage(50, 100) == 0.0, "Les dégâts négatifs sont ramenés à zéro")
	_expect(_arcanist_damage(75, 100) == 3.0, "Le moral bas réduit l’attaque")
	_expect(_arcanist_damage(100, 50) == 20.0,
		"Le moral bas réduit la défense de la cible et laisse son bouclier à 6")


func _test_damage_carry() -> void:
	var state: Dictionary = battle.begin(
		_army("arcaniste", 1, {"morale": 100}), _army("garde", 10, {"morale": 0}))
	battle.advance(state, 650)
	_expect(_force(state, "defender")["damage_carry"] == 30 * battle.STAT_SCALE
		and battle.report(state)["forces"]["defender"]["survivors"] == 10,
		"Les dégâts inférieurs aux PV d’une unité sont reportés sans créer de perte")
	battle.advance(state, 220)
	_expect(_force(state, "defender")["damage_carry"] == 6 * battle.STAT_SCALE
		and battle.report(state)["forces"]["defender"]["survivors"] == 9,
		"Le quatrième coup sort un garde et conserve les 6 PV excédentaires")

	state = battle.begin(_army("arcaniste", 4, {"morale": 100}),
		{"units": {"garde": 1, "arcaniste": 1}, "context": {"morale": 100}})
	battle.advance(state, 220)
	var sources: Dictionary = battle.report(state)["forces"]["defender"]["sources"]
	_expect(sources["defender"]["survivors"] == {"arcaniste": 1}
		and _force(state, "defender")["damage_carry"] == 19_500,
		"Une frappe sur une armée mixte utilise les PV du type touché")

	state = battle.begin(_army("arcaniste", 4, {"morale": 100, "weapons": [{"flat": {"attack": 2}}]}),
		{"units": {"garde": 2, "arcaniste": 1}, "context": {"morale": 100}})
	battle.advance(state, 220)
	sources = battle.report(state)["forces"]["defender"]["sources"]
	_expect(sources["defender"]["survivors"] == {"garde": 1, "arcaniste": 1}
		and _force(state, "defender")["damage_carry"] == 25_667,
		"Le reste des dégâts atteint le garde suivant avant de passer au type suivant")


func _test_mortality() -> void:
	var victim := _army("garde", 100)
	var artillery := _artillery()
	var state: Dictionary = battle.begin(artillery, victim)
	battle.advance(state, 60)
	_expect(battle.report(state)["forces"]["defender"]["dead"] == 33,
		"Le défenseur touché perd 15 % + 18 points d’efficacité")
	state = battle.begin(victim, artillery)
	battle.advance(state, 60)
	_expect(battle.report(state)["forces"]["attacker"]["dead"] == 48,
		"L’agresseur touché perd 30 % + 18 points d’efficacité")
	artillery["mortality_bonus"] = 100
	state = battle.begin(artillery, victim)
	battle.advance(state, 60)
	_expect(battle.report(state)["forces"]["defender"]["dead"] == 100, "Mortalité plafonnée à 100 %")
	artillery["mortality_bonus"] = 0
	victim["infirmary_reduction"] = 50
	state = battle.begin(artillery, victim)
	battle.advance(state, 60)
	_expect(battle.report(state)["forces"]["defender"]["dead"] == 0
		and battle.report(state)["forces"]["defender"]["wounded"] == 100,
		"L’infirmerie du défenseur réduit la mortalité jusqu’à 0 %")

	var shooters := _army("arbaletrier_scories", 10, {
		"hero": "ombre", "morale": 100, "weapons": [{"flat": {"attack": 1000}}]})
	state = battle.begin(shooters, _army("garde", 100))
	battle.advance(state, 200)
	_expect(battle.report(state)["forces"]["defender"]["dead"] == 31,
		"La passive d’Ombre ajoute 30 % aux 13 points d’efficacité des tireurs (15 + 16,9 = 31,9 % de morts)")


func _test_reinforcements() -> void:
	var defender := _army("garde", 1)
	defender["owner"] = "ville"
	defender["allies"] = ["allie"]
	var state: Dictionary = battle.begin(_artillery(), defender)
	battle.advance(state, 30)
	_expect(battle.reinforce(state, "defender", "ville", {"garde": 2}), "Le propriétaire peut se renforcer")
	_expect(battle.reinforce(state, "defender", "allie", {"garde": 3}), "L’allié peut envoyer des renforts")
	_expect(not battle.reinforce(state, "defender", "intrus", {"garde": 99}), "Un tiers ne peut pas renforcer la défense")
	_expect(not battle.reinforce(state, "defender", "allie", {"inconnu": 2, "garde": 1.5}),
		"Seuls les combattants connus et les effectifs entiers sont admis")
	var forces: Dictionary = battle.report(state)["forces"]
	_expect(forces["defender"]["survivors"] == 6, "Les deux apports rejoignent l’effectif en cours de bataille")
	battle.advance(state, 30)
	var sources: Dictionary = battle.report(state)["forces"]["defender"]["sources"]
	_expect(sources["allie"]["reinforcements"] == {"garde": 3} and sources["allie"]["dead"] == {"garde": 1}
		and sources["allie"]["wounded"] == {"garde": 2}, "Les pertes des renforts conservent leur provenance")
	_expect(sources["ville"]["reinforcements"] == {"garde": 2} and sources["ville"]["wounded"] == {"garde": 3},
		"Les pertes du propriétaire sont comptées à part")

	# Le bouclier renforcé absorbe toute la frappe ; seul Brasier (50 % de 13,2) passe au premier coup.
	state = battle.begin(_army("eclaireur", 1, {"hero": "flamme", "morale": 100}),
		_army("cerf_lanterne", 10, {"morale": 0, "weapons": [{"flat": {"shield": 20}},
			{"conditions": {"unit": "arcaniste"}, "flat": {"hp": -16}},
		]}))
	battle.advance(state, 150)
	battle.reinforce(state, "defender", "defender", {"arcaniste": 1})
	battle.advance(state, 150)
	_expect(battle.report(state)["forces"]["defender"]["survivors"] == 11
		and _force(state, "defender")["damage_carry"] == 6600,
		"Un coup à zéro dégât ne consomme pas le report après l’arrivée de renforts")


func _test_offline_and_save() -> void:
	var attacker := _army("eclaireur", 200, {"hero": "flamme", "morale": 0, "weapons": [{"flat": {"attack": 0.05}}]})
	var defender := _army("cendromancien", 200, {"hero": "givre", "morale": 0})
	var whole: Dictionary = battle.begin(attacker, defender, "lande", 1_800_000_000)
	var stepped := whole.duplicate(true)
	battle.advance(whole, 6 * 3600)
	battle.advance(stepped, 0.125)
	battle.advance(stepped, 146.875)
	stepped = JSON.parse_string(JSON.stringify(stepped))
	for step in range(692):
		battle.advance(stepped, 31)
	battle.advance(stepped, 1)
	_expect(whole["status"] == "active" and _force(whole, "attacker")["hero_activations"] > 1
		and battle.report(whole)["forces"]["defender"]["wounded"] > 0,
		"Le rattrapage traverse des frappes, des actifs et des pertes sur six heures")
	_expect(JSON.parse_string(JSON.stringify(whole)) == JSON.parse_string(JSON.stringify(stepped)),
		"Six heures en une fois égalent les petits pas, y compris après reprise JSON")
	_expect(battle.report(whole)["started_at"] == 1_800_000_000
		and battle.report(whole)["duration_seconds"] == 21_600.0, "Le bilan conserve l’heure de début et la durée")


func _test_hero_charge() -> void:
	# Dix éclaireurs menés par Maëlys : 10 × 12 × 1,10 = 132 d’attaque. Brasier ajoute 50 %, soit 66.
	# Les artilleurs sans moral n’opposent que les 2 points de défense du territoire : 196 dégâts.
	var state: Dictionary = battle.begin(
		_army("eclaireur", 10, {"hero": "flamme", "morale": 100}), _army("artilleur", 60, {"morale": 0}))
	battle.advance(state, 149.999)
	_expect(_force(state, "attacker")["hero_activations"] == 0, "Un actif plein attend la première résolution")
	battle.advance(state, 0.001)
	_expect(_force(state, "attacker")["hero_activations"] == 1 and _force(state, "attacker")["hero_charge"] == 0
		and battle.report(state)["forces"]["defender"]["survivors"] == 53
		and _force(state, "defender")["damage_carry"] == 21 * battle.STAT_SCALE,
		"Brasier se déclenche à la première frappe, ajoute la moitié de l’attaque de la troupe et vide la jauge")
	battle.advance(state, 899.999)
	_expect(_force(state, "attacker")["hero_activations"] == 1, "La jauge de Brasier se recharge en trois tours de base")
	battle.advance(state, 0.001)
	_expect(_force(state, "attacker")["hero_activations"] == 2, "L’actif se redéclenche à sa pleine recharge")
	var small: Dictionary = battle.begin(
		_army("eclaireur", 5, {"hero": "flamme", "morale": 100}), _army("artilleur", 20, {"morale": 0}))
	var large: Dictionary = battle.begin(
		_army("eclaireur", 20, {"hero": "flamme", "morale": 100}), _army("artilleur", 40, {"morale": 0}))
	battle.advance(small, 150)
	battle.advance(large, 150)
	_expect(is_equal_approx(_dealt(large) - 4.0 * _dealt(small), 3.0 * battle.DEFENDER_TERRITORY_DEFENSE),
		"Les dégâts de Brasier suivent la taille de la troupe menée")


func _test_hero_effects() -> void:
	# Orren : chaque garde a 34 × 1,10 × 1,08 PV ; la barrière vaut 15 % des PV des dix gardes.
	# Deux arcanistes frappent 36 − 7,5 de bouclier (6 × 1,25) − 18 de défense = 10,5.
	var state: Dictionary = battle.begin(
		_army("arcaniste", 2, {"morale": 100}), _army("garde", 10, {"morale": 100, "hero": "runes"}))
	battle.advance(state, 220)
	var barrier := roundi(0.15 * 10 * 34.0 * 1.10 * 1.08 * battle.STAT_SCALE)
	_expect(_force(state, "defender")["barrier"] == barrier - 10_500
		and _force(state, "defender")["damage_carry"] == 0, "La passive et la barrière de Runes protègent dès le premier coup")
	# Liora : la troupe de dix cerfs (31 × 1,10 × 1,12 PV chacun) est soignée de 20 % de ses PV.
	# Dix éclaireurs infligent 120 − 2 − 13 = 105 : deux cerfs tombent blessés, il reste 28,6 dégâts partiels.
	state = battle.begin(
		_army("eclaireur", 10, {"morale": 100}), _army("cerf_lanterne", 10, {"morale": 100, "hero": "vie",
			"weapons": [{"flat": {"initiative": -10}}]}))
	battle.advance(state, 150)
	var healed: Dictionary = battle.report(state)["forces"]["defender"]
	_expect(_force(state, "defender")["damage_carry"] == 0 and healed["survivors"] == 9 and healed["wounded"] == 1
		and healed["dead"] == 0, "Sève vive efface les dégâts partiels, puis relève un blessé")
	state = battle.begin(
		_army("eclaireur", 20, {"morale": 100}), _army("cerf_lanterne", 10, {"morale": 0, "hero": "vie",
			"weapons": [{"flat": {"initiative": -10, "hp": -31}}]}))
	battle.advance(state, 150)
	_expect(state["winner"] == "attacker" and battle.report(state)["forces"]["defender"]["survivors"] == 0,
		"Le soin ne relève personne quand la troupe est entièrement tombée")
	# Constance : 30 + 16 points de moral ; deux dragons à 15 × 0,46 × 1,10 contre 8 de défense.
	state = battle.begin(
		_army("dragon_monte", 2, {"morale": 30, "hero": "constance"}), _army("artilleur", 10, {"morale": 100}))
	battle.advance(state, 125)
	_expect(_force(state, "defender")["damage_carry"] == 7180, "Ralliement ajoute 16 points de moral avant le calcul des dégâts")
	# Sans moral fourni, la base de 90 passe à 106 : l’attaque garde 6 % de plus que le plafond de 100.
	state = battle.begin(
		_army("dragon_monte", 2, {"morale": null, "hero": "constance"}), _army("artilleur", 10, {"morale": 100}))
	battle.advance(state, 125)
	_expect(battle.report(state)["forces"]["defender"]["survivors"] == 9 and _force(state, "defender")["damage_carry"] == 1980,
		"Ralliement part du moral de base et le porte au-delà de 100")
	# Sélène : 17 × 1,10 × 1,08 d’attaque, +50 % par la percée ; bouclier ignoré, défense 8 + 2 appliquée.
	state = battle.begin(
		_army("arbaletrier_scories", 1, {"morale": 100, "hero": "ombre"}), _army("garde", 10, {"morale": 50}))
	battle.advance(state, 200)
	_expect(_force(state, "defender")["damage_carry"] == roundi((17.0 * 1.10 * 1.08 * 1.5 - 10.0) * battle.STAT_SCALE),
		"L’actif d’Ombre traverse le bouclier, renforce la frappe et laisse la défense s’appliquer")
	# Agathe : quatre arcanistes frappent 72 − 6 − (16 × 1,20 + 2) = 44,8, dont la grille retient 60 %.
	state = battle.begin(
		_army("arcaniste", 4, {"morale": 100}), _army("garde", 10, {"morale": 100, "hero": "agathe"}))
	battle.advance(state, 220)
	_expect(_force(state, "attacker")["strikes"] == 1 and _force(state, "defender")["damage_carry"] == 17_920,
		"Tour de clef retient 60 % de la prochaine frappe adverse")


func _dealt(state: Dictionary) -> float:
	var defender: Dictionary = battle.report(state)["forces"]["defender"]
	var lost: int = defender["initial"] - defender["survivors"]
	return float(lost * 25 * battle.STAT_SCALE + int(_force(state, "defender")["damage_carry"])) / battle.STAT_SCALE
func _test_end() -> void:
	var state: Dictionary = battle.begin(_artillery(), _army("garde", 2))
	battle.reinforce(state, "defender", "defender", {"garde": 3})
	battle.advance(state, 3600)
	var summary: Dictionary = battle.report(state)
	_expect(summary["status"] == "finished" and summary["winner"] == "attacker"
		and summary["duration_seconds"] == 60.0, "La bataille s’arrête à la frappe décisive")
	for role in summary["forces"]:
		var force: Dictionary = summary["forces"][role]
		_expect(force["dead"] + force["wounded"] + force["survivors"] == force["initial"] + force["reinforcements"],
			"Le bilan de %s conserve chaque combattant engagé" % role)
	battle.advance(state, 300)
	_expect(not battle.reinforce(state, "defender", "defender", {"garde": 1}) and battle.report(state) == summary,
		"La bataille terminée ignore la reprise du temps et les renforts")
	state = battle.begin(_artillery(), _artillery())
	battle.advance(state, 60)
	_expect(state["status"] == "finished" and state["winner"] == "", "Deux frappes simultanées peuvent éliminer les deux camps")
	state = battle.begin(_artillery(), _army("garde", 2, {"weapons": [{"flat": {"hp": -99}}]}))
	_expect(state["winner"] == "attacker" and state["elapsed_ms"] == 0, "Un camp sans combattant valide perd dès le début")


func _army(unit: String, count: int, context: Dictionary = {}) -> Dictionary:
	return {"units": {unit: count}, "context": context}


func _artillery() -> Dictionary:
	return _army("artilleur", 100, {"weapons": [{"flat": {"attack": 1000, "initiative": 44}}]})


func _force(state: Dictionary, role: String) -> Dictionary:
	return state["forces"][role]


func _arcanist_damage(morale: int, target_morale: int) -> float:
	var state: Dictionary = battle.begin(
		_army("arcaniste", 2, {"morale": morale}), _army("garde", 10, {"morale": target_morale}))
	battle.advance(state, 220)
	return float(_force(state, "defender")["damage_carry"]) / battle.STAT_SCALE


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — " + message)


# Le rythme selon la taille ne change que la durée réelle d’un tour : mêmes frappes,
# même vainqueur, mêmes pertes que l’ancien rythme de 300 s pour une même rencontre.
# Armées de masse (P2) : effectifs en soldats, compagnie de 10 ; le tour dure
# 12 s × (soldats / 90)^0,75, avec un plafond pour les plus grandes armées.
func _test_rhythm_by_size() -> void:
	var encounters := [
		[{"units": {"garde": 50}}, {"units": {"garde": 40}}, 1, 2],
		[{"units": {"garde": 50}, "context": {"hero": "flamme"}}, {"units": {"tirailleur": 30, "fusilier": 10}}, 0, 2],
		[{"units": {"garde": 200}}, {"units": {"garde": 200}}, 5, 15],
		[{"units": {"garde": 200}, "context": {"hero": "runes"}}, {"units": {"legionnaire_cendres": 200}}, 1, 15],
		[{"units": {"garde": 1000}}, {"units": {"garde": 1000}}, 15, 60],
		[{"units": {"garde": 1000}, "context": {"hero": "flamme"}}, {"units": {"fusilier": 1000}}, 5, 60],
		[{"units": {"garde": 10_000}}, {"units": {"garde": 10_000}}, 90, 360],
		[{"units": {"garde": 30_000}, "context": {"hero": "flamme"}}, {"units": {"fusilier": 30_000}}, 90, 480],
	]
	for spec: Array in encounters:
		var old: Dictionary = battle.begin(spec[0], spec[1], "plaine", 1_800_000_000, COMPANY)
		var paced: Dictionary = battle.begin(spec[0], spec[1], "plaine", 1_800_000_000, COMPANY)
		battle.pace_by_size(paced)
		battle.advance(old, 30 * 86_400)
		# Le rythme propre se suit sur l’horloge réelle, seconde après seconde convertie.
		var real_ms := 0
		while paced["status"] == "active" and real_ms < 30 * 86_400_000:
			real_ms += 7_000
			battle.advance(paced, (battle.engine_ms_at(paced, real_ms) - int(paced["elapsed_ms"])) / 1000.0)
		var before: Dictionary = battle.report(old)
		var after: Dictionary = battle.report(paced)
		var place := "%s contre %s" % [_total(spec[0]["units"]), _total(spec[1]["units"])]
		_expect(after["winner"] == before["winner"] and after["forces"] == before["forces"]
			and paced["elapsed_ms"] == old["elapsed_ms"],
			"Même vainqueur et mêmes pertes qu’au rythme de 300 s · " + place)
		var minutes: float = after["duration_seconds"] / 60.0
		_expect(minutes >= spec[2] and minutes <= spec[3],
			"%s dure %.1f min, attendu entre %s et %s min" % [place, minutes, spec[2], spec[3]])
	_expect(battle.turn_seconds_for(90) == 12 and battle.turn_seconds_for(2_000) >= 100
		and battle.turn_seconds_for(2_000) <= 150 and battle.turn_seconds_for(20_000) >= 600
		and battle.turn_seconds_for(20_000) <= 750 and battle.turn_seconds_for(10) == battle.MIN_TURN_SECONDS
		and battle.turn_seconds_for(100_000_000) == battle.MAX_TURN_SECONDS,
		"Le tour dure 12 s à 50 contre 40, deux minutes vers 1 000 contre 1 000 et onze minutes vers 10 000 contre 10 000")
	# Une bataille enregistrée avant le rythme selon la taille garde son tour de 300 s.
	var legacy: Dictionary = battle.begin({"units": {"garde": 5}}, {"units": {"garde": 4}}, "", 1_800_000_000)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(legacy))
	saved.erase("company")
	_expect(battle.valid_saved_state(saved) and not saved.has("turn_ms") and battle.turn_ms(saved) == battle.BASE_TURN_MS
		and battle.engine_ms_at(saved, 60_000) == 60_000 and battle.company(saved) == 1,
		"Une bataille en cours d’une ancienne sauvegarde garde son rythme et sa compagnie d’un combattant")
	var paced: Dictionary = battle.begin({"units": {"garde": 50}}, {"units": {"garde": 40}}, "", 1_800_000_000, COMPANY)
	battle.pace_by_size(paced)
	var reloaded: Dictionary = JSON.parse_string(JSON.stringify(paced))
	_expect(battle.valid_saved_state(reloaded) and battle.turn_ms(reloaded) == 12_000 and battle.company(reloaded) == COMPANY,
		"Le rythme et la compagnie d’une bataille en cours sont enregistrés avec elle")
	reloaded["turn_ms"] = 0
	_expect(not battle.valid_saved_state(reloaded), "Un rythme nul est refusé au chargement")
	reloaded["turn_ms"] = 7_200_000
	_expect(battle.valid_saved_state(reloaded), "Un tour de deux heures d’avant P2 reste lisible au chargement")
	reloaded["company"] = 0
	_expect(not battle.valid_saved_state(reloaded), "Une compagnie nulle est refusée au chargement")


# Armées de masse (P2) : à effectifs ×10 et compagnie de 10, une bataille de milliers contre
# milliers garde le vainqueur de l’ancienne échelle (pertes ×10 à l’arrondi près) et se joue en
# quelques heures, jamais en jours.
func _test_mass_battles() -> void:
	var encounters := [
		[{"garde": 5}, {"garde": 4}, ""],
		[{"garde": 5}, {"fusilier": 4, "tirailleur": 1}, "flamme"],
		[{"garde": 5}, {"fusilier": 4, "tirailleur": 1}, ""],
		[{"garde": 20}, {"garde": 20}, ""],
		[{"garde": 20}, {"legionnaire_cendres": 20}, "runes"],
		[{"garde": 60}, {"fusilier": 50}, ""],
		[{"garde": 100}, {"fusilier": 100}, "flamme"],
		[{"eclaireur": 6}, {"cerf_lanterne": 2}, "flamme"],
		[{"garde": 300}, {"garde": 300}, ""],
		[{"garde": 3000}, {"fusilier": 3000}, "flamme"],
	]
	for spec: Array in encounters:
		var small: Dictionary = battle.begin({"units": spec[0], "context": {"hero": spec[2]}}, {"units": spec[1]}, "plaine", 1_800_000_000)
		var large: Dictionary = battle.begin({"units": _times(spec[0], COMPANY), "context": {"hero": spec[2]}},
			{"units": _times(spec[1], COMPANY)}, "plaine", 1_800_000_000, COMPANY)
		battle.pace_by_size(large)
		battle.advance(small, 30 * 86_400)
		battle.advance(large, 30 * 86_400)
		var before: Dictionary = battle.report(small)
		var after: Dictionary = battle.report(large)
		var place := "%s soldats contre %s" % [_total(_times(spec[0], COMPANY)), _total(_times(spec[1], COMPANY))]
		_expect(before["status"] == "finished" and after["winner"] == before["winner"],
			"Même vainqueur qu’à l’ancienne échelle · " + place)
		for role: String in ["attacker", "defender"]:
			var gap := absi(int(after["forces"][role]["survivors"]) - COMPANY * int(before["forces"][role]["survivors"]))
			_expect(gap <= COMPANY * maxi(2, _total(spec[0]) / 10), "Survivants à l’échelle ×10 · %s · %s" % [place, role])
		_expect(battle.real_seconds(large) <= 8 * 3600, "%s : la bataille dure au plus quelques heures (%.1f h)" % [
			place, battle.real_seconds(large) / 3600.0])
	# Des dizaines de milliers : plusieurs heures, pas des jours.
	var army: Dictionary = battle.begin({"units": {"garde": 25_000, "arcaniste": 5_000}, "context": {"hero": "flamme"}},
		{"units": {"fusilier": 20_000, "tirailleur": 8_000, "artilleur": 2_000}}, "colline", 1_800_000_000, COMPANY)
	battle.pace_by_size(army)
	battle.advance(army, 30 * 86_400)
	var hours: float = battle.real_seconds(army) / 3600.0
	_expect(army["status"] == "finished" and hours >= 1.0 and hours <= 12.0,
		"30 000 contre 30 000 : %.1f h de bataille, entre 1 h et 12 h" % hours)
	# Deux capitales développées peuvent engager chacune 60 000 soldats.
	var force := {"units": {"garde": 60_000}}
	army = battle.begin(force, force, "plaine", 1_800_000_000, COMPANY)
	battle.pace_by_size(army)
	battle.advance(army, 30 * 86_400)
	hours = battle.real_seconds(army) / 3600.0
	_expect(army["status"] == "finished" and hours >= 1.0 and hours <= 8.0,
		"60 000 contre 60 000 : %.1f h de bataille, entre 1 h et 8 h" % hours)


func _times(units: Dictionary, factor: int) -> Dictionary:
	var result := {}
	for unit: String in units:
		result[unit] = int(units[unit]) * factor
	return result


func _total(units: Dictionary) -> int:
	var count := 0
	for value in units.values():
		count += int(value)
	return count
