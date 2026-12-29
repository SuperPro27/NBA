shader_type canvas_item;
render_mode unshaded;

uniform vec4 well_color : source_color = vec4(0.87, 0.91, 0.95, 1.0);
uniform vec4 shadow_color : source_color = vec4(0.72, 0.79, 0.88, 1.0);
uniform vec4 rim_color : source_color = vec4(0.97, 0.99, 1.0, 1.0);

float rounded_distance(vec2 point, vec2 extent, float radius) {
	vec2 edge = abs(point) - extent + radius;
	return length(max(edge, 0.0)) + min(max(edge.x, edge.y), 0.0) - radius;
}

void fragment() {
	// Measure both axes in card widths so the rounded corners and bevel stay even.
	vec2 proportions = vec2(1.0, 88.0 / 63.0);
	vec2 point = (UV - vec2(0.5)) * proportions;
	vec2 extent = proportions * 0.5 - vec2(0.009);
	float radius = 0.062;
	float distance_to_edge = rounded_distance(point, extent, radius);
	float aa = max(fwidth(distance_to_edge), 0.001);
	float coverage = 1.0 - smoothstep(-aa, aa, distance_to_edge);

	// Offset the inner shadow toward the top-left and the reflected rim toward the bottom-right.
	float shade = smoothstep(-0.065, 0.012, rounded_distance(point - vec2(0.026, 0.033), extent, radius));
	float light = smoothstep(-0.043, 0.016, rounded_distance(point + vec2(0.021, 0.027), extent, radius));
	vec3 surface = mix(well_color.rgb, shadow_color.rgb, max(shade - light * 0.76, 0.0));
	surface = mix(surface, rim_color.rgb, max(light - shade * 0.76, 0.0));
	COLOR = vec4(surface, coverage * COLOR.a);
}
