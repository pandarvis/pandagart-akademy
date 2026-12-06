extends Node
## Démarrage — relevé des 30 premières secondes de jeu après l’écran de chargement, sur l’appareil.
##
## Posé sous la racine à l’ouverture de la partie (boot_preparation.gd, enter_game), il note la durée de
## chaque image et la pire image de quatre moments : l’entrée dans la cité, le premier pincement, la
## première ouverture de la carte et le premier passage d’âge (une fenêtre de 2 s, 4 s pour le passage).
## Il ne touche à rien : il lit l’état de la partie à chaque image. Le relevé rejoint
## boot_preparation.last_report["jeu"] ; le banc de la cité (city_bench.gd) le reprend, sur iPhone
## comme sur PC. Au repos, Godot espace ses images jusqu’à 33 ms : seules les images plus longues sont
## des à-coups.

const Preparation = preload("res://scripts/boot/boot_preparation.gd")
const WINDOW_SECONDS := 30.0
const MOMENT_SECONDS := {"entree": 2.0, "pincement": 2.0, "carte": 2.0, "passage": 4.0}
const MOMENT_NAMES := {"entree": "Entrée dans la cité", "pincement": "Premier pincement",
	"carte": "Ouverture de la carte", "passage": "Premier passage d’âge"}

var game: Node
var _started := 0
var _last := 0
var _worst := 0.0
var _frames := 0
var _slow := 0
## {moment: {"at": s, "until": s, "worst_ms": ms}}
var _moments := {}


static func watch(target: Node) -> Node:
	var tree := target.get_tree()
	if tree == null:
		return null
	var existing := tree.root.get_node_or_null("ReleveDemarrage")
	if existing != null:
		return existing
	var watcher: Node = load("res://scripts/boot/startup_watch.gd").new()
	watcher.name = "ReleveDemarrage"
	watcher.game = target
	tree.root.add_child.call_deferred(watcher)
	return watcher


func _ready() -> void:
	process_priority = 1000
	# Le relevé part du toucher « Entrer à l’Académie » : la mise en place de la partie compte dans la
	# première image de l’entrée.
	var now := Time.get_ticks_usec()
	_started = Preparation.entry_usec if Preparation.entry_usec > 0 and now - Preparation.entry_usec < 10_000_000 else now
	_last = _started
	_open("entree", 0.0)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var frame_ms := (now - _last) / 1000.0
	_last = now
	var t := (now - _started) / 1_000_000.0
	_frames += 1
	_worst = maxf(_worst, frame_ms)
	if frame_ms > 50.0:
		_slow += 1
	# Le geste ou l’écran repéré à cette image a coûté cette image : il compte dans son moment.
	_spot(t - frame_ms / 1000.0)
	for id: String in _moments:
		var moment: Dictionary = _moments[id]
		if t <= float(moment["until"]):
			moment["worst_ms"] = maxf(float(moment["worst_ms"]), frame_ms)
			moment["frames"] = int(moment["frames"]) + 1
	_publish()
	if t >= WINDOW_SECONDS:
		queue_free()


## Repère les premiers gestes et écrans de la partie.
func _spot(t: float) -> void:
	if not is_instance_valid(game):
		return
	if not _moments.has("carte") and String(game.get("view")) == "territoires":
		_open("carte", t)
	var city: Object = game.get("city")
	var stage: Object = city.get("stage") if city != null else null
	if stage == null or not is_instance_valid(stage):
		return
	if not _moments.has("pincement"):
		var touches: Variant = stage.get("_touch_points")
		if touches is Dictionary and (touches as Dictionary).size() >= 2:
			_open("pincement", t)
	if not _moments.has("passage") and stage.has_method("age_transition_active") and stage.age_transition_active():
		_open("passage", t)


func _open(id: String, t: float) -> void:
	_moments[id] = {"at": snappedf(t, 0.01), "until": t + float(MOMENT_SECONDS[id]), "worst_ms": 0.0, "frames": 0}


func _publish() -> void:
	var moments := {}
	for id: String in _moments:
		var moment: Dictionary = _moments[id]
		moments[id] = {"name": MOMENT_NAMES[id], "at_s": moment["at"], "worst_ms": snappedf(float(moment["worst_ms"]), 0.1),
			"frames": moment["frames"]}
	Preparation.last_report["jeu"] = {"seconds": snappedf(minf(WINDOW_SECONDS, (_last - _started) / 1_000_000.0), 0.1),
		"worst_ms": snappedf(_worst, 0.1), "frames": _frames, "slow_frames": _slow, "moments": moments}


## Résumé lisible (banc de la cité).
static func as_text(report: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	if report.is_empty():
		lines.append("Démarrage : pas d’écran de chargement dans ce lancement")
		return lines
	lines.append("Démarrage : chargement %.0f ms (pire image %.0f ms, %d images)" % [float(report.get("total_ms", 0.0)),
		float(report.get("worst_frame_ms", 0.0)), int(report.get("frames", 0))])
	var steps: Dictionary = report.get("steps", {})
	if not steps.is_empty():
		var parts := PackedStringArray()
		for step: String in steps:
			parts.append("%s %.0f ms" % [step, steps[step]])
		lines.append("  étapes " + ", ".join(parts))
	var play: Dictionary = report.get("jeu", {})
	if play.is_empty():
		return lines
	lines.append("  %.0f premières secondes de jeu : pire image %.1f ms, %d images de plus de 50 ms" % [
		float(play["seconds"]), float(play["worst_ms"]), int(play["slow_frames"])])
	for id: String in ["entree", "pincement", "carte", "passage"]:
		if play["moments"].has(id):
			var moment: Dictionary = play["moments"][id]
			lines.append("  %s (à %.1f s) : pire image %.1f ms" % [moment["name"], moment["at_s"], moment["worst_ms"]])
	return lines
