uniform vec2 radiant_card_size = vec2(430.0, 600.0);

vec3 hard_light(vec3 base, vec3 light) {
	vec3 low = 2.0 * base * light;
	vec3 high = 1.0 - 2.0 * (1.0 - base) * (1.0 - light);
	return mix(low, high, step(vec3(0.5), light));
}

vec3 color_burn(vec3 base, vec3 light) {
	return 1.0 - min((1.0 - base) / max(light, vec3(0.002)), vec3(1.0));
}

vec2 radiant_image_uv(vec2 card_uv, vec2 image_scale, vec2 position) {
	// Background-position percentages multiply the free space in the positioning box.
	return (card_uv - (1.0 - image_scale) * position) / image_scale;
}

vec2 radiant_gradient_line(vec2 image_uv, vec2 image_size, float angle_degrees) {
	float angle = radians(angle_degrees);
	vec2 direction = vec2(sin(angle), -cos(angle));
	float span = dot(abs(direction), image_size);
	return vec2(dot((image_uv - 0.5) * image_size, direction) + span * 0.5, span);
}

vec4 radiant_rgba_gradient(vec4 first, vec4 second, float progress) {
	float alpha = mix(first.a, second.a, progress);
	vec3 premultiplied = mix(first.rgb * first.a, second.rgb * second.a, progress);
	return vec4(premultiplied / max(alpha, 0.000001), alpha);
}

vec3 radiant_color_dodge(vec3 backdrop, vec3 source) {
	vec3 result = min(backdrop / max(1.0 - source, vec3(0.000001)), vec3(1.0));
	return mix(result, vec3(1.0), step(vec3(1.0), source) * sign(backdrop));
}

vec3 radiant_filter(vec3 color, float brightness, float contrast, float saturation) {
	color = clamp(color * brightness, vec3(0.0), vec3(1.0));
	color = clamp((color - 0.5) * contrast + 0.5, vec3(0.0), vec3(1.0));
	float gray = dot(color, vec3(0.213, 0.715, 0.072));
	return clamp(mix(vec3(gray), color, saturation), vec3(0.0), vec3(1.0));
}
