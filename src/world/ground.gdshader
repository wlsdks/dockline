shader_type spatial;
// Concrete and asphalt. World-space mapping, so any box or ramp tiles without UVs.
// map: normal x, normal y, brightness, roughness (art/textures.py).

uniform vec3 tint : source_color;
uniform sampler2D map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform float puddles = 0.0;
uniform float relief = 1.0;
uniform float snow = 0.0; // how much of a floor is covered; walls get a drift at the foot

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 a = abs(n);
	bool floor_like = a.y > 0.6;
	vec3 t = floor_like || a.z > a.x ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0);
	vec3 b = floor_like ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
	vec2 uv = vec2(dot(wp, t), dot(wp, b));
	vec4 s = texture(map, uv * 0.25);
	vec2 big = texture(grime, uv * 0.037 + 0.21).ba;
	vec2 near = texture(grime, uv * 0.19).ba;
	vec3 c = tint * s.b * 1.45;
	c *= 0.62 + 0.5 * big.x + 0.26 * near.x;
	float rough = s.a;
	float bump = relief;
	if (floor_like) {
		// standing water in the low spots
		float low = textureLod(grime, uv * 0.031 + 0.63, 3.0).b;
		float wet = smoothstep(0.60, 0.70, low * 0.9 + near.x * 0.12) * puddles * smoothstep(0.9, 0.99, n.y);
		c *= mix(1.0, 0.42, wet);
		rough = mix(rough, 0.07, smoothstep(0.35, 0.8, wet));
		bump *= 1.0 - smoothstep(0.3, 0.8, wet) * 0.96;
	} else {
		float streak = texture(grime, vec2(uv.x * 0.55, uv.y * 0.035)).b;
		c *= mix(1.0, 0.62, smoothstep(0.52, 0.78, streak));
		c *= mix(0.55, 1.0, smoothstep(-0.1, 0.7, wp.y + (near.x - 0.5) * 0.9));
	}
	if (snow > 0.0) {
		float lump = texture(grime, uv * 0.083 + 0.4).b;
		float cover = floor_like ? smoothstep(0.30, 0.62, big.x * 0.5 + lump * 0.35 + near.x * 0.25 + snow - 0.75)
			: smoothstep(0.10, -0.10, wp.y - 0.10 - (big.x + near.x * 0.5) * 0.22) * snow;
		vec3 white = vec3(0.66, 0.72, 0.81) * (0.86 + 0.20 * lump + 0.10 * near.x);
		c = mix(c, white, cover);
		rough = mix(rough, 0.9, cover);
		bump = mix(bump, 0.35, cover);
	}
	ALBEDO = c;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	SPECULAR = 0.5;
	vec2 d = (s.rg * 2.0 - 1.0) * bump;
	NORMAL = normalize((VIEW_MATRIX * vec4(n + t * d.x - b * d.y, 0.0)).xyz);
}
