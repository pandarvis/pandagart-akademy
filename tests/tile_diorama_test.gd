extends "res://tests/support/ui_test.gd"

const Game = preload("res://main.tscn")
const Lens = preload("res://scenes/tile_diorama.tscn")
const Data = preload("res://scripts/tile_diorama_data.gd")
const Territory = preload("res://scripts/territory.gd")
const World = preload("res://scripts/world.gd")
const Motion = preload("res://scripts/ui_motion.gd")

class Feed extends Control:
	var world := World.new(1800000000)
	var atlas: Dictionary
	var campaigns := {"wars":{}}
	var _ally_summary := {}
	func territory_map() -> Dictionary: return atlas
	func territory_seat() -> String: return "1"

func _run() -> void:
	var feed := Feed.new()
	feed.atlas = Territory.new_map(1800000000,true)
	root.add_child(feed)
	var lens = Lens.instantiate()
	root.add_child(lens)
	lens.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	lens.size = Vector2(390,270)
	feed.campaigns.wars = {"raid":{"status":"marching","marches":[
		{"position":"1:0","status":"marching","seat":"2","strength":72},
		{"position":"1:0","status":"marching","seat":"1","strength":8}]}}
	var on_plot: Dictionary = Data.read(feed,"1:0")
	_expect(on_plot.troops.size() == 2 and Data.army_text(on_plot.troops[0]).ends_with("Effectif inconnu")
		and Data.army_text(on_plot.troops[1]).ends_with("8 soldats"),"Les effectifs sont filtrés selon le siège")
	var former := Motion.Transition._reduce_motion_reader
	Motion.set_reduce_motion_reader(func() -> bool: return false)
	var first_started := Time.get_ticks_usec()
	lens.show_cell(feed,"1:0")
	var first_usec := Time.get_ticks_usec()-first_started
	var forest_vertices: PackedVector3Array = lens._model.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var original: int = lens._viewport.get_instance_id()
	_expect(lens._viewport.size.x <= 600 and lens._viewport.size.y <= 600 and lens._viewport.render_target_update_mode != SubViewport.UPDATE_ALWAYS, "La cible bornée demande uniquement les images nécessaires")
	lens.show_cell(feed,"1:0")
	_expect(lens._viewport.get_instance_id() == original and lens._model.mesh.get_surface_count() == 1,
		"La sélection garde sa scène et son unique surface de terrain")
	lens._begin(0,Vector2.ZERO)
	lens._drag(Vector2(7,0))
	_expect(is_zero_approx(lens.rotation_angle),"La zone morte de 8 pt évite les rotations accidentelles")
	lens._drag(Vector2(150,0))
	_expect(is_equal_approx(lens.rotation_angle,18),"La rotation directe est plafonnée à 18 degrés")
	lens._release(Vector2(150,0))
	var turns := [0]
	lens.dismissed.connect(func() -> void: turns[0] += 1)
	lens._begin(0,Vector2.ZERO)
	lens._release(Vector2(1,120))
	_expect(turns[0] == 1,"Le glissement vertical demande le retour")
	lens._opening = true
	lens._begin(0,Vector2.ZERO)
	var second := InputEventScreenTouch.new()
	second.pressed = true
	second.index = 1
	lens._gui_input(second)
	_expect(turns[0] == 2,"Un second doigt interrompt la plongée")
	Motion.set_reduce_motion_reader(func() -> bool: return true)
	lens.show_cell(feed,"-1:0")
	lens._begin(0,Vector2.ZERO)
	lens._drag(Vector2(110,1))
	_expect(is_zero_approx(lens.rotation_angle) and is_equal_approx(lens._zoom_pose,1.0),"Mouvement réduit : position finale et rotation coupée")
	feed.atlas.tiles["-1:0"] = {"city":"0:0","building":"carriere","level":2,"damaged":false}
	lens.show_cell(feed,"-1:0")
	var quarry: PackedVector3Array = lens._model.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	feed.atlas.tiles["-1:0"].damaged = true
	lens.show_cell(feed,"-1:0")
	_expect(lens._info.damaged and lens._model.mesh.surface_get_array_len(0) != quarry.size(),"Un dégât reçu en cours de consultation modifie le volume")
	var max_faces := 0
	for id: String in ["1:0","-1:0","42:0","0:0","-3:0"]:
		lens.show_cell(feed,id)
		_expect(lens._viewport.get_instance_id() == original,"Un seul viewport pour "+id)
		max_faces = maxi(max_faces,lens._model.mesh.surface_get_array_index_len(0)/3)
		if id == "42:0":
			_expect(lens._info.ground == "eau" and lens._info.resource == "","L'eau utilise son propre relief")
		if id in ["0:0","-3:0"]:
			_expect(lens._model.has_node("Ville"),"Le modèle de la ville provient du lot 3")
	var before_bytes := int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var peak_bytes := before_bytes
	for i in 20:
		lens.hide_cell()
		_expect(lens._viewport == null and lens.find_children("*","SubViewport",true,false).is_empty(),"Le viewport est libéré à la fermeture")
		lens.show_cell(feed,"1:0")
		peak_bytes = maxi(peak_bytes, int(Performance.get_monitor(Performance.MEMORY_STATIC)))
	_expect(lens._model.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == forest_vertices,"La même graine restitue la même forêt")
	var completions := [0]
	lens.close_cell(func() -> void: completions[0] += 1)
	lens.show_cell(feed,"-1:0")
	await create_timer(.14).timeout
	_expect(completions[0] == 0 and lens.active_cell == "-1:0","Une réouverture interrompt le retour précédent")
	lens.close_cell(func() -> void: completions[0] += 1)
	await create_timer(.14).timeout
	_expect(completions[0] == 1 and lens.active_cell == "" and lens._viewport == null,"Le retour réduit clôt et libère la scène")
	print("Préparation CPU forêt : %s µs ; maximum terrain : %d triangles ; variation du pic de mémoire sur vingt ouvertures : %d octets." % [first_usec,max_faces,peak_bytes-before_bytes])
	lens.free()
	feed.free()
	await _navigation(Vector2i(390,844))
	await _navigation(Vector2i(430,932))
	Motion.set_reduce_motion_reader(former)
	_finish("tile_diorama",["navigation"])

func _navigation(portrait: Vector2i) -> void:
	root.size = portrait
	await process_frame
	var game = Game.instantiate()
	game.save_folder = _test_folder.path_join("navigation")
	root.add_child(game)
	await process_frame
	game.navigate("territoires")
	await process_frame
	var atlas = game.map.atlas
	var entry := game.map._home as Control
	entry.focus_mode = Control.FOCUS_ALL
	entry.grab_focus()
	var position_before: Vector3 = atlas.camera_state()
	game.map.select_cell("0:0")
	var lens = game.map._inspection
	_expect(is_instance_valid(lens) and lens.get_parent() == game.settlement.diorama_slot and game.settlement.is_open(),
		"La capitale ouvre le volume à l’intérieur de sa fiche")
	_expect(_find_button(game.settlement._settlement_view,"Entrer dans la cité") != null,"L’entrée dans la cité reste accessible")
	game.settlement._settlement_cell.pressed.emit()
	_expect(game.map.cell_only and lens.get_parent() == game.shell.stage_space and lens.active_cell == "0:0",
		"Voir la case déplace le même volume au-dessus du papier")
	game.map.focus_cell_details("1:0")
	_expect(lens.active_cell == "1:0" and not game.settlement.is_open(),"L’entrée par focus_cell_details ouvre aussi la forêt")
	game.dismiss_details()
	var deadline := Time.get_ticks_msec() + 1500
	while is_instance_valid(game.map._inspection) and Time.get_ticks_msec() < deadline:
		await process_frame
	_expect(not is_instance_valid(game.map._inspection), "Le retour se termine et libère la scène")
	_expect(atlas.camera_state() == position_before,"Le retour restitue le cadrage exact : %s / %s" % [atlas.camera_state(),position_before])
	_expect(root.gui_get_focus_owner() == entry,"Le retour restitue le contrôle appelant")
	var siege: String = game.territory_map().kingdoms.keys()[0]
	game.map.select_cell(siege)
	_expect(game.map._inspection.active_cell == siege and _find_button(game.shell.options,"Tracer une route commerciale") != null,
		"La fiche de royaume propose une route commerciale")
	game.navigate("chronique")
	await process_frame
	_expect(not is_instance_valid(game.map._inspection), "Changer d’onglet libère la seule maquette")
	await _ghost_paths(game, "%d × %d" % [portrait.x, portrait.y])
	game.free()
	await process_frame


## « ‹ Retour » fantôme (Kévin, 2026-12-06) : le bouton et l’étiquette « Case x:y » de la maquette ne
## restent jamais par-dessus un autre écran. Écrans posés au-dessus (⚙ Réglages, galerie, Grimoire) :
## ils les recouvrent. Onglets du dock, retour, entrée dans la cité : la maquette est libérée.
func _ghost_paths(game: Control, tag: String) -> void:
	game.navigate("territoires")
	await process_frame
	game.map.focus_cell_details("1:0")
	await process_frame
	var lens: Control = game.map._inspection
	var back := lens.get_node("RetourCarte") as Button
	_expect(back.is_visible_in_tree() and _find_label(lens, "Case 1:0") != null,
		"%s · la case ouverte montre « ‹ Retour » et « Case 1:0 »" % tag)
	for screen: String in ["Réglages (⚙)", "galerie des héros", "Grimoire"]:
		var overlay: Control
		match screen:
			"Réglages (⚙)":
				game.shell.settings_button.pressed.emit()
				overlay = game.settings
			"galerie des héros":
				game.heroes._open_hero_gallery(false)
				overlay = game.heroes._hero_gallery
			_:
				game.tutorial.open_book()
				overlay = game.tutorial.book
		await process_frame
		_expect(_covers(overlay, lens), "%s · %s recouvre « ‹ Retour » et « Case 1:0 »" % [tag, screen])
		match screen:
			"Réglages (⚙)": game.settings.close()
			"galerie des héros": game.heroes.close_hero_gallery()
			_: game.tutorial.close_book()
		await process_frame
		_expect(is_instance_valid(lens) and back.is_visible_in_tree(),
			"%s · fermer %s retrouve la case ouverte" % [tag, screen])
	for tab: String in ["cité", "marché", "expéditions", "chronique"]:
		game.navigate("territoires")
		game.map.focus_cell_details("1:0")
		await process_frame
		(game.shell._tab_buttons[tab] as Button).pressed.emit()
		await process_frame
		_expect(_ghosts(game).is_empty(), "%s · l’onglet %s ne garde ni « ‹ Retour » ni « Case 1:0 »" % [tag, tab])
	game.navigate("territoires")
	game.map.focus_cell_details("1:0")
	await process_frame
	(game.map._inspection.get_node("RetourCarte") as Button).pressed.emit()
	var deadline := Time.get_ticks_msec() + 1500
	while not _ghosts(game).is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	_expect(_ghosts(game).is_empty(), "%s · « ‹ Retour » referme la case sans laisser de trace" % tag)
	game.map.select_cell("0:0")
	await process_frame
	var enter := _find_button(game.settlement._settlement_view, "Entrer dans la cité")
	if enter != null:
		enter.pressed.emit()
	await process_frame
	_expect(game.view == "cité" and _ghosts(game).is_empty(), "%s · entrer dans la cité libère la maquette" % tag)


## Commandes de maquette encore dessinées : « ‹ Retour » ou « Case x:y » visibles.
func _ghosts(game: Control) -> Array:
	var found := []
	for node: Node in game.find_children("RetourCarte", "Button", true, false):
		if (node as Control).is_visible_in_tree():
			found.append(node)
	for lens: Node in game.find_children("DioramaCase", "Control", true, false):
		if (lens as Control).is_visible_in_tree():
			found.append(lens)
	return found


## L’écran posé au-dessus couvre toute la vue et se dessine après chaque élément de la maquette :
## ni z_index plus haut, ni place plus tardive dans l’arbre.
func _covers(overlay: Control, lens: Control) -> bool:
	if overlay == null or not overlay.is_visible_in_tree():
		return false
	if not overlay.get_global_rect().grow(1.0).encloses(Rect2(Vector2.ZERO, overlay.get_viewport_rect().size)):
		return false
	var overlay_z := _absolute_z(overlay)
	for item: Node in [lens] + lens.find_children("*", "CanvasItem", true, false):
		if item is CanvasItem and (item as CanvasItem).is_visible_in_tree() and _absolute_z(item) > overlay_z:
			return false
	var common: Node = lens
	while common != null and not common.is_ancestor_of(overlay):
		common = common.get_parent()
	var lens_branch: Node = lens
	while lens_branch.get_parent() != common:
		lens_branch = lens_branch.get_parent()
	var overlay_branch: Node = overlay
	while overlay_branch.get_parent() != common:
		overlay_branch = overlay_branch.get_parent()
	return overlay_branch.get_index() > lens_branch.get_index()


func _absolute_z(item: CanvasItem) -> int:
	var z := item.z_index
	var node: Node = item
	while (node as CanvasItem).z_as_relative and node.get_parent() is CanvasItem:
		node = node.get_parent()
		z += (node as CanvasItem).z_index
	return z
