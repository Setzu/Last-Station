shader_type canvas_item;
uniform float side;
uniform bool unlocked;
varying vec2 coord;
void vertex() {
	coord = VERTEX / side - vec2(0.5);
}
void fragment() {
	vec3 ink = COLOR.rgb;
	if (!unlocked) {
		float grey = dot(ink, vec3(0.3, 0.59, 0.11));
		ink = mix(ink, vec3(grey), 0.47) * 0.84;
	}
	float alpha = 1.0 - smoothstep(0.481, 0.495, length(coord));
	COLOR = vec4(ink, COLOR.a * alpha);
}
