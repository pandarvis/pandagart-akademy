extends TextureRect

const Motion = preload("res://scripts/ui_motion.gd")
const PATH := "res://assets/heroes/familiers/"
const NAMES := {
	"flamme": "Tisonnière", "runes": "Marge", "vie": "Goutte-Jonc", "agathe": "Pannette",
	"givre": "Ourlet", "ombre": "Entaille", "silve": "Bouterolle", "izel": "Ménisque",
	"constance": "Reprise", "bastien": "Rondelle", "aubin": "Demi-Mesure", "ysee": "Double-Coup",
}
const POSE_INTERVAL := 0.18

var _rest: Texture2D
var _poses: Array[Texture2D] = []
var _pose := 0
var _elapsed := 0.0


func setup(id: String) -> void:
	name = "Familier_" + id
	_rest = load(PATH + id + ".svg")
	texture = _rest
	custom_minimum_size = Vector2(90, 90)
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if Motion.has_movement():
		_poses.append(load(PATH + "poses/" + id + "-geste.svg"))
		var recovery := PATH + "poses/" + id + "-retour.svg"
		if ResourceLoader.exists(recovery, "Texture2D"):
			_poses.append(load(recovery))
		var timer := Timer.new()
		timer.wait_time = 0.22
		timer.autostart = true
		timer.timeout.connect(func() -> void:
			timer.start(3.8)
			_gesture())
		add_child(timer)


func _ready() -> void:
	set_process(false)


func _gesture() -> void:
	if (not is_visible_in_tree() or OS.low_processor_usage_mode
			or not RenderingServer.render_loop_enabled or not Motion.has_movement()):
		return
	_pose = 0
	_elapsed = 0.0
	texture = _poses[_pose]
	set_process(true)


func _process(delta: float) -> void:
	if (not is_visible_in_tree() or OS.low_processor_usage_mode
			or not RenderingServer.render_loop_enabled or not Motion.has_movement()):
		_rest_pose()
		return
	_elapsed += delta
	if _elapsed < POSE_INTERVAL:
		return
	_elapsed = 0.0
	_pose += 1
	if _pose == _poses.size():
		_rest_pose()
	else:
		texture = _poses[_pose]


func _rest_pose() -> void:
	texture = _rest
	set_process(false)
