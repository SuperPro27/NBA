shader_type canvas_item;
render_mode unshaded;

uniform float progress : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	// The warm outer rim dissipates first. The cool inner wave expands
	// from ~60 to ~130 design units as its edge softens.
	float radius = length(UV - vec2(0.5));
	float expansion = 1.0 - exp(-2.2 * progress);
	float wave = 0.163 + 0.217 * expansion;
	float rim = wave + 0.098 - 0.036 * expansion;
	float width = mix(0.096, 0.134, expansion);
	float cool = (1.0 - smoothstep(0.0, width, abs(radius - wave)))
		* (0.12 + 0.07 * smoothstep(0.0, 0.33, progress))
		* (1.0 - smoothstep(0.34, 1.0, progress));
	float warm = (1.0 - smoothstep(0.0, 0.059, abs(radius - rim)))
		* 0.46 * (1.0 - smoothstep(0.0, 0.39, progress));
	vec3 color = mix(vec3(0.58, 0.9, 1.0), vec3(1.0, 0.94, 0.63), warm / max(0.0001, warm + cool));
	COLOR = vec4(color, warm + cool);
}
