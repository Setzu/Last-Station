shader_type canvas_item;
render_mode unshaded;
uniform float row;
uniform vec4 tint : source_color;
void fragment() {
	// Les deux bords échantillonnent la même portion du sol au raccord.
	float phase = UV.x * TAU;
	float u = UV.x * 3.0 + 0.07 * sin(phase) + 0.025 * sin(phase * 2.0);
	float v = 0.5 + (UV.y - 0.5) * 0.76 + 0.07 * sin(phase * 4.0 + UV.y);
	vec2 p = vec2(fract(u) * 0.88, (row + v) / 7.0);
	vec3 ground = texture(TEXTURE, p).rgb;
	if (p.x < 0.12) {
		ground = mix(texture(TEXTURE, p + vec2(0.88, 0.0)).rgb, ground, smoothstep(0.0, 0.12, p.x));
	}
	float shadow = 0.73 + 0.27 * smoothstep(0.04, 0.29, UV.y);
	COLOR.rgb = mix(ground, tint.rgb, 0.12) * shadow * (1.0 - 0.23 * smoothstep(0.45, 1.0, UV.y));
}
