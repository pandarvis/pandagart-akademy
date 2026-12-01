extends "res://scripts/screens/screen.gd"

const Catalog = preload("res://scripts/army_catalog.gd")
const BONUSES := {"attack": "Attaque", "defense": "Défense", "shield": "Bouclier", "initiative": "Initiative"}
const TARGETS := {"ligne": "Unités de ligne", "tireur": "Tireurs", "magique": "Unités magiques"}
const Format = preload("res://scripts/ui_format.gd")


func tab(parent: Container, title: String, active: bool, action: Callable) -> void:
	var button := Ui.button(title, active)
	button.add_theme_font_size_override("font_size", 15)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)


func action(parent: VBoxContainer, caption: String, order: Array, blocker: Callable, price := {}) -> Button:
	var button := Ui.button(caption, true)
	button.set_meta("guide_order", order)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size.y = 48
	button.pressed.connect(context.submit_order.bind(order))
	parent.add_child(button)
	var warning := Ui.label("", 14, Ui.ALERT)
	parent.add_child(warning)
	var update := func() -> void:
		warning.text = blocker.call()
		if warning.text == "Ressources insuffisantes." and not price.is_empty():
			var world: World = game_world
			var missing := {}
			for id: String in price:
				var amount := float(price[id]) - float(world.resources[id])
				if amount > 0.000001:
					missing[id] = Format.decimal(ceilf(amount * 100.0 - 0.000001) / 100.0)
			warning.text = "À réunir · " + cost(world, missing)
		Ui.single_line(warning)
		button.disabled = not warning.text.is_empty()
		warning.visible = button.disabled
	update.call()
	context.live_updates.append(update)
	return button


func card(parent: VBoxContainer, id: String, title: String) -> VBoxContainer:
	var panel := Ui.panel(Ui.box(Ui.PANEL, Ui.LINE, 10, 12, 9))
	panel.name = id
	parent.add_child(panel)
	var card := Ui.stack(5)
	panel.add_child(card)
	card.add_child(Ui.label(title, 24, Ui.TEXT, true, true))
	return card


func cost(world: World, price: Dictionary) -> String:
	var parts := PackedStringArray()
	for id: String in price:
		parts.append("%s ×%s" % [world.resource_name(id), price[id]])
	return " · ".join(parts)


func bonuses(modifier: Dictionary) -> String:
	var parts := PackedStringArray()
	for key: String in BONUSES:
		for mode in ["flat", "percent"]:
			if modifier.get(mode, {}).has(key):
				var value: int = modifier[mode][key]
				parts.append("%s %s%s%s" % [BONUSES[key], "+" if value > 0 else "−", absi(value),
					" %" if mode == "percent" else ""])
	var conditions: Dictionary = modifier.get("conditions", {})
	if conditions.has("unit"):
		parts.append(Catalog.UNITS[conditions["unit"]]["name"])
	for key in ["role", "tag"]:
		if TARGETS.has(conditions.get(key)):
			parts.append(TARGETS[conditions[key]])
	if conditions.has("faction"):
		parts.append(Catalog.FACTIONS[conditions["faction"]]["name"])
	return " · ".join(parts)
