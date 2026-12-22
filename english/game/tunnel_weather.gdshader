shader_type canvas_item;
uniform vec2 tunnel_bounds = vec2(-2000.0);
varying float world_x;

void vertex() {
	world_x = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).x;
}

void fragment() {
	if (world_x >= tunnel_bounds.x && world_x <= tunnel_bounds.y) {
		discard;
	}
}
