extends "res://scripts/screens/screen.gd"

const Format = preload("res://scripts/ui_format.gd")


var valley_renames: Array[Dictionary] = []


func refresh() -> void:
	if context.goals.refresh():
		return
	context.shell.heading("Chronique", "%s · %s" % [context.capital_name(), game_world.city_stage()])
	context.goals.add_chronicle_links(context.shell.options)
	context.audio.add_settings_button(context.shell.options)
	if not context.absence.is_empty():
		var recap := Ui.panel(Ui.box(Color("#213934"), Color("#577a65"), 9, 12, 10))
		context.shell.options.add_child(recap)
		var receipt := Ui.stack(6)
		recap.add_child(receipt)
		receipt.add_child(Ui.label("Depuis votre dernière visite", 25, Ui.TEXT, true, true))
		receipt.add_child(Ui.label("Temps écoulé · %s" % Format.duration(context.absence["seconds"]), 14, Ui.MUTED))
		var gain := Format.cost(context.absence["gains"])
		if not gain.is_empty():
			receipt.add_child(Ui.label("Récolte et butin · " + gain, 15, Ui.MOSS, false, true))
		for event in context.absence["finished"] + context.absence["rivals"]:
			receipt.add_child(Ui.label(event["title"] + " · " + event["detail"], 14, Ui.TEXT, false, true))
		context.shell.options.add_child(Ui.rule())
	var events := game_world.chronicle
	if not valley_renames.is_empty():
		events = valley_renames + events
		events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] > b["at"])
	for event in events:
		var stamp := Time.get_datetime_dict_from_unix_time(int(event["at"]) + int(Time.get_time_zone_from_system()["bias"]) * 60)
		var date := "%02d/%02d · %02d:%02d" % [stamp["day"], stamp["month"], stamp["hour"], stamp["minute"]]
		var line := Ui.row(8)
		context.shell.options.add_child(line)
		line.add_child(Ui.icon("chronique", 17))
		var description := Ui.stack(2)
		description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(description)
		description.add_child(Ui.label(event["title"], 19, Ui.TEXT, true, true))
		description.add_child(Ui.label(event["detail"], 14, Ui.MUTED, false, true))
		line.add_child(Ui.label(date, 12, Ui.SOFT))
		context.shell.options.add_child(Ui.rule())


func note_valley_renames(atlas: Dictionary, timestamp: int) -> void:
	var previous: Dictionary = context._remote_territory.get("cities", {})
	for id in atlas["cities"]:
		var current: String = atlas["cities"][id]["name"]
		if previous.has(id) and previous[id]["name"] != current:
			valley_renames.push_front({"title": "Ville renommée",
				"detail": "La ville s’appelle désormais %s." % current, "at": timestamp})
	if valley_renames.size() > World.MAX_LOG:
		valley_renames.resize(World.MAX_LOG)
