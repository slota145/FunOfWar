shader_type spatial;
// Terrain voxels: the mesh has one colour per merged face, every single voxel gets its own shade here.
// Meadows get large patches of fresh, dry and dark grass.

const float VOXEL = 0.25;

varying vec3 place;
varying vec3 out_way;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	out_way = NORMAL;
}

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	vec3 cell = floor((place - out_way * 0.02) / VOXEL);
	float own = hash(cell + 500.0);
	vec2 at = cell.xz * VOXEL;
	float patches = sin(at.x * 0.31 + sin(at.y * 0.23) * 2.0) * sin(at.y * 0.27 + 1.3);
	float small = sin(at.x * 1.1 + sin(at.y * 0.9) * 1.7) * sin(at.y * 1.3 + sin(at.x * 0.7) * 1.3);
	float green = smoothstep(0.02, 0.12, COLOR.g - COLOR.r);
	vec3 color = COLOR.rgb;
	color = mix(color, color * vec3(1.20, 1.08, 0.92), green * clamp(patches * 0.8 + small * 0.35, 0.0, 1.0));
	color = mix(color, color * vec3(0.80, 0.90, 0.84), green * clamp(-patches * 0.8 - small * 0.35, 0.0, 1.0));
	color *= 0.90 + 0.14 * own + 0.04 * small;
	ALBEDO = pow(color, vec3(2.2));
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
