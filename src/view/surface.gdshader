shader_type spatial;
// One material for every weapon and soldier. Vertex colour carries baked occlusion (r),
// edge wear (g) and a surface index (b); UV/UV2 carry the rest position, so grain,
// weave and camouflage stick to the model while it is animated.

uniform vec3 base[24] : source_color;
uniform vec3 edge[24] : source_color;
uniform vec4 prop[24]; // metallic, roughness, bump, grain scale
uniform vec3 camo_a : source_color;
uniform vec3 camo_b : source_color;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap; // r soft, g fine, b weave
uniform float z_clip = 1.0;
uniform float snow = 0.0;
instance uniform float kit = 0.0; // bit per optional gear group (soldiers only)
instance uniform float cut = 0.0; // shifts the camouflage so no two uniforms match

varying vec3 rest;
varying flat vec4 inst; // per-instance paint for MultiMesh props
varying float grain_axis;

void vertex() {
	int group = int(round((1.0 - COLOR.a) * 16.0));
	if (group > 0 && ((int(kit) >> (group - 1)) & 1) == 0) {
		VERTEX = vec3(0.0);
	}
	rest = vec3(UV, UV2.x);
	grain_axis = UV2.y;
	inst = INSTANCE_CUSTOM;
	Z_CLIP_SCALE = z_clip;
}

vec3 tri(vec3 p, vec3 w) {
	return texture(noise_tex, p.yz).rgb * w.x + texture(noise_tex, p.xz).rgb * w.y + texture(noise_tex, p.xy).rgb * w.z;
}

void fragment() {
	int id = int(COLOR.b * 32.0);
	vec4 pr = prop[id];
	vec3 gn = abs(normalize(cross(dFdx(rest), dFdy(rest)) + vec3(1e-9)));
	vec3 w = pow(gn, vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 fine = tri(rest * pr.w, w);
	vec3 soft = tri(rest * 2.3, w);
	bool fabric = id == 9 || id == 10;
	vec3 c = base[id];
	if (fabric) {
		vec3 big = tri(rest * vec3(1.5, 1.5, 2.6) + 0.37 + cut, w);
		soft = tri(rest * 2.3 + cut * 1.7, w);
		float k = id == 9 ? 0.85 : 0.22;
		c = mix(c, camo_a, smoothstep(0.51, 0.55, big.r) * k);
		c = mix(c, camo_b, smoothstep(0.55, 0.59, soft.r) * k);
	}
	float h = (id >= 9 && id <= 12) || id == 15 ? fine.b : fine.g;
	if (id == 18) {
		// planks: stretch the noise along the board
		vec3 s = grain_axis < 0.5 ? vec3(0.7, 9.0, 9.0) : (grain_axis < 1.5 ? vec3(9.0, 0.7, 9.0) : vec3(9.0, 9.0, 0.7));
		vec3 g3 = tri(rest * s * 0.55, w);
		h = g3.r;
		c *= 0.55 + 0.9 * g3.r;
		c = mix(c, vec3(0.20, 0.19, 0.17), smoothstep(0.5, 0.75, soft.r) * 0.45);
	}
	float rust = 0.0;
	if (id == 22) {
		c = inst.rgb;
		vec3 run = tri((rest + inst.a * 7.0) * vec3(1.6, 1.6, 0.22), w);
		vec3 blot = tri(rest * 0.45 + inst.a, w);
		c *= 0.72 + 0.5 * blot.r;
		rust = smoothstep(0.60, 0.72, run.r * 0.55 + blot.g * 0.25 + fine.g * 0.22 + (1.0 - COLOR.r) * 0.25);
		c = mix(c, vec3(0.13, 0.055, 0.025) * (0.7 + fine.g), rust * 0.85);
	}
	c *= 0.86 + 0.28 * soft.r;
	c *= mix(1.0, 0.72 + 0.56 * h, clamp(pr.z, 0.0, 1.0));
	float ao = COLOR.r;
	float worn = COLOR.g * smoothstep(0.30, 0.62, soft.g * 0.5 + soft.r * 0.5);
	c = mix(c, edge[id], worn * 0.75);
	// dust settles in creases
	c = mix(c, vec3(0.16, 0.14, 0.11), (1.0 - smoothstep(0.35, 0.8, ao)) * 0.35);
	float white = 0.0;
	if (snow > 0.0) {
		float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
		white = smoothstep(0.35, 0.62, up + (soft.r - 0.5) * 0.7) * smoothstep(0.15, 0.5, ao + (fine.g - 0.5) * 0.3) * snow;
		c = mix(c, vec3(0.70, 0.76, 0.84) * (0.92 + 0.16 * soft.g), white);
	}
	ALBEDO = c * mix(0.30, 1.0, ao);
	AO = ao;
	AO_LIGHT_AFFECT = 0.35;
	METALLIC = pr.x * (1.0 - white);
	ROUGHNESS = clamp(pr.y + (soft.g - 0.5) * 0.28 - worn * 0.12 + rust * 0.35 + white * 0.5, 0.06, 1.0);
	SPECULAR = 0.5;
	if (id == 8) { EMISSION = c * 2.5; }
	// bump from the height sample, using screen derivatives
	float height = h * pr.z * 0.0016;
	vec3 px = dFdx(VERTEX);
	vec3 py = dFdy(VERTEX);
	// two steps along the surface and how much each one climbs give its slope
	float xx = dot(px, px), xy = dot(px, py), yy = dot(py, py);
	float area = xx * yy - xy * xy;
	if (area > 1e-20) {
		float hx = dFdx(height), hy = dFdy(height);
		vec3 slope = (px * (hx * yy - hy * xy) + py * (hy * xx - hx * xy)) / area;
		float fade = clamp(1.0 - length(VERTEX) / 14.0, 0.0, 1.0);
		NORMAL = normalize(NORMAL - slope * fade);
	}
}
