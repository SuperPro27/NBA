// An optical reflection on the rounded card surface, measured in card heights.
vec3 card_sweep_foil(vec3 face, vec2 card_uv, vec2 cursor, float rounded_border,
		float hotspot, float mask, vec3 weights, int style) {
	float interior = edge_coverage(-rounded_border);
	if (interior <= 0.0 || mask <= 0.0) {
		return face;
	}

	vec2 position = (card_uv - 0.5) * face_size;
	vec2 pointer = (cursor - 0.5) * face_size;
	vec2 normal = vec2(0.8, 0.6);
	float travel = dot(pointer, normal) * foil_profile.z + dot(tilt, vec2(0.027, -0.019));
	float offset = dot(position, normal) - travel;
	float band_distance = abs(offset);
	float surround = 1.0 - smoothstep(0.014, 0.153, band_distance);
	float core = 1.0 - smoothstep(0.007, 0.050, band_distance);
	float rim = 1.0 - smoothstep(0.004, 0.013, -rounded_border);
	float rim_glow = rim * (0.21 + 0.70 * surround);

	vec3 stripe_color = vec3(0.87, 0.95, 1.0);
	vec3 rim_color = stripe_color;
	float ribbon = 0.38 * core + 0.28 * surround;
	if (style == 19) {
		stripe_color = mix(vec3(1.0, 0.62, 0.17), vec3(1.0, 0.91, 0.64), core);
		rim_color = mix(vec3(1.0, 0.65, 0.22), vec3(1.0, 0.93, 0.65), surround);
		float echo = 1.0 - smoothstep(0.006, 0.018, abs(offset + 0.078));
		float grains = sparkles(card_uv, 72.0 * max(0.25, foil_profile.w), 0.53, 0.28);
		ribbon = 0.50 * core + 0.22 * surround + 0.15 * echo + 0.12 * grains * surround;
	} else if (style == 20) {
		// The surface band changes hue across its width, while the rim follows the card perimeter.
		stripe_color = spectrum(offset * 4.7 + cursor.x * 0.31 + cursor.y * 0.15);
		rim_color = spectrum(card_uv.x * 0.57 + card_uv.y * 0.82 - travel * 0.8);
		ribbon = 0.21 * core + 0.64 * surround;
	}

	vec3 sweep = stripe_color * ribbon * weights.x;
	vec3 highlight = mix(stripe_color, vec3(1.0), 0.65) * (0.24 * hotspot * weights.y);
	vec3 edging = rim_color * rim_glow * (0.67 * weights.z);
	vec3 reflection = (sweep + highlight + edging) * (clamp(foil_profile.y, 0.0, 1.0) * mask * interior);
	return screen_light(face, clamp(reflection, vec3(0.0), vec3(0.89)));
}
