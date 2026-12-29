uniform bool has_parallax_layers = false;
uniform bool parallax_subject_in_front = false;
uniform bool parallax_cosmos_enabled = false;
uniform sampler2D parallax_background : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D parallax_subject : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D parallax_foreground : source_color, filter_linear_mipmap, repeat_disable;

// Layer rectangles are x, y, width, height in normalized artwork-window coordinates.
uniform vec4 parallax_background_rect = vec4(-0.06, -0.06, 1.12, 1.12);
uniform vec4 parallax_subject_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 parallax_foreground_rect = vec4(0.0, 0.0, 1.0, 1.0);
// At full tilt, each layer moves by its depth as a fraction of the artwork window.
uniform vec3 parallax_depth = vec3(-0.035, 0.025, 0.10);

vec2 parallax_layer_uv(vec2 window_uv, vec4 layout, float depth) {
	return (window_uv - layout.xy - tilt * depth) / max(layout.zw, vec2(0.00001));
}

vec4 parallax_overlay_sample(sampler2D layer, vec2 layer_uv) {
	float layer_coverage = rect_coverage(layer_uv, vec4(0.0, 0.0, 1.0, 1.0));
	if (layer_coverage <= 0.0) {
		return vec4(0.0);
	}
	vec4 sample_color = texture(layer, layer_uv);
	sample_color.a *= layer_coverage;
	return sample_color;
}

vec4 parallax_card_face(vec4 face, vec2 card_uv, vec2 cursor_card_uv, vec3 lighting_weights) {
	float window_coverage = rect_coverage(card_uv, artwork_bounds);
	if (window_coverage <= 0.0) {
		return face;
	}
	vec2 window_size = max(artwork_bounds.zw - artwork_bounds.xy, vec2(0.00001));
	vec2 window_uv = (card_uv - artwork_bounds.xy) / window_size;
	vec2 background_uv = parallax_layer_uv(window_uv, parallax_background_rect, parallax_depth.x);
	vec2 subject_uv = parallax_layer_uv(window_uv, parallax_subject_rect, parallax_depth.y);
	vec2 foreground_uv = parallax_layer_uv(window_uv, parallax_foreground_rect, parallax_depth.z);

	// Edge clamping keeps a backing color even if a tightly cropped background runs out of overscan.
	vec4 artwork = texture(parallax_background, background_uv);
	float radial = 0.0;
	if (any(greaterThan(lighting_weights, vec3(0.0)))) {
		radial = classic_radial(card_uv, cursor_card_uv);
	}
	if (lighting_weights.x > 0.0) {
		// Project the sampled background texel to its resting card position. The film sample
		// then tracks the same parallax movement while the light stays under the pointer.
		vec2 film_uv = artwork_bounds.xy + window_size
			* (parallax_background_rect.xy + background_uv * parallax_background_rect.zw);
		vec3 film = classic_cosmos_film(film_uv, cursor_card_uv, radial, 1.0, false);
		artwork.rgb = mix(artwork.rgb, radiant_color_dodge(artwork.rgb, film), lighting_weights.x * 0.75);
	}
	vec4 subject = parallax_overlay_sample(parallax_subject, subject_uv);
	vec4 foreground = parallax_overlay_sample(parallax_foreground, foreground_uv);
	if (parallax_subject_in_front) {
		artwork = radiant_over(artwork, foreground, foreground.rgb);
		artwork = radiant_over(artwork, subject, subject.rgb);
	} else {
		artwork = radiant_over(artwork, subject, subject.rgb);
		artwork = radiant_over(artwork, foreground, foreground.rgb);
	}
	if (lighting_weights.y > 0.0 || lighting_weights.z > 0.0) {
		// Reflections follow the cursor over the composed scene, independently of the star film.
		// Tone down the printed-card lighting so a moving subject keeps its visible detail.
		artwork.rgb = classic_glare(artwork.rgb, cursor_card_uv, radial, 1.0,
			lighting_weights * vec3(0.0, 0.60, 0.45), 3);
	}
	artwork.a *= window_coverage;
	return radiant_over(face, artwork, artwork.rgb);
}
