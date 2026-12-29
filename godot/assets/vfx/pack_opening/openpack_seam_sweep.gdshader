shader_type canvas_item;
render_mode unshaded;

uniform vec2 draw_size;
uniform vec2 line_start;
uniform vec2 line_end;
uniform float head_progress = 0.0;
uniform float head_strength = 0.0;
uniform float line_charge = 0.0;

float bell(float distance, float radius) {
	float value = distance / radius;
	return exp(-value * value);
}

void fragment() {
	vec2 point = UV * draw_size - line_start;
	float line_length = line_end.x - line_start.x;
	float on_seam = smoothstep(-2.0, 0.0, point.x) * (1.0 - smoothstep(line_length, line_length + 2.0, point.x));
	float stripe = bell(point.y, 2.0);
	float line_alpha = on_seam * clamp(stripe + bell(point.y, 5.5) * 0.20, 0.0, 1.0);
	vec3 cyan = vec3(0.32, 0.87, 1.0);
	vec3 charged = vec3(0.69, 1.0, 0.96);
	vec3 line_color = mix(cyan, charged, line_charge);

	float head_distance = point.x - head_progress * line_length;
	float halo = bell(head_distance, 27.0) * bell(point.y, 19.0);
	float core = bell(head_distance, 9.5) * bell(point.y, 8.1);
	float white_alpha = clamp((core * 1.40 + halo * 0.32) * head_strength, 0.0, 1.0);

	float visible_line = line_alpha * (1.0 - white_alpha);
	float opacity = white_alpha + visible_line;
	float radius = length(vec2(head_distance, point.y));
	float ring = bell(radius - 10.5, 1.25) * head_strength * 0.80;
	opacity = max(opacity, ring);
	vec3 light = mix(line_color, vec3(1.0), white_alpha);
	light = mix(light, vec3(0.34, 0.78, 0.89), ring);
	COLOR = vec4(light, opacity * COLOR.a);
}
