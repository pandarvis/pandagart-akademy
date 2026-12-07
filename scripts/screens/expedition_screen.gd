extends "res://scripts/screens/screen.gd"

const Strategy = preload("res://scripts/strategy.gd")
const Format = preload("res://scripts/ui_format.gd")
const FirstSteps = preload("res://scripts/first_steps.gd")
const Map = preload("res://scripts/territory_map.gd")
const TAB_NAMES := {"foret": "Les Lanternes", "tour": "Tour du Voile", "pillards": "Pillards"}


var selected_expedition := "foret"
var _deployment := {}


func visit_lanterns() -> void:
	context.battle.close_last_result()
	context.navigate("expéditions")
	context._resource_open = ""
	context.campaigns.clear_view()
	selected_expedition = "foret"
	context._feedback = ""
	context.render(false)


func select_expedition(id: String) -> void:
	selected_expedition = id
	context._feedback = ""
	context.render(true)


func refresh() -> void:
	if context.campaigns.opened:
		context.campaigns.refresh()
		return
	if context.battle.show_last_result():
		return
	if context.battle.has_battle():
		context.battle.refresh()
		context.campaigns.add_link()
		return
	context.shell.heading("Expéditions", "", "Destination", Ui.NAV_EMBLEMS["expéditions"])
	context.campaigns.add_link()
	if game_world.jobs.has("expédition"):
		var patrol: Dictionary = game_world.jobs["expédition"]
		context.shell.show_progress(context.shell.options, "Patrouille des mages en cours", patrol["start"], patrol["end"])
	# Les pillards des premières minutes ne figurent ici que tant qu’ils campent.
	var destinations: Array = World.EXPEDITIONS.keys().filter(func(site: String) -> bool:
		return site != Strategy.PILLAGERS or FirstSteps.threatening(game_world))
	if selected_expedition not in destinations:
		selected_expedition = destinations[0]
	var labels: Array = destinations.map(func(site: String) -> String: return TAB_NAMES[site])
	context.shell.options.add_child(Fiche.tabs(labels,
		destinations.find(selected_expedition), func(index: int) -> void: select_expedition(destinations[index])))

	var id := selected_expedition
	var spec: Dictionary = World.EXPEDITIONS[id]
	var detail: String = Strategy.ENCOUNTERS[id].get("description", spec["description"])
	var entry: VBoxContainer = context.shell.entry(spec["name"], detail, "expéditions")
	if id == Strategy.PILLAGERS:
		entry.add_child(Fiche.words(Map.title(Strategy.pillagers(game_world)["tile"]), "caption", Fiche.SECONDARY))
	add_battle_entry(id)


## Ouvre le combat contre les pillards (depuis leur case sur la carte).
func visit_pillagers() -> void:
	context.battle.close_last_result()
	context.navigate("expéditions")
	context._resource_open = ""
	context.campaigns.clear_view()
	selected_expedition = Strategy.PILLAGERS
	context._feedback = ""
	context.render(false)


func add_battle_entry(site: String) -> void:
	var world := game_world
	var encounter: Dictionary = Strategy.ENCOUNTERS[site]
	var hero := Strategy.selected_hero(world)
	var parent: VBoxContainer = context.shell.options
	context.shell.entry(encounter["enemy"], context.battle.unit_list(encounter["units"]), "expéditions")
	parent.add_child(Fiche.rule())
	parent.add_child(Fiche.words("Votre armée", "section"))
	context.heroes.add_hero_choice(parent, "Choisir un héros" if hero.is_empty() else "Changer de héros", true)
	if site == Strategy.PILLAGERS and hero == FirstSteps.HERO:
		parent.add_child(Fiche.words(FirstSteps.HERO_TIP, "caption", Fiche.SECONDARY))
	var selection := {}
	var available := Strategy.garrison(world)
	for id: String in available:
		_deployment_row(parent, selection, id, available[id])
	parent.add_child(Fiche.fact("Durée maximale du combat", "%s tours · plus courts pour une petite troupe" % Strategy.BATTLE_LIMIT_TURNS))
	var price := world.expedition_cost(site)
	var loot := Fiche.words("", "caption", Fiche.GREEN)
	parent.add_child(loot)
	loot.minimum_size_changed.connect(context.shell.queue_sheet_fit)
	context.live_updates.append(_update_loot.bind(loot, site))
	var blocker := func() -> String:
		var message := Strategy.battle_blocker(game_world, site)
		if not message.is_empty():
			return message
		if selection.is_empty():
			return "Choisissez au moins une unité."
		var missing := Format.missing_cost(price, game_world.resources)
		return "" if missing.is_empty() else "Il manque " + Format.cost(missing)
	context.shell.priced_action(parent, "Engager le combat", price, 0,
		["start_battle", site, selection], blocker, "")


func _update_loot(label: Label, site: String) -> void:
	if site == Strategy.PILLAGERS:
		var prize := " et ".join(Format.cost(game_world.expedition_loot(site)).rsplit(" · ", true, 1))
		label.text = "Butin si vous gagnez · %s. Aucun crédit de butin n’est réservé." % prize
		return
	var count: int = game_world._expedition_credits()["count"]
	if count == 0:
		label.text = "Départ sans butin. Votre prochain crédit arrive dans %s." % Format.duration(game_world.expedition_reward_wait())
	else:
		var loot := " et ".join(Format.cost(game_world.expedition_loot(site)).rsplit(" · ", true, 1))
		label.text = "Butin si vous gagnez · %s. Crédits de butin : %s/%s. Un crédit est réservé au départ et rendu si vous ne gagnez pas." % [
			loot, count, World.EXPEDITION_CREDIT_LIMIT]


func _deployment_row(parent: Container, selection: Dictionary, id: String, maximum: int) -> void:
	var row := Ui.row(5)
	parent.add_child(row)
	var title := Fiche.words(Strategy.UNITS[id]["name"])
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	# Armées de masse (P2) : un pas adapté à la réserve (army_units.gd).
	var step := Strategy.ArmyUnits.picker_step(maximum)
	var less := Fiche.button("−")
	less.name = "Retirer_" + id
	less.accessibility_name = "Retirer %s · %s" % [Format.soldiers(step), title.text]
	row.add_child(less)
	var count := Fiche.words("", "body", Fiche.GREEN)
	count.custom_minimum_size.x = 32
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(count)
	var more := Fiche.button("+")
	more.accessibility_name = "Ajouter %s · %s" % [Format.soldiers(step), title.text]
	row.add_child(more)
	var adjust := func(change: int) -> void:
		var previous := mini(int(_deployment.get(id, maximum)), maximum)
		var chosen := clampi(previous + change, 0, maximum)
		if chosen > 0:
			selection[id] = chosen
		else:
			selection.erase(id)
		count.text = "%s / %s" % [Format.troops(chosen), Format.troops(maximum)]
		less.disabled = chosen == 0
		more.disabled = chosen == maximum
		if change != 0:
			_deployment[id] = chosen
			context.shell.refresh_live()
	less.pressed.connect(adjust.bind(-step))
	more.pressed.connect(adjust.bind(step))
	adjust.call(0)
