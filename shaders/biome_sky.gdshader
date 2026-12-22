shader_type canvas_item;
render_mode unshaded;
uniform vec4 zenith : source_color;
uniform vec4 horizon : source_color;
uniform vec4 earth : source_color;
void fragment() {
	float y = UV.y * 575.0;
	vec3 c = mix(zenith.rgb, horizon.rgb, smoothstep(-30.0, 204.0, y));
	c = mix(c, earth.rgb, smoothstep(147.0, 246.0, y));
	vec2 p = floor(UV * vec2(1280.0,575.0));
	vec3 seed = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	seed += dot(seed, seed.yzx + 33.33);
	float grain = fract((seed.x + seed.y) * seed.z);
	COLOR = vec4(c + (grain - 0.5) * 0.065, 1.0);
}
