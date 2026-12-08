extends "res://tests/support/ui_test.gd"

const Game = preload("res://main.tscn")
const GameValley = preload("res://scripts/game_valley.gd")
const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Ui = preload("res://scripts/ui.gd")
const Strategy = preload("res://scripts/strategy.gd")
const Territory = preload("res://scripts/territory.gd")
const HexAtlas = preload("res://scripts/hex_atlas.gd")
const HexMap = preload("res://scripts/territory_map.gd")
const Bots = preload("res://scripts/bot_cities.gd")
const Commerce = preload("res://scripts/commerce.gd")
const Diplomacy = preload("res://scripts/diplomacy.gd")
const CityFixture = preload("res://tests/support/city_fixture.gd")

class BotValleyHost extends GameValley:
	var clock := 1_800_000_000

	func _timestamp() -> int:
		return clock


func _run() -> void:
	root.size=Vector2i(390,844)
	root.content_scale_size=root.size
	# Ces scénarios sont écrits sur la géographie historique ; la vallée v2 a ses propres tests.
	HexMap.new_games = HexMap.HISTORIC
	if "--atlas-only" in OS.get_cmdline_user_args():
		await _verify_render_cache()
		await _finish("atlas · cadrage, filtres, masques et climat",[])
		return
	if "--markers-only" in OS.get_cmdline_user_args():
		for portrait: Vector2i in [Vector2i(430, 932), Vector2i(390, 844)]:
			await _verify_local_markers(portrait, _test_folder.path_join("reperes-%d" % portrait.x))
		await _finish("repères de ressources en vue locale", ["reperes-430", "reperes-390"])
		return
	if "--commerce-only" in OS.get_cmdline_user_args():
		for portrait: Vector2i in [Vector2i(430, 932), Vector2i(390, 844)]:
			await _verify_trade_routes(portrait, _test_folder.path_join("commerce-%d" % portrait.x))
		await _finish("routes commerciales · interface", ["commerce-430", "commerce-390"])
		return
	if "--portrait-only" in OS.get_cmdline_user_args():
		for portrait: Vector2i in [Vector2i(430, 932), Vector2i(390, 844)]:
			await _verify_portrait_recipe(portrait, _test_folder.path_join("portrait-%d" % portrait.x))
		await _finish("recette portrait de la carte v2", ["portrait-430", "portrait-390"])
		return
	var screenshot_dir := _screenshot_dir()
	await _verify_map(screenshot_dir)
	await _verify_render_cache()
	await _verify_render_power()
	await _verify_closed_map_views()
	await _verify_territory_game(_test_folder.path_join("territoires"), screenshot_dir)
	await _verify_bourg_sheet(_test_folder.path_join("bourg"), screenshot_dir)
	await _verify_bot_cities(_test_folder.path_join("bots"), screenshot_dir)
	await _verify_unstable_tile(_test_folder.path_join("influence"))
	for portrait: Vector2i in [Vector2i(430, 932), Vector2i(390, 844)]:
		await _verify_portrait_recipe(portrait, _test_folder.path_join("portrait-%d" % portrait.x))
		await _verify_local_markers(portrait, _test_folder.path_join("reperes-%d" % portrait.x))
		await _verify_trade_routes(portrait, _test_folder.path_join("commerce-%d" % portrait.x))
	root.size = Vector2i(390, 844)
	root.content_scale_size = root.size
	_finish("ui_map", ["territoires", "bourg", "bots", "influence", "portrait-430", "portrait-390", "reperes-430", "reperes-390",
		"commerce-430", "commerce-390"])


## Cases à ressource dont le centre tombe dans la partie libre de la carte (sous le bandeau, au-dessus
## de la légende) et, parmi elles, celles qui portent leur repère.
func _marker_coverage(atlas: HexAtlas) -> Dictionary:
	var free: Rect2 = atlas.SafeArea.bounds(atlas.size, atlas.safe_insets)
	for blocker: Rect2 in atlas._occlusion:
		if not blocker.has_area():
			continue
		if blocker.position.y <= 0.5:
			var top := maxf(free.position.y, blocker.end.y)
			free = Rect2(free.position.x, top, free.size.x, free.end.y - top)
		else:
			free.size.y = minf(free.size.y, blocker.position.y - free.position.y)
	var missing: Array[String] = []
	var wanted := 0
	for cell: Vector2i in atlas._flat_cells:
		var id := HexMap.key(cell)
		if not free.has_point(atlas.screen_for_cell(id)):
			continue
		if not atlas._essences.has(id) and HexMap.deposit(id, atlas._profile).is_empty():
			continue
		wanted += 1
		if not atlas._deposit_markers.has(id):
			missing.append(id)
	return {"wanted": wanted, "missing": missing, "shown": wanted - missing.size()}


## Bug de Kévin (2026-12-06) : en vue locale, seuls 7 ou 8 repères de ressources apparaissaient autour
## du centre de l’écran et la tache suivait le glissement. Chaque case à ressource visible porte
## maintenant son repère, pendant le glissement et le pincement ; le bandeau reste en place.
func _verify_local_markers(portrait: Vector2i, folder: String) -> void:
	root.size = portrait
	root.content_scale_size = portrait
	var pinned := HexMap.new_games
	HexMap.new_games = HexMap.CURRENT
	var tag := "%d × %d" % [portrait.x, portrait.y]
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	game.tutorial.skip()
	HexMap.new_games = pinned
	game.navigate("territoires")
	for frame in 4:
		await process_frame
	var map = game.map
	var atlas: HexAtlas = map.atlas
	atlas.show_local()
	await process_frame
	var coverage := _marker_coverage(atlas)
	_expect(coverage.wanted >= 40 and coverage.missing.is_empty(),
		"%s · vue locale : chaque case à ressource visible a son repère (%d / %d, manquent %s)" % [tag, coverage.shown, coverage.wanted, coverage.missing.slice(0, 6)])
	var groups := atlas._secondary.filter(func(pin: Dictionary) -> bool: return pin.family == "deposits" and pin.members.size() > 1)
	_expect(groups.is_empty(), "%s · en vue locale, un repère de gisement désigne une seule case" % tag)
	var others := atlas._secondary.filter(func(pin: Dictionary) -> bool: return pin.family != "deposits")
	_expect(others.size() <= 8, "%s · armées et caravanes gardent leur budget de 8 repères" % tag)
	# Repères tous à la même place dans leur case : deux repères voisins ne se chevauchent pas.
	var overlaps := 0
	var rects: Array = atlas._deposit_markers.values()
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			if (rects[i] as Rect2).grow(-0.5).intersects(rects[j]):
				overlaps += 1
	_expect(overlaps == 0, "%s · les repères de gisement ne se chevauchent pas (%d)" % [tag, overlaps])
	# Un vrai glissement à la souris, bouton tenu : les repères suivent leurs cases, sans s’effondrer,
	# et le bandeau « Val des Brumes » reste affiché à sa place.
	var banner: Rect2 = map._atlas_bar.get_global_rect()
	var start: Vector2 = atlas.get_global_transform_with_canvas() * (atlas.size * 0.5)
	var follow: Vector2 = atlas.screen_for_cell(atlas._deposit_markers.keys()[0])
	var follow_id: String = atlas._deposit_markers.keys()[0]
	var follow_offset: Vector2 = (atlas._deposit_markers[follow_id] as Rect2).get_center() - follow
	_send_mouse_button(start, true)
	var at := start
	var lowest: int = coverage.shown
	var steady := true
	var banner_kept := true
	for step in 12:
		var move := Vector2(-3.0, 4.0)
		at += move
		var motion := InputEventMouseMotion.new()
		motion.position = at
		motion.global_position = at
		motion.relative = move
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(motion, true)
		await process_frame
		var now := _marker_coverage(atlas)
		lowest = mini(lowest, now.shown)
		steady = steady and now.missing.is_empty()
		banner_kept = banner_kept and map._atlas_bar.is_visible_in_tree() and map._atlas_bar.get_global_rect() == banner
	var dragged: bool = atlas._dragged
	_send_mouse_button(at, false)
	await process_frame
	_expect(dragged and atlas.is_camera_offset(), "%s · le glissement déplace la carte" % tag)
	_expect(steady and lowest >= coverage.shown * 0.85,
		"%s · pendant le glissement, toutes les cases visibles gardent leur repère (au plus bas %d, au départ %d)" % [tag, lowest, coverage.shown])
	_expect(banner_kept and map._atlas_bar.is_visible_in_tree(),
		"%s · le bandeau « Val des Brumes » reste affiché à sa place pendant et après le glissement" % tag)
	_expect(map.selected_cell.is_empty(), "%s · un glissement n’ouvre aucune case" % tag)
	if atlas._deposit_markers.has(follow_id):
		var moved: Vector2 = (atlas._deposit_markers[follow_id] as Rect2).get_center() - atlas.screen_for_cell(follow_id)
		_expect(moved.distance_to(follow_offset) < 0.75, "%s · un repère reste à la même place dans sa case pendant le glissement" % tag)
	# Pincement léger (on reste en vue locale) : couverture complète, même nombre de repères à l’échelle près.
	atlas._zoom_at(atlas.size * 0.5, 1.12)
	await process_frame
	var pinched := _marker_coverage(atlas)
	_expect(atlas.zoom_band() == "local" and pinched.missing.is_empty() and pinched.wanted >= 30,
		"%s · après un pincement, chaque case à ressource visible garde son repère (%d / %d)" % [tag, pinched.shown, pinched.wanted])
	_expect(map._atlas_bar.is_visible_in_tree() and map._atlas_bar.get_global_rect() == banner,
		"%s · le bandeau reste en place après le pincement" % tag)
	# Le rendu retenu ne se repeint pas pendant un petit glissement : les secteurs restent en cache.
	var stats: Dictionary = atlas.render_cache_stats()
	atlas.restore_camera(atlas.camera_state() + Vector3(6, -4, 0))
	await process_frame
	_expect(atlas.render_cache_stats().landform_draws == stats.landform_draws,
		"%s · un petit glissement ne repeint pas le relief" % tag)
	# Vue régionale : affichage sobre, sans gisement (aucune tache au centre).
	atlas.show_region()
	await process_frame
	_expect(atlas._deposit_markers.is_empty(), "%s · la vue régionale reste sobre : aucun repère de gisement" % tag)
	game.free()
	await process_frame


## Carte v2 · lot 6 — recette portrait d’une nouvelle partie (vallée v2) sur 430 × 932 et 390 × 844 :
## cibles de 44 pt, noms longs, trois bascules sur une ligne, fiche compacte au-dessus du dock,
## retour au point touché et focus, contrôle sans pince, niveaux de gris et mouvement réduit
## demandé pendant la transition.
func _verify_portrait_recipe(portrait: Vector2i, folder: String) -> void:
	root.size = portrait
	root.content_scale_size = portrait
	var pinned := HexMap.new_games
	HexMap.new_games = HexMap.VALLEY_V2
	var former_reader := Ui.Motion.Transition._reduce_motion_reader
	var reduce := [false]
	Ui.Motion.set_reduce_motion_reader(func() -> bool: return reduce[0])
	var tag := "%d × %d" % [portrait.x, portrait.y]
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	game.tutorial.skip()
	HexMap.new_games = pinned
	var atlas_data: Dictionary = game.territory_map()
	_expect(HexMap.profile_of(atlas_data) == HexMap.VALLEY_V2, "%s · la nouvelle partie reçoit la vallée v2" % tag)
	# Noms longs : la capitale et un bourg reçoivent des noms de 26 et 30 caractères.
	var long_capital := "Pandagart-sur-Brume-Ardente"
	atlas_data["cities"]["0:0"]["name"] = long_capital
	atlas_data["tiles"]["-1:1"] = {"city": "-1:1", "building": "prevot", "level": 2}
	atlas_data["cities"]["-1:1"] = {"name": "Les Jardins du Pont-aux-Lanternes", "seat": "1", "population": 4_000,
		"food": 30_000.0, "specialty": "vivres", "hungry": false}
	game.navigate("territoires")
	for frame in 4:
		await process_frame
	var map = game.map
	var atlas = map.atlas
	var screen: Rect2 = game.get_viewport_rect()
	var dock := game.find_child("NavigationRail", true, false) as Control
	# 1. Cibles de 44 pt : ⚙ du bandeau, « Ma capitale », échelle et dock.
	var controls: Array[Control] = [game.shell.settings_button, map._home, map._scale]
	if dock != null:
		for button: Button in dock.find_children("*", "Button", true, false):
			if button.is_visible_in_tree():
				controls.append(button)
	for control: Control in controls:
		_expect(control.is_visible_in_tree(), "%s · commande visible · %s" % [tag, control.accessibility_name])
		var target := root.get_final_transform() * control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)
		_expect(target.size.x >= 44.0 and target.size.y >= 44.0 and screen.encloses(control.get_global_rect()),
			"%s · cible de 44 pt · %s (%s)" % [tag, control.accessibility_name if not control.accessibility_name.is_empty() else str(control.get("text")), target.size])
	# 2. Écran épuré : ni barres de compteurs, ni « ? », ni Lieux, ni Jouer à deux, ni filtres ;
	# la carte occupe l’écran entre le bandeau du nom de la vallée et la légende au-dessus du dock.
	var hidden := []
	for id: String in ["ResourceBar", "AideEcran"]:
		var node := game.find_child(id, true, false) as Control
		if node != null and node.is_visible_in_tree():
			hidden.append(id)
	for control: Control in game.shell.frame.find_children("*", "Button", true, false):
		if control.is_visible_in_tree() and str(control.text) in ["?", "Lieux", "Jouer à deux", "Votre vallée", "Gisements", "Armées", "Commerce"]:
			hidden.append(control.text)
	_expect(hidden.is_empty(), "%s · la carte épurée n’affiche ni compteurs, ni « ? », ni Lieux, ni filtres : %s" % [tag, hidden])
	var banner: Rect2 = map._atlas_bar.get_global_rect()
	var legend: Rect2 = map._atlas_legend.get_global_rect()
	var stage: Rect2 = game.shell.stage_space.get_global_rect()
	_expect(banner.position.y <= float(game.safe_insets.y) + 6.0 and stage.position.y <= banner.end.y + 6.0
		and absf(stage.end.y - legend.position.y) <= 6.0 and legend.end.y <= dock.get_global_rect().position.y + 0.5,
		"%s · la carte va du bandeau (%s) à la légende (%s) au-dessus du dock" % [tag, banner, legend])
	_expect(game.shell.settings_button.get_parent() == map.settings_slot
		and banner.encloses(game.shell.settings_button.get_global_rect()), "%s · ⚙ s’installe au bout du bandeau" % tag)
	# 3. Noms longs : cartouche borné et rattaché à sa ville.
	var capital_rect: Rect2 = atlas._label_rects.get("0:0", Rect2())
	_expect(capital_rect.size.x > 0.0 and capital_rect.size.x <= 139.0 * atlas.size.x / screen.size.x + 0.5
		and Rect2(Vector2.ZERO, atlas.size).encloses(capital_rect),
		"%s · le cartouche du nom long reste borné à l’écran (%s)" % [tag, capital_rect])
	# 4. Contrôle sans pince : le sélecteur parcourt les trois échelles, « Ma capitale » recentre.
	var bands := []
	for step in 3:
		map._scale.pressed.emit()
		bands.append(atlas.zoom_band())
	_expect(bands == ["local", "vallee", "region"], "%s · le sélecteur d’échelle donne les trois vues sans pince : %s" % [tag, bands])
	atlas.restore_camera(atlas.camera_state() + Vector3(600, -400, 0))
	map._home.pressed.emit()
	_expect(atlas.screen_for_cell("0:0").distance_to(atlas._anchor()) < 0.5 and atlas.zoom_band() == "region",
		"%s · « Ma capitale » recentre sans geste" % tag)
	# 5. Niveaux de gris : chaque capitale garde un signe propre, pas seulement sa teinte.
	var symbols := {}
	for id: String in atlas._city_info:
		var info: Dictionary = atlas._city_info[id]
		if info.get("kind") == "capital":
			symbols[id] = str(info.get("symbol", ""))
	_expect(symbols.get("0:0", "") != "" and symbols.values().count(symbols["0:0"]) == 1,
		"%s · la capitale du joueur garde un socle unique en niveaux de gris : %s" % [tag, symbols])
	var gray := func(color: Color) -> float: return 0.2126 * color.r + 0.7152 * color.g + 0.0722 * color.b
	_expect(absf(gray.call(HexAtlas.PAPER) - gray.call(HexAtlas.INK)) > 0.5,
		"%s · les cartouches restent lisibles en niveaux de gris" % tag)
	# Cartouche (20 pt) et repère de filtre (23 pt) : un toucher à 8 pt de leur dessin les atteint.
	var unit: float = 1.0 / atlas._points()
	var picked := []
	var record := func(id: String) -> void: picked.append(id)
	atlas.location_selected.disconnect(map.select_cell)
	atlas.location_selected.connect(record)
	var plate: Rect2 = atlas._label_rects.get("0:0", Rect2())
	var near_plate := Vector2(plate.get_center().x, plate.position.y - 8.0 * unit)
	var boxed := false
	for box: Rect2 in atlas._city_boxes.values():
		boxed = boxed or box.has_point(near_plate)
	atlas._pointer(near_plate, true)
	atlas._pointer(near_plate, false)
	_expect(not boxed and not plate.has_point(near_plate) and picked == ["0:0"],
		"%s · le cartouche répond dans sa cible de 44 pt : %s" % [tag, picked])
	# Sans bascule : la vue locale montre d’elle-même les gisements, armées et caravanes.
	atlas.show_local()
	await process_frame
	# Un repère isolé ouvre sa case ; un groupe rapproche la vue sur ses membres.
	var chosen := {}
	var near_marker := Vector2.ZERO
	for item: Dictionary in atlas._secondary:
		var drawn: Rect2 = item.rect
		var point := Vector2(drawn.end.x + 8.0 * unit, drawn.get_center().y)
		var taken := false
		for rect: Rect2 in atlas._label_rects.values() + atlas._city_boxes.values():
			taken = taken or rect.has_point(point)
		for other: Dictionary in atlas._secondary:
			taken = taken or (other != item and atlas.touch_rect(other.rect).has_point(point))
		if not taken:
			chosen = item
			near_marker = point
			break
	if chosen.is_empty():
		_expect(false, "%s · la vue locale affiche un repère dégagé : %s" % [tag, atlas._secondary.size()])
	else:
		var drawn: Rect2 = chosen.rect
		_expect(atlas.touch_rect(drawn).size.x >= 44.0 * unit - 0.01 and atlas.touch_rect(drawn).size.y >= 44.0 * unit - 0.01
			and not drawn.has_point(near_marker), "%s · la cible du repère fait 44 pt" % tag)
		picked.clear()
		var framing: Vector3 = atlas.camera_state()
		atlas._pointer(near_marker, true)
		atlas._pointer(near_marker, false)
		var grouped: bool = chosen.members.size() > 1
		_expect(picked == [chosen.id] if not grouped else (picked.is_empty() and not atlas.camera_state().is_equal_approx(framing)),
			"%s · le repère répond à 8 pt de son dessin (%s) : %s" % [tag, "groupe" if grouped else "case", picked])
	map.show_capital()
	atlas.location_selected.disconnect(record)
	atlas.location_selected.connect(map.select_cell)
	await process_frame
	# 6. Toucher une case, fiche compacte au-dessus du dock, retour au point touché et focus.
	await process_frame
	var before: Vector3 = atlas.camera_state()
	var touched: Vector2 = atlas.get_global_transform_with_canvas() * atlas.screen_for_cell("1:0")
	atlas.grab_focus()
	_atlas_finger(0, true, touched)
	_atlas_finger(0, false, touched)
	# Laisser la plongée (360 ms) et la montée du papier se terminer avant de mesurer.
	await create_timer(0.6).timeout
	await process_frame
	_expect(map.selected_cell == "1:0", "%s · le toucher ouvre la case sous le doigt" % tag)
	var sheet: Control = game.shell.sheet.surface
	var sheet_rect := sheet.get_global_rect()
	_expect(sheet.is_visible_in_tree() and dock != null and sheet_rect.end.y <= dock.get_global_rect().position.y + 0.5
		and screen.encloses(sheet_rect), "%s · fiche compacte au-dessus du dock (%s)" % [tag, sheet_rect])
	var free_rect: Rect2 = game.shell.stage_view_rect(true)
	_expect(free_rect.size.y >= 160.0, "%s · la maquette garde %.0f pt au-dessus de la fiche" % [tag, free_rect.size.y])
	# Mesure de recette : 285 pt sur les deux tailles (cible de la proposition 220–254 pt), consignée
	# dans docs/equilibrage.md. La fiche ne dépasse jamais la moitié de l’écran.
	_expect(sheet_rect.size.y <= screen.size.y * 0.5, "%s · fiche compacte de %.0f pt, sous la moitié de l’écran" % [tag, sheet_rect.size.y])
	game.dismiss_details()
	var deadline := Time.get_ticks_msec() + 2000
	while is_instance_valid(map._inspection) and Time.get_ticks_msec() < deadline:
		await process_frame
	_expect(atlas.camera_state().is_equal_approx(before), "%s · retour exact au cadrage touché" % tag)
	_expect(root.gui_get_focus_owner() == atlas, "%s · le focus revient à la carte" % tag)
	# 7. « Réduire les animations » demandé pendant la plongée : pose finale, retour exact.
	map.select_cell("1:-1")
	await process_frame
	reduce[0] = true
	game.shell.refresh_motion_preference()
	game.dismiss_details()
	deadline = Time.get_ticks_msec() + 2000
	while is_instance_valid(map._inspection) and Time.get_ticks_msec() < deadline:
		await process_frame
	_expect(not is_instance_valid(map._inspection) and map._camera_flight == null,
		"%s · le mode réduit en cours de transition termine la scène" % tag)
	_expect(atlas.camera_state().is_equal_approx(before), "%s · le mode réduit restitue le cadrage d’un coup" % tag)
	map.select_cell("1:-1")
	_expect(map._camera_flight == null, "%s · en mode réduit, l’ouverture saute directement à la pose finale" % tag)
	game.dismiss_details()
	deadline = Time.get_ticks_msec() + 2000
	while is_instance_valid(map._inspection) and Time.get_ticks_msec() < deadline:
		await process_frame
	game.free()
	await process_frame
	Ui.Motion.set_reduce_motion_reader(former_reader)


## Cité établie (12 habitants, Académie 1 : capacité 8) qui tient neuf cases : la plus
## lointaine, l’Affleurement des Silex (3:-1), devient instable dès l’ouverture.
static func unstable_city(now: int) -> World:
	var seeded := CityFixture.established(now - 60)
	seeded.strategy_data["premiere_lanterne"] = {"phase": "done", "skipped": true, "visits": {}}
	var atlas: Dictionary = Territory.map_state(seeded)
	for id: String in ["1:0", "1:-1", "0:-1", "-1:0", "-1:1", "2:0", "2:-1", "3:-1"]:
		atlas["tiles"][id] = {"city": "0:0", "building": "", "level": 0}
	return seeded


func _verify_unstable_tile(folder: String) -> void:
	_expect(Store.new(folder).save(unstable_city(int(Time.get_unix_time_from_system()))), "La cité trop étendue est sauvegardée")
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	_press(game, "Territoires")
	game.render(true)
	var plot: Dictionary = Territory.tile(game.world, "3:-1")
	_expect(plot.has(HexMap.UNSTABLE_KEY), "La case la plus lointaine est instable à l’ouverture")
	var header := game.find_child("CapaciteInfluence", true, false) as Label
	_expect(header != null and header.is_visible_in_tree() and header.text == "Influence 9 / 8 · 1 case instable",
		"L’écran des territoires affiche la capacité d’influence")
	await process_frame
	# Le bandeau partage sa rangée avec ⚙ seulement : la ligne d’influence tient avant lui.
	var gear: Button = game.shell.settings_button
	_expect(gear.is_visible_in_tree() and gear.get_global_rect().end.x <= root.size.x
		and header.get_global_rect().end.x <= gear.get_global_rect().position.x,
		"L’influence reste lisible à côté de ⚙ dans le bandeau de la carte")
	game.map.select_cell("3:-1")
	var status := game.shell.options.find_child("CaseInstable", true, false) as Label
	_expect(status != null and status.visible and status.text.begins_with("Instable : il manque 2 000 habitants"),
		"La fiche de la case indique les habitants manquants")
	_press(game, "Fermer")
	game.map.select_cell("3:0")
	var warning := game.shell.options.find_child("AlerteInfluence", true, false) as Label
	_expect(warning != null and warning.text.begins_with("Influence 9 / 8"),
		"Avant un rattachement, la fiche prévient que la capacité est dépassée")
	game.free()
	await process_frame


func _verify_render_cache() -> void:
	var original_size:=root.size
	var original_scale:=root.content_scale_size
	root.size=Vector2i(390,844)
	root.content_scale_size=root.size
	var map:=HexAtlas.new()
	map.size=Vector2(390,844)
	var data:=Territory.new_map(1_800_000_000,true,HexMap.HISTORIC)
	map.sync(data,"2","")
	root.add_child(map)
	await process_frame
	await process_frame
	_expect(map.zoom_band()=="region" and absf(map.cell_width_points()-18.0)<0.2,"Ouverture régionale à 18 pt sur 390")
	_expect(map.screen_for_cell("2:2").distance_to(map._anchor())<.05,"La région s’ouvre sur le siège connecté")
	var home_color:=map._owner_color("0:0")
	map.sync(data,"1","")
	_expect(map._owner_color("0:0")==home_color and home_color==Color("#b88735"),"Le pigment du propriétaire ne dépend pas de l’observateur")
	_expect(map._deposit_markers.is_empty() and map._secondary.all(func(pin:Dictionary)->bool: return pin.family!="deposits"),"Pas de gisement en région, seulement armées et caravanes")
	await process_frame
	await process_frame
	var signature:=map._stamp
	var borders:Dictionary=map._ownership_sectors.batches.duplicate()
	data.seats["1"]["at"]=123
	data.cities["0:0"]["stock"]={"bois":24}
	map.sync(data,"1","")
	_expect(map._stamp==signature and map._ownership_sectors.batches==borders,"Une livraison préserve les frontières et le dessin des villes")
	data.seats["1"]["claims"]={"essai":{"tile":"1:0"}}
	map.sync(data,"1","1:0")
	_expect(map._pending_claim and map._stamp==signature,"Le rattachement sélectionné apparaît sans invalider les possessions")
	data.seats["1"]["claims"].clear()
	map.sync(data,"1","")
	var first:=map.render_cache_stats()
	await process_frame
	_expect(map.render_cache_stats()==first,"Le relief et les cibles restent retenus à l’image suivante")
	map.show_overview()
	_expect(map._flat_cells.size()==5419 and map._label_rects.size()==8,"Les 5 419 cases et les huit capitales figurent au panorama")
	for d:Vector2i in HexMap.NEIGHBORS:
		var id:=HexMap.key(d*42)
		_expect(map._cell_at(map.screen_for_cell(id))==d*42,"Projection aller-retour du bord "+id)
	var cell_events:=[]
	map.location_selected.connect(func(id): cell_events.append(id))
	var outside:=map._screen(map._position(Vector2i(0,49)))
	map._pointer(outside,true)
	map._pointer(outside,false)
	_expect(cell_events.is_empty(),"Le décor extérieur ne répond pas au toucher")
	map.show_region()
	map.sync_wars({"guerre":{"marches":[{"position":"3:1","path":["3:1","4:1"],"seat":"1","status":"marching","strength":7,"fraction":.4}]}})
	map.sync_caravans([{"origin":"0:0","destination":"-3:0"}])
	# Sans bascule : l’échelle choisit les repères (vallée : aucun ; région : armées et caravanes ;
	# vue locale : les mêmes plus les gisements).
	for band in ["vallee", "region", "local"]:
		match band:
			"vallee": map.show_overview()
			"region": map.show_region()
			_: map.show_local()
		var shown:Dictionary=map.filters_state()
		_expect(map.zoom_band()==band and shown=={"deposits":band=="local","armies":band!="vallee","commerce":band!="vallee"},
			"Repères automatiques en %s : %s"%[band,shown])
		# Le budget vaut pour les repères mobiles (armées, caravanes) ; en vue locale, chaque case
		# à ressource visible porte en plus son repère de gisement.
		var mobile:=map._secondary.filter(func(pin:Dictionary)->bool: return pin.family!="deposits")
		_expect(mobile.size()<=(6 if band=="region" else 8),"Budget partagé de repères mobiles en "+band)
		var seen:={}
		for pin:Dictionary in map._secondary:
			seen[pin.family]=true
			_expect(bool(shown[pin.family]),"Le repère visible appartient à une famille montrée à cette échelle")
		if band=="vallee": _expect(map._secondary.is_empty(),"La vallée entière reste sans repère secondaire")
		if band=="region":
			_expect(seen.has("armies") and seen.has("commerce") and map._deposit_markers.is_empty(),
				"La région montre d’elle-même l’armée en marche et la caravane, sans gisement : %s"%[seen.keys()])
		if band=="local": _expect(seen.has("deposits"),"La vue locale montre les gisements")
	var saved:=map.camera_state()
	var touch:=Vector2(149,385)
	var before:=map._world(touch)
	map._zoom_at(touch,1.10)
	_expect(before.distance_to(map._world(touch))<.001,"Le pincement conserve le point sous le doigt")
	map.restore_camera(saved)
	_expect(saved.is_equal_approx(map.camera_state()),"Retour exact du cadrage")
	map.restore_camera(Vector3(0,0,map._for_width(43)))
	_expect(map.zoom_band()=="local","Zone morte locale à 43 points")
	map.restore_camera(Vector3(0,0,map._for_width(41)))
	_expect(map.zoom_band()=="region","Retour à la région sous 42 points")
	map.restore_camera(Vector3(0,0,map._for_width(45)))
	_expect(map.zoom_band()=="region","Zone morte régionale à 45 points")
	map.restore_camera(Vector3(0,0,map._for_width(47)))
	_expect(map.zoom_band()=="local","Entrée locale au-dessus de 46 points")
	var date:={"year":2026,"month":12,"day":12,"hour":6,"minute":45}
	map.local_clock=func()->Dictionary: return date
	map._set_light()
	_expect(map._winter and float(map._mat.get_shader_parameter("mist"))>.98,"Brume matinale et neige en hiver")
	var river:Image=map.Topography.river_mask.get_image()
	var reach:=Vector2i(HexMap.river_column(-8),-8)
	_expect(HexMap.is_river(reach) and river.get_pixel(reach.x+map.Topography.RADIUS,reach.y+map.Topography.RADIUS).r>.99 and river.get_pixel(map.Topography.RADIUS,map.Topography.RADIUS).r<.01,
		"Le masque de brume suit la rivière réelle et laisse la capitale dégagée")
	date.hour=13
	map._set_light()
	_expect(float(map._mat.get_shader_parameter("mist"))<.001,"La brume se lève à midi")
	var recent:=Territory.new_map(1_800_000_000,true,HexMap.VALLEY_V2)
	map.sync(recent,"2","")
	map.show_region()
	_expect(map.screen_for_cell(recent.seats["2"].capital).distance_to(map._anchor())<.05 and map._profile==HexMap.VALLEY_V2,"Profil récent et nouvelle capitale alliée")
	_expect(map._essences==HexMap.essence_deposits(HexMap.VALLEY_V2) and map._deposit_cache.is_empty(),"Relecture des ressources du profil après reconnexion")
	map.sync(data,"2","")
	_expect(map._essences==HexMap.essence_deposits(HexMap.HISTORIC),"Retour à la géographie historique")
	map.free()
	root.size=original_size
	root.content_scale_size=original_scale


func _verify_render_power() -> void:
	var former := OS.low_processor_usage_mode
	var game = Game.instantiate()
	game.save_folder = _test_folder
	root.add_child(game)
	_press(game, "Territoires")
	await create_timer(0.85).timeout
	_expect(OS.low_processor_usage_mode, "Une carte immobile passe en mode basse consommation")
	var point: Vector2 = game.map.atlas.get_global_transform_with_canvas() * game.map.atlas.screen_for_cell("1:0")
	_atlas_finger(0, true, point)
	_expect(not OS.low_processor_usage_mode, "Le premier geste réveille le rendu dès l’appui")
	_atlas_finger(0, false, point)
	var was_rendering := RenderingServer.render_loop_enabled
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_expect(not RenderingServer.render_loop_enabled, "Le passage en arrière-plan suspend le rendu")
	game.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_expect(RenderingServer.render_loop_enabled == was_rendering and not OS.low_processor_usage_mode,
		"Le retour au premier plan restaure le rendu à pleine vitesse")
	game.free()
	_expect(OS.low_processor_usage_mode == former, "La fermeture de la partie restitue le mode précédent")


func _verify_closed_map_views() -> void:
	var game = Game.instantiate()
	game.save_folder = _test_folder
	root.add_child(game)
	_press(game, "Territoires")
	game.map.select_cell("1:0")
	var panel: WeakRef = weakref(game.shell.options)
	game.dismiss_details()
	await create_timer(0.25).timeout
	await process_frame
	_expect(panel.get_ref() == null, "La fermeture libère le contenu de la fiche de case")
	game.map.select_cell("0:0")
	var city_sheet: WeakRef = weakref(game.settlement._settlement_body)
	game.dismiss_details()
	await process_frame
	await process_frame
	_expect(city_sheet.get_ref() == null, "La fermeture libère le contenu de la fiche de cité")
	var map_stage: WeakRef = weakref(game.map.atlas)
	_press(game, "Cité")
	await process_frame
	await process_frame
	_expect(map_stage.get_ref() == null, "Quitter la carte libère sa scène et ses couches")
	game.free()


func _verify_territory_game(folder: String, screenshot_dir: String) -> void:
	if not screenshot_dir.is_empty():
		root.size = Vector2i(390, 844)
		await process_frame
	var seeded := CityFixture.established(int(Time.get_unix_time_from_system()) - 1200)
	seeded.resources["vivres"] = 68_000.0
	Territory.prepare(seeded, seeded.now)
	_expect(Territory.perform(seeded, ["claim", "1:0", "0:0"])["ok"], "L’influence peut partir avant la fermeture")
	_expect(Store.new(folder).save(seeded), "L’ordre territorial est sauvegardé")
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	_expect(Territory.tile(game.world, "1:0").get("city") == "0:0", "L’influence a fini de rattacher la case hors ligne")
	_expect(_find_label(game.chronicle.report_view, "Rattachement · Bois des Lanternes") != null,
		"Le bilan de reprise annonce le rattachement")
	_press(game.chronicle.report_view, "Fermer")
	_press(game, "Chronique")
	var recap := game.shell.options.find_child("RevoirBilan", true, false) as Button
	_expect(recap != null and recap.is_visible_in_tree() and _find_label(game.shell.options, "Pendant votre absence") == null,
		"Après fermeture, la Chronique des quêtes garde un lien vers le bilan")
	_press(game.shell.options, "Voir le bilan d’absence")
	_expect(_find_label(game.chronicle.report_view, "Rattachement · Bois des Lanternes") != null,
		"Le lien de la Chronique rouvre le même bilan")
	_press(game.chronicle.report_view, "Fermer")
	_press(game, "Territoires")
	await _select_hex(game, "1:0", screenshot_dir)
	_press(game, "Construire · Scierie")
	_expect(Territory.state(game.world)["work"].has("0:0"), "Le bouton lance un chantier territorial")
	game._advance_world(game.world.now + 70)
	game.render(true)
	_expect(Territory.tile(game.world, "1:0").get("building") == "scierie", "La scierie entre en service")
	_press(game, "Fermer")

	await _select_hex(game, "1:-1", screenshot_dir)
	_press(game, "Rattacher à Pandagart")
	game._advance_world(game.world.now + 65)
	game.render(true)
	_press(game, "Fortin")
	_press(game, "Construire · Fortin")
	game._advance_world(game.world.now + 70)
	game.render(true)
	_expect(Territory.is_protected(game.world, "1:0"), "Le fortin couvre la scierie depuis la carte")
	await _capture(screenshot_dir, "mobile-fortin")
	_press(game, "Fermer")

	await _select_hex(game, "1:1", screenshot_dir)
	_press(game, "Rattacher à Pandagart")
	game._advance_world(game.world.now + 65)
	game.render(true)
	_press(game, "Maison du prévôt")
	_press(game, "Construire · Maison du prévôt")
	game._advance_world(game.world.now + 65)
	game.render(true)
	_press(game, "Recherche")
	_expect(Territory.city(game.world, "1:1").get("specialty") == "recherche", "Le panneau fixe la spécialité du bourg")
	var supply := _find_button(game, "Envoyer 30 000 repas")
	_expect_touch_style(supply)
	_expect(_find_label(game, "Depuis le grenier de Pandagart") != null, "La fiche du bourg indique la provenance des vivres")
	_expect_touch_style(_find_button(game, "Recherche"))
	await _capture(screenshot_dir, "mobile-bourg")
	var food_before: float = game.world.resources["vivres"]
	_press(game, "Envoyer 30 000 repas")
	_expect(Territory.state(game.world)["supplies"].has("1:1")
		and is_equal_approx(game.world.resources["vivres"], food_before - 30_000.0), "Le ravitaillement débite le grenier de la cité")
	_press(game, "Fermer")
	_press(game, "Cité")
	_press_site(game, "academie")
	_press(game.shell.options, "Formation et ateliers")
	_press(game.shell.options, "Cartographie runique")
	_press(game.shell.footer, "Financer la recherche")
	await _capture(screenshot_dir, "mobile-recherche-territoriale")
	game._advance_world(game.world.now + 210)
	game.render(true)
	_expect(Territory.state(game.world)["surveyed"], "Le bourg savant achève la recherche avant le délai normal")
	_press(game, "Territoires")
	await _capture(screenshot_dir, "mobile-territoires-developpes")
	if not screenshot_dir.is_empty():
		root.size = Vector2i(360, 780)
		await process_frame
		_map_gestures(game)
		_double_tap_at(Vector2(24, 200))
		await _select_hex(game, "1:1", screenshot_dir)
		_expect(game.shell.frame.get_combined_minimum_size().x <= game.get_viewport_rect().size.x,
			"La fiche de bourg tient dans le format portrait compact")
		await _capture(screenshot_dir, "mobile-bourg-compact")
	game.free()


func _verify_bourg_sheet(folder: String, screenshot_dir: String) -> void:
	var canvas := root.content_scale_size
	var window := root.size
	root.size = Vector2i(390, 844)
	root.content_scale_size = Vector2i(390, 844)
	var seeded := World.new(int(Time.get_unix_time_from_system()))
	seeded.resources["vivres"] = 68_000.0
	var atlas := Territory.map_state(seeded)
	atlas["cities"]["1:1"] = {"name": "Bourg du Gué", "seat": "1", "population": 12_000,
		"food": 12_000.0, "specialty": "equilibre", "hungry": false}
	atlas["tiles"]["1:1"] = {"city": "1:1", "building": "prevot", "level": 1}
	atlas["tiles"]["1:0"] = {"city": "1:1", "building": "", "level": 0}
	atlas["tiles"]["7:-6"] = {"city": "1:1", "building": "", "level": 0}
	_expect(Store.new(folder).save(seeded), "Le rapport utilise un bourg avec une essence dans sa zone")
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	_press(game, "Territoires")
	await process_frame
	await process_frame
	var map: HexAtlas = game.map.atlas
	var point := map.get_global_transform_with_canvas() * map.screen_for_cell("1:1")
	_atlas_finger(0, true, point)
	_atlas_finger(0, false, point)
	await process_frame
	var sheet := game.find_child("FicheBourg", true, false) as Control
	_expect(sheet != null and sheet.visible and _find_label(sheet, "Bourg du Gué") != null
		and not game.shell.sheet.visible, "Toucher le bourg ouvre sa fiche plein écran")
	if sheet == null:
		game.free()
		root.content_scale_size = canvas
		root.size = window
		return
	_expect(game.get_viewport_rect().size == Vector2(390, 844)
		and sheet.get_global_rect() == game.get_viewport_rect(), "La fiche couvre le portrait de 390 × 844")
	var scroll := sheet.find_child("ContenuBourg", true, false) as ScrollContainer
	_expect(scroll != null and scroll.get_child(0).get_combined_minimum_size().x <= scroll.size.x,
		"Le contenu tient en largeur sans défilement horizontal")
	var granary := sheet.find_child("VivresBourg", true, false) as Label
	_expect(granary != null and granary.text.begins_with("Repas · ")
		and granary.text.contains("−7 840/h · vide dans") and _find_label(sheet, "12 000 habitants · 24 000 places · 0 postes occupés") != null,
		"La fiche indique la population, le solde des vivres et leur autonomie")
	_expect(_find_label(sheet, "Rapport de zone") != null and _find_label(sheet, "Gisements") != null
		and _find_label(sheet, "Bois des Lanternes") != null
		and _find_label(sheet, "Menaces connues") != null and _find_label(sheet, "Essences proches") != null
		and _find_label(sheet, "Site de raid · Lisière des Maraudeurs") != null
		and _find_label(sheet, "Cité bot · Cendrecime") != null, "Le rapport présente les gisements, les vivres, les essences et les menaces")
	await _capture(screenshot_dir, "mobile-bourg-conseils")
	if scroll != null and not screenshot_dir.is_empty():
		scroll.scroll_vertical = int(_find_label(sheet, "Rapport de zone").position.y)
		await _capture(screenshot_dir, "mobile-bourg-rapport")
		scroll.scroll_vertical = 0

	_press(sheet, "Renommer")
	var input := sheet.find_child("NomDuBourg", true, false) as LineEdit
	_expect(input != null and input.has_focus() and input.virtual_keyboard_enabled, "Le champ de nom ouvre la saisie")
	if input != null:
		input.text = "pAnDaGaRt"
		input.text_submitted.emit(input.text)
		var error := _find_label(sheet, "Une autre cité porte déjà ce nom.")
		_expect(error != null and error.autowrap_mode != TextServer.AUTOWRAP_OFF and input.visible
			and Territory.city(game.world, "1:1")["name"] == "Bourg du Gué",
			"Un doublon conserve la saisie et affiche le refus complet")
		await _capture(screenshot_dir, "mobile-bourg-renommer")
		game.settlement.fit_keyboard(340)
		await process_frame
		await process_frame
		var submit := _find_button(sheet, "Valider")
		_expect(is_equal_approx(sheet.get_global_rect().end.y, 504.0)
			and sheet.get_global_rect().encloses(input.get_global_rect()) and submit != null
			and sheet.get_global_rect().encloses(submit.get_global_rect()),
			"Le formulaire tient au-dessus d’un clavier simulé de 340 px")
		game.settlement.fit_keyboard(0)
		input.text = "Les Prés d’Or"
		_press(sheet, "Valider")
		var marker := map.find_child("Hexagone_1_1", true, false) as Button
		_expect(marker != null and marker.text == "Les Prés d’Or" and _find_label(sheet, "Les Prés d’Or") != null,
			"La carte et le titre affichent le nom accepté")

	var advice := sheet.find_child("ConseilsBourg", true, false)
	if advice != null:
		_press(advice, "Ravitailler")
		advice = sheet.find_child("ConseilsBourg", true, false)
		_expect(Territory.state(game.world)["supplies"].has("1:1")
			and _find_button(advice, "Ravitailler") == null, "Le conseil envoie les vivres et se met à jour")
		_press(advice, "Voir sur la carte")
		await create_timer(.30).timeout
		_expect(not sheet.visible and game.shell.sheet.visible and game.map.selected_cell == "1:1"
			and map.screen_for_cell("1:1").is_equal_approx(map.size * Vector2(0.50, 0.42)),
			"Le conseil de suivi centre la carte et ouvre la case du bourg")
	else:
		_expect(false, "La fiche affiche les actions des conseils")

	game.map.select_cell("2:1")
	_expect(_find_button(game, "Rattacher à Les Prés d’Or") != null,
		"La fiche propose d’office la ville la plus proche, au plus faible effort de rattachement")
	if _find_button(game.shell.options, "Les Prés d’Or") != null:
		_press(game.shell.options, "Les Prés d’Or")
	_expect(_find_button(game, "Rattacher à Les Prés d’Or") != null, "La liste de rattachement reprend le nouveau nom")
	_press(game, "Chronique")
	# Journal des événements supprimé (2026-12-06) : le nouveau nom se lit sur la carte et dans les fiches.
	_expect(_find_label(game, "La ville s’appelle désormais Les Prés d’Or.") == null
		and game.find_child("QuetesDesHeros", true, false) != null, "La Chronique ne tient plus le journal des renommages")
	_press(game, "Territoires")
	game.map.select_cell("0:0")
	_press(sheet, "Renommer")
	if input != null:
		input.text = "W".repeat(24)
		_press(sheet, "Valider")
	await process_frame
	await process_frame
	var capital: String = Territory.city(game.world, "0:0")["name"]
	var title := _find_label(sheet, capital)
	_expect(capital == "W".repeat(24) and title != null and sheet.get_global_rect().encloses(title.get_global_rect()),
		"La capitale accepte un titre de 24 caractères larges dans le portrait")
	game.free()
	root.content_scale_size = canvas
	root.size = window


func _verify_bot_cities(folder: String, screenshot_dir: String) -> void:
	var canvas := root.content_scale_size
	var window := root.size
	root.size = Vector2i(390, 844)
	root.content_scale_size = Vector2i(390, 844)
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	var capital: String = HexMap.kingdom_tile("cendres")
	var atlas: Dictionary = game.territory_map()
	Bots.Mind.seed_game(atlas, 1701)
	Bots.ensure(atlas)
	for day in 8:
		game._advance_world(Bots.next_tick(atlas))
		if capital in atlas["bot_tiles"].values():
			break
	var land := str(atlas["bot_tiles"].find_key(capital))
	_expect(atlas["bot_tiles"].has(land), "La carte comporte une terre de Cendrecime")
	_press(game, "Territoires")
	await process_frame
	_expect(game.map.atlas.has_method("_bot_tint") and game.map.atlas._bot_tint(land) == game.map.atlas._bot_tint(capital)
		and game.map.atlas._bot_tint(capital) != game.map.atlas._bot_tint("-3:0")
		and game.map.atlas._bot_tint(capital) != game.map.atlas._bot_tint("-12:10"),
		"Capitale et terres de Cendrecime partagent une teinte distincte de l’Aube et des humains")
	game.map.atlas.restore_camera(Vector3(-62, -60, 0.50))
	await _capture(screenshot_dir, "mobile-cites-bots-carte")
	await _select_hex(game, capital, screenshot_dir)
	_expect(game.shell.sheet_title.text == "Cendrecime", "Le toucher ouvre la fiche de Cendrecime")
	_expect(_find_label(game.shell.sheet.surface, "Pacte des Cendres") != null
		and _find_label(game.shell.options, "Pierre") != null
		and _find_label(game.shell.options, "2 cases") != null,
		"La fiche affiche la faction, la spécialité et la taille actuelle")
	_expect(_find_label(game.shell.options, "Vend") != null and _find_label(game.shell.options, "Recherche") != null
		and _find_label(game.shell.options, "Menace pour Pandagart") != null,
		"La fiche distingue excédents, déficits et menace pour le joueur")
	var capitals := {"aube": "-3:0", "humains": "-12:10", "cendres": capital}
	for id in capitals:
		game.map.select_cell(capitals[id])
		var crest := game.shell.sheet.surface.find_child("Blason_" + id, true, false) as TextureRect
		_expect(crest != null and crest.texture == Ui.BOT_FACTIONS[id]["crest"]
			and _find_label(game.shell.options, Ui.BOT_FACTIONS[id]["motto"]) != null,
			"La cité affiche son blason et sa devise · " + id)
	await _expect_war_layout(game, "La fiche de Cendrecime")
	await _capture(screenshot_dir, "mobile-cites-bots-cendrecime")
	_expect(game.shell._tab_buttons.keys() == ["cité", "territoires", "diplomatie", "expéditions", "chronique"],
		"Diplomatie occupe la troisième place dans le dock")
	_expect(_find_button(game.shell.options, "Déclarer la guerre") == null, "La fiche ne duplique pas la déclaration")
	var link := _find_button(game.shell.options, "Diplomatie")
	_expect(link != null, "La fiche de Cendrecime renvoie vers l’onglet Diplomatie")
	if link == null:
		game.free()
		return
	Bots.Mind.note(atlas, capital, game.territory_seat(), "aid", game.world.now)
	Diplomacy.speak(atlas, {game.territory_seat(): game.world}, capital, game.territory_seat(),
		"thanks", game.world.now, {}, 300)
	link.pressed.emit()
	var row: Node = game.shell.options.find_child("Nation_2_-2", true, false)
	_expect(game.view == "diplomatie" and row != null and _find_label(row, "Paix") != null,
		"L’onglet montre la relation de paix avec Cendrecime")
	var letter: Dictionary = game.world.chronicle[0]
	_expect(row != null and _find_label(row, "Envers vous · Reconnaissante") != null
		and _find_label(row, letter["detail"]) != null,
		"La fiche montre l’humeur en mots et la lettre adressée au siège")
	var declaration := _find_button(row, "Déclarer la guerre") if row != null else null
	_expect(declaration != null, "La ligne de Cendrecime propose de déclarer la guerre")
	if declaration != null:
		declaration.pressed.emit()
		var dialog := _find_confirmation(game)
		_expect(dialog != null and "12 h" in dialog.dialog_text, "La déclaration rappelle le préavis")
		if dialog != null:
			dialog.confirmed.emit()
	var seat: String = game.territory_seat()
	_expect(Diplomacy.declared(atlas, seat, capital, game.world.now), "La déclaration de l’onglet lance la guerre avec préavis")
	atlas[Diplomacy.KEY]["tributes"].append({"payer": capital, "receivers": [seat], "war": "1", "total": 500,
		"paid": 120, "left": 3, "started_at": game.world.now, "next_at": game.world.now + Bots.DAY})
	game.render(true)
	row = game.shell.options.find_child("Nation_2_-2", true, false)
	_expect(row != null and _find_label(row, "Guerre déclarée") != null and _find_button(row, "Proposer la paix") != null
		and _find_button(row, "Déclarer la guerre") == null, "La ligne donne le préavis et propose la paix")
	_expect(_find_label(game.shell.options, "380 écus restants · 3 jours") != null,
		"Le tribut indique le montant restant et les jours restants")
	_expect(_find_label(game.shell.options, "Guerres dans la vallée") != null
		and _find_label(game.shell.options, "Camp A") != null and _find_label(game.shell.options, "Camp B") != null,
		"L’onglet énumère les deux camps de la guerre")
	await _expect_war_layout(game, "L’onglet Diplomatie")
	await _capture(screenshot_dir, "mobile-cites-bots-guerre")
	_press(game, "Territoires")
	game.map.select_cell("-3:0")
	game.map.select_cell(capital)
	_expect(_find_button(game.shell.options, "Envoyer une armée") == null, "Aucune attaque depuis la fiche pendant le préavis")
	Diplomacy.declare(atlas, "-3:0", capital, game.world.now)
	_press(game.shell.options, "Diplomatie")
	row = game.shell.options.find_child("Nation_2_-2", true, false)
	if row != null:
		_press(row, "Proposer la paix")
	_expect(not Diplomacy.opposed(atlas, seat, capital) and Diplomacy.opposed(atlas, "-3:0", capital),
		"La paix proposée depuis l’onglet fait sortir le joueur, son allié reste en guerre")
	atlas.erase(Diplomacy.KEY)
	_press(game, "Territoires")
	game.map.select_cell("-3:0")
	game.map.select_cell(capital)
	_press(game, "Tracer une route")
	var markets: Dictionary = game.map.atlas.trade_plan().get("markets", {})
	_expect(game.view == "territoires" and game.trade.opened and markets.has(capital),
		"La fiche de Cendrecime trace une route sur la carte, son marché parmi les destinations")
	for bot_capital: String in atlas["kingdoms"]:
		_expect(markets.has(bot_capital), "Le marché de %s est une destination possible" % atlas["kingdoms"][bot_capital]["name"])
	_expect(String((game.shell.options.find_child("AucuneDestination", true, false) as Label).text if game.shell.options.find_child("AucuneDestination", true, false) else "").begins_with("Construisez un marché") and markets.values().all(func(open: bool) -> bool: return not open),
		"Sans marché, le tracé dit d’en bâtir un et aucune destination n’est ouverte")
	await _expect_war_layout(game, "Le tracé vers les six cités")
	await _capture(screenshot_dir, "mobile-cites-bots-marche")
	atlas["kingdoms"].erase(capital)
	atlas["bot_tiles"].erase(land)
	atlas["tiles"][capital] = {"city": "0:0", "building": "", "level": 0}
	game.render(false)
	_expect(not game.map.atlas.trade_plan().get("markets", {}).has(capital), "Le marché conquis disparaît des destinations")
	game.dismiss_details()
	_expect(not game.trade.opened, "La croix de la fiche annule le tracé")
	_press(game, "Chronique")
	_expect(game.world.chronicle.any(func(event: Dictionary) -> bool: return event["title"].ends_with(" s’étend") or event["title"] == "Les cités s’étendent"),
		"Une expansion des bots reste connue de la partie (bilan d’absence)")
	_expect(_find_label(game.shell.options, "Les cités s’étendent") == null,
		"La Chronique n’affiche plus le journal : l’expansion se découvre sur la carte")
	await _expect_war_layout(game, "La Chronique des quêtes")
	await _verify_bot_valley(game, folder)
	game.free()
	root.content_scale_size = canvas
	root.size = window


func _verify_bot_valley(game: Control, folder: String) -> void:
	var host := BotValleyHost.new()
	root.add_child(host)
	var port := 32_000 + randi_range(0, 9000)
	var path := folder.path_join("vallee")
	var started := host.serve("127.0.0.1", port, path, ["forme-une", "forme-deux"], 1701) == OK
	_expect(started, "Le serveur du jeu peut enregistrer la chronique des bots")
	if started:
		for city: World in host._worlds.values():
			CityFixture.develop(city)
			# Les cités du jeu suivent l’Académie des sièges : à l’Académie V, elles prennent leurs essences.
			city.levels["academie"] = 5
		var atlas := host.territory_map
		var capital := "2:-2"
		atlas["kingdoms"][capital]["aggressiveness"] = 1.0
		atlas["kingdoms"][capital]["specialty"] = "fer"
		atlas["bot_tiles"]["7:-6"] = capital
		atlas["bot_tiles"]["8:-8"] = "16:-14"
		atlas["tiles"]["1:0"] = {"city": "0:0", "building": "fortin", "level": 5}
		atlas["tiles"]["2:1"] = {"city": "2:2", "building": "fortin", "level": 5, "damaged": true}
		var first_day := Bots.next_tick(atlas)
		host.clock += 21 * Bots.DAY
		var reports := host._advance_valley(host.clock)
		var events: Array = reports.get(2, {}).get("finished", [])
		var shared_history := func(event: Dictionary) -> bool: return event["category"] == "royaumes"
		_expect(host._worlds[1].chronicle.filter(shared_history) == host._worlds[2].chronicle.filter(shared_history),
			"Les événements territoriaux des bots sont partagés entre les deux sièges")
		_expect(events.any(func(event: Dictionary) -> bool:
				return event["title"] == "Cendrecime se spécialise" and event["at"] == first_day),
			"La chronique date la nouvelle spécialité du jour où elle change")
		_expect(events.any(func(event: Dictionary) -> bool: return "prend une essence" in event["title"])
			and events.any(func(event: Dictionary) -> bool: return "conteste un gisement" in event["title"]),
			"La chronique annonce les essences prises et les griefs")
		_expect(events.any(func(event: Dictionary) -> bool:
				var title: String = event["title"]
				var at := int(event["at"])
				return (title == "Les cités s’étendent" or title.ends_with(" s’étend")) \
					and at >= first_day and at <= host.clock and (at - first_day) % Bots.DAY == 0),
			"Le rattrapage de plusieurs jours conserve les dates d’expansion")
		var restored := BotValleyHost.new()
		restored._save_path = host._save_path
		var loaded := restored._load_state(path, host.clock)
		_expect(loaded and restored.territory_map["bot_tiles"] == atlas["bot_tiles"],
			"Le rattrapage est enregistré dans la carte de la vallée")
		if loaded:
			for seat in [1, 2]:
				var history: Array = restored._worlds[seat].chronicle
				for entry: Dictionary in history:
					entry["at"] = int(entry["at"])
				_expect(history == host._worlds[seat].chronicle, "La chronique du siège survit au rechargement")
		restored.free()
		game._valley_seat = 2
		game._valley.join("127.0.0.1", port, 2, "forme-deux")
		var deadline := Time.get_ticks_msec() + 20000  # Large : la vérification tourne parfois sur une machine chargée.
		while not game._remote_play and Time.get_ticks_msec() < deadline:
			await process_frame
		_expect(game._remote_play, "Lunargent rejoint le serveur du jeu")
		if game._remote_play:
			_press(game, "Territoires")
			game.map.select_cell(capital)
			_expect(_find_label(game.shell.options, "Menace pour Lunargent") != null
				and _find_label(game.shell.options, "Hostile") != null,
				"La menace ignore le fortin allié et le fortin endommagé")
			atlas["tiles"]["2:1"].erase("damaged")
			game._valley.refresh()
			deadline = Time.get_ticks_msec() + 20000  # Large : la vérification tourne parfois sur une machine chargée.
			while _find_label(game.shell.options, "Méfiante") == null and Time.get_ticks_msec() < deadline:
				await process_frame
			_expect(_find_label(game.shell.options, "Méfiante") != null, "Un fortin intact diminue la menace du siège")
			var found := false
			for cell: String in atlas["kingdoms"]:
				var bot: Dictionary = atlas["kingdoms"][cell]
				var grievances: Dictionary = bot["grievances"]
				if grievances.is_empty():
					continue
				var site: String = grievances.keys()[0]
				var essence: String = game.world.resource_name(HexMap.deposit(site)["resource"])
				var rival: String = atlas["kingdoms"][grievances[site]["against"]]["name"]
				game.map.select_cell(cell)
				found = _find_label(game.shell.options, "Convoite « %s » à %s · terres de %s." % [essence, HexMap.title(site), rival]) != null
				break
			_expect(found, "La fiche indique le gisement convoité et la cité qui le détient")
			_press(game, "Chronique")
			_expect(game.world.chronicle == host._worlds[2].chronicle, "La chronique du siège provient de la vallée")
		game._valley.leave()
	host.free()
	DirAccess.remove_absolute(path.path_join("carte-vallee.json"))
	DirAccess.remove_absolute(path)


func _verify_map(screenshot_dir: String) -> void:
	var game = Game.instantiate()
	game.save_folder = _test_folder
	root.add_child(game)
	game.tutorial.skip()
	await process_frame
	_press(game, "Territoires")
	var castle_ground: Vector2 = game.map.atlas.screen_for_cell("0:0")
	var forest_ground: Vector2 = game.map.atlas.screen_for_cell("1:0")
	_expect(is_equal_approx(forest_ground.y,castle_ground.y), "Les cases d’une même rangée partagent le référentiel des frontières et du toucher")
	await _capture(screenshot_dir, "mobile-monde")
	if not screenshot_dir.is_empty():
		var roof: Vector2 = game.map.atlas.get_global_transform_with_canvas() * (castle_ground + Vector2(16, -35))
		_send_mouse_button(roof, true)
		_send_mouse_button(roof, false)
		_expect(game.map.selected_cell == "0:0", "Toucher le toit ouvre la capitale")
		_press(game, "Fermer")
	await process_frame
	var free:Rect2=game.shell.stage_space.get_global_rect()
	var map_point:=free.position+free.size*Vector2(.08,.59)
	_double_tap_at(map_point)
	_expect(game.map.atlas.is_camera_offset(), "La vue d’ensemble dézoome jusqu’à la carte entière")
	_expect(_find_button(game, "Recentrer") == null, "L’Atlas n’affiche aucun bouton Recentrer")
	await _capture(screenshot_dir, "mobile-atlas")
	_double_tap_at(map_point)
	_expect(not game.map.atlas.is_camera_offset(), "Le double-toucher recentre l’Atlas")
	await _select_hex(game, "1:0", screenshot_dir)
	_expect(game.map.selected_cell == "1:0", "Toucher une case hexagonale ouvre son panneau")
	_expect(_find_button(game, "Rattacher à Pandagart") != null, "Un terrain voisin peut être rattaché à la capitale")
	_press(game, "Fermer")
	game.map.atlas.focus_cell(HexMap.kingdom_tile("cendres",HexMap.profile_of(game.territory_map())))
	await process_frame
	_press(game, "Cendrecime")
	_expect(game.bot_city.selected_faction == "cendres", "Le joueur peut sélectionner une cité rivale")
	_press(game, "Prêter allégeance")
	var dialog := _find_confirmation(game)
	_expect(dialog != null, "Le choix irréversible demande confirmation")
	if dialog != null:
		dialog.confirmed.emit()
	_expect(game.world.allegiance == "cendres", "Le choix confirmé établit l’allégeance")
	await _capture(screenshot_dir, "mobile-territoires")
	var resources: Dictionary = game.world.resources.duplicate()
	game.world.lots["porte"] = "marche"
	game.world.lot_levels["porte"] = 1
	_press(game, "Tracer une route")
	_press(game.shell.footer, "Ouvrir la route")
	var routes := Commerce.routes_of(game.territory_map(), "1")
	_expect(routes.size() == 1 and game.territory_map()[Commerce.KEY]["routes"][routes[0]]["market"] == HexMap.kingdom_tile("cendres", HexMap.profile_of(game.territory_map())),
		"Une route commerciale vers Cendrecime s’ouvre depuis sa fiche")
	_expect(game.world.resources["herbes"] >= resources["herbes"] and game.world.resources["cristaux"] >= resources["cristaux"],
		"Ouvrir la route ne prélève aucune marchandise")
	await _capture(screenshot_dir, "mobile-marche")
	game.free()


## Recette des routes commerciales (interface du 2026-12-06), sur chaque taille d’iPhone : bâtir un
## marché de case (coût, durée), sa fiche (« 0 / 2 »), tracer une route vers son propre marché puis
## vers une cité du jeu (gain par heure, aller-retour, terres étrangères, risque), affecter une escorte,
## voir les caravanes sur la carte selon l’échelle, une caravane perdue, modifier puis supprimer une
## route, et la même fiche dans la cité. shots : dossier des captures (tests/commerce_capture.gd).
func _verify_trade_routes(portrait: Vector2i, folder: String, shots := "") -> void:
	root.size = portrait
	root.content_scale_size = portrait
	var tag := "%d × %d" % [portrait.x, portrait.y]
	var market := "-1:2"
	var bot := "2:-2"
	var city := CityFixture.established(int(Time.get_unix_time_from_system()) - 60)
	Strategy.ensure(city)
	city.strategy_data["premiere_lanterne"] = {"phase": "done", "skipped": true, "visits": {}}
	city.lots["porte"] = "marche"
	city.lot_levels["porte"] = 1
	city.strategy_data["units"]["garde"] = 6
	for id in ["bois", "herbes"]:
		city.resources[id] = float(city.storage_capacity(id))
	var map := Territory.map_state(city, city.now, HexMap.HISTORIC)
	map["tiles"][market] = {"city": "0:0", "building": "", "level": 0}
	_expect(Store.new(folder).save(city), "%s · cité établie enregistrée" % tag)
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	await process_frame
	game.tutorial.skip()
	if not shots.is_empty():
		game.safe_insets = Vector4i(0, 59, 0, 34)
		game.shell.fit_safe_area()
	var atlas_state: Dictionary = game.territory_map()

	# 1. Bâtir un marché sur une case tenue, depuis sa fiche : coût et durée comme les autres bâtiments.
	game.map.focus_cell_details(market)
	await process_frame
	var site := game.shell.options.find_child("Chantier_marche", true, false) as Button
	_expect(site != null, "%s · le marché fait partie des chantiers de la case" % tag)
	if site != null:
		site.pressed.emit()
	_expect(_find_label(game.shell.options, "Coût") != null and _find_label(game.shell.footer, Commerce.Format.duration(55)) != null,
		"%s · le chantier du marché affiche son coût et sa durée" % tag)
	_press(game.shell.footer, "Construire · Marché")
	game._advance_world(game.world.now + 600)
	game.render(true)
	_expect(atlas_state["tiles"][market].get("building") == "marche" and int(atlas_state["tiles"][market].get("level", 0)) == 1,
		"%s · le marché de case est bâti" % tag)

	# 2. Fiche du marché : niveau, routes tenues sur possibles, « Nouvelle route ».
	await _settle_trade()
	_expect(_fact(game.shell.options, "RoutesTenues") == "0 / 2" and _find_label(game.shell.options, "Marché · Niveau 1") != null,
		"%s · la fiche du marché donne son niveau et ses routes (0 / 2 : Halles I + marché I)" % tag)
	await _expect_fits(game, tag + " · fiche du marché")
	await _reveal_routes(game)
	await _capture(shots, "1-fiche-du-marche")
	_press(game.shell.options, "Nouvelle route")
	await _settle_trade()
	var plan: Dictionary = game.map.atlas.trade_plan()
	_expect(game.view == "territoires" and game.trade.opened and plan.get("markets", {}).get(market, false)
		and plan.get("markets", {}).get(bot, false) and game.shell.options.find_child("Destination_" + market.replace(":", "_"), true, false) != null,
		"%s · « Nouvelle route » ouvre la carte, marchés atteignables mis en valeur" % tag)
	_expect(not game.map._atlas_legend.visible, "%s · pendant le tracé, ni légende ni bouton de filtre" % tag)
	await _expect_fits(game, tag + " · choix de la destination")
	await _capture(shots, "2-choisir-sur-la-carte")

	# 3. Route vers son propre marché, choisie d’un toucher sur la carte.
	var atlas: HexAtlas = game.map.atlas
	var point: Vector2 = atlas.screen_for_cell(market)
	if atlas.free_area().has_point(point):
		var global := atlas.get_global_transform_with_canvas() * point
		_send_mouse_button(global, true)
		_send_mouse_button(global, false)
	else:
		game.map.select_cell(market)
	await _settle_trade()
	_expect(game.trade.destination == market and atlas.trade_plan().get("path", []).size() > 1,
		"%s · toucher le marché le choisit et trace le chemin prévu" % tag)
	_expect(_fact(game.shell.options, "GainEstime").ends_with("écus/h") and not _fact(game.shell.options, "AllerRetour").is_empty()
		and _fact(game.shell.options, "CasesEtrangeres") == "Aucune" and not _fact(game.shell.options, "Risque").is_empty()
		and game.shell.options.find_child("Escorte_garde", true, false) != null,
		"%s · avant de valider : gain par heure, aller-retour, terres étrangères, risque et escorte" % tag)
	await _expect_fits(game, tag + " · route vers son marché")
	await _capture(shots, "3-route-vers-son-marche")
	_press(game.shell.footer, "Ouvrir la route")
	await _settle_trade()
	var own_route: String = game.trade.route_id
	_expect(not own_route.is_empty() and Commerce.routes_of(atlas_state, "1") == [own_route]
		and String((game.shell.options.find_child("EtatCaravane", true, false) as Label).text).begins_with("Retour dans"),
		"%s · la route s’ouvre et sa fiche suit la caravane" % tag)
	_expect(atlas.trade_routes().size() == 1 and not atlas.trade_routes()[0]["spot"].is_empty(),
		"%s · la caravane part sur la carte" % tag)
	game.dismiss_details()
	await _settle_trade()
	_expect(game.map.selected_cell == market and _fact(game.shell.options, "RoutesTenues") == "1 / 2"
		and game.shell.options.find_child("Route_" + own_route, true, false) != null
		and _fact(game.shell.options, "GainParHeure", true).begins_with("≈"),
		"%s · la croix revient à la fiche du marché : 1 / 2 et la route avec son gain par heure" % tag)
	var rate := game.shell.options.find_child("GainParHeure", true, false) as Label
	_expect(rate != null and rate.size.y < 40.0 and rate.get_line_count() == 1, "%s · le gain par heure tient sur une ligne" % tag)

	# 4. Route vers une cité du jeu, avec escorte.
	_press(game.shell.options, "Nouvelle route")
	game.map.select_cell(bot)
	await _settle_trade()
	_expect(game.trade.destination == bot and _fact(game.shell.options, "CasesEtrangeres").begins_with("1 case"),
		"%s · vers Cendrecime, la halle étrangère est comptée plus lente" % tag)
	_press_named(game, "Plus_garde")
	_press_named(game, "Plus_garde")
	var reminder := game.shell.options.find_child("RappelEscorte", true, false) as Label
	_expect(game.trade.escort == {"garde": 2} and reminder != null and reminder.text.begins_with("2 soldats immobilisés"),
		"%s · deux gardes affectés, avec le rappel qu’ils sont immobilisés" % tag)
	await _expect_fits(game, tag + " · route vers une cité du jeu")
	await _capture(shots, "4-route-cite-du-jeu-escorte")
	_press(game.shell.footer, "Ouvrir la route")
	await _settle_trade()
	var bot_route: String = game.trade.route_id
	_expect(not bot_route.is_empty() and atlas_state[Commerce.KEY]["routes"][bot_route]["escort"] == {"garde": 2}
		and Strategy.army(game.world)["garde"] == 4, "%s · la route s’ouvre avec son escorte, soldats retirés de la réserve" % tag)
	var escorted := atlas.trade_routes().filter(func(route: Dictionary) -> bool: return route["id"] == bot_route)
	_expect(escorted.size() == 1 and int(escorted[0]["escort"]) == 2, "%s · la caravane escortée se reconnaît sur la carte" % tag)

	# 5. Carte : routes discrètes, caravanes selon l’échelle, sans bouton de filtre.
	game.trade.close()
	game.dismiss_details()
	# Quarante minutes plus tard, les deux caravanes sont en chemin.
	game._advance_world(game.world.now + 2400)
	game.render(true)
	await _settle_trade()
	atlas.show_region()
	atlas.frame_cells(atlas_state[Commerce.KEY]["routes"][bot_route]["path"] + atlas_state[Commerce.KEY]["routes"][own_route]["path"])
	await _settle_trade()
	var kinds := atlas._secondary.map(func(pin: Dictionary) -> String: return pin["kind"])
	_expect(atlas.zoom_band() != "vallee" and kinds.has("trade"), "%s · les caravanes avancent sur la carte : %s" % [tag, kinds])
	await _capture(shots, "5-caravanes-sur-la-carte")
	var path: Array = atlas_state[Commerce.KEY]["routes"][bot_route]["path"]
	var trail := atlas.screen_for_cell(path[-2]).lerp(atlas.screen_for_cell(path[-1]), 0.5)
	var trail_global := atlas.get_global_transform_with_canvas() * trail
	_atlas_finger(0, true, trail_global)
	_atlas_finger(0, false, trail_global)
	await _settle_trade()
	_expect(game.trade.route_id == bot_route, "%s · toucher le tracé ouvre la fiche de la route" % tag)
	game.trade.close()
	await _settle_trade()
	atlas.show_overview()
	_expect(not atlas._secondary.any(func(pin: Dictionary) -> bool: return pin["kind"] == "trade") and atlas.trade_routes().size() == 2,
		"%s · vallée entière : routes en trait discret, sans repère de caravane" % tag)
	var motion: bool = Ui.Motion.preferences.reduce_motion
	Ui.Motion.preferences.reduce_motion = true
	_expect(not atlas.ambient_active(), "%s · « Réduire les animations » fige les caravanes" % tag)
	Ui.Motion.preferences.reduce_motion = motion

	# 6. Interception : visible sur la route (caravane perdue, reprise), sans entrée de journal.
	var lost: Dictionary = atlas_state[Commerce.KEY]["routes"][own_route]
	lost["status"] = "halted"
	lost["resume_at"] = game.world.now + 3 * 3600
	lost["lost_cell"] = lost["path"][floori(lost["path"].size() / 2.0)]
	atlas.show_region()
	atlas.frame_cells(lost["path"])
	game.render(true)
	await _settle_trade()
	_expect(atlas._secondary.any(func(pin: Dictionary) -> bool: return pin["kind"] == "trade_lost" and pin["extra"]["route"] == own_route),
		"%s · la caravane perdue est marquée sur sa route" % tag)
	atlas.trade_route_selected.emit(own_route)
	await _settle_trade()
	var status := game.shell.options.find_child("EtatCaravane", true, false) as Label
	_expect(game.trade.route_id == own_route and status != null and status.text.begins_with("Caravane perdue · reprise dans"),
		"%s · toucher la caravane perdue ouvre sa route : reprise dans…" % tag)
	_expect(not game.world.chronicle.any(func(entry: Dictionary) -> bool: return entry["category"] == "commerce"),
		"%s · aucune entrée de journal pour les routes" % tag)
	await _capture(shots, "6-caravane-perdue")

	# 7. Modifier l’escorte, puis supprimer la route.
	atlas.trade_route_selected.emit(bot_route)
	await _settle_trade()
	_press_named(game, "Plus_garde")
	_press(game.shell.footer, "Valider l’escorte")
	await _settle_trade()
	_expect(atlas_state[Commerce.KEY]["routes"][bot_route]["escort"] == {"garde": 3} and Strategy.army(game.world)["garde"] == 3,
		"%s · l’escorte d’une route se modifie" % tag)
	_press(game.shell.footer, "Supprimer la route")
	_expect(_find_button(game.shell.footer, "Confirmer la suppression") != null and atlas_state[Commerce.KEY]["routes"].has(bot_route),
		"%s · supprimer demande une confirmation" % tag)
	await _capture(shots, "7-supprimer-la-route")
	_press(game.shell.footer, "Confirmer la suppression")
	await _settle_trade()
	_expect(not atlas_state[Commerce.KEY]["routes"].has(bot_route) and Strategy.army(game.world)["garde"] == 6 and not game.trade.opened,
		"%s · la route supprimée rend son escorte à la réserve" % tag)

	# 8. La même fiche dans la cité : le Marché des Halles.
	game.city.visit_site("porte")
	await _settle_trade()
	_expect(game.shell.options.find_child("RoutesDuMarche", true, false) != null and _fact(game.shell.options, "RoutesTenues") == "1 / 2",
		"%s · le Marché des Halles montre les mêmes routes" % tag)
	await _expect_fits(game, tag + " · Marché des Halles")
	await _reveal_routes(game)
	await _capture(shots, "8-marche-des-halles")
	_press(game.shell.options, "Nouvelle route")
	_expect(game.view == "territoires" and game.trade.opened, "%s · depuis la cité, la route se trace sur la carte" % tag)
	game.dismiss_details()
	_expect(game.view == "cité" and game.city.inspecting and game.city.selected_site == "porte",
		"%s · annuler revient au Marché des Halles" % tag)
	game.navigate("chronique")
	game.chronicle._follow_report_action({"route": "market"})
	await _settle_trade()
	_expect(game.view == "cité" and game.city.selected_site == "porte" and _fact(game.shell.options, "RoutesTenues") == "1 / 2"
		and _find_button(game.shell.options, "Nouvelle route") != null, "%s · le lien du bilan ouvre le Marché des Halles" % tag)
	await _expect_fits(game, tag + " · Marché des Halles depuis le bilan")
	_press_named(game, "OuvrirRoute_" + own_route)
	await _settle_trade()
	_expect(game.trade.route_id == own_route and not _fact(game.shell.options, "Risque").is_empty()
		and game.shell.options.find_child("Escorte_garde", true, false) != null,
		"%s · la fiche d’une route ouverte depuis les Halles indique le risque et permet de gérer l’escorte" % tag)
	game.dismiss_details()
	game.world.lots["porte"] = ""
	game.world.lot_levels.erase("porte")
	game.navigate("chronique")
	game.chronicle._follow_report_action({"route": "market"})
	_expect(game.view == "territoires" and game.map.selected_cell == market and _fact(game.shell.options, "RoutesTenues") == "1 / 1",
		"%s · le bilan ouvre un marché de case lorsque la capitale n’en possède pas" % tag)
	game.free()
	await process_frame


## Fait défiler la fiche jusqu’au bloc « Routes » (captures).
func _reveal_routes(game: Control) -> void:
	var block := game.shell.options.find_child("RoutesDuMarche", true, false) as Control
	if block != null:
		game.shell.toggle_drawer()
		await _settle_trade()
		game.shell.scroll.ensure_control_visible(block)
		await _settle_trade()


func _settle_trade() -> void:
	for frame in 4:
		await process_frame


## Valeur d’un fait de fiche (Fiche.fact) nommé, ou le texte d’un libellé nommé (label).
func _fact(parent: Node, id: String, label := false) -> String:
	var node := parent.find_child(id, true, false)
	if node == null:
		return ""
	if label:
		return (node as Label).text if node is Label else ""
	var value := node.find_child("Valeur", true, false) as Label
	return value.text if value != null else ""


func _press_named(game: Control, id: String) -> void:
	var button := game.shell.options.find_child(id, true, false) as Button
	_expect(button != null and not button.disabled, "Action disponible · " + id)
	if button != null and not button.disabled:
		button.pressed.emit()


## La fiche tient dans l’écran et sa colonne ne déborde pas.
func _expect_fits(game: Control, screen: String) -> void:
	await process_frame
	await process_frame
	_expect(game.get_viewport_rect().encloses(game.shell.sheet.surface.get_global_rect())
		and game.shell.options.get_combined_minimum_size().x <= game.shell.scroll.size.x + 0.5,
		screen + " tient dans l’écran")
