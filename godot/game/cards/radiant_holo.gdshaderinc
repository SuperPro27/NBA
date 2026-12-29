// Radiant foil treatment.
uniform vec2 radiant_background_uv = vec2(-1.0);
// The default is the Metal-type glow on Radiant Jirachi, in sRGB.
uniform vec3 radiant_card_glow = vec3(0.64, 0.752, 0.76);

const float RADIANT_GRID_STEPS[10] = {
	0.10, 0.20, 0.35, 0.425, 0.50, 0.425, 0.35, 0.20, 0.10, 0.0
};

const vec3 RADIANT_FOIL_COLORS[7] = {
	vec3(0.99250, 0.72175, 0.70750),
	vec3(0.68000, 0.85600, 1.00000),
	vec3(1.00000, 0.84500, 0.70000),
	vec3(0.72000, 1.00000, 0.9066667),
	vec3(0.99220, 0.74780, 0.95554),
	vec3(0.70750, 0.95450, 0.99250),
	vec3(0.99250, 0.72175, 0.70750)
};

float radiant_grid(vec2 uv, vec2 card_size, vec2 position, float angle) {
	const vec2 image_scale = vec2(2.1);
	vec2 image_uv = radiant_image_uv(uv, image_scale, position);
	vec2 line = radiant_gradient_line(image_uv, card_size * image_scale, angle);
	float phase = fract(line.x / (line.y * 0.12)) * 10.0;
	int index = min(int(phase), 9);
	// The 0.01% between the repeated stops is a real interpolation interval.
	float transition = clamp((phase - float(index)) * 120.0, 0.0, 1.0);
	return mix(RADIANT_GRID_STEPS[max(index - 1, 0)], RADIANT_GRID_STEPS[index], transition);
}

float radiant_ellipse_distance(vec2 uv, vec2 origin) {
	// An ellipse through the farthest corner uses the farthest-side radii times sqrt(2).
	vec2 radii = max(origin, 1.0 - origin) * 1.41421356;
	return length((uv - origin) / radii);
}

vec4 radiant_over(vec4 backdrop, vec4 source, vec3 blended) {
	// Mix with the unblended source in transparent backdrop pixels before source-over.
	vec3 source_rgb = mix(source.rgb, blended, backdrop.a);
	float backdrop_alpha = backdrop.a * (1.0 - source.a);
	float alpha = source.a + backdrop_alpha;
	vec3 premultiplied = source_rgb * source.a + backdrop.rgb * backdrop_alpha;
	return vec4(premultiplied / max(alpha, 0.000001), alpha);
}

vec2 radiant_cover_uv(vec2 uv, vec2 card_size, vec2 image_size) {
	vec2 scale = image_size * max(card_size.x / image_size.x, card_size.y / image_size.y) / card_size;
	return radiant_image_uv(uv, scale, vec2(0.5));
}

vec3 radiant_plate(vec2 uv, vec2 card_size, vec2 background_uv) {
	const vec2 image_scale = vec2(4.0, 1.0);
	vec2 position = (background_uv - 0.5) * -2.5 + 0.5;
	vec2 image_uv = radiant_image_uv(uv, image_scale, position);
	vec2 line = radiant_gradient_line(image_uv, card_size * image_scale, 55.0);
	// The first stop is at 200px and the repeated endpoint is at 1400px.
	float phase = fract((line.x - 200.0) / 1200.0) * 6.0;
	int index = min(int(phase), 5);
	vec3 rainbow = mix(RADIANT_FOIL_COLORS[index], RADIANT_FOIL_COLORS[index + 1], phase - float(index));
	if (has_reference_foil) {
		vec2 foil_uv = radiant_cover_uv(uv, card_size, vec2(textureSize(reference_foil, 0)));
		vec4 foil = texture(reference_foil, foil_uv);
		rainbow = mix(rainbow, hard_light(rainbow, foil.rgb), foil.a);
	}
	return radiant_filter(rainbow, 0.6, 3.0, 2.0);
}

vec4 radiant_glitter_sample(vec2 uv, vec2 tile_size) {
	vec2 source_size = vec2(textureSize(reference_noise, 0));
	if (all(lessThanEqual(source_size, tile_size))) {
		return texture(reference_noise, uv);
	}
	// A CSS pixel covers multiple glitter texels after background-size scales the tile to 15%.
	// Prefilter that footprint in premultiplied sRGB before applying the CSS blend mode.
	vec2 subpixel = 1.0 / (tile_size * 3.0);
	vec4 accumulated = vec4(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec4 sample_color = texture(reference_noise, uv + vec2(float(x), float(y)) * subpixel);
			accumulated += vec4(sample_color.rgb * sample_color.a, sample_color.a);
		}
	}
	return vec4(accumulated.rgb / max(accumulated.a, 0.000001), accumulated.a / 9.0);
}

vec4 radiant_sparkle(vec2 uv, vec2 origin, vec2 card_size) {
	vec2 glow_uv = radiant_image_uv(uv, vec2(3.5), vec2(0.5));
	float radial = radiant_ellipse_distance(glow_uv, origin);
	vec4 spark = radiant_rgba_gradient(vec4(vec3(0.58), 0.8), vec4(vec3(0.20), 0.9),
		clamp((radial - 0.10) / 0.10, 0.0, 1.0));
	spark.a = mix(spark.a, 0.5, clamp((radial - 0.20) / 0.30, 0.0, 1.0));
	if (has_reference_glitter) {
		vec2 glitter_uv = radiant_image_uv(uv, vec2(0.15), vec2(0.5));
		vec4 glitter = radiant_glitter_sample(glitter_uv, card_size * 0.15);
		spark = radiant_over(spark, glitter, radiant_color_dodge(spark.rgb, glitter.rgb));
	}
	return vec4(radiant_filter(spark.rgb, 0.66, 2.0, 0.5), spark.a);
}

vec3 radiant_film(vec3 face, vec2 uv, vec2 cursor, float mask, float plate_window) {
	vec2 card_size = max(radiant_card_size, vec2(1.0));
	vec2 background_uv = radiant_background_uv.x < 0.0
		? vec2(0.37, 0.33) + cursor * vec2(0.26, 0.34) : radiant_background_uv;
	vec2 origin = cursor * 0.5 + 0.25;
	vec2 grid_position = (background_uv - 0.5) * 1.5 + 0.5;
	float beams = min(radiant_grid(uv, card_size, grid_position, 45.0),
		radiant_grid(uv, card_size, grid_position, -45.0));
	float radial = radiant_ellipse_distance(uv, origin);
	vec3 glow = mix(vec3(0.95), radiant_card_glow, clamp((radial - 0.20) / 1.10, 0.0, 1.0));
	vec3 shine = exclusion(vec3(beams), glow);
	if (plate_window > 0.0) {
		vec3 plate = radiant_plate(uv, card_size, background_uv);
		shine = mix(shine, radiant_color_dodge(shine, plate), plate_window * mask);
	}
	// The sparkle pseudo-element is above the plate because it has z-index: 2.
	vec4 sparkle = radiant_sparkle(uv, origin, card_size);
	shine = mix(shine, hard_light(sparkle.rgb, shine), sparkle.a * mask);
	shine = radiant_filter(shine, 0.5, 2.0, 1.75);
	return radiant_color_dodge(face, shine);
}

vec3 radiant_primary_glare(vec3 face, vec2 uv, vec2 cursor) {
	vec2 card_size = max(radiant_card_size, vec2(1.0));
	float radius = length(max(cursor, 1.0 - cursor) * card_size);
	float progress = clamp(length((uv - cursor) * card_size) / (radius * 1.10), 0.0, 1.0);
	vec4 glare = radiant_rgba_gradient(vec4(vec3(1.0), 0.33), vec4(vec3(0.25), 1.0), progress);
	return mix(face, hard_light(face, radiant_filter(glare.rgb, 1.0, 1.5, 1.0)), glare.a);
}
