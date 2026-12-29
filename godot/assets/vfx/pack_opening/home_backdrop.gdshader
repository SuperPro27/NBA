shader_type canvas_item;
render_mode unshaded;

uniform float view_aspect = 0.46;
uniform float nav_start = 0.9423;
uniform bool dark_theme = false;

void fragment() {
	vec2 uv = UV;
	float seam = uv.y - 0.3257 + (uv.x - 0.5) * min(view_aspect, 0.65) * 0.140;
	vec3 left = dark_theme ? vec3(0.21, 0.20, 0.40) : vec3(0.688, 0.635, 0.973);
	vec3 right = dark_theme ? vec3(0.37, 0.24, 0.49) : vec3(0.896, 0.739, 0.998);
	vec3 sky = mix(left, right, clamp(uv.x + uv.y * 0.064, 0.0, 1.0));
	sky -= vec3(0.035, 0.059, 0.046) * smoothstep(-0.022, 0.0, seam);
	vec3 paper = dark_theme ? vec3(0.13, 0.18, 0.245) : vec3(0.946, 0.949, 0.966);
	vec3 cool = dark_theme ? vec3(0.105, 0.154, 0.20) : vec3(0.896, 0.922, 0.947);
	paper = mix(paper, cool, smoothstep(0.50, 1.00, uv.y));
	vec2 delta = (uv - vec2(0.50, 0.60)) * vec2(view_aspect, 0.8);
	paper += (1.0 - smoothstep(0.06, 0.35, length(delta))) * (dark_theme ? 0.055 : 0.022);
	vec3 nav = dark_theme ? vec3(0.11, 0.16, 0.215) : vec3(0.890, 0.930, 0.962);
	paper = mix(paper, nav, smoothstep(nav_start - 0.001, nav_start, uv.y));
	COLOR = vec4(mix(sky, paper, smoothstep(-0.00045, 0.00045, seam)), 1.0);
}
