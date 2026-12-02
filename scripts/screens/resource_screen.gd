extends "res://scripts/screens/screen.gd"

const TechCatalog = preload("res://scripts/tech_catalog.gd")
const Format = preload("res://scripts/ui_format.gd")

var production: Dictionary
var net: Dictionary


func update_rates() -> void:
	production = game_world.production_rates(true)
	net = production.duplicate()
	net["vivres"] -= game_world.population * World.FOOD_PER_RESIDENT


func amount_text(id: String) -> String:
	var amount: float = game_world.resources[id]
	return Format.decimal(amount) if TechCatalog.ESSENCES.has(id) else Format.number(amount)


func build_detail(panel: Container, id: String, close: Callable) -> Callable:
	var body := Ui.stack(4)
	panel.add_child(body)
	var line := Ui.row(7)
	body.add_child(line)
	line.add_child(Ui.texture_icon(Ui.RESOURCE_EMBLEMS[id], 26))
	var title := Ui.label(game_world.resource_name(id), 20, Ui.TEXT, true, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(title)
	context.tutorial.add_context_help(line, "resource")
	var dismiss := Ui.button("✕")
	dismiss.custom_minimum_size = Vector2(44, 44)
	dismiss.accessibility_name = "Fermer le détail de la réserve"
	dismiss.pressed.connect(close)
	line.add_child(dismiss)
	var balance := Ui.row(8)
	body.add_child(balance)
	var stock := Ui.label("", 15, Ui.TEXT, false, true)
	stock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	balance.add_child(stock)
	var gain := Ui.stack(0)
	balance.add_child(gain)
	var flow := Ui.label("", 18, Ui.MOSS)
	flow.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gain.add_child(flow)
	gain.add_child(Ui.label("Solde net par heure", 12, Ui.MUTED))
	var autonomy := Ui.label("", 14, Ui.ALERT)
	var base := Ui.label("", 14, Ui.TEXT)
	var city_bonus := Ui.label("", 14, Ui.MUTED, false, true)
	var terrain_bonus := Ui.label("", 14, Ui.MUTED, false, true)
	for label in [autonomy, base, city_bonus, terrain_bonus]:
		body.add_child(label)
	var consumption: Label
	if id == "vivres":
		consumption = Ui.label("", 14, Ui.MUTED)
		body.add_child(consumption)
	if id in ["bois", "herbes"]:
		var visit := Ui.button("Voir la futaie" if id == "bois" else "Voir la serre lunaire")
		body.add_child(visit)
		visit.pressed.connect(func() -> void:
			close.call()
			context.city.visit_site("futaie" if id == "bois" else "serre"))
	return func() -> void:
		var rate: float = net[id]
		stock.text = "%s / %s" % [amount_text(id), Format.number(game_world.storage_capacity(id))]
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
			consumption.text = "Consommation · %s/h" % Format.signed(rate - float(production[id]))
