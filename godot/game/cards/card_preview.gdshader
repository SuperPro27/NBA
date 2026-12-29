shader_type canvas_item;
render_mode unshaded;

uniform sampler2D card_face : source_color, filter_linear_mipmap, repeat_disable;
uniform bool has_card_face = false;
uniform sampler2D depth_view : filter_linear, repeat_disable;
uniform bool use_depth_view = false;
uniform float depth_view_aspect = 0.7159091;
uniform vec2 depth_view_tilt;
uniform int depth_foil = 0;
// Center and radii of the protected facial features in the neutral card's UV coordinates.
uniform vec4 depth_cosmos_face_mask;
uniform float depth_cosmos_subject_z;
uniform float depth_prop_z;
uniform bool depth_has_prop = false;
uniform bool depth_feather_artwork_window = false;
uniform vec4 depth_artwork_bounds;
uniform vec4 depth_artwork_keepout;
uniform sampler2D depth_print_mask : filter_linear, repeat_disable;
uniform bool depth_has_print_mask = false;
uniform sampler2D depth_registration : filter_linear, repeat_disable;
uniform bool depth_has_registration = false;
uniform vec2 face_size = vec2(0.7159091, 1.0);
uniform float card_fill = 0.86;
uniform vec2 tilt = vec2(0.0);
uniform float reference_fov : hint_range(0.0, 110.0) = 0.0;
uniform float reference_tilt_strength : hint_range(0.0, 0.75) = 0.45;
uniform vec2 pointer_uv = vec2(0.5);
uniform float hover_strength = 0.0;
uniform vec4 drop_shadow = vec4(0.006, 0.009, 0.017, 0.55);
uniform vec4 artwork_bounds = vec4(0.085, 0.103, 0.915, 0.472);
// Pattern index, strength, travel, and texture density.
uniform vec4 foil_profile = vec4(0.0, 0.0, 0.0, 1.0);
uniform bool preview_foil_on_parallax = false;
uniform bool use_cosmos_layers = false;
uniform sampler2D cosmos_bottom : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cosmos_middle : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cosmos_top : source_color, filter_linear_mipmap, repeat_enable;

uniform sampler2D reference_foil : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D reference_mask : hint_default_white, filter_linear, repeat_disable;
uniform sampler2D reference_noise : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_reference_foil = false;
uniform bool has_reference_mask = false;
uniform bool has_reference_grain = false;
uniform bool has_reference_glitter = false;
uniform bool has_reference_style = false;
// Shiny V uses 2, while other samples use 0.
uniform int reference_variant = 0;
// 0 = Basic, 1 = Stage, 2 = Trainer.
uniform int reference_art_layout = 0;
// Foil, primary glare, and secondary glare controls.
uniform vec3 lighting_layer_weights = vec3(1.0);

const float ASPECT = 630.0 / 880.0;
const int DEPTH_FOIL_BACKGROUND = 0;
const int DEPTH_FOIL_FULL_FACE = 2;
const vec4 BASIC_WINDOW = vec4(0.08, 0.0985, 0.92, 0.4715);
const vec4 TRAINER_WINDOW = vec4(0.085, 0.145, 0.915, 0.518);

varying flat vec3 reference_x_axis;
varying flat vec3 reference_y_axis;
varying flat vec3 reference_normal;
varying flat vec2 reference_projection;

vec2 reference_screen_corner(vec2 corner, mat3 card_rotation, float camera_distance) {
	// Work in normalized card units so the focal distance is independent of the preview slot.
	vec3 camera_point = card_rotation * vec3(corner / face_size, 0.0) + vec3(0.0, 0.0, camera_distance);
	return face_size * camera_distance * camera_point.xy / camera_point.z;
}

void vertex() {
	if (reference_fov > 0.0 && reference_tilt_strength > 0.0 && tilt != vec2(0.0)) {
		float focal_scale = tan(radians(clamp(reference_fov, 15.0, 110.0)) * 0.5);
		float camera_distance = 0.5 * (1.0 + 1.0 / focal_scale);
		vec2 angle = clamp(tilt, vec2(-1.0), vec2(1.0))
			* (reference_tilt_strength * face_size / length(face_size));
		float pitch = angle.y;
		float yaw = -angle.x;
		float sy = sin(yaw);
		float cy = cos(yaw);
		float sp = sin(pitch);
		float cp = cos(pitch);
		// Camera depth grows away from the viewer. Preserve the preview's near-right/near-bottom sign.
		reference_x_axis = vec3(cy, 0.0, sy);
		reference_y_axis = vec3(sy * sp, cp, -cy * sp);
		reference_normal = cross(reference_x_axis, reference_y_axis);
		mat3 rotation = mat3(reference_x_axis, reference_y_axis, reference_normal);

		// The projected plane has no vanishing point inside this padded rectangle, so its
		// four projected corners bound both the card and the visible part of its shadow.
		float tilt_margin = min(length(tilt), 1.0);
		vec2 extent = face_size * 0.5 + vec2(0.025 * tilt_margin);
		vec2 top_left = reference_screen_corner(-extent, rotation, camera_distance);
		vec2 top_right = reference_screen_corner(vec2(extent.x, -extent.y), rotation, camera_distance);
		vec2 bottom_left = reference_screen_corner(vec2(-extent.x, extent.y), rotation, camera_distance);
		vec2 bottom_right = reference_screen_corner(extent, rotation, camera_distance);
		vec2 projected_extent = max(max(abs(top_left), abs(top_right)), max(abs(bottom_left), abs(bottom_right)));
		vec2 available = vec2(ASPECT, 1.0) * (0.5 - 0.023 * tilt_margin) / card_fill;
		vec2 fit = available / max(projected_extent, vec2(0.00001));
		reference_projection = vec2(camera_distance, min(1.0, min(fit.x, fit.y)));
	}
}

vec2 project_to_card(vec2 screen) {
	if (reference_fov > 0.0) {
		if (reference_tilt_strength <= 0.0 || tilt == vec2(0.0)) {
			return screen;
		}
		float camera_distance = reference_projection.x;
		vec3 camera_ray = vec3(screen / (face_size * reference_projection.y), camera_distance);
		vec3 ray = vec3(dot(reference_x_axis, camera_ray), dot(reference_y_axis, camera_ray),
			dot(reference_normal, camera_ray));
		vec3 rotated_center = vec3(reference_x_axis.z, reference_y_axis.z, reference_normal.z);
		// Inverse rotation, perspective divide and removal of the transformed card center.
		vec2 point = (ray.xy / max(ray.z, 0.0001) * (camera_distance * rotated_center.z)
			- camera_distance * rotated_center.xy) * face_size;
		return point * (8.0 / max(8.0, length(point)));
	}

	vec2 angle = tilt * (use_depth_view ? depth_view_tilt : vec2(0.247));
	float pitch = angle.y;
	float yaw = -angle.x;
	vec3 axis_x = vec3(cos(yaw), 0.0, -sin(yaw));
	vec3 axis_y = vec3(sin(yaw) * sin(pitch), cos(pitch), cos(yaw) * sin(pitch));
	// Solve the ray intersection with the rotated card plane in screen coordinates.
	mat2 projection = mat2(axis_x.xy + screen * axis_x.z * 0.72,
		axis_y.xy + screen * axis_y.z * 0.72);
	return inverse(projection) * screen;
}

float round_box_distance(vec2 p, vec2 extent, float radius) {
	vec2 q = abs(p) - extent + vec2(radius);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
}

float edge_coverage(float inside) {
	return smoothstep(0.0, max(fwidth(inside), 0.00001), inside);
}

float rect_coverage(vec2 uv, vec4 bounds) {
	vec2 edge = min(uv - bounds.xy, bounds.zw - uv);
	return edge_coverage(min(edge.x, edge.y));
}

float illustration_coverage(vec2 uv) {
	if (!has_reference_style) {
		return rect_coverage(uv, artwork_bounds);
	}
	if (reference_art_layout == 1) {
		// The Stage polygon follows the evolution badge along its upper edge.
		float top = 0.16 - 0.02 * clamp((uv.x - 0.12) / 0.04, 0.0, 1.0)
			- 0.02 * clamp((uv.x - 0.16) / 0.01, 0.0, 1.0)
			- 0.0215 * clamp((uv.x - 0.54) / 0.03, 0.0, 1.0);
		float right = mix(0.915, 0.92, clamp((uv.y - 0.0985) / 0.373, 0.0, 1.0));
		return rect_coverage(uv, vec4(0.08, top, right, 0.4715));
	}
	return rect_coverage(uv, reference_art_layout == 2 ? TRAINER_WINDOW : BASIC_WINDOW);
}

float inset_border_coverage(vec2 uv) {
	// CSS inset(2.8% 4% round 2.55% / 1.5%), with elliptical corners.
	vec2 radius = vec2(0.0255, 0.015);
	float border = round_box_distance((uv - 0.5) / radius, vec2(0.46, 0.472) / radius, 1.0);
	return edge_coverage(-border);
}

float secondary_glare_coverage(int kind, float window, float texture_mask) {
	if (kind >= 1 && kind <= 3) {
		return window;
	}
	if (kind == 4 && has_reference_style && has_reference_mask) {
		return texture_mask;
	}
	return 0.0;
}

float foil_coverage(int kind, float window, float inset_border, float texture_mask, float radial_distance) {
	if (kind == 1) {
		return (1.0 - window) * texture_mask;
	}
	if (kind == 2 || kind == 3 || (kind == 17 && reference_variant != 2)) {
		return window * texture_mask;
	}
	if (kind == 4 && !(has_reference_style && has_reference_mask)) {
		return window;
	}
	if (kind == 5 || kind == 6) {
		return inset_border * texture_mask;
	}
	if (kind == 12 && has_reference_style && has_reference_mask) {
		// The VSTAR mask stacks the picture and a farthest-corner gradient with CSS mask-composite: add.
		float radial_mask = 0.5 * min(radial_distance / 1.2, 1.0);
		return texture_mask + (1.0 - texture_mask) * radial_mask;
	}
	return texture_mask;
}

float hash_cell(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float sparkles(vec2 p, float density, float threshold, float ray_strength) {
	vec2 grid = p * density;
	vec2 cell = floor(grid);
	float seed = hash_cell(cell);
	vec2 center = mix(vec2(0.20), vec2(0.80), vec2(hash_cell(cell + 19.0), hash_cell(cell - 13.0)));
	vec2 offset = abs(fract(grid) - center);
	float radius = mix(0.038, 0.20, hash_cell(cell + 7.0));
	float dot_light = 1.0 - smoothstep(radius * 0.22, radius, length(offset));
	float ray = (1.0 - smoothstep(0.014, 0.046, min(offset.x, offset.y)))
		* (1.0 - smoothstep(0.07, 0.30, max(offset.x, offset.y)));
	return step(threshold, seed) * max(dot_light, ray * step(0.84, seed) * ray_strength);
}

float wave(float phase) {
	return 0.5 + 0.5 * cos(phase * 6.283185);
}

float stripe(float phase, float sharpness) {
	return pow(wave(phase), sharpness);
}

vec3 spectrum(float phase) {
	return 0.57 + 0.43 * cos(6.283185 * (phase + vec3(0.0, 0.66, 0.33)));
}

#include "res://game/cards/card_foil_math.gdshaderinc"

vec3 screen_light(vec3 base, vec3 light) {
	return 1.0 - (1.0 - base) * (1.0 - light);
}

vec3 color_dodge(vec3 base, vec3 light) {
	return min(base / max(1.0 - light, vec3(0.002)), vec3(1.0));
}

vec3 soft_light(vec3 base, vec3 light) {
	vec3 dark = base - (1.0 - 2.0 * light) * base * (1.0 - base);
	vec3 bright = base + (2.0 * light - 1.0) * (sqrt(base) - base);
	return mix(dark, bright, step(vec3(0.5), light));
}

vec3 exclusion(vec3 base, vec3 light) {
	return base + light - 2.0 * base * light;
}

#include "res://game/cards/radiant_holo.gdshaderinc"
#include "res://game/cards/poke_holo_cosmos.gdshaderinc"

float luminance(vec3 color) {
	return dot(color, vec3(0.30, 0.59, 0.11));
}

vec3 set_luminance(vec3 color, float value) {
	vec3 shifted = color + value - luminance(color);
	float darkest = min(shifted.r, min(shifted.g, shifted.b));
	float brightest = max(shifted.r, max(shifted.g, shifted.b));
	if (darkest < 0.0) {
		shifted = value + (shifted - value) * value / max(value - darkest, 0.002);
	}
	if (brightest > 1.0) {
		shifted = value + (shifted - value) * (1.0 - value) / max(brightest - value, 0.002);
	}
	return clamp(shifted, vec3(0.0), vec3(1.0));
}

vec3 saturation_blend(vec3 base, vec3 blend) {
	float floor_value = min(base.r, min(base.g, base.b));
	float span = max(base.r, max(base.g, base.b)) - floor_value;
	float saturation = max(blend.r, max(blend.g, blend.b)) - min(blend.r, min(blend.g, blend.b));
	return set_luminance((base - floor_value) * saturation / max(span, 0.002), luminance(base));
}

vec3 reference_foil_at(vec2 uv) {
	if (has_reference_foil) {
		vec4 film = texture(reference_foil, uv);
		return mix(vec3(0.5), film.rgb, film.a);
	}
	return vec3(0.5);
}

#include "res://game/cards/poke_holo_classic.gdshaderinc"
#include "res://game/cards/card_parallax.gdshaderinc"
#include "res://game/cards/poke_holo_v.gdshaderinc"
#include "res://game/cards/poke_holo_special.gdshaderinc"
#include "res://game/cards/card_sweep_foil.gdshaderinc"

vec3 primary_glare(vec3 face, int kind, float hotspot, float halo, float radial_distance) {
	float sheen = max(hotspot, 0.56 * halo + 0.28 * (1.0 - radial_distance));
	vec3 reflected = mix(vec3(0.30, 0.32, 0.36), vec3(0.96, 0.985, 1.0), sheen);
	float gloss = 0.19 + 0.25 * hotspot + 0.09 * halo;
	if (kind <= 4 || kind == 11) {
		if (kind == 3) {
			gloss *= 0.72;
		}
		return mix(face, hard_light(reflected, face), gloss);
	}
	if (kind == 6) {
		return mix(face, soft_light(face, reflected), gloss + 0.16 * hotspot);
	}
	if (kind == 13 || kind == 17) {
		// Keep the local reflection visible against a subdued surround.
		vec3 shade = kind == 17 && reference_variant == 2 ? min(face, reflected) : face * reflected;
		vec3 reflection = screen_light(shade, vec3(0.52 * hotspot));
		return mix(face, reflection, gloss);
	}
	if (kind == 16) {
		gloss *= 0.40;
	}
	return mix(face, hard_light(face, reflected), gloss);
}

vec3 secondary_glare(vec3 face, int kind, float hotspot, float halo, vec2 cursor) {
	if (kind == 3) {
		// Preserve the bright local reflection over the approved three-layer Cosmos film.
		vec3 warm_white = vec3(0.99, 0.98, 1.0);
		vec3 reflection = mix(soft_light(face, warm_white), warm_white, 0.82);
		float strength = (0.40 * hotspot + 0.11 * halo) * (1.0 - 0.28 * cursor.y);
		return mix(face, reflection, strength);
	}
	vec3 tint = kind == 2 ? vec3(0.88, 0.99, 1.0) : vec3(0.99, 0.98, 0.94);
	vec3 reflection = hard_light(mix(vec3(0.47), tint, 0.76 * hotspot + 0.24 * halo), face);
	return mix(face, reflection, 0.30 * hotspot + 0.17 * halo);
}

vec3 foil_color(vec2 uv, vec2 cursor) {
	int kind = int(foil_profile.x + 0.5);
	if (kind == 0) {
		return vec3(0.0);
	}

	float density = foil_profile.w;
	vec2 travel = (cursor - 0.5) * foil_profile.z;
	vec2 a = uv + travel;
	vec2 b = uv - travel * 0.78;
	float diagonal = dot(a, vec2(5.1, 3.9));
	float opposite = dot(b, vec2(4.5, -3.8));
	float sweep = wave(dot(a, vec2(1.50, 0.82)));
	vec3 rainbow = spectrum(dot(a, vec2(0.86, 0.54)));
	vec3 pastel = mix(rainbow, vec3(0.94), 0.52);
	vec3 silver = vec3(0.70, 0.84, 0.99);

	if (kind == 1) {
		float crossed_film = stripe(diagonal * 1.7, 3.5) * stripe(opposite * 1.2, 2.0);
		return rainbow * (0.16 * sweep + 0.52 * crossed_film + 0.25 * sparkles(b, 81.0, 0.37, 0.16));
	}
	if (kind == 2) {
		float columns = stripe(a.x * 12.0 + uv.y * 0.33, 6.0)
			+ 0.44 * stripe(b.x * 19.0 - uv.y * 0.41, 9.0);
		return spectrum(a.x * 2.25 + a.y * 0.38) * columns * 0.66;
	}
	if (kind == 3) {
		float stars = sparkles(a, 19.0, 0.53, 0.90);
		float dust = sparkles(b, 77.0, 0.29, 0.34);
		float nebula = wave(a.x * 4.5 + a.y * 0.52) * wave(b.y * 2.3);
		return mix(vec3(0.27, 0.56, 0.91), spectrum(a.x * 2.8), 0.58)
			* (0.105 * nebula + 0.78 * stars + 0.45 * dust);
	}
	if (kind == 4) {
		float glitter = sparkles(a, 67.0, 0.24, 0.36) + 0.63 * sparkles(b, 116.0, 0.44, 0.16);
		return spectrum(diagonal * 0.34) * (0.17 * stripe(opposite * 0.54, 2.0) + glitter);
	}
	if (kind == 5) {
		float cross = stripe((a.x + a.y) * 13.0, 6.0) * stripe((b.x - b.y) * 13.0, 4.0);
		float rails = stripe((b.x - b.y) * 13.0, 11.0);
		return pastel * (0.76 * cross + 0.23 * rails * sweep);
	}
	if (kind == 6) {
		float brushed = stripe(a.x * 43.0 + a.y * 11.0, 2.0);
		vec3 metal = mix(rainbow, silver, 0.48);
		return metal * (0.49 * sweep + 0.24 * brushed * stripe(opposite * 0.66, 2.0));
	}
	if (kind == 7) {
		float dual = stripe(diagonal * 1.07, 8.0) + 0.64 * stripe(opposite * 1.18, 7.0);
		return spectrum(a.y * 1.83) * dual * 0.75;
	}
	if (kind == 8 || kind == 9 || kind == 10 || kind == 12 || kind == 13) {
		vec2 flow = a * density;
		float engraving = stripe(flow.x * 27.0 + flow.y * 31.0 + 0.95 * sin(flow.y * 13.0), 8.0);
		float diagonal_light = stripe(diagonal * 0.75, 2.6) + 0.43 * stripe(opposite, 4.7);
		if (kind == 8) {
			return rainbow * (0.58 * diagonal_light + 0.38 * engraving * sweep);
		}
		if (kind == 9) {
			float contour = stripe(length((b - vec2(0.36, 0.49)) * vec2(1.0, 0.69)) * 38.0 * density, 6.0);
			return spectrum(a.x * 0.82 - a.y * 1.14) * (0.49 * diagonal_light + 0.50 * contour * sweep);
		}
		if (kind == 10) {
			float broad = wave(diagonal * 0.23);
			return mix(pastel, silver, 0.25) * (0.28 * broad + 0.62 * engraving * broad);
		}
		if (kind == 12) {
			return pastel * (0.42 * diagonal_light + 0.13 * engraving + 0.18 * sweep);
		}
		vec3 warm = mix(pastel, vec3(1.0, 0.82, 0.65), 0.34);
		return warm * (0.36 * stripe(diagonal * 0.58, 2.4) + 0.22 * engraving + 0.19 * wave(b.y * 2.6));
	}
	if (kind == 11 || kind == 14) {
		float glitter = sparkles(a, 59.0 * density, 0.34, 0.60)
			+ 0.48 * sparkles(b, 93.0 * density, 0.51, 0.18);
		if (kind == 11) {
			return rainbow * (0.37 * stripe(diagonal * 0.49, 2.0) + 0.87 * glitter);
		}
		return pastel * (0.31 * stripe(opposite * 0.47, 1.8) + 0.95 * glitter);
	}
	if (kind == 15) {
		float sweep_gold = wave(a.x * 1.85 - a.y * 0.70);
		float glitter = sparkles(a, 72.0, 0.43, 0.35) + 0.60 * sparkles(b, 96.0, 0.54, 0.26);
		vec3 gold = mix(vec3(1.0, 0.50, 0.15), vec3(1.0, 0.91, 0.56), sweep_gold);
		return gold * (0.29 * sweep_gold + glitter * (0.55 + 0.45 * (1.0 - sweep_gold)));
	}
	if (kind == 16) {
		vec2 facets = abs(fract(a * vec2(15.0, 21.0) * density) - 0.5);
		float patterned = smoothstep(0.42, 0.65, facets.x + facets.y);
		return mix(pastel, silver, 0.20) * (0.48 * stripe(diagonal * 0.76, 3.1) + 0.37 * patterned * sweep);
	}
	float frost = sparkles(b, 102.0, 0.34, 0.22);
	float cold_metal = stripe(diagonal * 0.52, 2.3);
	return mix(silver, vec3(0.95, 0.97, 1.0), sweep) * (0.46 * cold_metal + 0.54 * frost);
}

#include "res://game/cards/card_depth_print.gdshaderinc"

// Intersect the same camera ray with each plane and undo its neutral scale.
vec2 depth_layer_uv(vec2 point, vec2 paper_size, vec2 angle, float z) {
	vec3 eye = vec3(sin(angle.x), cos(angle.x) * sin(angle.y), cos(angle.x) * cos(angle.y)) / 0.72;
	vec2 local = mix(point, eye.xy, z / eye.z);
	return local / ((1.0 - 0.72 * z) * paper_size) + 0.5;
}

// Gallery, V, alternate V/VMAX, VSTAR and Gallery V masks have subject-shaped cutouts.
bool has_subject_cutout(int kind) {
	return kind == 6 || kind == 7 || kind == 9 || kind == 11 || kind == 12 || kind == 16;
}

float cutout_coverage(vec2 layer_uv, bool prop) {
	if (prop) {
		return texture(parallax_foreground, layer_uv).a;
	}
	if (depth_has_registration) {
		return texture(depth_registration, layer_uv).r;
	}
	return texture(parallax_subject, layer_uv).a;
}

float cutout_foil(vec2 uv, vec2 moved_uv, float paper_mask, float moving_art, bool prop) {
	vec2 window_size = max(depth_artwork_bounds.zw - depth_artwork_bounds.xy, vec2(0.00001));
	vec4 layout_rect = prop ? parallax_foreground_rect : parallax_subject_rect;
	vec2 origin = depth_artwork_bounds.xy + layout_rect.xy * window_size;
	vec2 extent = layout_rect.zw * window_size;
	if (!depth_has_registration || prop) {
		moved_uv = pinned_print_uv(uv, moved_uv, depth_artwork_bounds, depth_artwork_keepout, true, depth_print_mask);
	}
	// Include the newly uncovered area to remove foil left at the rest position.
	float rest = cutout_coverage((uv - origin) / extent, prop);
	float moved = cutout_coverage((moved_uv - origin) / extent, prop);
	float follow = max(rest, moved) * moving_art * rect_coverage(moved_uv, depth_artwork_bounds);
	follow *= 1.0 - texture(depth_print_mask, moved_uv).g;
	vec2 mask_uv = radiant_cover_uv(moved_uv, max(radiant_card_size, vec2(1.0)), vec2(textureSize(reference_mask, 0)));
	return mix(paper_mask, texture(reference_mask, mask_uv).a, follow);
}

float artwork_foil(vec2 uv, vec2 point, vec2 paper_size, float mask, float moving_art) {
	vec2 angle = tilt * depth_view_tilt;
	vec2 subject = depth_layer_uv(point, paper_size, angle, depth_cosmos_subject_z);
	if (!depth_has_prop) {
		return cutout_foil(uv, subject, mask, moving_art, false);
	}
	vec2 prop = depth_layer_uv(point, paper_size, angle, depth_prop_z);
	bool prop_first = depth_prop_z < depth_cosmos_subject_z;
	float rear = cutout_foil(uv, prop_first ? prop : subject, mask, moving_art, prop_first);
	return cutout_foil(uv, prop_first ? subject : prop, rear, moving_art, !prop_first);
}

float surface_cosmos_strength(vec2 point, vec2 paper_size) {
	vec2 angle = tilt * depth_view_tilt;
	float face_protection = 1.0;
	if (all(greaterThan(depth_cosmos_face_mask.zw, vec2(0.0)))) {
		vec2 subject_uv = depth_layer_uv(point, paper_size, angle, depth_cosmos_subject_z);
		float face_distance = length((subject_uv - depth_cosmos_face_mask.xy) / depth_cosmos_face_mask.zw);
		face_protection = mix(0.28, 1.0, smoothstep(0.58, 1.1, face_distance));
	}
	return 0.75 * face_protection * smoothstep(0.015, 0.145, length(angle));
}

float full_face_foil_coverage(vec2 uv, float border, float aa, float art_coverage) {
	float title = rect_coverage(uv, vec4(0.06, 0.022, 0.94, artwork_bounds.y));
	float rules = rect_coverage(uv, vec4(0.055, max(0.485, artwork_bounds.w), 0.945, 0.982));
	float printed = max(title, rules);
	if (depth_has_print_mask) {
		printed = texture(depth_print_mask, uv).g;
	}
	float paper_coverage = 1.0 - smoothstep(-aa, aa, border);
	return paper_coverage * mix(mix(0.72, 1.0, art_coverage), 0.36, printed);
}

void fragment() {
	vec2 screen_scale = vec2(ASPECT, 1.0) / card_fill;
	vec2 paper_size = face_size;
	if (use_depth_view) {
		screen_scale = vec2(depth_view_aspect, 1.0) / (card_fill * face_size.y);
		paper_size /= face_size.y;
	}
	vec2 screen = (UV - 0.5) * screen_scale;
	vec2 point = project_to_card(screen);
	vec2 uv = point / paper_size + 0.5;
	float border = round_box_distance(point, paper_size * 0.5, 0.027);
	float aa = max(fwidth(border), 0.00075);
	float coverage = use_depth_view ? 1.0 : 1.0 - smoothstep(-aa, aa, border);
	float shadow = (1.0 - smoothstep(-0.005, 0.060,
		round_box_distance(point - vec2(0.01, 0.023), paper_size * 0.5, 0.028))) * drop_shadow.a;
	vec3 color = vec3(0.01, 0.014, 0.030);
	if (coverage > 0.0 && has_card_face) {
		vec4 face = use_depth_view ? texture(depth_view, UV) : texture(card_face, uv);
		float moving_art = 0.0;
		if (use_depth_view && depth_has_print_mask && !depth_feather_artwork_window) {
			moving_art = rect_coverage(uv, depth_artwork_bounds) * (1.0 - texture(depth_print_mask, uv).g);
		}
		if (use_depth_view && depth_feather_artwork_window && rect_coverage(uv, depth_artwork_bounds) > 0.0) {
			// Keep screen-printed details at the edge of narrow or text-adjacent art windows aligned.
			vec2 to_window_edge = min(uv - depth_artwork_bounds.xy, depth_artwork_bounds.zw - uv);
			vec2 to_mark = max(depth_artwork_keepout.xy - uv, uv - depth_artwork_keepout.zw);
			moving_art = smoothstep(0.0, 0.023, min(to_window_edge.x, to_window_edge.y));
			moving_art *= smoothstep(0.0, 0.023, max(to_mark.x, to_mark.y));
			if (depth_has_print_mask) {
				moving_art *= 1.0 - texture(depth_print_mask, uv).g;
			}
			// Pin the coordinates in 3D. Blending a second copy of the print here
			// would double outlines at the edges of the type.
			float motion = smoothstep(0.0, 0.10, length(tilt));
			moving_art *= motion;
			if (motion < 1.0) {
				face.rgb = mix(texture(card_face, uv).rgb, face.rgb, motion);
			}
		}
		if (has_parallax_layers) {
			vec2 parallax_cursor = vec2(0.5);
			vec3 parallax_weights = vec3(0.0);
			if (parallax_cosmos_enabled && !preview_foil_on_parallax && hover_strength > 0.0) {
				vec2 cursor_screen = (pointer_uv - 0.5) * vec2(ASPECT, 1.0) / card_fill;
				parallax_cursor = clamp(project_to_card(cursor_screen) / face_size + 0.5, vec2(0.0), vec2(1.0));
				parallax_weights = clamp(lighting_layer_weights, vec3(0.0), vec3(1.0)) * hover_strength;
			}
			face = parallax_card_face(face, uv, parallax_cursor, parallax_weights);
		}
		coverage *= face.a;
		color = face.rgb;
		int kind = int(foil_profile.x + 0.5);
		// Rainbow's CSS ties glare to pointer distance. The foil fades independently.
		bool rainbow_glare = has_reference_style && kind == 14;
		if ((!has_parallax_layers || preview_foil_on_parallax) && coverage > 0.0
				&& (hover_strength > 0.0 || (rainbow_glare && pointer_uv != vec2(0.5)))) {
			vec2 cursor_screen = (pointer_uv - 0.5) * screen_scale;
			vec2 cursor_on_card = project_to_card(cursor_screen);
			vec2 cursor_card_uv = clamp(cursor_on_card / paper_size + 0.5, vec2(0.0), vec2(1.0));
			float distance = length(point - cursor_on_card);
			float hotspot = 1.0 - smoothstep(0.018, 0.145, distance);
			float halo = 1.0 - smoothstep(0.030, 0.35, distance);
			float farthest_corner = length(max(cursor_card_uv, 1.0 - cursor_card_uv) * paper_size);
			float radial_distance = clamp(distance / farthest_corner, 0.0, 1.0);
			float window = illustration_coverage(uv);
			bool reference_cosmos = has_reference_style && use_cosmos_layers && kind == 3;
			bool reference_radiant = has_reference_style && kind == 5;
			bool sweep_foil = kind >= 18 && kind <= 20;
			float texture_mask = 1.0;
			if ((has_reference_style || sweep_foil) && has_reference_mask) {
				vec2 mask_uv = radiant_cover_uv(uv, max(radiant_card_size, vec2(1.0)), vec2(textureSize(reference_mask, 0)));
				texture_mask = texture(reference_mask, mask_uv).a;
				if (use_depth_view && depth_has_print_mask && has_reference_style && has_subject_cutout(kind)) {
					texture_mask = artwork_foil(uv, point, paper_size, texture_mask, moving_art);
				}
			} else if (reference_cosmos) {
				texture_mask = texture(reference_mask, uv).a;
			}
			vec3 weights = clamp(lighting_layer_weights, vec3(0.0), vec3(1.0)) * hover_strength;
			if (rainbow_glare) {
				weights.y = clamp(lighting_layer_weights.y, 0.0, 1.0);
			}
			float inset_border = kind == 5 || kind == 6 ? inset_border_coverage(uv) : 1.0;
			if (use_depth_view && depth_foil == DEPTH_FOIL_FULL_FACE && !reference_cosmos) {
				float art_coverage = rect_coverage(uv, depth_artwork_bounds);
				weights.x *= full_face_foil_coverage(uv, border, aa, art_coverage)
					* surface_cosmos_strength(point, paper_size);
				// Keep each card's native material and stronger masked areas, with a lighter all-over pass.
				texture_mask = mix(0.37, 1.0, texture_mask);
				window = 1.0;
				inset_border = 1.0;
			}
			bool native_classic = has_reference_style && (kind <= 2 || reference_cosmos);
			bool native_v = has_reference_style && ((kind >= 7 && kind <= 10) || kind == 12 || kind == 13 || kind == 16);
			if (use_depth_view && reference_cosmos) {
				float art_coverage = rect_coverage(uv, artwork_bounds);
				float radial = classic_radial(uv, cursor_card_uv);
				float film_coverage = art_coverage;
				if (depth_foil == DEPTH_FOIL_FULL_FACE) {
					film_coverage = full_face_foil_coverage(uv, border, aa, art_coverage);
				}
				if (depth_foil != DEPTH_FOIL_BACKGROUND && film_coverage > 0.0 && weights.x > 0.0) {
					float strength = surface_cosmos_strength(point, paper_size) * weights.x * film_coverage;
					if (strength > 0.0) {
						vec3 film = classic_cosmos_film(uv, cursor_card_uv, radial, 1.0, false);
						color = mix(color, radiant_color_dodge(color, film), strength);
					}
				}
				vec3 glass = classic_glare(color, cursor_card_uv, radial, 1.0, weights * vec3(0.0, 0.60, 0.45), 3);
				color = mix(color, glass, art_coverage);
			} else if (sweep_foil) {
				color = card_sweep_foil(color, uv, cursor_card_uv, border, hotspot, texture_mask, weights, kind);
			} else if (native_classic) {
				color = poke_holo_classic(color, uv, cursor_card_uv, window, inset_border, texture_mask, weights, kind);
			} else if (native_v) {
				color = poke_holo_v(color, uv, cursor_card_uv, window, inset_border, texture_mask, weights, kind);
			} else if (has_reference_style && kind != 3 && kind != 5) {
				color = poke_holo_special(color, uv, cursor_card_uv, window, inset_border, texture_mask, weights, kind);
			} else {
				if (reference_radiant && weights.y > 0.0) {
					color = mix(color, radiant_primary_glare(color, uv, cursor_card_uv), weights.y);
				}
				float film_weight = weights.x * foil_coverage(kind, window, inset_border, texture_mask, radial_distance);
				if (kind != 0 && film_weight > 0.0) {
					vec3 film;
					if (reference_radiant) {
						film = radiant_film(color, uv, cursor_card_uv, texture_mask, rect_coverage(uv, BASIC_WINDOW));
					} else {
						vec3 foil = min(foil_color(uv, cursor_card_uv) * foil_profile.y, vec3(0.72));
						film = mix(screen_light(face.rgb, foil), color_dodge(face.rgb, foil), 0.62);
					}
					color = mix(color, film, film_weight);
				}
				if (!reference_radiant && weights.y > 0.0) {
					color = mix(color, primary_glare(color, kind, hotspot, halo, radial_distance), weights.y);
				}
				float extra_weight = weights.z * secondary_glare_coverage(kind, window, texture_mask);
				if (extra_weight > 0.0) {
					color = mix(color, secondary_glare(color, kind, hotspot, halo, cursor_card_uv), extra_weight);
				}
			}
		}
	}
	float alpha = coverage + shadow * (1.0 - coverage);
	COLOR = vec4(mix(drop_shadow.rgb, color, coverage / max(alpha, 0.001)), alpha * COLOR.a);
}
