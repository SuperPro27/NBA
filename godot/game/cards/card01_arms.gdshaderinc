// Grid coordinates match the full 960 x 1200 illustration. Keep the
// shoulders sewn to the body and taper the fingers at the earring.
vec3 arm_vertex(vec3 pos, vec2 uv, vec3 camera) {
	vec2 p = uv * vec2(960.0, 1200.0);
	float depth;
	if (p.x < 710.0 && (p.x < 635.0 || p.y < 740.0)) {
		float upper_arm = smoothstep(699.0, 890.0, p.y);
		float forearm = smoothstep(449.0, 523.0, p.x);
		float palm = 1.0 - smoothstep(553.0, 644.0, p.x);
		depth = mix(0.015 * upper_arm, 0.007 * palm + 0.008 * upper_arm, forearm);
	} else if (p.y < 790.0) {
		depth = 0.008 * smoothstep(692.0, 763.0, p.y) * (1.0 - smoothstep(836.0, 872.0, p.x));
	} else {
		depth = 0.013 * smoothstep(807.0, 967.0, p.y) * (1.0 - smoothstep(990.0, 1045.0, p.y));
	}
	depth *= smoothstep(0.55, 0.84, camera.z / length(camera));
	pos.xy *= 1.0 - 0.72 * depth;
	pos.z += depth;
	return pos;
}
