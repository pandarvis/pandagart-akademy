extends RefCounted
## L’état de guerre entre nations (diplomacy.gd), règles de Kévin du 2026-12-07 : déclaration libre et
## préavis de 12 h, deux camps (rejoindre le camp opposé, jamais les deux), relation ami / ennemi / neutre
## et territoire ami, paix séparée (chacun pour soi, fin de guerre quand un camp est vide), capitulation
## et tribut (versé puis arrêté au bout de la durée, aucune ressource négative), renforts d’un allié de
## camp côté assaillant, paix des cités du jeu, migration d’une campagne au rythme de siège.
## Joué par tests/war_map_test.gd (suite de vérification).

const World = preload("res://scripts/world.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const WarMap = preload("res://scripts/war_map.gd")
const Siege = preload("res://scripts/war_siege.gd")
const Battle = preload("res://scripts/battle_engine.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const Commerce = preload("res://scripts/commerce.gd")
const Council = preload("res://scripts/bot_council.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const START := 1_800_000_000
const HOUR := 3600
const DAY := 86_400
const NOTICE := Diplomacy.NOTICE_SECONDS
## Géographie historique : Pandagart en 0:0, Lunargent en 2:2.
const CLAIRVAL := "-3:0"
const CENDRECIME := "2:-2"
const REGAIN := "-12:10"
const SILEX := "16:-14"

var failures := 0


func run() -> int:
	_camps()
	_separate_peace()
	_capitulation_and_tribute()
	_capital_siege()
	_camp_reinforcements()
	_bot_peace()
	_subsidies()
	_paid_recruitment_age()
	_bot_subsidies()
	_migration()
	return failures


func _subsidies() -> void:
	var atlas := Territory.new_map(START, true)
	var worlds := {"1": World.new(START), "2": World.new(START)}
	worlds["1"].resources["ecus"] = 20_000.0
	worlds["2"].resources["ecus"] = 0.0
	var order := func(args: Array) -> Dictionary:
		return Actions.perform(worlds["1"], "subside", args)
	# Le jeu solo n’a pas accès à la réserve de l’autre siège.
	_expect(not order.call(["don", "2", "", 300])["ok"], "Subsides · le solo refuse un destinataire absent")
	var perform := func(args: Array) -> Dictionary:
		return Diplomacy.perform_subsidy(atlas, worlds, "1", args)
	_expect(perform.call(["don", "2", "", 300])["ok"] and worlds["1"].resources["ecus"] == 19_700
		and worlds["2"].resources["ecus"] == 300, "Subsides · le don crédite immédiatement l’autre cité")
	_expect(not perform.call(["don", "2", "", -100])["ok"] and not perform.call(["don", "2", "", 1.5])["ok"]
		and not perform.call(["don", "2", "", 20_000])["ok"] and worlds["1"].resources["ecus"] == 19_700,
		"Subsides · une somme invalide ou trop élevée ne change aucune réserve")
	var quote := func(bot: String, purpose: String, foe := "") -> Dictionary:
		return Diplomacy.subsidy_quote(atlas, "1", bot, purpose, foe)
	Diplomacy.declare(atlas, "1", REGAIN, START)
	Diplomacy.declare(atlas, CENDRECIME, "1", START)
	var war: Dictionary = quote.call(SILEX, "guerre", REGAIN)
	var pacific_war: Dictionary = quote.call(CLAIRVAL, "guerre", REGAIN)
	_expect(war["ok"] and int(war["price"]) < int(pacific_war["price"]), "Subsides · l’Aube demande plus pour entrer en guerre")
	_expect(perform.call(["guerre", SILEX, REGAIN, war["price"]])["ok"]
		and Diplomacy.relation(atlas, "1", SILEX, START) == Diplomacy.FRIEND
		and Diplomacy.effective_at(atlas, SILEX, REGAIN) == START + 12 * HOUR,
		"Subsides · Silexbourg rejoint le camp du payeur avec son propre préavis de 12 h")
	var price: int = quote.call(REGAIN, "paix")["price"]
	_expect(price > int(quote.call(CENDRECIME, "paix")["price"]), "Subsides · les Cendres demandent moins pour la paix")
	var before: float = worlds["1"].resources["ecus"]
	var refused: Dictionary = perform.call(["paix", REGAIN, "", price - 1])
	_expect(not refused["ok"] and not refused["message"].is_empty() and worlds["1"].resources["ecus"] == before
		and Diplomacy.opposed(atlas, "1", REGAIN), "Subsides · prix périmé, refus expliqué sans débit")
	_expect(perform.call(["paix", REGAIN, "", price])["ok"] and not Diplomacy.opposed(atlas, "1", REGAIN)
		and Diplomacy.opposed(atlas, SILEX, REGAIN) and Commerce.treasury(atlas, REGAIN) == price,
		"Subsides · la paix payée fait sortir le payeur seul et crédite la cité du jeu")
	before = worlds["1"].resources["ecus"]
	refused = perform.call(["guerre", CENDRECIME, REGAIN, 100])
	_expect(not refused["ok"] and not refused["message"].is_empty() and worlds["1"].resources["ecus"] == before,
		"Subsides · pas d’entrée dans une guerre dont le payeur ne fait pas partie")
	Diplomacy.declare(atlas, "1", CENDRECIME, START)
	Diplomacy.set_plan(atlas, CENDRECIME, "1", START + HOUR)
	refused = perform.call(["paix", CENDRECIME, "", 500])
	_expect(not refused["ok"] and "attaque" in refused["message"] and worlds["1"].resources["ecus"] == before,
		"Subsides · une attaque prévue bloque l’accord de paix et le débit")
	worlds["2"].resources["ecus"] = worlds["2"].storage_capacity("ecus")
	_expect(not perform.call(["don", "2", "", 1])["ok"] and worlds["1"].resources["ecus"] == before,
		"Subsides · l’entrepôt plein refuse le don entier")


func _bot_subsidies() -> void:
	for ally: String in ["1", CLAIRVAL]:
		var atlas := Territory.new_map(START, true)
		var worlds := {"1": World.new(START), "2": World.new(START)}
		worlds["1"].resources["ecus"] = 0.0
		Diplomacy.declare(atlas, SILEX, REGAIN, START)
		Diplomacy.declare(atlas, ally, REGAIN, START)
		var treasuries: Dictionary = Commerce.ensure(atlas)["treasuries"]
		treasuries[SILEX] = 20_000
		Bots.Mind.note(atlas, SILEX, ally, "aid", START)
		var choices := Council.options(atlas, worlds, SILEX, {}, START + NOTICE)
		_expect(choices.any(func(row: Dictionary) -> bool: return row["kind"] == "gift" and row["target"] == ally),
			"Subsides · une nation aidée envisage de rendre le don à %s" % ally)
		for day in 20:
			var before := Commerce.treasury(atlas, SILEX)
			Council.decide(atlas, worlds, {}, SILEX, {}, START + NOTICE + day * DAY)
			if Commerce.treasury(atlas, SILEX) < before:
				break
		var gained: float = worlds["1"].resources["ecus"] if ally == "1" else Commerce.treasury(atlas, ally)
		_expect(treasuries[SILEX] == 19_700 and gained == 300,
			"Subsides · un don en retour, destiné à l’allié %s" % ally)


func _camps() -> void:
	var atlas := Territory.new_map(START, true)
	_expect(Diplomacy.relation(atlas, "1", CLAIRVAL, START) == Diplomacy.NEUTRAL
		and Diplomacy.relation(atlas, "1", "2", START) == Diplomacy.NEUTRAL, "Camps · par défaut, tout le monde est en paix")
	var declared := Diplomacy.declare(atlas, "1", CLAIRVAL, START)
	_expect(declared["ok"] and not declared["joined"] and int(declared["effective_at"]) == START + NOTICE,
		"Camps · Pandagart déclare la guerre à Clairval sans l’accord de personne, effet dans 12 h")
	_expect(Diplomacy.relation(atlas, "1", CLAIRVAL, START + NOTICE - 1) == Diplomacy.NEUTRAL
		and Diplomacy.declared(atlas, "1", CLAIRVAL, START + NOTICE - 1)
		and Diplomacy.relation(atlas, "1", CLAIRVAL, START + NOTICE) == Diplomacy.ENEMY,
		"Camps · pendant le préavis les deux nations restent neutres, puis ennemies")
	_expect(not WarMap.attack_blocker(atlas, "1", CLAIRVAL, START + NOTICE - 1).is_empty()
		and WarMap.attack_blocker(atlas, "1", CLAIRVAL, START + NOTICE).is_empty()
		and WarMap.attack_blocker(atlas, "1", "2:0", START).is_empty(),
		"Camps · l’attaque est refusée avant la fin du préavis, permise après ; un repaire s’attaque toujours")
	var joined := Diplomacy.declare(atlas, "2", CLAIRVAL, START + HOUR)
	_expect(joined["ok"] and joined["joined"] and joined["diplomacy_war"] == declared["diplomacy_war"]
		and Diplomacy.relation(atlas, "2", "1", START + HOUR) == Diplomacy.FRIEND,
		"Camps · déclarer la guerre à une nation déjà en guerre, c’est rejoindre le camp opposé")
	_expect(Diplomacy.relation(atlas, "2", CLAIRVAL, START + NOTICE) == Diplomacy.NEUTRAL
		and Diplomacy.relation(atlas, "2", CLAIRVAL, START + HOUR + NOTICE) == Diplomacy.ENEMY,
		"Camps · la nation qui rejoint une guerre a son propre préavis")
	var against := Diplomacy.declare(atlas, CENDRECIME, "1", START + 2 * HOUR)
	var later := START + 2 * HOUR + NOTICE
	_expect(against["joined"] and Diplomacy.relation(atlas, CENDRECIME, "2", later) == Diplomacy.ENEMY
		and Diplomacy.relation(atlas, CENDRECIME, CLAIRVAL, later) == Diplomacy.FRIEND,
		"Camps · Cendrecime, en déclarant la guerre à Pandagart, devient l’ennemie de tout son camp")
	_expect(not Diplomacy.declare(atlas, "2", "1", later)["ok"] and not Diplomacy.declare(atlas, CLAIRVAL, CENDRECIME, later)["ok"]
		and not Diplomacy.declare(atlas, "2", CENDRECIME, later)["ok"],
		"Camps · on ne déclare la guerre ni à un allié de camp ni deux fois au même ennemi")
	var war: Dictionary = atlas[Diplomacy.KEY]["wars"][declared["diplomacy_war"]]
	_expect(Diplomacy.side_of(war, "a") == ["1", "2"] and Diplomacy.side_of(war, "b") == [CLAIRVAL, CENDRECIME]
		and Diplomacy.leader_of(war, "a") == "1" and Diplomacy.leader_of(war, "b") == CLAIRVAL,
		"Camps · une guerre a deux camps et un chef par camp ; personne n’est dans les deux")
	var silex := Diplomacy.declare(atlas, SILEX, "2", later)
	_expect(silex["joined"] and not Diplomacy.declare(atlas, SILEX, CLAIRVAL, later)["ok"],
		"Camps · une nation d’un camp ne peut pas passer dans l’autre camp de la même guerre")
	var capital_1: String = atlas["seats"]["1"]["capital"]
	_expect(Diplomacy.friendly_territory(atlas, "2", capital_1, later) and Diplomacy.friendly_territory(atlas, "1", capital_1, later)
		and not Diplomacy.friendly_territory(atlas, "2", CLAIRVAL, later) and not Diplomacy.friendly_territory(atlas, "1", "2:0", later),
		"Camps · territoire ami : le sien et celui des nations de son camp, jamais celui de l’ennemi")
	var reloaded: Dictionary = JSON.parse_string(JSON.stringify(atlas))
	_expect(Territory.valid_map(reloaded, ["1", "2"]), "Camps · l’état de guerre se sauvegarde avec la carte")
	Diplomacy.normalize(reloaded)
	_expect(Diplomacy.relation(reloaded, CENDRECIME, "2", later) == Diplomacy.ENEMY
		and Diplomacy.effective_at(reloaded, "2", CLAIRVAL) == START + HOUR + NOTICE, "Camps · l’état relu est identique")


func _separate_peace() -> void:
	var atlas := Territory.new_map(START, true)
	var worlds := {"1": World.new(START), "2": World.new(START)}
	Diplomacy.declare(atlas, "1", REGAIN, START - NOTICE)
	Diplomacy.declare(atlas, "2", REGAIN, START - NOTICE)
	_expect(Diplomacy.propose_peace(atlas, "2", REGAIN, START)["ok"] and not Diplomacy.offer_from(atlas, REGAIN, "2").is_empty()
		and not Diplomacy.propose_peace(atlas, "2", REGAIN, START)["ok"], "Paix · Lunargent propose la paix à Haut-Regain (une seule offre)")
	_expect(not Diplomacy.accept_peace(atlas, "1", "2", START)["ok"], "Paix · seule la nation visée peut accepter")
	_expect(Diplomacy.accept_peace(atlas, REGAIN, "2", START)["ok"], "Paix · Haut-Regain accepte")
	_expect(Diplomacy.wars_of(atlas, "2").is_empty() and Diplomacy.relation(atlas, "2", REGAIN, START) == Diplomacy.NEUTRAL
		and Diplomacy.at_war(atlas, "1", REGAIN, START) and Diplomacy.relation(atlas, "2", "1", START) == Diplomacy.NEUTRAL,
		"Paix · paix séparée : Lunargent quitte la guerre, Pandagart continue")
	_expect(WarMap.perform(atlas, worlds, "1", ["paix", REGAIN])["ok"] and Diplomacy.at_war(atlas, "1", REGAIN, START),
		"Paix · Haut-Regain, belliqueuse et sans défaite, laisse l’offre en attente")
	_expect(not WarMap.perform(atlas, worlds, "2", ["accepter", REGAIN])["ok"], "Paix · pas d’offre, pas d’accord")
	_expect(WarMap.perform(atlas, worlds, "1", ["declarer", CLAIRVAL])["ok"]
		and WarMap.perform(atlas, worlds, "1", ["paix", CLAIRVAL])["ok"] and not Diplomacy.opposed(atlas, "1", CLAIRVAL),
		"Paix · Clairval, pacifique, accepte aussitôt la paix : la guerre se termine, un camp est vide")
	_expect(Diplomacy.last_peace(atlas, CLAIRVAL).get("reason") == "paix", "Paix · la fin de guerre est gardée pour la Chronique")
	_expect(worlds["1"].chronicle.any(func(entry: Dictionary) -> bool: return entry["title"] == "Déclaration de guerre"),
		"Paix · la déclaration est inscrite dans la Chronique")


func _capitulation_and_tribute() -> void:
	var atlas := Territory.new_map(START, true)
	var worlds := {"1": World.new(START), "2": World.new(START)}
	for seat: String in worlds:
		worlds[seat].levels["academie"] = 5
	Commerce.ensure(atlas)
	Commerce.open_bot_route(atlas, CENDRECIME, CLAIRVAL, START - NOTICE - HOUR)
	Commerce.open_bot_route(atlas, CLAIRVAL, CENDRECIME, START - NOTICE - HOUR)
	Diplomacy.declare(atlas, "1", CLAIRVAL, START - NOTICE)
	Diplomacy.declare(atlas, "2", CLAIRVAL, START - NOTICE)
	Diplomacy.declare(atlas, CENDRECIME, "1", START - NOTICE)
	var income := Diplomacy.daily_income(atlas, worlds, CENDRECIME)
	_expect(income > 0.0, "Tribut · Cendrecime a des rentrées d’écus (%.0f par jour)" % income)
	var alone := Diplomacy.capitulate(atlas, worlds, CENDRECIME, "1", START)
	_expect(alone == [CENDRECIME] and not Diplomacy.opposed(atlas, CENDRECIME, "1") and Diplomacy.at_war(atlas, "1", CLAIRVAL, START),
		"Capitulation · la capitale d’un simple membre tombe : il capitule seul, la guerre continue")
	var tributes := Diplomacy.tributes_of(atlas, CENDRECIME)
	_expect(tributes.size() == 1 and tributes[0]["receivers"] == ["1", "2"]
		and int(tributes[0]["total"]) == roundi(Diplomacy.TRIBUTE_SHARE * income * Diplomacy.TRIBUTE_DAYS)
		and int(tributes[0]["left"]) == Diplomacy.TRIBUTE_DAYS,
		"Tribut · %d %% des rentrées d’écus pendant %d jours, partagés entre les vainqueurs" % [roundi(Diplomacy.TRIBUTE_SHARE * 100), Diplomacy.TRIBUTE_DAYS])
	var leader := Diplomacy.capitulate(atlas, worlds, CLAIRVAL, "2", START)
	_expect(leader == [CLAIRVAL] and Diplomacy.wars_of(atlas, "1").is_empty() and Diplomacy.wars_of(atlas, "2").is_empty(),
		"Capitulation · la capitale du chef de camp tombe : la guerre se termine")
	_expect(atlas["kingdoms"].has(CLAIRVAL) and atlas["kingdoms"].has(CENDRECIME), "Capitulation · personne ne perd sa cité")
	var treasuries: Dictionary = Commerce.ensure(atlas)["treasuries"]
	treasuries[CENDRECIME] = 1_000_000
	treasuries[CLAIRVAL] = 3
	for seat: String in worlds:
		worlds[seat].resources["ecus"] = 0.0
	var owed := int(tributes[0]["total"])
	var from_clairval := 0 if Diplomacy.tributes_of(atlas, CLAIRVAL).is_empty() else mini(3, int(Diplomacy.tributes_of(atlas, CLAIRVAL)[0]["total"]))
	var events := {"1": [], "2": []}
	Diplomacy.advance(atlas, worlds, START + DAY - 1, events)
	_expect(is_zero_approx(worlds["1"].resources["ecus"]), "Tribut · rien n’est versé avant le premier jour")
	Diplomacy.advance(atlas, worlds, START + DAY, events)
	var first := ceili(float(owed) / Diplomacy.TRIBUTE_DAYS)
	_expect(Commerce.treasury(atlas, CENDRECIME) == 1_000_000 - first and Commerce.treasury(atlas, CLAIRVAL) == 0
		and int(Diplomacy.tributes_of(atlas, CENDRECIME)[0]["left"]) == Diplomacy.TRIBUTE_DAYS - 1,
		"Tribut · un versement par jour ; Clairval ne verse que ce qu’elle a (jamais de trésor négatif)")
	_expect(events["1"].any(func(entry: Dictionary) -> bool: return entry["title"].begins_with("Tribut reçu")),
		"Tribut · chaque versement est annoncé aux vainqueurs")
	for seat: String in worlds:
		var announced := 0
		for entry: Dictionary in events[seat]:
			if entry["title"].begins_with("Tribut reçu"):
				announced += int(entry["detail"].get_slice(" ", 0))
		_expect(announced == int(worlds[seat].resources["ecus"]),
			"Tribut · la Chronique annonce le crédit de ce siège après partage")
	Diplomacy.advance(atlas, worlds, START + Diplomacy.TRIBUTE_DAYS * DAY, events)
	var received: float = worlds["1"].resources["ecus"] + worlds["2"].resources["ecus"]
	_expect(Diplomacy.tributes_of(atlas, CENDRECIME).is_empty() and Diplomacy.tributes_of(atlas, CLAIRVAL).is_empty()
		and Commerce.treasury(atlas, CENDRECIME) == 1_000_000 - owed and is_equal_approx(received, owed + from_clairval),
		"Tribut · tout est versé en %d jours, puis le tribut s’arrête" % Diplomacy.TRIBUTE_DAYS)
	Diplomacy.advance(atlas, worlds, START + (Diplomacy.TRIBUTE_DAYS + 3) * DAY, events)
	_expect(is_equal_approx(worlds["1"].resources["ecus"] + worlds["2"].resources["ecus"], received)
		and Commerce.treasury(atlas, CENDRECIME) == 1_000_000 - owed, "Tribut · plus rien après la durée")
	for seat: String in worlds:
		for resource: String in worlds[seat].resources:
			_expect(float(worlds[seat].resources[resource]) >= 0.0, "Tribut · aucune ressource négative (%s)" % resource)
	for capital: String in treasuries:
		_expect(int(treasuries[capital]) >= 0, "Tribut · aucun trésor négatif")


## Une vraie bataille contre une capitale : la victoire fait capituler la nation, sans prise de la cité.
func _capital_siege() -> void:
	var world := World.new(START)
	var atlas := Territory.map_state(world)
	Strategy.ensure(world)
	world.strategy_data["units"]["garde"] = 3_000
	world.resources["vivres"] = 50_000_000.0
	world.strategy_data["heroes"]["runes"] = true
	Strategy.select_hero(world, "runes")
	Diplomacy.declare(atlas, "1", CLAIRVAL, START - NOTICE)
	var order := Actions.perform(world, "guerre", ["envoyer", CLAIRVAL, {"garde": 3_000}])
	_expect(order.get("ok", false), "Capitulation · une armée part vers la capitale de Clairval")
	if not order.get("ok", false):
		return
	var war: Dictionary = {}
	for hour in range(1, 72):
		Actions.advance(world, START + hour * HOUR)
		war = Territory.state(world)["wars"][order["war_id"]]
		if not war["result"].is_empty():
			break
	_expect(war.get("result", {}).get("outcome") == "victory" and war["result"].get("capitulation") == [CLAIRVAL]
		and war["result"].get("ownership_change", {}).is_empty(), "Capitulation · la victoire sur la capitale fait capituler Clairval")
	_expect(atlas["kingdoms"].has(CLAIRVAL) and not atlas["tiles"].has(CLAIRVAL) and Diplomacy.wars_of(atlas, "1").is_empty(),
		"Capitulation · la guerre se termine et Clairval garde sa cité")
	_expect(world.chronicle.any(func(entry: Dictionary) -> bool: return String(entry["title"]).begins_with("Capitulation")),
		"Capitulation · la Chronique l’annonce")


## Renforts d’un allié de camp côté assaillant : Lunargent, du camp de Pandagart et en guerre effective
## contre Cendrecime, entre dans la bataille de Pandagart.
func _camp_reinforcements() -> void:
	var atlas := Territory.new_map(START, true)
	var lead := World.new(START)
	var ally := World.new(START)
	var worlds := {"1": lead, "2": ally}
	for city: World in [lead, ally]:
		Strategy.ensure(city)
		city.strategy_data["units"]["garde"] = 200
		city.resources["vivres"] = 50_000_000.0
		city.strategy_data["heroes"]["runes"] = true
		Strategy.select_hero(city, "runes")
	atlas["bot_tiles"]["2:0"] = CENDRECIME
	Diplomacy.declare(atlas, "1", CENDRECIME, START - NOTICE)
	var order := WarMap.perform(atlas, worlds, "1", ["envoyer", "2:0", {"garde": 100}])
	_expect(order["ok"], "Renforts · Pandagart attaque une case de Cendrecime")
	if not order["ok"]:
		return
	var id: String = order["war_id"]
	_expect(not WarMap.perform(atlas, worlds, "2", ["renfort", id, {"garde": 50}])["ok"],
		"Renforts · une nation hors du camp ne peut pas entrer dans la bataille")
	Diplomacy.declare(atlas, "2", CENDRECIME, START - NOTICE)
	var reinforcement := WarMap.perform(atlas, worlds, "2", ["renfort", id, {"garde": 50}])
	_expect(reinforcement["ok"] and atlas["wars"][id]["state"]["reinforcements"][0]["side"] == "attacker"
		and Strategy.army(ally)["garde"] == 150, "Renforts · Lunargent, du même camp et en guerre, envoie des renforts à l’attaque")
	Actions.advance_map(worlds, int(order["arrival_at"]) + 12 * HOUR, atlas)
	var view: Dictionary = WarMap.seat_view(atlas, "2")[id]
	var sources: Dictionary = view["battle"].get("forces", {}).get("attacker", {}).get("sources", {})
	_expect(sources.get("2", {}).get("reinforcements") == {"garde": 50} and sources.has("1"),
		"Renforts · les renforts de l’allié de camp combattent avec l’assaillant, attribués à part")
	var survivors := int(sources.get("2", {}).get("survivors", {}).get("garde", 0))
	_expect(view["status"] == "finished" and Strategy.army(ally)["garde"] == 150 + survivors,
		"Renforts · les survivants de l’allié rentrent chez lui")


func _bot_peace() -> void:
	var atlas := Territory.new_map(START, true, Territory.Map.HISTORIC, 92)
	var worlds := {"1": World.new(START), "2": World.new(START)}
	Diplomacy.declare(atlas, "1", REGAIN, START - NOTICE)
	WarMap.perform(atlas, worlds, "1", ["paix", REGAIN])
	var events := {"1": [], "2": []}
	var early := START + (Diplomacy.BOT_PEACE_QUIET_DAYS - 1) * DAY
	var late := early + DAY
	var earlier_choices := Council.options(atlas, worlds, REGAIN, {}, early)
	var later_choices := Council.options(atlas, worlds, REGAIN, {}, late)
	var accepts := func(row: Dictionary) -> bool: return row["kind"] == "accept"
	_expect(later_choices.filter(accepts)[0]["score"] > earlier_choices.filter(accepts)[0]["score"],
		"Paix des bots · le calme prolongé rend l’acceptation plus probable")
	Council.decide(atlas, worlds, events, REGAIN, {}, late)
	_expect(not Diplomacy.opposed(atlas, "1", REGAIN), "Paix des bots · Haut-Regain accepte au conseil")
	Diplomacy.declare(atlas, "1", REGAIN, START + 10 * DAY)
	Diplomacy.note_battle(atlas, REGAIN, "1", "1", START + 11 * DAY)
	for day in range(11, 18):
		Council.decide(atlas, worlds, events, REGAIN, {}, START + day * DAY)
		if not Diplomacy.offer_from(atlas, "1", REGAIN).is_empty():
			break
	_expect(not Diplomacy.offer_from(atlas, "1", REGAIN).is_empty(), "Paix des bots · après une défaite nette, Haut-Regain propose la paix")
	_expect(WarMap.perform(atlas, worlds, "1", ["accepter", REGAIN])["ok"] and not Diplomacy.opposed(atlas, "1", REGAIN),
		"Paix des bots · Pandagart accepte et Haut-Regain quitte la guerre")


## Une sauvegarde d’avant la guerre : un raid au rythme de siège (×24) en plein combat devient une
## bataille au rythme normal, avec ses pertes, et reçoit sa guerre déjà effective. Aucune troupe perdue.
func _migration() -> void:
	var atlas := Territory.new_map(START, true)
	var defender := World.new(START)
	var worlds := {"1": defender, "2": World.new(START)}
	Strategy.ensure(defender)
	defender.strategy_data["units"]["garde"] = 300
	defender.resources["vivres"] = 50_000_000.0
	atlas["bot_tiles"]["2:1"] = CENDRECIME
	atlas["tiles"]["1:1"] = {"city": "0:0", "building": "ferme", "level": 1}
	Diplomacy.declare(atlas, CENDRECIME, "1", START - NOTICE)
	var tiles := WarMap._battlefield(atlas, "1:1")
	var army := {"owner": CENDRECIME, "home_city": CENDRECIME, "units": {"garde": 200}}
	var trip := WarMap._trip(tiles, atlas, "2:1", "1:1", army, START)
	var state := WarMap._begin_campaign(tiles, [trip], START)
	atlas["wars"] = {"1": {"target": "1:1", "enemy": "1", "lead": CENDRECIME, "invited": "", "state": state, "finished_at": 0}}
	atlas["next_war_id"] = 2
	var arrival := WarMap._arrival(trip)
	Actions.advance_map(worlds, arrival + 30, atlas)
	_expect(state["status"] == "besieging", "Migration · le raid assiège la ferme")
	if state["status"] != "besieging":
		return
	# Ancienne sauvegarde : rythme de siège ×24, sans état diplomatique.
	var battle: Dictionary = state["battle"]
	battle.erase("turn_ms")
	state.erase("size_rhythm")
	state.erase("zone_after_ms")
	state["battle_time_factor"] = 24
	state["siege_elapsed_ms"] = int(battle["elapsed_ms"]) * 24
	state["battle_limit_ms"] = 72 * HOUR * 1000
	atlas.erase(Diplomacy.KEY)
	var legacy: Dictionary = JSON.parse_string(JSON.stringify(atlas))
	_expect(Territory.valid_map(legacy, ["1", "2"]), "Migration · l’ancienne carte reste valide")
	var before := Battle.report(legacy["wars"]["1"]["state"]["battle"])
	WarMap.migrate(legacy)
	var converted: Dictionary = legacy["wars"]["1"]["state"]
	_expect(converted.get("size_rhythm", false) and not converted.has("battle_time_factor")
		and int(converted["battle"].get("turn_ms", 0)) <= Battle.MAX_TURN_SECONDS * 1000
		and int(converted["battle_limit_ms"]) < 72 * HOUR * 1000,
		"Migration · le siège passe au rythme normal des batailles")
	var after := Battle.report(converted["battle"])
	_expect(after["forces"]["attacker"]["survivors"] == before["forces"]["attacker"]["survivors"]
		and after["forces"]["defender"]["survivors"] == before["forces"]["defender"]["survivors"],
		"Migration · aucune troupe n’est perdue à la conversion")
	_expect(Diplomacy.at_war(legacy, CENDRECIME, "1", arrival), "Migration · le raid en cours reçoit sa guerre, déjà effective")
	_expect(Territory.valid_map(legacy, ["1", "2"]), "Migration · la carte convertie est valide")
	Actions.advance_map(worlds, arrival + 6 * HOUR, legacy)
	_expect(converted["status"] == "finished", "Migration · la bataille convertie se termine en quelques heures")
	for resource: String in defender.resources:
		_expect(float(defender.resources[resource]) >= 0.0, "Migration · aucune ressource négative (%s)" % resource)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — " + message)


func _paid_recruitment_age() -> void:
	var atlas := Territory.new_map(START, true)
	var worlds := {"1": World.new(START), "2": World.new(START)}
	worlds["1"].resources["ecus"] = 20_000
	worlds["2"].levels["academie"] = 2
	Bots.observe_players(atlas, worlds)
	Diplomacy.declare(atlas, "1", "2", START)
	var quote := Diplomacy.subsidy_quote(atlas, "1", REGAIN, "guerre", "2")
	var order := ["guerre", REGAIN, "2", quote.get("price", 0)]
	_expect(not Diplomacy.perform_subsidy(atlas, worlds, "1", order)["ok"] and worlds["1"].resources["ecus"] == 20_000,
		"Un subside ne peut tourner une cité humaine contre un siège protégé")
	worlds["2"].levels["academie"] = 3
	_expect(Diplomacy.perform_subsidy(atlas, worlds, "1", order)["ok"] and Diplomacy.opposed(atlas, REGAIN, "2"),
		"Le subside tient compte de l’Académie III dès la fin du chantier")
