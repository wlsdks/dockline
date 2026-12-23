shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled;
// Shock wave running out along the ground. r and reach in metres; the quad spans reach.
uniform float r = 0.0;
uniform float reach = 9.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * reach;
	float d = length(p);
	float a = atan(p.y, p.x);
	float rough = sin(a * 23.0) * 0.05 + sin(a * 61.0 + d * 9.0) * 0.04;
	float edge = smoothstep(r - 0.10, r - 0.02, d + rough) * (1.0 - smoothstep(r, r + 0.10, d + rough));
	float wake = smoothstep(r - 1.7, r, d) * step(d, r);
	float fade = 1.0 - smoothstep(reach * 0.75, reach, r);
	ALBEDO = vec3(1.0, 0.50, 0.14) * (edge * 2.6 + wake * wake * 0.45) * fade;
}
