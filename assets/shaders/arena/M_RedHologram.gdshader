shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

group_uniforms Hologram;
uniform vec4 neon_color : source_color = vec4(1.0, 0.015, 0.035, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.22, 0.18, 1.0);
uniform float emission_strength : hint_range(0.0, 10.0, 0.1) = 3.0;
uniform float opacity : hint_range(0.0, 1.0, 0.01) = 0.45;
uniform float edge_width : hint_range(0.002, 0.1, 0.001) = 0.018;
uniform float rim_strength : hint_range(0.0, 2.0, 0.05) = 0.4;

group_uniforms Scanlines;
uniform float scan_line_count : hint_range(10.0, 160.0, 1.0) = 80.0;
uniform float scan_speed : hint_range(0.0, 1.0, 0.01) = 0.2;
uniform float scan_strength : hint_range(0.0, 1.0, 0.01) = 0.55;

group_uniforms Glitch;
uniform float glitch_frequency : hint_range(1.0, 20.0, 0.5) = 8.0;
uniform float glitch_probability : hint_range(0.0, 0.5, 0.01) = 0.14;
uniform float glitch_strength : hint_range(0.0, 0.3, 0.005) = 0.08;
uniform float glitch_slices : hint_range(4.0, 64.0, 1.0) = 24.0;

varying vec3 local_position;
varying vec3 local_normal;

float hash(float p) {
	return fract(sin(p * 127.1 + 311.7) * 43758.5453);
}

void vertex() {
	local_position = VERTEX;
	local_normal = NORMAL;
	float tick = floor(TIME * glitch_frequency);
	float burst = step(1.0 - glitch_probability, hash(tick));
	// A brief coherent jump preserves the cube silhouette and its mesh topology.
	VERTEX.x += (hash(tick + 17.0) - 0.5) * glitch_strength * burst;
	VERTEX.z += (hash(tick + 41.0) - 0.5) * glitch_strength * 0.35 * burst;
}

void fragment() {
	vec3 n = abs(normalize(local_normal));
	vec3 boundary = max(vec3(0.5) - abs(local_position), vec3(0.0));
	float distance_to_edge = min(boundary.x, boundary.y);
	if (n.y > 0.5) { distance_to_edge = min(boundary.x, boundary.z); }
	else if (n.x > 0.5) { distance_to_edge = min(boundary.y, boundary.z); }
	float aa = max(length(fwidth(local_position)) * 0.5, 0.0005);
	float edge = 1.0 - smoothstep(edge_width - aa, edge_width + aa, distance_to_edge);
	float edge_halo = exp(-3.0 * pow(distance_to_edge / max(edge_width * 3.5, 0.001), 2.0));
	float phase = (local_position.y - TIME * scan_speed) * scan_line_count;
	float wave = 0.5 + 0.5 * sin(phase * 6.2831853);
	wave = mix(0.5, wave, 1.0 - smoothstep(0.4, 1.0, fwidth(phase)));
	float scan = smoothstep(0.35, 0.9, wave);
	float rim = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.5);
	float tick = floor(TIME * glitch_frequency);
	float burst = step(1.0 - glitch_probability, hash(tick));
	float row = floor((local_position.y + 0.5) * glitch_slices);
	float slice_noise = hash(row * 11.7 + tick * 3.1);
	float tear = burst * step(0.72, slice_noise);
	float dropout = 1.0 - burst * step(0.92, slice_noise) * 0.92;
	float flicker = 0.96 + 0.04 * sin(TIME * 13.7 + sin(TIME * 4.1));
	float surface = 0.07 + scan * scan_strength * 0.38 + edge_halo * 0.16;
	float intensity = surface + edge * 1.25 + rim * rim_strength + tear * 0.6;
	vec3 color = mix(neon_color.rgb, hot_color.rgb, clamp(edge * 0.3 + tear * 0.5, 0.0, 1.0));
	// HDR radiance through ALBEDO also works with the arena's Compatibility renderer.
	ALBEDO = color * intensity * emission_strength * flicker;
	ALPHA = clamp(opacity + edge * 0.4 + rim * 0.12 + tear * 0.2, 0.0, 1.0) * dropout;
}
