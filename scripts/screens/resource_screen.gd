extends "res://scripts/screens/screen.gd"

const TechCatalog = preload("res://scripts/tech_catalog.gd")
const Format = preload("res://scripts/ui_format.gd")
const Strategy = preload("res://scripts/strategy.gd")

var production: Dictionary
var net: Dictionary


func update_rates() -> void:
	production = game_world.production_rates(true)
	net = production.duplicate()
	net["vivres"] -= game_world.food_consumption_per_hour()
	net["ecus"] -= game_world.daily_pay() / 24.0


func amount_text(id: String) -> String:
	var amount: float = game_world.resources[id]
	if id == "vivres":
		return Format.grouped(floori(amount + 0.000001))
	if TechCatalog.ESSENCES.has(id):
		return Format.decimal(amount) if amount < 10000.0 else ("%.3f" % amount).rstrip("0").trim_suffix(".").replace(".", ",")
	return str(floori(amount + 0.000001))


func compact_amount(amount: float) -> String:
	var divisor := 1000.0
	for suffix in ["k", "M", "Md", "T"]:
		var scaled := amount / divisor
		if absf(scaled) < 999.5 or suffix == "T":
			var rounded := roundf(scaled * 10) / 10 if absf(scaled) < 100.0 else roundf(scaled)
			return Format.decimal(rounded) + " " + suffix
		divisor *= 1000.0
	return Format.number(amount)


func available_troops() -> int:
	var total := 0
	for count: int in Strategy.garrison(game_world).values():
		total += count
	return total


func trained_heroes() -> int:
	var total := 0
	for id in Strategy.HEROES:
		if game_world.strategy_data["heroes"].get(id, false):
			total += 1
	return total


func build_detail(panel: Container, id: String, close: Callable) -> Callable:
	if id in ["essences", "troupes"]:
		return _build_group(panel, id, close)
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
	dismiss.name = "FermerReserve"
	dismiss.custom_minimum_size = Vector2.ONE * context.shell._points(44)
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
	var fill := ProgressBar.new()
	fill.name = "RemplissageReserve"
	fill.show_percentage = false
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.add_theme_stylebox_override("background", Ui.box(Color("#2e4545"), Ui.EDGE, 3))
	fill.add_theme_stylebox_override("fill", Ui.box(Color("#d4af69"), Color.TRANSPARENT, 3))
	fill.custom_minimum_size.y = 7
	body.add_child(fill)
	var opening_stock := floori(game_world.resources[id])
	var change := Ui.label("", 13, Ui.MOSS)
	change.hide()
	body.add_child(change)
	var autonomy := Ui.label("", 14, Ui.ALERT)
	var base := Ui.label("", 14, Ui.TEXT)
	var city_bonus := Ui.label("", 14, Ui.MUTED, false, true)
	var terrain_bonus := Ui.label("", 14, Ui.MUTED, false, true)
	for label in [autonomy, base, city_bonus, terrain_bonus]:
		body.add_child(label)
	var fields := World.CAPITAL_FIELDS_FOOD_PER_HOUR if id == "vivres" else 0
	if fields > 0:
		body.add_child(Ui.label("Champs de la capitale : %s/h" % Format.signed(fields), 14, Ui.TEXT))
	var consumption: Label
	if id in ["vivres", "ecus"]:
		consumption = Ui.label("", 14, Ui.MUTED)
		body.add_child(consumption)
	if id in ["bois", "herbes"]:
		var visit := Ui.button("Voir le camp de bûcherons" if id == "bois" else "Voir la serre lunaire")
		body.add_child(visit)
		visit.pressed.connect(func() -> void:
			close.call()
			context.city.visit_site("futaie" if id == "bois" else "serre"))
	return func() -> void:
		var rate: float = net[id]
		stock.text = "%s / %s" % [amount_text(id), Format.number(game_world.storage_capacity(id))]
		fill.max_value = maxf(1, game_world.storage_capacity(id))
		fill.accessibility_name = "Stock · " + stock.text
		var difference := floori(game_world.resources[id]) - opening_stock
		change.visible = difference != 0
		if change.visible:
			change.text = Format.signed(difference) + " depuis l’ouverture"
			change.add_theme_color_override("font_color", Ui.MOSS if difference > 0 else Ui.ALERT)
		Ui.Motion.gauge(fill, game_world.resources[id], 0.0 if Ui.Motion.power_saving() else Ui.Motion.GAUGE)
		flow.text = "%s/h" % Format.signed(rate)
		flow.add_theme_color_override("font_color", Ui.ALERT if rate < 0.0 else (Ui.MOSS if rate > 0.0 else Ui.TEXT))
		autonomy.text = Format.depletion(game_world.resources[id], rate)
		autonomy.visible = rate < 0.0
		var local: float = game_world.production_rates()[id]
		var unmodified := (local - fields) / float(game_world.production_multipliers().get(id, 1.0))
		base.text = "Base · %s/h" % Format.signed(unmodified)
		city_bonus.text = "Bonus des recherches et bâtiments · %s/h" % Format.signed(local - fields - unmodified)
		terrain_bonus.text = "Bonus des terrains · %s/h" % Format.signed(float(production[id]) - local)
		if consumption != null:
			consumption.text = Format.payroll(game_world.daily_pay()) if id == "ecus" \
				else "Consommation · %s/h" % Format.signed(rate - float(production[id]))


func _build_group(panel: Container, id: String, close: Callable) -> Callable:
	var essences := id == "essences"
	var body := Ui.stack(0)
	panel.add_child(body)
	var header := Ui.row(4)
	body.add_child(header)
	var title := Ui.label("Essences" if essences else "Troupes disponibles", 17, Ui.TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title)
	var dismiss := Ui.button("✕")
	var touch: float = context.shell._points(44)
	dismiss.custom_minimum_size = Vector2.ONE * touch
	dismiss.accessibility_name = "Fermer le détail"
	dismiss.pressed.connect(close)
	header.add_child(dismiss)
	var values := {}
	var empty := Ui.label("Aucune troupe disponible", 14, Ui.MUTED)
	body.add_child(empty)
	for key in (TechCatalog.ESSENCES if essences else Strategy.UNITS):
		var line := Ui.row(8)
		line.custom_minimum_size.y = touch
		body.add_child(line)
		if essences:
			var button := Ui.button(game_world.resource_name(key))
			button.custom_minimum_size.y = touch
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.icon = Ui.RESOURCE_EMBLEMS[key]
			button.add_theme_constant_override("icon_max_width", 16)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.pressed.connect(context.shell.select_reserve.bind(key, false))
			line.add_child(button)
			var value := Ui.label("", 14, Ui.GOLD)
			value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			button.add_child(value)
			value.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
			value.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			value.offset_right = -8
			values[key] = value
		else:
			var name_label := Ui.label(Strategy.UNITS[key]["name"], 14, Ui.TEXT)
			name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(name_label)
			var value := Ui.label("", 15, Ui.GOLD)
			value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			line.add_child(value)
			values[key] = value
	return func() -> void:
		var garrison := {} if essences else Strategy.garrison(game_world)
		empty.visible = not essences and garrison.is_empty()
		for key in values:
			var value: Label = values[key]
			if essences:
				var exact := amount_text(key)
				value.text = exact + " ›"
				value.get_parent().accessibility_name = "%s, %s" % [game_world.resource_name(key), exact]
			else:
				value.text = Format.number(garrison.get(key, 0))
				value.get_parent().visible = int(garrison.get(key, 0)) > 0
