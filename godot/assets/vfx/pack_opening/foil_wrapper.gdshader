shader_type canvas_item;
render_mode unshaded;

uniform bool rear_pass = false;
uniform bool light_pass = false;
uniform float tear_progress : hint_range(0.0, 1.0) = 0.0;
uniform float tear_direction = 1.0;
uniform float seal_open : hint_range(0.0, 1.0) = 0.0;
uniform float cap_flight : hint_range(0.0, 1.0) = 0.0;
uniform vec2 touch_uv = vec2(0.5, 0.15);
uniform float grip : hint_range(0.0, 1.0) = 0.0;
uniform float seam_trace[21];

float hash(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

mat2 rotate_angle(float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return mat2(vec2(c, s), vec2(-s, c));
}

float pouch_outline(vec2 p) {
	vec2 q = abs(p - 0.5) - vec2(0.475, 0.485);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.014;
}

float distance_from_start(float x) {
	return mix(1.0 - x, x, step(0.0, tear_direction));
}

float cut_y(float x) {
	float index = clamp(distance_from_start(x), 0.0, 1.0) * 20.0;
	int lower = int(index);
	float path = mix(seam_trace[lower], seam_trace[min(lower + 1, 20)], fract(index));
	float angular = abs(fract(x * 49.0 + 0.25) - 0.5) - 0.25;
	return 0.150 + path + angular * 0.015 + 0.004 * sin(x * 25.0) + 0.003 * sin(x * 61.0);
}

float travel_past(float x) {
	return tear_progress - distance_from_start(x);
}

float peel_at(float x) {
	return smoothstep(0.0, 0.072, travel_past(x)) * smoothstep(0.0, 0.07, tear_progress);
}

float lip_y(vec2 p) {
	float open_lip = 0.010 + 0.023 * sin(p.x * 3.14159);
	return cut_y(p.x) + peel_at(p.x) * mix(0.003, open_lip, seal_open);
}

vec4 mouth_light(vec2 p) {
	float distance_up = 0.153 - p.y;
	float x = p.x - 0.5;
	float radius = 0.29 + max(distance_up, 0.0) * 0.82;
	float fan = 1.0 - smoothstep(radius * 0.38, radius, abs(x));
	float height = smoothstep(-0.008, 0.036, distance_up) * (1.0 - smoothstep(0.10, 0.38, distance_up));
	float center = exp(-abs(x + 0.02) * 13.0);
	float left = exp(-abs(x + 0.18 + distance_up * 0.39) * 19.0);
	float right = exp(-abs(x - 0.16 - distance_up * 0.52) * 23.0);
	float shafts = center * 0.24 + left * 0.14 + right * 0.10;
	vec3 light = mix(vec3(0.98, 0.88, 0.68), vec3(0.80, 0.55, 0.31), smoothstep(0.02, 0.37, distance_up));
	return vec4(light, fan * height * (0.40 + shafts));
}

vec3 foil_lining(vec2 p) {
	float wrinkles = sin(p.x * 46.0 + p.y * 45.0) * 0.046;
	float reflection = exp(-abs(p.x - 0.42 - p.y * 0.96 + wrinkles) * 8.5);
	float grain = hash(floor(p * vec2(340.0, 520.0))) - 0.5;
	return mix(vec3(0.30, 0.35, 0.39), vec3(0.84, 0.88, 0.89), 0.70 * reflection)
		+ grain * 0.048;
}

vec3 planet_print(vec2 p, vec3 ink) {
	vec2 q = rotate_angle(0.31) * ((p - vec2(0.50, 0.572)) * vec2(1.0, 1.52));
	float radius = length(q);
	float sphere = 1.0 - smoothstep(0.181, 0.184, radius);
	float roundness = sqrt(max(0.0, 1.0 - pow(radius / 0.184, 2.0)));
	float diffuse = clamp(0.32 + roundness * 0.43 - q.x * 1.8 - q.y * 1.8, 0.12, 1.0);
	float banding = sin(q.y * 131.0 + roundness * 2.5) * 0.036 + sin(q.y * 32.0) * 0.05;
	vec3 sphere_color = mix(vec3(0.28, 0.19, 0.15), vec3(0.91, 0.76, 0.54), diffuse + banding);
	float ellipse = length(q * vec2(1.0, 3.13));
	float rings = smoothstep(0.205, 0.213, ellipse) * (1.0 - smoothstep(0.398, 0.406, ellipse));
	rings *= 0.77 + 0.23 * sin(ellipse * 390.0);
	rings *= 1.0 - 0.81 * smoothstep(0.323, 0.330, ellipse) * (1.0 - smoothstep(0.337, 0.343, ellipse));
	vec3 rings_color = mix(vec3(0.40, 0.38, 0.35), vec3(0.80, 0.70, 0.54), 0.53 + 0.27 * sin(ellipse * 27.0));
	float orbit = 1.0 - smoothstep(0.001, 0.004, abs(ellipse - 0.444));
	ink = mix(ink, vec3(0.53, 0.59, 0.61), orbit * (1.0 - sphere) * 0.29);
	ink = mix(ink, rings_color, rings);
	ink = mix(ink, sphere_color, sphere);
	return mix(ink, rings_color, rings * smoothstep(-0.005, 0.014, q.y));
}

vec3 exterior(vec2 p) {
	float sealed_end = max(1.0 - smoothstep(0.085, 0.103, p.y), smoothstep(0.900, 0.925, p.y));
	float ribs = pow(0.5 + 0.5 * sin(p.x * 300.0 + 0.4 * sin(p.y * 87.0)), 3.0);
	float side_edge = 1.0 - smoothstep(0.014, 0.063, min(p.x, 1.0 - p.x));
	vec3 ink = mix(vec3(0.064, 0.105, 0.130), vec3(0.106, 0.184, 0.212),
		1.0 - smoothstep(0.20, 0.85, length((p - vec2(0.47, 0.46)) * vec2(1.0, 1.14))));
	vec2 star_cell = p * vec2(23.0, 37.0);
	float star_seed = hash(floor(star_cell));
	float star = 1.0 - smoothstep(0.025, 0.095, length(fract(star_cell) - vec2(0.47, 0.50)));
	ink += star * smoothstep(0.938, 0.99, star_seed) * 0.43;
	ink = planet_print(p, ink);
	float border_x = abs(min(p.x, 1.0 - p.x) - 0.058);
	float trace = (1.0 - smoothstep(0.001, 0.0030, border_x))
		* smoothstep(0.14, 0.18, p.y) * (1.0 - smoothstep(0.848, 0.88, p.y));
	ink = mix(ink, vec3(0.49, 0.58, 0.58), trace * 0.56);

	vec2 finger = (p - touch_uv) * vec2(1.0, 1.55);
	float touch = grip * exp(-dot(finger, finger) * 49.0);
	float pleat = sin(p.x * 37.0 + p.y * 18.0 + sin(p.y * 39.0) * 0.64) * 0.042;
	float shine_x = 0.35 + p.y * 0.34 + sin(TIME * 0.7) * 0.062 + touch * 0.23;
	float shine = exp(-abs(p.x - shine_x + pleat) * 14.0);
	float second_glint = exp(-abs(p.x - 0.14 - sin(p.y * 17.0) * 0.014) * 36.0)
		* (1.0 - smoothstep(0.18, 0.58, p.y));
	float dent = touch * (sin(finger.x * 67.0 + finger.y * 29.0) * 0.045 + 0.028);
	vec3 silver = foil_lining(p) + ribs * 0.105 - side_edge * 0.10;
	ink = mix(ink, silver, sealed_end * 0.91);
	ink += vec3(0.46, 0.60, 0.65) * (shine * 0.18 + second_glint * 0.12 + dent);
	ink = mix(ink, vec3(0.045, 0.072, 0.090), side_edge * (0.43 + 0.12 * sealed_end));
	float rim = 1.0 - smoothstep(0.001, 0.005, abs(pouch_outline(p) + 0.003));
	ink = mix(ink, vec3(0.58, 0.68, 0.70), rim * (0.38 + 0.23 * shine));
	return ink;
}

void fragment() {
	// The shaded quad has padding for the flying seal and the pouch shadow.
	vec2 p = UV * vec2(1.70, 1.55) - vec2(0.35, 0.44);
	float alpha_scale = COLOR.a;
	float aa = max(fwidth(p.y), 0.0024);
	float peel = peel_at(p.x);
	float front_lip = lip_y(p);
	vec4 result = vec4(0.0);

	if (light_pass) {
		result = mouth_light(p);
	} else if (rear_pass) {
		vec2 shadow_position = (p - vec2(0.515, 0.64)) * vec2(1.0, 0.83);
		float shadow = exp(-dot(shadow_position, shadow_position) * 6.8) * 0.45;
		vec2 contact = (p - vec2(0.52, 1.015)) * vec2(2.3, 9.0);
		shadow += exp(-dot(contact, contact) * 3.6) * 0.19;
		shadow *= 1.0 - smoothstep(1.012, 1.108, p.y);
		float depth = mix(0.015, 0.042 + 0.030 * sin(p.x * 3.14159), seal_open);
		float mouth_top = front_lip - peel * depth;
		float mouth = smoothstep(mouth_top - aa, mouth_top + aa, p.y) *
			(1.0 - smoothstep(front_lip + 0.004, front_lip + 0.022, p.y)) *
			smoothstep(0.016, 0.045, p.x) * (1.0 - smoothstep(0.955, 0.984, p.x)) * peel;
		vec3 inside = foil_lining(p) * mix(0.95, 0.11, smoothstep(mouth_top, front_lip + 0.005, p.y))
			* mix(0.40, 1.0, seal_open);
		result = vec4(mix(vec3(0.020, 0.027, 0.040), inside, mouth),
			shadow * (1.0 - mouth) + mouth);
	} else {
		float whole = 1.0 - smoothstep(-aa, aa, pouch_outline(p));
		float body = whole * smoothstep(front_lip - aa, front_lip + aa, p.y);
		vec3 front = exterior(p);
		float lip_width = mix(0.008, 0.031, seal_open);
		float folded_lip = peel * (1.0 - smoothstep(lip_width * 0.30, lip_width, p.y - front_lip));
		folded_lip *= mix(0.44, 1.0, seal_open);
		front = mix(front, foil_lining(p) * 1.06, folded_lip);

		vec2 detachment = vec2(-tear_direction * 0.176, -0.262) * cap_flight;
		vec2 hinge = vec2(0.50, 0.089);
		vec2 pouch_aspect = vec2(1.0, 1.53);
		vec2 from_hinge = (p - hinge - detachment) * pouch_aspect;
		vec2 seal_uv = rotate_angle(tear_direction * 0.61 * cap_flight) * from_hinge / pouch_aspect + hinge;
		float flip = smoothstep(0.05, 0.82, cap_flight);
		seal_uv.y = hinge.y + (seal_uv.y - hinge.y) / (1.0 - 0.44 * sin(flip * 3.14159));
		float seal_peel = peel_at(seal_uv.x);
		float distance_from_tip = clamp(travel_past(seal_uv.x), 0.0, 1.0);
		float slit_lift = 0.008 + 0.012 * distance_from_tip;
		float open_lift = 0.015 + 0.102 * distance_from_tip;
		float lift = seal_peel * mix(slit_lift, open_lift, seal_open) * (1.0 - cap_flight * 0.45);
		seal_uv.y += lift;
		float cut = cut_y(seal_uv.x);
		float seal = (1.0 - smoothstep(-aa, aa, pouch_outline(seal_uv))) *
			(1.0 - smoothstep(cut - aa, cut + aa, seal_uv.y));
		seal *= 1.0 - smoothstep(0.72, 1.0, cap_flight);
		float silver_fold = seal_peel * smoothstep(cut - 0.044, cut - 0.004, seal_uv.y)
			* mix(0.13, 1.0, seal_open);
		vec3 cap = mix(exterior(seal_uv), foil_lining(seal_uv) * 1.16, max(silver_fold, flip));

		float still_joined = (1.0 - peel) * (1.0 - step(0.0001, cap_flight));
		float at_tip = smoothstep(-0.002, 0.010, travel_past(p.x))
			* (1.0 - smoothstep(0.020, 0.068, travel_past(p.x)));
		float trace = at_tip * (1.0 - smoothstep(0.001, aa * 1.7, abs(p.y - cut_y(p.x))));
		front = mix(front, vec3(0.52, 0.62, 0.66), trace * 0.65 * step(0.01, tear_progress));
		float alpha = seal + body * (1.0 - seal);
		vec3 combined = (cap * seal + front * body * (1.0 - seal)) / max(alpha, 0.001);
		result = vec4(mix(combined, front, still_joined), mix(alpha, whole, still_joined));
	}
	COLOR = vec4(result.rgb, result.a * alpha_scale);
}
