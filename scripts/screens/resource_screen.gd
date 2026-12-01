extends "res://scripts/screens/screen.gd"

const TechCatalog = preload("res://scripts/tech_catalog.gd")
const Format = preload("res://scripts/ui_format.gd")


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
	gain.add_child(Ui.label("Production", 12, Ui.MUTED))
	context.live_updates.append(func() -> void:
		var essence := TechCatalog.ESSENCES.has(id)
		var amount: float = game_world.resources[id]
		stock.text = "%s en réserve" % (Format.decimal(amount) if essence else Format.number(amount))
		var rate: float = _resource_rates()[id]
		var output := Format.decimal(rate) if essence else Format.number(rate, true)
		flow.text = "%s%s/h" % ["" if id == "vivres" and rate == 0.0 else "+", output])
	if id in ["bois", "herbes"]:
		var visit := Ui.button("Voir la futaie" if id == "bois" else "Voir la serre lunaire")
		context.shell.options.add_child(visit)
		visit.pressed.connect(context.city.visit_site.bind("futaie" if id == "bois" else "serre"))


func _resource_rates() -> Dictionary:
	var rates := game_world.production_rates()
	var territorial_rates = Territory.yield_rates(game_world, Territory.seat_view(context.territory_map(), context.territory_seat()))
	for resource in territorial_rates:
		rates[resource] += territorial_rates[resource]
	return rates
