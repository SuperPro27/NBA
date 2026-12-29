shader_type canvas_item;
render_mode unshaded;

uniform float phase : hint_range(0.0, 1.0) = 0.0;
uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform vec2 card_half_size = vec2(0.358, 0.5);
uniform vec2 quad_size = vec2(1.045, 1.46);

float rounded_box(vec2 p, vec2 half_size, float radius) {
	vec2 edge = abs(p) - half_size + radius;
	return length(max(edge, vec2(0.0))) + min(max(edge.x, edge.y), 0.0) - radius;
}

float sparkle(vec2 p, float size) {
	vec2 arms = abs(p) / size;
	float vertical = exp(-arms.x * 10.0 - arms.y * 2.2);
	float horizontal = exp(-arms.y * 10.0 - arms.x * 2.2);
	return max(vertical, horizontal);
}

void fragment() {
	vec2 p = (UV - 0.5) * quad_size;
	float spread = smoothstep(0.08, 0.72, phase);
	float ring_scale = 1.0 + spread * 0.36;
	float card_edge = rounded_box(p, card_half_size, 0.027);
	float moving_edge = abs(rounded_box(p, card_half_size * ring_scale, 0.027 * ring_scale));

	float impact = smoothstep(0.0, 0.07, phase) * (1.0 - smoothstep(0.10, 0.38, phase));
	float outline_life = smoothstep(0.0, 0.14, phase) * (1.0 - smoothstep(0.36, 0.82, phase));
	float glow_life = smoothstep(0.0, 0.12, phase) * (1.0 - smoothstep(0.28, 1.0, phase));
	float edge_light = exp(-abs(card_edge) * 31.0) * (impact * 0.58 + glow_life * 0.21);
	float face_light = (1.0 - smoothstep(-0.025, 0.002, card_edge)) * impact * 0.17;
	float outline = (1.0 - smoothstep(0.005, 0.016, moving_edge)) * outline_life;
	float halo = exp(-moving_edge * mix(31.0, 22.0, spread)) * glow_life * 0.46;

	float wave = 1.0 - smoothstep(0.0, 0.36, abs(UV.x + UV.y * 0.50 - mix(-0.20, 1.67, phase)));
	vec2 sparkle_point = vec2(-card_half_size.x * 0.92, -card_half_size.y * 0.96);
	float glints = sparkle(p - sparkle_point, 0.055) * impact * 0.60;
	glints += sparkle(p + sparkle_point * 0.94, 0.048) * outline_life * wave * 0.26;
	vec3 foil = 0.69 + 0.31 * cos((UV.x + UV.y * 0.48) * 6.28318 + vec3(0.4, 2.55, 4.65));
	float white = clamp(impact * 0.52 + (outline + glints) * (0.52 + wave * 0.32), 0.0, 1.0);
	vec3 tint = mix(foil, vec3(1.0, 0.99, 0.97), white);
	float alpha = (outline * (0.78 + wave * 0.22) + halo + edge_light + face_light + glints) * strength;
	COLOR = vec4(tint, min(1.0, alpha));
}
