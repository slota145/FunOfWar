shader_type spatial;
// The open sea. UV2.x: metres to the shore (less than 0 on the sand), UV2.y: metres along it.
// Rows of waves roll in, break near the beach and run out on it as a thin foamy film.
render_mode depth_draw_opaque;

uniform sampler2D noise : repeat_enable, filter_linear_mipmap, hint_default_white;
uniform vec3 deep_color : source_color = vec3(0.05, 0.25, 0.42);
uniform vec3 middle_color : source_color = vec3(0.08, 0.43, 0.52);
uniform vec3 shallow_color : source_color = vec3(0.34, 0.70, 0.64);
uniform vec3 foam_color : source_color = vec3(0.93, 0.97, 0.95);

varying float out_far;

float swell(vec2 at, float far) {
	float high = smoothstep(4.0, 30.0, far) * 0.16;
	return (sin(at.y * 0.42 - TIME * 0.9 + sin(at.x * 0.07) * 1.6) + 0.5 * sin(at.x * 0.23 + at.y * 0.31 + TIME * 0.7)) * high;
}

void vertex() {
	out_far = UV2.x;
	VERTEX.y += swell(VERTEX.xz, out_far);
}

void fragment() {
	vec2 at = vec2(UV2.y, UV2.x);
	float a = texture(noise, at * vec2(0.021, 0.036) + vec2(TIME * 0.004, TIME * 0.018)).r;
	float b = texture(noise, at * vec2(0.055, 0.082) + vec2(-TIME * 0.009, TIME * 0.026)).r;
	float far = out_far;
	float uneven = (a - 0.5) * 6.0;
	vec3 color = mix(shallow_color, middle_color, smoothstep(1.0, 11.0, far + uneven));
	color = mix(color, deep_color, smoothstep(13.0, 40.0, far + uneven * 2.0));
	color *= 0.86 + 0.30 * b;
	// thin bright ripples
	float ripple = smoothstep(0.03, 0.0, abs(a - b)) * smoothstep(0.45, 0.65, b);
	color = mix(color, foam_color, ripple * 0.16);
	// breakers: one row every ten metres, broken into pieces
	float row = fract(far * 0.1 + TIME * 0.075 + (a - 0.5) * 0.55);
	float crest = smoothstep(0.72, 0.97, row) * smoothstep(1.0, 0.985, row);
	float broken = smoothstep(0.50, 0.66, texture(noise, vec2(UV2.y * 0.012 + floor(far * 0.1 + TIME * 0.075) * 0.37, TIME * 0.006)).r);
	float near = smoothstep(34.0, 9.0, far) * smoothstep(0.5, 3.0, far);
	float foam = crest * near * max(broken, smoothstep(10.0, 4.0, far)) * (0.55 + 0.75 * b);
	// far away only here and there a white horse
	foam = max(foam, crest * smoothstep(0.66, 0.78, b) * smoothstep(20.0, 40.0, far) * smoothstep(160.0, 60.0, far) * 0.55);
	// the film on the sand comes and goes
	float edge = far + 0.9 + sin(TIME * 0.55 + UV2.y * 0.09) * 0.75 + (b - 0.5) * 1.5;
	float film = smoothstep(0.0, 0.25, edge);
	foam = max(foam, film * smoothstep(1.1, 0.15, edge) * smoothstep(0.30, 0.52, a * 0.5 + b * 0.6));
	foam = max(foam, film * smoothstep(0.16, 0.0, abs(edge - 1.9 - a)) * 0.6);
	color = mix(color, foam_color, clamp(foam, 0.0, 1.0) * 0.9);
	ALBEDO = color;
	ALPHA = film * clamp(mix(0.42, 0.97, smoothstep(0.0, 8.0, far)) + foam * 0.6, 0.0, 1.0);
	ROUGHNESS = 0.35;
	SPECULAR = 0.22;
	NORMAL_MAP = vec3(0.5 + (a - 0.5) * 0.30, 0.5 + (b - 0.5) * 0.30, 1.0);
}
