shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D front_art : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D back_art : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

instance uniform float focus = 0.0;
instance uniform float wrapper_opacity = 1.0;
instance uniform float selection_flash = 0.0;

void fragment() {
	if (wrapper_opacity < 0.999) {
		float screen_noise = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (screen_noise > wrapper_opacity) {
			discard;
		}
	}
	vec4 front = texture(front_art, UV);
	vec4 back = texture(back_art, UV);
	vec4 print = mix(front, back, step(0.5, UV2.x));
	float edge = step(1.5, UV2.x);
	if (print.a < 0.5 && edge < 0.5) {
		discard;
	}
	print.rgb = mix(print.rgb, vec3(0.48, 0.49, 0.54), edge);
	vec3 normal = normalize(NORMAL);
	vec3 view = normalize(VIEW);
	vec3 reflection = (INV_VIEW_MATRIX * vec4(reflect(-view, normal), 0.0)).xyz;
	float facing = clamp(dot(normal, view), 0.0, 1.0);
	float grazing = pow(1.0 - facing, 2.4);

	// Leave the printed shadows intact under the reflection.
	float ink_luma = dot(print.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 ink = clamp(mix(vec3(ink_luma), print.rgb, 1.0 + 0.10 * focus), vec3(0.0), vec3(1.0));
	vec3 lit = ink * mix(vec3(0.53, 0.55, 0.76), vec3(1.0), focus);

	float seal = 1.0 - smoothstep(0.018, 0.098, min(UV.y, 1.0 - UV.y));
	float side = 1.0 - smoothstep(0.012, 0.073, min(UV.x, 1.0 - UV.x));
	float strip_center = 0.34 + UV.y * 0.22 + clamp(reflection.x, -0.62, 0.62) * 0.76;
	float strip_distance = (UV.x - strip_center) * 13.0;
	float halo = exp(-strip_distance * strip_distance);
	float strip = exp(-4.5 * strip_distance * strip_distance);
	float turned = smoothstep(0.07, 0.43, abs(reflection.x));
	float face_glint = (0.044 * halo + 0.18 * strip) * turned;
	float seal_glint = seal * (0.028 + 0.13 * halo) * smoothstep(0.12, 0.64, ink_luma);
	float edge_glint = side * (0.017 + 0.14 * grazing) + grazing * 0.066;
	float foil = (face_glint + seal_glint + edge_glint) * mix(0.55, 1.0, focus);
	vec3 warm = vec3(1.0, 0.91, 0.77);
	vec3 cool = vec3(0.64, 0.83, 1.0);
	vec3 reflected_light = mix(cool, warm, smoothstep(-0.42, 0.35, reflection.x));
	lit += (vec3(1.0) - lit) * reflected_light * foil;
	lit += selection_flash * (print.rgb * 0.67 + warm * (0.06 + halo * 0.15));
	// Pale atmospheric falloff on the far side of the ring. Keep the ink opaque
	// so the motion dither never appears on a stationary wrapper.
	float haze = 1.0 - smoothstep(0.0, 0.34, focus);
	ALBEDO = mix(lit, vec3(0.65, 0.76, 0.94), 0.44 * haze);
}
