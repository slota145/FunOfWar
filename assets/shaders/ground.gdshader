shader_type spatial;
// Terrain voxels: the mesh has one colour per merged face, every single voxel gets its own shade here.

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
	float patches = sin(place.x * 0.31 + sin(place.z * 0.23) * 2.0) * sin(place.z * 0.27 + 1.3);
	vec3 color = COLOR.rgb * (0.90 + 0.14 * own + 0.05 * patches);
	ALBEDO = pow(color, vec3(2.2));
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
