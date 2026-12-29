shader_type canvas_item;
render_mode unshaded;

uniform vec2 viewport_size = vec2(1125.0, 2436.0);
uniform bool light_theme = false;
uniform bool registration_header = false;
uniform bool results = false;
uniform bool transferring = false;

void fragment() {
	vec2 size_ratio = viewport_size / max(viewport_size.x, viewport_size.y);
	vec2 top_delta = (UV - vec2(0.5, -0.06)) * size_ratio / vec2(0.99, 0.63);
	vec2 bottom_delta = (UV - vec2(0.5, 1.16)) * size_ratio / vec2(0.88, 0.70);
	float upper = 1.0 - smoothstep(0.0, 0.63, length(top_delta));
	float lower = 1.0 - smoothstep(0.0, 0.60, length(bottom_delta));
	vec3 color = mix(vec3(0.086, 0.094, 0.122), vec3(0.47, 0.43, 0.70), lower * 0.14);
	color = mix(color, vec3(0.67, 0.61, 1.0), upper * 0.20);
	float vignette = smoothstep(0.19, 0.86, length((UV - 0.5) * vec2(1.0, 0.74)));
	if (light_theme) {
		float air = 1.0 - smoothstep(0.08, 0.65, length((UV - vec2(0.5, 0.39)) * vec2(0.60, 1.0)));
		color = mix(vec3(0.83, 0.88, 0.99), vec3(0.50, 0.67, 0.83), smoothstep(0.36, 1.04, UV.y));
		color += air * vec3(0.055, 0.045, 0.024);
		if (transferring) {
			color = mix(vec3(0.87, 0.88, 0.925), vec3(0.76, 0.815, 0.91), smoothstep(0.18, 1.0, UV.y));
		}
		if (registration_header || results) {
			color = mix(vec3(0.90, 0.94, 0.97), vec3(0.78, 0.86, 0.94), lower * 0.63);
		}
	}
	color *= 1.0 - vignette * (light_theme ? 0.035 : 0.19);
	if (registration_header) {
		float diagonal = UV.y - mix(0.112, 0.033, UV.x);
		float feather = max(fwidth(diagonal), 0.0005);
		float coverage = 1.0 - smoothstep(-feather, feather, diagonal);
		vec3 accent = mix(vec3(0.63, 0.60, 0.91), vec3(0.81, 0.69, 0.92), UV.x);
		float sheen = 1.0 - smoothstep(0.0, 0.42, length((UV - vec2(0.34, 0.006)) * vec2(1.0, 3.2)));
		accent = mix(accent, vec3(0.70, 0.81, 0.97), sheen * 0.48);
		color = mix(color, accent, coverage * (light_theme ? 0.93 : 0.32));
	}
	COLOR = vec4(color, COLOR.a);
}
