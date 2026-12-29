// Pin ink at both ends of the ray. This is a coordinate correction, so the
// lettering and art never cross-fade into two copies near an attack or logo.
float ink_clearance(vec2 p, vec4 window_rect, vec4 fixed_rect, bool with_ink, sampler2D ink_map) {
	vec2 rim = min(p - window_rect.xy, window_rect.zw - p);
	float clearance = smoothstep(0.001, 0.023, min(rim.x, rim.y));
	if (with_ink) {
		clearance *= 1.0 - textureLod(ink_map, p, 0.0).g;
	}
	if (fixed_rect.z > fixed_rect.x) {
		vec2 mark = max(fixed_rect.xy - p, p - fixed_rect.zw);
		clearance *= smoothstep(0.001, 0.023, max(mark.x, mark.y));
	}
	return clearance;
}

vec2 pinned_print_uv(vec2 paper, vec2 source, vec4 window_rect, vec4 fixed_rect, bool with_ink, sampler2D ink_map) {
	float travel = min(ink_clearance(paper, window_rect, fixed_rect, with_ink, ink_map),
		ink_clearance(source, window_rect, fixed_rect, with_ink, ink_map));
	vec2 safe = mix(paper, source, travel);
	if (with_ink && textureLod(ink_map, safe, 0.0).r > 0.001) {
		return paper;
	}
	return safe;
}
