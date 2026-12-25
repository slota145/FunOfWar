shader_type spatial;
// The river. UV2.x: metres to the bank, UV2.y: metres along the stream. Foam runs along the banks and around the piers.
render_mode depth_draw_opaque;

uniform sampler2D noise : repeat_enable, filter_linear_mipmap, hint_default_white;
uniform vec3 deep_color : source_color = vec3(0.12, 0.27, 0.31);
uniform vec3 shallow_color : source_color = vec3(0.36, 0.50, 0.46);
uniform float foaming = 1.0;
uniform vec3 foam_color : source_color = vec3(0.88, 0.93, 0.90);

void fragment() {
	vec2 flow = UV2.yx * 0.055;
	float a = texture(noise, flow * vec2(1.0, 1.6) + vec2(-TIME * 0.022, 0.0)).r;
	float b = texture(noise, flow * vec2(2.3, 3.1) + vec2(-TIME * 0.035, TIME * 0.006)).r;
	float bank = UV2.x;
	float depth = smoothstep(0.2, 3.2, bank + (a - 0.5) * 1.2);
	vec3 color = mix(shallow_color, deep_color, depth);
	color *= 0.88 + 0.30 * a;
	// thin bright ripples
	float ripple = smoothstep(0.035, 0.0, abs(a - b)) * smoothstep(0.4, 0.62, b);
	color = mix(color, foam_color, ripple * 0.2);
	// foam lines that breathe along the bank
	float shore = bank + (b - 0.5) * 0.9 + sin(TIME * 0.7 + UV2.y * 0.6) * 0.10;
	float foam = smoothstep(0.42, 0.18, shore) * smoothstep(0.38, 0.56, a + b * 0.35);
	foam = max(foam, smoothstep(0.10, 0.0, abs(shore - 0.85)) * smoothstep(0.50, 0.66, a)) * foaming;
	color = mix(color, foam_color, foam * 0.85);
	ALBEDO = color;
	ALPHA = clamp(mix(0.55, 0.93, depth) + foam * 0.4 + ripple * 0.1, 0.0, 1.0);
	ROUGHNESS = 0.16;
	SPECULAR = 0.55;
	NORMAL_MAP = vec3(0.5 + (a - 0.5) * 0.28, 0.5 + (b - 0.5) * 0.28, 1.0);
}
