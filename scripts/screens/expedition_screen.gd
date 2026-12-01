extends "res://scripts/screens/screen.gd"

const Strategy = preload("res://scripts/strategy.gd")
const Format = preload("res://scripts/ui_format.gd")


var selected_expedition := "foret"
var _deployment := {}


func visit_lanterns() -> void:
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
	if context.battle.has_battle():
		context.battle.refresh()
		context.campaigns.add_link()
		return
	context.shell.heading("Expéditions", "")
	context.campaigns.add_link()
	context.shell.add_job("expédition", "Patrouille des mages en cours")
	var selector := Ui.row(7)
	context.shell.options.add_child(selector)
	for id in World.EXPEDITIONS:
		var caption := "Les Lanternes" if id == "foret" else "Tour du Voile"
		var tab := Ui.button(caption, id == selected_expedition)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		selector.add_child(tab)
		tab.pressed.connect(select_expedition.bind(id))

	var id := selected_expedition
	var spec: Dictionary = World.EXPEDITIONS[id]
	var detail: String = Strategy.ENCOUNTERS[id].get("description", spec["description"])
	context.shell.entry(spec["name"], detail, "expéditions")
	add_battle_entry(id)


func add_battle_entry(site: String) -> void:
	var world := game_world
	var encounter: Dictionary = Strategy.ENCOUNTERS[site]
	var hero := Strategy.selected_hero(world)
	var parent: VBoxContainer = context.shell.options
	context.shell.entry(encounter["enemy"], context.battle.unit_list(encounter["units"]), "expéditions")
	parent.add_child(Ui.label("Butin · " + Format.cost(world.expedition_reward(site)), 14, Ui.MOSS, false, true))
	parent.add_child(Ui.rule())
	parent.add_child(Ui.label("Votre armée", 27, Ui.TEXT, true))
	context.heroes.add_hero_choice(parent, "Choisir un héros" if hero.is_empty() else "Changer de héros", true)
	var selection := Strategy.army(world)
	for id in selection:
		if int(selection[id]) > 0:
			var maximum := int(selection[id])
			selection[id] = mini(int(_deployment.get(id, maximum)), maximum)
			_deployment_row(parent, selection, id, maximum)
	var blocker := func() -> String:
		var message := Strategy.battle_blocker(game_world, site)
		if message.is_empty() and not selection.values().any(func(count: int) -> bool: return count > 0):
			return "Choisissez au moins une unité."
		return message
	context.shell.priced_action(parent, "Engager le combat", world.expedition_cost(site), 0,
		["start_battle", site, selection], blocker, "")


func _deployment_row(parent: Container, selection: Dictionary, id: String, maximum: int) -> void:
	var row := Ui.row(5)
	parent.add_child(row)
	var title := Ui.label(Strategy.UNITS[id]["name"], 15, Ui.TEXT, false, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var less := Ui.button("−")
	less.name = "Retirer_" + id
	less.accessibility_name = "Retirer une unité · " + title.text
	row.add_child(less)
	var count := Ui.label("", 15, Ui.GOLD)
	count.custom_minimum_size.x = 32
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(count)
	var more := Ui.button("+")
	more.accessibility_name = "Ajouter une unité · " + title.text
	row.add_child(more)
	var adjust := func(change: int) -> void:
		var chosen := clampi(int(selection[id]) + change, 0, maximum)
		selection[id] = chosen
		_deployment[id] = chosen
		count.text = "%s / %s" % [chosen, maximum]
		less.disabled = chosen == 0
		more.disabled = chosen == maximum
		context.shell.refresh_live()
	less.pressed.connect(adjust.bind(-1))
	more.pressed.connect(adjust.bind(1))
	count.text = "%s / %s" % [selection[id], maximum]
	less.disabled = selection[id] == 0
	more.disabled = selection[id] == maximum
