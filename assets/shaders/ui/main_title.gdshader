shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform vec4 outline_color : source_color = vec4(0.0, 0.65, 1.0, 1.0);
uniform vec4 neon_highlight : source_color = vec4(0.04, 0.94, 1.0, 1.0);
uniform vec4 interior_color : source_color = vec4(0.012, 0.02, 0.035, 1.0);
uniform vec4 depth_color : source_color = vec4(0.035, 0.31, 0.42, 0.8);
uniform vec4 glitch_cyan : source_color = vec4(0.15, 0.92, 1.0, 1.0);
uniform vec4 glitch_magenta : source_color = vec4(1.0, 0.19, 0.52, 1.0);

uniform float outline_width : hint_range(0.0, 8.0) = 6.0;
uniform float depth_pixels : hint_range(0.0, 12.0) = 7.0;
uniform float glitch_pixels : hint_range(0.0, 16.0) = 9.0;

varying vec4 title_modulate;

void vertex() {
	title_modulate = COLOR;
}

float glyph_bounds(vec2 uv) {
	vec2 inside = step(vec2(0.0), uv) * step(uv, vec2(1.0));
	return inside.x * inside.y;
}

#define GLYPH_MASK(uv) (texture(TEXTURE, clamp((uv), vec2(0.0), vec2(1.0))).a * glyph_bounds(uv))

const vec2 OUTLINE_DIRECTIONS[8] = {
	vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0),
	vec2(0.7071, 0.7071), vec2(-0.7071, -0.7071),
	vec2(0.7071, -0.7071), vec2(-0.7071, 0.7071)
};

float band_noise(float seed) {
	return fract(sin(seed * 12.9898) * 43758.5453);
}

vec4 layer_over(vec3 color, float opacity, vec4 under) {
	return vec4(color * opacity, opacity) + under * (1.0 - opacity);
}

void fragment() {
	vec2 texel = TEXTURE_PIXEL_SIZE;
	float row = UV.y / texel.y;
	float phase = mod(TIME + 1.0, 3.4);
	float pulse = 1.0 - smoothstep(0.035, 0.19, phase);
	float tick = floor(TIME * 25.0);
	float band = band_noise(floor(row / 5.0) + tick * 17.0);
	float glitch = pulse * step(0.47, band);
	float direction = band_noise(floor(row / 5.0) + tick * 29.0) * 2.0 - 1.0;
	float shift = direction * glitch * glitch_pixels;
	vec2 uv = UV - vec2(shift * texel.x, 0.0);

	float face = GLYPH_MASK(uv);
	float outline = face;
	float highlight = face;
	float glow = face;
	for (int tap = 0; tap < 8; tap++) {
		vec2 offset = OUTLINE_DIRECTIONS[tap] * texel;
		outline = max(outline, GLYPH_MASK(uv + outline_width * offset));
		highlight = max(highlight, GLYPH_MASK(uv + outline_width * 0.42 * offset));
		glow = max(glow, GLYPH_MASK(uv + (outline_width + 4.0) * offset));
	}
	glow = max(glow, outline);
	vec2 depth_offset = vec2(0.65, 1.0) * depth_pixels * texel;
	float depth = 0.0;
	for (int tap = 1; tap <= 8; tap++) {
		depth = max(depth, GLYPH_MASK(uv - depth_offset * (float(tap) / 8.0)));
	}

	vec2 split = vec2((0.5 + 3.5 * pulse) * texel.x, 0.0);
	float ghost_strength = pulse * step(0.01, glitch_pixels);
	float cyan = GLYPH_MASK(uv + split) * ghost_strength * 0.8;
	float magenta = GLYPH_MASK(uv - split) * ghost_strength * 0.7;
	vec4 result = layer_over(outline_color.rgb, glow * outline_color.a * 0.34, vec4(0.0));
	result = layer_over(depth_color.rgb, depth * depth_color.a, result);
	result = layer_over(outline_color.rgb, outline * outline_color.a, result);
	result = layer_over(neon_highlight.rgb, highlight * neon_highlight.a, result);
	result = layer_over(glitch_magenta.rgb, magenta * glitch_magenta.a, result);
	result = layer_over(glitch_cyan.rgb, cyan * glitch_cyan.a, result);

	result = layer_over(interior_color.rgb, face * interior_color.a, result);
	COLOR = vec4(result.rgb * title_modulate.rgb, result.a) * title_modulate.a;
}
