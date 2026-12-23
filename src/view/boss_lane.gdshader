shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled;
// Where the charge will go: arrows filling up towards the moment it starts.
uniform float fill = 0.0;
uniform float len = 12.0;
uniform float wide = 2.0;

void fragment() {
	float along = (1.0 - UV.y) * len;
	float across = abs(UV.x - 0.5) * wide;
	float border = smoothstep(wide * 0.5 - 0.10, wide * 0.5 - 0.05, across);
	float arrow = step(0.55, fract((along + across * 0.9) * 0.55 - fill * 2.0));
	float lit = step(along, fill * len);
	float ends = smoothstep(0.0, 0.8, along) * (1.0 - smoothstep(len - 2.0, len, along));
	ALBEDO = mix(vec3(0.75, 0.08, 0.03), vec3(1.0, 0.16, 0.03), lit);
	ALPHA = (border * 0.75 + arrow * mix(0.10, 0.42, lit)) * ends * smoothstep(0.0, 0.12, fill);
}
