shader_type spatial;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 a = texture(grime, wp.xz * 0.06 + TIME * vec2(0.012, 0.007)).rg - 0.5;
	vec2 b = texture(grime, wp.zx * 0.017 - TIME * vec2(0.004, 0.006)).rg - 0.5;
	vec2 d = a * 0.5 + b * 0.8;
	vec3 n = normalize(vec3(d.x, 1.0, d.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = mix(vec3(0.012, 0.045, 0.06), vec3(0.05, 0.12, 0.13), clamp(0.5 + d.x * 2.0, 0.0, 1.0));
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
}
