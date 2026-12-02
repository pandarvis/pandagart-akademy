extends "res://scripts/screens/screen.gd"

const TechCatalog = preload("res://scripts/tech_catalog.gd")
const Format = preload("res://scripts/ui_format.gd")

var production: Dictionary
var net: Dictionary


func update_rates() -> void:
	production = game_world.production_rates(true)
	net = production.duplicate()
	net["vivres"] -= game_world.population * World.FOOD_PER_RESIDENT


func stock_text(id: String) -> String:
	var amount: float = game_world.resources[id]
	var stock := Format.decimal(amount) if TechCatalog.ESSENCES.has(id) else Format.number(amount)
	return "%s / %s" % [stock, Format.number(game_world.storage_capacity(id))]


func refresh(id: String) -> void:
	context.shell.sheet_title.text = context.shell._stock_buttons[id].text
	var line := Ui.row(12)
	context.shell.options.add_child(line)
	line.add_child(Ui.texture_icon(Ui.RESOURCE_EMBLEMS[id], 26))
	var stock := Ui.label("", 16, Ui.TEXT)
	stock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(stock)
	var gain := Ui.stack(1)
	line.add_child(gain)
	var flow := Ui.label("", 19, Ui.MOSS)
	flow.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gain.add_child(flow)
	gain.add_child(Ui.label("Solde net par heure", 12, Ui.MUTED))
	var autonomy := Ui.label("", 14, Ui.ALERT)
	var base := Ui.label("", 14, Ui.TEXT)
	var city_bonus := Ui.label("", 14, Ui.MUTED, false, true)
	var terrain_bonus := Ui.label("", 14, Ui.MUTED, false, true)
	for label in [autonomy, base, city_bonus, terrain_bonus]:
		context.shell.options.add_child(label)
	var consumption: Label
	if id == "vivres":
		consumption = Ui.label("", 14, Ui.MUTED)
		context.shell.options.add_child(consumption)
		var unit := "unité" if World.FOOD_PER_RESIDENT == 1 else "unités"
		context.shell.options.add_child(Ui.label("%s %s de vivres par habitant et par heure." % [World.FOOD_PER_RESIDENT, unit],
			13, Ui.MUTED, false, true))
	context.live_updates.append(func() -> void:
		var rate: float = net[id]
		stock.text = stock_text(id)
		stock.add_theme_color_override("font_color", Ui.ALERT if rate < 0.0 else Ui.TEXT)
		flow.text = "%s/h" % Format.signed(rate)
		flow.add_theme_color_override("font_color", Ui.ALERT if rate < 0.0 else (Ui.MOSS if rate > 0.0 else Ui.TEXT))
		autonomy.text = Format.depletion(game_world.resources[id], rate)
		autonomy.visible = rate < 0.0
		var local: float = game_world.production_rates()[id]
		var unmodified := local / float(game_world.production_multipliers().get(id, 1.0))
		base.text = "Base · %s/h" % Format.signed(unmodified)
		city_bonus.text = "Bonus des recherches et bâtiments · %s/h" % Format.signed(local - unmodified)
		terrain_bonus.text = "Bonus des terrains · %s/h" % Format.signed(float(production[id]) - local)
		if consumption != null:
			consumption.text = "Consommation · %s/h" % Format.signed(rate - float(production[id])))
	if id in ["bois", "herbes"]:
		var visit := Ui.button("Voir la futaie" if id == "bois" else "Voir la serre lunaire")
		context.shell.options.add_child(visit)
		visit.pressed.connect(context.city.visit_site.bind("futaie" if id == "bois" else "serre"))
