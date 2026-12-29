shader_type canvas_item;
render_mode unshaded;

// Only shade the cyan surface of the button. Text and the soft shadow keep their ink.
uniform bool dark_theme = false;
uniform bool item_confirmation = false;
void fragment() {
	if (COLOR.r < 0.46 && COLOR.g > 0.51 && COLOR.b > 0.56) {
		float travel = cos(TIME * 3.14);
		float phase = smoothstep(-0.16, 1.16, 0.5 + (UV.x - 0.5) * travel);
		vec3 start = dark_theme ? vec3(0.085, 0.54, 0.77) : vec3(0.38, 0.82, 1.0);
		vec3 end = dark_theme ? vec3(0.04, 0.72, 0.73) : vec3(0.18, 0.91, 0.94);
		if (item_confirmation && !dark_theme) {
			start = vec3(0.57, 0.76, 0.99);
			end = vec3(0.41, 0.84, 0.99);
			phase = UV.x;
		}
		COLOR.rgb = mix(start, end, phase) * min(1.0, COLOR.g / (dark_theme ? 0.62 : 0.86));
	}
}
