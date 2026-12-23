shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;
// Glowing streaks drawn along their own path. Same record layout as fx_puff.
uniform float now;
varying flat float age;

vec3 path(mat4 m, float t) {
	return m[3].xyz + m[0].xyz * (1.0 - exp(-m[2].x * t)) / max(m[2].x, 0.01) - vec3(0.0, 0.5 * m[2].y * t * t, 0.0);
}

void vertex() {
	float t = now - MODEL_MATRIX[2].z;
	age = t / max(MODEL_MATRIX[1].z, 0.001);
	if (t < 0.0 || age >= 1.0) {
		VERTEX = vec3(0.0, 0.0, 10.0);
	} else {
		vec3 a = (VIEW_MATRIX * vec4(path(MODEL_MATRIX, t), 1.0)).xyz;
		vec3 b = (VIEW_MATRIX * vec4(path(MODEL_MATRIX, max(0.0, t - MODEL_MATRIX[1].y)), 1.0)).xyz;
		vec3 along = a - b + vec3(0.0, 0.0001, 0.0);
		vec3 side = normalize(cross(along, a) + vec3(0.0001, 0.0, 0.0)) * MODEL_MATRIX[1].x;
		VERTEX = mix(b, a, UV.y) + side * (UV.x - 0.5);
	}
}

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = COLOR.rgb * across * UV.y * (1.0 - age * age) * 4.0;
}
