shader_type spatial;
// Voxel buildings: the mesh has only shapes, the colour of every voxel comes from a texture with one byte
// per voxel (see scripts/world/voxel_model.gd). Patterns are drawn in steps of 2.5 cm, a quarter of a voxel.

uniform sampler2DArray cells : filter_nearest, repeat_disable;
uniform sampler2D palette : source_color, filter_nearest, repeat_disable;
// the cell at the origin of the mesh
uniform vec3 origin = vec3(0.0);
// first hidden layer while the roof is off
uniform float cut = 100000.0;
// 0 switches the shading of corners off (saves 3 texture reads)
uniform float corners = 0.5;

varying vec3 at;
varying flat vec3 face;

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float solid(ivec3 c) {
	int v = int(texelFetch(cells, ivec3(c.x, c.z, max(c.y, 0)), 0).r * 255.0 + 0.5) & 63;
	return v > 0 && v < 63 ? 1.0 : 0.0;
}

void vertex() {
	at = VERTEX * 10.0 + origin;
	face = NORMAL;
}

void fragment() {
	vec3 inside = at - face * 0.5;
	ivec3 cell = ivec3(floor(inside));
	int value = int(texelFetch(cells, ivec3(cell.x, cell.z, cell.y), 0).r * 255.0 + 0.5);
	vec4 entry = texelFetch(palette, ivec2(value & 63, 0), 0);
	vec3 color = entry.rgb;
	int pattern = int(entry.a * 255.0 + 0.5);
	float soot = float(value >> 6) / 3.0;

	vec3 side = abs(face);
	vec3 t1 = side.x > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
	vec3 t2 = side.y > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
	vec2 uv = vec2(dot(inside, t1), dot(inside, t2));
	float depth = dot(vec3(cell), side);
	// far away the fine pattern would only flicker
	vec2 width = fwidth(uv);
	float fine = 1.0 - smoothstep(0.12, 0.42, max(width.x, width.y));
	vec2 sub = floor(uv * 4.0);
	float grain = hash(vec3(sub, depth + 7.0)) - 0.5;
	float own = hash(vec3(cell)) - 0.5;
	float tone = 1.0;

	if (pattern == 1) { // plaster
		tone += own * 0.05 + grain * 0.06 * fine;
	} else if (pattern == 2) { // bricks 20 x 10 cm with mortar
		float row = floor(uv.y);
		float along = uv.x + mod(row, 2.0);
		float id = hash(vec3(floor(along * 0.5), row, depth)) - 0.5;
		tone += id * 0.34 + grain * 0.08 * fine;
		float joint = max(step(uv.y - row, 0.25), step(fract(along * 0.5), 0.125));
		color = mix(color, vec3(0.42, 0.36, 0.30), joint * 0.62 * fine);
	} else if (pattern == 3) { // rough stones
		float row = floor(uv.y * 0.5);
		float shift = hash(vec3(row, depth, 3.0)) * 5.0;
		float along = uv.x * 0.29 + shift;
		float stone = floor(along);
		float wobble = (hash(vec3(floor(uv.x * 0.5), row, 11.0)) - 0.5) * 0.5;
		float id = hash(vec3(stone, row, depth));
		tone += (id - 0.5) * 0.36 + own * 0.07 + grain * 0.09 * fine;
		color = mix(color, color * vec3(1.1, 1.0, 0.82), step(0.72, id));
		float joint = max(step(fract(uv.y * 0.5 + wobble * 0.25), 0.125), step(fract(along), 0.08));
		tone *= 1.0 - joint * 0.36 * mix(0.4, 1.0, fine);
	} else if (pattern >= 4 && pattern <= 6) { // boards along x, y or z
		vec3 axis = vec3(ivec3(pattern == 4 ? 1 : 0, pattern == 5 ? 1 : 0, pattern == 6 ? 1 : 0));
		vec3 other = abs(cross(axis, face));
		if (dot(axis, side) > 0.5) { // sawn ends
			tone += own * 0.12 + grain * 0.14 * fine;
		} else {
			float across = dot(inside, other);
			float along = dot(inside, axis);
			float board = floor(across * 0.5);
			float id = hash(vec3(board, depth, 5.0));
			float streak = hash(vec3(floor(across * 4.0), floor(along * 0.45 + id * 9.0), depth)) - 0.5;
			tone += (id - 0.5) * 0.2 + own * 0.06 + streak * 0.2 * fine;
			tone *= 1.0 - step(fract(across * 0.5), 0.125) * 0.42 * fine;
			float butt = step(fract(along * 0.071 + id), 0.0178);
			tone *= 1.0 - butt * 0.3 * fine * side.y;
		}
	} else if (pattern == 7 || pattern == 8) { // roof tiles, rows along x or z
		float along = (pattern == 7 ? inside.x : inside.z) + mod(float(cell.y), 2.0);
		float id = hash(vec3(floor(along * 0.5), float(cell.y), 2.0)) - 0.5;
		tone += id * 0.42 + grain * 0.07 * fine;
		tone *= 1.0 - step(fract(along * 0.5), 0.125) * 0.24 * fine;
		// the lip of each row: the lower part of the step is in the shade
		tone *= side.y > 0.5 ? 1.06 : 1.0 - step(uv.y - floor(uv.y), 0.3) * 0.22;
	} else if (pattern == 9) { // straw
		float streak = hash(vec3(floor(uv.x * 4.0), floor(uv.y * 1.3 + own), depth)) - 0.5;
		tone += own * 0.2 + streak * 0.42 * mix(0.4, 1.0, fine) + grain * 0.2 * fine;
	} else if (pattern == 10) { // floor tiles 30 x 30 cm
		vec2 tile = uv / 3.0;
		tone += (hash(vec3(floor(tile), 4.0)) - 0.5) * 0.16 + grain * 0.05 * fine;
		tone *= 1.0 - max(step(fract(tile.x), 0.084), step(fract(tile.y), 0.084)) * 0.3 * fine;
	} else {
		tone += own * 0.06 + grain * 0.05 * fine;
	}
	color *= tone;
	color = mix(color, vec3(0.022, 0.019, 0.017), soot * (0.62 + own * 0.5 + grain * 0.35 * fine) * step(0.01, soot));

	// darker where another voxel stands next to the one in front of this face
	ivec3 front = cell + ivec3(face);
	if (corners > 0.0 && float(front.y) < cut) {
		vec2 middle = fract(uv) - 0.5;
		ivec3 a = ivec3(t1) * (middle.x > 0.0 ? 1 : -1);
		ivec3 b = ivec3(t2) * (middle.y > 0.0 ? 1 : -1);
		vec2 near = abs(middle) * 2.0;
		near *= near;
		float dark = max(max(solid(front + a) * near.x, solid(front + b) * near.y), solid(front + a + b) * near.x * near.y);
		color *= 1.0 - dark * corners;
	}
	ALBEDO = color;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
