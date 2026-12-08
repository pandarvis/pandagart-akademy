extends "res://tests/support/ui_test.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const Game = preload("res://main.tscn")
const World = preload("res://scripts/world.gd")
const Store = preload("res://scripts/world_store.gd")
const Ui = preload("res://scripts/ui.gd")
const Fiche = preload("res://scripts/ui_fiche.gd")
const Format = preload("res://scripts/ui_format.gd")
const Territory = preload("res://scripts/territory.gd")
const Report = preload("res://scripts/absence_report.gd")
const Layout = preload("res://scripts/city_layout.gd")
const Actions = preload("res://scripts/city_actions.gd")
const Route = preload("res://scripts/tutorial/route.gd")
const Strategy = preload("res://scripts/strategy.gd")
const CityDemo = preload("res://scripts/city_demo.gd")
const SafeArea = preload("res://scripts/safe_area.gd")
const CityCamera = preload("res://scripts/city_camera.gd")
const Countryside = preload("res://scripts/city_countryside.gd")
const CityQuarters = preload("res://scripts/city_quarters.gd")
const CityKit = preload("res://scripts/city_kit.gd")
const LOT3_FOLDERS := ["lot3-etats", "lot3-cartouche", "lot3-guide", "lot3-ancienne", "lot3-absence-livree",
	"lot3-absence-chantier", "lot3-vallee-a", "lot3-vallee-b"]


## La caméra a quitté le cadre d’accueil pour se poser sur le site demandé : le site est au centre de la
## zone visible (sous le bandeau, au-dessus du feuillet ou des onglets).
func _framed_on(stage: Control, id: String) -> bool:
	var site: Vector3 = Layout.SITES[id]["position"]
	var seen: Vector3 = stage._ground_point(stage.visible_center())
	return Vector2(seen.x - site.x, seen.z - site.z).length() < 2.0 and stage.is_camera_offset()


func _run() -> void:
	var screenshot_dir := _screenshot_dir()
	if "--lot6-only" in OS.get_cmdline_user_args():
		await _verify_lot6("")
		_finish("ui_city · lot 6", LOT6_FOLDERS)
		return
	if "--campagne-only" in OS.get_cmdline_user_args():
		await _verify_countryside(_test_folder.path_join("campagne"))
		_finish("ui_city · sans brouillard", ["campagne"])
		return
	if "--fete-only" in OS.get_cmdline_user_args():
		await _verify_festival_rehearsal()
		_finish("ui_city · répétition de la fête", [])
		return
	if "--motion-only" in OS.get_cmdline_user_args():
		await _verify_motion_preference()
		_finish("ui_city · préférence de mouvement", MOTION_FOLDERS)
		return
	await _verify_opening(screenshot_dir)
	for phone in [Vector2i(430, 932), Vector2i(390, 844)]:
		await _verify_building_sheets(phone, screenshot_dir)
	if "--opening-only" in OS.get_cmdline_user_args():
		await _finish("parcelles et fiches de bâtiment", ["fondation", "fiches-430", "fiches-390"])
		return
	await _verify_city_levels(_test_folder.path_join("niveaux"), screenshot_dir)
	await _verify_age_passage(_test_folder.path_join("passage-age"))
	await _verify_festival_rehearsal()
	await _verify_compact_hud(_test_folder.path_join("bandeau"))
	await _verify_city(screenshot_dir)
	await _verify_absence_return(_test_folder.path_join("absence-courte"), screenshot_dir, 120)
	await _verify_absence_return(_test_folder.path_join("absence-longue"), screenshot_dir, 1200)
	await _verify_absence_return(_test_folder.path_join("absence-trois-heures"), screenshot_dir, 10800)
	await _verify_absence_layout()
	await _verify_projected_touches(_test_folder.path_join("touchers"))
	await _verify_next_step_and_reserves(_test_folder.path_join("conseil"), screenshot_dir)
	await _verify_finished_city(_test_folder.path_join("plan-complet"), screenshot_dir)
	await _verify_city_palettes(_test_folder.path_join("plan-complet"), screenshot_dir)
	await _verify_refused_order(_test_folder.path_join("refus"))
	await _verify_edge_to_edge(screenshot_dir)
	await _verify_lot3("")
	await _verify_lot4("")
	await _verify_lot5("")
	await _verify_lot6("")
	await _verify_countryside(_test_folder.path_join("campagne"))
	await _verify_motion_preference()
	_finish("ui_city", ["fondation", "fiches-430", "fiches-390", "niveaux", "niveaux-ancienne", "passage-age", "bandeau", "plan-complet", "refus", "conseil", "touchers", "campagne",
		"absence-courte", "absence-longue", "absence-trois-heures"] + LOT3_FOLDERS + LOT4_FOLDERS + LOT5_FOLDERS + LOT6_FOLDERS
		+ MOTION_FOLDERS)


func _verify_opening(screenshot_dir: String) -> void:
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = Vector2i(430, 932)
	root.content_scale_size = Vector2i(430, 932)
	var game := Game.instantiate()
	game.save_folder = _test_folder.path_join("fondation")
	root.add_child(game)
	game.set_process(false)
	await process_frame
	game.tutorial.skip()
	var stage = game.city.stage
	_expect(stage._settlement["academie"].get_meta("building") == "academie"
		and stage._settlement["atelier"].get_meta("building") == "", "L’Académie domine les parcelles vides")
	await _capture(screenshot_dir, "cite-depart-430x932")
	for site: String in World.FIRST_BUILDINGS:
		var plot: Node3D = stage._settlement[site]
		var marker: Button = stage._markers[site]
		_expect(plot.get_meta("building") == "" and marker.icon.resource_path.ends_with("/chantier.svg"),
			"La parcelle est préparée et porte un panneau · " + site)
		var tap := marker.get_global_rect().get_center()
		_atlas_finger(0, true, tap)
		_atlas_finger(0, false, tap)
		_expect(game.city.selected_site == site and game.shell.sheet.visible, "Le toucher ouvre la parcelle · " + site)
		_expect(game.shell.sheet_title.text == World.BUILDINGS[site]["name"], "Un site de fondation montre son seul bâtiment · " + site)
		_expect(_find_label(game.shell.options, "Coût") != null and _find_label(game.shell.options, "À effectif complet") != null
			and _find_label(game.shell.footer, Format.duration(World.build_duration(site))) != null,
			"Le feuillet indique le coût, le rendement et la durée · " + site)
		_press(game.shell.footer, "Construire le Camp de bûcherons" if site == "futaie" else "Construire la Serre lunaire")
		_expect(plot.get_meta("building_work") and game.world.building_level(site) == 0,
			"Le terrain montre un chantier avant le bâtiment · " + site)
		if not game.world.jobs.has("construction"):
			break
		game._advance_world(game.world.jobs["construction"]["end"])
		game.render(true)
		_expect(plot.get_meta("building") == site and not plot.get_meta("building_work"),
			"Le bâtiment remplace le chantier à l’échéance · " + site)
		_press(game, "Fermer")
		if site == "futaie":
			_expect(game.world.assign_workers(site, 1_000), "Un habitant rejoint le Camp de bûcherons")
			game.render(true)
		stage.reset_camera()
		await _capture(screenshot_dir, "cite-apres-%s-430x932" % site)
	game.free()
	root.size = previous_size
	root.content_scale_size = previous_canvas


## Recette du lot 1 de la ville v2 : à chaque niveau de l’Académie, depuis le perron, chaque porte ouverte
## est reliée par la chaussée ou le parvis ; seuils dans les interruptions de bordure ; pont au niveau V ;
## une ancienne partie garde la desserte de son lot occupé au-delà du niveau courant.
func _verify_city_levels(folder: String, screenshot_dir: String) -> void:
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = Vector2i(430, 932)
	root.content_scale_size = Vector2i(430, 932)
	var game := Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	await process_frame
	game.tutorial.skip()
	var stage = game.city.stage
	_expect(stage.accessible_sites().has("academie") and stage._settlement["futaie"].get_meta("building") == ""
		and stage._settlement["serre"].get_meta("building") == "", "La partie commence avec la seule Académie")
	for level in range(1, 6):
		game.world.levels["academie"] = level
		for lot in game.CityDemo.BUILDING_PLAN:
			if level > 1 and game.world.lot_unlocked(lot) and game.world.lots[lot].is_empty():
				game.world.lots[lot] = game.CityDemo.BUILDING_PLAN[lot]
				game.world.lot_levels[lot] = 1
		game.render(true)
		# Lot 3 : le réseau d’un anneau qui s’ouvre se prépare sur les images suivantes ; on le termine ici.
		stage.complete_age_transition()
		var doors: Array[String] = stage.accessible_sites()
		var reached: Array[String] = Layout.reachable_streets(stage.open_streets)
		_expect(stage.open_streets == Layout.open_streets(level, doors) and reached.size() == stage.open_streets.size(),
			"Niveau %s · toutes les rues ouvertes partent du parvis" % level)
		for id in doors:
			_expect(int(Layout.SITES[id]["rank"]) <= level, "Niveau %s · %s n’ouvre qu’à son rang" % [level, id])
			_expect(Layout.threshold_served(id, reached), "Niveau %s · depuis le perron, la porte de %s est desservie" % [level, id])
			_expect(_door_in_curb_gap(stage, id), "Niveau %s · le seuil de %s interrompt la bordure" % [level, id])
		_expect(stage.open_streets.has("pont") == (level == 5), "Niveau %s · le pont ouvre avec les Hauts" % level)
		_expect(stage.find_child("Reseau", true, false) != null and stage.find_child("Quartiers", true, false) != null,
			"Niveau %s · chaussées et quartiers sont posés" % level)
		stage.reset_camera()
		await _capture(screenshot_dir, "ville-niveau-%s-perron" % level)
		stage.set_camera_view(Layout.OVERVIEW_CENTER, stage.MAX_ZOOM)
		await _capture(screenshot_dir, "ville-niveau-%s-plan" % level)
	# Zoom maximal sur les raccords : marches du parvis, seuils de la traverse, place, pont et culées.
	for view: Array in [["parvis", Vector3(0, 0, -0.4)], ["traverse", Vector3(0, 0, 5.3)],
			["marche", Vector3(14.0, 0, 5.0)], ["forges", Vector3(-16.0, 0, 13.0)], ["pont", Layout.BRIDGE]]:
		stage.set_camera_view(view[1], stage.MIN_ZOOM)
		_expect(is_equal_approx(stage.camera.size, stage.MIN_ZOOM) and stage.camera_offset().distance_to(view[1]) < 0.01,
			"Le zoom maximal atteint %s" % view[0])
		await _capture(screenshot_dir, "ville-zoom-%s" % view[0])
	game.free()

	# Ancienne partie : un lot du rang II occupé alors que l’Académie est revenue au niveau I.
	var legacy := CityFixture.established(int(Time.get_unix_time_from_system()))
	legacy.lots["belvedere"] = "jardin"
	legacy.lot_levels["belvedere"] = 1
	folder += "-ancienne"
	_expect(Store.new(folder).save(legacy), "Une ancienne partie avec un lot avancé s’enregistre")
	game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	await process_frame
	stage = game.city.stage
	_expect(int(game.world.levels["academie"]) == 1 and stage.accessible_sites().has("belvedere"), "L’ancien lot reste accessible")
	var spurs := Layout.spur_streets(1, stage.accessible_sites())
	_expect(spurs.has("place_marche") and spurs.has("traverse_marche") and not stage.open_streets.has("traverse_rives")
		and Layout.threshold_served("belvedere", Layout.reachable_streets(stage.open_streets)),
		"Une desserte ponctuelle relie l’ancien lot au parvis sans ouvrir tout le rang")
	var site: Vector3 = Layout.SITES["belvedere"]["position"]
	_expect(stage.countryside_rank() == 2 and Countryside.rank_at(Vector2(site.x, site.z)) <= 2 and _countryside_matches(stage, 2),
		"La campagne s’efface autour de l’ancien lot et de son chemin")
	stage.focus_site("belvedere")
	_expect(_framed_on(stage, "belvedere"), "La caméra peut rejoindre l’ancien lot")
	await _capture(screenshot_dir, "ville-ancienne-partie")
	game.free()
	root.size = previous_size
	root.content_scale_size = previous_canvas


## Âges de la ville : une sauvegarde se rouvre à l’âge de son Académie, sans passage d’âge. Quand
## l’Académie monte en jeu, la caméra recule, le décor bascule par vagues depuis l’Académie, puis la
## caméra revient ; en mouvement réduit, un simple fondu et une caméra immobile.
func _verify_age_passage(folder: String) -> void:
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = Vector2i(430, 932)
	root.content_scale_size = Vector2i(430, 932)
	var saved := CityFixture.established(int(Time.get_unix_time_from_system()))
	saved.levels["academie"] = 3
	_expect(Store.new(folder).save(saved), "Une cité de rang III s’enregistre")
	var game := Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	await process_frame
	var stage = game.city.stage
	var loaded_without_passage: bool = stage.city_age() == 3 and not stage.age_transition_active()
	for i in 3:
		await process_frame
		loaded_without_passage = loaded_without_passage and not stage.age_transition_active()
	_expect(loaded_without_passage and stage.find_child("QuartiersSuivants", true, false) == null,
		"Au chargement, la cité se pose à l’âge de son Académie sans passage d’âge")
	Ui.Motion.set_reduce_motion_reader(func() -> bool: return false)
	stage.set_camera_view(Vector3(1.0, 0, 6.0), 30.0)
	var zoom: float = stage.camera.size
	game.world.levels["academie"] = 4
	game.render(true)
	_expect(stage.age_transition_active() and stage.find_child("QuartiersSuivants", true, false) != null,
		"Quand l’Académie monte en jeu, le passage d’âge commence")
	var widest := zoom
	var waves := 0
	var sinking := false
	var started := Time.get_ticks_msec()
	while stage.age_transition_active() and Time.get_ticks_msec() - started < 8000:
		await process_frame
		widest = maxf(widest, stage.camera.size)
		if stage.age_transition_active():
			waves = maxi(waves, (stage._shift["swapped"] as Dictionary).size())
		sinking = sinking or stage.countryside().get_children().any(func(group: Node3D) -> bool:
			return int(group.get_meta(&"rank")) == 4 and group.visible and group.scale.y < 0.99)
	_expect(sinking and _countryside_matches(stage, 4),
		"Sans brouillard · les haies et bosquets du nouvel anneau se couchent sous l’onde, la ville pousse sur la campagne")
	var quarters: Array = stage._field.get_children().filter(func(node: Node) -> bool:
		return String(node.name).begins_with("Quartiers"))
	_expect(not stage.age_transition_active() and stage.city_age() == 4 and quarters.size() == 1
		and quarters[0].name == "Quartiers", "Le passage d’âge se termine sur le décor du nouvel âge")
	_expect(widest > zoom * 1.15 and is_equal_approx(stage.camera.size, zoom),
		"La caméra recule pendant le passage puis revient (%.1f → %.1f → %.1f)" % [zoom, widest, stage.camera.size])
	_expect(waves > 1 and int(stage._streets.street.get_shader_parameter("age")) == 4
		and float(stage._streets.street.get_shader_parameter("wave_radius")) > 1000.0,
		"Le décor bascule par vagues et la chaussée finit à l’âge IV")
	Ui.Motion.set_reduce_motion_reader(func() -> bool: return true)
	zoom = stage.camera.size
	game.world.levels["academie"] = 5
	game.render(true)
	var veiled := false
	var steady := true
	started = Time.get_ticks_msec()
	while stage.age_transition_active() and Time.get_ticks_msec() - started < 8000:
		await process_frame
		veiled = veiled or stage.find_child("VoilePassage", false, false) != null
		steady = steady and is_equal_approx(stage.camera.size, zoom)
	_expect(veiled and steady and not stage.age_transition_active() and stage.city_age() == 5,
		"Mouvement réduit : un simple fondu, la caméra ne bouge pas")
	Ui.Motion.set_reduce_motion_reader()
	game.free()
	root.size = previous_size
	root.content_scale_size = previous_canvas


## Rendu passe 2 · performance : la cité prépare la fête au chargement (répétition hors écran), une
## étape par image, sans rien montrer au joueur ni toucher au rejet hors champ au-delà d’une image.
func _verify_festival_rehearsal() -> void:
	var Festival = load("res://scripts/city_festival.gd")
	var make_stage := func(warm: bool) -> Control:
		var demo: World = CityDemo.create_world(1_800_000_000)
		var stage: Control = load("res://scripts/city_stage.gd").new()
		stage.festival_warmup = warm
		stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		stage.lots = demo.lots
		stage.levels = demo.levels
		stage.lot_levels = demo.lot_levels
		stage.lot_requirements = World.LOT_REQUIREMENTS
		stage.mages = demo.mages
		stage.population = demo.population
		stage.workers = demo.worker_assignments()
		root.add_child(stage)
		stage.zoom_limit = CityDemo.CAMERA_ZOOM_LIMIT
		stage.set_camera_view(Vector3(0, 0, 8), stage.zoom_for_width(16.0))
		stage.complete_age_transition()
		return stage
	# Sans pilote graphique, il n’y a rien à compiler : aucune répétition.
	var stage: Control = make_stage.call(true)
	for i in 8:
		await process_frame
	_expect(stage.festival.rehearsal_step == Festival.REHEARSAL_PROPS and stage.festival.find_child("RepetitionFete", true, false) == null,
		"Fête · sans pilote graphique, la cité ne lance pas de répétition")
	stage.free()
	# Avec un pilote graphique (simulé ici) : accessoires, puis cadrage de fête, puis libération.
	Ui.Motion.set_reduce_motion_reader(func() -> bool: return false)
	stage = make_stage.call(true)
	stage._headless_display = false
	_expect(stage.camera.cull_mask & Festival.REHEARSAL_LAYER == 0,
		"Fête · la caméra de la cité (et le mode photo) ignore la couche des accessoires de répétition")
	var steps: Array[int] = []
	var revealed_frames := 0
	var props_hidden := true
	var props_seen := false
	var rest: int = stage.estimated_draw_calls()
	for i in 14:
		await process_frame
		steps.append(stage.festival.rehearsal_step)
		if stage.visibility().suspended:
			revealed_frames += 1
		var viewport: SubViewport = stage.festival.find_child("RepetitionFete", true, false)
		if viewport != null:
			var props: Array = stage.festival.get_children().filter(func(node: Node) -> bool:
				return node is GeometryInstance3D and node != stage.festival.insects)
			props_seen = props_seen or props.size() >= 3
			props_hidden = props_hidden and props.all(func(node: GeometryInstance3D) -> bool:
				return node.layers == Festival.REHEARSAL_LAYER)
			var eye: Camera3D = viewport.get_node("OeilRepetition")
			props_hidden = props_hidden and eye.current and eye.cull_mask & Festival.REHEARSAL_LAYER != 0 \
				and eye.projection == Camera3D.PROJECTION_PERSPECTIVE
	_expect(steps.has(Festival.REHEARSAL_VIEW) and steps.back() == Festival.REHEARSAL_DONE
		and not stage.festival.rehearsal_pending(),
		"Fête · la répétition passe des accessoires au cadrage de fête puis se termine (%s)" % [steps])
	_expect(props_seen and props_hidden,
		"Fête · guirlandes, gerbes et lucioles de répétition ne sont vues que par la caméra hors écran")
	_expect(revealed_frames == 1 and not stage.visibility().suspended and stage.estimated_draw_calls() == rest,
		"Fête · le décor entier n’est affiché que le temps d’une image, puis le rejet hors champ reprend (%d images, %d appels)" % [revealed_frames, stage.estimated_draw_calls()])
	await process_frame
	var leftovers: Array = stage.festival.get_children().filter(func(node: Node) -> bool:
		return node is SubViewport or node is GeometryInstance3D and node != stage.festival.insects)
	_expect(leftovers.is_empty() and not stage.festival.celebrating(),
		"Fête · viewport et accessoires de répétition libérés, aucune fête en cours")
	stage.free()
	# Un passage d’âge pendant la répétition l’interrompt : la fête garde la main.
	stage = make_stage.call(true)
	stage._headless_display = false
	while stage.festival.rehearsal_step == Festival.REHEARSAL_PROPS:
		await process_frame
	stage.festival.celebrate(true, true)
	await process_frame
	_expect(not stage.festival.rehearsal_pending() and stage.festival.celebrating()
		and stage.festival.find_child("RepetitionFete", true, false) == null,
		"Fête · un passage d’âge pendant la répétition l’arrête et garde ses guirlandes")
	stage.free()
	# Banc témoin : sans chauffe, rien n’est préparé.
	stage = make_stage.call(false)
	stage._headless_display = false
	for i in 8:
		await process_frame
	_expect(stage.festival.rehearsal_step == Festival.REHEARSAL_PROPS and stage.festival.find_child("RepetitionFete", true, false) == null,
		"Fête · sans chauffe (banc témoin), aucune répétition")
	stage.free()
	Ui.Motion.set_reduce_motion_reader()


## Le seuil du site touche le bord du tronçon qui le dessert, dans une interruption de la bordure :
## aucune pierre des bordures posées ne passe à moins de 0,3 du seuil.
func _door_in_curb_gap(stage: Control, id: String) -> bool:
	var door := Layout.threshold(id)
	var point := Vector2(door.x, door.z)
	if Layout.distance_to_street(point, Layout.access_street(id)) > Layout.THRESHOLD_TOLERANCE:
		return false
	var runs: Array = stage._streets.curb_runs
	if runs.is_empty():
		return false
	for run: PackedVector2Array in runs:
		for i in range(1, run.size()):
			if point.distance_to(Geometry2D.get_closest_point_to_segment(point, run[i - 1], run[i])) < 0.3:
				return false
	return true


func _verify_building_sheets(phone: Vector2i, screenshot_dir: String) -> void:
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = phone
	root.content_scale_size = phone
	var suffix := "%sx%s" % [phone.x, phone.y]
	var game = Game.instantiate()
	game.save_folder = _test_folder.path_join("fiches-%s" % phone.x)
	root.add_child(game)
	game.set_process(false)
	await process_frame
	_expect(game.tutorial.step_id() == "build_futaie", "Une cité neuve commence le parcours d’Iris sans carte d’accueil")
	# La fondation finance l’Académie II ; sans cristaux, le troisième coût montre son manque.
	game.world.resources["cristaux"] = 0.0
	game.city.visit_site("academie")
	_expect(game.find_child("ConsigneIris", true, false) == null and _find_label(game.shell.options, "Construisez la futaie.") == null,
		"La fiche de l’Académie n’affiche aucun cartouche d’Iris")
	var academy_cost := _cost_component(game.shell.options)
	_expect(academy_cost != null, "L’Académie affiche le composant de coût partagé")
	var academy_cost_type := "" if academy_cost == null else academy_cost.get_class()
	await _expect_priced_footer(game, "Améliorer l’Académie", 120)
	var shortage := _find_label(game.shell.options, "Manque 4")
	_expect(shortage != null and game.shell.scroll.get_global_rect().encloses(shortage.get_global_rect()),
		"Le troisième coût et son manque restent visibles à l’ouverture de l’Académie")
	await _capture(screenshot_dir, "lot-d-academie-" + suffix)
	_press(game.shell.options, "Formation et ateliers")
	var workshops := {"Former un mage": "formation", "Recherches": "technologies", "Forge": "forge",
		"Armurerie": "armurerie", "Cartographie runique": "recherche"}
	for caption: String in workshops:
		_press(game.shell.options, caption)
		_expect(game.city.academy_mode == workshops[caption], "L’Académie donne accès à " + caption)
		_press(game, "Retour")
		_expect(game.shell.sheet_title.text == "Formation et ateliers", "Le retour retrouve les ateliers")
	_press(game, "Retour")

	game.city.visit_site("futaie")
	_expect(game.find_child("ConsigneIris", true, false) == null and _find_label(game.shell.options, "Construisez la futaie.") == null,
		"La parcelle guidée n’affiche plus de cartouche « Iris · Étape »")
	_expect_no_floating_iris(game, "parcelle de la futaie")
	var futaie_cost := _cost_component(game.shell.options)
	_expect(futaie_cost != null and futaie_cost.get_class() == academy_cost_type,
		"Le devis du Camp de bûcherons utilise le même composant de coût que l’Académie")
	await _expect_priced_footer(game, "Construire le Camp de bûcherons", World.build_duration("futaie"))
	await _capture(screenshot_dir, "lot-d-futaie-" + suffix)
	_press(game, "Fermer")
	_expect_no_floating_iris(game, "fermeture de la fiche")
	game.tutorial.skip()

	game.world.resources["bois"] = 200
	game.world.resources["herbes"] = 150
	game.city.visit_site("clos")
	# Parcelle dédiée (2026-12-06) : la fiche montre le seul bâtiment prévu du terrain, sans liste de choix.
	var garden: Dictionary = World.LOT_BUILDINGS["jardin"]
	var garden_time := World.build_duration("jardin")
	_expect(game.shell.sheet_title.text == garden["name"] and _find_label(game.shell.sheet.surface, "Parcelle libre · " + World.LOTS["clos"]) != null,
		"La fiche libre nomme le bâtiment prévu et le terrain")
	_expect(game.shell.options.find_children("Batiment_*", "Button", true, false).is_empty()
		and _find_button(game.shell.options, "Changer de bâtiment") == null,
		"Parcelle dédiée · ni liste de choix ni changement de bâtiment")
	await _capture(screenshot_dir, "lot-d-parcelle-" + suffix)
	var before: Dictionary = game.world.resources.duplicate()
	await _expect_priced_footer(game, "Construire le Jardin des simples", garden_time)
	_expect(game.world.resources == before and not game.world.jobs.has("construction"),
		"La fiche affiche le devis nominatif sans dépense")
	await _capture(screenshot_dir, "lot-d-devis-" + suffix)
	game.world.resources["bois"] = float(garden["cost"]["bois"]) - 4.0
	game.shell.refresh_live()
	var build := _find_button(game.shell.footer, "Construire le Jardin des simples")
	_expect(build != null and build.disabled and _find_label(game.shell.options, "Manque 4") != null,
		"Le devis explique le stock manquant et bloque la confirmation")
	game.submit_order(["build", "clos", "jardin"])
	_expect(game._order_failed and game.shell.sheet_title.text == garden["name"]
		and not game.world.jobs.has("construction") and game.world.resources["bois"] == float(garden["cost"]["bois"]) - 4.0,
		"Le refus de l’ordre conserve le devis et les stocks")
	game.world.resources["bois"] = before["bois"]
	game.shell.refresh_live()
	_press(game.shell.footer, "Construire le Jardin des simples")
	var work: Dictionary = game.world.jobs.get("construction", {})
	_expect(work.get("id") == "clos/jardin" and game.world.resources["bois"] == before["bois"] - garden["cost"]["bois"]
		and game.world.resources["herbes"] == before["herbes"] - garden["cost"]["herbes"], "La confirmation débite le chantier une seule fois")
	if not work.is_empty():
		_expect(_find_label(game.shell.footer, "Restant") != null and _find_label(game.shell.footer,
			Format.duration(work["end"] - game.world.now)) != null, "Le délai restant occupe le pied du chantier")
		_expect(game.shell.options.find_child("Jauge", true, false) is ProgressBar, "Le chantier montre la progression")
		await _capture(screenshot_dir, "lot-d-chantier-" + suffix)
		game._advance_world(work["start"] + 20)
		game.shell.refresh_live()
		_expect(_find_label(game.shell.footer, Format.duration(garden_time - 20)) != null, "Le temps restant s’actualise sur place")
		_press(game, "Fermer")
		game.city.visit_site("futaie")
		var blocked := _find_button(game.shell.footer, "Construire le Camp de bûcherons")
		_expect(blocked != null and blocked.disabled and _find_label(game.shell.options, "Le Clos des Lanternes") != null,
			"Le devis bloqué indique le lieu du chantier concurrent")
		_press(game.shell.options, "Voir le chantier")
		_expect(game.city.selected_site == "clos" and game.shell.sheet_title.text == garden["name"],
			"Le chantier se retrouve sur la même parcelle")
		game._advance_world(work["end"])
		game.render(true)
		var workers: int = game.world.worker_assignments().get("clos", 0)
		var staffing: float = float(workers) / game.world.worker_slots("clos")
		var rate: float = garden["rate"] * pow(staffing, World.PRODUCTION_STAFFING_EXPONENT)
		_expect(_find_label(game.shell.options, "Construction terminée") != null
			and _find_label(game.shell.options, "%s %s/h" % [Format.signed(rate), game.world.resource_name("herbes").to_lower()]) != null,
			"La livraison montre le rendement de l’effectif réel")
		await _capture(screenshot_dir, "lot-d-livraison-" + suffix)
		_press(game.shell.options, "Ouvrir Population")
		_expect(game._resource_open == "population", "La livraison mène à l’affectation des habitants")
		game.dismiss_details()
		game.dismiss_details()
		game.city.visit_site("clos")
		_expect(_find_button(game.shell.footer, "Améliorer le Jardin des simples") != null,
			"Une visite suivante ouvre la fiche du bâtiment existant")
	game.free()
	root.size = previous_size
	root.content_scale_size = previous_canvas


func _cost_component(body: Control) -> Control:
	for label: Label in body.find_children("Valeur", "Label", true, false):
		var line := label.get_parent().get_parent() as Control
		if line != null and line.has_node("Manque") and label.text.contains(" / "):
			return line
	return null


func _expect_priced_footer(game: Control, caption: String, seconds: int) -> void:
	await process_frame
	await process_frame
	var command := _find_button(game.shell.footer, caption)
	var time := Format.duration(seconds)
	var duration := _find_label(game.shell.footer, time)
	_expect(command != null and duration != null and _find_label(game.shell.footer, "Durée") != null
		and duration.global_position.x < command.global_position.x
		and game.shell.sheet.surface.get_global_rect().encloses(duration.get_global_rect()),
		"La durée %s est visible à gauche de « %s »" % [time, caption])


func _verify_edge_to_edge(screenshot_dir: String) -> void:
	_expect(root.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_EXPAND,
		"Le projet remplit les écrans de rapports différents")
	var previous_size := root.size
	var density := 3 if DisplayServer.get_name() == "headless" else 1
	for phone: Vector3i in [Vector3i(430, 932, 59), Vector3i(390, 844, 47)]:
		root.size = Vector2i(phone.x, phone.y) * density
		await process_frame
		var safe_pixels := Rect2(0, phone.z * density, phone.x * density, (phone.y - phone.z - 34) * density)
		var safe_screen := Rect2(Vector2(root.position) + safe_pixels.position, safe_pixels.size)
		var game = Game.instantiate()
		game.demo_city = true
		game.simulated_safe_area = safe_screen
		root.add_child(game)
		game.set_process(false)
		await process_frame
		await process_frame
		var to_window := root.get_final_transform()
		var window := Rect2(Vector2.ZERO, Vector2(root.size))
		var model := "%s × %s" % [phone.x, phone.y]
		_expect((to_window * game.city.stage.get_global_rect()).grow(1.0).encloses(window),
			"Le rendu 3D occupe toute la fenêtre · " + model)
		var dock := game.find_child("NavigationBackground", true, false) as Control
		_expect(dock != null and dock.visible and (to_window * dock.get_global_rect()).grow(1.0)
			.encloses(Rect2(0, window.end.y - 34 * density, window.size.x, 34 * density)),
			"Le fond des onglets couvre la zone de la barre d’accueil · " + model)
		for button: Button in game.shell._tab_buttons.values():
			_expect(safe_pixels.encloses(to_window * button.get_global_rect()),
				"L’onglet reste en zone sûre · " + button.name + " · " + model)
		_expect(safe_pixels.encloses(to_window * game.shell._resource_bar.get_global_rect()),
			"Les réserves restent sous l’encoche · " + model)
		for marker: Button in game.city.stage._markers.values():
			if marker.visible:
				_expect(safe_pixels.encloses(to_window * marker.get_global_rect()),
					"Le repère %s reste en zone sûre · %s" % [marker.name, model])
		await _capture_edges(screenshot_dir, "bord-a-bord-cite-%s" % phone.x)
		game.city.select_site("futaie")
		await process_frame
		await process_frame
		await _capture_edges(screenshot_dir, "bord-a-bord-futaie-%s" % phone.x)
		_expect(game.shell.sheet.visible and safe_pixels.encloses(to_window * game.shell.sheet.surface.get_global_rect()),
			"La fiche de la futaie reste entre l’encoche et la barre d’accueil · " + model)
		game.navigate("territoires")
		await process_frame
		await process_frame
		_expect((to_window * game.map.atlas.get_global_rect()).grow(1.0).encloses(window),
			"La carte occupe toute la fenêtre · " + model)
		await _capture_edges(screenshot_dir, "bord-a-bord-carte-%s" % phone.x)
		game.map.select_cell("0:0")
		await process_frame
		await process_frame
		_expect(safe_pixels.encloses(to_window * game.settlement._settlement_close.get_global_rect()),
			"Fermer la fiche de la capitale reste accessible · " + model)
		_expect((to_window * game.settlement._settlement_view.get_global_rect()).grow(1.0).encloses(window),
			"Le parchemin de la capitale se prolonge jusqu’aux bords · " + model)
		await _capture_edges(screenshot_dir, "bord-a-bord-fiche-%s" % phone.x)
		game.free()
	root.size = previous_size


func _capture_edges(folder: String, filename: String) -> void:
	if folder.is_empty():
		return
	await _capture(folder, filename)
	var image := Image.load_from_file(folder.path_join(filename + ".png"))
	_expect(image != null and image.get_size() == root.size, "La capture couvre chaque pixel · " + filename)
	if image == null:
		return
	for y in [0, image.get_height() - 1]:
		var has_color := false
		for x in image.get_width():
			if image.get_pixel(x, y).v > 0.02:
				has_color = true
				break
		_expect(has_color, "Le bord rendu a une couleur de décor · %s (y=%d)" % [filename, y])


func _verify_compact_hud(folder: String) -> void:
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = Vector2i(390, 844)
	root.content_scale_size = Vector2i(390, 844)
	var city := CityFixture.established(int(Time.get_unix_time_from_system()))
	_expect(Store.new(folder).save(city), "La cité du bandeau est sauvegardée")
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	await process_frame
	await process_frame
	var bar := game.find_child("ResourceBar", true, false) as Control
	var units := bar.find_child("BarreUnites", true, false) as Control
	var inhabitants: Ui.Motion.RollingCounter = game.shell._counter_values["population"]
	_expect(bar.size.y <= 96.0 and units != null and units.is_ancestor_of(inhabitants)
		and inhabitants.is_visible_in_tree() and inhabitants.text in ["12 000 / 16 000", "12k/16k"]
		and bar.find_child("BarreProduction", true, false) != null,
		"Deux barres fines affichent les unités (population 12/16) et la production")
	_touch_button(game.shell._stock_buttons["bois"])
	await process_frame
	await process_frame
	if Ui.Motion.has_movement():
		await create_timer(0.20).timeout
	var detail := game.find_child("DetailRessource", true, false) as Control
	_expect(detail != null and detail.is_visible_in_tree() and not game.shell.sheet.visible,
		"Un vrai toucher ouvre un panneau de réserve sous le bandeau")
	if detail != null and detail.is_visible_in_tree():
		_expect(detail.get_global_rect().position.y >= bar.get_global_rect().end.y and detail.size.y < 280
			and _find_label(detail, "+78/h") != null, "Le panneau déplie le solde sous la ligne")
		_touch_at(Vector2(30, 690))
		_expect(not detail.is_visible_in_tree(), "Toucher ailleurs ferme le panneau")
	# Les deux barres tiennent sans défilement : chaque compteur reste dans la largeur du bandeau.
	_expect(bar.find_child("DefilementRessources", true, false) == null, "Le bandeau ne défile plus")
	var bar_rect := bar.get_global_rect()
	var all_inside := true
	for id: String in game.shell._stock_buttons:
		var counter: Control = game.shell._stock_buttons[id]
		if counter.is_visible_in_tree() and not bar_rect.grow(1.0).encloses(counter.get_global_rect()):
			all_inside = false
	_expect(all_inside, "Tous les compteurs visibles tiennent dans le bandeau sans défilement")
	game.city.stage.focus_site("serre")
	_expect(_find_button(game, "Recentrer") == null, "La Cité n’affiche aucun bouton Recentrer")
	game.navigate("territoires")
	game.map.select_cell("0:0")
	_expect(game.settlement.is_open(), "Une fiche de cité est ouverte avant le retour d’absence")
	game.chronicle._follow_report_action({"route": "stock", "target": "bois"})
	_expect(detail != null and detail.is_visible_in_tree() and not game.settlement.is_open(),
		"Voir les réserves depuis le bilan quitte la fiche de cité et ouvre la réserve")
	game.free()
	root.size = previous_size
	root.content_scale_size = previous_canvas


func _swipe_reserves(point: Vector2) -> void:
	# Le pilote headless doit annoncer un écran tactile pour activer le glissement natif.
	var emulate_touch := Input.emulate_touch_from_mouse
	Input.emulate_touch_from_mouse = true
	var window := root.get_final_transform()
	var down := InputEventScreenTouch.new()
	down.position = window * point
	down.pressed = true
	down.window_id = root.get_window_id()
	Input.parse_input_event(down)
	Input.flush_buffered_events()
	for step in range(1, 4):
		var drag := InputEventScreenDrag.new()
		drag.position = window * (point + Vector2(-35 * step, 0))
		drag.relative = window.basis_xform(Vector2(-35, 0))
		drag.window_id = root.get_window_id()
		Input.parse_input_event(drag)
		Input.flush_buffered_events()
	var up := InputEventScreenTouch.new()
	up.position = window * (point - Vector2(105, 0))
	up.window_id = root.get_window_id()
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	Input.emulate_touch_from_mouse = emulate_touch


func _verify_absence_layout() -> void:
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	var game = Game.instantiate()
	game.save_folder = _test_folder.path_join("absence-fiche")
	root.add_child(game)
	game.set_process(false)
	game.tutorial.state = {"phase": "guided", "step": 1, "visits": {}}
	CityFixture.develop(game.world)
	game.world.release_workers("futaie", 1_000)
	var objectives := [
		{"earned_id": "1/bois", "title": "Ancien libellé de prime", "detail": "Produisez 200 bois",
			"action": {"label": "Voir cette prime", "route": "objective", "target": "bois"}},
		{"earned_id": "1/herbes", "title": "Ancien libellé de prime", "detail": "Produisez 120 herbes",
			"action": {"label": "Voir cette prime", "route": "objective", "target": "herbes"}},
	]
	var report := Report.build({"now": 1, "resources": {"bois": 0, "herbes": 0}},
		{"now": 10201, "objectives": objectives, "resources": {"bois": 221, "herbes": 165}}, 10200)
	game.resume_report.last_report = report
	game.chronicle.open_last_report()
	var view = game.chronicle.report_view
	for viewport: Vector2i in [Vector2i(430, 932), Vector2i(390, 844)]:
		root.size = viewport
		root.content_scale_size = viewport
		for frame in range(4):
			await process_frame
		var title: Label = view._title
		var header: Control = view._close.get_parent()
		var help := _find_button(header, "?")
		var paper: Control = header.get_parent().get_parent()
		_expect(title.get_line_count() == 1 and title.get_theme_font("font").get_string_size(
			title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title.get_theme_font_size("font_size")).x <= title.size.x
			and game.get_viewport_rect().encloses(paper.get_global_rect()),
			"Le titre tient sans troncature et la fiche tient en %s" % str(viewport))
		_expect(help != null and help.get_parent() == header
			and help.get_global_rect().get_center().y == view._close.get_global_rect().get_center().y,
			"L’aide et la fermeture partagent l’en-tête")
		_expect(_find_label(view._rows, "2 primes à récupérer") != null
			and _find_label(view._rows, "Produire 200 bois · Produire 120 herbes") != null
			and view._rows.find_children("*", "Button", true, false).size() == 2,
			"Un bouton dessert les deux primes et un autre les réserves")
		var chips: Array[Node] = view._rows.find_children("Ressource_*", "PanelContainer", true, false)
		_expect(chips.size() == 2, "Les gains sont présentés en pastilles individuelles")
		for button: Button in view._rows.find_children("*", "Button", true, false):
			var outline := button.get_theme_stylebox("normal") as StyleBoxFlat
			_expect(outline != null and outline.border_width_right > 0
				and button.autowrap_mode == TextServer.AUTOWRAP_OFF and button.size.x >= 44 and button.size.y >= 44
				and is_equal_approx(button.get_global_rect().end.x, view._rows.get_global_rect().end.x),
				"Le bouton %s est encadré, sur une ligne, aligné à droite et tactile" % button.text)
		_expect(not view._scroll.get_v_scroll_bar().visible and paper.size.y < viewport.y * 0.75
			and view._primary.text == "Affecter des travailleurs à la futaie",
			"Le bilan court s’ajuste au contenu et donne l’action précise d’Iris")
	if _find_button(view._rows, "Voir les primes") != null:
		_press(view._rows, "Voir les primes")
		_expect(game.view == "chronique" and game.goals._page == "daily" and not view.visible,
			"Le bouton groupé ouvre les objectifs du Conseil")
	game.tutorial.state["step"] = 2
	game.chronicle.open_last_report()
	_expect(view._primary.text == "Rattacher le Bois des Lanternes",
		"Le raccourci de rattachement nomme le terrain proposé par Iris")
	game.tutorial.state["phase"] = "done"
	game.chronicle.open_last_report()
	_expect(view._primary.text == "Récupérer 2 primes", "Hors tutoriel, le pied conseille les primes")
	game.world.resources["bois"] = 10000
	game.world.resources["herbes"] = 10000
	game.world.resources["cristaux"] = 10000
	game.resume_report.last_report = Report.build({"now": 1}, {"now": 901}, 901,
		[{"at": 901, "category": "cité", "title": "Amélioration · Futaie", "detail": "Niveau 2 atteint."}])
	game.chronicle.open_last_report()
	_expect(view._primary.text == "Améliorer le camp de bûcherons", "Le bilan propose un nouveau chantier disponible")
	view._primary.pressed.emit()
	_expect(game.city.selected_site == "futaie" and game.city.inspecting
		and not game.world.jobs.has("construction"), "La recommandation ouvre le chantier")
	_expect(game.world.start_upgrade("futaie"), "Un nouveau chantier peut être démarré")
	game.chronicle.open_last_report()
	_expect(view._primary.text == "Reprendre la cité", "Le bilan ne propose pas un second chantier simultané")
	game.free()
	_remove_saves(_test_folder.path_join("absence-fiche"))
	root.size = previous_size
	root.content_scale_size = previous_canvas


func _verify_absence_return(folder: String, screenshot_dir: String, seconds: int) -> void:
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = Vector2i(390, 844)
	root.content_scale_size = Vector2i(390, 844)
	var start := int(Time.get_unix_time_from_system()) - seconds
	var seeded := CityFixture.established(start)
	seeded.start_upgrade("futaie")
	seeded.jobs["construction"]["end"] = start + 60
	if seconds >= 1200:
		var atlas := Territory.map_state(seeded, start)
		atlas["tiles"]["1:0"] = {"city": "0:0", "building": "", "level": 0}
		seeded.strategy_data["premiere_lanterne"] = {"phase": "guided", "step": 3,
			"claimed": "1:0", "deposit_target": "1:0", "visits": {}}
	if seconds == 10800:
		seeded.resources["bois"] = 150
		seeded.resources["herbes"] = 100
		seeded.start_training()
		seeded.start_research("manoeuvres_de_place")
		seeded.start_expedition("foret")
		seeded.strategy_data["premiere_lanterne"]["step"] = 6
	_expect(Store.new(folder).save(seeded), "Le chantier est sauvegardé avant l’absence")
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	_expect(game.world.levels["futaie"] == 2, "Le chantier se termine pendant l’absence")
	_expect(_find_button(game.shell.frame, "Voir le bilan") == null,
		"La Cité ne montre pas de bandeau de bilan derrière le panneau de reprise")
	if seconds >= 1200:
		var report = game.chronicle.report_view
		var guide_action := "Affecter des travailleurs au gisement" if seconds == 1200 else "Former les gardes"
		_expect(report.visible and report._primary.text == guide_action,
			"Le bilan s’ouvre avec l’étape actuelle d’Iris en première action")
		_expect(_find_button(report._rows, "Voir") != null, "La ligne du chantier a un bouton Voir")
		await process_frame
		await process_frame
		var hint := _find_label(report, "Faites défiler pour voir la suite.")
		var scrollbar: VScrollBar = report._scroll.get_v_scroll_bar()
		_expect((hint != null) == (scrollbar.max_value > scrollbar.page),
			"Le repère apparaît uniquement si la liste déborde")
		var primary_rect: Rect2 = report._primary.get_global_rect()
		_expect(game.get_viewport_rect().encloses(primary_rect),
			"L’action reste visible hors de la liste à défiler · %s" % str(primary_rect))
		if scrollbar.visible:
			report._scroll.scroll_vertical = int(scrollbar.max_value)
			await process_frame
			_expect(scrollbar.visible and report._scroll.scroll_vertical > 0
				and report._primary.get_global_rect() == primary_rect, "Le défilement garde l’action à la même place")
			report._scroll.scroll_vertical = 0
		await _capture(screenshot_dir, "mobile-cite-absence-20-min" if seconds == 1200 else "mobile-cite-absence-3-h")
		report._primary.pressed.emit()
		if seconds == 1200:
			_expect(not report.visible and game.view == "territoires" and game.map.selected_cell == "1:0",
				"L’action d’Iris ouvre le gisement attendu")
			game.city.visit_site("futaie")
			var city_rate_found := false
			for caption: Label in game.shell.options.find_children("*", "Label", true, false):
				if caption.text.begins_with("+145,6 bois/h"):
					city_rate_found = true
			var upgrade := _find_button(game.shell.footer, "Améliorer le Camp de bûcherons")
			_press(game, "Bois")
			_expect(upgrade != null and upgrade.disabled and city_rate_found
				and _find_label(game.shell._reserve_panel, "+145,6/h") != null,
				"Le Camp de bûcherons et le détail du bandeau arrondissent le même débit, même si le chantier est inaccessible")
			_press(game, "Population")
			_expect(_find_label(game.shell.options, "145,6 bois/h") != null,
				"Population arrondit le débit du Camp de bûcherons comme la fiche et le bandeau")
		else:
			_expect(not report.visible and game.view == "cité" and game.city.selected_site == "academie",
				"L’action d’Iris ouvre la préparation du combat à l’Académie")
	else:
		_expect(not game.chronicle.report_view.visible, "Une absence courte laisse la Cité accessible")
		await _capture(screenshot_dir, "mobile-cite-absence-courte")
		_press(game, "Chronique")
		_expect(_find_label(game.shell.options, "Pendant votre absence") == null
			and _find_label(game.shell.options, "Amélioration · Camp de bûcherons") == null
			and game.shell.options.find_child("QuetesDesHeros", true, false) != null and game.world.levels["futaie"] == 2,
			"Après une absence courte, la Chronique montre les quêtes : le chantier terminé se voit dans la cité, pas dans un journal")
	game.free()
	root.content_scale_size = previous_canvas
	root.size = previous_size


func _verify_next_step_and_reserves(folder: String, screenshot_dir: String) -> void:
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = Vector2i(390, 844)
	root.content_scale_size = Vector2i(390, 844)
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	await process_frame
	_expect_no_floating_iris(game, "cité neuve")
	game.tutorial.skip()
	CityFixture.develop(game.world)
	game.world.release_workers("serre", 1_000)
	game.world.population = 15_000
	game.world.resources["vivres"] = 18_000.0
	game.render(true)
	await process_frame
	await process_frame
	_expect(_find_label(game, "Prochaine étape") == null and _find_button(game, "Ouvrir Population") == null,
		"Aucune carte de conseil ne flotte sur la Cité, même quand les vivres baissent")
	_expect_no_floating_iris(game, "pénurie de vivres")
	var dock := game.find_child("NavigationRail", true, false) as Control
	_expect(dock.global_position.y - game.shell.stage_space.get_global_rect().end.y <= 12.0,
		"La cité regagne la hauteur de l’ancienne carte de conseil en portrait 390 × 844")
	_expect(game.shell._counter_values["population"].text in ["15 000 / 16 000", "15k/16k"], "Le compteur affiche le rapport population/logement")
	_expect(game.shell._counter_values["vivres"].text in ["18 k", "18k", "18 000"] and game.shell._stock_alerts["vivres"].visible
		and _find_label(game.shell._resource_bar, "−2 000/h") == null,
		"Le bandeau affiche la réserve avec une alerte en cas de déficit")
	await _capture(screenshot_dir, "mobile-cite-penurie")
	game.shell._counter_buttons["population"].pressed.emit()
	_expect(game._resource_open == "population", "Le compteur Habitants ouvre la fiche Population")
	_press(game, "Fermer")
	_press(game, "Repas")
	var detail: Control = game.shell._reserve_panel
	var balance := _find_label(detail, "−2 000/h")
	_expect(balance != null and balance.get_theme_color("font_color") == Ui.ALERT,
		"Le solde négatif des réserves est en couleur d’alerte")
	_expect(_find_label(detail, "18 000 / 750 k") != null and _find_label(detail, "Vide dans 9 h") != null
		and _find_label(detail, "Base · +9 000/h") != null
		and _find_label(detail, "Champs de la capitale : +4 000/h") != null
		and _find_label(detail, "Consommation · −15 k/h") != null,
		"La fiche détaille la production, la consommation et l’autonomie réelle")
	await _capture(screenshot_dir, "mobile-reserves-vivres")
	game.world.resources["fer"] = 5.0
	game.world.resources["ambre_de_lisiere"] = 0.125
	_press(detail, "✕")
	_press(game, "Population")
	game.shell.priced_action(game.shell.options, "Payer le devis", {"fer": 45, "ambre_de_lisiere": 1}, 0, [],
		func() -> String: return "", "")
	game.shell.refresh_live()
	var iron := _find_label(game.shell.options, "5 / 45")
	var essence := _find_label(game.shell.options, "0,125 / 1")
	_expect(iron != null and essence != null and iron.get_theme_color("font_color") == Fiche.RED
		and essence.get_theme_color("font_color") == Fiche.RED,
		"Le devis affiche les ressources rares et signale les quantités hors budget")
	_expect(_find_label(game.shell.footer, "Il manque 40 fer · 0,875 ambre de lisière") != null,
		"Le devis calcule le manque, même pour une fraction d’essence")
	_expect(Format.signed(145.553) == "+145,6" and Format.signed(-0.006) == "−0,006"
		and Format.duration(45) == "45 s", "Les débits et les durées gardent une précision lisible")
	var atlas: Dictionary = game.territory_map()
	atlas["tiles"]["1:0"] = {"city": "0:0", "building": "scierie", "level": 1}
	_expect(game.world.assign_workers("1:0", 1_000), "Un habitant exploite le gisement de bois")
	game.world._acquired_technologies.append("sylviculture")
	_press(game, "Bois")
	_expect(_find_label(detail, "Base · +78/h") != null
		and _find_label(detail, "Bonus des recherches et bâtiments · +7,8/h") != null
		and _find_label(detail, "Bonus des terrains · +14,3/h") != null
		and _find_label(detail, "+100,1/h") != null,
		"Les réserves distinguent le rendement de base, la recherche et le gisement")
	game.free()
	root.content_scale_size = previous_canvas
	root.size = previous_size


func _verify_refused_order(folder: String) -> void:
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	game.city.visit_site("porte")
	game.submit_order(["trade", "aube", "bois", "sell", 0])
	_expect(game._order_failed and not game._feedback.is_empty() and _find_label(game, game._feedback) != null,
		"La fiche du Marché affiche pourquoi la vente à zéro unité est refusée")
	game.free()


func _verify_finished_city(folder: String, screenshot_dir: String) -> void:
	if not screenshot_dir.is_empty():
		root.size = Vector2i(390, 844)
		await process_frame
	var normal_city := World.new(int(Time.get_unix_time_from_system()))
	_expect(Store.new(folder).save(normal_city), "Une sauvegarde de partie ordinaire existe avant la démonstration")
	var first_slot := folder.path_join("a.json")
	var original_save := FileAccess.get_file_as_bytes(first_slot)
	var game = Game.instantiate()
	game.save_folder = folder
	game.set("demo_city", true)
	root.add_child(game)
	await process_frame
	_expect(game.world.building_level("academie") == 5, "La ville de démonstration démarre à l’académie de niveau 5")
	_expect(World.LOTS.keys().all(func(id: String) -> bool: return game.city.stage.accessible_sites().has(id)),
		"Toutes les parcelles de la ville finie sont ouvertes")
	var buildings: Array = game.world.lots.values()
	for id in World.LOT_BUILDINGS:
		_expect(id in buildings, "Un bâtiment de chaque type est présent dans la démo · " + id)
	_expect(_find_label(game, "Ville de démonstration") != null, "La ville de test est identifiée dans le jeu")
	_expect(game.city.stage.camera.size < game.city.stage.MAX_ZOOM * 0.5 and game.city.stage.camera.size > game.city.stage.DEFAULT_ZOOM
		and not game.city.stage.is_camera_offset(), "La démonstration s’ouvre sur une vue d’ensemble rapprochée")
	_expect(game.city.stage.find_child("Voile", false, false) == null and _countryside_matches(game.city.stage, 5),
		"Sans brouillard · la cité finie est entourée de sa campagne lointaine")
	var valley_floor := game.city.stage.get("_ground_material") as ShaderMaterial
	_expect(valley_floor != null and valley_floor.shader.resource_path.ends_with("valley_ground.gdshader"),
		"La ville découverte repose sur un fond de vallée terrestre")
	var academy: Node3D = game.city.stage._settlement["academie"]
	var workshop: Node3D = game.city.stage._settlement["atelier"]
	var parvis: Rect2 = Layout.street_bounds("parvis")
	_expect(parvis.size.x > 5.8 and parvis.size.y > 3.9 and parvis.position.y >= Layout.footprint("academie").end.y
		and parvis.end.y < Layout.footprint("atelier").position.y and academy.position.distance_to(workshop.position) > 7.0,
		"La place respire entre l’académie et le quartier artisanal")
	await _capture(screenshot_dir, "mobile-plan-complet")
	_press_site(game, "academie")
	_expect(game.shell.sheet.visible, "Les bâtiments de la ville finie restent interactifs")
	game._save()
	game.free()
	_expect(FileAccess.get_file_as_bytes(first_slot) == original_save and not FileAccess.file_exists(folder.path_join("b.json")),
		"La démonstration laisse les sauvegardes normales intactes")


func _verify_city_palettes(folder: String, screenshot_dir: String) -> void:
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	await process_frame
	game.city.stage.set_camera_view(game.CityDemo.CAMERA_CENTER, game.CityDemo.CAMERA_ZOOM)
	var previous_ground := Color.TRANSPARENT
	for level in range(1, 6):
		game.world.levels["academie"] = level
		for lot in game.CityDemo.BUILDING_PLAN:
			if game.world.lot_unlocked(lot):
				game.world.lots[lot] = game.CityDemo.BUILDING_PLAN[lot]
				game.world.lot_levels[lot] = 1
		game.render(true)
		# Le passage d’âge (la campagne se couche sous l’onde) se termine avant le contrôle.
		game.city.stage.complete_age_transition()
		var transition: Tween = game.city.stage._palette_transition
		if transition != null and transition.is_running():
			await transition.finished
		var current_ground: Color = game.city.stage._ground_material.get_shader_parameter("soil_color")
		_expect(current_ground != previous_ground and _countryside_matches(game.city.stage, level),
			"Le palier %s change l’ambiance et la ville gagne sur la campagne" % level)
		previous_ground = current_ground
		await _capture(screenshot_dir, "mobile-ambiance-%s" % level)
	game.free()


func _tap_model(game: Control, id: String, detail := Vector3.ZERO) -> void:
	var site: Dictionary = game.city.stage.SITES[id]
	var core: Vector3 = site["position"] + (Vector3.UP * site["size"] * 0.49 if detail == Vector3.ZERO else detail)
	_tap_world_point(game, core)


func _tap_world_point(game: Control, core: Vector3) -> void:
	var press_at := _project_world_point(game, core)
	_send_mouse_button(press_at, true)
	_send_mouse_button(press_at, false)


func _project_world_point(game: Control, core: Vector3) -> Vector2:
	var stage = game.city.stage
	var local_pos: Vector2 = stage.camera.unproject_position(core) * stage.size / Vector2(stage._viewport.size)
	return stage.get_global_transform_with_canvas() * local_pos


func _verify_projected_touches(folder: String) -> void:
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	await process_frame
	game.tutorial.skip()
	CityFixture.develop(game.world)
	game.world.lots["porte"] = "marche"
	game.world.lot_levels["porte"] = 1
	game.render(true)
	var portrait := Vector2i(390, 844)
	for scale_factor: int in [1, 3]:
		var window_size := portrait * scale_factor
		root.content_scale_size = previous_canvas if scale_factor == 1 else portrait
		root.size = window_size
		if scale_factor == 3:
			# Insets de la zone sûre iPhone, en points logiques.
			game.offset_top = 59
			game.offset_bottom = -34
			game.clip_contents = true
		await process_frame
		await process_frame
		_expect(root.size == window_size, "La fenêtre de test mesure %s" % window_size)
		if scale_factor == 3:
			_expect(root.get_final_transform().get_scale().is_equal_approx(Vector2(3, 3)),
				"Le format iPhone utilise trois pixels par point")
		var stage = game.city.stage
		var points := {
			"serre": stage.SITES["serre"]["position"] + Vector3.UP * 0.735,
			"academie": stage.SITES["academie"]["position"] + Vector3(1.34, 3.80, -0.78),
			"atelier": stage.SITES["atelier"]["position"] + Vector3(0.61, 1.34, 0.56),
			"futaie": stage.SITES["futaie"]["position"] + Vector3.UP * 0.76,
			"porte": stage.SITES["porte"]["position"] + Vector3.UP * stage.SITES["porte"]["size"] * 0.49,
			"comptoir": stage.Architecture.TRADER_POSITION + Vector3.UP * 1.31,
		}
		for id: String in points:
			if id == "academie":
				# La tourelle doit être dégagée du bouton de conseil en haut de la carte.
				stage.set_camera_view(stage.SITES[id]["position"] + Vector3(0, 0, -0.5), stage.DEFAULT_ZOOM)
			elif id in ["serre", "futaie", "porte"]:
				stage.focus_site(id)
			else:
				stage.reset_camera()
			if id == "comptoir":
				stage.market_selected.connect(func() -> void:
					_expect(root.is_input_handled(), "Le relâchement sur le comptoir est consommé"), CONNECT_ONE_SHOT)
			_touch_at(_project_world_point(game, points[id]))
			var expected_title: String = "Marché des Halles" if id in ["porte", "comptoir"] else World.BUILDINGS[id]["name"]
			var selected: bool = game.view == "cité" and game.city.inspecting \
				and game.city.selected_site == ("porte" if id == "comptoir" else id)
			_expect(selected and game.shell.sheet.visible and game.shell.sheet_title.text == expected_title,
				"Le toucher ouvre la fiche %s en %s (sélection %s, titre %s)" % [id, window_size, game.city.selected_site, game.shell.sheet_title.text])
			if game.shell.sheet.visible:
				await process_frame
				await process_frame
				_touch_button(game.shell.sheet_close)
				_expect(not game.shell.sheet.visible, "Fermer répond au toucher après %s en %s" % [id, window_size])
				if game.shell.sheet.visible:
					game.dismiss_details()
				await process_frame
	game.free()
	root.content_scale_size = previous_canvas
	root.size = previous_size


func _cancel_touch(game: Control) -> void:
	var stage = game.city.stage
	var site: Dictionary = stage.SITES["atelier"]
	var core: Vector3 = site["position"] + Vector3.UP * site["size"] * 0.49
	var point := _project_world_point(game, core)
	var touch := InputEventScreenTouch.new()
	touch.position = point
	touch.pressed = true
	root.push_input(touch, true)
	var cancel := InputEventScreenTouch.new()
	cancel.position = point
	cancel.canceled = true
	root.push_input(cancel, true)
	_expect(not game.shell.sheet.visible, "Un toucher annulé par le système n’ouvre pas de panneau")


func _drag_board(game: Control) -> void:
	var stage = game.city.stage
	var start: Vector2 = stage.get_global_transform_with_canvas() * (stage.size * Vector2(0.46, 0.61))
	var original: Vector3 = stage.camera.position
	_send_mouse_button(start, true)
	var motion := InputEventMouseMotion.new()
	motion.position = start + Vector2(28, 46)
	motion.relative = Vector2(28, 46)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	_send_mouse_button(motion.position, false)
	_expect(not stage.camera.position.is_equal_approx(original), "Glisser la carte déplace la caméra réelle")
	# Le glissement peut laisser de l’inertie (lot 4) : le cadrage de contrôle l’arrête.
	stage.set_camera_view(Vector3.ZERO, stage.camera.size)


func _explore_city(game: Control, screenshot_dir: String) -> void:
	var stage = game.city.stage
	var hud := game.find_child("ResourceBar", true, false) as Control
	var position_before := hud.global_position if hud != null else Vector2.ZERO
	stage._start_pan(Vector2(210, 480))
	stage._pan(Vector2(210, 842), Vector2(0, 362))
	stage._end_pan(Vector2(210, 842))
	_expect(absf(stage._offset.z) > 4.5, "La caméra parcourt les abords de la cité")
	_expect(hud != null and hud.global_position.is_equal_approx(position_before), "Les ressources restent fixes pendant l’exploration")
	await _capture(screenshot_dir, "mobile-exploration")
	stage.settle_camera()
	var position_saved: Vector3 = stage.camera.position
	_press(game, "Territoires")
	_press(game, "Cité")
	_expect(game.city.stage.camera.position.is_equal_approx(position_saved), "Revenir d’un autre écran retrouve le cadrage de la cité")
	_double_tap_at(Vector2(24, 200))


func _zoom_board(game: Control) -> void:
	var stage = game.city.stage
	var initial: float = stage.camera.size
	var wheel := InputEventMouseButton.new()
	wheel.position = stage.get_global_transform_with_canvas() * (stage.size * Vector2(0.46, 0.61))
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	root.push_input(wheel, true)
	_expect(stage.camera.size < initial, "La molette rapproche la caméra du village")
	var first := InputEventScreenTouch.new()
	first.index = 0
	first.pressed = true
	first.position = wheel.position - Vector2(42, 0)
	root.push_input(first, true)
	var second := InputEventScreenTouch.new()
	second.index = 1
	second.pressed = true
	second.position = wheel.position + Vector2(48, 0)
	root.push_input(second, true)
	var after_wheel: float = stage.camera.size
	var spread := InputEventScreenDrag.new()
	spread.index = 1
	spread.position = second.position + Vector2(38, 0)
	spread.relative = Vector2(38, 0)
	root.push_input(spread, true)
	_expect(stage.camera.size < after_wheel, "Écarter deux doigts rapproche la carte")
	for index in [0, 1]:
		var release := InputEventScreenTouch.new()
		release.index = index
		release.position = first.position if index == 0 else spread.position
		root.push_input(release, true)
	_double_tap_at(Vector2(24, 200))
	# Le double toucher rejoint le parvis par un trajet doux : on en prend l’arrivée.
	stage.settle_camera()
	_expect(is_equal_approx(stage.camera.size, initial), "Le recentrage retrouve le cadrage de départ")


func _verify_city(screenshot_dir: String) -> void:
	var game = Game.instantiate()
	game.save_folder = _test_folder
	root.add_child(game)
	await process_frame
	game.tutorial.skip()
	CityFixture.develop(game.world)
	game.render(true)
	var detail: Control = game.shell._reserve_panel
	_press(game, "Bois")
	_expect(_find_label(detail, "+78/h") != null, "La production de bois est consultable au toucher")
	_expect(_find_label(detail, "+58/h") == null, "Le détail concerne le compteur choisi")
	_press(game, "Herbes")
	_expect(_find_label(detail, "+58/h") != null, "Changer de compteur actualise le détail")
	var visit_serre := _find_button(game, "Voir la serre lunaire")
	_expect(visit_serre != null, "La réserve d’herbes permet de rejoindre la serre")
	if visit_serre != null:
		_expect_touch_style(visit_serre)
		visit_serre.pressed.emit()
		_expect(game.city.selected_site == "serre" and _framed_on(game.city.stage, "serre"),
			"Le raccourci centre la caméra sur la serre en lisière")
		_press(game, "Fermer")
		game.city.stage.reset_camera()
	_press(game, "Bois")
	await _capture(screenshot_dir, "mobile-production")
	_press(detail, "✕")
	await _capture(screenshot_dir, "mobile-cite")
	var locked_lot: Button = game.city.stage._markers["belvedere"]
	var lock_face := locked_lot.get_theme_stylebox("normal") as StyleBoxFlat
	_expect(locked_lot.icon == null and lock_face != null and is_zero_approx(lock_face.bg_color.a)
		and _shows(game.city.stage, "belvedere", "Borne"),
		"Sans cadenas : la borne de bois signale seule la parcelle du prochain palier")
	var building_site: Button = game.city.stage._markers["clos"]
	var building_face := building_site.get_theme_stylebox("normal") as StyleBoxFlat
	_expect(building_site.icon is CompressedTexture2D and building_site.icon.resource_path.ends_with("/chantier.svg")
		and building_face != null and is_zero_approx(building_face.bg_color.a), "Le chantier en relief s’affiche sur la parcelle libre")
	if screenshot_dir != "":
		# La borne du prochain palier est au bord du marché : la caméra la rejoint avant le toucher.
		game.city.stage.focus_site("belvedere")
		_expect(locked_lot.visible and _framed_on(game.city.stage, "belvedere"), "La caméra rejoint la borne du prochain palier")
		var lock_center := locked_lot.get_global_rect().get_center()
		_atlas_finger(0, true, lock_center)
		_atlas_finger(0, false, lock_center)
		_expect(game.city.selected_site == "belvedere" and _find_label(game, "Académie niveau 2") != null,
			"Le toucher sur la borne ouvre la condition d’accès de la parcelle")
		if game.shell.sheet.visible:
			_press(game, "Fermer")
		game.city.stage.reset_camera()
		var site_center := building_site.get_global_rect().get_center()
		_atlas_finger(0, true, site_center)
		_atlas_finger(0, false, site_center)
		_expect(game.city.selected_site == "clos" and game.shell.sheet.visible, "Le repère de chantier ouvre la parcelle au toucher")
		if game.shell.sheet.visible:
			_press(game, "Fermer")
		var hud := game.find_child("ResourceBar", true, false) as Control
		_expect(hud != null and hud.size.y <= 50.0, "Les réserves tiennent sur une seule ligne")
		var crystals := _find_button(game, "Cristaux")
		if crystals != null:
			_touch_button(crystals)
			_expect(_find_label(detail, "+12/h") != null, "Un appui sur le compteur ouvre sa réserve et son rendement")
			_expect_touch_style(crystals)
			await create_timer(0.35).timeout
			var close := _find_button(detail, "✕")
			if close != null:
				_touch_button(close)
			_expect(not detail.is_visible_in_tree(), "Un appui sur Fermer range le détail")
		var nav := _find_button(game, "Cité")
		_expect(nav.get_global_rect().end.y <= game.get_viewport_rect().size.y, "La navigation tient dans le format iPhone")
		game.city.stage.focus_site("serre")
		_tap_model(game, "serre")
		_expect(game.city.selected_site == "serre" and game.shell.sheet.visible, "Un clic sur le modèle ouvre ses commandes")
		_press(game, "Fermer")
		await _capture(screenshot_dir, "mobile-serre")
		game.city.stage.focus_site("academie")
		_tap_model(game, "academie", Vector3(1.34, 3.80, -0.78))
		_expect(game.city.selected_site == "academie" and game.shell.sheet.visible, "Les étages de la tour répondent au toucher")
		if game.shell.sheet.visible:
			_press(game, "Fermer")
		game.city.stage.reset_camera()
		_tap_model(game, "atelier", Vector3(0.61, 1.34, 0.56))
		_expect(game.city.selected_site == "atelier" and game.shell.sheet.visible, "Les boutiques ouvrent l’atelier depuis leur façade")
		if game.shell.sheet.visible:
			_press(game, "Fermer")
		_tap_world_point(game, game.city.stage.Architecture.TRADER_POSITION + Vector3.UP * 1.31)
		_expect(game.view == "cité" and game.city.inspecting and game.city.selected_site == "porte",
			"Le comptoir de la rue ouvre la parcelle du Marché")
		_press(game, "Cité")
		game.city.stage.set_camera_view(Vector3(-0.35, 0, -3.47), 13.5)
		await _capture(screenshot_dir, "mobile-chateau")
		game.city.stage.set_camera_view(Vector3(-0.32, 0, 1.40), 13.0)
		await _capture(screenshot_dir, "mobile-rue")
		game.city.stage.reset_camera()
		_cancel_touch(game)
		_drag_board(game)
		_zoom_board(game)
		await _explore_city(game, screenshot_dir)
	_press(game, "Bois")
	_press(game, "Voir le camp de bûcherons")
	await _capture(screenshot_dir, "mobile-futaie")
	if screenshot_dir != "":
		var viewport_height: float = game.get_viewport_rect().size.y
		_expect(game.shell.sheet.size.y / viewport_height <= 450.0 / 932.0 + 0.01,
			"Le feuillet d’un bâtiment simple respecte son plafond de hauteur")
	_press(game, "Améliorer le Camp de bûcherons")
	_expect(game.world.jobs.has("construction"), "Le bouton de chantier débite et lance le chantier")
	_press(game, "Fermer")
	game.city.stage.reset_camera()
	_press(game, "Suivre")
	_expect(game.city.selected_site == "futaie" and game.shell.sheet.visible and _framed_on(game.city.stage, "futaie"),
		"Suivre le chantier ramène la caméra sur la futaie")
	_press(game, "Fermer")
	_press(game, "Herbes")
	_press(game, "Voir la serre lunaire")
	_expect(_find_label(game, "Un chantier est déjà en cours. L'Académie II ouvre un deuxième chantier.") != null, "Une action bloquée explique le chantier concurrent")
	await _capture(screenshot_dir, "mobile-action-bloquee")
	_press(game, "Fermer")
	game.city.stage.reset_camera()
	_press_site(game, "academie")
	_expect(game.city.selected_site == "academie", "Choisir l’académie sur la carte ouvre ses actions")
	_press(game.shell.options, "Formation et ateliers")
	_press(game.shell.options, "Former un mage")
	_press(game.shell.footer, "Former un mage")
	_expect(game.world.jobs.has("formation"), "La formation est accessible depuis la cité")
	game.free()


# --- Ville v2 · lot 3 : les états des parcelles branchés sur la partie en cours ---------------------------

## Recette du lot 3 : quatre états sur une même adresse, cartouche de la fondation, ancienne partie avec
## construction active, carrière des Rives et anciens choix, reprise après absence, ordres refusés et
## livraison reçue par deux clients en vallée. Avec un dossier, les vues sont capturées (430 × 932).
func _verify_lot3(folder: String) -> void:
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = Vector2i(430, 932)
	root.content_scale_size = Vector2i(430, 932)
	await _verify_four_states(folder)
	await _verify_foundation_guide(folder)
	await _verify_legacy_parcels(folder)
	await _verify_parcels_after_absence(folder)
	await _verify_valley_delivery(folder)
	root.size = previous_size
	root.content_scale_size = previous_canvas


func _parcel(stage: Control, id: String, part: String) -> Node3D:
	return (stage._settlement[id] as Node3D).get_node_or_null(part) as Node3D


## Ouvre la fiche d’un site depuis la cité (ferme d’abord la fiche ouverte : livraison, devis…).
func _open_site(game: Control, site: String) -> void:
	if game.shell.sheet.visible:
		game.dismiss_details()
	game.city.visit_site(site)


func _shows(stage: Control, id: String, part: String) -> bool:
	var node := _parcel(stage, id, part)
	return node != null and node.is_visible_in_tree()


func _parcel_ids(stage: Control) -> Dictionary:
	var ids := {}
	for id: String in Layout.SITES:
		var parcel := _parcel(stage, id, "Parcelle")
		ids[id] = parcel.get_instance_id() if parcel != null else 0
	return ids


func _changed_parcels(stage: Control, before: Dictionary) -> Array[String]:
	var changed: Array[String] = []
	var current := _parcel_ids(stage)
	for id: String in before:
		if current[id] != before[id]:
			changed.append(id)
	return changed


func _only_changed(stage: Control, before: Dictionary, site: String) -> bool:
	var changed := _changed_parcels(stage, before)
	return changed.size() == 1 and changed[0] == site


func _bornes(stage: Control) -> Array[String]:
	var shown: Array[String] = []
	for id: String in Layout.SITES:
		if _shows(stage, id, "Borne"):
			shown.append(id)
	return shown


func _same_items(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for item in a:
		if not b.has(item):
			return false
	return true


## Compte à rebours au-dessus de l’échafaudage : temps restant du modèle, qui diminue, plus petit sur le plan.
func _expect_countdown(game: Control, stage: Node, site: String, tag: String) -> void:
	var due: int = game.world.jobs.get("construction", {}).get("end", 0)
	var marker: Button = stage._markers.get(site)
	var left: int = stage.countdown_left()
	# Entre deux pas de l’horloge, le temps réel prend le relais : quelques secondes de jeu au plus.
	_expect(left <= due - game.world.now and left >= due - game.world.now - 3 and marker != null and marker.visible
		and stage.countdown_text().contains(":"), "%s · le temps restant s’affiche au-dessus de l’échafaudage (%s)" % [tag, stage.countdown_text()])
	game._advance_world(game.world.now + 7)
	game.render(true)
	_expect(stage.countdown_text() == Format.countdown(stage.countdown_left()) and stage.countdown_left() <= due - game.world.now
		and stage.countdown_left() < left, "%s · le compte à rebours diminue avec la partie (%s)" % [tag, stage.countdown_text()])


func _offered_buildings(game: Control) -> Array:
	var listed := []
	for button: Node in game.shell.options.find_children("Batiment_*", "Button", true, false):
		listed.append(String(button.name).trim_prefix("Batiment_"))
	return listed


func _load_city(folder: String, city: World) -> Control:
	_expect(Store.new(folder).save(city), "Lot 3 · la partie s’enregistre · " + folder.get_file())
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	await process_frame
	return game


func _lot3_shot(game: Control, folder: String, name: String, site: String, zoom := 12.5) -> void:
	if folder.is_empty():
		return
	if game.shell.sheet.visible:
		game.dismiss_details()
	var stage = game.city.stage
	var at: Vector3 = Layout.SITES[site]["position"]
	stage.set_camera_view(at + Vector3(0, 0, 0.9), zoom)
	await _capture(folder, name)


func _verify_four_states(folder: String) -> void:
	var city := CityFixture.established(int(Time.get_unix_time_from_system()))
	var save_folder := _test_folder.path_join("lot3-etats")
	var game = await _load_city(save_folder, city)
	var stage = game.city.stage
	# La Porte de l’Aube : parcelle dédiée au Marché des Halles (World.LOT_PLAN), rang II.
	var site := "porte"
	var spot: Vector3 = Layout.SITES[site]["position"]
	game.world.resources.merge({"bois": 9000.0, "herbes": 9000.0, "cristaux": 900.0, "pierre": 900.0, "ecus": 900.0}, true)

	# 1 · Terrain à venir : une borne discrète (piquet et petit panneau) sur le pré, rien d’autre.
	_expect(stage.site_state(site) == "verrouillee" and _shows(stage, site, "Borne") and not _shows(stage, site, "Parcelle")
		and not _shows(stage, site, "Panneau"), "Terrain à venir · la borne signale l’anneau suivant, rien d’autre")
	_expect(_discreet_borne(stage, site), "Terrain à venir · la borne est un piquet de bois sans laiton ni lueur")
	_expect(Countryside.rank_at(Vector2(spot.x, spot.z)) == 2 and _countryside_matches(stage, 1),
		"Terrain à venir · le site est encore en campagne, aucune rue future n’apparaît")
	var ring_two: Array[String] = []
	for id: String in World.LOTS:
		if World.LOT_REQUIREMENTS[id] == 2:
			ring_two.append(id)
	_expect(_same_items(_bornes(stage), ring_two), "Une borne par site du prochain anneau, et seulement eux")
	_open_site(game, site)
	_expect(game.shell.sheet_title.text == World.LOTS[site] and _find_label(game, "Académie niveau 2") != null,
		"Sous le voile · la fiche donne le rang requis")
	await _lot3_shot(game, folder, "etat-1-terrain-a-venir", site)

	# Déblocage en jeu : l’état suit le modèle à l’image même ; l’Académie et le réseau du nouvel anneau
	# se préparent sur les images suivantes, puis remplacent les anciens. Aucune autre emprise ne bouge.
	if game.shell.sheet.visible:
		game.dismiss_details()
	var before := _parcel_ids(stage)
	var network_before: Node3D = stage._network
	game.world.levels["academie"] = 2
	game.render(true)
	_expect(int(stage._settlement["academie"].get_meta("rank")) == 2 and stage.pending_builds() > 0
		and _changed_parcels(stage, before).is_empty() and stage._network == network_before,
		"Déblocage · les nouveaux modules se préparent hors de l’image de transition")
	var frames := 0
	while stage.pending_builds() > 0 and frames < 900:
		await process_frame
		frames += 1
	_expect(stage.pending_builds() == 0 and frames > 1 and _only_changed(stage, before, "academie")
		and stage._network != network_before, "Déblocage · l’Académie et le réseau prêts remplacent les anciens ; rien d’autre n’est reconstruit")
	stage.complete_age_transition()

	# 2 · À construire : sol préparé, cordeau et panneau ; la voie du nouvel îlot est ouverte.
	_expect(stage.site_state(site) == "libre" and _shows(stage, site, "Parcelle") and _shows(stage, site, "Panneau")
		and not _shows(stage, site, "Borne") and not _shows(stage, site, "Echafaudage"), "À construire · sol préparé, cordeau et panneau")
	_expect(Layout.threshold_served(site, Layout.reachable_streets(stage.open_streets)), "À construire · la voie se révèle avec l’îlot")
	var ring_three: Array[String] = []
	for id: String in World.LOTS:
		if World.LOT_REQUIREMENTS[id] == 3:
			ring_three.append(id)
	_expect(_same_items(_bornes(stage), ring_three), "Les bornes passent à l’anneau suivant")
	_open_site(game, site)
	_expect(game.shell.sheet_title.text == "Marché des Halles" and _offered_buildings(game).is_empty()
		and game.world.available_buildings(site) == ["marche"],
		"À construire · la parcelle dédiée montre son seul bâtiment, sans liste de choix")
	await _lot3_shot(game, folder, "etat-2-a-construire", site)

	# 3 · Chantier : sur confirmation du modèle seulement ; seul l’échafaudage s’ajoute.
	before = _parcel_ids(stage)
	network_before = stage._network
	var district_before: Node3D = stage._district
	_open_site(game, site)
	_press(game.shell.footer, "Construire le Marché des Halles")
	_expect(game.world.jobs.get("construction", {}).get("id", "") == site + "/marche", "Chantier · le modèle confirme l’ordre")
	_expect(stage.site_state(site) == "chantier" and _shows(stage, site, "Echafaudage") and not _shows(stage, site, "Panneau")
		and stage._settlement[site].get_meta("scaffold") == "chantier", "Chantier · l’échafaudage et l’échelle occupent l’emprise")
	_expect_countdown(game, stage, site, "Chantier")
	_expect(_changed_parcels(stage, before).is_empty() and stage._network == network_before and stage._district == district_before,
		"Chantier · aucune emprise reconstruite, ni réseau ni décor")
	_press(game, "Fermer")
	game.submit_order(["build", "belvedere", "jardin"])
	_expect(game._order_failed and stage.site_state("belvedere") == "libre" and not _shows(stage, "belvedere", "Echafaudage")
		and game.world.jobs["construction"]["id"] == site + "/marche", "Ordre refusé · aucun échafaudage sans confirmation du modèle")
	await _lot3_shot(game, folder, "etat-3-en-chantier", site)

	# 4 · Bâtie au bon niveau : la livraison ne reconstruit que l’emprise du lot.
	before = _parcel_ids(stage)
	game._advance_world(game.world.jobs["construction"]["end"])
	game.render(true)
	var parcel := _parcel(stage, site, "Parcelle")
	_expect(stage.site_state(site) == "batie" and int(stage._settlement[site].get_meta("rank")) == 1
		and not _shows(stage, site, "Echafaudage") and parcel.get_meta("family", "") == "marche",
		"Bâtie · le marché ouvre au niveau I sur sa parcelle")
	_expect(stage.countdown_left() < 0 and stage.countdown_text().is_empty(), "Livraison · le compte à rebours disparaît")
	_expect(_only_changed(stage, before, site) and stage._network == network_before, "Livraison · seule l’emprise du lot est reconstruite")
	_open_site(game, site)
	_expect(game.shell.sheet_title.text == "Marché des Halles" and game.world.building_level(site) == 1,
		"Bâtie · la fiche montre le bâtiment livré")
	await _lot3_shot(game, folder, "etat-4-marche-ouvert", site)

	# Amélioration : l’échafaudage se dresse contre le marché, qui garde son rang jusqu’à la livraison.
	_open_site(game, site)
	before = _parcel_ids(stage)
	_press(game.shell.footer, "Améliorer le Marché des Halles")
	_expect(stage.site_state(site) == "chantier" and stage._settlement[site].get_meta("scaffold") == "amelioration"
		and _shows(stage, site, "Parcelle") and _changed_parcels(stage, before).is_empty(),
		"Amélioration · échafaudage contre le bâtiment, sans le reconstruire")
	_expect_countdown(game, stage, site, "Amélioration")
	await _lot3_shot(game, folder, "amelioration-en-cours", site)
	game._advance_world(game.world.jobs["construction"]["end"])
	game.render(true)
	_expect(int(stage._settlement[site].get_meta("rank")) == 2 and not _shows(stage, site, "Echafaudage")
		and _only_changed(stage, before, site), "Amélioration livrée · le marché passe au niveau II, seul")
	_expect(stage.countdown_text().is_empty(), "Amélioration livrée · plus de compte à rebours")
	await _lot3_shot(game, folder, "marche-niveau-2", site)

	# Rechargement pendant une amélioration : échafaudage, niveau et accès reconstitués.
	_open_site(game, site)
	_press(game.shell.footer, "Améliorer le Marché des Halles")
	game._save()
	game.free()
	game = Game.instantiate()
	game.save_folder = save_folder
	root.add_child(game)
	game.set_process(false)
	await process_frame
	stage = game.city.stage
	_expect(game.world.jobs.get("construction", {}).get("id", "") == site + "/marche" and stage.site_state(site) == "chantier"
		and stage._settlement[site].get_meta("scaffold") == "amelioration" and int(stage._settlement[site].get_meta("rank")) == 2
		and stage.accessible_sites().has(site) and int(stage._settlement["academie"].get_meta("rank")) == 2
		and not stage.age_transition_active() and stage.pending_builds() == 0,
		"Rechargement · échafaudage, niveau et accès reconstitués sans passage d’âge")

	# Dernier niveau : plus aucune borne, seule la campagne lointaine reste autour de la cité.
	game.world.levels["academie"] = 5
	game.render(true)
	stage.complete_age_transition()
	var fade: Tween = stage._palette_transition
	if fade != null and fade.is_running():
		await fade.finished
	await process_frame
	_expect(_bornes(stage).is_empty() and _countryside_matches(stage, 5), "Niveau V · plus aucune borne, la campagne lointaine reste")
	game.free()


func _verify_foundation_guide(folder: String) -> void:
	# Plus aucun cartouche flottant « +  Futaie » : les repères des parcelles suffisent à la fondation.
	var game = Game.instantiate()
	game.save_folder = _test_folder.path_join("lot3-cartouche")
	root.add_child(game)
	game.set_process(false)
	await process_frame
	game.tutorial.skip()
	var stage = game.city.stage
	_expect(game.find_children("CartoucheGuide", "Button", true, false).is_empty() and not stage.has_method("guide_visible"),
		"Fondation · aucun cartouche guidé sur la scène")
	_expect_no_floating_iris(game, "fondation sans guide")
	await _capture(folder, "cartouche-fondation")
	_open_site(game, "futaie")
	_expect(game.city.selected_site == "futaie" and game.shell.sheet.visible, "La parcelle de la futaie s’ouvre sans cartouche")
	_press(game.shell.footer, "Construire le Camp de bûcherons")
	_press(game, "Fermer")
	_expect(stage.site_state("futaie") == "chantier", "La futaie passe en chantier")
	game._advance_world(game.world.jobs["construction"]["end"])
	game.render(true)
	stage.reset_camera()
	_open_site(game, "serre")
	_press(game.shell.footer, "Construire la Serre lunaire")
	_press(game, "Fermer")
	game._advance_world(game.world.jobs["construction"]["end"])
	game.render(true)
	_expect(stage.site_state("serre") == "batie" and game.find_children("CartoucheGuide", "Button", true, false).is_empty(),
		"Fondation achevée · toujours aucun cartouche")
	game.free()

	# Avec Iris : son étape de construction ne pose plus de cartouche sur la scène.
	game = Game.instantiate()
	game.save_folder = _test_folder.path_join("lot3-guide")
	root.add_child(game)
	game.set_process(false)
	await process_frame
	var guide = game.tutorial
	stage = game.city.stage
	var target: String = Route.city_site(game.world, guide.step_id(), guide.state)
	_expect(guide.step_id() == "build_futaie" and not target.is_empty()
		and game.find_children("CartoucheGuide", "Button", true, false).is_empty(),
		"Avec Iris · aucun cartouche, même pendant son étape de construction")
	_expect_no_floating_iris(game, "fondation avec Iris")
	await _capture(folder, "cartouche-avec-iris")
	game.free()


func _verify_legacy_parcels(folder: String) -> void:
	var now := int(Time.get_unix_time_from_system())
	var legacy := CityFixture.established(now)
	# Académie I : la carrière des Rives au niveau II (lot du rang II déjà occupé), un marché posé au Clos
	# (ancien choix hors quartier) et un chantier actif sur la Porte (rang II, ancien choix lui aussi).
	legacy.lots["rives"] = "carriere"
	legacy.lot_levels["rives"] = 2
	legacy.lots["clos"] = "marche"
	legacy.lot_levels["clos"] = 1
	legacy.jobs["construction"] = {"id": "porte/jardin", "start": now - 30, "end": now + 3600}
	var game = await _load_city(_test_folder.path_join("lot3-ancienne"), legacy)
	var stage = game.city.stage
	var served := Layout.reachable_streets(stage.open_streets)
	for id: String in ["rives", "clos", "porte"]:
		_expect(stage.accessible_sites().has(id) and Layout.threshold_served(id, served), "Ancienne partie · %s reste desservi" % id)
	_expect(stage.site_state("rives") == "batie" and int(stage._settlement["rives"].get_meta("rank")) == 2
		and _parcel(stage, "rives", "Parcelle").get_meta("family", "") == "carriere", "La carrière des Rives garde son niveau II")
	_expect(stage.site_state("clos") == "batie" and _parcel(stage, "clos", "Parcelle").get_meta("family", "") == "marche",
		"L’ancien marché du Clos reste à sa place")
	_expect(stage.site_state("porte") == "chantier" and stage._settlement["porte"].get_meta("scaffold") == "chantier"
		and not _bornes(stage).has("porte"), "Le chantier actif de l’ancienne partie garde son échafaudage")
	_expect(_same_items(_bornes(stage), ["belvedere"]), "Seul le site encore fermé de l’anneau suivant porte une borne")
	var site: Vector3 = Layout.SITES["porte"]["position"]
	_expect(Countryside.rank_at(Vector2(site.x, site.z)) <= stage.countryside_rank() and _countryside_matches(stage, stage.countryside_rank()),
		"La campagne s’efface autour du chantier de l’ancienne partie")
	await _lot3_shot(game, folder, "ancienne-partie-rives", "rives", 16.0)
	# Parcelles dédiées : une ancienne partie garde ses bâtiments hors plan ; un terrain libre ne montre que
	# son bâtiment prévu (World.lot_plan()), jamais une liste de choix.
	game.world.levels["academie"] = 2
	game.render(true)
	stage.complete_age_transition()
	_open_site(game, "belvedere")
	_expect(game.shell.sheet_title.text == World.LOT_BUILDINGS["mur"]["name"] and _offered_buildings(game).is_empty()
		and game.world.available_buildings("belvedere") == ["mur"],
		"Ancienne partie · le Belvédère libre montre son seul bâtiment prévu")
	game.free()


func _verify_parcels_after_absence(folder: String) -> void:
	var now := int(Time.get_unix_time_from_system())
	# L’Académie a été livrée pendant l’absence : l’anneau s’ouvre au chargement, sans passage d’âge.
	var away := CityFixture.established(now - 7200)
	away.jobs["construction"] = {"id": "academie", "start": now - 7200, "end": now - 3600}
	var game = await _load_city(_test_folder.path_join("lot3-absence-livree"), away)
	var stage = game.city.stage
	_expect(game.world.building_level("academie") == 2 and int(stage._settlement["academie"].get_meta("rank")) == 2
		and stage.site_state("academie") == "batie" and not stage.age_transition_active() and stage.pending_builds() == 0,
		"Reprise · l’Académie livrée pendant l’absence se pose à son niveau")
	_expect(stage.site_state("belvedere") == "libre" and _shows(stage, "belvedere", "Panneau") and _bornes(stage).has("halles")
		and not _bornes(stage).has("belvedere"), "Reprise · le nouvel anneau est ouvert et les bornes sont passées au suivant")
	await _capture(folder, "reprise-apres-absence-rapport")
	game.chronicle.report_view.close()
	await _lot3_shot(game, folder, "reprise-apres-absence", "belvedere", 16.0)
	game.free()
	# Un chantier encore en cours au retour garde son échafaudage.
	var busy := CityFixture.established(now - 600)
	busy.jobs["construction"] = {"id": "clos/jardin", "start": now - 600, "end": now + 3000}
	game = await _load_city(_test_folder.path_join("lot3-absence-chantier"), busy)
	stage = game.city.stage
	_expect(game.world.jobs.has("construction") and stage.site_state("clos") == "chantier" and _shows(stage, "clos", "Echafaudage"),
		"Reprise · le chantier en cours garde son échafaudage")
	game.free()


func _valley_client(folder: String) -> Array:
	var game = Game.instantiate()
	game.save_folder = folder
	root.add_child(game)
	game.set_process(false)
	game._valley.free()
	var valley := RecordingValley.new()
	game.add_child(valley)
	game._valley = valley
	valley.updated.connect(game._receive_valley)
	game._valley_seat = 2
	valley.state = "connecting"
	return [game, valley]


## Deux clients du même siège : le chantier n’apparaît qu’avec l’instantané accepté du serveur, un ordre
## refusé ne pose rien, et la livraison arrive aux deux.
func _verify_valley_delivery(folder: String) -> void:
	var seat_world := CityFixture.established(int(Time.get_unix_time_from_system()))
	Strategy.ensure(seat_world)
	seat_world.levels["academie"] = 2
	seat_world.resources.merge({"bois": 900.0, "herbes": 900.0, "pierre": 900.0}, true)
	var atlas := Territory.new_map(seat_world.now, true)
	var neighbor := {"seat": 1, "online": true, "level": 1}
	var report := {"finished": [], "rivals": []}
	var first := _valley_client(_test_folder.path_join("lot3-vallee-a"))
	var second := _valley_client(_test_folder.path_join("lot3-vallee-b"))
	var clients := [first, second]
	for client: Array in clients:
		client[1]._deliver(seat_world.snapshot(), neighbor, atlas, report, {})
	var game_a = first[0]
	var valley_a: RecordingValley = first[1]
	# La Porte de l’Aube est dédiée au Marché des Halles (parcelles dédiées, World.LOT_PLAN).
	var site := "porte"
	for client: Array in clients:
		_expect(client[0]._remote_play and client[0].city.stage.site_state(site) == "libre", "Vallée · le lot est libre chez chaque client")
	game_a.city.visit_site(site)
	_press(game_a.shell.footer, "Construire le Marché des Halles")
	var stage_a = game_a.city.stage
	_expect(valley_a.orders == [["build", [site, "marche"]]] and stage_a.site_state(site) == "libre"
		and not _shows(stage_a, site, "Echafaudage"), "Vallée · l’ordre part au serveur ; pas d’échafaudage avant l’instantané accepté")
	var accepted := Actions.perform(seat_world, "build", [site, "marche"])
	first[1]._deliver(seat_world.snapshot(), neighbor, atlas, report, accepted)
	second[1]._deliver(seat_world.snapshot(), neighbor, atlas, report, {})
	for client: Array in clients:
		_expect(accepted.get("ok", false) and client[0].city.stage.site_state(site) == "chantier"
			and _shows(client[0].city.stage, site, "Echafaudage"), "Vallée · l’instantané accepté dresse l’échafaudage chez chaque client")
		_expect(client[0].city.stage.countdown_left() > 0 and client[0].city.stage.countdown_text().contains(":"),
			"Vallée · le compte à rebours du chantier s’affiche chez chaque client")
	game_a.submit_order(["build", "belvedere", "mur"])
	var second_work := Actions.perform(seat_world, "build", ["belvedere", "mur"])
	for client: Array in clients:
		client[1]._deliver(seat_world.snapshot(), neighbor, atlas, report, second_work)
		var stage = client[0].city.stage
		_expect(second_work["ok"] and stage.site_state("belvedere") == "chantier"
			and stage.countdown_text("belvedere").contains(":") and stage.countdown_text(site).contains(":"),
			"Vallée · chaque chantier garde son échafaudage et son compte à rebours")
	game_a.submit_order(["build", "rives", "carriere"])
	var refusal := Actions.perform(seat_world, "build", ["rives", "carriere"])
	first[1]._deliver(seat_world.snapshot(), neighbor, atlas, report, refusal)
	_expect(refusal.get("message") == "Deux chantiers sont déjà en cours." and game_a._order_failed
		and stage_a.site_state("rives") == "libre" and not _shows(stage_a, "rives", "Echafaudage"), "Vallée · un ordre refusé ne pose aucun échafaudage")
	seat_world.advance_to(int(seat_world.jobs["construction"]["end"]))
	for client: Array in clients:
		client[1]._deliver(seat_world.snapshot(), neighbor, atlas, report, {})
	for client: Array in clients:
		var stage = client[0].city.stage
		_expect(stage.site_state(site) == "batie" and int(stage._settlement[site].get_meta("rank")) == 1
			and not _shows(stage, site, "Echafaudage") and _parcel(stage, site, "Parcelle").get_meta("family", "") == "marche",
			"Vallée · la livraison est reçue par les deux clients")
		_expect(stage.countdown_left() < 0 and stage.countdown_text().is_empty(), "Vallée · le compte à rebours disparaît à la livraison")
	if not folder.is_empty():
		for shown: Array in clients:
			for client: Array in clients:
				client[0].visible = client == shown
			await _lot3_shot(shown[0], folder, "vallee-livraison-client-" + ("a" if shown == first else "b"), site)
	for client: Array in clients:
		client[0].free()


# --- Ville v2 · lot 4 : gestes iPhone, plan et raccourcis de quartier ------------------------------------

## Format, marge sûre du haut (encoche) ; la barre d’accueil mesure 34 points.
const LOT4_PHONES := [Vector3i(430, 932, 59), Vector3i(390, 844, 47)]
const LOT4_FOLDERS := ["lot4-430", "lot4-390", "lot4-fondation-430", "lot4-fondation-390"]
const HOME_INDICATOR := 34
## Porte de l’Académie, au fond du perron.
const ACADEMY_DOOR := Vector3(0, 0.6, -2.0)


## Recette du lot 4 à 430 × 932 et 390 × 844, marges sûres d’iPhone simulées, avec de vrais
## InputEventScreenTouch / ScreenDrag injectés dans le viewport. Avec un dossier, les vues sont capturées.
func _verify_lot4(folder: String) -> void:
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	for phone: Vector3i in LOT4_PHONES:
		root.size = Vector2i(phone.x, phone.y)
		root.content_scale_size = Vector2i(phone.x, phone.y)
		await process_frame
		await _verify_lot4_foundation(phone, folder)
		await _verify_lot4_phone(phone, folder)
	Ui.Motion.set_reduce_motion_reader(Callable())
	root.size = previous_size
	root.content_scale_size = previous_canvas


func _verify_lot4_phone(phone: Vector3i, folder: String) -> void:
	var tag := "%d × %d" % [phone.x, phone.y]
	var city := CityDemo.create_world(int(Time.get_unix_time_from_system()))
	var game = await _load_city(_test_folder.path_join("lot4-%d" % phone.x), city)
	game.simulated_safe_area = Rect2(Vector2(root.position) + Vector2(0, phone.z),
		Vector2(phone.x, phone.y - phone.z - HOME_INDICATOR))
	game._update_safe_area()
	await _lot4_settle(game)
	var stage = game.city.stage
	var safe := SafeArea.bounds(Vector2(phone.x, phone.y), game.safe_insets)
	_expect(game.safe_insets == Vector4i(0, phone.z, 0, HOME_INDICATOR), "Lot 4 · marges sûres d’iPhone simulées · " + tag)

	# Cité épurée (retours de Kévin du 2026-12-06) : ni bandeau propre à la cité, ni Académie, Plan, « ? »
	# ou appareil photo ; ⚙ reste seul au-dessus de la cité, en zone sûre.
	var cluttered: Array[String] = []
	for id: String in ["BandeauCite", "RetourAcademie", "PlanCite", "LieuCadre", "OuvrirPhoto"]:
		if game.find_child(id, true, false) != null:
			cluttered.append(id)
	for button: Button in game.shell.frame.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and button.text in ["?", "Académie", "Plan"]:
			cluttered.append(button.text)
	if game.tutorial.help_button.is_visible_in_tree():
		cluttered.append("« ? » du guide")
	var gear: Button = game.shell.settings_button
	_expect(cluttered.is_empty(), "Lot 4 · cité épurée : ni Académie, ni Plan, ni « ? », ni photo · %s %s" % [tag, cluttered])
	_expect(gear.is_visible_in_tree() and safe.encloses(gear.get_global_rect()) and gear.size.y >= 44.0,
		"Lot 4 · ⚙ reste au-dessus de la cité : 44 points, en zone sûre · " + tag)
	var tabs_ok := true
	for tab: Button in game.shell._tab_buttons.values():
		tabs_ok = tabs_ok and tab.size.y >= 48.0 and safe.encloses(tab.get_global_rect())
	_expect(tabs_ok, "Lot 4 · les cinq onglets gardent 48 points au-dessus de la barre d’accueil · " + tag)
	var area := _lot4_area(stage)
	var counters: Rect2 = game.shell._resource_bar.get_global_rect()
	_expect(area.position.y >= counters.end.y - 0.5 and area.position.y <= counters.end.y + 16.0
		and area.end.y <= game.shell._nav_rail.get_global_rect().position.y + 0.5,
		"Lot 4 · la cité se cadre des compteurs aux onglets, sans bandeau entre les deux · " + tag)

	# Cadrage de départ : perron, place et emprises de la fondation au centre de la zone visible. Plus
	# de bouton « Académie » : un double toucher sur un endroit vide ramène au parvis.
	stage.show_plan()
	await _lot4_settle(game)
	_expect(stage.is_camera_offset(), "Lot 4 · la vue d’ensemble quitte le parvis · " + tag)
	_lot4_home(game)
	await _lot4_settle(game)
	_expect(not stage.is_camera_offset(), "Lot 4 · un double toucher sur un endroit vide ramène au parvis · " + tag)
	var framed := true
	for point: Vector3 in [Layout.PERRON, Layout.PLAZA, Layout.SITES["futaie"]["position"], Layout.SITES["serre"]["position"],
			Layout.SITES["atelier"]["position"], Layout.SITES["clos"]["position"]]:
		framed = framed and _lot4_area(stage).has_point(_project_world_point(game, point))
	_expect(framed, "Lot 4 · le départ cadre le perron, la place et les quatre emprises · " + tag)
	await _capture(folder, "depart-%d" % phone.x)

	# Sans feuillet : deux emprises voisines, puis la porte de l’Académie.
	for site: String in ["futaie", "atelier"]:
		_lot4_tap(_lot4_site_point(game, site))
		_expect(game.city.selected_site == site and game.city.inspecting and game.shell.sheet.visible,
			"Lot 4 · sans feuillet, le toucher choisit l’emprise %s · %s" % [site, tag])
		await _lot4_close(game)
	_lot4_tap(_project_world_point(game, ACADEMY_DOOR))
	_expect(game.city.selected_site == "academie" and game.shell.sheet.visible, "Lot 4 · la porte de l’Académie répond au toucher · " + tag)
	await _lot4_close(game)
	# Un double toucher sur l’Académie elle-même ouvre sa fiche (il ne vaut retour au parvis qu’à vide).
	_double_tap_at(_project_world_point(game, ACADEMY_DOOR))
	_expect(game.city.selected_site == "academie" and game.city.inspecting and game.shell.sheet.visible,
		"Lot 4 · un double toucher sur l’Académie ouvre sa fiche · " + tag)
	await _lot4_close(game)

	# Avec feuillet : le centre visible suit chaque cran ; les voisines restent atteignables.
	_lot4_tap(_lot4_site_point(game, "futaie"))
	await _lot4_settle(game)
	_expect(game.shell.sheet.visible and not game.shell.sheet.expanded and _lot4_area_follows_sheet(game),
		"Lot 4 · au premier cran, la zone visible s’arrête au feuillet · " + tag)
	_expect(_lot4_area(stage).has_point(_lot4_site_point(game, "futaie")), "Lot 4 · l’emprise choisie reste au-dessus du feuillet · " + tag)
	await _capture(folder, "feuillet-futaie-%d" % phone.x)
	_lot4_tap(_lot4_site_point(game, "atelier"))
	await _lot4_settle(game)
	_expect(game.city.selected_site == "atelier" and game.shell.sheet.visible
		and _lot4_area(stage).has_point(_lot4_site_point(game, "atelier")),
		"Lot 4 · avec le feuillet ouvert, l’emprise voisine se choisit au toucher · " + tag)
	await _lot4_bring(game, ACADEMY_DOOR)
	_lot4_tap(_project_world_point(game, ACADEMY_DOOR))
	await _lot4_settle(game)
	_expect(game.city.selected_site == "academie" and game.shell.sheet.visible,
		"Lot 4 · avec le feuillet ouvert, la porte de l’Académie répond · " + tag)
	# Une fiche longue (Recherches) a deux crans.
	_press(game.shell.options, "Formation et ateliers")
	_press(game.shell.options, "Recherches")
	await _lot4_settle(game)
	if game.shell.sheet.expanded_height > game.shell.sheet.compact_height + 1.0:
		game.shell.toggle_drawer()
		await _lot4_settle(game)
		_expect(game.shell.sheet.expanded and _lot4_area_follows_sheet(game),
			"Lot 4 · au second cran, la zone visible se recalcule · " + tag)
		if _lot4_area(stage).size.y >= stage.MIN_VIEW_HEIGHT:
			_expect(_lot4_area(stage).has_point(_lot4_site_point(game, "academie")),
				"Lot 4 · au second cran, l’Académie reste visible · " + tag)
		await _capture(folder, "feuillet-deploye-%d" % phone.x)
		game.shell.toggle_drawer()
		await _lot4_settle(game)
		_expect(not game.shell.sheet.expanded and _lot4_area_follows_sheet(game)
			and _lot4_area(stage).has_point(_lot4_site_point(game, "academie")),
			"Lot 4 · retour au premier cran : centre visible recalculé · " + tag)
	else:
		_expect(false, "Lot 4 · la fiche des Recherches a deux crans · " + tag)
	# Pincement sous le feuillet ouvert : la fiche reste, le choix aussi.
	await _lot4_pinch(game, tag + " · avec feuillet")
	_expect(game.city.selected_site == "academie" and game.shell.sheet.visible, "Lot 4 · pincer ne ferme pas le feuillet · " + tag)
	# Double toucher sur un endroit vide, fiche ouverte : la fiche se range et la caméra rejoint le parvis.
	_lot4_home(game)
	await _lot4_settle(game)
	_expect(not game.shell.sheet.visible and not game.city.inspecting and not stage.is_camera_offset(),
		"Lot 4 · double toucher à vide, fiche ouverte : la fiche se range, retour au parvis · " + tag)

	# Pincement sans feuillet, puis un doigt posé pendant le glissement et lâché au-dessus du HUD.
	await _lot4_pinch(game, tag)
	_expect(not game.shell.sheet.visible, "Lot 4 · un pincement n’ouvre aucune fiche · " + tag)
	await _capture(folder, "pincement-%d" % phone.x)
	_lot4_home(game)
	await _lot4_settle(game)
	_lot4_second_finger(game, tag)
	await _lot4_settle(game)

	# Seuil du tap : 6 unités restent un toucher, 8 unités deviennent un glissement.
	_lot4_home(game)
	await _lot4_settle(game)
	var futaie := _lot4_site_point(game, "futaie")
	_atlas_finger(0, true, futaie)
	_lot4_drag(0, futaie, futaie + Vector2(0, 6))
	_atlas_finger(0, false, futaie + Vector2(0, 6))
	_expect(game.city.selected_site == "futaie" and game.shell.sheet.visible, "Lot 4 · un toucher qui bouge de 6 unités reste un tap · " + tag)
	await _lot4_close(game)
	var atelier := _lot4_site_point(game, "atelier")
	_atlas_finger(0, true, atelier)
	_lot4_drag(0, atelier, atelier + Vector2(0, 8))
	_atlas_finger(0, false, atelier + Vector2(0, 8))
	_expect(not game.shell.sheet.visible and not game.city.inspecting, "Lot 4 · au-delà de 7 unités, le toucher n’est plus un tap · " + tag)

	# Zoom continu de la vue rapprochée à la vue d’ensemble ; en reculant, la vue se redresse.
	_lot4_home(game)
	await _lot4_settle(game)
	var middle := _lot4_area(stage).get_center()
	for i in 3:
		_lot4_spread(middle, 12.0, 170.0)
	var close_size: float = stage.camera.size
	var close_pitch: float = stage.camera.global_transform.basis.z.y
	for i in 4:
		_lot4_spread(middle, 170.0, 12.0)
	_expect(is_equal_approx(close_size, stage.MIN_ZOOM) and is_equal_approx(stage.camera.size, stage.max_zoom())
		and stage.is_plan_view(), "Lot 4 · le pincement va de la vue rapprochée à la vue d’ensemble · " + tag)
	_expect(stage.camera.global_transform.basis.z.y > close_pitch + 0.05, "Lot 4 · en reculant, la vue se redresse · " + tag)
	await _lot4_settle(game)

	# Vue d’ensemble atteinte au pincement : épurée, sans raccourcis de quartier ; un double toucher sur
	# un endroit vide en revient au parvis.
	_expect(stage.find_children("Quartier_*", "", true, false).is_empty(),
		"Lot 4 · la vue d’ensemble n’affiche plus de raccourcis de quartier · " + tag)
	await _capture(folder, "plan-%d" % phone.x)
	_lot4_home(game)
	await _lot4_settle(game)
	_expect(not stage.is_plan_view() and not stage.is_camera_offset(),
		"Lot 4 · depuis la vue d’ensemble, un double toucher à vide revient au parvis · " + tag)

	# Site exigu ou ambigu : la liste des noms départage.
	stage.show_plan()
	await _lot4_settle(game)
	var between := (_lot4_site_point(game, "futaie") + _lot4_site_point(game, "atelier")) * 0.5
	_lot4_tap(between)
	await _lot4_settle(game)
	_expect(stage.choices_visible() and "futaie" in stage.choice_names() and "atelier" in stage.choice_names()
		and not game.shell.sheet.visible, "Lot 4 · un toucher ambigu ouvre la liste des noms · " + tag)
	await _capture(folder, "choix-sites-%d" % phone.x)
	var choice := stage.find_child("Choix_atelier", true, false) as Button
	if choice != null:
		_expect(_lot4_area(stage).encloses(choice.get_global_rect()), "Lot 4 · la liste reste dans la zone visible · " + tag)
		_touch_button(choice)
	_expect(not stage.choices_visible() and game.city.selected_site == "atelier" and game.shell.sheet.visible,
		"Lot 4 · le nom choisi ouvre la bonne fiche · " + tag)
	await _lot4_close(game)

	# Le cadrage manuel survit à un aller-retour vers un autre écran ; le plan aussi.
	_lot4_home(game)
	await _lot4_settle(game)
	var start := _lot4_area(stage).get_center()
	_atlas_finger(0, true, start)
	_lot4_drag(0, start, start + Vector2(-60, 90))
	_atlas_finger(0, false, start + Vector2(-60, 90))
	await _lot4_settle(game)
	var kept: Vector3 = stage.camera_offset()
	var kept_zoom: float = stage.camera.size
	_touch_button(game.shell._tab_buttons["territoires"])
	await _lot4_settle(game)
	_touch_button(game.shell._tab_buttons["cité"])
	await _lot4_settle(game)
	stage = game.city.stage
	_expect(game.view == "cité" and stage.camera_offset().distance_to(kept) < 0.01 and is_equal_approx(stage.camera.size, kept_zoom),
		"Lot 4 · un aller-retour vers les Territoires retrouve le cadrage manuel · " + tag)
	stage.show_plan()
	await _lot4_settle(game)
	_touch_button(game.shell._tab_buttons["expéditions"])
	await _lot4_settle(game)
	_touch_button(game.shell._tab_buttons["cité"])
	await _lot4_settle(game)
	stage = game.city.stage
	_expect(stage.is_plan_view(), "Lot 4 · la vue d’ensemble se retrouve après un aller-retour · " + tag)

	# Bords système : ni la barre d’accueil ni la barre d’état ne commencent un geste.
	_lot4_home(game)
	await _lot4_settle(game)
	var resting: Vector3 = stage.camera_offset()
	for edge: Vector2 in [Vector2(phone.x * 0.5, phone.y - 12), Vector2(phone.x * 0.5, 18)]:
		var toward := Vector2(0, -120) if edge.y > 100.0 else Vector2(0, 120)
		_atlas_finger(0, true, edge)
		_lot4_drag(0, edge, edge + toward)
		_atlas_finger(0, false, edge + toward)
	_expect(stage.camera_offset().distance_to(resting) < 0.001 and stage._touch_points.is_empty() and not game.shell.sheet.visible,
		"Lot 4 · les gestes du système aux bords de l’écran ne déplacent pas la cité · " + tag)

	await _lot4_inertia(game, tag)
	game.free()


## Inertie, dépassement des limites et mouvement réduit (lecteur de préférence forcé).
func _lot4_inertia(game: Control, tag: String) -> void:
	var stage = game.city.stage
	Ui.Motion.set_reduce_motion_reader(func() -> bool: return false)
	stage.go_home()
	await _lot4_settle(game)
	var finger := _lot4_area(stage).get_center()
	_atlas_finger(0, true, finger)
	for i in 6:
		_lot4_drag(0, finger, finger + Vector2(0, 24))
		finger += Vector2(0, 24)
	_atlas_finger(0, false, finger)
	var velocity: Vector3 = stage.camera_velocity()
	_expect(velocity.z < -0.5, "Lot 4 · au lâcher, la caméra garde la vitesse du glissement · " + tag)
	var released: Vector3 = stage.camera_offset()
	for i in 12:
		stage.advance_camera(1.0 / 60.0)
	_expect(stage.camera_offset().z < released.z - 0.05, "Lot 4 · l’inertie prolonge le glissement · " + tag)
	for i in 300:
		stage.advance_camera(1.0 / 60.0)
	_expect(stage.camera_velocity() == Vector3.ZERO and stage.camera_idle(), "Lot 4 · l’inertie s’amortit jusqu’au repos · " + tag)

	stage.show_plan()
	await _lot4_settle(game)
	finger = _lot4_area(stage).get_center()
	_atlas_finger(0, true, finger)
	var most := 0.0
	for i in 12:
		_lot4_drag(0, finger, finger + Vector2(0, 40))
		finger += Vector2(0, 40)
		most = maxf(most, CityCamera.outside(stage.camera_offset(), stage._bounds()))
	_expect(most > 0.3 and most <= CityCamera.OVERSHOOT, "Lot 4 · au-delà des limites, le dépassement reste sous 2 unités (%.2f) · %s" % [most, tag])
	_atlas_finger(0, false, finger)
	stage.advance_camera(1.0 / 60.0)
	_expect(CityCamera.outside(stage.camera_offset(), stage._bounds()) > 0.0, "Lot 4 · le retour aux limites est progressif · " + tag)
	for i in 300:
		stage.advance_camera(1.0 / 60.0)
	_expect(CityCamera.outside(stage.camera_offset(), stage._bounds()) == 0.0 and stage.camera_idle(),
		"Lot 4 · la caméra revient doucement dans ses limites · " + tag)

	# « Réduire les animations » : ni inertie ni retour animé, trajets brefs.
	Ui.Motion.set_reduce_motion_reader(func() -> bool: return true)
	finger = _lot4_area(stage).get_center()
	_atlas_finger(0, true, finger)
	for i in 12:
		_lot4_drag(0, finger, finger + Vector2(0, 40))
		finger += Vector2(0, 40)
	_atlas_finger(0, false, finger)
	_expect(stage.camera_velocity() == Vector3.ZERO and CityCamera.outside(stage.camera_offset(), stage._bounds()) == 0.0,
		"Lot 4 · mouvement réduit : pas d’inertie, la caméra se pose aussitôt · " + tag)
	var started := Time.get_ticks_msec()
	_lot4_home(game)
	await _lot4_settle(game)
	_expect(not stage.is_camera_offset() and Time.get_ticks_msec() - started < 400, "Lot 4 · mouvement réduit : le retour au parvis est bref · " + tag)
	Ui.Motion.set_reduce_motion_reader(Callable())


## Pincement réel autour du centre de la zone visible : le sol sous le point entre les deux doigts
## suit ce point, que les doigts s’écartent ou se déplacent ensemble.
func _lot4_pinch(game: Control, tag: String) -> void:
	var stage = game.city.stage
	var middle := _lot4_area(stage).get_center()
	var anchor: Vector3 = stage._ground_point(_lot4_local(stage, middle))
	var before: float = stage.camera.size
	var left := middle - Vector2(40, 0)
	var right := middle + Vector2(40, 0)
	_atlas_finger(0, true, left)
	_atlas_finger(1, true, right)
	_lot4_drag(1, right, right + Vector2(60, 0))
	right += Vector2(60, 0)
	var mid := (left + right) * 0.5
	var under: Vector3 = stage._ground_point(_lot4_local(stage, mid))
	_expect(stage.camera.size < before and Vector2(under.x - anchor.x, under.z - anchor.z).length() < 0.05,
		"Lot 4 · pincer garde fixe le point entre les deux doigts · " + tag)
	_lot4_drag(0, left, left + Vector2(0, -30))
	left += Vector2(0, -30)
	mid = (left + right) * 0.5
	under = stage._ground_point(_lot4_local(stage, mid))
	_expect(Vector2(under.x - anchor.x, under.z - anchor.z).length() < 0.05, "Lot 4 · le sol suit le milieu des doigts · " + tag)
	_atlas_finger(1, false, right)
	_atlas_finger(0, false, left)
	_expect(stage._touch_points.is_empty() and not stage._pressed, "Lot 4 · le pincement se termine au lâcher · " + tag)
	await _lot4_settle(game)


## Glissement d’un doigt, second doigt posé sur le bandeau, puis lâcher au-dessus des onglets.
func _lot4_second_finger(game: Control, tag: String) -> void:
	var stage = game.city.stage
	var finger := _lot4_area(stage).get_center()
	var grip: Vector3 = stage._ground_point(_lot4_local(stage, finger))
	_atlas_finger(0, true, finger)
	_lot4_drag(0, finger, finger + Vector2(0, 50))
	finger += Vector2(0, 50)
	var under: Vector3 = stage._ground_point(_lot4_local(stage, finger))
	_expect(Vector2(under.x - grip.x, under.z - grip.z).length() < 0.05, "Lot 4 · en glissant, le sol reste sous le doigt · " + tag)
	var counter: Control = game.shell._counter_buttons["population"]
	var second := counter.get_global_rect().get_center()
	_atlas_finger(1, true, second)
	_expect(stage._touch_points.size() == 2 and not game.shell._reserve_layer.visible,
		"Lot 4 · un second doigt posé sur le bandeau rejoint le geste · " + tag)
	_lot4_drag(1, second, second + Vector2(0, 60))
	_atlas_finger(1, false, second + Vector2(0, 60))
	grip = stage._ground_point(_lot4_local(stage, finger))
	_lot4_drag(0, finger, finger + Vector2(20, 40))
	finger += Vector2(20, 40)
	under = stage._ground_point(_lot4_local(stage, finger))
	_expect(Vector2(under.x - grip.x, under.z - grip.z).length() < 0.05,
		"Lot 4 · le doigt restant poursuit le glissement sans saut · " + tag)
	var tab: Button = game.shell._tab_buttons["chronique"]
	var dock := tab.get_global_rect().get_center()
	_lot4_drag(0, finger, dock)
	_atlas_finger(0, false, dock)
	_expect(stage._touch_points.is_empty() and not stage._pressed and game.view == "cité" and not game.shell.sheet.visible,
		"Lot 4 · la fin du geste est reçue au-dessus des onglets · " + tag)


## Deux doigts symétriques autour d’un point : écart de départ, puis écart d’arrivée.
func _lot4_spread(middle: Vector2, from: float, to: float) -> void:
	_atlas_finger(0, true, middle - Vector2(from, 0))
	_atlas_finger(1, true, middle + Vector2(from, 0))
	_lot4_drag(0, middle - Vector2(from, 0), middle - Vector2(to, 0))
	_lot4_drag(1, middle + Vector2(from, 0), middle + Vector2(to, 0))
	_atlas_finger(0, false, middle - Vector2(to, 0))
	_atlas_finger(1, false, middle + Vector2(to, 0))


func _lot4_drag(index: int, from: Vector2, to: Vector2) -> void:
	var drag := InputEventScreenDrag.new()
	drag.index = index
	drag.position = to
	drag.relative = to - from
	root.push_input(drag, true)


func _lot4_tap(at: Vector2) -> void:
	_atlas_finger(0, true, at)
	_atlas_finger(0, false, at)


## Ferme la fiche par son bouton et attend que la cité se pose.
func _lot4_close(game: Control) -> void:
	for attempt in 3:
		if not game.shell.sheet.visible:
			break
		if _find_button(game, "Fermer") != null:
			_press(game, "Fermer")
		elif _find_button(game, "Retour") != null:
			_press(game, "Retour")
		else:
			game.dismiss_details()
		await _lot4_settle(game)


## Haut d’un site (point visé par les repères), en coordonnées du canvas.
func _lot4_site_point(game: Control, id: String) -> Vector2:
	var site: Dictionary = Layout.SITES[id]
	return _project_world_point(game, site["position"] + Vector3.UP * float(site["size"]) * 0.49)


## Zone visible de la cité, en coordonnées du canvas.
func _lot4_area(stage: Control) -> Rect2:
	return stage.get_global_transform_with_canvas() * stage.framing_area()


func _lot4_local(stage: Control, point: Vector2) -> Vector2:
	return stage.get_global_transform_with_canvas().affine_inverse() * point


## Double toucher sur un endroit vide de la zone visible : la cité revient au parvis de l’Académie.
func _lot4_home(game: Control) -> void:
	_double_tap_at(_lot4_empty_point(game))


## Point de la zone visible où un toucher ne vise ni site, ni repère, ni bâtiment remarquable.
func _lot4_empty_point(game: Control) -> Vector2:
	var stage = game.city.stage
	var area := _lot4_area(stage).grow(-20.0)
	for row in range(1, 12):
		for column in range(1, 8):
			var point := area.position + area.size * Vector2(column / 8.0, row / 12.0)
			var local := _lot4_local(stage, point)
			var free: bool = stage.sites_near(local).is_empty() and stage._landmark_at(local).is_empty()
			for marker: Control in stage._markers.values():
				free = free and not (marker.is_visible_in_tree() and marker.get_global_rect().grow(8.0).has_point(point))
			if free:
				return point
	_expect(false, "Lot 4 · un endroit vide existe dans la zone visible")
	return area.position


## La zone visible s’arrête au feuillet, à son cran du moment.
func _lot4_area_follows_sheet(game: Control) -> bool:
	var stage = game.city.stage
	var top: float = game.shell.sheet.get_global_rect().position.y
	var bottom := _lot4_area(stage).end.y
	return stage.framing_area().is_equal_approx(stage.view_area()) and bottom <= top + 0.5 and bottom >= top - 12.0


## Laisse passer trajets, inertie, fiches et mises en page (au plus 2,5 s).
func _lot4_settle(game: Control) -> void:
	var started := Time.get_ticks_msec()
	var calm := 0
	while calm < 4 and Time.get_ticks_msec() - started < 2500:
		await process_frame
		var stage = game.city.stage
		var busy: bool = game.shell.sheet.has_meta(&"_ui_sheet")
		if is_instance_valid(stage):
			busy = busy or not stage.camera_idle() or stage._area_pending
		calm = 0 if busy else calm + 1


## Amène un point de la cité au centre de la zone visible par un vrai glissement d’un doigt, commencé dans
## la zone visible (le doigt peut finir au-dessus du feuillet).
func _lot4_bring(game: Control, point: Vector3) -> void:
	var stage = game.city.stage
	var center := _lot4_area(stage).get_center()
	var finish := center + (center - _project_world_point(game, point))
	_atlas_finger(0, true, center)
	_lot4_drag(0, center, center.lerp(finish, 0.5))
	_lot4_drag(0, center.lerp(finish, 0.5), finish)
	# Le doigt s’immobilise avant le lâcher : pas d’inertie.
	await create_timer(0.15).timeout
	_atlas_finger(0, false, finish)
	await _lot4_settle(game)


## Partie neuve : l’ouverture de la cité cadre le perron, la place et les quatre emprises de la fondation
## dans la zone visible, marges sûres d’iPhone comprises.
func _verify_lot4_foundation(phone: Vector3i, folder: String) -> void:
	var tag := "%d × %d" % [phone.x, phone.y]
	var city := World.new(int(Time.get_unix_time_from_system()))
	var game = await _load_city(_test_folder.path_join("lot4-fondation-%d" % phone.x), city)
	game.simulated_safe_area = Rect2(Vector2(root.position) + Vector2(0, phone.z),
		Vector2(phone.x, phone.y - phone.z - HOME_INDICATOR))
	game._update_safe_area()
	await _lot4_settle(game)
	var stage = game.city.stage
	var framed: bool = not stage.is_camera_offset()
	for point: Vector3 in [Layout.PERRON, Layout.PLAZA]:
		framed = framed and _lot4_area(stage).has_point(_project_world_point(game, point))
	for site: String in ["futaie", "serre", "atelier", "clos"]:
		var marker: Button = stage._markers[site]
		framed = framed and marker.visible and _lot4_area(stage).encloses(marker.get_global_rect())
	_expect(framed, "Lot 4 · la fondation s’ouvre sur le perron, la place et les quatre emprises · " + tag)
	await _capture(folder, "depart-fondation-%d" % phone.x)
	game.free()


# --- Lot 5 · rue vivante ----------------------------------------------------------------------------

const LOT5_FOLDERS := ["lot5-bourg"]
const CityLife = preload("res://scripts/city_life.gd")


## Bourg III : Académie III, scierie à l’Estacade, mur (habit de forge) aux Remparts, marché à la Porte,
## carrière aux Rives, jardin au Clos, infirmerie aux Halles ; le Belvédère reste libre pour un chantier.
## Comme une ancienne cité, tous les postes sont pourvus.
static func lot5_world(timestamp: int) -> World:
	var city := World.new(timestamp)
	var state := city.snapshot()
	state["levels"] = {"futaie": 3, "serre": 3, "atelier": 3, "academie": 3}
	state["resources"].merge({"bois": 2400.0, "herbes": 1800.0, "cristaux": 460.0, "pierre": 600.0, "ecus": 220.0}, true)
	var plan := {"clos": "jardin", "rives": "carriere", "estacade": "scierie", "porte": "marche", "remparts": "mur",
		"halles": "infirmerie"}
	state["lots"].merge(plan, true)
	for lot in plan:
		state["lot_levels"][lot] = 2
	state.erase("population")
	city.restore(state)
	return city


## Avance l’horloge d’ambiance d’un pas et échantillonne les trois couches, comme une image de jeu.
func _lot5_tick(stage, seconds := 0.37) -> void:
	await process_frame
	stage.ambience_clock += seconds
	stage.sample_ambience()


func _lot5_look(stage, site: String, zoom := 12.5) -> void:
	var at: Vector3 = Layout.SITES[site]["position"]
	stage.set_camera_view(at + Vector3(0, 0, 0.9), zoom)


## Recette du lot 5 (rue vivante). folder non vide : captures 430 × 932.
func _verify_lot5(folder: String) -> void:
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = Vector2i(430, 932)
	root.content_scale_size = Vector2i(430, 932)
	Ui.Motion.set_reduce_motion_reader(func() -> bool: return false)
	Ui.Motion.set_power_saving_reader(func() -> bool: return false)
	var city := lot5_world(int(Time.get_unix_time_from_system()))
	var game = await _load_city(_test_folder.path_join("lot5-bourg"), city)
	var stage = game.city.stage
	stage.flush_builds()
	await process_frame
	var world: World = game.world
	var life = stage.life_layer()
	var motion = stage.trades_layer()
	_expect(stage.academy_level() == 3 and stage.ambience_allowed(), "Lot 5 · Bourg III ouvert, ambiance permise")

	# Densité : les passants représentent la population.
	_expect(life.walkers.size() == CityLife.count_for_population(world.population) and life.walkers.size() > 0,
		"Lot 5 · %d passants pour %d habitants" % [life.walkers.size(), world.population])
	var counts: Array[int] = []
	for people: int in [32_000, 192_000, 64_000]:
		stage.population = people
		stage.synchronize()
		counts.append(life.walkers.size())
	_expect(counts[0] == CityLife.count_for_population(32_000) and counts[1] == CityLife.count_for_population(192_000)
		and counts[2] == CityLife.count_for_population(64_000) and counts[0] < counts[2] and counts[2] < counts[1],
		"Lot 5 · la densité suit la population (32 000 → %d, 192 000 → %d, 64 000 → %d)" % counts)
	stage.population = 0
	stage.synchronize()
	_expect(life.walkers.is_empty(), "Lot 5 · aucune population, aucun passant")
	game.city.sync_stage()
	_expect(stage.population == world.population, "Lot 5 · la scène lit World.population")

	# Destinations : les ouvriers vont aux ateliers affectés, par la chaussée, jusqu’au seuil.
	var assigned: Dictionary = world.worker_assignments()
	var to_work := true
	for id: String in life.destinations:
		to_work = to_work and int(assigned.get(id, 0)) > 0
	_expect(to_work and not life.destinations.is_empty(), "Lot 5 · les ouvriers vont aux ateliers affectés · %s" % life.destinations)
	_expect(life.count_of("charrette") == 1 and life.count_of("eleve") >= 1, "Lot 5 · une charrette et des élèves sur le parvis")
	var on_road := true
	for actor in life.walkers:
		var road = actor.route
		if road.loop:
			continue
		var s := 0.0
		while s <= road.length:
			var p: Vector2 = road.at(s)[0]
			var nearest := INF
			for name: String in stage.open_streets:
				nearest = minf(nearest, Layout.distance_to_street(p, name))
			for id: String in Layout.SITES:
				var door: Array = Layout.access_segment(id)
				var a := Vector2(door[0].x, door[0].z)
				var b := Vector2(door[1].x, door[1].z)
				nearest = minf(nearest, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) - 0.3)
			if nearest > 0.3:
				on_road = false
				printerr("  hors chaussée : %s à %s (%.2f)" % [actor.node.name, p, nearest])
				break
			s += 0.5
		if actor.kind == "ouvrier":
			var door: Vector3 = Layout.access_segment(actor.site)[0]
			on_road = on_road and road.at(road.length)[0].distance_to(Vector2(door.x, door.z)) < 0.05
	_expect(on_road, "Lot 5 · passants et charrette restent sur la chaussée et finissent au seuil")

	# Sens de marche et arrêt à la porte : un ouvrier fait demi-tour au seuil.
	var worker = null
	for actor in life.walkers:
		if actor.kind == "ouvrier":
			worker = actor
			break
	_expect(worker != null, "Lot 5 · au moins un ouvrier en chemin")
	if worker != null:
		var road = worker.route
		var duration: float = road.length / worker.speed
		var half: float = duration + CityLife.DWELL
		var base: float = -worker.phase * 2.0 * half
		var middle: Vector2 = road.at(road.length * 0.5)[0]
		var eye := Transform3D(stage.camera.global_transform.basis, Vector3(middle.x, 0, middle.y) + stage.camera.global_transform.basis.z * 40.0)
		var frame := Vector2(500, 500)
		life._place(worker, base + duration * 0.5, eye, frame)
		var going: float = worker.node.rotation.y
		life._place(worker, base + half + duration * 0.5, eye, frame)
		var back: float = worker.node.rotation.y
		_expect(absf(angle_difference(going, back)) > 2.6, "Lot 5 · l’ouvrier revient en sens inverse (%.2f / %.2f)" % [going, back])
		life._place(worker, base + duration + CityLife.DWELL * 0.4, eye, frame)
		var door: Vector3 = Layout.access_segment(worker.site)[0]
		_expect(Vector2(worker.node.position.x, worker.node.position.z).distance_to(Vector2(door.x, door.z)) < 0.15,
			"Lot 5 · arrêt à la porte de " + worker.site)

	# Atelier qui produit : vapeur de l’alambic ; à l’arrêt, plus rien ; à la reprise, la vapeur revient.
	_lot5_look(stage, "atelier")
	await _lot5_tick(stage)
	await _lot5_tick(stage)
	_expect(motion.station_working("atelier") and motion.emissions("atelier") > 0, "Lot 5 · l’alambic de l’atelier fume")
	var alchemists := int(assigned.get("atelier", 0))
	_expect(alchemists > 0 and world.release_workers("atelier", alchemists), "Lot 5 · suspendre l’alchimie (retirer ses ouvriers)")
	game.render(true)
	await _lot5_tick(stage)
	_expect(not motion.station_working("atelier") and motion.emissions("atelier") == 0,
		"Lot 5 · un atelier sans production n’émet rien")
	_expect(not life.destinations.has("atelier"), "Lot 5 · plus aucun passant ne va à l’atelier arrêté")
	_expect((stage._settlement["atelier"] as Node3D).get_node("Parcelle").visible, "Lot 5 · l’atelier arrêté reste dessiné")
	await _capture(folder, "atelier-arret")
	_expect(world.assign_workers("atelier", alchemists), "Lot 5 · reprendre l’alchimie")
	game.render(true)
	await _lot5_tick(stage)
	_expect(motion.station_working("atelier") and motion.emissions("atelier") > 0 and life.destinations.has("atelier"),
		"Lot 5 · l’atelier repart et ses ouvriers reviennent")

	# Scierie : la roue mobile remplace la roue cuite et tourne ; la scie a son chevalet.
	_lot5_look(stage, "estacade")
	await _lot5_tick(stage)
	await _lot5_tick(stage)
	var parcel: Node3D = (stage._settlement["estacade"] as Node3D).get_node("Parcelle")
	var wheel: Node3D = null
	for pivot: Node in parcel.find_children("Animation", "Node3D", true, false):
		if pivot.get_meta(&"anim", "") == "roue":
			wheel = pivot
	var own_wheel := wheel != null and not wheel.find_children("*", "MeshInstance3D", false, false).is_empty()
	_expect(own_wheel and motion.turning("estacade") and motion.has_station("estacade"),
		"Lot 5 · la roue de la scierie tourne (roue cuite à part, sous son ancrage)")

	# Forges : marteau, lopin et étincelles du mur (habit de forge) aux Remparts.
	_lot5_look(stage, "remparts")
	await _lot5_tick(stage, 0.05)
	_expect(motion.station_working("remparts") and motion.emissions("remparts") > 0, "Lot 5 · le marteau frappe et les étincelles jaillissent")
	await _lot5_shots(stage, folder)

	# Retirer puis restaurer une affectation : la futaie perd puis retrouve ses passants.
	var woodcutters := int(world.worker_assignments().get("futaie", 0))
	_expect(woodcutters > 0 and life.destinations.has("futaie"), "Lot 5 · des passants vont à la futaie")
	world.release_workers("futaie", woodcutters)
	game.render(true)
	_expect(not life.destinations.has("futaie") and not stage.site_running("futaie"), "Lot 5 · affectation retirée : plus de passant vers la futaie")
	world.assign_workers("futaie", woodcutters)
	game.render(true)
	_expect(life.destinations.has("futaie") and stage.site_running("futaie"), "Lot 5 · affectation restaurée : les passants reviennent")

	# Chantier : ouvrier et palan pendant les travaux, retirés à la livraison.
	var offered: Array[String] = world.available_buildings("belvedere")
	var raised: String = offered[0] if not offered.is_empty() else ""
	_expect(not raised.is_empty() and world.build_on("belvedere", raised), "Lot 5 · chantier lancé au Belvédère · " + raised)
	game.render(true)
	stage.flush_builds()
	_expect(motion.has_station("chantier:belvedere"), "Lot 5 · ouvrier et palan sur le chantier")
	_lot5_look(stage, "belvedere")
	await _lot5_tick(stage)
	await _capture(folder, "chantier")
	world.advance_to(world.now + int(World.LOT_BUILDINGS.get(raised, {}).get("duration", 0)) + 1)
	game.render(true)
	stage.flush_builds()
	await _lot5_tick(stage)
	_expect(not motion.has_station("chantier:belvedere") and stage.site_state("belvedere") == "batie",
		"Lot 5 · ouvrier et palan retirés à la livraison")

	# Hors champ : seuls les passants dans le cadre sont placés ; un poste hors champ n’émet rien.
	stage.set_camera_view(Layout.PLAZA + Vector3(0, 0, 0.6), stage.MIN_ZOOM)
	await _lot5_tick(stage)
	var framed := true
	# Marge de rejet : 0,8 unité du monde autour du cadre (la silhouette d’un passant).
	var margin: float = 0.9 * stage._viewport.size.x / stage.visible_width()
	for actor in life.walkers:
		if actor.node.visible:
			var spot: Vector2 = stage.camera.unproject_position(actor.node.position)
			if not Rect2(-Vector2.ONE * margin, Vector2(stage._viewport.size) + Vector2.ONE * margin * 2.0).has_point(spot):
				framed = false
				printerr("  passant hors cadre : %s en %s (%s, marge %.0f)" % [actor.node.name, spot, stage._viewport.size, margin])
	_expect(framed and life.visible_walkers < life.walkers.size(), "Lot 5 · aucun passant placé hors champ (%d / %d)" % [life.visible_walkers, life.walkers.size()])
	_expect(motion.station_working("remparts") and motion.emissions("remparts") == 0, "Lot 5 · la forge hors champ n’émet rien")
	stage.set_camera_view(Vector3(-40, 0, -60), stage.MIN_ZOOM)
	await _lot5_tick(stage)
	await _lot5_tick(stage)
	_expect(life.visible_walkers == 0 and motion.visible_stations == 0, "Lot 5 · rien n’est placé loin de la rue")

	# Plan général : passants et métiers au repos.
	stage.reset_camera()
	stage.show_plan()
	stage.settle_camera()
	await _lot5_tick(stage)
	_expect(stage.is_plan_view() and not stage.street_life_running() and not life.visible and motion.emissions("atelier") == 0,
		"Lot 5 · sur le plan, l’ambiance de la rue s’arrête")
	await _capture(folder, "plan")
	stage.reset_camera()
	await _lot5_tick(stage)
	_expect(stage.street_life_running() and life.visible, "Lot 5 · retour au parvis : la rue reprend")

	# Arrière-plan : plus aucune mise à jour, l’horloge d’ambiance s’arrête.
	stage.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var samples: int = stage.ambience_samples
	var clock: float = stage.ambience_clock
	var placed: int = life.updates
	for i in 6:
		await process_frame
	_expect(stage.ambience_samples == samples and stage.ambience_clock == clock and life.updates == placed and not life.visible,
		"Lot 5 · rien n’est mis à jour en arrière-plan")
	stage.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	for i in 3:
		await process_frame
	_expect(stage.ambience_samples > samples, "Lot 5 · au retour au premier plan, l’ambiance reprend")
	# Scène cachée (autre écran) : rien non plus.
	stage.hide()
	await process_frame
	samples = stage.ambience_samples
	for i in 4:
		await process_frame
	_expect(stage.ambience_samples == samples, "Lot 5 · rien n’est mis à jour quand la cité est cachée")
	stage.show()

	# Réduire les animations, puis mode économie d’énergie : la rue au repos, les métiers reconnaissables.
	for setting: String in ["Réduire les animations", "économie d’énergie"]:
		if setting == "Réduire les animations":
			Ui.Motion.set_reduce_motion_reader(func() -> bool: return true)
		else:
			Ui.Motion.set_reduce_motion_reader(func() -> bool: return false)
			Ui.Motion.set_power_saving_reader(func() -> bool: return true)
		_lot5_look(stage, "estacade")
		await _lot5_tick(stage)
		await _lot5_settle(stage)
		var resting: bool = not stage.ambience_allowed() and not life.visible and motion.emissions("atelier") == 0 \
			and not motion.turning("estacade") and parcel.is_visible_in_tree()
		_expect(resting, "Lot 5 · %s : rue au repos, modèles et enseignes en place" % setting)
		_expect(not stage.wants_frames(), "Lot 5 · %s : la cité immobile laisse le moteur se reposer" % setting)
		samples = stage.ambience_samples
		clock = stage.ambience_clock
		for i in 4:
			await process_frame
		_expect(stage.ambience_samples == samples and stage.ambience_clock == clock, "Lot 5 · %s : aucune mise à jour" % setting)
		game.city.visit_site("estacade")
		_expect(game.city.selected_site == "estacade" and game.shell.sheet.visible, "Lot 5 · %s : la sélection reste disponible" % setting)
		await _capture(folder, "repos-scierie" if setting == "Réduire les animations" else "economie-scierie")
		game.dismiss_details()
	Ui.Motion.set_power_saving_reader(Callable())
	Ui.Motion.set_reduce_motion_reader(Callable())
	game.free()
	root.size = previous_size
	root.content_scale_size = previous_canvas


# --- iPhone · préférence de mouvement (build 225 : « la ville n’est pas du tout animée ») -------------

const MOTION_FOLDERS := ["iphone-mouvement"]


## Les cas de la préférence : -1 (inconnue, pilote iOS de Godot 4.7) laisse tout animé, sur toutes les
## plateformes ; seuls le système (1) et le réglage du jeu « Réduire les animations » coupent le mouvement.
func _verify_motion_preference() -> void:
	var cases := [
		["iOS", -1, false, true, "actives"], ["Windows", -1, false, true, "actives"], ["iOS", 0, false, true, "actives"],
		["iOS", 1, false, false, "systeme"], ["iOS", -1, true, false, "jeu"], ["iOS", 1, true, false, "systeme"]]
	Ui.Motion.set_power_saving_reader(func() -> bool: return false)
	for case: Array in cases:
		Ui.Motion.set_platform_reader(func() -> String: return case[0])
		Ui.Motion.set_system_preference_reader(func() -> int: return case[1])
		Ui.Motion.set_reduce_motion_reader(func() -> bool: return case[2])
		_expect(Ui.Motion.Transition.platform() == case[0] and Ui.Motion.has_movement() == case[3]
			and Ui.Motion.motion_state() == case[4],
			"iPhone · %s, préférence %d, réglage du jeu %s : mouvement %s (%s)" % case)
	Ui.Motion.set_platform_reader(func() -> String: return "iOS")
	Ui.Motion.set_system_preference_reader(func() -> int: return -1)
	Ui.Motion.set_reduce_motion_reader(Callable())
	_expect(Ui.Motion.has_movement(), "iPhone · sans réglage du jeu, la préférence inconnue laisse le mouvement")
	Ui.Motion.set_power_saving_reader(func() -> bool: return true)
	_expect(Ui.Motion.has_movement() and Ui.Motion.motion_state() == "economie"
		and Ui.Motion.motion_status().begins_with("Animations : économie d’énergie"),
		"iPhone · économie d’énergie : signalée, les transitions de l’interface restent permises")
	Ui.Motion.set_power_saving_reader(func() -> bool: return false)
	_expect(Ui.Motion.motion_status() == "Animations : actives · préférence système inconnue (-1) · iOS",
		"iPhone · l’indicateur lit « %s »" % Ui.Motion.motion_status())

	# La cité d’un iPhone (préférence -1) au cadrage de départ : passants, métiers et cultures tournent.
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = Vector2i(430, 932)
	root.content_scale_size = Vector2i(430, 932)
	var game = await _load_city(_test_folder.path_join("iphone-mouvement"), lot5_world(int(Time.get_unix_time_from_system())))
	var stage = game.city.stage
	stage.flush_builds()
	stage.reset_camera()
	await _lot5_settle(stage)
	await _lot5_tick(stage)
	var life = stage.life_layer()
	_expect(game.shell._movement_enabled and not stage._overview() and stage.ambience_allowed()
		and stage.ambience_blocker().is_empty() and stage.street_life_running() and life.visible
		and life.walkers.size() > 0 and stage.wants_frames(),
		"iPhone · préférence inconnue : la rue s’anime dès le cadrage de départ (largeur %.1f)" % stage.visible_width())
	var clock: float = stage.ambience_clock
	for i in 3:
		await process_frame
	_expect(stage.ambience_clock > clock, "iPhone · l’horloge d’ambiance avance d’image en image")

	# Écran Réglages (bouton ⚙), section Affichage : l’indicateur en lecture seule.
	_press_settings(game)
	var status := game.settings.find_child("EtatAnimations", true, false) as Label
	_expect(status != null and status.is_visible_in_tree() and status.text == Ui.Motion.motion_status()
		and status.text.begins_with("Animations : actives") and status.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"iPhone · les Réglages affichent « %s »" % (status.text if status != null else "rien"))
	game.settings.close()
	await process_frame
	stage = game.city.stage

	# Le système demande clairement moins d’animations (1), puis le réglage du jeu : la rue au repos.
	for setting: String in ["système", "jeu"]:
		Ui.Motion.set_system_preference_reader(func() -> int: return 1 if setting == "système" else -1)
		Ui.Motion.set_reduce_motion_reader(func() -> bool: return setting == "jeu")
		stage.reset_camera()
		await _lot5_settle(stage)
		await _lot5_tick(stage)
		_expect(not Ui.Motion.has_movement() and not stage.ambience_allowed() and not stage.street_life_running()
			and not life.visible and not stage.wants_frames()
			and stage.ambience_blocker() == "animations réduites (%s)" % setting,
			"iPhone · réduites (%s) : la rue au repos, le moteur peut se reposer (%s)" % [setting, stage.ambience_blocker()])
		clock = stage.ambience_clock
		for i in 3:
			await process_frame
		_expect(stage.ambience_clock == clock, "iPhone · réduites (%s) : l’horloge d’ambiance s’arrête" % setting)
	Ui.Motion.set_reduce_motion_reader(Callable())
	Ui.Motion.set_system_preference_reader(func() -> int: return -1)
	await _lot5_tick(stage)
	_expect(stage.street_life_running() and life.visible, "iPhone · préférence de nouveau inconnue : la rue reprend")
	game.free()
	Ui.Motion.set_power_saving_reader(Callable())
	Ui.Motion.set_system_preference_reader(Callable())
	Ui.Motion.set_platform_reader(Callable())
	root.size = previous_size
	root.content_scale_size = previous_canvas


func _lot5_settle(stage) -> void:
	var started := Time.get_ticks_msec()
	while not stage.camera_idle() and Time.get_ticks_msec() - started < 2000:
		await process_frame
	await process_frame


## Captures de la recette (rien sans dossier).
func _lot5_shots(stage, folder: String) -> void:
	if folder.is_empty():
		return
	for shot: Array in [["atelier", "atelier-alambic", 9.5], ["estacade", "scierie-roue", 9.5], ["remparts", "forge-marteau", 9.5],
			["porte", "marche-auvent", 11.0]]:
		_lot5_look(stage, shot[0], shot[2])
		await _lot5_tick(stage)
		await _capture(folder, shot[1])


# --- Lot 6 · fluidité et qualification -------------------------------------------------------------------

const LOT6_FOLDERS := ["lot6-cite", "lot6-parcours", "lot6-mouvement-reduit", "lot6-banc"]
const CityBench = preload("res://scripts/city_bench.gd")
const Visibility = preload("res://scripts/city_visibility.gd")
const Kit = preload("res://scripts/city_kit.gd")
## Plafonds des appels de rendu estimés au niveau V, en 430 × 932 (cité de démonstration) : mesurés le
## 3 décembre 2026 puis majorés de 15 % (voir docs/ville-v2/lot-6). Le banc PC vérifie de même les appels
## réels (tools/city_bench.gd -- --plafond=…).
const LOT6_DRAW_CEILINGS := {"parvis": 634, "rue": 763, "moyenne": 528, "plan": 302}


## Recette du lot 6. folder non vide : captures 430 × 932 (bords d’écran, distances).
func _verify_lot6(folder: String) -> void:
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = Vector2i(430, 932)
	root.content_scale_size = Vector2i(430, 932)
	Ui.Motion.set_reduce_motion_reader(func() -> bool: return false)
	Ui.Motion.set_power_saving_reader(func() -> bool: return false)
	await _verify_lot6_detail(folder)
	await _verify_lot6_course(_test_folder.path_join("lot6-parcours"), false, folder)
	Ui.Motion.set_reduce_motion_reader(func() -> bool: return true)
	await _verify_lot6_course(_test_folder.path_join("lot6-mouvement-reduit"), true, folder)
	Ui.Motion.set_reduce_motion_reader(func() -> bool: return false)
	await _verify_lot6_bench()
	Ui.Motion.set_power_saving_reader(Callable())
	Ui.Motion.set_reduce_motion_reader(Callable())
	root.size = previous_size
	root.content_scale_size = previous_canvas


## Attend que la scène ait fini ses préparations, son passage d’âge et le rejet (images réelles).
func _lot6_settle(stage, limit_msec := 12000) -> void:
	var started := Time.get_ticks_msec()
	while (stage.pending_builds() > 0 or stage.age_transition_active() or not stage.camera_idle()
			or stage._visibility_pending or stage.visibility().map_pending()) and Time.get_ticks_msec() - started < limit_msec:
		await process_frame
	await process_frame


## Pièces cuites d’un site (instances de maillage, hors pièces mobiles).
func _lot6_models(stage, id: String) -> Array:
	var parcel := _parcel(stage, id, "Parcelle")
	if parcel == null:
		return []
	return parcel.find_children("*", "MeshInstance3D", true, false).filter(
		func(part: MeshInstance3D) -> bool: return not part.has_meta(&"keep"))


func _lot6_width(stage, width: float, center := Vector3(0, 0, 8)) -> void:
	stage.set_camera_view(center, stage.zoom_for_width(width))


## Distances de détail, variantes réduites, plan assemblé, rejet hors champ, ombres aux bords et plafond
## des appels de rendu, sur la cité V de démonstration.
func _verify_lot6_detail(folder: String) -> void:
	var city := CityDemo.create_world(int(Time.get_unix_time_from_system()))
	var game = await _load_city(_test_folder.path_join("lot6-cite"), city)
	var stage = game.city.stage
	stage.flush_builds()
	stage.complete_age_transition()
	await process_frame
	var vis = stage.visibility()
	_expect(stage.academy_level() == 5 and vis != null, "Lot 6 · cité V de démonstration")

	# Variantes réduites cuites au chargement : un secteur de décor perd ses petits accessoires.
	var reduced_parts: Array = stage._district.find_children("*", "MeshInstance3D", true, false).filter(
		func(part: MeshInstance3D) -> bool: return part.has_meta(Kit.REDUCED_MESH))
	var lighter := not reduced_parts.is_empty()
	for part: MeshInstance3D in reduced_parts:
		var full_mesh: Mesh = part.mesh
		var light: Mesh = part.get_meta(Kit.REDUCED_MESH)
		var full_count := 0
		var light_count := 0
		for s in full_mesh.get_surface_count():
			full_count += full_mesh.surface_get_array_index_len(s)
		for s in light.get_surface_count():
			light_count += light.surface_get_array_index_len(s)
		lighter = lighter and light_count < full_count
	_expect(lighter, "Lot 6 · %d secteurs de décor ont une variante réduite plus légère" % reduced_parts.size())
	_expect(Kit.is_mass(Vector3(1.2, 0.9, 0.6)) and not Kit.is_mass(Vector3(0.10, 0.08, 0.5))
		and not Kit.is_mass(Vector3(0.2, 0.2, 0.2)), "Lot 6 · un mur reste, une ferrure et un pot disparaissent au loin")

	# Trois distances : rue, moyenne, plan (avec hystérésis).
	var sample: MeshInstance3D = reduced_parts[0] if not reduced_parts.is_empty() else null
	var site_parts := _lot6_models(stage, "atelier")
	_lot6_width(stage, 10.0)
	_expect(stage.detail_tier() == "rue" and stage._sun.shadow_enabled and sample != null
		and sample.mesh != sample.get_meta(Kit.REDUCED_MESH) and sample.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"Lot 6 · rue : modèles complets et ombres du décor")
	_lot6_width(stage, 14.0)
	await _capture(folder, "distance-rue")
	_lot6_width(stage, 21.0)
	_expect(stage.detail_tier() == "moyenne" and stage._sun.shadow_enabled and sample != null
		and sample.mesh == sample.get_meta(Kit.REDUCED_MESH) and sample.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"Lot 6 · distance moyenne : variantes réduites, décor sans ombre")
	_expect(not site_parts.is_empty() and site_parts.all(func(part: MeshInstance3D) -> bool:
		return part.name.ends_with("Vitrage") or part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),
		"Lot 6 · distance moyenne : les bâtiments jouables gardent leur ombre")
	await _capture(folder, "distance-moyenne")
	_lot6_width(stage, 16.0)
	_expect(stage.detail_tier() == "moyenne", "Lot 6 · hystérésis : 16 unités restent à la distance moyenne")
	_lot6_width(stage, 15.0)
	_expect(stage.detail_tier() == "rue", "Lot 6 · sous 15,5 unités, retour à la rue")
	stage.show_plan()
	await _lot6_settle(stage)
	var casters: Array = _lot6_casters(stage)
	_expect(stage.detail_tier() == "plan" and vis.map_ready and vis.map_root.visible and not vis.shadows and casters.is_empty()
		and not stage._sun.shadow_enabled and vis.map_root.get_child_count() > 0,
		"Lot 6 · plan : %d lots assemblés, soleil sans ombre (%d pièces en projettent encore)" % [
			vis.map_root.get_child_count(), casters.size()])
	_expect(sample != null and not sample.visible, "Lot 6 · plan : les secteurs de décor cèdent la place aux lots")
	_expect(stage.find_children("Quartier_*", "", true, false).is_empty(),
		"Lot 6 · plan épuré : aucun raccourci de quartier par-dessus les lots")
	var plan_draws: int = stage.estimated_draw_calls()
	await _capture(folder, "plan-lots-assembles")
	_lot6_width(stage, 24.0)
	_expect(stage.detail_tier() == "plan", "Lot 6 · hystérésis : 24 unités restent au plan")
	_lot6_width(stage, 21.0)
	_expect(stage.detail_tier() == "moyenne" and not vis.map_root.visible and vis.shadows and site_parts.any(
		func(part: MeshInstance3D) -> bool: return part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),
		"Lot 6 · retour du plan à la distance moyenne : les bâtiments jouables retrouvent leur ombre")

	# Rejet hors champ : à hauteur de rue, la plus grande partie de la cité V n’est pas dessinée.
	stage.reset_camera()
	await process_frame
	_expect(stage.detail_tier() == "rue" and vis.culled_count * 2 > vis.visible_count,
		"Lot 6 · au parvis, %d pièces rejetées pour %d affichées" % [vis.culled_count, vis.visible_count])
	var parvis_draws: int = stage.estimated_draw_calls()
	# Vue fixe du banc : la plus large des vues de rue (ombres de tout le décor).
	_lot6_width(stage, 16.0)
	_expect(stage.detail_tier() == "rue", "Lot 6 · vue fixe du banc à hauteur de rue")
	var street_draws: int = stage.estimated_draw_calls()
	_lot6_width(stage, 22.0, Vector3(0, 0, 8))
	var medium_draws: int = stage.estimated_draw_calls()
	# La marge de rejet évite de refaire le calcul pour un petit glissement.
	var passes: int = vis.cull_passes
	stage.set_camera_view(Vector3(0.3, 0, 8.2), stage.camera.size)
	_expect(vis.cull_passes == passes, "Lot 6 · un glissement de 0,4 unité réutilise le rejet précédent")

	# Ombres aux bords d’écran : l’atelier, juste hors du cadre du côté du soleil, reste dessiné (son
	# ombre entre à l’écran) ; à la même distance du côté opposé, il est rejeté.
	_lot6_width(stage, 12.0, Layout.SITES["atelier"]["position"])
	var edges := _lot6_shadow_edges(stage, "atelier")
	_expect(edges[0], "Lot 6 · bord d’écran côté soleil : l’atelier hors cadre projette encore son ombre")
	_expect(edges[1], "Lot 6 · bord d’écran opposé : l’atelier hors cadre est rejeté")
	_lot6_width(stage, 12.0, Layout.SITES["atelier"]["position"] + Vector3(4.0, 0, 0))
	await _capture(folder, "ombres-bord-ecran")

	# Plafonds des appels de rendu au niveau V (estimés : le test tourne sans pilote graphique).
	var measured := {"parvis": parvis_draws, "rue": street_draws, "moyenne": medium_draws, "plan": plan_draws}
	print("Lot 6 · appels de rendu estimés au niveau V : %s" % measured)
	for view: String in measured:
		var ceiling: int = LOT6_DRAW_CEILINGS[view]
		_expect(measured[view] > 0 and measured[view] <= ceiling,
			"Lot 6 · appels de rendu au niveau V (%s) : %d pour un plafond de %d" % [view, measured[view], ceiling])

	# Une livraison invalide les lots du plan, refaits hors de l’image au prochain passage sur le plan.
	stage.show_plan()
	await _lot6_settle(stage)
	_expect(vis.map_ready, "Lot 6 · plan prêt avant la livraison")
	var ranks: Dictionary = stage.lot_levels.duplicate()
	ranks["clos"] = int(ranks.get("clos", 1)) + 1
	stage.lot_levels = ranks
	stage.synchronize()
	_expect(not vis.map_ready and stage.detail_tier() == "plan", "Lot 6 · la livraison invalide les lots du plan")
	var frames := 0
	var worst := 0
	while vis.map_pending() and frames < 600:
		var started := Time.get_ticks_usec()
		await process_frame
		worst = maxi(worst, Time.get_ticks_usec() - started)
		frames += 1
	_expect(vis.map_ready and frames > 1, "Lot 6 · lots du plan refaits sur %d images" % frames)
	game.free()


## Pièces indexées par la visibilité, affichées, qui projettent encore une ombre.
func _lot6_casters(stage) -> Array:
	var casters := []
	for record: Array in stage.visibility()._entries:
		var part = record[0]
		if is_instance_valid(part) and part.is_visible_in_tree() 				and part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			casters.append(part)
	return casters


## [côté soleil affiché, côté opposé rejeté] pour les pièces cuites d’un site placé juste hors du cadre.
func _lot6_shadow_edges(stage, id: String) -> Array:
	var vis = stage.visibility()
	var parts := _lot6_models(stage, id).filter(func(part: MeshInstance3D) -> bool:
		return part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	if parts.is_empty():
		return [false, false]
	var part: MeshInstance3D = parts[0]
	var axes: Basis = stage.camera.global_transform.basis
	var to_sun: Vector3 = stage._sun.global_transform.basis.z
	var sun_x := to_sun.dot(axes.x) * Visibility.SHADOW_MARGIN
	var side := signf(sun_x) if absf(sun_x) > 0.2 else 1.0
	var bounds: AABB = part.global_transform * part.get_aabb()
	var half: float = (bounds.size * 0.5).dot(axes.x.abs())
	var width: float = stage.visible_width()
	var results := []
	for toward_sun: bool in [true, false]:
		var sign := side if toward_sun else -side
		# Juste au-delà du cadre et de la marge de rejet ; côté soleil, encore dans la marge d’ombre.
		var gap := Visibility.CULL_SLACK + absf(sun_x) * 0.6
		var across := sign * (width * 0.5 + half + gap)
		var now: float = (bounds.get_center() - stage.camera.global_position).dot(axes.x)
		var shift := axes.x * (now - across)
		var center: Vector3 = stage.camera_offset() + Vector3(shift.x, 0, shift.z)
		stage.set_camera_view(center, stage.camera.size)
		var placed: float = (bounds.get_center() - stage.camera.global_position).dot(axes.x)
		var outside := absf(placed) > width * 0.5 + half
		results.append(outside and part.visible == toward_sun)
	return results


## Parcours complet : fondation, chaque seuil de niveau (passage d’âge joué image par image), les quinze
## sites, un lot de la dernière rangée au toucher, chantier puis livraison, retour à la capitale.
## reduced : « Réduire les animations » (fondu sans caméra, promeneurs et fumée au repos).
func _verify_lot6_course(save_folder: String, reduced: bool, folder: String) -> void:
	var label := "mouvement réduit" if reduced else "animations"
	var game = Game.instantiate()
	game.save_folder = save_folder
	root.add_child(game)
	game.set_process(false)
	await process_frame
	game.tutorial.skip()
	var stage = game.city.stage
	var vis = stage.visibility()
	stage.reset_camera()
	await _lot6_settle(stage)
	_expect(stage.academy_level() == 1 and stage.detail_tier() == "rue" and stage.site_state("academie") == "batie"
		and _lot6_models(stage, "academie").any(func(part: MeshInstance3D) -> bool: return part.visible),
		"Lot 6 · %s · fondation : l’Académie est dessinée au parvis" % label)
	for site: String in World.FIRST_BUILDINGS:
		_expect(stage.site_state(site) == "libre" and _shows(stage, site, "Parcelle") and _shows(stage, site, "Panneau"),
			"Lot 6 · %s · fondation : %s prête à bâtir" % [label, site])

	# Chaque seuil : l’anneau s’ouvre sous les yeux du joueur, sans gel ; la cité reste lisible.
	for level in range(2, 6):
		game.world.levels["academie"] = level
		for lot in game.CityDemo.BUILDING_PLAN:
			if game.world.lot_unlocked(lot) and game.world.lots[lot].is_empty() and int(World.LOT_REQUIREMENTS[lot]) < level:
				game.world.lots[lot] = game.CityDemo.BUILDING_PLAN[lot]
				game.world.lot_levels[lot] = 1
		stage.reset_camera()
		var frames := 0
		var worst := 0
		game.render(true)
		if is_instance_valid(game.heroes.arrival):
			_press(game.heroes.arrival, "Passer")
		var shifting: bool = stage.age_transition_active()
		var started := Time.get_ticks_msec()
		while (stage.age_transition_active() or stage.pending_builds() > 0) and Time.get_ticks_msec() - started < 15000:
			var before := Time.get_ticks_usec()
			await process_frame
			worst = maxi(worst, Time.get_ticks_usec() - before)
			frames += 1
		await _lot6_settle(stage)
		var readable := true
		for id: String in stage.accessible_sites():
			var state: String = stage.site_state(id)
			readable = readable and state in ["batie", "libre"] and _shows(stage, id, "Parcelle")
		_expect(shifting and not stage.age_transition_active() and stage.pending_builds() == 0 and not vis.suspended
			and stage.city_age() >= 1 and readable,
			"Lot 6 · %s · niveau %d : passage joué sur %d images, sites lisibles" % [label, level, frames])
		print("Lot 6 · %s · niveau %d : %d images, pire %.1f ms (headless)" % [label, level, frames, worst / 1000.0])
		_expect(_lot6_models(stage, "academie").any(func(part: MeshInstance3D) -> bool: return part.visible)
			and vis.culled_count > 0, "Lot 6 · %s · niveau %d : rejet hors champ réappliqué après le passage" % [label, level])
		_expect(_countryside_matches(stage, level),
			"Lot 6 · %s · niveau %d : la campagne gagnée par la ville s’est effacée, le reste demeure" % [label, level])
		if reduced:
			_expect(not stage.street_life_running() and not stage.life_layer().visible
				and stage.trades_layer().emissions("atelier") == 0,
				"Lot 6 · %s · niveau %d : promeneurs et fumée au repos" % [label, level])

	# Les quinze identifiants de sites : un modèle, un repère, un état et une fiche chacun.
	_expect(Layout.SITES.size() == 15, "Lot 6 · quinze identifiants de sites")
	for id: String in Layout.SITES:
		var state: String = stage.site_state(id)
		_expect(stage._settlement.has(id) and stage._markers.has(id) and state in ["batie", "libre", "chantier"],
			"Lot 6 · %s · site %s : état %s" % [label, id, state])
		_open_site(game, id)
		_expect(game.city.selected_site == id and game.shell.sheet.visible and not game.shell.sheet_title.text.is_empty(),
			"Lot 6 · %s · la fiche de %s s’ouvre (%s)" % [label, id, game.shell.sheet_title.text])
	game.dismiss_details()

	# Dernière rangée (Hauts-du-Val) : le toucher atteint la bonne fiche.
	for id: String in ["hauts", "tours"]:
		if game.shell.sheet.visible:
			game.dismiss_details()
		# Les deux lots du plateau, cadrés ensemble (environ 20 unités les séparent).
		var row: Vector3 = (Layout.SITES["hauts"]["position"] + Layout.SITES["tours"]["position"]) * 0.5
		stage.set_camera_view(row, stage.zoom_for_width(24.0))
		await _lot6_settle(stage)
		var tap: Vector3 = Layout.SITES[id]["position"] + Vector3.UP * float(Layout.SITES[id]["size"]) * 0.49
		_touch_at(_project_world_point(game, tap))
		_expect(game.city.selected_site == id and game.shell.sheet.visible,
			"Lot 6 · %s · un toucher sur %s (dernière rangée) ouvre sa fiche (choisi : %s)" % [label, id, game.city.selected_site])
	game.dismiss_details()

	# Chantier puis livraison sur un lot libre de la dernière rangée.
	var lot := "tours"
	var buildings: Array[String] = game.world.available_buildings(lot)
	_expect(game.world.lots[lot].is_empty() and not buildings.is_empty(), "Lot 6 · %s · le Plateau des Tours est libre" % label)
	if not buildings.is_empty():
		game.world.resources.merge({"bois": 5000.0, "herbes": 5000.0, "pierre": 5000.0, "ecus": 5000.0, "cristaux": 5000.0}, true)
		game.submit_order(["build", lot, buildings[0]])
		await _lot6_settle(stage)
		_expect(stage.site_state(lot) == "chantier" and _shows(stage, lot, "Echafaudage"),
			"Lot 6 · %s · chantier : l’échafaudage se dresse aux Tours" % label)
		game._advance_world(game.world.jobs["construction"]["end"])
		game.render(true)
		game.dismiss_details()
		stage.focus_site(lot)
		await _lot6_settle(stage)
		_expect(stage.site_state(lot) == "batie" and not _shows(stage, lot, "Echafaudage")
			and _lot6_models(stage, lot).any(func(part: MeshInstance3D) -> bool: return part.visible),
			"Lot 6 · %s · livraison : le bâtiment remplace le chantier et reste dessiné" % label)
		if reduced:
			await _capture(folder, "mouvement-reduit-livraison")

	# Retour à la capitale : un autre écran, puis la cité retrouve son cadrage et son rejet.
	stage.settle_camera()
	var saved: Vector3 = stage.camera.position
	_press(game, "Territoires")
	_press(game, "Cité")
	await _lot6_settle(stage)
	_expect(game.city.stage == stage and stage.is_visible_in_tree() and stage.camera.position.is_equal_approx(saved)
		and vis.visible_count > 0, "Lot 6 · %s · retour à la capitale : même scène, cadrage et cité intacts (même scène %s, caméra %s → %s, %d affichées)"
		% [label, game.city.stage == stage, saved, stage.camera.position, vis.visible_count])
	if reduced:
		_expect(not stage.wants_frames(), "Lot 6 · %s · la cité immobile laisse le moteur se reposer (préparations %d, passage %s, zone %s, caméra %s, rejet %s, plan %s)"
			% [label, stage.pending_builds(), stage.age_transition_active(), stage._area_pending, stage.camera_idle(),
			stage._visibility_pending, vis.map_pending()])
	game.free()


func _press_settings(game: Control) -> void:
	var gear: Button = game.shell.settings_button
	_expect(gear != null and gear.is_visible_in_tree() and not gear.disabled, "Bouton ⚙ disponible")
	if gear != null:
		gear.pressed.emit()
	_expect(game.settings.visible, "Le bouton ⚙ ouvre les Réglages")


## Le banc intégré : lancé par cinq touchers sur la version (écran Réglages, section À propos), il
## mesure ses cinq scénarios et écrit son relevé dans user://perf/.
func _verify_lot6_bench() -> void:
	var game = Game.instantiate()
	game.save_folder = _test_folder.path_join("lot6-banc")
	root.add_child(game)
	game.set_process(false)
	await process_frame
	game.tutorial.skip()
	_press(game, "Chronique")
	_expect(game.shell.options.find_child("VersionJeu", true, false) == null, "Lot 6 · la Chronique ne porte plus la version")
	_press_settings(game)
	var version := game.settings.find_child("VersionJeu", true, false) as Label
	_expect(version != null and version.is_visible_in_tree() and version.mouse_filter != Control.MOUSE_FILTER_IGNORE,
		"Lot 6 · la version des Réglages écoute les touchers")
	if version == null:
		game.free()
		return
	for i in 4:
		_lot6_tap(version)
	_expect(not CityBench.running, "Lot 6 · quatre touchers ne lancent rien")
	_lot6_tap(version)
	var bench: CanvasLayer = null
	for child in root.get_children():
		if child.get_script() == CityBench:
			bench = child
	_expect(bench != null and CityBench.running, "Lot 6 · le cinquième toucher lance le banc de mesure")
	if bench != null:
		bench.time_scale = 0.08
		var report: Dictionary = await bench.finished
		await process_frame
		var scenarios: Array = report.get("scenarios", [])
		var complete := scenarios.size() == 5
		for result: Dictionary in scenarios:
			complete = complete and int(result["frames"]) > 0 and float(result["p95_ms"]) > 0.0 \
				and float(result["worst_ms"]) >= float(result["p95_ms"]) and float(result["estimated_draw_calls"]) > 0.0
		var path: String = report.get("path", "")
		_expect(complete and path.begins_with("user://perf/") and FileAccess.file_exists(path)
			and FileAccess.file_exists(path.get_basename() + ".txt") and float(report.get("first_display_ms", 0.0)) > 0.0,
			"Lot 6 · le banc écrit moyenne, P95, pire image et appels de rendu de ses cinq scénarios · %s" % path)
		_expect(bench.find_child("FermerBanc", true, false) != null, "Lot 6 · le relevé s’affiche avec un bouton de fermeture")
		var animations := String(report.get("animations", ""))
		_expect(animations == Ui.Motion.motion_status() and report.get("motion_state", "") == Ui.Motion.motion_state()
			and report.has("ambience") and CityBench.as_text(report).contains(animations),
			"iPhone · le relevé du banc indique l’état des animations · %s" % animations)
		bench.free()
		await process_frame
		_expect(not CityBench.running, "Lot 6 · le banc fermé rend la main à la partie")
		for file: String in [path, path.get_basename() + ".txt"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	game.free()


func _lot6_tap(label: Label) -> void:
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = label.size * 0.5
	label.gui_input.emit(touch)


# --- Ville sans brouillard : une campagne neutre autour de la cité ------------------------------------


## Campagne accordée au rang : les groupes atteints par la ville sont cachés (et redressés), les autres
## restent affichés ; les prés du sol s’arrêtent à l’emprise du rang.
func _countryside_matches(stage: Control, rank: int) -> bool:
	var fine: bool = stage.countryside_rank() == rank and stage.countryside().get_child_count() > 0
	for group: Node3D in stage.countryside().get_children():
		var beyond := int(group.get_meta(&"rank")) > rank
		fine = fine and group.visible == beyond and group.scale.is_equal_approx(Vector3.ONE)
	var edge: Variant = stage._ground_material.get_shader_parameter("city_edge")
	return fine and edge is PackedFloat32Array and edge == Countryside.edge(rank)


## Borne discrète : un piquet et un petit panneau de bois (moins de 0,6 de haut), sans laiton, sans
## vitrage lumineux ni lampe.
func _discreet_borne(stage: Control, id: String) -> bool:
	var borne := (stage._settlement[id] as Node3D).get_node_or_null("Borne") as Node3D
	if borne == null:
		return false
	var top := 0.0
	var fine := borne.find_children("*", "Light3D", true, false).is_empty()
	for part: MeshInstance3D in borne.find_children("*", "MeshInstance3D", true, false):
		top = maxf(top, (part.transform * part.mesh.get_aabb()).end.y)
		for s in part.mesh.get_surface_count():
			var material := part.mesh.surface_get_material(s)
			fine = fine and material != CityKit.MATERIALS[CityKit.LAITON] and material != CityKit.MATERIALS[CityKit.VITRAGE]
	return fine and top > 0.3 and top < 0.6


## Grille des emprises (boîtes par cases de 4 unités) pour les contrôles de recouvrement.
func _solid_grid(solids: Array) -> Dictionary:
	var grid := {}
	for polygon: PackedVector2Array in solids:
		var box := Layout.polygon_bounds(polygon).grow(0.4)
		for cx in range(floori(box.position.x / 4.0), floori(box.end.x / 4.0) + 1):
			for cz in range(floori(box.position.y / 4.0), floori(box.end.y / 4.0) + 1):
				var key := Vector2i(cx, cz)
				if not grid.has(key):
					grid[key] = []
				grid[key].append(polygon)
	return grid


## Un point de campagne (et son voisinage de 0,35) touche-t-il le bâti, le mur ou une tour de l’enceinte ?
func _touches_city(p: Vector2, grid: Dictionary, walls: Array, towers: Array) -> bool:
	for probe: Vector2 in [p, p + Vector2(0.35, 0), p - Vector2(0.35, 0), p + Vector2(0, 0.35), p - Vector2(0, 0.35)]:
		for polygon: PackedVector2Array in grid.get(Vector2i(floori(probe.x / 4.0), floori(probe.y / 4.0)), []):
			if Geometry2D.is_point_in_polygon(probe, polygon):
				return true
	for piece: Array in walls:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, piece[0], piece[1])) < 0.9:
			return true
	for tower: Vector2 in towers:
		if p.distance_to(tower) < 1.2:
			return true
	return false


## Recette « Ville sans brouillard » : plus de voile ; une campagne neutre (prés, haies, bosquets, chemins)
## que la ville gagne niveau après niveau sans jamais la chevaucher ; la caméra glisse un peu sur la
## campagne et ne montre jamais de bord vide, vue Plan comprise.
func _verify_countryside(save_folder: String) -> void:
	var previous_size := root.size
	var previous_canvas := root.content_scale_size
	root.size = Vector2i(430, 932)
	root.content_scale_size = Vector2i(430, 932)
	var game := Game.instantiate()
	game.save_folder = save_folder
	root.add_child(game)
	game.set_process(false)
	await process_frame
	game.tutorial.skip()
	var stage = game.city.stage
	var fields := stage.find_child("ChampsCapitale", true, false) as Node3D
	var furrows := fields.get_node_or_null("Sillons") as MeshInstance3D if fields != null else null
	_expect(furrows != null and furrows.mesh != null, "Les sillons de la capitale sont visibles dès le hameau")
	var opening_fields: Mesh = furrows.mesh if furrows != null else null
	var veils: Array = stage.get_children().filter(func(node: Node) -> bool:
		return node is CanvasItem and (node as CanvasItem).material != null)
	_expect(stage.find_child("Voile", false, false) == null and veils.is_empty()
		and not ResourceLoader.exists("res://scripts/valley_fog.gdshader"), "Sans brouillard · aucun voile ne couvre la cité")

	# Haies, bosquets et chemins, rangés par rang de cité ; la campagne lointaine (COUNTRY) reste toujours.
	var ranks := {}
	var lanes := 0
	var plants := 0
	for group: Node3D in stage.countryside().get_children():
		ranks[int(group.get_meta(&"rank"))] = true
		lanes += group.find_children("Chemin", "MeshInstance3D", false, false).size()
		for batch: MultiMeshInstance3D in group.find_children("*", "MultiMeshInstance3D", false, false):
			plants += batch.multimesh.instance_count
	var hedges: int = Countryside.plantings().get(Countryside.COUNTRY, []).size()
	_expect(ranks.has(2) and ranks.has(3) and ranks.has(4) and ranks.has(5) and ranks.has(Countryside.COUNTRY)
		and lanes >= 6 and plants > 500 and hedges > 300,
		"Sans brouillard · campagne posée : %d pièces de haies et bosquets par rang, %d de campagne lointaine, %d tronçons de chemins" % [
			plants, hedges, lanes])
	_expect(_countryside_matches(stage, 1) and stage.open_streets.all(func(name: String) -> bool:
		return Layout.street_rank(name) <= 1), "Sans brouillard · niveau I : campagne autour du hameau, aucune rue future")
	var first_borne := ""
	for id: String in Layout.SITES:
		if _shows(stage, id, "Borne"):
			first_borne = id
			_expect(_discreet_borne(stage, id) and (stage._markers[id] as Button).icon == null,
				"Sans brouillard · borne discrète et sans cadenas · " + id)
	_expect(not first_borne.is_empty(), "Sans brouillard · les bornes du prochain niveau restent")

	# À chaque niveau, ni haie, ni bosquet, ni chemin encore affiché ne touche le bâti, le mur ou les tours.
	var quarters := CityQuarters.new(CityKit.new())
	var plantings := Countryside.plantings()
	for level in range(1, 6):
		var doors: Array[String] = []
		for id: String in Layout.SITES:
			if int(Layout.SITES[id]["rank"]) <= level:
				doors.append(id)
		var roads := Layout.open_streets(level, doors)
		quarters.select(level, roads)
		var grid := _solid_grid(quarters.enclosure_solids(roads))
		var walls: Array = quarters.enclosure.get("pieces", [])
		var towers: Array = quarters.enclosure.get("towers", [])
		var hits: Array[Vector2] = []
		for rank: int in plantings:
			if rank <= level:
				continue
			for entry: Array in plantings[rank]:
				var at: Vector3 = (entry[1] as Transform3D).origin
				if _touches_city(Vector2(at.x, at.z), grid, walls, towers):
					hits.append(Vector2(at.x, at.z))
		for path: Dictionary in Countryside.lanes():
			for p: Vector2 in path["line"]:
				if Countryside.rank_at(p) > level and Layout.river_distance(p) >= 2.3 and Countryside.EXTENT.has_point(p) \
						and _touches_city(p, grid, walls, towers):
					hits.append(p)
		_expect(hits.is_empty(), "Sans brouillard · niveau %d : la campagne ne chevauche jamais la ville (%d contacts %s)" % [
			level, hits.size(), hits.slice(0, 4)])

	# Limites de caméra : un peu de campagne au-delà de la ville, jamais de bord vide.
	for level in range(1, 6):
		game.world.levels["academie"] = level
		for lot in game.CityDemo.BUILDING_PLAN:
			if game.world.lot_unlocked(lot) and game.world.lots[lot].is_empty():
				game.world.lots[lot] = game.CityDemo.BUILDING_PLAN[lot]
				game.world.lot_levels[lot] = 1
		game.render(true)
		stage.complete_age_transition()
		var open: Rect2 = Layout.open_bounds(level, stage.accessible_sites())
		_expect(stage._open_limits().encloses(open.grow(stage.COUNTRYSIDE_MARGIN - 0.01)),
			"Sans brouillard · niveau %d : la caméra glisse jusqu’à %.0f unités au-delà de la ville" % [level, stage.COUNTRYSIDE_MARGIN])
		var covered := true
		var worst := Vector2.ZERO
		for zoom: float in [stage.DEFAULT_ZOOM, stage.max_zoom() * 0.6, stage.max_zoom()]:
			for corner: Vector3 in [Vector3(-500, 0, -500), Vector3(500, 0, -500), Vector3(-500, 0, 500), Vector3(500, 0, 500)]:
				stage.set_camera_view(corner, zoom)
				var frame: Vector2 = stage.size
				for screen: Vector2 in [Vector2.ZERO, Vector2(frame.x, 0), Vector2(0, frame.y), frame]:
					var ground: Vector3 = stage._ground_point(screen)
					# Le retour élastique laisse dépasser les limites de moins de 2 unités.
					if not Countryside.EXTENT.grow(-2.5).has_point(Vector2(ground.x, ground.z)):
						covered = false
						worst = Vector2(ground.x, ground.z)
		_expect(covered, "Sans brouillard · niveau %d : aux limites de la caméra, le décor couvre tout l’écran (hors décor : %s)" % [
			level, worst])
		stage.show_plan()
		stage.settle_camera()
		_expect(stage.is_plan_view() and _countryside_matches(stage, level),
			"Sans brouillard · niveau %d : la vue Plan montre la ville sur sa campagne" % level)
	_expect(furrows != null and furrows.is_visible_in_tree() and furrows.mesh != opening_fields,
		"En vue Plan, les champs de la cité restent visibles au-delà de la nouvelle enceinte")
	game.free()
	root.size = previous_size
	root.content_scale_size = previous_canvas
