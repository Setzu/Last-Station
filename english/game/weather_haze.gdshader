shader_type canvas_item;
render_mode unshaded;
uniform sampler2D clouds : repeat_enable, filter_linear;
uniform float wind = 0.0;
uniform float elapsed = 0.0;
uniform float intensity = 0.0;
uniform int mode = 0;
uniform float night = 0.0;
uniform vec2 tunnel_bounds = vec2(-2000.0);

void fragment() {
	vec2 uv = UV;
	if (uv.x * 1280.0 >= tunnel_bounds.x && uv.x * 1280.0 <= tunnel_bounds.y) {
		discard;
	}
	float ground = smoothstep(0.39, 0.95, uv.y);
	float storm = mode == 2 ? 1.0 : 0.0;
	vec2 flow = vec2(wind * (0.13 + storm * 0.29), 0.01 * elapsed);
	vec2 coord = uv * vec2(1.35, 1.8 + storm * 2.3);
	float broad = texture(clouds, coord + flow).r;
	float fine = texture(clouds, coord * 2.1 + flow * 1.63 + vec2(0.0, broad * 0.27)).r;
	float fog = smoothstep(0.24, 0.78, broad * 0.7 + fine * 0.3);
	vec3 tint = vec3(0.16, 0.25, 0.36);
	float amount = 0.15 + fog * 0.2 + 0.12 * (1.0 - ground);
	if (mode == 1) {
		tint = mix(vec3(0.52,0.66,0.78),vec3(0.87,0.95,1.0),fog);
		amount = 0.08 + fog * (0.29 + 0.19 * ground);
	} else if (mode == 2) {
		tint = mix(vec3(0.55,0.25,0.09),vec3(1.0,0.73,0.33),fog);
		amount = 0.22 + fog * (0.36 + ground * 0.32);
	} else if (mode == 3) {
		tint = vec3(0.075,0.12,0.21);
		amount += 0.15;
	}
	float overcast = 1.0 - smoothstep(0.16, 0.44, uv.y);
	if (mode == 0 || mode == 3) {
		tint = mix(tint, vec3(0.095, 0.145, 0.22) + vec3(0.19, 0.22, 0.24) * fog, overcast);
		amount = mix(amount, 0.85 + 0.13 * fog, overcast * (1.0 - night * 0.34));
	} else {
		amount = mix(amount, 0.55 + fog * 0.37, overcast * 0.8);
	}
	// Garder les silhouettes du convoi lisibles.
	amount *= 0.72 + 0.28 * smoothstep(0.0,0.17,abs(uv.y - 0.49));
	COLOR = vec4(tint * (1.0 - night * 0.64), intensity * amount);
}

