extends SceneTree

var combat: Script
var failures := 0


func _initialize() -> void:
	if not ResourceLoader.exists("res://scripts/combat.gd"):
		printerr("Combat indisponible : aucun affrontement ne peut commencer.")
		quit(1)
		return
	combat = load("res://scripts/combat.gd")
	_test_announced_intents()
	_test_hero_rituals()
	_test_unit_roles()
	_test_battle_results()
	_test_tower_strategy()
	_test_save_round_trip()
	if failures == 0:
		print("OK — intentions, ordres, cinq rituels, unités, victoire, défaite et reprise du combat")
	quit(failures)


func _test_announced_intents() -> void:
	var attack: Dictionary = combat.begin("foret", "flamme", {})
	_expect(combat.state_valid(attack) and attack["turn"] == 1, "Un combat commence au tour 1 avec un état valide")
	_expect(not attack["incoming"].is_empty() and attack["incoming_damage"] > 0, "Les dégâts à venir sont annoncés")
	var defense := attack.duplicate(true)
	var feint := attack.duplicate(true)
	_expect(combat.play(attack, "assaut") and combat.play(defense, "garde"), "Assaut et garde sont disponibles dès le début")
	_expect(attack["enemy_hp"] < defense["enemy_hp"] and attack["player_hp"] < defense["player_hp"], "La garde échange des dégâts infligés contre de la protection")
	_expect(attack["turn"] == 2 and attack["incoming_kind"] == "charge", "La prochaine intention s’affiche après un ordre")
	combat.play(feint, "assaut")
	var previous_hp: int = feint["player_hp"]
	combat.play(feint, "feinte")
	_expect(feint["player_hp"] == previous_hp, "Une feinte interrompt la charge annoncée")
	var armored_assault := feint.duplicate(true)
	_expect(feint["incoming_armor"] > 0, "La brume annonce son armure")
	combat.play(armored_assault, "assaut")
	combat.play(feint, "feinte")
	_expect(feint["enemy_hp"] < armored_assault["enemy_hp"], "La feinte traverse l’armure de la brume")


func _test_hero_rituals() -> void:
	var fire: Dictionary = combat.begin("foret", "flamme", {})
	var assault := fire.duplicate(true)
	combat.play(fire, "rituel")
	combat.play(assault, "assaut")
	_expect(fire["enemy_hp"] < assault["enemy_hp"], "La flamme inflige un pic de dégâts")
	var cooldown := fire.duplicate(true)
	_expect(not combat.can_play(fire, "rituel") and not combat.play(fire, "rituel") and fire == cooldown, "Le rituel indisponible ne consomme aucun tour")
	combat.play(fire, "feinte")
	_expect(not combat.can_play(fire, "rituel"), "Le rituel attend un deuxième tour")
	combat.play(fire, "feinte")
	_expect(combat.can_play(fire, "rituel"), "Le rituel est prêt après deux autres ordres")

	var runes: Dictionary = combat.begin("foret", "runes", {})
	combat.play(runes, "rituel")
	_expect(runes["player_hp"] == runes["player_max_hp"] and runes["barrier"] > 0, "Les runes bloquent l’attaque et conservent un bouclier pour le tour suivant")
	combat.play(runes, "assaut")
	_expect(runes["barrier"] == 0 and runes["player_hp"] < runes["player_max_hp"], "Le bouclier restant absorbe une partie de l’attaque suivante")

	var life: Dictionary = combat.begin("foret", "vie", {})
	combat.play(life, "assaut")
	combat.play(life, "feinte")
	var injured_hp: int = life["player_hp"]
	combat.play(life, "rituel")
	_expect(life["player_hp"] > injured_hp and life["player_hp"] <= life["player_max_hp"], "La vie soigne sans dépasser les PV max")

	var frost: Dictionary = combat.begin("foret", "givre", {})
	combat.play(frost, "rituel")
	_expect(frost["player_hp"] == frost["player_max_hp"] and frost["enemy_hp"] < frost["enemy_max_hp"], "Le givre interrompt aussi une attaque ordinaire")

	var shadow: Dictionary = combat.begin("tour", "ombre", {})
	combat.play(shadow, "assaut")
	var normal := shadow.duplicate(true)
	combat.play(normal, "assaut")
	combat.play(shadow, "rituel")
	_expect(shadow["enemy_hp"] < normal["enemy_hp"] - 12, "L’ombre exploite une cible en armure")


func _test_unit_roles() -> void:
	var leader: Dictionary = combat.begin("foret", "flamme", {})
	var guards: Dictionary = combat.begin("foret", "flamme", {"garde": 2})
	_expect(guards["player_max_hp"] > leader["player_max_hp"], "Les gardes renforcent les PV du groupe")
	var scholars: Dictionary = combat.begin("foret", "flamme", {"arcaniste": 2})
	var scouts: Dictionary = combat.begin("foret", "flamme", {"eclaireur": 2})
	combat.play(scholars, "rituel")
	combat.play(leader, "rituel")
	_expect(scholars["enemy_hp"] < leader["enemy_hp"], "Les arcanistes renforcent le rituel du héros")
	combat.play(scouts, "rituel")
	combat.play(scouts, "feinte")
	combat.play(leader, "feinte")
	_expect(scouts["enemy_hp"] < leader["enemy_hp"], "Les éclaireurs renforcent la feinte")


func _test_battle_results() -> void:
	var victory: Dictionary = combat.begin("foret", "flamme", {})
	_expect(victory["reward"].is_empty(), "Un combat en cours n’accorde aucun butin")
	for order in ["rituel", "feinte", "feinte", "assaut", "rituel"]:
		combat.play(victory, order)
	_expect(victory["status"] == "victory" and victory["enemy_hp"] == 0 and victory["player_hp"] > 0, "Des ordres adaptés remportent le combat sans renforts")
	_expect(victory["reward"].get("cristaux", 0) > 0 and combat.state_valid(victory), "La victoire accorde le butin prévu")
	var defeat: Dictionary = combat.begin("foret", "flamme", {})
	for round_index in range(5):
		combat.play(defeat, "assaut")
	_expect(defeat["status"] == "defeat" and defeat["player_hp"] == 0, "Ignorer les intentions peut mener à une défaite")
	_expect(defeat["reward"].is_empty() and combat.state_valid(defeat), "Une défaite n’accorde aucun butin")
	var result := victory.duplicate(true)
	_expect(not combat.play(victory, "assaut") and victory == result, "Un combat terminé reste immuable")


func _test_tower_strategy() -> void:
	var army := {"garde": 2, "arcaniste": 1, "eclaireur": 1}
	var guarded: Dictionary = combat.begin("tour", "flamme", army)
	var unguarded := guarded.duplicate(true)
	for order in ["rituel", "feinte", "feinte"]:
		combat.play(guarded, order)
		combat.play(unguarded, order)
	for order in ["garde", "rituel", "garde", "feinte", "garde", "rituel"]:
		combat.play(guarded, order)
	for order in ["assaut", "rituel", "garde", "feinte", "garde", "rituel"]:
		combat.play(unguarded, order)
	_expect(guarded["status"] == "victory" and guarded["reward"].get("bois", 0) > 0, "Une petite équipe remporte la tour en gardant face au marteau")
	_expect(unguarded["status"] == "defeat", "Une frappe imprudente face au marteau coûte la victoire")


func _test_save_round_trip() -> void:
	var battle: Dictionary = combat.begin("tour", "runes", {"garde": 2, "arcaniste": 1, "eclaireur": 1})
	combat.play(battle, "rituel")
	var restored: Dictionary = JSON.parse_string(JSON.stringify(battle))
	_expect(combat.state_valid(restored), "Un combat actif peut être rechargé depuis le JSON")
	combat.play(battle, "feinte")
	combat.play(restored, "feinte")
	_expect(JSON.parse_string(JSON.stringify(restored)) == JSON.parse_string(JSON.stringify(battle)), "Reprendre un combat conserve ses dégâts, son bouclier et son délai de rituel")
	var damaged := restored.duplicate(true)
	damaged["player_hp"] = "cassé"
	_expect(not combat.state_valid(damaged) and not combat.play(damaged, "assaut"), "Un état corrompu est rejeté sans jouer de tour")
	damaged = restored.duplicate(true)
	damaged["incoming_damage"] = damaged["incoming_damage"] - 1
	_expect(not combat.state_valid(damaged), "Une intention altérée est rejetée")
	var unplayed := restored.duplicate(true)
	_expect(not combat.play(restored, "inconnu") and restored == unplayed, "Un ordre inconnu ne modifie pas le combat")
	_expect(combat.begin("inconnu", "flamme", {}).is_empty() and combat.begin("foret", "inconnu", {}).is_empty(), "Un site ou un héros inconnu ne peut commencer un combat")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — " + message)
