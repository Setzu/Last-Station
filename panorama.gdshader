shader_type canvas_item;
render_mode unshaded;
uniform float bottom;
uniform float width;
uniform int depth;
uniform int biome;
varying float side;
uniform float fade;
uniform float haze;
uniform vec4 tint : source_color;
varying float height;
void vertex() {
	height = VERTEX.y;
	side = VERTEX.x;
}
void fragment() {
	COLOR.rgb = mix(COLOR.rgb, tint.rgb, haze);
	// Les bords se recouvrent dans un creux irrégulier plutôt que sur
	// une ligne verticale. Le relief reste solidaire de la texture.
	float border = min(side, width - side);
	float ripple = sin(side * 0.075) * 3.2 + sin(side * 0.21) * 1.5 + sin(side * 0.87);
	float slope = depth == 0 ? 0.67 : (depth == 1 ? 1.25 : 1.5);
	if (biome == 3 && depth < 3) {
		slope = 0.87;
		ripple *= 1.9;
	}
	float valley = bottom - (depth == 4 ? 0.0 : 19.0) - slope * border + ripple;
	if (depth != 2 || biome != 4) {
		COLOR.a *= smoothstep(valley - 2.0, valley + 2.0, height);
	}
	COLOR.a *= smoothstep(0.0, 45.0, border);
	if (depth == 4) {
		// Détourer les interstices entre les branches et les rochers.
		float light = dot(COLOR.rgb, vec3(0.36, 0.49, 0.15));
		float cutoff = biome == 1 || biome == 4 ? 0.68 : 0.46;
		if (biome == 3) {
			light = min(COLOR.r, COLOR.g);
			cutoff = 0.57;
		}
		if (biome == 5 || biome == 6) {
			cutoff = 0.32;
		}
		COLOR.a *= 1.0 - smoothstep(cutoff - 0.09, cutoff + 0.07, light);
	}
	if (fade > 0.0) {
		COLOR.a *= 1.0 - smoothstep(bottom - fade, bottom, height);
	}
}
