shader_type spatial;
render_mode skip_vertex_transform, cull_back;
// Solid bits: masonry, splinters, spent cases. They fall, bounce once and lie flat.
// basis x = velocity, y = (size, spin, life), z = (floor height, gravity, birth time); custom.y = seed
uniform float now;
uniform float metal = 0.0;
uniform float rough = 0.9;

void vertex() {
	vec3 v = MODEL_MATRIX[0].xyz, p = MODEL_MATRIX[3].xyz;
	float size = MODEL_MATRIX[1].x, life = MODEL_MATRIX[1].z, g = MODEL_MATRIX[2].y;
	float t = now - MODEL_MATRIX[2].z;
	if (t < 0.0 || t >= life) {
		VERTEX = vec3(0.0, 0.0, 10.0);
	} else {
		float drop = max(p.y - MODEL_MATRIX[2].x, 0.0);
		float t1 = (v.y + sqrt(v.y * v.y + 2.0 * g * drop)) / g;
		float up = (g * t1 - v.y) * 0.28;
		float t2 = 2.0 * up / g;
		float a = min(t, t1), b = clamp(t - t1, 0.0, t2);
		p += v * a - vec3(0.0, 0.5 * g * a * a, 0.0);
		p += vec3(v.x * 0.4 * b, up * b - 0.5 * g * b * b, v.z * 0.4 * b);
		float turns = max(1.0, round(MODEL_MATRIX[1].y * (t1 + t2) / PI)) * PI;
		float tip = turns * clamp(t / (t1 + t2), 0.0, 1.0), yaw = INSTANCE_CUSTOM.y * 6.2832;
		mat3 r = mat3(vec3(cos(yaw), 0.0, -sin(yaw)), vec3(0.0, 1.0, 0.0), vec3(sin(yaw), 0.0, cos(yaw)))
			* mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(tip), sin(tip)), vec3(0.0, -sin(tip), cos(tip)));
		float s = size * (1.0 - smoothstep(0.85, 1.0, t / life));
		VERTEX = (VIEW_MATRIX * vec4(p + r * VERTEX * s, 1.0)).xyz;
		NORMAL = normalize((VIEW_MATRIX * vec4(r * NORMAL, 0.0)).xyz);
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	METALLIC = metal;
	ROUGHNESS = rough;
}
