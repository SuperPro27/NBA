shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform sampler2D front_art : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D back_art : source_color, filter_linear_mipmap, repeat_disable;

instance uniform float show_back = 0.0;
instance uniform float reflection_opacity = 1.0;

void fragment() {
	// Mirror the print vertically, then fade it into the floor from the foil's seal.
	vec2 mirrored_uv = vec2(UV.x, 1.0 - UV.y);
	vec4 front = texture(front_art, mirrored_uv);
	vec4 back = texture(back_art, vec2(1.0 - mirrored_uv.x, mirrored_uv.y));
	vec4 print = mix(front, back, show_back);
	if (print.a < 0.5) {
		discard;
	}
	ALBEDO = print.rgb * vec3(0.78, 0.84, 1.0);
	ALPHA = print.a * pow(max(0.0, 1.0 - UV.y), 1.4) * 0.42 * reflection_opacity;
}
