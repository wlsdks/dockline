shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;
// Smoke, dust, fire and muzzle flash. Each instance is a birth record: the path is worked
// out here from its age, so nothing is updated on the CPU after it appears.
// basis x = velocity, y = (first size, last size, life), z = (drag, gravity, birth time)
// custom = (atlas cell, seed, unused, kind: 0 smoke, 1 fire, 2 flash)
uniform float now;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth : hint_depth_texture, repeat_disable, filter_nearest;
varying flat vec4 info;
varying flat float age;

void vertex() {
	vec3 vel = MODEL_MATRIX[0].xyz, sz = MODEL_MATRIX[1].xyz, ph = MODEL_MATRIX[2].xyz;
	float t = now - ph.z;
	age = t / max(sz.z, 0.001);
	info = INSTANCE_CUSTOM;
	if (t < 0.0 || age >= 1.0) {
		VERTEX = vec3(0.0, 0.0, 10.0);
	} else {
		vec3 p = MODEL_MATRIX[3].xyz + vel * (1.0 - exp(-ph.x * t)) / max(ph.x, 0.01) - vec3(0.0, 0.5 * ph.y * t * t, 0.0);
		float a = info.y * 6.2832 + (info.y - 0.5) * t * 1.6;
		float s = mix(sz.x, sz.y, 1.0 - (1.0 - age) * (1.0 - age));
		vec2 q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy * s;
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz + vec3(q, 0.0);
	}
	UV = (UV + vec2(mod(info.x, 4.0), floor(info.x / 4.0))) / vec2(4.0, 3.0);
}

void fragment() {
	vec4 s = texture(atlas, UV);
	float z = texture(depth, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float soft = info.w > 1.5 ? 1.0 : clamp((VERTEX.z - v.z / v.w) * 3.0, 0.0, 1.0);
	soft *= info.w > 1.5 ? 1.0 : clamp((-VERTEX.z - 0.15) * 2.0, 0.0, 1.0);
	if (info.w > 1.5) {
		ALBEDO = COLOR.rgb * s.r * s.a * COLOR.a * (1.0 - age * 0.6);
		ALPHA = 0.0;
	} else {
		float fade = smoothstep(0.0, 0.06, age) * pow(1.0 - age, 1.5);
		vec3 smoke = COLOR.rgb * (0.35 + s.r);
		float a = s.a * COLOR.a * fade * soft;
		vec3 col = smoke * a;
		if (info.w > 0.5) {
			float heat = clamp(1.25 - age * 2.6 + (s.r - 0.6) * 0.9, 0.0, 1.0);
			col = mix(col, mix(vec3(1.3, 0.22, 0.03), vec3(5.0, 2.9, 1.1), heat * heat) * a, smoothstep(0.0, 0.35, heat));
		}
		ALBEDO = col;
		ALPHA = a;
	}
}
