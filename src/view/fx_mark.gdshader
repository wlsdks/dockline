shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;
// Bullet holes and scorch marks lying on a surface. custom.x = atlas cell
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

void vertex() {
	UV = (UV + vec2(mod(INSTANCE_CUSTOM.x, 4.0), floor(INSTANCE_CUSTOM.x / 4.0))) / vec2(4.0, 3.0);
}

void fragment() {
	vec4 s = texture(atlas, UV);
	ALBEDO = s.rgb * COLOR.rgb;
	ALPHA = s.a * COLOR.a;
	ROUGHNESS = 0.9;
}
