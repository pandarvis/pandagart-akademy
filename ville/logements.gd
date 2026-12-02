extends MultiMeshInstance3D
## Les carreaux partagent un seul matériau et la même horloge que le reste de la rue.
var windows: Array[Transform3D] = []
var last_view := Transform3D()
var last_width := -1.0
var last_height := -1.0
var last_time := -1.0

func _init() -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = BoxMesh.new()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """shader_type spatial;
	render_mode unshaded, shadows_disabled;
	uniform float clock = 0.0;
	varying float phase;
	varying float pace;
	varying vec2 pane;
	void vertex() {
		pane = VERTEX.xy;
		phase = INSTANCE_CUSTOM.r * 6.28318;
		pace = INSTANCE_CUSTOM.g;
	}
	void fragment() {
		float glow = smoothstep(-0.2, 0.38, sin(phase + clock * (0.25 + 0.17 * pace)));
		vec3 amber = mix(vec3(0.91,0.47,0.20), vec3(1.0,0.77,0.44), pace);
		vec3 glass = mix(vec3(0.28,0.32,0.32), amber, glow);
		float divider = 1.0 - smoothstep(0.025,0.065,min(abs(pane.x),abs(pane.y - 0.13)));
		ALBEDO = mix(glass, glass * 0.6, divider);
	}"""
	material_override = mat

func configure(frames: Array[Transform3D]) -> void:
	windows.assign(frames)
	multimesh.instance_count = windows.size()
	multimesh.visible_instance_count = 0
	last_width = -1.0

func sample(t: float, camera: Camera3D, width: float, active: bool) -> void:
	if camera == null: return
	var view := camera.global_transform
	if last_view!=view or last_width!=width or last_height!=camera.size:
		last_view = view
		last_width = width
		last_height = camera.size
		var count := 0
		for frame in windows:
			var offset := frame.origin-view.origin
			if absf(offset.dot(view.basis.x))>width*.5+.28: continue
			if absf(offset.dot(view.basis.y))>camera.size*.5+.28: continue
			var depth := -offset.dot(view.basis.z)
			if depth < camera.near or depth > camera.far: continue
			# Un même foyer retrouve ses horaires après une extension du quartier.
			var seed_value := roundi(frame.origin.x*71+frame.origin.z*43)
			multimesh.set_instance_transform(count,frame)
			multimesh.set_instance_custom_data(count,Color(posmod(seed_value,97)/97.0,posmod(seed_value,31)/31.0,0,1))
			count += 1
		multimesh.visible_instance_count = count
		visible = count>0
	if visible and (active or last_time<0.0) and last_time!=t:
		last_time = t
		material_override.set_shader_parameter("clock",t)
