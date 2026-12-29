shader_type canvas_item;

uniform sampler2D screen_copy : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(0.10, 0.15, 0.19, 0.38);
uniform float fade : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec3 blurred = textureLod(screen_copy, SCREEN_UV, 2.25).rgb;
	COLOR = vec4(mix(blurred, tint.rgb, tint.a), fade);
}
