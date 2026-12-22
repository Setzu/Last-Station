shader_type canvas_item;

uniform float desaturate : hint_range(0.0, 1.0) = 0.0;
uniform float brightness : hint_range(0.0, 2.0) = 1.0;
uniform float edge_softness : hint_range(0.002, 0.08) = 0.025;
uniform float circle_radius : hint_range(0.1, 0.5) = 0.49;

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered);
	float mask = 1.0 - smoothstep(circle_radius - edge_softness, circle_radius, dist);
	vec4 tex = texture(TEXTURE, UV);
	float lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	vec3 col = mix(tex.rgb, vec3(lum) * 0.72, desaturate);
	col *= brightness;
	COLOR = vec4(col, tex.a * mask * COLOR.a);
}
