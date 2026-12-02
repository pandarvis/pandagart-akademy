extends RefCounted
## Converts monotonic elapsed time to world time. Wall time is only a save/restart anchor.

const MAX_FACTOR := 1000
const ENVIRONMENT := "PANDAGART_TIME_SCALE"

var speed: int
var _simulation_anchor := 0
var _tick_anchor := 0


func _init(time_scale: int) -> void:
	speed = clampi(time_scale, 1, MAX_FACTOR)


static func configured_factor() -> int:
	return factor(OS.get_cmdline_user_args(), OS.get_environment(ENVIRONMENT),
		OS.has_feature("ios"), OS.is_debug_build())


static func factor(args: PackedStringArray, environment: String, ios: bool, debug: bool) -> int:
	if ios or not debug:
		return 1
	var value := environment
	for arg: String in args:
		if arg.begins_with("--time-scale="):
			value = arg.trim_prefix("--time-scale=")
	if not value.is_valid_int():
		return 1
	var parsed := value.to_int()
	return parsed if parsed >= 1 and parsed <= MAX_FACTOR else 1


static func seconds(real_msec: int, time_scale: int) -> int:
	@warning_ignore("integer_division")
	return maxi(0, real_msec) * time_scale / 1000


func start(simulation_time: int, tick_msec: int) -> void:
	_simulation_anchor = simulation_time
	_tick_anchor = tick_msec


func timestamp(tick_msec: int) -> int:
	return _simulation_anchor + seconds(tick_msec - _tick_anchor, speed)


func elapsed_msec_at(simulation_time: int) -> int:
	@warning_ignore("integer_division")
	return (maxi(0, simulation_time - _simulation_anchor) * 1000 + speed - 1) / speed
