shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform vec4 stripe_color : source_color = vec4(0.98, 0.018, 0.065, 1.0);
uniform vec4 edge_color : source_color = vec4(1.0, 0.52, 0.56, 1.0);
uniform vec4 void_color : source_color = vec4(0.012, 0.02, 0.035, 1.0);
uniform vec2 canvas_size = vec2(1152.0, 648.0);
uniform float stripe_width = 40.0;
uniform float wipe_progress : hint_range(0.0, 1.0) = 1.0;
uniform float wipe_direction = -1.0;
uniform bool hologram_enabled = false;

float grain_at(vec2 pixel) {
	return fract(sin(dot(pixel, vec2(127.1, 311.7))) * 43758.5453);
}

float afterimage_at(float distance, float lag, float half_width, float antialias) {
	float ghost_distance = abs(distance + wipe_direction * lag);
	return 1.0 - smoothstep(half_width * 0.65 - antialias, half_width + antialias, ghost_distance);
}

vec3 hologram_color(vec2 pixel, vec3 base) {
	float tick = floor(TIME * 18.0);
	float row = floor(pixel.y / 3.0);
	float row_noise = grain_at(vec2(row, tick));
	float jitter = (row_noise - 0.5) * step(0.72, row_noise) * 84.0;
	float block_noise = grain_at(vec2(floor((pixel.x + jitter) / 9.0), row + tick * 31.0));
	float scanline = 0.38 + 0.62 * (1.0 - step(0.72, fract(pixel.y / 4.0)));
	float sweep = 1.0 - smoothstep(0.02, 0.14, abs(fract(pixel.y / 205.0 - TIME * 0.44) - 0.5));
	float streaks = step(0.74, row_noise) * smoothstep(0.42, 0.95, block_noise);
	float signal = (0.12 + block_noise * 0.25 + sweep * 0.32 + streaks * 0.34) * scanline;
	return base + vec3(0.025, 0.29, 0.46) * signal;
}

void fragment() {
	vec2 pixel = UV * canvas_size;
	vec2 diagonal = vec2(0.70710678);
	float half_width = stripe_width * 0.5;
	float glow_width = half_width * 0.5;
	float start = -half_width - glow_width - 2.0;
	float finish = dot(canvas_size, diagonal) + half_width + glow_width + 2.0;
	float front = mix(start, finish, wipe_progress);
	float distance_to_front = dot(canvas_size - pixel, diagonal) - front;
	float distance_from_center = abs(distance_to_front);
	float antialias = fwidth(distance_to_front) * 0.75;
	float core = 1.0 - smoothstep(half_width - antialias, half_width + antialias, distance_from_center);
	float rim = smoothstep(half_width * 0.765, half_width, distance_from_center);
	float glow = pow(1.0 - smoothstep(half_width, half_width + glow_width, distance_from_center), 2.0);
	float glow_alpha = glow * 0.64 * (1.0 - core);
	vec3 core_color = mix(stripe_color.rgb, edge_color.rgb, rim);
	vec4 neon = vec4(core_color * core + stripe_color.rgb * glow_alpha, core + glow_alpha);

	float traveling = smoothstep(0.0, 0.14, wipe_progress)
		* (1.0 - smoothstep(0.86, 1.0, wipe_progress));
	float trail_alpha = traveling * (
		0.36 * afterimage_at(distance_to_front, stripe_width * 0.9, half_width, antialias)
		+ 0.19 * afterimage_at(distance_to_front, stripe_width * 1.65, half_width * 0.72, antialias)
		+ 0.09 * afterimage_at(distance_to_front, stripe_width * 2.35, half_width * 0.52, antialias)
	);
	neon += vec4(stripe_color.rgb * trail_alpha, trail_alpha) * (1.0 - neon.a);

	float grain = grain_at(floor(pixel)) - 0.5;
	float falloff = 1.0 - smoothstep(0.05, 0.8, length(UV - vec2(0.5)));
	vec3 dark_blue = void_color.rgb * (0.73 + 0.27 * falloff + 0.30 * grain);
	float coverage = 1.0 - smoothstep(-antialias, antialias, distance_to_front);
	vec4 backdrop = vec4(dark_blue * coverage, coverage);
	if (hologram_enabled && coverage < 1.0) {
		vec3 interference = hologram_color(pixel, dark_blue);
		backdrop = vec4(mix(interference, dark_blue, coverage), 1.0);
	}
	COLOR = neon + backdrop * (1.0 - neon.a);
}
