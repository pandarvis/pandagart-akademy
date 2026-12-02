extends Node3D
## Ville v2 · lot 5 — métiers animés selon la production effective, portés de ville/animations_metiers.gd.
## Chaque élément part d’un ancrage posé au lot 2 bis sur le modèle livré (nœud « Animation », méta
## « anim ») : fumée des maisons et de la forge, marteau, lopin et étincelles sur l’enclume, vapeur de
## l’alambic, roue et scie de la scierie, poulies de la carrière, ailes du grenier, pages, lunette, hache,
## buée et reflets de la serre, abeilles du jardin, auvent du marché. S’y ajoutent la fontaine du parvis
## et, pendant un chantier, l’ouvrier et son palan.
## Deux familles de pièces :
##   - les pièces cuites sous un ancrage (roue, ailes, lunette, hache, roue de carrier) restent le modèle
##     du bâtiment et pivotent autour de l’ancrage ; à l’arrêt elles reviennent à leur pose de repos ;
##   - les pièces ajoutées (forgeron, scie, palan, volutes, étincelles, gouttes…) sont dessinées par quatre
##     MultiMesh partagés : trois géométries opaques et une passe translucide pour les volutes.
## Un poste à l’arrêt (sans ouvrier, production suspendue) garde ses accessoires fixes au repos et
## n’émet ni fumée, ni étincelles, ni gouttes. Rien n’est calculé hors champ ni au repos de l’ambiance.

const BOX := 0
const ROUND := 1
const DRUM := 2
const VAPOR := 3
const OAK := "#a37d58"
const WOOD := "#685247"
const IRON := "#505666"
const BRASS := "#ceaa70"
## Au-delà de cette largeur visible, la rue est trop loin : les pièces ajoutées se cachent.
const STREET_WIDTH := 22.0
const MIST = preload("res://scripts/city_mist.gdshader")

enum Motion { STILL, WHEEL, SAW, SMOKE, EXHAUST, STEAM, STRIKE, EMBER, DROP, GLASS, HAMMER, LOAD, ROPE, BEE,
	PAGE, AWNING }
enum Turn { NONE, SPIN_X, SPIN_Z, SWEEP_Y, CHOP }
const EMITTERS := [Motion.SMOKE, Motion.EXHAUST, Motion.STEAM, Motion.EMBER, Motion.DROP, Motion.BEE]

class Station:
	var id := ""
	var frame: Transform3D
	var radius := 1.6
	var limit := 19.0
	var working := true
	var joints: Array[Joint] = []
	var emitted := 0

class Joint:
	var origin: Transform3D
	var motion := 0
	var phase := 0.0
	var pieces: Array[Piece] = []

class Piece:
	var kind := 0
	var pose: Transform3D
	var color: Color

## Pièce cuite qui pivote autour de son ancrage.
class Pivot:
	var id := ""
	var node: Node3D
	var rest: Transform3D
	var turn := 0
	var speed := 1.0
	var phase := 0.0
	var working := true
	var center := Vector3.ZERO
	var radius := 1.0

var stations: Array[Station] = []
var pivots: Array[Pivot] = []
var pools: Array[MultiMesh] = []
var mists: Array = []
var capacities := PackedInt32Array([0, 0, 0, 0])
var used := PackedInt32Array([0, 0, 0, 0])
var visible_stations := 0
## Mises à jour depuis la création (tests : aucune au repos ni hors champ).
var updates := 0
var _previous_view := Transform3D()
var _previous_frame := Vector2(-1, -1)
var _previous_tick := -2


func _init() -> void:
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """shader_type spatial;
render_mode specular_disabled;
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	EMISSION = COLOR.rgb * COLOR.a * 0.75;
}"""
	var blob := SphereMesh.new()
	blob.radial_segments = 7
	blob.rings = 2
	var drum := CylinderMesh.new()
	drum.height = 1.0
	drum.top_radius = 0.5
	drum.bottom_radius = 0.5
	drum.radial_segments = 12
	drum.rings = 0
	var mist := ShaderMaterial.new()
	mist.shader = Shader.new()
	mist.shader.code = """shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;
void fragment() {
	float rim = smoothstep(0.05, 0.9, abs(dot(normalize(NORMAL), normalize(VIEW))));
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * rim;
}"""
	var box := BoxMesh.new()
	for shape: Mesh in [box, blob, drum, blob]:
		var pool := MultiMesh.new()
		pool.transform_format = MultiMesh.TRANSFORM_3D
		pool.use_colors = true
		pool.mesh = shape
		var draw := MultiMeshInstance3D.new()
		draw.name = ["Pieces", "Volumes", "Tambours", "Volutes"][pools.size()]
		draw.multimesh = pool
		draw.material_override = mist if pools.size() == VAPOR else material
		draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(draw)
		pools.append(pool)


## sites : [{"id", "kind" (type d’ancrage ou « fontaine », « chantier », « amelioration »), "pose"
## (repère de l’ancrage dans la scène), "node" (l’ancrage, pour les pièces cuites), "rank", "running",
## "span"}].
func configure(entries: Array) -> void:
	stations.clear()
	for pivot in pivots:
		if is_instance_valid(pivot.node):
			pivot.node.transform = pivot.rest
	pivots.clear()
	for veil: Dictionary in mists:
		(veil["node"] as Node).free()
	mists.clear()
	capacities.fill(0)
	_previous_frame = Vector2(-1, -1)
	_previous_tick = -2
	for entry: Dictionary in entries:
		_add(entry)
	for k in pools.size():
		pools[k].instance_count = capacities[k]
		pools[k].visible_instance_count = 0


func _add(entry: Dictionary) -> void:
	var id: String = entry.get("id", "")
	var at: Transform3D = entry["pose"]
	var running: bool = entry.get("running", true)
	var rank: int = entry.get("rank", 1)
	var node: Node3D = entry.get("node")
	match String(entry["kind"]):
		"fumee":
			_plume(id, at, Motion.SMOKE, "#bec2b9", running)
		"forge":
			_plume(id, at, Motion.EXHAUST, "#d1c5ba", running)
		"vapeur":
			_plume(id, at, Motion.STEAM, "#a4d3c7", running)
		"enclume":
			_blacksmith(id, at, running)
		"scie":
			_saw(id, at, running)
		"roue":
			_pivot(id, node, Turn.SPIN_X, 0.67, running, 0.8)
		"ailes":
			# L’éolienne de pompe tourne vite ; les ailes entoilées du moulin (rang V), lentement.
			_pivot(id, node, Turn.SPIN_Z, 0.62 if rank >= 5 else 1.9, running, 1.2)
		"lunette":
			_pivot(id, node, Turn.SWEEP_Y, 0.5, running, 0.9)
		"hache":
			_pivot(id, node, Turn.CHOP, 1.0, running, 0.5)
		"treuil":
			if rank >= 5:
				_pivot(id, node, Turn.SPIN_Z, 0.9, running, 0.5)
			else:
				_hoist(id, at, running)
		"pages":
			_page(id, at, running)
		"brume":
			_greenhouse(id, at, float(entry.get("span", 1.0)), running)
		"fleurs":
			_bees(id, at, running)
		"auvent":
			_awning(id, at, float(entry.get("span", 0.6)), String(entry.get("tint", "#c65e6a")), running)
		"fontaine":
			_fountain(at)
		"chantier":
			_builder("chantier:" + id, at, true)
		"amelioration":
			_builder("chantier:" + id, at, false)


func _station(id: String, at: Transform3D, radius: float, limit := 19.0, working := true) -> Station:
	var site := Station.new()
	site.id = id
	site.frame = at
	site.radius = radius
	site.limit = limit
	site.working = working
	stations.append(site)
	return site


func _joint(site: Station, at: Vector3, motion := Motion.STILL, phase := 0.0) -> Joint:
	var joint := Joint.new()
	joint.origin = site.frame.translated_local(at)
	joint.motion = motion
	joint.phase = phase
	site.joints.append(joint)
	return joint


func _piece(joint: Joint, kind: int, at: Vector3, size: Vector3, tint: String, rotation := Vector3.ZERO, glow := 0.0) -> void:
	var piece := Piece.new()
	piece.kind = kind
	piece.pose = Transform3D(Basis.from_euler(rotation).scaled_local(size), at)
	piece.color = Color(tint)
	piece.color.a = glow
	joint.pieces.append(piece)
	capacities[kind] += 1


func _pivot(id: String, node: Node3D, turn: int, speed: float, running: bool, radius: float) -> void:
	if node == null or not is_instance_valid(node):
		return
	var pivot := Pivot.new()
	pivot.id = id
	pivot.node = node
	pivot.rest = node.transform
	pivot.turn = turn
	pivot.speed = speed
	pivot.working = running
	pivot.phase = fposmod(node.get_instance_id() * 0.37, TAU)
	pivot.radius = radius
	pivots.append(pivot)


func _plume(id: String, at: Transform3D, motion: int, tint: String, running: bool) -> void:
	var site := _station(id, at, 2.5 if motion == Motion.EXHAUST else 1.6, 22.0, running)
	for i in 3:
		var puff := _joint(site, Vector3.ZERO, motion, i / 3.0)
		# Deux filaments légèrement arqués forment une volute qui se dissipe en s’étirant.
		_piece(puff, VAPOR, Vector3.ZERO, Vector3(0.19, 0.42, 0.18), tint, Vector3(0, 0, -0.54), 0.62)
		_piece(puff, VAPOR, Vector3(0.103, 0.13, 0), Vector3(0.25, 0.15, 0.13), tint, Vector3(0, 0, 0.24), 0.46)


## Origine sur la table de l’enclume. Le forgeron, côté rue, frappe le lopin chauffé.
func _blacksmith(id: String, at: Transform3D, running: bool) -> void:
	var site := _station(id, at.rotated_local(Vector3.UP, PI), 1.6, 20.0, running)
	var body := _joint(site, Vector3(0.34, -0.71, -0.19))
	for side: float in [-1, 1]:
		_piece(body, BOX, Vector3(side * 0.072, 0.10, 0), Vector3(0.112, 0.21, 0.15), "#4c5153")
	_piece(body, ROUND, Vector3(0, 0.35, 0), Vector3(0.30, 0.39, 0.23), "#866653")
	_piece(body, BOX, Vector3(-0.047, 0.33, 0.079), Vector3(0.21, 0.29, 0.072), "#695345")
	_piece(body, ROUND, Vector3(0, 0.64, 0), Vector3(0.20, 0.22, 0.21), "#c59e83")
	_piece(body, ROUND, Vector3(0.015, 0.71, -0.022), Vector3(0.217, 0.116, 0.206), "#6c5347")
	var hammer := _joint(site, Vector3(0.29, 0.12, -0.06), Motion.STRIKE)
	_piece(hammer, BOX, Vector3(-0.14, 0.033, 0.026), Vector3(0.31, 0.045, 0.052), OAK, Vector3(0, 0, -0.17))
	_piece(hammer, ROUND, Vector3(-0.052, 0.014, 0), Vector3(0.12, 0.10, 0.10), "#bd9076")
	_piece(hammer, BOX, Vector3(-0.31, 0.055, 0.06), Vector3(0.12, 0.12, 0.19), IRON)
	# Le lopin ne rougeoie que forge allumée ; les étincelles jaillissent à chaque coup.
	var blank := _joint(site, Vector3.ZERO, Motion.STILL)
	_piece(blank, BOX, Vector3.UP * 0.025, Vector3(0.27, 0.055, 0.080), "#ff9b55" if running else "#6f6767",
		Vector3(0, 0.14, 0), 0.9 if running else 0.0)
	for i in 5:
		var spark := _joint(site, Vector3.ZERO, Motion.EMBER, float(i))
		_piece(spark, ROUND, Vector3.ZERO, Vector3(0.074, 0.143, 0.074), "#ffce78", Vector3.ZERO, 1.0)


## Scie circulaire de la scierie, sur son chevalet devant l’atelier.
func _saw(id: String, at: Transform3D, running: bool) -> void:
	var site := _station(id, at, 1.0, 20.0, running)
	var stand := _joint(site, Vector3.ZERO)
	_piece(stand, BOX, Vector3(0, -0.17, 0.03), Vector3(0.49, 0.09, 0.19), WOOD)
	for x: float in [-0.18, 0.18]:
		_piece(stand, BOX, Vector3(x, -0.29, 0.03), Vector3(0.074, 0.27, 0.15), OAK)
	_piece(stand, BOX, Vector3(-0.30, -0.10, 0.03), Vector3(0.36, 0.11, 0.12), "#c7a46d")
	var blade := _joint(site, Vector3.ZERO, Motion.SAW)
	_piece(blade, DRUM, Vector3.ZERO, Vector3(0.46, 0.052, 0.46), "#929fa3", Vector3(PI * 0.5, 0, 0))
	for i in 10:
		var a := i * TAU / 10
		var radial := Vector3(cos(a), sin(a), 0)
		_piece(blade, BOX, radial * 0.229, Vector3(0.073, 0.073, 0.040), "#cbd2c7", Vector3(0, 0, a + 0.28))
	for i in 3:
		var a := i * TAU / 3 + 0.26
		_piece(blade, ROUND, Vector3(0.126 * cos(a), 0.126 * sin(a), 0.029), Vector3(0.053, 0.039, 0.014), IRON)
	_piece(blade, DRUM, Vector3(0, 0, 0.037), Vector3(0.107, 0.067, 0.107), BRASS, Vector3(PI * 0.5, 0, 0))


## Chèvre de la carrière (rangs II à IV) : la corde court sous la poulie et lève un bloc de pierre.
func _hoist(id: String, at: Transform3D, running: bool) -> void:
	var site := _station(id, at, 1.4, 18.0, running)
	var cord := _joint(site, Vector3(0, -0.02, 0.04), Motion.ROPE)
	_piece(cord, BOX, Vector3.DOWN * 0.5, Vector3(0.018, 1, 0.018), "#d0b38b")
	var block := _joint(site, Vector3(0, -0.02, 0.04), Motion.LOAD)
	_piece(block, BOX, Vector3.DOWN * 0.09, Vector3(0.24, 0.17, 0.20), "#b9b9ae")
	for side: float in [-1, 1]:
		_piece(block, BOX, Vector3(side * 0.07, -0.024, 0), Vector3(0.03, 0.05, 0.22), WOOD)


func _page(id: String, at: Transform3D, running: bool) -> void:
	var site := _station(id, at, 1.4, 17.0, running)
	var page := _joint(site, Vector3.ZERO, Motion.PAGE)
	_piece(page, BOX, Vector3(0.10, 0.008, 0), Vector3(0.20, 0.016, 0.26), "#e4d4a9")
	for i in 3:
		_piece(page, BOX, Vector3(0.09, 0.018, (i - 1) * 0.05), Vector3(0.14, 0.008, 0.012), "#a3987d")


## Serre lunaire : reflets qui courent sur la nef et voile de buée, seulement quand le poste produit.
func _greenhouse(id: String, at: Transform3D, span: float, running: bool) -> void:
	var site := _station(id, at, 1.6, 19.0, running)
	var panes := _joint(site, Vector3(0, -0.07, 0), Motion.GLASS)
	for side: float in [-1, 1]:
		_piece(panes, BOX, Vector3(0, -0.03, side * 0.13), Vector3(span * 0.78, 0.012, 0.11), "#bdf2e3",
			Vector3(side * 0.42, 0, 0), 0.9)
	var veil := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.2, 1.0)
	veil.mesh = quad
	var material := ShaderMaterial.new()
	material.shader = MIST
	material.render_priority = 1
	veil.material_override = material
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	veil.transform = Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 0.85, 1.0)), at.origin + Vector3.UP * 0.32)
	veil.extra_cull_margin = 1.0
	veil.visible = false
	veil.name = "Buee_" + id
	add_child(veil)
	mists.append({"id": id, "node": veil, "material": material, "station": site})


func _bees(id: String, at: Transform3D, running: bool) -> void:
	var site := _station(id, at, 1.4, 17.0, running)
	for i in 3:
		var insect := _joint(site, Vector3((i - 1) * 0.30, 0.20, 0.0), Motion.BEE, i * 1.8)
		_piece(insect, ROUND, Vector3.ZERO, Vector3(0.10, 0.06, 0.07), "#d9b469")
		_piece(insect, ROUND, Vector3(0, 0.04, 0), Vector3(0.06, 0.026, 0.12), "#e2ddc7")


## Lambrequin de l’auvent du marché : festons de toile qui battent au vent.
func _awning(id: String, at: Transform3D, span: float, tint: String, running: bool) -> void:
	var site := _station(id, at, 1.2, 18.0, running)
	var count := maxi(3, roundi(span / 0.13))
	for i in count:
		var x := (i + 0.5) * span / count - span * 0.5
		var flap := _joint(site, Vector3(x, 0, 0), Motion.AWNING, i * 0.7)
		_piece(flap, BOX, Vector3(0, -0.05, 0), Vector3(span / count * 0.92, 0.10, 0.012),
			tint if i % 2 == 0 else "#efe2c4")


func _fountain(at: Transform3D) -> void:
	var basin := _station("fontaine", at, 1.2, 21.0)
	# Quatre filets quittent la vasque supérieure et retombent dans le bassin de pierre.
	for i in 4:
		var angle := TAU * i / 4 + 0.22
		var direction := Vector3(cos(angle), 0, sin(angle))
		for k in 3:
			var drop := _joint(basin, direction * 0.165, Motion.DROP, k / 3.0 + i * 0.07)
			drop.origin.basis = Basis(Vector3.UP, -angle)
			_piece(drop, ROUND, Vector3.ZERO, Vector3(0.080, 0.107, 0.079), "#a7ded9", Vector3.ZERO, 0.40)


## Chantier : un palan lève un paquet de planches ; un ouvrier frappe au marteau. Retirés à la livraison.
func _builder(id: String, at: Transform3D, new_build: bool) -> void:
	var lift_at := Vector3(0.53, 1.52, -0.38) if new_build else Vector3(0.80, 1.70, 0.62)
	var lift := _station(id, at.translated_local(lift_at), 1.6, 20.0)
	var jib := _joint(lift, Vector3.ZERO)
	_piece(jib, BOX, Vector3(0.39, -0.10, -0.23), Vector3(0.080, 0.47, 0.080), OAK)
	_piece(jib, BOX, Vector3(0.195, 0, -0.115), Vector3(0.54, 0.080, 0.09), OAK, Vector3(0, 0.53, 0))
	_piece(jib, DRUM, Vector3.ZERO, Vector3(0.14, 0.08, 0.14), IRON, Vector3(0, 0, PI * 0.5))
	var rope := _joint(lift, Vector3.ZERO, Motion.ROPE)
	_piece(rope, BOX, Vector3.DOWN * 0.5, Vector3(0.032, 1, 0.032), "#d0b38b")
	var boards := _joint(lift, Vector3.ZERO, Motion.LOAD)
	_piece(boards, BOX, Vector3.DOWN * 0.06, Vector3(0.46, 0.13, 0.18), "#bb8d58")
	for x: float in [-0.13, 0.13]:
		_piece(boards, BOX, Vector3(x, -0.06, 0), Vector3(0.032, 0.15, 0.19), WOOD)
	var site := _station(id, at.translated_local(Vector3(-0.68, 0.06, 0.88) if new_build else Vector3(-0.92, 0.06, 1.10)), 1.65, 21.0)
	var body := _joint(site, Vector3.ZERO)
	for x: float in [-0.082, 0.082]:
		_piece(body, BOX, Vector3(x, 0.098, -0.04), Vector3(0.099, 0.19, 0.14), "#4c5153")
	_piece(body, ROUND, Vector3(0, 0.29, -0.06), Vector3(0.30, 0.34, 0.20), "#728b86")
	_piece(body, BOX, Vector3(0, 0.27, 0.014), Vector3(0.17, 0.21, 0.067), "#a57850")
	_piece(body, ROUND, Vector3(0, 0.52, -0.045), Vector3(0.182, 0.196, 0.18), "#c09a79")
	_piece(body, ROUND, Vector3(0, 0.59, -0.068), Vector3(0.22, 0.11, 0.21), "#8c624b")
	var arm := _joint(site, Vector3(0.143, 0.402, -0.047), Motion.HAMMER)
	_piece(arm, BOX, Vector3(0, -0.038, 0.077), Vector3(0.084, 0.085, 0.18), "#728b86", Vector3(0.31, 0, 0))
	_piece(arm, ROUND, Vector3(0, -0.063, 0.16), Vector3(0.089, 0.087, 0.092), "#c09a79")
	_piece(arm, BOX, Vector3(0, 0.061, 0.188), Vector3(0.041, 0.29, 0.047), OAK, Vector3(0.17, 0, 0))
	_piece(arm, BOX, Vector3(0, 0.193, 0.21), Vector3(0.105, 0.087, 0.19), IRON)


# --- Échantillonnage --------------------------------------------------------------------------------

## active : la rue s’anime. Au repos (mouvement réduit, économie d’énergie, arrière-plan), les pièces
## cuites reviennent à leur pose et seules les pièces fixes restent dessinées.
func sample(t: float, camera: Camera3D, width: float, active: bool) -> void:
	if camera == null or width >= STREET_WIDTH:
		if visible:
			used.fill(0)
			for pool in pools:
				pool.visible_instance_count = 0
			for veil: Dictionary in mists:
				(veil["node"] as Node3D).visible = false
			for site in stations:
				site.emitted = 0
		visible = false
		visible_stations = 0
		_previous_frame = Vector2(-1, -1)
		_sample_pivots(t, camera, width, false)
		return
	var tick := floori(t * 24.0) if active else -1
	var view := camera.global_transform
	var frame := Vector2(width, camera.size)
	if _previous_tick == tick and _previous_view == view and _previous_frame == frame:
		return
	_previous_tick = tick
	_previous_view = view
	_previous_frame = frame
	updates += 1
	visible = true
	visible_stations = 0
	used.fill(0)
	for site in stations:
		site.emitted = 0
		if not _in_view(site.frame.origin, site.radius, view, frame, camera) or width > site.limit:
			continue
		visible_stations += 1
		var running := active and site.working
		for joint in site.joints:
			site.emitted += _sample_joint(joint, t, running)
	for k in pools.size():
		pools[k].visible_instance_count = used[k]
	for veil: Dictionary in mists:
		var site: Station = veil["station"]
		var node: Node3D = veil["node"]
		node.visible = active and site.working and _in_view(node.position, 1.4, view, frame, camera)
		if node.visible:
			site.emitted += 1
			(veil["material"] as ShaderMaterial).set_shader_parameter(&"clock", t)
	_sample_pivots(t, camera, width, active)


func _sample_pivots(t: float, camera: Camera3D, width: float, active: bool) -> void:
	var view := camera.global_transform if camera != null else Transform3D()
	var frame := Vector2(width, camera.size if camera != null else 0.0)
	for pivot in pivots:
		if not is_instance_valid(pivot.node):
			continue
		var running := active and pivot.working
		if running and camera != null:
			running = _in_view(pivot.node.global_position if pivot.node.is_inside_tree() else pivot.rest.origin,
				pivot.radius, view, frame, camera)
			if not running:
				# Hors champ : la pièce garde sa pose, rien n’est recalculé.
				continue
		var clock := t * pivot.speed + pivot.phase
		var pose := pivot.rest
		if running:
			match pivot.turn:
				Turn.SPIN_X:
					pose = pivot.rest.rotated_local(Vector3.RIGHT, clock)
				Turn.SPIN_Z:
					pose = pivot.rest.rotated_local(Vector3.BACK, clock)
				Turn.SWEEP_Y:
					pose = pivot.rest.rotated_local(Vector3.UP, 0.42 * sin(clock))
				Turn.CHOP:
					pose = pivot.rest.rotated_local(Vector3.BACK, 0.95 * pow(0.5 + 0.5 * cos(clock * 3.2), 3.0))
		# Une pièce au repos n’est pas réécrite : rien ne demande d’image au moteur.
		if not pivot.node.transform.is_equal_approx(pose):
			pivot.node.transform = pose


func _in_view(at: Vector3, radius: float, view: Transform3D, frame: Vector2, camera: Camera3D) -> bool:
	var offset := at - view.origin
	if absf(offset.dot(view.basis.x)) > frame.x * 0.5 + radius:
		return false
	if absf(offset.dot(view.basis.y)) > frame.y * 0.5 + radius:
		return false
	var depth := -offset.dot(view.basis.z)
	return depth + radius >= camera.near and depth - radius <= camera.far


## Renvoie le nombre de pièces émises (fumée, vapeur, étincelles, gouttes, abeilles) par ce joint.
func _sample_joint(joint: Joint, t: float, running: bool) -> int:
	var clock := t if running else 0.0
	var pose := joint.origin
	var p := joint.phase
	var intensity := 1.0
	var opacity := 1.0
	match joint.motion:
		Motion.WHEEL: pose = pose.rotated_local(Vector3.BACK, clock * 0.67)
		Motion.SAW: pose = pose.rotated_local(Vector3.BACK, clock * 5.7)
		Motion.HAMMER: pose = pose.rotated_local(Vector3.RIGHT, 0.16 + 1.14 * pow(0.5 + 0.5 * cos(clock * 4.9), 2.1))
		Motion.STRIKE: pose = pose.rotated_local(Vector3.BACK, -0.28 + 0.84 * cos(TAU * clock / 1.10))
		Motion.PAGE: pose = pose.rotated_local(Vector3.BACK, 0.18 + 2.50 * pow(0.5 - 0.5 * cos(clock * 1.21), 3.0))
		Motion.AWNING:
			pose = pose.rotated_local(Vector3.RIGHT, 0.16 * sin(clock * 2.3 + p) + 0.06 * sin(clock * 3.7 + p * 1.3))
		Motion.BEE:
			if not running:
				return 0
			pose = pose.translated_local(Vector3(0.21 * cos(clock * 2 + p), 0.13 * sin(clock * 2.7 + p), 0.30 * sin(clock * 1.7 + p)))
		Motion.SMOKE, Motion.EXHAUST, Motion.STEAM:
			if not running:
				return 0
			var steam := joint.motion == Motion.STEAM
			var q := fposmod(clock * (0.63 if steam else 0.36) + p, 1.0)
			var rise := 1.35 if joint.motion == Motion.EXHAUST else (0.74 if steam else 1.02)
			var drift := (0.30 * q + 0.75 * q * q) if joint.motion == Motion.EXHAUST else 0.39 * q * q
			var size := 0.82 if steam else 1.0
			pose = pose.translated_local(Vector3(drift, 0.09 + q * rise, 0.083 * sin(q * TAU)))
			pose = pose.rotated_local(Vector3.BACK, -0.24 * q)
			pose = pose.scaled_local(Vector3.ONE * size * (0.40 + 0.84 * q))
			opacity = smoothstep(0, 0.12, q) * (1.0 - smoothstep(0.62, 1.0, q))
		Motion.EMBER:
			if not running:
				return 0
			var q := fposmod(clock - 0.010 * p, 1.10) / 0.38
			if q >= 1.0:
				return 0
			var direction := Vector3(cos(p * 1.62 + 0.3), 0, sin(p * 1.62 + 0.3))
			pose = pose.translated_local(direction * (0.45 + 0.10 * p) * q + Vector3.UP * (0.83 + 0.11 * p) * q * (1.9 - 2.0 * q))
			pose = pose.rotated_local(Vector3.BACK, -direction.x * (0.52 + q))
			pose = pose.scaled_local(Vector3.ONE * (1.0 - q * 0.72))
		Motion.DROP:
			if not running:
				return 0
			var q := fposmod(clock * 1.2 + p, 1.0)
			pose = pose.translated_local(Vector3(0.29 * q, 0.25 * q - 0.54 * q * q, 0))
		Motion.GLASS:
			intensity = 0.68 + 0.32 * sin(clock * 1.9) if running else 0.0
			if not running:
				return 0
		Motion.LOAD, Motion.ROPE:
			var length := 0.43 + 0.24 * sin(clock * 1.15)
			if joint.motion == Motion.ROPE:
				pose = pose.scaled_local(Vector3(1, length, 1))
			else:
				pose = pose.translated_local(Vector3.DOWN * length)
	for piece in joint.pieces:
		var k := piece.kind
		var color := piece.color
		color.a *= opacity
		if intensity != 1.0:
			color = Color(color.r * intensity, color.g * intensity, color.b * intensity, color.a * intensity)
		pools[k].set_instance_transform(used[k], pose * piece.pose)
		pools[k].set_instance_color(used[k], color)
		used[k] += 1
	return joint.pieces.size() if joint.motion in EMITTERS or joint.motion == Motion.GLASS else 0


# --- Lecture pour les tests et la recette -----------------------------------------------------------

## Pièces émises au dernier échantillon par un site (fumée, vapeur, étincelles, gouttes, buée, reflets).
func emissions(id: String) -> int:
	var total := 0
	for site in stations:
		if site.id == id:
			total += site.emitted
	return total


## Une pièce cuite du site a quitté sa pose de repos (roue, ailes, lunette, hache).
func turning(id: String) -> bool:
	for pivot in pivots:
		if pivot.id == id and is_instance_valid(pivot.node) and not pivot.node.transform.is_equal_approx(pivot.rest):
			return true
	return false


func has_station(id: String) -> bool:
	for site in stations:
		if site.id == id:
			return true
	for pivot in pivots:
		if pivot.id == id:
			return true
	return false


## Postes animés du site : true s’il travaille (production effective).
func station_working(id: String) -> bool:
	for site in stations:
		if site.id == id:
			return site.working
	for pivot in pivots:
		if pivot.id == id:
			return pivot.working
	return false
