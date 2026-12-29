// 基础图层与裁剪参数
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D layer_mask : filter_linear, repeat_disable;
uniform bool has_layer_mask = false;
uniform sampler2D parent_clip_tex : filter_linear, repeat_disable;
uniform bool has_parent_clip = false;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap, repeat_disable;
uniform bool has_normal_map = false;
uniform float normal_strength = 0.65;

uniform vec4 bounds = vec4(0.0, 0.0, 1.0, 1.0);
uniform sampler2D print_mask : filter_linear, repeat_disable;
uniform bool has_print_mask = false;
uniform vec2 paper_size = vec2(0.7159091, 1.0);
uniform float corner_radius = 0.027;
uniform float art_zoom = 1.0;
uniform vec2 depth_placement = vec2(1.0, 0.0);
uniform bool is_frame = false;
// 启用边框后整组图层共用同一取景变换。零宽度表示保留旧卡布局。
uniform vec4 frame_clip = vec4(0.0);
uniform vec4 art_rect = vec4(0.0, 0.0, 1.0, 1.0);

// 图层变换与混合
uniform vec2 layer_offset = vec2(0.0);
uniform float layer_scale = 1.0;
uniform float layer_opacity = 1.0;
uniform int blend_mode = 0; // 0=Normal, 1=Add, 2=Screen, 3=Multiply
uniform float contour_strength = 0.0;

// Prismwright 效果栈：1. 渐变调色板 (Gradient)
uniform bool fx_gradient_enabled = false;
uniform int fx_gradient_mode = 0; // 0=平行光带, 1=旋涡/径向
uniform float fx_gradient_angle = 35.0;
uniform float fx_gradient_scale = 2.4;
uniform float fx_gradient_speed = 0.45;
uniform float fx_gradient_intensity = 0.65;
uniform float fx_gradient_time = 0.0;
uniform vec4 grad_stop_0 = vec4(1.0, 0.25, 0.62, 1.0);
uniform vec4 grad_stop_1 = vec4(0.28, 0.85, 1.0, 1.0);
uniform vec4 grad_stop_2 = vec4(0.98, 0.88, 0.30, 1.0);
uniform vec4 grad_stop_3 = vec4(0.55, 0.35, 1.0, 1.0);

// Prismwright 效果栈：2. 全息网格 (HoloGrid)
uniform bool fx_grid_enabled = false;
uniform float fx_grid_density = 18.0;
uniform float fx_grid_angle = 25.0;
uniform float fx_grid_intensity = 0.50;
uniform float fx_grid_refraction = 0.35;

// Prismwright 效果栈：3. 莫尔纹 (Moire)
uniform bool fx_moire_enabled = false;
uniform float fx_moire_freq = 42.0;
uniform float fx_moire_angle = 15.0;
uniform float fx_moire_intensity = 0.40;

// Prismwright 效果栈：4. 光泽与光源 (Gloss，完整对标 Prismwright 参数)
uniform bool fx_gloss_enabled = false;
uniform int fx_gloss_mode = 0; // 0=平行, 1=径向
uniform float fx_gloss_count = 1.0;
uniform float fx_gloss_spacing = 0.5;
uniform float fx_gloss_width = 0.265;
uniform float fx_gloss_angle = 27.0;
uniform float fx_gloss_distortion = 0.0;
uniform float fx_gloss_seed = 0.0;
uniform float fx_gloss_intensity = 1.0;
uniform bool fx_gloss_as_mask = false;
uniform vec2 fx_gloss_offset = vec2(0.0, 0.0);
uniform float fx_gloss_feather = 1.0;
uniform vec4 fx_gloss_color = vec4(1.0, 0.96, 0.90, 1.0);

// Prismwright 效果栈：5. 蒙版预设 (MaskPreset)
uniform bool fx_mask_preset_enabled = false;
uniform int fx_mask_preset_type = 0; // 0=中心径向, 1=边框矩形, 2=斜向光栅, 3=棋盘格
uniform float fx_mask_preset_scale = 1.0;
uniform float fx_mask_preset_feather = 0.25;
uniform bool fx_mask_preset_invert = false;

// 6. 旋转透视渐隐 (AngleReveal: 转动卡牌时随角度渐隐/显露)
uniform bool fx_angle_reveal_enabled = false;
uniform float fx_angle_reveal_start = 4.0;
uniform float fx_angle_reveal_end = 22.0;
uniform bool fx_angle_reveal_invert = false;
uniform float fx_angle_reveal_tilt = 0.0;

varying vec3 local_position;
varying flat vec3 eye;

#ifdef CARD01
#include "res://game/cards/card01.gdshaderinc"
#else
#include "res://game/cards/card03.gdshaderinc"
#endif

bool inside_card_shape(vec2 uv) {
	vec2 corner = abs((uv - 0.5) * paper_size) - paper_size * 0.5 + corner_radius;
	return length(max(corner, vec2(0.0))) <= corner_radius;
}

bool inside_window(vec2 uv) {
	bool protected_mark = has_print_mask && texture(print_mask, uv).r >= 0.5;
	return all(greaterThanEqual(uv, bounds.xy))
		&& all(lessThanEqual(uv, bounds.zw))
		&& inside_card_shape(uv)
		&& !protected_mark;
}

vec3 sample_gradient(float t) {
	float x = fract(t) * 4.0;
	if (x < 1.0) return mix(grad_stop_0.rgb, grad_stop_1.rgb, x);
	if (x < 2.0) return mix(grad_stop_1.rgb, grad_stop_2.rgb, x - 1.0);
	if (x < 3.0) return mix(grad_stop_2.rgb, grad_stop_3.rgb, x - 2.0);
	return mix(grad_stop_3.rgb, grad_stop_0.rgb, x - 3.0);
}

vec2 rotate_2d(vec2 p, float deg) {
	float rad = radians(deg);
	float c = cos(rad);
	float s = sin(rad);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

float gloss_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float gloss_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = gloss_hash(i);
	float b = gloss_hash(i + vec2(1.0, 0.0));
	float c = gloss_hash(i + vec2(0.0, 1.0));
	float d = gloss_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float eval_gloss_factor(vec2 face_uv, vec2 tilt_shift) {
	vec2 p = face_uv - 0.5 - fx_gloss_offset + tilt_shift * 0.55;
	if (abs(fx_gloss_distortion) > 0.001) {
		float n_val = gloss_noise(face_uv * 4.5 + vec2(fx_gloss_seed * 1.37, fx_gloss_seed * 2.91)) - 0.5;
		p += vec2(n_val, -n_val) * fx_gloss_distortion * 0.45;
	}
	float coord = (fx_gloss_mode == 0)
		? rotate_2d(p, fx_gloss_angle).x
		: (length(p * vec2(1.0, 1.38)) - 0.25);

	float cnt = max(1.0, floor(fx_gloss_count + 0.5));
	float sp = max(0.05, fx_gloss_spacing);
	float half_w = max(0.01, fx_gloss_width * 0.5);
	float feather_w = max(0.005, fx_gloss_feather * 0.35);

	float best = 0.0;
	for (int i = 0; i < 10; i++) {
		if (float(i) >= cnt) break;
		float center = (float(i) - (cnt - 1.0) * 0.5) * sp;
		float d = abs(coord - center);
		float band = 1.0 - smoothstep(half_w, half_w + feather_w, d);
		best = max(best, band);
	}
	return best;
}

vec4 add_contour(vec4 color, vec2 uv) {
	vec2 step_uv = clamp(fwidth(uv) * 1.4, vec2(0.0008), vec2(0.012));
	float l = texture(paint, uv - vec2(step_uv.x, 0.0)).a;
	float r = texture(paint, uv + vec2(step_uv.x, 0.0)).a;
	float t = texture(paint, uv - vec2(0.0, step_uv.y)).a;
	float b = texture(paint, uv + vec2(0.0, step_uv.y)).a;
	float inner = max(0.0, color.a - min(min(l, r), min(t, b)));
	vec3 light = mix(vec3(0.30, 0.72, 0.85), vec3(1.0, 0.76, 0.42), smoothstep(-0.55, 0.55, l - r));
	return vec4(color.rgb + light * inner * contour_strength * 1.2, color.a);
}

void vertex() {
	if (frame_clip.z > 0.0) {
		vec2 center = art_rect.xy + 0.5 * art_rect.zw - 0.5;
		VERTEX.xy = VERTEX.xy * art_rect.zw + center * paper_size * vec2(1.0, -1.0);
	}
	eye = (inverse(MODEL_MATRIX) * INV_VIEW_MATRIX[3]).xyz;
	if (cinema_part != 0) {
		VERTEX = cinema_vertex(VERTEX, UV, eye);
	} else {
		VERTEX.xy *= depth_placement.x;
		VERTEX.z += depth_placement.y;
	}
	local_position = VERTEX;
	// Keep the unscaled position for lighting and masks. Each depth plane
	// expands about the eye ray through the center of the printed card.
	if (art_zoom > 1.0 && eye.z > 0.0001) {
		vec2 pivot = eye.xy * (VERTEX.z / eye.z);
		VERTEX.xy = pivot + (VERTEX.xy - pivot) * art_zoom;
	}
}

void fragment() {
	vec2 face_uv = UV;
	if (!is_frame || frame_clip.z > 0.0) {
		vec3 dir = local_position - eye;
		if (eye.z <= 0.0001 || dir.z >= -0.0001) {
			discard;
		}
		vec2 opening = (eye.xy - dir.xy * eye.z / dir.z) / paper_size;
		face_uv = opening * vec2(1.0, -1.0) + 0.5;
		if (frame_clip.z > 0.0) {
			if (any(lessThan(face_uv, frame_clip.xy)) || any(greaterThan(face_uv, frame_clip.zw))) {
				discard;
			}
			// 卡身坐标裁切之后再还原原卡坐标，保留各层的扫光相位和遮罩。
			face_uv = (face_uv - art_rect.xy) / art_rect.zw;
		}
	}

	vec2 paper_uv = art_zoom > 1.0 ? (face_uv - 0.5) * art_zoom + 0.5 : face_uv;
	if (has_print_mask) {
		if (inside_window(paper_uv) == is_frame) {
			discard;
		}
	} else if (!is_frame && !inside_card_shape(paper_uv)) {
		discard;
	}

	vec2 tex_uv = (UV - 0.5 - layer_offset) / max(layer_scale, 0.05) + 0.5;
	if (any(lessThan(tex_uv, vec2(0.0))) || any(greaterThan(tex_uv, vec2(1.0)))) {
		discard;
	}

	// 计算局部视差与法线凹凸，驱动 Prismwright 光效栈
	vec3 view_dir = normalize(eye - local_position);
	vec3 n = vec3(0.0, 0.0, 1.0);
	if (has_normal_map) {
		vec3 nm = texture(normal_map, tex_uv).xyz * 2.0 - 1.0;
		n = normalize(vec3(nm.xy * normal_strength, 1.0));
	}
	vec2 tilt_shift = view_dir.xy * 0.65 + n.xy * 0.25;

	vec4 color = texture(paint, tex_uv);
	if (cinema_part != 0) {
		color = cinema_paint(color, tex_uv, eye);
	}
	if (has_layer_mask) {
		color.a *= texture(layer_mask, face_uv).r;
	}
	if (has_parent_clip) {
		color.a *= texture(parent_clip_tex, face_uv).a;
	}
	if (fx_mask_preset_enabled) {
		float pm = 1.0;
		if (fx_mask_preset_type == 0) {
			float d = length((face_uv - 0.5) * vec2(1.0, 1.38)) * fx_mask_preset_scale;
			pm = 1.0 - smoothstep(0.45 - fx_mask_preset_feather, 0.45 + fx_mask_preset_feather, d);
		} else if (fx_mask_preset_type == 1) {
			vec2 edge = abs(face_uv - 0.5) * 2.0 * fx_mask_preset_scale;
			float box_d = max(edge.x, edge.y);
			pm = smoothstep(0.75 - fx_mask_preset_feather, 0.75 + fx_mask_preset_feather, box_d);
		} else if (fx_mask_preset_type == 2) {
			// 视角光栅扫光（复刻视频中光照扫过显露/隐藏局部图层的光栅卡效果）
			vec2 rp = rotate_2d(face_uv - 0.5, 32.0);
			float sweep_pos = clamp(rp.x * fx_mask_preset_scale + tilt_shift.x * 1.35 + tilt_shift.y * 0.65, -1.0, 1.0);
			float width = max(0.08, fx_mask_preset_feather * 1.4);
			pm = 1.0 - smoothstep(0.0, width, abs(sweep_pos));
		} else {
			vec2 cp = floor(face_uv * (10.0 * fx_mask_preset_scale));
			pm = mod(cp.x + cp.y, 2.0);
		}
		if (fx_mask_preset_invert) {
			pm = 1.0 - pm;
		}
		color.a *= clamp(pm, 0.0, 1.0);
	}
	if (fx_angle_reveal_enabled) {
		float reveal = smoothstep(fx_angle_reveal_start, max(fx_angle_reveal_start + 0.5, fx_angle_reveal_end), fx_angle_reveal_tilt);
		float weight = fx_angle_reveal_invert ? reveal : (1.0 - reveal);
		if (cinema_part == CINEMA_SMILE) {
			color.rgb = cinema_expression(tex_uv, weight);
		} else {
			color.a *= weight;
		}
	}
	float gloss_val = 0.0;
	if (fx_gloss_enabled) {
		gloss_val = eval_gloss_factor(face_uv, tilt_shift);
		if (fx_gloss_as_mask) {
			color.a *= clamp(gloss_val * fx_gloss_intensity, 0.0, 1.0);
		}
	}
	color.a *= layer_opacity;
	if (contour_strength > 0.0) {
		color = add_contour(color, tex_uv);
	}
	if (color.a < 0.003) {
		discard;
	}

	vec3 rgb = color.rgb;

	// 1. 渐变调色板 (Gradient)
	if (fx_gradient_enabled && fx_gradient_intensity > 0.0) {
		vec2 gp = rotate_2d(face_uv - 0.5, fx_gradient_angle) * fx_gradient_scale;
		float phase = 0.0;
		if (fx_gradient_mode == 0) {
			phase = gp.x + tilt_shift.x * 1.4 + tilt_shift.y * 0.8 + fx_gradient_time * fx_gradient_speed;
		} else {
			float dist = length(gp);
			float ang = atan(gp.y, gp.x) / 6.2831853;
			phase = dist * 1.25 + sin(ang * 12.566 + dist * 4.0) * 0.18 + tilt_shift.x * 1.1 + fx_gradient_time * fx_gradient_speed;
		}
		vec3 grad_col = sample_gradient(phase);
		vec3 screen_blend = 1.0 - (1.0 - rgb) * (1.0 - grad_col);
		rgb = mix(rgb, screen_blend, clamp(fx_gradient_intensity, 0.0, 1.0));
	}

	// 2. 全息网格 / 刻纹 (HoloGrid)
	if (fx_grid_enabled && fx_grid_intensity > 0.0) {
		vec2 hp = rotate_2d(face_uv - 0.5, fx_grid_angle) * fx_grid_density;
		vec2 cell = abs(fract(hp) - 0.5);
		float grid_line = smoothstep(0.46, 0.36, max(cell.x, cell.y));
		float diamond = smoothstep(0.55, 0.35, cell.x + cell.y);
		float sparkle = sin(floor(hp.x) * 12.9898 + floor(hp.y) * 78.233 + tilt_shift.x * 6.0) * 0.5 + 0.5;
		vec3 holo_col = sample_gradient(hp.x * 0.08 + tilt_shift.x * fx_grid_refraction + sparkle * 0.3);
		float mask_grid = clamp((1.0 - grid_line) * 0.65 + diamond * 0.45, 0.0, 1.0);
		rgb += holo_col * mask_grid * (0.35 + 0.65 * sparkle) * fx_grid_intensity;
	}

	// 3. 莫尔纹 (Moire)
	if (fx_moire_enabled && fx_moire_intensity > 0.0) {
		vec2 mp1 = rotate_2d(face_uv - 0.5, fx_moire_angle) * fx_moire_freq;
		vec2 mp2 = rotate_2d(face_uv - 0.5 + tilt_shift * 0.03, fx_moire_angle + 4.5) * fx_moire_freq;
		float wave = sin(mp1.x * 6.2831853) * sin(mp2.x * 6.2831853);
		float moire = smoothstep(0.15, 0.95, wave * 0.5 + 0.5);
		rgb += vec3(moire) * fx_moire_intensity * 0.45;
	}

	// 4. 光泽与光源 (Gloss：非蒙版模式下叠加扫光高光与全息色散)
	if (fx_gloss_enabled && !fx_gloss_as_mask && fx_gloss_intensity > 0.0) {
		vec3 irid = sample_gradient(gloss_val * 0.65 + tilt_shift.x * 0.85 + 0.25);
		vec3 sheen_col = mix(fx_gloss_color.rgb, irid, 0.35);
		rgb += sheen_col * gloss_val * fx_gloss_intensity;
	}

	// 简单混合模式调整
	if (blend_mode == 1) {
		rgb = min(rgb * 1.35, vec3(1.0));
	} else if (blend_mode == 3) {
		rgb = rgb * 0.85;
	}

	ALBEDO = clamp(rgb, vec3(0.0), vec3(1.0));
	ALPHA = color.a;
}
