extends "res://scripts/screens/screen.gd"
## Vue de la capitale : relations, guerres dans la vallée et accords.

const Diplomacy = preload("res://scripts/diplomacy.gd")
const Mind = preload("res://scripts/bot_mind.gd")
const Blockades = preload("res://scripts/blockades.gd")
const Format = preload("res://scripts/ui_format.gd")
const Map = preload("res://scripts/territory_map.gd")

var selected_nation := ""
var selected_blockade := ""
var subsidy_open := false
var local_clock := Callable()


func backdrop_tint() -> Color:
	var civil: Dictionary = local_clock.call() if local_clock.is_valid() else Time.get_datetime_dict_from_system(false)
	var hour: int = civil["hour"]
	return Color("#aebce1") if hour < 6 or hour >= 22 else Color.WHITE


func open(target: Dictionary) -> void:
	selected_nation = str(target.get("nation", ""))
	selected_blockade = str(target.get("cell", ""))
	subsidy_open = false
	context.shell.close_reserve()
	context._resource_open = ""
	if context.view == "diplomatie":
		context.render(false)
	else:
		context.navigate("diplomatie")
	var row := _nation_node(selected_nation) if selected_blockade.is_empty() else _blockade_node(selected_blockade)
	_reveal(row)


func refresh() -> void:
	var atlas: Dictionary = context.territory_map()
	var seat: String = context.territory_seat()
	var now: int = context.campaigns._war_now()
	context.shell.heading("Diplomatie", "", context.capital_name(), Ui.NAV_EMBLEMS["diplomatie"])
	var page: VBoxContainer = context.shell.options
	_section(page, "Relations")
	var others: Array = atlas["seats"].keys() + atlas.get("kingdoms", {}).keys()
	others.erase(seat)
	others.sort_custom(func(a: String, b: String) -> bool:
		return Diplomacy.name_of(atlas, a).naturalnocasecmp_to(Diplomacy.name_of(atlas, b)) < 0)
	for nation: String in others:
		_nation(page, atlas, seat, nation, now)
	_wars(page, atlas, seat)
	_blockades(page, atlas, seat, now)


func _nation(page: VBoxContainer, atlas: Dictionary, seat: String, nation: String, now: int) -> void:
	var row := Ui.stack(4)
	row.name = _nation_node(nation)
	page.add_child(row)
	var name := Diplomacy.name_of(atlas, nation)
	var expanded := selected_nation == nation
	var heading := Ui.row(10)
	row.add_child(heading)
	var head := Fiche.button(name)
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.size_flags_stretch_ratio = 1.15
	head.accessibility_description = "Masquer les actions" if expanded else "Afficher les actions"
	head.name = "Actions"
	head.pressed.connect(_toggle_nation.bind(nation))
	heading.add_child(head)
	var relation := Ui.stack(0)
	relation.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	relation.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.add_child(relation)
	var status := Fiche.words("", "body")
	var notice := Fiche.words("", "caption", Fiche.RED)
	relation.add_child(status)
	relation.add_child(notice)
	var due := Diplomacy.effective_at(atlas, seat, nation)
	var update := func() -> void:
		_status(status, notice, due, context.campaigns._war_now())
	update.call()
	if due > now:
		context.live_updates.append(update)
	var camps: Array = []
	for item: Dictionary in Diplomacy.wars_of(atlas, nation):
		var members: Dictionary = item["war"]["members"]
		var side := String(item["side"]).to_upper()
		var same_camp: bool = members.get(seat, {}).get("side") == item["side"]
		camps.append("Camp %s%s" % [side, " (votre camp)" if same_camp else ""])
	if not camps.is_empty():
		relation.add_child(Fiche.words(" · ".join(camps), "caption", Fiche.SECONDARY))
	for tribute: Dictionary in Diplomacy.tributes_of(atlas, nation):
		if tribute["payer"] == seat and nation in tribute["receivers"]:
			_tribute(row, tribute, "Tribut à verser", Fiche.RED)
		elif tribute["payer"] == nation and seat in tribute["receivers"]:
			_tribute(row, tribute, "Tribut à recevoir", Fiche.GREEN)
	if not expanded:
		return
	var bot: Dictionary = atlas.get("kingdoms", {}).get(nation, {})
	if not bot.is_empty():
		row.add_child(Fiche.words("Envers vous · " + Mind.attitude(bot, seat, now), "caption", Fiche.SECONDARY))
		for entry: Dictionary in Diplomacy.letters(game_world):
			if entry["diplomacy"]["nation"] == nation:
				row.add_child(Fiche.words(entry["detail"], "body"))
	_actions(row, atlas, seat, nation)
	row.add_child(Fiche.rule())


func _status(label: Label, notice: Label, due: int, now: int) -> void:
	var text := "Paix"
	if due >= 0:
		text = "En guerre" if due <= now else "Guerre déclarée"
	if label.text != text:
		label.text = text
		Fiche.style_words(label, "body", Fiche.RED if due >= 0 else Fiche.GREEN)
	notice.visible = due > now
	if notice.visible:
		notice.text = "Effective dans %s" % _notice_time(due - now)


func _notice_time(seconds: int) -> String:
	if seconds >= 3600:
		return "%d h" % ceili(seconds / 3600.0)
	return "%d min" % ceili(seconds / 60.0)


func _tribute(row: VBoxContainer, tribute: Dictionary, caption: String, color: Color) -> void:
	var days: int = tribute["left"]
	row.add_child(Fiche.fact(caption, "%d écus restants · %d jour%s" % [
		tribute["remaining"], days, "s" if days > 1 else ""], color))


func _actions(row: VBoxContainer, atlas: Dictionary, seat: String, nation: String) -> void:
	var war := Diplomacy.war_between(atlas, seat, nation)
	var name := Diplomacy.name_of(atlas, nation)
	if not war.is_empty():
		if not Diplomacy.offer_from(atlas, seat, nation).is_empty():
			row.add_child(Fiche.words("%s propose de quitter la guerre." % name, "caption"))
			_order_button(row, "Accepter la paix", ["guerre", "accepter", nation])
			_order_button(row, "Refuser la paix", ["guerre", "refuser", nation])
		var pending: Dictionary = Diplomacy.world_wars(atlas)[war]["offers"].get(seat, {})
		if pending.is_empty():
			_order_button(row, "Proposer la paix", ["guerre", "paix", nation])
		else:
			row.add_child(Fiche.words("Paix proposée à %s." % Diplomacy.name_of(atlas, pending["to"]), "caption"))
	elif Diplomacy.declare_blocker(atlas, seat, nation).is_empty():
		_action(row, "Déclarer la guerre", _confirm_declaration.bind(atlas, nation))
	if atlas["seats"].has(nation):
		_action(row, "Donner des écus", _donation_dialog.bind(nation, name))
	else:
		action_button(row, "Fermer les subsides" if subsidy_open else "Proposer un subside",
			_toggle_subsidy, false, true)
		if subsidy_open:
			_subsidies(row, atlas, seat, nation, war)


func _action(row: VBoxContainer, caption: String, callback: Callable, reason := "") -> void:
	var button := action_button(row, caption, callback, false, true)
	var blocker: String = context.campaigns.order_blocker()
	if not reason.is_empty() or not blocker.is_empty():
		Fiche.availability(button, reason if not reason.is_empty() else blocker)


func _order_button(row: VBoxContainer, caption: String, order: Array) -> void:
	_action(row, caption, context.submit_order.bind(order))


func _subsidies(row: VBoxContainer, atlas: Dictionary, seat: String, nation: String, war: String) -> void:
	_action(row, "Donner des écus", _donation_dialog.bind(nation, Diplomacy.name_of(atlas, nation)))
	if not war.is_empty():
		_subsidy_option(row, atlas, seat, nation, "paix", "", "Conclure la paix")
	var foes: Array = []
	for item: Dictionary in Diplomacy.wars_of(atlas, seat):
		for foe: String in Diplomacy.side_of(item["war"], Diplomacy.other_side(item["side"])):
			if foe != nation and foe not in foes:
				foes.append(foe)
	for foe: String in foes:
		_subsidy_option(row, atlas, seat, nation, "guerre", foe, "Combattre " + Diplomacy.name_of(atlas, foe))


func _subsidy_option(row: VBoxContainer, atlas: Dictionary, seat: String, nation: String,
		purpose: String, foe: String, caption: String) -> void:
	var quote := Diplomacy.subsidy_quote(atlas, seat, nation, purpose, foe, game_world.now)
	if not quote["ok"]:
		row.add_child(Fiche.words(caption + " · " + quote["message"], "caption", Fiche.RED))
		return
	var price: int = quote["price"]
	var consequence := "Vous quittez cette guerre."
	if purpose == "guerre":
		consequence = "%s rejoint votre camp avec un préavis de 12 h." % Diplomacy.name_of(atlas, nation)
	var order := ["subside", purpose, nation, foe, price]
	var sum := Format.number(price) + " écus"
	var reason := "Vous n’avez pas assez d’écus." if game_world.available_stock("ecus") < price else ""
	_action(row, "%s · %s" % [caption, sum], _confirm.bind(caption, "%s seront versés. %s" % [sum, consequence],
		"Payer", context.submit_order.bind(order)), reason)
	if not reason.is_empty():
		row.add_child(Fiche.words(reason, "caption", Fiche.RED))


func _confirm_declaration(atlas: Dictionary, nation: String) -> void:
	var name := Diplomacy.name_of(atlas, nation)
	var text := "%s sera prévenue tout de suite. Les attaques seront possibles dans 12 h. Le commerce avec cette cité sera suspendu." % name
	if not Diplomacy.wars_of(atlas, nation).is_empty():
		text += " Vous rejoindrez le camp opposé à celui de %s." % name
	_confirm("Déclarer la guerre", text, "Déclarer", context.submit_order.bind(["guerre", "declarer", nation]))


func _confirm(title: String, message: String, caption: String, callback: Callable) -> void:
	var dialog := _dialog(title, caption)
	dialog.dialog_text = message
	dialog.confirmed.connect(callback)
	dialog.popup_centered(Vector2i(320, 220))


func _dialog(title: String, caption: String) -> ConfirmationDialog:
	var dialog := ConfirmationDialog.new()
	dialog.title = title
	dialog.ok_button_text = caption
	dialog.cancel_button_text = "Revenir"
	dialog.theme = context.theme
	Ui.seal(dialog.get_ok_button(), "action")
	dialog.get_cancel_button().custom_minimum_size.y = 49
	dialog.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	context.add_child(dialog)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	return dialog


func _donation_dialog(nation: String, name: String) -> void:
	var limit := floori(game_world.available_stock("ecus"))
	var dialog := _dialog("Donner à " + name, "Donner")
	var body := Ui.stack(8)
	dialog.add_child(body)
	body.add_child(Ui.label("Don immédiat à sa capitale", 15))
	var amount := LineEdit.new()
	amount.placeholder_text = "Montant en écus"
	amount.accessibility_name = "Montant en écus"
	amount.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	amount.custom_minimum_size.y = 49
	amount.max_length = 12
	body.add_child(amount)
	body.add_child(Ui.label("Écus disponibles · " + Format.number(limit), 14))
	dialog.get_ok_button().disabled = true
	amount.text_changed.connect(func(value: String) -> void:
		dialog.get_ok_button().disabled = not value.is_valid_int() or value.to_int() < 1 or value.to_int() > limit)
	dialog.confirmed.connect(func() -> void:
		context.submit_order(["subside", "don", nation, "", amount.text.to_int()]))
	dialog.popup_centered(Vector2i(320, 216))


func _wars(page: VBoxContainer, atlas: Dictionary, seat: String) -> void:
	_section(page, "Guerres dans la vallée")
	var wars := Diplomacy.world_wars(atlas)
	if wars.is_empty():
		page.add_child(Fiche.words("Aucune guerre en cours.", "body", Fiche.SECONDARY))
	for war: Dictionary in wars.values():
		var card := Ui.stack(4)
		page.add_child(card)
		var mine: Dictionary = war["members"].get(seat, {})
		var place := "Vous êtes hors de cette guerre" if mine.is_empty() else "Votre place · Camp " + String(mine["side"]).to_upper()
		var date: String = context.campaigns.war_date(int(war["started_at"]))
		card.add_child(Fiche.words("Depuis le %s · %s" % [date, place], "caption", Fiche.SECONDARY))
		for side: String in Diplomacy.SIDES:
			var names: Array = Diplomacy.side_of(war, side).map(func(nation: String) -> String:
				return Diplomacy.name_of(atlas, nation))
			card.add_child(Fiche.fact("Camp " + side.to_upper(), ", ".join(names)))
		card.add_child(Fiche.rule())


func _blockades(page: VBoxContainer, atlas: Dictionary, seat: String, now: int) -> void:
	var section: VBoxContainer
	for cell: String in Blockades.rows(atlas):
		var row: Dictionary = Blockades.rows(atlas)[cell]
		if not Blockades.active(atlas, cell, row, now):
			continue
		var owner: String = row["army"]["owner"]
		if owner != seat and not Diplomacy.at_war(atlas, seat, owner, now):
			continue
		if section == null:
			section = Ui.stack(4)
			page.add_child(section)
			_section(section, "Blocus")
		_blockade_link(section, atlas, cell, "Votre blocus" if owner == seat else "Blocus de " + Diplomacy.name_of(atlas, owner))
	if Map.valid(selected_blockade) and page.find_child(_blockade_node(selected_blockade), true, false) == null:
		_section(page, "Alerte de blocus")
		_blockade_link(page, atlas, selected_blockade, "Case signalée")


func _blockade_link(page: VBoxContainer, atlas: Dictionary, cell: String, caption: String) -> void:
	var link := destination_link(page, caption + " · " + Map.title(cell, Map.profile_of(atlas)),
		_open_blockade.bind(cell), true)
	link.name = _blockade_node(cell)


func _open_blockade(cell: String) -> void:
	context.map.focus_cell_details(cell)
	if is_instance_valid(context.map.atlas):
		context.map.atlas.focus_cell(cell)


func _section(page: VBoxContainer, title: String) -> void:
	page.add_child(Fiche.rule())
	page.add_child(Fiche.words(title, "section", Fiche.GREEN))


func _toggle_nation(nation: String) -> void:
	selected_nation = "" if selected_nation == nation else nation
	subsidy_open = false
	context.render(true)


func _toggle_subsidy() -> void:
	subsidy_open = not subsidy_open
	context.render(true)


func _reveal(node_name: String) -> void:
	await context.get_tree().process_frame
	await context.get_tree().process_frame
	if context.view == "diplomatie":
		var node: Control = context.shell.options.find_child(node_name, true, false)
		if node != null:
			var scroll: ScrollContainer = context.shell.scroll
			scroll.scroll_vertical = roundi(node.get_global_rect().position.y - scroll.global_position.y + scroll.scroll_vertical)


func _nation_node(nation: String) -> String:
	return "Nation_" + nation.replace(":", "_")


func _blockade_node(cell: String) -> String:
	return "Blocus_" + cell.replace(":", "_")
