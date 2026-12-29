shader_type spatial;
render_mode unshaded, cull_back, depth_prepass_alpha;

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D cosmos_bottom : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cosmos_middle : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cosmos_top : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D original_print : source_color, filter_linear, repeat_disable;
uniform sampler2D edge_field : filter_linear_mipmap, repeat_disable;
uniform sampler2D prop_mask : filter_linear_mipmap, repeat_disable;
uniform bool has_prop = false;
uniform bool print_cutout = false;
uniform bool electric_arcs = false;
uniform int registered_plane = 0;
uniform vec4 cutout_placement = vec4(0.0);
uniform vec4 bounds;
uniform vec4 keepout;
uniform sampler2D print_mask : filter_linear, repeat_disable;
uniform bool has_print_mask = false;
uniform float print_overlap = 0.0;
uniform vec4 layer_rect;
uniform vec2 paper_size;
uniform vec2 depth_placement = vec2(1.0, 0.0);
uniform bool is_frame = false;
uniform float cosmos_strength = 0.0;
uniform vec2 pointer_card_uv = vec2(0.5);
uniform float contour_strength = 0.0;

varying vec3 local_position;
varying flat vec3 eye;

#include "res://game/cards/card_foil_math.gdshaderinc"
#include "res://game/cards/poke_holo_cosmos.gdshaderinc"

void vertex() {
	// Compensate the neutral projection as a layer moves in Z.
	VERTEX.xy *= depth_placement.x;
	VERTEX.z += depth_placement.y;
	local_position = VERTEX;
	eye = (inverse(MODEL_MATRIX) * INV_VIEW_MATRIX[3]).xyz;
}

bool inside_window(vec2 uv) {
	// Paper and rear plane are rasterized at different depths. Tuck just
	// the rear plate under the rim by half a source texel to seal MSAA seams.
	bool rear = cutout_placement.x > 0.0;
	vec2 bleed = rear ? 0.5 / vec2(textureSize(original_print, 0)) : vec2(0.0);
	bool protected_mark = all(greaterThan(uv, keepout.xy + bleed)) && all(lessThan(uv, keepout.zw - bleed));
	// Overlap the paper and the artwork at the print's filtered edge to avoid subpixel gaps.
	float print_threshold = 0.5 + (is_frame ? -print_overlap : print_overlap) + (rear ? 0.22 : 0.0);
	if (has_print_mask && texture(print_mask, uv).r >= print_threshold) {
		protected_mark = true;
	}
	const float corner_radius = 0.027;
	vec2 corner = abs((uv - 0.5) * paper_size) - paper_size * 0.5 + corner_radius;
	bool inside_card = length(max(corner, vec2(0.0))) <= corner_radius;
	return all(greaterThanEqual(uv, bounds.xy - bleed)) && all(lessThanEqual(uv, bounds.zw + bleed)) && inside_card && !protected_mark;
}

vec3 cosmos_srgb_to_linear(vec3 color) {
	return mix(pow((color + 0.055) / 1.055, vec3(2.4)), color / 12.92, lessThanEqual(color, vec3(0.04045)));
}

float contour_alpha(vec2 uv) {
	return registered_plane == 2 ? texture(edge_field, uv).r : texture(paint, uv).a;
}

vec4 add_contour(vec4 color, vec2 uv) {
	vec2 screen_step = clamp(fwidth(uv) * 1.4, vec2(0.0008), vec2(0.012));
	float left = contour_alpha(uv - vec2(screen_step.x, 0.0));
	float right = contour_alpha(uv + vec2(screen_step.x, 0.0));
	float top = contour_alpha(uv - vec2(0.0, screen_step.y));
	float bottom = contour_alpha(uv + vec2(0.0, screen_step.y));
	float inner = max(0.0, color.a - min(min(left, right), min(top, bottom)));
	float outer = max(0.0, max(max(left, right), max(top, bottom)) - color.a);
	vec3 light = mix(vec3(0.30, 0.72, 0.85), vec3(1.0, 0.76, 0.42), smoothstep(-0.55, 0.55, left - right));
	if (OUTPUT_IS_SRGB) {
		light = cosmos_linear_to_srgb(light);
	}
	float halo = outer * contour_strength * 0.42;
	float alpha = color.a + halo * (1.0 - color.a);
	vec3 lit = color.rgb + light * inner * contour_strength * 1.25;
	return vec4((lit * color.a + light * halo * (1.0 - color.a)) / max(alpha, 0.001), alpha);
}


// All cutouts share the padded print coordinates. Trace each depth separately.
vec2 plane_uv(vec3 ray, vec2 placement) {
	vec2 hit = eye.xy + ray.xy * ((placement.y - eye.z) / ray.z);
	return hit * vec2(1.0, -1.0) / (paper_size * placement.x) + 0.5;
}

vec2 to_layer(vec2 p) {
	return (p - layer_rect.xy) / layer_rect.zw;
}

#include "res://game/cards/card_depth_print.gdshaderinc"

vec2 print_uv(vec2 paper, vec2 source) {
	return pinned_print_uv(paper, source, bounds, keepout, has_print_mask, print_mask);
}

vec4 moving_print(vec2 paper, vec2 layer_uv) {
	vec2 source = print_uv(paper, layer_rect.xy + layer_uv * layer_rect.zw);
	float alpha = textureLod(paint, to_layer(source), 0.0).a;
	return vec4(textureLod(original_print, source, 0.0).rgb, alpha);
}

// Query coverage over the distance that opened up between the two rays.
// A fractional mip level avoids stepping when a card changes direction.
// Keep the foreground and subject independent, including where they overlap.
float influence(sampler2D mask, vec2 bg, vec2 moved) {
	float distance_px = length((bg - moved) * vec2(textureSize(original_print, 0)));
	float lod = log2(clamp(5.0 + distance_px * 0.55, 4.0, 16.0));
	float at_rest = textureLod(mask, to_layer(bg), lod).a;
	float at_pose = textureLod(mask, to_layer(moved), lod).a;
	return max(at_rest, at_pose);
}

// Project just once into the sharp print. No sampling of the old erased
// pixels, no mirrored or repeated texture at a vacated silhouette.
vec3 recover_edge(vec2 paper, vec2 layer_uv) {
	vec3 ray = local_position - eye;
	// Keep the printed effects between the rear plane and paper. Limit the
	// excursion of legacy backgrounds which have no hidden painted scenery.
	vec2 delta = layer_rect.xy + layer_uv * layer_rect.zw - paper;
	float travel = length(delta * paper_size);
	vec2 bg = print_uv(paper, paper + delta * inversesqrt(1.0 + pow(travel / 0.006, 2.0)));
	vec2 actor = print_uv(paper, plane_uv(ray, cutout_placement.xy));
	float figure = influence(edge_field, bg, actor);
	vec2 follow = actor;
	float weight = figure;
	if (has_prop) {
		vec2 prop = print_uv(paper, plane_uv(ray, cutout_placement.zw));
		float object = influence(prop_mask, bg, prop);
		float order = cutout_placement.w > cutout_placement.y ? 0.06 : -0.06;
		follow = mix(actor, prop, smoothstep(-0.18, 0.18, object - figure + order));
		weight = max(figure, object);
	}
	vec2 source = mix(bg, follow, smoothstep(0.006, 0.38, weight));
	return textureLod(original_print, source, 0.0).rgb;
}

// The original electric ribbons live between the rear city and the figure.
// Intersect both planes separately so the light and ink stay registered on
// the paper while the skyline is uncovered behind the moving silhouette.
vec4 registered_art(vec4 plate, vec2 layer_uv, vec2 paper_uv) {
	if (registered_plane == 2) {
		vec2 source = layer_rect.xy + layer_uv * layer_rect.zw;
		float actor = texture(edge_field, layer_uv).r;
		if (!electric_arcs) {
			return vec4(texture(original_print, source).rgb, actor);
		}
		return vec4(mix(texture(original_print, source).rgb, plate.rgb, plate.a), actor);
	}
	vec2 paper_layer = (paper_uv - layer_rect.xy) / layer_rect.zw;
	vec2 holdout = texture(edge_field, paper_layer).gb;
	// Measure the subject, since the free-turn controls can set the city Z to zero.
	vec2 actor_uv = plane_uv(local_position - eye, cutout_placement.xy);
	vec2 size_px = vec2(textureSize(original_print, 0));
	float offset = length((actor_uv - paper_uv) * size_px);
	float reveal = mix(holdout.x, holdout.y, smoothstep(4.0, 48.0, offset));
	// At rest the unmodified card is visible down to the last ink pixel.
	reveal *= smoothstep(0.0, 1.15, offset);
	vec3 original = texture(original_print, paper_uv).rgb;
	if (!electric_arcs) {
		// Yarn stays on its own plane. The painted chair already contains
		// yarn at a different position, so use the plate only behind the fur.
		if (has_prop) {
			vec2 moved = print_uv(paper_uv, plane_uv(local_position - eye, cutout_placement.zw));
			float yarn = influence(prop_mask, paper_uv, moved);
			vec2 source = mix(paper_uv, moved, smoothstep(0.006, 0.38, yarn));
			original = textureLod(original_print, source, 0.0).rgb;
		}
		return vec4(mix(original, plate.rgb, reveal), 1.0);
	}
	// Backlight underneath the fur, in the same coordinates as the ribbons.
	vec2 p = paper_uv * size_px;
	float sun = 1.0 - smoothstep(0.20, 1.04, length((p - vec2(234.0, 135.0)) / vec2(161.0, 173.0)));
	float arc = 1.0 - smoothstep(0.0, 1.02, length((p - vec2(167.0, 343.0)) / vec2(75.0, 135.0)));
	vec2 delta = p - vec2(328.0, 443.0);
	delta.x -= 0.32 * delta.y;
	float streak = 1.0 - smoothstep(0.08, 1.0, length(delta / vec2(93.0, 129.0)));
	vec3 light = sun * vec3(1.0, 0.91, 0.22) + streak * vec3(0.91, 0.63, 0.15)
		+ arc * vec3(0.80, 0.34, 0.016);
	vec3 city = mix(plate.rgb, vec3(1.0), min(light, vec3(1.0)));
	return vec4(mix(original, city, reveal), 1.0);
}

void fragment() {
	vec2 face_uv = UV;
	if (!is_frame) {
		// Clip the layers against the window on the card face, along each fragment's camera ray.
		vec3 direction = local_position - eye;
		if (eye.z <= 0.0001 || direction.z >= -0.0001) {
			discard;
		}
		vec2 opening = (eye.xy - direction.xy * eye.z / direction.z) / paper_size;
		face_uv = opening * vec2(1.0, -1.0) + 0.5;
	}
	if (inside_window(face_uv) == is_frame) {
		discard;
	}
	vec4 color = texture(paint, UV);
	if (registered_plane > 0) {
		color = registered_art(color, UV, face_uv);
	} else if (print_cutout) {
		color = moving_print(face_uv, UV);
	} else if (cutout_placement.x > 0.0) {
		color.rgb = recover_edge(face_uv, UV);
	}
	if (contour_strength > 0.0) {
		color = add_contour(color, UV);
	}
	if (color.a < 0.003) {
		discard;
	}
	if (cosmos_strength > 0.0) {
		// Only the background material has a film. Its UV remains attached to that physical plane.
		vec2 film_uv = layer_rect.xy + UV * layer_rect.zw;
		float radial = classic_radial(face_uv, pointer_card_uv);
		bool linear = !OUTPUT_IS_SRGB;
		vec3 film = classic_cosmos_film(film_uv, pointer_card_uv, radial, 1.0, linear);
		vec3 base = linear ? cosmos_linear_to_srgb(color.rgb) : color.rgb;
		vec3 result = mix(base, radiant_color_dodge(base, film), cosmos_strength * 0.75);
		color.rgb = linear ? cosmos_srgb_to_linear(result) : result;
	}
	ALBEDO = color.rgb;
	ALPHA = color.a;
}
