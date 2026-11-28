shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform vec4 hologram_color : source_color = vec4(0.48, 0.98, 1.0, 1.0);
uniform vec4 echo_color : source_color = vec4(1.0, 0.24, 0.72, 1.0);
uniform float scanline_strength : hint_range(0.0, 0.5) = 0.19;
uniform float glitch_pixels : hint_range(0.0, 14.0) = 6.0;

varying vec4 label_color;

void vertex() {
	label_color = COLOR;
}

float noise(float seed) {
	return fract(sin(seed * 12.9898) * 43758.5453);
}

vec3 glyph_sample(vec2 sample_uv, vec4 region, vec2 texel) {
	// Keep displaced samples inside the current glyph's atlas region.
	vec2 lower = region.xy;
	vec2 upper = lower + abs(region.zw);
	vec2 inside = step(lower, sample_uv) * step(sample_uv, upper);
	vec2 clamped_uv = clamp(sample_uv, lower + texel * 0.5, upper - texel * 0.5);
	return vec3(clamped_uv, inside.x * inside.y);
}

void fragment() {
	float row = FRAGCOORD.y;
	float phase = mod(TIME, 3.2);
	float burst = 1.0 - smoothstep(0.12, 0.24, phase);
	float tick = floor(TIME * 18.0);
	float band = floor(row / 6.0);
	float offset = (noise(band + tick * 17.0) * 2.0 - 1.0) * burst * glitch_pixels;

	vec2 uv_per_pixel = dFdx(UV);
	vec2 shifted_uv = UV - uv_per_pixel * offset;
	vec2 split = uv_per_pixel * (0.7 + burst * 2.0);
	vec3 core_sample = glyph_sample(shifted_uv, REGION_RECT, TEXTURE_PIXEL_SIZE);
	vec3 cyan_sample = glyph_sample(shifted_uv + split, REGION_RECT, TEXTURE_PIXEL_SIZE);
	vec3 magenta_sample = glyph_sample(shifted_uv - split, REGION_RECT, TEXTURE_PIXEL_SIZE);
	float core = texture(TEXTURE, core_sample.xy).a * core_sample.z;
	float cyan = texture(TEXTURE, cyan_sample.xy).a * cyan_sample.z;
	float magenta = texture(TEXTURE, magenta_sample.xy).a * magenta_sample.z;

	float scanline = 1.0 - scanline_strength * step(0.68, fract((row - TIME * 14.0) / 4.0));
	float sweep = pow(0.5 + 0.5 * sin(row * 0.055 - TIME * 2.0), 10.0);
	vec3 core_color = mix(hologram_color.rgb, vec3(1.0), 0.22 * sweep) * scanline;
	float cyan_edge = cyan * (1.0 - core) * (0.22 + 0.38 * burst);
	float magenta_edge = magenta * (1.0 - core - cyan_edge) * (0.14 + 0.51 * burst);
	vec3 light = core_color * core + hologram_color.rgb * cyan_edge + echo_color.rgb * magenta_edge;
	COLOR = vec4(light * label_color.rgb, core + cyan_edge + magenta_edge) * label_color.a;
}
