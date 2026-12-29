shader_type canvas_item;
render_mode unshaded;

uniform vec4 ink_left : source_color = vec4(0.94, 0.98, 1.0, 1.0);
uniform vec4 ink_right : source_color = vec4(0.61, 0.85, 0.95, 1.0);
uniform vec2 ink_bounds = vec2(0.0, 1.0);

varying float label_x;

void vertex() {
	label_x = VERTEX.x;
}

void fragment() {
	COLOR.rgb = mix(ink_left.rgb, ink_right.rgb, smoothstep(ink_bounds.x, ink_bounds.y, label_x));
}
