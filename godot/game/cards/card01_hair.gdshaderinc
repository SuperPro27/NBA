uniform sampler2D hair_underpaint : source_color, filter_linear, repeat_disable;
uniform sampler2D forelock_texture : source_color, filter_linear, repeat_disable;

vec3 hair_fill(vec3 base, vec2 uv) {
	vec2 p = uv * vec2(960.0,1200.0);
	// Restore the ink of the two flyaways where the source curtain cuts them off.
	if (p.x < 132.0 && p.y > 422.0 && p.y < 654.0) {
		float edge = 1.0-smoothstep(96.0,132.0,p.x);
		vec3 strand = mix(vec3(0.054,0.008,0.018),vec3(0.108,0.018,0.028),
			0.5+0.5*sin(p.y*0.09));
		base = mix(base,strand,edge);
	}
	vec4 fill = texture(hair_underpaint, (p-vec2(0,352)) / vec2(776,720));
	// The blush fades toward the ear. Match the unshaded cheek on the
	// far side of the lock without touching the lash or the jaw line.
	if (p.x > 640.0 && p.y > 461.0 && p.y < 511.0) {
		float cheek = smoothstep(640.0,656.0,p.x)*smoothstep(461.0,470.0,p.y)
			*(1.0-smoothstep(500.0,511.0,p.y));
		fill.rgb = mix(fill.rgb,vec3(0.745,0.418,0.342),cheek);
	}
	if (p.y > 700.0) {
		float seam = 99.0 + (p.y - 730.0) * 0.047;
		seam += 4.0*smoothstep(766.0,784.0,p.y);
		fill.a *= 1.0-smoothstep(seam+1.5,seam+6.5,p.x);
	}
	return mix(base, fill.rgb, fill.a);
}

vec3 hair_vertex(vec3 pos, vec2 uv, float t, float strength) {
	vec2 p = uv * vec2(960.0,1200.0);
	// Wind reaches the longer locks first. Each root stays attached at the overlap.
	float wave = sin(t*1.83 - p.y*0.011) + 0.25*sin(t*3.12 + p.x*0.016);
	vec2 bend;
	if (p.x < 305.0) {
		if (p.y < 390.0) {
			float tip = 1.0-smoothstep(173.0,237.0,p.x);
			tip = max(tip, 1.0-smoothstep(233.0,278.0,p.y));
			bend = vec2(9.5,18.0)*tip;
		} else {
			bend = vec2(10.0,17.0)*(1.0-smoothstep(102.0,151.0,p.x));
		}
	} else if (p.x < 580.0) {
		bend = vec2(10.5,2.0)*smoothstep(395.0,440.0,p.y);
	} else if (p.x < 804.0) {
		bend = vec2(17.0,4.0)*smoothstep(608.0,662.0,p.y);
	} else {
		bend = vec2(14.0,6.0)*smoothstep(538.0,590.0,p.y);
	}
	return pos + vec3(bend, 0.0) * (wave * strength / 1200.0);
}

vec3 forelock_vertex(vec3 pos, vec2 uv, float t) {
	vec2 p = uv * vec2(960.0,1200.0);
	// A travelling bend, pinned at the temple. Rotation lifts the end as
	// the strand swings outward instead of stretching it across the cheek.
	float drop = clamp((p.y-360.0)/188.0,0.0,1.0);
	float free_end = drop*drop*(3.0-2.0*drop);
	float wave = sin(1.83*t-1.42*drop+0.38) + 0.23*sin(3.12*t-2.14*drop);
	float angle = 0.144*wave*smoothstep(0.0,0.76,drop);
	vec2 arm = p-vec2(630.0,360.0);
	float cs = cos(angle), sn = sin(angle);
	vec2 offset = vec2((cs-1.0)*arm.x+sn*arm.y, sn*arm.x+(1.0-cs)*arm.y);
	float z = free_end*(0.007+0.002*wave);
	return vec3(pos.xy*(1.0-0.72*z)+offset/1200.0, pos.z+z);
}

vec4 forelock_paint(vec2 uv) {
	return texture(forelock_texture, (uv*vec2(960,1200)-vec2(608,336))/vec2(96,224));
}
