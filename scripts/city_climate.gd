extends RefCounted
## Éphéméride de la vallée. Les heures sont civiles et locales, les saisons celles de l'hémisphère Nord.
## Le calendrier choisit les averses, sans réseau ni donnée de localisation.

# Heure, soleil, lumière diffuse, zénith, horizon, énergie directe, diffuse, nuit, élévation.
const LIGHT := [
	[0.0, "#8caef4", "#879fd6", "#101936", "#354569", 0.30, 0.36, 1.0, 41.0],
	[4.5, "#8caef4", "#879fd6", "#101936", "#354569", 0.30, 0.36, 1.0, 41.0],
	[6.25, "#ffadb0", "#b4a1bf", "#766c9e", "#ffae9a", 0.98, 0.64, 0.16, 29.0],
	[9.0, "#ffe4c1", "#c5d3d5", "#85a7c7", "#f7debd", 1.0, 0.69, 0.0, 52.0],
	[13.0, "#fff5db", "#c4d6e1", "#598fbf", "#d9e8ef", 0.96, 0.65, 0.0, 62.0],
	[16.0, "#ffe4bf", "#b9c9de", "#7898c2", "#ffdab2", 1.02, 0.64, 0.0, 49.0],
	[18.5, "#ffba76", "#bcabcd", "#785f92", "#ffa36d", 1.14, 0.61, 0.16, 30.0],
	[20.0, "#dda3bd", "#928db7", "#41446e", "#cf8296", 0.67, 0.54, 0.55, 30.0],
	[22.0, "#8caef4", "#879fd6", "#101936", "#354569", 0.30, 0.36, 1.0, 41.0],
	[24.0, "#8caef4", "#879fd6", "#101936", "#354569", 0.30, 0.36, 1.0, 41.0],
]

var local_clock := Callable()
var weather_override := ""
var weather_enabled := true
var next_read := 0
var minute_key := ""
var now: Dictionary
var night := 0.0
var rain := 0.0
var snow := 0.0
var autumn := 0.0
var mist := 0.0
var sunset := Color.WHITE
var particles := 0
var canvas := ShaderMaterial.new()
var celebration_file := ""
var celebration_evening := ""
var celebrated_rank := 0
var aurora := 0.0
var summer := false


func remember_city(folder: String, founded_at: int) -> void:
	# Une donnée de présentation par fondation. Les sauvegardes de la simulation restent indépendantes.
	var key := "user://veillees/%s.cfg" % (folder + "|" + str(founded_at)).sha256_text()
	if key == celebration_file:
		return
	celebration_file = key
	celebration_evening = ""
	celebrated_rank = 0
	aurora = 0.0
	minute_key = ""
	next_read = 0
	var memo := ConfigFile.new()
	if memo.load(celebration_file) == OK:
		celebration_evening = str(memo.get_value("fete", "soir", ""))
		celebrated_rank = int(memo.get_value("fete", "rang", 0))


func evening_key() -> String:
	var civil := Time.get_unix_time_from_datetime_dict(now)
	if int(now.hour) < 5:
		civil -= 86400
	return Time.get_date_string_from_unix_time(civil)


func confirm_age(rank: int) -> bool:
	if rank <= celebrated_rank or now.is_empty():
		return false
	celebrated_rank = rank
	celebration_evening = evening_key()
	if not celebration_file.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(celebration_file.get_base_dir()))
		var memo := ConfigFile.new()
		memo.set_value("fete", "soir", celebration_evening)
		memo.set_value("fete", "rang", rank)
		memo.save(celebration_file)
	return true


func install(stage: Control) -> void:
	canvas.shader = preload("res://scripts/city_weather.gdshader")
	var layer := ColorRect.new()
	layer.name = "Precipitations"
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.material = canvas
	stage._viewport.add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.hide()


func read_clock() -> bool:
	var ticks := Time.get_ticks_msec()
	if ticks < next_read:
		return false
	next_read = ticks + 15000
	now = local_clock.call() if local_clock.is_valid() else Time.get_datetime_dict_from_system(false)
	var key := "%s-%s-%s %s:%s/%s" % [now.year, now.month, now.day, now.hour, now.minute, weather_override]
	if key == minute_key:
		return false
	minute_key = key
	return true


func palette(stage: Control, base: Dictionary) -> Dictionary:
	var hour := float(now.hour) + float(now.minute) / 60.0
	var i := 1
	while hour > float(LIGHT[i][0]):
		i += 1
	var a: Array = LIGHT[i - 1]
	var b: Array = LIGHT[i]
	var t := smoothstep(float(a[0]), float(b[0]), hour)
	var month := int(now.month)
	summer = month in [6, 7, 8]
	var winter := weather_enabled and month in [12, 1, 2]
	autumn = 1.0 if weather_enabled and month in [9, 10, 11] else 0.0
	snow = 1.0 if winter else 0.0
	var slot := int(now.hour) / 4
	var seed_value := hash([now.year, now.month, now.day, slot])
	var weather := weather_override if weather_enabled else "clair"
	if weather.is_empty():
		weather = ("neige" if winter else "pluie") if posmod(seed_value, 9) < 3 else "clair"
	rain = 1.0 if weather == "pluie" else 0.0
	particles = 1 if rain > 0 else (2 if weather == "neige" else (3 if autumn > 0 else 0))
	night = lerpf(a[7], b[7], t)
	mist = smoothstep(4.5, 6.1, hour) * (1.0 - smoothstep(7.5, 9.0, hour)) * (1.0 - rain) if weather_enabled else 0.0
	var sun := Color(a[1]).lerp(Color(b[1]), t)
	var ambient := Color(a[2]).lerp(Color(b[2]), t)
	var zenith := Color(a[3]).lerp(Color(b[3]), t)
	sunset = Color(a[4]).lerp(Color(b[4]), t)
	var colors := base.duplicate()
	colors.sun = sun.lerp(Color("#bac8d7"), rain * 0.57).lerp(Color("#d4e5f4"), snow * (1.0 - night) * 0.52)
	colors.ambient = ambient.lerp(Color("#a2b3c2"), rain * 0.36)
	colors.energy = lerpf(a[5], b[5], t) * (1.0 - rain * 0.40) * (1.0 - snow * 0.15) * (0.9 + float(base.energy) * 0.1)
	var sky: ShaderMaterial = stage._atmosphere.sky.sky_material
	sky.set_shader_parameter("zenith", zenith.lerp(Color("#667c91"), rain * 0.52))
	sky.set_shader_parameter("horizon", sunset.lerp(Color("#acb9bb"), rain * 0.48))
	sky.set_shader_parameter("night", night)
	aurora = night * (1.0 - rain) if celebration_evening == evening_key() and (hour > 17.0 or hour < 5.0) else 0.0
	sky.set_shader_parameter("aurora", aurora)
	stage._atmosphere.ambient_light_energy = lerpf(a[6], b[6], t) * (1.0 - snow * 0.09)
	var azimuth := lerpf(-18, -77, smoothstep(5.5, 19.5, hour))
	stage._sun.rotation_degrees = Vector3(-lerpf(a[8], b[8], t), lerpf(azimuth, -52.0, night), 0)
	stage._sun.shadow_opacity = lerpf(0.83, 0.54, rain)
	colors.leaf = (base.leaf as Color).lerp(Color("#ae492d"), autumn * 0.82).lerp(Color("#667c79"), snow * 0.60)
	colors.leaf_highlight = (base.leaf_highlight as Color).lerp(Color("#eea843"), autumn * 0.90).lerp(Color("#cfdfdf"), snow * 0.88)
	colors.roof = (base.roof as Color).lerp(Color("#bdd0db"), snow * 0.70)
	colors.roof_trim = (base.roof_trim as Color).lerp(Color("#e1ebeb"), snow * 0.85)
	stage._ground_material.set_shader_parameter("snow", snow)
	stage._ground_material.set_shader_parameter("autumn", autumn)
	for paving: ShaderMaterial in [stage._streets.street, stage._streets.square, stage._streets.forecourt]:
		paving.set_shader_parameter("wet", rain)
		paving.set_shader_parameter("snow", snow)
		paving.set_shader_parameter("sky_tint", sunset)
	var water: ShaderMaterial = stage._streets.water
	water.set_shader_parameter("sunset", sunset)
	water.set_shader_parameter("wet", rain)
	water.set_shader_parameter("night", night)
	var bank_mist: MeshInstance3D = stage._streets.morning_mist
	bank_mist.visible = mist > 0.01
	bank_mist.material_override.set_shader_parameter("amount", mist)
	stage.Kit.MATERIALS[stage.Kit.ARDOISE].set_shader_parameter("snow", snow)
	stage.Kit.MATERIALS[stage.Kit.ARDOISE].set_shader_parameter("wet", rain)
	stage.Kit.MATERIALS[stage.Kit.VITRAGE].set_shader_parameter("glow", 0.32 + night * 1.05)
	for lamp: Node in stage._field.find_children("*", "OmniLight3D", true, false):
		if lamp.has_meta("day_energy"):
			lamp.light_energy = float(lamp.get_meta("day_energy")) * (0.34 + 1.55 * night)
	for material: StandardMaterial3D in stage._materials.values():
		if material.emission_enabled:
			material.emission_energy_multiplier = 0.36 + night * 0.72
	return colors


func sample(stage: Control, active: bool) -> void:
	if aurora > 0.01 and active:
		stage._atmosphere.sky.sky_material.set_shader_parameter("veille", stage.ambience_clock)
	var layer: ColorRect = stage._viewport.get_node("Precipitations")
	layer.visible = particles != 0 and active
	if layer.visible:
		canvas.set_shader_parameter("kind", particles)
		canvas.set_shader_parameter("clock", stage.ambience_clock)
	if mist > 0.01:
		stage._streets.morning_mist.material_override.set_shader_parameter("clock", stage.ambience_clock)
