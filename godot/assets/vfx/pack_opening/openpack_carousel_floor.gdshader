shader_type canvas_item;
render_mode unshaded;

uniform vec2 fade_band = vec2(0.70, 0.83);

void fragment() {
	COLOR.a *= 1.0 - smoothstep(fade_band.x, fade_band.y, UV.y);
}
