extends MapBase
## 3D background of the main menu: a night-time neon arena. The heroes stand on
## glossy stage podiums with animated holo-floors, framed by a lighting truss
## with LED pylons; wet ground reflects the neon, low haze drifts over the floor
## and the city skyline glows in the distance.

const HOLO_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec4 col : source_color = vec4(0.2, 0.85, 1.0, 1.0);
uniform vec4 col2 : source_color = vec4(1.0, 0.3, 0.55, 1.0);
uniform float strength = 0.55;
float hex(vec2 p) {
	p.x *= 1.1547;
	p.y += mod(floor(p.x), 2.0) * 0.5;
	p = abs(fract(p) - 0.5);
	return abs(max(p.x * 1.5 + p.y, p.y * 2.0) - 1.0);
}
void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r = length(c);
	if (r > 1.0) discard;
	float a = atan(c.y, c.x);
	float h = smoothstep(0.06, 0.0, hex(c * 6.0));
	float sweep = pow(fract((a / 6.2831) - TIME * 0.12), 8.0);
	float rings = smoothstep(0.015, 0.0, abs(fract(r * 3.0 - TIME * 0.25) - 0.5) - 0.47);
	float edge = smoothstep(0.86, 0.98, r) * (1.0 - smoothstep(0.98, 1.0, r));
	float fade = 1.0 - smoothstep(0.55, 1.0, r) * 0.5;
	vec3 c1 = mix(col.rgb, col2.rgb, 0.5 + 0.5 * sin(a * 2.0 + TIME * 0.4));
	vec3 e = col.rgb * (h * 0.22 * fade + edge * 0.9) + c1 * (sweep * 0.5 * (0.3 + h) + rings * 0.35);
	ALBEDO = e * strength;
}
"""

const HAZE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 col : source_color = vec4(0.55, 0.45, 0.8, 1.0);
uniform float amount = 0.08;
uniform float speed = 0.02;
uniform sampler2D noise_tex : repeat_enable, filter_linear;
void fragment() {
	vec2 uv = UV * 3.0;
	float n = texture(noise_tex, uv + vec2(TIME * speed, TIME * speed * 0.6)).r;
	n *= texture(noise_tex, uv * 0.6 - vec2(TIME * speed * 0.7, 0.0)).r;
	vec2 c = UV * 2.0 - 1.0;
	float edge = 1.0 - smoothstep(0.35, 1.0, length(c));
	ALBEDO = col.rgb * n * n * 2.5 * amount * edge;
}
"""

var holo_mats: Array[ShaderMaterial] = []


func build() -> void:
	map_title = "MENU"
	setup_environment({
		"sky_top": Color(0.025, 0.035, 0.11), "sky_horizon": Color(0.62, 0.3, 0.5),
		"ground_bottom": Color(0.03, 0.03, 0.05), "sun_rot": Vector3(-10, 200, 0),
		"sun_color": Color(1.0, 0.55, 0.5), "sun_energy": 0.55, "fog_color": Color(0.24, 0.17, 0.34),
		"fog_density": 0.022, "ambient": 0.32, "ambient_color": Color(0.55, 0.6, 0.95), "exposure": 1.05,
		"glow": 1.15, "saturation": 1.18, "contrast": 1.1,
	})
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.9
	# ---- ground: dark asphalt, wet and glossy around the stage
	horizon_ground(Color(0.07, 0.07, 0.09))
	box(Vector3(0, -0.5, 0), Vector3(200, 1.0, 200), mat(Color(0.1, 0.1, 0.12), 0.55, 0.1, 0.0, true))
	var wet := mat(Color(0.05, 0.055, 0.07), 0.08, 0.35)
	cylinder(Vector3(0.3, 0.0, -1.2), 9.0, 0.012, wet, false, 64)
	# ---- stage podiums
	_podium(Vector3(0, 0, 0), 2.4, 0.26, Color(0.2, 0.85, 1.0), Color(1.0, 0.3, 0.6))
	_podium(Vector3(-1.1, 0, -2.6), 1.2, 0.18, Color(0.3, 0.6, 1.0), Color(0.2, 0.85, 1.0))
	_podium(Vector3(1.9, 0, -3.4), 1.2, 0.18, Color(1.0, 0.35, 0.35), Color(1.0, 0.6, 0.3))
	# floor guide lights leading to the stage
	var amber := emissive(Color(1.0, 0.7, 0.25), 2.2)
	for i in 7:
		var z := 2.2 + i * 1.6
		deco(Vector3(-3.4, 0.02, z), Vector3(0.9, 0.04, 0.12), amber)
		deco(Vector3(3.6, 0.02, z), Vector3(0.9, 0.04, 0.12), amber)
	# ---- lighting truss: two LED pylons and a beam with spotlights
	_truss(Vector3(-4.6, 0, -8.5), Vector3(6.2, 0, -9.5), 7.5)
	# ---- props, pushed back so they frame instead of clutter
	container(Vector3(-11, 0, -7), 0.35, Color(0.12, 0.3, 0.6), 2)
	container(Vector3(-15, 0, -3), 1.2, Color(0.7, 0.45, 0.12))
	container(Vector3(-12, 0, -13), 0.1, Color(0.15, 0.42, 0.28), 3)
	building(Vector3(15, 0, -13), Vector3(12, 9, 10), mat(Color(0.3, 0.32, 0.36), 0.7, 0.3), glass_mat(Color(1.0, 0.8, 0.5), 1.6), {"rot": -0.5, "floor_h": 4.0})
	container(Vector3(10.5, 0, -7), -0.4, Color(0.6, 0.18, 0.14), 2)
	crate(Vector3(-6.4, 0, -4.8), 1.1, 0.4)
	crate(Vector3(-6.2, 1.1, -4.7), 0.9, 0.1)
	lamp_post(Vector3(-7.5, 0, -2.5), true, Color(0.5, 0.8, 1.0))
	lamp_post(Vector3(8.5, 0, -4.0), true, Color(1.0, 0.55, 0.6))
	# ---- skyline
	var lit := glass_mat(Color(1.0, 0.8, 0.55), 1.9)
	var lit2 := glass_mat(Color(0.45, 0.75, 1.0), 1.7)
	var lit3 := glass_mat(Color(1.0, 0.45, 0.75), 1.7)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 24:
		var x := -78.0 + i * 6.6 + rng.randf_range(-2, 2)
		var z := -42.0 - rng.randf_range(0, 32)
		var h := rng.randf_range(16, 56)
		var w := rng.randf_range(6, 11)
		building(Vector3(x, 0, z), Vector3(w, h, w), mat(Color(0.07, 0.08, 0.13), 0.4, 0.4), [lit, lit2, lit3][i % 3], {"floor_h": 3.6, "spacing": 2.4, "roof_units": false})
		deco(Vector3(x, h + 1.4, z), Vector3(0.3, 2.0, 0.3), mat(Color(0.2, 0.2, 0.2)))
		deco(Vector3(x, h + 2.5, z), Vector3(0.4, 0.3, 0.4), emissive(Color(1.0, 0.25, 0.2), 4.0))
		if i % 4 == 1:
			# neon crown on some towers
			deco(Vector3(x, h + 0.1, z), Vector3(w + 0.2, 0.25, w + 0.2), emissive([Color(0.2, 0.85, 1.0), Color(1.0, 0.3, 0.6)][i % 2], 3.0))
	clouds(8, 60.0, 180.0, Color(0.6, 0.42, 0.65))
	_haze()
	_lights()


## Round two-tier podium with glowing rims and an animated holographic floor.
func _podium(pos: Vector3, r: float, h: float, c1: Color, c2: Color) -> void:
	var dark := mat(Color(0.06, 0.065, 0.08), 0.3, 0.7)
	var top := mat(Color(0.09, 0.1, 0.13), 0.12, 0.6)
	cylinder(pos, r + 0.32, h * 0.45, dark, true, 64)
	cylinder(pos, r, h, top, true, 64, r - 0.04)
	torus(pos + Vector3(0, h * 0.45 + 0.005, 0), r + 0.26, r + 0.32, emissive(c2, 2.2), 0.0, 64)
	torus(pos + Vector3(0, h + 0.004, 0), r - 0.1, r - 0.02, emissive(c1, 2.6), 0.0, 64)
	# thin light band around the side
	torus(pos + Vector3(0, h * 0.62, 0), r - 0.005, r + 0.012, emissive(c1, 1.6), 0.0, 64)
	var disc := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(r * 2.0 - 0.2, r * 2.0 - 0.2)
	disc.mesh = pm
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = HOLO_SHADER
	sm.shader = sh
	sm.set_shader_parameter("col", c1)
	sm.set_shader_parameter("col2", c2)
	disc.material_override = sm
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.position = pos + Vector3(0, h + 0.012, 0)
	add_child(disc)
	holo_mats.append(sm)


## Lighting rig behind the heroes: two pylons with LED bars and a beam on top.
func _truss(a: Vector3, b: Vector3, height: float) -> void:
	var metal := mat(Color(0.08, 0.085, 0.1), 0.45, 0.8)
	var cyan := emissive(Color(0.2, 0.85, 1.0), 2.4)
	var pink := emissive(Color(1.0, 0.28, 0.6), 2.2)
	for side in 2:
		var p := a if side == 0 else b
		var led := cyan if side == 0 else pink
		box(p + Vector3(0, height * 0.5, 0), Vector3(0.7, height, 0.7), metal)
		for k in 3:
			var off := Vector3(-0.36 if k == 0 else (0.36 if k == 1 else 0.0), 0, 0.36 if k == 2 else 0.0)
			deco(p + off + Vector3(0, height * 0.5, 0.0 if k < 2 else 0.01), Vector3(0.06 if k < 2 else 0.5, height - 0.6, 0.06), led)
		for j in 6:
			deco(p + Vector3(0, 0.8 + j * 1.1, 0.37), Vector3(0.5, 0.05, 0.04), led)
		box(p + Vector3(0, 0.12, 0), Vector3(1.3, 0.24, 1.3), metal)
	var mid := (a + b) * 0.5
	var span := Vector3(b.x - a.x, 0, b.z - a.z)
	var ang := -atan2(span.z, span.x)
	var len := span.length()
	deco(mid + Vector3(0, height + 0.3, 0), Vector3(len + 0.8, 0.6, 0.6), metal, ang)
	deco(mid + Vector3(0, height - 0.02, 0), Vector3(len - 0.6, 0.06, 0.1), cyan, ang)
	deco(mid + Vector3(0, height + 0.62, 0), Vector3(len - 0.6, 0.05, 0.08), pink, ang)
	# hanging spot fixtures with visible glow
	var lens := emissive(Color(1.0, 0.95, 0.85), 6.0)
	for i in 5:
		var t := (i + 1.0) / 6.0
		var p := a.lerp(b, t) + Vector3(0, height - 0.35, 0)
		deco(p, Vector3(0.3, 0.4, 0.3), metal)
		deco(p + Vector3(0, -0.22, 0.05), Vector3(0.24, 0.04, 0.24), lens)


## Drifting low haze over the floor (stacked additive noise planes).
func _haze() -> void:
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.012
	fn.fractal_octaves = 3
	nt.noise = fn
	var sh := Shader.new()
	sh.code = HAZE_SHADER
	for i in 3:
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(34, 22)
		mi.mesh = pm
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter("noise_tex", nt)
		sm.set_shader_parameter("amount", [0.11, 0.07, 0.045][i])
		sm.set_shader_parameter("speed", [0.012, -0.017, 0.022][i])
		sm.set_shader_parameter("col", [Color(0.55, 0.45, 0.85), Color(0.4, 0.6, 0.95), Color(0.9, 0.45, 0.7)][i])
		mi.material_override = sm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0.5, 0.12 + i * 0.28, -3.0)
		add_child(mi)


## Key light from the front, coloured rim lights from behind, stage glow.
func _lights() -> void:
	for d in [
		[Vector3(2.8, 4.5, 4.5), Color(1.0, 0.9, 0.8), 5.5, 30.0, true],    # key
		[Vector3(-3.2, 3.6, -2.8), Color(0.2, 0.7, 1.0), 9.0, 36.0, false],  # rim left (cyan)
		[Vector3(3.6, 3.6, -3.2), Color(1.0, 0.3, 0.6), 9.0, 36.0, false],   # rim right (pink)
		[Vector3(-4.5, 3.0, 3.0), Color(0.35, 0.5, 1.0), 3.0, 34.0, false],  # fill
	]:
		var sl := SpotLight3D.new()
		sl.light_color = d[1]
		sl.light_energy = d[2]
		sl.spot_range = 16.0
		sl.spot_angle = d[3]
		sl.spot_attenuation = 0.6
		sl.light_volumetric_fog_energy = 2.5
		sl.shadow_enabled = d[4]
		sl.position = d[0]
		add_child(sl)
		sl.look_at(Vector3(0.2, 1.0, -0.6), Vector3.UP)
	for c in [[Vector3(0, 0.5, 0), Color(0.2, 0.85, 1.0), 1.6], [Vector3(-1.1, 0.4, -2.6), Color(0.3, 0.6, 1.0), 0.9], [Vector3(1.9, 0.4, -3.4), Color(1.0, 0.35, 0.4), 0.9]]:
		var ol := OmniLight3D.new()
		ol.position = c[0]
		ol.light_color = c[1]
		ol.light_energy = c[2]
		ol.omni_range = 3.5
		add_child(ol)
