extends "res://tests/support/muted_scene_tree.gd"

const CityFixture = preload("res://tests/support/city_fixture.gd")

const World = preload("res://scripts/world.gd")
const Layout = preload("res://scripts/city_layout.gd")
const CityStage = preload("res://scripts/city_stage.gd")
const Quarters = preload("res://scripts/city_quarters.gd")
const Kit = preload("res://scripts/city_kit.gd")
const Trades = preload("res://scripts/city_trades.gd")
const Signs = preload("res://scripts/city_signs.gd")
const Palette = preload("res://scripts/city_palette.gd")
const Architecture = preload("res://scripts/city_architecture.gd")
const Ages = preload("res://scripts/city_ages.gd")
const Streets = preload("res://scripts/city_streets.gd")
const Store = preload("res://scripts/world_store.gd")
const Game = preload("res://main.tscn")
const START := 1_800_000_000

class ControlledGame extends "res://scripts/game.gd":
	var wall: int
	var ticks := 0

	func _wall_timestamp() -> int:
		return wall

	func _monotonic_msec() -> int:
		return ticks

var failures := 0


func _initialize() -> void:
	var world = World.new(START)
	_expect(World.BUILDINGS.size() + World.LOT_BUILDINGS.size() == 15, "La cité possède quinze types de bâtiment")
	if not world.has_method("lot_unlocked"):
		_expect(false, "Le monde expose l’état des terrains")
		quit(failures)
		return

	_check_expansion(world)
	_check_city_plan()
	_check_districts()
	_check_trade_models()
	_check_level_readability()
	_check_house_variety()
	_check_city_ages()
	_check_construction()
	_check_full_city()
	_check_legacy_save()
	_check_economy()
	_check_solo_clock.call_deferred()


func _check_solo_clock() -> void:
	var folder := "user://city-clock-%s" % Time.get_ticks_usec()
	var future := int(Time.get_unix_time_from_system())
	var real_time := future - 8 * 86400
	var seeded := CityFixture.established(real_time)
	_expect(Store.new(folder).save(seeded), "I01 · une cité est sauvegardée avant le saut d’horloge")
	var game := _open_solo(folder, future)
	var resumed_at: int = game.world.now
	_expect(resumed_at <= real_time + 86400, "I01 · une avance de huit jours borne le rattrapage")
	_expect(game.world.build_on("clos", "jardin"), "I01 · un chantier peut être payé après le saut")
	var due: int = game.world.jobs["construction"]["end"]
	game.wall = real_time
	game.ticks = 15_000
	game._catch_up()
	_expect(game.world.now == resumed_at + 15 and int(game.world.jobs["construction"]["end"]) == due,
		"I01 · la correction en session conserve la progression et l’échéance")
	game._save()
	var stock: float = game.world.resources["bois"]
	var saved_at: int = game.world.now
	game.free()

	game = _open_solo(folder, real_time)
	_expect(game.world.now == saved_at and is_equal_approx(game.world.resources["bois"], stock),
		"I01 · la relance après correction ne rejoue aucune seconde")
	var remaining := maxi(2, due - saved_at)
	game.ticks = (remaining - 1) * 1000
	game._catch_up()
	_expect(game.world.jobs.has("construction") and game.world.resources["bois"] > stock,
		"I01 · la production reprend et le chantier attend son échéance")
	game._save()
	game.free()
	game = _open_solo(folder, real_time + remaining)
	_expect(game.world.now == due and game.world.lots["clos"] == "jardin" and not game.world.jobs.has("construction"),
		"I01 · une relance normale termine le chantier déjà payé à son échéance")
	game.free()
	_remove_save(folder)
	_check_autosave_retry(real_time)
	if failures == 0:
		print("OK — expansion, construction, progression hors ligne et anciens terrains")
	quit(failures)


func _check_autosave_retry(wall: int) -> void:
	var folder := "user://city-retry-%s" % Time.get_ticks_usec()
	var lock := folder.path_join(".write-lock")
	DirAccess.make_dir_recursive_absolute(lock)
	var owner := lock.path_join("%s-test" % OS.get_process_id())
	var marker := FileAccess.open(owner, FileAccess.WRITE)
	marker.close()
	var game := _open_solo(folder, wall)
	_expect(not game._save_ok, "I09 · l’écriture initiale attend le verrou actif")
	_expect(game.world.start_upgrade("futaie"), "I09 · le premier chantier est payé pendant l’attente")
	game._save()
	DirAccess.remove_absolute(owner)
	DirAccess.remove_absolute(lock)
	game.ticks = 500
	game._process(0.5)
	var store := Store.new(folder)
	_expect(game._save_ok and store.load_world(wall).jobs.has("construction"),
		"I09 · le premier cycle après libération sauvegarde le chantier")
	game.world.resources["ecus"] = 50.0
	game.wall += 8 * 86400
	game.ticks = 15_499
	game._process(0.5)
	_expect(store.load_world(wall).resources["ecus"] == World.STARTING_ECUS, "I09 · le délai démarre à la dernière écriture réussie")
	game.ticks = 15_500
	game._process(0.5)
	_expect(store.load_world(wall).resources["ecus"] == 50.0, "I09 · l’écriture automatique suit l’horloge monotone")
	game.free()
	_remove_save(folder)


func _open_solo(folder: String, wall: int) -> ControlledGame:
	var game := Game.instantiate()
	game.set_script(ControlledGame)
	var controlled := game as ControlledGame
	controlled.save_folder = folder
	controlled.wall = wall
	root.add_child(controlled)
	return controlled


func _remove_save(folder: String) -> void:
	for slot in ["a.json", "b.json"]:
		DirAccess.remove_absolute(folder.path_join(slot))
	DirAccess.remove_absolute(folder)


func _check_expansion(world) -> void:
	_expect(world.lot_unlocked("clos") and not world.lot_unlocked("belvedere"), "Seul le Clos est accessible à la fondation")
	_expect(not world.lot_unlocked("absent") and not world.build_on("belvedere", "jardin"), "Une parcelle voilée ou inconnue reste inutilisable")
	_expect(world.available_buildings("clos").has("jardin") and not world.available_buildings("clos").has("carriere"), "Une parcelle révèle les constructions du rang actuel")
	var groups := [["belvedere", "porte", "rives"], ["halles", "remparts", "estacade"], ["bosquet", "coteau"], ["hauts", "tours"]]
	for group in groups:
		for lot in group:
			_expect(not world.lot_unlocked(lot), "La parcelle %s attend le prochain niveau" % lot)
		for resource in world.resources:
			world.resources[resource] = 10000.0
		var due: int = world.now + world.upgrade_duration("academie")
		_expect(world.start_upgrade("academie"), "L’amélioration de l’académie démarre")
		world.advance_to(due - 1)
		_expect(not world.lot_unlocked(group[0]), "Le voile reste en place avant l’échéance")
		var report: Dictionary = world.advance_to(due)
		_expect(report["finished"].size() == 1, "Le bilan rapporte un événement par amélioration")
		var detail: String = report["finished"][0]["detail"]
		for lot in group:
			_expect(world.lot_unlocked(lot) and detail.contains(World.LOTS[lot]), "La fin du chantier révèle et annonce %s" % lot)


## Plan v2 : chaque porte ouverte est reliée au perron par la chaussée ou le parvis, à chaque niveau,
## y compris la desserte ponctuelle d’un lot occupé au-delà du niveau courant.
## Lot 1 bis : rues courbes, carrefours en biais, places irrégulières ; aucune chaussée sur la rivière.
func _check_city_plan() -> void:
	var expected_keys: Array = World.BUILDINGS.keys() + World.LOTS.keys()
	expected_keys.sort()
	var plan_keys: Array = Layout.SITES.keys()
	plan_keys.sort()
	_expect(plan_keys == expected_keys and plan_keys.size() == 15, "Le plan garde les quinze clés de sites des sauvegardes")
	for id: String in Layout.SITES:
		var site: Dictionary = Layout.SITES[id]
		_expect(site.has("position") and site.has("facade") and site.has("footprint") and site.has("route"),
			"Le site %s a un centre, un axe de façade, une emprise et une route" % id)
		var expected_rank: int = World.LOT_REQUIREMENTS.get(id, 1)
		_expect(int(site["rank"]) == expected_rank, "Le site %s s’ouvre au niveau de son terrain" % id)
		var area := Layout.site_outline(id)
		var door := Layout.threshold(id)
		var segment := Layout.access_segment(id)
		_expect(segment.size() == 2 and segment[0].is_equal_approx(door) and segment[0].distance_to(segment[1]) < 2.5,
			"Le site %s a un segment de desserte court depuis son seuil" % id)
		if id != "academie":
			_expect(not Geometry2D.is_point_in_polygon(Vector2(door.x, door.z), area), "Le seuil de %s est devant la façade" % id)
			_expect(absf(Layout.distance_to_street(Vector2(door.x, door.z), Layout.access_street(id))) <= Layout.THRESHOLD_TOLERANCE,
				"Le seuil de %s touche le bord de sa rue" % id)
		_expect(not Layout.polygon_hits_streets(Layout.site_outline(id, -0.08), Layout.STREETS.keys()),
			"L’emprise de %s ne mord sur aucune chaussée" % id)
		_expect(Layout.polygon_river_distance(area) >= Layout.RIVER_CLEARANCE, "L’emprise de %s reste hors de la rivière" % id)
		# Chaque parcelle reste dans son quartier : une clairière de son rang la découvre.
		var center := Vector2(site["position"].x, site["position"].z)
		var in_quarter := false
		for zone: Array in Layout.UNLOCK_ZONES:
			in_quarter = in_quarter or (int(zone[0]) == int(site["rank"]) and (zone[1] as Rect2).has_point(center))
		_expect(in_quarter or id == "academie", "La parcelle %s reste dans son quartier" % id)
		for other: String in Layout.SITES:
			if other < id:
				_expect(not Quarters.overlaps(area, Layout.site_outline(other)), "Les emprises %s et %s sont distinctes" % [id, other])
	for name: String in Layout.STREETS:
		if name != "pont":
			_expect(Layout.polygon_river_distance(Layout.surface(name)) >= Layout.RIVER_CLEARANCE,
				"La rue %s longe la rivière sans y entrer" % name)
		_expect(Layout.FLAT_LAND.encloses(Layout.street_bounds(name)), "La rue %s reste sur le replat du bourg" % name)
	var lots_per_level := [5, 8, 11, 13, 15]
	for level in range(1, 6):
		var open: Array[String] = []
		for id: String in Layout.SITES:
			if int(Layout.SITES[id]["rank"]) <= level:
				open.append(id)
		_expect(open.size() == lots_per_level[level - 1], "Le niveau %s ouvre %s adresses" % [level, lots_per_level[level - 1]])
		var names := Layout.open_streets(level, open)
		var reached := Layout.reachable_streets(names)
		_expect(reached.size() == names.size(), "Niveau %s · toute rue ouverte part du parvis" % level)
		for id in open:
			_expect(Layout.threshold_served(id, reached), "Niveau %s · la porte de %s rejoint le perron par la chaussée" % [level, id])
		for name in names:
			_expect(Layout.street_rank(name) <= level, "Niveau %s · aucune rue future n’est ouverte (%s)" % [level, name])
		# Une ancienne partie peut posséder un lot au-delà du niveau : sa desserte ponctuelle est tirée.
		for id: String in Layout.SITES:
			if int(Layout.SITES[id]["rank"]) <= level:
				continue
			var legacy: Array = open.duplicate()
			legacy.append(id)
			var spurs := Layout.spur_streets(level, legacy)
			var with_spur := Layout.reachable_streets(Layout.open_streets(level, legacy))
			var already_served := Layout.threshold_served(id, Layout.open_streets(level, open))
			_expect((already_served or not spurs.is_empty())
				and Layout.threshold_served(id, with_spur) and with_spur.size() == Layout.open_streets(level, legacy).size(),
				"Niveau %s · une desserte relie l’ancien lot %s au réseau" % [level, id])
			var bounds := Layout.open_bounds(level, legacy)
			_expect(bounds.encloses(Layout.footprint(id)), "Niveau %s · la caméra peut rejoindre l’ancien lot %s" % [level, id])
	_check_organic_plan()
	_check_decor()


## Demande de Kévin : une ville organique, souple mais lisible. Rues courbes de largeurs variées,
## carrefours en biais, impasses, petites places meublées ; l’axe Académie → grande rue → pont reste droit.
func _check_organic_plan() -> void:
	var curved := 0
	var widths := {}
	var dead_ends := 0
	var places := 0
	for name: String in Layout.STREETS:
		if Layout.is_square(name):
			var outline := Layout.centerline(name)
			_expect(outline.size() > 8, "La place %s a un contour adouci" % name)
			if name.begins_with("placette"):
				places += 1
				var place: Dictionary = Layout.STREETS[name]
				_expect(place.has("well") or place.has("tree") or place.has("bench"), "La placette %s a son mobilier" % name)
				for key: String in ["well", "tree", "lantern"]:
					if place.has(key):
						_expect(Geometry2D.is_point_in_polygon(place[key], outline), "Le mobilier %s de %s est sur la place" % [key, name])
			continue
		widths[snappedf(Layout.street_width(name), 0.01)] = true
		var line := Layout.centerline(name)
		var bend := 0.0
		for point in line:
			bend = maxf(bend, point.distance_to(Geometry2D.get_closest_point_to_segment(point, line[0], line[line.size() - 1])))
		if bend > 0.3:
			curved += 1
		for end: Vector2 in [line[0], line[line.size() - 1]]:
			var joined := false
			for other: String in Layout.STREETS:
				joined = joined or (other != name and Layout.distance_to_street(end, other) < -0.1)
			if not joined:
				dead_ends += 1
	_expect(curved >= 20, "Les rues du bourg sont courbes (%d tracés)" % curved)
	_expect(widths.size() >= 4, "Grande rue, rues, chemins et ruelles ont des largeurs différentes (%d)" % widths.size())
	_expect(dead_ends >= 4, "Le bourg a ses impasses (%d bouts de rue)" % dead_ends)
	_expect(places >= 2 and places <= 4, "Deux à quatre petites places aux carrefours (%d)" % places)
	# Carrefours en biais : l’angle entre une rue et celle qu’elle rejoint s’écarte souvent de l’équerre.
	var skewed := 0
	for name: String in Layout.STREETS:
		if Layout.is_square(name) or not Layout.STREETS[name].get("after", "").is_empty():
			continue
		var line := Layout.centerline(name)
		var last := line.size() - 1
		for end: Array in [[line[0], line[1] - line[0]], [line[last], line[last] - line[last - 1]]]:
			var tip: Vector2 = end[0]
			for other: String in Layout.STREETS:
				if other == name or Layout.is_square(other) or Layout.distance_to_street(tip, other) > -0.1:
					continue
				var axis := Layout.centerline(other)
				var best := INF
				var along := Vector2.RIGHT
				for i in range(1, axis.size()):
					var d := tip.distance_to(Geometry2D.get_closest_point_to_segment(tip, axis[i - 1], axis[i]))
					if d < best:
						best = d
						along = axis[i] - axis[i - 1]
				if absf(rad_to_deg(absf((end[1] as Vector2).angle_to(along))) - 90.0) > 15.0:
					skewed += 1
	_expect(skewed >= 4, "Plusieurs carrefours sont en biais (%d)" % skewed)
	# L’axe de l’Académie reste lisible : la grande rue et le pont tiennent dans un couloir étroit.
	for name: String in ["grande_rue", "grande_rue_sud", "pont"]:
		for point in Layout.centerline(name):
			_expect(absf(point.x) < 0.9, "L’axe Académie → grande rue → pont reste clair (%s)" % name)


## Décor des quartiers au rang V : logis et échoppes en nombre, repères à leur place ; aucune maison ni
## arrière d’îlot ne chevauche une chaussée, une parcelle jouable, un repère, la rivière ou une voisine.
func _check_decor() -> void:
	var stage: Control = CityStage.new()
	var quarters = Quarters.new(stage)
	var root := Node3D.new()
	quarters.populate(root, 5, [])
	var homes := 0
	var shops := 0
	var streets: Array = Layout.STREETS.keys()
	var reserved: Array[PackedVector2Array] = Quarters.reserved_areas()
	var aligned := 0
	var overlaps := 0
	for house: Dictionary in quarters.houses:
		if house["trade"]:
			shops += 1
		else:
			homes += 1
		# Emprise de la maison et de sa cour arrière (appentis, couches, étendoir), tournée comme la façade.
		var plot: PackedVector2Array = Quarters.house_outlines(house)[0]
		var clear := not Layout.polygon_hits_streets(plot, streets) and Layout.polygon_river_distance(plot) >= Layout.RIVER_CLEARANCE
		for id: String in Layout.SITES:
			clear = clear and not Quarters.overlaps(plot, Layout.site_outline(id))
		for area in reserved:
			clear = clear and not Quarters.overlaps(plot, area)
		_expect(clear, "La maison de décor en %s laisse libres chaussée, parcelles, repères et rivière" % house["position"])
		# La maison regarde sa rue : façade tournée vers la chaussée, à quelques degrés près.
		var facade := Vector2(sin(deg_to_rad(house["yaw"])), cos(deg_to_rad(house["yaw"])))
		var front: Vector2 = house["position"] + facade * house["size"].y * 0.5
		var axis := Layout.closest_on_line(front, Layout.centerline(house["street"]))
		if Layout.is_square(house["street"]):
			aligned += 1
		elif facade.dot((axis - front).normalized()) > cos(deg_to_rad(12.0)) and Layout.distance_to_street(front, house["street"]) < 1.2:
			aligned += 1
	for yard: Dictionary in quarters.yards:
		var area: PackedVector2Array = yard["outline"]
		var clear := not Layout.polygon_hits_streets(area, streets) and Layout.polygon_river_distance(area) >= Layout.RIVER_CLEARANCE
		for id: String in Layout.SITES:
			clear = clear and not Quarters.overlaps(area, Layout.site_outline(id))
		for house: Dictionary in quarters.houses:
			clear = clear and not Quarters.overlaps(area, Quarters.house_outlines(house)[1])
		_expect(clear, "L’arrière d’îlot (%s) en %s laisse libres chaussée, parcelles, maisons et rivière" % [yard["kind"], yard["position"]])
	_expect(homes >= 80 and shops >= 15, "Les quartiers mûrs comptent des logis (%s) et des échoppes (%s) de décor" % [homes, shops])
	_expect(aligned >= quarters.houses.size() * 0.95, "Les maisons suivent leur rue (%d sur %d)" % [aligned, quarters.houses.size()])
	var kinds := {}
	for yard: Dictionary in quarters.yards:
		kinds[yard["kind"]] = true
	_expect(quarters.yards.size() >= 30 and kinds.size() == 4,
		"Vergers, potagers, appentis et haies comblent les arrières d’îlots (%d, %d sortes)" % [quarters.yards.size(), kinds.size()])
	var marks: Dictionary = quarters.landmarks
	var mill: Vector2 = marks.get("mill", [Vector2.ZERO])[0]
	_expect(marks.get("fields", []).size() == 8 and mill.x < -10.0 and mill.y < -15.0, "Le moulin et huit champs bordent la rive nord-ouest")
	for field: Rect2 in marks.get("fields", []):
		_expect(field.get_center().x < 2.0 and field.get_center().y < -15.0, "Chaque champ est au nord-ouest")
	_expect(marks.get("kilns", []).size() == 2 and marks.get("crane", []).size() == 1
		and (marks["crane"][0] as Vector2).y > 12.0 and (marks["crane"][0] as Vector2).x < -15.0, "Les fours et la grue tiennent le quai des Forges")
	var gate: Vector2 = marks.get("gateway", [Vector2.ZERO])[0]
	_expect(gate.y > Layout.BRIDGE.z and absf(gate.x) < 0.5, "La porte des Hauts ouvre au sud du pont")
	_expect(not marks.get("gardens", []).is_empty(), "Les maisons des Hauts ont leurs jardinets")
	for garden: Vector2 in marks.get("gardens", []):
		_expect(garden.y > Layout.BRIDGE.z, "Les jardinets sont au sud du pont")
	root.free()
	stage.free()


func _check_districts() -> void:
	var world = World.new(START)
	world.levels["academie"] = 2
	_expect(world.available_buildings("rives") == ["carriere"], "Au niveau 2, la carrière a un terrain réservé en lisière")
	_expect(world.available_buildings("porte").has("marche"), "Le marché peut s’installer dans le centre")
	_expect(not world.available_buildings("porte").has("scierie"), "Une scierie ne se construit pas en centre-ville")
	_expect(not world.available_buildings("clos").has("marche"), "Les parcelles agricoles restent dédiées à la récolte")
	_check_dedicated_plots()


## Niveau d’Académie auquel chaque bâtiment des parcelles devient constructible (terrain et bâtiment).
const DEDICATED_LEVELS := {
	"jardin": 1, "carriere": 2, "marche": 2, "mur": 2, "scierie": 3, "caserne": 3,
	"observatoire": 4, "grenier": 4, "bibliotheque": 4, "infirmerie": 5, "ecurie": 5,
}


## Parcelles dédiées (2026-12-06) : un bâtiment réel par emplacement, dans son quartier, sans retard
## d’Académie hormis l’infirmerie et l’écurie, logées sur les deux terrains du niveau V.
func _check_dedicated_plots() -> void:
	var planned: Array = World.LOT_PLAN.values()
	_expect(World.LOT_PLAN.size() == World.LOTS.size() and World.LOT_PLAN.keys().all(func(lot: String) -> bool: return World.LOTS.has(lot)),
		"Parcelles dédiées · chaque emplacement a son bâtiment prévu")
	for building: String in World.LOT_BUILDINGS:
		_expect(planned.count(building) == 1, "Parcelles dédiées · %s a exactement un emplacement" % building)
	for lot: String in World.LOT_PLAN:
		var building: String = World.LOT_PLAN[lot]
		_expect(World.LOT_BUILDINGS.has(building), "Parcelles dédiées · %s reçoit un bâtiment des règles" % lot)
		_expect(World._matches_district(lot, building), "Parcelles dédiées · %s respecte le quartier de %s" % [building, lot])
		var own := int(World.LOT_BUILDINGS[building].get("academy", 1))
		var needed := maxi(own, int(World.LOT_REQUIREMENTS[lot]))
		# Un service n’attend jamais au-delà de son niveau, sauf les deux logés sur les terrains du niveau V ;
		# un bâtiment de récolte attend seulement l’ouverture de sa lisière, comme avant.
		_expect(needed == own or building in World.HARVEST_BUILDINGS or building in ["infirmerie", "ecurie"],
			"Parcelles dédiées · %s garde son niveau d’Académie (%s)" % [building, own])
		_expect(needed == DEDICATED_LEVELS[building], "Parcelles dédiées · %s se construit au niveau %s" % [building, DEDICATED_LEVELS[building]])
	var world = World.new(START)
	for resource: String in world.resources:
		world.resources[resource] = 5000.0
	for level in range(1, 6):
		world.levels["academie"] = level
		for lot: String in World.LOTS:
			var offered: Array[String] = world.available_buildings(lot)
			_expect(offered.size() <= 1 and (offered.is_empty() or offered[0] == World.LOT_PLAN[lot]),
				"Parcelles dédiées · %s ne propose que son bâtiment au niveau %s" % [lot, level])
			_expect(not world.build_on(lot, "grenier" if World.LOT_PLAN[lot] != "grenier" else "mur"),
				"Parcelles dédiées · %s refuse un autre bâtiment" % lot)
	world.levels["academie"] = 5
	_expect(world.available_buildings("tours") == ["ecurie"] and world.available_buildings("hauts") == ["infirmerie"],
		"Parcelles dédiées · l’écurie et l’infirmerie s’ouvrent au niveau V")


func _check_construction() -> void:
	var world = CityFixture.established(START)
	for resource in world.resources:
		world.resources[resource] = 150.0
	_expect(world.start_upgrade("academie"), "L’académie peut évoluer dès la fondation")
	world.advance_to(world.jobs["construction"]["end"])
	_expect(world.build_on("rives", "carriere"), "La carrière occupe sa parcelle de lisière")
	var job: Dictionary = world.jobs["construction"]
	_expect(world.construction_site(job["id"]) == "rives" and world.available_buildings("rives").is_empty(), "Le chantier désigne et réserve sa parcelle")
	var folder := "user://city-test-%s" % Time.get_ticks_usec()
	world.strategy_data = {"guild": {"name": "Aube"}}
	_expect(Store.new(folder).save(world), "Une partie avec nouvelle construction s’enregistre")
	var store := Store.new(folder)
	var loaded = store.load_world(START)
	_expect(loaded.strategy_data == world.strategy_data, "Les données stratégiques survivent à la sauvegarde")
	loaded.advance_to(int(job["end"]) + 3600)
	var quarry: Dictionary = World.LOT_BUILDINGS.get("carriere", {})
	var first_rate: float = float(quarry["rate"])
	_expect(loaded.lots["rives"] == "carriere" and loaded.building_level("carriere") == 1, "La carrière s’achève pendant l’absence")
	_expect(is_equal_approx(loaded.resources["pierre"], world.resources["pierre"] + first_rate), "La pierre n’est produite qu’après la construction")
	_expect(not loaded.available_buildings("porte").has("carriere"), "Une nouvelle parcelle ne propose que les types encore absents")
	_expect(loaded.start_upgrade("rives"), "Une construction de parcelle peut être améliorée")
	var due: int = loaded.jobs["construction"]["end"]
	_expect(store.save(loaded), "L’amélioration d’une parcelle s’enregistre")
	loaded = Store.new(folder).load_world(due)
	loaded.advance_to(due)
	_expect(loaded.building_level("rives") == 2 and loaded.production_rates()["pierre"] > first_rate, "L’amélioration hors ligne accroît la production")
	DirAccess.remove_absolute(folder.path_join("a.json"))
	DirAccess.remove_absolute(folder.path_join("b.json"))
	DirAccess.remove_absolute(folder)


func _check_legacy_save() -> void:
	var world = CityFixture.established(START)
	var legacy: Dictionary = world.snapshot()
	legacy.erase("strategy")
	legacy.erase("lot_levels")
	legacy["resources"].erase("pierre")
	legacy["resources"].erase("ecus")
	legacy["lots"] = {"clos": "", "belvedere": "jardin"}
	_expect(world.restore(legacy), "Une sauvegarde d’origine demeure compatible")
	_expect(world.levels == {"academie": 1, "futaie": 1, "serre": 1, "atelier": 1}
		and world.population == 12_000 and world.resources["bois"] == 105.0,
		"La reprise conserve les bâtiments, la population et les stocks de l’ancienne cité")
	_expect(world.lot_unlocked("belvedere") and world.building_level("belvedere") == 1 and world.resources["pierre"] == 0.0, "Un ancien terrain bâti reste accessible")
	legacy["lots"]["belvedere"] = ""
	legacy["jobs"]["construction"] = {"id": "belvedere/observatoire", "start": START, "end": START + 100}
	_expect(world.restore(legacy) and world.lot_unlocked("belvedere"), "Un ancien chantier reste accessible")
	_expect(world.strategy_data.is_empty(), "Une sauvegarde d’origine reçoit un état stratégique vide")
	world.advance_to(START + 100)
	_expect(world.lots["belvedere"] == "observatoire" and world.lot_unlocked("belvedere"), "Un ancien chantier termine sous le niveau requis aujourd’hui")
	world.levels["academie"] = 2
	_expect(world.available_buildings("clos") == ["jardin"] and not world.available_buildings("clos").has("marche"),
		"Ancienne partie · le Clos garde son bâtiment prévu")
	# L’observatoire est déjà au Belvédère : le Coteau reçoit le bâtiment privé de son emplacement (le mur).
	_expect(world.planned_building("coteau") == "mur" and world.planned_building("belvedere").is_empty(),
		"Ancienne partie · le bâtiment déplacé libère son emplacement pour celui qu’il occupe")
	var reachable := {}
	for lot: String in world.lot_plan():
		reachable[world.lot_plan()[lot]] = true
	for building: String in World.LOT_BUILDINGS:
		_expect(world.building_level(building) > 0 or reachable.has(building),
			"Ancienne partie · %s reste constructible" % building)
	legacy["levels"]["futaie"] = 6
	_expect(world.restore(legacy) and world.building_level("futaie") == 6,
		"Un niveau atteint avant l’introduction du plafond est conservé")


func _check_full_city() -> void:
	var world = CityFixture.established(START)
	for resource in world.resources:
		world.resources[resource] = 15000.0
	for level in range(1, 5):
		_expect(world.start_upgrade("academie"), "L’académie atteint le niveau %s" % (level + 1))
		world.advance_to(world.jobs["construction"]["end"])
	var starting_rates: Dictionary = world.production_rates()
	var training_duration: int = world.training_duration()
	var academy_duration: int = world.upgrade_duration("academie")
	var expedition_duration: int = world.expedition_duration("foret")
	var expedition_herbs: int = world.expedition_cost("foret")["herbes"]
	for lot in World.LOTS:
		var choices: Array[String] = world.available_buildings(lot)
		_expect(not choices.is_empty(), "Il reste une construction pour la parcelle %s" % lot)
		if not choices.is_empty():
			_expect(world.build_on(lot, choices[0]), "La cité complète peut construire %s" % choices[0])
			world.advance_to(world.jobs["construction"]["end"])
	_expect(world.lot_levels.size() == World.LOTS.size(), "Les quinze bâtiments font partie de la ville finale")
	_expect(world.production_rates()["ecus"] > 0 and world.production_rates()["pierre"] > 0, "Le marché et la carrière produisent leurs ressources")
	_expect(is_equal_approx(world.production_rates()["herbes"], (starting_rates["herbes"] + 32.0) * 1.08), "Le grenier bonifie la production du jardin et de la serre")
	_expect(world.training_duration() < training_duration and world.upgrade_duration("academie") < academy_duration, "La caserne accélère la formation et la bibliothèque les travaux de l’académie")
	_expect(world.expedition_duration("foret") < expedition_duration and world.expedition_cost("foret")["herbes"] < expedition_herbs, "L’écurie et l’infirmerie améliorent les expéditions")
	if world.has_method("expedition_reward"):
		_expect(world.expedition_reward("foret")["cristaux"] > World.EXPEDITIONS["foret"]["reward"]["cristaux"], "Les sentinelles bonifient les récompenses")
	else:
		_expect(false, "Le mur a un effet sur le rendement des expéditions")


func _check_economy() -> void:
	var world = World.new(START)
	var before: Dictionary = world.resources.duplicate()
	_expect(not world.spend({"bois": 1, "pierre": 1}) and world.resources == before, "Une dépense impossible ne débite aucune ressource")
	_expect(not world.spend({"bois": -1}) and not world.spend({"absent": 1}), "Une dépense invalide n’altère pas le stock")
	_expect(world.spend({"bois": 1}) and world.resources["bois"] == before["bois"] - 1, "Une dépense financée débite le stock")
	var entry: Dictionary = world.record("commerce", "Un échange", "Deux ballots")
	_expect(entry["at"] == START and world.chronicle.has(entry), "Le journal public enregistre à l’heure du monde")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)


## Lot 2 : chaque famille × niveau construit un modèle non vide, avec son enseigne de métier, cuit au kit
## partagé (une surface par matériau), qui porte sa dominante et gagne de la géométrie à chaque rang.
## Reprend le contrôle « --modeles-ville » de ville/verifier.gd sur les modèles du jeu.
func _check_trade_models() -> void:
	var kit := Kit.new()
	var trades := Trades.new(kit)
	var castle := Architecture.new(kit)
	_expect(Trades.FAMILIES.size() == 13 and Palette.FAMILIES.size() == 13, "Le catalogue compte treize familles")
	var emblems := {}
	var variants := 0
	for kind: String in Trades.FAMILIES:
		var family: Dictionary = Palette.FAMILIES.get(kind, {})
		_expect(not family.is_empty() and family["emblem"] == Signs.EMBLEMS.get(kind, ""),
			"%s : la fiche de famille et l’enseigne annoncent le même signe" % kind)
		emblems[family.get("emblem", "")] = true
		var previous := 0
		for rank in range(1, 6):
			var root := Node3D.new()
			if kind == "academie":
				castle.academy(root)
				trades.academy(root, rank)
			else:
				trades.plot(root, kind, rank, 0.0)
			var sign := root.find_child("Enseigne", true, false) as Node3D
			var model_top := _top(root, Transform3D.IDENTITY)
			var sign_top := -INF if sign == null else _top(sign, _pose_in(root, sign))
			_expect(sign != null and sign.get_meta(&"emblem", "") == family.get("emblem", "?"),
				"%s %d : l’enseigne « %s » est posée" % [kind, rank, family.get("emblem", "?")])
			# L’enseigne coiffe le modèle : elle tient le haut de la silhouette vue de loin (cheminée de la
			# forge et flèches de l’Académie mises à part, elle en est le point le plus haut).
			_expect(sign_top >= model_top * 0.85 and (kind in ["forge", "academie"] or sign_top >= model_top - 0.05),
				"%s %d : l’enseigne est au faîte (%.2f / %.2f)" % [kind, rank, sign_top, model_top])
			var baked := kit.bake(root)
			var triangles := 0
			var shared := true
			var surfaces := 0
			var tone_found := false
			var tone := Color(family.get("tone", "#000000"))
			for instance in baked:
				for s in instance.mesh.get_surface_count():
					surfaces += 1
					shared = shared and Kit.surface_finish(instance.mesh, s) != &""
					var arrays := instance.mesh.surface_get_arrays(s)
					triangles += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
					if not tone_found:
						for color: Color in arrays[Mesh.ARRAY_COLOR]:
							if color.is_equal_approx(tone):
								tone_found = true
								break
			var leftovers := root.find_children("*", "MeshInstance3D", true, false).size() - baked.size()
			_expect(triangles > 0 and baked.size() <= 2 and surfaces <= Kit.FINISHES.size() and shared and leftovers == 0,
				"%s %d : un modèle non vide cuit au kit partagé (%d surfaces, %d pièces restantes)" % [kind, rank, surfaces, leftovers])
			_expect(tone_found, "%s %d : la dominante %s est présente" % [kind, rank, family.get("tone", "?")])
			_expect(triangles > previous, "%s %d : le rang ajoute du volume (%d triangles)" % [kind, rank, triangles])
			previous = triangles
			variants += 1
			root.free()
	_expect(variants == 65 and emblems.size() == 13, "Maquettes contrôlées : %d variantes, %d signes distincts" % [variants, emblems.size()])


## Lot 2 bis : les niveaux se lisent d’un coup d’œil et chaque famille signe sa silhouette. Pour les douze
## familles de parcelle, le volume englobant du bâtiment (symbole exclu) croît strictement de I à V, et V
## dépasse I d’au moins 60 % en hauteur ou en emprise ; le bâtiment reste sur sa parcelle, sa porte reste
## dégagée jusqu’au seuil ; le symbole (deux fois celui du lot 2) et l’ancrage d’animation sont posés, et
## l’ancrage survit à la cuisson. Toits propres à chaque famille, silhouettes distinctes au niveau V.
func _check_level_readability() -> void:
	var kit := Kit.new()
	var trades := Trades.new(kit)
	var kinds: Array[String] = []
	for kind: String in Trades.FAMILIES:
		if kind != "academie":
			kinds.append(kind)
	_expect(kinds.size() == 12, "Douze familles de parcelle")
	var half := Vector2(Trades.PLOT.x, Trades.PLOT.y) * 0.5
	var profiles := {}
	for kind: String in kinds:
		var family: Dictionary = Palette.FAMILIES[kind]
		var previous := 0.0
		var first := AABB()
		for rank in range(1, 6):
			var root := Node3D.new()
			var model: Node3D = trades.plot(root, kind, rank, 0.0)
			var boxes: Array[AABB] = []
			_collect_boxes(model, model.transform, boxes, ["Enseigne"])
			var bounds := boxes[0]
			for box in boxes:
				bounds = bounds.merge(box)
			var volume := bounds.size.x * bounds.size.y * bounds.size.z
			_expect(volume > previous, "%s %d : le volume englobant croît (%.2f > %.2f)" % [kind, rank, volume, previous])
			previous = volume
			if rank == 1:
				first = bounds
			_expect(bounds.position.x >= -half.x - 0.01 and bounds.end.x <= half.x + 0.01
				and bounds.position.z >= -half.y - 0.01 and bounds.end.z <= half.y + 0.01 and bounds.position.y > -0.05,
				"%s %d : le bâtiment reste sur sa parcelle (%s)" % [kind, rank, bounds])
			# Symbole de métier : deux fois la taille du lot 2, au faîte, mât sur la parcelle.
			var sign := model.find_child("Enseigne", false, false) as Node3D
			_expect(sign != null and sign.scale.x >= 1.5 and sign.get_meta(&"emblem", "") == family["emblem"],
				"%s %d : symbole « %s » deux fois plus grand" % [kind, rank, family["emblem"]])
			if sign != null:
				var mast := model.transform * sign.position
				var sign_boxes: Array[AABB] = []
				_collect_boxes(sign, model.transform * sign.transform, sign_boxes, [])
				var sign_top := -INF
				for box in sign_boxes:
					sign_top = maxf(sign_top, box.end.y)
				_expect(absf(mast.x) < half.x and absf(mast.z) < half.y and mast.y >= bounds.end.y * 0.6
					and sign_top >= bounds.end.y - 0.05,
					"%s %d : symbole au faîte, mât sur la parcelle (%s, sommet %.2f / %.2f)" % [kind, rank, mast, sign_top, bounds.end.y])
			# Porte et seuil dégagés : aucune pièce entre la porte et le bord de la parcelle.
			var door := model.find_child("Porte", true, false) as Node3D
			_expect(door != null, "%s %d : le modèle a une porte" % [kind, rank])
			if door != null:
				var at := model.transform * _pose_in(model, door).origin
				var size: Vector2 = door.get_meta(&"size", Vector2(0.24, 0.46))
				var corridor := AABB(Vector3(at.x - size.x * 0.5 + 0.03, at.y + 0.10, at.z + 0.20),
					Vector3(size.x - 0.06, size.y * 0.80, maxf(0.01, half.y - at.z - 0.20)))
				var blocked: Array[AABB] = []
				_collect_boxes(model, model.transform, blocked, ["Porte"])
				var clear := true
				for box in blocked:
					if box.intersects(corridor):
						clear = false
						printerr("  obstacle devant la porte de %s %d : %s" % [kind, rank, box])
				_expect(clear and at.z > 0.0, "%s %d : porte et seuil dégagés côté rue" % [kind, rank])
			# Ancrage de l’élément animé (lot 5) : nommé, typé, dans le volume, conservé par la cuisson.
			var pivot := model.find_child("Animation", true, false) as Node3D
			_expect(pivot != null and pivot.get_meta(&"anim", "") == family["anim"],
				"%s %d : ancrage d’animation « %s »" % [kind, rank, family["anim"]])
			if pivot != null:
				var spot := model.transform * _pose_in(model, pivot).origin
				_expect(bounds.grow(0.15).has_point(spot), "%s %d : l’ancrage est sur le modèle (%s)" % [kind, rank, spot])
			if rank == 5:
				profiles[kind] = _height_profile(boxes, half)
			kit.bake(root)
			var kept := root.find_child("Animation", true, false) as Node3D
			_expect(kept != null and kept.get_meta(&"anim", "") == family["anim"], "%s %d : l’ancrage survit à la cuisson" % [kind, rank])
			if rank == 5:
				_expect(previous > 0.0 and (bounds.size.y >= first.size.y * 1.6
					or bounds.size.x * bounds.size.z >= first.size.x * first.size.z * 1.6),
					"%s : le niveau V dépasse le niveau I de 60 %% (hauteur %.2f → %.2f, emprise %.2f → %.2f)" % [kind,
						first.size.y, bounds.size.y, first.size.x * first.size.z, bounds.size.x * bounds.size.z])
				_expect(bounds.size.y >= 2.6, "%s V : la silhouette domine les maisons du quartier (%.2f)" % [kind, bounds.size.y])
			root.free()
	# Une couleur de toit propre à chaque famille, distincte des toitures des maisons de décor.
	var roofs := {}
	for kind: String in Palette.FAMILIES:
		roofs[kind] = Color(Palette.FAMILIES[kind]["roof"])
		_expect(Palette.FAMILIES[kind]["tone"] == Palette.FAMILIES[kind]["roof"], "%s : la dominante est la couleur de toit" % kind)
	for kind: String in roofs:
		for other: String in roofs:
			if kind < other:
				_expect(_color_gap(roofs[kind], roofs[other]) >= 0.12, "Toits distincts : %s et %s" % [kind, other])
		for house: String in Palette.HOUSE_ROOFS:
			_expect(kind == "academie" or _color_gap(roofs[kind], Color(house)) >= 0.10,
				"Le toit de %s se distingue des maisons de décor (%s)" % [kind, house])
	# Silhouettes uniques : profils de hauteur du niveau V deux à deux différents, couronnes distinctes.
	var crowns := {}
	for kind: String in kinds:
		crowns[Palette.FAMILIES[kind]["crown"]] = true
	_expect(crowns.size() == kinds.size(), "Chaque famille a sa couronne au niveau V")
	var closest := INF
	var pair := ""
	for a: String in kinds:
		for b: String in kinds:
			if a < b:
				var gap := _profile_gap(profiles[a], profiles[b])
				if gap < closest:
					closest = gap
					pair = "%s / %s" % [a, b]
	_expect(closest >= 0.35, "Silhouettes distinctes au niveau V (écart minimal %.2f : %s)" % [closest, pair])


## Boîtes englobantes des pièces sous node (repère du parent du modèle), sous-arbres nommés exclus.
func _collect_boxes(node: Node3D, pose: Transform3D, boxes: Array[AABB], skip: Array) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		# Boîte des sommets réels : une pièce tournée n’enfle pas comme sa boîte englobante.
		var faces := (node as MeshInstance3D).mesh.get_faces()
		if not faces.is_empty():
			var box := AABB(pose * faces[0], Vector3.ZERO)
			for point in faces:
				box = box.expand(pose * point)
			boxes.append(box)
	for child in node.get_children():
		if child is Node3D and not String(child.name) in skip:
			_collect_boxes(child, pose * (child as Node3D).transform, boxes, skip)


## Carte des hauteurs du bâtiment sur une grille de 8 × 7 cases couvrant la parcelle.
func _height_profile(boxes: Array[AABB], half: Vector2) -> PackedFloat32Array:
	var cells := PackedFloat32Array()
	cells.resize(56)
	for box in boxes:
		for i in 8:
			for j in 7:
				var cell := Rect2(Vector2(-half.x + i * half.x / 4.0, -half.y + j * half.y * 2.0 / 7.0),
					Vector2(half.x / 4.0, half.y * 2.0 / 7.0))
				if cell.intersects(Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z))):
					cells[i * 7 + j] = maxf(cells[i * 7 + j], box.end.y)
	return cells


func _profile_gap(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var total := 0.0
	for i in a.size():
		total += absf(a[i] - b[i])
	return total / a.size()


func _color_gap(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


func _pose_in(root: Node3D, node: Node3D) -> Transform3D:
	var pose := Transform3D.IDENTITY
	var current: Node = node
	while current != root and current is Node3D:
		pose = (current as Node3D).transform * pose
		current = current.get_parent()
	return pose


## Point le plus haut des pièces sous node, dans le repère où node a la pose donnée.
func _top(node: Node3D, pose: Transform3D) -> float:
	var top := -INF
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		top = (pose * (node as MeshInstance3D).mesh.get_aabb()).end.y
	for child in node.get_children():
		if child is Node3D:
			top = maxf(top, _top(child, pose * (child as Node3D).transform))
	return top


## Idée de Kévin : l’Académie entraîne l’évolution de toute la ville, du hameau (I) à la cité (V).
## Chaque âge a son sol et ses toitures ; une adresse garde sa place et son orientation d’un âge à l’autre
## et ne régresse jamais ; commerces et mobilier arrivent avec l’âge ; l’enceinte suit le contour du bâti
## sans couper rue, parcelle, maison ni cour, et s’interrompt à la rivière.
func _check_city_ages() -> void:
	var kit := Kit.new()
	var grounds := {}
	var curbs := {}
	for age in range(1, 6):
		grounds[Ages.ground(age)] = true
		curbs[str(Ages.curb(age)["colors"])] = true
	_expect(grounds.size() == 5 and curbs.size() == 5,
		"Chaque âge a son sol et ses bordures (%d sols, %d bordures)" % [grounds.size(), curbs.size()])
	_expect(Ages.ground(1) == "terre" and Ages.ground(2) == "empierre" and Ages.ground(3) == "pave",
		"Terre battue au hameau, chemins empierrés au village, pavés au bourg")
	for stone: String in Ages.STONES:
		_expect(Palette.luminance(Color(stone)) >= Palette.ROAD_VALUE + Palette.FACADE_CONTRAST,
			"La pierre %s se détache de la chaussée" % stone)
	# Le réseau posé à chaque âge porte son sol et ses bordures ; les lanternes arrivent avec le bourg.
	var stage: Control = CityStage.new()
	var streets = Streets.new(stage)
	var previous_lamps := -1
	for age in range(1, 6):
		var open: Array[String] = []
		for id: String in Layout.SITES:
			if int(Layout.SITES[id]["rank"]) <= age:
				open.append(id)
		var paving := Node3D.new()
		var masonry := Node3D.new()
		streets.road_network(paving, masonry, Layout.open_streets(age, open), age, [])
		streets.set_ground(age)
		var tones: Array = Ages.curb(age)["colors"]
		var curbs_ok: bool = streets.curb_runs.size() > 0
		var lamps := 0
		for piece in masonry.get_children():
			if piece is MeshInstance3D and piece.material_override is StandardMaterial3D:
				var tint: Color = (piece.material_override as StandardMaterial3D).albedo_color
				if piece.has_meta("curb"):
					curbs_ok = curbs_ok and tones.has("#" + tint.to_html(false))
				elif tint.is_equal_approx(Color("#ffcc7c")):
					lamps += 1
		_expect(curbs_ok and int(streets.street.get_shader_parameter("age")) == age
			and int(streets.square.get_shader_parameter("age")) == age,
			"Âge %d · la chaussée et les bordures sont celles de l’âge" % age)
		_expect((lamps == 2) == (age <= 2) and lamps >= previous_lamps,
			"Âge %d · lanternes de rue (%d) avec le bourg, seules celles du parvis avant" % [age, lamps])
		previous_lamps = lamps
		paving.free()
		masonry.free()
	stage.free()
	# Toute la cité habillée à chaque âge : mêmes adresses, d’autres toitures, sans régression.
	var dressed: Array = []
	var roof_signatures := {}
	for age in range(1, 6):
		var quarters = Quarters.new(kit)
		quarters.select(5, [], age)
		var roofs := {"chaume": 0, "tuile": 0, "ardoise": 0}
		var walls := {"bois": 0, "torchis": 0, "colombage": 0, "pierre": 0}
		for house: Dictionary in quarters.houses:
			roofs[house["dress"]["roof_kind"]] += 1
			walls[house["dress"]["wall_kind"]] += 1
		roof_signatures[str(roofs)] = true
		dressed.append(quarters.houses)
		var count: int = quarters.houses.size()
		match age:
			1:
				_expect(roofs["chaume"] == count and walls["pierre"] == 0 and walls["colombage"] == 0,
					"Âge I · chaume et murs de bois ou de torchis (%s)" % [roofs])
			3:
				_expect(roofs["tuile"] > count / 2, "Âge III · la tuile domine (%s)" % [roofs])
			5:
				_expect(roofs["chaume"] == 0 and roofs["ardoise"] > count / 2 and walls["pierre"] > count / 2,
					"Âge V · ardoise et pierre dominent (%s, %s)" % [roofs, walls])
	_expect(roof_signatures.size() == 5, "Chaque âge habille la cité d’autres toitures (%d)" % roof_signatures.size())
	var same_place := true
	var never_back := true
	var shops: Array[int] = []
	var shop_kinds := {}
	for age in range(5):
		var count := 0
		for house: Dictionary in dressed[age]:
			if not String(house["dress"]["shop"]).is_empty():
				count += 1
				if age == 4:
					shop_kinds[house["dress"]["shop"]] = true
		shops.append(count)
	for i in dressed[0].size():
		var first: Dictionary = dressed[0][i]
		for age in range(1, 5):
			var now: Dictionary = dressed[age][i]
			var before: Dictionary = dressed[age - 1][i]
			same_place = same_place and now["address"] == first["address"] and now["position"] == first["position"] \
				and now["yaw"] == first["yaw"] and now["size"] == first["size"]
			never_back = never_back \
				and Ages.ROOF_ORDER.find(now["dress"]["roof_kind"]) >= Ages.ROOF_ORDER.find(before["dress"]["roof_kind"]) \
				and Ages.WALL_ORDER.find(now["dress"]["wall_kind"]) >= Ages.WALL_ORDER.find(before["dress"]["wall_kind"]) \
				and int(now["dress"]["storeys"]) >= int(before["dress"]["storeys"]) \
				and (String(before["dress"]["shop"]).is_empty() or not String(now["dress"]["shop"]).is_empty())
	_expect(same_place, "Une même adresse garde sa place, son orientation et son emprise d’un âge à l’autre")
	_expect(never_back, "Une maison se modernise sans jamais régresser (toiture, murs, étages, devanture)")
	_expect(shops[0] == 0 and shops[1] > 0 and shops[4] > shops[1] and shops[2] >= shops[1] and shops[3] >= shops[2] and shops[4] >= shops[3],
		"Les commerces de décor ouvrent au village et se multiplient avec l’âge (%s)" % [shops])
	_expect(shop_kinds.has("boulangerie") and shop_kinds.has("auberge") and shop_kinds.has("echoppe"),
		"Boulangeries, auberges et échoppes à la cité (%s)" % [shop_kinds.keys()])
	# La cité grandit : chaque maison posée garde son adresse, sa place et son orientation au niveau suivant.
	var grown = Quarters.new(kit)
	grown.select(5)
	var by_address := {}
	for house: Dictionary in grown.houses:
		by_address[house["address"]] = house
	for level in range(1, 6):
		var quarters = Quarters.new(kit)
		quarters.select(level)
		var kept := true
		for house: Dictionary in quarters.houses:
			var later: Dictionary = by_address.get(house["address"], {})
			kept = kept and not later.is_empty() and later["position"] == house["position"] and later["yaw"] == house["yaw"]
		_expect(kept, "Niveau %d · les maisons posées gardent leur adresse quand la cité grandit" % level)
		if level == 1:
			var hamlet: bool = quarters.houses.size() >= 3 and quarters.houses.size() <= 10
			for house: Dictionary in quarters.houses:
				hamlet = hamlet and house["dress"]["roof_kind"] == "chaume" and int(house["dress"]["storeys"]) == 1 \
					and String(house["dress"]["shop"]).is_empty() and (house["position"] as Vector2).length() < 13.0
			_expect(hamlet, "Hameau · quelques chaumières basses autour de l’Académie (%d)" % quarters.houses.size())
		_check_enclosure(quarters, level)
	# Mobilier d’âge : puits du village, halle du bourg, statues puis monument.
	for age in [2, 3, 4, 5]:
		var quarters = Quarters.new(kit)
		var root := Node3D.new()
		quarters.populate(root, age)
		var marks: Dictionary = quarters.landmarks
		_expect(marks.has("puits") and marks.has("halle") == (age >= 3) and (marks.get("statue", []).size() >= 2) == (age >= 4)
			and marks.has("monument") == (age == 5),
			"Âge %d · mobilier : puits, halle, statues et monument à leur âge (%s)" % [age, marks.keys()])
		for extra: Dictionary in quarters.extras:
			var others: Array = Layout.open_streets(age, []).filter(func(name: String) -> bool: return name != extra["place"])
			_expect(not Layout.polygon_hits_streets(Quarters._disc(extra["position"], 0.4), others)
				and Layout.distance_to_street(extra["position"], extra["place"]) < -0.4,
				"Âge %d · %s sur sa place (%s), hors des rues" % [age, extra["kind"], extra["place"]])
		root.free()


## L’enceinte d’un niveau : sa sorte, ses portes et ses tours ; aucune pièce ne coupe une rue ouverte,
## une parcelle ouverte, une maison, une cour ou le mobilier ; aucune n’entre dans la rivière.
func _check_enclosure(quarters, level: int) -> void:
	var plan: Dictionary = quarters.enclosure
	var kinds := ["", "", "palissade", "porte", "remparts"]
	_expect(String(plan.get("kind", "")) == kinds[level - 1], "Niveau %d · enceinte « %s »" % [level, kinds[level - 1]])
	if plan.is_empty():
		return
	var gates: Array = plan["gates"]
	var stone_gates := gates.filter(func(gate: Dictionary) -> bool: return gate["kind"] == "pierre").size()
	match level:
		3:
			_expect(gates.size() >= 1 and stone_gates == 0 and plan["towers"].is_empty(), "Bourg · palissade de bois et portail")
		4:
			_expect(stone_gates >= 1 and plan["towers"].is_empty(), "Petite ville · palissade et porte fortifiée")
		5:
			_expect(stone_gates >= 2 and plan["towers"].size() >= 8 and plan["pieces"].size() > 200,
				"Cité · remparts, %d tours et %d portes" % [plan["towers"].size(), stone_gates])
	var solids: Array[PackedVector2Array] = []
	for name: String in Layout.open_streets(level, []):
		solids.append(Layout.surface(name))
	for id: String in Layout.SITES:
		if int(Layout.SITES[id]["rank"]) <= level:
			solids.append(Layout.site_outline(id))
	for house: Dictionary in quarters.houses:
		solids.append(Quarters.house_outlines(house)[0])
	for yard: Dictionary in quarters.yards:
		solids.append(yard["outline"])
	var cuts := 0
	var wet := 0
	for shape: PackedVector2Array in Ages.enclosure_footprints(plan):
		if Layout.polygon_river_distance(shape) < 1.5:
			wet += 1
		for solid in solids:
			if Quarters.overlaps(shape, solid):
				cuts += 1
				break
	_expect(cuts == 0, "Niveau %d · l’enceinte ne coupe ni rue, ni parcelle, ni maison, ni cour (%d pièces fautives)" % [level, cuts])
	_expect(wet == 0, "Niveau %d · l’enceinte s’arrête au bord de la rivière (%d pièces dans l’eau)" % [level, wet])
	# Tout le bâti est dedans : chaque centre de maison et de parcelle ouverte est dans le tracé.
	var inside := true
	for house: Dictionary in quarters.houses:
		inside = inside and Geometry2D.is_point_in_polygon(house["position"], plan["ring"])
	for id: String in Layout.SITES:
		if int(Layout.SITES[id]["rank"]) <= level:
			var center: Vector3 = Layout.SITES[id]["position"]
			inside = inside and Geometry2D.is_point_in_polygon(Vector2(center.x, center.z), plan["ring"])
	_expect(inside, "Niveau %d · l’enceinte entoure toutes les maisons et parcelles ouvertes" % level)


## Demande de Kévin : les maisons de décor varient (gabarits, teintes, annexes, décalages) et le tirage
## dépend de l’adresse seule : la même ville revient à chaque chargement.
func _check_house_variety() -> void:
	var kit := Kit.new()
	var first = Quarters.new(kit)
	var root := Node3D.new()
	first.populate(root, 5, [])
	# Le plan partagé est oublié : le second chargement retire chaque adresse.
	Quarters.forget_plan()
	var again = Quarters.new(kit)
	var other := Node3D.new()
	again.populate(other, 5, [])
	var same: bool = first.houses.size() == again.houses.size()
	for i in mini(first.houses.size(), again.houses.size()):
		same = same and first.houses[i]["look"] == again.houses[i]["look"] 			and first.houses[i]["position"] == again.houses[i]["position"] and first.houses[i]["yaw"] == again.houses[i]["yaw"]
	same = same and first.yards.size() == again.yards.size()
	for i in mini(first.yards.size(), again.yards.size()):
		same = same and first.yards[i]["position"] == again.yards[i]["position"] and first.yards[i]["kind"] == again.yards[i]["kind"]
	_expect(same, "Le tirage des maisons et des cours est le même à chaque chargement")
	var partial = Quarters.new(kit)
	var smaller := Node3D.new()
	partial.populate(smaller, 3, [])
	var stable := true
	for i in partial.houses.size():
		stable = stable and partial.houses[i]["look"] == first.houses[i]["look"] 			and partial.houses[i]["position"] == first.houses[i]["position"]
	_expect(stable, "Une maison garde son gabarit quand la cité s’agrandit")
	var shapes := {}
	var plasters := {}
	var roofs := {}
	var counts := {"appentis": 0, "jardin de côté": 0, "potager de cour": 0, "sans cheminée": 0,
		"deux cheminées": 0, "deux niveaux": 0, "long pan": 0, "décalée": 0, "désaxée": 0, "colombages": 0}
	var twins := 0
	var previous: Array = []
	for house: Dictionary in first.houses:
		var look: Dictionary = house["look"]
		shapes["%s-%s" % [look["storeys"], look["long"]]] = true
		plasters[look["plaster"]] = true
		roofs[look["roof"]] = true
		counts["appentis"] += int(look["lean"] != 0.0)
		counts["jardin de côté"] += int(look["garden"] == "side")
		counts["potager de cour"] += int(look["garden"] == "rear")
		counts["sans cheminée"] += int(look["chimneys"] == 0)
		counts["deux cheminées"] += int(look["chimneys"] == 2)
		counts["deux niveaux"] += int(look["storeys"] == 2)
		counts["long pan"] += int(look["long"])
		counts["décalée"] += int(absf(look["shift"]) > 0.05)
		counts["désaxée"] += int(absf(look["tilt"]) > 1.0)
		counts["colombages"] += int(look["timber"])
		var signature := [look["plaster"], look["roof"], look["storeys"], look["long"]]
		if signature == previous:
			twins += 1
		previous = signature
	var houses: int = first.houses.size()
	_expect(shapes.size() == 4, "Quatre gabarits : un ou deux niveaux, pignon sur rue ou long pan (%d)" % shapes.size())
	_expect(plasters.size() >= 7 and roofs.size() >= 7, "Enduits (%d) et toitures (%d) variés" % [plasters.size(), roofs.size()])
	for key: String in counts:
		_expect(counts[key] >= houses / 12, "Variété des maisons · %s : %d sur %d" % [key, counts[key], houses])
	_expect(twins < houses / 10, "Deux voisines sont rarement jumelles (%d)" % twins)
	for plaster: String in Palette.HOUSE_PLASTERS:
		_expect(Palette.luminance(Color(plaster)) >= Palette.ROAD_VALUE + Palette.FACADE_CONTRAST,
			"L’enduit %s se détache de la chaussée" % plaster)
	# Emprises tournées comme les façades (la maison suit sa rue) : deux cours peuvent se toucher en
	# angle de rue, deux maisons mitoyennes se touchent ; un logis n’entre jamais chez sa voisine.
	var outlines: Array = []
	for house: Dictionary in first.houses:
		outlines.append(Quarters.house_outlines(house))
	for i in houses:
		var a: Array = outlines[i]
		for j in range(i + 1, houses):
			var b: Array = outlines[j]
			_expect(not Quarters.overlaps(a[1], b[0]) and not Quarters.overlaps(b[1], a[0]),
				"Les maisons en %s et %s restent chacune dans leur emprise" % [first.houses[i]["position"], first.houses[j]["position"]])
	# Surfaces statiques cuites par secteur et par matériau.
	kit.bake_sectors(root)
	var sectors := 0
	var compact := true
	for group in root.get_children():
		sectors += 1
		var instances := group.get_children()
		var surfaces := 0
		for instance: MeshInstance3D in instances:
			surfaces += instance.mesh.get_surface_count()
			for s in instance.mesh.get_surface_count():
				compact = compact and Kit.surface_finish(instance.mesh, s) != &""
		compact = compact and instances.size() <= 2 and surfaces <= Kit.FINISHES.size()
	_expect(sectors > 4 and compact, "Le décor est cuit par secteur, une surface par matériau (%d secteurs)" % sectors)
	for node: Node3D in [root, other, smaller]:
		node.free()
