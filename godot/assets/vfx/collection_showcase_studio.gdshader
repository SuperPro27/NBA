shader_type canvas_item;
render_mode unshaded;

// Out-of-focus window, reflection and stone ledge behind the acrylic stand.
uniform vec3 tint : source_color = vec3(0.32,0.58,0.7);
uniform float horizon = 0.686;
uniform bool thumbnail = false;
uniform float dark = 0.0;

float grain(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(grain(i), grain(i + vec2(1,0)), f.x),
		mix(grain(i + vec2(0,1)),grain(i+vec2(1,1)),f.x),f.y);
}

float band(float p, float edge, float softness) {
	return 1.0 - smoothstep(edge, edge + softness, abs(p));
}

void fragment() {
	vec2 uv = UV;
	float x = uv.x;
	float y = uv.y - horizon + 0.686;
	vec3 shade = vec3(0.09,0.13,0.17);
	vec3 sky = vec3(0.82,0.9,0.95);
	float window = smoothstep(0.28,0.54,y) + 0.54 * smoothstep(0.09,0.38,y);
	vec3 room = mix(shade, sky, clamp(0.10 + 0.64 * x + 0.57 * window, 0.0, 1.0));
	float mullion = max(band(y - 0.10 + 0.035*x, 0.005, 0.036),
		max(band(x - 0.08 - 0.13*y,0.012,0.052), band(x-0.94,0.008,0.024)));
	room = mix(room, shade, mullion * 0.92);
	room = mix(room, shade, 0.74 * smoothstep(0.08,0.23,0.34 - x - 0.5*y));
	float green = noise(uv*vec2(15,33)) * 0.60 + noise(uv*vec2(34,74)) * 0.40;
	vec3 leaves = mix(vec3(0.06,0.19,0.11),vec3(0.72,0.93,0.38),green);
	room = mix(room, leaves, smoothstep(0.43,0.58, y + green*0.13) * (0.43+green*0.57));
	room *= 1.0 - 0.63 * smoothstep(0.48,0.68,y);
	float cap = smoothstep(0.682,0.688,y);
	float cloud = noise(uv*vec2(9,20)) + 0.25 * noise(uv*vec2(29,62));
	float veins = noise(vec2(x*21.0, y*35.0 + 2.3*cloud));
	float marble = 0.72 + cloud*0.22 - band(veins,0.1,0.30)*0.17;
	vec3 stone = vec3(marble) * vec3(0.94,0.98,1.0);
	stone *= 1.0 - 0.36*smoothstep(0.782,0.805,y);
	stone *= 1.0 - 0.45 * band(y-0.765,0.001,0.035)*band(x-0.5,0.31,0.21);
	room = mix(room,stone,cap);
	vec3 floor_color = shade * (0.26 + 0.99*smoothstep(0.854,1.08,y));
	floor_color += 0.13 * band(x-0.45,0.025,0.2) * smoothstep(0.92,1.08,y);
	room = mix(room,floor_color,smoothstep(0.85,0.855,y));
	room *= mix(vec3(1.0),tint,0.21);
	room *= 1.0 - dark*0.37;
	room += vec3((grain(FRAGCOORD.xy) - 0.5) * 0.012);
	float mask = 1.0;
	if (thumbnail) {
		vec2 corner = max(abs((uv - 0.5) * vec2(1.0,1.75)) - vec2(0.43,0.805),vec2(0.0));
		mask = 1.0 - smoothstep(0.066,0.073,length(corner));
	}
	COLOR = vec4(room, mask);
}
