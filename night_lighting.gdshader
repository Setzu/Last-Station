shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform float twilight = 0.0;
uniform float darkness = 0.0;
uniform vec2 shake_offset = vec2(0.0);
uniform vec2 headlight = vec2(-1000.0);
uniform vec2 station_sign = vec2(-2000.0);
uniform int light_count = 0;
uniform vec4 lights[48];

void fragment() {
	vec2 p = UV * vec2(1280.0, 720.0) + shake_offset;
	vec2 sample_uv = clamp(SCREEN_UV + shake_offset / vec2(1280.0, 720.0), vec2(0.0), vec2(1.0));
	vec3 scene = texture(scene_tex, sample_uv).rgb;
	scene = mix(scene, scene * vec3(1.09, 0.75, 0.66) + vec3(0.06, 0.01, 0.04), twilight);
	vec3 result = scene;
	if (darkness > 0.001) {
		float illumination = 0.0;
		vec3 glow = vec3(0.0);
		for (int i = 0; i < 48; i++) {
			if (i >= light_count) { break; }
			vec4 l = lights[i];
			vec2 delta = p - l.xy;
			float r2 = dot(delta, delta) / max(l.z * l.z, 0.001);
			if (r2 >= 1.0) { continue; }
			bool cool = l.w < -2.0;
			float power = cool ? -l.w - 2.0 : abs(l.w);
			vec3 tint = cool ? vec3(0.18, 0.73, 1.0) : (l.w < 0.0 ? vec3(1.0, 0.13, 0.04) : vec3(1.0, 0.57, 0.19));
			float fade = (1.0 - r2) * (1.0 - r2);
			float strength = power * fade / (1.0 + 5.0 * r2);
			illumination = max(illumination, strength);
			glow += tint * strength * (0.075 + 0.18 / (1.0 + 95.0 * r2));
		}
		vec2 sign_delta = (p - station_sign) / vec2(234.0, 29.0);
		float sign_light = 1.0 - smoothstep(0.35, 1.0, length(sign_delta));
		illumination = max(illumination, sign_light * 0.84);
		vec2 d = p - headlight;
		float beam = smoothstep(-3.0, 12.0, d.x) * (1.0 - smoothstep(25.0, 360.0, d.x));
		beam *= 1.0 - smoothstep(0.0, 9.0 + max(d.x, 0.0) * 0.24, abs(d.y - d.x * 0.14));
		float bulb = 1.0 / (1.0 + dot(d, d) * 0.09);
		illumination = max(illumination, beam * 0.92);
		glow += vec3(1.0, 0.79, 0.44) * (beam * 0.25 + bulb * 1.6);
		// Les pixels lumineux du dessin conservent leur forme et leur couleur.
		float emission = smoothstep(0.52, 0.93, max(scene.r, scene.b)) * smoothstep(0.2, 0.68, scene.g);
		illumination += emission * min(illumination * 2.8, 1.0);
		vec3 moon = scene * vec3(0.14, 0.21, 0.32) + vec3(0.01, 0.018, 0.043);
		// Préserver les reflets bleus de la voûte céleste.
		float sky = (1.0 - smoothstep(170.0, 250.0, p.y)) * smoothstep(-0.15, 0.15, scene.b - scene.r);
		moon = mix(moon, scene, sky);
		moon += vec3(0.045, 0.10, 0.16) * exp(-pow(abs(p.y - 212.0) / 48.0, 2.0)) * (1.0 - sky);
		moon = mix(moon, scene, (1.0 - smoothstep(177.0, 203.0, p.y)) * smoothstep(0.55, 0.92, scene.b));
		result = mix(scene, mix(moon, scene, clamp(illumination, 0.0, 1.0)) + glow, darkness);
	}
	COLOR = vec4(result, 1.0);
}



