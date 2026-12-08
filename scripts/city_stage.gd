extends Control

signal site_selected(id: String)
signal site_held(id: String)
signal market_selected
signal ground_selected
## Double toucher sur un endroit vide : la caméra rejoint le parvis de l’Académie (go_home) ; l’écran
## de la cité range la fiche ouverte.
signal home_requested
## Le cadrage a changé (geste, trajet, plan) : le mode photo se recadre.
signal framing_changed

const Ui = preload("res://scripts/ui.gd")
const CityCamera = preload("res://scripts/city_camera.gd")
const SafeArea = preload("res://scripts/safe_area.gd")
const CONSTRUCTION_SIGN := "res://assets/chantier.svg"
const VALLEY_GROUND = preload("res://scripts/valley_ground.gdshader")
const Palette = preload("res://scripts/city_palette.gd")
const Architecture = preload("res://scripts/city_architecture.gd")
const World = preload("res://scripts/world.gd")
const Layout = preload("res://scripts/city_layout.gd")
const Streets = preload("res://scripts/city_streets.gd")
const Quarters = preload("res://scripts/city_quarters.gd")
const Kit = preload("res://scripts/city_kit.gd")
const Trades = preload("res://scripts/city_trades.gd")
const Ages = preload("res://scripts/city_ages.gd")
const Rewards = preload("res://scripts/reward_presentation.gd")
const CityLife = preload("res://scripts/city_life.gd")
const TradesMotion = preload("res://scripts/city_trades_motion.gd")
const CityCrops = preload("res://scripts/city_crops.gd")
const Visibility = preload("res://scripts/city_visibility.gd")
const Countryside = preload("res://scripts/city_countryside.gd")
const CapitalFields = preload("res://scripts/city_capital_fields.gd")
const Format = preload("res://scripts/ui_format.gd")
## Compte à rebours d’un chantier (2026-12-06) : lisible à la distance de rue, discret sur le plan.
const COUNTDOWN_FONT := 16
const COUNTDOWN_ICON := 18
const COUNTDOWN_PLAN_FONT := 11
const COUNTDOWN_PLAN_ICON := 12
## Rue vivante (lot 5) : cadence des passants et des métiers, cadence du paysage sur le plan.
const LIFE_INTERVAL := 1.0 / 24.0
const MAP_INTERVAL := 1.0 / 6.0
## Au-delà de cette largeur visible, passants et métiers se mettent au repos (plan général).
const STREET_LIFE_WIDTH := 26.0
## Passage d’âge (≈ 2 s) : la caméra recule, l’onde part de l’Académie, puis la caméra revient.
const AGE_SHIFT := 2.1
const WAVE_START := 0.3
const WAVE_SPAN := 1.25
const RECOIL_IN := 0.55
const RECOIL_OUT := 1.6
const RECOIL := 1.32
## Construction du nouveau décor en tâche de fond : budget par image (microsecondes).
const BUILD_BUDGET := 6000
## Source chaude du perron et lanterne d’angle du parvis (seules lampes de la cité ; les vitrages luisent).
const PERRON_LIGHT := Vector3(0.12, 1.15, -1.70)
const LANTERN_LIGHT := Vector3(2.99, 0.80, 1.79)
## camera.size est la hauteur visible (en unités du château) ; 430 × 932 montre 0,46 de largeur par unité.
const DEFAULT_ZOOM := 19.0
## La fondation cadre le perron, le parvis, la traverse et les quatre emprises.
const FOUNDATION_ZOOM := 25.0
const FOUNDATION_CENTER := Vector3(0, 0, 2.4)
const MIN_ZOOM := 9.5
## Vue d’ensemble du rang V : environ 58 unités de large en portrait.
const MAX_ZOOM := 126.0
## Recul possible à chaque niveau de l’Académie : le territoire ouvert reste lisible.
const LEVEL_ZOOM := [32.0, 62.0, 80.0, 110.0, MAX_ZOOM]
## La vue est « le plan » au-delà de 90 % du recul permis au rang de l’Académie.
const PLAN_SHARE := 0.9
## Trajets de caméra (retour au parvis, site choisi) et recentrage au cran du feuillet, en secondes.
## Mouvement réduit : Ui.Motion.FADE_REDUCED.
const GLIDE := 0.42
const RECENTER := 0.26
## Un toucher retient les sites à moins de TAP_RANGE (canvas) ; deux sites dont l’écart au point
## touché diffère de moins d’AMBIGUITY restent ambigus : la liste de leurs noms s’ouvre.
const TAP_RANGE := 47.0
const AMBIGUITY := 16.0
## Zone visible plus basse que ceci : pas de recentrage (feuillet déployé presque plein écran).
const MIN_VIEW_HEIGHT := 96.0
const CAMERA_BEARING := Vector3(0.38, 1.04, 1.0)
const MAP_BEARING := Vector3(0.10, 2.75, 1.0)
const SITES := Layout.SITES
const LEAF_DARK := "#426957"
const LEAF_LIGHT := "#5c7a62"
const LEAF_MID := "#4d6c61"
const VALLEY_FLOOR := -0.065
## Lot 3 : les services et dépendances sans famille dessinée prennent la silhouette de la maison ou
## de la forge (aucune règle ne change : seul l’habit du lot).
const SERVICE_DRESS := {"mur": "forge", "caserne": "forge", "infirmerie": "maison", "ecurie": "maison"}
## Recul permis au-delà du territoire ouvert (unités) : le joueur glisse un peu sur la campagne.
const COUNTRYSIDE_MARGIN := 4.0
## Matériaux du kit de chantier (ville/parcelles.gd).
const STAKE := "#71554e"
const CORD := "#ddcba2"
## Petit panneau de la borne du prochain niveau : planche claire, bord sombre.
const BOARD := "#cdb68e"
const BOARD_EDGE := "#8a6a4e"


var selected := ""
var safe_insets := Vector4i.ZERO:
	set(value):
		safe_insets = value
		_place_markers()
var lots: Dictionary = {}
var lot_access: Dictionary = {}
var lot_requirements: Dictionary = {}
var levels: Dictionary = {}
## Niveau du bâtiment de chaque lot occupé (World.lot_levels) ; 1 par défaut.
var lot_levels: Dictionary = {}
## Échéance par parcelle, en secondes de jeu.
var construction_due := {}
## Heure de la partie (secondes), lue à chaque image pour le compte à rebours (city_screen.gd la fournit).
var countdown_clock: Callable
## Dernière heure de partie lue et l’instant où elle a changé : entre deux pas de l’horloge (instantané
## de la vallée, pas de la partie), le compte à rebours avance à la seconde réelle.
var _countdown_anchor := Vector2i(-1, 0)
var _countdown_shown := {}
var _countdown_overview := false
var mages := 1
## Cadrage de départ (bouton Académie) : le perron, la place et les quatre emprises de la fondation,
## au centre de la zone visible, à tout rang (lot 4).
var home_center := FOUNDATION_CENTER
var home_zoom := FOUNDATION_ZOOM
var zoom_limit := MAX_ZOOM
var camera: Camera3D
var _viewport: SubViewport
var _field: Node3D
var _architecture: Architecture
var _streets: Streets
var _quarters: Quarters
## Kit de matériaux partagé et modèles des familles (lot 2) ; l’Académie garde les matériaux de la scène.
var _kit: Kit
var _trades: Trades
var _academy_trades: Trades
## Rues, seuils et maçonnerie du réseau ouvert ; reconstruits quand le tracé ouvert change.
var _network: Node3D
## Façades de décor des quartiers ouverts, par case de cuisson ; reconstruites quand le rang de
## l’Académie change (le rang fixe aussi l’âge de la ville, city_ages.gd).
var _district: Node3D
var _network_key := ""
var _district_key := ""
var _district_level := 0
## Passage d’âge en cours (vide sinon) : cases à construire, cases basculées, onde, caméra.
var _shift := {}
## Tronçons de rue ouverts et lots qui ont fait ouvrir une desserte ponctuelle.
var open_streets: Array[String] = []
var _street_stalls: Node3D
var _selection_ring: MeshInstance3D
## Campagne (city_countryside.gd) : haies, bosquets et chemins par rang ; matériau des chemins de terre.
var _countryside: Node3D
var _capital_fields: CapitalFields
var _lane_material: StandardMaterial3D
## Rang de cité dont la campagne s’efface (niveau de l’Académie, ou plus pour une ancienne partie).
var _country_rank := -1
var _ground_material: ShaderMaterial
var _atmosphere: Environment
var climate := preload("res://scripts/city_climate.gd").new()
## Prépare les shaders et matériaux de la fête et des veillées au chargement (rendu passe 2).
var festival_warmup := true
## Démarrage : caméra de générique (écran titre, title_flight.gd · Director) ; func(camera) -> distance.
## Tant qu’elle est posée, elle remplace le cadrage de la cité et les aides interactives restent cachées.
var camera_director := Callable()
## Démarrage : la première pose du réseau et des quartiers passe par la file des préparations (une case
## de quartier, une rue par étape) au lieu d’occuper une seule image ; l’écran de chargement l’avance
## (advance_builds) puis remet ce drapeau à false. En jeu, rien ne change.
var progressive_build := false
const Festival = preload("res://scripts/city_festival.gd")
var festival: Festival
var age_ribbon: Rewards.Ribbon
var sky_photo := false
var sky_yaw := 0.0
var sky_pitch := 0.0
var _sun: DirectionalLight3D
var _palette_level := -1
var _palette_transition: Tween
var _markers: Dictionary = {}
var _settlement: Dictionary = {}
var _magic: Array[Node3D] = []
var _materials: Dictionary = {}
var _offset := Vector3.ZERO
var _time := 0.0
var _gesture_start := Vector2.ZERO
var _dragging := false
var _pressed := false
var _long_press_fired := false
var _press_serial := 0
var allow_site_hold: Callable
var keep_camera_still: Callable
var _double_tap := false
var _finger := -1
## Doigts posés sur la cité : {index: dernière position (repère local)}.
var _touch_points: Dictionary = {}
## Lot 4 · physique du geste (city_camera.gd) et centre « brut » qui suit exactement le doigt ;
## _offset en est la version freinée aux limites (dépassement < 2 unités).
var _motion := CityCamera.new()
var _raw_offset := Vector3.ZERO
## Zone de la cité dégagée du HUD (repère global), fournie par la coque : entre le bandeau et le
## feuillet (à son cran) ou les onglets. Le cadrage vise son centre.
var view_area_source: Callable
var _view_area := Rect2()
var _area_known := false
## Zone de la cité sans le feuillet, et son changement depuis le dernier cadrage voulu.
var _city_area := Rect2()
var _city_changed := false
var _area_pending := false
## Cadrage voulu, rejoué quand la zone visible change : {"kind", "point", "zoom"} (vide : cadrage manuel).
var _intent: Dictionary = {}
## Arrivée du trajet de caméra en cours : [centre, zoom].
var _glide_target: Array = []
var _limits_key := ""
var _limits := Rect2()
var _chooser: PanelContainer
## Préparations hors de l’image de transition : {clé: {"steps": [Callable], "next": int, "finish": Callable}}.
## Au déblocage d’un anneau, les nouveaux modules (Académie, réseau) se construisent ici, hors de
## l’arbre, sous le budget de BUILD_BUDGET par image, puis remplacent les anciens d’un bloc.
var _jobs: Dictionary = {}
var _unlocking := false
## Lot 5 · rue vivante. La partie fournit la population, les affectations (World.worker_assignments())
## et la production effective de chaque site ({site: bool}) ; trois couches d’ambiance en tirent les
## passants, les métiers animés, les champs et les serres.
var population := 0
var workers: Dictionary = {}
var producing: Dictionary = {}
## Horloge d’ambiance : elle n’avance que si l’ambiance tourne (premier plan, mouvement permis, pas
## d’économie d’énergie, scène affichée). Aucune règle de jeu n’en dépend.
var ambience_clock := 0.0
## Échantillonnages d’ambiance (tests : aucun en arrière-plan ni scène cachée).
var ambience_samples := 0
var _life: CityLife
var _trade_motion: TradesMotion
var _crops: CityCrops
var _ambience_dirty := true
var _life_key := ""
var _motion_key := ""
var _ambience_wait := 0.0
var _ambience_active := false
var _ambience_view := Transform3D()
var _ambience_size := -1.0
var _in_foreground := true
## Image du moteur à l’installation de la cité (la répétition de la fête attend son premier affichage).
var _ready_frame := 0
## Le décor entier reste affiché le temps de l’image de répétition du cadrage de fête.
var _rehearsal_reveal := false
var _headless_display := DisplayServer.get_name() == "headless"
## Images d’attente entre l’installation de la cité et la première étape de répétition de la fête.
const REHEARSAL_DELAY_FRAMES := 3
## Lot 6 · profil du premier affichage et des reconstructions : {étape: ms cumulées} (banc de mesure).
var build_profile: Dictionary = {}
## Lot 6 · niveaux de détail (rue, moyenne, plan) et rejet hors champ (city_visibility.gd).
var _visibility: Visibility
var _visibility_pending := false


func _ready() -> void:
	clip_contents = true
	_ready_frame = Engine.get_process_frames()
	var portal := SubViewportContainer.new()
	portal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portal.stretch = true
	portal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(portal)
	_viewport = SubViewport.new()
	_viewport.name = "Monde3D"
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_viewport.msaa_3d = Viewport.MSAA_2X
	portal.add_child(_viewport)
	climate.install(self)
	_field = Node3D.new()
	_viewport.add_child(_field)
	festival = Festival.new()
	_field.add_child(festival)
	_architecture = Architecture.new(self)
	_streets = Streets.new(self)
	_kit = Kit.new()
	_trades = Trades.new(_kit)
	_academy_trades = Trades.new(self)
	_quarters = Quarters.new(_kit)
	var lap := Time.get_ticks_usec()
	_light_scene()
	_make_terrain()
	lap = _lap("relief et bois", lap)
	for id in SITES:
		var site := Node3D.new()
		site.name = "Site_" + id
		site.position = SITES[id]["position"]
		# La façade de référence du modèle regarde +Z : elle se tourne vers sa rue.
		site.rotation.y = Layout.yaw(id)
		_field.add_child(site)
		_settlement[id] = site
		_sync_site(site, id)
		_create_marker(id)
	lap = _lap("sites (modèles)", lap)
	_life = CityLife.new()
	_life.name = "Habitants"
	_field.add_child(_life)
	_trade_motion = TradesMotion.new()
	_trade_motion.name = "Metiers"
	_field.add_child(_trade_motion)
	_crops = CityCrops.new()
	_crops.name = "Cultures"
	_field.add_child(_crops)
	_capital_fields = CapitalFields.new()
	_capital_fields.name = "ChampsCapitale"
	_field.add_child(_capital_fields)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.92
	ring.outer_radius = 0.97
	ring.rings = 24
	ring.ring_segments = 8
	_selection_ring = _mesh(_field, Vector3.ZERO, ring, "#eed493", true)
	_selection_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visibility = Visibility.new(_field)
	_visibility.ignore(_selection_ring)
	_visibility.ignore(_streets.morning_mist)
	_viewport.size_changed.connect(_place_markers)
	resized.connect(_place_markers)
	lap = _lap("ambiance (couches)", lap)
	synchronize()


## Ajoute la durée écoulée depuis started à l’étape du profil ; renvoie l’instant présent.
func _lap(step: String, started: int) -> int:
	var now := Time.get_ticks_usec()
	var spent := (now - started) / 1000.0
	build_profile[step] = float(build_profile.get(step, 0.0)) + spent
	var worst := step + " (max)"
	build_profile[worst] = maxf(float(build_profile.get(worst, 0.0)), spent)
	return now


## Même état de rendu pour l’accueil et la partie, y compris les métiers à l’arrêt.
func populate(city: World, production_factor := 1.0) -> bool:
	var access := {}
	var due := {}
	var assignments := city.worker_assignments()
	var running := {}
	for site: String in World.LOTS:
		access[site] = city.lot_unlocked(site)
	for site: String in city.construction_jobs():
		due[site] = int(city.construction_at(site)["end"])
	for site: String in World.BUILDINGS.keys() + World.LOTS.keys():
		var building: String = city.lots.get(site, site)
		var spec: Dictionary = World.BUILDINGS.get(building, World.LOT_BUILDINGS.get(building, {}))
		if city.building_level(site) <= 0 or site == "academie" or spec.is_empty():
			continue
		var staffed := spec.has("resource") or spec.has("food_per_worker")
		running[site] = not staffed or (int(assignments.get(site, 0)) > 0 and production_factor > 0.0)
	var changed := [lots, levels, lot_levels, lot_access, construction_due, mages, population, workers, producing] \
		!= [city.lots, city.levels, city.lot_levels, access, due, city.mages, city.population, assignments, running]
	lots = city.lots
	levels = city.levels
	lot_levels = city.lot_levels
	lot_requirements = World.LOT_REQUIREMENTS
	lot_access = access
	construction_due = due
	mages = city.mages
	population = city.population
	workers = assignments
	producing = running
	return changed


func synchronize() -> void:
	if not is_node_ready() and _field == null:
		return
	# Un anneau s’ouvre sous les yeux du joueur : ses nouveaux modules se préparent hors de cette image.
	_unlocking = _district_level > 0 and academy_level() > _district_level and is_inside_tree() and is_visible_in_tree()
	var lap := Time.get_ticks_usec()
	for id in SITES:
		var point: Node3D = _settlement[id]
		_sync_site(point, id)
		var marker: Button = _markers[id]
		var is_empty_lot: bool = point.get_meta("building") == ""
		var locked := not _site_accessible(id)
		_show_site_state(point, id, locked)
		var icon: Texture2D
		var in_relief := false
		if construction_due.has(id):
			icon = Ui.image("clock")
		elif is_empty_lot and not locked:
			icon = load(CONSTRUCTION_SIGN)
			in_relief = true
		marker.icon = icon
		if not construction_due.has(id):
			marker.text = ""
		marker.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if in_relief else HORIZONTAL_ALIGNMENT_LEFT
		marker.add_theme_constant_override("icon_max_width", 42 if in_relief else 17)
		marker.add_theme_font_size_override("font_size", 13)
		marker.add_theme_color_override("icon_normal_color", Color.WHITE if in_relief else Ui.GOLD)
		var face := Ui.box(Color.TRANSPARENT) if in_relief or icon == null else Ui.box(Ui.HUD, Ui.EDGE, 12, 5, 5)
		Ui.button_surfaces(marker, face, face)
		marker.accessibility_name = World.LOTS[id] if World.LOTS.has(id) else World.BUILDINGS[id]["name"]
	lap = _lap("synchro · sites", lap)
	_selection_ring.visible = SITES.has(selected)
	if not selected.is_empty():
		close_choices()
	# Un site cadré ne le reste que tant qu’il est choisi.
	if _intent.get("kind", "") == "site" and _intent.get("site", "") != selected:
		_intent = {}
	if _selection_ring.visible:
		var center: Vector3 = SITES[selected]["position"]
		var broadness: float = maxf(0.91, float(SITES[selected]["size"]) * 0.52)
		_selection_ring.position = center + Vector3(0, 0.075, 0)
		_selection_ring.scale = Vector3(broadness, 1.0, broadness)
	_sync_network()
	lap = _lap("synchro · réseau et quartiers", lap)
	_sync_palette()
	_sync_countryside()
	_street_stalls.visible = int(levels.get("atelier", 1)) > 0
	_countdown_shown.clear()
	_update_countdown()
	_place_markers()
	if _unlocking:
		# Lot 6 : un anneau s’ouvre sous les yeux du joueur ; les couches d’ambiance se reconfigurent
		# à une image suivante, hors de l’image de synchronisation.
		_ambience_dirty = true
	else:
		_sync_ambience()
	_lap("synchro · palette, campagne, ambiance", lap)


## Accorde un site au modèle : affectation réelle du lot (ou bâtiment de fondation), rang et travaux.
## Chaque site porte « Parcelle » (sol préparé ou bâtiment à son rang), « Echafaudage » pendant des
## travaux, « Panneau » sur un sol libre et « Borne » quand il appartient à l’anneau suivant. Seuls
## les enfants dont l’état change sont reconstruits : le reste de la cité ne bouge pas.
func _sync_site(point: Node3D, id: String) -> void:
	var building: String = lots.get(id, id if int(levels.get(id, 1)) > 0 else "")
	var work := construction_due.has(id)
	var rank := site_rank(id)
	var model_key := "%s|%d" % [building, rank]
	if point.get_meta("model_key", "") != model_key:
		var delivered := not work and not building.is_empty() and bool(point.get_meta("building_work", false))
		point.set_meta("model_key", model_key)
		point.set_meta("building", building)
		point.set_meta("rank", rank)
		var yaw := point.rotation.y
		if _unlocking and point.has_node("Parcelle"):
			# Le module se prépare hors de l’arbre, sous budget ; l’ancien reste à l’image jusque-là.
			var holder := Node3D.new()
			holder.name = "Parcelle"
			_queue_job("site:" + id, _parcel_steps(holder, building, rank, yaw),
				_install_parcel.bind(point, holder, delivered), holder)
		else:
			_drop_job("site:" + id)
			var holder := Node3D.new()
			holder.name = "Parcelle"
			_fill_parcel(holder, id, building, rank, yaw)
			_install_parcel(point, holder, delivered)
	var scaffold := "" if not work else ("chantier" if building.is_empty() else "amelioration")
	var scaffold_key := "%s|%s|%d" % [scaffold, building, rank]
	if point.get_meta("scaffold_key", "?") != scaffold_key:
		point.set_meta("scaffold_key", scaffold_key)
		point.set_meta("scaffold", scaffold)
		var old := point.get_node_or_null("Echafaudage")
		if old != null:
			point.remove_child(old)
			old.queue_free()
		if not scaffold.is_empty():
			var frame := Node3D.new()
			frame.name = "Echafaudage"
			if scaffold == "chantier":
				_scaffold(frame)
			else:
				_upgrade_scaffold(frame, id)
			_kit.bake(frame)
			point.add_child(frame)
		_invalidate_visibility()
	point.set_meta("building_work", work)


## Remplit le contenant d’une parcelle (hors de l’arbre si besoin) : sol préparé ou bâtiment au rang.
func _fill_parcel(holder: Node3D, _id: String, building: String, rank: int, yaw: float) -> void:
	for step: Callable in _parcel_steps(holder, building, rank, yaw):
		step.call()


## Étapes de construction d’une parcelle (lot 6 : un module lourd, comme l’Académie, se prépare en
## plusieurs images) : dessin puis cuisson.
func _parcel_steps(holder: Node3D, building: String, rank: int, yaw: float) -> Array[Callable]:
	if building.is_empty():
		return [func() -> void:
			_prepared_plot(holder)
			_kit.bake(holder)]
	rank = clampi(rank, 1, 5)
	if building == "academie":
		var details := Node3D.new()
		return [_architecture.academy.bind(holder), func() -> void:
			holder.add_child(details)
			_academy_trades.academy(details, rank),
			_architecture._bake.bind(details)]
	var family: String = SERVICE_DRESS.get(building, building)
	if Trades.FAMILIES.has(family):
		return [_draw_family.bind(holder, building, family, rank, yaw), _bake_family.bind(holder)]
	return [_build_site.bind(holder, building, rank, yaw)]


func _install_parcel(point: Node3D, holder: Node3D, delivered := false) -> void:
	var old := point.get_node_or_null("Parcelle")
	if old != null:
		for part in old.find_children("*", "MeshInstance3D", true, false):
			_magic.erase(part)
		point.remove_child(old)
		old.queue_free()
	point.add_child(holder)
	point.move_child(holder, 0)
	_invalidate_visibility()
	var id := String(point.name).trim_prefix("Site_")
	holder.visible = _site_accessible(id)
	if delivered and holder.visible:
		Rewards.building(self, holder, point.position, float(SITES[id]["size"]) * 0.72, screen_point)
	# Les ancrages d’animation du nouveau modèle seront relus par la couche des métiers.
	_ambience_dirty = true


## Les quatre états d’une adresse : verrouillée (borne de l’anneau suivant sur le pré, sinon rien),
## libre (sol préparé, cordeau et panneau), chantier (échafaudage) et bâtie (modèle à son rang).
func _show_site_state(point: Node3D, id: String, locked: bool) -> void:
	var building: String = point.get_meta("building", "")
	var work: bool = point.get_meta("building_work", false)
	point.visible = true
	var parcel := point.get_node_or_null("Parcelle") as Node3D
	if parcel != null:
		parcel.visible = not locked
	var frame := point.get_node_or_null("Echafaudage") as Node3D
	if frame != null:
		frame.visible = not locked
	var sign_wanted := not locked and building.is_empty() and not work
	var signpost := point.get_node_or_null("Panneau") as Node3D
	if sign_wanted and signpost == null:
		signpost = _signpost(point)
	if signpost != null:
		signpost.visible = sign_wanted
	var marker_wanted := locked and _next_frontier(id)
	var borne := point.get_node_or_null("Borne") as Node3D
	if marker_wanted and borne == null:
		borne = _borne(point)
	if borne != null:
		borne.visible = marker_wanted
	point.set_meta("state", "verrouillee" if locked else ("chantier" if work else ("libre" if building.is_empty() else "batie")))


## État affiché d’une adresse : « verrouillee », « libre », « chantier » ou « batie ».
func site_state(id: String) -> String:
	return String((_settlement[id] as Node3D).get_meta("state", ""))


## Préparations en attente (modules d’un anneau qui s’ouvre).
func pending_builds() -> int:
	return _jobs.size()


## orphan : le module en préparation hors de l’arbre, libéré si une préparation plus récente le remplace.
func _queue_job(key: String, steps: Array, finish: Callable, orphan: Node3D) -> void:
	_drop_job(key)
	_jobs[key] = {"steps": steps, "next": 0, "finish": finish, "orphan": orphan}


func _drop_job(key: String) -> void:
	if not _jobs.has(key):
		return
	var orphan: Node3D = _jobs[key]["orphan"]
	# Une étape peut tenir la liste qui la contient (cuisson par secteurs) : la vider rompt ce cycle.
	(_jobs[key]["steps"] as Array).clear()
	_jobs.erase(key)
	if is_instance_valid(orphan) and not orphan.is_inside_tree():
		for part in orphan.find_children("*", "MeshInstance3D", true, false):
			_magic.erase(part)
		orphan.free()


## Avance les préparations sous le budget de l’image (au moins une étape par image).
func _advance_jobs(budget: int) -> void:
	var started := Time.get_ticks_usec()
	var ran := false
	while not _jobs.is_empty():
		if ran and Time.get_ticks_usec() - started > budget:
			return
		var key: String = _jobs.keys()[0]
		var job: Dictionary = _jobs[key]
		var steps: Array = job["steps"]
		if int(job["next"]) < steps.size():
			var lap := Time.get_ticks_usec()
			(steps[int(job["next"])] as Callable).call()
			_lap("préparation · " + key.get_slice(":", 0), lap)
			job["next"] = int(job["next"]) + 1
			ran = true
		if int(job["next"]) >= steps.size():
			_jobs.erase(key)
			steps.clear()
			(job["finish"] as Callable).call()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for key: String in _jobs.keys():
			_drop_job(key)
		if not _shift.is_empty():
			for work: Dictionary in (_shift.get("pending", {}) as Dictionary).values():
				var group: Node3D = work["group"]
				if is_instance_valid(group) and not group.is_inside_tree():
					group.free()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		# Arrière-plan : l’ambiance s’arrête, plus aucune mise à jour jusqu’au retour.
		_in_foreground = false
		if _life != null:
			sample_ambience()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_in_foreground = true
		climate.next_read = 0


## Avance les préparations en attente pendant budget_usec au plus (écran de chargement).
func advance_builds(budget_usec: int) -> void:
	_advance_jobs(budget_usec)


## Termine sur-le-champ les préparations en attente.
func flush_builds() -> void:
	while not _jobs.is_empty():
		_advance_jobs(1 << 30)


## Rang du modèle posé sur un site (1 à 5) : niveau du bâtiment de fondation ou du lot occupé.
func site_rank(id: String) -> int:
	var level: int = int(lot_levels.get(id, 1)) if lots.has(id) else int(levels.get(id, 1))
	return clampi(level, 1, 5)


## Sol préparé à l’emprise de la parcelle (2,37 × 1,96) : piquets aux angles, cordeau, sillons.
## Kit de chantier de ville/parcelles.gd (état « À construire » de maquettes/quatre-etats.png).
func _prepared_plot(root: Node3D) -> void:
	_box(root, Vector3(0, -0.013, 0), Vector3(2.40, 0.112, 1.90), "#a18e78")
	for x: float in [-1.12, 1.12]:
		for z: float in [-0.89, 0.89]:
			_box(root, Vector3(x, 0.13, z), Vector3(0.085, 0.29, 0.085), STAKE)
		_box(root, Vector3(x, 0.17, 0), Vector3(0.018, 0.021, 1.77), CORD)
	for z: float in [-0.89, 0.89]:
		_box(root, Vector3(0, 0.17, z), Vector3(2.24, 0.021, 0.018), CORD)
	for i in 4:
		_box(root, Vector3(-0.72 + i * 0.48, 0.048, -0.13), Vector3(0.13, 0.02, 1.04), "#98826a")


## Panneau « + » d’un sol libre : la face gravée regarde la caméra, même sur la rive opposée.
func _signpost(point: Node3D) -> Node3D:
	var signpost := Node3D.new()
	signpost.name = "Panneau"
	signpost.position = Vector3(0.78, 0, 0.72)
	signpost.rotation.y = -point.rotation.y + 0.36
	_box(signpost, Vector3.UP * 0.23, Vector3(0.080, 0.46, 0.075), STAKE)
	_box(signpost, Vector3.UP * 0.46, Vector3(0.49, 0.35, 0.078), "#785e47")
	_box(signpost, Vector3(0, 0.46, 0.043), Vector3(0.39, 0.27, 0.016), "#dcc298")
	for dims: Vector3 in [Vector3(0.17, 0.040, 0.015), Vector3(0.040, 0.17, 0.015)]:
		_box(signpost, Vector3(0, 0.46, 0.055), dims, "#485852")
	_kit.bake(signpost)
	point.add_child(signpost)
	_invalidate_visibility()
	return signpost


## Borne du prochain niveau : un piquet et un petit panneau de bois plantés dans le pré, tournés vers la
## caméra. Discrète : ni pierre, ni laiton, ni lueur ; la fiche du site donne le niveau requis.
func _borne(point: Node3D) -> Node3D:
	var borne := Node3D.new()
	borne.name = "Borne"
	borne.rotation.y = -point.rotation.y + 0.36
	_box(borne, Vector3.UP * 0.22, Vector3(0.055, 0.44, 0.055), STAKE)
	_box(borne, Vector3(0, 0.37, 0.034), Vector3(0.30, 0.17, 0.03), BOARD_EDGE)
	_box(borne, Vector3(0, 0.37, 0.05), Vector3(0.25, 0.125, 0.008), BOARD)
	_kit.bake(borne)
	point.add_child(borne)
	_invalidate_visibility()
	return borne


## Chantier d’un bâtiment neuf : socle, échafaudage contreventé, platelages, échelle et bois livré.
func _scaffold(root: Node3D) -> void:
	_box(root, Vector3(0, 0.15, -0.08), Vector3(1.65, 0.23, 1.17), "#b6a48c")
	for x: float in [-0.92, 0.92]:
		for z: float in [-0.61, 0.61]:
			_box(root, Vector3(x, 0.69, z), Vector3(0.09, 1.36, 0.09), STAKE)
		_box(root, Vector3(x, 1.02, 0), Vector3(0.27, 0.076, 1.44), "#bb966d")
	for z: float in [-0.61, 0.61]:
		_box(root, Vector3(0, 1.22, z), Vector3(1.94, 0.075, 0.075), STAKE)
		_box(root, Vector3(0, 0.72, z), Vector3(2.09, 0.075, 0.075), "#a78361").rotation.z = 0.50
	for i in 3:
		_box(root, Vector3(-0.58, 0.22 + i * 0.085, 0.81), Vector3(0.73, 0.078, 0.15), "#bc9874")
	_ladder(root, Vector3(0.5, 0.53, 0.77), 1.20)


## Amélioration en cours : un échafaudage contre la façade sur rue, à la hauteur du modèle, qui
## laisse voir le bâtiment au rang qu’il occupe encore.
func _upgrade_scaffold(root: Node3D, id: String) -> void:
	var plot: Vector2 = SITES[id]["footprint"]
	var academy := id == "academie"
	var half := plot.x * 0.5 - (0.30 if academy else 0.10)
	var front := plot.y * 0.5 + (0.05 if academy else -0.02)
	var height := 2.6 if academy else 1.15 + 0.12 * site_rank(id)
	var posts := 4 if academy else 3
	for i in posts:
		var x := lerpf(-half, half, float(i) / float(posts - 1))
		for z: float in [front, front - 0.34]:
			_box(root, Vector3(x, height * 0.5, z), Vector3(0.07, height, 0.07), STAKE)
	for level: float in [0.42, 0.78]:
		_box(root, Vector3(0, height * level, front - 0.17), Vector3(half * 2.0 + 0.2, 0.06, 0.40), "#bb966d")
		_box(root, Vector3(0, height * level + 0.24, front), Vector3(half * 2.0 + 0.1, 0.05, 0.05), "#a78361")
	var brace := _box(root, Vector3(0, height * 0.6, front + 0.02), Vector3(half * 2.0, 0.05, 0.05), "#a78361")
	brace.rotation.z = atan2(height * 0.55, half * 2.0)
	_ladder(root, Vector3(half * 0.45, height * 0.24, front + 0.12), height * 0.5)
	for i in 3:
		_box(root, Vector3(-half * 0.55, 0.06 + i * 0.075, front + 0.30), Vector3(0.62, 0.07, 0.14), "#bc9874")


func _ladder(root: Node3D, at: Vector3, length: float) -> void:
	var ladder := Node3D.new()
	ladder.position = at
	ladder.rotation.x = -0.24
	root.add_child(ladder)
	for x: float in [-0.12, 0.12]:
		_box(ladder, Vector3(x, 0, 0), Vector3(0.043, length, 0.048), "#ceb089")
	var rungs := maxi(3, roundi(length / 0.24))
	for i in rungs:
		_box(ladder, Vector3(0, -length * 0.36 + i * length * 0.72 / float(rungs - 1), 0), Vector3(0.25, 0.042, 0.048), STAKE)


func _site_accessible(id: String) -> bool:
	return not lots.has(id) or bool(lot_access.get(id, false))


func _next_frontier(id: String) -> bool:
	return int(lot_requirements.get(id, 99)) == int(levels.get("academie", 1)) + 1


## Rang de cité dont la campagne s’efface : le niveau de l’Académie, ou le rang d’un lot ouvert en
## avance (ancienne partie).
func countryside_rank() -> int:
	var rank := academy_level()
	for id: String in lot_access:
		if bool(lot_access[id]) and Layout.SITES.has(id):
			rank = maxi(rank, int(lot_requirements.get(id, Layout.SITES[id]["rank"])))
	return clampi(rank, 1, 5)


## Campagne autour de la cité (city_countryside.gd) : haies, bosquets et chemins que la ville atteint
## s’effacent, et les prés du sol s’arrêtent à son emprise. Pendant un passage d’âge, l’onde partie de
## l’Académie les emporte à mesure (_advance_countryside) ; sinon, l’effet est immédiat.
func _sync_countryside() -> void:
	var rank := countryside_rank()
	if rank == _country_rank:
		return
	var previous := _country_rank
	_country_rank = rank
	_capital_fields.configure(rank)
	if not _shift.is_empty() and previous > 0 and rank > previous:
		var fields: Array = []
		for group: Node3D in _countryside.get_children():
			if int(group.get_meta(&"rank")) <= rank and group.visible:
				fields.append(group)
		_shift["fields"] = fields
		_shift["edge_from"] = Countryside.edge(previous)
		_shift["edge_to"] = Countryside.edge(rank)
		return
	_apply_countryside()


func _apply_countryside() -> void:
	for group: Node3D in _countryside.get_children():
		group.scale = Vector3.ONE
		group.visible = int(group.get_meta(&"rank")) > _country_rank
	_ground_material.set_shader_parameter("city_edge", Countryside.edge(_country_rank))


## Passage d’âge : l’onde couche les haies et bosquets qu’elle atteint, et les prés reculent devant la ville.
func _advance_countryside(wave: float) -> void:
	if not _shift.has("edge_to"):
		return
	var from: PackedFloat32Array = _shift["edge_from"]
	var to: PackedFloat32Array = _shift["edge_to"]
	var shown := PackedFloat32Array()
	shown.resize(from.size())
	for i in from.size():
		shown[i] = clampf(wave, from[i], to[i])
	_ground_material.set_shader_parameter("city_edge", shown)
	var fields: Array = _shift["fields"]
	for group: Node3D in fields.duplicate():
		if float(group.get_meta(&"reach")) > wave:
			continue
		fields.erase(group)
		var sink := group.create_tween()
		sink.tween_property(group, "scale:y", 0.03, 0.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		sink.tween_callback(group.hide)
		_shift["tweens"].append(sink)


## Groupes de campagne (« Champs_<rang>_<x>_<z> ») : haies, bosquets et chemins de terre.
func countryside() -> Node3D:
	return _countryside


func _sync_palette(force := false) -> void:
	var weather_changed := climate.read_clock()
	var level := clampi(int(levels.get("academie", 1)), 1, Palette.LEVELS.size()) - 1
	var with_weather: bool = Ui.Motion.preferences.weather
	if not force and not weather_changed and level == _palette_level and climate.weather_enabled == with_weather:
		return
	var animate := not force and _palette_level >= 0 and Ui.Motion.has_movement()
	_palette_level = level
	climate.weather_enabled = with_weather
	var colors := climate.palette(self, Palette.LEVELS[level])
	_capital_fields.weather(climate.snow, climate.autumn, climate.summer, climate.night)
	if _life != null:
		_life.set_weather(climate.rain > 0.5, climate.snow > 0.5)
	if weather_changed:
		_visibility_pending = true
	climate.sample(self, ambience_allowed() and (not _overview() or _crops.enabled))
	var leaf: Color = colors["leaf"]
	var leaf_highlight: Color = colors["leaf_highlight"]
	var properties := [
		[_ground_material, "shader_parameter/soil_color", colors["soil"]],
		[_ground_material, "shader_parameter/grass_color", colors["grass"]],
		[_lane_material, "albedo_color", (colors["soil"] as Color).lerp(Palette.LANE_DIRT, 0.72)],
		[_atmosphere, "ambient_light_color", colors["ambient"]],
		[_sun, "light_color", colors["sun"]],
		[_sun, "light_energy", colors["energy"]],
		[_material(Architecture.SLATE, false), "albedo_color", colors["roof"]],
		[_material(Architecture.SLATE_EDGE, false), "albedo_color", colors["roof_trim"]],
		[_material(LEAF_DARK, false), "albedo_color", leaf],
		[_material(LEAF_LIGHT, false), "albedo_color", leaf_highlight],
		[_material(LEAF_MID, false), "albedo_color", leaf.lerp(leaf_highlight, 0.44)],
	]
	if _palette_transition != null:
		_palette_transition.kill()
	if animate:
		_palette_transition = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for property in properties:
		if animate:
			_palette_transition.tween_property(property[0], property[1], property[2], 0.95)
		else:
			property[0].set_indexed(property[1], property[2])


func academy_level() -> int:
	return clampi(int(levels.get("academie", 1)), 1, LEVEL_ZOOM.size())


## Sites dont la porte est ouverte : l’Académie, les bâtiments de fondation et les lots accessibles.
func accessible_sites() -> Array[String]:
	var open: Array[String] = []
	for id in SITES:
		if _site_accessible(id):
			open.append(id)
	return open


func _trader_open() -> bool:
	return int(levels.get("atelier", 1)) > 0


## Reconstruit chaussées, bordures et seuils quand le tracé ouvert change, et le décor des quartiers
## quand le rang de l’Académie change. Une ancienne partie garde sa desserte vers tout lot occupé.
func _sync_network() -> void:
	var level := academy_level()
	var doors := accessible_sites()
	var key := "%d|%s|%s" % [level, ",".join(doors), _trader_open()]
	if key == _network_key:
		return
	_network_key = key
	open_streets = Layout.open_streets(level, doors)
	var network := Node3D.new()
	network.name = "Reseau"
	var paving := Node3D.new()
	paving.name = "Chaussee"
	network.add_child(paving)
	var masonry := Node3D.new()
	masonry.name = "Maconnerie"
	network.add_child(masonry)
	var thresholds: Array[Vector3] = []
	var slabs: Array[String] = []
	for id in doors:
		thresholds.append(Layout.threshold(id))
		if id != "academie":
			slabs.append(id)
	if _trader_open():
		thresholds.append(Layout.TRADER_THRESHOLD)
	var steps: Array[Callable] = [func() -> void:
		for id in slabs:
			_streets.threshold_slab(masonry, id)]
	steps.append_array(_streets.road_network_steps(paving, masonry, open_streets.duplicate(), level, thresholds))
	steps.append(Streets.bake_sectors.bind(paving))
	# Bordures, seuils, réverbères et mobilier : cuits au kit partagé (une surface par matériau et par secteur).
	_kit.bake_sectors_into(steps, masonry)
	if (_unlocking and _network != null) or progressive_build:
		# Le réseau du nouvel anneau se prépare hors de l’arbre, sur plusieurs images ; l’ancien reste
		# à l’image le temps de la préparation.
		_queue_job("reseau", steps, _install_network.bind(network), network)
	else:
		_drop_job("reseau")
		# Une étape peut en ajouter d’autres à la suite (cuisson par secteurs) : boucle sur l’indice.
		var next := 0
		while next < steps.size():
			steps[next].call()
			next += 1
		steps.clear()
		_install_network(network)
	var district_key := "%d|%s" % [level, ",".join(Layout.spur_streets(level, doors))]
	if district_key == _district_key:
		return
	var previous := _district_level
	_district_key = district_key
	_district_level = level
	_complete_shift()
	# Le passage d’âge ne se joue qu’en jeu, quand l’Académie monte d’un rang sous les yeux du joueur :
	# jamais au chargement (première pose) ni quand la cité est cachée.
	if previous > 0 and level > previous and is_inside_tree() and is_visible_in_tree():
		_begin_age_shift(previous, level)
		return
	_streets.set_ground(level)
	if _district != null:
		_field.remove_child(_district)
		_district.queue_free()
	_district = Node3D.new()
	_district.name = "Quartiers"
	_field.add_child(_district)
	var cells := _district_cells(level)
	for cell: Vector2i in cells:
		if progressive_build:
			# Démarrage : chaque case se cuit dans la file des préparations, que l’écran de chargement avance.
			var group := _cell_group(cell)
			_queue_job("quartier:%d:%d" % [cell.x, cell.y], _cell_steps(group, cells[cell]),
				_install_cell.bind(_district, group), group)
		else:
			_bake_cell(_district, cell, cells[cell])
	_invalidate_visibility()


func _install_cell(district: Node3D, group: Node3D) -> void:
	if is_instance_valid(district) and district.is_inside_tree():
		district.add_child(group)
		_invalidate_visibility()
	else:
		group.free()


func _install_network(network: Node3D) -> void:
	if _network != null:
		_field.remove_child(_network)
		_network.queue_free()
	_network = network
	_field.add_child(_network)
	_invalidate_visibility()


## Âge affiché de la ville (1 hameau … 5 cité).
func city_age() -> int:
	return Ages.age_of(_district_level)


func age_transition_active() -> bool:
	return not _shift.is_empty()


## Pièces du décor du niveau, rangées par case de cuisson (case de leur ancre) : {case: [Callable]}.
func _district_cells(level: int, streets: Array[String] = open_streets) -> Dictionary:
	_quarters.select(level, streets)
	var cells := {}
	for item: Dictionary in _quarters.items():
		var at: Vector2 = item["at"]
		var cell := Vector2i(floori(at.x / Kit.SECTOR_SIZE), floori(at.y / Kit.SECTOR_SIZE))
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(item["build"])
	return cells


## Pose et cuit une case : une maison, une cour ou un pan d’enceinte reste entier dans sa case, si
## bien que la case bascule d’un bloc pendant le passage d’âge. Une instance opaque et une de vitrages.
func _bake_cell(district: Node3D, cell: Vector2i, builders: Array) -> Node3D:
	var group := _cell_group(cell)
	for step: Callable in _cell_steps(group, builders):
		step.call()
	district.add_child(group)
	return group


func _cell_group(cell: Vector2i) -> Node3D:
	var group := Node3D.new()
	group.name = "Secteur_%d_%d" % [cell.x, cell.y]
	return group


## Lot 6 : étapes de construction d’une case, hors de l’arbre — une par pièce du décor (dessin, puis
## versement dans la cuisson), puis l’émission des maillages. Une étape coûte quelques millisecondes :
## le passage d’âge en enchaîne autant que le budget de l’image le permet.
func _cell_steps(group: Node3D, builders: Array) -> Array[Callable]:
	var bake := _kit.bake_begin()
	var steps: Array[Callable] = []
	for build: Callable in builders:
		steps.append(func() -> void:
			var lap := Time.get_ticks_usec()
			var holder := Node3D.new()
			build.call(holder)
			lap = _lap("quartiers · dessin", lap)
			_kit.bake_part(bake, holder, group)
			_lap("quartiers · cuisson", lap))
	steps.append(func() -> void:
		var lap := Time.get_ticks_usec()
		_kit.bake_end(bake, group)
		_lap("quartiers · cuisson", lap))
	return steps


static func _cell_reach(cell: Vector2i) -> float:
	var center := (Vector2(cell) + Vector2(0.5, 0.5)) * Kit.SECTOR_SIZE
	return center.distance_to(Vector2(Layout.ACADEMY.x, Layout.ACADEMY.z))


## Ouvre le passage d’âge : le nouveau décor se construit par cases, hors du chemin de synchronisation,
## pendant que la caméra recule ; puis chaque case bascule quand l’onde partie de l’Académie l’atteint.
## Mouvement réduit : pas de caméra ni d’onde, un simple fondu quand tout est prêt.
## Lot 3 : le choix des pièces du nouvel âge (15 à 60 ms) se fait à l’image suivante, hors de l’image
## de transition (_prepare_shift).
func _begin_age_shift(from: int, to: int) -> void:
	if camera_director.is_null() and Ages.age_of(to) > Ages.age_of(from) and _in_foreground \
			and climate.confirm_age(Ages.age_of(to)):
		_sync_palette(true)
		festival.celebrate(climate.night > 0.25, ambience_allowed())
		var sound := get_node_or_null("/root/AudioDirector")
		if sound != null:
			sound.play_effect("carillon")
		age_ribbon = Rewards.Ribbon.new()
		var roman: String = ["I", "II", "III", "IV", "V"][Ages.age_of(to) - 1]
		age_ribbon.show_reward(self, "ÂGE " + roman, Ages.title(to), Rewards.Fiche.ACADEMY, view_area)
	var reach := 1.0
	var old_groups := {}
	for group: Node in _district.get_children():
		old_groups[String(group.name)] = group
		var parts := String(group.name).split("_")
		if parts.size() == 3:
			reach = maxf(reach, _cell_reach(Vector2i(int(parts[1]), int(parts[2]))))
	var next_district := Node3D.new()
	next_district.name = "QuartiersSuivants"
	_field.add_child(next_district)
	# Lot 6 : pendant le passage d’âge, tout le décor reste complet et affiché (la caméra recule).
	_visibility.suspend()
	var moving := Ui.Motion.has_movement() and not Ui.Motion.power_saving()
	var move_camera := moving and not _camera_held_by_guide()
	_shift = {"from": Ages.age_of(from), "to": Ages.age_of(to), "time": 0.0, "cells": {}, "order": [],
		"built": {}, "swapped": {}, "old_groups": old_groups, "reach": reach,
		"next": next_district, "moving": moving, "camera": move_camera, "zoom": camera.size, "fading": false, "tweens": [],
		"level": to, "streets": open_streets.duplicate(), "prepared": false, "pending": {},
		"frame": Engine.get_process_frames()}
	if moving:
		_streets.set_ground(to, from, 0.0)
	else:
		_streets.set_ground(from)


## Choisit les pièces du nouvel âge et l’ordre de l’onde (une fois par passage).
func _prepare_shift() -> void:
	if _shift.get("prepared", true):
		return
	var cells := _district_cells(int(_shift["level"]), _shift["streets"])
	var order: Array = cells.keys()
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _cell_reach(a) < _cell_reach(b))
	var reach: float = _shift["reach"]
	for cell: Vector2i in order:
		reach = maxf(reach, _cell_reach(cell))
	_shift["cells"] = cells
	_shift["order"] = order
	_shift["reach"] = reach + Kit.SECTOR_SIZE
	_shift["prepared"] = true


func _build_shift_cell(cell: Vector2i) -> void:
	while not _shift["built"].has(cell):
		_shift_cell_step(cell)


## Fait avancer d’une étape la construction d’une case du nouvel âge (hors de l’arbre jusqu’au bout).
func _shift_cell_step(cell: Vector2i) -> void:
	var pending: Dictionary = _shift["pending"]
	if not pending.has(cell):
		var group := _cell_group(cell)
		pending[cell] = {"group": group, "steps": _cell_steps(group, _shift["cells"][cell]), "next": 0}
	var work: Dictionary = pending[cell]
	var steps: Array[Callable] = work["steps"]
	(steps[int(work["next"])] as Callable).call()
	work["next"] = int(work["next"]) + 1
	if int(work["next"]) >= steps.size():
		pending.erase(cell)
		var group: Node3D = work["group"]
		group.visible = false
		(_shift["next"] as Node3D).add_child(group)
		_shift["built"][cell] = group


## Bascule une case : l’ancienne s’affaisse et disparaît, la nouvelle sort de terre.
func _swap_cell(cell: Vector2i, animate: bool) -> void:
	if not _shift["built"].has(cell):
		_build_shift_cell(cell)
	_shift["swapped"][cell] = true
	var name := "Secteur_%d_%d" % [cell.x, cell.y]
	var old_groups: Dictionary = _shift["old_groups"]
	var group: Node3D = _shift["built"][cell]
	group.visible = true
	var replaced := old_groups.has(name)
	if replaced:
		var old: Node3D = old_groups[name]
		old_groups.erase(name)
		if animate:
			var sink := old.create_tween()
			sink.tween_property(old, "scale:y", 0.03, 0.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			sink.tween_callback(old.hide)
		else:
			old.hide()
	if animate:
		group.scale.y = 0.03
		var rise := group.create_tween()
		rise.tween_property(group, "scale:y", 1.0, 0.38).set_delay(0.08 if replaced else 0.0) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		_shift["tweens"].append(rise)


func _advance_age_shift(delta: float, budget := BUILD_BUDGET) -> void:
	if not is_visible_in_tree() or not RenderingServer.render_loop_enabled:
		complete_age_transition()
		return
	if not _shift["prepared"]:
		if Engine.get_process_frames() <= int(_shift.get("frame", -1)):
			# Le choix des pièces attend l’image suivante : l’image de synchronisation reste légère.
			return
		var lap := Time.get_ticks_usec()
		_shift["time"] = float(_shift["time"]) + delta
		_prepare_shift()
		_lap("passage d’âge · choix des pièces", lap)
		return
	var built: Dictionary = _shift["built"]
	var order: Array = _shift["order"]
	# Lot 6 : les cases se construisent pièce par pièce sous le budget de l’image (au moins une étape),
	# dans l’ordre de l’onde.
	var started := Time.get_ticks_usec()
	var ran := false
	for cell: Vector2i in order:
		while not built.has(cell):
			if ran and Time.get_ticks_usec() - started > budget:
				break
			var lap := Time.get_ticks_usec()
			_shift_cell_step(cell)
			_lap("passage d’âge · cases", lap)
			ran = true
		if not built.has(cell):
			break
	_shift["time"] = _gated_shift_time(float(_shift["time"]) + delta)
	var time: float = _shift["time"]
	if not _shift["moving"]:
		if built.size() == order.size() and not _shift["fading"]:
			_fade_age_shift()
		return
	var wave := clampf((time - WAVE_START) / WAVE_SPAN, 0.0, 1.0) * float(_shift["reach"])
	_streets.set_ground(_shift["to"], _shift["from"], wave)
	_advance_countryside(wave)
	for cell: Vector2i in order:
		if not _shift["swapped"].has(cell) and _cell_reach(cell) <= wave:
			_swap_cell(cell, true)
	# Cases de l’ancien décor sans successeur (aucune aujourd’hui : la cité ne fait que grandir).
	for name: String in (_shift["old_groups"] as Dictionary).keys():
		var parts := name.split("_")
		if parts.size() == 3 and _cell_reach(Vector2i(int(parts[1]), int(parts[2]))) <= wave:
			(_shift["old_groups"][name] as Node3D).hide()
			_shift["old_groups"].erase(name)
	if _shift["camera"]:
		var zoom: float = _shift["zoom"]
		var away := minf(zoom * RECOIL, max_zoom())
		var amount := 0.0
		if time < RECOIL_IN:
			amount = Tween.interpolate_value(0.0, 1.0, time, RECOIL_IN, Tween.TRANS_CUBIC, Tween.EASE_OUT)
		elif time < RECOIL_OUT:
			amount = 1.0
		else:
			amount = Tween.interpolate_value(1.0, -1.0, minf(time - RECOIL_OUT, AGE_SHIFT - RECOIL_OUT),
				AGE_SHIFT - RECOIL_OUT, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
		camera.size = lerpf(zoom, away, amount)
		_place_camera()
	if time >= AGE_SHIFT and _shift["swapped"].size() == order.size():
		_finish_age_shift()


## Temps du passage d’âge, retenu tant que l’onde atteindrait une case encore en préparation : la caméra
## marque une pause plutôt que de construire la case d’un bloc dans l’image (aucun gel).
func _gated_shift_time(wanted: float) -> float:
	if not _shift["moving"]:
		return wanted
	var reach: float = _shift["reach"]
	for cell: Vector2i in _shift["order"]:
		if _shift["built"].has(cell) or _shift["swapped"].has(cell):
			continue
		var limit := WAVE_START + clampf(_cell_reach(cell) / reach, 0.0, 1.0) * WAVE_SPAN - 0.001
		return minf(wanted, maxf(float(_shift["time"]), limit))
	return wanted


## Mouvement réduit : un voile bref couvre la bascule de tout le décor, puis se lève.
func _fade_age_shift() -> void:
	_shift["fading"] = true
	var veil := ColorRect.new()
	veil.name = "VoilePassage"
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.color = Color("#1b2236")
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.modulate.a = 0.0
	add_child(veil)
	# Juste au-dessus de la vue 3D, sous les repères des sites.
	move_child(veil, 1)
	_shift["veil"] = veil
	var fade := veil.create_tween()
	fade.tween_property(veil, "modulate:a", 0.6, 0.16)
	fade.tween_callback(func() -> void:
		if _shift.get("veil") != veil:
			return
		for cell: Vector2i in _shift["order"]:
			_swap_cell(cell, false)
		_streets.set_ground(_shift["to"])
		_apply_countryside())
	fade.tween_property(veil, "modulate:a", 0.0, 0.32)
	fade.tween_callback(func() -> void:
		if _shift.get("veil") == veil:
			_finish_age_shift())


## Termine sur-le-champ un passage d’âge en cours et les préparations de l’anneau ouvert (cité cachée,
## capture, contrôles).
func complete_age_transition() -> void:
	flush_builds()
	_complete_shift()


func _complete_shift() -> void:
	if _shift.is_empty():
		return
	_prepare_shift()
	for cell: Vector2i in _shift["order"]:
		if not _shift["swapped"].has(cell):
			_swap_cell(cell, false)
	_finish_age_shift()


func _finish_age_shift() -> void:
	for rise: Tween in _shift["tweens"]:
		if rise.is_valid():
			rise.kill()
	var next_district: Node3D = _shift["next"]
	for group: Node in next_district.get_children():
		var cell := group as Node3D
		cell.visible = true
		cell.scale = Vector3.ONE
	if _district != null:
		_field.remove_child(_district)
		_district.queue_free()
	_district = next_district
	_district.name = "Quartiers"
	_streets.set_ground(_shift["to"])
	if _shift["camera"]:
		_shift["camera"] = false
		camera.size = clampf(float(_shift["zoom"]), MIN_ZOOM, max_zoom())
		_place_camera()
	if _shift.has("veil"):
		var veil: ColorRect = _shift["veil"]
		if is_instance_valid(veil):
			veil.queue_free()
	_shift = {}
	_apply_countryside()
	_visibility.resume()
	_visibility_pending = true


func _light_scene() -> void:
	var stage_environment := WorldEnvironment.new()
	_atmosphere = Environment.new()
	_atmosphere.background_mode = Environment.BG_SKY
	_atmosphere.sky = preload("res://assets/ville/ciel_soir.tres").duplicate(true)
	_atmosphere.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_atmosphere.ambient_light_energy = 0.62
	_atmosphere.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	stage_environment.environment = _atmosphere
	_field.add_child(stage_environment)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-37, -52, 0)
	_sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_sun.shadow_enabled = true
	_sun.shadow_opacity = 0.83
	_sun.shadow_blur = 1.35
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 37.0
	_field.add_child(_sun)
	camera = Camera3D.new()
	camera.name = "CameraVille"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = DEFAULT_ZOOM
	camera.far = 160.0
	# Les accessoires de répétition de la fête ne se montrent qu’à son viewport hors écran.
	camera.cull_mask &= ~Festival.REHEARSAL_LAYER
	_field.add_child(camera)
	camera.make_current()
	_place_camera()


func _place_camera() -> void:
	var distance := _orient_camera(_offset, camera.size)
	var width := visible_width()
	_apply_visibility()
	_sun.directional_shadow_max_distance = distance + width
	# Les vitrages lointains gagnent en éclat quand la vue recule vers le plan.
	Kit.MATERIALS[Kit.VITRAGE].set_shader_parameter("far_glow", smoothstep(14.0, 60.0, width))
	_place_markers()
	framing_changed.emit()


## Lot 6 : distance de détail, ombres du soleil et rejet hors champ pour le cadrage courant.
func _apply_visibility() -> void:
	if _visibility == null:
		_sun.shadow_enabled = visible_width() < Visibility.MAP_IN
		return
	if not camera.is_inside_tree():
		# Scène hors de l’arbre (mise de côté) : le rejet attend son retour.
		_visibility_pending = true
		return
	_visibility_pending = false
	# Le soleil est posé sans parent tourné : son repère local est celui de la scène.
	_visibility.apply(camera, visible_width(), camera.size, -_sun.basis.z)
	# Sur le plan, le soleil ne projette plus d’ombre (ni passe d’ombre ni lecture de l’atlas).
	_sun.shadow_enabled = _visibility.shadows


## La cité a changé : l’index des pièces sera refait et le rejet réappliqué à l’image suivante.
func _invalidate_visibility() -> void:
	if _visibility != null:
		_visibility.invalidate()
		_visibility_pending = true


## Distance de détail affichée (« rue », « moyenne » ou « plan »).
func detail_tier() -> String:
	return _visibility.tier_name()


func visibility() -> Visibility:
	return _visibility


## Appels de rendu estimés pour le cadrage courant (banc de mesure, tests sans pilote graphique).
func estimated_draw_calls() -> int:
	if _visibility == null or camera == null:
		return 0
	if _visibility_pending:
		_apply_visibility()
	return _visibility.estimated_draw_calls(camera)


## Oriente la caméra sur un centre et un zoom ; renvoie sa distance au sol visé.
func _orient_camera(center: Vector3, zoom: float) -> float:
	if camera_director.is_valid():
		return float(camera_director.call(camera))
	camera.size = zoom
	# Plongée d’environ 44° près des rues ; en reculant, la vue se redresse vers le plan.
	var width := visible_width()
	var map_weight := smoothstep(20.0, Layout.OVERVIEW_WIDTH, width)
	var axis := CAMERA_BEARING.normalized().lerp(MAP_BEARING.normalized(), map_weight).normalized()
	var distance := maxf(38.0, width * 2.35)
	var lift := 1.0 if sky_photo else 0.0
	if not sky_photo and _shift.get("camera", false) and festival.celebrating():
		var t: float = _shift["time"]
		lift = smoothstep(0.0, RECOIL_IN, t) * (1.0 - smoothstep(RECOIL_OUT, AGE_SHIFT, t))
	if lift > 0.005:
		var horizon := Vector3(0.34, 0.055 - sky_pitch, 1.0).normalized().rotated(Vector3.UP, sky_yaw)
		axis = axis.lerp(horizon, lift).normalized()
		var subject := center if sky_photo else Layout.ACADEMY
		center = center.lerp(subject + Vector3.UP * 3.8, lift)
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		camera.fov = lerpf(8.0, 51.0, lift)
		distance = zoom * 0.5 / tan(deg_to_rad(camera.fov) * 0.5)
	else:
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.position = center + axis * distance
	camera.look_at(center)
	camera.far = distance + 110.0
	return distance


func set_sky_photo(enabled: bool) -> void:
	sky_photo = enabled
	sky_yaw = 0.0
	sky_pitch = 0.0
	_place_camera()


func turn_sky_photo(drag: Vector2) -> void:
	sky_yaw = wrapf(sky_yaw - drag.x / maxf(size.x, 1.0) * 1.2, -PI, PI)
	sky_pitch = clampf(sky_pitch + drag.y / maxf(size.y, 1.0) * 0.9, -0.16, 0.37)
	_place_camera()


## Largeur de sol visible au centre de l’écran, en unités du château.
func visible_width() -> float:
	return camera.size * _frame_ratio()


## Zoom (hauteur visible) qui montre la largeur de sol demandée.
func zoom_for_width(width: float) -> float:
	return width / _frame_ratio()


func _frame_ratio() -> float:
	var frame := Vector2(_viewport.size) if _viewport != null and _viewport.size.y > 1 else Vector2(430, 932)
	return frame.x / frame.y


func max_zoom() -> float:
	return minf(zoom_limit, LEVEL_ZOOM[academy_level() - 1])


func is_camera_offset() -> bool:
	if camera == null:
		return false
	var home := _target(_home_intent())
	return _offset.distance_squared_to(home[0]) > 0.001 or not is_equal_approx(camera.size, home[1])


## Cadrage d’accueil immédiat (ouverture de la cité, double toucher, contrôles).
func reset_camera() -> void:
	_frame(_home_intent(), false)


## Retour au parvis de l’Académie par un trajet doux (double toucher sur un endroit vide de la cité) ;
## bref avec « Réduire les animations » (_glide).
func go_home() -> void:
	_frame(_home_intent(), true)


func camera_offset() -> Vector3:
	return _offset


## Cadrage manuel immédiat (retour d’un autre écran, contrôles) : le centre reste dans ses limites.
func set_camera_view(center: Vector3, zoom: float) -> void:
	_take_camera()
	_motion.stop()
	camera.size = clampf(zoom, MIN_ZOOM, max_zoom())
	_offset = Vector3(center.x, 0, center.z)
	_limit_pan()
	_place_camera()


## Le joueur (ou l’écran) reprend la caméra : le passage d’âge cesse de la piloter.
func _release_shift_camera() -> void:
	if not _shift.is_empty():
		_shift["camera"] = false


## Le geste ou l’écran reprend la main : le trajet s’arrête et le cadrage devient manuel.
func _take_camera() -> void:
	_release_shift_camera()
	Ui.Motion.cancel(self, &"_city_glide")
	_glide_target = []
	_intent = {}


## Cadre un site au centre de la zone visible ; il y reste quand le feuillet change de cran.
func focus_site(id: String) -> void:
	var zoom := minf(camera.size, DEFAULT_ZOOM)
	_frame({"kind": "site", "site": id, "point": SITES[id]["position"], "zoom": zoom}, false)


func guide_focus_site(id: String) -> void:
	var point: Vector3 = SITES[id]["position"] + Vector3.UP * float(SITES[id]["size"]) * 0.48
	var zoom := minf(camera.size, DEFAULT_ZOOM)
	_frame({"kind": "site", "site": id, "point": point, "zoom": zoom}, Ui.Motion.has_movement(), 0.34)


## Cadrage voulu en cours (parvis, plan, quartier ; vide pour un cadrage manuel).
func camera_intent(keep_site := false) -> Dictionary:
	return {} if not keep_site and _intent.get("kind", "") == "site" else _intent.duplicate()


## Retour sur la cité : un cadrage voulu est rejoué dans la zone visible du moment, un cadrage manuel
## retrouve exactement son centre et son zoom.
func restore_camera(center: Vector3, zoom: float, intent: Dictionary, keep_site := false) -> void:
	var site: bool = intent.get("kind", "") == "site"
	if intent.has("point") and (not site or (keep_site and intent.get("site") == selected)):
		_frame(intent, false)
	else:
		set_camera_view(center, zoom)


## Fige la caméra là où elle doit s’arrêter (trajet achevé, inertie coupée, centre dans ses limites),
## avant de quitter l’écran de la cité.
func settle_camera() -> void:
	if camera == null:
		return
	var target := _glide_target
	var intent := _intent
	Ui.Motion.cancel(self, &"_city_glide")
	_glide_target = []
	_motion.stop()
	if not target.is_empty():
		_offset = target[0]
		camera.size = target[1]
	_limit_pan()
	_place_camera()
	_intent = intent


# --- Lot 4 · zone visible, trajets, plan et quartiers -------------------------------------------------


## Zone de la cité dégagée du HUD, dans le repère de la scène : sous le bandeau, au-dessus du feuillet
## (à son cran) ou des onglets, dans les marges sûres. Sans le feuillet (with_sheet faux) : la cité telle
## qu’elle se cadre quand aucune fiche n’est ouverte.
func view_area(with_sheet := true) -> Rect2:
	var safe := SafeArea.bounds(size, safe_insets)
	if not view_area_source.is_valid():
		return safe
	var global: Rect2 = view_area_source.call(with_sheet)
	if global.size.x <= 0.0:
		return safe
	# Feuillet déployé presque plein écran : la zone peut se réduire à une bande, voire à son bord.
	var local := get_global_transform().affine_inverse() * global
	var top := clampf(local.position.y, safe.position.y, safe.end.y)
	var bottom := clampf(local.end.y, top, safe.end.y)
	var left := maxf(local.position.x, safe.position.x)
	return Rect2(left, top, maxf(0.0, minf(local.end.x, safe.end.x) - left), bottom - top)


## Zone visible retenue au dernier relevé (feuillet compris) : le site choisi s’y centre ; repères,
## étiquettes et liste de noms y restent.
func framing_area() -> Rect2:
	return _view_area if _area_known else SafeArea.bounds(size, safe_insets)


## Zone de la cité sans le feuillet : le parvis, le plan et les quartiers s’y centrent.
func city_area() -> Rect2:
	return _city_area if _area_known else SafeArea.bounds(size, safe_insets)


## Centre de la zone visible, feuillet compris.
func visible_center() -> Vector2:
	return framing_area().get_center()


## Position à l’écran (repère de la scène) d’un point de la cité.
func screen_point(point: Vector3) -> Vector2:
	if not _measurable():
		return size * 0.5
	return camera.unproject_position(point) * size / Vector2(_viewport.size).maxf(1.0)


## La scène a une taille : les projections de la caméra ont un sens.
func _measurable() -> bool:
	return camera != null and camera.is_inside_tree() and _viewport != null and _viewport.size.x >= 2 and _viewport.size.y >= 2 \
		and size.x >= 2.0 and size.y >= 2.0


## Centre de caméra qui place un point du sol en un point de l’écran (repère de la scène), au zoom donné.
func _offset_for(point: Vector3, zoom: float, screen: Vector2) -> Vector3:
	var ground := Vector3(point.x, 0, point.z)
	if not _measurable():
		return ground
	var saved_center := _offset
	var saved_zoom := camera.size
	_orient_camera(ground, zoom)
	var seen := _ground_point(screen)
	_orient_camera(saved_center, saved_zoom)
	return Vector3(ground.x * 2.0 - seen.x, 0, ground.z * 2.0 - seen.z)


func _home_intent() -> Dictionary:
	return {"kind": "home", "point": home_center, "zoom": home_zoom}


## Centre et zoom d’arrivée d’un cadrage voulu, dans les limites de la cité. Un site choisi se centre
## au-dessus du feuillet ; le parvis, le plan et les quartiers dans la cité sans feuillet.
func _target(intent: Dictionary) -> Array:
	var zoom := clampf(float(intent["zoom"]), MIN_ZOOM, max_zoom())
	var area := framing_area() if intent.get("kind", "") == "site" else city_area()
	var center := CityCamera.clamp_to(_offset_for(intent["point"], zoom, area.get_center()),
		_bounds(visible_width() * zoom / camera.size))
	return [center, zoom]


func _frame(intent: Dictionary, animate: bool, duration := GLIDE) -> void:
	# Le cadrage vise la zone du moment (fiche qui vient de se fermer, cran qui vient de changer).
	_read_areas()
	_city_changed = false
	var target := _target(intent)
	_glide(target[0], target[1], animate, duration)
	_intent = intent


## Relève les deux zones auprès de la coque ; vrai si l’une a changé depuis le dernier relevé.
func _read_areas() -> bool:
	if not view_area_source.is_valid() or not _measurable() or (view_area_source.call(true) as Rect2).size.x <= 0.0:
		return false
	var area := view_area(true)
	var city := view_area(false)
	if _area_known and area.is_equal_approx(_view_area) and city.is_equal_approx(_city_area):
		return false
	_city_changed = _city_changed or not city.is_equal_approx(_city_area)
	_view_area = area
	_city_area = city
	_area_known = true
	return true


## Trajet de caméra vers un centre et un zoom : immédiat, doux, ou bref en mouvement réduit.
func _glide(center: Vector3, zoom: float, animate: bool, duration := GLIDE) -> void:
	_take_camera()
	_motion.stop()
	close_choices()
	if not animate or not is_visible_in_tree():
		_offset = center
		_raw_offset = center
		camera.size = zoom
		_place_camera()
		return
	var from := _offset
	var from_zoom := camera.size
	_glide_target = [center, zoom]
	var span := duration if Ui.Motion.has_movement() else Ui.Motion.FADE_REDUCED
	Ui.Motion.Transition.run(self, &"_city_glide", span, func(t: float) -> void:
		_offset = from.lerp(center, t)
		_raw_offset = _offset
		camera.size = exp(lerpf(log(from_zoom), log(zoom), t))
		_place_camera(),
		func() -> void: _glide_target = [], Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)


func is_gliding() -> bool:
	return has_meta(&"_city_glide")


## La caméra est au repos : aucun doigt, aucun trajet, aucune inertie, centre dans ses limites.
func camera_idle() -> bool:
	return _touch_points.is_empty() and not _pressed and not is_gliding() and _motion.at_rest(_offset, _bounds())


## Vitesse d’inertie en cours (unités du château par seconde).
func camera_velocity() -> Vector3:
	return _motion.velocity


## Vue d’ensemble du territoire ouvert : la caméra a reculé presque autant que le rang le permet.
func is_plan_view() -> bool:
	return camera != null and camera_director.is_null() and camera.size >= max_zoom() * PLAN_SHARE - 0.01


## Vue d’ensemble par un trajet doux (captures, tests) ; le joueur y vient au pincement : l’écran Cité
## épuré n’a plus de bouton « Plan ».
func show_plan() -> void:
	var focus := _plan_focus(_open_limits())
	_frame({"kind": "plan", "point": Vector3(focus.x, 0, focus.y), "zoom": max_zoom()}, true)


## Relit la zone visible ; un changement (cran du feuillet, bandeau, rotation) sera traité au repos.
func _sync_view_area() -> void:
	var first := not _area_known
	if not _read_areas():
		return
	_area_pending = true
	_place_markers()
	if first:
		_apply_view_area(false)


## Rejoue le cadrage dans la nouvelle zone. Le site choisi passe en premier : s’il était cadré, ou si
## le feuillet le recouvre à son nouveau cran, il revient au centre de la zone dégagée. Sans site
## choisi, le cadrage voulu (parvis, plan, quartier) suit la cité sans feuillet (cartes, bandeau,
## rotation) ; ouvrir ou changer de cran une fiche ne le déplace pas. Un cadrage manuel ne bouge pas.
func _apply_view_area(animate := true) -> void:
	_area_pending = false
	var city_moved := _city_changed
	_city_changed = false
	if _camera_held_by_guide():
		return
	var area := framing_area()
	if SITES.has(selected):
		if area.size.y < MIN_VIEW_HEIGHT:
			return
		var site: Vector3 = SITES[selected]["position"] + Vector3.UP * float(SITES[selected]["size"]) * 0.3
		if _intent.get("site", "") == selected or not area.grow(-24.0).has_point(screen_point(site)):
			var zoom: float = _intent.get("zoom", camera.size) if _intent.get("site", "") == selected else camera.size
			_frame({"kind": "site", "site": selected, "point": SITES[selected]["position"], "zoom": zoom}, animate, RECENTER)
		return
	if _intent.has("point") and city_moved and city_area().size.y >= MIN_VIEW_HEIGHT:
		_frame(_intent, animate, RECENTER)


func _camera_held_by_guide() -> bool:
	return keep_camera_still.is_valid() and keep_camera_still.call()


## Limites du territoire ouvert : îlots du rang, dessertes ponctuelles, lots accessibles et bornes du
## prochain palier, élargis d’un peu de campagne (mises en cache par état d’ouverture).
func _open_limits() -> Rect2:
	var doors := accessible_sites()
	var key := "%d|%s" % [academy_level(), ",".join(doors)]
	if key != _limits_key:
		var bounds := Layout.open_bounds(academy_level(), doors)
		for id in SITES:
			if not _site_accessible(id) and _next_frontier(id):
				bounds = bounds.merge(Layout.footprint(id))
		_limits = bounds.grow(COUNTRYSIDE_MARGIN)
		_limits_key = key
	return _limits


## Point visé par le plan : le centre du plan complet au dernier rang, sinon celui du territoire ouvert.
func _plan_focus(open: Rect2) -> Vector2:
	if academy_level() >= LEVEL_ZOOM.size():
		return Vector2(Layout.OVERVIEW_CENTER.x, Layout.OVERVIEW_CENTER.z)
	return open.get_center()


## Limites du centre de la caméra à une largeur de vue : le territoire ouvert près des rues ; en
## vue générale, elles se resserrent autour du centre du plan (ville/prototype.gd, _center_bounds).
func _bounds(width := -1.0) -> Rect2:
	if width < 0.0:
		width = visible_width()
	var open := _open_limits()
	var weight := smoothstep(26.0, Layout.OVERVIEW_WIDTH, width)
	if weight <= 0.0:
		return open
	var focus := _plan_focus(open)
	var plan := _offset_for(Vector3(focus.x, 0, focus.y), zoom_for_width(width), city_area().get_center())
	var tight := Rect2(Vector2(plan.x, plan.z) - Vector2(2, 3), Vector2(4, 6))
	return Rect2(open.position.lerp(tight.position, weight), open.size.lerp(tight.size, weight))


## Un toucher remonte aux parents même à travers un bouton : celui-ci le garde, sans quoi la cité dessous
## le prendrait aussi pour un tap ou un geste.
func _keep_touch(button: Button) -> void:
	button.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventScreenTouch or event is InputEventScreenDrag:
			button.accept_event())


## Liste des noms quand un toucher hésite entre plusieurs sites voisins (site exigu, vue lointaine).
func _show_choices(ids: Array[String], at: Vector2) -> void:
	close_choices()
	_chooser = Ui.panel(Ui.box(Ui.HUD, Ui.EDGE, 12, 8, 8))
	_chooser.name = "ChoixSites"
	var list := Ui.stack(4)
	_chooser.add_child(list)
	var caption := Ui.label("Quel lieu ?", 13, Ui.MUTED)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list.add_child(caption)
	for id in ids:
		var choice := Ui.button(site_name(id))
		choice.name = "Choix_" + id
		choice.custom_minimum_size = Vector2(176, 44)
		_keep_touch(choice)
		choice.add_theme_font_size_override("font_size", 15)
		choice.pressed.connect(_choose_site.bind(id))
		list.add_child(choice)
	add_child(_chooser)
	_chooser.size = _chooser.get_combined_minimum_size()
	var area := framing_area().grow(-8.0)
	var corner := at - Vector2(_chooser.size.x * 0.5, _chooser.size.y + 12.0)
	if corner.y < area.position.y:
		corner.y = at.y + 12.0
	_chooser.position = Vector2(clampf(corner.x, area.position.x, maxf(area.position.x, area.end.x - _chooser.size.x)),
		clampf(corner.y, area.position.y, maxf(area.position.y, area.end.y - _chooser.size.y))).round()
	_place_markers()


func _choose_site(id: String) -> void:
	close_choices()
	site_selected.emit(id)


func close_choices() -> void:
	if _chooser == null:
		return
	remove_child(_chooser)
	_chooser.queue_free()
	_chooser = null
	_place_markers()


func choices_visible() -> bool:
	return _chooser != null


func choice_names() -> Array[String]:
	var names: Array[String] = []
	if _chooser != null:
		for choice in _chooser.find_children("Choix_*", "Button", true, false):
			names.append(String(choice.name).trim_prefix("Choix_"))
	return names


func site_name(id: String) -> String:
	return World.LOTS[id] if World.LOTS.has(id) else World.BUILDINGS[id]["name"]


func _make_terrain() -> void:
	# Le relief s’abaisse sur les berges et ménage un tablier horizontal au franchissement du pont.
	var terrain := Node3D.new()
	terrain.name = "Relief"
	_field.add_child(terrain)
	_ground_material = ShaderMaterial.new()
	_ground_material.shader = VALLEY_GROUND
	_streets.ground(terrain, _ground_material)
	# Emprise de la cité à chaque niveau, tirée du plan des quartiers : la campagne commence au-delà.
	Countryside.prepare(_quarters.plan())
	var woods := Node3D.new()
	woods.name = "Bois"
	_field.add_child(woods)
	var leaves: Array[Material] = [_material(LEAF_DARK, false), _material(LEAF_LIGHT, false), _material(LEAF_MID, false)]
	var trunk := _material("#665651", false)
	_streets.woods(woods, leaves, trunk, _material("#8c9084", false))
	_lane_material = StandardMaterial3D.new()
	_lane_material.albedo_color = Palette.LANE_DIRT
	_lane_material.vertex_color_use_as_albedo = true
	_lane_material.roughness = 1.0
	_lane_material.metallic_specular = 0.1
	_lane_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_countryside = Node3D.new()
	_countryside.name = "Campagne"
	_field.add_child(_countryside)
	Countryside.build(_countryside, leaves, trunk, _lane_material)
	_architecture.square(_field, Layout.PLAZA)
	_street_stalls = Node3D.new()
	_street_stalls.name = "Comptoir"
	_field.add_child(_street_stalls)
	_kit.bake(_architecture.trader(_street_stalls, _trades))
	_warm_light("LumierePerron", PERRON_LIGHT, "#ffc27a", 0.85, 3.4)
	_warm_light("LumiereLanterne", LANTERN_LIGHT, "#ffbf79", 0.55, 2.6)
	for z: float in [-1.15, 1.40]:
		_architecture.stall(_street_stalls, Vector3(-3.95, -0.01, z), PI * 0.5, "#67547e" if z < 0.0 else "#73517a")


func _build_site(root: Node3D, id: String, rank := 1, yaw := 0.0) -> void:
	rank = clampi(rank, 1, 5)
	if id == "academie":
		# Le château du jeu, enrichi à chaque rang (horloges, vitraux, tourelles, lanterne de faîte).
		_architecture.academy(root)
		var details := Node3D.new()
		root.add_child(details)
		_academy_trades.academy(details, rank)
		_architecture._bake(details)
		return
	var family: String = SERVICE_DRESS.get(id, id)
	if Trades.FAMILIES.has(family):
		_draw_family(root, id, family, rank, yaw)
		_bake_family(root)
		return
	_district_building(root, id)
	var parts := []
	for part in root.get_children():
		if part is MeshInstance3D and part.material_override != null and not part.has_meta("height"):
			parts.append(part)
	_architecture.bake_parts(root, parts)


## Les familles du bourg : modèle du lot 2 sur sa parcelle, cuit au kit de matériaux. Les services sans
## famille propre (mur, caserne, infirmerie, écurie) portent l’habit de la forge ou de la maison.
func _draw_family(root: Node3D, id: String, family: String, rank: int, yaw: float) -> void:
	var model := _trades.plot(root, family, rank, yaw)
	root.set_meta(&"family", family)
	model.set_meta(&"building", id)


## Lot 5 : les pièces mobiles (roue, ailes, lunette, hache, roue de carrier) sont cuites à part sous leur
## ancrage, qui pivote ; le reste du modèle est cuit d’un bloc, sans elles.
func _bake_family(root: Node3D) -> void:
	for pivot: Node in root.find_children("Animation*", "Node3D", true, false):
		if pivot.has_meta(&"anchor") and not pivot.find_children("*", "MeshInstance3D", true, false).is_empty():
			for part in _kit.bake(pivot as Node3D):
				part.set_meta(&"keep", true)
	_kit.bake(root)


## Anciennes silhouettes des services : le jeu les habille désormais en maison ou en forge (SERVICE_DRESS) ;
## le prototype de référence (ville/parcelles.gd) les lit encore ici.
func _district_building(root: Node3D, building: String) -> void:
	_foundation(root, Vector3(1.82, 0.18, 1.54))
	match building:
		"mur":
			_box(root, Vector3(0, 0.47, 0), Vector3(1.78, 0.65, 0.37), "#8c909d")
			for x in [-0.78, -0.4, 0, 0.4, 0.78]:
				_box(root, Vector3(x, 0.84, 0), Vector3(0.20, 0.23, 0.35), "#a3a0a1")
			for x in [-0.88, 0.88]:
				_cylinder(root, Vector3(x, 0.48, 0), 0.21, 0.29, 0.88, "#777e91", 10)
		"infirmerie":
			_cylinder(root, Vector3(0, 0.59, 0), 0.70, 0.76, 1.02, "#aaa5a0", 12)
			_solid(root, Vector3(0, 1.14, 0), Vector3(1.46, 0.70, 1.46), "#57767d", 16)
			_cylinder(root, Vector3(0, 1.04, 0), 0.74, 0.74, 0.09, "#b8ab9e", 12)
			for x in [-0.38, 0.0, 0.38]:
				_window(root, Vector3(x, 0.62, 0.75 - absf(x) * 0.48), 0.20, 0.49, "#a9ddcb")
			_crystal(root, Vector3(0, 1.67, 0), "#a6ddd1", 0.24)
		"caserne":
			_box(root, Vector3(0, 0.51, 0), Vector3(1.57, 0.82, 1.14), "#817d91")
			_roof(root, Vector3(0, 0.91, 0), 1.72, 1.25, 0.32, "#515670", "#898595")
			for x in [-0.56, 0.56]:
				_banner(root, Vector3(x, 0.51, 0.605), "#864f60")
			_window(root, Vector3(0, 0.33, 0.605), 0.29, 0.49, "#ca9672")
		"ecurie":
			_box(root, Vector3(0, 0.55, -0.46), Vector3(1.58, 0.93, 0.16), "#957a68")
			_roof(root, Vector3(0, 1.06, -0.20), 1.71, 1.04, 0.33, "#515969", "#987f66")
			for x in [-0.74, 0.0, 0.74]:
				_box(root, Vector3(x, 0.60, 0.27), Vector3(0.12, 1.03, 0.14), "#a58c73")
			for x in [-0.38, 0.38]:
				_box(root, Vector3(x, 0.31, 0.29), Vector3(0.58, 0.34, 0.07), "#9c8066")
				_box(root, Vector3(x, 0.40, 0.68), Vector3(0.44, 0.17, 0.25), "#b29269")
		"grenier":
			# Silos d’origine : le jeu dessine désormais le grenier avec city_trades.gd, mais le
			# prototype de référence (ville/parcelles.gd) les lit encore ici.
			for x in [-0.34, 0.34]:
				_cylinder(root, Vector3(x, 0.54, 0), 0.29, 0.32, 0.88, "#b39067", 10)
				_cylinder(root, Vector3(x, 1.09, 0), 0.04, 0.37, 0.33, "#77664f", 10)
				_cylinder(root, Vector3(x, 0.53, 0), 0.325, 0.33, 0.09, "#716477", 10)


func _foundation(root: Node3D, dimensions: Vector3, color := "#65707d") -> void:
	_box(root, Vector3(0, dimensions.y * 0.5 - 0.03, 0), dimensions, color)


func _roof(root: Node3D, pos: Vector3, span: float, length: float, rise: float, roof: String, gable: String) -> void:
	var half := span * 0.5
	var depth := length * 0.5
	var pitch := atan2(rise, half)
	var run := sqrt(half * half + rise * rise)
	for side in [-1.0, 1.0]:
		var slope := _box(root, pos + Vector3(side * half * 0.5, rise * 0.5, 0), Vector3(run + 0.08, 0.07, length), roof)
		slope.rotation.z = -side * pitch
		for row in [0.25, 0.52, 0.79]:
			var bar := _box(root, pos + Vector3(side * half * row, rise * (1.0 - row) + 0.047, 0), Vector3(0.026, 0.024, length), roof)
			bar.rotation.z = -side * pitch
	var faces := SurfaceTool.new()
	faces.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sign_z in [-1.0, 1.0]:
		var start := Vector3(-half + 0.04, 0, sign_z * (depth - 0.04))
		var tip := Vector3(0, rise - 0.045, sign_z * (depth - 0.04))
		var end := Vector3(half - 0.04, 0, sign_z * (depth - 0.04))
		for vertex in ([start, tip, end] if sign_z > 0.0 else [end, tip, start]):
			faces.add_vertex(vertex)
	faces.generate_normals()
	_mesh(root, pos, faces.commit(), gable, false)
	_box(root, pos + Vector3(0, rise + 0.025, 0), Vector3(0.075, 0.069, length + 0.058), "#596276")


func _window(root: Node3D, pos: Vector3, width: float, height: float, color: String, lit := true) -> void:
	_box(root, pos, Vector3(width + 0.048, height * 0.88, 0.051), "#494856")
	var arch := _solid(root, pos + Vector3(0, height * 0.37, 0.0), Vector3(width + 0.052, width + 0.06, 0.055), "#716577", 16)
	arch.position.z += 0.01
	_box(root, pos + Vector3(0, 0, 0.031), Vector3(width, height * 0.84, 0.040), color, lit)
	_solid(root, pos + Vector3(0, height * 0.37, 0.051), Vector3(width * 0.91, width, 0.031), color, 16, lit)
	_box(root, pos + Vector3(0, 0.0, 0.060), Vector3(0.028, height * 0.97, 0.023), "#6e5866")
	_box(root, pos + Vector3(0, 0.05, 0.060), Vector3(width + 0.015, 0.027, 0.023), "#6e5866")


func _banner(root: Node3D, pos: Vector3, color: String) -> void:
	_box(root, pos, Vector3(0.19, 0.38, 0.035), color)
	_box(root, pos + Vector3(0, 0.19, 0.016), Vector3(0.23, 0.028, 0.034), "#be9a75")
	_box(root, pos + Vector3(0, 0.001, 0.024), Vector3(0.039, 0.083, 0.024), "#d3b187")


func _chimney(root: Node3D, pos: Vector3, color: String) -> void:
	_box(root, pos, Vector3(0.215, 0.77, 0.18), color)
	_box(root, pos + Vector3(0, 0.35, 0), Vector3(0.305, 0.11, 0.27), color)
	_box(root, pos + Vector3(0, 0.408, 0), Vector3(0.19, 0.025, 0.17), "#494752")


func _window_light(root: Node3D, pos: Vector3, tint: String, strength: float) -> void:
	var glow := OmniLight3D.new()
	glow.position = pos
	glow.light_color = Color(tint)
	glow.set_meta("day_energy", strength)
	glow.light_energy = strength * (0.34 + 1.55 * climate.night)
	glow.omni_range = 2.2
	root.add_child(glow)


func _tree(pos: Vector3, height: float) -> void:
	_cylinder(_field, pos + Vector3(0, height * 0.36, 0), 0.065, 0.14, height * 0.75, "#625357", 10)
	_solid(_field, pos + Vector3(-0.07, height * 0.89, 0), Vector3(0.77, 0.92, 0.74) * height, LEAF_DARK, 14)
	_solid(_field, pos + Vector3(0.15, height * 1.15, -0.06), Vector3(0.66, 0.86, 0.66) * height, LEAF_LIGHT, 14)
	_solid(_field, pos + Vector3(-0.19, height * 1.14, -0.02), Vector3(0.57, 0.62, 0.65) * height, LEAF_MID, 14)


func _lantern(pos: Vector3) -> void:
	_cylinder(_field, pos + Vector3(0, 0.20, 0), 0.042, 0.075, 0.44, "#5f596c", 10)
	_solid(_field, pos + Vector3(0, 0.49, 0), Vector3(0.16, 0.21, 0.16), "#ffd39a", 12, true)
	_cylinder(_field, pos + Vector3(0, 0.60, 0), 0.0, 0.122, 0.12, "#6d5e65", 8)
	_window_light(_field, pos + Vector3(0, 0.49, 0), "#ffbf79", 0.25)


func _crystal(parent: Node3D, pos: Vector3, color: String, height: float) -> void:
	var gem := _cylinder(parent, pos, 0.0, height * 0.37, height, color, 5, true)
	gem.set_meta("height", pos.y)
	_magic.append(gem)


func _process(delta: float) -> void:
	# Préparations et passage d’âge se partagent le budget de l’image (lot 6).
	var spent := 0
	# L’image où le passage d’âge choisit ses pièces ne prépare rien d’autre.
	var choosing := not _shift.is_empty() and not bool(_shift.get("prepared", true))
	if not _jobs.is_empty():
		if is_visible_in_tree() and RenderingServer.render_loop_enabled:
			if not choosing:
				var started := Time.get_ticks_usec()
				_advance_jobs(BUILD_BUDGET)
				spent = Time.get_ticks_usec() - started
		else:
			flush_builds()
	if not _shift.is_empty():
		_advance_age_shift(delta, maxi(0, BUILD_BUDGET - spent))
	elif (_visibility_pending or _visibility != null and _visibility.dirty) and camera != null:
		_apply_visibility()
	elif _visibility != null and _visibility.map_pending() and is_visible_in_tree():
		# Lots du plan : assemblés hors de l’image, sous le budget, puis affichés d’un bloc.
		var started := Time.get_ticks_usec()
		var lap := started
		while _visibility.prepare_map_step() and Time.get_ticks_usec() - started < BUILD_BUDGET:
			pass
		_lap("plan · lots assemblés", lap)
		if _visibility.map_ready:
			# La bascule vers les lots se fait à l’image suivante, séparée du dernier assemblage.
			_visibility_pending = true
	if not is_visible_in_tree() or not RenderingServer.render_loop_enabled:
		return
	_update_countdown()
	_rehearse_festival(spent)
	if _in_foreground and (Time.get_ticks_msec() >= climate.next_read or climate.weather_enabled != Ui.Motion.preferences.weather):
		_sync_palette()
	# Lot 4 : inertie et retour aux limites, puis cadrage rejoué quand la zone visible a changé.
	advance_camera(delta)
	_sync_view_area()
	if _area_pending:
		if camera_idle():
			_apply_view_area()
		elif is_gliding() and _intent.has("point"):
			# Le feuillet s’est rangé pendant le trajet : l’arrivée suit la nouvelle zone, sans arrêt.
			_area_pending = false
			_frame(_intent, true, RECENTER)
	_advance_ambience(delta)
	if not _ambience_active or _overview():
		return
	_time += delta
	var float_height := sin(_time * 1.9) * 0.09
	for gem in _magic:
		if gem.is_visible_in_tree():
			gem.rotation.y += delta
			gem.position.y = gem.get_meta("height") + float_height


## Rendu passe 2 · performance : prépare les programmes de la fête et de son cadrage en perspective
## hors de l’image du passage d’âge (city_festival.gd, « Répétition de la fête »). Une étape par image,
## après le premier affichage de la cité, jamais dans une image qui construit déjà des pièces ni pendant
## un passage d’âge. Sans pilote graphique (tests headless), il n’y a rien à compiler.
func _rehearse_festival(spent_on_builds: int) -> void:
	if _rehearsal_reveal and not festival.rehearsal_rendering():
		# L’image du cadrage de fête est rendue : le rejet hors champ reprend (un passage d’âge
		# commencé entre-temps garde sa propre suspension et la lèvera lui-même).
		_rehearsal_reveal = false
		if _shift.is_empty() and _visibility != null and _visibility.suspended:
			_visibility.end_reveal()
			_visibility_pending = true
	if not festival_warmup or not festival.rehearsal_pending():
		return
	if _headless_display or not _shift.is_empty() or spent_on_builds > 0 or not _jobs.is_empty():
		return
	if Engine.get_process_frames() < _ready_frame + REHEARSAL_DELAY_FRAMES:
		return
	var launched := festival.rehearse_step(camera, Ui.Motion.has_movement())
	if launched == Festival.REHEARSAL_VIEW and _visibility != null and not _visibility.suspended:
		# Comme pendant la fête (_begin_age_shift), tout le décor est affiché le temps de cette image.
		_visibility.suspend()
		_rehearsal_reveal = true


# --- Lot 5 · rue vivante ----------------------------------------------------------------------------

## L’ambiance peut tourner : application au premier plan, mouvement permis (préférence du système et
## « Réduire les animations »), pas d’économie d’énergie, rendu actif et scène affichée.
func ambience_allowed() -> bool:
	return ambience_blocker().is_empty()


## Ce qui met l’ambiance au repos (vide : elle tourne). Diagnostic du banc de mesure sur iPhone.
func ambience_blocker() -> String:
	if not _in_foreground:
		return "application en arrière-plan"
	if not Ui.Motion.has_movement():
		return "animations " + Ui.Motion.MOTION_CAPTIONS[Ui.Motion.motion_state()]
	if Ui.Motion.power_saving():
		return "économie d’énergie"
	if not RenderingServer.render_loop_enabled:
		return "rendu suspendu"
	if not is_visible_in_tree():
		return "cité cachée"
	return ""


## Passants et métiers s’animent : ambiance permise et vue de rue (pas le plan général).
func street_life_running() -> bool:
	return _ambience_active and not _overview()


## Plan général : la caméra a reculé jusqu’au plan, ou la rue est trop loin pour ses passants.
func _overview() -> bool:
	return camera != null and (is_plan_view() or visible_width() >= STREET_LIFE_WIDTH)


## La scène a besoin d’images : préparation, passage d’âge, caméra en mouvement ou ambiance animée
## (sur le plan, seulement si les Cultures sont ouvertes). Sinon le moteur peut se reposer.
func wants_frames() -> bool:
	if not _jobs.is_empty() or not _shift.is_empty() or _area_pending or not camera_idle():
		return true
	if _visibility_pending or _visibility != null and _visibility.map_pending():
		return true
	return ambience_allowed() and (not _overview() or _crops.enabled)


func _advance_ambience(delta: float) -> void:
	if _ambience_dirty:
		_sync_ambience()
	var active := ambience_allowed()
	if active:
		ambience_clock += delta
		_ambience_wait += delta
	var interval := MAP_INTERVAL if _overview() else LIFE_INTERVAL
	var moved := camera.global_transform != _ambience_view or not is_equal_approx(camera.size, _ambience_size)
	if active != _ambience_active or moved or (active and _ambience_wait >= interval):
		sample_ambience()


## Place passants, métiers, champs et serres au temps d’ambiance. Hors du premier plan ou au repos, les
## couches gardent leurs accessoires fixes et n’émettent plus rien.
func sample_ambience() -> void:
	if _life == null:
		return
	var active := ambience_allowed()
	_ambience_wait = fmod(_ambience_wait, LIFE_INTERVAL) if active else 0.0
	_ambience_active = active
	_ambience_view = camera.global_transform
	_ambience_size = camera.size
	var width := visible_width()
	var street := active and not _overview()
	_life.sample(ambience_clock, camera, width, street)
	_trade_motion.sample(ambience_clock, camera, width, street)
	_crops.sample(ambience_clock, camera, width, active)
	_capital_fields.sample(ambience_clock, street)
	_streets.water.set_shader_parameter("clock", ambience_clock)
	climate.sample(self, active and (not _overview() or _crops.enabled))
	festival.sample(ambience_clock, active, climate.summer and climate.weather_enabled and climate.night > 0.38
		and climate.rain < 0.5 and width < 26.0)
	ambience_samples += 1


## Production effective d’un site : un poste sans ouvrier (ou suspendu) est à l’arrêt ; un service bâti
## (mur, caserne, grenier…) travaille dès qu’il est livré.
func site_running(id: String) -> bool:
	return bool(producing.get(id, true))


## Accorde les trois couches d’ambiance à la partie : elles ne se reconstruisent que si leur entrée change.
func _sync_ambience() -> void:
	if _life == null:
		return
	_ambience_dirty = false
	var rank := academy_level()
	_crops.configure(rank)
	var entries := _motion_entries()
	var motion_key := ""
	for entry: Dictionary in entries:
		motion_key += "%s:%s:%s:%s:%d|" % [entry["id"], entry["kind"], entry.get("running", true),
			(entry["node"] as Node).get_instance_id() if entry.has("node") else 0, entry.get("rank", 0)]
	if motion_key != _motion_key:
		_motion_key = motion_key
		_trade_motion.configure(entries)
	var sites := {}
	for id in accessible_sites():
		var building: String = (_settlement[id] as Node3D).get_meta("building", "")
		if building.is_empty() or id == "academie":
			continue
		sites[id] = {"door": Layout.access_segment(id), "producing": site_running(id), "building": building}
	var homes: Array = []
	for house: Dictionary in _quarters.houses:
		homes.append(house["position"])
	var pupils := clampi(mages, 1, 3)
	var cart := _cart_stops(sites, rank)
	var assigned := {}
	for id: String in workers:
		if not ":" in id:
			assigned[id] = int(workers[id])
	var life_key := "%d|%s|%s|%s|%d|%d|%d|%s" % [rank, ",".join(open_streets), str(sites.keys()), str(assigned),
		CityLife.count_for_population(population), homes.size(), pupils, str(cart)]
	for id: String in sites:
		life_key += "%s%s" % [id, sites[id]["producing"]]
	if life_key != _life_key:
		_life_key = life_key
		_life.configure(open_streets, sites, assigned, population, homes, pupils, cart)
	_ambience_view = Transform3D()
	_ambience_size = -1.0


## Étapes de la charrette : scierie (sinon futaie) au travail, fours des Forges (rang III), puis le marché
## (sinon le comptoir des caravanes). Vide sans poste de bois au travail.
func _cart_stops(sites: Dictionary, rank: int) -> Array:
	var source := ""
	var market := ""
	for id: String in sites:
		var building: String = sites[id]["building"]
		if building == "scierie" and sites[id]["producing"]:
			source = id
		elif building == "futaie" and sites[id]["producing"] and source.is_empty():
			source = id
		elif building == "marche":
			market = id
	if source.is_empty():
		return []
	var stops: Array = [_door_axis(source)]
	if rank >= 3:
		stops.append(CityLife.KILNS)
	if not market.is_empty():
		stops.append(_door_axis(market))
	elif _trader_open():
		stops.append(Vector2(Layout.TRADER_THRESHOLD.x - 0.6, Layout.TRADER_THRESHOLD.z))
	return stops if stops.size() >= 2 else []


func _door_axis(id: String) -> Vector2:
	var axis: Vector3 = Layout.access_segment(id)[1]
	return Vector2(axis.x, axis.z)


## Postes animés relevés sur les modèles posés : un par ancrage d’animation, plus la fontaine du parvis
## et l’ouvrier d’un chantier en cours.
func _motion_entries() -> Array:
	var entries: Array = [{"id": "fontaine", "kind": "fontaine",
		"pose": Transform3D(Basis.IDENTITY, Layout.PLAZA + Vector3.UP * 0.75)}]
	for id in SITES:
		var point: Node3D = _settlement[id]
		var state := String(point.get_meta("state", ""))
		if state == "verrouillee":
			continue
		var scaffold := String(point.get_meta("scaffold", ""))
		if not scaffold.is_empty() and id != "academie":
			entries.append({"id": id, "kind": scaffold, "pose": point.transform})
		var parcel := point.get_node_or_null("Parcelle") as Node3D
		if parcel == null or String(point.get_meta("building", "")).is_empty():
			continue
		var family := String(parcel.get_meta(&"family", ""))
		for anchor: Node in parcel.find_children("Animation*", "Node3D", true, false):
			if not anchor.has_meta(&"anim"):
				continue
			var kind := String(anchor.get_meta(&"anim"))
			if kind == "fumee" and family == "forge":
				kind = "forge"
			entries.append({"id": id, "kind": kind, "pose": _field_pose(anchor as Node3D), "node": anchor,
				"rank": site_rank(id), "running": site_running(id), "span": float(anchor.get_meta(&"span", 0.6)),
				"tint": Palette.roof_of(family) if family != "" else "#c65e6a"})
	return entries


## Repère d’un nœud dans la scène 3D (même hors de l’arbre de rendu).
func _field_pose(node: Node3D) -> Transform3D:
	var pose := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != _field:
		if current is Node3D:
			pose = (current as Node3D).transform * pose
		current = current.get_parent()
	return pose


## Viewport 3D de la cité (banc de mesure : temps GPU mesuré).
func render_viewport() -> SubViewport:
	return _viewport


## Couches d’ambiance (tests et recette).
func life_layer() -> CityLife:
	return _life


func trades_layer() -> TradesMotion:
	return _trade_motion


func crops_layer() -> CityCrops:
	return _crops


## Secondes restantes du chantier en cours, -1 sans chantier. L’horloge de la partie fait foi ; entre deux de
## ses pas, le temps réel écoulé prend le relais (jamais au-delà de la livraison).
func countdown_left(site := "") -> int:
	if site.is_empty() and not construction_due.is_empty():
		site = construction_due.keys()[0]
	if int(construction_due.get(site, 0)) <= 0 or not countdown_clock.is_valid():
		return -1
	var tick := Time.get_ticks_msec()
	var now := int(countdown_clock.call())
	if now != _countdown_anchor.x:
		_countdown_anchor = Vector2i(now, tick)
	return maxi(0, int(construction_due[site]) - now - floori((tick - _countdown_anchor.y) / 1000.0))


## Texte du repère du chantier : temps restant (« 0:18 », « 2 h 14 »), plus petit sur le plan.
func countdown_text(site := "") -> String:
	if site.is_empty() and not construction_due.is_empty():
		site = construction_due.keys()[0]
	return (_markers[site] as Button).text if construction_due.has(site) and _markers.has(site) else ""


func _update_countdown() -> void:
	var overview := camera != null and _overview()
	var changed := false
	for site: String in construction_due:
		if not _markers.has(site):
			continue
		var left := countdown_left(site)
		# Un instantané en retard de la vallée ne fait pas remonter le compteur.
		var shown := int(_countdown_shown.get(site, -1))
		if shown >= 0 and left >= shown and overview == _countdown_overview:
			continue
		_countdown_shown[site] = left
		changed = true
		var marker: Button = _markers[site]
		marker.text = "" if left < 0 else Format.countdown(left)
		marker.add_theme_font_size_override("font_size", COUNTDOWN_PLAN_FONT if overview else COUNTDOWN_FONT)
		marker.add_theme_constant_override("icon_max_width", COUNTDOWN_PLAN_ICON if overview else COUNTDOWN_ICON)
		var label := World.LOTS.get(site, World.BUILDINGS.get(site, {}).get("name", "")) as String
		marker.accessibility_name = label if left < 0 else "%s · travaux, reste %s" % [label, Format.duration(left)]
	_countdown_overview = overview
	if changed:
		_place_markers()


func _create_marker(id: String) -> void:
	var marker := Ui.button("")
	marker.name = "site_" + id
	marker.custom_minimum_size = Vector2(43, 43)
	# Clicking and dragging both start on the scene, even directly over a site.
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.add_theme_font_size_override("font_size", 13)
	marker.add_theme_constant_override("h_separation", 4)
	marker.pressed.connect(func() -> void: site_selected.emit(id))
	add_child(marker)
	_markers[id] = marker


func _place_markers() -> void:
	# Hors de l’arbre (scène mise de côté, changement de parent) : rien à projeter. Pendant un survol de
	# générique, les aides interactives restent cachées.
	if camera_director.is_valid() or camera == null or not camera.is_inside_tree() or _viewport.size.x < 2 or _viewport.size.y < 2:
		return
	var safe := SafeArea.bounds(size, safe_insets)
	# Repères et étiquettes restent sous le bandeau : rien ne dépasse entre ses compteurs.
	var top := maxf(68.0, framing_area().position.y + 4.0)
	for id in _markers:
		var marker: Button = _markers[id]
		var point: Vector3 = SITES[id]["position"] + Vector3.UP * float(SITES[id]["size"]) * 0.48
		if construction_due.has(id):
			point += Vector3.UP * 0.57
		var screen := camera.unproject_position(point) * size / Vector2(_viewport.size)
		marker.size = marker.get_combined_minimum_size()
		var position_on_screen := (screen - marker.size * 0.5).round()
		marker.position = Vector2(clampf(position_on_screen.x, safe.position.x + 8.0,
			maxf(safe.position.x + 8.0, safe.end.x - marker.size.x - 8.0)), position_on_screen.y)
		marker.visible = (_site_accessible(id) or _next_frontier(id)) and screen.x >= 20.0 and screen.x <= size.x - 20.0 \
			and screen.y >= top and screen.y <= size.y - 70.0 and safe.encloses(marker.get_rect())


# --- Lot 4 · gestes iPhone ---------------------------------------------------------------------------
# Glisser d’un doigt : le sol reste sous le doigt. Pincer : le sol sous le point entre les deux doigts
# suit ce point. Un toucher qui a bougé de plus de 7 unités du canvas n’est plus un tap. Au lâcher,
# inertie amortie puis retour doux dans les limites (city_camera.gd). Un geste commencé sur la cité
# garde ses doigts au-dessus du HUD jusqu’à leur lâcher. Les bords système (barre d’état, barre
# d’accueil) ne commencent aucun geste.


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_track_touch(event)
		accept_event()
	elif event is InputEventScreenDrag and _touch_points.has(event.index):
		_track_drag(event)
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var factor := 0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.14
		_zoom_at(camera.size * factor, event.position)
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.pressed:
			if gesture_area().has_point(event.position):
				_start_pan(event.position, event.double_click)
		else:
			_end_pan(event.position)
		accept_event()
	elif event is InputEventMouseMotion and _pressed and _finger == -1 and event.device != InputEvent.DEVICE_ID_EMULATION:
		_pan(event.position, event.relative)
		accept_event()


func _input(event: InputEvent) -> void:
	# Un geste commencé sur la cité garde ses doigts, même au-dessus d’un badge ou du HUD.
	if _touch_points.is_empty():
		return
	if event is InputEventScreenTouch:
		var joins: bool = event.pressed and not _touch_points.has(event.index)
		var leaves: bool = not event.pressed and _touch_points.has(event.index)
		if joins or leaves:
			# Le toucher du comptoir peut retirer la scène du viewport : l’événement est consommé avant.
			get_viewport().set_input_as_handled()
			var touch := event.duplicate() as InputEventScreenTouch
			touch.position = get_global_transform_with_canvas().affine_inverse() * event.position
			_track_touch(touch)
	elif event is InputEventScreenDrag and _touch_points.has(event.index):
		get_viewport().set_input_as_handled()
		var drag := event.duplicate() as InputEventScreenDrag
		drag.position = get_global_transform_with_canvas().affine_inverse() * event.position
		_track_drag(drag)


## Zone où un geste peut commencer : tout l’écran sauf les bords système (barre d’état en haut, barre
## d’accueil en bas), laissés aux gestes d’iOS.
func gesture_area() -> Rect2:
	return SafeArea.gesture_bounds(size, safe_insets)


func _track_touch(event: InputEventScreenTouch) -> void:
	if event.canceled:
		cancel_gesture()
		return
	if event.pressed:
		if _touch_points.has(event.index):
			return
		if _touch_points.is_empty():
			if not gesture_area().has_point(event.position):
				return
			_touch_points[event.index] = event.position
			_finger = event.index
			_start_pan(event.position, event.double_tap)
		else:
			# Un second doigt pendant le glissement : le geste devient un pincement, sans saut.
			_touch_points[event.index] = event.position
			_dragging = true
			_motion.join_finger()
			close_choices()
		return
	if not _touch_points.has(event.index):
		return
	_touch_points.erase(event.index)
	if _touch_points.is_empty():
		_finger = -1
		_end_pan(event.position)
	elif not _touch_points.has(_finger):
		# Le doigt restant reprend le glissement depuis sa propre position.
		_finger = _touch_points.keys()[0]


func cancel_gesture() -> void:
	_touch_points.clear()
	_finger = -1
	_pressed = false
	_dragging = false
	_motion.stop()
	_limit_pan()
	if camera != null:
		_place_camera()


func _track_drag(event: InputEventScreenDrag) -> void:
	var before: Vector2 = _touch_points[event.index]
	if _touch_points.size() >= 2:
		var fingers: Array = _touch_points.keys()
		fingers.sort()
		var first: int = fingers[0]
		var second: int = fingers[1]
		var old_mid: Vector2 = (_touch_points[first] + _touch_points[second]) * 0.5
		var old_spread: float = _touch_points[first].distance_to(_touch_points[second])
		_touch_points[event.index] = event.position
		if event.index != first and event.index != second:
			return
		var mid: Vector2 = (_touch_points[first] + _touch_points[second]) * 0.5
		var spread: float = _touch_points[first].distance_to(_touch_points[second])
		_pinch(old_mid, mid, old_spread / spread if old_spread > 4.0 and spread > 4.0 else 1.0)
		return
	_touch_points[event.index] = event.position
	if event.index == _finger:
		_pan(event.position, event.position - before)


## Pincement : le zoom change autour du point entre les deux doigts, et le sol qui était sous ce point
## suit son déplacement.
func _pinch(old_mid: Vector2, mid: Vector2, factor: float) -> void:
	if sky_photo:
		_zoom_at(camera.size * factor, mid)
		return
	_take_camera()
	close_choices()
	_dragging = true
	var anchor := _ground_point(old_mid)
	_orient_camera(_offset, clampf(camera.size * factor, MIN_ZOOM, max_zoom()))
	var drift := anchor - _ground_point(mid)
	_raw_offset += Vector3(drift.x, 0, drift.z)
	_offset = CityCamera.rubber(_raw_offset, _bounds())
	_place_camera()


## Molette : zoom autour du pointeur, centre ramené dans ses limites.
func _zoom_at(wanted: float, midpoint: Vector2) -> void:
	if sky_photo:
		_orient_camera(_offset, clampf(wanted, MIN_ZOOM, max_zoom()))
		return
	_take_camera()
	var anchor := _ground_point(midpoint)
	_orient_camera(_offset, clampf(wanted, MIN_ZOOM, max_zoom()))
	_offset += anchor - _ground_point(midpoint)
	_offset.y = 0.0
	_limit_pan()
	_place_camera()


func _ground_point(screen: Vector2) -> Vector3:
	var pixel := screen * Vector2(_viewport.size) / size.maxf(1.0)
	var origin := camera.project_ray_origin(pixel)
	var direction := camera.project_ray_normal(pixel)
	return origin - direction * (origin.y / direction.y)


func _start_pan(at: Vector2, double_tap := false) -> void:
	_take_camera()
	close_choices()
	_gesture_start = at
	_dragging = false
	_pressed = true
	_press_serial += 1
	_long_press_fired = false
	_double_tap = double_tap
	# Une caméra encore hors limites (retour en cours) repart de là sans saut.
	_raw_offset = CityCamera.unrubber(_offset, _bounds())
	_motion.begin(Time.get_ticks_usec())
	if not double_tap and allow_site_hold.is_valid() and allow_site_hold.call():
		_wait_site_hold(at, _press_serial)


func _wait_site_hold(at: Vector2, serial: int) -> void:
	await get_tree().create_timer(0.55).timeout
	if serial != _press_serial or not _pressed or _dragging or not is_visible_in_tree() \
			or not allow_site_hold.call() or not view_area().has_point(at):
		return
	var site := _landmark_at(at)
	if site.is_empty():
		var candidates := sites_near(at)
		if not candidates.is_empty():
			site = candidates[0]
	if SITES.has(site):
		_long_press_fired = true
		site_held.emit(site)


func _pan(at: Vector2, movement: Vector2) -> void:
	if not _dragging:
		if at.distance_to(_gesture_start) <= CityCamera.TAP_SLOP:
			return
		# Le geste franchit le seuil du tap : tout le trajet depuis le contact est rattrapé, le sol
		# reste exactement sous le doigt.
		_dragging = true
		movement = at - _gesture_start
	_take_camera()
	# Le point de sol sous le doigt reste sous le doigt.
	var shift := _ground_point(at - movement) - _ground_point(at)
	var before := _offset
	_raw_offset += Vector3(shift.x, 0, shift.z)
	_offset = CityCamera.rubber(_raw_offset, _bounds())
	_motion.track(_offset - before, visible_width(), Time.get_ticks_usec(), Ui.Motion.has_movement())
	_place_camera()


## Centre ramené dans ses limites, sans dépassement.
func _limit_pan() -> void:
	if camera == null:
		return
	_offset = CityCamera.clamp_to(Vector3(_offset.x, 0, _offset.z), _bounds())
	_raw_offset = _offset


## Fait avancer l’inertie et le retour aux limites après le lâcher.
func advance_camera(delta: float) -> void:
	if not _touch_points.is_empty() or _pressed or is_gliding():
		return
	var bounds := _bounds()
	if _motion.at_rest(_offset, bounds):
		return
	_offset = _motion.coast(_offset, minf(delta, 0.05), bounds, Ui.Motion.has_movement())
	_raw_offset = _offset
	_place_camera()


func _end_pan(at: Vector2) -> void:
	if not _pressed:
		return
	_pressed = false
	if _long_press_fired and not _dragging:
		return
	if camera == null:
		return
	if _dragging:
		_motion.release(Time.get_ticks_usec(), Ui.Motion.has_movement())
		if not Ui.Motion.has_movement():
			# Mouvement réduit : ni inertie ni retour animé.
			_limit_pan()
			_place_camera()
		return
	if safe_insets != Vector4i.ZERO and not SafeArea.bounds(size, safe_insets).has_point(at):
		return
	var landmark := _landmark_at(at)
	if landmark == "comptoir":
		market_selected.emit()
		return
	if not landmark.is_empty():
		site_selected.emit(landmark)
		return
	var candidates := sites_near(at)
	if candidates.is_empty() and _double_tap:
		# Bandeau de la cité épuré : plus de bouton « Académie », le double toucher ramène au parvis.
		home_requested.emit()
		go_home()
	elif candidates.is_empty():
		ground_selected.emit()
	elif candidates.size() > 1:
		_show_choices(candidates, at)
	else:
		site_selected.emit(candidates[0])


## Sites qu’un toucher peut viser : le plus proche seul, ou tous ceux qu’il ne départage pas.
func sites_near(at: Vector2) -> Array[String]:
	var found: Array = []
	for id in SITES:
		if not _site_accessible(id) and not _next_frontier(id):
			continue
		var center: Vector3 = SITES[id]["position"] + Vector3.UP * SITES[id]["size"] * 0.49
		var distance: float = screen_point(center).distance_to(at)
		if distance < TAP_RANGE:
			found.append([distance, id])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var ids: Array[String] = []
	for entry: Array in found:
		if ids.is_empty() or float(entry[0]) - float(found[0][0]) < AMBIGUITY:
			ids.append(entry[1])
	return ids


func _landmark_at(screen: Vector2) -> String:
	var pixel := screen * Vector2(_viewport.size) / size.maxf(1.0)
	var origin := camera.project_ray_origin(pixel)
	var direction := camera.project_ray_normal(pixel)
	var closest := ""
	var distance := INF
	var landmarks := {
		"academie": [SITES["academie"]["position"], Architecture.ACADEMY_OUTLINE, Layout.yaw("academie")],
		"atelier": [SITES["atelier"]["position"], Architecture.SHOP_OUTLINE, Layout.yaw("atelier")],
		"comptoir": [Architecture.TRADER_POSITION, Architecture.TRADER_OUTLINE, Layout.TRADER_ANGLE],
	}
	for id in landmarks:
		if id != "academie" and not _street_stalls.visible:
			continue
		# Les volumes de sélection sont exprimés dans le repère tourné du bâtiment.
		var frame := Transform3D(Basis(Vector3.UP, float(landmarks[id][2])), landmarks[id][0])
		var local_origin := frame.affine_inverse() * origin
		var local_direction := frame.basis.inverse() * direction
		for volume: AABB in landmarks[id][1]:
			var hit: Variant = volume.intersects_ray(local_origin, local_direction)
			if hit == null:
				continue
			var depth := origin.distance_squared_to(frame * (hit as Vector3))
			if depth < distance:
				distance = depth
				closest = id
	return closest


func _material(color: String, glow: bool) -> StandardMaterial3D:
	var key := color + str(glow)
	if not _materials.has(key):
		var finish := StandardMaterial3D.new()
		finish.albedo_color = Color(color)
		finish.roughness = 0.88
		if color == Architecture.SLATE or color == Architecture.SLATE_EDGE:
			finish.roughness = 0.51
		elif color == Architecture.BRONZE:
			finish.metallic = 0.50
			finish.roughness = 0.34
		finish.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		if glow:
			finish.emission_enabled = true
			finish.emission = Color(color)
			finish.emission_energy_multiplier = 0.36 + climate.night * 0.72
			finish.roughness = 0.30
		_materials[key] = finish
	return _materials[key]


func _mesh(parent: Node3D, pos: Vector3, shape: Mesh, color: String, glow: bool) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.material_override = _material(color, glow)
	part.position = pos
	parent.add_child(part)
	return part


func _box(parent: Node3D, pos: Vector3, dimensions: Vector3, color: String, glow := false) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = dimensions
	return _mesh(parent, pos, shape, color, glow)


func _cylinder(parent: Node3D, pos: Vector3, top: float, bottom: float, height: float, color: String, facets: int, glow := false) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = top
	shape.bottom_radius = bottom
	shape.height = height
	shape.radial_segments = facets
	shape.rings = 0
	return _mesh(parent, pos, shape, color, glow)


func _solid(parent: Node3D, pos: Vector3, dimensions: Vector3, color: String, facets: int, glow := false) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radial_segments = facets
	shape.rings = 5
	var part := _mesh(parent, pos, shape, color, glow)
	part.scale = dimensions
	return part


## Source chaude nommée de la scène (perron, lanterne) : une omni douce, sans ombre.
func _warm_light(label: String, pos: Vector3, tint: String, strength: float, reach: float) -> void:
	var glow := OmniLight3D.new()
	glow.name = label
	glow.position = pos
	glow.light_color = Color(tint)
	glow.set_meta("day_energy", strength)
	glow.light_energy = strength * (0.34 + 1.55 * climate.night)
	glow.omni_range = reach
	_field.add_child(glow)
