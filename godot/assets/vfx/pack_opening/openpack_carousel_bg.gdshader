shader_type canvas_item;
render_mode unshaded;

uniform float view_aspect = 0.46;
uniform float mobile_amount = 0.0;
uniform bool dark_theme = false;

float star_field(vec2 uv) {
	vec2 tile = uv * vec2(13.0, 28.0);
	vec2 cell = floor(tile);
	float seed = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	vec2 center = 0.2 + 0.6 * vec2(fract(seed * 437.31), fract(seed * 53.85));
	float distance_to_star = length(fract(tile) - center);
	float core = 1.0 - smoothstep(0.009, 0.057, distance_to_star);
	float halo = 1.0 - smoothstep(0.0, 0.39, distance_to_star);
	float pulse = smoothstep(0.04, 0.94, sin(TIME * 1.68 + seed * 100.0));
	return step(0.94, seed) * (core + 0.32 * halo * halo) * pulse;
}

void fragment() {
	vec2 uv = UV;
	vec3 ice_blue = dark_theme ? vec3(0.16, 0.22, 0.30) : vec3(0.72, 0.81, 0.92);
	vec3 fog_white = dark_theme ? vec3(0.21, 0.29, 0.36) : vec3(0.91, 0.95, 1.0);
	vec3 color = mix(ice_blue, fog_white, smoothstep(0.0, 0.94, uv.y));
	vec2 stage = (uv - vec2(0.49, 0.66)) * vec2(view_aspect * 1.55, 1.0);
	float mist = 1.0 - smoothstep(0.04, 0.58, length(stage));
	vec3 stage_tint = dark_theme ? vec3(0.28, 0.40, 0.47) : vec3(1.0, 1.0, 1.0);
	color = mix(color, stage_tint, mist * 0.85);
	float edge = smoothstep(0.18, 0.57, abs(uv.x - 0.5));
	vec3 edge_tint = dark_theme ? ice_blue : vec3(0.64, 0.82, 0.94);
	color = mix(color, edge_tint, edge * (0.10 + uv.y * 0.15));
	float sparkle = star_field(vec2(uv.x, uv.y + TIME * 0.004));
	color += vec3(0.46, 0.66, 0.84) * sparkle * (0.90 - 0.15 * mobile_amount);
	COLOR = vec4(color, COLOR.a);
}
