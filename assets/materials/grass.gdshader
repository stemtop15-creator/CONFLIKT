// Swaying low-poly grass used by MapBase.scatter_grass() (works in Forward+ and Compatibility).
shader_type spatial;
render_mode cull_disabled;

uniform vec4 base_color : source_color = vec4(0.18, 0.36, 0.14, 1.0);
uniform vec4 tip_color : source_color = vec4(0.55, 0.78, 0.32, 1.0);
uniform float sway_strength = 0.12;
uniform float height = 0.4;

varying float v_h;
varying float v_var;

void vertex() {
	v_h = clamp(VERTEX.y / height, 0.0, 1.0);
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_var = fract(sin(dot(floor(world.xz * 2.0), vec2(12.9898, 78.233))) * 43758.5453);
	float sway = sin(TIME * 1.7 + world.x * 0.35 + world.z * 0.27) * sway_strength * v_h * v_h;
	VERTEX.x += sway;
	VERTEX.z += sway * 0.6;
}

void fragment() {
	vec3 c = mix(base_color.rgb, tip_color.rgb, v_h);
	ALBEDO = c * (0.85 + v_var * 0.3);
	ROUGHNESS = 0.9;
	BACKLIGHT = vec3(0.25) * v_h;
}
