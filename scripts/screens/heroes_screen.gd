extends "res://scripts/screens/screen.gd"

const Strategy = preload("res://scripts/strategy.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const Portraits = preload("res://scripts/hero_portraits.gd")
const HeroGallery = preload("res://scripts/hero_gallery.gd")
const Familiar = preload("res://scripts/screens/hero_familiar.gd")
const Loadout = preload("res://scripts/army_loadout.gd")
const Stats = preload("res://scripts/army_stats.gd")
const Relics = preload("res://scripts/relic_catalog.gd")
const BONUSES = preload("res://scripts/screens/workshop_controls.gd").BONUSES
const Format = preload("res://scripts/ui_format.gd")


var _hero_gallery: HeroGallery
var _hero_page := ""
var _choosing_hero := false
var _requested_hero := ""


func refresh() -> void:
	add_hero_choice(context.shell.options, "Ouvrir la galerie des héros", false)


func add_hero_choice(parent: Container, caption: String, choosing: bool) -> void:
	var id := Strategy.selected_hero(game_world)
	var hero: Dictionary = Catalog.HEROES.get(id, {})
	var row := Ui.row(10)
	parent.add_child(row)
	if not id.is_empty():
		var portrait := Ui.texture_icon(Portraits.texture_for(id), 62)
		portrait.name = "PortraitChef"
		portrait.accessibility_name = hero["name"]
		row.add_child(portrait)
	var words := Ui.stack(4)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	words.add_child(Ui.label(hero.get("name", "Héros à former"), 24, Ui.TEXT, true, true))
	if not choosing and not id.is_empty():
		words.add_child(Ui.label(Strategy.hero_status(game_world, id)["message"], 14, Ui.MOSS, false, true))
	var open := Ui.button(caption)
	open.pressed.connect(_open_hero_gallery.bind(choosing))
	words.add_child(open)


func _open_hero_gallery(choosing: bool) -> void:
	if _hero_gallery == null:
		_hero_gallery = HeroGallery.new()
		context.add_child(_hero_gallery)
		_hero_gallery.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_hero_gallery.hero_opened.connect(_open_hero_detail)
		_hero_gallery.back_requested.connect(_back_from_heroes)
	_choosing_hero = choosing
	_hero_page = ""
	context._feedback = ""
	context.render(true)


func _open_hero_detail(id: String) -> void:
	_hero_page = id
	context._feedback = ""
	context.render(true)


func _back_from_heroes() -> void:
	if _hero_page.is_empty():
		close_hero_gallery()
	else:
		_hero_page = ""
	context._feedback = ""
	context.render(true)


func close_hero_gallery() -> void:
	if _hero_gallery == null:
		return
	context.tutorial.release_gallery(_hero_gallery)
	context.remove_child(_hero_gallery)
	_hero_gallery.queue_free()
	_hero_gallery = null
	_requested_hero = ""
	context.shell.frame.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if context.shell.sheet.visible:
		context.shell.sheet.surface.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED


func refresh_hero_gallery() -> void:
	if _hero_gallery == null:
		return
	var selected := Strategy.selected_hero(game_world)
	if not _requested_hero.is_empty() and _requested_hero == selected:
		close_hero_gallery()
		return
	if not _requested_hero.is_empty() and context._remote_play and session.state != "connected":
		context._feedback = session.message
		context._order_failed = true
	if context._order_failed:
		_requested_hero = ""
	context.shell.frame.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	context.shell.sheet.surface.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	var footer := _hero_gallery.display(_hero_page, selected, _choosing_hero, show_hero_equipment, _familiar_for)
	if not _hero_page.is_empty():
		_hero_actions(footer, _hero_page)


func _familiar_for(id: String) -> Control:
	var companion := Ui.stack(0)
	companion.custom_minimum_size.x = 94
	companion.size_flags_vertical = Control.SIZE_SHRINK_END
	var picture := Familiar.new()
	picture.setup(id)
	companion.add_child(picture)
	var caption := Ui.label(Familiar.NAMES[id], 16, Ui.GOLD, false, true)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	companion.add_child(caption)
	return companion


func _hero_actions(footer: VBoxContainer, id: String) -> void:
	if not Strategy.HEROES.has(id):
		footer.add_child(Ui.label("Réservé aux Royaumes humains", 16, Ui.MUTED, false, true))
		return
	if not context._feedback.is_empty():
		footer.add_child(Ui.label(context._feedback, 15, Ui.ALERT if context._order_failed else Ui.MOSS, false, true))
	var state := Strategy.hero_status(game_world, id)
	var spec: Dictionary = Strategy.HEROES[id]
	var first_name := String(spec["name"]).get_slice(" ", 0)
	if state["selected"]:
		footer.add_child(Ui.label(state["message"], 16, Ui.MOSS, false, true))
		if _choosing_hero:
			var keep := Ui.button("Garder " + first_name, true)
			footer.add_child(keep)
			keep.pressed.connect(func() -> void:
				close_hero_gallery()
				context.render(true))
	elif state["trained"]:
		var deploy := Ui.button("Choisir " + first_name, true)
		deploy.disabled = not state["can_select"] or not _requested_hero.is_empty()
		footer.add_child(deploy)
		deploy.pressed.connect(func() -> void:
			if _choosing_hero:
				_requested_hero = id
			context.submit_order(["select_hero", id]))
		if not state["can_select"]:
			footer.add_child(Ui.label(state["message"], 14, Ui.MUTED, false, true))
	elif state["training"]:
		context.shell.countdown(footer, "Formation", state["due_at"])
	else:
		context.shell.priced_action(footer, "Former " + first_name, spec["cost"], state["seconds"],
			["train_hero", id], _hero_blocker.bind(id), "La formation du héros commence.")


func _hero_blocker(id: String) -> String:
	var state := Strategy.hero_status(game_world, id)
	return "" if state["can_train"] else state["message"]


func show_hero_equipment(parent: VBoxContainer, hero: String) -> void:
	var world: World = game_world
	var current := Strategy.hero_artifact(world, hero)
	if Relics.ARTIFACTS.has(current):
		var card = context.workshop_controls.card(parent, "ArtefactPorte", Relics.ARTIFACTS[current]["name"])
		_artifact_comparison(card, hero, "", current)
		context.workshop_controls.action(card, "Retirer l’artefact", ["equip_artifact", hero, ""],
			Strategy.artifact_blocker.bind(world, hero, ""))
	else:
		parent.add_child(Ui.label("Aucun artefact porté", 18))
	var forged := world.forged_items()
	var alternatives := false
	for id: String in Relics.ARTIFACTS:
		var spec: Dictionary = Relics.ARTIFACTS[id]
		if id == current or id not in forged or not Relics.fits_hero(spec, hero):
			continue
		alternatives = true
		var card = context.workshop_controls.card(parent, "Artefact_" + id, spec["name"])
		_artifact_comparison(card, hero, current, id)
		context.workshop_controls.action(card, "Équiper " + String(spec["name"]), ["equip_artifact", hero, id],
			Strategy.artifact_blocker.bind(world, hero, id))
	if current.is_empty() and not alternatives:
		parent.add_child(Ui.label("Aucun artefact compatible dans la réserve.", 16, Ui.MUTED, false, true))


func _artifact_comparison(parent: VBoxContainer, hero: String, from: String, to: String) -> void:
	var context := Strategy.combat_context(game_world, hero)
	var prior := Loadout.context_for([], [from], {}, {"hero": hero, "technologies": context["technologies"],
		"weapons": context["weapons"]})
	var next := Loadout.context_for([], [to], {}, {"hero": hero, "technologies": context["technologies"],
		"weapons": context["weapons"]})
	parent.add_child(Ui.label("Par combattant · %s" % ("sans → avec" if from.is_empty() else "actuel → après"),
		14, Ui.MUTED, false, true))
	var changed := false
	for unit: String in Catalog.UNITS:
		var before := Stats.effective_unit(unit, prior)
		var after := Stats.effective_unit(unit, next)
		var values := PackedStringArray()
		for key: String in BONUSES:
			if not is_equal_approx(before[key], after[key]):
				values.append("%s %s → %s" % [BONUSES[key], Format.decimal(before[key]), Format.decimal(after[key])])
		if not values.is_empty():
			changed = true
			parent.add_child(Ui.label(Catalog.UNITS[unit]["name"], 15, Ui.MOSS, false, true))
			parent.add_child(Ui.label(" · ".join(values), 15, Ui.TEXT, false, true))
	if not changed:
		parent.add_child(Ui.label("Mêmes statistiques.", 15, Ui.MUTED))
