shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// Falling snow without a particle system: every flake is a quad whose place is worked
// out from the clock and wraps around the camera. None are drawn under a roof.

uniform vec4 room[2]; // x0, z0, x1, z1 of each roofed building
uniform float roof = 3.7;
const vec3 AREA = vec3(26.0, 13.0, 26.0);

varying float show;

void vertex() {
	vec3 seed = VERTEX;
	float fall = 1.1 + seed.y * 0.9;
	vec3 p = seed * AREA + vec3(TIME * 0.55, -TIME * fall, TIME * 0.22);
	p.x += sin(TIME * (0.7 + seed.z) + seed.x * 40.0) * 0.35;
	p.z += cos(TIME * (0.6 + seed.x) + seed.z * 40.0) * 0.35;
	vec3 lo = CAMERA_POSITION_WORLD - AREA * 0.5;
	p = lo + mod(p - lo, AREA);
	float d = distance(p, CAMERA_POSITION_WORLD);
	show = smoothstep(0.7, 1.8, d) * (1.0 - smoothstep(9.0, 13.0, d)) * step(0.0, p.y);
	for (int i = 0; i < 2; i++) {
		if (p.y < roof && p.x > room[i].x && p.x < room[i].z && p.z > room[i].y && p.z < room[i].w) {
			show = 0.0;
		}
	}
	float size = show > 0.0 ? 0.011 + 0.012 * seed.x : 0.0;
	vec4 v = VIEW_MATRIX * vec4(p, 1.0);
	v.xy += (UV - 0.5) * 2.0 * size;
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	ALBEDO = vec3(0.86, 0.91, 0.98);
	ALPHA = smoothstep(0.5, 0.15, distance(UV, vec2(0.5))) * show * 0.85;
}
