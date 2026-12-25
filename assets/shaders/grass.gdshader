shader_type spatial;
// Grass, reeds and wheat: it sways, and it is lit like the ground it grows on.
render_mode cull_disabled, specular_disabled;

uniform float sway = 0.09;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float high = VERTEX.y;
	float gust = sin(TIME * 1.6 + root.x * 0.35 + root.z * 0.22) + 0.5 * sin(TIME * 3.1 + root.x * 1.3 + root.z);
	VERTEX.x += gust * sway * high * high * 2.0;
	VERTEX.z += gust * sway * high * high;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
}
