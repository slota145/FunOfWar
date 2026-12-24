shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// Window panes with thin glazing bars, and the wire net of the chicken run.
// UV: metres from the lower left corner, UV2: size in metres, COLOR.r: 0 = window, 1 = wire net.

varying flat vec2 size;
varying flat float net;

void vertex() {
	size = UV2;
	net = COLOR.r;
}

void fragment() {
	vec2 sub = floor(UV * 40.0) / 40.0 + 0.0125;
	if (net > 0.5) {
		vec2 cell = floor(UV * 40.0);
		float wire = step(mod(cell.x + cell.y, 6.0), 0.5) + step(mod(cell.x - cell.y, 6.0), 0.5);
		// far away the net becomes an even haze instead of flickering
		float far = smoothstep(0.010, 0.030, max(fwidth(UV.x), fwidth(UV.y)));
		ALBEDO = vec3(0.32, 0.36, 0.40);
		ALPHA = mix(min(wire, 1.0), 0.33, far);
		ROUGHNESS = 0.5;
	} else {
		vec2 panes = vec2(max(1.0, round(size.x / 0.36)), max(1.0, round(size.y / 0.36)));
		vec2 in_pane = fract(sub / size * panes) * size / panes;
		vec2 edge = min(sub, size - sub);
		float bar = step(min(in_pane.x, in_pane.y), 0.045) + step(min(edge.x, edge.y), 0.055);
		if (bar > 0.5) {
			ALBEDO = vec3(0.155, 0.085, 0.040);
			ALPHA = 1.0;
			ROUGHNESS = 0.9;
		} else {
			float shine = step(0.62, fract((in_pane.x + in_pane.y) * 1.5));
			ALBEDO = mix(vec3(0.018, 0.034, 0.045), vec3(0.05, 0.085, 0.10), shine);
			ALPHA = 0.72;
			ROUGHNESS = 0.12;
		}
	}
}
