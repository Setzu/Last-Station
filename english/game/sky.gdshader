shader_type canvas_item;
render_mode unshaded;
uniform float night = 0.0;
uniform float twilight = 0.0;
uniform float orbit = 0.0;
uniform float sun_orbit = 0.0;
uniform float sun_visibility = 0.0;
uniform float elapsed = 0.0;
uniform sampler2D cloud_noise : repeat_enable, filter_linear;
uniform float cloud_visibility = 0.0;

float cloud_field(vec2 uv) {
	float body = texture(cloud_noise, uv).r;
	float detail = texture(cloud_noise, uv * 3.1 + vec2(0.0, elapsed * 0.003)).r;
	return mix(body, detail, 0.24);
}

float hash(vec2 p) {
	vec3 v = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float stars(vec2 p, float spacing) {
	vec2 cell = floor(p / spacing);
	vec2 local = fract(p / spacing);
	float seed = hash(cell);
	vec2 center = 0.15 + 0.7 * vec2(hash(cell + 3.2), hash(cell - 2.7));
	float r = length(local - center) * spacing;
	float twinkle = 0.78 + 0.22 * sin(elapsed * (1.0 + seed) + 60.0 * seed);
	return twinkle * smoothstep(0.26, 0.86, seed) * (1.0 - smoothstep(0.15, 0.6 + seed, r) + 0.18 * exp(-r));
}

float crater(vec2 p, vec2 c, float radius) {
	return 1.0 - smoothstep(radius * 0.6, radius, length(p-c));
}

void fragment() {
	vec2 p = UV * vec2(1280.0, 200.0);
	float h = UV.y;
	vec3 dusk = mix(vec3(0.24, 0.16, 0.35), vec3(1.0, 0.47, 0.17), smoothstep(0.0, 0.7, h));
	vec3 sky = mix(vec3(0.018, 0.039, 0.12), vec3(0.14, 0.29, 0.44), h);
	sky = mix(dusk, sky, night);
	float sparkle = stars(p, 26.0) + 0.58 * stars(p + 72.0, 15.0);
	sky += vec3(0.84, 0.91, 1.0) * sparkle * night * (1.0 - smoothstep(0.31, 0.57, h));
	vec2 q = p - vec2(mix(1195.0, 85.0, orbit), 86.0 - 39.0 * sin(orbit * 3.141593));
	float r = length(q);
	sky += night * vec3(0.23, 0.38, 0.52) * (exp(-r * 0.022) + 0.65 * exp(-abs(r - 23.0) * 0.13));
	if (r < 25.0) {
		vec2 m = q / 24.0;
		float detail = crater(m, vec2(-0.4,-0.23),0.31) + crater(m,vec2(-0.15,0.1),0.19)
			+ crater(m,vec2(0.35,0.46),0.25) + crater(m,vec2(0.5,-0.29),0.14);
		vec3 moon = vec3(0.97, 0.98, 1.0) - vec3(0.19,0.14,0.08) * (detail + 0.55 * length(m + 0.3));
		sky = mix(sky, moon, night * (1.0 - smoothstep(23.0, 24.5, r)));
	}
	sky += (hash(floor(p)) - 0.5) * 0.024;
	float fade = 1.0 - smoothstep(0.49, 1.0, h);
	float alpha = fade * max(night, twilight);
	float backlight = night * exp(-r * 0.014);
	if (sun_visibility > 0.0) {
		float altitude = sin(PI * sun_orbit);
		vec2 sun = vec2(mix(1160.0, 120.0, sun_orbit), 93.0 - 42.0 * altitude);
		float d = length(p - sun);
		backlight += sun_visibility * exp(-d * 0.012);
		float disc = 1.0 - smoothstep(26.0, 27.5, d);
		float glow = 0.46 * exp(-d * 0.017) + 0.52 * exp(-abs(d - 26.0) * 0.115);
		vec3 gold = mix(vec3(1.0, 0.49, 0.13), vec3(1.0, 0.85, 0.44), altitude);
		vec3 core = mix(vec3(1.0, 0.99, 0.86), gold, 0.72 * smoothstep(8.0, 28.0, d));
		float opacity = sun_visibility * mix(glow * fade, 1.0, disc);
		float combined = opacity + alpha * (1.0 - opacity);
		sky = mix(sky, mix(gold, core, disc), opacity / max(combined, 0.00001));
		alpha = combined;
	}
	if (cloud_visibility > 0.0 && h < 0.8) {
		vec2 uv = (p + vec2(elapsed * 16.0, 0.0)) / vec2(1150.0, 295.0);
		float density = cloud_field(uv);
		float wisps = cloud_field((p + vec2(elapsed * 7.0, 83.0)) / vec2(930.0, 155.0));
		float cover = smoothstep(0.55, 0.68, density);
		float thin = 0.38 * smoothstep(0.56, 0.7, wisps);
		float opacity = cloud_visibility * (1.0 - smoothstep(0.43, 0.8, h))
			* mix(thin, 0.93, cover);
		float edge = 1.0 - smoothstep(0.56, 0.72, density);
		float light = clamp(0.55 + 3.0 * (density - cloud_field(uv - vec2(0.006, 0.033))) + edge * 0.22, 0.0, 1.0);
		vec3 cloud = mix(vec3(0.65,0.68,0.72), vec3(1.0,0.96,0.86), light);
		cloud = mix(cloud, mix(vec3(0.42,0.24,0.34), vec3(1.0,0.66,0.38), light), twilight);
		cloud = mix(cloud, mix(vec3(0.04,0.07,0.14), vec3(0.21,0.31,0.44), light), night);
		cloud += mix(vec3(1.0,0.67,0.29), vec3(0.52,0.74,1.0), night) * backlight * (0.18 + edge * 0.55);
		float combined = opacity + alpha * (1.0 - opacity);
		sky = mix(sky, cloud, opacity / max(combined, 0.00001));
		alpha = combined;
	}
	COLOR = vec4(sky, alpha);
}

