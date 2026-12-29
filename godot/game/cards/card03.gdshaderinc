// Card03 artwork uses 960 x 1200 authoring coordinates. UV stays attached to
// the moving mesh, while the editor's ordinary print masks stay on the paper.
uniform int cinema_part = 0;
uniform vec3 cinema_weights = vec3(0.0);
uniform sampler2D cinema_matte : filter_linear, repeat_disable;
uniform sampler2D cinema_fill : source_color, filter_linear, repeat_disable;
uniform sampler2D cinema_fringe_fill : source_color, filter_linear, repeat_disable;
uniform sampler2D cinema_occlusion : source_color, filter_linear, repeat_disable;
const int CINEMA_BG = 1;
const int CINEMA_PEOPLE = 2;
const int CINEMA_LACE = 3;
const int CINEMA_TOP = 4;
const int CINEMA_SMILE = 5;
const int CINEMA_CURL = 6;
const int CINEMA_HANDS = 7;

float tip_weight(vec2 p, vec2 tip, vec2 radius) {
	return 1.0 - smoothstep(0.05, 1.0, length((p - tip) / radius));
}

// Return height (in artwork pixels) and its two derivatives. The cloth mesh
// and the per-pixel lighting use the same smooth, compact surface.
vec3 cloth_dome(vec2 p, vec2 radius, float height) {
	vec2 q = p / radius;
	float w = max(1.0 - dot(q, q), 0.0);
	return height * vec3(w*w, -4.0*w*q / radius);
}

vec3 cloth_surface(vec2 p) {
	return cloth_dome(p - vec2(616,889), vec2(165,207), 12.0)
		+ cloth_dome(p - vec2(538,847), vec2(92,88), 24.0)
		+ cloth_dome(p - vec2(687,846), vec2(98,95), 26.0);
}

vec3 cinema_vertex(vec3 position, vec2 uv, vec3 camera) {
	vec2 p = uv * vec2(960.0, 1200.0);
	float t = fx_gradient_time;
	float bend = 0.0;
	float depth = 1.0;
	float facing = clamp(camera.z / length(camera), 0.0, 1.0);
	if (cinema_part == CINEMA_BG) {
		// Keep the back plate inside the available 12.5% overscan, even edge-on.
		depth = smoothstep(0.37, 0.91, facing);
		depth = min(depth, 0.077 / max(0.001, length(camera.xy) / length(camera) * abs(depth_placement.y)));
	} else if (cinema_part == CINEMA_TOP || cinema_part == CINEMA_LACE) {
		float relief = cloth_surface(p).x * smoothstep(0.55,0.9,facing) / 1200.0;
		position.xy *= 1.0 - 0.72 * relief;
		position.z += relief;
	} else if (cinema_part == CINEMA_PEOPLE) {
		// Each cluster has a fixed root and a different response to the same breeze.
		float wave = sin(t * 1.83 - p.y * 0.009) + 0.24 * sin(t * 3.12 + p.x * 0.023);
		bend = wave * (3.4 * tip_weight(p, vec2(88,405), vec2(116,178))
			+ 2.3 * tip_weight(p, vec2(52,602), vec2(107,90))
			+ 1.5 * tip_weight(p, vec2(320,138), vec2(211,84)));
		// End the wind on the last grid row above the shoulder. Keep the
		// roots by the ear and the two sides of the neck stationary.
		float tips = 2.7 * tip_weight(p, vec2(811,638), vec2(132,86))
			* smoothstep(728.0,770.0,p.x) * smoothstep(553.0,603.0,p.y);
		tips += 1.1 * tip_weight(p, vec2(600,617), vec2(37,47))
			* (1.0-smoothstep(610.0,630.0,p.x)) * smoothstep(580.0,606.0,p.y);
		tips += 1.8 * tip_weight(p, vec2(929,534), vec2(62,130)) * smoothstep(864.0,904.0,p.x);
		bend += (sin(t * 2.18 + p.x * 0.021) + 0.18 * wave) * tips
			* (1.0-smoothstep(630.0,660.0,p.y));
	} else if (cinema_part == CINEMA_CURL || cinema_part == CINEMA_HANDS) {
		// Keep the elbows on the bottom edge and the ticket in front of the torso.
		depth = smoothstep(0.62, 0.96, facing);
		if (cinema_part == CINEMA_CURL) {
			// The right lock stays attached through the outside corner of the eye.
			bool right_lock = p.x > 600.0;
			float free_end = right_lock ? smoothstep(450.0, 672.0, p.y) : smoothstep(253.0, 646.0, p.y);
			depth *= free_end;
			float phase = right_lock ? 0.53 : 0.0;
			bend = free_end * (3.2 * sin(t * 1.86 - p.y * 0.012 + phase) + 0.7 * sin(t * 3.1));
		} else {
			depth = smoothstep(0.54, 0.90, facing) * (1.0 - smoothstep(972.0, 1194.0, p.y));
			depth = min(depth, 0.040 / max(0.001, length(camera.xy) / length(camera) * abs(depth_placement.y)));
		}
	}
	position.xy *= mix(1.0, depth_placement.x, depth);
	position.z += depth_placement.y * depth;
	float wind = min(5.2 * cinema_weights.y, 7.5);
	position += vec3(1.0, 0.32, 0.48) * (wind * bend / 1200.0);
	return position;
}

vec3 neon_film(vec3 base, vec2 uv, vec2 view) {
	float shift = dot(view, vec2(1.3, -0.56));
	float u = uv.x + uv.y * 0.43 + shift + 0.028 * sin(fx_gradient_time * 0.88);
	float stripe = abs(fract(u * 2.25) - 0.5);
	float ray = exp(-stripe * 5.5) + 0.65 * exp(-stripe * 92.0);
	float grooves = 0.5 + 0.5 * sin(u * 533.0);
	vec3 hue = 0.5 + 0.5 * cos(13.0*u + vec3(0.0,2.4,4.2));
	hue.b = max(hue.b, 0.52);
	float sheen = 0.78 + 0.40 * smoothstep(0.0, 0.24, length(view));
	float amount = sheen * cinema_weights.x;
	vec3 dyed = base * mix(vec3(1.0), 0.38 + hue * 0.62, min(1.0,amount));
	vec3 light = hue * (ray + 0.16 * grooves + 0.21) * amount;
	return 1.0 - (1.0 - dyed) * exp(-light);
}

vec3 shade_cloth(vec3 color, vec2 uv, vec3 camera) {
	vec3 surface = cloth_surface(uv * vec2(960,1200));
	// Increase the shading slope only. Keep both garment silhouettes registered.
	vec3 n = normalize(vec3(-surface.y, surface.z, 0.74));
	vec3 light = normalize(vec3(-0.42,0.70,0.86) + normalize(camera) * 0.72);
	float diffuse = dot(n,light) - light.z;
	float rim = pow(max(0.0, dot(n,normalize(light + normalize(camera)))),14.0);
	float shade = max(0.48, 1.0 + 0.82*diffuse);
	return color * shade + vec3(0.13,0.105,0.15) * rim * smoothstep(1.0,14.0,surface.x);
}

// Bring corresponding brows, lids, irises and lips to an intermediate
// position before fading. This avoids showing two sets of eyes at half tilt.
vec3 cinema_expression(vec2 uv, float progress) {
	vec2 size = vec2(960,1200);
	vec2 p = uv * size;
	// Anchor the lower lids while the upper lids close over the irises.
	float left = smoothstep(560.0,577.0,p.x) * (1.0-smoothstep(621.0,644.0,p.x));
	float right = smoothstep(668.0,689.0,p.x) * (1.0-smoothstep(746.0,770.0,p.x));
	float upper = smoothstep(317.0,342.0+progress*18.0,p.y);
	float brow_l = smoothstep(578.0,630.0,p.x) * 29.0;
	float brow_r = 26.0 - 24.0*smoothstep(680.0,754.0,p.x);
	float lid_l = mix(brow_l,19.0,smoothstep(343.0,383.0,p.y-progress*19.0));
	float lid_r = mix(brow_r,20.0,smoothstep(348.0,394.0,p.y-progress*20.0));
	float eye_l = 1.0-smoothstep(382.0+19.0*progress,448.0,p.y);
	float eye_r = 1.0-smoothstep(400.0+20.0*progress,464.0,p.y);
	vec2 motion = vec2(0.0, upper*(left*lid_l*eye_l + right*lid_r*eye_r));
	motion.x += 4.0 * tip_weight(p,vec2(608,424),vec2(34,33));
	motion.x += 12.0 * tip_weight(p,vec2(715,437),vec2(44,32));
	float x = clamp((p.x - 631.0 - 9.0*progress)/24.0,-1.0,1.0);
	float lips = (1.0-smoothstep(22.0,39.0,abs(p.y-522.0))) * (1.0-smoothstep(26.0,43.0,abs(p.x-636.0)));
	motion += lips * vec2(9.0,18.0 - 23.0*x*x - 4.0*x);
	vec3 before = texture(cinema_fill,uv - motion*progress/size).rgb;
	vec3 after = texture(paint,uv + motion*(1.0-progress)/size).rgb;
	return mix(before,after,smoothstep(0.0,1.0,progress));
}

vec3 lace_film(vec3 base, vec2 uv, vec2 view) {
	// Restrict glints to indigo textile. Follow the illustrated embroidery
	// and modulate the stitch rows with a narrow, direction-dependent highlight.
	float fabric = smoothstep(0.008, 0.046, base.b - base.r) * smoothstep(0.645, 0.682, uv.y);
	fabric *= (1.0 - smoothstep(0.782, 0.794, uv.y)) * smoothstep(0.505, 0.523, uv.x);
	float stitch = smoothstep(0.045, 0.22, base.b);
	vec2 q = (uv - vec2(0.65,0.735)) * vec2(0.8,1.0);
	q.x = abs(q.x) - 0.071;
	float arc = length(q * vec2(0.94,1.12));
	float phase = dot(view, vec2(1.0,0.46));
	float sweep = exp(-pow(abs((arc - 0.068 + 0.047 * sin(phase * 6.0)) * 38.0), 2.0));
	float thread = 0.5 + 0.5 * sin(uv.x * 830.0 + uv.y * 680.0 + sin(arc * 180.0) * 2.6);
	vec3 silk = mix(vec3(0.26,0.68,1.0), vec3(1.0,0.42,0.78), 0.5 + 0.5 * sin(arc * 55.0 + phase * 6.0));
	// Keep the navy base dark while the embroidered threads catch the light.
	float glint = (0.048 + stitch * (0.34 + 0.82 * thread)) * (0.50 + sweep);
	return base + (1.0 - base) * silk * fabric * glint * cinema_weights.z;
}

// Register the two source plates to the same opening in the jacket. Each
// side is anchored independently so that neither sleeve carries the lapel.
vec2 jacket_uv(vec2 uv) {
	vec2 size = vec2(960,1200);
	vec2 p = uv * size;
	float lower = smoothstep(909.0,996.0,p.y);
	float hem = smoothstep(995.0,1200.0,p.y);
	float left = mix(473.0,514.0,hem);
	float right = mix(694.0,630.0,hem);
	float x = mix(473.0,746.0,clamp((p.x-left)/(right-left),0.0,1.0));
	if (p.x < left) {
		x = mix(402.0,473.0,clamp((p.x-335.0)/(left-335.0),0.0,1.0));
	} else if (p.x > right) {
		x = mix(746.0,868.0,clamp((p.x-right)/(868.0-right),0.0,1.0));
	}
	return vec2(mix(p.x,x,lower),p.y) / size;
}

vec4 cinema_paint(vec4 color, vec2 uv, vec3 camera) {
	vec2 view = camera.xy / length(camera);
	if (cinema_part == CINEMA_BG) {
		// Use the uninterrupted marquee across the entire overscan area.
		vec2 source = (uv - 0.5) * 1.25 + 0.5;
		vec2 bg = (source - 0.5) * 0.90 + 0.5;
		// Bloom the distant vertical tube instead of resolving the sign lettering.
		float tube = smoothstep(0.874,0.895,bg.x) * (1.0 - smoothstep(0.935,0.961,bg.x));
		bg.x = mix(bg.x, 0.877 + 0.002 * sin(bg.y * 12.0), tube);
		color.rgb = texture(paint, bg).rgb + vec3(0.03,0.22,0.25) * tube;
		color.rgb = neon_film(color.rgb, source, view);
	} else {
		vec4 matte = texture(cinema_matte, uv);
		color.a *= matte.a;
		if (cinema_part == CINEMA_PEOPLE || cinema_part == CINEMA_TOP) {
			vec3 fill = texture(cinema_fill, jacket_uv(uv)).rgb;
			float hole;
			if (uv.y < 0.60) {
				// Replace the complete footprint, including the old antialiased
				// contour and the holes between strands. The matte moves separately.
				vec2 p = uv * vec2(960.0,1200.0);
				float braid = 370.0 - 65.0*smoothstep(308.0,421.0,p.y);
				vec2 edge = min(p-vec2(braid,176),vec2(526,704)-p);
				hole = smoothstep(0.0,10.0,min(edge.x,edge.y));
				// The repair plate's brown skin has more red than the original.
				// Match in linear space, leaving ink and dark hair untouched.
				float skin = smoothstep(0.12,0.36,fill.r) * (1.0-smoothstep(0.24,0.44,fill.g));
				fill *= mix(vec3(1.0),vec3(0.78,1.0,1.05),skin);
			} else {
				hole = texture(cinema_occlusion,uv).a;
				if (cinema_part == CINEMA_TOP) {
					hole = max(hole,smoothstep(0.60,0.66,uv.y));
				}
			}
			color.rgb = mix(color.rgb,fill,hole);
			if (cinema_part == CINEMA_PEOPLE) {
				vec2 patch_uv = (uv * vec2(960,1200) - vec2(668,448)) / vec2(160,240);
				vec4 fringe_fill = texture(cinema_fringe_fill, patch_uv);
				color.rgb = mix(color.rgb, fringe_fill.rgb, fringe_fill.a);
			}
		} else if (cinema_part == CINEMA_LACE) {
			// Both wardrobe plates use the same 960 x 1200 canvas.
			vec3 cloth = color.rgb;
			// The revealed artwork comes from one editable image. Only the
			// outer edges expose the stationary shoulders underneath.
			color.rgb = lace_film(cloth,uv,view);
			// Keep the original jacket and its ink contour in front of the
			// alternate plate, including the area uncovered by the moving hands.
			vec2 coat_uv = jacket_uv(uv);
			vec2 p = coat_uv * vec2(960,1200);
			vec3 jacket = texture(cinema_occlusion,coat_uv).rgb;
			// Only test the lapels for dark ink. The top's own neckline and
			// shoulder straps must disappear with the rest of the knit.
			float left = (1.0-smoothstep(483.0,491.0,p.x))*smoothstep(760.0,779.0,p.y);
			float right = smoothstep(738.0,747.0,p.x)*smoothstep(922.0,937.0,p.y);
			float seam = max(left,right)*(1.0-smoothstep(0.04,0.34,jacket.r));
			float zipper = (1.0-smoothstep(473.0,476.0,p.x))*smoothstep(985.0,1004.0,p.y);
			color.rgb = mix(color.rgb,jacket,max(seam,zipper));
			// Share the small exposed strip under the left curl all the way
			// to the jacket. Stop before the knit edging and the loose strap.
			float arm_edge = 510.0 - 22.0*smoothstep(771.0,829.0,p.y);
			float arm = (1.0-smoothstep(arm_edge-10.0,arm_edge,p.x))
				* (1.0-smoothstep(815.0,830.0,p.y));
			float coat = smoothstep(720.0,792.0,p.y);
			color.rgb = mix(color.rgb,jacket,arm*coat);
			color.a *= 1.0-arm*(1.0-coat);
			// Leave the neck contour on the people layer above the reveal.
			float neck = smoothstep(584.0,607.0,p.x)*(1.0-smoothstep(695.0,721.0,p.x));
			color.a *= 1.0-neck*(1.0-smoothstep(722.0,755.0,p.y));
		} else if (cinema_part == CINEMA_CURL) {
			// Keep skin in gaps of the curl on the stationary cheek plane.
			if (uv.x > 0.625) {
				color.a *= 1.0 - smoothstep(0.02,0.15,max(color.r, color.b));
			} else {
				float skin = smoothstep(0.09,0.32,color.r) * (1.0-smoothstep(0.40,0.61,color.g/max(0.001,color.r)));
				color.a *= 1.0-skin;
			}
			if (uv.y >= 0.60) { color.a = 0.0; }
		}
		if (cinema_part == CINEMA_TOP || cinema_part == CINEMA_LACE) {
			if (cinema_part == CINEMA_TOP) {
				vec2 p = uv * vec2(960.0,1200.0);
				float crease_x = 628.0 - (p.y-775.0)*1.2;
				float anchor = (1.0-smoothstep(9.0,23.0,abs(p.x-crease_x)))
					* smoothstep(759.0,772.0,p.y)*(1.0-smoothstep(793.0,798.0,p.y));
				color.rgb = mix(color.rgb,texture(paint,uv).rgb,anchor);
			}
			color.rgb = shade_cloth(color.rgb,uv,camera);
		}
	}
	return color;
}
