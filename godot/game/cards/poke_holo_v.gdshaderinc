// V-family rendering uses the same display-referred sRGB blend space as the reference CSS.
const vec3 POKE_V_SUNPILLAR[6] = {
	vec3(1.0, 0.478, 0.46), vec3(1.0, 0.9276667, 0.38), vec3(0.659, 1.0, 0.38),
	vec3(0.52, 1.0, 0.968), vec3(0.48, 0.584, 1.0), vec3(0.847, 0.46, 1.0)
};

const vec3 POKE_V_MAX_TINTS[6] = {
	vec3(0.799, 0.1629333, 0.141), vec3(0.424, 0.5104, 0.856),
	vec3(0.1755, 0.6045, 0.5759), vec3(0.112, 0.588, 0.1358),
	vec3(0.70975, 0.2475, 0.8925), vec3(0.799, 0.1629333, 0.141)
};

float poke_v_progress(float value, float first, float last) {
	return clamp((value - first) / (last - first), 0.0, 1.0);
}

float poke_v_circle(vec2 uv, vec2 origin, vec2 image_size) {
	return length((uv - origin) * image_size) / length(max(origin, 1.0 - origin) * image_size);
}

vec4 poke_v_radial_three(float distance, vec3 stops, vec4 first, vec4 middle, vec4 last) {
	if (distance < stops.y) {
		return radiant_rgba_gradient(first, middle, poke_v_progress(distance, stops.x, stops.y));
	}
	return radiant_rgba_gradient(middle, last, poke_v_progress(distance, stops.y, stops.z));
}

float poke_v_gradient_position(vec2 uv, vec2 size, vec2 scale, vec2 position, float angle) {
	// Negative after-layer positions can expose the previous CSS background tile.
	vec2 image_uv = fract(radiant_image_uv(uv, scale, position));
	vec2 line = radiant_gradient_line(image_uv, size * scale, angle);
	return line.x / line.y;
}

vec3 poke_v_pillars(vec2 uv, vec2 size, float background_y, vec2 scale, int first_color, float spacing) {
	float distance = poke_v_gradient_position(uv, size, scale, vec2(0.0, background_y), 0.0);
	float phase = fract((distance - spacing) / (spacing * 6.0)) * 6.0;
	int i = min(int(phase), 5);
	int first = (i + first_color) % 6;
	return mix(POKE_V_SUNPILLAR[first], POKE_V_SUNPILLAR[(first + 1) % 6], phase - float(i));
}

vec3 poke_v_diagonal(vec2 uv, vec2 size, vec2 position, bool reverse) {
	const vec3 dark = vec3(14.0, 21.0, 46.0) / 255.0;
	const vec3 middle = vec3(0.56, 0.64, 0.64);
	const vec3 peak = vec3(0.5614, 0.7586, 0.7586);
	vec2 scale = reverse ? vec2(1.95, 1.0) : vec2(3.0, 1.0);
	float position_on_line = poke_v_gradient_position(uv, size, scale, position, 133.0);
	float phase = fract(position_on_line / 0.12) * 0.12;
	if (phase < 0.038) {
		return mix(dark, middle, phase / 0.038);
	}
	if (phase < 0.045) {
		return mix(middle, peak, poke_v_progress(phase, 0.038, 0.045));
	}
	if (phase < 0.052) {
		return mix(peak, middle, poke_v_progress(phase, 0.045, 0.052));
	}
	return mix(middle, dark, poke_v_progress(phase, 0.052, 0.10));
}

vec3 poke_v_hue(vec3 base, vec3 source) {
	float source_min = min(source.r, min(source.g, source.b));
	float source_max = max(source.r, max(source.g, source.b));
	float base_min = min(base.r, min(base.g, base.b));
	float base_max = max(base.r, max(base.g, base.b));
	vec3 hue = (source - source_min) * (base_max - base_min) / max(source_max - source_min, 0.000001);
	return set_luminance(hue, luminance(base));
}

vec3 poke_v_soft_light(vec3 base, vec3 source) {
	// The CSS soft-light curve uses the cubic below 0.25, and square root above it.
	vec3 cubic = ((16.0 * base - 12.0) * base + 4.0) * base;
	vec3 delta = mix(cubic, sqrt(base), step(vec3(0.25), base));
	vec3 dark = base - (1.0 - 2.0 * source) * base * (1.0 - base);
	vec3 light = base + (2.0 * source - 1.0) * (delta - base);
	return mix(dark, light, step(vec3(0.5), source));
}

vec4 poke_v_masked_foil(vec2 uv, vec2 size) {
	if (!has_reference_foil) {
		return vec4(0.0);
	}
	vec2 foil_uv = radiant_cover_uv(uv, size, vec2(textureSize(reference_foil, 0)));
	return texture(reference_foil, foil_uv);
}

vec3 poke_v_sunpillar_layer(vec2 uv, vec2 cursor, vec2 size, vec2 background, int kind, bool reverse) {
	bool standard = kind == 7 || kind == 9;
	vec2 position = background;
	if (kind == 8 || kind == 13 || kind == 16) {
		position.x += background.y * 0.2;
	}
	vec3 diagonal = poke_v_diagonal(uv, size, reverse ? -position : position, reverse);
	vec2 radial_uv = radiant_image_uv(uv, vec2(2.0, 1.0), background);
	float radial = poke_v_circle(radial_uv, cursor, size * vec2(2.0, 1.0));
	vec4 shade = poke_v_radial_three(radial, vec3(0.12, 0.2, 1.2),
		vec4(0.0, 0.0, 0.0, 0.1), vec4(0.0, 0.0, 0.0, 0.15), vec4(0.0, 0.0, 0.0, 0.25));
	diagonal = mix(diagonal, hard_light(vec3(0.0), diagonal), shade.a);
	vec2 stripe_scale = reverse ? vec2(2.0, 4.0) : vec2(2.0, 7.0);
	vec3 stripe = poke_v_pillars(uv, size, background.y, stripe_scale, reverse ? 5 : 0, 0.05);
	vec3 light = poke_v_hue(diagonal, stripe);
	if (standard) {
		if (has_reference_grain) {
			vec2 grain_uv = radiant_image_uv(uv, vec2(500.0 / size.x, 1.0), vec2(0.5));
			vec4 grain = texture(reference_noise, grain_uv);
			light = mix(light, screen_light(light, grain.rgb), grain.a);
		}
	} else {
		vec4 foil = poke_v_masked_foil(uv, size);
		light = mix(light, poke_v_soft_light(light, foil.rgb), foil.a);
	}
	return light;
}

vec3 poke_v_sunpillar_film(vec2 uv, vec2 cursor, vec2 size, vec2 background, float center, float mask, int kind) {
	bool standard = kind == 7 || kind == 9;
	vec3 shine = poke_v_sunpillar_layer(uv, cursor, size, background, kind, false);
	vec3 reverse = poke_v_sunpillar_layer(uv, cursor, size, background, kind, true);
	vec3 film_filter = vec3(0.4 + center * 0.4, 1.4, 2.25);
	vec3 reverse_filter = vec3(0.8 + center * 0.4, 1.5, 1.25);
	if (standard) {
		film_filter = has_reference_mask ? vec3(0.8, 2.95, 0.65) : vec3(0.7, 2.0, 0.5);
		reverse_filter = vec3(1.0, 2.5, 1.75);
	} else if (kind == 12) {
		film_filter = vec3(0.25 + center * 0.75, 2.0, 1.25);
		reverse_filter = vec3(0.5 + center * 0.75, 1.5, 1.5);
	} else if (kind == 13) {
		film_filter = vec3(0.8 + center * 0.05, 1.75, 1.2);
		reverse_filter = vec3(0.85 + center * 0.4, 2.0, 0.5);
	}
	reverse = radiant_filter(reverse, reverse_filter.x, reverse_filter.y, reverse_filter.z);
	vec3 reverse_blend = standard ? poke_v_soft_light(shine, reverse) : exclusion(shine, reverse);
	shine = mix(shine, reverse_blend, mask);

	// These ::before reflections are in the shine stacking context, under its filter and mask.
	float radial = poke_v_circle(uv, cursor, size);
	if (kind == 8 && has_reference_mask) {
		shine = mix(shine, hard_light(vec3(1.0), shine), 0.75 * (1.0 - poke_v_progress(radial, 0.0, 0.40)));
	} else if (kind == 12) {
		vec4 light = poke_v_radial_three(radial, vec3(0.0, 0.45, 1.20),
			vec4(0.786, 0.8093333, 0.814, 0.75), vec4(0.4883333, 0.465, 0.535, 0.25),
			vec4(0.535, 0.465, 0.5233333, 1.0));
		shine = mix(shine, hard_light(shine, light.rgb), light.a * 0.8 * mask);
	} else if (kind == 13) {
		shine = mix(shine, vec3(1.0), 0.5 * (1.0 - poke_v_progress(radial, 0.0, 0.80)));
	}
	return radiant_filter(shine, film_filter.x, film_filter.y, film_filter.z);
}

vec4 poke_v_max_diagonal(vec2 uv, vec2 size, vec2 background) {
	const vec4 dark = vec4(0.0564, 0.08396, 0.1836, 0.5);
	const vec4 middle = vec4(0.45, 0.55, 0.55, 1.0);
	const vec4 peak = vec4(0.3908333, 0.525, 0.175, 1.0);
	float line = poke_v_gradient_position(uv, size, vec2(6.0), background, 133.0);
	float phase = fract(line / 0.15) * 0.15;
	if (phase < 0.025) {
		return radiant_rgba_gradient(dark, middle, phase / 0.025);
	}
	if (phase < 0.050) {
		return radiant_rgba_gradient(middle, peak, poke_v_progress(phase, 0.025, 0.050));
	}
	if (phase < 0.075) {
		return radiant_rgba_gradient(peak, middle, poke_v_progress(phase, 0.050, 0.075));
	}
	return radiant_rgba_gradient(middle, dark, poke_v_progress(phase, 0.075, 0.100));
}

vec3 poke_v_max_film(vec2 uv, vec2 cursor, vec2 size, vec2 background, float center, float mask) {
	vec2 radial_uv = radiant_image_uv(uv, vec2(2.0), background);
	float radial = poke_v_circle(radial_uv, cursor, size * 2.0);
	const vec4 cyan = vec4(0.5952, 0.89236, 0.9448, 0.6);
	const vec4 green = vec4(0.6343, 0.9057, 0.75643, 0.6);
	const vec4 violet = vec4(0.6956833, 0.5195, 0.8605, 0.6);
	const vec4 red = vec4(0.8768, 0.5632, 0.5893333, 0.6);
	vec4 shine = radial < 0.25 ? radiant_rgba_gradient(cyan, green, radial * 4.0)
		: poke_v_radial_three(radial, vec3(0.25, 0.50, 0.75), green, violet, red);
	vec4 diagonal = poke_v_max_diagonal(uv, size, background);
	shine = radiant_over(shine, diagonal, poke_v_soft_light(shine.rgb, diagonal.rgb));
	float distance = poke_v_gradient_position(uv, size, vec2(11.0), background, -33.0);
	float phase = fract((distance - 0.06) / 0.30) * 5.0;
	int i = min(int(phase), 4);
	vec3 tint = mix(POKE_V_MAX_TINTS[i], POKE_V_MAX_TINTS[i + 1], phase - float(i));
	shine = radiant_over(shine, vec4(tint, 1.0), set_luminance(shine.rgb, luminance(tint)));
	vec4 foil = poke_v_masked_foil(uv, size);
	shine = radiant_over(shine, foil, abs(shine.rgb - foil.rgb));

	// The after layer's second opaque image has no backdrop below it, then the hue layer sits above it.
	vec3 reverse = poke_v_hue(poke_v_diagonal(uv, size, background, false),
		poke_v_pillars(uv, size, background.y, vec2(2.0, 7.0), 5, 0.06));
	reverse = radiant_filter(reverse, 1.0, 1.0, 1.5);
	float after_opacity = hover_strength * (0.3 + center * 0.5);
	vec3 light = mix(shine.rgb, max(shine.rgb, reverse), mask * after_opacity);
	return radiant_filter(light, 0.4 + center * 0.4, 2.0, 1.0);
}

vec3 poke_v_primary_glare(vec3 face, vec2 uv, vec2 cursor, vec2 size, float center, float weight, int kind) {
	float radial = poke_v_circle(uv, cursor, size);
	vec4 light;
	float opacity;
	if (kind == 7 || kind == 9 || kind == 16) {
		light = poke_v_radial_three(radial, vec3(0.0, 0.45, 1.30), vec4(1.0),
			vec4(0.5262, 0.54, 0.5538, 0.33), vec4(0.2, 0.2, 0.2, 0.9));
		light.rgb = radiant_filter(light.rgb, 0.9, 1.75, 1.0);
		opacity = kind == 16 ? 0.4 : 0.5;
	} else if (kind == 10) {
		light = radiant_rgba_gradient(vec4(1.0, 1.0, 1.0, 0.75), vec4(0.0, 0.0, 0.0, 1.0),
			poke_v_progress(radial, 0.0, 1.20));
		opacity = 0.2 + center * 0.8;
	} else if (kind == 12) {
		light = poke_v_radial_three(radial, vec3(0.05, 0.6, 1.50), vec4(0.81, 0.945, 0.99, 1.0),
			vec4(0.612, 0.588, 0.612, 1.0), vec4(0.15, 0.15, 0.15, 1.0));
		light.rgb = radiant_filter(light.rgb, 0.7, 2.0, 1.0);
		opacity = center * 0.75;
	} else {
		vec2 scale = kind == 13 ? vec2(1.7) : vec2(1.2, 1.5);
		vec2 image_uv = radiant_image_uv(uv, scale, vec2(0.5));
		radial = poke_v_circle(image_uv, cursor, scale * size);
		light = poke_v_radial_three(radial, vec3(0.05, 0.6, 1.50), vec4(0.75, 0.75, 0.75, 1.0),
			vec4(0.3325, 0.3558333, 0.3675, 1.0), vec4(0.14, 0.06, 0.1133333, 1.0));
		light.rgb = kind == 13 ? radiant_filter(light.rgb, 1.5, 1.4, 1.0)
			: radiant_filter(light.rgb, 1.0, 1.2, 1.0);
		opacity = 0.75;
	}
	vec3 reflected = kind == 13 ? face * light.rgb : hard_light(face, light.rgb);
	return mix(face, reflected, weight * opacity * light.a);
}

vec3 poke_holo_v(vec3 face, vec2 uv, vec2 cursor, float artwork, float border, float mask, vec3 weights, int kind) {
	vec2 size = max(radiant_card_size, vec2(1.0));
	vec2 background = radiant_background_uv.x < 0.0
		? vec2(0.37, 0.33) + cursor * vec2(0.26, 0.34) : radiant_background_uv;
	float center = min(length(cursor - 0.5) * 2.0, 1.0);
	vec3 color = face;
	// The z-index 3 shine sits above the auto-index glare in the flattened card front.
	if (weights.y > 0.0) {
		color = poke_v_primary_glare(color, uv, cursor, size, center, weights.y, kind);
	}
	if (kind == 12 && has_reference_mask) {
		float radial = poke_v_circle(uv, cursor, size);
		float radial_mask = 0.5 * poke_v_progress(radial, 0.0, 1.2);
		mask = mask + (1.0 - mask) * radial_mask;
	}
	if (weights.x > 0.0 && mask > 0.0) {
		vec3 film = kind == 10 ? poke_v_max_film(uv, cursor, size, background, center, mask)
			: poke_v_sunpillar_film(uv, cursor, size, background, center, mask, kind);
		color = mix(color, radiant_color_dodge(color, film), weights.x * mask);
	}
	return color;
}
