// Classic foil treatments. Geometry follows the published CSS card-size and positioning boxes.
uniform float reference_reverse_brightness = 0.55;

vec4 classic_base_glare(float t, float middle_alpha, float dark_alpha) {
	return classic_three_stop(vec4(1.0, 1.0, 1.0, 0.8), vec4(1.0, 1.0, 1.0, middle_alpha),
		vec4(0.0, 0.0, 0.0, dark_alpha), vec3(0.10, 0.20, 0.90), t);
}

vec3 classic_glare(vec3 face, vec2 cursor, float radial, float art, vec3 weights, int kind) {
	vec4 main_light;
	vec4 secondary = vec4(0.0);
	vec3 filter_params = vec3(1.0);
	float opacity = 1.0;
	if (kind == 1) {
		main_light = classic_base_glare(radial, 0.50, 0.75);
		secondary = classic_three_stop(vec4(1.0), vec4(1.0, 1.0, 1.0, 0.50),
			vec4(0.0, 0.0, 0.0, 0.50), vec3(0.10, 0.20, 1.20), radial);
		secondary.rgb = radiant_filter(secondary.rgb, 1.0, 1.5, 1.0);
		secondary.a *= hover_strength;
		filter_params = vec3(0.7, 1.5, 1.0);
	} else if (kind == 2) {
		main_light = classic_base_glare(radial, 0.65, 0.50);
		secondary = classic_three_stop(vec4(0.9, 1.0, 1.0, 1.0), vec4(0.39, 0.39, 0.39, 0.25),
			vec4(0.0, 0.0, 0.0, 0.36), vec3(0.05, 0.55, 1.10), radial);
		secondary.rgb = radiant_filter(secondary.rgb, 0.6, 3.0, 1.0);
		filter_params = vec3(0.8, 1.5, 1.0);
		opacity = 0.8;
	} else if (kind == 3) {
		main_light = radiant_rgba_gradient(vec4(0.90, 0.96, 1.0, 0.8), vec4(0.18, 0.17, 0.23, 1.0),
			clamp((radial - 0.05) / 1.45, 0.0, 1.0));
		secondary = vec4(mix(vec3(0.9733, 0.92, 1.0), vec3(0.10), clamp((radial - 0.05) / 0.55, 0.0, 1.0)),
			1.0 - cursor.y * 0.75);
		secondary.rgb = radiant_filter(secondary.rgb, 0.75, 2.5, 2.0);
		filter_params = vec3(0.75, 2.0, 2.0);
		opacity = min(1.0, 0.25 + min(1.0, length(cursor - 0.5) * 2.0));
	} else {
		main_light = classic_base_glare(radial, 0.65, 0.50);
	}
	float mix_weight = max(weights.y, weights.z);
	main_light.a *= weights.y / max(mix_weight, 0.00001);
	secondary.a *= art * weights.z / max(mix_weight, 0.00001);
	vec3 child = secondary.rgb;
	if (kind == 2) {
		child = classic_overlay(main_light.rgb, secondary.rgb);
	} else if (kind == 3) {
		child = soft_light(main_light.rgb, secondary.rgb);
	}
	vec4 layer = radiant_over(main_light, secondary, child);
	layer.rgb = radiant_filter(layer.rgb, filter_params.x, filter_params.y, filter_params.z);
	return mix(face, classic_overlay(face, layer.rgb), layer.a * min(opacity * mix_weight, 1.0));
}

const vec3 CLASSIC_HUES[5] = { vec3(0.78824, 0.16078, 0.94510), vec3(0.05098, 0.74118, 0.91373),
	vec3(0.12941, 0.91373, 0.52157), vec3(0.93333, 0.87451, 0.06275), vec3(0.97255, 0.05490, 0.20784) };

float classic_bar(float uv_x, float stop) {
	float p = mod(uv_x - 0.06, stop - 0.06) + 0.06;
	if (p < 0.09) { return (p - 0.06) / 0.03 * 0.7; }
	if (p < 0.105) { return (0.105 - p) / 0.015 * 0.7; }
	if (p < 0.12) { return (p - 0.105) / 0.015 * 0.7; }
	return clamp((0.15 - p) / 0.03, 0.0, 1.0) * 0.7;
}

vec3 classic_regular_film(vec2 uv, vec2 cursor, float radial, float mask) {
	vec2 size = max(radiant_card_size, vec2(1.0));
	vec2 bg = vec2(0.37, 0.33) + cursor * vec2(0.26, 0.34);
	vec2 scale = vec2(4.0);
	vec2 axis = radiant_gradient_line(radiant_image_uv(uv, scale, (0.5 - bg) * vec2(2.6, 3.5) + 0.5), size * scale, 110.0);
	float step_position = fract(axis.x / axis.y) * 14.0;
	int index = int(step_position);
	vec3 hues = mix(CLASSIC_HUES[index % 5], CLASSIC_HUES[(index + 1) % 5], fract(step_position));
	float scanline = step(2.0, mod(uv.x * size.x, 4.0)) * 0.4;
	vec3 scan = classic_overlay(vec3(scanline), hues);
	vec2 first_pos = vec2((0.5 - bg.x) * 1.65 + 0.5 + bg.y * 0.5, bg.x);
	vec2 second_pos = vec2((0.5 - bg.x) * -0.9 + 0.5 - bg.y * 0.75, bg.y);
	float bar_a = classic_bar(radiant_image_uv(uv, vec2(2.0), first_pos).x, 0.42);
	float bar_b = classic_bar(radiant_image_uv(uv, vec2(2.0), second_pos).x, 0.30);
	vec3 bars = radiant_filter(screen_light(vec3(bar_a), vec3(bar_b)), 1.15, 1.1, 1.0);
	vec3 film = mix(scan, hard_light(scan, bars), mask);
	vec4 brightness = classic_three_stop(vec4(0.90, 0.90, 0.90, 0.8), vec4(0.78, 0.78, 0.78, 0.1),
		vec4(0.0, 0.0, 0.0, 1.0), vec3(0.0, 0.25, 0.90), radial);
	brightness.rgb = radiant_filter(brightness.rgb, 0.6, 4.0, 1.0);
	film = mix(film, set_luminance(film, luminance(brightness.rgb)), brightness.a * mask);
	return radiant_filter(film, 1.1, 1.1, 1.2);
}

vec3 poke_holo_classic(vec3 face, vec2 uv, vec2 cursor, float artwork, float border, float mask, vec3 weights, int kind) {
	float radial = classic_radial(uv, cursor);
	vec3 color = classic_glare(face, cursor, radial, artwork, weights, kind);
	if (kind == 0 || weights.x <= 0.0) { return color; }
	vec3 film;
	float film_alpha = weights.x * mask;
	if (kind == 1) {
		vec2 size = max(radiant_card_size, vec2(1.0));
		vec2 foil_uv = radiant_cover_uv(uv, size, vec2(textureSize(reference_foil, 0)));
		vec3 print_map = reference_foil_at(foil_uv);
		vec2 axis = radiant_gradient_line(radiant_image_uv(uv, vec2(2.0), cursor), size * 2.0, -45.0);
		float band = max(0.0, 1.0 - abs(axis.x / axis.y - 0.5) / 0.35);
		float inverse_distance = classic_radial(radiant_image_uv(uv, vec2(1.2), vec2(0.5)), cursor);
		float ring = inverse_distance < 0.50 ? clamp((0.50 - inverse_distance) / 0.45, 0.0, 1.0)
			: clamp((inverse_distance - 0.50) / 0.30, 0.0, 1.0);
		film = radiant_filter(soft_light(abs(print_map - band), vec3(ring)), reference_reverse_brightness, 1.5, 1.0);
		float center = min(1.0, length(cursor - 0.5) * 2.0);
		film_alpha *= clamp(1.5 * hover_strength - center, 0.0, 1.0) / max(hover_strength, 0.00001);
	} else if (kind == 2) {
		film = classic_regular_film(uv, cursor, radial, mask);
		film_alpha *= artwork;
	} else {
		film = classic_cosmos_film(uv, cursor, radial, mask, false);
		film_alpha *= artwork;
	}
	return mix(color, radiant_color_dodge(color, film), film_alpha);
}
