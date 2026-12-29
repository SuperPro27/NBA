float classic_radial(vec2 uv, vec2 cursor) {
	vec2 size = max(radiant_card_size, vec2(1.0));
	return length((uv - cursor) * size) / length(max(cursor, 1.0 - cursor) * size);
}

vec4 classic_three_stop(vec4 a, vec4 b, vec4 c, vec3 stops, float t) {
	if (t <= stops.y) {
		return radiant_rgba_gradient(a, b, clamp((t - stops.x) / (stops.y - stops.x), 0.0, 1.0));
	}
	return radiant_rgba_gradient(b, c, clamp((t - stops.y) / (stops.z - stops.y), 0.0, 1.0));
}

vec3 classic_overlay(vec3 base, vec3 layer) {
	return hard_light(layer, base);
}

const vec3 CLASSIC_COSMOS_HUES[6] = { vec3(0.86, 0.80, 0.34), vec3(0.472, 0.78, 0.22),
	vec3(0.2254, 0.7546, 0.71932), vec3(0.2845, 0.3907, 0.8155), vec3(0.667, 0.28, 0.82), vec3(0.7991, 0.2209, 0.54855) };

vec3 classic_cosmos_hues(vec2 uv, vec2 size, vec2 cursor, float travel) {
	vec2 scale = vec2(4.0, 9.0);
	vec2 axis = radiant_gradient_line(radiant_image_uv(uv, scale, 0.5 + (cursor - 0.5) * travel), scale * size, 82.0);
	float phase = fract((axis.x / axis.y - 0.04) / 0.44) * 11.0;
	int i = int(phase);
	return mix(CLASSIC_COSMOS_HUES[min(i, 11 - i)], CLASSIC_COSMOS_HUES[min(i + 1, 10 - i)], fract(phase));
}

vec2 classic_cosmos_uv(vec2 uv, vec2 size, vec2 texture_size) {
	vec2 scale = texture_size * max(size.x / texture_size.x, size.y / texture_size.y) / size;
	return radiant_image_uv(uv, scale, vec2(0.0));
}

vec3 cosmos_linear_to_srgb(vec3 color) {
	return mix(1.055 * pow(max(color, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055,
		color * 12.92, lessThanEqual(color, vec3(0.0031308)));
}

vec3 classic_cosmos_film(vec2 uv, vec2 cursor, float radial, float mask, bool linear_textures) {
	vec2 size = max(radiant_card_size, vec2(1.0));
	vec3 hues = classic_cosmos_hues(uv, size, cursor, 0.8);
	vec4 backdrop = classic_three_stop(vec4(0.78, 1.0, 1.0, 0.5), vec4(0.51, 0.63, 0.63, 0.3),
		vec4(0.0, 0.0, 0.0, 1.0), vec3(0.05, 0.40, 1.30), radial);
	hues = mix(hues, hues * backdrop.rgb, backdrop.a);
	vec4 bottom = texture(cosmos_bottom, classic_cosmos_uv(uv, size, vec2(textureSize(cosmos_bottom, 0))));
	vec4 middle = texture(cosmos_middle, classic_cosmos_uv(uv, size, vec2(textureSize(cosmos_middle, 0))));
	vec4 top = texture(cosmos_top, classic_cosmos_uv(uv, size, vec2(textureSize(cosmos_top, 0))));
	if (linear_textures) {
		bottom.rgb = cosmos_linear_to_srgb(bottom.rgb);
		middle.rgb = cosmos_linear_to_srgb(middle.rgb);
		top.rgb = cosmos_linear_to_srgb(top.rgb);
	}
	vec3 shine = mix(hues, color_burn(hues, bottom.rgb), bottom.a);
	vec3 middle_hue = classic_cosmos_hues(uv, size, cursor, 0.7);
	vec3 top_hue = classic_cosmos_hues(uv, size, cursor, 0.6);
	middle_hue = mix(middle_hue, max(middle_hue, middle.rgb), middle.a);
	top_hue = mix(top_hue, top_hue * top.rgb, top.a);
	middle_hue = radiant_filter(middle_hue, 1.25, 1.75, 0.8);
	top_hue = radiant_filter(top_hue, 1.25, 1.75, 0.8);
	shine = mix(shine, classic_overlay(shine, middle_hue), mask);
	shine = mix(shine, shine * top_hue, mask);
	return radiant_filter(shine, 1.0, 1.0, 0.8);
}
