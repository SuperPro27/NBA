// Poke Holo's Amazing, Trainer Gallery, Rainbow, Gold, and Shiny styles.
// Values and layer order follow the individual stylesheets at poke-holo.simey.me/css/cards/.
vec3 special_hsl(float hue, float saturation, float lightness) {
	vec3 channel = clamp(abs(mod(hue / 60.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
	float chroma = (1.0 - abs(2.0 * lightness - 1.0)) * saturation;
	return lightness + (channel - 0.5) * chroma;
}

float special_ramp(float value, float start, float end) {
	return clamp((value - start) / (end - start), 0.0, 1.0);
}

float special_radial(vec2 uv, vec2 cursor, vec2 size) {
	float farthest = length(max(cursor, 1.0 - cursor) * size);
	return length((uv - cursor) * size) / max(farthest, 0.00001);
}

float special_axis(vec2 uv, vec2 size, vec2 scale, vec2 position, float degrees) {
	vec2 projected = radiant_gradient_line(fract(radiant_image_uv(uv, scale, position)), size * scale, degrees);
	return projected.x / projected.y;
}

vec3 special_soft(vec3 backdrop, vec3 source) {
	vec3 dark = backdrop - (1.0 - 2.0 * source) * backdrop * (1.0 - backdrop);
	vec3 curve = mix(((16.0 * backdrop - 12.0) * backdrop + 4.0) * backdrop, sqrt(backdrop),
		step(vec3(0.25), backdrop));
	return mix(dark, backdrop + (2.0 * source - 1.0) * (curve - backdrop), step(vec3(0.5), source));
}

vec3 special_hue(vec3 backdrop, vec3 source) {
	float lowest = min(source.r, min(source.g, source.b));
	float span = max(source.r, max(source.g, source.b)) - lowest;
	float saturation = max(backdrop.r, max(backdrop.g, backdrop.b)) - min(backdrop.r, min(backdrop.g, backdrop.b));
	return set_luminance((source - lowest) * saturation / max(span, 0.00001), luminance(backdrop));
}

vec4 special_glitter(vec2 uv, vec2 size, vec2 position, vec2 shift) {
	if (!has_reference_glitter) {
		return vec4(0.0);
	}
	const vec2 scale = vec2(0.25);
	vec2 tile = size * scale;
	return radiant_glitter_sample(radiant_image_uv(uv, scale, position) - shift / tile, tile);
}

vec4 special_plate(vec2 uv, vec2 size) {
	if (!has_reference_foil) {
		return vec4(0.0);
	}
	vec2 foil_uv = radiant_cover_uv(uv, size, vec2(textureSize(reference_foil, 0)));
	return texture(reference_foil, foil_uv);
}

vec3 special_palette(float position, int palette) {
	// Sunpillar :before starts with violet. :after starts with pink.
	vec3 colors[7];
	if (palette >= 2) {
		vec3 warm = palette == 3 ? special_hsl(2.0, 0.70, 0.58) : special_hsl(2.0, 0.74, 0.59);
		colors = vec3[7](special_hsl(283.0, 0.49, 0.60), warm,
			special_hsl(53.0, 0.67, 0.53), special_hsl(93.0, 0.56, 0.52), special_hsl(176.0, 0.38, 0.50),
			special_hsl(228.0, 1.0, 0.77), special_hsl(283.0, 0.49, 0.61));
	} else {
		vec3 red = special_hsl(2.0, 1.0, 0.73);
		vec3 yellow = special_hsl(53.0, 1.0, 0.69);
		vec3 lime = special_hsl(93.0, 1.0, 0.69);
		vec3 mint = special_hsl(176.0, 1.0, 0.76);
		vec3 violet = special_hsl(228.0, 1.0, 0.74);
		vec3 pink = special_hsl(283.0, 1.0, 0.73);
		if (palette == 1) {
			colors = vec3[7](pink, red, yellow, lime, mint, violet, pink);
		} else {
			colors = vec3[7](red, yellow, lime, mint, violet, pink, red);
		}
	}
	float phase = fract((position - 0.05) / 0.30) * 6.0;
	int index = min(int(phase), 5);
	return mix(colors[index], colors[index + 1], phase - float(index));
}

vec3 special_rainbow_colors(float position) {
	vec3 colors[8] = vec3[8](special_hsl(0.0, 0.57, 0.37), special_hsl(40.0, 0.53, 0.39),
		special_hsl(90.0, 0.60, 0.35), special_hsl(180.0, 0.60, 0.35), special_hsl(180.0, 0.60, 0.35),
		special_hsl(210.0, 0.57, 0.39), special_hsl(280.0, 0.55, 0.31), special_hsl(0.0, 0.57, 0.37));
	float phase = fract(position * 3.0) * 7.0;
	int index = min(int(phase), 6);
	return mix(colors[index], colors[index + 1], phase - float(index));
}

vec4 special_amazing_glare(float radial, bool extra) {
	vec4 first = vec4(special_hsl(50.0, 0.20, 0.90), extra ? 0.75 : 0.45);
	vec4 middle = vec4(special_hsl(150.0, 0.20, 0.30), extra ? 0.65 : 0.45);
	vec4 last = vec4(vec3(0.0), extra ? 1.0 : 0.90);
	if (radial < 0.45) {
		return radiant_rgba_gradient(first, middle, special_ramp(radial, 0.0, 0.45));
	}
	return radiant_rgba_gradient(middle, last, special_ramp(radial, 0.45, extra ? 0.90 : 1.20));
}

vec3 special_amazing(vec3 face, vec2 uv, vec2 size, vec2 background, float radial, float center, float mask, vec3 weights) {
	vec4 glare = special_amazing_glare(radial, false);
	vec4 glare_extra = special_amazing_glare(radial, true);
	glare_extra.rgb = radiant_filter(glare_extra.rgb, 1.0, 1.5, 1.0);
	float glare_weight = max(weights.y, weights.z);
	if (glare_weight > 0.0) {
		glare.a *= weights.y / glare_weight;
		glare_extra.a *= mask * weights.z / glare_weight;
		glare = radiant_over(glare, glare_extra, hard_light(glare_extra.rgb, glare.rgb));
	}
	vec3 reflection = radiant_filter(glare.rgb, 0.9, 2.0, 1.0);
	vec3 lit = mix(face, hard_light(reflection, face), glare_weight * glare.a);
	if (weights.x <= 0.0 || mask <= 0.0) {
		return lit;
	}
	vec4 gradient = radial < 0.5
		? radiant_rgba_gradient(vec4(special_hsl(150.0, 0.20, 0.10), 1.0),
			vec4(special_hsl(177.0, 0.22, 0.80), 0.10), special_ramp(radial, 0.10, 0.50))
		: radiant_rgba_gradient(vec4(special_hsl(177.0, 0.22, 0.80), 0.10),
			vec4(vec3(0.95), 0.98), special_ramp(radial, 0.50, 0.90));
	vec4 glints = special_glitter(uv, size, vec2(0.55), vec2(0.0));
	vec4 shine = radiant_over(gradient, glints, color_burn(gradient.rgb, glints.rgb));
	glints = special_glitter(uv, size, vec2(0.40, 0.45), vec2(0.0));
	shine = radiant_over(shine, glints, special_soft(shine.rgb, glints.rgb));
	vec4 light = radial < 0.5
		? radiant_rgba_gradient(vec4(special_hsl(50.0, 0.20, 0.90), 0.95), vec4(vec3(181.0, 139.0, 164.0) / 255.0, 0.50),
			special_ramp(radial, 0.10, 0.50))
		: radiant_rgba_gradient(vec4(vec3(181.0, 139.0, 164.0) / 255.0, 0.50), vec4(0.0, 0.0, 0.0, 1.0),
			special_ramp(radial, 0.50, 0.60));
	vec4 plate = special_plate(uv, size);
	light = radiant_over(light, plate, color_burn(light.rgb, plate.rgb));
	light.a *= 0.5;
	shine = radiant_over(shine, light, max(shine.rgb, light.rgb));
	float phase = special_axis(uv, size, vec2(4.0, 8.0), 0.5 + (0.5 - background) * 3.0, 133.0);
	vec3 rainbow = special_palette(phase, 1) * (0.75 - center * 0.5);
	shine = radiant_over(shine, vec4(rainbow, 1.0), saturation_blend(shine.rgb, rainbow));
	vec3 filtered = radiant_filter(shine.rgb, 1.0, 1.0, 0.9);
	return mix(lit, radiant_color_dodge(lit, filtered), weights.x * mask * shine.a);
}

vec3 special_gallery(vec3 face, vec2 uv, vec2 size, vec2 cursor, vec2 background, float radial, float center,
		float mask, float border, vec3 weights) {
	vec4 glare = radial < 0.35
		? radiant_rgba_gradient(vec4(1.0), vec4(vec3(1.0), 0.60), special_ramp(radial, 0.10, 0.35))
		: radiant_rgba_gradient(vec4(vec3(1.0), 0.60), vec4(special_hsl(180.0, 0.11, 0.35), 1.0),
			special_ramp(radial, 0.35, 0.60));
	vec3 lit = mix(face, special_soft(face, glare.rgb), weights.y * glare.a);
	if (weights.x <= 0.0 || mask * border <= 0.0) {
		return lit;
	}
	float phase = special_axis(uv, size, vec2(3.0, 4.0), vec2(0.0, background.y), -22.0);
	vec4 shine = vec4(special_palette(phase, 2), 0.75);
	vec2 ellipse = radiant_image_uv(uv, vec2(4.0, 5.0), vec2(0.5));
	float distance = radiant_ellipse_distance(ellipse, 0.25 + 0.5 * cursor);
	vec4 edge = distance < 0.4
		? radiant_rgba_gradient(vec4(1.0), vec4(special_hsl(300.0, 1.0, 0.11), 0.60), special_ramp(distance, 0.05, 0.40))
		: radiant_rgba_gradient(vec4(special_hsl(300.0, 1.0, 0.11), 0.60), vec4(vec3(0.22), 1.0),
			special_ramp(distance, 0.40, 1.20));
	edge.rgb = radiant_filter(edge.rgb, 0.4 + center * 0.2, 0.85, 1.1);
	edge.a *= mask;
	shine = radiant_over(shine, edge, hard_light(shine.rgb, edge.rgb));
	vec3 filtered = radiant_filter(shine.rgb, 0.5 + center * 0.3, 2.3, 1.0);
	return mix(lit, radiant_color_dodge(lit, filtered), weights.x * mask * border * shine.a);
}

vec3 special_rainbow(vec3 face, vec2 uv, vec2 size, vec2 cursor, vec2 background, float radial, float center,
		float mask, vec3 weights, bool alternate) {
	vec4 glare;
	if (alternate) {
		glare = radial < 0.45
			? radiant_rgba_gradient(vec4(special_hsl(50.0, 0.20, 0.90), 0.75),
				vec4(special_hsl(150.0, 0.20, 0.30), 0.65), special_ramp(radial, 0.0, 0.45))
			: radiant_rgba_gradient(vec4(special_hsl(150.0, 0.20, 0.30), 0.65), vec4(0.0, 0.0, 0.0, 1.0),
				special_ramp(radial, 0.45, 1.0));
		glare.rgb = radiant_filter(glare.rgb, 0.9, 2.0, 1.0);
	} else {
		glare = radial < 0.3
			? radiant_rgba_gradient(vec4(vec3(0.80), 1.0), vec4(special_hsl(187.0, 0.10, 0.85), 0.25),
				special_ramp(radial, 0.0, 0.30))
			: radiant_rgba_gradient(vec4(special_hsl(187.0, 0.10, 0.85), 0.25), vec4(special_hsl(197.0, 0.06, 0.25), 1.0),
				special_ramp(radial, 0.30, 1.20));
		glare.rgb = radiant_filter(glare.rgb, 0.9, 1.75, 1.0);
	}
	vec3 reflection = alternate ? hard_light(glare.rgb, face) : hard_light(face, glare.rgb);
	vec3 lit = mix(face, reflection, weights.y * glare.a * (alternate ? 0.75 : center * 0.9));
	if (weights.x <= 0.0 || mask <= 0.0) {
		return lit;
	}
	vec4 glints = special_glitter(uv, size, vec2(0.5), vec2(0.0));
	vec2 lower_position = alternate ? background * 1.5 : 0.25 + cursor * 0.5;
	float phase = special_axis(uv, size, vec2(4.0), lower_position, -30.0);
	vec3 lower = special_rainbow_colors(phase);
	vec3 shine = mix(lower, alternate ? hard_light(glints.rgb, lower) : special_soft(lower, glints.rgb), glints.a);
	if (alternate) {
		phase = special_axis(uv, size, vec2(2.0, 4.0), vec2(0.0, background.y), 133.0);
		vec3 color = special_palette(phase, 3);
		shine = mix(shine, set_luminance(shine, luminance(color)), 0.75);
	} else {
		phase = special_axis(uv, size, vec2(2.0), lower_position, -45.0);
		vec3 color = mix(special_hsl(0.0, 0.57, 0.37), special_hsl(180.0, 0.60, 0.35), phase);
		shine = set_luminance(shine, luminance(color));
	}
	vec4 plate = special_plate(uv, size);
	vec3 etched = alternate ? radiant_filter(plate.rgb, 1.5, 1.5, 1.0) : radiant_filter(plate.rgb, 2.5, 1.0, 1.0);
	float plate_alpha = plate.a * mask * (alternate ? (center + 0.60) * 0.40 : (center + 0.40) * 0.60);
	shine = mix(shine, alternate ? radiant_color_dodge(shine, etched) : min(shine, etched), plate_alpha);
	phase = special_axis(uv, size, vec2(4.0), alternate ? -1.5 * background : cursor, -60.0);
	vec3 upper = special_rainbow_colors(phase);
	upper = mix(upper, alternate ? hard_light(glints.rgb, upper) : special_soft(upper, glints.rgb), glints.a);
	upper = radiant_filter(upper, alternate ? 0.6 + center * 0.5 : 0.55 + center * 0.3,
		alternate ? 3.0 : 2.0, 1.0);
	shine = mix(shine, radiant_color_dodge(shine, upper), alternate ? min(1.0, 1.2 - center * 0.5) : 1.0);
	shine = radiant_filter(shine, alternate ? 0.3 + center * 0.3 : 0.6 + center * 0.25,
		alternate ? 3.0 : 2.2, alternate ? 1.8 : 0.75);
	return mix(lit, radiant_color_dodge(lit, shine), weights.x * mask);
}

vec3 special_gold_conic(vec2 uv, vec2 size) {
	vec3 greens = special_hsl(176.0, 1.0, 0.76);
	vec3 colors[5] = vec3[5](greens, special_hsl(228.0, 1.0, 0.74), special_hsl(283.0, 1.0, 0.73),
		special_hsl(2.0, 1.0, 0.73), greens);
	vec2 point = (uv - 0.5) * size;
	float phase = fract(atan(point.x + 0.000001, -point.y) / 6.283185307) * 4.0;
	int index = min(int(phase), 3);
	return mix(colors[index], colors[index + 1], phase - float(index));
}

vec3 special_gold(vec3 face, vec2 uv, vec2 size, vec2 cursor, float radial, float center, float mask, vec3 weights) {
	vec4 glare = radiant_rgba_gradient(vec4(special_hsl(45.0, 0.08, 0.80), 0.30),
		vec4(special_hsl(22.0, 0.15, 0.12), 1.0), special_ramp(radial, 0.0, 1.8));
	vec3 reflected = radiant_filter(glare.rgb, 1.3, 1.5, 1.0);
	vec3 lit = mix(face, hard_light(face, reflected), weights.y * glare.a);
	if (weights.x <= 0.0 || mask <= 0.0) {
		return lit;
	}
	vec4 gradient = radiant_rgba_gradient(vec4(vec3(0.0), 0.98), vec4(vec3(0.95), 0.15), special_ramp(radial, 0.10, 0.90));
	vec3 conic = special_gold_conic(uv, size);
	vec4 shine = radiant_over(gradient, vec4(conic, 1.0), hard_light(conic, gradient.rgb));
	vec4 glints = special_glitter(uv, size, vec2(0.55), vec2(0.0));
	shine = radiant_over(shine, glints, hard_light(shine.rgb, glints.rgb));
	glints = special_glitter(uv, size, vec2(0.45), vec2(0.0));
	shine = radiant_over(shine, glints, special_soft(shine.rgb, glints.rgb));
	float phase = special_axis(uv, size, vec2(1.0), vec2(0.5), 45.0);
	vec3 gold = mix(special_hsl(46.0, 0.95, 0.50), special_hsl(52.0, 1.0, 0.69), phase);
	vec4 glow = radiant_rgba_gradient(vec4(special_hsl(10.0, 0.20, 0.90), 0.95),
		vec4(0.0, 0.0, 0.0, 1.0), special_ramp(radial, 0.10, 0.70));
	vec4 etching = radiant_over(glow, vec4(gold, 1.0), gold * glow.rgb);
	vec4 plate = special_plate(uv, size);
	etching = radiant_over(etching, plate, hard_light(etching.rgb, plate.rgb));
	etching.rgb = radiant_filter(etching.rgb, 1.25, 1.25, 0.35);
	etching.a *= 0.8;
	shine = radiant_over(shine, etching, max(shine.rgb, etching.rgb));
	glints = special_glitter(uv, size, vec2(0.5), 1.0 - 2.0 * cursor);
	glints.rgb = radiant_filter(glints.rgb, 0.6 + center * 0.6, 1.5, 1.0);
	shine = radiant_over(shine, glints, hard_light(glints.rgb, shine.rgb));
	vec3 filtered = radiant_filter(shine.rgb, 0.4 + center * 0.2, 1.0, 2.7);
	return mix(lit, radiant_color_dodge(lit, filtered), weights.x * mask * shine.a);
}

vec3 special_shiny_beams(float position) {
	vec3 dark = vec3(14.0, 21.0, 46.0) / 255.0;
	vec3 pale = special_hsl(180.0, 0.10, 0.60);
	vec3 peak = special_hsl(180.0, 0.29, 0.66);
	float phase = fract(position / 0.12) * 0.12;
	if (phase < 0.038) {
		return mix(dark, pale, special_ramp(phase, 0.0, 0.038));
	}
	if (phase < 0.045) {
		return mix(pale, peak, special_ramp(phase, 0.038, 0.045));
	}
	if (phase < 0.052) {
		return mix(peak, pale, special_ramp(phase, 0.045, 0.052));
	}
	return mix(pale, dark, special_ramp(phase, 0.052, 0.10));
}

vec3 special_shiny_stack(vec2 uv, vec2 size, vec2 cursor, vec2 background, vec4 plate, bool upper) {
	vec2 radial_uv = fract(radiant_image_uv(uv, vec2(2.0, 1.0), background));
	float radial = special_radial(radial_uv, cursor, size * vec2(2.0, 1.0));
	float opacity = radial < 0.2
		? mix(0.10, 0.15, special_ramp(radial, 0.12, 0.20))
		: mix(0.15, 0.25, special_ramp(radial, 0.20, 1.2));
	vec4 shade = vec4(0.0, 0.0, 0.0, opacity);
	vec2 stripes_position = vec2(background.x + background.y * 0.2, background.y) * (upper ? -1.0 : 1.0);
	vec2 stripes_scale = vec2(upper ? 1.95 : 3.0, 1.0);
	vec3 beams = special_shiny_beams(special_axis(uv, size, stripes_scale, stripes_position, 133.0));
	vec3 light = radiant_over(shade, vec4(beams, 1.0), hard_light(vec3(0.0), beams)).rgb;
	float phase = special_axis(uv, size, vec2(2.0, upper ? 4.0 : 7.0), vec2(0.0, background.y), 0.0);
	light = special_hue(light, special_palette(phase, upper ? 1 : 0));
	return mix(light, special_soft(light, plate.rgb), plate.a);
}

vec3 special_shiny(vec3 face, vec2 uv, vec2 size, vec2 cursor, vec2 background, float radial, float center,
		float mask, float artwork, vec3 weights, bool shiny_v) {
	vec3 reflected;
	vec3 lit;
	if (shiny_v) {
		vec2 expanded = fract(radiant_image_uv(uv, vec2(1.2, 1.4), vec2(0.5)));
		float distance = special_radial(expanded, cursor, size * vec2(1.2, 1.4));
		reflected = distance < 0.8
			? mix(vec3(0.90), special_hsl(200.0, 0.05, 0.45), special_ramp(distance, 0.05, 0.80))
			: mix(special_hsl(200.0, 0.05, 0.45), special_hsl(320.0, 0.40, 0.10), special_ramp(distance, 0.80, 1.50));
		lit = mix(face, min(face, radiant_filter(reflected, 0.88, 2.25, 0.7)), weights.y * center * 0.75);
	} else {
		reflected = mix(vec3(1.0), special_hsl(320.0, 0.05, 0.15), special_ramp(radial, 0.0, 1.50));
		lit = mix(face, face * radiant_filter(reflected, 1.2, 1.0, 0.7), weights.y * center);
	}
	float foil_area = mask * (shiny_v ? 1.0 : artwork);
	if (weights.x <= 0.0 || foil_area <= 0.0) {
		return lit;
	}
	vec4 plate = special_plate(uv, size);
	vec3 base = special_shiny_stack(uv, size, cursor, background, plate, false);
	vec3 upper = special_shiny_stack(uv, size, cursor, background, plate, true);
	upper = radiant_filter(upper, 0.8 + 0.4 * center, 1.5, 1.25);
	vec3 shine = mix(base, exclusion(base, upper), mask);
	shine = mix(shine, hard_light(vec3(1.0), shine), 0.75 * (1.0 - special_ramp(radial, 0.0, 0.40)));
	shine = radiant_filter(shine, 0.4 + 0.4 * center, 1.4, 2.25);
	return mix(lit, radiant_color_dodge(lit, shine), weights.x * foil_area);
}

vec3 poke_holo_special(vec3 face, vec2 uv, vec2 cursor, float artwork, float border, float mask, vec3 weights, int kind) {
	vec2 size = max(radiant_card_size, vec2(1.0));
	vec2 background = radiant_background_uv.x < 0.0
		? vec2(0.37, 0.33) + cursor * vec2(0.26, 0.34) : radiant_background_uv;
	float center = min(length(cursor - 0.5) * 2.0, 1.0);
	float radial = special_radial(uv, cursor, size);
	if (kind == 4) {
		return special_amazing(face, uv, size, background, radial, center, has_reference_mask ? mask : artwork, weights);
	}
	if (kind == 6) {
		return special_gallery(face, uv, size, cursor, background, radial, center, mask, border, weights);
	}
	if (kind == 11 || kind == 14) {
		return special_rainbow(face, uv, size, cursor, background, radial, center, mask, weights, kind == 11);
	}
	if (kind == 15) {
		return special_gold(face, uv, size, cursor, radial, center, mask, weights);
	}
	return special_shiny(face, uv, size, cursor, background, radial, center, mask, artwork, weights, reference_variant == 2);
}
