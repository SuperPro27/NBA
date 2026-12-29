shader_type canvas_item;
render_mode unshaded;

// 1216 x 2688 recording. The inset stays fixed while a diagonal glint
// travels along the colored rim after the card turns over.
uniform float reached : hint_range(0,1) = 0.0;
uniform float sweep : hint_range(0,1) = 0.0;
uniform bool dark = false;

float rounded(vec2 p, vec2 half_size, float r) {
	vec2 d = abs(p) - half_size + r;
	return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - r;
}

float triangle(vec2 p, vec2 a, vec2 b, vec2 c) {
	vec2 ab = b-a;
	vec2 bc = c-b;
	vec2 ca = a-c;
	vec3 d = vec3(dot(p-a, vec2(-ab.y,ab.x))/length(ab),
			dot(p-b, vec2(-bc.y,bc.x))/length(bc),
			dot(p-c, vec2(-ca.y,ca.x))/length(ca));
	return smoothstep(-1.5,1.5,min(d.x,min(d.y,d.z)));
}

void fragment() {
	vec2 bounds = vec2(1088.0,1776.0);
	vec2 p = UV*bounds;
	vec2 center = p - 0.5*bounds;
	float outer = rounded(center,0.5*bounds,76.0);
	float inner = rounded(center,0.5*bounds-64.0,38.0);
	vec3 muted = dark ? vec3(0.27,0.37,0.48) : vec3(0.92,0.95,0.98);
	vec3 rim = mix(vec3(0.0,0.81,0.68), vec3(0.0,0.71,0.85), UV.y);
	rim = mix(muted, rim, reached);
	float diagonal = dot(UV, vec2(0.42,0.79)) - mix(-0.28,1.51,sweep);
	rim = mix(rim,vec3(1.0),reached*0.96*(1.0-smoothstep(0.0,0.26,abs(diagonal))));
	vec2 uv = p - vec2(64.0, 358.0);
	uv.x += mod(floor((uv.y+8.0)/275.0),2.0)*138.0;
	vec2 q = mod(uv+vec2(54.0,8.0),vec2(276.0,275.0));
	float bolt = max(triangle(q,vec2(110,3),vec2(81,99),vec2(18,126)),
		triangle(q,vec2(19,126),vec2(164,68),vec2(83,126)));
	bolt = max(bolt,triangle(q,vec2(164,68),vec2(58,224),vec2(92,106)));
	vec3 paper = dark ? vec3(0.28,0.25,0.19) : vec3(1.0,0.922,0.596);
	vec3 ink = dark ? vec3(0.50,0.39,0.19) : vec3(1.0,0.84,0.008);
	vec3 fill = mix(paper,ink,bolt);
	fill = mix(fill, dark ? vec3(0.14,0.20,0.27) : vec3(0.921,0.946,0.964),0.93*step(uv.y,0.0));
	fill *= 1.0 - 0.068 * exp(-max(uv.y,0.0)/30.0)*step(0.0,uv.y);
	vec4 source = COLOR;
	COLOR = vec4(mix(fill, rim, smoothstep(-1.5,1.5,inner)),1.0-smoothstep(-1.5,1.5,outer))*source;
}
